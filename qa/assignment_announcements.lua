local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm");local count=0
local function check(v,m) count=count+1;assert(v,m) end
local grouped=true;local leader=true;local inRaid=false
local names={"Lead-Realm","Mage-Realm","Healer-Realm","Rogue-Realm"}
e.IsInGroup=function() return grouped end;e.IsInRaid=function() return inRaid end
e.GetNumGroupMembers=function() return #names end
e.UnitFullName=function(unit) local n=unit=="player" and names[1] or names[tonumber((unit or ""):match("party(%d+)")) and tonumber(unit:match("party(%d+)"))+1];if n then return n:match("^([^-]+)%-(.+)$") end end
e.UnitIsGroupLeader=function(unit) return unit=="player" and leader end
e.UnitIsGroupAssistant=function() return false end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
local chats,printed={},{}
e.C_ChatInfo.SendChatMessage=function(line,channel) chats[#chats+1]={line,channel} end
function a:Print(line) printed[#printed+1]=line end
a:RefreshRoster();a:BuildUI()
local b=a:AssignmentBoard();b.rows={};b.encounters={{id="boss",name="Lucifron"}};b.activeEncounter="raid"
local function add(value)
 value.id=#b.rows+1;value.player=value.player or "Lead-Realm"
 local row=a:NormaliseAssignmentRow(value);b.rows[#b.rows+1]=row;return row
end
local tank=add({kind="tank",role="main",job="Main tank",marker=8,slot=8})
add({kind="healer",role="tank",job="Tank healer",marker=8,slot=15,link=tank.id,player="Healer-Realm"})
add({kind="interrupt",role="interrupt",job="Interrupt",marker=7,slot=7,rotation=1})
add({kind="interrupt",role="interrupt",job="Interrupt",marker=7,slot=7,rotation=2,player="Rogue-Realm"})
add({kind="interrupt",role="interrupt",job="Interrupt",marker=8,slot=8,rotation=1,player=""})
add({kind="buff",role="buff",job="Arcane Intellect",buff="intellect",target="raid",player="Mage-Realm"})
add({kind="buff",role="buff",job="Prayer of Spirit",buff="spirit",target="raid",player="Healer-Realm"})
add({kind="tank",role="main",job="Main tank",marker=8,slot=8,encounter="boss",player="Rogue-Realm"})
local kicks=a:AssignmentAnnouncementLines(b,"raid","kicks","section")
check(#kicks==1 and kicks[1]:find("1st Lead Realm -> 2nd Rogue Realm",1,true),"kick rotation not grouped/ordered")
check(not kicks[1]:find("UNFILLED",1,true) and not kicks[1]:find("Mage",1,true),"unfilled/other section leaked")
local tanks=a:AssignmentAnnouncementLines(b,"raid","tanks","section")
check(#tanks==1 and tanks[1]:find("Tank: Lead Realm",1,true) and tanks[1]:find("Healer: Healer Realm",1,true),"tank and linked healers not combined")
local buffs=a:AssignmentAnnouncementLines(b,"raid","buffs","section")
check(#buffs==1 and table.concat(buffs,"|"):find("Arcane Intellect",1,true) and table.concat(buffs,"|"):find("Spirit",1,true),"buff coverage lost")
check(#a:AssignmentAnnouncementLines(b,"boss","buffs","section")==0,"boss received raid buff duties")
local changes=a:AssignmentAnnouncementLines(b,"boss","kicks","changes")
check(#changes==1 and changes[1]:find("Tank: Rogue Realm",1,true) and changes[1]:find("Healer: Healer Realm",1,true),"boss changes omitted override/linked healer")
check(not changes[1]:find("Cross",1,true),"boss changes repeated unchanged kicks")
check(#a:AssignmentAnnouncementLines(b,"raid","all","changes")==0,"raid mode invented boss changes")
local reminder=a:AssignmentAnnouncementLines(b,"raid","all","reminder")
check(#reminder==1 and reminder[1]:find("/nrt",1,true),"reminder is not one actionable message")
local blessings=a.Copy(b);blessings.rows={}
for index,entry in ipairs({{"kings","class:WARRIOR"},{"kings","class:DRUID"},{"wisdom","class:PALADIN"}}) do
    blessings.rows[index]=a:NormaliseAssignmentRow({id=index,kind="buff",buff=entry[1],target=entry[2],player="Saint-Arabella"})
end
local compact=a:AssignmentAnnouncementLines(blessings,"raid","buffs","section")
check(#compact==1 and compact[1]:find("[Nause] Buffs | Saint Arabella:",1,true),"blessings still repeat player or raid headings")
check(compact[1]:find("Kings (Warrior, Druid); Wisdom (Paladin)",1,true),"combined blessings lost classes")
local _,headings=compact[1]:gsub("%[Nause%]","")
check(headings==1,"packet repeated addon prefix")
local f=a.ui.assignments;f.practice=false;f.panel="kicks";f.viewEncounter="raid"
check(a:AnnounceSimpleAssignments() and #chats==0,"opening preview sent chat")
local d=a.ui.assignmentAnnouncement
check(d.mode=="section" and #d.lines==1 and d.summary:GetText():find("1 chat message",1,true),"default preview/count incorrect")
check(a:PostAssignmentAnnouncement() and #chats==1 and chats[1][1]==kicks[1] and chats[1][2]=="PARTY","posted text differs from preview")
check(not a:PostAssignmentAnnouncement() and #chats==1,"closed preview posted twice")
a:AnnounceSimpleAssignments();d:Hide();check(#chats==1,"cancel posted messages")
a:AnnounceSimpleAssignments();b.revision=b.revision+1
check(not a:PostAssignmentAnnouncement() and #chats==1 and not d.post:IsEnabled(),"stale preview posted")
a:AnnounceSimpleAssignments();leader=false
check(not a:PostAssignmentAnnouncement() and #chats==1,"lost leader authority still posted")
leader=true;a.assignmentOwner=a.me;a.assignmentBoard=b;inRaid=true;a:AnnounceSimpleAssignments();check(a:PostAssignmentAnnouncement() and chats[2][2]=="RAID","raid routing failed")
b.test=true;a:AnnounceSimpleAssignments();local before=#chats
check(d.post:GetText()=="Preview Locally" and a:PostAssignmentAnnouncement() and #chats==before and #printed==1,"shared test leaked real chat")
check(not printed[1]:find("[Nause]",1,true),"local preview printed a duplicate addon prefix")
b.test=false;grouped=false;a:OpenSimpleAssignmentsBoard(true);a.ui.assignments.panel="kicks"
check(a:AnnounceSimpleAssignments() and a:PostAssignmentAnnouncement() and #chats==before,"solo practice failed/local chat leaked")
-- Long UTF-8 notes split without cutting characters; count matches packets.
local long=a.Copy(b);long.rows={a.Copy(b.rows[1])};long.rows[1].note=string.rep("é",200)
local packets=a:AssignmentAnnouncementLines(long,"raid","tanks","section")
check(#packets>1,"long text did not split")
for _,line in ipairs(packets) do check(#line<=240 and utf8.len(line)~=nil,"invalid/oversized UTF-8 packet") end
print("Assignment announcements: "..count.." checks passed; selected sections, grouping, changes, preview/count, stale permissions, routing and local test isolation")
