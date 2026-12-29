local _,A=...
A.assignmentMarkers={{8,"Skull"},{7,"Cross"},{6,"Square"},{5,"Moon"},{4,"Triangle"},{3,"Diamond"},{2,"Circle"},{1,"Star"}}
local markerNames={};for _,v in ipairs(A.assignmentMarkers) do markerNames[v[1]]=v[2] end
A.assignmentBuffOrder={"intellect","fortitude","spirit","mark","kings","might","wisdom"}
A.assignmentBuffClasses={"WARRIOR","PALADIN","HUNTER","ROGUE","PRIEST","SHAMAN","MAGE","WARLOCK","DRUID"}
local raidBuffLabels={intellect="Arcane Brilliance",fortitude="Prayer of Fortitude",spirit="Prayer of Spirit",mark="Gift of the Wild"}
A.assignmentBuffDefinitions={}
function A:AssignmentBuffClass(target)
    local class=type(target)=="string" and target:match("^class:(%u+)$")
    for slot,token in ipairs(self.assignmentBuffClasses) do
        if token==class then return token,slot end
    end
end
local function classLabel(class)
    return (LOCALIZED_CLASS_NAMES_MALE or {})[class] or class:sub(1,1)..class:sub(2):lower()
end
function A:AssignmentBuffTargetLabel(row)
    local class=self:AssignmentBuffClass(row.target)
    if class then return classLabel(class) end
    if raidBuffLabels[row.buff] then return "Whole Raid" end
    return self:AssignmentCoverageLabel(row.target)
end
for _,def in ipairs(A.raidCheckDefinitions) do
    for _,key in ipairs(A.assignmentBuffOrder) do if key==def.key then A.assignmentBuffDefinitions[key]={label=raidBuffLabels[key] or "Greater "..def.label,icon=def.icon,provider=def.provider,effect=def} end end
end
local spiritEffect={label="Divine Spirit",provider="PRIEST",icon="Interface/Icons/Spell_Holy_DivineSpirit",
    nameIDs={14752,27681},ids={14752,14818,14819,27841,27681}}
A.assignmentBuffDefinitions.spirit={label=raidBuffLabels.spirit,provider=spiritEffect.provider,icon=spiritEffect.icon,effect=spiritEffect}
A.assignmentDebuffOrder={"elements","recklessness","weakness","tongues","faerieFire","exposeArmor","judgementWisdom","judgementLight","judgementCrusader"}
A.assignmentDebuffDefinitions={
    elements={label="Curse of the Elements",provider="WARLOCK",icon="Interface/Icons/Spell_Shadow_ChillTouch"},
    recklessness={label="Curse of Recklessness",provider="WARLOCK",icon="Interface/Icons/Spell_Shadow_UnholyStrength"},
    weakness={label="Curse of Weakness",provider="WARLOCK",icon="Interface/Icons/Spell_Shadow_CurseOfMannoroth"},
    tongues={label="Curse of Tongues",provider="WARLOCK",icon="Interface/Icons/Spell_Shadow_CurseOfTounges"},
    faerieFire={label="Faerie Fire",provider="DRUID",icon="Interface/Icons/Spell_Nature_FaerieFire"},
    exposeArmor={label="Expose Armor",provider="ROGUE",icon="Interface/Icons/Ability_Warrior_Riposte"},
    judgementWisdom={label="Judgement of Wisdom",provider="PALADIN",icon="Interface/Icons/Spell_Holy_RighteousnessAura",judgement=true},
    judgementLight={label="Judgement of Light",provider="PALADIN",icon="Interface/Icons/Spell_Holy_HealingAura",judgement=true},
    judgementCrusader={label="Judgement of the Crusader",provider="PALADIN",icon="Interface/Icons/Spell_Holy_HolySmite",judgement=true},
}
local function clean(value,max,empty) return type(value)=="string" and #value<=max and (empty or value:find("%S")) and not value:find("[|%c]") end
local function coverage(value) return A:ValidAssignmentCoverage(value) end
A.assignmentCleanupDefinitions={
    dispel={label="Dispel (Magic)",job="Magic dispel",icon="Interface/Icons/Spell_Holy_DispelMagic"},
    decurse={label="Decurse",job="Decurse",icon="Interface/Icons/Spell_Nature_RemoveCurse"},
    purge={label="Purge (Enemy)",job="Enemy Purge",icon="Interface/Icons/Spell_Nature_Purge",enemy=true},
}
local groupPairs={"1-2","3-4","5-6","7-8"}
-- Class spellbooks checked against Forever client-derived data (see README).
-- Interrupts deliberately use the raid leader's requested rotation list.
A.assignmentClassRules={
    tank={WARRIOR=true,PALADIN=true,DRUID=true},
    healer={PRIEST=true,PALADIN=true,SHAMAN=true,DRUID=true},
    interrupt={ROGUE=true,SHAMAN=true,MAGE=true,WARRIOR=true,WARLOCK=true},
    banish={WARLOCK=true},sheep={MAGE=true},tranq={HUNTER=true},dispel={PRIEST=true,PALADIN=true},decurse={MAGE=true,DRUID=true},purge={SHAMAN=true},
}
A.assignmentClassNames={WARRIOR=true,PALADIN=true,HUNTER=true,ROGUE=true,PRIEST=true,SHAMAN=true,MAGE=true,WARLOCK=true,DRUID=true}
local function knownRole(value) return (value=="TANK" or value=="HEALER" or value=="DAMAGER") and value or nil end
function A:AssignmentMemberInfo(name,practice,scope)
    if practice==nil then practice=self.ui and self.ui.assignments and self.ui.assignments.practice==true end
    if practice and self.assignmentPracticePlayers and self.assignmentPracticePlayers[name] then
        return {class=self.assignmentPracticePlayers[name],role=(self.assignmentPracticeRoles or {})[name]}
    end
    local planned=not practice and self:ImportedRaidHelperMember(name)
    local unit=self.roster and self.roster[name]
    if type(unit)~="string" then unit=name==self.me and "player" or nil end
    if not unit then return planned and {class=planned.class,role=planned.role} or {} end
    local ok,_,class=self.Client:Call("UnitClass",unit)
    if not ok or not self.assignmentClassNames[class] then class=nil end
    local roleOK,role=self.Client:Call("UnitGroupRolesAssigned",unit);role=roleOK and knownRole(role) or nil
    local index=unit:match("^raid(%d+)$")
    if index and (not role or not class) then
        local roster={self.Client:Call("GetRaidRosterInfo",tonumber(index))}
        if roster[1] then
            if not class and self.assignmentClassNames[roster[7]] then class=roster[7] end
            role=role or knownRole(roster[13]) or (roster[11]=="MAINTANK" and "TANK" or nil)
        end
    end
    -- A planned tank must not appear as a healer just because the client reports NONE.
    if not role then
        local board=practice and self.assignmentPracticeBoard or self.assignmentBoard
        if board then
            local f=self.ui and self.ui.assignments
            local context=scope or (f and f.practice==practice and f.viewEncounter) or board.activeEncounter
            local plannedHealer=false
            for _,row in ipairs(self:EffectiveAssignments(context,board)) do
                if row.player==name then
                    if row.kind=="tank" then role="TANK";break end
                    if row.kind=="healer" then plannedHealer=true end
                end
            end
            if not role and plannedHealer then role="HEALER" end
        end
    end
    return {class=class or (planned and planned.class),role=role or (planned and planned.role)}
end
function A:AssignmentCellForRole(role)
    local kind=(role=="main" or role=="off") and "tank" or ((role=="tank" or role=="group" or role=="raid") and "healer" or role)
    return {kind=kind}
end
function A:AssignmentPlayerEligible(name,cell,practice)
    if name=="" then return true end
    if not cell then return true end
    local info=self:AssignmentMemberInfo(name,practice,cell.encounter);local allowed=self.assignmentClassRules[cell.kind]
    if cell.kind=="buff" or cell.kind=="debuff" then
        local def=cell.kind=="buff" and self.assignmentBuffDefinitions[cell.buff or ""] or self.assignmentDebuffDefinitions[cell.debuff or ""]
        if not def then return false,"Unknown ability",info end
        allowed={[def.provider]=true}
    end
    if not allowed then return true,nil,info end
    if not info.class then return false,"Class unavailable",info end
    if not allowed[info.class] then return false,"Wrong class",info end
    -- Tank/healer duties use class capability; native role flags do not restrict planned jobs.
    return true,nil,info
end
function A:AssignmentPlayerColor(name,practice)
    if not name or name=="" then return end
    local info=self:AssignmentMemberInfo(name,practice)
    return info.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[info.class]
end
function A:AssignmentPlayerLabel(name,cell,practice)
    local label=self:FullDisplayName(name)
    local info=self:AssignmentMemberInfo(name,practice)
    if cell and cell.kind=="interrupt" and info.class=="WARLOCK" then label=label.." (Felhunter)" end
    return label
end
local function matches(row,kind,marker,seat,ability,slot,role,rotation)
    if row.kind~=kind then return false end
    if kind=="buff" then
        return row.buff==ability and row.slot==(slot or 1)
    end
    if kind=="debuff" then return row.debuff==ability and row.slot==1 end
    if A.assignmentCleanupDefinitions[kind] then return row.marker==0 and row.slot==(slot or 1) and row.job==A.assignmentCleanupDefinitions[kind].job end
    if kind=="healer" and role=="group" then return row.role=="group" and row.marker==0 and row.slot==(slot or 1) and row.job=="Group healer" end
    if row.marker~=marker then return false end
    if kind=="interrupt" then return (row.kickOrder or row.rotation or 1)==(rotation or 1) end
    if kind=="healer" then return row.role=="tank" and row.slot==(marker-1)*2+(seat or 1) end
    if kind=="tranq" then return A:TranqPosition(row)==(seat or 1) end
    return true
end
function A:MarkerBoardRow(board,scope,kind,marker,seat,ability,effective,slot,role,rotation)
    for _,row in ipairs(effective or self:EffectiveAssignments(scope,board)) do if matches(row,kind,marker,seat,ability,slot,role,rotation) then return row end end
