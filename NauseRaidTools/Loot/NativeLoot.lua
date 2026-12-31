local _,A=...
local function integer(n,lo,hi) return type(n)=="number" and n==n and n%1==0 and n>=lo and n<=hi end
local function invoke(fn,...)
    local ok,a,b,c,d,e,f,g,h=A.Client:Invoke(fn,...)
    if ok then return a,b,c,d,e,f,g,h end
end
local function itemID(link) return type(link)=="string" and link:match("item:(%d+)") end

-- Council collection selects a holder, never an award winner. It uses the
-- collection switch independently of final automatic assignments.
function A:NativeLootPolicy(quality,link)
    local c=self:LootConfiguration()
    if self:IsLootException(link,c) then return end
    if not integer(quality,0,5) then return end
    -- Collection-only quest/key pickup: the native recipient is always the
    -- Master Looter, never a council candidate or an automatic award target.
    if self:LootItemClassification(link)=="quest" then
        if c.collection and self.state and self.state.autoCollect~=false then return {action="quest",target="@master"} end
        return
    end
    if self:CouncilLootRule(quality,link,c) and self.state.autoCollect~=false then
        return {action="council",target="@master"}
    end
    return self:AutomaticLootRule(quality,link,c)
end

function A:RememberNativeCouncilPickup(data)
    local now=self.Client:Uptime()
    self.pendingLootItems=self.pendingLootItems or {}
    local id=itemID(data.link)
    local old=self.pendingLootItems[id]
    self.pendingLootItems[id]={at=old and old.expires>=now and old.at or now,
        expires=now+30,remaining=data.quantity+(old and old.expires>=now and old.remaining or 0),
        claims=old and old.expires>=now and old.claims or {}}
    if self:LootConfiguration().bossPrompt and self:IsMaster() then
        local native=self:NativeLootState()
        native.batches=native.batches or {}
        local batch=native.batches[native.generation]
        if not batch then
            batch={sid=self.state.id,created=now,expected={},guids={},count=0,closed=false}
            native.batches[native.generation]=batch
        end
        batch.expected[id]=(batch.expected[id] or 0)+data.quantity
        batch.count=batch.count+data.quantity
        -- A confirmed single copy becomes eligible only once a new bag GUID
        -- is observed, and once the host acknowledges that tracked copy.
    end
    self.scanLootSoon=true
end

function A:RecordCouncilBatchGUID(id,guid)
    local n=self.nativeLoot
    if not self:IsMaster() or not n or n.sid~=(self.state and self.state.id) or not id or not self:LootConfiguration().bossPrompt then return end
    n.batches=n.batches or {}
    local match
    for _,batch in pairs(n.batches) do
        if batch.guids[guid] then return end
        if (batch.expected[id] or 0)>0 then
            if match then
                -- Same item in two rapidly opened corpses: never guess which
                -- one belongs to this prompt. The ordinary timer still works.
                batch.ambiguous=true;match.ambiguous=true;return
            end
            match=batch
        end
    end
    if match and not match.ambiguous then
        match.expected[id]=match.expected[id]-1;match.guids[guid]=true
    elseif not match and n.generation>0 and (self.corpseOpen or (n.lastCorpseAt and self.Client:Uptime()-n.lastCorpseAt<=8)) then
        -- A self-loot message plus a new exact bag GUID can also establish
        -- manually collected council loot from this recently opened corpse.
        local batch=n.batches[n.generation]
        if not batch then
            batch={sid=self.state.id,created=self.Client:Uptime(),expected={},guids={},count=0,closed=not self.corpseOpen,closedAt=n.lastCorpseAt}
            n.batches[n.generation]=batch
        end
        if not batch.ambiguous then batch.guids[guid]=true;batch.count=batch.count+1 end
    end
end

