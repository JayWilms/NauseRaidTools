local _,A=...
local unpack=unpack or table.unpack
local function number(v) return type(v)=="number" and v==v and math.abs(v)<1000000 end
-- Equivalent single-target and group ranks, highest first.
local groupBuffs={
    kings={class=true,ranks={{20217,25898,21177}}},
    might={class=true,ranks={{25291,25916,21177},{19838,25782,21177}}},
    wisdom={class=true,ranks={{25290,25918,21177},{19854,25894,21177}}},
    fortitude={ranks={{10938,21564,17029},{10937,21562,17028}}},
    spirit={ranks={{27841,27681,17029}}},
    mark={ranks={{9885,21850,17026},{9884,21849,17021}}},
    intellect={ranks={{10157,23028,17020}}},
}
local function spellKnown(self,id)
    local ok,known=self.Client:Call("C_SpellBook.IsSpellKnown",id)
    return ok and known==true
end
local function manaCost(self,id)
    local ok,costs=self.Client:Call("C_Spell.GetSpellPowerCost",id)
    if not ok or type(costs)~="table" then return end
    for _,entry in ipairs(costs) do
        if entry.type==0 and number(entry.cost) and entry.cost>0 then return entry.cost end
    end
end
function A:BuffReminderGroupCast(key)
    local buff=groupBuffs[key]
    if not buff or (not buff.class and not self.Client:IsForever()) then return end
    for _,rank in ipairs(buff.ranks) do
        local singleID,groupID,reagentID=unpack(rank)
        if spellKnown(self,singleID) then
            if not spellKnown(self,groupID) then return end
            local ok,count=self.Client:Call("C_Item.GetItemCount",reagentID)
            if not ok or not number(count) or count<1 then return end
            local single,group=manaCost(self,singleID),manaCost(self,groupID)
            if single and group then
                return {id=groupID,threshold=math.max(2,math.floor(group/single)+1),class=buff.class}
            end
            return
        end
    end
end
local function spellName(self,id)
    local ok,spell=self.Client:Call("C_Spell.GetSpellName",id)
    if not ok then ok,spell=self.Client:Call("GetSpellInfo",id) end
    if ok and type(spell)=="string" and spell~="" and not spell:find("[|%c]") then return spell end
end
function A:BuffReminderClickBinding(target,key)
    local unit=target.unit
    if type(unit)~="string" or not (unit=="player" or unit:match("^party[1-4]$") or unit:match("^raid%d+$")) or self:Name(unit)~=target.name then return end
    local buff=self.assignmentBuffDefinitions[key]
    local definition=buff and buff.effect
    if not definition or not definition.provider then return end
    local id=(definition.nameIDs or definition.ids)[1]
    local spell=spellName(self,id)
    if not spell then return end
    -- A secure macro supplies the combat guard independently of addon event timing.
    local cast="/cast [nocombat,@"..unit..",help,nodead] "
    local group=target.groupCast
    local groupSpell=group and spellName(self,group.id)
    local binding={unit=unit,name=target.name,macro=cast..spell}
    if groupSpell then
        local groupTarget=group.class and unit or "player"
        binding.groupMacro="/cast [nocombat,@"..groupTarget..",help,nodead] "..groupSpell
        binding.groupCast=group
        binding.groupCount=target.groupCount
        binding.key=key
    end
    return binding
end
function A:HideBuffReminderClicks()
    if self.Client:Combat() then return end
    local host=self.buffReminderClickHost;if not host then return end
    self.Client:Call("UnregisterStateDriver",host,"visibility")
    for _,button in ipairs(host.buttons) do button:SetAttribute("type1",nil);button:SetAttribute("macrotext1",nil);button:Hide() end
    host:Hide();self.buffReminderClickGeometry=nil
