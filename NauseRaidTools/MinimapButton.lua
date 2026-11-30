local _,A=...
-- The client registers this entry from the TOC when its addon compartment is
-- available. Keeping registration native avoids duplicates and load-order hooks.
function NauseRaidTools_OnAddonCompartmentClick(_,mouse)
    if GameTooltip then GameTooltip:Hide() end
    if mouse=="LeftButton" then A:ShowLauncher()
    elseif mouse=="RightButton" then A:ShowSettings() end
end
function NauseRaidTools_OnAddonCompartmentEnter(_,button)
    if not GameTooltip or not button then return end
    GameTooltip:SetOwner(button,"ANCHOR_LEFT")
    GameTooltip:AddLine("Nause Raid Tools",1,.82,.3)
    GameTooltip:AddLine("Left-click: Main Menu",1,1,1)
    GameTooltip:AddLine("Right-click: Settings",1,1,1)
    GameTooltip:Show()
end
function NauseRaidTools_OnAddonCompartmentLeave()
    if GameTooltip then GameTooltip:Hide() end
end
local function finite(value) return type(value)=="number" and value==value and math.abs(value)<10000000 end
local function preferences(self)
    if type(NauseRaidToolsDB)~="table" then self:InitStorage() end
    local db=NauseRaidToolsDB
    if type(db.minimapButtons)~="table" then db.minimapButtons={} end
    local owner=self:Name("player") or self.me or "local"
    if type(db.minimapButtons[owner])~="table" then db.minimapButtons[owner]={} end
    return db.minimapButtons[owner]
end
function A:MinimapButtonSettings()
    local saved=preferences(self)
    return {visible=saved.visible~=false,angle=finite(saved.angle) and saved.angle%360 or 225}
end
function A:SetMinimapButtonVisible(visible)
    if type(visible)~="boolean" then return false end
    preferences(self).visible=visible
    self:RefreshMinimapButton()
    local control=self.ui and self.ui.minimapButtonToggle
    if control then self:SetSettingsToggle(control,visible) end
    return true
end
function A:SetMinimapButtonAngle(angle)
    if not finite(angle) then return false end
    preferences(self).angle=angle%360
    self:PositionMinimapButton();return true
end
function A:PositionMinimapButton()
    local button=self.minimapButton;local map=Minimap
    if not button or not map then return false end
    local width,height=map:GetWidth(),map:GetHeight()
    if not finite(width) or not finite(height) or width<=0 or height<=0 then return false end
    local radians=math.rad(self:MinimapButtonSettings().angle)
    local x,y=math.cos(radians),math.sin(radians)
    -- Keep the button at the edge when a minimap replacement uses a square.
    if type(GetMinimapShape)=="function" then
        local ok,shape=pcall(GetMinimapShape)
        if ok and shape=="SQUARE" then local edge=math.max(math.abs(x),math.abs(y));x,y=x/edge,y/edge end
    end
    button:ClearAllPoints();button:SetPoint("CENTER",map,"CENTER",x*(width/2+8),y*(height/2+8))
    return true
end
function A:DragMinimapButton()
    local map=Minimap
    if not map or type(GetCursorPosition)~="function" then return false end
    local centerX,centerY=map:GetCenter();local scale=map:GetEffectiveScale()
    local cursorX,cursorY=GetCursorPosition()
    if not finite(centerX) or not finite(centerY) or not finite(scale) or scale<=0 or not finite(cursorX) or not finite(cursorY) then return false end
    local x,y=cursorX/scale-centerX,cursorY/scale-centerY
    if x==0 and y==0 then return false end
    local radians
    if x==0 then radians=y>0 and math.pi/2 or -math.pi/2
    else radians=math.atan(y/x);if x<0 then radians=radians+math.pi end end
    return self:SetMinimapButtonAngle(math.deg(radians))
end
function A:BeginMinimapDrag()
    local button=self.minimapButton
    if not button or not Minimap or not self:MinimapButtonSettings().visible then return false end
    button.dragging=true;button.suppressClick=true
    if GameTooltip then GameTooltip:Hide() end
    button:SetScript("OnUpdate",function() A:DragMinimapButton() end)
    self:DragMinimapButton();return true
