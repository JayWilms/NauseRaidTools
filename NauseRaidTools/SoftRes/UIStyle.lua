local _, namespace = ...
local S = namespace.SoftRes or namespace
local A=S.base
-- Shared NRT surfaces, typography, scrollbars and window chrome.
local function button(parent)
    local b=CreateFrame("Button",nil,parent,"BackdropTemplate")
    A:StylePanel(b);b:SetBackdropColor(.12,.13,.15,1)
    local t=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
    t:SetPoint("LEFT",5,0);t:SetPoint("RIGHT",-5,0);t:SetJustifyH("CENTER");t:SetMaxLines(1)
    b:SetFontString(t);b:SetNormalFontObject("GameFontHighlightSmall");b:SetHighlightFontObject("GameFontHighlightSmall");b:SetDisabledFontObject("GameFontDisableSmall")
    b:SetHighlightTexture("Interface/Buttons/WHITE8X8","ADD");b:GetHighlightTexture():SetVertexColor(.75,.56,.27,.19)
    b:SetPushedTexture("Interface/Buttons/WHITE8X8");b:GetPushedTexture():SetVertexColor(.02,.025,.03,.6)
    if A.DecorateMetalButton then A:DecorateMetalButton(b) end
    if A.TrackAddonText then A:TrackAddonText(t);A:TrackAddonButton(b) end
    return b
