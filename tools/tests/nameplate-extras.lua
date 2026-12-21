-- Run from the repository root: luajit tools/tests/nameplate-extras.lua
-- NameplateExtras.lua, with Quality of Life off all the way through: the In Combat plates hold and give
-- back the game's switches, combo points sit on FlareUI's plates only, and Quality of Life's old saved
-- switches move into the module once.
local ui, ns, unit = dofile("tools/tests/fixtures/party-world.lua")
local env = ui.env
local tweaks, db = ns.db.profile.tweaks, {}
ns.db.profile.nameplates = db
ns.db.global = ns.db.global or {}
local callbacks = {}
ns.db.RegisterCallback = function(target, event, method) callbacks[event] = function() target[method](target) end end
tweaks.enabled = false
local held = {}
ns.Tweaks = { ForcedCVars = function() return held end }   -- (the module itself never started)
local cv = { nameplateShowEnemies = "1", nameplateShowFriendlyPlayers = "1", nameplateShowFriendlyNpcs = "0", nameplateShowFriendlyPlayerMinions = "1" }
env.GetCVar = function(key) return cv[key] end
env.GetCVarBool = function(key) return cv[key] == "1" end
env.SetCVar = function(key, value) cv[key] = tostring(value) end
local points, maximum, power = 3, 5, 3
unit.player.class = "ROGUE"
unit.nameplate1 = { name = "Wolf", level = 43, hostile = true }
unit.target = unit.nameplate1
env.GetComboPoints = function() return points end
env.Enum.PowerType.Energy, env.Enum.PowerType.ComboPoints = 3, 4
env.UnitPowerType = function() return power, "ENERGY" end
env.UnitPowerMax = function() return maximum end
local plate = env.CreateFrame("Frame", nil, env.UIParent)
env.C_NamePlate = {
    GetNamePlates = function() return { plate } end,
    GetNamePlateForUnit = function(token) if token == "target" then return plate end end,
}
local box, below = env.CreateFrame("Frame", nil, plate), env.CreateFrame("Frame", nil, plate)
local parts, allowed = { box = box, below = below }, true
local migrated = 0
ns.Nameplates = {
    PartsFor = function() return parts end,
    ComboAllowed = function() return allowed end,
    MigrateProfile = function() migrated = migrated + 1 end,
}
local NP = ns.Nameplates
ui:load("Modules/NameplateExtras.lua", ns)
local extras = assert(ns.modules.NameplateExtras)
local function picks() return NP.FriendlyPicks() end

