local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local messages = {}
env.print = function(text) messages[#messages + 1] = text end
env.date = function() return "11-22 17:30:00" end
env.GetBuildInfo = function() return "1.16", "12345" end
env.UnitClass = function() return "Mage", "MAGE" end
env.LibStub = function(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function() return "test-border" end } end
end
env.canaccessvalue = function(value) return value ~= "hidden" end
env.C_Timer.NewTimer = env.C_Timer.NewTicker
local enabled, peak, recent, spikes, fps, group, memory = false, 3, 1, 2, 60, 1, 1024
env.Enum = { AddOnProfilerMetric = {} }
local metrics = env.Enum.AddOnProfilerMetric
for _, name in ipairs({
    "CountTimeOver1Ms", "CountTimeOver5Ms", "CountTimeOver10Ms", "CountTimeOver50Ms", "CountTimeOver100Ms",
    "CountTimeOver500Ms", "CountTimeOver1000Ms", "RecentAverageTime", "SessionAverageTime", "PeakTime", "EncounterAverageTime",
}) do
    metrics[name] = name
end
env.C_AddOnProfiler = {
    IsEnabled = function() return enabled end,
    GetAddOnMetric = function(_, metric)
        if metric == metrics.PeakTime then return peak end
        if metric:find("^Count") then return spikes end
        return recent
    end,
    GetOverallMetric = function() return 3 end,
    GetApplicationMetric = function() return 9 end,
}
env.GetFramerate = function() return fps end
env.GetNumGroupMembers = function() return group end
env.IsInInstance = function() return true, "party" end
env.UpdateAddOnMemoryUsage = function() assert(not ui.combat) end
env.GetAddOnMemoryUsage = function() return memory end

local ns = {
    db = { global = {}, profile = { off = { enabled = false } } },
    modules = { On = {}, Off = {}, Refuses = { ShouldLoad = function() return false end } },
    BORDER_COLOR = { r = 0.6, g = 0.4, b = 0.3 },
    IsGamepadUI = function() return false end,
}
local Widget = getmetatable(env.UIParent)
if not Widget.SetMultiLine then function Widget:SetMultiLine(value) self.multiLine = value end end
ui:load("Perf.lua", ns)
local perf = ns.Perf
perf.Command()
assert(messages[#messages]:find("isn't available", 1, true))
enabled = true
perf.Command("report")
assert(messages[#messages]:find("No recordings", 1, true))
-- the snapshot: the share the AddOns list shows (1 ms of a 9 ms game whose addons take 3: 1 / 7)
perf.Command()
local snapshot = table.concat(messages, "\n", #messages - 3)
assert(snapshot:find("14.3% in the AddOns list, 33% of all addons", 1, true), snapshot)
assert(snapshot:find("(loading screens included)", 1, true))
assert(math.abs(perf.ListShare(1, 3, 9) - 100 / 7) < 1e-9 and perf.ListShare(0, 0, 0) == 0)
perf.Command("start   Deadmines")
local ticker = ui.timers[#ui.timers]
perf.Command("start ignored")
assert(messages[#messages]:find('Already recording "Deadmines"', 1, true))
ticker.callback()
recent, fps, ui.combat, group = 2, 42, true, 5
ticker.callback()
ui:emit("ENCOUNTER_START", 1, "Mr. Smite")
recent, fps = 4, 36
ticker.callback()
ui:emit("ENCOUNTER_END", 1)
peak, spikes, ui.time = 6, 7, 105
perf.Command("stop")
local run = ns.db.global.perfRuns[1]
assert(ticker.cancelled and run.seconds == 5 and run.label == "Deadmines")
assert(run.calm.addon == 1 and run.combat.addon == 3 and run.combat.fpsMin == 36 and run.group == 5)
assert(#run.spikes == 7 and run.spikes[7] == 5, "the 500 and 1000 ms counters too")
assert(run.spikes[1] == 5 and run.newPeak == 6 and run.modules == "On" and run.memEnd == nil)
assert(run.encounters[1].name == "Mr. Smite")
perf.Command("report")
local report = env.FlareUI_PerfReport
assert(report:IsShown() and report.box:HasFocus())
assert(report.text:find("frames over 1/5/10/50/100/500/1000 ms: 5/5/5/5/5/5/5", 1, true))
assert(report.text:find("highest 60-frame average", 1, true))
assert(report.text:find("encounter Mr. Smite", 1, true) and report.text:find("1.0 MB -> in combat", 1, true))
report.box:SetText("Edited locally")
report.box:RunScript("OnTextChanged", true)
assert(report.box:GetText() == report.text)
report.box:RunScript("OnEscapePressed")
assert(not report:IsShown() and not report.box:HasFocus())
perf.Command("start")
local clearTicker = ui.timers[#ui.timers]
perf.Command("clear")
assert(clearTicker.cancelled and ns.db.global.perfRuns == nil)

local milliseconds, kilobytes = 0, 500
env.debugprofilestop = function() return milliseconds end
env.collectgarbage = function(mode) assert(mode == "count"); return kilobytes end
local function aceCallback() milliseconds = milliseconds + 2 end
local listeners = { [ns.modules.On] = aceCallback }
local ace = { events = { events = { PLAYER_LOGIN = listeners } }, messages = { events = {} } }
local basicLib = env.LibStub
env.LibStub = function(name) return name == "AceEvent-3.0" and ace or basicLib(name) end
ui:load("PerfTrace.lua", ns)
local trace = ns.T
trace.Toggle()
assert(messages[#messages]:find("needs FlareUI's trace build", 1, true))
trace.instrumented, trace.sites, ui.combat = true, 2, false
local child = trace.W("Inner", function() milliseconds = milliseconds + 5; kilobytes = kilobytes + 2 end)
local outer = trace.W("Outer", function(_, event)
    assert(event == "UNIT_AURA")
    milliseconds, kilobytes = milliseconds + 4, kilobytes + 1
    child()
    trace.After("Later", 0, function() kilobytes = kilobytes - 2 end)
    return nil, "result"
end, true)
trace.Toggle()
assert(listeners[ns.modules.On] ~= aceCallback)
local empty, result = outer({}, "UNIT_AURA")
assert(empty == nil and result == "result")
listeners[ns.modules.On]()
local traceDriver = ui:find(function(frame) return frame:GetScript("OnUpdate") ~= nil and frame:IsShown() end)
traceDriver:RunScript("OnUpdate")
ui:flushTimers()
memory = 1060
perf.Command("trace")
assert(listeners[ns.modules.On] == aceCallback and not traceDriver:IsShown())
local log = ns.db.global.perfTrace
assert(log:find("UNIT_AURA 1 calls", 1, true) and log:find("PLAYER_LOGIN 1 calls", 1, true))
assert(log:find("Outer (9.0 ms)", 1, true) and log:find("their memory reads as 0): 1", 1, true))

env.SmartNavigation = { open = true, cursor = true }
env.issecurevariable = function(t, key) return key == "open" or type(t) == "string", "TestAddon" end
ui:load("TaintWatch.lua", ns)
ns.TaintWatch.Command()
local taintTicker = ui.timers[#ui.timers]
local notes = ns.db.global.taintWatch
assert(#notes == 1 and notes[1]:find("SmartNavigation.cursor", 1, true))
taintTicker.callback()
assert(#notes == 1)
ui.combat = true
ui:emit("ADDON_ACTION_BLOCKED", "OtherAddon", "SomeAction")
assert(#notes == 2 and notes[2]:find("[combat] blocked: SomeAction", 1, true))
for _ = 1, 102 do ui:emit("ADDON_ACTION_FORBIDDEN", "OtherAddon", "SomeAction") end
assert(#notes == 100 and notes[1]:find("forbidden", 1, true))
ns.TaintWatch.Command(" REPORT ")
assert(messages[#messages]:find("SomeAction", 1, true))
ns.TaintWatch.Command()
assert(taintTicker.cancelled)
ns.TaintWatch.Command("clear")
assert(#notes == 0)
-- the chat's globals and the pad's bound keys are watched too: those stay tainted until a /reload
ui.combat = false
env.GamepadSharedUtility = { InputBindingManager = { activeBindings = { PADDUP = {} }, bindingSetStack = { {} } } }
env.issecurevariable = function(t, key)
    local poisoned = t == "LAST_ACTIVE_CHAT_EDIT_BOX" or key == "PADDUP" or key == 1
    return not poisoned, poisoned and "FlareUI" or nil
end
ns.TaintWatch.Command()
local joined = table.concat(notes, "\n")
assert(joined:find("LAST_ACTIVE_CHAT_EDIT_BOX is tainted (by FlareUI)", 1, true) and joined:find("activeBindings[PADDUP]", 1, true)
    and joined:find("bindingSetStack[1]", 1, true))
ns.TaintWatch.Command()
ns.TaintWatch.Command("clear")
-- the Gamepad UI: a quiet watch runs by itself. The bar's page or focused window first tainted by
-- FlareUI goes into the error log once, as do actions blocked for FlareUI; nothing in chat
do
    local logged, said = {}, #messages
    ns.LogError = function(where, text) logged[#logged + 1] = where .. ": " .. text end
    ns.TaintWatch.StartQuiet()
    assert(not ns.TaintWatch.quietFrame, "not with keyboard and mouse")
    ns.IsGamepadUI = function() return true end
    env.GamepadMainActionBarFrame = { PageUnit = { activeBar = 1 } }
    env.GamepadMode = { FrameControlsManager = { focusedFrame = 1 } }
    local blame = "OtherAddon"
    env.issecurevariable = function(t, key) return key ~= "activeBar", key == "activeBar" and blame or nil end
    ns.TaintWatch.StartQuiet()
    local quietTicker = ui.timers[#ui.timers]
    quietTicker.callback()
    assert(#logged == 0, "another addon's taint isn't FlareUI's to log")
    blame = "FlareUI"
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(#logged == 1 and logged[1] == "taint: PageUnit.activeBar turned tainted (fight start)")
    quietTicker.callback()
    assert(#logged == 1, "once")
    ui:emit("ADDON_ACTION_FORBIDDEN", "OtherAddon", "X")
    ui:emit("ADDON_ACTION_FORBIDDEN", "FlareUI", "SetPreferredGamepadInteractTarget()")
    assert(#logged == 2 and logged[2] == "taint: forbidden: SetPreferredGamepadInteractTarget()")
    assert(#messages == said, "quiet")
    ns.IsGamepadUI = function() return false end
end

local function chat(index, text, group)
    local window = env.CreateFrame("ScrollingMessageFrame", "ChatFrame" .. index)
    function window:ContainsMessageGroup(name) return name == group end
    function window:GetNumMessages() return 1 end
    function window:GetMessageInfo() return text end
end
chat(1, "Alba says: Hello there", "SAY")
chat(2, "hidden", "SAY")
env.FCF_GetChatWindowInfo = function(index) return index == 1 and "Main" or "Quiet" end
ui:load("SayLog.lua", ns)
local say = ns.SayLog
say.Command()
ui:emit("CHAT_MSG_SAY", "Hello there", "Alba")
ui:emit("CHAT_MSG_YELL", "Over here", "Alba")
ui:emit("CHAT_MSG_SAY", "hidden", "Alba")
ui:flushTimers()
local sayStore = ns.db.global.sayLog
assert(sayStore.on and #sayStore.notes == 3)
assert(sayStore.notes[1].line:find("text hidden", 1, true))
assert(sayStore.notes[2].line:find("MISSING from Quiet; shown in Main", 1, true))
assert(sayStore.notes[3].line:find("no chat window is set to show YELL", 1, true))
say.Command("report")
assert(messages[#messages]:find("text hidden", 1, true), "The report prints missing lines ahead of the rest")
say.Command()
ui:emit("CHAT_MSG_YELL", "Ignored", "Alba")
ui:flushTimers()
assert(not sayStore.on and #sayStore.notes == 3)
say.Command("clear")
assert(#sayStore.notes == 0)

-- /fui barlog: Blizzard's bottom bars as Edit Mode opens and closes, kept for the report
do
    local bar = env.CreateFrame("Frame", "MainActionBar", env.UIParent)
    bar:SetPoint("BOTTOM", env.UIParent, "BOTTOM", 0, 40)
    function bar:IsInDefaultPosition() return false end
    env.MainActionBar = bar
    ns.db.global = ns.db.global or {}
    local lines = ns.BarLog.Snapshot("Edit Mode closed")
    local all = table.concat(lines, " | ")
    assert(all:find("MainActionBar: shown moved", 1, true) and all:find("MultiBarBottomLeft: missing", 1, true), all)
    assert(#ns.db.global.barLog == 1)
    for _ = 1, 8 do ns.BarLog.Snapshot("again") end
    assert(#ns.db.global.barLog == 6, "the last six snapshots are kept")
end

-- (12-16) /fui perf auras: an aura container made now, on the target, and what it shows
do
    local Create, units = env.CreateFrame, {}
    env.UnitExists = function(unit) return unit == "target" and units.target end
    messages = {}
    ns.Perf.Command("auras")
    assert(messages[#messages]:find("Target something"), "no target: asks for one")
    units.target = true
    local made
    env.CreateFrame = function(kind, name, parent, template)
        if kind ~= "AuraContainer" then return Create(kind, name, parent, template) end
        assert(template == "CustomAuraContainerTemplate")
        local c = Create("Frame", name, parent)
        made = c
        c.groups, c.enabled = {}, {}
        function c:SetEditModePreviewEnabled() end
        function c:AddAuraGroup(key, filter, options)
            self.groups[key] = filter
            for n = 1, 10 do
                local b = Create("Frame", nil, self)
                if n > 1 or filter ~= "HELPFUL" then b:Hide() end
                -- (12-16, in game: a unit aura button's shown state is secret)
                if n == 2 and filter == "HARMFUL" then b.IsVisible = function() return "hidden" end end
                -- (in a fight: the button is forbidden, IsVisible errors)
                if n == 3 and filter == "HARMFUL" then b.IsVisible = function() error("forbidden object") end end
                options.initializeFrame(b)
            end
        end
        function c:SetAuraGroupEnabled(key, on) self.enabled[key] = on end
        function c:SetUnit(unit) self.unit = unit end
        return c
    end
    local styled = {}
    ns.UnitFrames = { Kit = { InitAuraButton = function(button, size, isDebuff, unit) styled[#styled + 1] = { size, isDebuff, unit } end } }
    messages = {}
    ns.Perf.Command("auras")
    env.CreateFrame = Create
    ns.UnitFrames = nil
    assert(#styled == 20 and styled[1][1] == 32 and styled[1][2] == false and styled[11][2] == true and styled[1][3] == "target",
        "every button gets FlareUI's aura icon look: Blizzard's is empty")
    assert(made and made.unit == "target" and made.groups.flareTest1 == "HELPFUL" and made.enabled.flareTest2)
    ui:flushTimers()
    local saved = ns.db.global.auraTests[1]
    assert(saved and saved.made and saved.groups == 2 and saved.buttons == 20 and saved.shown == 1 and saved.secret == 2 and not saved.fight,
        "the result is saved")
    assert(messages[#messages]:find("out of a fight") and messages[#messages]:find("1 showing"))
    while #ui.timers > 0 do ui:flushTimers() end
    assert(made.unit == "none", "the test row lets go of the target afterwards")
end

-- (12-16, B2) /fui perf timers: the aura timer text interval Blizzard's bindings start with
do
    local util = env.C_DurationUtil
    local interval = 0
    env.C_DurationUtil = { CreateDurationTextBinding = function()
        return { SetToDefaults = function() end, GetUpdateInterval = function() return interval end }
    end }
    messages = {}
    ns.Perf.Command("timers")
    assert(ns.db.global.timerInterval == 0 and table.concat(messages, " "):find("every frame", 1, true))
    interval = 0.1
    ns.Perf.Command("timers")
    assert(ns.db.global.timerInterval == 0.1)
    env.C_DurationUtil = nil
    messages = {}
    ns.Perf.Command("timers")
    assert(table.concat(messages, " "):find("No duration", 1, true))
    env.C_DurationUtil = util
end

print("PASS: performance recording, trace reports, taint observations and missing chat diagnostics")
