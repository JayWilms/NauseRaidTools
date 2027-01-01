local _, A = ...
local function move(object, parent, x, y, w, h)
    object:SetParent(parent); object:ClearAllPoints(); object:SetPoint("TOPLEFT", x, -y)
    if w then object:SetWidth(w) end
    if h then object:SetHeight(h) end
end
function A:VotingResponseLabel(item,response)
    if response.autoPass and response.choice==6 then return "Auto Pass" end
    if response.choice~=0 then return self:ResponseLabel(response.choice,item) end
    return item.status=="open" and "Waiting…" or "No response"
end
-- Use the same authorised private view as the count, never raw ballots.
-- In particular, a concealed or stale view must not reveal voter identities.
function A:AddCandidateVotesTooltip(tooltip,item,candidate,view)
    view = view or self:VisibleVoting(item)
    tooltip:AddLine("Votes for " .. self:FullDisplayName(candidate),1,.82,.45)
    if not view.totals then
        tooltip:AddLine("Vote results are not visible yet.",.75,.75,.75,true)
    else
        local count=view.totals[candidate] or 0
        if count==0 then
            tooltip:AddLine("No votes yet.",.75,.75,.75)
        elseif not view.voterNames then
            tooltip:AddLine("Voter names are hidden by the voting rules.",.75,.75,.75,true)
        else
            local voters=view.voterNames[candidate] or {}
            for _,voter in ipairs(voters) do tooltip:AddLine(self:FullDisplayName(voter),1,1,1) end
            if #voters==0 then tooltip:AddLine("Voter names unavailable.",.75,.75,.75,true) end
        end
    end
end

function A:ShowCandidateVotesTooltip(button,view)
    local row=button:GetParent()
    local item=self.state and self:ItemByID(self.selectedItem)
    if not item or not row.candidate or not self:CanViewCouncil() or not row:IsShown() then
        if GameTooltip:GetOwner()==button then GameTooltip:Hide() end
        return
    end
    GameTooltip:SetOwner(button,"ANCHOR_RIGHT")
    GameTooltip:ClearLines()
    self:AddCandidateVotesTooltip(GameTooltip,item,row.candidate,view)
    GameTooltip:Show()
end

