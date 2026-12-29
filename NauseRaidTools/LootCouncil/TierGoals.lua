local _,A=...

function A:TierGoalStorage()
    local name=self:Name("player") or self.me
    if not name or type(NauseRaidToolsDB)~="table" then return end
    local db=NauseRaidToolsDB
    if type(db.tierGoals)~="table" then db.tierGoals={} end
    if type(db.tierGoals[name])~="table" then db.tierGoals[name]={} end
    return db.tierGoals[name]
end
function A:LocalTierGoal(id)
    local storage=self:TierGoalStorage()
    local record=storage and storage[id]
    local mask=type(record)=="table" and record.mask
    if self:ValidTierMask(id,mask) then return mask end
end
function A:SaveTierGoal(id,mask)
    if not self:ValidTierMask(id,mask) then return false end
    local storage=self:TierGoalStorage()
    if not storage then return false end
    storage[id]={mask=mask}
    self.nextEquipmentSnapshot=0
    return true
end
function A:ReportedTierGoal(player,id)
    if self:IsSoloTest() then
        if player==self.me then
            local mask=self:LocalTierGoal(id)
            if mask~=nil then return {mask=mask} end
        else
            local fixture=self:TierSoloFixture(player,id)
            if fixture then return {mask=fixture.mask,sample=true} end
        end
    end
    local snapshot=self.state and self.state.equipmentSnapshots and self.state.equipmentSnapshots[player]
    local value=snapshot and snapshot.goals and snapshot.goals[id]
    if type(value)=="table" and self:ValidTierMask(id,value.mask) then return value end
end

-- Do not prompt just for joining a raid group in town, or for unrelated
-- instances. The raid name is mapped by the explicit tier catalogue.
function A:CurrentRaidTier()
    if not self:IsForever() or not self.Client:InRaid() then return end
    local ok,name,kind=self.Client:Call("GetInstanceInfo")
    if not ok or type(name)~="string" or kind~="raid" then return end
    local zone=name:lower():gsub("^%s+",""):gsub("%s+$","")
    for _,id in ipairs(self.tierCatalogOrder) do
        if self.tierCatalog[id].raids[zone] then return id,zone end
    end
end

-- Persist a visit marker at prompt display (including Escape/reload). Prefer
-- the native group GUID. If not available after login, fall back to raid/day;
-- group departure clears that fallback once the roster is confirmed stable.
function A:TierVisit(id,zone)
    local group=self.assignmentGroupKey
    if type(group)~="string" or group=="" then group=nil end
    local now=self.Client:ServerTime()
    if type(now)~="number" or now<=0 then return end
    return {group=group,zone=zone,day=math.floor(now/86400)}
end
function A:TierVisitSeen(id,visit)
    local store=self:TierGoalStorage()
    local record=store and store[id]
    local old=type(record)=="table" and record.visit
    if type(old)~="table" or old.zone~=visit.zone then return false end
    if old.group and visit.group then return old.group==visit.group end
    return old.day==visit.day
end
function A:MarkTierVisit(id,visit)
    local store=self:TierGoalStorage()
    if not store or not visit or self:LocalTierGoal(id)~=nil then return end
    store[id]={visit=visit}
end
function A:TickTierGoals()
    if self.responseWorldLoading or self.nrtBuildingUI or self.demo or not self.Client:ClockReady() then return end
    local now=self.Client:Uptime()
    if now<(self.nextTierPromptCheck or 0) then return end
    self.nextTierPromptCheck=now+5
    if not self.Client:InRaid() then
        if self.tierWasGrouped then
            self.tierUngroupedAt=self.tierUngroupedAt or now
            if now-self.tierUngroupedAt>=10 then
                local store=self:TierGoalStorage()
                for id,record in pairs(store or {}) do
                    if type(record)=="table" and record.visit and record.mask==nil then store[id]=nil end
                end
                self.tierWasGrouped=nil
            end
        end
        return
    end
    self.tierWasGrouped=true;self.tierUngroupedAt=nil
    if self.Client:Combat() then return end
    local id,zone=self:CurrentRaidTier()
    if not id or self:LocalTierGoal(id)~=nil then return end
    local visit=self:TierVisit(id,zone)
    if not visit or self:TierVisitSeen(id,visit) then return end
    if self.ui and self.ui.tierGoalWindow and self.ui.tierGoalWindow:IsShown() then return end
    if self:ShowTierGoals(id,true) then self:MarkTierVisit(id,visit) end
end
