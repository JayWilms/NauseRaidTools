local _,A=...
local colors={Present={.35,.85,.55},Missing={1,.32,.25},Unknown={.65,.68,.72},["Not required"]={.40,.43,.48}}
local readyTextures={Ready="Interface/RaidFrame/ReadyCheck-Ready",["Not ready"]="Interface/RaidFrame/ReadyCheck-NotReady",["No reply"]="Interface/RaidFrame/ReadyCheck-Waiting",Waiting="Interface/RaidFrame/ReadyCheck-Waiting",["Not checked"]="Interface/RaidFrame/ReadyCheck-Waiting"}
local function set(label,value,state)
    label:SetText(value);local c=colors[state] or colors.Unknown;label:SetTextColor(c[1],c[2],c[3])
end
local function tooltip(frame,title,lines)
    if not GameTooltip then return end
    GameTooltip:SetOwner(frame,"ANCHOR_RIGHT");GameTooltip:SetText(title)
    for _,line in ipairs(lines or {}) do GameTooltip:AddLine(line,.85,.87,.90,true) end
    GameTooltip:Show()
end
local function hideTip() if GameTooltip then GameTooltip:Hide() end end
function A:RaidCheckRemainingText(detail)
    local expires=detail and detail.expires
    if type(expires)~="number" or expires<=0 then return "" end
    local seconds=math.max(0,expires-self.Client:Uptime())
    if seconds<60 then return "<1m" end
    if seconds>=3600 then return math.floor(seconds/3600).."h "..math.floor(seconds%3600/60).."m" end
    return math.floor(seconds/60).."m"
end
local function finite(value) return type(value)=="number" and value==value and math.abs(value)<1000000 end
function A:RaidCheckHeightBounds(frame)
    local _,top=self:WindowTopLeft(frame)
    local maximum=math.max(244,math.min(1100,UIParent:GetHeight()-math.max(0,top)-16))
    return math.min(270,maximum),maximum
end
function A:SetRaidCheckHeight(height)
    local f=self.ui and self.ui.raidChecks;if not f then return false end
    local store=self:WindowLayoutStore()
    if height==nil then store.raidCheckHeight=nil
    elseif finite(height) then
        local minimum,maximum=self:RaidCheckHeightBounds(f)
        store.raidCheckHeight=math.max(minimum,math.min(maximum,height))
    else return false end
    self:RenderRaidChecks();return true
end
function A:InstallRaidCheckResize(f)
    f.nrtRaidCheckVertical=true
    local grip=CreateFrame("Button",nil,f);f.resizeGrip=grip
    grip:SetSize(80,12);grip:SetPoint("BOTTOM",0,2)
    local level=f:GetFrameLevel();if type(level)=="number" then grip:SetFrameLevel(level+20) end
    for index=1,3 do local line=grip:CreateTexture(nil,"ARTWORK");line:SetColorTexture(.55,.57,.61,1);line:SetSize(32-index*6,1);line:SetPoint("TOP",0,-index*3) end
    local resizing
    local function finish()
        if not resizing then return end
        resizing=nil;f.nrtResizing=false;A:ClampWindowPosition(f);A:SaveWindowLayout(f,"NauseRaidToolsRaidChecks")
    end
    grip:SetScript("OnMouseDown",function(_,button)
        if button~="LeftButton" or A:WindowLocked(f) or f.nrtCollapsed==true then return end
        local _,y=GetCursorPosition();if not finite(y) then return end
        local left,top=A:WindowTopLeft(f)
        f:ClearAllPoints();f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",left,-top)
        resizing={y=y,height=f:GetHeight()};f.nrtResizing=true
    end)
    grip:SetScript("OnUpdate",function()
        if not resizing then return end
        if A:WindowLocked(f) or f.nrtCollapsed==true or (IsMouseButtonDown and not IsMouseButtonDown("LeftButton")) then finish();return end
        local _,y=GetCursorPosition();local scale=f:GetEffectiveScale()
        if not finite(y) or not finite(scale) or scale<=0 then return end
        A:SetRaidCheckHeight(resizing.height+(resizing.y-y)/scale)
    end)
    grip:SetScript("OnMouseUp",finish);grip:HookScript("OnHide",finish);f:HookScript("OnHide",finish)
    grip:SetScript("OnEnter",function() tooltip(grip,"Resize height",{"Drag down to show more players. Auto Height restores the compact size."}) end)
    grip:SetScript("OnLeave",hideTip)
