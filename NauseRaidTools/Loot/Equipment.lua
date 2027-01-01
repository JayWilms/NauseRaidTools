local _, A = ...

local slotsByType = {
    INVTYPE_HEAD = {1}, INVTYPE_NECK = {2}, INVTYPE_SHOULDER = {3},
    INVTYPE_BODY = {4}, INVTYPE_CHEST = {5}, INVTYPE_ROBE = {5},
    INVTYPE_WAIST = {6}, INVTYPE_LEGS = {7}, INVTYPE_FEET = {8},
    INVTYPE_WRIST = {9}, INVTYPE_HAND = {10}, INVTYPE_FINGER = {11, 12},
    INVTYPE_TRINKET = {13, 14}, INVTYPE_CLOAK = {15},
    INVTYPE_WEAPON = {16, 17}, INVTYPE_2HWEAPON = {16, 17},
    INVTYPE_WEAPONMAINHAND = {16}, INVTYPE_WEAPONOFFHAND = {17},
    INVTYPE_SHIELD = {17}, INVTYPE_HOLDABLE = {17},
    INVTYPE_RANGED = {18}, INVTYPE_RANGEDRIGHT = {18}, INVTYPE_THROWN = {18},
    INVTYPE_RELIC = {18}, INVTYPE_TABARD = {19},
}
local names = {[1] = "Head", [2] = "Neck", [3] = "Shoulders", [4] = "Shirt", [5] = "Chest",
    [6] = "Waist", [7] = "Legs", [8] = "Feet", [9] = "Wrists", [10] = "Hands",
    [11] = "Ring 1", [12] = "Ring 2", [13] = "Trinket 1", [14] = "Trinket 2",
    [15] = "Back", [16] = "Main hand", [17] = "Off hand", [18] = "Ranged / relic", [19] = "Tabard"}

-- Tier tokens are miscellaneous items, but the catalog already identifies
-- the slot of the armor they redeem. Reuse stable inventory-slot arrays.
local tokenSlots = {}
for index, slot in ipairs(A.tierInventorySlots or {}) do tokenSlots[index] = {slot} end

function A:ComparisonSlots(item)
    local tier = item and self.TierAwardItem and self:TierAwardItem(item.link)
    if tier and tier.classes and tokenSlots[tier.slot] then return tokenSlots[tier.slot] end
    local d = self:ItemDetails(item)
    if item and self.RecipeIdentity and self:RecipeIdentity(item.link,d.classID,d.subclassID) then return end
    local slot = d.slot
    if not slotsByType[slot] and item and C_Item and type(C_Item.GetItemInfoInstant) == "function" then
        local ok, _, _, _, equip = pcall(C_Item.GetItemInfoInstant, item.link)
        if ok and type(equip) == "string" then slot = equip end
    end
    return slotsByType[slot]
end

function A:EquipmentLink(link)
    if (issecretvalue and issecretvalue(link)) or type(link) ~= "string" or #link > 500 or link:find("[%c]") then return end
    -- Modern client named colours are display markup; keep the validated item hyperlink.
    local named=link:match("^|cn[%w_]+:(|Hitem:[^|]+|h%[[^%]]+%]|h)|r$")
    if named then link=named end
    if link:match("^|c%x%x%x%x%x%x%x%x|Hitem:%d+:[^|]*|h%[[^%]]+%]|h|r$") or
        link:match("^|Hitem:%d+:[^|]*|h%[[^%]]+%]|h$") then return link end
end

-- Read the local player's links only. A missing link can mean an empty slot
-- or inventory data that has not loaded yet.
local function equippedLink(self, slot)
    local ok, link = pcall(GetInventoryItemLink, "player", slot)
    if not ok or (issecretvalue and issecretvalue(link)) then return end
    if link ~= nil then return self:EquipmentLink(link) end
    if type(GetInventoryItemID) == "function" then
        local idOK, id = pcall(GetInventoryItemID, "player", slot)
        if not idOK or (issecretvalue and issecretvalue(id)) or id ~= nil then return end
    end
    return false
end

