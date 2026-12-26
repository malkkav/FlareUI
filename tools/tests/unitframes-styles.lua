local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true,
    simplePet = false, simpleTargetOf = true,
    units = {
        player = { enabled = true, width = 240, height = 52, powerHeight = 12, showLevel = true, portrait = "class" },
        target = { enabled = false, width = 210, height = 48, powerHeight = 0, mirror = true, portrait = "none" },
        pet = { enabled = true, width = 90 },
    },
    layouts = { Main = {} },
    party = { size = {}, auras = {}, enabled = false },
    boss = { enabled = true },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
local UF, Ring = ns.UnitFrames, ns.UFRing
assert(not UF.CreateSample(env.UIParent, "missing"))

-- All three preview cards use the real geometry and may be drawn in a fight. Saved settings
-- remain untouched, including explicit zero power, while preview-only scale and masks change.
local player = UF.CreateSample(env.UIParent, "player")
local target = UF.CreateSample(env.UIParent, "target")
local pet = UF.CreateSample(env.UIParent, "pet")
local addon = assert(UF.DrawSample(player, "addon"))
assert(addon.width == 240 and addon.height == 52 and addon.left == 0)
assert(player.Power:IsShown() and player.HealthText:GetText() ~= "" and player.Name:GetText() == "Juniper Vale")
assert(player.Portrait:IsShown() and player.Portrait.Tex:GetAtlas())
assert(UF.DrawSample(target, "addon").width == 210 and not target.Power:IsShown())
assert(target.Health:GetReverseFill() and not target.Portrait:IsShown())

ui.combat = true
local flare = assert(UF.DrawSample(player, "flareui", { preset = true, noClassColor = true }))
assert(flare.left > 0 and flare.top > 0 and player.RingFrame:IsShown())
assert(player.Portrait.ringMasked and player.RingFrame.Art:GetTexture():find("Frames.Ring"))
assert(player.RaidIcon:GetParent() == player.RingFrame.Icons)
assert(player.Health.barColor[2] > player.Health.barColor[1], "preview can demonstrate the ordinary health colour")

local forever = assert(UF.DrawSample(player, "forever", { preset = true }))
assert(forever.left > 0 and player.PlateFrame:IsShown())
assert(not player.Border:IsShown() and player.RingFrame.hasArt)
assert(player.Name:GetPoint() == "LEFT" and player.btStyle == "plate")
assert(player.HealthTextMid:GetText():find("%", 1, true) and not player.HealthTextMid:GetText():find("24000", 1, true),
    "the Forever Style card shows what a new player gets: a percent in the middle")
assert(#player.PlateFrame.pieces == 28 and not player.PlateFrame.Strip:IsShown())
-- the rims are in front of the bars and behind the texts, over each slot's wood
do
    local plate, level = player.PlateFrame, player:GetFrameLevel()
    assert(plate.Front:GetFrameLevel() == level + 4 and player.Health:GetFrameLevel() < level + 4
        and player.Overlay:GetFrameLevel() > level + 4, "bars, rims, texts")
    for _, piece in ipairs(plate.pieces) do
        assert(piece.parent == plate.Front and piece:GetTexture():find("Frames.Plate"))
        for _, uv in ipairs({ piece:GetTexCoord() }) do assert(uv >= 0 and uv <= 1) end
    end
    local function box(region)
        local t = {}
        for i = 1, region:GetNumPoints() do
            local point, _, _, x, y = region:GetPoint(i)
            t[point] = { x, y }
        end
        return t.TOPLEFT[1], t.TOPLEFT[2], t.BOTTOMRIGHT[1], t.BOTTOMRIGHT[2]
    end
    for i, bar in ipairs({ player.Health, player.Power }) do
        local a, b = { box(bar) }, { box(plate.backs[i + 1]) }
        for k = 1, 4 do assert(a[k] == b[k], "the wood is as big as its bar") end
        assert(plate.backs[i + 1]:IsShown())
    end
    assert(plate.backs[1]:IsShown() and not plate.backs[4]:IsShown(), "no second power slot")
end
-- an addon's icon on the portrait (MiniAuras: the portrait's level + 10, and 13 above that) stays under the level disc,
-- the PvP crest and the small icons while it is registered (iPulse 12-23)
do
    local api, ring, level = UF.PortraitAPI, player.RingFrame, player:GetFrameLevel()
    local function levels() return ring.Icons:GetFrameLevel() - level, ring.Disc:GetFrameLevel() - level, ring.PvP:GetFrameLevel() - level end
    local sample, unit = player.fuiSample, player.fuiUnit
    player.fuiSample, player.fuiUnit = nil, "player"
    Ring.SetLevels(player)
    local a, b, c = levels()
    assert(a == 12 and b == 13 and c == 14, "no addon: as before")
    api.callbacks.test = function() end
    Ring.SetLevels(player)
    a, b, c = levels()
    local icon = player.Portrait:GetFrameLevel() - level + 23
    assert(icon < a and a < b and b < c, "over the addon's icon, in the same order")
    assert(ring:GetFrameLevel() == level + 10 and player.Portrait:GetFrameLevel() == level + 9)
    player.fuiUnit = "pet"
    assert(Ring.IconLift(player) == 0, "only the frames the lookup has")
    player.fuiUnit, api.callbacks.test = "player", nil
    -- registered in a fight: the levels wait for its end
    local was = ui.combat
    ui.combat = true
    Ring.RefreshLevels()
    assert(Ring.levelsPending)
    ui.combat = false
    Ring.RefreshLevels()
    assert(not Ring.levelsPending)
    ui.combat = was
    Ring.SetLevels(player)
    assert(select(2, levels()) == 13, "back when it leaves")
    player.fuiSample, player.fuiUnit = sample, unit
