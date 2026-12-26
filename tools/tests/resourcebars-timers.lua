-- (12-16, R3/R5/R8) Where the client has bar timers: the swing bars and the GCD and Five-Second Rule sparks run on
-- the game's timer, with no OnUpdate; the seal learning listens to no aura change in a fight. Setup as resourcebars-events.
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
        seal = { enabled = true },
    },
}
local db = { styleStart = true, resource = config, units = { player = {} }, frameFontsSeeded = true }
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
ns.defaults.profile.unitframes.resource = { bars = config.bars }
ns.db.profile.visibility = { elements = {} }
local state = { health = 82, power = 70, mana = 60, points = 2, speed = 2.5, ranged = 3, progress = {} }
local playerClass, currentType, currentToken = "PALADIN", 0, "MANA"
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
function editMode:AddFrameSettings() end
function editMode:SetFrameSnapper(frame, snap) frame.snap = snap end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:RegisterCallback(event, callback) callbacks[event] = callback end
function editMode:Defer() return false end
env.C_AddOns = env.C_AddOns or {}
env.C_AddOns.DoesAddOnExist = function() return false end
-- the client's bar timers
env.Enum.StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 }
env.Enum.StatusBarInterpolation = { Immediate = 0 }
env.C_DurationUtil = {
    CreateDuration = function()
        return { SetTimeFromStart = function(d, start, length) d.start, d.length = start, length end }
    end,
    CreateDurationTextBinding = function()
        local b = {}
        for _, m in ipairs({ "SetFontString", "SetFormatter", "SetZeroDurationText", "SetUpdateInterval" }) do
            b[m] = function() end
        end
        function b:SetDuration(d) self.duration = d end
        function b:Enable() self.on = true end
        function b:Disable() self.on = false end
        return b
    end,
}
env.C_StringUtil = { CreateNumericRuleFormatter = function() return { SetBreakpoints = function() end } end }
function Widget:SetTimerDuration(d, _, direction)
    self.timerRuns = { start = d.start, length = d.length, direction = direction }
end
ui:load("Modules/ResourceBars.lua", ns)
local rb = ns.ResourceBars
config.enabled = false
assert(not rb:ShouldLoad())
config.enabled = true
assert(rb:ShouldLoad())
rb:Init()
local hp, power, mana, combo = rb:GetHolder("health"), rb:GetHolder("power"), rb:GetHolder("mana"), rb:GetHolder("combo")
local main, ranged, timer = rb:GetHolder("swingMain"), rb:GetHolder("swingRanged"), rb:GetHolder("timer")
rb:Init()
local power, main = rb:GetHolder("power"), rb:GetHolder("swingMain")
local function send(event, ...)
    assert(rb.events:IsEventRegistered(event), "event not registered: " .. event)
    rb.events:RunScript("OnEvent", event, ...)
    if rb.pendDriver:IsShown() then rb.pendDriver:RunScript("OnUpdate", 0) end
end
local D = env.Enum.StatusBarTimerDirection

-- R3: a swing runs on the game's timer, its time written by the game
ui.time = 101
send("PLAYER_ENTER_COMBAT")
send("PLAYER_SWING", 2.5, env.Enum.PlayerSwingType.MainHand)
local run = main.Bar.timerRuns
assert(run and run.start == 101 and run.length == 2.5 and run.direction == D.ElapsedTime, "the swing is armed")
assert(not main:GetScript("OnUpdate"), "no OnUpdate")
assert(main.timeBinding and main.timeBinding.on and main.timeBinding.duration, "the game writes its time")
assert(main.swingTimer, "one timer for its end")
-- a parry: the same swing, armed again with its new end
send("UNIT_COMBAT", "player", "PARRY")
assert(main.swingEnd == 102.5 and main.Bar.timerRuns.start == 100 and main.Bar.timerRuns.length == 2.5)
-- a haste change: the time left scaled
ui.time, state.speed = 102, 2
send("UNIT_ATTACK_SPEED", "player")
assert(math.abs(main.Bar.timerRuns.start + main.Bar.timerRuns.length - main.swingEnd) < 0.001)
-- its end: idle, Waiting State (full) while auto attack is on, our own text again
state.attacking = true
local ending = main.swingTimer
ui.time = main.swingEnd
ending.callback()
assert(not main.swingEnd and not main.swingTimer and not main.timeBinding.on)
assert(main.Bar.timerRuns.direction == D.ElapsedTime and main.Bar.timerRuns.start + main.Bar.timerRuns.length <= ui.time,
    "full: a finished timer")
