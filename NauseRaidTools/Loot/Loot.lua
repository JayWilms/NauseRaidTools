local _, A = ...

local function plain(value)
    return not issecretvalue or not issecretvalue(value)
end
local function integer(value, low, high)
    return plain(value) and type(value) == "number" and value == value and value % 1 == 0 and value >= low and value <= high
end
local function invoke(object, method, ...)
    if not object or type(object[method]) ~= "function" then return end
    local ok, value = A.Client:Invoke(object[method], ...)
    if ok and plain(value) then return value end
end
local function pattern(text)
    return text:gsub("([%^%$%(%)%%%.%[%]%*%+%-%?])", "%%%1")
end

local durationUnits = {
    {seconds=86400, spell="DAYS", general="DAYS", english="%d |4day:days;"},
    {seconds=3600, spell="HOURS", general="HOURS", english="%d |4hour:hours:hr:hrs;"},
    {seconds=60, spell="MIN", general="MIN", english="%d |4minute:minutes:min:mins;"},
    {seconds=1, spell="SEC", general="SEC", english="%d |4second:seconds:sec:secs;"},
}
local durationPatterns

local function durationWhitespace(text)
    return text:gsub("\194\160", " "):gsub("\226\128\175", " "):gsub("%s+", " "):lower()
end

local function addDurationPatterns(patterns, format)
    if type(format) ~= "string" then return end
    format = durationWhitespace(format):gsub("%%1%$d", "%%d")
    local prefix, suffix = format:match("^(.-)%%d(.*)$")
    if not prefix or (prefix == "" and suffix == "") or suffix:find("%", 1, true) then return end
    local leading, forms, trailing = suffix:match("^(.-)|4(.-);(.*)$")
    local function add(ending)
        local boundary = ending:match("%a$") and "%f[%A]" or ""
        patterns[#patterns+1] = pattern(prefix) .. "%f[%d](%d+)" .. pattern(ending) .. boundary
    end
    if forms then
        for form in forms:gmatch("[^:]+") do add(leading .. form .. trailing) end
    else
        add(suffix)
    end
end

-- Use the localized spell and general formats. A partial match can turn an
-- hours-long trade timer into a minutes-long one, so every number must parse.
function A:DurationSeconds(text)
    if not plain(text) or type(text) ~= "string" or #text > 1000 then return end
    if not durationPatterns then
        durationPatterns = {}
        local locale = type(GetLocale) == "function" and GetLocale()
        for i, unit in ipairs(durationUnits) do
            local patterns = {}
            durationPatterns[i] = patterns
            for _, name in ipairs({"INT_SPELL_DURATION_" .. unit.spell, "INT_GENERAL_DURATION_" .. unit.general}) do
                addDurationPatterns(patterns, _G[name])
                addDurationPatterns(patterns, _G[name .. "_P1"])
                addDurationPatterns(patterns, _G[name .. "_P2"])
            end
            if locale == "enUS" or locale == "enGB" then addDurationPatterns(patterns, unit.english) end
        end
    end

    local remaining = durationWhitespace(text)
    local total, found = 0, false
    for i, unit in ipairs(durationUnits) do
        for _, matcher in ipairs(durationPatterns[i]) do
            local first, last, value = remaining:find(matcher)
            if first then
                total, found = total + tonumber(value) * unit.seconds, true
                remaining = remaining:sub(1, first-1) .. " " .. remaining:sub(last+1)
                break
            end
        end
    end
    if found and not remaining:find("%d") and integer(total, 0, 604800) then return total end
end

-- Classic clients can lack C_TooltipInfo. Use a separate tooltip populated
-- from this exact bag slot, never the shared tooltip or a generic item link.
function A:ReadLegacyBagTooltip(bag,slot)
    if not UIParent or type(CreateFrame)~="function" then return end
    local ok,lines=self.Client:Invoke(function()
        local tooltip=self.tradeScanTooltip
        if not tooltip then
            tooltip=CreateFrame("GameTooltip","NauseRaidToolsTradeScanTooltip",UIParent,"GameTooltipTemplate")
            self.tradeScanTooltip=tooltip
        end
        tooltip:SetOwner(UIParent,"ANCHOR_NONE")
        tooltip:ClearLines()
        tooltip:SetBagItem(bag,slot)
        local result={}
        local count=tooltip:NumLines()
        if integer(count,0,100) then
            for i=1,count do
                local line=_G["NauseRaidToolsTradeScanTooltipTextLeft"..i]
                local value=line and line:GetText()
                if plain(value) and type(value)=="string" then result[#result+1]={leftText=value} end
            end
        end
        tooltip:Hide()
        return result
    end)
    if self.tradeScanTooltip then self.Client:Invoke(self.tradeScanTooltip.Hide,self.tradeScanTooltip) end
    if ok and type(lines)=="table" then return lines end
end

function A:TradeTimerFromLines(lines)
    local tradeType = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.TradeTimeRemaining
    local format = BIND_TRADE_TIME_REMAINING
    if type(format) == "string" then format = format:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "") end
    local prefix, suffix
    if type(format) == "string" then prefix, suffix = format:match("^(.-)%%s(.*)$") end
    for _, line in ipairs(lines or {}) do
        local text = line.leftText
        if plain(text) and type(text) == "string" then
            text = text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            local content
            if prefix then content = text:match("^" .. pattern(prefix) .. "(.-)" .. pattern(suffix) .. "$") end
            if not content and tradeType and plain(line.type) and line.type == tradeType then content = text end
            if content then
                local seconds = self:DurationSeconds(content)
                if seconds ~= nil then return "timed", seconds end
                return "unknown" -- recognized timer, unsupported duration text
            end
        end
    end
end

function A:ReadTradeTimer(bag, slot, location)
    local data=invoke(C_TooltipInfo,"GetBagItem",bag,slot)
    local kind,seconds
    if type(data)=="table" and type(data.lines)=="table" then
        kind,seconds=self:TradeTimerFromLines(data.lines)
        if kind=="timed" then return kind,seconds end
    end
    local fallback=self:ReadLegacyBagTooltip(bag,slot)
    local legacyKind,legacySeconds=self:TradeTimerFromLines(fallback)
    if legacyKind=="timed" then return legacyKind,legacySeconds end
    if kind=="unknown" or legacyKind=="unknown" then return "unknown" end
    if invoke(C_Item, "IsBound", location) == false then return "unbound" end
    return "unknown" -- no text is not proof that the item expired
end

-- Bag events may arrive several times per second. Reuse a recent timer
-- reading only for the same confirmed local copy in the same bag slot.
-- New copies, fresh handovers, missing/unknown status and due heartbeats
-- always use a real native timer read.
function A:ScanTradeTimer(guid,link,bag,slot,location,known,scanTime)
    self.bagTimerCache=self.bagTimerCache or {}
    local prior=self.bagTimerCache[guid]
    local now=self.Client:ServerTime()
    local interval=known and known.routePolicy and not known.item and 25 or 45
    if known and known.holder==self.me and known.verifiedHolder==true and known.kind~="missing"
        and now-(known.observedAt or 0)<interval and prior and prior.kind==known.kind
        and prior.link==link and prior.bag==bag and prior.slot==slot and scanTime-prior.at>=0 and scanTime-prior.at<8
        and (prior.kind=="unbound" or (prior.kind=="timed" and type(prior.seconds)=="number" and prior.seconds>math.ceil(scanTime-prior.at))) then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.bagTooltipSkips=(self.networkMetrics.bagTooltipSkips or 0)+1
        return prior.kind,prior.kind=="timed" and math.max(0,prior.seconds-math.floor(scanTime-prior.at)) or nil
    end
    local kind,seconds=self:ReadTradeTimer(bag,slot,location)
    self.bagTimerCache[guid]={link=link,bag=bag,slot=slot,kind=kind,seconds=seconds,at=scanTime}
    return kind,seconds
end

-- Read only carried bags. A link is never sufficient evidence of a particular copy.
function A:ReadManualBagItem(bag,slot)
    if not integer(bag,0,math.min(NUM_BAG_SLOTS or 4,5)) or not integer(slot,1,100)
        or not C_Container or not C_Item or not ItemLocation then return end
    local info=invoke(C_Container,"GetContainerItemInfo",bag,slot)
    if type(info)~="table" or not plain(info) or not plain(info.hyperlink) or not plain(info.stackCount) or not plain(info.isLocked) then return end
    local link=self:EquipmentLink(info.hyperlink)
    if not link or info.isLocked or (info.stackCount~=nil and info.stackCount~=1) then return end
    local ok,location=pcall(function() return ItemLocation:CreateFromBagAndSlot(bag,slot) end)
    local guid=ok and invoke(C_Item,"GetItemGUID",location)
    if type(guid)~="string" or #guid>100 or not guid:match("^Item%-[%w%-]+$") then return end
    local kind,seconds=self:ReadTradeTimer(bag,slot,location)
    return {guid=guid,link=link,quality=self:LootQuality(info.hyperlink,info.quality),kind=kind,seconds=seconds,sampledAt=A.Client:ServerTime()}
end

function A:FindManualBagItem(link,guid)
    if not C_Container then return nil,"Bag APIs unavailable. Reopen your bags and try again." end
    local found
    for bag=0,math.min(NUM_BAG_SLOTS or 4,5) do
        local count=invoke(C_Container,"GetContainerNumSlots",bag)
        if not integer(count,0,100) then return nil,"Bag information is unavailable. Try again." end
        for slot=1,count do
            local info=invoke(C_Container,"GetContainerItemInfo",bag,slot)
            local bagLink=type(info)=="table" and self:EquipmentLink(info.hyperlink)
            local sample=bagLink and bagLink:match("|H(item:[^|]+)|h")==link:match("|H(item:[^|]+)|h") and self:ReadManualBagItem(bag,slot)
            if sample and sample.link:match("|H(item:[^|]+)|h")==link:match("|H(item:[^|]+)|h") and (not guid or sample.guid==guid) then
                if found and found.guid~=sample.guid then return nil,"More than one matching copy is in your bags. Shift-click the exact copy to add." end
                found=sample
            end
        end
    end
    if not found then return nil,"That item copy is unavailable in your carried bags. Split stacks into single items and Shift-click an unlocked bag item again." end
    return found
end

function A:TrackedByGUID(guid)
    if type(guid)~="string" then return end
    for _, entry in ipairs(self.state and self.state.trackedLoot or {}) do if entry.guid == guid then return entry end end
end

function A:TrackedForItem(item)
    if item and item.nativeReceipt then
        local entry=self:TrackedByID(item.nativeTrackedID)
        if entry and entry.nativeReceipt and entry.nativeReceipt.token==item.nativeReceipt then return entry end
        return
    end
    return item and item.lootGUID and self:TrackedByGUID(item.lootGUID)
end

-- Queue only unused physical copies, even if a forward pointer is missing.
function A:CanQueueTrackedLoot(entry)
    local s=self.state
    if not s or not entry or not entry.guid or entry.item or (s.retiredGUIDs and s.retiredGUIDs[entry.guid])
        or (entry.delivery and entry.delivery~="unawarded") or entry.deliveredTo then return false end
    if not (self.demo or entry.demo) then
        if entry.routePolicy or not self:LootEligibleForCouncil(entry) then return false end
    end
    for _,item in ipairs(s.items or {}) do if item.lootGUID==entry.guid then return false end end
    return true
end

function A:LootSuggestion(entry)
    return entry and entry.councilSuggestion and self:CanQueueTrackedLoot(entry) and entry.councilSuggestion
end

function A:CanSuggestLoot(entry,sender)
    return not self.recoveryPending and self:IsCouncilMember(sender) and self:CanQueueTrackedLoot(entry)
        and not entry.councilSuggestionDismissed and (not self.demo or entry.demo)
end

function A:ReduceLootSuggestion(sender,p)
    local entry=integer(p.tracked,1,self.limits.maxID) and self:TrackedByID(p.tracked)
    if not entry or entry.guid~=p.guid or not self:CanQueueTrackedLoot(entry) then
        return false,"Choose an unqueued tracked item."
    end
    if p.op=="dismissLootSuggestion" then
        if sender~=self.state.master or self.state.masterBlocked then
            return false,"Only the Master Looter can dismiss suggestions."
        end
        if not entry.councilSuggestion then return true,nil,true end
        entry.councilSuggestion=nil
        entry.councilSuggestionDismissed=true
        return true
    end
    if not self:CanSuggestLoot(entry,sender) then return false,"This loot suggestion is unavailable." end
    local suggestion=entry.councilSuggestion
    if not suggestion then
        suggestion={first=sender,members={}}
        entry.councilSuggestion=suggestion
    end
    if suggestion.members[sender] then return true,nil,true end
    suggestion.members[sender]=true
    return true
end

function A:NotifyLootSuggestions()
    local s=self.state
    local scope=s and (s.historyID or s.id)
    if self.lootSuggestionNoticeScope~=scope then
        self.lootSuggestionNoticeScope=scope
        self.lootSuggestionNotices={}
    end
    if not s or not self:IsMaster() then return end
    for _,entry in ipairs(s.trackedLoot or {}) do
        local suggestion=self:LootSuggestion(entry)
        if suggestion and not self.lootSuggestionNotices[entry.id] then
            self.lootSuggestionNotices[entry.id]=true
            self:Print(suggestion.first.." suggested "..entry.link.." for council. Open Loot to review.")
        end
    end
end

-- A holder change needs both clients' bag evidence for the same physical GUID.
-- Keep claims local to the leader until the old holder confirms absence.
function A:ConfirmBagHandover(entry,claim)
    local now=self.Client:ServerTime()
    if not claim or claim.sender==entry.holder or not self.roster[claim.sender] or claim.kind=="missing"
        or entry.kind~="missing" or entry.verifiedHolder~=true or not entry.observedAt
        or now-entry.observedAt>90 or now-claim.sampledAt>90 or math.abs(entry.observedAt-claim.sampledAt)>90 then return false end
    local from,revision=entry.holder,entry.deliveryRevision or 0
    entry.holder,entry.kind,entry.seconds,entry.observedAt=claim.sender,claim.kind,claim.seconds,claim.sampledAt
    entry.verifiedHolder=true;entry.quality=claim.quality or entry.quality
    entry.maxSeconds=math.max(entry.maxSeconds or 1,claim.seconds or 1)
    entry.deliveryRevision=revision+1
    entry.lastHandover={from=from,to=claim.sender,at=now,previousRevision=revision,evidence="both_bag_scans"}
    entry.deliveryLog=entry.deliveryLog or {}
    if #entry.deliveryLog<25 then
        entry.deliveryLog[#entry.deliveryLog+1]={action="holder transferred",from=from,to=claim.sender,time=now,evidence="both_bag_scans"}
    end
    local item=entry.item and self:ItemByID(entry.item)
    if item and item.status=="awarded" then
        if item.winner==claim.sender then
            entry.delivery,entry.deliveredTo,entry.deliveredAt,entry.deliveredBy="delivered",claim.sender,now,from
            entry.deliveryMethod="bag_handover"
        elseif entry.delivery=="delivered" then entry.delivery="review" end
        self:CopyDeliveryToItem(entry)
    end
    self.lootHandoverCount=(self.lootHandoverCount or 0)+1
    return true
end

function A:HasPendingTradeAward(partner,holder)
    if not partner then return false end
    for _,entry in ipairs(self.state and self.state.trackedLoot or {}) do
        local item=entry.item and self:ItemByID(entry.item)
        if entry.holder==holder and entry.delivery~="delivered" and item
            and item.status=="awarded" and item.winner==partner then return true end
    end
    return false
end

-- A countdown is derived from the original server-time observation, not
-- a stream of new seconds. Only meaningful deviations need immediate traffic.
function A:LootSampleChanged(old,sample,now)
    if not old or old.verifiedHolder~=true or old.kind~=sample.kind or old.link~=sample.link
        or (sample.quality~=nil and old.quality~=sample.quality) then return true end
    if sample.kind=="timed" then
        local predicted=math.max(0,(old.seconds or 0)-math.max(0,now-(old.observedAt or 0)))
        return (sample.seconds==0 and old.seconds~=0) or math.abs(predicted-(sample.seconds or 0))>120
    end
    return false
end

function A:ReduceLoot(sender, p, popupRound)
    local s = self.state
    s.trackedLoot = s.trackedLoot or {}
    if p.op=="tradeReceipt" then
        local entry=integer(p.tracked,1,self.limits.maxID) and self:TrackedByID(p.tracked)
        local item=entry and entry.item and self:ItemByID(entry.item)
        if not entry and type(p.guid)=="string" and s.retiredGUIDs and s.retiredGUIDs[p.guid] then return true,nil,true end
        if entry and entry.manual then return false,"Manual loot has no verified bag copy; confirm delivery through Manage." end
        if not entry or p.guid~=entry.guid or type(p.token)~="string" or #p.token>80 or not p.token:match("^%d+:%d+:%d+$")
            or not integer(p.expectedRevision,0,1000) or not integer(p.expectedAwardRevision,1,1000)
            or not integer(p.completedAt,A.Client:ServerTime()-86400,A.Client:ServerTime()+5) then return false,"Invalid completed-trade receipt." end
        if not item or item.status~="awarded" or item.winner~=p.expectedWinner or (item.awardRevision or 1)~=p.expectedAwardRevision then return false,"The award changed before delivery was recorded." end
        -- A lost acknowledgement can cause a retry. Never duplicate delivery logs.
        if entry.delivery=="delivered" and entry.deliveryToken==p.token and entry.deliveredBy==sender
            and entry.deliveredTo==p.expectedWinner and entry.deliveryMethod=="automatic" and entry.deliveryRevision==p.expectedRevision+1 then return true,nil,true end
        local handover=entry.lastHandover
        if entry.delivery=="delivered" and entry.deliveryMethod=="bag_handover" and handover and handover.from==sender
            and handover.to==item.winner and entry.holder==item.winner and handover.previousRevision==p.expectedRevision
            and entry.deliveryRevision==p.expectedRevision+1 and math.abs(p.completedAt-handover.at)<=30 then return true,nil,true end
        if sender~=entry.holder or sender==item.winner or entry.delivery=="delivered" or p.expectedRevision~=entry.deliveryRevision then return false,"The recorded holder or delivery changed." end
        if #entry.deliveryLog>=25 then return false,"Delivery log is full; review this item manually." end
        entry.deliveryLog[#entry.deliveryLog+1]={action="delivered",method="automatic",evidence="trade_complete",token=p.token,
            from=entry.holder,to=item.winner,by=sender,time=p.completedAt}
        entry.delivery,entry.deliveredTo,entry.deliveredAt,entry.deliveredBy="delivered",item.winner,p.completedAt,sender
        entry.deliveryMethod,entry.deliveryToken="automatic",p.token
        entry.holder,entry.kind,entry.seconds,entry.verifiedHolder=item.winner,"unknown",nil,false
        entry.deliveryRevision=entry.deliveryRevision+1
        self:CopyDeliveryToItem(entry)
        return true
    end
    if p.op == "tradeActivity" then
        if not integer(p.seq, 1, 1000000000) or type(p.active) ~= "boolean" then return false, "Invalid trade activity." end
        s.tradeActivity = s.tradeActivity or {}
        local previous = s.tradeActivity[sender]
        if previous and p.seq <= previous.seq then return false, "Old trade activity." end
        local partner = p.active and self:Resolve(p.partner)
        if p.active then
            local held = self:HasPendingTradeAward(partner,sender)
            if not partner or not held then return false, "No pending award for this trade partner." end
        end
        s.tradeActivity[sender] = {seq = p.seq, active = p.active, partner = partner or nil, time = A.Client:ServerTime()}
        return true
    elseif p.op == "autoCollect" then
        if sender ~= self.leader then return false, "Only the raid leader controls automatic loot collection." end
        s.autoCollect = not s.autoCollect
        local config=self:LootConfiguration();config.collection=s.autoCollect;s.lootConfiguration=config
        if not self.demo then NauseRaidToolsDB.lootConfiguration=self.Copy(config) end
        return true
    elseif p.op == "lootReport" then
        if not integer(p.seq, 1, 1000000000) or type(p.entries) ~= "table" then return false, "Invalid loot report." end
        local now = A.Client:ServerTime()
        if not integer(p.sampledAt, now - 86400, now + 5) then return false, "Invalid reading timestamp." end
        s.lootSequences = s.lootSequences or {}
        if p.seq <= (s.lootSequences[sender] or 0) then return true,nil,true end
        if self.lootHolderClaimsSID~=s.id then self.lootHolderClaimsSID=s.id;self.lootHolderClaims={} end
        for guid,claim in pairs(self.lootHolderClaims) do
            if now-claim.sampledAt>90 or not self:TrackedByGUID(guid) then self.lootHolderClaims[guid]=nil end
        end
        -- Older clients still refresh known timers, but their scans could introduce pre-session items.
        local pickupScoped = p.pickupScoped == true
        local cleaned, seen, count, additions = {}, {}, 0, 0
        for key, value in pairs(p.entries) do
            count = count + 1
            if not integer(key, 1, 80) or count > 80 or type(value) ~= "table" then return false, "Invalid loot report size." end
            if value.kind ~= "timed" and value.kind ~= "unbound" and value.kind ~= "unknown" and value.kind ~= "missing" then return false,"Invalid item reading." end
            if value.kind=="timed" and not integer(value.seconds,0,604800) then return false,"Invalid trade duration." end
            if value.quality~=nil and not integer(value.quality,0,5) then return false,"Invalid item quality." end
            local old,skip
            if value.tracked~=nil then
                if s.compactLootReports~=s.id or not integer(value.tracked,1,self.limits.maxID)
                    or value.guid~=nil or value.link~=nil or value.quality~=nil then return false,"Invalid tracked loot reference." end
                old=self:TrackedByID(value.tracked)
                -- A late heartbeat for an archived ID is harmless. IDs are
                -- never reused within the same transport session.
                if not old then
                    if value.tracked>(s.nextTrackedID or 0) then return false,"Unknown tracked loot reference." end
                    skip=true
                elseif not old.guid or old.manual then return false,"Invalid tracked loot reference."
                else value.guid,value.link,value.quality=old.guid,old.link,old.quality end
            end
            if not skip then
                local guid=value.guid
                if type(guid)~="string" or #guid>100 or #guid<6 or not guid:match("^Item%-[%w%-]+$") or seen[guid] then return false,"Invalid item identity." end
                seen[guid]=true
                if not self:EquipmentLink(value.link) then return false,"Invalid item reading." end
                value.quality=self:LootQuality(value.link,value.quality)
                old=old or self:TrackedByGUID(guid)
                local foreign=old and old.holder~=sender
                if foreign and value.kind~="missing" and not self.roster[sender] then return false,"A fresh bag reading from a current raid member is required." end
                if old and old.link:match("item:(%d+)")~=value.link:match("item:(%d+)") then return false,"An item identity cannot change its base item." end
                local retired=s.retiredGUIDs and s.retiredGUIDs[guid]
                if pickupScoped and not old and not retired and value.kind~="missing" and self:ShouldCollectLoot(value.quality,value.link) then additions=additions+1 end
                cleaned[#cleaned+1]={guid=guid,link=value.link,kind=value.kind,seconds=value.kind=="timed" and value.seconds or nil,old=old,retired=retired,quality=value.quality,foreign=foreign}
            end
        end
        if #s.trackedLoot + additions > 80 then return false, "Active collection is full (80 copies). Archive confirmed deliveries in Loot History." end
        local changed=false
        -- Internal dirty rows are returned by the reducer, never accepted
        -- from the reporter. A handover can also change a linked award.
        local changes={copies={},items={}}
        local function mark(entry,handover)
            changes.copies[entry.id]=true
            if handover and entry.item then changes.items[entry.item]=true end
        end
        p.urgentLootChange=false
        for _, value in ipairs(cleaned) do
            local entry = value.old
            if pickupScoped and not entry and not value.retired and value.kind ~= "missing" and self:ShouldCollectLoot(value.quality,value.link) then
                entry = {id = self:NextIdentity("tracked"), guid = value.guid, link = value.link, holder = sender, quality=value.quality,deliveryRevision = 0, deliveryLog = {}}
                self:CaptureLootPolicy(entry)
                s.trackedLoot[#s.trackedLoot + 1] = entry
            end
            if entry and entry.delivery=="delivered" then
                -- A stale bag report can never undo a confirmed delivery.
            elseif entry and value.foreign then
                -- An old holder's queued absence report may arrive after a
                -- completed handover. Ignore it without rejecting other items.
                if value.kind~="missing" and now-p.sampledAt<=90 then
                    local claim={sender=sender,kind=value.kind,seconds=value.seconds,quality=value.quality,sampledAt=math.min(now,p.sampledAt)}
                    self.lootHolderClaims[value.guid]=claim
                    if self:ConfirmBagHandover(entry,claim) then self.lootHolderClaims[value.guid]=nil;changed=true;p.urgentLootChange=true;mark(entry,true) end
                end
            elseif entry and (not value.old or p.sampledAt>=(entry.observedAt or 0)) and
                (not value.old or self:LootSampleChanged(entry,value,p.sampledAt) or p.sampledAt-(entry.observedAt or 0)>=20) then
                changed=true;mark(entry,false)
                if not value.old or self:LootSampleChanged(entry,value,p.sampledAt) then p.urgentLootChange=true end
                entry.link = value.link
                entry.quality=value.quality or entry.quality
                entry.kind, entry.seconds, entry.observedAt = value.kind, value.seconds, math.min(now, p.sampledAt)
                entry.verifiedHolder = true
                entry.maxSeconds = math.max(entry.maxSeconds or 1, value.seconds or 1)
                local claim=self.lootHolderClaims[value.guid]
                if claim and self:ConfirmBagHandover(entry,claim) then self.lootHolderClaims[value.guid]=nil;p.urgentLootChange=true;mark(entry,true) end
            elseif entry and value.kind=="missing" then
                local claim=self.lootHolderClaims[value.guid]
                if claim and self:ConfirmBagHandover(entry,claim) then self.lootHolderClaims[value.guid]=nil;changed=true;p.urgentLootChange=true;mark(entry,true) end
            end
        end
        if not changed then return true,nil,true end
        s.lootSequences[sender] = p.seq
        return true,nil,nil,changes
    end
    if sender ~= s.master or s.masterBlocked then return false, "Only the current master looter controls loot and delivery records." end
    if p.op=="manualLoot" then return false,"Add Loot now requires a verified bag item. Use the latest addon and Shift-click the item from your bags." end
    if p.op=="bagLoot" then
        local link=self:EquipmentLink(p.link)
        local now=A.Client:ServerTime()
        if not link or type(p.guid)~="string" or #p.guid>100 or not p.guid:match("^Item%-[%w%-]+$")
            or not integer(p.sampledAt,now-30,now+5)
            or (p.kind~="timed" and p.kind~="unbound" and p.kind~="unknown")
            or (p.kind=="timed" and not integer(p.seconds,0,604800)) then return false,"A fresh bag item reading is required." end
        local quality=self:LootQuality(link,p.quality)
        local probe={link=link,quality=quality}
        if not self.demo and not self:LootEligibleForCouncil(probe) and not self:AutomaticLootRule(quality,link) then
            return false,"This item is excluded or not eligible under the raid loot rules."
        end
        if s.retiredGUIDs and s.retiredGUIDs[p.guid] then return false,"That item copy has already been archived." end
        local existing=self:TrackedByGUID(p.guid)
        if existing then
            if existing.holder~=sender or existing.link~=link then return false,"This item copy is already tracked with a different holder or item link." end
            return true -- Detection and manual Add can arrive in either order; never duplicate a copy.
        end
        if #s.trackedLoot>=80 then return false,"Loot is full (80 copies). Archive confirmed deliveries first." end
        s.trackedLoot[#s.trackedLoot+1]={id=self:NextIdentity("tracked"),guid=p.guid,link=link,
            holder=sender,quality=quality,bagAdded=true,demo=self.demo and true or nil,kind=p.kind,
            seconds=p.kind=="timed" and p.seconds or nil,maxSeconds=p.kind=="timed" and math.max(1,p.seconds) or 1,
            observedAt=math.min(now,p.sampledAt),verifiedHolder=true,deliveryRevision=0,deliveryLog={}}
        self:CaptureLootPolicy(s.trackedLoot[#s.trackedLoot])
        return true
    end
    if p.op=="queueLoot" and A.Client:Combat() then return false,"Queue loot after combat." end
    if p.op == "queueLoot" and p.entries ~= nil then
        if p.release ~= true or type(p.entries) ~= "table" then return false, "Invalid loot release." end
        local count, seen, seenGUIDs, canonical = 0, {}, {}, {}
        for key, value in pairs(p.entries) do
            count = count + 1
            -- Also accept the old internal selection shape for local workflows.
            local tracked=type(value)=="table" and value.tracked or value
            if not integer(key, 1, 40) or not integer(tracked, 1, self.limits.maxID) or seen[tracked] then return false, "Invalid loot selection." end
            local entry = self:TrackedByID(tracked)
            if not entry or (type(value)=="table" and entry.guid~=value.guid) or not self:CanQueueTrackedLoot(entry) or seenGUIDs[entry.guid] then return false, "Select only new, unqueued item copies. Awarded or delivered copies cannot be queued again." end
            if self.demo and not entry.demo then return false,"Tests can release simulated loot only." end
            seen[tracked] = true
            seenGUIDs[entry.guid] = true
            canonical[key]={tracked=tracked,guid=entry.guid}
        end
        if count == 0 or count ~= #p.entries or #s.items + count > 40 then return false, "Select loot within the 40 active item limit; archive confirmed deliveries first." end
        for i=1,count do if not canonical[i] then return false,"Invalid loot selection." end end
        -- Validate the complete selection before creating any rounds. Retries cannot reset live items.
        -- Normalize only on the host for announcement and private-vote publication.
        p.entries=canonical
        local round=self:NewResponsePopupRound()
        for _, value in ipairs(p.entries) do
            self:ReduceLoot(sender, {op="queueLoot",tracked=value.tracked,release=true},round)
        end
        return true
    end
    local entry = integer(p.tracked, 1, self.limits.maxID) and self:TrackedByID(p.tracked)
    if not entry then return false, "Select a tracked item." end
    if p.op == "queueLoot" then
        if self.demo and not entry.demo then return false,"Tests can release simulated loot only." end
        if not self:CanQueueTrackedLoot(entry) then return false, "This item copy has already been queued, awarded, delivered or archived." end
        if p.attach then
            local item = integer(p.item, 1, self.limits.maxID) and self:ItemByID(p.item)
            if not item or item.lootGUID or item.link ~= entry.link then return false, "Select an untracked session item with the exact same item link." end
            entry.item, item.lootGUID = item.id, entry.guid
            if item.status == "awarded" then self:UpdateDeliveryAward(item, false) end
        else
            if #s.items >= 40 then return false, "Active queue is full (40 items). Archive confirmed deliveries first." end
            local item = {id = self:NextIdentity("item"), link = entry.link, status = "queued", responses = {}, ballots = {}, voting = "idle", deadline = false, round = 1, ballotVersion = 0, lootGUID = entry.guid}
            s.items[#s.items + 1], entry.item = item, item.id
            if p.release == true then self:StartResponses(item,popupRound);self:SeedSoloTestResponses(item) end
        end
        entry.councilSuggestion,entry.councilSuggestionDismissed=nil,nil
        return true
    end
    if p.expectedRevision ~= entry.deliveryRevision then return false, "This delivery changed. Review it again." end
    if #entry.deliveryLog >= 25 then return false, "Manual changes are limited once this item's delivery log has 25 entries." end
    if p.op == "lootHolder" then
        local holder = self:Resolve(p.target)
        if not holder or holder == entry.holder then return false, "Choose a different current raid member as holder." end
        entry.deliveryLog[#entry.deliveryLog + 1] = {action = "holder", from = entry.holder, to = holder, by = sender, time = A.Client:ServerTime()}
        entry.holder, entry.kind, entry.seconds, entry.verifiedHolder = holder, "unknown", nil, false
    else
        local item = entry.item and self:ItemByID(entry.item)
        if not item or item.status ~= "awarded" or p.expectedWinner ~= item.winner or p.expectedAwardRevision ~= (item.awardRevision or 1) then return false, "The award changed. Review the current winner before confirming delivery." end
        if p.op == "confirmDelivery" then
            if entry.delivery == "delivered" then return false, "Delivery is already confirmed." end
            entry.deliveryLog[#entry.deliveryLog + 1] = {action = "delivered", from = entry.holder, to = item.winner, by = sender, time = A.Client:ServerTime()}
            entry.delivery, entry.deliveredTo, entry.deliveredAt, entry.deliveredBy = "delivered", item.winner, A.Client:ServerTime(), sender
            entry.deliveryMethod="manual"
            entry.holder, entry.kind, entry.seconds, entry.verifiedHolder = item.winner, "unknown", nil, false
        elseif p.op == "reopenDelivery" then
            if entry.delivery ~= "delivered" and entry.delivery ~= "review" then return false, "This delivery is already pending." end
            entry.deliveryLog[#entry.deliveryLog + 1] = {action = "reopened", by = sender, time = A.Client:ServerTime(), to = item.winner}
            entry.delivery = "pending"
        else return false, "Unknown delivery operation." end
    end
    entry.deliveryRevision = entry.deliveryRevision + 1
    self:CopyDeliveryToItem(entry)
    return true
end

function A:CopyDeliveryToItem(entry)
    local item = entry.item and self:ItemByID(entry.item)
    if item then
        item.delivery = {status = entry.delivery or "unawarded", holder = entry.holder, deliveredTo = entry.deliveredTo,
            deliveredAt = entry.deliveredAt, deliveredBy = entry.deliveredBy, method=entry.deliveryMethod,token=entry.deliveryToken,revision = entry.deliveryRevision, log = self.Copy(entry.deliveryLog)}
    end
end

function A:UpdateDeliveryAward(item, correction)
    local entry = self:TrackedForItem(item)
    -- Solo awards have no physical bag copy. Keep their simulated tracking in
    -- the disposable demo state, using an identity that cannot be a real GUID.
    if not entry and self.demo and item.status == "awarded" then
        item.lootGUID = "Demo-" .. self.state.id .. "-" .. item.id
        entry = {id = self:NextIdentity("tracked"), guid = item.lootGUID,
            link = item.link, item = item.id, holder = self.me, demo = true,
            kind = "timed", seconds = 7200, maxSeconds = 7200,
            observedAt = A.Client:ServerTime(), verifiedHolder = true,
            deliveryRevision = 0, deliveryLog = {}}
        self.state.trackedLoot = self.state.trackedLoot or {}
        self.state.trackedLoot[#self.state.trackedLoot + 1] = entry
    end
    if not entry then return end
    local previous = entry.delivery
    entry.delivery = (previous == "delivered" or previous == "review") and "review" or "pending"
    entry.deliveryRevision = entry.deliveryRevision + 1
    entry.deliveryLog[#entry.deliveryLog + 1] = {action = correction and "award corrected" or "awarded", to = item.winner,
        by = item.awardedBy, time = A.Client:ServerTime()}
    self:CopyDeliveryToItem(entry)
end

function A:TradeRemaining(entry)
    if entry.nativeReceipt and entry.delivery=="delivered" then return nil,"Delivered by Master Loot" end
    if entry.manual then return nil,"Unknown — manual item" end
    if entry.verifiedHolder == false or not entry.observedAt then return nil, "Awaiting holder reading" end
    local age = A.Client:ServerTime() - entry.observedAt
    local unit = self.roster[entry.holder]
    local online
    if type(unit) == "string" then
        local ok, connected = pcall(function() return UnitIsConnected(unit) end)
        if ok and plain(connected) then online = connected end
    end
    local simulated = self.demo and entry.demo == true
    if age < 0 or (not simulated and (age > 90 or not unit or online == false)) then return nil, "Stale — awaiting holder" end
    if entry.kind == "missing" then return nil, "Not in holder's bags" end
    if entry.kind == "unbound" then return nil, "Unbound — no BoP timer" end
    if entry.kind ~= "timed" then return nil, "Trade time unknown" end
    local remaining = math.max(0, entry.seconds - age)
    if remaining == 0 then return 0, entry.seconds == 0 and "Timer reports zero" or "Elapsed — refresh needed" end
    return remaining, string.format("~%d:%02d:%02d", math.floor(remaining / 3600), math.floor(remaining / 60) % 60, remaining % 60)
end

-- Remember existing copies when the real session starts, before pickup events.
-- A later loot message must not collect an older identical item from the bags.
function A:PrimeLootBagSnapshot()
    if self.demo or self.responseWorldLoading or self.recoveryPending or not self.state or self.lootBagSnapshotSID==self.state.id then return end
    self.lootBagSnapshotSID=self.state.id
    self.lootBagFirstSeen,self.pendingLootItems={},{}
    self.lootHolderClaimSent={}
    self.lootNewEvidence={}
    self.bagTimerCache={}
    self.lootBagIndex,self.lootBagIndexAt,self.lootBagIndexSID=nil,nil,nil
    if not C_Container or not C_Item or not ItemLocation then return end
    for bag=0,math.min(NUM_BAG_SLOTS or 4,5) do
        local slots=invoke(C_Container,"GetContainerNumSlots",bag)
        if integer(slots,0,100) then for slot=1,slots do
            local ok,location=pcall(function() return ItemLocation:CreateFromBagAndSlot(bag,slot) end)
            local guid=ok and invoke(C_Item,"GetItemGUID",location)
            if type(guid)=="string" then self.lootBagFirstSeen[guid]=-math.huge end
        end end
    end
end

function A:LootEvent(event, ...)
    if event == "BAG_UPDATE_DELAYED" or event == "PLAYER_ENTERING_WORLD" then self.scanLootSoon = true end
    if event ~= "CHAT_MSG_LOOT" or not self.state or self.demo or self.recoveryPending or self.responseWorldLoading then return end
    self:PrimeLootBagSnapshot()
    local text = ...
    if not plain(text) or type(text) ~= "string" then return end
    -- Match localized SELF variants, so another player's loot message cannot seed a bag scan.
    for _, format in pairs({LOOT_ITEM_SELF, LOOT_ITEM_SELF_MULTIPLE,LOOT_ITEM_PUSHED_SELF,LOOT_ITEM_PUSHED_SELF_MULTIPLE}) do
        if type(format) == "string" then
            local prefix, suffix = format:match("^(.-)%%s(.*)$")
            if prefix then
                local ending = pattern(suffix):gsub("%%%%d", "(%%d+)")
                local link,count = text:match("^" .. pattern(prefix) .. "(.-)" .. ending .. "$")
                link = self:EquipmentLink(link)
                if link then
                    if self:LootItemClassification(link)=="quest" then return end
                    local now=A.Client:Uptime()
                    local id=link:match("item:(%d+):")
                    local previous=self.pendingLootItems[id]
                    local quantity=tonumber(count) or 1
                    if not integer(quantity,1,200) then return end
                    self.pendingLootItems[id]={at=previous and previous.expires>=now and previous.at or now,
                        expires=now+30,remaining=quantity+(previous and previous.expires>=now and previous.remaining or 0),
                        claims=previous and previous.expires>=now and previous.claims or {}}
                    self.lootPickupMessages=(self.lootPickupMessages or 0)+1
                    self.scanLootSoon = true
                    return
                end
            end
        end
    end
end

function A:ScanLoot()
    if self.demo or self.recoveryPending or self.responseWorldLoading or not self.state or not A.Client:InRaid() or not self.roster[self.me] then return end
    if not C_Container or not ItemLocation or not C_Item then self.lootScanStatus = "Bag APIs unavailable"; return end
    self:PrimeLootBagSnapshot()
    local scanTime=A.Client:Uptime()
    for id,pending in pairs(self.pendingLootItems) do if pending.expires<scanTime then self.pendingLootItems[id]=nil end end
    self.lootNewEvidence=self.lootNewEvidence or {}
    local knownByGUID={}
    for _,entry in ipairs(self.state.trackedLoot or {}) do
        if type(entry.guid)=="string" and not knownByGUID[entry.guid] then knownByGUID[entry.guid]=entry end
    end
    for guid,proof in pairs(self.lootNewEvidence) do
        if proof.expires<scanTime or knownByGUID[guid] or (self.state.retiredGUIDs and self.state.retiredGUIDs[guid]) then self.lootNewEvidence[guid]=nil end
    end
    local seen, report, complete = {}, {}, true
    local index={}
    local metrics=self.networkMetrics or {};self.networkMetrics=metrics
    metrics.bagFullScans=(metrics.bagFullScans or 0)+1
    for bag = 0, math.min(NUM_BAG_SLOTS or 4, 5) do
        local slots = invoke(C_Container, "GetContainerNumSlots", bag)
        if not integer(slots, 0, 100) then complete = false
        else
        metrics.bagSlotsRead=(metrics.bagSlotsRead or 0)+slots
        for slot = 1, slots do
            local infoOK, info = pcall(function() return C_Container.GetContainerItemInfo(bag, slot) end)
            if not infoOK or not plain(info) then complete = false
            elseif type(info) == "table" then
                local ok, location = pcall(function() return ItemLocation:CreateFromBagAndSlot(bag, slot) end)
                local guid = ok and invoke(C_Item, "GetItemGUID", location)
                local link = plain(info.hyperlink) and self:EquipmentLink(info.hyperlink)
                if type(guid) == "string" and link then
                    seen[guid] = true
                    index[guid]={bag=bag,slot=slot,link=link}
                    local known = knownByGUID[guid]
                    -- Report a physically present known copy even when its
                    -- recorded holder has not synchronized the handover yet.
                    do
                        local firstSeen=self.lootBagFirstSeen[guid]
                        if firstSeen==nil then firstSeen=scanTime;self.lootBagFirstSeen[guid]=firstSeen end
                        local evidence=self.pendingLootItems[link:match("item:(%d+):")]
                        local proof=self.lootNewEvidence[guid]
                        local pending=(proof and proof.link==link) or (evidence and evidence.expires>=scanTime and (evidence.claims[guid] or
                            (evidence.remaining>0 and firstSeen>=evidence.at-5)))
                        local quality = (known or pending) and self:LootQuality(info.hyperlink,plain(info.quality) and info.quality or nil)
                        local single = plain(info.stackCount) and (info.stackCount == nil or info.stackCount == 1)
                        local nativeAssigned=not known and pending and self.IsNativeAutomaticRecipient and self:IsNativeAutomaticRecipient(quality,link)
                        if not nativeAssigned and not (self.state.retiredGUIDs and self.state.retiredGUIDs[guid]) and not self:CorpseReservation(guid,link) and ((known and known.delivery~="delivered") or (not known and single and pending and self:ShouldCollectLoot(quality,link))) then
                            local kind,seconds="unknown",nil
                            if single then kind,seconds=self:ScanTradeTimer(guid,link,bag,slot,location,known,scanTime) end
                            if not known and not proof and evidence and not evidence.claims[guid] then
                                evidence.claims[guid]=true;evidence.remaining=evidence.remaining-1
                                self.lootNewEvidence[guid]={link=link,createdAt=scanTime,expires=scanTime+120}
                                if self.RecordCouncilBatchGUID and self:LootEligibleForCouncil({link=link,quality=quality}) then self:RecordCouncilBatchGUID(link:match("item:(%d+)"),guid) end
                            end
                            report[#report + 1] = {guid = guid, link = link, quality=quality,kind = kind, seconds = seconds}
                        end
                    end
                else complete = false end
            end
        end end
    end
    if complete then
        for _, entry in ipairs(self.state.trackedLoot or {}) do
            if entry.guid and not entry.manual and entry.delivery~="delivered" and entry.holder == self.me and not seen[entry.guid] then report[#report + 1] = {guid = entry.guid, link = entry.link, kind = "missing"} end
        end
    end
    for guid in pairs(self.bagTimerCache or {}) do if not seen[guid] then self.bagTimerCache[guid]=nil end end
    -- Only a complete inventory read may establish a reusable location index.
    if complete then
        self.lootBagIndex,self.lootBagIndexAt,self.lootBagIndexSID=index,scanTime,self.state.id
    else
        self.lootBagIndex,self.lootBagIndexAt,self.lootBagIndexSID=nil,nil,nil
    end
    self.lootScanStatus = complete and "Holder bag scan active" or "Some bag data unavailable"
    self:FinishLootScan(report,scanTime)
end

function A:FinishLootScan(report,scanTime)
    report=self:FilterLootSamples(report,scanTime)
    self.lootLastReportCount=#report
    if #report==0 then return end
    self:SendLootScanReport(report)
end

-- Periodic timer refreshes need not inspect every unrelated inventory slot.
-- Never use this index as proof of absence or evidence of a new pickup. Actual
-- bag/loot events, pending pickup evidence, mismatches and incomplete reads
-- always use the full scanner; a complete sweep every 40s with active
-- copies, or 60s when idle, covers missed events.
function A:RefreshKnownLoot(scanTime)
    if self.demo or self.recoveryPending or self.responseWorldLoading or not self.state
        or not self.Client:InRaid() or not self.roster[self.me] then return false end
    local index=self.lootBagIndex
    if not index or self.lootBagIndexSID~=self.state.id or scanTime-(self.lootBagIndexAt or -60)>=60
        or not C_Container or not C_Item or not ItemLocation
        or next(self.pendingLootItems or {}) or next(self.lootNewEvidence or {}) then return false end
    local report={}
    local metrics=self.networkMetrics or {};self.networkMetrics=metrics
    local inspected=0
    for _,entry in ipairs(self.state.trackedLoot or {}) do
        local guid=entry.guid
        if type(guid)=="string" and entry.delivery~="delivered" and not (self.state.retiredGUIDs and self.state.retiredGUIDs[guid]) then
            if scanTime-self.lootBagIndexAt>=40 then return false end
            local pos=index[guid]
            if pos then
                inspected=inspected+1
                metrics.bagSlotsRead=(metrics.bagSlotsRead or 0)+1
                local infoOK,info=pcall(function() return C_Container.GetContainerItemInfo(pos.bag,pos.slot) end)
                if not infoOK or not plain(info) or type(info)~="table" then return false end
                local ok,location=pcall(function() return ItemLocation:CreateFromBagAndSlot(pos.bag,pos.slot) end)
                local current=ok and invoke(C_Item,"GetItemGUID",location)
                local link=plain(info.hyperlink) and self:EquipmentLink(info.hyperlink)
                if current~=guid or not link or pos.link~=link then return false end
                if not self:CorpseReservation(guid,link) then
                    local quality=self:LootQuality(info.hyperlink,plain(info.quality) and info.quality or nil)
                    local single=plain(info.stackCount) and (info.stackCount==nil or info.stackCount==1)
                    local kind,seconds="unknown",nil
                    if single then kind,seconds=self:ScanTradeTimer(guid,link,pos.bag,pos.slot,location,entry,scanTime) end
                    report[#report+1]={guid=guid,link=link,quality=quality,kind=kind,seconds=seconds}
                end
            elseif entry.holder==self.me and not entry.manual then
                -- The full scan alone can confirm and report a missing copy.
                return false
            end
        end
    end
    metrics.bagTargetedScans=(metrics.bagTargetedScans or 0)+1
    if inspected==0 then metrics.bagIdleSkips=(metrics.bagIdleSkips or 0)+1 end
    self:FinishLootScan(report,scanTime)
    return true
end

-- Keep holder readings flowing even at the active-copy limit. New copies
-- retain their pickup evidence and can be admitted on a later scan after
-- confirmed deliveries are archived; never discard existing timer updates.
function A:SendLootScanReport(report)
    local known,fresh={},{}
    local room=math.max(0,80-#(self.state.trackedLoot or {}))
    for _,sample in ipairs(report) do
        if self:TrackedByGUID(sample.guid) then known[#known+1]=sample
        else fresh[#fresh+1]=sample end
    end
    if #fresh<=room and #report<=80 then self:SendLootSamples(report);return end
    if #known>0 then self:SendLootSamples(known) end
    local admitted={}
    for i=1,math.min(room,#fresh) do admitted[#admitted+1]=fresh[i] end
    if #admitted>0 then self:SendLootSamples(admitted) end
    for i=#admitted+1,#fresh do
        local proof=self.lootNewEvidence and self.lootNewEvidence[fresh[i].guid]
        if proof and proof.createdAt then proof.expires=math.min(proof.createdAt+600,math.max(proof.expires,self.Client:Uptime()+60)) end
    end
    self.lootScanStatus="Tracking limit reached (80 copies); new pickups awaiting room"
end

function A:FilterLootSamples(report,scanTime)
    local now=A.Client:ServerTime()
    if self.lootReportSession~=self.state.id then self.lootReportSession=self.state.id;self.lootReportPending={} end
    local pending=self.lootReportPending or {};self.lootReportPending=pending
    for guid,p in pairs(pending) do
        if scanTime-p.queuedAt>180 or (self.state.retiredGUIDs and self.state.retiredGUIDs[guid]) then pending[guid]=nil end
    end
    local filtered={}
    for _,sample in ipairs(report) do
        local old=self:TrackedByGUID(sample.guid)
        local foreign=old and old.holder~=self.me
        local changed=foreign or self:LootSampleChanged(old,sample,now)
        local interval=(old and old.routePolicy and not old.item) and 30 or 50
        if changed or now-(old and old.observedAt or 0)>=interval then
            local prior=pending[sample.guid]
            local repeatReading=prior and prior.holder==(old and old.holder) and not self:LootSampleChanged(prior.sample,sample,now)
            local status=repeatReading and self:RecoverySendStatus(prior.track)
            local retry=foreign and 10 or 25
            if status=="queued" or (status=="sent" and scanTime-prior.track.sentAt<retry) then
                self.networkMetrics=self.networkMetrics or {}
                self.networkMetrics.lootReportDuplicates=(self.networkMetrics.lootReportDuplicates or 0)+1
            else
                filtered[#filtered+1]=sample
            end
        end
    end
    return filtered
end

function A:CompactLootSample(sample)
    local old=self:TrackedByGUID(sample.guid)
    if self.state.compactLootReports==self.state.id and old and not old.manual and old.link==sample.link
        and (sample.quality==nil or old.quality==sample.quality) then
        return {tracked=old.id,kind=sample.kind,seconds=sample.seconds},true
    end
    return self.Copy(sample),false
end

function A:SendLootSamples(samples)
    if not self.state or #samples==0 or self.recoveryPending or self.responseWorldLoading or not self.Client:ClockReady() then return end
    self.localLootSeq=math.max(self.localLootSeq or 0,(self.state.lootSequences or {})[self.me] or 0)
    if self.lootReportSession~=self.state.id then self.lootReportSession=self.state.id;self.lootReportPending={} end
    self.lootReportPending=self.lootReportPending or {}
    local sampledAt,batch,originals=A.Client:ServerTime(),{},{}
    local function packet(entries)
        return {kind="request",protocol=self.protocol,data={op="lootReport",sid=self.state.id,seq=self.localLootSeq+1,
            sampledAt=sampledAt,pickupScoped=true,entries=entries}}
    end
    local function send()
        local data=packet(batch).data
        self.localLootSeq=data.seq
        local urgent=false
        for _,sample in ipairs(originals) do
            local old=self:TrackedByGUID(sample.guid)
            if not old or old.holder~=self.me or self:LootSampleChanged(old,sample,sampledAt) then urgent=true end
        end
        local track={createdAt=A.Client:Uptime()}
        local sent
        if self:IsLeader() then sent=self:HostRequest(self.me,data)
        elseif self.leader then sent=self:Send({kind="request",data=data},self.leader,{recoveryTrack=track,urgentLoot=urgent}) end
        if sent and not self:IsLeader() then
            for _,sample in ipairs(originals) do
                local copy=self.Copy(sample);copy.observedAt=sampledAt;copy.verifiedHolder=true
                local old=self:TrackedByGUID(sample.guid)
                self.lootReportPending[sample.guid]={sample=copy,holder=old and old.holder,track=track,queuedAt=track.createdAt}
            end
        end
        batch,originals={},{}
    end
    -- Keep the uncompressed raid request below the existing receive limit.
    for _,sample in ipairs(samples) do
        local wire,compact=self:CompactLootSample(sample)
        batch[#batch+1]=wire
        if #self.Encode(packet(batch))>1440 then
            batch[#batch]=nil
            if #batch>0 then send() end
            batch[1]=wire
            if #self.Encode(packet(batch))>1440 then self.lootScanStatus="An item report exceeds the request size limit";return end
        end
        originals[#originals+1]=sample
        if compact then
            self.networkMetrics=self.networkMetrics or {}
            self.networkMetrics.compactLootReadings=(self.networkMetrics.compactLootReadings or 0)+1
        end
    end
    if #batch>0 then send() end
end

function A:TickLoot()
    if not self.state then if self.councilLootPromptContext then self:CloseCouncilLootPrompt() end;return end
    if self.recoveryPending or self.responseWorldLoading then return end
    self:TickLootConfiguration()
    if not self.nrtBuildingUI and self.ui and self.ui.settingsHub and self.ui.settingsHub:IsShown() and self.settingsPage=="Loot Configuration" then self:RenderLootConfigurationUI() end
    if self.TickTradeCompletions then self:TickTradeCompletions() end
    if self.TickAutoArchive then self:TickAutoArchive() end
    if self.ReportTradeActivity then self:ReportTradeActivity() end
    if self.lootScanSID ~= self.state.id then self.lootScanSID, self.nextLootScan, self.localLootSeq = self.state.id, 0, 0;self.scanLootSoon=true end
    local now = A.Client:Uptime()
    if (self.scanLootSoon or now >= (self.nextLootScan or 0)) and now >= (self.lastLootScan or -10) + 2 then
        local forced=self.scanLootSoon
        self.scanLootSoon, self.lastLootScan, self.nextLootScan = false, now, now + 20
        if forced or not self:RefreshKnownLoot(now) then self:ScanLoot() end
    end
    if self.RenderLootWindows then self:RenderLootWindows() end
    if self.TickCouncilLootPrompt then self:TickCouncilLootPrompt() end
end
