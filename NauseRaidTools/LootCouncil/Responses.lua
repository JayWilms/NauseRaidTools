local _, A = ...

function A:ValidResponseDuration(value)
    return type(value) == "number" and value % 1 == 0 and (value >= 5 and value <= 600)
end

-- The leader uses the same class test that hides unusable items locally.
-- Unknown data is never a reason to pass, and explicit replies are preserved.
function A:RefreshClassAutoPasses(item,apply)
    if not item or (item.status~="open" and item.status~="closed") then return 0 end
    local count=0
    local details
    for name in pairs(item.responseMembers or {}) do
        local response=item.responses[name]
        if self.roster[name] and (not response or response.autoPass) then
            details = details or self:ItemDetails(item)
            local status=self:ClassEligibility(item,name,details)
            if status=="Restricted" and not response then
                count=count+1
                if apply then
                    self:ApplyResponse(item,name,6,"Auto pass: class restriction.",nil)
                    item.responses[name].autoPass=true
                    if item.noResponse then item.noResponse[name]=nil end
                end
            elseif status=="Eligible" and response and response.autoPass then
                count=count+1
                if apply then
                    item.responses[name]=nil;item.ballotVersion=(item.ballotVersion or 0)+1
                    if item.status=="closed" then item.noResponse=item.noResponse or {};item.noResponse[name]=true end
                end
            end
        end
    end
    return count
end

local popupWait,unsentWait,deliveryGrace=15,120,8

function A:NewResponsePopupRound()
    local s=self.state
    local used={}
    for _,item in ipairs(s.items) do
        if item.responsePopup then used[item.responsePopup]=true end
    end
    s.responsePopups=s.responsePopups or {}
    for id in pairs(s.responsePopups) do
        if not used[id] then s.responsePopups[id]=nil end
    end
    s.nextResponsePopup=(s.nextResponsePopup or 0)+1
    s.responsePopups[s.nextResponsePopup]={releasedAt=self.Client:ServerTime(),ready={}}
    return s.nextResponsePopup
end

function A:ResponsePopupRound(item)
    local rounds=self.state and self.state.responsePopups
    return item and rounds and rounds[item.responsePopup]
end

function A:LocalResponsePopup(item)
    local rounds=self.state and self.responsePopupSession==self.state.id and self.localResponsePopups
    return rounds and item and rounds[item.responsePopup]
end

function A:CanDisplayResponsePopup()
    if self.responseWorldLoading or self.Client:Combat() or not self.Client:ClockReady()
        or not self.me or not (self.roster and self.roster[self.me]) then return false end
    local ok,dead=self.Client:Call("UnitIsDeadOrGhost","player")
    return not (ok and (dead==true or dead==1))
end

function A:MarkResponsePopups(rows)
    if not self.state or not self:CanDisplayResponsePopup() then return end
    -- All eligible items on the popup's card list are available to answer.
    if self.responsePopupSession~=self.state.id then
        self.responsePopupSession,self.localResponsePopups=self.state.id,{}
    end
    local clock,uptime=self:ResponseClock(),self.Client:Uptime()
    for _,row in ipairs(rows) do
        local item=row.item
        local round=self:ResponsePopupRound(item)
        if item.status=="open" and round and not self:PersonalSelection(item) and not self.localResponsePopups[item.responsePopup] then
            local ready=round.ready[self.me]
            local shown=ready and ready.shown or math.ceil(clock)
            self.localResponsePopups[item.responsePopup]={shown=shown,uptime=ready and uptime-math.max(0,clock-shown) or uptime}
            if type(round.releasedAt)=="number" and (not self.lastLocalResponsePopup
                or self.lastLocalResponsePopup.sid~=self.state.id or item.responsePopup>self.lastLocalResponsePopup.round) then
                self.lastLocalResponsePopup={sid=self.state.id,round=item.responsePopup,
                    delay=math.max(0,shown-round.releasedAt),duration=item.responseDuration}
            end
        end
    end
end

