local root=...
local count=0;local function check(v,m) count=count+1;assert(v,m) end
local function near(a,b) return math.abs(a-b)<.001 end
-- Native-style font objects: these expose actual points/flags, unlike the light UI fixture.
local env={};env._G=env;setmetatable(env,{__index=_G})
local fontWrites,fontObjectWrites=0,0
local function font(size,flags)
 local f={font={"FixtureFont.ttf",size or 12,flags or ""},color={1,1,1}}
 function f:GetFont() return table.unpack(self.font) end
 function f:SetFont(path,points,style) fontWrites=fontWrites+1;self.font={path,points,style or ""};return true end
 function f:SetFontObject(source) fontObjectWrites=fontObjectWrites+1;if type(source)=="string" then source=env[source] end;self.font={source:GetFont()};self.color=source.color end
 function f:GetTextColor() return table.unpack(self.color) end
 function f:SetTextColor(r,g,b,alpha) self.color={r,g,b,alpha or 1} end
 function f:GetObjectType() return "FontString" end
 return f
end
env.CreateFont=function() return font() end;env.STANDARD_TEXT_FONT="FixtureFont.ttf"
env.GameFontNormal=font(12);env.GameFontSmall=font(10)
local db={displayPreferences={}};env.NauseRaidToolsDB=db
local a={me="First-Realm",allWindowFrames={}}
function a:DisplayPreferences() local p=db.displayPreferences[self.me] or {};db.displayPreferences[self.me]=p;return p end
assert(loadfile(root.."/NauseRaidTools/TextSize.lua","t",env))("NauseRaidTools",a)
local label=font(12,"OUTLINE");local small=font(8);a:TrackAddonText(label);a:TrackAddonText(small)
local button={label=font(10),normal=env.GameFontSmall,highlight=env.GameFontSmall,disabled=env.GameFontSmall}
function button:GetFontString() return self.label end
for _,kind in ipairs({"Normal","Highlight","Disabled"}) do
 button["Get"..kind.."FontObject"]=function(self) return self[kind:lower()] end
 button["Set"..kind.."FontObject"]=function(self,value) if type(value)=="string" then value=env[value] end;self[kind:lower()]=value;self.label.font={value:GetFont()};self.label.color=value.color end
end
a:TrackAddonText(button.label);a:TrackAddonButton(button)
check(a:UITextSize()=="Normal" and select(2,label:GetFont())==12 and select(2,small:GetFont())==8,"normal changed existing point sizes")
check(a:SetUITextSize("Large") and near(select(2,label:GetFont()),13.8),"large size not applied")
for _,kind in ipairs({"Normal","Highlight","Disabled"}) do
 local object=button[kind:lower()];check(object~=env.GameFontSmall and near(select(2,object:GetFont()),11.5),"button state not privately sized")
end
check(select(2,env.GameFontSmall:GetFont())==10,"shared game font changed")
check(select(3,label:GetFont())=="OUTLINE","outline lost")
for i=1,20 do
 check(a:SetUITextSize("Small") and near(select(2,label:GetFont()),10.8),"small text compounded")
 check(a:SetUITextSize("Large") and near(select(2,label:GetFont()),13.8),"large text compounded")
 check(a:SetUITextSize("Normal") and select(2,label:GetFont())==12,"normal did not restore base")
