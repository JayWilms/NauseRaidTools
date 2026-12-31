local _,A=...

-- Prior snapshots are immutable. Reuse unchanged subtrees instead of
-- allocating a second complete session on every timer or response event.
-- Never retain a reference to a mutable live-state table.
function A:SharedSnapshot(value,prior)
    if type(value)~="table" then return value end
    if type(prior)~="table" then return self.Copy(value) end
    local result
    local function writable()
        if not result then result={};for k,v in pairs(prior) do result[k]=v end end
        return result
    end
    for k,v in pairs(value) do
        local nextValue=self:SharedSnapshot(v,prior[k])
        if nextValue~=prior[k] then writable()[k]=nextValue end
    end
    for k in pairs(prior) do if value[k]==nil then writable()[k]=nil end end
    return result or prior
end

local function shallow(value)
    local result={}
    for key,v in pairs(value) do result[key]=v end
    return result
end

-- A scope is constructed locally after a successful reducer (host), or
-- from a successfully applied delta (peer). Never read it from a request.
-- Roots are dirty fields; selected stable-ID lists can be updated row by row.
local singleItemOps={respond=true,overrideResponse=true,close=true,expireResponses=true,
    setVote=true,vote=true,abstain=true,openVoting=true,closeVoting=true,resetVoting=true,expireVoting=true}
function A:HostMutationScope(p,changes)
    local state=self.state
    if not state or self.demo or state.groupTest or self.recoveryPending then return end
    local scope={kind="host",state=state,baseRev=self.rev-1,rev=self.rev,roster=self:RosterKey(),
        roots={releaseRoster=true,compactLootReports=true,recoveryBackup=true},lists={}}
    if singleItemOps[p.op] then
        if type(p.item)~="number" or not self:ItemByID(p.item) then return end
        scope.roots.items=true;scope.lists.items={[p.item]=true}
        if p.op=="respond" then scope.roots.responsePopups=true end
        scope.noItemLinks=true
        scope.noRoundChange=p.op~="resetVoting"
    elseif p.op=="responsePopupReady" then scope.roots.responsePopups=true
    elseif p.op=="equipmentSnapshot" then scope.roots.equipmentSnapshots=true
    elseif p.op=="tradeActivity" then scope.roots.tradeActivity=true
    elseif p.op=="corpseNativeReceipt" and type(changes)=="table" and changes.receiptOnly then
        scope.roots.nativeReceipts=true;scope.roots.nativeReceiptContexts=true
        scope.receiptOnly=true;scope.receiptToken=p.token
    elseif p.op=="lootReport" and type(changes)=="table" and type(changes.copies)=="table" and type(changes.items)=="table" then
        scope.roots.trackedLoot=true;scope.lists.trackedLoot=changes.copies
        scope.roots.lootSequences=true;scope.roots.nextTrackedID=true
        if next(changes.items) then scope.roots.items=true;scope.lists.items=changes.items end
        -- A non-urgent heartbeat only refreshes the existing bag reading
        -- (same identity, link, quality, kind, holder, eligibility).
        scope.stableLoot=p.urgentLootChange==false
    else
        -- Awards, archive, releases, policies, class auto-pass, recovery,
        -- direct publications and complex operations use the full path.
        return
    end
    return scope
end

function A:MergeResponseScope(before,after)
    if not before or not after or before.state~=after.state or before.roster~=after.roster
        or before.rev~=after.baseRev then return end
    before.rev=after.rev
    for key in pairs(after.roots) do before.roots[key]=true end
    for id in pairs(after.lists.items) do before.lists.items[id]=true end
    return before
end

function A:ScopeMatches(scope,baseRev)
    return scope and scope.state==self.state and scope.rev==self.rev and scope.baseRev==baseRev
        and (scope.kind~="host" or (not self.demo and not self.recoveryPending and scope.roster==self:RosterKey()))
end

local function peerItem(self,item,prior)
    local projection={}
    for key,value in pairs(item) do
        if key~="ballots" and key~="votes" and key~="closedResults" and key~="ballotInvalidations" then projection[key]=value end
    end
    return self:SharedSnapshot(projection,prior)
end

local function denseList(list)
    local count,n,ids=0,#list,{}
    for index,row in pairs(list) do
        if type(index)~="number" or index%1~=0 or index<1 or index>n
            or type(row)~="table" or type(row.id)~="number" or ids[row.id] then return false end
        ids[row.id]=true;count=count+1
    end
    return count==n
