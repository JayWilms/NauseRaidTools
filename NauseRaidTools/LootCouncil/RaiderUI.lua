local _,A=...

local function knownProfessions(client, ok, ...)
    if not ok then return nil end
    local learned = {}
    for i = 1, 5 do
        local index = select(i, ...)
        if index ~= nil then
            if type(index) ~= "number" or index <= 0 then return nil end
            local found, _, _, _, _, _, _, skillLine = client:Call("GetProfessionInfo", index)
            if not found or type(skillLine) ~= "number" or skillLine <= 0 then return nil end
            learned[skillLine] = true
        end
    end
    -- Some clients omit trailing empty slots. Trust a resolved profession,
    -- or an explicit five-slot result when the character knows none.
    if next(learned) or select("#", ...) >= 5 then return learned end
end

function A:ResponseItems()
    local rows,hidden={},0
    local professions,config
    for _,item in ipairs(self.state and self.state.items or {}) do
        -- Keep expired rounds for review while awaiting an award. Completed
        -- awards belong in Voting/History, not a later response prompt.
        if (item.status=="open" or item.status=="closed") then
            config=config or self:LootConfiguration()
            if self:CouncilItemVisible(item,config) then
                local details = self:ItemDetails(item)
                local status, reason = self:ClassEligibility(item, nil, details)
                local _,profession = self:RecipeIdentity(item.link,details.classID,details.subclassID)
                if profession and professions == nil then
                    professions = knownProfessions(self.Client, self.Client:Call("GetProfessions")) or false
                end
                if status == "Restricted" or (profession and professions and not professions[profession]) then
                    hidden=hidden+1
                else rows[#rows+1]={item=item,status=status,reason=reason} end
            end
        end
    end
    return rows,hidden
end

-- Receipts are authoritative personal UI overlays, never replicated council state.
function A:PersonalResponse(item)
    if not item then return end
    local actual=item.responses[self.me]
    local receipt=self.responseReceipts and self.responseReceipts[item.id]
    if receipt and self.state and receipt.sid==self.state.id and receipt.round==item.responseRound
        and (not actual or receipt.revision>(actual.revision or 0)) then return receipt end
    return actual
end
function A:PendingPersonalResponse(item)
    local pending=item and self.pendingPersonalResponses and self.pendingPersonalResponses[item.id]
    if pending and self.state and pending.sid==self.state.id and pending.round==item.responseRound then
        local actual=item.responses[self.me]
        local same = actual and (actual.equipmentStamp == nil or pending.equipmentStamp == nil) and self:SameEquipment(actual.equipment,pending.equipment)
        if actual and actual.equipmentStamp~=nil and pending.equipmentStamp~=nil then same=actual.equipmentStamp==pending.equipmentStamp end
        if actual and actual.choice==pending.choice and actual.note==pending.note and same then
            self.pendingPersonalResponses[item.id]=nil;return
        end
        return pending
    end
end

-- The tick means the player has chosen, not that the host has acknowledged it.
-- Keep this local preview separate from authoritative council/award state.
function A:PersonalSelection(item)
    return self:PendingPersonalResponse(item) or self:PersonalResponse(item)
end
function A:PreparePersonalResponse(data)
    -- Retain the request sequence over a normal reload, so a delayed receipt
    -- from before the reload cannot acknowledge a different local selection.
    local db=NauseRaidToolsDB
    if not self.personalResponseSerial and type(db)=="table" and self.me then
        local prior=type(db.personalResponseSerials)=="table" and db.personalResponseSerials[self.me]
        if type(prior)=="number" and prior%1==0 and prior>=0 and prior<=1000000000 then self.personalResponseSerial=prior end
    end
    self.personalResponseSerial=(self.personalResponseSerial or 0)%1000000000+1
    if type(db)=="table" and self.me then
        if type(db.personalResponseSerials)~="table" then db.personalResponseSerials={} end
        db.personalResponseSerials[self.me]=self.personalResponseSerial
    end
    data.responseRequest=self.personalResponseSerial
    local item=self:ItemByID(data.item)
    local actual=item and self:PersonalResponse(item)
    data.expectedResponseRevision=actual and actual.revision or 0
    self.pendingPersonalResponses=self.pendingPersonalResponses or {}
    self.pendingPersonalResponses[data.item]={sid=data.sid,round=data.responseRound,request=data.responseRequest,choice=data.choice,
        note=data.note:gsub("[%c|]",""),equipment=self.Copy(data.equipment),equipmentStamp=data.equipmentStamp,
        data=self.Copy(data),createdAt=self.Client:Uptime(),queuedAt=self.Client:Uptime(),attempts=0}
end

function A:MarkPersonalResponseSent(id,request,sid)
    local pending=self.pendingPersonalResponses and self.pendingPersonalResponses[id]
    if pending and pending.request==request and pending.sid==sid then
        pending.sentAt=self.Client:Uptime();pending.attempts=(pending.attempts or 0)+1
    end
end

-- Retry only an unconfirmed current selection, never a vote or award. The
-- host compares the original response revision before accepting a retry.
-- Delay retries when its multipart traffic is still making progress.
function A:TickPendingPersonalResponses()
    if not next(self.pendingPersonalResponses or {}) then return end
    local now=self.Client:Uptime()
    local failed,changed=false,false
    for id,pending in pairs(self.pendingPersonalResponses) do
        local item=self.state and self:ItemByID(id)
        if not item or pending.sid~=self.state.id or pending.round~=item.responseRound then
            self.pendingPersonalResponses[id]=nil;changed=true
        elseif not self:PendingPersonalResponse(item) then changed=true
        elseif pending.data then
            if item.status~="open" or not self:CanRespondToItem(item) or now-(pending.createdAt or pending.queuedAt)>=120 then
                self.pendingPersonalResponses[id]=nil;failed,changed=true,true
            elseif not self.responseWorldLoading and not self.recoveryPending and not self:IsLeader()
                and not self.Client:Combat() and self.leader and self:RecoveryOnline(self.leader)~=false
                and not self:PersonalResponseQueued(pending.request,pending.sid) then
                local elapsed=now-(pending.sentAt or pending.queuedAt)
                local delay=self:ReceivingHostTransfer() and 45 or 12
                if elapsed>=delay then
                    if (pending.attempts or 0)<3 then
                        if self:Send({kind="request",data=self.Copy(pending.data)},self.leader) then
                            pending.queuedAt=now;pending.sentAt=nil
                            self.networkMetrics=self.networkMetrics or {}
                            self.networkMetrics.responseRetries=(self.networkMetrics.responseRetries or 0)+1
                        else
                            self.pendingPersonalResponses[id]=nil;failed,changed=true,true
                        end
                    else self.pendingPersonalResponses[id]=nil;failed,changed=true,true end
                end
            end
        end
    end
    if failed then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.responseTimeouts=(self.networkMetrics.responseTimeouts or 0)+1
        self:Print("A loot response was not confirmed. Checking the current session; respond again if the item is still open.")
        self:RequestSync()
    end
    if changed and self.Render then self:Render() end
end
function A:ClearPendingPersonalResponse(request)
    local changed=false
    for id,value in pairs(self.pendingPersonalResponses or {}) do
        if value.request==request then self.pendingPersonalResponses[id]=nil;changed=true end
    end
    if changed and self.ui then self:Render() end
end
function A:AcceptPersonalReceipt(data,deferRender)
    if type(data)~="table" or not self.state or data[1]~=self.state.id then return false end
    local item=type(data[2])=="number" and self:ItemByID(data[2])
    if not item or data[3]~=item.responseRound or type(data[4])~="number" or not self:ResponseOption(data[4],item)
        or type(data[5])~="number" or data[5]%1~=0 or data[5]<1 then return false end
    local old=self:PersonalResponse(item)
    if not old or data[5]>=(old.revision or 0) then
        self.responseReceipts=self.responseReceipts or {}
        self.responseReceipts[item.id]={sid=data[1],round=data[3],choice=data[4],revision=data[5]}
    end
    local pending=self:PendingPersonalResponse(item)
    if pending and pending.request==data[6] then self.pendingPersonalResponses[item.id]=nil end
    if not deferRender then self:Render() end
    return true
end

function A:SelectResponseItem(id)
    for _,row in ipairs(self:ResponseItems()) do
        if row.item.id==id then
            self.popupItem=id
            self.popupPinned={sid=self.state.id,item=id,round=row.item.responseRound}
            self:Render()
            return true
        end
    end
    return false
end

function A:ResponseEmptyMessage(hidden)
    if not self.state then return "No active session" end
    if (hidden or 0)>0 then return "No eligible items to show" end
    if #self.state.items==0 then return "No loot queued" end
    for _,item in ipairs(self.state.items) do
        if item.status=="queued" then return "Waiting for responses to open" end
    end
    return "Responses closed"
end

function A:HandleResponseItemModifiedClick(id)
    local item = self:ItemByID(id)
    local link = item and self:EquipmentLink(item.link)
    return link and type(HandleModifiedItemClick) == "function" and HandleModifiedItemClick(link)
end

function A:ResponseEligibilityKey(rows,hidden)
    local parts={self.state and self.state.id or "",tostring(hidden)}
    for _,row in ipairs(rows) do
        parts[#parts+1]=row.item.id..":"..(row.item.responseRound or 0)..":"..row.status
    end
    return table.concat(parts,"|")
end

function A:ResponseTooltipItem()
    if self.responseHoverCard then return self.responseHoverCard.item end
    return self.state and self:ItemByID(self.popupItem or 0)
end

function A:ClearResponsePanelComparison()
    if not self.responsePanelComparisonKey then return end
    self.responsePanelComparisonKey=nil
    local tip=self.ui.responseLootPane.tooltip
    local manager=TooltipComparisonManager
    if tip and manager and type(manager.Clear)=="function" then
        manager:Clear(tip)
    elseif tip and tip.shoppingTooltips and type(GameTooltip_HideShoppingTooltips)=="function" then
        GameTooltip_HideShoppingTooltips(tip)
    end
end

function A:ShowResponseItemTooltip(card,owner,keepFloating)
    local item=card.item
    if not item then return end
    self.responseHoverCard,self.responseHoverOwner=card,owner
    local pane=self.ui.responseLootPane
    local compare=owner==card.iconTarget
    if pane:IsVisible() then
        local previousKey=pane.itemKey
        self:RenderSelectedLootTooltip(pane,item)
        if pane.tooltip and pane.tooltip:IsShown() then
            if GameTooltip:GetOwner()==owner then GameTooltip:Hide() end
            if compare and type(GameTooltip_ShowCompareItem)=="function" then
                if not keepFloating or previousKey~=pane.itemKey or self.responsePanelComparisonKey~=pane.itemKey then
                    self:ClearResponsePanelComparison()
                    local tip=pane.tooltip
                    tip.shoppingTooltips=tip.shoppingTooltips or GameTooltip.shoppingTooltips
                    local ok=pcall(GameTooltip_ShowCompareItem,tip)
                    if ok then self.responsePanelComparisonKey=pane.itemKey end
                end
            else
                self:ClearResponsePanelComparison()
            end
            return
        end
    end
    self:ClearResponsePanelComparison()
    if keepFloating and GameTooltip:GetOwner()==owner and GameTooltip:IsShown() then return end
    self:SetHoveredItem(owner,item.link)
    self:AddItemFacts(GameTooltip,item)
    local eligibility=card.reason and ("Eligibility unknown: "..card.reason) or self:EligibilityText(item,self.me)
    GameTooltip:AddLine(eligibility,1,.8,.4,true)
    GameTooltip:Show()
    if compare and type(GameTooltip_ShowCompareItem)=="function" then
        GameTooltip_ShowCompareItem(GameTooltip)
    end
end

function A:ClearResponseItemTooltip(owner)
    if GameTooltip:GetOwner()==owner then GameTooltip:Hide() end
    if self.responseHoverOwner~=owner then return end
    self:ClearResponsePanelComparison()
    self.responseHoverCard,self.responseHoverOwner=nil,nil
    self:RenderSelectedLootTooltip(self.ui.responseLootPane,self:ResponseTooltipItem())
end

function A:BuildResponseCards(u,p,text,button,edit)
    u.responseProgress=text(p,"",13,16,-43,600)
    u.responseTooltipToggle=button(p,"Hide Tooltip",0,0,132,function()
        A:SetResponseTooltipPanelEnabled(not A:ResponseTooltipPanelEnabled())
    end)
    u.responseFooter=text(p,"",11,16,-460,600)
    u.responseVoting=button(p,"Open Voting",0,0,132,function() A:ShowVoting() end)
    self:StyleButtonOutline(u.responseVoting)
    local scroll=self:CreateScrollFrame(p)
    scroll:SetSize(600,382)
    u.responseScroll=scroll
    local child=CreateFrame("Frame",nil,scroll)
    child:SetSize(600,1)
    scroll:SetScrollChild(child)
    scroll.nrtListChild=child
    u.responseCardList=child
    u.responseCards={}

    -- Allocate cards as the list grows and reuse them for subsequent sessions.
    u.createResponseCard=function()
        local card=CreateFrame("Frame",nil,child,"BackdropTemplate")
        self:StylePanel(card)
        local header=CreateFrame("Frame",nil,card)
        header:SetPoint("TOPLEFT",8,-7)
        header:SetHeight(42)
        card.header=header
        card.icon=header:CreateTexture(nil,"ARTWORK")
        card.icon:SetPoint("TOPLEFT",1,-2);card.icon:SetSize(36,36)
        card.name=text(header,"",16,48,-3,300)
        card.facts=text(header,"",11,48,-24,300)
        card.name:SetMaxLines(1);card.facts:SetMaxLines(1)
        card.countdown=text(card,"",12,0,-14,108)
        card.countdown:ClearAllPoints();card.countdown:SetPoint("TOPRIGHT",-11,-14)
        card.countdown:SetJustifyH("RIGHT")
        card.badge=text(card,"",12,0,-14,150)
        card.badge:ClearAllPoints();card.badge:SetPoint("TOPRIGHT",-11,-14)
        card.badge:SetMaxLines(1);card.badge:SetJustifyH("RIGHT")
        local iconTarget=CreateFrame("Button",nil,header)
        iconTarget:SetAllPoints(card.icon)
        card.iconTarget=iconTarget
        local nameTarget=CreateFrame("Button",nil,header)
        nameTarget:SetPoint("TOPLEFT",card.name,"TOPLEFT")
        nameTarget:SetHeight(20)
        card.nameTarget=nameTarget
        for _,target in ipairs({iconTarget,nameTarget}) do
            target:SetScript("OnClick",function()
                if card.item and not A:HandleResponseItemModifiedClick(card.item.id) then
                    A:SelectResponseItem(card.item.id)
                end
            end)
            target:SetScript("OnEnter",function(owner) A:ShowResponseItemTooltip(card,owner) end)
            target:SetScript("OnLeave",function(owner) A:ClearResponseItemTooltip(owner) end)
            target:SetScript("OnHide",function(owner) A:ClearResponseItemTooltip(owner) end)
        end

        card.bar=CreateFrame("StatusBar",nil,card)
        card.bar:SetPoint("TOPLEFT",10,-55);card.bar:SetPoint("TOPRIGHT",-10,-55)
        card.bar:SetHeight(4)
        card.bar:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
        local background=card.bar:CreateTexture(nil,"BACKGROUND")
        background:SetAllPoints();background:SetColorTexture(.22,.19,.24,1)

        card.change=button(card,"Change",0,0,74,function()
            if not card.item then return end
            A.responseEditKey=card.key
            A:SelectResponseItem(card.item.id)
        end)
        card.change:ClearAllPoints();card.change:SetPoint("TOPRIGHT",-10,-29)
        card.change:SetHeight(20)
        card.note=edit(card,10,-103,240,"")
        card.note:SetMaxLetters(100);card.note.hint:Hide()
        card.note:SetScript("OnHide",function(box) box:ClearFocus() end)
        card.noteBytes=text(card,"0/100",11,0,0,56)
        card.noteBytes:SetJustifyH("RIGHT")
        card.note:SetScript("OnTextChanged",function(box)
            if not card.key then return end
            local value=box:GetText()
            A.noteDrafts[card.key]=value~="" and value or nil
            card.noteBytes:SetText(#value.."/100")
            card.noteBytes:SetTextColor(#value>100 and 1 or .8,#value>100 and .2 or .8,.6)
            card.noteToggle:SetText(A.responseNoteKey==card.key and "Hide Note" or value~="" and "Edit Note" or "Add Note")
            card.canSubmit=nil
        end)
        card.noteToggle=button(card,"Add Note",0,0,82,function()
            if not card.item then return end
            if A.responseNoteKey==card.key then
                A.responseNoteKey=nil
                card.note:ClearFocus()
                A:LayoutResponseCards()
            else
                A.responseNoteKey=card.key
                A:SelectResponseItem(card.item.id)
                card.note:SetFocus()
            end
        end)

        card.buttons={}
        for i=1,9 do
            local control=button(card,"",0,0,105,function(b)
                if not card.item or not b.choice or not b:IsEnabled() then return end
                local id,note=card.item.id,card.note:GetText()
                card.note:ClearFocus()
                local editKey,noteKey=A.responseEditKey,A.responseNoteKey
                A.responseEditKey,A.responseNoteKey=nil,nil
                A.popupItem,A.popupPinned=id,nil
                if A:Act("respond",{item=id,choice=b.choice,note=note})==false then
                    A.responseEditKey,A.responseNoteKey=editKey,noteKey
                    A:Render()
                end
            end)
            if control.SetMotionScriptsWhileDisabled then control:SetMotionScriptsWhileDisabled(true) end
            control:SetScript("OnEnter",function(b)
                if not b.reason then return end
                GameTooltip:SetOwner(b,"ANCHOR_TOP")
                GameTooltip:SetText(b.reason);GameTooltip:Show()
            end)
            control:SetScript("OnLeave",function() GameTooltip:Hide() end)
            card.buttons[i]=control
        end
        return card
    end
end

function A:LayoutResponseCards()
    local u=self.ui
    local scroll,child=u.responseScroll,u.responseCardList
    local width=math.max(1,scroll:GetWidth())
    local viewport=math.max(1,scroll:GetHeight())
    child:SetWidth(width)
    local maxColumns=math.max(1,math.min(10,math.floor((width-14)/86)))
    local top,revealTop,revealHeight=0
    for _,card in ipairs(u.responseCards) do
        if card.item then
            local actionCount=card.actions and #card.options+1 or 0
            local noteOpen=card.actions and self.responseNoteKey==card.key
            local columns=math.max(1,math.min(maxColumns,actionCount))
            local step=(width-14)/columns
            local buttonRows=math.ceil(actionCount/columns)
            local noteTop=66+buttonRows*30
            local height=card.actions and (noteTop+(noteOpen and 36 or 3)) or 56
            card:ClearAllPoints();card:SetPoint("TOPLEFT",0,-top);card:SetSize(width,height)
            card.header:SetWidth(math.max(1,width-(card.answered and 164 or 124)))
            card.name:SetWidth(math.max(1,card.header:GetWidth()-48))
            card.facts:SetWidth(card.name:GetWidth())
            card.nameTarget:SetWidth(math.max(1,math.min(card.name:GetWidth(),card.name:GetStringWidth())))
            for i=1,actionCount do
                local control=card.buttons[i]
                if i==actionCount then control=card.noteToggle end
                control:ClearAllPoints()
                control:SetWidth(math.max(1,step-6))
                control:SetPoint("TOPLEFT",10+(i-1)%columns*step,-(66+math.floor((i-1)/columns)*30))
            end
            card.note:ClearAllPoints();card.note:SetPoint("TOPLEFT",10,-noteTop);card.note:SetWidth(math.max(1,width-82))
            card.noteBytes:ClearAllPoints();card.noteBytes:SetPoint("TOPRIGHT",-12,-noteTop-6)
            if not noteOpen and card.note:HasFocus() then card.note:ClearFocus() end
            card.note:SetShown(noteOpen);card.noteBytes:SetShown(noteOpen)
            card.noteToggle:SetText(noteOpen and "Hide Note" or card.note:GetText()~="" and "Edit Note" or "Add Note")
            local selected=card.item.id==self.popupItem
            if selected and (self.responseCardSelected~=card.key or card.revealNote~=noteOpen and noteOpen) then
                revealTop,revealHeight=top,height
                self.responseCardSelected=card.key
            end
            card.revealNote=noteOpen
            top=top+height+8
        end
    end
    child:SetHeight(math.max(1,top-8))
    local offset=scroll:GetVerticalScroll() or 0
    if revealTop then
        if revealTop<offset or revealHeight>viewport then offset=revealTop
        elseif revealTop+revealHeight>offset+viewport then offset=revealTop+revealHeight-viewport end
    end
    local range=math.max(0,child:GetHeight()-viewport)
    offset=math.max(0,math.min(range,offset))
    if offset~=scroll:GetVerticalScroll() then scroll:SetVerticalScroll(offset) end
    self:RefreshScrollChrome(scroll,range,offset)
end

-- Rebind live item references on every revision, but only rebuild card
-- controls when the data visible to this raider actually changed.
function A:RefreshResponseCards(rows,hidden)
    local data={sid=self.state and self.state.id,hidden=hidden,selected=self.popupItem,
        editing=self.responseEditKey,note=self.responseNoteKey,itemData=self.itemPaintGeneration,rows={}}
    for i,row in ipairs(rows) do
        local item=row.item
        data.rows[i]={id=item.id,link=item.link,quality=item.quality,status=item.status,round=item.responseRound,
            duration=item.responseDuration,deadline=item.responseDeadline,popup=item.responsePopup,
            closeReason=item.responseCloseReason,eligible=row.status,reason=row.reason,
            responding=self:CanRespondToItem(item),response=self:PersonalSelection(item),
            sending=self:PendingPersonalResponse(item)~=nil,options=self:ResponseOptions(item)}
    end
    local snapshot=self:SharedSnapshot(data,self.responseCardPaint)
    if snapshot==self.responseCardPaint and #self.ui.responseCards>=#rows then
        for i,row in ipairs(rows) do self.ui.responseCards[i].item=row.item end
        self.responseEligibilityKey=self:ResponseEligibilityKey(rows,hidden)
        self:RenderResponseCardTimers()
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.responsePaintSkips=(self.networkMetrics.responsePaintSkips or 0)+1
        return false
    end
    self:RenderResponseCards(rows,hidden)
    self.responseCardPaint=snapshot
    return true
end

function A:RenderResponseCards(rows,hidden)
    local u=self.ui
    local answered=0
    for i,row in ipairs(rows) do
        local card=u.responseCards[i] or u.createResponseCard()
        u.responseCards[i]=card
        local item=row.item
        local key=self.state.id..":"..item.id..":"..(item.responseRound or 0)
        if card.key~=key then
            if self.responseHoverCard==card then self:ClearResponseItemTooltip(self.responseHoverOwner) end
            card.note:ClearFocus()
            card.key=key
            card.note:SetText(self.noteDrafts[key] or "")
        end
        local response=self:PersonalSelection(item)
        if response then answered=answered+1 end
        local editing=response and self.responseEditKey==key and self:CanRespondToItem(item)
        local actions=item.status=="open" and (not response or editing)
        card.item,card.reason,card.answered,card.actions=item,row.status=="Unknown" and (row.reason or "Awaiting item data"),response,actions
        card.icon:SetTexture(self:ItemIcon(item))
        local name,r,g,b=self:CollectedLootLabel(item);card.name:SetText(name);card.name:SetTextColor(r,g,b)
        card.facts:SetText(card.reason and ("Eligibility unknown: "..card.reason) or self:ItemSummary(item))
        local selected=item.id==self.popupItem
        self:StyleLootCard(card,selected)
        card.badge:SetShown(response~=nil and not editing)
        if response then
            card.badge:SetText((self:PendingPersonalResponse(item) and "Sending: " or "")..self:ResponseLabel(response.choice,item))
            card.badge:SetTextColor(.62,.84,.65)
        end
        card.change:SetShown(response~=nil and not editing and self:CanRespondToItem(item) and not self:PendingPersonalResponse(item))
        card.countdown:SetShown(not response or editing==true)
        card.bar:SetShown(actions==true and (item.responseDeadline~=nil or self:ResponsePopupRound(item)~=nil))
        card.bar:SetMinMaxValues(0,math.max(1,item.responseDuration or self.defaultResponseDuration))
        card.noteToggle:SetShown(actions==true)
        local options={}
        if actions then
            for _,opt in ipairs(self:ResponseOptions(item)) do
                if opt.enabled then options[#options+1]=opt end
            end
        end
        card.options=options
        card.transmog=nil
        for slot,b in ipairs(card.buttons) do
            local opt=options[slot]
            b.choice,b.reason,b.blocked=opt and opt.id,nil,nil
            b:SetShown(opt~=nil)
            if opt then
                if opt.transmog then
                    card.transmog=b
                    self:RefreshCardTransmog(card)
                end
                b:SetText(opt.label)
                b:GetFontString():SetTextColor(self:ResponseRGB(opt.id,item))
            end
        end
        card.canRespond,card.canSubmit=nil,nil
        card:Show()
    end
    for i=#rows+1,#u.responseCards do
        local card=u.responseCards[i]
        card.item,card.key,card.answered,card.options,card.reason,card.transmog=nil,nil,nil,nil,nil,nil
        card.note:ClearFocus()
        card:Hide()
    end
    local waiting=#rows-answered
    u.responseProgress:SetText(#rows>0 and (answered.." of "..#rows.." items answered") or self:ResponseEmptyMessage(hidden))
    u.responseFooter:SetText(hidden and hidden>0 and (hidden.." ineligible items hidden") or
        (waiting>0 and (waiting==1 and "1 item without a response" or waiting.." items without a response") or ""))
    self.responseEligibilityKey=self:ResponseEligibilityKey(rows,hidden)
    self:RenderResponseCardTimers()
end

function A:RefreshCardTransmog(card)
    local control=card.transmog
    if not control then return end
    local _,reason=self:TransmogResponseStatus(card.item)
    local blocked=reason~=nil
    if control.blocked~=blocked then card.canSubmit=nil end
    control.reason,control.blocked=reason,blocked
end

function A:TickResponseEligibility()
    if self.nrtBuildingUI or not self.ui or not self.ui.popup or not self.state then return end
    local now=self.Client:Uptime()
    if not self.responsePopupDeferred and now<(self.nextEligibilityPoll or 0) then return end
    self.nextEligibilityPoll=now+2
    local rows,hidden=self:ResponseItems()
    if (self.responsePopupDeferred and self:CanDisplayResponsePopup())
        or self.responseEligibilityKey~=self:ResponseEligibilityKey(rows,hidden) then self:Render()
    elseif self.ui.popup:IsVisible() then
        self:MarkResponsePopups(rows)
        for _,card in ipairs(self.ui.responseCards) do
            if card.item then self:RefreshCardTransmog(card) end
        end
    end
end
