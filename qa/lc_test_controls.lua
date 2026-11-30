local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local count=0;local function check(v,m) count=count+1;assert(v,m) end
for _,mode in ipairs({"PARTY","RAID"}) do
 local names={"Leader-Realm","Raider-Realm"};local queue={};local clients={}
 for _,name in ipairs(names) do
  local a,e,s=make(name);clients[name]={a=a,e=e,s=s}
  e.IsInGroup=function() return true end;e.IsInRaid=function() return mode=="RAID" end
  e.GetNumGroupMembers=function() return 2 end
  function a:Name(unit)
   if unit=="player" then return name end
   if unit=="party1" then return name==names[1] and names[2] or names[1] end
   local index=tonumber((unit or ""):match("^raid(%d+)$"));return index and names[index]
  end
  e.UnitIsGroupLeader=function(unit) return a:Name(unit)==names[1] end
  e.UnitIsConnected=function() return true end
  a.Send=function(_,p,target) p.protocol=a.protocol;queue[#queue+1]={from=name,p=a.Copy(p),target=target};return true end
  a:RefreshRoster();a:ShowSettings();a:SelectSettingsPage("Advanced")
 end
 local host,peer=clients[names[1]].a,clients[names[2]].a
 local function pump()
  local loops=0
  while #queue>0 do
   loops=loops+1;assert(loops<1000,"packet loop")
   local m=table.remove(queue,1)
   for name,c in pairs(clients) do if name~=m.from and (not m.target or m.target==name) then c.a:Packet(m.from,c.a.Copy(m.p)) end end
  end
 end
 local publish=host.Publish;local ended=0
 function host:Publish(action)
  if action and action.op=="end" then
   check(self.demo and self.groupTest,"test context cleared before end broadcast")
   ended=ended+1
  end
  return publish(self,action)
 end
 for attempt=1,3 do
  host.ui.lootCouncilTest:GetScript("OnClick")();pump()
  check(host.demo and host.groupTest and host.state,mode.." host failed to start")
  check(peer.demo and peer.groupTest and peer.state,mode.." participant failed to receive test")
  check(host.ui.lootCouncilTest:GetText()=="End Loot Council test",mode.." start label wrong")
  host.ui.lootPanels.timer.window:Hide();host.ui.popup:Hide();host.ui.main:Hide()
  check(host.demo and host.ui.lootCouncilTest:GetText()=="End Loot Council test","closing windows unexpectedly ended test")
  host.ui.lootCouncilTest:GetScript("OnClick")()
  -- Inspect immediately: reopening settings or refreshing would mask the bug.
  check(not host.demo and not host.groupTest and not host.state,mode.." host test remains active")
  check(host.ui.lootCouncilTest:GetText()=="Start Loot Council test",mode.." end label remains stale")
  check(host.ui.lootCouncilTest:IsEnabled() and host.ui.softResTest:IsEnabled(),"idle controls not restored")
  pump()
  check(not peer.demo and not peer.groupTest and not peer.state,mode.." peer did not end")
  check(peer.ui.lootCouncilTest:GetText()=="Start Loot Council test",mode.." peer end label wrong")
 end
 check(ended==3,"end broadcast missing")
end
print("LC test controls: "..count.." checks passed; party/raid, repeated actual button clicks, window closure, broadcast ordering and peer cleanup")
