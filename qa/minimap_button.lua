local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e=make("Lead-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
local name="Lead-Realm"
function a:Name(unit) if unit=="player" then return name end end
local cursorX,cursorY=0,0
local width,height,scale,centerX,centerY=160,120,1,500,300
local function map()
 local f=e.CreateFrame("Frame",nil,e.UIParent)
 f.GetWidth=function() return width end;f.GetHeight=function() return height end
 f.GetEffectiveScale=function() return scale end;f.GetCenter=function() return centerX,centerY end
 f.GetFrameLevel=function() return 7 end;return f
end
e.GetCursorPosition=function() return cursorX,cursorY end
local tooltip={lines={},shown=false}
function tooltip:SetOwner(owner) self.owner=owner;self.lines={} end
function tooltip:AddLine(line) self.lines[#self.lines+1]=line end
function tooltip:Show() self.shown=true end
function tooltip:Hide() self.shown=false end
function tooltip:IsOwned(owner) return self.owner==owner end
e.GameTooltip=tooltip
local event=a.minimapButtonEvents._scripts.OnEvent
check(a:MinimapButtonSettings().visible and a:MinimapButtonSettings().angle==225,"bad initial preferences")
e.Minimap=nil;event(nil,"ADDON_LOADED","OtherAddon");check(not a.minimapButton,"unrelated addon created icon")
event(nil,"ADDON_LOADED","NauseRaidTools");check(not a.minimapButton,"missing minimap caused early creation")
e.Minimap=map();event(nil,"PLAYER_ENTERING_WORLD")
local b=a.minimapButton
check(b and b:IsShown() and b._parent==e.Minimap,"late minimap did not create button")
check(not a.ui,"minimap startup eagerly created all windows")
check(b:GetWidth()==32 and b:GetHeight()==32,"bad button dimensions")
local function point() local _,_,_,x,y=b:GetPoint();return x,y end
local function near(x,y) return math.abs(x-y)<.000001 end
for _,value in ipairs({{0,88,0},{90,0,68},{180,-88,0},{270,0,-68}}) do
 check(a:SetMinimapButtonAngle(value[1]),"valid angle rejected")
 local x,y=point();check(near(x,value[2]) and near(y,value[3]),"button not anchored on correct minimap edge")
end
check(a:SetMinimapButtonAngle(450) and a:MinimapButtonSettings().angle==90,"angle normalization failed")
for _,value in ipairs({"bad",math.huge,-math.huge,0/0}) do check(not a:SetMinimapButtonAngle(value),"invalid angle accepted") end
check(a:MinimapButtonSettings().angle==90,"invalid angle changed saved position")
local left,right=0,0
local showSettings=a.ShowSettings
function a:ShowLauncher() left=left+1 end
function a:ShowSettings() right=right+1 end
local click=b:GetScript("OnClick");local down=b:GetScript("OnMouseDown")
down(b);click(b,"LeftButton");check(left==1 and right==0,"left-click did not use main menu")
down(b);click(b,"RightButton");check(left==1 and right==1,"right-click did not use Settings")
click(b,"MiddleButton");check(left==1 and right==1,"unsupported click acted")
b:GetScript("OnEnter")(b)
local help=table.concat(tooltip.lines,"|")
check(tooltip.shown and help:find("Left-click",1,true) and help:find("Right-click",1,true) and help:find("Drag",1,true),"tooltip lacks controls")
b:GetScript("OnLeave")(b);check(not tooltip.shown,"tooltip did not hide")
cursorX,cursorY=centerX+100,centerY
down(b);b:GetScript("OnDragStart")(b)
check(b.dragging and b:GetScript("OnUpdate") and near(a:MinimapButtonSettings().angle,0),"drag did not begin")
b:GetScript("OnEnter")(b);check(not tooltip.shown,"drag opened tooltip")
cursorX,cursorY=centerX,centerY+100;b:GetScript("OnUpdate")(b)
check(near(a:MinimapButtonSettings().angle,90),"drag did not follow cursor")
b:GetScript("OnDragStop")(b);click(b,"LeftButton")
check(not b.dragging and b:GetScript("OnUpdate")==nil and left==1,"drag release opened a window or retained ticker")
down(b);click(b,"LeftButton");check(left==2,"next deliberate click swallowed after drag")
-- Cursor coordinates are physical pixels; anchors use minimap UI units.
scale=2;cursorX,cursorY=(centerX-100)*scale,centerY*scale
a:BeginMinimapDrag();check(near(a:MinimapButtonSettings().angle,180),"scaled dragging jumped")
local saved=a:MinimapButtonSettings().angle;cursorX=0/0
check(not a:DragMinimapButton() and a:MinimapButtonSettings().angle==saved,"unreadable cursor corrupted saved position")
a:EndMinimapDrag();scale=1
-- Square maps use their edges, and resize hooks follow actual dimensions.
e.GetMinimapShape=function() return "SQUARE" end;a:SetMinimapButtonAngle(45)
local x,y=point();check(near(x,88) and near(y,68),"square minimap button floats inside corner")
width,height=200,200;e.Minimap:GetScript("OnSizeChanged")(e.Minimap)
x,y=point();check(near(x,108) and near(y,108),"minimap resize left stale position")
e.GetMinimapShape=nil;event(nil,"UI_SCALE_CHANGED");x,y=point()
check(near(x,108/math.sqrt(2)) and near(y,108/math.sqrt(2)),"scale event failed to reposition")
local originalMap=e.Minimap;e.Minimap=map();a:RefreshMinimapButton()
check(a.minimapButton==b and b._parent==e.Minimap,"minimap replacement duplicated or orphaned button")
check(a:SetMinimapButtonVisible(false) and not b:IsShown(),"hide preference failed")
check(not a:SetMinimapButtonVisible("yes"),"invalid visibility accepted")
event(nil,"PLAYER_ENTERING_WORLD");check(not b:IsShown(),"zone event ignored hidden preference")
name="Other-Realm";event(nil,"PLAYER_ENTERING_WORLD")
check(b:IsShown() and a:MinimapButtonSettings().angle==225,"preferences leaked between characters")
a:SetMinimapButtonAngle(30);name="Lead-Realm";event(nil,"PLAYER_ENTERING_WORLD")
check(not b:IsShown() and a:MinimapButtonSettings().angle==45,"original preferences not restored")
a:SetMinimapButtonVisible(true);showSettings(a);a:SelectSettingsPage("Display")
check(a.ui.minimapButtonToggle.toggleOn,"Display toggle does not reflect visible icon")
a.ui.minimapButtonToggle:GetScript("OnClick")()
check(not b:IsShown() and not a.ui.minimapButtonToggle.toggleOn,"Display toggle did not hide button")
a.ui.minimapButtonToggle:GetScript("OnClick")()
check(b:IsShown() and a.ui.minimapButtonToggle.toggleOn,"hidden button cannot be restored through Settings")
check(a.state==nil and #a.sent==0,"minimap controls changed session or sent network data")
-- A fresh login reads preferences saved before ADDON_LOADED.
local other,oe=make("Lead-Realm");oe.Minimap=e.Minimap
function other:Name(unit) if unit=="player" then return "Lead-Realm" end end
oe.NauseRaidToolsDB.minimapButtons={['Lead-Realm']={visible=false,angle=72}}
other.minimapButtonEvents._scripts.OnEvent(nil,"ADDON_LOADED","NauseRaidTools")
check(not other.minimapButton,"hidden saved setting ignored during login")
other:SetMinimapButtonVisible(true)
check(other.minimapButton and other:MinimapButtonSettings().angle==72,"fresh login lost position")
-- Native compartment callbacks work with the separate minimap icon hidden.
a:SetMinimapButtonVisible(false)
local beforeLeft,beforeRight=left,right
local entry=e.CreateFrame("Button",nil,e.UIParent)
e.NauseRaidTools_OnAddonCompartmentEnter("NauseRaidTools",entry)
local compartmentHelp=table.concat(tooltip.lines,"|")
check(tooltip.shown and tooltip.owner==entry and compartmentHelp:find("Left-click: Main Menu",1,true) and compartmentHelp:find("Right-click: Settings",1,true),"compartment tooltip lacks click instructions")
e.NauseRaidTools_OnAddonCompartmentLeave("NauseRaidTools",entry)
check(not tooltip.shown,"compartment tooltip remained open")
e.NauseRaidTools_OnAddonCompartmentClick("NauseRaidTools","LeftButton")
check(left==beforeLeft+1 and right==beforeRight and not b:IsShown(),"compartment main menu depends on minimap visibility")
e.NauseRaidTools_OnAddonCompartmentClick("NauseRaidTools","RightButton")
check(right==beforeRight+1,"compartment Settings action failed")
e.NauseRaidTools_OnAddonCompartmentClick("NauseRaidTools","MiddleButton")
check(left==beforeLeft+1 and right==beforeRight+1,"unsupported compartment click acted")
check(a.state==nil and #a.sent==0,"compartment controls changed session or sent network data")
e.GameTooltip=nil
e.NauseRaidTools_OnAddonCompartmentEnter("NauseRaidTools",entry)
e.NauseRaidTools_OnAddonCompartmentLeave("NauseRaidTools",entry)
e.NauseRaidTools_OnAddonCompartmentClick("NauseRaidTools","LeftButton")
check(left==beforeLeft+2,"compartment click required a tooltip")
print("Minimap button: "..count.." checks passed; defaults, clicks, tooltip, dragging, scales, round/square edges, visibility, character persistence and Display toggle")
