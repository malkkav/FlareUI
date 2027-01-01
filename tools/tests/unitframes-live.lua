local H = dofile("tools/tests/perf-helpers.lua")
local playerDb = {
    enabled = true, width = 220, height = 46, powerHeight = 12, showLevel = true,
    castbar = false, gcd = true, fsr = true, combatGlow = true, smoothBars = true,
    healthText = "valuemaxpct", nameAbove = "left:fullname", valuesOnHover = true,
    buffs = "TOPLEFT", debuffs = "OFF", onlyMyBuffs = true,
}
local targetDb = {
    enabled = true, width = 200, height = 42, powerHeight = 12, showLevel = true, castbar = true,
    mirror = true, showThreat = true, icons = { threatGlow = { shown = false } },
    buffs = "TOP", debuffs = "TOPLEFT", onlyMyDebuffs = true, hideBuffs = "PERMANENT", debuffAmount = 9,
}
local focusDb = { enabled = false, hideAuras = true }
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true,
    visibility = { player = { condCombat = true, minAlpha = 15 } },
    party = { enabled = true, showPlayer = true, hidePlayerInParty = true },
    playerCastbar = { enabled = true, width = 240, height = 21, pushback = true },
    units = { player = playerDb, target = targetDb, focus = focusDb },
    layouts = { Modern = { player = { point = "CENTER", x = 100, y = 22 } } },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
