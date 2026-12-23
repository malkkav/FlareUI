-- Visibility's condition reads per fader pass (: the whole module, driven through its fader and events).
-- One pass reads a shared condition once for every member, a later pass reads it again, outside callers
-- never get a pass's kept answer, and an event's dirty pass doesn't reuse the previous pass's answers.
local H = dofile("tools/tests/perf-helpers.lua")
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local inGroup, reads = false, 0
local db = {
    elements = {
        bar1 = { show = "ingroup" },
        bar2 = { show = "ingroup" },
        bar3 = { show = "ingroup" },
        bar4 = { show = "mouseover" },   -- (a pointer watcher keeps the fader running every frame)
    },
    groups = { {}, {}, {}, {}, {} },
    mouseToken = true,   -- (saved after the Mouseover migration: the rule stays In a Group only)
}
local profile = { visibility = db, actionbars = { enabled = true } }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = profile },
    modules = {},
    RawHide = function(frame) frame:Hide() end,
    HideFrameSecurely = function(frame, on) frame.FlareUI_Hidden = on or nil end,
}
env.ns = ns
env.IsInGroup = function() reads = reads + 1; return inGroup end
env.UnitExists = function(unit) return unit == "player" end
env.UnitIsDead = function() return false end
env.UnitCanAttack = function() return false end
env.UnitAffectingCombat = function() return false end
env.IsInInstance = function() return false end
env.IsMounted = function() return false end
env.UnitOnTaxi = function() return false end
env.GetShapeshiftFormID = function() return nil end
env.C_Map = { GetBestMapForUnit = function() return nil end }
env.canaccessvalue = function() return true end
env.Enum = {
    PowerType = { Mana = 0 }, LuaCurveType = { Step = 1 },
    EditModeCooldownViewerSetting = { Opacity = 1 },
    EditModeSystem = { ActionBar = 1, CooldownViewer = 2, DamageMeter = 3, ChatFrame = 4 },
    EditModeActionBarSystemIndices = { MainBar = 1, Bar2 = 2, Bar3 = 3 },
    EditModeCooldownViewerSystemIndices = { BuffIcon = 3 },
}
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_CurveUtil = { CreateCurve = function()
    return { SetType = noop, ClearPoints = noop, AddPoint = noop }
end }
env.tContains = function(values, want)
    for _, value in ipairs(values) do if value == want then return true end end
    return false
end
H.loadCore(env, ns)
ns.OrderEditSettings = noop
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 } }
function edit:RegisterCallback(event, callback) self[event] = callback end
function edit:Defer() return false end
function edit:RefreshOpenSettings() end
function edit:AddSystemSettings() end
function env.LibStub(name)
    if name == "FlareEditMode" then return edit end
    if name == "AceEvent-3.0" then return { Embed = noop } end
    error("unexpected library " .. name)
end
env.HelpTip = { Show = noop, framePool = { EnumerateActive = function() return function() end end } }
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.CompactRaidFrameManager_UpdateShown = noop
env.EditModeManagerFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.EditModeManagerFrame:Hide()
env.QuickKeybindFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.QuickKeybindFrame:Hide()
local Widget = getmetatable(env.UIParent)
function Widget:SetIgnoreParentAlpha(on) self.ignoreParentAlpha = on end

local bars = {}
for i, name in ipairs({ "MainActionBar", "MultiBarBottomLeft", "MultiBarBottomRight", "MultiBarRight" }) do
    local bar = env.CreateFrame("Frame", name, env.UIParent)
    bar.actionButtons = { env.CreateFrame("Frame", nil, bar) }
    bars[i] = bar
end

ui:load("Modules/Visibility.lua", ns)
local vis, moduleEvents = ns.Visibility, {}
function vis:RegisterEvent(event, method) moduleEvents[event] = method end
assert(vis:ShouldLoad())
vis:Init()
ui:flushTimers()
for i = 1, 3 do assert(vis:GetShow("bar" .. i) == "ingroup") end

