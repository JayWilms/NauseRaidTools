local _,A=...
-- Optional role/spec suggestions derived from the SnP beta.39 presets.
-- Slots describe consumable effects, not stacking guarantees or new requirements.
local function slot(item,alts,label) return {item=item,alternatives=alts or {},label=label} end
local agility=slot(13452,{9187},"Agility / crit")
local strength=slot(12451,{9206,250349,3391,2454},"Strength")
local attack=slot(12460,{246948,12820},"Attack power")
local spellpower=slot(13454,{9155,250342,247754},"Spell power")
local mana=slot(250341,{20007,250340,250339},"Mana regeneration")
local health=slot(20004,{3826,3388,3382},"Health regeneration")
local intellect=slot(250337,{},"Intellect / crit")
local defense=slot(250329,{13445,250335,8951},"Phalanx / Greater Defense / Greater Fortitude")
local cleric=slot(250333,{},"Healing power")
local function profile(label,flask,elixirs,food,other)
    return {label=label,flask=flask and {slot(flask,{},"Flask")} or {},elixir=elixirs,food={slot(food,{},"Food")},other=other}
end
local profiles={
    melee=profile("Melee",nil,{agility,health},20452,{strength,attack}),
    rogue=profile("Rogue",nil,{agility,health},250072,{strength,attack}),
    tank=profile("Tank",13510,{defense,agility,slot(9088,{},"Gift of Arthas"),health},250068,{strength,attack}),
    paladinTank=profile("Protection Paladin",13510,{defense,agility,spellpower,slot(21546,{},"Holy damage"),slot(9088,{},"Gift of Arthas"),health,mana},250068,{strength,attack}),
    ranged=profile("Hunter",nil,{agility,mana},250072,{attack}),
    caster=profile("Caster DPS",13512,{spellpower,intellect,mana},13935,{}),
    healer=profile("Healer",13511,{cleric,mana,slot(250338,{},"Optional spirit / crit")},249870,{slot(18284,{},"Optional spirit drink")}),
    hybrid=profile("Hybrid DPS",13512,{agility,spellpower,slot(21546,{},"Holy damage"),health,mana},13933,{strength,attack}),
    enhancement=profile("Enhancement",13512,{agility,spellpower,slot(6373,{},"Fire damage"),health,mana},13933,{strength,attack}),
}
profiles.druidMelee=profile("Feral Cat",nil,{agility,health,mana},250072,{strength,attack})
profiles.druidTank=profile("Feral Bear",13510,{defense,agility,slot(9088,{},"Gift of Arthas"),health,mana},250068,{strength,attack})
for _,key in ipairs({"melee","rogue","tank","paladinTank","hybrid","enhancement","druidMelee","druidTank"}) do
    profiles[key].food[#profiles[key].food+1]=slot(12217,{},"Dragonbreath Chili")
end
local schools={fire=6373,frost=17708,shadow=9264,nature=250343}
local function casterSchool(key)
    local p=profiles.caster
    return profile("Caster DPS - "..key,13512,{spellpower,intellect,mana,slot(schools[key],{},"School damage")},13935,{})
end
for key in pairs(schools) do profiles[key]=casterSchool(key) end
local specs={
    WARRIOR={arms="melee",fury="melee",protection="tank"},
    PALADIN={holy="healer",protection="paladinTank",retribution="hybrid"},
    HUNTER={beastmastery="ranged",marksmanship="ranged",survival="ranged"},
    ROGUE={assassination="rogue",combat="rogue",subtlety="rogue"},
    PRIEST={discipline="healer",holy="healer",shadow="shadow"},
    SHAMAN={elemental="nature",enhancement="enhancement",restoration="healer"},
    MAGE={arcane="caster",fire="fire",frost="frost"},
    WARLOCK={affliction="shadow",demonology="shadow",destruction="caster"},
    DRUID={balance="nature",feralcat="druidMelee",feralbear="druidTank",restoration="healer",cat="druidMelee",bear="druidTank"},
}
local function normalize(s) return type(s)=="string" and s:lower():gsub("[^a-z]","") or "" end
local function isTank(key) return key=="tank" or key=="paladinTank" or key=="druidTank" end
local function compatible(key,role)
    if not role or role=="NONE" then return true end
    if role=="TANK" then return isTank(key) end
    if role=="HEALER" then return key=="healer" end
    if role=="DAMAGER" then return key~="healer" and not isTank(key) end
    return true
end
local function readable(v) return not (issecretvalue and issecretvalue(v)) end
local function knownRole(v)
    if readable(v) and (v=="TANK" or v=="HEALER" or v=="DAMAGER") then return v end
end
local function specKey(class,spec)
    local value=normalize(spec)
    local map=specs[class]
    return map and (map[value] or map[value:gsub(normalize(class),"")])
end
function A:RaidCheckLocalSpec(class)
    -- Only query the local character; no inspection or addon messages.
    local ok,index=self.Client:Call("GetSpecialization")
    if ok and readable(index) and type(index)=="number" and index>0 then
        local success,_,name,_,_,role=self.Client:Call("GetSpecializationInfo",index)
        if success then
            local key=readable(name) and specKey(class,name)
            if key then return key,"Active spec: "..name end
            if knownRole(role) then return nil,nil,role end
        end
    end
    local countOK,count=self.Client:Call("GetNumTalentTabs")
    if not countOK or not readable(count) or type(count)~="number" or count<1 or count>6 then count=3 end
    local groupOK,group=self.Client:Call("GetActiveTalentGroup")
    if not groupOK or not readable(group) or type(group)~="number" or group<1 then group=nil end
    local bestName,bestPoints,tied,validTabs=nil,0,false,0
    for tab=1,count do
        local good,a,b,c,d,e
        if group then good,a,b,c,d,e=self.Client:Call("GetTalentTabInfo",tab,false,false,group)
        else good,a,b,c,d,e=self.Client:Call("GetTalentTabInfo",tab) end
        if good then
            local name,points
            -- Vanilla-style (name, icon, points) and ID-prefixed client variants.
            if readable(a) and type(a)=="string" and readable(c) and type(c)=="number" then name,points=a,c
            elseif readable(a) and type(a)=="number" and readable(b) and type(b)=="string" and readable(e) and type(e)=="number" then name,points=b,e end
            if name and points==points and points>=0 and points<=100 then
                validTabs=validTabs+1
                if points>bestPoints then bestName,bestPoints,tied=name,points,false
                elseif points==bestPoints and points>0 then tied=true end
            end
        end
    end
    if validTabs==count and bestName and bestPoints>0 and not tied then
        local key=specKey(class,bestName)
        if key then return key,"Active talents: "..bestName end
        -- Feral talent tree is shared by tank and DPS; never guess cat vs bear.
    end
end
function A:RaidCheckLocalLFGRole()
    local ok,leader,tank,healer,damage=self.Client:Call("GetLFGRoles")
    if not ok then return end
    local function flag(v) return readable(v) and (type(v)=="boolean" or v==0 or v==1) end
    if not flag(leader) or not flag(tank) or not flag(healer) or not flag(damage) then return end
    local roles={}
    if tank==true or tank==1 then roles[#roles+1]="TANK" end
    if healer==true or healer==1 then roles[#roles+1]="HEALER" end
    if damage==true or damage==1 then roles[#roles+1]="DAMAGER" end
    if #roles==1 then return roles[1] end
end
local function allowedProfile(class,key)
    if key=="detected" or key=="auto" then return true end
    for _,value in pairs(specs[class] or {}) do if value==key then return true end end
    return false
end
function A:RaidCheckProfileOverride(name,class)
    local saved=NauseRaidToolsDB and NauseRaidToolsDB.raidCheckProfileOverrides
    if type(saved)~="table" or type(name)~="string" then return end
    local key=saved[name:lower()]
    -- Preserve older manual Druid choices when upgrading the profile list.
    if class=="DRUID" then if key=="tank" then key="druidTank" elseif key=="melee" then key="druidMelee" end end
    if type(key)=="string" and key~="auto" and allowedProfile(class,key) then return key end
end
function A:RaidCheckProfileChoices(name,class)
    local current=self:RaidCheckProfileOverride(name,class) or "auto"
    local function label(text,key) return {text..(current==key and " (selected)" or ""),key} end
    local choices={label("Automatic","auto"),label("Detected only","detected")}
    local keys,seen={},{}
    for _,key in pairs(specs[class] or {}) do
        if not seen[key] then seen[key]=true;keys[#keys+1]=key end
    end
    table.sort(keys,function(a,b) return profiles[a].label<profiles[b].label end)
    for _,key in ipairs(keys) do choices[#choices+1]=label(profiles[key].label,key) end
    return choices
end
function A:SetRaidCheckProfileOverride(name,class,key)
    if type(name)~="string" or #name<1 or #name>100 or name:find("[|%c]") or not allowedProfile(class,key) then return false end
    self:InitStorage()
    local saved=NauseRaidToolsDB.raidCheckProfileOverrides
    if type(saved)~="table" then saved={};NauseRaidToolsDB.raidCheckProfileOverrides=saved end
    name=name:lower()
    if key=="auto" then saved[name]=nil
    else
        if saved[name]==nil then
            local count=0;for _ in pairs(saved) do count=count+1 end
            if count>=250 then self:Print("Profile override list is full; reset an existing override first.");return false end
        end
        saved[name]=key
    end
    self:ScanRaidChecks();return true
end
function A:RaidConsumableProfile(row)
    local class=row.class
    if not class then return nil end
    local override=self:RaidCheckProfileOverride(row.name,class)
    if override=="detected" then return nil,"Manual: detected only" end
    if override then return profiles[override],"Manual override" end
    local role=knownRole(row.role)
    local localPlayer=row.unit=="player" or (self.me and row.name==self.me)
    if localPlayer then
        local key,source,specRole=self:RaidCheckLocalSpec(class)
        if key and compatible(key,role) then return profiles[key],source end
        if not role then
            role=knownRole(specRole)
            if role then
                if role=="TANK" then return profiles[class=="PALADIN" and "paladinTank" or class=="DRUID" and "druidTank" or "tank"],"Active spec role" end
                if role=="HEALER" then return profiles.healer,"Active spec role" end
            end
            local lfg=not role and self:RaidCheckLocalLFGRole()
            if lfg=="TANK" then return profiles[class=="PALADIN" and "paladinTank" or class=="DRUID" and "druidTank" or "tank"],"Selected LFG role" end
            if lfg=="HEALER" then return profiles.healer,"Selected LFG role" end
            role=role or lfg
        end
    end
    local imported=self.ImportedRaidHelperMember and self:ImportedRaidHelperMember(row.name)
    -- Never use a stale imported signup for a solo player's active spec.
    if imported and (not localPlayer or self.Client:InGroup()) and (not imported.class or imported.class==class) then
        local key=specKey(class,imported.spec)
        if key and compatible(key,role) then return profiles[key],"Imported spec" end
        role=role or knownRole(imported.role)
    end
    if role=="TANK" then return profiles[class=="PALADIN" and "paladinTank" or class=="DRUID" and "druidTank" or "tank"],"Assigned tank" end
    if role=="HEALER" then return profiles.healer,"Assigned healer" end
    if class=="ROGUE" then return profiles.rogue,"Class suggestion" end
    if class=="HUNTER" then return profiles.ranged,"Class suggestion" end
    if class=="MAGE" or class=="WARLOCK" then return profiles.caster,"Class suggestion" end
    if class=="WARRIOR" then return profiles.melee,role=="DAMAGER" and "Assigned damage dealer" or "Warrior suggestion (role unconfirmed)" end
    if class=="PRIEST" and role=="DAMAGER" then return profiles.shadow,"Assigned damage dealer" end
    return nil,"Spec unknown"
end
local function matches(entry,wanted)
    if entry.item then return entry.item==wanted end
    local sources=entry.sourceItems
    if sources and #sources==1 then return sources[1]==wanted end
    return false
end
local function alternativeRank(entry,alts)
    local order={};for i,id in ipairs(alts) do order[id]=i end
    if entry.item then return order[entry.item] end
    if not entry.sourceItems or #entry.sourceItems==0 then return nil end
    local worst=0
    for _,id in ipairs(entry.sourceItems) do
        if not order[id] then return nil end
        worst=math.max(worst,order[id])
    end
    return worst
end
function A:RaidConsumableDisplay(data,profile)
    local results,used={},{}
    local columns=self.raidConsumableColumns
    for _,column in ipairs(columns) do
        local key=column.key;local plan=profile and profile[key] or {}
        local display={slots={},overflow={},unknown=data.unknown and data.unknown[key],profile=profile and profile.label}
        results[key]=display
        -- Reserve positions for every planned effect before placing extras.
        for pos=1,math.min(column.slots,#plan) do display.slots[pos]={expected=plan[pos]} end
    end
    -- Preferred effects win first, including when another slot accepts it as an alternative.
    for _,column in ipairs(columns) do
        local key=column.key
        for _,position in ipairs(results[key].slots) do
            for _,entry in ipairs(data[key] or {}) do
                if not used[entry] and matches(entry,position.expected.item) then position.active=entry;used[entry]=true;break end
            end
        end
    end
    for _,column in ipairs(columns) do
        local key=column.key;local display=results[key]
        for _,position in ipairs(display.slots) do
            if not position.active then
                -- Food and flask are intentionally generic; source food often cannot be identified.
                if key=="food" or key=="flask" then
                    for _,entry in ipairs(data[key] or {}) do
                        local utility=entry.utilityFood or entry.item==12217 or entry.spell==15852
                        local appropriate=key=="flask" or (position.expected.item==12217 and utility) or (position.expected.item~=12217 and not utility)
                        if not used[entry] and appropriate then position.active=entry;used[entry]=true;break end
                    end
                else
                    local best,bestRank
                    for _,sourceColumn in ipairs(columns) do
                        for _,entry in ipairs(data[sourceColumn.key] or {}) do
                            local rank=not used[entry] and alternativeRank(entry,position.expected.alternatives)
                            if rank and (not bestRank or rank<bestRank) then best,bestRank=entry,rank end
                        end
                    end
                    if best then position.active=best;position.alternative=true;used[best]=true end
                end
            end
        end
    end
    -- Show unplanned active buffs rather than discarding them or claiming they are alternatives.
    for _,column in ipairs(columns) do
        local key=column.key;local display=results[key]
        for _,entry in ipairs(data[key] or {}) do
            if not used[entry] then
                if #display.slots<column.slots then display.slots[#display.slots+1]={active=entry};used[entry]=true
                else display.overflow[#display.overflow+1]=entry end
            end
        end
    end
    return results
end

-- Presentation only: retain source categories for eligibility, aura tracking and
-- requirement checks. Reserve all suggested positions, then pool spare capacity.
A.raidConsumableViewColumns={{key="flask",label="Flask",slots=1},{key="consumables",label="Consumables",slots=9},{key="food",label="Food",slots=2}}
-- Display ordering is independent of role, item name, and detected alternatives.
-- Prefer agility, strength and attack power, then caster offensive effects,
-- defensive effects, and finally regeneration. For alternatives the expected
-- slot determines its order (Greater Defense does not move the Phalanx slot).
local orderByItem={}
local function order(rank,ids) for _,id in ipairs(ids) do orderByItem[id]=rank end end
order(10,{13452,9187,250328})
order(20,{12451,9206,250349,3391,2454,250351,250350,247755})
order(30,{12460,246948,12820})
order(40,{13454,9155,250342,247754,250343,9264,6373,17708,21546,250333})
order(45,{250337,250338,250348,9179,12458})
order(50,{9224,250955,250954})
order(60,{250329,13445,8951,250335,9088,12457,12455,13457,6049,13456,6050,13458,6052,13459,6048,13461,13460,6051})
order(80,{250341,20007,250340,250339,250336,250347,20004,3826,3388,3382,18284})
local function positionRank(position)
    local expected=position.expected
    if expected then return orderByItem[expected.item] or 55 end
    local entry=position.active
    if not entry then return 55 end
    if entry.item and orderByItem[entry.item] then return orderByItem[entry.item] end
    local rank
    for _,id in ipairs(entry.sourceItems or {}) do
        if orderByItem[id] then rank=math.min(rank or 100,orderByItem[id]) end
    end
    return rank or 55
end
local function sortPositions(positions)
    local sequence={}
    for i,position in ipairs(positions) do sequence[position]=i end
    table.sort(positions,function(a,b)
        local ar,br=positionRank(a),positionRank(b)
        if ar~=br then return ar<br end
        if (a.expected~=nil)~=(b.expected~=nil) then return a.expected~=nil end
        return sequence[a]<sequence[b]
    end)
end
function A:RaidConsumableView(display)
    local elixir,other=display.elixir,display.other
    local combined={slots={},overflow={},unknown=elixir.unknown or other.unknown,profile=elixir.profile or other.profile}
    local extras={}
    for _,source in ipairs({elixir,other}) do
        for _,position in ipairs(source.slots) do
            if position.expected then combined.slots[#combined.slots+1]=position
            elseif position.active then extras[#extras+1]={active=position.active} end
        end
        for _,entry in ipairs(source.overflow) do extras[#extras+1]={active=entry} end
    end
    sortPositions(extras)
    for _,position in ipairs(extras) do
        if #combined.slots<self.raidConsumableViewColumns[2].slots then
            combined.slots[#combined.slots+1]=position
        else combined.overflow[#combined.overflow+1]=position.active end
    end
    sortPositions(combined.slots)
    -- Without a spec, keep normal food before chili as well.
    local food=display.food
    local function chili(position)
        local entry=position.active
        return (position.expected and position.expected.item==12217) or (entry and (entry.utilityFood or entry.item==12217 or entry.spell==15852)) or false
    end
    if #food.slots==2 and chili(food.slots[1]) and not chili(food.slots[2]) then
        food={slots={food.slots[2],food.slots[1]},overflow=food.overflow,unknown=food.unknown,profile=food.profile}
    end
    return {flask=display.flask,consumables=combined,food=food}
end
