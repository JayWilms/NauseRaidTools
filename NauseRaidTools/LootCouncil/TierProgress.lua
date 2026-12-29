local _, A = ...

-- Forever Season One, from the published Tier 1 item-set and token listings.
-- Armor rows are head, shoulders, chest, hands, legs and feet, in that order.
-- Stable wire slot indices: the first six retain beta.27 compatibility.
local slotNames = {"Head","Shoulders","Chest","Hands","Legs","Feet","Waist","Wrists","Back","Neck","Ring 1","Ring 2","Trinket 1","Trinket 2","Main hand","Off hand","Ranged","Shirt","Tabard"}
A.tierInventorySlots = {1,3,5,10,7,8,6,9,15,2,11,12,13,14,16,17,18,4,19}
A.tierCatalog, A.tierCatalogOrder = {}, {}
local sets = {
    {"Grovekeeper Eclipse", "DRUID", {280998, 280999, 281000, 281003, 281001, 281002}},
    {"Grovekeeper Ferocity", "DRUID", {280992, 280993, 280994, 280997, 280995, 280996}},
    {"Grovekeeper Rage", "DRUID", {280986, 280987, 280988, 280991, 280989, 280990}},
    {"Grovekeeper Raiment", "DRUID", {280977, 280976, 280974, 280965, 280971, 280967}},
    {"Wildstalker Armor", "HUNTER", {280898, 280897, 280896, 280893, 280895, 280894}},
    {"Manaflare Regalia", "MAGE", {280455, 280454, 280450, 280451, 280453, 280452}},
    {"Justice Armor", "PALADIN", {280936, 280935, 280934, 280931, 280933, 280932}},
    {"Justice Battleplate", "PALADIN", {280937, 280942, 280941, 280938, 280940, 280939}},
    {"Justice Battlegear", "PALADIN", {280930, 280929, 280928, 280925, 280927, 280926}},
    {"Vestments of Conviction", "PRIEST", {280918, 280917, 280912, 280913, 280915, 280914}},
    {"Raiments of Conviction", "PRIEST", {280924, 280923, 280919, 280920, 280922, 280921}},
    {"Grimstitch Armor", "ROGUE", {280877, 280876, 280879, 280875, 280872, 280878}},
    {"The Spiritcaller's Storm", "SHAMAN", {280963, 280962, 280961, 280958, 280960, 280959}},
    {"The Spiritcaller's Rage", "SHAMAN", {280957, 280956, 280955, 280952, 280954, 280953}},
    {"The Spiritcaller", "SHAMAN", {280951, 280944, 280950, 280949, 280947, 280945}},
    {"Demonheart Raiment", "WARLOCK", {280887, 280882, 280883, 280888, 280886, 280889}},
    {"Battlegear of Glory", "WARRIOR", {280904, 280903, 280902, 280899, 280901, 280900}},
    {"Battleplate of Glory", "WARRIOR", {280910, 280909, 280908, 280905, 280907, 280906}},
}
local groups = {
    WARDEN={DRUID=true, HUNTER=true, MAGE=true},
    SENTINEL={PALADIN=true, PRIEST=true, ROGUE=true},
    HARBINGER={SHAMAN=true, WARLOCK=true, WARRIOR=true},
}
local items = {}
local tokens = {
    {279031,279032,279033}, {279028,279029,279030}, {279024,279025,279026},
    {279034,279035,279036}, {279037,279038,279039}, {279040,279041,279042},
}
local tokenGroups = {groups.WARDEN, groups.SENTINEL, groups.HARBINGER}

