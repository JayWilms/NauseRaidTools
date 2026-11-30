local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
a:BuildUI();a:OpenSimpleAssignmentsBoard(true)
local u=a.ui;local f=u.assignments;local b=a:SimpleAssignmentBoard()
local wanted={"Lucifron","Magmadar","Gehennas","Garr","Baron Geddon","Shazzrah","Sulfuron Harbinger","Golemagg the Incinerator","Majordomo Executus","Ragnaros"};local boss={}
for index,enc in ipairs(b.encounters) do boss[enc.name]=enc.id;check(wanted[index]==enc.name,"Molten Core boss names/order wrong") end
check(#b.encounters==10 and b.nextEncounter==11,"full Molten Core practice route missing")
local n=0;for _ in pairs(a.assignmentPracticePlayers) do n=n+1 end
check(n==20 and a.assignmentPracticePlayers["TestHunter01-Practice"]=="HUNTER" and a.assignmentPracticePlayers["TestHunter02-Practice"]=="HUNTER","test roster lacks hunters or changed size")
check(a:CleanAssignmentPlan(b),"seeded boss plan invalid")
local function select(control,value)
 check(control:IsEnabled(),"requested control is disabled")
 control:GetScript("OnClick")();local menu=u.settingsDropdown;check(menu and menu:IsShown(),"dropdown did not open")
 local index;for i,v in ipairs(menu.choices) do if v[2]==value then index=i end end
 check(index~=nil,"dropdown option missing: "..tostring(value));a:ScrollSettingsDropdown(math.max(0,index-8));menu.rows[index-(menu.offset or 0)]:GetScript("OnClick")()
end
local function row(kind,slot,scope) return a:MarkerBoardRow(a:SimpleAssignmentBoard(),scope or a:SimpleAssignmentScope(),kind,nil,nil,nil,nil,slot) end
for _,pair in ipairs({"1-2","3-4","5-6","7-8","1-4","5-8","raid","1","8"}) do
 check(a:ValidAssignmentCoverage(pair),"valid coverage rejected")
 local found=false;for _,v in ipairs(a:AssignmentCoverageChoices()) do if v[2]==pair then found=true end end
 check(found,"valid pair absent from choices")
end
for _,value in ipairs({"0","9","2-3","8-9","1-8","","1-2-3"}) do check(not a:ValidAssignmentCoverage(value),"unsupported coverage accepted") end
f.tabs.cleanup:GetScript("OnClick")()
check(#f.tables.cleanup==9 and f.tables.cleanup[9].kind=="purge","cleanup needs four dispels, four decurses and a separate Purge job")
for slot=1,4 do
 check(not row("dispel",slot,"raid") and not row("decurse",slot,"raid"),"cleanup practice was filled before selecting any boss jobs")
 check(f.tables.cleanup[slot].controls[1].field=="player" and f.tables.cleanup[slot].coverage~=nil,"player/group controls missing")
end
local live=a:AssignmentBoard();local liveRev=live.revision;local sent=#a.sent
for scope,targets in pairs(b.kickTargets) do
    check(scope==boss["Sulfuron Harbinger"],"other practice bosses inherited the Sulfuron kick scenario")
    for priority=1,4 do
        local target=targets[a.assignmentMarkers[priority][1]]
        check(target and target.count==2 and target.priority==priority and target.name=="Flamewaker Priest "..priority,"incorrect preconfigured Sulfuron target")
    end
end
select(f.encounter,boss["Sulfuron Harbinger"]);f.tabs.kicks:GetScript("OnClick")()
f.configureKicks:GetScript("OnClick")()
local kickWindow=u.kickRotations
local practicePlayers=a.assignmentPracticePlayers
practicePlayers["TestWarlock01-Practice"]=nil
practicePlayers["TestWarlock02-Practice"]=nil
kickWindow.preview:GetScript("OnClick")()
check(kickWindow.draft and #kickWindow.previewRows==8,"Sulfuron did not preview eight requested kick slots")
check(#kickWindow.draft.choices==6 and kickWindow.status:GetText():find("2 empty kick slots",1,true),"Sulfuron did not show the six-kicker shortfall")
for _,group in ipairs(kickWindow.draft.groups) do
    check(group.slots[1].player~="","Sulfuron left an entire add without a kicker")
end
practicePlayers["TestWarlock01-Practice"]="WARLOCK"
practicePlayers["TestWarlock02-Practice"]="WARLOCK"
kickWindow:Hide()
for _,name in ipairs(wanted) do
 select(f.encounter,boss[name])
 check(a:SimpleAssignmentScope()==boss[name],"boss selector did not change scope")
 for _,tab in ipairs({"tanks","kicks","cc","cleanup"}) do f.tabs[tab]:GetScript("OnClick")();check(f.tables[tab][1]:IsShown(),"required boss job table hidden") end
 check(#f.tables.tanks[1].controls==3 and #f.tables.cc[1].controls==3 and #f.tables.kicks>=16,"boss lacks tank/healers or kick/sheep/banish/tranq cells")
 check(f.tables.cc[1].controls[3].cell.kind=="tranq","third CC column is not tranq")
end
local majordomo=boss["Majordomo Executus"]
for position=1,4 do
 local marker=a.assignmentMarkers[position][1]
 local sheep=a:MarkerBoardRow(a:SimpleAssignmentBoard(),majordomo,"sheep",marker)
 check(sheep and sheep.target=="Flamewaker Healer "..position and sheep.player==(position<=2 and string.format("TestMage%02d-Practice",position) or ""),"Majordomo marked Sheep seed missing")
 check(not a:MarkerBoardRow(a:SimpleAssignmentBoard(),boss.Garr,"sheep",marker),"Majordomo Sheep leaked into Garr")
end
select(f.encounter,boss.Magmadar);f.tabs.cc:GetScript("OnClick")()
check(a:MarkerBoardRow(a:SimpleAssignmentBoard(),boss.Magmadar,"tranq",8).player=="TestHunter01-Practice","Magmadar first Tranq missing")
local control=f.tables.cc[1].controls[3]
control:GetScript("OnClick")()
local rotation=f.tranqRotation
check(rotation:IsShown() and #rotation.hunters==4 and rotation.draft.picks[1]=="TestHunter01-Practice","Tranq rotation lost inherited first Hunter")
a.assignmentPracticePlayers["TestHunter03-Practice"]="HUNTER"
a.assignmentPracticePlayers["TestHunter04-Practice"]="HUNTER"
check(rotation.draft.picks[2]=="TestHunter02-Practice","Magmadar second Tranq missing")
rotation.hunters[3]:GetScript("OnClick")()
for _,choice in ipairs(u.settingsDropdown.choices) do
    check(choice[2]~="TestHunter01-Practice" and choice[2]~="TestHunter02-Practice","Hunter could be picked twice")
end
a:CloseSettingsDropdown()
select(rotation.hunters[3],"TestHunter03-Practice")
rotation.hunters[4]:GetScript("OnClick")()
for tick=1,4 do a:RefreshAssignments(false) end
check(rotation:IsShown() and rotation.draft.picks[3]=="TestHunter03-Practice",
    "background refresh closed Tranq rotation or discarded Hunter picks")
check(u.settingsDropdown:IsShown() and u.settingsDropdown.owner==rotation.hunters[4],
    "background refresh closed the Hunter dropdown")
a:CloseSettingsDropdown()
select(rotation.hunters[4],"TestHunter04-Practice")
f.tabs.kicks:GetScript("OnClick")()
check(not rotation:IsShown(),"changing assignment tabs left Tranq rotation open")
f.tabs.cc:GetScript("OnClick")();control:GetScript("OnClick")()
select(rotation.hunters[3],"TestHunter03-Practice");select(rotation.hunters[4],"TestHunter04-Practice")
local stale=rotation.draft
check(a:ApplyTranqRotation(stale),"four-Hunter rotation did not save")
local saved=a:SimpleAssignmentBoard()
for position=1,4 do
    local hunter=a:MarkerBoardRow(saved,boss.Magmadar,"tranq",8,position)
    check(hunter.player==string.format("TestHunter%02d-Practice",position) and hunter.encounter==boss.Magmadar,"Tranq order or boss scope incorrect")
    check(a:AssignmentJobLabel(hunter)=="Tranq "..position,"Tranq position missing from assignment label")
end
check(control:GetText():find("4 Hunters",1,true) and not a:MarkerBoardRow(saved,boss.Garr,"tranq",8,2),"saved rotation did not stay on its boss")
check(not rotation:IsShown(),"saving the plan left a stale Tranq menu open")
check(not a:ApplyTranqRotation(stale),"stale Tranq rotation could overwrite the plan")
control:GetScript("OnClick")()
select(f.encounter,boss.Garr)
check(not rotation:IsShown(),"changing bosses left Tranq rotation open")
select(f.encounter,boss.Magmadar);f.tabs.cc:GetScript("OnClick")()
control:GetScript("OnClick")()
rotation.draft.picks[4]=rotation.draft.picks[3]
check(not a:ApplyTranqRotation(rotation.draft),"duplicate Hunter accepted when saving")
rotation.draft.picks[4]=""
check(a:ApplyTranqRotation(rotation.draft) and not a:MarkerBoardRow(a:SimpleAssignmentBoard(),boss.Magmadar,"tranq",8,4),"cleared last position kept a phantom fourth Tranq")
check(not a:SetSimpleAssignmentCell({kind="tranq",marker=8},"player","TestMage01-Practice"),"non-hunter can tranq")
select(f.encounter,boss.Lucifron);f.tabs.cleanup:GetScript("OnClick")()
f.autoFill:GetScript("OnClick")()
local fill=u.assignmentAutoFill
for _,job in ipairs(fill.options) do check(not job.enabled and not job.previous,"fresh Lucifron auto-assign inherited cleanup") end
fill.rows[1].toggle:GetScript("OnClick")();fill.rows[5].toggle:GetScript("OnClick")()
fill.preview:GetScript("OnClick")()
check(fill.draft and #fill.draft.jobs==2 and fill.draft.primaryGaps==0,"Lucifron could not preview selected cleanup jobs from scratch")
fill:Hide()
select(f.encounter,"raid")
check(a:SetSimpleAssignmentCell({kind="dispel",slot=1},"player","TestHealer01-Practice"),"could not set raid default Dispel")
check(a:SetSimpleAssignmentCell({kind="decurse",slot=1},"player","TestMage01-Practice"),"could not set raid default Decurse")
check(a:SetSimpleAssignmentCell({kind="dispel",slot=2},"player","TestHealer02-Practice"),"could not set second raid Dispel")
select(f.encounter,boss.Lucifron)
select(f.tables.cleanup[1].coverage,"3-4")
check(row("dispel",1,boss.Lucifron).target=="3-4" and row("dispel",1,"raid").target=="1-2","boss coverage changed raid defaults")
select(f.tables.cleanup[5].controls[1],"TestDruid01-Practice");select(f.tables.cleanup[5].coverage,"5-6")
check(row("decurse",1,boss.Lucifron).player=="TestDruid01-Practice" and row("decurse",1,boss.Lucifron).target=="5-6","boss decurse assignment not saved")
check(row("decurse",1,"raid").player=="TestMage01-Practice","boss decurse changed whole raid player")
check(not a:SetSimpleAssignmentCell({kind="dispel",slot=1},"player","TestHealer03-Practice"),"shaman incorrectly offered as friendly magic dispeller")
check(not a:SetSimpleAssignmentCell({kind="decurse",slot=1},"backup","TestWarlock01-Practice"),"warlock incorrectly accepted as decurse backup")
local rev=a:SimpleAssignmentBoard().revision
for _,slot in ipairs({0,5,1.5,"1"}) do check(not a:SetSimpleAssignmentCell({kind="dispel",slot=slot},"coverage","1-2"),"invalid cleanup slot accepted") end
check(a:SimpleAssignmentBoard().revision==rev,"invalid slot partially mutated plan")
select(f.encounter,"raid");f.tabs.buffs:GetScript("OnClick")()
check(not a:SetSimpleAssignmentCell({kind="buff",buff="intellect"},"coverage","1-2"),"raid-wide buff accepted subgroup coverage")
local plan=a:AssignmentPlan(a:SimpleAssignmentBoard());check(a:CleanAssignmentPlan(plan),"boss/coverage plan fails template validation")
check(a:AssignmentTarget(row("dispel",2,"raid"),"raid")=="Groups 3–4","announcement did not describe group range")
check(live.revision==liveRev and #a.sent==sent,"test boss assignments leaked into live state or transport")
print("Boss assignment jobs: "..count.." checks passed; ten Molten Core bosses, all requested jobs, class rules, group pairs, scope isolation and local practice")
