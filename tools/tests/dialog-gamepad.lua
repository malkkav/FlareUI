local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local controller, gamepad = nil, false
local messages, vibration, actions, bindings, changes = {}, {}, {}, {}, {}
env.print = function(text) messages[#messages + 1] = text end
env.GetLocale = function() return "enUS" end
env.NUM_CHAT_WINDOWS = 1
env.LibStub = function() return { IsInEditMode = function() return false end } end
env.C_AddOns.IsAddOnLoaded = function(name) return name == controller end
env.C_InputInterfaceStyle = { GetCurrentStyle = function() return gamepad and 1 or 0 end }
env.Enum = { InputDeviceInterfaceType = { Gamepad = 1 } }
env.SetCVar = function(key, value) changes[#changes + 1] = { key, value } end
env.GetBindingKey = function(action, mode)
    assert(mode == 1)
    if action == "GAMEPADLEFTMOD" then return "PADLSHOULDER" end
end
local labels = { PADLSHOULDER = "LB", PADRTRIGGER = "RT", PADLSTICK = "L3", PADRSTICK = "R3", PAD1 = "A", PAD2 = "B", PAD3 = "X" }
env.GetBindingText = function(key) return labels[key] or key end
env.RegisterStateDriver = function(widget, attribute, rule) widget.driver = { attribute, rule } end
env.SetOverrideBindingClick = function(_, _, key, button) bindings[key] = button end
env.SetOverrideBinding = function(_, _, key, action) assert(not ui.combat and action == nil); bindings[key] = nil end
env.ClearOverrideBindings = function() env.wipe(bindings) end
env.UnitIsUnit = function(a, b) return a == b end
env.canaccessvalue = function() return true end
env.ReloadUI = function() error("reload blocked") end
env.C_GamePad = {
    SetVibration = function(kind, strength) vibration[#vibration + 1] = { kind, strength } end,
    StopVibration = function() vibration[#vibration + 1] = "stop" end,
}
local makeFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local f = makeFrame(kind, name, parent, template)
    function f:SetPropagateKeyboardInput(value) self.propagate = value end
    function f:GetPropagateKeyboardInput() return self.propagate end
    return f
end
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    Settings = { ButtonWidthForText = function(button, default) return math.max(default, #button:GetText() * 8) end },
    db = { profile = { tweaks = { enabled = true, gamepadPrompt = true, rumbleAlerts = true, rumbleProcs = true } } },
}
ui:load("Core.lua", ns)
ui:load("Dialog.lua", ns)
ui:load("GamepadMode.lua", ns)

local function record(action)
    return function(data, text) actions[#actions + 1] = { action, data, text } end
end
ns.Dialogs.EDIT = {
    text = "Rename %s", button1 = "Save", button2 = "Cancel", button3 = "Reset",
    hideOnEscape = true, hasEditBox = true, maxLetters = 12, showAlert = true, readable = true,
    editText = function(data) return data.initial end,
    OnAccept = record("save"), OnCancel = record("cancel"), OnAlt = record("reset"),
}
local data = { initial = "Old" }
env.UIParent:SetScale(0.5)
ns.ShowDialog("EDIT", "profile", data)
local dialog = env.FlareUIDialog
assert(dialog.Text:GetText() == "Rename profile" and dialog.Alert:IsShown() and dialog:GetScale() > 1)
assert(dialog.EditBox:GetText() == "Old" and dialog.EditBox:HasFocus())
dialog.EditBox:SetText("New")
dialog.EditBox:RunScript("OnEnterPressed")
assert(not ns.AnyDialogShown() and not dialog.EditBox:HasFocus())
assert(actions[1][1] == "save" and actions[1][2] == data and actions[1][3] == "New")
ns.ShowDialog("EDIT", "profile", data)
dialog.Button3:Click()
assert(actions[2][1] == "reset" and not dialog:IsShown())
ns.ShowDialog("EDIT", "profile", data)
dialog:RunScript("OnKeyDown", "ESCAPE")
assert(actions[3][1] == "cancel" and not dialog:IsShown())
ns.ShowDialog("EDIT", "profile", data)
ns.CancelDialog("OTHER")
assert(dialog:IsShown())
ns.CancelDialog("EDIT")
assert(actions[4][1] == "cancel")
ns.ShowDialog("EDIT", "profile", data)
dialog:Hide()
assert(#actions == 4, "Closing without choosing an answer does not run a callback")

-- a second dialog waits its turn instead of replacing the one that is up, and shows once
-- that one is answered; a waiting one cancelled (a summon that ran out) is dropped with no answer
do
    local seen = {}
    ns.Dialogs.FIRST = { text = "First", button1 = "Yes", button2 = "No", OnAccept = function() seen[#seen + 1] = "first yes" end,
        OnCancel = function() seen[#seen + 1] = "first no" end }
    ns.Dialogs.SECOND = { text = "Second %s", button1 = "Yes", button2 = "No", OnAccept = function(d) seen[#seen + 1] = "second yes " .. d end }
    ns.Dialogs.THIRD = { text = "Third", button1 = "Yes", OnAccept = function() seen[#seen + 1] = "third yes" end }
    ns.ShowDialog("FIRST")
    ns.ShowDialog("SECOND", "a", "old")
    ns.ShowDialog("SECOND", "b", "new")   -- (asked again while waiting: the newest text and data)
    ns.ShowDialog("THIRD")
    assert(dialog.Text:GetText() == "First" and ns.DialogQueued("SECOND") and ns.DialogQueued("THIRD"))
    -- pending: the one up or one waiting
    assert(ns.DialogPending("FIRST") and ns.DialogPending("SECOND") and not ns.DialogPending("EDIT"))
    ns.CancelDialog("THIRD")
    assert(not ns.DialogQueued("THIRD") and #seen == 0, "a waiting dialog cancelled: dropped, no answer")
    dialog.Button1:Click()
    assert(seen[1] == "first yes" and not dialog:IsShown())
    ui:flushTimers()
    assert(dialog:IsShown() and dialog.Text:GetText() == "Second b", "the waiting dialog comes next")
    dialog.Button1:Click()
    ui:flushTimers()
    assert(seen[2] == "second yes new" and not dialog:IsShown() and not ns.DialogQueued("SECOND"))
end

ns.Dialogs.SECURE = {
    text = "Switch layout", button1 = "Switch", button2 = "Later", padSecure = true,
    macro = function(info) return "/run C_EditMode.SetActiveLayout(" .. info.index .. ")" end,
    OnMacro = record("macro"), OnAccept = record("fallback"),
}
ns.ShowDialog("SECURE", nil, { index = 3 })
local secure = env.FlareUIDialogReload
assert(secure:IsShown() and not dialog.Button1:IsShown() and not dialog.Pad.gamepadEnabled)
assert(secure:GetAttribute("macrotext") == "/stopmacro [combat]\n/run C_EditMode.SetActiveLayout(3)")
assert(bindings.ENTER == secure:GetName() and bindings.PAD1 == secure:GetName() and bindings.PAD2 == "FlareUIDialogPadNo")
assert(env.FlareUI_ReloadParent.driver[2] == "[combat] hide; show")
secure:RunScript("PreClick", "LeftButton", true)
secure:RunScript("PostClick")
assert(actions[5][1] == "macro" and actions[5][2].index == 3 and not ns.AnyDialogShown())
assert(not next(bindings), "Override bindings are released when the dialog closes")

-- a question that pops up by itself leaves Enter to the game (the player was opening the chat)
do
    ns.Dialogs.POPUP = { text = "Left %s", button1 = "Yes", hideOnEscape = true, uninvited = true }
    ns.ShowDialog("POPUP", 10)
    dialog:RunScript("OnKeyDown", "ENTER")
    assert(dialog:IsShown() and dialog.propagate == true, "Enter goes on to the game")
    ns.UpdateDialog("POPUP", 9)
    assert(dialog.Text:GetText() == "Left 9")
    dialog:RunScript("OnKeyDown", "ESCAPE")
    assert(not dialog:IsShown(), "Escape still answers no")
    ns.ShowDialog("SECURE", nil, { index = 3, uninvited = true })
    assert(bindings.ENTER == nil and bindings.PAD1 == secure:GetName(), "nor is Enter bound to its secure yes")
    dialog:Hide()
end

ns.Dialogs.RELOAD = { text = "Reload", reloads = true, hideOnEscape = true, OnAccept = record("reload") }
ns.ShowDialog("RELOAD")
assert(secure:IsShown() and not dialog.Button1:IsShown())
ui.combat = true
ui:emit("PLAYER_REGEN_DISABLED")
assert(dialog.Button1:IsShown())
dialog.Button1:Click()
assert(actions[6][1] == "reload" and ns.reloading and secure:GetAlpha() == 0)
-- in a fight the reload waits for its end; then the client here refuses it and says so
assert(messages[#messages]:find("when this fight ends", 1, true))
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(not ns.reloading and messages[#messages]:find("/reload", 1, true))
assert(not secure:IsShown() and not next(bindings))

-- a plain dialog opened in a fight after a reload question: the old secure yes never comes back over it
do
    ns.ShowDialog("RELOAD")
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    dialog:Hide()
    ns.ShowDialog("FIRST")
    assert(dialog.Button1:IsShown())
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(dialog.Button1:IsShown() and not secure:IsShown() and not next(bindings), "the plain dialog keeps its own yes")
    dialog.Button1:Click()
    ui:flushTimers()
end

-- The Gamepad UI: a reload answered with A must be a secure press, the third answer is X, and a
-- fight gives A and B back to the game
do
    gamepad = true
    ns.Dialogs.PADRELOAD = { text = "Reload", reloads = true, hideOnEscape = true, button3 = "Never", OnAlt = record("never"), OnCancel = record("later") }
    ns.ShowDialog("PADRELOAD")
    assert(not dialog.Pad.gamepadEnabled and bindings.PAD1 == secure:GetName() and bindings.PAD2 == "FlareUIDialogPadNo" and bindings.PAD3 == "FlareUIDialogPadAlt")
    assert(secure:GetAttribute("macrotext") == "/stopmacro [combat]\n/reload" and dialog.Button3:GetText() == "X Never")
    ui:emit("PLAYER_REGEN_DISABLED")   -- (still before the lockdown)
    assert(not bindings.PAD1 and not bindings.PAD2 and not bindings.PAD3 and dialog.Button1:IsShown(), "a fight: the bar's buttons work")
    ui.combat = true
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(bindings.PAD1 == secure:GetName() and not dialog.Button1:IsShown())
    env.FlareUIDialogPadAlt:Click()
    assert(actions[#actions][1] == "never" and not ns.AnyDialogShown() and not next(bindings))
    ns.ShowDialog("PADRELOAD")
    env.FlareUIDialogPadNo:Click()
    assert(actions[#actions][1] == "later" and not next(bindings))
    -- a plain dialog reads the pad itself with a listener that passes nothing on (a passed-on press runs the
    -- game's action as ours and breaks its controller code until a /reload), off in a fight
    ns.ShowDialog("EDIT", "profile", data)
    assert(dialog.Pad.gamepadEnabled)
    local before = #actions
    assert(not dialog.Pad.propagate)
    dialog.Pad:RunScript("OnGamePadButtonDown", "PADLSHOULDER")
    assert(not dialog.Pad.propagate and dialog:IsShown(), "another button isn't passed on either")
    ui:emit("PLAYER_REGEN_DISABLED")
    ui.combat = true
    assert(not dialog.Pad.gamepadEnabled, "a fight: the pad is the game's")
    dialog.Pad:RunScript("OnGamePadButtonDown", "PAD1")
    dialog.Pad:RunScript("OnGamePadButtonDown", "PAD2")
    assert(#actions == before and dialog:IsShown())
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(dialog.Pad.gamepadEnabled)
    dialog.Pad:RunScript("OnGamePadButtonDown", "PAD3")
    assert(actions[#actions][1] == "reset" and not dialog:IsShown() and not dialog.Pad.gamepadEnabled)
    -- Blizzard's navigation is kept off frames through its own call, after a fight if need be
    local marked = {}
    env.SmartNavigation_MarkFrameIgnored = function(w) assert(not ui.combat); marked[#marked + 1] = w end
    ns.IgnorePadNav(dialog)
    ui.combat = true
    ns.IgnorePadNav(dialog.Pad)
    assert(#marked == 1)
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(marked[1] == dialog and marked[2] == dialog.Pad and dialog.smartNavigationIgnored == nil)
    gamepad = false
    ns.ShowDialog("PADRELOAD")
    assert(not bindings.PAD1, "outside the Gamepad UI the pad's buttons stay other addons'")
    dialog:Hide()
end

assert(ns.PadStickKey("L3") == "PADLSTICK" and ns.PadComboKey("L3", "TOP") == "PADCOMBO-L3")
local stick, side = ns.ParsePadCombo(ns.PadComboKey("R3", "LTRT"))
assert(stick == "R3" and side == "LTRT" and ns.KeyText("PADCOMBO-LTRT-R3") == "LB + RT + R3")
assert(not ns.ParsePadCombo("PADCOMBO-INVALID-L3") and not ns.ParsePadBar("PADBAR-ZZ-PAD1"))
assert(ns.KeyText(ns.PadBarKey("RT", "PAD1")) == "RT + A" and ns.KeyText("F1") == "F1" and ns.KeyText(nil) == "")

ui:emit("PLAYER_ENTERING_WORLD", true)
ui:flushTimers()
assert(messages[#messages]:find("7.0.4", 1, true) and messages[#messages]:find("/fui", 1, true))
-- Gamepad Mode Prompt is a Quality of Life option: no prompt with Quality of Life off
ns.db.profile.tweaks.enabled = false
ui:emit("GAME_PAD_ACTIVE_CHANGED", true)
assert(not ns.AnyDialogShown(), "no prompt with Quality of Life off")
ns.db.profile.tweaks.enabled = true
controller = "ConsolePort"
ui:emit("GAME_PAD_ACTIVE_CHANGED", true)
assert(ns.OtherControllerAddon() == "ConsolePort" and not ns.AnyDialogShown())
controller, ui.combat = nil, true
ui:emit("GAME_PAD_ACTIVE_CHANGED", true)
assert(not ns.AnyDialogShown())
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(ns.AnyDialogShown() and dialog.Button1:GetText() == "A Switch")
dialog.Pad:RunScript("OnGamePadButtonDown", "PAD1")
assert(not ns.AnyDialogShown() and changes[1][1] == "InputDeviceInterfaceStyle" and changes[1][2] == 1)
ui:flushTimers()
assert(messages[#messages]:find("The switch did not go through", 1, true))
gamepad = true
ns.ToggleGamepadMode()
assert(dialog.Text:GetText():find("keyboard and mouse", 1, true))
dialog.Pad:RunScript("OnGamePadButtonDown", "PAD2")
assert(not ns.AnyDialogShown())

ui:emit("READY_CHECK", "player")
assert(#vibration == 0)
ui:emit("READY_CHECK", "party1")
assert(vibration[1][1] == "High")
local alertTicker = ui.timers[#ui.timers]
ui:emit("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 123)
assert(alertTicker.cancelled and vibration[2][1] == "Low")
ui:emit("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 124)
assert(#vibration == 2, "Consecutive procs share a rumble throttle")
local pulseTicker = ui.timers[#ui.timers]
pulseTicker.callback(pulseTicker)
pulseTicker.callback(pulseTicker)
assert(pulseTicker.cancelled and vibration[#vibration] == "stop")
-- Proc Glow's own glows rumble too, through the same throttle
local count = #vibration
ns.ProcRumble()
assert(#vibration == count, "Proc Glow's call shares the one-second throttle")
ui.time = 102
ns.ProcRumble()
assert(#vibration == count + 1 and vibration[#vibration][1] == "Low", "a Proc Glow glow rumbles")
-- the game's big proc art (Clearcasting) rumbles too, through the same throttle
ui.time = 104
ui:emit("SPELL_ACTIVATION_OVERLAY_SHOW", 12536)
assert(#vibration == count + 2 and vibration[#vibration][1] == "Low", "the game's proc art rumbles")
ui:emit("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 12536)
assert(#vibration == count + 2, "one proc lighting both rumbles once")
-- a controller addon loaded: it rumbles itself, and one addon's stop cuts the other's pulse short
do
    controller = "EasyController"
    ui:emit("READY_CHECK", "party1")
    assert(#vibration == count + 2, "no rumble while a controller addon is loaded")
    controller = nil
    local newTicker, delay = env.C_Timer.NewTicker, nil
    env.C_Timer.NewTicker = function(d, callback) delay = d return newTicker(d, callback) end
    ui:emit("READY_CHECK", "party1")
    env.C_Timer.NewTicker = newTicker
    assert(delay == 0.25, "a pulse is sent again every quarter second")
    count = #vibration
    -- Loss of Control and Whispers, each its own choice, off by default
    local tweaks = ns.db.profile.tweaks
    ui:emit("LOSS_OF_CONTROL_ADDED", "player", 1)
    ui:emit("CHAT_MSG_WHISPER", "hi")
    assert(#vibration == count, "both off by default")
    tweaks.rumbleControl, tweaks.rumbleWhispers = true, true
    ui:emit("LOSS_OF_CONTROL_ADDED", "player", 1)
    assert(#vibration == count + 1 and vibration[#vibration][1] == "Low", "stunned: a strong rumble")
    ui.time = 200
    ui:emit("CHAT_MSG_WHISPER", "hi")
    assert(#vibration == count + 2 and vibration[#vibration][1] == "High", "a whisper: a light one")
    ui:emit("CHAT_MSG_BN_WHISPER", "hi again")
    assert(#vibration == count + 2, "a second whisper right after doesn't rumble again")
    ui.time = 203
    ui:emit("CHAT_MSG_BN_WHISPER", "later")
    assert(#vibration == count + 3, "a Battle.net whisper later does")
    local pulse = ui.timers[#ui.timers]
    while not pulse.cancelled do pulse.callback(pulse) end
    assert(vibration[#vibration] == "stop", "the pulse ends")
    tweaks.rumbleControl, tweaks.rumbleWhispers = nil, nil
    count = #vibration
    -- Rumble is a Quality of Life option: nothing with Quality of Life off
    tweaks.enabled = false
    ui.time = 300
    ui:emit("READY_CHECK", "party1")
    ns.ProcRumble()
    assert(#vibration == count, "no rumble with Quality of Life off")
    tweaks.enabled = true
end
-- ns.FadeBlizzard: a looping Alpha animation on FlareUI's own frame, aimed at Blizzard's window,
-- whose own alpha is never written
do
    local W = getmetatable(env.UIParent).__index
    if type(W) ~= "table" then W = getmetatable(env.UIParent) end
    W.SetLooping = W.SetLooping or function(self, mode) self.looping = mode end
    W.SetTarget = W.SetTarget or function(self, target) self.target = target end
    W.Restart = W.Restart or function(self) self.restarts = (self.restarts or 0) + 1; self.playing = true end
    local window = env.CreateFrame("Frame", "SomeBlizzardWindow")
    window:SetAlpha(1)
    ns.FadeBlizzard(window, 0.4)
    local fade = ns.blizzardFades[window]
    assert(fade.group:IsPlaying() and fade.group.looping == "REPEAT" and fade.anim.target == window)
    assert(fade.anim:GetParent() ~= window and window:GetAlpha() == 1, "the window itself untouched")
    ns.FadeBlizzard(window, 0.4)
    assert(not fade.group.restarts, "the same alpha: nothing to redo")
    ns.FadeBlizzard(window, 0.7)
    assert(fade.group.restarts == 1 and fade.alpha == 0.7)
    ns.FadeBlizzard(window, nil)
    assert(not fade.group:IsPlaying(), "stopped: the window's own alpha shows")
end
-- Clearcasting sends no alert in Forever: a watched spell turning free rumbles, once per proc
do
    local costs, names = { Frostbolt = 30, Fireball = 65 }, { [116] = "Frostbolt", [133] = "Fireball" }
    env.UnitClass = function() return "Mage", "MAGE" end
    env.C_Spell = env.C_Spell or {}
    env.C_Spell.GetSpellName = function(id) return names[id] end
    env.C_Spell.GetSpellPowerCost = function(name)
        return costs[name] and { { type = 0, cost = costs[name], requiredAuraID = 0 } } or nil
    end
    env.C_Spell.GetSpellInfo = function() return { castTime = 2500 } end
    ns.ProcCost.Start()
    local rumbles, procRumble = 0, ns.ProcRumble
    ns.ProcRumble = function() rumbles = rumbles + 1 end
    assert(ns.ProcCost.frame, "a class with a free-cost proc listens")
    local function check(event, unit)
        ns.ProcCost.frame:GetScript("OnEvent")(ns.ProcCost.frame, event, unit)
        ui:flushTimers()
    end
    ui.time = 110
    check("SPELL_UPDATE_USABLE")
    assert(not ns.ProcCost.free, "full cost: no proc")
    costs.Frostbolt = 0
    check("UNIT_AURA", "target")
    assert(rumbles == 0, "another unit's auras don't count")
    check("UNIT_AURA", "player")
    assert(ns.ProcCost.free and rumbles == 1, "free Frostbolt rumbles")
    ui.time = 115
    check("SPELL_UPDATE_USABLE")
    assert(rumbles == 1, "a proc that stays up rumbles once")
    costs.Frostbolt = 30
    check("SPELL_UPDATE_USABLE")
    assert(not ns.ProcCost.free, "spent")
    names[116] = nil
    costs.Fireball = 0
    ui.time = 120
    check("SPELL_UPDATE_USABLE")
    assert(rumbles == 2, "any watched spell you know")
    -- off: no checks at all
    costs.Fireball = 65
    check("SPELL_UPDATE_USABLE")
    ns.db.profile.tweaks.rumbleProcs = false
    costs.Fireball = 0
    ui.time = 125
    check("SPELL_UPDATE_USABLE")
    assert(rumbles == 2 and not ns.ProcCost.free, "Rumble on Procs off")
    ns.db.profile.tweaks.rumbleProcs = true
    -- Inner Focus frees Smite too: not Searing Light
    local pc = ns.ProcCost
    pc.watch, pc.free, pc.base = pc.WATCH.PRIEST, false, {}
    names, costs = { [15237] = "Holy Nova", [585] = "Smite", [2050] = "Lesser Heal" },
        { ["Holy Nova"] = 185, Smite = 20, ["Lesser Heal"] = 30 }
    pc.Check()
    costs["Holy Nova"], costs.Smite = 0, 0
    ui.time = 130
    pc.Check()
    assert(not pc.free and rumbles == 2, "everything free is Inner Focus")
    costs.Smite = 20
    pc.Check()
    assert(pc.free and rumbles == 3, "Holy Nova alone free is Searing Light")
    ns.ProcRumble = procRumble
end
-- Rumble on Procs off: the proc watcher has no events at all; on again: all of them come back
do
    local pc = ns.ProcCost
    assert(pc.frame:IsEventRegistered("SPELL_UPDATE_USABLE") and pc.frame:IsEventRegistered("UNIT_AURA"), "on: listening")
    ns.db.profile.tweaks.rumbleProcs = false
    pc.Refresh()
    for _, event in ipairs(pc.EVENTS) do assert(not pc.frame:IsEventRegistered(event), "off: no " .. event) end
    ns.db.profile.tweaks.rumbleProcs = true
    pc.Refresh()
    for _, event in ipairs(pc.EVENTS) do assert(pc.frame:IsEventRegistered(event), "on again: " .. event) end
end
ui.time = nil
-- a reload asked for in a fight waits for its end: the game refuses it then
do
    local wasCombat = env.InCombatLockdown
    env.InCombatLockdown = function() return true end
    local before = #messages
    ns.Reload()
    ui:flushTimers()
    assert(#messages == before + 1 and messages[#messages]:find("when this fight ends", 1, true), "not in the fight")
    env.InCombatLockdown = function() return false end
    ui:emit("PLAYER_REGEN_ENABLED")
    ui:flushTimers()
    -- (the reload is tried at the fight's end; this test client refuses it and says so)
    assert(messages[#messages]:find("/reload", 1, true), "tried at the fight's end")
    env.InCombatLockdown = wasCombat
end
-- the login line in the Gamepad UI points to the game menu's FlareUI button (no keyboard for /fui)
do
    local padUi = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local padEnv, said = padUi.env, {}
    padEnv.print = function(text) said[#said + 1] = text end
    padEnv.GetLocale = function() return "enUS" end
    padEnv.LibStub = function() return { IsInEditMode = function() return false end } end
    padEnv.C_InputInterfaceStyle = { GetCurrentStyle = function() return 1 end }
    padEnv.Enum = { InputDeviceInterfaceType = { Gamepad = 1 } }
    padEnv.C_GamePad = env.C_GamePad
    padEnv.canaccessvalue = function() return true end
    padEnv.NUM_CHAT_WINDOWS = 1
    local padNs = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        Settings = ns.Settings,
        db = { profile = { tweaks = { enabled = true } }, global = { escMenuButton = true } },
    }
    padUi:load("Core.lua", padNs)
    padUi:load("Dialog.lua", padNs)
    padUi:load("GamepadMode.lua", padNs)
    padUi:emit("PLAYER_ENTERING_WORLD", true)
    padUi:flushTimers()
    assert(said[#said]:find("Esc > FlareUI", 1, true) and not said[#said]:find("/fui", 1, true), "Gamepad UI login line")
end
print("PASS: dialogs, secure bindings, controller mode prompts and rumble")