end
-- your own name box has no glow, with Class Colours on too
do
    local on, sample, unit = ns.ClassColorsOn, player.fuiSample, player.fuiUnit
    ns.ClassColorsOn = function() return true end
    player.fuiSample, player.fuiUnit = nil, "player"
    player.PlateFrame.Strip:Show()
    ns.UFRing.UpdatePlate(player)
    assert(not player.PlateFrame.Strip:IsShown())
    -- Class Colour Name Box: your class colour there, off a fight
    db.units.player.nameBoxClass = true
    ns.UFRing.UpdatePlate(player)
    assert(player.PlateFrame.Strip:IsShown(), "Class Colour Name Box shows your class colour")
    db.units.player.nameBoxClass = nil
    ns.UFRing.UpdatePlate(player)
    assert(not player.PlateFrame.Strip:IsShown(), "off again: empty, as Blizzard's")
    ns.ClassColorsOn, player.fuiSample, player.fuiUnit = on, sample, unit
end
-- a target's name box: class colour with Class Colours, or with Class Colour Name Box alone;
-- with both off, the reaction colour (as before: the new switch is off by default)
do
    local on, sample, unit = ns.ClassColorsOn, player.fuiSample, player.fuiUnit
    local exists, isPlayer, sel = env.UnitExists, env.UnitIsPlayer, env.UnitSelectionColor
    local K = ns.UnitFrames.Kit
    local health = K.GetHealthColor
    env.UnitExists = function() return true end
    env.UnitIsPlayer = function() return true end
    env.UnitSelectionColor = function() return 1, 0, 0 end
    K.GetHealthColor = function() return 0, 0, 1 end      -- the class colour
    db.units.target = db.units.target or {}
    player.fuiSample, player.fuiUnit = nil, "target"
    local strip = player.PlateFrame.Strip
    local seen, setColour = nil, strip.SetVertexColor
    strip.SetVertexColor = function(self, r, g, b, ...) seen = r .. "," .. g .. "," .. b; if setColour then return setColour(self, r, g, b, ...) end end
    local function colour() return seen end
    local classOn = false
    ns.ClassColorsOn = function() return classOn end
    ns.UFRing.UpdatePlate(player)
    assert(colour() == "1,0,0", "both off: reaction colour, as before")
    classOn = true
    ns.UFRing.UpdatePlate(player)
    assert(colour() == "0,0,1", "Class Colours on: class colour, as before")
    classOn, db.units.target.nameBoxClass = false, true
    ns.UFRing.UpdatePlate(player)
    assert(colour() == "0,0,1", "Class Colour Name Box alone: class colour")
    db.units.target.nameBoxClass = nil
    strip.SetVertexColor = setColour
    env.UnitExists, env.UnitIsPlayer, env.UnitSelectionColor, K.GetHealthColor = exists, isPlayer, sel, health
    ns.ClassColorsOn, player.fuiSample, player.fuiUnit = on, sample, unit
