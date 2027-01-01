local _, namespace = ...
local S = namespace.SoftRes or namespace
local A=S.base
local function invoke(db,key,...)
    if not db or type(db[key])~="function" then return end
    local ok,value=pcall(db[key],db,...);if ok then return value end
end
function S:ScopeAllows(session,id)
    if not session.selectedInstances then return true end
    local shared=self.catalogueHostSID==session.id and self.catalogue and self.catalogue[id]
    local sources=shared and shared.sources or invoke(A:ItemLibrary(session.selectedInstances),"GetSources",id)
    if type(sources)~="table" then return false end
    for _,source in ipairs(sources) do if session.selectedInstances[source.instance] then return true end end
    return false
end
local reserve=S.Reserve
function S:Reserve(session,player,items,source)
    local clean,why=self:Items(items,self:ReservationLimit(session,player),session.itemCap);if not clean then return false,why end
    for _,id in ipairs(clean) do if not self:ScopeAllows(session,id) then return false,"Item "..id.." has no known source in this run's selected instances." end end
    return reserve(self,session,player,clean,source)
end
local apply=S.ApplyPreview
function S:ApplyPreview(session,preview)
    if preview then for _,row in ipairs(preview.rows) do for _,id in ipairs(row.items) do
        if not self:ScopeAllows(session,id) then return false,"Import contains an item outside the selected instances: "..id end
    end end end
    return apply(self,session,preview)
