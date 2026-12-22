-- Raid frames' Max Buffs and Max Debuffs, on the real tile kit and recorded aura containers: unset keeps the place's grid,
-- a set number shows that many in rows of three, per Raid Size; the main tanks have their own.
local ui, ns, unit, edit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local E = ui.env
E.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
E.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
E.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local Widget = getmetatable(E.UIParent)
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.raid
db.buffs, db.debuffs, db.dispels = "INSIDE_BOTTOMLEFT", "INSIDE_TOPRIGHT", "OFF"
db.mainTanks.enabled = true
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
unit.raid2 = { name = "Yana", class = "PRIEST", level = 60, health = 80, power = 60, role = "HEALER" }
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
-- the tiles laid out at login: one of the raid's own is read below
local Tile, laid = ns.PartyFrames.Tile, {}
local Layout = Tile.Layout
Tile.Layout = function(f, ...)
    if f.ctx and not f.sample then laid[#laid + 1] = f end
    return Layout(f, ...)
end
rf:Init()
ui:emit("PLAYER_REGEN_ENABLED")
while #ui.timers > 0 do ui:flushTimers() end

Tile.Layout = Layout
local view = rf.SettingsView
local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
local tile, tank
for _, f in ipairs(laid) do
    if f.AuraPos and f.AuraPos.INSIDE_TOP and not f.ctx.hostile and f.ctx.Settings().insideAmount then
        if f.ctx.Settings().buffs == "INSIDE_BOTTOMLEFT" then tile = tile or f else tank = tank or f end
    end
end
assert(tile and tank, "a raid tile and a main tank's, with aura containers")
E.GetNumGroupMembers = function() return 8 end
Tile.SetUnit(tile, "raid1")
Tile.SetUnit(tank, "raid2")
local function Shown(place, f)
    f = f or tile
    Tile.Layout(f)
    local n = 0
    for _, group in pairs(f.AuraPos[place].container.groups or {}) do
        if group.enabled then n = math.max(n, group.maxFrameCount) end
    end
    return n
end
local function Line(place) local v = tile.AuraPos[place].container.lineSize; return type(v) == "table" and v[1] or v end
local function Settle() rf:Refresh() while #ui.timers > 0 do ui:flushTimers() end end

Settle()
assert(Shown("INSIDE_BOTTOMLEFT") == 3 and Shown("INSIDE_TOPRIGHT") == 3, "unset: three each, as before")
local line = Line("INSIDE_BOTTOMLEFT")
db.buffAmount = 8
Settle()
assert(Shown("INSIDE_BOTTOMLEFT") == 8, "eight buffs: " .. Shown("INSIDE_BOTTOMLEFT"))
assert(Line("INSIDE_BOTTOMLEFT") == line, "still three to a row")
assert(Shown("INSIDE_TOPRIGHT") == 3, "the debuffs keep their three")
-- the main tanks follow the raid's until they have their own
assert(Shown("INSIDE_LEFT", tank) == 8 and Shown("INSIDE_RIGHT", tank) == 3)
db.mainTanks.buffAmount = 5
Settle()
assert(Shown("INSIDE_LEFT", tank) == 5 and Shown("INSIDE_BOTTOMLEFT") == 8, "the tanks' own number")
db.mainTanks.buffAmount = nil
-- the debuffs' own number, apart from the buffs'
db.debuffAmount = 6
Settle()
assert(Shown("INSIDE_TOPRIGHT") == 6 and Shown("INSIDE_BOTTOMLEFT") == 8 and Shown("INSIDE_RIGHT", tank) == 6)
db.mainTanks.debuffAmount = 2
Settle()
assert(Shown("INSIDE_RIGHT", tank) == 2 and Shown("INSIDE_TOPRIGHT") == 6, "the tanks' own debuffs")
db.debuffAmount, db.mainTanks.debuffAmount = nil, nil
Settle()
assert(Shown("INSIDE_TOPRIGHT") == 3)
db.buffAmount = 40
Settle()
assert(Shown("INSIDE_BOTTOMLEFT") == ns.PartyFrames.INSIDE_MAX and ns.PartyFrames.INSIDE_MAX == 10, "never past ten")
db.buffs, db.buffAmount = "INSIDE_TOP", 2
Settle()
assert(Shown("INSIDE_TOP") == 2, "a place across the frame: no more than Max Buffs")
db.buffs, db.buffAmount = "INSIDE_BOTTOMLEFT", nil

-- the row: all Raid Sizes or one, and a reset clears it
local holder = E.FlareUI_Raid
ui.editing = true
edit.callbacks.enter()
option(holder, "Raid Size").set("Modern", "all")
local max = option(holder, "Max Buffs")
assert(max.get() == 3 and max.minValue == 1 and max.maxValue == 10)
max.set("Modern", 6)
assert(db.buffAmount == 6 and max.get() == 6)
option(holder, "Raid Size").set("Modern", "large")
max.set("Modern", 4)
assert(db.sizes.large.buffAmount == 4 and db.buffAmount == 6, "one Raid Size alone")
option(holder, "Raid Size").set("Modern", "all")
max.set("Modern", max.default, true)
assert(db.buffAmount == nil and db.sizes.large.buffAmount == nil and max.get() == 3, "a reset clears every size")
local maxDebuffs = option(holder, "Max Debuffs")
assert(maxDebuffs.get() == 3 and maxDebuffs.minValue == 1 and maxDebuffs.maxValue == 10)
maxDebuffs.set("Modern", 7)
assert(db.debuffAmount == 7 and maxDebuffs.get() == 7 and max.get() == 3, "each its own")
maxDebuffs.set("Modern", maxDebuffs.default, true)
assert(db.debuffAmount == nil and maxDebuffs.get() == 3)
view.buffAmount = 5
assert(db.buffAmount == 5)
view.buffAmount = nil

-- the Edit Mode samples follow the slider: that many on every sample, in rows of three
local samples, tankSamples = {}, {}
Tile.Layout = function(f, ...)
    if f.sample then
        if f.ctx.Settings().buffs == "INSIDE_BOTTOMLEFT" then samples[f] = true else tankSamples[f] = true end
    end
    return Layout(f, ...)
end
local function Buffs(f)
    local list = {}
    for _, b in ipairs(f.previewAuras or {}) do
        local point, _, _, x, y = b:GetPoint(1)
        if b:IsShown() and point == (samples[f] and "BOTTOMLEFT" or "LEFT") then list[#list + 1] = { x = x, y = y } end
    end
    return list
end
db.debuffs = "OFF"
max.set("Modern", 8)
Settle()
local some = next(samples)
assert(some, "raid samples drawn")
for f in pairs(samples) do assert(#Buffs(f) == 8, "eight on every sample: " .. #Buffs(f)) end
local b = Buffs(some)
assert(b[1].y == b[3].y and b[4].y > b[1].y and b[7].y > b[4].y, "rows of three, upwards from the bottom")
assert(b[4].x == b[1].x and b[2].x > b[1].x and b[8].x == b[2].x, "each row starts at the same side")
-- a middle place (the main tanks'): the rows are centred on it
local tankSample = assert(next(tankSamples), "main tank samples drawn")
b = Buffs(tankSample)
assert(#b == 8 and b[1].y > b[4].y and b[4].y == 0 and b[7].y == -b[1].y, "three rows around the middle")
max.set("Modern", 4)
Settle()
for f in pairs(samples) do assert(#Buffs(f) == 4, "fewer again: the rest hide") end
max.set("Modern", max.default, true)
Settle()
local most = 0
for f in pairs(samples) do most = math.max(most, #Buffs(f)) end
assert(most > 0 and most <= 3, "unset: the sample's own one or two")
-- the debuffs the same, downwards from the top right
db.debuffs = "INSIDE_TOPRIGHT"
maxDebuffs.set("Modern", 5)
Settle()
for f in pairs(samples) do
    local list = {}
    for _, icon in ipairs(f.previewAuras) do
        local point, _, _, x, y = icon:GetPoint(1)
        if icon:IsShown() and point == "TOPRIGHT" then list[#list + 1] = { x = x, y = y } end
    end
    assert(#list == 5 and list[4].y < list[1].y and list[2].x < list[1].x and list[4].x == list[1].x, "five debuffs, two rows")
end
maxDebuffs.set("Modern", maxDebuffs.default, true)
Tile.Layout = Layout
ui.editing = false
edit.callbacks.exit()

print("PASS: raid Max Buffs and Max Debuffs: three until set, rows of three, ten at most, per Raid Size, tanks apart, Edit Mode samples")
