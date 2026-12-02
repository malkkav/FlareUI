-- Run from the repository root: luajit tools/tests/settings-loaded-gate.lua
-- Blizzard's settings at login (Malkkav 11-29, "settings reset after reload or login"): FlareUI holds every
-- write of a Blizzard setting until the game has loaded its own (VARIABLES_LOADED and
-- PLAYER_ENTERING_WORLD), the In Combat plates don't take the game's loading for the player's choice,
-- and /fui cvarlog notes who wrote what.

-- 1. The gate: held until both events (in either order) and a moment after; later calls run at once
local function Gate(first, second)
    local ui, ns = dofile("tools/tests/fixtures/core.lua")(nil, function(_, ns) ns.keepSettingsHeld = true end)
    local ran = 0
    ns.AfterSettingsLoaded(function() ran = ran + 1 end)
    assert(not ns.SettingsReady() and ran == 0, "nothing runs before the game's settings load")
    ui:emit(first)
    -- (PLAYER_ENTERING_WORLD alone starts the give-up wait, which flushing would run at once)
    if first == "VARIABLES_LOADED" then ui:flushTimers() end
    assert(ran == 0, "one event alone is not enough (" .. first .. ")")
    ui:emit(second)
    ui:flushTimers()
    assert(ns.SettingsReady() and ran == 1, "both events: the held call runs once")
    ns.AfterSettingsLoaded(function() ran = ran + 1 end)
    assert(ran == 2, "after that, calls run at once")
end
Gate("VARIABLES_LOADED", "PLAYER_ENTERING_WORLD")
Gate("PLAYER_ENTERING_WORLD", "VARIABLES_LOADED")

-- no VARIABLES_LOADED seen (it came before FlareUI listened): the held calls run anyway after the wait
do
    local ui, ns = dofile("tools/tests/fixtures/core.lua")(nil, function(_, ns) ns.keepSettingsHeld = true end)
    local ran = false
    ns.AfterSettingsLoaded(function() ran = true end)
    ui:emit("PLAYER_ENTERING_WORLD")
    ui:flushTimers()
    assert(ran and ns.SettingsReady(), "the give-up wait runs them")
end

-- 2. In Combat plates: the game's own CVAR_UPDATE while it loads keeps In Combat (Deathcomz)
do
    local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
    local env = ui.env
    local db = { enemyInCombat = true }
    ns.db.profile.nameplates = db
    ns.db.global = ns.db.global or {}
    local held = {}
    ns.Tweaks = { ForcedCVars = function() return held end }
    local cv = { nameplateShowEnemies = "1", nameplateShowFriendlyPlayers = "0", nameplateShowFriendlyNpcs = "0",
                 nameplateShowFriendlyPlayerMinions = "0" }
    env.GetCVar = function(key) return cv[key] end
    env.GetCVarBool = function(key) return cv[key] == "1" end
    env.SetCVar = function(key, value) cv[key] = tostring(value) end
    local ready = false
    local queue = {}
    ns.SettingsReady = function() return ready end
    ns.AfterSettingsLoaded = function(fn) if ready then fn() else queue[#queue + 1] = fn end end
    ns.Nameplates = { MigrateProfile = function() end, PartsFor = function() end, ComboAllowed = function() return false end }
    local NP = ns.Nameplates
    ui:load("Modules/NameplateExtras.lua", ns)
    ns.modules.NameplateExtras:Init()
    assert(cv.nameplateShowEnemies == "1" and held.combatPlates == nil, "nothing written before the game loads its settings")
    ui:emit("CVAR_UPDATE", "nameplateShowEnemies", "1")
    assert(db.enemyInCombat == true, "the game's own loading is not the player's choice")
    ready = true
    for _, fn in ipairs(queue) do fn() end
    assert(cv.nameplateShowEnemies == "0" and held.combatPlates == "1", "then In Combat holds the plates off")
    cv.nameplateShowEnemies = "1"
    ui:emit("CVAR_UPDATE", "nameplateShowEnemies", "1")
    assert(db.enemyInCombat == true, "after loading, a switch flipped outside FlareUI doesn't change In Combat either")
end

-- 3. The settings log: writes with their writer, the game's changes, chat font sizes, then the window
do
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local ns = { db = { global = {} } }
    local cv = {}
    env.SetCVar = function(key, value) cv[key] = value end
    env.C_CVar = { SetCVar = function(key, value) cv[key] = value end, GetCVar = function(key) return cv[key] end }
    env.debugstack = function() return "[Interface/AddOns/FlareUI/PerfTrace.lua]:1: in function\n[Interface/AddOns/FlareUI/Modules/Tweaks.lua]:1290: in function 'ApplyCamera'\n" end
    env.canaccessvalue = function() return true end
    local chat = ui.env.CreateFrame("Frame")
    function chat:SetFont() end
    env.ChatFrame1, env.NUM_CHAT_WINDOWS = chat, 1
    local shown
    ns.Perf = { ShowText = function(_, text) shown = text end }
    ui:load("PerfTrace.lua", ns)
    ui:emit("PLAYER_LOGIN")
    env.SetCVar("cameraZoomSpeed", "50")
    ui:emit("CVAR_UPDATE", "nameplateShowEnemies", "1")
    env.ChatFrame1:SetFont("font", 12)
    ns.SettingsLog.Command()
    assert(shown:find("PLAYER_LOGIN", 1, true), shown)
    assert(shown:find("cameraZoomSpeed = 50   by FlareUI Modules/Tweaks.lua:1290", 1, true), shown)
    assert(shown:find("changed  nameplateShowEnemies = 1", 1, true), shown)
    assert(shown:find("ChatFrame1 size 12", 1, true), shown)
    assert(ns.db.global.settingsLog and #ns.db.global.settingsLog >= 4, "kept with the saved settings")
end

print("PASS: Blizzard settings wait for the game's own, In Combat keeps through login, and the settings log")
