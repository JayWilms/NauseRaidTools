local _, A = ...

local function number(n)
    return type(n) == "number" and not (issecretvalue and issecretvalue(n)) and n == n and n >= 0 and n < 10000000
end
local function clean(s)
    return type(s) == "string" and s:gsub("[%c|]", " "):sub(1, 120) or nil
end

local function nativeItemLink(id)
    local ok, _, link = A.Client:Call("C_Item.GetItemInfo", id)
    if ok and A:EquipmentLink(link) and tonumber(link:match("item:(%d+)")) == id then return link end
end

local function itemID(link)
    return type(link) == "string" and tonumber(link:match("item:(%d+)"))
end

function A:PreloadSessionItems()
    local state = self.state
    local session = state and state.id
    if session ~= self.itemPreloadSession then
        self.itemPreloadSession, self.itemPreloadSeen = session, {}
    end
    if not session or not self.Client.RequestItemDataIfMissing then return end
    for _, entries in ipairs({state.trackedLoot or {}, state.items or {}}) do
        for _, entry in ipairs(entries) do
            local id = itemID(entry.link)
            if id and not self.itemPreloadSeen[id] then
                self.itemPreloadSeen[id] = true
                self.Client:RequestItemDataIfMissing(id)
            end
        end
    end
end

function A:SetHoveredItem(owner, link, anchor)
    GameTooltip:SetOwner(owner, anchor or "ANCHOR_RIGHT")
    GameTooltip:SetHyperlink(link)
    self.hoveredItemOwner, self.hoveredItemID = owner, itemID(link)
end

local pendingItemData, refreshingItemData

function A:ItemDataLoaded(id, success)
    if refreshingItemData or (issecretvalue and (issecretvalue(id) or issecretvalue(success))) then return end
    if success ~= true or not number(id) or id == 0 then return end
    -- SetHyperlink can raise item-load events synchronously through tooltip hooks.
    -- Collect them here and rebuild only after the tooltip has finished drawing.
    pendingItemData = pendingItemData or {}
    pendingItemData[id] = true
    if self.pendingLootItems and self.pendingLootItems[tostring(id)] then self.scanLootSoon=true end
    if self.corpseOpen then self.corpseScanSoon=true end
end

-- Only repaint labels for items whose native data actually arrived.
-- This does not scan bags, rebuild history, or send any addon messages.
function A:RefreshLoadedLootColours(loaded)
    local u=self.ui
    if not u or not self.WindowBodyVisible then return end
    local function arrived(link)
        local id=itemID(link)
        return id and loaded[id]
    end
    local timer=u.lootTimers
    if timer and self:WindowBodyVisible(timer.window) then
        for _,row in ipairs(timer.rows) do
            if row:IsShown() and arrived(row.itemLink) then
                self:PaintLootTimerItemLabel(row,{link=row.itemLink,quality=row.itemQuality})
            end
        end
    end
    local panel=u.lootPanels and u.lootPanels.timer
    if panel and self:WindowBodyVisible(panel.manage) and arrived(panel.selectionLink) then
        self:PaintLootItemName(panel.selection,{link=panel.selectionLink,quality=panel.selectionQuality},panel.selectionDisplayLink)
    end
    if self:WindowBodyVisible(u.history) then
        for _,row in ipairs(u.historyRows or {}) do
            local h=row.record
            if row:IsShown() and h and arrived(h.item) then
                self:PaintLootItemName(row.cells[1],{link=h.item,quality=h.quality})
            end
        end
    end
    local history=u.votingHistory
    if history and self:WindowBodyVisible(history.frame) then
        for _,row in ipairs(history.rows) do
            local h=row.record
            if row:IsShown() and h and arrived(h.item) then
                self:PaintLootItemName(row.item,{link=h.item,quality=h.quality})
            end
        end
    end
    local audit=u.awardAuditRecord
    if audit and self:WindowBodyVisible(u.awardAudit) and arrived(audit.item) then
        u.auditText:SetText(self:FormatAwardHistory(audit)..(audit.archivedAt and "\nArchived: read-only completed work." or ""))
    end
    if self:WindowBodyVisible(u.correction) then
        local c=self.correctionContext
        local item=c and self.state and c.sid==self.state.id and self:ItemByID(c.item)
        if item and arrived(item.link) then self:PaintLootItemName(u.correctionItem,item) end
    end