end
check(not a:SetUITextSize("Huge") and a:UITextSize()=="Normal","invalid size persisted")
button.label:SetTextColor(.2,.8,.3,1)
a:SetUITextSize("Large");check(select(1,button.label:GetTextColor())==.2 and select(2,button.label:GetTextColor())==.8,"personal response colour lost when font changed")
label:SetFont("AnotherFont.ttf",11,"THICKOUTLINE")
check(near(select(2,label:GetFont()),12.65) and select(3,label:GetFont())=="THICKOUTLINE","dynamic renderer reset text size")
label:SetFontObject(env.GameFontNormal);check(near(select(2,label:GetFont()),13.8),"font-object change reset size")
local custom=font(13,"OUTLINE");button:SetNormalFontObject(custom)
check(near(select(2,button.label:GetFont()),14.95) and select(2,custom:GetFont())==13,"custom response font doubled or source changed")
a.me="Second-Realm";check(a:UITextSize()=="Normal","another character inherited preference")
a:ApplyUITextSize();check(select(2,label:GetFont())==12,"character switch did not restore text")
a:SetUITextSize("Small");a.me="First-Realm";a:ApplyUITextSize()
check(a:UITextSize()=="Large" and near(select(2,label:GetFont()),13.8),"character preference lost")
-- Stable window focus/hide refreshes do no tree traversal or native font writes.
local scans=0
local tree={}
function tree:GetChildren() scans=scans+1;return end
function tree:GetRegions() return end
function tree:CreateFontString() return font(13) end
a.allWindowFrames={tree};a:ApplyUITextSize()
local oldScans,oldWrites,oldObjects=scans,fontWrites,fontObjectWrites
for i=1,100 do a:ApplyUITextSize() end
check(scans==oldScans and fontWrites==oldWrites and fontObjectWrites==oldObjects,"unchanged layer refresh rescanned or reapplied fonts")
local later=tree:CreateFontString();check(near(select(2,later:GetFont()),14.95),"late-created text did not inherit size")
a:SetUITextSize("Normal");check(select(2,later:GetFont())==13 and scans==oldScans+1,"size change failed to discover/resize fonts")
local before=fontWrites;a:SetUITextSize("Normal");check(fontWrites==before,"unchanged text-size selection rewrote fonts")
local second={GetChildren=function() scans=scans+1 end,GetRegions=function() end}
a.allWindowFrames[2]=second;oldScans=scans;a:ApplyUITextSize()
check(scans==oldScans+1,"new root rescanned existing windows")
-- Full addon: control, profile isolation, unchanged geometry/loot state, and larger help rows.
local make=assert(loadfile(root.."/qa/softres/improvements_client.lua"))(root,root)
local full,e,s=make("Leader-Realm")
function full:Name(unit) if unit=="player" then return self.me end end
e.IsInGroup=function() return false end;e.IsInRaid=function() return false end
full:ShowSettings();full:SelectSettingsPage("Display");local u=full.ui
local sent=#full.sent;local width,height,scale=u.settingsHub:GetWidth(),u.settingsHub:GetHeight(),u.settingsHub:GetScale()
check(u.textSizePicker:GetText()=="Normal","Display picker missing default")
check(full:SaveProfile("Text Preferences Separate"),"profile fixture")
local function equal(left,right)
 if type(left)~=type(right) then return false end
 if type(left)~="table" then return left==right end
 for key,value in pairs(left) do if not equal(value,right[key]) then return false end end
 for key in pairs(right) do if left[key]==nil then return false end end
 return true
end
local setup=full.Copy(full:RaidSettings());local profile=full.Copy(e.NauseRaidToolsDB.profiles["Text Preferences Separate"])
local function choose(value)
 u.textSizePicker:GetScript("OnClick")();local callback=u.settingsDropdown.action;full:CloseSettingsDropdown();callback(value)
end
choose("Large")
check(full:UITextSize()=="Large" and u.textSizePicker:GetText()=="Large","picker did not save")
check(u.settingsHub:GetWidth()==width and u.settingsHub:GetHeight()==height and u.settingsHub:GetScale()==scale,"text size scaled whole window")
check(equal(full:RaidSettings(),setup) and equal(e.NauseRaidToolsDB.profiles["Text Preferences Separate"],profile),"text preference changed raid settings/profile")
check(not full.state and not s.session and not full.demo and #full.sent==sent,"text preference created/sent session")
local large=false
for _,p in ipairs(u.settingsPositions) do if p.object.nrtSettingsHelp==true and p.object:GetHeight()==46 then large=true end end
check(large,"large settings help retained two-line bounds")
choose("Small");check(full:UITextSize()=="Small","small picker")
check(full:LoadProfile("Text Preferences Separate")~=false and full:UITextSize()=="Small","loading raid profile changed text size")
choose("Normal")
for _,p in ipairs(u.settingsPositions) do if p.object.nrtSettingsHelp==true then check(p.object:GetHeight()==32,"normal help spacing not restored") end end
local previous=full.UITextSize;full.me="Alt-Realm";check(full:UITextSize()=="Normal","UI preference leaked to alt")
full.me="Leader-Realm"
print("Text sizes: "..count.." checks passed; fonts, all button states, no compounding, dynamic fonts, per-character/profile isolation, geometry and help spacing")
