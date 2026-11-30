local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0;local function check(v,m) checks=checks+1;assert(v,m) end
e.GetBuildInfo=function() return "1.60.1","70959","",16001 end
a.me="Lead-Realm";a.leader=a.me
local messages={}
function a:SendLootAnnouncement(message) messages[#messages+1]=self:PlainAnnouncementText(message);return true end
local item={id=1,link="|cffa335ee|Hitem:123:0|h[Fixture Blade]|h|r",status="awarded",winner="Zergul-Exe",responses={["Zergul-Exe"]={choice=2,note="private response note"}},responseOptions=a:DefaultResponses()}
a.state={items={item}}
for _,pair in ipairs({{1,"BIS"},{2,"Upgrade"},{4,"Off-Spec"}}) do
 item.responses[item.winner].choice=pair[1]
 a:AnnounceLootAction({op="award",item=1},{awards=true},0,0)
 check(messages[#messages]=="[Nause] [Fixture Blade] awarded to Zergul Exe - "..pair[2]..".","award reason/name incorrect")
end
item.responseOptions[2].label="Custom Upgrade";item.responses[item.winner].choice=2
item.responses[item.winner].votes=9
item.awardNote="private award note"
a:AnnounceLootAction({op="correctAward",item=1},{awards=true},0,1)
check(messages[#messages]:find("Award corrected:",1,true) and messages[#messages]:find("Custom Upgrade",1,true),"correction lost saved response label")
check(not messages[#messages]:find("private",1,true) and not messages[#messages]:find("votes",1,true),"private notes/votes disclosed")
item.automaticAssignment=true;item.awardReason="Disenchant"
a:AnnounceLootAction({op="routeLoot"},{awards=true},0,0)
check(messages[#messages]:find(" - Disenchant.",1,true),"automatic award did not use configured reason")
local sent=#messages
a:AnnounceLootAction({op="routeLoot"},{awards=true},0,1)
check(#messages==sent,"already recorded automatic award was repeated")
a:AnnounceLootAction({op="corpseNativeReceipt"},{awards=false},0,0)
check(#messages==sent,"automatic award ignored the announcement toggle")
for _,reason in ipairs({"Guild Bank","Other"}) do
 item.awardReason=reason
 a:AnnounceLootAction({op="corpseNativeReceipt"},{awards=true},0,0)
 check(messages[#messages]:find(" - "..reason..".",1,true),"native award reason missing")
end
item.automaticAssignment=nil;item.responses={}
a:AnnounceLootAction({op="award",item=1},{awards=true},0,1)
check(not messages[#messages]:find("Unknown",1,true),"missing old response invented a reason")
print("Award announcement reasons: "..checks.." checks passed")
