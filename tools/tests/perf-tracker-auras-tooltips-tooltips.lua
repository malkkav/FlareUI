-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Tooltips: a unit tooltip build makes no new colour table per class colour asked (2-3 per build). One
-- table per class while its colour stays the same; a changed colour gets a fresh table with the new values.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local tip = env.GameTooltip
local function noop() end
local secret = {}
env.issecretvalue = function(value) return value == secret end
env.canaccessvalue = function(value) return value ~= secret end
env.LEVEL, env.FACTION_ALLIANCE, env.FACTION_HORDE = "Level", "Alliance", "Horde"
env.PVP_ENABLED, env.UNIT_POPUP_RIGHT_CLICK = "PvP Enabled", "Right-click for frame settings"
env.UnitName = function(unit) return unit == "targettarget" and "Companion" or "Frost" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitIsPlayer = function(unit) return unit == "target" end
env.UnitIsFriend = function() return not ui.hostile end
env.UnitReaction = function() return ui.hostile and 2 or 5 end
env.UnitExists = function(unit) return unit == "target" or unit == "targettarget" or unit == "mouseover" end
env.UnitIsUnit = function(unit, target) return ui.targetPlayer and unit == "targettarget" and target == "player" end
env.UnitClassification = function(unit) return unit == "mouseover" and "elite" or "normal" end
env.UnitLevel = function(unit) return unit == "mouseover" and -1 or unit == "player" and 43 or 48 end
env.UnitFactionGroup = function() return "Alliance" end
env.UnitAffectingCombat = function() return ui.combatReadable == false and secret or ui.combat end
env.GetGuildInfo = function() return "Dawnwatch", "Officer" end
env.C_ClassColor = { GetClassColor = function() return env.CreateColor(0.4, 0.7, 1, 1) end }

local HP = 0.6
env.UnitPercentHealthFromGUID = function(guid) assert(guid == "Player-31"); return HP end
env.WorldFrame = env.CreateFrame("Frame", "WorldFrame", env.UIParent)
env.WorldFrame.IsMouseMotionFocus = function() return ui.world == true end
env.GameTooltipStatusBar = env.CreateFrame("StatusBar", "GameTooltipStatusBar", tip)
env.GameTooltipStatusBar:SetAttribute("guid", "Player-31")
env.GameTooltipDefaultContainer = env.CreateFrame("Frame", "GameTooltipDefaultContainer", env.UIParent)
env.ItemRefTooltip = env.CreateFrame("GameTooltip", "ItemRefTooltip", env.UIParent)
for _, name in ipairs({ "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall" }) do env.CreateFont(name) end

local function nineSlice(widget)
    local slice = { Center = widget:CreateTexture() }
    function slice:SetCenterColor(...) self.centerColor = { ... } end
    function slice:SetBorderColor(...) self.borderColor = { ... } end
    widget.NineSlice = slice
end
nineSlice(tip)
nineSlice(env.ItemRefTooltip)
local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local widget = createFrame(kind, name, parent, template)
    if template == "TooltipBackdropTemplate" then nineSlice(widget) end
    return widget
end
local Widget = getmetatable(tip)
function Widget:GetPadding() return unpack(self.padding or { 0, 0, 0, 0 }) end
function Widget:SetPadding(...) self.padding = { ... } end
function Widget:SetAnchorType(...) self.anchorType = { ... } end
function Widget:SetOwner(owner, anchor, x, y) self.owner, self.anchor, self.anchorX, self.anchorY = owner, anchor, x, y end
function Widget:IsTooltipType(kind) return self.tooltipType == kind end
function Widget:GetUnit() return self.unitName, self.unitToken end
function Widget:NumLines() return self.lineCount or 0 end
function Widget:AddDoubleLine(left, right) self:AddLine(left .. right) end
local function defaultUnitLines()
    tip.lineCount = 7
    for i, text in ipairs({ "Frost", "<Dawnwatch>", "Level 48 Human", "Mage", "Alliance", "PvP Enabled", "Right-click for frame settings" }) do
        local name = "GameTooltipTextLeft" .. i
        local font = env[name] or tip:CreateFontString(name)
        font:SetText(text)
    end
    tip.lines = {}
end
env.TooltipUtil = {
    GetDisplayedUnit = function(widget) return widget.unitName, widget.unitToken end,
    GetDisplayedItem = function() return "Cloth Cap", "|Hitem:128|h[Cloth Cap]|h" end,
}
local kinds = { Unit = 1, Item = 2, Spell = 3, UnitAura = 4 }
env.Enum = { TooltipDataType = kinds, TooltipDataLineType = { ItemLevel = 1, UnitThreat = 2 },
    ItemClass = { Armor = 4, Weapon = 2 } }