assert(main.Text:GetText() == "Waiting")
-- death ends a running swing at once
send("PLAYER_SWING", 2.5, env.Enum.PlayerSwingType.MainHand)
local dying = main.swingTimer
send("PLAYER_DEAD")
assert(not main.swingEnd and dying.cancelled and not main.swingTimer)

-- R5: the GCD spark crosses the bar on the game's timer, hidden by one timer at its end
local gcd = power.Gcd
assert(gcd.Track, "the spark has a track")
state.gcd = { startTime = ui.time, duration = 1.5 }
send("SPELL_UPDATE_COOLDOWN")
assert(gcd:IsShown() and not gcd:GetScript("OnUpdate"))
assert(gcd.Track.timerRuns.start == ui.time and gcd.Track.timerRuns.length == 1.5)
assert(select(2, gcd.Spark:GetPoint()) == gcd.Track:GetStatusBarTexture(), "the spark rides the track's edge")
gcd.endTimer.callback()
assert(not gcd:IsShown())
-- the Five-Second Rule spark: the same, after a mana cast
local fsr = power.FsrSpark
assert(fsr.Track)
send("UNIT_SPELLCAST_SUCCEEDED", "player", nil, 10)
assert(fsr:IsShown() and not fsr:GetScript("OnUpdate") and fsr.Track.timerRuns.length == 5)
ui.time = ui.time + 5.1
fsr.endTimer.callback()
assert(not fsr:IsShown())

-- R8: a paladin's seal learning hears no aura change in a fight
local seals = rb.sealEvents
assert(seals and seals:IsEventRegistered("UNIT_AURA"))
seals:RunScript("OnEvent", "PLAYER_REGEN_DISABLED")
assert(not seals:IsEventRegistered("UNIT_AURA"))
seals:RunScript("OnEvent", "PLAYER_REGEN_ENABLED")
assert(seals:IsEventRegistered("UNIT_AURA"))
-- Show Empty Bar (off): the backdrop and border stay up with no seal, and the seal's bar draws none of its own
do
    local seal = rb:GetHolder("seal")
    rb.Seal.Update(seal)
    assert(not seal.Backdrop:IsShown() and not seal.Border:IsShown(), "off: nothing without a seal")
    config.bars.seal.showEmpty = true
    rb.Seal.Update(seal)
    assert(seal.Backdrop:IsShown() and seal.Border:IsShown() and not seal.Bar:IsShown() and not seal.Text:IsShown(), "on: an empty bar")
    config.bars.seal.showEmpty = nil
    rb.Seal.Update(seal)
end
-- the Five-Second Rule on the Druid Mana bar with the power bar off: the mana bar's spark on the game's timer too
do
    config.bars.power.enabled = false
    ns.ResourceBars = nil
    ui:load("Modules/ResourceBars.lua", ns)
    local rb2 = ns.ResourceBars
    rb2:Init()
    assert(not rb2:GetHolder("power"))
    currentType, currentToken = 3, "ENERGY"   -- (a druid in Cat Form: mana is the second power)
    local mana2 = rb2:GetHolder("mana")
    rb2.events:RunScript("OnEvent", "UNIT_DISPLAYPOWER", "player")
    assert(mana2:IsShown())
    rb2.events:RunScript("OnEvent", "UNIT_SPELLCAST_SUCCEEDED", "player", nil, 10)
    local spark = mana2.FsrSpark
    assert(spark:IsShown() and spark.Track, "the mana bar's spark runs")
    assert(not spark:GetScript("OnUpdate") and spark.Track.timerRuns and spark.Track.timerRuns.length == 5,
        "on the game's timer, with no OnUpdate")
    currentType, currentToken = 0, "MANA"
    config.bars.power.enabled = true
end
print("PASS: swing bars and sparks on the game's timer; seal learning off in fights")