-- IN COMBAT PLATES: off leaves the game's switches alone
extras:Init()
extras:Init()
assert(migrated == 1 and cv.nameplateShowEnemies == "1" and picks() == "101" and next(held) == nil)
ui:emit("PLAYER_REGEN_DISABLED")
ui:emit("PLAYER_REGEN_ENABLED")
assert(cv.nameplateShowEnemies == "1" and picks() == "101" and next(held) == nil, "off never touches them")
-- on: hidden out of a fight, the player's own picks back in one (the Nameplates module is off here)
db.enemyInCombat, db.friendlyInCombat = true, true
NP.ApplyCombatShow()
assert(cv.nameplateShowEnemies == "0" and picks() == "000" and NP.FriendlyHeld() == "101")
assert(NP.FriendlyIndex("NamePlateShowFriendlyNpcs") == 2 and NP.FriendlyIndex("other") == nil and NP.FriendlyIndex(5) == nil)
ui:emit("PLAYER_REGEN_DISABLED")
assert(cv.nameplateShowEnemies == "1" and picks() == "101")
ui.combat = true
db.enemyInCombat = false
NP.ApplyCombatShow()
assert(cv.nameplateShowEnemies == "1" and held.combatPlates == "1", "nothing changes in a fight")
db.enemyInCombat, ui.combat = true, false
ui:emit("PLAYER_REGEN_ENABLED")
assert(cv.nameplateShowEnemies == "0" and picks() == "000")
db.enemyInCombat, db.friendlyInCombat = false, false
callbacks.OnProfileChanged()
assert(cv.nameplateShowEnemies == "1" and picks() == "101" and next(held) == nil, "another choice gives both back")
-- a switch flipped outside a fight (Blizzard's V / Ctrl+V keys, its settings, another
-- addon) never changes In Combat: it lasts until the next fight ends, and two presses don't leave it Off
db.enemyInCombat, db.friendlyInCombat = true, true
NP.ApplyCombatShow()
assert(cv.nameplateShowEnemies == "0" and picks() == "000")
cv.nameplateShowEnemies, cv.nameplateShowFriendlyPlayers = "1", "1"   -- (Ctrl+V: all plates on)
ui:emit("CVAR_UPDATE", "nameplateShowEnemies", "1")
ui:emit("CVAR_UPDATE", "nameplateShowFriendlyPlayers", "1")
assert(db.enemyInCombat == true and db.friendlyInCombat == true, "In Combat stays")
assert(held.combatPlates == "1" and NP.FriendlyHeld() == "101", "the player's own values stay kept")
cv.nameplateShowEnemies, cv.nameplateShowFriendlyPlayers = "0", "0"   -- (Ctrl+V again: all off)
ui:emit("CVAR_UPDATE", "nameplateShowEnemies", "0")
assert(db.enemyInCombat == true, "a second press doesn't leave it Off")
ui:emit("PLAYER_REGEN_DISABLED")
assert(cv.nameplateShowEnemies == "1" and picks() == "101", "the next fight shows them")
ui:emit("PLAYER_REGEN_ENABLED")
assert(cv.nameplateShowEnemies == "0" and picks() == "000", "and hides them after")
cv.nameplateShowEnemies = "1"
extras:ProfileChanged()   -- (a login)
assert(cv.nameplateShowEnemies == "0" and db.enemyInCombat, "the next login holds them again")
db.enemyInCombat, db.friendlyInCombat = false, false
NP.ApplyCombatShow()
assert(cv.nameplateShowEnemies == "1" and picks() == "101" and next(held) == nil)
for _, cvar in ipairs(NP.FRIENDLY_CVARS) do cv[cvar] = "0" end
cv.nameplateShowFriendlyPlayers, cv.nameplateShowFriendlyPlayerMinions = "1", "1"
-- nothing picked: friendly players; a leftover of the old one-character memory is dropped
for _, cvar in ipairs(NP.FRIENDLY_CVARS) do cv[cvar] = "0" end
held.combatFriendly = "1"
db.friendlyInCombat = true
NP.ApplyCombatShow()
assert(NP.FriendlyHeld() == "100")
db.friendlyInCombat = false
NP.ApplyCombatShow()
assert(picks() == "100")