end

-- Immutable, independent snapshots. Unchanged branches come only from a
-- previous immutable snapshot, never from the mutable authoritative state.
-- Unexpected root/array structure is a conservative full-snapshot fallback.
function A:SnapshotDirtyState(live,prior,scope,mode)
    if type(prior)~="table" or prior.id~=live.id or scope.state~=live then return end
    local roots,lists=scope.roots,scope.lists
    -- Detect new/removed or unexpectedly changed scalar roots, even if a
    -- caller forgot to declare one. Public equipment has a legacy {} default.
    for key,value in pairs(live) do
        if not roots[key] then
            if type(value)~=type(prior[key]) or (type(value)~="table" and value~=prior[key]) then return end
        end
    end
    for key in pairs(prior) do
        if not roots[key] and live[key]==nil and not (mode=="public" and key=="equipmentSnapshots") then return end
    end
    local result=shallow(prior)
    for _,key in ipairs({"items","trackedLoot"}) do
        local current,old=live[key],prior[key]
        if type(current)=="table" and type(old)=="table" then
            if not denseList(current) or not denseList(old) then return end
            local dirty=lists[key]
            if dirty or not roots[key] then
                if #current<#old or (not dirty and #current~=#old) then return end
                local found={};local updated
                for i,row in ipairs(current) do
                    local previous=old[i]
                    if type(row)~="table" or type(row.id)~="number" or (previous and (type(previous)~="table" or row.id~=previous.id)) then return end
                    if dirty and dirty[row.id] then
                        found[row.id]=true
                        local projected
                        if key=="items" and mode=="public" then projected=self:PublicItem(row,false,previous)
                        elseif key=="items" and mode=="peer" then projected=peerItem(self,row,previous)
                        else projected=self:SharedSnapshot(row,previous) end
                        if projected~=previous then updated=updated or shallow(old);updated[i]=projected end
                    elseif not previous then return end
                end
                if dirty then for id in pairs(dirty) do if not found[id] then return end end end
                if updated then result[key]=updated end
            elseif key=="items" and (mode=="public" or mode=="peer") then
                -- Prune/replace paths use full item projection. They must
                -- still strip private vote data from all public/peer rows.
                local byID={};for _,row in ipairs(old) do byID[row.id]=row end
                local updated={}
                for i,row in ipairs(current) do
                    if mode=="public" then updated[i]=self:PublicItem(row,false,byID[row.id])
                    else updated[i]=peerItem(self,row,byID[row.id]) end
                end
                result[key]=updated
            else result[key]=self:SharedSnapshot(current,old) end
        elseif current~=old then return end
    end
    for key in pairs(roots) do
        if key~="items" and key~="trackedLoot" then
            if scope.receiptOnly and key=="nativeReceipts" and type(prior[key])=="table" and type(live[key])=="table"
                and prior[key][scope.receiptToken]==nil and live[key][scope.receiptToken]~=nil then
                -- The accepted utility receipt appends one exact token. No
                -- existing record is altered; preserve immutable prior rows.
                local ledger=shallow(prior[key]);ledger[scope.receiptToken]=self.Copy(live[key][scope.receiptToken]);result[key]=ledger
            elseif scope.receiptOnly and key=="nativeReceiptContexts" and type(prior[key])=="table" and type(live[key])=="table" then
                local n=#prior[key]
                if #live[key]==n then result[key]=prior[key]
                elseif #live[key]==n+1 then local contexts=shallow(prior[key]);contexts[n+1]=self.Copy(live[key][n+1]);result[key]=contexts
                else return end
            else result[key]=self:SharedSnapshot(live[key],prior[key]) end
        end
    end
    if mode=="public" then result.equipmentSnapshots=result.equipmentSnapshots or {} end
    return result
end

function A:PeerMutationScope(before,after,baseRev,rev)
    if before.id~=after.id then return end
    local scope={kind="peer",state=after,baseState=before,baseRev=baseRev,rev=rev,roots={},lists={}}
    for key,value in pairs(after) do if before[key]~=value then scope.roots[key]=true end end
    for key in pairs(before) do if after[key]==nil then scope.roots[key]=true end end
    for _,key in ipairs({"items","trackedLoot"}) do
        if scope.roots[key] then
            local old,new=before[key],after[key]
            if type(old)=="table" and type(new)=="table" and #new>=#old and denseList(old) and denseList(new) then
                local dirty,stable={},true
                for index,row in ipairs(new) do
                    local previous=old[index]
                    if type(row)~="table" or type(row.id)~="number" or (previous and (type(previous)~="table" or previous.id~=row.id)) then stable=false;break end
                    if row~=previous then dirty[row.id]=true end
                end
                if stable then scope.lists[key]=dirty end
            end
        end
    end
    return scope
