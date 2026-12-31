local _,A=...
local assetPath="Interface\\AddOns\\NauseRaidTools\\Assets\\Tier"
local slotArt={"Head","Shoulders","Chest","Hands","Legs","Feet","Waist","Wrists","Back"}

local function buildEditor(parent,text,button,settings)
    local editor={parent=parent,rows={},settings=settings}
    local x=settings and 0 or 20
    local top=settings and 0 or 53
    editor.heading=text(parent,"",14,x,-top,452);editor.heading:SetHeight(20);editor.heading:SetShown(not settings)
    editor.help=text(parent,"Select the body slots you want. Tokens can be used for either role's set. Save an empty selection if you do not want tier.",11,x,-top-(settings and 38 or 28),452)
    editor.help:SetHeight(48);editor.help:SetJustifyV("TOP")
    editor.selector=button(parent,"Select tier",x,-top-(settings and 0 or 80),452,function() end)
    A:BindSettingsDropdown(editor.selector,function()
        local choices={}
        for _,id in ipairs(A.tierCatalogOrder) do choices[#choices+1]={A.tierCatalog[id].label,id} end
        return choices
    end,function(id)
        if id==editor.id then return end
        if editor.settings and A:PromptSettingsNavigation("Tier Goals",nil,id) then return end
        A:LoadTierGoalEditor(editor,id)
        if editor.settings then A:RefreshSettingsContext() end
    end,button,452)
    editor.selector:SetShown(settings)
    editor.rowY=top+(settings and 96 or 85)
    -- Stable controls for any supported set of body slots. Only relevant ones
    -- are made visible, and the footer follows the number of rows.
    for i=1,#A.tierInventorySlots do
        local b=button(parent,"",x+((i-1)%3)*154,-editor.rowY-math.floor((i-1)/3)*44,144,function()
            local slot=editor.def and editor.def.slots[i]
            if not slot then return end
            local bit=2^(slot-1)
            editor.mask=editor.mask+(A:TierMaskHas(editor.mask,slot) and -bit or bit)
            A:RenderTierGoalEditor(editor)
            if settings then A:RefreshSettingsContext() end
        end)
        b:SetHeight(36)
        b.slotArt=b:CreateTexture(nil,"ARTWORK")
        b.slotArt:SetSize(34,34);b.slotArt:SetPoint("LEFT",6,0)
        b.selectionArt=b:CreateTexture(nil,"OVERLAY")
        b.selectionArt:SetSize(17,17);b.selectionArt:SetPoint("RIGHT",-6,0)
        local label=b:GetFontString()
        label:ClearAllPoints();label:SetPoint("LEFT",42,0);label:SetPoint("RIGHT",-26,0)
        label:SetJustifyH("LEFT");label:SetMaxLines(1)
        b:Hide();editor.rows[i]=b
    end
    editor.target=text(parent,"",14,x,0,452);editor.target:SetHeight(22)
    editor.feedback=text(parent,"",11,x,0,452);editor.feedback:SetHeight(20)
    editor.postpone=button(parent,settings and "Discard Changes" or "Postpone",x,0,220,function()
        if settings then A:LoadTierGoalEditor(editor,editor.id);A:RefreshSettingsContext()
        else parent:Hide() end
    end)
    editor.save=button(parent,"Save",x+232,0,220,function()
        if settings and editor.savedMask~=A:LocalTierGoal(editor.id) then
            editor.feedback:SetText("Saved goals changed. Discard changes to reload them.");return
        end
        if not editor.id or not A:SaveTierGoal(editor.id,editor.mask) then
            editor.feedback:SetText("Unable to save: character not ready.");return
        end
        editor.feedback:SetText("Tier goals saved.")
        editor.savedMask=editor.mask
        if settings then A:RenderTierGoalEditor(editor);A:RefreshSettingsContext()
        else
            parent:Hide()
            local other=A.ui and A.ui.tierGoalSettings
            if other and other.id==editor.id and other.mask==(other.savedMask or 0) then A:LoadTierGoalEditor(other,editor.id) end
        end
        if A.Render then A:Render() end
    end)
    A:StyleActionButton(editor.save,"primary")
    return editor
end

function A:LoadTierGoalEditor(editor,id)
    if not editor then return end
    local def=self.tierCatalog[id];if not def then return end
    editor.savedMask=self:LocalTierGoal(id)
    editor.id,editor.def,editor.mask=id,def,editor.savedMask or 0
    editor.feedback:SetText("")
    self:RenderTierGoalEditor(editor)
end
function A:RenderTierGoalEditor(editor)
    local def=editor.def;if not def then return end
    local x=editor.settings and 0 or 20
    editor.heading:SetText(def.label)
    editor.selector:SetText(def.label)
    for i,b in ipairs(editor.rows) do
        local slot=def.slots[i]
        b:SetShown(slot~=nil)
        if slot then
            local on=self:TierMaskHas(editor.mask,slot)
            b:SetText(self:TierSlotName(slot))
            b.slotArt:SetTexture(assetPath..(slotArt[slot] or "Generic")..".tga")
            b.slotArt:SetAlpha(on and 1 or .60)
            b.selectionArt:SetTexture(assetPath..(on and "CheckOn" or "CheckOff")..".tga")
            self:SetSelectedButton(b,on)
        end
    end
    local y=editor.rowY+math.ceil(#def.slots/3)*44+8
    editor.target:ClearAllPoints();editor.target:SetPoint("TOPLEFT",x,-y)
    editor.target:SetText("Tier Goal: "..self:TierMaskCount(def.id,editor.mask).."/"..#def.slots.." slots")
    editor.feedback:ClearAllPoints();editor.feedback:SetPoint("TOPLEFT",x,-y-26)
    editor.postpone:ClearAllPoints();editor.postpone:SetPoint("TOPLEFT",x,-y-53)
    editor.save:ClearAllPoints();editor.save:SetPoint("TOPLEFT",x+232,-y-53)
    editor.parent:SetHeight(y+104)
end
function A:BuildTierGoalSettings(u,text,button)
    u.tierGoalSettings=buildEditor(u.settingsPages["Tier Goals"].content,text,button,true)
    self:LoadTierGoalEditor(u.tierGoalSettings,self:CurrentRaidTier() or self.tierCatalogOrder[#self.tierCatalogOrder])
end
function A:BuildTierGoalWindow(u,window,text,button)
    local f=window("NauseRaidToolsTierGoals","Nause Raid Tools  |  Tier Goals",492,352,true)
    u.tierGoalWindow=f
    u.tierGoalEditor=buildEditor(f,text,button,false)
    -- A manual preview uses the same editor, so nothing touches the response UI.
    f:HookScript("OnHide",function() A:CloseSettingsDropdown() end)
end
function A:ShowTierGoals(id, automatic)
    id=id or self:CurrentRaidTier() or self.tierCatalogOrder[#self.tierCatalogOrder]
    if not self.tierCatalog[id] or self:BuildUI()==false then return false end
    local u=self.ui
    if not u or not u.tierGoalWindow then return false end
    self:LoadTierGoalEditor(u.tierGoalEditor,id)
    if u.tierGoalWindow.nrtCollapsed then self:ToggleWindowCollapse(u.tierGoalWindow) end
    u.tierGoalWindow:Show();self:FocusWindow(u.tierGoalWindow)
    return true
end
