local _,A=...
local scales={Small=.90,Normal=1,Large=1.15}
local fonts,buttons,clones={},{},{}
local discoveredRoots={}
local appliedSize
local serial=0
local function valid(value) return type(value)=="number" and value==value and value>=5 and value<=72 end
function A:UITextSize()
    local db=NauseRaidToolsDB;local prefs=db and db.displayPreferences
    prefs=type(prefs)=="table" and prefs[self.me or "local"]
    local size=type(prefs)=="table" and prefs.textSize
    return scales[size] and size or "Normal"
end
function A:UITextScale() return scales[self:UITextSize()] end
local function fontInfo(object)
    if type(object)=="string" then object=_G[object] end
    if not object or type(object.GetFont)~="function" then return end
    local path,size,flags=object:GetFont()
    if type(path)=="string" and valid(size) then return path,size,flags or "",object end
end
local function scaled(size) return math.max(math.min(size,9),math.floor(size*A:UITextScale()*100+.5)/100) end
local function apply(record)
    local points=scaled(record.size)
    if record.appliedPath==record.path and record.appliedPoints==points and record.appliedFlags==record.flags then return true end
    local result=record.setFont(record.object,record.path,points,record.flags)
    if result~=false then record.appliedPath,record.appliedPoints,record.appliedFlags=record.path,points,record.flags end
    return result
end
function A:TrackAddonText(object,size)
    if not object or type(object.SetFont)~="function" then return end
    local record=fonts[object]
    if record then return record end
    local path,actual,flags=fontInfo(object)
    if not valid(size) and not actual then return end
    record={object=object,path=path or STANDARD_TEXT_FONT or "Fonts\\FRIZQT__.TTF",size=valid(size) and size or actual,flags=flags or "",setFont=object.SetFont}
    fonts[object]=record
    object.SetFont=function(control,file,points,style)
        if type(file)=="string" and valid(points) then
            record.path,record.size,record.flags=file,points,style or ""
            return apply(record)
        end
        return record.setFont(control,file,points,style)
    end
    if type(object.SetFontObject)=="function" then
        local original=object.SetFontObject
        object.SetFontObject=function(control,font)
            local result=original(control,font)
            local file,points,style=fontInfo(font)
            if file then record.path,record.size,record.flags=file,points,style;record.appliedPoints=nil;apply(record) end
            return result
        end
    end
    apply(record);return record
end
function A:TextSizeFont(font)
    local path,size,flags,source=fontInfo(font)
    if not source or type(CreateFont)~="function" then return font end
    if source.nrtTextSizeSource then source=source.nrtTextSizeSource;path,size,flags=fontInfo(source) end
    local clone=clones[source]
    if not clone then
        serial=serial+1;clone=CreateFont("NauseRaidToolsSizedFont"..serial)
        clone.nrtTextSizeSource=source;clones[source]=clone
    end
    local points=scaled(size)
    local red,green,blue,alpha
    if type(source.GetTextColor)=="function" then red,green,blue,alpha=source:GetTextColor() end
    local signature=table.concat({path,tostring(points),flags,tostring(red),tostring(green),tostring(blue),tostring(alpha)},"\031")
    if clone.nrtTextSizeSignature~=signature then
        clone:SetFontObject(source);clone:SetFont(path,points,flags);clone.nrtTextSizeSignature=signature
    end
    return clone
end
function A:TrackAddonButton(button)
    if not button or buttons[button] then return end
    buttons[button]={}
    for _,kind in ipairs({"Normal","Highlight","Disabled"}) do
        local key="Set"..kind.."FontObject";local getter=button["Get"..kind.."FontObject"];local original=button[key]
        if type(original)=="function" then
            button[key]=function(control,font)
                local path,size,flags,source=fontInfo(font)
                if source and source.nrtTextSizeSource then source=source.nrtTextSizeSource;path,size,flags=fontInfo(source) end
                buttons[button][kind]=source or font
                local label=type(control.GetFontString)=="function" and control:GetFontString()
                local red,green,blue,alpha
                if label and type(label.GetTextColor)=="function" then red,green,blue,alpha=label:GetTextColor() end
                local result=original(control,A:TextSizeFont(source or font))
                if kind=="Normal" and path and type(control.GetFontString)=="function" then
                    local label=control:GetFontString();local record=A:TrackAddonText(label,size)
                    if record then record.path,record.size,record.flags=path,size,flags;record.appliedPoints=nil;apply(record) end
                end
                if type(red)=="number" and type(green)=="number" and type(blue)=="number" then label:SetTextColor(red,green,blue,alpha or 1) end
                return result
            end
            if type(getter)=="function" then
                local font=getter(button)
                if fontInfo(font) then button[key](button,font) end
            end
        end
    end
end
function A:ApplyUITextSize()
    if self.nrtApplyingTextSize or self.nrtBuildingUI then return end
    local size=self:UITextSize();local changed=appliedSize~=size
    self.nrtApplyingTextSize=true
    local visited={}
    local function walk(frame)
        if not frame or visited[frame] then return end;visited[frame]=true
        if type(frame.GetObjectType)=="function" then
            local kind=frame:GetObjectType()
            if kind=="FontString" or kind=="EditBox" then A:TrackAddonText(frame)
            elseif kind=="Button" or kind=="CheckButton" then A:TrackAddonButton(frame) end
        end
        if type(frame.GetRegions)=="function" then for _,region in ipairs({frame:GetRegions()}) do if region:GetObjectType()=="FontString" then A:TrackAddonText(region) end end end
        if not frame.nrtTextCreationHook and type(frame.CreateFontString)=="function" then
            frame.nrtTextCreationHook=true;local original=frame.CreateFontString
            frame.CreateFontString=function(parent,...)
                local label=original(parent,...);A:TrackAddonText(label);return label
            end
        end
        if type(frame.GetChildren)=="function" then for _,child in ipairs({frame:GetChildren()}) do walk(child) end end
    end
    local function discover(frame)
        if frame and (changed or not discoveredRoots[frame]) then walk(frame);discoveredRoots[frame]=true end
    end
    for _,frame in ipairs(self.allWindowFrames or {}) do discover(frame) end
    if self.ui then discover(self.ui.settingsDropdown) end
    -- Newly created controls apply the current size when tracked. Existing
    -- controls only need a bulk update when the selected size actually changes.
    if changed then
        for _,record in pairs(fonts) do apply(record) end
        for button,states in pairs(buttons) do
            for kind,font in pairs(states) do button["Set"..kind.."FontObject"](button,font) end
        end
    end
    appliedSize=size;self.nrtApplyingTextSize=nil
end
function A:SetUITextSize(size)
    if not scales[size] then return false end
    self:DisplayPreferences().textSize=size
    self:ApplyUITextSize()
    if self.ui then
        self.ui.settingsLayoutKey=nil
        self:Render();self:ApplyUITextSize()
        if self.SoftRes and self.SoftRes.Render then self.SoftRes:Render() end
        if self.RenderMyAssignments then self:RenderMyAssignments() end
        if self.RenderRaidChecks then self:RenderRaidChecks() end
    end
    return true
end
