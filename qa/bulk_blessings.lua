local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.IsInGroup=function() return false end
e.IsInRaid=function() return false end
e.UnitFullName=function(unit) if unit=="player" then return "Raid","Lead" end end
e.UnitClass=function() return "Warrior","WARRIOR" end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(true)
local f=a.ui.assignments
local live=a:AssignmentBoard();local liveRevision=live.revision;local sent=#a.sent
f.tabs.buffs:GetScript("OnClick")()
local first="TestPaladin01-Practice"
local second="TestTank02-Practice"
local kingsRow=f.tables.buffs[5]
local mightRow=f.tables.buffs[6]
local wisdomRow=f.tables.buffs[7]
check(f.tables.buffs[1]:IsShown() and not f.buffClassMenu and #f.tables.buffs==7
    and kingsRow:IsShown() and mightRow:IsShown() and wisdomRow:IsShown(),"expected seven buff rows without the obsolete class selector")
check(kingsRow.buff=="kings" and kingsRow.targets:IsEnabled()
    and mightRow.buff=="might" and wisdomRow.buff=="wisdom","missing class controls on the blessing rows")
check(a:SetSimpleAssignmentCell({kind="buff",buff="might",slot=3},"player",first),"could not reserve a conflicting blessing")
check(a:SetSimpleAssignmentCell({kind="buff",buff="kings",slot=4},"player",second),"could not seed another paladin's blessing")
local windows=#a.allWindowFrames
kingsRow.targets:GetScript("OnClick")()
local menu=f.blessingTargetsMenu
check(menu:IsShown() and menu.owner==kingsRow and #a.allWindowFrames==windows,"picker did not attach to its row")
check(menu.draft.paladin==second and not menu.apply:IsEnabled(),"picker did not select the saved blessing provider")
local function select(paladin,field)
    menu.paladin:GetScript("OnClick")()
    local dropdown=a.ui.settingsDropdown;local match
    for i,item in ipairs(dropdown.choices) do
        if item[2].paladin==paladin and item[2].field==field then match=i;break end
    end
    check(match,"missing choice "..paladin)
    a:ScrollSettingsDropdown(math.max(0,match-8));dropdown.rows[match-(dropdown.offset or 0)]:GetScript("OnClick")()
end
select(first,"player")
check(#menu.classButtons==9,"target menu did not show all nine classes")
check(menu.classButtons[1].nrtToggle and menu.classButtons[1].track and menu.classButtons[1].knob
    and menu.classButtons[1]:GetText()=="Off","class picker did not reuse Settings toggles")
check(menu.classButtons[2].reason:GetText()~="" and not menu.classButtons[2]:IsEnabled(),
    "conflicting class lacks a disabled toggle and reason")
check(not menu.classButtons[2]:IsEnabled() and not menu.classButtons[3]:IsEnabled(),"existing blessing conflicts were selectable")
menu.classButtons[1]:GetScript("OnClick")()
menu.classButtons[4]:GetScript("OnClick")()
check(menu:IsShown() and menu.apply:IsEnabled(),"target checklist closed early or lost picks")
check(menu.classButtons[1].toggleOn and menu.classButtons[1]:GetText()=="On"
    and menu.classButtons[4].toggleOn,"class switches did not reflect draft changes")
for i=1,4 do a:RefreshAssignments(false) end
local onScroll=f.scroll:GetScript("OnVerticalScroll")
if onScroll then onScroll(f.scroll,f.scroll:GetVerticalScroll()) end
check(menu:IsShown() and menu.draft.targets[1].selected and menu.draft.targets[4].selected,
    "background refresh closed the checklist or discarded its draft")
local board=a:SimpleAssignmentBoard();local rev=board.revision
check(not a:MarkerBoardRow(board,"raid","buff",nil,nil,"kings",nil,2),"checkbox changed the saved plan")
menu.apply:GetScript("OnClick")()
board=a:SimpleAssignmentBoard()
local function kings(slot) return a:MarkerBoardRow(board,"raid","buff",nil,nil,"kings",nil,slot) end
check(board.revision==rev+1 and kings(2).player==first and kings(5).player==first,"bulk apply did not commit both classes together")
check(kings(4).player==second and live.revision==liveRevision and #a.sent==sent,"another caster or live plan was changed")
check(not menu:IsShown() and kingsRow:IsShown() and mightRow:IsShown(),"applying changed the buff table layout")
kingsRow.targets:GetScript("OnClick")()
check(menu.draft.paladin==first and menu.draft.targets[1].selected and menu.draft.targets[4].selected,"did not prefill the row's paladin and saved classes")
menu.classButtons[4]:GetScript("OnClick")();menu.apply:GetScript("OnClick")()
board=a:SimpleAssignmentBoard()
check(kings(2).player==first and kings(5).player=="" and kings(4).player==second,"unticking modified unrelated classes")
kingsRow.targets:GetScript("OnClick")()
select(second,"backup")
check(menu.classButtons[1]:IsEnabled() and not menu.classButtons[3]:IsEnabled(),"backup eligibility ignored the primary")
menu.classButtons[1]:GetScript("OnClick")();menu.apply:GetScript("OnClick")()
board=a:SimpleAssignmentBoard()
check(kings(2).player==first and kings(2).backup==second,"bulk backup overwrote the primary")
kingsRow.targets:GetScript("OnClick")()
menu.classButtons[4]:GetScript("OnClick")()
check(a:SetSimpleAssignmentCell({kind="buff",buff="wisdom",slot=10},"player",second),"could not update plan for stale preview test")
check(not menu:IsShown() and not a:ApplyBulkBlessings(menu.draft),"outdated checklist stayed open or could overwrite a newer plan")
mightRow.targets:GetScript("OnClick")()
check(menu:IsShown() and menu.owner==mightRow and menu.draft.buff=="might","did not reuse the same checklist for Might")
wisdomRow.targets:GetScript("OnClick")()
check(menu.owner==wisdomRow and menu.draft.buff=="wisdom","did not switch to Wisdom")
f.tabs.debuffs:GetScript("OnClick")()
check(not menu:IsShown(),"changing tabs left the target menu open")
-- Removing a visible provider clears saved coverage rather than just its label.
f.tabs.buffs:GetScript("OnClick")()
a:CloseBlessingTargetsMenu()
local function chooseControl(control,name)
    control:GetScript("OnClick")()
    local d=a.ui.settingsDropdown;local index
    for i,item in ipairs(d.choices) do if item[2]==name then index=i;break end end
    check(index,"missing provider choice")
    a:ScrollSettingsDropdown(math.max(0,index-8));d.rows[index-(d.offset or 0)]:GetScript("OnClick")()
end
chooseControl(wisdomRow.controls[1],second)
-- Existing Wisdom for Druid must appear as actually assigned before removal.
check(wisdomRow.controls[1]:GetText():find(a:FullDisplayName(second),1,true),"saved provider missing from aggregate row")
a:CloseBlessingTargetsMenu()
chooseControl(wisdomRow.controls[1],"")
for _,job in ipairs(a:SimpleAssignmentBoard().rows) do
    check(not (job.kind=="buff" and job.buff=="wisdom" and job.player==second),"unassign left saved Wisdom coverage")
end
check(wisdomRow.controls[1]:GetText()=="Unassigned" and wisdomRow.buffStatus:GetText()~="Assigned",
    "cleared Wisdom still displays Assigned")
check(kings(4).player==second,"clearing Wisdom changed Kings")
-- Clearing one caster keeps another caster and the backup intact.
chooseControl(kingsRow.controls[1],first);a:CloseBlessingTargetsMenu()
chooseControl(kingsRow.controls[1],"")
board=a:SimpleAssignmentBoard()
check(kings(2).player=="" and kings(2).backup==second and kings(4).player==second,
    "clearing a primary removed another provider or backup")
-- An unapplied choice must never look like a saved assignment.
chooseControl(wisdomRow.controls[1],first)
check(wisdomRow.controls[1]:GetText()=="Unassigned" and wisdomRow.buffStatus:GetText()~="Assigned",
    "unapplied Paladin selection looked assigned")
a:CloseBlessingTargetsMenu()
print("Bulk blessing targets: "..checks.." checks passed")
