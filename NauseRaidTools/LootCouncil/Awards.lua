local _, A = ...

function A:HistoryItemQuality(link, quality)
    if type(quality)=="number" then return quality end
    if self.ItemDetails then
        local details=self:ItemDetails({link=link})
        if details and type(details.quality)=="number" then return details.quality end
    end
    -- Existing records have no quality field. Standard green links remain
    -- identifiable even when the client item cache is cold.
    if type(link)=="string" and link:lower():match("^|cff1eff00|hitem:") then return 2 end
end

function A:PruneGreenHistory()
    local history=NauseRaidToolsDB and NauseRaidToolsDB.history
    if type(history)~="table" then return end
    for i=#history,1,-1 do
        local record=history[i]
        if self:HistoryItemQuality(record.item,record.quality)==2 then table.remove(history,i) end
    end
end

function A:AwardResponseLabel(item, target)
    if item.awardReason then return item.awardReason end
    local response = item.responses[target]
    if response then return self:ResponseLabel(response.choice,item) end
    if not item.automaticAssignment then return "No response" end
end

-- Persist shared presentation metadata, not a viewer's personal colours.
-- Class tokens come from the actual raid unit, never from the item or name.
function A:AwardWinnerClass(name)
    local unit=self.roster and self.roster[name] or (name==self.me and "player")
    if type(unit)~="string" or not self.Client or type(self.Client.Call)~="function" then return end
    if self.Name and self:Name(unit)~=name then return end
    local ok,_,class=self.Client:Call("UnitClass",unit)
    if ok and type(class)=="string" and #class<=16 and class:match("^[A-Z]+$") then return class end
end
function A:AwardResponseColor(item,target)
    local response=item.responses[target]
    local option=not item.awardReason and response and self.ResponseOption and self:ResponseOption(response.choice,item)
    return option and option.color
