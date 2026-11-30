local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm")
local checks=0
local function check(v,m) checks=checks+1;assert(v,m) end
local now=100;local grouped=false
e.GetTime=function() return now end
e.IsInGroup=function() return grouped end;e.IsInRaid=function() return false end
e.UnitFullName=function(unit) if unit=="player" then return "Lead","Realm" end end
e.UnitIsGroupLeader=function(unit) return unit=="player" end
a:RefreshRoster();a:BuildUI();a:OpenSimpleAssignmentsBoard(true)
local renders=0;local original=a.RenderAssignments
function a:RenderAssignments(...) renders=renders+1;return original(self,...) end
local frame=a.assignmentEvents
local scripts=rawget(frame,"_scripts")
local update=scripts.OnUpdate;local event=scripts.OnEvent
local function tick() now=now+1;update(frame,1) end
for i=1,20 do tick() end
check(renders==0,"idle assignment window still redraws every second")
event(frame,"UNIT_FLAGS","target");tick()
check(renders==0,"unrelated target flags refreshed assignments")
for _,kind in ipairs({"UNIT_CONNECTION","UNIT_FLAGS","UNIT_NAME_UPDATE","PLAYER_ROLES_ASSIGNED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED"}) do
    event(frame,kind,"party1");event(frame,kind,"party1")
    local before=renders;tick();check(renders==before+1,"real change missing or repeated redraw: "..kind)
    tick();check(renders==before+1,"change caused perpetual redraw: "..kind)
end
-- Membership and authority changes still request sync once per burst.
local forces={};local refresh=a.RefreshAssignments
function a:RefreshAssignments(force) forces[#forces+1]=force;return refresh(self,force) end
for _,kind in ipairs({"GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED","PLAYER_ENTERING_WORLD"}) do
    event(frame,kind);event(frame,"UNIT_FLAGS","player");tick()
    check(forces[#forces]==true,"roster change lost its synchronization request")
end
event(frame,"PLAYER_REGEN_DISABLED");tick()
check(forces[#forces]==false,"combat-only refresh forced a network synchronization")
-- Sync health announcements remain independent of rendering.
local heads=0
function a:SendAssignments(op) if op=="head" then heads=heads+1 end end
grouped=true;local before=renders
for i=1,32 do tick() end
check(heads>=2 and renders==before,"sync heartbeat removed or still redraws the window")
print("Assignment refresh: "..checks.." checks passed")
