local _,A=...
local maxKickers=8
local markerNames={}
for _,marker in ipairs(A.assignmentMarkers) do markerNames[marker[1]]=marker[2] end

local function integer(value,min,max)
    return type(value)=="number" and value%1==0 and value>=min and value<=max
end

local function targetName(value)
    if type(value)~="string" or #value>60 or value:find("[|%c]") then return end
    return value:match("^%s*(.-)%s*$")
end

function A:CleanKickTargets(all,encounters)
    if all==nil then return {} end
    if type(all)~="table" then return end
    local result={}
    for scope,targets in pairs(all) do
        if scope=="raid" or not encounters[scope] or type(targets)~="table" then return end
        local clean={}
        for marker,settings in pairs(targets) do
            if not markerNames[marker] or type(settings)~="table" or not integer(settings.count,1,maxKickers)
                or not integer(settings.priority,1,8) then return end
            local name=targetName(settings.name or "")
            if name==nil then return end
            clean[marker]={count=settings.count,priority=settings.priority,name=name}
        end
        if next(clean) then result[scope]=clean end
    end
    return result
end

function A:KickPosition(row)
    if row.kind=="interrupt" and row.kickOrder then return "Kick "..row.kickOrder end
end

function A:KickTargetLabel(marker,name)
    local label=markerNames[marker] or "Target"
    return name and name~="" and (label.." / "..name) or label
end

function A:CanEditKickRotations()
    if self:SimpleAssignmentScope()=="raid" then return false end
    local f=self.ui and self.ui.assignments
    if f and f.practice then return true end
    return not self.Client:Combat() and self:CanEditAssignments() and self:AssignmentLeader()==self.me
end

local function canWrite(addon,stamp)
    local board=addon:SimpleAssignmentBoard()
    return addon:CanEditKickRotations() and board and board==stamp.board and board.epoch==stamp.epoch
        and board.revision==stamp.revision and addon:SimpleAssignmentScope()==stamp.scope
end

function A:SaveKickTargets(stamp,targets)
    if not canWrite(self,stamp) then return false,"The boss plan changed. Reopen Configure Targets or Auto-Assign from the Kicks tab." end
    local plan=self:AssignmentPlan(stamp.board)
    plan.kickTargets[stamp.scope]=targets
    if not self:CommitSimpleAssignmentPlan(plan,stamp.board) then return false,"The target setup could not be saved." end
    return true
end