end
function A:AwardSnapshot(item)
    local totals = self:BallotTotals(item)
    local response = item.responses[item.winner]
    local latest=item.corrections and item.corrections[#item.corrections]
    local saved=latest and latest.to==item.winner and latest or (item.originalAward and item.originalAward.winner==item.winner and item.originalAward)
    local winnerClass=(saved and saved.winnerClass) or self:AwardWinnerClass(item.winner)
    local responseColor=(saved and saved.responseColor) or self:AwardResponseColor(item,item.winner)
    if not item.awardedAt and NauseRaidToolsDB then
        local key = (self.state.historyID or self.state.id) .. ":" .. item.id
        for _, old in ipairs(NauseRaidToolsDB.history or {}) do
            if old.key == key and old.winner == item.winner and old.time then
                return {winner = old.winner, response = old.response or (response and response.choice),responseLabel=old.responseLabel or (old.response and self:ResponseLabel(old.response,item)) or self:AwardResponseLabel(item,item.winner), time = old.time,
                    master = old.master or self.state.master, votes = old.votes or 0, timeSource = old.timeSource or "observed",
                    winnerClass=old.winnerClass or winnerClass,responseColor=old.responseColor or responseColor}
            end
        end
    end
    return {winner = item.winner, response = response and response.choice,responseLabel=self:AwardResponseLabel(item,item.winner),awardReason=item.awardReason,awardNote=item.awardNote,automatic=item.automaticAssignment, time = item.awardedAt or A.Client:ServerTime(),
        master = item.awardedBy or self.state.master, votes = item.awardedVotes or totals[item.winner] or 0,
        timeSource = item.awardedAt and "award" or "observed",winnerClass=winnerClass,responseColor=responseColor}
end

function A:CleanCorrectionReason(reason)
    if type(reason) ~= "string" or #reason > 160 then return nil end
    reason = reason:gsub("[%c|]", " "):match("^%s*(.-)%s*$")
    if reason == "" then return nil end
    return reason
end

function A:ReduceCorrection(sender, p, item)
    if sender ~= self.state.master then return false, "Only the current master looter can correct an award." end
    if item.status ~= "awarded" or item.voting ~= "closed" or not item.winner then return false, "Only a completed award can be corrected." end
    local revision = item.awardRevision or 1
    if p.expectedRevision ~= revision or p.expectedWinner ~= item.winner then return false, "This award changed. Reopen the correction and review the current winner." end
    local target = self:Resolve(p.target)
    if not target or not self.roster[target] or (not item.automaticAssignment and not self:CandidateResponseRevision(item,target)) then return false, "Choose an eligible raider who did not pass." end
    if target == item.winner then return false, "Choose a different winner to make a correction." end
    local reason = self:CleanCorrectionReason(p.reason)
    if not reason then return false, "Enter a correction reason (1–160 bytes)." end
    if #(item.corrections or {}) >= 10 then return false, "Up to 10 corrections per item are supported." end
    item.originalAward = item.originalAward or self:AwardSnapshot(item)
    item.corrections = item.corrections or {}
    local votes = p.awardedVotes
    if votes == nil then votes = self:BallotTotals(item)[target] or 0 end
    item.corrections[#item.corrections + 1] = {
        revision = revision + 1, from = item.winner, to = target, by = sender,
        time = p.awardedAt or A.Client:ServerTime(), reason = reason,
        response = item.responses[target] and item.responses[target].choice,responseLabel=self:AwardResponseLabel(item,target), votes = votes,
        winnerClass=self:AwardWinnerClass(target),responseColor=self:AwardResponseColor(item,target),
    }
    item.winner, item.awardRevision = target, revision + 1
    item.awardedAt, item.awardedBy, item.awardedVotes = p.awardedAt or A.Client:ServerTime(), sender, votes
    self:UpdateDeliveryAward(item, true)
    return true
end

-- A final archive record is independent of the active row and can be
-- imported even when a recipient missed the preceding award/delivery delta.
function A:BuildAwardHistoryRecord(item,previous)
    local s=self.state
    if self.demo or not s or not item.winner then return end
    local tracked=self:TrackedForItem(item)
    local quality=self:HistoryItemQuality(item.link,item.quality or (tracked and tracked.quality))
    if quality==2 then return end
    local record=self:AwardSnapshot(item)
    -- Delayed delivery and archiving may happen after the winner has left.
    -- Reuse only metadata from the same award revision and winner.
    if (not record.winnerClass or (record.response and not record.awardReason and not record.responseColor)) and previous==nil then
        local key=(s.historyID or s.id)..":"..item.id
        for _,old in ipairs(NauseRaidToolsDB and NauseRaidToolsDB.history or {}) do
            if old.key==key then previous=old;break end
        end
    end
    if previous and previous.winner==record.winner and (previous.revision or 1)==(item.awardRevision or 1) then
        record.winnerClass=record.winnerClass or previous.winnerClass
        record.responseColor=record.responseColor or previous.responseColor
    end
    record.delivery,record.deliveryRevision=self.Copy(item.delivery),item.delivery and item.delivery.revision or 0
    record.key,record.item,record.revision=(s.historyID or s.id)..":"..item.id,item.link,item.awardRevision or 1
    record.quality,record.quantity=quality,item.quantity
    record.original=self.Copy(item.originalAward or record)
    record.corrections=self.Copy(item.corrections or {})
    return record
end

-- One stable record per item. Reassignment moves its ownership rather than adding loot.
function A:UpsertAward(item)
    local s = self.state
    if self.demo or not s or not item.winner then return end
    self:InitStorage()
    local tracked=self.TrackedForItem and self:TrackedForItem(item)
    local quality=self:HistoryItemQuality(item.link,item.quality or (tracked and tracked.quality))
    if quality==2 then return end
    local key, revision = (s.historyID or s.id) .. ":" .. item.id, item.awardRevision or 1
    local history, index = NauseRaidToolsDB.history
    for i, record in ipairs(history) do
        if record.key == key then
            if (record.revision or 1) > revision or ((record.revision or 1) == revision and (record.deliveryRevision or 0) >= (item.delivery and item.delivery.revision or 0)) then return end
            index = i; break
        end
    end
    local record=self:BuildAwardHistoryRecord(item,index and history[index] or false)
    if not record then return end
    if index then history[index] = record else history[#history + 1] = record end
    self.tierAwardHistory=nil
    table.sort(history, function(a, b)
        if (a.time or 0) ~= (b.time or 0) then return (a.time or 0) > (b.time or 0) end
        return tostring(a.key) < tostring(b.key)
    end)
    while #history > 500 do table.remove(history) end
end

function A:CorrectionCandidates(item)
    local names = {}
    if item.automaticAssignment then
        for name in pairs(self.roster) do if name~=item.winner then names[#names+1]=name end end
        table.sort(names);return names
    end
    for name in pairs(self.roster) do
        if name ~= item.winner and self:CandidateResponseRevision(item,name) then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

function A:OpenCorrection()
    self:BuildUI()
    local item = self.state and self:ItemByID(self.selectedItem)
    if not self:IsMaster() or not item or item.status ~= "awarded" then return end
    local candidates, target = self:CorrectionCandidates(item), self.selectedCandidate
    local valid = false
    for _, name in ipairs(candidates) do if name == target then valid = true end end
    if not valid then target = candidates[1] end
    self:CloseSettingsDropdown()
    self.correctionContext = {sid = self.state.id, item = item.id, expectedRevision = item.awardRevision or 1, expectedWinner = item.winner, target = target}
    self.ui.correctionReason:SetText("")
    self:RenderCorrection()
    self.ui.correction:Show()
end

function A:CorrectionDropdownChoices()
    local c=self.correctionContext
    local item=c and self.state and c.sid==self.state.id and self:ItemByID(c.item)
    local choices={}
    if not self:IsMaster() or not item or item.status~="awarded" or item.winner~=c.expectedWinner
        or (item.awardRevision or 1)~=c.expectedRevision or #(item.corrections or {})>=10 then return choices end
    for _,name in ipairs(self:CorrectionCandidates(item)) do choices[#choices+1]={name,name} end
    return choices
end

function A:SelectCorrectionCandidate(target)
    for _,choice in ipairs(self:CorrectionDropdownChoices()) do
        if choice[2]==target then self.correctionContext.target=target;self:RenderCorrection();return true end
    end
    self:RenderCorrection()
    return false
end

function A:ReviewCorrection()
    local c = self.correctionContext
    local item = c and self.state and c.sid == self.state.id and self:ItemByID(c.item)
    if not self:IsMaster() or not item or item.winner ~= c.expectedWinner or (item.awardRevision or 1) ~= c.expectedRevision then self:Print("Reopen this award correction to review the current state."); return end
    local reason = self:CleanCorrectionReason(self.ui.correctionReason:GetText())
    if not reason then self:Print("Enter a correction reason (1–160 bytes)."); return end
    if not c.target or not self.roster[c.target] or (not item.automaticAssignment and not self:CandidateResponseRevision(item,c.target)) or c.target == item.winner then self:Print("Choose a different eligible winner."); return end
    local dialog = A:ShowConfirmation("NAUSERAIDTOOLS_CORRECT_AWARD", item.winner, c.target .. "\nReason: " .. reason .. self:AwardEligibilityNotice(item, c.target))
    if dialog then
        dialog.data = self.Copy(c)
        dialog.data.reason = reason
    end
end

-- Response time closes automatically; awarding is the final council decision.
function A:CanAwardCandidate(item,target)
    if not self:IsMaster() or not item or item.status=="awarded" then return false end
    local revision=self:CandidateResponseRevision(item,target)
    if not revision then return false end
    local responsesClosed=item.status=="closed" or (revision~=0 and not self:ResponsePopupRound(item) and self:ResponsesExpired(item))
    return responsesClosed and (item.voting=="open" or item.voting=="closed") or false
end

function A:ReviewAward(target)
    local item=self.state and self:ItemByID(self.selectedItem)
    if not self:CanAwardCandidate(item,target) then return end
    local revision=self:CandidateResponseRevision(item,target)
    local status=revision==0 and "\nNo response recorded." or ""
    local dialog=A:ShowConfirmation("NAUSERAIDTOOLS_AWARD",item.link,target..status..self:AwardEligibilityNotice(item,target))
    if dialog then
        dialog.data={sid=self.state.id,item=item.id,target=target,expectedRound=item.round,
            expectedResponseRound=item.responseRound,expectedResponseRevision=revision}
    end
end

function A:ConfirmAward(context)
    local item=context and self.state and context.sid==self.state.id and self:ItemByID(context.item)
    if not self:CanAwardCandidate(item,context and context.target)
        or context.expectedRound~=item.round or context.expectedResponseRound~=item.responseRound
        or context.expectedResponseRevision~=self:CandidateResponseRevision(item,context.target) then
        self:Print("The award or your permissions changed. Review the item and winner again.")
        return false
    end
    self:PrepareVotingAdvance("award",item,context.target)
    local accepted=self:Act("award",self.Copy(context))
    if accepted==false then self.pendingVotingAdvance=nil end
    return accepted
end