function A:CaptureEquipment(item)
    local slots = self:ComparisonSlots(item)
    if not slots then return end
    local result = {}
    for _, slot in ipairs(slots) do result[slot] = equippedLink(self, slot) end
    return next(result) and result or nil
end

-- Compare against the host-confirmed cache, never an unsent local snapshot.
-- The compact stamp identifies the observed gear independently of which links
-- need retransmitting; it is not used as evidence of item ownership.
function A:ResponseEquipment(item)
    local gear = self:CaptureEquipment(item)
    if not gear then return nil, nil end
    local cached = self.state and self.state.equipmentSnapshots and self.state.equipmentSnapshots[self.me]
    local delta, stamp = {}, 0
    for slot = 1, #names do
        local link = gear[slot]
        if link ~= nil then
            if not cached or not cached.slots or cached.slots[slot] ~= link then delta[slot] = link end
            local value = slot .. ":" .. tostring(link) .. ";"
            for i = 1, #value do stamp = (stamp * 131 + value:byte(i)) % 2147483647 end
        end
    end
    return next(delta) and delta or nil, stamp
end

local function pendingEquipmentSlots(self)
    local result, tier = {}, {}
    local function add(item)
        for _, slot in ipairs(self:ComparisonSlots(item) or {}) do result[slot] = true end
        local entry=self:TierAwardItem(item.link)
        if entry then tier[entry.tier]=true end
    end
    for _, item in ipairs(self.state.items or {}) do
        if item.status ~= "awarded" then add(item) end
    end
    -- The timer already has the loot's link; start background comparisons before
    -- Queue All instead of competing with the response burst.
    for _, entry in ipairs(self.state.trackedLoot or {}) do
        if self:CanQueueTrackedLoot(entry) and not entry.routePolicy then add(entry) end
    end
    return result, tier
end

local tierSlots = A.tierInventorySlots
local function observedTier(self, slot, index)
    local id
    if type(GetInventoryItemID) == "function" then
        local ok, value = pcall(GetInventoryItemID, "player", slot)
        if ok and not (issecretvalue and issecretvalue(value)) and type(value) == "number" and value > 0 then id = value end
    end
    if not id then
        local link = equippedLink(self, slot)
        if link == nil then return end
        if link == false then return 0 end
        id = tonumber(link:match("item:(%d+)"))
    end
    if not id then return end
    local entry = self:TierAwardItem("item:" .. id)
    return entry and entry.set and entry.slot == index and id or 0
end

-- Solo Test can read the local character without broadcasting snapshots.
function A:CaptureLocalTierIDs(tierID)
    local def=self.tierCatalog[tierID]
    local result={}
    if def then
        for _,index in ipairs(def.slots) do result[index]=observedTier(self,tierSlots[index],index) end
    end
    return result
end