end
function A:PositionBuffReminderClicks()
    if self.Client:Combat() or self.buffReminderPositioning then return end
    local f=self.ui and self.ui.buffReminders
    if not f or not f:IsShown() or f.nrtCollapsed==true or not self:BuffRemindersAllowed(self.buffReminderSettingsCache) then self:HideBuffReminderClicks();return end
    if type(self.Client:Get("RegisterStateDriver"))~="function" or type(self.Client:Get("UnregisterStateDriver"))~="function" or type(self.Client:Get("C_Macro.RunMacroText"))~="function" then self:HideBuffReminderClicks();return end
    local left,top=f.scroll:GetLeft(),f.scroll:GetTop();local scale=f:GetEffectiveScale()/UIParent:GetEffectiveScale()
    if not number(left) or not number(top) or not number(scale) or scale<=0 then return end
    local board=self:AssignmentBoard();if not board or board.epoch~=f.reportEpoch or board.revision~=f.reportRevision then self:HideBuffReminderClicks();return end
    local geometry=table.concat({left,top,f:GetWidth(),f:GetHeight(),f.scroll:GetWidth(),f.scroll:GetHeight(),f.scroll:GetVerticalScroll(),f:GetFrameLevel(),scale,board.epoch,board.revision},":")
    if geometry==self.buffReminderClickGeometry then return end
    self.buffReminderPositioning=true
    local host=self.buffReminderClickHost
    if not host then
        -- Independent secure root: never parent or anchor protected actions to an NRT window.
        -- Absolute positions are updated only out of combat, so normal window chrome stays unprotected.
        local ok,frame=pcall(CreateFrame,"Frame","NauseRaidToolsBuffClickHost",UIParent,"SecureHandlerStateTemplate")
        if not ok then self.buffReminderPositioning=nil;return end
        host=frame;host.buttons={};host:EnableMouse(false);self.buffReminderClickHost=host
    end
    local ok,result=self.Client:Call("RegisterStateDriver",host,"visibility","[combat] hide; show")
    if not ok or result==false then self.buffReminderPositioning=nil;return end
    host:SetFrameStrata(f:GetFrameStrata());host:SetFrameLevel(f:GetFrameLevel()+80)
    local viewportBottom=top-f.scroll:GetHeight();local count=0
    for _,visual in ipairs(f.rows) do
        local binding=visual.binding
        if visual:IsShown() and binding then
            local rowTop=visual:GetTop();local height=visual:GetHeight()
            if number(rowTop) and rowTop<=top+.1 and rowTop-height>=viewportBottom-.1 then
                count=count+1;local button=host.buttons[count]
                if not button then
                    local created;created,button=pcall(CreateFrame,"Button",nil,host,"SecureActionButtonTemplate")
                    if not created then break end
                    host.buttons[count]=button;button:RegisterForClicks("LeftButtonUp");button:SetAttribute("useOnKeyDown",false)
                    button:EnableMouseWheel(true);button:SetScript("OnMouseWheel",function(_,delta)
                        if not A.Client:Combat() then f.scroll:GetScript("OnMouseWheel")(f.scroll,delta);A.buffReminderClickGeometry=nil;A:PositionBuffReminderClicks() end
                    end)
                    button:SetHighlightTexture("Interface/Buttons/WHITE8X8");button:GetHighlightTexture():SetVertexColor(.25,.28,.32,.3)
                    button:SetScript("PreClick",function(b)
                        if A.Client:Combat() then return end
                        local current=A:AssignmentBoard()
                        if not A:BuffRemindersAllowed() or not current or current.epoch~=b.boardEpoch or current.revision~=b.boardRevision or A:Name(b.nativeUnit)~=b.targetName then
                            b:SetAttribute("type1",nil);b:SetAttribute("macrotext1",nil)
                        elseif b.binding.groupMacro then
                            local currentCast=A:BuffReminderGroupCast(b.binding.key)
                            local useGroup=not A.buffReminderGroupStale and currentCast and
                                currentCast.id==b.binding.groupCast.id and b.binding.groupCount>=currentCast.threshold
                            b:SetAttribute("macrotext1",useGroup and b.binding.groupMacro or b.binding.macro)
                        end
                    end)
                end
                button.nativeUnit=binding.unit;button.targetName=binding.name;button.boardEpoch=board.epoch;button.boardRevision=board.revision
                button.binding=binding
                button:SetAttribute("unit",binding.unit);button:SetAttribute("type1","macro");button:SetAttribute("macrotext1",binding.macro)
                button:SetFrameStrata(f:GetFrameStrata());button:SetFrameLevel(f:GetFrameLevel()+81)
                button:ClearAllPoints();button:SetPoint("TOPLEFT",UIParent,"TOPLEFT",left*scale,-UIParent:GetHeight()+rowTop*scale)
                button:SetSize(f.scroll:GetWidth()*scale,height*scale);button:Show()
            end
        end
    end
    for index=count+1,#host.buttons do local b=host.buttons[index];b:SetAttribute("type1",nil);b:SetAttribute("macrotext1",nil);b:Hide() end
    host:Show();self.buffReminderClickGeometry=geometry;self.buffReminderPositioning=nil
end