end

function A:ScopedMaintenance(scope)
    if not scope or scope.state~=self.state or scope.rev~=self.rev then return end
    local roots=scope.roots
    if scope.kind=="host" then
        if not scope.publicScoped then return end
        -- All whitelisted non-loot item changes retain links and ownership.
        local loot=roots.trackedLoot
        return not loot or scope.stableLoot,
            scope.stableLoot or (not loot and (not roots.items or scope.noItemLinks)),
            not roots.items or scope.noRoundChange or (loot and scope.lists.items~=nil)
    elseif scope.kind=="peer" then
        -- Only skip work when both inputs are same-session, validated live
        -- states and the relevant fields/rounds are demonstrably unchanged.
        local before,after=scope.baseState,self.state
        local noLoot=not roots.trackedLoot and not roots.lootConfiguration and not roots.master
            and not roots.masterBlocked and not roots.leader and not roots.council and not roots.retiredGUIDs
            and not roots.historyID and not roots.items
        local sameLinks=not roots.trackedLoot
        local sameRounds=true
        local old,new=before.items,after.items
        if type(old)~="table" or type(new)~="table" or #old~=#new then sameLinks,sameRounds=false,false
        elseif roots.items then
            for i,row in ipairs(new) do
                local prior=old[i]
                if type(prior)~="table" or type(row)~="table" or prior.id~=row.id then sameLinks,sameRounds=false,false;break end
                if row.link~=prior.link then sameLinks=false end
                if row.round~=prior.round or row.responseRound~=prior.responseRound then sameRounds=false end
            end
        end
        return noLoot,sameLinks,sameRounds
    end
end

function A:PublicState(prior,reuseItems,scope)
    if not self.state then return false end
    if scope then
        local scoped=self:SnapshotDirtyState(self.state,prior,scope,"public")
        if scoped then return scoped,true end
        reuseItems=false -- an unexpected scoped shape must use the full projection
    end
    if type(prior)~="table" or prior.id~=self.state.id then prior={} end
    local state={}
    for key,value in pairs(self.state) do
        if key~="items" then state[key]=self:SharedSnapshot(value,prior[key]) end
    end
    state.equipmentSnapshots=state.equipmentSnapshots or {};state.items={}
    if reuseItems and prior.items then state.items=prior.items;return state end
    local byID={}
    for _,item in ipairs(prior.items or {}) do byID[item.id]=item end
    local same=prior.items~=nil and #prior.items==#self.state.items
    for index,item in ipairs(self.state.items) do
        state.items[index]=self:PublicItem(item,false,byID[item.id])
        if same and prior.items[index]~=state.items[index] then same=false end
    end
    if same then state.items=prior.items end
    return state
end

