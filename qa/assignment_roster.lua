local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
e.UnitFullName=function(unit) if unit=="player" then return "Lead","Realm" end end
e.UnitClass=function() return "Warrior","WARRIOR" end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(true)
local panel=a.ui.assignments
check(panel.import:IsEnabled() and panel.import:GetText()=="Roster","practice roster entry missing")
panel.import:GetScript("OnClick")()
local f=a.ui.raidHelperImport
check(f:IsShown() and f.currentGroup and #f.groupRows>=20,"practice players missing from Current Group")
check(f.groupRows[1].status=="Practice" and f.groupRows[6].group==2,"practice groups or status incorrect")
check(f.rows[1].rosterName:IsShown() and not f.inputScroll:IsShown() and not f.apply:IsShown(),"Current Group mixed with import controls")
check(not f.helperTab:IsEnabled(),"practice mode enabled live imports")
panel.practice=false
a:ShowRaidHelperImport()
check(not f.currentGroup and f.inputScroll:IsShown() and not f.rows[1]:IsShown(),"Raid-Helper view failed")
f.input:SetText("unfinished JSON")
f.currentTab:GetScript("OnClick")()
check(f.currentGroup and #f.groupRows==1,"returning to solo roster failed")
f.helperTab:GetScript("OnClick")()
check(f.input:GetText()=="unfinished JSON","view switching discarded unfinished import")
f:Hide();panel.practice=false
-- Native roster is readable by an ordinary member, including clients without NRT.
e.IsInGroup=function() return true end
e.UnitIsGroupLeader=function() return false end;e.UnitIsGroupAssistant=function() return false end
e.UnitFullName=function(unit)
    if unit=="player" then return "Lead","Realm" elseif unit=="party1" then return "Mage","Realm" elseif unit=="party2" then return "Priest","Realm" end
end
e.UnitClass=function(unit)
    if unit=="party1" then return "Mage","MAGE" elseif unit=="party2" then return "Priest","PRIEST" else return "Warrior","WARRIOR" end
end
e.UnitIsConnected=function(unit) return unit~="party2" end
a:ShowAssignmentRoster()
check(f.currentGroup and #f.groupRows==3,"party roster missing native members")
local byName={};for _,row in ipairs(f.groupRows) do byName[row.character]=row end
check(byName["Mage-Realm"].class=="MAGE" and byName["Priest-Realm"].status=="Offline","class or offline status incorrect")
check(f.rows[1].rosterName:GetText():find(" ",1,true),"full display names missing")
check(not f.helperTab:IsEnabled() and not f.apply:IsShown(),"ordinary member can import assignments")
-- Raid subgroup numbers come from the native roster and sort before names.
e.IsInRaid=function() return true end
e.GetNumGroupMembers=function() return 2 end
e.UnitFullName=function(unit) if unit=="player" or unit=="raid1" then return "Lead","Realm" elseif unit=="raid2" then return "Mage","Realm" end end
e.GetRaidRosterInfo=function(index) return index==1 and "Lead-Realm" or "Mage-Realm",0,index==1 and 8 or 2 end
a:ShowAssignmentRoster()
check(#f.groupRows==2 and f.groupRows[1].character=="Mage-Realm" and f.groupRows[1].group==2 and f.groupRows[2].group==8,"raid subgroup sorting failed")
print("Assignment roster: "..checks.." checks passed")
