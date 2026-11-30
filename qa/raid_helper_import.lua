local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(value,message) checks=checks+1;assert(value,message) end
local grouped=false
local combat=false
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.UnitFullName=function(unit) if unit=="player" then return "Raid","Lead" end end
e.UnitClass=function() return "Warrior","WARRIOR" end
e.IsInGroup=function() return grouped end
e.IsInRaid=function() return false end
e.InCombatLockdown=function() return combat end
e.UnitIsGroupLeader=function() return false end
e.UnitIsGroupAssistant=function() return false end
a:RefreshRoster();a:BuildUI()
local signupJSON=[=[{"title":"Guild raid","serverId":"882548417914035200","signUps":[
 {"id":882548417914035201,"name":"Moon","className":"Priest","roleName":"Healers"},
 {"id":"882548417914035202","name":"Moon","className":"Mage"},
 {"name":"DruidSignup","className":"Late","class":"Druid"},
 {"name":"Standby","className":"Bench"},
 {"name":"Raid Lead","className":"Warrior","roleName":"Tanks"}]}]=]
check(a.ui.assignmentChooser.import~=nil and a.ui.assignments.import~=nil,"missing import entry point")
a:ShowRaidHelperImport()
local f=a.ui.raidHelperImport
check(f:IsShown(),"could not open importer")
f.input:SetText(signupJSON);f.previewButton:GetScript("OnClick")()
local p=f.preview
check(p and #p.rows==5,"event export did not parse")
check(p.rows[1].id=="882548417914035201" and p.rows[2].id=="882548417914035202","Discord snowflakes lost precision")
check(p.rows[1].character==nil and p.rows[1].key~=p.rows[2].key,"Discord nicknames collided")
check(p.rows[3].status=="Late" and p.rows[4].status=="Bench","sign-up statuses lost")
check(p.rows[5].character=="Raid-Lead","full live character name not matched")
f.rows[1]:GetScript("OnClick")(f.rows[1]);f.character:SetText("Healer Moon");f.match:GetScript("OnClick")()
f.rows[2]:GetScript("OnClick")(f.rows[2]);f.character:SetText("Mage Moon");f.match:GetScript("OnClick")()
check(e.NauseRaidToolsDB.raidHelperMatches==nil,"preview wrote to disk before applying")
f.apply:GetScript("OnClick")()
check(a.raidHelperRoster and a.raidHelperRoster.members["healer-moon"].role=="HEALER","confirmed roster metadata missing")
check(e.NauseRaidToolsDB.raidHelperMatches["id:882548417914035201"][1]=="Healer-Moon","remembered alias missing")
check(e.NauseRaidToolsDB.raidHelperMatches["id:882548417914035202"][1]=="Mage-Moon" and e.NauseRaidToolsDB.raidHelperRoster==nil,"session data persisted")
check(f.input:GetText()=="" and not f.preview,"raw JSON or draft retained after applying")
local choices=a:SimpleAssignmentPlayerChoices(nil,{kind="buff",buff="fortitude"},false)
check(#choices==2 and choices[2][2]=="Healer-Moon","imported priest not offered by the assignment picker")
local renamedJSON=signupJSON:gsub('"name":"Moon"','"name":"NewNick"')
local renamed=assert(a:PreviewRaidHelper(renamedJSON))
check(renamed.rows[1].character=="Healer-Moon" and renamed.rows[2].character=="Mage-Moon","nickname change lost a Discord ID match")
-- Single-character records from the earlier importer remain readable and upgrade on save.
e.NauseRaidToolsDB.raidHelperMatches["id:882548417914035201"]="Healer-Moon"
f.input:SetText(renamedJSON);f.previewButton:GetScript("OnClick")()
f.rows[1]:GetScript("OnClick")(f.rows[1]);check(f.saved:IsEnabled(),"older single-character match missing from picker")
f.character:SetText("Second Character");f.match:GetScript("OnClick")()
f.character:SetText("Third Character");f.match:GetScript("OnClick")()
f.saved:GetScript("OnClick")()
local menu=a.ui.settingsDropdown
check(menu and #menu.choices==3,"picker did not list all assigned characters")
check(menu.choices[3][2]=="Healer-Moon","older character was dropped when adding another")
menu.rows[3]:GetScript("OnClick")()
f.apply:GetScript("OnClick")()
local remembered=a:PreviewRaidHelper(signupJSON).rows[1]
check(remembered.character=="Healer-Moon" and #remembered.savedCharacters==3,"selected character was not remembered or other choices disappeared")
local changed=assert(a:PreviewRaidHelper(signupJSON))
check(a:MatchRaidHelperSignup(changed,1,"Second Character") and a:ApplyRaidHelperRoster(changed),"could not select a different saved character")
check(a.raidHelperRoster.members["second-character"].class==nil and not a.raidHelperRoster.members["healer-moon"],"switching character reused class info or added multiple players")
local suggested=a:PreviewRaidHelper(renamedJSON).rows[1]
check(suggested.character=="Second-Character" and #suggested.savedCharacters==3,"last-used character or deduplication failed")
local duplicate=assert(a:PreviewRaidHelper('{"signups":[{"name":"Twin"},{"name":"Twin"}]}'))
check(not duplicate.rows[1].key,"duplicate nickname acquired a persistent key")
check(a:MatchRaidHelperSignup(duplicate,1,"One Twin") and a:MatchRaidHelperSignup(duplicate,2,"One Twin"),"temporary matching failed")
local applied=a.raidHelperRoster
check(not a:ApplyRaidHelperRoster(duplicate) and a.raidHelperRoster==applied,"a duplicate character partially replaced the roster")
local namesOnly=assert(a:PreviewRaidHelper('{"signUps":[{"name":"Nickname","className":"Druid"}]}'))
check(a:MatchRaidHelperSignup(namesOnly,1,"Druid Name") and a:ApplyRaidHelperRoster(namesOnly),"one-raid match without Discord ID failed")
check(a:PreviewRaidHelper('{"signUps":[{"name":"Nickname"}]}').rows[1].character==nil,"a nickname-only match was persisted")
local comp=assert(a:PreviewRaidHelper('{"slots":[{}, {"name":"Healer Moon","groupNumber":3}, {"name":"Bench"}]}'))
check(#comp.rows==2 and comp.rows[1].group==3 and comp.rows[2].status=="Bench","composition groups or empty slots parsed incorrectly")
check(not a:PreviewRaidHelper('{"signUps":{"not":"an array"}}') and not a:PreviewRaidHelper(('['):rep(20)),"malformed or deeply nested export accepted")
local many={}
for i=1,30 do many[i]={name="Signup "..i,className="Mage"} end
f.input:SetText(a.SoftRes.JSON.encode({signUps=many}));f.previewButton:GetScript("OnClick")()
check(#f.rows==10 and #f.preview.rows==30,"large roster created unnecessary preview controls")
f.scroll:SetVerticalScroll(270);f.renderRows()
f.rows[1]:GetScript("OnClick")(f.rows[1])
check(f.selected==11,"scrolled preview matched the wrong Discord row")
f.input:SetText(signupJSON);f.previewButton:GetScript("OnClick")();f.apply:GetScript("OnClick")()
check(not a:CompareRaidHelperRoster(),"solo player was treated as a live group")
local party={party1={"Healer","Moon"},party2={"Extra","Player"}}
local function updateGroup() rawget(a.events,"_scripts").OnEvent(a.events,"GROUP_ROSTER_UPDATE") end
e.UnitFullName=function(unit)
 if unit=="player" then return "Raid","Lead" end
 local name=party[unit];if name then return name[1],name[2] end
end
e.UnitIsGroupLeader=function(unit) return unit=="player" end
grouped=true;updateGroup();f.compare:GetScript("OnClick")()
local comparison=f.comparison
check(comparison.present==1 and comparison.missing==1 and comparison.otherCharacter==1 and comparison.extra==1 and comparison.unmatched==1,"live comparison counts were incorrect")
check(comparison.rows[1].suggested=="Healer-Moon" and comparison.rows[6].character=="Extra-Player","saved-character suggestion or extra raider missing")
check(f.rows[1]:GetText():find("Joined as Healer Moon",1,true),"suggested switch missing from preview")
party.party3={"Third","Character"};updateGroup()
check(not f.comparison.rows[1].suggested and #f.comparison.rows[1].candidates==2,"ambiguous switch was suggested automatically")
party.party3={"Second","Character"};updateGroup()
check(f.comparison.rows[1].state=="Present" and f.comparison.extra==2,"selected character did not take priority over an alternate")
party.party3=nil;updateGroup()
local mageKey="id:882548417914035202";local savedMage=e.NauseRaidToolsDB.raidHelperMatches[mageKey]
e.NauseRaidToolsDB.raidHelperMatches[mageKey]={"Mage-Moon","Healer-Moon"};updateGroup()
check(not f.comparison.rows[1].suggested and not f.comparison.rows[2].suggested,"same alternate suggested for two Discord sign-ups")
e.NauseRaidToolsDB.raidHelperMatches[mageKey]=savedMage;updateGroup()
local member=f.comparison.rows[1].member
party.party1=nil;updateGroup()
check(not a:UseRaidHelperLiveCharacter(member,"Healer-Moon"),"switch accepted after the alternate left")
party.party1={"Healer","Moon"};updateGroup()
f.rows[1]:GetScript("OnClick")(f.rows[1]);check(f.useLive:IsEnabled(),"live suggestion could not be selected")
f.useLive:GetScript("OnClick")()
check(f.comparison.rows[1].state=="Present" and not a.raidHelperRoster.members["second-character"],"confirmed switch did not update the roster")
check(a.raidHelperRoster.members["healer-moon"]==member and #a:PreviewRaidHelper(signupJSON).rows[1].savedCharacters==3,"switch lost saved characters")
check(a:PreviewRaidHelper(signupJSON).rows[1].character=="Healer-Moon","confirmed switch was not remembered")
local classes={player="WARRIOR",party1="PRIEST",party2="SHAMAN",party3="MAGE",party4="DRUID"}
e.UnitClass=function(unit) return classes[unit],classes[unit] end
e.UnitIsConnected=function() return true end
party.party3={"Mage","Moon"};party.party4={"Druid","Fill"};updateGroup()
local board=a:AssignmentBoard()
local plan={schema=2,raidName="Nause Test",activeEncounter="raid",encounters={{id="e1",name="Test Boss"}},rows={
 {id=1,kind="buff",role="buff",buff="fortitude",target="raid",job="Fortitude",player="Second-Character"},
 {id=2,kind="decurse",role="decurse",target="1-2",job="Decurse",player="Second-Character"},
 {id=3,kind="interrupt",role="interrupt",marker=8,slot=8,job="Skull",target="Skull",encounter="e1",player="Extra-Player",backup="Second-Character"},
 {id=4,kind="custom",role="custom",job="Other job",player="Extra-Player"},
}}
check(a:CommitAssignmentPlan(plan),"could not seed job reassignment fixture")
f.reassign:GetScript("OnClick")()
local swaps=a.ui.raidJobReassignments
check(swaps:IsShown() and swaps.draft.outgoing=="Second-Character","character switch forgot whose jobs to review")
check(#swaps.draft.jobs==3 and swaps.draft.jobs[1].pick=="Healer-Moon","job preview omitted an assignment or did not suggest the new character")
check(swaps.draft.jobs[2].pick==nil and not swaps.apply:IsEnabled(),"multiple eligible decursers did not require review")
check(swaps.draft.jobs[3].scope=="Test Boss" and swaps.draft.jobs[3].field=="backup","boss backup scope not visible in review")
local before=board.revision
check(not a:ApplyRaidJobReassignments(swaps.draft) and board.revision==before,"incomplete review partially committed jobs")
local decurse=swaps.rows[2].replacement
decurse:GetScript("OnClick")()
local menu=a.ui.settingsDropdown
local druidChoice
for i,choice in ipairs(menu.choices) do if choice[2]=="Druid-Fill" then druidChoice=i end end
check(druidChoice~=nil,"eligible replacement missing from picker")
menu.rows[druidChoice]:GetScript("OnClick")()
swaps.rows[3].replacement:GetScript("OnClick")();a.ui.settingsDropdown.rows[1]:GetScript("OnClick")()
check(swaps.status:GetText():find("1 left open",1,true) and swaps.apply:IsEnabled(),"unfilled backup not visible before applying")
party.party4=nil;updateGroup()
check(not a:ApplyRaidJobReassignments(swaps.draft) and board.revision==before,"departed replacement committed a partial batch")
party.party4={"Druid","Fill"};updateGroup()
swaps.apply:GetScript("OnClick")()
check(board.revision==before+1 and board.rows[1].player=="Healer-Moon" and board.rows[2].player=="Druid-Fill","replacement batch did not update both jobs in one revision")
check(board.rows[3].backup=="" and board.rows[3].player=="Extra-Player" and board.rows[4].player=="Extra-Player","changes clobbered an unrelated player or role")
local stale=a:PreviewRaidJobReassignments("Healer-Moon")
check(a:CommitAssignmentPlan(a:AssignmentPlan(board)),"could not advance board revision for stale draft test")
check(not a:ApplyRaidJobReassignments(stale),"stale reassignment could overwrite a newer change")
f.compare:GetScript("OnClick")()
check(not f.comparing and f.inputScroll:IsShown(),"could not return to import from live comparison")
e.UnitIsGroupLeader=function() return false end
combat=true;check(not a:ApplyRaidHelperRoster(comp),"import applied in combat");combat=false
grouped=true;check(not a:ApplyRaidHelperRoster(comp),"raid member was allowed to import")
print("Raid-Helper import: "..checks.." checks passed")
