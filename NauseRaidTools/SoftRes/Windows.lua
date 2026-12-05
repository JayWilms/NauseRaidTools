local _, namespace = ...
local S = namespace.SoftRes or namespace
local A=S.base
local function label(f,x,y,w)
    local l=f:CreateFontString(nil,"OVERLAY","GameFontNormal");l:SetPoint("TOPLEFT",x,y);l:SetWidth(w);l:SetJustifyH("LEFT");return l
end
local function window(name,title,w,h)
    local f=S:CreateUIFrame("Frame",name,UIParent,"BasicFrameTemplateWithInset")
    f:SetSize(w,h);f:SetPoint("CENTER");f:SetClampedToScreen(true);f:SetMovable(true);f:EnableMouse(true);f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart",f.StartMoving);f:SetScript("OnDragStop",f.StopMovingOrSizing)
    if f.TitleText then f.TitleText:SetText(title) end
    table.insert(UISpecialFrames,name);return f
end
local function button(f,text,x,y,w,fn)
    local b=S:CreateUIFrame("Button",nil,f,"UIPanelButtonTemplate");b:SetSize(w,26);b:SetPoint("TOPLEFT",x,y);b:SetText(text)
    b:SetScript("OnClick",function() local ok,why=fn();if why then S:Print(why) end;S:Render() end);return b
end
function S:CreateRosterRow(parent,index)
    local frame=self:CreateUIFrame("Frame",nil,parent);A:StyleDataRow(frame,index)
    local row={index=index,frame=frame,name=self:UILabel(frame,"",8,-12,176),state=self:UILabel(frame,"",0,-9,104),items={}}
    row.name:SetHeight(32);row.name:SetMaxLines(2)
    row.state:SetHeight(34);row.state:SetMaxLines(2)
    row.empty=self:UILabel(frame,"No Reservations",188,-12,300);self:SetTextRole(row.empty,"muted")
    row.line=frame:CreateTexture(nil,"ARTWORK");row.line:SetPoint("BOTTOMLEFT",0,0);row.line:SetPoint("BOTTOMRIGHT",0,0);row.line:SetHeight(1);row.line:SetColorTexture(.15,.16,.18,.65)
    for n=1,6 do
        local item=self:CreateUIFrame("Button",nil,frame);row.items[n]=item
        item:SetSize(230,28)
        item.icon=item:CreateTexture(nil,"ARTWORK");item.icon:SetPoint("LEFT",0,0);item.icon:SetSize(24,24)
        item.text=self:UILabel(item,"",32,-5,165);item.text:SetHeight(20);item.text:SetWordWrap(false);item.text:SetMaxLines(1)
        item.quantity=self:UILabel(item,"",0,-5,30);item.quantity:ClearAllPoints();item.quantity:SetPoint("RIGHT",0,0);item.quantity:SetJustifyH("RIGHT");self:SetTextRole(item.quantity,"heading")
        item:SetScript("OnClick",function(b) S:ShowItemDetails(b,b.itemID) end)
        item:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        item:SetScript("OnHide",function(b) if GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(b) then GameTooltip:Hide() end end)
        item:EnableMouseWheel(true);item:SetScript("OnMouseWheel",function(_,delta)
            local scroll=S.sessionSetup and S.sessionSetup.scroll;local handler=scroll and scroll:GetScript("OnMouseWheel");if handler then handler(scroll,delta) end
        end)
    end
    frame:EnableMouseWheel(true);frame:SetScript("OnMouseWheel",function(_,delta)
        local scroll=S.sessionSetup and S.sessionSetup.scroll;local handler=scroll and scroll:GetScript("OnMouseWheel");if handler then handler(scroll,delta) end
    end)
    return row
