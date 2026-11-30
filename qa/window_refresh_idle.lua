local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Leader-Realm")
local checks=0;local function check(value,message) checks=checks+1;assert(value,message) end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
a:ShowSettings();a:SelectSettingsPage("Raid Tools")
local u=a.ui
u.autoInviteKeyword.HasFocus=function() return false end
a:RenderSettings();local original=u.autoInviteKeyword:GetText()
u.settingsHub:Hide()
a:SetAutoInviteSetting("keyword","updated")
a:SetBuffReminderSetting("enabled",false)
check(u.autoInviteKeyword:GetText()==original,"closed Settings rewrote keyword controls")
local reads,paints,masterWrites=0,0,0
local pending=a.PendingSettingsChanges
function a:PendingSettingsChanges(...) reads=reads+1;return pending(self,...) end
local presentation=a.RenderSettingsPresentation
function a:RenderSettingsPresentation(...) paints=paints+1;return presentation(self,...) end
local masterText=u.masterStatus.SetText
u.masterStatus.SetText=function(control,...) masterWrites=masterWrites+1;return masterText(control,...) end
for i=1,120 do a:RenderSettings();a:RenderMasterSettings() end
for i=1,20 do a:Render() end
check(reads==0 and paints==0 and masterWrites==0,"background refresh still rebuilt closed Settings")
a:ShowSettings()
check(reads>0 and paints>0 and masterWrites>0,"opening Settings did not refresh its controls")
check(u.autoInviteKeyword:GetText()=="updated" and not u.buffReminderToggles.enabled.toggleOn,"opening Settings displayed stale saved settings")
-- A hidden-window refresh must not discard an unfinished Save/Apply field.
u.autoInviteKeyword:SetText("draft")
u.autoInviteKeyword:GetScript("OnTextChanged")(u.autoInviteKeyword,true)
u.autoInviteKeyword:ClearFocus();u.settingsHub:Hide()
for i=1,20 do a:Render() end
a:ShowSettings()
check(u.autoInviteKeyword:GetText()=="draft" and a:AutoInviteSettings().keyword=="updated","reopening discarded or silently saved a draft")
-- Separate History and Loot windows retain their own controls with Settings closed.
u.settingsHub:Hide();a:ShowHistory()
check(u.history:IsShown() and not u.archiveCompleted:IsShown(),"History archive control did not refresh independently")
print("Window refresh idle: "..checks.." checks passed; hidden Settings/master status sleep, open-time current data, preserved drafts and independent History controls")
