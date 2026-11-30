local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm")
local checks=0;local function check(v,m) checks=checks+1;assert(v,m) end
local grouped=true;local raid=true
local sent,localLines={},{}
e.IsInGroup=function() return grouped end;e.IsInRaid=function() return raid end
e.SendChatMessage=function(message,channel) sent[#sent+1]={message,channel} end
function s:Print(line) localLines[#localLines+1]=line end
s:Announce("Roll instructions")
check(#sent==1 and sent[1][1]=="[Nause SR] Roll instructions" and #localLines==0,"live broadcast printed a duplicate local copy")
raid=false;s:Announce("Party instruction","PARTY")
check(#sent==2 and sent[2][2]=="PARTY" and #localLines==0,"party routing duplicated or dropped output")
grouped=false;s:Announce("Local instruction")
check(#sent==2 and localLines[1]=="Local instruction","solo announcement fallback missing")
grouped=true;raid=true;e.SendChatMessage=function() error("send unavailable") end
s:Announce("Fallback instruction")
check(#localLines==2 and localLines[2]=="Fallback instruction","failed send lost local information")
s.test=true;s.testGroup=false
s:Announce("Practice instruction")
check(localLines[3]:find("SOLO TEST:",1,true) and #sent==2,"test mode broadcast a real announcement")
s.test=false;s.testGroup=nil
e.SendChatMessage=function(message,channel)
    check(not message:find("|",1,true),"chat received hyperlink or colour escape codes")
    check(#message<=255 and utf8.len(message)~=nil,"oversized or broken UTF-8 announcement")
    sent[#sent+1]={message,channel}
end
local item="|cnIQ4:|Hitem:123::::::::|h[Named Blade]|h|r"
local before=#sent
s:Announce(item.." awarded to Leader Realm (SR, 99). Delivery pending.")
check(#sent==before+1 and sent[#sent][1]:find("[Named Blade] awarded to Leader Realm",1,true),"SR award lost its item name or winner")
s:Announce("Roll "..item..": MS /roll 100; OS /roll 99.")
check(sent[#sent][1]:find("MS /roll 100; OS /roll 99",1,true),"plain announcement lost roll instructions")
s:Announce(string.rep("é",300).." [Named Blade]")
local rebuilt={};for i=#sent-2,#sent do rebuilt[#rebuilt+1]=sent[i][1]:sub(12) end
check(table.concat(rebuilt)==string.rep("é",300).." [Named Blade]","packet splitting lost message content")
s.test=true;s:Announce(item)
check(localLines[#localLines]:find("[Named Blade]",1,true) and not localLines[#localLines]:find("|",1,true),"local test retained clickable links")
print("SoftRes announcements: "..checks.." checks passed")
