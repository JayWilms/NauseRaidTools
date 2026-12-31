local _,A=...
local function read(fn,...)
    if type(fn)~="function" then return nil,false end
    local ok,value=A.Client:Invoke(fn,...)
    if not ok or (issecretvalue and issecretvalue(value)) then return nil,false end
    return value,true
end
local function baseID(link)
    return type(link)=="string" and link:match("item:(%d+)")
end
local function matchesEvent(constant,...)
    local text,id=_G[constant],_G["LE_GAME_"..constant]
    for i=1,select("#",...) do
        local value=select(i,...)
        if not issecretvalue or not issecretvalue(value) then
            if type(id)=="number" and type(value)=="number" and value==id then return true end
            if type(text)=="string" and text~="" and type(value)=="string" and value==text then return true end
        end
    end
    return false
end
-- Presence is tri-state: false only after a complete readable carried-bag scan.
function A:TradeGUIDPresent(guid)
    if not C_Container or not C_Item or not ItemLocation then return nil end
    for bag=0,math.min(NUM_BAG_SLOTS or 4,5) do
        local count,ok=read(C_Container.GetContainerNumSlots,bag)
        if not ok or type(count)~="number" or count%1~=0 or count<0 or count>100 then return nil end
        for slot=1,count do
            local info,readable=read(C_Container.GetContainerItemInfo,bag,slot)
            if not readable then return nil end
            -- A successfully read empty slot has no item location/GUID.
            -- Some clients error when GetItemGUID is called on that slot.
            if info~=nil then
                if type(info)~="table" then return nil end
                local loc,located=read(function() return ItemLocation:CreateFromBagAndSlot(bag,slot) end)
                if not located or not loc then return nil end
                local id,known=read(C_Item.GetItemGUID,loc)
                if not known or type(id)~="string" or id=="" then return nil end
                if id==guid then return true end
            end
        end
    end
    return false
end
function A:RememberTradeOffer(intent,slot)
    self.tradeOfferSlots=self.tradeOfferSlots or {}
    self.tradeOfferSlots[slot]=self.Copy(intent)
    self.acceptedTrade=nil
end
-- Some clients clear trade slots/accept flags before sending the success event.
-- Preserve the accepted snapshot for that short cleanup transition only.
function A:TradeSlotsCleared()
    for slot=1,6 do
        local link,ok=read(GetTradePlayerItemLink,slot)
        if not ok or link~=nil and link~="" then return false end
    end
    return true
