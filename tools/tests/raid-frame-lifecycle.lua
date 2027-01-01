-- Raid headers, main tanks and Edit Mode samples use the real shared tile kit.
local ui, ns, unit, edit = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.raid
db.buffs, db.debuffs, db.dispels = "OFF", "OFF", "OFF"
db.spacing, db.groupSpacing, db.groupNumbers = 10, 16, true
db.mainTanks.enabled, db.mainTanks.tankTargets = true, "BOTTOM"
db.mainTanks.buffs, db.mainTanks.debuffs = "OFF", "OFF"
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK", mark = 3 }
unit.raid2 = { name = "Yana", class = "PRIEST", level = 60, health = 80, power = 60, role = "HEALER" }
unit.raid1target = { name = "Sentinel", level = 60, health = 44, power = 0, hostile = true }
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
-- Blizzard's frames inside the holder, a main tank's target, another holder's, and a nameplate's
local function compact(name, parent)
    local frame = E.CreateFrame("Button", name, parent)
    frame.IsForbidden = function() return false end
    frame:RegisterEvent("UNIT_AURA")
    return frame
end
local nativeGroup = compact("CompactRaidGroup1", E.CompactRaidFrameContainer)
local nativeMember = compact("CompactRaidGroup1Member1", nativeGroup)
local nativeTarget = compact("CompactRaidFrame1", E.CompactRaidFrameContainer)
nativeTarget.onUpdateFrame = E.CreateFrame("Frame")
nativeTarget.onUpdateFrame:SetScript("OnUpdate", function() end)
E.PartyFrame = E.CreateFrame("Frame", "PartyFrame", E.UIParent)
local partyHolder = E.CreateFrame("Frame", nil, E.PartyFrame)
local partyMember = compact("CompactPartyFrameMember1", partyHolder)
local plateFrame = compact(nil, E.CreateFrame("Frame", nil, E.UIParent))
local forbidden = { IsForbidden = function() return true end, UnregisterAllEvents = function() error("forbidden") end }
E.CompactUnitFrame_UpdateUnitEvents = function(frame) if frame.RegisterEvent then frame:RegisterEvent("UNIT_AURA") end end
E.CompactUnitFrame_SetUpdateAllOnUpdate = function(frame, on)
    frame.onUpdateFrame:SetScript("OnUpdate", on and function() end or nil)
end
E.CompactRaidGroup_InitializeForGroup = function(frame) frame:RegisterEvent("GROUP_ROSTER_UPDATE") end
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
assert(rf:ShouldLoad())
ui.combat = true
rf:Init()
assert(not rf.initialized and not E.FlareUI_Raid)
ui.combat = false
-- (12-16) the login frame lays out no tile; the pass a frame later lays out each tile once
local Tile, laid = ns.PartyFrames.Tile, {}
local Layout = Tile.Layout
Tile.Layout = function(f, ...)
    if f.ctx and not f.sample then laid[f] = (laid[f] or 0) + 1 end
    return Layout(f, ...)
end
ui:emit("PLAYER_REGEN_ENABLED")
assert(not next(laid), "tiles laid out in the login frame")
assert(not rf.starting and rf.lastTier == rf.SizeTier())
rf:OnGlobalEvent("PLAYER_ENTERING_WORLD")   -- (same raid size: no second pass)
while #ui.timers > 0 do ui:flushTimers() end
local tilesLaid = 0
for f, n in pairs(laid) do
    assert(n == 1, "one layout per tile at login, not " .. n)
    tilesLaid = tilesLaid + 1
end
assert(tilesLaid > 5, "every tile of a shown header laid out: " .. tilesLaid)
-- (12-16) a tile that never had a unit builds no aura groups; its first unit builds them
do
    local empty
    for f in pairs(laid) do if not f.fuiUnit and not f.ctx.hostile then empty = f break end end
    assert(empty, "an empty tile")
    -- (this world has no aura containers: an empty set of places lets the aura layout run)
    local hadPos = empty.AuraPos
    empty.AuraPos = hadPos or {}
    empty.auraSignature, empty.auraBuilt = nil, nil
    Layout(empty)
    assert(empty.auraWait and not empty.auraBuilt and not empty.auraSignature, "no aura groups on a tile with no unit")
    assert(empty.dispelWait, "nor its dispel highlight")
    Tile.SetUnit(empty, "raid3")
    assert(empty.auraBuilt and not empty.auraWait, "its first unit builds them")
    assert(not empty.dispelWait, "and its dispel highlight")
    Tile.SetUnit(empty, nil)
    assert(empty.auraBuilt and not empty.auraWait, "and they stay when the unit goes")
    empty.AuraPos = hadPos
