local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
function a:Name(unit) if unit=="player" then return self.me end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
a.Client.IsForever=function() return true end
local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
a:BuildUI();check(s:StartTest(),"test start");check(confirm(s),"content confirm");s:ShowPugSetup();local f=s.sessionSetup
local ids=s.testLibrary:Search();local names={"Complete-Example","Stacked-Example","Partial-Example","Missing-Example","Offline-Example","Consumed-Example"}
a.roster={};for i,name in ipairs(names) do a.roster[name]="raid"..i end
e.UnitIsConnected=function(unit) return unit~="raid5" end
e.UnitClass=function() return "Warrior","WARRIOR" end
e.RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43}}
s.session.limit=6;s.session.reserves={[names[1]]={ids[1],ids[2],ids[3],ids[4],ids[5],ids[6]},[names[2]]={ids[1],ids[1]},[names[3]]={ids[2]},[names[5]]={ids[3],ids[3],ids[3]},[names[6]]={ids[4],ids[4],ids[4],ids[4],ids[4]}}
s.session.history={{id=1,revision=1,item=ids[4],winner=names[6],tier="SR",roll=100,time=a.Client:ServerTime(),status="delivered",consumed=true,audit={}}}
local original=a.Copy(s.session.reserves)
local function row(name) for _,r in ipairs(f.rows) do if r.playerName==name then return r end end end
local function point(widget) local _,_,_,x,y=widget:GetPoint();return x,-y end
s.rosterFilter="All";s:RenderSessionSetup()
check(f.tableHeadings[1]:GetText()=="Player" and f.tableHeadings[2]:GetText()=="Reserved Items" and f.tableHeadings[3]:GetText()=="Status","table headings missing")
local stacked=row(names[2]);check(stacked.groupCount==1 and stacked.items[1].quantity:GetText()=="x2" and not stacked.items[2]:IsShown(),"stacked picks not merged")
check(stacked.items[1].icon:GetWidth()==24 and stacked.items[1].reserveCount==2,"item chip icon/count missing")
check(stacked.name:GetText()=="Stacked Example","full display name lost")
local missing=row(names[4]);check(missing.empty:IsShown() and missing.empty:GetText()=="No Reservations" and missing.state:GetText():find("6 Missing",1,true),"missing row unclear")
check(row(names[3]).state:GetText():find("5 Missing",1,true),"partial submission not identified")
check(row(names[5]).state:GetText():find("Offline",1,true),"offline state missing")
check(row(names[6]).state:GetText():find("6/6",1,true) and row(names[6]).state:GetText():find("1 Awarded",1,true),"consumed SR counted as missing")
for _,width in ipairs({820,850,1100}) do
 for _,size in ipairs({"Normal","Large"}) do
  check(a:SetUITextSize(size),"text size fixture")
  a:ResizeReadableWindow(f,width,650);s:RenderSessionSetup()
  local lastBottom=0
  for _,r in ipairs(f.rows) do if r.playerName then
   local _,top=point(r.frame);check(top==lastBottom,"player rows overlap or contain dead space");lastBottom=top+r.frame:GetHeight()
   local sx=select(1,point(r.state));local firstX=select(1,point(r.items[1]))
   check(firstX>=r.name:GetWidth()+8 and sx+ r.state:GetWidth()<=r.frame:GetWidth(),"columns overflow")
   for _,item in ipairs(r.items) do if item:IsShown() then
    local x,y=point(item);check(x+item:GetWidth()<=sx-12+.01 and y+item:GetHeight()<=r.frame:GetHeight(),"item chip crossed player/status bounds")
   end end
  end end
  check(lastBottom==f.content:GetHeight(),"scroll extent disagrees with wrapped rows")
  check(row(names[1]).frame:GetHeight()>row(names[2]).frame:GetHeight(),"six unique reserves did not wrap")
 end
