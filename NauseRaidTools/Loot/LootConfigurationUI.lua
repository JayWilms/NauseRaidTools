local _,A=...
local qualities={"Grey • Poor","White • Common","Green • Uncommon","Blue • Rare","Purple • Epic","Orange • Legendary"}
local qualityColours={"ff9d9d9d","ffffffff","ff1eff00","ff0070dd","ffa335ee","ffff8000"}
for i,label in ipairs(qualities) do qualities[i]="|c"..qualityColours[i]..label.."|r" end
local actions={ignore="Ignore",council="Collect for Council",assign="Auto-Award to Recipient"}
local reasonLabels={Disenchant="Disenchanted",["Guild Bank"]="Guild Bank",Other="Other"}
function A:LootQualityLabel(index) return qualities[index] end

local function recipientChoices()
    local choices=A:RaidMemberChoices("recipient")
    table.insert(choices,1,{"Current Master Looter","@master"})
    table.insert(choices,1,{"None",""})
    return choices
end

local function recipientAvailable(target)
    return target=="@master" or (target and A.roster[target]~=nil)
end

local function recipientLabel(target)
    if target=="@master" then return "Current Master Looter" end
    if not target or target=="" then return "Choose Recipient" end
    return A:FullDisplayName(target)..(recipientAvailable(target) and "" or " (not in raid)")
end

local function collectionEnabled(addon,config)
    return config.collection and (not addon.state or addon.state.autoCollect~=false)
end

