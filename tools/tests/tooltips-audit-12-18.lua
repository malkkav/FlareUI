-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Tooltips, the 12-18 audit fixes: secret names coloured, the world cursor check, the level line in every
-- language, vanilla level colours, aura buttons the game locks, Tooltip Scale on the other tooltips, the
-- comparison tooltips' colours after a restyle, Show Target kept live, the health bar's watcher and colours,
-- and an open tooltip closed when a fight starts. Loads the whole Tooltips module.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local tip = env.GameTooltip
local function noop() end
local secret = {}
env.issecretvalue = function(value) return value == secret end
env.canaccessvalue = function(value) return value ~= secret end
env.LEVEL, env.TOOLTIP_UNIT_LEVEL = "Level", "Level %s"
env.FACTION_ALLIANCE, env.FACTION_HORDE = "Alliance", "Horde"
env.PVP_ENABLED, env.UNIT_POPUP_RIGHT_CLICK = "PvP Enabled", "Right-click for frame settings"
local targetName = "Companion"
env.UnitName = function(unit) return unit == "targettarget" and targetName or "Frost" end
local classFile, className = "MAGE", "Mage"
env.UnitClass = function() return className, classFile end
env.UnitIsPlayer = function(unit) return unit == "target" end
env.UnitIsFriend = function() return not ui.hostile end
env.UnitReaction = function() return ui.hostile and 2 or 5 end
env.UnitExists = function(unit)
    if unit == "targettarget" then return not ui.noTarget end
    return unit == "target" or (unit == "mouseover" and not ui.mouseGone)
end
env.UnitIsUnit = function() return false end
env.UnitClassification = function() return "normal" end
local levels = { player = 43, target = 48 }
env.UnitLevel = function(unit) return levels[unit] or 48 end
env.UnitAffectingCombat = function() return ui.combat end
env.GetGuildInfo = function() return nil end
-- (a secret class still gives a colour: the client reads it)
env.C_ClassColor = { GetClassColor = function(class)
    if class == secret then return env.CreateColor(0.9, 0.1, 0.2, 1) end
    return env.CreateColor(0.4, 0.7, 1, 1)
end }

env.WorldFrame = env.CreateFrame("Frame", "WorldFrame", env.UIParent)
env.WorldFrame.IsMouseMotionFocus = function() return ui.world == true end
env.GameTooltipStatusBar = env.CreateFrame("StatusBar", "GameTooltipStatusBar", tip)
env.GameTooltipStatusBar:SetAttribute("guid", "Player-31")
env.GameTooltipDefaultContainer = env.CreateFrame("Frame", "GameTooltipDefaultContainer", env.UIParent)
env.ItemRefTooltip = env.CreateFrame("GameTooltip", "ItemRefTooltip", env.UIParent)
env.ShoppingTooltip1 = env.CreateFrame("GameTooltip", "ShoppingTooltip1", env.UIParent)
-- Tooltip Scale's other tooltips (scale only), and the settings panel's, which takes the UI's scale as it shows
for _, name in ipairs({ "QuickKeybindTooltip", "GameNoHeaderTooltip", "QueueStatusFrame" }) do
    env.CreateFrame("GameTooltip", name, env.UIParent)
end
env.CreateFrame("GameTooltip", "SettingsTooltip")
env.UIParent:SetScale(0.8)
env.SettingsTooltip:SetScript("OnShow", function(self) self:SetScale(env.UIParent:GetScale()) end)
for _, name in ipairs({ "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall" }) do env.CreateFont(name) end

local function nineSlice(widget)
    local slice = { Center = widget:CreateTexture() }
    function slice:SetCenterColor(...) self.centerColor = { ... } end
    function slice:SetBorderColor(...) self.borderColor = { ... } end
    widget.NineSlice = slice
end
nineSlice(tip)
nineSlice(env.ItemRefTooltip)
nineSlice(env.ShoppingTooltip1)
local Widget = getmetatable(tip)
function Widget:GetPadding() return unpack(self.padding or { 0, 0, 0, 0 }) end
function Widget:SetPadding(...) self.padding = { ... } end
function Widget:SetAnchorType(...) self.anchorType = { ... } end
function Widget:SetOwner(owner, anchor) self.owner, self.anchor = owner, anchor end
function Widget:IsTooltipType(kind) return self.tooltipType == kind end
function Widget:GetUnit() return self.unitName, self.unitToken end
function Widget:NumLines() return self.lineCount or 0 end
local function Line(i)
    local name = "GameTooltipTextLeft" .. i
    return env[name] or tip:CreateFontString(name)