end
function S:LayoutRosterTable(f)
    local width=f:GetWidth()-62;local nameWidth=math.max(160,math.min(220,math.floor(width*.225)))
    local itemX=nameWidth+12;local statusWidth=104;local statusX=width-statusWidth
    local available=statusX-12-itemX;local scale=A.UITextScale and A:UITextScale() or 1
    local columns=math.max(1,math.min(3,math.floor((available+12)/(200*scale+12))))
    local slotWidth=(available-(columns-1)*12)/columns
    f.rosterColumns=columns
    local function at(object,x,y,w,h)
        object:ClearAllPoints();object:SetPoint("TOPLEFT",x,-y);if w then object:SetWidth(w) end;if h then object:SetHeight(h) end
    end
    if f.tableHeadings then
        at(f.tableHeadings[1],20,278,nameWidth,20);at(f.tableHeadings[2],20+itemX,278,available,20);at(f.tableHeadings[3],20+statusX,278,statusWidth,20)
    end
    local y=0
    for _,row in ipairs(f.rows or {}) do
        local shown=row.playerName~=nil;row.frame:SetShown(shown)
        if shown then
            local lines=math.max(1,math.ceil((row.groupCount or 0)/columns));local height=math.max(48,lines*32+16)
            at(row.frame,0,y,width,height);at(row.name,8,12,nameWidth-16,32);at(row.state,statusX,9,statusWidth,34)
            at(row.empty,itemX,12,available,24)
            for i,item in ipairs(row.items) do
                at(item,itemX+((i-1)%columns)*(slotWidth+12),8+math.floor((i-1)/columns)*32,slotWidth,28)
                item.text:SetWidth(math.max(40,slotWidth-32-(item.reserveCount and item.reserveCount>1 and 34 or 0)))
            end
            y=y+height
        end
    end
    f.content:SetWidth(width);f.content:SetHeight(math.max(1,y))
    if f.scroll then
        local offset=math.max(0,math.min(f.scroll:GetVerticalScroll(),math.max(0,y-f.scroll:GetHeight())))
        f.scroll:SetVerticalScroll(offset);if A.RefreshScrollChrome then A:RefreshScrollChrome(f.scroll,math.max(0,y-f.scroll:GetHeight()),offset) end
    end