end

local function refreshLoadedItemData(self, loaded)
    self:RefreshLoadedLootColours(loaded)
    local u=self.ui
    if u and u.lootConfigGroups and u.lootConfigGroups.exceptions:IsVisible() then
        for _,row in ipairs(u.lootExceptionRows or {}) do
            if row.itemID and loaded[row.itemID] then self:RenderLootConfigurationUI();break end
        end
    end
    if self.ui and self.state then
        local selected = self:ItemByID(self.selectedItem or 1)
        local response = self:ResponseTooltipItem()
        local selectedLoaded = selected and loaded[itemID(selected.link)]
        local responseLoaded = response and loaded[itemID(response.link)]
        local demoChanged = self.demo and self:RefreshDemoItems()
        if selectedLoaded and self.ui.selectedLootPane then self.ui.selectedLootPane.itemKey = nil end
        if responseLoaded and self.ui.responseLootPane then self.ui.responseLootPane.itemKey = nil end
        local cardLoaded=false
        if self.ui.popup and self.ui.popup:IsVisible() then
            for _,card in ipairs(self.ui.responseCards or {}) do
                if card.item and loaded[itemID(card.item.link)] then cardLoaded=true;break end
            end
        end
        if demoChanged or selectedLoaded or responseLoaded or cardLoaded then self:Render() end
    end
    local owner = self.hoveredItemOwner
    if loaded[self.hoveredItemID] and owner and owner:IsVisible() and GameTooltip:IsShown()
        and GameTooltip:GetOwner() == owner then
        local onEnter = owner:GetScript("OnEnter")
        if onEnter then onEnter(owner) end
    end
end

function A:RefreshLoadedItemData()
    if self.nrtBuildingUI or not pendingItemData or refreshingItemData then return end
    local loaded = pendingItemData
    self.itemPaintGeneration=(self.itemPaintGeneration or 0)+1
    pendingItemData, refreshingItemData = nil, true
    local ok, err = pcall(refreshLoadedItemData, self, loaded)
    refreshingItemData = nil
    if not ok then error(err, 0) end
end

