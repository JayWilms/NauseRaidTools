local _, A = ...
A.limits = {activeItems=40, activeCopies=80, archivedPerSession=500, retainedArchives=500, maxID=1000000000}

-- Active arrays stay dense; identities never depend on a position or get reused.
function A:ItemByID(id)
    for _, item in ipairs(self.state and self.state.items or {}) do if item.id==id then return item end end
end
function A:TrackedByID(id)
    for _, entry in ipairs(self.state and self.state.trackedLoot or {}) do if entry.id==id then return entry end end
end
function A:PutTracked(entry)
    local entries=self.state.trackedLoot
    for i, old in ipairs(entries) do if old.id==entry.id then entries[i]=entry;return end end
    entries[#entries+1]=entry
end
function A:NextIdentity(kind)
    local s=self.state
    local key=kind=="item" and "nextItemID" or "nextTrackedID"
    local list=kind=="item" and s.items or s.trackedLoot
    local n=s[key] or 0
    for _, value in ipairs(list or {}) do n=math.max(n,value.id) end
    s[key]=n+1
    return s[key]
end
-- Keep a small, immutable final-history journal with the session so a
-- coalesced delta, reload or host recovery cannot lose an archived award.
-- Full private candidate/ballot data is never added to the public journal.
local JOURNAL_LIMIT,RECORD_LIMIT=192*1024,16*1024
local NORMAL_GRACE,CAPACITY_GRACE=120,15
local function confirmed(self,item)
    local entry=self:TrackedForItem(item)
    local d=item.delivery
    if item.status=="awarded" and item.winner and entry and entry.item==item.id
        and entry.delivery=="delivered" and entry.deliveredTo==item.winner
        and type(entry.deliveredAt)=="number" and entry.deliveredAt>0
        and type(d)=="table" and d.status=="delivered" and d.deliveredTo==item.winner
        and d.revision==entry.deliveryRevision then return entry end
end

function A:ArchivableItems(automatic)
    local result,s={},self.state
    if not s then return result end
    local now=self.Client:ServerTime()
    local pressure=#s.items>=35 or #(s.trackedLoot or {})>=70
    local delay=pressure and CAPACITY_GRACE or NORMAL_GRACE
    for _,item in ipairs(s.items or {}) do
        local entry=confirmed(self,item)
        local c=self.correctionContext
        local reviewing=automatic and c and c.sid==s.id and c.item==item.id and self.ui and self.ui.correction and self.ui.correction:IsShown()
        local dialog=self.confirmationContext and self.confirmationContext.data
        if automatic and dialog and dialog.sid==s.id and (dialog.item==item.id or (entry and dialog.tracked==entry.id)) then reviewing=true end
        if entry and not reviewing and (not automatic or (now>=entry.deliveredAt and now-entry.deliveredAt>=delay)) then
            result[#result+1]=item
        end
    end
    return result
end

function A:EncodeArchiveAward(item,now)
    local record=self:BuildAwardHistoryRecord(item)
    -- Green items intentionally have no persistent History entry, as in
    -- previous releases; their full local audit and GUID retirement remain.
    if not record then
        local entry=self:TrackedForItem(item)
        if self:HistoryItemQuality(item.link,item.quality or (entry and entry.quality))==2 then return false end
        return nil,"Award history could not be prepared."
    end
    record.archivedAt=now
    if not self:ValidHistorySyncRecord(record) then return nil,"Award audit could not be validated." end
    local ok,encoded=pcall(self.Encode,record)
    if not ok or #encoded>32768 then return nil,"Award audit is too large to archive safely." end
    if self.CompressWire then
        local compressed="l"..self:CompressWire(encoded)
        if #compressed<#encoded then encoded=compressed end
    end
    if #encoded>RECORD_LIMIT then return nil,"Award audit is too large to archive safely." end
    return encoded
end

function A:ImportArchivedAwards()
    local s=self.state
    if not s or self.demo or s.groupTest or s.archiveJournal==nil then self.archiveImportError=nil;return end
    if type(s.archiveJournal)~="table" then self.archiveImportError="Invalid archive journal";return end
    if self.archiveImportSID==s.id and self.archiveImportCount==s.archivedCount then return end
    self:InitStorage()
    local db=NauseRaidToolsDB
    if type(db.archiveImported)~="table" then db.archiveImported={} end
    if type(db.archiveImportedOrder)~="table" then db.archiveImportedOrder={} end
    local incoming,keys,bytes,count={}, {},0,0
    local prefix=(s.historyID or s.id)..":"
    for id,encoded in pairs(s.archiveJournal) do
        count=count+1
        if type(id)~="number" or id%1~=0 or id<1 or id>self.limits.maxID
            or type(encoded)~="string" or #encoded>RECORD_LIMIT or count>self.limits.archivedPerSession then
            self.archiveImportError="Invalid archive journal";return
        end
        bytes=bytes+#encoded
        if bytes>JOURNAL_LIMIT then self.archiveImportError="Archive journal size exceeded";return end
        local key=prefix..id
        if not db.archiveImported[key] then
            local ok,record=pcall(function()
                local raw=encoded
                if raw:sub(1,1)=="l" then raw=self:ExpandWire(raw:sub(2),32768) end
                return self.Decode(raw)
            end)
            if not ok or not self:ValidHistorySyncRecord(record) or record.key~=key or not record.archivedAt
                or not record.delivery or record.delivery.status~="delivered" or record.delivery.deliveredTo~=record.winner then
                self.archiveImportError="Invalid archived award audit";return
            end
            incoming[#incoming+1]=record;keys[#keys+1]=key
        end
    end
    if #incoming>0 then
        local ok=self:MergeHistorySyncRecords(incoming)
        if not ok then self.archiveImportError="Archived history merge failed";return end
        self.tierAwardHistory=nil
        for _,key in ipairs(keys) do
            db.archiveImported[key]=true;db.archiveImportedOrder[#db.archiveImportedOrder+1]=key
        end
        while #db.archiveImportedOrder>1000 do db.archiveImported[table.remove(db.archiveImportedOrder,1)]=nil end
    end
    self.archiveImportSID,self.archiveImportCount=s.id,s.archivedCount
    self.archiveImportError=nil
end

-- Full local audits can contain forty candidate response tables each. Store
-- immutable archived rows as one length-prefixed string, not a permanent
-- tree of Lua tables. The network journal and user-facing History are
-- unchanged. Old/unsupported records are preserved in their original form.
local LOCAL_AUDIT_LIMIT=128*1024
local function sameAudit(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not sameAudit(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
function A:PackLocalArchive(row)
    if type(row)~="table" or row.packedVersion or type(row.item)~="table" or type(row.tracked)~="table"
        or type(self.Encode)~="function" or type(self.Decode)~="function" then return row end
    local ok,encoded=pcall(self.Encode,row)
    if not ok or #encoded>LOCAL_AUDIT_LIMIT then return row end
    -- The generic decoder has explicit depth/size bounds. Verify exact
    -- equality before replacing the record; unusual data stays lossless.
    local decoded,restored=pcall(self.Decode,encoded)
    if not decoded or not sameAudit(row,restored) then return row end
    return {key=row.key,archivedAt=row.archivedAt,by=row.by,packedVersion=1,packedData=encoded}
end
function A:ReadLocalArchive(row)
    if type(row)~="table" then return end
    if not row.packedVersion then return self.Copy(row) end
    if row.packedVersion~=1 or type(row.packedData)~="string" or #row.packedData>LOCAL_AUDIT_LIMIT then return end
    local ok,decoded=pcall(self.Decode,row.packedData)
    if ok and type(decoded)=="table" and decoded.key==row.key and decoded.archivedAt==row.archivedAt
        and decoded.by==row.by and type(decoded.item)=="table" and type(decoded.tracked)=="table" then return decoded end
end

-- Convert one retained audit per quiet tick. This also migrates legacy
-- tables gradually. Never enqueue extra work in the award reducer, and
-- yield while combat, live responses or recovery make latency important.
function A:TickLocalArchiveCompaction()
    if self.demo or self.recoveryPending or self.responseWorldLoading or self.pendingResponseBatch then return end
    local db=NauseRaidToolsDB;local rows=type(db)=="table" and db.archives
    if type(rows)~="table" then return end
    if self.archiveCompactSource~=rows or self.archiveCompactCount~=#rows then
        self.archiveCompactSource,self.archiveCompactCount,self.archiveCompactCursor=rows,#rows,1
    end
    local i=self.archiveCompactCursor or 1
    while i<=#rows and type(rows[i])=="table" and rows[i].packedVersion do i=i+1 end
    self.archiveCompactCursor=i
    if i>#rows then return end
    if self.Client:Combat() then return end
    for _,item in ipairs(self.state and self.state.items or {}) do
        if item.status=="open" or item.voting=="open" then return end
    end
    local row=rows[i]
    local packed=self:PackLocalArchive(row)
    if packed~=row then
        rows[i]=packed
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.localArchiveCompactions=(self.networkMetrics.localArchiveCompactions or 0)+1
    end
    self.archiveCompactCursor=i+1
end

function A:ReduceArchive(sender,p)
    local s=self.state
    local automatic=p.op=="autoArchiveCompleted"
    if automatic then
        if sender~=s.leader or sender~=self.me or not self:IsLeader() or self.demo or s.groupTest
            or self.recoveryPending or self.Client:Combat() or not self:LootConfiguration().autoArchive then
            return false,"Automatic archiving is unavailable."
        end
    elseif sender~=s.master or s.masterBlocked then return false,"Only the current master looter archives completed loot." end
    if p.expectedRevision~=self.rev then return false,"The session changed. Review completed loot again." end
    local completed=self:ArchivableItems(automatic)
    if #completed==0 then return true,nil,true end
    local room=self.limits.archivedPerSession-(s.archivedCount or 0)
    if room<=0 then return false,"Session archive limit reached (500). Start a new session after resolving pending work." end
    self:InitStorage()
    self:ImportArchivedAwards()
    if self.archiveImportError then self.archiveBlockedReason=self.archiveImportError;return false,self.archiveImportError end
    local retained=NauseRaidToolsDB.archives
    local removeItems,removeCopies,prepared={}, {},{}
    local journal=s.archiveJournal or {}
    local bytes=0;for _,value in pairs(journal) do if type(value)=="string" then bytes=bytes+#value end end
    local now=self.Client:ServerTime()
    self.archiveBlockedReason=nil
    -- Batch preparation is read-only. If a record cannot be stored, leave its
    -- active copy untouched rather than dropping the audit.
    for _,item in ipairs(completed) do
        if #prepared>=room then self.archiveBlockedReason="Session archive limit reached.";break end
        local entry=confirmed(self,item)
        if entry then
            local encoded,why
            if self.demo then encoded=false else encoded,why=self:EncodeArchiveAward(item,now) end
            if encoded==nil then self.archiveBlockedReason=why
            elseif encoded and bytes+#encoded>JOURNAL_LIMIT then
                self.archiveBlockedReason="Archive history size limit reached; finish the session or retain completed loot."
            else
                if encoded then bytes=bytes+#encoded end
                prepared[#prepared+1]={item=item,entry=entry,encoded=encoded}
            end
        end
    end
    if #prepared==0 then return false,self.archiveBlockedReason or "No confirmed deliveries to archive." end
    s.retiredGUIDs=s.retiredGUIDs or {}
    s.archiveJournal=journal
    for _,row in ipairs(prepared) do
        local item,entry=row.item,row.entry
        local key=(s.historyID or s.id)..":"..item.id
        if row.encoded then journal[item.id]=row.encoded end
        if not self.demo then
            retained[#retained+1]={key=key,archivedAt=now,by=sender,item=self:PublicItem(item),tracked=self.Copy(entry)}
        end
        removeItems[item.id],removeCopies[entry.id]=true,true
        if entry.guid then s.retiredGUIDs[entry.guid]=true end
    end
    local items,copies={},{}
    local maxItem,maxCopy=s.nextItemID or 0,s.nextTrackedID or 0
    for _,item in ipairs(s.items) do
        maxItem=math.max(maxItem,item.id)
        if not removeItems[item.id] then items[#items+1]=item end
    end
    for _,entry in ipairs(s.trackedLoot) do
        maxCopy=math.max(maxCopy,entry.id)
        if not removeCopies[entry.id] then copies[#copies+1]=entry end
    end
    s.nextItemID,s.nextTrackedID=maxItem,maxCopy
    s.items,s.trackedLoot=items,copies
    s.archivedCount=(s.archivedCount or 0)+#prepared
    if automatic then s.autoArchivedCount=(s.autoArchivedCount or 0)+#prepared end
    while #retained>self.limits.retainedArchives do table.remove(retained,1) end
    -- At capacity the array may have the same length after old rows shift.
    -- Restart the inexpensive scan, not the expensive packing itself.
    self.archiveCompactCursor=1
    -- Merge the final audit locally before publication/checkpointing; peers
    -- do the same on the received archive journal.
    self:ImportArchivedAwards()
    return true
end

function A:TickAutoArchive()
    local s=self.state
    if not s or self.demo or s.groupTest or self.recoveryPending or not self:IsLeader()
        or not self.Client:InRaid() or self.Client:Combat() or not self.Client:ClockReady() then return end
    local now=self.Client:Uptime()
    if self.autoArchiveSID~=s.id then self.autoArchiveSID=s.id;self.nextAutoArchive=0;self.archiveBlockedReason=nil end
    if now<(self.nextAutoArchive or 0) then return end
    self.nextAutoArchive=now+5
    if not self:LootConfiguration().autoArchive or #self:ArchivableItems(true)==0 then return end
    if (s.archivedCount or 0)>=self.limits.archivedPerSession then self.archiveBlockedReason="Session archive limit reached.";return end
    self:Act("autoArchiveCompleted",{expectedRevision=self.rev})
end

-- Only transient local data is pruned here. The authoritative native receipt
-- ledger, retired GUIDs, saved audit, and unresolved delivery journals must
-- survive until their normal session/recovery lifecycle finishes.
function A:PruneActiveCaches()
    local s=self.state
    local sid=s and s.id
    if not s and (self.recoveryPending or self.responseWorldLoading) then return end
    self.activeCacheRevision=self.rev
    if self.activeCacheSID~=sid then
        self.activeCacheSID=sid
        self.popupSeen={}
    end
    local responseKeys,voteKeys,items,copies,guids,popups,links={},{},{},{},{},{},{}
    for _,item in ipairs(s and s.items or {}) do
        responseKeys[sid..":"..item.id..":"..(item.responseRound or 0)]=true
        voteKeys[sid..":"..item.id..":"..(item.round or 0)]=true
        items[item.id]=item
        if item.responsePopup then popups[item.responsePopup]=true end
        local id=type(item.link)=="string" and tonumber(item.link:match("item:(%d+)"))
        if id then links[id]=true end
    end
    for _,entry in ipairs(s and s.trackedLoot or {}) do
        copies[entry.id]=true
        if entry.guid then guids[entry.guid]=true end
        local id=type(entry.link)=="string" and tonumber(entry.link:match("item:(%d+)"))
        if id then links[id]=true end
    end
    local removed=0
    local function prune(table_,valid)
        for key,row in pairs(table_ or {}) do
            if not valid(key,row) then table_[key]=nil;removed=removed+1 end
        end
    end
    prune(self.voteDrafts,function(key)return voteKeys[key] end)
    for _,name in ipairs({"candidateOrders","noteDrafts"}) do prune(self[name],function(key)return responseKeys[key] end) end
    prune(self.popupSeen,function(id,round)return items[id] and items[id].responseRound==round end)
    for _,name in ipairs({"responseReceipts","pendingPersonalResponses"}) do
        prune(self[name],function(id,row)return items[id] and row.sid==sid and row.round==items[id].responseRound end)
    end
    for _,name in ipairs({"privateVoting","pendingCouncilVotes"}) do
        prune(self[name],function(id,row)return items[id] and row.sid==sid and row.round==items[id].round end)
    end
    if self.responsePopupSession==sid then prune(self.localResponsePopups,function(id)return popups[id] end)
    else self.localResponsePopups,self.responsePopupSession=nil,nil end
    if self.responseSentSession==sid then prune(self.responseSentAt,function(id)return popups[id] end)
    else self.responseSentAt,self.responseSentSession=nil,nil end
    prune(self.lootSuggestionNotices,function(id)return copies[id] end)
    prune(self.bagRouteAttempts,function(id)return copies[id] end)
    prune(self.lootHolderClaims,function(guid)return guids[guid] end)
    prune(self.itemPreloadSeen,function(id)return links[id] end)
    -- Hidden response cards were intentionally not repainted. Release their
    -- full old item/response tables when a loot copy leaves the active set.
    if self.ui and not self.nrtBuildingUI then
        for _,card in ipairs(self.ui.responseCards or {}) do
            if card.item then
                local item=items[card.item.id]
                local key=item and (sid..":"..item.id..":"..(item.responseRound or 0))
                if not item or card.key~=key then
                    if self.responseHoverCard==card and self.ClearResponseItemTooltip then self:ClearResponseItemTooltip(self.responseHoverOwner) end
                    card.item,card.key,card.answered,card.options,card.reason,card.transmog=nil,nil,nil,nil,nil,nil
                    card.note:ClearFocus();card:Hide()
                    self.responseCardPaint=nil;removed=removed+1
                else card.item=item end
            end
        end
    end
    if removed>0 then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.memoryCachePrunes=(self.networkMetrics.memoryCachePrunes or 0)+removed
    end
    -- A confirmed idle session must not retain bag indexes or stale item
    -- previews. Do not touch unresolved native/trade receipt evidence.
    if not s and not self.recoveryPending and not self.responseWorldLoading then
        self.lootBagSnapshotSID,self.lootBagFirstSeen,self.bagTimerCache=nil,nil,nil
        self.lootBagIndex,self.lootBagIndexAt,self.lootBagIndexSID=nil,nil,nil
        self.lootReportSession,self.lootReportPending,self.lootScanSID=nil,nil,nil
        self.lootNewEvidence,self.pendingLootItems,self.lootHolderClaimSent=nil,nil,nil
        self.responseCardPaint,self.responseEligibilityKey,self.lastLocalResponsePopup=nil,nil,nil
        self.publicBaseline,self.publicBaselineRev,self.recentBaselines=nil,nil,nil
    end
end
function A:ReviewArchive()
    if not self:IsMaster() or not self.state then return end
    local count=#self:ArchivableItems()
    if count==0 then self:Print("No confirmed deliveries to archive.");return end
    local dialog=A:ShowConfirmation("NAUSERAIDTOOLS_ARCHIVE",tostring(count))
    if dialog then dialog.data={sid=self.state.id,expectedRevision=self.rev} end
end
A.confirmationDialogs["NAUSERAIDTOOLS_ARCHIVE"]={
    text="Archive %s confirmed deliveries? Their original awards, corrections and delivery logs remain local audit records. Pending and uncertain work stays active. Archived awards are read-only; finish corrections first. Automatic archiving can be disabled under Loot Rules.",
    button1="Archive Completed",button2="Cancel",timeout=0,whileDead=true,hideOnEscape=true,
    OnAccept=function(dialog)
        local p=dialog.data
        if p and A.state and p.sid==A.state.id then A:Act("archiveCompleted",p) end
    end,
}
