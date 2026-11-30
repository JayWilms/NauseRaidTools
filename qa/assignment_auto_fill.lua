local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
local combat=false
e.IsInGroup=function() return false end
e.IsInRaid=function() return false end
e.InCombatLockdown=function() return combat end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.UnitFullName=function(unit) if unit=="player" then return "Raid","Lead" end end
e.UnitClass=function() return "Warrior","WARRIOR" end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(false)
local board=a:AssignmentBoard()
local f=a.ui.assignments
local roster={}
local function add(name,class,group) roster[name:lower()]={character=name,class=class,group=group} end
add("Alpha-Lock","WARLOCK",1);add("Bravo-Lock","WARLOCK",1);add("Faerie-Druid","DRUID",2)
add("Kick-Mage","MAGE",3);add("Only-Priest","PRIEST",4);add("Purge-Shaman","SHAMAN",4)
for i=7,20 do add("Filler"..i.."-Warrior","WARRIOR",math.ceil(i/5)) end
a.raidHelperRoster={rows={},members=roster}
local function lookup(kind,slot,debuff,scope) return a:MarkerBoardRow(board,scope or "raid",kind,nil,nil,debuff,nil,slot or 1) end
local function stamp() return {board=board,scope=a:SimpleAssignmentScope(),epoch=board.epoch,revision=board.revision} end
local function jobsByKey(draft)
    local result={};for _,job in ipairs(draft.jobs) do result[job.key]=job end;return result
