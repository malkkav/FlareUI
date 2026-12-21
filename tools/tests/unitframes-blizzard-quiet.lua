-- Run from the repository root: luajit tools/tests/unitframes-blizzard-quiet.lua
-- Work the frames leave off while it can show nothing: Blizzard's ComboFrame stops listening where it can
-- never show (a class with no combo points, Addon Style) and gets its own events back when it is used; the
-- player frame's GCD spark listens for cooldowns only while its option is on.
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true, foreverStyle = true,
    units = { player = { enabled = true, gcd = true }, target = { enabled = true, ringCombo = "classic" } },
    layouts = { Modern = {} }, party = { size = {}, auras = {}, enabled = false }, boss = { enabled = false },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
local UF = ns.UnitFrames
ns.OrderEditSettings = function() end
ns.EditPreviewing = function() return false end
local editMode = env.LibStub("FlareEditMode")
editMode.SettingType = { Slider = 1, Checkbox = 2, Dropdown = 3, Expander = 4 }
function editMode:AddFrame() end
function editMode:AddFrameSettings() end
function editMode:AddSelectionArea() end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:RegisterCallback() end
function editMode:Defer() return false end
function editMode:IsInEditMode() return false end
function UF:RegisterEvent() end
getmetatable(env.UIParent).UpdateHappiness = function() end
setmetatable(env, { __index = function(_, key)
    if _G[key] ~= nil then return _G[key] end
    if type(key) == "string" and (key:find("^Unit") or key:find("^Get") or key:find("^Is")) then return function() end end
end })
env.UnitExists = function() return false end
env.C_DurationUtil = { CreateDurationTextBinding = function() end, CreateDuration = function() return { SetTimeFromStart = function() end } end }
env.Enum = env.Enum or {}
env.Enum.PowerType = env.Enum.PowerType or { Mana = 0 }
env.Enum.StatusBarInterpolation = { Immediate = 0 }
env.Enum.StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }
env.Enum.LuaCurveType = env.Enum.LuaCurveType or { Step = 1 }
env.RegisterStateDriver = function(frame, attr, driver) frame:SetAttribute(attr, driver) end
env.UnregisterStateDriver = function(frame, attr) frame:SetAttribute(attr, nil) end
env.securecallfunction = function(func, ...) return func(...) end
env.canaccessallvalues = function() return true end
env.tContains = function(values, want) for _, v in ipairs(values) do if v == want then return true end end return false end
env.C_AddOns.DoesAddOnExist, env.C_AddOns.IsAddOnLoaded = function() return false end, function() return false end
env.GetNetStats = function() return 0, 0, 95, 120 end
env.UnitHealthPercent = function() return 1 end
env.C_CurveUtil = { CreateCurve = function() return { SetType = function() end, AddPoint = function() end } end }
for _, name in ipairs({ "PlayerFrame", "TargetFrame", "FocusFrame", "PetFrame", "TargetofFocusFrame" }) do
    env[name] = env.CreateFrame("Frame", nil, env.UIParent)
end
env.PlayerCastingBarFrame = env.CreateFrame("StatusBar", nil, env.UIParent)
env.PlayerBottomManagedFrameContainer = env.CreateFrame("Frame", nil, env.PlayerFrame)

-- Blizzard's ComboFrame as its OnLoad leaves it: on TargetFrame, listening to the player's power
local combo = env.CreateFrame("Frame", "ComboFrame", env.TargetFrame)
env.ComboFrame = combo
combo.ComboPoints = {}
for i = 1, 5 do combo.ComboPoints[i] = env.CreateFrame("Frame", nil, combo) end
combo.LayoutPointsCircle = function() end
combo.Update = function() end
local EVENTS = { "PLAYER_TARGET_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_POWER_FREQUENT", "UNIT_POWER_UPDATE",
    "UNIT_POWER_POINT_CHARGE", "UNIT_MAXPOWER" }
for _, event in ipairs(EVENTS) do combo:RegisterEvent(event) end
local function listening()
    local n = 0
    for _, event in ipairs(EVENTS) do if combo:IsEventRegistered(event) then n = n + 1 end end
    return n
end

ns.db.profile.auras = {}
ui:load("Modules/Auras.lua", ns)
UF:Init()
local target = assert(UF:GetUnitButton("target"))

-- 1. a mage (the fixture's class) never has combo points: silent, though on the ring as Classic asks
assert(listening() == 0, "a class with no combo points: Blizzard's combo frame stops listening")
assert(combo:GetParent() == target, "still placed round the ring")

-- 2. a rogue: its own events back, on the ring
env.UnitClass = function() return "Rogue", "ROGUE" end
UF:Refresh()
assert(listening() == #EVENTS, "a rogue with Classic combo points: all of its events again")
assert(combo:GetParent() == target)

-- 3. Modern in a ring style can switch back without a reload: parked, still listening
db.units.target.ringCombo = "modern"
UF:Refresh()
assert(combo:GetParent() ~= target, "Modern: parked")
assert(listening() == #EVENTS, "Modern in a ring style keeps its events")

-- 4. Addon Style never uses it (a style change reloads): parked and silent
db.foreverStyle = false
UF:Refresh()
assert(combo:GetParent() ~= target and listening() == 0, "Addon Style: parked and silent")

-- 5. used again after all: listening again
db.foreverStyle, db.units.target.ringCombo = true, "classic"
UF:Refresh()
assert(combo:GetParent() == target and listening() == #EVENTS, "Classic again: on the ring, listening")

-- 6. the GCD spark's cooldown events follow its option
local gcd = assert(UF.Gcd.events, "the player frame's GCD spark")
assert(gcd:IsEventRegistered("SPELL_UPDATE_COOLDOWN"), "GCD Spark on: cooldown events")
db.units.player.gcd = false
UF:Refresh()
assert(not gcd:IsEventRegistered("SPELL_UPDATE_COOLDOWN"), "GCD Spark off: none")
db.units.player.gcd = true
env.C_Spell = { GetSpellCooldown = function() end }   -- (no GCD running)
UF.Gcd.Update()
assert(gcd:IsEventRegistered("SPELL_UPDATE_COOLDOWN"), "switched on again in Edit Mode: listening")

print("PASS: unitframes-blizzard-quiet: the combo frame and the GCD spark listen only while they can show")