-- Forever raid drops for solo and shared Loot Council tests.
-- Group chest tokens and off-set chests so they can be queued and compared together.
function A:TestItems()
    local result = {}
    for _,v in ipairs({
        {279026,"Corrupted Chestguard of the Harbinger"},
        {279025,"Corrupted Chestguard of the Sentinel"},
        {279024,"Corrupted Chestguard of the Warden"},
        {278207,"Ironoak Breastplate"},
        {278544,"Wildfang Chainmail"},
        {278662,"Garb of Endless Gleam"},
        {279033,"Corrupted Helm of the Harbinger"},
        {279029,"Corrupted Pauldrons of the Sentinel"},
        {279040,"Corrupted Boots of the Warden"},
        {280210,"Ritualforged Breastplate"},
        {278658,"Crystalline Rampart"},
        {278555,"Deepscar Knucklebreaker"},
        {278666,"Crystalstring Hornbow"},
        {266151,"Twisted Bough of the World Tree"},
        {17068,"Deathbringer"},
        {17067,"Ancient Cornerstone Grimoire"},
        {278487,"Wild God's Favor"},
        {278939,"The Hanging Thread"},
        {18813,"Ring of Binding"},
        {278457,"Starsong Circlet"},
        {278657,"Deepwell Armguards"},
        {278278,"Libram of the Wild Sky"},
        {278963,"Totem of Elders"},
        {279308,"Plans: Ironwood Blade"},
        {279301,"Pattern: Elderwild Waistcord"},
        {279298,"Formula: Totem of Urgency"},
        {279322,"Schematic: Hyper Deluxe Sniper Rifle Mk XVII"},
    }) do
        local id=v[1]
        local link=nativeItemLink(id)
            or ("|cffa335ee|Hitem:"..id.."::::::::|h["..v[2].."]|h|r")
        result[#result+1]={id=id,link=link}
    end
    return result
end

function A:RefreshDemoItems()
    if not self.demo or not self.state or (self.groupTest and not self:IsLeader()) then return false end
    local changed=false
    for _,item in ipairs(self.state.items) do
        local id=tonumber(item.link:match("item:(%d+)"))
        local link=id and nativeItemLink(id)
        if link and link~=item.link then
            item.link=link;changed=true
            local entry=self:TrackedForItem(item)
            if entry and entry.demo then entry.link=link end
        end
    end
    for _,entry in ipairs(self.state.trackedLoot or {}) do
        if entry.demo then
            local id=tonumber(entry.link:match("item:(%d+)"))
            local link=id and nativeItemLink(id)
            if link and entry.link~=link then entry.link=link;changed=true end
        end
    end
    return changed
end

-- Forever launch-client proficiencies by class ID. These are class capabilities,
-- independent of the character's current level and learned weapon skills.
local armorCaps = {4, 4, 3, 2, 1, nil, 3, 1, 1, nil, 2}
local shieldClasses = {[1]=true, [2]=true, [7]=true}
local relicClasses = {[7]=2, [8]=11, [9]=7} -- Libram, idol, totem
local weaponsByClass = {
    [1] = {0, 1, 2, 3, 4, 5, 6, 7, 8, 10, 13, 15, 16, 18},
    [2] = {0, 1, 4, 5, 6, 7, 8},
    [3] = {0, 1, 2, 3, 6, 7, 8, 10, 13, 15, 16, 18},
    [4] = {0, 2, 3, 4, 7, 13, 15, 16, 18},
    [5] = {4, 10, 15, 19},
    [7] = {0, 1, 4, 5, 10, 13, 15},
    [8] = {7, 10, 15, 19},
    [9] = {7, 10, 15, 19},
    [11] = {4, 5, 6, 10, 13, 15},
}
local knownWeapons = {}
for _, subclasses in pairs(weaponsByClass) do
    for _, subclass in ipairs(subclasses) do knownWeapons[subclass] = true end
end

local function readable(value)
    return not (issecretvalue and issecretvalue(value))
end

-- The tooltip's allowed-class text is shared information. Its usability flags
-- describe the viewing player, so they are never used to auto-pass raid members.
local function allowedClasses(label)
    if type(ITEM_CLASSES_ALLOWED) ~= "string" then return end
    local prefix, suffix = ITEM_CLASSES_ALLOWED:match("^(.-)%%s(.*)$")
    if not prefix or label:sub(1,#prefix) ~= prefix then return end
    if suffix ~= "" and label:sub(-#suffix) ~= suffix then return end
    local names = label:sub(#prefix+1, #label-#suffix):gsub("，", ","):gsub("、", ",")
    for _, format in ipairs({LIST_DELIMITER or "", PLAYER_LIST_DELIMITER or ""}) do
        local separator = format:match("^%%s(.-)%%s$")
        if separator and separator ~= "" then
            names = names:gsub(separator:gsub("(%W)", "%%%1"), ",")
        end
    end
    local classes = {}
    for entry in names:gmatch("[^,]+") do
        local name = entry:match("^%s*(.-)%s*$")
        local class
        for _, localized in ipairs({LOCALIZED_CLASS_NAMES_MALE or {}, LOCALIZED_CLASS_NAMES_FEMALE or {}}) do
            for token, display in pairs(localized) do
                if display == name then class = token; break end
            end
            if class then break end
        end
        if not class then return nil, true end
        classes[class] = true
    end
    if next(classes) then return classes, true end
    return nil, true
end

local function readRestrictions(data, lines)
    local enums = Enum or {}
    local lineTypes = enums.TooltipDataLineType or {}
    local requirements = enums.TooltipDataUsageRequirementType or {}
    local raceClass = requirements.RaceClass
    for _, line in ipairs(lines) do
        if not readable(line) or type(line) ~= "table" then
            data.restrictionsUnknown = true
        else
            local label = line.leftText
            local hasClassList
            if not readable(label) then
                data.restrictionsUnknown = true
            elseif type(label) == "string" then
                local classes
                classes, hasClassList = allowedClasses(label)
                if classes then data.classes = classes
                elseif hasClassList then data.restrictionsUnknown = true end
            end
            if raceClass and readable(line.type) and readable(line.requirementType)
                and line.type == lineTypes.UsageRequirement and line.requirementType == raceClass then
                if not hasClassList then data.restrictionsUnknown = true end
                if readable(line.usable) and line.usable == false then data.localRestriction = true end
            end
        end
    end
end

-- Session rows are short-lived. Keep successful reads for their current link
-- and let the existing response tick retry items the client has yet to cache.
local itemDetails,itemDetailOrder={},{}
local detailLimit=256
function A:ItemDetails(item)
    if not item or type(item.link) ~= "string" then return {} end
    local cached=itemDetails[item.link]
    local now=self.Client:Uptime()
    if cached and now<cached.expires then return cached.data end

    local id = tonumber(item.link:match("item:(%d+)"))
    local data = {id=id, link=item.link}
    if not id then return data end
    local ok, name, _, quality, level, required, kind, _, _, slot, _, _, classID, subclassID =
        self.Client:Call("C_Item.GetItemInfo", item.link)
    if not ok or type(name) ~= "string" or name == "" then return data end
    data.name, data.quality, data.slot, data.kind = clean(name), quality, clean(slot), clean(kind)
    data.level = number(level) and level or nil
    data.required = number(required) and required or nil
    data.classID, data.subclassID = classID, subclassID
    data.known = number(classID) and number(subclassID)
    local tooltipOK, tooltip = self.Client:Call("C_TooltipInfo.GetHyperlink", item.link)
    if tooltipOK and type(tooltip) == "table" and readable(tooltip.lines)
        and type(tooltip.lines) == "table" and #tooltip.lines > 0 then
        data.tooltipReady = true
        readRestrictions(data, tooltip.lines)
    end
    if data.known and data.tooltipReady and not data.restrictionsUnknown then
        if not cached then
            itemDetailOrder[#itemDetailOrder+1]=item.link
            if #itemDetailOrder>detailLimit then itemDetails[table.remove(itemDetailOrder,1)]=nil end
        end
        itemDetails[item.link]={data=data,expires=now+120}
    end
    return data
end

function A:ItemSummary(item)
    local d, parts = self:ItemDetails(item), {}
    if d.kind then parts[#parts + 1] = d.kind end
    local slots={INVTYPE_HEAD="Head",INVTYPE_NECK="Neck",INVTYPE_SHOULDER="Shoulders",INVTYPE_BODY="Shirt",
        INVTYPE_CHEST="Chest",INVTYPE_ROBE="Chest",INVTYPE_WAIST="Waist",INVTYPE_LEGS="Legs",INVTYPE_FEET="Feet",
        INVTYPE_WRIST="Wrists",INVTYPE_HAND="Hands",INVTYPE_FINGER="Finger",INVTYPE_TRINKET="Trinket",
        INVTYPE_CLOAK="Back",INVTYPE_WEAPON="One-Hand",INVTYPE_2HWEAPON="Two-Hand",INVTYPE_WEAPONMAINHAND="Main Hand",
        INVTYPE_WEAPONOFFHAND="Off Hand",INVTYPE_SHIELD="Off Hand",INVTYPE_HOLDABLE="Held In Off-hand",
        INVTYPE_RANGED="Ranged",INVTYPE_RANGEDRIGHT="Ranged",INVTYPE_THROWN="Thrown",INVTYPE_RELIC="Relic",INVTYPE_TABARD="Tabard"}
    if slots[d.slot] then parts[#parts+1]=clean(_G[d.slot]) or slots[d.slot] end
    if d.level and d.level>0 then parts[#parts + 1] = "Item level " .. d.level end
    if d.required and d.required>0 then parts[#parts + 1] = "Requires level " .. d.required end
    if not d.known then parts[#parts+1]="Item details unavailable" end
    return table.concat(parts, " | ")
end

local iconCache,iconOrder={},{}
function A:ItemIcon(item)
    local id = item and type(item.link) == "string" and tonumber(item.link:match("item:(%d+)"))
    if id and iconCache[id] then return iconCache[id] end
    if id and C_Item and type(C_Item.GetItemIconByID) == "function" then
        local ok, icon = pcall(C_Item.GetItemIconByID, id)
        if ok and number(icon) and icon > 0 then
            if icon~=134400 then
                iconCache[id]=icon;iconOrder[#iconOrder+1]=id
                if #iconOrder>512 then iconCache[table.remove(iconOrder,1)]=nil end
            end
            return icon
        end
    end
    return 134400 -- question mark while the client has no icon
end

function A:ClassEligibility(item, name, details)
    local unit = name == nil and "player" or self.roster[name]
    if type(unit) ~= "string" then return "Unknown", "Raider class information is unavailable." end
    local ok, _, class, classID = self.Client:Call("UnitClass", unit)
    if not ok or not number(classID) or not armorCaps[classID] or type(class) ~= "string" then
        return "Unknown", "Raider class information is unavailable."
    end
    local data = details or self:ItemDetails(item)
    if not data.known or not data.tooltipReady then return "Unknown", "Item restrictions are unavailable." end
    -- A profession formula can teach a class-specific relic or armour. That
    -- does not make the recipe itself restricted to the equipment's class.
    if self.RecipeIdentity and item and self:RecipeIdentity(item.link,data.classID,data.subclassID) and data.classID~=9 then
        return "Eligible", "Profession recipe; check the crafting requirement."
    end
    if data.classes and not data.classes[class] then
        return "Restricted", "The item lists other classes."
    end
    if data.classID == 4 then
        local subclass = data.subclassID
        local relicClass = data.slot == "INVTYPE_RELIC" and relicClasses[subclass]
        if relicClass and classID ~= relicClass then
            return "Restricted", "This class cannot use this relic type."
        end
        local isArmor = subclass >= 1 and subclass <= 4 and data.slot and data.slot ~= "" and data.slot ~= "INVTYPE_CLOAK"
        if (isArmor and subclass > armorCaps[classID]) or (subclass == 6 and not shieldClasses[classID]) then
            return "Restricted", "This class cannot wear this armour type."
        end
    elseif data.classID == 2 and knownWeapons[data.subclassID] then
        local canUse = false
        for _, subclass in ipairs(weaponsByClass[classID]) do
            if subclass == data.subclassID then canUse = true; break end
        end
        if not canUse then return "Restricted", "This class cannot use this weapon type." end
    end
    if data.restrictionsUnknown then return "Unknown", "Some item restrictions could not be resolved." end
    return "Eligible", "No class restriction found."
end

function A:ItemEligibility(item, name)
    local unit = name == nil and "player" or self.roster[name]
    local data = self:ItemDetails(item)
    local status, reason = self:ClassEligibility(item, name, data)
    if status == "Restricted" then return status, reason end
    if type(unit) ~= "string" then return status, reason end
    local ok, level = self.Client:Call("UnitLevel", unit)
    if data.required and ok and number(level) and level > 0 and level < data.required then
        return "Restricted", "Requires level " .. data.required .. "; raider is " .. level .. "."
    end
    if (not name or name == self.me) and data.localRestriction then
        return "Restricted", "The game tooltip reports a race or class requirement."
    end
    if status == "Unknown" then return status, reason end
    return status, "No class restriction found. Check the tooltip for other requirements."
end

function A:EligibilityText(item, name)
    local status, reason = self:ItemEligibility(item, name)
    return status .. ": " .. reason
end

function A:AwardEligibilityNotice(item, name)
    local status, reason = self:ItemEligibility(item, name)
    return "\n\n" .. (status == "Restricted" and "WARNING - " or "") .. status .. ": " .. reason
end

function A:AddItemFacts(tooltip, item)
    tooltip:AddLine(self:ItemSummary(item), 1, 1, 1, true)
end

-- Populate only disposable tracking; nothing enters Responses before Queue.
function A:SeedTestLoot()
    if not self.demo or not self.state or not self:IsMaster() then return end
    for _,sample in ipairs(self:TestItems()) do
        if self:EquipmentLink(sample.link) then
        local id=self:NextIdentity("tracked")
        self.state.trackedLoot[#self.state.trackedLoot+1]={id=id,guid="Demo-"..self.state.id.."-copy-"..id,
            link=sample.link,holder=self.state.master,demo=true,kind="timed",seconds=7200,maxSeconds=7200,
            observedAt=self.Client:ServerTime(),verifiedHolder=true,deliveryRevision=0,deliveryLog={}}
        end
    end
    self:PreloadSessionItems()
end

function A:SeedSoloTestResponses(item)
    if not self:IsSoloTest() then return end
    local first=6
    for _,v in ipairs(self:ResponseOptions(item)) do if v.id~=6 and v.enabled then first=v.id;break end end
    local off=self:ResponseOption(4,item)
    self:ApplyResponse(item,"Warrior-Test",first,"Sample chosen response")
    self:ApplyResponse(item,"Priest-Test",off and off.enabled and 4 or 6,"Sample chosen response")
end
