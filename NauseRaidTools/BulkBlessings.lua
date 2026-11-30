local _,A=...

function A:CanEditBulkBlessings()
    local f=self.ui and self.ui.assignments
    return f and self:SimpleAssignmentScope()=="raid" and
        (f.practice or (not self.Client:Combat() and self:CanEditAssignments() and self:AssignmentLeader()==self.me))
end

function A:BulkBlessingTargets(board,buff,paladin,field)
    local effective=self:EffectiveAssignments("raid",board)
    local targets={}
    local paired=field=="player" and "backup" or "player"
    for index,class in ipairs(self.assignmentBuffClasses) do
        local row=self:MarkerBoardRow(board,"raid","buff",nil,nil,buff,effective,index+1)
        local selected=paladin~="" and row and row[field]==paladin or false
        local blocked
        if row and row[field]~="" and not selected then
            blocked="Assigned to "..self:FullDisplayName(row[field])
        elseif paladin~="" and row and row[paired]==paladin then
            blocked=field=="player" and "Already the backup" or "Already the primary"
        elseif paladin~="" then
            for _,other in ipairs(effective) do
                if other.kind=="buff" and other.target=="class:"..class and other.buff~=buff
                    and (other.player==paladin or other.backup==paladin) then
                    blocked=self.assignmentBuffDefinitions[other.buff].label.." assigned";break
                end
            end
        end
        targets[index]={slot=index+1,label=self:AssignmentBuffTargetLabel({target="class:"..class}),selected=selected,blocked=blocked}
    end
    return targets
end

function A:ApplyBulkBlessings(draft)
    local board=self:SimpleAssignmentBoard()
    if not draft or not self:CanEditBulkBlessings() or not board or board~=draft.board or board.epoch~=draft.epoch or board.revision~=draft.revision then
        return false,"Assignments changed. Open Target Classes again."
    end
    local def=self.assignmentBuffDefinitions[draft.buff]
    if draft.paladin=="" or not def or def.provider~="PALADIN" or (draft.field~="player" and draft.field~="backup")
        or not self:AssignmentPlayerEligible(draft.paladin,{kind="buff",buff=draft.buff},self.ui.assignments.practice) then
        return false,"Choose an eligible paladin."
    end
    local plan=self:AssignmentPlan(board)
    local changes=0
    local current=self:BulkBlessingTargets(board,draft.buff,draft.paladin,draft.field)
    for index,target in ipairs(draft.targets) do
        local before=current[index]
        if target.selected~=before.selected then
            if before.blocked then return false,"One of the target classes already has a conflicting assignment." end
            local ok=self:EditMarkerBoardCell(plan,{kind="buff",buff=draft.buff,slot=before.slot,encounter="raid",
                field=draft.field,value=target.selected and draft.paladin or ""})
            if not ok then return false,"The blessing targets could not be applied." end
            changes=changes+1
        end
    end
    if changes==0 then return false,"Change at least one target class." end
    if not self:CommitSimpleAssignmentPlan(plan,board) then return false,"The blessing changes could not be saved." end
    return true
end

function A:CloseBlessingTargetsMenu()
    local panel=self.ui and self.ui.assignments
    local menu=panel and panel.blessingTargetsMenu
    if menu and menu:IsShown() then
        local dropdown=self.ui.settingsDropdown
        if dropdown and dropdown.owner==menu.paladin then self:CloseSettingsDropdown() end
        menu:Hide()
    end
end

-- A blessing has one visible row; its class coverage stays in Target Classes.
function A:BlessingDisplayJob(board,buff,preferredClass,effective,choices,field)
    effective=effective or self:EffectiveAssignments("raid",board)
    if choices then
        field=field or "player"
        local selected=choices[field]
        if selected and selected~="" then
            for _,job in ipairs(effective) do
                if job.kind=="buff" and job.buff==buff and job[field]==selected then return job end
            end
        end
    end
    local fallback
    for _,job in ipairs(effective or self:EffectiveAssignments("raid",board)) do
        if job.kind=="buff" and job.buff==buff then
            if preferredClass and job.target=="class:"..preferredClass then return job end
            if not fallback or ((fallback.player=="" and fallback.backup=="") and (job.player~="" or job.backup~="")) then fallback=job end
        end
    end
    return fallback
end

function A:ClearBlessingProvider(row,field,stamp)
    local board=self:SimpleAssignmentBoard()
    local panel=self.ui.assignments
    if not self:CanEditBulkBlessings() or not stamp or stamp.board~=board or stamp.epoch~=board.epoch
        or stamp.revision~=board.revision or stamp.scope~="raid" or stamp.practice~=panel.practice
        or (field~="player" and field~="backup") then return false end
    local job=self:BlessingDisplayJob(board,row.buff,panel.buffClass,nil,row.blessingChoices,row.blessingField)
    local outgoing=job and job[field] or ""
    self:CloseBlessingTargetsMenu()
    row.blessingChoices=nil;row.blessingField=nil
    if outgoing=="" then self:RenderAssignments();return true end
    local plan=self:AssignmentPlan(board)
    for _,assigned in ipairs(plan.rows) do
        if assigned.encounter=="raid" and assigned.kind=="buff" and assigned.buff==row.buff and assigned[field]==outgoing then
            assigned[field]=""
        end
    end
    return self:CommitSimpleAssignmentPlan(plan,board)
