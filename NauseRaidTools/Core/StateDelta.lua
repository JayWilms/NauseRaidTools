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

function A:PublicState(prior,reuseItems)
    if not self.state then return false end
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
            if before~=after and type(before)=="table" and type(after)=="table" and #before>0 then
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
function A:CompactStateChanges(edits,base)
    local packed,templates,releases,byGUID,links={},{},{},{},{}
    local stable=true
    for _,edit in ipairs(edits) do
        if edit.path[1]=="trackedLoot" and (#edit.path<=2 or edit.path[3]=="guid") then stable=false end
    end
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
    local result,touched
    if ownedBase then
        result={};touched={}
        for k,v in pairs(state) do result[k]=v end
    else result=self.Copy(state) end
    local function own(key)
        if touched and not touched[key] then result[key]=self.Copy(result[key]);touched[key]=true end
    end
    for _,edit in ipairs(edits) do
        local at=result
        if type(edit.path)~="table" or #edit.path==0 or #edit.path>14 then return end
        local root=edit.path[1]
        if type(root)~="string" and type(root)~="number" then return end
        if #edit.path>1 or edit.prune~=nil then own(root) end
        for i=1,#edit.path-1 do
            at=type(at)=="table" and at[edit.path[i]] or nil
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
            at[key]=kept
        elseif edit.remove then at[key]=nil else at[key]=self.Copy(edit.value) end
    end
    if releases~=nil then
        if type(releases)~="string" or #releases==0 or #releases>2000 or releases:find("[^%d,;]") or releases:find(";;") or releases:sub(1,1)==";" or releases:sub(-1)==";"
            or type(templates)~="table" or #templates>40 or type(result.items)~="table" then return end
        own("items");own("trackedLoot")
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
                local tracked=result.trackedLoot and result.trackedLoot[index]
                if not tracked or tracked.guid~=entry.guid then return end
                tracked.item=id
            end
        end
    end
    return result
end