end
-- GameTooltip's lines as the game keeps them: an added line is the next numbered one
function tip:AddLine(text, r, g, b)
    self.lineCount = (self.lineCount or 0) + 1
    local fs = Line(self.lineCount)
    fs:SetText(text)
    fs.textColor = r and { r, g, b } or nil
end
function tip:AddDoubleLine(left, right) self:AddLine(left .. right) end
local function unitLines(lines)
    lines = lines or { "Frost", "Level 48 Human", "Mage" }
    tip.lineCount = #lines
    for i, text in ipairs(lines) do
        Line(i):SetText(text)
        Line(i).textColor = nil
    end
end

local kinds = { Unit = 1, Item = 2, Spell = 3, UnitAura = 4, Object = 5 }
env.Enum = { TooltipDataType = kinds, TooltipDataLineType = { ItemLevel = 1, UnitThreat = 2 },
    ItemClass = { Armor = 4, Weapon = 2 } }
local itemInfoCalls = 0
env.C_Item = {
    GetItemInfo = function() itemInfoCalls = itemInfoCalls + 1 return "Cloth Cap", nil, 4 end,
    GetItemQualityByID = function() return 4 end,
    GetItemInfoInstant = function() return 128, nil, nil, nil, nil, 4 end,
    GetDetailedItemLevelInfo = function() return 42 end,
    GetItemQualityColor = function(q) return q == 4 and 0.8 or 0.2, 0.2, 1 end,
}
env.TooltipUtil = {
    GetDisplayedUnit = function(widget) return widget.unitName, widget.unitToken end,
    GetDisplayedItem = function() return "Cloth Cap", "|Hitem:128|h[Cloth Cap]|h" end,
}
local callbacks = {}
env.TooltipDataProcessor = {
    AllTypes = "all",
    AddTooltipPostCall = function(kind, callback) callbacks[kind] = callback end,
    AddLinePreCall = noop,
}
env.GameTooltip_SetDefaultAnchor = function(widget, parent)
    widget:SetOwner(parent, "ANCHOR_NONE")
    widget:ClearAllPoints()
    widget:SetPoint("BOTTOMRIGHT", env.GameTooltipDefaultContainer, "BOTTOMRIGHT")
end
env.SharedTooltip_SetBackdropStyle = noop
local onAddonLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback) onAddonLoaded[name] = callback end }
env.GetCVar, env.SetCVar = function() return "1" end, noop
env.LibStub = function() return { Fetch = function(_, _, value) return "Media/" .. value end } end

local db = {
    enabled = true, nameColor = "class", showTarget = true, borderByClass = true, borderByReaction = true,
    borderByQuality = true, healthBarPlace = "below", opacity = 0.55, scale = 1.25, mouseover = true, mouseoverSet = true,
    titleFont = { size = 14 }, contentFont = { size = 12 },
}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tooltips = db } }, PALETTE = { ground = { 0.15, 0.1, 0.06 } },
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    Tweaks = { ForcedCVars = function() return {} end },
    auraTipKind = {}, IsGamepadUI = function() return false end,
    BorderEdgeSize = function(_, size) return size end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFontObjectFace = noop, ApplyShadow = noop,
    -- (the server's difficulty for an enemy; nil where it can't be read)
    -- (as Core's: with a level handed over, the client's retail colour where the server's can't be read)
    LevelDifficultyColor = function(_, level) return ui.serverDifficulty or (level and env.CreateColor(1, 0.82, 0, 1)) end,
}
ui:load("Modules/Tooltips.lua", ns)
local tooltips = ns.Tooltips
tooltips:Init()

local unitFrame = env.CreateFrame("Frame", "PlayerFrame", env.UIParent)
unitFrame:SetAttribute("unit", "target")
local function buildUnit(lines)
    unitLines(lines)
    tip.unitName, tip.unitToken, tip.tooltipType = "Frost", "target", kinds.Unit
    tip:SetOwner(unitFrame, "ANCHOR_NONE")
    tip:Show()
    callbacks[kinds.Unit](tip)
end