end
assert(not db.units.player.plateScale and not db.units.player.classColor and not ns.UFSample)

assert(UF.DrawSample(player, "addon").width == 240)
assert(not player.PlateFrame:IsShown() and not player.RingFrame:IsShown() and not player.Portrait.ringMasked)
assert(player.Border:IsShown() and player.RaidIcon:GetParent() == player.Overlay)
assert(UF.DrawSample(pet, "addon").width == 90)

-- The happiness face beside the pet frame is as tall as the health bar, never smaller than before;
-- mid health bar it keeps its share of the bar.
pet.Happiness = env.CreateFrame("Frame", nil, pet)
local function faceHeight(style, barHeight, place)
    pet.Health.height = barHeight
    db.units.pet.icons = place and { happiness = { place = place } } or nil
    UF.DrawSample(pet, style)
    return pet.Happiness:GetHeight()
end
assert(faceHeight("addon", 27) == 27 and faceHeight("addon", 27, "LEFT") == 27)
assert(faceHeight("addon", 6) >= 14, "a thin bar keeps the least size")
local mid = faceHeight("addon", 27, "CENTER")
assert(mid == faceHeight("addon", 60, "CENTER"), "mid health bar follows the bar's set height")
db.units.pet.icons = nil
pet.Happiness = nil

-- The portrait, its dark disc, the tint and the bars' hole are centred on the painted ring, which is
-- not the ring box's middle: further out from the bars and lower, mirrored with the ring. The portrait's
-- edge stays under the rim (the painted opening is 26.2 art pixels in radius, the rim ends at 32.3).
for _, style in ipairs({ "flareui", "forever" }) do
    for _, f in ipairs({ player, target }) do
        assert(UF.DrawSample(f, style, { preset = true }))
        local ring = f.RingFrame
        local art = ring:GetWidth() / 61.8
        local point, relative, relPoint, x, y = ring.Centre:GetPoint()
        local out = Ring.Side(f) == "LEFT" and -1 or 1
        assert(point == "CENTER" and relative == ring and relPoint == "CENTER" and ring.Centre:GetWidth() == ring:GetWidth())
        assert(math.abs(x - out * Ring.PAINTED.out * art) < 0.01 and math.abs(y + Ring.PAINTED.down * art) < 0.01, style)
        for _, region in ipairs({ f.Portrait, ring.PortraitBack, ring.TintMask }) do
            local p, rel, rp, rx, ry = region:GetPoint()
            assert(p == "CENTER" and rel == ring.Centre and rp == "CENTER" and (rx or 0) == 0 and (ry or 0) == 0)
        end
        local radius = f.Portrait:GetWidth() / 2 / art
        assert(radius > 26.2 and radius < 32.3, "the rim covers the portrait's edge")
        assert(ring.TintMask:GetWidth() / 2 / art >= 32.3, "the tint reaches the rim's outer edge")
        -- the ring's own picture, on the same centre: flipped with the side, 128 art pixels wide
        assert(select(2, ring.Art:GetPoint()) == ring.Centre and math.abs(ring.Art:GetWidth() / art - 128) < 0.01)
        local u1, u2 = ring.Art:GetTexCoord()
        assert((u1 > u2) == (out < 0), "flipped on the left")
        if style == "flareui" then
            -- the painted circle stands on the bars' middle, however far off it its elements are placed from
            local _, _, _, rx, ry = ring:GetPoint()
            assert(math.abs(ry + y) < 0.01, "level with the bars")
            local r, half = ring:GetWidth() / 2, f:GetHeight() / 2
            assert(math.abs((rx + x) * out - (math.sqrt(r * r - half * half) - 4)) < 0.01, "the bars' corners meet the rim")
        end
    end
end

