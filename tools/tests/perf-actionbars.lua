-- Active Highlight refresh cost (: the whole ActionBars module, driven by its events and hooks).
-- A burst of action bar events makes one pass next frame plus one later safety pass; each pass reads
-- the active form once for every button, and an unreadable form leaves every button dark.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true, activeHighlight = true }
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db, fcm = { bars = {} } }, global = {} },
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.3, a = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    BorderEdgeSize = function(_, size) return size end,
    FCMActive = function() return false end,
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
}
function ns.db.RegisterCallback() end
local ace = { Embed = noop }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function(_, kind, file) return kind .. "/" .. file end } end
    if name == "FlareEditMode" then return { SettingType = { Slider = 1 } } end
    if name == "AceEvent-3.0" or name == "AceTimer-3.0" or name == "AceHook-3.0" then return ace end
    error("unexpected library " .. name)
end
-- (the timers this test counts: delay and callback, run by hand)
local timers = {}
env.C_Timer.After = function(delay, callback) timers[#timers + 1] = { delay = delay, fn = callback } end

-- Bear Form on both buttons; the form is read from the game on every pass
local formReads, broken, form = 0, false, 1
env.GetShapeshiftForm = function()
    formReads = formReads + 1
    if broken then error("unreadable form") end
    return form
end
env.GetShapeshiftFormInfo = function() return nil, nil, nil, 5487 end
local scans = 0
env.C_ActionBar = {
    HasAction = function() scans = scans + 1; return true end,
    IsAutoRepeatAction = function() return false end,
    IsCurrentAction = function() return false end,
    IsAttackAction = function() return false end,
}
env.C_Spell = { GetSpellName = function(id) return id == 5487 and "Bear Form" or nil end }
env.actionKind = "spell"   -- (the module keeps its own GetActionInfo: a test switch, not a swap)
function env.GetActionInfo() if env.actionKind == "macro" then return "macro", 7 end return env.actionKind, env.actionKind == "spell" and 5487 or 133 end
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_CVar = { GetCVar = function() return "1" end, SetCVar = noop }
env.UnitClass = function() return "Druid", "DRUID" end
env.Enum = { EditModeBagsSetting = { Size = 1 } }
env.RegisterStateDriver = noop
local Widget = getmetatable(env.UIParent)
function Widget:SetFrameRef() end
function Widget:SetLooping() end
env.print = noop
env.canaccessvalue = function() return true end

local buttons = {}
for i = 1, 2 do
    local button = env.CreateFrame("CheckButton", "ActionButton" .. i, env.UIParent)
    button.action = i
    button.icon = button:CreateTexture()
    button.NormalTexture = button:CreateTexture()
    buttons[i] = button
end
setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)   -- (the shared bar list and spell lookups)
ui:load("Modules/ActionBars.lua", ns)
local bars = ns.ActionBars
bars.RegisterEvent, bars.SecureHook = noop, function(_, ...) return env.hooksecurefunc(...) end
bars:Init()
local function lit(i) return buttons[i].FlareUI_Active and buttons[i].FlareUI_Active:IsShown() or false end
assert(lit(1) and lit(2), "Bear Form lights both buttons")
local driver = assert(ui:find(function(frame) return frame.events.UPDATE_SHAPESHIFT_FORM and frame:GetScript("OnEvent") end))
-- (a form event here stands for a real form change: the repeat check is tested on its own below)
local function event(name)
    if name == "UPDATE_SHAPESHIFT_FORM" then ns.formSeen.form, ns.formSeen.at = nil, nil end
    local reads = formReads
    driver:RunScript("OnEvent", name)
    formReads = reads   -- (the repeat check's own read at the event: the counts below are per pass)
end
-- (12-16) the first pass is a full one: every button, and which of them can ever light; the passes below walk those
assert(bars.activeAll == true)
for _, t in ipairs(timers) do t.fn() end
timers = {}
event("UPDATE_SHAPESHIFT_FORMS")
for _, t in ipairs(timers) do t.fn() end
assert(bars.activeAll == false and bars.activeFew[buttons[1]] and bars.activeFew[buttons[2]], "both lit: both on the short list")
do
    env.actionKind = "plain"
    assert(bars.CanLight(buttons[1], {}) == false, "a plain spell never lights")
    assert(bars.CanLight(buttons[1], {}) == false and bars.CanLight({ action = "pet" }, {}) == true, "stance and pet buttons always")
    env.actionKind = "macro"
    assert(bars.CanLight(buttons[1], {}) == true, "a macro: its spell can change")
    env.actionKind = "spell"
    assert(bars.CanLight(buttons[1], { ["Bear Form"] = true }) == true, "a form spell")
end
timers, scans, formReads = {}, 0, 0

-- 100 events in one frame: no work yet, one pass next frame and one safety pass later.
for i = 1, 100 do event(i % 2 == 0 and "ACTIONBAR_UPDATE_STATE" or "UNIT_SPELLCAST_SUCCEEDED") end
assert(scans == 0 and #timers == 2, "a burst is coalesced")
assert(timers[1].delay == 0 and timers[2].delay > 0)
timers[1].fn()
assert(scans == 2 and formReads == 1, "one pass: every button, one form read")
-- the safety pass still waits: a new event queues only the next frame's pass
event("UPDATE_SHAPESHIFT_FORM")
assert(#timers == 3 and timers[3].delay == 0, "the later pass is not queued twice")
timers[3].fn()
assert(scans == 4 and formReads == 2)
timers[2].fn()
assert(scans == 6 and formReads == 3, "the safety pass runs too")

assert(lit(1) and lit(2))

-- An unreadable form: the pass still runs, reads once (not again per button) and lights nothing.
broken = true
event("UPDATE_SHAPESHIFT_FORM")
assert(#timers == 5)
timers[4].fn()
assert(scans == 8 and formReads == 4 and not lit(1) and not lit(2))
timers[5].fn()
assert(scans == 10 and formReads == 5)

-- Back in the form, then out of it: the buttons follow on the next pass.
broken = false
event("UPDATE_SHAPESHIFT_FORM")
timers[6].fn()
assert(lit(1) and lit(2))
form = 0
event("UPDATE_SHAPESHIFT_FORM")
timers[8].fn()
assert(scans == 14 and formReads == 7 and not lit(1) and not lit(2))

-- Blizzard's SetChecked on action buttons (every button, on each cast) only queues the
-- shared pass: no work per button, one form read for all next frame.
form, formReads, scans = 1, 0, 0
local before = #timers
for i = 1, 2 do buttons[i]:SetChecked(true) end
assert(formReads == 0 and scans == 0 and #timers == before + 1, "SetChecked queues one pass")
timers[before + 1].fn()
assert(formReads == 1 and lit(1) and lit(2), "the pass lights both buttons")

-- (12-12) a mouseover macro drawn again (the same macro spell in its slot): no pass, and the SetChecked of an own
-- bar's button drawn again for it (flareSameMacro) queues none either
do
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    local info = env.GetActionInfo
    env.GetActionInfo = function() return "macro", 5487, "spell" end
    ui.time = 300
    driver:RunScript("OnEvent", "ACTIONBAR_SLOT_CHANGED", 1)
    assert(#timers == 2, "a macro first seen in its slot: the passes as before")
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    ui.time = 300.01
    driver:RunScript("OnEvent", "ACTIONBAR_SLOT_CHANGED", 1)
    assert(#timers == 0, "drawn again: no pass")
    buttons[1].flareSameMacro = true
    buttons[1]:SetChecked(true)
    buttons[1].flareSameMacro = nil
    assert(#timers == 0, "its SetChecked during that redraw: no pass")
    env.GetActionInfo, ui.time = info, nil
end

-- (12-16 audit) the same checked state set again queues nothing: the button library sets it twice per update and
-- on every pet aura, flag or pet bar change. A change still queues the pass.
do
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    buttons[1]:SetChecked(false)
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    buttons[1]:SetChecked(false)
    buttons[1]:SetChecked(false)
    assert(#timers == 0, "repeats: no pass")
    buttons[1]:SetChecked(true)
    assert(#timers > 0, "a change: the pass")
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
end

-- (12-16) the same form again in a flood of UPDATE_SHAPESHIFT_FORM: no pass
do
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    ui.time = 500
    ns.formSeen.form, ns.formSeen.at = nil, nil
    driver:RunScript("OnEvent", "UPDATE_SHAPESHIFT_FORM")
    assert(#timers > 0, "the first: a pass")
    for _, entry in ipairs(timers) do entry.fn() end
    timers = {}
    ui.time = 500.1
    driver:RunScript("OnEvent", "UPDATE_SHAPESHIFT_FORM")
    assert(#timers == 0, "the same form: none")
    ui.time = 500.2
    form = 2
    driver:RunScript("OnEvent", "UPDATE_SHAPESHIFT_FORM")
    assert(#timers > 0, "another form: a pass")
    for _, entry in ipairs(timers) do entry.fn() end
    timers, form, ui.time = {}, 1, nil
end

-- Switched off: the lights go out, and the SetChecked hooks that stay queue nothing more.
db.activeHighlight = false
bars:Refresh()
assert(not lit(1) and not lit(2), "switched off, the lights go out")
before = #timers
for i = 1, 2 do buttons[i]:SetChecked(true) end
assert(#timers == before, "SetChecked with Active Highlight off queues no pass")

-- Update Spell Ranks' pet scan: a spell or pet change queues it only while the option is on
local petWatch = assert(ui:find(function(frame) return frame.events.UNIT_PET and frame:GetScript("OnEvent") end))
local function petScans()
    local n = 0
    for _, entry in ipairs(timers) do if entry.fn == bars.PetRanks.Scan then n = n + 1 end end
    return n
end
bars.PetRanks.queued, timers = false, {}
db.autoRanks = false
petWatch:RunScript("OnEvent", "SPELLS_CHANGED")
petWatch:RunScript("OnEvent", "UNIT_PET", "player")
assert(petScans() == 0 and not bars.PetRanks.queued, "Update Spell Ranks off: no pet scan queued")
db.autoRanks = true
petWatch:RunScript("OnEvent", "SPELLS_CHANGED")
petWatch:RunScript("OnEvent", "UNIT_PET", "player")
assert(petScans() == 1, "on: one pet scan for the burst")
bars.PetRanks.queued, timers, db.autoRanks = false, {}, nil

print("PASS: action event bursts coalesce, later frames refresh, delayed safety remains, form snapshot handles no form")
