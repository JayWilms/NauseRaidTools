local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
e.IsInRaid=function() return false end;e.IsInGroup=function() return false end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
local chats=0;e.C_ChatInfo.SendChatMessage=function() chats=chats+1 end
a:BuildUI();assert(s:StartTest());assert(confirm(s));assert(s:ShowImport())
local f=s.importUI
check(f.inputPanel:GetBackdrop() and f.outputPanel:GetBackdrop(),"paste/review panels lack visible borders")
check(f.placeholder:IsShown() and not f.review:IsEnabled() and not f.apply:IsEnabled(),"empty import actions/placeholder incorrect")
check(f.pasteHeading:GetText()=="1. Paste Export" and f.reviewHeading:GetText()=="2. Review Reservations","steps not labelled")
check(f.apply:GetText()=="Import Reservations","import action is ambiguous")
check(f.testExample and f.testExample:IsShown(),"test example control missing")
local revision=s.session.revision
f.input:SetText("https://softres.it/raid/example");f.input:GetScript("OnTextChanged")(f.input)
check(not f.placeholder:IsShown() and f.review:IsEnabled() and not f.apply:IsEnabled(),"pasted text did not update state")
check(not s:PreviewImport() and f.summary:GetText():find("website link",1,true),"URL error not shown inline")
f.input:SetText("invalid export");f.input:GetScript("OnTextChanged")(f.input)
check(not s:PreviewImport() and f.summary:GetText():find("Cannot decode",1,true),"decode error not shown inline")
assert(s:LoadTestImportExample("valid"))
check(f.apply:IsEnabled() and s.session.revision==revision,"review applied before user confirmation")
check(f.summary:GetText():find("1 player",1,true) and not f.output:GetText():find("Paste the",1,true),"review summary/output missing")
local id=s.importPreview.rows[1].items[1]
check(f.output:GetText():find(s:ReservationItemText(id),1,true),"review does not show item caption")
s.session.revision=s.session.revision+1;s:RenderImport()
check(not f.apply:IsEnabled() and f.summary:GetText():find("changed",1,true),"stale preview remains importable")
assert(s:LoadTestImportExample("unknown"))
check(not f.apply:IsEnabled() and f.output:GetText():find("Cannot import:",1,true),"validation errors not visible in review")
assert(s:LoadTestImportExample("valid"));assert(s:ApplyImport())
check(f.input:GetText()=="" and f.placeholder:IsShown() and not f.apply:IsEnabled() and f.summary:GetText():find("Imported reservations",1,true),"success did not clear paste/review or confirm import")
f.input:SetText("draft");f.input:GetScript("OnTextChanged")(f.input);f.clear:GetScript("OnClick")()
check(f.input:GetText()=="" and f.placeholder:IsShown() and not f.review:IsEnabled(),"clear did not reset import UI")
f.inputScroll:SetVerticalScroll(100);f.input:GetScript("OnCursorChanged")(f.input,0,0,8,16)
check(f.inputScroll:GetVerticalScroll()==0,"cursor did not scroll back to start")
check(chats==0,"import UI sent real chat")
assert(s:StopTest())
print("SoftRes import page: "..count.." checks passed; visible paste/review, action states, inline errors, names, stale preview, explicit apply and reset")