-- L3: Name Colour = Class on a secret name (instances, restricted units): the line's colour, never its text
do
    buildUnit()
    assert(env.GameTooltipTextLeft1:GetText() == "Frost", "a readable name keeps its text")
    local c = env.GameTooltipTextLeft1.textColor
    assert(c and c[1] == 0.4 and c[2] == 0.7 and c[3] == 1, "a readable name in the class colour")
    unitLines()
    local getText = env.GameTooltipTextLeft1.GetText
    env.GameTooltipTextLeft1.GetText = function() return secret end
    tip.unitName = secret
    callbacks[kinds.Unit](tip)
    c = env.GameTooltipTextLeft1.textColor
    assert(c and c[1] == 0.4 and c[3] == 1, "a secret name gets the class colour too (it was left white)")
    -- the class secret as well: the client's colour for it
    classFile = secret
    unitLines()
    callbacks[kinds.Unit](tip)
    c = env.GameTooltipTextLeft1.textColor
    assert(c and c[1] == 0.9 and c[2] == 0.1, "a secret class: the colour the client gives")
    classFile = "MAGE"
    env.GameTooltipTextLeft1.GetText = getText
    tip.unitName = "Frost"
end

-- L4: the level line from the client's own "Level %s", so ruRU's "48-го уровня" is found and coloured,
-- and the class goes onto it
do
    env.LEVEL, env.TOOLTIP_UNIT_LEVEL = "Уровень", "%s-го уровня"
    tooltips.levelPatterns, tooltips.levelPrefix = nil, nil
    className = "Маг"
    buildUnit({ "Frost", "48-го уровня Человек", "Маг" })
    local level = env.GameTooltipTextLeft2:GetText()
    assert(level:find("48-го уровня|r", 1, true) and level:find("Человек Маг", 1, true), level)
    assert(env.GameTooltipTextLeft3:GetText() == "", "the class line goes")
    -- a client without the format string: the old "Level N" match
    env.LEVEL, env.TOOLTIP_UNIT_LEVEL = "Level", nil
    tooltips.levelPatterns, tooltips.levelPrefix = nil, nil
    className = "Mage"
    buildUnit({ "Frost", "Mage", "Level 48 Human" })
    assert(env.GameTooltipTextLeft3:GetText():find("Human Mage", 1, true), "the fallback")
    assert(env.GameTooltipTextLeft2:GetText() == "", "a class line above the level line goes too")
    env.TOOLTIP_UNIT_LEVEL = "Level %s"
    tooltips.levelPatterns, tooltips.levelPrefix = nil, nil
end

-- T5: vanilla's level colour bands (yellow only 2 levels down; green down to the grey level)
do
    local Q = env.QuestDifficultyColors
    env.QuestDifficultyColors = nil
    levels.player = 30
    local function key(level)
        local c = tooltips.LevelColor(level)
        for name, value in pairs({ impossible = 0.1, verydifficult = 0.5, difficult = 0.82, standard = 0.75, trivial = 0.5 }) do
            if c.g == value and (name ~= "trivial" or c.r == 0.5) and (name ~= "verydifficult" or c.r == 1) then return name end
        end
    end
    assert(tooltips.GreyLevel(30) == 22 and tooltips.GreyLevel(50) == 39 and tooltips.GreyLevel(60) == 51 and tooltips.GreyLevel(5) == 0)
    assert(key(28) == "difficult", "2 below: yellow")
    assert(key(27) == "standard", "3 below: green (retail's band kept it yellow)")
    assert(key(23) == "standard", "above the grey level: green")
    assert(key(22) == "trivial", "the grey level: grey")
    assert(key(33) == "verydifficult" and key(35) == "impossible")
    -- an enemy whose server difficulty can't be read: these bands, not the client's
    ui.hostile, ui.serverDifficulty = true, nil
    levels.target = 27
    buildUnit({ "Frost", "Level 27 Human" })
    assert(env.GameTooltipTextLeft2:GetText():find("^|cff3fbf3fLevel 27|r"), env.GameTooltipTextLeft2:GetText())
    ui.serverDifficulty = env.CreateColor(1, 0, 0, 1)
    buildUnit({ "Frost", "Level 27 Human" })
    assert(env.GameTooltipTextLeft2:GetText():find("^|cffff0000Level 27|r"), "the server's difficulty first")
    ui.hostile, ui.serverDifficulty = nil, nil
    levels.player, levels.target = 43, 48
    env.QuestDifficultyColors = Q
end