local function kickerCandidates(addon,scope,source)
    local names=addon:AssignmentRosterNames(source)
    local namesByKey,choices={},{}
    local cell={kind="interrupt",encounter=scope}
    for _,name in ipairs(names) do
        local key=name:lower()
        if not namesByKey[key] and addon:AssignmentPlayerEligible(name,cell,source=="practice") then
            namesByKey[key]=name
            choices[#choices+1]={addon:AssignmentPlayerLabel(name,cell,source=="practice"),name}
        end
    end
    return namesByKey,choices
end

function A:PreviewKickRotations(stamp,targets,source)
    if not canWrite(self,stamp) then return nil,"The boss plan changed. Reopen Configure Targets or Auto-Assign from the Kicks tab." end
    local board,scope=stamp.board,stamp.scope
    local clean=self:CleanKickTargets({[scope]=targets},{[scope]=true})
    if not clean then return nil,"Review the target names, priorities and kicker counts." end
    if not clean[scope] then
        local hasRotation=false
        for _,row in ipairs(board.rows) do if row.encounter==scope and row.kickOrder then hasRotation=true;break end end
        if not hasRotation then return nil,"Set at least one marked target to one or more kickers." end
    end
    local candidates,choices=kickerCandidates(self,scope,source)
    local draft={stamp=stamp,source=source,targets=clean[scope] or {},choices=choices,groups={},reserved={}}
    local order={}
    for index,marker in ipairs(self.assignmentMarkers) do
        order[marker[1]]=index
        local settings=draft.targets[marker[1]]
        if settings then
            draft.groups[#draft.groups+1]={marker=marker[1],priority=settings.priority,name=settings.name,slots={}}
        end
    end
    table.sort(draft.groups,function(first,second)
        if first.priority~=second.priority then return first.priority<second.priority end
        return order[first.marker]<order[second.marker]
    end)
    local effective=self:EffectiveAssignments(scope,board)
    local existing={}
    for _,row in ipairs(effective) do
        if row.kind=="interrupt" then
            if row.backup~="" then draft.reserved[row.backup:lower()]=true end
            if row.kickOrder or draft.targets[row.marker] then
                existing[row.marker]=existing[row.marker] or {}
                existing[row.marker][row.kickOrder or row.rotation or 1]=row
            elseif row.player~="" and not draft.targets[row.marker] then draft.reserved[row.player:lower()]=true end
        end
    end
    local used=self.Copy(draft.reserved)
    for _,group in ipairs(draft.groups) do
        local prior=existing[group.marker] or {}
        local first=prior[1] or self:MarkerBoardRow(board,scope,"interrupt",group.marker,nil,nil,effective)
        for position=1,draft.targets[group.marker].count do
            local row=position==1 and first or prior[position]
            local slot={position=position,player="",previous=row}
            group.slots[position]=slot
            if row and (not row.kickOrder or row.kickManual) then
                local key=row.player:lower()
                if candidates[key] and not used[key] then
                    slot.player=candidates[key];slot.manual=true;used[key]=true
                    group.covered=true
                end
            end
        end
    end
    local function fill(slot)
        local previous=slot.previous and slot.previous.player:lower()
        local player=previous and not used[previous] and candidates[previous]
        if not player then
            for _,choice in ipairs(choices) do
                if not used[choice[2]:lower()] then player=choice[2];break end
            end
        end
        if player then used[player:lower()]=true;slot.player=player end
    end
    for _,group in ipairs(draft.groups) do if not group.covered then fill(group.slots[1]) end end
    for _,group in ipairs(draft.groups) do
        for _,slot in ipairs(group.slots) do if slot.player=="" then fill(slot) end end
    end
    return draft
end

function A:ApplyKickRotations(draft)
    local stamp=draft.stamp
    if not canWrite(self,stamp) then return false,"The boss plan changed. Reopen Configure Targets or Auto-Assign from the Kicks tab." end
    local candidates=kickerCandidates(self,stamp.scope,draft.source)
    local used=self.Copy(draft.reserved)
    local plan=self:AssignmentPlan(stamp.board)
    plan.kickTargets[stamp.scope]=draft.targets
    local rowsByID,retained={},{}
    for _,row in ipairs(plan.rows) do rowsByID[row.id]=row end
    for _,group in ipairs(draft.groups) do
        for _,slot in ipairs(group.slots) do
            if slot.player~="" then
                local key=slot.player:lower()
                if candidates[key]~=slot.player or used[key] then return false,"A kicker is unavailable or appears twice. Review the rotation again." end
                used[key]=true
            end
            local previous=slot.previous
            local row=previous and previous.encounter==stamp.scope and rowsByID[previous.id]
            if not row then
                if plan.nextRow>1000000 then return false,"The raid plan is full." end
                row=previous and self.Copy(previous) or self:NormaliseAssignmentRow({kind="interrupt",role="interrupt",
                    encounter=stamp.scope,job=markerNames[group.marker],marker=group.marker,slot=group.marker})
                row.id=plan.nextRow;row.encounter=stamp.scope
                plan.nextRow=plan.nextRow+1;plan.rows[#plan.rows+1]=row
            end
            if not row.kickOrder and previous and previous.encounter==stamp.scope then
                row.kickOriginalTarget=row.target
            end
            row.kickOrder=slot.position;row.kickManual=slot.manual or nil
            row.target=group.name;row.player=slot.player
            retained[row.id]=true
        end
    end
    for i=#plan.rows,1,-1 do
        local row=plan.rows[i]
        if row.encounter==stamp.scope and row.kickOrder and not retained[row.id] then
            if row.kickOriginalTarget then
                row.target=row.kickOriginalTarget;row.kickOriginalTarget=nil;row.kickOrder=nil;row.kickManual=nil
            else table.remove(plan.rows,i) end
        end
    end
    if not self:CommitSimpleAssignmentPlan(plan,stamp.board) then return false,"The rotation could not be saved. Check the plan size and linked jobs." end
    return true
end

function A:ShowKickRotations(autoAssign)
    if not self:CanEditKickRotations() then return end
    local board=self:SimpleAssignmentBoard();if not board then return end
    local u=self.ui
    if not u.kickRotations then u.buildKickRotations();u.buildKickRotations=nil end
    local f=u.kickRotations
    local scope=self:SimpleAssignmentScope()
    f.stamp={board=board,epoch=board.epoch,revision=board.revision,scope=scope}
    f.source=self:DefaultAssignmentRosterSource()
    f.draft=nil
    local targets=self.Copy((board.kickTargets or {})[scope] or {})
    if not next(targets) then
        local effective=self:EffectiveAssignments(scope,board)
        local active={}
        for _,job in ipairs(effective) do
            if job.kind=="interrupt" and job.marker>0 and job.player~="" then active[job.marker]=true end
        end
        for _,job in ipairs(effective) do
            if job.kind=="interrupt" and active[job.marker] then
                local setting=targets[job.marker] or {count=0,priority=1,name=""}
                setting.count=math.min(maxKickers,math.max(setting.count,job.kickOrder or job.rotation or 1))
                targets[job.marker]=setting
            end
        end
    end
    for index,row in ipairs(f.targets) do
        local setting=targets[row.marker]
        row.count=setting and setting.count or 0
        row.priority=setting and setting.priority or index
        row.name:SetText(setting and setting.name or "")
    end
    self:RenderKickRotations();f:Show();self:FocusWindow(f)
    if autoAssign then
        if next(targets) then f.preview:GetScript("OnClick")()
        else self:RenderKickRotations("Choose the targets and number of kickers, then Preview Auto-Assign.") end
    end
end

function A:RenderKickRotations(message)
    local f=self.ui.kickRotations
    local preview=f.draft~=nil
    f.title:SetText((preview and "Auto-Assign Kicks | " or "Configure Kick Targets | ")..self:AssignmentEncounterName(f.stamp.scope,f.stamp.board))
    for _,row in ipairs(f.targets) do
        row:SetShown(not preview)
        row.countButton:SetText(row.count>0 and tostring(row.count) or "Off")
        row.priorityButton:SetText(tostring(row.priority))
        row.priorityButton:SetEnabled(row.count>0)
    end
    for _,label in ipairs(f.headings) do label:SetShown(not preview) end
    f.sourceButton:SetShown(not preview)
    local sources=self:AssignmentRosterSources()
    for _,choice in ipairs(sources) do if choice[2]==f.source then f.sourceButton:SetText(choice[1]);break end end
    f.sourceButton:SetEnabled(#sources>1)
    f.preview:SetShown(not preview);f.save:SetShown(not preview)
    f.scroll:SetShown(preview);f.apply:SetShown(preview);f.back:SetShown(preview)
    if preview then
        local unfilled,uncovered=0,0
        for _,group in ipairs(f.draft.groups) do
            local covered=false
            for _,slot in ipairs(group.slots) do
                if slot.player=="" then unfilled=unfilled+1 else covered=true end
            end
            if not covered then uncovered=uncovered+1 end
        end
        local summary=string.format("%d targets  |  %d empty kick slots  |  %d targets without a kicker",#f.draft.groups,unfilled,uncovered)
        f.status:SetText(message or summary)
        f.content:SetHeight(math.max(1,#f.previewRows*35));self:RefreshScrollChrome(f.scroll);f.renderPreviewRows()
    else
        f.status:SetText(message or "Set kicker counts and priority (1 is highest), then preview and apply to save the setup and assignments.")
    end
end

function A:BuildKickRotationsUI(u,window,text,button,edit)
    local f=window("NauseRaidToolsKickRotations","Configure Kick Targets",800,475,true)
    u.kickRotations=f
    f:HookScript("OnHide",function() A:CloseSettingsDropdown();f.draft=nil;f.previewRows=nil end)
    local function dropdown(parent,label,x,y,width,choices,action)
        local control=button(parent,label,x,y,width,function() end)
        A:BindSettingsDropdown(control,choices,action,button,math.max(130,width));return control
    end
    f.status=text(f,"",11,18,-53,750);f.status:SetHeight(33);f.status:SetWordWrap(true)
    f.headings={text(f,"Marker",11,18,-93,115),text(f,"Target name (optional)",11,148,-93,330),
        text(f,"Kickers",11,504,-93,105),text(f,"Priority",11,640,-93,106)}
    local counts={{"Off",0}};local priorities={}
    for i=1,maxKickers do counts[#counts+1]={tostring(i),i};priorities[#priorities+1]={tostring(i),i} end
    f.targets={}
    for index,marker in ipairs(A.assignmentMarkers) do
        local row=CreateFrame("Frame",nil,f);row:SetSize(755,35);row:SetPoint("TOPLEFT",18,-115-(index-1)*37)
        A:StyleDataRow(row,index);row.marker=marker[1]
        local icon=row:CreateTexture(nil,"ARTWORK");icon:SetSize(20,20);icon:SetPoint("TOPLEFT",6,-7)
        icon:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_"..row.marker)
        text(row,marker[2],11,33,-11,95)
        row.name=edit(row,130,-5,295,"");row.name:SetMaxLetters(60)
        row.countButton=dropdown(row,"Off",486,-5,106,counts,function(value) row.count=value;A:RenderKickRotations() end)
        row.priorityButton=dropdown(row,"",622,-5,106,priorities,function(value) row.priority=value;A:RenderKickRotations() end)
        f.targets[index]=row
    end
    local function configuredTargets()
        local targets={}
        for _,row in ipairs(f.targets) do
            if row.count>0 then targets[row.marker]={count=row.count,priority=row.priority,name=row.name:GetText() or ""} end
        end
        return targets
    end
    f.sourceButton=dropdown(f,"Live Group",18,-431,198,function() return A:AssignmentRosterSources() end,function(value)
        f.source=value;A:RenderKickRotations()
    end)
    f.save=button(f,"Save Targets Only",425,-431,133,function()
        A:CloseSettingsDropdown()
        local ok,err=A:SaveKickTargets(f.stamp,configuredTargets())
        if ok then A:ShowKickRotations();A:RenderKickRotations("Target setup saved. Preview Auto-Assign to review the rotation.")
        else A:RenderKickRotations(err) end
    end)
    f.save:SetBackdropColor(.075,.08,.09,1)
    f.preview=button(f,"Preview Auto-Assign",575,-431,198,function()
        A:CloseSettingsDropdown();if f.source=="live" then A:RefreshRoster() end
        local draft,err=A:PreviewKickRotations(f.stamp,configuredTargets(),f.source)
        if draft then
            f.draft=draft;f.previewRows={}
            for _,group in ipairs(draft.groups) do
                local label=A:KickTargetLabel(group.marker,group.name)
                for _,slot in ipairs(group.slots) do f.previewRows[#f.previewRows+1]={label=label,slot=slot,marker=group.marker} end
            end
            f.scroll:SetVerticalScroll(0)
        end
        A:RenderKickRotations(err)
    end)
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",18,-92);f.scroll:SetSize(751,316)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(741,1);f.scroll:SetScrollChild(f.content)
    local controls={}
    f.renderPreviewRows=function()
        local offset=math.floor(f.scroll:GetVerticalScroll()/35)
        for i=1,math.ceil(f.scroll:GetHeight()/35)+1 do
            local index=offset+i
            local entry=f.previewRows and f.previewRows[index]
            local row=controls[i]
            if entry then
                if not row then
                    row=CreateFrame("Frame",nil,f.content);row:SetSize(741,35);A:StyleDataRow(row,i)
                    row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(20,20);row.icon:SetPoint("TOPLEFT",6,-7)
                    row.label=text(row,"",11,34,-11,373);row.label:SetMaxLines(1)
                    local selected
                    row.pick=dropdown(row,"Unfilled",419,-5,310,function()
                        selected=row.entry
                        local choices={{"Unfilled",""}}
                        local used=A.Copy(f.draft.reserved)
                        for _,item in ipairs(f.previewRows) do
                            if item~=selected and item.slot.player~="" then used[item.slot.player:lower()]=true end
                        end
                        for _,choice in ipairs(f.draft.choices) do if not used[choice[2]:lower()] then choices[#choices+1]=choice end end
                        return choices
                    end,function(name)
                        if selected and selected==row.entry and f.draft then
                            selected.slot.player=name;selected.slot.manual=name~="" or nil;A:RenderKickRotations()
                        end
                    end)
                    controls[i]=row
                end
                row.entry=entry;row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(index-1)*35)
                row.icon:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_"..entry.marker)
                row.label:SetText("Kick "..entry.slot.position.." / "..entry.label)
                row.pick:SetText(entry.slot.player=="" and "Unfilled" or A:AssignmentPlayerLabel(entry.slot.player,{kind="interrupt"},f.source=="practice"))
                row:Show()
            elseif row then row.entry=nil;row:Hide() end
        end
    end
    f.scroll:HookScript("OnVerticalScroll",function() A:CloseSettingsDropdown();if f.draft then f.renderPreviewRows() end end)
    f.back=button(f,"Back to Targets",18,-431,176,function() A:CloseSettingsDropdown();f.draft=nil;A:RenderKickRotations() end)
    f.apply=button(f,"Apply Rotation",575,-431,198,function()
        A:CloseSettingsDropdown();if f.source=="live" then A:RefreshRoster() end
        local ok,err=A:ApplyKickRotations(f.draft)
        if ok then f:Hide();A:Print("Kick rotation updated.") else A:RenderKickRotations(err) end
    end)
end
