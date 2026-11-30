local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Zergul-Exe")
local checks=0;local function check(v,m) checks=checks+1;assert(v,m) end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
e.UnitClass=function(unit) if unit=="party1" then return "Paladin","PALADIN" end;return "Warrior","WARRIOR" end
e.RAID_CLASS_COLORS={WARRIOR={r=.78,g=.61,b=.43},PALADIN={r=.96,g=.55,b=.73}}
a.me="Zergul-Exe";a.roster={[a.me]="player",["Saint-Arabella"]="party1"}
local full=a:PlayerLabel(a.me)
check(full:find("Zergul Exe|r",1,true),"fixture lacks full class coloured name")
local plain="[Nause SR] Whisper Zergul Exe: !sr item name/link"
check(a:ColourAnnouncementNames(plain)=="[Nause SR] Whisper "..full..": !sr item name/link","full name not enclosed in one colour span")
local partial="[Nause SR] Whisper |cffc79c6eZergul|r Exe: !mysr"
check(a:ColourAnnouncementNames(partial)=="[Nause SR] Whisper "..full..": !mysr","partial first-name colouring not repaired")
local item="|cffa335ee|Hitem:1::::::::|h[Zergul Exe's Blade]|h|r"
local line="[Nause] "..item.." awarded to Zergul Exe."
check(a:ColourAnnouncementNames(line)=="[Nause] "..item.." awarded to "..full..".","item link/colour was changed")
local unrelated="Whisper Zergul Exe about something else"
check(a:ColourAnnouncementNames(unrelated)==unrelated,"unrelated chat was reformatted")
check(a:ColourAnnouncementNames("[Nause] Zergul Exemplar") == "[Nause] Zergul Exemplar","partial player name matched")
check(a:ColourAnnouncementNames("[Nause] Saint Arabella"):find(a:PlayerLabel("Saint-Arabella"),1,true),"other member's class colour missing")
local filters={}
e.ChatFrame_AddMessageEventFilter=function(event,callback) filters[event]=callback end
a.announcementChatColoursRegistered=nil;a:RegisterAnnouncementChatColours()
check(filters.CHAT_MSG_RAID and filters.CHAT_MSG_PARTY_LEADER,"chat colour filters not registered")
local suppress,coloured,sender,language=filters.CHAT_MSG_RAID(nil,"CHAT_MSG_RAID",plain,"Zergul-Exe","Common")
check(suppress==false and coloured:find(full,1,true) and sender=="Zergul-Exe" and language=="Common","filter changed sender/language or swallowed the message")
print("Announcement colours: "..checks.." checks passed")