-- T4: Show Target stays live: the unit's new target replaces the line while the tooltip stays open
do
    targetName = "Companion"
    buildUnit()
    local index = tip:NumLines()
    assert(Line(index):GetText():find("Companion", 1, true), "the target line")
    assert(tooltips.targetWatch:IsShown(), "watched while open")
    targetName = "Grunt"
    tooltips.targetWatch:RunScript("OnUpdate", 0.1)
    assert(Line(index):GetText():find("Companion", 1, true), "not before 0.2 s")
    tooltips.targetWatch:RunScript("OnUpdate", 0.15)
    assert(Line(index):GetText():find("Grunt", 1, true), "the new target")
    ui.noTarget = true
    tooltips.targetWatch:RunScript("OnUpdate", 0.25)
    assert(Line(index):GetText() == "", "no target: the line empties")
    -- still no target: the tooltip is not laid out again every 0.2 s
    local shows, show = 0, tip.Show
    tip.Show = function(...) shows = shows + 1 return show(...) end
    tooltips.targetWatch:RunScript("OnUpdate", 0.25)
    tooltips.targetWatch:RunScript("OnUpdate", 0.25)
    tip.Show = nil
    assert(shows == 0 and tooltips.targetWatch:IsShown(), "an empty line is left alone, and still watched")
    ui.noTarget = nil
    tooltips.targetWatch:RunScript("OnUpdate", 0.25)
    assert(Line(index):GetText():find("Grunt", 1, true), "and fills again")
    -- the tooltip turned into something else: the line is left alone, the watch stops
    tip.tooltipType = kinds.Item
    Line(index):SetText("Sell Price")
    targetName = "Companion"
    tooltips.targetWatch:RunScript("OnUpdate", 0.25)
    assert(Line(index):GetText() == "Sell Price" and not tooltips.targetWatch:IsShown(), "only its own line")
    -- Show Target off: no watch at all
    db.showTarget = false
    buildUnit()
    assert(not tooltips.targetWatch:IsShown(), "off: nothing runs")
    db.showTarget = true
    tip:Hide()
    assert(not tooltips.targetWatch:IsShown(), "closed: stopped")
end

-- L2 + L5: a world tooltip at the cursor; the cursor event only while that is so, checked once a frame,
-- and never closing a unit still under the mouse
do
    ui.world = true
    local asks, under = 0, nil
    env.C_TooltipInfo = { GetWorldCursor = function() asks = asks + 1 return under end }
    tip:Hide()
    assert(not tooltips.worldWatch:IsEventRegistered("WORLD_CURSOR_TOOLTIP_UPDATE"), "no world tooltip: no event")
    env.GameTooltip_SetDefaultAnchor(tip, env.WorldFrame)
    tip:Show()
    assert(tooltips.worldWatch:IsEventRegistered("WORLD_CURSOR_TOOLTIP_UPDATE"), "at the cursor: the event")
    for _ = 1, 5 do tooltips.worldWatch:RunScript("OnEvent", "WORLD_CURSOR_TOOLTIP_UPDATE") end
    ui:flushTimers()
    assert(tip:IsShown() and asks == 0, "a unit still under the mouse keeps its tooltip")
    ui.mouseGone = true
    under = { type = 5 }
    for _ = 1, 5 do tooltips.worldWatch:RunScript("OnEvent", "WORLD_CURSOR_TOOLTIP_UPDATE") end
    ui:flushTimers()
    assert(asks == 1 and tip:IsShown(), "five events in a frame: one check")
    env.C_TooltipInfo.GetWorldCursor = function() error("refused") end
    tooltips.worldWatch:RunScript("OnEvent", "WORLD_CURSOR_TOOLTIP_UPDATE")
    ui:flushTimers()
    assert(tip:IsShown(), "a refused check closes nothing")
    env.C_TooltipInfo.GetWorldCursor = function() return nil end
    tooltips.worldWatch:RunScript("OnEvent", "WORLD_CURSOR_TOOLTIP_UPDATE")
    ui:flushTimers()
    assert(not tip:IsShown(), "nothing under the mouse: closed")
    assert(not tooltips.worldWatch:IsEventRegistered("WORLD_CURSOR_TOOLTIP_UPDATE"), "and the event goes")
    ui.world, ui.mouseGone = nil, nil
end

