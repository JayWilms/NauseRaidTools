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
    local clean,why=self:Items(items,self:ReservationLimit(session,player));if not clean then return false,why end
    for _,id in ipairs(clean) do if not self:ScopeAllows(session,id) then return false,"Item "..id.." has no known source in this run's selected instances." end end
    return reserve(self,session,player,items,source)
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
    local names, choices = {}, {}
    for name in pairs(A.roster or {}) do names[#names + 1] = name end
    table.sort(names)
    if #names == 0 then return false, "No players are in the raid roster yet." end
    for _, name in ipairs(names) do
        local selected = self:SetupBonusRole(name) == role
        choices[#choices + 1] = {(selected and "[x] " or "[ ] ") .. self:DisplayPlayerName(name), name}
    end
    self:SelectMenu(self.setup.bonus[role].review, choices, function(name)
        self.setupRoleOverrides[name] = self:SetupBonusRole(name) ~= role and role or false
        self:RenderSetupRoleBonuses()
    end)
    return true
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
        control.review:SetText(enabled and ("Review players (" .. counts[role] .. ")") or "Review players")
    end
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

local choose=S.ChooseRun
function S:ConfirmPugSetup()
    local ok,why=self:CanChooseRun();if not ok then return false,why end
    local selected, message = self:ValidateSetupInstances()
    if not selected then return false, message end
    local limit=tonumber(self.setup.limit:GetText())
    if not self.Integer(limit,1,6) then return false,"Choose 1–6 shared reserves per player." end
    self.pendingInstances=selected
    self.pendingRoleBonuses = self:SetupRoleBonuses(limit)
    local worked,started,message=pcall(choose,self,"SoftRes Run",limit)
    self.pendingInstances=nil
    self.pendingRoleBonuses=nil
    if not worked then self:Print("SoftRes setup could not complete; inspect the active session before retrying.");return false end
    if not started then return false,message end
    self.popupSessions=self.popupSessions or {};self.popupSessions[self.session.id]=true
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
                dropdown = self:UIDropdownButton(f.raidContent, "", 0, offset, 414, function()
                    return self:OpenSetupInstanceMenu(index)
                end),
                remove = self:UIButton(f.raidContent, "Remove raid", 424, offset, 126, function()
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
    f.addRaid:SetEnabled(canAdd and selectedCount == #setupRows and selectedCount < maxSetupInstances)
    local status = selectedCount .. " selected · " .. available .. " available"
    if pending > 0 then status = status .. " · " .. pending .. " awaiting loot data" end
    f.status:SetText(status)
    local height = math.max(1, #setupRows * setupRowHeight)
    f.raidContent:SetHeight(height)
    local range = math.max(0, height - f.raidScroll:GetHeight())
    local offset = math.min(f.raidScroll:GetVerticalScroll(), range)
    f.raidScroll:SetVerticalScroll(offset)
    if A.RefreshScrollChrome then A:RefreshScrollChrome(f.raidScroll, range, offset) end
end
function S:ShowPugSetup(limit)
    local ok,why=self:CanChooseRun();if not ok then self:Print(why);return false,why end
    if not self.setup then
        local f=S:CreateUIFrame("Frame","NausePugSetup",UIParent,"BasicFrameTemplateWithInset");self.setup=f
        f.normalHeight = 490
        f:SetSize(620,f.normalHeight);f:SetPoint("CENTER");f:SetFrameStrata("DIALOG");f:SetClampedToScreen(true)
        if f.TitleText then f.TitleText:SetText("Nause Raid Tools - SR Setup") end
        table.insert(UISpecialFrames,"NausePugSetup")
        local function label(y) local l=f:CreateFontString(nil,"OVERLAY","GameFontNormal");l:SetPoint("TOPLEFT",20,y);l:SetWidth(575);l:SetJustifyH("LEFT");return l end
        label(-40):SetText("Choose raids or Ragefire Chasm. Reserves are shared across selected instances.")
        f.status=label(-69);f.status:SetHeight(28)
        local function button(text,x,y,w,fn)
            local b=S:CreateUIFrame("Button",nil,f,"UIPanelButtonTemplate");b:SetSize(w,25);b:SetPoint("TOPLEFT",x,y);b:SetText(text)
            b:SetScript("OnClick",function() local yes,message=fn();if message then S:Print(message) end;S:RenderPugSetup() end);return b
        end
        label(-106):SetText("Raids and Ragefire Chasm")
        f.raidScroll = self:CreateUIFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
        f.raidScroll:SetPoint("TOPLEFT", 20, -135)
        f.raidScroll:SetSize(550, 165)
        f.raidContent = self:CreateUIFrame("Frame", nil, f.raidScroll)
        f.raidContent:SetSize(550, setupRowHeight)
        f.raidScroll:SetScrollChild(f.raidContent)
        f.raidControls = {}
        f.addRaid = self:UIButton(f, "Add raid", 321, -98, 134, function() return self:AddSetupRaid() end)
        button("Refresh",465,-98,105,function() S:RefreshPugSetup();return true end)
        f:HookScript("OnHide", function()
            local menu = A.ui and A.ui.settingsDropdown
            local owner = menu and menu.owner
            if owner and (owner:GetParent() == f or owner:GetParent() == f.raidContent) then
                A:CloseSettingsDropdown()
            end
        end)
        label(-321):SetText("Shared reserves per player (1-6):")
        f.limit=S:CreateUIFrame("EditBox",nil,f,"InputBoxTemplate");f.limit:SetSize(40,24);f.limit:SetPoint("TOPLEFT",360,-316);f.limit:SetAutoFocus(false);f.limit:SetNumeric(true);f.limit:SetMaxLetters(1)
        f.bonus = {}
        for index, entry in ipairs(bonusRoles) do
            local role, title = entry[1], entry[2]
            local y = -350 - (index - 1) * 32
            local check = self:CreateUIFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            check:SetSize(24, 24)
            check:SetPoint("TOPLEFT", 20, y)
            self:UILabel(f, title, 49, y - 4, 76, false)
            local dropdown = self:UIDropdownButton(f, "+1", 130, y, 75, function() return self:OpenSetupBonusMenu(role) end)
            local review = self:UIButton(f, "Review players", 215, y, 165, function() return self:ReviewSetupBonusRole(role) end)
            f.bonus[role] = {check = check, dropdown = dropdown, review = review, amount = 1}
            check:SetScript("OnClick", function() S:RenderSetupRoleBonuses() end)
        end
        f.limit:SetScript("OnTextChanged", function() S:RenderSetupRoleBonuses() end)
        f.confirm=button("Confirm and open reservations",20,-440,360,function() return S:ConfirmPugSetup() end)
        f.confirm:ClearAllPoints();f.confirm:SetPoint("BOTTOMLEFT",20,25)
        f.cancel=button("Cancel",400,-440,195,function() f:Hide();return true end)
        f.cancel:ClearAllPoints();f.cancel:SetPoint("BOTTOMLEFT",400,25)
    end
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
function A:Packet(sender,p)
    packet(self,sender,p)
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
