local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
local count=0;local function check(v,m) count=count+1;assert(v,m) end
e.IsInRaid=function() return false end;e.IsInGroup=function() return false end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
a:BuildUI();assert(s:StartTest());assert(confirm(s));s:ShowBrowser();s:SelectBrowserView("all")
local f=s.browser;local row=f.rows[1];local id=row.entry.id;local me=a.me
local revision=s.session.revision;local picks=table.concat(s.browserDraft,",");local sent=#a.sent
local function favouriteNav()
 for _,button in ipairs(f.navigationRows) do if type(button.entry)=="table" and button.entry.mode=="favourites" then return button end end
end
check(favouriteNav() and favouriteNav():GetText()=="My Favourites (0)","favourites view/count missing")
local desaturated,alpha
row.favourite.icon.SetDesaturated=function(_,v) desaturated=v end;row.favourite.icon.SetAlpha=function(_,v) alpha=v end
s:RenderBrowser();check(desaturated==true and alpha<1,"unsaved star is not muted")
row.favourite:GetScript("OnClick")()
check(s:BrowserFavourites()[id]==true and desaturated==false and alpha==1,"click did not save/yellow star")
check(favouriteNav():GetText()=="My Favourites (1)","favourite count not refreshed")
check(s.session.revision==revision and table.concat(s.browserDraft,",")==picks and #a.sent==sent,"bookmark changed SR draft/session/network")
favouriteNav():GetScript("OnClick")()
check(s.browserMode=="favourites" and #s:BrowserViewRows(s:BrowserReserveCounts())==1 and f.rows[1].entry.id==id,"favourites view did not filter")
check(f.listTitle:GetText()=="My Favourites","favourites heading missing")
s:ShowPugSetup();s:ShowBrowser();check(s.browserMode=="favourites" and s:BrowserFavourites()[id],"view lost on tab switch")
-- Star is separate from the item tooltip and action columns at every window size.
for _,width in ipairs({820,850,1100}) do
 a:ResizeReadableWindow(f,width,650);s:RenderBrowser()
 local r=f.rows[1];local function x(c) local _,_,_,v=c:GetPoint();return v end
 check(x(r.favourite)>=r.info:GetWidth() and x(r.favourite)+r.favourite:GetWidth()<=x(r.count),"star overlaps item/count")
end
s.session.locked=true;s:RenderBrowser();row=f.rows[1]
check(row.favourite:IsEnabled() and not row.add:IsEnabled(),"locked run blocked personal bookmark or allowed reserve")
row.favourite:GetScript("OnClick")()
check(s:BrowserFavourites()[id]==nil and #s:BrowserViewRows(s:BrowserReserveCounts())==0 and f.empty:IsShown(),"unfavourite did not remove row/empty view")
check(f.empty:GetText():find("No favourites for this run",1,true),"empty favourites guidance missing")
check(s:ToggleBrowserFavourite(id),"could not re-add favourite")
s.session.locked=false
-- Search filters favourites without changing the selected view.
f.search:SetText(tostring(id));f.search:GetScript("OnTextChanged")();s:RenderBrowser()
check(s.browserMode=="favourites" and f.rows[1].entry.id==id,"item-ID search failed")
f.search:SetText("");f.search:GetScript("OnTextChanged")();s:RenderBrowser()
check(s.browserMode=="favourites","clear search did not return to favourites")
-- Save a favourite from another instance, then verify the current run filters it.
local outside
for candidate,entry in pairs(s.catalogue) do for _,source in ipairs(entry.sources) do if source.instance=="Fixture Raid" then outside=candidate end end end
assert(outside);s:ToggleBrowserFavourite(outside)
s.session.selectedInstances={["Fixture Dungeon"]=true};s:InvalidateCatalogue();s:RenderBrowser()
for _,entry in ipairs(s:BrowserViewRows(s:BrowserReserveCounts())) do check(entry.id~=outside,"out-of-run favourite leaked into SR list") end
check(s:BrowserFavourites()[outside],"filter erased saved favourite")
a.me="Other-Realm";s:RenderBrowser();check(next(s:BrowserFavourites())==nil,"favourites leaked between characters")
a.me=me;s:RenderBrowser();check(s:BrowserFavourites()[id] and s:BrowserFavourites()[outside],"original character favourites lost")
check(not s:ToggleBrowserFavourite(0) and not s:ToggleBrowserFavourite("item:1"),"invalid favourite ID accepted")
assert(s:StopTest());assert(s:StartTest());assert(confirm(s));s:ShowBrowser();s:SelectBrowserView("favourites")
check(s:BrowserFavourites()[id] and #s:BrowserViewRows(s:BrowserReserveCounts())>=1,"favourites lost across sessions")
-- Reload-style fresh environment reads the saved per-character preference.
local saved=a.Copy(e.NauseRaidToolsDB)
local aa,ee,ss=make("Leader-Realm");ee.NauseRaidToolsDB=saved
check(ss:BrowserFavourites()[id] and ss:BrowserFavourites()[outside],"favourites did not survive reload")
check(s:PublicState().softResFavourites==nil and s.session.softResFavourites==nil,"personal favourites entered shared state")
assert(s:StopTest())
print("SoftRes favourites: "..count.." checks passed; stars, scoped views, SR isolation, locks, search, resize, characters, future sessions and reload")