end
s.rosterFilter="Missing";s:RenderSessionSetup()
check(row(names[3]) and row(names[4]) and not row(names[1]) and not row(names[6]),"Missing filter omitted partials or included consumed slots")
s.rosterFilter="Offline";s:RenderSessionSetup();check(row(names[5]) and not row(names[1]),"offline filter wrong")
s.rosterFilter="All";s.session.reserves[names[2]]={};s:RenderSessionSetup();stacked=row(names[2])
check(stacked.empty:IsShown() and not stacked.items[1]:IsShown() and not stacked.items[1].itemID and stacked.items[1].quantity:GetText()=="","removed stack left stale chip")
-- Every raider remains reachable, including the last wrapped row.
for i=7,40 do local name="Raider"..i.."-Example";a.roster[name]="raid"..i end
s:RenderSessionSetup();check(#f.rows==40,"raid rows missing")
f.scroll:SetVerticalScroll(100000);s:RenderSessionSetup()
check(f.scroll:GetVerticalScroll()==f.content:GetHeight()-f.scroll:GetHeight() and f.scroll.nrtScrollChrome.rail:IsShown(),"full raid scroll inaccessible")
-- Item detail remains deliberate and uses the group's exact ID.
local full=row(names[1]);e.GameTooltip={SetOwner=function(t,o) t.owner=o end,SetHyperlink=function(t,v) t.link=v end,Show=function(t) t.shown=true end,Hide=function(t) t.shown=false end,IsOwned=function(t,o) return t.owner==o end}
full.items[1]:GetScript("OnClick")(full.items[1]);check(e.GameTooltip.link=="item:"..ids[1] and e.GameTooltip.shown,"item detail wrong")
full.items[1]:GetScript("OnLeave")();check(not e.GameTooltip.shown,"detail tooltip stayed open")
for i=1,6 do check(s.session.reserves[names[1]][i]==original[names[1]][i],"render changed reserve ordering/data") end
check(s.sessionSetup.announce:GetText()=="Preview SR Info","test announcement label unclear")
local chats=0;e.SendChatMessage=function() chats=chats+1 end;f.announce:GetScript("OnClick")();check(chats==0,"test announcement sent real chat")
-- The Overview sleeps when unchanged and refreshes from actual data/events.
s:ShowPugSetup();s:Render()
local paints=0;local setText=f.status.SetText
f.status.SetText=function(control,...) paints=paints+1;return setText(control,...) end
for i=1,60 do local update=rawget(f,"_scripts").OnUpdate;if update then update(f,1) end end
for i=1,20 do s:Render() end
check(paints==0,"idle Overview or unchanged renders still rebuild the table")
s.session.reserves[names[4]]={ids[1]};s:Render()
check(paints>0 and row(names[4]).state:GetText():find("5 Missing",1,true),"reservation submission did not refresh Overview")
paints=0;s.session.locked=not s.session.locked;s:Render()
check(paints>0 and f.lock:GetText()==(s.session.locked and "Unlock reservations" or "Lock reservations"),"lock change did not refresh Overview")
paints=0;s.session.history[1].consumed=false;s:Render()
check(paints>0 and row(names[6]).state:GetText():find("1 Missing",1,true),"award consumption change did not refresh Overview")
paints=0;s.catalogueRevision=(s.catalogueRevision or 0)+1;s:Render()
check(paints>0,"loaded item metadata did not refresh Overview")
local events=s.overviewEvents;local scripts=rawget(events,"_scripts")
e.UnitIsConnected=function() return true end
paints=0;scripts.OnEvent(events,"UNIT_CONNECTION","raid5")
local pending=scripts.OnUpdate
for i=1,20 do scripts.OnEvent(events,"UNIT_CONNECTION","raid5") end
check(pending~=nil and scripts.OnUpdate==pending,"connection event burst restarted its refresh timer")
pending(events,.11)
check(paints>0 and not row(names[5]).state:GetText():find("Offline",1,true) and not scripts.OnUpdate,"online change did not refresh and return to sleep")
paints=0;scripts.OnEvent(events,"UNIT_CONNECTION","target")
check(not scripts.OnUpdate and paints==0,"unrelated unit woke Overview")
a.roster["Raider40-Example"]=nil;a.roster["Joined-Example"]="raid40"
scripts.OnEvent(events,"GROUP_ROSTER_UPDATE");scripts.OnUpdate(events,.11)
check(row("Joined-Example") and not row("Raider40-Example"),"joining/replaced roster member did not refresh Overview")
a.roster["Joined-Example"]=nil;scripts.OnEvent(events,"GROUP_ROSTER_UPDATE");scripts.OnUpdate(events,.11)
check(not row("Joined-Example"),"departed player without reserves remained in Overview")
f.filters[2]:GetScript("OnClick")();check(s.rosterFilter=="Missing" and not row(names[1]),"filter no longer refreshes the table")
f.filters[1]:GetScript("OnClick")();check(row(names[1]),"All filter did not restore submitted player")
f:Hide();paints=0;s.session.reserves[names[4]]={};s:Render()
scripts.OnEvent(events,"UNIT_CONNECTION","raid5")
check(paints==0 and not scripts.OnUpdate,"hidden Overview still paints or schedules refreshes")
s:ShowPugSetup()
check(paints>0 and row(names[4]).empty:IsShown(),"reopening Overview displayed stale reservations")
scripts.OnEvent(events,"GROUP_ROSTER_UPDATE");f:Hide()
check(not scripts.OnUpdate,"closing Overview retained a pending refresh")
check(s:StopTest(),"test cleanup")
print("SoftRes overview table: "..count.." checks passed; stacked chips, 1-6 reserves, wrapping, text/window sizes, missing/offline/consumed states and 40-player scrolling")
