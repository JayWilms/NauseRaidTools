local root="NauseRaidTools/"
local function copy(t) if type(t)~="table" then return t end;local n={};for k,v in pairs(t) do n[k]=copy(v) end;return n end
local function noop() end
local function frame() return {RegisterEvent=noop,SetScript=noop} end
local now=100000
local A={me="Leader-Realm",leader="Leader-Realm",roster={["Leader-Realm"]="raid1",["Winner-Realm"]="raid2",["Other-Realm"]="raid3"},Copy=copy,Packet=noop,Print=noop}
A.Client={ServerTime=function() return now end,InRaid=function()return true end,Combat=function()return false end,Uptime=function() return now end}
function A:IsLeader() return true end
function A:EquipmentLink(v) if type(v)=="string" and v:match("^|Hitem:%d+:.*|h%[.*%]|h$") then return v end end
-- Use a real source table for each fixture item.
function A:ItemLibrary() return {GetSources=function(_,id) if id==100 or id==200 then return {{instance="Raid"}} end end} end
local S={base=A,CreateUIFrame=frame}
local E=setmetatable({NauseRaidTools=A,StaticPopupDialogs={},CreateFrame=frame,RANDOM_ROLL_RESULT="%s rolls %d (%d-%d)"},{__index=_G})
local function loadPart(path,stop)
 local f=assert(io.open(root..path,"rb"));local src=f:read("*a");f:close()
 if stop then src=src:sub(1,assert(src:find(stop,1,true))-1) end
 assert(load(src,path,"t",E))("NauseRaidTools",S)
