local H = dofile("tools/tests/perf-helpers.lua")
local config = {
    enabled = true, palette = "custom", customBase = "blizzard", customColors = { absorb = { 0.1, 0.2, 0.3 }, queued = { 0.9, 0.2, 0.1 }, queueMaul = { 0.9, 0.2, 0.1 } },
    layouts = {}, font = { face = "Test Face", size = 10 },
    bars = {
        health = { enabled = true, lowHealth = true, show = "combat", font = {}, smoothBars = true },
        power = { enabled = true, gcd = true, fsr = true, font = {} },
        mana = { enabled = true, fsr = true, font = {} },
        combo = { enabled = true, look = "modern" },
        swingMain = { enabled = true, queueTint = true, waiting = true },
        swingOff = { enabled = true, waiting = true },
        swingRanged = { enabled = true, standStill = true },
        timer = { enabled = true },
    },
}
local db = { styleStart = true, resource = config, units = { player = {} }, frameFontsSeeded = true }
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
ns.defaults.profile.unitframes.resource = { bars = config.bars }
ns.db.profile.visibility = { elements = {} }
local state = { health = 82, power = 70, mana = 60, points = 2, speed = 2.5, ranged = 3, progress = {} }
local playerClass, currentType, currentToken = "DRUID", 0, "MANA"
env.Enum = {
    PowerType = { Mana = 0, Energy = 3, ComboPoints = 4 },
    PlayerSwingType = { MainHand = 1, OffHand = 2, Ranged = 3 },
    LuaCurveType = { Step = 0 },
}
env.UnitClass = function() return "Druid", playerClass end
env.UnitHealth = function() return state.health end
env.UnitHealthMax = function() return 100 end
env.UnitHealthMissing = function() return 100 - state.health end
env.UnitPowerType = function() return currentType, currentToken end
env.UnitPower = function(_, kind) return kind == 0 and state.mana or state.power end
env.UnitPowerMax = function(_, kind) return kind == 4 and 5 or 100 end
env.UnitPowerPercent = env.UnitPower
env.UnitHealthPercent = function(_, scale, curve)
    if scale and curve == env.CurveConstants.ScaleTo100 then return state.health end
    local share, alpha = state.health / 100
    for _, point in ipairs(curve.points) do if share >= point[1] then alpha = point[2] end end
    return alpha