end
local buffPitch,iconPitch,buffStart=26,27,224
local buffColumns={}
for _,definition in ipairs(A.raidCheckDefinitions) do
    if definition.key~="food" and definition.key~="consumable" then buffColumns[#buffColumns+1]=definition end
end
local function consumableWidth(column) return math.max(64,column.slots*iconPitch+(column.key=="consumables" and 38 or 25)) end
local function consumableStart() return buffStart+#buffColumns*buffPitch+12 end
local function expiryBorder(frame,icon)
    local border=frame:CreateTexture(nil,"BACKGROUND")
    border:SetPoint("TOPLEFT",icon,"TOPLEFT",-1,1);border:SetPoint("BOTTOMRIGHT",icon,"BOTTOMRIGHT",1,-1)
    border:SetColorTexture(1,.22,.18,1);border:Hide()
    return border
end
local function expiring(detail)
    return detail and type(detail.expires)=="number" and detail.expires>0 and detail.expires-A.Client:Uptime()<180
end
local function buildConsumableCells(row,text,wheel)
    row.consumableCells={}
    for index,column in ipairs(A.raidConsumableViewColumns) do
        local cell=CreateFrame("Frame",nil,row);row.consumableCells[index]=cell
        cell:SetSize(consumableWidth(column),24)
        cell:EnableMouse(true);cell:EnableMouseWheel(true);cell:SetScript("OnMouseWheel",wheel)
        cell.label=text(cell,"",10,2,-5,cell:GetWidth()-4);cell.label:SetWordWrap(false)
        cell.icons={}
        for slot=1,column.slots do
            local button=CreateFrame("Frame",nil,cell);cell.icons[slot]=button
            button:SetSize(iconPitch,24);button:SetPoint("TOPLEFT",(slot-1)*iconPitch,0)
            button.icon=button:CreateTexture(nil,"ARTWORK");button.icon:SetSize(22,22);button.icon:SetPoint("LEFT",2,0)
            button.expiry=expiryBorder(button,button.icon)
            button.badge=button:CreateTexture(nil,"OVERLAY");button.badge:SetSize(12,12);button.badge:SetPoint("BOTTOMRIGHT",button.icon,"BOTTOMRIGHT",2,-1);button.badge:Hide()
            button:EnableMouse(true);button:EnableMouseWheel(true);button:SetScript("OnMouseWheel",wheel)
            button:SetScript("OnEnter",function()
                if not GameTooltip then return end
                local entry=button.entry;local expected=button.expected
                if not entry and not expected then return end
                local item=entry and entry.item or not entry and expected and expected.item
                local title=entry and entry.name or expected.label
                GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
                if item then
                    local ok=pcall(GameTooltip.SetHyperlink,GameTooltip,"item:"..item)
                    if not ok then GameTooltip:SetText(title) end
                else GameTooltip:SetText(title) end
                if entry then
                    local remaining=A:RaidCheckRemainingText(entry)
                    GameTooltip:AddLine(remaining~="" and remaining.." remaining" or "Duration unavailable",.85,.87,.90)
                    if entry.sources then GameTooltip:AddLine("Shared aura: "..table.concat(entry.sources," / "),.85,.87,.90,true)
                    elseif not entry.item then GameTooltip:AddLine("Exact source item not identified.",.85,.87,.90,true) end
                    if button.alternative then GameTooltip:AddLine("Alternative for "..expected.label.."; may provide only part of the effect.",1,.72,.22,true) end
                else
                    GameTooltip:AddLine(button.unavailable and "Aura data unavailable; not counted as missing." or "No matching active effect detected.",.85,.87,.90,true)
                    GameTooltip:AddLine(button.required and "Required category is missing." or "Optional profile suggestion; not required.",.85,.87,.90,true)
                end
                if button.profile then GameTooltip:AddLine(button.profile,.65,.68,.72,true) end
                GameTooltip:Show()
            end)
            button:SetScript("OnLeave",hideTip)
            button:SetScript("OnHide",function() if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(button) then hideTip() end end)
        end
        cell:SetScript("OnEnter",function()
            local lines={}
            if cell.profile then lines[#lines+1]=cell.profile end
            for _,entry in ipairs(cell.entries or {}) do
                local remaining=A:RaidCheckRemainingText(entry)
                lines[#lines+1]=entry.name..(remaining~="" and (" - "..remaining) or "")
            end
            if cell.unavailable then lines[#lines+1]="Some data unavailable; no missing flag for unreadable buffs." end
            if #lines==0 then lines[1]=cell.label:GetText() or "No detected buffs" end
            if cell.missingCombined then lines[#lines+1]="Neither a flask nor an elixir is detected; at least one is required." end
            if cell.missingFood then lines[#lines+1]="Normal food buff missing; Dragonbreath Chili does not satisfy it." end
            tooltip(cell,column.label,lines)
        end)
        cell:SetScript("OnLeave",hideTip)
        cell:Hide()
    end
end
local function itemIcon(item)
    A.raidCheckItemIcons=A.raidCheckItemIcons or {}
    local icon=A.raidCheckItemIcons[item]
    if not icon then
        local ok,value=A.Client:Call("C_Item.GetItemIconByID",item)
        if ok and value then icon=value;A.raidCheckItemIcons[item]=value end
    end
    return icon
end
local function renderConsumableCell(cell,column,entry)
    local data=entry.consumables or {}
    local displays=entry.consumableView or A:RaidConsumableView(entry.consumableDisplay or A:RaidConsumableDisplay(data,entry.consumableProfile))
    local display=displays[column.key] or {slots={},overflow={}}
    cell.entries={};cell.unavailable=display.unknown
    cell.profile=display.profile and (display.profile.." | "..(entry.consumableProfileSource or "Suggested")) or (entry.consumableProfileSource or "Spec unknown")..": showing detected consumables only"
    local missing=(column.key=="food" and entry.effects.food=="Missing") or (column.key=="consumables" and entry.effects.consumable=="Missing")
    cell.missingCombined=column.key=="consumables" and entry.effects.consumable=="Missing"
    cell.missingFood=column.key=="food" and entry.effects.food=="Missing"
    local unknown=cell.unavailable or (column.key=="food" and entry.effects.food=="Unknown")
    for i,button in ipairs(cell.icons) do
        local position=display.slots[i]
        local active=position and position.active
        local expected=position and position.expected
        button.entry=active;button.expected=expected;button.alternative=position and position.alternative
        button.profile=cell.profile;button.unavailable=unknown;button.required=missing and column.key=="food" and i==1
        button:SetShown(active~=nil or expected~=nil)
        if active or expected then
            local icon
            if active then
                icon=(active.item and itemIcon(active.item)) or active.icon
                cell.entries[#cell.entries+1]=active
            else icon=itemIcon(expected.item) end
            button.icon:SetTexture(icon or "Interface/Icons/INV_Misc_QuestionMark")
            button.icon:SetDesaturated(not active);button.icon:SetAlpha(active and 1 or .43)
            local expiresSoon=active and expiring(active)
            if expiresSoon then button.expiry:SetColorTexture(1,.22,.18,1)
            elseif button.alternative then button.expiry:SetColorTexture(1,.68,.16,1) end
            button.expiry:SetShown(expiresSoon==true or button.alternative==true)
            local showBadge=not active and i==1 and column.key=="food" and entry.effects.food=="Unknown"
            button.badge:SetShown(showBadge==true)
            if showBadge then button.badge:SetTexture(readyTextures.Waiting) end
        end
    end
    local overflow=display.overflow or {}
    for _,active in ipairs(overflow) do cell.entries[#cell.entries+1]=active end
    local empty=#display.slots==0
    local requirementUnknown=column.key=="consumables" and entry.effects.consumable=="Unknown"
    local marker=column.key=="consumables" and (missing and "X" or requirementUnknown and "?" or nil) or nil
    if column.key=="food" and display.slots[1] and display.slots[1].active then
        if missing then marker="Missing" elseif entry.effects.food=="Unknown" then marker="?" end
    end
    local suffix=#overflow>0 or (marker and not empty)
    cell.label:ClearAllPoints();cell.label:SetPoint("TOPLEFT",suffix and #display.slots*iconPitch+1 or 2,-5)
    cell.label:SetWidth(suffix and (column.key=="consumables" and 37 or math.max(24,cell:GetWidth()-#display.slots*iconPitch-1)) or cell:GetWidth()-4)
    cell.label:SetShown(empty or suffix==true)
    if #overflow>0 then
        local warning=false;for _,active in ipairs(overflow) do if expiring(active) then warning=true;break end end
        set(cell.label,(marker and marker.." " or "").."+"..#overflow,(missing or warning) and "Missing" or (requirementUnknown or marker=="?") and "Unknown" or "Present")
    elseif marker and not empty then
        set(cell.label,marker,missing and "Missing" or "Unknown")
    elseif empty then
        set(cell.label,missing and "Missing" or (unknown or requirementUnknown) and "Unknown" or "—",missing and "Missing" or (unknown or requirementUnknown) and "Unknown" or "Not required")
    end
end

function A:BuildRaidChecksUI(u,window,text,button)
    local f=window("NauseRaidToolsRaidChecks","Nause Raid Tools | Raid Check",886,312);u.raidChecks=f
    f.summary=text(f,"",12,14,-45,790);f.summary:SetHeight(24);f.summary:SetTextColor(.90,.80,.59)
    f.scan=button(f,"Refresh",14,-73,90,function() A:ScanRaidChecks() end)
    f.ready=button(f,"Ready Check",112,-73,108,function() A:StartRaidReadyCheck() end)
    f.announce=button(f,"Announce Issues",228,-73,124,function() A:AnnounceRaidCheckIssues() end)
    f.settings=button(f,"Settings",360,-73,82,function() f:Hide();A:ShowRaidCheckRequirements() end)
    f.issues=button(f,"By Issue",450,-73,96,function()
        A.raidCheckView=A.raidCheckView=="issues" and "players" or "issues"
        f.scroll:SetVerticalScroll(0);A:RenderRaidChecks()
    end)
    f.allPlayers=button(f,"All Players",668,-73,96,function() A.raidCheckIssuesOnly=false;f.scroll:SetVerticalScroll(0);A:RenderRaidChecks() end)
    f.filter=button(f,"Issues Only",772,-73,100,function() A.raidCheckIssuesOnly=true;f.scroll:SetVerticalScroll(0);A:RenderRaidChecks() end)
    f.nameHeader=text(f,"Ready / Player",11,14,-114,215)
    f.issueHeader=text(f,"Players",11,244,-114,500);f.issueHeader:Hide()
    f.nameHeader:SetTextColor(.80,.74,.57);f.issueHeader:SetTextColor(.80,.74,.57)
    f.buffsHeader=text(f,"Buffs",11,14+buffStart,-114,#buffColumns*buffPitch)
    f.buffsHeader:SetTextColor(.80,.74,.57)
    f.consumableHeaders={}
    local x=consumableStart()
    for index,column in ipairs(self.raidConsumableViewColumns) do
        local label=text(f,column.label,11,14+x,-114,consumableWidth(column));label:SetTextColor(.80,.74,.57)
        f.consumableHeaders[index]=label;x=x+consumableWidth(column)+8
    end
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",14,-138);f.scroll:SetSize(778,130)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(748,1);f.scroll:SetScrollChild(f.content);f.rows={}
    local function wheel(_,delta)
        local handler=f.scroll:GetScript("OnMouseWheel");if handler then handler(f.scroll,delta) end
    end
    f.buildConsumableCells=function(row) buildConsumableCells(row,text,wheel) end
    for index=1,42 do
        local row=CreateFrame("Frame",nil,f.content,"BackdropTemplate");row:SetSize(748,24);f.rows[index]=row
        A:StylePanel(row)
        row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",wheel)
        row.issueEdge=row:CreateTexture(nil,"ARTWORK")
        row.issueEdge:SetPoint("TOPLEFT",0,-1);row.issueEdge:SetPoint("BOTTOMLEFT",0,1)
        row.issueEdge:SetWidth(2);row.issueEdge:SetColorTexture(.69,.40,.25,1)
        row.classBar=row:CreateTexture(nil,"ARTWORK");row.classBar:SetSize(2,22);row.classBar:SetPoint("LEFT",24,0)
        row.ready=CreateFrame("Frame",nil,row);row.ready:SetSize(22,24);row.ready:SetPoint("TOPLEFT",0,-1);row.ready:EnableMouse(true)
        row.ready.icon=row.ready:CreateTexture(nil,"ARTWORK");row.ready.icon:SetAllPoints()
        row.ready:EnableMouseWheel(true);row.ready:SetScript("OnMouseWheel",wheel)
        row.ready:SetScript("OnEnter",function() tooltip(row.ready,row.playerName or "Ready status",{row.readyStatus or "Not checked"}) end)
        row.ready:SetScript("OnLeave",hideTip)
        row.ready:SetScript("OnHide",function() if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row.ready) then hideTip() end end)
        row.name=text(row,"",11,30,-5,141);row.name:SetHeight(18);row.name:SetMaxLines(1);row.name:SetWordWrap(false)
        row.profileButton=CreateFrame("Button",nil,row)
        row.profileButton:SetPoint("TOPLEFT",28,0);row.profileButton:SetSize(145,24)
        row.profileButton:EnableMouse(true);row.profileButton:RegisterForClicks("RightButtonUp")
        row.profileButton:EnableMouseWheel(true);row.profileButton:SetScript("OnMouseWheel",wheel)
        row.profileButton:SetScript("OnEnter",function()
            if row.profileTarget then tooltip(row.profileButton,row.playerName or "Player",{row.profileText or "Detected only","Right-click to choose a consumable profile."}) end
        end)
        row.profileButton:SetScript("OnLeave",hideTip)
        row.profileButton:SetScript("OnHide",function()
            if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(row.profileButton) then hideTip() end
            if A.ui and A.ui.settingsDropdown and A.ui.settingsDropdown.owner==row.profileButton then A:CloseSettingsDropdown() end
        end)
        row.profileButton:SetScript("OnClick",function()
            local name,class=row.profileTarget,row.profileClass
            if not name or not class then return end
            hideTip()
            A:OpenSettingsDropdown(row.profileButton,A:RaidCheckProfileChoices(name,class),function(key)
                if row.profileTarget==name and row.profileClass==class then A:SetRaidCheckProfileOverride(name,class,key) end
            end,220)
        end)
        row.status=text(row,"",10,173,-5,49);row.status:SetHeight(18)
        row.issue=text(row,"",11,230,-5,505);row.issue:SetHeight(38);row.issue:SetJustifyV("TOP")
        row.cells={}
        for column,definition in ipairs(buffColumns) do
            local cell=CreateFrame("Frame",nil,row);row.cells[column]=cell;cell:SetSize(buffPitch,24);cell:SetPoint("TOPLEFT",buffStart+(column-1)*buffPitch,-1);cell:EnableMouse(true)
            cell:EnableMouseWheel(true);cell:SetScript("OnMouseWheel",wheel)
            cell.icon=cell:CreateTexture(nil,"ARTWORK");cell.icon:SetSize(22,22);cell.icon:SetPoint("TOPLEFT",2,-1);cell.icon:SetTexture(definition.icon)
            cell.expiry=expiryBorder(cell,cell.icon)
            cell.badge=cell:CreateTexture(nil,"OVERLAY");cell.badge:SetSize(12,12);cell.badge:SetPoint("BOTTOMRIGHT",cell.icon,"BOTTOMRIGHT",2,-1)
            cell:SetScript("OnEnter",function()
                local lines={cell.state or "Unknown"}
                if cell.remaining and cell.remaining~="" then lines[#lines+1]=cell.remaining.." remaining" end
                if cell.state=="Unknown" then lines[#lines+1]="Aura data unavailable; this is not reported as missing."
                elseif cell.state=="Not required" then lines[#lines+1]="Check disabled, provider absent, or not required for this class." end
                tooltip(cell,definition.label.." - "..(row.playerName or ""),lines)
            end)
            cell:SetScript("OnLeave",hideTip);cell:SetScript("OnHide",function() if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(cell) then hideTip() end end)
        end
    end
    f.scroll:HookScript("OnVerticalScroll",function()
        local menu=A.ui and A.ui.settingsDropdown
        if menu and menu.owner then for _,row in ipairs(f.rows) do if menu.owner==row.profileButton then A:CloseSettingsDropdown();break end end end
        if not A.renderingRaidChecks then A:RenderRaidChecks() end
    end)
    f.empty=text(f,"",12,24,-155,720)
    f.legend=text(f,"",10,14,-318,620);f.legend:SetHeight(18);f.legend:SetTextColor(.65,.67,.72)
    local footerLine=f:CreateTexture(nil,"ARTWORK")
    footerLine:SetPoint("BOTTOMLEFT",14,42);footerLine:SetPoint("BOTTOMRIGHT",-14,42)
    footerLine:SetHeight(1);footerLine:SetColorTexture(.26,.28,.31,1)
    f.autoHeight=button(f,"Auto Height",546,-310,104,function() A:SetRaidCheckHeight(nil) end)
    f.close=button(f,"Close",660,-310,100,function() f:Hide() end)
    f:SetScript("OnShow",function() A:ScanRaidChecks() end)
    f:SetScript("OnHide",function() hideTip();A:CloseSettingsDropdown() end)
    self:InstallRaidCheckResize(f)
end
function A:RenderRaidChecks()
    local f=self.ui and self.ui.raidChecks;local report=self.raidCheckReport
    if not f or not report or self.renderingRaidChecks or f.nrtCollapsed==true then return end
    self.renderingRaidChecks=true
    local grouped=self.raidCheckView=="issues";local entries={}
    if grouped then
        local groups={};for key,group in pairs(report.groups) do groups[#groups+1]={key=key,group=group} end
        table.sort(groups,function(a,b) return a.group.label<b.group.label end)
        for _,entry in ipairs(groups) do
            for first=1,#entry.group.names,4 do
                local names={};for i=first,math.min(first+3,#entry.group.names) do names[#names+1]=self:FullDisplayName(entry.group.names[i]) end
                entries[#entries+1]={label=entry.group.label,names=table.concat(names,", "),state="Missing"}
            end
        end
        local unknown={};for _,row in ipairs(report.rows) do if row.unknown and row.online~=false and row.dead~=true then unknown[#unknown+1]=row.name end end
        for first=1,#unknown,4 do
            local names={};for i=first,math.min(first+3,#unknown) do names[#names+1]=self:FullDisplayName(unknown[i]) end
            entries[#entries+1]={label="Buff data unavailable",names=table.concat(names,", "),state="Unknown"}
        end
    else for _,row in ipairs(report.rows) do if not self.raidCheckIssuesOnly or row.hasIssue then entries[#entries+1]=row end end end
    local width=886
    if f:GetWidth()~=width then f:SetWidth(width) end
    f.summary:SetWidth(width-28);f.scroll:SetWidth(width-42);f.content:SetWidth(width-42)
    f.legend:SetWidth(width-260)
    local chrome=186
    f.scroll:ClearAllPoints();f.scroll:SetPoint("TOPLEFT",14,-138)
    local stride=grouped and 44 or 28
    local visible=math.max(5,math.min(grouped and 10 or 16,#entries))
    local preferred=self:WindowLayoutStore().raidCheckHeight
    local minimum,maximum=self:RaidCheckHeightBounds(f)
    local height=math.max(minimum,math.min(maximum,finite(preferred) and preferred or chrome+visible*stride))
    if f:GetHeight()~=height then
        local left,top=self:WindowTopLeft(f);f:ClearAllPoints();f:SetPoint("TOPLEFT",UIParent,"TOPLEFT",left,-top);f:SetHeight(height)
    end
    -- Resize the title bar with the final window geometry.
    self:RefreshWindowChrome(f)
    f.scroll:SetHeight(math.max(26,height-chrome));f.legend:ClearAllPoints();f.legend:SetPoint("TOPLEFT",14,-height+29)
    for index,control in ipairs({f.autoHeight,f.close}) do
        control:SetSize(100,26);control:ClearAllPoints()
        control:SetPoint("TOPLEFT",width-234+(index-1)*110,-height+35)
    end
    f.autoHeight:SetEnabled(finite(preferred))
    f.content:SetHeight(math.max(1,#entries*stride))
    local offset=math.max(0,math.min(f.scroll:GetVerticalScroll(),math.max(0,f.content:GetHeight()-f.scroll:GetHeight())))
    if offset~=f.scroll:GetVerticalScroll() then f.scroll:SetVerticalScroll(offset) end
    local first=math.floor(offset/stride)+1
    for index,row in ipairs(f.rows) do
        local entry=entries[first+index-1];row:SetShown(entry~=nil)
        if entry then
            row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(first+index-2)*stride);row:SetHeight(stride-2);row:SetWidth(width-42)
            self:StyleLootCard(row,false)
            row.issueEdge:SetShown(grouped or entry.hasIssue==true)
            row.ready:SetShown(not grouped);row.status:SetShown(not grouped);row.classBar:SetShown(not grouped);row.issue:SetShown(grouped)
            for _,cell in ipairs(row.cells) do cell:SetShown(not grouped) end
            local x=consumableStart()
            if not grouped and not row.consumableCells then f.buildConsumableCells(row) end
            for column,cell in ipairs(row.consumableCells or {}) do
                cell:SetShown(not grouped)
                if not grouped then
                    local definition=self.raidConsumableViewColumns[column]
                    cell:ClearAllPoints();cell:SetPoint("TOPLEFT",x,-1);x=x+cell:GetWidth()+8
                    renderConsumableCell(cell,definition,entry)
                end
            end
            row.name:SetWidth(grouped and 196 or 141)
            row.profileButton:SetShown(not grouped)
            if grouped or row.profileTarget~=entry.name then
                if self.ui.settingsDropdown and self.ui.settingsDropdown.owner==row.profileButton then self:CloseSettingsDropdown() end
            end
            row.profileTarget=not grouped and entry.name or nil;row.profileClass=not grouped and entry.class or nil
            row.profileText=not grouped and ((entry.consumableProfile and entry.consumableProfile.label or "Detected only").." | "..(entry.consumableProfileSource or "Spec unknown")) or nil
            if grouped then
                set(row.name,entry.label,entry.state);row.issue:SetText(entry.names)
            else
                row.playerName=self:DisplayName(entry.name);row.readyStatus=entry.ready
                local c=RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class] or {r=.85,g=.86,b=.89}
                row.classBar:SetColorTexture(c.r,c.g,c.b,.9);row.name:SetText(row.playerName);row.name:SetTextColor(c.r,c.g,c.b)
                local status=entry.online==false and "Offline" or entry.dead==true and "Dead" or entry.online~=true and "Unknown" or ""
                set(row.status,status,status=="Unknown" and "Unknown" or "Missing")
                row.ready.icon:SetTexture(readyTextures[entry.ready] or readyTextures["Not checked"])
                row.ready.icon:SetAlpha(entry.ready=="Not checked" and .35 or 1)
                for column,definition in ipairs(buffColumns) do
                    local cell=row.cells[column];local state=entry.effects[definition.key];cell.state=state
                    cell.remaining=state=="Present" and self:RaidCheckRemainingText(entry.effectTiming and entry.effectTiming[definition.key]) or ""
                    cell.icon:SetDesaturated(state~="Present");cell.icon:SetAlpha(state=="Present" and 1 or state=="Not required" and .38 or .65)
                    cell.badge:SetShown(state=="Missing" or state=="Unknown")
                    cell.badge:SetTexture(state=="Missing" and readyTextures["Not ready"] or readyTextures.Waiting)
                    cell.expiry:SetShown(state=="Present" and expiring(entry.effectTiming and entry.effectTiming[definition.key])==true)
                end
            end
        end
    end
    f.buffsHeader:SetShown(not grouped)
    for _,label in ipairs(f.consumableHeaders) do label:SetShown(not grouped) end
    f.nameHeader:SetText(grouped and "Issue" or "Ready / Player");f.issueHeader:SetShown(grouped)
    f.empty:SetShown(#entries==0);f.empty:SetText("No issues in the current view.")
    local ready=0;for _,row in ipairs(report.rows) do if row.ready=="Ready" then ready=ready+1 end end
    local check=self.raidReadyCheck;local pending=check and not check.finished and self.Client:Uptime()<check.expires
    local missing,unknown=report.missing,report.unknown
    f.summary:SetText(ready.."/"..#report.rows.." ready"..(pending and (" | "..math.ceil(check.expires-self.Client:Uptime()).."s") or "").." | "..report.offline.." offline | "..report.dead.." dead | "..missing.." missing | "..unknown.." unknown")
    f.legend:SetText("Dim: inactive | Amber: alternative | Red: under 3m | X missing | ? unknown | Right-click name: profile")
    f.issues:SetText(grouped and "By Player" or "By Issue")
    f.filter:SetText("Issues Only");f.filter:SetEnabled(not grouped);f.allPlayers:SetEnabled(not grouped)
    self:SetSelectedButton(f.filter,not grouped and self.raidCheckIssuesOnly==true)
    self:SetSelectedButton(f.allPlayers,not grouped and not self.raidCheckIssuesOnly)
    self:SetSelectedButton(f.issues,grouped)
    self:SetControlReason(f.filter,"By Issue already groups the issues. Choose By Player to filter individual players.")
    self:SetControlReason(f.allPlayers,"Choose By Player to see everyone in the group.")
    self:SetControlReason(f.ready,pending and "A ready check is already running." or self.Client:Combat() and "Ready checks are unavailable in combat." or self.demo and "Native ready checks are unavailable during loot tests." or "Requires group leader or assistant permissions and the native ready-check function.")
    self:SetControlReason(f.announce,"Only the group leader or an assistant can announce issues.")
    f.ready:SetEnabled(self:CanControlRaidChecks() and not self.demo and not self.Client:Combat() and not pending and type(self.Client:Get("DoReadyCheck"))=="function")
    f.announce:SetEnabled(self:CanControlRaidChecks());self:RefreshScrollChrome(f.scroll,math.max(0,f.content:GetHeight()-f.scroll:GetHeight()),offset)
    self.renderingRaidChecks=nil
end
local readyCheckAliases={"/RC","/READYCHECK"}
local originalSlashHandlers={}
local importHookInstalled

local function openRaidCheckFromSlash()
    return A:ShowRaidChecks()
end

function A:ReadyCheckSlashCommandsSupported()
    if type(hash_SlashCmdList)~="table" then return false end
    if type(IsSecureCmd)=="function" then
        for _,alias in ipairs(readyCheckAliases) do
            if IsSecureCmd(alias) then return false end
        end
    end
    return true
end

function A:ReadyCheckSlashCommandsEnabled()
    return NauseRaidToolsDB and NauseRaidToolsDB.raidCheckSlashCommands==true or false
end

local function refreshReadyCheckAliases()
    local commands=hash_SlashCmdList
    if type(commands)~="table" then return end
    local enabled=A:ReadyCheckSlashCommandsEnabled() and A:ReadyCheckSlashCommandsSupported()
    for _,alias in ipairs(readyCheckAliases) do
        if enabled then
            if commands[alias]~=openRaidCheckFromSlash then
                originalSlashHandlers[alias]=commands[alias]
                commands[alias]=openRaidCheckFromSlash
            end
        else
            -- Preserve any handler another addon installed after ours.
            if commands[alias]==openRaidCheckFromSlash then commands[alias]=originalSlashHandlers[alias] end
            originalSlashHandlers[alias]=nil
        end
    end
end

local function configureReadyCheckAliases()
    if A:ReadyCheckSlashCommandsEnabled() and A:ReadyCheckSlashCommandsSupported() and not importHookInstalled
        and type(hooksecurefunc)=="function" and type(ChatFrame_ImportAllListsToHash)=="function" then
        -- Importing pending slash registrations can repopulate the alias cache.
        hooksecurefunc("ChatFrame_ImportAllListsToHash",refreshReadyCheckAliases)
        importHookInstalled=true
    end
    refreshReadyCheckAliases()
end

function A:SetReadyCheckSlashCommands(enabled)
    if type(enabled)~="boolean" or (enabled and not self:ReadyCheckSlashCommandsSupported()) then return false end
    self:InitStorage()
    NauseRaidToolsDB.raidCheckSlashCommands=enabled
    configureReadyCheckAliases()
    return true
end

local login=CreateFrame("Frame")
login:RegisterEvent("PLAYER_LOGIN")
login:SetScript("OnEvent",function(frame)
    frame:UnregisterEvent("PLAYER_LOGIN")
    configureReadyCheckAliases()
end)

function A:ShowRaidChecks()
    self:BuildUI()
    local layouts=self:WindowLayoutStore()
    if layouts.raidCheckCompactHeadings~=3 then layouts.raidCheckHeight=nil;layouts.raidCheckCompactHeadings=3 end
    self.ui.raidChecks:Show();self:ScanRaidChecks();self:FocusWindow(self.ui.raidChecks);return true
end