function A:ReduceEquipmentSnapshot(sender, supplied, suppliedTier, suppliedGoals)
    if type(supplied) ~= "table" then return false, "Invalid equipment snapshot." end
    local snapshots = self.state.equipmentSnapshots or {}
    local needed, wantsTier = pendingEquipmentSlots(self)
    local slots, tier, goals = {}, {}, {}
    local wantedSlots={}
    for id in pairs(wantsTier) do for _,slot in ipairs(self.tierCatalog[id].slots) do wantedSlots[slot]=true end end
    for slot, link in pairs(supplied) do
        if not names[slot] or (link ~= false and not self:EquipmentLink(link)) then
            return false, "Invalid equipment snapshot slot."
        end
        if needed[slot] then slots[slot] = link end
    end
    if suppliedTier ~= nil then
        if type(suppliedTier) ~= "table" then return false, "Invalid tier snapshot." end
        for index, id in pairs(suppliedTier) do
            if not tierSlots[index] or type(id) ~= "number" or id % 1 ~= 0 or id < 0 or id > 1000000000 then
                return false, "Invalid tier snapshot slot."
            end
            local entry = id > 0 and self:TierAwardItem("item:" .. id)
            if id > 0 and (not entry or not entry.set or entry.slot ~= index) then
                return false, "Invalid equipped tier item."
            end
            if wantedSlots[index] then tier[index] = id end
        end
    end
    if suppliedGoals~=nil then
        if type(suppliedGoals)~="table" then return false,"Invalid tier goals." end
        for id,mask in pairs(suppliedGoals) do
            if not self:ValidTierMask(id,mask) then return false,"Invalid tier goal." end
            goals[id]=mask
        end
    end
    if not next(slots) and not next(tier) and not next(goals) then return true, nil, true end
    local previous = snapshots[sender]
    local merged = self.Copy(previous and previous.slots or {})
    local mergedTier = self.Copy(previous and previous.tier or {})
    for slot, link in pairs(slots) do merged[slot] = link end
    for index, id in pairs(tier) do mergedTier[index] = id end
    local mergedGoals=self.Copy(previous and previous.goals or {})
    local goalChanged=false
    for id,mask in pairs(goals) do
        local old=mergedGoals[id]
        if not old or old.mask~=mask then
            mergedGoals[id]={mask=mask,changedInRaid=old~=nil,at=self.Client:ServerTime()}
            goalChanged=true
        end
    end
    if not goalChanged and previous and self:SameEquipment(previous.slots, merged)
        and self:SameEquipment(previous.tier or {}, mergedTier) then return true, nil, true end
    for name in pairs(snapshots) do if not self.roster[name] then snapshots[name] = nil end end
    snapshots[sender] = {slots = merged, tier = next(mergedTier) and mergedTier or nil, goals=next(mergedGoals) and mergedGoals or nil,
        at = next(slots) and self.Client:ServerTime() or (previous and previous.at or 0)}
    self.state.equipmentSnapshots = snapshots
    return true
end

