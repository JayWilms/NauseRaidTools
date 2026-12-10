local _,A=...
local groupPairs={"1-2","3-4","5-6","7-8"}
local cleanupKinds={"decurse","dispel","purge"}

function A:CanAutoFillAssignments(panel,scope)
    local f=self.ui and self.ui.assignments
    if not f or not scope then return false end
    if (panel~="debuffs" or scope~="raid") and (panel~="cleanup" or scope=="raid") then return false end
    if f.practice then return true end
    return not self.Client:Combat() and self:CanEditAssignments() and self:AssignmentLeader()==self.me
end

local function isCurrent(addon,stamp,panel)
    local board=addon:SimpleAssignmentBoard()
    return addon:CanAutoFillAssignments(panel,stamp.scope) and board and board==stamp.board and board.epoch==stamp.epoch
        and board.revision==stamp.revision and addon:SimpleAssignmentScope()==stamp.scope
end

local function rosterGroups(addon,source,names)
    local groups={}
    for _,name in ipairs(names) do
        local group
        if source=="import" then
            local entry=addon:ImportedRaidHelperMember(name);group=entry and entry.group
        elseif source=="live" then
            local unit=addon.roster[name]
            local index=type(unit)=="string" and tonumber(unit:match("^raid(%d+)$"))
            if index then
                local ok,_,_,value=addon.Client:Call("GetRaidRosterInfo",index)
                if ok and not (issecretvalue and issecretvalue(value)) and type(value)=="number"
                    and value%1==0 and value>=1 and value<=8 then group=value end
            end
        end
        if group then groups[group]=true end
    end
    if not next(groups) then
        for i=1,math.min(8,math.ceil(#names/5)) do groups[i]=true end
    end
    return groups
end

local function defaultTargets(groups,providers)
    local pairsNeeded={}
    for index,coverage in ipairs(groupPairs) do
        if groups[index*2-1] or groups[index*2] then pairsNeeded[#pairsNeeded+1]=coverage end
    end
    if providers==1 or #pairsNeeded<2 then return {"raid"} end
    if providers==2 and #pairsNeeded>2 then return {"1-4","5-8"} end
    if providers==3 and #pairsNeeded==4 then return {"1-2","3-4","5-8"} end
    return pairsNeeded
end

function A:AssignmentAutoFillOptions(stamp,panel,source)
    local options={}
    local effective=self:EffectiveAssignments(stamp.scope,stamp.board)
    local names=self:AssignmentRosterNames(source)
    local groups=rosterGroups(self,source,names)
    if panel=="debuffs" then
        for _,key in ipairs(self.assignmentDebuffOrder) do
            if not self:IsAssignmentJudgement(key) then
                local row=self:MarkerBoardRow(stamp.board,stamp.scope,"debuff",nil,nil,key,effective,1)
                options[#options+1]={key=key,kind="debuff",debuff=key,slot=1,label=self.assignmentDebuffDefinitions[key].label,
                    previous=row,enabled=row~=nil,coverage=""}
            end
        end
    else
        for _,kind in ipairs(cleanupKinds) do
            local definition=self.assignmentCleanupDefinitions[kind]
            local limit=definition.enemy and 1 or #groupPairs
            local existing={}
            for slot=1,limit do existing[slot]=self:MarkerBoardRow(stamp.board,stamp.scope,kind,nil,nil,nil,effective,slot) end
            local defaults={}
            if not definition.enemy and not next(existing) then
                local providers=0
                for _,name in ipairs(names) do
                    if self:AssignmentPlayerEligible(name,{kind=kind,encounter=stamp.scope},source=="practice") then providers=providers+1 end
                end
                defaults=defaultTargets(groups,providers)
            end
            for slot=1,limit do
                local row=existing[slot]
                local target=row and row.target or (definition.enemy and "Enemy target" or defaults[slot] or groupPairs[slot])
                local targetPlayer=row and row.targetPlayer or ""
                local coverage=definition.enemy and "Enemy target" or (targetPlayer~="" and self:FullDisplayName(targetPlayer) or self:AssignmentCoverageLabel(target))
                options[#options+1]={key=kind..":"..slot,kind=kind,slot=slot,label=definition.label..(definition.enemy and "" or " "..slot),
                    previous=row,enabled=false,coverage=coverage,target=target,targetPlayer=targetPlayer}
            end
        end
    end
    return options,groups,names
end

local function trackedKind(addon,kind,debuff)
    if kind=="debuff" then return addon.assignmentDebuffDefinitions[debuff].provider=="WARLOCK" and "curse" or nil end
    return kind
end

local function assignmentCounts(addon,preview)
    local primaryGaps,backupGaps=0,0
    local groupsCovered,groupsNeeded={},{}
    for _,job in ipairs(preview.jobs) do
        if not job.primaryAvailable then primaryGaps=primaryGaps+1 end
        if not job.backupAvailable then backupGaps=backupGaps+1 end
        if (job.kind=="decurse" or job.kind=="dispel") and job.targetPlayer=="" then
            local needed=groupsNeeded[job.kind] or {};groupsNeeded[job.kind]=needed
            groupsCovered[job.kind]=groupsCovered[job.kind] or {}
            for group in pairs(preview.groups) do
                if addon:BuffReminderCoverage(job.target,group) then needed[group]=true end
            end
        end
    end
    for _,job in ipairs(preview.coverageJobs) do
        local covering=groupsCovered[job.kind]
        if covering and job.primaryAvailable and job.targetPlayer=="" then
            for group in pairs(preview.groups) do
                if addon:BuffReminderCoverage(job.target,group) then covering[group]=true end
            end
        end
    end
    local gaps={}
    for _,kind in ipairs({"decurse","dispel"}) do
        local covered=groupsCovered[kind]
        if covered then
            local missing={}
            for group=1,8 do if groupsNeeded[kind][group] and not covered[group] then missing[#missing+1]=group end end
            if #missing>0 then
                local label=kind=="dispel" and "Magic dispel" or "Decurse"
                gaps[#gaps+1]=label.." groups without a primary: "..table.concat(missing,", ")
            end
        end
    end
    return primaryGaps,backupGaps,gaps
end

function A:PreviewAssignmentAutoFill(stamp,panel,source,selected)
    if not isCurrent(self,stamp,panel) then return nil,"Choose the appropriate raid or boss plan and open Auto-Assign again." end
    local options,groups,names=self:AssignmentAutoFillOptions(stamp,panel,source)
    local draft={stamp=stamp,source=source,panel=panel,groups=groups,jobs={},coverageJobs={}}
    local eligible={}
    local function providerPool(option)
        local key=option.debuff or option.kind
        if not eligible[key] then
            local list,lookup={},{}
            for _,name in ipairs(names) do
                if self:AssignmentPlayerEligible(name,{kind=option.kind,debuff=option.debuff,encounter=stamp.scope},source=="practice") then
                    list[#list+1]=name;lookup[name:lower()]=true
                end
            end
            eligible[key]={list=list,lookup=lookup}
        end
        return eligible[key]
    end
    local used={}
    -- Existing primaries reserve their duties, including rows left out of this fill.
    for _,option in ipairs(options) do
        local row=option.previous
        local kind=trackedKind(self,option.kind,option.debuff)
        if kind then
            local namesForKind=used[kind] or {};used[kind]=namesForKind
            if row and row.player~="" then
                local key=row.player:lower();namesForKind[key]=(namesForKind[key] or 0)+1
            end
        end
        if selected[option.key] then
            draft.jobs[#draft.jobs+1]=option
            draft.coverageJobs[#draft.coverageJobs+1]=option
        elseif row and (option.kind=="decurse" or option.kind=="dispel") then
            option.primaryAvailable=providerPool(option).lookup[row.player:lower()]==true
            draft.coverageJobs[#draft.coverageJobs+1]=option
        end
    end
    if #draft.jobs==0 then return nil,"Select at least one job to fill." end
    for _,job in ipairs(draft.jobs) do
        local pool=providerPool(job)
        local previous=job.previous
        local reserved=used[trackedKind(self,job.kind,job.debuff)] or {}
        job.player=previous and previous.player or ""
        job.backup=previous and previous.backup or ""
        if job.player=="" then
            for _,name in ipairs(pool.list) do
                if not reserved[name:lower()] and name:lower()~=job.backup:lower() then
                    job.player=name;reserved[name:lower()]=1;break
                end
            end
        end
        job.primaryAvailable=pool.lookup[job.player:lower()]==true
        if job.kind=="debuff" and trackedKind(self,job.kind,job.debuff)=="curse" and (reserved[job.player:lower()] or 0)>1 then
            job.primaryAvailable=false;job.primaryConflict=true
        end
    end
    for _,job in ipairs(draft.jobs) do
        local pool=providerPool(job)
        local kind=trackedKind(self,job.kind,job.debuff)
        local primaries=used[kind] or {}
        if job.backup=="" and job.player~="" then
            for _,name in ipairs(pool.list) do
                if name:lower()~=job.player:lower() and not primaries[name:lower()] then job.backup=name;break end
            end
            if job.backup=="" and kind~="curse" then
                for _,name in ipairs(pool.list) do
                    if name:lower()~=job.player:lower() then job.backup=name;break end
                end
            end
        end
        job.backupAvailable=pool.lookup[job.backup:lower()]==true and (kind~="curse" or not primaries[job.backup:lower()])
    end
    draft.primaryGaps,draft.backupGaps,draft.groupGaps=assignmentCounts(self,draft)
    return draft
end

function A:ApplyAssignmentAutoFill(draft)
    local stamp=draft.stamp
    if not isCurrent(self,stamp,draft.panel) then return false,"The assignment plan changed. Open Auto-Assign again." end
    local plan=self:AssignmentPlan(stamp.board)
    local live={};for _,name in ipairs(self:AssignmentRosterNames(draft.source)) do live[name:lower()]=true end
    local writes=0
    for _,job in ipairs(draft.jobs) do
        local previous=job.previous
        local enabled=not previous
        local playerChanged=job.player~="" and (not previous or previous.player=="")
        local backupChanged=job.backup~="" and (not previous or previous.backup=="")
        if enabled or playerChanged or backupChanged then
            for _,value in ipairs({playerChanged and job.player or "",backupChanged and job.backup or ""}) do
                if value~="" and (not live[value:lower()] or not self:AssignmentPlayerEligible(value,
                    {kind=job.kind,debuff=job.debuff,encounter=stamp.scope},draft.source=="practice")) then
                    return false,"A suggested player is unavailable. Go back and generate a fresh preview."
                end
            end
            local cell={kind=job.kind,debuff=job.debuff,slot=job.slot,encounter=stamp.scope}
            local function write(field,value)
                cell.field=field;cell.value=value
                return self:EditMarkerBoardCell(plan,cell)
            end
            if (enabled or playerChanged) and not write("player",job.player) then return false,"The plan could not be updated." end
            if backupChanged and not write("backup",job.backup) then return false,"The backup could not be saved." end
            if enabled and (job.kind=="dispel" or job.kind=="decurse") and not write("coverage",job.target) then
                return false,"The group coverage could not be saved."
            end
            writes=writes+1
        end
    end
    if writes==0 then return false,"There are no empty jobs with new assignments to apply." end
    if not self:CommitSimpleAssignmentPlan(plan,stamp.board) then return false,"The plan could not be saved." end
    return true
end

function A:ShowAssignmentAutoFill()
    local panel=self.ui.assignments.panel
    local scope=self:SimpleAssignmentScope()
    if not self:CanAutoFillAssignments(panel,scope) then return end
    local board=self:SimpleAssignmentBoard()
    if not board then return end
    local u=self.ui
    if not u.assignmentAutoFill then u.buildAssignmentAutoFill();u.buildAssignmentAutoFill=nil end
    local f=u.assignmentAutoFill
    f.stamp={board=board,epoch=board.epoch,revision=board.revision,scope=scope}
    f.panel=panel;f.source=self:DefaultAssignmentRosterSource();f.overrides={};f.draft=nil
    if f.source=="live" then self:RefreshRoster() end
    f.options=self:AssignmentAutoFillOptions(f.stamp,panel,f.source)
    self:RenderAssignmentAutoFill();f:Show();self:FocusWindow(f)
end

function A:RenderAssignmentAutoFill(message)
    local f=self.ui.assignmentAutoFill
    local draft=f.draft
    f.title:SetText((f.panel=="debuffs" and "Auto-Assign Debuffs" or "Auto-Assign Dispels & Decurse").." | "
        ..self:AssignmentEncounterName(f.stamp.scope,f.stamp.board))
    local rosterSources=self:AssignmentRosterSources()
    f.sourceButton:SetShown(not draft);f.sourceButton:SetEnabled(#rosterSources>1)
    for _,choice in ipairs(rosterSources) do if choice[2]==f.source then f.sourceButton:SetText(choice[1]);break end end
    f.preview:SetShown(not draft);f.back:SetShown(draft~=nil);f.apply:SetShown(draft~=nil)
    f.primaryHeading:SetShown(draft~=nil);f.backupHeading:SetShown(draft~=nil)
    f.gaps:SetText(draft and table.concat(draft.groupGaps,"\n") or "")
    local summary=draft and string.format("%d jobs  |  %d primary gaps  |  %d backup gaps",#draft.jobs,draft.primaryGaps,draft.backupGaps)
        or (f.panel=="cleanup" and "Select only the dispels, decurses and Purge needed for this boss."
            or "Select the debuffs to fill. Existing assignments are kept.")
    f.status:SetText(message or summary)
    local jobs=draft and draft.jobs or f.options
    local function provider(name,available,emptyText)
        if name=="" then return emptyText end
        return self:FullDisplayName(name)..(available and "" or " (unavailable)")
    end
    for index,row in ipairs(f.rows) do
        local job=jobs[index]
        row:SetShown(job~=nil)
        row.toggle:SetShown(not draft)
        row.primary:SetShown(draft~=nil);row.backup:SetShown(draft~=nil)
        if job then
            row.job:SetText(job.label);row.coverage:SetText(job.coverage)
            row.job:ClearAllPoints();row.coverage:ClearAllPoints()
            row.job:SetPoint("TOPLEFT",draft and 7 or 108,-11)
            row.coverage:SetPoint("TOPLEFT",draft and 243 or 369,-11)
            if draft then
                row.primary:SetText(provider(job.player,job.primaryAvailable,"Unfilled"))
                if job.primaryConflict then row.primary:SetText(self:FullDisplayName(job.player).." (conflicting curse)") end
                row.backup:SetText(provider(job.backup,job.backupAvailable,"No backup"))
            else
                local enabled=f.overrides[job.key]
                if enabled==nil then enabled=job.enabled end
                row.toggle:SetText(enabled and "Selected" or "Include")
            end
        end
    end
end

function A:BuildAssignmentAutoFillUI(u,window,text,button)
    local f=window("NauseRaidToolsAssignmentAutoFill","Auto-Assign",800,530,true)
    u.assignmentAutoFill=f
    f:HookScript("OnHide",function() A:CloseSettingsDropdown();f.draft=nil;f.options=nil end)
    f.status=text(f,"",11,19,-53,756);f.status:SetHeight(34);f.status:SetWordWrap(true)
    f.primaryHeading=text(f,"Primary",11,442,-92,145)
    f.backupHeading=text(f,"Backup",11,620,-92,146)
    f.rows={}
    for i=1,9 do
        local row=CreateFrame("Frame",nil,f);row:SetSize(756,34);row:SetPoint("TOPLEFT",19,-114-(i-1)*35)
        A:StyleDataRow(row,i)
        row.toggle=button(row,"Include",6,-4,90,function()
            local job=f.options[i]
            local enabled=f.overrides[job.key]
            if enabled==nil then enabled=job.enabled end
            f.overrides[job.key]=not enabled;A:RenderAssignmentAutoFill()
        end)
        row.job=text(row,"",11,108,-11,229);row.job:SetMaxLines(1)
        row.coverage=text(row,"",11,369,-11,178);row.coverage:SetMaxLines(1)
        row.primary=text(row,"",11,423,-11,176);row.primary:SetMaxLines(1)
        row.backup=text(row,"",11,601,-11,149);row.backup:SetMaxLines(1)
        f.rows[i]=row
    end
    f.gaps=text(f,"",11,19,-438,755);f.gaps:SetHeight(36);f.gaps:SetWordWrap(true)
    f.sourceButton=button(f,"Live Group",19,-488,215,function() end)
    self:BindSettingsDropdown(f.sourceButton,function() return A:AssignmentRosterSources() end,function(source)
        f.source=source
        if source=="live" then A:RefreshRoster() end
        f.options=A:AssignmentAutoFillOptions(f.stamp,f.panel,source);A:RenderAssignmentAutoFill()
    end,button,215)
    f.preview=button(f,"Preview Auto-Assign",568,-488,207,function()
        A:CloseSettingsDropdown()
        if f.source=="live" then A:RefreshRoster() end
        f.options=A:AssignmentAutoFillOptions(f.stamp,f.panel,f.source)
        local selected={}
        for _,job in ipairs(f.options) do
            local enabled=f.overrides[job.key]
            if enabled==nil then enabled=job.enabled end
            selected[job.key]=enabled
        end
        local draft,err=A:PreviewAssignmentAutoFill(f.stamp,f.panel,f.source,selected)
        f.draft=draft;A:RenderAssignmentAutoFill(err)
    end)
    f.back=button(f,"Back to Jobs",19,-488,170,function()
        f.draft=nil;f.options=A:AssignmentAutoFillOptions(f.stamp,f.panel,f.source);A:RenderAssignmentAutoFill()
    end)
    f.apply=button(f,"Apply Assignments",568,-488,207,function()
        if f.source=="live" then A:RefreshRoster() end
        local ok,err=A:ApplyAssignmentAutoFill(f.draft)
        if ok then f:Hide();A:Print("Raid assignments updated.") else A:RenderAssignmentAutoFill(err) end
    end)
end
