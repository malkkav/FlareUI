-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Grow From (Modules/CooldownManager.lua): where each shown frame of a Cooldown Manager viewer goes.
local SECRET = {}
issecretvalue = function(value) return value == SECRET end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
hooksecurefunc = function(object, method, hook)
    local original = object[method]
    object[method] = function(...)
        original(...)
        hook(...)
    end
end
C_CooldownViewer = {}
C_AddOns = { IsAddOnLoaded = function() return true end }
C_Timer = { After = function() end }
EventUtil = { ContinueOnAddOnLoaded = function(_, callback) callback() end }
GetCVarBool = function() return true end
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end

local ns = { modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }) }
assert(loadfile("Modules/CooldownManager.lua"))("FlareUI", ns)
local GrowPoint = ns.CooldownManager.GrowPoint

local function check(args, point, x, y)
    local gotPoint, gotX, gotY = GrowPoint(unpack(args))
    local label = table.concat({ tostring(args[1]), tostring(args[2]), tostring(args[5]), tostring(args[6]) }, " ")
    assert(gotPoint == point, label .. ": point " .. tostring(gotPoint))
    assert(math.abs(gotX - x) < 0.001 and math.abs(gotY - y) < 0.001, label .. ": offset " .. gotX .. ", " .. gotY)
end

-- (grow, i, count, step, horizontal, reversed); three frames, 40 wide with a gap of 4
-- a row: Blizzard's first frame is the left one
check({ "START", 1, 3, 44, true, false }, "TOPLEFT", 0, 0)
check({ "START", 3, 3, 44, true, false }, "TOPLEFT", 88, 0)
check({ "END", 1, 3, 44, true, false }, "TOPRIGHT", -88, 0)
check({ "END", 3, 3, 44, true, false }, "TOPRIGHT", 0, 0)
check({ "CENTER", 1, 3, 44, true, false }, "TOP", -44, 0)
check({ "CENTER", 2, 3, 44, true, false }, "TOP", 0, 0)
check({ "CENTER", 1, 2, 44, true, false }, "TOP", -22, 0)
-- reversed: the same places, the first frame on the right
check({ "START", 1, 3, 44, true, true }, "TOPLEFT", 88, 0)
check({ "END", 1, 3, 44, true, true }, "TOPRIGHT", 0, 0)
check({ "CENTER", 1, 3, 44, true, true }, "TOP", 44, 0)
-- a column: Blizzard's first frame is the bottom one
check({ "START", 1, 3, 44, false, false }, "TOPLEFT", 0, -88)
check({ "START", 3, 3, 44, false, false }, "TOPLEFT", 0, 0)
check({ "END", 1, 3, 44, false, false }, "BOTTOMLEFT", 0, 0)
check({ "CENTER", 1, 3, 44, false, false }, "LEFT", 0, -44)
-- the Tracked Bars (reversed on Top): the first bar at the chosen edge
check({ "START", 1, 3, 44, false, true }, "TOPLEFT", 0, 0)
check({ "START", 3, 3, 44, false, true }, "TOPLEFT", 0, -88)
check({ "END", 3, 3, 44, false, false }, "BOTTOMLEFT", 0, 88)
-- one frame alone sits on the edge
check({ "CENTER", 1, 1, 44, true, false }, "TOP", 0, 0)

-- The frames themselves, in Blizzard's order (CooldownViewer.lua RefreshLayout): every frame released
-- (its points cleared), acquired again, then one layout that gives each its slot, shown or hidden.
-- Icon Size 50%: Blizzard's padding is in the frames' own units, so the step stays 40 + 4.
ns.IsGamepadUI = function() return false end
local grow = { buffs = "CENTER" }
ns.db = { profile = { cooldownmanager = { enabled = true, movedFromAuras = true, grow = grow } } }

local viewer = { iconScale = 0.5, childXPadding = 4, isHorizontal = true, iconDirection = 1 }
local function Item(want)
    local item = { want = want, shown = want, point = {} }
    function item:IsShown() return self.shown end
    function item:UpdateShownState() self.shown = self.want end
    function item:GetWidth() return 40 end
    function item:GetHeight() return 40 end
    function item:GetPoint() return unpack(self.point) end
    function item:GetNumPoints() return self.point[1] and 1 or 0 end
    function item:ClearAllPoints() self.point = {} end
    function item:SetPoint(...) self.point = { ... } end
    return item
end
local a, b, c = Item(true), Item(false), Item(true)
local order = { a, b, c }
viewer.itemFramePool = { EnumerateActive = function()
    local i = 0
    return function() i = i + 1; return order[i] end
end }
function viewer:OnAcquireItemFrame() end
function viewer:Layout()
    for _, item in ipairs(order) do
        item:ClearAllPoints()
        item:SetPoint("TOPLEFT", self, "TOPLEFT", (item.layoutIndex - 1) * 44, 0)
    end
