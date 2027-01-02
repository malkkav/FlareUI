-- Auto Wand (Modules/AutoWand.lua): right-click on an enemy goes to a hidden Shoot button while a wand is equipped,
-- the camera drag is kept, and the key texts are not redrawn for it.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local base, over = { BUTTON2 = "TURNORACTION" }, {}
local drivers, known, pad, held, looking = {}, true, false, false, false
local mod = {}
env.GetBindingAction = function(key, overrides) return overrides and over[key] or base[key] or "" end
env.RegisterStateDriver = function(frame, state, condition)
    assert(not ui.combat and state == "wand")
    drivers[frame] = condition
end
env.UnregisterStateDriver = function(frame) assert(not ui.combat); drivers[frame] = nil end
env.ClearOverrideBindings = function() assert(not ui.combat); over = {} end
env.C_SpellBook = { IsSpellKnown = function(id) return id == 5019 and known end }
env.C_Spell = { GetSpellName = function(id) return id == 5019 and "Shoot" or nil end }
env.Enum = { ItemClass = { Weapon = 2 }, ItemWeaponSubclass = { Wand = 19 } }
local wandName = "Wands"
env.C_Item = { GetItemSubClassInfo = function(class, sub) return class == 2 and sub == 19 and wandName or nil end }
env.IsAltKeyDown = function() return mod.alt == true end
env.IsControlKeyDown = function() return mod.ctrl == true end
env.IsShiftKeyDown = function() return mod.shift == true end
env.IsMouseButtonDown = function() return held end
env.IsMouselooking = function() return looking end
env.MouselookStart = function() looking = true end
env.MouselookStop = function() looking = false end

local db = { autoWand = false, autoWandKeepModified = false }
local ns = { db = { profile = { tweaks = db } }, IsGamepadUI = function() return pad end }
ui:load("Modules/AutoWand.lua", ns)
local W = ns.AutoWand
ui:emit("PLAYER_ENTERING_WORLD")
assert(not W.driver and not W.listening, "off: nothing is made, nothing listens")

-- the secure snippet, with a stand-in for the restricted environment
local function state(newstate)
    local driver = W.driver
    local chunk = assert(loadstring("local self, stateid, newstate = ... " .. driver:GetAttribute("_onstate-wand")))
    chunk({
        CallMethod = function(_, name) driver[name](driver) end,
        ClearBindings = function() over = {} end,
        GetAttribute = function(_, name) return driver:GetAttribute(name) end,
        SetBindingClick = function(_, priority, key, button, click)
            assert(priority == false)
            over[key] = "CLICK " .. button .. ":" .. click
        end,
    }, "wand", newstate)
end

db.autoWand = true
W.Apply()
local button = env.FlareUIWandButton
local cond = "[@mouseover,harm,nodead,equipped:Wands]"
assert(drivers[W.driver] == cond .. " shoot; native")
assert(button:GetAttribute("type") == "macro" and button:GetAttribute("useOnKeyDown") == false)
assert(button:GetAttribute("macrotext") == "/target " .. cond .. "\n/stopattack " .. cond .. "\n/cast " .. cond .. " !Shoot")

-- the first state is no switch; later ones are, for a moment
ui.time = 10
state("native")
assert(not next(over) and not ns.WandRebound(), "the first state")
state("shoot")
assert(over.BUTTON2 == W.COMMAND and over["SHIFT-BUTTON2"] == W.COMMAND and over["ALT-CTRL-SHIFT-BUTTON2"] == W.COMMAND)
assert(ns.WandRebound(), "the game's UPDATE_BINDINGS is ours")
local applied = 0
local apply = W.Apply
W.Apply = function() applied = applied + 1 return apply() end
ui:emit("UPDATE_BINDINGS")
assert(applied == 0, "our own switch asks nothing")
ui.time = 11
assert(not ns.WandRebound())
ui:emit("UPDATE_BINDINGS")
assert(applied == 1 and over.BUTTON2 == W.COMMAND, "asked again, nothing changed, the switch stays")

-- the camera: a small move is a click, a real one turns it until the release
local function at(x, y) ui.cursorX, ui.cursorY = x, y end
at(100, 100)
held = true
ui:emit("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(not W.press, "another button")
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
at(103, 100)
W.events:RunScript("OnUpdate", 0.01)
assert(not looking)
at(108, 100)
W.events:RunScript("OnUpdate", 0.01)
assert(looking, "dragged: the camera turns")
held = false
ui:emit("GLOBAL_MOUSE_UP", "RightButton")
ui:flushTimers()
assert(not looking and not W.turning and not W.events:GetScript("OnUpdate"))
-- a release that went unheard
held = true
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
held = false
W.events:RunScript("OnUpdate", 0.01)
assert(not W.press)
-- the game's own click is left alone
state("native")
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
assert(not W.press, "not our click")

-- a modifier with a binding of its own keeps it
ui.time = 20
base["CTRL-BUTTON2"] = "JUMP"
ui:emit("UPDATE_BINDINGS")
state("native")
state("shoot")
assert(over["CTRL-BUTTON2"] == nil and over["ALT-BUTTON2"] == W.COMMAND)
-- Keep Modified: only the plain click, and none with a modifier held
db.autoWandKeepModified = true
W.Apply()
assert(drivers[W.driver]:find("nomod,equipped:Wands", 1, true))
state("native")
state("shoot")
assert(over.BUTTON2 == W.COMMAND and over["SHIFT-BUTTON2"] == nil and over["ALT-BUTTON2"] == nil)
-- with a modifier held the press is the game's
mod.shift = true
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
assert(not W.press)
mod.shift = false

-- a fight: nothing secure is touched; its end catches up
ui.combat = true
db.autoWand = false
W.Apply()
assert(drivers[W.driver], "waits for the fight's end")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(not drivers[W.driver] and not next(over) and not W.listening, "off again")
-- turned on in a fight, or a reload in one: it starts as the fight ends
for _, start in ipairs({ W.Apply, function() ui:emit("PLAYER_ENTERING_WORLD") end }) do
    db.autoWand = true
    ui.combat = true
    start()
    assert(not drivers[W.driver], "nothing secure is touched in the fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(drivers[W.driver], "on once the fight ends")
    db.autoWand = false
    W.Apply()
    assert(not drivers[W.driver] and not W.listening)
end

-- where it can't work, right-click stays the game's
db.autoWand = true
for _, case in ipairs({
    { function() known = false end, function() known = true end, "Shoot not learned" },
    { function() pad = true end, function() pad = false end, "Gamepad Mode" },
    { function() base.BUTTON2 = "JUMP" end, function() base.BUTTON2 = "TURNORACTION" end, "right-click bound to something else" },
    { function() over.BUTTON2 = "CLICK Other:LeftButton" end, function() over = {} end, "another addon's right-click" },
    { function() wandName = "Wa;nds" end, function() wandName = "Wands" end, "a name no macro can hold" },
    { function() wandName = nil end, function() wandName = "Wands" end, "no name" },
    { function() db.enabled = false end, function() db.enabled = nil end, "Quality of Life off" },
}) do
    case[1]()
    W.Apply()
    assert(not drivers[W.driver], case[3])
    case[2]()
    W.Apply()
    assert(drivers[W.driver], case[3] .. ": back")
end
print("PASS: Auto Wand binding, modifiers, camera drag and where it steps back")
