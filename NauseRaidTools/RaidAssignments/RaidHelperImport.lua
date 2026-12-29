local _,A=...
local maxInput=131072
local maxSignups=200
local maxMatches=500
local statuses={accepted="Confirmed",attending="Confirmed",confirmed="Confirmed",signed="Confirmed",signup="Confirmed",active="Confirmed",present="Confirmed",
    late="Late",bench="Bench",benched="Bench",standby="Bench",tentative="Tentative",maybe="Tentative",
    absence="Absent",absent="Absent",declined="Absent",unavailable="Absent"}
local roles={tank="TANK",tanks="TANK",healer="HEALER",healers="HEALER",melee="DAMAGER",ranged="DAMAGER",dps="DAMAGER",damager="DAMAGER"}

local function clean(value,limit)
    if type(value)~="string" or #value>limit or value:find("[|%c]") then return end
    value=value:match("^%s*(.-)%s*$")
    if value~="" then return value end
end

local function websiteEventId(value)
    return type(value)=="string" and #value<=16 and value:match("^[1-9]%d*$") or nil
end

local function tag(value)
    return (clean(value,40) or ""):lower()
end

local function discordID(value)
    if type(value)=="string" and #value>=15 and #value<=20 and value:match("^[1-9]%d+$") then return value end
end

local function characterName(value)
    value=clean(value,100)
    if not value then return end
    local first,last=value:match("^([^%s-]+)[%s-]+([^%s-]+)$")
    if not first or first:find("[^%a\128-\255']") or last:find("[^%a\128-\255']") then return end
    return first:gsub("^%l",string.upper).."-"..last:gsub("^%l",string.upper)
end

local function liveCharacterNames(addon)
    local names={}
    for name in pairs(addon.roster or {}) do names[name:lower()]=name end
    if addon.me then names[addon.me:lower()]=addon.me end
    return names
end

