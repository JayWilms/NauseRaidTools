local _,A=...

function A:CanReassignRaidJobs()
    return self:CanImportRaidHelper() and self.Client:InGroup() and self:AssignmentLeader()==self.me
end

function A:ReassignOutgoingPlayers(board)
    local choices,names,seen={},{},{}
    for _,row in ipairs(board and board.rows or {}) do
        for _,name in ipairs({row.player,row.backup}) do
            if name~="" and not seen[name:lower()] then
                seen[name:lower()]=true;names[#names+1]=name
            end
        end
    end
    local live={};for name in pairs(self.roster or {}) do live[name:lower()]=true end
    table.sort(names,function(first,second)
        if live[first:lower()]~=live[second:lower()] then return not live[first:lower()] end
        return first:lower()<second:lower()
    end)
    for _,name in ipairs(names) do
        choices[#choices+1]={self:FullDisplayName(name)..(live[name:lower()] and "" or " (missing)"),name}
    end
    return choices
end

local function sameName(first,second)
    return first:lower()==second:lower()
end

local function reservedProviders(addon,board,row,field)
    local reserved={}
    local otherField=field=="player" and "backup" or "player"
    reserved[row[otherField]:lower()]=true
    local blessing=row.kind=="buff" and addon:AssignmentBuffClass(row.target)
    local curse=field=="player" and row.kind=="debuff" and addon.assignmentDebuffDefinitions[row.debuff].provider=="WARLOCK"
    if field=="player" and row.kind=="debuff" and addon:IsAssignmentJudgement(row.debuff) then
        local scopes={row.encounter}
        if row.encounter=="raid" then
            for _,encounter in ipairs(board.encounters) do scopes[#scopes+1]=encounter.id end
        end
        for _,scope in ipairs(scopes) do
            local effective=addon:EffectiveAssignments(scope,board)
            local applies=false
            for _,other in ipairs(effective) do if other.id==row.id then applies=true;break end end
            if applies then
                for _,other in ipairs(effective) do
                    if other.id~=row.id and other.kind=="debuff" and addon:IsAssignmentJudgement(other.debuff) then
                        reserved[other.player:lower()]=true
                    end
                end
            end
        end
    end
    if blessing or curse or row.kickOrder or row.kind=="tranq" then
        for _,other in ipairs(board.rows) do
            if other.id~=row.id then
                if blessing and other.kind=="buff" and other.target==row.target then
                    reserved[other.player:lower()]=true;reserved[other.backup:lower()]=true
                elseif curse and other.kind=="debuff" and addon.assignmentDebuffDefinitions[other.debuff].provider=="WARLOCK" then
                    reserved[other.player:lower()]=true
                elseif row.kickOrder and field=="player" and other.kickOrder and other.encounter==row.encounter then
                    reserved[other.player:lower()]=true
                elseif row.kind=="tranq" and field=="player" and other.kind=="tranq" and other.encounter==row.encounter and other.marker==row.marker then
                    reserved[other.player:lower()]=true
                end
            end
        end
    end
    return reserved
end

local function canTakeJob(addon,board,row,field,outgoing,name)
    if name=="" then return true end
    if sameName(outgoing,name) or not (addon.roster or {})[name] or not addon:BuffProviderAvailable(name,false) then return false end
    if reservedProviders(addon,board,row,field)[name:lower()] then return false end
    return addon:AssignmentPlayerEligible(name,row,false)
end

function A:PreviewRaidJobReassignments(outgoing,preferred)
    if not self:CanReassignRaidJobs() then return end
    local board=self:AssignmentBoard()
    if not board or board.owner~=self.me or type(outgoing)~="string" or outgoing=="" then return end
    local draft={board=board,epoch=board.epoch,revision=board.revision,outgoing=outgoing,jobs={}}
    local available={}
    for name in pairs(self.roster or {}) do
        if not sameName(outgoing,name) and self:BuffProviderAvailable(name,false) then available[#available+1]=name end
    end
    table.sort(available)
    local eligibleByJob={}
    for _,row in ipairs(board.rows) do
        local field=sameName(row.player,outgoing) and "player" or sameName(row.backup,outgoing) and "backup"
        if field then
            local eligibilityKey=row.kind..":"..row.buff..":"..row.debuff
            local eligible=eligibleByJob[eligibilityKey]
            if not eligible then
                eligible={};eligibleByJob[eligibilityKey]=eligible
                for _,name in ipairs(available) do
                    if self:AssignmentPlayerEligible(name,row,false) then eligible[#eligible+1]=name end
                end
            end
            local choices={{field=="player" and "Leave unfilled" or "Leave without backup",""}}
            local reserved=reservedProviders(self,board,row,field)
            local pick
            for _,name in ipairs(eligible) do
                if not reserved[name:lower()] then
                    choices[#choices+1]={self:FullDisplayName(name),name}
                    if preferred and sameName(preferred,name) then pick=name end
                end
            end
            if not pick and #choices==2 then pick=choices[2][2] end
            local label=self:AssignmentJobLabel(row)
            if row.marker~=0 and row.job~="" and not row.kickOrder and row.kind~="tranq" then label=self.assignmentRoles[row.role].." / "..label end
            local target=self:AssignmentTarget(row,row.encounter,board)
            if target~="" and (target~=row.job or row.kind=="tranq") then label=label.." / "..target end
            if field=="backup" then label=label.." (backup)" end
            draft.jobs[#draft.jobs+1]={id=row.id,field=field,scope=self:AssignmentEncounterName(row.encounter,board),label=label,choices=choices,pick=pick}
        end
    end
    return draft
end

function A:ApplyRaidJobReassignments(draft)
    if not self:CanReassignRaidJobs() or not draft then return false,"The raid leader can apply assignment changes outside combat." end
    local board=self:AssignmentBoard()
    if board~=draft.board or board.epoch~=draft.epoch or board.revision~=draft.revision then
        return false,"The assignment plan changed. Select the outgoing player again to refresh the assignments."
    end
    if #draft.jobs==0 then return false,"This player has no assignments to reassign." end
    local plan=self:AssignmentPlan(board)
    local rows={};for _,row in ipairs(plan.rows) do rows[row.id]=row end
    for _,job in ipairs(draft.jobs) do
        local row=rows[job.id]
        if not row or (job.field~="player" and job.field~="backup") or not sameName(row[job.field],draft.outgoing) then
            return false,"The assignment plan changed. Select the outgoing player again to refresh the assignments."
        end
        if type(job.pick)~="string" then return false,"Choose a replacement or leave the assignment unfilled." end
        if not canTakeJob(self,plan,row,job.field,draft.outgoing,job.pick) then
            return false,"A replacement is unavailable or ineligible. Select the outgoing player again to refresh the choices."
        end
        row[job.field]=job.pick
        if row.kickOrder and job.field=="player" then row.kickManual=job.pick~="" and true or nil end
    end
    if not self:CommitAssignmentPlan(plan) then return false,"The replacements could not be saved. Review the selections." end
    return true
end

function A:RenderRaidJobReassignments(message)
    local f=self.ui.raidJobReassignments
    local draft=f.draft
    local jobs=draft and draft.jobs or {}
    local review,open=0,0
    for _,job in ipairs(jobs) do
        if job.pick==nil then review=review+1 elseif job.pick=="" then open=open+1 end
    end
    f.player:SetText(draft and self:FullDisplayName(draft.outgoing) or "Choose outgoing player")
    f.status:SetText(message or (draft and string.format("%d assignments  |  %d to review  |  %d left open",#jobs,review,open) or "Choose a player to review their raid-wide and boss assignments."))
    f.content:SetHeight(math.max(1,#jobs*42));self:RefreshScrollChrome(f.scroll);f.renderRows()
    f.apply:SetEnabled(#jobs>0 and review==0)
end

function A:ShowRaidJobReassignments(outgoing,preferred)
    if not self:CanReassignRaidJobs() then return end
    self:RefreshRoster()
    if not self:CanReassignRaidJobs() then return end
    local u=self.ui
    if not u.raidJobReassignments then u.buildRaidJobReassignments();u.buildRaidJobReassignments=nil end
    local f=u.raidJobReassignments
    f.draft=outgoing and self:PreviewRaidJobReassignments(outgoing,preferred) or nil
    f.scroll:SetVerticalScroll(0);self:RenderRaidJobReassignments();f:Show();self:FocusWindow(f)
end

function A:BuildRaidJobReassignments(u,window,text,button)
    local f=window("NauseRaidToolsRaidJobReassignments","Reassign Assignments",705,458,true)
    u.raidJobReassignments=f
    f:HookScript("OnHide",function() A:CloseSettingsDropdown();f.draft=nil end)
    f.player=button(f,"Choose outgoing player",18,-50,300,function() end)
    self:BindSettingsDropdown(f.player,function() return A:ReassignOutgoingPlayers(A:AssignmentBoard()) end,function(name)
        A:RefreshRoster()
        f.draft=A:PreviewRaidJobReassignments(name);f.scroll:SetVerticalScroll(0);A:RenderRaidJobReassignments()
    end,button,300)
    f.status=text(f,"",11,18,-87,665);f.status:SetHeight(32);f.status:SetWordWrap(true)
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",18,-125);f.scroll:SetSize(660,276)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(650,1);f.scroll:SetScrollChild(f.content)
    f.rows={}
    local function createRow(slot)
        local row=CreateFrame("Frame",nil,f.content);row:SetSize(650,42);A:StyleDataRow(row,slot)
        row.scope=text(row,"",10,8,-4,407);row.scope:SetMaxLines(1)
        row.label=text(row,"",11,8,-21,407);row.label:SetMaxLines(1)
        row.replacement=button(row,"Choose replacement",420,-8,222,function() end)
        local menuJob
        A:BindSettingsDropdown(row.replacement,function()
            menuJob=row.job
            return menuJob and menuJob.choices or {}
        end,function(pick)
            if menuJob and menuJob==row.job then menuJob.pick=pick;A:RenderRaidJobReassignments() end
        end,button,240)
        f.rows[slot]=row;return row
    end
    f.renderRows=function()
        local jobs=f.draft and f.draft.jobs or {}
        local offset=math.floor(f.scroll:GetVerticalScroll()/42)
        local visible=math.ceil(f.scroll:GetHeight()/42)+1
        for slot=1,visible do
            local index=offset+slot
            local job=jobs[index]
            local row=f.rows[slot]
            if job then
                row=row or createRow(slot);row.job=job
                row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(index-1)*42)
                row.scope:SetText(job.scope);row.label:SetText(job.label)
                local label=#job.choices==1 and "No eligible replacement" or "Choose replacement"
                if job.pick=="" then label=job.choices[1][1]
                elseif job.pick then label=A:FullDisplayName(job.pick) end
                row.replacement:SetText(label);row:Show()
            elseif row then row.job=nil;row:Hide() end
        end
    end
    f.scroll:HookScript("OnVerticalScroll",function() A:CloseSettingsDropdown();f.renderRows() end)
    f.apply=button(f,"Apply Changes",488,-420,195,function()
        A:CloseSettingsDropdown();A:RefreshRoster()
        local ok,err=A:ApplyRaidJobReassignments(f.draft)
        if ok then f:Hide();A:Print("Raid assignments updated.") else A:RenderRaidJobReassignments(err) end
    end)
end
