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
env.UnitExists = function(unit) return unit == "target" or unit == "targettarget" or (unit == "mouseover" and not ui.mouseGone) end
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
    function slice:CreateTexture(_, layer, _, sub)
        local fill = widget:CreateTexture()
        fill.layer, fill.sub = layer, sub
        function fill:SetColorTexture(...) self.flat = { ... } end
        self.fillsMade = (self.fillsMade or 0) + 1
        return fill
    end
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
assert(db.hideFaction == nil and db.showFaction == false)
assert(compare == "0" and forced.compare == "1" and lineCalls[2]())
assert(tip:GetScale() == 1.2 and env.ItemRefTooltip:GetScale() == 1.2)
assert(env.GameTooltipHeaderText:GetFont() == "Fonts/Test" and select(2, env.GameTooltipTextSmall:GetFont()) == 11)
assert(tooltips.Mouseover("world") and not tooltips.Mouseover("frames") and tooltips.Mouseover("auras"))
db.compareShift = false
tooltips:Refresh()
assert(compare == "1" and forced.compare == nil)
-- the buff frame's aura tooltip is closed to addons: styled through Blizzard's AuraContainerInbound once its
-- addon loads, in FlareUI's colours and Background Opacity; in combat it waits for the fight to end (rudy 12-17)
do
    local styled = {}
    env.AuraContainerInbound = { SetTooltipNineSlice = function(options) styled[#styled + 1] = options end }
    onAddonLoaded.Blizzard_AuraContainer()
    local o = styled[1]
    assert(o and o.layoutName == "TooltipDefaultLayout", "the aura tooltip gets FlareUI's look")
    local r, g, b = o.borderColor:GetRGBA()
    assert(r == 0.80 and g == 0.60 and b == 0.34)
    local cr, _, _, ca = o.centerColor:GetRGBA()
    assert(cr == 0.15 and ca == 0.55, "Background Opacity")
    ui.combat = true
    db.opacity = 0.7
    tooltips:Refresh()
    assert(#styled == 1, "not in combat")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(#styled == 2 and select(4, styled[2].centerColor:GetRGBA()) == 0.7, "after the fight")
    db.opacity = 0.55
end

local world, unitFrame = env.WorldFrame, env.CreateFrame("Frame", "PlayerFrame", env.UIParent)
unitFrame:SetAttribute("unit", "target")
ui.world = true
env.GameTooltip_SetDefaultAnchor(tip, world)
assert(tip.anchorType and tip.anchorType[1] == "ANCHOR_CURSOR_RIGHT" and tip.anchorType[2] == 6 and tip.anchorType[3] == -4)
assert(tip:GetNumPoints() == 0, "a mouseover tooltip drops the HUD box point, or it hangs off both and jumps")
-- At the Cursor > Out of Combat: in a fight the tooltip stays in Blizzard's spot
db.mouseoverOutOfCombat = true
ui.combat = true; tip.anchorType = nil
env.GameTooltip_SetDefaultAnchor(tip, world)
assert(not tip.anchorType, "in a fight: not at the cursor")
assert(tooltips.Mouseover("world"), "the setting itself still reads on")
ui.combat = false
env.GameTooltip_SetDefaultAnchor(tip, world)
assert(tip.anchorType and tip.anchorType[1] == "ANCHOR_CURSOR_RIGHT", "out of combat: at the cursor again")
-- the mouse leaves a world unit with the tooltip at the cursor: hidden at once, not
-- faded out over 1-2 s on the pointer
local underMouse
env.C_TooltipInfo = { GetWorldCursor = function() return underMouse end }
-- (the check runs on the next frame, once however often the event comes)
local function worldCursor() tooltips.worldWatch:RunScript("OnEvent", "WORLD_CURSOR_TOOLTIP_UPDATE", 1); ui:flushTimers() end
assert(tooltips.worldWatch:IsEventRegistered("WORLD_CURSOR_TOOLTIP_UPDATE"))
tip:Show()
underMouse = { type = 2 }
worldCursor()
assert(tip:IsShown(), "still something under the mouse (or a soft target): the tooltip stays")
underMouse = nil
ui.mouseGone = true
worldCursor()
assert(not tip:IsShown(), "nothing left under the mouse: hidden at once")
assert(not tooltips.worldWatch:IsEventRegistered("WORLD_CURSOR_TOOLTIP_UPDATE"), "hidden: the event goes")
-- in Blizzard's spot (here: in a fight with Out of Combat) the fade stays Blizzard's
ui.combat = true
env.GameTooltip_SetDefaultAnchor(tip, world)
tip:Show()
worldCursor()
assert(tip:IsShown(), "not at the cursor: Blizzard's own fade, untouched")
ui.mouseGone = nil
tip:Hide()
ui.combat = false
db.mouseoverOutOfCombat = nil
ui.world = false
db.corner = "BOTTOMRIGHT"
env.GameTooltip_SetDefaultAnchor(tip, unitFrame)
assert(tip:GetPoint() == "BOTTOMRIGHT" and select(2, tip:GetPoint()) == env.GameTooltipDefaultContainer)
tooltips.SetKindMouseover("frames", true); tip.anchorType = nil
env.GameTooltip_SetDefaultAnchor(tip, unitFrame)
assert(tip.anchorType[1] == "ANCHOR_CURSOR_RIGHT" and db.mouseoverKinds.frames == nil)
tooltips.SetMouseover(false)
assert(not tooltips.Mouseover("world"))
-- aura icons (Blizzard's container buttons, whose tooltip addons can't reach): At the Cursor and Buffs/Debuffs
-- Visibility go on each button through its own calls; the button's own spot comes back
do
    local function AuraButton()
        local b = env.CreateFrame("Button", nil, unitFrame)
        b.point = { "ANCHOR_TOPLEFT", 2, 3 }
        function b:GetTooltipAnchorPoint() return unpack(self.point) end
        function b:SetTooltipAnchorPoint(p, x, y) self.point = { p, x or 0, y or 0 } end
        function b:SetHideTooltipInCombat(on) self.hideInCombat = on end
        function b:SetMouseMotionEnabled(on) self.motion = on end
        return b
    end
    local group, solo = AuraButton(), AuraButton()
    ns.auraTipKind[group], ns.auraTipKind[solo] = "group", "solo"
    tooltips.SetKindMouseover("groupAuras", true)
    tooltips:Refresh()
    assert(group.point[1] == "ANCHOR_CURSOR_RIGHT" and group.point[2] == 6 and group.point[3] == -4, "group auras at the cursor")
    assert(solo.point[1] == "ANCHOR_TOPLEFT" and solo.point[3] == 3, "buffs keep their own spot")
    assert(group.hideInCombat == nil and group.motion == nil, "party/raid visibility is the party frames'")
    db.visibility = db.visibility or {}
    local was = db.visibility.auras
    db.visibility.auras = "combat"
    tooltips:Refresh()
    assert(solo.hideInCombat == true and solo.motion == true, "Hide in Combat: Blizzard's own check")
    db.visibility.auras = "never"
    tooltips:Refresh()
    assert(solo.hideInCombat == false and solo.motion == false, "Never: no mouseover on the icon")
    -- Only Out of Combat: back to the button's spot as a fight starts
    tooltips.SetKindMouseover("auras", true)
    db.mouseoverOutOfCombat = true
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(solo.point[1] == "ANCHOR_TOPLEFT", "in a fight: the button's own spot")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(solo.point[1] == "ANCHOR_CURSOR_RIGHT", "after it: at the cursor")
    db.mouseoverOutOfCombat, db.visibility.auras = nil, was
    tooltips.SetKindMouseover("auras", false)
    tooltips.SetKindMouseover("groupAuras", false)
    tooltips:Refresh()
    assert(group.point[1] == "ANCHOR_TOPLEFT" and group.point[2] == 2, "the own spot back")
    ns.auraTipKind[group], ns.auraTipKind[solo] = nil, nil
end

defaultUnitLines()
tip.unitName, tip.unitToken = "Frost", secret
tip:SetOwner(unitFrame, "ANCHOR_NONE")
tip:Show()
ui.targetPlayer = true
callbacks[kinds.Unit](tip)
assert(env.GameTooltipTextLeft1:GetText() == "Frost" and env.GameTooltipTextLeft1.textColor[1] == 0.4, "the name's colour, its text untouched")
-- (12-16, Malkkav) the guild in guild green, in brackets; the rank after it in grey
assert(env.GameTooltipTextLeft2:GetText() == "|cff3fff3f<Dawnwatch>|r |cff7f7f7f(Officer)|r", env.GameTooltipTextLeft2:GetText())
do
    -- the bare name the client writes gets its brackets; the green follows your guild chat colour
    env.ChatTypeInfo = { GUILD = { r = 0, g = 1, b = 0 } }
    assert(tooltips.GuildText("Time Is Money") == "|cff00ff00<Time Is Money>|r")
    env.ChatTypeInfo = nil
end
assert(env.GameTooltipTextLeft3:GetText():find("Human Mage", 1, true))
assert(env.GameTooltipTextLeft4:GetText() == "" and env.GameTooltipTextLeft5:GetText() == "" and env.GameTooltipTextLeft6:GetText() == "")
assert(tip.lines[1] == "Target: |cffff4040You|r")
assert(tip.NineSlice.borderColor[1] == 0.4 and tip.NineSlice.Center:GetAlpha() == 0.55)
-- Background Opacity: one flat fill under the tooltip, Blizzard's see-through art clear over it
do
    local fill = tooltips.fills[tip]
    assert(fill and tip.NineSlice.fillsMade == 1 and fill.layer == "BACKGROUND" and fill.sub == -8)
    assert(fill.flat[4] == 0.55 and tip.NineSlice.centerColor[4] == 0)
end
assert(not env.GameTooltipStatusBar:IsShown() and select(2, tip:GetPadding()) == tooltips.INSIDE_PAD)
local healthWatch = assert(ui:find(function(w) return w:GetParent() == tip and w:GetScript("OnUpdate") end))
healthWatch:RunScript("OnUpdate", 0.1)
local bar = tooltips.healthOverlay
assert(bar:IsShown() and bar:GetValue() == 0.6 and bar:GetPoint() == "BOTTOMLEFT")
HP = 0.3
healthWatch:RunScript("OnUpdate", 0.1)
local r, g = bar:GetStatusBarColor()
assert(r == 1 and g == 0.6)
-- a hidden health value (instances): green, never left white
HP = secret
bar:SetStatusBarColor(1, 1, 1)
healthWatch:RunScript("OnUpdate", 0.1)
r, g = bar:GetStatusBarColor()
assert(r == 0 and g == 1, "a hidden health value keeps the bar green")
HP = 0.3
-- from the unit straight onto an object (no GUID, the tooltip still shown): the room goes too
env.GameTooltipStatusBar:SetAttribute("guid", nil)
healthWatch:RunScript("OnUpdate", 0.1)
assert(not bar:IsShown() and select(2, tip:GetPadding()) == 0, "no empty strip under an object")
env.GameTooltipStatusBar:SetAttribute("guid", "Player-31")
healthWatch:RunScript("OnUpdate", 0.1)
assert(bar:IsShown() and select(2, tip:GetPadding()) == tooltips.INSIDE_PAD and bar:GetPoint() == "BOTTOMLEFT", "back on a unit")
-- a unit whose identity the game hides: its GUID is secret, never tested nor handed to an API (the health
-- read asserts a readable GUID); no bar and no room, as for no GUID
env.GameTooltipStatusBar:SetAttribute("guid", secret)
healthWatch:RunScript("OnUpdate", 0.1)
assert(not bar:IsShown() and select(2, tip:GetPadding()) == 0, "a secret GUID: no bar")
env.GameTooltipStatusBar:SetAttribute("guid", "Player-31")
healthWatch:RunScript("OnUpdate", 0.1)
assert(bar:IsShown() and select(2, tip:GetPadding()) == tooltips.INSIDE_PAD, "back on a readable unit")
db.healthBarPlace = "below"
tooltips:Refresh()
healthWatch:RunScript("OnUpdate", 0.1)
assert(bar:GetPoint() == "TOPLEFT" and select(2, tip:GetPadding()) == 0)
-- Health Numbers: "cur / max" on a taller bar; no readable unit token, no text
do
    local token = "mouseover"
    env.UnitTokenFromGUID = function() return token end
    env.UnitHealth, env.UnitHealthMax = function() return 307 end, function() return 385 end
    assert(not bar.fuiText:IsShown() or bar.fuiText:GetText() == "" or bar.fuiText:GetText() == nil)
    db.healthBarNumbers = true
    healthWatch:RunScript("OnUpdate", 0.1)
    assert(bar.fuiText:IsShown() and bar.fuiText:GetText() == "307 / 385" and bar:GetHeight() == 12)
    token = secret
    healthWatch:RunScript("OnUpdate", 0.1)
    assert(not bar.fuiText:IsShown(), "a hidden unit token shows no numbers")
    db.healthBarNumbers = false
    healthWatch:RunScript("OnUpdate", 0.1)
    assert(not bar.fuiText:IsShown() and bar:GetHeight() == 8)
end
db.hideHealthBar = true
healthWatch:RunScript("OnUpdate", 0.1)
assert(not bar:IsShown())

defaultUnitLines()
db.showGuild, db.showFaction = false, true
ui.targetPlayer = false
callbacks[kinds.Unit](tip)
assert(env.GameTooltipTextLeft2:GetText() == "" and env.GameTooltipTextLeft5:GetText():find("|cff4a9eff", 1, true))
assert(tip.lines[1]:find("Companion", 1, true))
local hiddenWidgets = env.CreateFrame("Frame", nil, tip)
hiddenWidgets.shownWidgetCount = secret
defaultUnitLines()
callbacks[kinds.Unit](tip)
assert(env.GameTooltipTextLeft1:GetText() == "Frost", "a secret child prevents restyling")
hiddenWidgets.shownWidgetCount = 0

tip.unitName, tip.unitToken, tip.tooltipType, tip.lines = nil, nil, kinds.Item, {}
-- the item post-call adds its lines and leaves the layout to Blizzard's own Show after it
local shows, show = 0, tip.Show
-- nor reads its width: that laid a recipe tooltip out early, and it jumped between two widths
local widthReads, getWidth = 0, tip.GetWidth
tip.Show = function(self, ...) shows = shows + 1 return show(self, ...) end
tip:Show()
shows = 0
tip.GetWidth = function(self) widthReads = widthReads + 1 return getWidth(self) end
callbacks[kinds.Item](tip, { id = 128, lines = {} })
assert(shows == 0, "a post-call never shows the tooltip itself")
assert(widthReads == 0, "an item post-call never reads the width")
-- nor does the OnShow hook, nor the spell post-call: the jump went on through those reads
tip:RunScript("OnShow")
assert(widthReads == 0, "OnShow never reads the width")
tip.Show, tip.GetWidth = show, getWidth
assert(tip.lines[1] == "Item Level 42" and tip.lines[2] == " Item ID 128")
assert(tip.NineSlice.borderColor[1] == 0.8 * 0.85)
tip.lines = {}
callbacks[kinds.Item](tip, { id = secret, lines = { { type = env.Enum.TooltipDataLineType.ItemLevel } } })
assert(#tip.lines == 0, "a native item level line is not duplicated")
callbacks[kinds.Spell](tip, { id = 168 })
assert(tip.lines[1] == " Spell ID 168")
-- another addon's own tooltip (a hidden scanner, as #308's): no added lines, no colours; the item link
-- tooltip players open still gets them (12-14 research, T1)
do
    local scan = env.CreateFrame("GameTooltip", "SomeAddonScanTooltip", env.UIParent)
    scan.lines, scan.NineSlice = {}, tip.NineSlice
    local colours = tip.NineSlice.borderColor
    scan.AddLine = function(self, text) self.lines[#self.lines + 1] = text end
    scan.AddDoubleLine = scan.AddLine
    tip.NineSlice.borderColor = nil
    callbacks[kinds.Item](scan, { id = 128, lines = {} })
    callbacks[kinds.Spell](scan, { id = 168 })
    callbacks[kinds.UnitAura](scan, { id = 168 })
    assert(#scan.lines == 0, "a scanner gets no Item Level / ID lines")
    assert(tip.NineSlice.borderColor == nil, "nor FlareUI's colours")
    assert(ns.Tooltips.IsShownTip(tip), "GameTooltip is one players read")
    if env.ItemRefTooltip then assert(ns.Tooltips.IsShownTip(env.ItemRefTooltip), "and the item link tooltip") end
    assert(not ns.Tooltips.IsShownTip(scan), "the scanner is not")
    -- (the buff frame's aura tooltip is not in _G in the game: it is styled through AuraContainerInbound, above)
    tip.NineSlice.borderColor = colours
end
-- Hold Shift for Details: the IDs and the item level wait for Shift, as the
-- comparison does, and the open tooltip is built again as Shift goes down or up
do
    db.compareShift = true
    ui.shift = false
    tip.lines = {}
    callbacks[kinds.Item](tip, { id = 128, lines = {} })
    callbacks[kinds.Spell](tip, { id = 168 })
    assert(#tip.lines == 0, "no IDs or item level without Shift")
    ui.shift = true
    callbacks[kinds.Item](tip, { id = 128, lines = {} })
    assert(tip.lines[1] == "Item Level 42" and tip.lines[2] == " Item ID 128", "Shift held: they show")
    local refreshed, data = 0, { type = kinds.Item }
    tip.RefreshData = function() refreshed = refreshed + 1 end
    tip.GetPrimaryTooltipData = function() return data end
    tip:Show()
    tooltips.OnShiftChanged("LSHIFT")
    assert(refreshed == 1, "Shift rebuilds an open item tooltip")
    tooltips.OnShiftChanged("LCTRL")
    data = { type = kinds.Unit }
    tooltips.OnShiftChanged("RSHIFT")
    assert(refreshed == 1, "only Shift, and only item, spell and aura tooltips")
    db.compareShift = false
    data = { type = kinds.Item }
    tooltips.OnShiftChanged("LSHIFT")
    assert(refreshed == 1, "off: nothing to rebuild")
    ui.shift = false
    tip.lines = {}
    callbacks[kinds.Spell](tip, { id = 168 })
    assert(tip.lines[1] == " Spell ID 168", "off: IDs always show")
    tip.RefreshData, tip.GetPrimaryTooltipData = nil, nil
end

db.visibility = { auras = "never", actionBars = "combat", worldObjects = "never", frameUnits = "never", other = "never" }
callbacks[kinds.UnitAura](tip, { id = 69 })
assert(not tip:IsShown())
ui.shift = true
tip:Show()
callbacks[kinds.UnitAura](tip, { id = 69 })
assert(tip:IsShown() and tip.lines[2] == " Spell ID 69")
ui.shift = false
local action = env.CreateFrame("Button", "ActionButton7", env.UIParent)
tip:SetOwner(action, "ANCHOR_NONE")
ui.combat, ui.combatReadable = true, false
assert(tooltips.BarTooltipHidden())
callbacks.all(tip)
assert(not tip:IsShown(), "combat fallback applies to action button tooltips")
ui.gamepad = true
tip:Show()
callbacks.all(tip)
assert(tip:IsShown() and not tooltips.BarTooltipHidden())
ui.gamepad, ui.combat = false, false
tip:Hide()
ui.world = true
tip:Show()
assert(not tip:IsShown(), "world object setting hides a tooltip only when it shows")
ui.world = false
env.GameTooltip_SetDefaultAnchor(tip, env.UIParent)
tip:Show()
assert(not tip:IsShown())
tip.unitName, tip.unitToken = "Frost", "target"
tip:Show()
callbacks[kinds.Unit](tip)
assert(not tip:IsShown())

db.shortItemStats, db.healingDamage = true, "power"
local sample = tooltips.CreateSample(env.UIParent, "healing")
local w, h = tooltips.DrawSample(sample)
assert(w > 0 and h > 0 and not sample.bar:IsShown())
assert(sample.left[7]:GetText():find("Spell Healing", 1, true) and sample.left[8]:GetText():find("Spell Power", 1, true))
do
    local item = tooltips.CreateSample(env.UIParent, "item")
    local function found()
        tooltips.DrawSample(item)
        for _, fs in ipairs(item.left) do
            if fs:IsShown() and (fs:GetText() or ""):find("Item Level 76", 1, true) then return true end
        end
    end
    local level = db.itemLevel
    db.itemLevel = true
    assert(found())
    db.itemLevel = false
    assert(not found())
    db.itemLevel = level
end
local comparison = tooltips.CreateSample(env.UIParent, "compare")
tooltips.DrawSample(comparison)
assert(comparison.item:IsShown() and comparison.equipped.left[1]:GetText() == "Currently Equipped")
assert(select(2, comparison.equipped:GetPoint()) == comparison.item)
db.compareShift = true
tooltips:Refresh()
db.enabled = false
tooltips:ShouldLoad()
assert(compare == "1" and not forced.compare)
-- a translation addon's own backdrop tooltip in FlareUI's colours, its border the main one's
local translated = env.CreateFrame("Frame", "TranslationTooltipFrame", env.UIParent, "BackdropTemplate")
local paint = {}
function translated:SetBackdropColor(r, g, b, a) paint.bg = { r, g, b, a } end
function translated:SetBackdropBorderColor(r, g, b) paint.border = { r, g, b } end
onAddonLoaded.MultiLanguage()
tooltips.borderColorOf[env.GameTooltip] = { 0.1, 0.2, 0.3 }
translated:Hide(); translated:Show()
assert(paint.bg and paint.bg[4] > 0 and paint.border[1] == 0.1 and paint.border[3] == 0.3, "translation tooltip styled")
tooltips.borderColorOf[env.GameTooltip] = nil
print("PASS: tooltip content, visibility, anchors, health and item previews")