end
function A:EndMinimapDrag()
    local button=self.minimapButton;if not button then return end
    if button.dragging then self:DragMinimapButton() end
    button.dragging=false;button:SetScript("OnUpdate",nil)
end
function A:RefreshMinimapButton()
    local settings=self:MinimapButtonSettings();local button=self.minimapButton
    if not settings.visible then
        if button then self:EndMinimapDrag();button:Hide() end
        return
    end
    local map=Minimap;if not map then return end
    if not button then
        button=CreateFrame("Button","NauseRaidToolsMinimapButton",map);self.minimapButton=button
        button:SetSize(32,32);button:SetFrameStrata("MEDIUM")
        local level=map:GetFrameLevel();button:SetFrameLevel(type(level)=="number" and level+8 or 8)
        button:EnableMouse(true);button:RegisterForClicks("LeftButtonUp","RightButtonUp");button:RegisterForDrag("LeftButton")
        button:SetHighlightTexture("Interface/Minimap/UI-Minimap-ZoomButton-Highlight")
        local background=button:CreateTexture(nil,"BACKGROUND");background:SetSize(24,24);background:SetPoint("CENTER")
        background:SetTexture("Interface/Minimap/UI-Minimap-Background")
        local icon=button:CreateTexture(nil,"ARTWORK");icon:SetSize(24,24);icon:SetPoint("CENTER")
        icon:SetTexture("Interface/AddOns/NauseRaidTools/Assets/NRTMonogram.tga");button.icon=icon
        local border=button:CreateTexture(nil,"OVERLAY");border:SetSize(54,54);border:SetPoint("TOPLEFT")
        border:SetTexture("Interface/Minimap/MiniMap-TrackingBorder")
        button:SetScript("OnEnter",function(b)
            if b.dragging or not GameTooltip then return end
            GameTooltip:SetOwner(b,"ANCHOR_LEFT");GameTooltip:AddLine("Nause Raid Tools",1,.82,.3)
            GameTooltip:AddLine("Left-click: Main Menu",1,1,1)
            GameTooltip:AddLine("Right-click: Settings",1,1,1)
            GameTooltip:AddLine("Drag to move around the minimap.",.8,.8,.8)
            GameTooltip:AddLine("Show or hide in Settings > Display.",.8,.8,.8);GameTooltip:Show()
        end)
        button:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        -- A drag may generate a release click. A new mouse-down starts a real click.
        button:SetScript("OnMouseDown",function(b) if not b.dragging then b.suppressClick=false end end)
        button:SetScript("OnClick",function(b,mouse)
            if b.dragging or b.suppressClick then return end
            if GameTooltip then GameTooltip:Hide() end
            if mouse=="LeftButton" then A:ShowLauncher()
            elseif mouse=="RightButton" then A:ShowSettings() end
        end)
        button:SetScript("OnDragStart",function() A:BeginMinimapDrag() end)
        button:SetScript("OnDragStop",function() A:EndMinimapDrag() end)
        button:SetScript("OnHide",function(b)
            b.dragging=false;b.suppressClick=false;b:SetScript("OnUpdate",nil)
            if GameTooltip and GameTooltip:IsOwned(b) then GameTooltip:Hide() end
        end)
    elseif button:GetParent()~=map then button:SetParent(map) end
    self.minimapHookedMaps=self.minimapHookedMaps or {}
    if not self.minimapHookedMaps[map] then
        self.minimapHookedMaps[map]=true
        map:HookScript("OnSizeChanged",function() A:PositionMinimapButton() end)
        map:HookScript("OnShow",function() A:PositionMinimapButton() end)
    end
    self:PositionMinimapButton();button:Show()
end
local events=CreateFrame("Frame");A.minimapButtonEvents=events
for _,event in ipairs({"ADDON_LOADED","PLAYER_LOGIN","PLAYER_ENTERING_WORLD","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do pcall(events.RegisterEvent,events,event) end
local ready=false
events:SetScript("OnEvent",function(_,event,name)
    if event=="ADDON_LOADED" then if name~="NauseRaidTools" then return end;ready=true end
    if ready then A:RefreshMinimapButton() end
end)
