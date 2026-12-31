local _, A=...
local allowed={ADDON_LOADED=true,PLAYER_ENTERING_WORLD=true,PLAYER_LEAVING_WORLD=true,GROUP_ROSTER_UPDATE=true,PARTY_LOOT_METHOD_CHANGED=true,
    BAG_UPDATE_DELAYED=true,TRADE_SHOW=true,TRADE_CLOSED=true,TRADE_REQUEST_CANCEL=true,TRADE_ACCEPT_UPDATE=true,
    TRADE_PLAYER_ITEM_CHANGED=true,TRADE_TARGET_ITEM_CHANGED=true,TRADE_MONEY_CHANGED=true,UI_INFO_MESSAGE=true,UI_ERROR_MESSAGE=true}
local function safeNumber(value)
    return type(value)=="number" and value==value and value>=0 and value<=1000000000 and value%1==0
end
function A:DiagnosticEvent(event,code)
    if not self.diagnosticRecording or not allowed[event] then return end
    if type(issecretvalue)=="function" and issecretvalue(code) then code=nil end
    local events=self.diagnosticEvents or {};self.diagnosticEvents=events
    events[#events+1]={at=math.max(0,self.Client:Uptime()-(self.diagnosticStarted or self.Client:Uptime())),
        event=event,code=safeNumber(code) and code or nil}
    while #events>200 do table.remove(events,1) end
end
function A:StartDiagnostics()
    self.diagnosticRecording,self.diagnosticEvents,self.diagnosticStarted=true,{},self.Client:Uptime()
    if self.StartPerformanceMonitor then self:StartPerformanceMonitor() end
    self:Print("Local performance and technical event recording started. /nrt profile stop ends it; /nrt diag opens the copyable report. Nothing is uploaded.")
end
function A:StopDiagnostics()
    self.diagnosticRecording=false
    if self.StopPerformanceMonitor then self:StopPerformanceMonitor() end
    self:Print("Diagnostic recording stopped. /nrt diag opens your report.")