-- L6: a button the game has locked is skipped (not the end of the pass) and tried again later
do
    local function AuraButton(locked)
        local b = env.CreateFrame("Button", nil, unitFrame)
        b.point = { "ANCHOR_BOTTOMLEFT", 0, 0 }
        b.locked = locked
        function b:CanBeAccessedInContext() return not self.locked end
        function b:GetTooltipAnchorPoint() return unpack(self.point) end
        function b:SetTooltipAnchorPoint(p, x, y)
            assert(not self.locked, "a locked button is never called")
            self.point = { p, x or 0, y or 0 }
        end
        return b
    end
    local locked, open1, open2 = AuraButton(true), AuraButton(false), AuraButton(false)
    ns.auraTipKind[locked], ns.auraTipKind[open1], ns.auraTipKind[open2] = "solo", "solo", "solo"
    tooltips.ApplyAuraButtons()
    assert(open1.point[1] == "ANCHOR_CURSOR_RIGHT" and open2.point[1] == "ANCHOR_CURSOR_RIGHT", "every open button set")
    assert(tooltips.auraRetry, "the locked one waits")
    locked.locked = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(locked.point[1] == "ANCHOR_CURSOR_RIGHT" and not tooltips.auraRetry, "set after the fight")
    -- a loading screen sets them all again
    db.mouseover = false
    ui:emit("PLAYER_ENTERING_WORLD")
    assert(open1.point[1] == "ANCHOR_BOTTOMLEFT", "after a loading screen")
    db.mouseover = true
    ns.auraTipKind[locked], ns.auraTipKind[open1], ns.auraTipKind[open2] = nil, nil, nil
end

-- L8: Tooltip Scale on the other tooltips the game has
do
    assert(env.QuickKeybindTooltip:GetScale() == 1.25 and env.GameNoHeaderTooltip:GetScale() == 1.25
        and env.QueueStatusFrame:GetScale() == 1.25, "the other tooltips")
    env.SettingsTooltip:Hide()
    env.SettingsTooltip:Show()
    assert(math.abs(env.SettingsTooltip:GetScale() - 0.8 * 1.25) < 1e-9, "the settings tooltip, after its own scale")
    env.CreateFrame("GameTooltip", "EncounterJournalTooltip", env.UIParent)
    onAddonLoaded.Blizzard_EncounterJournal()
    assert(env.EncounterJournalTooltip:GetScale() == 1.25, "the journal's, once it loads")
    db.scale = 1
    tooltips:Refresh()
    assert(env.QuickKeybindTooltip:GetScale() == 1 and env.EncounterJournalTooltip:GetScale() == 1, "a change reaches them")
    db.scale = 1.25
end

-- T3: after Blizzard restyles a tooltip players read, FlareUI's colours go back on (comparison tooltips too);
-- a shown item keeps its quality border; an embedded tooltip is left alone
do
    local shop = env.ShoppingTooltip1
    shop.tooltipType = kinds.Item
    shop:Show()
    callbacks[kinds.Item](shop, { id = 128, lines = {} })
    assert(shop.NineSlice.borderColor[1] == 0.8 * 0.85, "the quality border")
    shop.NineSlice.borderColor, shop.NineSlice.centerColor = nil, nil
    env.SharedTooltip_SetBackdropStyle(shop, { layoutType = "Azerite" })
    assert(shop.NineSlice.centerColor and shop.NineSlice.borderColor[1] == 0.8 * 0.85, "colours back, quality kept")
    shop.NineSlice.centerColor = nil
    shop.IsEmbedded = true
    env.SharedTooltip_SetBackdropStyle(shop)
    assert(not shop.NineSlice.centerColor, "an embedded tooltip: untouched")
    shop.IsEmbedded = nil
    -- L10: the quality alone is asked, not the full item info
    assert(itemInfoCalls == 0, "no full item info for the border")
end

