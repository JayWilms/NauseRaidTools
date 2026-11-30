local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
function a:Name(unit) if unit=="player" then return a.me end end
e.IsInRaid=function() return false end;e.IsInGroup=function() return false end
a.Client.IsForever=function() return true end
a:ShowSettings();local u=a.ui
local function click(b) b:GetScript("OnClick")(b) end
local function top(f) local _,_,_,_,y=f:GetPoint();return -y end
local function left(f) local _,_,_,x=f:GetPoint();return x end
-- Personal/shared context, drafts, validation and explicit successful apply.
a:SelectSettingsPage("Display");check(u.settingsStatus:GetText()=="Personal Settings","display context")
a:SelectSettingsPage("Raid Tools");check(u.settingsStatus:GetText():find("Personal Settings",1,true),"raid tools context")
a:SelectSettingsPage("Responses");check(u.settingsStatus:GetText():find("Colours Are Personal",1,true),"mixed context")
local focus=true;u.responseSeconds.HasFocus=function() return focus end;u.responseSeconds.ClearFocus=function() focus=false end
u.responseSeconds:SetText("90");a:RefreshSettingsContext()
check(u.settingsAccess:GetText():find("Unsaved timer",1,true),"timer draft not marked")
click(u.applyResponseTimer)
check(a:RaidSettings().responseDuration==90 and not focus,"timer not applied")
check(u.settingsAccess:GetText()=="Response timer applied.","timer confirmation missing")
local rename=u.responseEditor[1];local oldLabel=a:ResponseOptions()[1].label;local renameFocus=true
rename.label.HasFocus=function() return renameFocus end;rename.label.ClearFocus=function() renameFocus=false end
rename.label:SetText(a:ResponseOptions()[2].label);a:RefreshSettingsContext();click(rename.save)
check(renameFocus and a:ResponseOptions()[1].label==oldLabel and rename.label:GetText()==a:ResponseOptions()[2].label,"invalid rename lost draft")
rename.label:SetText("BIS Test");click(rename.save)
check(not renameFocus and a:ResponseOptions()[1].label=="BIS Test","valid response rename not saved")
a:SelectSettingsPage("Alerts");local before=a:WarningSettings();local focused=true
u.warningUrgent.HasFocus=function() return focused end;u.warningUrgent.ClearFocus=function() focused=false end
u.warningUrgent:SetText(tostring(before.early/60));a:RefreshSettingsContext();click(u.warningApply)
check(a:WarningSettings().urgent==before.urgent and focused,"invalid warning saved or discarded draft")
check(u.settingsAccess:GetText():find("Unsaved",1,true),"invalid warning draft not shown")
u.warningUrgent:SetText("3");click(u.warningApply)
check(a:WarningSettings().urgent==180 and not focused,"warning apply")
check(u.settingsAccess:GetText()=="Warning thresholds applied.","warning feedback")
-- Full names/class colour and explicit History selection states.
e.UnitClass=function() return "Mage","MAGE" end
e.RAID_CLASS_COLORS=e.RAID_CLASS_COLORS or {};e.RAID_CLASS_COLORS.MAGE={r=.25,g=.78,b=.92};a.roster["Mage-Realm"]="party1"
local name=a:PlayerLabel("Mage-Realm")
check(name:find("|cff",1,true) and name:find("Mage Realm",1,true) and not name:find("Mage-Realm",1,true),"name presentation")
a:ShowHistory();check(u.historyAll.nrtSelected and not u.historyMine.nrtSelected,"history all selection")
a:ShowHistory(a.me);check(u.historyMine:GetText()=="My Awards" and u.historyMine.nrtSelected and not u.historyAll.nrtSelected,"history personal selection")
a:LayoutReadableWindow(u.history)
check(left(u.historyAll)+u.historyAll:GetWidth()<left(u.historyMine) and left(u.historyMine)+u.historyMine:GetWidth()<left(u.historyGuildBank),"history filters overlap")
-- Loot readiness must preserve both personal windows on entry and dismissal.
u.myAssignments:Show();u.buffReminders:Show();u.checkWindow:Show()
check(u.myAssignments:IsShown() and u.buffReminders:IsShown(),"loot check dismissed personal windows")
u.checkWindow:Hide();check(u.myAssignments:IsShown() and u.buffReminders:IsShown(),"loot check dismissal closed personal windows")
u.buffReminders:Hide();u.myAssignments:Hide()
-- Separate issue filters, including stable selected states.
a:ShowRaidChecks();local checks=u.raidChecks
click(checks.filter);check(a.raidCheckIssuesOnly and checks.filter.nrtSelected,"issues-only filter")
click(checks.allPlayers);check(not a.raidCheckIssuesOnly and checks.allPlayers.nrtSelected,"all-players filter")
check(left(checks.filter)>=left(checks.allPlayers)+checks.allPlayers:GetWidth(),"raid filters overlap")
-- Raid inheritance remains complete in boss views but compact in the overview.
a:OpenSimpleAssignmentsBoard(true);local board=a:SimpleAssignmentBoard();local plan=a:AssignmentPlan(board)
local tank="TestTank01-Practice";local other="TestTank02-Practice"
check(a:EditMarkerBoardCell(plan,{kind="tank",marker=8,value=tank}),"default tank setup")
local personal=a:PersonalAssignmentEntries(plan,tank,"all");local bosses=0
for _,entry in ipairs(personal) do if entry.heading and entry.scope~="raid" then bosses=bosses+1 end end
check(bosses==0,"unchanged duties repeated across bosses")
local found=false;for _,entry in ipairs(a:PersonalAssignmentEntries(plan,tank,"e2")) do if entry.row and entry.row.kind=="tank" and entry.row.marker==8 then found=true end end
check(found,"individual boss lost inherited tank")
check(a:EditMarkerBoardCell(plan,{kind="tank",marker=8,value=other,encounter="e1"}),"boss tank override")
check(a:EditMarkerBoardCell(plan,{kind="healer",marker=8,seat=1,value="TestHealer01-Practice",encounter="e1"}),"linked boss healer")
local reassigned=false;for _,entry in ipairs(a:PersonalAssignmentEntries(plan,tank,"all")) do if entry.scope=="e1" and entry.ended and entry.row.kind=="tank" then reassigned=true end end
check(reassigned,"reassigned inherited duty silently disappeared")
plan.owner=board.owner;plan.epoch=board.epoch;plan.revision=board.revision+1;a.assignmentPracticeBoard=plan
u.assignments.viewEncounter="e1";a:RenderAssignments()
local control=u.assignments.tables.tanks[1].controls[1]
check(control:GetText():find("Boss: ",1,true),"boss override not labelled")
click(control);local menu=u.settingsDropdown;local inherit=false
for _,choice in ipairs(menu.choices) do if choice[2]=="@inherit" then inherit=true end end
check(inherit,"restore raid-wide option missing")
local stamp=control.stamp;check(a:RestoreSimpleAssignmentDefault(control.cell,stamp),"restore raid default failed")
local restored=a:SimpleAssignmentBoard();local row=a:MarkerBoardRow(restored,"e1","tank",8)
check(row.player==tank and row.encounter=="raid","default not restored")
check(control:GetText():find("Raid: ",1,true),"inheritance not labelled")
local healer=a:MarkerBoardRow(restored,"e1","healer",8,1)
check(healer and a:PersonalAssignmentTank(healer,"e1",restored)==tank,"restoring tank broke linked healer")
check(not a:RestoreSimpleAssignmentDefault(control.cell,stamp),"stale restore accepted")
local removedPlan=a:AssignmentPlan(restored)
check(a:EditMarkerBoardCell(removedPlan,{kind="healer",role="group",slot=1,value="TestHealer01-Practice",encounter="raid"}),"group healer default setup")
check(a:EditRepeatAssignmentRows(removedPlan,"boardRemove",{kind="healer",role="group",slot=1,encounter="e2"}),"boss removal setup")
removedPlan.owner=restored.owner;removedPlan.epoch=restored.epoch;removedPlan.revision=restored.revision+1;a.assignmentPracticeBoard=removedPlan
u.assignments.viewEncounter="e2";a:RenderAssignments()
local cell={kind="healer",role="group",slot=1};local stamp={board=removedPlan,epoch=removedPlan.epoch,revision=removedPlan.revision,scope="e2",practice=true}
check(a:RestoreSimpleAssignmentDefault(cell,stamp),"removed boss row could not restore default")
check(a:MarkerBoardRow(a:SimpleAssignmentBoard(),"e2","healer",0,nil,nil,nil,1,"group").player=="TestHealer01-Practice","removed duty did not inherit again")
a:SelectSettingsPage("Advanced");a:RefreshTestControls()
check(u.testModeStatus:GetText():find("Solo Test | Assignments",1,true) and u.endActiveTest:IsEnabled(),"shared test banner missing")
click(u.endActiveTest);check(not a:ActiveTestContext() and not a.assignmentPracticeBoard,"end local assignment test")
-- Exercise all four SoftRes screens at both bounds, with repeated layout and real lists.
local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
check(s:StartTest(),"SR test start");check(confirm(s),"SR catalogue selection")
a:SelectSettingsPage("Session");check(u.settingsStatus:GetText():find("Active SoftRes Session",1,true),"active SR context shown as saved setup")
a:SelectSettingsPage("Display");check(u.settingsStatus:GetText()=="Personal Settings","SR context replaced personal context")
check(s:Command("lock"),"lock test");check(s:QueuePugLoot(1),"queue test loot")
s:RenderLeaderRolls();check(s:CloseRound(s.session,a.roster),"close test roll");check(s:RecordWinner(s.session,a.roster,a.Client:ServerTime()),"record test award")
s:ShowBrowser();s:ShowPugSetup();s:ShowAwardQueue()
local frames={s.browser,s.sessionSetup,s.leaderRollUI,s.awardUI}
for _,f in ipairs(frames) do
 check(a:CanResizeWindow(f) and f.resizeGrip,"missing SR resize grip")
 for _,size in ipairs({{1100,850},{820,580},{1000,780},{850,650}}) do
  a:ResizeReadableWindow(f,size[1],size[2]);s:LayoutManagerWindow(f)
  local scroll=f.itemsScroll or f.scroll
  check(scroll:GetHeight()>=80 and scroll:GetWidth()<=f:GetWidth()-40,"scroll viewport outside window")
  local before=top(scroll)
  for i=1,4 do s:LayoutManagerWindow(f) end
  check(top(scroll)==before,"repeated layout drift")
  local last=f.srTabs[4]
  if s:IsHost() then
   check(left(f.srTabs[2])+f.srTabs[2]:GetWidth()<=left(f.srLoot),"Reservations overlaps Loot")
   check(left(f.srLoot)+f.srLoot:GetWidth()<=left(f.srTabs[3]),"Loot overlaps Rolls")
   check(left(last)+last:GetWidth()<=f:GetWidth()-120,"manager tabs overlap Timer")
  end
 end
