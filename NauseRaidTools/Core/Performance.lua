local addonName,A=...
-- Opt-in, login-local elapsed-time profiling. No instrumentation of native
-- functions, no global profiling CVars, no forced collections or saved data.
local methods={
    "Receive","Packet","HostRequest","Reduce","Publish","Send","SendView","FlushResponseBatch","PumpSender",
    "WireEncode","CompressWire","ExpandWire","StateChanges","PublicState","SnapshotDirtyState","ApplyStateChanges",
    "PersistSession","PersistPeerSession","Changed","RefreshRoster","ScanLoot","RefreshKnownLoot","TickNativeLoot",
    "TickLoot","ServiceCorpseActions","TickTradeCompletions","TickResponses","TickResponsePopups",
    "TickResponseEligibility","TickEquipmentSnapshot","TickCouncilVotes","VoteForCandidate","ConfirmAward","ReduceArchive","TickLocalArchiveCompaction",
    "ImportArchivedAwards","PruneActiveCaches","Render","BuildUI","RenderCouncilTable","LayoutVotingColumns",
    "RefreshResponseCards","RenderVotingClock","RenderLootWindows","RenderLootTimers","RenderSettings","RenderRaidChecks","ScanRaidChecks",
    "RefreshBuffReminders","RefreshPrePullCheck","RenderAssignments","RefreshAssignments","TickRecovery","TickHistorySync",
    "RefreshLoadedItemData","PruneNetworkMemory","TickWarnings","TickTierGoals",
}
local softMethods={"Render","FlushSync","CatalogueStep","Inventory","ScanInventoryLoot","RenderBrowser",
    "RenderLeaderRolls","RenderSessionSetup","RenderAwardQueue"}
local buckets={0.1,0.25,0.5,1,2,4,8,16,32,64,128,256,512,1024,60000}
local function numeric(n)
    return not (type(issecretvalue)=="function" and issecretvalue(n))
        and type(n)=="number" and n==n and n>=0 and n<math.huge
end
local function readClock(p)
    if not p.clock then return end
    local ok,n=pcall(p.clock)
    if not ok or not numeric(n) or not numeric(n*p.scale) then
        p.clockErrors=p.clockErrors+1;p.clock=nil;return
    end
    return n*p.scale
