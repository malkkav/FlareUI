local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
env.WorldFrame = env.CreateFrame("Frame", "WorldFrame", env.UIParent)
local widget = env.CreateFrame("Frame", nil, env.UIParent)
env.GetMouseFoci = function() ui.foci = (ui.foci or 0) + 1 return { ui.overUI and widget or env.WorldFrame } end
env.UnitExists = function(unit) return unit == "mouseover" and ui.hoverUnit end
env.UnitChannelInfo = function() return ui.channeling end
env.IsModifierKeyDown = function() return ui.modified end
env.IsMouseButtonDown = function(button) return button == "RightButton" and ui.held end
env.canaccessvalue = function() return true end
env.UnitCastingInfo = function() return ui.casting end
env.SpellIsTargeting = function() return ui.targeting end
env.GetCursorInfo = function() return ui.cursorItem and "item" end
env.LootFrame = { IsShown = function() return ui.looting end }
env.IsMounted = function() return ui.mounted end
env.IsSwimming = function() return ui.swimming end
env.UnitOnTaxi = function() return ui.taxi end
env.UnitInVehicle = function() return ui.vehicle end
env.UnitIsDeadOrGhost = function() return ui.dead end
env.GetUnitSpeed = function() return ui.moving and 7 or 0 end
env.GetInventoryItemID = function() return not ui.noPole and 123 end
env.Enum = { ItemClass = { Weapon = 2 }, ItemWeaponSubclass = { Fishingpole = 20 } }
env.C_Item = { GetItemInfoInstant = function() return nil, nil, nil, nil, nil, 2, 20 end }
env.C_Spell = {
    GetSpellName = function(id) if id == 7620 or id == 7731 then return "Fishing" end end,
    GetSpellInfo = function(name) if name == "Fishing" then return true end end,
}
env.C_Timer.NewTimer = env.C_Timer.NewTicker
local bound, driver = nil, nil
env.RegisterStateDriver = function(owner, state, condition)
    assert(state == "combat" and condition == "[combat] combat; peace")
    driver = owner
end
env.SetOverrideBindingClick = function(owner, priority, key, button)
    assert(not ui.combat and owner == driver and priority and key == "BUTTON2")
    bound = button
end
env.ClearOverrideBindings = function(owner)
    assert(not ui.combat and owner == driver)
    bound = nil
end
local volumes = { Sound_MusicVolume = "0.10", Sound_AmbienceVolume = "0.5", Sound_SFXVolume = "0.2",
    Sound_EnableSFX = "0", Sound_EnableSoundWhenGameIsInBG = "0", Sound_EnableAllSound = "1", Sound_DialogVolume = "1.0" }
env.GetCVar = function(key) return volumes[key] end
env.SetCVar = function(key, value) volumes[key] = value end
local db = { fishCast = true, fishSound = true }
local global = { fishingSounds = { Sound_MusicVolume = "0.7" } }
local ns = { db = { profile = { tweaks = db }, global = global },
    IsGamepadUI = function() return ui.gamepad end }
ui:load("Modules/Fishing.lua", ns)
ui:emit("PLAYER_LOGIN")
assert(volumes.Sound_MusicVolume == "0.7" and not global.fishingSounds)
local button = env.FlareUI_FishingCast
assert(button:GetAttribute("type") == "spell" and button:GetAttribute("useOnKeyDown") == false)
-- the binding owner's secure state handler, run with a stand-in for the restricted environment: its
-- ClearBindings drops the override bindings it owns
local function combatState(newstate)
    local chunk = assert(loadstring("local self, stateid, newstate = ... " .. driver:GetAttribute("_onstate-combat")))
    setfenv(chunk, {})
    chunk({ ClearBindings = function() bound = nil end }, "combat", newstate)
end

local function click()
    ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
    ui:emit("GLOBAL_MOUSE_UP", "RightButton")
end
for _, condition in ipairs({ "overUI", "hoverUnit", "modified", "channeling", "noPole", "gamepad", "combat",
    "casting", "targeting", "cursorItem", "looting", "mounted", "swimming", "taxi", "vehicle", "dead", "moving" }) do
    ui[condition] = true
    click()
    assert(not bound, condition .. " must not arm a fishing cast")
    ui[condition] = false