function A:CaptureLootExceptionLink(link)
    local u=self.ui;local field=u and u.lootExceptionInput
    if not field or not field:IsVisible() or not field:HasFocus() or not self:CanConfigureRaid() then return false end
    link=self:EquipmentLink(link)
    if not link then return false end
    field:SetText(link);field:SetCursorPosition(#link)
    return true
end

-- Item-name lookup is only used when a leader explicitly adds an exception.
-- The saved list and all automatic loot routing continue to use numeric IDs.
function A:ResolveLootExceptionInput(value)
    local id=self:LootExceptionItemID(value)
    if id then return id end
    if (issecretvalue and issecretvalue(value)) or type(value)~="string" or #value>150 or value:find("[%c|]") then return end
    local query=value:match("^%s*(.-)%s*$")
    if query=="" or query:match("^%d+$") then return end
    local wanted=query:lower()
    local found={}
    local function match(name,candidate)
        if (issecretvalue and issecretvalue(name)) or type(name)~="string" or name:lower()~=wanted then return end
        local valid=self:LootExceptionItemID(candidate)
        if valid then found[valid]=true end
    end
    local ok,name,link=self.Client:Call("C_Item.GetItemInfo",query)
    if ok then match(name,link) end
    -- A cached native ID can be available even when the name lookup returns
    -- no hyperlink. Confirm the actual name before accepting that ID.
    if not next(found) then
        local ready,candidate=self.Client:Call("C_Item.GetItemInfoInstant",query)
        if ready and self:LootExceptionItemID(candidate) then
            local known,actual=self.Client:Call("C_Item.GetItemInfo",candidate)
            if known then match(actual,candidate) end
        end
    end
    -- Check already loaded raid-catalogue entries and items in local bags.
    -- One bounded scan per Add click, no item-ID probing or background polling.
    for _,entry in pairs(self.SoftRes and self.SoftRes.catalogue or {}) do
        if type(entry)=="table" then match(entry.name,entry.id) end
    end
    for bag=0,math.min(NUM_BAG_SLOTS or 4,5) do
        local readable,slots=self.Client:Call("C_Container.GetContainerNumSlots",bag)
        if readable and type(slots)=="number" and slots>=0 and slots<=100 then
            for slot=1,slots do
                local available,info=self.Client:Call("C_Container.GetContainerItemInfo",bag,slot)
                local item=available and type(info)=="table" and self:EquipmentLink(info.hyperlink)
                if item then match(item:match("|h%[([^%]]+)%]|h"),item) end
            end
        end
    end
    local result
    for candidate in pairs(found) do
        if result then return nil,"More than one item has that name. Paste the correct item link or enter its ID." end
        result=candidate
    end
    if result then return result end
    return nil,"Item name not found. Enter the full name of a known item, paste its link, or enter its ID."
end

function A:AddLootException(value)
    if not self:CanConfigureRaid() then return false end
    local id,why=self:ResolveLootExceptionInput(value)
    if not id then self:Print(why or "Enter an item name, link or ID, or drop an item on Add Item.");return false end
    local c=self:LootConfiguration()
    for _,existing in ipairs(c.exceptions) do
        if existing==id then self:Print("That item is already excluded.");return false end
    end
    if #c.exceptions>=100 then self:Print("The exception list supports up to 100 items.");return false end
    c.exceptions[#c.exceptions+1]=id
    if self:SaveLootConfiguration(c)==false then return false end
    self.Client:RequestItemDataIfMissing(id)
    return true
end
function A:RemoveLootException(id)
    if not self:CanConfigureRaid() then return false end
    local c=self:LootConfiguration()
    for i,value in ipairs(c.exceptions) do
        if value==id then table.remove(c.exceptions,i);return self:SaveLootConfiguration(c) end
    end
    return false
end

function A:LootRouteRecipientChoices() return recipientChoices() end
function A:LootRouteRecipientLabel(target) return target and target~="" and recipientLabel(target) or "None" end
function A:SelectLootRouteRecipient(index,reason,target,draft)
    if not self:CanConfigureRaid() or (target~="" and not recipientAvailable(target)) then return false end
    local c=draft and self.Copy(draft.settings.lootConfiguration) or self:LootConfiguration()
    local r=c.rules[index]
    if not r or r.action~="assign" then return false end
    local old=self:LootRoute(r,reason)
    self:AssignLootRoute(r,reason,target,old and old.note or "")
    if c.automatic and not self:CleanLootConfiguration(c) then c.automatic=false;self:Print("Automatic awards paused: set a recipient before enabling.") end
    if draft then
        local valid=self:CleanLootConfiguration(c)
        if not valid then return false end
        draft.settings.lootConfiguration=valid;self:RenderRaidSetup();return true
    end
    return self:SaveLootConfiguration(c)
end
function A:BuildLootConfigurationUI(u,window,text,button,edit,dropdown,position,section,row,switch)
    local content=u.settingsPages["Loot Configuration"].content
    u.lootConfigGroups={}
    local function group(key)
        local body=CreateFrame("Frame",nil,content)
        u.lootConfigGroups[key]=body
        return body
    end
    local collection=group("collection")
    u.lootCollection=button(collection,"",0,0,76,function()
        local c=A:LootConfiguration()
        c.collection=not collectionEnabled(A,c)
        A:SaveLootConfiguration(c)
    end);switch(u.lootCollection)
    row(collection,"Automatic Collection","Collect council loot for voting and eligible quest/key items for manual distribution; quest/key items are never tracked.",0,u.lootCollection,76)
    u.lootAutomatic=button(collection,"",0,0,76,function() local c=A:LootConfiguration();c.automatic=not c.automatic;A:SaveLootConfiguration(c) end);switch(u.lootAutomatic)
    row(collection,"Automatic Awards","Items set to Auto-Award to Recipient go straight to that player, without a council vote. Set a recipient and reason first.",72,u.lootAutomatic,76)
    u.lootBossPrompt=button(collection,"",0,0,76,function()
        local c=A:LootConfiguration();c.bossPrompt=not c.bossPrompt;A:SaveLootConfiguration(c)
    end);switch(u.lootBossPrompt)
    row(collection,"Collected Loot Distribution Prompt","Show the Master Looter newly collected council loot after a corpse closes. Distribute now or later.",144,u.lootBossPrompt,76)
    u.lootAutoArchive=button(collection,"",0,0,76,function()
        A:Act("archiveSetting",{enabled=not A:LootConfiguration().autoArchive})
    end);switch(u.lootAutoArchive)
    row(collection,"Automatic Archiving","Move confirmed deliveries to History after 2 minutes (sooner near active capacity). Pending or uncertain deliveries stay active.",216,u.lootAutoArchive,76)
    u.lootRoutingStatus=text(collection,"",11,0,-285,690);position(u.lootRoutingStatus,collection,0,285,function(w) return w end,44);u.lootRoutingStatus:Hide()
    local rules=group("rules")
    u.lootQualityRows={}
    for i=1,6 do
        local index=i;local r={};u.lootQualityRows[i]=r
        r.title=text(rules,qualities[i],12,0,0,170)
        r.action=button(rules,"",0,0,180,function() end)
        dropdown(r.action,{{"Ignore","ignore"},{"Collect for Council","council"},{actions.assign,"assign"}},function(value) local c=A:LootConfiguration();c.rules[index].action=value
            if value=="assign" and c.automatic and not A:CleanLootConfiguration(c) then c.automatic=false;A:Print("Automatic awards paused. Choose the recipient and reason, then enable them again.") end
            A:SaveLootConfiguration(c) end)
        r.routes={}
        for _,reason in ipairs(A.lootRouteReasons) do
            local key=reason
            local label=text(rules,key..":",11,0,0,100)
            local control=button(rules,"None",0,0,200,function() end)
            dropdown(control,recipientChoices,function(value) A:SelectLootRouteRecipient(index,key,value) end)
            local leftClick=control:GetScript("OnClick")
            control:RegisterForClicks("LeftButtonUp","RightButtonUp")
            control:SetScript("OnClick",function(b,mouse)
                if mouse=="RightButton" then
                    local c=A:LootConfiguration()
                    if A:LootRoute(c.rules[index],key) then A:OpenLootReason(index,nil,key) end
                elseif leftClick then leftClick(b,mouse) end
            end)
            r.routes[key]={label=label,control=control}
        end
        r.help=text(rules,"",11,0,0,690);r.help:SetMaxLines(2);r.help:SetHeight(30)
    end
    local exceptions=group("exceptions")
    u.lootExceptionHelp=text(exceptions,"Excluded items are left for manual distribution. Demonic Runes are excluded. Quest/key items may be collected for manual use but are never tracked; explicit exceptions prevent pickup.",12,0,0,690)
    u.lootExceptionHelp:SetMaxLines(3);u.lootExceptionHelp:SetHeight(48)
    u.lootExceptionInput=edit(exceptions,0,-73,540,"Item name, link or ID (shift-click, paste, or drag onto Add Item)")
    local function addException()
        if not A:CanConfigureRaid() then return end
        local ok,kind,id,link=A.Client:Invoke(GetCursorInfo)
        local cursor=ok and kind=="item"
        local value=cursor and (type(link)=="string" and link or id) or u.lootExceptionInput:GetText()
        if A:AddLootException(value) then
            u.lootExceptionInput:SetText("");u.lootExceptionInput:ClearFocus()
            if cursor then A.Client:Invoke(ClearCursor) end
            A:RenderLootConfigurationUI()
        end
    end
    u.lootExceptionAdd=button(exceptions,"Add Item",550,-73,120,addException)
    u.lootExceptionAdd:SetScript("OnReceiveDrag",addException)
    u.lootExceptionInput:SetScript("OnEnterPressed",addException)
    u.lootExceptionCount=text(exceptions,"",11,0,-111,690)
    u.lootExceptionRows={}
    u.createLootExceptionRow=function(index)
        local r={}
        r.itemFrame=CreateFrame("Frame",nil,exceptions)
        r.itemFrame:EnableMouse(true)
        r.icon=r.itemFrame:CreateTexture(nil,"ARTWORK")
        r.icon:SetSize(26,26);r.icon:SetPoint("LEFT",0,0)
        r.icon:SetTexCoord(.07,.93,.07,.93)
        r.label=text(r.itemFrame,"",12,34,-5,506);r.label:SetMaxLines(1)
        r.itemFrame:SetScript("OnEnter",function(frame)
            if not r.itemID then return end
            if pcall(A.SetHoveredItem,A,frame,r.link or ("item:"..r.itemID),"ANCHOR_RIGHT") then GameTooltip:Show()
            elseif GameTooltip:GetOwner()==frame then GameTooltip:Hide() end
        end)
        local function hideTooltip(frame)
            if GameTooltip:GetOwner()==frame then GameTooltip:Hide() end
        end
        r.itemFrame:SetScript("OnLeave",hideTooltip)
        r.itemFrame:SetScript("OnHide",hideTooltip)
        r.remove=button(exceptions,"Remove",550,0,120,function()
            if r.itemID then A:RemoveLootException(r.itemID);A:RenderLootConfigurationUI() end
        end)
        u.lootExceptionRows[index]=r
        return r
    end
    u.lootReason=window("NauseRaidToolsLootReason","Automatic Award Reason",560,310,true)
    u.lootReasonTitle=text(u.lootReason,"",14,20,-50,520)
    u.lootReasonPreset=button(u.lootReason,"Choose a Reason",20,-85,250,function() end)
    dropdown(u.lootReasonPreset,{{"Disenchanted","Disenchant"},{"Guild Bank","Guild Bank"},{"Other","Other"}},function(value) u.lootReasonChoice=value;u.lootReasonPreset:SetText(reasonLabels[value] or value) end)
    text(u.lootReason,"Recipient",11,20,-126,520)
    u.lootReasonRecipient=button(u.lootReason,"Current Master Looter",20,-145,520,function() end)
    dropdown(u.lootReasonRecipient,recipientChoices,function(value)
        local context=A.lootReasonContext
        if not context then return end
        if not recipientAvailable(value) then A:Print("That recipient has left the raid. Choose another player.");return end
        context.target=value
        u.lootReasonRecipient:SetText(recipientLabel(value))
    end)
    u.lootReasonNote=edit(u.lootReason,25,-205,510,"Optional note • up to 100 bytes");u.lootReasonNote:SetMaxLetters(100)
    u.lootReasonSave=button(u.lootReason,"Save Reason",20,-265,250,function()
        local context=A.lootReasonContext;local state=A.state
        if not context or not A:CanConfigureRaid() or context.sid~=(state and state.id or false)
            or context.revision~=(state and state.lootConfigRevision or NauseRaidToolsDB.raidSetupRevision or 0)
            or (context.draft and context.draft~=A.raidSetupDraft) then
            A:Print("Loot settings changed. Reopen Edit reason.");u.lootReason:Hide();return
        end
        local c=context.draft and A.Copy(context.draft.settings.lootConfiguration) or A:LootConfiguration()
        local r=c.rules[context.index]
        if not A:IsLootAwardReason(u.lootReasonChoice) then A:Print("Choose Disenchanted, Guild Bank or Other.");return end
        if not recipientAvailable(context.target) then
            A:Print("Choose a current raid member or the Current Master Looter.")
            u.lootReasonRecipient:SetText(recipientLabel(context.target))
            return
        end
        A:AssignLootRoute(r,u.lootReasonChoice,context.target,u.lootReasonNote:GetText())
        if context.draft then
            local clean=A:CleanLootConfiguration(c)
            if not clean then A:Print("Check the recipient, reason and note.");return end
            context.draft.settings.lootConfiguration=clean
            u.lootReason:Hide()
            A:RenderRaidSetup()
        elseif A:SaveLootConfiguration(c)~=false then
            u.lootReason:Hide()
        end
    end)
    button(u.lootReason,"Cancel",290,-265,250,function() u.lootReason:Hide();A.lootReasonContext=nil end)
    u.lootReason:HookScript("OnHide",function() A:CloseSettingsDropdown();u.lootReasonNote:ClearFocus();A.lootReasonContext=nil end)
end
function A:OpenLootReason(index,draft,reason)
    if not self:CanConfigureRaid() or not self.ui or not self.ui.lootQualityRows[index] then return end
    self:CloseSettingsDropdown()
    local c=draft and draft.settings.lootConfiguration or self:LootConfiguration()
    local r=c.rules[index];local u=self.ui
    local selected=reason and self:LootRoute(r,reason)
    local target=selected and selected.target or r.target~="" and r.target or "@master"
    self.lootReasonContext={index=index,draft=draft,target=target,sid=self.state and self.state.id or false,revision=self.state and self.state.lootConfigRevision or NauseRaidToolsDB.raidSetupRevision or 0}
    u.lootReasonRecipient:SetText(recipientLabel(target))
    u.lootReasonTitle:SetText(qualities[index]);u.lootReasonChoice=reason or r.reason
    u.lootReasonPreset:SetText(u.lootReasonChoice~="" and (reasonLabels[u.lootReasonChoice] or u.lootReasonChoice) or "Choose a Reason")
    u.lootReasonPreset:SetEnabled(not reason)
    u.lootReasonNote:SetText(selected and selected.note or r.note);u.lootReason:Show();self:FocusWindow(u.lootReason)
end
function A:LayoutLootConfiguration()
    local u=self.ui;if not u or not u.lootConfigGroups then return end
    local body=u.settingsHub:GetWidth()-260;local y=0
    local function at(o,x,top,w,h) o:ClearAllPoints();o:SetPoint("TOPLEFT",x,-top);o:SetSize(w,h) end
    local ruleHeight=0
    for _,r in ipairs(u.lootQualityRows) do ruleHeight=ruleHeight+(r.expanded and 112 or 60) end
    local tab=self:ActiveSettingsTab("Loot Configuration")
    local selected=tab and tab[2] or "collection"
    for _,key in ipairs({"collection","rules","exceptions","alerts"}) do
        local height=key=="collection" and (u.lootRoutingStatus:IsShown() and 335 or 276)
            or key=="rules" and ruleHeight or key=="alerts" and 560 or (138+(u.lootExceptionSize or 0)*34)
        local group=u.lootConfigGroups[key]
        if group then
            at(group,0,0,body,height);group:SetShown(selected==key)
            if selected==key then y=height end
        end
    end
    local top=0
    for _,r in ipairs(u.lootQualityRows) do
        at(r.title,0,top+5,140,20)
        at(r.action,148,top,175,28)
        for n,reason in ipairs(self.lootRouteReasons) do
            local route=r.routes[reason];local line=top+(n-1)*30
            at(route.label,331,line+4,100,20)
            at(route.control,433,line,math.max(130,body-433),27)
        end
        at(r.help,0,top+(r.expanded and 90 or 31),body,22)
        top=top+(r.expanded and 112 or 60)
    end
    at(u.lootExceptionHelp,0,0,body,48)
    at(u.lootExceptionInput.hint,0,55,body-130,15)
    at(u.lootExceptionInput,0,73,body-130,28)
    at(u.lootExceptionAdd,body-120,73,120,28)
    at(u.lootExceptionCount,0,111,body,18)
    for i,r in ipairs(u.lootExceptionRows) do
        local top=138+(i-1)*34
        at(r.itemFrame,0,top,body-130,28)
        at(r.label,34,5,math.max(1,body-164),22)
        at(r.remove,body-120,top,120,28)
    end
    u.settingsPages["Loot Configuration"].content:SetHeight(y)
    local scroll=u.settingsScrolls["Loot Configuration"];local current=scroll:GetVerticalScroll()
    if type(current)=="number" then scroll:SetVerticalScroll(math.min(current,math.max(0,y-scroll:GetHeight()))) end
end
function A:RenderLootConfigurationUI()
    local u=self.ui;if not u or not u.lootConfigGroups then return end
    local c=self:LootConfiguration();local editable=self:CanConfigureRaid()
    local collection=u.lootCollection
    collection:SetEnabled(editable)
    self:SetSettingsToggle(collection,collectionEnabled(self,c))
    u.lootAutomatic:SetEnabled(editable)
    self:SetSettingsToggle(u.lootAutomatic,c.automatic)
    u.lootBossPrompt:SetEnabled(editable);self:SetSettingsToggle(u.lootBossPrompt,c.bossPrompt)
    u.lootAutoArchive:SetEnabled(editable);self:SetSettingsToggle(u.lootAutoArchive,c.autoArchive)
    local pending,failed=0,0
    for _,intent in pairs(self.state and self.state.corpseRoutes or {}) do
        if intent.failed or (not intent.finished and self.Client:ServerTime()-intent.time>60) then failed=failed+1
        elseif not intent.finished then pending=pending+1 end
    end
    local summary=(pending>0 or failed>0) and ("Corpse assignments: "..pending.." awaiting verification, "..failed.." unresolved") or ""
    local status=self.demo and "Test mode: physical distribution disabled" or self.lootRoutingStatus or ""
    if summary~="" then status=status~="" and (status.." | "..summary) or summary end
    if self.archiveBlockedReason then status=status~="" and (status.." | "..self.archiveBlockedReason) or self.archiveBlockedReason end
    u.lootRoutingStatus:SetText(status)
    u.lootRoutingStatus:SetShown(status~="")
    for i,row in ipairs(u.lootQualityRows) do
        local r=c.rules[i];row.action:SetText(actions[r.action]);row.action:SetEnabled(editable)
        row.expanded=r.action=="assign"
        for _,reason in ipairs(self.lootRouteReasons) do
            local route=self:LootRoute(r,reason);local control=row.routes[reason]
            control.label:SetShown(row.expanded);control.control:SetShown(row.expanded)
            control.control:SetEnabled(editable and row.expanded)
            control.control:SetText(self:LootRouteRecipientLabel(route and route.target))
        end
        row.help:SetText(r.action=="assign" and "Equipment: Disenchant; materials: Guild Bank; Other: fallback. Right-click to edit a recipient note."
            or r.action=="ignore" and "Leave items for manual distribution." or "Collect eligible loot for council; no automatic award.")
    end
    u.lootExceptionSize=#c.exceptions
    u.lootExceptionCount:SetText(#c.exceptions==0 and "No item exceptions added." or (#c.exceptions.." / 100 excluded items"))
    u.lootExceptionInput:SetEnabled(editable)
    u.lootExceptionAdd:SetEnabled(editable and #c.exceptions<100)
    local tab=self:ActiveSettingsTab("Loot Configuration")
    if self.settingsPage=="Loot Configuration" and tab and tab[2]=="exceptions" then
        u.lootExceptionRequested=u.lootExceptionRequested or {}
        for index,id in ipairs(c.exceptions) do
            local r=u.lootExceptionRows[index] or u.createLootExceptionRow(index)
            if r.itemID~=id and GameTooltip:GetOwner()==r.itemFrame then GameTooltip:Hide() end
            r.itemID=id
            local ok,name,link=self.Client:Call("C_Item.GetItemInfo",id)
            if not ok or type(name)~="string" then name=nil end
            if not name and not u.lootExceptionRequested[id] then
                u.lootExceptionRequested[id]=true;self.Client:RequestItemDataIfMissing(id)
            end
            r.link=ok and self:EquipmentLink(link) or nil
            r.icon:SetTexture(self:ItemIcon({link=r.link or ("item:"..id)}))
            r.label:SetText((name or "Item").."  (#"..id..")")
            r.remove:SetEnabled(editable);r.remove:Show();r.itemFrame:Show()
        end
        for i=#c.exceptions+1,#u.lootExceptionRows do
            local r=u.lootExceptionRows[i];r.itemID=nil;r.link=nil;r.itemFrame:Hide();r.remove:Hide()
        end
    end
    if not editable then u.lootReason:Hide();self.lootReasonContext=nil end
    self:LayoutLootConfiguration()
end