end
function S:CreateUIFrame(kind,name,parent,template)
    local function tracked(object)
        if parent and type(parent.srManagerObjects)=="table" then parent.srManagerObjects[#parent.srManagerObjects+1]=object end
        return object
    end
    if kind=="ScrollFrame" and template=="UIPanelScrollFrameTemplate" then return tracked(A:CreateScrollFrame(parent)) end
    if kind=="Button" and template=="UIPanelButtonTemplate" then return tracked(button(parent)) end
    if kind=="EditBox" and template=="InputBoxTemplate" then
        local e=CreateFrame(kind,name,parent,"BackdropTemplate");A:StylePanel(e);e:SetBackdropColor(.025,.028,.035,1)
        e:SetFontObject("ChatFontNormal");e:SetTextColor(.90,.91,.93);e:SetTextInsets(8,8,0,0);if A.TrackAddonText then A:TrackAddonText(e) end;return tracked(e)
    end
    if template~="BasicFrameTemplateWithInset" then return tracked(CreateFrame(kind,name,parent,template)) end
    local f=CreateFrame(kind,name,parent,"BackdropTemplate");f.nrtMetalWindow=true;A:StylePanel(f)
    f.title=f:CreateFontString(nil,"OVERLAY","GameFontNormal");f.title:SetTextColor(1,.82,0);f.TitleText=f.title
    f.closeButton=button(f);f.closeButton:SetSize(22,22);f.closeButton:SetPoint("TOPRIGHT",-6,-6)
    f.closeButton:SetScript("OnClick",function() f:Hide() end);A:StyleCrossButton(f.closeButton)
    local identity=name or ("NauseSRTransient"..tostring(f))
    A.allWindowFrames=A.allWindowFrames or {};table.insert(A.allWindowFrames,f)
    if name then
        A.windowFrames=A.windowFrames or {};table.insert(A.windowFrames,{frame=f,name=identity})
    end
    A:InstallWindowChrome(f,identity,function(p,text,x,y,w,fn)
        local b=button(p);b:SetSize(w,22);b:SetPoint("TOPLEFT",x,y);b:SetText(text);b:SetScript("OnClick",fn);return b
    end)
    A:RegisterWindowLayers(f)
    local styledSetScript=f.SetScript
    function f:SetScript(event,fn)
        if event=="OnDragStart" then fn=function(frame) A:BeginWindowMove(frame) end
        elseif event=="OnDragStop" then fn=function(frame) A:FinishWindowMove(frame,identity) end end
        return styledSetScript(self,event,fn)
    end
    f:HookScript("OnShow",function()
        if not f.srLayoutRestored then
            f.srLayoutRestored=true
            local saved=A:WindowLayoutStore()[identity]
            if type(saved)=="table" and type(saved.point)=="string" and type(saved.relativePoint)=="string" and type(saved.x)=="number" and type(saved.y)=="number" and saved.x==saved.x and saved.y==saved.y then
                f:ClearAllPoints();f:SetPoint(saved.point,UIParent,saved.relativePoint,saved.x,saved.y)
            end
            A:ClampWindowPosition(f)
        end
        A:LayoutTitleText(f.title,18,f:GetWidth()-104,34)
        f.nrtHeader:SetWidth(f:GetWidth());A:RefreshWindowChrome(f)
    end)
    f:HookScript("OnHide",function()
        A:FinishWindowMove(f,identity);A:SaveWindowLayout(f,identity)
        if f.srManagerReady and f.nrtCollapsed~=true then A:WindowLayoutStore().softResManagerSize={width=f:GetWidth(),height=f:GetHeight()} end
    end)
    -- Native frames start shown. Hide until the caller has set final geometry,
    -- so its first explicit Show runs title/layout restoration at the right size.
    local managerNames={NauseReservationBrowser=true,NausePugSessionSetup=true,NausePugRollTable=true,NausePugAwards=true}
    if managerNames[name] then f.srManagerObjects={};f.srManagerGeometry={} end
    local texture=f.CreateTexture
    function f:CreateTexture(...)
        local region=texture(self,...)
        if self.srManagerObjects then self.srManagerObjects[#self.srManagerObjects+1]=region end
        return region
    end
    local fontString=f.CreateFontString
    function f:CreateFontString(...)
        local text=fontString(self,...);text:SetTextColor(.90,.91,.93);if self.srManagerObjects then self.srManagerObjects[#self.srManagerObjects+1]=text end;return text
    end
    f:HookScript("OnSizeChanged",function() if f.srManagerReady then S:LayoutManagerWindow(f) end end)
    f:Hide()
    return f
end
function S:ShowConfirmation(kind,...)
    local definition=StaticPopupDialogs[kind] or A.confirmationDialogs[kind]
    if not definition then return end
    A.confirmationDialogs[kind]=definition
    local dialog=A:ShowConfirmation(kind,...)
    if dialog and kind=="NAUSE_SR_END_RUN" then dialog.data={sid=self.session and self.session.id} end
    if dialog and A.ui and A.ui.confirmation then
        local owner=self.leaderRollUI and self.leaderRollUI:IsShown() and self.leaderRollUI
            or self.sessionSetup and self.sessionSetup:IsShown() and self.sessionSetup
        if owner then
            A.ui.confirmation.nrtDialogOwner=owner;A.ui.confirmation:ClearAllPoints();A.ui.confirmation:SetPoint("CENTER",owner,"CENTER",0,0);A:FocusWindow(A.ui.confirmation)
        end
    end
    return dialog
end

-- Keep text and icons at their native size; give extra room to the lists.
function S:LayoutManagerWindow(f)
    if not f or type(f.srManagerObjects)~="table" or f.srManagerLayingOut then return end
    f.srManagerLayingOut=true;f.srManagerReady=true
    local width,height=f:GetWidth(),f:GetHeight()
    local ratio=(width-40)/810
    local correction=f.srPage=="Awards" and f.correctionsOpen and 100 or 0
    local dy=height-650-correction
    local top=f.srPage=="Reservations" and 202 or f.srPage=="Overview" and 302 or f.srPage=="Rolls" and 266 or 184
    local bottom=f.srPage=="Reservations" and 474 or f.srPage=="Overview" and 538 or f.srPage=="Rolls" and 495 or 444
    for _,object in ipairs(f.srManagerObjects) do
        local g=f.srManagerGeometry[object]
        if not g then
            local point,relative,relativePoint,x,y=object:GetPoint()
            local w,h=object:GetWidth(),object:GetHeight()
            if point=="TOPLEFT" and (relative==f or relative==nil) and (relativePoint=="TOPLEFT" or relativePoint==nil) and type(x)=="number" and type(y)=="number" and type(w)=="number" and type(h)=="number" then
                g={x=x,y=-y,w=w,h=h};f.srManagerGeometry[object]=g
            end
        end
        if g then
            local x=20+(g.x-20)*ratio;local y=g.y+(g.y>=bottom and dy or 0)
            local w=g.w<=40 and g.w or math.max(1,g.w*ratio)
            local h=g.h
            if object==f.scroll or object==f.itemsScroll or object==f.navigationScroll then h=math.max(80,g.h+dy) end
            object:ClearAllPoints();object:SetPoint("TOPLEFT",x,-y);object:SetSize(w,h)
        end
    end
    local function at(object,x,y,w,h)
        object:ClearAllPoints();object:SetPoint("TOPLEFT",x,-y);if w then object:SetWidth(w) end;if h then object:SetHeight(h) end
    end
    if f.scroll then at(f.scroll,20,top,width-62,math.max(80,bottom-top+dy)) end
    if f.srPage=="Reservations" then
        local rowWidth=width-272
        at(f.search,20,179,190,26);at(f.navigationScroll,20,216,168,math.max(80,257+dy))
        at(f.itemsScroll,230,202,rowWidth,math.max(80,272+dy));f.itemsContent:SetWidth(rowWidth)
        at(f.listTitle,230,178,math.max(60,rowWidth-260))
        at(f.refreshItems,width-174,174,130,26);at(f.countHeader,width-287,178,58);f.countHeader:SetJustifyH("CENTER")
        for _,row in ipairs(f.rows) do
            row:SetWidth(rowWidth);row.name:SetWidth(rowWidth-322);row.source:SetWidth(rowWidth-322);row.info:SetWidth(rowWidth-276)
            at(row.favourite,rowWidth-270,7,26,26)
            at(row.count,rowWidth-235,12,38);at(row.add,rowWidth-192,7,100,26);at(row.remove,rowWidth-84,7,82,26)
        end
        at(f.empty,250,math.max(top+30,top+(f.itemsScroll:GetHeight()-75)/2),math.max(60,width-300),75)
    elseif f.srPage=="Overview" then
        if self.LayoutRosterTable then self:LayoutRosterTable(f) end
    elseif f.srPage=="Rolls" then
        local rowWidth=width-62;f.content:SetWidth(rowWidth)
        local extra=(rowWidth-788)/2;local xs={0,260+extra,325+extra,390+extra,460+extra};local ws={250+extra,60,60,65,320+extra}
        for _,row in ipairs(f.rows) do
            row.frame:SetWidth(rowWidth)
            for i,label in ipairs(row) do at(label,xs[i],4,ws[i]) end
        end
        for i,label in ipairs(f.columnHeaders) do at(label,20+xs[i],244,ws[i]) end
    elseif f.srPage=="Awards" then
        local rowWidth=width-62;f.content:SetWidth(rowWidth)
        local extra=rowWidth-788;local xs={42,282+extra,437+extra,539+extra,659+extra};local ws={math.max(120,230+extra),145,92,110,120}
        for _,row in ipairs(f.rows) do
            row:SetWidth(rowWidth)
            for i,label in ipairs({row.item,row.winner,row.result,row.holder,row.status}) do at(label,xs[i],11,ws[i]) end
        end
        for i,label in ipairs(f.columnHeaders) do at(label,20+xs[i],160,ws[i]) end
    end
    self:RefreshManagerNavigation()
    f.srManagerLayingOut=nil
    if A.RefreshScrollChrome then
        for _,scroll in ipairs(f.srPage=="Reservations" and {f.itemsScroll,f.navigationScroll} or {f.scroll}) do A:RefreshScrollChrome(scroll) end
    end
end