-- A tier is independent of a season. Slot indices below are the stable wire
-- indices above, not the order of slots in a future raid's item list.
function A:RegisterTier(def)
    assert(not self.tierCatalog[def.id], "Duplicate tier ID")
    def.slotSet, def.allowedMask = {}, 0
    for _, slot in ipairs(def.slots) do
        assert(slotNames[slot] and not def.slotSet[slot], "Invalid tier slot")
        def.slotSet[slot]=true;def.allowedMask=def.allowedMask+2^(slot-1)
    end
    for _, set in ipairs(def.sets) do
        for index, id in ipairs(set[3]) do
            assert(def.slots[index] and not items[id], "Invalid tier armor")
            items[id]={slot=def.slots[index], set=set, tier=def.id}
        end
    end
    for index, ids in ipairs(def.tokens) do
        for n, id in ipairs(ids) do
            assert(def.slots[index] and not items[id] and def.tokenGroups[n], "Invalid tier token")
            items[id]={slot=def.slots[index], classes=def.tokenGroups[n], tier=def.id}
        end
    end
    self.tierCatalog[def.id]=def
    self.tierCatalogOrder[#self.tierCatalogOrder+1]=def.id
end
A:RegisterTier({id="s1t1", label="Season 1 - Tier 1", slots={1,2,3,4,5,6},
    raids={["barrow deeps"]=true,["the barrow deeps"]=true,["hyjal summit"]=true,["the battle for mount hyjal"]=true,["the battle of mount hyjal"]=true,
        ["mount hyjal"]=true,["onyxia's lair"]=true,["onyxia"]=true},
    sets=sets,tokens=tokens,tokenGroups=tokenGroups})

function A:TierSlotName(slot) return slotNames[slot] end
function A:TierMaskHas(mask, slot)
    return type(mask)=="number" and math.floor(mask/2^(slot-1))%2==1
end
function A:ValidTierMask(id, mask)
    local def=self.tierCatalog[id]
    if not def or type(mask)~="number" or mask%1~=0 or mask<0 or mask>def.allowedMask then return false end
    for slot=1,#slotNames do
        if self:TierMaskHas(mask,slot) and not def.slotSet[slot] then return false end
    end
    return true
end
function A:TierMaskCount(id,mask)
    local n=0
    for _, slot in ipairs(self.tierCatalog[id].slots) do if self:TierMaskHas(mask,slot) then n=n+1 end end
    return n
end
function A:TierAwardItem(link)
    local id = type(link)=="string" and tonumber(link:match("item:(%d+)"))
    return id and items[id]
end

function A:TierAwardHistory()
    local history = NauseRaidToolsDB and NauseRaidToolsDB.history
    if not history then return {} end
    local cache = self.tierAwardHistory
    if cache and cache.source==history and cache.count==#history then return cache.players end
    local players, seen = {}, {}
    for _, record in ipairs(history) do
        local entry = self:TierAwardItem(record.item)
        local reason = record.awardReason
        if entry and record.winner and record.key and not seen[record.key]
            and reason~="Disenchant" and not self:IsGuildBankHistory(record) then
            seen[record.key] = true
            local awards = players[record.winner] or {}
            players[record.winner] = awards
            awards[#awards+1] = {entry=entry, link=record.item}
        end
    end
    self.tierAwardHistory = {source=history, count=#history, players=players}
    return players
end

-- A zero means the raider confirmed this slot contains no recognised Tier 1.
-- Missing values are unknown, not zero. Links in ordinary comparisons remain
-- a fallback for older clients; compact tier IDs need only be sent on changes.
function A:TierSoloFixture(player,tierID)
    if not self:IsSoloTest() then return end
    local class=player=="Warrior-Test" and "WARRIOR" or player=="Priest-Test" and "PRIEST"
    local def=self.tierCatalog[tierID]
    if not class or not def then return end
    local set
    for _,candidate in ipairs(def.sets) do if candidate[2]==class then set=candidate;break end end
    if not set then return end
    local fixture={mask=0,observed={known=#def.slots,pieces={},checked={}},awards={}}
    for n,slot in ipairs(def.slots) do
        fixture.observed.checked[slot]=true
        if n<=4 then fixture.mask=fixture.mask+2^(slot-1) end
        if n<=2 and set[3][n] then
            fixture.observed.pieces[slot]={entry=items[set[3][n]]}
        end
        if n==3 and set[3][n] then
            fixture.awards[1]={entry=items[set[3][n]],link="Sample tier award"}
        end
    end
    return fixture
end

function A:TierAwardsForCandidate(player,tierID,history)
    if not self:IsSoloTest() then return history end
    local result={}
    for _,award in ipairs(history or {}) do result[#result+1]=award end
    local fixture=self:TierSoloFixture(player,tierID)
    for _,award in ipairs(fixture and fixture.awards or {}) do result[#result+1]=award end
    -- Test awards are local to the simulated session and never enter history.
    for _,item in ipairs(self.state and self.state.items or {}) do
        if item.status=="awarded" and item.winner==player then
            local entry=self:TierAwardItem(item.link)
            if entry then result[#result+1]={entry=entry,link=item.link} end
        end
    end
    return result
end

function A:TierEquipped(player, tierID)
    local def=self.tierCatalog[tierID or self.tierCatalogOrder[1]]
    local snapshot=self.state and self.state.equipmentSnapshots and self.state.equipmentSnapshots[player]
    local observed={known=0,pieces={},checked={}}
    if not def then return observed end
    if self:IsSoloTest() then
        if player==self.me and self.CaptureLocalTierIDs then
            snapshot={tier=self:CaptureLocalTierIDs(def.id)}
        else
            local fixture=self:TierSoloFixture(player,def.id)
            if fixture then return fixture.observed end
        end
    end
    for _, index in ipairs(def.slots) do
        local slot=self.tierInventorySlots[index]
        local id=snapshot and snapshot.tier and snapshot.tier[index]
        local link=snapshot and snapshot.slots and snapshot.slots[slot]
        if id~=nil or link~=nil then
            observed.known=observed.known+1;observed.checked[index]=true
            local entry=id~=nil and items[id] or (id==nil and self:TierAwardItem(link))
            if entry and entry.tier==def.id and entry.set and entry.slot==index then
                observed.pieces[index]={entry=entry,link=id==nil and link or nil}
            end
        end
    end
    return observed
end

-- Tokens are interchangeable between role-specific sets. Count unique body
-- slots in this tier only. Award-only slots are historical/potential coverage.
function A:TierProgress(drop,class,awards,awarded,observed,goal)
    if not drop or not class then return end
    if drop.set and drop.set[2]~=class or drop.classes and not drop.classes[class] then return end
    local def=self.tierCatalog[drop.tier]
    if not def then return end
    observed=observed or {known=0,pieces={},checked={}}
    local mask=type(goal)=="table" and goal.mask or nil
    if not self:ValidTierMask(def.id,mask) then mask=nil end
    local covered,equipped,awardSlots={},{},{}
    for _,award in ipairs(awards or {}) do
        local e=award.entry
        if e.tier==def.id and ((e.set and e.set[2]==class) or (e.classes and e.classes[class])) then
            if not awardSlots[e.slot] or e.set then awardSlots[e.slot]=award;covered[e.slot]=award end
        end
    end
    for slot,piece in pairs(observed.pieces) do
        if piece.entry.tier==def.id and piece.entry.set[2]==class then equipped[slot]=piece;covered[slot]=piece end
    end
    local p={tier=def,slot=drop.slot,awarded=awarded,observed=observed,equipped=equipped,awardSlots=awardSlots,
        covered=covered,mask=mask,goal=goal,equippedCount=0,awardCount=0,count=0,target=0,progress=0,
        equippedTarget=0,awardOnly=0,unknown=0}
    for _,slot in ipairs(def.slots) do
        if equipped[slot] then p.equippedCount=p.equippedCount+1 end
        if awardSlots[slot] then p.awardCount=p.awardCount+1 end
        if covered[slot] then p.count=p.count+1 end
        if mask==nil or self:TierMaskHas(mask,slot) then
            p.target=p.target+1
            if covered[slot] then p.progress=p.progress+1 end
            if equipped[slot] then p.equippedTarget=p.equippedTarget+1
            elseif awardSlots[slot] then p.awardOnly=p.awardOnly+1 end
            if not (observed.checked and observed.checked[slot]) and not covered[slot] then p.unknown=p.unknown+1 end
        end
    end
    p.wanted=mask~=nil and self:TierMaskHas(mask,drop.slot)
    p.duplicate=covered[drop.slot]~=nil
    p.after=p.progress+((p.wanted and not p.duplicate and not awarded) and 1 or 0)
    p.complete=mask~=nil and p.target>0 and p.equippedTarget==p.target
    return p
end

function A:TierProgressLabel(p)
    if not p then return "—" end
    if p.mask==nil then return "Not Set" end
    if p.target==0 then return "0 wanted" end
    if p.unknown==p.target then return "Waiting" end
    return p.progress.."/"..p.target
end

function A:AddTierProgressTooltip(tooltip,p)
    local title=p.mask==nil and "Tier Progress: Not Set" or
        (p.target==0 and "Tier Progress: 0 wanted" or ("Tier Progress: "..p.progress.."/"..p.target))
    tooltip:AddLine(title,1,.82,.45)
    if p.mask==nil then
        tooltip:AddLine("No saved tier goal received.",.75,.75,.75,true)
    end
    for _,slot in ipairs(p.tier.slots) do
        local piece,award=p.equipped[slot],p.awardSlots[slot]
        local wanted=p.mask~=nil and self:TierMaskHas(p.mask,slot)
        local checked=p.observed.checked and p.observed.checked[slot]
        local status,r,g,b
        if piece then status=award and "Equipped + Awarded" or "Equipped";r,g,b=.55,1,.65
        elseif award then status="Awarded";r,g,b=1,.82,.45
        elseif p.mask~=nil and not wanted then status="Not Wanted";r,g,b=.65,.65,.65
        elseif not checked then status="Unknown";r,g,b=.7,.7,.7
        elseif p.mask==nil then status="Not Equipped";r,g,b=.65,.65,.65
        else status="Needed";r,g,b=.85,.85,.85 end
        if p.mask~=nil and not wanted and (piece or award) then status=status.." (not wanted)" end
        tooltip:AddDoubleLine(self:TierSlotName(slot),status,.92,.92,.92,r,g,b)
    end
    if p.unknown>0 and p.mask~=nil then
        tooltip:AddLine("Gear scan incomplete.",.7,.7,.7,true)
    end
    if p.awardCount>0 then tooltip:AddLine("Awarded = NRT history, not confirmed equipped.",.75,.75,.75,true) end
    if p.goal and p.goal.changedInRaid then tooltip:AddLine("Goal changed during this loot session.",1,.72,.35,true) end
    if p.goal and p.goal.sample then tooltip:AddLine("Simulated test player.",.65,.65,.65,true) end
end