end
Tile.Layout = Layout
assert(rf.initialized and E.CompactRaidFrameContainer.FlareUI_Hidden and not E.CompactRaidFrameContainer:IsShown())

-- they hear nothing more, whenever Blizzard registers them again; nobody else's frames are touched
assert(not nativeGroup:IsEventRegistered("UNIT_AURA") and not nativeMember:IsEventRegistered("UNIT_AURA"))
assert(not nativeTarget.onUpdateFrame:GetScript("OnUpdate"))
E.CompactUnitFrame_UpdateUnitEvents(nativeMember)
E.CompactUnitFrame_SetUpdateAllOnUpdate(nativeTarget, true)
E.CompactUnitFrame_UpdateUnitEvents(nativeTarget)
assert(not nativeMember:IsEventRegistered("UNIT_AURA") and not nativeTarget:IsEventRegistered("UNIT_AURA")
    and not nativeTarget.onUpdateFrame:GetScript("OnUpdate"))
local lateGroup = compact("CompactRaidGroup2", E.CompactRaidFrameContainer)
E.CompactRaidGroup_InitializeForGroup(lateGroup)
assert(not lateGroup:IsEventRegistered("GROUP_ROSTER_UPDATE"))
E.CompactUnitFrame_UpdateUnitEvents(partyMember)
E.CompactUnitFrame_UpdateUnitEvents(plateFrame)
E.CompactUnitFrame_UpdateUnitEvents(forbidden)
assert(partyMember:IsEventRegistered("UNIT_AURA") and plateFrame:IsEventRegistered("UNIT_AURA"), "Blizzard's party frames still in use, and nameplates")
-- the party's holder parked later: its frames too, the classic ones with their bars
E.CompactPartyFrame = partyHolder
partyHolder.memberUnitFrames, partyHolder.petUnitFrames = { partyMember }, {}
local classic = compact(nil, E.PartyFrame)
classic.ManaBar = compact(nil, classic)
E.PartyFrame.PartyMemberFramePool = { EnumerateActive = function() return pairs({ [classic] = true }) end }
ns.UnitFrames.GroupQuiet.Park("PartyFrame")
assert(not partyMember:IsEventRegistered("UNIT_AURA") and not classic:IsEventRegistered("UNIT_AURA") and not classic.ManaBar:IsEventRegistered("UNIT_AURA"))
E.CompactUnitFrame_UpdateUnitEvents(partyMember)
E.CompactUnitFrame_UpdateUnitEvents(plateFrame)
assert(not partyMember:IsEventRegistered("UNIT_AURA") and plateFrame:IsEventRegistered("UNIT_AURA"))
local holder, tanks = E.FlareUI_Raid, E.FlareUI_RaidTanks
local group1, group2 = E.FlareUI_RaidGroup1, E.FlareUI_RaidGroup2
assert(#group1 == 5 and #E.FlareUI_RaidGroup8 == 5 and #E.FlareUI_RaidTanksHeader == 4, "maximum raid and tank tiles are precreated")
assert(db.barSpacing and db.spacing == 10 + ns.UnitFrames.Kit.INSET * 2, "old frame gaps are migrated once")
assert(holder:GetAttribute("visibility"):find("%[group:raid%]"))
-- every setting is per raid size: the tests below set up the raid they play in (no group: up to 10)
option(holder, "Raid Size").set("Modern", "small")
group1[1]:SetAttribute("unit", "raid1")
group1[1]:Show()
group2[1]:SetAttribute("unit", "raid2")
group2[1]:Show()
assert(group1[1].Name:GetText() == "Ari" and group2[1].Health:GetValue() == 80)
assert(E.ClickCastFrames[group1[1]] and group1[1]:GetAttribute("*type2") == "togglemenu")
assert(select(5, group1:GetPoint()) > select(5, group2:GetPoint()), "occupied groups stack in order")
assert(group1.Label:GetText() == "Group 1" and group1.Label:IsShown())
-- one column of five: a reload in a raid makes no tile more
assert(group1:GetAttribute("unitsPerColumn") == 5 and group1:GetAttribute("maxColumns") == 1)
-- somebody else behind the same unit, inside one burst of roster changes: drawn again
unit.raid3 = { name = "Pell", class = "MAGE", level = 60, health = 70, power = 10 }
ui:emit("GROUP_ROSTER_UPDATE")
group1[2]:SetAttribute("unit", "raid3")
group1[2]:Show()
assert(group1[2].Name:GetText() == "Pell" and group1[2].paintedGUID == "GUID-raid3")
unit.raid3.name, unit.raid3.guid = "Quill", "GUID-other"
-- (tile work runs a few tiles a frame: RF.QueueTile)
while #ui.timers > 0 do ui:flushTimers() end
assert(group1[2].Name:GetText() == "Quill")
-- a ready check's answer goes with its unit, and with the next check
unit.raid3.ready = "ready"
ui:emit("READY_CHECK")
assert(group1[2].lastReady == "ready")
unit.raid3.ready = nil
ui:emit("READY_CHECK")
assert(group1[2].lastReady == nil)
group1[2].lastReady = "ready"
group1[2]:SetAttribute("unit", nil)
assert(group1[2].lastReady == nil)
group1[2]:Hide()
unit.raid3 = nil
local tank = E.FlareUI_RaidTanksHeader[1]
tank:SetAttribute("unit", "raid1")
tank:Show()
rf:Refresh()
assert(E.ClickCastFrames[tank.TankTarget], "click-casting on a main tank's target")
assert(tank.TankTarget.unitWatched and tank.TankTarget:GetAttribute("unit") == "raid1target")
assert(tank.TankTarget.Name:GetText() == "Sentinel" and tank.TankTarget.Health:GetValue() == 44)
assert(select(3, tank.TankTarget:GetPoint()) == "BOTTOMLEFT")
option(tanks, "Tank Targets").set("Modern", "RIGHT")
assert(select(3, tank.TankTarget:GetPoint()) == "TOPRIGHT" and tank.TankTarget:GetHeight() == db.mainTanks.h)
option(tanks, "Target Frame Width").set("Modern", 135)
assert(tank.TankTarget:GetWidth() == 135)
option(tanks, "Target Frame Width").set("Modern", 0)
assert(tank.TankTarget:GetWidth() == db.mainTanks.w)
-- Left of the Frame, as Party Targets: the target's right edge on the tank's left, at the tank's height
local tankPlaces = option(tanks, "Tank Targets").values
assert(tankPlaces[1].value == "OFF" and tankPlaces[#tankPlaces].value == "LEFT" and tankPlaces[#tankPlaces].text == "Left of the Frame")
option(tanks, "Tank Targets").set("Modern", "LEFT")
do
    local point, rel, relPoint, x = tank.TankTarget:GetPoint()
    assert(point == "TOPRIGHT" and rel == tank and relPoint == "TOPLEFT" and x < 0, "Left of the Frame: beside the tank, on its left")
    assert(tank.TankTarget:GetHeight() == db.mainTanks.h and tank.TankTarget.unitWatched)
end
option(tanks, "Tank Targets").set("Modern", "OFF")
assert(not tank.TankTarget.unitWatched and not tank.TankTarget:IsShown())

-- Group, Tanks First: the groups stay, each group's header puts its tanks on top
-- (a shown header lays out on each SetAttribute: groupBy never stands without its groupingOrder, bearae 12-16)
local setAttribute = group1.SetAttribute
group1.SetAttribute = function(self, key, value)
    setAttribute(self, key, value)
    if key == "groupBy" or key == "groupingOrder" then
        assert(self:GetAttribute("groupBy") == nil or self:GetAttribute("groupingOrder") ~= nil, "groupBy without groupingOrder")
    end
end
option(holder, "Group Order").set("Modern", "GROUPTANK")
assert(group1:IsShown() and not (E.FlareUI_RaidAll and E.FlareUI_RaidAll:IsShown()), "Tanks First keeps the groups")
assert(group1:GetAttribute("groupBy") == "ASSIGNEDROLE" and group1:GetAttribute("groupingOrder") == "TANK")
option(holder, "Group Order").set("Modern", "GROUPROLE")
assert(group1:IsShown() and group1:GetAttribute("groupBy") == "ASSIGNEDROLE" and group1:GetAttribute("groupingOrder") == "TANK,DAMAGER,HEALER,NONE",
    "Group, by Role: tanks, damage, healers inside each group")
option(holder, "Group Order").set("Modern", "GROUP")
assert(group1:GetAttribute("groupBy") == nil and group1:GetAttribute("groupingOrder") == nil, "Group: index order again")
option(holder, "Group Order").set("Modern", "ROLE")
assert(E.FlareUI_RaidAll:GetAttribute("groupBy") == "ASSIGNEDROLE" and not group1:IsShown())
-- the hidden header's tiles let go of their unit; they take it back when it shows
assert(group1[1].fuiUnit == nil and group1[1]:GetAttribute("unit") == "raid1", "a hidden header's tile drops its unit")
option(holder, "Group Order").set("Modern", "CLASS")
assert(E.FlareUI_RaidAll:GetAttribute("groupBy") == "CLASS" and option(holder, "Group Numbers").hidden())
option(holder, "Orientation").set("Modern", "COLUMNS")
assert(option(holder, "Growth").values()[2].text == "Right")
assert(option(holder, "Growth").values()[1].text == "Centre", "Centre, never Middle (as the party's Growth)")
option(holder, "Growth").set("Modern", "UP")
assert(E.FlareUI_RaidAll:GetAttribute("columnAnchorPoint") == "RIGHT")
option(holder, "Group Order").set("Modern", "GROUP")
assert(not E.FlareUI_RaidAll:IsShown() and group1:IsShown())
assert(group1[1].fuiUnit == "raid1" and group1[1].Name:GetText() == "Ari", "back with its header's unit")

holder.moved(holder, "Modern", "TOPLEFT", 19.6, -101.2)
tanks.moved(tanks, "Modern", "LEFT", 20, -10)
edit.callbacks.layout("Modern")
assert(select(4, holder:GetPoint()) == 20 and select(5, holder:GetPoint()) == -101)
assert(select(4, tanks:GetPoint()) == 20 and select(5, tanks:GetPoint()) == -10)

-- (Edit Mode: only the party goes a strata up, and only when that changes)
local partyFrame, stacks = E.CreateFrame("Frame", "FlareUI_Party", E.UIParent), 0
local setStrata = partyFrame.SetFrameStrata
function partyFrame:SetFrameStrata(value) stacks = stacks + 1; setStrata(self, value) end
-- (the boxes that take the mouse: a new strata resets the party's in the game, so it is lifted again, over the raid's)
local boxes = {}
for _, frame in ipairs({ partyFrame, holder, tanks }) do
    boxes[frame] = E.CreateFrame("Frame", nil, frame)
    boxes[frame]:SetFrameLevel(1000)
end
local boxStrata = boxes[partyFrame].SetFrameStrata
boxes[partyFrame].SetFrameStrata = function(self, value) boxStrata(self, value) self:SetFrameLevel(3) end
edit.frameSelections = boxes
ui.editing = true
edit.callbacks.enter()
assert(partyFrame:GetFrameStrata() == "MEDIUM" and stacks == 1)
assert(boxes[partyFrame]:GetFrameStrata() == "MEDIUM" and boxes[partyFrame]:GetFrameLevel() == 1000, "the party's box is on top")
assert(boxes[holder]:GetFrameStrata() == "LOW" and boxes[tanks]:GetFrameStrata() == "LOW", "the raid's boxes are under it")
edit.callbacks.enter()
assert(stacks == 1 and holder:GetFrameStrata() == "LOW")
assert(not group1:IsShown() and holder.sampleLabels[1]:IsShown() and not holder.sampleLabels[6]:IsShown())
option(holder, "Raid Size").set("Modern", "small")
assert(holder.sampleLabels[2]:IsShown() and not holder.sampleLabels[3]:IsShown())
option(tanks, "Tank Targets").set("Modern", "BOTTOM")
local sampleTarget = ui:find(function(frame) return frame:GetParent() == tanks and frame.SampleTarget and frame:IsVisible() end)
assert(sampleTarget and sampleTarget.SampleTarget:IsShown() and sampleTarget.SampleTarget.Name:GetText() == "Target")
option(tanks, "Tank Targets").set("Modern", "LEFT")
assert(select(1, sampleTarget.SampleTarget:GetPoint()) == "TOPRIGHT" and select(3, sampleTarget.SampleTarget:GetPoint()) == "TOPLEFT",
    "the Edit Mode sample target sits left of its tank too")
option(tanks, "Tank Targets").set("Modern", "BOTTOM")
ui.editing = false
edit.callbacks.exit()
assert(partyFrame:GetFrameStrata() == "LOW")
assert(group1:IsShown() and not holder.sampleLabels[1]:IsShown() and not sampleTarget:IsShown())
-- Edit Mode left in a fight: the party goes back down once the fight ends
ui.editing = true
edit.callbacks.enter()
assert(partyFrame:GetFrameStrata() == "MEDIUM")
ui.editing, ui.combat = false, true
edit.callbacks.exit()
assert(partyFrame:GetFrameStrata() == "MEDIUM", "nothing re-layered in the fight")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(partyFrame:GetFrameStrata() == "LOW", "back down after the fight")
ui:flushTimers()

ui.combat = true
option(holder, "Width").set("Modern", 115)
assert(group1[1]:GetWidth() ~= 115)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(group1[1]:GetWidth() == 115)
assert(db.spacing == 10 + ns.UnitFrames.Kit.INSET * 2, "later refreshes do not repeat migration")

-- Width, Height and Power Height per raid size: a size takes its own copy once changed
-- (Raid Size picks which one the Size section sets); the others keep the shared values; in a raid the
-- group's size picks them
do
    local RF = ns.RaidFrames
    assert(db.sizes and db.sizes.small and db.sizes.small.width == 115, "the Width set above went to the size picked (10)")
    local shared = db.width
    ui.editing = true
    edit.callbacks.enter()
    edit.refreshed = nil
    option(holder, "Raid Size").set("Modern", "large")
    assert(edit.refreshed == holder, "picking a Raid Size redraws the dialog, so the sliders show that size's values")
    assert(option(holder, "Width").get() == shared, "a size never changed shows the shared Width")
    option(holder, "Width").set("Modern", 70)
    assert(db.sizes.large.width == 70 and db.width == shared, "its own copy; the shared value stays")
    -- (12-17, vyf) and per Edit Mode layout on top: the Raid layout keeps its own large Width
    option(holder, "Width").set("Raid", 90)
    edit.callbacks.layout("Modern")
    assert(db.sizes.large.width == 70 and db.width == shared, "back in Modern: its own")
    edit.callbacks.layout("Raid")
    assert(db.sizes.large.width == 90, "the Raid layout keeps its own")
    edit.callbacks.layout("Modern")
    ui.editing = false
    edit.callbacks.exit()
    E.GetNumGroupMembers = function() return 30 end
    assert(RF.SizeTier() == "large" and RF.SizeValue("width") == 70)
    E.GetNumGroupMembers = function() return 18 end
    assert(RF.SizeTier() == "medium" and RF.SizeValue("width") == shared, "medium: never changed, the shared Width")
    E.GetNumGroupMembers = function() return 8 end
    assert(RF.SizeTier() == "small" and RF.SizeValue("width") == 115)
    -- every setting, not only the size: Orientation for raids up to 40 alone
    local orientation = db.orientation
    option(holder, "Raid Size").set("Modern", "large")
    option(holder, "Orientation").set("Modern", orientation == "ROWS" and "COLUMNS" or "ROWS")
    assert(db.sizes.large.orientation ~= orientation and db.orientation == orientation, "the size's own; shared stays")
    assert(option(holder, "Orientation").get() == db.sizes.large.orientation)
    option(holder, "Raid Size").set("Modern", "medium")
    assert(not (db.sizes.medium and db.sizes.medium.orientation) and option(holder, "Orientation").get() == orientation,
        "a size never changed: the shared one")
    option(holder, "Raid Size").set("Modern", "small")
    E.GetNumGroupMembers = function() return 30 end
    assert(RF.SizeValue("orientation") == db.sizes.large.orientation, "a raid of 30 reads the large size's")
    -- positions and main tanks stay one for all sizes
    assert(ns.RaidFrames.SHARED.layouts and ns.RaidFrames.SHARED.mainTanks)
    E.GetNumGroupMembers = function() return 8 end
    db.sizes.large.orientation = nil
end

-- All Sizes, first and the default: a change reaches every raid size. Before, Buffs and Debuffs
-- set Off on the default (Up to 25) still showed in a 40-player raid. A warning line sits above Raid Size.
do
    local RF = ns.RaidFrames
    local size = option(holder, "Raid Size")
    assert(size.default == "all" and size.values[1].value == "all" and size.values[1].text == "All Sizes")
    local warn
    for i, row in ipairs(holder.settings) do
        if row.name and row.name:find("Pick a Raid Size to give it its own settings.", 1, true) then warn = i end
        if row == size then assert(warn and warn < i, "the note line comes right above Raid Size") end
    end
    -- a size that kept its own Debuffs: All Sizes replaces it
    db.sizes = db.sizes or {}
    db.sizes.large = db.sizes.large or {}
    db.sizes.large.debuffs = "INSIDE_TOP"
    ui.editing = true
    edit.callbacks.enter()
    size.set("Modern", "all")
    option(holder, "Buffs").set("Modern", "OFF")
    option(holder, "Debuffs").set("Modern", "OFF")
    assert(db.buffs == "OFF" and db.debuffs == "OFF" and db.sizes.large.debuffs == nil, "every size, and no size's own copy left")
    assert(option(holder, "Debuffs").get() == "OFF")
    ui.editing = false
    edit.callbacks.exit()
    for _, players in ipairs({ 8, 18, 40 }) do
        E.GetNumGroupMembers = function() return players end
        assert(RF.SizeValue("buffs") == "OFF" and RF.SizeValue("debuffs") == "OFF", "off in a raid of " .. players)
    end
    -- a size picked still sets that size alone
    ui.editing = true
    edit.callbacks.enter()
    size.set("Modern", "small")
    option(holder, "Buffs").set("Modern", "INSIDE_TOP")
    assert(db.sizes.small.buffs == "INSIDE_TOP" and db.buffs == "OFF")
    db.sizes.small.buffs = nil
    -- Filter Debuffs, right below Filter Buffs, saved per size as Filter Buffs
    local rowAt = {}
    for i, row in ipairs(holder.settings) do rowAt[row.name] = i end
    assert(rowAt["Filter Debuffs"] == rowAt["Filter Buffs"] + 1, "Filter Debuffs sits right below Filter Buffs")
    -- its choices and Only Dispellable Debuffs share one menu (Core.lua ns.ChoiceWithToggles)
    local picks, ticks = {}, {}
    local menu = setmetatable({}, { __index = function() return function() end end })
    function menu:CreateRadio(text, _, pick) picks[text] = pick end
    function menu:CreateCheckbox(text, _, pick) ticks[text] = pick end
    option(holder, "Filter Debuffs").generator(nil, menu)
    assert(picks["Longer Than 5 Minutes"] and ticks["Only Dispellable Debuffs"], "choices, then the switch")
    picks["Longer Than 5 Minutes"]()
    assert(db.sizes.small.hideDebuffs == "300" and option(holder, "Filter Debuffs").get("Modern"):find("^Longer Than 5 Minutes"))
    db.sizes.small.hideDebuffs = nil
    size.set("Modern", "all")
    ui.editing = false
    edit.callbacks.exit()
    E.GetNumGroupMembers = function() return 8 end
end

-- a change made in Edit Mode while a fight paused its previews still goes to the picked Raid
-- Size (All Sizes), not to the live raid's size
do
    local previewing = ns.EditPreviewing
    ns.EditPreviewing = function() return false end   -- (the fight ended Edit Mode's previews)
    ui.editing = true                                  -- (Edit Mode itself still open)
    E.GetNumGroupMembers = function() return 40 end
    db.sizes = db.sizes or {}
    db.sizes.large = db.sizes.large or {}
    db.sizes.large.buffs = "INSIDE_TOP"
    ns.RaidFrames.SettingsView.buffs = "OFF"
    assert(db.buffs == "OFF" and db.sizes.large.buffs == nil, "All Sizes, not the 40-player size alone")
    ui.editing, ns.EditPreviewing = false, previewing
    E.GetNumGroupMembers = function() return 8 end
end

-- Health / Power Text read back what was picked, for every Raid Size: BarText.lua
-- reads its table raw, and the per-size view gave it nothing (7.1.3 to 7.1.9)
do
    local RF, BT = ns.RaidFrames, ns.BarText
    local was, wasSizes = db.barText, db.sizes
    db.barText = { health = { middle = { percent = true } } }
    local text = RF.PreviewCtx.TextDb()
    assert(text == db, "the raid table itself, not the per-size view")
    assert(BT.Slots(text, "health", "tile").middle.percent, "a saved pick reads back")
    -- a pick made while a Raid Size was being edited went into that size: merged back once
    db.barText = nil
    db.sizes = { large = { barText = { power = { middle = { value = true } } }, width = 70 } }
    RF.MergeSizeText(db)
    assert(db.barText and db.barText.power.middle.value and db.sizes.large.barText == nil and db.sizes.large.width == 70)
    assert(RF.SHARED.barText and RF.SHARED.healthText and RF.SHARED.powerText)
    db.barText, db.sizes = was, wasSizes
end

-- a write on the settings view lands in the saved settings, not on the view
do
    local view = rf.PreviewCtx.Settings()
    local was = rawget(db, "auditProbe")
    view.auditProbe = { 1 }
    assert(rawget(view, "auditProbe") == nil and db.auditProbe and db.auditProbe[1] == 1)
    db.auditProbe = was
end

-- Groups per Line: a new line of groups after that many, beside them in Rows,
-- below them in Columns; one line (8) is the old layout
do
    local RF = ns.RaidFrames
    -- (the raid in play is the 10-player size, which keeps its own values from the tests above: set aside)
    local own = db.sizes.small
    local ownWas = { own.sort, own.orientation, own.groupsPerLine, own.grow }
    own.sort, own.orientation, own.groupsPerLine, own.grow = nil, nil, nil, nil
    local was = { db.sort, db.orientation, db.groupsPerLine, db.grow }
    db.sort, db.orientation, db.groupsPerLine, db.grow = "GROUP", "ROWS", 8, "DOWN"
    option(holder, "Groups per Line").set("Modern", 8)   -- (a setter: the layout runs again)
    local function at(g) local _, _, _, x, y = g:GetPoint() return x, y end
    local x1, y1 = at(group1)
    local x2, y2 = at(group2)
    assert(x1 == x2 and y2 < y1, "one line: stacked")
    local oneLineW, oneLineH = holder:GetSize()
    option(holder, "Groups per Line").set("Modern", 1)
    assert(RF.PerLine() == 1)
    x1, y1 = at(group1)
    x2, y2 = at(group2)
    assert(y1 == y2 and x2 > x1, "Rows, 1 per line: the second group beside the first ")
    local w, h = holder:GetSize()
    assert(w > oneLineW and h < oneLineH, "the frame: wider, one group tall")
    -- as many lines as the raid size has groups: a 10-player raid makes two, not eight
    assert(RF.MaxGroups() == 2 and w > 1.9 * oneLineW and w < 2.5 * oneLineW, "two lines wide: " .. w .. " vs " .. oneLineW)
    option(holder, "Orientation").set("Modern", "COLUMNS")
    x1, y1 = at(group1)
    x2, y2 = at(group2)
    assert(x1 == x2 and y2 < y1, "Columns, 1 per line: the second group below the first ")
    -- Role and Class mix the groups: no lines, and no slider
    option(holder, "|cffffd100" .. ns.L["Raid"] .. "|r").set(nil, true)   -- (its section open: rows hide when closed)
    db.sort = "ROLE"
    assert(RF.PerLine() == 8 and option(holder, "Groups per Line").hidden(), "Group Order Role: hidden")
    db.sort = "GROUPTANK"
    assert(not option(holder, "Groups per Line").hidden(), "Group, Tanks First keeps Groups per Line")
    db.sort = "GROUPROLE"
    assert(not option(holder, "Groups per Line").hidden(), "Group, by Role too")
    db.sort = "GROUP"
    assert(not option(holder, "Groups per Line").hidden())
    -- at most two lines on screen: the slider starts at half the size's groups (10: 1, 25: 3, 40: 4)
    assert(option(holder, "Groups per Line").minValue == 1, "10 players: down to 1")
    local bigWas = db.sizes.large.groupsPerLine
    db.sizes.large.groupsPerLine = 1   -- (a 1 saved before the limit)
    ui.editing = true
    edit.callbacks.enter()
    option(holder, "Raid Size").set("Modern", "medium")
    assert(option(holder, "Groups per Line").minValue == 3, "25 players: down to 3")
    option(holder, "Raid Size").set("Modern", "large")
    assert(option(holder, "Groups per Line").minValue == 4, "40 players: down to 4")
    assert(RF.PerLine() == 4, "a saved 1 reads as 4 on 40 players")
    db.sizes.large.groupsPerLine = bigWas
    option(holder, "Raid Size").set("Modern", "small")
    ui.editing = false
    edit.callbacks.exit()
    db.sort, db.orientation, db.groupsPerLine, db.grow = was[1], was[2], was[3], was[4]
    own.sort, own.orientation, own.groupsPerLine, own.grow = ownWas[1], ownWas[2], ownWas[3], ownWas[4]
    ns.UnitFrames:Refresh()
end

-- Mirror Frame: rows fill from the right, the sample raid and the group numbers with them; columns never
do
    local own = db.sizes.small
    local keys = { "sort", "orientation", "groupsPerLine", "grow", "mirror" }
    local was, ownWas = {}, {}
    for _, key in ipairs(keys) do was[key], ownWas[key], own[key] = db[key], own[key], nil end
    db.sort, db.orientation, db.groupsPerLine, db.grow, db.mirror = "GROUP", "ROWS", 8, "DOWN", nil
    local function layout(value) option(holder, "Mirror Frame").set("Modern", value) end   -- (the layout runs again)
    layout(false)
    local point, _, _, x, y = group1:GetPoint()
    assert(point == "TOPLEFT" and group1:GetAttribute("point") == "LEFT", "off: from the left")
    local gap = group1:GetAttribute("xOffset")
    layout(true)
    local mirrored, _, _, mx, my = group1:GetPoint()
    assert(mirrored == "TOPRIGHT" and mx == -x and my == y, "the frame's right edge, the same height")
    assert(group1:GetAttribute("point") == "RIGHT" and group1:GetAttribute("xOffset") == -gap, "each player left of the last")
    assert(group1.Label:GetPoint() == "BOTTOMRIGHT", "the number over the first player")
    ui.editing = true
    edit.callbacks.enter()
    option(holder, "Raid Size").set("Modern", "small")
    local row = option(holder, "Mirror Frame")
    assert(row.get() == true and not row.hidden())
    option(holder, "Orientation").set("Modern", "COLUMNS")
    assert(row.hidden() and not ns.RaidFrames.Mirrored(), "columns have Growth Left")
    option(holder, "Orientation").set("Modern", "ROWS")
    row.set("Modern", false)
    assert(not ns.RaidFrames.Mirrored())
    ui.editing = false
    edit.callbacks.exit()
    for _, key in ipairs(keys) do db[key], own[key] = was[key], ownWas[key] end
    ns.UnitFrames:Refresh()
end

print("PASS: raid lifecycle, headers, tank targets, Edit Mode, combat deferral and Groups per Line")
