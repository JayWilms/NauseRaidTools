local _,A=...
local function readable(v) return not (issecretvalue and issecretvalue(v)) end
A.raidConsumableColumns={{key="flask",label="Flask",slots=1},{key="elixir",label="Elixirs",slots=9},{key="food",label="Food",slots=2},{key="other",label="Other",slots=4}}
local foods={ [19705]=true,[1248420]=true,[18192]=true,[18194]=true,[22730]=true,[25661]=true,[18125]=true,[18141]=true }
local legacyFlasks={[17626]=true,[17627]=true,[17628]=true,[17629]=true}
local legacyElixirs={[17538]=true,[17539]=true,[11474]=true,[21920]=true,[17537]=true,[17535]=true,[11348]=true,[11334]=true,[11405]=true,[11390]=true,[11371]=true,[26276]=true}
local function resolveName(self,id)
    local ok,name=self.Client:Call("C_Spell.GetSpellName",id)
    if not ok or type(name)~="string" then ok,name=self.Client:Call("GetSpellInfo",id) end
    if ok and readable(name) and type(name)=="string" then return name end
end
function A:RaidConsumableIndex()
    local now=self.Client:Uptime()
    local index=self.raidConsumableIndex
    if index and now<index.retry then return index end
    index={ids={},names={},unresolved={},retry=now+15,foodNames={["Well Fed"]=true}}
    self.raidConsumableResolved=self.raidConsumableResolved or {}
    local cached=self.raidConsumableResolved
    local requested=0
    self.raidConsumableRequestCursor=self.raidConsumableRequestCursor or 0
    local missing={}
    for _,entry in ipairs(self.raidConsumableCatalog) do
        local id,name,category,spell=entry[1],entry[2],entry[3],entry[4]
        if not spell then
            spell=cached[id]
            if not spell then
                local ok,_,value=self.Client:Call("C_Item.GetItemSpell",id)
                if ok and readable(value) and type(value)=="number" and value>0 then spell=value;cached[id]=spell end
            end
        end
        if spell then
            local list=index.ids[spell] or {};index.ids[spell]=list
            local source={item=id,name=name,category=category}
            list[#list+1]=source
            local spellName=resolveName(self,spell)
            if spellName and spellName~="" then
                local named=index.names[spellName] or {};index.names[spellName]=named;named[#named+1]=source
            end
        else
            index.unresolved[category]=true
            missing[#missing+1]=id
        end
    end
    -- Metadata loading is bounded and rotates across unresolved items. No addon messages.
    if #missing>0 then
        for i=1,math.min(8,#missing) do
            local n=(self.raidConsumableRequestCursor+i-1)%#missing+1
            self.Client:RequestItemDataIfMissing(missing[n]);requested=requested+1
        end
        self.raidConsumableRequestCursor=(self.raidConsumableRequestCursor+requested)%#missing
    end
    for _,id in ipairs({19705,1248420}) do local name=resolveName(self,id);if name then index.foodNames[name]=true end end
    -- Some client builds protect individual effects even outside combat.
    if type(self.Client:Get("C_Secrets.ShouldSpellAuraBeSecret"))=="function" then
        local function check(id,category)
            local ok,secret=self.Client:Call("C_Secrets.ShouldSpellAuraBeSecret",id)
            if not ok or not readable(secret) or secret then index.unresolved[category]=true end
        end
        for id,sources in pairs(index.ids) do for _,source in ipairs(sources) do check(id,source.category) end end
        for id in pairs(foods) do check(id,"food") end
    end
    self.raidConsumableIndex=index
    return index
end
function A:ClassifyRaidConsumables(records,complete,index)
    index=index or self:RaidConsumableIndex()
    local result={flask={},elixir={},food={},other={},unknown={}}
    local seen={}
    local safe=complete and not self.Client:Combat()
    for _,col in ipairs(self.raidConsumableColumns) do
        result.unknown[col.key]=not safe or index.unresolved[col.key]==true
    end
    for _,aura in ipairs(records or {}) do
        local short=type(aura.duration)=="number" and aura.duration>0 and aura.duration<=120
        local id,name=aura.id,aura.name
        local candidates=id and index.ids[id]
        local exact=candidates~=nil
        if not candidates and name then candidates=index.names and index.names[name] end
        local category
        if foods[id] or index.foodNames[name] then category="food";candidates=nil
        elseif candidates and #candidates>0 then
            category=candidates[1].category
            for _,source in ipairs(candidates) do
                if source.category~=category then
                    for _,possible in ipairs(candidates) do result.unknown[possible.category]=true end
                    category=nil;break
                end
            end
        elseif legacyFlasks[id] then category="flask"
        elseif legacyElixirs[id] then category="elixir" end
        if category and not short then
            local key=id or name
            if key and not seen[key] then
                seen[key]=true
                local entry={name=name or "Consumable buff",icon=aura.icon,expires=aura.expires,duration=aura.duration,spell=id}
                if exact and candidates and #candidates==1 then entry.item=candidates[1].item;entry.name=candidates[1].name
                elseif candidates and #candidates>0 then
                    entry.sources={};entry.sourceItems={};for _,source in ipairs(candidates) do entry.sources[#entry.sources+1]=source.name;entry.sourceItems[#entry.sourceItems+1]=source.item end
                end
                if category=="food" and (id==15852 or entry.item==12217 or (entry.sourceItems and #entry.sourceItems==1 and entry.sourceItems[1]==12217)) then entry.utilityFood=true end
                result[category][#result[category]+1]=entry
            end
        end
    end
    for _,col in ipairs(self.raidConsumableColumns) do
        table.sort(result[col.key],function(a,b) return a.name<b.name end)
    end
    return result
end
function A:RaidConsumableRequirement(data,key)
    if key=="food" then
        for _,entry in ipairs(data.food) do if not entry.utilityFood and entry.item~=12217 and entry.spell~=15852 then return "Present",entry end end
        return data.unknown.food and "Unknown" or "Missing"
    end
    if #data.flask>0 then return "Present",data.flask[1] end
    if #data.elixir>0 then return "Present",data.elixir[1] end
    return (data.unknown.flask or data.unknown.elixir) and "Unknown" or "Missing"
end
