-- One login with the real saved settings: AceDB, Core.lua and Import.lua, on the saved table given (nil: a new install).
-- Returns the fixture, ns and the env; env.FlareUI2_DB is what the game would save (after a PLAYER_LOGOUT).
local function session(sv, first)
  local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
  local env = ui.env
  function env.print(...) print("  chat:", ...) end
  env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, t) print("  chat:", t) end }
  env.C_AddOns = { GetAddOnMetadata = function() return "7.4.5" end, IsAddOnLoaded = function() return false end }
  env.SlashCmdList = {}
  env.GetLocale = function() return "enUS" end
  env.GetBuildInfo = function() return "1.16", "12345" end
  env.GetCurrentRegion = function() return 1 end
  env.GetCurrentRegionName = function() return "US" end
  env.GetRealmName = function() return "Forever" end
  env.UnitFactionGroup = function() return "Alliance" end
  env.UnitNameUnmodified = function() return "Alba" end
  env.UnitClass = function() return "Mage", "MAGE" end
  env.UnitRace = function() return "Human", "Human" end
  env.strlenutf8 = string.len
  env.UnitLevel = function() return 34 end
  env.UnitGUID = function() return "Player-1" end
  env.canaccessvalue = function() return true end
  env.securecallfunction = function(cb, ...) return cb(...) end
  env.date = os.date
  env.geterrorhandler = function() return function(e) print("  ERR", e) end end
  local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), LoadedLocale = function() return "enUS" end,
    GameFonts = { OnLoad = function() end }, ShowDialog = function() end, AskProfileReload = function() end }
  local function load(p) ui:load(p, ns) end
  load("Libs/LibStub/LibStub.lua") load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua") load("Libs/AceDB-3.0/AceDB-3.0.lua")
  local lem = env.LibStub:NewLibrary("FlareEditMode", 1)
  lem.IsInEditMode = function() return false end lem.RegisterCallback = function() end
  load("Core.lua") load("Shared.lua")
  env.FlareUI2_DB = sv
  load("Import.lua")
  ui:emit("ADDON_LOADED", "FlareUI")
  return ui, ns, env
end
return session
