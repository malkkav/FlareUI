local H = dofile("tools/tests/perf-helpers.lua")
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local state = { health = 1, mana = 1 }
local db = {
    petFollowsPlayer = true,
    elements = {
        bar1 = { show = "ingroup", group = 1 },
        bar2 = { show = "always", group = 1 },
        capLeft = { show = "bar1" },
        uf_player = { show = "health", minAlpha = 15 },
        uf_target = { show = "never" },
        cdm_buffs = { show = "combat" },
    },
    groups = { { show = "combat", fadeSpeed = "fast", minAlpha = 20 }, {}, {}, {}, {} },
}
local profile = { visibility = db, actionbars = { enabled = true }, unitframes = { enabled = true },
    objectivetracker = { enabled = true }, damagemeter = { enabled = true, visibility = "hidden", showOnMouseover = true },
    chat = { enabled = true, visibility = "combat", minAlpha = 0.2, fadeSpeed = "slow" } }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = profile },
    modules = {},
    -- the gryphons follow Quality of Life (Gryphons.lua), not Action Bars
    Gryphons = { On = function() return GRYPHONS_ON ~= false end },
    RawHide = function(frame) frame:Hide() end,
    HideFrameSecurely = function(frame, on) frame.FlareUI_Hidden = on or nil end,
}
env.ns = ns
env.UnitExists = function(unit) return unit == "player" or unit == "target" and state.target end
env.UnitIsDead = function() return state.targetDead end
env.UnitCanAttack = function() return state.hostile end
env.UnitAffectingCombat = function() return false end
env.IsInGroup = function() return state.group end
env.IsInInstance = function() return state.instance end
env.IsMounted = function() return state.mounted end
env.UnitOnTaxi = function() return state.taxi end
env.GetShapeshiftFormID = function() return state.form end
env.C_Map = { GetBestMapForUnit = function() return state.map end }
env.canaccessvalue = function() return true end
env.Enum = {
    PowerType = { Mana = 0 }, LuaCurveType = { Step = 1 },
    EditModeCooldownViewerSetting = { Opacity = 1 },
    EditModeSystem = { ActionBar = 1, CooldownViewer = 2, DamageMeter = 3, ChatFrame = 4 },
    EditModeActionBarSystemIndices = { MainBar = 1, Bar2 = 2 },
    EditModeCooldownViewerSystemIndices = { BuffIcon = 3 },
}
env.C_AddOns.IsAddOnLoaded = function() return false end
-- a step curve: the value of the last point at or below the percent
env.C_CurveUtil = { CreateCurve = function()
    return { points = {}, SetType = noop,
        ClearPoints = function(curve) curve.points = {} end,
        AddPoint = function(curve, x, alpha) curve.points[#curve.points + 1] = { x, alpha } end }
end }
local function Step(curve, pct)
    local value
    for _, p in ipairs(curve.points) do if pct >= p[1] then value = p[2] end end
    return value
end
env.UnitHealthPercent = function(_, _, curve) return Step(curve, state.health) end
-- power types: 0 mana, 1 rage, 3 energy
env.UnitPowerType = function() return state.powerType or 0 end
env.UnitPowerPercent = function(_, kind, _, curve)
    local pct = ({ [0] = state.mana, [1] = state.rage, [3] = state.energy })[kind] or 1
    return Step(curve, pct)
end
env.UnitPowerMax = function() return 100 end
env.tContains = function(values, want)
    for _, value in ipairs(values) do if value == want then return true end end
    return false
end
H.loadCore(env, ns)
ns.OrderEditSettings = noop
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 }, settings = {} }
function edit:RegisterCallback(event, callback) self[event] = callback end
function edit:Defer() return false end
function edit:RefreshOpenSettings() self.refreshed = true end
function edit:AddSystemSettings(system, rows, index) self.settings[system .. "/" .. (index or 0)] = rows end
-- FlareUI's own frames with settings of their own (the quest tracker here): Fading joins them unbuilt
edit.own, edit.extended = {}, {}
function edit:ExtendFrameSettings(frame, extra)
    if not self.own[frame] then return false end
    self.extended[frame] = extra
    return true
end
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
function Widget:SetDrawBling(on) self.bling = on end
function Widget:GetDrawBling() return self.bling end

local function frame(name, parent)
    return env.CreateFrame("Frame", name, parent or env.UIParent)
end
local a, b = frame("MainActionBar"), frame("MultiBarBottomLeft")
local cap = frame(nil, a)
a.EndCaps = { LeftEndCap = cap }
local aButton, bButton = frame(nil, a), frame(nil, b)
aButton.cooldown, bButton.cooldown = frame(nil, aButton), frame(nil, bButton)
aButton.cooldown:SetDrawBling(true)
bButton.cooldown:SetDrawBling(false)
a.actionButtons, b.actionButtons = { aButton }, { bButton }
local blizzViewer = frame("BuffIconCooldownViewer")
function blizzViewer:GetSettingValue(setting) assert(setting == 1); return 60 end
ns.CooldownManager = { Started = function() return true end, Enabled = function() return true end }
local holders, unitButtons = {}, {}
for _, unit in ipairs({ "player", "target", "pet" }) do
    holders[unit] = frame()
    unitButtons[unit] = frame(nil, holders[unit])
