local _, A = ...
-- Target calls resolve at use time: a missing API stays missing in fixtures.
local C={fixtureVersion="nrt-client-contract-1"}
A.Client=C
local unpack=unpack or table.unpack
local function pack(...) return {n=select("#",...),...} end
local providers={
    GetBuildInfo=function() return GetBuildInfo end,
    GetServerTime=function() return GetServerTime end,
    GetTime=function() return GetTime end,
    debugprofilestop=function() return debugprofilestop end,
    GetTimePreciseSec=function() return GetTimePreciseSec end,
    UpdateAddOnMemoryUsage=function() return (C_AddOns and C_AddOns.UpdateAddOnMemoryUsage) or UpdateAddOnMemoryUsage end,
    GetAddOnMemoryUsage=function() return (C_AddOns and C_AddOns.GetAddOnMemoryUsage) or GetAddOnMemoryUsage end,
    RegisterStateDriver=function() return RegisterStateDriver end,
    UnregisterStateDriver=function() return UnregisterStateDriver end,
    ["C_Macro.RunMacroText"]=function() return C_Macro and C_Macro.RunMacroText end,
    InCombatLockdown=function() return InCombatLockdown end,
    IsInRaid=function() return IsInRaid end,
    GetInstanceInfo=function() return GetInstanceInfo end,
    IsInGroup=function() return IsInGroup end,
    GetNumGroupMembers=function() return GetNumGroupMembers end,
    InviteUnit=function() return (C_PartyInfo and C_PartyInfo.InviteUnit) or InviteUnit end,
    ConvertToRaid=function() return (C_PartyInfo and C_PartyInfo.ConvertToRaid) or ConvertToRaid end,
    GetNumGuildMembers=function() return GetNumGuildMembers end,
    GetGuildRosterInfo=function() return GetGuildRosterInfo end,
    GuildRoster=function() return (C_GuildInfo and C_GuildInfo.GuildRoster) or GuildRoster end,
    UnitFullName=function() return UnitFullName end,
    GetNormalizedRealmName=function() return GetNormalizedRealmName end,
    UnitIsGroupAssistant=function() return UnitIsGroupAssistant end,
    GetRaidRosterInfo=function() return GetRaidRosterInfo end,
    UnitIsGroupLeader=function() return UnitIsGroupLeader end,
    UnitIsConnected=function() return UnitIsConnected end,
    UnitIsDeadOrGhost=function() return UnitIsDeadOrGhost end,
    UnitExists=function() return UnitExists end,
    UnitIsVisible=function() return UnitIsVisible end,
    UnitInRange=function() return UnitInRange end,
    GetReadyCheckStatus=function() return GetReadyCheckStatus end,
    DoReadyCheck=function() return DoReadyCheck or (C_PartyInfo and C_PartyInfo.DoReadyCheck) end,
    UnitBuff=function() return UnitBuff end,
    ["C_UnitAuras.GetAuraDataByIndex"]=function() return C_UnitAuras and C_UnitAuras.GetAuraDataByIndex end,
    ["C_Secrets.ShouldSpellAuraBeSecret"]=function() return C_Secrets and C_Secrets.ShouldSpellAuraBeSecret end,
    ["C_Spell.GetSpellName"]=function() return C_Spell and C_Spell.GetSpellName end,
    GetSpellInfo=function() return GetSpellInfo end,
    ["C_Spell.GetSpellPowerCost"]=function() return (C_Spell and C_Spell.GetSpellPowerCost) or GetSpellPowerCost end,
    ["C_SpellBook.IsSpellKnown"]=function() return (C_SpellBook and C_SpellBook.IsSpellKnown) or IsPlayerSpell end,
    ["C_Item.GetItemCount"]=function() return (C_Item and C_Item.GetItemCount) or GetItemCount end,
    UnitClass=function() return UnitClass end,
    UnitGroupRolesAssigned=function() return UnitGroupRolesAssigned end,
    GetSpecialization=function() return (C_SpecializationInfo and C_SpecializationInfo.GetSpecialization) or GetSpecialization end,
    GetSpecializationInfo=function() return (C_SpecializationInfo and C_SpecializationInfo.GetSpecializationInfo) or GetSpecializationInfo end,
    GetNumTalentTabs=function() return GetNumTalentTabs end,
    GetTalentTabInfo=function() return GetTalentTabInfo end,
    GetActiveTalentGroup=function() return GetActiveTalentGroup end,
    GetLFGRoles=function() return GetLFGRoles end,
    GetProfessions=function() return GetProfessions end,
    GetProfessionInfo=function() return GetProfessionInfo end,
    ["C_TransmogCollection.GetItemInfo"]=function() return C_TransmogCollection and C_TransmogCollection.GetItemInfo end,
    ["C_TransmogCollection.GetAppearanceInfoBySource"]=function() return C_TransmogCollection and C_TransmogCollection.GetAppearanceInfoBySource end,
    ["C_TransmogCollection.PlayerCanCollectSource"]=function() return C_TransmogCollection and C_TransmogCollection.PlayerCanCollectSource end,
    ["C_LFGList.GetAvailableActivities"]=function() return C_LFGList and C_LFGList.GetAvailableActivities end,
    ["C_LFGList.GetActivityInfoTable"]=function() return C_LFGList and C_LFGList.GetActivityInfoTable end,
    UnitLevel=function() return UnitLevel end,
    UnitRace=function() return UnitRace end,
    UnitFactionGroup=function() return UnitFactionGroup end,
    GetInventoryItemLink=function() return GetInventoryItemLink end,
    GetUnitName=function() return GetUnitName end,
    ["C_PartyInfo.SetLootMethod"]=function() return C_PartyInfo and C_PartyInfo.SetLootMethod end,
    GetLootMethod=function() return GetLootMethod end,
    ["C_PartyInfo.GetLootMethod"]=function() return C_PartyInfo and C_PartyInfo.GetLootMethod end,
    ["C_ChatInfo.SendChatMessage"]=function() return (C_ChatInfo and C_ChatInfo.SendChatMessage) or SendChatMessage end,
    ["C_ChatInfo.SendAddonMessage"]=function() return C_ChatInfo and C_ChatInfo.SendAddonMessage end,
    ["C_ChatInfo.RegisterAddonMessagePrefix"]=function() return C_ChatInfo and C_ChatInfo.RegisterAddonMessagePrefix end,
    ["C_Container.GetContainerNumSlots"]=function() return C_Container and C_Container.GetContainerNumSlots end,
    ["C_Container.GetContainerItemInfo"]=function() return C_Container and C_Container.GetContainerItemInfo end,
    ["C_Container.PickupContainerItem"]=function() return C_Container and C_Container.PickupContainerItem end,
    ["C_Item.GetItemGUID"]=function() return C_Item and C_Item.GetItemGUID end,
    ["C_Item.IsBound"]=function() return C_Item and C_Item.IsBound end,
    ["C_Item.GetItemInfo"]=function() return (C_Item and C_Item.GetItemInfo) or GetItemInfo end,
    ["C_Item.IsItemDataCachedByID"]=function() return C_Item and C_Item.IsItemDataCachedByID end,
    ["C_Item.RequestLoadItemDataByID"]=function() return C_Item and C_Item.RequestLoadItemDataByID end,
    ["C_TooltipInfo.GetHyperlink"]=function() return C_TooltipInfo and C_TooltipInfo.GetHyperlink end,
    ["C_Item.GetItemInfoInstant"]=function() return C_Item and C_Item.GetItemInfoInstant end,
    ["C_Item.GetItemSpell"]=function() return (C_Item and C_Item.GetItemSpell) or GetItemSpell end,
    ["C_Item.GetItemIconByID"]=function() return C_Item and C_Item.GetItemIconByID end,
    ["C_TooltipInfo.GetBagItem"]=function() return C_TooltipInfo and C_TooltipInfo.GetBagItem end,
    ["ItemLocation.CreateFromBagAndSlot"]=function() return ItemLocation and ItemLocation.CreateFromBagAndSlot end,
    ["C_Timer.After"]=function() return C_Timer and C_Timer.After end,
    InitiateTrade=function() return InitiateTrade end,
    ClickTradeButton=function() return ClickTradeButton end,
    GetTradePlayerItemLink=function() return GetTradePlayerItemLink end,
    GetTradePlayerItemInfo=function() return GetTradePlayerItemInfo end,
    GetCursorInfo=function() return GetCursorInfo end,
    CheckInteractDistance=function() return CheckInteractDistance end,
    ClearCursor=function() return ClearCursor end,
    CursorHasItem=function() return CursorHasItem end,
}
function C:Get(name)
    local getter=providers[name]
    return getter and getter()
