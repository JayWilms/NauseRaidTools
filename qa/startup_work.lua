local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
e.IsInRaid=function() return false end;e.IsInGroup=function() return false end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
check(not a.ui,"fixture created UI before startup")
local initial=#(a.allWindowFrames or {})
local event=a.events._scripts.OnEvent
event(a.events,"ADDON_LOADED","NauseRaidTools")
event(a.events,"PLAYER_ENTERING_WORLD")
for i=1,20 do a:RefreshRoster();a:Render() end
check(not a.ui and #(a.allWindowFrames or {})==initial,"login/background refresh built hidden windows")
check(type(e.NauseRaidToolsDB)=="table" and a.me=="Leader-Realm","deferred UI broke storage/identity startup")
e.NauseRaidToolsDB.displayPreferences={[a.me]={textSize="Large"}}
a:ShowLauncher()
check(a.ui and a.ui.launcher:IsShown() and a:UITextSize()=="Large","first-open menu failed/saved text size lost")
check(not a.nrtBuildingUI and not a.nrtApplyingTextSize,"build suppression leaked")
local windows=#a.allWindowFrames;local ui=a.ui
a:ShowSettings();check(a.ui==ui and #a.allWindowFrames==windows and a.ui.settingsHub:IsShown(),"deferred Settings missing or duplicated UI")
a:ShowMyAssignments();check(a.ui.myAssignments:IsShown(),"deferred personal assignments failed")
a:ShowRaidChecks();check(a.ui.raidChecks:IsShown(),"deferred Raid Check failed")
-- An incoming/started LC session still renders response/council controls immediately.
local live,le=make("Leader-Realm");le.IsInRaid=function() return false end;le.IsInGroup=function() return false end
function live:Name(unit) if unit=="player" then return "Leader-Realm" end end
live:RefreshRoster();check(not live.ui,"fresh inactive roster built UI")
live:StartDemo();check(live.state and live.ui and live.ui.popup,"active LC state did not initialise response UI")
print("Startup work: "..count.." checks passed; reload defers hidden windows, first-open reuse, saved fonts, Settings/assignments/checks and active LC rendering")
