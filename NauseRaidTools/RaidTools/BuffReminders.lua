local _,A=...
local unpack=unpack or table.unpack
local refreshDelay=0.2
-- Range and visibility changes do not always produce an aura event.
local visibilityRefresh=10
local function yes(v) return v==true or v==1 end
local mana={DRUID=true,HUNTER=true,MAGE=true,PALADIN=true,PRIEST=true,SHAMAN=true,WARLOCK=true}
function A:BuffReminderSettings()
    self:InitStorage()
    local all=NauseRaidToolsDB.buffReminderSettings
    if type(all)~="table" then all={};NauseRaidToolsDB.buffReminderSettings=all end
    local owner=self:Name("player") or self.me or "local"
    local saved=type(all[owner])=="table" and all[owner] or {}
    return {enabled=saved.enabled~=false,expiring=saved.expiring~=false},owner
end
function A:SetBuffReminderSetting(key,value)
    if (key~="enabled" and key~="expiring") or type(value)~="boolean" then return false end
    local settings,owner=self:BuffReminderSettings();settings[key]=value;NauseRaidToolsDB.buffReminderSettings[owner]=settings
    self.buffReminderDismissed=nil;self:RefreshBuffReminders()
    if self.RenderSettings then self:RenderSettings() end;return true
end
function A:BuffReminderCoverage(target,group)
    if target=="raid" then return true end
    if not group then return nil end
    local first,last=target:match("^(%d)%-(%d)$")
    if first then return group>=tonumber(first) and group<=tonumber(last) end
    return group==tonumber(target)