end
ns.UnitFrames = {
    initialized = true,
    GetFadeFrame = function(_, unit) return holders[unit] end,
    GetUnitButton = function(_, unit) return unitButtons[unit] end,
    IsMouseOverUnit = function(_, unit) return unitButtons[unit]:IsMouseOver() end,
}
local rbHolders = { power = frame(), mana = frame() }
ns.ResourceBars = { initialized = true, GetHolder = function(_, bar) return rbHolders[bar] end }
local quest = frame()
edit.own[quest] = true
ns.ObjectiveTracker ={ GetFrame = function() return quest end, SetNever = function(self, on) self.never = on end }
-- (12-18) the three Scrolling Combat Text boxes
local sct = { damage = frame("FlareUI_ScrollingText_damage"), healing = frame("FlareUI_ScrollingText_healing"),
    other = frame("FlareUI_ScrollingText_other") }
for _, box in pairs(sct) do edit.own[box] = true end
profile.tweaks = { enabled = true, scrollingText = true }
local meter = frame("DamageMeter")
ns.DamageMeter = { ApplyVisibility = function(self) self.updated = (self.updated or 0) + 1 end }
local chat = frame("ChatFrame1")
ns.Chat = {
    fadeAlpha = 1,
    FadeApply = function(self, alpha) self.fadeAlpha = alpha; chat:SetAlpha(alpha) end,
    FadeHold = function(show) return show or state.typing end,
}
ui:load("Modules/Visibility.lua", ns)
local vis, moduleEvents = ns.Visibility, {}
function vis:RegisterEvent(event, method) moduleEvents[event] = method end
assert(vis:ShouldLoad())
vis:Init()
assert(db.mouseToken and db.fadesMoved and db.capsBar1Moved and cap.ignoreParentAlpha)
assert(vis:GetGroup("capLeft") == 1 and vis:GetShow("bar1") == "mouseover,combat")
assert(vis:GetShow("meter") == "mouseover" and vis:GetShow("chat") == "mouseover,combat,messages")
assert(vis:GetMinAlpha("chat") == 20 and vis:GetFadeIn("bar1") == "fast")
assert(not unitButtons.target:IsMouseEnabled() and holders.target:GetAlpha() == 0)
assert(holders.player:GetAlpha() == 0.15 and holders.pet:GetAlpha() == 0.15 and blizzViewer:GetAlpha() == 0)
assert(#vis:EditSystems("ab") == 2 and edit.settings["1/1"] and edit.settings["2/3"])
-- the quest tracker's Fading rows: a builder, run only when its dialog first opens
local questRows = edit.extended[quest]
assert(type(questRows) == "function", "not built at login")
local built = questRows(quest)
assert(built[1].kind == edit.SettingType.Expander and built[1].name:find("Fading", 1, true) and built[2].name == "Fade Group",
    "the Fading section when built")
-- (12-18, Uri0550) each Scrolling Combat Text box has its own Fading section
for key, box in pairs(sct) do
    local rows = edit.extended[box]
    assert(type(rows) == "function", "SCT " .. key .. ": Fading rows")
    assert(rows(box)[1].name:find("Fading", 1, true), "SCT " .. key .. ": the Fading section")
end
ui:flushTimers()
assert(ns.DamageMeter.updated and meter:IsShown())

local driver = assert(ui:find(function(widget) return widget.groups and widget.groupOf end))
local function tick(dt)
    ui.time = env.GetTime() + dt
    driver:RunScript("OnUpdate", dt)
end
local function near(value, expected) return math.abs(value - expected) < 0.001 end
tick(0.25)
assert(near(a:GetAlpha(), 0.2) and near(b:GetAlpha(), 0.2))
-- a button's cooldown flash is its own: the fade never changes it
assert(aButton.cooldown:GetDrawBling() and not bButton.cooldown:GetDrawBling())
a.mouseOver = true
tick(0.1)
assert(near(a:GetAlpha(), 0.7) and near(cap:GetAlpha(), 0.7))
tick(0.1)
assert(a:GetAlpha() == 1 and b:GetAlpha() == 1)
a.mouseOver = false
tick(0.05)
assert(a:GetAlpha() == 1, "a group stays visible across a short mouse gap")
tick(0.05)
assert(a:GetAlpha() < 1)
tick(0.5)
assert(near(a:GetAlpha(), 0.2))

-- A moved button fades on its own, then hands fading back to its bar when reparented.
a.mouseOver = true
tick(0.25)
aButton:SetParent(env.UIParent)
a.mouseOver = false
vis:Wake()
tick(1)
assert(a:GetAlpha() == 1 and near(aButton:GetAlpha(), 0.2))
aButton.mouseOver = true
tick(0.25)
assert(aButton:GetAlpha() == 1 and b:GetAlpha() == 1)
aButton:SetParent(a)
aButton.mouseOver = false
tick(0.25)
assert(aButton:GetAlpha() == 1 and near(a:GetAlpha(), 0.2))

state.health = 0.7
ui:emit("UNIT_HEALTH", "player")
assert(holders.player:GetAlpha() == 1)
state.health = 1
ui:emit("UNIT_HEALTH", "player")
assert(near(holders.player:GetAlpha(), 0.15))
vis:SetShow("uf_player", "mana")
state.mana = 0.6
ui:emit("UNIT_POWER_UPDATE", "player", "ENERGY")
assert(near(holders.player:GetAlpha(), 0.15))
ui:emit("UNIT_POWER_UPDATE", "player", "MANA")
assert(holders.player:GetAlpha() == 1)
state.mana = 1
-- the Power bar: Not Empty for rage, Missing Power for energy or mana, on your current power;
-- the Mana bar: Missing Mana
local SPEC = vis.POWER_SPEC
assert(SPEC.rivals.power == "notempty" and SPEC.rivals.notempty == "power", "one of the two: the same hidden value")
state.powerType, state.rage = 1, 0
ns.db.profile.unitframes = ns.db.profile.unitframes or {}
local oldResource = ns.db.profile.unitframes.resource
ns.db.profile.unitframes.resource = { enabled = true }
vis:SetShow("rb_power", "notempty")
tick(2)
assert(rbHolders.power:GetAlpha() < 1, "no rage: faded")
state.rage = 0.3
ui:emit("UNIT_POWER_UPDATE", "player", "RAGE")
assert(rbHolders.power:GetAlpha() == 1, "rage: shown")
state.powerType, state.energy = 3, 1
ui:emit("UNIT_DISPLAYPOWER", "player")
assert(rbHolders.power:GetAlpha() == 1, "a full energy bar is not empty")
vis:SetShow("rb_power", "power")
assert(rbHolders.power:GetAlpha() < 1, "Missing Power: full energy fades")
state.energy = 0.4
ui:emit("UNIT_POWER_UPDATE", "player", "ENERGY")
assert(rbHolders.power:GetAlpha() == 1, "energy spent: shown")
vis:SetShow("rb_mana", "mana")
assert(rbHolders.mana:GetAlpha() < 1, "full mana: faded")
state.mana = 0.5
ui:emit("UNIT_POWER_UPDATE", "player", "MANA")
assert(rbHolders.mana:GetAlpha() == 1, "Missing Mana on the Mana bar")
vis:SetShow("rb_power", "always")
vis:SetShow("rb_mana", "always")
ns.db.profile.unitframes.resource = oldResource
vis:Refresh()
state.powerType, state.mana = nil, 0.6

vis[moduleEvents.PLAYER_REGEN_DISABLED](vis, "PLAYER_REGEN_DISABLED")
tick(0.5)
assert(a:GetAlpha() == 1 and blizzViewer:GetAlpha() == 1 and chat:GetAlpha() == 1)
vis[moduleEvents.PLAYER_REGEN_ENABLED](vis, "PLAYER_REGEN_ENABLED")
tick(0.6)
assert(near(a:GetAlpha(), 0.2) and blizzViewer:GetAlpha() == 0)
vis:SetShow("cdm_buffs", "always")
assert(blizzViewer:GetAlpha() == 0.6, "Blizzard's own viewer opacity is restored")

vis:SetShow("quest", "never")
local part = frame(nil, quest)
env.GameTooltip:SetOwner(part, "ANCHOR_RIGHT")
env.GameTooltip:Show()
assert(ns.ObjectiveTracker.never and not env.GameTooltip:IsShown())
env.EditModeManagerFrame:Show()
tick(0.25)
assert(unitButtons.target:IsMouseEnabled() and holders.target:GetAlpha() == 1 and a:GetAlpha() == 1)
env.GameTooltip:Show()
assert(env.GameTooltip:IsShown())
env.EditModeManagerFrame:Hide()
assert(not unitButtons.target:IsMouseEnabled() and holders.target:GetAlpha() == 0)
vis:SetGroup("bar2", 0)
assert(vis:GetGroup("bar2") == 0 and vis:GetShow("bar2") == "mouseover,combat" and vis:GetMinAlpha("bar2") == 20)
vis:SetShow("bar1", "ingroup")
assert(vis:GetShow("capLeft") == "ingroup" and vis:GetShow("bar2") == "mouseover,combat")
assert(not vis.ShowRule("attackable"))
state.target, state.targetDead, state.hostile = true, false, true
assert(vis.ShowRule("hastarget") and vis.ShowRule("attackable"))
state.targetDead = true
assert(not vis.ShowRule("attackable"))
state.form = 3
assert(not vis.ShowRule("unmounted"))
state.form, state.map = nil, 1453
assert(vis.ShowRule("unmounted") and vis.ShowRule("city") and not vis.ShowRule("notcity"))
-- Out of Combat: shows out of a fight, goes in one; with In Combat ticked too, always
do
    assert(vis.ShowRule("nocombat") and not vis.ShowRule("combat"), "out of a fight: Out of Combat shows")
    ui.combat = true
    assert(not vis.ShowRule("nocombat") and vis.ShowRule("combat"), "in a fight: Out of Combat hides")
    assert(vis.ShowRule("combat,nocombat"), "both ticked: shows in and out of fights")
    ui.combat = false
end
-- (12-12) Casting: shows while a cast or channel is under way, read by the count of values (they can be secret)
do
    local SECRET = {}
    local casting, channel = nil, nil
    env.UnitCastingInfo = function() if casting then return casting end end
    env.UnitChannelInfo = function() if channel then return channel end end
    assert(not vis.ShowRule("casting"), "nothing cast: hidden")
    casting = SECRET
    assert(vis.ShowRule("casting"), "a cast with secret values: shown")
    casting, channel = nil, SECRET
    assert(vis.ShowRule("casting"), "a channel: shown")
    channel = nil
    -- its events only while some frame has it ticked, each one checks the frames again
    vis.WatchCasts(true)
    local watch = vis.castWatch
    assert(watch.events.UNIT_SPELLCAST_START and watch.events.UNIT_SPELLCAST_CHANNEL_STOP, "the cast events")
    local marked = false
    local mark = vis.MarkAllDirty
    vis.MarkAllDirty = function() marked = true end
    watch:RunScript("OnEvent", "UNIT_SPELLCAST_START", "player")
    assert(marked, "a cast starting checks the frames again")
    vis.MarkAllDirty = mark
    vis.WatchCasts(false)
    assert(not watch.events.UNIT_SPELLCAST_START, "none ticked: no cast events")
    local toks = ns.Conditions.MOUSE_TOKENS
    for i, t in ipairs(toks) do if t == "casting" then assert(toks[i - 1] == "nocombat", "Casting follows Out of Combat") end end
end
-- the Edit Mode and panel lists offer it right after In Combat
do
    local toks = ns.Conditions.MOUSE_TOKENS
    local at
    for i, t in ipairs(toks) do if t == "nocombat" then at = i end end
    assert(at and toks[at - 1] == "combat", "Out of Combat follows In Combat")
end
-- the city answer is kept a second, then asked again
do
    local wasMap, wasTime = state.map, ui.time
    state.map = nil
    assert(vis.ShowRule("city"), "within a second: the kept answer")
    ui.time = (ui.time or 100) + 1.5
    assert(not vis.ShowRule("city") and vis.ShowRule("notcity"), "a second later: asked again")
    state.map, ui.time = wasMap, wasTime
    vis.capitalCache.at = -1
end
-- Slower Hide Speed through the shared fader: 55% after 2 s, a rest, then gone; showing again mid-fade
-- cancels it, and the next fade starts its stages afresh
vis:SetElementFade("bar2", "fadeIn", "instant")
vis:SetElementFade("bar2", "fadeOut", "slower")
assert(vis:GetFadeOut("bar2") == "slower" and vis:GetMinAlpha("bar2") == 20)
local function run(seconds)
    for _ = 1, math.floor(seconds / 0.05 + 0.5) do tick(0.05) end
    return b:GetAlpha()
end
local function nearly(value, expected) return math.abs(value - expected) < 0.04 end
b.mouseOver = true
assert(run(0.3) == 1)
b.mouseOver = false
run(0.1)                                    -- past the short grace before a fade starts
assert(nearly(run(2), 0.55), "first stage: 55% after 2 s")
assert(nearly(run(1), 0.55), "rests at 55%")
b.mouseOver = true
assert(run(0.2) == 1, "showing again cancels the fade at once")
b.mouseOver = false
run(0.1)
assert(nearly(run(2), 0.55), "restarted: the first stage again")
assert(nearly(run(1.5), 0.55), "restarted: the rest runs its full 2 s (it was cut short before)")
assert(run(1) < 0.55, "then it finishes")
assert(nearly(run(0.5), 0.2), "down to Faded Opacity")
-- Opacity: as see-through as that when it shows, never under its Faded Opacity
do
    assert(vis:GetMaxAlpha("bar2") == 100)
    vis:SetElementFade("bar2", "maxAlpha", 60)
    b.mouseOver = true
    for _ = 1, 10 do run(0.2) end
    assert(nearly(run(0.2), 0.6), "shows at 60%")
    vis:SetElementFade("bar2", "maxAlpha", 10)
    for _ = 1, 40 do run(0.2) end
    local v = run(0.2) assert(nearly(v, 0.2), "not under Faded Opacity " .. tostring(v) .. " " .. vis:GetMinAlpha("bar2"))
    vis:SetElementFade("bar2", "maxAlpha", nil)
    for _ = 1, 10 do run(0.2) end
    assert(run(0.2) == 1)
    b.mouseOver = false
    for _ = 1, 30 do run(0.2) end
end

-- Fade Delay: a frame stays its Fade Delay after its last reason to show, then fades
vis:SetElementFade("bar2", "fadeOut", "instant")
assert(vis:GetFadeDelay("bar2") == 0, "0 to start: today's fade")
vis:SetFadeDelay("bar2", 2)
assert(vis:GetFadeDelay("bar2") == 2 and db.elements.bar2.fadeDelay == 2)
b.mouseOver = true
assert(run(0.2) == 1)
b.mouseOver = false
assert(run(1.5) == 1, "still shown inside its Fade Delay")
assert(nearly(run(0.8), 0.2), "faded once the delay is over")
-- in a fade group the delay is the group's, shared by every member, and joining carries it over
vis:SetFadeDelay("bar1", 3)
assert(db.groups[1].fadeDelay == 3 and vis:GetFadeDelay("capLeft") == 3)
vis:SetGroup("bar2", 2)
assert(db.groups[2].fadeDelay == 2, "the first member brings its delay")
-- the chat keeps its own, and frames the game shows and hides itself have none
assert(vis:GetFadeDelay("chat") == 5 and vis:GetFadeDelay("uf_target") == 0)
local function hasDelayRow(rows)
    for _, row in ipairs(rows) do if row.name == "Fade Delay" then return true end end
    return false
end
assert(hasDelayRow(vis:UnitFrameSettings("player")) and hasDelayRow(vis:UnitFrameSettings("pet")))
assert(not hasDelayRow(vis:UnitFrameSettings("target")) and not hasDelayRow(vis:UnitFrameSettings("focus")))
assert(hasDelayRow(vis:ResourceBarSettings("power")) and not hasDelayRow(vis:ResourceBarSettings("swingMain")))
assert(not hasDelayRow(vis:PlayerCastSettings()))
-- the separate threat window: a Fade Delay of its own once it fades apart from the meter (Ric 12-15)
do
    local function delayRow(rows)
        for _, row in ipairs(rows) do if row.name == "Fade Delay" then return row end end
    end
    local row = assert(delayRow(vis.ElementSettings("threat")), "the threat window has Fade Delay")
    assert(row.default == 0 and row.get() == 0, "0 to start: today's fade")
    assert(row.hidden() == true, "Same as Meter: it fades with the meter, by the meter's delay")
    local was = vis:GetShow("threat")
    vis:SetShow("threat", "combat")
    assert(not row.hidden(), "its own Visibility: its own delay")
    row.set(nil, 4)
    assert(vis:GetFadeDelay("threat") == 4)
    row.set(nil, 0)
    vis:SetShow("threat", was)
end

-- in a fade group, ticking a condition on one member keeps those only another member has
vis:SetGroup("bar2", 2)
vis:SetShow("bar2", "mouseover,messages")
assert(vis.Toggled("bar2", "combat"):find("messages", 1, true), "the chat's New Messages stays in the group")
assert(vis.Toggled("bar2", "always") == "always")
vis:SetShow("bar2", "mouseover,inuse")
assert(vis.Toggled("bar2", "combat"):find("inuse", 1, true), "any choice this frame doesn't have stays")
vis:SetShow("bar2", "mouseover")
-- Missing Health and Missing Mana never go together, in a group either
vis:SetGroup("uf_pet", 4)
vis:SetShow("uf_pet", "mana")
assert(vis.Toggled("uf_pet", "health") == "health", vis.Toggled("uf_pet", "health"))
assert(vis.Toggled("uf_pet", "combat"):find("mana", 1, true), "another member's Missing Mana stays otherwise")
vis:SetGroup("uf_pet", 0)
-- Never can't lead a group: a frame that brings it starts the group on Always
vis:SetGroup("bar2", 0)
vis:SetShow("bar2", "never")
vis:SetGroup("bar2", 3)
assert(vis:GetShow("bar2") == "always", vis:GetShow("bar2"))
do
    local casting
    for _, token in ipairs(vis.CHAT_SPEC.tokens) do casting = casting or token == "casting" end
    assert(casting, "the chat's menu lists When Casting, so a click on it does something")
end
vis:SetGroup("bar2", 0)
vis:SetShow("bar2", "mouseover")
assert(vis.Toggled("bar2", "combat") == "mouseover,combat")

-- A bar faded to nothing that the pointer doesn't bring back takes no clicks: not during its fade, not
-- while a fight or a drag could need it, and never on a bar with Mouseover or a Faded Opacity
vis:SetShow("bar2", "ingroup")
vis:SetElementFade("bar2", "fadeOut", "instant")
vis:SetFadeDelay("bar2", 0)
db.elements.bar2.minAlpha = 0
vis:Refresh()
run(0.5)
assert(b:GetAlpha() == 0 and not bButton:IsMouseEnabled() and vis.mouseOff.bar2 == b)
assert(aButton:IsMouseEnabled(), "Faded Opacity above 0: still there to click")
state.group = true
vis:Wake()
tick(0.1)
assert(bButton:IsMouseEnabled() and not vis.mouseOff.bar2, "shown: clickable from the first frame of its fade")
state.group = false
run(0.5)
assert(not bButton:IsMouseEnabled())
vis[moduleEvents.PLAYER_REGEN_DISABLED](vis, "PLAYER_REGEN_DISABLED")
assert(bButton:IsMouseEnabled(), "its mouse back as a fight starts")
run(0.5)
assert(bButton:IsMouseEnabled() and b:GetAlpha() == 0, "... and for all of it")
ui.combat = true
run(0.5)
vis[moduleEvents.PLAYER_REGEN_ENABLED](vis, "PLAYER_REGEN_ENABLED")
assert(bButton:IsMouseEnabled(), "not touched in combat lockdown")
ui.combat = false
run(1.2)
vis:Wake()
run(0.2)
assert(not bButton:IsMouseEnabled())
ns.ActionBars = { fcm = { wasDragging = true } }
vis:Wake()
run(0.3)
assert(bButton:IsMouseEnabled(), "a drag shows the bars and gives the mouse back")
ns.ActionBars.fcm.wasDragging = false
run(0.5)
assert(not bButton:IsMouseEnabled())
vis:SetShow("bar2", "mouseover")
run(0.5)
assert(bButton:IsMouseEnabled(), "Mouseover needs the pointer")
vis:SetShow("bar2", "never")
assert(not bButton:IsMouseEnabled())
env.EditModeManagerFrame:Show()
assert(bButton:IsMouseEnabled(), "Edit Mode shows it")
env.EditModeManagerFrame:Hide()
assert(not bButton:IsMouseEnabled())
vis:SetShow("bar2", "always")
assert(bButton:IsMouseEnabled())
ns.ActionBars = nil

-- the micro menu and the bag bar on Never: see-through and no clicks either, their
-- buttons found among the children (the menu's sit one level down, in MicroMenu)
do
    local box = env.CreateFrame("Frame", "MicroMenuContainer", env.UIParent)
    local menu = env.CreateFrame("Frame", "MicroMenu", box)
    local micro = env.CreateFrame("Button", nil, menu)
    local bags = env.CreateFrame("Frame", "BagsBar", env.UIParent)
    local backpack = env.CreateFrame("Button", nil, bags)
    assert(micro:IsMouseEnabled() and backpack:IsMouseEnabled())
    vis:SetShow("menu", "never")
    vis:SetShow("bags", "never")
    vis:Refresh()
    assert(box:GetAlpha() == 0 and not micro:IsMouseEnabled(), "micro menu on Never takes no clicks")
    assert(bags:GetAlpha() == 0 and not backpack:IsMouseEnabled(), "bag bar on Never takes no clicks")
    vis:SetShow("menu", "always")
    vis:SetShow("bags", "always")
    vis:Refresh()
    assert(micro:IsMouseEnabled() and backpack:IsMouseEnabled(), "back to Always: clickable again")
end

-- Sharp Outline's texts go with a bar faded right out, and come back with it; other outlines are left alone
do
    local function Text(flags)
        local fs = { alpha = 1, GetFont = function() return "font", 12, flags end }
        function fs:SetAlpha(alpha) self.alpha = alpha end
        return fs
    end
    local sharp, plain, timer = Text("OUTLINE, SLUG"), Text("OUTLINE"), Text("OUTLINE, SLUG")
    local bar = { actionButtons = { { HotKey = sharp, Count = plain, cooldown = { GetCountdownFontString = function() return timer end } } } }
    vis.SetBarTexts(bar, 0.5)
    assert(sharp.alpha == 1)
    vis.SetBarTexts(bar, 0)
    assert(sharp.alpha == 0 and timer.alpha == 0 and plain.alpha == 1)
    vis.SetBarTexts(bar, 0.02)
    assert(sharp.alpha == 1 and timer.alpha == 1)
end
-- the Raid Manager switch is Quality of Life's: it works with Action Bars, and every other module, off
local manager = frame("CompactRaidFrameManager")
db.hideRaidManager, db.hidePetBar = true, true
local pet = frame("PetActionBar")
profile.actionbars.enabled = false
vis:Refresh()
assert(manager.FlareUI_Hidden and not pet.FlareUI_Hidden, "Blizzard's bars come with Action Bars")
env.EditModeManagerFrame:Show()
manager:Show()
assert(not manager:IsShown(), "Edit Mode's samples don't bring it back")
env.EditModeManagerFrame:Hide()

-- In a Battleground: battlegrounds and arenas, split off In an Instance (dungeons and raids)
local kind
env.IsInInstance = function() return kind ~= nil, kind end
kind = "pvp"
assert(vis.ShowRule("pvp") and not vis.ShowRule("instance"))
kind = "arena"
assert(vis.ShowRule("pvp") and not vis.ShowRule("instance"))
kind = "party"
assert(vis.ShowRule("instance") and not vis.ShowRule("pvp"))
kind = nil
assert(not vis.ShowRule("instance") and not vis.ShowRule("pvp"))
-- saved In an Instance gets In a Battleground once, so nothing changes for anyone
local old = { elements = { meter = { show = "mouseover,instance" }, chat = { show = "combat" } },
              groups = { { show = "instance" }, {} } }
profile.fcm = { show = "instance,pvp" }
vis.MigratePvpSplit(old)
assert(old.pvpSplit and old.elements.meter.show == "mouseover,instance,pvp" and old.elements.chat.show == "combat")
assert(old.groups[1].show == "instance,pvp" and profile.fcm.show == "instance,pvp")
profile.fcm = nil

-- the party, raid and boss frames fade their holder; on Never their tiles take no clicks
profile.unitframes.raid = { enabled = true }
assert(#vis:GroupFrameSettings("flagCarriers") == 5, "flag carriers have the same Fading rows")
local raid, tanks = frame("FlareUI_Raid"), frame("FlareUI_RaidTanks")
local header = frame(nil, raid)
local tile = frame(nil, header)
tile:SetAttribute("unit", "raid1")
vis:SetShow("uf_raid", "never")
assert(raid:GetAlpha() == 0 and tanks:GetAlpha() == 0 and not tile:IsMouseEnabled())
vis:SetShow("uf_raid", "always")
assert(raid:GetAlpha() == 1 and tanks:GetAlpha() == 1 and tile:IsMouseEnabled())
local rows = vis:GroupFrameSettings("raid")
assert(#rows == 5 and rows[1].name == "Visibility")
profile.unitframes.raid.enabled = false
vis:SetShow("uf_raid", "never")
assert(raid:GetAlpha() == 1, "left alone with the raid frames off")

for _, key in ipairs({ "unitframes", "objectivetracker", "damagemeter", "chat", "tweaks" }) do profile[key].enabled = false end
GRYPHONS_ON = false   -- (Quality of Life off too: the gryphons don't keep it loaded)
ns.CooldownManager = nil
assert(vis:ShouldLoad(), "loaded for this switch alone")
vis:Refresh()
assert(manager.FlareUI_Hidden)
db.hideRaidManager = false
vis:Refresh()
assert(not manager.FlareUI_Hidden and not vis:ShouldLoad())

-- (, OLEDGuard) a gryphon on Always, in no group, follows bar 1's opacity, so whatever dims the bar
-- dims it; with a rule of its own (or a group) it ignores the bar's and fades on that
do
    local wasOn = profile.actionbars.enabled
    profile.actionbars.enabled = true   -- (7.1.8: the gryphons fade with the action bars, like bar 1)
    local group, show = vis:GetGroup("capLeft"), vis:GetShow("capLeft")
    vis:SetGroup("capLeft", 0)
    vis:SetShow("capLeft", "always")
    vis:Refresh()
    assert(not cap.ignoreParentAlpha, "Always: follows bar 1")
    vis:SetShow("capLeft", "combat")
    vis:Refresh()
    assert(cap.ignoreParentAlpha, "a rule of its own: its own fading")
    vis:SetShow("capLeft", show)
    vis:SetGroup("capLeft", group)
    profile.actionbars.enabled = wasOn
    vis:Refresh()
end
-- nothing to poll (no Mouseover, no chat hold): the fader sleeps once settled, and the
-- safety tick wakes it for one check
do
    ui:flushTimers()
    driver.watchesMouseover = false
    driver.SafetyTick()
    for _ = 1, 40 do tick(0.1) end
    assert(driver:GetScript("OnUpdate") == nil and math.abs(cap:GetAlpha() - 0.2) < 0.001, "faded, then asleep")
    driver.SafetyTick()
    assert(driver:GetScript("OnUpdate"), "the safety tick wakes it")
    tick(0.05)
    assert(driver:GetScript("OnUpdate") == nil, "asleep again after its check")
end
-- FlareUI's own action bars: their frames stand in for Blizzard's bars and gryphons while in use
do
    local ownBar, ownCap = env.CreateFrame("Frame", nil, env.UIParent), env.CreateFrame("Frame", nil, env.UIParent)
    local on = false
    ns.OwnBars = {
        Active = function() return on end,
        Holder = function(key) return key == "bar4" and ownBar or nil end,
        Cap = function(key) return key == "capLeft" and ownCap or nil end,
    }
    assert(vis.OwnFrame("bar4") == nil, "Blizzard's bars while ours aren't built")
    on = true
    assert(vis.OwnFrame("bar4") == ownBar and vis.OwnFrame("capLeft") == ownCap and vis.OwnFrame("xp") == nil)
    -- FlareUI's own pet bar: Hide Bars goes to its state driver (ActionBarsSmall.lua reads BarHidden), never
    -- the secure hide, and Blizzard's bar is left as FlareUI parked it
    local ownPet, updates = env.CreateFrame("Frame", nil, env.UIParent), 0
    ns.OwnBars.Holder = function(key) return key == "pet" and ownPet or nil end
    ns.OwnBars.UpdateVisibilityAll = function() updates = updates + 1 end
    profile.actionbars.enabled = true
    db.hidePetBar = true
    vis:Refresh()
    assert(updates > 0 and not ownPet.FlareUI_Hidden and vis.OwnFrame("pet") == ownPet)
    assert(vis.BarHidden("hidePetBar") == true and vis.BarHidden("hideStanceBar") == false and vis.BarHidden(nil) == false)
    profile.actionbars.enabled = false
    assert(vis.BarHidden("hidePetBar") == false, "only with Action Bars on")
    db.hidePetBar = false
    ns.OwnBars = nil
end
-- Opacity works with Always too: the frame shows at it (100 until set, so nothing changes), and the
-- row shows; Never, Only When in Use, Same as Meter and Blizzard's viewers on Always keep it hidden
do
    local function Find(rows, name)
        for _, row in ipairs(rows) do
            if row.name == name then return row end
            if type(row.rows) == "table" then local r = Find(row.rows, name) if r then return r end end
        end
    end
    profile.actionbars.enabled = true   -- (the block above left Action Bars off)
    vis:SetGroup("bar2", 0)
    vis:SetShow("bar2", "always")
    vis:Refresh()
    assert(b:GetAlpha() == 1, "Always at 100: as before")
    vis:SetElementFade("bar2", "maxAlpha", 70)
    assert(near(b:GetAlpha(), 0.7), "Always at its Opacity " .. b:GetAlpha())
    vis:SetElementFade("bar2", "maxAlpha", nil)
    assert(b:GetAlpha() == 1)
    local opacity = Find(vis:ResourceBarSettings("health"), "Opacity")
    vis:SetShow("rb_health", "always")
    assert(not opacity.hidden(), "shown on Always")
    vis:SetShow("rb_health", "never")
    assert(opacity.hidden(), "hidden on Never")
    vis:SetShow("rb_health", "combat")
    assert(not opacity.hidden())
    vis:SetShow("rb_health", "always")
    -- Blizzard's viewers on Always: their own Opacity row, so FlareUI's stays out
    local cdmOpacity = Find(edit.settings["2/3"], "Opacity")
    vis:SetShow("cdm_buffs", "always")
    local function CdmHidden() return (cdmOpacity.ownHidden or cdmOpacity.hidden)() end   -- (its own rule, not the folded section)
    assert(CdmHidden(), "a Cooldown Manager bar on Always: Blizzard's Opacity only")
    vis:SetShow("cdm_buffs", "combat")
    assert(not CdmHidden())
    vis:SetShow("rb_swingMain", "inuse")
    assert(Find(vis:ResourceBarSettings("swingMain"), "Opacity").hidden(), "hidden on Only When in Use")
    vis:SetShow("rb_swingMain", "always")
end

-- the shared Visibility and Fade Group rows read their hover text and choice names from the copy doc
-- (Never is the list's first name); a frame with its own text keeps it
do
    ns.Settings = { Text = function(_, key, field)
        if key == "ab.bar.show" and field == "desc" then return "When it shows." end
        if key == "ab.bar.group" and field == "desc" then return "Frames fade together." end
        if key == "ab.bar.show" and field == "choices" then return { "Nie", "Immer", "Maus" } end
    end }
    local rows = vis:ResourceBarSettings("health")
    assert(rows[1].name == "Fade Group" and rows[1].desc == "Frames fade together.")
    assert(rows[2].name == "Visibility" and rows[2].desc == "When it shows.")
    assert(rows[2].values[1].value == "never" and rows[2].values[1].text == "Nie")
    assert(rows[2].values[2].value == "always" and rows[2].values[2].text == "Immer" and rows[2].values[4].text == "Maus")
    local player = vis:UnitFrameSettings("player")
    for _, row in ipairs(player) do
        if row.name == "Visibility" then assert(row.desc ~= "When it shows.", "the player frame keeps its own text") end
    end
    ns.Settings = nil
end
-- the minimap's blips (player arrow, quest marks) ignore alpha: gone while it's faded, but not on a map
-- that is only see-through (Opacity 95 took them all away)
do
    local cluster = frame("MinimapCluster")
    local iconsFaded, solid
    ns.Minimap = { initialized = true, KeepSolid = function(_, alpha) solid = alpha end, SetIconsFaded = function(_, faded) iconsFaded = faded end,
        SetMapFaded = function() return true end }
    profile.minimap = { enabled = true }
    vis:SetShow("minimap", "always")
    for _, opacity in ipairs({ 100, 95, 50 }) do
        vis:SetElementFade("minimap", "maxAlpha", opacity)
        assert(near(cluster:GetAlpha(), opacity / 100), "the map at its Opacity " .. cluster:GetAlpha())
        assert(near(solid, opacity / 100), "the map learns its Opacity")
        assert(iconsFaded == false, "Always at Opacity " .. opacity .. ": the icons stay")
    end
    -- a Faded Opacity left from another Visibility changes nothing on Always
    vis:SetElementFade("minimap", "minAlpha", 100)
    assert(iconsFaded == false, "Always: Faded Opacity doesn't count")
    vis:SetElementFade("minimap", "minAlpha", 20)
    vis:SetElementFade("minimap", "maxAlpha", 95)
    vis:SetShow("minimap", "mouseover")
    tick(5) tick(5)
    assert(near(cluster:GetAlpha(), 0.2) and iconsFaded == true and solid == 0, "faded: the icons go " .. cluster:GetAlpha())
    cluster.mouseOver = true
    tick(5) tick(5)
    assert(near(cluster:GetAlpha(), 0.95) and iconsFaded == false, "shown again at 95: the icons are back")
    vis:SetShow("minimap", "never")
    assert(iconsFaded == true, "Never: gone")
    -- unticked in Edit Mode's Frames list: no fade brings it back
    vis:SetShow("minimap", "always")
    local out = true
    ns.EditHidden = function(frame) return out and frame == cluster end
    vis:SetElementFade("minimap", "maxAlpha", 80)
    tick(5) tick(5)
    assert(cluster:GetAlpha() == 0, "stays out: " .. cluster:GetAlpha())
    out = false
    vis:SetElementFade("minimap", "maxAlpha", 95)
    tick(5) tick(5)
    assert(near(cluster:GetAlpha(), 0.95), "ticked again: back at its Opacity")
    ns.EditHidden = nil
end
print("PASS: visibility migrates fades, groups bars, handles mouse and combat, and restores native opacity")
