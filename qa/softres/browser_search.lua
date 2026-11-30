local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
local count=0;local function check(v,m) count=count+1;assert(v,m) end
local now=100;e.GetTime=function() return now end
e.IsInRaid=function() return false end;e.IsInGroup=function() return false end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
a:BuildUI();assert(s:StartTest());assert(confirm(s));s:ShowBrowser()
s.session.selectedInstances=nil;s.session.reserves={[a.me]={1001,1002},["Other-Realm"]={1003}}
s.catalogue={}
for _,v in ipairs({{1001,"Alpha Sword","One","A"},{1002,"Beta Shield","One","A"},{1003,"Alpha Robe","Two","B"},{1004,"Gamma Sword","One","C"}}) do
 s.catalogue[v[1]]={id=v[1],name=v[2],sources={{instance=v[3],boss=v[4]}}}
end
s:InvalidateCatalogue();s:ResetBrowserDraft();s:SelectBrowserView("all")
local f=s.browser;local revision=s.session.revision;local sent=#a.sent
-- The placeholder hook must survive all catalogue/browser setup.
local focused=false;f.search.HasFocus=function() return focused end
local hint=f.search.nrtPlaceholder
f.search:SetText("");f.search:GetScript("OnTextChanged")()
check(hint:IsShown(),"empty unfocused search lost placeholder")
focused=true;f.search:GetScript("OnEditFocusGained")()
check(not hint:IsShown(),"focused search overlaps placeholder")
f.search:SetText("typed");f.search:GetScript("OnTextChanged")()
check(not hint:IsShown() and s.searchDue~=nil,"typing lost placeholder update or debounce")
focused=false;f.search:GetScript("OnEditFocusLost")()
check(not hint:IsShown(),"blurred typed text overlaps placeholder")
f.search:SetText("");f.search:GetScript("OnTextChanged")()
check(hint:IsShown(),"clearing did not restore placeholder")
s:ShowBrowser();f.search:SetText("typed again");f.search:GetScript("OnTextChanged")()
check(not hint:IsShown(),"reopening browser replaced placeholder hook")
f.search:SetText("");f.search:GetScript("OnTextChanged")()

local function rows() return s:BrowserViewRows(s:BrowserReserveCounts()) end
local function search(text)
 f.search:SetText(text);f.search:GetScript("OnTextChanged")()
 now=now+.2;s.catalogueEvents:GetScript("OnUpdate")(s.catalogueEvents,.2)
end
for _,b in ipairs(f.navigationRows) do if type(b.entry)=="table" then check(b.entry.mode~="search" and b:GetText()~="Search Results","obsolete Search Results button remains") end end
search("ALPHA");check(s.browserMode=="all" and #rows()==2,"typing did not filter without Enter")
check(s.searchDue==nil,"debounced search did not render")
search("");check(#rows()==4,"clearing did not restore all items")
s:SelectBrowserView("all","One","A");search("Alpha")
check(s.browserInstance=="One" and s.browserBoss=="A" and #rows()==1 and rows()[1].id==1001,"search escaped dungeon/boss scope")
search("Robe");check(#rows()==0 and f.empty:GetText():find("Clear the search",1,true),"no-match search escaped scope or lacks guidance")
search("");check(#rows()==2 and s.browserBoss=="A","clear lost boss context")
s:SelectBrowserView("mine");search("Robe");check(#rows()==0 and s.browserMode=="mine","My Reservations search included others' picks")
search("beta");check(#rows()==1 and rows()[1].id==1002,"My Reservations name filter failed")
s:SelectBrowserView("reserved");search("Sword");check(#rows()==1 and rows()[1].id==1001,"All Reservations search included unreserved loot")
s:ToggleBrowserFavourite(1001);s:ToggleBrowserFavourite(1003);s:SelectBrowserView("favourites")
search("Shield");check(#rows()==0 and s.browserMode=="favourites","favourites search included a non-favourite")
search(" 1003 ");check(#rows()==1 and rows()[1].id==1003,"trimmed item-ID filter failed")
check(f.listTitle:GetText()=="My Favourites","search replaced view title")
search("");check(#rows()==2,"clear did not restore full favourites")
-- Even an uncached reserved item must obey the query rather than bypass it.
s.catalogue[1002]=nil;s:InvalidateCatalogue()
e.C_Item=e.C_Item or {};e.C_Item.GetItemInfo=function(id) if id==1002 then return "Beta Shield","|cffffffff|Hitem:1002:0:0:0|h[Beta Shield]|h|r" end end
s:SelectBrowserView("mine");search("Alpha");check(#rows()==1 and rows()[1].id==1001,"uncached reserve bypassed name filter")
search("Shield");check(#rows()==1 and rows()[1].id==1002,"uncached reserve cannot be searched by loaded native name")
search("1002");check(#rows()==1 and rows()[1].id==1002,"uncached reserve cannot be searched by ID")
search("");check(#rows()==2,"uncached reserve lost after clearing")
s.browserItemOffset=420;search("Alpha");check(s.browserItemOffset==0,"search did not reset list offset")
check(s.session.revision==revision and table.concat(s.session.reserves[a.me],",")=="1001,1002" and #a.sent==sent,"search changed reservations or network state")
assert(s:StopTest())
print("Scoped browser search: "..count.." checks passed; live debounce, current views, dungeon/boss, favourites, uncached reserves, names/IDs, clear and offset")