end
f.tabs.debuffs:GetScript("OnClick")();check(f.autoFill:IsShown() and f.autoFill:IsEnabled(),"Debuffs Auto-Assign entry missing")
check(a:ApplyAssignmentEdit("boardCell",{kind="debuff",debuff="elements",value="Bravo-Lock",encounter="raid"}),"manual curse could not be assigned")
f.autoFill:GetScript("OnClick")();local fill=a.ui.assignmentAutoFill
check(fill:IsShown() and fill.source=="import","auto-fill did not open on the imported roster")
-- Leave the manually assigned curse out of the fill and enable two new curses plus Faerie Fire.
for _,index in ipairs({1,2,3,5}) do fill.rows[index].toggle:GetScript("OnClick")() end
fill.preview:GetScript("OnClick")()
local draft=fill.draft;local jobs=jobsByKey(draft)
check(jobs.recklessness.player=="Alpha-Lock" and jobs.weakness.player=="","one warlock was assigned two curse jobs")
check(jobs.recklessness.backup=="","an already occupied curse provider became a backup")
check(jobs.faerieFire.player=="Faerie-Druid" and jobs.faerieFire.coverage=="","debuff acquired a target or wrong provider")
check(draft.primaryGaps==1 and draft.backupGaps==3,"debuff gaps not visible before committing")
check(not lookup("debuff",1,"recklessness"),"preview changed the board")
fill.apply:GetScript("OnClick")()
check(lookup("debuff",1,"elements").player=="Bravo-Lock" and lookup("debuff",1,"recklessness").player=="Alpha-Lock","applying auto-fill overwrote the manual curse")
check(lookup("debuff",1,"weakness").player=="" and a:AssignmentTarget(lookup("debuff",1,"faerieFire"),"raid",board)=="","unfilled job or target-free display lost")
-- Separate cleanup: two decursers split four raid groups, one magic dispeller covers the raid.
f.tabs.cleanup:GetScript("OnClick")()
check(not f.autoFill:IsShown(),"raid-wide cleanup Auto-Assign was exposed")
check(not a:PreviewAssignmentAutoFill(stamp(),"cleanup","import",{["dispel:1"]=true}),"raid-wide cleanup preview was allowed")
check(a:SimpleEncounterAction("encounterAdd","Decurse encounter"),"failed to add encounter")
local firstBoss=board.activeEncounter
check(f.autoFill:IsShown(),"boss-specific cleanup entry missing")
f.autoFill:GetScript("OnClick")()
check(fill.options[1].coverage=="Groups 1–2" and fill.options[2].coverage=="Groups 3–4" and fill.options[5].coverage=="Whole Raid","coverage defaults did not follow the roster")
check(fill.options[9].coverage=="Enemy target","enemy Purge was folded into friendly coverage")
for _,job in ipairs(fill.options) do check(not job.enabled,"boss mechanic selected automatically") end
fill.preview:GetScript("OnClick")()
check(not fill.draft,"empty boss selections produced an auto-assignment preview")
for _,index in ipairs({1,2,5,9}) do fill.rows[index].toggle:GetScript("OnClick")() end
fill.preview:GetScript("OnClick")()
draft=fill.draft;jobs=jobsByKey(draft)
check(jobs["decurse:1"].player~=jobs["decurse:2"].player and jobs["decurse:1"].backup==jobs["decurse:2"].player,"group decurse assignment or reciprocal backup was wrong")
check(jobs["dispel:1"].player=="Only-Priest" and jobs["dispel:1"].backup=="","single dispeller incorrectly got a backup")
check(jobs["purge:1"].player=="Purge-Shaman" and draft.backupGaps==2 and #draft.groupGaps==0,"enemy Purge or coverage reports were wrong")
local revision=board.revision;local shaman=roster["purge-shaman"];roster["purge-shaman"]=nil
check(not a:ApplyAssignmentAutoFill(draft) and board.revision==revision,"departed provider caused a partial commit")
roster["purge-shaman"]=shaman
fill.apply:GetScript("OnClick")()
check(lookup("purge",1,nil,firstBoss).player=="Purge-Shaman" and lookup("purge",1,nil,firstBoss).target=="Enemy target","enemy Purge did not persist")
check(not lookup("purge") and not lookup("decurse") and not lookup("dispel"),"boss autofill leaked mechanics onto raid-wide defaults")
check(f.tables.cleanup[9].coverage==nil and not a:ApplyAssignmentEdit("boardCell",{kind="purge",slot=1,field="coverage",value="raid"}),"Purge accepted friendly coverage")
check(not a:ApplyAssignmentEdit("boardCell",{kind="purge",slot=1,value="Only-Priest"}),"priest was offered the shaman Purge slot")
local decurser=lookup("decurse",1,nil,firstBoss).player
local avail=roster[decurser:lower()];roster[decurser:lower()]=nil
local groupGaps=assert(a:PreviewAssignmentAutoFill(stamp(),"cleanup","import",{["decurse:1"]=true}))
check(groupGaps.jobs[1].player==decurser and not groupGaps.jobs[1].primaryAvailable,"absent manual primary was overwritten")
check(#groupGaps.groupGaps==1 and groupGaps.groupGaps[1]:find("1, 2",1,true) and not groupGaps.groupGaps[1]:find("3, 4",1,true),"group warnings included jobs outside the requested coverage")
roster[decurser:lower()]=avail
check(a:ApplyAssignmentEdit("boardCell",{kind="decurse",slot=1,field="target",value="Raid-Lead",encounter=firstBoss}),"could not set a priority target")
local targeted=assert(a:PreviewAssignmentAutoFill(stamp(),"cleanup","import",{["decurse:1"]=true}))
check(targeted.jobs[1].targetPlayer=="Raid-Lead" and targeted.jobs[1].player==decurser,"manual target or provider was overwritten")
check(#targeted.groupGaps==0,"an individual decurse job incorrectly required group coverage")
combat=true;check(not a:ApplyAssignmentAutoFill(targeted),"auto-fill committed during combat");combat=false
check(a:SimpleEncounterAction("encounterAdd","Purge encounter"),"failed to add a second encounter")
check(not a:ApplyAssignmentAutoFill(targeted),"stale preview committed in a different encounter")
local boss=board.activeEncounter
check(not lookup("purge",1,nil,boss) and not lookup("decurse",1,nil,boss),"a new boss inherited an earlier boss's assignments")
local purgeOnly=assert(a:PreviewAssignmentAutoFill(stamp(),"cleanup","import",{["purge:1"]=true}))
check(#purgeOnly.jobs==1 and #purgeOnly.groupGaps==0 and a:ApplyAssignmentAutoFill(purgeOnly),"Purge-only plan prompted unrelated dispel or decurse work")
local restored=a:CleanAssignmentPlan(a.Decode(a.Encode(a:AssignmentPlan(board))))
check(restored and a:MarkerBoardRow(restored,boss,"purge",nil,nil,nil,nil,1).player=="Purge-Shaman","Purge failed the plan/wire roundtrip")
print("Assignment auto-fill: "..checks.." checks passed")
