local addonName, A = ...
local PREFIX, PROTOCOL = "NauseRT", A.protocol
-- Protocol 25 is the unreleased performance branch. Older deployed
-- protocols continue using the original 32-row receipt format.
local ACK_BATCH_LIMIT=PROTOCOL>=25 and 320 or 32
local uintAlphabet="0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz-_"
local uintDigits={}
for i=1,#uintAlphabet do uintDigits[uintAlphabet:sub(i,i)]=i-1 end
local function uint(n,maximum)
    return type(n)=="number" and n%1==0 and n>=0 and n<=maximum
end
-- Printable base-32 variable-length unsigned integers: the upper half of
-- the alphabet continues the value. No NULs, control bytes or delimiter
-- escaping. Six/seven characters suffice for all allowed integers.
local function packUInt(n)
    if n<32 then return uintAlphabet:sub(n+1,n+1) end
    local out={}
    while n>=32 do
        local d=n%32+33;out[#out+1]=uintAlphabet:sub(d,d);n=math.floor(n/32)
    end
    out[#out+1]=uintAlphabet:sub(n+1,n+1)
    return table.concat(out)
end
local function readUInt(source,at,maximum)
    local n,factor=0,1
    for _=1,7 do
        local d=uintDigits[source:sub(at,at)]
        assert(d~=nil,"Invalid compact integer")
        at=at+1;n=n+(d%32)*factor
        assert(n<=maximum,"Compact integer exceeds limit")
        if d<32 then return n,at end
        factor=factor*32
    end
    error("Unterminated compact integer")
end

-- Self-contained receipt dictionary, not dependent on the receiving
-- player's roster revision. Order and nil request IDs are preserved.
local function packReceiptBatch(packet)
    local data=packet.data
    if type(data)~="table" or #data<8 or #data>ACK_BATCH_LIMIT then return end
    if type(packet.sid)~="string" or #packet.sid>80 then return end
    -- Only the known envelope and row fields can be compacted.
    for k in pairs(packet) do
        if k~="kind" and k~="op" and k~="sid" and k~="protocol" and k~="data" then return end
    end
    local names,list,rows={},{},{}
    local lastItem,lastRound
    for _,row in ipairs(data) do
        if type(row)~="table" or type(row[1])~="string" or #row[1]==0 or #row[1]>128
            or not uint(row[2],1000000000) or row[2]==0 or not uint(row[3],1000000000)
            or not uint(row[4],1000000000) or row[4]==0 or not uint(row[5],1000000000) or row[5]==0
            or (row[6]~=nil and (not uint(row[6],1000000000) or row[6]==0)) then return end
        for k in pairs(row) do if not uint(k,6) or k<1 then return end end
        local name=row[1]
        if not names[name] then
            if #list>=40 then return end
            list[#list+1]=name;names[name]=#list
        end
        local index=names[name]
        rows[#rows+1]=uintAlphabet:sub(index,index)
        local sameRound=row[2]==lastItem and row[3]==lastRound
        -- Common replies use revision 1 and repeat the item/round. Encode
        -- the choice and the two exceptional-field flags together.
        rows[#rows+1]=packUInt(row[4]*4+(row[5]~=1 and 1 or 0)+(sameRound and 0 or 2))
        if not sameRound then
            rows[#rows+1]=packUInt(row[2]);rows[#rows+1]=packUInt(row[3])
            lastItem,lastRound=row[2],row[3]
        end
        if row[5]~=1 then rows[#rows+1]=packUInt(row[5]) end
        rows[#rows+1]=packUInt(row[6] or 0)
    end
    local count=0;for k in pairs(data) do if not uint(k,#data) or k<1 then return end;count=count+1 end
    if count~=#data then return end
    local parts={packUInt(#list)}
    for _,name in ipairs(list) do parts[#parts+1]=packUInt(#name);parts[#parts+1]=name end
    parts[#parts+1]=packUInt(#data);parts[#parts+1]=table.concat(rows)
    return {kind=packet.kind,op=packet.op,sid=packet.sid,protocol=packet.protocol,receiptRows=table.concat(parts)}
end
local function unpackReceiptBatch(packet)
    local source=packet.receiptRows
    assert(packet.protocol>=25 and packet.data==nil and type(source)=="string" and #source<=32768,"Invalid compact receipt batch")
    local names,seen,rows={}, {},{}
    local count,at=readUInt(source,1,40)
    assert(count>0,"Empty receipt dictionary")
    for i=1,count do
        local length;length,at=readUInt(source,at,128)
        assert(length>0 and at+length-1<=#source,"Invalid receipt name")
        local name=source:sub(at,at+length-1);at=at+length
        assert(not seen[name],"Duplicate receipt name")
        names[i]=name;seen[name]=true
    end
    local n;n,at=readUInt(source,at,ACK_BATCH_LIMIT)
    assert(n>0,"Empty receipt batch")
    local lastItem,lastRound
    for i=1,n do
        local digit=uintDigits[source:sub(at,at)];at=at+1
        local name=digit and names[digit+1];assert(name,"Invalid receipt player")
        local header,item,round,revision,request
        header,at=readUInt(source,at,4000000003)
        local choice=math.floor(header/4)
        if math.floor(header/2)%2==0 then assert(lastItem,"Missing receipt item");item,round=lastItem,lastRound
        else
            item,at=readUInt(source,at,1000000000);assert(item>0,"Invalid receipt item")
            round,at=readUInt(source,at,1000000000);lastItem,lastRound=item,round
        end
        revision=1
        if header%2==1 then revision,at=readUInt(source,at,1000000000) end
        request,at=readUInt(source,at,1000000000)
        assert(choice>0 and revision>0,"Invalid receipt value")
        rows[i]={name,item,round,choice,revision,request~=0 and request or nil}
    end
    assert(at==#source+1,"Trailing receipt data")
    packet.receiptRows=nil;packet.data=rows
    return packet
end
-- A raider's request carries the exact same authoritative reducer inputs,
-- just without repeating field names in every message. No local cache or
-- roster assumptions, and no relaxation of the host's existing validation.
local requestKeys={op=true,sid=true,item=true,responseRound=true,choice=true,note=true,
    equipment=true,equipmentStamp=true,responseRequest=true,popupShownAt=true,responseAt=true,expectedResponseRevision=true}
local requestOptional={{"equipmentStamp",2147483646},{"responseRequest",1000000000},{"popupShownAt",4294967295},{"responseAt",4294967295}}
local function appendText(parts,value)
    parts[#parts+1]=packUInt(#value);parts[#parts+1]=value
end
local function readText(source,at,maximum)
    local n;n,at=readUInt(source,at,maximum)
    assert(at+n-1<=#source,"Truncated compact text")
    return source:sub(at,at+n-1),at+n
end
local function packResponseRequest(packet)
    local p=packet.data
    if type(p)~="table" or p.op~="respond" or type(p.sid)~="string" or #p.sid==0 or #p.sid>80
        or not uint(p.item,1000000000) or p.item==0 or not uint(p.responseRound,1000000000)
        or not uint(p.choice,1000000000) or p.choice==0 or type(p.note)~="string" or #p.note>100 then return end
    for k in pairs(packet) do if k~="kind" and k~="protocol" and k~="data" then return end end
    for k in pairs(p) do if not requestKeys[k] then return end end
    local mask=0
    for i,field in ipairs(requestOptional) do
        local v=p[field[1]]
        if v~=nil then
            if not uint(v,field[2]) then return end
            mask=mask+2^(i-1)
        end
    end
    if p.expectedResponseRevision~=nil then
        if not uint(p.expectedResponseRevision,1000000000) then return end
        mask=mask+32
    end
    local gear,count={},0
    if p.equipment~=nil then
        if type(p.equipment)~="table" then return end
        for slot,link in pairs(p.equipment) do
            count=count+1
            if count>2 or not uint(slot,19) or slot==0
                or (link~=false and (type(link)~="string" or #link==0 or #link>500)) then return end
            gear[#gear+1]=packUInt(slot)
            appendText(gear,link==false and "" or link)
        end
        mask=mask+16
    end
    local parts={packUInt(mask)}
    appendText(parts,p.sid)
    parts[#parts+1]=packUInt(p.item);parts[#parts+1]=packUInt(p.responseRound);parts[#parts+1]=packUInt(p.choice)
    appendText(parts,p.note)
    for _,field in ipairs(requestOptional) do if p[field[1]]~=nil then parts[#parts+1]=packUInt(p[field[1]]) end end
    if p.expectedResponseRevision~=nil then parts[#parts+1]=packUInt(p.expectedResponseRevision) end
    if p.equipment~=nil then parts[#parts+1]=packUInt(count);parts[#parts+1]=table.concat(gear) end
    return {kind="request",protocol=packet.protocol,responseData=table.concat(parts)}
end
local function unpackResponseRequest(packet)
    local s=packet.responseData
    assert(type(packet.protocol)=="number" and packet.protocol>=25 and packet.data==nil
        and type(s)=="string" and #s<=1300,"Invalid compact response request")
    local mask,at=readUInt(s,1,63)
    local p={op="respond"}
    p.sid,at=readText(s,at,80)
    p.item,at=readUInt(s,at,1000000000)
    p.responseRound,at=readUInt(s,at,1000000000)
    p.choice,at=readUInt(s,at,1000000000)
    p.note,at=readText(s,at,100)
    assert(#p.sid>0 and p.item>0 and p.choice>0,"Invalid compact response identity")
    for i,field in ipairs(requestOptional) do
        if math.floor(mask/2^(i-1))%2==1 then p[field[1]],at=readUInt(s,at,field[2]) end
    end
    if mask>=32 then p.expectedResponseRevision,at=readUInt(s,at,1000000000) end
    if math.floor(mask/16)%2==1 then
        local count;count,at=readUInt(s,at,2)
        p.equipment={}
        for _=1,count do
            local slot,link
            slot,at=readUInt(s,at,19);assert(slot>0 and p.equipment[slot]==nil,"Invalid compact equipment slot")
            link,at=readText(s,at,500)
            if link=="" then p.equipment[slot]=false else p.equipment[slot]=link end
        end
    end
    assert(at==#s+1,"Trailing response request data")
    packet.responseData=nil;packet.data=p
    return packet
end
local queue, incoming, completed, serial = {}, {}, {}, 0
local snapshotIncoming,snapshotSerial,snapshotCatchups={},0,{}
local SNAPSHOT_PAGE, SNAPSHOT_TOTAL, SNAPSHOT_MAX_PAGES=16384,2097152,192
local whisperAttempts, unreachableWhisperTargets = {}, {}

local function whisperKey(name)
    return name:lower():gsub("[ %-]", "")
end

local missingPlayerPattern
local function missingWhisperPlayer(message, now)
    if type(message) ~= "string" or (issecretvalue and issecretvalue(message)) then return end
    if not missingPlayerPattern then
        local marker = "NRTWHISPERTARGET"
        local template = ERR_CHAT_PLAYER_NOT_FOUND_S
        if type(template) ~= "string" then return end
        local ok, rendered = pcall(string.format, template:gsub("%%1%$s", "%%s"), marker)
        if not ok or not rendered:find(marker, 1, true) then return end
        missingPlayerPattern = "^" .. rendered:gsub("(%W)", "%%%1"):gsub(marker, "(.+)") .. "$"
    end
    local name = message:match(missingPlayerPattern)
    if not name then return end
    local key = whisperKey(name)
    local attemptedAt = whisperAttempts[key]
    if attemptedAt and now - attemptedAt <= 5 then
        local shown = unreachableWhisperTargets[key] or {}
        unreachableWhisperTargets[key] = shown
        shown.at=now
        return shown
    end
end

local function hideDuplicateWhisperError(chatFrame, _, message)
    local shown = missingWhisperPlayer(message, A.Client:Uptime())
    if not shown then return false end
    if shown[chatFrame] then return true end
    shown[chatFrame] = true
    return false
end

function A:WhisperTargetUnavailable(target)
    return unreachableWhisperTargets[whisperKey(target)] ~= nil or self:RecoveryOnline(target) == false
end
-- One pacing gate for this prefix, shared by every queued message/channel.
local nextSendAt,sendInterval=0,0.10
local sendTokens,tokenTime,throttleAt,cleanSends=8,nil,-math.huge,0
local refillRate,lastRateProbe=1,0
local throttleStreak=0
local bootNonce=tostring(math.random(100000,999999))
local unpack = unpack or table.unpack

function A:ResetTestTransport()
    queue,incoming,completed,snapshotIncoming,snapshotCatchups={},{},{},{},{}
    self.pendingResponseBatch=nil
    self.receiptBurstSID,self.receiptBurstAt=nil,nil
    self.publicBaseline,self.publicBaselineRev,self.recentBaselines=nil,nil,nil
    self.resumeCache,self.resumeToken,self.resumeAttempted,self.resumeFullWanted=nil,nil,nil,nil
    self.resumeFullLeader,self.resumeFullAt,self.compactResumeSID=nil,nil,nil
end

-- A normal response has a known schema. Escape to the general table format
-- for anything unusual (including future fields); never discard values.
local responseKeys={choice=true,note=true,revision=true,equipmentStamp=true,equipmentAt=true,equipment=true,autoPass=true}
local function responseWireMask(v)
    if not uint(v.choice,1000000000) or v.choice==0 or not uint(v.revision,1000000000) or v.revision==0
        or type(v.note)~="string" or #v.note>100 then return end
    if v.equipmentStamp~=nil and not uint(v.equipmentStamp,2147483646) then return end
    if v.equipmentAt~=nil and not uint(v.equipmentAt,4294967295) then return end
    if v.equipment~=nil and type(v.equipment)~="table" then return end
    if v.autoPass~=nil and type(v.autoPass)~="boolean" then return end
    for k in pairs(v) do if not responseKeys[k] then return end end
    return (v.equipmentStamp~=nil and 1 or 0)+(v.equipmentAt~=nil and 2 or 0)
        +(v.equipment~=nil and 4 or 0)+(v.autoPass~=nil and 8 or 0)
        +(v.revision~=1 and 16 or 0)+(v.note~="" and 32 or 0)
end

-- Length-prefixed values; no executable deserialization and no external libraries.
-- Compact tags are wire-only and used for protocol-25 public deltas. The
-- logical packet, checkpoints, authority rules and field semantics stay exact.
local function encode(v, depth, dictionary, compact)
    depth = (depth or 0) + 1
    assert(depth < 16, "Too deeply nested")
    local t = type(v)
    if t == "nil" then return "z" end
    if t == "boolean" then return v and "t" or "f" end
    if t == "number" then
        if compact and uint(v,4294967295) then return "u"..packUInt(v) end
        v = tostring(v); return "n" .. #v .. ":" .. v
    end
    if t == "string" then
        if dictionary and dictionary[v] then return "r"..dictionary[v]..":" end
        return "s" .. #v .. ":" .. v
    end
    assert(t == "table", "Unsupported wire type")
    if compact then
        local mask=responseWireMask(v)
        if mask~=nil then
            local parts={"q",packUInt(mask),packUInt(v.choice)}
            if v.revision~=1 then parts[#parts+1]=packUInt(v.revision) end
            if v.note~="" then parts[#parts+1]=packUInt(#v.note);parts[#parts+1]=v.note end
            if v.equipmentStamp~=nil then parts[#parts+1]=packUInt(v.equipmentStamp) end
            if v.equipmentAt~=nil then parts[#parts+1]=packUInt(v.equipmentAt) end
            if v.equipment~=nil then parts[#parts+1]=encode(v.equipment,depth,dictionary,compact) end
            if v.autoPass~=nil then parts[#parts+1]=v.autoPass and "t" or "f" end
            return table.concat(parts)
        end
        local n=#v
        if n>0 and n<=10000 then
            local count,dense=0,true
            for k in pairs(v) do
                if not uint(k,n) or k<1 then dense=false;break end
                count=count+1
            end
            if dense and count==n then
                local parts={"v",packUInt(n)}
                for i=1,n do parts[#parts+1]=encode(v[i],depth,dictionary,compact) end
                return table.concat(parts)
            end
        end
    end
    local parts, count = {}, 0
    for k, value in pairs(v) do
        count = count + 1
        parts[#parts + 1] = encode(k, depth, dictionary, compact)
        parts[#parts + 1] = encode(value, depth, dictionary, compact)
    end
    return "a" .. count .. ":" .. table.concat(parts)
end

local function decode(s)
    if s:sub(1,1)=="l" then s=A:ExpandWire(s:sub(2)) end
    local pos, nodes, dictionary = 1, 0, nil
    local function read(depth)
        nodes = nodes + 1
        assert(depth < 16 and nodes <= 50000, "Wire complexity exceeded")
        local kind = s:sub(pos, pos); pos = pos + 1
        if kind == "z" then return nil end
        if kind == "t" then return true end
        if kind == "f" then return false end
        if kind=="u" then
            local n;n,pos=readUInt(s,pos,4294967295);return n
        end
        if kind=="v" then
            local n;n,pos=readUInt(s,pos,10000)
            -- Account for implicit integer keys as well as decoded values,
            -- retaining the original decoder's complexity/depth limits.
            nodes=nodes+n;assert(nodes<=50000 and depth+1<16,"Wire complexity exceeded")
            local result={}
            for i=1,n do
                local v=read(depth+1);assert(v~=nil,"Invalid compact array")
                result[i]=v
            end
            return result
        end
        if kind=="q" then
            local mask,choice,revision,length
            mask,pos=readUInt(s,pos,63)
            choice,pos=readUInt(s,pos,1000000000)
            revision,length=1,0
            if math.floor(mask/16)%2==1 then revision,pos=readUInt(s,pos,1000000000) end
            if math.floor(mask/32)%2==1 then length,pos=readUInt(s,pos,100) end
            assert(choice>0 and revision>0 and pos+length-1<=#s and depth+1<16,"Invalid compact response")
            local row={choice=choice,revision=revision,note=s:sub(pos,pos+length-1)}
            pos=pos+length;nodes=nodes+6
            if mask%2==1 then row.equipmentStamp,pos=readUInt(s,pos,2147483646);nodes=nodes+2 end
            if math.floor(mask/2)%2==1 then row.equipmentAt,pos=readUInt(s,pos,4294967295);nodes=nodes+2 end
            if math.floor(mask/4)%2==1 then
                nodes=nodes+1;row.equipment=read(depth+1)
                assert(type(row.equipment)=="table","Invalid response equipment")
            end
            if math.floor(mask/8)%2==1 then
                local v=s:sub(pos,pos);assert(v=="t" or v=="f","Invalid auto-pass")
                row.autoPass=v=="t";pos=pos+1;nodes=nodes+2
            end
            assert(nodes<=50000,"Wire complexity exceeded")
            return row
        end
        assert(kind == "s" or kind == "n" or kind == "a" or kind == "r", "Invalid wire tag")
        local colon = s:find(":", pos, true)
        assert(colon and colon - pos <= 7, "Invalid length")
        local raw = s:sub(pos, colon - 1)
        assert(raw:match("^%d+$"), "Invalid length")
        local n = tonumber(raw)
        pos = colon + 1
        if kind == "r" then assert(dictionary and type(dictionary[n])=="string", "Invalid dictionary reference");return dictionary[n] end
        if kind == "a" then
            assert(n <= 10000, "Table too large")
            local result = {}
            for i = 1, n do
                local k = read(depth + 1)
                assert(type(k) == "string" or (type(k) == "number" and k == k), "Invalid table key")
                result[k] = read(depth + 1)
            end
            return result
        end
        assert(n <= #s - pos + 1, "Truncated string")
        local v = s:sub(pos, pos + n - 1); pos = pos + n
        if kind == "n" then
            v = tonumber(v)
            assert(v and v == v and v ~= math.huge and v ~= -math.huge, "Invalid number")
        end
        return v
    end
    if s:sub(1,1)=="d" then pos=2;dictionary=read(0);assert(type(dictionary)=="table" and #dictionary<=256,"Invalid dictionary") end
    local value = read(0)
    assert(pos == #s + 1, "Trailing data")
    if type(value)=="table" then
        if value.kind=="ack" and value.op=="responseBatch" and value.receiptRows~=nil then return unpackReceiptBatch(value) end
        if value.kind=="request" and value.responseData~=nil then return unpackResponseRequest(value) end
    end
    return value
end
A.Encode, A.Decode = encode, decode

function A:DictionaryWireEncode(packet,plain,compact)
    plain=plain or encode(packet,0,nil,compact)
    local counts={}
    local function count(v)
        if type(v)=="string" and #v>=8 then counts[v]=(counts[v] or 0)+1
        elseif type(v)=="table" then
            if compact and responseWireMask(v)~=nil then
                -- Only equipment uses normal wire strings inside a q row.
                if v.equipment then count(v.equipment) end
            else for k,value in pairs(v) do count(k);count(value) end end
        end
    end
    count(packet)
    local values={};for value,n in pairs(counts) do if n>1 then values[#values+1]=value end end
    table.sort(values,function(a,b) local sa,sb=counts[a]*#a,counts[b]*#b;if sa==sb then return a<b end;return sa>sb end)
    local lookup,list={},{}
    for i=1,math.min(256,#values) do list[i]=values[i];lookup[values[i]]=i end
    local packed="d"..encode(list)..encode(packet,0,lookup,compact)
    return #packed<#plain and packed or plain
end
function A:WireEncode(packet,release,raw)
    raw=raw or encode(packet)
    if PROTOCOL>=25 and packet.protocol==PROTOCOL then
        local envelope
        if packet.kind=="ack" and packet.op=="responseBatch" then envelope=packReceiptBatch(packet)
        elseif packet.kind=="request" then envelope=packResponseRequest(packet) end
        if envelope then
            local packed=encode(envelope)
            if #packed<#raw then packet,raw=envelope,packed end
        end
    end
    local compact
    if PROTOCOL>=25 and packet.protocol==PROTOCOL and #raw>=512 and (packet.kind=="stateDelta" or packet.kind=="lootDelta") then
        -- Keep unrelated loot timers, history and assignments on their
        -- existing path. A coalesced loot delta can contain response edits.
        local responses
        for _,edit in ipairs(packet.edits or {}) do
            local path=edit.path
            if type(path)=="table" and path[1]=="items" and path[3]=="responses" then responses=true;break end
        end
        if responses then
            local packed=encode(packet,0,nil,true)
            if #packed<#raw then raw,compact=packed,true end
        end
    end
    if #raw<=180 then return raw end -- one fragment even with maximum header
    local plain=self:DictionaryWireEncode(packet,raw,compact)
    if #plain>524288 then return plain end
    local compressed="l"..self:CompressWire(plain)
    local shortest=#compressed<#plain and compressed or plain
    -- The dictionary can disrupt repeated sequences in compact loot templates.
    -- Try native wire references directly on small releases, where it is cheap.
    if release and raw~=plain and #raw<=24576 then
        local alternate="l"..self:CompressWire(raw)
        if #alternate<#shortest then shortest=alternate end
    end
    return shortest
end
local function splitPayload(payload,snapshotPage)
    if #payload>524288 then return end
    serial=serial+1
    local id=tostring(A.Client:ServerTime()).."-"..bootNonce.."-"..serial..(snapshotPage and "-1" or "")
    -- The wire decoder accepts variable fragment sizes.
    -- Budget for the prefix, identifier and two four-digit counters.
    local chunkSize=math.max(180,255-#PREFIX-#id-11)
    local count=math.ceil(#payload/chunkSize)
    local parts={}
    for i=1,count do parts[i]=id..":"..i..":"..count..":"..payload:sub((i-1)*chunkSize+1,i*chunkSize) end
    return parts,#payload
end
-- Measure the original decoded shape without allocating another encoded
-- copy. Used only for full snapshots; ordinary deltas keep their fast path.
local function wireShape(value,depth)
    depth=(depth or 0)+1
    assert(depth<16,"Too deeply nested")
    local t=type(value)
    if t=="table" then
        local bytes,nodes,count=0,1,0
        for k,v in pairs(value) do
            local kb,kn=wireShape(k,depth);local vb,vn=wireShape(v,depth)
            bytes=bytes+kb+vb;nodes=nodes+kn+vn;count=count+1
        end
        return bytes+2+#tostring(count),nodes
    elseif t=="string" or t=="number" then
        local str=t=="string" and value or tostring(value)
        return #str+2+#tostring(#str),1
    else return 1,1 end
end

-- Only completed-history ledgers can be omitted on a same-host restart.
-- Live items, responses, pending deliveries, policy and membership always
-- come from the new authoritative session. Fingerprints include typed keys,
-- lengths, values and table boundaries, independent of pairs() ordering.
local resumeRoots={archiveJournal=true,retiredGUIDs=true,nativeReceipts=true,nativeReceiptContexts=true}
-- Bound additional synchronous work on reload (including failed attempts).
-- Larger roots are sent ordinarily rather than hashed without a CPU ceiling.
local RESUME_HASH_BYTES,RESUME_HASH_NODES=524288,30000
local function ledgerFingerprint(root,maxBytes,maxNodes)
    if type(root)~="table" then return nil,0,0 end
    local a,b,bytes,nodes=1,1,0,0
    local function feed(str)
        bytes=bytes+#str
        assert(bytes<=maxBytes,"Resume ledger exceeds limit")
        for i=1,#str do
            local c=str:byte(i)
            a=(a*131+c)%2147483647
            b=(b*257+c)%2147483629
        end
    end
    local function walk(value,depth)
        nodes=nodes+1
        assert(depth<16 and nodes<=maxNodes,"Resume ledger complexity")
        local t=type(value)
        if t=="table" then
            local keys={}
            for k in pairs(value) do
                local kt=type(k)
                assert(kt=="string" or kt=="number" or kt=="boolean","Invalid ledger key")
                keys[#keys+1]=k
                assert(#keys<=(maxNodes-nodes)/2,"Resume ledger complexity")
            end
            table.sort(keys,function(x,y)
                local xt,yt=type(x),type(y)
                if xt~=yt then return xt<yt end
                if xt=="boolean" then return x==false and y==true end
                return x<y
            end)
            feed("a"..#keys..":")
            for _,k in ipairs(keys) do walk(k,depth+1);walk(value[k],depth+1) end
        elseif t=="boolean" then feed(value and "t" or "f")
        elseif t=="number" or t=="string" then
            local str=t=="number" and string.format("%.17g",value) or value
            feed((t=="number" and "n" or "s")..#str..":");feed(str)
        else error("Invalid ledger value") end
    end
    local ok=pcall(walk,root,1)
    if ok then return string.format("%d:%d:%d:%d",a,b,bytes,nodes),bytes,nodes end
    return nil,bytes,nodes
end

local function compactResumeView(state,rev)
    if type(state.recoveredFrom)~="string" or type(state.historyID)~="string" then return end
    local slim,proof,omitted={},{},0
    local remainingBytes,remainingNodes=RESUME_HASH_BYTES,RESUME_HASH_NODES
    for k,v in pairs(state) do slim[k]=v end
    -- Stable order; prioritise the usually largest completed ledgers.
    for _,k in ipairs({"archiveJournal","nativeReceipts","retiredGUIDs","nativeReceiptContexts"}) do
        local v=state[k]
        if remainingBytes>0 and remainingNodes>0 and type(v)=="table" and next(v) then
            local fingerprint,bytes,nodes=ledgerFingerprint(v,remainingBytes,remainingNodes)
            remainingBytes,remainingNodes=remainingBytes-bytes,remainingNodes-nodes
            if fingerprint then proof[k]=fingerprint;omitted=omitted+bytes;slim[k]=nil end
        end
    end
    -- Small raids don't need a cache handshake. A compact view must fit a
    -- single bounded decoder; otherwise use the existing paged full view.
    if omitted<16384 then return end
    local packet={kind="resumeView",protocol=PROTOCOL,full=true,rev=rev,state=slim,reuseHistory=proof}
    local bytes,nodes=wireShape(packet)
    if bytes<=524288 and nodes<=49000 then return packet,omitted end
end

-- Only use pages for full public/recovery state that cannot safely fit a
-- single decoder. Each page is an ordinary bounded message. All fragments
-- remain one logical send batch so later public deltas cannot overtake it.
local function pagedSnapshot(packet,bytes)
    local state=packet.state
    if bytes>SNAPSHOT_TOTAL then return end
    local pages,partial,used={}, {},0
    local function flush()
        if next(partial) then pages[#pages+1]=partial;partial={};used=0 end
    end
    local function reserve(size)
        if used>0 and used+size>SNAPSHOT_PAGE-1024 then flush() end
        used=used+size
    end
    for field,value in pairs(state) do
        if type(field)~="string" then return end
        local overhead=wireShape(field)+12
        if type(value)=="table" and next(value) then
            for k,v in pairs(value) do
                local size=wireShape(k)+wireShape(v)+overhead
                if size>2*SNAPSHOT_PAGE-1024 then return end
                reserve(size)
                partial[field]=partial[field] or {};partial[field][k]=v
            end
        else
            reserve(overhead+wireShape(value));partial[field]=value
        end
    end
    flush()
    if #pages<1 or #pages>SNAPSHOT_MAX_PAGES then return end
    snapshotSerial=snapshotSerial+1
    local id=bootNonce..":"..snapshotSerial
    local plan,total,estimate={pages={},next=1,count=#pages},0,0
    for index,section in ipairs(pages) do
        local page={kind="snapshotPage",protocol=packet.protocol,snapshotKind=packet.kind,
            sid=state.id,rev=packet.rev,token=packet.token,snapshotID=id,index=index,count=#pages,state=section}
        local size,nodes=wireShape(page)
        if size>2*SNAPSHOT_PAGE or nodes>49000 or total+size>2097152 then return end
        local fragments=math.ceil(size/180)
        plan.pages[index]={packet=page,bytes=size,estimate=fragments}
        total=total+size;estimate=estimate+fragments
    end
    A.networkMetrics=A.networkMetrics or {}
    local m=A.networkMetrics
    m.pagedSnapshots=(m.pagedSnapshots or 0)+1;m.snapshotPages=(m.snapshotPages or 0)+#pages
    plan.estimate=estimate
    return {},total,plan
end
local function chunks(packet,release,raw)
    if type(packet.state)=="table" and ((packet.kind=="view" and packet.full and not packet.slim) or packet.kind=="recoveryState") then
        -- Count the real nodes as well as bytes. A highly compressible table
        -- can exceed the decoder's complexity limit even when its wire size
        -- looks small. Leave headroom for the dictionary itself.
        local bytes,nodes=wireShape(packet)
        if bytes>524288 or nodes>49000 then return pagedSnapshot(packet,bytes) end
    end
    return splitPayload(A:WireEncode(packet,release,raw))
end

-- Response batches and oversized snapshot pages opt into lazy compression.
-- Reserve the exact raw ceiling, then encode one page only when needed.
-- A long recovery transfer must not compress the entire raid on one frame.
local function materialize(batch)
    local plan=batch.pagePlan
    if plan and batch.index>#batch.parts then
        local entry=plan.pages[plan.next]
        if not entry then return false end
        local ok,raw=pcall(encode,entry.packet)
        if not ok or #raw>entry.bytes then return false end
        local good,payload=pcall(A.WireEncode,A,entry.packet,false,raw)
        if not good or #payload>#raw then payload=raw end
        local parts,size=splitPayload(payload,true)
        if not parts then return false end
        for _,part in ipairs(parts) do batch.parts[#batch.parts+1]=part end
        batch.bytes=batch.bytes-entry.bytes+size
        batch.fragmentEstimate=batch.fragmentEstimate-entry.estimate+#parts
        plan.pages[plan.next]=nil;plan.next=plan.next+1
        A.networkMetrics=A.networkMetrics or {}
        local m=A.networkMetrics;m.snapshotPagesEncoded=(m.snapshotPagesEncoded or 0)+1
        if batch.releaseQueuedAt then m.lastReleaseFragments,m.lastReleaseBytes=batch.fragmentEstimate,batch.bytes end
        if batch.recoveryTrack then batch.recoveryTrack.total=batch.fragmentEstimate end
        if plan.next>plan.count then batch.pagePlan,batch.fragmentEstimate=nil,nil end
        return true
    end
    if not batch.deferredPacket then return true end
    local ok,parts,size=pcall(chunks,batch.deferredPacket,false,batch.deferredRaw)
    if not ok or not parts then
        -- The raw packet was validated against the ceiling at admission.
        -- If optional compression fails, send that exact immutable payload
        -- rather than dropping it or allowing later revisions to overtake it.
        parts,size=splitPayload(batch.deferredRaw)
        A.networkMetrics=A.networkMetrics or {}
        A.networkMetrics.lazyEncodeFallbacks=(A.networkMetrics.lazyEncodeFallbacks or 0)+1
    end
    if not parts then return false end
    batch.parts,batch.bytes=parts,size
    batch.deferredPacket,batch.deferredRaw,batch.fragmentEstimate=nil,nil,nil
    A.networkMetrics=A.networkMetrics or {}
    A.networkMetrics.materializedResponses=(A.networkMetrics.materializedResponses or 0)+1
    return true
end

function A:NetworkMessagePriority(packet,options)
    -- Recovery control traffic must not wait behind a raid-wide data transfer.
    local kind=packet.kind
    if kind=="recoveryProbe" or kind=="recoveryOffer" or kind=="recoveryFetch"
        or kind=="recoveryLocate" or kind=="recoveryHost" then return -2 end
    if kind=="recoveryState" then return -1 end
    local op=packet.kind=="request" and packet.data and packet.data.op
    if op=="equipmentSnapshot" then return 3 end
    if op=="lootReport" then return options and options.urgentLoot and 1.5 or 2.5 end
    if op=="tradeActivity" then return 2.5 end
    if packet.kind=="sync" then return 2 end
    if op=="tradeReceipt" then return .5 end
    if packet.kind=="request" and packet.data and (packet.data.op=="respond" or packet.data.op=="queueLoot" or packet.data.op=="responsePopupReady" or packet.data.op=="setVote" or packet.data.op=="reopenPending") then return 0 end
    if packet.kind=="ack" and (packet.op=="respond" or packet.op=="responseBatch") then return 0 end
    if options and options.release then return .25 end
    if options and options.liveResponse then return .75 end
    if options and options.liveVoteView then return 1 end
    return (packet.kind=="request" or packet.kind=="error" or packet.kind=="ack" or packet.kind=="sync" or packet.kind=="syncCurrent") and 1
        or ((packet.kind=="stateDelta" or packet.kind=="lootDelta" or packet.kind=="view" or packet.kind=="privateVoting" or packet.kind=="privateVotingBatch") and 2 or 3)
end

function A:RecoveryStatePending(target,sid,rev,token)
    local stamp=self.Encode({sid,rev,token})
    for _,batch in ipairs(queue) do if batch.target==target and batch.recoveryStamp==stamp then return true end end
    return false
end

function A:Send(packet,target,options)
    if self:IsSoloTest() or not self.Client:InGroup() then return false end
    if target and self:WhisperTargetUnavailable(target) then return false end
    if not self.Client:InRaid() and self.state and not self.groupTest and packet.kind~="historySync" and packet.kind~="raidAssignments" and packet.kind~="raidAssignments2" and packet.kind~="raidAssignments3" and packet.kind~="raidAssignments4" and packet.kind~="raidAssignments5" and packet.kind~="raidAssignments6" and packet.kind~="raidAssignments10" and packet.kind~="raidAssignments11" then return false end
    packet.protocol=PROTOCOL
    options=options or {}
    local priority=self:NetworkMessagePriority(packet,options)
    local publicView=packet.kind=="view" or packet.kind=="resumeView"
    local key=options.key or ((packet.kind=="privateVoting" and ("private:"..target..":"..packet.data.item))
        or (publicView and packet.full and ("snapshot:"..tostring(target))))
    local data=packet.kind=="request" and packet.data
    if data and (data.op=="tradeReceipt" or data.op=="corpseNativeReceipt") and type(data.token)=="string" then
        -- The same immutable receipt is retried until authoritative acknowledgement.
        -- Never put another copy behind an unsent or partially sent request.
        local stamp=self.Encode({data.sid,data.op,data.token,data.guid or false,target or false})
        for _,batch in ipairs(queue) do if batch.deliveryStamp==stamp then return true end end
        options.deliveryStamp=stamp
    end
    local previous
    local recoveryStamp=packet.kind=="recoveryState" and self.Encode({packet.sid,packet.rev,packet.token})
    if recoveryStamp then
        for _,batch in ipairs(queue) do
            if batch.target==target and batch.recoveryStamp==recoveryStamp then return true end
        end
    end
    -- Repeated recovery requests for the same assignment ticket and exact
    -- board revision must not start another multi-fragment copy mid-send.
    local assignmentStamp=packet.kind=="raidAssignments11" and packet.op=="state" and packet.data and
        self.Encode({packet.group,packet.ticket,packet.data.epoch,packet.data.revision})
    if assignmentStamp then
        for _,batch in ipairs(queue) do
            if batch.target==target and batch.assignmentStamp==assignmentStamp then
                self.networkMetrics=self.networkMetrics or {}
                self.networkMetrics.assignmentDuplicates=(self.networkMetrics.assignmentDuplicates or 0)+1
                return true
            end
        end
    end
    -- A partially sent snapshot must finish; equal-revision sync requests do
    -- not need another copy behind it. Private packets are handled separately.
    if key and publicView and packet.full then
        for _,batch in ipairs(queue) do
            if batch.key==key and batch.kind=="view" and batch.rev==packet.rev
                and (packet.kind=="resumeView" or not batch.resumeCompact)
                and batch.sid==(packet.state and packet.state.id or false) then
                if options.liveResponse then
                    for _,pending in ipairs(queue) do
                        if pending.target==target and pending.sid==batch.sid and (pending.kind=="view" or pending.kind=="stateDelta" or pending.kind=="lootDelta") then
                            pending.priority=math.min(pending.priority,priority)
                        end
                    end
                end
                return true
            end
        end
    end
    if key then for _,batch in ipairs(queue) do if batch.key==key and batch.index==1 then previous=batch;break end end end
    -- A batch for a different subset of items must not overwrite private
    -- views that were waiting for the same councillor.
    if previous and packet.kind=="privateVotingBatch" and previous.privateValues then
        local merged={};local sid=packet.data[1] and packet.data[1].sid
        for _,v in ipairs(previous.privateValues) do if v.sid==sid then merged[v.item]=v end end
        for _,v in ipairs(packet.data) do merged[v.item]=v end
        packet.data={};for _,v in pairs(merged) do packet.data[#packet.data+1]=v end
        table.sort(packet.data,function(a,b) return a.item<b.item end)
        -- Archived items cannot accumulate indefinitely in a pending batch.
        if #packet.data>40 then
            for i=#packet.data,1,-1 do if not self:ItemByID(packet.data[i].item) then table.remove(packet.data,i) end end
        end
    end
    -- A response delta cannot overtake its public revision/baseline chain,
    -- including a snapshot needed by a joining player. Preserve their FIFO
    -- order while letting this chain pass unrelated background/private data.
    if options.liveResponse then
        local responseSID=packet.sid or (packet.state and packet.state.id)
        for _,batch in ipairs(queue) do
            if batch.target==target and batch.sid==responseSID and (batch.kind=="view" or batch.kind=="stateDelta" or batch.kind=="lootDelta") then
                batch.priority=math.min(batch.priority,priority)
            end
        end
    end
    local standalone,ownedEdits
    if options.release and previous and previous.rev==packet.baseRev and options.baseState and options.nextState then
        if not materialize(previous) then return false end
        if packet.edits==nil then packet.edits=self:StateChanges(options.baseState,options.nextState) end
        standalone=self.Copy(packet)
        standalone.edits,standalone.templates,standalone.releases=self:CompactStateChanges(standalone.edits,options.baseState)
    end
    if previous and options.nextState and previous.baseState then
        packet.baseRev=previous.baseRev
        packet.edits=self:StateChanges(previous.baseState,options.nextState);ownedEdits=true
    elseif packet.edits==nil and options.baseState and options.nextState then
        -- Generate the delta against the actual queued baseline only once.
        packet.edits=self:StateChanges(options.baseState,options.nextState);ownedEdits=true
    end
    if packet.edits and options.baseState then
        packet.edits,packet.templates,packet.releases=self:CompactStateChanges(packet.edits,previous and previous.baseState or options.baseState,ownedEdits)
    end
    local bytes=0;for _,batch in ipairs(queue) do bytes=bytes+batch.bytes end
    local release=options.release or previous and previous.releaseQueuedAt~=nil
    local parts,size,deferredPacket,deferredRaw,pagePlan
    if options.deferResponseEncoding and not release and not standalone and not target
        and (packet.kind=="stateDelta" or packet.kind=="ack" and packet.op=="responseBatch") then
        local raw=encode(packet)
        -- Only reserve a deferred payload when it fits even without compression.
        -- Otherwise use the existing synchronously compressed admission path.
        if #raw>180 and #raw<=524288 and bytes-(previous and previous.bytes or 0)+#raw<=2097152 then
            deferredPacket,deferredRaw,size=packet,raw,#raw
        else
            parts,size=chunks(packet,false,raw)
        end
    else
        parts,size,pagePlan=chunks(packet,release)
    end
    local prerequisite
    if standalone then
        local releaseParts,releaseSize=chunks(standalone,true)
        -- An unsent loot update can give recipients the GUIDs and links that
        -- make the subsequent response release small. Keep both revisions if
        -- that costs fewer fragments than inlining the items in a merged delta.
        if releaseParts and bytes+releaseSize<=2097152 and
            (not parts or #previous.parts+#releaseParts<#parts) then
            prerequisite=previous
            packet,parts,size,previous=standalone,releaseParts,releaseSize,nil
        end
    end
    if not parts and not deferredPacket then self:Print("Sync exceeds the size limit. Start a new session.");return false end
    -- A conservative reservation must not reject an important message when
    -- its actual compressed size would fit. Resolve older deferred batches
    -- only at the real queue pressure boundary, never on the common path.
    if bytes-(previous and previous.bytes or 0)+size>2097152 then
        for _,pending in ipairs(queue) do
            if pending~=previous and pending.deferredPacket then
                local reserved=pending.bytes
                if materialize(pending) then bytes=bytes-reserved+pending.bytes end
                if bytes-(previous and previous.bytes or 0)+size<=2097152 then break end
            end
        end
    end
    if bytes-(previous and previous.bytes or 0)+size>2097152 then
        self.networkMetrics=self.networkMetrics or {};self.networkMetrics.overflows=(self.networkMetrics.overflows or 0)+1
        self:Print("Network queue is full. This action was not queued; wait and use Settings > Session > Recovery & Sync > Resynchronise.");return false
    end
    if prerequisite then prerequisite.key=nil end
    local batch=previous or {created=A.Client:Uptime()}
    if options.release then batch.releaseQueuedAt=A.Client:Uptime() end
    if batch.releaseQueuedAt then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.lastReleaseFragments,self.networkMetrics.lastReleaseBytes=pagePlan and pagePlan.estimate or #parts,size
        if options.release then
            self.networkMetrics.lastReleasePrerequisite=prerequisite and #prerequisite.parts or 0
            self.networkMetrics.lastReleaseSentAfter=nil
        end
    end
    -- Coalescing a later timer/background change must not demote live data.
    priority=previous and math.min(previous.priority,priority) or priority
    local replacedDeferred=batch.deferredPacket~=nil
    batch.parts,batch.bytes,batch.index,batch.target,batch.priority,batch.key=parts,size,1,target,priority,key
    batch.deferredPacket,batch.deferredRaw=deferredPacket,deferredRaw
    batch.pagePlan=pagePlan
    batch.snapshotCatchup=target and packet.kind=="view" and packet.full and type(packet.state)=="table"
        and {state=packet.state,rev=packet.rev} or nil
    batch.fragmentEstimate=pagePlan and pagePlan.estimate or (deferredPacket and math.ceil(size/180) or nil)
    batch.baseState=batch.baseState or options.baseState
    batch.baseRev=batch.baseRev or packet.baseRev
    batch.resumeFallback=options.resumeFallback==true
    batch.resumeCompact=packet.kind=="resumeView"
    batch.kind,batch.op=publicView and "view" or packet.kind,(packet.data and packet.data.op) or (packet.kind=="historySync" and packet.op)
    batch.requestSID=packet.kind=="request" and packet.data and packet.data.sid or nil
    -- Loot-report sequence numbers are strictly ordered by the host. A new
    -- pickup can promote earlier status reports, but must never overtake them.
    if batch.op=="lootReport" and batch.requestSID then
        for _,pending in ipairs(queue) do
            if pending.op=="lootReport" and pending.requestSID==batch.requestSID and pending.target==target then
                if options.urgentLoot then pending.priority=math.min(pending.priority,priority) end
                batch.priority=math.max(batch.priority,pending.priority)
            end
        end
    end
    batch.historyToken=packet.kind=="historySync" and packet.token or nil
    batch.assignmentStamp=assignmentStamp
    batch.recoveryStamp=recoveryStamp
    batch.deliveryStamp=options.deliveryStamp
    if options.recoveryTrack then
        batch.recoveryTrack=options.recoveryTrack
        batch.recoveryTrack.progressAt=self.Client:Uptime()
        batch.recoveryTrack.total=batch.fragmentEstimate or #parts
        batch.recoveryTrack.sent=0
    end
    batch.privateValues=packet.kind=="privateVotingBatch" and self.Copy(packet.data) or nil
    batch.responseRequest=packet.data and packet.data.responseRequest
    local pendingResponse=batch.op=="respond" and self.pendingPersonalResponses and self.pendingPersonalResponses[packet.data.item]
    batch.personalResponseItem=pendingResponse and pendingResponse.request==batch.responseRequest
        and pendingResponse.sid==batch.requestSID and packet.data.item or nil
    batch.voteRequest=packet.data and packet.data.voteRequest
    batch.rev,batch.sid=packet.rev,packet.sid or (packet.state and packet.state.id or false)
    local publicState=not target and (options.nextState or publicView and packet.state)
    batch.popupRounds=publicState and publicState.responsePopups or nil
    if not previous then queue[#queue+1]=batch end
    self.networkMetrics=self.networkMetrics or {}
    local metrics=self.networkMetrics
    if previous then metrics.coalescedBatches=(metrics.coalescedBatches or 0)+1 end
    if deferredPacket then metrics.deferredResponseEncodes=(metrics.deferredResponseEncodes or 0)+1 end
    if replacedDeferred then metrics.supersededResponseEncodes=(metrics.supersededResponseEncodes or 0)+1 end
    if batch.releaseQueuedAt then self.lastReleaseBatch=batch end
    return true
end

-- Local transport receipt, never included in a packet. A recovery phase
-- can distinguish a queued request from one accepted by the client API.
function A:RecoverySendStatus(track)
    if not track then return "lost" end
    if track.sentAt then return "sent" end
    for _,batch in ipairs(queue) do if batch.recoveryTrack==track then return "queued" end end
    return "lost"
end

function A:CancelRecoveryTransport(track)
    if not track then return end
    for i=#queue,1,-1 do if queue[i].recoveryTrack==track then table.remove(queue,i) end end
end

function A:CancelHistorySyncTransport(token)
    for i=#queue,1,-1 do if queue[i].historyToken==token then table.remove(queue,i) end end
end

function A:ServiceCorpseActions()
    if not self.corpseScanSoon then return end
    self.corpseScanSoon=nil
    if self.recoveryPending then return end
    -- Called by the update loop, never recursively from an event or reducer.
    -- Repeated events coalesce; the normal one-second tick remains a fallback.
    self:TickLootConfiguration()
end

function A:NetworkQueueStats()
    local count,oldest,bytes=0,0,0
    local deferred=0;local now=A.Client:Uptime()
    for _,batch in ipairs(queue) do
        count=count+(batch.fragmentEstimate or #batch.parts)-batch.index+1
        oldest=math.max(oldest,now-batch.created);bytes=bytes+batch.bytes
        if batch.deferredPacket or batch.pagePlan then deferred=deferred+1 end
    end
    self.networkMetrics=self.networkMetrics or {}
    local m=self.networkMetrics
    m.sendInterval,m.refillRate,m.deferredQueueBatches=sendInterval,refillRate,deferred
    m.maxFragments=math.max(m.maxFragments or 0,count);m.maxAge=math.max(m.maxAge or 0,oldest);m.maxBytes=math.max(m.maxBytes or 0,bytes)
    return count,oldest,bytes
end

function A:PersonalResponseQueued(request,sid)
    for _,batch in ipairs(queue) do
        if batch.op=="respond" and batch.responseRequest==request and batch.requestSID==sid then return true end
    end
    return false
end

function A:ReceivingHostTransfer()
    local now=self.Client:Uptime()
    for _,batch in pairs(incoming) do
        if batch.sender==self.leader and now-batch.time<=5 then return true end
    end
    for _,assembly in pairs(snapshotIncoming[self.leader] or {}) do
        if now-math.max(assembly.at,assembly.transportAt or 0)<=15 then return true end
    end
    return false
end

function A:PumpSender()
    if self.responseWorldLoading then return end
    self:FlushResponseBatch(false)
    if #queue==0 and not next(whisperAttempts) and not next(unreachableWhisperTargets) then return end
    if self:IsSoloTest() or not self.Client:InGroup() then
        queue={}
        if next(whisperAttempts) or next(unreachableWhisperTargets) then
            whisperAttempts, unreachableWhisperTargets = {}, {}
        end
        return
    end
    if #queue==0 then return end
    -- SoftRes synchronisation is addon data only. Let it reach the client API
    -- during combat; its existing lockdown/throttle result handling retries
    -- safely if the client refuses a send. Council responses keep their guard.
    local combat=A.Client:Combat()
    if combat then
        for i=#queue,1,-1 do if queue[i].op=="respond" then
            self:ClearPendingPersonalResponse(queue[i].responseRequest)
            table.remove(queue,i);self:Print("Response not sent: communications are paused in combat. Ask the master looter to reopen responses after combat.")
        end end
    end
    -- A queued background request for a previous transport ID cannot update
    -- the current session. Discard it rather than burn bandwidth on rejection.
    for i=#queue,1,-1 do
        local b=queue[i]
        if b.personalResponseItem then
            local pending=self.pendingPersonalResponses and self.pendingPersonalResponses[b.personalResponseItem]
            local item=self.state and self:ItemByID(b.personalResponseItem)
            if not pending or not item or b.requestSID~=self.state.id or pending.sid~=b.requestSID
                or pending.request~=b.responseRequest or pending.round~=item.responseRound or item.status~="open" then
                table.remove(queue,i)
            end
        elseif (b.op=="lootReport" or b.op=="equipmentSnapshot" or b.op=="tradeActivity" or b.op=="tradeReceipt" or b.op=="corpseNativeReceipt") and b.requestSID
            and (not self.state or b.requestSID~=self.state.id) then table.remove(queue,i) end
    end
    local now=A.Client:Uptime()
    if tokenTime then sendTokens=math.min(8,sendTokens+math.max(0,now-tokenTime)*refillRate) end
    tokenTime=now
    if now+0.000001<nextSendAt or sendTokens+0.000001<1 then return end
    local selected
    for i,batch in ipairs(queue) do
        local softRes=batch.kind=="nrt-sr-experiment-7" or batch.kind=="nrt-sr-group-test-2"
        if (not combat or softRes) and (not batch.retryAt or A.Client:Uptime()>=batch.retryAt)
            and (not selected or batch.priority<queue[selected].priority) then selected=i end
    end
    if not selected then return end
    local batch=queue[selected]
    -- Reserve a small share of the existing burst for player-facing actions.
    -- Routine traffic still drains at the same sustainable refill rate.
    if batch.priority>=2 and sendTokens<4 then return end
    self:NetworkQueueStats()
    if batch.target and self:WhisperTargetUnavailable(batch.target) then
        local redraw,failedResponse = false,false
        for i = #queue, 1, -1 do
            local pending = queue[i]
            if pending.target == batch.target then
                table.remove(queue, i)
                if pending.responseRequest then
                    self:ClearPendingPersonalResponse(pending.responseRequest)
                    if pending.personalResponseItem then failedResponse=true end
                end
                if pending.voteRequest and self:FailCouncilVote(pending.voteRequest) then redraw = true end
            end
        end
        if failedResponse then self:Print("The loot host is unavailable. Your response was not confirmed; respond again when the host returns.") end
        if redraw and self.Render then self:Render() end
        return
    end
    if not materialize(batch) then
        -- Keep the logical batch and do not advance its revision chain.
        -- No admitted response exceeds the raw limit, so this is a safety net.
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.lazyEncodeFailures=(self.networkMetrics.lazyEncodeFailures or 0)+1
        return
    end
    if batch.target then whisperAttempts[whisperKey(batch.target)] = now end
    local ok,first,second=self.Client:Call("C_ChatInfo.SendAddonMessage",PREFIX,batch.parts[batch.index],batch.target and "WHISPER" or (self.Client:InRaid() and "RAID" or "PARTY"),batch.target)
    local result=second~=nil and second or first
    self.networkMetrics=self.networkMetrics or {}
    self.networkMetrics.lastResult=type(result)=="number" and result or (result==true and "true" or result==false and "false" or "nil")
    local codes=Enum and Enum.SendAddonMessageResult
    local success=ok and result~=false and (result==nil or result==true or result==(codes and codes.Success or 0))
    if success then
        sendTokens=math.max(0,sendTokens-1);cleanSends=cleanSends+1
        local sent=self.networkMetrics.sentFragmentsByKind or {};self.networkMetrics.sentFragmentsByKind=sent
        local label=batch.kind=="request" and ("request:"..tostring(batch.op)) or batch.kind
        sent[label]=(sent[label] or 0)+1
        throttleStreak=0
        -- Keep the sustainable allowance conservative. Burst tokens are
        -- separate; successful sends do not imply ten new tokens per second.
        if cleanSends>=4 and now-throttleAt>=10 and now-lastRateProbe>=10 then
            refillRate=math.min(1,refillRate+0.25);lastRateProbe=now;cleanSends=0
            sendInterval=0.10
        end
        nextSendAt=A.Client:Uptime()+sendInterval
        batch.index=batch.index+1;batch.retries=0
        if batch.recoveryTrack then
            local track=batch.recoveryTrack
            track.progressAt=now;track.sent=batch.index-1
            if not batch.pagePlan and batch.index>#batch.parts then track.sentAt=now end
        end
        if not batch.pagePlan and batch.index>#batch.parts then
            if batch.snapshotCatchup then
                -- Remember the precise baseline a late joiner just received,
                -- without retaining an unbounded number of old raid copies.
                local count,oldest,oldAt=0,nil,math.huge
                for name,row in pairs(snapshotCatchups) do
                    if now-row.at>600 or not self.roster[name] or row.state.id~=batch.sid then snapshotCatchups[name]=nil
                    elseif name~=batch.target then count=count+1;if row.at<oldAt then oldest,oldAt=name,row.at end end
                end
                if count>=4 then snapshotCatchups[oldest]=nil end
                batch.snapshotCatchup.at=now;snapshotCatchups[batch.target]=batch.snapshotCatchup
            end
            if batch.personalResponseItem and self.MarkPersonalResponseSent then
                self:MarkPersonalResponseSent(batch.personalResponseItem,batch.responseRequest,batch.requestSID)
            end
            if batch.popupRounds then self:NoteResponsePopupSent(batch.sid,batch.popupRounds) end
            if self.lastReleaseBatch==batch then
                self.networkMetrics.lastReleaseSentAfter=now-batch.releaseQueuedAt
                self.lastReleaseBatch=nil
            end
            if batch.kind=="historySync" and batch.op=="hello" and self.historySync and self.historySync.token==batch.historyToken then
                self.historySync.helloSent=true;self.historySync.started=now
            end
            table.remove(queue,selected)
        end
    else
        self.networkMetrics.sendFailures=(self.networkMetrics.sendFailures or 0)+1
        local prefixThrottle=result==(codes and codes.AddonMessageThrottle or 3)
        local channelThrottle=result==(codes and codes.ChannelThrottle or 8)
        local lockdown=result==(codes and codes.AddOnMessageLockdown or 11)
        if ok and (prefixThrottle or channelThrottle or lockdown) then
            cleanSends=0;throttleAt=now
            sendInterval=0.10
            throttleStreak=math.min(4,throttleStreak+1)
            if lockdown then
                -- A client lockdown is not evidence that our throughput was
                -- excessive. Pause and retry without cutting the refill rate.
                self.networkMetrics.lockdownEvents=(self.networkMetrics.lockdownEvents or 0)+1
                nextSendAt=now+math.min(4,2^(throttleStreak))
            else
                sendTokens=0
                refillRate=math.max(0.25,refillRate/2);lastRateProbe=now
                nextSendAt=now+math.max(1/refillRate,math.min(4,0.5*2^(throttleStreak-1)))
            end
            self.networkMetrics.throttleEvents=(self.networkMetrics.throttleEvents or 0)+1
            self.networkMetrics.lastThrottleResult,self.networkMetrics.lastThrottleAt=result,now
            return -- Never count temporary throttling towards permanent drop.
        end
        nextSendAt=A.Client:Uptime()+sendInterval
        batch.retries=(batch.retries or 0)+1
        if batch.retries>=20 then
            self:ClearPendingPersonalResponse(batch.responseRequest)
            if self:FailCouncilVote(batch.voteRequest) and self.Render then self:Render() end
            table.remove(queue,selected)
            self:Print("A network message failed. Check the raid connection and use Settings > Session > Recovery & Sync > Resynchronise.")
        end
    end
end

function A:RequestSync(periodic)
    -- A previous host's cache miss must not suppress a later takeover or
    -- keep probing an offline host indefinitely.
    if self.resumeFullWanted and (self.resumeFullLeader~=self.leader or self:RecoveryOnline(self.leader)==false
        or A.Client:Uptime()-(self.resumeFullAt or 0)>600) then
        self.resumeFullWanted,self.resumeFullLeader,self.resumeFullAt=nil,nil,nil
    end
    if self.RetryRecovery and self:RetryRecovery() then return end
    if not self.resumeFullWanted and self.LocateRecoveryHost then self:LocateRecoveryHost() end
    if self:IsSoloTest() or self:IsLeader() or not self.leader or self.responseWorldLoading then return end
    if self.lastSync and A.Client:Uptime() - self.lastSync < 10 then return end
    local now=A.Client:Uptime()
    -- Do not ask for a new full state while an ordinary multipart update is
    -- actively arriving. Explicit requests after a detected revision gap
    -- still bypass this guard; silence resumes normal periodic recovery.
    if periodic then
        for _,batch in pairs(incoming) do
            if batch.sender==self.leader and now-batch.time<=5 then
                self.networkMetrics=self.networkMetrics or {}
                self.networkMetrics.activeSyncSkips=(self.networkMetrics.activeSyncSkips or 0)+1
                return
            end
        end
    end
    for _,assembly in pairs(snapshotIncoming[self.leader] or {}) do
        -- Keep the partial assembly, but don't suppress recovery for five
        -- minutes after all page/fragment progress stops.
        if assembly.kind=="view" and now-math.max(assembly.at,assembly.transportAt or 0)<=15 then return end
    end
    local cached
    -- Try the saved revision once. An older host or an interrupted reply
    -- falls back to the normal full snapshot on the next sync.
    if not self.resumeFullWanted and not self.state and not self.resumeAttempted and self.LoadPeerResumeCache then
        cached=self:LoadPeerResumeCache()
    end
    local base=self.state or (cached and cached.state)
    local needPrivate = {}
    -- For a cold cache ask for private voting separately in a later probe;
    -- the host sends all authorised private views after a cache handshake.
    if self.state and (self:IsCouncil() or self:IsMaster()) then
        for _, item in ipairs(self.state.items) do
            local v = self.privateVoting and self.privateVoting[item.id]
            if item.voting ~= "idle" and (not v or v.sid ~= self.state.id or v.round ~= item.round or v.ballotVersion ~= item.ballotVersion) then needPrivate[item.id] = true end
        end
    end
    local token=cached and (bootNonce..":"..tostring(now))
    local sent=self:Send({kind="sync",rev=cached and cached.rev or (self.state and self.rev or 0),sid=base and base.id,
        needPrivate=needPrivate,catchup=true,resumeToken=token,resumeFull=self.resumeFullWanted},self.leader)
    if sent then
        self.lastSync=now
        self.resumeCache,self.resumeToken=cached,token
        if cached then self.resumeAttempted=true end
    end
end

function A:RememberPublicBaseline(state,rev)
    local recent=self.recentBaselines or {}
    if not state or not self.publicBaseline or self.publicBaseline.id~=state.id then recent={} end
    if state and self.publicBaseline and self.publicBaseline.id==state.id and self.publicBaselineRev~=rev then
        recent[#recent+1]={state=self.publicBaseline,rev=self.publicBaselineRev}
        if #recent>4 then table.remove(recent,1) end
    end
    self.recentBaselines=recent
    self.publicBaseline,self.publicBaselineRev=state,rev
end

function A:SendCatchup(sender,packet)
    self:FlushResponseBatch(true)
    local current=self.publicBaseline
    if not self.state or not current or current.id~=self.state.id or self.publicBaselineRev~=self.rev
        or packet.sid~=current.id or packet.catchup~=true or type(packet.rev)~="number" then return false end
    local token=packet.resumeToken
    if token~=nil and (type(token)~="string" or #token>80) then return false end
    if packet.rev==self.rev and token then
        return self:Send({kind="syncCurrent",sid=current.id,rev=self.rev,resumeToken=token},sender,{key="resume:"..sender})
    end
    local baselines={}
    local targeted=snapshotCatchups[sender]
    if targeted and self.Client:Uptime()-targeted.at<=600 then baselines[#baselines+1]=targeted end
    for _,prior in ipairs(self.recentBaselines or {}) do baselines[#baselines+1]=prior end
    for _,prior in ipairs(baselines) do
        if prior.rev==packet.rev and prior.state.id==current.id then
            local edits,templates,releases=self:CompactStateChanges(self:StateChanges(prior.state,current),prior.state)
            local delta={kind="stateDelta",sid=current.id,baseRev=prior.rev,rev=self.rev,edits=edits,
                templates=templates,releases=releases,resumeToken=token}
            -- Avoid a giant targeted delta when a normal snapshot is cheaper.
            local bytes,nodes=wireShape(delta)
            if bytes>=wireShape(current) or bytes>524288 or nodes>49000 then return false end
            return self:Send(delta,sender,{key="catchup:"..sender})
        end
    end
    return false
end

function A:ResumeBaseline(sender,packet,channel)
    local c=self.resumeCache
    if channel~="WHISPER" or self.state or self.recoveryPending or self.locatedRecovery or not self.Client:InRaid()
        or not c or sender~=self.leader or c.state.leader~=sender or c.state.id~=packet.sid
        or not self.resumeToken or packet.resumeToken~=self.resumeToken then return end
    return c
end

function A:AcceptResumedPublic(state,rev)
    self.state,self.rev=state,rev
    self.resumeCache,self.resumeToken,self.resumeAttempted=nil,nil,nil
    self.privateVoting={}
    if self.recoveryLocate and self.CancelRecoveryTransport then self:CancelRecoveryTransport(self.recoveryLocate.track) end
    self.recoveryLocate=nil
    self.responsePopupDeferred,self.scanLootSoon=true,true
    for _,item in ipairs(state.items) do self:Record(item) end
    self:Changed()
end

-- Public views contain no ballot identities or candidate totals.
function A:PublicItem(item, slim, prior)
    local result={}
    local same=type(prior)=="table"
    for key,value in pairs(item) do
        if key~="ballots" and key~="votes" and key~="closedResults" and key~="ballotInvalidations" and (not slim or (key~="link" and key~="responses")) then
            result[key]=self:SharedSnapshot(value,prior and prior[key])
            if same and result[key]~=prior[key] then same=false end
        end
    end
    result.progress=self:SharedSnapshot(select(3,self:BallotTotals(item)),prior and prior.progress)
    if same and result.progress~=prior.progress then same=false end
    if same then for key in pairs(prior) do if result[key]==nil then same=false;break end end end
    return same and prior or result
end

function A:SendPrivate(target,itemID,liveVoteView)
    local state=self.state
    if not self:IsCouncilMember(target) then return end
    local values={}
    for _,item in ipairs(state.items) do
        if item.voting~="idle" and (not itemID or item.id==itemID or (type(itemID)=="table" and itemID[item.id])) then
            local private=self:PrivateVoting(item,target)
            private.sid,private.item,private.round,private.ballotVersion=state.id,item.id,item.round,item.ballotVersion
            values[#values+1]=private
        end
    end
    if #values==1 then self:Send({kind="privateVoting",data=values[1]},target,{liveVoteView=liveVoteView})
    elseif #values>1 then self:Send({kind="privateVotingBatch",data=values},target,{key="privateBatch:"..target,liveVoteView=liveVoteView}) end
end

function A:SendView(target, full, itemID, slim,options)
    self:FlushResponseBatch(true)
    local projected = false
    if self.state and full and not slim then
        if options and options.exactBaseline and target and self.publicBaselineRev==self.rev and self.publicBaseline and self.publicBaseline.id==self.state.id then
            projected=self.publicBaseline
        else projected=self:PublicState(self.publicBaseline) end
    elseif self.state then
        projected = {}
        for key,value in pairs(self.state) do if key~="items" then projected[key]=self.Copy(value) end end
        projected.equipmentSnapshots=projected.equipmentSnapshots or {}
        projected.items = {}
        for _, item in ipairs(self.state.items) do
            if full then projected.items[#projected.items+1]=self:PublicItem(item,slim)
            elseif item.id==itemID then projected.items[item.id]=self:PublicItem(item,slim) end
        end
    end
    if options then options=self.Copy(options) end
    if full and not target and projected then
        for _,batch in ipairs(queue) do
            if not batch.target and batch.sid==projected.id and (batch.kind=="stateDelta" or batch.kind=="lootDelta") and batch.priority<=1 then
                options=options or {}
                options.liveResponse=true
                break
            end
        end
    end
    local compact,omitted
    if full and not target and not slim and projected and options and options.resumeHistory then
        compact,omitted=compactResumeView(projected,self.rev)
    end
    local sent
    if compact then
        sent=self:Send(compact,nil,options)
        if sent then
            self.networkMetrics=self.networkMetrics or {}
            self.compactResumeSID=projected.id
            self.networkMetrics.resumeHistoryBytes=omitted
            self.networkMetrics.compactResumeViews=(self.networkMetrics.compactResumeViews or 0)+1
        end
    end
    if not sent then
        sent=self:Send({kind = "view", full = full, slim = slim or false, rev = self.rev, state = projected, ended = not projected and self.lastEndedSession or nil}, target,options)
    end
    if sent and full and not target and self:IsLeader() then
        -- This broadcast snapshot contains these edits already. Future deltas
        -- start from it; do not send obsolete unsent edits alongside recovery.
        for i=#queue,1,-1 do
            local batch=queue[i]
            if not batch.target and batch.index==1 and (batch.kind=="stateDelta" or batch.kind=="lootDelta") and batch.rev and batch.rev<=self.rev then table.remove(queue,i) end
        end
        self:RememberPublicBaseline(not slim and projected or self:PublicState(),self.rev)
    end
    if target then self:SendPrivate(target, full and nil or itemID) end
    return sent
end

function A:Publish(p,options)
    self:FlushResponseBatch(true)
    if self:IsSoloTest() or self.preparingGroupTest then return end
    local priorRoster=self.publishedRoster
    self.publishedRoster = self:RosterKey()
    -- Publish the authoritative membership once per roster change. Never
    -- reconstruct membership from a raider's possibly different local roster.
    if self.state then
        local members={}
        for name in pairs(self.roster) do members[name]=true end
        self.state.releaseRoster=members
        -- Capability is scoped to this transport ID: older recovered hosts
        -- create a different ID and will automatically receive legacy reports.
        self.state.compactLootReports=self.state.id
    end
    if self.ChooseRecoveryBackup then self:ChooseRecoveryBackup() end
    if not p then
        self:SendView(nil,true,nil,nil,options)
        if self.state then for target in pairs(self.roster) do if target~=self.me then self:SendPrivate(target) end end end
        return
    end
    -- These reducers do not mutate any item or ballot. Reuse the full
    -- immutable public item list only with a contiguous, same-roster baseline.
    local oldPublic=self.publicBaseline
    local reuseItems=self.state and oldPublic and oldPublic.id==self.state.id and self.publicBaselineRev==self.rev-1
        and priorRoster==self.publishedRoster
        and (p.op=="tradeActivity" or p.op=="equipmentSnapshot" or p.op=="responsePopupReady"
            or (p.op=="lootReport" and p.urgentLootChange==false))
    local expectedBase=p.op=="respond" and options and options.responseBaseRev or self.rev-1
    local scope=options and options.scope
    local canScope=scope and priorRoster==self.publishedRoster and self.publicBaselineRev==expectedBase
        and self:ScopeMatches(scope,expectedBase)
    local current,scoped=self:PublicState(oldPublic,reuseItems and not scope,canScope and scope or nil)
    if scope then
        scope.publicScoped=scoped==true
        self.networkMetrics=self.networkMetrics or {}
        local m=self.networkMetrics
        if scoped then m.scopedPublicSnapshots=(m.scopedPublicSnapshots or 0)+1
        else m.scopedPublicFallbacks=(m.scopedPublicFallbacks or 0)+1 end
    end
    if reuseItems then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.publicItemProjectionSkips=(self.networkMetrics.publicItemProjectionSkips or 0)+1
    end
    if p and (p.op=="tradeActivity" or p.op=="lootReport" or p.op=="responsePopupReady" or p.op=="equipmentSnapshot") then
        local old=self.publicBaseline
        if old and current and current.id==old.id and self.publicBaselineRev==self.rev-1 then
            local sent=self:Send({kind="lootDelta",sid=current.id,baseRev=self.rev-1,rev=self.rev},nil,
                {key="delta:"..current.id,baseState=old,nextState=current,liveResponse=p.op=="lootReport" and p.urgentLootChange==true})
            if sent then self:RememberPublicBaseline(current,self.rev) end
        else self:SendView(nil,true) end
        return
    end
    local corpseAction=type(p.op)=="string" and p.op:match("^corpse")~=nil
    local queueing=p.op=="queueLoot" and p.release==true and not p.attach
    local releasing=queueing or p.op=="open" or p.op=="reopenPending"
    local id=p.op=="reopenPending" and p.reopened or p.item
    if queueing then
        -- Only this batch opened new ballots. Older items already have a
        -- private view and do not need to be sent again to every councillor.
        id={}
        for _,selection in ipairs(p.entries or {p}) do
            local entry=self:TrackedByID(selection.tracked)
            if entry and entry.item then id[entry.item]=true end
        end
    end
    local old=self.publicBaseline
    local livePublic=corpseAction or releasing or p.op=="queueLoot" or p.op=="respond"
        or p.op=="overrideResponse" or p.op=="classAutoPass" or p.op=="close" or p.op=="expireResponses"
        or p.op=="setVote" or p.op=="vote" or p.op=="abstain" or p.op=="award" or p.op=="correctAward"
        or p.op=="tradeReceipt" or p.op=="confirmDelivery" or p.op=="openVoting" or p.op=="closeVoting" or p.op=="resetVoting"
    if current and old and current.id==old.id and self.publicBaselineRev==expectedBase then
        local sent=self:Send({kind="stateDelta",sid=current.id,baseRev=expectedBase,rev=self.rev},nil,
            {key="delta:"..current.id,baseState=old,nextState=current,liveResponse=livePublic,release=releasing,deferResponseEncoding=p.op=="respond" and options and options.responseBaseRev~=nil})
        if sent then self:RememberPublicBaseline(current,self.rev) end
    else
        self:SendView(nil,true,nil,nil,livePublic and {liveResponse=true,release=releasing} or nil)
    end
    -- An ordinary response is public data. Private ballots only need a new
    -- view if it invalidated a vote or changed its version. Keep the full
    -- sync path for role changes, awards, joins and recovery.
    local responseUpdate=p.op=="respond" or p.op=="overrideResponse" or p.op=="classAutoPass"
        or p.op=="close" or p.op=="expireResponses"
    if responseUpdate and current and old and current.id==old.id then
        local before={};for _,item in ipairs(old.items) do before[item.id]=item end
        id={}
        for _,item in ipairs(current.items) do
            local prior=before[item.id]
            if not prior or prior.round~=item.round or prior.ballotVersion~=item.ballotVersion or prior.voting~=item.voting then id[item.id]=true end
        end
        if not next(id) then
            self.networkMetrics=self.networkMetrics or {}
            self.networkMetrics.privateResponseSkips=(self.networkMetrics.privateResponseSkips or 0)+1
            return
        end
    end
    -- These operations never change private ballots.
    local delivery=p.op=="tradeReceipt" or p.op=="confirmDelivery" or p.op=="reopenDelivery" or p.op=="lootHolder" or p.op=="archiveCompleted" or p.op=="autoArchiveCompleted" or p.op=="archiveSetting"
    if self.state and not corpseAction and not delivery and p.op~="suggestLoot" and p.op~="dismissLootSuggestion" then
        local live=livePublic
        for target in pairs(self.roster) do
            if target~=self.me then self:SendPrivate(target,id,live) end
        end
    end
end

-- Keep the existing logical receipt schema and coalescing rule: only
-- the newest receipt for a sender/item in an unsent batch is necessary.
-- Merge a whole group before encoding, rather than rebuilding it per reply.
function A:QueuePersonalReceiptRows(sid,values,deferEncoding)
    local candidates={}
    local now=self.Client:Uptime()
    local first=PROTOCOL>=25 and (self.receiptBurstSID~=sid or not self.receiptBurstAt or now-self.receiptBurstAt>1)
    self.receiptBurstSID,self.receiptBurstAt=sid,now
    for _,batch in ipairs(queue) do
        if batch.ackSid==sid then
            first=false
            if batch.index==1 then
                candidates[#candidates+1]={key=batch.key,rows=batch.receipts,limit=batch.receiptLimit or ACK_BATCH_LIMIT}
            end
        end
    end
    for _,value in ipairs(values) do
        local selected,found,free
        -- Search every unsent batch for the existing row before considering
        -- free capacity, so a changed answer cannot leave an older receipt
        -- queued in a different batch.
        for _,candidate in ipairs(candidates) do
            for i,row in ipairs(candidate.rows) do if row[1]==value[1] and row[2]==value[2] then found=i;break end end
            if found then selected=candidate;break end
            if not free and #candidate.rows<candidate.limit then free=candidate end
        end
        selected=selected or free
        if not selected then
            self.receiptBatchSerial=(self.receiptBatchSerial or 0)+1
            -- Preserve quick first confirmation even when every raider
            -- answers at once. Only the backlog uses the larger wire batch.
            selected={key="receipts:"..sid..":"..self.receiptBatchSerial,rows={},dirty=true,limit=first and 32 or ACK_BATCH_LIMIT}
            first=false
            candidates[#candidates+1]=selected
        end
        if not selected.dirty then
            -- Receipt rows are immutable; only their list is replaced.
            local rows={};for i,row in ipairs(selected.rows) do rows[i]=row end
            selected.rows=rows;selected.dirty=true
        end
        if found then selected.rows[found]=value else selected.rows[#selected.rows+1]=value end
    end
    local accepted=true
    for _,candidate in ipairs(candidates) do
        if candidate.dirty then
            if self:Send({kind="ack",op="responseBatch",sid=sid,data=candidate.rows},nil,{key=candidate.key,deferResponseEncoding=deferEncoding}) then
                for _,batch in ipairs(queue) do
                    if batch.key==candidate.key and batch.index==1 then
                        batch.ackSid,batch.receipts,batch.receiptLimit=sid,candidate.rows,candidate.limit;break
                    end
                end
            else
                -- The authoritative response remains in the session and can
                -- be reconciled via normal sync. Don't claim it was queued.
                accepted=false
            end
        end
    end
    return accepted
end

function A:QueuePersonalReceipt(sender,item,response,request)
    return self:QueuePersonalReceiptRows(self.state.id,{{sender,item.id,item.responseRound,response.choice,response.revision,request}})
end

local RESPONSE_BATCH_LIMIT,RESPONSE_BATCH_WAIT=4,.35
-- Reducers still run immediately, on the host, against current authority
-- and deadlines. Only publication/checkpoint/redraw work is coalesced.
function A:StageResponsePublication(sender,item,response,request,scope)
    local batch=self.pendingResponseBatch
    if not batch then
        batch={state=self.state,sid=self.state.id,baseRev=self.rev-1,deadline=self.Client:Uptime()+RESPONSE_BATCH_WAIT,rows={},scope=scope}
        self.pendingResponseBatch=batch
    else
        batch.scope=self:MergeResponseScope(batch.scope,scope)
    end
    batch.rev=self.rev
    batch.rows[#batch.rows+1]={sender,item.id,item.responseRound,response.choice,response.revision,request}
    self.networkMetrics=self.networkMetrics or {}
    local m=self.networkMetrics
    m.stagedResponses=(m.stagedResponses or 0)+1
    if #batch.rows>=RESPONSE_BATCH_LIMIT then self:FlushResponseBatch(true) end
end

function A:FlushResponseBatch(force)
    local batch=self.pendingResponseBatch
    if not batch or (not force and self.Client:Uptime()<batch.deadline) then return end
    self.pendingResponseBatch=nil
    -- A superseded or recovered session must not send old receipts or views.
    if self.state~=batch.state or self.state.id~=batch.sid or not self:IsLeader() or self.recoveryPending then return end
    local m=self.networkMetrics or {};self.networkMetrics=m
    m.responsePublicationBatches=(m.responsePublicationBatches or 0)+1
    m.maxResponseBatch=math.max(m.maxResponseBatch or 0,#batch.rows)
    m.maxResponseBatchWait=math.max(m.maxResponseBatchWait or 0,self.Client:Uptime()-(batch.deadline-RESPONSE_BATCH_WAIT))
    -- Unexpected direct mutation/revision changes take the full safe path.
    -- In the usual contiguous case, recipients apply one multi-revision delta.
    local scope=self.rev==batch.rev and batch.scope or nil
    if self.rev==batch.rev then
        self:Publish({op="respond"},{responseBaseRev=batch.baseRev,scope=scope})
    else
        self:Publish(nil,{liveResponse=true})
    end
    -- Do not acknowledge an accepted response ahead of its host checkpoint.
    -- Changed() repeats this check but the same-revision fast path avoids a
    -- second snapshot; other side effects and redraw run once per batch.
    if self.PersistSession then self:PersistSession(scope) end
    self:QueuePersonalReceiptRows(batch.sid,batch.rows,true)
    self:Changed(true,scope)
end

function A:QuietBackgroundRejection(p,why)
    local op=type(p)=="table" and p.op
    if op=="responsePopupReady" or op=="equipmentSnapshot" or op=="autoArchiveCompleted" then return true end
    local key
    if type(op)=="string" and op:match("^corpse") and why=="Corpse assignment is stale or unavailable." then key="staleCorpseRequests"
    elseif op=="tradeActivity" and why=="No pending award for this trade partner." then key="irrelevantTradeReports" end
    if not key then return false end
    self.networkMetrics=self.networkMetrics or {}
    self.networkMetrics[key]=(self.networkMetrics[key] or 0)+1
    return true
end

function A:HostRequest(sender, p)
    local responseRequest=type(p)=="table" and type(p.responseRequest)=="number" and p.responseRequest%1==0
        and p.responseRequest>=1 and p.responseRequest<=1000000000 and p.responseRequest or nil
    if not self:IsSoloTest() and not self:IsLeader() then return end
    if self.recoveryPending and (self.manualRecovery or type(p)~="table" or p.op~="end") then return false end
    local batchResponse=type(p)=="table" and p.op=="respond" and sender~=self.me and not self:IsSoloTest()
        and not self.preparingGroupTest and self.state~=nil
    self:FlushResponseBatch(not batchResponse)
    if type(p) == "table" and p.op ~= "syncMaster" then self:SyncGameMaster() end
    if type(p) == "table" and (p.op == "award" or p.op == "correctAward") then
        p.awardedAt, p.awardedVotes = A.Client:ServerTime(), 0
        local it = self.state and type(p.item) == "number" and self:ItemByID(p.item)
        local target = self:Resolve(p.target)
        if it and target then p.awardedVotes = self:BallotTotals(it)[target] or 0 end
    end
    if type(p) == "table" and p.op == "tradeActivity" then p.activityHolder = sender end
    if type(p)=="table" and p.op=="lootReport" then p.reportHolder=sender end
    local voteRequest
    if type(p)=="table" and p.op=="setVote" then
        p.voter=sender
        if type(p.voteRequest)=="number" and p.voteRequest%1==0 and p.voteRequest>=1 and p.voteRequest<=1000000000 then
            voteRequest=p.voteRequest
        end
    end
    if type(p)=="table" and p.op=="respond" and p.expectedResponseRevision~=nil then
        local item=self.state and p.sid==self.state.id and self.roster[sender] and type(p.item)=="number" and self:ItemByID(p.item)
        if not uint(p.expectedResponseRevision,1000000000) then
            if sender~=self.me then self:Send({kind="error",message="Invalid response revision.",sid=p.sid,responseRequest=responseRequest},sender) end
            return false
        end
        if item and p.responseRound==item.responseRound then
            local actual=item.responses[sender]
            local revision=actual and actual.revision or 0
            if revision~=p.expectedResponseRevision then
                -- An acknowledged or lost-ACK duplicate is harmless even
                -- after close/award. Never replay it over a changed answer.
                local same=false
                if actual and actual.choice==p.choice and type(p.note)=="string" and #p.note<=100
                    and actual.note==p.note:gsub("[%c|]","") and (p.equipmentStamp==nil or uint(p.equipmentStamp,2147483646)) then
                    local gear,valid=self:CleanEquipment(item,p.equipment)
                    if valid then
                        same=(actual.equipmentStamp~=nil and p.equipmentStamp~=nil and actual.equipmentStamp==p.equipmentStamp)
                            or ((actual.equipmentStamp==nil or p.equipmentStamp==nil) and self:SameEquipment(actual.equipment,gear))
                    end
                end
                if same and responseRequest and sender~=self.me then
                    self:FlushResponseBatch(true)
                    self:QueuePersonalReceipt(sender,item,actual,responseRequest)
                    self.networkMetrics=self.networkMetrics or {}
                    self.networkMetrics.responseReplayAcks=(self.networkMetrics.responseReplayAcks or 0)+1
                    return true
                end
                if sender~=self.me then self:Send({kind="error",message="Your response changed. Check the current answer before responding again.",sid=p.sid,responseRequest=responseRequest},sender)
                else self:Print("Your response changed. Check the current answer before responding again.") end
                return false
            end
        end
    end
    local replaced = type(p)=="table" and p.op=="start" and not self.state and self.recoveryFailed
    local announcements=type(p)=="table" and self.LiveAnnouncementSettings and self:LiveAnnouncementSettings(p.op)
    local trackedBefore=announcements and #(self.state.trackedLoot or {})
    local awardsBefore=announcements and #(self.state.items or {})
    local ok, why, unchanged, changes = self:Reduce(sender, p)
    if not ok then
        if type(p)=="table" and p.op=="corpseNativeReceipt" and self.NativeRecordFailure then
            if sender==self.me then self:NativeRecordFailure(p.token,why)
            else self:Send({kind="nativeReceiptError",sid=self.state and self.state.id,token=p.token,reason=why},sender) end
            return false
        end
        if self:QuietBackgroundRejection(p,why) then return false end
        if sender == self.me then self:Print(why)
        else self:Send({kind = "error", message = why, sid=type(p)=="table" and (p.op=="respond" or p.op=="setVote") and p.sid or nil, responseRequest=type(p)=="table" and p.op=="respond" and responseRequest or nil,voteRequest=voteRequest}, sender) end
        return false
    end
    if replaced then
        self.state.replacesSession=replaced
        self:EndRecovery()
    end
    if unchanged==true and self.AckNativeReceipt then
        if p.op=="corpseNativeReceipt" and self.PersistSession then self:PersistSession() end
        self:AckNativeReceipt(sender,p)
    end
    if unchanged==true and type(p.op)=="string" and p.op:match("^corpse") then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.duplicateCorpseRequests=(self.networkMetrics.duplicateCorpseRequests or 0)+1
        return true
    end
    if unchanged==true and p.op=="lootReport" then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.noChangeLootReports=(self.networkMetrics.noChangeLootReports or 0)+1
        return true
    end
    if unchanged==true and (p.op=="autoArchiveCompleted" or p.op=="archiveCompleted" or p.op=="suggestLoot" or p.op=="dismissLootSuggestion" or p.op=="responsePopupReady" or p.op=="equipmentSnapshot" or p.op=="overrideResponse" or p.op=="tradeReceipt") then return true end
    self.rev = self.rev + 1
    local scope=self:HostMutationScope(p,changes)
    if self.state and (self.raidSetupOperations[p.op] or p.op=="profile") and not self.demo then self:RememberRaidSettings(self.state) end
    if p.op=="start" or p.op=="council" or p.op=="profile" or p.op=="master" or p.op=="syncMaster" then
        self:RememberCouncilService()
    end
    if p.op == "end" then
        self.lastEndedSession=p.sid
        if self.EndRecovery then self:EndRecovery() end
        self:ClearCheckpoint()
    end
    if self.state then
        if p.op=="lootReport" then
            if p.urgentLootChange then
            for _,sample in ipairs(p.entries or {}) do
                local entry=self:TrackedByGUID(sample.guid)
                local item=entry and entry.item and self:ItemByID(entry.item)
                if item and item.winner then self:Record(item) end
            end
            end
        elseif not scope and p.op~="respond" and p.op~="tradeActivity" and p.op~="responsePopupReady" and p.op~="equipmentSnapshot" and p.op~="archiveCompleted" and p.op~="autoArchiveCompleted" then
            for _,item in ipairs(self.state.items) do self:Record(item) end
        end
    end
    if p.op=="respond" and sender~=self.me then
        local item=self:ItemByID(p.item);local response=item.responses[sender]
        if batchResponse then
            self:StageResponsePublication(sender,item,response,responseRequest,scope)
            return true
        end
        self:QueuePersonalReceipt(sender,item,response,responseRequest)
    end
    -- The reducer and award history have committed. A UI/transport refresh error
    -- must not prevent the corresponding group announcement.
    if announcements and self.state then self:AnnounceLootAction(p,announcements,trackedBefore,awardsBefore) end
    self:Publish(p,scope and {scope=scope} or nil)
    if p.op=="end" and self.gameLeader~=nil then self.leader=self.gameLeader or nil end
    -- Publish while the shared-test context is still active, then clear it
    -- before rendering so the test controls immediately show their idle state.
    if p.op=="end" and self.groupTest then self.demo,self.groupTest=nil,nil end
    self:Changed(p.op=="lootReport" or p.op=="tradeActivity" or p.op=="responsePopupReady" or p.op=="equipmentSnapshot" or p.op=="autoArchiveCompleted" or (scope and scope.receiptOnly),scope)
    -- A new native receipt is acknowledged only after the authoritative
    -- checkpoint contains it; duplicates already committed are safe to ack.
    if self.AckNativeReceipt then self:AckNativeReceipt(sender,p) end
    if p.op=="queueLoot" and sender~=self.me then self:Send({kind="ack",op=p.op,rev=self.rev,count=p.entries and #p.entries or 1},sender) end
    return true
end

function A:SendRequestedPrivate(sender,packet)
    if self.state and packet.sid==self.state.id and type(packet.needPrivate)=="table" then
        self:SendPrivate(sender,packet.needPrivate)
    else self:SendPrivate(sender) end
end
function A:PublicDeliveryPending(sid,revision)
    for _,batch in ipairs(queue) do
        if not batch.target and batch.sid==sid and batch.rev and batch.rev>revision then
            if batch.kind=="view" or ((batch.kind=="stateDelta" or batch.kind=="lootDelta") and batch.baseRev==revision)
                or (batch.kind=="lootDelta" and batch.rev==revision+1) then return true end
        end
    end
    return false
end

local function snapshotPageInt(n,lo,hi)
    return type(n)=="number" and n%1==0 and n>=lo and n<=hi
end
local function expireSnapshotPages(now)
    for sender,sets in pairs(snapshotIncoming) do
        for id,p in pairs(sets) do
            if now-math.max(p.at,p.transportAt or 0)>300 or not A.roster[sender] then sets[id]=nil end
        end
        if not next(sets) then snapshotIncoming[sender]=nil end
    end
end
function A:AcceptSnapshotPage(sender,p,channel)
    if type(p.snapshotID)~="string" or #p.snapshotID>40 or not p.snapshotID:match("^%d+:%d+$")
        or type(p.sid)~="string" or #p.sid>80 or not snapshotPageInt(p.rev,0,1000000000)
        or not snapshotPageInt(p.count,1,SNAPSHOT_MAX_PAGES) or not snapshotPageInt(p.index,1,p.count)
        or type(p.state)~="table" then return end
    -- No other raid member may assemble arbitrary state on this client.
    if p.snapshotKind=="view" then
        local authority=self.RecoveryViewPeer and self:RecoveryViewPeer(sender)
        if sender==self.me or (sender~=self.leader and not authority) or p.token~=nil then return end
        if authority and sender~=self.leader and self.state and p.rev<=self.rev then return end
        if self.state and self.state.id==p.sid and p.rev<self.rev then return end
    elseif p.snapshotKind=="recoveryState" then
        local r=self.recovery
        if channel~="WHISPER" or not self:IsLeader() or not r or r.source~=sender or r.sid~=p.sid or r.token~=p.token or r.rev~=p.rev
            or r.hostOnline or r.superseded then return end
    else return end
    local ok,bytes,nodes=pcall(wireShape,p)
    if not ok or bytes>2*SNAPSHOT_PAGE or nodes>49000 then return end
    for field in pairs(p.state) do if type(field)~="string" then return end end
    local now=self.Client:Uptime();expireSnapshotPages(now)
    local sets=snapshotIncoming[sender] or {};snapshotIncoming[sender]=sets
    local assembly=sets[p.snapshotID]
    if not assembly then
        local n,oldest,at=0,nil,math.huge
        for id,v in pairs(sets) do n=n+1;if v.at<at then oldest,at=id,v.at end end
        -- A bounded pair of in-flight logical snapshots per authorised host.
        if n>=2 then sets[oldest]=nil end
        assembly={sid=p.sid,rev=p.rev,token=p.token,kind=p.snapshotKind,channel=channel,count=p.count,
            received=0,bytes=0,state={},parts={},at=now}
        sets[p.snapshotID]=assembly
    end
    if assembly.sid~=p.sid or assembly.rev~=p.rev or assembly.token~=p.token or assembly.kind~=p.snapshotKind
        or assembly.channel~=channel or assembly.count~=p.count then return end
    if assembly.parts[p.index] then return end
    if assembly.bytes+bytes>SNAPSHOT_TOTAL+SNAPSHOT_MAX_PAGES*1024 then sets[p.snapshotID]=nil;return end
    for field,value in pairs(p.state) do
        local old=assembly.state[field]
        if old~=nil then
            if type(old)~="table" or type(value)~="table" then sets[p.snapshotID]=nil;return end
            for k in pairs(value) do if old[k]~=nil then sets[p.snapshotID]=nil;return end end
            for k,v in pairs(value) do old[k]=v end
        else assembly.state[field]=value end
    end
    assembly.parts[p.index]=true;assembly.received=assembly.received+1;assembly.bytes=assembly.bytes+bytes;assembly.at=now
    if assembly.received~=assembly.count then return end
    sets[p.snapshotID]=nil
    local state=assembly.state
    if state.id~=p.sid or type(state.leader)~="string" or type(state.items)~="table" or #state.items>40
        or type(state.trackedLoot)~="table" or #state.trackedLoot>80 or type(state.council)~="table" then return end
    for _,field in ipairs({"items","trackedLoot"}) do
        local n=0;for k,v in pairs(state[field]) do
            if not snapshotPageInt(k,1,#state[field]) or type(v)~="table" then return end;n=n+1
        end
        if n~=#state[field] then return end
    end
    self.networkMetrics=self.networkMetrics or {}
    self.networkMetrics.assembledSnapshots=(self.networkMetrics.assembledSnapshots or 0)+1
    -- Only now can the ordinary authoritative state/recovery handlers run.
    -- Missing, stale or invalid pages never expose a partial loot session.
    self:Packet(sender,{kind=assembly.kind,protocol=PROTOCOL,rev=assembly.rev,sid=assembly.sid,
        token=assembly.token,full=assembly.kind=="view" and true or nil,state=state},channel)
end

-- An isolated cache miss must not disrupt healthy clients. If several
-- members need the same history, collapse their recovery into one full raid
-- view instead of queuing an entire ledger separately for every member.
function A:SendResumeFallback(sender)
    local sid=self.state.id
    local otherTargets={}
    for _,batch in ipairs(queue) do
        if batch.kind=="view" and batch.sid==sid then
            if not batch.target and not batch.resumeCompact then
                self:SendPrivate(sender);return
            elseif batch.resumeFallback and batch.target and batch.target~=sender then
                otherTargets[batch.target]=true
            end
        end
    end
    if not next(otherTargets) then
        self:SendView(sender,true,nil,nil,{exactBaseline=true,resumeFallback=true});return
    end
    -- Remove only unsent fallback copies. A partially transmitted snapshot
    -- still finishes and is never replaced mid-message.
    local removed={}
    for i=#queue,1,-1 do
        local batch=queue[i]
        if batch.resumeFallback and batch.target and batch.sid==sid and batch.index==1 then
            table.insert(removed,1,{index=i,batch=batch});table.remove(queue,i)
        end
    end
    if self:SendView(nil,true,nil,nil,{resumeFallback=true}) then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.sharedResumeFallbacks=(self.networkMetrics.sharedResumeFallbacks or 0)+1
        for target in pairs(otherTargets) do self:SendPrivate(target) end
        self:SendPrivate(sender)
    else
        for _,entry in ipairs(removed) do table.insert(queue,math.min(entry.index,#queue+1),entry.batch) end
    end
end

function A:Packet(sender, packet, channel)
    if type(packet) ~= "table" or not self.roster[sender] then return end
    if self.ignoredTestSID and ((packet.state and type(packet.state)=="table" and packet.state.id==self.ignoredTestSID) or packet.sid==self.ignoredTestSID) then return end
    if self.WarningPacket and self:WarningPacket(sender, packet) then return end
    if self.FeaturePacket and self:FeaturePacket(sender, packet) then return end
    if packet.protocol ~= PROTOCOL then
        self.networkMetrics=self.networkMetrics or {}
        self.networkMetrics.protocolMismatches=(self.networkMetrics.protocolMismatches or 0)+1
        return
    end
    if packet.kind=="snapshotPage" then self:AcceptSnapshotPage(sender,packet,channel);return end
    if packet.kind=="sync" or (type(packet.kind)=="string" and packet.kind:match("^recovery")) then self:FlushResponseBatch(true) end
    if self.RecoveryPacket and self:RecoveryPacket(sender,packet,channel) then return end
    if self.HistorySyncPacket and self:HistorySyncPacket(sender,packet) then return end
    if self.NativeLootPacket and self:NativeLootPacket(sender,packet) then return end
    local recoveryView=self.RecoveryViewPeer and self:RecoveryViewPeer(sender)
    if packet.kind == "request" and self:IsLeader() then
        self:HostRequest(sender, packet.data)
    elseif packet.kind == "sync" and (self:IsLeader() or (not self.state and self.lastEndedSession and packet.sid==self.lastEndedSession)) then
        if self.recoveryPending then return end
        for i=#queue,1,-1 do
            local batch=queue[i]
            if batch.target==sender and batch.kind=="view" and self.state and batch.sid==self.state.id then
                if batch.index==1 and packet.sid==batch.sid and type(packet.rev)=="number" and packet.rev>=batch.rev then
                    -- An unsent recovery view became obsolete while the
                    -- raider caught up from the normal public stream.
                    table.remove(queue,i)
                else return end
            end
        end
        self.syncLimits = self.syncLimits or {}
        if self.syncLimits[sender] and A.Client:Uptime() - self.syncLimits[sender] < 10 then return end
        self.syncLimits[sender] = A.Client:Uptime()
        if self.state and self.compactResumeSID==self.state.id and packet.resumeFull==self.state.id then
            -- A verified cache mismatch needs a full targeted view, not a
            -- delta from an assumed baseline. Share a full view only when
            -- several clients need it.
            self:SendResumeFallback(sender);return
        end
        if self.state and self.compactResumeSID==self.state.id and self.state.recoveredFrom and (packet.sid==self.state.recoveredFrom or packet.sid==nil) then
            -- A periodic old-session request may cross the initial resume
            -- broadcast in flight. Don't queue a full copy preemptively.
            if self:PublicDeliveryPending(self.state.id,0) then return end
            self:SendResumeFallback(sender);return
        end
        if (packet.resumeToken or not self.state or type(packet.rev)~="number"
            or not self:PublicDeliveryPending(self.state.id,packet.rev)) and self:SendCatchup(sender,packet) then
            if packet.resumeToken then self:SendPrivate(sender) else self:SendRequestedPrivate(sender,packet) end
            return
        end
        if packet.rev == self.rev and packet.sid == (self.state and self.state.id) then
            if self.state then self:SendRequestedPrivate(sender,packet) end
            return
        end
        -- The queued delivery will advance this client already. Replacing it
        -- with another full snapshot on every probe creates a recovery storm.
        if not packet.resumeToken and self.state and (packet.sid==nil or packet.sid==self.state.id) and type(packet.rev)=="number"
            and self:PublicDeliveryPending(self.state.id,packet.rev) then
            self:SendRequestedPrivate(sender,packet);return
        end
        -- Ordinary recovery state is shared in one raid broadcast. For a
        -- truly oversized view, do not stall every healthy raider behind a
        -- late joiner's many pages. Keep the live public baseline intact and
        -- send that player a targeted snapshot plus exact-revision catchup.
        local baseline=self.publicBaseline
        if self.state and baseline and baseline.id==self.state.id and self.publicBaselineRev==self.rev then
            local size,nodes=wireShape({kind="view",protocol=PROTOCOL,full=true,slim=false,rev=self.rev,state=baseline})
            if size>524288 or nodes>49000 then
                self:SendView(sender,true,nil,nil,{exactBaseline=true});return
            end
            -- One stale member does not need to redraw the whole raid with
            -- a large full view. Use targeted recovery on the retained
            -- baseline, unless another member is already recovering (one
            -- shared broadcast is then cheaper than multiple copies).
            if packet.sid==baseline.id and type(packet.rev)=="number" and packet.rev<self.rev and size>=16384 then
                local another
                for _,batch in ipairs(queue) do
                    if batch.kind=="view" and batch.sid==baseline.id and batch.target and batch.target~=sender then another=true;break end
                end
                if not another then
                    self.networkMetrics=self.networkMetrics or {}
                    self.networkMetrics.isolatedSyncViews=(self.networkMetrics.isolatedSyncViews or 0)+1
                    self:SendView(sender,true,nil,nil,{exactBaseline=true});return
                end
            end
        end
        self:SendView(nil, true)
        if packet.resumeToken then self:SendPrivate(sender) else self:SendRequestedPrivate(sender,packet) end
    elseif sender~=self.me and (sender==self.leader or (recoveryView and packet.kind=="view")) then
        if self.recoveryPending and self.state and sender~=self.state.leader and packet.kind~="view" then return end
        if packet.kind=="ack" and packet.op=="responseBatch" then
            if packet.sid~= (self.state and self.state.id) or type(packet.data)~="table" or #packet.data>ACK_BATCH_LIMIT then return end
            local changed
            for _,row in ipairs(packet.data) do
                if type(row)=="table" and row[1]==self.me then
                    if self:AcceptPersonalReceipt({packet.sid,row[2],row[3],row[4],row[5],row[6]},true) then changed=true end
                end
            end
            if changed and self.Render then self:Render() end
        elseif packet.kind=="ack" and packet.op=="respond" then
            self:AcceptPersonalReceipt(packet.data)
        elseif packet.kind=="ack" and packet.op=="queueLoot" then
            self:Print("Queue accepted for "..tostring(packet.count).." item(s). Awaiting session update.")
        elseif packet.kind=="syncCurrent" then
            local c=self:ResumeBaseline(sender,packet,channel)
            if c and packet.rev==c.rev then self:AcceptResumedPublic(self.Copy(c.state),c.rev) end
        elseif packet.kind=="stateDelta" or (packet.kind=="lootDelta" and packet.edits~=nil) then
            if type(packet.sid)~="string" or type(packet.rev)~="number" or type(packet.baseRev)~="number" or type(packet.edits)~="table" then return end
            local cached=self:ResumeBaseline(sender,packet,channel)
            local base=self.state or (cached and cached.state)
            local revision=self.state and self.rev or (cached and cached.rev)
            if not base or packet.sid~=base.id then self:RequestSync();return end
            if packet.rev<=revision then return end
            if revision~=packet.baseRev then self:RequestSync();return end
            local updated=self:ApplyStateChanges(base,packet.edits,packet.templates,packet.releases,not cached and self.state~=nil)
            if not updated or updated.id~=base.id or updated.leader~=self.leader or updated.groupTest~=base.groupTest then self:RequestSync();return end
            if cached then self:AcceptResumedPublic(updated,packet.rev);return end
            local scope=self:PeerMutationScope(base,updated,revision,packet.rev)
            self.state,self.rev=updated,packet.rev
            if not scope or scope.roots.items then
                local dirty=scope and scope.lists.items
                for _,item in ipairs(updated.items) do
                    if item.winner and (not dirty or dirty[item.id]) then self:Record(item) end
                end
            end
            self:Changed(true,scope)
        elseif packet.kind == "lootDelta" then
            if not self.state or packet.sid ~= self.state.id or type(packet.rev) ~= "number" or type(packet.entries) ~= "table" then return end
            if packet.rev <= self.rev then return end
            if packet.rev ~= self.rev + 1 then self:RequestSync(); return end
            self.state.trackedLoot = self.state.trackedLoot or {}
            for _, entry in ipairs(packet.entries) do self:PutTracked(entry) end
            if packet.nextTrackedID then self.state.nextTrackedID=packet.nextTrackedID end
            if type(packet.lootSequence)=="table" then
                self.state.lootSequences=self.state.lootSequences or {}
                self.state.lootSequences[packet.lootSequence.holder]=packet.lootSequence.value
            end
            if type(packet.activity) == "table" and type(packet.activity.holder) == "string" and type(packet.activity.value) == "table" then
                self.state.tradeActivity = self.state.tradeActivity or {}
                self.state.tradeActivity[packet.activity.holder] = packet.activity.value
            end
            self.rev = packet.rev
            self:Changed(true)
        elseif packet.kind == "error" and type(packet.message) == "string" then
            if packet.sid and (not self.state or self.state.id~=packet.sid) then return end
            if not packet.voteRequest then self.pendingVotingAdvance=nil end
            if self:FailCouncilVote(packet.voteRequest) and self.Render then self:Render() end
            if packet.responseRequest then self:ClearPendingPersonalResponse(packet.responseRequest);self:Render() end
            self:Print(packet.message)
        elseif packet.kind=="privateVotingBatch" then
            if type(packet.data)~="table" or #packet.data>40 or not self.state then return end
            self.privateVoting=self.privateVoting or {}
            for _,v in ipairs(packet.data) do
                local item=type(v)=="table" and self:ItemByID(v.item)
                if item and v.sid==self.state.id and item.round==v.round and item.ballotVersion==v.ballotVersion then
                    self.privateVoting[v.item]=v
                    self:ConfirmCouncilVote(item,v)
                end
            end
            if self.Render then self:Render() end
        elseif packet.kind == "privateVoting" then
            local v = packet.data
            if type(v) ~= "table" or type(v.item) ~= "number" or not self.state or v.sid ~= self.state.id then return end
            local item = self:ItemByID(v.item)
            if not item or item.round ~= v.round or item.ballotVersion ~= v.ballotVersion then return end
            self.privateVoting = self.privateVoting or {}
            self.privateVoting[v.item] = v
            self:ConfirmCouncilVote(item,v)
            if self.Render then self:Render() end
        elseif packet.kind=="resumeView" then
            -- Same host only. A delegated takeover continues to use the
            -- ordinary recovery protocol and full authoritative snapshot.
            local s,proof=packet.state,packet.reuseHistory
            if sender~=self.leader or self.locatedRecovery or not self.Client:InRaid()
                or packet.full~=true or type(packet.rev)~="number" or type(s)~="table"
                or s.leader~=sender or type(s.items)~="table" or type(s.id)~="string"
                or type(s.recoveredFrom)~="string" or s.id==s.recoveredFrom
                or type(s.historyID)~="string" or s.groupTest or type(proof)~="table" or not next(proof) then return end
            local base=self.state
            local revision=self.rev
            if not base then
                local cached=self.resumeCache or (self.LoadPeerResumeCache and self:LoadPeerResumeCache())
                if cached then base,revision=cached.state,cached.rev end
            end
            -- Ignore stale/replayed messages rather than requesting new data.
            if base and (base.id==s.id or base.recoveredFrom==s.id
                or ((base.historyID or base.id)==s.historyID and packet.rev<=revision)) then return end
            for k,fingerprint in pairs(proof) do
                if not resumeRoots[k] or type(fingerprint)~="string" or #fingerprint>80 or s[k]~=nil then return end
            end
            local matched=base and base.leader==sender and not base.groupTest and base.id==s.recoveredFrom
                and (base.historyID or base.id)==s.historyID
            if matched then
                local remainingBytes,remainingNodes=RESUME_HASH_BYTES,RESUME_HASH_NODES
                for k,fingerprint in pairs(proof) do
                    local actual,bytes,nodes=ledgerFingerprint(base[k],remainingBytes,remainingNodes)
                    if actual~=fingerprint then matched=false;break end
                    remainingBytes,remainingNodes=remainingBytes-bytes,remainingNodes-nodes
                end
            end
            self.networkMetrics=self.networkMetrics or {}
            if matched then
                -- Assemble only after every omitted root is verified. The
                -- normal view path validates and installs the resulting state.
                local full={}
                for k,v in pairs(s) do full[k]=v end
                for k in pairs(proof) do full[k]=self.Copy(base[k]) end
                self:Packet(sender,{kind="view",protocol=PROTOCOL,full=true,rev=packet.rev,state=full},channel)
                if self.state and self.state.id==s.id then
                    self.networkMetrics.compactResumeAccepted=(self.networkMetrics.compactResumeAccepted or 0)+1
                end
            else
                self.networkMetrics.compactResumeMisses=(self.networkMetrics.compactResumeMisses or 0)+1
                if self.resumeFullWanted~=s.id then self.lastSync=nil end
                self.resumeFullWanted,self.resumeFullLeader,self.resumeFullAt=s.id,sender,self.Client:Uptime()
                self:RequestSync()
            end
        elseif packet.kind == "view" then
            if type(packet.rev) ~= "number" or type(packet.full) ~= "boolean" then return end
            local s = packet.state
            if s and (type(s) ~= "table" or s.leader ~= sender or type(s.items) ~= "table") then return end
            if not self.state and self.locatedRecovery then
                if not recoveryView or not packet.full or not s or not s.delegatedHost or s.id~=recoveryView.sid then return end
            elseif self.state and recoveryView and sender~=self.state.leader then
                if not packet.full or not s or not s.delegatedHost or s.recoveredFrom~=recoveryView.sid or packet.rev<=self.rev then return end
            elseif self.state and self.manualRecovery and sender~=self.state.leader then
                if not packet.full or not s or not s.delegatedHost or s.recoveredFrom~=self.state.id
                    or packet.rev<=self.rev then return end
            end
            if self.state and not s and (packet.ended~=self.state.id or (not self.recoveryPending and packet.rev<=self.rev)) then return end
            if s and self.state then
                if s.id==self.state.recoveredFrom then return end
                if (s.historyID or s.id)==(self.state.historyID or self.state.id) and packet.rev<self.rev then return end
                if self.recoveryPending and s.id~=self.state.id and s.recoveredFrom~=self.state.id and s.replacesSession~=self.state.id then return end
                -- Only the original host can resume the same transport session,
                -- after WoW reverses a leadership change.
                if self.recoveryPending and s.id==self.state.id and (self.offlineRecovery or sender~=self.state.leader or self.recoveryProbeSeen) then return end
            end
            if s and s.groupTest~=nil and s.groupTest~=true then return end
            if s and not self.Client:InRaid() and not s.groupTest then return end
            if s and s.groupTest and self.state and not self.demo then return end
            if s and self.state and s.id==self.state.id and s.groupTest~=self.state.groupTest then return end
            if s and self.state and s.id == self.state.id and packet.rev < self.rev then return end
            if not packet.full then
                if packet.rev <= self.rev then return end
                if not self.state or not s or self.state.id ~= s.id or packet.rev ~= self.rev + 1 then self:RequestSync(); return end
                local items = self.state.items
                for id, patch in pairs(s.items) do
                    local existing=self:ItemByID(id)
                    if packet.slim then
                        if not existing then self:RequestSync(); return end
                        for key,value in pairs(patch) do existing[key]=value end
                    else
                        local index
                        for i,item in ipairs(items) do if item.id==id then index=i;break end end
                        items[index or (#items+1)]=patch
                    end
                end
                s.items = items
            elseif not self.state or not s or self.state.id ~= s.id then self.privateVoting = {} end
            if self.recoveryPending and self.EndRecovery then
                self:EndRecovery()
                if not s or not self.state or s.id~=self.state.id then self:ResetTestTransport() end
            end
            self.resumeCache,self.resumeToken,self.resumeAttempted,self.resumeFullWanted=nil,nil,nil,nil
            self.resumeFullLeader,self.resumeFullAt=nil,nil
            if not s and self.ClearPeerSession then self:ClearPeerSession() end
            self.state, self.rev = s or nil, packet.rev
            self.leader = s and s.leader or (self.gameLeader==nil and self.leader or self.gameLeader) or nil
            if self.recoveryLocate then self:CancelRecoveryTransport(self.recoveryLocate.track) end
            self.locatedRecovery,self.recoveryLocate=nil,nil
            if s and s.groupTest then self.demo,self.groupTest=true,true
            elseif self.groupTest then self.demo,self.groupTest=nil,nil end
            if self.state then for _, item in ipairs(self.state.items) do self:Record(item) end end
            self:Changed()
            if packet.full and channel=="WHISPER" and s and self.state and self.state.id==s.id then
                -- A targeted snapshot (ordinary or paged) may have been
                -- overtaken by live updates. Ask from its precise revision.
                self.lastSync=nil;self:RequestSync()
            end
        end
    end
end

function A:Receive(prefix, message, channel, rawSender)
    if self:IsSoloTest() or prefix ~= PREFIX or (channel ~= "RAID" and channel ~= "PARTY" and channel ~= "WHISPER") then return end
    if channel=="PARTY" and (self.Client:InRaid() or not self.Client:InGroup()) then return end
    local sender = self:Resolve(rawSender)
    if not sender or sender == self.me or type(message) ~= "string" or #message > 255 then return end
    local id, index, count, chunk = message:match("^([%d%-]+):(%d+):(%d+):(.*)$")
    index, count = tonumber(index), tonumber(count)
    if not id or #id > 40 or not index or not count or index < 1 or index > count or count > 2913 then return end
    -- Only the leader or the explicitly selected recovery source can send
    -- full session snapshots. History and loot requests have smaller limits.
    local historyPeer=self.HistorySyncTransportPeer and self:HistorySyncTransportPeer(sender)
    local largeHistory=historyPeer and count<=365
    local recoveryPeer=channel=="WHISPER" and self.RecoveryTransportPeer and self:RecoveryTransportPeer(sender)
    local recoveryView=self.RecoveryViewPeer and self:RecoveryViewPeer(sender)
    local assignmentPeer=self.AssignmentTransportPeer and self:AssignmentTransportPeer(sender)
    local largeMaster=sender~=self.leader and not recoveryView and count>8
    if largeMaster and not assignmentPeer and not largeHistory and not recoveryPeer and (not self.state or sender~=self.state.master or self.state.masterBlocked or count>48) then return end
    local key = sender .. ":" .. id
    if completed[key] then return end
    local b = incoming[key]
    if not b then
        local active,oldest,oldestAt=0,nil,math.huge
        local now=self.Client:Uptime()
        for id,batch in pairs(incoming) do
            if batch.sender==sender then
                active=active+1
                if batch.time<oldestAt then oldest,oldestAt=id,batch.time end
            end
        end
        -- Single fragments finish immediately and cannot consume another
        -- outstanding assembly slot. Recover a slot only when the limit is
        -- reached and its oldest transfer has actually stopped progressing.
        if count>1 and active>=4 then
            self.networkMetrics=self.networkMetrics or {}
            if not oldest or now-oldestAt<15 then
                self.networkMetrics.assemblyLimitDrops=(self.networkMetrics.assemblyLimitDrops or 0)+1
                return
            end
            incoming[oldest]=nil
            self.networkMetrics.stalledAssembliesEvicted=(self.networkMetrics.stalledAssembliesEvicted or 0)+1
        end
        b = {history=historyPeer, sender = sender, count = count, parts = {}, received = 0, time = now}
        incoming[key] = b
    end
    if count ~= b.count or b.parts[index] then return end
    b.parts[index], b.received = chunk, b.received + 1
    b.time=A.Client:Uptime() -- expire stalled transfers, not slowly progressing ones
    -- A page can itself take longer than the assembly inactivity window on
    -- the throttled channel. Actual transport progress keeps the authorised
    -- logical transfer alive, but an idle or disconnected sender cannot.
    if sender==self.leader or recoveryPeer or recoveryView then
        -- Ordinary live updates must not keep an incomplete page assembly
        -- alive forever if a snapshot page was lost. Only page fragments
        -- have this fourth numeric identifier component.
        if id:match("^%d+%-%d+%-%d+%-1$") then
            for _,assembly in pairs(snapshotIncoming[sender] or {}) do assembly.transportAt=b.time end
        end
        if recoveryView and self.recoveryPending then recoveryView.untilAt=math.max(recoveryView.untilAt,b.time+120) end
    end
    if historyPeer and self.historySync then self.historySync.activity=b.time;self.historySync.waitSince=b.time end
    if recoveryPeer and self.NoteRecoveryFragment then
        self:NoteRecoveryFragment(b.received,b.count,b.time)
    end
    self.networkMetrics=self.networkMetrics or {}
    self.networkMetrics.receivedFragments=(self.networkMetrics.receivedFragments or 0)+1
    if b.received == count then
        incoming[key] = nil
        completed[key]=A.Client:Uptime()
        local count,oldest,oldestAt=0,nil,math.huge
        for done,at in pairs(completed) do
            if A.Client:Uptime()-at>300 then completed[done]=nil
            else count=count+1;if at<oldestAt then oldest,oldestAt=done,at end end
        end
        if count>512 then completed[oldest]=nil end
        local payload=table.concat(b.parts)
        local limit=(sender==self.leader or recoveryPeer or recoveryView or assignmentPeer) and 524288 or (largeHistory and 65536 or ((self.state and sender==self.state.master and not self.state.masterBlocked) and 8640 or 1440))
        local expanded=true
        if payload:sub(1,1)=="l" then expanded,payload=pcall(self.ExpandWire,self,payload:sub(2),limit) end
        local ok,packet=false,nil
        local oversized=false
        if expanded and #payload<=limit then
            oversized=sender~=self.leader and #payload>1440
            ok,packet=pcall(decode,payload)
        end
        local metric=ok and "decodedPackets" or "decodeFailures"
        self.networkMetrics[metric]=(self.networkMetrics[metric] or 0)+1
        if ok and (largeMaster or oversized) then
            local request=type(packet)=="table" and packet.kind=="request" and type(packet.data)=="table" and packet.data
            local release=request and request.op=="queueLoot" and type(request.entries)=="table" and #request.entries<=40
            local native=request and request.op=="corpseNativeReceipt" and self.state and sender==self.state.master and #payload<=4096
            local history=historyPeer and type(packet)=="table" and packet.kind=="historySync" and #payload<=65536
            local recovery=recoveryPeer and type(packet)=="table" and (packet.kind=="recoveryState" or packet.kind=="snapshotPage" and packet.snapshotKind=="recoveryState")
            local view=recoveryView and type(packet)=="table" and (packet.kind=="view" or packet.kind=="snapshotPage" and packet.snapshotKind=="view")
            local assignments=assignmentPeer and type(packet)=="table" and packet.kind=="raidAssignments11" and packet.op=="state" and #payload<=524288
            if not release and not native and not history and not recovery and not view and not assignments then return end
        end
        if ok then
            if type(packet) == "table" and packet.protocol == PROTOCOL then
                unreachableWhisperTargets[whisperKey(sender)] = nil
            end
            self:Packet(sender, packet, channel)
        end
    end
end

-- Sweep even if no more packets arrive; completed IDs otherwise retain
-- their deduplication slots for the rest of the login. Rate-limit entries
-- are only removed after their original cooldown has elapsed.
function A:PruneNetworkMemory()
    local now=self.Client:Uptime()
    for key,b in pairs(incoming) do if now-b.time>300 then incoming[key]=nil end end
    for key,at in pairs(completed) do if now-at>300 then completed[key]=nil end end
    expireSnapshotPages(now)
    for name,row in pairs(snapshotCatchups) do
        if now-row.at>600 or not self.roster[name] or not self.state or self.state.id~=row.state.id then snapshotCatchups[name]=nil end
    end
    for key,at in pairs(whisperAttempts) do if now-at>5 then whisperAttempts[key]=nil end end
    for key,row in pairs(unreachableWhisperTargets) do if now-(row.at or now)>300 then unreachableWhisperTargets[key]=nil end end
    for _,field in ipairs({"syncLimits","recoveryLocateReplies","versionReplyLimits","assignmentSyncAt","lootClassRequests"}) do
        local t=self[field]
        for key,at in pairs(t or {}) do if type(at)=="number" and now-at>300 then t[key]=nil end end
    end
    if self.PruneActiveCaches and not self.responseWorldLoading then self:PruneActiveCaches() end
end

local frame = CreateFrame("Frame")
A.events = frame
frame:RegisterEvent("ADDON_LOADED")
frame:RegisterEvent("GROUP_ROSTER_UPDATE")
pcall(frame.RegisterEvent,frame,"PARTY_LEADER_CHANGED")
frame:RegisterEvent("PLAYER_ENTERING_WORLD")
frame:RegisterEvent("PLAYER_LEAVING_WORLD")
frame:RegisterEvent("PLAYER_LOGOUT")
frame:RegisterEvent("CHAT_MSG_ADDON")
frame:RegisterEvent("CHAT_MSG_SYSTEM")
pcall(frame.RegisterEvent, frame, "UNIT_CONNECTION")
pcall(frame.RegisterEvent, frame, "PARTY_LOOT_METHOD_CHANGED")
pcall(frame.RegisterEvent, frame, "BAG_UPDATE_DELAYED")
pcall(frame.RegisterEvent, frame, "CHAT_MSG_LOOT")
pcall(frame.RegisterEvent, frame, "ITEM_DATA_LOAD_RESULT")
pcall(frame.RegisterEvent, frame, "GET_ITEM_INFO_RECEIVED")
for _,event in ipairs({"LOOT_OPENED","LOOT_READY","LOOT_CLOSED","LOOT_SLOT_CLEARED","OPEN_MASTER_LOOT_LIST"}) do pcall(frame.RegisterEvent,frame,event) end
for _, event in ipairs({"TRADE_SHOW", "TRADE_CLOSED", "TRADE_REQUEST_CANCEL","TRADE_ACCEPT_UPDATE","TRADE_PLAYER_ITEM_CHANGED","TRADE_TARGET_ITEM_CHANGED","TRADE_MONEY_CHANGED","UI_INFO_MESSAGE","UI_ERROR_MESSAGE"}) do pcall(frame.RegisterEvent, frame, event) end
frame:SetScript("OnEvent", function(_, event, ...)
    if A.DiagnosticEvent then A:DiagnosticEvent(event,(event=="UI_INFO_MESSAGE" or event=="UI_ERROR_MESSAGE") and (...) or nil) end
    if A.TradeEvent and (event:match("^TRADE_") or event=="UI_INFO_MESSAGE" or event=="UI_ERROR_MESSAGE" or event=="BAG_UPDATE_DELAYED") then A:TradeEvent(event,...) end
    if A.LootConfigurationEvent then A:LootConfigurationEvent(event,...) end
    if A.LootEvent then A:LootEvent(event, ...) end
    if event == "ADDON_LOADED" then
        if (...) ~= addonName then return end
        NauseRaidToolsDB = NauseRaidToolsDB or {}
        NauseRaidToolsDB.history = NauseRaidToolsDB.history or {}
        A:InitStorage()
        local addFilter = ChatFrameUtil and ChatFrameUtil.AddMessageEventFilter or ChatFrame_AddMessageEventFilter
        if type(addFilter) == "function" then addFilter("CHAT_MSG_SYSTEM", hideDuplicateWhisperError) end
        local ok,registered=A.Client:Call("C_ChatInfo.RegisterAddonMessagePrefix",PREFIX)
        if not ok or registered==false then A:Print("Addon communication API unavailable. Use Settings > Advanced > Help & Diagnostics; live communication is unconfirmed.") end
        A:RefreshRoster()
    elseif event == "CHAT_MSG_ADDON" then A:Receive(...)
    elseif event == "CHAT_MSG_SYSTEM" then missingWhisperPlayer((...), A.Client:Uptime())
    elseif event == "UNIT_CONNECTION" and next(unreachableWhisperTargets) then
        local unit, connected = ...
        if not (issecretvalue and issecretvalue(connected)) and (connected == true or connected == 1) then
            local name = A:Name(unit)
            if name then unreachableWhisperTargets[whisperKey(name)] = nil end
        end
    elseif event == "ITEM_DATA_LOAD_RESULT" or event == "GET_ITEM_INFO_RECEIVED" then
        if A.ItemDataLoaded then A:ItemDataLoaded(...) end
    elseif event == "PARTY_LOOT_METHOD_CHANGED" then A:SyncGameMaster()
    elseif event == "PLAYER_LOGOUT" or event == "PLAYER_LEAVING_WORLD" then
        -- Accepted responses are already in authoritative state. Save them
        -- before the world transition, without expensive wire encoding.
        -- A zone change retains the pending batch for PLAYER_ENTERING_WORLD;
        -- a reload resumes the saved state under normal recovery rules.
        if A.PersistSession then A:PersistSession() end
        if A.PersistPeerSession then A:PersistPeerSession() end
        A.responseWorldLoading=true
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PARTY_LEADER_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        if event=="PLAYER_ENTERING_WORLD" then
            A.responseWorldLoading=false
            if A.state then A.responsePopupDeferred=true end
        end
        if A:IsSoloTest() and A.Client:InGroup() then A.demo, A.state = nil, nil end
        A:RefreshRoster()
        if A.RefreshAssignmentBackups then A:RefreshAssignmentBackups() end
        if A.RefreshRaidHelperComparison then A:RefreshRaidHelperComparison() end
        if A.RefreshPrePullCheck then A:RefreshPrePullCheck() end
        A:SyncGameMaster()
        A.Client:Call("C_Timer.After",1, function() A:RequestSync() end)
    end
end)
local elapsed, syncElapsed, voteElapsed = 0, 0, 0
frame:SetScript("OnUpdate", function(_, dt)
    local profile,row,started,sampleDue
    if A.performanceRecording then
        sampleDue=voteElapsed+dt>=1
        if sampleDue or elapsed+dt>=0.10 or syncElapsed+dt>=30 or (A.pendingResponseBatch and not A.responseWorldLoading) then
            profile,row,started=A:BeginPerformanceScheduler()
        end
    end
    if A.pendingResponseBatch and not A.responseWorldLoading then A:FlushResponseBatch(false) end
    elapsed, syncElapsed, voteElapsed = elapsed + dt, syncElapsed + dt, voteElapsed + dt
    if voteElapsed >= 1 then
        voteElapsed = 0
        A:FlushResponseBatch(true)
        if A.RefreshRecoveryAuthority and A.state and not A.demo then
            local before,pending,manual=A.leader,A.recoveryPending,A.manualRecovery
            A:RefreshRecoveryAuthority()
            if before~=A.leader or pending~=A.recoveryPending or manual~=A.manualRecovery then
                A:CheckRecoveryRoster()
                if A.Render then A:Render() end
            end
        end
        if A.TickRecovery then A:TickRecovery() end
        if A.recoveryPending and A.recovery and A.ui and A.ui.status and not A.nrtBuildingUI then
            A.ui.status:SetText(A:RecoveryProgressText())
        end
        if A.RenderRecoveryPreview and not A.nrtBuildingUI and A.ui and A.ui.settingsHub and A.ui.settingsHub:IsShown()
            and A.settingsPage=="Session" then A:RenderRecoveryPreview() end
        if not A.recoveryPending then
            A:SyncGameMaster()
            A:TickResponsePopups()
            A:TickResponses()
            A:TickVoting()
            A:TickLoot()
            A:TickWarnings()
            if A.SendRecoveryBallots then A:SendRecoveryBallots() end
        end
        if A.TickHistorySync then A:TickHistorySync() end
        if A.TickLocalArchiveCompaction then A:TickLocalArchiveCompaction() end
        A:TickCouncilVotes()
        if A.TickPendingPersonalResponses then A:TickPendingPersonalResponses() end
        A:TickResponseEligibility()
        if A.TickTierGoals then A:TickTierGoals() end
        A:TickEquipmentSnapshot()
        A:NetworkQueueStats() -- retain transport metrics for Diagnostics only
        if not A.nrtBuildingUI and A.ui and A.ui.main and A.ui.voting and (A.ui.main:IsVisible() or A.ui.voting:IsVisible()) then
            A:RenderVotingClock()
        end
    end
    if elapsed >= 0.10 then
        elapsed = 0
        A:RefreshLoadedItemData()
        A:ServiceCorpseActions()
        A:PumpSender()
        if A.backgroundRenderPending and not A.nrtBuildingUI then
            A.backgroundRenderPending=nil
            if A.Render then A:Render() end
        end
    end
    if syncElapsed >= 30 then
        syncElapsed = 0
        A:PruneNetworkMemory()
        -- Periodic recovery also catches a lost final event with no later gap.
        A:RequestSync(true)
    end
    if started then A:EndPerformanceScheduler(profile,row,started) end
    if sampleDue then A:TickPerformanceMonitor() end
end)
