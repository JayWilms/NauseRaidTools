local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
local grouped=true
local combat=false
local now=100
local assistant=false
local leaderUnit="player"
local starts=0
local party={player={"Raid","Lead"},party1={"Kick","Mage"},party2={"Decurse","Druid"},party3={"Other","Member"}}
e.IsInGroup=function() return grouped end
e.IsInRaid=function() return false end
e.InCombatLockdown=function() return combat end
e.GetTime=function() return now end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.UnitFullName=function(unit) local name=party[unit];if name then return name[1],name[2] end end
e.UnitClass=function() return "Mage","MAGE" end
e.UnitIsGroupLeader=function(unit) return unit==leaderUnit end
e.UnitIsGroupAssistant=function(unit) return unit=="player" and assistant end
e.UnitIsConnected=function() return true end
e.DoReadyCheck=function() starts=starts+1 end
e.GetReadyCheckStatus=function() return "waiting" end
local pendingTimers={}
e.C_Timer.After=function(delay,callback) pendingTimers[#pendingTimers+1]={at=now+delay,callback=callback} end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(false)
local f=a.ui.assignments
check(f.prePull:IsShown() and not rawget(a.ui,"prePullCheck"),"pre-pull opened automatically or missing entry point")
local plan={schema=2,raidName="Nause",activeEncounter="e1",encounters={{id="e1",name="First Boss"},{id="e2",name="Second Boss"}},
    kickTargets={e1={[5]={count=2,priority=1,name="Left caster"}},e2={[8]={count=1,priority=1,name="Other caster"}}},rows={
    {id=1,kind="interrupt",role="interrupt",marker=5,slot=5,kickOrder=1,job="Moon",target="Left caster",player="Kick-Mage",encounter="e1"},
    {id=2,kind="interrupt",role="interrupt",marker=5,slot=5,kickOrder=2,job="Moon",target="Left caster",player="Missing-Mage",encounter="e1"},
    {id=3,kind="tranq",role="tranq",marker=8,slot=8,job="Skull",target="Skull",player="Missing-Hunter",encounter="e1"},
    {id=4,kind="decurse",role="decurse",job="Decurse",target="1-2",player="Decurse-Druid",encounter="e1"},
    {id=5,kind="purge",role="purge",job="Enemy Purge",target="Enemy target",player="",encounter="e2"},
}}
check(a:CommitAssignmentPlan(plan),"could not seed test boss assignments")
check(not rawget(a.ui,"prePullCheck"),"saving a plan created a pre-pull popup")
local board=a:AssignmentBoard();local revision=board.revision;local outbound=#a.sent
local originalRows=board.rows;board.rows={}
a:ShowPrePullCheck()
local emptyCheck=a.ui.prePullCheck
check(emptyCheck.edit:IsEnabled() and not emptyCheck.reassign:IsEnabled(),"empty plan navigation is unusable or offers meaningless reassignment")
emptyCheck.edit:GetScript("OnClick")()
check(f:IsShown() and not emptyCheck:IsShown(),"empty check did not open assignment setup")
board.rows=originalRows
f.prePull:GetScript("OnClick")();local checkWindow=a.ui.prePullCheck
check(checkWindow:IsShown() and checkWindow.scope=="e1","leader could not open check for active boss")
check(starts==0 and #a.sent==outbound and board.revision==revision,"pre-pull opened a ready check or touched the plan")
check(checkWindow.edit:IsEnabled() and checkWindow.selected==nil,"Open Assignments requires an issue selection")
checkWindow.edit:GetScript("OnClick")()
check(f:IsShown() and not checkWindow:IsShown() and a:SimpleAssignmentScope()=="e1","general shortcut did not open the current boss")
f.prePull:GetScript("OnClick")()
check(checkWindow.reassign:GetText()=="Reassign Assignments" and checkWindow.reassign:IsEnabled(),"reassignment label or no-selection navigation incorrect")
checkWindow.reassign:GetScript("OnClick")()
check(a.ui.raidJobReassignments:IsShown() and not a.ui.raidJobReassignments.draft,"general reassignment did not open the player picker")
a.ui.raidJobReassignments:Hide();f.prePull:GetScript("OnClick")()
local report=checkWindow.report
check(report.kickSlots==1 and report.coverage==2 and report.backupIssues==0,"kick or Tranq coverage gap miscounted")
check(report.rows[1].title=="Moon / Left caster" and report.rows[1].detail:find("1 of 2",1,true),"kick shortfall lacked marker, name or order count")
check(report.rows[2].outgoing=="Missing-Hunter","missing hunter not reported")
local backup
for _,entry in ipairs(report.rows) do if entry.detail=="No backup assigned" then backup=entry end end
check(not backup,"unassigned optional backup was flagged")
check(not report.ready.active and checkWindow.ready:GetText():find("no recent",1,true),"missing ready check reported as passed")
local scripts=rawget(a.raidCheckEvents,"_scripts")
scripts.OnEvent(a.raidCheckEvents,"READY_CHECK","Raid-Lead",30)
check(checkWindow.report.ready.Waiting==4 and starts==0,"native ready check did not refresh the view")
scripts.OnEvent(a.raidCheckEvents,"READY_CHECK_CONFIRM","party1",true)
scripts.OnEvent(a.raidCheckEvents,"READY_CHECK_CONFIRM","party2",false)
check(checkWindow.report.ready.Ready==1 and checkWindow.report.ready["Not ready"]==1,"native ready replies lost")
now=131
for _,timer in ipairs(pendingTimers) do if timer.at<=now then timer.callback() end end
check(checkWindow.report.ready["No reply"]==2,"one-shot deadline did not refresh unanswered replies")
scripts.OnEvent(a.raidCheckEvents,"READY_CHECK_FINISHED")
check(checkWindow.report.ready["No reply"]==2,"unanswered ready checks not shown")
party.party4={"Missing","Mage"}
rawget(a.events,"_scripts").OnEvent(a.events,"GROUP_ROSTER_UPDATE")
check(checkWindow.report.kickSlots==0 and checkWindow.report.ready["Not checked"]==1,"joining player did not update kick coverage or readiness")
combat=true
checkWindow:GetScript("OnEvent")(checkWindow,"PLAYER_REGEN_DISABLED")
check(checkWindow.report==nil and checkWindow.summary:GetText():find("after combat",1,true) and starts==0,"pre-pull did work or tried to start a check in combat")
combat=false;checkWindow:GetScript("OnEvent")(checkWindow,"PLAYER_REGEN_ENABLED")
check(checkWindow.report and checkWindow.report.kickSlots==0,"pre-pull did not resume after combat")
check(a:EditAssignment("activate",nil,"e2"),"could not change boss")
report=checkWindow.report
check(checkWindow.scope=="e2" and report.kickSlots==1 and report.coverage==2,"boss change leaked first boss's jobs")
check(report.rows[2].title:find("Enemy Purge",1,true),"boss-specific Purge gap omitted")
local row=checkWindow.rows[2]
row:GetScript("OnClick")(row);check(checkWindow.edit:IsEnabled() and checkWindow.reassign:IsEnabled(),"unfilled assignment blocked general navigation")
checkWindow.edit:GetScript("OnClick")()
check(not checkWindow:IsShown() and f.panel=="cleanup" and a:SimpleAssignmentScope()=="e2","job shortcut opened the wrong boss or tab")
check(a:EditAssignment("activate",nil,"e1"),"could not return to first boss")
f.prePull:GetScript("OnClick")()
local hunter
for i,entry in ipairs(checkWindow.report.rows) do if entry.outgoing=="Missing-Hunter" then hunter=checkWindow.rows[i] end end
check(hunter~=nil,"fixture could not select missing hunter")
hunter:GetScript("OnClick")(hunter);check(checkWindow.reassign:IsEnabled(),"leader had no reassignment shortcut")
checkWindow.reassign:GetScript("OnClick")()
check(a.ui.raidJobReassignments:IsShown() and a.ui.raidJobReassignments.draft.outgoing=="Missing-Hunter","reassignment required opening the importer first")
a.ui.raidJobReassignments:Hide()
-- A regular member cannot see the optional officer panel, whereas an assistant can open it.
leaderUnit="party1";a:RefreshRoster();a.assignmentOwner="Kick-Mage";board.owner="Kick-Mage";a.assignmentBoard=board
check(not a:CanViewPrePullCheck(),"ordinary member can see officer pre-pull")
a:ShowPrePullCheck();check(not checkWindow:IsShown(),"ordinary member opened the pre-pull check")
assistant=true;a:RenderAssignments();a:ShowPrePullCheck()
check(f.prePull:IsShown() and checkWindow:IsShown(),"assistant could not see pre-pull")
local assistantRow
for i,entry in ipairs(checkWindow.report.rows) do if entry.outgoing=="Missing-Hunter" then assistantRow=checkWindow.rows[i] end end
check(assistantRow~=nil,"assistant could not see a missing assignment")
assistantRow:GetScript("OnClick")(assistantRow)
check(checkWindow.edit:IsEnabled() and not checkWindow.reassign:IsEnabled(),"assistant lost the assignment shortcut or gained the leader-only batch action")
assistant=false;rawget(a.events,"_scripts").OnEvent(a.events,"PARTY_LEADER_CHANGED")
check(not checkWindow:IsShown(),"demoted officer retained the check")
a:ShowMyAssignments(false)
local personal=a.ui.myAssignments
check(not personal.prePull:IsShown(),"ordinary raider could see the Pre-Pull shortcut")
assistant=true;a:ShowMyAssignments(false)
check(personal.prePull:IsShown() and not f:IsShown(),"assistant could not use shortcut without opening assignment editor")
personal.prePull:GetScript("OnClick")()
check(checkWindow:IsShown() and checkWindow.scope==board.activeEncounter,"shortcut did not use the active boss from the default personal view")
personal.section="e2";a:RenderMyAssignments()
check(checkWindow.scope=="e2" and not f:IsShown(),"personal boss change did not update Pre-Pull independently of the editor")
checkWindow:Hide()
personal.prePull:GetScript("OnClick")()
check(checkWindow:IsShown() and checkWindow.scope=="e2","shortcut ignored the boss selected in My Assignments")
checkWindow:Hide();a:ShowMyAssignments(true)
check(not personal.prePull:IsShown(),"practice showed officer pre-pull shortcut")
check(starts==0,"pre-pull started a ready check")
checkWindow:Hide();a:OpenSimpleAssignmentsBoard(false)
f.buffClass="WARRIOR"
local priestPlan=a:AssignmentPlan(a:AssignmentBoard())
check(a:EditMarkerBoardCell(priestPlan,{kind="buff",buff="kings",slot=6,encounter="raid",value="Absent-Paladin"}),"failed to seed Priest blessing")
check(a:EditMarkerBoardCell(priestPlan,{kind="buff",buff="fortitude",encounter="raid",value="Kick-Mage"}),"failed to seed buff")
check(a:EditMarkerBoardCell(priestPlan,{kind="buff",buff="fortitude",encounter="raid",field="backup",value="Absent-Priest"}),"failed to seed unavailable backup")
check(a:EditMarkerBoardCell(priestPlan,{kind="buff",buff="spirit",encounter="raid",value="Absent-Primary"}),"failed to seed missing primary")
check(a:EditMarkerBoardCell(priestPlan,{kind="buff",buff="spirit",encounter="raid",field="backup",value="Decurse-Druid"}),"failed to seed available backup")
local priestReport=a:BuildPrePullReport(priestPlan,"raid")
local blessing
for _,entry in ipairs(priestReport.rows) do
    if entry.row and entry.row.buff=="kings" then blessing=entry end
end
check(priestReport.coverage==1 and priestReport.backupIssues==1,"available backup or unavailable backup distorted primary coverage")
check(blessing,"missing Priest blessing did not appear")
a:OpenPrePullAssignment(blessing)
check(f.panel=="buffs" and f.buffClass=="PRIEST","blessing shortcut did not select the relevant class")
-- A non-officer gets the local takeover notice from actual roster events without opening Pre-Pull.
assistant=false
local ownClass="MAGE"
e.UnitClass=function(unit) if unit=="player" then return ownClass,ownClass end;return "Mage","MAGE" end
local notices,onScreen={},{}
e.UIErrorsFrame={AddMessage=function(_,line) onScreen[#onScreen+1]=line end}
function a:Print(line) if line:find("You're covering",1,true) then notices[#notices+1]=line end end
local takeover=a:AssignmentPlan(a:AssignmentBoard())
takeover.rows={};takeover.activeEncounter="e1"
local localName=a.me
local primary="Decurse-Druid"
assert(a:EditMarkerBoardCell(takeover,{kind="decurse",slot=1,encounter="e1",value=primary}))
assert(a:EditMarkerBoardCell(takeover,{kind="decurse",slot=1,encounter="e1",field="backup",value=localName}))
assert(a:EditMarkerBoardCell(takeover,{kind="purge",slot=1,encounter="e2",value="Absent-Shaman"}))
assert(a:EditMarkerBoardCell(takeover,{kind="purge",slot=1,encounter="e2",field="backup",value=localName}))
assert(a:EditMarkerBoardCell(takeover,{kind="dispel",slot=1,encounter="e2",value="Absent-Priest"}))
assert(a:EditMarkerBoardCell(takeover,{kind="dispel",slot=1,encounter="e2",field="backup",value=localName}))
takeover.epoch=board.epoch;takeover.revision=board.revision+1;takeover.owner="Kick-Mage"
a.assignmentBoard=takeover
a:ShowMyAssignments(false);personal.section="e1";a:RenderAssignments()
check(#notices==0 and not checkWindow:IsShown(),"healthy primary or inactive encounter triggered takeover")
local events=rawget(a.events,"_scripts").OnEvent
local reminder=rawget(a.buffReminderEvents,"_scripts").OnEvent
local original=party.party2
party.party2=nil
events(a.events,"GROUP_ROSTER_UPDATE")
check(#onScreen==1 and onScreen[1]==notices[1] and #notices==1 and notices[1]:find("Decurse",1,true) and notices[1]:find("First Boss",1,true),"leaving primary did not notify active backup")
local covering
for _,entry in ipairs(personal.entries) do
    if entry.row and entry.row.kind=="decurse" then covering=a:PersonalAssignmentLabel(entry,takeover,false) end
end
check(covering and covering:find("Covering:",1,true),"My Assignments did not show active coverage")
events(a.events,"GROUP_ROSTER_UPDATE");check(#notices==1 and #onScreen==1,"duplicate roster update repeated takeover notice")
party.party2=original;events(a.events,"GROUP_ROSTER_UPDATE")
local connected=true
e.UnitIsConnected=function(unit) return unit~="party2" or connected end
reminder(a.buffReminderEvents,"ADDON_LOADED","NauseRaidTools")
combat=true;reminder(a.buffReminderEvents,"PLAYER_REGEN_DISABLED")
connected=false;reminder(a.buffReminderEvents,"UNIT_CONNECTION","party2")
check(#notices==1,"takeover prompted in combat")
combat=false;reminder(a.buffReminderEvents,"PLAYER_REGEN_ENABLED")
check(#notices==2 and notices[2]:find("Decurse",1,true),"backup missed disconnect after combat")
check(takeover.rows[1].player==primary and not checkWindow:IsShown(),"takeover mutated the saved assignment or opened a window")
ownClass="SHAMAN";takeover.activeEncounter="e2";a:RenderAssignments()
check(#notices==3 and notices[3]:find("Purge",1,true),"active encounter switch did not notify Purge backup")
ownClass="PRIEST";a:RenderAssignments()
check(#notices==4 and notices[4]:find("Dispel",1,true) and #onScreen==4,"eligible Dispel backup missed their notice")
print("Pre-pull check: "..checks.." checks passed")
