local _, A = ...
-- Solid textures avoid the translucent tooltip artwork multiplying panel
-- opacity differently between clients. Every addon-owned surface shares this.
local metalPath="Interface\\AddOns\\NauseRaidTools\\Assets\\"
-- Native backdrop keeps its normal colour API; its background covers only the
-- centre strip. Six tinted textures complete the rounded silhouette, and an
-- independent single outline follows the same curve. No masks, hit rect changes
-- or per-update layout work are needed. Reuse every texture on restyle.
local white="Interface/Buttons/WHITE8X8"
local function roundTexture(frame,group,file,layer,sublevel)
    local t=frame:CreateTexture(nil,layer, nil, sublevel)
    t:SetTexture(file)
    group[#group+1]=t
    frame.nrtRoundRegions[t]=true
    return t
end
-- The header shares the panel silhouette rather than covering it with an
-- inset square. Only the two top corner fills change colour.
local headerR,headerG,headerB=.10,.105,.125
local dividerR,dividerG,dividerB=.19,.20,.22
local function roundTint(style,group,r,g,b,a)
    for _,t in ipairs(group) do
        if group==style.fill and style.headerHeight and (t.corner=="TOPLEFT" or t.corner=="TOPRIGHT") then
            t:SetVertexColor(headerR,headerG,headerB,1)
        elseif group==style.border and style.joinedBottom and t.side=="BOTTOM" then
            t:SetVertexColor(dividerR,dividerG,dividerB,1)
        else
            t:SetVertexColor(r,g,b,a or 1)
        end
    end
end
local function roundVisibility(frame,shown)
    local style=frame.nrtRoundStyle
    if not style then return end
    for _,group in ipairs({style.fill,style.border}) do
        for _,t in ipairs(group) do
            local bottom=t.corner=="BOTTOMLEFT" or t.corner=="BOTTOMRIGHT"
            t:SetShown(shown and not (style.joinedBottom and bottom))
        end
    end
    for _,t in ipairs(style.header or {}) do t:SetShown(shown) end
end
local function layoutRoundedPanel(frame)
    local style=frame.nrtRoundStyle
    local radius=style.radius
    local bottomRadius=style.joinedBottom and 0 or radius
    for _,group in ipairs({style.fill,style.border}) do
        for _,t in ipairs(group) do
            t:ClearAllPoints()
            if t.corner then
                t:SetTexture(metalPath..(group==style.fill and "RoundFill" or "RoundBorder")..radius..".tga")
                t:SetSize(radius,radius);t:SetPoint(t.corner,frame,t.corner,0,0)
            elseif t.side=="LEFT" or t.side=="RIGHT" then
                t:SetPoint("TOP"..t.side,frame,"TOP"..t.side,0,-radius)
                t:SetPoint("BOTTOM"..t.side,frame,"BOTTOM"..t.side,0,bottomRadius)
                t:SetWidth(group==style.fill and radius or 1)
            else
                local inset=t.side=="BOTTOM" and style.joinedBottom and 1 or radius
                t:SetPoint(t.side.."LEFT",frame,t.side.."LEFT",inset,0)
                t:SetPoint(t.side.."RIGHT",frame,t.side.."RIGHT",-inset,0);t:SetHeight(1)
            end
        end
    end
end
local function installPanelHeader(frame,height)
    local style=frame.nrtRoundStyle
    if not style.header then
        style.header={}
        for _,part in ipairs({"CENTER","LEFT","RIGHT","DIVIDER"}) do
            local t=roundTexture(frame,style.header,white,"BACKGROUND",0)
            t.part=part
            if part=="DIVIDER" then t:SetVertexColor(dividerR,dividerG,dividerB,1)
            else t:SetVertexColor(headerR,headerG,headerB,1) end
        end
    end
    if style.headerHeight==height and style.headerRadius==style.radius then return end
    local radius=style.radius
    style.headerHeight,style.headerRadius=height,radius
    for _,t in ipairs(style.header) do
        t:ClearAllPoints()
        if t.part=="CENTER" then
            t:SetPoint("TOPLEFT",frame,"TOPLEFT",radius,0)
            t:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-radius,0)
            t:SetHeight(height)
        elseif t.part=="DIVIDER" then
            t:SetPoint("TOPLEFT",frame,"TOPLEFT",1,-height)
            t:SetPoint("TOPRIGHT",frame,"TOPRIGHT",-1,-height)
            t:SetHeight(1)
        else
            t:SetPoint("TOP"..t.part,frame,"TOP"..t.part,0,-radius)
            t:SetWidth(radius);t:SetHeight(height-radius)
        end
    end
end
local function installRoundedPanel(frame,radius)
    local style=frame.nrtRoundStyle
    if not style then
        style={fill={},border={}};frame.nrtRoundStyle=style;frame.nrtRoundRegions={}
        for _,side in ipairs({"LEFT","RIGHT"}) do
            local t=roundTexture(frame,style.fill,white,"BACKGROUND",-6)
            t.side=side
        end
        for _,side in ipairs({"TOP","BOTTOM","LEFT","RIGHT"}) do
            local t=roundTexture(frame,style.border,white,"BORDER",0)
            t.side=side
        end
        for _,corner in ipairs({
            {"TOPLEFT",0,1,0,1},{"TOPRIGHT",1,0,0,1},
            {"BOTTOMLEFT",0,1,1,0},{"BOTTOMRIGHT",1,0,1,0}
        }) do
            local fill=roundTexture(frame,style.fill,metalPath.."RoundFill"..radius..".tga","BACKGROUND",-6)
            local border=roundTexture(frame,style.border,metalPath.."RoundBorder"..radius..".tga","BORDER",0)
            for _,t in ipairs({fill,border}) do
                t.corner=corner[1];t:SetTexCoord(corner[2],corner[3],corner[4],corner[5])
            end
        end
        hooksecurefunc(frame,"SetBackdropColor",function(_,r,g,b,a) roundTint(style,style.fill,r,g,b,a) end)
        hooksecurefunc(frame,"SetBackdropBorderColor",function(_,r,g,b,a) roundTint(style,style.border,r,g,b,a) end)
        hooksecurefunc(frame,"SetBackdrop",function(_,info) roundVisibility(frame,info~=nil) end)
    end
    if style.radius~=radius then
        style.radius=radius
        layoutRoundedPanel(frame)
    end
    frame:SetBackdrop({bgFile=white,insets={left=radius,right=radius,top=0,bottom=0}})
    roundVisibility(frame,true)
end

function A:StylePanel(frame, headerHeight)
    if headerHeight then frame.nrtMetalWindow=true end
    local window=frame.nrtMetalWindow==true
    local kind=frame.GetObjectType and frame:GetObjectType()
    local isButton=kind=="Button"
    local radius=window and 5 or 3
    installRoundedPanel(frame,radius)
    if headerHeight then installPanelHeader(frame,headerHeight)
    elseif frame.nrtRoundStyle.headerHeight then installPanelHeader(frame,frame.nrtRoundStyle.headerHeight) end
    frame:SetBackdropColor(0.055,0.06,0.07,1)
    if window then frame:SetBackdropBorderColor(.35,.32,.27,1)
    elseif isButton then frame:SetBackdropBorderColor(.46,.45,.44,1)
    else frame:SetBackdropBorderColor(.26,.28,.31,1) end
end

-- A full window's interactive title bar joins the side outline of the body.
-- A collapsed title bar stands alone and restores its bottom corner rounding.
function A:SetJoinedWindowHeader(frame,joined)
    local style=frame.nrtRoundStyle
    if not style or style.joinedBottom==joined then return end
    style.joinedBottom=joined
    layoutRoundedPanel(frame)
    roundVisibility(frame,frame:GetBackdrop()~=nil)
    frame:SetBackdropBorderColor(.35,.32,.27,1)
end

-- Use the same quiet, rounded single outline as other action buttons.
function A:StyleButtonOutline(b)
    self:StylePanel(b)
    b:SetBackdropColor(.12,.13,.15,1)
    b:SetBackdropBorderColor(.26,.28,.31,1)
end

-- Shared meanings for action emphasis, selection and unavailable controls.
function A:StyleActionButton(control,kind)
    if not control or type(control.SetBackdropColor)~="function" or type(control.SetBackdropBorderColor)~="function" then return end
    local primary=kind=="primary";local danger=kind=="danger"
    control:SetBackdropColor(danger and .20 or primary and .19 or .12,danger and .055 or primary and .16 or .13,danger and .08 or primary and .09 or .15,1)
    control:SetBackdropBorderColor(danger and .50 or primary and .75 or .26,danger and .15 or primary and .57 or .28,danger and .20 or primary and .18 or .31,1)
end
function A:SetSelectedButton(control,selected)
    if not control then return end
    control.nrtSelected=selected==true
    self:StyleActionButton(control,selected and "primary" or "normal")
end
function A:SetControlReason(control,reason)
    if not control then return end
    control.nrtDisabledReason=reason
    if control.nrtReasonHook then return end
    control.nrtReasonHook=true
    control:HookScript("OnEnter",function(b)
        if b:IsEnabled()==false and b.nrtDisabledReason and GameTooltip then
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT");GameTooltip:AddLine(b.nrtDisabledReason,1,.82,.45,true);GameTooltip:Show()
        end
    end)
    control:HookScript("OnLeave",function(b) if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end)
end
function A:StyleLootCard(card, selected)
    card:SetBackdropColor(selected and .14 or .09,selected and .11 or .08,selected and .16 or .11,1)
    card:SetBackdropBorderColor(selected and .73 or .32,selected and .57 or .27,selected and .36 or .34,1)
end

function A:StyleDataRow(row,index)
    if row.SetBackdrop then row:SetBackdrop(nil) end
    row.shade=row:CreateTexture(nil,"BACKGROUND")
    row.shade:SetAllPoints();row.shade:SetColorTexture(1,1,1,index%2==0 and 0.045 or 0.015)
end

-- A shared, template-free scrollbar keeps the same dark chrome on every client.
-- The ScrollFrame owns clipping. Every scrollbar measures thumb travel from the top.
local function scrollNumber(value)
    return type(value)=="number" and value==value and value>=0 and value<10000000 and value or 0
end
function A:LayoutTopDownScrollTrack(chrome,range,offset,viewport,trackHeight)
    local track=math.max(1,trackHeight)
    local extent=range>0 and math.min(track,math.max(24,track*viewport/(viewport+range))) or track
    chrome.range=range
    chrome.travel=track-extent
    chrome.thumbTop=range>0 and chrome.travel*offset/range or 0
    chrome.thumb:SetSize(10,extent)
    chrome.thumb:ClearAllPoints()
    chrome.thumb:SetPoint("TOP",chrome.track,"TOP",0,-chrome.thumbTop)
end

function A:RefreshScrollChrome(scroll,range,offset)
    local chrome=scroll.nrtScrollChrome
    if type(chrome)~="table" or chrome.updating then return end
    range=scrollNumber(range or scroll:GetVerticalScrollRange())
    local current=scrollNumber(offset or scroll:GetVerticalScroll())
    offset=math.max(0,math.min(range,current))
    local viewport=scrollNumber(scroll:GetHeight())
    chrome.updating=true
    self:LayoutTopDownScrollTrack(chrome,range,offset,viewport,viewport-34)
    if current~=offset then scroll:SetVerticalScroll(offset) end
    chrome.up:SetEnabled(offset>0);chrome.down:SetEnabled(offset<range)
    chrome.rail:SetShown(range>0 and viewport>=40)
    chrome.updating=false
end
function A:CreateTopDownScrollTrack(parent,onScroll)
    local track=CreateFrame("Button",nil,parent,"BackdropTemplate")
    track:EnableMouse(true);track:EnableMouseWheel(true)
    track:SetBackdrop({bgFile="Interface/Buttons/WHITE8X8",edgeFile="Interface/Buttons/WHITE8X8",edgeSize=1})
    track:SetBackdropColor(.035,.04,.05,1);track:SetBackdropBorderColor(.14,.15,.18,1)
    local thumb=track:CreateTexture(nil,"OVERLAY")
    thumb:SetTexture("Interface/Buttons/WHITE8X8")
    thumb:SetSize(10,24);thumb:SetVertexColor(.29,.31,.35,1)
    track:SetScript("OnEnter",function() thumb:SetVertexColor(.42,.44,.49,1) end)
    track:SetScript("OnLeave",function() thumb:SetVertexColor(.29,.31,.35,1) end)
    local chrome={track=track,thumb=thumb,range=0,travel=0,thumbTop=0}
    local function cursorFromTop()
        local _,y=GetCursorPosition()
        local top,scale=track:GetTop(),track:GetEffectiveScale()
        if not top or not scale or scale<=0 then return end
        return top-y/scale
    end
    local function scrollTo(cursor,grab)
        local travel=chrome.travel or 0
        if travel<=0 then return end
        local fraction=math.max(0,math.min(1,(cursor-grab)/travel))
        onScroll(fraction*chrome.range)
    end
    local function stopDrag() track:SetScript("OnUpdate",nil) end
    track:SetScript("OnMouseDown",function(_,mouse)
        if mouse~="LeftButton" or not chrome.travel or chrome.travel<=0 then return end
        local cursor=cursorFromTop()
        if not cursor then return end
        local inside=cursor-chrome.thumbTop
        local height=thumb:GetHeight()
        local grab=inside>=0 and inside<=height and inside or height/2
        scrollTo(cursor,grab)
        track:SetScript("OnUpdate",function()
            if not IsMouseButtonDown("LeftButton") then stopDrag();return end
            local position=cursorFromTop()
            if position then scrollTo(position,grab) end
        end)
    end)
    track:SetScript("OnMouseUp",stopDrag)
    track:HookScript("OnHide",stopDrag)
    return chrome
end