end
local preview=S.Preview
function S:Preview(text,session,resolve)
    local result,why=preview(self,text,session,resolve)
    if result and session.selectedInstances then
        for _,row in ipairs(result.rows) do for _,id in ipairs(row.items) do
            if not self:ScopeAllows(session,id) then result.issues[#result.issues+1]="Item "..id.." is outside the selected dungeons/raids." end
        end end
    end
    return result,why
end
local new=S.New
function S:New(owner,id,limit)
    local s,why=new(self,owner,id,limit)
    if s and self.pendingInstances then s.selectedInstances=A.Copy(self.pendingInstances) end
    if s and self.pendingRoleBonuses then s.roleBonuses=A.Copy(self.pendingRoleBonuses) end
    if s then s.itemCap=self.pendingItemCap; s.hardReserves=self.pendingHardReserves and A.Copy(self.pendingHardReserves) end
    return s,why
end
local valid=S.ValidSnapshot
function S:ValidSnapshot(s)
    if not valid(self,s) then return false end
    if s.selectedInstances then
        if type(s.selectedInstances)~="table" then return false end
        local n=0;for name,value in pairs(s.selectedInstances) do n=n+1;if n>50 or type(name)~="string" or #name>200 or value~=true then return false end end
        if n==0 then return false end
    end
    return true
end
local results=S.BrowserResults
function S:BrowserResults(instance,boss,query)
    local rows=results(self,instance,boss,query)
    if not self.session or not self.session.selectedInstances then return rows end
    local out={};for _,entry in ipairs(rows) do if self:ScopeAllows(self.session,entry.id) then out[#out+1]=entry end end
    return out
end
local options=S.BrowserOptions
function S:BrowserOptions(instance)
    local rows=options(self,instance)
    if instance or not self.session or not self.session.selectedInstances then return rows end
    local out={};for _,name in ipairs(rows) do if self.session.selectedInstances[name] then out[#out+1]=name end end
    return out
end
local use=S.UseBrowserInstance
function S:UseBrowserInstance()
    if self.session and self.session.selectedInstances then return false,"Run instances are fixed at setup. The selector only changes your browsing filter." end
    return use(self)
end
local show=S.ShowBrowser
function S:ShowBrowser(...)
    if self.session and self.session.selectedInstances and not self.session.selectedInstances[self.browserInstance] then self.browserInstance=nil end
    show(self,...)
end
local maxSetupInstances = 50
local setupRowHeight = 34
local setupPanelWidth = 580
local setupListWidth = 536
local setupTop = 48
local setupGap = 12
local reservePanelHeight = 178
local hrPanelHeight = 148
local hrRowHeight = 26
local setupFooterSpace = 56
local reviewRowHeight = 30
local reviewPanelHeight = 302

local function setupPanel(parent, height)
    local panel = S:CreateUIFrame("Frame", nil, parent, "BackdropTemplate")
    panel:SetSize(setupPanelWidth, height)
    A:StylePanel(panel)
    return panel
end
local bonusRoles = {{"TANK", "Tanks"}, {"HEALER", "Healers"}}

function S:SetupBonusRole(name)
    local override = self.setupRoleOverrides[name]
    if override ~= nil then return override end
    return A:AssignmentMemberInfo(name, false).role
end

function S:SetupRoleBonuses(limit)
    local maxBonus = self.maxReserves - limit
    if maxBonus < 1 then return end
    local policy = {players = {}}
    for _, entry in ipairs(bonusRoles) do
        local role = entry[1]
        local control = self.setup.bonus[role]
        if control.check:GetChecked() then policy[role] = math.min(control.amount, maxBonus) end
    end
    if not policy.TANK and not policy.HEALER then return end
    for name in pairs(A.roster or {}) do
        local role = self:SetupBonusRole(name)
        if role and policy[role] then policy.players[name] = role end
    end
    return policy
end

function S:OpenSetupBonusMenu(role)
    local control = self.setup.bonus[role]
    local limit = tonumber(self.setup.limit:GetText())
    if not self.Integer(limit, 1, self.maxReserves - 1) then return false end
    local choices = {}
    for i = 1, self.maxReserves - limit do choices[i] = {"+" .. i, i} end
    self:SelectMenu(control.dropdown, choices, function(amount)
        control.amount = amount
        self:RenderSetupRoleBonuses()
    end)
    return true
end

function S:ReviewSetupBonusRole(role)
    if not next(A.roster or {}) then return false, "No players are in the raid roster yet." end
    self.setup.reviewRole = role
    if self.setup.playerScroll then self.setup.playerScroll:SetVerticalScroll(0) end
    self:RenderPugSetup()
    return true
end

function S:RenderSetupBonusReview()
    local f = self.setup
    local role = f.reviewRole
    if not role then
        if f.reviewPanel then f.reviewPanel:Hide() end
        return
    end

    if not f.reviewPanel then
        local panel = setupPanel(f, reviewPanelHeight)
        panel:SetPoint("TOPLEFT", 20, -setupTop)
        f.reviewPanel = panel
        f.reviewTitle = self:UILabel(panel, "", 12, -12, setupListWidth, true)
        self:UILabel(panel, "Choose who receives this bonus.", 12, -35, setupListWidth)
        f.reviewEmpty = self:UILabel(panel, "No players are in the raid roster.", 12, -64, setupListWidth)
        self:SetTextRole(f.reviewEmpty, "muted")
        f.playerScroll = A:CreateScrollFrame(panel)
        f.playerScroll:SetPoint("TOPLEFT", 12, -58)
        f.playerScroll:SetSize(setupListWidth, 182)
        f.playerContent = self:CreateUIFrame("Frame", nil, f.playerScroll)
        f.playerContent:SetSize(setupListWidth, 1)
        f.playerScroll:SetScrollChild(f.playerContent)
        f.playerRows = {}
        f.reviewDone = self:UIButton(panel, "Done", 430, -264, 150, function()
            f.reviewRole = nil
            self:RenderPugSetup()
        end, true)
    end

    local names = {}
    for name in pairs(A.roster or {}) do names[#names + 1] = name end
    table.sort(names)
    for index, name in ipairs(names) do
        local row = f.playerRows[index]
        if not row then
            row = self:UIButton(f.playerContent, "", 0, -(index - 1) * reviewRowHeight, setupListWidth, function()
                local player = f.playerRows[index].player
                local currentRole = f.reviewRole
                if not currentRole or not A.roster[player] then return end
                self.setupRoleOverrides[player] = self:SetupBonusRole(player) ~= currentRole and currentRole or false
                self:RenderSetupRoleBonuses()
            end)
            local label = row:GetFontString()
            label:ClearAllPoints()
            label:SetPoint("LEFT", 34, 0)
            label:SetPoint("RIGHT", -8, 0)
            label:SetJustifyH("LEFT")
            row.check = self:CreateUIFrame("CheckButton", nil, row, "UICheckButtonTemplate")
            row.check:SetSize(22, 22)
            row.check:SetPoint("LEFT", 6, 0)
            row.check:EnableMouse(false)
            f.playerRows[index] = row
        end
        row.player = name
        row:SetText(self:PlayerText(name))
        row.check:SetChecked(self:SetupBonusRole(name) == role)
        row:Show()
    end
    for index = #names + 1, #f.playerRows do f.playerRows[index]:Hide() end
    f.reviewEmpty:SetShown(#names == 0)
    f.reviewTitle:SetText(role == "TANK" and "Review Tanks" or "Review Healers")
    self:UpdateListScroll(f.playerScroll, f.playerContent, #names, reviewRowHeight, f.playerScroll:GetVerticalScroll())
    f.reviewPanel:Show()
end

function S:RenderSetupRoleBonuses()
    local f = self.setup
    local limit = tonumber(f.limit:GetText())
    local canAdd = self.Integer(limit, 1, self.maxReserves - 1)
    local policy = canAdd and self:SetupRoleBonuses(limit)
    local counts = {TANK = 0, HEALER = 0}
    for _, role in pairs(policy and policy.players or {}) do counts[role] = counts[role] + 1 end
    for _, entry in ipairs(bonusRoles) do
        local role = entry[1]
        local control = f.bonus[role]
        local enabled = canAdd and control.check:GetChecked() and true or false
        control.check:SetEnabled(canAdd)
        control.dropdown:SetEnabled(enabled)
        control.dropdown:SetText("+" .. (canAdd and math.min(control.amount, self.maxReserves - limit) or control.amount))
        control.review:SetEnabled(enabled)
        control.review:SetText(enabled and ("Review Players (" .. counts[role] .. ")") or "Review Players")
    end
    if f.reviewRole then self:RenderSetupBonusReview() end
end

function S:SetupSelectedInstances()
    local selected = {}
    for _, raid in ipairs(self.setupRows or {}) do
        if raid then selected[raid] = true end
    end
    return selected
end

function S:ValidateSetupInstances()
    local rows = self.setupRows or {}
    if #rows == 0 or (#rows == 1 and not rows[1]) then
        return nil, "Select at least one dungeon or raid."
    end
    if #rows > maxSetupInstances then return nil, "Select at most 50 instances." end
    for _, raid in ipairs(rows) do
        if not raid then return nil, "Choose a dungeon or raid for the empty row, or remove it." end
        if self.setupPending and self.setupPending[raid] then
            return nil, "Loot table pending for " .. raid .. "."
        end
        if not self.setupKnown[raid] then return nil, "Refresh the list and replace unavailable content." end
    end
    return self:SetupSelectedInstances()
end

function S:ValidateSetupHardReserves(selected)
    local map=self.setupHardReserves or {}
    if not self:ValidHardReserves({hardReserves=map}) then return nil,"Invalid hard reserve list." end
    for _,id in ipairs(self:HardReserveIDs({hardReserves=map})) do
        local target=map[id]
        if not A.roster[target] then return nil,"Hard reserve recipient left the raid: "..self:DisplayPlayerName(target) end
        if not self:ScopeAllows({id="hard-reserve-setup",selectedInstances=selected},id) then return nil,"Hard reserve item "..id.." is not in the selected raid content." end
    end
    return A.Copy(map)
end
function S:CaptureSetupHardReserveLink(link)
    local f=self.setup
    if not f or not f:IsShown() or f.reviewRole or not f.hrItem or not f.hrItem:HasFocus() then return false end
    local valid=A:EquipmentLink(link)
    if not valid then return false end
    f.hrItem:SetText(valid)
    return true
end
function S:OpenHardReserveRecipientMenu()
    local f=self.setup;local names,choices={},{}
    for name in pairs(A.roster or {}) do names[#names+1]=name end
    table.sort(names)
    for _,name in ipairs(names) do choices[#choices+1]={self:DisplayPlayerName(name),name} end
    if #choices==0 then return false,"No raid members are available." end
    self:SelectMenu(f.hrTarget,choices,function(name)
        f.hrRecipient=name;f.hrTarget:SetText(self:DisplayPlayerName(name))
    end)
    return true
end
function S:AddSetupHardReserve()
    local f=self.setup
    local input=f.hrItem:GetText():match("^%s*(.-)%s*$")
    local link=A:EquipmentLink(input)
    local id=tonumber(input:match("^%d+$") or (link and link:match("item:(%d+)")))
    if not self.Integer(id,1,2147483647) then return false,"Paste an item link or enter its item ID." end
    local selected=self:SetupSelectedInstances()
    if not next(selected) or not self:ScopeAllows({id="hard-reserve-setup",selectedInstances=selected},id) then return false,"Select the raid containing this item first." end
    local target=f.hrRecipient
    if not target or not A.roster[target] then return false,"Choose a current raid member." end
    self.setupHardReserves=self.setupHardReserves or {}
    if self.setupHardReserves[id] then return false,"This item already has a hard reserve. Remove it first to change the recipient." end
    if #self:HardReserveIDs({hardReserves=self.setupHardReserves})>=self.maxHardReserves then return false,"Hard reserve limit reached." end
    self.setupHardReserves[id]=target;f.hrItem:SetText("");f.hrItem:ClearFocus()
    self:RenderSetupHardReserves()
    return true
end
function S:RenderSetupHardReserves()
    local f=self.setup
    if not f or not f.hrPanel then return end
    local map=self.setupHardReserves or {}
    local ids=self:HardReserveIDs({hardReserves=map})
    f.hrTitle:SetText("Hard Reserves ("..#ids..")")
    f.hrEmpty:SetShown(#ids==0)
    for i,id in ipairs(ids) do
        local row=f.hrRows[i]
        if not row then
            row=self:CreateUIFrame("Frame",nil,f.hrContent)
            row:SetSize(setupListWidth,hrRowHeight)
            row:SetPoint("TOPLEFT",0,-(i-1)*hrRowHeight)
            row.item=self:UILabel(row,"",0,-5,274)
            row.item:SetWordWrap(false);row.item:SetMaxLines(1)
            row.target=self:UILabel(row,"",280,-5,166)
            row.target:SetWordWrap(false);row.target:SetMaxLines(1)
            row.remove=self:UIButton(row,"Remove",450,0,86,function()
                if row.itemID then self.setupHardReserves[row.itemID]=nil;self:RenderSetupHardReserves() end
                return true
            end)
            f.hrRows[i]=row
        end
        row.itemID=id;row.item:SetText(self:ReservationItemText(id))
        row.target:SetText(self:PlayerText(map[id]));row:Show()
    end
    for i=#ids+1,#f.hrRows do f.hrRows[i]:Hide() end
    self:UpdateListScroll(f.hrScroll,f.hrContent,#ids,hrRowHeight,f.hrScroll:GetVerticalScroll())
end
local choose=S.ChooseRun
function S:ConfirmPugSetup()
    local ok,why=self:CanChooseRun();if not ok then return false,why end
    local selected, message = self:ValidateSetupInstances()
    if not selected then return false, message end
    local limit=tonumber(self.setup.limit:GetText())
    if not self.Integer(limit,1,6) then return false,"Choose 1–6 shared reserves per player." end
    local hard,problem=self:ValidateSetupHardReserves(selected)
    if not hard then return false,problem end
    self.pendingHardReserves=hard
    self.pendingInstances=selected
    self.pendingRoleBonuses = self:SetupRoleBonuses(limit)
    self.pendingItemCap = self.setup.itemCap
    local worked,started,message=pcall(choose,self,"SoftRes Run",limit)
    self.pendingHardReserves=nil
    self.pendingInstances=nil
    self.pendingRoleBonuses=nil
    self.pendingItemCap=nil
    if not worked then self:Print("SoftRes setup could not complete; inspect the active session before retrying.");return false end
    if not started then return false,message end
    self.popupSessions=self.popupSessions or {};self.popupSessions[self.session.id]=true
    if next(hard) then self:AnnounceSession() end
    self.setup:Hide();self:Print("SoftRes Run started. "..limit.." shared reserves per player across "..#self.setupRows.." selected instances.")
    return true
end
function S:RefreshPugSetup()
    self.setupInstances, self.setupKnown, self.setupPending = {}, {}, {}
    for _, row in ipairs(A:ItemLibrary():GetInstances()) do
        self.setupInstances[#self.setupInstances + 1] = row.name
        if row.pending then
            self.setupPending[row.name] = true
        else
            self.setupKnown[row.name] = true
        end
    end
    self:RenderPugSetup()
end

function S:OpenSetupInstanceMenu(index)
    local selected = self:SetupSelectedInstances()
    local current = self.setupRows[index]
    local choices = {}
    for _, raid in ipairs(self.setupInstances or {}) do
        if raid == current or not selected[raid] then
            local pending = self.setupPending[raid]
            local label = pending and (raid .. " · Loot table pending") or raid
            choices[#choices + 1] = {label, raid, pending and {r = .66, g = .62, b = .56} or nil}
        end
    end
    if #choices == 0 then return false, "No other raids or Ragefire Chasm are available in the loot catalogue." end
    local dropdown = self.setup.raidControls[index].dropdown
    self:SelectMenu(dropdown, choices, function(raid)
        if self.setupPending[raid] then
            self:Print("Loot table pending for " .. raid .. ".")
            return
        end
        if not self.setupKnown[raid] then return end
        self.setupRows[index] = raid
        self:RenderPugSetup()
    end)
    return true
end

function S:AddSetupRaid()
    local f = self.setup
    if not f.addRaid:IsEnabled() then return false, f.addRaid.nrtDisabledReason end
    local index = #self.setupRows + 1
    self.setupRows[index] = false
    self:RenderPugSetup()
    f.raidScroll:SetVerticalScroll(math.max(0, index * setupRowHeight - f.raidScroll:GetHeight()))
    return self:OpenSetupInstanceMenu(index)
end

function S:RemoveSetupRaid(index)
    table.remove(self.setupRows, index)
    if #self.setupRows == 0 then self.setupRows[1] = false end
    self:RenderPugSetup()
    return true
end

function S:RenderPugSetup()
    local f=self.setup;if not f then return end
    local rows = self.setupInstances or {}
    local selected = self:SetupSelectedInstances()
    local available, pending, canAdd = 0, 0, false
    for _, raid in ipairs(rows) do
        if self.setupPending[raid] then
            pending = pending + 1
        else
            available = available + 1
            if not selected[raid] then canAdd = true end
        end
    end
    local setupRows = self.setupRows or {}
    local selectedCount = 0
    for index, raid in ipairs(setupRows) do
        local controls = f.raidControls[index]
        if not controls then
            local offset = -(index - 1) * setupRowHeight
            controls = {
                dropdown = self:UIDropdownButton(f.raidContent, "", 0, offset, 400, function()
                    return self:OpenSetupInstanceMenu(index)
                end),
                remove = self:UIButton(f.raidContent, "Remove Raid", 410, offset, 126, function()
                    return self:RemoveSetupRaid(index)
                end),
            }
            f.raidControls[index] = controls
        end
        if raid then selectedCount = selectedCount + 1 end
        controls.dropdown:SetText(raid or "Choose a raid or Ragefire Chasm")
        controls.dropdown:SetEnabled(canAdd or pending > 0 or self.setupKnown[raid] == true)
        controls.remove:SetEnabled(raid ~= false or #setupRows > 1)
        controls.dropdown:Show()
        controls.remove:Show()
    end
    for index = #setupRows + 1, #f.raidControls do
        f.raidControls[index].dropdown:Hide()
        f.raidControls[index].remove:Hide()
    end
    local addReason
    if selectedCount >= maxSetupInstances then
        addReason = "This run has reached its content limit."
    elseif not canAdd then
        addReason = pending > 0 and "More raids can be added once their loot tables are available."
            or "All available content is already selected."
    elseif selectedCount < #setupRows then
        addReason = "Choose content in the existing row first."
    end
    f.addRaid:SetEnabled(addReason == nil)
    A:SetControlReason(f.addRaid, addReason)
    local status = selectedCount .. " selected · " .. available .. " available"
    if pending > 0 then status = status .. " · " .. pending .. " awaiting loot data" end
    f.status:SetText(status)
    local visibleHeight = math.max(1, math.min(#setupRows, 4)) * setupRowHeight
    f.raidScroll:SetHeight(visibleHeight)
    f.raidPanel:SetHeight(70 + visibleHeight)
    self:UpdateListScroll(f.raidScroll, f.raidContent, #setupRows, setupRowHeight, f.raidScroll:GetVerticalScroll())
    f.normalHeight = setupTop + f.raidPanel:GetHeight() + setupGap + reservePanelHeight + setupGap + hrPanelHeight + setupFooterSpace
    local reviewing = f.reviewRole ~= nil
    f:SetHeight(reviewing and setupTop + reviewPanelHeight + 16 or f.normalHeight)
    f.raidPanel:SetShown(not reviewing)
    f.reservePanel:SetShown(not reviewing)
    f.hrPanel:SetShown(not reviewing)
    if not reviewing then self:RenderSetupHardReserves() end
    f.footer:SetShown(not reviewing)
    self:RenderSetupBonusReview()
end
function S:ShowPugSetup(limit)
    local ok,why=self:CanChooseRun();if not ok then self:Print(why);return false,why end
    if not self.setup then
        local f = self:CreateUIFrame("Frame", "NausePugSetup", UIParent, "BasicFrameTemplateWithInset")
        self.setup = f
        f:SetWidth(620)
        f:SetPoint("CENTER")
        f:SetFrameStrata("DIALOG")
        f:SetClampedToScreen(true)
        table.insert(UISpecialFrames, "NausePugSetup")

        local content = setupPanel(f, 70 + setupRowHeight)
        f.raidPanel = content
        content:SetPoint("TOPLEFT", 20, -setupTop)
        self:UILabel(content, "Raid Content", 12, -14, 220, true)
        f.status = self:UILabel(content, "", 12, -43, setupListWidth)
        self:SetTextRole(f.status, "muted")
        f.raidScroll = A:CreateScrollFrame(content)
        f.raidScroll:SetPoint("TOPLEFT", 12, -62)
        f.raidScroll:SetSize(setupListWidth, setupRowHeight)
        f.raidContent = self:CreateUIFrame("Frame", nil, f.raidScroll)
        f.raidContent:SetSize(setupListWidth, setupRowHeight)
        f.raidScroll:SetScrollChild(f.raidContent)
        f.raidControls = {}
        f.addRaid = self:UIButton(content, "Add Raid", 350, -10, 108, function() return self:AddSetupRaid() end)
        self:UIButton(content, "Refresh", 468, -10, 100, function() self:RefreshPugSetup() end)

        local reserves = setupPanel(f, reservePanelHeight)
        f.reservePanel = reserves
        reserves:SetPoint("TOPLEFT", content, "BOTTOMLEFT", 0, -setupGap)
        self:UILabel(reserves, "Reserve Limits", 12, -12, 220, true)
        self:UILabel(reserves, "Total Reserves per Player (1–6)", 12, -40, 330)
        f.limit = self:CreateUIFrame("EditBox", nil, reserves, "InputBoxTemplate")
        f.limit:SetSize(60, 26)
        f.limit:SetPoint("TOPLEFT", 350, -34)
        f.limit:SetAutoFocus(false)
        f.limit:SetNumeric(true)
        f.limit:SetMaxLetters(1)
        f.limit:SetScript("OnEnterPressed", function(box) box:ClearFocus() end)
        f.limit:SetScript("OnEscapePressed", function(box) box:ClearFocus() end)
        self:UILabel(reserves, "Max Reserves per Item", 12, -74, 330)
        f.itemCapButton = self:UIDropdownButton(reserves, "", 350, -68, 218, function()
            local choices = {{"Use Player's Total", false}}
            for cap = 1, self.maxReserves do choices[#choices + 1] = {tostring(cap), cap} end
            self:SelectMenu(f.itemCapButton, choices, function(cap)
                f.itemCap = cap or nil
                f.itemCapButton:SetText(cap and tostring(cap) or "Use Player's Total")
            end)
        end)
        f.bonus = {}
        for index, entry in ipairs(bonusRoles) do
            local role, title = entry[1], entry[2]
            local y = -104 - (index - 1) * 34
            local check = self:CreateUIFrame("CheckButton", nil, reserves, "UICheckButtonTemplate")
            check:SetSize(24, 24)
            check:SetPoint("TOPLEFT", 12, y)
            self:UILabel(reserves, title, 42, y - 5, 240)
            local dropdown = self:UIDropdownButton(reserves, "+1", 318, y, 92, function() return self:OpenSetupBonusMenu(role) end)
            local review = self:UIButton(reserves, "Review Players", 420, y, 148, function() return self:ReviewSetupBonusRole(role) end)
            f.bonus[role] = {check = check, dropdown = dropdown, review = review, amount = 1}
            check:SetScript("OnClick", function() self:RenderSetupRoleBonuses() end)
        end
        f.limit:SetScript("OnTextChanged", function() self:RenderSetupRoleBonuses() end)

        local hard=setupPanel(f,hrPanelHeight);f.hrPanel=hard
        hard:SetPoint("TOPLEFT",reserves,"BOTTOMLEFT",0,-setupGap)
        f.hrTitle=self:UILabel(hard,"Hard Reserves (0)",12,-12,300,true)
        local note=self:UILabel(hard,"Shift-click an item or enter its ID. Every copy goes to the chosen recipient.",12,-35,556)
        self:SetTextRole(note,"muted")
        f.hrItem=self:CreateUIFrame("EditBox",nil,hard,"InputBoxTemplate")
        f.hrItem:SetSize(236,26);f.hrItem:SetPoint("TOPLEFT",18,-56)
        f.hrItem:SetAutoFocus(false);f.hrItem:SetMaxLetters(500)
        f.hrItem:SetScript("OnEnterPressed",function(box) box:ClearFocus() end)
        f.hrItem:SetScript("OnEditFocusGained",function() if A.InstallManualLootLinkHooks then A:InstallManualLootLinkHooks() end end)
        f.hrItem:SetScript("OnEscapePressed",function(box) box:ClearFocus() end)
        if f.hrItem.Instructions then f.hrItem.Instructions:SetText("Item link or ID") end
        f.hrTarget=self:UIDropdownButton(hard,"Choose recipient",262,-56,218,function() return self:OpenHardReserveRecipientMenu() end)
        self:UIButton(hard,"Add",490,-56,78,function() return self:AddSetupHardReserve() end)
        f.hrScroll=A:CreateScrollFrame(hard);f.hrScroll:SetPoint("TOPLEFT",12,-88);f.hrScroll:SetSize(setupListWidth,52)
        f.hrContent=self:CreateUIFrame("Frame",nil,f.hrScroll);f.hrContent:SetSize(setupListWidth,52)
        f.hrScroll:SetScrollChild(f.hrContent);f.hrRows={}
        f.hrEmpty=self:UILabel(hard,"No hard reserves set",12,-100,536);self:SetTextRole(f.hrEmpty,"muted")

        local footer = self:CreateUIFrame("Frame", nil, f)
        f.footer = footer
        footer:SetPoint("BOTTOMLEFT", 20, 16)
        footer:SetSize(setupPanelWidth, 26)
        f.resume = self:UIButton(footer, "Resume Saved Session", 0, 0, 188, function() return self:Command("resume") end)
        f.cancel = self:UIButton(footer, "Cancel", 280, 0, 100, function() f:Hide() end)
        f.confirm = self:UIButton(footer, "Open Reservations", 390, 0, 190, function() return self:ConfirmPugSetup() end, true)
        f:HookScript("OnHide", function()
            local menu = A.ui and A.ui.settingsDropdown
            local owner = menu and menu.owner
            while owner and owner ~= f do owner = owner:GetParent() end
            if owner then A:CloseSettingsDropdown() end
        end)
    end
    self.setup.TitleText:SetText("Soft Reserve Setup")
    self.setup.reviewRole = nil
    self.setup.itemCap = nil
    self.setup.itemCapButton:SetText("Use Player's Total")
    self.setup.resume:SetShown(not self.testSetup)
    self.setupHardReserves={}
    self.setup.hrRecipient=nil;self.setup.hrTarget:SetText("Choose recipient")
    self.setup.hrItem:SetText("");self.setup.hrScroll:SetVerticalScroll(0)
    self.setupRows = {false}
    self.setupRoleOverrides = {}
    for _, control in pairs(self.setup.bonus) do
        control.check:SetChecked(false)
        control.amount = 1
    end
    self.setup.raidScroll:SetVerticalScroll(0)
    self.setup.limit:SetText(tostring(limit or 1))
    self:RenderSetupRoleBonuses()
    self:RefreshPugSetup();self.setup:Show()
    if self.runChooser then self.runChooser:Hide() end
    return true
end
function S:ChooseRun(mode,limit)
    if mode=="SoftRes Run" then return self:ShowPugSetup(limit) end
    return choose(self,mode,limit)
end
local packet=A.Packet
function A:Packet(sender,p,...)
    packet(self,sender,p,...)
    local session=S.session
    if session and session.selectedInstances and not session.locked and session.owner==self.leader then
        S.popupSessions=S.popupSessions or {}
        if not S.popupSessions[session.id] then S.popupSessions[session.id]=true;S:ShowBrowser() end
    end
end

local command=S.Command
function S:Command(text)
    local amount=text:match("^new%s*(%d*)%s*$")
    if amount then return self:ShowPugSetup(tonumber(amount) or 1) end
    return command(self,text)
end
local events=S:CreateUIFrame("Frame")
for _,event in ipairs({"GROUP_ROSTER_UPDATE","PLAYER_ENTERING_WORLD"}) do events:RegisterEvent(event) end
local queued=false
events:SetScript("OnEvent",function()
    if queued or not C_Timer or type(C_Timer.After)~="function" then return end
    queued=true;C_Timer.After(2,function()
        queued=false
        if A.Client:InRaid() and A.leader then
            if S:IsHost() then S:Publish() else S:Send("sync",{},A.leader) end
        end
    end)
end)