local fader = assert(ui:find(function(widget) return widget.groups and widget.groupOf end))
-- a frame; an idle fader (no fade, nothing pointed at) is woken by its safety ticker first, as in game
local function tick(dt)
    ui.time = env.GetTime() + dt
    if not fader:GetScript("OnUpdate") then fader.SafetyTick() end
    fader:RunScript("OnUpdate", dt)
end
local function send(event)
    vis[moduleEvents[event]](vis, event)
end
local function shown(i) return fader.shows[fader.groupOf["bar" .. i]] end
local function settle()
    for _ = 1, 20 do tick(0.05) end
end
settle()

-- (12-16 audit) bars 1-3 watch no pointer: the 20-a-second passes (kept running by bar 4's Mouseover) leave them be;
-- their conditions are read at the full check, every SAFETY seconds, or on an event
reads, fader.fullTimer = 0, 0
tick(0.05)
assert(reads == 0, "a pass between full checks: no read for groups the pointer can't change")
-- One full check reads In a Group once, shared by all three bars, and they all fade.
fader.fullTimer = fader.SAFETY
tick(0.1)
assert(reads == 1, "one condition read per pass, not one per member: " .. reads)
for i = 1, 3 do assert(not shown(i)) end
-- Between checks (under CHECK_INTERVAL, nothing dirty) nothing is read.
tick(0.01)
assert(reads == 1, "no read between checks")

-- The answer changes. An outside caller (resource bars, Fake CM) asks the game, not the pass's answer.
inGroup = true
assert(vis.ShowRule("ingroup"), "outside callers never use the fader's kept answer")
assert(reads == 2)
assert(not vis.ShowRule(nil) and not vis.ShowRule("mouseover"))

-- An event marks every group dirty: its pass reads afresh (the old pass's false is not reused).
send("GROUP_ROSTER_UPDATE")
assert(reads == 3, "the event's pass reads the condition again, once: " .. reads)
for i = 1, 3 do assert(shown(i), "every member sees the new answer") end

-- The next full check reads again (the kept answer lives for one pass only).
fader.fullTimer = fader.SAFETY
tick(0.1)
assert(reads == 4)
settle()
for i = 1, 3 do assert(bars[i]:GetAlpha() == 1) end

-- (12-17, D2) FlareUI's own bar on Never is hidden by its state driver: Visibility names it, and each Refresh out of a
-- fight lets the bars' drivers follow a changed choice
do
    db.elements.bar2 = { show = "never" }
    assert(vis.OwnBarNever("bar2"), "bar 2 on Never")
    assert(not vis.OwnBarNever("bar4"), "Mouseover: still shown (faded)")
    assert(not vis.OwnBarNever("bar1"), "In a Group: shown")
    profile.fcm = { bars = { bar2 = { enabled = true } } }
    assert(not vis.OwnBarNever("bar2"), "a Fake CM bar follows its own rule")
    profile.fcm = nil
    profile.actionbars.enabled = false
    assert(not vis.OwnBarNever("bar2"), "Action Bars off: nothing of ours to hide")
    profile.actionbars.enabled = true
    local updates = 0
    ns.OwnBars = { UpdateVisibilityAll = function() updates = updates + 1 end }
    vis:Refresh()
    assert(updates >= 1, "Refresh: the own bars' drivers follow")
    updates = 0
    ui.combat = true
    vis:Refresh()
    assert(updates == 0, "not in a fight (secure drivers)")
    ui.combat = false
    ns.OwnBars = nil
    db.elements.bar2 = { show = "ingroup" }
end
-- with nothing watching the pointer, each safety wake reads the conditions no event reports: at least every
-- SAFETY seconds, as those (a target dying) have no other way in
do
    db.elements.bar4 = { show = "always" }
    vis:Refresh()
    settle()
    fader:SetScript("OnUpdate", nil)
    fader.updateEnabled, fader.fullTimer, reads = false, 0, 0
    for i = 1, 3 do
        fader.SafetyTick()
        fader:RunScript("OnUpdate", 0.01)
        assert(reads == i, "safety wake " .. i .. " reads the conditions, got " .. reads)
        assert(not fader.updateEnabled, "asleep again after its check")
    end
end
print("PASS: visibility shares true/false rule results per pass, preserves uncached callers and invalidates dirty passes")