-- Switching styles preserves per-frame enablement and shared settings while remembering the
-- frame sizes and pet positions for the setup that owns each of them.
db.layouts.Main.pet = { point = "BOTTOM", x = 12 }
db.resource = { enabled = true }
Ring.SetStyle("flareui")
assert(Ring.Style() == "flareui" and db.styleProfiles.usual.units.player.width == 240)
assert(db.units.player.enabled and not db.units.target.enabled and db.units.pet.enabled and db.resource.enabled)
assert(Ring.PetStyled() and not Ring.TargetOfStyled() and db.petSetup == "styled")
assert(db.units.pet.width ~= 90)
db.layouts.Main = { pet = { point = "TOP", x = 23 } }
db.units.player.width = 303
db.simplePet = true
assert(not Ring.PetStyled() and db.units.pet.width == 90)
db.simplePet = false
assert(Ring.PetStyled() and db.layouts.Main.pet.x == 23)
-- a layout with no pet spot of its own reads the home layout's (ProfileLayout.lua): switching the pet
-- frame's kind must not save that spot as its own
db.layouts.Other = setmetatable({}, { __index = function(_, key) return db.layouts.Main[key] end })
db.simplePet = true
assert(not Ring.PetStyled())
db.simplePet = false
assert(Ring.PetStyled() and db.layouts.Main.pet.x == 23)
assert(rawget(db.layouts.Other, "pet") == nil, "the other layout still follows the home layout")
db.layouts.Other = nil
-- (UF-3) the sizes and Scale a layout keeps for the pet belong to its setup too
db.units.pet.width = 170
db.layouts.Main.values = { ["pet:width"] = 170, petScale = 1.2, ["player:width"] = 303 }
db.simplePet = true
assert(not Ring.PetStyled())
local kept = db.layouts.Main.values
assert(kept["pet:width"] == nil and kept.petScale == nil and kept["player:width"] == 303, "put away with the styled pet")
kept["pet:width"] = 90
db.simplePet = false
assert(Ring.PetStyled() and kept["pet:width"] == 170 and kept.petScale == 1.2, "and back with it")
db.simplePet = true
assert(not Ring.PetStyled() and kept["pet:width"] == 90, "the simple one's own size")
db.simplePet = false
assert(Ring.PetStyled())
-- saved by 7.4.5, which kept one size for both: the first switch back leaves the layout its size
db.petSizes = nil
db.layouts.Main.values = { ["pet:width"] = 210 }
db.simplePet = true
assert(not Ring.PetStyled() and db.layouts.Main.values["pet:width"] == 210, "the resized pet keeps its size")
db.simplePet = false
assert(Ring.PetStyled() and db.layouts.Main.values["pet:width"] == 210)
db.layouts.Main.values = nil

