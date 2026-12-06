local _, namespace = ...
local S = namespace.SoftRes or namespace
local A=S.base

local bundledInstances = {
    {name = "Barrow Deeps", pending = true},
    {name = "Hyjal Summit", pending = true},
    {name = "Onyxia's Lair", pending = true},
    {
        name = "Ragefire Chasm",
        bosses = {
            -- Forever gear and recipe drops: Endgame Tools (DungeonJournal) and Wowhead Forever.
            {name = "Oggleflint", forever = {272999, 272998, 272996, 252781, 252782}},
            {name = "Taragaman the Hungerer", items = {14145, 14148, 14149}, forever = {251361, 251362, 251363, 252782}},
            {name = "Jergosh the Invoker", items = {14147, 14150, 14151}, forever = {251360, 253906}},
            {name = "Bazzalan", forever = {273003, 273007, 273005, 252780, 252782, 253908, 253910}},
        },
    },
}

local function itemName(_, id)
    local ok, name = A.Client:Call("C_Item.GetItemInfo", id)
    return ok and name or nil
end

local function itemLink(_, id)
    local ok, _, link = A.Client:Call("C_Item.GetItemInfo", id)
    return ok and link or nil
end

local function buildBundledLibrary()
    local forever = A:IsForever()
    local library = {ids = {}, sources = {}, availableInstances = {}, GetName = itemName, GetInfo = itemName, GetLink = itemLink}
    local function indexItems(instance, boss, items)
        for _, id in ipairs(items or {}) do
            if not library.sources[id] then
                library.sources[id] = {}
                library.ids[#library.ids + 1] = id
            end
            local sources = library.sources[id]
            sources[#sources + 1] = {instance = instance, boss = boss}
        end
    end
    for _, instance in ipairs(bundledInstances) do
        if instance.bosses then library.availableInstances[instance.name] = true end
        for _, boss in ipairs(instance.bosses or {}) do
            indexItems(instance.name, boss.name, boss.items)
            if forever then indexItems(instance.name, boss.name, boss.forever) end
        end
    end
    table.sort(library.ids)

    function library:GetInstances()
        local rows = {}
        for _, instance in ipairs(bundledInstances) do
            rows[#rows + 1] = {name = instance.name, pending = instance.pending}
        end
        return rows
    end
    function library:GetSources(id)
        return self.sources[id] or {}
    end
    function library:Search(options)
        local selected = options and options.selectedInstances
        if not selected then return self.ids end
        local ids = {}
        for _, id in ipairs(self.ids) do
            for _, source in ipairs(self.sources[id]) do
                if selected[source.instance] then
                    ids[#ids + 1] = id
                    break
                end
            end
        end
        return ids
    end
    return library
end

local bundledLibrary

local function cleanName(value)
    if type(value)~="string" then return end
    return value:gsub("|T.-|t",""):gsub("|c%x%x%x%x%x%x%x%x",""):gsub("|r",""):gsub("%s+$","")
end

function S:AtlasItemLibrary()
    if self.atlasLibrary then return self.atlasLibrary end
    if not AtlasLoot or not AtlasLoot.ItemDB then return end
    local module="AtlasLootClassic_DungeonsAndRaids"
    local storage=AtlasLoot.ItemDB.Storage
    if not storage or not storage[module] then
        if A.Client:Combat() then return end
        local load=C_AddOns and C_AddOns.LoadAddOn or LoadAddOn
        if type(load)=="function" then pcall(load,module) end
        storage=AtlasLoot.ItemDB.Storage
    end
    local data=storage and storage[module]
    if type(data)~="table" then return end
    local library={sources={},instances={},ids={},instanceIDs={}}
    local seen={}
    for _,instance in pairs(data) do
        if type(instance)=="table" and type(instance.items)=="table" then
            local name=cleanName(instance.name)
            if name and name~="" then
                local added=false
                for _,boss in ipairs(instance.items) do
                    local bossName=type(boss)=="table" and cleanName(boss.name)
                    if bossName and bossName~="" then
                        for difficulty,rows in pairs(boss) do
                            if type(difficulty)=="number" and type(rows)=="table" then
                                for _,row in ipairs(rows) do
                                    local id=type(row)=="table" and row[2]
                                    if S.Integer(id,1,2147483647) then
                                        local key=name..":"..bossName..":"..id
                                        if not seen[key] then
                                            seen[key]=true;added=true
                                            library.instanceIDs[name]=library.instanceIDs[name] or {}
                                            library.instanceIDs[name][id]=true
                                            library.sources[id]=library.sources[id] or {}
                                            table.insert(library.sources[id],{instance=name,boss=bossName})
                                        end
                                    end
                                end
                            end
                        end
                    end
                end
                if added then library.instances[name]=instance end
            end
        end
    end
    for id in pairs(library.sources) do table.insert(library.ids,id) end
    table.sort(library.ids)
    if #library.ids==0 then return end
    function library:GetInstances()
        local rows={}
        for name,instance in pairs(self.instances) do
            rows[#rows+1]={name=name,mapID=instance.mapID or instance.MapID,minLevel=instance.minLevel,maxLevel=instance.maxLevel,
                levelRange=instance.levelRange or instance.LevelRange,isRaid=instance.isRaid,maxNumPlayers=instance.maxNumPlayers}
        end
        table.sort(rows,function(a,b) return a.name<b.name end)
        return rows
    end
    function library:GetSources(id) return self.sources[id] or {} end
    function library:Search(options)
        if not options or not options.selectedInstances then return self.ids end
        local ids,seenIDs={},{}
        for instance in pairs(options.selectedInstances) do
            for id in pairs(self.instanceIDs[instance] or {}) do
                if not seenIDs[id] then seenIDs[id]=true;ids[#ids+1]=id end
            end
        end
        table.sort(ids);return ids
    end
    library.GetName, library.GetInfo, library.GetLink = itemName, itemName, itemLink
    self.atlasLibrary=library
    return library
end

local function legacyLibrary()
    if LibStub then
        local ok,db=pcall(LibStub,"LibItemDB-1.0",true)
        if ok and db and type(db.IsReady)=="function" then
            local ready,value=pcall(db.IsReady,db)
            if ready and value==true then return db end
        end
    end
    return S:AtlasItemLibrary()
end

function A:ItemLibrary(selected)
    -- Older saved sessions may use an instance name from an external catalogue.
    -- New runs and the picker always use the bundled data.
    if not bundledLibrary then bundledLibrary = buildBundledLibrary() end
    for instance in pairs(selected or {}) do
        if not bundledLibrary.availableInstances[instance] then
            local legacy = legacyLibrary()
            if legacy then return legacy end
            break
        end
    end
    return bundledLibrary
end