-- L9 + T8 + T6 + T11: the health bar's watcher
do
    local watch = tooltips.healthWatch
    local bar = tooltips.healthOverlay
    local blizz = env.GameTooltipStatusBar
    local hp = 0.6
    env.UnitPercentHealthFromGUID = function() return hp end
    -- an item tooltip: one tick, then it sleeps
    blizz:SetAttribute("guid", nil)
    tip.tooltipType = kinds.Item
    tip:Hide(); tip:Show()
    assert(watch:IsShown(), "woken as a tooltip shows")
    watch:RunScript("OnUpdate", 0.1)
    assert(not watch:IsShown(), "no unit: no more ticks")
    -- a unit wakes it
    blizz:SetAttribute("guid", "Player-31")
    buildUnit()
    assert(watch:IsShown(), "a unit tooltip wakes it")
    watch:RunScript("OnUpdate", 0.1)
    assert(bar:IsShown() and bar:GetValue() == 0.6)
    -- an unchanged colour is not written again
    local writes, setColor = 0, bar.SetStatusBarColor
    bar.SetStatusBarColor = function(self, ...) writes = writes + 1 return setColor(self, ...) end
    watch:RunScript("OnUpdate", 0.1)
    assert(writes == 0, "same health: no colour write")
    hp = 0.3
    watch:RunScript("OnUpdate", 0.1)
    assert(writes == 1 and select(2, bar:GetStatusBarColor()) == 0.6, "a new shade is written")
    bar.SetStatusBarColor = setColor
    -- a secret health: the client's colour through the curve
    local curveAsked
    env.C_CurveUtil = { CreateColorCurve = function()
        return { points = {}, AddPoint = function(self, x, color) self.points[#self.points + 1] = { x, color } end }
    end }
    env.UnitTokenFromGUID = function() return "mouseover" end
    env.UnitHealthPercent = function(unit, _, curve)
        curveAsked = unit == "mouseover" and curve and #curve.points == 3
        return env.CreateColor(1, 0.25, 0, 1)
    end
    hp = secret
    watch:RunScript("OnUpdate", 0.1)
    local r, g = bar:GetStatusBarColor()
    assert(curveAsked and r == 1 and g == 0.25, "a secret health is coloured by the client, not left green")
    env.UnitHealthPercent = nil
    tooltips.healthCurve = nil
    watch:RunScript("OnUpdate", 0.1)
    r, g = bar:GetStatusBarColor()
    assert(r == 0 and g == 1, "without the curve: green, as before")
    env.UnitTokenFromGUID = nil
    hp = 0.6
    -- from a unit straight onto an object: Blizzard's bar goes there too
    blizz:Show()
    tip.tooltipType = kinds.Object
    tooltips.OnTooltipSetObject(tip, {})
    assert(not blizz:IsShown(), "no second bar under an object")
end

-- T9: a tooltip already open when a fight starts closes if its kind is Hide in Combat; letting Shift go closes
-- one only Shift was showing
do
    db.visibility = { frameUnits = "combat" }
    buildUnit()
    assert(tip:IsShown())
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(not tip:IsShown(), "closed as the fight starts")
    ui.combat = false
    db.visibility = { frameUnits = "always" }
    buildUnit()
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(tip:IsShown(), "a kind that always shows stays")
    ui.combat = false
    db.visibility = { frameUnits = "never" }
    ui.shift = true
    buildUnit()
    assert(tip:IsShown(), "Shift held: shown")
    ui.shift = false
    tooltips.OnShiftChanged("LSHIFT", 0)
    assert(not tip:IsShown(), "Shift let go: closed")
    -- another tooltip after it (reused without closing) is not judged as the unit was
    db.visibility = { frameUnits = "combat" }
    buildUnit()
    tip:RunScript("OnTooltipCleared")
    tip.tooltipType = kinds.Item
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(tip:IsShown(), "an item that followed the unit stays")
    ui.combat = false
    db.visibility = nil
end

-- Comparison tooltips with Tooltip Scale: the side is picked in screen pixels
do
    local function Box(left, width, scale, kind)
        local b = { left = left, width = width, scale = scale, points = {} }
        function b:GetLeft() return self.left end
        function b:GetRight() return self.left + self.width end
        function b:GetWidth() return self.width end
        function b:GetEffectiveScale() return self.scale end
        function b:IsForbidden() return false end
        function b:GetAnchorType() return kind end
        function b:ClearAllPoints() self.points = {} end
        function b:SetPoint(...) self.points[#self.points + 1] = { ... } end
        return b
    end
    env.GetScreenWidth = function() return 1000 end
    env.UIParent:SetScale(1)
    local function Place(left, scale, kind, two)
        local t = Box(left / scale, 200 / scale, scale, kind)
        local base = t.left
        t.slides = {}
        function t:SetAnchorType(_, x) self.slides[#self.slides + 1] = x self.left = base + x end
        t.shoppingTooltips = { Box(0, 250 / scale, scale), Box(0, 250 / scale, scale) }
        tooltips.PlaceComparison({ tooltip = t, anchorFrame = t }, true, two or false)
        return t, t.shoppingTooltips[1], t.shoppingTooltips[2]
    end
    -- the tooltip ends at 760 of 1000: 240 left for a 250 wide comparison
    local t, first, second = Place(560, 1.2, "ANCHOR_RIGHT")
    assert(first.points[2][1] == "RIGHT" and first.points[2][2] == t and first.points[2][3] == "LEFT", "no room on the right: left")
    assert(#t.slides == 0, "the tooltip stays")
    t, first = Place(300, 1.2, "ANCHOR_RIGHT")
    assert(first.points[2][1] == "LEFT" and first.points[2][3] == "RIGHT", "room on the right: right")
    t, first, second = Place(100, 1.2, "ANCHOR_RIGHT", true)
    assert(second.points[2][1] == "LEFT" and first.points[1][1] == "TOPLEFT" and first.points[1][2] == second, "two, on the right")
    -- no room for two on either side: the tooltip moves over by what is missing, in its own units
    t, first, second = Place(400, 1.2, "ANCHOR_RIGHT", true)
    assert(first.points[2][1] == "RIGHT" or #t.slides == 2)
    local room = first.points[2] and t.left * 1.2 or 1000 - (t.left + t.width) * 1.2
    assert(math.abs(room - 500) < 0.01, "just enough room")
    t, first = Place(560, 1, "ANCHOR_RIGHT")
    assert(#first.points == 0, "at the UI's scale Blizzard's placement stands")
    local hidden = Box(100, 200, 1.2, "ANCHOR_RIGHT")
    hidden.GetLeft = function() return secret end
    hidden.shoppingTooltips = { Box(0, 250, 1.2), Box(0, 250, 1.2) }
    env.GetCursorPosition = function() return secret end
    tooltips.PlaceComparison({ tooltip = hidden, anchorFrame = hidden }, true, false)
    assert(#hidden.shoppingTooltips[1].points == 0, "nothing known at all: left alone")
    -- no opener to go by: the pointer
    env.GetCursorPosition = function() return 900, 10 end
    tooltips.PlaceComparison({ tooltip = hidden, anchorFrame = hidden }, true, false)
    assert(hidden.shoppingTooltips[1].points[2][1] == "RIGHT", "the pointer near the right edge: left")

    -- the place is secret (the tooltip showed a secret earlier): the side comes from what it opened from
    local function Side(kind, owner)
        hidden.GetAnchorType = function() return kind end
        hidden.GetOwner = function() return owner end
        for _, shop in ipairs(hidden.shoppingTooltips) do shop.points = {} end
        tooltips.PlaceComparison({ tooltip = hidden, anchorFrame = hidden }, true, false)
        local p = hidden.shoppingTooltips[1].points[2]
        return p and p[1] == "RIGHT" and "left" or p and "right" or nil
    end
    local farRow, nearRow = Box(700, 200, 1), Box(100, 200, 1)
    assert(Side("ANCHOR_RIGHT", farRow) == "left", "auction row near the right edge: left")
    assert(Side("ANCHOR_RIGHT", nearRow) == "right", "room on the right: right")
    assert(Side(secret, farRow) == "left", "the anchor's kind secret too")
    -- a wide row left of the middle: the tooltip on its right end leaves more room on the left
    assert(Side("ANCHOR_RIGHT", Box(100, 500, 1)) == "left", "a wide row: by the tooltip's place, not the row's")
    assert(Side("ANCHOR_LEFT", Box(500, 400, 1)) == "right", "opened on the left: the same the other way")
    local farHidden = Box(700, 200, 1)
    farHidden.GetLeft = function() return secret end
    env.GetCursorPosition = function() return 900, 10 end
    assert(Side("ANCHOR_RIGHT", farHidden) == "left", "its opener's place secret too: the pointer")
    -- a scale the game hides is no error and no reason to stop
    hidden.GetEffectiveScale = function() return secret end
    assert(Side("ANCHOR_RIGHT", farRow) == "left", "the scale secret")
    hidden.GetEffectiveScale = function() return 1.2 end
    env.GetCursorPosition = function() return 900, 10 end
    assert(Side("ANCHOR_CURSOR_RIGHT", nearRow) == "left", "at the pointer")
    env.GameTooltipDefaultContainer = Box(800, 100, 1)
    tooltips.defaultOwner = nearRow
    assert(Side("ANCHOR_NONE", nearRow) == "left", "in the HUD Tooltip box's corner")
    tooltips.defaultOwner = nil
    env.GameTooltipDefaultContainer = nil
    -- only the comparison's own width is secret: the same way
    hidden.GetLeft = function(self) return self.left end
    hidden.shoppingTooltips[1].GetWidth = function() return secret end
    assert(Side("ANCHOR_RIGHT", farRow) == "left", "the comparison's width secret")
end

-- the comparison is placed again a frame later, when the tooltip has its last lines and its real width
do
    local TIP, calls, waits = tooltips, 0, {}
    local place, after = TIP.PlaceComparison, env.C_Timer.After
    TIP.PlaceComparison = function(_, first, second) calls = calls + 1 assert(first == true and second == false) end
    env.C_Timer.After = function(_, run) waits[#waits + 1] = run end
    local shown = true
    local manager = { tooltip = { IsForbidden = function() return false end, IsShown = function() return shown end } }
    TIP.OnComparison(manager, true, false)
    TIP.OnComparison(manager, true, false)
    assert(calls == 2 and #waits == 1, "at once, and one look later")
    waits[1]()
    assert(calls == 3, "placed again")
    TIP.OnComparison(manager, true, false)
    shown = false
    waits[2]()
    assert(calls == 4, "a tooltip closed meanwhile is left alone")
    TIP.PlaceComparison, env.C_Timer.After = place, after
end

-- an open tooltip is filled again every 0.2 seconds with sizes that aren't right yet: the side found a frame later holds
do
    local now, kind, owner = 100, "ANCHOR_RIGHT", {}
    local time, width, scale = env.GetTime, env.GetScreenWidth, env.UIParent:GetEffectiveScale()
    env.GetTime, env.GetScreenWidth = function() return now end, function() return 1000 end
    env.UIParent:SetScale(1)
    local function Box(left, w)
        local b = { left = left, width = w, points = {}, slides = {} }
        function b:IsForbidden() return false end
        function b:GetLeft() return self.left end
        function b:GetRight() return self.left + self.width end
        function b:GetWidth() return self.width end
        function b:GetEffectiveScale() return 1.25 end
        function b:GetAnchorType() return kind end
        function b:GetOwner() return owner end
        function b:SetAnchorType(_, x) self.slides[#self.slides + 1] = x self.left = self.base + x end
        function b:ClearAllPoints() self.points = {} end
        function b:SetPoint(...) self.points[#self.points + 1] = { ... } end
        return b
    end
    local tip = Box(448, 160)
    tip.base = 448
    tip.shoppingTooltips = { Box(0, 200), Box(0, 200) }
    local manager = { tooltip = tip, anchorFrame = tip }
    local function Side() return tip.shoppingTooltips[1].points[2][1] == "RIGHT" and "left" or "right" end
    tooltips.PlaceComparison(manager, true, false, true)
    assert(Side() == "left", "no room on the right")
    tip.width = 40   -- (just filled again: not its real size yet)
    now = now + 0.2
    tooltips.PlaceComparison(manager, true, false)
    assert(Side() == "left" and #tip.slides == 0, "the refresh keeps the side")
    owner = {}
    tooltips.PlaceComparison(manager, true, false)
    assert(Side() == "right", "another item: worked out afresh")
    -- a tooltip moved over to make room keeps its move through a refresh, however often
    owner, tip.width, tip.base, tip.left = {}, 400, 200, 200
    tip.shoppingTooltips[1].width = 260
    tooltips.PlaceComparison(manager, true, false)
    local moved = tip.left
    assert(moved ~= 200, "moved over")
    tooltips.PlaceComparison(manager, true, false, true)
    for _ = 1, 3 do
        now, tip.left, tip.width = now + 0.2, 200, 40
        tooltips.PlaceComparison(manager, true, false)
        assert(math.abs(tip.left - moved) < 0.01, "at once in its place")
        tip.width = 400
        tooltips.PlaceComparison(manager, true, false, true)
    end
    env.GetTime, env.GetScreenWidth = time, width
    env.UIParent:SetScale(scale)
    tooltips.comparedSide = nil
end

-- the border's pieces on whole pixels, set once per tooltip
do
    local TIP, sets = tooltips, 0
    local piece = { SetSnapToPixelGrid = function(self, on) self.snap = on; sets = sets + 1 end,
        SetTexelSnappingBias = function(self, bias) self.bias = bias end }
    local shown = { NineSlice = { GetRegions = function() return piece, {} end } }
    TIP.SharpenBorder(shown)
    TIP.SharpenBorder(shown)
    assert(piece.snap == true and piece.bias == 1 and sets == 1)
end

print("PASS: tooltips 12-18 audit fixes")