-- HIDE FRIENDLY PLAYERS IN CITIES: only the players switch goes off while you rest, and comes back
do
    cv.nameplateShowFriendlyNpcs = "1"
    local resting = false
    env.IsResting = function() return resting end
    db.friendlyCityHide = true
    NP.ApplyCombatShow()
    assert(picks() == "110" and held.cityFriendly == nil, "out in the world: nothing held")
    resting = true
    ui:emit("PLAYER_UPDATE_RESTING")
    assert(picks() == "010" and held.cityFriendly == "1", "in a city: players off, NPCs stay")
    assert(NP.FriendlyChoice() == "110", "the player's own picks still read as theirs")
    -- Friendly Types changed in town: kept for later, players stay off
    NP.SetFriendlyChoice("011")
    assert(picks() == "011" and held.cityFriendly == "0")
    NP.SetFriendlyChoice("111")
    -- a city left in a fight: changed as it ends
    ui.combat = true
    resting = false
    ui:emit("PLAYER_UPDATE_RESTING")
    assert(picks() == "011", "nothing changes in a fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(picks() == "111" and held.cityFriendly == nil, "leaving: the players switch back")
    -- a Hearthstone into a city: resting comes with the loading screen, no rest event (nell3201 12-19)
    resting = true
    ui:emit("PLAYER_ENTERING_WORLD")
    assert(picks() == "011" and held.cityFriendly == "1", "after the loading screen: players off again")
    resting = false
    ui:emit("PLAYER_UPDATE_RESTING")
    assert(picks() == "111" and held.cityFriendly == nil)
    -- with In Combat too: its hold keeps all off out of a fight; a fight in town leaves players off
    resting = true
    db.friendlyInCombat = true
    NP.ApplyCombatShow()
    assert(picks() == "000" and NP.FriendlyHeld() == "111" and held.cityFriendly == nil, "In Combat holds the real picks")
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(picks() == "011", "a fight in a city: NPCs and minions, no players")
    resting = false
    ui:emit("PLAYER_REGEN_ENABLED")
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(picks() == "111", "a fight outside: all three")
    ui:emit("PLAYER_REGEN_ENABLED")
    -- switched off in town: the players switch comes back at once
    db.friendlyInCombat = false
    NP.ApplyCombatShow()
    resting = true
    NP.ApplyCombatShow()
    assert(picks() == "011")
    db.friendlyCityHide = false
    NP.ApplyCombatShow()
    assert(picks() == "111" and held.cityFriendly == nil, "off: given back")
    env.IsResting = nil
end

-- COMBO POINTS: none before the module is ready or with the switch off
local function comboRow() return ui:find(function(f) return f:GetParent() == plate and type(f.gems) == "table" end) end
db.comboPoints = true
NP.ApplyCombo()
NP.ComboPlateChanged()
assert(not comboRow(), "Nameplates off: no points")
NP.ready = true
NP.ApplyCombo()
local row = assert(comboRow(), "FlareUI's plate gets its points with Quality of Life off")
assert(row:IsShown() and row.count == 5 and row.gems[1].gem.lit:GetValue() == 3)
assert(select(2, row:GetPoint()) == below)
points = 0
ui:emit("UNIT_POWER_FREQUENT", "player", "ENERGY")
assert(row:IsShown(), "energy updates do not refresh combo points")
ui:emit("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
assert(not row:IsShown(), "no points, no row")
points, maximum = 2, 3
ui:emit("PLAYER_TARGET_CHANGED")
assert(row:IsShown() and row.count == 3 and not row.gems[5]:IsShown())
unit.player.class, power = "DRUID", 0
ui:emit("UNIT_DISPLAYPOWER", "player")
assert(not row:IsShown())
power = 3
ui:emit("UNIT_DISPLAYPOWER", "player")
assert(row:IsShown(), "druids in cat form")
unit.player.class = "MAGE"
ui:emit("PLAYER_TARGET_CHANGED")
assert(not row:IsShown())
unit.player.class, allowed = "ROGUE", false
ui:emit("PLAYER_TARGET_CHANGED")
assert(not row:IsShown(), "the unit type's own Combo Points off")
allowed = true
ui:emit("PLAYER_TARGET_CHANGED")
assert(row:IsShown())
-- the plate goes back to Blizzard's, then is ours again
local ours = parts
parts = nil
NP.ComboPlateChanged()
assert(not row:IsShown(), "Blizzard's plates are left alone")
parts = ours
NP.ComboPlateChanged()
assert(row:IsShown())
db.comboPoints = false
NP.ApplyCombo()
ui:emit("PLAYER_TARGET_CHANGED")
assert(not row:IsShown(), "switched off live")
db.comboPoints = true
NP.ApplyCombo()
assert(row:IsShown())
NP.standDown = true
NP.ApplyCombo()
assert(not row:IsShown(), "another nameplate addon")

-- their size follows the plate's width, within limits
do
    assert(NP.ComboScale(150) == 1 and NP.ComboScale(225) == 1.5 and NP.ComboScale(50) == 0.6 and NP.ComboScale(900) == 2)
    assert(NP.ComboScale(nil) == 1)
    NP.standDown, parts.kind = nil, "enemyNpc"
    NP.TypeDB = function(kind) assert(kind == "enemyNpc") return { width = 225 } end
    NP.ApplyCombo()
    assert(row:IsShown() and math.abs(row:GetScale() - 1.65) < 0.001)
    -- Combo Point Scale: on top of the Width's size
    assert(NP.ComboScale(150, 150) == 1.5 and NP.ComboScale(225, 50) == 0.75 and NP.ComboScale(nil, 200) == 2)
    NP.TypeDB = function() return { width = 150, comboScale = 200 } end
    NP.ApplyCombo()
    assert(math.abs(row:GetScale() - 2.2) < 0.001, "twice the size: " .. row:GetScale())
    NP.TypeDB = nil
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(math.abs(row:GetScale() - 1.1) < 0.001)
end
-- BLIZZARD'S PLATES: Quality of Life's Nameplate Combo Points, with the Nameplates
-- module off. (11-26: 7.1 made them always on and doubled another addon's points; the switch is back)
do
    NP.ready, db.enabled, parts = nil, false, nil
    local casts = env.CreateFrame("Frame", nil, plate)
    local healthBar = env.CreateFrame("StatusBar", nil, plate)
    for _, f in ipairs({ plate, casts, healthBar }) do f.IsForbidden = function() return false end end
    local onPlate, shown = true, true
    plate.UnitFrame = { IsForbidden = function() return false end, CastBarsContainer = casts, HealthBarsContainer = { healthBar = healthBar },
        GetParent = function() return onPlate and plate or env.UIParent end, IsShown = function() return shown end }
    tweaks.enabled, tweaks.plateCombo = true, false
    NP.ApplyCombo()
    assert(not row:IsShown(), "the switch is off")
    tweaks.enabled, tweaks.plateCombo = false, true
    NP.ApplyCombo()
    assert(not row:IsShown(), "Quality of Life is off")
    tweaks.enabled = true
    row:Hide()
    NP.ApplyCombo()
    assert(row:IsShown() and select(2, row:GetPoint()) == casts)
    casts.IsForbidden = function() return true end
    row:Hide()
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(row:IsShown() and select(2, row:GetPoint()) == healthBar)
    plate.UnitFrame.IsForbidden = function() return true end
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(not row:IsShown(), "a plate we may not touch")
    plate.UnitFrame.IsForbidden = function() return false end
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(row:IsShown())
    onPlate = false
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(not row:IsShown(), "another addon took Blizzard's frame off its plate")
    onPlate, shown = true, false
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(not row:IsShown(), "another addon hid Blizzard's frame")
    shown = true
    ui:emit("PLAYER_TARGET_CHANGED")
    assert(row:IsShown(), "Blizzard's frame is back: so are the points")
    NP.OtherAddon = function() return "Plater" end
    NP.ApplyCombo()
    assert(not row:IsShown(), "another nameplate addon")
    NP.OtherAddon, db.enabled = nil, true
    NP.ApplyCombo()
    assert(not row:IsShown(), "the module is on: its own Combo Points decide")
    tweaks.enabled, tweaks.plateCombo, plate.UnitFrame = false, nil, nil
    NP.ready, NP.standDown, parts = true, true, ours
end
-- COMBO POINTS drawn only when they can change: another plate coming or going in a crowd draws nothing, and a
-- class without combo points hears no event at all
do
    NP.standDown, db.comboPoints, db.enabled, points, maximum = nil, true, nil, 3, 5
    local reads, count, find = 0, env.GetComboPoints, env.C_NamePlate.GetNamePlateForUnit
    env.GetComboPoints = function(...) reads = reads + 1 return count(...) end
    local other = env.CreateFrame("Frame", nil, env.UIParent)
    env.C_NamePlate.GetNamePlateForUnit = function(token)
        if token == "nameplate2" then return other elseif token == "nameplate1" then return plate end
        return find(token)
    end
    NP.ApplyCombo()
    assert(row:IsShown())
    reads = 0
    ui:emit("NAME_PLATE_UNIT_ADDED", "nameplate2")
    ui:emit("NAME_PLATE_UNIT_REMOVED", "nameplate2")
    assert(reads == 0 and row:IsShown(), "another plate draws nothing")
    ui:emit("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(reads == 1, "the target's plate draws them")
    unit.player.class = "WARRIOR"
    NP.ApplyCombo()
    assert(not row:IsShown())
    reads = 0
    ui:emit("PLAYER_TARGET_CHANGED")
    ui:emit("UNIT_POWER_FREQUENT", "player", "COMBO_POINTS")
    ui:emit("NAME_PLATE_UNIT_ADDED", "nameplate1")
    assert(reads == 0 and not row:IsShown(), "no combo points class: nothing heard")
    unit.player.class = "ROGUE"
    NP.ApplyCombo()
    assert(row:IsShown(), "a rogue: back")
    env.GetComboPoints, env.C_NamePlate.GetNamePlateForUnit = count, find
    NP.standDown = true
end

-- HIDE LEVEL BOX on Blizzard's plates, with the Nameplates module off: the box's alpha only,
-- the bar stretched over its room, the crowd control icons after the bar, the level before the name
do
    local savedReady, savedStand = NP.ready, NP.standDown
    NP.ready, db.enabled = nil, false
    local function F() local f = env.CreateFrame("Frame", nil, plate); f.IsForbidden = function() return false end return f end
    local level, cast, container, auras, cc, loc = F(), F(), F(), F(), F(), F()
    auras.CrowdControlListFrame, auras.LossOfControlFrame = cc, loc
    level.ShouldDisplay = function() return true end
    local name = env.CreateFrame("Frame", nil, plate):CreateFontString()
    name.IsForbidden = function() return false end
    name.SetFormattedText = function(self, fmt, ...) self.text = fmt:format(...) end
    name.SetText = function(self, t) self.text = t end
    name:Show()
    local anchors, controls = {}, {}
    local uf = { unit = "nameplate1", name = name, PlayerLevelDiffFrame = level, CastBarsContainer = cast,
        HealthBarsContainer = container, AurasFrame = auras, optionTable = {}, IsForbidden = function() return false end,
        UpdateAnchors = function(self) anchors[#anchors + 1] = true end,
        UpdateControlAnchors = function(self, offset) controls[#controls + 1] = offset end }
    plate.UnitFrame = uf
    env.UnitEffectiveLevel = function() return 43 end
    env.UnitCanAttack = function() return true end
    env.GetUnitName = function() return "Wolf" end
    ns.LevelDifficultyColor = function() return { r = 1, g = 1, b = 0 } end
    local updateName
    env.hooksecurefunc = (function(orig) return function(a, b, c)
        if a == "CompactUnitFrame_UpdateName" then updateName = b return end
        return orig(a, b, c)
    end end)(env.hooksecurefunc)
    tweaks.enabled, tweaks.plateLevel = true, false
    NP.ApplyLevelBox()
    assert(not NP.LEVEL.events and level:GetAlpha() == 1, "off: Blizzard's plates untouched")
    tweaks.plateLevel = true
    NP.ApplyLevelBox()
    assert(level:GetAlpha() == 0, "the box goes invisible")
    local _, rel = container:GetPoint(1)
    assert(rel == cast, "the bar over the box's room")
    assert(select(2, cc:GetPoint(1)) == container, "crowd control after the bar")
    assert(name.text == "|cffffff0043|r Wolf", tostring(name.text))
    -- Blizzard writes the name again: the hook writes the level once, never twice
    name.text = "Wolf"
    updateName(uf)
    assert(name.text == "|cffffff0043|r Wolf")
    -- a secret level: the plain name
    env.UnitEffectiveLevel = function() return "hidden" end   -- (the fixture's secret value)
    name.text = "Wolf"
    updateName(uf)
    assert(name.text == "Wolf", "secret level: skipped")
    env.UnitEffectiveLevel = function() return 43 end
    -- the module on: Blizzard's box back, the plain name back
    db.enabled = true
    NP.ApplyLevelBox()
    assert(level:GetAlpha() == 1 and name.text == "Wolf" and not NP.LEVEL.written[uf])
    db.enabled, tweaks.plateLevel, tweaks.enabled, plate.UnitFrame = true, nil, false, nil
    NP.ready, NP.standDown = savedReady, savedStand
end

-- SMOOTH ANIMATED BARS: its own Nameplates switches decide, its API takes the bars
do
    local S = NP.Sab
    local bars, on, declined, told, themed, adds = {}, true, false, {}, {}, 0
    env.tContains = env.tContains or function(list, value) for _, v in ipairs(list) do if v == value then return true end end return false end
    ns.SAB = { owned = {}, MIN_HEIGHT = 6, TrailChanged = function(trail, owned) told[trail] = owned end }
    local looked = 0
    ns.UnitFrames = ns.UnitFrames or {}
    ns.UnitFrames.BarLookOwnerChanged = function() looked = looked + 1 end
    local held = {}
    NP.HeldPlates = function() return held end
    local function Plate(attack, unitName)
        local p = { unit = unitName, tdb = { height = 12 }, plateW = 130, boxH = 18, trail = {} }
        p.root = env.CreateFrame("Frame", nil, env.UIParent)
        p.health = env.CreateFrame("StatusBar", nil, p.root)
        p.health:SetSize(124, 12)
        for _, key in ipairs({ "execTint", "targetTint", "highlight", "execMark" }) do p[key] = p.health:CreateTexture() end
        p.attack = attack
        held[p] = p
        return p
    end
    env.UnitCanAttack = function(_, token)
        for _, p in pairs(held) do if p.unit == token then return p.attack end end
    end
    local enemy, friend = Plate(true, "nameplate5"), Plate(false, "nameplate6")
    S.Apply(enemy)
    assert(not enemy.sab, "without the addon nothing happens")
    local callback
    env.SmoothAnimatedBars = {
        IsEnabled = function() return on end,
        RegisterCallback = function(fn) callback = fn end,
        AddBar = function(bar, token, kind, options)
            assert(not token:find("^nameplate") and kind == "health" and options.name == "FlareUI")
            if declined then return false end
            bars[bar], themed[bar], adds = token, options.theme, adds + 1
            return true
        end,
        RemoveBar = function(bar) bars[bar] = nil return true end,
    }
    local root = { global = { plateHealth = false }, ownSettings = {}, profiles = {} }
    env.SmoothAnimatedBarsDB = root
    S.ApplyAll()
    assert(callback and next(bars) == nil, "its nameplates are off by default")
    root.global.plateHealth = true
    S.ApplyAll()
    assert(bars[enemy.health] == "none" and not bars[friend.health], "enemy plates only")
    assert(ns.SAB.owned[enemy.health] and told[enemy.trail] == true and looked == 1, "our trail and Edge Glow step aside")
    assert(enemy.execTint:GetParent() == enemy.sabTop and enemy.highlight:GetParent() == enemy.sabTop, "our tints over the liquid")
    root.global.plateFriendly = true
    S.ApplyAll()
    assert(bars[friend.health] == "none")
    -- your target's plate gets the DoT marker with its DoTs on Nameplates on
    enemy.targetShown = true
    S.Apply(enemy)
    assert(bars[enemy.health] == "none")
    root.global.plateDots = true
    S.Apply(enemy)
    assert(bars[enemy.health] == "target")
    enemy.targetShown = false
    S.Apply(enemy)
    assert(bars[enemy.health] == "none")
    -- no more than it takes itself
    S.MAX.enemy = 1
    local second = Plate(true, "nameplate7")
    S.Apply(second)
    assert(not second.sab and enemy.sab)
    S.MAX.enemy = 15
    S.Prepare(second, "nameplate7")
    assert(bars[second.health] == "none" and second.sabMade and second.root:GetNumPoints() == 0, "added off the plate")
    -- a size that can't be read: only as it was known
    local measure = second.health.GetWidth
    second.health.GetWidth = function() return 0 end
    S.Apply(second)
    assert(second.sab, "the size it was added with")
    second.plateW = 180
    S.Apply(second)
    assert(not second.sab and not bars[second.health] and not ns.SAB.owned[second.health], "another size: our own fill")
    assert(second.execTint:GetParent() == second.health)
    second.health.GetWidth = measure
    -- Your Colours on Their Bars, a name-only plate, a thin bar, a refusal, its own off switch
    root.global.externalColors = true
    S.ApplyAll()
    assert(next(bars) == nil)
    root.global.externalColors = nil
    -- its colours: a theme picked for its nameplates; anything else keeps ours
    do
        local g = root.global
        g.plateHealthColor, g.plateFriendlyColor, g.targetHealthColor, g.healthColor = "same", "game", "same", "ocean"
        S.ApplyAll()
        assert(bars[enemy.health] and not themed[enemy.health], "Same as Target: ours")
        env.SmoothAnimatedBars.GetThemes = nil
        g.plateHealthColor = "ember"
        S.ApplyAll()
        assert(not themed[enemy.health], "its theme list can't be read: ours")
        env.SmoothAnimatedBars.GetThemes = function() return { "class", "ocean", "ember" } end
        S.ApplyAll()
        assert(themed[enemy.health] == "ember" and not themed[friend.health] and bars[friend.health])
        local before = adds
        S.ApplyAll()
        assert(adds == before, "only when it changes")
        g.plateFriendlyColor = "same"
        S.ApplyAll()
        assert(themed[friend.health] == "ember", "Same as Enemy Nameplates")
        for _, choice in ipairs({ "game", "class", "unknown" }) do
            g.plateHealthColor = choice
            S.ApplyAll()
            assert(bars[enemy.health] and not themed[enemy.health] and not themed[friend.health], choice)
        end
        -- Your Colours on Their Bars: only with real themes for the plates and the target frame, its own colouring
        g.externalColors, g.plateHealthColor = true, "same"
        S.ApplyAll()
        assert(bars[enemy.health] and not themed[enemy.health] and bars[friend.health])
        g.plateHealthColor = "game"
        S.ApplyAll()
        assert(not bars[enemy.health] and not bars[friend.health], "Game Colour on plates: ours")
        g.plateHealthColor, g.targetHealthColor = "ember", "game"
        S.ApplyAll()
        assert(not bars[enemy.health], "it would paint Game Colour's green")
        g.targetHealthColor = "class"
        S.ApplyAll()
        assert(not bars[enemy.health])
        g.targetHealthColor = "ocean"
        enemy.targetShown = true
        S.ApplyAll()
        assert(bars[enemy.health] == "target" and not themed[enemy.health], "with the DoT marker on your target")
        enemy.targetShown = false
        S.ApplyAll()
        -- a plate new to the liquid takes its theme as it is added
        g.externalColors = nil
        local fourth = Plate(true, "nameplate8")
        S.Prepare(fourth, "nameplate8")
        assert(themed[fourth.health] == "ember" and fourth.sabTheme == "ember")
        env.SmoothAnimatedBars.RemoveBar(fourth.health)
        held[fourth] = nil
        g.plateHealthColor, g.plateFriendlyColor, g.targetHealthColor, g.healthColor = nil, nil, nil, nil
        S.ApplyAll()
    end
    enemy.nameOnly, friend.tdb.height = true, 4
    S.ApplyAll()
    assert(not bars[enemy.health] and not bars[friend.health] and bars[second.health])
    enemy.nameOnly, declined = false, true
    S.Apply(enemy)
    assert(not enemy.sab)
    declined, on = false, false
    callback("enabled")
    assert(next(bars) == nil, "switched off there")
    on = true
    callback("enabled")
    assert(bars[enemy.health])
    -- this character's own settings in it
    local name, surname = env.UnitName("player")
    local key = name .. ((surname and surname ~= "") and (" " .. surname) or "") .. " - Realm"
    root.ownSettings[key], root.profiles[key] = true, { plateHealth = false }
    S.ApplyAll()
    assert(next(bars) == nil)
    root.ownSettings[key] = nil

    -- its apiVersion 2 takes the plates' tokens: each plate goes over as its own unit, so every enemy's plate gets
    -- your DoTs, not only your target's
    local api = env.SmoothAnimatedBars
    api.apiVersion = 2
    api.AddBar = function(bar, token, kind, options)
        assert(kind == "health" and options.name == "FlareUI")
        bars[bar], themed[bar] = token, options.theme
        return true
    end
    friend.tdb.height = 12
    enemy.targetShown = false
    S.ApplyAll()
    assert(bars[enemy.health] == "nameplate5" and bars[friend.health] == "nameplate6", "the plates' own tokens")
    enemy.targetShown = true
    S.Apply(enemy)
    assert(bars[enemy.health] == "nameplate5", "your target's plate too")
    enemy.targetShown = false
    local fifth = Plate(true, "nameplate9")
    S.Prepare(fifth, "nameplate9")
    assert(bars[fifth.health] == "nameplate9", "a plate new to the liquid goes over with the unit it is about to show")
    S.Prepare(fifth, "nameplate10")
    fifth.unit = "nameplate10"
    S.Apply(fifth)
    assert(bars[fifth.health] == "nameplate10", "and again with the next unit")
    env.SmoothAnimatedBars.RemoveBar(fifth.health)
    held[fifth] = nil
    -- Your Colours on Their Bars paints each plate in its nameplates' own colours there, Game Colour too
    root.global.externalColors, root.global.plateHealthColor = true, "game"
    S.ApplyAll()
    assert(bars[enemy.health] == "nameplate5" and not themed[enemy.health], "Game Colour on plates: still taken")
    root.global.externalColors, root.global.plateHealthColor = nil, nil
    api.apiVersion = nil
end

print("PASS: nameplate extras hold In Combat plates and draw combo points without Quality of Life")