function A:CreateScrollFrame(parent)
    local scroll=CreateFrame("ScrollFrame",nil,parent)
    local rail=CreateFrame("Frame",nil,scroll)
    rail:SetPoint("TOPLEFT",scroll,"TOPRIGHT",4,0)
    rail:SetPoint("BOTTOMLEFT",scroll,"BOTTOMRIGHT",4,0);rail:SetWidth(14)
    local chrome=self:CreateTopDownScrollTrack(rail,function(offset)
        if offset~=scroll:GetVerticalScroll() then scroll:SetVerticalScroll(offset) end
    end)
    chrome.rail=rail
    chrome.track:SetPoint("TOPLEFT",0,-17);chrome.track:SetPoint("BOTTOMRIGHT",0,17)
    scroll.nrtScrollChrome=chrome
    local function step(direction)
        local range=scrollNumber(scroll:GetVerticalScrollRange())
        local offset=scrollNumber(scroll:GetVerticalScroll())
        scroll:SetVerticalScroll(math.max(0,math.min(range,offset+direction*36)))
        A:RefreshScrollChrome(scroll)
    end
    local function arrow(point,direction)
        local b=CreateFrame("Button",nil,rail)
        b:SetSize(14,14);b:SetPoint(point,0,0)
        b:SetHighlightTexture("Interface/Buttons/WHITE8X8","ADD")
        b:GetHighlightTexture():SetVertexColor(.2,.22,.26,.45)
        A:StyleRailArrow(b,direction,10)
        b:SetScript("OnClick",function() step(direction) end)
        b:EnableMouseWheel(true);b:SetScript("OnMouseWheel",function(_,delta) step(-delta) end)
        return b
    end
    chrome.up=arrow("TOP",-1);chrome.down=arrow("BOTTOM",1)
    chrome.track:SetScript("OnMouseWheel",function(_,delta) step(-delta) end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel",function(_,delta) step(-delta) end)
    scroll:HookScript("OnScrollRangeChanged",function(_,_,range) A:RefreshScrollChrome(scroll,range) end)
    scroll:HookScript("OnVerticalScroll",function(_,offset) A:RefreshScrollChrome(scroll,nil,offset) end)
    scroll:HookScript("OnSizeChanged",function() A:RefreshScrollChrome(scroll) end)
    scroll:HookScript("OnShow",function() A:RefreshScrollChrome(scroll) end)
    rail:Hide()
    self.scrollFrames=self.scrollFrames or {};self.scrollFrames[#self.scrollFrames+1]=scroll
    return scroll
end

-- Scroll children contain the complete bounded session list, so item identity never
-- depends on a page or recycled row. Native clipping handles partial rows.
function A:SizeLootScroll(scroll,child,count,pitch,selected)
    local height=math.max(1,count*pitch)
    scroll.nrtListChild=child
    child:SetHeight(height)
    local viewport=scroll:GetHeight() or 1
    local range=math.max(0,height-viewport)
    local offset=math.max(0,math.min(range,scroll:GetVerticalScroll() or 0))
    if selected then
        local top=(selected-1)*pitch
        if top<offset then offset=top elseif top+pitch>offset+viewport then offset=top+pitch-viewport end
    end
    scroll:SetVerticalScroll(math.max(0,math.min(range,offset)))
    self:RefreshScrollChrome(scroll,range,scroll:GetVerticalScroll())
end
function A:ScrollLootList(scroll,delta)
    if not scroll then return end
    local child=scroll.nrtListChild
    local range=child and math.max(0,child:GetHeight()-scroll:GetHeight()) or scroll:GetVerticalScrollRange()
    scroll:SetVerticalScroll(math.max(0,math.min(range, (scroll:GetVerticalScroll() or 0)+delta)))
    self:RefreshScrollChrome(scroll,range,scroll:GetVerticalScroll())
    if GameTooltip then GameTooltip:Hide() end
end

-- Link insertion moved between chat namespaces across client branches.
-- Post-hooks leave Blizzard/other addons' click handling and return values intact.
function A:CaptureManualLootLink(link)
    local u=self.ui
    if not u or not u.itemTools or u.itemTools:IsShown()~=true or not self:IsMaster()
        or u.itemInput:IsEnabled()~=true then return false end
    link=self:EquipmentLink(link)
    if not link then return false end
    -- Bag clicks may clear keyboard focus before these post-hooks run.
    -- The open Add loot dialog remains the destination until it is closed.
    -- One item per manual entry: replace rather than concatenate. Multiple
    -- native callbacks for the same click therefore cannot duplicate the link.
    self.manualBagSelection=nil
    if u.itemInput:GetText()~=link then u.itemInput:SetText(link) end
    u.itemInput:SetCursorPosition(#link)
    return true
end
function A:CaptureManualBagSlot(bag,slot)
    local u=self.ui
    if not u or u.itemTools:IsShown()~=true or not self:IsMaster()
        or u.itemInput:IsEnabled()~=true then return false end
    local sample=self:ReadManualBagItem(bag,slot)
    if not sample then
        -- Never substitute a different matching copy when the clicked stack/slot is unreadable.
        self.manualBagSelection={sid=self.state and self.state.id,unavailable=true}
        return false
    end
    if not self:CaptureManualLootLink(sample.link) then return false end
    self.manualBagSelection={sid=self.state and self.state.id,guid=sample.guid,link=sample.link}
    return true
end

function A:HookManualLootBagButtons(callback)
    if not callback then return end
    self.manualLootBagButtons=self.manualLootBagButtons or setmetatable({},{__mode="k"})
    local hooked=self.manualLootBagButtons
    local function hook(control)
        if not control or hooked[control] or type(control.HookScript)~="function" then return end
        if pcall(control.HookScript,control,"OnClick",callback) then hooked[control]=true end
    end
    local function container(frame)
        if not frame then return end
        if type(frame.Items)=="table" then for _,control in ipairs(frame.Items) do hook(control) end end
        if type(frame.EnumerateValidItems)=="function" then
            pcall(function()
                local count=0
                for _,control in frame:EnumerateValidItems() do hook(control);count=count+1;if count>=500 then break end end
            end)
        end
    end
    container(ContainerFrameCombinedBags)
    for index=1,math.min(NUM_CONTAINER_FRAMES or 13,20) do
        local frame=_G["ContainerFrame"..index]
        if frame then
            container(frame)
            for slot=1,100 do hook(_G["ContainerFrame"..index.."Item"..slot]) end
        end
    end
end

function A:InstallManualLootLinkHooks()
    if type(hooksecurefunc)~="function" then return end
    local installed=self.manualLootLinkHooks or {};self.manualLootLinkHooks=installed
    local function capture(link)
        if A.SoftRes and A.SoftRes.CaptureSetupHardReserveLink and A.SoftRes:CaptureSetupHardReserveLink(link) then return true end
        if A.CaptureLootExceptionLink and A:CaptureLootExceptionLink(link) then return end
        if not A:CaptureHistoryLink(link) then A:CaptureManualLootLink(link) end
    end
    if not installed.modern and type(ChatFrameUtil)=="table" and type(ChatFrameUtil.InsertLink)=="function" then
        installed.modern=pcall(hooksecurefunc,ChatFrameUtil,"InsertLink",capture)
    end
    if not installed.legacy and type(ChatEdit_InsertLink)=="function" then
        installed.legacy=pcall(hooksecurefunc,"ChatEdit_InsertLink",capture)
    end
    if not installed.modified and type(HandleModifiedItemClick)=="function" then
        installed.modified=pcall(hooksecurefunc,"HandleModifiedItemClick",function(link,location)
            local modified=false
            if type(IsModifiedClick)=="function" then modified=IsModifiedClick("CHATLINK")==true
            elseif type(IsShiftKeyDown)=="function" then modified=IsShiftKeyDown()==true end
            if modified then
                local capturedHR=capture(link)
                if not capturedHR and location and type(location.GetBagAndSlot)=="function" then
                    local ok,bag,slot=pcall(location.GetBagAndSlot,location)
                    if ok then A:CaptureManualBagSlot(bag,slot) end
                end
            end
        end)
    end
    local function bagClick(control)
        if type(IsModifiedClick)=="function" and IsModifiedClick("CHATLINK")~=true then return end
        if type(IsModifiedClick)~="function" and (type(IsShiftKeyDown)~="function" or IsShiftKeyDown()~=true) then return end
        local ok,bag,slot=pcall(function()
            return type(control.GetBagID)=="function" and control:GetBagID() or control:GetParent():GetID(),control:GetID()
        end)
        if ok then A:CaptureManualBagSlot(bag,slot) end
    end
    self:HookManualLootBagButtons(bagClick)
    if not installed.bagEvents then
        local events=CreateFrame("Frame");installed.bagEvents=events
        for _,event in ipairs({"BAG_OPEN","BAG_UPDATE_DELAYED","ADDON_LOADED"}) do pcall(events.RegisterEvent,events,event) end
        events:SetScript("OnEvent",function()
            local u=A.ui
            if u and u.itemTools and u.itemTools:IsShown() then A:InstallManualLootLinkHooks() end
        end)
    end
    if not installed.bagLegacy and type(ContainerFrameItemButton_OnModifiedClick)=="function" then
        installed.bagLegacy=pcall(hooksecurefunc,"ContainerFrameItemButton_OnModifiedClick",bagClick)
    end
    if not installed.bagMixin and type(ContainerFrameItemButtonMixin)=="table" and type(ContainerFrameItemButtonMixin.OnModifiedClick)=="function" then
        installed.bagMixin=pcall(hooksecurefunc,ContainerFrameItemButtonMixin,"OnModifiedClick",bagClick)
    end
end

local function text(parent, value, size, x, y, width)
    local t = parent:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    t:SetPoint("TOPLEFT", x, y)
    t:SetFont(STANDARD_TEXT_FONT, size)
    if A.TrackAddonText then A:TrackAddonText(t,size) end
    if size>=14 then t:SetTextColor(0.86,0.76,0.49) else t:SetTextColor(0.84,0.86,0.89) end
    t:SetJustifyH("LEFT")
    if width then t:SetWidth(width) end
    t:SetText(value)
    return t
end

function A:RefreshRailArrow(b)
    if type(b.nrtArrowParts)~="table" then return end
    local enabled=b:IsEnabled()~=false
    local r,g,blue=.60,.63,.69
    if not enabled then r,g,blue=.28,.30,.34
    elseif b.nrtArrowHover then r,g,blue=.90,.92,.95 end
    for _,part in ipairs(b.nrtArrowParts) do part:SetVertexColor(r,g,blue,1) end
end
function A:SetRailArrowDirection(b,direction)
    b.nrtArrowDirection=direction
    if type(b.nrtArrowParts)=="table" then
        b.nrtArrowIcon:SetTexCoord(0,1,direction<0 and 1 or 0,direction<0 and 0 or 1)
    end
end
function A:StyleRailArrow(b,direction,size)
    b:SetText("")
    if type(b.nrtArrowParts)~="table" then
        local part=b:CreateTexture(nil,"ARTWORK")
        part:SetTexture("Interface\\AddOns\\NauseRaidTools\\Assets\\Chevron","CLAMP","CLAMP","LINEAR")
        if part.SetSnapToPixelGrid then part:SetSnapToPixelGrid(false) end
        if part.SetTexelSnappingBias then part:SetTexelSnappingBias(0) end
        part:SetPoint("CENTER",0,0)
        b.nrtArrowIcon=part;b.nrtArrowParts={part}
    end
    b.nrtArrowIcon:SetSize(size or 14,size or 14)
    self:SetRailArrowDirection(b,direction)
    b:SetScript("OnEnter",function() b.nrtArrowHover=true;A:RefreshRailArrow(b) end)
    b:SetScript("OnLeave",function() b.nrtArrowHover=false;A:RefreshRailArrow(b) end)
    self:RefreshRailArrow(b)
    b:HookScript("OnEnable",function() A:RefreshRailArrow(b) end)
    b:HookScript("OnDisable",function() A:RefreshRailArrow(b) end)
end

function A:RefreshCrossButton(b)
    if type(b.nrtCrossParts)~="table" then return end
    local r,g,blue=.84,.86,.89
    if b:IsEnabled()==false then r,g,blue=.42,.44,.48
    elseif b.nrtCrossHover then r,g,blue=1,.44,.38 end
    for _,part in ipairs(b.nrtCrossParts) do part:SetColorTexture(r,g,blue,1) end
end
function A:StyleCrossButton(b)
    b:SetText("");b.nrtCrossParts={}
    for _,angle in ipairs({math.pi/4,-math.pi/4}) do
        local part=b:CreateTexture(nil,"ARTWORK");part:SetSize(15,2)
        part:SetPoint("CENTER",0,0);part:SetRotation(angle)
        b.nrtCrossParts[#b.nrtCrossParts+1]=part
    end
    b:SetScript("OnEnter",function() b.nrtCrossHover=true;A:RefreshCrossButton(b) end)
    b:SetScript("OnLeave",function() b.nrtCrossHover=false;A:RefreshCrossButton(b) end)
    self:RefreshCrossButton(b)
end

function A:DecorateMetalButton(b)
    if b.nrtMetalShine then return end
    local shine=b:CreateTexture(nil,"BACKGROUND")
    shine:SetPoint("TOPLEFT",3,-3);shine:SetPoint("BOTTOMRIGHT",-3,3)
    shine:SetTexture(metalPath.."MetalButtonShine.tga")
    b.nrtMetalShine=shine
    for _,texture in ipairs({b:GetHighlightTexture(),b:GetPushedTexture()}) do
        texture:ClearAllPoints();texture:SetPoint("TOPLEFT",2,-2);texture:SetPoint("BOTTOMRIGHT",-2,2)
    end
    b:HookScript("OnDisable",function(control)
        if not control.nrtToggle then control:SetAlpha(.43) end
    end)
    b:HookScript("OnEnable",function(control)
        if not control.nrtToggle then control:SetAlpha(1) end
    end)
end

local function button(parent, label, x, y, width, action)
    local b = CreateFrame("Button", nil, parent, "BackdropTemplate")
    b:SetSize(width, 26)
    b:SetPoint("TOPLEFT", x, y)
    A:StylePanel(b)
    b:SetBackdropColor(0.12,0.13,0.15,1)
    local labelText=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    labelText:SetPoint("LEFT",5,0);labelText:SetPoint("RIGHT",-5,0)
    labelText:SetJustifyH("CENTER");labelText:SetMaxLines(1)
    b:SetFontString(labelText)
    b:SetNormalFontObject("GameFontHighlightSmall")
    b:SetHighlightFontObject("GameFontHighlightSmall")
    b:SetDisabledFontObject("GameFontDisableSmall")
    b:SetHighlightTexture("Interface/Buttons/WHITE8X8","ADD")
    b:GetHighlightTexture():SetVertexColor(.75,.56,.27,.19)
    b:SetPushedTexture("Interface/Buttons/WHITE8X8")
    b:GetPushedTexture():SetVertexColor(0.02,0.025,0.03,0.6)
    A:DecorateMetalButton(b)
    b:SetText(label)
    b:SetScript("OnClick", action)
    if A.TrackAddonText then A:TrackAddonText(labelText);A:TrackAddonButton(b) end
    return b
end

local function edit(parent, x, y, width, hint)
    local e = CreateFrame("EditBox", nil, parent, "BackdropTemplate")
    e:SetSize(width, 26)
    e:SetPoint("TOPLEFT", x, y)
    A:StylePanel(e);e:SetBackdropColor(0.025,0.028,0.035,1)
    e:SetFontObject("ChatFontNormal");if A.TrackAddonText then A:TrackAddonText(e) end;e:SetTextColor(0.90,0.91,0.93)
    e:SetTextInsets(8,8,0,0)
    e:SetAutoFocus(false)
    e:SetMaxLetters(500)
    e:SetScript("OnEscapePressed", function(self) self:ClearFocus() end)
    e.hint=text(parent, hint, 11, x, y + 18, width)
    e.hint:SetHeight(14);e.hint:SetMaxLines(1)
    return e
end

local function window(name, title, w, h, transient, escapeCloses)
    local f = CreateFrame("Frame", name, UIParent, "BackdropTemplate")
    -- Keep unfinished windows hidden even if construction raises an error.
    f:Hide()
    f:SetSize(w, h)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetClampedToScreen(true)
    f:SetMovable(true)
    f:EnableMouse(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", function(frame) A:BeginWindowMove(frame) end)
    f:SetScript("OnDragStop",function(frame) A:FinishWindowMove(frame,name) end)
    f.nrtMetalWindow=true
    A:StylePanel(f,name=="NauseRaidToolsLauncher" and 34 or nil)
    f.title = text(f, title, 14, 18, -18, w - 60)
    A:LayoutTitleText(f.title,18,w-60,34)
    local close = button(f,"Ã—",0,0,22,function() f:Hide() end)
    close:SetSize(22,22);close:ClearAllPoints();close:SetPoint("TOPRIGHT", -6, -6)
    A:StyleCrossButton(close)
    f.closeButton=close
    if escapeCloses~=false then table.insert(UISpecialFrames, name) end
    f:Hide()
    A.allWindowFrames = A.allWindowFrames or {}
    A.allWindowFrames[#A.allWindowFrames+1] = f
    A.windowFrames = A.windowFrames or {}
    if not transient then A.windowFrames[#A.windowFrames+1] = {frame=f,name=name} end
    A:InstallWindowChrome(f,name,button)
    A:RegisterWindowLayers(f)
    return f
end

function A:BuildCorrectionUI(u,window,text,button,edit)
    u.correction=window("NauseRaidToolsCorrection","Change Winner  |  Master Looter",620,430)
    u.correctionItem=text(u.correction,"",14,20,-55,575)
    u.correctionCurrent=text(u.correction,"",12,20,-100,575)
    text(u.correction,"Replacement winner",12,20,-134,575)
    u.correctionTargetDropdown=button(u.correction,"Choose a Replacement",20,-154,575,function() end)
    u.correctionTargetDropdown:SetHeight(28)
    self:BindSettingsDropdown(u.correctionTargetDropdown,function() return A:CorrectionDropdownChoices() end,
        function(target) A:SelectCorrectionCandidate(target) end,button)
    u.correctionEligibility=text(u.correction,"",12,20,-190,575)
    u.correctionEligibility:SetHeight(42);u.correctionEligibility:SetJustifyV("TOP");u.correctionEligibility:SetMaxLines(3)
    u.correctionReason=edit(u.correction,25,-255,565,"Reason for changing winner (required)")
    u.correctionReason:SetMaxLetters(160)
    u.correctionReasonBytes=text(u.correction,"0/160",11,0,0,80)
    u.correctionReasonBytes:ClearAllPoints();u.correctionReasonBytes:SetPoint("TOPRIGHT",u.correctionReason,"TOPRIGHT",0,18)
    u.correctionReasonBytes:SetJustifyH("RIGHT");u.correctionReasonBytes:SetHeight(14);u.correctionReasonBytes:SetMaxLines(1)
    local function updateReasonCount()
        local count=#u.correctionReason:GetText()
        u.correctionReasonBytes:SetText(count.."/160")
        u.correctionReasonBytes:SetTextColor(count>160 and 1 or .8,count>160 and .2 or .8,.6)
    end
    u.correctionReason:HookScript("OnTextChanged",updateReasonCount)
    updateReasonCount()
    u.correctionStatus=text(u.correction,"",12,20,-295,575)
    u.correctionStatus:SetHeight(45);u.correctionStatus:SetJustifyV("TOP")
    u.correctReview=button(u.correction,"Review Change",20,-380,280,function() A:ReviewCorrection() end)
    button(u.correction,"Cancel",315,-380,280,function() u.correction:Hide() end)
    u.correction:HookScript("OnHide",function()
        local menu=u.settingsDropdown
        if menu and menu.owner==u.correctionTargetDropdown then A:CloseSettingsDropdown() end
        u.correctionReason:ClearFocus()
    end)
end

function A:BuildUI()
    -- A partial build is not a usable UI. Never recreate named frames on the
    -- same login after a construction error; preserve the original traceback.
    if self.nrtBuildingUI then return false end
    if self.ui then return true end
    self.nrtBuildingUI=true
    local u = {}
    self.ui = u
    local f = window("NauseRaidToolsMain", "Nause Raid Tools  |  Loot Desk", 920, 620)
    u.main = f
    u.status = text(f, "", 12, 20, -50, 875)
    u.start = button(f, "Start Session", 20, -80, 125, function() A:Act("start") end)
    u.finish = button(f, "End Session", 150, -80, 115, function()
        A:ReviewEndSession()
    end)
    u.settings = button(f, "Leader Settings", 270, -80, 135, function() u.config:Show(); A:Render() end)
    u.myResponses = button(f, "My Responses", 410, -80, 130, function() A:ShowResponses() end)
    u.lootHistory = button(f, "Loot History", 545, -80, 110, function() A:ShowHistory() end)
    u.readiness = button(f, "Pre-Raid Loot Check", 660, -80, 180, function() A:StartAddonCheck(true) end)
    u.resume = button(f, "Resume Saved", 775, -80, 125, function() A:ShowConfirmation("NAUSERAIDTOOLS_RESUME") end)
    u.itemInput = edit(f, 25, -140, 650, "Shift-click an item here to add it to the session")
    u.itemInput:HookScript("OnTextChanged",function()
        local chosen=A.manualBagSelection
        if chosen then
            local link=A:EquipmentLink(u.itemInput:GetText())
            if not link or type(chosen.link)~="string" or link:match("|H(item:[^|]+)|h")~=chosen.link:match("|H(item:[^|]+)|h") then A.manualBagSelection=nil end
        end
    end)
    u.add = button(f, "Add Loot", 700, -140, 100, function()
        if not A:IsMaster() then return end
        local link=A:EquipmentLink(u.itemInput:GetText())
        if not link then A:Print("Shift-click a complete item link into Add Loot.");return end
        local selection=A.manualBagSelection
        if selection and selection.sid==A.state.id and selection.unavailable then
            A:Print("That bag slot could not be verified. Split stacks into single items, then Shift-click the exact unlocked copy again.");return
        end
        local guid=selection and selection.sid==A.state.id and type(selection.link)=="string" and selection.link:match("|H(item:[^|]+)|h")==link:match("|H(item:[^|]+)|h") and selection.guid or nil
        local sample,why=A:FindManualBagItem(link,guid)
        if not sample then A:Print(why);return end
        local existing=A:TrackedByGUID(sample.guid)
        if existing then
            if existing.holder~=A.me then A:Print("This item copy is already tracked with another holder. Review it in Manage.");return end
            A.selectedTracked=existing.id;A:Print("That item copy is already in Loot; selecting its existing entry.")
        elseif A:Act("bagLoot",sample)==false then return end
        local added=A:TrackedByGUID(sample.guid);if added then A.selectedTracked=added.id end
        A.manualBagSelection=nil
        u.itemInput:SetText("");u.itemInput:ClearFocus();u.itemTools:Hide();A:ShowLootWindow()
    end)
    u.timers = button(f, "Timers", 810, -115, 90, function() A:ShowLootWindow("timer") end)
    u.deliveries = button(f, "Deliveries", 810, -145, 90, function() A:ShowLootWindow("deliveries") end)
    self:BuildLootUI(u, window, text, button, edit)
    self:BuildLootTimerUI(u, window, text, button)
    u.railLabel = text(f, "SESSION ITEMS", 12, 20, -185, 200)
    u.itemButtons = {}
    for i = 1, 40 do
        local row = i
        local b = button(f, "", 20, -210 - (i - 1) * 36, 220, function(control)
            A.selectedItem = control.itemID
            A.candidatePage, A.selectedCandidate = 0, nil
            A:Render()
        end)
        u.itemButtons[i] = b
    end
    u.itemPrev = button(f, "", 20, -545, 22, function() A:MoveVotingRail(-1) end)
    u.itemNext = button(f, "", 48, -545, 22, function() A:MoveVotingRail(1) end)
    u.itemPages = text(f, "", 12, 75, -552, 120)
    u.itemIcon = f:CreateTexture(nil, "ARTWORK")
    u.itemIcon:SetSize(24, 24); u.itemIcon:SetPoint("TOPLEFT", 260, -181)
    u.itemTitle = text(f, "Select an item", 15, 292, -185, 598)
    u.itemStatus = text(f, "", 12, 260, -212, 630)
    u.itemDetails = text(f, "", 11, 260, -233, 630)
    u.itemDetails:SetMaxLines(1)
    f:SetScript("OnEnter", function(self)
        local item = A.state and A:ItemByID(A.selectedItem)
        if item then
            A:SetHoveredItem(self, item.link)
            A:AddItemFacts(GameTooltip, item)
            GameTooltip:Show()
        end
    end)
    f:SetScript("OnLeave", function() GameTooltip:Hide() end)
    u.oldHeading = text(f, "Candidate / response / votes / eligibility / note", 11, 260, -252, 620)
    u.candidates = {}
    for i = 1, 14 do
        local b = button(f, "", 260, -275 - (i - 1) * 27, 630, function(self, mouseButton)
            if mouseButton == "RightButton" then A:OpenCandidateResponseMenu(self); return end
            A.selectedCandidate = self.candidate
            A:Render()
        end)
        b:SetNormalFontObject("GameFontHighlightSmall")
        b:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        u.candidates[i] = b
    end
    u.candidatePrev = button(f, "<", 260, -415, 40, function() A.candidatePage = math.max(0, (A.candidatePage or 0) - 1); A:Render() end)
    u.candidateNext = button(f, ">", 850, -415, 40, function()
        if ((A.candidatePage or 0) + 1) * (A.votingCandidateRows or 14) < (A.candidateCount or 0) then A.candidatePage = (A.candidatePage or 0) + 1 end
        A:Render()
    end)
    u.selection = text(f, "", 12, 310, -422, 410)
    u.compareGear = button(f, "Compare Gear", 730, -415, 110, function() u.voting:Show(); A:Render() end)
    u.playerHistoryTitle = text(f, "", 11, 260, -452, 510)
    u.playerHistory = button(f, "Full History", 785, -445, 105, function() A:ShowHistory(A.selectedCandidate) end)
    u.playerHistoryRows = {}
    for i = 1, 3 do
        local row = button(f, "", 260, -474 - (i - 1) * 22, 630, function() A:ShowHistory(A.selectedCandidate) end)
        row:SetSize(630, 20)
        row:SetNormalFontObject("GameFontHighlightSmall")
        row:SetScript("OnEnter", function(self)
            if self.record then
                GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
                GameTooltip:SetHyperlink(self.record.item)
                GameTooltip:AddLine(date("%d %b %Y %H:%M", self.record.time or 0), 1, 1, 1)
                GameTooltip:AddLine("Response: " .. (self.record.responseLabel or A.responses[self.record.response] or "Unknown"), 1, 1, 1)
                GameTooltip:Show()
            end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        u.playerHistoryRows[i] = row
    end
    u.open = button(f,"Open Responses",260,-545,135,function() A:ReviewRelease(A.selectedItem) end)
    u.vote = button(f, "Vote / Remove Vote", 540, -545, 130, function() A:VoteForCandidate() end)
    u.votingDesk = button(f, "Voting", 785, -545, 105, function() u.voting:Show(); A:RenderVotingStatus() end)
    u.correctAward = button(f,"Change Winner",675,-545,150,function() A:OpenCorrection() end)
    u.oldFooter = text(f, "", 11, 20, -591, 880)

    self:BuildCorrectionUI(u,window,text,button,edit)

    local c = window("NauseRaidToolsConfig", "Raid Leader Settings", 570, 640)
    u.config = c
    text(c, "Only the current raid leader can change these settings.", 12, 20, -52, 530)
    u.masterName = edit(c, 25, -100, 350, "Master looter: full name (must be in the raid)")
    u.setMaster = button(c, "Assign", 395, -100, 140, function() A:Act("master", {target = u.masterName:GetText()}) end)
    u.councilName = edit(c, 25, -165, 350, "Council member: full name")
    u.toggleCouncil = button(c, "Add / Remove", 395, -165, 140, function() A:Act("council", {target = u.councilName:GetText()}) end)
    u.selfVotes = button(c, "", 20, -215, 250, function() A:Act("selfVotes") end)
    u.votingRules = button(c, "Voting Rules", 290, -215, 245, function() u.rules:Show(); A:RenderVotingStatus() end)
    u.responseSeconds = edit(c, 25, -265, 155, "Response time: 5â€“600 seconds")
    u.responseSeconds:SetMaxLetters(3)
    u.applyResponseTimer = button(c, "Apply Response Timer", 205, -265, 330, function()
        local ok=A:Act("responseDuration", {duration = tonumber(u.responseSeconds:GetText())})
        if ok~=false then A:SettingsFeedback("Response timer applied.","Responses");u.responseSeconds:ClearFocus() end
    end)
    u.councilList = text(c, "", 12, 20, -310, 530)
    u.councilList:SetHeight(65)
    u.councilList:SetJustifyV("TOP")
    u.profileName = edit(c, 25, -450, 510, "Saved profile name (maximum 40 bytes)")
    u.profileName:SetMaxLetters(40)
    u.saveProfile = button(c, "Save / Overwrite", 20, -490, 170, function()
        local name = u.profileName:GetText():match("^%s*(.-)%s*$")
        if NauseRaidToolsDB.profiles and NauseRaidToolsDB.profiles[name] then
            local dialog = A:ShowConfirmation("NAUSERAIDTOOLS_SAVE_PROFILE", name)
            if dialog then dialog.data = name end
        else A:SaveProfile(name) end
    end)
    u.loadProfile = button(c, "Apply Profile", 200, -490, 170, function()
        local name = u.profileName:GetText():match("^%s*(.-)%s*$")
        local dialog = A:ShowConfirmation("NAUSERAIDTOOLS_LOAD_PROFILE", name)
        if dialog then dialog.data = name end
    end)
    u.deleteProfile = button(c, "Delete", 380, -490, 170, function()
        local name = u.profileName:GetText():match("^%s*(.-)%s*$")
        local dialog = A:ShowConfirmation("NAUSERAIDTOOLS_DELETE_PROFILE", name)
        if dialog then dialog.data = name end
    end)
    u.profileList = text(c, "", 12, 20, -535, 530)
    u.profileList:SetHeight(85); u.profileList:SetJustifyV("TOP")

    u.rules = window("NauseRaidToolsVotingRules", "Voting Rules  |  Raid Leader", 630, 405)
    text(u.rules, "Rules and council membership are locked while unawarded ballots are open or closed.\nThe master looter can reset those ballots before rules change.", 12, 20, -55, 585)
    u.ruleLimit = button(u.rules, "", 20, -110, 585, function() if A.state then A:UpdateVotingRule("limit", A.state.rules.limit % 3 + 1) end end)
    u.ruleVisibility = button(u.rules, "", 20, -155, 585, function()
        if A.state then local nextMode = {closed = "immediate", immediate = "own", own = "closed"}; A:UpdateVotingRule("visibility", nextMode[A.state.rules.visibility]) end
    end)
    u.ruleNames = button(u.rules, "", 20, -200, 585, function() if A.state then A:UpdateVotingRule("names", not A.state.rules.names) end end)
    text(u.rules,"Votes can be changed until the item is awarded.",12,20,-245,585)
    text(u.rules,"Voting stays open after responses expire; the master looter awards when ready.",11,20,-290,585)
    text(u.rules, "Concealed results stay on the raid leader's client. Each voter receives their own\nballot acknowledgement. The leader necessarily has access to all ballots.", 11, 20, -345, 585)

    u.voting = window("NauseRaidToolsVoting", "Voting Desk", 660, 580)
    u.votingItem = text(u.voting, "", 14, 20, -55, 615)
    u.votingStatus = text(u.voting, "", 12, 20, -90, 615)
    u.votingProgress = text(u.voting, "", 12, 20, -125, 615)
    u.votingOwn = text(u.voting, "", 12, 20, -165, 615)
    u.votingOwn:SetHeight(75); u.votingOwn:SetJustifyV("TOP")
    button(u.voting, "Previous", 20, -250, 85, function() A:CycleVotingCandidate(-1) end)
    u.votingCandidate = text(u.voting, "", 12, 115, -257, 430)
    button(u.voting, "Next", 550, -250, 85, function() A:CycleVotingCandidate(1) end)
    u.equipmentStatus = text(u.voting, "", 11, 20, -285, 615)
    u.equipmentStatus:SetMaxLines(1)
    u.equipmentRows = {}
    for i = 1, 2 do
        local row = button(u.voting, "", 20, -310 - (i - 1) * 30, 615, function() end)
        row:SetNormalFontObject("GameFontHighlightSmall")
        row:SetScript("OnEnter", function(self)
            if self.link then GameTooltip:SetOwner(self, "ANCHOR_RIGHT"); GameTooltip:SetHyperlink(self.link); GameTooltip:Show() end
        end)
        row:SetScript("OnLeave", function() GameTooltip:Hide() end)
        u.equipmentRows[i] = row
    end
    u.pickCandidate = button(u.voting, "Vote / Remove Vote for Selected Candidate", 20, -375, 615, function() A:VoteForCandidate() end)
    text(u.voting, "Click Vote to choose a player. Click Voted to remove your vote. Responses close on the timer; the master looter awards from the council table.", 11, 20, -545, 615)

    local p = window("NauseRaidToolsResponses", "Nause Raid Tools - Loot Responses", 1060, 500)
    u.popup = p
    self:BuildResponseCards(u,p,text,button,edit)
    u.responseLootPane=self:BuildSelectedLootTooltip(p,text,"NauseRaidToolsResponseLootTooltip",function()
        return A:ResponseTooltipItem()
    end)
    local responseElapsed=0
    p:SetScript("OnUpdate",function(frame,dt)
        if frame.nrtCollapsed then return end
        responseElapsed=responseElapsed+dt
        if responseElapsed<0.15 then return end
        responseElapsed=0
        A:RenderResponseCardTimers()
        if frame.nrtTooltipContentHeight~=u.responseLootPane.contentHeight then
            A:ResizeReadableWindow(frame,frame:GetWidth(),frame:GetHeight())
            A:ClampWindowPosition(frame)
        end
    end)

    local h = window("NauseRaidToolsHistory", "Nause Raid Tools Loot History", 980, 560)
    u.history = h
    u.historyScope = text(h, "", 11, 20, -52, 580)
    u.historySearch=edit(h,20,-98,560,"")
    u.historySearch.hint:Hide()
    local placeholder=u.historySearch:CreateFontString(nil,"OVERLAY","ChatFontNormal")
    placeholder:SetPoint("LEFT",8,0);placeholder:SetPoint("RIGHT",-8,0)
    placeholder:SetJustifyH("LEFT");placeholder:SetMaxLines(1)
    placeholder:SetTextColor(0.50,0.52,0.55)
    placeholder:SetText("Search: Name, Date (DD/MM/YYYY), or Item â€” Shift-click an item to link")
    u.historySearch.placeholder=placeholder
    u.historySearch:SetScript("OnTextChanged",function(box)
        box.placeholder:SetShown(box:GetText()=="")
        A.historySearch=box:GetText();u.historyScroll:SetVerticalScroll(0)
        A:ShowHistory(A.historyFilter,A.historyGuildBank)
    end)
    u.historySearch:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
    u.historyAll=button(h,"All Awards",20,-132,105,function() A:ShowHistory() end)
    u.historyMine=button(h,"My Awards",135,-132,105,function()
        if A.historyFilter==A.me then A:ShowHistory() else A:ShowHistory(A.me) end
    end)
    u.historyGuildBank=button(h,"Guild Bank",250,-132,110,function()
        A:ShowHistory(nil,not A.historyGuildBank)
    end)
    u.historyExport=button(h,"Export CSV",680,-510,120,function() A:ShowHistoryExport() end)
    u.historySync=button(h,"Sync History",810,-510,130,function() A:StartHistorySync() end)
    u.historySync:SetScript("OnEnter",function(b)
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Sync History",1,0.8,0.4)
        GameTooltip:AddLine("Merge retained History with compatible online members of this group. Rejoin after split raids or an absence, then ask the leader, master looter or council to sync.",1,1,1,true)
        GameTooltip:AddLine("Includes Guild Bank records. The latest 500 records are retained. Does not change the active loot session.",1,1,1,true)
        GameTooltip:Show()
    end)
    u.historySync:SetScript("OnLeave",function() GameTooltip:Hide() end)
    u.historySyncStatus=text(h,"",10,610,-136,330);u.historySyncStatus:SetHeight(32);u.historySyncStatus:SetMaxLines(2)
    u.historyDelete=button(h,"Delete History",20,-510,170,function()
        if A.historyDeleteMode then A:ReviewHistoryDeletion() else A:BeginHistoryDeletion() end
    end)
    u.historyDelete:SetBackdropColor(.20,.055,.08,1)
    u.historyDelete:SetBackdropBorderColor(.50,.15,.20,1)
    u.historyDelete:GetHighlightTexture():SetVertexColor(.50,.15,.20,.55)
    u.historyDelete:GetPushedTexture():SetVertexColor(.35,.05,.10,1)
    u.historySelectAll=button(h,"Select All Shown",200,-510,145,function() A:SelectShownHistory() end)
    u.historyDeleteCancel=button(h,"Cancel",355,-510,85,function() A:CancelHistoryDeletion() end)
    u.historySelectAll:Hide();u.historyDeleteCancel:Hide()
    h:HookScript("OnHide",function() A:CancelHistoryDeletion(false) end)
    u.historyColumns={{"Item",46,443},{"Winner",499,150},{"Response",659,110},{"Date",779,78},{"Time",867,40}}
    u.historyRowPitch=40
    for _,col in ipairs(u.historyColumns) do col.heading=text(h,col[1],11,20+col[2],-82,col[3]);col.heading:SetTextColor(0.80,0.74,0.57) end
    u.historyRows={}
    local scroll = A:CreateScrollFrame(h)
    u.historyScroll = scroll
    scroll:SetPoint("TOPLEFT", 20, -105); scroll:SetPoint("BOTTOMRIGHT", -35, 20)
    local child = CreateFrame("Frame", nil, scroll)
    child:SetSize(915, 400)
    scroll:SetScrollChild(child)
    u.historyChild = child
    u.historyText = text(child, "", 12, 0, 0, 705)
    u.historyText:SetJustifyV("TOP")
    u.historyText:Hide() -- Plain summary retained for diagnostics; the window shows loot cards.
    u.checkWindow = window("NauseRaidToolsReadiness", "Nause Raid Tools - Pre-Raid Loot Check", 640, 500)
    u.checkRoles={}
    for i=1,4 do
        u.checkRoles[i]=text(u.checkWindow,"",11,20,-(48+(i-1)*19),590)
        u.checkRoles[i]:SetMaxLines(1)
    end
    u.checkExpected=text(u.checkWindow,"",10,430,-22,150);u.checkExpected:SetJustifyH("RIGHT")
    u.checkplayerHeader=text(u.checkWindow,"PLAYER",10,20,-139,280)
    u.checkaddonHeader=text(u.checkWindow,"ADDON STATUS",10,320,-139,130)
    u.checkversionHeader=text(u.checkWindow,"VERSION",10,460,-139,130)
    local checkScroll = A:CreateScrollFrame(u.checkWindow)
    checkScroll:SetPoint("TOPLEFT",20,-161);checkScroll:SetPoint("BOTTOMRIGHT",-35,65)
    u.checkScroll=checkScroll
    u.checkChild=CreateFrame("Frame",nil,checkScroll)
    u.checkChild:SetSize(585,400);checkScroll:SetScrollChild(u.checkChild)
    u.checkRows={}
    for i=1,40 do
        local row=CreateFrame("Frame",nil,u.checkChild)
        row:SetPoint("TOPLEFT",0,-(i-1)*24);row:SetSize(585,24)
        A:StyleDataRow(row,i)
        row.player=text(row,"",12,0,-5,290)
        row.addon=text(row,"",12,300,-5,130)
        row.version=text(row,"",12,440,-5,140)
        for _,cell in ipairs({row.player,row.addon,row.version}) do cell:SetHeight(16);cell:SetMaxLines(1) end
        row:EnableMouse(true)
        row:SetScript("OnEnter",function(self)
            if not self.member then return end
            GameTooltip:SetOwner(self,"ANCHOR_RIGHT")
            GameTooltip:AddLine(self.member,1,1,1)
            GameTooltip:AddLine(self.detail or "",0.8,0.8,0.8,true)
            GameTooltip:Show()
        end)
        row:SetScript("OnLeave",function() GameTooltip:Hide() end)
        row:SetScript("OnHide",function() GameTooltip:Hide() end)
        row:Hide();u.checkRows[i]=row
    end
    u.checkSummary=text(u.checkWindow,"",11,20,-562,465)
    u.recheck=button(u.checkWindow,"Refresh",500,-552,115,function() A:StartAddonCheck(true) end)
    local checkElapsed = 0
    u.checkWindow:SetScript("OnUpdate", function(_, dt)
        checkElapsed = checkElapsed + dt
        if checkElapsed >= 1 then checkElapsed = 0; A:RenderReadiness() end
    end)
    -- The loot check is a standalone destination, including when dismissed with Escape.
    local function hideOtherWindows()
        for _, frame in ipairs(A.allWindowFrames or {}) do
            if frame ~= u.checkWindow and frame ~= u.myAssignments and frame ~= u.buffReminders then frame:Hide() end
        end
        if GameTooltip then GameTooltip:Hide() end
    end
    u.checkWindow:HookScript("OnShow", hideOtherWindows)
    u.checkWindow:HookScript("OnHide", hideOtherWindows)
    self:BuildCouncilUI(u, window, text, button)
    u.reroll=window("NauseRaidToolsReroll","Reroll Item",500,245,true)
    u.reroll:SetFrameStrata("FULLSCREEN_DIALOG")
    u.rerollItem=text(u.reroll,"",15,20,-52,460);u.rerollItem:SetHeight(40);u.rerollItem:SetMaxLines(2)
    text(u.reroll,"Reroll this item only?\n\nAll player responses, notes, equipped-item snapshots and council votes for this item are cleared. The timer restarts and everyone must choose again. Other items are unaffected.",12,20,-97,460):SetHeight(85)
    u.rerollConfirm=button(u.reroll,"Reroll Item",20,-201,220,function() A:ConfirmReroll() end)
    u.rerollCancel=button(u.reroll,"Cancel",260,-201,220,function() A:CloseReroll() end)
    u.reroll.closeButton:SetScript("OnClick",function() A:CloseReroll() end)
    u.reroll:SetScript("OnHide",function() A.rerollContext=nil end)
    u.reroll:SetScript("OnUpdate",function() A:FitVotingDialog(u.reroll) end)
    u.main:HookScript("OnHide",function() A:CloseReroll() end)
    u.endSession=window("NauseRaidToolsEndSession","End Session",500,230,true)
    u.endSession:SetFrameStrata("FULLSCREEN_DIALOG")
    text(u.endSession,"End the current loot session?\n\nUnawarded items, votes and live delivery/timer tracking will stop. Recorded awards and delivery logs remain in history.",12,20,-57,460):SetHeight(110)
    u.endSessionConfirm=button(u.endSession,"End Session",20,-186,220,function() A:ConfirmEndSession() end)
    u.endSessionCancel=button(u.endSession,"Cancel",260,-186,220,function() A:CloseEndSession() end)
    u.endSession.closeButton:SetScript("OnClick",function() A:CloseEndSession() end)
    u.endSession:SetScript("OnHide",function() A.endSessionContext=nil end)
    self:BuildRaidChecksUI(u,window,text,button)
    self:BuildSettingsUI(u,window,text,button,edit)
    self:BuildTierGoalWindow(u,window,text,button)
    self:BuildCouncilLootPrompt(u,window,text,button)
    self:BuildAssignmentsUI(u,window,text,button,edit)
    self:BuildBuffRemindersUI(u,window,text)
    self:BuildPersonalColorUI(u,window,text,button,edit)
    self:BuildDiagnosticUI(u,window,text,button)
    self:BuildAuditUI(u,window,text)
    self:BuildHistoryExportUI(u,window,text,button)
    if self.BuildVersionCheckUI then self:BuildVersionCheckUI(u,window,text,button) end
    u.launcher=window("NauseRaidToolsLauncher","Nause Raid Tools",320,250)
    u.launcherButtons={}
    for i,name in ipairs({"Raid Check","My Assignments","Responses","Voting","Loot","Timer","History","Settings"}) do
        local b=button(u.launcher,name,16+((i-1)%2)*148,-53-math.floor((i-1)/2)*45,140,function() A:OpenLauncherOption(name) end)
        b:SetHeight(34);u.launcherButtons[name]=b
    end
    self:BuildConfirmationUI(u,window,text,button)
    self:ParentVotingContent()
    self:RestoreWindowLayouts()
    for _,frame in ipairs({u.main,u.voting}) do
        frame:HookScript("OnShow",function(f)
            if not A:CanViewCouncil() then f:Hide() else A.backgroundRenderPending=true end
        end)
    end
    u.checkWindow:HookScript("OnShow",function(f) if not A:IsLootController() then f:Hide() end end)
    u.lootPanels.timer.manage:HookScript("OnShow",function(f) if not A:IsMaster() then f:Hide() end end)
    self:InstallManualLootLinkHooks()
    for _,frame in ipairs(self.allWindowFrames) do self:RefreshWindowChrome(frame) end
    self.nrtBuildingUI=nil
    self:RefreshWindowLayers()
    return true
end

local collectedLootQualityColors={
    [0]={.62,.62,.62}, [1]={1,1,1}, [2]={30/255,1,0},
    [3]={0,112/255,221/255}, [4]={163/255,53/255,238/255}, [5]={1,128/255,0},
    [6]={.9,.8,.5}, [7]={0,.8,1}, [8]={0,.8,1},
}
function A:CollectedLootLabel(item,displayLink)
    local link=type(item.link)=="string" and item.link or ""
    local display=type(displayLink)=="string" and displayLink or link
    local name=(display:match("|h(.-)|h") or display):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|cn[%w_]+:",""):gsub("|r","")
    if name=="" then name="Unknown item" end
    local quality=item.quality or (self.TrackedForItem and (self:TrackedForItem(item) or {}).quality)
    if self.LootQuality then quality=self:LootQuality(link,quality) end
    if not collectedLootQualityColors[quality] then
        quality=tonumber(link:match("^|cnIQ(%d+):"))
        if not collectedLootQualityColors[quality] and self.ItemDetails then quality=self:ItemDetails(item).quality end
        -- Shared SoftRes management can supply a newly resolved display link.
        -- Consult it only if the original record/identity has no known quality.
        if not collectedLootQualityColors[quality] and display~=link and self.LootQuality then
            quality=self:LootQuality(display)
        end
    end
    local native=ITEM_QUALITY_COLORS and quality and ITEM_QUALITY_COLORS[quality]
    if native and type(native.r)=="number" and type(native.g)=="number" and type(native.b)=="number" then
        return name,native.r,native.g,native.b
    end
    local color=collectedLootQualityColors[quality]
    if color then return name,color[1],color[2],color[3] end
    local hex=link:match("^|c%x%x(%x%x%x%x%x%x)")
    if hex then return name,tonumber(hex:sub(1,2),16)/255,tonumber(hex:sub(3,4),16)/255,tonumber(hex:sub(5,6),16)/255 end
    return name,1,1,1
end

-- Separate item-only labels from surrounding text. Keep the original link
-- untouched for tooltips, trade identity, history and export.
function A:PaintLootItemName(label,item,displayLink)
    -- Stored quality is authoritative; only unresolved labels need the
    -- item-data generation in the cache key.
    local key=tostring(item.link)..":"..tostring(item.quality)..":"..tostring(displayLink)
        ..":"..tostring(item.quality==nil and self.itemPaintGeneration)
    if label.nrtLootQualityKey==key then return end
    local name,r,g,b=self:CollectedLootLabel(item,displayLink)
    label:SetText(name);label:SetTextColor(r,g,b)
    label.nrtLootQualityKey=key
end
function A:LootQualityText(item)
    local name,r,g,b=self:CollectedLootLabel(item)
    local function byte(v) return math.max(0,math.min(255,math.floor(v*255+.5))) end
    return string.format("|cff%02x%02x%02x%s|r",byte(r),byte(g),byte(b),name)
end

function A:BuildCouncilLootPrompt(u,window,text,button)
    local f=window("NauseRaidToolsCouncilLootPrompt","Nause Raid Tools | Collected Loot",444,148,true)
    u.councilLootPrompt=f
    u.councilLootPromptCount=text(f,"",12,16,-46,412)
    local scroll=self:CreateScrollFrame(f);scroll:SetPoint("TOPLEFT",16,-68);scroll:SetSize(390,30)
    local body=CreateFrame("Frame",nil,scroll);body:SetSize(390,1);scroll:SetScrollChild(body)
    u.councilLootPromptBody=body;u.councilLootPromptScroll=scroll;u.councilLootPromptRows={}
    u.createCouncilLootPromptRow=function(i)
        local row=CreateFrame("Frame",nil,body)
        row:SetPoint("TOPLEFT",0,-(i-1)*30);row:SetSize(390,28)
        local icon=row:CreateTexture(nil,"ARTWORK");icon:SetPoint("LEFT",1,0);icon:SetSize(26,26)
        icon:SetTexCoord(.07,.93,.07,.93)
        local label=text(row,"",12,34,-5,350);label:SetMaxLines(1)
        row:EnableMouse(true)
        row:SetScript("OnEnter",function(control)
            if control.link and pcall(A.SetHoveredItem,A,control,control.link,"ANCHOR_RIGHT") then GameTooltip:Show() end
        end)
        local function hide(control) if GameTooltip:GetOwner()==control then GameTooltip:Hide() end end
        row:SetScript("OnLeave",hide);row:SetScript("OnHide",hide)
        row.icon=icon;row.label=label;row:Hide();u.councilLootPromptRows[i]=row;return row
    end
    local later=button(f,"Distribute Later",16,-106,200,function() A:CloseCouncilLootPrompt() end)
    later:ClearAllPoints();later:SetPoint("BOTTOMLEFT",16,14)
    u.councilLootPromptNow=button(f,"Distribute Now",228,-106,200,function()
        local context=A.councilLootPromptContext
        if not context or A.Client:Combat() then A:Print("Distribute loot after combat.");return end
        if not A:ReleaseContextValid(context) then
            A:Print("Loot or raid authority changed. Review remaining items in Loot.");A:CloseCouncilLootPrompt();return
        end
        if A:CommitRelease(context)~=false then A:CloseCouncilLootPrompt() end
    end)
    u.councilLootPromptNow:ClearAllPoints();u.councilLootPromptNow:SetPoint("BOTTOMRIGHT",-16,14)
    self:StyleActionButton(u.councilLootPromptNow,"primary")
    f:HookScript("OnHide",function() A.councilLootPromptContext=nil end)
end
function A:CloseCouncilLootPrompt()
    self.councilLootPromptContext=nil
    if self.ui and self.ui.councilLootPrompt then self.ui.councilLootPrompt:Hide() end
end
function A:ShowCouncilLootPrompt(context)
    if not context or not self:IsMaster() or not self.state or self.state.id~=context.sid then return end
    if self:BuildUI()==false then return end
    local u=self.ui;local f=u.councilLootPrompt
    if not f then return end
    self.councilLootPromptContext=context
    for i=1,math.min(40,math.max(#context.queue,#u.councilLootPromptRows)) do
        local row=u.councilLootPromptRows[i] or u.createCouncilLootPromptRow(i)
        local item=context.queue[i] and self:TrackedByID(context.queue[i].tracked)
        row.link=item and item.link
        if item then
            row.icon:SetTexture(self:ItemIcon(item))
            local name,r,g,b=self:CollectedLootLabel(item)
            row.label:SetText(name);row.label:SetTextColor(r,g,b)
        end
        row:SetShown(item~=nil)
    end
    local count=#context.queue
    local viewport=math.max(1,math.min(8,count))*30
    f:SetHeight(118+viewport)
    u.councilLootPromptScroll:SetHeight(viewport)
    u.councilLootPromptBody:SetHeight(math.max(1,math.min(40,count)*30))
    u.councilLootPromptScroll:SetVerticalScroll(0)
    u.councilLootPromptCount:SetText(count..(count==1 and " item awaiting distribution" or " items awaiting distribution"))
    u.councilLootPromptNow:SetEnabled(self:ReleaseContextValid(context)~=nil)
    f:Show();self:FocusWindow(f)
    self:RefreshScrollChrome(u.councilLootPromptScroll)
end

function A:RenderLauncher()
    if not self.ui or not self.ui.launcherButtons then return end
    local buttons=self.ui.launcherButtons
    local allowed={Voting=self:CanViewCouncil(),Loot=self:CanViewLoot()==true}
    for _,name in ipairs({"Voting","Loot"}) do
        local menuName=name;local b=buttons[name];local active=allowed[name]==true
        b:SetEnabled(active)
        if not b.nrtAccessHint then
            local hint=CreateFrame("Frame",nil,b:GetParent())
            hint:SetAllPoints(b);hint:SetFrameLevel(b:GetFrameLevel()+3);hint:EnableMouse(true)
            hint:SetScript("OnEnter",function(f)
                GameTooltip:SetOwner(f,"ANCHOR_RIGHT")
                GameTooltip:SetText(menuName=="Voting" and "Council members and the Master Looter only." or "Raid leader, Master Looter or pending loot holder only.")
                GameTooltip:Show()
            end)
            local function hide(f) if GameTooltip:GetOwner()==f then GameTooltip:Hide() end end
            hint:SetScript("OnLeave",hide);hint:SetScript("OnHide",hide)
            b.nrtAccessHint=hint
        end
        b.nrtAccessHint:SetShown(not active)
    end
end

function A:ShowLauncher()
    if not self.state or #self.state.items==0 then self:RequestSync() end
    if self:BuildUI()==false then return false end
    self:Render();self:RenderLauncher();self.ui.launcher:Show()
    self:FocusWindow(self.ui.launcher)
    if self.ShowRaidMemberHelp and not NauseRaidToolsDB.raidMemberHelpSeen then
        self:ShowRaidMemberHelp()
        NauseRaidToolsDB.raidMemberHelpSeen=true
    end
end

function A:ShowResponses()
    if not self.state or #self.state.items==0 then self:RequestSync() end
    if self:BuildUI()==false then return false end
    self.ui.main:Hide();self.ui.voting:Hide()
    if self.ui.popup:GetWidth()+self.ui.lootPanels.timer.window:GetWidth()+64>UIParent:GetWidth() then self.ui.lootPanels.timer.window:Hide();self.ui.lootPanels.timer.manage:Hide() end
    self.ui.popup:Show()
    self:Render()
end

function A:ShowVoting()
    if self:BuildUI()==false then return false end
    if not self:CanViewCouncil() then return false end
    self.ui.popup:Hide();self.ui.main:Show()
    self:Render()
    return true
end

function A:OpenLauncherOption(name)
    if self:BuildUI()==false then return false end
    if name=="Voting" and not self:CanViewCouncil() then self:RenderLauncher();return false end
    if name=="Loot" and not self:CanViewLoot() then self:RenderLauncher();return false end
    if name=="Raid Check" then self:ShowRaidChecks()
    elseif name=="My Assignments" then self:ShowMyAssignments(false)
    elseif name=="Responses" then self:ShowResponses()
    elseif name=="Voting" then self:ShowVoting()
    elseif name=="Loot" then self:ShowLootWindow("timer")
    elseif name=="Timer" then self:ShowLootTimers()
    elseif name=="History" then self:ShowHistory()
    elseif name=="Settings" then self:ShowSettings()
    else return false end
    self.ui.launcher:Hide()
    return true
end

function A:CyclePopup(direction)
    local rows=self:ResponseItems()
    if #rows==0 then return end
    local at=1
    for i,row in ipairs(rows) do if row.item.id==self.popupItem then at=i end end
    self:SelectResponseItem(rows[(at-1+direction)%#rows+1].item.id)
end

function A:Render()
    -- Roster/login/background events do not need hidden Settings and editor
    -- windows. Explicit entry points build them on first use; live LC state
    -- still builds immediately so incoming loot/responses remain functional.
    if self.nrtBuildingUI then return false end
    if not self.ui and not self.state then return end
    if self:BuildUI()==false then return false end
    local u, s = self.ui, self.state
    if self:WindowBodyVisible(u.main) then self:EnsureVotingLayout() end
    if self.confirmationContext and not self:ConfirmationContextValid(self.confirmationContext) then self:CloseConfirmation() end
    self:RenderLauncher()
    if self.endSessionContext and (not s or s.id~=self.endSessionContext or not self:IsLeader()) then self:CloseEndSession() end
    if self.councilLootPromptContext and (not s or s.id~=self.councilLootPromptContext.sid or not self:IsMaster() or s.masterBlocked) then self:CloseCouncilLootPrompt() end
    self.noteDrafts=self.noteDrafts or {}
    if self.activeCacheSID~=(s and s.id) or self.activeCacheRevision~=self.rev then self:PruneActiveCaches() end
    local previousSession = self.renderSession
    if previousSession ~= (s and s.id) then
        self.selectedItem, self.itemPage, self.candidatePage = 1, 0, 0
        self.selectedCandidate, self.popupItem = nil, nil
        self.popupSeen,self.responseReceipts,self.pendingPersonalResponses = {},{},{}
        self.popupPinned,self.responseCardSelected,self.responseEligibilityKey=nil,nil,nil
        self.responseNoteKey,self.responseEditKey=nil,nil
        self.votingRailSelected=nil
        u.responseScroll:SetVerticalScroll(0);u.votingItemRail:SetVerticalScroll(0)
        self.noteDrafts,self.candidateOrders={},{}
    end
    self.renderSession = s and s.id
    self:ApplyVotingAdvance()
    local reviewRole = self:CanViewCouncil()
    if not reviewRole then u.main:Hide();u.voting:Hide() end
    u.responseVoting:SetShown(reviewRole);u.responseVoting:SetEnabled(reviewRole)
    u.status:SetText((self.demo and (self:TestLabel().." | ") or "") .. (s and ("Leader: " .. self:FullDisplayName(s.leader) .. "  |  Master looter: " .. self:FullDisplayName(s.master) .. (s.masterBlocked and " (waiting for game role)" or (s.masterSource == "game" and " (game)" or " (addon)"))) or "No active session. The raid leader starts and configures it."))
    if self.recoveryPending then u.status:SetText("Recovering the loot session. Loot actions are paused.") end
    u.settings:SetEnabled(self:CanConfigureRaid())
    u.readiness:SetEnabled(true)
    u.readiness:SetShown(true)
    if not self:IsLootController() then u.checkWindow:Hide() end
    u.add:SetEnabled(self:IsMaster())
    u.itemInput:SetEnabled(self:IsMaster())
    u.setMaster:SetEnabled(self:RaidMemberPickerEditable("master"))
    u.toggleCouncil:SetEnabled(self:CanConfigureRaid())
    u.selfVotes:SetEnabled(self:CanConfigureRaid())
    self:SetSettingsToggle(u.selfVotes,s and s.selfVotes)
    u.applyResponseTimer:SetEnabled(self:CanConfigureRaid())
    u.responseSeconds:SetEnabled(self:CanConfigureRaid())
    if u.responseSeconds.nrtSettingsDirty~=true and u.responseSeconds:HasFocus() ~= true then u.responseSeconds:SetText(tostring(s and s.responseDuration or NauseRaidToolsDB.responseDuration or self.defaultResponseDuration)) end
    u.saveProfile:SetEnabled(self:CanConfigureRaid() and not self.demo)
    u.loadProfile:SetEnabled(self:CanConfigureRaid() and not self.demo)
    u.deleteProfile:SetEnabled(self:CanConfigureRaid() and not self.demo)
    if self:WindowBodyVisible(u.config) or self:WindowBodyVisible(u.settingsHub) then
    local profiles = {}
    for name in pairs(NauseRaidToolsDB.profiles) do profiles[#profiles + 1] = name end
    table.sort(profiles)
    u.profileList:SetText("Saved profiles: " .. (#profiles > 0 and table.concat(profiles, ", ") or "None") .. "\nApplying a profile updates roles and self-voting. Loot responses are retained.")
    local names = {}
    for name in pairs(self:RaidSettings().council) do names[#names + 1] = name end
    table.sort(names)
    u.councilList:SetText("Council: " .. (#names > 0 and table.concat(self:DisplayNames(names), ", ") or "None assigned") .. "\n\nThe leader and master looter vote only if added to the council.")
    end
    local votingVisible=reviewRole and (self:WindowBodyVisible(u.main) or self:WindowBodyVisible(u.voting))
    if votingVisible then
    local displayItems=self:CouncilDisplayItems()
    if not self:CouncilItemVisible(s and self:ItemByID(self.selectedItem)) then self.selectedItem=displayItems[1] and displayItems[1].id;self.selectedCandidate=nil end
    if s then self.itemPage=math.min(self.itemPage or 0,math.max(0,math.ceil(#displayItems/(self.votingItemRows or 9))-1)) end
    for i, b in ipairs(u.itemButtons) do
        local item = displayItems[i]
        b.itemID=item and item.id
        b:SetShown(item ~= nil)
        if b.voteMark then
            local awarded = item and item.status == "awarded" and item.winner ~= nil
            local own = item and not awarded and self:IsCouncil() and self:VisibleVoting(item).ownBallot
            local voted = own and own.choices and next(own.choices) ~= nil
            if awarded or voted then
                -- The original ready texture is green. Desaturate before tinting yellow.
                b.voteMark:SetDesaturated(not awarded)
                b.voteMark:SetVertexColor(1, awarded and 1 or 0.85, awarded and 1 or 0.12)
            end
            b.voteMark:SetShown(awarded or voted or false)
        end
        if item then
            local name = item.link:match("%[([^%]]+)%]") or "Item"
            b:SetText("")
            if b.icon then b.icon:SetTexture(self:ItemIcon(item)) end
            b:SetBackdropBorderColor(item.id == self.selectedItem and 1 or 0.4, item.id == self.selectedItem and 0.8 or 0.45, 0.35)
            b:SetScript("OnEnter",nil);b:SetScript("OnLeave",nil)
        end
    end
    u.itemPages:Hide();u.itemPrev:Hide();u.itemNext:Hide()
    local reveal
    if self.votingRailSelected~=self.selectedItem then
        for i,entry in ipairs(displayItems) do if entry.id==self.selectedItem then reveal=i;break end end
    end
    self.votingRailSelected=self.selectedItem
    self:SizeLootScroll(u.votingItemRail,u.votingItemChild,#displayItems,43,reveal)
    local item = self.selectedItem and s and self:ItemByID(self.selectedItem)
    if item then local name,r,g,b=self:CollectedLootLabel(item);u.itemTitle:SetText(name);u.itemTitle:SetTextColor(r,g,b)
    else u.itemTitle:SetText(not s and "No active session" or "No loot queued");u.itemTitle:SetTextColor(1,1,1) end
    u.itemIcon:SetTexture(self:ItemIcon(item)); u.itemIcon:SetShown(item ~= nil)
    u.votingItemHover:SetShown(u.votingCompactLayout==true and item~=nil)
    u.itemStatus:SetText(item and ("Status: " .. item.status .. (item.winner and "  |  Winner: " .. self:FullDisplayName(item.winner) or "")) or "")
    u.itemDetails:SetText(item and self:ItemSummary(item) or "")
    local candidates = {}
    local ballotView = item and self:VisibleVoting(item)
    local draft = item and self:VotingDraft(item)
    if item and (self:IsCouncil() or self:IsMaster()) then
        for name, response in pairs(item.responses) do
            local votes = ballotView.totals and (ballotView.totals[name] or 0) or -1
            candidates[#candidates + 1] = {name = name, response = response, votes = votes}
        end
        for name in pairs(item.noResponse or {}) do
            if not item.responses[name] then
                candidates[#candidates + 1] = {name = name, response = {choice = 0, note = self.roster[name] and (item.responseCloseReason == "timer" and "Timed out" or "Closed without a response") or "Left raid"}, votes = ballotView.totals and (ballotView.totals[name] or 0) or -1}
            end
        end
    end
    if item and item.status == "open" and (self:IsCouncil() or self:IsMaster()) then
        for name in pairs(item.responseMembers or {}) do
            if not item.responses[name] and not (item.noResponse or {})[name] then
                candidates[#candidates + 1] = {name = name, response = {choice = 0, note = "Waiting for response"}, votes = ballotView.totals and (ballotView.totals[name] or 0) or -1}
            end
        end
    end
    local orderKey=item and (s.id..":"..item.id..":"..(item.responseRound or 0))
    self.candidateOrders=self.candidateOrders or {}
    local order=orderKey and self.candidateOrders[orderKey]
    if not order then order={next=0};if orderKey then self.candidateOrders[orderKey]=order end end
    table.sort(candidates,function(a,b) return a.name<b.name end)
    for _,c in ipairs(candidates) do if not order[c.name] then order.next=order.next+1;order[c.name]=order.next end end
    table.sort(candidates, function(a, b)
        -- Session response order defines priority; votes never reorder ties.
        local ar,br=self:ResponseRank(a.response.choice,item),self:ResponseRank(b.response.choice,item)
        if ar~=br then return ar<br end
        return order[a.name]<order[b.name]
    end)
    self.candidateCount = #candidates
    u.playerPagePrevious:SetShown(#candidates>(self.votingCandidateRows or 14))
    u.playerPageNext:SetShown(#candidates>(self.votingCandidateRows or 14))
    u.playerPagePrevious:SetEnabled((self.candidatePage or 0)>0)
    u.playerPageNext:SetEnabled(((self.candidatePage or 0)+1)*(self.votingCandidateRows or 14)<#candidates)
    if self.candidateRowsChanged then
        for i,c in ipairs(candidates) do if c.name==self.selectedCandidate then self.candidatePage=math.floor((i-1)/(self.votingCandidateRows or 14));break end end
        self.candidateRowsChanged=nil
    end
    self.candidatePage=math.min(self.candidatePage or 0,math.max(0,math.ceil(#candidates/(self.votingCandidateRows or 14))-1))
    for i, b in ipairs(u.candidates) do
        local c = (i<=(self.votingCandidateRows or 14) and candidates[(self.candidatePage or 0) * (self.votingCandidateRows or 14) + i]) or nil
        b:SetShown(c ~= nil)
        local candidate=c and c.name
        local changed=b.candidate~=candidate
        b.candidate=candidate
        if c and changed then
            -- The table owns all visible row text. SetText can reset a native
            -- button's font styling, exposing the old combined label over cells.
            b:SetText("")
            b:SetScript("OnEnter",nil)
            b:SetScript("OnLeave",nil)
        end
    end
    u.selection:SetText(self.selectedCandidate and ("Selected: " .. self.selectedCandidate) or (#candidates>0 and "Select a candidate to vote or award" or ""))
    self:RenderCandidateHistory()
    local mutable = item and item.status ~= "awarded"
    u.open:SetEnabled(self:IsMaster() and mutable)
    u.open:SetText(item and item.voting~="idle" and "Reroll Item" or "Open Responses")
    u.vote:SetEnabled(self:IsCouncil() and mutable and item.voting == "open" and self.selectedCandidate ~= nil)
    u.votingDesk:SetEnabled(item ~= nil and (self:IsMaster() or self:IsCouncil()))
    u.compareGear:SetEnabled((item and item.responses[self.selectedCandidate or ""] and self:CanViewCouncil()) and true or false)
    u.correctAward:SetShown(self:IsMaster())
    u.correctAward:SetEnabled(self:IsMaster() and item and item.status=="awarded" and #self:CorrectionCandidates(item)>0 and #(item.corrections or {})<10)
    self:RenderVotingStatus()
    self:RenderCouncilTable(item, candidates, draft)
    else
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.hiddenCouncilSkips=(self.networkMetrics.hiddenCouncilSkips or 0)+1
        if self:WindowBodyVisible(u.rules) or self:WindowBodyVisible(u.config) or self:WindowBodyVisible(u.settingsHub) then self:RenderVotingStatus() end
    end
    if self.rerollContext and not self:ReleaseContextValid(self.rerollContext) then self:CloseReroll() end
    if self:WindowBodyVisible(u.correction) then self:RenderCorrection() end
    if self:WindowBodyVisible(u.history) then self:ShowHistory(self.historyFilter,self.historyGuildBank) end
    self:RenderLootWindows()
    self:RenderSettings()

    local rows,hidden=self:ResponseItems()
    self.popupSeen=self.popupSeen or {}
    local available,visible,active,pending,firstOpen,newlyOpened={},{},{},nil,nil,false
    local canShowPopup=self:CanDisplayResponsePopup()
    local restoreItem
    for _,row in ipairs(rows) do
        local it=row.item
        available[#available+1]=it.id;visible[it.id]=it
        local canRespond=self:CanRespondToItem(it)
        if canRespond then
            active[it.id]=true
            firstOpen=firstOpen or it.id
            if self.responsePopupDeferred and not self:PersonalResponse(it) then restoreItem=restoreItem or it.id end
            if not self:PersonalSelection(it) then
                pending=pending or it.id
                if self.popupSeen[it.id]~=it.responseRound then
                    if canShowPopup then newlyOpened=true;self.popupSeen[it.id]=it.responseRound
                    else self.responsePopupDeferred=true end
                end
            end
        end
    end
    local current=visible[self.popupItem or 0]
    local pin=self.popupPinned
    local pinned=current and pin and pin.sid==s.id and pin.item==current.id and pin.round==current.responseRound
    local restorePopup=canShowPopup and restoreItem~=nil
    if canShowPopup then self.responsePopupDeferred=nil end
    if not current or restorePopup or (newlyOpened and not active[current.id])
        or (active[current.id] and self:PersonalSelection(current) and pending and not pinned) then
        local nextItem=(restorePopup and restoreItem) or pending or firstOpen or available[1]
        if nextItem or not current then
            self.popupItem=nextItem
            self.popupPinned=nil
            current=s and self:ItemByID(self.popupItem or 0)
        end
    end
    -- Reopen pending responses after a world transition or when the player can answer again.
    if newlyOpened or restorePopup then
        u.main:Hide();u.voting:Hide();u.lootPanels.timer.window:Hide();u.lootPanels.timer.manage:Hide();u.popup:Show()
    end
    if self:WindowBodyVisible(u.popup) then
        self:MarkResponsePopups(rows)
        local responseHeight=u.popup:GetHeight()
        local painted=self:RefreshResponseCards(rows,hidden)
        if self.responseHoverCard then
            self:ShowResponseItemTooltip(self.responseHoverCard,self.responseHoverOwner,true)
        else
            self:RenderSelectedLootTooltip(u.responseLootPane,self:ResponseTooltipItem())
        end
        if painted or u.popup.nrtTooltipContentHeight~=u.responseLootPane.contentHeight then
            self:ResizeReadableWindow(u.popup,u.popup:GetWidth(),responseHeight)
            if responseHeight~=u.popup:GetHeight() then self:ClampWindowPosition(u.popup) end
        end
    else
        self.responseEligibilityKey=self:ResponseEligibilityKey(rows,hidden)
    end
    for _,frame in ipairs(self.allWindowFrames) do if frame:IsShown() then self:RefreshWindowChrome(frame) end end
    if self.demo and s and #(s.trackedLoot or {})>0 and self:IsMaster() and self.testLootShownSID~=s.id then
        self.testLootShownSID=s.id
        u.main:Hide();u.voting:Hide();u.popup:Hide()
        self:ShowLootWindow("timer")
    end
end

function A:RenderCorrection()
    if not self.ui then return end
    local u, c = self.ui, self.correctionContext
    local item = c and self.state and c.sid == self.state.id and self:ItemByID(c.item)
    local current = item and item.status == "awarded" and item.winner == c.expectedWinner and (item.awardRevision or 1) == c.expectedRevision
    local choices=self:CorrectionDropdownChoices()
    local target=false
    for _,choice in ipairs(choices) do if choice[2]==c.target then target=true;break end end
    local limitReached = item and #(item.corrections or {}) >= 10
    local allowed = current and not limitReached and self:IsMaster() and target
    if item then self:PaintLootItemName(u.correctionItem,item)
    else u.correctionItem.nrtLootQualityKey=nil;u.correctionItem:SetText("Select an awarded item from the loot desk");u.correctionItem:SetTextColor(1,1,1) end
    u.correctionCurrent:SetText(item and ("Current winner: " .. self:FullDisplayName(item.winner) .. " | Award revision: " .. (item.awardRevision or 1)) or "No active award selected")
    u.correctionTargetDropdown:SetText(target and self:FullDisplayName(c.target) or (#choices>0 and "Choose a Replacement" or "No Eligible Replacement"))
    u.correctionTargetDropdown:SetEnabled(#choices>0)
    u.correctionTargetDropdown.dropdownArrow:SetEnabled(#choices>0)
    u.correctionEligibility:SetText(target and self:EligibilityText(item,c.target) or "")
    u.correctReview:SetEnabled(allowed == true)
    u.correctionStatus:SetText(not current and "This award or session changed. Close this window and reopen the correction." or (limitReached and "Up to 10 corrections per item are supported." or (not self:IsMaster() and "Only the current master looter can confirm a correction." or "This updates the award record and preserves its audit trail.\nArrange any item transfer manually.")))
end

function A:RenderVotingClock()
    local u=self.ui
    if not u or not (self:WindowBodyVisible(u.main) or self:WindowBodyVisible(u.voting)) then return end
    self:RenderCouncilTimer()
    local item=self.state and self:ItemByID(self.selectedItem)
    if item then
        local remaining=item.deadline and math.max(0,item.deadline-A.Client:ServerTime())
        local phase="Responses: "..item.status.." | Voting: "..item.voting..(remaining and " | "..remaining.."s left" or "")
        u.itemStatus:SetText(phase..(item.winner and " | Winner: "..self:FullDisplayName(item.winner) or "")
            ..((item.awardRevision or 1)>1 and " | Corrected "..(item.awardRevision-1).." time(s)" or ""))
        if self:WindowBodyVisible(u.voting) then
            local view=self:VisibleVoting(item)
            u.votingStatus:SetText(phase.."\nResults: "..(view.totals and "Visible to you" or "Concealed"))
        end
        if remaining==0 then
            u.vote:SetEnabled(false);u.pickCandidate:SetEnabled(false)
            for _,row in ipairs(u.candidates) do row.pick:SetEnabled(false) end
        end
    end
end

function A:RenderVotingStatus()
    if not self.ui then return end
    if not self:CanViewCouncil() then self.ui.main:Hide();self.ui.voting:Hide() end
    self:RenderCouncilTimer()
    local u, s = self.ui, self.state
    local rules = self:RaidSettings().rules
    local labels = {closed = "After Award", immediate = "Immediately", own = "After Your Vote"}
    local editable = self:CanConfigureRaid() and not self:VotingLocked()
    u.votingRules:SetEnabled(self:IsLeader() and s ~= nil)
    u.selfVotes:SetEnabled(editable)
    u.toggleCouncil:SetEnabled(self:RaidMemberPickerEditable("council"))
    u.loadProfile:SetEnabled(editable and not self.demo)
    for _, control in ipairs({u.ruleLimit, u.ruleVisibility, u.ruleNames}) do control:SetEnabled(editable) end
    u.ruleLimit:SetText(rules.limit .. (rules.limit==1 and " Candidate" or " Candidates"))
    u.ruleVisibility:SetText("Reveal results: " .. labels[rules.visibility])
    u.ruleNames:SetText("Voter identities: " .. (rules.names and "Shown with revealed results" or "Totals Only"))
    local item = self.selectedItem and s and self:ItemByID(self.selectedItem)
    if item then local name,r,g,b=self:CollectedLootLabel(item);u.votingItem:SetText(name);u.votingItem:SetTextColor(r,g,b)
    else u.votingItem:SetText("Select an item in the loot desk");u.votingItem:SetTextColor(1,1,1) end
    local ballotRules = item and item.votingRules or rules
    local open = item and item.voting == "open" and (not item.deadline or A.Client:ServerTime() < item.deadline)
    local view = item and self:VisibleVoting(item)
    local own = view and view.ownBallot
    local canVote = self:IsCouncil() and open
    local selectedRevision = self:CandidateResponseRevision(item,self.selectedCandidate)
    u.votingCandidate:SetText("Candidate: " .. (self.selectedCandidate or "Choose with Previous / Next"))
    if self:WindowBodyVisible(u.voting) then self:RenderEquipment() end
    local pick = canVote and selectedRevision ~= nil and (item.votingSelfVotes or self.selectedCandidate ~= self.me)
    u.vote:SetEnabled(pick)
    local pending=self:PendingCouncilVote(item)
    u.pickCandidate:SetText(pending and "Sending Vote…" or "Vote / Remove Vote for Selected Candidate")
    u.pickCandidate:SetEnabled(pick and not pending)
    local recoveryAction,recoveryLabel=self:VotingRecoveryAction(item)
    u.votingRecovery:SetShown(recoveryAction~=nil)
    if recoveryLabel then u.votingRecovery:SetText(recoveryLabel) end
    self:FitVotingItemHeader()
    if not item then
        u.votingStatus:SetText(""); u.votingProgress:SetText("Results: "..labels[rules.visibility].." | Names: "..(rules.names and "Shown" or "Totals Only")); u.votingOwn:SetText("")
        return
    end
    local progress = (self:IsSoloTest() or self:IsLeader()) and select(3, self:BallotTotals(item)) or item.progress
    progress = progress or {eligible = 0, submitted = 0, abstained = 0}
    local timer = item.deadline and (" | " .. math.max(0, item.deadline - A.Client:ServerTime()) .. "s left") or ""
    local phase = "Responses: " .. item.status .. " | Voting: " .. item.voting .. timer
    u.itemStatus:SetText(phase .. (item.winner and (" | Winner: " .. self:FullDisplayName(item.winner)) or "") .. ((item.awardRevision or 1) > 1 and (" | Corrected " .. (item.awardRevision - 1) .. " time(s)") or ""))
    u.votingStatus:SetText(phase .. "\nResults: " .. (view.totals and "Visible to you" or "Concealed"))
    u.votingProgress:SetText(progress.submitted .. "/" .. progress.eligible .. " council voted | " .. ballotRules.limit .. " candidate(s) per voter")
    local names = {}
    for name in pairs(own and own.choices or {}) do names[#names + 1] = name end
    table.sort(names)
    local state = own and (own.abstain and "Abstained" or "Recorded") or "No vote recorded"
    u.votingOwn:SetText("Your vote: " .. state .. "\nSelection: " .. (#names > 0 and table.concat(names, ", ") or "None") .. "\nClick Vote to choose a player. Click Voted to remove your vote." .. (view.notice and ("\n" .. view.notice) or ""))
end

function A:RenderReadiness()
    self:RenderAddonCheck()
end

function A:ShowReadiness()
    if not self:IsLootController() or self.demo then self:Print("Only the raid leader and master looter can view addon readiness."); return end
    self:BuildUI();self.ui.checkWindow:Show();self:RenderReadiness()
end

function A:ShowHistory(player,guildBank)
    self:BuildUI()
    self:InitStorage()
    if self.ui.archiveCompleted then
        self.ui.archiveCompleted:SetShown(self:IsMaster())
        self.ui.archiveCompleted:SetEnabled(self:IsMaster() and #self:ArchivableItems()>0)
    end
    if type(player) ~= "string" then player = nil end
    guildBank=guildBank==true
    if guildBank then player=nil end
    if self.historyFilter ~= player or self.historyGuildBank ~= guildBank then self.ui.historyScroll:SetVerticalScroll(0) end
    self.historyFilter,self.historyGuildBank = player,guildBank
    local lines = {}
    local records=self:FilterHistoryRecords(player,self.historySearch,guildBank)
    local winnerClasses=self:HistoryWinnerClasses(records)
    self:RenderHistoryDeletion(records,tostring(player)..":"..tostring(guildBank)..":"..tostring(self.historySearch or ""))
    for i, h in ipairs(records) do
        local row=self.ui.historyRows[i]
        if not row then
            local pitch=self.ui.historyRowPitch
            row=CreateFrame("Button",nil,self.ui.historyChild,"BackdropTemplate")
            row:SetPoint("TOPLEFT",0,-(i-1)*pitch);row:SetSize(905,pitch-2)
            self:StylePanel(row)
            row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(30,30);row.icon:SetPoint("TOPLEFT",4,-4)
            row.cells={}
            for j,col in ipairs(self.ui.historyColumns) do
                row.cells[j]=text(row,"",11,col[2],-11,col[3]);row.cells[j]:SetHeight(16);row.cells[j]:SetMaxLines(1);row.cells[j]:SetWordWrap(false)
            end
            row:SetScript("OnEnter",function(r) if r.record and r.record.item then GameTooltip:SetOwner(r,"ANCHOR_RIGHT");GameTooltip:SetHyperlink(r.record.item);GameTooltip:Show() end end)
            local function hideTooltip(r) if GameTooltip:GetOwner()==r then GameTooltip:Hide() end end
            row:SetScript("OnLeave",hideTooltip);row:SetScript("OnHide",hideTooltip)
            row:SetScript("OnClick",function(r) A:ClickHistoryRecord(r.record) end)
            self.ui.historyRows[i]=row
        end
        local values={self:HistoryWinnerText(h,winnerClasses),date("%d/%m/%Y",h.time or 0),date("%H:%M:%S",h.time or 0),h.item or "Unknown item",self:HistoryResponseText(h)}
        row.icon:SetTexture(self:ItemIcon({link=h.item}))
        self:PaintLootItemName(row.cells[1],{link=h.item,quality=h.quality})
        for j,source in ipairs({4,1,5,2,3}) do if j~=1 then row.cells[j]:SetText(values[source]) end end
        self:StyleLootCard(row,false)
        if self.historyDeleteMode and self.historyDeleteSelection[h.key] then
            row:SetBackdropColor(.24,.10,.14,1)
            row:SetBackdropBorderColor(.60,.25,.32,1)
        end
        row.record=h;row:Show()
        lines[#lines+1]=table.concat(values," | ")..(h.timeSource~="award" and " [time observed]" or "")
    end
    for i=#records+1,#self.ui.historyRows do self.ui.historyRows[i]:Hide() end
    self.ui.historyMine:SetText("My Awards");self:SetSelectedButton(self.ui.historyMine,player==self.me)
    self.ui.historyGuildBank:SetText("Guild Bank");self:SetSelectedButton(self.ui.historyGuildBank,guildBank)
    self:SetSelectedButton(self.ui.historyAll,not player and not guildBank)
    if self.RenderHistorySyncUI then self:RenderHistorySyncUI() end
    self.ui.historyScope:SetText((guildBank and "Guild Bank" or player and ("Player: "..self:FullDisplayName(player)) or "All Players").." | "..#records.." recorded awards; latest 500 retained."..(self.historyDeleteMode and (" Delete mode: "..self:HistoryDeleteCount().." selected. Click rows to select.") or " Click a row for audit."))
    self.ui.historyText:SetText(#lines > 0 and table.concat(lines, "\n") or "No local records for this selection. This does not mean the player has never received loot.")
    if not self.ui.historyEmpty then self.ui.historyEmpty=text(self.ui.history,"No recorded awards for this selection.",12,20,-202,890) end
    self.ui.historyEmpty:SetShown(#records==0)
    self.ui.historyRecordCount=#records
    self:LayoutReadableWindow(self.ui.history)
    self.ui.history:Show()
end

A.confirmationDialogs["NAUSERAIDTOOLS_AWARD"] = {
    text="Item: %s\n\nRecipient: %s\n\nConfirming closes voting and records this winner.",
    button1="Award",button2="Cancel",timeout=0,whileDead=true,hideOnEscape=true,
    OnAccept=function(dialog) A:ConfirmAward(dialog.data) end,
}

A.confirmationDialogs["NAUSERAIDTOOLS_CORRECT_AWARD"] = {
    text = "Current winner: %s\nReplacement: %s\n\nThe original award remains in the audit trail. Arrange any item transfer manually.",
    button1 = "Change Winner", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(dialog)
        local p = dialog.data
        if p and A.state and p.sid == A.state.id then A:Act("correctAward", p); A.ui.correction:Hide() end
    end,
}
A.confirmationDialogs["NAUSERAIDTOOLS_DELIVERY"] = {
    text = "%s\n\n%s", button1 = "Confirm", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(dialog)
        local p = dialog.data
        if p and A.state and p.sid == A.state.id then A:Act(p.op, p) end
    end,
}

A.confirmationDialogs["NAUSERAIDTOOLS_RESUME"] = {
    text = "Resume your saved loot session in this raid?\n\nLoot, responses and votes will be restored from WoW's last saved checkpoint. Absent council members are removed.",
    button1 = "Resume", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function() A:ResumeSession() end,
}
A.confirmationDialogs["NAUSERAIDTOOLS_RESET_BALLOT"] = {
    text = "Clear votes and pause voting for %s?\n\nUse Resume Voting to open a new ballot. Players keep their loot responses.",
    button1 = "Reset Ballot", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(dialog)
        local p = dialog.data
        if p and A.state and p.sid == A.state.id then A:Act("resetVoting", p) end
    end,
}
A.confirmationDialogs["NAUSERAIDTOOLS_SAVE_PROFILE"] = {
    text = "Overwrite saved profile %s with the current raid setup?", button1 = "Overwrite", button2 = "Cancel",
    timeout = 0, whileDead = true, hideOnEscape = true, OnAccept = function(dialog) A:SaveProfile(dialog.data) end,
}
A.confirmationDialogs["NAUSERAIDTOOLS_LOAD_PROFILE"] = {
    text = "Apply profile %s?\n\nMaster looter, council and self-voting settings will be replaced. Votes that are no longer allowed will be removed.", button1 = "Apply", button2 = "Cancel",
    timeout = 0, whileDead = true, hideOnEscape = true, OnAccept = function(dialog) A:LoadProfile(dialog.data) end,
}
A.confirmationDialogs["NAUSERAIDTOOLS_DELETE_PROFILE"] = {
    text = "Delete saved profile %s?", button1 = "Delete", button2 = "Cancel", timeout = 0, whileDead = true, hideOnEscape = true,
    OnAccept = function(dialog) A:DeleteProfile(dialog.data) end,
}

SLASH_NAUSERAIDTOOLS1 = "/nrt"
SlashCmdList["NAUSERAIDTOOLS"] = function(input)
    local command = (input or ""):lower():match("^%s*(.-)%s*$")
    if command == "" then A:ShowLauncher()
    elseif command == "settings" then A:ShowSettings()
    elseif command == "tiergoals" or command == "testtier" then A:ShowTierGoals()
    elseif command == "assignments" then A:ShowMyAssignments(false)
    elseif command == "raidcheck" then A:ShowRaidChecks()
    elseif command == "responses" then A:ShowResponses()
    elseif command == "loot" then A:ShowLootWindow("timer")
    elseif command == "timer" then A:ShowLootTimers()
    elseif command == "softres" then
        local sr=A.SoftRes or NauseSoftReserve
        if sr then local ok,why=sr:Show();if why then sr:Print(why) end;return ok end
    elseif command == "history" then A:ShowHistory()
    elseif command == "version" then A:StartVersionCheck(true)
    elseif command == "diag" or command == "diagnostics" then A:ShowDiagnostics()
    elseif command == "profile start" then A:StartDiagnostics()
    elseif command == "profile stop" then A:StopDiagnostics()
    elseif command == "help" then
        A:Print("/nrt — main menu; /nrt settings; /nrt assignments — My Assignments; /nrt raidcheck; /nrt responses.")
        A:Print("/nrt loot; /nrt timer; /nrt softres; /nrt history; /nrt version; /nrt tiergoals; /nrt help.")
        A:Print("/nrt diag; /nrt profile start; /nrt profile stop. Tests in Settings > Advanced; recovery in Settings > Session.")
    else A:Print("Unknown command. Use /nrt help for the available shortcuts.")
    end
end

function A:ReviewEndSession()
    if not self.state or not self:IsLeader() then return false end
    self:BuildUI();self.endSessionContext=self.state.id
    self.ui.endSession:ClearAllPoints();self.ui.endSession:SetPoint("CENTER",self.ui.settingsHub,"CENTER",0,0)
    self.ui.endSession:Show();self:FocusWindow(self.ui.endSession)
    return true
end
function A:CloseEndSession()
    self.endSessionContext=nil
    if self.ui and self.ui.endSession then self.ui.endSession:Hide() end
end
function A:ConfirmEndSession()
    local sid=self.endSessionContext;self:CloseEndSession()
    if not sid or not self.state or self.state.id~=sid or not self:IsLeader() then return false end
    self:Act("end");return true
end

local confirmationTitles={
    AWARD="Confirm Award",CORRECT_AWARD="Correct Award",DELIVERY="Confirm Delivery",
    RESUME="Resume Saved Session",RESET_BALLOT="Reset Voting",SAVE_PROFILE="Overwrite Profile",
    LOAD_PROFILE="Apply Profile",DELETE_PROFILE="Delete Profile",ARCHIVE="Archive Completed Loot",
    TRADE_ITEMS="Add Trade Items",DELETE_RESPONSE="Delete Response",RESET_RESPONSES="Restore Responses",
}
function A:BuildConfirmationUI(u,window,text,button)
    u.confirmation=window("NauseRaidToolsConfirmation","Confirm",540,240,true)
    local f=u.confirmation;f:SetFrameStrata("FULLSCREEN_DIALOG")
    local scroll=A:CreateScrollFrame(f)
    scroll:SetPoint("TOPLEFT",20,-54);scroll:SetSize(480,120)
    local child=CreateFrame("Frame",nil,scroll);child:SetSize(460,120);scroll:SetScrollChild(child)
    u.confirmationScroll,u.confirmationChild=scroll,child
    u.confirmationBody=text(child,"",13,0,0,460);u.confirmationBody:SetJustifyV("TOP")
    u.confirmationAccept=button(f,"Confirm",20,-194,240,function() A:AcceptConfirmation() end)
    u.confirmationCancel=button(f,"Cancel",280,-194,240,function() A:CloseConfirmation() end)
    u.confirmationRule=f:CreateTexture(nil,"ARTWORK")
    u.confirmationRule:SetPoint("BOTTOMLEFT",20,53);u.confirmationRule:SetPoint("BOTTOMRIGHT",-20,53)
    u.confirmationRule:SetHeight(1);u.confirmationRule:SetColorTexture(.26,.28,.31,1);u.confirmationRule:Hide()
    f.closeButton:SetScript("OnClick",function() A:CloseConfirmation() end)
    -- Preserve the window layer hook that removes the owner's dim overlay.
    f:HookScript("OnHide",function(dialog)
        if A.confirmationContext then A.confirmationContext.data=nil end
        A.confirmationContext=nil
        dialog.nrtDialogOwner=nil
    end)
    f:SetScript("OnUpdate",function()
        if A.confirmationContext and not A:ConfirmationContextValid(A.confirmationContext) then A:CloseConfirmation() end
        if A.confirmationContext and A.confirmationContext.votingOwner then A:FitVotingDialog(f) end
    end)
end
function A:ConfirmationContextValid(context)
    if not context or context.sid~=(self.state and self.state.id or false) then return false end
    if context.expires and self.Client:Uptime()>=context.expires then return false end
    local data=context.data
    if type(data)=="table" and data.item and context.rounds[data.item] then
        local item=self:ItemByID(data.item);local before=context.rounds[data.item]
        if not item or item.round~=before[1] or item.responseRound~=before[2] then return false end
    end
    return true
end
function A:ShowConfirmation(kind,first,second,title)
    local definition=self.confirmationDialogs[kind]
    if not definition then return end
    self:BuildUI()
    local ok,message=pcall(string.format,definition.text,first or "",second or "")
    if not ok then return end
    if self.confirmationContext then self.confirmationContext.data=nil end
    local context={kind=kind,sid=self.state and self.state.id or false,rounds={}}
    for _,item in ipairs(self.state and self.state.items or {}) do context.rounds[item.id]={item.round,item.responseRound} end
    if definition.timeout and definition.timeout>0 then context.expires=self.Client:Uptime()+definition.timeout end
    self.confirmationContext=context
    local u=self.ui;local short=kind:gsub("^NAUSERAIDTOOLS_","")
    local delivery=short=="DELIVERY"
    u.confirmation.title:SetText(title or confirmationTitles[short] or "Confirm")
    u.confirmationBody:SetText(message)
    local height=u.confirmationBody:GetStringHeight()
    if type(height)~="number" or height~=height then height=100 end
    height=math.max(90,math.min(height,390))
    u.confirmationChild:SetHeight(math.max(height,u.confirmationBody:GetStringHeight()))
    u.confirmationScroll:SetHeight(height);u.confirmationScroll:SetVerticalScroll(0)
    u.confirmation:SetHeight(height+116)
    u.confirmationAccept:ClearAllPoints();u.confirmationAccept:SetPoint("TOPLEFT",delivery and 405 or 20,-height-74)
    u.confirmationCancel:ClearAllPoints();u.confirmationCancel:SetPoint("TOPLEFT",280,-height-74)
    u.confirmationAccept:SetWidth(delivery and 115 or 240)
    u.confirmationCancel:SetWidth(delivery and 115 or 240)
    self:StyleActionButton(u.confirmationAccept,delivery and "primary")
    u.confirmationRule:SetShown(delivery)
    u.confirmationAccept:SetText(definition.button1 or "Confirm")
    u.confirmationCancel:SetText(definition.button2 or "Cancel")
    local owner=(short=="AWARD" or short=="CORRECT_AWARD" or short=="RESET_BALLOT") and u.votingSurface or u.settingsHub
    if delivery then
        local panel=u.lootPanels.timer
        owner=panel.manage:IsShown() and panel.manage or panel.window
    end
    context.votingOwner=owner==u.votingSurface and owner:IsShown()
    if not owner:IsShown() then owner=UIParent end
    u.confirmation:ClearAllPoints();u.confirmation:SetPoint("CENTER",owner,"CENTER",0,0)
    u.confirmation:SetScale(self:WindowScale(u.confirmation,owner:GetEffectiveScale()/UIParent:GetEffectiveScale()))
    if context.votingOwner then self:FitVotingDialog(u.confirmation) end
    local modalOwner=owner
    if short=="CORRECT_AWARD" and u.correction:IsShown() then modalOwner=u.correction
    elseif short=="ARCHIVE" and u.history:IsShown() then modalOwner=u.history
    end
    u.confirmation.nrtDialogOwner=modalOwner
    u.confirmation:Show();self:FocusWindow(u.confirmation)
    return context
end
function A:CloseConfirmation()
    if self.confirmationContext then self.confirmationContext.data=nil end
    self.confirmationContext=nil
    if self.ui and self.ui.confirmation then self.ui.confirmation:Hide() end
end
function A:AcceptConfirmation()
    local context=self.confirmationContext
    if not self.ui or not self.ui.confirmation:IsShown() or not self:ConfirmationContextValid(context) then self:CloseConfirmation();return false end
    local definition=self.confirmationDialogs[context.kind]
    local data=self.Copy(context.data)
    self:CloseConfirmation()
    if definition and definition.OnAccept then definition.OnAccept({data=data});return true end
    return false
end