end
function S:RenderSessionSetup()
    local f=self.sessionSetup;if not f or not f:IsShown() then return false end
    if not self:IsHost() then f:Hide();return false end
    if self.LayoutManagerWindow then self:LayoutManagerWindow(f) end
    local s=self.session;local instances={}
    for name in pairs(s.selectedInstances or {}) do instances[#instances+1]=name end;table.sort(instances)
    f.status:SetText(self:ColoredText(s.locked and "Locked" or "Open",s.locked and "attention" or "ready").."  ·  "..self:ReservationSummary(s).."  ·  Host: "..self:PlayerText(s.owner))
    f.scope:SetText(#instances>0 and table.concat(instances,", ") or s.raidName or "Saved session")
    f.lock:SetText(s.locked and "Unlock reservations" or "Lock reservations");f.lock:SetEnabled(not s.round)
    if f.announce then f.announce:SetText(self.test and "Preview SR Info" or "Post SR Instructions") end
    local consumed={}
    for _,award in ipairs(s.history or {}) do if award.consumed then consumed[award.winner]=(consumed[award.winner] or 0)+1 end end
    local function missing(name) return math.max(0,self:ReservationLimit(s,name)-#(s.reserves[name] or {})-(consumed[name] or 0)) end
    local all,seen={},{};local total,submitted,offlineCount,incomplete=0,0,0,0
    for name in pairs(s.reserves) do all[#all+1]=name;seen[name]=true end
    for name in pairs(A.roster) do
        if not seen[name] then all[#all+1]=name end
        total=total+1;if s.reserves[name] then submitted=submitted+1 end
        if missing(name)>0 then incomplete=incomplete+1 end
    end
    table.sort(all);local names={};local filter=self.rosterFilter or "All"
    for _,name in ipairs(all) do
        local _,offline=self:PlayerPresentation(name)
        if A.roster[name] and offline then offlineCount=offlineCount+1 end
        if filter=="All" or (filter=="Missing" and A.roster[name] and missing(name)>0)
            or (filter=="Submitted" and s.reserves[name]~=nil) or (filter=="Offline" and offline) then names[#names+1]=name end
    end
    f.summary:SetText(self:ColoredText(submitted.."/"..total.." Submitted","ready").."   ·   "..self:ColoredText(incomplete.." Incomplete",incomplete>0 and "attention" or "muted").."   ·   "..self:ColoredText(offlineCount.." Offline","muted"))
    for _,control in ipairs(f.filters) do control:SetEnabled(true);if A.SetSelectedButton then A:SetSelectedButton(control,control.filter==filter) end end
    for i=1,math.max(#f.rows,#names) do
        local row=f.rows[i]
        if not row then row=self:CreateRosterRow(f.content,i);f.rows[i]=row end
        local name=names[i];local picks=name and s.reserves[name];row.playerName=name
        local color,offline;if name then color,offline=self:PlayerPresentation(name) end
        row.name:SetText(name and self:DisplayPlayerName(name) or "");row.name:SetTextColor(color and color.r or .90,color and color.g or .91,color and color.b or .93)
        local remaining=name and missing(name) or 0
        local limit=name and self:ReservationLimit(s,name) or s.limit
        local used=name and math.min(limit,#(picks or {})+(consumed[name] or 0)) or 0
        local primary=remaining>0 and (remaining.." Missing") or (used.."/"..limit)
        local secondary=name and (not A.roster[name] and "Not in Group" or offline and "Offline" or (consumed[name] or 0)>0 and (consumed[name].." Awarded") or remaining>0 and (used.."/"..limit.." Submitted") or "Submitted") or ""
        if offline or (name and not A.roster[name]) then secondary=self:ColoredText(secondary,"muted") end
        row.state:SetText(name and (primary.."\n"..secondary) or "")
        self:SetTextRole(row.state,remaining>0 and "attention" or "ready")
        local groups,byID={},{}
        for _,id in ipairs(picks or {}) do
            if not byID[id] then byID[id]={id=id,count=0};groups[#groups+1]=byID[id] end
            byID[id].count=byID[id].count+1
        end
        row.groupCount=#groups;row.empty:SetShown(name~=nil and #groups==0)
        row.empty:SetText((name and (consumed[name] or 0)>0) and "No Active Reservations" or "No Reservations")
        for n,item in ipairs(row.items) do
            local group=groups[n];local id=group and group.id
            if item.itemID~=id and GameTooltip and GameTooltip.IsOwned and GameTooltip:IsOwned(item) then GameTooltip:Hide() end
            item.itemID=id;item.reserveCount=group and group.count;item:SetShown(id~=nil);item.text:SetText(id and self:ReservationItemText(id) or "")
            item.quantity:SetText(group and group.count>1 and ("x"..group.count) or "");item.quantity:SetShown(group~=nil and group.count>1)
            local ok,icon;if id then ok,icon=A.Client:Call("C_Item.GetItemIconByID",id) end
            item.icon:SetTexture(ok and icon or "Interface/Icons/INV_Misc_QuestionMark")
        end
    end
    self:LayoutRosterTable(f);f.empty:SetShown(#names==0)
    f.empty:SetText(filter=="Missing" and "Everyone has filled their reservation slots." or "No players match this filter.")
    f.page:SetText(#names.." players shown · Click an item for details")
    local max=math.max(0,f.content:GetHeight()-f.scroll:GetHeight())
    f.scroll:SetVerticalScroll(math.min(f.scroll:GetVerticalScroll(),max));A:RefreshScrollChrome(f.scroll)
    return true
end
-- Connection events do not change reservation/session revisions. Coalesce a
-- native roster burst after the base addon has refreshed its roster, then sleep.
local overviewEvents=CreateFrame("Frame");S.overviewEvents=overviewEvents
local overviewQueued=false
local function cancelOverviewRefresh() overviewQueued=false;overviewEvents:SetScript("OnUpdate",nil) end
for _,event in ipairs({"GROUP_ROSTER_UPDATE","PARTY_LEADER_CHANGED","PLAYER_ENTERING_WORLD","UNIT_CONNECTION"}) do pcall(overviewEvents.RegisterEvent,overviewEvents,event) end
overviewEvents:SetScript("OnEvent",function(_,event,unit)
    local f=S.sessionSetup;if not f or not f:IsShown() then return end
    if event=="UNIT_CONNECTION" and unit~="player" and (type(unit)~="string" or not (unit:match("^raid%d+$") or unit:match("^party[1-4]$"))) then return end
    if overviewQueued then return end
    overviewQueued=true
    local elapsed=0
    overviewEvents:SetScript("OnUpdate",function(_,dt)
        elapsed=elapsed+dt;if elapsed<.1 then return end
        cancelOverviewRefresh();S:RenderSessionSetup()
    end)
end)
local setup=S.ShowPugSetup
function S:ShowPugSetup(limit)
    if not self.session then
        local ok,why=setup(self,limit)
        if ok then
            if self.setup.TitleText then self.setup.TitleText:SetText("Nause Raid Tools - SR Setup") end
            if not self.setup.resume then self.setup.resume=button(self.setup,"Resume saved session",20,-480,230,function() return S:Command("resume") end) end
        end
        return ok,why
    end
    if not self:IsHost() then return false,"Only the hosting raid leader can open SoftRes Setup." end
    if self.setup then self.setup:Hide() end
    if not self.sessionSetup then
        local f=window("NausePugSessionSetup","Nause Raid Tools - SR Setup",850,650);self.sessionSetup=f
        self:InstallManagerNavigation(f,"Overview")
        f.scope=self:UILabel(f,"",20,-92,810,true);f.scope:SetHeight(30);f.scope:SetMaxLines(2)
        f.status=self:UILabel(f,"",20,-128,810)
        f.summary=self:UILabel(f,"",20,-157,810)
        f.lock=button(f,"Lock reservations",20,-188,154,function() return S:Command(S.session.locked and "unlock" or "lock") end)
        f.lock:SetBackdropBorderColor(.75,.57,.18,1)
        button(f,"My Reservations",184,-188,154,function() S:ShowBrowser();return true end)
        f.import=button(f,"Import Softres.it",348,-188,154,function() return S:ShowImport() end)
        f.refresh=button(f,"Sync session",512,-188,154,function() return S:Command("sync") end)
        f.announce=button(f,"Post SR Instructions",676,-188,154,function() return S:AnnounceSession() end)
        f.announce:SetScript("OnEnter",function(b)
            if not GameTooltip then return end
            GameTooltip:SetOwner(b,"ANCHOR_RIGHT");GameTooltip:AddLine(S.test and "Preview SoftRes Instructions" or "Post SoftRes Instructions",1,.82,.35)
            GameTooltip:AddLine("Includes selected content, reserves per player, open/locked status and the relevant whisper commands.",1,1,1,true)
            GameTooltip:AddLine(S.test and "Test mode: previews in your chat only." or (A.Client:InRaid() and "Posts to Raid chat." or "Posts to Party chat."),.65,.75,.85,true)
            GameTooltip:Show()
        end)
        f.announce:SetScript("OnLeave",function() if GameTooltip then GameTooltip:Hide() end end)
        self:UISection(f,-226)
        f.filters={}
        for i,name in ipairs({"All","Missing","Submitted","Offline"}) do
            local b=button(f,name,20+(i-1)*125,-239,115,function() S.rosterFilter=name;f.scroll:SetVerticalScroll(0);return true end)
            b.filter=name;f.filters[i]=b
        end
        f.announceMissing=button(f,"Announce Missing SRs",540,-239,290,function() return S:AnnounceMissingReservations() end)
        f.tableHeadings={self:UILabel(f,"Player",20,-278,176,true),self:UILabel(f,"Reserved Items",208,-278,470,true),self:UILabel(f,"Status",704,-278,104,true)}
        f.scroll=A:CreateScrollFrame(f);f.scroll:SetPoint("TOPLEFT",20,-302);f.scroll:SetSize(788,236)
        f.content=self:CreateUIFrame("Frame",nil,f.scroll);f.content:SetSize(788,1);f.scroll:SetScrollChild(f.content);f.rows={}
        f.empty=self:UILabel(f,"",30,-300,750)
        f.page=self:UILabel(f,"",20,-548,810);f.page:SetTextColor(.60,.63,.68)
        self:UISection(f,-578)
        local reopen=self:UILabel(f,"/nrt softres reopens your session window.",20,-604,600)
        self:SetTextRole(reopen,"muted")
        local endRun=button(f,"End Session",650,-596,180,function() S:ShowConfirmation("NAUSE_SR_END_RUN");return true end)
        endRun:SetBackdropBorderColor(.50,.25,.25,1)
        f:HookScript("OnShow",function() S:RenderSessionSetup() end)
        f:HookScript("OnHide",cancelOverviewRefresh)
    end
    local shown=self.sessionSetup:IsShown();self.sessionSetup:Show()
    if shown then self:RenderSessionSetup() end
    return true
end
function S:ImportSessionCurrent()
    return self:IsHost() and self.importSessionID==self.session.id
end
function S:PreviewImport()
    if not self:ImportSessionCurrent() then return false,"Session changed. Reopen the import window." end
    local text=self.importUI.input:GetText()
    if text:match("^%s*https?://") then
        self.importPreview=nil;self.importError="This is a website link. Copy the full Gargul export text from Softres.it instead.";self.importNotice=nil
        self:RenderImport();return false,self.importError
    end
    local preview,why=self:Preview(text,self.session,function(name) return A:Resolve(name) end)
    self.importPreview=preview;self.importError=why;self.importNotice=nil
    self:RenderImport();return preview~=nil,why
end
function S:ApplyImport()
    if not self:ImportSessionCurrent() then return false,"Session changed. Reopen the import window." end
    local count=self.importPreview and #self.importPreview.rows or 0
    local ok,why=self:ApplyPreview(self.session,self.importPreview)
    if ok then
        self.importPreview=nil;self.importUI.input:SetText("");self:Publish()
        self.importNotice="Imported reservations for "..count.." player"..(count==1 and "." or "s.")
    end
    self.importError=why;self:RenderImport();return ok,why
end
function S:RenderImport()
    local f=self.importUI;if not f then return end
    if not self:ImportSessionCurrent() then self.importPreview=nil;f:Hide();return end
    local p=self.importPreview;local hasText=f.input:GetText():find("%S")~=nil
    f.placeholder:SetShown(not hasText);f.review:SetEnabled(hasText)
    local lines={};local summary="Paste the export above, then choose Review Import."
    local role="muted"
    if self.importNotice then summary=self.importNotice;role="ready"
    elseif self.importError then summary=self.importError;role="attention"
    elseif p then
        local picks=0;for _,row in ipairs(p.rows) do picks=picks+#row.items end
        summary=#p.rows.." player"..(#p.rows==1 and "" or "s").." | "..picks.." reservation"..(picks==1 and "" or "s").." | "..#p.issues.." issues"
        role=#p.issues>0 and "attention" or "ready"
        if self.session.locked then summary=summary.." | Unlock reservations before importing.";role="attention"
        elseif p.revision~=self.session.revision then summary="Reservations changed. Choose Review Import again.";role="attention"
        elseif #p.rows==0 then summary="No matching reservations found in this export.";role="attention" end
        for _,issue in ipairs(p.issues) do lines[#lines+1]="Cannot import: "..issue end
        for _,row in ipairs(p.rows) do
            local counts,order={},{};for _,id in ipairs(row.items) do if not counts[id] then order[#order+1]=id;counts[id]=0 end;counts[id]=counts[id]+1 end
            local items={};for _,id in ipairs(order) do items[#items+1]=self:ReservationItemText(id)..(counts[id]>1 and " x"..counts[id] or "") end
            lines[#lines+1]=self:DisplayPlayerName(row.player)..(row.replaces and " - Replaces current picks" or " - New reservations").."\n"..(#items>0 and table.concat(items,", ") or "No reservations (clears this player's picks)")
        end
    end
    f.summary:SetText(summary);self:SetTextRole(f.summary,role)
    f.output:SetText(#lines>0 and table.concat(lines,"\n\n") or "The player and item preview will appear here.")
    local measured=f.output:GetStringHeight();f.child:SetHeight(math.max(1,type(measured)=="number" and measured+16 or #lines*48))
    A:RefreshScrollChrome(f.outputScroll);A:RefreshScrollChrome(f.inputScroll)
    f.apply:SetEnabled(p~=nil and #p.rows>0 and #p.issues==0 and p.revision==self.session.revision and not self.session.locked)
end
function S:ShowImport()
    if not self:IsHost() then return false,"Only the hosting raid leader can import reservations." end
    if not self.importUI then
        local f=window("NausePugImport","Nause Raid Tools | Import Reservations",720,600);self.importUI=f
        f.pasteHeading=label(f,20,-48,680);f.pasteHeading:SetText("1. Paste Export");f.pasteHeading:SetFontObject("GameFontNormalLarge")
        f.instructions=label(f,20,-76,680);f.instructions:SetHeight(36)
        f.instructions:SetText("Copy the full Gargul export from Softres.it, then paste it below. Paste export text, not the website link.")
        f.inputPanel=S:CreateUIFrame("Frame",nil,f,"BackdropTemplate");f.inputPanel:SetPoint("TOPLEFT",20,-120);f.inputPanel:SetSize(680,130)
        A:StylePanel(f.inputPanel);f.inputPanel:SetBackdropColor(.025,.028,.035,1);f.inputPanel:SetBackdropBorderColor(.43,.46,.51,1)
        local scroll=S:CreateUIFrame("ScrollFrame",nil,f.inputPanel,"UIPanelScrollFrameTemplate");f.inputScroll=scroll
        scroll:SetPoint("TOPLEFT",10,-10);scroll:SetSize(640,110)
        f.input=S:CreateUIFrame("EditBox",nil,scroll);f.input:SetSize(632,110);f.input:SetMultiLine(true);f.input:SetFontObject("ChatFontNormal");f.input:SetAutoFocus(false);f.input:SetMaxLetters(65536)
        f.input:SetTextColor(.90,.91,.93);if A.TrackAddonText then A:TrackAddonText(f.input) end;scroll:SetScrollChild(f.input)
        f.placeholder=label(f.inputPanel,12,-12,620);f.placeholder:SetText("Click here and press Ctrl+V to paste your export.");f.placeholder:SetTextColor(.57,.61,.67)
        f.inputPanel:EnableMouse(true);f.inputPanel:SetScript("OnMouseDown",function() f.input:SetFocus() end)
        scroll:SetScript("OnMouseDown",function() f.input:SetFocus() end)
        f.input:SetScript("OnEscapePressed",function(e) e:ClearFocus() end)
        f.input:SetScript("OnCursorChanged",function(_,x,y,width,height)
            if type(y)~="number" or type(height)~="number" then return end
            local offset=scroll:GetVerticalScroll();local top=-y
            if top<offset then scroll:SetVerticalScroll(math.max(0,top))
            elseif top+height>offset+scroll:GetHeight() then scroll:SetVerticalScroll(math.max(0,top+height-scroll:GetHeight())) end
            A:RefreshScrollChrome(scroll)
        end)
        f.input:SetScript("OnTextChanged",function() S.importPreview=nil;S.importError=nil;S.importNotice=nil;S:RenderImport() end)
        f.review=button(f,"Review Import",20,-266,170,function() f.input:ClearFocus();return S:PreviewImport() end)
        f.clear=button(f,"Clear Text",200,-266,120,function() S.importPreview=nil;S.importError=nil;S.importNotice=nil;f.input:SetText("");scroll:SetVerticalScroll(0);S:RenderImport();return true end)
        f.reviewHeading=label(f,20,-310,680);f.reviewHeading:SetText("2. Review Reservations");f.reviewHeading:SetFontObject("GameFontNormalLarge")
        f.summary=label(f,20,-338,680);f.summary:SetHeight(32)
        f.outputPanel=S:CreateUIFrame("Frame",nil,f,"BackdropTemplate");f.outputPanel:SetPoint("TOPLEFT",20,-378);f.outputPanel:SetSize(680,138)
        A:StylePanel(f.outputPanel);f.outputPanel:SetBackdropColor(.04,.045,.055,1)
        local out=S:CreateUIFrame("ScrollFrame",nil,f.outputPanel,"UIPanelScrollFrameTemplate");f.outputScroll=out;out:SetPoint("TOPLEFT",10,-8);out:SetSize(640,122)
        f.child=S:CreateUIFrame("Frame",nil,out);f.child:SetSize(632,1);out:SetScrollChild(f.child);f.output=label(f.child,0,0,628);f.output:SetWordWrap(true)
        f.help=label(f,20,-526,680);f.help:SetHeight(24);self:SetTextRole(f.help,"muted")
        f.help:SetText("Import replaces picks for listed players only. Everyone else's reservations stay unchanged.")
        f.apply=button(f,"Import Reservations",20,-558,330,function() return S:ApplyImport() end)
        button(f,"Close",370,-558,330,function() f:Hide();return true end)
        f:HookScript("OnHide",function() f.input:ClearFocus() end)
    end
    if self.importSessionID~=self.session.id then self.importPreview=nil;self.importError=nil;self.importNotice=nil;self.importUI.input:SetText("") end
    self.importSessionID=self.session.id;self:RenderImport();self.importUI:Show();return true
end
function S:ShowResults()
    if not self:IsHost() then return false,"Only the hosting raid leader can open Roll Results." end
    self:RenderLeaderRolls(true);return true
end
-- Replace the legacy all-in-one entry point. Raiders retain their own browser.
function S:Show()
    if self.ui then self.ui:Hide() end
    if A:IsLeader() then return self:ShowPugSetup() end
    self:ShowBrowser();return true
end
local confirm=S.ConfirmPugSetup
function S:ConfirmPugSetup(...)
    local ok,why=confirm(self,...)
    if ok then self:ShowPugSetup() end
    return ok,why
end
local render=S.Render
function S:Render(...)
    render(self,...);self:RenderSessionSetup();self:RenderImport()
end
local command=S.Command
function S:Command(text)
    if text:match("^%s*resume%s*$") then
        local ok,why=command(self,text);if ok then self:ShowPugSetup() end;return ok,why
    end
    return command(self,text)
end