end
function viewer:RefreshLayout()
    for _, item in ipairs(order) do
        item:ClearAllPoints()
        item.layoutIndex = nil
    end
    for i, item in ipairs(order) do
        item.layoutIndex = i
        self:OnAcquireItemFrame(item)
    end
    for _, item in ipairs(order) do item:UpdateShownState() end   -- (RefreshData)
    self:Layout()
end
BuffIconCooldownViewer = viewer

local function at(item, point, x, label)
    assert(item.point[1] == point and math.abs(item.point[4] - x) < 0.001,
        label .. ": " .. tostring(item.point[1]) .. " " .. tostring(item.point[4]))
end
ns.CooldownManager:Init()
viewer:RefreshLayout()
at(a, "TOP", -22, "packed, first")
at(b, "TOPLEFT", 44, "hidden frame left alone")
at(c, "TOP", 22, "packed, second")

-- Blizzard shows a frame without a layout (its settings window opens): packed again
b.want = true
b:UpdateShownState()
at(a, "TOP", -44, "three shown, first")
at(b, "TOP", 0, "three shown, second")
at(c, "TOP", 44, "three shown, third")

-- (12-16, audit C2) an icon already where FlareUI put it is not moved again
do
    local moves, realSet = 0, a.SetPoint
    a.SetPoint = function(self, ...) moves = moves + 1 return realSet(self, ...) end
    b:UpdateShownState()   -- (a show with nothing changed: Arrange runs again)
    assert(moves == 0, "nothing moved: no new point")
    a.SetPoint = realSet
    at(a, "TOP", -44, "and still in place")
end

-- all shown from the left: Blizzard's own slots, at any Icon Size
grow.buffs = "START"
viewer:RefreshLayout()
at(a, "TOPLEFT", 0, "Left, first")
at(c, "TOPLEFT", 88, "Left, third")

-- a frame whose point cannot be read is not moved: it could not be given back
c.point = { SECRET, viewer, SECRET, SECRET, SECRET }
ns.CooldownManager:Refresh()
assert(c.point[1] == SECRET, "a frame with an unreadable point was moved")

-- Blizzard hands the frames out in another order: the only shown one, packed to the left edge from
-- slot 3, comes back in slot 1. Default then gives it slot 1, not the slot kept from before.
a.want, b.want = false, false
viewer:RefreshLayout()
at(c, "TOPLEFT", 0, "alone, packed left")
order = { c, a, b }
viewer:RefreshLayout()
grow.buffs = "blizzard"
ns.CooldownManager:Refresh()
at(c, "TOPLEFT", 0, "Default after a reshuffle")

-- back on Default: Blizzard's point again, but not over a place Blizzard has given since
grow.buffs = "CENTER"
viewer:RefreshLayout()
at(c, "TOP", 0, "packed again")
c:SetPoint("TOPLEFT", viewer, "TOPLEFT", 100, 0)
grow.buffs = "blizzard"
ns.CooldownManager:Refresh()
at(c, "TOPLEFT", 100, "Blizzard's newer place kept")

-- Essential and Utility: lines of Blizzard's length, each line that isn't full centred
local function line(args, point, x, y)
    local p, gx, gy = ns.CooldownManager.LinePoint(unpack(args))
    assert(p == point and math.abs(gx - x) < 0.001 and math.abs(gy - y) < 0.001, table.concat({ p, gx, gy }, " "))