end

function A:OpenBlessingTargetsMenu(row)
    local panel=self.ui.assignments
    if panel.panel~="buffs" or not row:IsVisible() or not self:CanEditBulkBlessings() then return end
    local board=self:SimpleAssignmentBoard();if not board then return end
    local menu=panel.blessingTargetsMenu or panel.buildBlessingTargets()
    local wasOpen=menu:IsShown() and menu.owner==row
    self:CloseBlessingTargetsMenu()
    self:CloseSettingsDropdown()
    if wasOpen then return end

    local job=self:BlessingDisplayJob(board,row.buff,panel.buffClass,nil,row.blessingChoices,row.blessingField)
    local field=row.blessingField or (job and job.player=="" and job.backup~="" and "backup" or "player")
    local paladin=job and job[field] or ""
    if row.blessingChoices and row.blessingChoices[field]~=nil then paladin=row.blessingChoices[field] end
    menu.draft={board=board,epoch=board.epoch,revision=board.revision,buff=row.buff,
        field=field,paladin=paladin}
    menu.owner=row
    menu:ClearAllPoints();menu:SetPoint("TOPRIGHT",row.targets,"BOTTOMRIGHT",0,-3)
    menu:Show()
    menu:ReloadTargets()
end

function A:BuildBlessingTargetsMenu(panel,button,text)
    local menu=CreateFrame("Frame",nil,panel,"BackdropTemplate")
    menu:SetSize(340,315);menu:SetClampedToScreen(true)
    menu:SetFrameLevel(panel.content:GetFrameLevel()+15);menu:EnableMouse(true)
    self:StylePanel(menu)
    panel.blessingTargetsMenu=menu

    local function render()
        local draft=menu.draft
        local selected=draft.paladin~="" and A:FullDisplayName(draft.paladin) or "Choose a paladin"
        local role=draft.field=="backup" and "Backup" or "Primary"
        menu.paladin:SetText(draft.paladin~="" and (selected.." ("..role..")") or selected)
        local changed=false
        for i,control in ipairs(menu.classButtons) do
            local target=draft.targets[i]
            control.classLabel:SetText(target.label)
            control.reason:SetText(target.blocked or "")
            control.reason:SetShown(target.blocked~=nil)
            control:SetEnabled(draft.paladin~="" and not target.blocked)
            A:SetSettingsToggle(control,target.selected)
            A:SetControlReason(control,target.blocked or "Choose a Paladin before selecting target classes.")
            if target.selected~=target.initial then changed=true end
        end
        menu.apply:SetEnabled(changed)
    end

    function menu:ReloadTargets()
        local draft=self.draft
        draft.targets=A:BulkBlessingTargets(draft.board,draft.buff,draft.paladin,draft.field)
        for _,target in ipairs(draft.targets) do target.initial=target.selected end
        render()
    end

    menu.paladin=button(menu,"Choose a paladin",7,-7,326,function() end)
    A:BindSettingsDropdown(menu.paladin,function()
        local choices={}
        local players=A:SimpleAssignmentPlayerChoices("Choose a paladin",{kind="buff",buff=menu.draft.buff})
        for _,entry in ipairs(players) do
            if entry[2]~="" then
                choices[#choices+1]={entry[1].." (Primary)",{paladin=entry[2],field="player"}}
                choices[#choices+1]={entry[1].." (Backup)",{paladin=entry[2],field="backup"}}
            end
        end
        return choices
    end,function(choice)
        menu.draft.paladin=choice.paladin
        menu.draft.field=choice.field
        menu.owner.blessingChoices=menu.owner.blessingChoices or {}
        menu.owner.blessingChoices[choice.field]=choice.paladin
        menu.owner.blessingField=choice.field
        menu:ReloadTargets()
    end,button,326)

    menu.classButtons={}
    for i=1,#self.assignmentBuffClasses do
        local y=-38-(i-1)*27
        local control=button(menu,"",257,y,76,function()
            local target=menu.draft.targets[i]
            if menu.draft.paladin~="" and not target.blocked then target.selected=not target.selected;render() end
        end)
        A:StyleSettingsToggle(control)
        control.classLabel=text(menu,"",11,7,y-3,242)
        control.classLabel:SetMaxLines(1)
        control.reason=text(menu,"",9,7,y-16,242)
        control.reason:SetMaxLines(1);control.reason:SetTextColor(.65,.65,.65)
        menu.classButtons[i]=control
    end
    menu.apply=button(menu,"Apply",7,-283,159,function()
        local ok,err=A:ApplyBulkBlessings(menu.draft)
        A:CloseBlessingTargetsMenu()
        if not ok then A:Print(err) end
    end)
    button(menu,"Cancel",174,-283,159,function() A:CloseBlessingTargetsMenu() end)
    menu:Hide()
    return menu
end
