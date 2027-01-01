local _, ns = ...
local L = ns.L

--------------------------------------------------
-- RAID FRAMES
-- Raid tiles on the party frames' Raid-Style tile kit; secure group headers hand out the units (the
-- roster can change in combat) and a restricted snippet places the groups. Also the main tank frames.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.RaidFrames = ns.RaidFrames or {}
local RF = ns.RaidFrames
ns.modules["RaidFrames"] = RF

LibStub("AceEvent-3.0"):Embed(RF)

--------------------------------------------------
-- 2. UPVALUES / CONSTANTS
--------------------------------------------------
local pairs, ipairs, pcall, type = pairs, ipairs, pcall, type
local math_floor, math_ceil = math.floor, math.ceil
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local LEM = LibStub("FlareEditMode")
local K = ns.UnitFrames and ns.UnitFrames.Kit
local PF = ns.PartyFrames

local MAX_GROUPS, GROUP_SIZE, MAX_RAID = 8, 5, 40
local MAX_TANKS = 4
local TILE_TEMPLATE = "SecureUnitButtonTemplate,PingableUnitFrameTemplate,BackdropTemplate"
local DEFAULT_POSITION = { point = "LEFT", x = 2, y = 0 }
local TANK_DEFAULT_POSITION = { point = "BOTTOMLEFT", x = 2, y = 96 }
local RANGE_INTERVAL = 1   -- a safety re-check: range comes from UNIT_IN_RANGE_UPDATE
local READY_CHECK_HOLD = 6
local INSIDE = { "INSIDE_TOP", "INSIDE_TOPLEFT", "INSIDE_TOPRIGHT", "INSIDE_CENTER", "INSIDE_LEFT", "INSIDE_RIGHT",
                 "INSIDE_BOTTOM", "INSIDE_BOTTOMLEFT", "INSIDE_BOTTOMRIGHT" }
-- the raid's aura places, all inside the tile (Top, Centre and Bottom span the width)
local RAID_PLACES = {
    { text = L["Off"],          value = "OFF",                isRadio = true },
    { text = L["Top"],          value = "INSIDE_TOP",         isRadio = true },
    { text = L["Top Left"],     value = "INSIDE_TOPLEFT",     isRadio = true },
    { text = L["Top Right"],    value = "INSIDE_TOPRIGHT",    isRadio = true },
    { text = L["Centre"],       value = "INSIDE_CENTER",      isRadio = true },
    { text = L["Centre Left"],  value = "INSIDE_LEFT",        isRadio = true },
    { text = L["Centre Right"], value = "INSIDE_RIGHT",       isRadio = true },
    { text = L["Bottom"],       value = "INSIDE_BOTTOM",      isRadio = true },
    { text = L["Bottom Left"],  value = "INSIDE_BOTTOMLEFT",  isRadio = true },
    { text = L["Bottom Right"], value = "INSIDE_BOTTOMRIGHT", isRadio = true },
}
local SAMPLE_RAIDS = { small = 2, medium = 5, large = 8 }   -- Edit Mode sample raids: groups shown
local DEFAULT_W, DEFAULT_H = 90, 60
local CLASS_ORDER = "WARRIOR,DRUID,PALADIN,SHAMAN,PRIEST,MAGE,WARLOCK,HUNTER,ROGUE"
local ROLE_ORDER = "TANK,HEALER,DAMAGER,NONE"
local SAMPLE_ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3 }

-- Tile setup in the restricted environment (the header may create a tile in combat, when sizes and
-- clicks are protected), then InitTile
local INIT_SNIPPET = [[
    local header = self:GetParent()
    self:SetWidth(header:GetAttribute("tileWidth") or 90)
    self:SetHeight(header:GetAttribute("tileHeight") or 44)
    self:SetAttribute("*type1", "target")
    self:SetAttribute("*type2", "togglemenu")
    header:CallMethod("InitTile", self:GetName())
]]

-- Group mode: places the groups in use as rows or columns. Restricted, so it also runs in combat.
-- labelRoom: Group Numbers' room above each row (column headings take none).
local LAYOUT_SNIPPET = [[
    if self:GetAttribute("mode") ~= "group" then return end
    local rows = self:GetAttribute("rows")
    local w, h = self:GetAttribute("tileW"), self:GetAttribute("tileH")
    local gap, ggap = self:GetAttribute("gap"), self:GetAttribute("groupGap")
    local room = rows and (self:GetAttribute("labelRoom") or 0) or 0
    h = h + room
    -- Growth: from the middle, or from one end of the frame (its full size). Rows: DOWN from the top,
    -- UP from the bottom; columns: DOWN from the left (Right),
    -- UP from the right (Left)
    local grow = self:GetAttribute("grow") or "CENTER"
    local used = 0
    local order = newtable()
    for k = 1, 8 do
        local c = self:GetFrameRef("c" .. k)
        if c and c:GetAttribute("unit") then
            used = used + 1
            order[used] = self:GetFrameRef("g" .. k)
        end
    end
    if used == 0 then return end
    -- Groups per Line: a line holds that many groups, the next ones start a new line beside it (rows) or
    -- below it (columns); Growth works inside each line
    local per = self:GetAttribute("perLine") or 8
    local lines = math.ceil((self:GetAttribute("maxGroups") or 8) / per)
    local span = rows and h or w
    local across = 5 * (rows and w or h) + 4 * gap
    local full = per * span + (per - 1) * ggap
    local band = lines * across + (lines - 1) * ggap
    for i = 1, used do
        local g = order[i]
        local line, j = math.floor((i - 1) / per), (i - 1) % per
        local inLine = math.min(per, used - line * per)
        local total = inLine * span + (inLine - 1) * ggap
        local offset = j * (span + ggap) - total / 2
        if grow == "DOWN" then
            offset = j * (span + ggap) - full / 2
        elseif grow == "UP" then
            offset = full / 2 - span - j * (span + ggap)
        end
        local start = -band / 2 + line * (across + ggap)
        g:ClearAllPoints()
        if rows and self:GetAttribute("mirror") then
            g:SetPoint("TOPRIGHT", self, "CENTER", -start, -offset - room)
        elseif rows then
            g:SetPoint("TOPLEFT", self, "CENTER", start, -offset - room)
        else
            g:SetPoint("TOPLEFT", self, "CENTER", offset, -start)
        end
    end
]]
-- a group's first tile changing unit re-runs the layout
local WRAP_SNIPPET = [[ if name == "unit" then control:RunAttribute("layout") end ]]

-- Edit Mode samples: groups of a tank, a healer and three damage dealers
local SAMPLE_NAMES = {
    "Thalorien", "Elysande", "Morwen", "Sylvara", "Kestrel", "Brannoc", "Ysolde", "Garrick", "Liora", "Tamsin",
    "Orwyn", "Fenna", "Draven", "Isolde", "Corwin", "Maelis", "Torvald", "Seraphine", "Jorund", "Aveline",
    "Bastian", "Rowena", "Caelum", "Edric", "Nimue", "Halvard", "Oriel", "Thessaly", "Varric", "Wenna",
    "Aldric", "Brisa", "Cedran", "Dalia", "Emeric", "Faelan", "Gwyneth", "Hollis", "Ingrid", "Jessamy",
}
local SAMPLE_TANKS   = { "WARRIOR", "DRUID", "WARRIOR", "PALADIN", "WARRIOR", "DRUID", "WARRIOR", "WARRIOR" }
local SAMPLE_HEALERS = { "PRIEST", "DRUID", "PALADIN", "PRIEST", "SHAMAN", "PRIEST", "DRUID", "PRIEST" }
local SAMPLE_DPS     = { "MAGE", "ROGUE", "WARLOCK", "HUNTER", "MAGE", "ROGUE", "WARRIOR", "WARLOCK", "HUNTER", "MAGE",
                         "ROGUE", "WARLOCK", "HUNTER", "MAGE", "ROGUE", "WARLOCK", "HUNTER", "MAGE", "ROGUE", "WARLOCK",
                         "HUNTER", "MAGE", "ROGUE", "WARLOCK" }
local SAMPLES = {}
do
    local dps = 0
    for i = 1, MAX_RAID do
        local group, slot = math_ceil(i / GROUP_SIZE), (i - 1) % GROUP_SIZE + 1
        local role, class
        if slot == 1 then role, class = "TANK", SAMPLE_TANKS[group]
        elseif slot == 2 then role, class = "HEALER", SAMPLE_HEALERS[group]
        else dps = dps + 1; role, class = "DAMAGER", SAMPLE_DPS[dps] end
        SAMPLES[i] = { name = SAMPLE_NAMES[i], class = class, role = role,
                       health = 0.35 + ((i * 37) % 63) / 100, power = 0.4 + ((i * 53) % 55) / 100 }
    end
    SAMPLES[1].leader = true
    SAMPLES[3].marker, SAMPLES[3].highlight = 8, "Magic"
    SAMPLES[7].ready = "ready"
    SAMPLES[9].status = "IncomingResurrection"
    SAMPLES[12].dead, SAMPLES[12].health = true, 0
    SAMPLES[21].marker = 1
    for i = 1, MAX_RAID do
        if i % 3 == 0 then SAMPLES[i].buffs = 1 + i % 2 end
        if i % 4 == 1 then SAMPLES[i].debuffs = 1 + i % 3 end
    end
    SAMPLES[4].debuffs = 1
end

--------------------------------------------------
-- 3. SETTINGS ACCESS
--------------------------------------------------
local holder, tankHolder
local headers = {}          -- g1..g8 (group mode), all (role / class sort), tanks
local tiles = {}            -- every live tile
local previewTiles, tankPreview = {}, {}
local pendingLayout = false
local readyHold             -- C_Timer handle while a finished check's results stay up
-- Edit Mode's Raid Size (not saved): "all" (the default) or a size. All Sizes shows the 25-player sample
-- (SAMPLE_RAIDS has no "all": 5 groups) and reads the shared values (no size keeps an "all" copy)
local sampleRaid = "all"
local rosterPending = false   -- a roster pass is scheduled

local function RawDb()
    local db = K and K.GetDb()
    return db and db.raid
end