function A:TickCouncilLootPrompt()
    local native=self.nativeLoot
    if not native or not native.batches then return end
    if not self.state or native.sid~=self.state.id or not self:IsMaster() or self.state.masterBlocked or not self:LootConfiguration().bossPrompt then
        native.batches={};self:CloseCouncilLootPrompt();return
    end
    if self.Client:Combat() or self.corpseOpen or self.nrtBuildingUI then return end
    if self.ui and self.ui.councilLootPrompt and self.ui.councilLootPrompt:IsShown() then return end
    local now=self.Client:Uptime()
    local chosen,best
    for generation,batch in pairs(native.batches) do
        if batch.ambiguous or now-batch.created>180 then native.batches[generation]=nil
        elseif batch.closed and (not batch.nextCheck or now>=batch.nextCheck) and (not best or generation<best) then chosen,best=batch,generation end
    end
    if not chosen then return end
    local incomplete=false
    for _,remaining in pairs(chosen.expected) do if remaining>0 then incomplete=true;break end end
    if incomplete and now-(chosen.closedAt or chosen.created)<5 then chosen.nextCheck=now+1;return end
    local entries={}
    for guid in pairs(chosen.guids) do
        local entry=self:TrackedByGUID(guid)
        if not entry then
            if now-(chosen.closedAt or chosen.created)<5 then return end
        elseif entry.holder==self.me and not entry.routePolicy and entry.verifiedHolder==true and self:CanQueueTrackedLoot(entry) then
            entries[#entries+1]={tracked=entry.id,guid=guid}
        else chosen.guids[guid]=nil end
    end
    table.sort(entries,function(a,b) return a.tracked<b.tracked end)
    if #entries==0 then
        if not next(chosen.guids) and not incomplete then native.batches[best]=nil
        else chosen.nextCheck=now+2 end
        return
    end
    for _,entry in ipairs(entries) do chosen.guids[entry.guid]=nil end
    if not next(chosen.guids) and not incomplete then native.batches[best]=nil end
    self:ShowCouncilLootPrompt({sid=chosen.sid,queue=entries})
end

-- Receipt contexts intern the repeated, immutable policy/item fields. Each
-- event retains the exact source, quantity, time, slot and award identities.
-- This is lossless: never discard a token or use a collision-prone hash.
local contextFields={"target","link","quality","reason","note","revision"}
local eventFields={"source","slot","quantity","at","item","tracked"}
local function contextKey(r)
    local parts={}
    for _,field in ipairs(contextFields) do
        local value=r[field]
        if field=="quality" or field=="revision" then
            if not integer(value,0,1000000000) then return end
            value=string.format("%.0f",value)
        elseif type(value)~="string" then return end
        parts[#parts+1]=#value..":"..value
    end
    return table.concat(parts)
end
local contextIndices=setmetatable({},{__mode="k"})
local function contextIndex(s)
    local contexts=s.nativeReceiptContexts
    local cache=contextIndices[contexts]
    if not cache or cache.count~=#contexts then
        cache={count=#contexts,keys={}}
        for id,context in ipairs(contexts) do
            local key=type(context)=="table" and contextKey(context)
            if key then cache.keys[key]=id end
        end
        contextIndices[contexts]=cache
    end
    return cache
end
function A:PackNativeReceipt(s,r)
    local key=contextKey(r)
    if not key or not integer(r.quantity,1,10000) or not integer(r.slot,1,40)
        or not integer(r.at,0,10000000000) or type(r.source)~="string" or #r.source>100
        or not r.source:match("^[%w%-]+$") or (r.item~=nil and not integer(r.item,1,1000000000))
        or (r.tracked~=nil and not integer(r.tracked,1,1000000000)) then return end
    -- Do not silently discard any fields from a future/unknown saved format.
    for field in pairs(r) do
        local known=false
        for _,f in ipairs(contextFields) do if field==f then known=true;break end end
        if not known then for _,f in ipairs(eventFields) do if field==f then known=true;break end end end
        if not known then return end
    end
    if s.nativeReceiptContexts~=nil and type(s.nativeReceiptContexts)~="table" then return end
    s.nativeReceiptContexts=s.nativeReceiptContexts or {}
    local contexts=s.nativeReceiptContexts
    local cache=contextIndex(s)
    local id=cache.keys[key]
    if not id then
        -- The wire codec admits at most 10000 keys in a table. Retain the
        -- legacy exact row instead of dropping evidence if this cap is hit.
        if #contexts>=10000 then return end
        local context={}
        for _,field in ipairs(contextFields) do context[field]=r[field] end
        id=#contexts+1;contexts[id]=context;cache.count=id;cache.keys[key]=id
    end
    return string.format("%.0f:%.0f:%.0f:%.0f:%.0f:%.0f:%s",id,r.quantity,r.slot,r.at,r.item or 0,r.tracked or 0,r.source)
end
function A:NativeReceiptRecord(s,token)
    local row=s and s.nativeReceipts and s.nativeReceipts[token]
    if type(row)=="table" then return row end -- older checkpoints
    if type(row)~="string" then return end
    local context,quantity,slot,at,item,tracked,source=row:match("^(%d+):(%d+):(%d+):(%d+):(%d+):(%d+):([%w%-]+)$")
    local c=context and s.nativeReceiptContexts and s.nativeReceiptContexts[tonumber(context)]
    if type(c)~="table" or not contextKey(c) then return end
    local r={quantity=tonumber(quantity),slot=tonumber(slot),at=tonumber(at),source=source}
    item,tracked=tonumber(item),tonumber(tracked)
    if item~=0 then r.item=item end;if tracked~=0 then r.tracked=tracked end
    for _,field in ipairs(contextFields) do r[field]=c[field] end
    return r
end
function A:NativeReceiptMatches(s,p)
    local r=self:NativeReceiptRecord(s,p.token)
    if not r then return false end
    for _,field in ipairs(contextFields) do if r[field]~=p[field] then return false end end
    for _,field in ipairs({"quantity","source","slot","at"}) do if r[field]~=p[field] then return false end end
    return true
end
function A:CompactNativeReceiptLedger(s)
    if type(s.nativeReceipts)~="table" then return end
    for token,row in pairs(s.nativeReceipts) do
        if type(row)=="table" then
            local packed=self:PackNativeReceipt(s,row)
            if packed then s.nativeReceipts[token]=packed end
        end
    end
end
function A:StoreNativeReceipt(s,p,entry)
    local row={target=p.target,link=p.link,quantity=p.quantity,source=p.source,slot=p.slot,
        quality=p.quality,reason=p.reason,note=p.note,revision=p.revision,at=p.at,
        item=entry and entry.item,tracked=entry and entry.id}
    s.nativeReceipts=s.nativeReceipts or {}
    s.nativeReceipts[p.token]=self:PackNativeReceipt(s,row) or row
end

-- Native receipts identify a distribution event, never a physical bag GUID.
function A:ReduceNativeReceipt(sender,p)
    local s=self.state
    if self.demo or s.groupTest or sender~=s.master or s.masterBlocked then return false,"Only the authorised Master Looter records native deliveries." end
    if type(p.token)~="string" or #p.token>100 or not p.token:match("^[%w%-:]+$")
        or not self:EquipmentLink(p.link) or not integer(p.quality,0,5) or not integer(p.quantity,1,10000)
        or type(p.source)~="string" or #p.source>100 or not p.source:match("^[%w%-]+$")
        or not integer(p.slot,1,40) or not integer(p.revision,0,1000000000) or not integer(p.at,0,self.Client:ServerTime()+5)
        or self.Client:ServerTime()-p.at>43200 then return false,"Invalid native delivery record." end
    local previous=s.nativeReceipts and s.nativeReceipts[p.token]
    if previous then
        if not self:NativeReceiptMatches(s,p) then return false,"Conflicting native delivery record." end
        return true,nil,true
    end
    local config=p.revision==(s.lootConfigRevision or 0) and self:LootConfiguration()
        or s.nativePolicyHistory and s.nativePolicyHistory[p.revision]
    local rule=config and config.automatic and config.rules[p.quality+1]
    local route=rule and rule.action=="assign" and self:LootRoute(rule,p.reason)
    if not route or self:PolicyTarget(route)~=p.target
        or (route.note or "")~=p.note then return false,"Native delivery policy requires review." end
    -- Confirmed green utility loot is not council loot or persistent award
    -- history. Keep the idempotency receipt, without consuming active slots.
    if p.quality==2 and (p.reason=="Guild Bank" or p.reason=="Disenchant") then
        self:StoreNativeReceipt(s,p)
        return true,nil,false,{receiptOnly=true}
    end
    if #s.items>=40 or #s.trackedLoot>=80 then return false,"Active loot is full; native delivery recording is pending." end
    local entry={id=self:NextIdentity("tracked"),link=p.link,quality=p.quality,holder=p.target,
        manual=true,verifiedHolder=false,kind="unknown",observedAt=p.at,quantity=p.quantity,
        nativeReceipt={token=p.token,source=p.source,slot=p.slot,at=p.at,quantity=p.quantity},
        deliveryRevision=0,deliveryLog={}}
    local ok,why=self:MakeAutomaticAward(entry,{target=p.target,reason=p.reason,note=p.note,nativeAt=p.at},sender,true)
    if not ok then return false,why end
    entry.deliveryMethod="masterloot_native"
    self:CopyDeliveryToItem(entry)
    self:StoreNativeReceipt(s,p,entry)
    return true
end

function A:RememberNativePolicy()
    if not self.state then return end
    self.state.nativePolicyHistory=self.state.nativePolicyHistory or {}
    self.state.nativePolicyHistory[self.state.lootConfigRevision or 0]=self.Copy(self:LootConfiguration())
end

function A:AckNativeReceipt(sender,p)
    if p.op=="corpseNativeReceipt" and sender~=self.me then
        self:Send({kind="nativeReceiptAck",sid=self.state.id,token=p.token},sender,{key="nativeAck:"..p.token})
    end
end
function A:NativeLootPacket(sender,packet)
    if packet.kind~="nativeReceiptAck" and packet.kind~="nativeReceiptError" then return false end
    if sender==self.leader and self.state and packet.sid==self.state.id
        and type(packet.token)=="string" and self.nativeLoot and self.nativeLoot.pending[packet.token] then
        if packet.kind=="nativeReceiptAck" then self.nativeLoot.pending[packet.token]=nil
        else self:NativeRecordFailure(packet.token,packet.reason) end
    end
    return true
end

function A:NativeRecordFailure(token,reason)
    local result=self.nativeLoot and self.nativeLoot.pending[token]
    if not result then return end
    if not result.needsReview then
        result.needsReview=true
        self.nativeLoot.recordErrors=(self.nativeLoot.recordErrors or 0)+1
        self:Print("A native delivery completed but its history record needs review. Check Settings > Advanced > Help & Diagnostics.")
    end
    result.retryAt=self.Client:Uptime()+30
    self.lootRoutingStatus="Native delivery confirmed; history recording needs review"
end

function A:NativeLootState()
    local sid=self.state and self.state.id
    if not self.nativeLoot or self.nativeLoot.sid~=sid then
        local pending={}
        if sid and type(NauseRaidToolsDB)=="table" then
            local db=NauseRaidToolsDB
            db.nativePendingReceipts=type(db.nativePendingReceipts)=="table" and db.nativePendingReceipts or {}
            local journal=db.nativePendingReceipts
            local history=self.state.historyID or sid
            pending=type(journal[history])=="table" and journal[history] or {}
            journal[history]=pending
            -- Session recovery rotates the transport ID but not the award
            -- history ID. Retain confirmed receipts, never an in-flight give.
            -- Migrate the immediately previous transport bucket from old builds.
            for _,source in ipairs({sid,self.state.recoveredFrom or sid}) do
                local previous=journal[source]
                if source~=history and type(previous)=="table" then
                    for token,result in pairs(previous) do
                        if not pending[token] then pending[token]=result end
                    end
                    journal[source]=nil
                end
            end
            -- Empty buckets from completed sessions carry no evidence.
            for old,rows in pairs(journal) do
                if old~=history and type(rows)=="table" and not next(rows) then journal[old]=nil end
            end
            for token,result in pairs(pending) do
                if type(result)~="table" or type(result.data)~="table" or result.data.token~=token
                    or type(result.data.at)~="number" then pending[token]=nil
                else result.retryAt=nil end
            end
        end
        -- An already-open corpse belongs to the previous transport context.
        -- Require a fresh open before issuing another physical give.
        local oldCorpse=self.nativeLoot and self.corpseOpen and true or nil
        self.nativeLoot={sid=sid,generation=0,serial=0,nonce=tostring(math.random(100000,999999)),
            pending=pending,rejected={},retry={},confirmed=0,failed=0,manualSelection=oldCorpse}
        if oldCorpse then self.lootRoutingStatus="Session changed; close and reopen the corpse before automatic routing" end
    end
    return self.nativeLoot
end

function A:FlushNativeReceipts()
    if not self.state or self.recoveryPending or self.responseWorldLoading or not self:IsMaster() or self.state.masterBlocked then return end
    local native=self:NativeLootState()
    local now=self.Client:Uptime()
    for token,result in pairs(native.pending) do
        if self:NativeReceiptMatches(self.state,result.data) then native.pending[token]=nil
        elseif (not result.owner or result.owner==self.me) and self.Client:ServerTime()-result.data.at>43200 then
            if not result.expired then
                result.expired=true
                self:NativeRecordFailure(token,"Receipt expired; review the native delivery manually.")
            end
        elseif (not result.owner or result.owner==self.me) and (not result.retryAt or now>=result.retryAt) then
            result.retryAt=now+5
            self:Act("corpseNativeReceipt",self.Copy(result.data))
            if self:NativeReceiptMatches(self.state,result.data) then native.pending[token]=nil end
            return -- Recording is background work, independent of handovers.
        end
    end
end

local function total(items,source,id)
    local count=0
    for _,item in ipairs(items) do
        if item.source==source and itemID(item.link)==id then count=count+(item.quantity or 1) end
    end
    return count
end
function A:NativeCorpseContents()
    local n=invoke(GetNumLootItems)
    if not integer(n,0,40) then return end
    local items={}
    for slot=1,n do
        local item=self:NativeCorpseItem(slot,true)
        if item then
            items[#items+1]=item
            if item.quest then
                self.nativeQuestItems=self.nativeQuestItems or {}
                local id=self:LootExceptionItemID(item.link)
                if id then self.nativeQuestItems[id]=true end
            end
        end
    end
    return items
end

function A:ConfirmNativeClear(items)
    local native=self:NativeLootState()
    local attempt=native.active
    if not attempt or not attempt.cleared or not items then return end
    if total(items,attempt.data.source,itemID(attempt.data.link))~=attempt.before-attempt.data.quantity then return end
    native.active=nil
    if attempt.data.action=="quest" then
        -- Confirm the physical slot clear but deliberately create no ledger,
        -- bag pickup claim, receipt, announcement, or distribution batch.
        native.questCollected=(native.questCollected or 0)+attempt.data.quantity
        self.corpseScanSoon=true
        self.lootRoutingStatus="Quest/key item collected; excluded from NRT loot tracking"
        return
    end
    native.confirmed=native.confirmed+1
    attempt.data.at=self.Client:ServerTime()
    if attempt.data.action=="council" then
        self:RememberNativeCouncilPickup(attempt.data)
    else native.pending[attempt.data.token]={data=attempt.data,owner=self.me} end
    self.corpseScanSoon=true
    self.lootRoutingStatus=attempt.data.action=="council" and "Council loot collected by Master Looter; awaiting bag tracking, not awarded"
        or "Master Loot delivery confirmed; records synchronise in the background"
end

-- Native manual loot and NRT automatic routing must never compete for the
-- same corpse. Finish any already-sent receipt, but do not send another
-- award until this corpse closes once a manual Master Loot list is opened.
function A:PauseNativeLootForManualSelection()
    if not self.state or self.demo or self.state.groupTest or not self.corpseOpen
        or not self:IsMaster() or self.state.masterBlocked or self.Client:Combat() then return false end
    local actual,mode=self:ReadGameMaster()
    if actual~=self.me or mode~="game" then return false end
    self:NativeLootState().manualSelection=true
    self.lootRoutingStatus="Manual Master Loot selected; automatic corpse routing pauses until the loot window closes"
    return true
end

-- On Forever, third-party loot windows may call LootSlot without populating
-- the default LootFrame selection. The native Assign Loot menu then has no
-- slot to pass to GetMasterLootCandidate. Only repair a selection when the
-- observed LootSlot call still identifies a real, eligible corpse item.
-- Never replace Blizzard functions or infer a slot from menu position.
function A:NativeManualLootSlot(slot)
    if not self.Client:IsForever() or not self.corpseOpen or not integer(slot,1,40) then return end
    local n=invoke(GetNumLootItems)
    local threshold=invoke(GetLootThreshold)
    if not integer(n,1,40) or slot>n or not integer(threshold,0,5) then return end
    local link=invoke(GetLootSlotLink,slot)
    local _,name,quantity,fourth,fifth,sixth=invoke(GetLootSlotInfo,slot)
    local quality,locked=fifth,sixth
    if integer(fourth,0,5) and type(fifth)=="boolean" then quality,locked=fourth,fifth end
    if not itemID(link) or type(name)~="string" or name=="" or not integer(quantity,1,10000)
        or not integer(quality,threshold,5) or locked then return end
    if not self:PauseNativeLootForManualSelection() then return end
    local frame=LootFrame
    if not frame or not LootFrameMixin then return end
    -- Leave a valid native selection alone, including one made by another
    -- loot UI. Only refresh a previous NRT fallback or fill missing fields.
    local native=self:NativeLootState()
    local previous=native.manualFallback
    local selected=frame.selectedSlot
    local previousOwned=previous and selected==previous.slot and frame.selectedItemName==previous.name
        and frame.selectedQuality==previous.quality
    if integer(selected,1,n) and not previousOwned then
        if selected~=slot or (type(frame.selectedItemName)=="string" and integer(frame.selectedQuality,0,5)) then return end
    end
    if not integer(selected,1,n) or previousOwned then frame.selectedSlot=slot end
    frame.selectedItemName=name
    frame.selectedQuality=quality
    native.manualFallback={slot=slot,name=name,quality=quality}
end

-- Post-hook only: no replacement of secure client functions, no calls to
-- GiveMasterLoot, and no automatic click inside the native menu.
if type(hooksecurefunc)=="function" and type(LootSlot)=="function" then
    pcall(hooksecurefunc,"LootSlot",function(slot)
        pcall(A.NativeManualLootSlot,A,slot)
    end)
end

function A:TickNativeLoot()
    if not self.state or self.demo or self.state.groupTest or self.recoveryPending or self.responseWorldLoading or not self.Client:InRaid() or not self.Client:ClockReady() then return end
    local native=self:NativeLootState()
    native.retry=native.retry or {}
    self:FlushNativeReceipts()
    -- An outstanding give still needs confirmation after the corpse closes.
    -- Open corpses on ALL clients still classify native quest items, even
    -- during manual selection, combat or non-master looting. Only idle
    -- polling of a closed corpse is redundant.
    if not native.active and not self.corpseOpen and not native.readyScan then return end
    native.readyScan=nil
    local items=self:NativeCorpseContents()
    self:ConfirmNativeClear(items)
    if native.active then
        if self.Client:Uptime()-native.active.sentAt>=3 then
            native.rejected[native.active.key]=true;native.active=nil;native.failed=native.failed+1
            self.lootRoutingStatus="Native delivery not confirmed; check recipient bag space or distribute that item manually."
        end
        return
    end
    if not self:IsMaster() or self.state.masterBlocked or self.Client:Combat() or not self.corpseOpen then return end
    if native.manualSelection then return end
    local actual,status=self:ReadGameMaster()
    if actual~=self.me or status~="game" then return end
    if type(GetMasterLootCandidate)~="function" or type(GiveMasterLoot)~="function" then
        self.lootRoutingStatus="Native Master Loot APIs unavailable";return
    end
    local threshold=invoke(GetLootThreshold)
    if not items or not integer(threshold,0,5) then return end
    for _,item in ipairs(items) do
        local policy=self:NativeLootPolicy(item.quality,item.link)
        if policy and policy.action=="council" then
            local snapshot,why=self:CorpseBagSnapshot(item.link)
            if item.quantity~=1 or why=="stacked" then
                policy=nil
                self.lootRoutingStatus="Council stacks require splitting into single copies; distribute these manually or use Assign automatically"
            elseif not snapshot then
                policy=nil
                self.lootRoutingStatus="Council bag tracking unavailable; collect this item manually"
            end
        end
        if policy and not item.locked and (not item.quest or policy.action=="quest") and item.quality>=threshold then
            local key=item.source..":"..item.slot..":"..itemID(item.link)
            if not native.rejected[key] and (not native.retry[key] or self.Client:Uptime()>=native.retry[key].at) then
                local target=self:PolicyTarget(policy)
                local unit=target and self.roster[target]
                local candidate
                if type(unit)=="string" and invoke(UnitIsConnected,unit)==true then
                    for index=1,40 do
                        local name=invoke(GetMasterLootCandidate,item.slot,index)
                        if name and self:Resolve(name)==target then candidate=index;break end
                    end
                end
                if candidate then
                    if policy.action=="council" and self.PrimeLootBagSnapshot then self:PrimeLootBagSnapshot() end
                    -- Recheck native authority and the current item immediately
                    -- before the call. Event handlers never issue nested gives.
                    local current=self:NativeCorpseItem(item.slot,policy.action=="quest")
                    local master,mode=self:ReadGameMaster()
                    if not current or current.source~=item.source or current.link~=item.link
                        or current.quantity~=item.quantity or current.locked
                        or (current.quest and policy.action~="quest")
                        or native.manualSelection or not self.corpseOpen or master~=self.me or mode~="game"
                        or not self:IsMaster() or self.state.masterBlocked or self.Client:Combat() then return end
                    if policy.action=="quest" and (target~=self.me or not self:LootConfiguration().collection
                        or self.state.autoCollect==false or self:IsLootException(current.link)
                        or self:LootItemClassification(current.link)~="quest") then return end
                    native.serial=native.serial+1
                    if policy.action~="quest" and type(NauseRaidToolsDB)=="table" then
                        local previous=NauseRaidToolsDB.nativeSequence
                        NauseRaidToolsDB.nativeSequence=(integer(previous,0,1000000000) and previous or 0)+1
                        native.serial=NauseRaidToolsDB.nativeSequence
                    end
                    local token=tostring(self.Client:ServerTime())..":"..native.nonce..":"..native.generation..":"..native.serial
                    local data={token=token,source=item.source,slot=item.slot,link=item.link,quality=item.quality,
                        quantity=item.quantity or 1,target=target,reason=policy.reason,note=policy.note,
                        action=policy.action,revision=self.state.lootConfigRevision or 0,at=self.Client:ServerTime()}
                    local attempt={data=data,key=key,generation=native.generation,sentAt=self.Client:Uptime(),
                        before=total(items,item.source,itemID(item.link))}
                    native.active=attempt
                    local ok,result=self.Client:Invoke(GiveMasterLoot,item.slot,candidate)
                    if (not ok or result==false) and native.active==attempt then
                        native.active=nil
                        if result==false and ok and not native.retry[key] then
                            native.retry[key]={at=self.Client:Uptime()+1}
                            self.lootRoutingStatus="Master Loot was declined; retrying once after rechecking the corpse."
                        else
                            native.rejected[key]=true;native.failed=native.failed+1
                            self.lootRoutingStatus="Native Master Loot call failed; distribute that item manually."
                        end
                    end
                    return
                end
                self.lootRoutingStatus="Automatic recipient is unavailable or not eligible for this item"
            end
        elseif policy then self.lootRoutingStatus="Configured item is below the game Master Loot threshold" end
    end
end

function A:NativeLootEvent(event,...)
    local native=self:NativeLootState()
    if event=="LOOT_OPENED" then
        if not self.corpseOpen then
            native.generation=native.generation+1;native.active=nil;native.settling=nil;native.rejected={};native.retry={}
            native.manualSelection=nil;native.manualFallback=nil
        end
        self.corpseOpen=true;native.lastCorpseAt=self.Client:Uptime();self.corpseScanSoon=true
    elseif event=="OPEN_MASTER_LOOT_LIST" then self:PauseNativeLootForManualSelection()
    elseif event=="LOOT_READY" then native.readyScan=true;self.corpseScanSoon=true
    elseif event=="LOOT_CLOSED" then
        native.readyScan=nil
        self:ConfirmNativeClear(self:NativeCorpseContents())
        self.corpseOpen=false
        local batch=native.batches and native.batches[native.generation]
        native.lastCorpseAt=self.Client:Uptime()
        if batch then batch.closed=true;batch.closedAt=native.lastCorpseAt end
        if native.active then native.failed=native.failed+1 end
        native.active=nil;native.settling=nil;self.corpseScanSoon=true
        -- Only clear the tuple we supplied, not a later Blizzard selection.
        local fallback=native.manualFallback
        if fallback then
            pcall(function()
                if LootFrame and LootFrame.selectedSlot==fallback.slot
                    and LootFrame.selectedItemName==fallback.name and LootFrame.selectedQuality==fallback.quality then
                    LootFrame.selectedSlot=nil;LootFrame.selectedItemName=nil;LootFrame.selectedQuality=nil
                end
            end)
        end
        native.manualSelection=nil;native.manualFallback=nil
    elseif event=="LOOT_SLOT_CLEARED" then
        local slot=...
        local attempt=native.active
        if attempt and self.corpseOpen and attempt.generation==native.generation and slot==attempt.data.slot then
            attempt.cleared=true
            -- Capture a confirmed final drop before the client automatically
            -- closes an empty corpse. Never issue another give from this event.
            self:ConfirmNativeClear(self:NativeCorpseContents())
            self.corpseScanSoon=true
        end
    elseif event=="BAG_UPDATE_DELAYED" then self.corpseScanSoon=true end
end

-- Assigned native drops are recorded from native results, not independently
-- added again as fresh bag pickups while the ledger broadcast is still queued.
function A:IsNativeAutomaticRecipient(quality,link)
    if self.demo or not self.state then return false end
    local policy=self:AutomaticLootRule(quality,link)
    if not policy or self:PolicyTarget(policy)~=self.me or not self.ReadGameMaster then return false end
    local _,status=self:ReadGameMaster()
    return status=="game"
end