end
-- five icons, four to a line: the fifth alone in the middle under them
line({ 1, 5, 4, 44, 44, true, false }, "TOP", -66, 0)
line({ 4, 5, 4, 44, 44, true, false }, "TOP", 66, 0)
line({ 5, 5, 4, 44, 44, true, false }, "TOP", 0, -44)
line({ 1, 4, 4, 44, 44, true, true }, "TOP", 66, 0)
-- columns: the next one to the right, centred in height
line({ 5, 6, 4, 44, 50, false, false }, "LEFT", 50, -22)
-- Rows Up: the first row on the bottom, the fifth alone above it; Columns Left: from the right
line({ 1, 5, 4, 44, 44, true, false, true }, "BOTTOM", -66, 0)
line({ 5, 5, 4, 44, 44, true, false, true }, "BOTTOM", 0, 44)
line({ 5, 6, 4, 44, 50, false, false, true }, "RIGHT", -50, -22)
-- the Tracked Bars' Sort By and Max Bars
do
    local bars = { childYPadding = 2, isHorizontal = false, iconDirection = 1 }
    local x, y, z = Item(true), Item(true), Item(true)
    local list = { x, y, z }
    for i, item in ipairs(list) do
        item.layoutIndex, item.alpha = i, 1
        function item:SetAlpha(v) self.alpha = v end
        item:SetPoint("TOPLEFT", bars, "TOPLEFT", 0, -(i - 1) * 42)
    end
    bars.itemFramePool = { EnumerateActive = function()
        local i = 0
        return function() i = i + 1; return list[i] end
    end }
    function bars:OnAcquireItemFrame() end
    function bars:Layout() end
    BuffBarCooldownViewer = bars
    local CM, db = ns.CooldownManager, ns.db.profile.cooldownmanager
    grow.bars = "START"
    local function row(item) return -item.point[5] / 42 end
    CM:Refresh()
    assert(row(x) == 0 and row(y) == 1 and row(z) == 2, "Blizzard's order")
    db.barSort = "newest"
    CM:Refresh()
    assert(row(z) == 0 and row(x) == 2, "Newest First: up together, Blizzard's last is the newest")
    -- one goes and comes back: the newest now
    x.want = false
    x:UpdateShownState()
    x.want = true
    x:UpdateShownState()
    CM:Refresh()
    assert(row(x) == 0 and row(z) == 1 and row(y) == 2)
    db.barSort = "oldest"
    CM:Refresh()
    assert(row(y) == 0 and row(x) == 2)
    -- Max Bars: the rest are unseen, and come back
    db.barMax = 2
    CM:Refresh()
    assert(y.alpha == 1 and z.alpha == 1 and x.alpha == 0)
    db.barMax = 20
    CM:Refresh()
    assert(x.alpha == 1)
    db.barMax = 1
    CM:Refresh()
    assert(z.alpha == 0)
    grow.bars = "blizzard"
    CM:Refresh()
    assert(x.alpha == 1 and z.alpha == 1, "Growth off: all there")
    LibStub = function() return { SettingType = { Dropdown = 1, Slider = 2 } } end
    local rows = CM.BarSettings()
    assert(rows[1].name == "Sort By" and rows[2].name == "Max Bars" and rows[1].hidden() and rows[2].hidden())
    grow.bars = "END"
    assert(not rows[1].hidden() and rows[1].get() == "oldest" and rows[2].get() == 1)
    rows[1].set(nil, "blizzard")
    rows[2].set(nil, 20)
    assert(db.barSort == "blizzard" and db.barMax == 20)
end

-- (johnivve, 7.1 / 7.1.1) From the Middle: centred on the box as the player left it in Edit Mode, away
-- from the edge Edit Mode pinned the viewer by
do
    local CM = ns.CooldownManager
    local function shift(args, x, y)
        local gx, gy = CM.LineShift(unpack(args))
        assert(math.abs(gx - x) < 0.001 and math.abs(gy - y) < 0.001, table.concat({ tostring(args[1]), gx, gy }, " "))
    end
    shift({ "TOPLEFT", 128, 216, true }, 44, 0)
    shift({ "RIGHT", 128, 216, true }, -44, 0)
    shift({ "CENTER", 128, 216, true }, 0, 0)
    shift({ "TOP", 128, 216, false }, 0, -44)
    shift({ "BOTTOMLEFT", 128, 216, false }, 0, 44)
    shift({ "TOPLEFT", 216, 216, true }, 0, 0)       -- a full line stays
    shift({ nil, 128, 216, true }, 0, 0)             -- a point that can't be read: no shift
    shift({ "LEFT", 216, 128, true }, -44, 0)        -- grown past the placed box: back toward the edge
    -- the viewer: 3 tracked (128 wide) of 5 columns, pinned by its left edge; only c shown now
    grow.buffs = "CENTER"
    viewer.iconLimit = 5
    function viewer:GetPoint() return "TOPLEFT", nil, "TOPLEFT", 0, 0 end
    function viewer:GetWidth() return 128 end
    function viewer:GetHeight() return 40 end
    CM:Refresh()
    assert(math.abs(c.point[4]) < 0.001, "never placed in Edit Mode: no shift")
    -- Edit Mode closes with the box 216 wide (the main's spells); now 128 (an alt's)
    function viewer:GetWidth() return 216 end
    CM.NotePlaced()
    assert(ns.db.profile.cooldownmanager.placed.BuffIconCooldownViewer.w == 216, "the box's size noted as Edit Mode closes")
    function viewer:GetWidth() return 128 end
    CM:Refresh()
    assert(c.point[1] == "TOP" and math.abs(c.point[4] - 44) < 0.001, "shifted half the missing length right")
    _G.EditModeManagerFrame = { IsEditModeActive = function() return true end }
    CM:Refresh()
    assert(math.abs(c.point[4]) < 0.001, "(johnivve 11-27) in Edit Mode the line sits in its box")
    _G.EditModeManagerFrame = nil
    function viewer:GetPoint() return "CENTER", nil, "CENTER", 0, 0 end
    CM:Refresh()
    assert(math.abs(c.point[4]) < 0.001, "pinned by its centre: as before")
    viewer.iconLimit, viewer.GetPoint, viewer.GetWidth, viewer.GetHeight = nil, nil, nil, nil
