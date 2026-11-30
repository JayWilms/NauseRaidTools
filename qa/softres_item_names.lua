local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
function a:Name(unit) if unit=="player" then return self.me end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
local ready=false;local names={[5970]="Fixture Cold Boots",[5404]="Fixture Cold Ring"};local requests={}
local function link(id,label) return "|cff0070dd|Hitem:"..id.."::::::::|h["..label.."]|h|r" end
e.C_Item=e.C_Item or {}
e.C_Item.GetItemInfo=function(id) if ready and names[id] then return names[id],link(id,names[id]),3 end end
e.C_Item.RequestLoadItemDataByID=function(id) requests[id]=(requests[id] or 0)+1 end
local lib={IsReady=function() return true end,GetInstances=function() return {{name="Cold Fixture Dungeon",minLevel=20,maxLevel=30}} end,Search=function() return {5970,5404} end,
 GetSources=function() return {{instance="Cold Fixture Dungeon",boss="Fixture Boss"}} end,
 GetName=function(_,id) return ready and names[id] or nil end,
 GetInfo=function(_,id) return ready and names[id] or nil end,
 GetLink=function(_,id) return link(id,"Item "..id) end}
e.LibStub=function(name) if name=="LibItemDB-1.0" then return lib end end
a:BuildUI();check(s:StartTest(),"test start")
s.setupSelection={["Cold Fixture Dungeon"]=true};s.setup.limit:SetText("2")
check(s:ConfirmPugSetup(),"cold-cache setup")
a:ShowLootWindow();a:ShowLootTimers();local p=a.ui.lootPanels.timer
check(s:ValidSnapshot(s:PublicState()),"cold-cache snapshot invalid")
check(requests[5970] and requests[5404],"uncached test items not requested")
for _,row in ipairs(p.rows) do if row:IsShown() then
 check(row.caption:GetText():find("Loading item",1,true) and not row.caption:GetText():find("Item 5970",1,true) and not row.caption:GetText():find("Item 5404",1,true),"ID placeholder shown instead of loading")
end end
local original=a.Encode(s.session.lootEntries);local first=s.session.lootEntries[1]
s.selectedPugLoot=first.id;a:RenderLootWindows()
local cached=s.lootPaint
ready=true
-- Native cache arrivals redraw together on the next loader tick, without a revision change.
s.catalogueEvents:GetScript("OnEvent")(s.catalogueEvents,"GET_ITEM_INFO_RECEIVED",5970,true)
s.catalogueEvents:GetScript("OnEvent")(s.catalogueEvents,"ITEM_DATA_LOAD_RESULT",5404,true)
s.catalogueEvents:GetScript("OnUpdate")(s.catalogueEvents,.15)
check(cached~=nil,"render cache not exercised")
for _,row in ipairs(p.rows) do if row:IsShown() then
 local entry=s:LootEntry(row.tracked);local id=tonumber(entry.link:match("item:(%d+)"))
 check(row.caption:GetText():find(names[id],1,true),"loot row did not resolve loaded name")
end end
for _,entry in ipairs(s:TimerLootView()) do
 local id=tonumber(entry.link:match("item:(%d+)"));check(entry.link:find(names[id],1,true),"timer view retained stale ID link")
end
check(p.selection:GetText():find(names[tonumber(first.link:match("item:(%d+)"))],1,true),"management detail retained ID")
check(p.summary:GetText():sub(1,13)=="SoftRes Run |","run separator still broken")
check(not p.selection:GetText():find("PuG Run",1,true),"old run label remains")
check(a.Encode(s.session.lootEntries)==original,"display refresh mutated shared item identities")
check(s:ValidSnapshot(s:PublicState()),"refresh damaged snapshot")
-- A real catalogue name beats a stale synthetic hyperlink even without native data.
ready=false;s.catalogue[5970]={name="Shared Catalogue Boots",link=link(5970,"Item 5970"),sources={}}
check(s:ReservationItemText(5970,link(5970,"Item 5970")):find("Shared Catalogue Boots",1,true),"ID hyperlink masked known catalogue name")
s.catalogue={}
check(s:ReservationItemText(5970,"[Provider Boots]"):find("Provider Boots",1,true),"provider plain name discarded")
check(s:ReservationItemText(5970,"item:5970","Provider Name Only"):find("Provider Name Only",1,true),"provider name lost behind raw item string")
check(not s:ReservationItemText(5970,link(5404,"Wrong Item")):find("Wrong Item",1,true),"different item's name accepted")
local before=requests[5970];for i=1,5 do s:ReservationItemText(5970,link(5970,"Item 5970")) end
check(requests[5970]==before,"render repeatedly requested same item")
ready=true;s.session.history[#s.session.history+1]={id=999,item=5404,status="pending"}
local manual=false;for _,entry in ipairs(s:TimerLootView()) do if entry.srAward==999 then manual=entry.link:find(names[5404],1,true)~=nil end end
check(manual,"manually entered award timer retained ID label")
print("SoftRes item names: "..count.." checks passed; cold cache, native arrival redraw, catalogue/provider fallback, snapshot identity, timers and ASCII separator")