end
function A:EditMarkerBoardCell(plan,cell)
    if type(cell)~="table" then return false end
    local kind=cell.kind;local field=cell.field or "player";local scope=cell.encounter or "raid"
    local groupJob=self.assignmentCleanupDefinitions[kind]
    local groupHealing=kind=="healer" and cell.role=="group"
    if cell.rotation~=nil and (kind~="interrupt" or type(cell.rotation)~="number" or cell.rotation%1~=0 or cell.rotation<1 or cell.rotation>40) then return false end
    if cell.role~=nil and not groupHealing then return false end
    if (kind=="buff" or groupHealing) and (cell.slot~=nil and (type(cell.slot)~="number" or cell.slot%1~=0 or cell.slot<1 or cell.slot>40)) then return false end
    if kind~="tank" and kind~="healer" and kind~="interrupt" and kind~="banish" and kind~="sheep" and kind~="buff" and kind~="debuff" and kind~="tranq" and not groupJob then return false end
    if groupJob and (type(cell.slot)~="number" or cell.slot%1~=0 or cell.slot<1 or cell.slot>(groupJob.enemy and 1 or 4)) then return false end
    local exists=scope=="raid";for _,enc in ipairs(plan.encounters) do if enc.id==scope then exists=true end end
    if not exists then return false end
    local judgement=kind=="debuff" and self:IsAssignmentJudgement(cell.debuff)
    if scope~="raid" and (kind=="buff" or kind=="debuff" and not judgement) then return false end
    if judgement and field~="player" then return false end
    if field~="player" and field~="backup" and field~="coverage" and field~="target" then return false end
    if field=="target" then
        if not groupJob or groupJob.enemy or not clean(cell.value,100,true) or (cell.value~="" and not cell.value:find("%S")) then return false end
    elseif field=="coverage" then if (kind~="buff" and not groupJob and not groupHealing) or (groupJob and groupJob.enemy) or not coverage(cell.value) then return false end
    elseif not clean(cell.value,100,true) then return false end
    if field~="player" and kind~="buff" and kind~="debuff" and not groupJob and not groupHealing then return false end
    if kind=="buff" then
        if not self.assignmentBuffDefinitions[cell.buff] then return false end
        if cell.slot~=nil and (raidBuffLabels[cell.buff] or scope~="raid" or type(cell.slot)~="number" or not self.assignmentBuffClasses[cell.slot-1]) then return false end
        if field=="coverage" then return false end
    elseif kind=="debuff" then
        if not self.assignmentDebuffDefinitions[cell.debuff] then return false end
    elseif not groupJob and not groupHealing and not markerNames[cell.marker] then return false end
    local seat=cell.seat or 1;if kind=="healer" and not groupHealing and seat~=1 and seat~=2 then return false end
    if kind=="interrupt" and field=="player" and cell.value~="" then
        for _,assigned in ipairs(self:EffectiveAssignments(scope,plan)) do
            if assigned.kind=="interrupt" and assigned.marker==cell.marker and assigned.player==cell.value and (assigned.rotation or 1)~=(cell.rotation or 1) then return false end
        end
    end
    if kind=="tranq" and (type(seat)~="number" or not (seat>=1 and seat<=self.assignmentTranqSize and seat%1==0)
        or (scope=="raid" and seat~=1)) then return false end
    local function getRow(wanted,wantedSeat,write)
        local inherited=self:MarkerBoardRow(plan,scope,wanted,cell.marker,wantedSeat,cell.buff or cell.debuff,nil,cell.slot,cell.role,cell.rotation)
        if not inherited and (groupHealing or kind=="interrupt") then
            for _,saved in ipairs(plan.rows) do
                if saved.encounter==scope and saved.removed and matches(saved,wanted,cell.marker or 0,wantedSeat,nil,cell.slot,cell.role,cell.rotation) then inherited=saved;break end
            end
        end
        if inherited and write then inherited.removed=false end
        if inherited and (inherited.encounter==scope or not write) then return inherited end
        if not write then return end
        if plan.nextRow>1000000 then return end
        local row
        if inherited then row=self.Copy(inherited)
        else
            local isBuff=wanted=="buff";local isDebuff=wanted=="debuff";local cleanup=self.assignmentCleanupDefinitions[wanted]
            local tranqSlot=wanted=="tranq" and (cell.marker+8*((wantedSeat or 1)-1))
            row=self:NormaliseAssignmentRow({kind=wanted,rotation=wanted=="interrupt" and (cell.rotation or 1) or nil,role=wanted=="tank" and "main" or (wanted=="healer" and (groupHealing and "group" or "tank") or wanted),
                marker=(isBuff or isDebuff or cleanup or groupHealing) and 0 or cell.marker,buff=isBuff and cell.buff or "",debuff=isDebuff and cell.debuff or "",slot=tranqSlot or (cleanup or groupHealing) and (cell.slot or 1) or (isBuff and (cell.slot or 1) or (wanted=="healer" and ((cell.marker-1)*2+(wantedSeat or 1)) or (isDebuff and 1 or cell.marker))),
                job=isDebuff and self.assignmentDebuffDefinitions[cell.debuff].label or (cleanup and cleanup.job or (isBuff and self.assignmentBuffDefinitions[cell.buff].label or (wanted=="healer" and (groupHealing and "Group healer" or "Tank healer") or markerNames[cell.marker]))),
                target=isDebuff and "" or (cleanup and (cleanup.enemy and "Enemy target" or groupPairs[cell.slot]) or (groupHealing and (groupPairs[cell.slot or 1] or "raid") or (isBuff and (cell.slot and "class:"..self.assignmentBuffClasses[cell.slot-1] or "raid") or markerNames[cell.marker])))})
        end
        row.id=plan.nextRow;plan.nextRow=plan.nextRow+1;row.encounter=scope;plan.rows[#plan.rows+1]=row;return row
    end
    local row=getRow(kind,seat,true);if not row then return false end
    if kind=="healer" and not groupHealing then
        local tank=getRow("tank",1,false) or getRow("tank",1,true);if not tank then return false end
        row.link=tank.id
    end
    if field=="coverage" then row.target=cell.value;row.targetPlayer=""
    elseif field=="target" then row.targetPlayer=cell.value
    else
        row[field]=cell.value
        if row.kickOrder then row.kickManual=cell.value~="" and true or nil end
    end
    return true
end
-- Repeatable rows use stable slots so boss overrides never move when a row is removed.
function A:RepeatAssignmentRows(board,scope,cell)
    local rows={}
    for _,row in ipairs(self:EffectiveAssignments(scope,board)) do
        if (cell.kind=="buff" and row.kind=="buff" and row.buff==cell.buff)
            or (cell.kind=="healer" and cell.role=="group" and row.kind=="healer" and row.role=="group" and row.marker==0 and row.job=="Group healer")
            or (cell.kind=="interrupt" and row.kind=="interrupt" and row.marker==cell.marker) then rows[#rows+1]=row end
    end
    table.sort(rows,function(a,b) return cell.kind=="interrupt" and (a.rotation or 1)<(b.rotation or 1) or (cell.kind~="interrupt" and a.slot<b.slot) end);return rows
end
function A:EditRepeatAssignmentRows(plan,op,cell)
    if type(cell)~="table" then return false end
    local buff=cell.kind=="buff" and self.assignmentBuffDefinitions[cell.buff]
    if buff then return false end -- Raid-wide buffs have one primary; blessings use class targets.
    local healing=cell.kind=="healer" and cell.role=="group"
    local kick=cell.kind=="interrupt" and markerNames[cell.marker]~=nil
    if not buff and not healing and not kick then return false end
    local scope=cell.encounter or "raid"
    if buff and scope~="raid" then return false end
    local exists=scope=="raid";for _,enc in ipairs(plan.encounters) do if enc.id==scope then exists=true end end
    if not exists then return false end
    local rows=self:RepeatAssignmentRows(plan,scope,cell)
    if op=="boardAdd" then
        local used={}
        for _,row in ipairs(plan.rows) do
            if (buff and row.kind=="buff" and row.buff==cell.buff) or (healing and row.kind=="healer" and row.role=="group" and row.job=="Group healer") or (kick and row.kind=="interrupt" and row.marker==cell.marker) then used[kick and (row.rotation or 1) or row.slot]=true end
        end
        if kick then
            -- Two standard positions are always visible. Add Player extends them.
            for position=1,2 do if not used[position] then
                local first=self.Copy(cell);first.rotation=position;first.field="player";first.value=""
                if not self:EditMarkerBoardCell(plan,first) then return false end;used[position]=true
            end end
        end
        -- The empty first line is already visible; materialise it before adding another.
        if #rows==0 and not kick then
            local first=self.Copy(cell);first.slot=1;first.field="player";first.value=""
            if not self:EditMarkerBoardCell(plan,first) then return false end;used[1]=true
        end
        local slot;for n=1,40 do if not used[n] then slot=n;break end end
        if not slot then return false end
        local added=self.Copy(cell);if kick then added.rotation=slot else added.slot=slot end;added.field="player";added.value=""
        if not self:EditMarkerBoardCell(plan,added) then return false end
        return true
    end
    if op~="boardRemove" or type(kick and cell.rotation or cell.slot)~="number" then return false end
    local row=self:MarkerBoardRow(plan,scope,cell.kind,cell.marker or 0,nil,cell.buff,nil,cell.slot,cell.role,cell.rotation)
    if not row then return false end
    if scope~="raid" then
        -- Keep an empty override instead of revealing an inherited assignment again.
        for _,field in ipairs({"player","backup"}) do
            local cleared=self.Copy(cell);cleared.field=field;cleared.value=""
            if kick and field=="backup" then cleared=nil end
            if cleared and not self:EditMarkerBoardCell(plan,cleared) then return false end
        end
        local cleared=self:MarkerBoardRow(plan,scope,cell.kind,cell.marker or 0,nil,nil,nil,cell.slot,cell.role,cell.rotation)
        if not cleared then return false end;cleared.player="";cleared.backup="";cleared.removed=true
        return true
    end
    for i,value in ipairs(plan.rows) do if value.id==row.id then table.remove(plan.rows,i);return true end end
    return false
end
function A:EditSimpleRepeatRows(op,cell,stamp)
    local b=self:SimpleAssignmentBoard();local f=(self.ui and self.ui.assignments) or {practice=false};local scope=self:SimpleAssignmentScope()
    if not b or not self:CanEditSimpleAssignments() then return false end
    if stamp and (stamp.board~=b or stamp.epoch~=b.epoch or stamp.revision~=b.revision or stamp.scope~=scope or stamp.practice~=f.practice) then
        self:Print("Assignments changed. Refresh and try again.");return false
    end
    local request={kind=cell.kind,role=cell.role,marker=cell.marker,rotation=cell.rotation,buff=cell.buff,slot=cell.slot,encounter=scope}
    local ok
    if f.practice then
        local plan=self:EditedAssignmentPlan(b,op,request)
        if plan then plan.owner=b.owner;plan.epoch=b.epoch;plan.revision=b.revision+1;self.assignmentPracticeBoard=plan;ok=true end
    else ok=self:EditAssignment(op,request) end
    if not ok then self:Print("Could not change this row. Refresh the plan or check the assignment limit.") end
    self:RenderAssignments();return ok==true
end
function A:SimpleAssignmentBoard()
    local f=self.ui and self.ui.assignments
    if f and f.practice then return self.assignmentPracticeBoard end
    return self:AssignmentBoard()
end
function A:SimpleAssignmentScope()
    local b=self:SimpleAssignmentBoard();local f=self.ui and self.ui.assignments
    if not b then return "raid" end
    local scope=f and f.viewEncounter or b.activeEncounter
    if scope=="raid" then return scope end
    for _,v in ipairs(b.encounters) do if v.id==scope then return scope end end
    if f then f.viewEncounter=nil end;return b.activeEncounter
end
function A:CanEditSimpleAssignments()
    local f=self.ui and self.ui.assignments
    return f and f.practice==true or self:CanEditAssignments()
end
function A:CreateSimpleAssignmentTest()
    if self.assignmentPracticeBoard then return self.assignmentPracticeBoard end
    local plan=self:CleanAssignmentPlan({rows={}});plan.raidName="Test Raid";plan.owner=self.me;plan.epoch=1;plan.revision=0
    self.assignmentPracticePlayers={};self.assignmentPracticeRoles={}
    local groups={{"Tank",3,"WARRIOR"},{"Healer",6,"PRIEST"},{"Rogue",2,"ROGUE"},{"Mage",2,"MAGE"},{"Hunter",2,"HUNTER"},{"Warlock",2,"WARLOCK"},{"Druid",2,"DRUID"},{"Paladin",1,"PALADIN"}}
    for _,group in ipairs(groups) do for i=1,group[2] do
        local name=string.format("Test%s%02d-Practice",group[1],i)
        local class=group[3];local role="DAMAGER"
        if group[1]=="Tank" then class=({"WARRIOR","PALADIN","DRUID"})[i];role="TANK"
        elseif group[1]=="Healer" then class=({"PRIEST","PALADIN","SHAMAN","DRUID","PRIEST","PALADIN"})[i];role="HEALER"
        elseif group[1]=="Druid" and i==1 then role="HEALER" end
        self.assignmentPracticePlayers[name]=class;self.assignmentPracticeRoles[name]=role
    end end
    local function pick(kind,marker,seat,player,buff,encounter)
        assert(self:EditMarkerBoardCell(plan,{kind=kind,marker=marker,seat=seat,value=player,buff=buff,encounter=encounter or "raid"}))
    end
    for i=1,3 do local marker=A.assignmentMarkers[i][1]
        pick("tank",marker,1,string.format("TestTank%02d-Practice",i))
        pick("healer",marker,1,string.format("TestHealer%02d-Practice",i*2-1))
        pick("healer",marker,2,string.format("TestHealer%02d-Practice",i*2))
    end
    pick("interrupt",8,1,"TestRogue01-Practice");pick("banish",7,1,"TestWarlock01-Practice")
    pick("buff",nil,1,"TestMage01-Practice","intellect");pick("buff",nil,1,"TestHealer01-Practice","fortitude");pick("buff",nil,1,"TestDruid01-Practice","mark")
    -- Classic Molten Core names provide a full practice route; sample jobs are not encounter strategy.
    local bosses={"Lucifron","Magmadar","Gehennas","Garr","Baron Geddon","Shazzrah","Sulfuron Harbinger","Golemagg the Incinerator","Majordomo Executus","Ragnaros"}
    for i,name in ipairs(bosses) do
        local id="e"..i
        plan.encounters[i]={id=id,name=name}
        if name=="Magmadar" then
            pick("tranq",8,1,"TestHunter01-Practice",nil,id)
            pick("tranq",8,2,"TestHunter02-Practice",nil,id)
        elseif name=="Sulfuron Harbinger" then
            local targets={}
            for priority=1,4 do
                local marker=self.assignmentMarkers[priority][1]
                targets[marker]={name="Flamewaker Priest "..priority,count=2,priority=priority}
            end
            plan.kickTargets[id]=targets
        elseif name=="Majordomo Executus" then
            for position=1,4 do
                local marker=self.assignmentMarkers[position][1]
                local player=position<=2 and string.format("TestMage%02d-Practice",position) or ""
                pick("sheep",marker,1,player,nil,id)
                self:MarkerBoardRow(plan,id,"sheep",marker).target="Flamewaker Healer "..position
            end
        end
    end
    plan.nextEncounter=#bosses+1
    for _,assignment in ipairs({{"elements","TestWarlock01-Practice"},{"recklessness","TestWarlock02-Practice"},{"faerieFire","TestDruid01-Practice"},{"exposeArmor","TestRogue01-Practice"}}) do
        assert(self:EditMarkerBoardCell(plan,{kind="debuff",debuff=assignment[1],value=assignment[2],encounter="raid"}))
    end
    self.assignmentPracticeBoard=plan;return plan
end
function A:AssignmentRosterSources()
    if self.ui.assignments.practice then return {{"Practice Roster","practice"}} end
    local choices={{"Live Group","live"}}
    if self.raidHelperRoster then choices[#choices+1]={"Raid-Helper Roster","import"} end
    return choices
end
function A:DefaultAssignmentRosterSource()
    if self.ui.assignments.practice then return "practice" end
    return self.raidHelperRoster and not self.Client:InGroup() and "import" or "live"
end
function A:AssignmentRosterNames(source)
    local names={}
    if source=="practice" then
        for name in pairs(self.assignmentPracticePlayers or {}) do names[#names+1]=name end
    elseif source=="import" then
        for _,member in pairs(self.raidHelperRoster and self.raidHelperRoster.members or {}) do names[#names+1]=member.character end
    else
        for name in pairs(self.roster or {}) do
            if self:BuffProviderAvailable(name,false) then names[#names+1]=name end
        end
    end
    table.sort(names)
    return names
end
function A:CommitSimpleAssignmentPlan(plan,board)
    if self.ui.assignments.practice then
        plan=self:CleanAssignmentPlan(plan)
        if not plan then return false end
        plan.owner=board.owner;plan.epoch=board.epoch;plan.revision=board.revision+1
        self.assignmentPracticeBoard=plan;self:RenderAssignments()
        return true
    end
    return self:CommitAssignmentPlan(plan)
end
function A:SimpleAssignmentPlayerChoices(emptyLabel,cell,practice)
    local choices={{emptyLabel or "Unassigned",""}};local names,seen={},{}
    local function add(name)
        if name and name~="" and not seen[name:lower()] then seen[name:lower()]=true;names[#names+1]=name end
    end
    for name in pairs(self.roster or {}) do add(name) end;add(self.me)
    if practice==nil then practice=self.ui and self.ui.assignments and self.ui.assignments.practice==true end
    local b=practice and self.assignmentPracticeBoard or self:AssignmentBoard();for _,row in ipairs(b and b.rows or {}) do add(row.player);add(row.backup);add(row.targetPlayer) end
    if practice then for name in pairs(self.assignmentPracticePlayers or {}) do add(name) end
    elseif self.raidHelperRoster then for _,row in pairs(self.raidHelperRoster.members) do add(row.character) end end
    table.sort(names);for _,name in ipairs(names) do
        if self:AssignmentPlayerEligible(name,cell,practice) then choices[#choices+1]={self:AssignmentPlayerLabel(name,cell,practice),name,self:AssignmentPlayerColor(name,practice)} end
    end
    return choices
end
-- Suggestions come from the live roster or the isolated practice roster.
function A:BuffProviderAvailable(name,practice)
    if not name or name=="" then return false end
    if practice then return (self.assignmentPracticePlayers or {})[name]~=nil end
    local unit=(self.roster or {})[name]
    if not unit and name==self.me then unit="player" end
    if type(unit)~="string" then return false end
    local ok,online=self.Client:Call("UnitIsConnected",unit)
    if ok and not (issecretvalue and issecretvalue(online)) and (online==false or online==0) then return false end
    local deadOK,dead=self.Client:Call("UnitIsDeadOrGhost",unit)
    return not (deadOK and not (issecretvalue and issecretvalue(dead)) and (dead==true or dead==1))
end
local takeoverKinds={dispel=true,decurse=true,purge=true}
function A:RefreshAssignmentBackups(insideRender)
    local old=self.assignmentBackupRows or {}
    local inGroup=self.Client:InGroup()
    if inGroup and (self.Client:Combat() or self.buffReminderInCombat) then return end
    local board=inGroup and not self.demo and not self.groupTest and self:AssignmentBoard()
    local rows,notices,units={},{},{}
    local previousStamp=self.assignmentBackupStamp
    local stamp=board and not board.test and (board.epoch..":"..board.activeEncounter)
    if stamp then
        local hasBackup=false
        for _,row in ipairs(board.rows) do
            if row.backup==self.me and takeoverKinds[row.kind] then hasBackup=true;break end
        end
        if hasBackup then
            local scope=board.activeEncounter
            for _,row in ipairs(self:EffectiveAssignments(scope,board)) do
                if row.backup==self.me and takeoverKinds[row.kind] then
                    local unit=self.roster[row.player]
                    if unit then units[unit]=true end
                    units.player=true
                    if not self:BuffProviderAvailable(row.player,false) and self:BuffProviderAvailable(self.me,false)
                        and self:AssignmentPlayerEligible(self.me,row,false) then
                        rows[row.id]=row.player
                        if previousStamp~=stamp or old[row.id]~=row.player then
                            local job=self:AssignmentJobLabel(row)
                            local target=self:AssignmentTarget(row,scope,board)
                            notices[#notices+1]=target~="" and job.." ("..target..")" or job
                        end
                    end
                end
            end
        end
    end
    self.assignmentBackupUnits=units
    self.assignmentBackupRows=rows
    self.assignmentBackupBoard=board
    self.assignmentBackupStamp=stamp
    if #notices>0 then
        local encounter=board.activeEncounter~="raid" and (" for "..self:AssignmentEncounterName(board.activeEncounter,board)) or ""
        local message="You're covering"..encounter..": "..table.concat(notices,", ")
        if UIErrorsFrame and UIErrorsFrame.AddMessage then UIErrorsFrame:AddMessage(message,1,.82,.25,1) end
        self:Print(message)
    end
    if not insideRender then
        local changed=#notices>0
        for id in pairs(old) do
            if previousStamp~=stamp or rows[id]==nil then changed=true;break end
        end
        if changed then self:RenderMyAssignments() end
    end
end

function A:CloseTranqRotation()
    local panel=self.ui and self.ui.assignments
    local menu=panel and panel.tranqRotation
    if not menu or not menu:IsShown() then return end
    local dropdown=self.ui.settingsDropdown
    for _,control in ipairs(menu.hunters) do
        if dropdown and dropdown.owner==control then self:CloseSettingsDropdown();break end
    end
    menu:Hide()
end

function A:OpenTranqRotation(control)
    local panel=self.ui.assignments
    local board=self:SimpleAssignmentBoard()
    local scope=self:SimpleAssignmentScope()
    if not board or panel.panel~="cc" or not self:CanEditKickRotations() or not control:IsEnabled() or not control:IsVisible() then return end
    local menu=panel.tranqRotation or panel.buildTranqRotation()
    local wasOpen=menu:IsShown() and menu.owner==control
    self:CloseTranqRotation()
    self:CloseSettingsDropdown()
    if wasOpen then return end
    local marker=control.cell.marker
    local effective=self:EffectiveAssignments(scope,board)
    local draft={board=board,epoch=board.epoch,revision=board.revision,scope=scope,marker=marker,picks={}}
    for position=1,self.assignmentTranqSize do
        local row=self:MarkerBoardRow(board,scope,"tranq",marker,position,nil,effective)
        draft.picks[position]=row and row.player or ""
    end
    menu.draft=draft;menu.owner=control
    menu:ClearAllPoints();menu:SetPoint("TOPRIGHT",control,"BOTTOMRIGHT",0,-3)
    menu.render();menu:Show()
end

function A:ApplyTranqRotation(draft)
    local f=self.ui.assignments
    local board=self:SimpleAssignmentBoard()
    if not board or board~=draft.board or board.epoch~=draft.epoch or board.revision~=draft.revision
        or f.panel~="cc" or draft.scope~=self:SimpleAssignmentScope() or not self:CanEditKickRotations() then
        return false,"The assignment plan changed. Open the Tranq rotation again."
    end
    local plan=self:AssignmentPlan(board)
    local effective=self:EffectiveAssignments(draft.scope,plan)
    local seen={}
    local last=0
    for position=1,self.assignmentTranqSize do
        local name=draft.picks[position]
        if type(name)~="string" then return false,"Choose a Hunter or leave the position empty." end
        if name~="" then
            local key=name:lower()
            if seen[key] then return false,"Choose a different Hunter for each Tranq position." end
            local old=self:MarkerBoardRow(plan,draft.scope,"tranq",draft.marker,position,nil,effective)
            if (not old or old.player~=name) and not self:AssignmentPlayerEligible(name,{kind="tranq"},f.practice) then
                return false,"Choose an eligible Hunter."
            end
            seen[key]=true;last=position
        end
    end
    for position=1,self.assignmentTranqSize do
        local name=draft.picks[position]
        local row=self:MarkerBoardRow(plan,draft.scope,"tranq",draft.marker,position,nil,effective)
        if position>1 and position>last and row and row.player~="" then
            for index,existing in ipairs(plan.rows) do
                if existing.id==row.id then table.remove(plan.rows,index);break end
            end
        elseif position<=last and (not row or row.player~=name or row.encounter~=draft.scope)
            or position==1 and row and row.player~=name then
            if not self:EditMarkerBoardCell(plan,{kind="tranq",marker=draft.marker,seat=position,encounter=draft.scope,value=name}) then
                return false,"The Tranq rotation could not be saved."
            end
        end
    end
    if not self:CommitSimpleAssignmentPlan(plan,board) then return false,"The Tranq rotation could not be saved." end
    return true
end

function A:BuildTranqRotationMenu(panel,text,button)
    local menu=CreateFrame("Frame",nil,panel,"BackdropTemplate")
    menu:SetSize(300,178);menu:SetClampedToScreen(true);menu:SetFrameLevel(panel.content:GetFrameLevel()+15)
    menu:EnableMouse(true);self:StylePanel(menu)
    panel.tranqRotation=menu
    menu.hunters={}
    local title=text(menu,"",11,9,-8,280)
    menu.render=function()
        title:SetText("Tranq Rotation | "..markerNames[menu.draft.marker])
        for position,control in ipairs(menu.hunters) do
            local name=menu.draft.picks[position]
            control:SetText(name~="" and A:FullDisplayName(name) or "Unassigned")
        end
    end
    for position=1,self.assignmentTranqSize do
        local y=-28-(position-1)*28
        text(menu,"Tranq "..position,11,9,y-6,58)
        local control=button(menu,"Unassigned",68,y,224,function() end)
        A:BindSettingsDropdown(control,function()
            local taken={}
            for slot,name in ipairs(menu.draft.picks) do if slot~=position and name~="" then taken[name:lower()]=true end end
            local choices=A:SimpleAssignmentPlayerChoices("Unassigned",{kind="tranq"})
            for index=#choices,2,-1 do
                if taken[choices[index][2]:lower()] then table.remove(choices,index) end
            end
            return choices
        end,function(name) menu.draft.picks[position]=name;menu.render() end,button,224)
        menu.hunters[position]=control
    end
    button(menu,"Apply",8,-144,138,function()
        local ok,err=A:ApplyTranqRotation(menu.draft)
        if ok then A:CloseTranqRotation() else A:Print(err) end
    end)
    button(menu,"Cancel",154,-144,138,function() A:CloseTranqRotation() end)
    menu:Hide()
    return menu
end
function A:SuggestRaidBuffProvider(key,practice,exclude)
    for _,choice in ipairs(self:SimpleAssignmentPlayerChoices(nil,{kind="buff",buff=key},practice)) do
        if choice[2]~=exclude and self:BuffProviderAvailable(choice[2],practice) then return choice end
    end
end
function A:RaidPriestBuffSuggestions(board,practice,effective)
    local candidates={}
    local available={}
    for _,choice in ipairs(self:SimpleAssignmentPlayerChoices(nil,{kind="buff",buff="fortitude"},practice)) do
        local name=choice[2]
        if self:BuffProviderAvailable(name,practice) then
            candidates[#candidates+1]=name
            available[name]=true
        end
    end
    local fort=self:MarkerBoardRow(board,"raid","buff",nil,nil,"fortitude",effective)
    local spirit=self:MarkerBoardRow(board,"raid","buff",nil,nil,"spirit",effective)
    local function firstOther(excluded,backup)
        for _,name in ipairs(candidates) do if name~=excluded and name~=backup then return name end end
    end
    local function primary(job,otherPrimary)
        local assigned=job and job.player
        local backup=job and job.backup
        if available[assigned] then return assigned end
        return firstOther(otherPrimary,backup) or firstOther(backup)
    end
    local fortPrimary=primary(fort,spirit and spirit.player)
    local spiritPrimary=primary(spirit,fortPrimary)
    return {
        fortitude={player=fortPrimary,backup=spiritPrimary~=fortPrimary and spiritPrimary or firstOther(fortPrimary)},
        spirit={player=spiritPrimary,backup=fortPrimary~=spiritPrimary and fortPrimary or firstOther(spiritPrimary)},
    }
end
function A:AssignmentCleanupTargetChoices()
    local choices=self:AssignmentCoverageChoices()
    for _,choice in ipairs(self:SimpleAssignmentPlayerChoices("",nil)) do
        if choice[2]~="" then choices[#choices+1]={choice[1],"player:"..choice[2],choice[3]} end
    end
    return choices
end
function A:SetSimpleAssignmentCell(cell,field,value,stamp)
    local b=self:SimpleAssignmentBoard();local f=(self.ui and self.ui.assignments) or {practice=false}
    if not b or not self:CanEditSimpleAssignments() then return false end
    local scope=self:SimpleAssignmentScope()
    if stamp and (stamp.board~=b or stamp.epoch~=b.epoch or stamp.revision~=b.revision or stamp.scope~=scope or stamp.practice~=f.practice) then
        self:Print("The assignments changed while the list was open. Open the dropdown again.");return false
    end
    if field~="coverage" and field~="target" and value~="" then
        local eligible,reason=self:AssignmentPlayerEligible(value,cell,f.practice)
        if not eligible then self:Print("That player cannot fill this assignment: "..(reason or "not eligible")..".");return false end
    end
    local request={kind=cell.kind,role=cell.role,marker=cell.marker,rotation=cell.rotation,seat=cell.seat,slot=cell.slot,buff=cell.buff,debuff=cell.debuff,field=field,value=value,encounter=scope}
    local ok
    if f.practice then
        local plan=self:EditedAssignmentPlan(b,"boardCell",request)
        if plan then plan.owner=b.owner;plan.epoch=b.epoch;plan.revision=b.revision+1;self.assignmentPracticeBoard=plan;ok=true end
    else ok=self:EditAssignment("boardCell",request) end
    if not ok then
        self:Print(cell.kind=="interrupt" and "Each kick position needs a different eligible player." or cell.kind=="buff" and cell.slot and "Use a different paladin for each blessing on the same class, including backups."
            or cell.kind=="debuff" and self:IsAssignmentJudgement(cell.debuff) and "A Paladin can maintain only one Judgement per fight. Check the raid defaults and boss overrides."
            or "Could not assign that player. The assigned player and backup must be different; refresh if the raid changed.")
    end
    self:RenderAssignments();return ok==true
end
function A:SimpleAssignmentOverride(board,scope,cell)
    for _,row in ipairs(board and board.rows or {}) do
        if row.encounter==scope and matches(row,cell.kind,cell.marker or 0,cell.seat,cell.buff or cell.debuff,cell.slot,cell.role,cell.rotation) then return row end
    end
end
function A:RestoreSimpleAssignmentDefault(cell,stamp)
    local b=self:SimpleAssignmentBoard();local scope=self:SimpleAssignmentScope();local f=(self.ui and self.ui.assignments) or {practice=false}
    if not b or scope=="raid" or not self:CanEditSimpleAssignments() then return false end
    if not stamp or stamp.board~=b or stamp.epoch~=b.epoch or stamp.revision~=b.revision or stamp.scope~=scope or stamp.practice~=f.practice then
        self:Print("The assignments changed. Reopen the dropdown before restoring the raid-wide duty.");return false
    end
    local row=self:SimpleAssignmentOverride(b,scope,cell)
    if not row then return false end
    local ok
    if f.practice then
        local plan=self:EditedAssignmentPlan(b,"remove",nil,row.id)
        if plan then plan.owner=b.owner;plan.epoch=b.epoch;plan.revision=b.revision+1;self.assignmentPracticeBoard=plan;ok=true end
    else ok=self:EditAssignment("remove",nil,row.id) end
    if not ok then self:Print(self:IsAssignmentJudgement(cell.debuff) and "Could not restore the raid-wide Judgement. A Paladin can maintain only one Judgement per fight."
        or "Could not restore this duty. Review linked healer jobs and refresh the assignments.") end
    self:RenderAssignments();return ok
end

function A:SimpleRaidChoices()
    self:InitStorage();local choices={{"Custom Raid","custom"}};local b=self:AssignmentBoard()
    local names={};for name in pairs(NauseRaidToolsDB.assignmentTemplates or {}) do names[#names+1]=name end;table.sort(names)
    for _,name in ipairs(names) do choices[#choices+1]={name,"plan:"..name} end
    names={};for name,p in pairs(NauseRaidToolsDB.profiles or {}) do if p.raidAssignmentPlan or p.raidAssignments then names[#names+1]=name end end;table.sort(names)
    for _,name in ipairs(names) do choices[#choices+1]={name.." (raid profile)","profile:"..name} end
    if b and (#b.rows>0 or #b.encounters>0 or b.raidName~="Custom raid") then choices[#choices+1]={"Current Raid: "..b.raidName,"current"} end
    return choices
end
function A:AdoptSharedAssignmentTest()
    local u=self.ui;if not u then return end
    if u.assignments.practice then u.assignments.practice=false;u.assignments.viewEncounter=nil end
    if u.myAssignments.practice then u.myAssignments.practice=false;u.myAssignments.section="raid" end
end
function A:OpenAssignmentTest()
    if not self.Client:InGroup() then return self:OpenSimpleAssignmentsBoard(true) end
    if self.demo then self:Print("End loot testing before starting an assignment test.");return false end
    self:RefreshRoster();local b=self:AssignmentBoard()
    if self:AssignmentLeader()~=self.me then
        self:RefreshAssignments(true)
        if b and b.test then return self:OpenSimpleAssignmentsBoard(false) end
        self:Print("The group leader must start Test Raid. Their test assignments will then appear in My Assignments.");return false
    end
    if b and b.test then self:PublishAssignments();return self:OpenSimpleAssignmentsBoard(false) end
    if self.Client:Combat() then self:Print("Start the assignment test after combat.");return false end
    if not b then return false end
    self.assignmentTestRestore=self:AssignmentPlan(b)
    local plan=self:AssignmentPlan(self:CreateSimpleAssignmentTest())
    plan.test=true
    -- Shared testing uses actual group members, never fictional practice recipients.
    for _,row in ipairs(plan.rows) do
        for _,field in ipairs({"player","backup"}) do
            local name=row[field]
            local cell={kind=row.kind,buff=row.buff,debuff=row.debuff,encounter=row.encounter}
            if name~="" and (not self.roster[name] or not self:AssignmentPlayerEligible(name,cell,false)) then row[field]="" end
        end
        if row.targetPlayer~="" and not self.roster[row.targetPlayer] then row.targetPlayer="" end
    end
    plan=self:CleanAssignmentPlan(plan)
    if not plan then self.assignmentTestRestore=nil;return false end
    plan.owner=self.me;plan.epoch=self:NextAssignmentEpoch(b.epoch);plan.revision=0
    self.assignmentBoard=plan;self.assignmentOwner=self.me;self.assignmentSyncAt={}
    self:PublishAssignments();return self:OpenSimpleAssignmentsBoard(false)
end
function A:EndAssignmentTest()
    local b=self:AssignmentBoard()
    if not b or not b.test or b.owner~=self.me or self:AssignmentLeader()~=self.me or self.Client:Combat() then return false end
    local cache=(NauseRaidToolsDB.assignmentSessionCache or {})[self.me]
    local saved=cache and self.assignmentGroupKey and cache.group==self.assignmentGroupKey and cache.plan
    local plan=self:CleanAssignmentPlan(self.assignmentTestRestore or saved or {rows={}})
    if not plan then return false end
    plan.test=false;plan.owner=self.me;plan.epoch=self:NextAssignmentEpoch(b.epoch);plan.revision=0
    self.assignmentBoard=plan;self.assignmentTestRestore=nil;self:StoreAssignmentPlan(plan);self:PublishAssignments();self:RenderAssignments();self:QueueBuffReminderRefresh();return true
end
function A:OpenSimpleAssignmentsBoard(practice)
    self:BuildUI()
    local u=self.ui;local f=u.assignments;f.practice=practice==true;f.viewEncounter=nil
    if f.practice then self:CreateSimpleAssignmentTest() end
    u.assignmentLauncher:Hide();u.assignmentChooser:Hide();u.assignmentNameDialog:Hide();u.assignmentAdvanced:Hide();self:CloseSettingsDropdown()
    f:Show();self:RenderAssignments();self:FocusWindow(f);self:QueueBuffReminderRefresh();return true
end
function A:OpenChosenAssignmentRaid()
    local choice=self.ui.assignmentChooser.choice
    if choice=="custom" then
        if self.Client:Combat() then return false end
        local chooser=self.ui.assignmentChooser
        local dialog=self.ui.assignmentNameDialog
        dialog.mode="new";dialog.name:SetText(chooser.customName:GetText())
        self:AcceptAssignmentName(chooser)
        return
    end
    if choice=="current" then return self:OpenSimpleAssignmentsBoard(false) end
    if not choice or not self:CanEditAssignments() or self:AssignmentLeader()~=self.me then return false end
    if not self:ConfirmAssignmentAction("load",choice:match("^[^:]+:(.*)$"),choice) then return false end
    self.confirmationContext.data.openBoard=true;self.ui.confirmation.nrtDialogOwner=self.ui.assignmentChooser;return true
end
function A:SaveSimpleAssignmentRaid(name)
    local f=self.ui and self.ui.assignments;if not f or f.practice then return false end
    local b=self:AssignmentBoard();if b and b.test then return false end;name=name or (b and b.raidName)
    if not clean(name,40,false) or name:lower()=="test raid" then return false end
    local templates=NauseRaidToolsDB.assignmentTemplates or {};local count=0;for _ in pairs(templates) do count=count+1 end
    if count>=20 and not templates[name] then self:Print("Twenty raids are already saved. Delete an old saved raid from Edit Raid first.");return false end
    if name~=b.raidName and not self:EditAssignment("raidName",{name=name}) then return false end
    return self:SaveAssignmentTemplate(name)
end
function A:AnnounceSimpleAssignments()
    local f=self.ui.assignments
    return self:OpenAssignmentAnnouncement(self:SimpleAssignmentScope(),f.panel=="tanks" and f.healingView=="groups" and "groups" or f.panel,f.practice,f)
end
function A:OpenAssignmentAnnouncement(scope,panel,practice,owner)
    if self.demo then return false end
    local board=practice and self.assignmentPracticeBoard or self:AssignmentBoard()
    if not board or (not practice and not self:CanEditAssignments()) then return false end
    local d=self.ui and self.ui.assignmentAnnouncement
    if not d then self:BuildUI();d=self.ui.assignmentAnnouncement end
    d.board=board;d.scope=scope or board.activeEncounter;d.panel=panel or "all";d.practice=practice==true
    d.mode="section";d.nrtDialogOwner=owner or self.ui.assignments
    self:CloseSettingsDropdown();self:RefreshAssignmentAnnouncement();d:Show();self:FocusWindow(d);return true
end
function A:RefreshAssignmentAnnouncement()
    local d=self.ui.assignmentAnnouncement;local board=d.board
    d.epoch=board.epoch;d.revision=board.revision;d.owner=board.owner
    d.lines=self:AssignmentAnnouncementLines(board,d.scope,d.panel,d.mode)
    local labels={section="Selected Section",changes="Boss Changes Only",reminder="Assignment Reminder"}
    local panels={buffs="Buffs",debuffs="Debuffs",tanks="Tanks & Healers",groups="Group Healing",kicks="Kicks",cc="CC & Tranqs",cleanup="Dispels & Decurse",all="Assignments"}
    d.choice:SetText(labels[d.mode])
    d.context:SetText(self:AssignmentEncounterName(d.scope,board).." | "..(d.mode=="section" and panels[d.panel] or labels[d.mode]))
    local localOnly=d.practice or board.test
    d.summary:SetText(#d.lines.." chat message"..(#d.lines==1 and "" or "s").." | "..(localOnly and "Local preview only - nothing is sent to the group." or (self.Client:InRaid() and "Posts to Raid chat." or "Posts to Party chat.")))
    d.body:SetText(#d.lines>0 and table.concat(d.lines,"\n\n") or (d.mode=="changes" and d.scope=="raid" and "Choose a boss to preview its changes from raid defaults." or "No assigned duties to post in this selection."))
    local measured=d.body:GetStringHeight()
    d.content:SetHeight(type(measured)=="number" and math.max(1,measured+20) or math.max(1,#d.lines*42))
    d.scroll:SetVerticalScroll(0);self:RefreshScrollChrome(d.scroll)
    d.post:SetText(localOnly and "Preview Locally" or "Post to "..(self.Client:InRaid() and "Raid" or "Party"))
    d.post:SetEnabled(#d.lines>0);d.error:SetText("")
end
function A:PostAssignmentAnnouncement()
    local d=self.ui and self.ui.assignmentAnnouncement
    if not d or not d:IsShown() or not d.lines or #d.lines==0 then return false end
    local board=d.practice and self.assignmentPracticeBoard or self:AssignmentBoard()
    if board~=d.board or not board or board.epoch~=d.epoch or board.revision~=d.revision or board.owner~=d.owner then
        d.post:SetEnabled(false);d.error:SetText("Assignments changed. Close and reopen the preview before posting.");return false
    end
    if not d.practice and (self.demo or not self:CanEditAssignments() or not self.Client:InGroup()) then
        d.error:SetText("Only an authorised leader in a group can post assignments.");return false
    end
    if d.practice or board.test then
        for _,line in ipairs(d.lines) do self:Print((line:gsub("^%[Nause%] ",""))) end
    else
        local channel=self.Client:InRaid() and "RAID" or "PARTY"
        for _,line in ipairs(d.lines) do self.Client:Call("C_ChatInfo.SendChatMessage",self:PlainAnnouncementText(line),channel) end
    end
    d:Hide();return true
end

-- Resolve healer links against the effective boss plan, never the stale default.
function A:PersonalAssignmentTank(row,scope,board,effective)
    if row.kind~="healer" or row.role~="tank" then return end
    effective=effective or self:EffectiveAssignments(scope,board)
    local linked
    for _,candidate in ipairs(board.rows) do if candidate.id==row.link then linked=candidate;break end end
    if linked then
        for _,candidate in ipairs(effective) do
            if self:AssignmentSlotKey(candidate)==self:AssignmentSlotKey(linked) then return candidate.player end
        end
        return ""
    end
    if row.marker~=0 then
        for _,candidate in ipairs(effective) do if candidate.kind=="tank" and candidate.marker==row.marker then return candidate.player end end
        return ""
    end
    return row.target~="" and row.target or ""
end
function A:PersonalAssignmentName(name,practice)
    local label=self:FullDisplayName(name)
    local color=self:AssignmentPlayerColor(name,practice)
    if color then return string.format("|cff%02x%02x%02x%s|r",math.floor(color.r*255+.5),math.floor(color.g*255+.5),math.floor(color.b*255+.5),label) end
    return label
end
function A:PersonalAssignmentLabel(entry,board,practice)
    local row=entry.row
    local target=self:AssignmentTarget(row,entry.scope,board)
    local label=row.kind=="interrupt" and row.marker~=0 and self:AssignmentJobLabel(row,entry.scope,board) or (row.marker~=0 and self.assignmentRoles[row.role] or self:AssignmentJobLabel(row))
    if row.kickOrder or row.kind=="tranq" then label=self:AssignmentJobLabel(row).." / "..target
    elseif row.kind=="healer" and row.role=="tank" then
        local tank=self:PersonalAssignmentTank(row,entry.scope,board)
        label="Heal "..(tank and tank~="" and self:PersonalAssignmentName(tank,practice) or "Unassigned Tank")
    elseif row.kind=="buff" or ((row.kind=="dispel" or row.kind=="decurse") and row.marker==0) then
        label=row.targetPlayer and row.targetPlayer~="" and self:PersonalAssignmentName(row.targetPlayer,practice) or target
        if row.kind=="buff" and self:AssignmentBuffClass(row.target) then label=self:AssignmentJobLabel(row).." - "..label end
    elseif row.kind=="healer" and row.role=="group" then label="Heal "..target
    elseif row.marker==0 and target~="" and row.kind~="debuff" then label=label.." - "..target end
    local covering=not practice and entry.backup and board==self.assignmentBackupBoard and entry.scope==board.activeEncounter
        and self.assignmentBackupRows and self.assignmentBackupRows[row.id]
    return (covering and "Covering: " or (entry.backup and "Backup: " or ""))..label
end

-- Each boss shows effective duties: raid defaults plus its own overrides.
function A:PersonalAssignmentEntries(board,player,section)
    if not board then return {} end
    player=player or self.me;local entries={};local scopes={{id="raid",name="Raid-Wide Assignments"}}
    for _,enc in ipairs(board.encounters) do scopes[#scopes+1]=enc end
    for _,scope in ipairs(scopes) do
        local jobs={};local replaced={}
        local effective=self:EffectiveAssignments(scope.id,board)
        local overview=not section or section=="all"
        local defaults=self:EffectiveAssignments("raid",board);local defaultsByKey={};local effectiveByKey={}
        for _,row in ipairs(defaults) do defaultsByKey[self:AssignmentSlotKey(row)]=row end
        for _,row in ipairs(effective) do effectiveByKey[self:AssignmentSlotKey(row)]=row end
        local selected=not section or section=="all" or section==scope.id
        for _,row in ipairs(effective) do
            if selected and (scope.id=="raid" or row.kind~="buff") and (row.player==player or row.backup==player) then
                local original=defaultsByKey[self:AssignmentSlotKey(row)]
                local changed=not original or row.encounter~="raid" or self:PersonalAssignmentLabel({row=row,scope=scope.id,backup=row.backup==player},board)~=self:PersonalAssignmentLabel({row=original,scope="raid",backup=original.backup==player},board)
                if not overview or scope.id=="raid" or changed then jobs[#jobs+1]=row end
            end
        end
        if overview and scope.id~="raid" then
            for _,original in ipairs(defaults) do
                local current=effectiveByKey[self:AssignmentSlotKey(original)]
                if original.kind~="buff" and (original.player==player or original.backup==player) and (not current or (current.player~=player and current.backup~=player)) then replaced[#replaced+1]=original end
            end
        end
        if #jobs>0 or #replaced>0 then
            entries[#entries+1]={heading=scope.name,scope=scope.id}
            local healGroups={}
            for _,row in ipairs(jobs) do
                local tank=self:PersonalAssignmentTank(row,scope.id,board,effective)
                local key=tank and tank~="" and row.marker~=0 and table.concat({tank,tostring(row.backup==player),row.player,row.backup,row.note,tostring(row.encounter~="raid")},"|")
                local entry=key and healGroups[key]
                if not entry then
                    entry={row=row,scope=scope.id,backup=row.backup==player,markers={}}
                    entries[#entries+1]=entry
                    if key then healGroups[key]=entry end
                end
                if row.marker~=0 then
                    local seen=false;for _,marker in ipairs(entry.markers) do if marker==row.marker then seen=true end end
                    if not seen then entry.markers[#entry.markers+1]=row.marker end
                end
            end
            for _,row in ipairs(replaced) do entries[#entries+1]={row=row,scope=scope.id,backup=row.backup==player,markers=row.marker~=0 and {row.marker} or {},ended=true} end
        end
    end
    return entries
end
function A:ShowMyAssignments(practice)
    self:BuildUI()
    local main=self.ui.assignments;local f=self.ui.myAssignments
    if practice==nil then practice=main:IsShown() and main.practice==true end
    f.practice=practice==true
    if not f.practice then self:RefreshAssignments(true) end
    self.ui.assignmentChooser:Hide()
    f.section="raid";self:CloseSettingsDropdown();f.scroll:SetVerticalScroll(0)
    local layouts=self:WindowLayoutStore()
    if layouts.myAssignmentsCompactVersion~=1 then
        self:ResizeReadableWindow(f,400,280);layouts.myAssignmentsCompactVersion=1
    end
    main:Hide();f:Show();self:RenderMyAssignments();self:FitMyAssignments()
    self:SaveWindowLayout(f,"NauseRaidToolsMyAssignments");self:FocusWindow(f);self:QueueBuffReminderRefresh()
end
function A:PersonalAssignmentChoices(board)
    local choices={{"All Assignments","all"},{"Raid-Wide Assignments","raid"}}
    for _,enc in ipairs(board and board.encounters or {}) do choices[#choices+1]={enc.name,enc.id} end
    return choices
end
function A:FitMyAssignments()
    local f=self.ui.myAssignments
    self:ResizeReadableWindow(f,f:GetWidth(),math.max(200,math.min(340,f.content:GetHeight()+120)))
end
function A:RenderMyAssignments()
    local f=self.ui and self.ui.myAssignments;if not f or not f:IsShown() then return end
    local b=f.practice and self.assignmentPracticeBoard or (self.Client:InGroup() and self:AssignmentBoard() or nil)
    local selected
    for _,choice in ipairs(self:PersonalAssignmentChoices(b)) do if choice[2]==f.section then selected=choice[1] end end
    if not selected then f.section="all";selected="All Assignments" end
    f.sectionMenu:SetText(selected)
    local pull=self.ui.prePullCheck
    if pull and pull:IsShown() and pull.fromMyAssignments and pull.scope~=self:PersonalPrePullScope(b) then self:RefreshPrePullCheck() end
    local entries=self:PersonalAssignmentEntries(b,nil,f.section);f.entries=entries
    local width=f:GetWidth();local contentWidth=width-48
    f.title:SetWidth(width-100)
    f.settings:ClearAllPoints();f.settings:SetPoint("TOPLEFT",width-96,-38)
    local showPrePull=not f.practice and self:CanViewPrePullCheck()
    f.prePull:SetShown(showPrePull)
    f.prePull:ClearAllPoints();f.prePull:SetPoint("TOPLEFT",width-186,-38)
    local context=width>=300 and (f.practice and "LOCAL TEST | " or (b and b.test and "GROUP TEST | " or "")) or ""
    f.summary:SetWidth(width-(showPrePull and 205 or 126));f.summary:SetText(context..(b and b.raidName or (self.Client:InGroup() and "Waiting for raid assignments" or "No active raid")))
    f.scroll:SetSize(contentWidth,math.max(40,f:GetHeight()-120));f.content:SetWidth(contentWidth)
    f.sectionMenu:SetWidth(width-28)
    local y=0
    for index,entry in ipairs(entries) do
        local visual=f.rows[index] or f.createRow(index);local row=entry.row
        if not row and y>0 then y=y+6 end
        if row then self:StyleLootCard(visual,visual:IsMouseOver())
        else
            visual:SetBackdropColor(0,0,0,0)
            visual:SetBackdropBorderColor(0,0,0,0)
        end
        visual.label:SetFont(STANDARD_TEXT_FONT,row and 11 or 14,row and "" or "OUTLINE")
        visual:Show();visual:ClearAllPoints();visual:SetPoint("TOPLEFT",0,-y);visual:SetWidth(contentWidth)
        visual.icon:SetShown(row~=nil)
        visual.label:ClearAllPoints();visual.label:SetPoint("TOPLEFT",row and 36 or 8,-5);visual.label:SetWidth(row and contentWidth-42 or contentWidth-16)
        visual.detail:SetWidth(contentWidth-44);visual.detail:Hide()
        visual.override:SetShown(row~=nil and row.encounter~="raid")
        visual.override:ClearAllPoints();visual.override:SetPoint("TOPLEFT",36,-31)
        local rowHeight=row and 36 or 28
        if row then
            local def=self.assignmentBuffDefinitions[row.buff] or self.assignmentDebuffDefinitions[row.debuff] or self.assignmentCleanupDefinitions[row.kind]
            if row.kind=="healer" and row.role=="group" then def={label="Group Healing",icon="Interface/Icons/Spell_Holy_Heal"} end
            visual.icon:SetTexture(row.marker~=0 and ("Interface/TargetingFrame/UI-RaidTargetingIcon_"..row.marker) or (def and def.icon or "Interface/Icons/INV_Misc_Note_01"))
            local markers=entry.markers or {};local extra=math.max(0,#markers-1)
            local stackMarkers=contentWidth-42-extra*24<140
            local markerColumns=math.max(1,math.floor((contentWidth-16)/24))
            local markerRows=math.max(1,math.ceil(#markers/markerColumns))
            local labelX=stackMarkers and 8 or 36+extra*24
            local labelTop=stackMarkers and 6+markerRows*24 or 5
            local detailTop=stackMarkers and labelTop+28 or 31
            visual.markerIcons=visual.markerIcons or {}
            for i=1,extra do
                local icon=visual.markerIcons[i]
                if not icon then icon=visual:CreateTexture(nil,"ARTWORK");visual.markerIcons[i]=icon;icon:SetSize(20,20) end
                icon:ClearAllPoints();icon:SetPoint("TOPLEFT",8+(stackMarkers and i%markerColumns or i)*24,-5-(stackMarkers and math.floor(i/markerColumns)*24 or 0))
                icon:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_"..markers[i+1]);icon:Show()
            end
            for i=extra+1,#visual.markerIcons do visual.markerIcons[i]:Hide() end
            visual.label:SetPoint("TOPLEFT",labelX,-labelTop);visual.label:SetWidth(contentWidth-labelX-6)
            visual.label:SetText((entry.ended and "Reassigned: " or "")..self:PersonalAssignmentLabel(entry,b,f.practice));visual.label:SetTextColor(entry.ended and .60 or .94,entry.ended and .63 or .94,entry.ended and .68 or .94)
            visual.label:SetHeight(24)
            if self.UITextSize and self:UITextSize()=="Large" then
                local measured=visual.label:GetStringHeight()
                if type(measured)=="number" and measured>24 and measured<100 then
                    visual.label:SetHeight(math.ceil(measured));detailTop=math.max(detailTop,labelTop+math.ceil(measured)+2)
                    rowHeight=math.max(rowHeight,labelTop+math.ceil(measured)+5)
                end
            end
            visual.tooltip=self:AssignmentJobLabel(row,entry.scope,b)
            if def then visual.tooltip=def.label end
            local detail=""
            local other=entry.backup and row.player or row.backup
            if other~="" then detail=detail..(detail~="" and " | " or "")..(entry.backup and "Primary: " or "Backup: ")..self:FullDisplayName(other) end
            if row.note~="" then detail=detail..(detail~="" and " | " or "")..row.note end
            if entry.ended then detail="Your raid-wide duty is replaced for this boss." end
            visual.detail:SetText(detail);visual.detail:SetShown(detail~="")
            visual.override:ClearAllPoints();visual.override:SetPoint("TOPLEFT",36,-detailTop)
            if row.encounter~="raid" then
                visual.override:SetText("Override");visual.detail:ClearAllPoints();visual.detail:SetPoint("TOPLEFT",36,-detailTop-15)
                rowHeight=detail~="" and detailTop+45 or detailTop+17
            else
                visual.detail:ClearAllPoints();visual.detail:SetPoint("TOPLEFT",36,-detailTop)
                if detail~="" then rowHeight=detailTop+31 else rowHeight=math.max(rowHeight,stackMarkers and labelTop+33 or 36) end
            end
        else
            visual.tooltip=nil
            for _,icon in ipairs(visual.markerIcons or {}) do icon:Hide() end
            visual.label:SetText(entry.heading);visual.label:SetTextColor(.94,.78,.34)
            visual.label:SetHeight(22)
            if self.UITextSize and self:UITextSize()=="Large" then
                local measured=visual.label:GetStringHeight()
                if type(measured)=="number" and measured>22 and measured<100 then visual.label:SetHeight(math.ceil(measured));rowHeight=math.max(rowHeight,math.ceil(measured)+10) end
            end
        end
        visual:SetHeight(rowHeight);y=y+rowHeight+2
    end
    for index=#entries+1,#f.rows do f.rows[index]:Hide() end
    f.content:SetHeight(math.max(1,y));f.empty:SetShown(#entries==0)
    f.empty:SetWidth(contentWidth-16)
    f.empty:SetText(b and "You have no assignments in this section." or (self.Client:InGroup() and "Waiting for the group leader's raid plan..." or "No active raid assignments."))
    self:RefreshScrollChrome(f.scroll)
end

function A:BuildAssignmentsUI(u,window,text,button,edit)
    -- Keep older, non-marker jobs accessible without making them the opening screen.
    self:BuildAdvancedAssignmentsUI(u,window,text,button,edit)
    local f=window("NauseRaidToolsAssignmentBoard","Nause Raid Tools | Assignments",900,600)
    u.assignments=f;f.panel="tanks";f.practice=false;f.memberControls={}
    local function dropdown(parent,label,x,y,width,choices,action,menuWidth)
        local control=button(parent,label,x,y,width,function() end)
        A:BindSettingsDropdown(control,choices,action,button,menuWidth);return control
    end
    local announcement=window("NauseRaidToolsAssignmentAnnouncement","Post Assignments",680,500,true)
    u.assignmentAnnouncement=announcement
    announcement.choice=dropdown(announcement,"Selected Section",20,-50,640,function()
        return {{"Selected Section","section"},{"Boss Changes Only","changes"},{"Assignment Reminder","reminder"}}
    end,function(mode) announcement.mode=mode;A:RefreshAssignmentAnnouncement() end)
    announcement.context=text(announcement,"",12,20,-88,640);announcement.context:SetHeight(30)
    announcement.summary=text(announcement,"",11,20,-121,640);announcement.summary:SetHeight(36)
    announcement.scroll=self:CreateScrollFrame(announcement);announcement.scroll:SetPoint("TOPLEFT",20,-162);announcement.scroll:SetSize(624,242)
    announcement.content=CreateFrame("Frame",nil,announcement.scroll);announcement.content:SetSize(620,1);announcement.scroll:SetScrollChild(announcement.content)
    announcement.body=text(announcement.content,"",12,8,-8,600);announcement.body:SetWordWrap(true);announcement.body:SetNonSpaceWrap(true)
    announcement.error=text(announcement,"",11,20,-413,640);announcement.error:SetHeight(32);announcement.error:SetTextColor(1,.45,.3)
    announcement.post=button(announcement,"Post",20,-458,305,function() A:PostAssignmentAnnouncement() end)
    button(announcement,"Cancel",355,-458,305,function() announcement:Hide() end)
    announcement:SetScript("OnHide",function() A:CloseSettingsDropdown() end)
    u.assignmentAdvanced:HookScript("OnHide",function() if announcement.nrtDialogOwner==u.assignmentAdvanced then announcement:Hide() end end)
    local personal=window("NauseRaidToolsMyAssignments","My Assignments",400,280,false,false);u.myAssignments=personal
    personal.summary=text(personal,"",11,14,-43,274);personal.summary:SetHeight(16);personal.summary:SetMaxLines(1)
    personal.settings=button(personal,"Assignments",304,-38,82,function()
        A:CloseSettingsDropdown();A:OpenSimpleAssignmentsBoard(personal.practice)
        local board=A:SimpleAssignmentBoard();local scope=personal.section
        local valid=scope=="raid"
        for _,enc in ipairs(board and board.encounters or {}) do if enc.id==scope then valid=true end end
        if valid then A.ui.assignments.viewEncounter=scope;A:RenderAssignments() end
    end)
    personal.settings:SetHeight(22)
    personal.prePull=button(personal,"Pre-Pull",214,-38,82,function() A:ShowPrePullCheck(true) end)
    personal.prePull:SetHeight(22)
    personal.sectionMenu=dropdown(personal,"Raid-Wide Assignments",14,-65,372,function()
        local b=personal.practice and A.assignmentPracticeBoard or A:AssignmentBoard()
        return A:PersonalAssignmentChoices(b)
    end,function(section)
        personal.section=section;personal.scroll:SetVerticalScroll(0);A:RenderMyAssignments();A:FitMyAssignments()
    end,372)
    personal.scroll=self:CreateScrollFrame(personal);personal.scroll:SetPoint("TOPLEFT",14,-94);personal.scroll:SetSize(352,138)
    personal.content=CreateFrame("Frame",nil,personal.scroll);personal.content:SetSize(432,1);personal.scroll:SetScrollChild(personal.content)
    personal.rows={};personal.createRow=function(index)
        local row=CreateFrame("Frame",nil,personal.content,"BackdropTemplate")
        row:SetSize(432,74);A:StylePanel(row)
        row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(20,20);row.icon:SetPoint("TOPLEFT",8,-5)
        row.label=text(row,"",11,36,-5,308);row.label:SetHeight(24);row.label:SetMaxLines(2);row.label:SetWordWrap(true)
        row.override=text(row,"Override",10,36,-31,90);row.override:SetHeight(14);row.override:SetTextColor(.67,.7,.75)
        row.detail=text(row,"",11,36,-31,308);row.detail:SetHeight(28);row.detail:SetMaxLines(2);row.detail:SetWordWrap(true);row.detail:SetTextColor(.75,.77,.8)
        row:EnableMouse(true)
        row:SetScript("OnEnter",function()
            if not row.tooltip then return end
            A:StyleLootCard(row,true)
            GameTooltip:SetOwner(row,"ANCHOR_RIGHT");GameTooltip:AddLine(row.tooltip,1,.82,.3,true);GameTooltip:Show()
        end)
        local function hideTooltip()
            if GameTooltip:GetOwner()==row then GameTooltip:Hide() end
        end
        row:SetScript("OnLeave",function()
            if row.tooltip then A:StyleLootCard(row,false) end
            hideTooltip()
        end)
        row:SetScript("OnHide",hideTooltip)
        row:EnableMouseWheel(true);row:SetScript("OnMouseWheel",function(_,delta) personal.scroll:GetScript("OnMouseWheel")(personal.scroll,delta) end)
        personal.rows[index]=row;return row
    end
    personal.empty=text(personal.content,"",12,8,-10,416);personal.empty:SetHeight(52)
    local launcher=window("NauseRaidToolsAssignmentLauncher","Assignments",500,190,true)
    u.assignmentLauncher=launcher
    launcher.new=button(launcher,"New Raid",20,-46,460,function() launcher:Hide();A:ShowAssignmentRaidPicker() end)
    launcher.import=button(launcher,"Import Raid Setup",20,-88,460,function() launcher:Hide();A:ShowAssignmentRosterSetup() end)
    button(launcher,"Test Raid",20,-130,460,function()
        if A:OpenAssignmentTest() then launcher:Hide() end
    end)
    local chooser=window("NauseRaidToolsAssignmentChooser","Choose Raid",560,250,true)
    u.assignmentChooser=chooser
    chooser.raid=dropdown(chooser,"Choose Raid",20,-51,520,function() return A:SimpleRaidChoices() end,function(choice)
        chooser.choice=choice;A:RenderAssignments()
    end)
    chooser.customLabel=text(chooser,"Raid name",11,20,-90,520)
    chooser.customName=edit(chooser,20,-109,520,"")
    chooser.customName:SetMaxLetters(40)
    chooser.help=text(chooser,"",11,20,-145,520);chooser.help:SetHeight(36);chooser.help:SetWordWrap(true)
    chooser.open=button(chooser,"Open Assignments",280,-197,260,function() A:OpenChosenAssignmentRaid() end)
    self:StyleActionButton(chooser.open,"primary")
    button(chooser,"Back",20,-197,110,function()
        chooser:Hide()
        if chooser.fromRoster then A:ShowAssignmentRosterSetup(true) else A:ShowAssignments() end
    end)
    u.buildAssignmentRosterSetup=function() self:BuildAssignmentRosterSetup(u,window,text,button,edit) end
    u.buildWebsiteAssignmentsImport=function() self:BuildWebsiteAssignmentsImport(u,window,text,button) end
    local nameDialog=window("NauseRaidToolsAssignmentName","New Raid",520,220,true)
    u.assignmentNameDialog=nameDialog
    nameDialog.name=edit(nameDialog,20,-86,480,"Raid name");nameDialog.name:SetMaxLetters(40)
    nameDialog.help=text(nameDialog,"",11,20,-121,480);nameDialog.help:SetHeight(36)
    nameDialog.confirm=button(nameDialog,"Create Raid",20,-173,230,function() A:AcceptAssignmentName() end)
    button(nameDialog,"Cancel",270,-173,230,function() nameDialog:Hide() end)
    local management=window("NauseRaidToolsAssignmentEditRaid","Edit Raid",520,290,true);u.assignmentEditRaid=management
    management.name=edit(management,20,-82,480,"Encounter name")
    management.help=text(management,"Add your own encounter names. No boss mechanics are assumed.",11,20,-116,480);management.help:SetHeight(32)
    management.add=button(management,"Add Encounter",20,-163,150,function() A:SimpleEncounterAction("encounterAdd",management.name:GetText()) end)
    management.rename=button(management,"Rename Current",185,-163,150,function() A:SimpleEncounterAction("encounterRename",management.name:GetText()) end)
    management.remove=button(management,"Remove Current",350,-163,150,function() A:SimpleEncounterAction("encounterRemove") end)
    management.saveAs=button(management,"Save Raid As...",20,-225,150,function() A:ShowAssignmentNameDialog("save") end)
    management.deleteSaved=button(management,"Delete Saved Raid",185,-225,150,function()
        local b=A:SimpleAssignmentBoard()
        if not f.practice and b and A:ConfirmAssignmentAction("delete",b.raidName) then u.confirmation.nrtDialogOwner=management end
    end)
    button(management,"Done",350,-225,150,function() management:Hide() end)
    f.encounter=dropdown(f,"Raid-Wide Assignments",20,-53,300,function()
        local b=A:SimpleAssignmentBoard();local c={{"Raid-Wide Assignments","raid"}}
        for _,v in ipairs(b and b.encounters or {}) do c[#c+1]={v.name,v.id} end;return c
    end,function(scope)
        local b=A:SimpleAssignmentBoard();if not b then return end
        if A:CanEditSimpleAssignments() then
            if f.practice then b.activeEncounter=scope;b.revision=b.revision+1 else A:EditAssignment("activate",nil,scope) end
            f.viewEncounter=nil
        else f.viewEncounter=scope end
        f.scroll:SetVerticalScroll(0);A:RenderAssignments()
    end)
    f.editRaid=button(f,"Edit Raid",330,-53,130,function()
        management.name:SetText("");management.rename:SetEnabled(A:SimpleAssignmentScope()~="raid");management.remove:SetEnabled(A:SimpleAssignmentScope()~="raid")
        management.saveAs:SetEnabled(not f.practice and not (A:SimpleAssignmentBoard() or {}).test and A:AssignmentLeader()==A.me)
        local b=A:SimpleAssignmentBoard();management.deleteSaved:SetEnabled(not f.practice and A:AssignmentLeader()==A.me and b~=nil and (NauseRaidToolsDB.assignmentTemplates or {})[b.raidName]~=nil)
        management:Show();A:FocusWindow(management)
    end)
    button(f,"Change Raid",470,-53,130,function() A:ShowAssignmentRaidPicker() end)
    f.mineButton=button(f,"My Assignments",610,-53,130,function() A:ShowMyAssignments() end)
    button(f,"Refresh",750,-53,130,function() if not f.practice then A:RefreshAssignments(true) else A:RenderAssignments() end end)
    f.summary=text(f,"",11,20,-92,716);f.summary:SetHeight(20)
    f.import=button(f,"Roster",750,-86,130,function() A:ShowAssignmentRoster() end)
    f.importPlan=button(f,"Import Assignments",444,-86,156,function() A:ShowWebsiteAssignmentsImport() end)
    u.buildRaidHelperImport=function() self:BuildRaidHelperImportUI(u,window,text,button,edit) end
    u.buildRaidJobReassignments=function() self:BuildRaidJobReassignments(u,window,text,button) end
    u.buildPrePullCheck=function() self:BuildPrePullCheckUI(u,window,text,button) end
    f.configureKicks=button(f,"Configure Targets",20,-153,170,function() A:ShowKickRotations() end)
    f.assignKicks=button(f,"Auto-Assign...",200,-153,170,function() A:ShowKickRotations(true) end)
    u.buildKickRotations=function() self:BuildKickRotationsUI(u,window,text,button,edit) end
    f.autoFill=button(f,"Auto-Assign",610,-86,130,function() A:ShowAssignmentAutoFill() end)
    u.buildAssignmentAutoFill=function() self:BuildAssignmentAutoFillUI(u,window,text,button) end
    f.tabs={}
    for i,tab in ipairs({{"Buffs","buffs"},{"Debuffs","debuffs"},{"Tanks & Healers","tanks"},{"Kicks","kicks"},{"CC & Tranqs","cc"},{"Dispels & Decurse","cleanup"}}) do
        local key=tab[2];f.tabs[key]=button(f,tab[1],20+(i-1)*215,-120,205,function() f.panel=key;f.scroll:SetVerticalScroll(0);A:RenderAssignments() end)
    end
    f.headings={};for i=1,5 do f.headings[i]=text(f,"",11,20,-161,240);f.headings[i]:SetTextColor(.86,.75,.48) end
    f.scroll=self:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",20,-184);f.scroll:SetSize(842,330)
    f.content=CreateFrame("Frame",nil,f.scroll);f.content:SetSize(838,320);f.scroll:SetScrollChild(f.content)
    f.tables={tanks={},cc={},cleanup={},buffs={},debuffs={},groups={},kicks={}}
    f.healingView="tanks"
    f.tankHealing=button(f,"Tank Healing",20,-153,170,function() f.healingView="tanks";f.scroll:SetVerticalScroll(0);A:RenderAssignments() end)
    f.groupHealing=button(f,"Group Healing",200,-153,170,function() f.healingView="groups";f.scroll:SetVerticalScroll(0);A:RenderAssignments() end)
    local function member(parent,cell,field,x,width)
        local control
        control=dropdown(parent,"Unassigned",x,-7,width,function()
            local b=A:SimpleAssignmentBoard()
            A:CloseBlessingTargetsMenu()
            control.stamp=b and {board=b,epoch=b.epoch,revision=b.revision,scope=A:SimpleAssignmentScope(),practice=f.practice}
            local choices=A:SimpleAssignmentPlayerChoices(field=="backup" and "No Backup" or "Unassigned",cell)
            if cell.kind=="buff" and (cell.buff=="fortitude" or cell.buff=="spirit") then
                local suggested=A:RaidPriestBuffSuggestions(b,f.practice)[cell.buff][field]
                for index=2,#choices do
                    if choices[index][2]==suggested then
                        local choice=table.remove(choices,index)
                        choice[1]=choice[1].." (suggested)"
                        table.insert(choices,2,choice)
                        break
                    end
                end
            end
            local scope=A:SimpleAssignmentScope()
            local assigned=A:SimpleAssignmentOverride(b,scope,cell)
            if scope~="raid" and assigned then table.insert(choices,1,{"Use Raid-Wide Assignment","@inherit"}) end
            return choices
        end,function(name)
            if parent.targets and name=="" then
                if not A:ClearBlessingProvider(parent,field,control.stamp) then A:Print("Assignments changed. Refresh and try again.") end
            elseif parent.targets then
                parent.blessingChoices=parent.blessingChoices or {}
                parent.blessingChoices[field]=name;parent.blessingField=field
                A:RenderAssignments();A:OpenBlessingTargetsMenu(parent)
            elseif name=="@inherit" then A:RestoreSimpleAssignmentDefault(cell,control.stamp)
            else A:SetSimpleAssignmentCell(cell,field,name,control.stamp) end
        end,310)
        control.cell=cell;control.field=field;f.memberControls[#f.memberControls+1]=control;return control
    end
    local function rowBase(index)
        local row=CreateFrame("Frame",nil,f.content);row:SetSize(838,39);A:StyleDataRow(row,index)
        row.icon=row:CreateTexture(nil,"ARTWORK");row.icon:SetSize(26,26);row.icon:SetPoint("TOPLEFT",6,-6)
        row.label=text(row,"",11,40,-12,58);row.controls={};return row
    end
    for _,key in ipairs({"tanks","cc"}) do
        for i,marker in ipairs(self.assignmentMarkers) do
            local row=rowBase(i);row.marker=marker[1];row.label:SetText(marker[2]);row.icon:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_"..marker[1])
            if key=="tanks" then
                row.controls[1]=member(row,{kind="tank",marker=marker[1]},"player",100,238)
                row.controls[2]=member(row,{kind="healer",marker=marker[1],seat=1},"player",347,238)
                row.controls[3]=member(row,{kind="healer",marker=marker[1],seat=2},"player",594,238)
            else
                for column,kind in ipairs({"banish","sheep","tranq"}) do row.controls[column]=member(row,{kind=kind,marker=marker[1]},"player",100+(column-1)*247,238) end
                local tranq=row.controls[3]
                local chooseDefault=tranq:GetScript("OnClick")
                local function chooseTranq()
                    if not tranq:IsEnabled() then return end
                    if A:SimpleAssignmentScope()=="raid" then chooseDefault()
                    else A:OpenTranqRotation(tranq) end
                end
                tranq:SetScript("OnClick",chooseTranq);tranq.dropdownArrow:SetScript("OnClick",chooseTranq)
            end
            f.tables[key][i]=row
        end
    end
    f.buildTranqRotation=function() return self:BuildTranqRotationMenu(f,text,button) end
    f.buildBlessingTargets=function() return self:BuildBlessingTargetsMenu(f,button,text) end
    f.scroll:HookScript("OnVerticalScroll",function(_,offset)
        offset=offset or f.scroll:GetVerticalScroll()
        if offset~=(f.assignmentScrollOffset or 0) then A:CloseBlessingTargetsMenu();A:CloseTranqRotation() end
        f.assignmentScrollOffset=offset
    end)
    local function buffRow(key,class,slot)
        local def=self.assignmentBuffDefinitions[key];local row=rowBase(#f.tables.buffs+1)
        row.buff=key;row.buffClass=class;row.buffSlot=slot
        row.icon:SetTexture(def.icon);row.label:SetWidth(160);row.label:SetText(def.label)
        local cell={kind="buff",buff=key,slot=slot}
        row.controls[1]=member(row,cell,"player",204,190)
        row.controls[2]=member(row,cell,"backup",402,190)
        row.buffStatus=text(row,"",10,602,-12,class and 90 or 223)
        if class then
            local function openTargets() A:OpenBlessingTargetsMenu(row) end
            row.targets=button(row,"Target Classes",696,-7,135,openTargets)
            A:BindSettingsDropdown(row.targets,{},function() end,button,135)
            row.targets:SetScript("OnClick",openTargets)
            row.targets.dropdownArrow:SetScript("OnClick",openTargets)
        end
        f.tables.buffs[#f.tables.buffs+1]=row
    end
    for _,key in ipairs(self.assignmentBuffOrder) do
        if raidBuffLabels[key] then buffRow(key) end
    end
    for _,key in ipairs(self.assignmentBuffOrder) do
        if not raidBuffLabels[key] then buffRow(key,true,2) end
    end
    f.repeatRows={};f.buffAddButtons={};f.kickAddButtons={}
    local function stamp()
        local b=A:SimpleAssignmentBoard()
        return b and {board=b,epoch=b.epoch,revision=b.revision,scope=A:SimpleAssignmentScope(),practice=f.practice}
    end
    local function repeatRow(cell,index)
        local key=cell.kind=="interrupt" and ("kick:"..cell.marker..":"..cell.rotation) or ((cell.buff or "healers")..":"..cell.slot)
        if f.repeatRows[key] then return f.repeatRows[key] end
        local row=rowBase(index);row.repeatCell=cell;row.slot=cell.slot;row.buff=cell.buff
        if cell.kind=="interrupt" then
            row.marker=cell.marker;row.rotation=cell.rotation
            row.icon:SetTexture("Interface/TargetingFrame/UI-RaidTargetingIcon_"..cell.marker);row.icon:SetShown(cell.rotation==1)
            row.label:SetText(cell.rotation==1 and markerNames[cell.marker] or "")
            row.order=text(row,"Kick "..cell.rotation,11,100,-12,90)
            row.controls[1]=member(row,cell,"player",200,562)
            row.remove=button(row,"Remove",770,-7,62,function() A:EditSimpleRepeatRows("boardRemove",cell,row.stamp) end)
            row.remove:SetShown(cell.rotation>2)
            f.repeatRows[key]=row;return row
        end
        local def=cell.kind=="buff" and A.assignmentBuffDefinitions[cell.buff] or {label="Healer",icon="Interface/Icons/Spell_Holy_Heal"}
        row.icon:SetTexture(def.icon);row.label:SetWidth(152)
        row.label:SetText(def.label..(cell.kind=="healer" and (" "..cell.slot) or ""))
        row.controls[1]=member(row,cell,"player",200,220)
        row.controls[2]=member(row,cell,"backup",586,176)
        row.coverage=dropdown(row,"Whole Raid",428,-7,150,function()
            row.coverage.stamp=stamp();return A:AssignmentCoverageChoices()
        end,function(value) A:SetSimpleAssignmentCell(cell,"coverage",value,row.coverage.stamp) end)
        row.coverageCell=cell;row.defaultCoverage=cell.kind=="buff" and "raid" or (groupPairs[cell.slot] or "raid")
        row.remove=button(row,"Remove",770,-7,62,function() A:EditSimpleRepeatRows("boardRemove",cell,row.stamp) end)
        f.repeatRows[key]=row;return row
    end
    for _,entry in ipairs(A.assignmentMarkers) do
        local marker=entry[1]
        f.kickAddButtons[marker]=button(f.content,"Add Player",200,0,140,function()
            A:EditSimpleRepeatRows("boardAdd",{kind="interrupt",marker=marker},f.kickAddButtons[marker].stamp)
        end)
    end
    f.addHealer=button(f.content,"Add Healer",200,0,140,function()
        A:EditSimpleRepeatRows("boardAdd",{kind="healer",role="group"},f.addHealer.stamp)
    end)
    f.syncRepeatRows=function(board,scope,editable)
        for _,row in pairs(f.repeatRows) do row:Hide() end
        f.tables.groups={};f.tables.kicks={}
        local rows=A:RepeatAssignmentRows(board,scope,{kind="healer",role="group"})
        if #rows==0 then rows={{slot=1}} end
        for _,value in ipairs(rows) do
            local row=repeatRow({kind="healer",role="group",marker=0,slot=value.slot},#f.tables.groups+1)
            row.stamp=stamp();f.tables.groups[#f.tables.groups+1]=row
        end
        f.addHealer.stamp=stamp();f.addHealer:SetEnabled(editable and board~=nil and #rows<40 and #A:EffectiveAssignments(scope,board)<120);f.addHealer:Hide()
        for _,entry in ipairs(A.assignmentMarkers) do
            local marker=entry[1];local values=A:RepeatAssignmentRows(board,scope,{kind="interrupt",marker=marker})
            local positions={[1]=true,[2]=true}
            for _,value in ipairs(values) do positions[value.kickOrder or value.rotation or 1]=true end
            local ordered={};for rotation in pairs(positions) do ordered[#ordered+1]=rotation end;table.sort(ordered)
            for position,rotation in ipairs(ordered) do
                local row=repeatRow({kind="interrupt",marker=marker,rotation=rotation},#f.tables.kicks+1)
                row.order:SetText("Kick "..position);row.stamp=stamp();f.tables.kicks[#f.tables.kicks+1]=row
            end
            local add=f.kickAddButtons[marker];add.stamp=stamp();add:SetEnabled(editable and board~=nil and #ordered<40 and #A:EffectiveAssignments(scope,board)<120);add:Hide()
        end
    end
    for i,key in ipairs(self.assignmentDebuffOrder) do
        local def=self.assignmentDebuffDefinitions[key];local row=rowBase(i);row.debuff=key
        row.icon:SetTexture(def.icon);row.label:SetWidth(270);row.label:SetText(def.label)
        row.controls[1]=member(row,{kind="debuff",debuff=key},"player",320,245)
        if not def.judgement then row.controls[2]=member(row,{kind="debuff",debuff=key},"backup",578,254) end
        f.tables.debuffs[i]=row
    end
    for _,kind in ipairs({"dispel","decurse","purge"}) do
        local def=self.assignmentCleanupDefinitions[kind]
        for slot=1,def.enemy and 1 or 4 do
            local index=#f.tables.cleanup+1;local row=rowBase(index);row.kind=kind;row.slot=slot
            row.icon:SetTexture(def.icon);row.label:SetWidth(152);row.label:SetText(def.enemy and def.label or def.label.." "..slot)
            local cell={kind=kind,slot=slot};row.coverageCell=cell;row.defaultCoverage=groupPairs[slot]
            row.controls[1]=member(row,cell,"player",200,220);row.controls[2]=member(row,cell,"backup",646,186)
            if not def.enemy then
                row.coverage=dropdown(row,A:AssignmentCoverageLabel(groupPairs[slot]),428,-7,210,function()
                    local b=A:SimpleAssignmentBoard();row.coverage.stamp=b and {board=b,epoch=b.epoch,revision=b.revision,scope=A:SimpleAssignmentScope(),practice=f.practice}
                    return A:AssignmentCleanupTargetChoices()
                end,function(value)
                    if value:sub(1,7)=="player:" then A:SetSimpleAssignmentCell(cell,"target",value:sub(8),row.coverage.stamp)
                    else A:SetSimpleAssignmentCell(cell,"coverage",value,row.coverage.stamp) end
                end,340)
                row.target=row.coverage
            end
            f.tables.cleanup[index]=row
        end
    end
    f.empty=text(f.content,"No assignments for you in this section.",12,20,-20,790)
    f.hint=text(f,"",11,20,-531,860);f.hint:SetHeight(18)
    f.save=button(f,"Save Raid",20,-558,205,function()
        if (A:SimpleAssignmentBoard() or {}).test then
            if not A:EndAssignmentTest() then A:Print("Only the group leader can end the assignment test, outside combat.") end
            return
        end
        if not A:SaveSimpleAssignmentRaid() then A:ShowAssignmentNameDialog("save") end
    end)
    f.announce=button(f,"Post Assignments...",235,-558,205,function() A:AnnounceSimpleAssignments() end)
    f.other=button(f,"Other Saved Jobs",450,-558,205,function()
        if not f.practice then f:Hide();A:ShowAdvancedAssignments() end
    end)
    f.prePull=button(f,"Pre-Pull Check",542,-558,164,function() A:ShowPrePullCheck() end)
    f.reassign=button(f,"Reassign Assignments",716,-558,164,function() A:ShowRaidJobReassignments() end)
    f.endSession=button(f,"End Assignment Session",716,-558,164,function() A:ConfirmAssignmentAction("endSession") end)
    self:StyleActionButton(f.endSession,"danger")
    f:SetScript("OnHide",function()
        A:CloseSettingsDropdown();if u.assignmentAnnouncement and u.assignmentAnnouncement.nrtDialogOwner==f then u.assignmentAnnouncement:Hide() end
        A:CloseBlessingTargetsMenu();A:CloseTranqRotation()
        if f.practice then A:QueueBuffReminderRefresh() end
    end)
    personal:HookScript("OnHide",function() if personal.practice then A:QueueBuffReminderRefresh() end end)
end
function A:ShowAssignmentNameDialog(mode)
    local u=self.ui;local d=u.assignmentNameDialog;local b=self:SimpleAssignmentBoard()
    d.mode=mode;d.title:SetText(mode=="new" and "New Raid" or "Save Raid As")
    d.name:SetText(mode=="save" and b and b.raidName~="Test Raid" and b.raidName or "")
    d.help:SetText(mode=="new" and "Choose a name for your raid. Save changes to the current raid first if you want to keep them." or "Save this raid and its encounters for next time.")
    d.confirm:SetText(mode=="new" and "Create Raid" or "Save Raid");d:Show();self:FocusWindow(d)
end
function A:AcceptAssignmentName(owner)
    local d=self.ui.assignmentNameDialog;local name=(d.name:GetText() or ""):match("^%s*(.-)%s*$")
    if not clean(name,40,false) or name:lower()=="test raid" then self:Print("Use a raid name of 1–40 characters. Test Raid is reserved for practice.");return false end
    if not self:CanEditAssignments() or self:AssignmentLeader()~=self.me then self:Print("Only the group leader can create or save raids.");return false end
    local b=self:AssignmentBoard()
    if b and b.test then self:Print("End the assignment test before creating or saving a raid.");return false end
    if d.mode=="new" then
        local templates=NauseRaidToolsDB.assignmentTemplates or {}
        if templates[name] then self:Print("That raid is already saved. Choose it from the raid menu.");return false end
        local count=0;for _ in pairs(templates) do count=count+1 end
        if count>=20 then self:Print("Twenty raids are already saved. Delete an old saved raid from Edit Raid first.");return false end
        if #b.rows>0 or #b.encounters>0 then
            if self:ConfirmAssignmentAction("newRaid",name) then
                self.confirmationContext.data.openBoard=true;self.confirmationContext.data.saveNewRaid=true;self.ui.confirmation.nrtDialogOwner=owner or d;return true
            end
            return false
        end
        if not self:EditAssignment("newRaid",{name=name}) or not self:SaveAssignmentTemplate(name) then return false end
        self:OpenSimpleAssignmentsBoard(false);return true
    end
    if name~=b.raidName and (NauseRaidToolsDB.assignmentTemplates or {})[name] then self:Print("That raid already exists. Use a new name or open the saved raid first.");return false end
    if self:SaveSimpleAssignmentRaid(name) then d:Hide();self.ui.assignmentEditRaid:Hide();self:RenderAssignments();return true end
    return false
end
function A:SimpleEncounterAction(op,name)
    local f=self.ui.assignments;local b=self:SimpleAssignmentBoard();local scope=self:SimpleAssignmentScope()
    if not b or not self:CanEditSimpleAssignments() then return false end
    local request={name=name};local ok
    if f.practice then
        local plan=self:EditedAssignmentPlan(b,op,request,scope)
        if plan then plan.owner=b.owner;plan.epoch=b.epoch;plan.revision=b.revision+1;self.assignmentPracticeBoard=plan;ok=true end
    elseif op=="encounterRemove" then
        if self:ConfirmAssignmentAction(op,self:AssignmentEncounterName(scope,b),scope) then self.ui.confirmation.nrtDialogOwner=self.ui.assignmentEditRaid;return true end
    else ok=self:EditAssignment(op,request,scope) end
    if not ok then self:Print("Choose a unique encounter name, or select an encounter to rename or remove.") end
    f.viewEncounter=nil;self:RenderAssignments();return ok==true
end
local function samePlan(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not samePlan(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end;return true
end
function A:RenderAssignments()
    self:RefreshAssignmentBackups(true)
    local u=self.ui;if not u or not u.assignments then return end
    local f=u.assignments;local b=self:SimpleAssignmentBoard();local scope=self:SimpleAssignmentScope();local editable=self:CanEditSimpleAssignments()
    if scope~="raid" and f.panel=="buffs" then f.panel="tanks";f.scroll:SetVerticalScroll(0) end
    if u.assignmentAdvanced:IsShown() then self:RenderAdvancedAssignments() end
    local leader=self:CanEditAssignments() and self:AssignmentLeader()==self.me
    local chooser=u.assignmentChooser
    local label
    for _,choice in ipairs(self:SimpleRaidChoices()) do
        if choice[2]==chooser.choice then label=choice[1];break end
    end
    if not label then chooser.choice=nil end
    chooser.raid:SetText(label or "Choose Raid")
    local custom=chooser.choice=="custom"
    chooser.customLabel:SetShown(custom);chooser.customName:SetShown(custom)
    local canLoad=leader and not self.Client:Combat() and not (b and b.test)
    chooser.open:SetEnabled(chooser.choice=="current" or (chooser.choice~=nil and canLoad))
    chooser.help:SetText(canLoad and (custom and "Enter a name for the new raid." or "") or
        "The group leader can create or load a raid outside combat once any assignment test has ended.")
    u.assignmentLauncher.import:SetEnabled(self:CanImportRaidHelper())
    f.importPlan:SetEnabled(self:CanImportWebsiteAssignments())
    local height=math.max(480,math.min(600,UIParent:GetHeight()-24));f:SetHeight(height);f.scroll:SetHeight(height-270)
    local showPrePull=editable and not f.practice and self.Client:InGroup()
    local footer=showPrePull and {f.save,f.announce,f.other,f.prePull} or {f.save,f.announce,f.other}
    local showReassign=showPrePull and leader and b~=nil and not b.test
    if showReassign then footer[#footer+1]=f.reassign end
    local showEnd=showReassign and not f.practice
    if showEnd then footer[#footer+1]=f.endSession end
    local footerWidth=math.min(205,math.floor((860-(#footer-1)*10)/#footer))
    for index,control in ipairs(footer) do
        control:ClearAllPoints();control:SetPoint("TOPLEFT",20+(index-1)*(footerWidth+10),-height+42)
        control:SetWidth(footerWidth)
    end
    f.prePull:SetShown(showPrePull)
    f.reassign:SetShown(showReassign)
    f.endSession:SetShown(showEnd);f.endSession:SetEnabled(showEnd and not self.Client:Combat() and (#b.rows>0 or #b.encounters>0 or b.raidName~="Custom raid"))
    f.reassign:SetEnabled(showReassign and self:CanReassignRaidJobs() and #self:ReassignOutgoingPlayers(b)>0)
    if u.prePullCheck and u.prePullCheck:IsShown() and not u.prePullCheck.fromMyAssignments and u.prePullCheck.scope~=scope then
        self:RefreshPrePullCheck()
    end
    f.hint:ClearAllPoints();f.hint:SetPoint("TOPLEFT",20,-height+69)
    f.title:SetText("Nause Raid Tools | Assignments - "..(b and b.raidName or "Waiting for raid"))
    f.encounter:SetText(scope=="raid" and "Raid-Wide Assignments" or "Current: "..self:AssignmentEncounterName(scope,b))
    self:RenderMyAssignments()
    f.editRaid:SetEnabled(editable and b~=nil)
    f.import:SetEnabled(true)
    f.save:SetText(b and b.test and "End Test" or "Save Raid")
    self:StyleActionButton(f.save,b and b.test and "danger" or "primary")
    f.save:SetEnabled(leader and not f.practice);f.announce:SetEnabled(f.practice or (editable and self.Client:InGroup() and b~=nil))
    f.announce:SetText("Post Assignments...")
    local status=f.practice and A:TestBannerText().." | Fictional players; changes stay local." or
        (b and b.test and A:TestBannerText().." | Shared test. End Test restores your saved setup.") or
        (not b and "Waiting for the group leader's raid plan..." or (editable and "Choose players from the dropdowns. Save Raid keeps the setup for next time." or "Shared raid assignments - view only."))
    local combatOK,combat=self.Client:Call("InCombatLockdown");if combatOK and combat and not f.practice then status=status.." Updates wait until combat ends." end
    f.summary:SetText(status)
    local showKicks=f.panel=="kicks" and scope~="raid"
    local showAutoFill=(f.panel=="cleanup" and scope~="raid") or (f.panel=="debuffs" and scope=="raid")
    f.importPlan:SetShown(not f.practice);f.summary:SetWidth(f.practice and (showAutoFill and 570 or 716) or 414)
    f.configureKicks:SetShown(showKicks);f.assignKicks:SetShown(showKicks)
    local blessingMenu=f.blessingTargetsMenu
    if blessingMenu and blessingMenu:IsShown() then
        local draft=blessingMenu.draft
        if f.panel~="buffs" or not self:CanEditBulkBlessings() or not draft or draft.board~=b
            or draft.epoch~=b.epoch or draft.revision~=b.revision then self:CloseBlessingTargetsMenu() end
    end
    local tranqMenu=f.tranqRotation
    if tranqMenu and tranqMenu:IsShown() then
        local draft=tranqMenu.draft
        if f.panel~="cc" or not self:CanEditKickRotations() or not draft or draft.board~=b
            or draft.epoch~=b.epoch or draft.revision~=b.revision or draft.scope~=scope then
            self:CloseTranqRotation()
        end
    end
    local canEditBlessingTargets=f.panel=="buffs" and b~=nil and self:CanEditBulkBlessings()
    f.autoFill:SetShown(showAutoFill);f.autoFill:SetEnabled(showAutoFill and self:CanAutoFillAssignments(f.panel,scope))
    local effective=self:EffectiveAssignments(scope,b);local mapped={}
    local groupView=f.panel=="tanks" and f.healingView=="groups"
    local activePanel=groupView and "groups" or f.panel
    local sheetTop=(f.panel=="tanks" or showKicks) and 216 or 184
    f.scroll:ClearAllPoints();f.scroll:SetPoint("TOPLEFT",20,-sheetTop);f.scroll:SetHeight(height-sheetTop-86)
    f.tankHealing:SetShown(f.panel=="tanks");f.groupHealing:SetShown(f.panel=="tanks")
    for _,tab in ipairs({f.tankHealing,f.groupHealing}) do
        local selected=(tab==f.groupHealing)==groupView
        tab:SetBackdropBorderColor(selected and .8 or .26,selected and .64 or .28,selected and .25 or .31,1)
    end
    f.syncRepeatRows(b,scope,editable)
    local tranqCounts={}
    if scope~="raid" then
        for _,job in ipairs(effective) do
            if job.kind=="tranq" then
                mapped[job.id]=true
                if job.player~="" then tranqCounts[job.marker]=(tranqCounts[job.marker] or 0)+1 end
            end
        end
    end
    local canEditTranq=scope~="raid" and self:CanEditKickRotations()
    f.configureKicks:SetEnabled(showKicks and canEditTranq);f.assignKicks:SetEnabled(showKicks and canEditTranq)
    local priestSuggestions=f.panel=="buffs" and self:RaidPriestBuffSuggestions(b,f.practice,effective) or {}
    for panel,rows in pairs(f.tables) do
        local y=0
        for rowIndex,row in ipairs(rows) do
            if row.targets and row.blessingBoard~=b then
                row.blessingBoard=b;row.blessingChoices=nil;row.blessingField=nil
            end
            if row.targets then
                for _,job in ipairs(effective) do if job.kind=="buff" and job.buff==row.buff then mapped[job.id]=true end end
            end
            for _,control in ipairs(row.controls) do
                local cell=control.cell;local value=self:MarkerBoardRow(b,scope,cell.kind,cell.marker,cell.seat,cell.buff or cell.debuff,effective,cell.slot,cell.role,cell.rotation)
                if row.targets then
                    value=self:BlessingDisplayJob(b,row.buff,f.buffClass,effective,row.blessingChoices,row.blessingField)
                end
                local player=value and value[control.field] or ""
                if value then mapped[value.id]=true end
                local eligible,reason,info=self:AssignmentPlayerEligible(player,cell,f.practice)
                local label=player~="" and self:AssignmentPlayerLabel(player,cell,f.practice) or (control.field=="backup" and "No Backup" or "Unassigned")
                if player~="" and not eligible and reason~="Class unavailable" then label=label.." (not eligible)" end
                local bossTranq=cell.kind=="tranq" and scope~="raid"
                if bossTranq then
                    local count=tranqCounts[cell.marker] or 0
                    if count>1 then label=count.." Hunters"
                    elseif count==1 and player=="" then label="1 Hunter"
                    elseif count==0 then label="Set Rotation" end
                end
                local inherited=scope~="raid" and value and value.encounter=="raid"
                control:SetText((scope~="raid" and value and (inherited and "Raid: " or "Boss: ") or "")..label)
                control:SetEnabled(editable and b~=nil and (not bossTranq or canEditTranq))
                control.nrtAssignmentSource=inherited and "Inherited from Raid-Wide Assignments. Change this player to create a boss override." or scope~="raid" and value and "Boss override. Choose Use Raid-Wide Assignment to restore the default for this duty." or "Changes are shared automatically. Save Raid keeps a reusable setup."
                A:SetControlReason(control,not b and "Wait for the leader's raid plan." or "Only the group leader or an authorised assistant can edit assignments; changes wait during combat.")
                if not control.nrtAssignmentHint then
                    control.nrtAssignmentHint=true
                    control:HookScript("OnEnter",function(c) if c:IsEnabled() and GameTooltip then GameTooltip:SetOwner(c,"ANCHOR_RIGHT");GameTooltip:AddLine(c.nrtAssignmentSource,1,.82,.45,true);GameTooltip:Show() end end)
                end
                local color=self:AssignmentPlayerColor(player,f.practice)
                control:GetFontString():SetTextColor(color and color.r or .9,color and color.g or .91,color and color.b or .93)
            end
            if row.coverage then
                local cell=row.coverageCell
                local value=self:MarkerBoardRow(b,scope,cell.kind,cell.marker,cell.seat,cell.buff or cell.debuff,effective,cell.slot,cell.role,cell.rotation);local target=value and value.target or row.defaultCoverage
                row.coverage:SetText(value and value.targetPlayer and value.targetPlayer~="" and self:FullDisplayName(value.targetPlayer) or self:AssignmentCoverageLabel(target))
                row.coverage:SetEnabled(editable and b~=nil)
                local color=value and value.targetPlayer~="" and self:AssignmentPlayerColor(value.targetPlayer,f.practice)
                row.coverage:GetFontString():SetTextColor(color and color.r or .9,color and color.g or .91,color and color.b or .93)
            end
            local show=panel==activePanel and (panel~="debuffs" or scope=="raid" or self:IsAssignmentJudgement(row.debuff))
            if row.targets then row.targets:SetEnabled(show and canEditBlessingTargets) end
            if show and row.buffStatus then
                local job=row.targets and self:BlessingDisplayJob(b,row.buff,f.buffClass,effective,row.blessingChoices,row.blessingField)
                    or self:MarkerBoardRow(b,scope,"buff",nil,nil,row.buff,effective,row.buffSlot)
                local practice=f.practice
                local cell=row.controls[1].cell
                if job and self:BuffProviderAvailable(job.player,practice) and self:AssignmentPlayerEligible(job.player,cell,practice) then
                    row.buffStatus:SetText(row.buffClass and "Assigned" or "Whole Raid")
                elseif job and self:BuffProviderAvailable(job.backup,practice) and self:AssignmentPlayerEligible(job.backup,cell,practice) then row.buffStatus:SetText("Backup available")
                elseif row.buffClass then row.buffStatus:SetText(job and (job.player~="" or job.backup~="") and "Uncovered" or "")
                else
                    local pair=priestSuggestions[row.buff]
                    local suggestion=pair and pair.player
                    if not pair then
                        local choice=self:SuggestRaidBuffProvider(row.buff,practice,job and job.player)
                        suggestion=choice and choice[2]
                    end
                    row.buffStatus:SetText(suggestion and "Suggested: "..self:FullDisplayName(suggestion) or "Uncovered")
                end
            end
            if row.remove then
                local cell=row.repeatCell;local value=self:MarkerBoardRow(b,scope,cell.kind,cell.marker or 0,nil,cell.buff,effective,cell.slot,cell.role,cell.rotation)
                row.remove:SetEnabled(editable and value~=nil)
            end
            row:SetShown(show)
            if show then
                row:ClearAllPoints();row:SetPoint("TOPLEFT",0,-y);y=y+40
                if panel=="kicks" and (not rows[rowIndex+1] or rows[rowIndex+1].marker~=row.marker) then
                    local add=f.kickAddButtons[row.marker];add:ClearAllPoints();add:SetPoint("TOPLEFT",200,-y);add:Show();y=y+36
                end
            end
        end
        if panel==activePanel then
            if panel=="groups" then f.addHealer:ClearAllPoints();f.addHealer:SetPoint("TOPLEFT",200,-y);f.addHealer:Show();y=y+36 end
            f.content:SetHeight(math.max(1,y));f.empty:SetShown(y==0)
        end
    end
    local titles
    if groupView then titles={{"Job",20,170},{"Healer",220,210},{"Groups",448,140},{"Backup",606,164},{"Remove",790,62}}
    elseif f.panel=="debuffs" then titles={{scope=="raid" and "Debuff" or "Judgement",20,300},{"Player",340,245},scope=="raid" and {"Backup",598,254} or nil}
    elseif f.panel=="buffs" then titles={{"Buff",20,170},{"Primary",224,190},{"Backup",422,190}}
    elseif f.panel=="cleanup" then
        titles={{f.panel=="buffs" and "Buff" or "Job",20,170},{"Player",220,210},{f.panel=="buffs" and "Groups" or "Target",448,f.panel=="buffs" and 140 or 200},{"Backup",f.panel=="buffs" and 606 or 666,f.panel=="buffs" and 240 or 180}}
    elseif f.panel=="kicks" then titles={{"Target",20,90},{"Order",120,90},{"Player",220,550},{"Remove",790,62}}
    elseif f.panel=="cc" then titles={{"Target",20,90},{"Banishes",120,238},{"Sheeps",367,238},{"Tranqs",614,238}}
    else titles={{"Target",20,90},{"Tank",120,238},{"Healer 1",367,238},{"Healer 2",614,238}} end
    for i,labelControl in ipairs(f.headings) do local title=titles[i];labelControl:SetShown(title~=nil);if title then labelControl:SetText(title[1]);labelControl:ClearAllPoints();labelControl:SetPoint("TOPLEFT",title[2],-sheetTop+23);labelControl:SetWidth(title[3]) end end
    local tabCount=scope=="raid" and 6 or 5;local tabWidth=(860-(tabCount-1)*10)/tabCount;local position=0
    for _,key in ipairs({"buffs","debuffs","tanks","kicks","cc","cleanup"}) do
        local tab=f.tabs[key];local shown=key~="buffs" or scope=="raid";tab:SetShown(shown)
        if shown then tab:ClearAllPoints();tab:SetPoint("TOPLEFT",20+position*(tabWidth+10),-120);tab:SetWidth(tabWidth);position=position+1 end
        tab:SetBackdropBorderColor(key==f.panel and .8 or .26,key==f.panel and .64 or .28,key==f.panel and .25 or .31,1)
    end
    local other=0;for _,row in ipairs(effective) do if not mapped[row.id] and not row.kickOrder then other=other+1 end end
    f.other:SetShown(other>0 and not f.practice);f.other:SetText("Other Saved Jobs ("..other..")")
    local template=b and (NauseRaidToolsDB.assignmentTemplates or {})[b.raidName]
    local savedState=template and samePlan(self:AssignmentPlan(b),self:CleanAssignmentPlan(template))
    local hint=f.practice and "Practice only. " or (b and b.test and "Shared test. End Test restores your raid setup. ") or (savedState and "Shared automatically. Saved for reuse. " or "Shared automatically. Save Raid keeps a reusable copy. ")
    hint=hint..(groupView and "Add healers for individual groups, group pairs or the Whole Raid. Bosses inherit these rows until overridden." or f.panel=="debuffs" and "Class-filtered assignments. A Warlock can maintain one curse per target. A Paladin can maintain one Judgement per fight."
        or f.panel=="kicks" and "Take turns in the listed order. Warlock kicks require a Felhunter with Spell Lock."
        or f.panel=="cc" and "Banishes: Warlocks. Sheeps: Mages. Tranqs: Hunters."
        or (f.panel=="buffs" and "Intellect, Fortitude, Spirit and Gift cover the raid. For blessings, choose a Paladin, select Target Classes, then Apply."
        or (f.panel=="cleanup" and "Select the boss mechanics before auto-assigning friendly cleanup or enemy Purge." or "Player lists use class eligibility, regardless of spec or group role.")))
    f.hint:SetText(hint)
    self:RefreshSettingsDropdowns()
end
function A:ShowAssignments()
    self:BuildUI();self:RefreshAssignments(true);self:CloseSettingsDropdown()
    local u=self.ui
    u.assignmentChooser:Hide()
    u.assignmentLauncher:Show();self:RenderAssignments();self:FocusWindow(u.assignmentLauncher)
end
function A:ShowAssignmentRaidPicker(fromRoster)
    self:BuildUI();self:CloseSettingsDropdown()
    local u=self.ui
    local chooser=u.assignmentChooser
    chooser.fromRoster=fromRoster==true;chooser.choice="custom";chooser.customName:SetText("")
    u.assignmentLauncher:Hide()
    chooser:Show();self:RenderAssignments();self:FocusWindow(chooser)
end