end

-- (gerudoku 12-23) Essential and Utility: Up, Down, Left and Right too, each line packed from its own edge
do
    local CM = ns.CooldownManager
    local function edge(args, point, x, y)
        local gp, gx, gy = CM.EdgePoint(unpack(args))
        assert(gp == point and math.abs(gx - x) < 0.001 and math.abs(gy - y) < 0.001, table.concat({ gp, gx, gy }, " "))
    end
    -- (grow, i, count, stride, step, lineStep, horizontal, reversed); five icons in lines of three
    edge({ "END", 1, 5, 3, 44, 50, false, false }, "BOTTOMLEFT", 0, 0)
    edge({ "END", 3, 5, 3, 44, 50, false, false }, "BOTTOMLEFT", 0, 88)
    edge({ "END", 5, 5, 3, 44, 50, false, false }, "BOTTOMLEFT", 50, 44)
    edge({ "START", 4, 5, 3, 44, 50, false, true }, "TOPLEFT", 50, 0)
    edge({ "START", 5, 5, 3, 44, 50, true, false }, "TOPLEFT", 44, -50)
    edge({ "END", 5, 5, 3, 44, 50, true, false }, "TOPRIGHT", 0, -50)
    -- the fixed edge stays where it was placed: (grow, pinned point, size now, size placed, horizontal)
    local function shift(args, x, y)
        local gx, gy = CM.EdgeShift(unpack(args))
        assert(math.abs(gx - x) < 0.001 and math.abs(gy - y) < 0.001, table.concat({ tostring(args[2]), gx, gy }, " "))
    end
    shift({ "END", "TOPLEFT", 216, 128, false }, 0, 88)      -- one more spell: up, not down
    shift({ "END", "BOTTOM", 216, 128, false }, 0, 0)
    shift({ "END", "CENTER", 216, 128, false }, 0, 44)
    shift({ "START", "TOP", 216, 128, false }, 0, 0)
    shift({ "START", "BOTTOM", 216, 128, false }, 0, -88)
    shift({ "START", "RIGHT", 216, 128, true }, 88, 0)
    shift({ "END", "LEFT", 216, 128, true }, -88, 0)
    shift({ "END", nil, 216, 128, false }, 0, 0)
    -- the choices, named by the way the icons stand
    LibStub = function() return { SettingType = { Dropdown = 1, Slider = 2 } } end
    local function names(key)
        local list = {}
        for _, v in ipairs(CM.GrowSetting(key).values()) do list[#list + 1] = v.text .. "=" .. v.value end
        return table.concat(list, ",")
    end
    _G.EssentialCooldownViewer = { isHorizontal = false }
    assert(names("essential") == "Blizzard=blizzard,Down=START,Up=END,From the Middle=CENTER,From the Middle, Columns Left=CENTER_UP", names("essential"))
    _G.EssentialCooldownViewer.isHorizontal = true
    assert(names("essential"):find("Right=START,Left=END", 1, true) and names("bars") == "Blizzard=blizzard,Down=START,Up=END")
    assert(names("buffs"):find("From the Middle=CENTER$"))
    -- a column of three pinned by its top, placed with two: the first icon stays, the third goes on top
    local items = { Item(true), Item(true), Item(true) }
    for i, item in ipairs(items) do item.layoutIndex = i; item.point = { "TOPLEFT", nil, "TOPLEFT", 0, 0 } end
    local column = { isHorizontal = false, iconDirection = 1, childXPadding = 4, childYPadding = 4, iconLimit = 5, stride = 5 }
    function column:GetPoint() return "TOP" end
    function column:GetWidth() return 40 end
    function column:GetHeight() return 128 end
    column.itemFramePool = { EnumerateActive = function() local i = 0 return function() i = i + 1 return items[i] end end }
    _G.EssentialCooldownViewer = column
    ns.db.profile.cooldownmanager.placed.BuffIconCooldownViewer = nil
    ns.db.profile.cooldownmanager.placed.EssentialCooldownViewer = { w = 40, h = 84 }
    grow.essential = "END"
    CM:Refresh()
    assert(items[1].point[1] == "BOTTOMLEFT" and items[1].point[5] == 44 and items[3].point[5] == 132, tostring(items[1].point[5]))
    grow.essential, _G.EssentialCooldownViewer = nil, nil
end

print("PASS: Cooldown Manager Grow From")