env.C_Item = {
    GetItemInfo = function() return "Cloth Cap", nil, 4 end,
    GetItemInfoInstant = function() return 128, nil, nil, nil, nil, 4 end,
    GetDetailedItemLevelInfo = function() return 42 end,
    GetItemQualityColor = function(q) return q == 4 and 0.8 or 0.2, 0.2, 1 end,
}
local callbacks, lineCalls = {}, {}
env.TooltipDataProcessor = {
    AllTypes = "all",
    AddTooltipPostCall = function(kind, callback) callbacks[kind] = callback end,
    AddLinePreCall = function(kind, callback) lineCalls[kind] = callback end,
}
-- (as Blizzard's: the owner, then a point on the HUD Tooltip box)
env.GameTooltip_SetDefaultAnchor = function(widget, parent)
    widget:SetOwner(parent, "ANCHOR_NONE")
    widget:ClearAllPoints()
    widget:SetPoint("BOTTOMRIGHT", env.GameTooltipDefaultContainer, "BOTTOMRIGHT")
end
env.SharedTooltip_SetBackdropStyle = noop
local onAddonLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback) onAddonLoaded[name] = callback end }
local compare = "1"
env.GetCVar = function(name) assert(name == "alwaysCompareItems"); return compare end
env.SetCVar = function(name, value) assert(name == "alwaysCompareItems"); compare = tostring(value) end
env.LibStub = function(name)
    assert(name == "LibSharedMedia-3.0")
    return { Fetch = function(_, _, value) return "Media/" .. value end }
end
local db = {
    enabled = true, nameColor = "class", showGuildRank = true, showPvP = false, showThreat = false, showTarget = true,
    hideFaction = true, borderByClass = true, borderByReaction = true, borderByQuality = true, healthBarPlace = "inside",
    itemLevel = true, showItemID = true, showSpellID = true, compareShift = true,
    titleFont = { face = "Test", size = 17 }, contentFont = { size = 13, flags = "OUTLINE" }, opacity = 0.55, scale = 1.2,
    anchor = "cursorOffset", anchorFrames = "blizzard", anchorAuras = "cursorOffset", cursorX = 6, cursorY = -4,
}
local forced = {}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tooltips = db } }, PALETTE = { ground = { 0.15, 0.1, 0.06 } },
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    Tweaks = { ForcedCVars = function(key) assert(key == "compare"); return forced end },
    auraTipKind = {}, IsGamepadUI = function() return ui.gamepad == true end,
    BorderEdgeSize = function(_, size) return size end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFontObjectFace = function(fs, ...) fs:SetFont(...) end,
    ApplyShadow = noop,
    LevelDifficultyColor = function() return env.CreateColor(1, 0.1, 0.1, 1) end,
}
ui:load("Modules/Tooltips.lua", ns)
local tooltips = ns.Tooltips
assert(tooltips:ShouldLoad())
tooltips:Init()

-- the class colour the game gives, counted
local classColor, colorCalls = { 0.4, 0.7, 1 }, 0
env.C_ClassColor = { GetClassColor = function()
    colorCalls = colorCalls + 1
    return env.CreateColor(classColor[1], classColor[2], classColor[3], 1)
end }
local unitFrame = env.CreateFrame("Frame", "PlayerFrame", env.UIParent)
unitFrame:SetAttribute("unit", "target")
local function build()
    defaultUnitLines()
    tip.unitName, tip.unitToken = "Frost", "target"
    tip:SetOwner(unitFrame, "ANCHOR_NONE")
    tip:Show()
    callbacks[kinds.Unit](tip)
    return tooltips.borderColorOf[tip]
end
ui.targetPlayer = false
local first = build()
assert(colorCalls >= 2, "the name, border and target line each ask for the class colour")
assert(first and first[1] == 0.4 and first[2] == 0.7 and first[3] == 1, "the border in the class colour")
assert(tip.NineSlice.borderColor[1] == 0.4, "painted on the tooltip")
assert(env.GameTooltipTextLeft1.textColor[1] == 0.4 and env.GameTooltipTextLeft1.textColor[3] == 1, "the name in the class colour")
local second = build()
assert(second == first, "the next build reuses the class's colour table")
-- a colour changed by the game (or another addon): a fresh table with the new values
classColor = { 1, 0.5, 0 }
local third = build()
assert(third ~= first and third[1] == 1 and third[2] == 0.5 and third[3] == 0, "a changed colour is read again")
assert(first[1] == 0.4, "the old table is left as it was (callers may still hold it)")
assert(tip.NineSlice.borderColor[1] == 1 and tip.NineSlice.borderColor[2] == 0.5, "the tooltip takes the new colour")
assert(env.GameTooltipTextLeft1.textColor[1] == 1 and env.GameTooltipTextLeft1.textColor[2] == 0.5, "and so does the name")
-- the level line of a player: white, from one shared table that is never written
assert(tooltips.WHITE[1] == 1 and tooltips.WHITE[2] == 1 and tooltips.WHITE[3] == 1, "white stays white")

print("PASS perf-tracker-auras-tooltips-tooltips")
