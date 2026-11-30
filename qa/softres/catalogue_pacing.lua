local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm")
local count=0;local function check(v,m) count=count+1;assert(v,m) end
local now=100;local names=0;local wrong=0;local available=true
local db={}
function db:Search() local rows={};for id=1,500 do rows[#rows+1]=id end;return rows end
function db:GetSources(id) return {{instance=id%5==0 and "Selected" or "Other",boss="Boss"}} end
function db:GetName(id) names=names+1;if id%5~=0 then wrong=wrong+1 end;return available and ("Item "..id) or nil end
function db:GetLink(id) return "|Hitem:"..id.."|h[Item "..id.."]|h" end
function a:ItemLibrary() return db end
e.GetTime=function() return now end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
a:BuildUI();s.session=s:New(a.me,"paced",2);s.session.selectedInstances={Selected=true}
function s:IsHost() return true end
function s:ServiceHostCatalogue() end
check(s:StartCatalogue(),"catalogue failed to start")
local steps=0
while s.catalogueJobs do
    local before=names;now=now+.2;s:CatalogueStep();steps=steps+1
    check(names-before<=12,"one batch loaded too many item records")
    check(steps<100,"catalogue failed to complete")
end
local total=0;for _ in pairs(s.catalogue) do total=total+1 end
check(total==100 and names==100 and wrong==0,"loaded item data from unselected dungeons or omitted selected items")
s:ShowBrowser()
local before=names
local update=rawget(s.browser,"_scripts").OnUpdate
for i=1,100 do update(s.browser,.001) end
check(names==before,"browser frame loop still advances the loader")
-- A burst of native item results queues one update rather than repainting per item.
available=false;s:StartCatalogue()
for i=1,3 do s:CatalogueStep() end
local pending={};for id in pairs(s.cataloguePending) do pending[#pending+1]=id end
check(#pending>12,"cold-item fixture too small")
local paints={browser=0,setup=0,award=0,round=0,loot=0}
function s:RenderBrowser() paints.browser=paints.browser+1 end
function s:RenderSessionSetup() paints.setup=paints.setup+1 end
function s:RenderAwardQueue() paints.award=paints.award+1 end
function s:RenderLeaderRolls() paints.round=paints.round+1 end
function a:RenderLootWindows() paints.loot=paints.loot+1 end
s.setupItemPending={}
local event=rawget(s.catalogueEvents,"_scripts").OnEvent
for _,id in ipairs(pending) do
    s.setupItemPending[id]=true
    event(nil,"GET_ITEM_INFO_RECEIVED",id,true);event(nil,"ITEM_DATA_LOAD_RESULT",id,true)
end
check(paints.browser==0 and paints.setup==0 and paints.loot==0,"item-event burst repainted windows immediately")
available=true;before=names;s:FlushCatalogueUpdates()
check(names-before<=12 and paints.browser==1 and paints.setup==1 and paints.loot==1,"item result batch exceeded budget or repainted twice")
for i=1,10 do s:FlushCatalogueUpdates() end
check(not next(s.catalogueReadyItems),"queued results did not drain")
for _,id in ipairs(pending) do check(s.catalogue[id] and not s.setupItemPending[id],"coalescing lost loaded item metadata") end
e.AtlasLoot={ItemDB={Storage={AtlasLootClassic_DungeonsAndRaids={
    One={name="Selected",items={{name="Boss",[1]={{1,5},{2,10},{3,5}}}}},
    Two={name="Other",items={{name="Boss",[1]={{1,15}}}}}
}}}}
s.atlasLibrary=nil
local atlas=s:AtlasItemLibrary()
local selected=atlas:Search({selectedInstances={Selected=true}})
check(#selected==2 and selected[1]==5 and selected[2]==10,"AtlasLoot scoped search included other dungeons or duplicate drops")
check(#atlas:Search()==3,"scoped search damaged the full instance index")
print("Catalogue pacing: "..count.." checks passed")