end
-- a right-click without a pole in hand asks for no list of the frames under the pointer
ui.noPole, ui.foci = true, 0
click()
assert(ui.foci == 0, "no pole: the frames under the pointer are not asked for")
ui.noPole = false
ui.time = 100
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
ui.time = 100.3
ui:emit("GLOBAL_MOUSE_UP", "RightButton")
assert(not bound, "a held click is a camera action")
ui:emit("GLOBAL_MOUSE_DOWN", "RightButton")
ui.cursorX = 20
ui:emit("GLOBAL_MOUSE_UP", "RightButton")
assert(not bound, "camera travel disarms")
click()
assert(bound == "FlareUI_FishingCast" and button:GetAttribute("spell") == "Fishing")
ui.held = true
ui:flushTimers()
assert(bound, "an already held second click waits for release")
ui.held = false
button:RunScript("PostClick")
assert(not bound)
ui:flushTimers()
ui.time = 101
click()
ui:emit("GLOBAL_MOUSE_DOWN", "LeftButton")
assert(not bound, "another button breaks the double-click pair")
ui.time = 102
click()
ui:flushTimers()
assert(not bound, "an unused binding expires")
-- the first click gathered a herb or opened a chest: the second is not taken for a cast
for _, event in ipairs({ "UNIT_SPELLCAST_START", "LOOT_OPENED" }) do
    ui.time = ui.time + 1
    click()
    assert(bound == "FlareUI_FishingCast")
    ui:emit(event, "player")
    assert(not bound, event .. " disarms the double-click")
end
ui:flushTimers()
-- a fight starting drops an armed binding at once (secure: plain code can't in a fight); peace keeps it
ui.time = 110
click()
assert(bound == "FlareUI_FishingCast")
combatState("peace")
assert(bound == "FlareUI_FishingCast", "peace leaves the binding alone")
combatState("combat")
assert(not bound, "combat clears the temporary binding")
ui:flushTimers()

ui:emit("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-1", 999)
assert(volumes.Sound_MusicVolume == "0.7")
ui:emit("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-2", 7731)
assert(volumes.Sound_MusicVolume == "0.21" and volumes.Sound_AmbienceVolume == "0.15" and volumes.Sound_SFXVolume == "0.80")
assert(volumes.Sound_EnableSFX == "1" and volumes.Sound_EnableSoundWhenGameIsInBG == "1", "sound effects go on while fishing")
assert(volumes.Sound_DialogVolume == "1.0", "speech stays while the game's sound is on")
assert(global.fishingSounds.Sound_MusicVolume == "0.7")
ui:emit("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-2", 7731)
ui:emit("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-3", 7620)
ui:flushTimers()
assert(volumes.Sound_MusicVolume == "0.21", "recasting cancels the idle restoration")
ui:emit("PLAYER_STARTED_MOVING")
assert(volumes.Sound_MusicVolume == "0.7" and volumes.Sound_AmbienceVolume == "0.5" and volumes.Sound_SFXVolume == "0.2")
assert(volumes.Sound_EnableSFX == "0" and volumes.Sound_EnableSoundWhenGameIsInBG == "0", "the player's effects switch comes back")
ui:emit("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-4", 7620)
ui:emit("UNIT_SPELLCAST_CHANNEL_STOP", "player", "Cast-4", 7620)
ui:flushTimers()
assert(not global.fishingSounds and volumes.Sound_MusicVolume == "0.7")
-- all the game's sound off: on for the effects alone, music, ambience and speech silent; all back after
volumes.Sound_EnableAllSound = "0"
ui:emit("UNIT_SPELLCAST_CHANNEL_START", "player", "Cast-5", 7620)
assert(volumes.Sound_EnableAllSound == "1" and volumes.Sound_EnableSFX == "1")
assert(volumes.Sound_MusicVolume == "0" and volumes.Sound_AmbienceVolume == "0" and volumes.Sound_DialogVolume == "0")
ui:emit("PLAYER_STARTED_MOVING")
assert(volumes.Sound_EnableAllSound == "0" and volumes.Sound_EnableSFX == "0" and volumes.Sound_DialogVolume == "1")
assert(volumes.Sound_MusicVolume == "0.7" and volumes.Sound_AmbienceVolume == "0.5")
ui.combat = true
db.fishCast, db.fishSound = false, false
ns.Fishing:Apply()
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
click()
assert(not bound)
print("PASS: fishing double-click guard and restoration of the player's sound settings")