-- Saved names are ordered by most recently used. Older records contain a single name.
local function savedCharacters(value)
    local names,seen={},{}
    if type(value)=="string" then value={value} end
    if type(value)=="table" then
        for _,entry in ipairs(value) do
            local name=characterName(entry)
            if name and not seen[name:lower()] then
                seen[name:lower()]=true
                names[#names+1]=name
            end
        end
    end
    return names
end

local function mostRecentCharacter(name,names)
    local ordered={name}
    local chosen=name:lower()
    for _,saved in ipairs(names) do
        if saved:lower()~=chosen then ordered[#ordered+1]=saved end
    end
    return ordered
end

function A:RaidHelperMatches()
    self:InitStorage()
    return type(NauseRaidToolsDB.raidHelperMatches)=="table" and NauseRaidToolsDB.raidHelperMatches or {}
end

function A:CanImportRaidHelper()
    local assignments=self.ui and self.ui.assignments
    return self:CanEditAssignments() and not self.Client:Combat() and not (self.assignmentBoard and self.assignmentBoard.test)
        and not (assignments and assignments:IsShown() and assignments.practice)
end

function A:PreviewRaidHelper(input,websiteNames)
    if type(input)~="string" or #input>maxInput then return nil,"Paste a Raid-Helper JSON export up to 128 KiB." end
    local decoder=self.SoftRes and self.SoftRes.JSON
    if not decoder then return nil,"The bundled JSON reader is unavailable." end
    local ok,data=pcall(decoder.decode,input,{maxDepth=16,largeIntegersAsStrings=true})
    if not ok or type(data)~="table" then return nil,"Invalid JSON. Copy the complete export from Raid-Helper." end
    local entries=data.signUps or data.signups or data.slots
    if type(entries)~="table" then return nil,"Expected a Raid-Helper event or Composition Tool export." end
    for index in pairs(entries) do
        if type(index)~="number" or index<1 or index>#entries then return nil,"The export has an invalid sign-up list." end
    end
    if #entries>maxSignups then return nil,"The export contains more than 200 sign-ups." end

    local composition=entries==data.slots
    local preview={title=clean(data.title or data.displayTitle,100) or "Raid-Helper roster",eventId=websiteEventId(data.eventId),rows={},
        includesAssignments=websiteNames and data.format=="nrt-assignments-v1"}
    local matches=self:RaidHelperMatches()
    local liveNames=liveCharacterNames(self)
    local nameCounts,idCounts={},{}
    for index=1,#entries do
        local entry=entries[index]
        if type(entry)~="table" then return nil,"Invalid entry at row "..index.."." end
        local name=clean(entry.name,100)
        if not name and not composition then return nil,"Missing Discord name at row "..index.."." end
        if name then
            local id=discordID(entry.userId or entry.userid or entry.discordId or (not composition and entry.id)) or discordID(name:match("^<@!?(%d+)>$"))
            local classTag=tag(entry.className or entry.class)
            local roleTag=tag(entry.roleName or entry.role)
            local spec=clean(entry.specName or entry.spec,60)
            local class=classTag:upper()
            if not self.assignmentClassNames[class] then class=tag(entry.class):upper() end
            local group=tonumber(entry.groupNumber or entry.group)
            if not group or group%1~=0 or group<1 or group>8 then group=nil end
            local statusTag=tag(entry.status)
            local status=statuses[statusTag] or (statusTag~="" and "Review" or nil)
            if statuses[classTag] and statuses[classTag]~="Confirmed" then status=statuses[classTag] end
            if composition and not group and not status then status="Bench" end
            local row={name=name,id=id,class=self.assignmentClassNames[class] and class or nil,
                role=roles[roleTag] or roles[classTag],spec=spec,group=group,status=status or "Confirmed"}
            preview.rows[#preview.rows+1]=row
            local key=name:lower();nameCounts[key]=(nameCounts[key] or 0)+1
            if id then idCounts[id]=(idCounts[id] or 0)+1 end
        end
    end
    if #preview.rows==0 then return nil,"The export contains no sign-ups." end
    for _,row in ipairs(preview.rows) do
        local name=row.name:lower()
        row.duplicateName=nameCounts[name]>1
        if row.id and idCounts[row.id]==1 then row.key="id:"..row.id end
        row.savedCharacters=row.key and savedCharacters(matches[row.key]) or {}
        local exact=not row.duplicateName and characterName(row.name)
        row.character=(websiteNames and not composition and exact) or row.savedCharacters[1] or (exact and liveNames[exact:lower()]) or nil
        if row.character then row.character=liveNames[row.character:lower()] or row.character end
        row.initialCharacter=row.character
    end
    return preview
end

function A:MatchRaidHelperSignup(preview,index,name)
    local row=preview and preview.rows[index]
    if not row then return false,"Select a sign-up first." end
    local character=characterName(name)
    if not character then return false,"Enter the full Forever character name." end
    local liveNames=liveCharacterNames(self)
    row.character=liveNames[character:lower()] or character
    if row.key then
        row.savedCharacters=mostRecentCharacter(row.character,row.savedCharacters)
        row.matchEdited=true
    end
    row.characterChanged=row.initialCharacter~=nil and row.initialCharacter:lower()~=row.character:lower()
    return true
end

local function prepareRoster(self,preview)
    if not self:CanImportRaidHelper() or not preview then return nil,"Roster import is unavailable right now." end
    local roster={title=preview.title,eventId=preview.eventId,rows={},members={}}
    local matches=self:RaidHelperMatches()
    local updates={}
    local count=0;for key in pairs(matches) do if type(key)=="string" and key:match("^id:") then count=count+1 end end
    local seen={}
    for _,row in ipairs(preview.rows) do
        local member={name=row.name,character=row.character,status=row.status,class=not row.characterChanged and row.class or nil,
            role=not row.characterChanged and row.role or nil,spec=not row.characterChanged and row.spec or nil,group=row.group,
            discordKey=row.key}
        if row.character then
            local key=row.character:lower()
            if seen[key] then return nil,"More than one sign-up is matched to "..self:FullDisplayName(row.character).."." end
            seen[key]=true
            if row.status=="Confirmed" or row.status=="Late" then roster.members[key]=member end
        end
        if row.matchEdited and row.key then
            if not matches[row.key] then
                count=count+1
                if count>maxMatches then return nil,"The saved Discord match list is full." end
            end
            updates[row.key]=savedCharacters(row.savedCharacters)
        end
        roster.rows[#roster.rows+1]=member
    end
    return roster,matches,updates
end

local function storeRoster(self,roster,matches,updates)
    -- The raw export and current roster only live in memory. Save explicit matches after all checks pass.
    if next(updates) then
        for key,character in pairs(updates) do matches[key]=character end
        NauseRaidToolsDB.raidHelperMatches=matches
    end
    self.raidHelperRoster=roster
end

function A:ApplyRaidHelperRoster(preview)
    local roster,matches,updates=prepareRoster(self,preview)
    if not roster then return false,matches end
    storeRoster(self,roster,matches,updates)
    return true
end

function A:ImportedRaidHelperMember(name)
    local roster=self.raidHelperRoster
    return roster and type(name)=="string" and roster.members[name:lower()] or nil
end

function A:CompareRaidHelperRoster()
    local roster=self.raidHelperRoster
    if not roster or not self.Client:InGroup() or self.demo then return end
    local live={}
    for name in pairs(self.roster or {}) do live[name:lower()]=name end
    local report={rows={},present=0,missing=0,otherCharacter=0,extra=0,unmatched=0}
    local matches=self:RaidHelperMatches()
    local claimed,chosen,recognized,alternates={}, {}, {}, {}
    for _,member in ipairs(roster.rows) do
        if member.character then chosen[member.character:lower()]=member end
        local names=member.discordKey and savedCharacters(matches[member.discordKey]) or {}
        alternates[member]=names
        for _,name in ipairs(names) do
            local key=name:lower()
            if claimed[key]==nil then claimed[key]=member
            elseif claimed[key]~=member then claimed[key]=false end
        end
    end
    for _,member in ipairs(roster.rows) do
        local row={member=member,character=member.character}
        local key=member.character and member.character:lower()
        local expected=member.status=="Confirmed" or member.status=="Late"
        if key and live[key] then
            row.state="Present";recognized[key]=true;report.present=report.present+1
        elseif expected and key then
            local candidates={}
            for _,name in ipairs(alternates[member]) do
                local candidate=name:lower()
                if live[candidate] and not chosen[candidate] and claimed[candidate]==member then
                    candidates[#candidates+1]=live[candidate]
                end
            end
            if #candidates>0 then
                row.state="Other character";row.candidates=candidates;report.otherCharacter=report.otherCharacter+1
                if #candidates==1 then
                    row.suggested=candidates[1];recognized[row.suggested:lower()]=true
                end
            else row.state="Missing";report.missing=report.missing+1 end
        elseif expected then row.state="Needs matching";report.unmatched=report.unmatched+1
        else row.state=member.status end
        report.rows[#report.rows+1]=row
    end
    local extras={}
    for key,name in pairs(live) do if not recognized[key] then extras[#extras+1]=name end end
    table.sort(extras)
    for _,name in ipairs(extras) do report.rows[#report.rows+1]={character=name,state="Not on roster"} end
    report.extra=#extras
    return report
end

function A:UseRaidHelperLiveCharacter(member,character)
    if not self:CanImportRaidHelper() or self.demo then return false,"Roster changes are unavailable right now." end
    local report=self:CompareRaidHelperRoster()
    for _,row in ipairs(report and report.rows or {}) do
        if row.member==member and row.suggested and row.suggested==character then
            local roster=self.raidHelperRoster
            local matches=self:RaidHelperMatches()
            roster.members[member.character:lower()]=nil
            member.character=character
            -- The live character supplies its own class and role after a switch.
            member.class,member.role,member.spec=nil,nil,nil
            roster.members[character:lower()]=member
            matches[member.discordKey]=mostRecentCharacter(character,savedCharacters(matches[member.discordKey]))
            NauseRaidToolsDB.raidHelperMatches=matches
            return true
        end
    end
    return false,"That suggestion is no longer available. Review the live roster again."
end

function A:RefreshRaidHelperComparison()
    local f=self.ui and self.ui.raidHelperImport
    if f and (f.comparing or f.currentGroup) and f:IsShown() then self:RenderRaidHelperImport() end
end

function A:CurrentAssignmentRoster()
    local rows={}
    local panel=self.ui and self.ui.assignments
    local practice=panel and panel.practice==true
    if practice then
        local names={}
        for name in pairs(self.assignmentPracticePlayers or {}) do names[#names+1]=name end
        table.sort(names)
        for index,name in ipairs(names) do
            rows[#rows+1]={character=name,class=self.assignmentPracticePlayers[name],group=math.ceil(index/5),status="Practice"}
        end
    else
        local source=self.Copy(self.roster or {})
        if not self.Client:InGroup() and self.me then source[self.me]="player" end
        for name,entry in pairs(source) do
            local unit=type(entry)=="table" and entry.unit or entry
            local info=self:AssignmentMemberInfo(name,false)
            local ok,online=self.Client:Call("UnitIsConnected",unit)
            local group=1
            local index=type(unit)=="string" and unit:match("^raid(%d+)$")
            if index then
                local native={self.Client:Call("GetRaidRosterInfo",tonumber(index))}
                if native[1] and type(native[4])=="number" then group=native[4] end
            end
            rows[#rows+1]={character=name,class=info.class,group=group,
                status=ok and ((online==true or online==1) and "Online" or "Offline") or "Unknown"}
        end
        table.sort(rows,function(a,b)
            if a.group~=b.group then return a.group<b.group end
            return a.character:lower()<b.character:lower()
        end)
    end
    return rows,practice
end

function A:ShowAssignmentRoster()
    self:BuildUI();self:RefreshRoster()
    local u=self.ui
    if not u.raidHelperImport then u.buildRaidHelperImport();u.buildRaidHelperImport=nil end
    local f=u.raidHelperImport
    self:CloseSettingsDropdown();f.currentGroup=true;f.scroll:SetVerticalScroll(0)
    self:RenderRaidHelperImport();f:Show();self:FocusWindow(f)
end

function A:ShowRaidHelperImport()
    if not self:CanImportRaidHelper() then self:Print("Roster import is unavailable right now.");return end
    self:BuildUI()
    self:RefreshRoster()
    local u=self.ui
    if not u.raidHelperImport then u.buildRaidHelperImport();u.buildRaidHelperImport=nil end
    u.raidHelperImport.currentGroup=false
    self:RenderRaidHelperImport();u.raidHelperImport:Show();self:FocusWindow(u.raidHelperImport)
end

function A:RenderRaidHelperImport(message)
    local f=self.ui.raidHelperImport
    f.title:SetText("Roster")
    local current=f.currentGroup==true
    f.currentTab:SetBackdropBorderColor(current and .8 or .26,current and .64 or .28,current and .25 or .31,1)
    f.helperTab:SetBackdropBorderColor(not current and .8 or .26,not current and .64 or .28,not current and .25 or .31,1)
    f.helperTab:SetEnabled(self:CanImportRaidHelper())
    f.groupRefresh:SetShown(current)
    for _,heading in ipairs(f.groupHeadings) do heading:SetShown(current) end
    f.scroll:ClearAllPoints();f.scroll:SetPoint("TOPLEFT",18,current and -136 or -197)
    f.scroll:SetHeight(current and 372 or 231)
    if current then
        local practice
        f.groupRows,practice=self:CurrentAssignmentRoster()
        for _,control in ipairs(f.importControls) do control:Hide() end
        f.groupSummary:Show();f.groupSummary:SetText(#f.groupRows.." players | "..(practice and "Solo Test - fictional practice roster" or (self.Client:InRaid() and "Current Raid" or self.Client:InGroup() and "Current Party" or "Solo")))
        f.content:SetHeight(math.max(1,#f.groupRows*27));self:RefreshScrollChrome(f.scroll);f.renderRows()
        return
    end
    f.groupSummary:Hide();f.compare:Show();f.scroll:Show();f.selection:Show()
    local loaded=self.raidHelperRoster
    local roster=f.preview or loaded
    local rows=roster and roster.rows or {}
    local eligible=0
    if loaded then
        for _ in pairs(loaded.members) do eligible=eligible+1 end
    end
    f.loadedStatus:SetShown(loaded~=nil)
    if loaded then
        f.loadedStatus:SetText(string.format("Roster loaded  |  %d available",eligible))
    end
    local summary
    if f.comparing then
        local report=self:CompareRaidHelperRoster()
        f.comparison=report
        rows=report and report.rows or {}
        summary=report and string.format("%d present · %d missing · %d other character · %d extra · %d unmatched",
            report.present,report.missing,report.otherCharacter,report.extra,report.unmatched) or "Join a group to compare with the imported roster."
    else
        local unmatched=0
        for _,row in ipairs(rows) do if not row.character then unmatched=unmatched+1 end end
        if f.preview then
            summary=string.format("Preview: %s  |  %d sign-ups  |  %d unmatched",roster.title,#rows,unmatched)
        elseif loaded then
            summary=string.format("%s  |  %d sign-ups  |  %d unmatched",loaded.title,#rows,unmatched)
        else
            summary="Paste a roster export, then click Preview JSON."
        end
    end
    f.status:SetText(message or summary)
    f.content:SetHeight(math.max(1,#rows*27));self:RefreshScrollChrome(f.scroll)
    f.renderRows()
    local selected=f.preview and f.preview.rows[f.selected or 0]
    local liveSelection
    if f.comparing and f.liveSelection then
        for _,row in ipairs(rows) do if row.member==f.liveSelection then liveSelection=row;break end end
    end
    if f.comparing then
        local detail="Select a suggested character switch to review it."
        if liveSelection and liveSelection.suggested then
            detail="Use "..self:FullDisplayName(liveSelection.suggested).." for "..liveSelection.member.name.."?"
        elseif liveSelection and liveSelection.candidates then
            detail="Present: "..table.concat(self:DisplayNames(liveSelection.candidates),", ")..". Choose a character in Import."
        elseif liveSelection and liveSelection.character then
            detail="Review assignments for "..self:FullDisplayName(liveSelection.character).." with Reassign Assignments."
        elseif f.reassignSource then
            detail="Review assignments still assigned to "..self:FullDisplayName(f.reassignSource).."."
        end
        f.selection:SetText(detail)
    else f.selection:SetText(selected and ("Match "..selected.name) or "Select a sign-up to match a character") end
    f.inputLabel:SetShown(not f.comparing);f.inputPanel:SetShown(not f.comparing);f.previewButton:SetShown(not f.comparing)
    f.liveHelp:SetShown(f.comparing);f.liveSummary:SetShown(f.comparing);f.liveSummary:SetText(summary)
    f.status:SetShown(not f.comparing or message~=nil)
    f.compare:SetText(f.comparing and "Back to Import" or "Compare with Live Raid")
    f.compare:SetEnabled(self.raidHelperRoster~=nil)
    f.character:SetShown(not f.comparing);f.character:SetEnabled(selected~=nil)
    f.saved:SetShown(not f.comparing);f.saved:SetEnabled(selected~=nil and #selected.savedCharacters>0)
    f.match:SetText(selected and selected.key and "Remember Character" or "Use This Raid")
    f.match:SetShown(not f.comparing);f.match:SetEnabled(selected~=nil)
    f.matchHelp:SetShown(not f.comparing)
    local showOpenAssignments=not f.comparing and loaded~=nil and f.preview==nil
    f.openAssignments:SetShown(showOpenAssignments)
    f.apply:SetShown(not f.comparing and not showOpenAssignments);f.apply:SetEnabled(f.preview~=nil)
    f.reassign:SetShown(f.comparing);f.reassign:SetEnabled(self:CanReassignRaidJobs())
    f.useLive:SetShown(f.comparing);f.useLive:SetEnabled(liveSelection~=nil and liveSelection.suggested~=nil and self:CanImportRaidHelper())
end

local function createImportBox(addon,parent,text,x,y,width,height,emptyHint)
    local panel=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    panel:SetPoint("TOPLEFT",x,y);panel:SetSize(width,height)
    addon:StylePanel(panel)
    panel:SetBackdropColor(.025,.028,.035,1)
    panel:SetBackdropBorderColor(.4,.43,.47,1)
    local scroll=addon:CreateScrollFrame(panel)
    scroll:SetPoint("TOPLEFT",4,-4);scroll:SetSize(width-26,height-8)
    local input=CreateFrame("EditBox",nil,scroll)
    input:SetSize(width-26,height-8);input:SetMultiLine(true);input:SetFontObject("ChatFontNormal")
    input:SetTextInsets(8,8,5,5);input:SetAutoFocus(false);input:SetMaxBytes(maxInput+1)
    input:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    scroll:SetScrollChild(input)
    local hint=text(scroll,emptyHint,11,8,-7,width-42)
    hint:SetTextColor(.66,.68,.72)
    local function update()
        local focused=input:HasFocus()
        panel:SetBackdropBorderColor(focused and .8 or .4,focused and .64 or .43,focused and .28 or .47,1)
        hint:SetShown(not focused and input:GetText()=="")
    end
    input:HookScript("OnEditFocusGained",update)
    input:HookScript("OnEditFocusLost",update)
    input:HookScript("OnTextChanged",update)
    update()
    return panel,input
end

function A:BuildRaidHelperImportUI(u,window,text,button,edit)
    local f=window("NauseRaidToolsRaidHelperImport","Roster",705,535,true)
    u.raidHelperImport=f
    f:HookScript("OnHide",function() A:CloseSettingsDropdown() end)
    f.currentTab=button(f,"Current Group",18,-43,180,function()
        A:CloseSettingsDropdown();f.currentGroup=true;f.scroll:SetVerticalScroll(0)
        A:RefreshRoster();A:RenderRaidHelperImport()
    end)
    f.helperTab=button(f,"Raid-Helper",208,-43,180,function()
        if not A:CanImportRaidHelper() then return end
        A:CloseSettingsDropdown();f.currentGroup=false;f.scroll:SetVerticalScroll(0);A:RenderRaidHelperImport()
    end)
    f.loadedStatus=text(f,"",12,409,-51,274)
    f.loadedStatus:SetTextColor(.68,.92,.76)
    f.loadedStatus:Hide()
    f.groupRefresh=button(f,"Refresh",548,-43,135,function() A:RefreshRoster();A:RenderRaidHelperImport() end)
    f.groupSummary=text(f,"",12,18,-85,650)
    f.groupHeadings={text(f,"Player",11,18,-116,330),text(f,"Group",11,363,-116,100),text(f,"Status",11,478,-116,170)}
    f.inputLabel=text(f,"Roster JSON",11,18,-73,650)
    f.inputPanel,f.input=createImportBox(self,f,text,18,-91,664,59,"Click here and paste your roster export (Ctrl+V)")
    f.input:SetScript("OnTextChanged",function(_,userInput)
        if userInput and f.preview then
            A:CloseSettingsDropdown();f.preview=nil;f.selected=nil
            A:RenderRaidHelperImport("Preview the updated JSON before using it.")
        end
    end)
    f.previewButton=button(f,"Preview JSON",18,-160,135,function()
        A:CloseSettingsDropdown();A:RefreshRoster()
        local preview,err=A:PreviewRaidHelper(f.input:GetText())
        f.preview=preview;f.selected=nil;f.character:SetText("");f.input:ClearFocus()
        f.scroll:SetVerticalScroll(0);A:RenderRaidHelperImport(err)
    end)
    f.status=text(f,"",11,165,-165,313);f.status:SetMaxLines(1)
    f.liveHelp=text(f,"Compare the imported sign-ups with the current group.",12,18,-93,660)
    f.liveSummary=text(f,"",12,18,-125,660)
    f.compare=button(f,"Compare with Live Raid",490,-160,193,function()
        A:CloseSettingsDropdown();f.comparing=not f.comparing;f.liveSelection=nil
        if f.comparing then A:RefreshRoster() end
        f.scroll:SetVerticalScroll(0);A:RenderRaidHelperImport()
    end)
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",18,-197);f.scroll:SetSize(664,231)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(655,1);f.scroll:SetScrollChild(f.content)
    f.rows={}
    f.renderRows=function()
        local roster=f.preview or A.raidHelperRoster
        local rows
        if f.currentGroup then rows=f.groupRows or {} elseif f.comparing then rows=f.comparison and f.comparison.rows or {} else rows=roster and roster.rows or {} end
        local offset=math.floor(f.scroll:GetVerticalScroll()/27)
        local visible=math.ceil(f.scroll:GetHeight()/27)+1
        for slot=1,visible do
            local index=offset+slot
            local row=rows[index]
            local control=f.rows[slot]
            if row then
                if not control then
                    control=button(f.content,"",0,0,655,function(button)
                        if f.currentGroup then return end
                        if f.comparing then
                            local selected=f.comparison and f.comparison.rows[button.signupIndex]
                            f.liveSelection=selected and selected.member
                            f.reassignSource,f.reassignPreferred=nil,nil
                            A:RenderRaidHelperImport();return
                        end
                        local selected=f.preview and f.preview.rows[button.signupIndex]
                        if not selected then return end
                        A:CloseSettingsDropdown();f.selected=button.signupIndex
                        f.character:SetText(selected.character and A:FullDisplayName(selected.character) or "")
                        A:RenderRaidHelperImport()
                    end)
                    control:GetFontString():SetJustifyH("LEFT")
                    control.rosterName=text(control,"",11,6,-7,330)
                    control.rosterGroup=text(control,"",11,345,-7,100)
                    control.rosterStatus=text(control,"",11,460,-7,170)
                    f.rows[slot]=control
                end
                for _,label in ipairs({control.rosterName,control.rosterGroup,control.rosterStatus}) do label:SetShown(f.currentGroup==true) end
                if f.currentGroup then
                    control:SetText("")
                    control.rosterName:SetText(A:FullDisplayName(row.character))
                    local color=row.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[row.class]
                    control.rosterName:SetTextColor(color and color.r or .9,color and color.g or .91,color and color.b or .93)
                    control.rosterGroup:SetText("Group "..row.group)
                    control.rosterStatus:SetText(row.status)
                    control.rosterStatus:SetTextColor(row.status=="Offline" and 1 or .7,row.status=="Offline" and .35 or .8,.7)
                elseif f.comparing then
                    local label=row.member and row.member.name.."  |  " or ""
                    if row.character then label=label..A:FullDisplayName(row.character).."  |  " end
                    local status=row.state
                    if row.suggested then status="Joined as "..A:FullDisplayName(row.suggested)
                    elseif row.candidates then status="Multiple saved characters present"
                    elseif row.state=="Present" and row.member.status~="Confirmed" then status=status.." / "..row.member.status end
                    control:SetText(label..status)
                else
                    local description=row.status..(row.group and " / G"..row.group or "")
                    if row.class then description=description.." / "..((LOCALIZED_CLASS_NAMES_MALE or {})[row.class] or row.class) end
                    local displayName=row.name
                    if row.duplicateName and row.id then displayName=displayName.." (ID …"..row.id:sub(-6)..")" end
                    control:SetText(displayName.."  |  "..description.."  |  "..(row.character and A:FullDisplayName(row.character) or "Needs matching"))
                end
                control.signupIndex=index
                control:ClearAllPoints();control:SetPoint("TOPLEFT",0,-(index-1)*27)
                control:SetEnabled(not f.currentGroup and (f.comparing and row.member~=nil and row.character~=nil or not f.comparing and f.preview~=nil));control:Show()
            elseif control then control:Hide() end
        end
    end
    f.scroll:HookScript("OnVerticalScroll",f.renderRows)
    f.selection=text(f,"",11,18,-438,655);f.selection:SetMaxLines(1)
    f.matchHelp=text(f,"Enter the full Forever character name.",10,18,-495,500)
    f.character=edit(f,18,-460,255,"")
    local function match(name)
        if not A:CanImportRaidHelper() then A:RenderRaidHelperImport("Roster import is unavailable right now.");return end
        local ok,err=A:MatchRaidHelperSignup(f.preview,f.selected,name)
        if ok then
            local row=f.preview.rows[f.selected]
            f.character:SetText(A:FullDisplayName(row.character));f.character:ClearFocus()
        end
        A:RenderRaidHelperImport(err)
    end
    f.saved=button(f,"Saved Characters",282,-460,160,function() end)
    local menuRow
    self:BindSettingsDropdown(f.saved,function()
        menuRow=f.preview and f.preview.rows[f.selected or 0]
        local choices={}
        for _,name in ipairs(menuRow and menuRow.savedCharacters or {}) do choices[#choices+1]={A:FullDisplayName(name),name} end
        return choices
    end,function(name)
        if f.preview and f.preview.rows[f.selected or 0]==menuRow then match(name) end
    end,button,255)
    f.match=button(f,"Use This Raid",453,-460,160,function() match(f.character:GetText()) end)
    f.useLive=button(f,"Use Suggested Character",18,-460,245,function()
        local member=f.liveSelection
        local candidate
        for _,row in ipairs(f.comparison and f.comparison.rows or {}) do
            if row.member==member then candidate=row.suggested;break end
        end
        if not candidate then return end
        A:RefreshRoster()
        local outgoing=member.character
        local ok,err=A:UseRaidHelperLiveCharacter(member,candidate)
        if ok then
            f.liveSelection=nil;f.reassignSource=outgoing;f.reassignPreferred=candidate
            A:RenderAssignments()
        end
        A:RenderRaidHelperImport(err)
    end)
    f.reassign=button(f,"Reassign Assignments",276,-460,210,function()
        A:CloseSettingsDropdown()
        local outgoing=f.reassignSource or (f.liveSelection and f.liveSelection.character)
        local preferred=f.reassignPreferred
        for _,row in ipairs(f.comparison and f.comparison.rows or {}) do
            if f.liveSelection and row.member==f.liveSelection then preferred=row.suggested;break end
        end
        A:ShowRaidJobReassignments(outgoing,preferred)
    end)
    f.openAssignments=button(f,"Open Assignments",493,-494,190,function()
        if not A.raidHelperRoster or f.preview or f.comparing or f.currentGroup then return end
        f:Hide()
        A:OpenSimpleAssignmentsBoard(false)
    end)
    self:StyleActionButton(f.openAssignments,"primary")
    f.openAssignments:Hide()
    f.apply=button(f,"Use Roster",540,-494,143,function()
        A:CloseSettingsDropdown()
        local ok,err=A:ApplyRaidHelperRoster(f.preview)
        if ok then
            f.preview=nil;f.selected=nil;f.reassignSource,f.reassignPreferred=nil,nil
            f.character:SetText("");f.input:SetText("")
            A:RenderAssignments()
        end
        A:RenderRaidHelperImport(err)
    end)
    f.importControls={f.loadedStatus,f.inputLabel,f.inputPanel,f.previewButton,f.status,f.liveHelp,f.liveSummary,f.compare,
        f.selection,f.matchHelp,f.character,f.saved,f.match,f.useLive,f.reassign,f.apply,f.openAssignments}

end

function A:BuildAssignmentRosterSetup(u,window,text,button,edit)
    local f=window("NauseRaidToolsAssignmentRosterSetup","Import Raid Setup",705,510,true)
    u.assignmentRosterSetup=f
    f.label=text(f,"Website raid setup or roster JSON",12,18,-51,665)
    f.inputPanel,f.input=createImportBox(self,f,text,18,-78,664,126,"Paste the text from Copy Raid Setup for NRT (Ctrl+V)")
    f.status=text(f,"",11,18,-221,665);f.status:SetHeight(38);f.status:SetWordWrap(true)
    f.summary=text(f,"",12,18,-51,665)
    f.lootSummary=text(f,"",11,18,-461,665)
    f.lootSummary:SetHeight(64);f.lootSummary:SetJustifyV("TOP");f.lootSummary:SetWordWrap(true)
    f.skip=button(f,"Skip Import",288,-350,182,function()
        f.input:ClearFocus();f.skipImport=true;f.render()
    end)
    local headings={text(f,"SIGNUP",10,24,-82,222),text(f,"CHARACTER",10,250,-82,212),text(f,"STATUS",10,474,-82,201)}
    local scroll=self:CreateScrollFrame(f);scroll:SetPoint("TOPLEFT",18,-104);scroll:SetSize(650,240)
    local content=CreateFrame("Frame",nil,scroll);content:SetSize(650,1);scroll:SetScrollChild(content)
    local entries={}
    f.characterLabel=text(f,"",11,18,-359,665);f.characterLabel:SetMaxLines(1)
    f.character=edit(f,18,-382,440,"");f.character:SetMaxLetters(100)
    local function selectCharacter(index)
        f.selected=index
        f.character:SetText(A:FullDisplayName(f.preview.rows[index].character))
        f.render()
        f.character:SetFocus()
    end
    local function match()
        local ok,err=A:MatchRaidHelperSignup(f.preview,f.selected,f.character:GetText())
        if ok then f.character:ClearFocus() end
        f.render(err)
    end
    f.match=button(f,"Match Character",468,-382,214,match)
    f.character:SetScript("OnEnterPressed",match)
    f.import=button(f,"Preview Import",480,-463,202,function()
        A:RefreshRoster()
        local input=f.input:GetText()
        local preview,err=A:PreviewRaidHelper(input,true)
        local draft
        if preview and preview.includesAssignments then
            draft,err=A:PreviewWebsiteAssignments(input,preview)
            if not draft then preview=nil end
        end
        if f.startRaid and preview and not draft then
            preview=nil
            err="On the website’s Raid Assignments page, choose Copy Raid Setup for NRT to include the roster and assignments."
        end
        if preview then
            f.preview=preview;f.draft=draft;f.selected=nil;f.input:ClearFocus();scroll:SetVerticalScroll(0)
        end
        f.render(err)
    end)
    self:StyleActionButton(f.import,"primary")
    f.timerSeconds=edit(f,266,-550,68,"Seconds")
    f.timerSeconds:SetNumeric(true);f.timerSeconds:SetMaxLetters(3)
    local function closeTimerEditor()
        f.editingTimer=nil;f.timerSeconds:ClearFocus()
    end
    local function applyTimer()
        local seconds=tonumber(f.timerSeconds:GetText())
        if not A:ValidResponseDuration(seconds) then
            f.render("Use 5–600 whole seconds for the response timer.")
            f.timerSeconds:SetFocus()
            return false
        end
        f.startRaid.settings.responseDuration=seconds
        closeTimerEditor()
        f.render()
        return true
    end
    f.timerSeconds:SetScript("OnEnterPressed",applyTimer)
    f.timerSeconds:SetScript("OnEscapePressed",function() closeTimerEditor();f.render() end)
    f.editTimer=button(f,"Edit Timer",344,-550,126,function()
        f.editingTimer=true
        f.timerSeconds:SetText(tostring(f.startRaid.settings.responseDuration))
        f.render()
        f.timerSeconds:SetFocus();f.timerSeconds:HighlightText()
    end)
    f.applyTimer=button(f,"Apply Timer",344,-550,126,applyTimer)
    f:HookScript("OnHide",closeTimerEditor)
    local function continueSetup(importPlan)
        if f.startRaid then
            if f.editingTimer and not applyTimer() then return end
            A:RefreshRoster()
            local ready,why=A:ValidateRaidStartDraft(f.startRaid)
            if not ready then f.render(why);return end
        end
        if f.draft and not f.applied then
            local ok,err=A:ApplyWebsiteAssignments(f.draft)
            if not ok then f.render(err);return end
            f.applied=true;f.selected=nil;f.character:ClearFocus()
        end
        if f.startRaid and (f.draft or f.skipImport) then
            local ok,why=A:StartConfiguredLootCouncil(f.startRaid)
            if not ok then f.render((f.applied and "Assignments loaded. " or "")..why);return end
            f.startRaid=nil
            A.raidSetupDraft=nil
            u.settingsHub:Hide();f:Hide();A:OpenSimpleAssignmentsBoard(false)
            return
        end
        if f.draft then f:Hide();A:OpenSimpleAssignmentsBoard(false);return end
        local ok,err=A:ApplyRaidHelperRoster(f.preview)
        if not ok then f.render(err);return end
        f:Hide()
        if importPlan then A:ShowWebsiteAssignmentsImport(true)
        else A:ShowAssignmentRaidPicker(true) end
    end
    f.choose=button(f,"Choose Raid",290,-463,180,function() continueSetup(false) end)
    f.importPlan=button(f,"Import Assignments",480,-463,202,function() continueSetup(true) end)
    self:StyleActionButton(f.importPlan,"primary")
    f.back=button(f,"Back",18,-463,110,function()
        closeTimerEditor()
        if f.preview or f.skipImport then
            f.preview=nil;f.draft=nil;f.selected=nil;f.applied=nil;f.skipImport=nil;f.render()
        else
            f:Hide()
            if f.startRaid then A:ShowRaidSetupStep(2) else A:ShowAssignments() end
        end
    end)
    f.render=function(message)
        local review=f.preview~=nil
        local startRaid=f.startRaid
        local confirm=review or f.skipImport
        local footerY=startRaid and (review and -550 or -350) or -463
        f:SetHeight(startRaid and (review and 594 or 394) or 510)
        f.lootSummary:ClearAllPoints();f.lootSummary:SetPoint("TOPLEFT",18,review and -461 or -266)
        f.title:SetText(startRaid and (confirm and "Review & Start Raid" or "3 / 3  Import Roster & Assignments") or "Import Raid Setup")
        f.label:SetText(startRaid and "Copy Raid Setup for NRT from the website, then paste it below." or "Website raid setup or roster JSON")
        for _,entry in ipairs({{f.back,18},{f.choose,290},{f.import,480},{f.importPlan,480},
            {f.timerSeconds,266},{f.editTimer,344},{f.applyTimer,344}}) do
            entry[1]:ClearAllPoints();entry[1]:SetPoint("TOPLEFT",entry[2],footerY)
        end
        f.skip:SetShown(startRaid~=nil and not confirm)
        f.lootSummary:SetShown(startRaid~=nil and not not confirm)
        local showTimer=startRaid~=nil and not not confirm
        f.editTimer:SetShown(showTimer and not f.editingTimer)
        -- Always display the configured duration on the confirmation screen.
        -- Only Edit Timer enables changes; Escape restores the saved draft value.
        f.timerSeconds:SetShown(showTimer)
        f.timerSeconds:SetEnabled(showTimer and f.editingTimer==true)
        if showTimer and not f.editingTimer then
            f.timerSeconds:SetText(tostring(startRaid.settings.responseDuration))
        end
        f.timerSeconds.hint:ClearAllPoints()
        f.timerSeconds.hint:SetPoint("TOPLEFT",266,footerY+18)
        f.timerSeconds.hint:SetShown(showTimer)
        f.applyTimer:SetShown(showTimer and f.editingTimer==true)
        if startRaid and confirm then
            local c=startRaid.settings
            local master=A:RaidSetupMaster(c)
            local council,absent={},0
            for name in pairs(c.council) do
                if A.roster[name] then
                    if name~=master then council[#council+1]=A:FullDisplayName(name) end
                else
                    absent=absent+1
                end
            end
            table.sort(council)
            local count=#council+(master and 1 or 0)
            local masterLabel=master and A:FullDisplayName(master) or "Waiting for WoW"
            local otherNames=#council>0 and (" + "..table.concat(council,", ",1,math.min(3,#council))) or ""
            if #council>3 then otherNames=otherNames.." +"..(#council-3).." more" end
            local cfg=c.lootConfiguration
            local green=cfg.rules[3]
            local greenLabel=green.action=="assign" and (cfg.automatic and "Auto-award to " or "Auto-award off • ")..
                (green.target=="@master" and "Master Looter" or green.target~="" and A:FullDisplayName(green.target) or "Choose recipient")
                or green.action=="council" and (cfg.collection and "Collect for Council" or "Manual Collection") or "Leave Alone"
            local awardWarning=""
            if cfg.automatic then
                for _,rule in ipairs(cfg.rules) do
                    if rule.action=="assign" and rule.target~="@master" and not A.roster[rule.target] then
                        awardWarning="\nAutomatic awards will pause if a recipient is missing when you start."
                        break
                    end
                end
            end
            f.lootSummary:SetText(string.format("%ds to respond for new rounds  |  %d council%s  |  Green items  •  %s\nMaster Looter  •  %s%s%s",
                c.responseDuration,count,absent>0 and (" ("..absent.." skipped)") or "",greenLabel,masterLabel,otherNames,awardWarning))
        end
        for _,control in ipairs({f.label,f.inputPanel,f.import}) do control:SetShown(not confirm) end
        for _,control in ipairs({f.summary,scroll}) do control:SetShown(review) end
        f.importPlan:SetShown(not not confirm)
        for _,heading in ipairs(headings) do heading:SetShown(review) end
        f.choose:SetShown(review and not f.draft)
        f.importPlan:SetText(startRaid and "Start Raid" or f.draft and "Use Raid Setup" or "Import Assignments")
        f.importPlan:SetEnabled((review and A:CanImportWebsiteAssignments()) or f.skipImport==true)
        local selected=review and f.preview.rows[f.selected or 0]
        f.characterLabel:SetShown(not not selected)
        f.character:SetShown(not not selected);f.match:SetShown(not not selected)
        if selected then f.characterLabel:SetText("Full character name for "..selected.name) end
        f.status:ClearAllPoints();f.status:SetPoint("TOPLEFT",18,review and -421 or -221)
        f.status:SetText(message or (f.draft and string.format("%d bosses, %d assignments, %d open. This replaces the active plan.",
            #f.draft.plan.encounters,#f.draft.plan.rows,f.draft.open)) or
            (f.skipImport and "Starting with the current assignment board.") or "")
        if not review then return end

        local nameCounts={}
        for _,row in ipairs(f.preview.rows) do
            if row.character then
                local key=row.character:lower()
                nameCounts[key]=(nameCounts[key] or 0)+1
            end
        end
        local ordered,needsCheck={},0
        for index,row in ipairs(f.preview.rows) do
            local issue=not row.character and "Needs character name"
                or nameCounts[row.character:lower()]>1 and "Duplicate character"
            if issue then needsCheck=needsCheck+1 end
            ordered[#ordered+1]={index=index,row=row,issue=issue}
        end
        table.sort(ordered,function(first,second)
            if (not first.issue)~=(not second.issue) then return not not first.issue end
            return first.index<second.index
        end)
        f.summary:SetText(string.format("%s  |  %d matched  |  %d need checking",f.preview.title,#ordered-needsCheck,needsCheck))
        for index,entry in ipairs(ordered) do
            local line=entries[index]
            if not line then
                line=button(content,"",0,-(index-1)*26,650,function(clicked)
                    if not f.applied then selectCharacter(clicked.signupIndex) end
                end)
                line.name=text(line,"",11,6,-6,216);line.name:SetMaxLines(1)
                line.character=text(line,"",11,232,-6,212);line.character:SetMaxLines(1)
                line.status=text(line,"",11,456,-6,188);line.status:SetMaxLines(1)
                entries[index]=line
            end
            line.signupIndex=entry.index
            line.name:SetText(entry.row.name)
            line.character:SetText(A:FullDisplayName(entry.row.character))
            line.status:SetText(entry.issue or "Matched")
            line.status:SetTextColor(entry.issue and 1 or .35,entry.issue and .42 or .85,entry.issue and .42 or .50)
            A:SetSelectedButton(line,entry.index==f.selected)
            line:Show()
        end
        for index=#ordered+1,#entries do entries[index]:Hide() end
        content:SetHeight(math.max(1,#ordered*26));A:RefreshScrollChrome(scroll)
    end
end

function A:ShowAssignmentRosterSetup(resume,startRaid)
    if startRaid then
        local ok,why=self:CanStartRaidSetup()
        if not ok then self:Print(why);return false end
        if not self:CanImportWebsiteAssignments() then
            self:Print("Close assignment practice before starting a raid.");return false
        end
    elseif not self:CanImportRaidHelper() then return end
    local u=self.ui
    if not u.assignmentRosterSetup then u.buildAssignmentRosterSetup();u.buildAssignmentRosterSetup=nil end
    local f=u.assignmentRosterSetup
    if not resume then
        if not startRaid or f.startRaid~=startRaid then f.input:SetText("") end
        f.preview=nil;f.draft=nil;f.selected=nil;f.applied=nil;f.skipImport=nil;f.editingTimer=nil;f.startRaid=startRaid
    end
    f.render();f:Show();self:FocusWindow(f)
    return true
end

function A:CanImportWebsiteAssignments()
    return self:CanImportRaidHelper() and self:AssignmentLeader()==self.me
end

function A:PreviewWebsiteAssignments(input,rosterPreview)
    if not self:CanImportWebsiteAssignments() then return nil,"The raid leader can import a plan outside combat." end
    if type(input)~="string" or #input>maxInput then return nil,"Paste an assignment export up to 128 KiB." end
    local decoder=self.SoftRes and self.SoftRes.JSON
    if not decoder then return nil,"The bundled JSON reader is unavailable." end
    local ok,data=pcall(decoder.decode,input,{maxDepth=16,largeIntegersAsStrings=true})
    if not ok or type(data)~="table" or data.format~="nrt-assignments-v1" or type(data.plan)~="table" then
        return nil,"Copy the assignments export from the Nause website."
    end
    if data.signUps~=nil and not rosterPreview then
        local err
        rosterPreview,err=self:PreviewRaidHelper(input,true)
        if not rosterPreview then return nil,err end
    end
    local plan=data.plan
    if plan.test or type(plan.rows)~="table" or #plan.rows==0 or type(plan.kickTargets)~="table" then
        return nil,"The export does not contain a raid assignment plan."
    end
    -- JSON object keys arrive as strings. The assignment board uses numeric raid markers.
    local kickTargets={}
    for scope,targets in pairs(plan.kickTargets) do
        if type(targets)~="table" then return nil,"The export has invalid interrupt targets." end
        kickTargets[scope]={}
        for marker,settings in pairs(targets) do
            local index=type(marker)=="string" and marker:match("^[1-8]$") and tonumber(marker)
            if not index then return nil,"The export has invalid interrupt targets." end
            kickTargets[scope][index]=settings
        end
    end
    plan.kickTargets=kickTargets
    plan=self:CleanAssignmentPlan(plan)
    if not plan then return nil,"The export has invalid assignment rows or exceeds the addon limits." end
    local live=liveCharacterNames(self)
    local open=0
    for _,row in ipairs(plan.rows) do
        for _,field in ipairs({"player","backup","targetPlayer"}) do
            if row[field]~="" then
                local name=characterName(row[field])
                if not name then return nil,"An assignment needs a full Forever character name." end
                row[field]=live[name:lower()] or name
            end
        end
        if not row.removed and row.player=="" then open=open+1 end
    end
    plan=self:CleanAssignmentPlan(plan)
    if not plan then return nil,"A character appears in conflicting assignments." end
    local board=self:AssignmentBoard()
    if not board or board.owner~=self.me or board.test then return nil,"Open a raid assignment plan before importing." end
    return {plan=plan,board=board,epoch=board.epoch,revision=board.revision,open=open,eventId=websiteEventId(data.eventId),roster=rosterPreview}
end

function A:ApplyWebsiteAssignments(draft)
    if not draft or not self:CanImportWebsiteAssignments() then return false,"The raid leader can import a plan outside combat." end
    local board=self:AssignmentBoard()
    if not board or board~=draft.board or board.epoch~=draft.epoch or board.revision~=draft.revision then
        return false,"The active plan changed. Preview the import again."
    end
    local roster,matches,updates
    local plan=draft.plan
    if draft.roster then
        roster,matches,updates=prepareRoster(self,draft.roster)
        if not roster then return false,matches end
        local renamed={}
        for _,row in ipairs(draft.roster.rows) do
            if row.characterChanged then renamed[row.initialCharacter:lower()]=row.character end
        end
        if next(renamed) then
            plan=self.Copy(plan)
            for _,row in ipairs(plan.rows) do
                for _,field in ipairs({"player","backup","targetPlayer"}) do
                    row[field]=renamed[row[field]:lower()] or row[field]
                end
            end
        end
    end
    if not self:CommitAssignmentPlan(plan,nil,true) then return false,"The assignment plan could not be imported." end
    if roster then storeRoster(self,roster,matches,updates) end
    return true
end

function A:BuildWebsiteAssignmentsImport(u,window,text,button)
    local f=window("NauseRaidToolsWebsiteAssignmentsImport","Import Assignments",700,398,true)
    u.websiteAssignmentImport=f
    text(f,"Assignment plan JSON",12,18,-49,665)
    f.inputPanel,f.input=createImportBox(self,f,text,18,-76,664,113,"Paste the text from Copy Raid Setup for NRT (Ctrl+V)")
    f.status=text(f,"",12,18,-239,665);f.status:SetHeight(38);f.status:SetWordWrap(true)
    f.warning=text(f,"",11,18,-279,665);f.warning:SetHeight(32);f.warning:SetWordWrap(true)
    f.warning:SetTextColor(1,.65,.32)
    text(f,"Opening this plan replaces the active assignments.",11,18,-321,665)
    button(f,"Import Assignments",18,-200,155,function()
        f.input:ClearFocus();A:RefreshRoster()
        local draft,err=A:PreviewWebsiteAssignments(f.input:GetText())
        f.draft=draft
        f.apply:SetEnabled(draft~=nil)
        f.status:SetText(err or string.format("%s  |  %d bosses  |  %d jobs  |  %d open",
            draft.plan.raidName,#draft.plan.encounters,#draft.plan.rows,draft.open))
        local roster=draft and not draft.roster and f.fromRoster and A.raidHelperRoster
        local warning
        if draft and roster then
            if draft.eventId and roster.eventId then
                if draft.eventId~=roster.eventId then warning="This plan is for a different event than the loaded roster." end
            elseif draft.plan.raidName~=roster.title then
                warning="This plan name differs from the loaded roster. Check that it is the right raid."
            end
        end
        f.warning:SetText(warning or "")
    end)
    f.apply=button(f,"Open Assignments",480,-350,202,function()
        local ok,err=A:ApplyWebsiteAssignments(f.draft)
        if not ok then f.status:SetText(err);return end
        local combined=f.draft.roster~=nil
        f:Hide();u.assignmentChooser:Hide();A:OpenSimpleAssignmentsBoard(false)
        A:Print(combined and "Website raid setup loaded." or "Website assignment plan loaded.")
    end)
    self:StyleActionButton(f.apply,"primary")
    button(f,"Back",18,-350,110,function()
        f:Hide()
        if f.fromRoster then A:ShowAssignmentRosterSetup(true) end
    end)
    f.input:SetScript("OnTextChanged",function()
        f.draft=nil;f.apply:SetEnabled(false);f.status:SetText("");f.warning:SetText("")
    end)
    f:HookScript("OnHide",function()
        f.draft=nil;f.input:ClearFocus();f.input:SetText("");f.apply:SetEnabled(false);f.status:SetText("");f.warning:SetText("")
    end)
    f.apply:SetEnabled(false)
end

function A:ShowWebsiteAssignmentsImport(fromRoster)
    if not self:CanImportWebsiteAssignments() then return end
    local u=self.ui
    if not u.websiteAssignmentImport then
        u.buildWebsiteAssignmentsImport();u.buildWebsiteAssignmentsImport=nil
    end
    local f=u.websiteAssignmentImport
    f.fromRoster=fromRoster==true
    f:Show();self:FocusWindow(f)
end