end
function A:DiagnosticReport()
    local lines={"Nause Raid Tools diagnostic report", "Addon: "..self.version.." | protocol "..self.protocol,
        "Contract fixture: "..self.Client.fixtureVersion,"Native compatibility: unverified until tester records target client results"}
    local ok,version,build,_,interface=self.Client:Call("GetBuildInfo")
    local function technical(value)
        if type(value)~="string" and type(value)~="number" then return "Unknown" end
        local s=tostring(value)
        return #s<=40 and s:match("^[%w%.%-]+$") and s or "Unknown"
    end
    lines[#lines+1]="Client: "..(ok and technical(version) or "Unknown").." | build "..technical(build).." | interface "..technical(interface)
    lines[#lines+1]="Item data: native client APIs"
    local queued,age,bytes=self:NetworkQueueStats()
    local metrics=self.networkMetrics or {}
    lines[#lines+1]=string.format("Queue: %d fragments | %.1fs oldest | %d payload bytes%s",queued,age,bytes or 0,
        (metrics.deferredQueueBatches or 0)>0 and " (upper bound before compression)" or "")
    local recovery=self.recovery
    lines[#lines+1]="Recovery: "..(recovery and self:RecoveryProgressText()
        or self.recoveryFailed and "verification failed" or self.recoveryPending and "waiting for host" or "idle")
    lines[#lines+1]=string.format("Recovery request queue wait: %s | recovery failures: %d",
        metrics.lastRecoveryQueueWait and string.format("%.1fs",metrics.lastRecoveryQueueWait) or "not recorded",metrics.recoveryFailures or 0)
    lines[#lines+1]=string.format("Ignored background requests: %d expired assignments | %d unrelated trades",metrics.staleCorpseRequests or 0,metrics.irrelevantTradeReports or 0)
    lines[#lines+1]=string.format("Duplicate assignment confirmations: %d without new broadcasts",metrics.duplicateCorpseRequests or 0)
    lines[#lines+1]=string.format("Queue peaks (upper bounds): %d fragments | %.1fs oldest | %d bytes | send failures %d | overflows %d",
        metrics.maxFragments or 0,metrics.maxAge or 0,metrics.maxBytes or 0,metrics.sendFailures or 0,metrics.overflows or 0)
    lines[#lines+1]="Last send result: "..technical(metrics.lastResult)
    lines[#lines+1]=string.format("Throttle events: %d | minimum spacing: %.2fs | target refill: %.2f/s",metrics.throttleEvents or 0,metrics.sendInterval or 0.10,metrics.refillRate or 1)
    lines[#lines+1]=string.format("Transport: %d lockdown rejections | %d coalesced batches | %d duplicate assignment states skipped | %d response-only private updates skipped",
        metrics.lockdownEvents or 0,metrics.coalescedBatches or 0,metrics.assignmentDuplicates or 0,metrics.privateResponseSkips or 0)
    lines[#lines+1]=string.format("Response publication: %d accepted | %d batches | %d largest | %.3fs longest staging | %d pending",
        metrics.stagedResponses or 0,metrics.responsePublicationBatches or 0,metrics.maxResponseBatch or 0,
        metrics.maxResponseBatchWait or 0,self.pendingResponseBatch and #self.pendingResponseBatch.rows or 0)
    lines[#lines+1]=string.format("Deferred response encoding: %d queued | %d encoded | %d superseded before encoding | %d pending (queue estimate) | %d raw fallbacks | %d failures",
        metrics.deferredResponseEncodes or 0,metrics.materializedResponses or 0,metrics.supersededResponseEncodes or 0,metrics.deferredQueueBatches or 0,metrics.lazyEncodeFallbacks or 0,metrics.lazyEncodeFailures or 0)
    lines[#lines+1]=string.format("Response recovery: %d retries | %d duplicate responses re-acknowledged | %d unconfirmed timeouts | %d stalled fragment assemblies replaced | %d fresh assembly limit drops",
        metrics.responseRetries or 0,metrics.responseReplayAcks or 0,metrics.responseTimeouts or 0,metrics.stalledAssembliesEvicted or 0,metrics.assemblyLimitDrops or 0)
    lines[#lines+1]=string.format("Loot traffic: %d compact readings | %d queued/recent duplicate readings skipped | %d no-change reports ignored | %d equipment retries skipped",
        metrics.compactLootReadings or 0,metrics.lootReportDuplicates or 0,metrics.noChangeLootReports or 0,metrics.equipmentReportDuplicates or 0)
    lines[#lines+1]=string.format("CPU/UI: %d hidden council paints skipped | %d hidden loot paints skipped | %d unchanged voting layouts skipped | %d response paints skipped | %d candidate paints skipped | %d background item projections skipped | %d bag tooltip rereads skipped",
        metrics.hiddenCouncilSkips or 0,metrics.hiddenLootSkips or 0,metrics.votingLayoutSkips or 0,metrics.responsePaintSkips or 0,metrics.candidatePaintSkips or 0,metrics.publicItemProjectionSkips or 0,metrics.bagTooltipSkips or 0)
    lines[#lines+1]=string.format("Resync: %d active-transfer periodic syncs skipped | %d large single-member views isolated",
        metrics.activeSyncSkips or 0,metrics.isolatedSyncViews or 0)
    local retained,packed=0,0
    for _,row in ipairs(NauseRaidToolsDB and NauseRaidToolsDB.archives or {}) do
        retained=retained+1
        if type(row)=="table" and row.packedVersion==1 then packed=packed+1 end
    end
    lines[#lines+1]=string.format("Local award audits: %d retained | %d packed losslessly | %d rows compacted in background",retained,packed,metrics.localArchiveCompactions or 0)
    lines[#lines+1]=string.format("Transient memory: %d obsolete local cache entries removed",metrics.memoryCachePrunes or 0)
    lines[#lines+1]=string.format("Background inventory: %d full scans | %d targeted refreshes | %d idle refreshes without slot reads | %d bag slots read",
        metrics.bagFullScans or 0,metrics.bagTargetedScans or 0,metrics.bagIdleSkips or 0,metrics.bagSlotsRead or 0)
    lines[#lines+1]=string.format("Scoped state: %d public projections | %d full fallbacks | %d host checkpoints | %d peer checkpoints",
        metrics.scopedPublicSnapshots or 0,metrics.scopedPublicFallbacks or 0,metrics.scopedHostCheckpoints or 0,metrics.scopedPeerCheckpoints or 0)
    local nativeCount,packedCount=0,0
    for _,row in pairs(self.state and self.state.nativeReceipts or {}) do
        nativeCount=nativeCount+1;if type(row)=="string" then packedCount=packedCount+1 end
    end
    lines[#lines+1]=string.format("Native receipts: %d retained | %d compact | %d shared contexts",nativeCount,packedCount,#(self.state and self.state.nativeReceiptContexts or {}))
    lines[#lines+1]=string.format("Large snapshots: %d queued | %d planned pages | %d encoded | %d assembled",
        metrics.pagedSnapshots or 0,metrics.snapshotPages or 0,metrics.snapshotPagesEncoded or 0,metrics.assembledSnapshots or 0)
    local traffic={}
    for kind,count in pairs(metrics.sentFragmentsByKind or {}) do traffic[#traffic+1]={kind=kind,count=count} end
    table.sort(traffic,function(a,b) return a.count>b.count end)
    for i=1,math.min(8,#traffic) do lines[#lines+1]="Sent fragments: "..traffic[i].kind.." = "..traffic[i].count end
    if metrics.lastReleaseFragments then
        local sent=metrics.lastReleaseSentAfter
        lines[#lines+1]=string.format("Last loot release: %d fragments | %d payload bytes | %d preceding loot fragments%s",
            metrics.lastReleaseFragments,metrics.lastReleaseBytes or 0,metrics.lastReleasePrerequisite or 0,
            sent and string.format(" | sent in %.1fs",sent) or "")
    end
    local popup=self.lastLocalResponsePopup
    if popup and self.state and popup.sid==self.state.id then
        lines[#lines+1]=string.format("Last local response popup: ~%ds from host release | %ds to respond",
            popup.delay,popup.duration)
    end
    if metrics.lastVoteConfirmedAfter then
        lines[#lines+1]=string.format("Last local council vote confirmation: %.1fs from click",metrics.lastVoteConfirmedAfter)
    end
    if self.state and self:IsLeader() and self.state.responsePopups then
        local latest
        for _,item in ipairs(self.state.items) do
            if item.responsePopup and (not latest or item.responsePopup>latest.responsePopup) then latest=item end
        end
        local popup=self:ResponsePopupRound(latest)
        if popup then
            local members={}
            for _,item in ipairs(self.state.items) do
                if item.responsePopup==latest.responsePopup then
                    for name in pairs(item.responseMembers or {}) do
                        local answer=item.responses[name]
                        if not answer or not answer.autoPass then members[name]=true end
                    end
                end
            end
            local ordered={}
            for name in pairs(members) do ordered[#ordered+1]=name end
            table.sort(ordered)
            lines[#lines+1]=string.format("Latest popup release: %ds response windows | %d expected | times from host release",latest.responseDuration,#ordered)
            for index,name in ipairs(ordered) do
                local ready=popup.ready[name]
                lines[#lines+1]=ready and string.format("  Raider %02d: popup clock +%ds | host confirmation +%ds",
                    index,math.max(0,ready.shown-popup.releasedAt),math.max(0,ready.confirmed-popup.releasedAt))
                    or string.format("  Raider %02d: %s",index,self.roster[name] and "no popup confirmation" or "left raid")
            end
        end
    end
    if metrics.lastThrottleAt then
        lines[#lines+1]=string.format("Last throttle: result %s | %.1fs ago",technical(metrics.lastThrottleResult),math.max(0,self.Client:Uptime()-metrics.lastThrottleAt))
    end
    lines[#lines+1]=string.format("Receive: %d fragments | %d decoded packets | %d decode failures | %d protocol mismatches",
        metrics.receivedFragments or 0,metrics.decodedPackets or 0,metrics.decodeFailures or 0,metrics.protocolMismatches or 0)
    local sr=type(NauseSoftReserve)=="table" and NauseSoftReserve
    if sr then
        local state=sr.session
        lines[#lines+1]="SoftRes: "..(sr.testGroup and "group test" or sr.test and "solo test" or "live")..
            " | session "..(state and "present" or "none").." | role "..(sr:IsHost() and "host" or "member")
        lines[#lines+1]="SoftRes snapshot: "..(state and (sr:ValidSnapshot(state) and "valid" or "INVALID") or "none")..
            " | last host validation "..(sr.snapshotValidationError or "no error recorded")
    end
    lines[#lines+1]="Role: "..(self:IsLeader() and "raid leader" or self:IsMaster() and "master looter" or self:IsCouncil() and "council" or "raider")
    lines[#lines+1]="Combat: "..(self.Client:Combat() and "paused/unknown" or "out of combat").." | response deadlines continue"
    lines[#lines+1]="Clocks: "..(self.Client:ClockReady() and "available" or "unavailable; mutations disabled")
    lines[#lines+1]="Active: "..#(self.state and self.state.items or {}).." items / "..#(self.state and self.state.trackedLoot or {}).." copies | archived this session "..(self.state and self.state.archivedCount or 0)
    lines[#lines+1]="Automatic archive: "..(self:LootConfiguration().autoArchive and "on" or "off").." | "..(self.state and self.state.autoArchivedCount or 0).." automatically archived"
    if self.archiveBlockedReason then lines[#lines+1]="Archive status: "..self.archiveBlockedReason end
    if self.archiveImportError then lines[#lines+1]="Archive history: "..self.archiveImportError end
    local loot=self:LootConfiguration()
    lines[#lines+1]="Session: "..(self.state and (self.demo and "test" or "normal") or "none").." | automatic collection: "..(self.state and self.state.autoCollect~=false and loot.collection and "on" or "off").." | automatic awards: "..(loot.automatic and "on" or "off").." | green rule: "..loot.rules[3].action.." | blue rule: "..loot.rules[4].action
    local nativeMaster,nativeStatus
    if self.ReadGameMaster then nativeMaster,nativeStatus=self:ReadGameMaster() end
    lines[#lines+1]="Master Loot routing: addon authority "..(self.state and self.state.masterBlocked and "blocked" or self:IsMaster() and "local" or "other").." | native status "..technical(nativeStatus).." | local native master "..(nativeMaster==self.me and "yes" or "no").." | corpse window "..(self.corpseOpen and "open" or "closed")
    lines[#lines+1]="Loot detection: "..(self.lootPickupMessages or 0).." self pickup messages | last scan reports: "..(self.lootLastReportCount or 0).." | "..(self.lootScanStatus or "No bag scan yet")
    lines[#lines+1]=string.format("Settings menus: %d opens | %d option clicks",self.settingsMenuOpens or 0,self.settingsMenuClicks or 0)
    lines[#lines+1]="Trade confirmation: "..(self.tradeConfirmationStatus or "No status recorded")
    local claims=0
    for _,claim in pairs(self.lootHolderClaims or {}) do if self.Client:ServerTime()-claim.sampledAt<=90 then claims=claims+1 end end
    lines[#lines+1]=string.format("Holder handovers: %d confirmed | %d awaiting matching bag evidence",self.lootHandoverCount or 0,claims)
    local ready,start,clear,receipt,expired,oldest,stacked=0,0,0,0,0,0,0
    for _,route in pairs(self.state and self.state.corpseRoutes or {}) do
        if route.failed and route.failure=="stacked" then stacked=stacked+1 end
        if not route.finished and not route.failed then
            local age=math.max(0,self.Client:ServerTime()-(route.time or 0))
            oldest=math.max(oldest,age)
            if age>60 then expired=expired+1
            elseif not route.ready then ready=ready+1
            elseif not route.started then start=start+1
            elseif not route.cleared then clear=clear+1
            elseif not route.guid then receipt=receipt+1 end
        end
    end
    lines[#lines+1]=string.format("Automatic assignments pending: %d recipient ready | %d start | %d corpse clear | %d bag receipt | %d expired | %ds oldest",ready,start,clear,receipt,expired,oldest)
    lines[#lines+1]=string.format("Stackable material routes requiring manual distribution: %d",stacked)
    local native=self.nativeLoot
    local pendingNative=0
    for _ in pairs(native and native.pending or {}) do pendingNative=pendingNative+1 end
    lines[#lines+1]=string.format("Native distribution: %d confirmed | %d unconfirmed/failed | %d records pending | %d recording errors | active send %s",
        native and native.confirmed or 0,native and native.failed or 0,pendingNative,native and native.recordErrors or 0,native and native.active and "yes" or "no")
    lines[#lines+1]="API presence (presence alone does not verify behaviour):"
    for _,api in ipairs(self.Client:APIInventory()) do lines[#lines+1]=api.name..": "..(api.available and "present" or "MISSING") end
    if self.PerformanceReportLines then self:PerformanceReportLines(lines) end
    lines[#lines+1]="Recording: "..(self.diagnosticRecording and "on" or "off").." | latest 200 events, current login only"
    for _,event in ipairs(self.diagnosticEvents or {}) do
        lines[#lines+1]=string.format("+%.1fs %s%s",event.at,event.event,event.code and (" code="..event.code) or "")
    end
    lines[#lines+1]="No names, GUIDs, links, notes, ballots, message contents or chat are included. Review this text before sharing. No automatic upload."
    return table.concat(lines,"\n")
end
function A:BuildDiagnosticUI(u,window,text,button)
    u.diagnostics=window("NauseRaidToolsDiagnostics","Local Diagnostics — Select and Copy Report",780,570)
    text(u.diagnostics,"Record timings + events locally. Stop recording, then Ctrl+A / Ctrl+C to share the report.",11,20,-48,720)
    local scroll=A:CreateScrollFrame(u.diagnostics)
    scroll:SetPoint("TOPLEFT",20,-78);scroll:SetSize(720,420)
    local box=CreateFrame("EditBox",nil,scroll)
    box:SetMultiLine(true);box:SetAutoFocus(false);box:SetFontObject("ChatFontNormal");box:SetWidth(695)
    box:SetScript("OnEscapePressed",function(b) b:ClearFocus() end)
    box:SetScript("OnTextChanged",function(b)
        -- EditBox text metrics differ between client branches. Reserve space
        -- per line if the optional native measurement is unavailable.
        local value=b:GetText() or ""
        local _,newlines=value:gsub("\n","")
        local height=(newlines+1)*32
        if type(b.GetStringHeight)=="function" then
            local ok,measured=A.Client:Invoke(b.GetStringHeight,b)
            if ok and type(measured)=="number" and measured>0 then height=measured+20 end
        end
        b:SetHeight(math.max(420,height))
        if b.report and b:GetText()~=b.report then b:SetText(b.report) end
    end)
    scroll:SetScrollChild(box);u.diagnosticText=box
    button(u.diagnostics,"Refresh Report",20,-520,215,function() A:ShowDiagnostics() end)
    button(u.diagnostics,"Start Recording",260,-520,215,function() A:StartDiagnostics();A:ShowDiagnostics() end)
    button(u.diagnostics,"Stop Recording",500,-520,215,function() A:StopDiagnostics();A:ShowDiagnostics() end)
end
function A:ShowDiagnostics()
    self:BuildUI()
    local box=self.ui.diagnosticText
    box.report=self:DiagnosticReport();box:SetText(box.report)
    self.ui.diagnostics:Show()
    box:SetFocus();box:HighlightText()
end
