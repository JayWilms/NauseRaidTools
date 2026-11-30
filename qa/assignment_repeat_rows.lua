local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
a:BuildUI();a:OpenSimpleAssignmentsBoard(true)
local f=a.ui.assignments
for i=3,4 do a.assignmentPracticePlayers["TestMage0"..i.."-Practice"]="MAGE" end
local function select(control,value)
 control:GetScript("OnClick")();local menu=a.ui.settingsDropdown;local index
 for i,choice in ipairs(menu.choices) do if choice[2]==value then index=i end end
 check(index~=nil,"dropdown missing "..value)
 a:ScrollSettingsDropdown(math.max(0,index-8));menu.rows[index-(menu.offset or 0)]:GetScript("OnClick")()
end
local function current() return a:SimpleAssignmentBoard() end
local function get(kind,slot,scope,buff)
 return a:MarkerBoardRow(current(),scope or a:SimpleAssignmentScope(),kind,0,nil,buff,nil,slot,kind=="healer" and "group" or nil)
end
local live=a:AssignmentBoard();local before=live.revision;local sent=#a.sent
f.tabs.buffs:GetScript("OnClick")()
local coveragePairs={"1-2","3-4","5-6","7-8"}
local intellect
for _,row in ipairs(f.tables.buffs) do if row.buff=="intellect" then intellect=row end end
check(intellect and intellect:IsShown(),"raid-wide intellect row missing")
select(intellect.controls[1],"TestMage01-Practice");select(intellect.controls[2],"TestMage02-Practice")
local buff=a:MarkerBoardRow(current(),"raid","buff",nil,nil,"intellect")
check(buff.player=="TestMage01-Practice" and buff.backup=="TestMage02-Practice" and a:AssignmentBuffTargetLabel(buff)=="Whole Raid","raid buff primary/backup missing")
check(not a:EditSimpleRepeatRows("boardAdd",{kind="buff",buff="intellect"}),"raid-wide buff can create duplicate provider rows")
f.tabs.tanks:GetScript("OnClick")();f.groupHealing:GetScript("OnClick")()
check(f.addHealer:IsShown() and f.headings[2]:GetText()=="Healer" and not f.tables.tanks[1]:IsShown(),"group-healing view missing")
for i=2,4 do f.addHealer:GetScript("OnClick")() end
for slot=1,4 do
 local row=f.repeatRows["healers:"..slot]
 select(row.controls[1],"TestHealer0"..slot.."-Practice");select(row.coverage,coveragePairs[slot])
 check(get("healer",slot).player=="TestHealer0"..slot.."-Practice" and get("healer",slot).target==coveragePairs[slot],"group healer or coverage lost")
end
select(f.repeatRows["healers:1"].controls[2],"TestHealer05-Practice")
check(get("healer",1).backup=="TestHealer05-Practice","group backup missing")
check(not a:SetSimpleAssignmentCell({kind="healer",role="group",slot=1},"player","TestRogue01-Practice"),"rogue accepted for group healing")
local first=get("healer",1);local defaultID=first.id
f.viewEncounter="e1";a:RenderAssignments()
check(get("healer",1).id==defaultID,"group defaults not inherited")
select(f.repeatRows["healers:1"].controls[1],"TestHealer06-Practice")
check(get("healer",1).encounter=="e1" and get("healer",1,"raid").player=="TestHealer01-Practice","boss healer override changed defaults")
select(f.repeatRows["healers:1"].coverage,"raid")
check(get("healer",1).target=="raid" and get("healer",1,"e2").target=="1-2","raid-healer coverage override incorrect")
local personal=a:PersonalAssignmentEntries(current(),"TestHealer06-Practice","e1");local found=false
for _,entry in ipairs(personal) do if entry.row and entry.row.kind=="healer" and entry.row.role=="group" then
 check(a:PersonalAssignmentLabel(entry,current(),true)=="Heal Whole Raid","personal group healing not readable");found=true
end end;check(found,"boss group heal missing from personal tracker")
f.repeatRows["healers:2"].remove:GetScript("OnClick")()
check(get("healer",2)==nil and get("healer",2,"raid").player=="TestHealer02-Practice" and not f.repeatRows["healers:2"]:IsShown(),"removing inherited boss row resurrected the default or kept the row visible")
f.viewEncounter="raid";a:RenderAssignments();select(f.repeatRows["healers:3"].coverage,"1")
check(get("healer",3,"e2").target=="1","group update not inherited by other boss")
f.tankHealing:GetScript("OnClick")();check(f.tables.tanks[1]:IsShown() and not f.addHealer:IsShown(),"tank view lost")
check(live.revision==before and #a.sent==sent,"practice repeat rows leaked into live plan")
local roundtrip=a:CleanAssignmentPlan(a.Decode(a.Encode(a:AssignmentPlan(current()))))
check(roundtrip~=nil,"group coverage invalid on wire/template roundtrip")
-- Structure operations use the same reducer for host, assistant and receivers.
local added=a:EditedAssignmentPlan(current(),"boardAdd",{kind="healer",role="group",encounter="e2"})
check(added~=nil,"boss-specific extra healer failed")
local plan=a:AssignmentPlan(current());local original=a.Encode(plan)
check(not a:EditedAssignmentPlan(current(),"boardAdd",{kind="buff",buff="intellect",encounter="e1"}),"buff rows appeared under a boss")
check(not a:EditedAssignmentPlan(current(),"boardAdd",{kind="healer",role="group",encounter="missing"}),"unknown scope accepted")
check(not a:EditedAssignmentPlan(current(),"boardRemove",{kind="healer",role="group",slot=99,encounter="raid"}),"missing row removed")
check(a.Encode(a:AssignmentPlan(current()))==original,"rejected edit changed board")
-- Assistant requests preserve role/slot in deltas, then reproduce the same plan.
a.ui.assignments.practice=false;a.assignmentBoard=a.Copy(current());a.assignmentBoard.owner=a.me;a.assignmentOwner=a.me
local network={};a.SendAssignments=function(_,op,data) network[#network+1]={op=op,data=a.Copy(data)} end
a.CanEditAssignments=function() return true end
local prior=a.Copy(a.assignmentBoard)
check(a:ApplyAssignmentEdit("boardAdd",{kind="healer",role="group",encounter="raid"}),"host structural edit failed")
local delta=network[1].data
check(delta.row.role=="group" and delta.row.encounter=="raid","structural delta lost role")
local replay=a:EditedAssignmentPlan(prior,delta.op,delta.row,delta.id)
local function same(x,y)
 if type(x)~=type(y) then return false end;if type(x)~="table" then return x==y end
 for key,value in pairs(x) do if not same(value,y[key]) then return false end end
 for key in pairs(y) do if x[key]==nil then return false end end;return true
end
check(same(a:AssignmentPlan(a.assignmentBoard),replay),"receiver structural edit diverged")
print("Repeat assignments: "..count.." checks passed; raid-wide buff pair, group healers, coverage, backup, inheritance, removal, practice isolation and reducer replay")
