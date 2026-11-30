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

function A:PreviewRaidHelper(input)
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
    local preview={title=clean(data.title or data.displayTitle,100) or "Raid-Helper roster",rows={}}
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
        row.character=row.savedCharacters[1] or (exact and liveNames[exact:lower()]) or nil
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

function A:ApplyRaidHelperRoster(preview)
    if not self:CanImportRaidHelper() or not preview then return false,"Roster import is unavailable right now." end
    local roster={title=preview.title,rows={},members={}}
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
            if seen[key] then return false,"More than one sign-up is matched to "..self:FullDisplayName(row.character).."." end
            seen[key]=true
            if row.status=="Confirmed" or row.status=="Late" then roster.members[key]=member end
        end
        if row.matchEdited and row.key then
            if not matches[row.key] then
                count=count+1
                if count>maxMatches then return false,"The saved Discord match list is full." end
            end
            updates[row.key]=savedCharacters(row.savedCharacters)
        end
        roster.rows[#roster.rows+1]=member
    end
    -- The raw export and current roster only live in memory. Save explicit matches after all checks pass.
    if next(updates) then
        for key,character in pairs(updates) do matches[key]=character end
        NauseRaidToolsDB.raidHelperMatches=matches
    end
    self.raidHelperRoster=roster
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
    local roster=f.preview or self.raidHelperRoster
    local rows=roster and roster.rows or {}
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
        summary=roster and (roster.title.."  |  "..#rows.." sign-ups  |  "..unmatched.." unmatched") or "Paste the JSON from the Raid-Helper event or Composition Tool."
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
    f.inputScroll:SetShown(not f.comparing);f.previewButton:SetShown(not f.comparing)
    f.liveHelp:SetShown(f.comparing);f.liveSummary:SetShown(f.comparing);f.liveSummary:SetText(summary)
    f.status:SetShown(not f.comparing or message~=nil)
    f.compare:SetText(f.comparing and "Back to Import" or "Compare with Live Raid")
    f.compare:SetEnabled(self.raidHelperRoster~=nil)
    f.character:SetShown(not f.comparing);f.character:SetEnabled(selected~=nil)
    f.saved:SetShown(not f.comparing);f.saved:SetEnabled(selected~=nil and #selected.savedCharacters>0)
    f.match:SetText(selected and selected.key and "Remember Character" or "Use This Raid")
    f.match:SetShown(not f.comparing);f.match:SetEnabled(selected~=nil)
    f.matchHelp:SetShown(not f.comparing)
    f.apply:SetShown(not f.comparing);f.apply:SetEnabled(f.preview~=nil)
    f.reassign:SetShown(f.comparing);f.reassign:SetEnabled(self:CanReassignRaidJobs())
    f.useLive:SetShown(f.comparing);f.useLive:SetEnabled(liveSelection~=nil and liveSelection.suggested~=nil and self:CanImportRaidHelper())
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
    f.groupRefresh=button(f,"Refresh",548,-43,135,function() A:RefreshRoster();A:RenderRaidHelperImport() end)
    f.groupSummary=text(f,"",12,18,-85,650)
    f.groupHeadings={text(f,"Player",11,18,-116,330),text(f,"Group",11,363,-116,100),text(f,"Status",11,478,-116,170)}
    local inputScroll=self:CreateScrollFrame(f);f.inputScroll=inputScroll
    inputScroll:SetPoint("TOPLEFT",18,-83);inputScroll:SetSize(664,68)
    f.input=CreateFrame("EditBox",nil,inputScroll)
    f.input:SetSize(656,64);f.input:SetMultiLine(true);f.input:SetFontObject("ChatFontNormal");f.input:SetTextInsets(6,6,2,2)
    f.input:SetAutoFocus(false);f.input:SetMaxBytes(maxInput+1)
    f.input:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
    f.input:SetScript("OnTextChanged",function(_,userInput)
        if userInput and f.preview then
            A:CloseSettingsDropdown();f.preview=nil;f.selected=nil
            A:RenderRaidHelperImport("Preview the updated JSON before using it.")
        end
    end)
    inputScroll:SetScrollChild(f.input)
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
    f.importControls={f.inputScroll,f.previewButton,f.status,f.liveHelp,f.liveSummary,f.compare,
        f.selection,f.matchHelp,f.character,f.saved,f.match,f.useLive,f.reassign,f.apply}

end
