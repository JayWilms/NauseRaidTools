local root=...
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local a,e,s=make("Leader-Realm");local count=0;local function check(v,m) count=count+1;assert(v,m) end
function a:Name(unit) if unit=="player" then return self.me end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
a:ShowSettings();a:SelectSettingsPage("Display");local u=a.ui;local f=u.layoutPreview
local function click(b) b:GetScript("OnClick")(b) end
local function choose(mode)
 click(f.modePicker);local menu=u.settingsDropdown
 check(menu and menu:IsShown(),"comparison mode dropdown absent")
 local callback=menu.action;a:CloseSettingsDropdown();callback(mode)
end
local beforeModes={};for _,kind in ipairs({"response","voting","timer"}) do beforeModes[kind]=a:LootWindowLayout(kind) end
local sent=#a.sent;local function noSession() return not a.state and not s.session and not a.demo and not a.groupTest end
for _,kind in ipairs({"response","voting","timer"}) do
 check(u.layoutPreviewButtons[kind]~=nil,"preview button missing")
 click(u.layoutPreviewButtons[kind]);check(f:IsShown() and f.kind==kind and f.mode==beforeModes[kind],"preview did not open current layout")
 local parent,modal=a:WindowModalOwner(f);check(parent==u.settingsHub and modal,"preview ownership")
 local fullWidth
 for _,mode in ipairs({"Full","Compact","Full","Compact"}) do
  choose(mode)
  check(f.title:GetText():find(mode,1,true) and f.modePicker:GetText()==mode,"mode not visible")
  check(f:GetWidth()<=e.UIParent:GetWidth() and f:GetHeight()<=e.UIParent:GetHeight(),"preview outside screen")
  if mode=="Full" then fullWidth=f:GetWidth() else check(f:GetWidth()<fullWidth,"compact preview did not become smaller") end
  for _,object in ipairs(f.objects) do
   if object.nrtPreviewSample then check(not object:GetScript("OnClick"),"sample sends a gameplay action") end
   if object:IsShown() and object._parent==f.surfaces[f.kind..":"..f.mode..":"..#a:ResponseOptions()] then
    local _,_,_,x,y=object:GetPoint()
    check(x>=0 and -y>=0 and -y+object:GetHeight()<=f.canvas:GetHeight(),"preview sample overlapped footer")
   end
  end
  check(a:LootWindowLayout(kind)==beforeModes[kind] and noSession() and #a.sent==sent,"comparison changed real preferences or started/sent test")
 end
 local allocations=#f.objects
 for i=1,10 do choose(i%2==0 and "Compact" or "Full") end
 check(#f.objects==allocations,"repeated comparison kept creating sample frames")
 click(f.close);check(not f:IsShown() and a:LootWindowLayout(kind)==beforeModes[kind],"Close applied preview")
end
-- Apply is explicit, personal, and limited to the selected window.
check(a:ShowLayoutPreview("timer"),"timer preview reopen");choose("Compact");click(f.apply)
check(not f:IsShown() and a:LootWindowLayout("timer")=="Compact","Use This Layout did not save")
check(a:LootWindowLayout("response")==beforeModes.response and a:LootWindowLayout("voting")==beforeModes.voting,"apply changed another window")
check(noSession() and #a.sent==sent,"apply created/sent a session")
-- Cached previews pick up changed labels, colours and option counts.
check(a:ShowLayoutPreview("response"),"response reopen");choose("Full");f:Hide()
local v=a:ResponseOptions()[1];check(a:EditResponse(1,"update",{label="Preview Choice",color=v.color}),"rename fixture")
a:SetPersonalResponseColor(v.id,"ff0000")
check(a:ShowLayoutPreview("response"),"updated response reopen")
local labels=f.responseLabels["response:Full:"..#a:ResponseOptions()..":"..f:GetWidth()]
check(labels and labels[1]:GetText()=="Preview Choice","cached preview retained old label")
check(a:EditResponse(0,"addTransmog"),"extra response fixture")
f:Hide();a:ShowLayoutPreview("response")
check(f:GetHeight()>428,"additional response row clipped")
-- Opening a preview during an SR test does not stop it or change its state.
f:Hide();local confirm=assert(loadfile(root.."/qa/softres/test_catalogue.lua"))(a,e)
check(s:StartTest(),"SR fixture start");check(confirm(s),"SR fixture confirm")
local identity=s.session;local state=a.Encode(s:PublicState());local sentBefore=#a.sent
for _,kind in ipairs({"response","voting","timer"}) do
 a:ShowLayoutPreview(kind);choose("Compact");f:Hide()
 check(s.session==identity and a.Encode(s:PublicState())==state and #a.sent==sentBefore,"preview disturbed active SR state")
end
check(s:StopTest(),"SR fixture cleanup")
-- Invalid kinds do not open a window, and hiding Settings dismisses its preview.
check(not a:ShowLayoutPreview("unknown") and not f:IsShown(),"invalid preview accepted")
a:ShowSettings();a:ShowLayoutPreview("voting");u.settingsHub:Hide();check(not f:IsShown(),"preview orphaned when Settings closed")
print("Layout previews: "..count.." checks passed; three windows, two modes, inert samples, pooling, personal apply, live SR isolation and updated choices")
