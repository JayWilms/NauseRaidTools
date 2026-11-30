local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Leader-Realm")
local checks=0;local function check(value,message) checks=checks+1;assert(value,message) end
function a:Name(unit) if unit=="player" then return "Leader-Realm" end end
local history={}
for i=1,1000 do history[i]={key="record:"..i,quality=4,item="|Hitem:123:0|h[Item]|h",winner="Other-Realm"} end
history[1001]={quality=2,item="|Hitem:124:0|h[Green]|h"}
local profiles={Saved={name="Keep me"}};local checkpoints={saved={id="checkpoint"}}
e.NauseRaidToolsDB={history=history,profiles=profiles,checkpoints=checkpoints}
local prunes,visits=0,0
local prune=a.PruneGreenHistory;function a:PruneGreenHistory(...) prunes=prunes+1;return prune(self,...) end
local quality=a.HistoryItemQuality;function a:HistoryItemQuality(...) visits=visits+1;return quality(self,...) end
a:InitStorage()
check(prunes==1 and visits==1001 and #history==1000,"first-load history maintenance missing")
local db=e.NauseRaidToolsDB;local responses=db.responseOptions;local setup=db.raidSetup
check(type(responses)=="table" and type(db.lootConfiguration)=="table" and type(setup)=="table","first-load defaults missing")
check(db.profiles==profiles and db.checkpoints==checkpoints and history[1].key=="record:1","saved records were replaced")
prunes,visits=0,0
for i=1,120 do
 a:InitStorage();a:AutoInviteSettings();a:BuffReminderSettings();a:RaidCheckSettings();a:RaidSettings()
end
check(prunes==0 and visits==0,"settings readers still scan loot history")
check(db.responseOptions==responses and db.raidSetup==setup,"settings readers still rebuild stored configuration")
a:SetAutoInviteSetting("keyword","join")
a:SetAutoInviteSetting("enabled",true)
check(a:AutoInviteSettings().keyword=="join" and a:AutoInviteSettings().enabled,"cached initialization lost settings changes")
check(prunes==0 and visits==0,"settings write performed unrelated history maintenance")
-- A newly loaded/replaced database must still receive its own migration.
e.NauseRaidToolsDB={history={{quality=2,item="green"},{quality=4,item="epic"}}}
a:InitStorage()
check(prunes==1 and visits==2 and #e.NauseRaidToolsDB.history==1,"new database skipped validation")
check(type(e.NauseRaidToolsDB.responseOptions)=="table" and e.NauseRaidToolsDB.schemaVersion==2,"new database missed defaults/schema")
print("Storage idle: "..checks.." checks passed; first-load migration, retained profiles/history/checkpoints, constant-time settings reads, setting writes and replacement database validation")