function A:OpenCandidateResponseMenu(row)
    local state = self.state
    local item = state and self:ItemByID(self.selectedItem)
    local target = row.candidate
    if not self:IsMaster() or not self:CanChangeCandidateResponse(item,target) then return end
    local previous, choices = item.responses[target], {}
    for _, option in ipairs(self:ResponseOptions(item)) do
        if option.enabled and (not previous or previous.choice ~= option.id) then
            choices[#choices+1] = {"Change response to " .. option.label, option.id}
        end
    end
    if #choices == 0 then return end
    local sid, round, id = state.id, item.responseRound, item.id
    local revision = previous and previous.revision or 0
    GameTooltip:Hide()
    self:OpenSettingsDropdown(row,choices,function(choice)
        local current = self.state and self:ItemByID(self.selectedItem)
        if not current or self.state.id ~= sid or current.id ~= id or row.candidate ~= target
            or not self:IsMaster() then return end
        self:Act("overrideResponse",{item=id,target=target,choice=choice,responseRound=round,expectedRevision=revision})
    end,240)
end

function A:CouncilAwardAction(item,target)
    if not item or item.status~="awarded" or item.winner~=target then
        return "Award",self:CanAwardCandidate(item,target),nil
    end
    local entry=self:TrackedForItem(item)
    if entry and entry.delivery=="delivered" then return "Delivered",false,nil,"Delivery has been confirmed." end
    if self.demo then return "Awarded",false,nil,"Simulated items cannot be traded." end
    if not entry or entry.manual then return "Awarded",false,nil,"No verified bag copy. Use Loot > Manage to confirm manual delivery." end
    if entry.holder==item.winner then return "Already held",false,nil,"The winner already holds this item. Confirm delivery through Loot > Manage." end
    if entry.holder~=self.me then return "Trade",false,nil,"The recorded item holder must start the trade from their addon." end
    if self:EntryInTrade(entry,item.winner) then return "In trade",false,nil,"A trade with the winner is already open." end
    return "Trade",true,entry.id,"Trade pending awarded items to "..self:DisplayName(item.winner)..". Both players must accept the trade."
end

function A:UseCouncilAwardAction(target)
    local item=self.state and self:ItemByID(self.selectedItem)
    local _,enabled,tracked=self:CouncilAwardAction(item,target)
    if not enabled then return false end
    if tracked then return self:StartTrade(tracked) end
    self.selectedCandidate=target
    self:ReviewAward(target)
    return true
end

function A:MoveVotingRail(direction)
    if not self.ui or not self:CanViewCouncil() then return end
    self:ScrollLootList(self.ui.votingItemRail,direction*43)

end

function A:CycleCouncilItem(direction)
    local items=self:CouncilDisplayItems()
    if #items==0 then return end
    local index=1
    for i,item in ipairs(items) do if item.id==self.selectedItem then index=i;break end end
    local target=math.max(1,math.min(#items,index+direction))
    if target==index then return end
    self.selectedItem=items[target].id
    self.itemPage=math.floor((target-1)/(self.votingItemRows or 9))
    self.candidatePage,self.selectedCandidate=0,nil
    self:Render()
end

function A:PrepareVotingAdvance(kind,item,target)
    self.pendingVotingAdvance=nil
    if not self.ui or not self.ui.main:IsShown() then return end
    self.pendingVotingAdvance={sid=self.state.id,item=item.id,round=item.round,
        kind=kind,target=target,responseRevision=self:CandidateResponseRevision(item,target),
        expires=self.Client:ServerTime()+30}
end

local function voteAvailable(self, item)
    return (item.status == "open" or item.status == "closed") and item.voting == "open"
        and (not item.deadline or self.Client:ServerTime() < item.deadline)
end

local function voteCandidate(self, item, name)
    return self:CandidateResponseRevision(item,name) ~= nil
        and (item.votingSelfVotes or name ~= self.me)
end

local function hasVoteCandidate(self, item)
    if not voteAvailable(self, item) then return false end
    local own = self:VisibleVoting(item).ownBallot
    local choices = own and own.choices or {}
    local rules = item.votingRules or self.state.rules
    if rules and rules.limit > 1 then
        local count = 0
        for _ in pairs(choices) do count = count + 1 end
        if count >= rules.limit then return false end
    end
    for name in pairs(self.roster) do
        if not choices[name] and voteCandidate(self, item, name) then return true end
    end
    return false
end

function A:ApplyVotingAdvance()
    local p=self.pendingVotingAdvance;if not p then return end
    local item=self.state and self:ItemByID(p.item)
    if not item or self.state.id~=p.sid or item.round~=p.round or self.selectedItem~=p.item
        or not self.ui.main:IsShown() or not self:CanViewCouncil() or self.Client:ServerTime()>p.expires then
        self.pendingVotingAdvance=nil;return
    end
    local complete
    if p.kind=="vote" then
        if not self:IsCouncil() then self.pendingVotingAdvance=nil;return end
        local own=self:VisibleVoting(item).ownBallot
        complete=own and own.choices and own.choices[p.target]
            and own.versions and own.versions[p.target]==p.responseRevision
    else
        complete=item.status=="awarded" and item.winner==p.target and item.awardedBy==self.me
    end
    if not complete then return end
    self.pendingVotingAdvance=nil
    local afterCurrent = false
    for i, candidate in ipairs(self:CouncilDisplayItems()) do
        if afterCurrent and (p.kind ~= "vote" or hasVoteCandidate(self, candidate)) then
            self.selectedItem = candidate.id
            self.itemPage = math.floor((i - 1) / (self.votingItemRows or 9))
            self.candidatePage, self.selectedCandidate = 0, nil
            return
        end
        if candidate.id == p.item then afterCurrent = true end
    end
end

local function tip(button)
    button:SetScript("OnEnter", function(self)
        if self.link then A:SetHoveredItem(self, self.link); GameTooltip:Show() end
    end)
    button:SetScript("OnLeave", function() GameTooltip:Hide() end)
end
function A:VotingRecoveryAction(item)
    if not self:IsMaster() or not item or (item.status~="open" and item.status~="closed") then return end
    if item.voting=="idle" then return "openVoting","Resume Voting" end
    return "resetVoting","Reset Voting"
end

function A:RecoverSelectedBallot()
    local item=self.state and self:ItemByID(self.selectedItem)
    local action=self:VotingRecoveryAction(item)
    if action=="openVoting" then return self:Act(action,{item=item.id}) end
    if action=="resetVoting" then
        local dialog=self:ShowConfirmation("NAUSERAIDTOOLS_RESET_BALLOT",item.link)
        if dialog then dialog.data={sid=self.state.id,item=item.id} end
    end
end

function A:BuildCouncilUI(u, window, text, button)
    local f = u.main
    f:HookScript("OnHide",function() A.pendingVotingAdvance=nil end)
    f:SetSize(1100, 640); f.title:SetText("Nause Raid Tools - Voting")
    -- Keep one saved/movable footprint, with a voting surface and two aligned
    -- right-hand panes. Columns and pane bounds reflow at normal text scale.
    f:SetBackdrop(nil)
    u.votingSurface=CreateFrame("Frame",nil,f,"BackdropTemplate")
    u.votingSurface:SetPoint("TOPLEFT",0,0);u.votingSurface:SetSize(780,640)
    local level=f:GetFrameLevel()
    if type(level)=="number" then u.votingSurface:SetFrameLevel(level) end
    u.votingSurface.nrtMetalWindow=true
    self:StylePanel(u.votingSurface)
    f.closeButton:ClearAllPoints();f.closeButton:SetPoint("TOPLEFT",746,-4)
    move(f.title, f, 80, 12, 650)
    u.session = window("NauseRaidToolsSession", "Session Controls", 930, 235)
    for i, key in ipairs({"start", "finish", "settings", "readiness", "resume", "lootHistory"}) do
        move(u[key], u.session, 20 + (i-1)*150, 60, 140)
    end
    -- Keep manual item entry and its hint together in a separate management area.
    move(u.itemInput, u.session, 25, 130, 650); move(u.add, u.session, 700, 130, 150)
    text(u.session, "Shift-click an item into the entry field. Master looter adds and releases loot.", 11, 25, -110, 850)
    u.timers:Hide(); u.railLabel:Hide(); u.oldHeading:Hide(); u.oldFooter:Hide()
    -- The hint was originally created directly on the main frame.
    if f.GetRegions then
        for _, region in ipairs({f:GetRegions()}) do
            if region.GetText and region:GetText() == "Shift-click an item here to add it to the session" then region:Hide() end
        end
    end
    move(u.status, f, 80, 40, 610)
    u.votingCard=CreateFrame("Frame",nil,f,"BackdropTemplate")
    self:StylePanel(u.votingCard)
    self:StyleLootCard(u.votingCard,true)
    u.votingCard:SetFrameLevel(u.votingSurface:GetFrameLevel()+1)
    move(u.itemTitle, u.votingCard, 51, 6, 570)
    move(u.itemDetails, u.votingCard, 51, 27, 570)
    move(u.itemIcon, u.votingCard, 8, 6, 36, 36)
    u.votingItemHover=CreateFrame("Button",nil,u.votingCard)
    u.votingItemHover:SetAllPoints(u.itemIcon)
    u.votingItemHover:SetScript("OnEnter",function(button)
        local item=A.state and A:ItemByID(A.selectedItem)
        if not item then return end
        A:SetHoveredItem(button,item.link)
        A:AddItemFacts(GameTooltip,item)
        GameTooltip:Show()
    end)
    u.votingItemHover:SetScript("OnLeave",function() GameTooltip:Hide() end)
    u.votingItemHover:SetScript("OnHide",function() GameTooltip:Hide() end)
    u.votingItemHover:Hide()
    move(u.itemStatus, u.votingCard, 51, 46, 420, 15); u.itemStatus:SetJustifyV("TOP");u.itemStatus:SetMaxLines(1)
    u.councilResponseBar = CreateFrame("StatusBar", nil, u.votingCard)
    u.councilResponseBar:SetPoint("TOPLEFT", 8, -66); u.councilResponseBar:SetHeight(4)
    local track=u.councilResponseBar:CreateTexture(nil,"BACKGROUND")
    track:SetAllPoints();track:SetColorTexture(.22,.19,.24,1)
    u.councilResponseBar:SetStatusBarTexture("Interface/TargetingFrame/UI-StatusBar")
    u.councilCountdown=text(u.votingCard,"",12,0,0,120)
    u.councilCountdown:ClearAllPoints()
    u.councilCountdown:SetPoint("TOPRIGHT",-8,-9)
    u.councilCountdown:SetJustifyH("RIGHT")
    u.councilCountdown:SetTextColor(.92,.78,.51)
    u.votingItemRail=self:CreateScrollFrame(f)
    u.votingItemRail:SetPoint("TOPLEFT",10,-66);u.votingItemRail:SetSize(45,9*43)
    u.votingItemChild=CreateFrame("Frame",nil,u.votingItemRail)
    u.votingItemChild:SetSize(45,1);u.votingItemRail:SetScrollChild(u.votingItemChild)
    local function wheel(_,delta) A:ScrollLootList(u.votingItemRail,-delta*43) end
    u.votingItemRail:EnableMouseWheel(true);u.votingItemRail:SetScript("OnMouseWheel",wheel)
    for i, b in ipairs(u.itemButtons) do
        move(b, u.votingItemChild, 5, (i-1)*43, 38, 38)
        b:EnableMouseWheel(true);b:SetScript("OnMouseWheel",wheel)
        b:SetNormalTexture(""); b:SetPushedTexture("")
        self:StylePanel(b)
        b.icon = b:CreateTexture(nil, "ARTWORK"); b.icon:SetPoint("TOPLEFT", 4, -4); b.icon:SetSize(30, 30)
        b.voteMark = b:CreateTexture(nil, "OVERLAY")
        b.voteMark:SetTexture("Interface/RaidFrame/ReadyCheck-Ready")
        b.voteMark:SetPoint("BOTTOMRIGHT", 3, -3); b.voteMark:SetSize(22, 22); b.voteMark:Hide()
    end
    self:StyleRailArrow(u.itemPrev,-1);self:StyleRailArrow(u.itemNext,1)
    move(u.itemPrev,f,16,478,22,22);move(u.itemNext,f,42,478,22,22)
    move(u.itemPages,f,15,458,50,14);u.itemPages:SetJustifyH("CENTER");u.itemPages:SetFont(STANDARD_TEXT_FONT,10)
    local columns = {{"Name",0,110},{"Rank",112,64},{"Role",178,48},{"Response",228,130},{"Equipped",360,56},{"Tier",418,86},{"Votes",506,40},{"Vote",548,52},{"Notes",602,22},{"Award",626,70}}
    local heading=f:CreateTexture(nil,"BACKGROUND");u.councilHeadingBackground=heading;u.councilHeadings={}
    heading:SetPoint("TOPLEFT",76,-143);heading:SetSize(700,21);heading:SetColorTexture(0.13,0.14,0.17,1)
    for i,col in ipairs(columns) do local label=text(f,col[1],11,80+col[2],-145,col[3]);label:SetTextColor(0.80,0.74,0.57);u.councilHeadings[i]=label end
    u.councilEmpty=text(f,"",13,100,-190,640)
    u.councilEmpty:SetHeight(100);u.councilEmpty:SetJustifyH("CENTER");u.councilEmpty:SetJustifyV("TOP")
    for i, row in ipairs(u.candidates) do
        move(row, f, 76, 164+(i-1)*22, 700, 22)
        row:SetNormalTexture(""); row:SetPushedTexture("")
        row:GetFontString():Hide()
        self:StyleDataRow(row,i)
        row.cells = {}
        for j, col in ipairs(columns) do row.cells[j] = text(row, "", 11, 4+col[2], -5, col[3]); row.cells[j]:SetMaxLines(1) end
        row.gear = {}
        for j=1,2 do
            local gear = CreateFrame("Button", nil, row); gear:SetPoint("TOPLEFT", 364+(j-1)*26, -1); gear:SetSize(20,20)
            gear.icon = gear:CreateTexture(nil,"ARTWORK"); gear.icon:SetAllPoints(); tip(gear); row.gear[j]=gear
        end
        row.tierHover=CreateFrame("Button",nil,row)
        row.tierHover:SetHeight(20)
        row.tierHover:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        row.tierHover:SetScript("OnClick",function(_,mouse)
            local action=row:GetScript("OnClick")
            if action then action(row,mouse) end
        end)
        row.tierHover:SetScript("OnEnter",function(b)
            if not row.tierProgress then return end
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
            A:AddTierProgressTooltip(GameTooltip,row.tierProgress)
            GameTooltip:Show()
        end)
        local function hideTierTooltip(b) if GameTooltip:GetOwner()==b then GameTooltip:Hide() end end
        row.tierHover:SetScript("OnLeave",hideTierTooltip)
        row.tierHover:SetScript("OnHide",hideTierTooltip)
        row.voteHover=CreateFrame("Button",nil,row)
        row.voteHover:SetPoint("TOPLEFT",510,-1);row.voteHover:SetSize(40,20)
        row.voteHover:RegisterForClicks("LeftButtonUp","RightButtonUp")
        row.voteHover:SetScript("OnClick",function(_,mouse)
            local action=row:GetScript("OnClick")
            if action then action(row,mouse) end
        end)
        row.voteHover:SetScript("OnEnter",function(b) A:ShowCandidateVotesTooltip(b) end)
        row.voteHover:SetScript("OnLeave",hideTierTooltip)
        row.voteHover:SetScript("OnHide",hideTierTooltip)
        row.pick = button(row, "Vote", 466, -1, 66, function()
            A.selectedCandidate = row.candidate; A:VoteForCandidate()
        end); row.pick:SetHeight(20)
        row.cells[8]:Hide()
        local function showNote(b)
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT");GameTooltip:ClearLines()
            GameTooltip:AddLine(b.player or "Raider")
            GameTooltip:AddLine(b.hasNote and b.note or "No note provided.",1,1,1,true)
            if b.changedBy then GameTooltip:AddLine("Response changed by " .. A:DisplayName(b.changedBy),1,.8,.4,true) end
            GameTooltip:Show()
        end
        row.noteButton=button(row,"",552,-1,22,showNote);row.noteButton:SetHeight(20);row.noteButton:SetBackdrop(nil);row.cells[9]:Hide()
        -- A small document drawn from solid textures, with no client-specific
        -- icon asset or red panel-button artwork.
        local n=row.noteButton
        -- Separate strokes cannot be reordered into a solid block by texture
        -- batching, unlike an outer fill covered by a same-layer inner fill.
        n.paper=n:CreateTexture(nil,"OVERLAY");n.paper:SetPoint("TOPLEFT",5,-2);n.paper:SetSize(1,16)
        n.edges={}
        for _,v in ipairs({{5,-2,12,1},{16,-2,1,16},{5,-17,12,1}}) do
            local edge=n:CreateTexture(nil,"OVERLAY");edge:SetPoint("TOPLEFT",v[1],v[2]);edge:SetSize(v[3],v[4]);n.edges[#n.edges+1]=edge
        end
        n.lines={}
        for line=1,3 do
            local t=n:CreateTexture(nil,"OVERLAY");t:SetPoint("TOPLEFT",8,-5-(line-1)*4);t:SetSize(line==3 and 4 or 6,1);n.lines[line]=t
        end
        row.noteButton:SetScript("OnEnter",showNote)
        row.noteButton:SetScript("OnLeave",function() GameTooltip:Hide() end)
        row.award = button(row,"Award",596,-1,78,function()
            A:UseCouncilAwardAction(row.candidate)
        end);row.award:SetHeight(20);row.cells[10]:Hide()
        row.award:SetScript("OnEnter",function(b)
            local item=A.state and A:ItemByID(A.selectedItem)
            if not item or not row.candidate then return end
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT")
            GameTooltip:ClearLines()
            local label,_,_,notice=A:CouncilAwardAction(item,row.candidate)
            GameTooltip:AddLine(label.." • "..A:DisplayName(row.candidate))
            GameTooltip:AddLine(notice or A:EligibilityText(item,row.candidate),1,0.8,0.4,true)
            GameTooltip:Show()
        end)
        row.award:SetScript("OnLeave",function() GameTooltip:Hide() end)
    end
    u.playerPagePrevious,u.playerPageNext=u.candidatePrev,u.candidateNext
    u.playerPagePrevious:SetText("Players <");u.playerPageNext:SetText("Players >")
    move(u.selection,f,125,469,375); move(u.playerHistory,f,510,463,110); u.compareGear:Hide()
    u.playerHistoryTitle:Hide(); for _, row in ipairs(u.playerHistoryRows) do row:Hide() end
    u.votingResponses=button(f,"My Responses",635,-580,125,function() A:ShowResponses() end)
    u.votingLoot=button(f,"Loot",770,-580,70,function()
        if not A:IsMaster() then return end
        u.main:Hide();u.voting:Hide()
        A:ShowLootWindow("timer")
    end)
    move(u.open,f,80,580,160)
    u.open:SetScript("OnEnter",function(b)
        GameTooltip:SetOwner(b,"ANCHOR_TOP")
        GameTooltip:AddLine("Reroll Item")
        GameTooltip:AddLine("Only the selected item: restart its response timer and clear council votes. All player responses, notes and gear snapshots are cleared; everyone must choose again. Other items are unaffected.",1,1,1,true)
        GameTooltip:Show()
    end)
    u.open:SetScript("OnLeave",function() GameTooltip:Hide() end)
    u.votingRecovery=button(f,"Resume Voting",635,-73,130,function() A:RecoverSelectedBallot() end)
    u.votingRecovery:Hide()
    move(u.correctAward,u.session,320,201,170)
    move(u.votingProgress,f,80,503,680); move(u.votingOwn,f,80,535,690,42)
    u.vote:Hide(); u.votingDesk:Hide()
    f:SetScript("OnEnter",nil);f:SetScript("OnLeave",nil)
    u.selectedLootPane=self:BuildSelectedLootTooltip(f,text,"NauseRaidToolsSelectedLootTooltip",function()
        return A.state and A:ItemByID(A.selectedItem)
    end)
    self:BuildVotingHistory(u,f,text,button)
end
function A:ParentVotingContent()
    local u=self.ui
    local frame,surface=u.main,u.votingSurface
    -- The opaque voting surface must own its content. Sibling regions on the
    -- outer frame can be painted underneath it after hide/show or focus changes.
    local excluded={[surface]=true,[frame.nrtHeader]=true}
    if frame.resizeGrip then excluded[frame.resizeGrip]=true end
    if frame.nrtDialogBlocker then excluded[frame.nrtDialogBlocker]=true end
    if u.selectedLootPane then excluded[u.selectedLootPane]=true end
    if u.votingHistory then excluded[u.votingHistory.frame]=true end
    for _,child in ipairs({frame:GetChildren()}) do
        if not excluded[child] then child:SetParent(surface) end
    end
    for _,region in ipairs({frame:GetRegions()}) do
        if not (frame.nrtRoundRegions and frame.nrtRoundRegions[region]) then region:SetParent(surface) end
    end
end
function A:LayoutVotingColumns(surface,compactMode)
    local u=self.ui
    local width=surface-80
    local countRows=#u.candidates
    if u.votingLayoutWidth==width and u.votingLayoutMode==compactMode and u.votingLayoutRows==countRows then return end
    local mix=math.max(0,math.min(1,(width-440)/260))
    local base=compactMode and {74,0,0,68,70,86,42,48,32,56}
        or {80,43,35,80,70,86,42,48,34,56}
    local count=compactMode and 8 or 10
    local available=math.max(1,width-count*2-4)
    local total=0
    for _,size in ipairs(base) do total=total+size end
    local extra=math.max(0,available-total)
    local scale=math.min(1,available/total)
    local growth={.35,0,0,.13,.07,.22,0,.07,0,.16}
    local columns,x={},0
    for i=1,#base do
        local size=math.floor(base[i]*scale+extra*growth[i])
        columns[i]={x=x,width=size}
        local label=u.councilHeadings[i]
        label:ClearAllPoints();label:SetPoint("TOPLEFT",80+x,-145);label:SetWidth(size)
        label:SetHeight(16);label:SetMaxLines(1);label:SetShown(size>0)
        if i==9 then label:SetText("Note") end
        if i==6 then label:SetText("Tier") end
        if size>0 then x=x+size+2 end
    end
    u.councilHeadingBackground:SetWidth(width)
    for _,row in ipairs(u.candidates) do
        row:SetWidth(width)
        for i,cell in ipairs(row.cells) do
            cell:ClearAllPoints();cell:SetPoint("TOPLEFT",4+columns[i].x,-5);cell:SetWidth(columns[i].width)
            cell:SetShown(i~=8 and i~=9 and i~=10 and columns[i].width>0)
        end
        for i,gear in ipairs(row.gear) do
            local offset=(i-1)*24
            gear:ClearAllPoints();gear:SetPoint("TOPLEFT",4+columns[5].x+offset,-1)
        end
        row.tierHover:ClearAllPoints();row.tierHover:SetPoint("TOPLEFT",4+columns[6].x,-1);row.tierHover:SetWidth(columns[6].width)
        row.voteHover:ClearAllPoints();row.voteHover:SetPoint("TOPLEFT",4+columns[7].x,-1);row.voteHover:SetWidth(columns[7].width)
        row.pick:ClearAllPoints();row.pick:SetPoint("TOPLEFT",4+columns[8].x,-1);row.pick:SetWidth(math.max(1,columns[8].width-2))
        row.noteButton:ClearAllPoints();row.noteButton:SetPoint("TOPLEFT",4+columns[9].x+(columns[9].width-22)/2,-1)
        row.award:ClearAllPoints();row.award:SetPoint("TOPLEFT",4+columns[10].x,-1);row.award:SetWidth(math.max(1,columns[10].width-2))
    end
    u.compactVoting=mix<0.5
    u.votingCompactLayout=compactMode
    u.votingLayoutWidth,u.votingLayoutMode,u.votingLayoutRows=width,compactMode,countRows
end

function A:RenderCouncilVotePending(item)
    if not self.ui then return end
    local pending=self:PendingCouncilVote(item)
    if not pending then return end
    for _,row in ipairs(self.ui.candidates) do
        if row.candidate then
            row.pick:SetEnabled(false)
            if row.candidate==pending.target then row.pick:SetText("Sending…") end
        end
    end
    self.ui.pickCandidate:SetText("Sending Vote…")
    self.ui.pickCandidate:SetEnabled(false)
end

function A:RenderCouncilTable(item, candidates, draft)
    self.ui.votingLoot:SetShown(self:IsMaster())
    local u = self.ui
    local empty
    if not self.state then empty="No active session.\nThe raid leader can start one in Settings > Session."
    elseif #self.state.items==0 then empty="No loot queued.\nThe master looter can queue items from Loot."
    elseif not item then empty="Select an item on the left to view its responses."
    elseif not (self:IsCouncil() or self:IsMaster()) then empty="Council voting is available to council members and the master looter."
    elseif #candidates==0 then
        if item.status=="queued" then empty="Responses have not opened yet.\nThe master looter can open responses for this item."
        elseif item.status=="open" then empty="Waiting for raider responses."
        else empty="No responses recorded for this item." end
    end
    u.councilEmpty:SetText(empty or "");u.councilEmpty:SetShown(empty~=nil)
    self:RenderSelectedLootTooltip(u.selectedLootPane,item)
    self:StyleLootCard(u.votingCard,item~=nil)
    local tier = item and self:TierAwardItem(item.link)
    local tierHistory = tier and #candidates>0 and self:TierAwardHistory() or {}
    local ballotView=item and self:VisibleVoting(item)
    local own=ballotView and ballotView.ownBallot
    local hovered=GameTooltip:GetOwner()
    for i, row in ipairs(u.candidates) do
        local c = i<=(self.votingCandidateRows or 14) and candidates[(self.candidatePage or 0)*(self.votingCandidateRows or 14)+i]
        if c then
            local unit = self.roster[c.name]
            local rank, role = "—", "—"
            if type(unit)=="string" then
                if GetGuildInfo then local ok, _, r = pcall(GetGuildInfo,unit); if ok and type(r)=="string" then rank=r end end
                if UnitGroupRolesAssigned then local ok,r=pcall(UnitGroupRolesAssigned,unit); if ok and type(r)=="string" and r~="NONE" then role=r end end
            end
            row.rankText,row.roleText=rank,role
            if u.compactVoting then role=role=="DAMAGER" and "DPS" or role=="HEALER" and "Heal" or role=="TANK" and "Tank" or role end
            local comparison = self:ComparisonRows(item,c.name)
            local class
            if tier and type(unit)=="string" then
                local ok,_,candidateClass=self.Client:Call("UnitClass",unit)
                if ok and type(candidateClass)=="string" then class=candidateClass end
            elseif tier and self:IsSoloTest() then
                class=c.name=="Warrior-Test" and "WARRIOR" or c.name=="Priest-Test" and "PRIEST" or nil
            end
            local progress=tier and self:TierProgress(tier,class,self:TierAwardsForCandidate(c.name,tier.tier,tierHistory[c.name]),item.status=="awarded",self:TierEquipped(c.name,tier.tier),self:ReportedTierGoal(c.name,tier.tier))
            row.tierProgress=progress
            local response=c.response.choice==0 and self:PopupResponseStatus(item,c.name,self:ResponseClock())
                or self:VotingResponseLabel(item,c.response)
            local tierLabel=tier and not class and "Unknown" or self:TierProgressLabel(progress)
            local values={self:DisplayName(c.name),rank,role,response,"",tierLabel,c.votes>=0 and tostring(c.votes) or "—","",c.response.note~="" and "Note" or "—",""}
            local _,_,classColor=self:LootHolderInfo(c.name)
            local rr,rg,rb=self:ResponseRGB(c.response.choice,item)
            local winner=item.status=="awarded" and item.winner==c.name
            row.isWinner=winner
            local selected=self.selectedCandidate==c.name
            local voted=own and own.choices and own.choices[c.name] or false
            local canVote=self:IsCouncil() and voteAvailable(self,item) and voteCandidate(self,item,c.name) or false
            local awardLabel,awardEnabled=self:CouncilAwardAction(item,c.name)
            local pending=self:PendingCouncilVote(item)
            local gearData={}
            for j in ipairs(row.gear) do gearData[j]={present=comparison[j]~=nil,link=comparison[j] and comparison[j].link} end
            local display={sid=self.state.id,item=item.id,name=c.name,values=values,gear=gearData,progress=progress,
                color=classColor and {classColor.r,classColor.g,classColor.b},responseColor={rr,rg,rb},
                winner=winner,selected=selected,voted=voted,canVote=canVote,awardEnabled=awardEnabled,awardLabel=awardLabel,
                note=c.response.note,changedBy=c.response.changedBy,choice=c.response.choice,
                pending=pending and pending.target,layout=u.votingLayoutWidth,compact=u.votingCompactLayout,
                itemData=self.itemPaintGeneration}
            local paint=self:SharedSnapshot(display,row.councilPaint)
            if paint~=row.councilPaint then
                row.councilPaint=paint
                row.tierHover:SetShown(progress~=nil and progress~=false)
                for j, gear in ipairs(row.gear) do
                    gear.link=gearData[j].link
                    gear.icon:SetTexture(gear.link and self:ItemIcon({link=gear.link}) or "Interface/Icons/INV_Misc_QuestionMark")
                    gear:SetShown(gearData[j].present)
                end
                for j,cell in ipairs(row.cells) do cell:SetText(values[j]);cell:SetTextColor(.85,.85,.85) end
                if classColor then row.cells[1]:SetTextColor(classColor.r,classColor.g,classColor.b) end
                row.cells[4]:SetTextColor(rr,rg,rb)
                if progress and progress.complete then row.cells[6]:SetTextColor(.35,1,.5)
                elseif progress and progress.mask~=nil and progress.target>0 and (progress.wanted or progress.awardOnly>0 or progress.progress>0) then row.cells[6]:SetTextColor(.94,.77,.46) end
                if winner then row.shade:SetColorTexture(.15,.8,.3,.35)
                elseif selected then row.shade:SetColorTexture(.8,.65,.15,.25)
                else row.shade:SetColorTexture(1,1,1,i%2==0 and .045 or .015) end
                row.noteButton.note,row.noteButton.player,row.noteButton.changedBy=c.response.note,c.name,c.response.changedBy
                local n=row.noteButton
                n.hasNote=c.response.note~="" and c.response.choice~=0
                n:SetShown(true)
                local r,g,b=n.hasNote and .95 or .38,n.hasNote and .77 or .40,n.hasNote and .28 or .44
                n.paper:SetColorTexture(r,g,b,1)
                for _,edge in ipairs(n.edges) do edge:SetColorTexture(r,g,b,1) end
                for _,line in ipairs(n.lines) do line:SetColorTexture(r,g,b,1) end
                row.pick:SetEnabled(canVote)
                row.pick:SetText(voted and "Voted" or "Vote")
                row.pick:GetFontString():SetTextColor(voted and .3 or 1,voted and 1 or .82,voted and .45 or 0)
                row.award:SetEnabled(awardEnabled);row.award:SetText(awardLabel)
            else
                self.networkMetrics=self.networkMetrics or {}
                self.networkMetrics.candidatePaintSkips=(self.networkMetrics.candidatePaintSkips or 0)+1
            end
        end
        -- Refresh only the open hover, even when voters swap without a count change.
        if hovered==row.voteHover then self:ShowCandidateVotesTooltip(hovered,ballotView) end
    end
    -- These summaries are available from the history button; keep the table uncluttered.
    for _, row in ipairs(u.playerHistoryRows) do row:Hide() end
    self:RenderCouncilVotePending(item)
end

function A:RenderCouncilTimer()
    if not self.ui or not self.ui.councilResponseBar then return end
    local u=self.ui
    local item=self.state and self:ItemByID(self.selectedItem)
    local round=self:ResponsePopupRound(item)
    local timed=item and item.status=="open" and (round or item.responseDeadline) and (item.responseDuration or 0)>0
    local remaining=0
    local caption=not item and "" or (item.status=="queued" and "Responses not opened" or "Responses closed")
    if timed and round then
        local now=self:ResponseClock()
        local summary=self:PopupResponseSummary(item,now)
        remaining=summary.longest
        caption=remaining>0 and ("%d:%02d"):format(math.floor(math.ceil(remaining)/60),math.ceil(remaining)%60)
            or (summary.waiting>0 and "Waiting" or "Expired")
        local status=string.format("%d/%d responded · %d answering · %d waiting for popup",
            summary.answered,summary.total,summary.answering,summary.waiting)
        if summary.timedOut>0 then status=status.." · "..summary.timedOut.." timed out" end
        u.itemStatus:SetText(status)
        for _,row in ipairs(u.candidates) do
            local name=row.candidate
            if name and not item.responses[name] then
                row.cells[4]:SetText(self:PopupResponseStatus(item,name,now) or "")
            end
        end
    elseif timed then
        remaining=self:ResponseRemaining(item)
        caption=("%d:%02d"):format(math.floor(math.ceil(remaining)/60),math.ceil(remaining)%60)
    elseif item and item.status=="open" then caption="No response time limit" end
    u.councilResponseBar:SetMinMaxValues(0,timed and item.responseDuration or 1)
    u.councilResponseBar:SetValue(remaining)
    u.councilCountdown:SetText(caption)
    if timed and remaining<=10 then u.councilResponseBar:SetStatusBarColor(0.85,0.15,0.15)
    elseif timed then u.councilResponseBar:SetStatusBarColor(.77,.60,.34)
    else u.councilResponseBar:SetStatusBarColor(0.35,0.35,0.38) end
end

-- Keep the pinned tooltip independent from the shared hover and comparison tooltips.
function A:BuildSelectedLootTooltip(parent,text,name,selectedItem)
    local pane=CreateFrame("Frame",nil,parent,"BackdropTemplate")
    self:StylePanel(pane,24)
    pane.title=text(pane,"Selected Loot",11,10,-9,270)
    self:LayoutTitleText(pane.title,10,270,24)
    pane.title:SetTextColor(0.86,0.76,0.49)
    pane.scroll=self:CreateScrollFrame(pane)
    pane.scroll:SetPoint("TOPLEFT",8,-29);pane.scroll:SetSize(266,279)
    pane.child=CreateFrame("Frame",nil,pane.scroll)
    pane.child:SetSize(266,279);pane.scroll:SetScrollChild(pane.child)
    pane.placeholder=text(pane.child,"Select an item on the left to view its tooltip.",12,8,-8,250)
    local ok,tip=pcall(CreateFrame,"GameTooltip",name,pane.child,"GameTooltipTemplate")
    if ok and tip then
        pane.tooltip=tip
        tip:SetClampedToScreen(false);tip:EnableMouse(false);tip:Hide()
        tip:HookScript("OnSizeChanged",function() A:SizeSelectedLootTooltip(pane) end)
    end
    pane:HookScript("OnHide",function()
        pane.itemKey=nil;pane.contentHeight=nil
        if pane.tooltip then pane.tooltip:Hide() end
    end)
    pane:HookScript("OnShow",function() A:RenderSelectedLootTooltip(pane,selectedItem()) end)
    return pane
end

function A:LayoutSelectedLootTooltip(pane,width,height)
    local viewportWidth,viewportHeight=width-38,height-41
    if pane.scroll:GetWidth()==viewportWidth and pane.scroll:GetHeight()==viewportHeight then return end
    pane.title:SetWidth(width-24)
    pane.scroll:SetSize(viewportWidth,viewportHeight)
    pane.child:SetSize(viewportWidth,viewportHeight)
    pane.placeholder:SetWidth(viewportWidth-16)
    self:SizeSelectedLootTooltip(pane)
end

function A:SizeSelectedLootTooltip(pane)
    local tip=pane.tooltip
    if not tip or pane.sizing or not tip:IsShown() then return end
    pane.sizing=true
    local good,width=pcall(tip.GetWidth,tip)
    local available=pane.scroll:GetWidth()
    local scale=1
    if good and not (issecretvalue and issecretvalue(width)) and type(width)=="number" and width==width and width>0 and width<10000
        and type(available)=="number" and available>0 then scale=math.min(1,available/width) end
    -- Scale the native tooltip as a whole to preserve its left/right columns.
    tip:SetScale(scale)
    local ok,height=pcall(tip.GetHeight,tip)
    if ok and not (issecretvalue and issecretvalue(height)) and type(height)=="number" and height==height and height>0 and height<10000 then
        pane.contentHeight=math.ceil(height*scale+8)
        pane.child:SetHeight(math.max(pane.scroll:GetHeight(),pane.contentHeight))
    end
    pane.sizing=nil
end

function A:RenderSelectedLootTooltip(pane,item)
    if not pane or not pane:IsVisible() then return end
    local link=item and item.link
    local key=link and (tostring(item.id)..":"..link) or false
    if pane.itemKey==key then return end
    pane.itemKey=key;pane.contentHeight=nil
    pane.scroll:SetVerticalScroll(0);pane.child:SetHeight(pane.scroll:GetHeight())
    local tip=pane.tooltip
    if tip then tip:Hide();tip:ClearLines() end
    if not link then
        pane.placeholder:SetText("Select an item on the left to view its tooltip.")
        pane.placeholder:Show();return
    end
    if tip then
        local ok,loaded=pcall(function()
            tip:SetOwner(pane.child,"ANCHOR_NONE")
            tip:SetParent(pane.child);tip:SetFrameStrata("DIALOG")
            tip:SetClampedToScreen(false)
            tip:ClearAllPoints();tip:SetPoint("TOPLEFT",pane.child,"TOPLEFT",0,0)
            tip:SetScale(1)
            tip:SetMinimumWidth(pane.scroll:GetWidth(),false)
            tip:SetHyperlink(link)
            local lines=tip:NumLines()
            if not (issecretvalue and issecretvalue(lines)) and type(lines)=="number" and lines==0 then return false end
            tip:Show()
            return true
        end)
        if ok and loaded then
            pane.placeholder:Hide();self:SizeSelectedLootTooltip(pane);return
        end
        tip:Hide();tip:ClearLines()
    end
    pane.placeholder:SetText(self:LootQualityText(item).."\n\nItem tooltip data unavailable. Waiting for the client to load it.")
    pane.placeholder:Show()
end
