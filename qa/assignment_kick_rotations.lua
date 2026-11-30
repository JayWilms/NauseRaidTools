local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
a:BuildUI();a:OpenSimpleAssignmentsBoard(true);local f=a.ui.assignments
local function board() return a:SimpleAssignmentBoard() end
local function row(position,scope,marker)
 return a:MarkerBoardRow(board(),scope or a:SimpleAssignmentScope(),"interrupt",marker or 8,nil,nil,nil,nil,nil,position)
end
local function select(control,value)
 control:GetScript("OnClick")();local menu=a.ui.settingsDropdown;local index
 for i,choice in ipairs(menu.choices) do if choice[2]==value then index=i end end
 check(index~=nil,"missing player "..value)
 a:ScrollSettingsDropdown(math.max(0,index-8));menu.rows[index-(menu.offset or 0)]:GetScript("OnClick")()
end
local initial=row(1,"raid");local legacyID,legacySlot=initial.id,initial.slot
local live=a:AssignmentBoard();local revision=live.revision;local sent=#a.sent
f.tabs.kicks:GetScript("OnClick")()
check(f.tabs.kicks:GetText()=="Kicks" and f.tabs.cc:GetText()=="CC & Tranqs","kick tab not separated")
check(#f.tables.kicks==16 and #f.tables.cc[1].controls==3,"default two positions per marker missing")
for _,entry in ipairs(a.assignmentMarkers) do
 check(f.repeatRows["kick:"..entry[1]..":1"]:IsShown() and f.repeatRows["kick:"..entry[1]..":2"]:IsShown(),"marker lacks two kick dropdowns")
end
select(f.repeatRows["kick:8:2"].controls[1],"TestRogue02-Practice")
check(row(1).id==legacyID and row(1).slot==legacySlot and row(1).player=="TestRogue01-Practice","first kick lost old identity")
check(row(2).player=="TestRogue02-Practice" and row(2).backup=="","second kick treated as backup")
check(not a:SetSimpleAssignmentCell({kind="interrupt",marker=8,rotation=2},"player","TestRogue01-Practice"),"duplicate player accepted in two positions")
check(not a:SetSimpleAssignmentCell({kind="interrupt",marker=8,rotation=2},"player","TestHealer01-Practice"),"wrong class accepted")
for position=3,4 do f.kickAddButtons[8]:GetScript("OnClick")();check(f.repeatRows["kick:8:"..position]:IsShown(),"Add Player did not extend rotation") end
select(f.repeatRows["kick:8:3"].controls[1],"TestMage01-Practice")
select(f.repeatRows["kick:8:4"].controls[1],"TestWarlock01-Practice")
check(f.repeatRows["kick:8:4"].controls[1]:GetText():find("Felhunter",1,true),"pet-only kick label missing")
for position,player in ipairs({"TestRogue01-Practice","TestRogue02-Practice","TestMage01-Practice","TestWarlock01-Practice"}) do
 local found=false
 for _,entry in ipairs(a:PersonalAssignmentEntries(board(),player,"raid")) do
  if entry.row and entry.row.kind=="interrupt" and entry.row.marker==8 then
   check(not entry.backup and a:PersonalAssignmentLabel(entry,board(),true)=="Interrupt "..a:AssignmentOrdinal(position),"personal kick order wrong")
   check(a:AssignmentText(entry.row,"raid",board()):find("Interrupt "..a:AssignmentOrdinal(position),1,true),"announcement lacks order")
   found=true
  end
 end
 check(found,"player missing from rotation tracker")
end
local fourthID=row(4).id
f.repeatRows["kick:8:3"].remove:GetScript("OnClick")()
check(row(3)==nil and row(4).id==fourthID and f.repeatRows["kick:8:4"].order:GetText()=="Kick 3","removing position changed stable ID or display order")
local entry={row=row(4),scope="raid"}
check(a:PersonalAssignmentLabel(entry,board(),true)=="Interrupt 3rd","tracker disagrees with compacted visible order")
f.viewEncounter="e1";a:RenderAssignments()
check(row(2).encounter=="raid","second kick not inherited")
select(f.repeatRows["kick:8:2"].controls[1],"TestMage02-Practice")
check(row(2).encounter=="e1" and row(2).player=="TestMage02-Practice" and row(2,"raid").player=="TestRogue02-Practice","boss rotation changed default")
f.repeatRows["kick:8:4"].remove:GetScript("OnClick")()
check(not row(4) and row(4,"raid") and not f.repeatRows["kick:8:4"]:IsShown(),"boss removal resurrected inherited kick")
local saved=a:CleanAssignmentPlan(a.Decode(a.Encode(a:AssignmentPlan(board()))))
check(saved and a:MarkerBoardRow(saved,"e1","interrupt",8,nil,nil,nil,nil,nil,4)==nil,"save/snapshot lost removed position")
f.kickAddButtons[8]:GetScript("OnClick")()
check(row(3) and row(3).encounter=="e1","boss extra kick did not use a free stable position")
select(f.repeatRows["kick:8:3"].controls[1],"TestTank01-Practice")
check(row(3).player=="TestTank01-Practice" and row(3,"raid")==nil,"boss extra player leaked to other scopes")
f.viewEncounter="raid";a:RenderAssignments()
check(not a:SetSimpleAssignmentCell({kind="interrupt",marker=8,rotation=1},"player","TestMage02-Practice"),"default edit created duplicate player in a boss rotation")
check(row(1).player=="TestRogue01-Practice","failed default edit mutated board")
for _,position in ipairs({0,-1,1.5,41,"2"}) do
 check(not a:EditedAssignmentPlan(board(),"boardCell",{kind="interrupt",marker=8,rotation=position,value="",encounter="raid"}),"invalid position accepted")
end
for _,value in ipairs({{1,"1st"},{2,"2nd"},{3,"3rd"},{11,"11th"},{12,"12th"},{13,"13th"},{21,"21st"},{22,"22nd"},{23,"23rd"}}) do check(a:AssignmentOrdinal(value[1])==value[2],"ordinal wrong") end
check(live.revision==revision and #a.sent==sent,"local rotation practice changed or sent live assignments")
print("Kick rotations: "..count.." checks passed; first/second/extra positions, legacy IDs, classes, duplicates, inheritance, removal, personal order and persistence")
