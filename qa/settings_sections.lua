local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Lead-Realm");a:BuildUI();local u=a.ui
-- Native SetShown dispatches OnHide; the lightweight frame fixture needs that behaviour here.
for _,g in ipairs(u.settingsSections) do g.body.SetShown=function(f,v) if v then f:Show() else f:Hide() end end end
local count=0;local function check(v,m) count=count+1;assert(v,m) end
local function click(b) b:GetScript("OnClick")(b) end
local function group(title)
 for _,g in ipairs(u.settingsSections) do if g.title:GetText()==title then return g end end
 error("missing section: "..title)
end
local function top(f) local _,_,_,_,y=f:GetPoint();return -y end
local function roundtrip(g,openTable,key,content)
 g.header.Click=function(b) click(b) end
 local expanded=content:GetHeight();local first=top(g.header)
 local shown=g.body:IsShown();check(shown,"initial section closed")
 click(g.header)
 check(not g.body:IsShown(),"body remained visible after collapse")
 check(content:GetHeight()<expanded,"collapse did not reduce scroll extent")
 if openTable then check(not openTable[key],"open state not changed") end
 click(g.arrow)
 check(g.body:IsShown(),"arrow did not reopen section")
 check(content:GetHeight()==expanded,"height drift after reopening")
 check(top(g.header)==first,"header position drift")
end
for _,name in ipairs({"Session","Raid Tools","Council","Alerts","Announcements","Display","Profiles","Advanced"}) do
 a:SelectSettingsPage(name)
 local groups={};for _,g in ipairs(u.settingsSections) do if g.parent==u.settingsPages[name].content then groups[#groups+1]=g end end
 check(#groups>0,name.." has no collapsible headers")
 table.sort(groups,function(x,y) return x.position.y<y.position.y end)
 for _,g in ipairs(groups) do
  check(g.header:GetHeight()==36 and g.arrow:GetWidth()==34,"inconsistent header dimensions")
  roundtrip(g,nil,nil,u.settingsPages[name].content)
  for _,p in ipairs(g.entries) do
   check(p.object._parent==g.body,"control escaped section body: "..name)
  end
 end
 for _,g in ipairs(groups) do click(g.header) end
 check(u.settingsPages[name].content:GetHeight()==#groups*46,"folded headers retained dead space")
 for _,g in ipairs(groups) do click(g.header) end
end
-- The SoftRes row is installed after the base Settings builder; it must still fold with Test Modes.
a:SelectSettingsPage("Advanced");local test=group("Test Modes")
check(u.softResTest._parent==test.body and u.lootCouncilTest._parent==test.body,"late test control not grouped")
check(u.settingsResync._parent==group("Session Recovery").body,"resync outside recovery")
check(u.settingsVersions._parent==group("Addon Versions").body,"versions outside section")
check(u.settingsDiagnostics._parent==group("Diagnostics").body,"diagnostics outside section")
-- Dynamic member controls and Voting Rules must retain their positions across membership changes.
a:SelectSettingsPage("Council")
local council=e.NauseRaidToolsDB.raidSetup.council
for name in pairs(council) do council[name]=nil end
for i=1,40 do council["Member"..i.."-Realm"]=true end
a:LayoutSettings()
local membership=group("Council Membership");local rules=group("Voting Rules")
check(u.councilRowsShown==40,"large council not rendered")
check(u.councilRows[40].memberPicker._parent==membership.body,"last member outside body")
check(top(rules.header)>top(membership.header)+membership.body:GetHeight(),"voting overlaps members")
roundtrip(membership,nil,nil,u.settingsPages.Council.content)
click(membership.header)
council=e.NauseRaidToolsDB.raidSetup.council
for name in pairs(council) do council[name]=nil end
council["One-Realm"]=true;a:LayoutSettings()
check(not membership.body:IsShown() and u.councilRowsShown<=2,"membership update reopened collapsed section")
click(membership.header)
check(not u.councilRows[40].memberPicker:IsShown(),"removed member reappeared")
local height=u.settingsPages.Council.content:GetHeight()
for i=1,10 do a:LayoutSettings() end
check(height==u.settingsPages.Council.content:GetHeight(),"dynamic council height drift")
-- Clamp scroll after shortening a page; keep choices and toggle values untouched.
a:SelectSettingsPage("Raid Tools")
local raid=u.settingsPages["Raid Tools"].content;local scroll=u.settingsScrolls["Raid Tools"]
scroll:SetVerticalScroll(99999)
local before=a:AutoInviteSettings().enabled
click(group("Raid Readiness").header)
check(scroll:GetVerticalScroll()<=math.max(0,raid:GetHeight()-scroll:GetHeight()),"stale scroll offset")
check(a:AutoInviteSettings().enabled==before,"folding changed auto invite")
click(group("Raid Readiness").header)
-- Existing accordion pages use the same constructor, and the docked preview can fold too.
a:SelectSettingsPage("Loot Configuration")
for _,key in ipairs({"collection","rules"}) do roundtrip(u.lootConfigGroups[key],u.lootConfigOpen,key,u.settingsPages["Loot Configuration"].content) end
a:SelectSettingsPage("Responses")
for _,key in ipairs({"timing","raid","personal"}) do roundtrip(u.responseSections[key],u.responseSectionOpen,key,u.settingsPages.Responses.content) end
u.responseSections.preview.header.Click=function(b) click(b) end
local viewport=u.settingsScrolls.Responses:GetHeight()
click(u.responseSections.preview.header)
check(not u.responseSections.preview.body:IsShown() and u.settingsScrolls.Responses:GetHeight()>viewport,"preview folding did not return space")
click(u.responseSections.preview.arrow)
check(u.responseSections.preview.body:IsShown() and u.settingsScrolls.Responses:GetHeight()==viewport,"preview did not restore")
-- Collapsing a section closes its dropdown and releases a focused descendant.
a:SelectSettingsPage("Council");local member=u.masterName
member.IsVisible=function() return true end;member.IsEnabled=function() return true end
local cleared=false;member.ClearFocus=function() cleared=true end
e.GetCurrentKeyBoardFocus=function() return member end
member.GetParent=function() return group("Master Looter").body end
a:OpenSettingsDropdown(member,{{"One",1}},function() end)
check(u.settingsDropdown:IsShown(),"test menu not open")
click(group("Master Looter").header)
check(not u.settingsDropdown:IsShown() and cleared,"collapse left menu/focus active")
e.GetCurrentKeyBoardFocus=nil
click(group("Master Looter").header)
-- Resize and cached renders must preserve fold state and fit the full content width.
click(group("Voting Rules").header)
u.settingsHub:SetSize(1100,760);a:LayoutSettings()
check(not rules.body:IsShown() and rules.header:GetWidth()==840,"resize lost section state/width")
a:SelectSettingsPage("Display");a:SelectSettingsPage("Council")
check(not rules.body:IsShown(),"page switch lost fold state")
print("Settings sections: "..count.." checks passed; all pages, repeated folds, late controls, council growth, scroll bounds, focus and resize")
