local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
local grouped=false
local combat=false
e.IsInGroup=function() return grouped end
e.IsInRaid=function() return false end
e.InCombatLockdown=function() return combat end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.UnitFullName=function(unit) if unit=="player" then return "Raid","Lead" end end
e.UnitClass=function() return "Warrior","WARRIOR" end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(false)
local f=a.ui.assignments
f.tabs.kicks:GetScript("OnClick")()
check(not f.configureKicks:IsShown(),"raid-wide sheet offered boss rotations")
check(a:SimpleEncounterAction("encounterAdd","Four Casters"),"failed to create test encounter")
local board=a:AssignmentBoard();local scope=board.activeEncounter
check(f.configureKicks:IsShown() and f.configureKicks:IsEnabled() and f.assignKicks:IsShown() and not f.kicks,"kick tab tools missing or redundant top button remains")
f.tabs.cc:GetScript("OnClick")()
check(not f.configureKicks:IsShown() and not f.assignKicks:IsShown(),"kick tools leaked into CC and Tranqs")
f.tabs.kicks:GetScript("OnClick")()
local imported={}
for _,name in ipairs({"Alpha-Kick","Beta-Kick","Charlie-Kick","Delta-Kick","Echo-Kick","Foxtrot-Kick"}) do
    imported[name:lower()]={character=name,class="ROGUE"}
