-- Run from the repository root: luajit tools/tests/perf-unitframes.lua
-- Unit frame hot paths: cast events reach the cast bar through a set (no pattern match), and the polled
-- target-of frames keep their bar colours between polls while the class and power type stay the same,
-- setting them again when either changes, for every non-player unit, and after a full update.
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true,
    units = { player = { enabled = true }, target = { enabled = true }, targettarget = { enabled = true },
              focus = { enabled = true }, focustarget = { enabled = true }, pet = { enabled = true } },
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
ns.db.profile.auras = {}
ui:load("Modules/Auras.lua", ns)
UF:Init()

-- 1. every cast event the frames register is in the set the handler checks first
assert(type(UF.CAST_EVENT) == "table")
local castEvents = assert(UF.Kit and UF.Kit.CAST_EVENTS, "the kit's cast events")
local n = 0
for _, event in ipairs(castEvents) do assert(UF.CAST_EVENT[event], event) n = n + 1 end
for _ in pairs(UF.CAST_EVENT) do n = n - 1 end
assert(n == 0, "the set holds the cast events and nothing else")

-- 2. the polled target of target: colours kept between polls, set again on any change
local tot = assert(UF:GetUnitButton("targettarget"))
local poll = assert(tot:GetScript("OnUpdate"), "target of target polls")
local unit = { exists = true, player = true, online = true, class = "MAGE", token = "MANA", powerType = 0 }
env.UnitExists = function(u) return u == "targettarget" and unit.exists or u == "player" end
env.UnitIsPlayer = function(u) return u == "targettarget" and unit.player end
env.UnitIsConnected = function(u) return u ~= "targettarget" or unit.online end
env.UnitClass = function() return "Class", unit.class end
env.UnitPowerType = function() return unit.powerType, unit.token end
env.UnitHealth, env.UnitHealthMax = function() return 50 end, function() return 100 end
env.UnitPower, env.UnitPowerMax = function() return 20 end, function() return 100 end
env.UnitGUID = function() return "Player-1" end
local health, power = 0, 0
tot.Health.SetStatusBarColor = function() health = health + 1 end
tot.Power.SetStatusBarColor = function() power = power + 1 end
local function tick() poll(tot, 0.25) end

tick()
assert(health == 1 and power == 1, "the first poll sets both colours")
tick(); tick()
assert(health == 1 and power == 1, "the same class and power type: nothing set again")
unit.class = "PRIEST"
tick()
assert(health == 2 and power == 1, "a new class: the health colour again")
unit.token, unit.powerType = "RAGE", 1
tick()
assert(health == 2 and power == 2, "a new power type: the power colour again")
unit.online = false
tick(); tick()
assert(health == 4, "an offline player: set on every poll")
unit.online, unit.player = true, false
tick(); tick()
assert(health == 6, "a creature: set on every poll (its reaction has no class to key on)")
unit.player = true
tick()
local before = health
UF.ApplyPalette()   -- a new palette: the colours again, though the class is the same
tick()
assert(health == before + 1 and power == 3, "a palette change sets both again")
-- a full update (the target changed) always sets them
tot:GetScript("OnEvent")(tot, "PLAYER_TARGET_CHANGED")
assert(health == before + 2 and power == 4, "a full update sets both")
tick()
assert(health == before + 3, "and the next poll keys the cache again")
tick()
assert(health == before + 3, "then keeps it")

print("PASS: perf-unitframes: cast events by set lookup; polled target-of frames keep unchanged bar colours")