-- Ordered structural edits carry only changed public fields. Explicit deletion
-- avoids retaining old winners, responses or role memberships on recipients.
function A:StateChanges(old,new)
    local edits,path={},{}
    local function walk(before,after,depth)
        if before==after then return end
        if type(before)=="table" and type(after)=="table" then
            -- A burst of first answers used to repeat the full item/response
            -- path for every raider, including each time an unsent delta was
            -- superseded. If most of the map consists of new responses,
            -- transmit the exact complete map using the existing edit format.
            -- Sparse changes and edits to existing answers stay differential.
            if depth==4 and path[1]=="items" and path[3]=="responses" then
                local total,added=0,0
                for name in pairs(after) do
                    total=total+1
                    if before[name]==nil then added=added+1 end
                end
                if added>=4 and added*4>=total*3 then
                    edits[#edits+1]={path=self.Copy(path),value=self.Copy(after)}
                    return
                end
            end
            for key in pairs(before) do
                if after[key]==nil then
                    path[depth]=key;edits[#edits+1]={path=self.Copy(path),remove=true}
                end
            end
            for key,value in pairs(after) do
                if before[key]~=value then path[depth]=key;walk(before[key],value,depth+1) end
            end
            path[depth]=nil
        else edits[#edits+1]={path=self.Copy(path),value=self.Copy(after)} end
    end
    -- The active lists are dense, stable-ID arrays. Compact the baseline
    -- before diffing an archive instead of treating every shifted row as new.
    if type(old)=="table" and type(new)=="table" then
        local virtual
        for _,field in ipairs({"items","trackedLoot"}) do
            local before,after=old[field],new[field]
            local possiblePrune=before~=after and type(before)=="table" and type(after)=="table" and #before>0
            if possiblePrune and #after>=#before then
                -- Ordinary row edits/appends keep stable IDs at the same
                -- positions. Only build archive maps when a removal is possible.
                local prefix=true
                for i,row in ipairs(before) do
                    if type(row)~="table" or type(after[i])~="table" or row.id==nil or row.id~=after[i].id then prefix=false;break end
                end
                if prefix then possiblePrune=false end
            end
            if possiblePrune then
                local ids,removed,kept,valid={},{},{},true
                for _,row in ipairs(after) do
                    if type(row)~="table" or type(row.id)~="number" or ids[row.id] then valid=false;break end
                    ids[row.id]=true
                end
                local seen={}
                if valid then for _,row in ipairs(before) do
                    if type(row)~="table" or type(row.id)~="number" or seen[row.id] then valid=false;break end
                    seen[row.id]=true
                    if ids[row.id] then kept[#kept+1]=row else removed[#removed+1]=row.id end
                end end
                -- Only use the operation for dense lists whose survivors
                -- remain in order. General edits still handle other shapes.
                if valid then
                    local count=0;for _ in pairs(before) do count=count+1 end
                    if count~=#before then valid=false end
                    count=0;for _ in pairs(after) do count=count+1 end
                    if count~=#after then valid=false end
                    for i,row in ipairs(kept) do if not after[i] or after[i].id~=row.id then valid=false;break end end
                end
                if valid and #removed>0 then
                    if not virtual then virtual={};for k,v in pairs(old) do virtual[k]=v end end
                    virtual[field]=kept
                    edits[#edits+1]={path={field},prune=removed}
                end
            end
        end
        old=virtual or old
    end
    walk(old,new,1)
    return edits
end

-- A release already has a baseline of physical/simulated tracked copies.
-- Reuse their links/GUIDs, and send identical round settings just once.
function A:CompactStateChanges(edits,base,ownedEdits)
    local stable,hasRelease=true,false
    for _,edit in ipairs(edits) do
        if edit.path[1]=="trackedLoot" and (#edit.path<=2 or edit.path[3]=="guid") then stable=false end
        if #edit.path==2 and edit.path[1]=="items" and type(edit.value)=="table" and edit.value.lootGUID and edit.value.id then hasRelease=true end
    end
    if not hasRelease then return ownedEdits and edits or self.Copy(edits) end
    local packed,templates,releases,byGUID,links={},{},{},{},{}
    for index,entry in ipairs(base and base.trackedLoot or {}) do if entry.guid then byGUID[entry.guid]=index end end
    for i,edit in ipairs(edits) do
        local value=edit.value
        local index=type(value)=="table" and byGUID[value.lootGUID]
        local entry=index and base.trackedLoot[index]
        if #edit.path==2 and edit.path[1]=="items" and entry and entry.link==value.link and value.id then
            local template=self.Copy(value)
            template.id,template.link,template.lootGUID=nil,nil,nil
            local options=type(base.responseOptions)=="table" and #self:StateChanges(base.responseOptions,template.responseOptions)==0
            local rules=type(base.rules)=="table" and #self:StateChanges(base.rules,template.votingRules)==0
            local duration=type(base.responseDuration)=="number" and template.responseDuration==base.responseDuration
            local members=type(base.releaseRoster)=="table" and type(template.responseMembers)=="table"
                and #self:StateChanges(base.releaseRoster,template.responseMembers)==0
            if options then template.responseOptions=nil end
            if rules then template.votingRules=nil end
            if duration then template.responseDuration=nil end
            if members then template.responseMembers=nil end
            template={template,options,rules,duration,members}
            local found
            for n,existing in ipairs(templates) do
                if #self:StateChanges(existing,template)==0 then found=n;break end
            end
            if not found then templates[#templates+1]=template;found=#templates end
            releases[#releases+1]=table.concat({edit.path[2],index,value.id,found,stable and 1 or 0},",")
            links[index]=value.id
        else packed[#packed+1]=self.Copy(edit) end
    end
    if stable then
        for i=#packed,1,-1 do
            local edit=packed[i]
            if #edit.path==3 and edit.path[1]=="trackedLoot" and edit.path[3]=="item" and links[edit.path[2]]==edit.value and not edit.remove then table.remove(packed,i) end
        end
    end
    return packed,#templates>0 and templates or nil,#releases>0 and table.concat(releases,";") or nil
end

function A:ApplyStateChanges(state,edits,templates,releases,ownedBase)
    local result,owned
    if ownedBase then
        result=shallow(state);owned={[result]=true}
    else result=self.Copy(state) end
    local function own(parent,key)
        local value=parent[key]
        if owned and type(value)=="table" and not owned[value] then
            value=shallow(value);parent[key]=value;owned[value]=true
        end
        return value
    end
    for _,edit in ipairs(edits) do
        local at=result
        if type(edit.path)~="table" or #edit.path==0 or #edit.path>14 then return end
        local root=edit.path[1]
        if type(root)~="string" and type(root)~="number" then return end
        for i=1,#edit.path-1 do
            local k=edit.path[i]
            if type(k)~="string" and type(k)~="number" then return end
            at=type(at)=="table" and own(at,k) or nil
            if type(at)~="table" then return end
        end
        local key=edit.path[#edit.path]
        if type(at)~="table" or (type(key)~="string" and type(key)~="number") then return end
        if edit.prune~=nil then
            local list=at[key]
            if #edit.path~=1 or (key~="items" and key~="trackedLoot") or type(list)~="table"
                or type(edit.prune)~="table" or #edit.prune<1 or #edit.prune>80 or edit.remove or edit.value~=nil then return end
            local ids,kept,count={}, {},0
            for index,id in pairs(edit.prune) do
                if type(index)~="number" or index%1~=0 or index<1 or index>#edit.prune
                    or type(id)~="number" or id%1~=0 or id<1 or id>1000000000 or ids[id] then return end
                ids[id]=true;count=count+1
            end
            if count~=#edit.prune then return end
            for _,row in ipairs(list) do
                if type(row)~="table" or type(row.id)~="number" then return end
                if ids[row.id] then ids[row.id]=nil else kept[#kept+1]=row end
            end
            if next(ids) then return end
            at[key]=kept;if owned then owned[kept]=true end
        elseif edit.remove then at[key]=nil else
            at[key]=self.Copy(edit.value)
            if owned and type(at[key])=="table" then owned[at[key]]=true end
        end
    end
    if releases~=nil then
        if type(releases)~="string" or #releases==0 or #releases>2000 or releases:find("[^%d,;]") or releases:find(";;") or releases:sub(1,1)==";" or releases:sub(-1)==";"
            or type(templates)~="table" or #templates>40 or type(result.items)~="table" then return end
        own(result,"items");own(result,"trackedLoot")
        local seen,count={},0
        for row in releases:gmatch("[^;]+") do
            local at,index,id,n,link=row:match("^(%d+),(%d+),(%d+),(%d+),([01])$")
            at,index,id,n=tonumber(at),tonumber(index),tonumber(id),tonumber(n)
            count=count+1
            if not at or count>40 or at<1 or at>40 or index<1 or index>80 or id<1 or id>1000000000 or n<1 or n>40 or seen[at] then return end
            seen[at]=true
            local entry=state.trackedLoot and state.trackedLoot[index]
            local template=templates[n]
            if not entry or type(entry.link)~="string" or type(entry.guid)~="string" or type(template)~="table" or type(template[1])~="table" then return end
            local value=self.Copy(template[1])
            if template[2] then value.responseOptions=self.Copy(state.responseOptions) end
            if template[3] then value.votingRules=self.Copy(state.rules) end
            if template[4] then
                if type(state.responseDuration)~="number" or state.responseDuration<5 or state.responseDuration>600 or state.responseDuration%1~=0 then return end
                value.responseDuration=state.responseDuration
            end
            if template[5] then
                if type(state.releaseRoster)~="table" then return end
                local members,count={},0
                for name,enabled in pairs(state.releaseRoster) do
                    count=count+1
                    if count>40 or type(name)~="string" or enabled~=true then return end
                    members[name]=true
                end
                if count==0 then return end
                value.responseMembers=members
            end
            value.id,value.link,value.lootGUID=id,entry.link,entry.guid
            result.items[at]=value
            if link=="1" then
                local tracked=result.trackedLoot and own(result.trackedLoot,index)
                if not tracked or tracked.guid~=entry.guid then return end
                tracked.item=id
            end
        end
    end
    return result
end