env.WorldMapFrame = env.CreateFrame("Frame", "WorldMapFrame", env.UIParent)
env.WorldMapFrame:Hide()
env.EventUtil = { ContinueOnAddOnLoaded = function(_, callback) callback() end }
ns.db.profile.visibility = { elements = {} }
local UF = ns.UnitFrames
local state = {
    player = { name = "Juniper", health = 95, power = 48, class = "MAGE", level = 43, player = true, online = true },
    target = { name = "Forest Spider", health = 92, power = 65, level = 41, online = true, hostile = true },
}
ns.defaults.profile.unitframes.units = { player = {}, target = {}, focus = {} }
local functions = {
    UnitExists = function(unit) return state[unit] ~= nil end,
    UnitIsVisible = function(unit) return not (state[unit] and state[unit].outOfSight) end,
    UnitIsPlayer = function(unit) return state[unit] and state[unit].player end,
    UnitIsConnected = function(unit) return state[unit] and state[unit].online end,
    UnitIsDeadOrGhost = function(unit) return state[unit] and state[unit].dead end,
    UnitIsDead = function(unit) return state[unit] and state[unit].dead end,
    UnitIsGhost = function(unit) return state[unit] and state[unit].ghost end,
    UnitHealth = function(unit) return state[unit].health end,
    UnitHealthMax = function() return 100 end,
    UnitPower = function(unit) return state[unit].power end,
    UnitPowerType = function() return 0, "MANA" end,
    UnitPowerMax = function() return 100 end,
    UnitPowerPercent = function(unit) return state[unit].power end,
    UnitHealthPercent = function(unit) return state[unit].health end,
    UnitHealthMissing = function(unit) return 100 - state[unit].health end,
    UnitCanAttack = function(_, unit) return state[unit] and state[unit].hostile end,
    UnitCanAssist = function(_, unit) return state[unit] and not state[unit].hostile and not state[unit].unflagged or false end,
    UnitIsTapDenied = function(unit) return state[unit] and state[unit].tapped end,
    UnitReaction = function() return 2 end,
    UnitIsUnit = function(a, b) return a == b end,
    UnitInParty = function() return false end,
    UnitInRaid = function() return false end,
    UnitClass = function(unit) return nil, state[unit] and state[unit].class end,
    UnitLevel = function(unit) return state[unit] and state[unit].level end,
    UnitClassification = function(unit) return state[unit] and state[unit].classification end,
    UnitThreatSituation = function(_, unit) return state[unit or "player"].threat end,
    UnitDetailedThreatSituation = function() return false, 1, 35 end,
    UnitAffectingCombat = function() return ui.combat end,
    UnitIsGroupLeader = function(unit) return unit == "player" end,
    UnitIsGroupAssistant = function() return false end,
    UnitIsPVPFreeForAll = function() return false end,
    UnitIsPVP = function(unit) return state[unit] and state[unit].pvp end,
    UnitFactionGroup = function() return "Alliance" end,
    UnitIsQuestBoss = function() return false end,
    UnitGetIncomingHeals = function() return 9 end,
    UnitGetTotalAbsorbs = function() return 12 end,
    UnitCastingInfo = function(unit)
        local cast = state[unit] and state[unit].casting
        if cast then return "Shadow Bolt", "Shadow Bolt", 21, 100000, 103000, false, "Cast-1", cast.noInterrupt, 686, 1 end
    end,
    UnitCastingDuration = function(unit) return state[unit].casting.duration end,
    UnitChannelInfo = function() end,
    GetRaidTargetIndex = function(unit) return state[unit] and state[unit].raid end,
    SetRaidTargetIconTexture = function(tex, raid) tex.raid = raid end,
    GetReadyCheckStatus = function(unit) return state[unit] and state[unit].ready end,
    IsResting = function() return state.player.resting end,
    RegisterStateDriver = function(frame, attr, driver) frame:SetAttribute(attr, driver) end,
    UnregisterStateDriver = function(frame, attr) frame:SetAttribute(attr, nil) end,
    tContains = function(values, want)
        for _, value in ipairs(values) do if value == want then return true end end
        return false
    end,
    securecallfunction = function(func, ...) return func(...) end,
}
for name, callback in pairs(functions) do env[name] = callback end
env.C_AddOns.DoesAddOnExist, env.C_AddOns.IsAddOnLoaded = function() return false end, function() return false end
local castFormatter
env.C_StringUtil = { CreateNumericRuleFormatter = function()
    castFormatter = castFormatter or { SetBreakpoints = function(self, list) self.rules = list end }
    return castFormatter
end }
env.C_DurationUtil = {
    CreateDurationTextBinding = function()
        local b = {}
        for _, m in ipairs({ "SetFontString", "SetZeroDurationText", "SetUpdateInterval", "Enable", "SetDuration" }) do b[m] = function() end end
        function b:SetFormatter(fmt) self.formatter = fmt end
        return b
    end,
    CreateDuration = function()
        return { SetTimeFromStart = function(self, start, duration) self.start, self.duration = start, duration end }
    end,
}
env.C_Spell = { GetSpellPowerCost = function(id) return id == 10 and { { type = 0, cost = 8 } } or {} end,
    GetSpellCooldown = function() return state.gcd end,
    GetSpellSubtext = function() return "Rank 2" end,
}
env.C_ActionBar = { IsHighestSpellRank = function() return false end }
env.GetTimePreciseSec = env.GetTime
env.GetNetStats = function() return 0, 0, 95, 120 end
env.C_QuestLog = { UnitIsRelatedToActiveQuest = function() return false end }
env.Enum = {
    PowerType = { Mana = 0 },
    StatusBarInterpolation = { Immediate = 0 },
    StatusBarTimerDirection = { ElapsedTime = 0, RemainingTime = 1 },
}
local function timer(_, callback)
    local entry = { callback = callback }
    function entry:Cancel() self.cancelled = true end
    ui.timers[#ui.timers + 1] = entry
    return entry
end
env.C_Timer.NewTimer = timer
function env.canaccessallvalues() return true end
local Widget = getmetatable(env.UIParent)
function Widget:SetTimerDuration(duration, interpolation, direction)
    self.timerDuration, self.timerInterpolation, self.timerDirection = duration, interpolation, direction
end
function Widget:SetResizeBounds(...) self.bounds = {...} end
function Widget:SetPropagateMouseClicks(on) self.propagateClicks = on end
function Widget:SetMouseClickEnabled(on) self.mouseClick = on end
function Widget:GetShadowOffset() return 1, -1 end
function Widget:GetShadowColor() return 0, 0, 0, 1 end

ns.SetBarValue = function(bar, value, glide) bar.testGlide = glide; bar:SetValue(value) end
ns.UnitShownLevel, ns.UnitLevelColor = env.UnitLevel, function() return { r = 1, g = 0.7, b = 0 } end
ns.UnitDisplayName = function(unit, _, full)
    return state[unit] and (unit == "player" and full and "Juniper Vale" or state[unit].name)
end
ns.OnEditFight = function(callback) ui.editFightCallback = callback end
ns.IsGamepadUI = function() return false end
ns.RawHide = function(frame) frame:Hide() end
ns.SetFont = ns.SetFontFamily
ns.GLOBAL_FONT = "_global"
ns.AuraSize = function(unit, debuff, fallback) return (debuff and unit.debuffSize or unit.buffSize) or unit.auraSize or fallback end
ns.EditPreviewing = function() return ui.editing == true end
env.L = ns.L
env.CopyTable = function(source)
    local result = {}
    for key, value in pairs(source) do result[key] = value end
    return result
end
ns.SetAuraDurationText = function(button, text) button:SetDurationText(text) end
dofile("tools/tests/fixtures/aura-containers.lua")(env)
for _, method in ipairs({ "SetReverse", "SetDrawSwipe", "SetUseCircularEdge", "SetEdgeTexture" }) do
    Widget[method] = function(self, value) self[method .. "Value"] = value end
end
ns.OrderEditSettings = function() end
local editMode = env.LibStub("FlareEditMode")
editMode.SettingType = { Slider = 1, Checkbox = 2, Dropdown = 3, Expander = 4 }
local settings, moves, callbacks = {}, {}, {}
function editMode:AddFrame(frame, moved) moves[frame] = moved end
function editMode:AddFrameSettings(frame, rows)
    if type(rows) == "function" then rows = rows(frame) end -- builders, as the library builds them
    settings[frame] = rows
end
function editMode:AddSelectionArea() end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:RegisterCallback(event, callback) callbacks[event] = callback end
function editMode:Defer() return false end
local moduleEvents = {}
function UF:RegisterEvent(event) moduleEvents[event] = true end
function env.print(message) error(message, 0) end
env.PlayerFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.TargetFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.PlayerCastingBarFrame = env.CreateFrame("StatusBar", nil, env.UIParent)
env.PlayerBottomManagedFrameContainer = env.CreateFrame("Frame", nil, env.PlayerFrame)
targetDb.rangeCheck = false
ns.db.profile.auras = {}
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/Auras.lua", ns)

-- the party frames' Dispel Highlight, on the player and the target: the shared row, and the saved choice passed on
local dispelDrawn, dispelSide = {}, {}
ns.PartyFrames = {
    DispelParts = function(value) return value == "all", value == "bar,mine", "mine" end,
    NewDispelHighlight = function(f) f.AuraHighlight = f.AuraHighlight or {} return f.AuraHighlight end,
    DispelHighlight = function(f, value) dispelDrawn[f.fuiUnit] = value end,
    DispelHighlightSide = function(f, enemy) dispelSide[f.fuiUnit] = enemy end,
    DispelHighlightSetting = function(default, get, set) return { name = "Dispel Highlight", kind = 3, default = default, get = get, set = set } end,
}
targetDb.dispelHighlight = "bar,mine"
ns.AuraPolicy.canPurge = true   -- (a character who can purge: the purge row checks below)
-- (12-16) the raid frames started first lay themselves out: the unit frames' login refresh leaves them
local raidRefreshed = 0
ns.RaidFrames = { initialized = true, Refresh = function() raidRefreshed = raidRefreshed + 1 end }
local refreshes, realRefresh = 0, UF.Refresh
UF.Refresh = function(...) refreshes = refreshes + 1 return realRefresh(...) end
-- (12-16) the player frame laid out once at login (its cast bar mode set before the login layout), not three times
local playerLaid = 0
local realSetSize = Widget.SetSize
function Widget:SetSize(...)
    if self.fuiUnit == "player" and not self.fuiSample and self.Cast then playerLaid = playerLaid + 1 end
    return realSetSize(self, ...)
end
UF:Init()
Widget.SetSize = realSetSize
assert(playerLaid == 1, "the player frame laid out once at login, not " .. playerLaid)
assert(raidRefreshed == 0, "login lays out no raid tile again")
-- (12-16) the frame after login: spots and fading again, not a second full layout
ui:flushTimers()
UF.Refresh = realRefresh
assert(refreshes == 1, "one full layout at login")
ui.combat = true
UF.SettleAfterLogin()
ui.combat = false
assert(refreshes == 1, "in a fight: nothing moved, a Refresh waits")
ns.RaidFrames = nil
local player, target = UF:GetUnitButton("player"), UF:GetUnitButton("target")
assert(UF.initialized and moduleEvents.PLAYER_REGEN_ENABLED and not UF:GetUnitButton("focus"))
do
    for _, frame in ipairs({ player, target }) do
        local row
        for _, setting in ipairs(settings[frame]) do
            if setting.name == "Dispel Highlight" then assert(not row, "one row"); row = setting end
        end
        assert(row and row.default == "off" and row.get() == (frame == target and "bar,mine" or nil))
    end
    assert(dispelDrawn.target == "bar,mine" and dispelDrawn.player == nil, "Off and never on: nothing is made")
    -- (david_ziloth 12-12) an enemy target: the highlight is off, read as it is built
    assert(dispelSide.target == true, "an enemy target: no dispel highlight")
    ns.PartyFrames, targetDb.dispelHighlight, target.AuraHighlight = nil, nil, nil
end
-- FlareUI_UnitFramesAPI: the frames and their portraits (API.md)
do
    local api = env.FlareUI_UnitFramesAPI
    assert(api and api.version == 1 and api:GetFrame("player") == player and api:GetFrame("focus") == nil)
    local portrait = api:GetPortrait("player")
    assert(portrait == (player.Portrait:IsShown() and player.Portrait or nil), "the portrait while one shows")
    assert(api:GetPortrait("focus") == nil and api:GetFrame(5) == nil)
    -- a callback when a portrait changes size, shape or visibility
    local calls = {}
    -- (the player's calls only, in order: the target can be queued in the same flush)
    local function last(unit)
        local mine = {}
        for _, c in ipairs(calls) do if c[1] == unit then mine[#mine + 1] = c end end
        return mine[#mine], #mine
    end
    api:RegisterCallback("MiniAuras", function(unit, p, mask) calls[#calls + 1] = { unit, p, mask } end)
    UF.PortraitAPI.Watch(player)
    ui:flushTimers()
    local first, n = last("player")
    assert(first and first[2] == api:GetPortrait("player"), "first look: the current portrait (or nil)")
    UF.PortraitAPI.Watch(player)
    ui:flushTimers()
    assert(select(2, last("player")) == n, "a layout that changed nothing calls nothing")
    -- the portrait comes into view, then gets a new size: one call each, however many events
    local wasShown = player.Portrait:IsShown()
    player.Portrait:Hide()
    player.Portrait:RunScript("OnHide")
    ui:flushTimers()
    n = select(2, last("player"))
    player.Portrait:Show()
    player.Portrait:RunScript("OnShow")
    player.Portrait:RunScript("OnShow")
    ui:flushTimers()
    local shown, m = last("player")
    assert(m == n + 1 and shown[2] == player.Portrait, "shown: one call with the portrait")
    player.Portrait:SetSize(71, 71)
    player.Portrait:RunScript("OnSizeChanged", 71, 71)
    player.Portrait:RunScript("OnSizeChanged", 71, 71)
    ui:flushTimers()
    assert(select(2, last("player")) == m + 1, "a new size: one call")
    api:UnregisterCallback("MiniAuras")
    player.Portrait:SetSize(72, 72)
    player.Portrait:RunScript("OnSizeChanged", 72, 72)
    ui:flushTimers()
    assert(select(2, last("player")) == m + 1, "unregistered: no more calls")
    player.Portrait:SetShown(wasShown)
    assert(not pcall(api.RegisterCallback, api, nil, print), "an owner is needed")
end
assert(not env.PlayerFrame:IsShown() and not env.TargetFrame:IsShown())
assert(player:GetParent() == UF:GetFadeFrame("player") and env.ClickCastFrames[target])
assert(player:GetAttribute("visibility"):find("group:party", 1, true) and target:GetAttribute("visibility"):find("@target", 1, true))
assert(player.Health:GetValue() == 95 and player.Power:GetValue() == 48 and player.HealBar:GetValue() == 9)
assert(player.AbsorbBar:GetValue() == 12 and player.NameAboveText:GetText() == "|cffffb30043|r Juniper Vale", "Show Level: before the name above too")
assert(player.Level:GetText() == "43", "and still in the bar")
assert(player.NameAboveText:IsShown() and player.HealthText:GetText() == "95 / 100")
assert(target.Health:GetReverseFill() and target.Name:GetText() == "Forest Spider")
assert(not db.visibility and ns.db.profile.visibility.elements.uf_player.minAlpha == 15)
assert(playerDb.healthText == "valuemax" and targetDb.threatGlow == false and not targetDb.icons.threatGlow)
assert(focusDb.buffs == "OFF" and focusDb.debuffs == "OFF" and focusDb.hideAuras == nil)
assert(select(2, env.PlayerBottomManagedFrameContainer:GetPoint()) == player)
assert(not env.PlayerCastingBarFrame:IsShown() and UF.GetPlayerCastHolder():IsShown())
-- the open world map covers the cast bar, in a fight too; closed, the bar is over the action bars again
do
    local holder, map = UF.GetPlayerCastHolder(), env.WorldMapFrame
    assert(holder:GetFrameStrata() == "HIGH")
    ui.combat = true
    map:Show()
    assert(holder:GetFrameStrata() == "BACKGROUND")
    map:Hide()
    assert(holder:GetFrameStrata() == "HIGH")
    ui.combat = false
end
local targetBuffs, targetDebuffs = target.Auras.TOP.container, target.Auras.TOPLEFT.container
local purge, normal = target.Auras.TOP.lanes.purge.key, target.Auras.TOP.lanes.buffs.key
local harm = target.Auras.TOPLEFT.lanes.debuffs.key
assert(targetBuffs:IsShown() and targetDebuffs:IsShown() and target.AuraStackStrip)
-- purgeable buffs, then the rest, on one line: no group gap on top of the gap after each icon,
-- so the icons after the join sit in the same columns as the row below
for _, key in ipairs({ purge, normal }) do
    local layout = targetBuffs.groups[key].layout
    assert(layout.groupSpacing == 0 and layout.elementSpacing == 2, key .. ": one gap between every icon")
end
-- Centre Spell Name: the name's two ends stand equally far from the bar's
do
    local cast = target.Cast
    cast.Text.SetJustifyH = function(self, h) self.centred = h == "CENTER" end
    local function ends()
        local _, _, _, left = cast.Text:GetPoint(1)
        local _, relative, _, right = cast.Text:GetPoint(2)
        return left, relative, right
    end
    local left, relative = ends()
    assert(not cast.Text.centred)
    targetDb.castCenter = true
    UF.Redraw(target)
    local l, rel, r = ends()
    assert(cast.Text.centred and rel == cast and l == -r and l > left)
    targetDb.castCenter = nil
    UF.Redraw(target)
    assert(not cast.Text.centred and select(2, ends()) == relative)
end
-- what is anchored to an aura container must be made with Blizzard's template for it, or its SetPoint errors
assert(target.AuraStackStrip.template == "DisableUntrustedLayoutScriptsTemplate")
do
    local AP, outer = ns.AuraPolicy, env.CreateFrame("Frame", nil, target)
    local strip = target.AuraStackStrip
    strip.SetPoint = function() error("Anchoring disallowed as dependent object would inherit forbidden aspects") end
    AP.HangPast(target, outer, targetBuffs, target, true, "LEFT", 3, 2)
    local point, relative, relativePoint, _, y = outer:GetPoint(1)
    assert(point == "BOTTOMLEFT" and relative == targetBuffs and relativePoint == "TOPLEFT" and y == 2, "refused: straight past the nearer one")
    strip.SetPoint = nil
end
assert(targetDebuffs.groups[harm].filter == "HARMFUL|PLAYER" and targetBuffs.groups[purge].enabled)
assert(targetBuffs.groups[normal].filter == "HELPFUL|!RAID_PLAYER_DISPELLABLE")
assert(targetBuffs.groups[normal].candidates.maxDuration == 999999)
state.target.hostile, state.target.outOfSight = false, true
target:RunScript("OnEvent", "UNIT_FACTION", "target")
UF.UpdateAuraReach(target)
assert(targetDebuffs.groups[harm].filter == "HARMFUL" and not targetBuffs.groups[purge].enabled)
assert(targetBuffs.groups[normal].filter == "HELPFUL" and not targetBuffs.groups[normal].candidates.maxDuration)
state.target.hostile, state.target.outOfSight = true, false
target:RunScript("OnEvent", "UNIT_FACTION", "target")
UF.UpdateAuraReach(target)
assert(targetBuffs.groups[purge].enabled and targetBuffs.groups[normal].candidates.maxDuration == 999999)
local aura = env.CreateFrame("Frame", nil, targetDebuffs)
targetDebuffs.groups[harm].opts.initializeFrame(aura)
assert(aura.auraIcon == aura.FlareUI_Icon and aura.duration == aura.FlareUI_Duration)
assert(ns.auraTipKind[aura] == "solo")

-- (12-16) health, heal and power events mark the frame; one driver draws it once a frame
local function flush() UF.pendDriver:RunScript("OnUpdate", 0) end
do
    local draws, Fill = 0, player.Health.SetMinMaxValues
    player.Health.SetMinMaxValues = function(...) draws = draws + 1 return Fill(...) end
    player:RunScript("OnEvent", "UNIT_HEALTH", "player")
    player:RunScript("OnEvent", "UNIT_HEAL_PREDICTION", "player")
    player:RunScript("OnEvent", "UNIT_MAXHEALTH", "player")
    assert(draws == 0 and UF.pending[player], "marked, not drawn yet")
    flush()
    assert(draws == 1 and not UF.pending[player], "three events: one draw")
    -- a power tick moves the value and text only: no new maximum
    local maxes, SetMax = 0, player.Power.SetMinMaxValues
    player.Power.SetMinMaxValues = function(...) maxes = maxes + 1 return SetMax(...) end
    ui.time = 100.5   -- (a new frame: the same-frame power check lets it through)
    player:RunScript("OnEvent", "UNIT_POWER_FREQUENT", "player", "MANA"); flush()
    assert(maxes == 0, "a power tick sets no maximum")
    player:RunScript("OnEvent", "UNIT_MAXPOWER", "player", "MANA")
    assert(maxes == 1, "a new maximum redraws in full")
    -- hidden (Hide Player Frame in a group): nothing drawn, all of it as it shows
    player:Hide()
    draws = 0
    player:RunScript("OnEvent", "UNIT_HEALTH", "player"); flush()
    assert(draws == 0 and player.missedHot, "hidden: nothing drawn")
    player:Show()
    assert(draws == 1 and not player.missedHot, "drawn as it shows")
    player.Health.SetMinMaxValues, player.Power.SetMinMaxValues = Fill, SetMax
end
-- (12-16, performance audit F6) roster, leader and flag events in one frame: the icons drawn once, after them
do
    local icon = assert(player.LeaderIcon, "the player frame's leader icon")
    local runs, Hide, Show = 0, icon.Hide, icon.Show
    icon.Hide = function(...) runs = runs + 1 return Hide(...) end
    icon.Show = function(...) runs = runs + 1 return Show(...) end
    player:RunScript("OnEvent", "GROUP_ROSTER_UPDATE")
    player:RunScript("OnEvent", "PARTY_LEADER_CHANGED")
    player:RunScript("OnEvent", "PLAYER_FLAGS_CHANGED", "player")
    player:RunScript("OnEvent", "GROUP_ROSTER_UPDATE")
    assert(runs == 0 and UF.pending[player], "marked, not drawn yet")
    flush()
    assert(runs == 1 and not UF.pending[player] and not player.pendIndicators, "four events: one pass")
    -- hidden by then: nothing (its OnShow draws them)
    player:RunScript("OnEvent", "PLAYER_UPDATE_RESTING")
    player:Hide()
    runs = 0
    flush()
    assert(runs == 0, "hidden: not drawn")
    player:Show()
    assert(runs == 1, "drawn as it shows")
    icon.Hide, icon.Show = nil, nil
end
-- (12-16, F1) no heal and no shield: a health tick leaves the overlays; a new maximum or unreadable totals never do
do
    local heals, absorbs = env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs
    env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs = function() return 0 end, function() return 0 end
    assert(UF.PredictionArmed("player") == false)
    env.UnitGetTotalAbsorbs = function() return 5 end
    assert(UF.PredictionArmed("player") == true, "a shield")
    env.UnitGetTotalAbsorbs = function() error("secret") end
    assert(UF.PredictionArmed("player") == true, "unreadable: drawn")
    local f = { fuiUnit = "player", predArmed = false }
    UF.MarkPending(f, "health")
    assert(f.pendHealth and not f.pendPred, "health tick, nothing incoming: no overlays")
    UF.MarkPending(f, "maxhealth")
    assert(f.pendPred, "a new maximum: the overlays' range")
    UF.pending[f] = nil
    env.UnitGetIncomingHeals, env.UnitGetTotalAbsorbs = heals, absorbs
end
-- (12-16, F12) the target with Threat Glow and Threat Text off: threat events do nothing
do
    -- (the target button from above)
    if target and not UF.ThreatWanted(target) then
        local runs, Percent = 0, UF.UpdateThreatPercent
        UF.UpdateThreatPercent = function(...) runs = runs + 1 return Percent(...) end
        target:RunScript("OnEvent", "UNIT_THREAT_LIST_UPDATE", "target")
        assert(runs == 0, "no threat option: no threat work")
        UF.UpdateThreatPercent = Percent
    end
end
-- (12-16, F9) the range check runs only while a frame has Range Check on; a frame with it off is skipped
do
    local units = ns.db.profile.unitframes.units
    local saved = {}
    for _, unit in ipairs(UF.RANGE_UNITS) do
        saved[unit] = { units[unit], units[unit] and units[unit].rangeCheck }
        units[unit] = units[unit] or {}
        units[unit].rangeCheck = false
    end
    UF.SyncRangeTicker()
    assert(not UF.rangeTicker and UF.rangeIdle.target, "Range Check off everywhere: no check")
    units.target.rangeCheck = true
    UF.SyncRangeTicker()
    assert(UF.rangeTicker and not UF.rangeIdle.target and UF.rangeIdle.pet, "on for the target: checked, the pet skipped")
    -- the switch itself: off stops the check, on starts it, with no reload
    local function find(rows)
        for _, row in ipairs(rows) do if row.name == "Range Check" then return row end end
    end
    local row = assert(find(settings[env.FlareUI_UnitFramesAPI:GetFrame("target")]))
    UF.rangeKnown = { harm = {}, help = {}, melee = {} }
    row.set(nil, false)
    assert(not UF.rangeTicker and UF.rangeIdle.target)
    row.set(nil, true)
    assert(UF.rangeTicker and not UF.rangeIdle.target, "switched on: checked at once")
    UF.rangeKnown = nil
    for _, unit in ipairs(UF.RANGE_UNITS) do
        units[unit] = saved[unit][1]
        if units[unit] then units[unit].rangeCheck = saved[unit][2] end
    end
    UF.SyncRangeTicker()
end
state.player.health = 50
player:RunScript("OnEvent", "UNIT_HEALTH", "player"); flush()
assert(player.Health:GetValue() == 50 and player.Health.testGlide and player.DamageTrail:GetValue() == 95)
ui.time = 101
UF.trailDriver:RunScript("OnUpdate", 1)
assert(player.DamageTrail:GetValue() == 50 and not UF.trailDriver:GetScript("OnUpdate"))
state.player.dead, state.player.health = true, 0
player:RunScript("OnEvent", "UNIT_HEALTH", "player"); flush()
assert(player.HealthText:GetText() == "Dead" and player.PowerText:GetText() == "" and not player.Health.testGlide)
local healthLayer = player.ValueLayers[player.HealthText.FlareUI_ValueHome]
assert(healthLayer.FlareUI_Alpha == 1, "Values on Mouseover: Dead shows without the pointer")
state.player.dead, state.player.health, state.player.power = false, 90, 35
player:RunScript("OnEvent", "UNIT_HEALTH", "player"); flush()
assert(player.HealthText:GetText() == "90 / 100" and player.PowerText:GetText() == "35")
assert(healthLayer.FlareUI_Alpha == 0, "alive: on mouseover again")
-- a low power bar keeps its numbers, smaller; the pet's (that low by default) has none
do
    local height = playerDb.powerHeight
    playerDb.powerHeight = 8
    UF.Redraw(player)
    assert(player.PowerText:IsShown() and UF.PowerTextDelta(player, 8) < 0 and UF.PowerTextDelta(player, 12) == 0)
    assert(UF.PowerTextFits({ fuiUnit = "pet" }, 12) and not UF.PowerTextFits({ fuiUnit = "pet" }, 8))
    playerDb.powerHeight = 0
    UF.Redraw(player)
    assert(not player.PowerText:IsShown(), "no bar, no number")
    playerDb.powerHeight = height
    UF.Redraw(player)
end
state.player.power = 31
player:RunScript("OnEvent", "UNIT_POWER_FREQUENT", "player", "ENERGY"); flush()
assert(player.Power:GetValue() == 35)
player:RunScript("OnEvent", "UNIT_POWER_FREQUENT", "player", "MANA"); flush()
assert(player.Power:GetValue() == 31)
state.player.power = 29
player:RunScript("OnEvent", "UNIT_POWER_UPDATE", "player", "MANA"); flush()
assert(player.Power:GetValue() == 31, "power work is deduplicated on the same frame")
ui.time = 102
player:RunScript("OnEvent", "UNIT_POWER_UPDATE", "player", "MANA"); flush()
assert(player.Power:GetValue() == 29)

state.gcd = { startTime = 102, duration = 1.5 }
UF.Gcd.events:RunScript("OnEvent", "SPELL_UPDATE_COOLDOWN")
assert(player.GcdSpark:IsShown())
ui.time = 102.75
player.GcdSpark:RunScript("OnUpdate", 0.75)
assert(select(4, player.GcdSpark.Spark:GetPoint()) == player.Power:GetWidth() / 2)
ui.time = 104
player.GcdSpark:RunScript("OnUpdate", 1.25)
assert(not player.GcdSpark:IsShown())
ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "instant", 10)
assert(player.FsrSpark:IsShown())
ui.time = 106
player.FsrSpark:RunScript("OnUpdate", 2)
assert(select(4, player.FsrSpark.Spark:GetPoint()) == player.Power:GetWidth() * 0.4)
ui.time = 110
player.FsrSpark:RunScript("OnUpdate", 4)
assert(not player.FsrSpark:IsShown())

local width
for _, setting in ipairs(settings[player]) do if setting.name == "Width" then width = setting end end
assert(width and width.get() == 220)
ui.combat = true
width.set("Modern", 260)
assert(playerDb.width == 260 and player:GetWidth() == 220)
player:RunScript("OnEvent", "PLAYER_REGEN_DISABLED")
assert(player.Border.FlareUI_Pulse:IsPlaying())
ui.combat = false
UF:PLAYER_REGEN_ENABLED()
assert(player:GetWidth() == 260 and not player.Border.FlareUI_Pulse:IsPlaying())
moves[player](player, "Modern", "LEFT", 11.2, -24.7)
callbacks.layout("Modern")
local point, _, _, x, y = player:GetPoint()
assert(point == "LEFT" and x == 11 and y == -25)
-- (12-17, vyf) Width per Edit Mode layout: Modern keeps 260, another layout its own
width.set("Raid", 300)
assert(playerDb.width == 300)
callbacks.layout("Modern")
assert(playerDb.width == 260 and player:GetWidth() == 260, "back in Modern: its own width")
callbacks.layout("Raid")
assert(playerDb.width == 300, "the other layout keeps its own")
callbacks.layout("Modern")

do  -- the FlareUI Player Cast Bar's Width is what its border wraps, icon included
    local castDb, holder = ns.db.profile.unitframes.playerCastbar, UF.GetPlayerCastHolder()
    assert(castDb.width == 240 + 21 and holder:GetWidth() == castDb.width + 2 * 4, "a width saved without the icon takes it in, once")
    local castWidth
    for _, setting in ipairs(settings[holder]) do if setting.name == "Width" then castWidth = setting end end
    castWidth.set("Modern", 300)
    assert(castDb.width == 300 and holder:GetWidth() == 300 + 2 * 4 and holder:GetHeight() == 21 + 2 * 4)
    assert(select(4, holder.Cast:GetPoint(1)) == 21 + 4 and select(4, holder.Cast:GetPoint(2)) == -4, "the bar takes what the icon and border leave")
    -- the icon divider: on the join, no hole between the icon and the bar
    assert(holder.Cast.IconFrame and holder.Cast.IconFrame.border:IsShown(), "the divider between the icon and the bar")
    local function converted(saved)
        UF.CastWidthWithIcon(saved)
        UF.CastWidthWithIcon(saved)
        return saved.width
    end
    -- the box stays as it was for every bar, on the default too
    assert(converted({ width = 250, height = 25 }) == 275, "the old default saved: the icon taken in")
    assert(converted({ height = 25 }) == nil, "on the default: the new default is the same box")
    assert(converted({ height = 30 }) == 280, "default width, another height")
    assert(converted({ width = 300, height = 30 }) == 330, "once only")
    assert(converted({ width = 300, height = 30, icon = false }) == 300, "no icon: nothing to take in")
    assert(converted({ icon = false }) == 250, "no icon on the default: the old width, not the new default")
end

state.target.casting = { noInterrupt = false, duration = {} }
target:RunScript("OnEvent", "UNIT_SPELLCAST_START", "target", "Cast-1", 686)
assert(target.Cast:IsShown() and target.Cast.Text:GetText() == "Shadow Bolt")
assert(target.Cast.timerDuration == state.target.casting.duration and target.Cast.timerDirection == env.Enum.StatusBarTimerDirection.ElapsedTime)
state.target.casting.noInterrupt = true
target:RunScript("OnEvent", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE", "target")
local r, g, b = target.Cast:GetStatusBarColor()
assert(r == g and g == b, "uninterruptible cast is grey")
state.target.casting = nil
target:RunScript("OnEvent", "UNIT_SPELLCAST_INTERRUPTED", "target")
assert(target.Cast.flashing and target.Cast.Text:GetText() == "Interrupted")
target.Cast.flashTimer.callback()
assert(not target.Cast:IsShown())

-- Elite & Rare: the dragon for an elite, rare or boss and none for the rest; the border
-- stays bronze for all (11-26: no gold or silver any more), a glow gives it back bronze; off with the
-- icon's switch.
do
    local border = target.Border
    local function at(c) local r, g, b = border:GetBackdropBorderColor() return r == c.r and g == c.g and b == c.b end
    local function classify(kind)
        state.target.classification = kind
        target:RunScript("OnEvent", "UNIT_CLASSIFICATION_CHANGED", "target")
    end
    for _, kind in ipairs({ "elite", "worldboss", "rare", "rareelite", "normal" }) do
        classify(kind)
        assert(at(ns.BORDER_COLOR), kind)
        local dragon = target.FUIDragon and target.FUIDragon.kind
        assert(dragon == ({ elite = "Elite", worldboss = "Boss", rare = "Rare", rareelite = "Rare" })[kind], kind)
        assert(not target.ClassIcon:IsShown(), kind)
    end
    classify("elite")
    UF.SetBorderGlow(border, 1, 0, 0)
    assert(border.fuiGlow == true and at({ r = 1, g = 0, b = 0 }))
    classify("rare")
    assert(at({ r = 1, g = 0, b = 0 }), "the glow keeps the border")
    UF.SetBorderGlow(border)
    assert(at(ns.BORDER_COLOR), "the border comes back bronze")
    targetDb.icons.classification = { shown = false }
    classify("elite")
    assert(at(ns.BORDER_COLOR) and not target.ClassIcon:IsShown() and target.FUIDragon.kind == nil)
    targetDb.icons.classification = nil
    -- Edit Mode: no dragon on the target, even on a real elite (only the boss samples show one)
    ui.editing = true
    classify("elite")
    assert(target.FUIDragon.kind == nil and not target.ClassIcon:IsShown())
    ui.editing = false
    classify("elite")
    assert(target.FUIDragon.kind == "Elite")
    classify(nil)
    assert(at(ns.BORDER_COLOR))
end

-- the name above sits over the ring and the elite dragon
assert(player.NameAboveText:GetParent() == player.NameAboveHolder and player.NameAboveHolder:GetFrameLevel() == player:GetFrameLevel() + 6)
player.auraLift = 16
ns.NameAbove.Layout(player, playerDb, player, player.Name)
assert(player.NameAboveHolder:GetFrameLevel() == player:GetFrameLevel() + 16)
player.auraLift = 40   -- an addon's portrait icon registered later: the levels again, with no new layout
UF.RestackAuras(player)
assert(player.NameAboveHolder:GetFrameLevel() == player:GetFrameLevel() + 40, "the name above follows the auras' lift")
player.auraLift = nil
UF.RestackAuras(player)
ns.NameAbove.Layout(player, playerDb, player, player.Name)

-- The level before the name above: the bar's + and R, a new level, Show Level off, the skull
do
    local above = player.NameAboveText
    local function level(event) player:RunScript("OnEvent", event or "UNIT_LEVEL", "player") return above:GetText() end
    state.player.level = 44
    assert(level() == "|cffffb30044|r Juniper Vale")
    for kind, mark in pairs({ elite = "+", rare = "R", rareelite = "R+" }) do
        state.player.classification = kind
        assert(level("UNIT_CLASSIFICATION_CHANGED") == "|cffffb30044" .. mark .. "|r Juniper Vale", kind)
    end
    state.player.classification = nil
    state.player.level = -1
    ns.HIGH_LEVEL_SKULL, ns.SetHighLevelText = "SKULL", function(fs) fs:SetText("SKULL") end
    assert(level() == "SKULL Juniper Vale")
    state.player.level, playerDb.showLevel = 43, false
    assert(level() == "Juniper Vale")
    playerDb.showLevel = true
    local readable = env.canaccessvalue
    local shownLevel = ns.UnitShownLevel
    ns.UnitShownLevel = function() return 51 end
    env.canaccessvalue = function(v) return v ~= 51 and readable(v) end
    assert(level() == "51 Juniper Vale", "a secret level goes to the text unread")
    env.canaccessvalue, ns.UnitShownLevel = readable, shownLevel
    assert(level() == "|cffffb30043|r Juniper Vale")
    -- the ring styles have the level in their disc
    local ring = ns.UFRing
    ns.UFRing = setmetatable({ Applies = function() return true end }, { __index = ring })
    UF.SetNameAbove(player)
    assert(above:GetText() == "Juniper Vale")
    ns.UFRing = ring
    UF.SetNameAbove(player)
end

-- the crown on any group's leader, not only your own group's (Blizzard's UnitLeadsAnyGroup)
do
    local was = env.UnitLeadsAnyGroup
    env.UnitLeadsAnyGroup = function(unit) return unit == "target" end
    target:RunScript("OnEvent", "UNIT_FACTION", "target")
    assert(target.LeaderIcon and target.LeaderIcon:IsShown(), "another group's leader shows the crown")
    env.UnitLeadsAnyGroup = function() return false end
    target:RunScript("OnEvent", "UNIT_FACTION", "target")
    assert(not target.LeaderIcon:IsShown())
    env.UnitLeadsAnyGroup = was
end

-- the PvP crest where the game hides the flag (battlegrounds): drawn by faction, the secret flag
-- sets its alpha; a readable flag works as before
do
    local icon = target.PvPIcon
    local function emit() target:RunScript("OnEvent", "UNIT_FACTION", "target") end
    state.target.pvp = true
    emit()
    assert(icon:IsShown() and icon:GetAlpha() == 1)
    local fed
    function icon:SetAlphaFromBoolean(value, on, off) fed = { value, on, off }; self:SetAlpha(0) end
    state.target.pvp = "hidden"
    emit()
    assert(icon:IsShown() and fed[1] == "hidden" and fed[2] == 1 and fed[3] == 0)
    state.target.pvp = true
    emit()
    assert(icon:IsShown() and icon:GetAlpha() == 1, "the secret's alpha doesn't stay")
    icon.SetAlphaFromBoolean = nil
    state.target.pvp = "hidden"
    emit()
    assert(not icon:IsShown(), "no way to show it unread: hidden")
    state.target.pvp = nil
    emit()
    assert(not icon:IsShown())
end

ui.editing = true
callbacks.enter()
assert(player:GetAttribute("visibility") == nil and targetDebuffs.editPreview)
local cast = UF.GetPlayerCastHolder().Cast
assert(cast:IsShown() and cast.Text:GetText() == "Sample Channel" and cast.LagZone:IsShown())
assert(cast.timerDirection == env.Enum.StatusBarTimerDirection.RemainingTime)
-- Show Latency off: no red end
do
    local pc, zone = db.playerCastbar, cast.LagZone
    local function draw() UF.UpdatePlayerCastExtras(cast, "UNIT_SPELLCAST_START", false, nil, 1000, 4000, nil, 686) end
    draw()
    assert(zone:IsShown())
    pc.latency = false
    draw()
    assert(not zone:IsShown())
    pc.latency = nil
    draw()
    assert(zone:IsShown())
    local item = UF.LatencySetting(function() return true end, function() end)
    assert(item.name == "Show Latency" and item.default == true)
end
-- Channel Ticks, the separate Player Cast Bar's switch (off): a line where each tick lands
do
    local pc, getName = db.playerCastbar, env.C_Spell.GetSpellName
    env.C_Spell.GetSpellName = function(id) return ({ [5143] = "Arcane Missiles", [25345] = "Arcane Missiles", [686] = "Shadow Bolt" })[id] end
    UF.channelTickNames = nil
    local function shown()
        local n = 0
        for _, tick in ipairs(cast.Ticks or {}) do if tick:IsShown() then n = n + 1 end end
        return n
    end
    local function channel(spell, endMs) UF.UpdatePlayerCastExtras(cast, "UNIT_SPELLCAST_CHANNEL_START", true, nil, 1000, endMs or 6000, nil, spell) end
    channel(25345)
    assert(shown() == 0, "off by default")
    pc.channelTicks = true
    channel(25345)
    assert(shown() == 4, "five missiles over 5 s, any rank: four lines between them")
    channel(25345, 4000)
    assert(shown() == 2, "a channel cut short keeps only the ticks still to come")
    channel(686)
    assert(shown() == 0, "a spell with no known tick rate: none")
    assert(UF.CHANNEL_TICK_IDS[1316697] == 1, "Wrack ticks each second")
    channel(25345)
    UF.UpdatePlayerCastExtras(cast, "UNIT_SPELLCAST_START", false, nil, 1000, 6000, nil, 5143)
    assert(shown() == 0, "a cast: none")
    cast.standalone = false
    channel(25345)
    assert(shown() == 0, "only the separate Player Cast Bar")
    cast.standalone = true
    channel(25345)
    UF.HideCastExtras(cast)
    assert(shown() == 0, "the cast's end hides them")
    pc.channelTicks = nil
    env.C_Spell.GetSpellName, UF.channelTickNames = getName, nil
    local core = assert(io.open("Core.lua")):read("*a")
    assert(core:find("channelTicks = false") and not core:find("channelTicks = true"), "Show Channel Ticks is off by default")
end
-- Range Check never asks a "next swing" attack: those are in range at any distance
do
    local class, known = env.UnitClass, {}
    for name, lists in pairs(UF.RANGE_SPELLS) do
        for _, kind in ipairs({ "harm", "help", "melee" }) do
            for _, id in ipairs(lists[kind] or {}) do
                assert(id ~= 78 and id ~= 2973 and id ~= 6807, name)
            end
        end
    end
    local spell, spells, enum = env.C_Spell, env.C_SpellBook, env.Enum.SpellBookSpellBank
    env.Enum.SpellBookSpellBank = { Player = 0 }
    env.C_SpellBook = { GetNumSpellBookSkillLines = function() return 0 end }
    env.C_Spell = {}
    env.UnitClass = function() return "Hunter", "HUNTER" end
    env.C_Spell.GetSpellName = function(id) return "spell" .. id end
    env.C_SpellBook.IsSpellKnown = function(id) return known[id] == true end
    local function list(...)
        known = {}
        for _, id in ipairs({ ... }) do known[id] = true end
        UF.rangeKnown = nil
        return table.concat(UF.RangeKnown("harm"), ",")
    end
    -- no Raptor Strike stand-in before Wing Clip: it kept the frame bright at any distance
    assert(list(75) == "75", "before Wing Clip: the shots alone")
    assert(list(75, 3044, 2974) == "75,3044,2974")
    -- no spell answers: about 28 yards by the interact distance, out of a fight only
    local interact, combat = env.CheckInteractDistance, env.InCombatLockdown
    local near
    env.CheckInteractDistance = function(_, index) assert(index == 4) return near end
    env.InCombatLockdown = function() return false end
    near = false
    assert(UF.FarByInteract("target") == true, "beyond 28 yards")
    near = true
    assert(UF.FarByInteract("target") == false)
    near = nil
    assert(UF.FarByInteract("target") == false, "no answer: bright")
    near = false
    local wasCombat = ui.combat
    ui.combat = true
    assert(UF.FarByInteract("target") == false, "never asked in a fight")
    ui.combat = wasCombat
    env.CheckInteractDistance, env.InCombatLockdown = interact, combat
    env.UnitClass, env.C_Spell, env.C_SpellBook, env.Enum.SpellBookSpellBank = class, spell, spells, enum
    UF.rangeKnown = nil
end
-- Plumber's pet food button moves onto the happiness face shown
do
    local home, face = env.CreateFrame("Frame"), env.CreateFrame("Frame")
    home.GetChildren = function(self) return unpack(self.kids or {}) end
    local button = env.CreateFrame("Button", nil, home)
    button.enabled, button.GetFeedPetSpellName = true, function() end
    button.Attach = function(self) self:SetParent(home) end
    home.kids = { env.CreateFrame("Frame", nil, home), button }
    local loaded = env.C_AddOns.IsAddOnLoaded
    env.PetFrameHappiness = home
    UF.PlumberPetFood(face)
    assert(button:GetParent() == home, "without Plumber nothing moves")
    env.C_AddOns.IsAddOnLoaded = function(name) return name == "Plumber" end
    local combat = ui.combat
    ui.combat = true
    UF.PlumberPetFood(face)
    assert(button:GetParent() == home, "not in a fight")
    ui.combat = false
    UF.PlumberPetFood(face)
    assert(button:GetParent() == face and select(2, button:GetPoint(1)) == face)
    button:Attach()
    assert(button:GetParent() == face, "switched on again in Plumber")
    ui.combat, env.C_AddOns.IsAddOnLoaded, env.PetFrameHappiness = combat, loaded, nil
    UF.plumberFood, UF.plumberFace = nil, nil
end
local tick = ui.timers[#ui.timers].callback
tick()
assert(cast.Text:GetText() == "Sample Cast (R2)" and cast.Delay:GetText() == "+0.5")
assert(cast.Delay:IsShown() and cast.timerDirection == env.Enum.StatusBarTimerDirection.ElapsedTime)
do  -- a setting changed in Edit Mode redraws the running sample: it doesn't start the next one
    local started = cast.timerDuration.start
    ui.time = (ui.time or 100) + 1
    UF.RedrawPlayerCast()
    assert(cast.Text:GetText() == "Sample Cast (R2)" and cast.timerDuration.start == started)
end
assert(targetDebuffs.groups[harm].maxFrameCount == 4 and target.Auras.TOPLEFT.lanes["debuffs#fill2"])
ui.editing = false
callbacks.exit()
assert(not cast:IsShown() and not targetDebuffs.editPreview and targetDebuffs.groups[harm].maxFrameCount == 9)
-- a corner wraps at the frame's middle only while the edge's other corner is in use
do
    local buffs, debuffs = targetDb.buffs, targetDb.debuffs
    targetDb.buffs, targetDb.debuffs = "BOTTOMLEFT", "BOTTOMRIGHT"
    UF:Refresh()
    local function Value(corner)
        local v = target.Auras[corner].container.lineSize
        return type(v) == "table" and v[1] or v
    end
    local half = Value("BOTTOMLEFT")
    assert(half < target:GetWidth() / 2 and Value("BOTTOMRIGHT") == half, "both corners used: half each")
    targetDb.buffs = "TOPLEFT"
    UF:Refresh()
    assert(Value("BOTTOMRIGHT") > target:GetWidth() / 2, "alone on its edge: past the middle")
    assert(Value("TOPLEFT") > target:GetWidth() / 2)
    targetDb.buffs = "OFF"
    UF:Refresh()
    assert(Value("BOTTOMRIGHT") > target:GetWidth() / 2)
    -- Above the Frame: as many as Max Buffs says, on lines the frame's width long
    local amount, width = targetDb.buffAmount, targetDb.width
    local function Max()
        local entry = target.Auras.TOP
        return entry.container.groups[entry.lanes.buffs.key].maxFrameCount
    end
    targetDb.buffs, targetDb.debuffs, targetDb.buffAmount = "TOP", "BOTTOMRIGHT", 3
    UF:Refresh()
    local narrow = Value("TOP")
    assert(Max() == 3 and narrow > target:GetWidth() / 2, "Max Buffs, on the whole width")
    -- Above the Frame starts from the left again (the 11-27 centring was rolled back)
    local point, rel, relPoint = target.Auras.TOP.container:GetPoint(1)
    assert(point == "BOTTOMLEFT" and rel == target and relPoint == "TOPLEFT", "Above the Frame: from the left, " .. tostring(point))
    assert(target.Auras.BOTTOMRIGHT.container:GetPoint(1) == "TOPRIGHT", "a corner: its own side")
    targetDb.width, targetDb.buffAmount = target:GetWidth() + 120, 12
    UF:Refresh()
    assert(Max() == 12 and Value("TOP") == narrow + 120, "a wider frame, a longer line")
    targetDb.buffAmount, targetDb.width = amount, width
    targetDb.buffs, targetDb.debuffs = buffs, debuffs
    UF:Refresh()
end
-- Values on Mouseover keeps each text on a layer of its own bar: a hidden druid mana bar
-- (caster form) no longer hides the health numbers with it
do
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    local healthBar = env.CreateFrame("Frame", nil, frame)
    local manaBar = env.CreateFrame("Frame", nil, frame)
    local manaText, healthText = manaBar:CreateFontString(), healthBar:CreateFontString()
    UF.ValuesOnHover(frame, true, { manaText, healthText })
    assert(manaText:GetParent() ~= healthText:GetParent(), "one layer per bar")
    assert(healthText:GetParent():GetParent() == healthBar and manaText:GetParent():GetParent() == manaBar)
    manaBar:Hide()
    UF.SetValueLayersAlpha(frame, 1)
    assert(healthText:IsVisible() and not manaText:IsVisible(), "the health numbers stay with the mana bar hidden")
    UF.SetValueLayersAlpha(frame, 0)
    assert(healthText:GetParent():GetAlpha() == 0 and manaText:GetParent():GetAlpha() == 0, "off the frame: all hidden")
    UF.ValuesOnHover(frame, true, { manaText, healthText })
    assert(manaText:GetParent():GetParent() == manaBar, "a second pass keeps each text on its own bar")
    -- in group content a layer's alpha can't be read: it never is
    local sets = 0
    local layer = healthText:GetParent()
    function layer:GetAlpha() error("secret number value") end
    function layer:SetAlpha(a) sets = sets + 1 self.alpha = a end
    UF.SetValueLayersAlpha(frame, 1)
    UF.SetValueLayersAlpha(frame, 1)
    assert(sets == 1 and layer.alpha == 1, "set once, not read back")
    UF.SetValueLayersAlpha(frame, 0)
    assert(sets == 2 and layer.alpha == 0)
end
-- pointing at a frame's auras counts as pointing at the frame
do
    local foci = env.GetMouseFoci
    local f = UF:GetUnitButton("player")
    local over = f.mouseOver
    f.mouseOver = false
    local container = env.CreateFrame("Frame", nil, f)
    local aura = env.CreateFrame("Button", nil, container)
    local on = {}
    env.GetMouseFoci = function() return on end
    assert(not UF:IsMouseOverUnit("player"))
    on = { aura }
    assert(UF:IsMouseOverUnit("player"))
    on = { env.CreateFrame("Frame", nil, env.UIParent) }
    assert(not UF:IsMouseOverUnit("player"))
    on = { { IsForbidden = function() return true end } }
    assert(not UF:IsMouseOverUnit("player"))
    env.GetMouseFoci, f.mouseOver = foci, over
end
-- Kick Ready: the interrupt by its best known rank (its rank 1 no longer counts as known)
do
    local KICK = UF.KICK
    local book, spell, player, enum = env.C_SpellBook, env.C_Spell, ns.IsPlayerSpell, env.Enum.SpellBookSpellBank
    local names = { [1766] = "Kick", [1767] = "Kick", [2139] = "Counterspell" }
    local ranks = { [1766] = "Rank 1", [1767] = "Rank 2" }
    local items, cooling = { 1766, 1767 }, false
    env.Enum.SpellBookSpellBank = { Player = 0 }
    env.C_SpellBook = {
        GetNumSpellBookSkillLines = function() return 1 end,
        GetSpellBookSkillLineInfo = function() return { itemIndexOffset = 0, numSpellBookItems = #items } end,
        GetSpellBookItemInfo = function(i) return { spellID = items[i] } end,
        IsSpellKnown = function(id) return id == 1767 end,
    }
    ns.IsPlayerSpell = function() return true end
    env.C_Spell = setmetatable({
        GetSpellName = function(id) return names[id] end,
        GetSpellSubtext = function(id) return ranks[id] end,
        GetSpellCooldown = function(id) return { isActive = cooling and id == 1767, isOnGCD = false } end,
        GetSpellCooldownDuration = function() end,
    }, { __index = spell })
    KICK.Learn()
    assert(KICK.Active() == 1767 and KICK.IsReady() == true and KICK.known[1766] == nil)
    cooling = true
    KICK.Refresh(true)
    assert(KICK.Active() == 1767 and KICK.IsReady() == false)
    -- no book entry: known by its own ID, as before
    cooling, items = false, {}
    env.C_SpellBook.IsSpellKnown = function(id) return id == 2139 end
    KICK.Learn()
    assert(KICK.Active() == 2139 and KICK.IsReady() == true)
    -- (12-16) Kick Ready None everywhere (the default): a cooldown event reads no interrupt cooldown
    do
        local plates, reads = UF.kickPlates, 0
        local read = env.C_Spell.GetSpellCooldown
        env.C_Spell.GetSpellCooldown = function(...) reads = reads + 1 return read(...) end
        UF.kickPlates = nil
        assert(KICK.Wanted() == false, "None everywhere")
        KICK.events:GetScript("OnEvent")(KICK.events, "SPELL_UPDATE_COOLDOWN")
        assert(reads == 0, "nothing read while Kick Ready is None")
        UF.kickPlates = function() return true end
        assert(KICK.Wanted() == true)
        KICK.events:GetScript("OnEvent")(KICK.events, "SPELL_UPDATE_COOLDOWN")
        assert(reads > 0, "a plate type with Kick Ready: read")
        UF.kickPlates, env.C_Spell.GetSpellCooldown = plates, read
    end
    -- Kick Ready, each frame's own (Edit Mode Cast Bar: target, focus, boss):
    -- None until picked; the cast bar carries its frame's pick; the colour follows Frame Colours
    do
        local enemy = { unit = "target" }
        local canAttack = env.UnitCanAttack
        env.UnitCanAttack = function() return true end
        assert(UF.KickParts({}) == nil and UF.KickParts(nil) == nil, "never saved: None")
        assert(KICK.Color(enemy) == nil, "a bar with no pick: the cast's own colour")
        enemy.fuiKick = UF.KickParts({ kickReady = true })
        assert(KICK.Color(enemy) == KICK.READY, "Colour: the Kick Ready colour")
        enemy.fuiKick = UF.KickParts({ kickMark = true })
        assert(KICK.Color(enemy) == nil, "Mark only: the cast's own colour")
        -- Mark off: the mark is hidden and nothing is made
        local host = { hidden = false, Hide = function(self) self.hidden = true end }
        local cast = { KickHost = host, fuiKick = UF.KickParts({ kickReady = true }) }
        UF.UpdateKickTick(cast, false, nil, false)
        assert(host.hidden, "Mark off: hidden")
        -- the Edit Mode dropdown ticks and unticks each part, Reset clears both
        local saved = {}
        local item = UF.KickReadySetting(function(k) return saved[k] end, function(_, k, v) saved[k] = v end)
        assert(item.multiple and #item.values == 2 and #item.get() == 0, "None first")
        item.set(nil, "kickMark")
        assert(saved.kickMark == true and item.get()[1] == "kickMark", "Mark ticked")
        item.set(nil, "kickMark")
        assert(saved.kickMark == false, "and unticked")
        item.set(nil, "kickReady")
        item.set(nil, nil, true)
        assert(saved.kickReady == false and saved.kickMark == false, "Reset: None")
        env.UnitCanAttack = canAttack
        assert(UF.PALETTES.flareui.kickReady and UF.PALETTES.blizzard.kickReady, "both palettes carry the colour")
    end
    -- a warrior: only the one the stance (and a shield) allows counts; low rage alone doesn't matter
    env.C_SpellBook.IsSpellKnown = function(id) return id == 6552 or id == 72 end
    local usable = { [6552] = false, [72] = true }
    local noRage = {}
    names[6552], names[72] = "Pummel", "Shield Bash"
    env.C_Spell = setmetatable({ IsSpellUsable = function(id) return usable[id], noRage[id] or false end }, { __index = env.C_Spell })
    KICK.Learn()
    assert(KICK.Active() == 72 and KICK.IsReady() == true, "Defensive Stance: Shield Bash")
    cooling = true
    KICK.known[72] = false
    assert(KICK.IsReady() == false, "Pummel is off cooldown but can't be pressed here")
    usable[6552], usable[72], noRage[6552] = false, false, true
    assert(KICK.IsReady() == true and KICK.Active() == 6552, "no rage for it yet")
    assert(KICK.events:IsEventRegistered("UPDATE_SHAPESHIFT_FORM"))
    cooling = false
    env.C_SpellBook.IsSpellKnown = function() return false end
    KICK.Learn()
    assert(KICK.Active() == nil and KICK.IsReady() == nil)
    env.C_SpellBook, env.C_Spell, ns.IsPlayerSpell, env.Enum.SpellBookSpellBank = book, spell, player, enum
end
-- Copy Look to All Frames: the player's look on every other frame, the party's two styles,
-- raid, boss and flag carriers; nothing in a fight
do
    playerDb.texture, playerDb.border, playerDb.bgOpacity = "Test Texture", "Test Border", 40
    ui.combat = true
    assert(not UF.CopyLookToAll("player"), "not in a fight")
    ui.combat = false
    db.raid = db.raid or {}
    db.raid.sizes = { [25] = { texture = "Old", width = 80 } }
    assert(UF.CopyLookToAll("player"))
    assert(db.raid.sizes[25].texture == nil and db.raid.sizes[25].width == 80, "a raid size's own look copy goes; its size stays")
    assert(targetDb.texture == "Test Texture" and targetDb.border == "Test Border" and targetDb.bgOpacity == 40)
    assert(db.party.classic.texture == "Test Texture" and db.party.raid.texture == "Test Texture")
    assert(db.raid.texture == "Test Texture" and db.boss.border == "Test Border" and db.flagCarriers.bgOpacity == 40)
    assert(targetDb.mirror == true, "only the look rows are copied")
end
-- Craft Batch: one bar over a batch of crafts, "(done/total)" after the timer
do
    local bar = UF.GetPlayerCastHolder().Cast
    ui.editing = false
    local left = 4
    env.C_TradeSkillUI = { GetRemainingRecasts = function() return left end }
    local b = UF.CraftBatchStep(bar, true, 10000, 12000, 1)
    assert(b and b.total == 5 and b.done == 0 and b.each == 2 and b.start == 10, "Create 5: the first of five")
    assert(UF.CraftBatchStep(bar, true, 10000, 12500, 1) == b and b.total == 5, "the same craft's updates change nothing")
    UF.ShowCraftCount(bar, b)
    assert(bar.CraftTotal:IsShown() and bar.CraftTotal:GetText() == "(0/5)")
    assert(UF.CraftBatchBetween(bar) and b.done == 1 and b.waiting and bar.CraftTotal:GetText() == "(1/5)", "one made, the bar stays")
    left = 3
    b = UF.CraftBatchStep(bar, true, 12100, 14100, 2)
    assert(b.done == 1 and b.total == 5 and not b.waiting and math.abs(b.start - 10.1) < 0.001, "the next craft: the bar keeps the batch's start")
    b.done = 4
    assert(not UF.CraftBatchBetween(bar), "the last one ends as a normal cast")
    UF.EndCraftBatch(bar)
    assert(bar.batch == nil and not bar.CraftTotal:IsShown())
    left = 0
    assert(UF.CraftBatchStep(bar, true, 1000, 3000, 3) == nil, "a single craft: no batch")
    left = 4
    assert(UF.CraftBatchStep(bar, false, 1000, 3000, 4) == nil, "not a craft: no batch")
    -- the first craft of a batch: the game says how many follow only a moment later
    do
        local realAfter, waiting, redrawn = env.C_Timer.After, {}, 0
        env.C_Timer.After = function(_, fn) waiting[#waiting + 1] = fn end
        local wasID, wasShown = bar.castBarID, bar:IsShown()
        local function redraw() redrawn = redrawn + 1; UF.CraftBatchStep(bar, true, 1000, 3000, 9) end
        bar.castBarID = 9
        bar:Show()
        left = 0
        UF.CraftCountSoon(bar, true, 9, redraw)
        UF.CraftCountSoon(bar, true, 9, redraw)
        assert(#waiting == 2, "two looks, asked for once per cast")
        waiting[1]()
        assert(redrawn == 0, "still 0: nothing to show")
        left = 19
        waiting[2]()
        assert(redrawn == 1 and bar.batch and bar.batch.total == 20, "20 crafts, known on the first one")
        waiting[2]()
        assert(redrawn == 1, "a batch that shows is left alone")
        UF.EndCraftBatch(bar)
        bar.castBarID = 10
        waiting[2]()
        assert(redrawn == 1, "another cast by then: nothing")
        UF.CraftCountSoon(bar, false, 11, redraw)
        assert(#waiting == 2, "not a craft: never asked")
        bar.castBarID = wasID
        bar:SetShown(wasShown)
        env.C_Timer.After = realAfter
    end
    -- off by default: with the switch unset, a craft runs as a plain cast
    assert(ns.db.profile.unitframes.playerCastbar.craftBatch == nil)
    local core = assert(io.open("Core.lua")):read("*a")
    assert(select(2, core:gsub("craftBatch = false", "")) == 2 and not core:find("craftBatch = true"), "Show Craft Batch is off by default")
    assert(UF.PlayerCastSettings(bar) == ns.db.profile.unitframes.playerCastbar, "the standalone bar reads its own settings")
    -- Craft Batch off: each craft its own bar, the batch's time left after the timer
    ui.time = 10
    left = 4
    UF.ShowCraftTimeLeft(bar, true, 10000, 12000)
    assert(bar.CraftTotal:IsShown() and bar.CraftTotal:GetText() == "(0:10)", "this craft's 2 s and four more of 2 s")
    left = 0
    UF.ShowCraftTimeLeft(bar, true, 18000, 20000)
    assert(not bar.CraftTotal:IsShown(), "the last craft: no batch time")
    left = 4
    UF.ShowCraftTimeLeft(bar, false, 1000, 3000)
    assert(not bar.CraftTotal:IsShown(), "not a craft: nothing")
    env.C_TradeSkillUI = nil
end
-- Range Check on the pet frame: solo, the group range check has no answer for the pet,
-- so the frame is measured with your helpful spells (none known here: full); in a group it reads UnitInRange
do
    state.pet = { name = "Quzbis", health = 100, power = 100, online = true }
    ns.db.profile.unitframes.units.pet = { enabled = true, rangeCheck = true }
    local grouped, inRange = false, false
    env.IsInGroup = function() return grouped end
    env.UnitInRange = function() return inRange, true end
    UF.rangeKnown = { harm = {}, help = {}, melee = {} }
    local f = env.CreateFrame("Frame")
    function f:SetAlphaFromBoolean(value, on, off) self:SetAlpha(value and on or off) end
    f:SetAlpha(0.2)
    UF.ApplyRangeAlpha(f, "pet")
    assert(f:GetAlpha() == 1, "solo: the pet next to you stays bright")
    grouped = true
    UF.ApplyRangeAlpha(f, "pet")
    assert(f:GetAlpha() == UF.RANGE_ALPHA, "in a group: the group range check, out of range")
    inRange = true
    UF.ApplyRangeAlpha(f, "pet")
    assert(f:GetAlpha() == 1, "in a group: in range")
    state.pet, UF.rangeKnown, env.IsInGroup, env.UnitInRange = nil, nil, nil, nil
    ns.db.profile.unitframes.units.pet = nil
end
-- Show Combat Text on the target: its own UNIT_COMBAT listener; a new target clears the numbers
do
    local ring = ns.UFRing
    ns.UFRing = setmetatable({ Style = function() return "flare" end }, { __index = ring })
    env.BreakUpLargeNumbers = env.BreakUpLargeNumbers or function(v) return tostring(v) end
    local target = env.FlareUI_UnitFramesAPI:GetFrame("target")
    targetDb.combatText = true
    UF.CombatTextSync()
    local listen = assert(UF.CT.targetEvents, "the target gets its own listener")
    assert(listen.events.UNIT_COMBAT and listen.events.PLAYER_TARGET_CHANGED)
    target:Show()
    listen:GetScript("OnEvent")(listen, "UNIT_COMBAT", "target", "WOUND", "", 250, 1)
    assert(target.CombatText and target.CombatText:IsShown(), "a hit on the target shows on its portrait")
    listen:GetScript("OnEvent")(listen, "PLAYER_TARGET_CHANGED")
    assert(not target.CombatText:IsShown(), "a new target clears the last one's numbers")
    -- the focus shares that listener, with its own change event
    focusDb.combatText = true
    UF.CombatTextSync()
    assert(listen.events.UNIT_COMBAT and listen.events.PLAYER_FOCUS_CHANGED)
    targetDb.combatText = nil
    UF.CombatTextSync()
    assert(next(listen.events) == nil, "target off and the focus frame off (focusDb.enabled): nothing listens")
    focusDb.combatText = nil
    UF.CombatTextSync()
    assert(next(listen.events) == nil, "off: the target listener stops")
    ns.UFRing = ring
end
-- Gamepad UI: Blizzard's TargetFrame stays the target menu's owner, shown and hidden by the
-- game's secure unit watch, never by Show calls from addon code (a Hide no longer brings it back)
do
    local watched
    local blizz = env.CreateFrame("Button", "FlareTestTargetFrame", env.UIParent)
    blizz:Hide()
    env.RegisterUnitWatch = function(frame) watched = frame end
    UF.KeepAsMenuOwner("FlareTestTargetFrame", target)
    assert(watched == blizz, "the game's unit watch shows and hides it")
    assert(not blizz:IsShown(), "not shown from addon code")
    blizz:Show()
    blizz:Hide()
    assert(not blizz:IsShown(), "a Hide is not undone from addon code")
    assert(blizz:GetAlpha() == 0)
    env.RegisterUnitWatch = nil
end
-- the target's quest mark: a mob the game calls unrelated, with an open objective of yours in its
-- tooltip (one that only drops a quest item), is marked too, through the nameplates' tooltip reader
do
    local boss, attack, related, plates = env.UnitIsQuestBoss, env.UnitCanAttack, env.C_QuestLog.UnitIsRelatedToActiveQuest, ns.Nameplates
    env.UnitIsQuestBoss = function() return false end
    env.UnitCanAttack = function() return true end
    env.C_QuestLog.UnitIsRelatedToActiveQuest = function() return false end
    local answer
    ns.Nameplates = { QuestLines = function(unit, strict) assert(unit == "target" and strict == true); return answer end }
    answer = "3/10"
    assert(UF.QuestShown("target") == true, "item-drop mob: marked")
    answer = nil
    assert(UF.QuestShown("target") == false, "nothing open: no mark")
    answer = false   -- (unreadable now)
    assert(UF.QuestShown("target") == false)
    env.UnitIsQuestBoss, env.UnitCanAttack, env.C_QuestLog.UnitIsRelatedToActiveQuest, ns.Nameplates = boss, attack, related, plates
end
-- Plumber pet food menu: Plumber initializes modules on PLAYER_ENTERING_WORLD (after FlareUI's PLAYER_LOGIN).
-- Covers: (1) early PLAYER_LOGIN call waiting for UF:PLAYER_ENTERING_WORLD, (2) missing button settling with
-- zero looping timers, (3) first call occurring late after world entry (e.g. happiness marker turned on
-- mid-session), and (4) delayed adoption + re-adoption on later Attach calls.
do
    local prevLoaded, prevHome, prevReady = env.C_AddOns.IsAddOnLoaded, env.PetFrameHappiness, ns.SettingsReady
    local home = env.CreateFrame("Frame", "PetFrameHappiness", env.UIParent)
    local face = env.CreateFrame("Frame", nil, env.UIParent)
    env.C_AddOns.IsAddOnLoaded = function(name) return name == "Plumber" end
    ns.SettingsReady = function() return false end
    UF.plumberFood, UF.plumberFace, UF.plumberPetRetry, UF.plumberPetEntered = nil, nil, nil, nil
    ui:flushTimers()

    -- 1. Missing button at PLAYER_LOGIN: remembers face, waits for UF:PLAYER_ENTERING_WORLD, then runs one check and settles
    UF.PlumberPetFood(face)
    assert(UF.plumberFace == face and #ui.timers == 0, "defers timer until PLAYER_ENTERING_WORLD")
    UF:PLAYER_ENTERING_WORLD()
    assert(UF.plumberPetEntered == true and #ui.timers == 1, "PLAYER_ENTERING_WORLD marks in-world and queues one check")
    ui:flushTimers()
    assert(UF.plumberFood == nil and UF.plumberPetRetry == nil and #ui.timers == 0, "timer queue settles when Plumber never creates the button")

    -- 2. First call occurring AFTER world entry (e.g. happiness enabled mid-session) when SettingsReady is true
    UF.plumberFood, UF.plumberFace, UF.plumberPetRetry, UF.plumberPetEntered = nil, nil, nil, nil
    ns.SettingsReady = function() return true end
    UF.PlumberPetFood(face)
    assert(#ui.timers == 1, "late first call after world entry schedules one bounded check")
    ui:flushTimers()
    assert(UF.plumberFood == nil and UF.plumberPetRetry == nil and #ui.timers == 0, "late missing-button retry settles without looping")

    -- 3. Delayed button: adopted on the bounded retry after world entry and re-adopted on later Attach calls
    UF.PlumberPetFood(face)
    local btn = env.CreateFrame("Button", nil, home)
    btn.enabled = true
    btn.GetFeedPetSpellName = function() return "Feed Pet" end
    btn.Attach = function(self) self:SetParent(home) end
    ui:flushTimers()
    assert(UF.plumberFood == btn and btn:GetParent() == face and #ui.timers == 0, "button adopted once Plumber attaches")
    btn:Attach()
    assert(btn:GetParent() == face, "re-adopted after Plumber toggles and re-attaches")
    UF.plumberFood, UF.plumberFace, UF.plumberPetRetry, UF.plumberPetEntered = nil, nil, nil, nil
    env.C_AddOns.IsAddOnLoaded, env.PetFrameHappiness, ns.SettingsReady = prevLoaded, prevHome, prevReady
end
-- Two-Line Text: the name on a top line, the numbers under it; off, one line again
do
    local function Y(fs) for i = 1, #(fs.points or {}) do local y = select(5, fs:GetPoint(i)); if y and y ~= 0 then return y end end return 0 end
    assert(not player.btTwoLines and Y(player.Name) == 0, "off: one line")
    playerDb.twoLineText = true
    UF.Redraw(player)
    assert(player.btTwoLines, "two lines on a tall bar")
    assert(Y(player.Name) > 0 and Y(player.HealthText) < 0, "name above, numbers under")
    assert(player.btNameNextTo == nil, "the name has the whole top line")
    playerDb.twoLineText = nil
    UF.Redraw(player)
    assert(not player.btTwoLines and Y(player.Name) == 0, "off again: one line")
end
-- both lines centred: the name and the numbers share the Centre slot
do
    local function Y(fs) for i = 1, #(fs.points or {}) do local y = select(5, fs:GetPoint(i)); if y and y ~= 0 then return y end end return 0 end
    local function At(fs) return (fs:GetPoint(1)) end
    local saved = playerDb.barText
    playerDb.twoLineText = true
    playerDb.barText = { health = { left = {}, middle = { fullname = 1, percent = 2 }, right = {} } }
    UF.Redraw(player)
    assert(player.btTwoLines and At(player.Name) == "CENTER" and At(player.HealthTextMid) == "CENTER")
    assert(Y(player.Name) > 0 and Y(player.HealthTextMid) < 0, "name on top, its slot's numbers under it")
    assert(player.btSlots.health.middle.percent, "the numbers stay in the Centre")
    playerDb.twoLineText = nil
    UF.Redraw(player)
    assert(not player.btTwoLines and Y(player.Name) == 0)
    assert(not player.btSlots.health.middle.percent and player.btSlots.health.right.percent,
        "on one line the numbers move to a free side, off the name")
    assert(playerDb.barText.health.middle.percent, "the saved slots don't change")
    playerDb.barText = saved
    UF.Redraw(player)
end
-- Tint Health By Health with Class Colours: a player's class colour stands for the green;
-- NPCs and Class Colours off keep green at full; the nameplates' own Health mode (plain) stays green
do
    local saved = { env.C_CurveUtil, env.UnitHealthPercent, env.Enum.LuaCurveType }
    env.Enum.LuaCurveType = env.Enum.LuaCurveType or { Linear = 1, Step = 2 }
    env.C_CurveUtil = { CreateColorCurve = function()
        local c = { points = {} }
        function c:SetType(t) self.kind = t end
        function c:AddPoint(x, color) self.points[#self.points + 1] = { x, color } end
        return c
    end }
    env.UnitHealthPercent = function(unit, _, curve)
        local x, p = state[unit].health / 100, curve.points
        local r, g, b
        for i = 1, #p - 1 do
            if x >= p[i][1] and x <= p[i + 1][1] then
                local t = (x - p[i][1]) / (p[i + 1][1] - p[i][1])
                local a, z = { p[i][2]:GetRGB() }, { p[i + 1][2]:GetRGB() }
                r, g, b = a[1] + (z[1] - a[1]) * t, a[2] + (z[2] - a[2]) * t, a[3] + (z[3] - a[3]) * t
            end
        end
        return env.CreateColor(r, g, b, 1)
    end
    local function near(a, b) return math.abs(a - b) < 0.001 end
    local tint = { healthColor = "health" }
    local health = state.player.health
    state.player.health = 100
    local r, g, b = UF.HealthBarColor("player", true, tint)
    assert(near(r, 0.2) and near(g, 0.4) and near(b, 0.6), "full health: the class colour, not green")
    state.player.health = 50
    r, g, b = UF.HealthBarColor("player", true, tint)
    local Y = UF.HealthTint.YELLOW
    assert(near(r, Y[1]) and near(g, Y[2]) and near(b, Y[3]), "half health: still yellow")
    state.player.health = 100
    local green = ns.HEALTH_GREEN
    r, g, b = UF.HealthBarColor("player", false, tint)
    assert(near(r, green[1]) and near(g, green[2]), "Class Colours off: green at full")
    r, g, b = UF.HealthBarColor("player", true, tint, true)
    assert(near(r, green[1]) and near(g, green[2]), "the plates' own Health mode: green at full")
    state.target.health = 100
    r, g, b = UF.HealthBarColor("target", true, tint)
    assert(near(r, green[1]) and near(g, green[2]), "an NPC: green at full")
    -- Edit Mode samples follow
    r, g, b = UF.SampleHealthColor(tint, 1, 0.2, 0.4, 0.6, true)
    assert(near(r, 0.2) and near(b, 0.6))
    r, g, b = UF.SampleHealthColor(tint, 1, 0.2, 0.4, 0.6)
    assert(near(r, green[1]), "a sample without a class colour: green")
    -- the same colour again gets the same curve; a new one its own, and the first comes back unchanged
    local T = UF.HealthTint
    local g1, g2 = T.Gradient(0.2, 0.4, 0.6), T.Gradient(0.2, 0.4, 0.6)
    local g3 = T.Gradient(0.6, 0.4, 0.2)
    assert(g1 and g1 == g2 and g3 and g3 ~= g1 and T.Gradient(0.2, 0.4, 0.6) == g1, "a gradient per colour")
    assert(T.Gradient(0.2004, 0.4, 0.6) == g1, "colours equal to 3 places share a curve")
    local s1, s2 = T.Step(0.2, 0.4, 0.6), T.Step(0.2, 0.4, 0.6)
    assert(s1 and s1 == s2 and s1 ~= g1 and T.Step(0.6, 0.4, 0.2) ~= s1 and T.Step(0.2, 0.4, 0.6) == s1, "a step per colour")
    -- a secret class colour (a chained unit's): no curve, so the bar keeps that colour
    assert(T.Gradient("hidden", "hidden", "hidden") == nil and T.Step("hidden", "hidden", "hidden") == nil)
    state.player.health = health
    env.C_CurveUtil, env.UnitHealthPercent, env.Enum.LuaCurveType = saved[1], saved[2], saved[3]
end
-- a unit's power text after a corpse: the health ticks compare with this unit's own state, never the last one's
do
    local target = env.FlareUI_UnitFramesAPI:GetFrame("target")
    local t, dead, health = state.target, state.target.dead, state.target.health
    t.dead = nil
    UF.Redraw(target)
    assert(not target.wasDead and target.powerTextLive, "alive")
    t.dead, t.health = true, 0
    UF.Redraw(target)
    assert(target.wasDead and not target.powerTextLive, "a corpse targeted")
    t.dead, t.health = nil, 90
    UF.Redraw(target)
    t.dead, t.health = true, 0
    target.pendHealth = true
    UF.DrawPending(target)
    assert(not target.powerTextLive, "killed in one hit: its power text goes")
    t.dead, t.health = dead, health
    UF.Redraw(target)
end
-- Tint Health's curve ends in the palette's health colour: a new palette builds it again
do
    local util, types = env.C_CurveUtil, env.Enum.LuaCurveType
    env.Enum.LuaCurveType = { Linear = 0, Step = 1 }
    env.C_CurveUtil = { CreateColorCurve = function()
        local c = { points = {} }
        function c:SetType() end
        function c:AddPoint(x, v) self.points[#self.points + 1] = { x, v } end
        return c
    end }
    UF.HealthTint.gradient = nil
    local palette, custom = db.palette, db.customColors
    local first = UF.HealthTint.Gradient()
    db.palette, db.customColors = "custom", { health = { 0.1, 0.2, 0.9 } }
    UF.ApplyPalette()
    local curve = UF.HealthTint.Gradient()
    local r, g, b = curve.points[#curve.points][2]:GetRGB()
    assert(curve ~= first and math.abs(r - 0.1) < 0.01 and math.abs(b - 0.9) < 0.01, "ends in the new colour")
    db.palette, db.customColors = palette, custom
    UF.ApplyPalette()
    UF.HealthTint.gradient = nil
    env.C_CurveUtil, env.Enum.LuaCurveType = util, types
end
-- cast timers past a minute read minutes and seconds (a craft batch's whole timer)
do
    local rules = assert(castFormatter and castFormatter.rules, "the cast timer formatter was set up")
    assert(rules[1].threshold == 0 and rules[1].format == "%.1f", "under a minute: one decimal")
    local m = rules[2]
    assert(m and m.threshold == 60 and m.format == "%d:%02d" and m.components[1].div == 60 and m.components[2].mod == 60,
        "from a minute: m:ss")
end
-- Max Debuffs goes up to 16 (was 12)
-- (the pet keeps 16; player, target and focus allow three full rows, below)
assert(UF.AuraAmount({ debuffAmount = 16 }, true, "pet") == 16 and UF.AuraAmount({ debuffAmount = 40 }, true, "pet") == 16)
-- an unset Max Debuffs is its own default, not Max Buffs' number
assert(UF.AuraAmount({ buffAmount = 10 }, true, "pet") == UF.AuraAmountDefault("pet") and UF.AuraAmount({ buffAmount = 10 }, false, "pet") == 10)
-- Buffs per Row / Debuffs per Row on every unit frame with auras; Max Buffs / Max
-- Debuffs on player, target and focus go up to three full rows
do
    local function Row(frame, name)
        for _, setting in ipairs(settings[frame]) do if setting.name == name then return setting end end
    end
    local function Line(corner)
        local v = target.Auras[corner].container.lineSize
        return type(v) == "table" and v[1] or v
    end
    local saved = { targetDb.buffs, targetDb.debuffs, targetDb.width, targetDb.buffSize, targetDb.buffAmount }
    targetDb.buffs, targetDb.debuffs, targetDb.buffSize, targetDb.buffAmount = "TOP", "BOTTOMRIGHT", 20, 6
    UF:Refresh()
    local before = Line("TOP")
    local perRow = assert(Row(target, "Buffs per Row"), "Buffs per Row in the Auras section")
    assert(Row(target, "Debuffs per Row") and Row(player, "Buffs per Row") and Row(player, "Debuffs per Row"))
    -- the top: as many 20 px icons (2 px apart) as fit on the whole width less the insets
    local fit = math.floor((target:GetWidth() - 8 + 2) / 22)
    ns.ApplyLiveMax(perRow)   -- (as the dialog does when it builds the row)
    assert(UF.AuraRowFit("target", false) == fit and perRow.maxValue == fit and perRow.get() == fit, "top = fit: " .. fit)
    -- unset is the default: the line is what it was, and the top saves nothing
    perRow.set(nil, fit)
    assert(targetDb.buffPerRow == nil and Line("TOP") == before, "the top keeps today's look")
    -- a set number narrows the row to that many icons
    perRow.set(nil, 3)
    assert(targetDb.buffPerRow == 3 and Line("TOP") == 3 * 22 - 2, "three to a row: " .. tostring(Line("TOP")))
    -- Buffs per Row leaves the debuffs alone while Debuffs per Row is unset
    assert(UF.AuraPerRow(targetDb, true, 8) == 8 and Line("BOTTOMRIGHT") > 3 * 22, "debuffs keep their row")
    -- the top follows Buff Size and Width (read when the dialog builds the row)
    targetDb.buffSize = 30
    ns.ApplyLiveMax(perRow)
    assert(perRow.maxValue == math.floor((target:GetWidth() - 8 + 2) / 32), "a bigger icon, fewer fit")
    targetDb.buffSize, targetDb.width = 20, target:GetWidth() + 110
    UF:Refresh()
    ns.ApplyLiveMax(perRow)
    assert(perRow.maxValue == fit + 5, "a wider frame, more fit: " .. perRow.maxValue)
    -- a corner shares its edge: up to the frame's middle
    targetDb.buffs, targetDb.debuffs, targetDb.width = "TOPLEFT", "TOPRIGHT", saved[3]
    UF:Refresh()
    assert(UF.AuraRowFit("target", false) == math.floor((math.floor(target:GetWidth() / 2) - 8 + 2) / 22))
    -- the reset clears it
    perRow.set(nil, perRow.default, true)
    assert(targetDb.buffPerRow == nil)
    -- Max Buffs: three full rows on target (and player, focus), 16 on the pet
    targetDb.buffs, targetDb.debuffs = "TOP", "BOTTOMRIGHT"
    local maxBuffs = Row(target, "Max Buffs")
    ns.ApplyLiveMax(maxBuffs)
    assert(maxBuffs.maxValue == math.max(16, 3 * fit) and UF.AuraAmountMax("pet", false) == 16, "three rows: " .. maxBuffs.maxValue)
    assert(UF.AuraAmount({ buffAmount = 3 * fit }, false, "target") == 3 * fit)
    -- three rows of the per-row number, never below 16
    targetDb.buffPerRow = 4
    assert(UF.AuraAmountMax("target", false) == 16)
    targetDb.buffPerRow = nil
    -- an open dialog's row whose slider shows an old top is built again; the one being dragged is not
    do
        local function Widget(setting, shown, dragging)
            local w = { setting = setting, built = 0 }
            w.Slider = { Slider = { GetMinMaxValues = function() return 1, shown end, IsDraggingThumb = function() return dragging end } }
            function w:Setup() self.built = self.built + 1 end
            return w
        end
        local stale, held, current = Widget(perRow, 99), Widget(maxBuffs, 1, true), Widget(Row(target, "Debuffs per Row"), -1)
        ns.ApplyLiveMax(current.setting)
        current.Slider.Slider.GetMinMaxValues = function() return 1, current.setting.maxValue end
        local dialog = { Settings = { widgets = { stale, held, current } }, IsShown = function() return true end }
        local savedInternal = editMode.internal
        editMode.internal = { dialog = dialog }
        ns.RefreshLiveMax()
        editMode.internal = savedInternal
        assert(stale.built == 1 and held.built == 0 and current.built == 0, "only the stale row is rebuilt")
    end
    targetDb.buffs, targetDb.debuffs, targetDb.width, targetDb.buffSize, targetDb.buffAmount = saved[1], saved[2], saved[3], saved[4], saved[5]
    UF:Refresh()
end
-- a unit frames refresh (fonts, palette, Copy to All Frames) reaches the flag carriers too: their fonts
-- are the "flag" frame fonts, laid out by their own Refresh
do
    local savedFC, savedBoss = ns.FlagCarriers, ns.BossFrames
    local calls = {}
    ns.FlagCarriers = { initialized = true, Refresh = function() calls.flag = (calls.flag or 0) + 1 end }
    ns.BossFrames = { initialized = true, Refresh = function() calls.boss = (calls.boss or 0) + 1 end }
    UF:Refresh()
    assert(calls.boss == 1, "the boss frames refresh with the unit frames")
    assert(calls.flag == 1, "the flag carriers refresh with the unit frames")
    ns.FlagCarriers = { initialized = false, Refresh = function() error("not loaded: no refresh") end }
    UF:Refresh()
    ns.FlagCarriers, ns.BossFrames = savedFC, savedBoss
end
-- the shield over a full health bar: see-through, but strong enough to read (0.4 was too faint)
do
    local health = env.CreateFrame("StatusBar", nil, env.UIParent)
    local over = UF.CreateOverAbsorb(health)
    UF.PlaceOverAbsorb(over, health, 200, false, "x")
    local _, _, _, a = over.Bar:GetStatusBarColor()
    assert(a == UF.OVER_ABSORB_ALPHA and a == 0.6, "over-shield opacity: " .. tostring(a))
    local r = over.Bar:GetStatusBarColor()
    assert(r == UF.ABSORB_COLOR[1], "no colour given: the unit frames' shield colour")
    -- the Personal Resource Bar passes its own palette's shield colour
    UF.PlaceOverAbsorb(over, health, 200, false, "x", { 0.1, 0.2, 0.3 })
    local r2, g2, b2, a2 = over.Bar:GetStatusBarColor()
    assert(r2 == 0.1 and g2 == 0.2 and b2 == 0.3 and a2 == 0.6, "the frame's own shield colour")
    -- the absorbs' default is FlareUI Shield, a texture of its own: FlareUI Striped stays as it was for those who use it
    assert(UF.Kit.ABSORB_TEXTURE == "FlareUI Shield")
    local listed = {}
    for _, name in ipairs(UF.FLAREUI_BARS) do listed[name] = true end
    assert(listed["FlareUI Shield"] and listed["FlareUI Striped"])
end
-- Mirror Portrait (on by default): a portrait on the right is turned to face the bars; off, as the game draws it
do
    local target = env.FlareUI_UnitFramesAPI:GetFrame("target")
    local was, mirror, reaction = targetDb.portrait, targetDb.mirror, env.UnitReaction
    targetDb.portrait, targetDb.mirror = "3d", true
    env.UnitReaction = function() return 5 end
    UF.Redraw(target)
    assert(UF.LayoutMirrored(target) and target.Portrait.Tex:GetTexCoord() == 1, "on: turned")
    targetDb.mirrorPortrait = false
    UF.Redraw(target)
    assert(target.Portrait.Tex:GetTexCoord() == 0, "off: as the game draws it")
    -- an unfriendly unit is orange, between the hostile red and the neutral yellow
    local hr, hg = UF.Color("hostile")[1], UF.Color("hostile")[2]
    env.UnitReaction = function() return 3 end
    local r, g = UF.Kit.GetHealthColor("target", true)
    env.UnitReaction = function() return 2 end
    local r2, g2 = UF.Kit.GetHealthColor("target", true)
    assert(r2 == hr and g2 == hg and r > hr and g > hg and g < UF.Color("neutral")[2], "unfriendly: orange")
    targetDb.portrait, targetDb.mirror, targetDb.mirrorPortrait, env.UnitReaction = was, mirror, nil, reaction
    UF.Redraw(target)
end
-- Bar Edge Glow stays subtle: a faint line and glow at rest, a small bump on a health change
do
    local look = UF.CreateBarLook(env.CreateFrame("StatusBar"))
    assert(look.line:GetAlpha() == UF.LOOK.LINE_ALPHA and look.glow:GetAlpha() == UF.LOOK.GLOW_ALPHA)
    assert(UF.LOOK.GLOW_ALPHA < UF.LOOK.GLOW_PEAK and UF.LOOK.GLOW_PEAK <= 0.4 and UF.LOOK.LINE_ALPHA <= 0.25)
end
-- Incoming heals look the same on a bar that fills from the right: the plain texture, only the health's is mirrored
do
    local target = env.FlareUI_UnitFramesAPI:GetFrame("target")
    local mirror, texture = targetDb.mirror, targetDb.texture
    for _, name in ipairs({ "FlareUI Dark", "FlareUI Light" }) do
        targetDb.mirror, targetDb.texture = true, name
        UF.Redraw(target)
        assert(target.HealBar.reverseFill and target.Health:GetStatusBarTexture():GetTexture():find("Mirrored"), "health: mirrored")
        assert(target.HealBar:GetStatusBarTexture():GetTexture() == UF.Kit.GetBarTexture(name), "heals: the plain texture")
    end
    targetDb.mirror, targetDb.texture = mirror, texture
    UF.Redraw(target)
end
print("PASS: unit frame startup, resource events, combat deferral and cast changes")