end
function C:Invoke(fn,...)
    if type(fn)~="function" then return false,nil end
    local result=pack(pcall(fn,...))
    if not result[1] then return false,nil end -- raw API error text can contain identifiers
    for i=2,result.n do if type(issecretvalue)=="function" and issecretvalue(result[i]) then return false,nil end end
    return unpack(result,1,result.n)
end
function C:Call(name,...) return self:Invoke(self:Get(name),...) end
function C:IsForever()
    local ok, version, _, _, interface = self:Call("GetBuildInfo")
    return ok and ((type(interface) == "number" and interface >= 16000 and interface < 17000)
        or (type(version) == "string" and version:match("^1%.60%."))) and true or false
end

function C:RequestItemDataIfMissing(id)
    local ok, cached = self:Call("C_Item.IsItemDataCachedByID", id)
    if not ok or not cached then self:Call("C_Item.RequestLoadItemDataByID", id) end
end

function C:ClockReady()
    local ok,wall=self:Call("GetServerTime")
    local good,uptime=self:Call("GetTime")
    return ok and good and type(wall)=="number" and wall==wall and wall>=0 and wall<math.huge
        and type(uptime)=="number" and uptime==uptime and uptime>=0 and uptime<math.huge
end
function C:ServerTime()
    local ok,value=self:Call("GetServerTime")
    return ok and type(value)=="number" and value==value and value>=0 and value<math.huge and value or 0
end
function C:Uptime()
    local ok,value=self:Call("GetTime")
    return ok and type(value)=="number" and value==value and value>=0 and value<math.huge and value or 0
end
function C:Combat()
    local ok,value=self:Call("InCombatLockdown")
    return not ok or (value~=false and value~=nil) -- nil out-of-combat is a legacy shape; a missing function is not
end
function C:InRaid()
    local ok,value=self:Call("IsInRaid")
    return ok and (value==true or value==1)
end
function C:InGroup()
    if self:InRaid() then return true end
    local ok,value=self:Call("IsInGroup")
    return ok and (value==true or value==1)
end
function C:APIInventory()
    local result={}
    for name in pairs(providers) do result[#result+1]={name=name,available=type(self:Get(name))=="function"} end
    table.sort(result,function(a,b) return a.name<b.name end)
    return result
end
