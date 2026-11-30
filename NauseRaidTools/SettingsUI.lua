local _,A=...
local function move(object,parent,x,y,width,height)
    object:SetParent(parent);object:ClearAllPoints();object:SetPoint("TOPLEFT",x,-y)
    if width then object:SetWidth(width) end
    if height then object:SetHeight(height) end
end
local function positionHeight(self,p)
    if p.object.nrtSettingsHelp==true then
        local large=self.UITextSize and self:UITextSize()=="Large"
        p.object:SetMaxLines(large and 3 or 2)
        if large then return 46 end
    end
    return p.height
end
local pageOrder={"Session","Raid Tools","Loot Configuration","Responses","Council","Alerts","Announcements","Display","Profiles","Advanced"}
local pageDescriptions={["Raid Tools"]="Check group readiness and manage raid assignments.",["Loot Configuration"]="Choose what is collected, who receives automatic assignments and why.",Session="Manage this raid and its pre-raid checks.",Responses="Configure raid choices and personalise your colours.",Council="Assign loot authority and set council voting rules.",Alerts="Control trade-expiry warnings and sounds.",Announcements="Choose which loot events appear in Raid chat.",Display="Personal window layout and opening preferences.",Profiles="Reuse your raid configuration.",Advanced="Check addon versions, session recovery and diagnostics."}
local togglePath="Interface\\AddOns\\NauseRaidTools\\Assets\\"
local function switch(control)
    control:SetSize(76,26);control:SetBackdrop(nil)
    control:GetHighlightTexture():SetAlpha(0);control:GetPushedTexture():SetAlpha(0)
    control.track=control:CreateTexture(nil,"BACKGROUND");control.track:SetSize(40,20);control.track:SetPoint("LEFT",4,0)
    control.track:SetTexture(togglePath.."TogglePill.tga");control.track:SetVertexColor(.055,.06,.07,1)
    control.outline=control:CreateTexture(nil,"ARTWORK");control.outline:SetAllPoints(control.track)
    control.outline:SetTexture(togglePath.."ToggleOutline.tga");control.outline:SetVertexColor(.72,.56,.28,1)
    control.knob=control:CreateTexture(nil,"OVERLAY");control.knob:SetSize(14,14)
    control.knob:SetTexture(togglePath.."ToggleKnob.tga");control.knob:SetPoint("LEFT",7,0)
    local label=control:GetFontString();label:ClearAllPoints();label:SetPoint("LEFT",49,0);label:SetPoint("RIGHT",0,0)
    label:SetJustifyH("RIGHT");label:SetMaxLines(1)
    control.nrtToggle=true
end
local function switchValue(control,on)
    on=on==true
    control.toggleOn=on;control:SetText(on and "On" or "Off")
    control.knob:ClearAllPoints();control.knob:SetPoint("LEFT",on and 27 or 7,0)
    control.knob:SetVertexColor(on and .90 or .75,on and .72 or .59,on and .38 or .29,1)
    local enabled=control:IsEnabled()~=false
    control.track:SetAlpha(enabled and 1 or .45);control.outline:SetAlpha(enabled and 1 or .35)
    control.knob:SetAlpha(enabled and 1 or .4)
    control:GetFontString():SetTextColor(enabled and .78 or .40,enabled and .80 or .42,enabled and .84 or .46)