end
imported["cannot-kick"]={character="Cannot-Kick",class="PRIEST"}
a.raidHelperRoster={rows={},members=imported}
f.configureKicks:GetScript("OnClick")()
local k=a.ui.kickRotations
check(k:IsShown() and k.source=="import","solo planning did not select the imported roster")
-- Two high-priority targets are deliberately outside the default marker order.
for i=1,4 do k.targets[i].count=2;k.targets[i].priority=9-i end
k.targets[4].name:SetText("Left caster")
k.preview:GetScript("OnClick")()
local preview=k.draft
check(preview and #preview.choices==6 and #preview.groups==4,"eligible roster or targets not resolved")
check(#k.previewRows==8 and k.status:GetText():find("2 empty kick slots",1,true),"8 requested jobs and 2 gaps not visible")
local used={}
for i,group in ipairs(preview.groups) do
    check(group.slots[1].player~="","priority extras starved a target of its first kicker")
    check((group.slots[2].player~="")== (i<=2),"available extra kickers did not go to the top priorities")
    for _,slot in ipairs(group.slots) do
        if slot.player~="" then check(not used[slot.player],"kicker was used twice");used[slot.player]=true end
    end
end
check(preview.groups[1].marker==5 and preview.groups[1].name=="Left caster" and preview.groups[2].marker==6,"target name or priority order lost")
check(not next(board.kickTargets) and #board.rows==0,"preview changed the active raid")
local uneven=a.Copy(preview.targets);uneven[5].count=3
local priorityDraft=assert(a:PreviewKickRotations(preview.stamp,uneven,"import"))
check(priorityDraft.groups[1].slots[3].player~="" and priorityDraft.groups[2].slots[2].player=="","extra coverage went to a lower-priority target too soon")
k.apply:GetScript("OnClick")()
check(board.kickTargets[scope][5].name=="Left caster" and #board.rows==8,"applied plan did not store targets and seats")
k:Hide();f.assignKicks:GetScript("OnClick")()
check(k:IsShown() and k.draft and #k.previewRows==8,"Auto-Assign did not open the saved-target preview directly")
k:Hide()
local second
for _,row in ipairs(board.rows) do if row.marker==5 and row.kickOrder==2 then second=row end end
local personal=a:PersonalAssignmentEntries(board,second.player,scope)
check(personal[2] and a:PersonalAssignmentLabel(personal[2],board,false)=="Kick 2 / Moon / Left caster","personal view missed position or target name")
check(a:AssignmentText(second,scope,board):find("Kick 2: Moon / Left caster",1,true),"raid announcement missed position or target name")
check(a:MarkerBoardRow(board,scope,"interrupt",5).kickOrder==1,"manual board no longer selects the primary seat")
check(not a:ApplyAssignmentEdit("boardCell",{kind="interrupt",encounter=scope,marker=5,value=second.player}),"manual edit could double-book a kicker")
local saved=a:CleanAssignmentPlan(a.Decode(a.Encode(a:AssignmentPlan(board))))
check(saved and saved.kickTargets[scope][5].priority==5 and #saved.rows==8,"saved/wire roundtrip lost rotation data")
local copy=a:EditedAssignmentPlan(board,"copyEncounter",{name="Copy"},scope)
check(copy and copy.kickTargets[copy.activeEncounter][5].count==2 and #copy.rows==16,"copying boss omitted its rotation")
local deleted=a:EditedAssignmentPlan(copy,"encounterRemove",nil,scope)
check(deleted and not deleted.kickTargets[scope] and #deleted.rows==8,"deleting boss retained orphaned kick data")
-- Manually assigning the primary seat still works and is retained on a future preview.
local first=a:MarkerBoardRow(board,scope,"interrupt",5)
check(a:ApplyAssignmentEdit("boardCell",{kind="interrupt",encounter=scope,marker=5,value=first.player}),"manual primary edit failed")
check(a:MarkerBoardRow(board,scope,"interrupt",5).kickManual,"manual primary edit was not protected")
local stamp={board=board,scope=scope,epoch=board.epoch,revision=board.revision}
local draft=assert(a:PreviewKickRotations(stamp,board.kickTargets[scope],"import"))
check(draft.groups[1].slots[1].manual and draft.groups[1].slots[1].player==first.player,"manual pick was overwritten")
local original=draft.groups[2].slots[1].player
draft.groups[2].slots[1].player=draft.groups[1].slots[1].player
local revision=board.revision
check(not a:ApplyKickRotations(draft) and board.revision==revision,"duplicate preview partially committed")
draft.groups[2].slots[1].player=original
local member=imported[original:lower()];imported[original:lower()]=nil
check(not a:ApplyKickRotations(draft) and board.revision==revision,"an unavailable kicker was committed")
imported[original:lower()]=member
combat=true;check(not a:ApplyKickRotations(draft),"rotation committed in combat");combat=false
check(a:SimpleEncounterAction("encounterRename","New Name"),"rename for stale preview test failed")
check(not a:ApplyKickRotations(draft),"stale preview overwrote the boss plan")
stamp.revision=board.revision
local clear=assert(a:PreviewKickRotations(stamp,{},"import"))
check(a:ApplyKickRotations(clear) and #board.rows==0 and not board.kickTargets[scope],"clearing targets retained generated seats")
local legacy=a:AssignmentPlan(board)
legacy.rows[1]=a:NormaliseAssignmentRow({id=legacy.nextRow,kind="interrupt",role="interrupt",job="Skull",player="Alpha-Kick",target="Skull",marker=8,slot=8,encounter=scope})
check(a:CommitAssignmentPlan(legacy),"legacy marked kick could not load")
stamp.revision=board.revision
local fromLegacy=assert(a:PreviewKickRotations(stamp,{[8]={count=2,priority=1,name="Named caster"}},"import"))
check(fromLegacy.groups[1].slots[1].player=="Alpha-Kick" and a:ApplyKickRotations(fromLegacy),"legacy manual kicker not carried to rotation")
stamp.revision=board.revision
clear=assert(a:PreviewKickRotations(stamp,{},"import"))
check(a:ApplyKickRotations(clear) and #board.rows==1 and board.rows[1].target=="Skull" and not board.rows[1].kickOrder,"clearing rotation removed or rewrote a legacy assignment")
local legacyTwo=a:AssignmentPlan(board)
legacyTwo.rows[2]=a:NormaliseAssignmentRow({id=legacyTwo.nextRow,kind="interrupt",role="interrupt",job="Skull",player="Beta-Kick",target="Skull",marker=8,slot=8,rotation=2,encounter=scope})
legacyTwo.nextRow=legacyTwo.nextRow+1
check(a:CommitAssignmentPlan(legacyTwo),"second legacy kicker could not load")
stamp.revision=board.revision
local merged=assert(a:PreviewKickRotations(stamp,{[8]={count=2,priority=1,name="Caster"}},"import"))
check(merged.groups[1].slots[2].player=="Beta-Kick" and merged.groups[1].slots[2].manual,"second manual kicker was not preserved")
check(a:ApplyKickRotations(merged) and #board.rows==2,"converting legacy rotation duplicated seats")
check(a:AssignmentKickPosition(board.rows[2],scope,board)==2,"new kick order was lost in announcement numbering")
print("Kick rotations: "..checks.." checks passed")