-- EVERY SETTING PER RAID SIZE: a raid size keeps only what was changed while it was
-- picked as Edit Mode's Raid Size (db.sizes[tier][key]); the rest is the shared value, so nobody's frames
-- change. GetDb() is that view: reads take the size in use (in a raid: the group's; in Edit Mode: the one
-- picked), writes from Edit Mode go to the picked size. These stay one for all sizes: the positions (a spot
-- per size sits in the layout's store: RF.SizeSpot), the main tank frames (their own Edit Mode box), the
-- icons (a table of switches), the size store and flags.
RF.SHARED = { enabled = true, layouts = true, tankLayouts = true, sizes = true, mainTanks = true, icons = true,
              barSpacing = true, hidePlayerInRaid = true,
              -- Health / Power Text: one for every size. BarText.lua reads its table raw, which
              -- through this view would find nothing
              barText = true, healthText = true, powerText = true }
local sizeView = setmetatable({}, {
    __index = function(_, key)
        local db = RawDb()
        if not db then return nil end
        if RF.SHARED[key] then return db[key] end
        -- (the raid size is asked only when some size keeps its own values: most never do, and every
        -- tile reads its settings through here on each health update)
        local sizes = db.sizes
        local own = sizes and next(sizes) ~= nil and sizes[RF.SizeTier()]
        if own and own[key] ~= nil then return own[key] end
        return db[key]
    end,
    __newindex = function(_, key, value)
        local db = RawDb()
        if not db then return end
        if RF.SHARED[key] or not RF.EditingSize() then db[key] = value return end
        -- the Raid Size picked in Edit Mode, also when a fight ended its previews (not the live raid's size)
        local tier = sampleRaid
        if tier == "all" then RF.SetAllSizes(db, key, value) return end
        db.sizes = db.sizes or {}
        local own = db.sizes[tier]
        if not own then own = {} db.sizes[tier] = own end
        own[key] = value
    end,
})
local function GetDb()
    return RawDb() and sizeView or nil
end
RF.SettingsView = sizeView   -- (tests)
-- Width and Height per Edit Mode layout, as Blizzard keeps sizes (ProfileLayout.lua), on top of the
-- Raid Size: each Raid Size (and All Sizes, and the main tanks: w / h) keeps one per layout. settings: the table
-- the value is written to; tier: its name in the layout store
RF.LAYOUT_SIZES = { width = true, height = true, w = true, h = true }
RF.LAYOUT_SIZE_FIELDS = { "width", "height" }
RF.TANK_SIZE_FIELDS = { "w", "h" }
function RF.SetSize(layoutName, settings, tier, key, value)
    local db = RawDb()
    if not (RF.LAYOUT_SIZES[key] and db and ns.SetLayoutSize) then settings[key] = value return end
    db.layouts = db.layouts or {}
    ns.SetLayoutSize(db.layouts, layoutName or LEM:GetActiveLayoutName() or "Modern", tier .. ":" .. key, settings, key, value)
    -- (All Sizes drops every Raid Size's own copy: their per-layout ones go with it)
    if tier == "all" then
        for _, own in pairs(type(db.sizes) == "table" and db.sizes or {}) do
            if type(own) == "table" and type(own.sizeBase) == "table" then own.sizeBase[key] = nil end
        end
    end
end
-- the layout's sizes on every table that keeps them; true when one changed
function RF.ApplySizes(layoutName)
    local db = RawDb()
    if not (db and db.layouts and ns.ApplyLayoutSizes) then return false end
    local changed = ns.ApplyLayoutSizes(db.layouts, layoutName, "all:", db, RF.LAYOUT_SIZE_FIELDS)
    for tier, own in pairs(type(db.sizes) == "table" and db.sizes or {}) do
        if type(own) == "table" and ns.ApplyLayoutSizes(db.layouts, layoutName, tier .. ":", own, RF.LAYOUT_SIZE_FIELDS) then changed = true end
    end
    if type(db.mainTanks) == "table" and ns.ApplyLayoutSizes(db.layouts, layoutName, "tanks:", db.mainTanks, RF.TANK_SIZE_FIELDS) then changed = true end
    return changed
end
-- All Sizes: the shared value, and no raid size keeps its own copy of it
function RF.SetAllSizes(db, key, value)
    db[key] = value
    for _, own in pairs(type(db.sizes) == "table" and db.sizes or {}) do
        if type(own) == "table" then own[key] = nil end
    end
end
-- Older saves can hold Health / Power Text under a Raid Size, where nothing reads it: back into the
-- raid table once, the size picked last winning a clash
function RF.MergeSizeText(db)
    db = db or RawDb()
    if not (db and type(db.sizes) == "table") then return end
    for _, own in pairs(db.sizes) do
        if type(own) == "table" then
            for _, key in ipairs({ "barText", "healthText", "powerText" }) do
                if own[key] ~= nil then
                    if rawget(db, key) == nil then db[key] = own[key] end
                    own[key] = nil
                end
            end
        end
    end
end

-- Edit Mode, unless a fight ended its previews (ns.OnEditFight)
local function IsEditing()
    return ns.EditPreviewing()
end
-- an Edit Mode change is for the picked Raid Size (in Edit Mode, also while a fight paused its previews)
function RF.EditingSize()
    return IsEditing() or (LEM and LEM.IsInEditMode and LEM:IsInEditMode()) and true or false
end

-- Width, Height and Power Height per raid size: Raid Size (Edit Mode's
-- sample) picks which size the Size section sets. A size takes its own copy (db.sizes[tier]) only once
-- changed; until then it uses the shared values, so nobody's frames change. In a raid the size in use comes
-- from the group (up to 10, up to 25, more); a change of size lays the frames out again, after a fight.
function RF.SizeTier()
    if IsEditing() then return sampleRaid end
    local n = GetNumGroupMembers and GetNumGroupMembers() or 0
    if type(n) ~= "number" then n = 0 end
    return n <= 10 and "small" or n <= 25 and "medium" or "large"
end
-- a Size value: the size in use's own, else the shared one
function RF.SizeValue(key, tier)
    local db = RawDb()
    if not db then return nil end
    local sizes = db.sizes
    local own = sizes and next(sizes) ~= nil and sizes[tier or RF.SizeTier()]
    if own and own[key] ~= nil then return own[key] end
    return db[key]
end

local function TileSize()
    return RF.SizeValue("width") or DEFAULT_W, RF.SizeValue("height") or DEFAULT_H
end

local function TankSize()
    local db = GetDb()
    local mt = db and db.mainTanks or {}
    return mt.w or 182, mt.h or 60
end

-- The tile settings: the raid db plus fixed values (no cast bar, rows of three auras, one row until Max
-- Buffs / Max Debuffs is set, striped absorbs)
local FIXED = { castbar = false, auraMax = 3, auraPerRow = 3, insideAmount = true }
-- main tank settings of their own (db.mainTanks), falling back to the raid's
local TANK_OWN = { powerHeight = true, buffs = true, debuffs = true, dispels = true, dispelHighlight = true,
                   auraSize = true, buffSize = true, debuffSize = true, buffAmount = true, debuffAmount = true, hideBuffs = true, hideDebuffs = true, onlyMyBuffs = true, dispellableOnly = true,
                   auraSort = true, auraReverse = true, auraMineFirst = true,
                   powerManaOnly = true, powerText = true, tankTargets = true }
local function View(sizeFn, own)
    return setmetatable({}, { __index = function(_, key)
        local db = GetDb()
        if not db then return nil end
        if key == "width" then return (sizeFn()) end
        if key == "height" then return (select(2, sizeFn())) end
        -- (the raid's own Power Height per raid size; the main tanks keep their own first)
        if key == "powerHeight" and not (own and db.mainTanks and db.mainTanks.powerHeight ~= nil) then
            return RF.SizeValue("powerHeight")
        end
        if FIXED[key] ~= nil then return FIXED[key] end
        if own and own[key] and db.mainTanks and db.mainTanks[key] ~= nil then return db.mainTanks[key] end
        return db[key]
    end, __newindex = function(_, key, value)
        -- (writes land in the saved settings, as BossFrames' view: a raw write on the view would keep the old
        -- profile's table after a profile change, e.g. PF's `st.icons = st.icons or {}`)
        local db = GetDb()
        if db then db[key] = value end
    end })
end
local raidView = View(TileSize)
local tankView = View(TankSize, TANK_OWN)

-- The tiles read their settings many times per health update. They read a plain copy instead: each
-- value is looked up through the view once and kept on the copy, so later reads are plain fields. The
-- copies are dropped at every new frame, at the start of each Refresh (every setter, the Raid Size,
-- Edit Mode, a profile change and a new raid size end in one), and on a write through them: a value is
-- never older than the frame it was read in. Edit Mode's dialogs and the panel's previews keep the views.
RF.Copies = {}
function RF.ForgetSettings()
    for _, t in ipairs(RF.Copies) do wipe(t) end
end
function RF.SettingsCopy(view)
    local copy, none = {}, {}   -- none: keys read as nil, so they don't go through the view again
    RF.Copies[#RF.Copies + 1] = copy
    RF.Copies[#RF.Copies + 1] = none
    return setmetatable(copy, {
        __index = function(t, key)
            if none[key] then return nil end
            local v = view[key]
            if v == nil then none[key] = true else rawset(t, key, v) end
            return v
        end,
        -- (only for keys not on the copy: the view saves it, and every copy starts again)
        __newindex = function(_, key, value)
            view[key] = value
            RF.ForgetSettings()
        end,
    })
end
-- the copy of this frame (GetTime is the same for the whole frame)
function RF.CurrentCopy(copy)
    local now = GetTime()
    if now ~= RF.copyTime then
        RF.copyTime = now
        RF.ForgetSettings()
    end
    return copy
end
local raidCopy = RF.SettingsCopy(raidView)
local tankCopy = RF.SettingsCopy(tankView)

local raidCtx = {
    Settings = function() return RF.CurrentCopy(raidCopy) end,
    PreviewData = function(f) return f.sample or SAMPLES[1] end,
    ReadyHold = function() return readyHold end,
    fontKey = "raid",   -- the raid frames' fonts (PartyFrames.lua PF.FontKey)
    TextDb = RawDb,     -- where Health / Power Text are kept (PartyFrames.lua PF.MidDb): the raid table itself
    QueueDraw = function(f) RF.QueueTile(f, "draw") end,   -- a new unit: drawn a few tiles a frame
}
local tankCtx = {
    Settings = function() return RF.CurrentCopy(tankCopy) end,
    PreviewData = function(f) return f.sample or SAMPLES[1] end,
    ReadyHold = function() return readyHold end,
    fontKey = "raid",
    TextDb = RawDb,
    QueueDraw = function(f) RF.QueueTile(f, "draw") end,
}
-- for the settings previews' sample tiles: the raid's, reading the view itself (drawn right after a
-- panel change, which need not pass through Refresh)
RF.PreviewCtx, RF.PreviewSamples = {}, SAMPLES
for key, value in pairs(raidCtx) do RF.PreviewCtx[key] = value end
RF.PreviewCtx.Settings = function() return raidView end

-- the Group Order choices that keep each raid group together
RF.BY_GROUP = { GROUP = true, GROUPTANK = true, GROUPROLE = true }
local function Mode()
    local db = GetDb()
    return (db and db.sort and not RF.BY_GROUP[db.sort]) and "flat" or "group"
end

-- Growth: "CENTER", "DOWN" or "UP"; rows only (columns grow from the middle)
local function Grow()
    local db = GetDb()
    return db and db.grow or "CENTER"
end

local function Rows()
    local db = GetDb()
    return not db or db.orientation ~= "COLUMNS"
end

-- Mirror Frame: rows fill from the right, first player there (columns have Growth Left)
function RF.Mirrored()
    local db = GetDb()
    return Rows() and db and db.mirror and true or false
end

--------------------------------------------------
-- 4. TILES
--------------------------------------------------
local Tile = PF and PF.Tile

-- Tank Targets (main tank frames): what each main tank is targeting, below, right or left of its frame. A
-- secure button, child of the tank's tile: the header runs the tile's unit snippet as it hands the
-- tile its unit, in combat too, and the snippet gives the button "<tank>target". A unit watch shows
-- it while that target exists; a light poll paints it (no event says a tank's target changed).
local TT = { HEIGHT = 18, GAP = 2, frames = {} }
TT.SNIPPET = [[
    local target = self:GetFrameRef("fuiTankTarget")
    if not target then return end
    local unit = self:GetAttribute("unit")
    if unit then target:SetAttribute("unit", unit .. "target") else target:SetAttribute("unit", nil) end
]]

-- Target Frame Width / Height (as Party Targets): unset, the tank's width, and its height beside
-- the frame or TT.HEIGHT below
function TT.Size(w, hh)
    local db = GetDb()
    local mt = db and db.mainTanks
    local place = TT.Place()
    local width = mt and tonumber(mt.targetWidth) or w
    local height = mt and tonumber(mt.targetHeight) or (TT.Beside(place) and hh or TT.HEIGHT)
    return width, height
end

function TT.Place()
    local db = GetDb()
    local v = db and db.mainTanks and db.mainTanks.tankTargets
    return (v == "BOTTOM" or v == "RIGHT" or v == "LEFT") and v or "OFF"
end
-- Right of the Frame or Left of the Frame (as Party Targets)
function TT.Beside(place) return place == "RIGHT" or place == "LEFT" end
-- a target frame t (live or sample) at its spot by its tank's frame f
function TT.Anchor(t, f, place)
    if place == "RIGHT" then
        t:SetPoint("TOPLEFT", f, "TOPRIGHT", TT.GAP, 0)
    elseif place == "LEFT" then
        t:SetPoint("TOPRIGHT", f, "TOPLEFT", -TT.GAP, 0)
    else
        t:SetPoint("TOPLEFT", f, "BOTTOMLEFT", 0, -TT.GAP)
    end
end

function TT.Update(t)
    local unit = t:GetAttribute("unit")
    if not unit or not UnitExists(unit) then return end
    t.Health:SetMinMaxValues(0, UnitHealthMax(unit))
    t.Health:SetValue(UnitHealth(unit))
    t.Health:SetStatusBarColor(K.HealthBarColor(unit, ns.ClassColorsOn(GetDb()), GetDb()))   -- (Health Colour: the raid's)
    t.Name:SetText(ns.UnitDisplayName(unit))
    TT.UpdateMarker(t, unit)
end
-- Show Target Markers (off): the raid marker of what the tank is targeting, on the frame's right border
-- (a secret index goes to the texture unread)
function TT.UpdateMarker(t, unit)
    local icon = t.RaidIcon
    if not icon then return end
    local db = GetDb()
    local mt = db and db.mainTanks
    if not (mt and mt.targetMarkers) then icon:Hide() return end
    local index = GetRaidTargetIndex(unit)
    local show
    if not canaccessvalue(index) then show = true else show = index ~= nil and index > 0 end
    if show then SetRaidTargetIconTexture(icon, index) end
    icon:SetShown(show)
end

function TT.Create(f)
    local t = CreateFrame("Button", nil, f, "SecureUnitButtonTemplate,BackdropTemplate")
    t:SetAttribute("*type1", "target")
    t:SetAttribute("*type2", "togglemenu")
    t:RegisterForClicks("AnyUp")
    t:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
    t:SetBackdropColor(0, 0, 0, 0.7)
    t.Health = K.CreateBar(t, t:GetFrameLevel() + 1)
    t.Health:SetPoint("TOPLEFT", 1, -1)
    t.Health:SetPoint("BOTTOMRIGHT", -1, 1)
    local overlay = CreateFrame("Frame", nil, t)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(t:GetFrameLevel() + 3)
    t.Name = overlay:CreateFontString(nil, "OVERLAY")
    t.Name:SetPoint("LEFT", 4, 0)
    t.Name:SetPoint("RIGHT", -4, 0)
    t.Name:SetJustifyH("LEFT")
    t.Name:SetWordWrap(false)
    -- (as Party Targets) Target Border and Show Target Markers
    t.Border = CreateFrame("Frame", nil, t, "BackdropTemplate")
    t.Border:SetAllPoints()
    t.Border:SetFrameLevel(t:GetFrameLevel() + 2)
    t.RaidIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 4)
    t.RaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    t.RaidIcon:Hide()
    t:SetScript("OnShow", TT.Update)
    if type(t.SetRolesets) == "function" then pcall(t.SetRolesets, t, "unitFrames") end
    -- click-casting on a main tank's target too, as on every other tile
    _G.ClickCastFrames = _G.ClickCastFrames or {}
    _G.ClickCastFrames[t] = true
    t:Hide()
    SecureHandlerSetFrameRef(f, "fuiTankTarget", t)
    f:SetAttribute("refreshUnitChange", TT.SNIPPET)
    f.TankTarget = t
    TT.frames[#TT.frames + 1] = t
end

-- Edit Mode: a sample target beside each sample tank (a plain frame)
function TT.PlaceSample(f, w, hh)
    local place = TT.Place()
    local s = f.SampleTarget
    if place == "OFF" then
        if s then s:Hide() end
        return
    end
    if not s then
        s = CreateFrame("Frame", nil, f, "BackdropTemplate")
        s:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        s:SetBackdropColor(0, 0, 0, 0.7)
        s.Health = K.CreateBar(s, s:GetFrameLevel() + 1)
        s.Health:SetPoint("TOPLEFT", 1, -1)
        s.Health:SetPoint("BOTTOMRIGHT", -1, 1)
        s.Health:SetMinMaxValues(0, 1)
        s.Health:SetValue(0.7)
        s.Health:SetStatusBarColor(0.8, 0.1, 0.1)
        s.Name = s.Health:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")   -- (a font from the start)
        s.Name:SetPoint("LEFT", 4, 0)
        s.Name:SetPoint("RIGHT", -4, 0)
        s.Name:SetJustifyH("LEFT")
        s.Name:SetWordWrap(false)
        f.SampleTarget = s
    end
    local db = GetDb()
    s.Health:SetStatusBarTexture(K.GetBarTexture(db and db.texture))
    K.ApplyFont(s.Name, K.Font("raid", "names"), -2)
    -- the text after the font: a font string with no font yet errors on SetText ("Font not set"), and the
    -- error would stop the raid preview's layout halfway (Width and Height would move only the gaps)
    s.Name:SetText(L["Target"])
    s:ClearAllPoints()
    TT.Anchor(s, f, place)
    s:SetSize(TT.Size(w, hh))
    s:Show()
end

-- out of combat (LayoutTanks): place, look and the unit watch
function TT.Layout()
    local place = TT.Place()
    local db = GetDb()
    local w, hh = TankSize()
    local tex = K.GetBarTexture(db and db.texture)
    for _, t in ipairs(TT.frames) do
        local f = t:GetParent()
        t:ClearAllPoints()
        TT.Anchor(t, f, place)
        local tw, th = TT.Size(w, hh)
        t:SetSize(tw, th)
        -- Target Border (None until picked: the look they always had)
        local mt = db and db.mainTanks
        if t.Border then K.ApplyBorderStyle(t.Border, K.GetBorderFile(mt and mt.targetBorder or "None"), th) end
        if t.RaidIcon then
            local size = math.max(10, math.min(22, math.floor(th * 0.72)))
            t.RaidIcon:SetSize(size, size)
            t.RaidIcon:ClearAllPoints()
            t.RaidIcon:SetPoint("CENTER", t, "RIGHT", 0, 0)
        end
        t.Health:SetStatusBarTexture(tex)
        K.ApplyFont(t.Name, K.Font("raid", "names"), -2)
        local unit = f:GetAttribute("unit")
        t:SetAttribute("unit", unit and (unit .. "target") or nil)
        if place == "OFF" or IsEditing() then
            UnregisterUnitWatch(t)
            t:Hide()
        else
            RegisterUnitWatch(t)
        end
    end
    -- the re-read runs only while the target frames can show (Off: none is watched or shown)
    TT.SetTicking(place ~= "OFF")
end

-- Tank Targets: a tank's target has no event of its own, so the shown ones are read again
-- every 0.3 s
function TT.Tick()
    if TT.Place() == "OFF" then return end
    for _, t in ipairs(TT.frames) do
        if t:IsVisible() then TT.Update(t) end
    end
end
function TT.SetTicking(on)
    if on and not TT.ticker then
        TT.ticker = C_Timer.NewTicker(0.3, TT.Tick)
    elseif not on and TT.ticker then
        TT.ticker:Cancel()
        TT.ticker = nil
    end
end

-- Lua setup of a tile the header created (called from INIT_SNIPPET)
local function InitTile(header, name)
    local f = _G[name]
    if not f or f.flareTile then return end
    f.flareTile = true
    f.ctx = header.ctx
    f.auraPositions = INSIDE
    f:RegisterForClicks("AnyUp")
    if type(f.SetRolesets) == "function" then pcall(f.SetRolesets, f, "unitFrames") end
    f:SetScript("OnEnter", Tile.OnEnter)
    f:SetScript("OnLeave", Tile.OnLeave)
    -- after the scripts: a click-cast addon wraps OnEnter / OnLeave as it registers the frame
    _G.ClickCastFrames = _G.ClickCastFrames or {}
    _G.ClickCastFrames[f] = true
    Tile.Build(f, nil)
    if header.ctx == tankCtx then TT.Create(f) end
    f:HookScript("OnAttributeChanged", function(self, attr, value)
        if attr == "unit" then
            Tile.SetUnit(self, value)
        end
    end)
    tiles[#tiles + 1] = f
    -- LB + D-pad group targeting in the Gamepad UI (PadGroupTargeting.lua); the main tanks are
    -- already in their groups
    if header.ctx ~= tankCtx and ns.PadGroupTargeting then ns.PadGroupTargeting.Add(f) end
    -- (made at login, RF.starting: the pass a frame later lays out every tile once, RF:Init. Laying each out here,
    -- then again in that pass, was ~200 layouts for ~50 tiles: most of FlareUI's login freeze)
    if not InCombatLockdown() and not RF.starting then pcall(Tile.Layout, f) end
end

local function NewHeader(name, parent, ctx, count)
    local h = CreateFrame("Frame", name, parent, "SecureGroupHeaderTemplate")
    h.ctx = ctx
    h.InitTile = InitTile
    h:SetAttribute("template", TILE_TEMPLATE)
    h:SetAttribute("showRaid", true)
    h:SetAttribute("initialConfigFunction", INIT_SNIPPET)
    h:SetAttribute("minWidth", 0.1)
    h:SetAttribute("minHeight", 0.1)
    h.count = count
    return h
end

-- Creates all of a header's tiles out of combat: a startingIndex before the first unit forces them
local function Precreate(h)
    if h.precreated then return end
    h.precreated = true
    local parent = h:GetParent()
    local wasShown = parent:IsShown()
    parent:Show()
    h:Show()
    h:SetAttribute("startingIndex", 1 - h.count)
    h:SetAttribute("startingIndex", 1)
    if not wasShown then parent:Hide() end
end

-- Group Numbers' room above each row
local function LabelRoom()
    local db = GetDb()
    if not (db and db.groupNumbers and Mode() == "group" and Rows()) then return 0 end
    local font = K.Font("raid", "names")
    return ((font and font.size) or 12) + 4
end

local function StyleGroupLabel(label, k)
    K.ApplyFont(label, K.Font("raid", "names"))
    label:SetText(L["Group %d"]:format(k))
    label:SetTextColor(1, 0.82, 0)
    label:SetJustifyH("LEFT")
end

-- over the group's first player
function RF.PlaceGroupLabel(label, over)
    if RF.Mirrored() then
        label:SetPoint("BOTTOMRIGHT", over, "TOPRIGHT", -1, 2)
    else
        label:SetPoint("BOTTOMLEFT", over, "TOPLEFT", 1, 2)
    end
end

-- shown while the group has players (the header has a size)
local function AddGroupLabel(h, k)
    local label = h:CreateFontString(nil, "OVERLAY")
    StyleGroupLabel(label, k)
    h.Label = label
    h:HookScript("OnSizeChanged", function(self, w, hh)
        local db = GetDb()
        local on = db and db.groupNumbers and Mode() == "group" and not IsEditing()
        self.Label:SetShown(on and (Rows() and w > 1 or not Rows() and hh > 1) or false)
    end)
end

-- a group's header and its five tiles (RF:Build makes them one a frame out of a raid)
function RF.MakeGroupHeader(k)
    if headers[k] then return end
    local h = NewHeader("FlareUI_RaidGroup" .. k, holder, raidCtx, GROUP_SIZE)
    h:SetAttribute("groupFilter", tostring(k))
    -- one column of five, as the group is: without a limit Precreate in a raid (a reload there)
    -- makes five tiles and one more per member
    h:SetAttribute("unitsPerColumn", GROUP_SIZE)
    h:SetAttribute("maxColumns", 1)
    headers[k] = h
    AddGroupLabel(h, k)
    Precreate(h)
    RF.LinkGroup(k)
end

-- The group's first tile tells the layout snippet whether the group is in use. Tiles are only made while the
-- screen shows: in a new character's opening cinematic there is none yet ("Invalid reference frame"), so the
-- link waits and tries again (also out of combat only, as secure refs are).
RF.LINK_RETRY = 1
function RF.LinkGroup(k)
    local h = headers[k]
    if not h or h.linked then return end
    if not InCombatLockdown() and not h[1] then
        h.precreated = nil
        Precreate(h)
    end
    if InCombatLockdown() or not h[1] then
        C_Timer.After(RF.LINK_RETRY, function() RF.LinkGroup(k) end)
        return
    end
    h.linked = true
    holder:SetFrameRef("g" .. k, h)
    holder:SetFrameRef("c" .. k, h[1])
    SecureHandlerWrapScript(h[1], "OnAttributeChanged", holder, WRAP_SNIPPET)
end

local function EnsureHeaders()
    if Mode() == "group" then
        for k = 1, MAX_GROUPS do RF.MakeGroupHeader(k) end
    elseif not headers.all then
        local h = NewHeader("FlareUI_RaidAll", holder, raidCtx, MAX_RAID)
        h:SetAttribute("groupFilter", "1,2,3,4,5,6,7,8")
        h:SetAttribute("maxColumns", MAX_GROUPS)
        h:SetAttribute("unitsPerColumn", GROUP_SIZE)
        -- the header lays out several columns as it makes them: it needs their direction first
        h:SetAttribute("point", RF.Mirrored() and "RIGHT" or Rows() and "LEFT" or "TOP")
        h:SetAttribute("columnAnchorPoint", Rows() and "TOP" or "LEFT")
        headers.all = h
        Precreate(h)
    end
end

--------------------------------------------------
-- 5. LAYOUT
--------------------------------------------------
-- Spacing, Group Spacing and the main tanks' Spacing are measured between the bars: 0
-- makes the bars touch (the tiles' margins, where the borders sit, overlap). Saved values gain the
-- two margins once, so a setup looks as it did (raid.barSpacing).
-- (the one-time conversion works on the saved table itself; the gaps are read per raid size: GetDb)
local function Gaps(db)
    local pad = 2 * K.INSET
    local raw = RawDb()
    if raw and not rawget(raw, "barSpacing") then
        if rawget(raw, "spacing") ~= nil then raw.spacing = raw.spacing + pad end
        if rawget(raw, "groupSpacing") ~= nil then raw.groupSpacing = raw.groupSpacing + pad end
        local mt = rawget(raw, "mainTanks")
        if type(mt) == "table" and rawget(mt, "spacing") ~= nil then mt.spacing = mt.spacing + pad end
        raw.barSpacing = true
    end
    db = GetDb() or db or {}
    local tanks = db.mainTanks and db.mainTanks.spacing or 10
    return (db.spacing or 10) - pad, (db.groupSpacing or 10) - pad, tanks - pad
end

-- Groups per Line (Group Order Group only; per raid size): how many groups before a new line starts. At most
-- two lines (more would run off the screen), so the least is half the size's groups: 10 players 1,
-- 25 players 3, 40 players 4
function RF.PerLineMin() return math_ceil(RF.MaxGroups() / 2) end
function RF.PerLine()
    local db = GetDb()
    if Mode() ~= "group" then return MAX_GROUPS end
    local n = tonumber(db and db.groupsPerLine) or MAX_GROUPS
    return math.max(RF.PerLineMin(), math.min(MAX_GROUPS, math_floor(n)))
end

-- the most groups the raid size in use can hold (Edit Mode: the sample raid shown; All Sizes shows 5 groups):
-- the lines Groups per Line makes are counted from it, so a 10-player raid's frame isn't 8 lines wide
function RF.MaxGroups()
    return SAMPLE_RAIDS[RF.SizeTier()] or (IsEditing() and SAMPLE_RAIDS.medium) or MAX_GROUPS
end

-- the frame's own size: the largest raid of the size in use, so its centre (where the raid grows from) stays put
local function HolderSize()
    local db = GetDb()
    local w, h = TileSize()
    local gap, ggap = Gaps(db)
    h = h + LabelRoom()
    local per = RF.PerLine()
    local lines = math_ceil(RF.MaxGroups() / per)
    if Rows() then
        local across = GROUP_SIZE * w + (GROUP_SIZE - 1) * gap
        return lines * across + (lines - 1) * ggap, per * h + (per - 1) * ggap
    end
    local across = GROUP_SIZE * h + (GROUP_SIZE - 1) * gap
    return per * w + (per - 1) * ggap, lines * across + (lines - 1) * ggap
end

local function ConfigureHeader(h, w, hh, gap, ggap)
    local rows = Rows()
    -- the raid's rows of five stack from the frame's bottom on Growth Up
    local columnAnchor = rows and (h == headers.all and Grow() == "UP" and "BOTTOM" or "TOP")
        or (h == headers.all and Grow() == "UP" and "RIGHT" or "LEFT")
    h:SetAttribute("_ignore", "batch")
    h:SetAttribute("tileWidth", w)
    h:SetAttribute("tileHeight", hh)
    local mirrored = RF.Mirrored()
    h:SetAttribute("point", mirrored and "RIGHT" or rows and "LEFT" or "TOP")
    h:SetAttribute("xOffset", mirrored and -gap or rows and gap or 0)
    h:SetAttribute("yOffset", rows and 0 or -gap)
    h:SetAttribute("columnSpacing", ggap)
    h:SetAttribute("columnAnchorPoint", columnAnchor)
    h:SetAttribute("_ignore", nil)
    -- the header adds its anchors to a tile's old ones: a changed point would keep both
    for i = 1, h.count or 0 do
        local f = h[i]
        if f then
            f:ClearAllPoints()
            f:SetSize(w, hh)
        end
    end
    -- a change outside the batch makes the header lay out again
    h:SetAttribute("flareRefresh", (h:GetAttribute("flareRefresh") or 0) + 1)
end

local function LayoutGroups()
    local db = GetDb()
    local w, hh = TileSize()
    local gap, ggap = Gaps(db)
    local mode = Mode()
    holder:SetAttribute("mode", mode)
    holder:SetAttribute("rows", Rows())
    holder:SetAttribute("mirror", RF.Mirrored())
    holder:SetAttribute("tileW", w)
    holder:SetAttribute("tileH", hh)
    holder:SetAttribute("gap", gap)
    holder:SetAttribute("groupGap", ggap)
    holder:SetAttribute("labelRoom", LabelRoom())
    holder:SetAttribute("grow", Grow())
    holder:SetAttribute("perLine", RF.PerLine())
    holder:SetAttribute("maxGroups", RF.MaxGroups())
    for k = 1, MAX_GROUPS do
        local h = headers[k]
        if h then
            -- a header that won't show is hidden first: a visible one lays its tiles out on every change
            local show = mode == "group" and not IsEditing()
            if not show then h:Hide() end
            -- Group, Tanks First: each group's tanks on top, the others in their order (the header
            -- groups by the role you set, and those it doesn't list keep their place after them).
            -- Group, by Role: tanks, damage, healers, then those with no role
            local inGroup = db.sort == "GROUPTANK" and "TANK" or db.sort == "GROUPROLE" and "TANK,DAMAGER,HEALER,NONE" or nil
            -- (each SetAttribute lays a shown header out at once: groupBy never without its groupingOrder,
            -- or Blizzard's update indexes a nil order)
            if inGroup then
                h:SetAttribute("groupingOrder", inGroup)
                h:SetAttribute("groupBy", "ASSIGNEDROLE")
            else
                h:SetAttribute("groupBy", nil)
                h:SetAttribute("groupingOrder", nil)
            end
            ConfigureHeader(h, w, hh, gap, ggap)
            h:SetShown(show)
            StyleGroupLabel(h.Label, k)
            h.Label:ClearAllPoints()
            RF.PlaceGroupLabel(h.Label, h)
            local hw, hh2 = h:GetSize()
            h.Label:SetShown((db.groupNumbers and mode == "group" and (Rows() and hw > 1 or not Rows() and hh2 > 1)) and true or false)
        end
    end
    local all = headers.all
    if all then
        local showAll = mode == "flat" and not IsEditing()
        if not showAll then all:Hide() end
        ConfigureHeader(all, w, hh, gap, ggap)
        local sort = db.sort or "GROUP"
        all:SetAttribute("groupingOrder", sort == "CLASS" and CLASS_ORDER or ROLE_ORDER)
        all:SetAttribute("groupBy", sort == "CLASS" and "CLASS" or "ASSIGNEDROLE")
        -- Growth: the rows of five stack from the frame's top or bottom, the columns from its left or
        -- right (or round its middle)
        local grow = Grow()
        local rows = Rows()
        all:ClearAllPoints()
        if grow == "DOWN" then
            all:SetPoint(rows and "TOP" or "LEFT", holder, rows and "TOP" or "LEFT")
        elseif grow == "UP" then
            all:SetPoint(rows and "BOTTOM" or "RIGHT", holder, rows and "BOTTOM" or "RIGHT")
        else
            all:SetPoint("CENTER", holder, "CENTER")
        end
        all:SetShown(showAll)
    end
    holder:SetSize(HolderSize())
    holder:Execute([[ self:RunAttribute("layout") ]])
end

local function LayoutTanks()
    if not tankHolder then return end
    local db = GetDb()
    local w, hh = TankSize()
    local _, _, gap = Gaps(db)
    -- Tank Targets below the frames: the room for them between the tanks
    if TT.Place() == "BOTTOM" then gap = gap + select(2, TT.Size(0, 0)) + TT.GAP end
    local h = headers.tanks
    -- (hidden first in Edit Mode, as the groups' headers)
    if IsEditing() then h:Hide() end
    h:SetAttribute("_ignore", "batch")
    h:SetAttribute("tileWidth", w)
    h:SetAttribute("tileHeight", hh)
    -- the raid's Growth Up stacks them from the bottom
    local up = Rows() and Grow() == "UP"
    h:SetAttribute("point", up and "BOTTOM" or "TOP")
    h:SetAttribute("yOffset", up and gap or -gap)
    h:SetAttribute("_ignore", nil)
    -- as in ConfigureHeader: the header adds its anchors to a tile's old ones
    for i = 1, h.count do
        if h[i] then
            h[i]:ClearAllPoints()
            h[i]:SetSize(w, hh)
        end
    end
    h:SetAttribute("flareRefresh", (h:GetAttribute("flareRefresh") or 0) + 1)
    h:ClearAllPoints()
    h:SetPoint(up and "BOTTOM" or "TOP", tankHolder, up and "BOTTOM" or "TOP")
    h:SetShown(not IsEditing())
    tankHolder:SetSize(w, MAX_TANKS * hh + (MAX_TANKS - 1) * gap)
    TT.Layout()
end

-- Edit Mode: the sample raid of the size being set, laid out as the live one would be
local function PlacePreview()
    local db = GetDb()
    local w, hh = TileSize()
    local gap, ggap = Gaps(db)
    local groups = SAMPLE_RAIDS[sampleRaid] or 5
    local rows = Rows()
    local room = LabelRoom()
    local span = rows and (hh + room) or w
    local across = GROUP_SIZE * (rows and w or hh) + (GROUP_SIZE - 1) * gap
    -- Role and Class sorts fill rows of five in order, as the live header does
    local grow = Grow()
    -- Groups per Line, as the live layout (LAYOUT_SNIPPET)
    local per = RF.PerLine()
    local lines = math_ceil(RF.MaxGroups() / per)
    local full = per * span + (per - 1) * ggap
    local band = lines * across + (lines - 1) * ggap
    local count = groups * GROUP_SIZE
    local order = {}
    for i = 1, count do order[i] = i end
    local sort = db.sort or "GROUP"
    if sort ~= "GROUP" then
        local rank = {}
        for i = 1, count do
            local s = SAMPLES[i]
            if sort == "GROUPTANK" then
                -- (each sample's own group first, its tanks on top)
                rank[i] = math_ceil(i / GROUP_SIZE) * 10 + (s.role == "TANK" and 0 or 1)
            elseif sort == "GROUPROLE" then
                rank[i] = math_ceil(i / GROUP_SIZE) * 10 + (s.role == "TANK" and 0 or s.role == "DAMAGER" and 1 or s.role == "HEALER" and 2 or 3)
            elseif sort == "ROLE" then
                rank[i] = SAMPLE_ROLE_RANK[s.role] or 4
            else
                rank[i] = (CLASS_ORDER:find(s.class or "") or 999)
            end
        end
        table.sort(order, function(a, b)
            if rank[a] ~= rank[b] then return rank[a] < rank[b] end
            return a < b
        end)
    end
    local placeOf = {}
    for k, i in ipairs(order) do placeOf[i] = k end
    for i, f in ipairs(previewTiles) do
        if i <= count then
            local k = placeOf[i]
            local g, slot = math_ceil(k / GROUP_SIZE), (k - 1) % GROUP_SIZE
            local line, j = math_floor((g - 1) / per), (g - 1) % per
            local inLine = math.min(per, groups - line * per)
            local total = inLine * span + (inLine - 1) * ggap
            local offset = j * (span + ggap) - total / 2
            if grow == "DOWN" then
                offset = j * (span + ggap) - full / 2
            elseif grow == "UP" then
                offset = full / 2 - span - j * (span + ggap)
            end
            local start = -band / 2 + line * (across + ggap)
            local x, y
            if rows then
                x, y = start + slot * (w + gap), -offset - room
                if RF.Mirrored() then x = -x - w end
            else
                x, y = offset, -start - slot * (hh + gap)
            end
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", holder, "CENTER", x, y)
            f:Show()
        else
            f:Hide()
        end
    end
    -- sample group numbers, on a layer above the samples
    holder.sampleLabels = holder.sampleLabels or {}
    if not holder.sampleLabelLayer then
        holder.sampleLabelLayer = CreateFrame("Frame", nil, holder)
        holder.sampleLabelLayer:SetAllPoints(holder)
    end
    holder.sampleLabelLayer:SetFrameLevel(holder:GetFrameLevel() + 30)
    for g = 1, MAX_GROUPS do
        local label = holder.sampleLabels[g]
        if not label then
            label = holder.sampleLabelLayer:CreateFontString(nil, "OVERLAY")
            holder.sampleLabels[g] = label
        end
        StyleGroupLabel(label, g)
        local first = previewTiles[(g - 1) * GROUP_SIZE + 1]
        label:ClearAllPoints()
        if first and g <= groups and db.groupNumbers and Mode() == "group" then
            RF.PlaceGroupLabel(label, first)
            label:Show()
        else
            label:Hide()
        end
    end

    local tw, th = TankSize()
    local _, _, tgap = Gaps(db)
    -- Tank Targets below the frames take room between them, as live
    if TT.Place() == "BOTTOM" then tgap = tgap + select(2, TT.Size(0, 0)) + TT.GAP end
    local tanksUp = Rows() and Grow() == "UP"
    for i, f in ipairs(tankPreview) do
        f:ClearAllPoints()
        if tanksUp then
            f:SetPoint("BOTTOM", tankHolder, "BOTTOM", 0, (i - 1) * (th + tgap))
        else
            f:SetPoint("TOP", tankHolder, "TOP", 0, -(i - 1) * (th + tgap))
        end
        f:SetShown(db.mainTanks and db.mainTanks.enabled ~= false)
        TT.PlaceSample(f, tw, th)
    end
    if tankHolder then tankHolder:SetSize(tw, MAX_TANKS * th + (MAX_TANKS - 1) * tgap) end
end

local function SampleTile(parent, ctx, sample)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f.ctx = ctx
    f.noAuras = true
    f.sample = sample
    Tile.Build(f, nil)
    f:Hide()
    pcall(Tile.Layout, f)   -- fonts and sizes before it is ever shown
    return f
end

local function EnsurePreview()
    if #previewTiles > 0 then return end
    for i = 1, MAX_RAID do previewTiles[i] = SampleTile(holder, raidCtx, SAMPLES[i]) end
    if tankHolder then
        tankPreview[1] = SampleTile(tankHolder, tankCtx, SAMPLES[1])
        tankPreview[2] = SampleTile(tankHolder, tankCtx, SAMPLES[6])
    end
end

--------------------------------------------------
-- 6. POSITION AND VISIBILITY
--------------------------------------------------
local function LayoutStore(key, layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db[key] = db[key] or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(db[key], layoutName)
end

-- A SPOT PER RAID SIZE: moved with a Raid Size picked, the raid keeps a spot for that size, beside the shared
-- one in the layout's store (store.small / medium / large). Without one it sits at the shared spot. The main
-- tanks keep one spot for every size.
RF.SPOT_TIERS = { "small", "medium", "large" }
function RF.SizeSpot(store, tier)
    if not store or tier == "all" then return nil end
    local own = rawget(store, tier)
    -- (the home layout's, but not for a layout with a shared spot of its own: that one was placed by hand)
    if own == nil and rawget(store, "point") == nil then own = store[tier] end
    return type(own) == "table" and own.point and own or nil
end
function RF.HasSizeSpots()
    local store = LayoutStore("layouts")
    for _, tier in ipairs(RF.SPOT_TIERS) do
        if RF.SizeSpot(store, tier) then return true end
    end
    return false
end
function RF.SaveSpot(_, layoutName, point, x, y)
    local store = LayoutStore("layouts", layoutName)
    if not store then return end
    x, y = math_floor(x + 0.5), math_floor(y + 0.5)
    local tier = RF.EditingSize() and sampleRaid or "all"
    if tier ~= "all" then
        store[tier] = { point = point, x = x, y = y }
        return
    end
    -- All Sizes: every size follows, as with its settings; saving the spot it already has costs the sizes nothing
    local was = store.point and store or DEFAULT_POSITION
    if was.point ~= point or (was.x or 0) ~= x or (was.y or 0) ~= y then
        for _, size in ipairs(RF.SPOT_TIERS) do
            if store[size] then store[size] = false end
        end
    end
    store.point, store.x, store.y = point, x, y
end

-- Revert Changes: the rows show whichever Raid Size is picked, so putting them back one by one wrote one size's values
-- into another. The raid keeps its own copy instead: every size's settings and spots, not the main tanks' (their box has
-- its own Revert) nor which Raid Size is picked.
RF.Revert = { SKIP = { enabled = true, layouts = true, tankLayouts = true, mainTanks = true } }
function RF.Revert.Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in next, a do if not RF.Revert.Same(value, b[key]) then return false end end
    for key in next, b do if a[key] == nil then return false end end
    return true
end
-- (into the same tables: other code holds them)
function RF.Revert.Fill(into, from, keep)
    for key in next, into do
        if from[key] == nil and not (keep and keep(key)) then into[key] = nil end
    end
    for key, value in next, from do
        if type(value) == "table" and type(rawget(into, key)) == "table" then
            RF.Revert.Fill(into[key], value)
        else
            into[key] = type(value) == "table" and CopyTable(value) or value
        end
    end
end
function RF.Revert.SkipSetting(key) return RF.Revert.SKIP[key] end
-- (the main tanks' sizes sit in the same store: "tanks:w")
function RF.Revert.TankValues(values)
    local tanks = {}
    for key, value in next, type(values) == "table" and values or {} do
        if type(key) == "string" and key:find("^tanks:") then tanks[key] = value end
    end
    return tanks
end
function RF.Revert.TanksOn()
    local db = RawDb()
    return db and db.mainTanks and db.mainTanks.enabled == true or false
end
function RF.Revert.save()
    local copy = { settings = {}, spots = {}, tanksOn = RF.Revert.TanksOn() }
    for key, value in next, RawDb() or {} do
        if not RF.Revert.SKIP[key] then copy.settings[key] = type(value) == "table" and CopyTable(value) or value end
    end
    for key, value in next, LayoutStore("layouts") or {} do
        copy.spots[key] = type(value) == "table" and CopyTable(value) or value
    end
    if type(copy.spots.values) == "table" then
        for key in next, RF.Revert.TankValues(copy.spots.values) do copy.spots.values[key] = nil end
        if next(copy.spots.values) == nil then copy.spots.values = nil end
    end
    return copy
end
function RF.Revert.restore(copy)
    local db, store = RawDb(), LayoutStore("layouts")
    if not (db and store) then return end
    local tanks = RF.Revert.TankValues(rawget(store, "values"))
    RF.Revert.Fill(db, copy.settings, RF.Revert.SkipSetting)
    RF.Revert.Fill(store, copy.spots)
    if next(tanks) then
        local values = rawget(store, "values")
        if type(values) ~= "table" then values = {} store.values = values end
        for key, value in next, tanks do values[key] = value end
    end
    -- (Main Tank Frames is a switch in the raid's own dialog)
    if RF.Revert.TanksOn() ~= copy.tanksOn then
        db.mainTanks = db.mainTanks or {}
        db.mainTanks.enabled = copy.tanksOn
    end
    -- (the tiles keep their Health / Power Text picks until this moves)
    if ns.BarText then ns.BarText.stamp = ns.BarText.stamp + 1 end
    RF:Refresh()
    -- (Show Player Frame in a Raid)
    if ns.UnitFrames and ns.UnitFrames.RefreshPartyHide then ns.UnitFrames:RefreshPartyHide() end
    if holder then LEM:RefreshFrameSettings(holder) end
end
function RF.Revert.same(copy) return RF.Revert.Same(copy, RF.Revert.save()) end

local function ApplyPosition(layoutName)
    if InCombatLockdown() then pendingLayout = true return end
    local store = LayoutStore("layouts", layoutName)
    local pos = RF.SizeSpot(store, RF.SizeTier()) or ((store and store.point) and store or DEFAULT_POSITION)
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
    if tankHolder then
        local t = LayoutStore("tankLayouts", layoutName)
        local tpos = (t and t.point) and t or TANK_DEFAULT_POSITION
        tankHolder:ClearAllPoints()
        tankHolder:SetPoint(tpos.point, UIParent, tpos.point, tpos.x or 0, tpos.y or 0)
    end
end

local function Mover(key)
    return function(_, layoutName, point, x, y)
        local store = LayoutStore(key, layoutName)
        if store then store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5) end
    end
end

local function TanksOn()
    local db = GetDb()
    return db and db.mainTanks and db.mainTanks.enabled == true or false
end

-- plain frames, so this also works in combat
local function HideSamples()
    for _, f in ipairs(previewTiles) do f:Hide() end
    for _, label in ipairs(holder.sampleLabels or {}) do label:Hide() end
    for _, f in ipairs(tankPreview) do f:Hide() end
end

-- in a raid only; in Edit Mode the samples show instead of the live tiles
local function ApplyVisibility()
    if InCombatLockdown() then pendingLayout = true return end
    local editing = IsEditing()
    for _, frame in ipairs({ holder, tankHolder }) do
        if editing then
            UnregisterStateDriver(frame, "visibility")
            frame:SetShown(frame == holder or TanksOn())
        elseif frame == holder or TanksOn() then
            RegisterStateDriver(frame, "visibility", "[group:raid] show; [@raid1,exists] show; hide")
        else
            UnregisterStateDriver(frame, "visibility")
            frame:Hide()
        end
    end
    if not editing then HideSamples() end
end

--------------------------------------------------
-- 7. REFRESH
--------------------------------------------------
local function Refresh()
    -- RF.sliceNext: the tiles' layout and drawing go to RF.QueueTile (a new raid size), else all of it now
    local sliced = RF.sliceNext
    RF.sliceNext = nil
    -- the tiles' settings copies first: whatever called this may have changed a setting
    RF.ForgetSettings()
    -- (a Reset Settings in Edit Mode runs this once, after its last setting: LEM:Defer)
    if LEM:Defer(Refresh) then return end
    if not holder then return end
    -- the tiles' optional events follow a setting at once, also when a fight holds the layout back
    for _, f in ipairs(tiles) do PF.SyncTileEvents(f) end
    if InCombatLockdown() then pendingLayout = true return end
    pendingLayout = false
    -- (the size laid out for now: a raid that grew while Edit Mode was open is no news after it)
    if not IsEditing() then RF.lastTier = RF.SizeTier() end
    EnsureHeaders()
    LayoutGroups()
    LayoutTanks()
    local editing = IsEditing()
    -- live tiles are hidden in Edit Mode: laid out on exit, not on every change
    if not editing then
        for _, f in ipairs(tiles) do
            -- the other Group Order's header is hidden and stops updating its tiles: they let go
            -- of their unit (17 unit events, 10 aura containers each) and aren't laid out; shown again,
            -- they take the unit their header kept
            local header = f:GetParent()
            if header and not header:IsShown() then
                if f.fuiUnit then Tile.SetUnit(f, nil) end
            elseif RF.starting then
                -- (login: nothing yet. The pass a frame later, RF:Init, lays out every tile of a shown header once,
                -- with a unit or not: a group formed in a fight shows tiles laid out before it)
            elseif sliced then
                RF.QueueTile(f, "layout")
            else
                local unit = f:GetAttribute("unit")
                if f.fuiUnit ~= unit then Tile.SetUnit(f, unit) end
                local ok, err = pcall(Tile.Layout, f)
                if not ok then geterrorhandler()(err) end
            end
        end
    end
    ApplyPosition()
    ApplyVisibility()
    if editing then
        -- only the samples of the raid size shown
        EnsurePreview()
        PlacePreview()
        for _, list in ipairs({ previewTiles, tankPreview }) do
            for _, f in ipairs(list) do
                if f:IsShown() then
                    -- logged (/fui errors): a failed layout leaves the samples at their old size
                    local ok, err = pcall(Tile.Layout, f)
                    if not ok then ns.LogError("Raid preview layout", err) end
                    Tile.UpdateAll(f)
                end
            end
        end
    elseif not sliced then
        -- (everything was just done: queued work would only repeat it)
        RF.ClearTileJobs()
        for _, f in ipairs(tiles) do
            if f:IsVisible() and f.fuiUnit then Tile.UpdateAll(f); Tile.UpdateRange(f) end
        end
    end
end

function RF:Refresh()
    Refresh()
end

--------------------------------------------------
-- 8. EDIT MODE SETTINGS
--------------------------------------------------

-- The Auras section for the raid and main tank frames (each with its get / set and view); a place
-- that clashes with another kind's is greyed out
local function AuraItems(get, set, d, view)
    local AURA_FIELDS = { "buffs", "debuffs", "dispels" }
    local function Place(field)
        return function(_, rootDescription, data)
            for _, p in ipairs(RAID_PLACES) do
                local radio = rootDescription:CreateRadio(p.text,
                    function(value) return get(field)() == value end,
                    function(value) data.set(nil, value) end, p.value)
                if p.value ~= "OFF" and radio.SetEnabled then
                    for _, other in ipairs(AURA_FIELDS) do
                        if other ~= field and Tile.PlacesClash(p.value, view[other]) then radio:SetEnabled(false) end
                    end
                end
            end
        end
    end
    -- (unset: what the place holds now, 3 in a corner or as many as fit across Top, Centre and Bottom)
    local function Amount(name, field, key, desc)
        return { name = name, kind = LEM.SettingType.Slider, default = 3, minValue = 1, maxValue = PF.INSIDE_MAX, valueStep = 1,
                 get = function() return math.min(PF.INSIDE_MAX, get(key)() or (Tile.AuraFit(view, get(field)() or "OFF")) or 3) end,
                 set = function(layoutName, value, fromReset)
                     if fromReset then value = nil end
                     set(key)(layoutName, value)
                 end,
                 desc = desc }
    end
    local items = {
        { name = L["Buffs"], kind = LEM.SettingType.Dropdown, default = d.buffs, values = RAID_PLACES, generator = Place("buffs"),
          get = get("buffs"), set = set("buffs"),
          desc = L["Buffs as Blizzard's raid frames pick them: mostly your own heals over time and buffs."] },
        { name = L["Debuffs"], kind = LEM.SettingType.Dropdown, default = d.debuffs, values = RAID_PLACES, generator = Place("debuffs"),
          get = get("debuffs"), set = set("debuffs"),
          desc = L["Debuffs as Blizzard's raid frames pick them: boss and role debuffs, priority debuffs, and the ones you can dispel."] },
        -- (the shared Hide Buffs, as on every other frame)
        K.HideBuffsSetting("OFF", get("hideBuffs", "OFF"), set("hideBuffs")),
        K.HideDebuffsSetting("OFF", get("hideDebuffs", "OFF"), set("hideDebuffs")),
        ns.PartyFrames.DispelHighlightSetting(d.dispelHighlight or "mine", get("dispelHighlight", "mine"), set("dispelHighlight")),
        { name = L["Dispel Icons"], kind = LEM.SettingType.Dropdown, default = d.dispels, values = RAID_PLACES, generator = Place("dispels"),
          get = get("dispels"), set = set("dispels"),
          desc = L["The symbol of each debuff type you can dispel (Magic, Curse, Disease, Poison)."] },
        { name = L["Buff Size"], kind = LEM.SettingType.Slider, default = d.auraSize or 14, minValue = 8, maxValue = 30, valueStep = 1,
          get = function() return ns.AuraSize(view, false, d.auraSize or 14) end, set = set("buffSize") },
        { name = L["Debuff Size"], kind = LEM.SettingType.Slider, default = d.auraSize or 14, minValue = 8, maxValue = 30, valueStep = 1,
          get = function() return ns.AuraSize(view, true, d.auraSize or 14) end, set = set("debuffSize") },
        Amount(L["Max Buffs"], "buffs", "buffAmount", L["How many buffs show. They take as many rows as they need."]),
        Amount(L["Max Debuffs"], "debuffs", "debuffAmount", L["How many debuffs show. They take as many rows as they need."]),
        { name = L["Only My Buffs"], kind = LEM.SettingType.Checkbox, default = true,
          get = get("onlyMyBuffs", true), set = set("onlyMyBuffs"),
          desc = L["Only the buffs you cast (your heals over time, your blessings). Off: everyone's buffs."] },
        { name = L["Only Dispellable Debuffs"], kind = LEM.SettingType.Checkbox, default = false,
          get = get("dispellableOnly", false), set = set("dispellableOnly"),
          desc = L["Only the debuffs you can dispel, plus boss debuffs and other important ones, as on Blizzard's raid frames."] },
    }
    return items
end

local function BuildSettings()
    local d = ns.defaults and ns.defaults.profile.unitframes.raid or {}
    -- every setting is the picked Raid Size's: its own once changed, else the shared one (RF.SHARED: one for all)
    local function get(key, default)
        return function()
            local raw = RawDb()
            if not raw then return default end
            local v
            if RF.SHARED[key] then v = raw[key] else v = RF.SizeValue(key, sampleRaid) end
            if v == nil then return default end
            return v
        end
    end
    local function set(key)
        return function(layoutName, value)
            local raw = RawDb()
            if not raw then return end
            if RF.SHARED[key] then
                raw[key] = value
            elseif sampleRaid == "all" then
                RF.SetAllSizes(raw, key, value)
                RF.SetSize(layoutName, raw, "all", key, value)
            else
                raw.sizes = raw.sizes or {}
                raw.sizes[sampleRaid] = raw.sizes[sampleRaid] or {}
                RF.SetSize(layoutName, raw.sizes[sampleRaid], sampleRaid, key, value)
            end
            Refresh()
        end
    end
    local Section, settings = K.EditSections()
    Section("Raid", {
        -- a warning above Raid Size: changes made on one size stay there, which players can take for
        -- settings that don't save (an Expander with no rows: a note line, kept first in its section)
        { name = "|cffff9933" .. L["Pick a Raid Size to give it its own settings."] .. "|r",
          kind = LEM.SettingType.Expander, static = true, hideArrow = true,
          get = function() return true end, set = function() end },
        -- (it also picks which raid size the Size section sets; searchable as Sample Raid). All Sizes first and
        -- the default: a change there reaches every size
        { name = L["Raid Size"], search = L["Sample Raid"], kind = LEM.SettingType.Dropdown, default = "all",
          values = { { text = L["All Sizes"], value = "all", isRadio = true },
                     { text = L["Up to 10 Players"], value = "small", isRadio = true }, { text = L["Up to 25 Players"], value = "medium", isRadio = true },
                     { text = L["Up to 40 Players"], value = "large", isRadio = true } },
          desc = L["Which raids your changes apply to:\n* All Sizes: every raid size\n* A size: only raids of that size, and its sample shows. Drag the frames to give it its own position"],
          get = function() return sampleRaid end,
          set = function(_, value)
              sampleRaid = value
              Refresh()
              -- the Size sliders show the picked size's own values, not the last size's
              if holder then LEM:RefreshFrameSettings(holder) end
          end },
        -- (for columns Down / Up read as Right / Left, as on the party frames in a row)
        { name = L["Growth"], kind = LEM.SettingType.Dropdown, default = "CENTER",
          values = function()
              if not Rows() then
                  return { { text = L["Centre"], value = "CENTER", isRadio = true },
                           { text = L["Right"], value = "DOWN", isRadio = true }, { text = L["Left"], value = "UP", isRadio = true } }
              end
              return { { text = L["Centre"], value = "CENTER", isRadio = true },
                       { text = L["Down"], value = "DOWN", isRadio = true }, { text = L["Up"], value = "UP", isRadio = true } }
          end,
          desc = L["Which way the raid grows as groups join. Rows grow down or up, columns right or left. The main tank frames follow rows."],
          get = get("grow", "CENTER"), set = set("grow") },
        -- ("Group Order": "Sort By" is the aura order everywhere else; found by "Sort By" too)
        { name = L["Group Order"], search = L["Sort By"], kind = LEM.SettingType.Dropdown, default = "GROUP",
          values = { { text = L["Group"], value = "GROUP", isRadio = true },
                     { text = L["Group, Tanks First"], value = "GROUPTANK", isRadio = true },
                     { text = L["Group, by Role"], value = "GROUPROLE", isRadio = true },
                     { text = L["Role"], value = "ROLE", isRadio = true }, { text = L["Class"], value = "CLASS", isRadio = true } },
          desc = L["The Group choices keep each raid group together; by Role puts tanks first, then damage, then healers. Role and Class fill rows of five."],
          get = get("sort", "GROUP"), set = set("sort") },
        { name = L["Orientation"], search = L["Groups"], kind = LEM.SettingType.Dropdown, default = "ROWS",
          values = { { text = L["Rows"], value = "ROWS", isRadio = true }, { text = L["Columns"], value = "COLUMNS", isRadio = true } },
          get = get("orientation", "ROWS"),
          -- (Growth's choices read Right / Left for columns: the dialog redraws them)
          set = function(layoutName, value)
              set("orientation")(layoutName, value)
              if LEM.RefreshOpenSettings then LEM:RefreshOpenSettings() end
          end },
        -- (between the bars: 0 makes them touch; Gaps migrates old values first, a new profile's too: so the default here
        -- is what it starts with)
        { name = L["Frame Gap"], search = L["Spacing"], kind = LEM.SettingType.Slider, default = (d.spacing or 10) + 2 * K.INSET, minValue = 0, maxValue = 40, valueStep = 1,
          get = function() Gaps(RawDb()); return get("spacing", 10)() end, set = set("spacing"),
          desc = L["The gap between the bars. 0 makes them touch."] },
        { name = L["Group Gap"], search = L["Group Spacing"], kind = LEM.SettingType.Slider, default = (d.groupSpacing or 10) + 2 * K.INSET, minValue = 0, maxValue = 60, valueStep = 1,
          get = function() Gaps(RawDb()); return get("groupSpacing", 10)() end, set = set("groupSpacing"),
          desc = L["The gap between the groups, measured between the bars."] },
        -- (its least follows the Raid Size picked: RF.PerLineMin, read each time the dialog draws the slider)
        setmetatable({ name = L["Groups per Line"], search = L["Groups per Row"], kind = LEM.SettingType.Slider, default = MAX_GROUPS,
          maxValue = MAX_GROUPS, valueStep = 1,
          get = function() return RF.PerLine() end, set = set("groupsPerLine"),
          hidden = function() return Mode() ~= "group" end,
          desc = L["How many groups go in a line before the next ones start a new line: below with Columns, beside with Rows. 8 keeps them in one line."] },
          { __index = function(_, key) if key == "minValue" then return RF.PerLineMin() end end }),
        { name = L["Group Numbers"], kind = LEM.SettingType.Checkbox, default = d.groupNumbers ~= false, get = get("groupNumbers", false), set = set("groupNumbers"),
          hidden = function() return Mode() ~= "group" end },
        { name = L["Mirror Frame"], kind = LEM.SettingType.Checkbox, default = false, get = get("mirror", false), set = set("mirror"),
          hidden = function() return not Rows() end,
          desc = L["Fills each row from right to left, so the first player is on the right."] },
        { name = L["Main Tank Frames"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return TanksOn() end,
          set = function(_, value)
              local db = GetDb()
              if not db then return end
              db.mainTanks = db.mainTanks or {}
              db.mainTanks.enabled = value
              Refresh()
          end,
          desc = L["The raid's main tanks in a small frame of their own (set by the raid leader)."] },
        -- as the party frames' Show My Frame in a Party (saved the other way round: hidePlayerInRaid)
        { name = L["Show Player Frame in a Raid"], kind = LEM.SettingType.Checkbox, default = true,
          get = function(...) return not get("hidePlayerInRaid", false)(...) end,
          set = function(_, value)
              local db = GetDb()
              if not db then return end
              db.hidePlayerInRaid = not value
              if ns.UnitFrames.RefreshPartyHide then ns.UnitFrames:RefreshPartyHide() end
          end,
          desc = L["Your player and pet frames stay shown while you're in a raid. Off: they hide in a raid and come back solo and in a party."] },
    })

    -- the frame's own rows: Size and Text here, Behaviour after Look (Core.lua ns.SplitFrameItems)
    local frameItems = {
        -- (per Raid Size: RF.SizeValue)
        { name = L["Width"], kind = LEM.SettingType.Slider, default = DEFAULT_W, minValue = 40, maxValue = 200, valueStep = 1,
          get = get("width", DEFAULT_W), set = set("width") },
        { name = L["Height"], kind = LEM.SettingType.Slider, default = DEFAULT_H, minValue = 20, maxValue = 100, valueStep = 1,
          get = get("height", DEFAULT_H), set = set("height") },
        { name = L["Power Height"], search = L["Power Bar Height"], kind = LEM.SettingType.Slider, default = d.powerHeight or 4, minValue = 0, maxValue = 15, valueStep = 1,
          get = get("powerHeight", 4), set = set("powerHeight"), formatter = function(value) return value == 0 and _G.OFF or value end },
        -- the unit frames picker with the Centre slot only, as the party Raid Style
        -- (PartyFrames.lua PF.MidOn); the old Health / Power Text choice converts once
        ns.BarText.Setting({ name = L["Health Text"], bar = "health", unit = "raid", db = RawDb, changed = function() Refresh() end,
            style = function() return "tile" end, desc = ns.PartyFrames.MID_DESC }),
        ns.BarText.Setting({ name = L["Power Text"], bar = "power", unit = "raid", db = RawDb, changed = function() Refresh() end,
            style = function() return "tile" end, desc = ns.PartyFrames.MID_DESC }),
        ns.BarText.ShowNameSetting({ db = GetDb, changed = function() Refresh() end, first = ns.BarText.OldFirstOnly }),
        ns.UnitFrames.Kit.ValuesOnHoverSetting(get("valuesOnHover"), set("valuesOnHover")),
        { name = L["Only Mana Power Bars"], kind = LEM.SettingType.Checkbox, default = false,
          get = get("powerManaOnly", false), set = set("powerManaOnly"),
          desc = L["Power bars only for classes that use mana. Warriors and rogues get the room for health instead."] },
        -- (in Frame: it changes how the frame behaves, not how it looks; main tanks follow it)
        { name = L["Range Check"], kind = LEM.SettingType.Checkbox, default = true,
          desc = L["The frame fades while the unit is out of range."],
          get = get("rangeCheck", true), set = set("rangeCheck") },
        -- Behaviour; main tanks and their targets follow it
        K.HealthColorSetting(get("healthColor", "off"), set("healthColor")),
    }
    local sizeItems, textItems, behaviourItems = ns.SplitFrameItems(frameItems)
    Section("Size", sizeItems)
    Section("Text", textItems)

    local overheal, overhealTexture = PF.OverhealSettings(get, set)
    Section("Look", {
        { name = L["Bar Texture"], kind = LEM.SettingType.Dropdown, default = d.texture, values = K.BuildTextureValues(),
          get = get("texture", d.texture), set = set("texture") },
        { name = L["Border"], kind = LEM.SettingType.Dropdown, default = d.border, values = K.BuildBorderValues(false),
          -- (every style, Forever Style too: raid tiles are never on its plate)
          get = get("border", d.border), set = set("border") },
        -- (the main tanks follow it)
        { name = L["Absorb Texture"], kind = LEM.SettingType.Dropdown, default = d.absorbTexture or "FlareUI Shield", values = K.BuildAbsorbValues(),
          get = get("absorbTexture", "FlareUI Shield"), set = set("absorbTexture"),
          desc = L["The texture of the shield (absorb) over the health bar."] },
        -- (main tanks follow it)
        K.BgOpacitySetting(K.BAR_BG_OPACITY, get("bgOpacity", K.BAR_BG_OPACITY), set("bgOpacity")),
        K.ClassColorSetting(function() return ns.ClassColorsOn(GetDb()) end, set("classColor")),
        K.SmoothBarsSetting(get("smoothBars", false), set("smoothBars")),
        -- (main tanks follow it)
        K.BarEdgeGlowSetting(get("barEdgeGlow", false), set("barEdgeGlow")),
        K.DamageTrailSetting(get("damageTrail"), set("damageTrail")),
        -- (main tanks follow them)
        overheal, overhealTexture,
        -- Threat Glow: in Look, right after Class Colours (Core.lua order); main tanks follow it
        { name = L["Threat Glow"], kind = LEM.SettingType.Checkbox, default = true,
          desc = L["The border lights up in the threat colour while this member has aggro, and the health bar flashes: tanks about to lose aggro, others about to pull it."],
          get = function() return get("threatGlow", true)() ~= false end, set = set("threatGlow") },
    })
    Section("Behaviour", behaviourItems)

    Section("Auras", ns.AuraOrder.With(AuraItems(get, set, d, raidView), get, set))
    -- (the main tanks follow them)
    Section("Heal Spots", PF.SpotSettings(get, set))

    local iconItems = {}
    local sample = { ctx = raidCtx }   -- the icon switches read the raid settings through it
    for _, key in ipairs(Tile.ICON_ORDER) do
        iconItems[#iconItems + 1] = { name = Tile.ICON_LABELS[key], kind = LEM.SettingType.Checkbox, default = not (ns.PartyFrames.ICON_OFF or {})[key],
            get = function() return Tile.IconShown(key, sample) end,
            set = function(_, value)
                local store = Tile.IconStore(key, true, sample)
                if not store then return end
                store.shown = value
                Refresh()
            end }
    end
    Section("Icons", iconItems)
    -- last: Visibility, the fade speeds and Faded Opacity (Visibility.lua); the main tanks fade with it
    if ns.Visibility and ns.Visibility.GroupFrameSettings then
        Section("Fading", ns.Visibility:GroupFrameSettings("raid"))
    end
    return settings
end

local function BuildTankSettings()
    -- a main tank setting: its own, else the raid's (TANK_OWN), else the default
    local function get(key, default)
        return function()
            local db = GetDb()
            local mt = db and db.mainTanks
            local v = mt and mt[key]
            if v == nil and TANK_OWN[key] and db then v = db[key] end
            if v == nil then return default end
            return v
        end
    end
    local function set(key)
        return function(layoutName, value)
            local db = GetDb()
            if not db then return end
            db.mainTanks = db.mainTanks or {}
            RF.SetSize(layoutName, db.mainTanks, "tanks", key, value)
            Refresh()
        end
    end
    local raidD = ns.defaults and ns.defaults.profile.unitframes.raid or {}
    local d = setmetatable({}, { __index = function(_, k)
        local own = raidD.mainTanks and raidD.mainTanks[k]
        if own ~= nil then return own end
        return raidD[k]
    end })
    local Section, settings = K.EditSections()
    -- a group section and Size, as on the raid frames (the rest of their look follows the raid's)
    Section("Main Tanks", {
        { name = "|cffaaaaaa" .. L["Text, look and fading follow the raid frames."] .. "|r",
          kind = LEM.SettingType.Expander, static = true, hideArrow = true,
          get = function() return true end, set = function() end },
        -- (between the bars, as the raid's Frame Gap: 0 makes them touch)
        { name = L["Frame Gap"], search = L["Spacing"], kind = LEM.SettingType.Slider, default = 10 + 2 * K.INSET, minValue = 0, maxValue = 40, valueStep = 1,
          get = function() Gaps(RawDb()); return get("spacing", 10)() end, set = set("spacing"),
          desc = L["The gap between the bars. 0 makes them touch."] },
        { name = L["Tank Targets"], kind = LEM.SettingType.Dropdown, default = "OFF",
          values = { { text = L["Off"], value = "OFF", isRadio = true },
                     { text = L["Below the Frame"], value = "BOTTOM", isRadio = true },
                     { text = L["Right of the Frame"], value = "RIGHT", isRadio = true },
                     { text = L["Left of the Frame"], value = "LEFT", isRadio = true } },
          get = get("tankTargets", "OFF"), set = set("tankTargets"),
          desc = L["What each main tank is targeting, in a small frame under theirs or beside it."] },
        -- (as Party Targets) 0 = follow the tank's frame
        { name = L["Target Frame Width"], kind = LEM.SettingType.Slider, default = 0, minValue = 0, maxValue = 240, valueStep = 1,
          formatter = function(value) return value == 0 and L["Auto"] or value end,
          get = function() return get("targetWidth", 0)() or 0 end,
          set = function(layoutName, value) set("targetWidth")(layoutName, value ~= 0 and value or nil) end,
          hidden = function() return TT.Place() == "OFF" end },
        { name = L["Target Frame Height"], kind = LEM.SettingType.Slider, default = 0, minValue = 0, maxValue = 60, valueStep = 1,
          formatter = function(value) return value == 0 and L["Auto"] or value end,
          get = function() return get("targetHeight", 0)() or 0 end,
          set = function(layoutName, value) set("targetHeight")(layoutName, value ~= 0 and value or nil) end,
          hidden = function() return TT.Place() == "OFF" end },
        -- (as Party Targets) Target Border (None until picked) and Show Target Markers (off)
        { name = L["Target Border"], kind = LEM.SettingType.Dropdown, default = "None", values = K.BuildBorderValues(false),
          get = get("targetBorder", "None"), set = set("targetBorder"),
          hidden = function() return TT.Place() == "OFF" end },
        { name = L["Show Target Markers"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return get("targetMarkers", false)() == true end, set = set("targetMarkers"),
          desc = L["The raid marker of what each main tank is targeting, on their target's frame."],
          hidden = function() return TT.Place() == "OFF" end },
    })
    Section("Size", {
        { name = L["Width"], kind = LEM.SettingType.Slider, default = 182, minValue = 40, maxValue = 240, valueStep = 1, get = get("w", 182), set = set("w") },
        { name = L["Height"], kind = LEM.SettingType.Slider, default = 60, minValue = 20, maxValue = 100, valueStep = 1, get = get("h", 60), set = set("h") },
        { name = L["Power Height"], search = L["Power Bar Height"], kind = LEM.SettingType.Slider, default = d.powerHeight or 4, minValue = 0, maxValue = 15, valueStep = 1,
          get = get("powerHeight", 4), set = set("powerHeight"), formatter = function(value) return value == 0 and _G.OFF or value end },
    })
    Section("Auras", ns.AuraOrder.With(AuraItems(get, set, d, tankView), get, set))
    return settings
end

--------------------------------------------------
-- 9. EVENTS
--------------------------------------------------
local function ForTiles(fn)
    for _, f in ipairs(tiles) do
        if f.fuiUnit and f:IsVisible() then fn(f) end
    end
end

-- TILE WORK SPREAD OVER FRAMES: a new raid size (leaving a battleground) laid out and drew 40 tiles in one
-- script, and the roster pass after a loading screen drew them all again: the game could cut the script off
-- ("script ran too long") and tiles kept their old bars until a /reload. Those passes queue each tile
-- instead, and RF.TILES_PER_FRAME of them run a frame. A tile is queued once, with its biggest job:
-- layout (unit, size, drawn in full) > draw (drawn in full) > roster (RF.RosterTile).
-- RF.jobs[f]: the job's kind; RF.jobBurst[f]: the roster burst it came from (no table per job)
RF.TILES_PER_FRAME = 5
RF.JOB_RANK = { roster = 1, draw = 2, layout = 3 }
RF.jobs, RF.jobBurst, RF.jobOrder = {}, {}, {}
function RF.ClearTileJobs()
    wipe(RF.jobs)
    wipe(RF.jobBurst)
    wipe(RF.jobOrder)
end
function RF.QueueTile(f, kind, burstStart)
    local queued = RF.jobs[f]
    if queued then
        if RF.JOB_RANK[kind] > RF.JOB_RANK[queued] then RF.jobs[f] = kind end
        return
    end
    RF.jobs[f], RF.jobBurst[f] = kind, burstStart
    RF.jobOrder[#RF.jobOrder + 1] = f
    if not RF.jobsRunning then
        RF.jobsRunning = true
        C_Timer.After(0, RF.RunTileJobs)
    end
end
function RF.RunTileJob(f, kind, burst)
    if kind == "layout" then
        -- (a fight holds layouts back: the whole Refresh runs again after it)
        if InCombatLockdown() then pendingLayout = true return end
        local header = f:GetParent()
        if header and not header:IsShown() then
            if f.fuiUnit then Tile.SetUnit(f, nil) end
            return
        end
        local unit = f:GetAttribute("unit")
        if f.fuiUnit ~= unit then Tile.SetUnit(f, unit) end
        local ok, err = pcall(Tile.Layout, f)
        if not ok then geterrorhandler()(err) end
        if f:IsVisible() and f.fuiUnit then Tile.UpdateAll(f); Tile.UpdateRange(f) end
        RF.jobs[f], RF.jobBurst[f] = nil, nil   -- (a new unit just queued its drawing: done above)
    elseif f.fuiUnit and f:IsVisible() then
        if kind == "draw" then Tile.UpdateAll(f) else RF.RosterTile(f, burst, false) end
    end
end
function RF.RunTileJobs()
    -- Edit Mode lays out its samples and hides the live tiles: their work goes
    if IsEditing() then RF.ClearTileJobs() end
    local order, done = RF.jobOrder, 0
    -- (the frame's shared time budget, ns.WorkLeft; RF.TILES_PER_FRAME only where no clock can be read)
    while #order > 0 and ns.WorkLeft(done, RF.TILES_PER_FRAME) do
        local f = table.remove(order, 1)
        local kind, burst = RF.jobs[f], RF.jobBurst[f]
        RF.jobs[f], RF.jobBurst[f] = nil, nil
        if kind then
            done = done + 1
            local ok, err = pcall(RF.RunTileJob, f, kind, burst)
            if not ok then geterrorhandler()(err) end
        end
    end
    if #order > 0 then C_Timer.After(0, RF.RunTileJobs) else RF.jobsRunning = false end
end

-- The roster pass for one tile. Another player behind its unit (or one whose GUID can't be read, or a
-- tile never drawn for anyone): drawn in full. The same player: only what a roster change can bring
-- them (leader or assistant, role, and the threat flash and power bar that follow the role); the rest
-- has unit events of its own. full: after a loading screen, every tile in full.
function RF.RosterTile(f, burstStart, full)
    local drawn = f.paintedGUID
    local guid = drawn and UnitGUID(f.fuiUnit)
    local same = drawn and canaccessvalue(guid) and guid == drawn or false
    -- handed this unit since the burst began: already drawn in full (SetTileUnit)
    if same and f.unitSetAt and f.unitSetAt >= burstStart then return end
    if full or not same then Tile.UpdateAll(f) return end
    Tile.UpdateLeader(f)
    Tile.UpdateRole(f)
    Tile.UpdateThreat(f)
    Tile.UpdatePower(f)
end

function RF:OnGlobalEvent(event)
    if event == "PLAYER_REGEN_ENABLED" then
        -- (the layout a fight held back is never urgent: a few tiles a frame)
        if pendingLayout then RF.sliceNext = true; Refresh() end
        if RF.stackPending then RF.StackGroupFrames() end
        return
    end
    if IsEditing() then return end
    if event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ENTERING_WORLD" then
        -- a new raid size: its own settings (Refresh waits out a fight)
        local tier = RF.SizeTier()
        if RF.lastTier ~= tier then
            RF.lastTier = tier
            RF.ForgetSettings()   -- (the copies hold the last size's values)
            local db = GetDb()
            -- (the first size seen too: at login the group may not be known yet when the frames are laid out)
            -- (Groups per Line under 8: the frame's size and the lines' start follow the raid's size)
            local wraps = db and Mode() == "group" and (tonumber(db.groupsPerLine) or MAX_GROUPS) < MAX_GROUPS
            if db and (wraps or db.sizes and next(db.sizes) or RF.HasSizeSpots()) then RF.sliceNext = true; Refresh() end
        end
        -- a loading screen: every tile drawn in full in the pass
        if event == "PLAYER_ENTERING_WORLD" then RF.rosterFull = true end
        -- one pass for a burst (a raid forming)
        if not rosterPending then
            rosterPending = true
            local burstStart = GetTime()
            C_Timer.After(0.2, function()
                rosterPending = false
                local full = RF.rosterFull
                RF.rosterFull = nil
                if IsEditing() then return end
                -- (a few tiles a frame: after a loading screen every one is drawn in full)
                ForTiles(function(f) RF.QueueTile(f, full and "draw" or "roster", burstStart) end)
            end)
        end
        return
    end
    if event == "READY_CHECK_FINISHED" then
        if readyHold then readyHold:Cancel() end
        readyHold = C_Timer.NewTimer(READY_CHECK_HOLD, function()
            readyHold = nil
            for _, f in ipairs(tiles) do f.lastReady = nil; if f.fuiUnit then Tile.UpdateReadyCheck(f) end end
        end)
    elseif event == "READY_CHECK" then
        if readyHold then readyHold:Cancel(); readyHold = nil end
        for _, f in ipairs(tiles) do f.lastReady = nil end   -- (the last check's answers)
    end
    local update
    if event == "PLAYER_TARGET_CHANGED" then
        update = Tile.UpdateTarget
    elseif event == "RAID_TARGET_UPDATE" then
        update = Tile.UpdateRaidIcon
    elseif event == "READY_CHECK" or event == "READY_CHECK_CONFIRM" or event == "READY_CHECK_FINISHED" then
        update = Tile.UpdateReadyCheck
    elseif event == "INCOMING_SUMMON_CHANGED" or event == "INCOMING_RESURRECT_CHANGED" then
        update = Tile.UpdateStatus
    elseif event == "PARTY_LEADER_CHANGED" then
        update = Tile.UpdateLeader
    elseif event == "PLAYER_ROLES_ASSIGNED" then
        ForTiles(Tile.UpdateRole)
        ForTiles(Tile.UpdateThreat)   -- (who flashes for what follows the role)
        update = Tile.UpdatePower
    end
    if update then ForTiles(update) end
end

local GLOBAL_EVENTS = {
    "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_TARGET_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED",
    "INCOMING_SUMMON_CHANGED", "INCOMING_RESURRECT_CHANGED", "PLAYER_ENTERING_WORLD",
    "PLAYER_REGEN_ENABLED",
}

-- Range comes from UNIT_IN_RANGE_UPDATE; every second the tiles re-check it (in case an event was
-- missed) and their aura reach, which has no event
local function StartRangeTicker()
    -- one fifth of the tiles per tick, so a 40-man raid never checks them all in one frame
    local slice = 0
    C_Timer.NewTicker(RANGE_INTERVAL / 5, function()
        if not holder:IsShown() or IsEditing() then return end
        slice = slice % 5 + 1
        for i = slice, #tiles, 5 do
            local f = tiles[i]
            if f.fuiUnit and f:IsVisible() then Tile.UpdateRange(f) end
        end
    end)
    -- (Tank Targets' own re-read starts and stops with its layout: TT.SetTicking)
end

-- Edit Mode: the party and raid frames overlap, so the party goes a strata above (everything else here
-- is LOW already) and their tiles never interleave. Children keep the strata they were created with,
-- hence the recursion.
local GROUP_LAYERS = { FlareUI_Party = "MEDIUM" }
local layerNow = {}   -- frame name -> the strata it was last given
-- (frames and their siblings as varargs: no table per frame over thousands of tile parts)
-- An aura container's buttons are locked while auras are secret (addon restrictions, instances): they
-- are skipped, and keep the strata of the container they live in.
local function SetLayer(strata, frame, ...)
    if not frame then return end
    if not frame:IsForbidden() and pcall(frame.SetFrameStrata, frame, strata) then
        SetLayer(strata, frame:GetChildren())
    end
    return SetLayer(strata, ...)
end
-- The Edit Mode boxes that take the mouse, in the same order as the tiles: the party's over the raid's.
-- They all start on MEDIUM at 1000, but a frame's new strata sends its box down with it, so the party's is
-- lifted again. The raid's go on the raid's own strata: under the party's box and its pets' and targets'.
local BOX_LEVEL = 1000
function RF.StackBoxes()
    local boxes = LEM.frameSelections
    if type(boxes) ~= "table" then return end
    for name, strata in pairs({ FlareUI_Party = "MEDIUM", FlareUI_Raid = "LOW", FlareUI_RaidTanks = "LOW" }) do
        local box = _G[name] and boxes[_G[name]]
        if box then
            box:SetFrameStrata(strata)
            box:SetFrameLevel(BOX_LEVEL)
        end
    end
end
local function StackGroupFrames()
    -- (in a fight, such as leaving Edit Mode in one: once it ends)
    if InCombatLockdown() then RF.stackPending = true return end
    RF.stackPending = nil
    local editing = IsEditing()
    for name, strata in pairs(GROUP_LAYERS) do
        local frame = _G[name]
        local wanted = editing and strata or "LOW"
        if frame and layerNow[name] ~= wanted then
            layerNow[name] = wanted
            SetLayer(wanted, frame)
        end
    end
    RF.StackBoxes()
end
RF.StackGroupFrames = StackGroupFrames   -- (for the fight's end, handled above)

-- hide Blizzard's raid frames (the raid manager stays)
local function HideBlizzardRaid()
    if _G.CompactRaidFrameContainer then
        K.HardHide("CompactRaidFrameContainer")
        ns.UnitFrames.GroupQuiet.Park("CompactRaidFrameContainer")
    end
end

--------------------------------------------------
-- 10. PUBLIC
--------------------------------------------------
function RF:ShouldLoad()
    local db = K and K.GetDb()
    return db and db.enabled and db.raid and db.raid.enabled and Tile and true or false
end

-- Out of a raid at login, the raid frames are built a moment later (RF.BUILD_DELAY seconds, out of a fight), or at
-- once when a raid forms first: their ~50 tiles were the biggest piece of FlareUI's login frame left
-- (~85 ms). In a raid at login (a /reload in one), at once as before. Secure frames: never built in a fight.
RF.BUILD_DELAY = 3
function RF:Init()
    if self.initialized or self.buildQueued or not (K and Tile) then return end
    if IsInRaid() then return self:Build() end
    self.buildQueued = true
    local waiter = CreateFrame("Frame")
    RF.buildWaiter = waiter
    waiter:RegisterEvent("GROUP_ROSTER_UPDATE")
    waiter:SetScript("OnEvent", function() if IsInRaid() then RF:Build() end end)
    C_Timer.After(RF.BUILD_DELAY, function() RF:Build() end)
end
function RF:Build()
    if self.initialized then return end
    if RF.buildWaiter then RF.buildWaiter:UnregisterAllEvents() RF.buildWaiter = nil end
    if InCombatLockdown() then
        -- secure frames cannot be created in combat (a /reload mid-fight): wait for it to end
        self:RegisterEvent("PLAYER_REGEN_ENABLED", function()
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self:Build()
        end)
        return
    end
    RF.starting = true   -- (until the first Refresh below: tiles made meanwhile wait for the queue)
    if not holder then
        RF.MergeSizeText()   -- (Health / Power Text kept under a Raid Size by older saves: back once)
        holder = CreateFrame("Frame", "FlareUI_Raid", UIParent, "SecureHandlerStateTemplate")
        holder:SetFrameStrata("LOW")
        holder:SetClampedToScreen(true)
        holder:SetSize(400, 400)
        holder.editModeName = "FlareUI " .. L["Raid Frames"]
        holder:SetAttribute("layout", LAYOUT_SNIPPET)

        tankHolder = CreateFrame("Frame", "FlareUI_RaidTanks", UIParent, "SecureHandlerStateTemplate")
        tankHolder:SetFrameStrata("LOW")
        tankHolder:SetClampedToScreen(true)
        tankHolder:SetSize(110, 120)
        tankHolder.editModeName = "FlareUI " .. L["Main Tanks"]
        local tanks = NewHeader("FlareUI_RaidTanksHeader", tankHolder, tankCtx, MAX_TANKS)
        tanks:SetAttribute("groupFilter", "MAINTANK")
        -- no more than the frame has room for, and tiles can't be made in combat
        tanks:SetAttribute("unitsPerColumn", MAX_TANKS)
        tanks:SetAttribute("maxColumns", 1)
        headers.tanks = tanks
        Precreate(tanks)
    end
    -- Out of a raid, the groups one a frame (five tiles each): all of them in one frame were a 68 ms stutter
    -- after the loading screen. In a raid (or one formed meanwhile), the rest at once.
    if Mode() == "group" and not IsInRaid() then
        for k = 1, MAX_GROUPS do
            if not headers[k] then
                RF.MakeGroupHeader(k)
                C_Timer.After(0, function() RF:Build() end)
                return
            end
        end
    end
    self.initialized = true
    -- its Fading (Visibility.lua): the holder exists now
    if ns.Visibility and ns.Visibility.Refresh then C_Timer.After(0, function() ns.Visibility:Refresh() end) end

    local ok, err = pcall(Refresh)
    RF.starting = nil
    -- (the raid size known now: PLAYER_ENTERING_WORLD, in this same frame, starts no second pass unless it changes)
    RF.lastTier = RF.SizeTier()
    -- (reported, not raised: raising here left Blizzard's raid frames up and ours without their events)
    if not ok then geterrorhandler()(err) end

    LEM:AddFrame(holder, RF.SaveSpot, DEFAULT_POSITION, holder.editModeName)
    LEM:AddFrameSettings(holder, function() return BuildSettings() end)
    LEM.revertState = LEM.revertState or {}
    LEM.revertState[holder] = RF.Revert
    LEM:AddFrame(tankHolder, Mover("tankLayouts"), TANK_DEFAULT_POSITION, tankHolder.editModeName)
    LEM:AddFrameSettings(tankHolder, function() return BuildTankSettings() end)
    HideBlizzardRaid()

    for _, event in ipairs(GLOBAL_EVENTS) do self:RegisterEvent(event, "OnGlobalEvent") end

    LEM:RegisterCallback("layout", function(layoutName)
        if RF.ApplySizes(layoutName) then Refresh() end
        ApplyPosition(layoutName)
    end)
    LEM:RegisterCallback("enter", function()
        Refresh()
        StackGroupFrames()
    end)
    local function EndPreview()
        HideSamples()
        StackGroupFrames()
        RF.sliceNext = true
        Refresh()
    end
    LEM:RegisterCallback("exit", EndPreview)
    ns.OnEditFight(function()
        if IsEditing() then Refresh() StackGroupFrames() else EndPreview() end
    end)

    StartRangeTicker()
    -- (again once everything has loaded, a few tiles a frame)
    C_Timer.After(0, function() RF.sliceNext = true; Refresh() end)
end

-- Total RP 3 sent new data: the names again (Core.lua ns.RP)
if ns.RP and Tile and Tile.UpdateName then
    ns.RP.OnChange(function()
        for _, t in ipairs(tiles) do
            if t.fuiUnit and t:IsVisible() and UnitExists(t.fuiUnit) then Tile.UpdateName(t) end
        end
    end)
end