function A:TickEquipmentSnapshot()
    local state = self.state
    if not state or self:IsSoloTest() or self.recoveryPending
        or not self.me or not self.roster[self.me] or self.responseWorldLoading
        or not self.Client:ClockReady() or self.Client:Combat() then return end
    local isLeader = self:IsLeader()
    if not isLeader and not state.equipmentSnapshots then return end
    local now = self.Client:Uptime()
    if self.equipmentSnapshotSession == state.id and now < (self.nextEquipmentSnapshot or 0) then return end
    if self.equipmentSnapshotSession~=state.id then self.pendingEquipmentReport=nil end
    self.equipmentSnapshotSession, self.nextEquipmentSnapshot = state.id, now + 5

    local reported = state.equipmentSnapshots and state.equipmentSnapshots[self.me]
    local needed, wantsTier = pendingEquipmentSlots(self)
    local changed, changedTier, changedGoals, size, more = {}, {}, {}, 0, false
    local wantedSlots={}
    local goalTiers=self.Copy(wantsTier)
    local active=self.CurrentRaidTier and self:CurrentRaidTier()
    if active then goalTiers[active]=true end
    for id in pairs(wantsTier) do for _,slot in ipairs(self.tierCatalog[id].slots) do wantedSlots[slot]=true end end
    for id in pairs(goalTiers) do
        local mask=self.LocalTierGoal and self:LocalTierGoal(id)
        local old=reported and reported.goals and reported.goals[id]
        if mask~=nil and (not old or old.mask~=mask) then changedGoals[id]=mask end
    end
    for slot = 1, #names do
        if needed[slot] then
            local link = equippedLink(self, slot)
            if link ~= nil and (not reported or not reported.slots or reported.slots[slot] ~= link) then
                size = size + (link and #link or 0) + 12
                -- Leave room for request metadata under the regular raid packet limit.
                if size > ((next(wantsTier) or next(changedGoals)) and 850 or 1100) then more = true; break end
                changed[slot] = link
            end
        end
    end
    for index, slot in ipairs(tierSlots) do
        if wantedSlots[index] then
            local id = observedTier(self, slot, index)
            if id ~= nil and (not reported or not reported.tier or reported.tier[index] ~= id) then changedTier[index] = id end
        end
    end
    if not next(changed) and not next(changedTier) and not next(changedGoals) then return end

    local data = {op = "equipmentSnapshot", sid = state.id, slots = changed,
        tier = next(changedTier) and changedTier or nil, goals=next(changedGoals) and changedGoals or nil}
    if isLeader then
        self:HostRequest(self.me, data)
    elseif self.leader then
        local pending=self.pendingEquipmentReport
        if pending and pending.sid==state.id and self:SameEquipment(pending.data.slots,data.slots)
            and self:SameEquipment(pending.data.tier,data.tier) and self:SameEquipment(pending.data.goals,data.goals) then
            local status=self:RecoverySendStatus(pending.track)
            if status=="queued" or (status=="sent" and now-pending.track.sentAt<30) then
                self.networkMetrics=self.networkMetrics or {}
                self.networkMetrics.equipmentReportDuplicates=(self.networkMetrics.equipmentReportDuplicates or 0)+1
                return
            end
        end
        local track={createdAt=now}
        if self:Send({kind="request",data=data},self.leader,{key="equipmentSnapshot:"..state.id,recoveryTrack=track}) then
            self.pendingEquipmentReport={sid=state.id,data=data,track=track}
            -- Inspect locally every five seconds for real changes, but do not
            -- resubmit identical unacknowledged batches while still queued.
            self.nextEquipmentSnapshot=now+5
        end
    end
end

function A:CleanEquipment(item, supplied)
    if supplied == nil then return nil, true end -- older response clients
    if type(supplied) ~= "table" then return nil, false end
    local result, count, allowed = {}, 0, {}
    local slots = self:ComparisonSlots(item)
    if slots then for _, slot in ipairs(slots) do allowed[slot] = true end end
    for slot, link in pairs(supplied) do
        count = count + 1
        if count > 2 or type(slot) ~= "number" or slot % 1 ~= 0 or not names[slot] or (slots and not allowed[slot]) then return nil, false end
        if link ~= false and not self:EquipmentLink(link) then return nil, false end
        result[slot] = link
    end
    return result, true
end

function A:SameEquipment(a, b)
    if a == nil or b == nil then return a == b end
    for slot, link in pairs(a) do if b[slot] ~= link then return false end end
    for slot, link in pairs(b) do if a[slot] ~= link then return false end end
    return true
end

function A:ComparisonRows(item, candidate)
    local response = item and item.responses[candidate or ""]
    local equipment = response and response.equipment
    local snapshot = self.state and self.state.equipmentSnapshots and self.state.equipmentSnapshots[candidate or ""]
    local slots = self:ComparisonSlots(item)
    local rows, hasSnapshot, hasGear = {}, false, false
    if not slots then return rows, "Comparison unavailable: item slot not known." end
    for _, slot in ipairs(slots) do
        local link = equipment and equipment[slot]
        if snapshot and snapshot.slots and snapshot.slots[slot] ~= nil and (link == nil or not response or not response.equipmentAt or (snapshot.at or 0) >= response.equipmentAt) then
            link, hasSnapshot = snapshot.slots[slot], true
        end
        hasGear = hasGear or link ~= nil
        rows[#rows + 1] = {slot = slot, label = names[slot], link = self:EquipmentLink(link)}
    end
    if hasSnapshot then return rows, "Current gear reported by the raider's addon." end
    if not hasGear then return {}, "Waiting for this raider's gear snapshot." end
    return rows, "Self-reported when responding" .. (response.equipmentAt and (" at " .. date("%H:%M:%S", response.equipmentAt)) or "") .. ". Resubmit to refresh."
end

function A:AddEquipmentTooltip(tooltip, item, candidate)
    local rows, status = self:ComparisonRows(item, candidate)
    tooltip:AddLine(status, 0.8, 0.8, 0.8, true)
    for _, row in ipairs(rows) do tooltip:AddLine(row.label .. ": " .. (row.link or "Empty or unavailable"), 1, 1, 1, true) end
end

function A:RenderEquipment()
    if not self.ui then return end
    local item = self.state and self:ItemByID(self.selectedItem or 1)
    local rows, status = self:ComparisonRows(item, self.selectedCandidate)
    self.ui.equipmentStatus:SetText(status)
    for i, button in ipairs(self.ui.equipmentRows) do
        local row = rows[i]
        button.link = row and row.link
        button:SetShown(row ~= nil)
        button:SetText(row and (row.label .. ": " .. (row.link or "Empty or unavailable")) or "")
    end
end