end
local function newRow(p,label)
    local row={label=label,started=0,completed=0,invalid=0,total=0,max=0,slow=0,verySlow=0,bins={}}
    p.rows[#p.rows+1]=row
    return row
end
local function begin(p,row)
    if not p.active or not p.clock then return end
    local t=readClock(p)
    if t then row.started=row.started+1 end
    return t
end
local function spike(p,row,ms)
    local entries=p.spikes
    local index=#entries+1
    if #entries>=20 then
        index=1
        for i=2,#entries do if entries[i].ms<entries[index].ms then index=i end end
        if ms<=entries[index].ms then return end
    end
    entries[index]={label=row.label,ms=ms,at=math.max(0,A.Client:Uptime()-p.startedAt)}
end
local function finish(p,row,t,...)
    if not p.active then return ... end
    local now=readClock(p)
    if not now or now<t or now-t>60000 then
        row.invalid=row.invalid+1
        if now then p.discontinuities=p.discontinuities+1 end
        return ...
    end
    local ms=now-t
    row.completed=row.completed+1;row.total=row.total+ms;row.max=math.max(row.max,ms)
    for i,b in ipairs(buckets) do
        if ms<=b then row.bins[i]=(row.bins[i] or 0)+1;break end
    end
    if ms>=8 then row.slow=row.slow+1;spike(p,row,ms) end
    if ms>=16 then row.verySlow=row.verySlow+1 end
    return ...
end
local function detach(p)
    for _,h in ipairs(p.hooks or {}) do
        if h.owner[h.key]==h.wrapper then h.owner[h.key]=h.original end
    end
    p.hooks=nil
end
local function install(p,owner,names,prefix)
    if type(owner)~="table" then return end
    for _,key in ipairs(names) do
        local original=owner[key]
        if type(original)=="function" then
            local row=newRow(p,prefix..key)
            -- Do not catch or change the wrapped function's errors or results.
            -- An interrupted call remains visible as an unfinished span.
            local function wrapper(...)
                local t=begin(p,row)
                if not t then return original(...) end
                return finish(p,row,t,original(...))
            end
            p.hooks[#p.hooks+1]={owner=owner,key=key,original=original,wrapper=wrapper}
            owner[key]=wrapper
        end
    end
end
local function memoryQuiet(self)
    if self.Client:Combat() or self.responseWorldLoading or self.recoveryPending or self.corpseOpen
        or self.pendingResponseBatch or self.nrtBuildingUI then return false end
    for _,item in pairs(self.state and self.state.items or {}) do
        if item.status=="open" or (item.voting=="open" and item.status~="awarded") then return false end
    end
    local sr=self.SoftRes
    local round=sr and sr.session and sr.session.round
    if round and not round.closed then return false end
    if self.NetworkQueueStats and self:NetworkQueueStats()>0 then return false end
    return true
end
local function sampleMemory(self,p,now)
    if not p.memoryAvailable then return end
    if not memoryQuiet(self) then
        p.memorySkipped=p.memorySkipped+1;p.nextMemoryAt=now+15;return
    end
    p.nextMemoryAt=now+60
    local start=readClock(p)
    local ok,result=self.Client:Call("UpdateAddOnMemoryUsage")
    local good,kiB=self.Client:Call("GetAddOnMemoryUsage",addonName)
    local stop=readClock(p)
    if start and stop and stop>=start and stop-start<=60000 then
        p.memoryUpdateMax=math.max(p.memoryUpdateMax or 0,stop-start)
    end
    if not ok or result==false or not good or not numeric(kiB) then
        p.memoryErrors=p.memoryErrors+1;return
    end
    p.memoryFirst=p.memoryFirst or kiB;p.memoryLast=kiB
    p.memoryPeak=math.max(p.memoryPeak or 0,kiB)
    p.memoryCount=p.memoryCount+1;p.lastMemoryAt=now
    p.memoryHistory[(p.memoryCount-1)%60+1]={at=math.max(0,now-p.startedAt),kiB=kiB}
end
function A:StartPerformanceMonitor()
    if self.performanceRecording then self:StopPerformanceMonitor(true) end
    local now=self.Client:Uptime()
    local p={active=true,startedAt=now,clockErrors=0,discontinuities=0,rows={},spikes={},hooks={},
        memoryCount=0,memorySkipped=0,memoryErrors=0,memoryHistory={},nextMemoryAt=now}
    self.performanceProfile=p;self.performanceRecording=true
    for _,candidate in ipairs({{"debugprofilestop",1},{"GetTimePreciseSec",1000}}) do
        local fn=self.Client:Get(candidate[1])
        if type(fn)=="function" then
            p.clock,p.scale=fn,candidate[2]
            if readClock(p) then p.clockName=candidate[1];break end
        end
    end
    local updateMemory,getMemory=self.Client:Get("UpdateAddOnMemoryUsage"),self.Client:Get("GetAddOnMemoryUsage")
    p.memoryAvailable=type(updateMemory)=="function" and type(getMemory)=="function"
    sampleMemory(self,p,now)
    if p.clock then
        p.scheduler=newRow(p,"NRT.Scheduler (work frames)")
        install(p,self,methods,"NRT.")
        install(p,self.SoftRes,softMethods,"SoftRes.")
    end
end
function A:StopPerformanceMonitor(skipFinal)
    local p=self.performanceProfile
    if not p or not p.active then return end
    self.performanceRecording=false;p.active=false
    detach(p)
    local now=self.Client:Uptime()
    if not skipFinal and (not p.lastMemoryAt or now-p.lastMemoryAt>=5) then sampleMemory(self,p,now) end
    p.endedAt=now;p.clock=nil
end
function A:BeginPerformanceScheduler()
    local p=self.performanceProfile
    if p and p.scheduler then return p,p.scheduler,begin(p,p.scheduler) end
end
function A:EndPerformanceScheduler(p,row,t) return finish(p,row,t) end
function A:TickPerformanceMonitor()
    local p=self.performanceProfile
    if not p or not p.active then return end
    if p.memoryAvailable then
        local now=self.Client:Uptime()
        if now>=p.nextMemoryAt then sampleMemory(self,p,now) end
    end
    if not p.clock and p.hooks then detach(p) end
end
local function p95(row)
    local count=0;local rank=math.ceil(row.completed*.95)
    for i,b in ipairs(buckets) do
        count=count+(row.bins[i] or 0)
        if count>=rank then return string.format("<=%g",b) end
    end
    return "n/a"
end
function A:PerformanceReportLines(lines)
    local p=self.performanceProfile
    if not p then lines[#lines+1]="Performance monitor: off (no recording this login)";return end
    lines[#lines+1]=string.format("Performance monitor: %s | %.1fs | timing: %s%s",
        p.active and "recording" or "stopped",math.max(0,(p.endedAt or self.Client:Uptime())-p.startedAt),
        p.clockName or "unavailable",p.active and p.clockName and not p.clock and " (clock failed; timing disabled)" or "")
    lines[#lines+1]="Inclusive elapsed milliseconds: nested calls overlap; totals are NOT exclusive CPU or frame rate."
    lines[#lines+1]=string.format("Clock errors: %d | discontinuities discarded: %d | unfinished spans may be interrupted/errors",
        p.clockErrors,p.discontinuities)
    local sorted={}
    for _,r in ipairs(p.rows) do if r.started>0 then sorted[#sorted+1]=r end end
    table.sort(sorted,function(x,y) if x.total==y.total then return x.label<y.label end;return x.total>y.total end)
    for _,r in ipairs(sorted) do
        local stats=r.completed>0 and string.format("total %.2f | avg %.3f | p95 %s | max %.2f",
            r.total,r.total/r.completed,p95(r),r.max) or "no valid timings"
        lines[#lines+1]=string.format("%s | calls %d | %s | >=8ms %d | >=16ms %d | invalid %d | unfinished %d",
            r.label,r.completed,stats,r.slow,r.verySlow,r.invalid,r.started-r.completed-r.invalid)
    end
    local slow={}
    for i,s in ipairs(p.spikes) do slow[i]=s end
    table.sort(slow,function(x,y) return x.ms>y.ms end)
    if #slow>0 then lines[#lines+1]="Worst 20 inclusive calls (>=8ms):" end
    for _,s in ipairs(slow) do
        lines[#lines+1]=string.format("+%.1fs %s %.2fms",s.at,s.label,s.ms)
    end
    if not p.memoryAvailable then lines[#lines+1]="Addon memory: native API unavailable"
    else
        lines[#lines+1]=string.format("Addon memory (KiB): samples %d | deferred %d | failed %d",
            p.memoryCount,p.memorySkipped,p.memoryErrors)
        if p.memoryCount>0 then
            lines[#lines+1]=string.format("First %.1f | latest %.1f | sampled peak %.1f | change %+.1f",
                p.memoryFirst,p.memoryLast,p.memoryPeak,p.memoryLast-p.memoryFirst)
            for i=math.max(1,p.memoryCount-5),p.memoryCount do
                local s=p.memoryHistory[(i-1)%60+1]
                lines[#lines+1]=string.format("+%.1fs memory %.1f KiB",s.at,s.kiB)
            end
        end
        if p.memoryUpdateMax then lines[#lines+1]=string.format("Memory query max %.2fms (outside scheduler timing)",p.memoryUpdateMax) end
    end
    lines[#lines+1]="Memory samples are periodic/quiet-time observations, not a live allocation or leak measurement. Profiling itself has overhead."
end