end
loadPart("SoftRes/Model.lua")
loadPart("SoftRes/Import.lua")
loadPart("SoftRes/Runtime.lua")
S.ChooseRun=noop;S.BrowserResults=function()return {}end;S.BrowserOptions=S.BrowserResults;S.UseBrowserInstance=noop;S.ShowBrowser=noop
loadPart("SoftRes/PugSetup.lua","local events=S:CreateUIFrame")
loadPart("SoftRes/AwardFlow.lua")
loadPart("SoftRes/SharedLoot.lua","local events=S:CreateUIFrame")
loadPart("SoftRes/Sync.lua","function S:Save()")
local notices={};function S:Publish() self:DB().session=copy(self.session) end
function S:ReservationItemText(id,link) return link or ("Item "..id) end
function S:Announce(message) notices[#notices+1]=message end
function S:Render() end
local HR,normal=100,200
local target,other=A.leader,"Other-Realm"
local s=assert(S:New(A.me,"hr-test",2));s.generation=1;s.hardReserves={[HR]=target};S.session=s
assert(S:ValidSnapshot(s))
assert(S:Reserve(s,target,{normal},"test"))
local ok,why=S:Reserve(s,other,{HR},"test");assert(not ok and why:find("hard reserved") and not s.reserves[other])
S.DecodeExport=function()return {metadata={id="x"},softreserves={{name=other,items={{id=HR}}}}}end
local p=assert(S:Preview("fake",s,function(n)return n end));assert(#p.issues==1)
p.rows={{player=other,items={HR}}};p.issues={};assert(not S:ApplyPreview(s,p));assert(not s.reserves[other])
assert(S:Reserve(s,other,{normal},"test"))
local serial=0
local function entry(id,guid) return {guid="Item-HR-"..guid,link="|Hitem:"..id..":0|h[Test "..id.."]|h",kind="timed",seconds=3600,recentPickup=true} end
local function report(...)
 serial=serial+1;return S:CollectPugLoot(other,{sid=s.id,seq=serial,sampledAt=now,entries={...}})
end
assert(report(entry(HR,1),entry(HR,2),entry(normal,3)))
assert(#s.history==0 and #s.lootEntries==3)
assert(S:Command("lock"));assert(#s.history==2)
assert(s.history[1].tier=="HR" and s.history[2].tier=="HR")
assert(s.history[1].guid~=s.history[2].guid and s.history[1].winner==target and s.history[2].winner==target)
assert(#s.reserves[target]==1 and s.hardReserves[HR]==target)
assert(S:ValidSnapshot(s));assert(not S:StartRound(s,HR,A.roster))
assert(S:QueuePugLoot(3));assert(s.round and s.round.item==normal)
local round=s.round
local before=S:PublicState()
assert(report(entry(HR,4),entry(HR,2)))
assert(#s.history==3 and s.round==round and s.lootEntries[4].status=="awarded")
assert(S:ValidSnapshot(s))
local delta=S:BuildDelta(before);assert(delta.set.hardReserves==nil)
assert(S:ApplyDelta(before,delta));assert(S.Same(before,S:PublicState()));assert(S:ValidSnapshot(before))
local saved=copy(S:DB().session);assert(saved.hardReserves[HR]==target and S:ValidSnapshot(saved))
local bad=copy(saved);bad.history[1].winner=other;assert(not S:ValidSnapshot(bad))
bad=copy(saved);bad.history[1].consumed=true;assert(not S:ValidSnapshot(bad))
bad=copy(saved);bad.reserves[other]={HR};assert(not S:ValidSnapshot(bad))
bad=copy(saved);bad.hardReserves={[HR]=1};assert(not S:ValidSnapshot(bad))
local h=s.history[3];assert(not S:AmendAward(h.id,h.revision,other,"wrong winner"))
assert(S:AmendAward(h.id,h.revision,nil,"cancel test"));assert(s.lootEntries[4].status=="collected")
assert(report(entry(HR,4)));assert(#s.history==3)
assert(S:QueuePugLoot(4));assert(#s.history==4 and s.history[4].winner==target)
assert(S:ConfirmDelivery(s.history[1].id,s.history[1].revision));assert(S:ArchivePugLoot())
assert(report(entry(HR,1)));assert(#s.history==4)
assert(#s.reserves[target]==1 and s.round==round)
-- HR target departs; copy remains pending instead of entering roll queue.
local departed="Winner-Realm"
s.hardReserves[201]=departed
A.roster[departed]=nil
assert(report(entry(201,5)));assert(#s.history==4)
local e=s.lootEntries[#s.lootEntries];assert(e.status=="collected")
assert(not S:QueuePugLoot(e.id));assert(e.status=="collected")
A.roster[departed]="raid2"
assert(report(entry(201,5)));assert(#s.history==5 and s.history[5].winner==departed)
assert(s.round==round and #s.reserves[target]==1)
assert(S:ValidSnapshot(s))
-- A preexisting timed copy after login must not be assigned without fresh evidence.
local old=entry(HR,6);old.recentPickup=nil
assert(report(old));assert(#s.history==5)
local review=s.lootEntries[#s.lootEntries];assert(review.status=="collected" and not review.hrFresh)
assert(S:QueuePugLoot(review.id));assert(#s.history==6 and s.history[6].winner==target)
-- Setup copies maps, validates chosen raid and recipient, and preserves legacy sessions.
S.setupHardReserves={[HR]=target}
assert(S:ValidateSetupHardReserves({Raid=true})[HR]==target)
assert(not S:ValidateSetupHardReserves({Other=true}))
S.setupHardReserves[HR]="Missing-Realm";assert(not S:ValidateSetupHardReserves({Raid=true}))
S.pendingHardReserves={[HR]=target}
local fresh=assert(S:New(target,"next",1));fresh.generation=2
S.pendingHardReserves[HR]=other;assert(fresh.hardReserves[HR]==target)
S.pendingHardReserves=nil
local nextRun=assert(S:New(target,"new-session",1));nextRun.generation=3
assert(not S:HardReserveTarget(nextRun,HR) and S:ValidSnapshot(nextRun))
print("PASS: HR setup and validation, double drops, lock, concurrent SR rounds, report deduplication, no SR consumed, cancellation, delivery/archive, absent recipient, snapshot/delta/save and reset for next run")