end
local awards=s.awardUI;click(awards.rows[1]);local height=awards:GetHeight();local listHeight=awards.scroll:GetHeight()
click(awards.correctionToggle)
check(awards:GetHeight()==height and awards.scroll:GetHeight()==listHeight-100 and awards.target:IsShown(),"corrections forced larger window")
check(top(awards.target)+awards.target:GetHeight()<awards:GetHeight(),"correction fields clipped")
click(awards.correctionToggle);check(awards.scroll:GetHeight()==listHeight,"correction close did not return list space")
s:ShowBrowser();a:ResizeReadableWindow(s.browser,1000,780)
s:ShowPugSetup();check(s.sessionSetup:GetWidth()==1000 and s.sessionSetup:GetHeight()==780,"SR tab switch lost common geometry")
s:ShowBrowser();check(s.browser:GetWidth()==1000 and s.browser:GetHeight()==780,"return tab lost geometry")
local browser=s.browser
s.session.locked=false;s:ResetBrowserDraft();s:RenderBrowser()
check(browser.picks:GetText():find("Submitted",1,true) or browser.picks:GetText():find("Not Submitted",1,true),"submission status missing")
local item=browser.rows[1];check(item.info and item.info:GetScript("OnEnter") and not item.info:GetScript("OnClick"),"browse item must use mouseover details")
e.GameTooltip={SetOwner=function(t,o) t.owner=o end,SetHyperlink=function(t,l) t.link=l end,Show=function(t) t.shown=true end,Hide=function(t) t.shown=false end,IsOwned=function(t,o) return t.owner==o end}
local comparisons=0
e.ShoppingTooltip1={Hide=function() comparisons=comparisons+1 end};e.ShoppingTooltip2=e.ShoppingTooltip1
item.info:GetScript("OnEnter")(item.info);check(e.GameTooltip.shown and e.GameTooltip.link=="item:"..item.entry.id,"mouseover item details failed")
check(comparisons==2,"equipment comparison panels remained visible")
check(item.info:GetWidth()>34,"item name is outside mouseover area")
item.info:GetScript("OnLeave")();check(not e.GameTooltip.shown,"detail tooltip stayed open")
check(s:StopTest(),"SR cleanup")
check(u.testModeStatus:GetText():find("No test running",1,true),"test controls remained stale after ending SR")
-- A shared assignment host ends through the same Settings control and immediately sees idle state.
e.IsInGroup=function() return true end;e.GetNumGroupMembers=function() return 2 end
e.UnitIsGroupLeader=function(unit) return unit=="player" end
check(a:OpenAssignmentTest(),"group assignment test start")
a:SelectSettingsPage("Advanced")
check(u.testModeStatus:GetText():find("Group Test | Assignments",1,true) and u.endActiveTest:IsEnabled(),"shared assignment test status")
click(u.endActiveTest)
check(not a:ActiveTestContext() and not u.endActiveTest:IsShown(),"shared assignment end button remained active")
print("UI streamlining: "..count.." checks passed; context, drafts, filters, persistent windows, inheritance/reset, test lifecycle and four responsive SR screens")
