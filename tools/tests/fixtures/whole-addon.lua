-- Every module of the addon on a stand-in game: real Core, real settings tables, Edit Mode's library replaced by one
-- that keeps the frames and rows handed to it. For checks across all frames at once (edit-reset-start.lua). A module that needs
-- more of the game than the stand-ins have is skipped (world(opt) returns ui, ns, env, lem).
return function(opt)
  opt = opt or {}
  local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
  local env = ui.env
  local W = getmetatable(env.UIParent)
  local methods = {}
  for k,v in pairs(W) do methods[k]=v end
  W.__index = function(t,k)
    local m = rawget(W,k); if m ~= nil then return m end
    if type(k)=="string" and (k:match("^Set") or k:match("^Get") or k:match("^Is") or k:match("^Enable") or k:match("^Register") or k:match("^Unregister") or k:match("^Add") or k:match("^Update") or k:match("^Create") or k:match("^Clear") or k:match("^Hook") or k:match("^Can") or k:match("^Remove")or k:match("^Unlock")) then return function() end end
  end
  local function auto(name) return setmetatable({}, {__index=function(t,k) local f=function() end; rawset(t,k,f); return f end}) end
  local function enum() return setmetatable({}, {__index=function(t,k) local s=setmetatable({}, {__index=function(_,v) return v end}); rawset(t,k,s); return s end}) end
  env.Enum = enum()
  env.Enum.EditModePresetLayoutsMeta = {NumValues=3}
  local g = getmetatable(env)
  env = setmetatable(env, {__index=function(t,k)
    local v=_G[k]; if v~=nil then return v end
    if type(k)=="string" then
      if k:match("^C_") or k:match("Util$") or k=="HelpTip" or k=="GameEvent" or k=="Settings" then local a=auto(k); rawset(t,k,a); return a end
      if k:match("Button") or k:match("Frame$") then return nil end
      if k:match("^SecureHandler") or k:match("^GameTime") then return function() return 0 end end
      if k:match("^C_") then local a=auto(k); rawset(t,k,a); return a end
      if k:match("^Unit%u") or k:match("^Get%u") or k:match("^Is%u") or k:match("^Set%u") or k:match("^Register%u") or k:match("^Unregister%u") then return function() end end
    end end})
  env.C_AddOns = { GetAddOnMetadata=function() return "7.4.5" end, IsAddOnLoaded=function() return false end, DoesAddOnExist=function() return false end, GetNumAddOns=function() return 0 end }
  env.SlashCmdList={}
  env.print=function(...) if opt.verbose then print("chat",...) end end
  env.DEFAULT_CHAT_FRAME={AddMessage=function() end}
  env.GetLocale=function() return opt.locale or "enUS" end
  env.GetBuildInfo=function() return "1.16","1","x",16001 end
  env.GetCurrentRegion=function() return 1 end env.GetCurrentRegionName=function() return "US" end env.GetRealmName=function() return "F" end
  env.UnitFactionGroup=function() return "Alliance" end env.UnitNameUnmodified=function() return "Alba" end env.UnitName=function() return "Alba" end
  local cls=opt.class or "WARRIOR"
  env.UnitClass=function() return cls,cls,1 end env.UnitClassBase=function() return cls,1 end
  env.UnitRace=function() return "Human","Human" end env.UnitLevel=function() return 34 end env.UnitGUID=function() return "Player-1" end
  env.UnitExists=function(u) return u=="player" end env.UnitIsPlayer=function() return true end
  env.UnitHealth=function() return 80 end env.UnitHealthMax=function() return 100 end env.UnitPower=function() return 50 end env.UnitPowerMax=function() return 100 end env.UnitPowerType=function() return 0,"MANA" end
  env.UnitHealthPercent=function() return 80 end env.UnitPowerPercent=function() return 50 end
  env.UnitXP=function() return 1 end env.UnitXPMax=function() return 2 end
  env.IsInInstance=function() return false,"none" end env.IsInGroup=function() return false end env.IsInRaid=function() return false end
  env.GetNumGroupMembers=function() return 0 end env.GetScreenWidth=function() return 1920 end env.GetScreenHeight=function() return 1080 end
  env.GetInventoryItemLink=function() end env.GetNumShapeshiftForms=function() return 0 end
  env.C_CVar=setmetatable({GetCVar=function() return "0" end,GetCVarBool=function() return false end,GetCVarDefault=function() return "0" end,SetCVar=function() return true end},{__index=function() return function() end end})
  env.GetCVar=env.C_CVar.GetCVar env.GetCVarBool=env.C_CVar.GetCVarBool env.SetCVar=function() end
  env.strlenutf8=string.len env.canaccessvalue=function() return true end env.canaccessallvalues=function() return true end env.issecretvalue=function() return false end
  env.securecallfunction=function(cb,...) return cb(...) end env.securecall=env.securecallfunction
  env.date=os.date env.time=os.time env.format=string.format env.max=math.max env.min=math.min env.floor=math.floor env.ceil=math.ceil env.abs=math.abs
  env.strmatch=string.match env.strfind=string.find env.gsub=string.gsub env.strsub=string.sub env.strlower=string.lower env.strupper=string.upper env.strlen=string.len env.debugstack=function() return "" end env.debugprofilestop=function() return 0 end
  env.tContains=function(t,v) for _,x in pairs(t) do if x==v then return true end end end env.CopyTable=env.CopyTable
  env.Mixin=function(o,...) for _,m in ipairs{...} do for k,v in pairs(m) do o[k]=v end end return o end env.CreateFromMixins=function(...) return env.Mixin({},...) end
  env.GenerateClosure=function(f,...) local a={...} return function(...) return f(unpack(a),...) end end
  env.RAID_CLASS_COLORS=setmetatable({}, {__index=function(t,k) return env.CreateColor(1,1,1,1) end}) env.LOCALIZED_CLASS_NAMES_MALE={}
  env.C_ClassColor={GetClassColor=function() return env.CreateColor(1,1,1,1) end}
  env.PowerBarColor=setmetatable({}, {__index=function() return {r=0,g=0,b=1} end})
  env.FACTION_BAR_COLORS=setmetatable({}, {__index=function() return {r=0,g=0,b=1} end})
  env.ITEM_QUALITY_COLORS=setmetatable({}, {__index=function() return {r=0,g=0,b=1,hex="|cffffffff",color=env.CreateColor(1,1,1,1)} end})
  env.CurveConstants={ScaleTo100={}}
  env.C_CurveUtil={CreateCurve=function() return {SetType=function() end,AddPoint=function() end} end,CreateColorCurve=function() return {SetType=function() end,AddPoint=function() end} end}
  env.C_Texture={GetAtlasInfo=function() return {width=100,height=50,leftTexCoord=0,rightTexCoord=1,topTexCoord=0,bottomTexCoord=1,file=1} end}
  env.C_UIFileAsset={IsKnownFile=function() return true end}
  env.HelpTip={framePool={EnumerateActive=function() return pairs({}) end}} env.C_Container=auto("x") env.C_Container.GetContainerNumSlots=function() return 0 end env.C_QuestLog=auto("x") env.C_QuestLog.GetNumQuestLogEntries=function() return 0,0 end env.C_QuestLog.GetNumQuestWatches=function() return 0 end env.C_NamePlate=auto("x") env.C_NamePlate.GetNamePlates=function() return {} end env.GetNumAutoQuestPopUps=function() return 0 end env.PetHasActionBar=function() end env.issecurevariable=function() return true end env.TooltipDataProcessor=auto("x") env.Constants=enum() env.EditModeSettingDisplayType=enum().x env.C_Timer.NewTimer=env.C_Timer.NewTicker
  env.AuraContainerSortMethod=enum().x env.AuraContainerSortDirection=enum().x env.AuraUtil={AuraUpdateChangedType={Buff=1,Dispel=2}}
  env.AnchorUtil={FlowDirection={Left=1,Right=2,Up=3,Down=4},FlowLayoutAxis={Horizontal=1,Vertical=2}}
  env.hooksecurefunc=(function(old) return function(t,k,c) if type(t)=="string" then t,k,c=env,t,k end if t[k]==nil then t[k]=function() end end return old(t,k,c) end end)(env.hooksecurefunc) env.WorldFrame=env.CreateFrame("Frame","WorldFrame") env.NUM_CHAT_WINDOWS=1 env.NUM_ACTIONBAR_BUTTONS=12
  env.geterrorhandler=function() return function(e) print("ERR",e) end end
  env.EventRegistry=setmetatable({}, {__index=function() return function() end end})
  env.EditModeManagerFrame=env.CreateFrame("Frame","EditModeManagerFrame",env.UIParent) env.EditModeManagerFrame:Hide()
  env.EditModeManagerFrame.registeredSystemFrames={}
  for _,n in ipairs{"PlayerFrame","TargetFrame","FocusFrame","PetFrame","PartyFrame","CompactRaidFrameContainer","CompactRaidFrameManager","BossTargetFrameContainer","PlayerCastingBarFrame","BuffFrame","DebuffFrame","AlertFrame","GroupLootContainer","UIWidgetTopCenterContainerFrame","MinimapCluster","Minimap","ObjectiveTrackerFrame","MainStatusTrackingBarContainer","TotemFrame","LootFrame","ChatFrame1","GameTooltipDefaultContainer","TargetFrameToT","EditModeSystemSettingsDialog","MainActionBar","MultiBarBottomLeft"} do
    if not rawget(env,n) then local f=env.CreateFrame("Frame",n,env.UIParent); f.IsProtected=function() return false end end end
  local ns = { }
  ns.LoadedLocale=function() return "enUS" end
  local function load(p) local ok,e=pcall(ui.load,ui,p,ns); if not ok and opt.verbose~=false then print("LOAD",p,e) end return ok end
  if opt.locale then load("Locales/Locale.lua") load("Locales/"..opt.locale..".lua") else ns.L=setmetatable({}, {__index=function(_,k) return k end}) end
  ns.GameFonts={OnLoad=function() end}
  load("Libs/LibStub/LibStub.lua") load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua") load("Libs/AceEvent-3.0/AceEvent-3.0.lua") load("Libs/AceDB-3.0/AceDB-3.0.lua") load("Libs/AceTimer-3.0/AceTimer-3.0.lua") load("Libs/AceHook-3.0/AceHook-3.0.lua")
  local media=env.LibStub:NewLibrary("LibSharedMedia-3.0",1)
  media.LOCALE_BIT_western=1 media.LOCALE_BIT_ruRU=2 media.LOCALE_BIT_koKR=4 media.LOCALE_BIT_zhCN=8 media.LOCALE_BIT_zhTW=16 media.LOCALE_MASK=1 media.MediaType={STATUSBAR="statusbar",BORDER="border",FONT="font",BACKGROUND="background",SOUND="sound"}
  function media:Fetch(k,n) return (k or "").."/"..(n or "d") end function media:IsValid(_,n) return type(n)=="string" end function media:Register() end function media:HashTable() return {} end
  function media:List(k) return {"FlareUI Dark","FlareUI Thin","FlareUI Thick","Blizzard"} end media.RegisterCallback=function() end
  local lem=env.LibStub:NewLibrary("FlareEditMode",1)
  lem.SettingType={Dropdown=0,Slider=1,Checkbox=2,ColorPicker=10,Divider="divider",Expander="expander",Buttons="buttons",Button="button"}
  lem.frames,lem.callbacks,lem.frameSelections,lem.systems,lem.fbuttons={}, {}, {}, {}, {}
  lem.layout="Modern"
  function lem:IsInEditMode() return ui.editing==true end function lem:GetActiveLayoutName() return self.layout end function lem:GetActiveLayout() return 1 end
  function lem:AddFrame(f,cb,def,name) local r={frame=f,cb=cb,default=def,name=name}; self.frames[#self.frames+1]=r; self.frames[f]=r; self.frameSelections[f]=env.CreateFrame("Frame",nil,f) end
  function lem:AddFrameSettings(f,s) if self.frames[f] then self.frames[f].settings=s end end
  function lem:ExtendFrameSettings(f,x) local r=self.frames[f]; if not (r and r.settings) then return false end; local old=r.settings
    r.settings=function(o) local l=type(old)=="function" and old(o) or old; local rows=type(x)=="function" and x(o) or x; for _,v in ipairs(rows or {}) do l[#l+1]=v end return l end return true end
  function lem:AddFrameSettingsButtons(f,b) self.fbuttons[f]=self.fbuttons[f] or {} for _,x in ipairs(b) do table.insert(self.fbuttons[f],x) end end
  function lem:AddFrameSettingsButton(f,b) self:AddFrameSettingsButtons(f,{b}) end
  function lem:AddSystemSettings(id,s,sub) self.systems[#self.systems+1]={id=id,sub=sub,settings=s} end
  function lem:RegisterCallback(e,cb) self.callbacks[e]=self.callbacks[e] or {} table.insert(self.callbacks[e],cb) if e=="layout" then pcall(cb,self.layout,1) end end
  function lem:GetFrameSettings(f) local r=self.frames[f]; if not r then return end if type(r.settings)=="function" then r.settings=r.settings(f) end return r.settings end
  for _,m in ipairs{"SetFrameSnapper","SetFramePinnable","AddSelectionArea","RefreshFrameSettings","RefreshOpenSettings","SetPaused","EnableFrameSetting","DisableFrameSetting","AddSystemSettingsButtons","SelectFrame"} do lem[m]=function() end end
  function lem:Defer() return false end function lem:GetFrameName(f) return self.frames[f] and self.frames[f].name end
  env.FlareUI2_DB=opt.sv
  local files={} local on=false
  for line in io.lines("FlareUI.toc") do line=line:gsub("\r",""); if not line:match("^#") and line:match("%.lua$") then line=line:gsub("\\","/"); if line=="Core.lua" then on=true end if on and not line:match("^Settings/") and line~="Launcher.lua" and line~="TaintWatch.lua" and line~="SayLog.lua" and line~="Compat.lua" then files[#files+1]=line end end end
  for _,p in ipairs(files) do load(p) end
  ui:emit("ADDON_LOADED","FlareUI")
  local p=ns.db and ns.db.profile
  if not p then error("no db") end
  if opt.setup then opt.setup(p,ns,env,ui) end
  return ui,ns,env,lem
end
