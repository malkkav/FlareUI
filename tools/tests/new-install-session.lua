-- A new install and Reset FlareUI, with the real AceDB and Core.lua's own defaults: AceDB writes plain defaults into
-- the profile itself, which no hand-made profile in the other tests does.
local session = dofile("tools/tests/fixtures/session.lua")
local H = dofile("tools/tests/perf-helpers.lua")

-- the Nameplates module on a session's settings
local function Plates(sns)
    local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")({})
    local env = ui.env
    ns.PALETTE = { bronze5 = { 0.85, 0.68, 0.47 }, parchment = { 0.93, 0.85, 0.68 } }
    env.canaccessvalue = function() return true end
    env.C_DurationUtil = { CreateDurationTextBinding = function() end }
    env.C_AddOns.IsAddOnLoaded = function() return false end
    env.GetCVarBool = function() return true end
    env.C_CVar = { GetCVar = function() return nil end }
    H.loadCore(env, ns)
    ui:load("Modules/Nameplates.lua", ns)
    ns.db, ns.defaults = sns.db, sns.defaults
    return ns.Nameplates
end
local function AsPresets(np, when)
    for _, kind in ipairs(np.C.KINDS) do
        assert(np.PresetOf(kind) == np.C.DEFAULT_PRESET[kind], when .. ": " .. kind .. " starts on its preset, not Custom")
        local values = np.TypeDB(kind)
        for key in pairs(np.C.TYPE_KEYS) do
            local want = np.C.PRESETS[np.C.DEFAULT_PRESET[kind]][key]
            if want == nil then want = np.C.TYPE_BASE[kind][key] end
            assert(want == nil or np.SameValue(values[key], want),
                ("%s: %s %s is %s, meant %s"):format(when, kind, key, tostring(values[key]), tostring(want)))
        end
    end
end

-- a new install, then a new profile on it
local _, ns = session(nil)
local np = Plates(ns)
np.MigrateProfile()
AsPresets(np, "a new install")
ns.db:SetProfile("Second")
np.MigrateProfile()
AsPresets(np, "a new profile")
-- a value the player shares between the types still reaches them
ns.db.profile.nameplates.kickReady = false
assert(np.PresetValue("full", "smoothBars", "enemyNpc") == np.C.TYPE_BASE.enemyNpc.smoothBars)

-- an account from before keeps the look it had: what its profile holds, equal to a default or not
do
    local _, old = session({ global = { whatsNewSeen = "7.0" }, profileKeys = {}, profiles = { Default = { nameplates = { width = 180 } } } })
    local plates = Plates(old)
    plates.MigrateProfile()
    assert(old.db.profile.nameplates.legacyBase and not old.db.profile.nameplates.ownBases)
end

-- Reset FlareUI: the same start as a new install, though something is saved again before the reload
do
    local ui, one, env = session(nil)
    one.db.global.whatsNewSeen, one.db.global.welcomeSeen = "7.4.5", true
    one.db.profile.chat.opacity = 0.2
    one.reloading = true
    one.Dialogs.FLAREUI_RESET.OnAccept()
    one.db.profile.nameplates.textV2 = true   -- (a module still running writes this)
    ui:emit("PLAYER_LOGOUT")
    local _, two = session(env.FlareUI2_DB)
    local _, fresh = session(nil)
    local p, f = two.db.profile, fresh.db.profile
    assert(p.chat.opacity == f.chat.opacity and p.chat.formatPlayer == f.chat.formatPlayer)
    assert(p.tweaks.lootFeed == f.tweaks.lootFeed and not p.unitframes.legacyStyle and not p.nameplates.legacyBase,
        "not taken for an old account")
    assert(two.db.global.escMenuButton == true and two.db.global.ownBarsNew == true)
end
print("PASS: a new install, a new profile and a reset start on FlareUI's own defaults")
