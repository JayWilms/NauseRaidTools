local _, namespace = ...
local S = namespace.SoftRes or namespace
local A=S.base

local bundledInstances = {
    -- Loot by encounter from Method's WoW Forever Phase 1 tables.
    -- Barrow Deeps uses published drops for its five accessible bosses.
    {
        name = "Barrow Deeps",
        foreverOnly = true,
        bosses = {
            {name = "Chillhowl", forever = {278615, 278607, 18204, 278657, 279493, 278616, 278611, 278656, 278555, 278666}},
            {name = "Elder Tangleclaw", forever = {278960, 278959, 278962, 278947, 279497, 278958, 278961, 278669, 278668, 278963}},
            {name = "Khalith the Dreadspinner", forever = {278936, 278660, 278942, 278935, 278938, 278659, 278934, 279496, 278939, 278664}},
            {name = "Well of Sorrow", forever = {278929, 278933, 278931, 278928, 279495, 278932, 278930, 278927, 278661, 278667}},
            {name = "Amethrax", forever = {278914, 278662, 279494, 278918, 278663, 278920, 278919, 278921, 278614, 278658}},
            {name = "Raid Trash", forever = {
                279511, 279512, 278992, 17683, 17414, 22393, 279298, 279319, 279301, 279311,
                279310, 279308, 12717, 279322,
            }},
        },
    },
    {
        name = "Hyjal Summit",
        foreverOnly = true,
        bosses = {
            {name = "Bandalar", forever = {
                278206, 278212, 278215, 278509, 278207, 278210, 278213, 278205, 278496, 278204,
                278513, 278203, 278211, 278214, 278519, 278208, 278209, 278202, 18202,
            }},
            {name = "Ancient of Decay", forever = {
                278247, 279484, 278237, 278271, 278270, 278236, 278251, 279486, 278250, 279485,
                278239, 278497, 278240, 272403, 278248, 278511, 278238, 278253, 278217, 278216,
            }},
            {name = "Time-Lost Battalion", forever = {
                278258, 278263, 278526, 278539, 278259, 278255, 278257, 278264, 278256, 279489,
                278268, 278520, 278267, 278254, 278266, 278498, 278269, 278218, 278260,
            }},
            {name = "Sylvestris Dusksong", forever = {
                278280, 278273, 278546, 278298, 278297, 278275, 278296, 278537, 278277, 278272,
                278295, 278294, 278274, 278547, 18203, 278220, 278219, 278278, 278499,
            }},
            {name = "Old Gloomlurker", forever = {
                278417, 278421, 278425, 278514, 278420, 278422, 278508, 278413, 278510, 278418,
                278416, 278424, 278414, 278503, 278426, 278419, 278227, 278226,
            }},
            {name = "Gharalis the Abyssal", forever = {
                278432, 278504, 278441, 278442, 278431, 278434, 278435, 278545, 278430, 278438,
                278428, 279491, 278436, 279492, 278439, 278433, 280206, 278228, 278440,
            }},
            {name = "Kathris the Haunted", forever = {
                279030, 279029, 279028, 278450, 278453, 278449, 278505, 278445, 278474, 278463,
                278229,
            }},
            {name = "Anara Chillwind", forever = {
                278302, 278524, 278538, 278299, 278307, 278500, 278300, 278310, 278308, 278303,
                278309, 278306, 278301, 278311, 278304, 278221, 278305, 279487,
            }},
            {name = "Elder Minderel", forever = {
                278318, 278313, 278315, 278312, 278317, 278541, 278314, 278542, 278322, 278320,
                278319, 278501, 278480, 278316, 278222, 278321, 278323, 278544,
            }},
            {name = "Tracker Stillwind", forever = {
                279042, 279041, 279040, 278451, 278410, 278412, 278502, 278390, 278389, 278224,
                16665, 278411,
            }},
            {name = "Council of Thorns", forever = {
                279490, 279488, 278443, 278455, 278456, 278506, 278407, 278408, 278409, 278447,
                278454, 278457, 278458,
            }},
            {name = "Nythus the Dreambound", forever = {
                278475, 278394, 278429, 278473, 278464, 278395, 278461, 278405, 266151, 278448,
                278507,
            }},
            {name = "The Wild King", forever = {
                279026, 279025, 279024, 278488, 280213, 278477, 278427, 278481, 278486, 278487,
                279482, 280205, 280207, 280209, 280210, 280211, 291869,
            }},
            {name = "Raid Trash", forever = {279515, 279514, 279517, 279516, 279518, 279513}},
        },
    },
    {
        name = "Onyxia's Lair",
        foreverOnly = true,
        bosses = {
            {name = "Onyxia", forever = {
                279033, 279032, 279031, 18205, 278550, 17078, 279047, 278549, 278552, 278548,
                278553, 18813, 17064, 17068, 228162, 228166, 278551, 17075, 17067, 228165,
                22890, 22891, 21106, 18423, 18705, 17966,
            }},
        },
    },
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
        if not instance.foreverOnly or forever then
            if instance.bosses then library.availableInstances[instance.name] = true end
            for _, boss in ipairs(instance.bosses or {}) do
                indexItems(instance.name, boss.name, boss.items)
                if forever then indexItems(instance.name, boss.name, boss.forever) end
            end
        end
    end
    table.sort(library.ids)

    function library:GetInstances()
        local rows = {}
        for _, instance in ipairs(bundledInstances) do
            local pending = instance.pending or (instance.foreverOnly and not forever)
            rows[#rows + 1] = {name = instance.name, pending = pending}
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