end
env.C_CurveUtil = { CreateCurve = function()
    return {
        points = {},
        SetType = function() end,
        AddPoint = function(curve, x, y) curve.points[#curve.points + 1] = { x, y } end,
    }
end }
env.UnitGetIncomingHeals = function() return 4 end
env.UnitGetTotalAbsorbs = function() return 8 end
env.UnitIsDeadOrGhost = function() return false end
env.UnitAttackSpeed = function() return state.speed, nil, state.ranged end
env.GetInventoryItemID = function() end
env.GetComboPoints = function() return state.points end
env.UnitCastingInfo = function() return state.cast end
env.C_Spell = {
    GetSpellPowerCost = function(id) return id == 10 and { { type = 0, cost = 5 } } or {} end,
    GetSpellName = function(id) return id == 6807 and "Maul" or id == 78 and "Heroic Strike" or nil end,
    IsCurrentSpell = function(name) return name == "Maul" and state.queued or name == 6603 and state.attacking end,
    IsAutoRepeatSpell = function(id) return id == 75 and state.shooting end,
    GetSpellCooldown = function() return state.gcd end,
}
local ranges = {}
env.C_SwingTimer = { EnableRangeCheck = function(hand, on) ranges[hand] = on end }
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.GetMirrorTimerInfo = function() end
env.GetMirrorTimerProgress = function(name) return state.progress[name] end
env.EventUtil = { ContinueOnAddOnLoaded = function() end }
env.MirrorTimerContainer = env.CreateFrame("Frame", "MirrorTimerContainer", env.UIParent)
function env.MirrorTimerContainer:IsProtected() return false end
function env.MirrorTimerContainer:ShouldShow() return true end
local Widget = getmetatable(env.UIParent)
function Widget:SetMouseClickEnabled(on) self.mouseClick = on end

ns.EditPreviewing = function() return ui.editing == true end
ns.SetBarValue = function(bar, value, glide)
    bar.SetBarValueCalls = (bar.SetBarValueCalls or 0) + 1
    bar.wasGliding = glide and true or false
    bar:SetValue(value)
end
ns.RawHide = function(frame) frame:Hide() end
ns.OnEditFight = function(callback) ui.editFightCallback = callback end
ns.TargetInRange = function(ranged) return not (ranged and state.outOfRange) end
ns.SEGMENT_LINE_COLOR = { 0.1, 0.1, 0.1, 1 }
ns.SegmentSpan = function(_, width, count, i) return (i - 1) * width / count, width / count, 1 end
ns.Visibility = { GetShow = function(_, key) return (key == "rb_swingMain" or key == "rb_swingOff") and "inuse" or "always" end }
ns.OrderEditSettings = function() end
local editMode = env.LibStub("FlareEditMode")
editMode.SettingType = { Slider = 1, Checkbox = 2, Dropdown = 3, Expander = 4 }
local move, callbacks = {}, {}
function editMode:AddFrame(frame, moved) move[frame] = moved end
local frameSettings = {}
function editMode:AddFrameSettings(frame, build) frameSettings[frame] = build end
function editMode:SetFrameSnapper(frame, snap) frame.snap = snap end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:RegisterCallback(event, callback) callbacks[event] = callback end
function editMode:Defer() return false end
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/ResourceBars.lua", ns)
local rb = ns.ResourceBars
config.enabled = false
assert(not rb:ShouldLoad())
config.enabled = true
assert(rb:ShouldLoad())
rb:Init()
local hp, power, mana, combo = rb:GetHolder("health"), rb:GetHolder("power"), rb:GetHolder("mana"), rb:GetHolder("combo")
local main, ranged, timer = rb:GetHolder("swingMain"), rb:GetHolder("swingRanged"), rb:GetHolder("timer")
-- (12-17) the health bar: right-click opens your menu, left-click targets you, as the player frame. The secure
-- click layer sits beside the bar (not in it), copies its place out of a fight, and keeps it in one
do
    local click = hp.clickMenu
    assert(click and click:GetParent() == env.UIParent and click:GetParent() ~= hp, "beside the bar, not in it")
    assert(click:GetAttribute("unit") == "player" and click:GetAttribute("*type2") == "togglemenu"
        and click:GetAttribute("*type1") == "target", "the player frame's clicks")
    hp:Show()
    hp.left, hp.bottom = 300, 120
    rb.SyncClickMenu()
    local point, rel, _, x, y = click:GetPoint(1)
    assert(click:IsShown() and point == "BOTTOMLEFT" and rel == env.UIParent and x == 300 and y == 120
        and click:GetWidth() == hp:GetWidth(), "over the bar")
    hp:SetAlpha(0)
    rb.SyncClickMenu()
    assert(not click:IsShown(), "a bar faded out takes no clicks")
    hp:SetAlpha(1)
    rb.SyncClickMenu()
    assert(click:IsShown(), "back with the bar")
    -- (7.3.13, nirvana) an alpha the game hides (Missing Health, another addon's fade) counts as seen, no error
    do
        local effective = hp.GetEffectiveAlpha
        hp.GetEffectiveAlpha = function() return "hidden" end   -- (the fixture's secret value)
        local ok, err = pcall(rb.SyncClickMenu)
        hp.GetEffectiveAlpha = effective
        assert(ok, "hidden alpha: " .. tostring(err))
        assert(click:IsShown(), "hidden alpha: the bar still takes clicks")
    end
    ui.combat = true
    hp:Hide()
    rb.SyncClickMenu()
    assert(click:IsShown() and rb.clickPending, "in a fight it keeps what it had")
    ui.combat = false
    hp:Show()
    rb.SyncClickMenu()
    assert(click:IsShown() and not rb.clickPending)
    ui.editing = true
    rb.SyncClickMenu()
    assert(not click:IsShown(), "Edit Mode drags the bar, not the click layer")
    ui.editing = false
    hp.left, hp.bottom = nil, nil
end
assert(hp.Bar:GetValue() == 82 and hp.LowHealth:GetAlpha() == 0 and hp.HealBar:GetValue() == 4)
assert(hp.TextMid:GetText() == "82 / 100" and power.Bar:GetValue() == 60)
-- the shield over the health takes the bar's own shield colour, as the shield after it does
do
    local r1, g1, b1 = hp.AbsorbBar:GetStatusBarColor()
    local r2, g2, b2 = hp.OverAbsorb.Bar:GetStatusBarColor()
    assert(r1 == 0.1 and r1 == r2 and g1 == g2 and b1 == b2, "over-shield colour: the Resource Bars' palette")
end
assert(not mana:IsShown() and not combo:IsShown() and not main:IsShown() and not timer:IsShown())
assert(not env.MirrorTimerContainer:IsShown() and ranges[1] and ranges[3])
assert(rb.basePalette == "blizzard" and config.customColors.queueHeroic[1] == 0.9 and not config.customColors.queued)
assert(rb.BarFont("health").size == 12 and rb.BarFont("power").face == "Test Face")
assert(ns.db.profile.visibility.elements.rb_health.show == "combat")

local function send(event, ...)
    assert(rb.events:IsEventRegistered(event), "event not registered: " .. event)
    rb.events:RunScript("OnEvent", event, ...)
    -- (12-16) values are drawn once a frame, after its events (RB.pendDriver): the end of this "frame"
    if rb.pendDriver:IsShown() then rb.pendDriver:RunScript("OnUpdate", 0) end
end
state.health = 20
send("UNIT_HEALTH", "player")
assert(hp.Bar:GetValue() == 20 and hp.LowHealth:GetAlpha() == 1 and hp.Bar.wasGliding)
assert(hp.DamageTrail:GetValue() == 82)
ui.time = 100.6
ns.UnitFrames.trailDriver:RunScript("OnUpdate", 0.6)
assert(hp.DamageTrail:GetValue() == 20)

currentType, currentToken = 3, "ENERGY"
send("UNIT_DISPLAYPOWER", "player")
assert(mana:IsShown() and combo:IsShown() and combo.segments[5]:GetValue() == 2)
assert(power.Bar:GetValue() == 70 and mana.Bar:GetValue() == 60)
-- Bar Edge Glow on the power and mana bars: its alpha through a curve, none while empty or full
do
    local K, seen = ns.UnitFrames.Kit, {}
    local update, alpha = K.BarLookUpdate, K.PowerEdgeAlpha
    K.BarLookUpdate = function(bar, unit, changed, _, a) seen[bar] = { unit, changed, a } end
    K.PowerEdgeAlpha = function(kind) return kind == 0 and 0.25 or 0.75 end
    send("UNIT_POWER_FREQUENT", "player", "MANA")
    assert(not seen[mana.Bar], "off to start")
    config.bars.mana.barEdgeGlow, config.bars.power.barEdgeGlow = true, true
    ui.time = ui.time + 1
    send("UNIT_POWER_FREQUENT", "player", "MANA")
    assert(seen[mana.Bar][1] == "player" and seen[mana.Bar][2] == false and seen[mana.Bar][3] == 0.25)
    send("UNIT_POWER_FREQUENT", "player", "ENERGY")
    assert(seen[power.Bar][3] == 0.75)
    config.bars.mana.barEdgeGlow, config.bars.power.barEdgeGlow = nil, nil
    K.BarLookUpdate, K.PowerEdgeAlpha = update, alpha
    ui.time = ui.time + 1
    local percent, curves = env.UnitPowerPercent, env.C_CurveUtil
    local points = {}
    env.C_CurveUtil = { CreateCurve = function() return { SetType = function() end, AddPoint = function(_, x, y) points[x] = y end } end }
    env.Enum.LuaCurveType = env.Enum.LuaCurveType or { Step = 1 }
    ns.UnitFrames.powerEdgeCurve = nil
    env.UnitPowerPercent = function() return 0.5 end
    assert(alpha(0) == 0.5 and points[0] == 0 and points[0.001] == 1 and points[1] == 0)
    env.UnitPowerPercent = function() error("not here") end
    assert(alpha(0) == 1)
    env.UnitPowerPercent, env.C_CurveUtil, ns.UnitFrames.powerEdgeCurve = percent, curves, nil
end
state.power, state.mana = 52, 57
send("UNIT_POWER_FREQUENT", "player", "MANA")
assert(power.Bar:GetValue() == 70 and mana.Bar:GetValue() == 57)
send("UNIT_POWER_FREQUENT", "player", "ENERGY")
local calls = power.Bar.SetBarValueCalls
send("UNIT_POWER_UPDATE", "player", "ENERGY")
assert(power.Bar:GetValue() == 52 and power.Bar.SetBarValueCalls == calls)
state.points = 4
send("COMBO_TARGET_CHANGED")
assert(combo.segments[5]:GetValue() == 4)
state.gcd = { startTime = ui.time, duration = 1.5 }
send("SPELL_UPDATE_COOLDOWN")
assert(power.Gcd:IsShown())

send("PLAYER_ENTER_COMBAT")
assert(main:IsShown() and main.waiting and main.Text:GetText() == "Waiting")
state.queued, ui.time = true, 101
send("CURRENT_SPELL_CAST_CHANGED")
send("PLAYER_SWING", 2.5, env.Enum.PlayerSwingType.MainHand)
assert(main.swingEnd == 103.5 and main.Spark:IsShown() and main.Bar.barColor[1] == 0.9)
send("UNIT_COMBAT", "player", "PARRY")
assert(main.swingEnd == 102.5)
ui.time, state.speed = 102, 2
send("UNIT_ATTACK_SPEED", "player")
assert(math.abs(main.swingEnd - 102.4) < 0.001)
main:RunScript("OnUpdate", 1)
assert(main.Bar:GetValue() > 0 and main.Text:GetText() ~= "Waiting")
send("PLAYER_LEAVE_COMBAT")
ui.time = 103
main:RunScript("OnUpdate", 1)
assert(main.swingHold and not main.Spark:IsShown())
main.swingHold.callback()
assert(not main:IsShown())

send("PLAYER_SWING", 3, env.Enum.PlayerSwingType.Ranged)
assert(ranged.StandStill:IsShown() and ranged.StandStill:GetWidth() < ranged.Bar:GetWidth())
send("PLAYER_SWING_RANGE_UPDATE", env.Enum.PlayerSwingType.Ranged, false, true)
assert(ranged.outOfRange and ranged.Bar.barColor[1] == rb.colors.outOfRange[1])
send("PLAYER_SWING_RANGE_UPDATE", env.Enum.PlayerSwingType.Ranged, true, true)
assert(not ranged.outOfRange)
-- Stand-Still Zone and Waiting State are switches again (7.1 had made them always on)
config.bars.swingRanged.standStill = false
send("PLAYER_SWING", 3, env.Enum.PlayerSwingType.Ranged)
assert(not ranged.StandStill:IsShown(), "Stand-Still Zone off: no zone")
config.bars.swingRanged.standStill = true
config.bars.swingMain.waiting = false
send("PLAYER_ENTER_COMBAT")
assert(not main.waiting and main.Text:GetText() ~= "Waiting", "Waiting State off: no waiting bar")
send("PLAYER_LEAVE_COMBAT")
config.bars.swingMain.waiting = true
send("PLAYER_DEAD")
ranged:RunScript("OnUpdate", 1)
assert(not ranged.swingEnd and not ranged.StandStill:IsShown())
-- the auto attack state: read as the world loads (a reload in the middle of it), gone with your death
state.attacking, state.shooting = true, true
send("PLAYER_ENTERING_WORLD")
assert(rb.auto.melee and rb.auto.ranged)
send("PLAYER_DEAD")
assert(not rb.auto.melee and not rb.auto.ranged)
state.attacking, state.shooting = false, false
send("PLAYER_ENTERING_WORLD")
assert(not rb.auto.melee and not rb.auto.ranged)
-- queued attacks: only the classes that have one ask
local wasClass = playerClass
assert(rb.HasQueued())
playerClass = "ROGUE"
assert(not rb.HasQueued())
playerClass = wasClass

ui:emit("MIRROR_TIMER_START", "BREATH", 29000, 60000, -1, 0, "Breath")
assert(timer:IsShown() and not timer.Bar:IsShown() and rb.Timer.parts[1].Time:GetText() == "29")
-- refilling breath: the game's progress runs past the full minute; the text stops at 1:00
state.progress.BREATH = 64000
timer:RunScript("OnUpdate", 0.1)
assert(rb.Timer.parts[1].Time:GetText() == "1:00", "breath text should stop at the timer's maximum")
state.progress.BREATH = nil
ui:emit("MIRROR_TIMER_START", "EXHAUSTION", 95000, 120000, -2, 1, "Fatigue")
assert(rb.Timer.parts[2].Time:GetText() == "48" and rb.Timer.parts[2]:IsShown())
ui:emit("MIRROR_TIMER_PAUSE", "BREATH", 1)
assert(not timer:GetScript("OnUpdate"), "paused timers should not tick")
ui:emit("MIRROR_TIMER_STOP", "BREATH")
assert(rb.Timer.parts[1].Label:GetText() == "Fatigue" and not rb.Timer.parts[2]:IsShown())
config.bars.timer.enabled = false
rb.SetTimerBars(false)
assert(not timer:IsShown() and env.MirrorTimerContainer:IsShown())
config.bars.timer.enabled = true
rb.SetTimerBars(true)
assert(timer:IsShown() and not env.MirrorTimerContainer:IsShown())
ui:emit("MIRROR_TIMER_STOP", "EXHAUSTION")
assert(not timer:IsShown())

local sample = rb.CreateSample(env.UIParent, "timer")
rb.DrawSample(sample)
assert(sample.Text:GetText() == "42" and sample.Bar:GetValue() == 0.7)
ui.editing = true
callbacks.enter()
assert(main:IsShown() and hp.Bar:GetValue() == 0.25 and timer:IsShown())
ui.editing = false
callbacks.exit()
assert(hp.Bar:GetValue() == 20 and not timer:IsShown() and not main:IsShown())
move[hp](hp, "Modern", "BOTTOM", 4.4, 20.6)
callbacks.layout("Modern")
assert(hp:GetPoint() == "BOTTOM" and select(5, hp:GetPoint()) == 21)
-- (12-17, vyf) Width per Edit Mode layout: another layout keeps its own
do
    local width
    local function find(list)
        for _, item in ipairs(list) do
            if item.name == "Width" and item.set then width = width or item end
            if type(item.items) == "table" then find(item.items) end
        end
    end
    find(frameSettings[hp]())
    assert(width, "the health bar has a Width row")
    width.set("Modern", 300)
    width.set("Raid", 180)
    local cfg = ns.db.profile.unitframes.resource.bars.health
    callbacks.layout("Modern")
    assert(cfg.width == 300, "Modern keeps its width")
    callbacks.layout("Raid")
    assert(cfg.width == 180, "the other layout keeps its own")
    callbacks.layout("Modern")
end
-- a flight started in a conversation (the druids' Moonglade flight): learned by the answer picked
do
    local flight, global = rb.Flight, ns.db.global
    ns.db.global = {}
    local onTaxi, options = false, { { orderIndex = 3, gossipOptionID = 512 } }
    env.UnitOnTaxi = function() return onTaxi end
    env.C_GossipInfo = { SelectOption = function() end, SelectOptionByIndex = function() end, GetOptions = function() return options end }
    env.GetMinimapZoneText = function() return "Rut'theran Village" end
    env.time = env.time or os.time
    env.UnitGUID = env.UnitGUID or function() return "Player-1" end
    flight.initialized, flight.now, flight.pending = nil, nil, nil
    local function handler() ui:emit("PLAYER_CONTROL_LOST") end
    local after = env.C_Timer.After
    env.C_Timer.After = function(_, fn) fn() end
    flight.Init()
    local function fly(pick, seconds)
        pick()
        onTaxi = true
        handler()
        local now = flight.now
        ui.time = ui.time + seconds
        onTaxi = false
        handler()
        return now
    end
    local first = fly(function() env.C_GossipInfo.SelectOptionByIndex(3) end, 95)
    assert(first, "caught")
    assert(first.key == "gossip 512" and first.keep and not first.total and not first.dest)
    assert(ns.db.global.flightTimes["gossip 512"] == 95 and ns.db.global.flightPlaces["gossip 512"] == "Rut'theran Village")
    local second = fly(function() env.C_GossipInfo.SelectOption(512) end, 94)
    assert(second.total == 95 and second.dest == "Rut'theran Village")
    -- an answer long before the flight isn't it
    local stale = fly(function() env.C_GossipInfo.SelectOption(512) ui.time = ui.time + 60 end, 30)
    assert(not stale.key and ns.db.global.flightTimes["gossip 512"] == 94)
    -- a reload in the air carries it on
    env.C_GossipInfo.SelectOption(512)
    onTaxi = true
    handler()
    flight.now = nil
    handler()
    assert(flight.now.key == "gossip 512" and flight.now.dest == "Rut'theran Village")
    -- another character in the air doesn't take it, and neither does a login: the time away isn't flown
    local guid = env.UnitGUID
    flight.now, env.UnitGUID = nil, function() return "Player-2" end
    handler()
    assert(flight.now and not flight.now.key, "another character's record")
    flight.now, env.UnitGUID = nil, guid
    handler()
    assert(flight.now.key == "gossip 512")
    ui:emit("PLAYER_ENTERING_WORLD", true)
    assert(ns.db.global.flightNow == nil and flight.now and not flight.now.key, "a real login starts afresh")
    onTaxi = false
    handler()
    -- in the game the flight answer closes the talk before the hook asks: the answers
    -- read when it opened still name it
    ui.time = ui.time + 60
    ui:emit("GOSSIP_SHOW")
    options = {}
    local closed = fly(function() env.C_GossipInfo.SelectOptionByIndex(3) ui:emit("GOSSIP_CLOSED") end, 93)
    assert(closed.key == "gossip 512" and closed.total == 94, "known after the talk closed")
    -- no answer caught at all: the talk that closed names it by the map and faction it leaves from
    ui.time = ui.time + 60
    env.C_Map = env.C_Map or {}
    env.C_Map.GetBestMapForUnit = function() return 1450 end
    env.UnitFactionGroup = function() return "Alliance" end
    local fromMap = fly(function() ui:emit("GOSSIP_SHOW") ui:emit("GOSSIP_CLOSED") end, 96)
    assert(fromMap.key == "from 1450 Alliance" and not fromMap.total)
    ui.time = ui.time + 60
    local again = fly(function() ui:emit("GOSSIP_SHOW") ui:emit("GOSSIP_CLOSED") end, 95)
    assert(again.total == 96 and again.dest == "Rut'theran Village", "the second one counts down")
    -- (magg7925 12-21) the way back of a learned route counts down on its time as a guess ("~") until it lands
    local function route(key)
        return function() flight.pending = { key = key, dest = key:match("> (.+)$"), at = ui.time } end
    end
    ui.time = ui.time + 60
    local out = fly(route("Ironforge > Stormwind"), 200)
    assert(not out.total and out.keep, "a new route counts up")
    local back = fly(route("Stormwind > Ironforge"), 210)
    assert(back.total == 200 and back.guess, "the way back: its time, as a guess")
    assert(ns.db.global.flightTimes["Stormwind > Ironforge"] == 210, "landing learns the way back's own")
    local known = fly(route("Stormwind > Ironforge"), 209)
    assert(known.total == 210 and not known.guess, "learned: no guess")
    assert(flight.Learned("gossip 512") == ns.db.global.flightTimes["gossip 512"] and select(2, flight.Learned("gossip 512")) == false, "a talk's flight has no way back")
    assert(flight.Learned("Darnassus > Auberdine") == nil)
    env.C_Timer.After, ns.db.global = after, global
end

-- flights picked on the flight map: the built-in time by the stops the game gives, your own before an estimate
do
    local flight, global, after, restock = rb.Flight, ns.db.global, env.C_Timer.After, ns.Restock
    ui:load("Modules/FlightTimesData.lua", ns)
    local data = ns.FlightTimes
    for stop in pairs(data.CUTS) do
        local a, b, c = stop:match("^(%d+)>(%d+)>(%d+)$")
        assert(data.LEGS[tonumber(a)][tonumber(b)] and data.LEGS[tonumber(b)][tonumber(c)], "a stop between two known flights: " .. stop)
    end
    data.LEGS, data.CUTS, data.EST_CUTS = { [8] = { [6] = 100 }, [6] = { [74] = 90, [7] = 50 } }, { ["8>6>7"] = 30 }, { ["8>6>74"] = 40 }
    local places, onTaxi, tip, perk = { "Thelsamar, Loch Modan", "Ironforge, Dun Morogh", "Thorium Point", "Menethil" }, false, nil, false
    local ids, routes = { 8, 6, 74, 7 }, { [2] = { 1, 2 }, [3] = { 1, 2, 3 }, [4] = { 1, 2, 4 } }
    ns.db.global = {}
    ns.Restock = { HasLegacyTalent = function(id) return id == 1225490 and perk end }
    env.C_Timer.After = function(_, fn) fn() end
    env.UnitOnTaxi = function() return onTaxi end
    env.GetTaxiMapID = function() return 1415 end
    env.NumTaxiNodes = function() return #places end
    env.TaxiNodeName = function(slot) return places[slot] end
    env.TaxiNodeGetType = function(slot) return slot == 1 and "CURRENT" or "REACHABLE" end
    env.GetNumRoutes = function(slot) return routes[slot] and #routes[slot] - 1 or 0 end
    env.TaxiGetNodeSlot = function(slot, hop, from) return routes[slot][from and hop or hop + 1] end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        local nodes = {}
        for slot, name in ipairs(places) do nodes[slot] = { nodeID = ids[slot], slotIndex = slot, name = name } end
        return nodes
    end }
    env.TakeTaxiNode, env.TaxiRequestEarlyLanding, env.TaxiNodeOnButtonEnter = function() end, function() end, function() end
    env.GameTooltip_AddNormalLine = function(_, text) tip = text end
    flight.initialized, flight.now, flight.pending, flight.talk = nil, nil, nil, nil
    flight.Init()
    local function point(slot) tip = nil env.TaxiNodeOnButtonEnter({ GetID = function() return slot end }) return tip end
    local function takeOff(slot) env.TakeTaxiNode(slot) onTaxi = true ui:emit("PLAYER_CONTROL_LOST") return flight.now end
    local function land(seconds) ui.time = ui.time + seconds onTaxi = false ui:emit("PLAYER_CONTROL_GAINED") end

    assert(point(2) == "Flight time: 1:40" and point(4) == "Flight time: 2:00", "known before you fly it")
    assert(point(3) == "Flight time: ~2:30", "a stop nobody timed: an estimate")
    perk = true
    assert(point(4) == "Flight time: 1:40", "Frequent Flier")
    perk = false
    local first = takeOff(3)
    assert(first.total == 150 and first.guess, "the first flight counts down")
    land(153)
    assert(point(3) == "Flight time: 2:33", "your own time before an estimate")
    -- a reload in the air keeps the time; landing early is never kept, after a reload either
    first = takeOff(3)
    local mark = first.marks[1]
    ui.time = ui.time + 10
    env.TaxiRequestEarlyLanding()
    local early = mark.at * 153
    assert(math.abs(first.total - early) < 0.01 and first.dest == mark.name and not first.marks, "the bar runs to the next stop")
    env.TaxiRequestEarlyLanding()
    assert(math.abs(first.total - early) < 0.01, "asked twice")
    flight.now = nil
    ui:emit("PLAYER_CONTROL_LOST")
    assert(math.abs(flight.now.total - early) < 0.01 and flight.now.dest == mark.name and flight.now.keep == false, "the record")
    land(30)
    assert(ns.db.global.flightTimes["Thelsamar, Loch Modan > Thorium Point"] == 153, "an early landing teaches nothing")
    -- the stops can't be read at the pick: the time last pointed at
    point(4)
    routes[4] = nil
    local stops = takeOff(4)
    assert(stops.total == 120, "as the tooltip said")
    -- the stop on the way: a line on the bar, and under it the time to it, until it is passed
    assert(#stops.marks == 1 and stops.marks[1].name == "Ironforge, Dun Morogh" and math.abs(stops.marks[1].at * 120 - 85) < 0.01)
    assert(ns.db.global.flightNow.marks == stops.marks, "kept over a reload")
    local holder = rb.CreateSample(env.UIParent, "flight")
    rb.Flight.Update(holder)
    assert(holder.StopName:GetText() == "Ironforge" and holder.StopTime:GetText() == "1:25", holder.StopTime:GetText())
    assert(#holder.flightTicks == 1 and holder.flightTicks[1]:IsShown())
    -- Show Stops off: no line, no next stop, the bar's own texts stay; on again brings them back mid-flight
    local cfg = ns.db.profile.unitframes.resource.bars.flight
    cfg.showStops = false
    rb.Flight.Update(holder)
    assert(not holder.flightTicks[1]:IsShown() and holder.StopName:GetText() == "" and holder.StopTime:GetText() == "", "Show Stops off")
    assert(holder.Text:GetText() ~= "" and holder.Label:GetText() ~= "")
    rb.DrawSample(holder)
    assert(not holder.flightTicks[1]:IsShown(), "nor in Edit Mode's sample")
    cfg.showStops = nil
    rb.DrawSample(holder)
    assert(holder.flightTicks[1]:IsShown() and holder.flightTicks[2]:IsShown())
    rb.Flight.Update(holder)
    assert(holder.StopName:GetText() == "Ironforge" and holder.flightTicks[1]:IsShown() and not holder.flightTicks[2]:IsShown())
    -- both times change on the same tick
    local gap
    local function Seconds(text) local m, s = text:match("(%d+):(%d+)") return m * 60 + s end
    local at = stops.marks[1].at
    stops.marks[1].at = 85.4 / 120
    for i = 1, 20 do
        ui.time = ui.time + 0.3
        rb.Flight.Update(holder)
        local now = Seconds(holder.Text:GetText()) - Seconds(holder.StopTime:GetText())
        assert(now == (gap or now), "in step")
        gap = now
    end
    stops.marks[1].at = at
    ui.time = ui.time - 6
    ui.time = ui.time + 90
    rb.Flight.Update(holder)
    assert(holder.StopName:GetText() == "" and holder.StopTime:GetText() == "", "passed")
    ui.time = ui.time - 90
    land(120)
    -- a direct flight has none
    assert(takeOff(2).marks == nil)
    rb.Flight.Update(holder)
    assert(not holder.flightTicks[1]:IsShown() and holder.StopName:GetText() == "")
    land(100)
    -- a flight the data doesn't have is learned, as before
    data.LEGS = {}
    ns.db.global.flightTimes = nil
    assert(point(2) == nil and takeOff(2).total == nil and flight.now.keep, "counts up")
    land(101)
    assert(point(2) == "Flight time: 1:41", "and is known from then on")
    env.C_Timer.After, ns.db.global, ns.Restock = after, global, restock
end

-- the off-hand swing bar only with a weapon in the off hand
do
    local inv, item = env.GetInventoryItemID, env.C_Item
    local slot17
    env.GetInventoryItemID = function(_, slot) if slot == 17 then return slot17 end end
    env.C_Item = setmetatable({ GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id == 1 and 2 or 4 end }, { __index = item })
    slot17 = nil
    assert(rb.OffHandWeapon() == false, "nothing in the off hand")
    slot17 = 2
    assert(rb.OffHandWeapon() == false, "a shield")
    slot17 = 1
    assert(rb.OffHandWeapon() == true, "a weapon")
    env.GetInventoryItemID, env.C_Item = inv, item
end
-- the swing range poll: one answer per kind per poll, none without a target
do
    local asked, exists = 0, true
    local was, wasExists = ns.TargetInRange, env.UnitExists
    ns.TargetInRange = function(isRanged) asked = asked + 1; return not isRanged end
    env.UnitExists = function() return exists end
    main:Show(); ranged:Show()
    rb.PollSwingRange()
    assert(asked == 2 and ranged.outOfRange and not main.outOfRange)
    exists = false
    rb.PollSwingRange()
    assert(asked == 2 and not ranged.outOfRange, "no target: nothing asked, back to in range")
    ns.TargetInRange, env.UnitExists = was, wasExists
end
-- the off-hand bar, shown only when in use: Waiting only with a weapon in the off hand
do
    local off = assert(rb:GetHolder("swingOff"))
    local wasId, wasItem = env.GetInventoryItemID, env.C_Item
    local held
    env.GetInventoryItemID = function(_, slot) return slot == 17 and held or nil end
    env.C_Item = setmetatable({ GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id == 50 and 4 or 2 end },
        { __index = wasItem })
    local wasSpeed = env.UnitAttackSpeed
    env.UnitAttackSpeed = function() return 2.5, held == 60 and 1.8 or nil, 3 end
    for _, case in ipairs({ { nil, false, "a two-hander or one weapon" }, { 50, false, "a shield" }, { 60, true, "a second weapon" } }) do
        held = case[1]
        send("PLAYER_LEAVE_COMBAT")
        send("PLAYER_ENTER_COMBAT")
        assert(off:IsShown() == case[2], case[3])
        assert((off:IsShown() and off.waiting or false) == case[2], case[3] .. ": Waiting")
    end
    -- the second weapon taken off in the middle of the fight
    held = nil
    send("UNIT_INVENTORY_CHANGED", "player")
    assert(not off:IsShown(), "the weapon gone, the bar goes")
    send("PLAYER_LEAVE_COMBAT")
    env.GetInventoryItemID, env.C_Item, env.UnitAttackSpeed = wasId, wasItem, wasSpeed
end
-- the swing range poll stops while no swing bar is shown, and starts again as one shows
do
    local asked = 0
    local was, wasExists = ns.TargetInRange, env.UnitExists
    ns.TargetInRange = function() asked = asked + 1; return true end
    env.UnitExists = function() return true end
    local off = rb:GetHolder("swingOff")
    main:Show(); ranged:Show()
    rb.SwingShown()
    assert(rb.IsSwingRangePolling(), "a swing bar shown: the poll runs")
    local running
    for _, t in ipairs(ui.timers) do if t.callback == rb.PollSwingRange and not t.cancelled then running = t end end
    assert(running, "the poll's ticker")
    main:Hide(); ranged:Hide(); if off then off:Hide() end
    rb.PollSwingRange()
    assert(not rb.IsSwingRangePolling() and running.cancelled, "no swing bar shown: the ticker stops")
    assert(asked == 0, "nothing asked with every swing bar hidden")
    rb.PollSwingRange()   -- (a last queued call does nothing)
    assert(not rb.IsSwingRangePolling())
    ranged:Show()
    assert(rb.IsSwingRangePolling(), "a swing bar shows again: the poll is back")
    local again
    for _, t in ipairs(ui.timers) do if t.callback == rb.PollSwingRange and not t.cancelled then again = t end end
    assert(again and again ~= running, "a new ticker")
    again.callback()
    assert(asked == 1 and rb.IsSwingRangePolling(), "the shown bar's range is asked again")
    ns.TargetInRange, env.UnitExists = was, wasExists
end
-- (12-16, audit R1/R2/R4) drawn once a frame; overlays only while a heal or shield is up; events only for built bars
do
    assert(not rb.events:IsEventRegistered("GROUP_ROSTER_UPDATE") and not rb.events:IsEventRegistered("UPDATE_SHAPESHIFT_FORM")
        and not rb.events:IsEventRegistered("PLAYER_IN_COMBAT_CHANGED"), "the Show conditions are Visibility's")
    assert(rb.events:IsEventRegistered("UNIT_HEALTH") and rb.events:IsEventRegistered("UNIT_POWER_FREQUENT"))
    assert(not rb.EventWanted(function() return nil end) and rb.EventWanted(true))
    local hp = rb:GetHolder("health")
    assert(hp:IsShown(), "the health bar is up here")
    do
        -- two events in one frame: one draw
        local draws, real = 0, ns.SetBarValue
        ns.SetBarValue = function(bar, ...) if bar == hp.Bar then draws = draws + 1 end return real(bar, ...) end
        rb.events:RunScript("OnEvent", "UNIT_HEALTH", "player")
        rb.events:RunScript("OnEvent", "UNIT_HEALTH", "player")
        assert(draws == 0 and rb.pendDriver:IsShown(), "waits for the frame's drawing")
        rb.pendDriver:RunScript("OnUpdate", 0)
        assert(draws == 1, "drawn once")
        ns.SetBarValue = real
        -- no heal and no shield: a health tick leaves the overlays
        local heals, absorbs = env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs
        env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs = function() return 0 end, function() return 0 end
        send("UNIT_ABSORB_AMOUNT_CHANGED", "player")
        assert(hp.predArmed == false, "nothing to show: not armed")
        local overlays, realSet = 0, hp.HealBar.SetMinMaxValues
        hp.HealBar.SetMinMaxValues = function(...) overlays = overlays + 1 return realSet(...) end
        send("UNIT_HEALTH", "player")
        assert(overlays == 0, "a health tick skips them")
        env.UnitGetTotalAbsorbs = function() return 8 end
        send("UNIT_ABSORB_AMOUNT_CHANGED", "player")
        assert(overlays == 1 and hp.predArmed, "a shield: drawn and armed")
        send("UNIT_HEALTH", "player")
        assert(overlays == 2, "armed: a health tick draws them")
        hp.HealBar.SetMinMaxValues = nil
        env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs = heals, absorbs
    end
end
print("PASS: resource health, shapeshift power, swing timing, mirror timers and Edit Mode")