end
function A:BuildBuffReminderReport(board,settings)
    local report={groups={},unknown=0,count=0};if not board or self.Client:Combat() or self.buffReminderInCombat then return report end
    settings=settings or self:BuffReminderSettings()
    local now=self.Client:Uptime()
    local definitions=self.assignmentBuffDefinitions
    local me=self.me;local jobs={};local roster=self.roster or {};local classAssignments={}
    for _,row in ipairs(board.rows) do
        if row.encounter=="raid" and row.kind=="buff" and definitions[row.buff] then
            local class=self:AssignmentBuffClass(row.target)
            if class and (row.player~="" or row.backup~="") then classAssignments[class]=true end
            local primary=row.player==me;local backup=false
            if not primary and row.backup==me then
                local unit=roster[row.player]
                if row.player=="" or not unit then backup=true
                else
                    local ok,online=self.Client:Call("UnitIsConnected",unit)
                    local deadOK,dead=self.Client:Call("UnitIsDeadOrGhost",unit)
                    backup=(ok and (online==false or online==0)) or (deadOK and yes(dead))
                end
            end
            if (primary or backup) and self:AssignmentPlayerEligible(me,{kind="buff",buff=row.buff},false) then
                jobs[#jobs+1]={row=row,backup=backup,class=class}
            end
        end
    end
    if not next(jobs) then return report end
    local units,classCounts={},{}
    local unknownClass=false
    for name,unit in pairs(roster) do if type(unit)=="string" then
        local classOK,_,class=self.Client:Call("UnitClass",unit)
        if classOK and type(class)=="string" then
            classCounts[class]=(classCounts[class] or 0)+1
        else
            class=nil;unknownClass=true
        end
        local ok,online=self.Client:Call("UnitIsConnected",unit);local deadOK,dead=self.Client:Call("UnitIsDeadOrGhost",unit)
        if ok and yes(online) and deadOK and not yes(dead) then
            local subgroup=1
            if self.Client:InRaid() then
                local index=tonumber(unit:match("^raid(%d+)$"));subgroup=nil
                if index then
                    local read,_,_,value=self.Client:Call("GetRaidRosterInfo",index)
                    if read and type(value)=="number" and value%1==0 and value>=1 and value<=8 then subgroup=value end
                end
            end
            units[#units+1]={name=name,unit=unit,class=classOK and class or nil,subgroup=subgroup}
        end
    end end
    table.sort(units,function(a,b) return a.name<b.name end)
    local groupCasts={}
    for _,job in ipairs(jobs) do
        local key=job.row.buff
        if groupCasts[key]==nil then groupCasts[key]=self:BuffReminderGroupCast(key) or false end
    end
    for _,key in ipairs(self.assignmentBuffOrder) do
        for _,job in ipairs(jobs) do if job.row.buff==key then
            local definition=definitions[key].effect
            local label=definition.label
            if job.class then label=label.." - "..self:AssignmentBuffTargetLabel(job.row) end
            local group={key=key,label=label,icon=definition.icon,backup=job.backup,targets={}}
            local groupCast=groupCasts[key]
            if groupCast and groupCast.class and unknownClass then groupCast=nil end
            local coveredClasses,neededByClass={},{}
            for _,member in ipairs(units) do
                local covered
                if job.class then
                    if member.class then covered=member.class==job.class end
                elseif definition.provider~="PALADIN" then covered=true
                elseif classAssignments[member.class] then covered=false
                else covered=self:BuffReminderCoverage(job.row.target,member.subgroup) end
                local applies=job.class~=nil or not definition.mana and not definition.physical
                if not job.class and definition.mana then applies=member.class and mana[member.class] end
                if not job.class and definition.physical then applies=member.class=="WARRIOR" or member.class=="ROGUE" or member.class=="HUNTER" end
                if covered==nil or (covered and not member.class and (definition.mana or definition.physical)) then report.unknown=report.unknown+1
                elseif covered and applies then
                    if not member.auras then member.auras={self:ReadRaidCheckAuras(member.unit)} end
                    local state,timing=self:RaidCheckEffect(definition,unpack(member.auras))
                    local remaining=timing and timing.expires and timing.expires>0 and timing.expires-now or nil
                    if state=="Present" and remaining and remaining>0 and settings.expiring then
                        local deadline=remaining>60 and timing.expires-60 or timing.expires
                        if not report.nextExpiry or deadline<report.nextExpiry then report.nextExpiry=deadline end
                    end
                    if groupCast and groupCast.class and member.class and (state=="Present" or state=="Missing") then
                        coveredClasses[member.class]=(coveredClasses[member.class] or 0)+1
                    end
                    if state=="Missing" or (state=="Present" and settings.expiring and remaining and remaining<=60) then
                        if groupCast and groupCast.class and member.class then
                            neededByClass[member.class]=(neededByClass[member.class] or 0)+1
                        end
                        group.targets[#group.targets+1]={name=member.name,unit=member.unit,class=member.class,backup=job.backup,state=state=="Missing" and "Missing" or "Expiring"};report.count=report.count+1
                    elseif state=="Unknown" then report.unknown=report.unknown+1 end
                end
            end
            if groupCast then
                for _,target in ipairs(group.targets) do
                    local count=#group.targets
                    if groupCast.class then
                        local class=target.class
                        count=coveredClasses[class]==classCounts[class] and neededByClass[class] or 0
                    end
                    if count>=groupCast.threshold then
                        target.groupCast=groupCast
                        target.groupCount=count
                    end
                end
            end
            if #group.targets>0 then report.groups[#report.groups+1]=group end
        end end
    end
    return report
end
function A:BuffRemindersAllowed(settings)
    if self.nrtBuildingUI then return false end
    if not (settings or self:BuffReminderSettings()).enabled or self.Client:Combat() or self.buffReminderInCombat or not self.Client:InGroup() or self.demo or self.groupTest then return false end
    local u=self.ui
    if u and (not u.assignments or not u.myAssignments or (u.assignments:IsShown() and u.assignments.practice) or (u.myAssignments:IsShown() and u.myAssignments.practice)) then return false end
    return true
end
function A:QueueBuffReminderRefresh()
    if self.buffReminderEnabled==false or self.buffReminderInCombat then return end
    local due=self.Client:Uptime()+refreshDelay
    if not self.buffReminderDue or due<self.buffReminderDue then self.buffReminderDue=due end
end
function A:RefreshBuffReminders()
    local f=self.ui and self.ui.buffReminders
    local settings=self:BuffReminderSettings()
    self.buffReminderSettingsCache=settings
    self.buffReminderEnabled=settings.enabled
    self.buffReminderDue=nil
    if settings.enabled and self.Client:InGroup() and not self.Client:Combat() and not self.buffReminderInCombat then
        self.buffReminderDue=self.Client:Uptime()+visibilityRefresh
    end
    if not self:BuffRemindersAllowed(settings) then if f then f:Hide() end;self:HideBuffReminderClicks();return end
    local board=self:AssignmentBoard();local report=self:BuildBuffReminderReport(board,settings);self.buffReminderReport=report
    self.buffReminderGroupStale=false
    if report.nextExpiry then self.buffReminderDue=math.min(self.buffReminderDue,report.nextExpiry) end
    local parts={};for _,group in ipairs(report.groups) do
        parts[#parts+1]=group.key..(group.backup and ":backup" or ":primary")
        for _,target in ipairs(group.targets) do parts[#parts+1]=target.name..":"..target.state..(target.backup and ":backup" or ":primary") end
    end
    report.key=table.concat(parts,"|")
    if report.count==0 then self.buffReminderDismissed=nil;if f then f:Hide() end;return end
    if self.buffReminderDismissed==report.key then return end
    if self:BuildUI()==false then return end
    f=self.ui and self.ui.buffReminders
    if not f then return end
    f.reportEpoch=board.epoch;f.reportRevision=board.revision
    local contentWidth=f:GetWidth()-42;local y=0;local index=0
    local function line(label,icon,heading,target,key)
        index=index+1;local row=f.rows[index] or f.createRow(index)
        row:Show();row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y);row:SetWidth(contentWidth);row:SetHeight(24)
        row.binding=target and self:BuffReminderClickBinding(target,key) or nil
        if row.binding and row.binding.groupMacro then
            label=label..(row.binding.groupCast.class and " (Greater)" or " (Raid)")
        end
        row.icon:SetShown(heading);if icon then row.icon:SetTexture(icon) end
        row.label:ClearAllPoints();row.label:SetPoint("TOPLEFT",heading and 28 or 8,-4);row.label:SetWidth(contentWidth-(heading and 34 or 16));row.label:SetText(label)
        local color=target and target.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[target.class]
        row.label:SetTextColor(color and color.r or (heading and .94 or .88),color and color.g or (heading and .78 or .9),color and color.b or (heading and .34 or .92))
        y=y+26
    end
    for _,group in ipairs(report.groups) do
        line(group.label..(group.backup and " (backup)" or ""),group.icon,true)
        for _,target in ipairs(group.targets) do line(self:FullDisplayName(target.name)..(target.backup and not group.backup and " (backup)" or "")..(target.state=="Expiring" and " (<1m)" or ""),nil,false,target,group.key) end
    end
    for i=index+1,#f.rows do f.rows[i].binding=nil;f.rows[i]:Hide() end
    f.title:SetWidth(f:GetWidth()-100)
    f.content:SetSize(contentWidth,math.max(1,y));f:SetHeight(math.max(92,math.min(320,y+58,UIParent:GetHeight()-40)))
    f.scroll:SetSize(contentWidth,math.max(24,f:GetHeight()-58))
    f:Show();self:RefreshScrollChrome(f.scroll)
    self.buffReminderClickGeometry=nil;self:PositionBuffReminderClicks()
end
function A:BuildBuffRemindersUI(u,window,text)
    local f=window("NauseRaidToolsBuffReminders","Assigned Buffs",300,120,false,false);u.buffReminders=f
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",14,-44);f.scroll:SetSize(258,62)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(258,1);f.scroll:SetScrollChild(f.content)
    f.rows={};f.createRow=function(index)
        local row=CreateFrame("Frame",nil,f.content)
        row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(20,20);row.icon:SetPoint("TOPLEFT",2,-2)
        row.label=text(row,"",12,28,-4,224);row.label:SetHeight(20);row.label:SetMaxLines(1)
        row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",function(_,delta) f.scroll:GetScript("OnMouseWheel")(f.scroll,delta) end)
        f.rows[index]=row;return row
    end
    f.closeButton:SetScript("OnClick",function() A.buffReminderDismissed=A.buffReminderReport and A.buffReminderReport.key;f:Hide() end)
    f.nrtBuffClickLayoutPending=false
    local function layoutChanged() f.nrtBuffClickLayoutPending=true end
    f.scroll:HookScript("OnVerticalScroll",function() A.buffReminderClickGeometry=nil;layoutChanged();A:PositionBuffReminderClicks() end)
    f.scroll:HookScript("OnSizeChanged",layoutChanged)
    f:HookScript("OnSizeChanged",layoutChanged)
    f:HookScript("OnShow",layoutChanged)
    f:HookScript("OnHide",function() A:HideBuffReminderClicks() end)
    -- Native geometry can settle on the next frame after layout. Check once for
    -- that change, or while dragging; stationary reminders do no positioning work.
    f:HookScript("OnUpdate",function()
        if f:IsShown() and (f.nrtBuffClickLayoutPending or f.nrtMoving or f.nrtResizing) then
            f.nrtBuffClickLayoutPending=false;A:PositionBuffReminderClicks()
        end
    end)
end
local events=CreateFrame("Frame");A.buffReminderEvents=events
for _,event in ipairs({"ADDON_LOADED","PLAYER_REGEN_DISABLED","PLAYER_REGEN_ENABLED","UNIT_AURA","UNIT_FLAGS","UNIT_CONNECTION","GROUP_ROSTER_UPDATE","PLAYER_ENTERING_WORLD","BAG_UPDATE_DELAYED","UI_SCALE_CHANGED","DISPLAY_SIZE_CHANGED"}) do pcall(events.RegisterEvent,events,event) end
local ready=false
events:SetScript("OnEvent",function(_,event,name)
    if event=="ADDON_LOADED" then if name=="NauseRaidTools" then ready=true end;return end
    if not ready then return end
    if event=="PLAYER_REGEN_DISABLED" then
        A.buffReminderInCombat=true;A.buffReminderDue=nil
        if A.ui and A.ui.buffReminders then A.ui.buffReminders:Hide() end
        return
    end
    if event=="PLAYER_REGEN_ENABLED" then
        A.buffReminderInCombat=false;A.buffReminderDismissed=nil;A:RefreshAssignmentBackups();A:RefreshBuffReminders();return
    end
    if event=="UI_SCALE_CHANGED" or event=="DISPLAY_SIZE_CHANGED" then
        local f=A.ui and A.ui.buffReminders
        if f then f.nrtBuffClickLayoutPending=true end
    end
    if (event=="UNIT_AURA" or event=="UNIT_FLAGS" or event=="UNIT_CONNECTION") and name~="player"
        and (type(name)~="string" or not (name:match("^raid%d+$") or name:match("^party%d+$"))) then return end
    if (event=="UNIT_FLAGS" or event=="UNIT_CONNECTION") and (A.assignmentBackupUnits or {})[name] then
        A:RefreshAssignmentBackups()
    end
    if event=="GROUP_ROSTER_UPDATE" or event=="PLAYER_ENTERING_WORLD" or event=="UNIT_FLAGS" or event=="UNIT_CONNECTION" then
        A.buffReminderGroupStale=true
    end
    A:QueueBuffReminderRefresh()
end)
events:SetScript("OnUpdate",function()
    local due=A.buffReminderDue
    if ready and due and A.Client:Uptime()>=due then A:RefreshBuffReminders() end
end)
