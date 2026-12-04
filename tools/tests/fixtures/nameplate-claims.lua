-- The whole Modules/Nameplates.lua, started with NP:Init() on the settings UI doubles (as in
-- nameplates-states.lua), and driven through its own NAME_PLATE_UNIT_ADDED / _REMOVED events.
-- T.plate(unit) makes a game plate the client hands out for that unit token.
local setup = ...
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")({
    styleStart = true, auraSwipe = false, auraTimer = "none", auraTimerColor = true,
    frameFontsSeeded = true, castTimeSeeded = true,
})
local env = ui.env
ns.PALETTE = { bronze5 = { 0.85, 0.68, 0.47 }, parchment = { 0.93, 0.85, 0.68 } }
ns.db.profile.nameplates = { enabled = true, combatPlates = "friendly,enemy,enemyPlayer,minion" }
ns.defaults.profile.nameplates = { plate = "bar", castTimer = true, auraRows = "stacked" }
ns.db.global = {}

local units, plates = {}, {}
env.canaccessvalue = function() return true end
env.canaccessallvalues = function() return true end
env.UnitCanAttack = function(_, unit) return units[unit] ~= nil end
env.UnitIsFriend = function() return false end
env.UnitIsPlayer = function(unit) return unit == "player" end
env.UnitIsMinion = function() return false end
env.UnitClassification = function() return "normal" end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsGameObject = function() return false end
env.UnitNameplateShowsWidgetsOnly = function() return false end
env.UnitName = function() return "Juniper" end
env.UnitGUID = function() return "Player-1-0001" end
env.UnitExists = function(unit) return unit == "player" or units[unit] ~= nil end
env.UnitIsDead = function() return false end
env.UnitIsDeadOrGhost = function() return false end
env.UnitIsTapDenied = function() return false end
env.UnitReaction = function() return 2 end
env.UnitHealth = function() return 100 end
env.UnitHealthMax = function() return 100 end
env.UnitHealthMissing = function() return 0 end
env.UnitGetIncomingHeals = function() return 0 end
env.UnitGetTotalAbsorbs = function() return 0 end
env.UnitThreatSituation = function() return 0 end
env.UnitAffectingCombat = function() return false end
env.UnitThreatPercentageOfLead = function() return 0 end
env.UnitDetailedThreatSituation = function() return false, 0, 0 end
env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
env.GetRaidTargetIndex = function() end
env.SetRaidTargetIconTexture = function() end
env.C_DurationUtil = { CreateDurationTextBinding = function() end }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_AddOns.DoesAddOnExist = function() return false end
env.GetCVarBool = function() return true end
local cvars = {}
env.C_CVar = { GetCVar = function(name) return cvars[name] end }
env.SetCVar = function(name, value) cvars[name] = tostring(value) end
env.IsInGroup, env.IsInRaid, env.IsInInstance = function() return false end, function() return false end, function() return false end
env.Enum = {
    LuaCurveType = { Step = 1 },
    StatusBarInterpolation = { Immediate = 0 },
    StatusBarTimerDirection = { ElapsedTime = 1, RemainingTime = 2 },
}
env.C_CurveUtil = { CreateCurve = function()
    return { points = {}, SetType = function() end,
        AddPoint = function(curve, x, y) curve.points[#curve.points + 1] = { x, y } end }
end }
env.UnitHealthPercent = function(_, _, curve)
    if curve == env.CurveConstants.ScaleTo100 then return 100 end
    local result
    for _, point in ipairs(curve.points) do if 1 >= point[1] then result = point[2] end end
    return result
end
env.C_QuestLog = { UnitIsRelatedToActiveQuest = function() return false end }
env.C_Spell = { GetSpellName = function(id) return "Spell " .. id end, IsSpellInRange = function() return true end }
local size = { 110, 17 }
env.C_NamePlate = {
    GetNamePlateForUnit = function(unit) return plates[unit] end,
    GetNamePlates = function()
        local list = {}
        for _, plate in pairs(plates) do list[#list + 1] = plate end
        return list
    end,
    GetNamePlateSize = function() return unpack(size) end,
    SetNamePlateSize = function(...) size = { ... } end,
}
env.C_NamePlateManager = { SetNamePlateSimplified = function() end }
local Widget = getmetatable(env.UIParent)
function Widget:SetOffset(x, y) self.offset = { x, y } end
function Widget:SetAlphaFromBoolean(value, on, off) self:SetAlpha(value and on or off) end
function Widget:SetVertexColorFromBoolean() end
function Widget:SetTimerDuration() end
ns.UnitShownLevel = function() return 44 end
ns.UnitLevelColor = function() return { r = 1, g = 0.7, b = 0 } end
ns.SetBarValue = function(bar, value) bar:SetValue(value) end
local T = { ui = ui, env = env, ns = ns, errors = {} }
ns.LogError = function(where, err) T.errors[#T.errors + 1] = where .. ": " .. tostring(err) end

-- setup: optional, run on the doubles before the module loads (loadfile(this)(setup))
if setup then setup(env, ns) end
ui:load("Modules/Nameplates.lua", ns)
local NP = ns.Nameplates
T.NP = NP
local callbacks = {}
function NP:RegisterEvent(event, cb) callbacks[event] = cb end
function NP:UnregisterAllEvents() callbacks = {} end
ns.db.RegisterCallback = function() end
NP:Init()
assert(NP.ready, "the module starts")

local function send(event, unit)
    local cb = assert(callbacks[event], "event not registered: " .. event)
    if type(cb) == "string" then NP[cb](NP, event, unit) else cb(event, unit) end
end
-- the client shows / takes away a unit's plate
function T.claim(unit) send("NAME_PLATE_UNIT_ADDED", unit) end
function T.release(unit)
    send("NAME_PLATE_UNIT_REMOVED", unit)
end
-- a game plate with Blizzard's unit frame on it, handed out for unit (nil: none)
function T.plate(unit, empty)
    local p = env.CreateFrame("Frame", nil, env.UIParent)
    p.unitToken = unit
    if not empty then
        p.UnitFrame = env.CreateFrame("Frame", nil, p)
        p.UnitFrame.healthBar = env.CreateFrame("StatusBar", nil, p.UnitFrame)
    end
    units[unit] = true
    plates[unit] = p
    return p
end
-- our plate on a game plate, while it holds a unit
T.parts = NP.PartsFor
T.stats = NP.stats
return T
