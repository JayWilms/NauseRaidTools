local _,A=...
local panels={tank="tanks",healer="tanks",interrupt="kicks",banish="cc",sheep="cc",tranq="cc",
    buff="buffs",debuff="debuffs",dispel="cleanup",decurse="cleanup",purge="cleanup"}
local issuePitch=42

function A:CanViewPrePullCheck()
    return not self.demo and self.Client:InGroup() and self:CanEditAssignments()
end

function A:PersonalPrePullScope(board)
    if not board then return end
    local selected=self.ui.myAssignments.section
    for _,encounter in ipairs(board.encounters) do
        if encounter.id==selected then return selected end
    end
    return board.activeEncounter
end

local function jobLabel(addon,row,scope,board,effective)
    local job=addon:AssignmentJobLabel(row)
    if row.marker~=0 and row.job~="" and not row.kickOrder and row.kind~="tranq" then job=addon.assignmentRoles[row.role].." / "..job end
    local target=addon:AssignmentTarget(row,scope,board,effective)
    return target~="" and (target~=row.job or row.kind=="tranq") and (job.." / "..target) or job
end

function A:BuildPrePullReport(board,scope)
    if self.Client:Combat() then return end
    local report={rows={},coverage=0,backupIssues=0,kickSlots=0,configured=0,ready={Ready=0}}
    local namesByKey,names={},{}
    for name in pairs(self.roster or {}) do namesByKey[name:lower()]=name;names[#names+1]=name end
    table.sort(names)
    local availability={}
    local function unavailable(name)
        if name=="" then return "Unassigned" end
        local key=name:lower()
        local value=availability[key]
        if value==nil then
            local live=namesByKey[key]
            if not live then value="Missing"
            elseif not self:BuffProviderAvailable(live,false) then value="Unavailable"
            else value=false end
            availability[key]=value
        end
        return value
    end
    local function issue(row,title,detail,outgoing,category)
        report.rows[#report.rows+1]={row=row,title=title,detail=detail,outgoing=outgoing,category=category}
        if category then report[category]=report[category]+1 end
    end

    local effective=board and self:EffectiveAssignments(scope,board) or {}
    local kickTargets=board and board.kickTargets and board.kickTargets[scope] or {}
    local rotations={}
    for _,row in ipairs(effective) do
        if row.kickOrder and kickTargets[row.marker] then
            local seats=rotations[row.marker] or {};rotations[row.marker]=seats
            seats[row.kickOrder]=row
        end
    end
    local kickCounts={}
    for marker,settings in pairs(kickTargets) do
        local seats=rotations[marker] or {};rotations[marker]=seats
        seats[1]=seats[1] or self:MarkerBoardRow(board,scope,"interrupt",marker,nil,nil,effective)
        for position=1,settings.count do
            local seat=seats[position]
            if seat and seat.player~="" then
                local key=seat.player:lower();kickCounts[key]=(kickCounts[key] or 0)+1
            end
        end
    end
    for _,marker in ipairs(self.assignmentMarkers) do
        local settings=kickTargets[marker[1]]
        if settings then
            report.configured=report.configured+1
            local seats=rotations[marker[1]]
            local covered,firstMissing,namedMissing=0,nil,{}
            for position=1,settings.count do
                local seat=seats[position]
                local player=seat and seat.player or ""
                local doubleBooked=(kickCounts[player:lower()] or 0)>1
                if not unavailable(player) and not doubleBooked then covered=covered+1
                elseif player~="" then
                    firstMissing=firstMissing or player
                    namedMissing[#namedMissing+1]=self:FullDisplayName(player)..(doubleBooked and " (assigned twice)" or "")
                end
            end
            if covered<settings.count then
                local detail=string.format("%d of %d kickers available",covered,settings.count)
                if #namedMissing>0 then detail=detail.."  |  Check: "..table.concat(namedMissing,", ") end
                issue({kind="interrupt",encounter=scope,marker=marker[1],rotation=true},self:KickTargetLabel(marker[1],settings.name),detail,firstMissing,"coverage")
                report.kickSlots=report.kickSlots+settings.count-covered
            end
        end
    end
    for _,row in ipairs(effective) do
        local plannedKick=row.kind=="interrupt" and kickTargets[row.marker]
        if not row.kickOrder and not plannedKick and (row.encounter==scope or row.player~="" or row.backup~="") then
            report.configured=report.configured+1
            local missing=unavailable(row.player)
            local backupStatus=unavailable(row.backup)
            if missing or (row.backup~="" and backupStatus) then
                local title=jobLabel(self,row,scope,board,effective)
                if missing then
                    local detail=row.player=="" and "No primary" or missing..": "..self:FullDisplayName(row.player)
                    if not backupStatus then detail=detail.."  |  Backup available: "..self:FullDisplayName(row.backup) end
                    issue(row,title,detail,row.player~="" and row.player or nil,backupStatus and "coverage" or nil)
                end
                if row.backup~="" and backupStatus then
                    issue(row,title,"Backup "..backupStatus:lower()..": "..self:FullDisplayName(row.backup),row.backup,"backupIssues")
                end
            end
        end
    end

    local check=self.raidReadyCheck
    if check and self.Client:Uptime()<=check.expires+90 then
        report.ready.active=true;report.ready.total=#names
        for _,name in ipairs(names) do
            local status=self:RaidCheckReadyStatus(name,self.roster[name])
            report.ready[status]=(report.ready[status] or 0)+1
            if status~="Ready" then report.rows[#report.rows+1]={title=self:FullDisplayName(name),detail=status,readyStatus=status} end
        end
    end
    return report
end

function A:RefreshPrePullCheck()
    local f=self.ui and self.ui.prePullCheck
    if not f or not f:IsShown() then return end
    if not self:CanViewPrePullCheck() then f:Hide();return end
    local board=self:AssignmentBoard()
    local scope=board and (f.fromMyAssignments and self:PersonalPrePullScope(board) or self:SimpleAssignmentScope())
    local report=self:BuildPrePullReport(board,scope)
    f.title:SetText("Pre-Pull Check | "..(scope and self:AssignmentEncounterName(scope,board) or "Assignments"))
    local selected=f.selected
    if report and selected and f.scope==scope then
        for _,entry in ipairs(report.rows) do
            if entry.row and selected.row and entry.row.id==selected.row.id and entry.row.marker==selected.row.marker
                and entry.title==selected.title and entry.detail==selected.detail then selected=entry;break end
        end
    end
    if selected==f.selected then selected=nil end
    f.selected=selected;f.scope=scope;f.report=report
    local summary="Waiting for the raid assignment plan."
    local ready=""
    if self.Client:Combat() then summary="Pre-Pull Check resumes after combat."
    elseif report then
        if board then
            if report.configured==0 then summary="No assignments saved for this view."
            elseif report.coverage==0 then summary="All configured assignments have coverage."
            else summary=string.format("%d coverage issues  |  %d missing kick slots",report.coverage,report.kickSlots) end
            if report.backupIssues>0 then summary=summary..string.format("  |  %d backup issues",report.backupIssues) end
        end
        if report.ready.active then
            ready=string.format("Ready check: %d/%d ready  |  %d waiting  |  %d not ready  |  %d no reply  |  %d unchecked",
                report.ready.Ready,report.ready.total,report.ready.Waiting or 0,report.ready["Not ready"] or 0,
                report.ready["No reply"] or 0,report.ready["Not checked"] or 0)
        else ready="Ready check: no recent responses recorded." end
    end
    f.summary:SetText(summary);f.ready:SetText(ready)
    -- A one-shot deadline keeps a visible ready check current without an update loop.
    local readyRecord=report and report.ready.active and self.raidReadyCheck
    local deadline
    if readyRecord then
        local now=self.Client:Uptime()
        deadline=(not readyRecord.finished and now<readyRecord.expires) and readyRecord.expires or readyRecord.expires+90
        if f.readyDeadline~=deadline then
            f.readyDeadline=deadline
            self.Client:Call("C_Timer.After",math.max(.05,deadline-now+.05),function()
                if f.readyDeadline==deadline then f.readyDeadline=nil;self:RefreshPrePullCheck() end
            end)
        end
    else f.readyDeadline=nil end
    self:SizeLootScroll(f.scroll,f.content,report and #report.rows or 0,issuePitch)
    f.renderRows()
    local editable=report~=nil and not self.Client:Combat()
    f.edit:SetEnabled(not self.Client:Combat() and self:CanViewPrePullCheck())
    local hasAssignments=#self:ReassignOutgoingPlayers(board)>0
    f.reassign:SetEnabled(editable and hasAssignments and self:CanReassignRaidJobs())
    self:SetControlReason(f.edit,"Assignments can be opened outside combat.")
    self:SetControlReason(f.reassign,not hasAssignments and "No player assignments to reassign. Open Assignments to set them up."
        or "Only the group leader can reassign assignments outside combat.")
end

function A:ShowPrePullCheck(fromMyAssignments)
    if not self:CanViewPrePullCheck() then return end
    local u=self.ui
    local source=fromMyAssignments and u.myAssignments or u.assignments
    if source.practice then return end
    if not u.prePullCheck then u.buildPrePullCheck();u.buildPrePullCheck=nil end
    local f=u.prePullCheck
    self:RefreshRoster()
    if not self:CanViewPrePullCheck() then return end
    f.fromMyAssignments=fromMyAssignments==true
    f.selected=nil;f.scroll:SetVerticalScroll(0)
    f:Show();self:RefreshPrePullCheck();self:FocusWindow(f)
end

function A:OpenPrePullAssignment(entry)
    if not self:CanViewPrePullCheck() or self.Client:Combat() then return end
    local scope=self.ui.prePullCheck.scope
    local row=entry and entry.row
    self.ui.prePullCheck:Hide();self:OpenSimpleAssignmentsBoard(false)
    local assignments=self.ui.assignments
    if not row then
        if scope and scope~=self:SimpleAssignmentScope() then assignments.viewEncounter=scope end
        self:RenderAssignments();return
    end
    local panel=panels[row.kind]
    if panel then
        assignments.panel=panel
        local class=row.kind=="buff" and self:AssignmentBuffClass(row.target)
        if class then assignments.buffClass=class end
        if row.encounter~=self:SimpleAssignmentScope() then assignments.viewEncounter=row.encounter end
        assignments.scroll:SetVerticalScroll(0);self:RenderAssignments()
        if class then
            assignments.scroll:SetVerticalScroll(math.max(0,assignments.content:GetHeight()-assignments.scroll:GetHeight()))
        end
    else
        self:ShowAdvancedAssignments();self.ui.assignmentAdvanced.viewEncounter=row.encounter
        self:RenderAdvancedAssignments()
    end
end

function A:BuildPrePullCheckUI(u,window,text,button)
    local f=window("NauseRaidToolsPrePullCheck","Pre-Pull Check",780,455,true)
    u.prePullCheck=f
    local updates={"UNIT_CONNECTION","UNIT_FLAGS","PLAYER_REGEN_ENABLED","PLAYER_REGEN_DISABLED"}
    f:HookScript("OnShow",function() for _,event in ipairs(updates) do f:RegisterEvent(event) end end)
    f:HookScript("OnHide",function()
        for _,event in ipairs(updates) do f:UnregisterEvent(event) end
        f.report=nil;f.selected=nil;f.readyDeadline=nil
    end)
    f:SetScript("OnEvent",function(_,event,unit)
        if event=="UNIT_CONNECTION" or event=="UNIT_FLAGS" then
            if A.Client:Combat() or type(unit)~="string" then return end
            if unit~="player" and not unit:match("^raid%d+$") and not unit:match("^party%d+$") then return end
        end
        A:RefreshPrePullCheck()
    end)
    f.summary=text(f,"",12,19,-52,742);f.summary:SetMaxLines(1);f.summary:SetTextColor(.90,.80,.59)
    f.ready=text(f,"",11,19,-76,742);f.ready:SetMaxLines(1);f.ready:SetTextColor(.64,.66,.71)
    f.scroll=self:CreateScrollFrame(f)
    f.scroll:SetPoint("TOPLEFT",19,-105);f.scroll:SetPoint("BOTTOMRIGHT",-32,57)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(729,1);f.scroll:SetScrollChild(f.content)
    local footerLine=f:CreateTexture(nil,"ARTWORK")
    footerLine:SetPoint("BOTTOMLEFT",19,49);footerLine:SetPoint("BOTTOMRIGHT",-19,49)
    footerLine:SetHeight(1);footerLine:SetColorTexture(.26,.28,.31,1)
    f.rows={}
    local controls=f.rows
    f.renderRows=function()
        local rows=f.report and f.report.rows or {}
        local offset=math.floor(f.scroll:GetVerticalScroll()/issuePitch)
        for i=1,math.ceil(f.scroll:GetHeight()/issuePitch)+1 do
            local index=offset+i
            local entry=rows[index]
            local row=controls[i]
            if entry then
                if not row then
                    row=button(f.content,"",0,0,729,function(control)
                        f.selected=control.entry;A:RefreshPrePullCheck()
                    end)
                    row:SetHeight(issuePitch-2);row:GetFontString():Hide()
                    row.badge=CreateFrame("Frame",nil,row,"BackdropTemplate")
                    A:StylePanel(row.badge);row.badge:SetPoint("TOPLEFT",6,-7);row.badge:SetSize(26,26)
                    row.status=text(row.badge,"",12,0,-5,26);row.status:SetJustifyH("CENTER")
                    row.title=text(row,"",11,42,-5,679);row.title:SetMaxLines(1);row.title:SetWordWrap(false)
                    row.detail=text(row,"",10,42,-22,679);row.detail:SetMaxLines(1);row.detail:SetWordWrap(false)
                    row.detail:SetTextColor(.65,.67,.72)
                    row:EnableMouseWheel(true)
                    row:SetScript("OnMouseWheel",function(_,delta) f.scroll:GetScript("OnMouseWheel")(f.scroll,delta) end)
                    controls[i]=row
                end
                row.entry=entry;row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-(index-1)*issuePitch)
                row.title:SetText(entry.title);row.detail:SetText(entry.detail)
                A:StyleLootCard(row,entry==f.selected)
                if entry.readyStatus=="Waiting" or entry.readyStatus=="Not checked" then
                    row.status:SetText(entry.readyStatus=="Waiting" and "..." or "?")
                    row.status:SetTextColor(.62,.77,.92)
                    row.badge:SetBackdropColor(.09,.14,.20,1)
                    row.badge:SetBackdropBorderColor(.30,.41,.54,1)
                elseif entry.category=="coverage" or entry.readyStatus=="Not ready" then
                    row.status:SetText("!");row.status:SetTextColor(1,.58,.53)
                    row.badge:SetBackdropColor(.19,.10,.12,1)
                    row.badge:SetBackdropBorderColor(.59,.28,.30,1)
                else
                    row.status:SetText("!");row.status:SetTextColor(1,.75,.42)
                    row.badge:SetBackdropColor(.18,.13,.09,1)
                    row.badge:SetBackdropBorderColor(.57,.39,.24,1)
                end
                row:SetEnabled(entry.row~=nil);row:Show()
            elseif row then row.entry=nil;row:Hide() end
        end
    end
    f.scroll:HookScript("OnVerticalScroll",f.renderRows)
    f.edit=button(f,"Open Assignments",19,-414,191,function() A:OpenPrePullAssignment(f.selected) end)
    f.reassign=button(f,"Reassign Assignments",221,-414,210,function()
        local outgoing=f.selected and f.selected.outgoing
        if A:CanReassignRaidJobs() then f:Hide();A:ShowRaidJobReassignments(outgoing) end
    end)
    button(f,"Refresh",603,-414,155,function() A:RefreshRoster();A:RefreshPrePullCheck() end)
end
