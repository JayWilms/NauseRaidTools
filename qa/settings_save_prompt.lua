local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
function a:Name(unit) if unit=="player" then return self.me end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
a:ShowSettings();local u=a.ui
local fields={u.autoInviteKeyword,u.responseSeconds,u.warningEarly,u.warningUrgent}
for _,row in ipairs(u.responseEditor) do fields[#fields+1]=row.label end
for _,field in ipairs(fields) do
 field.HasFocus=function(c) return c.testFocus==true end
 field.SetFocus=function(c) c.testFocus=true end
 field.ClearFocus=function(c) c.testFocus=false end
end
a:RenderSettings()
local function click(button) button:GetScript("OnClick")(button) end
local function edit(control,value)
 control:SetText(value);control:GetScript("OnTextChanged")(control,true);control:ClearFocus()
end
local function request(from,target)
 a:SelectSettingsPage(from);check(a.settingsPage==from,"could not open origin")
 check(a:SelectSettingsPage(target)==false and a.settingsPage==from and u.settingsUnsaved:IsShown(),"tab changed without a prompt")
 check(u.settingsNavigationContext.target==target,"wrong destination")
end
-- The screenshot's exact case: a new keyword is a draft, not the active word.
a:SelectSettingsPage("Raid Tools");local saved=a:AutoInviteSettings().keyword
edit(u.autoInviteKeyword,"hi");a:RenderSettings()
check(u.autoInviteKeyword:GetText()=="hi" and a:AutoInviteSettings().keyword==saved,"refresh overwrote or saved draft")
request("Raid Tools","Display")
local parent,modal=a:WindowModalOwner(u.settingsUnsaved)
check(parent==u.settingsHub and modal,"prompt not owned by Settings")
check(u.settingsUnsavedBody:GetText():find("Whisper Keyword",1,true) and u.settingsUnsavedBody:GetText():find("\n",1,true),"prompt body not clear/multiline")
a:SelectSettingsPage("Advanced");check(u.settingsNavigationContext.target=="Display","background click replaced pending destination")
click(u.settingsUnsavedKeep)
check(a.settingsPage=="Raid Tools" and not u.settingsUnsaved:IsShown() and u.autoInviteKeyword:GetText()=="hi","Keep Editing lost draft")
request("Raid Tools","Display");click(u.settingsUnsavedDiscard)
check(a.settingsPage=="Display" and a:AutoInviteSettings().keyword==saved and u.autoInviteKeyword:GetText()==saved,"Discard changed saved keyword")
a:SelectSettingsPage("Raid Tools");edit(u.autoInviteKeyword,"HI")
request("Raid Tools","Display");click(u.settingsUnsavedSave)
check(a.settingsPage=="Display" and not u.settingsUnsaved:IsShown() and a:AutoInviteSettings().keyword=="hi","Save and Continue failed")
-- Invalid input stays visible; no navigation or settings mutation.
a:SelectSettingsPage("Raid Tools");edit(u.autoInviteKeyword,"two words")
request("Raid Tools","Display");click(u.settingsUnsavedSave)
check(a.settingsPage=="Raid Tools" and u.settingsUnsaved:IsShown() and a:AutoInviteSettings().keyword=="hi","invalid keyword accepted")
check(u.settingsUnsavedError:GetText():find("one word",1,true) and u.autoInviteKeyword:GetText()=="two words","invalid draft/error lost")
click(u.settingsUnsaved.closeButton);check(not u.settingsUnsaved:IsShown(),"X did not keep editing")
edit(u.autoInviteKeyword,"bye");click(u.autoInviteSave);a:SelectSettingsPage("Display")
check(a.settingsPage=="Display" and a:AutoInviteSettings().keyword=="bye" and not u.settingsUnsaved:IsShown(),"explicit Save caused redundant prompt")
a:SelectSettingsPage("Raid Tools");edit(u.autoInviteKeyword," BYE ");a:SelectSettingsPage("Raid Profiles")
check(a.settingsPage=="Profiles" and not u.settingsUnsaved:IsShown(),"equivalent keyword triggered prompt")
-- Immediate toggles do not cause a save prompt.
a:SelectSettingsPage("Raid Tools");click(u.autoInviteToggles.enabled);a:SelectSettingsPage("Display")
check(a.settingsPage=="Display" and not u.settingsUnsaved:IsShown(),"saved toggle prompted")
-- Concurrent changes are protected, and Discard uses the latest saved value.
a:SelectSettingsPage("Raid Tools");edit(u.autoInviteKeyword,"draft")
request("Raid Tools","Display");check(a:SetAutoInviteSetting("keyword","external"),"concurrent keyword setup")
click(u.settingsUnsavedSave)
check(u.settingsUnsaved:IsShown() and a:AutoInviteSettings().keyword=="external" and u.autoInviteKeyword:GetText()=="draft","concurrent keyword overwritten")
click(u.settingsUnsavedDiscard);check(u.autoInviteKeyword:GetText()=="external","discard restored stale value")
-- Renames and the timer apply together only after all fields validate.
a:SelectSettingsPage("Responses");edit(u.responseSeconds,"120");edit(u.responseEditor[1].label,"BIS Two");edit(u.responseEditor[2].label,"Upgrade Two")
a:RenderSettings();check(u.responseEditor[1].label:GetText()=="BIS Two" and u.responseSeconds:GetText()=="120","response refresh lost blurred drafts")
request("Responses","Council");click(u.settingsUnsavedSave)
check(a.settingsPage=="Council" and a:RaidSettings().responseDuration==120 and a:ResponseOptions()[1].label=="BIS Two" and a:ResponseOptions()[2].label=="Upgrade Two","response changes not saved together")
a:SelectSettingsPage("Responses");edit(u.responseSeconds,"700");edit(u.responseEditor[1].label,"BIS Three")
request("Responses","Council");click(u.settingsUnsavedSave)
check(a.settingsPage=="Responses" and u.settingsUnsaved:IsShown() and a:ResponseOptions()[1].label=="BIS Two" and a:RaidSettings().responseDuration==120,"invalid timer partially saved response names")
click(u.settingsUnsavedDiscard);check(u.responseEditor[1].label:GetText()=="BIS Two" and u.responseSeconds:GetText()=="120","response discard failed")
a:SelectSettingsPage("Responses");edit(u.responseSeconds,"90");request("Responses","Council")
check(a:Act("responseDuration",{duration=100})~=false,"concurrent raid setting setup")
click(u.settingsUnsavedSave)
check(u.settingsUnsaved:IsShown() and a:RaidSettings().responseDuration==100 and u.settingsUnsavedError:GetText():find("changed",1,true),"stale raid settings overwritten")
click(u.settingsUnsavedDiscard)
-- Warning timing remains a validated pair.
a:SelectSettingsPage("Alerts");edit(u.warningEarly,"10");edit(u.warningUrgent,"2")
request("Alerts","Display");click(u.settingsUnsavedSave)
check(a.settingsPage=="Display" and a:WarningSettings().early==600 and a:WarningSettings().urgent==120,"warning save failed")
a:SelectSettingsPage("Alerts");edit(u.warningEarly,"2");edit(u.warningUrgent,"3")
request("Alerts","Display");click(u.settingsUnsavedSave)
check(u.settingsUnsaved:IsShown() and a:WarningSettings().early==600 and a:WarningSettings().urgent==120,"invalid warning pair saved")
click(u.settingsUnsavedDiscard)
-- Closing Settings hides its modal, preserves the draft and prompts on later navigation.
a:SelectSettingsPage("Raid Tools");edit(u.autoInviteKeyword,"preserved");request("Raid Tools","Display")
u.settingsHub:Hide();check(not u.settingsUnsaved:IsShown() and not u.settingsNavigationContext,"hidden Settings left orphan prompt")
a:ShowSettings();check(u.autoInviteKeyword:GetText()=="preserved","reopening Settings lost draft")
request("Raid Tools","Display");click(u.settingsUnsavedDiscard)
print("Settings save prompt: "..count.." checks passed; Save/Discard/Keep Editing, validation, concurrent changes, refreshes, toggles and closing/reopening")
