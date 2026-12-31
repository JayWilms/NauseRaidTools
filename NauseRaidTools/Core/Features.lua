local _, A = ...

local function copy(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for k, v in pairs(value) do result[k] = copy(v) end
    return result
end
A.Copy = copy

function A:InitStorage()
    if type(NauseRaidToolsDB)~="table" then NauseRaidToolsDB={} end
    local db = NauseRaidToolsDB
    -- Readers share the already validated data. Migrate once per loaded database;
    -- award/history writers remain responsible for validating their own changes.
    if self.initialisedStorage==db then return end
    db.responseOptions=self:CleanResponses(db.responseOptions) or self:DefaultResponses()
    db.archives=type(db.archives)=="table" and db.archives or {}
    db.schemaVersion=2
    db.lootConfiguration=self:CleanLootConfiguration(db.lootConfiguration) or self:DefaultLootConfiguration()
    db.history, db.profiles, db.checkpoints = db.history or {}, db.profiles or {}, db.checkpoints or {}
    if self.PruneGreenHistory then self:PruneGreenHistory() end
    if not self:ValidResponseDuration(db.responseDuration) then db.responseDuration = self.defaultResponseDuration end
    db.warningSettings=self:CleanWarningSettings(db.warningSettings) or self:DefaultWarningSettings()
    if type(db.tradeWarningSeen)~="table" then db.tradeWarningSeen={} end
    db.raidSetup=self:CleanRaidSetup(db.raidSetup)
    if type(db.councilHistory)~="table" then db.councilHistory={} end
    self.initialisedStorage=db
end

function A:CanConfigureRaid()
    return not self.state or self:IsLeader()
end
function A:RaidConfigurationRevision()
    return self.state and (self.state.responseConfigRevision or 0) or (NauseRaidToolsDB.raidSetupRevision or 0)
end
function A:SetupMemberName(value)
    if type(value)~="string" then return end
    value=value:match("^%s*(.-)%s*$")
    local resolved=self.roster and self:Resolve(value)
    if resolved then return resolved end
    if #value<=100 and value:match("^[^%s|]+%-[^%s|]+$") and not value:find("%c") then return value end
end
function A:CleanRaidSetup(value)
    local v=type(value)=="table" and value or {}
    local result={council={},master=self:SetupMemberName(v.master),recoveryAssistant=self:SetupMemberName(v.recoveryAssistant),
        selfVotes=v.selfVotes~=false,rules=self:ValidVoting(v.rules) and self.Copy(v.rules) or self:DefaultVoting()}
    local count=0
    if type(v.council)=="table" then
        for name,enabled in pairs(v.council) do
            local full=self:SetupMemberName(name)
            if enabled==true and full and count<40 then result.council[full]=true;count=count+1 end
        end
    end
    if type(v.profile)=="string" and #v.profile<=40 and not v.profile:find("[%c|]") then result.profile=v.profile end
    return result
end
function A:RaidSettings()
    if self.state then return self.state end
    self:InitStorage()
    local d=NauseRaidToolsDB;local c=self.Copy(d.raidSetup)
    c.master=c.master or self.me
    c.responseOptions=self.Copy(d.responseOptions);c.responseDuration=d.responseDuration
    c.warningSettings=self.Copy(d.warningSettings)
    c.announcementSettings=self:AnnouncementSettings()
    c.lootConfiguration=self.Copy(d.lootConfiguration)
    return c
end
A.raidSetupOperations={responseDuration=true,responseOptions=true,master=true,council=true,
    selfVotes=true,rules=true,warningSettings=true,archiveSetting=true,lootConfiguration=true,recoveryAssistant=true}
local function sameProfileValue(a,b)
    if type(a)~=type(b) then return false end
    if type(a)~="table" then return a==b end
    for k,v in pairs(a) do if not sameProfileValue(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
function A:ProfileConfiguration(c)
    local setup=self:CleanRaidSetup(c)
    return {master=c.masterFallback or setup.master or self.me,council=setup.council,selfVotes=setup.selfVotes,rules=setup.rules,
        responseOptions=self:CleanResponses(c.responseOptions) or self:DefaultResponses(),responseDuration=c.responseDuration or self.defaultResponseDuration,
        warningSettings=self:CleanWarningSettings(c.warningSettings) or self:DefaultWarningSettings(),
        announcementSettings=self:AnnouncementSettings(),
        lootConfiguration=self:CleanLootConfiguration(c.lootConfiguration) or self:DefaultLootConfiguration(),recoveryAssistant=setup.recoveryAssistant or false}
end
function A:RaidProfileInfo()
    self:InitStorage()
    if self.state then
        local name=self.state.raidProfileName
        if type(name)~="string" or #name>40 or name:find("[%c|]") then return "Custom setup",false end
        local baseline=self.state.raidProfileBaseline
        if type(baseline)=="table" then baseline=self.Copy(baseline);baseline.announcementSettings=self:AnnouncementSettings() end
        return name,self.state.raidProfileModified==true or (type(baseline)=="table" and not sameProfileValue(self:ProfileConfiguration(self.state),baseline))
    end
    local name=NauseRaidToolsDB.raidSetup.profile
    local profile=name and NauseRaidToolsDB.profiles[name]
    if not profile then return "Custom setup",false end
    return name,not sameProfileValue(self:ProfileConfiguration(self:RaidSettings()),self:ProfileConfiguration(profile))
end
function A:RaidProfileLabel()
    local name,modified=self:RaidProfileInfo()
    return name..(modified and " — Modified since loading" or "")
end
function A:RememberRaidSettings(settings,profile)
    if self.demo then return end
    local c=settings or self.state;if not c then return end
    self:InitStorage();local d=NauseRaidToolsDB
    local savedCouncil=d.raidSetup.council
    d.raidSetup=self:CleanRaidSetup(c);d.raidSetup.profile=profile or c.profile or c.raidProfileName
    if c==self.state then d.raidSetup.council=savedCouncil end
    d.raidSetup.master=c.masterFallback or d.raidSetup.master
    d.responseOptions=self:CleanResponses(c.responseOptions) or self:DefaultResponses()
    d.responseDuration=c.responseDuration
    d.warningSettings=self:CleanWarningSettings(c.warningSettings) or self:DefaultWarningSettings()
    d.announcementSettings=self:AnnouncementSettings()
    d.lootConfiguration=self:CleanLootConfiguration(c.lootConfiguration) or self:DefaultLootConfiguration()
    d.raidSetupRevision=(d.raidSetupRevision or 0)+1
end
-- Explicit row selections are idempotent; replacing a member is one validated change.
function A:ApplyCouncilMemberChange(council,target,p)
    if p.enabled~=nil and type(p.enabled)~="boolean" then return false,"Invalid council selection." end
    if p.previous~=nil then
        if p.enabled~=true or type(p.previous)~="string" or council[p.previous]~=true then return false,"Council membership changed. Select the member again." end
        if target~=p.previous and council[target] then return false,"That player is already on the council." end
    end
    local enabled=p.enabled
    if enabled==nil then enabled=not council[target] end
    if enabled and not council[target] and not p.previous then
        local count=0;for _ in pairs(council) do count=count+1 end
        if count>=40 then return false,"Council is full (40 members)." end
    end
    if p.previous then council[p.previous]=nil end
    council[target]=enabled and true or nil
    return true
end

function A:ApplyIdleRaidSetting(op,p)
    if self.state or self.demo or not self.raidSetupOperations[op] then return false end
    local c=self:RaidSettings()
    if op=="responseDuration" then
        if not self:ValidResponseDuration(p.duration) then self:Print("Use 5–600 whole seconds.");return false end
        c.responseDuration=p.duration
    elseif op=="responseOptions" then c.responseOptions=self:CleanResponses(p.options);if not c.responseOptions then return false end
    elseif op=="rules" then if not self:ValidVoting(p.rules) then return false end;c.rules=self.Copy(p.rules)
    elseif op=="selfVotes" then c.selfVotes=not c.selfVotes
    elseif op=="master" or op=="council" then
        local target=self:SetupMemberName(p.target)
        if not target then self:Print("Enter an unambiguous current member or full character name for later.");return false end
        if op=="master" then
            if self.Client:InGroup() then
                if not self:IsLeader() then self:Print("Only the raid leader can assign the Master Looter.");return false end
                if not self.roster[target] then self:Print("Choose a current raid member.");return false end
                local actual,status=self:ReadGameMaster()
                if actual then
                    if actual==target then return true end
                    local ok,message=self:RequestMasterHandoff(target)
                    if not ok then self:Print(message) end
                    if self.RenderMasterSettings then self:RenderMasterSettings() end
                    return ok
                end
                if status=="pending" or status=="restricted" then self:Print("Wait for WoW to report its Master Looter before assigning.");return false end
            end
            c.master=target
        else
            local ok,message=self:ApplyCouncilMemberChange(c.council,target,p)
            if not ok then self:Print(message);return false end
        end
    elseif op=="recoveryAssistant" then
        if not self:IsGameLeader() then return false end
        if p.target~=false and not self:IsRaidAssistant(p.target) then
            self:Print("Choose a promoted Raid Assistant from the current raid.");return false
        end
        c.recoveryAssistant=p.target or nil
    elseif op=="warningSettings" then c.warningSettings=self:CleanWarningSettings(p.settings);if not c.warningSettings then return false end
    elseif op=="archiveSetting" then
        if type(p.enabled)~="boolean" then return false end
        c.lootConfiguration.autoArchive=p.enabled
    elseif op=="lootConfiguration" then c.lootConfiguration=self:CleanLootConfiguration(p.settings);if not c.lootConfiguration then return false end
    end
    self:RememberRaidSettings(c,c.profile);self:Changed();return true
end
function A:RememberCouncilService()
    local state=self.state
    if not state or self.demo or state.groupTest then return end
    self:InitStorage()
    local history=NauseRaidToolsDB.councilHistory
    for name in pairs(state.council) do
        if self.roster[name] then history[name]=true end
    end
    if not state.masterBlocked and self.roster[state.master] then history[state.master]=true end
end

function A:SessionRaidSettings()
    local c=self.startingRaidSettings and self.Copy(self.startingRaidSettings) or self:RaidSettings()
    local missing={}
    for name in pairs(c.council) do
        if not self.roster[name] then c.council[name]=nil;missing[#missing+1]=name end
    end
    if c.recoveryAssistant and not self:IsRaidAssistant(c.recoveryAssistant) then c.recoveryAssistant=nil end
    c.masterFallback=c.master
    if not self.roster[c.master] then c.master=self.me end
    if #missing>0 then table.sort(missing);self:Print("Skipped absent council: "..table.concat(self:DisplayNames(missing),", ")) end
    if c.lootConfiguration.automatic then
        for _,r in ipairs(c.lootConfiguration.rules) do
            if r.action=="assign" then for _,reason in ipairs(self.lootRouteReasons) do
                local route=self:LootRoute(r,reason)
                if route and route.target~="@master" and not self.roster[route.target] then
                    c.lootConfiguration.automatic=false
                    self:Print("Automatic assignment paused: a saved recipient is absent. Review Loot Rules.");break
                end
            end end
            if not c.lootConfiguration.automatic then break end
        end
    end
    return c
end

local function profileName(name)
    if type(name) ~= "string" then return end
    name = name:match("^%s*(.-)%s*$")
    if #name < 1 or #name > 40 or name:find("[%c|]") then return end
    return name
end

function A:SaveProfile(name)
    self:InitStorage()
    name = profileName(name)
    if self.demo then self:Print("Test mode does not save profiles."); return false end
    if not self:CanConfigureRaid() then self:Print("Only the Raid Leader can save the active session setup."); return false end
    if not name then self:Print("Use a profile name of 1–40 bytes without formatting."); return false end
    local n = 0
    for _ in pairs(NauseRaidToolsDB.profiles) do n = n + 1 end
    if n >= 20 and not NauseRaidToolsDB.profiles[name] then self:Print("Maximum 20 profiles. Delete one first."); return false end
    local c=self:RaidSettings()
    NauseRaidToolsDB.profiles[name] = {master=c.masterFallback or c.master,council=copy(c.council),selfVotes=c.selfVotes,rules=copy(c.rules),responseOptions=copy(c.responseOptions),responseDuration=c.responseDuration,warningSettings=copy(c.warningSettings),lootConfiguration=copy(c.lootConfiguration),recoveryAssistant=c.recoveryAssistant or false,announcementSettings=copy(c.announcementSettings)}
    self:RememberRaidSettings(self:RaidSettings(),name)
    self:Print("Saved profile: " .. name)
    if self.SettingsFeedback then self:SettingsFeedback("Profile saved: "..name,"Profiles") end
    self:Changed()
    return true
end

function A:LoadProfile(name)
    self:InitStorage()
    if self.demo or not self:CanConfigureRaid() then self:Print("Only the Raid Leader can apply a profile to the active session."); return false end
    local p = NauseRaidToolsDB.profiles[profileName(name) or ""]
    if not p then self:Print("Profile not found."); return false end
    p=self.Copy(p)
    if p.recoveryAssistant==nil then p.recoveryAssistant=self:RaidSettings().recoveryAssistant end
    p.announcementSettings=self:AnnouncementSettings()
    p.rules=p.rules or self:DefaultVoting();p.responseOptions=p.responseOptions or self:DefaultResponses()
    p.responseDuration=p.responseDuration or self.defaultResponseDuration;p.lootConfiguration=p.lootConfiguration or self:DefaultLootConfiguration()
    p.council=p.council or {}
    if type(p.council)~="table" then self:Print("This profile has invalid council settings.");return false end
    if not self.state then
        if not self:ValidVoting(p.rules) or not self:CleanResponses(p.responseOptions)
            or not self:ValidResponseDuration(p.responseDuration) or not self:CleanLootConfiguration(p.lootConfiguration or self:DefaultLootConfiguration()) then
            self:Print("This profile has invalid settings.");return false
        end
        self:RememberRaidSettings(p,name);self:Changed();if self.SettingsFeedback then self:SettingsFeedback("Profile loaded: "..name,"Profiles") end;return true
    end
    local council, missing = {}, {}
    for member in pairs(p.council) do
        if self.roster[member] then council[member] = true else missing[#missing + 1] = member end
    end
    local master = self:SetupMemberName(p.master) or self.me
    table.sort(missing)
    if #missing > 0 then self:Print("Skipped absent council: " .. table.concat(self:DisplayNames(missing), ", ")) end
    local accepted=self:Act("profile", {responseOptions=self:CleanResponses(p.responseOptions) or self:DefaultResponses(), master = master, council = council, selfVotes = p.selfVotes == true, rules = copy(p.rules or self:DefaultVoting()), responseDuration = self:ValidResponseDuration(p.responseDuration) and p.responseDuration or self.defaultResponseDuration, warningSettings=self:CleanWarningSettings(p.warningSettings) or self:DefaultWarningSettings(),lootConfiguration=self:CleanLootConfiguration(p.lootConfiguration) or self:DefaultLootConfiguration()})
    if accepted~=false then NauseRaidToolsDB.raidSetup.profile=name;if self.SettingsFeedback then self:SettingsFeedback("Profile loaded: "..name,"Profiles") end end
    return accepted
end

function A:DeleteProfile(name)
    self:InitStorage()
    if self.demo or not self:CanConfigureRaid() then self:Print("Only the raid leader can manage raid profiles."); return false end
    name = profileName(name)
    if not name or not NauseRaidToolsDB.profiles[name] then self:Print("Profile not found."); return false end
    NauseRaidToolsDB.profiles[name] = nil
    if NauseRaidToolsDB.raidSetup.profile==name then NauseRaidToolsDB.raidSetup.profile=nil end
    self:Print("Deleted profile: " .. name)
    self:Changed()
    return true
end

function A:PersistSession(scope)
    if self.demo or self.recoveryPending or not self:IsLeader() or not self.state or not self.me then return end
    self:InitStorage()
    local now=A.Client:ServerTime()
    local saved=NauseRaidToolsDB.checkpoints[self.me]
    local roster=self:RosterKey()
    if self.checkpointState==self.state and saved and saved.rev==self.rev and saved.state.id==self.state.id then
        -- A loading-screen checkpoint may have been saved before a staged
        -- response publication chose its recovery backup/release roster.
        -- Refresh those fields if publication filled them at the same revision.
        local metadataMatches=not scope or (saved.state.recoveryBackup==self.state.recoveryBackup
            and saved.state.compactLootReports==self.state.compactLootReports
            and (saved.state.releaseRoster~=nil)==(self.state.releaseRoster~=nil) and self.checkpointRoster==roster)
        if metadataMatches then
            if self.checkpointRoster~=roster then saved.members=copy(self.roster);self.checkpointRoster=roster end
            saved.savedAt=now
            return
        end
    end
    local prior=saved and saved.state and saved.state.id==self.state.id and saved.state or nil
    local snapshot
    if prior and scope and scope.kind=="host" and scope.publicScoped and self.checkpointState==self.state
        and self.checkpointRoster==roster and self:ScopeMatches(scope,saved.rev) then
        snapshot=self:SnapshotDirtyState(self.state,prior,scope,"host")
        if snapshot then
            self.networkMetrics=self.networkMetrics or {}
            self.networkMetrics.scopedHostCheckpoints=(self.networkMetrics.scopedHostCheckpoints or 0)+1
        end
    end
    if not snapshot then snapshot=self.SharedSnapshot and self:SharedSnapshot(self.state,prior) or copy(self.state) end
    NauseRaidToolsDB.checkpoints[self.me] = {
        protocol = self.protocol, state = snapshot, rev = self.rev, savedAt = now,
        members = copy(self.roster),
    }
    self.checkpointState,self.checkpointRoster=self.state,roster
end

-- A peer checkpoint is a public baseline, never authority to award or trade.
function A:PersistPeerSession(scope)
    local s=self.state
    if not self.me or self.demo or self.recoveryPending or self:IsLeader()
        or not s or s.groupTest or s.leader~=self.leader or not self.Client:InRaid() then return end
    self:InitStorage()
    local db=NauseRaidToolsDB
    db.peerSessions=type(db.peerSessions)=="table" and db.peerSessions or {}
    local saved=db.peerSessions[self.me]
    if self.peerCheckpointState==s and saved and saved.rev==self.rev and saved.state.id==s.id then
        saved.savedAt=A.Client:ServerTime();return
    end
    local prior=type(saved)=="table" and type(saved.state)=="table" and saved.state.id==s.id and saved.state or nil
    local public
    if prior and scope and scope.kind=="peer" and self.peerCheckpointState==scope.baseState
        and self:ScopeMatches(scope,saved.rev) then
        public=self:SnapshotDirtyState(s,prior,scope,"peer")
        if public then
            self.networkMetrics=self.networkMetrics or {}
            self.networkMetrics.scopedPeerCheckpoints=(self.networkMetrics.scopedPeerCheckpoints or 0)+1
        end
    end
    if not public then
        local clean={}
        for key,value in pairs(s) do if key~="items" then clean[key]=value end end
        clean.items={}
        for index,item in ipairs(s.items) do
            local projection={}
            for key,value in pairs(item) do
                if key~="ballots" and key~="votes" and key~="closedResults" and key~="ballotInvalidations" then projection[key]=value end
            end
            clean.items[index]=projection
        end
        public=self.SharedSnapshot and self:SharedSnapshot(clean,prior) or copy(clean)
    end
    db.peerSessions[self.me]={protocol=self.protocol,rev=self.rev,state=public,savedAt=A.Client:ServerTime()}
    self.peerCheckpointState=s
end

function A:LoadPeerResumeCache()
    local db=NauseRaidToolsDB
    local saved=db and type(db.peerSessions)=="table" and db.peerSessions[self.me]
    local s=type(saved)=="table" and saved.state
    local now=A.Client:ServerTime()
    if not self.demo and not self.recoveryPending and not self.locatedRecovery and self.Client:InRaid()
        and type(s)=="table" and not s.groupTest and s.leader==self.leader and self.roster[self.leader]
        and self.roster[self.me] and type(s.id)=="string" and type(s.items)=="table"
        and saved.protocol==self.protocol and type(saved.rev)=="number" and saved.rev>=0
        and type(saved.savedAt)=="number" and now>=saved.savedAt and now-saved.savedAt<=43200 then
        return saved
    end
end

function A:ClearPeerSession()
    if self.demo then return end
    local db=NauseRaidToolsDB
    if self.me and db and type(db.peerSessions)=="table" then db.peerSessions[self.me]=nil end
    self.peerCheckpointState,self.resumeCache,self.resumeToken=nil,nil,nil
end

function A:ClearCheckpoint()
    if self.demo then return end
    self:InitStorage()
    if self.me then NauseRaidToolsDB.checkpoints[self.me] = nil end
    self.checkpointState,self.checkpointRoster=nil,nil
end

function A:RecoveryAvailable()
    self:InitStorage()
    if self.demo or not self:IsLeader() or self.state then return false end
    local saved = NauseRaidToolsDB.checkpoints[self.me]
    return saved and (saved.protocol == self.protocol or saved.protocol == 24 or saved.protocol == 23 or saved.protocol == 22 or saved.protocol == 21 or saved.protocol == 19 or saved.protocol == 18 or saved.protocol == 17 or saved.protocol == 3 or saved.protocol == 4 or saved.protocol == 5 or saved.protocol == 6 or saved.protocol == 7 or saved.protocol == 8 or saved.protocol == 9 or saved.protocol == 10 or saved.protocol == 11 or saved.protocol == 12 or saved.protocol == 13) and type(saved.state) == "table"
        and not saved.state.groupTest and saved.state.leader == self.me and type(saved.savedAt) == "number"
        and A.Client:ServerTime() >= saved.savedAt and A.Client:ServerTime() - saved.savedAt <= 43200
end

function A:ResumeSession()
    if self.recoveryPending or self.recoveryHasNewer then
        self:Print("The saved checkpoint could be stale. Use Settings > Session > Recovery & Sync > Resynchronise to retry recovery.");return false
    end
    if not self:RecoveryAvailable() then self:Print("No compatible saved session from the last 12 hours is available for this raid leader."); return false end
    local saved = NauseRaidToolsDB.checkpoints[self.me]
    local overlap = false
    for name in pairs(saved.members or {}) do
        if name ~= self.me and self.roster[name] then overlap = true end
    end
    if not overlap then self:Print("No other member of the saved raid is present. Start a new session for this raid."); return false end
    return self:RestoreSession(saved, false)
end

function A:RestoreSession(saved, recovered)
    self.state, self.rev = copy(saved.state), saved.rev + 1
    local s = self.state
    -- Upgrade legacy receipt rows before publishing the recovered session.
    if self.CompactNativeReceiptLedger then self:CompactNativeReceiptLedger(s) end
    if recovered and self.gameLeader~=nil then s.delegatedHost=self.gameLeader~=self.me or nil end
    if s.leader~=self.me then s.previousHost=s.leader end
    s.leader = self.me
    s.responseOptions=self:CleanResponses(s.responseOptions) or self:DefaultResponses()
    s.responseNextID=s.responseNextID or 6
    s.responseConfigRevision=s.responseConfigRevision or 0
    s.tradeActivity = {}
    s.corpseRoutes={}
    s.lootConfiguration=self:CleanLootConfiguration(s.lootConfiguration) or self:DefaultLootConfiguration()
    -- Preserve the policy under which a confirmed but unacknowledged native
    -- receipt was issued before advancing the policy revision.
    if self.RememberNativePolicy then self:RememberNativePolicy() end
    -- Resume retains rules but requires explicit re-enabling of physical automation.
    s.lootConfiguration.automatic=false;s.lootConfigRevision=(s.lootConfigRevision or 0)+1
    if recovered then s.lootConfiguration.collection=false end
    s.warningSettings=self:CleanWarningSettings(s.warningSettings) or self:DefaultWarningSettings()
    s.trackedLoot, s.lootSequences = s.trackedLoot or {}, {}
    s.autoCollect = not recovered and s.autoCollect ~= false
    for _, entry in ipairs(s.trackedLoot) do entry.verifiedHolder = false end
    s.responseDuration = self:ValidResponseDuration(s.responseDuration) and s.responseDuration or self.defaultResponseDuration
    s.masterFallback = s.masterFallback or (not s.masterWasGame and s.master) or NauseRaidToolsDB.raidSetup.master or self.me
    s.masterAutoSync = nil
    self:ApplyGameMaster()
    s.historyID = s.historyID or s.id
    s.recoveredFrom = s.id
    s.id = tostring(A.Client:ServerTime()) .. ":" .. tostring(math.random(100000, 999999)) .. ":resume"
    for name in pairs(s.council) do if not self.roster[name] then s.council[name] = nil end end
    for _, item in ipairs(s.items) do
        item.responseOptions=self:CleanResponses(item.responseOptions) or self:DefaultResponses()
        item.ballotInvalidations = item.ballotInvalidations or {}
        for _, response in pairs(item.responses) do response.revision = response.revision or 1 end
        for _, ballot in pairs(item.ballots) do
            ballot.versions = ballot.versions or {}
            for name in pairs(ballot.choices) do if item.responses[name] then ballot.versions[name] = item.responses[name].revision end end
        end
        item.responseRound = item.responseRound or 0
        item.responseDuration = item.responseDuration or 0
        item.responseDeadline = item.responseDeadline or false
        if item.status=="open" and not item.responseDeadline and not self:ResponsePopupRound(item) then
            item.responseDuration=s.responseDuration;item.responseDeadline=A.Client:ServerTime()+item.responseDuration
        end
        if not recovered and saved.protocol<24 and item.status~="awarded" then
            item.deadline=false
            if item.voting=="closed" then item.voting="open";item.closedResults=false end
        end
        item.noResponse = item.noResponse or {}
        item.responseMembers = item.responseMembers or copy(self.roster)
        if saved.protocol < 5 and item.status == "open" and item.voting == "idle" then self:StartBallot(item) end
        if item.status ~= "awarded" and item.voting ~= "closed" then
            for voter, ballot in pairs(item.ballots) do
                if not self.roster[voter] or (not self:IsCouncilMember(voter) and not ballot.masterVote) then item.ballots[voter] = nil
                else
                    for candidate in pairs(ballot.choices) do if not self.roster[candidate] then ballot.choices[candidate] = nil end end
                    if not ballot.abstain and not next(ballot.choices) then item.ballots[voter] = nil end
                end
            end
            item.ballotVersion = (item.ballotVersion or 0) + 1
        end
        self:Record(item)
    end
    if self.ImportArchivedAwards then self:ImportArchivedAwards() end
    -- The restored baseline is needed before other clients can act again.
    self:Publish(nil,{liveResponse=true,resumeHistory=not recovered and saved.protocol==self.protocol})
    self:Changed()
    self:Print(recovered and "Loot session recovered. Check any in-flight deliveries before re-enabling automatic loot routing."
        or "Saved session resumed. Loot, responses and valid council votes have been restored.")
    return true
end

function A:StartReadiness()
    if self.demo or not self:IsLeader() then self:Print("Only the raid leader can run a raid readiness check."); return false end
    if self.readiness and A.Client:Uptime() - self.readiness.started < 15 then self:Print("Wait 15 seconds between checks."); return false end
    local check = {id = tostring(A.Client:ServerTime()) .. ":" .. tostring(math.random(100000, 999999)), started = A.Client:Uptime(), members = {}}
    for member in pairs(self.roster) do check.members[member] = {} end
    self.readiness = check
    self:Render()
    check.members[self.me] = {version = self.version, protocol = self.protocol, popup = self.ui.popup:IsShown() == true}
    self:Send({kind = "readiness", check = check.id})
    self:ShowReadiness()
    return true
end

function A:FeaturePacket(sender, p)
    if p.kind == "readiness" then
        if sender ~= self.leader or sender == self.me or type(p.check) ~= "string" or #p.check > 80 then return true end
        if self.lastProbe and A.Client:Uptime() - self.lastProbe < 5 then return true end
        self.lastProbe = A.Client:Uptime()
        self:Render()
        self:Send({kind = "readinessReply", check = p.check, version = self.version,
            wire = self.protocol, popup = self.ui.popup:IsShown() == true}, sender)
        return true
    elseif p.kind == "readinessReply" then
        local r = self.readiness
        if not self:IsLeader() or not r or p.check ~= r.id or not r.members[sender] or A.Client:Uptime() - r.started > 60 then return true end
        if type(p.version) ~= "string" or #p.version > 40 or not p.version:match("^[%w%.%-]+$") or type(p.wire) ~= "number" or type(p.popup) ~= "boolean" then return true end
        r.members[sender] = {version = p.version, protocol = p.wire, popup = p.popup}
        self:RenderReadiness()
        return true
    end
    return false
end

-- Display choices stay per-character and are never part of raid profiles/state.
function A:DisplayPreferences()
    self:InitStorage()
    local db=NauseRaidToolsDB
    if type(db.displayPreferences)~="table" then db.displayPreferences={} end
    local character=self.me or "local"
    if type(db.displayPreferences[character])~="table" then db.displayPreferences[character]={} end
    local prefs=db.displayPreferences[character]
    if type(prefs.lootAutoOpen)~="boolean" then
        prefs.lootAutoOpen=self:LootConfiguration().openWindow==true
    end
    return prefs
end
function A:LootWindowLayout(kind)
    local db=NauseRaidToolsDB
    local byCharacter=db and db.displayPreferences
    local prefs=type(byCharacter)=="table" and byCharacter[self.me or "local"]
    return type(prefs)=="table" and prefs[kind.."Layout"]=="Compact" and "Compact" or "Full"
end

function A:SetLootWindowLayout(kind, mode)
    if (kind~="voting" and kind~="timer") or (mode~="Full" and mode~="Compact") then return false end
    if self:LootWindowLayout(kind)==mode then return true end
    local u=self.ui
    local frame=u and (kind=="voting" and u.main or u.lootTimers.window)
    if frame then
        if frame.nrtResizing then return false end
        self:FinishWindowMove(frame)
        self:SaveWindowLayout(frame,frame.nrtWindowName)
    end
    self:DisplayPreferences()[kind.."Layout"]=mode
    if frame then
        local saved=self:SavedWindowLayout(frame)
        self:ResizeReadableWindow(frame,self:PreferredWindowSize(frame,saved))
        self:RestoreWindowPosition(frame,saved)
        self:SaveWindowLayout(frame,frame.nrtWindowName)
        self:Render()
    end
    return true
end

function A:ResponseTooltipPanelEnabled()
    return self:DisplayPreferences().responseTooltipPanel~=false
end

function A:SetResponseTooltipPanelEnabled(enabled)
    self:DisplayPreferences().responseTooltipPanel=enabled==true
    if not self.ui then return end
    local popup=self.ui.popup
    self:ResizeReadableWindow(popup,popup:GetWidth(),popup:GetHeight())
    self:ClampWindowPosition(popup)
    self:RenderSettings()
end

function A:LootWindowAutoOpen()
    return self:DisplayPreferences().lootAutoOpen
end
function A:SetLootWindowAutoOpen(enabled)
    self:DisplayPreferences().lootAutoOpen=enabled==true
    if self.RenderSettings then self:RenderSettings() end
end

-- Guided setup edits a local draft until Save or Start is chosen.