function A:TickResponsePopups()
    if not self.state or self.responsePopupSession~=self.state.id or self.responseWorldLoading or self.Client:Combat()
        or not self.Client:ClockReady() then return end
    local pending,open,now={},{},self.Client:Uptime()
    for _,item in ipairs(self.state.items) do
        if item.status=="open" and item.responsePopup then open[item.responsePopup]=true end
    end
    for id,localPopup in pairs(self.localResponsePopups) do
        local round=self.state.responsePopups and self.state.responsePopups[id]
        if not round or not open[id] then self.localResponsePopups[id]=nil
        elseif not round.ready[self.me] and (not localPopup.retry or now>=localPopup.retry) then
            pending[#pending+1]={id,localPopup.shown}
            localPopup.retry=now+5
            if #pending>=8 then break end
        end
    end
    if #pending>0 then self:Act("responsePopupReady",{windows=pending}) end
end

local function validPopupTime(round,shown,now)
    return type(shown)=="number" and shown%1==0 and shown>=round.releasedAt-1 and shown<=now+2
end

function A:AcceptResponsePopupReady(item,sender,shown)
    local round=self:ResponsePopupRound(item)
    if not round or round.ready[sender] then return false end
    local now=self.Client:ServerTime()
    if not validPopupTime(round,shown,now) then return false end
    round.ready[sender]={shown=shown,confirmed=now}
    if self.responseSentSession==self.state.id and not round.sentAt then
        round.sentAt=self.responseSentAt[item.responsePopup]
    end
    return true
end

function A:ReduceResponsePopupReady(sender,windows)
    if type(windows)~="table" or #windows>8 then return false,"Invalid popup confirmation." end
    local open={}
    for _,item in ipairs(self.state.items) do
        if item.status=="open" and item.responsePopup and (item.responseMembers or {})[sender] then
            open[item.responsePopup]=item
        end
    end
    local changed=false
    for _,row in ipairs(windows) do
        if type(row)=="table" and type(row[1])=="number" then
            local item=open[row[1]]
            if item and self:AcceptResponsePopupReady(item,sender,row[2]) then changed=true end
        end
    end
    return true,nil,not changed
end

function A:ResponseSubmissionInTime(item,sender,request)
    local round=self:ResponsePopupRound(item)
    local now=self.Client:ServerTime()
    if not round then return not item.responseDeadline or now<item.responseDeadline end
    local ready=round.ready[sender]
    local shown=ready and ready.shown or request.popupShownAt
    if not validPopupTime(round,shown,now) then return false end
    local submitted=request.responseAt
    return type(submitted)=="number" and submitted%1==0 and submitted>=shown-1
        and submitted<=shown+item.responseDuration+1 and submitted<=now+2
        and now<shown+item.responseDuration+deliveryGrace
end

function A:NoteResponsePopupSent(sid,rounds)
    if not self.state or self.state.id~=sid then return end
    if self.responseSentSession~=sid then
        self.responseSentSession,self.responseSentAt=sid,{}
    end
    local now=self.Client:ServerTime()
    for id in pairs(rounds) do
        self.responseSentAt[id]=self.responseSentAt[id] or now
    end
    for id in pairs(self.responseSentAt) do
        if not self.state.responsePopups[id] then self.responseSentAt[id]=nil end
    end
end

function A:ResponsesExpired(item)
    if item.status~="open" then return false end
    local now=self.Client:ServerTime()
    local round=self:ResponsePopupRound(item)
    if not round then return item.responseDeadline and now>=item.responseDeadline end
    local sent=round.sentAt or (self.responseSentSession==self.state.id and self.responseSentAt[item.responsePopup])
    local waitUntil=sent and sent+popupWait or round.releasedAt+unsentWait
    for name in pairs(item.responseMembers or {}) do
        local ready=round.ready[name]
        local response=item.responses[name]
        if self.roster[name] and not (response and (response.autoPass or item.responseReopened)) then
            if ready then
                if now<ready.shown+item.responseDuration+deliveryGrace then return false end
            elseif not response and now<waitUntil then return false end
        end
    end
    return true
end

function A:PopupResponseStatus(item,name,now)
    local round=self:ResponsePopupRound(item)
    if not round then return end
    if not self.roster[name] then return "Left raid" end
    local ready=round.ready[name]
    if not ready then
        local sent=round.sentAt or (self.responseSentSession==self.state.id and self.responseSentAt[item.responsePopup])
        return item.status=="open" and (not sent or now<sent+popupWait) and "Waiting for popup" or "No popup"
    end
    local remaining=math.max(0,ready.shown+item.responseDuration-now)
    if remaining<=0 then return "Timed out",0 end
    return item.status=="open" and "Answering" or "Closed", remaining
end

function A:PopupResponseSummary(item,now)
    local counts={answered=0,autoPass=0,total=0,answering=0,waiting=0,timedOut=0,longest=0}
    for name in pairs(item.responseMembers or {}) do
        if self.roster[name] then
            local response=item.responses[name]
            if response and response.autoPass then counts.autoPass=counts.autoPass+1
            else
                counts.total=counts.total+1
                if response then counts.answered=counts.answered+1
                else
                    local status,remaining=self:PopupResponseStatus(item,name,now)
                    if status=="Answering" then
                        counts.answering=counts.answering+1
                        counts.longest=math.max(counts.longest,remaining)
                    elseif status=="Waiting for popup" or status=="No popup" then counts.waiting=counts.waiting+1
                    elseif status=="Timed out" then counts.timedOut=counts.timedOut+1 end
                end
            end
        end
    end
    return counts
end

function A:CanRespondToItem(item)
    if not item or item.status~="open" or (item.responseReopened and item.responses[self.me]) then return false end
    local round=self:ResponsePopupRound(item)
    if not round then return not item.responseDeadline or self.Client:ServerTime()<item.responseDeadline end
    local popup=self:LocalResponsePopup(item)
    if popup then return self.Client:Uptime()-popup.uptime<item.responseDuration end
    local ready=round.ready[self.me]
    return not ready or self:ResponseClock()-ready.shown<item.responseDuration
end

function A:StartResponses(item,popupRound)
    item.responseOptions=item.responseOptions or self.Copy(self:ResponseOptions())
    self:ResetBallot(item)
    item.responseRound = (item.responseRound or 0) + 1
    item.responses = {}
    item.responseDuration = self:ValidResponseDuration(self.state.responseDuration) and self.state.responseDuration or self.defaultResponseDuration
    item.responsePopup = popupRound or self:NewResponsePopupRound()
    item.responseReopened = nil
    item.responseDeadline = false
    item.responseMembers, item.noResponse, item.responseCloseReason = {}, {}, false
    for name in pairs(self.roster) do item.responseMembers[name] = true end
    item.status = "open"
    self:StartBallot(item)
    self:RefreshClassAutoPasses(item,true)
end

function A:PendingResponseItems()
    local pending={}
    for _,item in ipairs(self.state and self.state.items or {}) do
        if (item.status=="open" or item.status=="closed") and not item.automaticAssignment then
            for name in pairs(item.responseMembers or {}) do
                if self.roster[name] and not item.responses[name] then
                    pending[#pending+1]=item
                    break
                end
            end
        end
    end
    return pending
end

function A:ReopenPendingResponses(sender,request)
    if sender~=self.state.master or self.state.masterBlocked or self.Client:Combat() then
        return false,"Only the Master Looter can reopen pending responses outside combat."
    end
    local pending=self:PendingResponseItems()
    if #pending==0 then return false,"No unawarded items have pending responses." end
    local round=self:NewResponsePopupRound()
    request.reopened={}
    for _,item in ipairs(pending) do
        item.status,item.responseCloseReason,item.noResponse="open",false,{}
        item.responseDeadline,item.responsePopup,item.responseReopened=false,round,true
        item.responseRound=(item.responseRound or 0)+1
        if item.voting=="closed" then
            item.voting,item.closedResults="open",false
            item.ballotVersion=(item.ballotVersion or 0)+1
            request.reopened[item.id]=true
        end
    end
    return true
end

function A:FinishResponses(item, reason)
    self:RefreshClassAutoPasses(item,true)
    item.status, item.responseCloseReason = "closed", reason
    item.noResponse = {}
    for name in pairs(item.responseMembers or {}) do
        if not item.responses[name] then item.noResponse[name] = true end
    end
    item.deadline = false -- No final voting deadline: award finalises the decision.
end

function A:CanChangeCandidateResponse(item, target)
    return item and (item.status == "open" or item.status == "closed")
        and type(target) == "string" and self.roster[target]
        and (item.responses[target] or (item.responseMembers and item.responseMembers[target])
            or (item.noResponse and item.noResponse[target]))
end

function A:ReduceResponseOverride(sender, item, request)
    if sender ~= self.state.master or self.state.masterBlocked then
        return false, "Only the Master Looter can change a raider's response."
    end
    local target = request.target
    if not self:CanChangeCandidateResponse(item,target) then return false, "Choose a current candidate on unawarded loot." end
    local previous = item.responses[target]
    if request.responseRound ~= item.responseRound or request.expectedRevision ~= (previous and previous.revision or 0) then
        return false, "The response changed. Reopen the menu and review the current response."
    end
    local option = type(request.choice) == "number" and self:ResponseOption(request.choice,item)
    if not option or not option.enabled then return false, "Choose an enabled response." end
    if previous and previous.choice == request.choice then return true, nil, true end
    local note = previous and not previous.autoPass and previous.note or ""
    local beforeVersion=item.ballotVersion
    self:ApplyResponse(item,target,request.choice,note,previous and previous.equipment,previous and previous.equipmentStamp)
    if item.voting == "closed" then
        item.closedResults = nil
        self:CloseBallot(item)
        if item.ballotVersion==beforeVersion then item.ballotVersion=beforeVersion+1 end
    end
    local response = item.responses[target]
    response.equipmentAt = previous and previous.equipmentAt or nil
    response.changedBy = sender
    if item.responseMembers then item.responseMembers[target] = true end
    if item.noResponse then item.noResponse[target] = nil end
    return true
end

function A:ApplyResponse(item, player, choice, note, equipment, stamp)
    local old = item.responses[player]
    local same = old and (old.equipmentStamp == nil or stamp == nil) and self:SameEquipment(old.equipment, equipment)
    if old and old.equipmentStamp ~= nil and stamp ~= nil then same = old.equipmentStamp == stamp end
    if old and old.choice == choice and old.note == note and same then return end
    item.responses[player] = {choice = choice, note = note, revision = (old and old.revision or 0) + 1,
        equipment = equipment, equipmentStamp = stamp, equipmentAt = equipment and A.Client:ServerTime() or nil}
    item.ballotInvalidations = item.ballotInvalidations or {}
    local invalidated=false
    for voter, ballot in pairs(item.ballots) do
        if ballot.choices[player] then
            invalidated=true
            item.ballots[voter] = nil
            item.ballotInvalidations[voter] = "Ballot cleared: " .. player .. " changed their response or equipped-item snapshot. Review and submit again."
        end
    end
    if invalidated then item.ballotVersion = item.ballotVersion + 1 end
end

function A:TrackResponseMembers()
    if not self.state then return end
    for _, item in ipairs(self.state.items) do
        if item.status == "open" then
            item.responseMembers = item.responseMembers or {}
            for name in pairs(self.roster) do item.responseMembers[name] = true end
            self:RefreshClassAutoPasses(item,true)
        end
    end
end

function A:TickResponses()
    if not self:IsLeader() or not self.state then return end
    for _,item in ipairs(self.state.items) do
        if self:RefreshClassAutoPasses(item,false)>0 then
            self:HostRequest(self.me,{op="classAutoPass",sid=self.state.id})
            break
        end
    end
    for _, item in ipairs(self.state.items) do
        if self:ResponsesExpired(item) then
            self:HostRequest(self.me, {op = "expireResponses", sid = self.state.id, item = item.id})
        end
    end
end

-- Smooth interpolation between whole-second server samples. Authority still uses server time.
function A:ResponseClock()
    local wall, localTime = A.Client:ServerTime(), A.Client:Uptime()
    if self.responseWall ~= wall or not self.responseSample then
        self.responseWall, self.responseSample = wall, localTime
    end
    return wall + math.max(0, math.min(0.999, localTime - self.responseSample))
end

function A:ResponseRemaining(item)
    if not item or item.status ~= "open" then return 0 end
    if self:ResponsePopupRound(item) then
        local popup=self:LocalResponsePopup(item)
        return popup and math.max(0,item.responseDuration-(self.Client:Uptime()-popup.uptime)) or item.responseDuration
    end
    if not item.responseDeadline then return 0 end
    return math.max(0, math.min(item.responseDuration or self.defaultResponseDuration, item.responseDeadline - self:ResponseClock()))
end

-- This checks the responding client's collection, including looks learned from another source.
function A:TransmogResponseStatus(item)
    local client=self.Client
    local ok,appearanceID,sourceID=client:Call("C_TransmogCollection.GetItemInfo",item.link)
    if not ok or type(appearanceID)~="number" or appearanceID<=0 or type(sourceID)~="number" or sourceID<=0 then return "unverified" end
    local found,info=client:Call("C_TransmogCollection.GetAppearanceInfoBySource",sourceID)
    local collected=found and type(info)=="table" and info.appearanceIsCollected
    if not found or type(info)~="table" or (issecretvalue and issecretvalue(collected)) or type(collected)~="boolean" then return "unverified" end
    if collected then return "collected","Appearance already collected." end
    local checked,ready,learnable=client:Call("C_TransmogCollection.PlayerCanCollectSource",sourceID)
    if not checked or ready~=true or type(learnable)~="boolean" then return "unverified" end
    if not learnable then return "ineligible","Your character cannot learn this appearance." end
    return "available"
end


function A:RenderResponseCardTimers()
    local u=self.ui
    if not u then return end
    local clockReady=self.Client:ClockReady()
    local available=self:CanDisplayResponsePopup()
    for _,card in ipairs(u.responseCards) do
        local item=card.item
        if item then
            local timed=(item.responseDeadline or self:ResponsePopupRound(item)) and (item.responseDuration or 0)>0
            local remaining=timed and self:ResponseRemaining(item) or 0
            local open=self:CanRespondToItem(item)
            local seconds=math.ceil(remaining)
            local countdown
            if item.status~="open" then
                countdown=item.responseCloseReason=="timer" and "Expired" or "Closed"
            elseif not clockReady then countdown="Clock unavailable"
            elseif not available then countdown="Unavailable"
            elseif not open then countdown=seconds==0 and "Expired" or "Recorded"
            elseif timed then countdown=("%d:%02d"):format(math.floor(seconds/60),seconds%60)
            else countdown="No time limit" end
            if card.countdown:GetText()~=countdown then card.countdown:SetText(countdown) end
            card.bar:SetValue(remaining)
            if not open or not available or not clockReady then card.bar:SetStatusBarColor(.35,.35,.38)
            elseif timed and remaining<=10 then card.bar:SetStatusBarColor(.85,.34,.27)
            elseif timed and remaining<=20 then card.bar:SetStatusBarColor(.95,.6,.1)
            else card.bar:SetStatusBarColor(.77,.60,.34) end
            local canRespond=open==true and clockReady and available
            local canSubmit=canRespond and #card.note:GetText()<=100
            if card.canRespond~=canRespond or card.canSubmit~=canSubmit then
                card.canRespond,card.canSubmit=canRespond,canSubmit
                card.change:SetEnabled(canRespond)
                card.noteToggle:SetEnabled(canRespond)
                for _,control in ipairs(card.buttons) do
                    if control.choice then control:SetEnabled(canSubmit and not control.blocked) end
                end
            end
        end
    end
end