end
function A:StyleSettingsToggle(control) switch(control) end
function A:SetSettingsToggle(control,on) switchValue(control,on) end
function A:BindSettingsDropdown(control,choices,action,button,width)
    local function toggle() self:OpenSettingsDropdown(control,type(choices)=="function" and choices() or choices,action,width) end
    control:SetScript("OnClick",toggle)
    local arrow=button(control,"",0,0,28,toggle)
    control.dropdownArrow=arrow;arrow:SetBackdropColor(.16,.17,.20,1)
    arrow:ClearAllPoints();arrow:SetPoint("TOPRIGHT",-1,-1);arrow:SetPoint("BOTTOMRIGHT",-1,1);arrow:SetWidth(28)
    self:StyleRailArrow(arrow,1)
    local label=control:GetFontString();label:ClearAllPoints()
    label:SetPoint("LEFT",8,0);label:SetPoint("RIGHT",-36,0);label:SetJustifyH("LEFT");label:SetMaxLines(1)
    local u=self.ui;u.settingsDropdownControls=u.settingsDropdownControls or {}
    u.settingsDropdownControls[#u.settingsDropdownControls+1]=control
end
function A:RaidMemberPickerEditable(role)
    if not self:CanConfigureRaid() then return false end
    local s=self.state
    if role=="master" then
        if s then return not s.masterBlocked end
        return not self.Client:InGroup() or self:IsLeader()
    end
    if role=="council" then return not self:VotingLocked() or (s~=nil and s.groupTest==true) end
    return false
end
function A:RaidMemberChoices(role)
    local names,choices={},{}
    for name in pairs(self.roster or {}) do names[#names+1]=name end
    table.sort(names)
    local council=self:RaidSettings().council
    for _,name in ipairs(names) do
        if role~="council" or not self.state or self.state.master~=name or council[name] then
            choices[#choices+1]={self:FullDisplayName(name)..(role=="council" and council[name] and " (Council)" or ""),name}
        end
    end
    return choices
end
function A:BuildRaidMemberPickers(parent,button,dropdown)
    local u=self.ui
    local function picker(role,field)
        local control=button(parent,"Choose current group member",0,0,250,function() end)
        dropdown(control,function() return A:RaidMemberChoices(role) end,function(name)
            if not A:RaidMemberPickerEditable(role) or not A.roster[name] then return end
            field:SetText(A:FullDisplayName(name));field:ClearFocus()
        end)
        return control
    end
    -- One editable field owns the roster arrow; selection still needs Assign.
    local field=u.masterName
    u.masterMemberPicker=field;field.dropdownRequiresRoster=true
    field:SetTextInsets(8,36,0,0);field:SetMaxLetters(100)
    local placeholder=field:CreateFontString(nil,"OVERLAY","ChatFontNormal")
    placeholder:SetPoint("LEFT",8,0);placeholder:SetPoint("RIGHT",-36,0)
    placeholder:SetJustifyH("LEFT");placeholder:SetMaxLines(1)
    placeholder:SetTextColor(.50,.52,.55)
    placeholder:SetText("Type full name or select a raid member…")
    field.placeholder=placeholder
    field:SetScript("OnTextChanged",function(box) box.placeholder:SetShown(box:GetText()=="") end)
    field:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
    field:SetScript("OnEnter",function(box)
        GameTooltip:SetOwner(box,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Master Looter",1,.8,.4)
        GameTooltip:AddLine("Type a full character name or use the arrow to select a current raid member, then click Assign.",1,1,1,true)
        GameTooltip:Show()
    end)
    field:SetScript("OnLeave",function() GameTooltip:Hide() end)
    field.dropdownArrow=button(field,"",0,0,28,function()
        if not A:RaidMemberPickerEditable("master") then return end
        local choices=A:RaidMemberChoices("master")
        if #choices==0 then A:CloseSettingsDropdown();return end
        A:OpenSettingsDropdown(field,choices,function(name)
            if not A:RaidMemberPickerEditable("master") or not A.roster[name] then return end
            field:SetText(A:FullDisplayName(name));field:ClearFocus()
        end)
    end)
    local arrow=field.dropdownArrow
    arrow:ClearAllPoints();arrow:SetPoint("TOPRIGHT",-1,-1);arrow:SetPoint("BOTTOMRIGHT",-1,1);arrow:SetWidth(28)
    arrow:SetBackdropColor(.16,.17,.20,1);self:StyleRailArrow(arrow,1)
    u.settingsDropdownControls=u.settingsDropdownControls or {}
    u.settingsDropdownControls[#u.settingsDropdownControls+1]=field
    u.councilMemberPicker=picker("council",u.councilName)
end
function A:RefreshRaidMemberPickers()
    local u=self.ui
    if not u or not u.masterMemberPicker then return end
    local choices=self:RaidMemberChoices("master")
    local names={}
    for _,choice in ipairs(choices) do names[#names+1]=choice[2] end
    local key=table.concat(names,"\n")
    local menu=u.settingsDropdown
    if key~=u.raidMemberPickerRoster and menu and
        (menu.owner==u.masterMemberPicker or menu.owner==u.councilMemberPicker or (menu.owner and menu.owner.councilMembershipRow)) then
        self:CloseSettingsDropdown()
    end
    u.raidMemberPickerRoster=key
    local master,council=self:RaidMemberPickerEditable("master"),self:RaidMemberPickerEditable("council")
    u.masterName:SetEnabled(master);u.councilName:SetEnabled(council)
    u.masterMemberPicker:SetEnabled(master)
    u.masterMemberPicker.dropdownArrow:SetEnabled(master and #choices>0)
    u.councilMemberPicker:SetEnabled(council and #choices>0)
end

function A:BuildCouncilMemberRows(parent,button,text,dropdown)
    local u=self.ui
    u.councilRows={}
    for i=1,40 do
        local r={}
        r.memberPicker=button(parent,"Select raid member",0,0,250,function() end)
        r.memberPicker.councilMembershipRow=r
        dropdown(r.memberPicker,function()
            r.menuMember=r.member;r.menuSID=A.state and A.state.id or false
            r.menuRevision=A:RaidConfigurationRevision()
            return A:RaidMemberChoices("council")
        end,function(name)
            if not A:RaidMemberPickerEditable("council") or not A.roster[name]
                or r.menuSID~=(A.state and A.state.id or false)
                or r.menuRevision~=A:RaidConfigurationRevision() or r.menuMember~=r.member then return end
            if name==r.member then return end
            if A:RaidSettings().council[name] or A:IsCouncilMember(name) then A:Print("That player is already on the council.");return end
            if A:Act("council",{target=name,enabled=true,previous=r.member}) then
                u.councilMemberDraft=nil;A:RenderSettings()
            end
        end)
        r.remove=button(parent,"Remove",0,0,90,function()
            if not A:RaidMemberPickerEditable("council") then return end
            A:CloseSettingsDropdown()
            if r.member then A:Act("council",{target=r.member,enabled=false})
            else u.councilMemberDraft=nil;A:RenderSettings() end
        end)
        r.memberPicker:Hide();r.remove:Hide()
        u.councilRows[i]=r
    end
    u.addCouncilMember=button(parent,"+ Add Council Member",0,0,200,function()
        if not A:RaidMemberPickerEditable("council") then return end
        u.councilMemberDraft=true;A:CloseSettingsDropdown();A:RenderSettings()
    end)
    u.councilRowsHelp=text(parent,"Choose a raid member in each row. Changes save immediately; saved members outside the current group remain listed.",11,0,0,600)
    u.councilRowsHelp:SetHeight(38);u.councilRowsHelp:SetMaxLines(2)
end

function A:RenderCouncilMemberRows()
    local u=self.ui
    if not u or not u.councilRows then return end
    local names={}
    for name in pairs(self:RaidSettings().council) do names[#names+1]=name end
    table.sort(names)
    local editable=self:RaidMemberPickerEditable("council")
    local key=table.concat(names,"\n")..":"..tostring(editable)..":"..tostring(self.state and self.state.id)
    if key~=u.councilRowsKey and u.settingsDropdown and u.settingsDropdown.owner
        and u.settingsDropdown.owner.councilMembershipRow then self:CloseSettingsDropdown() end
    u.councilRowsKey=key
    local draft=(#names==0 or u.councilMemberDraft==true) and #names<40
    local count=#names+(draft and 1 or 0)
    local width=u.settingsHub:GetWidth()-260
    local hasRoster=next(self.roster or {})~=nil
    local function at(control,x,y,w,height)
        height=height or 28
        if u.settingsPositions then
            local p=control.nrtCouncilPosition
            if not p then
                p={object=control,parent=u.councilSettingsContent,dynamic=true}
                control.nrtCouncilPosition=p;u.settingsPositions[#u.settingsPositions+1]=p
            end
            p.x,p.y,p.width,p.height,p.active=x,y,w,height,control:IsShown()
        end
        control:ClearAllPoints();control:SetPoint("TOPLEFT",x,-y);control:SetSize(w,height)
    end
    for i,r in ipairs(u.councilRows) do
        local visible=i<=count
        r.member=names[i]
        r.memberPicker:SetShown(visible);r.remove:SetShown(visible)
        if r.memberPicker.nrtCouncilPosition then r.memberPicker.nrtCouncilPosition.active=visible;r.remove.nrtCouncilPosition.active=visible end
        if visible then
            at(r.memberPicker,0,225+(i-1)*44,width-105)
            at(r.remove,width-90,225+(i-1)*44,90)
            r.memberPicker:SetText(r.member and (self:PlayerLabel(r.member)..(not self.roster[r.member] and " (Not in group)" or "")) or "Select raid member")
            r.memberPicker:SetEnabled(editable and hasRoster)
            r.remove:SetEnabled(editable and (r.member~=nil or #names>0))
        end
    end
    local bottom=225+count*44
    at(u.addCouncilMember,0,bottom,200)
    u.addCouncilMember:SetEnabled(editable and hasRoster and not draft and #names<40)
    at(u.councilRowsHelp,0,bottom+42,width,38)
    local delta=bottom+100-680
    for _,p in ipairs(u.councilRulesPositions or {}) do p.y=p.councilBaseY+delta end
    u.councilSettingsContent:SetHeight(1090+delta)
    u.councilRowsShown=count
end

function A:BuildSettingsUI(u,window,text,button,edit)
    local hub=window("NauseRaidToolsSettings","Nause Raid Tools  |  Settings",1000,720)
    u.settingsHub=hub;u.settingsPages={};u.settingsTabs={};u.settingsScrolls={};u.settingsPositions={};u.settingsRows={};u.settingsSections={}
    u.settingsStatus=text(hub,"",11,22,-51,950);u.settingsStatus:SetHeight(16);u.settingsStatus:SetMaxLines(1)
    u.settingsHeading=text(hub,"Session",18,210,-105,700)
    u.settingsDescription=text(hub,"",12,210,-132,700)
    u.settingsHeading:Hide();u.settingsDescription:Hide()
    u.settingsAccess=text(hub,"",11,22,-680,950);u.settingsAccess:SetHeight(16);u.settingsAccess:SetMaxLines(1);u.settingsAccess:Hide()
    local statusBand=hub:CreateTexture(nil,"BACKGROUND");statusBand:SetPoint("TOPLEFT",1,-43);statusBand:SetPoint("TOPRIGHT",-1,-43);statusBand:SetHeight(28);statusBand:SetColorTexture(0.075,0.08,0.095,1)
    for i,name in ipairs(pageOrder) do
        local page=CreateFrame("Frame",nil,hub);page:SetPoint("TOPLEFT",210,-87);page:SetSize(750,608)
        local scroll=A:CreateScrollFrame(page);scroll:SetPoint("TOPLEFT",0,0);scroll:SetSize(730,608)
        local content=CreateFrame("Frame",nil,scroll);content:SetSize(710,600);scroll:SetScrollChild(content)
        scroll:EnableMouseWheel(true);scroll:SetScript("OnMouseWheel",function(f,delta) f:SetVerticalScroll(math.max(0,math.min(f:GetVerticalScrollRange(),f:GetVerticalScroll()-delta*36))) end)
        page.content=content;u.settingsPages[name]=page;u.settingsScrolls[name]=scroll
        local tab=button(hub,name,22,-95-(i-1)*43,158,function() A:SelectSettingsPage(name) end)
        tab:GetFontString():SetJustifyH("LEFT");tab:SetHeight(34)
        tab.accent=tab:CreateTexture(nil,"ARTWORK");tab.accent:SetPoint("TOPLEFT",0,0);tab.accent:SetPoint("BOTTOMLEFT",0,0);tab.accent:SetWidth(4);tab.accent:SetColorTexture(0.78,0.08,0.15,1)
        u.settingsTabs[name]=tab
    end
    -- Decorative branding never captures input or participates in page scrolling.
    u.settingsLogo=hub:CreateTexture(nil,"ARTWORK")
    u.settingsLogo:SetTexture("Interface\\AddOns\\NauseRaidTools\\Assets\\NRTMonogram.tga", "CLAMP", "CLAMP", "LINEAR")
    if u.settingsLogo.SetSnapToPixelGrid then u.settingsLogo:SetSnapToPixelGrid(false) end
    if u.settingsLogo.SetTexelSnappingBias then u.settingsLogo:SetTexelSnappingBias(0) end
    u.settingsLogo:SetSize(158,158);u.settingsLogo:SetPoint("TOPLEFT",22,-400)
    u.settingsSidebarDivider=hub:CreateTexture(nil,"BACKGROUND")
    u.settingsSidebarDivider:SetPoint("TOPLEFT",195,-72);u.settingsSidebarDivider:SetPoint("BOTTOMLEFT",195,18)
    u.settingsSidebarDivider:SetWidth(1);u.settingsSidebarDivider:SetColorTexture(.14,.15,.17,1)
    local function position(object,parent,x,y,width,height)
        object:SetParent(parent)
        u.settingsPositions[#u.settingsPositions+1]={object=object,parent=parent,x=x,y=y,width=width,height=height}
    end
    local function label(parent,value,y)
        local t=text(parent,value,14,0,-y,690);position(t,parent,0,y,function(w) return w end,22);return t
    end
    local function divider(parent,y)
        local line=parent:CreateTexture(nil,"BACKGROUND")
        line:SetColorTexture(.22,.24,.28,.8)
        position(line,parent,0,y,function(w) return w end,1)
        return line
    end
    local function section(parent,value,y)
        local group=A:CreateSettingsSection(parent,value,text,button)
        group.open=true
        group.header:SetScript("OnClick",function()
            A:CloseSettingsDropdown();group.open=not group.open
            u.settingsLayoutKey=nil;A:LayoutSettings()
        end)
        position(group.header,parent,0,y,function(w) return w end,36)
        group.position=u.settingsPositions[#u.settingsPositions];group.position.sectionHeader=true
        group.parent=parent;group.heading=group.title
        u.settingsSections[#u.settingsSections+1]=group
        return group.title
    end
    local function description(parent,value,y)
        local t=text(parent,value,11,0,-y,690);t:SetJustifyV("TOP");position(t,parent,0,y,function(w) return w end,38);return t
    end
    local function row(parent,title,help,y,control,width)
        local titleText=text(parent,title,12,0,-y,450)
        local helpText=text(parent,help,11,0,-y-20,450);helpText:SetTextColor(0.58,0.61,0.66);helpText:SetHeight(30);helpText:SetMaxLines(3);helpText.nrtSettingsHelp=true
        position(titleText,parent,0,y,function(w) return w-220 end,18)
        position(helpText,parent,0,y+20,function(w) return w-220 end,32)
        position(control,parent,function(w) return w-(width or 180) end,y+3,width or 180,26)
    end
    u.settingsDropdownControls=u.settingsDropdownControls or {}
    local function dropdown(control,choices,action)
        A:BindSettingsDropdown(control,choices,action,button)
    end
    self:BuildLootConfigurationUI(u,window,text,button,edit,dropdown,position,section,row,switch)
    local session=u.settingsPages.Session.content
    section(session,"Raid Session",0)
    description(session,"Choose Loot Council or SoftRes. Resume Saved restores your previous Loot Council session.",26)
    u.raidSetupSummary=text(session,"",12,0,-58,690)
    position(u.raidSetupSummary,session,0,58,function(w) return w end,76);u.raidSetupSummary:SetJustifyV("TOP")
    section(session,"Session Takeover",286)
    u.recoveryAssistant=button(session,"No Raid Assistant selected",0,0,210,function() end)
    dropdown(u.recoveryAssistant,function()
        local choices={{"Clear selection",false}}
        for _,choice in ipairs(A:RaidMemberChoices()) do
            if A:IsRaidAssistant(choice[2]) then choices[#choices+1]=choice end
        end
        return choices
    end,function(name) A:Act("recoveryAssistant",{target=name}) end)
    row(session,"Backup Raid Assistant","Receives a private recovery copy for use if the Raid Leader and Master Looter are unavailable.",320,u.recoveryAssistant,210)
    u.takeOverSession=button(session,"Take Over Loot Session",0,0,210,function()
        if A.recoveryFailed then A:RetryRecovery();A:RenderRecoveryPreview()
        else A:TakeOverSession() end
    end)
    u.reviewRecoveredLoot=button(session,"Review Pending Deliveries",0,0,210,function()
        A:ShowLootWindow("timer")
        local loot=A.ui.lootPanels.timer.window
        if loot:IsShown() then A:FocusWindow(loot) end
    end)
    u.takeOverStatus=text(session,"",11,0,-380,450)
    u.takeOverStatus:SetJustifyV("TOP")
    position(u.takeOverStatus,session,0,380,function(w) return w end,88)
    position(u.takeOverSession,session,0,478,210,28)
    position(u.reviewRecoveredLoot,session,220,478,210,28)
    section(session,"Before The Raid",544)
    row(session,"Loot readiness","Review addon replies, loot roles and recovery backups.",578,u.readiness,180)
    session:SetHeight(642)
    u.start:SetText("Loot Council")
    u.start:SetScript("OnClick",function() A:ShowLootCouncilStart() end)
    u.softResStart=button(session,"SoftRes",0,0,180,function()
        local sr=type(NauseSoftReserve)=="table" and NauseSoftReserve
        if not sr then A:Print("SoftRes is unavailable. Check that the complete NauseRaidTools folder is installed.");return end
        if sr.session then sr:Show() else local ok,why=sr:ShowPugSetup();if why then sr:Print(why) end end
    end)
    u.resume:SetText("Resume Saved")
    local help=button(session,"Guild Member Help",0,0,230,function() A:ShowRaidMemberHelp() end)
    for i,control in ipairs({u.start,u.softResStart,u.resume,u.finish}) do
        local column=(i-1)%2
        position(control,session,function(w) return column*(w+10)/2 end,i<=2 and 142 or 182,function(w) return (w-10)/2 end,30)
    end
    position(help,session,0,222,function(w) return w end,28)
    self:BuildLootCouncilStartUI(u,window,text,button,dropdown)
    u.raidMemberHelp=window("NauseRaidToolsMemberHelp","Guild Member Help",600,506,true)
    local helpSections={
        {"Raid Setup","Your Raid Leader configures the session, loot roles and council."},
        {"Your Response Colours","Open Settings > Responses > Your Response Colours to choose your own response colours. These are personal to you."},
        {"Responding To Loot","Responses open when the Master Looter queues loot. Choose your response and add a note if needed. To reopen, type /nrt and click Responses, or use /nrt responses."},
        {"Your Windows","Settings > Display controls your personal window layout. Loot and Timer show tracked items and pending deliveries."},
    }
    for i,entry in ipairs(helpSections) do
        local y=56+(i-1)*96
        local heading=text(u.raidMemberHelp,entry[1],14,24,-y,550)
        heading:SetTextColor(.85,.70,.35)
        local body=text(u.raidMemberHelp,entry[2],12,24,-y-28,550)
        body:SetHeight(60);body:SetJustifyV("TOP");body:SetSpacing(3)
    end
    button(u.raidMemberHelp,"Close",200,-456,200,function() u.raidMemberHelp:Hide() end)
    self:BuildRaidSetupUI(u,window,text,button,edit)
    local raidTools=u.settingsPages["Raid Tools"].content
    section(raidTools,"Auto Invite",0)
    description(raidTools,"Invite players who whisper your keyword. These settings apply to this character and do not require a loot session.",30)
    u.autoInviteToggles={}
    for _,item in ipairs({{"enabled","Enable Auto Invite","Listen for your keyword. Requires group leader or raid assistant permissions.",80},{"guildOnly","Guild members only","Only invite matching members from your loaded guild roster.",220},{"convert","Auto-convert to raid","When five members have joined, convert to raid before sending further invites. Off for dungeon parties.",290}}) do
        local key=item[1]
        local control=button(raidTools,"",0,0,76,function() local settings=A:AutoInviteSettings();A:SetAutoInviteSetting(key,not settings[key]) end)
        switch(control);u.autoInviteToggles[key]=control;row(raidTools,item[2],item[3],item[4],control,76)
    end
    local keyword=CreateFrame("Frame",nil,raidTools);keyword:SetSize(200,26)
    u.autoInviteKeyword=edit(keyword,0,0,114,"");u.autoInviteKeyword.hint:Hide();u.autoInviteKeyword:SetMaxLetters(32)
    local function saveKeyword()
        if A:SetAutoInviteSetting("keyword",u.autoInviteKeyword:GetText()) then u.autoInviteKeyword:ClearFocus();A:SettingsFeedback("Whisper keyword saved.","Raid Tools") end
    end
    u.autoInviteSave=button(keyword,"Save",122,0,78,saveKeyword)
    u.autoInviteKeyword:SetScript("OnEnterPressed",saveKeyword)
    row(raidTools,"Whisper keyword","One word; capitals are ignored. Match the whole message. Default: inv.",150,keyword,200)
    u.autoInviteStatus=description(raidTools,"",360)
    section(raidTools,"Assigned Buff Reminders",430)
    description(raidTools,"A personal reminder for the buffs and groups assigned to you. Hides in combat and refreshes afterwards. Recipients do not need NRT.",460)
    u.buffReminderToggles={}
    for _,item in ipairs({{"enabled","Show rebuff reminders","Show confirmed missing buffs from your whole-raid assignments. Unreadable players are not called missing.",510},{"expiring","Warn before expiry","Also remind you when an assigned buff has less than one minute remaining.",580}}) do
        local key=item[1]
        local control=button(raidTools,"",0,0,76,function() local settings=A:BuffReminderSettings();A:SetBuffReminderSetting(key,not settings[key]) end)
        switch(control);u.buffReminderToggles[key]=control;row(raidTools,item[2],item[3],item[4],control,76)
    end
    section(raidTools,"Raid Readiness",720)
    description(raidTools,"Review ready replies, offline/dead players, core buffs and consumables. No loot session or member addon is required.",750)
    local openRaidCheck=button(raidTools,"Open Raid Check",0,0,220,function() A:ShowRaidChecks() end)
    position(openRaidCheck,raidTools,0,806,220,30)
    local assignments=button(raidTools,"Assignments",230,0,220,function() A:ShowAssignments() end)
    u.openAssignments=assignments
    position(assignments,raidTools,230,806,220,30)
    u.raidCheckOptionToggles={}
    for index,definition in ipairs(self.raidCheckDefinitions) do
        local key=definition.key
        local control=button(raidTools,"",0,0,76,function() A:SetRaidCheckSetting(key,not A:RaidCheckSettings()[key]) end)
        switch(control);u.raidCheckOptionToggles[key]=control
        local help=definition.provider and "Check when its provider class is in the group. Intellect applies to mana classes." or "Check for a recognised active effect. Disable this for runs that do not require it."
        if definition.observe then
            help="Show present blessings automatically. Turn on to require this effect when a Paladin is present."
            if definition.physical then help="Require Might for Warriors, Rogues and Hunters. Present Might is shown on any class."
            elseif definition.mana then help="Require Wisdom for mana classes. Present Wisdom is shown on any class."
            end
        end
        row(raidTools,(definition.observe and "Require " or "")..definition.label,help,870+(index-1)*70,control,76)
    end
    local raidCheckFooter=870+#self.raidCheckDefinitions*70+14
    description(raidTools,"Paladin requirements start off so one Paladin is not expected to supply every blessing. Enable the effects your group plans to use. Unknown data is never called missing.",raidCheckFooter)
    raidTools:SetHeight(raidCheckFooter+80)
    local display=u.settingsPages.Display.content
    section(display,"Window Layout",0)
    u.lockWindows=button(display,"",0,0,76,function() A:SetWindowPositionsLocked(not A:WindowPositionsLocked()) end);switch(u.lockWindows)
    row(display,"Lock Window Positions","Lock all windows. Each title-bar padlock can override this for one window.",40,u.lockWindows,76)
    u.resetWindows=button(display,"Reset All Windows",0,0,180,function() A:ResetWindowLayout() end)
    row(display,"Reset All Windows","Restore recommended sizes and opening positions for every window.",113,u.resetWindows,180)
    section(display,"Reset One Window",212)
    description(display,"Choose a window, then reset its size and position. Other windows stay where you put them.",242)
    u.windowResetPicker=button(display,"Choose a window",0,0,300,function() end)
    dropdown(u.windowResetPicker,function() return A:WindowResetChoices() end,function(name)
        u.selectedResetWindow=name
        for _,choice in ipairs(A:WindowResetChoices()) do if choice[2]==name then u.windowResetPicker:SetText(choice[1]);break end end
        u.resetOneWindow:SetEnabled(true)
    end)
    u.resetOneWindow=button(display,"Reset Window",0,0,180,function()
        if u.selectedResetWindow then A:ResetOneWindowLayout(u.selectedResetWindow) end
    end)
    position(u.windowResetPicker,display,0,302,function(w) return w-195 end,28)
    position(u.resetOneWindow,display,function(w) return w-180 end,302,180,28)
    u.resetOneWindow:SetEnabled(false)
    section(display,"Loot Window",380)
    u.lootOpen=button(display,"",0,0,76,function() A:SetLootWindowAutoOpen(not A:LootWindowAutoOpen()) end);switch(u.lootOpen)
    row(display,"Loot Window Auto-Open","Open your Loot window when new tracked loot arrives. Tracking continues when disabled.",420,u.lootOpen,76)
    section(display,"Window Layout Modes",510)
    u.layoutPreviewButtons={}
    for i,kind in ipairs({"response","voting","timer"}) do
        local control=button(display,"Full",0,0,180,function() end)
        u[kind.."LayoutPicker"]=control
        dropdown(control,{{"Full","Full"},{"Compact","Compact"}},function(mode) A:SetLootWindowLayout(kind,mode) end)
        local title=kind=="response" and "Response Window Layout" or kind=="voting" and "Voting Window Layout" or "Timer Window Layout"
        local help=kind=="response" and "Compact keeps responses one click away and opens the note field on demand."
            or kind=="voting" and "Compact shows the ballot table, with gear and history available for the selected candidate."
            or "Compact shows the item and trade timer."
        row(display,title,help,550+(i-1)*73,control,180)
        local preview=button(display,"Preview Layout",0,0,180,function() A:ShowLayoutPreview(kind) end)
        u.layoutPreviewButtons[kind]=preview
        position(preview,display,function(w) return w-180 end,586+(i-1)*73,180,26)
    end
    section(display,"Minimap",800)
    u.minimapButtonToggle=button(display,"",0,0,76,function()
        A:SetMinimapButtonVisible(not A:MinimapButtonSettings().visible)
    end);switch(u.minimapButtonToggle)
    row(display,"Show Minimap Button","Left-click opens the main menu. Right-click opens Settings. Drag to reposition.",840,u.minimapButtonToggle,76)
    for _,entry in ipairs(u.settingsPositions) do if entry.parent==display then entry.y=entry.y+132 end end
    section(display,"Text Size",0)
    u.textSizePicker=button(display,"Normal",0,0,180,function() end)
    dropdown(u.textSizePicker,{{"Small","Small"},{"Normal","Normal"},{"Large","Large"}},function(size) A:SetUITextSize(size) end)
    row(display,"Addon Text Size","Personal to this character. Changes text across NRT; icons and window scale stay unchanged.",40,u.textSizePicker,180)
    display:SetHeight(1062)
    local alerts=u.settingsPages.Alerts.content
    section(alerts,"Trade-Expiry Warnings",0)
    description(alerts,"Warnings go to the raid leader, Master Looter and item holder.",30)
    u.warningTrade=button(alerts,"",0,0,76,function() local c=A:WarningSettings();c.trade=not c.trade;A:ApplyWarningSettings(c) end);switch(u.warningTrade)
    u.warningSound=button(alerts,"",0,0,76,function() local c=A:WarningSettings();c.sound=not c.sound;A:ApplyWarningSettings(c) end);switch(u.warningSound)
    row(alerts,"Enable trade warnings","Notify before a tracked item's trade time expires.",90,u.warningTrade,76)
    row(alerts,"Warning sound","Play a sound alongside trade warnings.",163,u.warningSound,76)
    u.warningEarly=edit(alerts,0,0,100,"");u.warningEarly.hint:Hide()
    u.warningUrgent=edit(alerts,0,0,100,"");u.warningUrgent.hint:Hide()
    section(alerts,"Warning Timing",254)
    row(alerts,"Early warning","Minutes remaining. Default: 15.",292,u.warningEarly,100)
    row(alerts,"Urgent warning","Minutes remaining. Must be lower than the early warning. Default: 5.",365,u.warningUrgent,100)
    u.warningApply=button(alerts,"Apply Thresholds",0,0,180,function() local c=A:WarningSettings();c.early=(tonumber(u.warningEarly:GetText()) or -1)*60;c.urgent=(tonumber(u.warningUrgent:GetText()) or -1)*60;if A:ApplyWarningSettings(c) then u.warningEarly:ClearFocus();u.warningUrgent:ClearFocus();A:SettingsFeedback("Warning thresholds applied.","Alerts") end end)
    position(u.warningApply,alerts,function(w) return w-180 end,446,180,28)
    description(alerts,"Each threshold alerts once per item copy. Unknown or stale timers do not count down.",498);alerts:SetHeight(560)
    local announcements=u.settingsPages.Announcements.content
    section(announcements,"Loot Council Announcements",0)
    u.announcementToggles={}
    for i,option in ipairs({
        {"tracked","Tracked for Council","Announce items when they first become available for council."},
        {"responses","Responses Open","Announce when the Master Looter opens or reopens responses."},
        {"awards","Item Awards","Announce winners, responses and configured automatic-award reasons."},
    }) do
        local key=option[1]
        local control=button(announcements,"",0,0,76,function()
            A:Act("announcementSetting",{key=key,enabled=not A:AnnouncementSettings()[key]})
        end)
        switch(control);u.announcementToggles[key]=control
        row(announcements,option[2],option[3],42+(i-1)*73,control,76)
    end
    announcements:SetHeight(285)
    local council=u.settingsPages.Council.content;u.councilSettingsContent=council;u.councilSettingsScroll=u.settingsScrolls.Council
    section(council,"Master Looter",0)
    u.masterStatus=text(council,"",11,0,-36,690);position(u.masterStatus,council,0,36,function(w) return w end,42);u.masterStatus:SetMaxLines(3)
    self:BuildRaidMemberPickers(council,button,dropdown)
    position(u.masterName,council,0,84,function(w) return w-195 end,28);u.masterName.hint:Hide()
    position(u.setMaster,council,function(w) return w-180 end,84,180,28)
    description(council,"Choose a raid member and click Assign. While solo, save a default for your next raid.",122)
    section(council,"Council Membership",165)
    u.masterCouncil=text(council,"",11,0,-198,690)
    position(u.masterCouncil,council,0,198,function(w) return w end,20)
    u.councilName:Hide();u.councilName.hint:Hide()
    u.toggleCouncil:Hide();u.councilMemberPicker:Hide();u.councilList:Hide()
    self:BuildCouncilMemberRows(council,button,text,dropdown)
    local councilRulesStart=#u.settingsPositions+1
    section(council,"Voting Rules",680)
    switch(u.selfVotes);row(council,"Allow self-voting","Council members may vote for themselves.",723,u.selfVotes,76)
    dropdown(u.ruleLimit,{{"1 Candidate",1},{"2 Candidates",2},{"3 Candidates",3}},function(v) A:UpdateVotingRule("limit",v) end)
    row(council,"Candidates per item","Maximum candidates each council member can select for an item.",796,u.ruleLimit)
    dropdown(u.ruleVisibility,{{"Immediately","immediate"},{"After your vote","own"},{"After award","closed"}},function(v) A:UpdateVotingRule("visibility",v) end)
    row(council,"Reveal vote totals","Choose when council members can see the results.",869,u.ruleVisibility)
    dropdown(u.ruleNames,{{"Totals only",false},{"Show voter names",true}},function(v) A:UpdateVotingRule("names",v) end)
    row(council,"Voter identities","Controls whether revealed results include voter names.",942,u.ruleNames)
    description(council,"The Raid Leader votes if they are the Master Looter or a council member. Active rounds lock manual membership and voting rules, except council membership in shared tests.",1020);council:SetHeight(1090)
    u.councilRulesPositions={}
    for i=councilRulesStart,#u.settingsPositions do
        local p=u.settingsPositions[i];p.councilBaseY=p.y
        u.councilRulesPositions[#u.councilRulesPositions+1]=p
    end
    local responses=u.settingsPages.Responses.content
    u.responseSectionOpen={timing=true,raid=true,personal=true,preview=true}
    u.responseSections={}
    local function responseSection(key,title,access)
        local group=A:CreateSettingsSection(responses,title,text,button,function()
            A:CloseSettingsDropdown()
            u.responseSectionOpen[key]=not u.responseSectionOpen[key]
            u.settingsLayoutKey=nil;A:LayoutSettings()
        end)
        group.access=text(group.header,access,11,0,-11,200)
        group.access:SetJustifyH("RIGHT");group.access:SetTextColor(.66,.69,.74)
        u.responseSections[key]=group
        return group.body
    end
    local timing=responseSection("timing","Response Timing","Raid Leader only")
    row(timing,"Response Timer","Seconds allowed for players to respond. Applies to new rounds.",0,u.responseSeconds,100)
    u.responseSeconds.hint:Hide()
    position(u.applyResponseTimer,timing,function(w) return w-180 end,76,180,28);u.applyResponseTimer:SetText("Apply Timer")
    local raid=responseSection("raid","Raid Response Choices","Raid Leader only")
    local personal=responseSection("personal","Your Response Colours","Personal • everyone")
    u.responseEditNotice=description(raid,"",0)
    u.responseColumnLabels={}
    for i,value in ipairs({"Order","Response","Visible","Remove"}) do u.responseColumnLabels[i]=text(raid,value,10,0,-48,90);u.responseColumnLabels[i]:SetTextColor(0.66,0.61,0.49) end
    u.responseEditor={}
    for i=1,9 do
        local r={};u.responseEditor[i]=r
        r.up=button(raid,"^",0,0,22,function() A:EditResponse(i,"move",-1) end)
        r.down=button(raid,"v",0,0,22,function() A:EditResponse(i,"move",1) end)
        self:StyleRailArrow(r.up,-1);self:StyleRailArrow(r.down,1)
        r.label=edit(raid,0,0,180,"");r.label:SetMaxLetters(18);r.label.hint:Hide()
        r.label:SetScript("OnTextChanged",function() if A.ui and A.ui.responsePreview then A:RenderSettingsPreview();A:RefreshSettingsContext() end end)
        r.label:SetScript("OnEnterPressed",function() r.save:Click() end)
        r.save=button(raid,"Rename",0,0,60,function()
            local v=A:ResponseOptions()[i]
            if v and A:EditResponse(i,"update",{label=r.label:GetText(),color=v.color}) then
                r.label:ClearFocus();A:SettingsFeedback("Response name saved.","Responses");A:RenderSettings()
            end
        end)
        r.enabled=button(raid,"",0,0,76,function() local v=A:ResponseOptions()[i];if v then A:EditResponse(i,"enabled",not v.enabled) end end);switch(r.enabled)
        r.delete=button(raid,"×",0,0,28,function() local popup=A:ShowConfirmation("NAUSERAIDTOOLS_DELETE_RESPONSE");if popup then popup.data={sid=A.state and A.state.id or false,id=A:ResponseOptions()[i].id,revision=A:RaidConfigurationRevision()} end end)
        self:StyleCrossButton(r.delete)
        r.color=button(personal,"",0,0,180,function() end)
        r.color.swatch=r.color:CreateTexture(nil,"ARTWORK");r.color.swatch:SetPoint("LEFT",8,0);r.color.swatch:SetSize(20,20)
        r.color:GetFontString():ClearAllPoints();r.color:GetFontString():SetPoint("LEFT",36,0);r.color:GetFontString():SetPoint("RIGHT",-5,0);r.color:GetFontString():SetJustifyH("LEFT")
        r.color:RegisterForClicks("LeftButtonUp","RightButtonUp")
        r.color:SetScript("OnClick",function(_,mouse) A:CloseSettingsDropdown();local v=A:ResponseOptions()[i];if not v then return end;if mouse=="RightButton" then A:SetPersonalResponseColor(v.id,nil) else A:PickResponseColor(v.id) end end)
    end
    u.addResponse=button(raid,"+ Add response",0,0,180,function() A:EditResponse(0,"add") end)
    u.addTransmogResponse=button(raid,"+ Add Transmog",0,0,150,function() A:EditResponse(0,"addTransmog") end)
    u.resetResponses=button(raid,"Restore raid choices",0,0,180,function() local popup=A:ShowConfirmation("NAUSERAIDTOOLS_RESET_RESPONSES");if popup then popup.data={sid=A.state and A.state.id or false,revision=A:RaidConfigurationRevision()} end end)
    u.personalColorsDivider=divider(responses,0)
    u.personalColorsHeading=u.responseSections.personal.title
    u.personalColorsHelp=description(personal,"Click a swatch to choose; right-click to reset. Colours save automatically for your character.",0)
    u.previewDivider=divider(u.settingsPages.Responses,0)
    u.responseSections.preview=A:CreateSettingsSection(u.settingsPages.Responses,"Response Preview",text,button,function()
        A:CloseSettingsDropdown();u.responseSectionOpen.preview=not u.responseSectionOpen.preview
        u.settingsLayoutKey=nil;A:LayoutSettings()
    end)
    u.previewHeading=u.responseSections.preview.title
    u.previewHelp=description(responses,"Shows your current colours and enabled choices. Typed names preview before Rename is applied.",0)
    u.responsePreview=CreateFrame("Frame",nil,responses,"BackdropTemplate");A:StylePanel(u.responsePreview)
    u.previewPrompt=text(u.responsePreview,"Choose one response below.",12,16,-14,600)
    u.previewButtons={}
    for i=1,9 do
        local p=CreateFrame("Frame",nil,u.responsePreview,"BackdropTemplate");A:StylePanel(p);p:SetBackdropColor(0.12,0.13,0.15,1)
        p.label=text(p,"",12,6,-8,170);p.label:SetJustifyH("CENTER");p.label:SetMaxLines(1);p:EnableMouse(false);u.previewButtons[i]=p
    end
    u.saveProfile:SetText("Save Profile");u.loadProfile:SetText("Load Profile");u.deleteProfile:SetText("Delete Profile")
    local profiles=u.settingsPages.Profiles.content
    section(profiles,"Saved Raid Profiles",0)
    description(profiles,"Profiles store shared raid configuration. Your personal response colours stay with your character.",30)
    u.profileSelector=button(profiles,"Select a profile",0,0,260,function() end)
    dropdown(u.profileSelector,function() local choices={};for n in pairs(NauseRaidToolsDB.profiles or {}) do choices[#choices+1]={n,n} end;table.sort(choices,function(a,b) return a[1]<b[1] end);return choices end,function(n) u.profileName:SetText(n);u.profileSelector:SetText(n) end)
    position(u.profileSelector,profiles,0,95,function(w) return w end,30)
    position(u.profileName,profiles,0,180,function(w) return w end,30);u.profileName.hint:Hide();label(profiles,"Profile Name",145)
    for i,key in ipairs({"saveProfile","loadProfile","deleteProfile"}) do local index=i;position(u[key],profiles,function(w) return (index-1)*(w+10)/3 end,240,function(w) return (w-20)/3 end,30) end
    position(u.profileList,profiles,0,305,function(w) return w end,110)
    description(profiles,"Apply a profile before starting, or update an unlocked session as Raid Leader. Personal colours and recorded loot stay separate.",450);profiles:SetHeight(530)
    local advanced=u.settingsPages.Advanced.content
    section(advanced,"Test Modes",0)
    u.addTestModeButton=function(title,help,y,action)
        local control=button(advanced,"",0,0,210,action)
        row(advanced,title,help,y,control,210)
        advanced:SetHeight(math.max(advanced:GetHeight(),y+85));u.settingsLayoutKey=nil
        return control
    end
    u.lootCouncilTest=u.addTestModeButton("Loot Council Test","Uses the existing council simulation: solo outside a group, shared testing with a group.",40,function() A:ToggleCouncilTest() end)
    u.testModeStatus=text(advanced,"",10,0,-195,480)
    position(u.testModeStatus,advanced,0,195,function(w) return w-175 end,22)
    u.endActiveTest=button(advanced,"End Test",0,0,160,function() A:EndActiveTest() end)
    position(u.endActiveTest,advanced,function(w) return w-160 end,190,160,26)
    A:StyleActionButton(u.endActiveTest,"danger")
    section(advanced,"Session Recovery",240)
    description(advanced,"Use these controls to recover session data or manage a voting interruption.",270)
    u.settingsResync=button(advanced,"Resynchronise",0,-317,180,function() A:RequestSync() end)
    position(u.settingsResync,advanced,0,317,180,28)
    position(u.resetVoting,advanced,0,380,180,30);position(u.openVoting,advanced,195,380,180,30)
    description(advanced,"Voting recovery affects the selected item. Review its state in Voting first.",430)
    section(advanced,"Addon Versions",515)
    u.settingsVersions=button(advanced,"Version Check",0,-563,180,function() A:StartVersionCheck(true) end)
    position(u.settingsVersions,advanced,0,563,180,28)
    description(advanced,"View your installed versions, or compare party and raid members. Available to everyone.",607)
    section(advanced,"Diagnostics",685)
    u.settingsDiagnostics=button(advanced,"Open diagnostics",0,-735,180,function() A:ShowDiagnostics() end)
    position(u.settingsDiagnostics,advanced,0,735,180,28)
    description(advanced,"View the local diagnostic report. Recording remains opt-in; nothing is uploaded automatically.",780);advanced:SetHeight(860)
    -- Keep operational item utilities with Loot; the launcher owns window navigation.
    u.itemTools=window("NauseRaidToolsItemTools","Add loot",620,170,true)
    move(u.itemInput,u.itemTools,20,90,430);move(u.add,u.itemTools,465,90,130);u.itemInput.hint:Hide()
    text(u.itemTools,"Shift-click a single item in your bags, then Add loot and Queue.",12,20,-55,570)
    move(u.correctAward,u.main,250,580,140)
    u.archiveCompleted=button(u.history,"Archive completed loot",370,-132,220,function() A:ReviewArchive() end)
    u.archiveCompleted:SetScript("OnEnter",function(b)
        GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
        GameTooltip:AddLine("Archive Completed Loot",1,.8,.4)
        GameTooltip:AddLine("Archives all confirmed deliveries from the active Loot list, across all players. Their History records remain available.",1,1,1,true)
        GameTooltip:Show()
    end)
    u.archiveCompleted:SetScript("OnLeave",function() GameTooltip:Hide() end)
    u.archiveHelp=text(u.history,"Delete History lets you select local records for removal.",11,20,-482,940)
    local loot=u.lootPanels.timer
    loot.pageLabel:SetWidth(135)
    u.itemToolsButton=button(loot.window,"Add loot",255,-365,145,function() if A:IsMaster() then u.itemTools:Show() end end)
    u.itemTools:HookScript("OnShow",function()
        if not A:IsMaster() then u.itemTools:Hide();return end
        u.itemToolsReturnSession=A.state and A.state.id
        loot.window:Hide()
        if u.itemTools.nrtCollapsed then A:ToggleWindowCollapse(u.itemTools) end
        u.itemTools:ClearAllPoints()
        u.itemTools:SetPoint("TOP",UIParent,"TOP",0,-70)
        A:FocusWindow(u.itemTools)
        A:InstallManualLootLinkHooks();u.itemInput:SetFocus()
    end)
    u.itemTools:HookScript("OnHide",function()
        u.itemInput:ClearFocus()
        local sid=u.itemToolsReturnSession;u.itemToolsReturnSession=nil
        if sid and A.state and sid==A.state.id and A:IsMaster() and A:CanViewLoot()
            and not u.checkWindow:IsShown() then A:ShowLootWindow() end
    end)
    for _,key in ipairs({"myResponses","deliveries","settings","votingRules","session","config","rules"}) do u[key]:Hide() end
    u.tradeAlerts=window("NauseRaidToolsTradeAlerts","Trade time warning",570,310)
    u.tradeAlertScroll=A:CreateScrollFrame(u.tradeAlerts);u.tradeAlertScroll:SetPoint("TOPLEFT",20,-55);u.tradeAlertScroll:SetSize(505,185)
    u.tradeAlertChild=CreateFrame("Frame",nil,u.tradeAlertScroll);u.tradeAlertChild:SetSize(480,185);u.tradeAlertScroll:SetScrollChild(u.tradeAlertChild)
    u.tradeAlertText=text(u.tradeAlertChild,"",12,0,0,475);u.tradeAlertText:SetJustifyV("TOP")
    button(u.tradeAlerts,"Open Loot",20,-260,230,function() A:ShowLootWindow("timer") end)
    button(u.tradeAlerts,"Close",320,-260,230,function() u.tradeAlerts:Hide() end)
    self:BuildLayoutPreview(u,window,text,button,dropdown)
    u.settingsUnsaved=window("NauseRaidToolsUnsavedSettings","Unsaved Changes",560,290,true)
    local unsaved=u.settingsUnsaved
    u.settingsUnsavedBody=text(unsaved,"",13,22,-56,516);u.settingsUnsavedBody:SetHeight(115);u.settingsUnsavedBody:SetJustifyV("TOP")
    u.settingsUnsavedError=text(unsaved,"",12,22,-178,516);u.settingsUnsavedError:SetHeight(42);u.settingsUnsavedError:SetTextColor(1,.45,.35)
    u.settingsUnsavedSave=button(unsaved,"Save & Continue",22,-242,164,function() A:ResolveSettingsNavigation("save") end)
    u.settingsUnsavedDiscard=button(unsaved,"Discard",198,-242,150,function() A:ResolveSettingsNavigation("discard") end)
    u.settingsUnsavedKeep=button(unsaved,"Keep Editing",360,-242,178,function() A:ResolveSettingsNavigation("keep") end)
    A:StyleActionButton(u.settingsUnsavedSave,"primary");A:StyleActionButton(u.settingsUnsavedDiscard,"danger")
    unsaved.closeButton:SetScript("OnClick",function() A:ResolveSettingsNavigation("keep") end)
    unsaved:HookScript("OnHide",function()
        local context=u.settingsNavigationContext;u.settingsNavigationContext=nil
        if context and context.changes[1] and A.settingsPage==context.from and hub:IsShown() then context.changes[1].control:SetFocus() end
    end)
    hub:HookScript("OnHide",function() A:CloseSettingsDropdown();u.lootReason:Hide();A.lootReasonContext=nil;unsaved:Hide();u.layoutPreview:Hide() end)
    local function track(control,responseIndex)
        control.nrtSettingsDirty=false
        control:HookScript("OnTextChanged",function(box,userInput)
            if userInput==true or box:HasFocus()==true then
                box.nrtSettingsDirty=true
                if responseIndex and not box.nrtSettingsResponseID then local v=A:ResponseOptions()[responseIndex];box.nrtSettingsResponseID=v and v.id end
            end
            if not A.refreshingSettingsContext then A:RefreshSettingsContext() end
        end)
    end
    for _,control in ipairs({u.responseSeconds,u.warningEarly,u.warningUrgent,u.autoInviteKeyword}) do track(control) end
    for i,row in ipairs(u.responseEditor) do track(row.label,i) end
    A:StyleActionButton(u.saveProfile,"primary");A:StyleActionButton(u.loadProfile,"primary")
    A:StyleActionButton(u.deleteProfile,"danger");A:StyleActionButton(u.warningApply,"primary")
    A:StyleActionButton(u.applyResponseTimer,"primary");A:StyleActionButton(u.autoInviteSave,"primary")
    hub:HookScript("OnShow",function() A:RenderSettings() end)
    self:SelectSettingsPage("Session")
end

function A:CloseSettingsDropdown()
    local u=self.ui;if not u then return end
    if u.settingsDropdown then u.settingsDropdown:Hide();u.settingsDropdown.owner=false end
    if u.settingsDropdownDismiss then u.settingsDropdownDismiss:Hide() end
end
function A:RefreshSettingsDropdowns()
    local u=self.ui;if not u then return end
    for _,control in ipairs(u.settingsDropdownControls or {}) do
        control.dropdownArrow:SetEnabled(control:IsEnabled() and (not control.dropdownRequiresRoster or next(self.roster or {})~=nil))
        self:RefreshRailArrow(control.dropdownArrow)
    end
    if u.settingsDropdown and u.settingsDropdown.owner and (u.settingsDropdown.owner:IsEnabled()==false or not u.settingsDropdown.owner:IsVisible()) then self:CloseSettingsDropdown() end
end
function A:OpenSettingsDropdown(owner,choices,action,width)
    local u=self.ui
    local menu=u.settingsDropdown
    if menu and menu:IsShown() and menu.owner==owner then self:CloseSettingsDropdown();return end
    if not owner:IsEnabled() or not owner:IsVisible() then self:CloseSettingsDropdown();return end
    self:CloseSettingsDropdown()
    if #choices==0 then self:Print("No saved profiles yet.");return end
    if not menu then
        local dismiss=CreateFrame("Frame",nil,UIParent)
        u.settingsDropdownDismiss=dismiss
        -- Reserve headroom below the native 10000 limit. Values above it can
        -- collapse onto the catcher level and prevent options receiving clicks.
        dismiss:SetAllPoints(UIParent);dismiss:SetFrameStrata("FULLSCREEN_DIALOG");dismiss:SetFrameLevel(9000)
        dismiss:EnableMouse(true);dismiss:SetScript("OnMouseUp",function() A:CloseSettingsDropdown() end)
        dismiss:EnableMouseWheel(true);dismiss:SetScript("OnMouseWheel",function() A:CloseSettingsDropdown() end)
        dismiss:Hide()
        -- Direct child buttons avoid ScrollFrame hit-testing/layer changes.
        -- Every interactive layer is explicitly above the outside-click catcher.
        menu=CreateFrame("Frame",nil,UIParent,"BackdropTemplate");menu.rows={}
        menu:SetFrameStrata("FULLSCREEN_DIALOG");menu:SetFrameLevel(9010)
        menu:HookScript("OnHide",function() dismiss:Hide();menu.owner=false;menu.action=nil;menu.choices=nil end)
        local function wheel(_,delta) A:ScrollSettingsDropdown(-delta) end
        menu:EnableMouseWheel(true);menu:SetScript("OnMouseWheel",wheel)
        menu.slider=CreateFrame("Slider",nil,menu,"BackdropTemplate")
        menu.slider:SetFrameStrata("FULLSCREEN_DIALOG");menu.slider:SetFrameLevel(9014)
        menu.slider:SetPoint("TOPRIGHT",-5,-22);menu.slider:SetPoint("BOTTOMRIGHT",-5,22);menu.slider:SetWidth(12)
        menu.slider:SetOrientation("VERTICAL");menu.slider:SetValueStep(1)
        if menu.slider.SetObeyStepOnDrag then menu.slider:SetObeyStepOnDrag(true) end
        menu.slider:EnableMouse(true);menu.slider:SetThumbTexture("Interface/Buttons/WHITE8X8")
        local thumb=menu.slider:GetThumbTexture();thumb:SetSize(10,24);thumb:SetVertexColor(.4,.42,.46,1)
        menu.slider:SetScript("OnValueChanged",function(_,value)
            if menu.updating or not menu.choices then return end
            menu.offset=math.max(0,math.min(#menu.choices-8,math.floor(value+0.5)))
            A:RenderSettingsDropdown()
        end)
        menu.slider:EnableMouseWheel(true);menu.slider:SetScript("OnMouseWheel",wheel)
        for _,key in ipairs({"up","down"}) do
            local b=CreateFrame("Button",nil,menu)
            menu[key]=b;b:SetSize(16,16);b:SetFrameStrata("FULLSCREEN_DIALOG");b:SetFrameLevel(9014)
            b:SetPoint(key=="up" and "TOPRIGHT" or "BOTTOMRIGHT",-3,key=="up" and -3 or 3)
            A:StyleRailArrow(b,key=="up" and -1 or 1,10)
            b:EnableMouse(true);b:RegisterForClicks("LeftButtonUp")
            b:SetScript("OnClick",function() A:ScrollSettingsDropdown(key=="up" and -1 or 1) end)
            b:EnableMouseWheel(true);b:SetScript("OnMouseWheel",wheel)
        end
        for i=1,8 do
            local b=CreateFrame("Button",nil,menu)
            menu.rows[i]=b;b:SetFrameStrata("FULLSCREEN_DIALOG");b:SetFrameLevel(9012)
            b:EnableMouse(true);b:RegisterForClicks("LeftButtonUp")
            b.label=b:CreateFontString(nil,"OVERLAY","GameFontHighlightSmall")
            if A.TrackAddonText then A:TrackAddonText(b.label) end
            b.label:SetAllPoints();b.label:SetMaxLines(1);b.label:SetJustifyH("LEFT");b:SetFontString(b.label)
            b:SetHighlightTexture("Interface/Buttons/WHITE8X8");b:GetHighlightTexture():SetVertexColor(.5,.15,.2,.35)
            b:SetScript("OnClick",function()
                A.settingsMenuClicks=(A.settingsMenuClicks or 0)+1
                local currentOwner,callback=menu.owner,menu.action
                local choice=menu.choices and menu.choices[(menu.offset or 0)+i]
                local allowed=currentOwner and currentOwner:IsEnabled() and currentOwner:IsVisible()
                A:CloseSettingsDropdown()
                if allowed and choice and callback then callback(choice[2]) end
            end)
            b:EnableMouseWheel(true);b:SetScript("OnMouseWheel",wheel)
        end
    end
    self:StylePanel(menu);menu:ClearAllPoints()
    menu:SetBackdropColor(.055,.06,.07,1)
    menu:SetFrameStrata("FULLSCREEN_DIALOG");menu:SetPoint("TOPRIGHT",owner,"BOTTOMRIGHT",0,-3);menu:SetSize(width or math.max(180,owner:GetWidth()),math.min(248,#choices*30+8));menu:SetClampedToScreen(true)
    menu:EnableMouse(true)
    u.settingsDropdown=menu;menu.owner,menu.choices,menu.action,menu.offset=owner,choices,action,0
    self:RenderSettingsDropdown()
    u.settingsDropdownDismiss:Show();menu:Show()
    self.settingsMenuOpens=(self.settingsMenuOpens or 0)+1
end

function A:ScrollSettingsDropdown(delta)
    local menu=self.ui and self.ui.settingsDropdown
    if not menu or not menu.choices then return end
    menu.offset=math.max(0,math.min(math.max(0,#menu.choices-8),(menu.offset or 0)+delta))
    self:RenderSettingsDropdown()
end

function A:RenderSettingsDropdown()
    local menu=self.ui and self.ui.settingsDropdown
    if not menu or not menu.choices then return end
    local maximum=math.max(0,#menu.choices-8)
    menu.offset=math.max(0,math.min(maximum,menu.offset or 0))
    menu.updating=true
    menu.slider:SetMinMaxValues(0,maximum);menu.slider:SetValue(menu.offset)
    menu.updating=false
    menu.slider:SetShown(maximum>0);menu.up:SetShown(maximum>0);menu.down:SetShown(maximum>0)
    menu.up:SetEnabled(menu.offset>0);menu.down:SetEnabled(menu.offset<maximum)
    for i,b in ipairs(menu.rows) do
        local choice=menu.choices[menu.offset+i]
        b:ClearAllPoints();b:SetPoint("TOPLEFT",7,-4-(i-1)*30);b:SetSize(menu:GetWidth()-(maximum>0 and 30 or 14),28)
        b:SetShown(choice~=nil)
        if choice then
            b.label:SetText(choice[1])
            local color=type(choice[3])=="table" and choice[3]
            b.label:SetTextColor(color and color.r or .9,color and color.g or .91,color and color.b or .93)
        end
    end
end

-- All Settings pages share the same header, hit target and arrow treatment.
function A:CreateSettingsSection(parent,title,text,button,action)
    local group={}
    group.header=button(parent,"",0,0,690,action or function() end)
    group.title=text(group.header,title,14,12,-9,540)
    group.arrow=button(group.header,"",0,0,34,function() group.header:Click() end)
    self:StyleRailArrow(group.arrow,1)
    group.body=CreateFrame("Frame",nil,parent)
    group.body:HookScript("OnHide",function()
        -- An edit box must not keep consuming keys after its section is folded.
        if type(GetCurrentKeyBoardFocus)=="function" then
            local focus=GetCurrentKeyBoardFocus()
            local ancestor=focus
            while ancestor do
                if ancestor==group.body then focus:ClearFocus();break end
                ancestor=ancestor:GetParent()
            end
        end
    end)
    return group
end

function A:LayoutSettingsSections()
    local u=self.ui;if not u or not u.settingsSections then return end
    local width=u.settingsHub:GetWidth()-260
    for name,page in pairs(u.settingsPages) do
        local groups={}
        for _,g in ipairs(u.settingsSections) do if g.parent==page.content then groups[#groups+1]=g end end
        table.sort(groups,function(a,b) return a.position.y<b.position.y end)
        if #groups>0 then
            for _,g in ipairs(groups) do g.entries={};g.first=nil;g.last=nil end
            for _,p in ipairs(u.settingsPositions) do
                if p.parent==page.content and not p.sectionHeader then
                    local selected=groups[1]
                    for _,g in ipairs(groups) do if p.y>=g.position.y then selected=g else break end end
                    selected.entries[#selected.entries+1]=p
                    if p.active~=false then
                        selected.first=math.min(selected.first or p.y,p.y)
                        selected.last=math.max(selected.last or p.y,p.y+(positionHeight(self,p) or 28))
                    end
                end
            end
            local top=0
            for _,g in ipairs(groups) do
                g.header:ClearAllPoints();g.header:SetPoint("TOPLEFT",0,-top);g.header:SetSize(width,36)
                g.title:SetWidth(width-55)
                g.arrow:ClearAllPoints();g.arrow:SetPoint("TOPRIGHT",-1,-1);g.arrow:SetSize(34,34)
                self:SetRailArrowDirection(g.arrow,g.open and -1 or 1)
                local first=g.first or g.position.y
                local height=math.max(0,(g.last or first)-first)
                g.body:ClearAllPoints();g.body:SetPoint("TOPLEFT",0,-top-46);g.body:SetSize(width,math.max(1,height))
                for _,p in ipairs(g.entries) do
                    p.object:SetParent(g.body);p.object:ClearAllPoints()
                    local x=type(p.x)=="function" and p.x(width) or p.x
                    local w=type(p.width)=="function" and p.width(width) or p.width
                    p.object:SetPoint("TOPLEFT",x,-(p.y-first))
                    if w then p.object:SetWidth(w) end;local objectHeight=positionHeight(self,p);if objectHeight then p.object:SetHeight(objectHeight) end
                end
                g.body:SetShown(g.open)
                top=top+46+(g.open and height+16 or 0)
            end
            page.content:SetHeight(math.max(1,top))
            local scroll=u.settingsScrolls[name];local offset=scroll:GetVerticalScroll()
            if type(offset)=="number" then scroll:SetVerticalScroll(math.max(0,math.min(offset,math.max(0,top-scroll:GetHeight())))) end
        end
    end
end

function A:LayoutSettings()
    local u=self.ui;if not u or not u.settingsPositions then return end
    self:RenderCouncilMemberRows()
    local w,h=u.settingsHub:GetWidth(),u.settingsHub:GetHeight();local body=w-260
    local options=self:ResponseOptions();local enabled=0
    for _,v in ipairs(options) do if v.enabled then enabled=enabled+1 end end
    local key=w..":"..h..":"..#options..":"..enabled..":"..tostring(u.responseSectionOpen.timing)..":"..tostring(u.responseSectionOpen.raid)..":"..tostring(u.responseSectionOpen.personal)..":"..tostring(u.responseSectionOpen.preview)..":"..tostring(u.councilRowsShown)..":"..tostring(u.settingsHasNotice)
    if u.settingsLayoutKey==key then self:RenderSettingsPreview();self:LayoutLootConfiguration();self:LayoutSettingsSections();return end
    u.settingsLayoutKey=key
    u.settingsHub.title:SetWidth(w-70);u.settingsStatus:SetWidth(w-44)
    -- Anchor the branding near the sidebar foot, with clear navigation/footer margins.
    local logoTop=95+(#pageOrder-1)*43+34+16
    local logoRoom=math.max(0,h-(u.settingsHasNotice and 48 or 28)-logoTop)
    local logoSize=math.min(158,logoRoom)
    u.settingsLogo:SetSize(logoSize,logoSize)
    u.settingsLogo:ClearAllPoints();u.settingsLogo:SetPoint("TOPLEFT",22+(158-logoSize)/2,-logoTop-math.max(0,logoRoom-logoSize-20))
    u.settingsLogo:SetShown(logoSize>=48)
    u.settingsHeading:SetWidth(body);u.settingsDescription:SetWidth(body)
    u.settingsAccess:ClearAllPoints();u.settingsAccess:SetPoint("TOPLEFT",22,-h+28);u.settingsAccess:SetWidth(w-44)
    local viewport=h-(u.settingsHasNotice and 137 or 112)
    u.settingsSidebarDivider:ClearAllPoints()
    u.settingsSidebarDivider:SetPoint("TOPLEFT",195,-72)
    u.settingsSidebarDivider:SetPoint("BOTTOMLEFT",195,u.settingsHasNotice and 38 or 18)
    for name,page in pairs(u.settingsPages) do
        page:SetSize(body+20,viewport);u.settingsScrolls[name]:SetSize(body+10,viewport);page.content:SetWidth(body)
    end
    for _,p in ipairs(u.settingsPositions) do
        local x=type(p.x)=="function" and p.x(body) or p.x
        local width=type(p.width)=="function" and p.width(body) or p.width
        p.object:ClearAllPoints();p.object:SetPoint("TOPLEFT",x,-p.y)
        if width then p.object:SetWidth(width) end;local objectHeight=positionHeight(self,p);if objectHeight then p.object:SetHeight(objectHeight) end
    end
    self:LayoutLootConfiguration()
    self:LayoutSettingsSections()
    local count=#options
    local xs={0,66,body-154,body-62}
    for i,t in ipairs(u.responseColumnLabels) do t:ClearAllPoints();t:SetPoint("TOPLEFT",xs[i],-48);t:SetWidth(i==4 and 62 or 90) end
    local function at(object,x,y,width,height) object:ClearAllPoints();object:SetPoint("TOPLEFT",x,-y);if width then object:SetWidth(width) end;if height then object:SetHeight(height) end end
    local swatchWidth=(body-20)/3
    for i,r in ipairs(u.responseEditor) do
        local y=74+(i-1)*44
        at(r.up,0,y,22,28);at(r.down,25,y,22,28);at(r.label,66,y,body-300,28)
        at(r.save,body-224,y,60,28);at(r.enabled,body-154,y,76,28);at(r.delete,body-44,y,28,28)
        at(r.color,((i-1)%3)*(swatchWidth+10),40+math.floor((i-1)/3)*42,swatchWidth,32)
    end
    local actionsY=74+count*44+10
    at(u.addResponse,0,actionsY,135,28);at(u.addTransmogResponse,145,actionsY,140,28)
    at(u.resetResponses,295,actionsY,155,28)
    at(u.personalColorsHelp,0,0,body,32)
    local sectionY=0
    for _,key in ipairs({"timing","raid","personal"}) do
        local group=u.responseSections[key];local open=u.responseSectionOpen[key]
        at(group.header,0,sectionY,body,36)
        group.title:SetWidth(body-280)
        group.access:ClearAllPoints();group.access:SetPoint("RIGHT",-46,0);group.access:SetWidth(200)
        group.arrow:ClearAllPoints();group.arrow:SetPoint("TOPRIGHT",-1,-1);group.arrow:SetSize(34,34)
        if type(group.arrow.nrtArrowParts)~="table" then self:StyleRailArrow(group.arrow,1) end
        self:SetRailArrowDirection(group.arrow,open and -1 or 1)
        local contentHeight=key=="timing" and 112 or key=="raid" and (74+count*44+48) or (40+math.ceil(count/3)*42)
        at(group.body,0,sectionY+46,body,contentHeight);group.body:SetShown(open)
        sectionY=sectionY+46+(open and contentHeight+16 or 0)
        if key=="raid" then at(u.personalColorsDivider,0,sectionY-6,body,1) end
    end
    local preview=u.responseSections.preview;local previewOpen=u.responseSectionOpen.preview
    u.responsePreview:SetParent(preview.body)
    u.previewHelp:Hide();u.previewDivider:Hide();u.personalColorsDivider:Hide()
    u.responsePreview:SetWidth(body);self:RenderSettingsPreview()
    local previewHeight=u.responsePreview:GetHeight()
    local dockTop=viewport-36-(previewOpen and previewHeight+10 or 0)
    at(preview.header,0,dockTop,body,36);preview.title:SetWidth(body-55)
    preview.arrow:ClearAllPoints();preview.arrow:SetPoint("TOPRIGHT",-1,-1);preview.arrow:SetSize(34,34)
    self:SetRailArrowDirection(preview.arrow,previewOpen and -1 or 1)
    at(preview.body,0,dockTop+46,body,previewHeight);preview.body:SetShown(previewOpen)
    at(u.responsePreview,0,0,body)
    u.settingsScrolls.Responses:SetHeight(math.max(40,dockTop-16))
    u.settingsPages.Responses.content:SetHeight(sectionY)
    for name,scroll in pairs(u.settingsScrolls) do
        local current=scroll:GetVerticalScroll()
        if type(current)=="number" then scroll:SetVerticalScroll(math.min(current,math.max(0,u.settingsPages[name].content:GetHeight()-scroll:GetHeight()))) end
    end
end

function A:RenderSettingsPreview()
    local u=self.ui;if not u or not u.responsePreview then return end
    local shown={}
    for i,v in ipairs(self:ResponseOptions()) do if v.enabled then shown[#shown+1]={option=v,index=i} end end
    local width=u.responsePreview:GetWidth();local cell=(width-52)/3
    u.previewPrompt:SetWidth(width-32)
    for i,p in ipairs(u.previewButtons) do
        local entry=shown[i];p:SetShown(entry~=nil)
        if entry then
            local v,index=entry.option,entry.index
            local field=u.responseEditor[index].label
            local label=field:HasFocus()==true and field:GetText() or v.label
            p:ClearAllPoints();p:SetPoint("TOPLEFT",16+((i-1)%3)*(cell+10),-43-math.floor((i-1)/3)*42);p:SetSize(cell,32)
            p.label:SetWidth(cell-12);p.label:SetText(label)
            p.label:SetTextColor(self:ResponseRGB(v.id));p.choice=v.id;p.previewLabel=label
        end
    end
    u.responsePreview:SetHeight(60+math.ceil(#shown/3)*42)
end

function A:BuildLootCouncilStartUI(u,window,text,button,dropdown)
    local f=window("NauseRaidToolsLootCouncilStart","Loot Council",570,450,true);u.lootCouncilStart=f
    u.lootCouncilStartSummary=text(f,"",12,24,-58,522);u.lootCouncilStartSummary:SetHeight(88);u.lootCouncilStartSummary:SetJustifyV("TOP")
    u.lootCouncilQuickStart=button(f,"Quick Start",24,-154,522,function()
        if A.state then return end
        A.guidedGuildStart=true
        local ok,result=pcall(A.Act,A,"start")
        A.guidedGuildStart=nil
        if not ok then error(result) end
        if A.state then
            f:Hide();if u.settingsHub then u.settingsHub:Hide() end
            u.main:Show();A:FocusWindow(u.main)
        end
    end)
    button(f,"Load Raid Profile",24,-196,522,function()
        u.lootCouncilProfile:Show();u.lootCouncilApplyProfile:Show()
    end)
    button(f,"Set Up Raid",24,-238,522,function() f:Hide();A:ShowRaidSetup(false) end)
    u.lootCouncilProfile=button(f,"Choose a saved profile",24,-292,350,function() end)
    dropdown(u.lootCouncilProfile,function()
        local choices={};for name in pairs(NauseRaidToolsDB.profiles or {}) do choices[#choices+1]={name,name} end
        table.sort(choices,function(a,b) return a[1]<b[1] end);return choices
    end,function(name) f.selectedProfile=name;u.lootCouncilProfile:SetText(name);u.lootCouncilApplyProfile:SetEnabled(true) end)
    u.lootCouncilApplyProfile=button(f,"Load Profile",386,-292,160,function()
        if A.state or not f.selectedProfile then return end
        if A:LoadProfile(f.selectedProfile) then
            A:RenderRaidSetupSummary();u.lootCouncilQuickStart:SetText("Start Session")
        end
    end)
    local hint=text(f,"Load a profile to review it above, then choose Start Session. Quick Start uses the setup shown above.",11,24,-340,522);hint:SetHeight(44)
    button(f,"Cancel",184,-400,200,function() f:Hide() end)
end
function A:ShowLootCouncilStart()
    if self.state then self.ui.main:Show();self:FocusWindow(self.ui.main);return true end
    self:BuildUI()
    local u=self.ui;local f=u.lootCouncilStart
    f.selectedProfile=nil;u.lootCouncilProfile:SetText("Choose a saved profile");u.lootCouncilProfile:Hide();u.lootCouncilApplyProfile:Hide();u.lootCouncilApplyProfile:SetEnabled(false)
    u.lootCouncilQuickStart:SetText("Quick Start")
    u.lootCouncilQuickStart:SetEnabled(self:IsLeader() and self.Client:InRaid() and not self.recoveryPending and not self.recoveryHasNewer)
    self:RenderRaidSetupSummary();f:Show();self:FocusWindow(f);return true
end

function A:RenderRaidSetupSummary()
    local u=self.ui;if not u or not u.raidSetupSummary then return end
    if u.softResStart then
        local sr=type(NauseSoftReserve)=="table" and NauseSoftReserve
        u.softResStart:SetEnabled(sr and not self.state and not self.recoveryPending and not self.demo and (sr.session or self:IsLeader()) and true or false)
    end
    self:StyleActionButton(u.start,"primary");self:StyleActionButton(u.softResStart,"primary");self:StyleActionButton(u.finish,"danger")
    u.start:SetText(self.state and "Open Loot Council" or "Loot Council")
    u.start:SetEnabled(not self.demo and not self.recoveryPending and (self.state~=nil or self:IsLeader()))
    local c=self:RaidSettings();local names={}
    for name in pairs(c.council) do names[#names+1]=name end
    if self.state and c.master and not c.masterBlocked and not c.council[c.master] then names[#names+1]=c.master end
    table.sort(names)
    local profile=self:RaidProfileLabel()
    local members={}
    for i=1,math.min(2,#names) do members[#members+1]=self:DisplayName(names[i]) end
    local memberSummary=#names>0 and (table.concat(members,", ")..(#names>2 and (" +"..(#names-2).." more • Council tab") or "")) or "No council members configured."
    if u.lootCouncilStartSummary then
        u.lootCouncilStartSummary:SetText("Raid profile: "..profile.."\n"..c.responseDuration.." seconds to respond | "..#names.." council members\nMaster Looter: "..(c.master and self:FullDisplayName(c.master) or "Raid Leader"))
    end
    u.raidSetupSummary:SetMaxLines(6)
    u.raidSetupSummary:SetText((self.state and "Active session" or "Next session").." | Profile: "..profile..
        "\nResponse timer: "..c.responseDuration.."s | Council: "..#names..
        " | Collection: "..(c.lootConfiguration.collection and "Quality Rules" or "Off")..
        "\nMaster Looter: "..(c.master and self:FullDisplayName(c.master) or "Raid Leader")..
        " | Automatic awards: "..(c.lootConfiguration.automatic and "On" or "Off")..
        "\n"..memberSummary)
end

-- A separate read-only canvas: opening or comparing layouts never creates a
-- session, sends packets, or replaces any real loot/response windows.
function A:BuildLayoutPreview(u,window,text,button,dropdown)
    local f=window("NauseRaidToolsLayoutPreview","Layout Preview",760,430,true);u.layoutPreview=f
    f.modePicker=button(f,"Full",20,-46,180,function() end)
    dropdown(f.modePicker,{{"Full","Full"},{"Compact","Compact"}},function(mode)
        f.mode=mode;A:RenderLayoutPreview()
    end)
    f.notice=text(f,"Sample content only. No session is started.",11,214,-53,500)
    f.canvas=CreateFrame("Frame",nil,f);f.canvas:SetPoint("TOPLEFT",20,-90);f.canvas:SetSize(720,270)
    f.objects={}
    f.apply=button(f,"Use This Layout",20,-388,200,function()
        if A:SetLootWindowLayout(f.kind,f.mode) then f:Hide() end
    end)
    f.close=button(f,"Close",540,-388,200,function() f:Hide() end)
    A:StyleActionButton(f.apply,"primary")
    f.explanation=text(f,"Compare modes here. Your saved layout changes only with Use This Layout.",10,20,-360,720)
    f:HookScript("OnHide",function() A:CloseSettingsDropdown() end)
    -- Store builders on the canvas; all sample controls are inert frames.
    f.label=function(parent,value,x,y,width,size)
        local label=text(parent,value,size or 12,x,-y,width);label:SetHeight(22);label:SetMaxLines(1)
        f.objects[#f.objects+1]=label;return label
    end
    f.panel=function(parent,x,y,width,height)
        local panel=CreateFrame("Frame",nil,parent,"BackdropTemplate");A:StylePanel(panel)
        panel:SetPoint("TOPLEFT",x,-y);panel:SetSize(width,height)
        f.objects[#f.objects+1]=panel;return panel
    end
    f.sampleButton=function(parent,value,x,y,width,color)
        local panel=f.panel(parent,x,y,width,26)
        local label=f.label(panel,value,6,5,width-12,11);label:SetJustifyH("CENTER")
        if color then label:SetTextColor(color[1],color[2],color[3]) end
        panel.label=label;panel.nrtPreviewSample=true;return panel
    end
    f.icon=function(parent,x,y,size,texture)
        local icon=parent:CreateTexture(nil,"ARTWORK");icon:SetPoint("TOPLEFT",x,-y);icon:SetSize(size,size)
        icon:SetTexture(texture or "Interface/Icons/INV_Sword_27");f.objects[#f.objects+1]=icon;return icon
    end
end
function A:ShowLayoutPreview(kind)
    if not self:LayoutPreviewDimensions(kind,"Full") then return false end
    self:BuildUI();self:CloseSettingsDropdown()
    local f=self.ui.layoutPreview;f.kind=kind;f.mode=self:LootWindowLayout(kind)
    self:RenderLayoutPreview();f:ClearAllPoints();f:SetPoint("CENTER",UIParent,"CENTER",0,0)
    self:ClampWindowPosition(f);f:Show();self:FocusWindow(f);return true
end
function A:RenderLayoutPreview()
    local f=self.ui and self.ui.layoutPreview;if not f or not f.kind then return end
    local width,height=self:LayoutPreviewDimensions(f.kind,f.mode);if not width then return end
    local choices={};for _,v in ipairs(self:ResponseOptions()) do if v.enabled then choices[#choices+1]=v end end
    if f.kind=="response" then height=height+math.max(0,math.ceil(#choices/3)-2)*34 end
    width=math.min(width,UIParent:GetWidth()-32);height=math.min(height+48,UIParent:GetHeight()-32)
    f:SetSize(width,height);self:RefreshWindowChrome(f)
    local names={response="Responses",voting="Voting",timer="Timer"}
    f.title:SetText("Layout Preview | "..names[f.kind].." - "..f.mode)
    f.modePicker:SetText(f.mode);f.notice:SetWidth(width-234)
    f.canvas:SetSize(width-40,height-174)
    f.apply:ClearAllPoints();f.apply:SetPoint("BOTTOMLEFT",20,16)
    f.close:ClearAllPoints();f.close:SetPoint("BOTTOMRIGHT",-20,16)
    f.explanation:ClearAllPoints();f.explanation:SetPoint("BOTTOMLEFT",20,48);f.explanation:SetWidth(width-40)
    for _,object in ipairs(f.objects) do object:Hide() end
    -- Reuse a bounded set of sample canvases rather than allocating every switch.
    local key=f.kind..":"..f.mode..":"..#choices
    f.surfaces=f.surfaces or {}
    local surface=f.surfaces[key]
    if not surface then surface=CreateFrame("Frame",nil,f.canvas);f.surfaces[key]=surface end
    for _,other in pairs(f.surfaces) do other:Hide() end
    surface:Show();surface:SetAllPoints(f.canvas)
    local w=f.canvas:GetWidth();local compact=f.mode=="Compact"
    -- Old children stay hidden; sample rows are pooled by draw order.
    f.pool=f.pool or {};local poolKey=key..":"..width
    if f.pool[poolKey] then
        for _,object in ipairs(f.pool[poolKey]) do object:Show() end
        for i,label in ipairs(f.responseLabels and f.responseLabels[poolKey] or {}) do
            local v=choices[i];if v then label:SetText(v.label);label:SetTextColor(self:ResponseRGB(v.id)) end
        end
        return
    end
    local first=#f.objects+1
    local label,panel,icon,sample=f.label,f.panel,f.icon,f.sampleButton
    if f.kind=="response" or f.kind=="voting" then
        for i=1,6 do
            local box=panel(surface,0,(i-1)*(compact and 28 or 36),40,compact and 26 or 34)
            icon(box,5,3,compact and 20 or 28)
        end
        icon(surface,60,4,30)
        label(surface,"|cffa335ee[Sample Sword]|r",100,4,w-110,14)
        label(surface,"Sample item - level 60",100,29,w-110,11)
    end
    if f.kind=="response" then
        local x=60;local body=w-x
        local bar=panel(surface,x,57,body,16);bar:SetBackdropColor(.30,.04,.07,1)
        label(bar,"45s remaining",8,0,body-16,10):SetJustifyH("CENTER")
        if compact then sample(surface,"Add Note",x,82,110)
        else label(surface,"Optional Note",x,86,body,11);panel(surface,x,108,body,28) end
        local y=compact and 116 or 150;local bw=(body-20)/3
        f.responseLabels=f.responseLabels or {};f.responseLabels[poolKey]={}
        for i,v in ipairs(choices) do
            local r,g,b=self:ResponseRGB(v.id)
            local choice=sample(surface,v.label,x+((i-1)%3)*(bw+10),y+math.floor((i-1)/3)*32,bw,{r,g,b})
            f.responseLabels[poolKey][i]=choice.label
        end
    elseif f.kind=="voting" then
        local x=60;local tw=w-(compact and 60 or 336)
        local headings={"Player","Response","Votes","Action"};local xs={0,tw*.40,tw*.67,tw*.80}
        for i,value in ipairs(headings) do label(surface,value,x+xs[i],76,tw*(i==1 and .36 or .18),11) end
        for i,row in ipairs({{"|cffc79c6eWarrior Example|r","BIS","3"},{"|cff69ccf0Mage Example|r","Upgrade","1"},{"|cffffffffPriest Example|r","Off-Spec","0"},{"|cffff7d0aDruid Example|r","Pass","0"}}) do
            local line=panel(surface,x,102+(i-1)*27,tw,26)
            for col,value in ipairs(row) do label(line,value,xs[col]+4,5,tw*(col==1 and .36 or .18),11) end
            sample(line,"Vote",xs[4],0,tw*.19)
        end
        label(surface,"3/4 council voted | Sample ballot",x,226,tw,11)
        if compact then sample(surface,"Compare Gear",x,258,130);sample(surface,"Full History",x+140,258,120)
        else
            local gear=panel(surface,w-260,0,260,180)
            label(gear,"Selected Loot",12,12,236,13);label(gear,"|cffa335eeSample Sword|r",12,44,236)
            label(gear,"One-Hand | Sword",12,72,236,11);label(gear,"+ Strength | + Stamina",12,100,236,11)
            local history=panel(surface,w-260,192,260,130)
            label(history,"Player Loot History",12,12,236,13);label(history,"Sample previous award",12,48,236,11)
        end
    else
        label(surface,"Item",0,0,w*.5,11)
        label(surface,"Trade Time",compact and w-96 or w-248,0,105,11)
        if not compact then label(surface,"Holder / Winner",w-132,0,132,11) end
        local sampleNames=compact and {"Sample Sword","Sample Legplates"} or {"Sample Sword","Sample Legplates","Sample Ring"}
        for i,name in ipairs(sampleNames) do
            local line=panel(surface,0,28+(i-1)*44,w,40);icon(line,4,4,30)
            label(line,"|cffa335ee["..name.."]|r",42,9,compact and w-150 or w-300,11)
            local bar=panel(line,compact and w-94 or w-248,11,90,16)
            bar:SetBackdropColor(i==1 and .35 or .05,i==1 and .12 or .27,.08,1)
            label(bar,i==1 and "04:30" or "1:25:00",4,0,82,10):SetJustifyH("CENTER")
            if not compact then label(line,"Warrior Example",w-132,8,128,11):SetTextColor(.78,.61,.43) end
        end
    end
    local built={};for i=first,#f.objects do built[#built+1]=f.objects[i] end;f.pool[poolKey]=built
end

-- Track only edited Apply/Save fields; ordinary toggles already save immediately.
function A:PendingSettingsChanges(page)
    local u=self.ui;local changes={};if not u then return changes end
    local function add(control,kind,value,previous,extra)
        if not control then return end
        local edited=control.nrtSettingsDirty==true or control:HasFocus()==true
        if edited and value~=previous then
            control.nrtSettingsDirty=true
            changes[#changes+1]={control=control,kind=kind,value=value,previous=previous,extra=extra}
        elseif value==previous then control.nrtSettingsDirty=false;control.nrtSettingsResponseID=nil end
    end
    if page=="Raid Tools" and u.autoInviteKeyword then
        local raw=u.autoInviteKeyword:GetText();local value=raw:match("^%s*(.-)%s*$"):lower()
        add(u.autoInviteKeyword,"keyword",value,self:AutoInviteSettings().keyword)
    elseif page=="Responses" and u.responseEditor then
        add(u.responseSeconds,"timer",tonumber(u.responseSeconds:GetText()) or u.responseSeconds:GetText(),self:RaidSettings().responseDuration)
        for i,row in ipairs(u.responseEditor) do
            local v=self:ResponseOptions()[i]
            if v then add(row.label,"response",row.label:GetText(),v.label,{index=i,id=row.label.nrtSettingsResponseID or v.id}) end
        end
    elseif page=="Alerts" and u.warningEarly then
        local c=self:WarningSettings()
        add(u.warningEarly,"early",tonumber(u.warningEarly:GetText()) or u.warningEarly:GetText(),c.early/60)
        add(u.warningUrgent,"urgent",tonumber(u.warningUrgent:GetText()) or u.warningUrgent:GetText(),c.urgent/60)
    end
    return changes
end
function A:PromptSettingsNavigation(target)
    local u=self.ui;if not u.settingsUnsaved then return false end
    if u.settingsNavigationContext then self:FocusWindow(u.settingsUnsaved);return true end
    local changes=self:PendingSettingsChanges(self.settingsPage)
    if #changes==0 then return false end
    self:CloseSettingsDropdown()
    local labels,seen={},{}
    local titles={keyword="Whisper Keyword",timer="Response Timer",response="Response Names",early="Warning Timing",urgent="Warning Timing"}
    local shared=false
    for _,change in ipairs(changes) do
        local label=titles[change.kind]
        if not seen[label] then labels[#labels+1]=label;seen[label]=true end
        if change.kind~="keyword" then shared=true end
        change.control:ClearFocus()
    end
    u.settingsNavigationContext={from=self.settingsPage,target=target,changes=changes,shared=shared,
        sid=self.state and self.state.id or false,revision=self:RaidConfigurationRevision(),owner=self:Name("player") or self.me or "local"}
    u.settingsUnsavedBody:SetText("Save your changes before opening "..(target=="Profiles" and "Raid Profiles" or target).."?\n\n"..table.concat(labels,", ").."\n\nDiscard keeps your currently saved values. Keep Editing returns to your draft.")
    u.settingsUnsavedError:SetText("")
    u.settingsUnsaved:ClearAllPoints();u.settingsUnsaved:SetPoint("CENTER",u.settingsHub,"CENTER",0,0)
    u.settingsUnsaved:Show();self:FocusWindow(u.settingsUnsaved);return true
end
function A:SavePendingSettings(context)
    if context.owner~=(self:Name("player") or self.me or "local") then return false,"Your character changed. Keep editing and review these fields." end
    if context.shared and (context.sid~=(self.state and self.state.id or false) or context.revision~=self:RaidConfigurationRevision()) then return false,"Raid settings changed while this prompt was open. Keep editing and review your changes." end
    if context.shared and not self:CanConfigureRaid() then return false,"Only the Raid Leader can apply these raid settings." end
    local options=self.Copy(self:ResponseOptions());local warning=self:WarningSettings();local rename,timer,alerts,keyword
    for _,change in ipairs(context.changes) do
        local value=change.value
        if change.kind=="keyword" then
            if self:AutoInviteSettings().keyword~=change.previous then return false,"The saved keyword changed. Keep editing and review it before saving." end
            if type(value)~="string" or #value<1 or #value>32 or value:find("[%s|%c]") then return false,"Use one word of 1-32 characters for the whisper keyword." end
            keyword=value
        elseif change.kind=="timer" then
            if not self:ValidResponseDuration(value) then return false,"Response time must be a whole number from 5 to 600 seconds." end
            timer=value
        elseif change.kind=="response" then
            local option=options[change.extra.index]
            if not self:ResponseConfigEditable() or not option or option.id~=change.extra.id or option.id==6 or option.transmog then return false,"Response choices changed or are locked. Keep editing and review the names." end
            option.label=value;rename=true
        elseif change.kind=="early" or change.kind=="urgent" then
            if type(value)~="number" then return false,"Warning timing must use whole minutes." end
            warning[change.kind]=value*60;alerts=true
        end
    end
    if rename and not self:CleanResponses(options) then return false,"Response names must be unique and 1-18 characters long." end
    if alerts and not self:CleanWarningSettings(warning) then return false,"Early warning: 2-120 whole minutes. Urgent warning: at least 1 minute and below early." end
    if keyword and not self:SetAutoInviteSetting("keyword",keyword) then return false,"The whisper keyword could not be saved." end
    if rename and self:Act("responseOptions",{options=options,expectedRevision=self.state and self.state.responseConfigRevision or 0})==false then return false,"Response names could not be applied. Keep editing to review them." end
    if timer and self:Act("responseDuration",{duration=timer})==false then return false,"The response timer could not be applied." end
    if alerts and not self:ApplyWarningSettings(warning) then return false,"Warning timing could not be applied." end
    return true
end
function A:ResolveSettingsNavigation(action)
    local u=self.ui;local context=u and u.settingsNavigationContext
    if not context then return false end
    if action=="keep" then u.settingsUnsaved:Hide();return true end
    if action~="save" and action~="discard" then return false end
    if action=="save" then
        local ok,why=self:SavePendingSettings(context)
        if not ok then u.settingsUnsavedError:SetText(why);self:FocusWindow(u.settingsUnsaved);return false end
    end
    for _,change in ipairs(context.changes) do change.control.nrtSettingsDirty=false;change.control.nrtSettingsResponseID=nil;change.control:ClearFocus() end
    u.settingsNavigationContext=nil;u.settingsUnsaved:Hide()
    self.settingsNavigationBypass=true;self:RenderSettings();self:SelectSettingsPage(context.target);self.settingsNavigationBypass=nil
    return true
end

function A:SettingsFeedback(message,page)
    if not self.ui or not self.ui.settingsStatus then return end
    self.settingsFeedback={message=message,page=page or self.settingsPage,time=self.Client:Uptime()}
    self:RefreshSettingsContext()
end
function A:SettingsSaveHint(page)
    local u=self.ui
    if not u.responseEditor or not u.autoInviteKeyword then return "Changes save automatically. Fields with Save or Apply buttons need that action to take effect." end
    if page=="Responses" then
        if tonumber(u.responseSeconds:GetText())~=self:RaidSettings().responseDuration then return "Unsaved timer - choose Apply Timer." end
        for i,r in ipairs(u.responseEditor or {}) do
            local v=self:ResponseOptions()[i]
            if v and r.label:HasFocus()==true and r.label:GetText()~=v.label then return "Unsaved response name - choose Rename." end
        end
    elseif page=="Alerts" then
        local c=self:WarningSettings()
        if tonumber(u.warningEarly:GetText())~=c.early/60 or tonumber(u.warningUrgent:GetText())~=c.urgent/60 then return "Unsaved warning timing - choose Apply Thresholds." end
    elseif page=="Raid Tools" then
        if u.autoInviteKeyword:GetText()~=self:AutoInviteSettings().keyword then
            return "Unsaved whisper keyword - choose Save. Saved keyword: "..self:AutoInviteSettings().keyword.."."
        end
    end
    local feedback=self.settingsFeedback
    if feedback and feedback.page==page and self.Client:Uptime()-feedback.time<15 then
        return feedback.message..(page=="Raid Tools" and (" Saved keyword: "..self:AutoInviteSettings().keyword..".") or "")
    end
    if page=="Raid Tools" then return "Saved whisper keyword: "..self:AutoInviteSettings().keyword..". Toggles save automatically; choose Save to change the keyword." end
    if page=="Profiles" then return "Save Profile keeps the current raid setup. Load Profile applies the selected setup." end
    if page=="Advanced" then return self:TestBannerText()..". Use End Test to finish; closing windows keeps it running." end
    if page=="Session" then return "Choose a loot system to start or open its session. Personal display preferences stay separate." end
    if page=="Responses" then return "Choices: raid settings. Colours: personal. Toggles save automatically; timer and names require Apply or Rename." end
    return "Changes save automatically. Fields with Save or Apply buttons need that action to take effect."
end

local sharedSettingsPages={Session=true,["Loot Configuration"]=true,Responses=true,Council=true,Alerts=true,Announcements=true,Profiles=true}
function A:RefreshSettingsContext()
    local u,s=self.ui,self.state
    if not u or not u.settingsStatus or not u.settingsAccess then return end
    self.refreshingSettingsContext=true
    local page=self.settingsPage or "Session"
    local role=self:IsLeader() and (self:IsGameLeader() and "Raid Leader" or "Loot Session Host") or self:IsMaster() and "Master Looter" or self:IsCouncil() and "Council" or "Raider"
    local context=not s and "Editing Saved Raid Setup" or
        ((self.demo and (self.groupTest and "Group Test" or "Solo Test") or "Active Session").." · "..role)
    local personal=page=="Display" or page=="Raid Tools"
    local label=personal and "Personal Settings" or page=="Advanced" and "Addon Tools" or (not s and "Saved Raid Setup" or context)
    local softRes=self.SoftRes and self.SoftRes.session
    if softRes and not personal and page~="Advanced" then
        if page=="Session" then label="Active SoftRes Session | Host: "..self:FullDisplayName(softRes.owner)
        else label="Saved Loot Council Setup | SoftRes Session Active" end
    end
    if page=="Responses" then label=label.." | Response Colours Are Personal" end
    if page=="Raid Tools" then label=label.." | Group Actions Follow Your Raid Role" end
    u.settingsStatus:SetText(label)
    local notice=""
    if s and sharedSettingsPages[page] then
        if not self:CanConfigureRaid() then
            notice=page=="Responses" and "View only — Raid Leader controls raid settings. Your response colours remain editable."
                or "View only — Raid Leader controls these settings."
        elseif page=="Responses" and not self:ResponseConfigEditable() then
            notice="Response choices are locked during active rounds. Your response colours remain editable."
        elseif (page=="Council" or page=="Profiles") and self:VotingLocked() then
            notice=page=="Council" and (s.groupTest and "Voting rules are locked during active rounds."
                or "Council membership and voting rules are locked during active rounds.")
                or "Profile changes are locked during active rounds."
        end
    end
    if notice=="" then notice=self:SettingsSaveHint(page) end
    local shown=notice~=""
    if u.settingsHasNotice~=shown then u.settingsLayoutKey=nil end
    u.settingsHasNotice=shown
    u.settingsAccess:SetText(notice);u.settingsAccess:SetShown(shown)
    self.refreshingSettingsContext=nil
end

function A:RenderRecoveryPreview()
    local u=self.ui
    if not u or not u.takeOverStatus then return end
    local status, deliveries=self:RecoveryPreview()
    local retry=self.recoveryFailed and self:IsLeader() and not self.recovery
    u.takeOverStatus:SetText(status)
    u.takeOverSession:SetText(retry and "Retry Recovery" or "Take Over Loot Session")
    u.takeOverSession:SetEnabled(retry and true or self:CanTakeOverSession()==true)
    u.reviewRecoveredLoot:SetShown(deliveries and deliveries>0 and self:CanViewLoot() or false)
end

function A:ToggleCouncilTest()
    local sr=type(NauseSoftReserve)=="table" and NauseSoftReserve
    if sr and sr.session then self:Print("End the SoftRes session or test before starting a Loot Council test.");return false end
    if self.demo then self:LeaveTest();return true end
    if self.state or self.recoveryPending then self:Print("End the current session or recovery before starting a Loot Council test.");return false end
    self:StartDemo();return self.demo==true and self.state~=nil
end
function A:ActiveTestContext()
    local sr=self.SoftRes
    if sr and sr.test then return "SoftRes",sr.testGroup==true,(sr.session and sr.session.owner) or self.me end
    if self.demo then return "Loot Council",self.groupTest==true,(self.state and self.state.leader) or self.leader or self.me end
    local board=self.assignmentBoard
    if board and board.test then return "Assignments",true,board.owner end
    local f=self.ui and self.ui.assignments
    if f and f.practice and self.assignmentPracticeBoard then return "Assignments",false,self.me end
end
function A:TestBannerText()
    local kind,group,owner=self:ActiveTestContext()
    if not kind then return "No test running. Closing a window does not end a test." end
    return (group and "Group Test" or "Solo Test").." | "..kind.." | Host: "..self:FullDisplayName(owner)
end
function A:EndActiveTest()
    local kind,group,owner=self:ActiveTestContext()
    if not kind or (group and owner~=self.me) or self.Client:Combat() then return false end
    local result
    if kind=="SoftRes" then result=self.SoftRes:StopTest()
    elseif kind=="Loot Council" then result=self:LeaveTest()
    elseif group then result=self:EndAssignmentTest()
    else
        local u=self.ui;u.assignments.practice=false;u.myAssignments.practice=false
        u.assignments:Hide();u.myAssignments:Hide();self.assignmentPracticeBoard=nil;self.assignmentPracticePlayers=nil
        result=true
    end
    self:RefreshTestControls();self:RefreshSettingsContext();return result
end

function A:RefreshTestControls()
    local u=self.ui;if not u then return end
    local sr=type(NauseSoftReserve)=="table" and NauseSoftReserve
    local srTest=sr and sr.test==true
    if u.testModeStatus then
        local kind,group,owner=self:ActiveTestContext()
        u.testModeStatus:SetText(self:TestBannerText())
        u.endActiveTest:SetShown(kind~=nil);u.endActiveTest:SetEnabled(kind~=nil and (not group or owner==self.me) and not self.Client:Combat())
        self:SetControlReason(u.endActiveTest,self.Client:Combat() and "End the test after combat." or "Only the hosting group leader can end this shared test.")
    end
    local councilTest=self.demo and not srTest
    local idle=not self.state and not self.demo and not self.recoveryPending and not (sr and sr.session)
    if u.lootCouncilTest then
        u.lootCouncilTest:SetText(councilTest and "End Loot Council test" or "Start Loot Council test")
        u.lootCouncilTest:SetEnabled(councilTest or (idle and not self.Client:Combat()))
    end
    if u.softResTest then
        u.softResTest:SetText(srTest and "End SoftRes test" or "Start SoftRes test")
        u.softResTest:SetEnabled(srTest or (idle and not self.Client:Combat()))
    end
end
function A:RenderSettingsPresentation()
    self:RefreshTestControls()
    local u,s=self.ui,self.state
    if u.textSizePicker and self.UITextSize then u.textSizePicker:SetText(self:UITextSize()) end
    if u.minimapButtonToggle and self.MinimapButtonSettings then switchValue(u.minimapButtonToggle,self:MinimapButtonSettings().visible) end
    self:RefreshSettingsContext()
    local announcements=self:AnnouncementSettings()
    for key,control in pairs(u.announcementToggles) do
        control:SetEnabled(self:CanConfigureRaid() and not self.recoveryPending)
        switchValue(control,announcements[key])
    end
    local assistant=self:RaidSettings().recoveryAssistant
    u.recoveryAssistant:SetText(assistant and self:PlayerLabel(assistant) or "No Raid Assistant selected")
    u.recoveryAssistant:SetEnabled(self.Client:InRaid() and not self.demo and self:IsLeader() and not self.recoveryPending)
    self:SetControlReason(u.start,"Only the group leader can start Loot Council. End a test or recovery first.")
    self:SetControlReason(u.softResStart,"Only the group leader can start SoftRes. End the current Loot Council session or test first.")
    self:SetControlReason(u.recoveryAssistant,"Choose a backup during a normal raid as Raid Leader; unavailable in tests or recovery.")
    self:SetControlReason(u.applyResponseTimer,"Only the Raid Leader can change the response timer during a session.")
    self:SetControlReason(u.warningApply,"Only the Raid Leader can change raid warning timing.")
    self:SetControlReason(u.resetOneWindow,"Choose a window from the list first.")
    self:RenderRecoveryPreview()
    switchValue(u.lootOpen,self:LootWindowAutoOpen());u.lootOpen:SetEnabled(true)
    u.responseLayoutPicker:SetText(self:LootWindowLayout("response"))
    u.votingLayoutPicker:SetText(self:LootWindowLayout("voting"))
    u.timerLayoutPicker:SetText(self:LootWindowLayout("timer"))
    u.resetOneWindow:SetEnabled(u.selectedResetWindow~=nil)
    u.responseEditNotice:SetText(not s and "Saved raid setup • edit choices for your next session as Raid Leader. Personal colours remain separate." or self:ResponseConfigEditable() and "Raid Leader controls • names, order and visibility apply to future response rounds." or self:IsLeader() and "Raid Leader only • choices are locked during active rounds. Finish or reset them before editing." or "View only • the Raid Leader controls names, order and visibility.")
    switchValue(u.lootPanels.timer.auto,s and s.autoCollect~=false or not s)
    switchValue(u.selfVotes,self:RaidSettings().selfVotes)
    local cfg=self:WarningSettings();switchValue(u.warningTrade,cfg.trade);switchValue(u.warningSound,cfg.sound);switchValue(u.lockWindows,self:WindowPositionsLocked());u.lockWindows:SetEnabled(true);u.resetWindows:SetEnabled(true)
    local rules=self:RaidSettings().rules
    u.ruleLimit:SetText(rules.limit..(rules.limit==1 and " Candidate" or " Candidates"))
    local labels={immediate="Immediately",own="After your vote",closed="After award"}
    u.ruleVisibility:SetText(labels[rules.visibility] or "After award")
    u.ruleNames:SetText(rules.names and "Show voter names" or "Totals only")
    for i,r in ipairs(u.responseEditor) do
        local v=self:ResponseOptions()[i]
        if v then switchValue(r.enabled,v.enabled);r.color:SetText(v.label) end
    end
    u.itemToolsButton:SetShown(self:IsMaster());if not self:IsMaster() then u.itemTools:Hide() end
    self:RenderRaidSetupSummary()
    self:LayoutSettings()
end

function A:SelectSettingsPage(name)
    if not self.ui or not self.ui.settingsPages then return end
    local layoutReady=self.ui.settingsLayoutKey~=nil
    if name=="Raid Profiles" then name="Profiles" end
    if name=="Master Loot" then name="Council" elseif name=="General" then name="Session" elseif name=="Tools" then name="Advanced" end
    if not self.ui.settingsPages[name] then name="Session" end
    if name~=self.settingsPage and not self.settingsNavigationBypass and self:PromptSettingsNavigation(name) then return false end
    self:CloseSettingsDropdown()
    for key,page in pairs(self.ui.settingsPages) do
        page:SetShown(key==name);local tab=self.ui.settingsTabs[key]
        tab:SetText(key=="Profiles" and "Raid Profiles" or key);tab.accent:SetShown(key==name);tab:SetBackdropColor(0.075,0.08,0.095,1)
    end
    self.ui.settingsHeading:SetText(name=="Profiles" and "Raid Profiles" or name);self.ui.settingsDescription:SetText(pageDescriptions[name])
    self.settingsPage=name
    self:RefreshTestControls()
    self:RefreshSettingsContext()
    if layoutReady then self:LayoutSettings() end
end
function A:ShowSettings()
    self:BuildUI();self:Render();self.ui.settingsHub:Show()
end
function A:RenderSettings()
    if not self.ui or not self.ui.settingsHub then return end
    if not self.ui.settingsHub:IsShown() then return end
    local u,cfg=self.ui,self:WarningSettings()
    self:PendingSettingsChanges("Raid Tools");self:PendingSettingsChanges("Responses");self:PendingSettingsChanges("Alerts")
    if u.responseSeconds.nrtSettingsDirty~=true and u.responseSeconds:HasFocus()~=true then u.responseSeconds:SetText(tostring(self:RaidSettings().responseDuration)) end
    local invites=self:AutoInviteSettings()
    for key,control in pairs(u.autoInviteToggles or {}) do switchValue(control,invites[key]) end
    if u.autoInviteKeyword and u.autoInviteKeyword.nrtSettingsDirty~=true and not u.autoInviteKeyword:HasFocus() then u.autoInviteKeyword:SetText(invites.keyword) end
    if u.autoInviteStatus then u.autoInviteStatus:SetText(self:AutoInviteStatusText()) end
    local reminders=self:BuffReminderSettings()
    for key,control in pairs(u.buffReminderToggles or {}) do switchValue(control,reminders[key]) end
    local raidChecks=self:RaidCheckSettings()
    for key,control in pairs(u.raidCheckOptionToggles or {}) do switchValue(control,raidChecks[key]) end
    self:RenderMasterSettings()
    local options,editable=self:ResponseOptions(),self:ResponseConfigEditable()
    local transmog,customTransmog
    for i,row in ipairs(u.responseEditor or {}) do
        local option=options[i]
        for _,control in pairs(row) do control:SetShown(option~=nil);control:SetEnabled(editable and option and option.id~=6) end
        if option then
            if option.transmog then transmog=true
            elseif option.label:lower()=="transmog" then customTransmog=true end
            if row.label.nrtSettingsDirty~=true and row.label:HasFocus()~=true then row.label:SetText(option.label) end
            if option.transmog then row.label:SetEnabled(false);row.save:SetEnabled(false) end
            row.color:SetEnabled(true)
            local red,green,blue=self:ResponseRGB(option.id)
            row.color.swatch:SetColorTexture(red,green,blue,1)
            switchValue(row.enabled,option.enabled)
            self:RefreshCrossButton(row.delete)
            row.up:SetEnabled(editable and option.id~=6 and i>1)
            row.down:SetEnabled(editable and option.id~=6 and i<#options-1)
        end
    end
    if u.addResponse then
        u.addResponse:SetEnabled(editable and #options<9)
        u.addTransmogResponse:SetEnabled(editable and not transmog and (#options<9 or customTransmog))
        u.resetResponses:SetEnabled(editable)
    end

    u.lootPanels.timer.auto:SetEnabled(self:CanConfigureRaid())
    if not self.state then switchValue(u.lootPanels.timer.auto,self:LootConfiguration().collection) end
    switchValue(u.warningTrade,cfg.trade)
    switchValue(u.warningSound,cfg.sound)
    if u.warningEarly.nrtSettingsDirty~=true and u.warningEarly:HasFocus()~=true then u.warningEarly:SetText(tostring(cfg.early/60)) end
    if u.warningUrgent.nrtSettingsDirty~=true and u.warningUrgent:HasFocus()~=true then u.warningUrgent:SetText(tostring(cfg.urgent/60)) end
    for _,control in ipairs({u.warningTrade,u.warningSound,u.warningEarly,u.warningUrgent,u.warningApply}) do control:SetEnabled(self:CanConfigureRaid()) end
    self:RenderSettingsPresentation()
    self:RenderLootConfigurationUI()
    self:RefreshRaidMemberPickers()
    self:RefreshSettingsDropdowns()
    return true
end
function A:RenderAddonCheck()
    if not self.ui then return end
    local u=self.ui
    if not self:IsLootController() then u.checkWindow:Hide();return end
    if not u.checkWindow:IsShown() then return end
    local master,council,present,total,assistant,assistantText=self:LootCheckRoles()
    u.checkRoles[1]:SetText("In-game Master Looter: "..master)
    u.checkRoles[2]:SetText("Council online: "..present.." / "..total)
    u.checkRoles[3]:SetText("Backup Raid Assistant: "..assistantText)
    u.checkRoles[4]:SetText("Recovery copy: "..self:LootCheckRecoveryStatus())
    local names,detected,ready={},0,0
    for name in pairs(self.roster) do names[#names+1]=name end
    local fresh=self:AddonCheckFresh()
    local matching={}
    for _,name in ipairs(names) do matching[name]=fresh and self:AddonMemberStatus(name)=="Ready" or false end
    table.sort(names,function(a,b)
        if matching[a]~=matching[b] then return not matching[a] end
        return a<b
    end)
    u.checkExpected:SetText("v"..self.version)
    for i,row in ipairs(u.checkRows) do
        local name=names[i]
        row:SetShown(name~=nil);row.member=name
        if name then
            local entry=self.addonCheck and self.addonCheck.members[name]
            local known=fresh and entry and entry.version~=nil
            local status,detail=self:AddonMemberStatus(name)
            local correct=fresh and status=="Ready"
            if known then detected=detected+1 end
            if correct then ready=ready+1 end
            local role=council[name] and "Council" or ""
            if name==assistant then role=role=="" and "Backup" or role..", Backup" end
            row.player:SetText(self:FullDisplayName(name)..(role=="" and "" or " ("..role..")"))
            row.addon:SetText(status)
            row.version:SetText(known and ("v"..entry.version) or "—")
            local red,green=correct and 0.3 or 1,correct and 0.85 or 0.3
            row.addon:SetTextColor(red,green,correct and 0.45 or 0.3)
            row.version:SetTextColor(red,green,correct and 0.45 or 0.3)
            row.detail=detail..(known and ("\nProtocol: "..entry.wire) or "")
        end
    end
    u.checkChild:SetHeight(math.max(400,#names*24))
    local offset=u.checkScroll:GetVerticalScroll()
    if type(offset)=="number" then u.checkScroll:SetVerticalScroll(math.max(0,math.min(offset,math.max(0,#names*24-math.max(1,u.checkWindow:GetHeight()-226))))) end
    local state=not self.addonCheck and "Run a check" or (not fresh and "Refresh needed" or (ready.." matching"))
    u.checkSummary:SetText(detected.." of "..#names.." replied | "..state)
    local stamp=self:IsLeader() and self.lastAddonProbe or self.lastAddonCheckRequest
    u.recheck:SetEnabled(not self.demo and A.Client:Uptime()-(stamp or -10)>=5)
end

function A:RenderTradeAlerts(show)
    if not self.ui then self:BuildUI() end
    if not self.ui.tradeAlerts then return end
    local lines={}
    for key,notice in pairs(self.tradeNotices or {}) do
        local entry=self.state and notice.sid==self.state.id and self:TrackedByGUID(notice.guid)
        if not entry or not self:CanReceiveTradeWarning(entry) or entry.holder~=notice.holder or A.Client:Uptime()>notice.expires or not self:WarningSettings().trade then
            self.tradeNotices[key]=nil
        else
            local remaining,status=self:TradeRemaining(entry)
            local item=entry.item and self:ItemByID(entry.item)
            local label=type(remaining)=="number" and remaining>0 and ("~"..math.ceil(remaining/60).." min remaining") or "Timer unavailable — awaiting holder"
            lines[#lines+1]={remaining=remaining or math.huge,text=(notice.level=="urgent" and "URGENT: " or "Trade reminder: ")..entry.link.."\n"..label.." | Holder: "..self:FullDisplayName(entry.holder).." | Winner: "..(item and self:FullDisplayName(item.winner) or "Awaiting award")}
        end
    end
    table.sort(lines,function(a,b) return a.remaining<b.remaining end)
    local text={}
    for i=1,math.min(4,#lines) do text[#text+1]=lines[i].text end
    if #lines>4 then text[#text+1]="And "..(#lines-4).." more; open Loot / Trade." end
    self.ui.tradeAlertText:SetText(table.concat(text,"\n\n"))
    self.ui.tradeAlertChild:SetHeight(math.max(185,self.ui.tradeAlertText:GetStringHeight()+20))
    if show then self.ui.tradeAlertScroll:SetVerticalScroll(0) end
    if #lines==0 then self.ui.tradeAlerts:Hide() elseif show then self.ui.tradeAlerts:Show() end
end

A.confirmationDialogs["NAUSERAIDTOOLS_DELETE_RESPONSE"]={text="Delete this response from future items? Existing rounds and history keep their recorded responses.",button1="Delete",button2="Cancel",timeout=0,whileDead=true,hideOnEscape=true,
    OnAccept=function(dialog)
        local c=dialog.data
        if not c or c.sid~=(A.state and A.state.id or false) or c.revision~=A:RaidConfigurationRevision() then return end
        for i,v in ipairs(A:ResponseOptions()) do if v.id==c.id then A:EditResponse(i,"delete");return end end
    end}
A.confirmationDialogs["NAUSERAIDTOOLS_RESET_RESPONSES"]={text="Restore BIS, Upgrade, Minor Upgrade, Off-Spec, PvP and Pass for future items?",button1="Restore",button2="Cancel",timeout=0,whileDead=true,hideOnEscape=true,
    OnAccept=function(dialog) local c=dialog.data;if c and c.sid==(A.state and A.state.id or false) and c.revision==A:RaidConfigurationRevision() then A:EditResponse(0,"reset") end end}

function A:BuildPersonalColorUI(u,window,text,button,edit)
    u.personalColor=window("NauseRaidToolsPersonalColor","Response Colour",500,340,true)
    local f=u.personalColor;f:SetFrameStrata("FULLSCREEN_DIALOG")
    text(f,"Personal colours save automatically. Cancel restores your previous colour.",11,20,-47,460)
    u.personalColorChannels={}
    -- Use the game's colour-wheel interaction inside our own dark dialog.
    local wheel=CreateFrame("ColorSelect",nil,f)
    wheel:SetPoint("TOPLEFT",20,-76);wheel:SetSize(260,200)
    wheel:EnableMouse(true)
    local hues=wheel:CreateTexture(nil,"ARTWORK")
    hues:SetPoint("TOPLEFT",0,0);hues:SetSize(200,200)
    wheel:SetColorWheelTexture(hues)
    -- Clip the generated wheel itself so no coloured edge can show outside
    -- the circle when the dialog is drawn at a fractional UI scale.
    local mask=wheel:CreateMaskTexture(nil,"ARTWORK")
    mask:SetTexture("Interface/CHARACTERFRAME/TempPortraitAlphaMask","CLAMPTOBLACKADDITIVE","CLAMPTOBLACKADDITIVE")
    mask:SetPoint("CENTER",hues,"CENTER",0,0);mask:SetSize(196,196)
    if hues.SetSnapToPixelGrid then hues:SetSnapToPixelGrid(false) end
    if hues.SetTexelSnappingBias then hues:SetTexelSnappingBias(0) end
    if mask.SetSnapToPixelGrid then mask:SetSnapToPixelGrid(false) end
    if mask.SetTexelSnappingBias then mask:SetTexelSnappingBias(0) end
    hues:AddMaskTexture(mask)
    u.personalColorMask=mask
    local marker=wheel:CreateTexture(nil,"OVERLAY")
    marker:SetTexture("Interface/Buttons/UI-ColorPicker-Buttons")
    marker:SetSize(10,10);marker:SetTexCoord(0,0.15625,0,0.625)
    wheel:SetColorWheelThumbTexture(marker)
    local brightness=wheel:CreateTexture(nil,"ARTWORK")
    brightness:SetPoint("TOPLEFT",224,0);brightness:SetSize(24,200)
    wheel:SetColorValueTexture(brightness)
    local thumb=wheel:CreateTexture(nil,"OVERLAY")
    thumb:SetTexture("Interface/Buttons/UI-ColorPicker-Buttons")
    thumb:SetSize(40,14);thumb:SetTexCoord(0.25,1,0,0.875)
    wheel:SetColorValueThumbTexture(thumb)
    wheel:SetScript("OnColorSelect",function(_,red,green,blue)
        local d=A.personalColorDraft
        if not d or d.updating then return end
        d.fromWheel=true
        A:ApplyPersonalPickerRGB(red*255,green*255,blue*255)
        d.fromWheel=nil
    end)
    u.personalColorWheel=wheel
    local preview=CreateFrame("Frame",nil,f,"BackdropTemplate");A:StylePanel(preview)
    preview:SetPoint("TOPLEFT",330,-85);preview:SetSize(130,85)
    u.personalColorPreview=preview:CreateTexture(nil,"ARTWORK")
    u.personalColorPreview:SetPoint("TOPLEFT",5,-5);u.personalColorPreview:SetPoint("BOTTOMRIGHT",-5,5)
    u.personalColorHex=edit(f,330,-214,130,"Hex colour")
    u.personalColorHex:SetMaxLetters(7)
    u.personalColorHex:SetScript("OnTextChanged",function(field) if field:HasFocus()==true then A:ApplyPersonalPickerHex(field:GetText()) end end)
    u.personalColorHex:SetScript("OnEnterPressed",function(field) A:ApplyPersonalPickerHex(field:GetText());field:ClearFocus() end)
    text(f,"Choose a colour on the wheel, then adjust its brightness.",11,330,-254,140)
    u.personalColorKeep=button(f,"Okay",20,-292,220,function()
        if u.personalColorHex:HasFocus()==true and not A:ApplyPersonalPickerHex(u.personalColorHex:GetText()) then return end
        A:FinishPersonalColor(true)
    end)
    u.personalColorCancel=button(f,"Cancel",260,-292,220,function() A:FinishPersonalColor(false) end)
    f.closeButton:SetScript("OnClick",function() A:FinishPersonalColor(false) end)
    f:SetScript("OnHide",function() if A.personalColorDraft then A:FinishPersonalColor(false) end end)
    u.settingsHub:HookScript("OnHide",function() A:FinishPersonalColor(false) end)
end
function A:RenderMasterSettings()
    if not self.ui or not self.ui.masterStatus then return end
    if not self.ui.settingsHub or not self.ui.settingsHub:IsShown() then return end
    local s=self.state
    local name,status
    if not s and self.Client:InGroup() then name,status=self:ReadGameMaster() end
    local pending=self.masterHandoff
    local message
    if self.demo and s then message="Test Master Looter: "..self:FullDisplayName(s.master)
    elseif (s and s.masterBlocked) or status=="pending" or status=="restricted" then
        message="Waiting for WoW’s Master Looter. Loot actions are paused."
    elseif s then
        message="Current Master Looter: "..self:FullDisplayName(s.master)..(s.masterSource=="game" and " (WoW)" or " (Nause)")
    elseif name then
        message="Current Master Looter: "..self:FullDisplayName(name).." (WoW)"
    else
        message="Saved Master Looter: "..self:FullDisplayName(self:RaidSettings().master or "Raid Leader")
    end
    if pending and pending.sid==(s and s.id) and self:IsLeader() and not self.demo then
        message=message.."\n"..(pending.message or ("Waiting for WoW to confirm "..self:FullDisplayName(pending.target).."."))
    end
    self.ui.masterStatus:SetText(message)
    self.ui.masterCouncil:SetText(s and not s.masterBlocked and (self:FullDisplayName(s.master).." is on the council as Master Looter.")
        or "The active Master Looter is automatically on the council.")
end


function A:ShowRaidMemberHelp()
    self:BuildUI()
    self.ui.raidMemberHelp:Show()
    self:FocusWindow(self.ui.raidMemberHelp)
end

function A:ShowRaidSetup(review)
    self:BuildUI()
    if self.state or self.demo or self.recoveryPending then
        self:Print("Use guided setup before starting a normal raid session.");return false
    end
    if self.Client:InGroup() and not self:IsGameLeader() then
        self:Print("Your Raid Leader configures the session. Responses open when loot is queued. Use /nrt responses to reopen them, and Settings > Display for your personal layout.");return false
    end
    self.raidSetupDraft=self:NewRaidSetupDraft()
    self.raidSetupDraft.step=review and 4 or 1
    self.ui.raidSetup.profile:SetText("")
    self:RenderRaidSetup()
    self.ui.raidSetup.window:Show()
    self:FocusWindow(self.ui.raidSetup.window)
    return true
end

function A:BuildRaidSetupUI(u,window,text,button,edit)
    local p={pages={},responses={}}
    u.raidSetup=p
    p.window=window("NauseRaidToolsRaidSetup","Set Up Raid",760,670,true)
    p.heading=text(p.window,"",16,22,-52,710)
    p.notice=text(p.window,"Changes are saved when you choose Save Setup or Start Session.",11,22,-80,710)
    for i=1,4 do
        p.pages[i]=CreateFrame("Frame",nil,p.window)
        p.pages[i]:SetPoint("TOPLEFT",22,-112);p.pages[i]:SetSize(710,450)
    end
    local function picker(page,title,y,choices,apply)
        text(page,title,12,0,-y,690)
        local control=button(page,"",0,-y-23,690,function() end)
        self:BindSettingsDropdown(control,choices,apply,button)
        return control
    end
    p.master=picker(p.pages[1],"Master Looter (uses WoW's current holder when available)",0,
        function() return A:RaidMemberChoices() end,
        function(name)
            local actual=A:ReadGameMaster()
            if actual then A:Print("Change WoW's Master Looter through Council settings or the game loot menu.");return end
            A.raidSetupDraft.settings.master=name;A:RenderRaidSetup()
        end)
    p.council=picker(p.pages[1],"Council members - select a player to add or remove",76,function()
        local choices,seen={},{}
        local draft=A.raidSetupDraft
        for name in pairs(draft.settings.council) do seen[name]=true end
        for name in pairs(A.roster) do seen[name]=true end
        local names={}
        for name in pairs(seen) do names[#names+1]=name end
        table.sort(names)
        for _,name in ipairs(names) do choices[#choices+1]={(draft.settings.council[name] and "Remove " or "Add ")..self:FullDisplayName(name),name} end
        return choices
    end,function(name)
        local council=A.raidSetupDraft.settings.council
        council[name]=not council[name] or nil;A:RenderRaidSetup()
    end)
    p.assistant=picker(p.pages[1],"Optional backup Raid Assistant (must be promoted)",152,function()
        local choices={{"None",false}}
        for _,choice in ipairs(A:RaidMemberChoices()) do
            if A:IsRaidAssistant(choice[2]) then choices[#choices+1]=choice end
        end
        return choices
    end,function(name) A.raidSetupDraft.settings.recoveryAssistant=name or nil;A:RenderRaidSetup() end)
    p.team=text(p.pages[1],"",12,0,-240,690);p.team:SetHeight(175);p.team:SetJustifyV("TOP")

    text(p.pages[2],"Response duration in seconds (5-600)",12,0,0,690)
    p.duration=edit(p.pages[2],0,-24,130,"Seconds")
    p.duration:SetScript("OnTextChanged",function(field)
        if A.raidSetupDraft and not p.rendering then A.raidSetupDraft.settings.responseDuration=tonumber(field:GetText()) end
    end)
    p.duration.hint:Hide()
    for _,column in ipairs({{"Order",0,55},{"Response",66,330},{"Visible",500,76},{"Remove",630,65}}) do
        local heading=text(p.pages[2],column[1],10,column[2],-75,column[3])
        heading:SetTextColor(.66,.61,.49)
    end
    for i=1,9 do
        local index=i
        local y=100+(i-1)*34
        local field=edit(p.pages[2],66,-y,330,"")
        field.hint:Hide()
        field:SetMaxLetters(18)
        field:SetScript("OnTextChanged",function(control)
            local option=A.raidSetupDraft and A.raidSetupDraft.settings.responseOptions[index]
            if option and not p.rendering then option.label=control:GetText() end
        end)
        local up=button(p.pages[2],"",0,-y,22,function() A:EditSetupResponse(index,"up") end)
        local down=button(p.pages[2],"",26,-y,22,function() A:EditSetupResponse(index,"down") end)
        self:StyleRailArrow(up,-1);self:StyleRailArrow(down,1)
        local rename=button(p.pages[2],"Rename",406,-y,70,function()
            if not A:CleanResponses(A.raidSetupDraft.settings.responseOptions) then
                A:Print("Use unique response names of 1-18 bytes and keep at least one enabled response.");return
            end
            field:ClearFocus();A:RenderRaidSetup()
        end)
        field:SetScript("OnEnterPressed",function() rename:Click() end)
        local toggle=button(p.pages[2],"",500,-y,76,function() A:EditSetupResponse(index,"toggle") end)
        switch(toggle)
        local remove=button(p.pages[2],"",640,-y,28,function() A:EditSetupResponse(index,"remove") end)
        self:StyleCrossButton(remove)
        p.responses[i]={field=field,toggle=toggle,up=up,down=down,rename=rename,remove=remove}
    end
    p.addResponse=button(p.pages[2],"Add Response",0,-420,180,function()
        local options=A.Copy(A.raidSetupDraft.settings.responseOptions)
        if A:AddResponseOption(options,false) and A:CleanResponses(options) then
            A.raidSetupDraft.settings.responseOptions=options;A:RenderRaidSetup()
        end
    end)

    p.addTransmog=button(p.pages[2],"Add Transmog",200,-420,220,function()
        local draft=A.raidSetupDraft
        if not draft then return end
        local options=A.Copy(draft.settings.responseOptions)
        local transmogIndex
        for i,option in ipairs(options) do
            if option.transmog then transmogIndex=i;break end
        end
        if transmogIndex then table.remove(options,transmogIndex)
        elseif not A:AddResponseOption(options,true) then return end
        if not A:CleanResponses(options) then
            A:Print("Keep at least one enabled response and Pass, with unique response labels.");return
        end
        draft.settings.responseOptions=options
        A:RenderRaidSetup()
    end)

    text(p.pages[3],"Automatic Council Collection",12,0,0,580)
    text(p.pages[3],"Collect eligible council items, then Queue to open responses.",11,0,-24,580)
    p.collection=button(p.pages[3],"",610,0,76,function()
        local cfg=A.raidSetupDraft.settings.lootConfiguration
        cfg.collection=not cfg.collection;A:RenderRaidSetup()
    end)
    switch(p.collection)
    text(p.pages[3],"Automatic Awards",12,0,-76,580)
    text(p.pages[3],"Send items directly to recipients using your saved assignment rules.",11,0,-100,580)
    p.automatic=button(p.pages[3],"",610,-76,76,function()
        local cfg=A.raidSetupDraft.settings.lootConfiguration
        local proposed=A.Copy(cfg);proposed.automatic=not proposed.automatic
        if not A:CleanLootConfiguration(proposed) then
            A:Print("Set a recipient and reason for saved assignment rules in Loot Configuration before enabling automatic awards.");return
        end
        cfg.automatic=proposed.automatic;A:RenderRaidSetup()
    end)
    switch(p.automatic)
    p.rules={}
    for i=1,6 do
        local index=i
        local y=150+(i-1)*46
        local quality=self:LootQualityLabel(i)
        local label=text(p.pages[3],quality,12,0,-y-7,180)
        label:SetHeight(18);label:SetMaxLines(1)
        local control=button(p.pages[3],"",190,-y,500,function() end)
        control:SetHeight(28)
        self:BindSettingsDropdown(control,function()
            return {{"Leave alone","ignore"},{"Collect for council","council"}}
        end,function(action)
            A.raidSetupDraft.settings.lootConfiguration.rules[index]={action=action,target="",reason="",note=""}
            A:RenderRaidSetup()
        end,button)
        p.rules[i]=control
    end
    text(p.pages[3],"Recipient rules can be configured in Settings > Loot Configuration.",10,0,-430,690)

    p.scroll=self:CreateScrollFrame(p.pages[4])
    p.scroll:SetPoint("TOPLEFT",0,0);p.scroll:SetSize(680,285)
    p.child=CreateFrame("Frame",nil,p.scroll);p.child:SetSize(650,1);p.scroll:SetScrollChild(p.child)
    p.review=text(p.child,"",12,0,0,645);p.review:SetJustifyV("TOP");p.review:SetSpacing(4)
    button(p.pages[4],"Run Pre-Raid Loot Check",0,-305,270,function()
        A:StartAddonCheck(false);A:RenderRaidSetup()
    end)
    text(p.pages[4],"Optional new guild profile name",11,0,-355,690)
    text(p.pages[4],"Leave empty to save setup without a new profile.",11,0,-378,690)
    p.profile=edit(p.pages[4],0,-407,440,"")
    p.profile.hint:Hide()
    p.profile:SetMaxLetters(40)

    p.back=button(p.window,"Back",22,-610,110,function()
        A.raidSetupDraft.step=math.max(1,A.raidSetupDraft.step-1);A:RenderRaidSetup()
    end)
    p.next=button(p.window,"Next",142,-610,110,function()
        if not A:CleanResponses(A.raidSetupDraft.settings.responseOptions)
            or not A:ValidResponseDuration(A.raidSetupDraft.settings.responseDuration) then
            A:Print("Use unique response names, an enabled gear response and 5-600 whole seconds.");return
        end
        A.raidSetupDraft.step=math.min(4,A.raidSetupDraft.step+1);A:RenderRaidSetup()
    end)
    p.save=button(p.window,"Save Setup",370,-610,170,function()
        if A:ApplyRaidSetupDraft(A.raidSetupDraft,p.profile:GetText(),false) then p.window:Hide() end
    end)
    p.start=button(p.window,"Start Session",550,-610,180,function()
        if A:ApplyRaidSetupDraft(A.raidSetupDraft,p.profile:GetText(),true) then p.window:Hide() end
    end)
    p.window:HookScript("OnHide",function() A:CloseSettingsDropdown() end)
    local elapsed=0
    p.window:HookScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt
        if elapsed<1 then return end
        elapsed=0
        if A.state or A.demo or A.recoveryPending then p.window:Hide();return end
        if A.raidSetupDraft and A.raidSetupDraft.step==4 then A:RenderRaidSetup() end
    end)
end

function A:EditSetupResponse(index,action)
    local draft=self.raidSetupDraft
    if not draft then return false end
    local options=self.Copy(draft.settings.responseOptions)
    local option=options[index]
    if not option or option.id==6 then return false end
    if action=="toggle" then option.enabled=not option.enabled
    elseif action=="remove" then table.remove(options,index)
    elseif action=="up" or action=="down" then
        local destination=index+(action=="up" and -1 or 1)
        if destination<1 or destination>=#options then return false end
        options[index],options[destination]=options[destination],options[index]
    else return false end
    if not self:CleanResponses(options) then
        self:Print("Keep at least one enabled response and Pass, with unique response names.");return false
    end
    draft.settings.responseOptions=options
    self:RenderRaidSetup()
    return true
end

function A:RenderRaidSetup()
    local p=self.ui.raidSetup
    local draft=self.raidSetupDraft
    if not draft then return end
    local c=draft.settings
    p.rendering=true
    p.heading:SetText(draft.step.." / 4 - "..({"Loot Team","Responses","Loot Handling","Review And Start"})[draft.step])
    for i,page in ipairs(p.pages) do page:SetShown(i==draft.step) end
    if draft.step==1 then
        local actual=self:ReadGameMaster()
        if actual then c.master=actual end
        p.master:SetText(c.master and self:FullDisplayName(c.master) or "Raid Leader")
        p.master:SetEnabled(not actual)
        local names={}
        for name in pairs(c.council) do names[#names+1]=name end
        table.sort(names)
        p.council:SetText(#names.." selected - click to add or remove")
        p.assistant:SetText(c.recoveryAssistant and self:FullDisplayName(c.recoveryAssistant) or "None selected")
        local shown={}
        for i=1,math.min(8,#names) do shown[#shown+1]=self:FullDisplayName(names[i]) end
        p.team:SetText("Selected council: "..(#names>0 and table.concat(shown,", ") or "Master Looter only")..
            (#names>8 and (" (+"..(#names-8).." more in Review)") or "")..
            "\n\nThe active Master Looter has a council seat. An optional backup assistant must be promoted in WoW.")
    elseif draft.step==2 then
        p.duration:SetText(tostring(c.responseDuration or ""))
        for i,row in ipairs(p.responses) do
            local option=c.responseOptions[i]
            for _,control in pairs(row) do control:SetShown(option~=nil) end
            if option then
                row.field:SetText(option.label);row.field:SetEnabled(option.id~=6 and not option.transmog)
                local color=option.color
                row.field:SetTextColor(tonumber(color:sub(1,2),16)/255,tonumber(color:sub(3,4),16)/255,tonumber(color:sub(5,6),16)/255)
                row.toggle:SetEnabled(option.id~=6);self:SetSettingsToggle(row.toggle,option.enabled)
                row.up:SetEnabled(option.id~=6 and i>1)
                row.down:SetEnabled(option.id~=6 and i<#c.responseOptions-1)
                row.remove:SetEnabled(option.id~=6)
                row.rename:SetEnabled(option.id~=6 and not option.transmog)
            end
        end
        local actionsY=100+#c.responseOptions*34+12
        p.addResponse:ClearAllPoints();p.addResponse:SetPoint("TOPLEFT",0,-actionsY)
        p.addResponse:SetEnabled(#c.responseOptions<9)
        p.addTransmog:ClearAllPoints();p.addTransmog:SetPoint("TOPLEFT",200,-actionsY)
        local transmog
        for _,option in ipairs(c.responseOptions) do
            if option.label:lower()=="transmog" then transmog=option end
        end
        local added=transmog and transmog.transmog
        p.addTransmog:SetText(added and "Remove Transmog" or "Add Transmog")
        p.addTransmog:SetEnabled(transmog~=nil or #c.responseOptions<9)
    elseif draft.step==3 then
        local cfg=c.lootConfiguration
        self:SetSettingsToggle(p.collection,cfg.collection)
        self:SetSettingsToggle(p.automatic,cfg.automatic)
        for i,rule in ipairs(cfg.rules) do
            p.rules[i]:SetText(rule.action=="assign" and ("Saved assignment: "..(rule.target=="@master" and "Master Looter" or rule.target)) or
                rule.action=="council" and "Collect for council" or "Leave alone")
        end
    else
        local summary,issues=self:RaidSetupReview(draft)
        local check=self.addonCheck
        if check and check.roster==self:RosterKey() and check.scope==self:ProbeScope()
            and self.Client:ServerTime()-check.at>=0 and self.Client:ServerTime()-check.at<=30 then
            for _,issue in ipairs(self:AddonIssues()) do issues[#issues+1]="Pre-Raid Check: "..issue.name.." - "..issue.status end
        else issues[#issues+1]="Run Pre-Raid Loot Check to check this raid's addon replies." end
        local message=summary.."\n\n|cffd8b35aPre-Raid Checks|r\n"..(#issues>0 and table.concat(issues,"\n\n") or "No setup issues found.")
        p.review:SetText(message)
        local height=math.max(285,p.review:GetStringHeight()+12)
        p.review:SetHeight(height);p.child:SetHeight(height)
    end
    p.back:SetEnabled(draft.step>1)
    p.next:SetShown(draft.step<4);p.save:SetShown(draft.step==4);p.start:SetShown(draft.step==4)
    p.start:SetEnabled(self.Client:InRaid() and self:IsGameLeader() and not self.Client:Combat())
    p.rendering=false
end