Ring.SetStyle("forever")
assert(Ring.Style() == "forever" and Ring.GetPlateScale("player") == 130)
Ring.SetPlateScale("player", 110)
assert(Ring.GetPlateScale("player") == 110 and db.units.player.ringSize == 68)
Ring.SetStyle("addon")
assert(Ring.Style() == "addon" and db.units.player.width == 240 and db.layouts.Main.pet.x == 12)
Ring.SetStyle("flareui")
assert(db.units.player.width == 303 and db.layouts.Main.pet.x == 23)
Ring.SetStyle("forever")
assert(Ring.GetPlateScale("player") == 110 and not db.units.target.enabled and db.resource.enabled)
-- Edit Mode's box round the whole frame: the portrait (left, taller) and the level disc
-- (below) inside it; back on the frame outside Edit Mode
do
    local LEM = env.LibStub("FlareEditMode")
    local function Rect(l, r, t, b, shown)
        return { GetLeft = function() return l end, GetRight = function() return r end, GetTop = function() return t end,
            GetBottom = function() return b end, IsShown = function() return shown ~= false end }
    end
    local f = Rect(100, 340, 500, 448)
    f.RingFrame = Rect(0, 0, 0, 0)
    f.RingFrame.Hit = Rect(40, 110, 515, 445)         -- the portrait, left of the bars and taller
    f.RingFrame.DiscHit = Rect(60, 84, 452, 428)      -- the level disc, under it
    local points, all
    local selection = { ClearAllPoints = function() points, all = {}, nil end,
        SetPoint = function(_, ...) points[#points + 1] = { ... } end, SetAllPoints = function(_, to) all = to end }
    local frames, editing, saved = LEM.frameSelections, LEM.IsInEditMode, nil
    LEM.frameSelections = { [f] = selection }
    LEM.IsInEditMode = function() return true end
    Ring.FitSelection(f)
    assert(points[1][1] == "TOPLEFT" and points[1][4] == -60 and points[1][5] == 15, "out to the portrait's left and top")
    assert(points[2][1] == "BOTTOMRIGHT" and points[2][4] == 0 and points[2][5] == -20, "down to the disc's bottom")
    LEM.IsInEditMode = function() return false end
    Ring.FitSelection(f)
    assert(all == f and #points == 0, "outside Edit Mode: on the frame alone")

    -- the party, boss and flag carrier tiles: one box, on their holder, round every portrait and disc
    local after, waiting = env.C_Timer.After, {}
    env.C_Timer.After = function(_, fn) waiting[#waiting + 1] = fn end
    local function Run() local list = waiting; waiting = {}; for _, fn in ipairs(list) do fn() end end
    local holder, onSize = Rect(100, 300, 500, 300), nil
    holder.HookScript = function(_, _, fn) onSize = fn end
    local function Tile(top, shown, side)
        local tile = Rect(100, 300, top, top - 60, shown)
        tile.GetParent = function() return holder end
        tile.RingFrame = Rect(0, 0, 0, 0)
        if side == "left" then
            tile.RingFrame.Hit, tile.RingFrame.DiscHit = Rect(45, 110, top + 5, top - 65), Rect(50, 80, top - 50, top - 75)
        else
            tile.RingFrame.Hit, tile.RingFrame.DiscHit = Rect(290, 355, top + 5, top - 65), Rect(330, 360, top - 50, top - 75)
        end
        return tile
    end
    local one, two, gone = Tile(500, true, "left"), Tile(380, true, "left"), Tile(900, false, "left")
    LEM.frameSelections = { [holder] = selection }
    LEM.IsInEditMode = function() return true end
    for _, tile in ipairs({ one, two, gone }) do Ring.FitSelection(tile) end
    assert(#waiting == 1, "once for all its tiles")
    Run()
    assert(points[1][2] == holder and points[1][4] == -55 and points[1][5] == 5, "out to the portraits' left and top")
    assert(points[2][4] == 0 and points[2][5] == 0, "the last disc ends inside the holder; a hidden tile doesn't count")
    two.RingFrame.DiscHit = Rect(50, 80, 300, 280)
    onSize(holder)
    Run()
    assert(points[2][5] == -20, "again when the holder changes size")
    for _, tile in ipairs({ one, two }) do tile.IsShown = function() return false end end
    local boss = Tile(500, true, "right")
    Ring.FitSelection(boss)
    Run()
    assert(points[1][4] == 0 and points[2][4] == 60, "the bosses' portraits, on the right")
    LEM.IsInEditMode = function() return false end
    Ring.FitSelection(boss)
    Run()
    assert(all == holder and #points == 0, "outside Edit Mode: on the holder alone")
    env.C_Timer.After = after
    LEM.frameSelections, LEM.IsInEditMode = frames, editing
end

-- Malkkav's setups: a style's own values over its preset; a new profile's Forever Style drops what only
-- FlareUI Style's setup sets, so it starts exactly as his Forever setup
do
    local setup = Ring.STYLE_SETUP
    assert(setup.flareui.units.player and setup.forever.units.player, "both styles have a setup")
    for _, style in pairs(setup) do
        for _, unit in ipairs({ "pet", "targettarget", "focustarget" }) do
            local own = style.units[unit]
            assert(not (own and (own.width or own.height or own.plateScale)), unit .. ": sizes follow the player frame")
        end
    end
    local probe = { units = { focus = {}, player = {} } }
    Ring.ApplySetup(probe, "flareui")
    local onlyFlareUI
    for key, value in pairs(setup.flareui.units.focus) do
        assert(type(value) == "table" or probe.units.focus[key] == value)
        if type(value) ~= "table" and setup.forever.units.focus[key] == nil then onlyFlareUI = key end
    end
    Ring.ClearFlareUISetupOnly(probe)
    Ring.ApplySetup(probe, "forever")
    assert(probe.units.focus.width == setup.forever.units.focus.width, "Forever Style's own values")
    if onlyFlareUI then assert(probe.units.focus[onlyFlareUI] == nil, onlyFlareUI .. ": back to the default") end
end
print("PASS: unit frame previews render all three styles and style switching preserves each setup")