end
function A:CaptureAcceptedTrade(playerAccepted,targetAccepted)
    local prior=self.acceptedTrade
    self.acceptedTrade=nil
    if issecretvalue and (issecretvalue(playerAccepted) or issecretvalue(targetAccepted)) then return end
    if playerAccepted~=1 and playerAccepted~=true and targetAccepted~=1 and targetAccepted~=true then
        if prior and self:TradeSlotsCleared() then
            prior.expires=math.min(prior.expires or math.huge,self.Client:Uptime()+3);self.acceptedTrade=prior
        end
        return
    end
    local partner=self:TradePartner()
    if not partner or not self.state then return end
    local copies,used,matchedSlots={},{},{}
    for slot,intent in pairs(self.tradeOfferSlots or {}) do
        local link,ok=read(GetTradePlayerItemLink,slot)
        if ok and baseID(link) and baseID(link)==baseID(intent.link) and intent.target==partner and self:TradeIntentValid(intent) then
            used[intent.guid]=true;matchedSlots[slot]=true
            copies[#copies+1]={guid=intent.guid,tracked=intent.tracked or self:TrackedByGUID(intent.guid).id,
                expectedRevision=intent.deliveryRevision,expectedAwardRevision=intent.awardRevision,expectedWinner=partner}
        end
    end
    -- Manual drag-and-drop: infer only a unique exact item payload for this
    -- recipient, then independently verify that exact GUID left the bags.
    for slot=1,6 do
        if not matchedSlots[slot] then
            local link,ok=read(GetTradePlayerItemLink,slot)
            local payload=ok and type(link)=="string" and link:match("|H(item:[^|]+)|h")
            if payload then
                local match,count=nil,0
                for _,entry in ipairs(self.state.trackedLoot or {}) do
                    local item=entry.item and self:ItemByID(entry.item)
                    if entry.guid and not used[entry.guid] and not entry.manual and entry.verifiedHolder==true
                        and entry.holder==self.me and entry.delivery~="delivered" and type(entry.link)=="string"
                        and entry.link:match("|H(item:[^|]+)|h")==payload and item and item.status=="awarded" and item.winner==partner then
                        match,count=entry,count+1
                    end
                end
                if count==1 then
                    local item=self:ItemByID(match.item)
                    used[match.guid]=true
                    copies[#copies+1]={guid=match.guid,tracked=match.id,expectedRevision=match.deliveryRevision,expectedAwardRevision=item.awardRevision or 1,expectedWinner=partner}
                end
            end
        end
    end
    if #copies==0 then
        self.tradeConfirmationStatus="No unique tracked offers matched at acceptance"
        return
    end
    self.tradeConfirmationStatus="Accepted "..#copies.." recorded offer(s)"
    self.completionSequence=(self.completionSequence or 0)+1
    self.completionNonce=self.completionNonce or tostring(math.random(100000,999999))
    self.acceptedTrade={sid=self.state.id,target=partner,copies=copies,serial=self.tradeSerial,
        token=tostring(A.Client:ServerTime())..":"..self.completionNonce..":"..self.completionSequence}
end
function A:DeliveryReceiptContextValid(receipt)
    local s=self.state
    local entry=s and receipt.sid==s.id and self:TrackedByID(receipt.tracked)
    local item=entry and entry.item and self:ItemByID(entry.item)
    return entry and entry.guid==receipt.guid and entry.holder==self.me and entry.delivery~="delivered" and
        entry.deliveryRevision==receipt.expectedRevision and item and item.status=="awarded" and item.winner==receipt.expectedWinner and
        (item.awardRevision or 1)==receipt.expectedAwardRevision
end
function A:TradeCompletionEvent(event,...)
    if event=="TRADE_SHOW" then
        if not self.tradeShown then self.acceptedTrade=nil;self.tradeOfferSlots={} end
    elseif event=="TRADE_ACCEPT_UPDATE" then self:CaptureAcceptedTrade(...)
    elseif event=="TRADE_PLAYER_ITEM_CHANGED" or event=="TRADE_TARGET_ITEM_CHANGED" or event=="TRADE_MONEY_CHANGED" then
        -- Changes before closure invalidate acceptance. Do not discard a final
        -- snapshot when the game clears slots while hiding the native frame.
        if self:TradePartner() then
            if self.acceptedTrade and self:TradeSlotsCleared() then
                self.acceptedTrade.expires=math.min(self.acceptedTrade.expires or math.huge,self.Client:Uptime()+3)
            else self.acceptedTrade=nil end
        end
    elseif event=="TRADE_REQUEST_CANCEL" then self.acceptedTrade=nil
    elseif event=="TRADE_CLOSED" then
        if self.acceptedTrade and not self.acceptedTrade.expires then self.acceptedTrade.expires=A.Client:Uptime()+10 end
    elseif event=="UI_INFO_MESSAGE" or event=="UI_ERROR_MESSAGE" then
        for _,failure in ipairs({"ERR_TRADE_CANCELLED","ERR_TRADE_BAG_FULL","ERR_TRADE_TARGET_BAG_FULL","ERR_TRADE_MAX_COUNT_EXCEEDED","ERR_TRADE_TARGET_MAX_COUNT_EXCEEDED","ERR_TRADE_BOUND_ITEM","ERR_TRADE_NOT_ON_TAPLIST"}) do
            if matchesEvent(failure,...) then self.acceptedTrade=nil;return end
        end
        if event~="UI_INFO_MESSAGE" or not matchesEvent("ERR_TRADE_COMPLETE",...) then return end
        local snapshot=self.acceptedTrade
        self.acceptedTrade=nil
        if not snapshot or not self.state or snapshot.sid~=self.state.id or (snapshot.expires and A.Client:Uptime()>snapshot.expires) then
            self.tradeConfirmationStatus="Native trade success without a valid acceptance snapshot"
            return
        end
        self.tradeConfirmationStatus="Native trade success; checking exact bag copies"
        self.pendingTradeReceipts=self.pendingTradeReceipts or {}
        for _,copy in ipairs(snapshot.copies) do
            local receipt=self.Copy(copy)
            receipt.op,receipt.sid,receipt.token="tradeReceipt",snapshot.sid,snapshot.token
            receipt.completedAt=A.Client:ServerTime()
            local key=receipt.token..":"..receipt.guid
            self.pendingTradeReceipts[key]={receipt=receipt,verifyUntil=A.Client:Uptime()+10,retryUntil=A.Client:Uptime()+180,nextSend=0}
        end
        self:TickTradeCompletions()
    elseif event=="BAG_UPDATE_DELAYED" then self:TickTradeCompletions() end
end
-- Save only native-success receipts whose exact GUID has been verified absent.
-- No accepted-but-unverified offer, open trade or automated action is restored.
function A:TradeReceiptJournal()
    local db=NauseRaidToolsDB
    if self~=A or not self.me or type(db)~="table" then return end
    db.pendingTradeReceipts=type(db.pendingTradeReceipts)=="table" and db.pendingTradeReceipts or {}
    db.pendingTradeReceipts[self.me]=type(db.pendingTradeReceipts[self.me])=="table" and db.pendingTradeReceipts[self.me] or {}
    return db.pendingTradeReceipts[self.me]
end

function A:RestoreTradeReceiptJournal()
    local s=self.state
    if not s or self.recoveryPending or self.responseWorldLoading or self.demo then return end
    local journal=self:TradeReceiptJournal()
    if not journal then return end
    local now=A.Client:ServerTime()
    self.pendingTradeReceipts=self.pendingTradeReceipts or {}
    for key,saved in pairs(journal) do
        local receipt=type(saved)=="table" and saved.receipt
        if type(receipt)~="table" or type(saved.expires)~="number" or now>saved.expires
            or saved.historyID~=(s.historyID or s.id) then journal[key]=nil
        elseif not self.pendingTradeReceipts[key] or self.pendingTradeReceipts[key].receipt.sid~=s.id then
            local restored=self.Copy(receipt);restored.sid=s.id
            if self:DeliveryReceiptContextValid(restored) and self:TradeGUIDPresent(restored.guid)~=true then
                self.pendingTradeReceipts[key]={receipt=restored,verified=true,retryUntil=A.Client:Uptime()+math.min(600,saved.expires-now),nextSend=0}
            else journal[key]=nil;self.pendingTradeReceipts[key]=nil end
        end
    end
end

function A:TickTradeCompletions()
    if self.demo or self.recoveryPending or self.responseWorldLoading or not self.state then return end
    local now=A.Client:Uptime()
    local journal=self:TradeReceiptJournal()
    if self.tradeJournalState~=self.state.id then
        self.tradeJournalState=self.state.id
        self:RestoreTradeReceiptJournal()
    end
    if self.acceptedTrade and self.acceptedTrade.expires and now>self.acceptedTrade.expires then self.acceptedTrade=nil end
    for key,pending in pairs(self.pendingTradeReceipts or {}) do
        local receipt=pending.receipt
        local entry=self.state and receipt.sid==self.state.id and self:TrackedByID(receipt.tracked)
        local handover=entry and entry.lastHandover
        local receivedByHandover=entry and entry.delivery=="delivered" and entry.deliveryMethod=="bag_handover"
            and entry.deliveredTo==receipt.expectedWinner and entry.holder==receipt.expectedWinner
            and handover and handover.from==self.me and handover.to==receipt.expectedWinner
            and handover.previousRevision==receipt.expectedRevision and entry.deliveryRevision==receipt.expectedRevision+1
        if entry and entry.delivery=="delivered" and ((entry.deliveryToken==receipt.token and entry.deliveredBy==self.me) or receivedByHandover) then
            self.tradeConfirmationStatus="Delivery receipt confirmed"
            self.pendingTradeReceipts[key]=nil
        elseif not entry and self.state and receipt.sid==self.state.id and self.state.retiredGUIDs and self.state.retiredGUIDs[receipt.guid] then
            self.tradeConfirmationStatus="Confirmed delivery archived by host";self.pendingTradeReceipts[key]=nil
        elseif not self:DeliveryReceiptContextValid(receipt) then self.pendingTradeReceipts[key]=nil
        else
            if not pending.verified then
                pending.verified=self:TradeGUIDPresent(receipt.guid)==false
                if pending.verified and journal then
                    -- Keep verified evidence available across a prolonged
                    -- communications delay, including the recovery period.
                    pending.retryUntil=now+600
                    journal[key]={receipt=self.Copy(receipt),historyID=self.state.historyID or self.state.id,expires=A.Client:ServerTime()+600}
                end
                if not pending.verified and now>pending.verifyUntil then
                    self.tradeConfirmationStatus="Exact bag copy transfer could not be verified"
                    self:Print("Trade finished, but the exact item transfer could not be verified. Delivery stays pending for review.")
                    self.pendingTradeReceipts[key]=nil
                end
            end
            if pending.verified then
                if now>pending.retryUntil then
                    self.tradeConfirmationStatus="Delivery receipt did not synchronize"
                    self:Print("Delivery confirmation has not synchronized. Resync or review the pending item.")
                    self.pendingTradeReceipts[key]=nil
                elseif now>=pending.nextSend then
                    pending.nextSend=now+5
                    self.tradeConfirmationStatus="Exact copy absent; sending delivery receipt"
                    self:Act("tradeReceipt",self.Copy(receipt))
                end
            end
        end
        if journal and not self.pendingTradeReceipts[key] then journal[key]=nil end
    end
end
