local _, ns = ...
local L = ns.L

--------------------------------------------------
-- PARTY FRAMES
-- The player (optional) and up to four party members, Classic or Raid-Style, each style with its own
-- settings; also the tile kit the raid and boss frames build on. Secret-safe: values go straight
-- into widgets and readable() guards every Lua test. Blizzard's PartyFrame is hidden.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.PartyFrames = ns.PartyFrames or {}
local PF = ns.PartyFrames
ns.modules["PartyFrames"] = PF

LibStub("AceEvent-3.0"):Embed(PF)

--------------------------------------------------
-- 2. UPVALUES / CONSTANTS
--------------------------------------------------
local _G = _G
local pairs, ipairs, type, pcall, tostring = pairs, ipairs, type, pcall, tostring
local math_floor, math_max, math_min = math.floor, math.max, math.min
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local LEM = LibStub("FlareEditMode")
local K = ns.UnitFrames and ns.UnitFrames.Kit

-- the aura shape and timer shared with the unit frames
local function UFAura(field, default)
    local db = K and K.GetDb and K.GetDb()
    local value = db and db[field]
    if value == nil then return default end
    return value
end

local canaccessvalue = canaccessvalue or function() return true end
local function readable(v) if canaccessvalue(v) then return v end end

local MAX_MEMBERS = 4
local SLOT_UNITS = { [0] = "player", "party1", "party2", "party3", "party4" }
local PET_UNITS  = { [0] = "pet", "partypet1", "partypet2", "partypet3", "partypet4" }
local TARGET_UNITS = { [0] = "target", "party1target", "party2target", "party3target", "party4target" }
local BASE_POSITION = { point = "LEFT", x = 10, y = 0 }
-- Edit Mode keeps a reference to this table: ApplyPosition refills it for the style in use
local DEFAULT_POSITION = { point = "LEFT", x = 10, y = 0 }
local PET_GAP = 2
local TARGET_GAP = 6                 -- gap between a party frame and its target
local TARGET_INTERVAL = 0.2          -- a member's target sends no health events: re-read this often
local PREVIEW_HOSTILE_RGB = { 0.87, 0.27, 0.27 }
local AURA_SPACING = 2
local AURA_CONTAINER_TEMPLATE = "CustomAuraContainerTemplate"
local READY_CHECK_HOLD = 6           -- seconds the result stays after a ready check ends
local RANGE_INTERVAL = 1   -- a safety re-check: range comes from UNIT_IN_RANGE_UPDATE
local RANGE_ALPHA = 0.45             -- out of range
-- auras per lane and per row, by party style (an owner's view gives its own: auraMax, auraPerRow)
local PARTY_AURA_GRID = { classic = { 5, 5 }, raid = { 6, 3 } }

-- Where a lane of auras can go. WIDE_PLACES span the width; INSIDE_CENTER / LEFT / RIGHT are the
-- raid frames' only; PORTRAIT holds the party frames' dispel icons.
local AURA_POSITIONS = { "RIGHT", "LEFT", "ABOVE", "ABOVE_RIGHT", "ABOVE_WIDE", "BELOW", "BELOW_RIGHT", "BELOW_WIDE",
                         "INSIDE_TOPLEFT", "INSIDE_TOPRIGHT", "INSIDE_TOP", "INSIDE_BOTTOMLEFT", "INSIDE_BOTTOMRIGHT",
                         "INSIDE_BOTTOM", "INSIDE_CENTER", "INSIDE_LEFT", "INSIDE_RIGHT", "PORTRAIT" }
local AURA_POSITION_VALUES = {
    { text = L["Off"],                 value = "OFF",                isRadio = true },
    { text = L["Right of the Frame"],  value = "RIGHT",              isRadio = true },
    { text = L["Left of the Frame"],   value = "LEFT",               isRadio = true },
    { text = L["Above the Frame"],        value = "ABOVE_WIDE",   isRadio = true },
    { text = L["Above the Frame, Left"],  value = "ABOVE",        isRadio = true },
    { text = L["Above the Frame, Right"], value = "ABOVE_RIGHT",  isRadio = true },
    { text = L["Below the Frame"],        value = "BELOW_WIDE",   isRadio = true },
    { text = L["Below the Frame, Left"],  value = "BELOW",        isRadio = true },
    { text = L["Below the Frame, Right"], value = "BELOW_RIGHT",  isRadio = true },
    { text = L["Inside, Top"],          value = "INSIDE_TOP",         isRadio = true },
    { text = L["Inside, Top Left"],     value = "INSIDE_TOPLEFT",     isRadio = true },
    { text = L["Inside, Top Right"],    value = "INSIDE_TOPRIGHT",    isRadio = true },
    -- (Raid Style only, as on the raid frames)
    { text = L["Inside, Centre"],       value = "INSIDE_CENTER",      isRadio = true },
    { text = L["Inside, Centre Left"],  value = "INSIDE_LEFT",        isRadio = true },
    { text = L["Inside, Centre Right"], value = "INSIDE_RIGHT",       isRadio = true },
    { text = L["Inside, Bottom"],       value = "INSIDE_BOTTOM",      isRadio = true },
    { text = L["Inside, Bottom Left"],  value = "INSIDE_BOTTOMLEFT",  isRadio = true },
    { text = L["Inside, Bottom Right"], value = "INSIDE_BOTTOMRIGHT", isRadio = true },
}
-- the edge each place sits on: a whole-width place clashes with every other place on its edge
local PLACE_EDGE = { ABOVE = "above", ABOVE_RIGHT = "above", ABOVE_WIDE = "above",
                     BELOW = "below", BELOW_RIGHT = "below", BELOW_WIDE = "below",
                     INSIDE_TOPLEFT = "insideTop", INSIDE_TOPRIGHT = "insideTop", INSIDE_TOP = "insideTop",
                     INSIDE_BOTTOMLEFT = "insideBottom", INSIDE_BOTTOMRIGHT = "insideBottom", INSIDE_BOTTOM = "insideBottom",
                     INSIDE_LEFT = "insideMiddle", INSIDE_RIGHT = "insideMiddle", INSIDE_CENTER = "insideMiddle" }
local WIDE_PLACES = { ABOVE_WIDE = true, BELOW_WIDE = true, INSIDE_TOP = true, INSIDE_BOTTOM = true, INSIDE_CENTER = true }
local function PlacesClash(a, b)
    if not a or not b or a == "OFF" or b == "OFF" then return false end
    if a == b then return true end
    return PLACE_EDGE[a] ~= nil and PLACE_EDGE[a] == PLACE_EDGE[b] and (WIDE_PLACES[a] or WIDE_PLACES[b]) or false
end
-- STACKED AURAS (as the unit frames' AURA.Stack): Buffs and Debuffs may pick clashing
-- places and stack; the one placed first stays nearer, the later pick (st.auraOuter) goes one row
-- further. Dispel Icons still never share a place. Returns the nearer and the further kind, or nil.
function PF.AuraStack(st)
    local b, d = st and st.buffs or "OFF", st and st.debuffs or "OFF"
    if not PlacesClash(b, d) then return nil end
    if st.auraOuter == "buffs" then return "debuffs", "buffs" end
    return "buffs", "debuffs"
end
-- a Buffs / Debuffs set function that saves itself as the further one when it clashes with the other
-- (st: the tile settings' table now; set: the plain setter)
function PF.StackSetter(field, st, set)
    local other = field == "buffs" and "debuffs" or "buffs"
    return function(layoutName, value)
        local t = st()
        if t and PlacesClash(value, t[other]) then t.auraOuter = field end
        set(layoutName, value)
    end
end
-- the places below the frame (the cast bar goes past the auras there)
local BELOW_PLACES = { "BELOW", "BELOW_RIGHT", "BELOW_WIDE" }
local ABOVE_PLACES = { "ABOVE", "ABOVE_RIGHT", "ABOVE_WIDE" }

-- Blizzard's raid frame center status (CompactUnitFrame.lua centerStatusSetupData)
local STATUS_ATLAS = {
    IncomingResurrection   = "RaidFrame-Icon-Rez",
    IncomingSummonPending  = "RaidFrame-Icon-SummonPending",
    IncomingSummonAccepted = "RaidFrame-Icon-SummonAccepted",
    IncomingSummonDeclined = "RaidFrame-Icon-SummonDeclined",
    InOtherPhase           = "RaidFrame-Icon-Phasing",
    InPublicGroup          = "RaidFrame-Icon-LFR",
}
local READY_ATLAS = {
    ready    = _G.READY_CHECK_READY_TEXTURE or "UI-LFG-ReadyMark",
    notready = _G.READY_CHECK_NOT_READY_TEXTURE or "UI-LFG-DeclineMark",
    waiting  = _G.READY_CHECK_WAITING_TEXTURE or "UI-LFG-PendingMark",
}
-- Blizzard's unit frame role icons
local ROLE_ATLAS = { TANK = "UI-LFG-RoleIcon-Tank-Micro-GroupFinder", HEALER = "UI-LFG-RoleIcon-Healer-Micro-GroupFinder",
                     DAMAGER = "UI-LFG-RoleIcon-DPS-Micro-GroupFinder" }

-- The frame icons, switched per style in Edit Mode: style.icons[key] = { shown }
-- PvP Flag: the member's faction crest while flagged; off by default (ICON_OFF)
local ICON_ORDER  = { "role", "leader", "raidIcon", "readyCheck", "status", "pvp" }
local ICON_LABELS = { role = L["Role"], leader = L["Leader"], raidIcon = L["Raid Markers"], readyCheck = L["Ready Check"], status = L["Summon / Resurrect / Phase"],
                      pvp = L["PvP Flag"] }
PF.ICON_OFF = { pvp = true }
-- the icons drawn larger than their base size (the role icon also on Raid-Style tiles: RAID_ROLE_SCALE)
local ICON_SCALE = { raidIcon = 1.25, readyCheck = 1.25, status = 1.25 }
local RAID_ROLE_SCALE = 1.2

-- Edit Mode samples: a tank, a healer and three damage dealers (surname: shown with Full Player Names)
local PREVIEW = {
    { name = "Thalorien", surname = "Dawnward", class = "WARRIOR", role = "TANK",    health = 0.92, power = 0.35, leader = true,
      portrait = "Interface\\Icons\\INV_Misc_Head_Human_01" },
    { name = "Elysande", surname = "Brightvale", class = "PRIEST",  role = "HEALER",  health = 0.64, power = 0.85, ready = "ready",
      portrait = "Interface\\Icons\\INV_Misc_Head_Elf_02" },
    { name = "Morwen", surname = "Ashgrove", class = "WARLOCK", role = "DAMAGER", health = 0.48, power = 0.60, marker = 8, highlight = "Magic", pet = L["Voidwalker"],
      portrait = "Interface\\Icons\\INV_Misc_Head_Undead_02" },
    { name = "Sylvara", surname = "Thornfield", class = "HUNTER",  role = "DAMAGER", health = 0.81, power = 0.72, pet = L["Wolf"], status = "IncomingResurrection",
      portrait = "Interface\\Icons\\INV_Misc_Head_Troll_02" },
    { name = "Kestrel", surname = "Blackmoor", class = "ROGUE",   role = "DAMAGER", health = 0.27, power = 0.90, status = "IncomingSummonPending",
      portrait = "Interface\\Icons\\INV_Misc_Head_Gnome_01" },
}
-- the samples' targets: the healer on the tank, the rest on an enemy
local PREVIEW_TARGETS = {
    { name = L["Defias Pillager"], health = 0.58 },
    { name = "Thalorien", class = "WARRIOR", health = 0.92 },
    { name = L["Defias Pillager"], health = 0.58 },
    { name = L["Defias Pillager"], health = 0.58 },
    { name = L["Defias Pillager"], health = 0.58 },
}
-- sample class and power colours, independent of the API
local PREVIEW_CLASS_RGB = {
    WARRIOR = { 0.78, 0.61, 0.43 }, PRIEST = { 1, 1, 1 }, WARLOCK = { 0.53, 0.53, 0.93 },
    HUNTER = { 0.67, 0.83, 0.45 }, ROGUE = { 1, 0.96, 0.41 },
}
local PREVIEW_POWER = { WARRIOR = "RAGE", PRIEST = "MANA", WARLOCK = "MANA", HUNTER = "MANA", ROGUE = "ENERGY" }
local PREVIEW_POWER_RGB = { MANA = { 0, 0, 1 }, RAGE = { 1, 0, 0 }, ENERGY = { 1, 1, 0 } }
local DISPEL_TYPES = { "Magic", "Curse", "Poison", "Disease" }
-- vivid, and as far from the class colours as each type's own colour goes: a whole health bar can wear them
local DISPEL_RGB = { Magic = { 0.10, 0.10, 1.00 }, Curse = { 0.88, 0.00, 1.00 }, Poison = { 0.44, 1.00, 0.00 }, Disease = { 0.63, 0.25, 0.00 } }
-- sample auras for tiles without aura containers (the raid frames' Edit Mode samples)
local SAMPLE_BUFF_ICONS = { "Interface\\Icons\\Spell_Holy_Renew", "Interface\\Icons\\Spell_Nature_Rejuvenation", "Interface\\Icons\\Spell_Holy_PowerWordShield" }
local SAMPLE_DEBUFF_ICONS = { "Interface\\Icons\\Spell_Shadow_ShadowWordPain", "Interface\\Icons\\Spell_Fire_Immolation", "Interface\\Icons\\Ability_Creature_Poison_02" }

--------------------------------------------------
-- 3. SETTINGS ACCESS
--------------------------------------------------
local holder
local members, pets, targets = {}, {}, {}    -- [0..4] -> frame
local pendingLayout = false
local readyCheckHold            -- C_Timer handle while a finished check's results stay up

local function GetPartyDb()
    local db = K and K.GetDb()
    return db and db.party
end

-- The edge the highlights copy: the tile's border, or with None a thin one (the dispel highlight and
-- the target glow still need a shape)
-- (the border's own shared table, not GetBackdrop's fresh copy: the highlights skip the rebuild when
-- the border hasn't changed; nothing may write to it)
function PF.EdgeBackdrop(f)
    local backdrop = f.Border.backdropInfo
    if backdrop and backdrop.edgeFile then return ns.EdgeBackdropOf(backdrop.edgeFile, backdrop.edgeSize) end
    local file = K.GetBorderFile("FlareUI Thin")
    return ns.EdgeBackdropOf(file, ns.BorderEdgeSize(file, K.BORDER_SIZE or 16))
end

-- Width, Height and Cast Bar Height per Edit Mode layout, each style its own (ProfileLayout.lua)
PF.LAYOUT_SIZES = { width = true, height = true, castHeight = true }
PF.LAYOUT_SIZE_FIELDS = { "width", "height", "castHeight" }

-- The settings of the style in use
local function S()
    local party = GetPartyDb()
    if not party then return nil end
    local key = party.style == "raid" and "raid" or "classic"
    party[key] = party[key] or {}
    return party[key], key
end

local function IsRaidStyle()
    local party = GetPartyDb()
    return party and party.style == "raid"
end

-- A tile's settings: its owner's (f.ctx: raid and boss frames), else the party style's
local function TS(f)
    if f and f.ctx then return f.ctx.Settings() end
    return S()
end

-- Pets and Party Targets: "OFF", "BOTTOM" or "RIGHT" (party.petPlace / targetPlace). The party.pets /
-- party.targets switches are kept in step and answer "is it on"; without a place they decide it.
local function PetPlace()
    local party = GetPartyDb()
    if not party then return "OFF" end
    return party.petPlace or (party.pets and "BOTTOM" or "OFF")
end
local function Horizontal()
    local party = GetPartyDb()
    return party and party.orientation == "HORIZONTAL" or false
end

local function TargetPlace()
    local party = GetPartyDb()
    if not party then return "OFF" end
    return party.targetPlace or (party.targets and "RIGHT" or "OFF")
end

-- Raid-Style: the party in raid style, or an owned tile unless its owner wants the classic look
local function RaidTile(f)
    if f and f.ctx then return not f.ctx.classic end
    return IsRaidStyle()
end

-- Mirrored (the boss frames, like the target frame): portrait, level and name on the right, bars
-- filling right to left. fill: the bars' direction alone (ctx.fillMirror, when it differs)
local function Mirrored(f, fill)
    local c = f and f.ctx
    if not c then return false end
    if fill and c.fillMirror ~= nil then return c.fillMirror and true or false end
    return c.mirror and true or false
end

-- How many auras a lane holds, and how many to a row
local function AuraGrid(st)
    local party = GetPartyDb()
    local grid = party and (st == party.raid and PARTY_AURA_GRID.raid or st == party.classic and PARTY_AURA_GRID.classic)
    if grid then return grid[1], grid[2] end
    return st.auraMax, st.auraPerRow
end

-- Above or below the frame: one row per lane, as many as fit before the frame's middle (whole-width:
-- across, less the ring's room). Secure frames cannot move in combat, so LanesExtent reserves exactly
-- that row. Inside whole-width places fill the health bar in the grid's rows; elsewhere the fixed
-- grid.
local EDGE_PLACES = { ABOVE = true, ABOVE_RIGHT = true, ABOVE_WIDE = true, BELOW = true, BELOW_RIGHT = true, BELOW_WIDE = true }
-- Buffs Size / Debuffs Size: a place is as big as the largest kind it holds (dispel icons go with the
-- debuffs); a stored setup with both kinds in one place takes the larger
local function PlaceAuraSize(st, pos)
    local buff, debuff = ns.AuraSize(st, false, 18), ns.AuraSize(st, true, 18)
    local hasBuff = st.buffs == pos
    local hasDebuff = st.debuffs == pos or st.dispels == pos
    if hasBuff and not hasDebuff then return buff end
    if hasDebuff and not hasBuff then return debuff end
    return math_max(buff, debuff)
end

-- Buff Amount / Debuff Amount on the party and boss frames: beside the frame, how many
-- show, in as many rows as they need. Unset: 4 in FlareUI and Forever Style, 6 in Addon Style. Not
-- inside the bars (a fixed grid) and not on the raid frames.
PF.TILE_AMOUNT = { ring = 4, addon = 6 }
function PF.AmountTile(st)
    if not st then return false end
    if st.amountTile then return true end   -- the boss frames' view (BossFrames.lua FIXED)
    local party = GetPartyDb()
    return (party and (st == party.classic or st == party.raid)) or false
end
function PF.TileAmountDefault()
    local style = ns.UFRing and ns.UFRing.Style and ns.UFRing.Style()
    return style == "addon" and PF.TILE_AMOUNT.addon or PF.TILE_AMOUNT.ring
end
PF.TILE_MAX = 16   -- as the unit frames' Max Buffs / Max Debuffs
function PF.TileAmount(st, isDebuff)
    local v = st and st[isDebuff and "debuffAmount" or "buffAmount"]   -- (an unset Max Debuffs takes the default, not Max Buffs)
    if type(v) ~= "number" then return PF.TileAmountDefault() end
    return math_max(1, math.min(PF.TILE_MAX, math_floor(v + 0.5)))
end
function PF.AmountSetting(getS, setS, isDebuff)
    return { name = isDebuff and L["Max Debuffs"] or L["Max Buffs"], kind = LEM.SettingType.Slider,
             default = PF.TileAmountDefault(), minValue = 1, maxValue = PF.TILE_MAX, valueStep = 1,
             get = function() return PF.TileAmount({ buffAmount = getS("buffAmount")(), debuffAmount = getS("debuffAmount")() }, isDebuff) end,
             set = setS(isDebuff and "debuffAmount" or "buffAmount"),
             desc = isDebuff and L["How many debuffs show. They take as many rows as they need."]
                 or L["How many buffs show. They take as many rows as they need."] }
end

-- Max Buffs / Max Debuffs on the raid and main tank tiles, inside the bars: the place keeps its icons a row and takes as
-- many rows as they need. Unset: the place's fixed grid. Up to 10: the game makes a group's buttons ten at a
-- time, so more would double every tile's.
PF.INSIDE_MAX = 10
function PF.InsideAmount(st, pos)
    if not (st and st.insideAmount) then return nil end
    local buffs = st.buffs == pos and tonumber(st.buffAmount) or nil
    local debuffs = st.debuffs == pos and tonumber(st.debuffAmount) or nil
    if not (buffs or debuffs) then return nil end
    return math_max(1, math_min(PF.INSIDE_MAX, math_floor(math_max(buffs or 1, debuffs or 1) + 0.5)))
end

PF.OTHER_SIDE = { ABOVE = "ABOVE_RIGHT", ABOVE_RIGHT = "ABOVE", BELOW = "BELOW_RIGHT", BELOW_RIGHT = "BELOW" }
-- Returns how many a lane holds, how many to a row and, where Max Buffs / Max Debuffs count, the row's room
local function AuraFit(st, pos, f, raw)
    local size = PlaceAuraSize(st, pos)
    local function PerRow(lineSize)
        return math_max(2, math_floor((math_max(size, lineSize) + AURA_SPACING) / (size + AURA_SPACING)))
    end
    if pos == "INSIDE_TOP" or pos == "INSIDE_BOTTOM" or pos == "INSIDE_CENTER" then
        local gridMax, gridPerRow = AuraGrid(st)
        local rows = math.ceil((gridMax or 5) / math_max(1, gridPerRow or 5))
        local width = (f and f.Health and f.Health:GetWidth()) or ((st.width or 200) - 2 * K.INSET)
        -- (heal spots in the corners take their room from the row)
        if f and pos ~= "INSIDE_CENTER" then
            local first = PF.Spots.ROOM[pos]
            width = width - PF.Spots.Taken(f, st, first) - PF.Spots.Taken(f, st, first + 1)
        end
        local perRow = PerRow(width - 4)
        return PF.InsideAmount(st, pos) or rows * perRow, perRow
    end
    if not EDGE_PLACES[pos] then
        local gridMax, gridPerRow = AuraGrid(st)
        return PF.InsideAmount(st, pos) or gridMax, gridPerRow
    end
    -- a kind with its own Max and nothing on the edge's other side: the whole width too
    local amount = PF.AmountTile(st) and (st.buffs == pos or st.debuffs == pos)
    local other = PF.OTHER_SIDE[pos]
    local alone = amount and other and st.buffs ~= other and st.debuffs ~= other and st.dispels ~= other
    local lineSize
    if WIDE_PLACES[pos] or alone then
        local clear = (f and f.ringKind and ns.UFRing) and ns.UFRing.Clearance(f, K.AURA_GAP) or 0
        local width = f and f:GetWidth() or 0
        lineSize = (width > 0 and width or st.width or 200) - 2 * K.INSET - clear
    else
        lineSize = math_floor((st.width or 200) / 2) - K.INSET - 4
    end
    local perRow = PerRow(lineSize)
    if amount then
        perRow, lineSize = PF.CapRow(st, pos, size, perRow, lineSize, raw)
        return PF.TileAmount(st, st.debuffs == pos), perRow, lineSize
    end
    return perRow, perRow
end

-- BUFFS PER ROW / DEBUFFS PER ROW beside the frame (the unit frames' rows, UnitFrames.lua
-- UF.PerRowSetting): a kind's set number narrows its place's row; a place both kinds share takes the
-- wider. Unset, or raw (the slider's top): as many as fit, as before. The rows below follow (LanesExtent).
function PF.PerRow(st, isDebuff, fit)
    local v = st and st[isDebuff and "debuffPerRow" or "buffPerRow"]   -- (not "a and b or c": an unset debuffPerRow would read the buffs')
    if type(v) ~= "number" then return fit end
    return math_max(1, math.min(fit, math_floor(v + 0.5)))
end
function PF.CapRow(st, pos, size, fit, lineSize, raw)
    if raw then return fit, lineSize end
    local per
    if st.buffs == pos and type(st.buffPerRow) == "number" then per = PF.PerRow(st, false, fit) end
    if st.debuffs == pos and type(st.debuffPerRow) == "number" then per = math_max(per or 0, PF.PerRow(st, true, fit)) end
    -- (a kind that keeps filling the row keeps the whole row)
    if not per or (st.buffs == pos and st.debuffs == pos and (type(st.buffPerRow) ~= "number" or type(st.debuffPerRow) ~= "number")) then
        return fit, lineSize
    end
    return per, math.min(lineSize, per * (size + AURA_SPACING) - AURA_SPACING)
end
-- The slider's top: how many fit in one row of the kind's place now; an inside place (a fixed grid) has none
function PF.RowFit(st, isDebuff, f)
    local pos = st and st[isDebuff and "debuffs" or "buffs"]
    if not (pos and EDGE_PLACES[pos]) then return nil end
    local _, fit = AuraFit(st, pos, f, true)
    return fit
end
-- st(): the tile settings; tile(): a frame to measure (the ring's room), or nil
function PF.PerRowSetting(st, tile, setS, isDebuff)
    local key = isDebuff and "debuffPerRow" or "buffPerRow"
    local function Fit() return math_max(2, PF.RowFit(st(), isDebuff, tile()) or 2) end
    local apply = setS(key)
    return ns.WithLiveMax({
        name = isDebuff and L["Debuffs per Row"] or L["Buffs per Row"], kind = LEM.SettingType.Slider,
        default = Fit(), minValue = 1, maxValue = Fit(), valueStep = 1, liveMax = Fit,
        get = function() return PF.PerRow(st(), isDebuff, Fit()) end,
        set = function(layoutName, value, fromReset)
            -- the top (or a reset): unset, so the row keeps filling up as the frame or icons change
            if fromReset or type(value) ~= "number" or value >= Fit() then value = nil end
            apply(layoutName, value)
        end,
        -- inside the frame the icons sit in a fixed grid
        hidden = function() return PF.RowFit(st(), isDebuff, tile()) == nil end,
        desc = isDebuff and L["How many debuffs go in one row. At the top, as many as fit."]
            or L["How many buffs go in one row. At the top, as many as fit."] })
end

-- A side and its opposite, swapped on a mirrored tile, and which way +x goes from the near side
local function Sides(f)
    if Mirrored(f) then return "RIGHT", "LEFT", -1 end
    return "LEFT", "RIGHT", 1
end

-- FlareUI Style: party (not Raid-Style) and boss tiles take the portrait ring (UnitFramesRing.lua);
-- stored as f.ringKind at layout
local function RingKind(f)
    if RaidTile(f) or not (ns.UFRing and ns.UFRing.Style() ~= "addon") then return nil end
    if f.ctx then return f.ctx.ringKind end
    return "party"
end

-- Forever Style: party (not Raid-Style) and boss tiles on the frame plate: sized by Scale, no inside
-- auras, no border (aggro flashes the ring; target and dispel highlight glow on the name box)
local function OnPlate(f)
    return f and f.ringKind and ns.UFRing and ns.UFRing.Plate(f) or false
end
-- A tile's border: off Forever's plate every tile picks its own (Raid Style, raid, the
-- small pet and target frames), on the plate Forever's fixed one; "None" has no edge
function PF.TileBorder(f, name)
    if OnPlate(f) then return K.Border(name) end
    return name
end
-- the same, for the settings dialogs
local function PlateStyle()
    return ns.UFRing and ns.UFRing.PlateOn() or false
end
local function IsInsidePlace(pos) return type(pos) == "string" and pos:find("^INSIDE") ~= nil end

-- The party frames' Dispel Icons: PORTRAIT (the default) puts up to four on the portrait, two to a
-- row (in Raid Style, or without a portrait: the health bar's middle); any other place lines them up
-- there, as the buffs and debuffs. Owned tiles use their place setting.
local function DispelPlace(f, st)
    if f.ctx then return st.dispels end
    if st.dispels and st.dispels ~= "PORTRAIT" then
        return st.dispels ~= "OFF" and st.dispels or nil
    end
    return st.dispels and "PORTRAIT" or nil
end

-- the portrait's middle (the ring's, or the square's), else the health bar's
local function PortraitCentre(f)
    local st = TS(f)
    if f.ringKind or (not RaidTile(f) and st and (st.portrait or "none") ~= "none") then return f.Portrait end
    return f.Health
end

-- the dispel grid on the portrait: the ready check's size, split two by two (a cell, and the whole)
local function DispelGrid(f)
    local whole = math_max(20, math_floor(f.ReadyIcon:GetWidth() + 0.5))
    local cell = math_floor((whole - AURA_SPACING) / 2)
    return cell, 2 * cell + AURA_SPACING
end

-- room a row beside the ring needs: on the ring's side, where the ring ends at that distance out
local function RingClear(f, isLeft, gap)
    if not f.ringKind or (f.ringSide == "LEFT") ~= isLeft then return 0 end
    return ns.UFRing.Clearance(f, gap)
end

-- Edit Mode, unless a fight ended its previews (ns.OnEditFight)
local function IsEditing()
    return ns.EditPreviewing()
end

local function IconStore(key, create, f)
    local st = TS(f)
    if not st then return nil end
    if create then
        st.icons = st.icons or {}
        st.icons[key] = st.icons[key] or {}
    end
    return st.icons and st.icons[key]
end

local function IconShown(key, f)
    local store = IconStore(key, nil, f)
    if store and store.shown ~= nil then return store.shown end
    return not PF.ICON_OFF[key]
end

local function PlaceIcon(f, key, region, width, height, point, relativeTo, relativePoint, x, y)
    local scale = ICON_SCALE[key] or 1
    if key == "role" and RaidTile(f) then scale = RAID_ROLE_SCALE end
    region:ClearAllPoints()
    region:SetSize(width * scale, height * scale)
    region:SetPoint(point, relativeTo, relativePoint, x, y)
end

local function ScaledFont(base, size)
    if not size then return base end
    return setmetatable({ size = size }, { __index = base or {} })
end

--------------------------------------------------
-- 4. UPDATERS (secret-safe, as in UnitFrames.lua)
--------------------------------------------------
-- a name can be secret: never tested unless it can be read
local function SafeName(name)
    if canaccessvalue(name) and not name then return "" end
    return name
end

-- which name a tile shows (ns.UnitDisplayName's full); nil: the default
function PF.NameFull(f)
    if PF.SlotOn(f) and not RaidTile(f) then
        local full = f.btFullName
        if full == nil then return true end
        return full
    end
    local st = TS(f)
    if st and st.nameShown then return ns.BarText.FullOf(st.nameShown) end
    return nil
end

-- Name Above Frames (BarText.lua), with the level off the ring styles; sample: Edit Mode's
function PF.SetNameAbove(f, sample)
    if not f.NameAboveText then return end
    local st = TS(f)
    local levels = st and st.showLevel and not f.ringKind and st or nil
    if sample then
        local level = levels and (sample.level or UnitLevel("player")) or nil
        ns.NameAbove.SetSample(f, PF.NameAboveDb(f), sample.name, sample.surname, level, st and st.icons)
    else
        ns.NameAbove.SetName(f, PF.NameAboveDb(f), f.fuiUnit, levels)
    end
end

local function UpdateName(f)
    -- the party frames pass "party" (first-name rules); raid and boss tiles show the whole name
    -- (bar text tiles: the slot's First, Full or Last Name; the others by Show Name)
    local full = PF.NameFull(f)
    f.Name:SetText(SafeName(ns.UnitDisplayName(f.fuiUnit, not f.ctx and "party" or nil, full)))
    PF.SetNameAbove(f)
end

local function UpdateLevel(f)
    PF.SetNameAbove(f)
    local st = TS(f)
    if not (st and st.showLevel) then f.Level:SetText("") return end
    local level = ns.UnitShownLevel(f.fuiUnit)
    if canaccessvalue(level) and level then
        if level <= 0 then
            ns.SetHighLevelText(f.Level, st.icons)
        else
            f.Level:SetFormattedText("%d", level)
            -- friendly: Blizzard's gold; neutral and hostile: by difficulty
            local color = ns.UnitLevelColor(f.fuiUnit, level)
            if color then f.Level:SetTextColor(color.r, color.g, color.b) else f.Level:SetTextColor(1, 1, 1) end
        end
    else
        f.Level:SetText(level)
        f.Level:SetTextColor(1, 1, 1)
    end
end

local function UpdateHealth(f, glide)
    local unit, st = f.fuiUnit, TS(f)
    local bar = f.Health
    K.FillHealth(bar, unit, glide and st and st.smoothBars and not UnitIsDead(unit))
    K.SetDamageTrail(f.DamageTrail, unit, glide, K.DamageTrailOn(st and st.damageTrail))
    -- Bar Edge Glow: hidden on the dead, a bump on each change (UnitFrames.lua UF.BarLook)
    K.BarLookUpdate(bar, unit, glide)
    -- (a plain health change has the same colour, but for a hostile tile going grey when tapped, or
    -- with Health Colour on: UnitFrames.lua UF.HealthBarColor)
    if not glide or (f.ctx and f.ctx.hostile) or K.HealthColorLive(st) then
        bar:SetStatusBarColor(K.HealthBarColor(unit, ns.ClassColorsOn(st), st))
    end

    K.SetValueStatus(f, not UnitIsConnected(unit) or K.IsDead(unit))
    if PF.SlotOn(f) then PF.FillHealthSlots(f, unit) return end
    local mode = st and st.healthText or "percent"
    local text = f.HealthText
    text:SetAlpha(1)
    if not UnitIsConnected(unit) then
        text:SetText(K.OFFLINE_TEXT)
    elseif K.IsDead(unit) then
        text:SetText(UnitIsGhost(unit) and K.GHOST_TEXT or K.DEAD_TEXT)
    elseif PF.MidOn(f) then
        PF.FillMid(f, "health", unit)
    elseif mode == "lost" then
        K.SetHealthLost(text, unit)
    elseif mode == "none" then
        text:SetText("")
    else
        K.FormatBarText(text, mode, UnitHealth(unit), UnitHealthPercent(unit, true, K.percentCurve), UnitHealthMax(unit), unit)
    end
end

local LayoutBars   -- section 6

-- Only Mana Power Bars (party and raid tiles, every style): no power bar for the classes that never use
-- mana. By class, so it holds for a druid in Cat or Bear Form; an unreadable class keeps the bar.
local NO_MANA = { WARRIOR = true, ROGUE = true }
local function WantsPower(f, previewClass)
    local st = TS(f)
    local off = false
    if st and st.powerManaOnly then
        local class = previewClass
        if not class and f.fuiUnit then
            local _, file = UnitClass(f.fuiUnit)
            if canaccessvalue(file) then class = file end
        end
        off = class and NO_MANA[class] or false
    end
    -- the plate: its own Power Height (LayoutBars), Off on a tile with no power bar (Ring.PlatePower)
    f.noPowerBar = off or nil
    if OnPlate(f) then return ns.UFRing.PlatePower(f) > 0 end
    return st and (st.powerHeight or 0) > 0 and not off or false
end

-- Power Text: the raid's (and raid-style tiles') default is None, the party's Value
local function TilePowerMode(f, st)
    -- raid tiles: their Centre slot ("mid", PF.FillMid), or none
    if PF.MidOn(f) then return ns.BarText.HasNumbers(PF.MidSet(f, "power")) and "mid" or "none" end
    if RaidTile(f) then
        local v = st and st.powerText
        return K.IsPowerTextMode(v) and v or "none"
    end
    return K.PowerTextMode(st and st.powerText)
end

local function UpdatePower(f, glide)
    local unit, st = f.fuiUnit, TS(f)
    f.wasDead = K.IsDead(unit)   -- (for the health ticks, FlushTiles: always this unit's)
    local want = WantsPower(f)
    local appeared = want ~= f.powerShown
    if appeared then
        f.powerShown = want
        LayoutBars(f)
        if PF.SlotOn(f) then for _, fs in pairs(PF.TileSlotTexts(f, "power")) do fs:SetShown(want) end end
    end
    if not want then return end
    local bar = f.Power
    local powerType = UnitPowerType(unit)
    K.FillPower(bar, unit, powerType, glide and not appeared and st and st.smoothBars)
    bar:SetStatusBarColor(K.GetPowerColor(unit))
    -- kept for the ticks (UpdatePowerValue); a secret type always takes this full path
    f.powerType = canaccessvalue(powerType) and powerType or nil
    f.powerTextMode = nil
    if PF.SlotOn(f) then
        f.powerTextMode = "slots"
        PF.FillPowerSlots(f, unit, powerType)
        return
    end
    local ptMode = st and TilePowerMode(f, st) or "none"
    if ptMode ~= "none" and UnitIsConnected(unit) and not K.IsDead(unit) then
        f.powerTextMode = ptMode
        if ptMode == "mid" then PF.FillMid(f, "power", unit, powerType)
        else K.SetPowerText(f.PowerText, unit, powerType, f.powerTextMode) end
    else
        f.PowerText:SetText("")
    end
end

-- A power tick: only the value (and its text) moves. The type, colour, maximum and layout follow
-- UNIT_DISPLAYPOWER / UNIT_MAXPOWER and unit changes, which run UpdatePower.
local function UpdatePowerValue(f)
    local powerType = f.powerType
    if not powerType then UpdatePower(f, true) return end
    if not f.powerShown then return end
    local unit, st = f.fuiUnit, TS(f)
    K.FillPower(f.Power, unit, powerType, st and st.smoothBars, true)
    if f.powerTextMode == "slots" then PF.FillPowerSlots(f, unit, powerType)
    elseif f.powerTextMode == "mid" then PF.FillMid(f, "power", unit, powerType)
    elseif f.powerTextMode then K.SetPowerText(f.PowerText, unit, powerType, f.powerTextMode) end
end

-- SHOW OVERHEAL (party, raid and main tanks; off): the part of the incoming heals with no room left, drawn back
-- from the health's end over the health, as the shields with no room are (UnitFrames.lua UF.CreateOverAbsorb:
-- no secret value compared). As high as the bar and in the incoming heals' colour, see-through; a shield there
-- starts where the overheal ends.
PF.OVERHEAL_ALPHA = 0.75
PF.OVERHEAL_TEXTURE = "FlareUI Striped"
function PF.LayoutOverheal(f, st, health, width, mirror)
    local over = f.Overheal
    if not (st and st.showOverheal) then
        if over then over:Hide() end
        return
    end
    if not over then   -- (made once it is wanted: off is the default)
        over = K.CreateOverAbsorb(health, f.HealClip)
        f.Overheal = over
        -- a dark line at its end: apart from a health bar of nearly the same colour
        over.Line = over.Bar:CreateTexture(nil, "OVERLAY")
        over.Line:SetColorTexture(0, 0, 0, 0.8)
        over.Line:SetWidth(1)
    end
    local bar, c = over.Bar, K.HEAL_COLOR
    K.PlaceOverAbsorb(over, health, width, mirror, K.GetBarTexture(st.overhealTexture or PF.OVERHEAL_TEXTURE))
    bar:SetStatusBarColor(c[1], c[2], c[3], PF.OVERHEAL_ALPHA)
    local near, far = mirror and "RIGHT" or "LEFT", mirror and "LEFT" or "RIGHT"
    local shield = f.OverAbsorb.Bar
    bar:SetFrameLevel(shield:GetFrameLevel() + 1)
    local healed = bar:GetStatusBarTexture()
    over.Line:ClearAllPoints()
    over.Line:SetPoint("TOP" .. near, healed, "TOP" .. near, 0, 0)
    over.Line:SetPoint("BOTTOM" .. near, healed, "BOTTOM" .. near, 0, 0)
    -- the shield on from there (off: LayoutHealClip has just put it back at the health's end)
    shield:ClearAllPoints()
    shield:SetPoint("TOP" .. far, healed, "TOP" .. near, 0, 0)
    shield:SetPoint("BOTTOM" .. far, healed, "BOTTOM" .. near, 0, 0)
    over:Show()
end
-- value: an Edit Mode sample on a 0..1 health
function PF.UpdateOverheal(f, max, value)
    local over = f.Overheal
    if not (over and over:IsShown()) then return end
    local bar = over.Bar
    if value then
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(value)
        return
    end
    pcall(bar.SetMinMaxValues, bar, 0, max)
    -- (all of it: the calculator's own number stops at the health missing)
    local ok, heals = pcall(UnitGetIncomingHeals, f.fuiUnit)
    if not (ok and pcall(bar.SetValue, bar, heals)) then bar:SetValue(0) end
end
-- the two rows, for the party's and the raid's Look (get / set: their makers by key)
function PF.OverhealSettings(get, set)
    return { name = L["Show Overheal"], kind = LEM.SettingType.Checkbox, default = false,
             desc = L["Shows the part of incoming heals that goes to waste, over the health at the end of the bar."],
             get = function() return get("showOverheal")() == true end, set = set("showOverheal") },
           { name = L["Overheal Texture"], kind = LEM.SettingType.Dropdown, default = PF.OVERHEAL_TEXTURE, values = K.BuildAbsorbValues(),
             desc = L["The texture of the overheal on the health bar."],
             hidden = function() return get("showOverheal")() ~= true end,
             get = function() return get("overhealTexture")() or PF.OVERHEAL_TEXTURE end, set = set("overhealTexture") }
end

-- Incoming heals and absorbs, clipped to the empty part of the health bar (as UnitFrames.lua)
local function UpdateHealPrediction(f)
    local heal, absorb = f.HealBar, f.AbsorbBar
    if not heal then return end
    local unit = f.fuiUnit
    f.predArmed = K.PredictionArmed(unit)   -- (FlushTiles: a health tick with no heal or shield skips this)
    local max = UnitHealthMax(unit)
    heal:SetMinMaxValues(0, max)
    absorb:SetMinMaxValues(0, max)
    K.SetOverAbsorb(f.OverAbsorb, unit, max)
    PF.UpdateOverheal(f, max)
    local calc = f.HealCalc
    if calc and UnitGetDetailedHealPrediction then
        if pcall(UnitGetDetailedHealPrediction, unit, "player", calc) then
            local okH, incoming = pcall(calc.GetIncomingHeals, calc)
            local okA, absorbs, clamped = pcall(calc.GetDamageAbsorbs, calc)
            if okH then heal:SetValue(incoming) end
            if okA then absorb:SetValue(absorbs) end
            if okA then K.SetShieldGlow(f.ShieldGlow, clamped) else K.HideShieldGlow(f.ShieldGlow) end
            return
        end
    end
    K.HideShieldGlow(f.ShieldGlow)
    -- (no closures per tick: each step guarded on its own, as UnitFrames.lua)
    local okH, incoming = pcall(UnitGetIncomingHeals, unit)
    if okH then pcall(heal.SetValue, heal, incoming) end
    local okA, absorbs = pcall(UnitGetTotalAbsorbs, unit)
    if okA then pcall(absorb.SetValue, absorb, absorbs) end
end

-- GetRaidTargetIndex is secret to addon code; a secret is never nil, and the texture setter takes it
local function UpdateRaidIcon(f)
    local icon = f.RaidIcon
    if not IconShown("raidIcon", f) then icon:Hide() return end
    local index = GetRaidTargetIndex(f.fuiUnit)
    local show
    if not canaccessvalue(index) then show = true else show = index ~= nil and index > 0 end
    if show then SetRaidTargetIconTexture(icon, index) end
    icon:SetShown(show)
end

local function UpdateLeader(f)
    local icon = f.LeaderIcon
    if not IconShown("leader", f) then icon:Hide() return end
    if readable(UnitIsGroupLeader(f.fuiUnit)) then
        K.SetIconArt(icon, "UI-HUD-UnitFrame-Player-Group-LeaderIcon", "Interface\\GroupFrame\\UI-Group-LeaderIcon")
        icon:Show()
    elseif readable(UnitIsGroupAssistant(f.fuiUnit)) then
        K.SetIconArt(icon, nil, "Interface\\GroupFrame\\UI-Group-AssistantIcon")
        icon:Show()
    else
        icon:Hide()
    end
end

-- The flag carriers (ctx.factionIcon): the unit's faction crest in the role icon's place,
-- the art FlareUI's target frame uses for its PvP flag (UnitFrames.lua)
PF.FACTION_ART = {
    Horde = { "UI-HUD-UnitFrame-SmallCircle-Horde", "Interface\\TargetingFrame\\UI-PVP-Horde" },
    Alliance = { "UI-HUD-UnitFrame-SmallCircle-Alliance", "Interface\\TargetingFrame\\UI-PVP-Alliance" },
}
function PF.PaintFaction(icon, faction)
    local art = faction and PF.FACTION_ART[faction]
    if art then
        K.SetIconArt(icon, art[1], art[2])
        icon:Show()
        return true
    end
    icon:Hide()
    return false
end

-- PvP Flag (party and raid; off by default): the member's faction crest while flagged for PvP
function PF.UpdatePvP(f)
    local icon = f.PvPIcon
    if not icon then return end
    -- the boss and flag carrier frames have their own icon lists (no PvP Flag)
    if not IconShown("pvp", f) or not f.fuiUnit then icon:Hide() return end
    local unit = f.fuiUnit
    local ffa, pvp = UnitIsPVPFreeForAll(unit), UnitIsPVP(unit)
    if canaccessvalue(ffa) and ffa and K.HasAtlas("UI-HUD-UnitFrame-Player-PVP-FFAIcon") then
        icon:SetAtlas("UI-HUD-UnitFrame-Player-PVP-FFAIcon", false)
        icon:SetAlpha(1)
        icon:Show()
        return
    end
    -- (a secret flag sets the crest's alpha, unread: UnitFrames.lua UpdateIndicators)
    local hidden = not canaccessvalue(pvp)
    if icon.fuiSecretAlpha and not hidden then icon:SetAlpha(1) end
    icon.fuiSecretAlpha = hidden or nil
    if hidden then
        if not (icon.SetAlphaFromBoolean and pcall(icon.SetAlphaFromBoolean, icon, pvp, 1, 0)) then icon:Hide() return end
    elseif not pvp then
        icon:Hide()
        return
    end
    local faction = UnitFactionGroup(unit)
    PF.PaintFaction(icon, canaccessvalue(faction) and faction or nil)
end

-- Elite & Rare (ctx.classIcon; Addon Style): Blizzard's dragon on the tile's outer end
-- (UnitFramesDragon.lua). dragon: the kind to show ("Elite", "Rare", "Boss" or nil)
function PF.SetDragon(f, dragon)
    if f.ClassIcon then f.ClassIcon:Hide() end
    local on = dragon ~= nil and not f.ringKind and IconShown("classification", f)
    ns.UFDragon.Set(f, on and dragon or nil, Mirrored(f) and "RIGHT" or "LEFT")
end
function PF.UpdateClassIcon(f)
    if not f.ClassIcon then return end
    PF.SetDragon(f, ns.UFDragon.Kind(f.fuiUnit))
end

-- Blizzard's role icon routine (keeps a secret role secret), handed a stand-in frame; the plain
-- role lookup is the fallback
local function UpdateRole(f)
    local icon = f.RoleIcon
    if not IconShown("role", f) then icon:Hide() return end
    if f.ctx and f.ctx.factionIcon then
        local faction = UnitFactionGroup(f.fuiUnit)
        PF.PaintFaction(icon, canaccessvalue(faction) and faction or nil)
        return
    end
    local util = _G.UnitFrameUtil and _G.UnitFrameUtil.UpdateUnitFrameRoleIcon
    if util then
        f.roleProxy = f.roleProxy or { optionTable = { displayRoleIcon = true } }
        f.roleProxy.roleIcon, f.roleProxy.unit = icon, f.fuiUnit
        if pcall(util, f.roleProxy) then return end
    end
    local role = readable(UnitGroupRolesAssigned(f.fuiUnit))
    local atlas = role and ROLE_ATLAS[role]
    if atlas and K.HasAtlas(atlas) then
        icon:SetAtlas(atlas, false)
        icon:Show()
    else
        icon:Hide()
    end
end

local function UpdateReadyCheck(f)
    local icon = f.ReadyIcon
    if not IconShown("readyCheck", f) then icon:Hide() return end
    -- the raid frames keep their own hold
    local hold = readyCheckHold
    if f.ctx then hold = f.ctx.ReadyHold() end
    local status = readable(GetReadyCheckStatus(f.fuiUnit))
    if not status and hold then status = f.lastReady end
    -- a member who never answered was not ready (Blizzard's CompactUnitFrame_FinishReadyCheck)
    if hold and status == "waiting" then status = "notready" end
    if status and READY_ATLAS[status] then
        if hold == nil then f.lastReady = status end
        icon:SetAtlas(READY_ATLAS[status], false)
        icon:Show()
    else
        icon:Hide()
    end
end

-- Far members often report a phase reason: as on Blizzard's raid frames, the phasing icon only
-- shows within 250 yards (a distance the client measured)
local function WithinPhaseDistance(unit)
    local distance, checked = UnitDistanceSquared(unit)
    return canaccessvalue(checked) and checked and canaccessvalue(distance) and distance < 62500 or false
end

local function CenterStatus(unit)
    if C_IncomingSummon and readable(C_IncomingSummon.HasIncomingSummon(unit)) then
        local status = readable(C_IncomingSummon.IncomingSummonStatus(unit))
        local SS = Enum.SummonStatus
        if SS and status == SS.Pending then return "IncomingSummonPending"
        elseif SS and status == SS.Accepted then return "IncomingSummonAccepted"
        elseif SS and status == SS.Declined then return "IncomingSummonDeclined" end
    end
    if readable(UnitHasIncomingResurrection(unit)) then return "IncomingResurrection" end
    if UnitPhaseReason and readable(UnitPhaseReason(unit)) and WithinPhaseDistance(unit) then return "InOtherPhase" end
    if UnitInOtherParty and readable(UnitInOtherParty(unit)) then return "InPublicGroup" end
    return nil
end

local function UpdateStatus(f)
    local icon = f.StatusIcon
    if not IconShown("status", f) then icon:Hide() return end
    local state = CenterStatus(f.fuiUnit)
    local atlas = state and STATUS_ATLAS[state]
    if atlas and K.HasAtlas(atlas) then
        icon:SetAtlas(atlas, false)
        icon:Show()
    else
        icon:Hide()
    end
end

-- A member under Mind Control (or in a duel with you) can't be dispelled: no type icons meanwhile
function PF.UpdateDispelSide(f)
    if f.AuraPos and not (f.ctx and f.ctx.hostile) then ns.AuraPolicy.UpdateSide(f, f.fuiUnit) end
end

-- A group member too far away to be visible comes with no aura durations: Hide Buffs drops until the
-- unit is near again, and a filtered buffs row hides (ns.AuraPolicy.UpdateReach). Enemy tiles keep theirs.
local function UpdateAuraReach(f)
    if not f.AuraPos or (f.ctx and f.ctx.hostile) then return end
    ns.AuraPolicy.UpdateReach(f, f.fuiUnit)
end

-- The resurrection spell you know, if any: Resurrection, Redemption, Ancestral Spirit, Rebirth. Read again
-- only when the spell book changes, not for every dead member on every range check
local RezSpell
do
    local ids = { 2006, 7328, 2008, 20484 }
    local known   -- the spell, false for none, nil until read
    RezSpell = function()
        if known == nil then
            known = false
            for _, id in ipairs(ids) do
                if C_SpellBook.IsSpellKnown(id, Enum.SpellBookSpellBank.Player) then known = id break end
            end
        end
        return known or nil
    end
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("SPELLS_CHANGED")
    watch:SetScript("OnEvent", function() known = nil end)
end

-- Out of range fades the frame (UnitInRange is secret: SetAlphaFromBoolean picks the alpha). The
-- player's own frame never fades; enemy tiles (bosses) go by spell range, as the target frame.
local function UpdateRange(f)
    UpdateAuraReach(f)
    -- the phasing icon follows the distance, so it is checked with the range (enemy tiles have none)
    if f.StatusIcon and f.fuiUnit and not (f.ctx and f.ctx.hostile) and not IsEditing() then
        local near = WithinPhaseDistance(f.fuiUnit)
        if near ~= f.phaseNear then
            f.phaseNear = near
            UpdateStatus(f)
        end
    end
    -- Range Check off (rangeCheck in the frame's settings, on by default): always in full
    local st = TS(f)
    if st and st.rangeCheck == false then
        f:SetAlpha(1)
        return
    end
    if f.ctx and f.ctx.hostile and not IsEditing() and K.ApplyRangeAlpha then
        K.ApplyRangeAlpha(f, f.fuiUnit)
        return
    end
    -- raidN can be the player too
    if f.fuiUnit == "player" or (f.ctx and f.ctx.hostile) or IsEditing() or readable(UnitIsUnit(f.fuiUnit, "player")) then
        f:SetAlpha(1)
        return
    end
    -- a dead member: the range to their corpse, which is where a rez goes (the ghost may be far off),
    -- measured with your resurrection spell when you have one
    if K.IsDead(f.fuiUnit) then
        local rez = RezSpell()
        local r = rez and C_Spell.IsSpellInRange(rez, f.fuiUnit)
        if not canaccessvalue(r) then
            if f.SetAlphaFromBoolean and pcall(f.SetAlphaFromBoolean, f, r, 1, RANGE_ALPHA) then return end
        elseif r ~= nil then
            f:SetAlpha(r and 1 or RANGE_ALPHA)
            return
        end
    end
    -- a range the client could not check is not out of range (as Blizzard's raid frames)
    local inRange, checkedRange = UnitInRange(f.fuiUnit)
    ns.ApplyGroupRange(f, inRange, checkedRange, RANGE_ALPHA)
end

-- the Gamepad UI doubles the target highlight
function PF.TargetBoost()
    return ns.IsGamepadUI and ns.IsGamepadUI() and true or false
end

-- The player's target: a brighter border
local function UpdateTarget(f)
    local hl = f.TargetHighlight
    -- the border's bright copy, or on the plate the name box's glow (the frame's alpha drives both)
    local plate = OnPlate(f) and f.PlateFrame and f.PlateFrame.Strip
    -- the Gamepad UI: a second copy on top, twice as bright, to spot the target picked with the
    -- D-pad
    local boost = PF.TargetBoost()
    hl.Border:SetShown(not plate)
    if hl.Border2 then hl.Border2:SetShown(not plate and boost) end
    if plate then
        if not hl.PlateGlow then
            hl.PlateGlow = hl:CreateTexture(nil, "OVERLAY")
            hl.PlateGlow:SetBlendMode("ADD")
            hl.PlateGlow2 = hl:CreateTexture(nil, "OVERLAY")
            hl.PlateGlow2:SetBlendMode("ADD")
        end
        if hl.plateFor ~= plate then
            hl.plateFor = plate
            for _, glow in ipairs({ hl.PlateGlow, hl.PlateGlow2 }) do
                pcall(glow.SetAtlas, glow, ns.UFRing.STRIP_ATLAS, false)
                glow:SetVertexColor(1, 1, 1, 0.9)
                glow:ClearAllPoints()
                glow:SetAllPoints(plate)
            end
        end
        hl.PlateGlow:Show()
        hl.PlateGlow2:SetShown(boost)
    elseif hl.PlateGlow then
        hl.PlateGlow:Hide()
        hl.PlateGlow2:Hide()
    end
    if IsEditing() then hl:SetAlpha(0) return end
    local isTarget = UnitIsUnit(f.fuiUnit, "target")
    if hl.SetAlphaFromBoolean then
        if not pcall(hl.SetAlphaFromBoolean, hl, isTarget, 1, 0) then hl:SetAlpha(0) end
    else
        hl:SetAlpha(readable(isTarget) and 1 or 0)
    end
end

-- Threat Glow (Look, st.threatGlow): with threat 1-3 the tile's border pulses in the
-- threat colour, and its portrait ring with it (ring styles). A member: its own aggro; an enemy tile
-- (boss): the player's threat on it. Forever Style's plate has no border: the ring alone. None in
-- Edit Mode, but for the aggro test.
local function UpdateThreat(f)
    local st = TS(f)
    local on = not (st and st.threatGlow == false)
    local status
    if f.fuiUnit then
        if on and not IsEditing() then
            if f.ctx and f.ctx.hostile then
                status = readable(UnitThreatSituation("player", f.fuiUnit))
            else
                status = readable(UnitThreatSituation(f.fuiUnit))
            end
        end
    end
    local hostile = f.ctx and f.ctx.hostile
    -- the look follows the tile: the party's style; the raid frames and main tanks always Raid Style;
    -- boss frames and flag carriers (classic tiles) the classic look
    local raidTile = RaidTile(f) and not hostile
    if status and status >= 1 and not OnPlate(f) then
        -- (raid style: aggro held, 2-3, is a steady border, so a glance always tells who has it)
        local r, g, b = K.ThreatColor(status)
        K.SetBorderGlow(f.Border, r, g, b, raidTile and status >= 2)
    else
        K.SetBorderGlow(f.Border)
    end
    if f.ringKind and ns.UFRing then ns.UFRing.UpdateThreat(f) end
    -- Never on an enemy tile: there the status is your threat on the boss, not a warning.
    PF.ThreatFlash(f, not hostile and PF.ThreatWarns(f, status, raidTile))
    PF.UpdateThreatText(f)
end

-- Threat Text (boss frames: ctx.threatText, st.threatPercent, off until ticked): your threat on the boss
-- as the target frame shows it (UnitFrames.lua UF.FillThreatText). The ring styles: above the portrait
-- ring; Modern Style: after the health value. Placed with the texts (LayoutTexts), filled on the threat
-- events. Edit Mode and the settings previews show a sample.
function PF.ThreatTextOn(f)
    local st = f and f.ctx and f.ctx.threatText and TS(f)
    return st and st.threatPercent == true or false
end
function PF.LayoutThreatText(f)
    local text = f.ThreatText
    if not PF.ThreatTextOn(f) then
        if text then text:Hide() end
        return
    end
    if not text then
        -- a layer a strata above the tile: the number draws over the ring's art, as on the unit frames
        local layer = CreateFrame("Frame", nil, f)
        layer:SetAllPoints(f)
        layer:SetFrameStrata("MEDIUM")
        text = ns.UnitFrames.NewText(layer)
        text:SetWordWrap(false)
        f.ThreatText = text
    end
    local ring = f.ringKind and f.RingFrame
    local font = K.Font(PF.FontKey(f), "health")
    local value = f.HealthText
    text:ClearAllPoints()
    if ring then
        K.ApplyFont(text, font, ns.UnitFrames.THREAT_RING_SIZE)
        text:SetJustifyH("CENTER")
        text:SetPoint("BOTTOM", ring, "TOP", 0, 2)
    elseif select(2, Sides(f)) == "LEFT" then
        -- mirrored: the value on the left, the threat after it
        K.ApplyFont(text, font, 0)
        text:SetJustifyH("LEFT")
        text:SetPoint("LEFT", value, "RIGHT", 0, 0)
    else
        -- the threat at the bar's right end, the value moving over for it (on its line: Two-Line Text)
        K.ApplyFont(text, font, 0)
        local _, _, _, _, y = value:GetPoint(1)
        text:SetJustifyH("RIGHT")
        text:SetPoint("RIGHT", f.Health, "RIGHT", -K.TEXT_INSET, y or 0)
        value:ClearAllPoints()
        value:SetPoint("RIGHT", text, "LEFT", 0, 0)
    end
    PF.UpdateThreatText(f)
end
function PF.UpdateThreatText(f)
    local text = f.ThreatText
    if not text then return end
    if not PF.ThreatTextOn(f) then text:Hide() return end
    text:Show()
    ns.UnitFrames.FillThreatText(text, f.fuiUnit, f.ringKind and f.RingFrame, f.HealthText,
        IsEditing() or not f.fuiUnit)
end

-- Whether the health bar flashes. Status 1: this member is above the tank and about to pull aggro.
-- Raid style goes by the member's role: a tank flashes when about to LOSE aggro (2: it
-- holds aggro but someone has more threat), everyone else when about to GET it (1). No roles set: no tank.
function PF.ThreatWarns(f, status, raidTile)
    if not raidTile then return status == 1 end
    local role = UnitGroupRolesAssigned and readable(UnitGroupRolesAssigned(f.fuiUnit))
    if role == "TANK" then return status == 2 end
    return status == 1
end

-- The health bar flash for a member about to pull aggro: a red layer over the whole health
-- bar (any style: the plate and ring styles move f.Health, and the layer follows it), its alpha
-- going 0 -> 0.6 -> 0 about three times a second. It covers the whole bar, not the fill: the fill's
-- width can be secret in a fight, and nothing may be anchored to it. Started and stopped only when
-- the threat status changes, so it costs nothing at rest.
PF.THREAT_FLASH = { 0.6, 0.16 }   -- peak alpha, seconds each way
-- red: no class colour is red, so the flash never blends into a class-coloured health bar (yellow would on rogues)
PF.THREAT_FLASH_COLOR = { 1, 0.1, 0.1 }
function PF.ThreatFlash(f, on)
    local flash = f.FlareUI_ThreatFlash
    if not on then
        if flash and flash.fuiOn then
            flash.fuiOn = false
            flash.Pulse:Stop()
            flash:Hide()
        end
        return
    end
    local bar = f.Health
    if not bar then return end
    if not flash then
        flash = CreateFrame("Frame", nil, bar)
        flash:SetAllPoints(bar)
        local tex = flash:CreateTexture(nil, "OVERLAY")
        tex:SetAllPoints()
        tex:SetColorTexture(1, 1, 1, 1)
        tex:SetBlendMode("ADD")
        tex:SetVertexColor(PF.THREAT_FLASH_COLOR[1], PF.THREAT_FLASH_COLOR[2], PF.THREAT_FLASH_COLOR[3])
        flash.Tex = tex
        local pulse = flash:CreateAnimationGroup()
        pulse:SetLooping("REPEAT")
        local up = pulse:CreateAnimation("Alpha")
        up:SetFromAlpha(0)
        up:SetToAlpha(PF.THREAT_FLASH[1])
        up:SetDuration(PF.THREAT_FLASH[2])
        up:SetOrder(1)
        local down = pulse:CreateAnimation("Alpha")
        down:SetFromAlpha(PF.THREAT_FLASH[1])
        down:SetToAlpha(0)
        down:SetDuration(PF.THREAT_FLASH[2])
        down:SetOrder(2)
        flash.Pulse = pulse
        flash:SetAlpha(0)   -- the animation drives it; at rest (and between loops) nothing shows
        flash:Hide()
        f.FlareUI_ThreatFlash = flash
    end
    if flash.fuiOn then return end
    flash.fuiOn = true
    -- above the fill and the heal and shield layers, under the border and the texts (bar +1 is the
    -- shield clip; the tile's border sits at bar +3)
    flash:SetFrameLevel(bar:GetFrameLevel() + 2)
    flash:Show()
    flash.Pulse:Play()
end

-- "3d" is the stored name of the 2D picture (party and boss tiles). Edit Mode and the settings
-- samples show yours.
local function UpdatePortrait(f)
    local portrait = f.Portrait
    local st = TS(f)
    local mode = (not RaidTile(f) and st and st.portrait) or "none"
    if mode == "model" then mode = "3d" end   -- a saved 3D model setting draws as 2D
    -- the ring always holds a portrait
    if f.ringKind and mode == "none" then mode = "3d" end
    if mode == "none" then portrait:Hide() return end
    local unit = (UnitExists(f.fuiUnit) and not IsEditing() and not f.fuiSample) and f.fuiUnit or "player"
    local tex = portrait.Tex
    if ns.UFRing and ns.UFRing.SyncBack then ns.UFRing.SyncBack(f, mode) end
    -- Class Icon on a player, enemies too (ns.PaintClassIcon); a preview's sample class while editing
    local previewClass = mode == "class" and IsEditing() and f.preview and f.preview.class
    if previewClass then
        tex:SetAtlas(GetClassAtlas(previewClass), false, nil, true)
    elseif mode == "class" and ns.PaintClassIcon(tex, unit) then
        -- (painted)
    elseif IsEditing() and f.preview and f.preview.portrait then
        tex:SetTexture(f.preview.portrait)
        tex:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    else
        SetPortraitTexture(tex, unit, true)
        tex:SetTexCoord(0, 1, 0, 1)
    end
    portrait:Show()
end

local function UpdateCast(f, event, by, barID)
    if not f.Cast then return end
    -- a settings preview's sample has no unit and shows the frame only
    if f.fuiSample then f.Cast:Hide() return end
    K.UpdateCastBar(f.Cast, f.Cast.isEnabled(), event, by, barID)
end

local ApplyPreview, HidePreviewExtras   -- section 9

-- the ring's extras (elite art, level skull)
local function UpdateRing(f)
    if f.ringKind and ns.UFRing then ns.UFRing.Update(f) end
end

-- Aura containers only follow UNIT_AURA for their token: when another unit takes it (roster change,
-- new boss1) the old auras would linger. Rebuild on a new GUID (always when it is secret).
local function RefreshAurasOnNewUnit(f)
    if f.AuraPos or f.AuraHighlight then ns.AuraPolicy.UnitChanged(f, f.fuiUnit, true) end
end

local function UpdateAll(f)
    -- (a settings preview's sample always shows the Edit Mode values)
    -- (a sample is drawn only once laid out: its OnShow can come first)
    -- (a live tile too: a raid tile made at login gets its unit before its layout, RF.starting)
    if not f.fuiLaid then return end
    if IsEditing() or f.fuiSample then
        ApplyPreview(f)
        UpdateRing(f)
        return
    end
    HidePreviewExtras(f)
    if not UnitExists(f.fuiUnit) then return end
    if f.auraWait or f.dispelWait then PF.BuildWaiting(f) end   -- (a party slot filled: its auras now)
    -- (who is drawn: the raid frames' roster pass checks it)
    local guid = UnitGUID(f.fuiUnit)
    guid = canaccessvalue(guid) and guid or nil
    -- someone else behind the same token within the ready check's hold:
    -- the last player's answer goes (the raid clears it in SetTileUnit; party tokens don't change)
    if guid and f.paintedGUID and guid ~= f.paintedGUID then f.lastReady, f.flagKey = nil, nil end
    -- (a new person: the optional events follow their class too, Only Mana Power Bars, PF.WantedEvents)
    if guid and guid ~= f.paintedGUID and f.paintedGUID then PF.SyncTileEvents(f) end
    f.paintedGUID = guid
    RefreshAurasOnNewUnit(f)
    UpdateName(f)
    UpdateLevel(f)
    UpdateHealth(f)
    UpdatePower(f)
    UpdateHealPrediction(f)
    UpdateRaidIcon(f)
    PF.UpdateClassIcon(f)
    PF.UpdatePvP(f)
    UpdateLeader(f)
    UpdateRole(f)
    UpdateReadyCheck(f)
    UpdateStatus(f)
    UpdateRange(f)
    UpdateTarget(f)
    UpdateThreat(f)
    UpdatePortrait(f)
    UpdateCast(f)
    UpdateRing(f)
end

local function UpdatePet(p, glide)
    UpdateRange(p)   -- out of range fades it, as the members (full in Edit Mode)
    if IsEditing() then return end
    if not UnitExists(p.fuiUnit) then return end
    local unit = p.fuiUnit
    p.Health:SetMinMaxValues(0, UnitHealthMax(unit))
    local st = TS(p)
    ns.SetBarValue(p.Health, UnitHealth(unit), glide and st and st.smoothBars and not UnitIsDead(unit))
    p.Health:SetStatusBarColor(K.HealthBarColor(unit, false, st))   -- (Health Colour: the party's)
    p.Name:SetText(SafeName(ns.UnitDisplayName(unit)))
end

-- Show Target Markers (off): the raid marker of what each member is targeting, on the tile's
-- right border. Read as the members' own (a secret index goes to the texture unread).
function PF.UpdateTargetMarker(t)
    local icon = t.RaidIcon
    local st = TS(t)
    if not (st and st.targetMarkers) then icon:Hide() return end
    local index = GetRaidTargetIndex(t.fuiUnit)
    local show
    if not canaccessvalue(index) then show = true else show = index ~= nil and index > 0 end
    if show then SetRaidTargetIconTexture(icon, index) end
    icon:SetShown(show)
end

local function UpdatePartyTarget(t)
    if IsEditing() then return end
    local unit = t.fuiUnit
    if not UnitExists(unit) then return end
    PF.UpdateTargetMarker(t)
    t.Health:SetMinMaxValues(0, UnitHealthMax(unit))
    t.Health:SetValue(UnitHealth(unit))
    t.Health:SetStatusBarColor(K.HealthBarColor(unit, ns.ClassColorsOn(TS(t)), TS(t)))
    t.Name:SetText(SafeName(ns.UnitDisplayName(unit, "targetof")))   -- a party target tile: first name only
end

-- Health and heal prediction are drawn at most once per frame per tile: in a raid one unit can get
-- several health, heal and absorb events in a frame (Blizzard's raid frames batch them the same way).
-- The flush runs in OnUpdate, before the frame is drawn, and only while something waits.
-- dirty[f]: 1 heal prediction only, 2 health with glide, 3 health without glide (the colour too);
-- health is always followed by the prediction (its amounts are clamped by the health missing)
local dirty, flushing = {}, {}
local flusher = CreateFrame("Frame")
local function FlushTiles(self)
    self:SetScript("OnUpdate", nil)
    dirty, flushing = flushing, dirty
    for f, level in pairs(flushing) do
        if f.fuiUnit and f:IsVisible() and not IsEditing() then
            if level >= 2 then
                UpdateHealth(f, level == 2)
                -- death and release come as health ticks: the power text blanks (or returns) with them
                local dead = K.IsDead(f.fuiUnit)
                if dead ~= f.wasDead then
                    f.wasDead = dead
                    UpdatePower(f)
                end
            end
            -- (a plain health tick on a unit with no heal or shield leaves the overlays empty: F1, UF.PredictionArmed)
            if level ~= 2 or f.predArmed ~= false or f.predWanted then UpdateHealPrediction(f) end
        end
        f.predWanted = nil
    end
    wipe(flushing)
end
local function MarkDirty(f, level)
    if level == 1 then f.predWanted = true end   -- (kept when a health tick raises the level)
    local old = dirty[f]
    if not old then
        if not next(dirty) then flusher:SetScript("OnUpdate", FlushTiles) end
        dirty[f] = level
    elseif level > old then
        dirty[f] = level
    end
end

-- the cast events a tile registers (BuildTile), as a set: looked up, not pattern-matched, per event
PF.IS_CAST = {}
for _, event in ipairs(K and K.CAST_EVENTS or {}) do PF.IS_CAST[event] = true end

-- What a unit's flags change on a tile: hostile (charm), helpable (dispels), dead or ghost, connected, tapped.
-- nil when any is unreadable (the tile then repaints as before). A number, so no string is built per event.
function PF.FlagKey(unit)
    if not unit then return nil end
    local a, b, c, d, e = UnitCanAttack("player", unit), UnitCanAssist("player", unit), UnitIsDeadOrGhost(unit),
        UnitIsConnected(unit), UnitIsTapDenied(unit)
    if not (canaccessvalue(a) and canaccessvalue(b) and canaccessvalue(c) and canaccessvalue(d) and canaccessvalue(e)) then
        return nil
    end
    return (a and 16 or 0) + (b and 8 or 0) + (c and 4 or 0) + (d and 2 or 0) + (e and 1 or 0)
end

local function OnMemberEvent(f, event, _, _, _, by, barID)
    -- hidden (solo or in a raid, the holder is): OnShow runs UpdateAll when it comes back
    if IsEditing() or not f:IsVisible() or not f.fuiLaid then return end
    if event == "UNIT_HEALTH" then
        MarkDirty(f, 2)
    elseif event == "UNIT_MAXHEALTH" then
        MarkDirty(f, 3)
    elseif event == "UNIT_POWER_UPDATE" then
        UpdatePowerValue(f)
    elseif event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        UpdatePower(f, event ~= "UNIT_DISPLAYPOWER")
    elseif event == "UNIT_HEAL_PREDICTION" or event == "UNIT_ABSORB_AMOUNT_CHANGED" then
        MarkDirty(f, 1)
    elseif event == "UNIT_NAME_UPDATE" then
        UpdateName(f)
        MarkDirty(f, 3)   -- a far member's class comes with its name: the health colour follows
    elseif event == "UNIT_LEVEL" then
        UpdateLevel(f)
    elseif event == "UNIT_IN_RANGE_UPDATE" then
        UpdateRange(f)
    elseif event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" then
        UpdateThreat(f)
    elseif event == "UNIT_PHASE" or event == "UNIT_OTHER_PARTY_CHANGED" then
        UpdateStatus(f)
    elseif event == "UNIT_PORTRAIT_UPDATE" or event == "UNIT_MODEL_CHANGED" then
        UpdatePortrait(f)
    elseif PF.IS_CAST[event] then
        UpdateCast(f, event, by, barID)
    elseif event == "UNIT_FLAGS" then
        -- every member fires it entering and leaving combat: one batched health repaint (the colour
        -- for charm and tapped, Dead and Ghost with the power text after it). Only when one of those changed:
        -- a pull would repaint every tile twice for nothing
        local key = PF.FlagKey(f.fuiUnit)
        if key and key == f.flagKey then return end
        f.flagKey = key
        MarkDirty(f, 3)
        PF.UpdateDispelSide(f)
    elseif event == "UNIT_FACTION" or event == "UNIT_CONNECTION" then
        f.flagKey = nil   -- (repainted in full here: the next UNIT_FLAGS reads them again)
        PF.UpdateDispelSide(f)
        -- no aura rebuild for these (UNIT_FACTION also fires when the PvP flag changes)
        PF.UpdatePvP(f)
        UpdateHealth(f)
        UpdatePower(f)
        UpdateStatus(f)
        UpdateLevel(f)
        UpdateRing(f)
        -- no range event comes for a disconnect or a return
        if event == "UNIT_CONNECTION" then UpdateRange(f) end
    else
        UpdateAll(f)
    end
end

--------------------------------------------------
-- 5. AURAS
-- Blizzard's aura containers render everything (aura data can be secret): one per place, plus the
-- dispel highlight slot. What each place shows, and on which policy, comes from ns.AuraPolicy.
--------------------------------------------------
local auraSupport
local function HasAuraSupport()
    if auraSupport == nil then auraSupport = K.HasAuraSupport() and true or false end
    return auraSupport
end

local function PrecreateAuraContainers(f)
    if not HasAuraSupport() then return end
    f.AuraPos = {}
    local policy = _G.CustomAuraContainerAuraProcessingPolicy
    -- a tile may use fewer places (f.auraPositions: the raid frames keep theirs inside)
    for _, pos in ipairs(f.auraPositions or AURA_POSITIONS) do
        local ok, container = pcall(CreateFrame, "AuraContainer", nil, f, AURA_CONTAINER_TEMPLATE)
        if ok and container then
            pcall(container.SetUnit, container, f.fuiUnit or "none")
            if policy then pcall(container.SetAuraProcessingPolicy, container, policy.ProcessAura, {}) end
            container.FlareUI_SelfRefresh = policy and true or nil   -- (as AP.ApplyPolicy)
            container:SetFrameLevel(f:GetFrameLevel() + 6)
            container:Hide()
            f.AuraPos[pos] = { container = container, policy = "process" }
        end
    end
    -- the dispel highlight, kept out of Edit Mode's sample data (ApplyPreview draws its own)
    PF.NewDispelHighlight(f)
end

-- The dispel highlight's own container on a frame (tiles, and the player frame: UnitFrames.lua)
function PF.NewDispelHighlight(f)
    if f.AuraHighlight then return f.AuraHighlight end
    local okH, hl = pcall(CreateFrame, "AuraContainer", nil, f, AURA_CONTAINER_TEMPLATE)
    if okH and hl then
        pcall(hl.SetUnit, hl, f.fuiUnit or "none")
        hl:SetSize(1, 1)
        hl:SetPoint("CENTER", f, "CENTER")
        hl:SetFrameLevel(f:GetFrameLevel() + 3)
        f.AuraHighlight = { container = hl, keys = {}, generation = 0 }
    end
    return f.AuraHighlight
end

-- Aura buttons inside the frame pass clicks through to it and keep their tooltip
PF.clicksWait = setmetatable({}, { __mode = "k" })
local function PassClicks(button)
    if InCombatLockdown() then PF.clicksWait[button] = true return end
    if button.SetPropagateMouseClicks then pcall(button.SetPropagateMouseClicks, button, true) end
end

-- Party and raid tiles' aura tooltips: Tooltips > On Party/Raid Auras (tooltips.visibility.groupAuras).
-- Never: hovering an icon falls through to the tile (its unit tooltip, mouseover
-- healing). Always (the default): the icons take the mouse. Hide in Combat: only out of a fight, switched as one
-- starts (PLAYER_REGEN_DISABLED, the last moment before lockdown) and ends, so mouseover healing
-- works in it. Clicks reach the tile either way. Boss tiles keep theirs.
local groupAuraButtons = setmetatable({}, { __mode = "k" })
local inFight = false
-- With the Tooltips module off nothing of it applies: the icons show their tooltips, as on Blizzard's own
-- party and raid frames.
local function GroupAuraMouse()
    local db = ns.db and ns.db.profile and ns.db.profile.tooltips
    if not (db and db.enabled) then return true end
    local mode = db.visibility and db.visibility.groupAuras or "always"
    return mode == "always" or (mode == "combat" and not inFight)
end

local function NoAuraTooltip(f, button)
    if f and f.ctx and f.ctx.hostile then return end
    groupAuraButtons[button] = true
    ns.MarkAuraTooltip(button, "group")
    local on = GroupAuraMouse()
    -- (the answer the buttons start with, so the first fight's start finds nothing to change)
    if PF.auraMouseOn == nil then PF.auraMouseOn = on end
    if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, on) end
end

-- force: every button again (a setting changed); otherwise only when the answer changed: going over every aura
-- button of every tile at a fight's start, the answer the same, cost a pull after a reload about 750 ms.
function PF.ApplyAuraMouse(force)
    local on = GroupAuraMouse()
    if not force and not PF.auraMouseStale and PF.auraMouseOn == on then return end
    PF.auraMouseOn, PF.auraMouseStale = on, nil
    for button in pairs(groupAuraButtons) do
        -- (where auras are secret the game locks these buttons and each refused call is slow: the first refusal
        -- ends the pass, and the next fight's start or end tries again)
        if button.SetMouseMotionEnabled and not pcall(button.SetMouseMotionEnabled, button, on) then
            PF.auraMouseStale = true
            return
        end
    end
end

do
    local fight = CreateFrame("Frame")
    fight:RegisterEvent("PLAYER_REGEN_DISABLED")
    fight:RegisterEvent("PLAYER_REGEN_ENABLED")
    fight:SetScript("OnEvent", function(_, event)
        inFight = event == "PLAYER_REGEN_DISABLED"
        PF.ApplyAuraMouse()
        if not inFight then
            for button in pairs(PF.clicksWait) do PassClicks(button) end
            wipe(PF.clicksWait)
        end
    end)
end

-- A dispel type's symbol, drawn by Blizzard from the aura
local function InitDispelIcon(button, size, inside)
    button:SetSize(size, size)
    if not button.FlareUI_DispelIcon then
        button.FlareUI_DispelIcon = button:CreateTexture(nil, "ARTWORK")
        button.FlareUI_DispelIcon:SetAllPoints()
    end
    pcall(button.ClearDispelTypeTextures, button)
    local styles = Enum.CustomAuraButtonDispelTypeTextureStyle
    if styles then
        pcall(button.AddDispelTypeTexture, button, button.FlareUI_DispelIcon, {
            style = styles.Icon, showWhenHarmful = true, showWhenHelpful = false,
        })
    end
    if inside then PassClicks(button) end
    NoAuraTooltip(nil, button)   -- (dispel icons: party and raid tiles only)
end

-- a tile's fonts: its context's (raid, boss), else the party frames'
function PF.FontKey(f) return f and f.ctx and f.ctx.fontKey or "party" end

-- the unit frames' Aura Timer; inside the frame in the middle of the icon, never under it
local function LaneLook(size, isDebuff, inside, f)
    local timer = UFAura("auraTimer", "none")
    if inside and timer ~= "none" then timer = "middle" end
    return ns.AuraLook and ns.AuraLook.ForUnit(size, isDebuff, false, UFAura("auraStyle", "square"), "both", timer, PF.FontKey(f))
end

-- Where a place's auras start and which way they grow
local SIDE_GAP = 4   -- beside the frame
local EDGE_GAP = K and K.AURA_GAP or 2   -- above and below it, as on the unit frames
-- the room the cast bar takes on its side (Cast Bar > Position: Above or Below) while it shows, else nil:
-- the auras on that side move past it, as on every frame with a cast bar
function PF.CastRoom(f, top)
    if not (f.Cast and f.Cast:IsShown() and f.Cast.isEnabled()) then return nil end
    local st = TS(f)
    if (st.castbarPosition == "TOP") ~= top then return nil end
    -- the cast bar's gap from the frame, the bar, and the same gap again before the auras
    return (st.castHeight or 16) + 2 * K.CAST_GAP
end
local function AuraAnchor(f, pos)
    local gap, inset = SIDE_GAP, 2
    if EDGE_PLACES[pos] then gap = EDGE_GAP end
    local health = f.Health
    local H = AnchorUtil.FlowDirection
    local point, rel, relPoint, x, y, growH, growV
    if pos == "RIGHT" then
        point, rel, relPoint, x, y, growH, growV = "TOPLEFT", f, "TOPRIGHT", gap, -K.INSET, H.Right, H.Down
    elseif pos == "LEFT" then
        point, rel, relPoint, x, y, growH, growV = "TOPRIGHT", f, "TOPLEFT", -gap, -K.INSET, H.Left, H.Down
    elseif pos == "ABOVE" or pos == "ABOVE_RIGHT" or pos == "ABOVE_WIDE" then
        -- over the frame, pushed above the cast bar while it shows there
        local above = PF.CastRoom(f, true) or gap
        if pos == "ABOVE_RIGHT" then
            point, rel, relPoint, x, y, growH, growV = "BOTTOMRIGHT", f, "TOPRIGHT", -K.INSET - RingClear(f, false, above), above, H.Left, H.Up
        else
            -- (ABOVE_WIDE: the whole width, from the left, past the ring when it is on the left)
            point, rel, relPoint, x, y, growH, growV = "BOTTOMLEFT", f, "TOPLEFT", K.INSET + RingClear(f, true, above), above, H.Right, H.Up
        end
    elseif pos == "BELOW" or pos == "BELOW_RIGHT" or pos == "BELOW_WIDE" then
        -- under the frame, pushed below the cast bar while it shows there
        local below = PF.CastRoom(f, false) or gap
        if pos == "BELOW_RIGHT" then
            point, rel, relPoint, x, y, growH, growV = "TOPRIGHT", f, "BOTTOMRIGHT", -K.INSET - RingClear(f, false, below), -below, H.Left, H.Down
        else
            point, rel, relPoint, x, y, growH, growV = "TOPLEFT", f, "BOTTOMLEFT", K.INSET + RingClear(f, true, below), -below, H.Right, H.Down
        end
    elseif pos == "INSIDE_TOP" then
        point, rel, relPoint, x, y, growH, growV = "TOPLEFT", health, "TOPLEFT", inset, -inset, H.Right, H.Down
    elseif pos == "INSIDE_BOTTOM" then
        point, rel, relPoint, x, y, growH, growV = "BOTTOMLEFT", health, "BOTTOMLEFT", inset, inset, H.Right, H.Up
    elseif pos == "INSIDE_CENTER" or pos == "INSIDE_LEFT" then
        -- the middle row: from the left, across (or along the left side's middle)
        point, rel, relPoint, x, y, growH, growV = "LEFT", health, "LEFT", inset, 0, H.Right, H.Down
    elseif pos == "INSIDE_RIGHT" then
        point, rel, relPoint, x, y, growH, growV = "RIGHT", health, "RIGHT", -inset, 0, H.Left, H.Down
    elseif pos == "INSIDE_TOPLEFT" then
        point, rel, relPoint, x, y, growH, growV = "TOPLEFT", health, "TOPLEFT", inset, -inset, H.Right, H.Down
    elseif pos == "INSIDE_TOPRIGHT" then
        point, rel, relPoint, x, y, growH, growV = "TOPRIGHT", health, "TOPRIGHT", -inset, -inset, H.Left, H.Down
    elseif pos == "INSIDE_BOTTOMLEFT" then
        point, rel, relPoint, x, y, growH, growV = "BOTTOMLEFT", health, "BOTTOMLEFT", inset, inset, H.Right, H.Up
    elseif pos == "PORTRAIT" then
        -- the dispel grid, centred on the portrait: from its top-left, two to a row
        local _, whole = DispelGrid(f)
        point, rel, relPoint, x, y, growH, growV = "TOPLEFT", PortraitCentre(f), "CENTER", -whole / 2, whole / 2, H.Right, H.Down
    else -- INSIDE_BOTTOMRIGHT
        point, rel, relPoint, x, y, growH, growV = "BOTTOMRIGHT", health, "BOTTOMRIGHT", -inset, inset, H.Left, H.Up
    end
    -- Name Above Frames (BarText.lua): the places above the frame go over the name
    if pos == "ABOVE" or pos == "ABOVE_RIGHT" or pos == "ABOVE_WIDE" then y = y + (f.nameAboveLift or 0) end
    -- (a heal spot in this corner: the row starts beside it)
    local room = PF.SpotRoom(f, pos)
    if room > 0 then x = x + (growH == H.Left and -room or room) end
    return point, rel, relPoint, x, y, growH, growV
end

-- HEAL SPOTS (off): one icon per corner of the health bar, each kept for one of your spells (Renew always top left),
-- so who has it and who doesn't shows at a glance. Blizzard's aura slots find the spell by its IDs and show, hide and
-- time the icon, in a fight too: no aura is read here. One slot (one button) a corner, all in one container a tile.
-- A buff or debuff row in the same corner starts beside the spot (PF.SpotRoom), and a spell on a spot leaves the buffs
-- row (PF.SpotRules). Forever Style's slim bar holds two, at its left and right end, no taller than the bar: the
-- first two picks.
PF.Spots = {
    CORNERS = { "TOPLEFT", "TOPRIGHT", "BOTTOMLEFT", "BOTTOMRIGHT" },
    ENDS = { "LEFT", "RIGHT" },   -- on the plate
    SIZE = 14,
    -- key: the saved choice; every rank, first the one that names it. anyone: also when somebody else cast it.
    -- soul: Weakened Soul, a debuff: the game takes no spell IDs for those on friends, so it is "your own debuff,
    -- 20 seconds at most" (Recently Bandaged lasts a minute)
    SPELLS = {
        PRIEST = {
            { key = "renew", 139, 6074, 6075, 6076, 6077, 6078, 10927, 10928, 10929, 25315,
              425268, 425269, 425270, 425271, 425272, 425273, 425274, 425275, 425276, 425277 },
            { key = "shield", 17, 592, 600, 3747, 6065, 6066, 10898, 10899, 10900, 10901 },
            { key = "mending", 401859, 1240826, 1240827, 401877, 1240848, 1240849 },
            { key = "soul", soul = true, 6788 },
            { key = "fearward", 6346 },
            { key = "fortitude", anyone = true, 1243, 1244, 1245, 2791, 10937, 10938, 21562, 21564 },
        },
        DRUID = {
            { key = "rejuvenation", 774, 1058, 1430, 2090, 2091, 3627, 8910, 9839, 9840, 9841, 25299 },
            { key = "regrowth", 8936, 8938, 8939, 8940, 8941, 9750, 9856, 9857, 9858 },
            { key = "wildgrowth", 408120, 1238214, 1238215 },
            { key = "innervate", 29166 },
            { key = "abolishpoison", 2893 },
            { key = "wild", anyone = true, 1126, 5232, 6756, 5234, 8907, 9884, 9885, 21849, 21850 },
        },
        PALADIN = {
            { key = "protection", 1022, 5599, 10278 },
            { key = "sacrifice", 6940, 20729 },
            { key = "oath", 1328548 },
            { key = "freedom", 1044 },
        },
        SHAMAN = { { key = "riptide", 408521, 1239242, 1239243 } },
        MAGE = { { key = "intellect", anyone = true, 1459, 1460, 1461, 10156, 10157, 23028 } },
    },
    -- each corner's spell until another is picked, in CORNERS' order
    DEFAULTS = {
        PRIEST = { "renew", "shield", "mending", "soul" }, DRUID = { "rejuvenation", "regrowth", "wildgrowth" },
        PALADIN = { "protection", "sacrifice", "oath" }, SHAMAN = { "riptide" }, MAGE = { "intellect" },
    },
    -- the corners a row at this place starts from
    ROOM = { INSIDE_TOPLEFT = 1, INSIDE_TOP = 1, INSIDE_TOPRIGHT = 2, INSIDE_BOTTOMLEFT = 3, INSIDE_BOTTOM = 3, INSIDE_BOTTOMRIGHT = 4 },
}
-- the saved pick of corner i: per class, as characters can share a profile
function PF.Spots.Field(i) return "healSpot" .. (select(2, UnitClass("player")) or "") .. i end
function PF.Spots.Default(i)
    local list = PF.Spots.DEFAULTS[select(2, UnitClass("player"))]
    return list and list[i] or "OFF"
end
function PF.Spots.List() return PF.Spots.SPELLS[select(2, UnitClass("player"))] end
function PF.Spots.Name(spell)
    return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spell[1]) or tostring(spell[1])
end
-- the biggest icon: on the plate the bar's height, clear of its rims
function PF.Spots.Most(f)
    local bar = OnPlate(f) and f.Health and f.Health:GetHeight() or 0
    return bar > 0 and math_max(6, math_min(30, math_floor(bar) - 2)) or 30
end
function PF.Spots.Size(st, f)
    return math_max(6, math_min(PF.Spots.Most(f), math_floor((tonumber(st and st.healSpotSize) or PF.Spots.SIZE) + 0.5)))
end
-- the spell on corner i of a tile, or nil
function PF.Spots.Pick(f, st, i)
    if not (st and st.healSpots) or (f and f.ctx and f.ctx.hostile) or (OnPlate(f) and not PF.Spots.ENDS[i]) then return nil end
    local want = st[PF.Spots.Field(i)] or PF.Spots.Default(i)
    for _, spell in ipairs(PF.Spots.List() or {}) do
        if spell.key == want then return spell end
    end
end
-- the room corner i's spot takes from a row there
function PF.Spots.Taken(f, st, i)
    return PF.Spots.Pick(f, st, i) and PF.Spots.Size(st, f) + AURA_SPACING or 0
end
function PF.SpotRoom(f, pos)
    local i = PF.Spots.ROOM[pos]
    return i and PF.Spots.Taken(f, TS(f), i) or 0
end
-- what the rows leave out: the spells on the spots (with everyone's buffs in the row, only those a spot shows from
-- everyone), and whether Weakened Soul has a spot. nil: nothing.
function PF.SpotRules(f, st)
    local ids, soul
    for i = 1, #PF.Spots.CORNERS do
        local spell = PF.Spots.Pick(f, st, i)
        if spell and spell.soul then
            soul = true
        elseif spell and (spell.anyone or st.onlyMyBuffs ~= false) then
            ids = ids or {}
            for _, id in ipairs(spell) do ids[id] = true end
        end
    end
    return (ids or soul) and { ids = ids, soul = soul } or nil
end
function PF.SpotSig(f, st)
    local parts = {}
    for i = 1, #PF.Spots.CORNERS do
        local spell = PF.Spots.Pick(f, st, i)
        parts[i] = spell and spell.key or "-"
    end
    return table.concat(parts, ",") .. ":" .. PF.Spots.Size(st, f) .. (OnPlate(f) and ":ends" or "")
end
-- where corner i's icon sits, on a slot's button or a sample
function PF.Spots.Place(f, region, i)
    local corner = PF.Spots.CORNERS[i]
    region:ClearAllPoints()
    if OnPlate(f) then
        local at = PF.Spots.ENDS[i]
        region:SetPoint(at, f.Health, at, at == "LEFT" and 1 or -1, 0)
        return
    end
    region:SetPoint(corner, f.Health, corner, corner:find("LEFT") and 2 or -2, corner:find("TOP") and -2 or 2)
end
function PF.ConfigureSpots(f)
    -- (a tile with no unit yet, and the previews drawn by hand, build none)
    if f.noAuras or not HasAuraSupport() then return end
    local st = TS(f)
    if not st then return end
    local spots = f.HealSpots
    local picks, any = {}, false
    for i = 1, #PF.Spots.CORNERS do
        picks[i] = PF.Spots.Pick(f, st, i)
        any = any or picks[i] ~= nil
    end
    if not any and not spots then return end
    if not spots then
        local ok, container = pcall(CreateFrame, "AuraContainer", nil, f, AURA_CONTAINER_TEMPLATE)
        if not (ok and container) then return end
        container:SetSize(1, 1)
        container:SetPoint("CENTER", f, "CENTER")
        ns.AuraPolicy.ApplyPolicy(container, "none")
        spots = { container = container, slots = {}, count = 0 }
        f.HealSpots = spots
    end
    local container, size = spots.container, PF.Spots.Size(st, f)
    local font = K.Font(PF.FontKey(f), "auras")
    local showTimer = UFAura("auraTimer", "none") ~= "none"
    local editing = IsEditing()   -- (slots get no samples in Edit Mode: ApplyPreviewExtras draws them)
    -- (the frames are laid out again on every refresh, up to 40 raid tiles: only a change goes further)
    local sig = ns.AuraGroups.Sig(PF.SpotSig(f, st), font, showTimer, editing, f:GetFrameLevel(), f.auraLift or 6,
        LaneLook(size, false, true, f), LaneLook(size, true, true, f))
    if spots.signature == sig then return end
    spots.signature = sig
    container:SetFrameLevel(f:GetFrameLevel() + (f.auraLift or 6) + 1)
    for i = 1, #PF.Spots.CORNERS do
        local spell = picks[i]
        -- a slot can't be removed and its button is styled once: one slot per look, used again when that look comes back
        spots.slots[i] = spots.slots[i] or {}
        local wanted
        if spell and not editing then
            local isDebuff = spell.soul and true or false
            local look = LaneLook(size, isDebuff, true, f)
            local style = ns.AuraGroups.Sig(size, isDebuff, font, showTimer, look, OnPlate(f))
            local filter = isDebuff and "HARMFUL|PLAYER" or spell.anyone and "HELPFUL" or "HELPFUL|PLAYER"
            local candidates = { maxDuration = 20 }
            if not isDebuff then
                candidates = { includeSpellIDs = {} }
                for _, id in ipairs(spell) do candidates.includeSpellIDs[id] = true end
            end
            wanted = spots.slots[i][style]
            if wanted then
                pcall(container.SetAuraSlotFilterString, container, wanted, filter)
                pcall(container.SetAuraSlotCandidateFilters, container, wanted, candidates)
                pcall(container.SetAuraSlotEnabled, container, wanted, true)
            else
                spots.count = spots.count + 1
                local key = "spot" .. spots.count
                local ok, err = pcall(container.AddAuraSlot, container, key, filter, {
                    candidateFilters = candidates,
                    initializeFrame = function(button)
                        button.FlareUI_AuraOwner = f
                        K.InitAuraButton(button, size, isDebuff, f.fuiUnit, font, showTimer, look)
                        PF.Spots.Place(f, button, i)
                        PassClicks(button)
                        NoAuraTooltip(f, button)
                    end,
                })
                if ok then
                    spots.slots[i][style] = key
                    wanted = key
                else
                    geterrorhandler()(err)
                end
            end
        end
        for _, key in pairs(spots.slots[i]) do
            if key ~= wanted then pcall(container.SetAuraSlotEnabled, container, key, false) end
        end
    end
    pcall(container.SetEditModePreviewEnabled, container, false)
    pcall(container.SetUnit, container, f.fuiUnit or "none")
    container:SetShown(any and not editing)
    ns.AuraPolicy.SpotReach(f, f.fuiUnit)
    if any and not editing then
        ns.AuraPolicy.Watch(container)
        pcall(container.UpdateAllAuras, container)
    end
end
-- the Edit Mode section, the same on the party and raid frames. getS(key), setS(key): the frame's plain get and set;
-- onPlate(): Forever Style's plate, with a left and a right spot; tile(): a frame to measure there
function PF.SpotSettings(getS, setS, onPlate, tile)
    local function plate() return onPlate and onPlate() and true or false end
    local function off() return not getS("healSpots")() or not PF.Spots.List() end
    local function corners() return off() or plate() end
    local function ends() return off() or not plate() end
    local spots = { { L["Top Left Spot"], 1, corners }, { L["Top Right Spot"], 2, corners },
        { L["Bottom Left Spot"], 3, corners }, { L["Bottom Right Spot"], 4, corners } }
    if onPlate then
        spots[#spots + 1] = { L["Left Spot"], 1, ends }
        spots[#spots + 1] = { L["Right Spot"], 2, ends }
    end
    local items = {
        { name = L["Heal Spots"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return getS("healSpots")() and true or false end,
          set = function(layoutName, value) setS("healSpots")(layoutName, value and true or false) end,
          desc = L["Keeps each of your heals and shields in its own place on the health bar, so you see at a glance who has it. For priests, druids, paladins, shamans and mages."] },
    }
    for _, spot in ipairs(spots) do
        local i = spot[2]
        items[#items + 1] = { name = spot[1], kind = LEM.SettingType.Dropdown, default = PF.Spots.Default(i), hidden = spot[3],
            values = function()
                local values = { { text = L["Off"], value = "OFF", isRadio = true } }
                for _, spell in ipairs(PF.Spots.List() or {}) do
                    values[#values + 1] = { text = PF.Spots.Name(spell), value = spell.key, isRadio = true }
                end
                return values
            end,
            get = function() return getS(PF.Spots.Field(i))() or PF.Spots.Default(i) end, set = setS(PF.Spots.Field(i)),
            desc = L["The spell this spot shows. Each class keeps its own picks."] }
    end
    items[#items + 1] = ns.WithLiveMax({ name = L["Spot Size"], kind = LEM.SettingType.Slider, default = PF.Spots.SIZE, minValue = 6, maxValue = 30, valueStep = 1,
        liveMax = function() return PF.Spots.Most(tile and tile()) end,
        get = function() return PF.Spots.Size({ healSpotSize = getS("healSpotSize")() }, tile and tile()) end, set = setS("healSpotSize"), hidden = off,
        desc = L["The size of these icons."] })
    return items
end

-- Anchors a container at its place and sets its flow
local function PlaceAuraContainer(f, pos, container, size, perRow, line)
    local point, rel, relPoint, x, y, growH, growV = AuraAnchor(f, pos)
    -- a middle place: the container hangs on its side's middle and the row flows from its top
    local flowAnchor, V = point, growV
    if point == "LEFT" or point == "RIGHT" then flowAnchor = "TOP" .. point end
    container:ClearAllPoints()
    container:SetPoint(point, rel, relPoint, x, y)
    local lineSize = line and math_max(size, line) or perRow * (size + AURA_SPACING)
    pcall(container.SetFlowLayoutAxis, container, AnchorUtil.FlowLayoutAxis.Horizontal)
    pcall(container.SetFlowLayoutAnchorPoint, container, flowAnchor)
    pcall(container.SetFlowLayoutGrowthDirection, container, growH, V)
    pcall(container.SetFlowLayoutMaximumLineSize, container, lineSize)
    pcall(container.SetFlowLayoutPadding, container, 0, 0, 0, 0)
end

-- Two clashing places (PF.AuraStack): the further container hangs past the nearer one, on its own
-- side, through a strip as wide as the place's anchor (nothing measured: sizes can be secret)
function PF.PlaceStackedAuras(f)
    local st = TS(f)
    local near, far = PF.AuraStack(st)
    if not near or st[near] == st[far] or not f.AuraPos then return end
    local inner, outer = f.AuraPos[st[near]], f.AuraPos[st[far]]
    if not (inner and outer) then return end
    -- (past the nearer place's second container when that has a line of its own)
    local innerExtra = f.AuraPos[st[near] .. "+"]
    if innerExtra and innerExtra.lineOwn then inner = innerExtra end
    local point, rel, _, x, _, _, growV = AuraAnchor(f, st[far])
    local up = growV == AnchorUtil.FlowDirection.Up
    local side = (point:find("LEFT") and "LEFT") or (point:find("RIGHT") and "RIGHT") or "LEFT"
    ns.AuraPolicy.HangPast(f, outer.container, inner.container, rel, up, side, x, AURA_SPACING)
end

-- Dispel icons alone in their place: one icon per type you can dispel, as Forever's raid frames show
-- them (a group repeats a type, and three Magic debuffs push the Poison symbol out). A slot per type,
-- one button each, filtered by type in Blizzard's code (the type is never read here), in a fixed cell
-- each in the order Magic, Curse, Disease, Poison. No class dispels more than three types. Edit Mode
-- keeps the group: slots get no sample icons.
local DISPEL_SLOT_TYPES = {
    PRIEST = { "Magic", "Disease" }, PALADIN = { "Magic", "Disease", "Poison" }, SHAMAN = { "Disease", "Poison" },
    DRUID = { "Curse", "Poison" }, MAGE = { "Curse" }, WARLOCK = { "Magic" },
}

local function DisableDispelSlots(container, entry)
    for key in pairs(entry.dispelSlots or {}) do pcall(container.SetAuraSlotEnabled, container, key, false) end
end

-- true when the place shows as slots (its groups then step aside)
local function ConfigureDispelSlots(f, pos, entry, container, lanes, size, perRow, inside)
    local lane = lanes[1]
    local processed = AuraUtil and AuraUtil.AuraUpdateChangedType
    local _, class = UnitClass("player")
    local types = DISPEL_SLOT_TYPES[class]
    if #lanes ~= 1 or lane.kind ~= "dispels" or IsEditing() or not types or not processed or not container.AddAuraSlot then
        DisableDispelSlots(container, entry)
        return false
    end
    ns.AuraGroups.Finish(container, entry)
    entry.dispelSlots = entry.dispelSlots or {}
    local point, _, _, _, _, growH, growV = AuraAnchor(f, pos)
    -- the cells grow from where the container meets its place (its own size doesn't matter then)
    local corner = (point == "LEFT" or point == "RIGHT") and ("TOP" .. point) or point
    local sx = growH == AnchorUtil.FlowDirection.Left and -1 or 1
    local sy = growV == AnchorUtil.FlowDirection.Up and 1 or -1
    local step = size + AURA_SPACING
    local used = {}
    for i, dtype in ipairs(types) do
        local key = "dispel" .. dtype
        used[key] = true
        local button = entry.dispelSlots[key]
        if button then
            pcall(container.SetAuraSlotEnabled, container, key, true)
            pcall(InitDispelIcon, button, size, inside)
        else
            local ok, frame = pcall(container.AddAuraSlot, container, key, lane.filter, {
                candidateFilters = { processedAuraType = processed.Dispel, includeDispelTypes = { [dtype] = true } },
                initializeFrame = function(b) InitDispelIcon(b, size, inside) end,
            })
            if ok and frame then
                entry.dispelSlots[key] = frame
                button = frame
            end
        end
        if button then
            local col, row = (i - 1) % perRow, math_floor((i - 1) / perRow)
            pcall(function()
                button:ClearAllPoints()
                button:SetPoint(corner, container, point, sx * col * step, sy * row * step)
            end)
        end
    end
    for key in pairs(entry.dispelSlots) do
        if not used[key] then pcall(container.SetAuraSlotEnabled, container, key, false) end
    end
    return true
end

-- A place's second container (ns.AuraPolicy.SplitPlace), made when first needed: kept in f.AuraPos beside the
-- places, so whatever walks them all reaches it
PF.Extra = {}
function PF.Extra.Key(pos) return pos .. "+" end
function PF.Extra.Entry(f, pos)
    local key = PF.Extra.Key(pos)
    local entry = f.AuraPos[key]
    if entry then return entry end
    local container = ns.AuraPolicy.LayoutFrame("AuraContainer", f, AURA_CONTAINER_TEMPLATE)   -- (placed past the first one)
    if not container then return nil end
    pcall(container.SetUnit, container, f.fuiUnit or "none")
    container:Hide()
    entry = { container = container }
    f.AuraPos[key] = entry
    return entry
end

-- The second container past the first: on along its row, or on a line of its own (nothing measured: the
-- first one's size can be secret)
function PF.Extra.Place(f, pos, first, container, beside)
    local point, _, _, _, _, growH, growV = AuraAnchor(f, pos)
    local up = growV == AnchorUtil.FlowDirection.Up
    local left = growH == AnchorUtil.FlowDirection.Left
    if point == "LEFT" or point == "RIGHT" then up = false end
    local v, h = up and "BOTTOM" or "TOP", left and "RIGHT" or "LEFT"
    container:ClearAllPoints()
    if beside then
        container:SetPoint(v .. h, first, v .. (left and "LEFT" or "RIGHT"), left and -AURA_SPACING or AURA_SPACING, 0)
    else
        container:SetPoint(v .. h, first, (up and "TOP" or "BOTTOM") .. h, 0, up and AURA_SPACING or -AURA_SPACING)
    end
end

-- YOUR WEAPON ENCHANTS on your own party tile: imbues, poisons, oils and stones
-- are no auras, so the game's aura rows never list them. As on the player frame (UnitFrames.lua
-- UF.LeadBuffs): a spacer group leads the buffs row and keeps room for them, and the icons sit in that
-- room. Only your own tile: the game tells addons about your weapons alone.
function PF.LeadEnchants(f, perPos)
    local had = f.enchantLead
    f.enchantLead = nil
    -- (not while the buffs hang past the debuffs, PF.PlaceStackedAuras: their row has no fixed spot)
    local st = TS(f)
    local _, far = PF.AuraStack(st)
    local hung = far == "buffs" and st.buffs ~= st.debuffs
    if f.fuiUnit == "player" and not f.ctx and not IsEditing() and not hung then
        for _, pos in ipairs(AURA_POSITIONS) do
            local list = perPos[pos]
            local first = list and list[1]
            if pos ~= "PORTRAIT" and first and first.key == "buffs" then
                local lead = {}
                for k, v in pairs(first) do lead[k] = v end
                lead.key, lead.lead, lead.fillCount = "enchantLead", true, nil
                first.joinPrevious = true
                table.insert(list, 1, lead)
                return true
            end
        end
    end
    if had and PF.enchantTile == f then PF.enchantTile = nil end
    return false
end
function PF.AddEnchantLead(f, pos, container, entry, lane, index, inside)
    local UF = ns.UnitFrames
    local size = ns.AuraSize(TS(f), false, 18)
    local n = f.FlareUI_Enchants and f.FlareUI_Enchants.leadCount or 0
    local key = ns.AuraGroups.Add(container, entry, lane.key, "lead", lane.filter, {
        maxFrameCount = 1, candidateFilters = lane.candidates, initializeFrame = UF.InitSpacer,
        layout = UF.EnchantLeadLayout(size, n, index),
    })
    if not key then return end
    pcall(container.SetAuraGroupEnabled, container, key, n > 0)
    f.enchantLead = { container = container, key = key, size = size, index = index, pos = pos,
        look = LaneLook(size, false, inside, f) }
    f.enchantStamp = (f.enchantStamp or 0) + 1   -- the icons restyle once
    PF.enchantTile = f
end
-- the icons in the room the spacer keeps: from the row's start, one step each the way the row grows.
-- Anchored where the buffs container is (the tile or its health bar), never to the container itself:
-- the game refuses an addon's frame anchored to an aura container (UntrustedLayoutScriptExecution
-- errors). The player frame does the same (UnitFrames.lua UF.PlaceEnchants).
function PF.PlaceEnchants(f)
    local lead, holder = f.enchantLead, f.FlareUI_Enchants
    if not (lead and holder) then return end
    local point, rel, relPoint, x, y, growH = AuraAnchor(f, lead.pos)
    local step = (lead.size + AURA_SPACING) * (growH == AnchorUtil.FlowDirection.Left and -1 or 1)
    local n = 0
    for _, b in ipairs(holder.enchants or {}) do
        if b.enchant then
            local spot = point .. relPoint .. (x + n * step) .. ":" .. y
            if b.FlareUI_PFSpot ~= spot or b.FlareUI_PFOn ~= rel then
                b.FlareUI_PFSpot, b.FlareUI_PFOn = spot, rel
                b:ClearAllPoints()
                b:SetPoint(point, rel, relPoint, x + n * step, y)
            end
            n = n + 1
        end
    end
end
function PF.UpdateEnchants()
    local UF, AU = ns.UnitFrames, ns.Auras
    local f = PF.enchantTile
    local lead = f and f.enchantLead
    for tile in pairs(PF.enchantHolders or {}) do
        -- (a tile that had them and no longer leads: emptied)
        if tile ~= f and tile.FlareUI_Enchants then
            for _, b in ipairs(tile.FlareUI_Enchants.enchants or {}) do b.enchant = nil b:Hide() end
            tile.FlareUI_Enchants:SetScript("OnUpdate", nil)
            tile.FlareUI_Enchants.FlareUI_EnchantTicking, tile.FlareUI_Enchants.leadCount = false, 0
            PF.enchantHolders[tile] = nil
        end
    end
    if not (f and lead and AU and AU.ReadEnchants and AU.ShowEnchants) then return end
    local list = UF.EnchantsShown(AU.ReadEnchants(), TS(f))
    local holder = f.FlareUI_Enchants
    if not holder then
        holder = CreateFrame("Frame", nil, f)
        holder:SetAllPoints(f)
        f.FlareUI_Enchants = holder
    end
    PF.enchantHolders = PF.enchantHolders or {}
    PF.enchantHolders[f] = true
    if not PF.enchantDriver then
        local driver = CreateFrame("Frame")
        for _, event in ipairs(UF.ENCHANT_EVENTS) do pcall(driver.RegisterEvent, driver, event) end
        pcall(driver.RegisterUnitEvent, driver, "UNIT_INVENTORY_CHANGED", "player")
        driver:SetScript("OnEvent", function(_, event)
            PF.UpdateEnchants()
            if event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" or event == "PLAYER_ENTERING_WORLD" then
                C_Timer.After(1, PF.UpdateEnchants)
            end
        end)
        PF.enchantDriver = driver
    end
    holder:SetFrameLevel(lead.container:GetFrameLevel())
    holder.lookStamp = f.enchantStamp
    AU.ShowEnchants(holder, list, lead.look)
    PF.PlaceEnchants(f)
    -- the buffs make room
    if #list ~= (holder.leadCount or 0) then
        holder.leadCount = #list
        pcall(lead.container.SetAuraGroupLayout, lead.container, lead.key, UF.EnchantLeadLayout(lead.size, #list, lead.index))
        pcall(lead.container.SetAuraGroupEnabled, lead.container, lead.key, #list > 0)
    end
end

-- extra: { entry = the second container's, after = the first container, beside = on its row }
local function ConfigurePosition(f, pos, lanes, extra)
    local entry = extra and extra.entry or f.AuraPos and f.AuraPos[pos]
    if not entry then return end
    entry.lineOwn = (extra and #lanes > 0 and not extra.beside) or nil
    local container = entry.container
    -- groups are reused per lane and look (ns.AuraGroups); the lanes left out turn off
    ns.AuraGroups.Begin(entry)
    if #lanes == 0 then
        DisableDispelSlots(container, entry)
        ns.AuraGroups.Finish(container, entry)
        pcall(container.SetEnabled, container, false)
        container:Hide()
        return
    end

    local st = TS(f)
    local portrait = pos == "PORTRAIT"
    local size = portrait and DispelGrid(f) or PlaceAuraSize(st, pos)
    local max, perRow, line = AuraFit(st, pos, f)
    if portrait then max, perRow = 4, 2 end
    local inside = portrait or pos:find("^INSIDE") ~= nil
    local showTimer = UFAura("auraTimer", "none") ~= "none"
    local font = K.Font(PF.FontKey(f), "auras")
    local unit = f.fuiUnit
    -- Aura Ordering: the buffs and debuffs rows (dispel icons keep Blizzard's)
    local order = TS(f)
    local sortMethod, sortDirection = ns.AuraOrder.Options(order and order.auraSort, order and order.auraReverse, order and order.auraMineFirst)
    local slotted = ConfigureDispelSlots(f, pos, entry, container, lanes, size, perRow, inside)
    for index, lane in ipairs(slotted and {} or lanes) do
      if lane.lead then
        PF.AddEnchantLead(f, pos, container, entry, lane, index, inside)
      else
        local isDebuff, kind = lane.isDebuff, lane.kind
        local sorted = lane.key == "buffs" or lane.key == "debuffs" or lane.key == "purge" or lane.always
        -- each kind at its own size (the portrait grid keeps its cell)
        local size = portrait and size or ns.AuraSize(st, isDebuff, 18)
        local look = kind ~= "dispels" and LaneLook(size, isDebuff, inside, f) or nil
        if look and lane.stealable then look.stealable = true end   -- Highlight Purgeable Buffs (boss tiles)
        if look and f.ctx and f.ctx.hostile then look.noTypeIcon = true end   -- (a boss's debuffs: nothing to dispel)
        local lookSig = ns.AuraGroups.Sig(kind, size, isDebuff, inside, font, showTimer, look)
        local key, err = ns.AuraGroups.Add(container, entry, lane.key, lookSig, lane.filter, {
            maxFrameCount = kind == "dispels" and not portrait and math_min(max, 3) or (lane.fillCount or max),
            candidateFilters = lane.candidates,
            sortMethod = sorted and sortMethod or nil, sortDirection = sorted and sortDirection or nil,
            initializeFrame = function(button)
                if kind == "dispels" then
                    InitDispelIcon(button, size, inside)
                else
                    button.FlareUI_AuraOwner = f   -- (a member who changes sides: ns.AuraLook.DispelSide)
                    K.InitAuraButton(button, size, isDebuff, unit, font, showTimer, look)
                    if inside then PassClicks(button) end
                    NoAuraTooltip(f, button)
                end
            end,
            layout = {
                elementWidth = size, elementHeight = look and look.cellHeight or size,
                elementSpacing = AURA_SPACING, lineSpacing = AURA_SPACING,
                -- (groupSpacing 0: on top of the gap after each icon it would put the icons after two
                -- groups' join a gap over)
                groupSpacing = 0, groupLineSpacing = AURA_SPACING,
                layoutIndex = index,
                -- each kind starts a row of its own
                forceNewLine = index > 1 and not lane.joinPrevious,
            },
        })
        if not key then
            geterrorhandler()(err)
        else
            ns.AuraPolicy.Track(f, container, key, lane)
        end
      end
    end
    ns.AuraGroups.Finish(container, entry)
    PlaceAuraContainer(f, pos, container, size, perRow, line)
    if extra then PF.Extra.Place(f, pos, extra.after, container, extra.beside) end
    -- (FlareUI Style lifts them over the ring's elite art: f.auraLift, UnitFramesRing.lua Ring.Layout)
    container:SetFrameLevel(f:GetFrameLevel() + (f.auraLift or 6))
    -- the portrait's grid: over it and under the ready check (the ring's icons: +11)
    if portrait then container:SetFrameLevel(f:GetFrameLevel() + (f.ringKind and 10 or 7)) end
    pcall(container.SetEnabled, container, true)
    pcall(container.SetEditModePreviewEnabled, container, IsEditing())
    pcall(container.SetUnit, container, f.fuiUnit or "none")   -- (SetTileUnit skips hidden containers)
    container:Show()
    if ns.AuraPolicy and ns.AuraPolicy.Watch then ns.AuraPolicy.Watch(container) end   -- (re-read after a removal: Core.lua AP.Watch)
    pcall(container.UpdateAllAuras, container)
end

-- Rebuilding creates new aura groups, so only when the settings that shape them change (signature)
-- true while a live raid tile has had no unit yet: its aura groups wait (ConfigureAuras)
function PF.AuraWaits(f)
    if f.sample or f.fuiSample or f.auraBuilt or IsEditing() then return false end
    if f.ctx ~= nil then return not f.ctx.hostile and not f.fuiUnit end
    -- a party member whose slot is empty (playing solo: party1-4): built when someone joins (UpdateAll),
    -- in a fight too (building them at login for empty slots was a large part of the login cost)
    return f.fuiUnit ~= nil and f.fuiUnit ~= "player" and not UnitExists(f.fuiUnit)
end

local function Signature(...)
    local parts = {}
    for i = 1, select("#", ...) do parts[i] = tostring((select(i, ...))) end
    return table.concat(parts, "|")
end

local function ConfigureAuras(f)
    if not f.AuraPos then return end
    -- A raid tile (main tanks too) that has never had a unit builds no aura groups: they wait for its first unit,
    -- SetTileUnit. Every group makes 10 buttons at once, unit or not: some 50 empty tiles built ~280
    -- groups at login, most of FlareUI's login freeze. Groups made later work, in a fight too (tested in game).
    -- Once built they stay, so a reshuffle of the raid pays nothing.
    if PF.AuraWaits(f) then f.auraWait = true return end
    f.auraWait = nil
    f.auraBuilt = true
    local st = TS(f)
    if not st then return end
    PF.ConfigureSpots(f)
    -- what each lane shows, and on which rules, comes from ns.AuraPolicy (debuffs first, nearest the
    -- frame); the places and sizes are this module's
    local hostile = f.ctx and f.ctx.hostile or false
    -- Hide Auras' place: no ctx = party; the boss frames' ctx is hostile; else raid (main tanks too)
    local place = not f.ctx and "party" or (hostile and "boss" or "raid")
    local lanes = ns.AuraPolicy.TileLanes(st, { hostile = hostile, dispelPlace = DispelPlace(f, st), editing = IsEditing(), place = place,
        spots = PF.SpotRules(f, st) })
    -- rebuilt only when what shapes the groups changes: the places and sizes, plus the lanes and a
    -- look as computed, so a new aura rule or look setting can't be missed here
    local sig = Signature(st.debuffs, st.buffs, st.dispels, st.auraSize, st.buffSize, st.debuffSize, st.width, st.height, st.powerHeight, st.portrait, st.ringSize, (DispelGrid(f)), f.ringKind, AuraGrid(st),
        ns.AuraGroups.Sig(K.Font(PF.FontKey(f), "auras")), st.castbar, st.castHeight, OnPlate(f), IsEditing(), st.auraSort, st.auraReverse, st.auraMineFirst,
        st.buffAmount, st.debuffAmount, PF.TileAmountDefault(), st.auraOuter, f:GetWidth(), st.buffPerRow, st.debuffPerRow,
        ns.AuraGroups.Sig(lanes), ns.AuraGroups.Sig(LaneLook(10, false, false, f)), f.fuiUnit == "player", PF.SpotSig(f, st))
    if f.auraSignature == sig then return end
    f.auraSignature = sig
    local perPos = {}
    for _, pos in ipairs(AURA_POSITIONS) do perPos[pos] = {} end
    -- (on the plate the bars are too slim for auras: an inside place shows nothing)
    local plate = OnPlate(f)
    for _, lane in ipairs(lanes) do
        local pos = lane.place
        if pos and perPos[pos] and not (plate and IsInsidePlace(pos)) then
            perPos[pos][#perPos[pos] + 1] = lane
            -- Edit Mode: Blizzard's 7 sample buffs / 4 debuffs repeated up to the Amount (UnitFrames.lua)
            if IsEditing() and EDGE_PLACES[pos] and PF.AmountTile(st) and (lane.key == "buffs" or lane.key == "debuffs") then
                ns.UnitFrames.PreviewFillLanes(perPos[pos], lane, PF.TileAmount(st, lane.isDebuff))
            elseif IsEditing() and (lane.key == "buffs" or lane.key == "debuffs") and PF.InsideAmount(st, pos) then
                ns.UnitFrames.PreviewFillLanes(perPos[pos], lane, PF.InsideAmount(st, pos))
            end
        end
    end
    -- a shared place (PF.AuraStack): the nearer kind's lanes first
    local near = PF.AuraStack(st)
    if near and st.buffs == st.debuffs and perPos[st.buffs] then
        local list, first, after = perPos[st.buffs], {}, {}
        local nearDebuff = near == "debuffs"
        for _, lane in ipairs(list) do
            local into = ((lane.isDebuff and true or false) == nearDebuff) and first or after
            into[#into + 1] = lane
        end
        wipe(list)
        for _, lane in ipairs(first) do list[#list + 1] = lane end
        for _, lane in ipairs(after) do list[#list + 1] = lane end
    end
    -- a place that mixes Blizzard's raid rules and plain ones shows the second kind in a container of its own
    local rest, beside = {}, {}
    for _, pos in ipairs(AURA_POSITIONS) do
        if f.AuraPos[pos] and #perPos[pos] > 1 and not IsEditing() then
            perPos[pos], rest[pos], beside[pos] = ns.AuraPolicy.SplitPlace(perPos[pos])
            -- (a place of several lines, or one the other kind of auras is stacked past: a line of its own)
            local max, perRow = AuraFit(st, pos, f)
            if max > perRow or (near and st.buffs ~= st.debuffs and st[near] == pos) then beside[pos] = false end
        end
    end
    PF.LeadEnchants(f, perPos)
    -- the processing policy is per container: set before its groups are built
    local function SetPolicy(rec, placeLanes)
        if not (rec and placeLanes and #placeLanes > 0) then return end
        local policy = ns.AuraPolicy.PlacePolicy(placeLanes)
        if rec.policy ~= policy then
            rec.policy = policy
            ns.AuraPolicy.ApplyPolicy(rec.container, policy)
        end
    end
    for _, pos in ipairs(AURA_POSITIONS) do
        SetPolicy(f.AuraPos[pos], perPos[pos])
        if rest[pos] then SetPolicy(PF.Extra.Entry(f, pos), rest[pos]) end
    end
    ns.AuraPolicy.Begin(f)
    for _, pos in ipairs(AURA_POSITIONS) do
        ConfigurePosition(f, pos, perPos[pos])
        local entry = f.AuraPos[PF.Extra.Key(pos)]
        if entry then
            ConfigurePosition(f, pos, rest[pos] or {}, { entry = entry, after = f.AuraPos[pos].container, beside = beside[pos] })
        end
    end
    PF.PlaceStackedAuras(f)
    PF.UpdateEnchants()
    -- the groups were just given their filters: reach applies on top (enemy tiles: never)
    if not hostile then ns.AuraPolicy.Done(f, f.fuiUnit) end
    -- Buffs / Debuffs per Row: the slider's top follows size and width
    if IsEditing() then ns.RefreshLiveMax() end
end

-- The dispel highlight pulses like the threat glow, but much faster: it asks for action.
-- Blizzard's aura button and every frame inside it have secret aspects (no scripts, so no animation
-- restart on show): one driver of FlareUI's own sets the alpha of the highlight's pieces, ~30 times a
-- second, skipping tiles that are not on screen. frame: a piece; tile: its tile (nil: always).
-- which tiles show is looked up four times a second, once per tile, not for every piece
-- on every beat.
PF.DISPEL_PULSE = { 0.3, 1, 0.2 }   -- low alpha, high alpha, seconds each way
PF.dispelPulsing = setmetatable({}, { __mode = "k" })   -- (weak: an old look's pieces go with their button)
PF.dispelLive = { wait = 0, EVERY = 0.25, seen = {} }   -- [1..n]: the pieces on screen; seen: tile -> shown, while looking
PF.dispelSetAlpha = CreateFrame("Frame").SetAlpha   -- the method, called through pcall (a locked piece can't be indexed safely)
-- a piece Blizzard keeps hidden (no dispellable debuff, or an old look's disabled slot) isn't pulsed,
-- which spares a pcall per piece 30 times a second. Unreadable counts as shown.
PF.dispelVisible = function(piece) return piece:IsVisible() end   -- (one function, not a closure per piece)
function PF.DispelPieceShown(piece)
    local ok, shown = pcall(PF.dispelVisible, piece)
    if ok and canaccessvalue(shown) and not shown then return false end
    return true
end
-- inAura: a piece inside Blizzard's aura button. Where auras are secret (dungeons, raids, battlegrounds) the
-- game locks every such piece, and each refused SetAlpha is costly: forty raid tiles, thirty times a second,
-- took about 14 ms a frame. There they aren't pulsed at all and the highlight shows steady.
PF.dispelInAura = setmetatable({}, { __mode = "k" })
function PF.AurasLocked()
    return C_Secrets and C_Secrets.ShouldAurasBeSecret and C_Secrets.ShouldAurasBeSecret() and true or false
end
function PF.DispelPulse(frame, tile, inAura)
    if not frame then return end
    PF.dispelPulsing[frame] = tile or false
    PF.dispelInAura[frame] = inAura or nil
    PF.dispelLive.wait = 0
    if PF.dispelDriver then return end
    local driver = CreateFrame("Frame")
    PF.dispelDriver = driver
    local wait = 0
    driver:SetScript("OnUpdate", function(_, dt)
        wait = wait + dt
        if wait < 0.033 then return end
        local live = PF.dispelLive
        live.wait = live.wait - wait
        wait = 0
        if live.wait <= 0 then
            live.wait = live.EVERY
            for i = #live, 1, -1 do live[i] = nil end
            wipe(live.seen)
            local locked = PF.AurasLocked()
            for piece, owner in pairs(PF.dispelPulsing) do
                local shown = true
                if locked and PF.dispelInAura[piece] then
                    shown = false
                elseif owner then
                    shown = live.seen[owner]
                    if shown == nil then
                        shown = owner:IsVisible() and true or false
                        live.seen[owner] = shown
                    end
                end
                if shown and PF.DispelPieceShown(piece) then live[#live + 1] = piece end
            end
        end
        if not live[1] then return end
        local low, high, half = PF.DISPEL_PULSE[1], PF.DISPEL_PULSE[2], PF.DISPEL_PULSE[3]
        local t = (GetTime() % (2 * half)) / half   -- 0 to 2: up, then down
        if t > 1 then t = 2 - t end
        local alpha = low + (high - low) * (0.5 - 0.5 * math.cos(math.pi * t))
        -- a piece inside Blizzard's aura button is locked to addon code while the aura in that slot is
        -- secret: skip it that tick (unguarded, it errors hundreds of times a fight)
        local setAlpha = PF.dispelSetAlpha
        for i = 1, #live do pcall(setAlpha, live[i], alpha) end
    end)
end
-- a piece that stops pulsing (reused after a style change): back to full and steady
function PF.DispelSteady(frame)
    if not frame then return end
    PF.dispelPulsing[frame] = nil
    PF.dispelLive.wait = 0
    pcall(PF.dispelSetAlpha, frame, 1)
end

-- The dispel highlight: a slot in its own container, showing the first aura of its filter (never given
-- Edit Mode's sample data)
local function ConfigureDispelHighlight(f)
    -- (a raid tile that never had a unit: made with its first one, as its auras, SetTileUnit; not 40 empty
    -- tiles' highlight buttons at login)
    if PF.AuraWaits(f) then f.dispelWait = true return end
    f.dispelWait = nil
    local st = TS(f)
    PF.DispelHighlight(f, st.dispelHighlight or "mine", OnPlate(f), PF.TileBorder(f, st.border), st.height)
end
-- a tile whose aura rows or dispel highlight waited for a unit, now that it has one
function PF.BuildWaiting(f)
    if f.auraWait then
        local ok, err = pcall(ConfigureAuras, f)
        if not ok then geterrorhandler()(err) end
    end
    if f.dispelWait then
        local ok, err = pcall(ConfigureDispelHighlight, f)
        if not ok then geterrorhandler()(err) end
    end
end

-- The saved choice: where it shows (border, bar), and whose dispels count (mine, all), joined by commas.
-- The border alone is saved as plain "mine" or "all", as before the bar came. Off keeps "all" ("off,all"),
-- so unticking the last place and ticking the other doesn't lose it.
-- Returns border, bar, scope.
function PF.DispelParts(value)
    local has = ns.Conditions.Set(value)
    local scope = has.all and "all" or "mine"
    if has.off then return false, false, scope end
    return has.border or not has.bar, has.bar or false, scope
end
-- the saved choice after a click in the dropdown
function PF.DispelToggled(value, choice)
    local border, bar, scope = PF.DispelParts(value)
    if choice == "off" then border, bar = false, false
    elseif choice == "border" then border = not border
    elseif choice == "bar" then bar = not bar
    else
        scope = choice
        if not (border or bar) then border = true end
    end
    if bar then return (border and "border," or "") .. "bar," .. scope end
    if border then return scope end
    return scope == "all" and "off,all" or "off"
end
-- the Edit Mode row, the same on every frame. get(): the saved value; set(layout, value)
function PF.DispelHighlightSetting(default, get, set)
    return { name = L["Dispel Highlight"], kind = LEM.SettingType.Dropdown, multiple = true, default = default,
        values = { { text = L["Off"], value = "off" }, { text = L["Border"], value = "border" }, { text = L["Health Bar"], value = "bar" },
                   { isDivider = true },
                   { text = L["Dispellable by Me"], value = "mine" }, { text = L["Dispellable by the Group"], value = "all" } },
        desc = L["Colours the frame's border, its health bar or both by the type of a debuff that can be dispelled."],
        get = function()
            local border, bar, scope = PF.DispelParts(get() or default)
            if not (border or bar) then return { "off" } end
            local on = {}
            if border then on[1] = "border" end
            if bar then on[#on + 1] = "bar" end
            on[#on + 1] = scope
            return on
        end,
        set = function(layoutName, value, fromReset)
            set(layoutName, fromReset and value or PF.DispelToggled(get() or default, value))
        end }
end

-- how Blizzard shows a piece: only for a dispellable debuff, in FlareUI's colour for its type (a type
-- without one keeps Blizzard's)
function PF.DispelTextureOptions()
    if not PF.dispelColorMap then
        PF.dispelColorMap = {}
        for kind, c in pairs(DISPEL_RGB) do PF.dispelColorMap[kind] = CreateColor(c[1], c[2], c[3], 1) end
    end
    return { style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset, showWhenHarmful = true, showWhenHelpful = false,
             customDispelColorMap = PF.dispelColorMap }
end

-- The filled part of the health bar in the debuff type's colour: over the fill, under the incoming heals,
-- rims and texts. Flat white, as the bar textures are grey and would dull the colour. It doesn't pulse: a
-- whole raid of flashing bars is hard to read. parent: the highlight's button, or Edit Mode's sample.
function PF.DispelBar(f, parent)
    local holder = parent.FlareUI_DispelBar
    if not holder then
        holder = CreateFrame("Frame", nil, parent)
        holder.Tex = holder:CreateTexture(nil, "ARTWORK")
        holder.Tex:SetTexture("Interface\\Buttons\\WHITE8X8")
        -- (the round hole the ring styles cut in the bars)
        if ns.UFRing and ns.UFRing.SabHole then holder.Tex:AddMaskTexture(ns.UFRing.SabHole(f)) end
        parent.FlareUI_DispelBar = holder
    end
    holder:SetAllPoints(f.Health)
    holder:SetFrameLevel(f.Health:GetFrameLevel() + 2)   -- (+1: Smooth Animated Bars, ns.SAB.LEVEL)
    holder.Tex:ClearAllPoints()
    holder.Tex:SetAllPoints(f.Health:GetStatusBarTexture())
    holder:Show()
    return holder.Tex
end

-- setting: the saved choice (PF.DispelParts); plate: the frame sits on Forever Style's plate; border: the frame's
-- border name; height: the frame's height (the copy's edge shrinks under 22)
-- The highlight on a target or focus you can't help (an enemy, a mind-controlled friend): off. Its filters
-- (RAID: what you can dispel) also match an enemy's magic debuffs, so an enemy would light up.
-- The slot goes off as a whole: a button holding an aura can't be touched in a fight.
function PF.DispelHighlightSide(f, enemy)
    local hlEntry = f and f.AuraHighlight
    if not hlEntry then return end
    enemy = enemy and true or false
    if hlEntry.enemy == enemy then return end
    hlEntry.enemy = enemy
    local key = hlEntry.current
    if key then pcall(hlEntry.container.SetAuraSlotEnabled, hlEntry.container, key, not enemy) end
end

function PF.DispelHighlight(f, setting, plate, border, height)
    local hlEntry = f.AuraHighlight
    if not hlEntry then return end
    -- (border and short heights: the highlight copies the backdrop once, and its edge shrinks under 22)
    -- (and the ring: its portrait border joins the highlight)
    local ringed = f.ringKind and f.RingFrame and f.RingFrame.hasArt and true or false
    local sig = Signature(setting, plate, border, (height and height < 22 and height or 22), ringed)
    if hlEntry.signature == sig then return end
    hlEntry.signature = sig
    local hlContainer = hlEntry.container
    -- slots can't be removed and their button is styled once: one slot per look, reused when that
    -- look comes back; the filter (mine / all) changes in place
    for _, key in pairs(hlEntry.keys) do pcall(hlContainer.SetAuraSlotEnabled, hlContainer, key, false) end
    hlEntry.current = nil
    local onBorder, onBar, scope = PF.DispelParts(setting or "mine")
    local styles = Enum.CustomAuraButtonDispelTypeTextureStyle
    local lookSig = Signature(plate, border, (height and height < 22 and height or 22), ringed, onBorder, onBar)
    if (onBorder or onBar) and styles then
        local options = PF.DispelTextureOptions()
        local filter = scope == "all" and "HARMFUL|RAID_PLAYER_DISPELLABLE" or "HARMFUL|RAID"
        local reused = hlEntry.keys[lookSig]
        if reused then
            pcall(hlContainer.SetAuraSlotFilterString, hlContainer, reused, filter)
            pcall(hlContainer.SetAuraSlotEnabled, hlContainer, reused, not hlEntry.enemy)
            hlEntry.current = reused
        end
        hlEntry.generation = hlEntry.generation + 1
        local key = "dispelhl" .. hlEntry.generation
        -- the portrait's ring border too, in the debuff type's colour (ring styles)
        local function AddPortraitDispel(button)
            local tint = ns.UFRing and ns.UFRing.DispelTint and ns.UFRing.DispelTint(f, button)
            if not tint then return end
            tint:Hide()   -- until Blizzard shows it for a dispellable debuff
            pcall(button.AddDispelTypeTexture, button, tint, options)
            PF.DispelPulse(button.FlareUI_RingDispel, f, true)
        end
        local ok = not reused and pcall(hlContainer.AddAuraSlot, hlContainer, key, filter, {
            -- a copy of the frame's border just over it: Blizzard shows and tints its pieces for a
            -- dispellable debuff (the type may be secret)
            initializeFrame = function(button)
                button:ClearAllPoints()
                if button.EnableMouse then pcall(button.EnableMouse, button, false) end
                pcall(button.ClearDispelTypeTextures, button)
                if onBar then
                    local fill = PF.DispelBar(f, button)
                    fill:Hide()   -- until Blizzard shows it for a dispellable debuff
                    pcall(button.AddDispelTypeTexture, button, fill, options)
                end
                if not onBorder then
                    button:SetAllPoints(f.Health)
                    return
                end
                -- Forever Style's plate: the name box's glow, in the debuff type's colour
                local strip = plate and f.PlateFrame and f.PlateFrame.Strip
                if strip then
                    button:SetAllPoints(strip)
                    button:SetFrameLevel(f.PlateFrame:GetFrameLevel() + 2)
                    -- (on a frame of FlareUI's own, for the pulse)
                    local glow = button.FlareUI_HighlightStrip
                    if not glow then
                        local stripHolder = CreateFrame("Frame", nil, button)
                        stripHolder:SetAllPoints(button)
                        glow = stripHolder:CreateTexture(nil, "OVERLAY")
                        glow:SetAllPoints(stripHolder)
                        button.FlareUI_HighlightStrip = glow
                        button.FlareUI_StripHolder = stripHolder
                    end
                    button.FlareUI_StripHolder:Show()
                    pcall(glow.SetAtlas, glow, ns.UFRing.STRIP_ATLAS, false)
                    if button.FlareUI_HighlightBorder then button.FlareUI_HighlightBorder:Hide() end
                    glow:Hide()   -- until Blizzard shows it for a dispellable debuff
                    pcall(button.AddDispelTypeTexture, button, glow, options)
                    -- the plate's bronze border lights up in the same colour
                    local lit = ns.UFRing.DispelPlate and ns.UFRing.DispelPlate(f, button.FlareUI_StripHolder)
                    for _, tex in ipairs(lit or {}) do
                        tex:Hide()   -- until Blizzard shows it for a dispellable debuff
                        pcall(button.AddDispelTypeTexture, button, tex, options)
                    end
                    AddPortraitDispel(button)
                    -- the name box glow and the lit border pulse with the portrait ring
                    PF.DispelPulse(button.FlareUI_StripHolder, f, true)
                    return
                end
                if button.FlareUI_StripHolder then button.FlareUI_StripHolder:Hide() end
                button:SetAllPoints(f.Border)
                button:SetFrameLevel(f.Border:GetFrameLevel() + 1)
                local ring = button.FlareUI_HighlightBorder
                if not ring then
                    ring = CreateFrame("Frame", nil, button, "BackdropTemplate")
                    ring:SetAllPoints(button)
                    button.FlareUI_HighlightBorder = ring
                end
                ring:SetBackdrop(PF.EdgeBackdrop(f))
                for _, region in ipairs({ ring:GetRegions() }) do
                    if region:IsObjectType("Texture") then
                        region:Hide()   -- until Blizzard shows it for a dispellable debuff
                        pcall(button.AddDispelTypeTexture, button, region, options)
                    end
                end
                AddPortraitDispel(button)
                PF.DispelPulse(ring, f, true)
            end,
        })
        if ok then
            hlEntry.keys[lookSig] = key
            hlEntry.current = key
            if hlEntry.enemy then pcall(hlContainer.SetAuraSlotEnabled, hlContainer, key, false) end
        end
    end
    hlContainer:Show()
    pcall(hlContainer.SetEditModePreviewEnabled, hlContainer, false)
    pcall(hlContainer.UpdateAllAuras, hlContainer)
end

local function SetAuraPreview(enabled)
    for i = 0, MAX_MEMBERS do
        local f = members[i]
        if f then
            if f.AuraPos then
                for _, entry in pairs(f.AuraPos) do pcall(entry.container.SetEditModePreviewEnabled, entry.container, enabled) end
            end
        end
    end
end

--------------------------------------------------
-- 6. LAYOUT
--------------------------------------------------
local function PortraitSpace(f)
    local st = TS(f)
    -- (the ring's portrait stands beside the bars, over the frame's end)
    if RaidTile(f) or f.ringKind or not st or (st.portrait or "none") == "none" then return 0 end
    return (st.height or 46) - 2 * K.INSET
end

LayoutBars = function(f)
    local st = TS(f)
    if not st then return end
    -- FlareUI Style: the values start at the ring (UnitFrames.lua UF.SetBarStart)
    local tall = st.powerHeight or 0
    local shows = f.powerShown
    if shows == nil then shows = WantsPower(f) end
    K.SetBarStarts(f, (Sides(f)), Mirrored(f, true) and "RIGHT" or "LEFT", st.width or 200, st.height or 46, tall, shows and tall > 0)
    if OnPlate(f) then
        -- the bars in the plate's slots, the ring beside it (UnitFramesRing.lua); the plate's Power
        -- Height shows or hides the power bar
        local mirrored = Mirrored(f, true)
        f.Health:SetReverseFill(mirrored)
        f.Power:SetReverseFill(mirrored)
        f.Separator:Hide()
        if f.PortraitDivider then f.PortraitDivider:Hide() end
        ns.UFRing.LayoutPlate(f)
        f.PowerText:SetShown((PF.SlotOn(f) or TilePowerMode(f, st) ~= "none") and ns.UFRing.PlatePowerText(f))
        return
    end
    local PADDING = K.INSET
    local health, power = f.Health, f.Power
    local space = PortraitSpace(f)
    local left = PADDING + space
    local powerHeight = st.powerHeight or 0
    local showPower = f.powerShown ~= false and powerHeight > 0
    if f.powerShown == nil then showPower = WantsPower(f) end

    -- near: the portrait's side (left, or right on a mirrored tile)
    local near, far, sx = Sides(f)
    health:ClearAllPoints()
    power:ClearAllPoints()
    health:SetPoint("TOP" .. near, f, "TOP" .. near, sx * left, -PADDING)
    health:SetReverseFill(Mirrored(f, true))
    power:SetReverseFill(Mirrored(f, true))

    local portrait, divider = f.Portrait, f.PortraitDivider
    -- the ring places its own portrait
    if not f.ringKind then portrait:ClearAllPoints() end
    divider:ClearAllPoints()
    if space > 0 then
        portrait:SetSize(space, space)
        portrait:SetPoint("TOP" .. near, f, "TOP" .. near, sx * PADDING, -PADDING)
        divider:SetPoint("TOP", portrait, "TOP" .. far, 0, 0)
        divider:SetPoint("BOTTOM", portrait, "BOTTOM" .. far, 0, 0)
        divider:SetWidth(K.SEPARATOR_HEIGHT)
        divider:Show()
    else
        divider:Hide()
        if not f.ringKind then portrait:Hide() end
    end

    if showPower then
        power:Show()
        power:SetPoint("BOTTOM" .. near, f, "BOTTOM" .. near, sx * left, PADDING)
        power:SetPoint("BOTTOM" .. far, f, "BOTTOM" .. far, -sx * PADDING, PADDING)
        power:SetHeight(powerHeight)
        health:SetPoint("BOTTOM" .. far, power, "TOP" .. far, 0, 0)
        f.Separator:ClearAllPoints()
        f.Separator:SetPoint("TOPLEFT", power, "TOPLEFT", 0, K.SEPARATOR_HEIGHT / 2)
        f.Separator:SetPoint("TOPRIGHT", power, "TOPRIGHT", 0, K.SEPARATOR_HEIGHT / 2)
        f.Separator:SetHeight(K.SEPARATOR_HEIGHT)
        f.Separator:Show()
    else
        power:Hide()
        f.Separator:Hide()
        health:SetPoint("BOTTOM" .. far, f, "BOTTOM" .. far, -sx * PADDING, PADDING)
    end
    -- (a raid tile with a slim bar shows it at the health bar's foot: LayoutTexts)
    if PF.SlotOn(f) then f.PowerText:SetShown(showPower) else
    f.PowerText:SetShown(TilePowerMode(f, st) ~= "none" and showPower and (powerHeight >= 10 or RaidTile(f))) end
end

local function LayoutHealClip(f)
    if not f.HealClip then return end
    local st = TS(f)
    local health, clip, heal, absorb = f.Health, f.HealClip, f.HealBar, f.AbsorbBar
    local fill = health:GetStatusBarTexture()
    local width = (st.width or 200) - 2 * K.INSET - PortraitSpace(f) - (health.fuiStart or 0)
    -- Forever Style's plate: the bar's real length (UnitFramesRing PlaceBar), as the unit frames use
    local inset = health.FlareUI_PlateInset
    if inset then width = inset.length end
    clip:ClearAllPoints()
    heal:ClearAllPoints()
    absorb:ClearAllPoints()
    -- near: where the health fill starts (the right on a mirrored fill)
    local mirror = Mirrored(f, true)
    local near, far = mirror and "RIGHT" or "LEFT", mirror and "LEFT" or "RIGHT"
    heal:SetWidth(width)
    absorb:SetWidth(width)
    heal:SetReverseFill(mirror)
    -- shields follow the health and the incoming heals, as Blizzard's frames draw them (UnitFrames.lua)
    absorb:SetReverseFill(mirror)
    -- incoming heals in the tile's own bar texture (never the mirrored file: UnitFrames.lua LayoutIndicators)
    heal:SetStatusBarTexture(K.GetBarTexture(inset and "FlareUI Dark" or st.texture))
    clip:SetPoint("TOP" .. near, fill, "TOP" .. far, 0, 0)
    clip:SetPoint("BOTTOM" .. far, health, "BOTTOM" .. far, 0, 0)
    heal:SetPoint("TOP" .. near, clip, "TOP" .. near, 0, 0)
    heal:SetPoint("BOTTOM" .. near, clip, "BOTTOM" .. near, 0, 0)
    local healFill = heal:GetStatusBarTexture()
    absorb:SetPoint("TOP" .. near, healFill, "TOP" .. far, 0, 0)
    absorb:SetPoint("BOTTOM" .. near, healFill, "BOTTOM" .. far, 0, 0)
    K.PlaceShieldGlow(f.ShieldGlow, health, mirror)
    local base = clip:GetFrameLevel()
    heal:SetFrameLevel(base + 1)
    absorb:SetFrameLevel(base + 2)
    local absorbTex = st.absorbTexture
    if absorbTex == nil then absorbTex = K.ABSORB_TEXTURE end
    if absorbTex == "" then absorbTex = st.texture end
    absorb:SetStatusBarTexture(K.GetBarTexture(absorbTex))
    absorb:SetStatusBarColor(K.ABSORB_COLOR[1], K.ABSORB_COLOR[2], K.ABSORB_COLOR[3], K.ABSORB_COLOR[4])
    heal:SetStatusBarColor(K.HEAL_COLOR[1], K.HEAL_COLOR[2], K.HEAL_COLOR[3], K.HEAL_COLOR[4])   -- (the Colour Palette may have changed it)
    -- the shield with no room after the health, over it (UnitFrames.lua UF.CreateOverAbsorb)
    K.PlaceOverAbsorb(f.OverAbsorb, health, width, mirror, K.GetBarTexture(absorbTex))
    PF.LayoutOverheal(f, st, health, width, mirror)
end

local function CastStyle(st, f)
    local castTexture = st.castTexture
    if castTexture == nil or castTexture == "" then castTexture = st.texture end
    local castBorder = st.castBorderTexture
    if castBorder == nil or castBorder == "" then castBorder = st.border end
    return {
        height = st.castHeight or 14,
        icon = st.castIcon ~= false, timer = st.castTimer ~= false, name = true,
        texture = castTexture, border = true, borderTexture = PF.TileBorder(f, castBorder),
        -- the cast bar's own Background, as on the unit frames; unset, the frame's
        bgOpacity = st.castBgOpacity or st.bgOpacity,
        glow = ns.CastGlowOn(st.castGlow),   -- Edge Glow (Core.lua ns.CastGlowOn)
        center = st.castCenter,              -- Centre Spell Name
        kick = ns.UnitFrames.KickParts and ns.UnitFrames.KickParts(st),   -- Kick Ready (boss frames, flag carriers)
    }
end

local function LayoutTexts(f)
    local st, raid = TS(f), RaidTile(f)
    local key = PF.FontKey(f)
    -- FlareUI Style: the level is in the ring's disc (UnitFramesRing.lua lays it out)
    local levelOnRing = f.ringKind ~= nil
    K.ApplyFont(f.Name, K.Font(key, "names"))
    -- the level at the name's size (UnitFrames.lua UF.LevelFont)
    if not levelOnRing then K.ApplyFont(f.Level, K.LevelFont(key)) end
    K.ApplyFont(f.HealthText, K.Font(key, "health"))
    K.ApplyFont(f.PowerText, K.Font(key, "power"))
    local health, power = f.Health, f.Power
    local T = K.TEXT_INSET
    f.Name:ClearAllPoints()
    -- Show Name: off hides it on the raid tiles (raid frames, party Raid Style); Forever Style's name box
    -- always shows it
    f.Name:SetShown(not raid and OnPlate(f) or st.showName ~= false)
    if not levelOnRing then f.Level:ClearAllPoints() end
    f.HealthText:ClearAllPoints()
    f.PowerText:ClearAllPoints()
    if raid then
        f.Level:Hide()
        f.Name:SetJustifyH("LEFT")
        f.Name:SetPoint("TOPLEFT", health, "TOPLEFT", T, -3)
        f.Name:SetPoint("RIGHT", health, "RIGHT", -T, 0)
        f.HealthText:SetJustifyH("CENTER")
        f.HealthText:SetPoint("CENTER", health, "CENTER", 0, -4)
        -- Power Text: in the power bar when it has the room, else at the health bar's foot
        f.PowerText:SetJustifyH("CENTER")
        if (st.powerHeight or 0) >= 10 then
            f.PowerText:SetPoint("CENTER", power, "CENTER", 0, 0)
        else
            f.PowerText:SetPoint("BOTTOM", health, "BOTTOM", 0, 2)
        end
    else
        -- level and name from the near side, the numbers on the far side (swapped when mirrored)
        local near, far, sx = Sides(f)
        -- FlareUI Style: the texts start past the ring's portrait
        local pad = f.ringKind and ns.UFRing.TextPad(f) or 0
        f.Name:SetJustifyH(near)
        f.HealthText:SetJustifyH(far)
        if not levelOnRing then
            f.Level:Show()
            f.Level:SetJustifyH(near)
            f.Level:SetPoint(near, health, near, sx * (T + pad), 0)
        end
        if st.showLevel and not levelOnRing then
            f.Name:SetPoint(near, f.Level, far, sx * 3, 0)
        else
            f.Name:SetPoint(near, health, near, sx * (T + pad), 0)
        end
        f.HealthText:SetPoint(far, health, far, -sx * T, 0)
        f.Name:SetPoint(far, f.HealthText, near, -sx * 4, 0)
        f.PowerText:SetJustifyH(far)
        f.PowerText:SetPoint(far, power, far, -sx * T, 0)
    end
    -- Forever Style's plate: the name centred in the name box, the numbers centred in their bars
    local nameBox = OnPlate(f) and ns.UFRing.NameBox(f)
    if nameBox then
        f.Name:ClearAllPoints()
        f.Name:SetPoint("LEFT", nameBox, "LEFT", T, 0)
        f.Name:SetPoint("RIGHT", nameBox, "RIGHT", -T, 0)
        f.Name:SetJustifyH("CENTER")
        f.HealthText:ClearAllPoints()
        f.HealthText:SetPoint("CENTER", health, "CENTER", 0, 0)
        f.HealthText:SetJustifyH("CENTER")
        f.PowerText:ClearAllPoints()
        f.PowerText:SetPoint("CENTER", power, "CENTER", 0, 0)
        f.PowerText:SetJustifyH("CENTER")
    end
    if PF.SlotOn(f) then PF.LayoutSlotTexts(f) end
    -- Values on Mouseover: the old texts, and the slots' on slot tiles
    local list = { f.HealthText, f.PowerText }
    if PF.SlotOn(f) then
        for _, bar in ipairs({ "health", "power" }) do
            for _, fs in pairs(PF.TileSlotTexts(f, bar)) do list[#list + 1] = fs end
        end
    end
    K.ValuesOnHover(f, st and st.valuesOnHover, list)
    PF.LayoutThreatText(f)   -- (boss frames: after the value it follows)
end

-- BAR TEXT on tiles (ctx.barText: the flag carriers): the unit frames' Left / Middle / Right slots
-- (BarText.lua) with their defaults in every style, so these frames read as the unit frames do.
-- ctx.TextDb(): the stored table (BT.Slots converts an old Health / Power Text choice into it once).
-- The Right slot is the old HealthText / PowerText; Left and Middle are made here.
PF.SLOT_RIGHT = { health = "HealthText", power = "PowerText" }
-- (the party's Classic tiles too, with no ctx; and its Raid Style, whose name stays
-- on top of the tile)
-- the table holding a tile's Name Above Frames pick: its Bar Text's
function PF.NameAboveDb(f) return f.ctx and f.ctx.TextDb and f.ctx.TextDb() or TS(f) end
function PF.SlotOn(f)
    if not (f and ns.BarText) then return false end
    if f.ctx then return f.ctx.barText and true or false end
    return f.index ~= nil   -- (the party's own tiles: live and samples)
end
-- RAID FRAMES: the same picker with the
-- Centre slot only (BarText.lua style "tile"); the old Health / Power Text choice converts once. The
-- tile's own HealthText / PowerText show it, where they always sat.
PF.MID_DESC = L["What the middle of the bar shows. Several numbers show together, split by /."]
function PF.MidOn(f)
    return ns.BarText ~= nil and RaidTile(f) and not PF.SlotOn(f)
end
-- the table a tile's Bar Text is kept in: the raid frames' db (ctx.TextDb), else the party style's
function PF.MidDb(f)
    if f.ctx then return f.ctx.TextDb and f.ctx.TextDb() or nil end
    return (S())
end
-- the Centre slot's picks, read again after any pick (BarText.lua BT.stamp)
function PF.MidSet(f, bar)
    local BT = ns.BarText
    f.btMid = f.btMid or {}
    local cached = f.btMid[bar]
    if not cached or cached.stamp ~= BT.stamp or cached.db ~= PF.MidDb(f) then
        local db = PF.MidDb(f)
        cached = { stamp = BT.stamp, db = db,
                   set = BT.Slots(db, bar, "tile", nil, nil, f.ctx and "raid" or "party").middle }
        f.btMid[bar] = cached
    end
    return cached.set
end
PF.midSlots = { left = {}, right = {} }   -- (reused: { middle = set } for the source readers)
function PF.FillMid(f, bar, unit, powerType)
    local set = PF.MidSet(f, bar)
    PF.midSlots.middle = set
    local src = bar == "health" and ns.UnitFrames.HealthSource(unit, PF.midSlots)
        or ns.UnitFrames.PowerSource(unit, powerType, PF.midSlots)
    ns.BarText.Fill(bar == "health" and f.HealthText or f.PowerText, set, src)
end

function PF.SlotStyle(f)
    return OnPlate(f) and "plate" or RaidTile(f) and "partytile" or "plain"
end
function PF.TileSlots(f, bar)
    f.btSlots = f.btSlots or {}
    if not f.btSlots[bar] then
        local db = f.ctx and f.ctx.TextDb() or TS(f)
        f.btSlots[bar] = ns.BarText.Slots(db, bar, PF.SlotStyle(f), nil, nil, f.ctx and f.ctx.textUnit or "party")
    end
    return f.btSlots[bar]
end
function PF.TileSlotTexts(f, bar)
    f.btTexts = f.btTexts or {}
    local t = f.btTexts[bar]
    if not t then
        t = { left = f.Overlay:CreateFontString(nil, "OVERLAY"), middle = f.Overlay:CreateFontString(nil, "OVERLAY"),
              right = f[PF.SLOT_RIGHT[bar]] }
        t.left:SetWordWrap(false)
        t.middle:SetWordWrap(false)
        f.btTexts[bar] = t
    end
    return t
end
function PF.LayoutSlotTexts(f)
    local BT = ns.BarText
    local st = TS(f)
    f.btSlots = nil
    local plate, raid = OnPlate(f), RaidTile(f)
    local key = PF.FontKey(f)
    local near, far = Sides(f)
    -- off the plate Left is the name side (it follows Mirror), on the plate the bar's own end
    local side = plate and { left = "LEFT", middle = "CENTER", right = "RIGHT" } or { left = near, middle = "CENTER", right = far }
    local pad = (f.ringKind and not plate) and ns.UFRing.TextPad(f) or 0
    local T = K.TEXT_INSET
    local function Inset(at)
        local inset = T + ((not plate and at == near) and pad or 0)
        return (at == "LEFT" and inset) or (at == "RIGHT" and -inset) or 0
    end
    -- the health bar's name slot (off the plate and Raid Style: the first slot holding a name pick)
    local nameSlot, pick
    if not (plate or raid) then
        local healthSlots = PF.TileSlots(f, "health")
        for _, slot in ipairs(BT.SLOTS) do
            pick = BT.NameOf(healthSlots[slot])
            if pick then nameSlot = slot break end
        end
    end
    local nameY, numberY
    for _, bar in ipairs({ "health", "power" }) do
        local texts, barFrame = PF.TileSlotTexts(f, bar), bar == "health" and f.Health or f.Power
        local font = K.Font(key, bar)
        for _, slot in ipairs(BT.SLOTS) do
            if slot ~= "right" then K.ApplyFont(texts[slot], font) end
        end
        -- Two-Line Text: the name on a top line, the numbers under it (BarText.lua BT.TwoLines)
        if bar == "health" then
            local db = f.ctx and f.ctx.TextDb and f.ctx.TextDb() or st
            nameY, numberY = BT.TwoLines(db and db.twoLineText, barFrame, f.Name, PF.TileSlots(f, "health"), texts, nameSlot)
            -- on one line, numbers sharing the name's slot move off it
            if not nameY then BT.Unshare(PF.TileSlots(f, "health"), nameSlot) end
        end
        for _, slot in ipairs(BT.SLOTS) do
            local fs, at = texts[slot], side[slot]
            local y = bar == "health" and numberY or nil
            -- (a heal spot at this end of the plate's bar: the text starts beside it)
            local room = plate and bar == "health" and at ~= "CENTER" and PF.Spots.Taken(f, st, at == "LEFT" and 1 or 2) or 0
            fs:ClearAllPoints()
            fs:SetJustifyH(at)
            if raid and bar == "power" and (st.powerHeight or 0) < 10 then
                -- a slim power bar: at the health bar's foot
                local foot = at == "CENTER" and "BOTTOM" or "BOTTOM" .. at
                fs:SetPoint(foot, f.Health, foot, Inset(at), 2)
            else
                -- (Raid Style: the health texts a little under the middle, clear of the name on top)
                fs:SetPoint(at, barFrame, at, Inset(at) + (at == "RIGHT" and -room or room), y or (raid and bar == "health" and -4) or 0)
            end
            if bar == "power" then fs:SetShown(f.powerShown and true or false) else fs:Show() end
        end
    end
    -- the name: the plate keeps its name box (LayoutTexts); off it, in the slot holding a name pick,
    -- stopping short of the text across the bar
    f.btFullName = true
    -- (Forever Style's name box: always the full name, no option)
    if plate or raid then return end   -- (Raid Style: on top of the tile, as LayoutTexts placed it)
    local slots, texts = PF.TileSlots(f, "health"), PF.TileSlotTexts(f, "health")
    nameY = nameY or 0
    f.btFullName = BT.FullOf(pick or "fullname")
    local levelOnRing = f.ringKind ~= nil
    f.Name:SetShown(nameSlot and true or false)   -- (off the plate the slot alone decides)
    if not levelOnRing then f.Level:SetShown((nameSlot and st.showLevel) and true or false) end
    if not nameSlot then return end
    local at = side[nameSlot]
    f.Name:ClearAllPoints()
    if at == "CENTER" then
        f.Name:SetJustifyH("CENTER")
        f.Name:SetPoint("CENTER", f.Health, "CENTER", 0, nameY)
        return
    end
    local dir = at == "RIGHT" and -1 or 1
    local other = at == "RIGHT" and "LEFT" or "RIGHT"
    f.Name:SetJustifyH(at)
    if st.showLevel and not levelOnRing then
        f.Level:ClearAllPoints()
        f.Level:SetJustifyH(at)
        f.Level:SetPoint(at, f.Health, at, Inset(at), nameY)
        f.Name:SetPoint(at, f.Level, other, dir * 3, 0)
    else
        f.Name:SetPoint(at, f.Health, at, Inset(at), nameY)
    end
    -- (on two lines the name has the whole top line)
    if nameY ~= 0 then
        f.Name:SetPoint(other, f.Health, other, -dir * T, nameY)
        return
    end
    -- the next text across the bar: numbers in the middle first, as the unit frames' (UF.PlaceSlots)
    local across = (BT.HasNumbers(slots.middle) and texts.middle) or texts[nameSlot == "left" and "right" or "left"]
    f.Name:SetPoint(other, across, at, -dir * 4, 0)
end
-- the numbers, or Dead / Offline / Ghost in the slot that has them
function PF.FillHealthSlots(f, unit)
    local texts, slots = PF.TileSlotTexts(f, "health"), PF.TileSlots(f, "health")
    local status
    if not UnitIsConnected(unit) then status = K.OFFLINE_TEXT
    elseif K.IsDead(unit) then status = UnitIsGhost(unit) and K.GHOST_TEXT or K.DEAD_TEXT end
    ns.BarText.FillAll(texts, slots, (not status) and ns.UnitFrames.HealthSource(unit, slots) or nil, status,
        RaidTile(f) and "middle" or nil)
end
function PF.FillPowerSlots(f, unit, powerType)
    local texts, slots = PF.TileSlotTexts(f, "power"), PF.TileSlots(f, "power")
    local live = UnitIsConnected(unit) and not K.IsDead(unit)
    ns.BarText.FillAll(texts, slots, live and ns.UnitFrames.PowerSource(unit, powerType, slots) or nil)
end

-- Hide Player Frame in a Party hides the pet frame, and its happiness face
-- with it: the face moves to your pet's own party pet frame (Pets on), where the pet frame puts it
-- (Happiness Position: beside the frame, or mid health bar). Never on a party member's frame. Blizzard's
-- indicator, as on the pet frame; it hides itself without a pet that has a mood. Edit Mode shows the
-- happy face while your sample pet frame shows. f: any party tile (its pet frame is the one used).
function PF.LayoutPetHappiness(f)
    if not f or f.ctx or f.index ~= 0 then return end
    local p = pets[0]
    -- a face left on your party tile itself: the pet frame holds it
    if f.PetHappiness then
        f.PetHappiness:UnregisterAllEvents()
        f.PetHappiness:Hide()
    end
    if not p then return end
    local party = GetPartyDb()
    local UFM = ns.UnitFrames
    local want = party and party.showPlayer and party.hidePlayerInParty and party.pets
        and UFM and UFM.PetHappinessShown and UFM.PetHappinessShown()
    local face = p.PetHappiness
    if not want then
        if face then
            face:UnregisterAllEvents()
            face:Hide()
        end
        return
    end
    if not face then
        face = CreateFrame("Frame", nil, p, "PetFrameHappinessTemplate")
        face:SetFrameLevel(p:GetFrameLevel() + 6)
        pcall(face.SetPropagateMouseClicks, face, true)
        p.PetHappiness = face
    end
    -- as beside the pet frame (UnitFrames.lua HAPPINESS_PLATE_SIZE, HAPPINESS_GAP); mid bar no taller
    -- than the small pet frame
    local gap = 4
    local place = UFM.PetHappinessPlace and UFM.PetHappinessPlace() or "RIGHT"
    local height = p.Body:GetHeight() or 0
    local size = place == "CENTER" and math_max(12, math_min(20, height + 4))
        or math_max(20, p.Health:GetHeight() or 0)   -- beside it: as tall as the health bar
    face:ClearAllPoints()
    face:SetSize(size, size)
    if place == "LEFT" then
        face:SetPoint("RIGHT", p.Body, "LEFT", -gap, 0)
    elseif place == "CENTER" then
        face:SetPoint("CENTER", p.Health, "CENTER", 0, 0)
    else
        face:SetPoint("LEFT", p.Body, "RIGHT", gap, 0)
    end
    face:RegisterEvent("UNIT_HAPPINESS")
    face:RegisterEvent("UNIT_PET")
    face:UpdateHappiness()
    if IsEditing() and not face:IsShown() then
        face.Texture:SetAtlas("UI-PetHappiness")
        face:Show()
    end
end

local function LayoutIcons(f)
    PF.LayoutPetHappiness(f)
    local st, raid = TS(f), RaidTile(f)
    local health = f.Health
    local wantsPower = f.powerShown
    if wantsPower == nil then wantsPower = WantsPower(f) end
    local healthHeight = (st.height or 46) - 2 * K.INSET - (wantsPower and (st.powerHeight or 0) or 0)
    local mid = math_max(12, math_min(24, healthHeight * 0.6))
    if raid then
        PlaceIcon(f, "role", f.RoleIcon, 12, 12, "TOPLEFT", health, "TOPLEFT", 2, -2)
        -- the name moves over for the role icon
        f.Name:ClearAllPoints()
        f.Name:SetPoint("LEFT", f.RoleIcon, "RIGHT", 2, 0)
        f.Name:SetPoint("RIGHT", health, "RIGHT", -K.TEXT_INSET, 0)
        -- Show Level: the level just before the name
        if st.showLevel then
            f.Level:Show()
            f.Level:ClearAllPoints()
            f.Level:SetJustifyH("LEFT")
            f.Level:SetPoint("LEFT", f.RoleIcon, "RIGHT", 2, 0)
            f.Name:ClearAllPoints()
            f.Name:SetPoint("LEFT", f.Level, "RIGHT", 3, 0)
            f.Name:SetPoint("RIGHT", health, "RIGHT", -K.TEXT_INSET, 0)
        end
        PlaceIcon(f, "leader", f.LeaderIcon, 14, 14, "CENTER", f, "TOPLEFT", 8, -2)
        PlaceIcon(f, "raidIcon", f.RaidIcon, 14, 14, "CENTER", f, "TOP", 0, -3)
        if f.PvPIcon then PlaceIcon(f, "pvp", f.PvPIcon, 16, 16, "CENTER", f, "TOPRIGHT", -8, -2) end
    else
        -- leader where the player frame has it, role in the bottom-left corner
        PlaceIcon(f, "leader", f.LeaderIcon, 20, 20, "CENTER", f, "TOPLEFT", 16, -2)
        if f.ctx and f.ctx.factionIcon then
            -- the flag carriers' faction crest: the frame's height, centred on its
            -- right edge and a little past it (as on the ring styles' ring)
            local size = st.height or 40
            PlaceIcon(f, "role", f.RoleIcon, size, size, "CENTER", f, "RIGHT", size * 0.2, 0)
        else
            -- the bottom-left corner
            PlaceIcon(f, "role", f.RoleIcon, 24, 24, "CENTER", f, "BOTTOMLEFT", 4, 2)
        end
        PlaceIcon(f, "raidIcon", f.RaidIcon, 16, 16, "CENTER", f, "TOP", 0, -2)
        if f.PvPIcon then PlaceIcon(f, "pvp", f.PvPIcon, 24, 24, "CENTER", f, "BOTTOMRIGHT", -4, 2) end
        if f.ClassIcon then
            local info = C_Texture.GetAtlasInfo(K.CLASS_SKULL)
            local aspect = (info and info.width > 0 and info.height > 0) and (info.width / info.height) or 1
            local size = K.CLASS_ICON_SIZE or 24
            if Mirrored(f) then
                PlaceIcon(f, "classification", f.ClassIcon, size * aspect, size, "CENTER", f, "TOPRIGHT", -4, -2)
            else
                PlaceIcon(f, "classification", f.ClassIcon, size * aspect, size, "CENTER", f, "TOPLEFT", 4, -2)
            end
        end
    end
    local readyAnchor = PortraitSpace(f) > 0 and f.Portrait or health
    PlaceIcon(f, "readyCheck", f.ReadyIcon, mid, mid, "CENTER", readyAnchor, "CENTER", 0, 0)
    PlaceIcon(f, "status", f.StatusIcon, mid, mid, "CENTER", health, "CENTER", 0, 0)
    -- FlareUI Style: on the ring, where the player frame has them
    if f.ringKind and f.RingFrame then
        for key, region in pairs({ leader = f.LeaderIcon, role = f.RoleIcon, raidIcon = f.RaidIcon,
                                   readyCheck = f.ReadyIcon, status = f.StatusIcon }) do
            local point, rel, relPoint, x, y, w, h = ns.UFRing.IconSpot(f, key)
            if point then
                region:ClearAllPoints()
                region:SetSize(w, h)
                region:SetPoint(point, rel, relPoint, x, y)
            end
        end
    end
end

-- An aura row's height: the icon, plus its timer when that hangs under it
local function CellHeight(size)
    if UFAura("auraTimer", "none") == "below" then return size + math_max(7, math_floor(size * 0.4 + 0.5)) + 3 end
    return size
end

-- How far the lanes at these places reach out from the frame
local function LanesExtent(st, places, across)
    local buffSize, debuffSize = ns.AuraSize(st, false, 18), ns.AuraSize(st, true, 18)
    local best = 0
    for _, pos in ipairs(places) do
        local max, perRow = AuraFit(st, pos)
        local reach = 0
        if across then
            -- beside the frame: a row's width
            if st.debuffs == pos or st.buffs == pos or st.dispels == pos then
                reach = perRow * (PlaceAuraSize(st, pos) + AURA_SPACING)
            end
        else
            if st.debuffs == pos then reach = reach + math.ceil(max / perRow) * (CellHeight(debuffSize) + AURA_SPACING) end
            if st.dispels == pos then reach = reach + math.ceil(math_min(max, 3) / perRow) * (debuffSize + AURA_SPACING) end
            if st.buffs == pos then reach = reach + math.ceil(max / perRow) * (CellHeight(buffSize) + AURA_SPACING) end
        end
        if reach > best then best = reach end
    end
    return best > 0 and (best + (EDGE_PLACES[places[1]] and EDGE_GAP or SIDE_GAP)) or 0
end

local function LayoutMember(f)
    local st = TS(f)
    if not st then return end
    if InCombatLockdown() and not f.fuiSample then pendingLayout = true return end
    -- FlareUI Style's ring, or back to the plain tile
    local kind = RingKind(f)
    if kind then
        f.ringKind, f.ringSide = kind, (Sides(f))
        f.ringDb = f.ringDb or function() return TS(f) end
    elseif f.ringKind then
        f.ringKind = nil
        ns.UFRing.Reset(f)
    end
    local PADDING = K.INSET
    if OnPlate(f) then
        -- Forever Style: the plate is the background and the border; Scale sets the height and ring
        if st.plateScale == nil then ns.UFRing.ApplyPlateScale(st, ns.UFRing.PlateDefaultScale(f.ringKind)) end
        local minW, minH = ns.UFRing.PlateMinSize(f)
        f:SetSize(math_max(st.width or 200, minW), math_max(st.height or 46, minH))
        f:SetBackdrop(nil)
        f.Border:Hide()
    else
        f:SetSize(st.width or 200, st.height or 46)
        f:SetBackdrop(ns.FillBackdropOf(K.BACKDROP_FILE, PADDING))
        f:SetBackdropColor(0, 0, 0, K.BG_OPACITY)
        K.ApplyBorderStyle(f.Border, K.GetBorderFile(st.border), st.height or 46)
        f.Border:Show()
        -- added over the border, so any border art comes out brighter in its own shape
        for _, bright in ipairs({ f.TargetHighlight.Border, f.TargetHighlight.Border2 }) do
            bright:SetBackdrop(PF.EdgeBackdrop(f))
            bright:SetBackdropBorderColor(1, 0.85, 0.5, 1)
            bright:SetBorderBlendMode("ADD")
        end
    end

    -- mirrored tiles turn the FlareUI Dark gradient with the fill
    local texture = K.GetBarTexture(st.texture, Mirrored(f, true))
    f.Health:SetStatusBarTexture(texture)
    f.Power:SetStatusBarTexture(texture)
    f.Health.bg:SetTexture(texture)
    f.Power.bg:SetTexture(texture)
    f.powerShown = WantsPower(f)
    -- Bar Edge Glow (UnitFrames.lua UF.BarLook; before the ring style masks it)
    K.BarLook(f.Health, Mirrored(f, true), st.barEdgeGlow)
    LayoutBars(f)
    if f.ringKind then ns.UFRing.Layout(f) end
    -- the bars' empty part (Background Opacity; on the plate its slot is the background: 0 unless set)
    local bgOpacity = st.bgOpacity
    -- on the plate its art is the background
    if OnPlate(f) then bgOpacity = 0 end
    K.SetBarBackground(f.Health, bgOpacity)
    K.SetBarBackground(f.Power, bgOpacity)
    LayoutHealClip(f)
    K.PlaceDamageTrail(f.DamageTrail, Mirrored(f, true))
    LayoutTexts(f)
    -- Name Above Frames (BarText.lua): the bar text tiles (party Classic, boss, flag carriers), not
    -- Forever Style's plate (its name box)
    ns.NameAbove.Layout(f, (PF.SlotOn(f) and not OnPlate(f) and not RaidTile(f)) and PF.NameAboveDb(f) or nil, f, f.Name)
    LayoutIcons(f)
    if f.Cast then
        -- FlareUI Style: the cast bar ends where the ring starts at its height
        local leftExtra, rightExtra
        if f.ringKind then
            local clear = ns.UFRing.Clearance(f, K.CAST_GAP)
            if f.ringSide == "LEFT" then leftExtra = clear else rightExtra = clear end
        end
        local castStyle = CastStyle(st, f)
        castStyle.fontKey = PF.FontKey(f)
        -- Above or Below (Cast Bar > Position: party, boss and flag carrier frames)
        K.LayoutCastBar(f.Cast, castStyle, f, st.castbarPosition == "TOP" and "TOP" or "BOTTOM", leftExtra, rightExtra)
        -- the auras on its side move past it while it shows (in a fight too: they are not protected)
        f.Cast.onShownChanged = f.Cast.onShownChanged or function()
            -- (the settings in use now: a style or profile change gives the tile another table)
            local now = TS(f)
            for _, pos in ipairs(now and now.castbarPosition == "TOP" and ABOVE_PLACES or BELOW_PLACES) do
                local entry = f.AuraPos and f.AuraPos[pos]
                if entry and entry.container:IsShown() then
                    local point, rel, relPoint, x, y = AuraAnchor(f, pos)
                    entry.container:ClearAllPoints()
                    entry.container:SetPoint(point, rel, relPoint, x, y)
                end
            end
            PF.PlaceStackedAuras(f)
            PF.PlaceEnchants(f)   -- (the weapon enchants lead the buffs row: they move with it)
            PF.SlideRow(f)
        end
    end
    ConfigureAuras(f)
    ConfigureDispelHighlight(f)
    -- Smooth Animated Bars, when installed and on (UnitFrames.lua ns.SAB): the party's own tiles'
    -- health (their units never change), not the raid's or the bosses' tiles, nor a preview's
    if ns.SAB and not f.ctx and not f.fuiSample then ns.SAB.Want(f.Health, f.fuiUnit, "health", true, f, f.DamageTrail) end
    -- the optional unit events, now the ring and the settings are known
    PF.SyncTileEvents(f)
    -- laid out once: a live tile drawn before this waited (UpdateAll, OnMemberEvent), so it is drawn now
    if not f.fuiLaid then
        f.fuiLaid = true
        if not f.fuiSample and f.fuiUnit and f:IsVisible() then UpdateAll(f) end
    end
end

-- Pets and party targets. The bottom row sits below the frame's auras; a cast bar on that side pushes it down while
-- it shows (PF.SlideRow). The right side sits past the right-hand auras; both there
-- stack, target on top, together no taller than the frame.
local SIDE = { STACK_GAP = 2 }
function SIDE.BottomY(st) return -PET_GAP - LanesExtent(st, BELOW_PLACES) end
-- how far a member's cast bar pushes the bottom row down (0: no cast bar there; Above leaves the row alone)
function SIDE.CastRoom(st, owner, place)
    if place ~= "BOTTOM" or st.castbarPosition == "TOP" then return 0 end
    if not (owner.Cast and owner.Cast.isEnabled()) then return 0 end
    return (st.castHeight or 16) + K.CAST_GAP + K.INSET
end
-- A secure frame can't move in a fight, when most casts happen: the button covers both places (its clicks work in
-- either), and all that shows hangs on its Body, a plain frame that moves between them.
function PF.SlideBody(f)
    local y = 0
    if f.castRoom > 0 and f.owner.Cast:IsShown() then y = -f.castRoom end
    if f.slidTo == y then return end
    f.slidTo = y
    f.Body:ClearAllPoints()
    f.Body:SetPoint("TOPLEFT", f, "TOPLEFT", 0, y)
end
function PF.SizeBody(f, width, height, room)
    f:SetSize(width, height + room)
    f.Body:SetSize(width, height)
    f.castRoom, f.slidTo = room, nil
    PF.SlideBody(f)
end
-- the member's cast bar came or went
function PF.SlideRow(owner)
    if owner.ctx or owner.fuiSample then return end
    local p, t = pets[owner.index], targets[owner.index]
    if p and p.castRoom then PF.SlideBody(p) end
    if t and t.castRoom then PF.SlideBody(t) end
end
-- Right of the Frame or Left of the Frame (no auras go on the left)
function SIDE.Beside(place) return place == "RIGHT" or place == "LEFT" end
-- how far past the frame's edge on that side: past its auras there, and a ring style's portrait there
function SIDE.X(st, side, owner)
    local out = LanesExtent(st, { side }, true)
    if owner and owner.ringKind and owner.ringSide == side and ns.UFRing then out = math_max(out, ns.UFRing.Overhang(owner)) end
    return TARGET_GAP + out
end
-- pet and target on the same side: stacked, target on top
function SIDE.Stacked()
    local place = PetPlace()
    return SIDE.Beside(place) and TargetPlace() == place
end
-- a frame's outer height: its own under the frame; beside it, never taller than the party frame
function SIDE.Height(st, own, place)
    if not SIDE.Beside(place) then return own end
    local h = st.height or 46
    if SIDE.Stacked() then h = math_floor((h - SIDE.STACK_GAP) / 2) end
    return math_max(8, math_min(own, h))
end
function SIDE.PetOuter(st) return (st.petHeight or 19) + 2 * K.INSET end
function SIDE.TargetOuter(st) return st.targetHeight or 25 end
-- a target's raid marker: its size on the tile's right border, half of it outside (0: off)
function SIDE.Marker(st)
    if not st.targetMarkers then return 0 end
    return math_max(10, math_min(22, math_floor(SIDE.Height(st, SIDE.TargetOuter(st), TargetPlace()) * 0.72)))
end
-- the bottom row's height under member i (0: nothing there)
function SIDE.BottomRow(st, hasPet)
    local h = 0
    if PetPlace() == "BOTTOM" and hasPet then h = SIDE.PetOuter(st) end
    if TargetPlace() == "BOTTOM" then h = math_max(h, SIDE.TargetOuter(st)) end
    return h
end
-- the room on one side of each frame, past its auras and ring there, for a horizontal party (Step)
function SIDE.Room(st, side)
    local w = 0
    if PetPlace() == side then w = math_max(w, st.petWidth or 120) end
    if TargetPlace() == side then w = math_max(w, (st.targetWidth or 100) + SIDE.Marker(st) / 2) end
    if w == 0 then return 0 end
    return TARGET_GAP + w
end
-- a pet or target beside its owner: centred on it, or (both on that side) the target on top, the pet under it
function SIDE.Place(f, owner, st, side, isTarget)
    local x = SIDE.X(st, side, owner)
    local near, far = side == "LEFT" and "RIGHT" or "LEFT", side
    local dir = side == "LEFT" and -1 or 1
    if SIDE.Stacked() then
        local v = isTarget and "TOP" or "BOTTOM"
        f:SetPoint(v .. near, owner, v .. far, dir * x, 0)
    else
        f:SetPoint(near, owner, far, dir * x, 0)
    end
end

local function LayoutPet(p)
    local st = S()
    if not st then return end
    if InCombatLockdown() then pendingLayout = true return end
    local PADDING = K.INSET
    local owner = p.owner
    local place = PetPlace()
    local outer = SIDE.Height(st, SIDE.PetOuter(st), place)
    local height = outer - 2 * PADDING
    PF.SizeBody(p, st.petWidth or 120, outer, SIDE.CastRoom(st, owner, place))
    K.ApplyBorderStyle(p.Border, K.GetBorderFile(st.petBorder or "FlareUI Thin"), outer)
    if p.index == 0 then PF.LayoutPetHappiness(members[0]) end
    local texture = K.GetBarTexture(st.texture)
    p.Health:SetStatusBarTexture(texture)
    p.Health.bg:SetTexture(texture)
    K.SetBarBackground(p.Health, st.bgOpacity)
    p.Health:ClearAllPoints()
    p.Health:SetPoint("TOPLEFT", p.Body, "TOPLEFT", PADDING, -PADDING)
    p.Health:SetPoint("BOTTOMRIGHT", p.Body, "BOTTOMRIGHT", -PADDING, PADDING)
    local names = K.Font("party", "names")
    K.ApplyFont(p.Name, ScaledFont(names, math_max(8, math_min(names.size or 12, height - 4))))
    p.Name:ClearAllPoints()
    p.Name:SetPoint("LEFT", p.Health, "LEFT", K.TEXT_INSET, 0)
    p.Name:SetPoint("RIGHT", p.Health, "RIGHT", -K.TEXT_INSET, 0)
    p:ClearAllPoints()
    if SIDE.Beside(place) then
        -- beside the frame: centred on it, or under the target when both are there
        SIDE.Place(p, owner, st, place, false)
    else
        -- the bottom row, right edges lined up
        p:SetPoint("TOPRIGHT", owner, "BOTTOMRIGHT", 0, SIDE.BottomY(st))
    end
end

-- A member's target: beside the frame (centred on it, or above the pet when both are there), or in
-- the bottom row with its left edge on the frame's, left of the pet there (narrowed so they never meet)
local function LayoutTarget(t)
    local st = S()
    if not st then return end
    if InCombatLockdown() then pendingLayout = true return end
    local PADDING = K.INSET
    local owner = t.owner
    local place = TargetPlace()
    local height = SIDE.Height(st, SIDE.TargetOuter(st), place)
    local width = st.targetWidth or 100
    if place == "BOTTOM" and PetPlace() == "BOTTOM" then
        width = math_max(30, math_min(width, (st.width or 200) - (st.petWidth or 120) - TARGET_GAP))
    end
    PF.SizeBody(t, width, height, SIDE.CastRoom(st, owner, place))
    K.ApplyBorderStyle(t.Border, K.GetBorderFile(st.targetBorder or "FlareUI Thin"), height)
    local texture = K.GetBarTexture(st.texture)
    t.Health:SetStatusBarTexture(texture)
    t.Health.bg:SetTexture(texture)
    K.SetBarBackground(t.Health, st.bgOpacity)
    t.Health:ClearAllPoints()
    t.Health:SetPoint("TOPLEFT", t.Body, "TOPLEFT", PADDING, -PADDING)
    t.Health:SetPoint("BOTTOMRIGHT", t.Body, "BOTTOMRIGHT", -PADDING, PADDING)
    local names = K.Font("party", "names")
    K.ApplyFont(t.Name, ScaledFont(names, math_max(8, math_min(names.size or 12, height - 2 * PADDING - 4))))
    t.Name:ClearAllPoints()
    -- the raid marker half over the outer border (the right one, the left one on the left side); the name clears it
    local marker = SIDE.Marker(st)
    local outer = place == "LEFT" and "LEFT" or "RIGHT"
    local markerRoom = math_max(K.TEXT_INSET, marker / 2 - PADDING + 2)
    t.RaidIcon:ClearAllPoints()
    t.RaidIcon:SetSize(math_max(1, marker), math_max(1, marker))
    t.RaidIcon:SetPoint("CENTER", t.Body, outer, 0, 0)
    if marker == 0 then t.RaidIcon:Hide() end
    t.Name:SetPoint("LEFT", t.Health, "LEFT", outer == "LEFT" and markerRoom or K.TEXT_INSET, 0)
    t.Name:SetPoint("RIGHT", t.Health, "RIGHT", -(outer == "RIGHT" and markerRoom or K.TEXT_INSET), 0)
    t:ClearAllPoints()
    if place == "BOTTOM" then
        t:SetPoint("TOPLEFT", owner, "BOTTOMLEFT", 0, SIDE.BottomY(st))
    else
        SIDE.Place(t, owner, st, place, true)
    end
end

-- The gap between two frames: in Raid Style Spacing is measured between the bars, so
-- 0 makes the bars touch (the tiles' margins, where the borders sit, overlap). Saved Raid Style
-- spacings gain the two margins once, so a setup looks as it did (party.raid.barSpacing).
function PF.Gap(st, key)
    if key ~= "raid" then return st.spacing or 8 end
    if not rawget(st, "barSpacing") then
        if rawget(st, "spacing") ~= nil then st.spacing = st.spacing + 2 * K.INSET end
        st.barSpacing = true
    end
    return (st.spacing or 12) - 2 * K.INSET
end

-- One step from a frame to the next, and where the first frame starts in the holder
local function Step()
    local st, key = S()
    local gap = PF.Gap(st, key)
    local above = LanesExtent(st, ABOVE_PLACES)
    local below = LanesExtent(st, BELOW_PLACES)
    -- a row: each frame with its side auras and what sits on its right (pet, target)
    if Horizontal() then
        local left = LanesExtent(st, { "LEFT" }, true)
        local right = LanesExtent(st, { "RIGHT" }, true)
        -- FlareUI / Forever Style: the ring past the frame's edge, on its side
        local f = members[1]
        if f and f.ringKind and ns.UFRing then
            local overhang = ns.UFRing.Overhang(f)
            if f.ringSide == "LEFT" then left = math_max(left, overhang) else right = math_max(right, overhang) end
        end
        -- (and what sits beside it: pet, target, on either side)
        left, right = left + SIDE.Room(st, "LEFT"), right + SIDE.Room(st, "RIGHT")
        return left + (st.width or 200) + right + gap, 0, left, -above
    end
    local h = st.height or 46
    if st.castbar then h = h + (st.castHeight or 16) + K.CAST_GAP + K.INSET end
    -- the bottom row's room is added per frame (LayoutHolder: BottomRoom); under it the gap is
    -- tighter, but never closer than the row sits to its owner
    return 0, -(above + h + below + gap), 0, -above
end

-- The room a member's bottom row (pet, target) adds under it, for a row this high
local function BottomRoom(st, rowHeight)
    if rowHeight <= 0 then return 0 end
    local spacing = PF.Gap(st, IsRaidStyle() and "raid" or "classic")
    local gapBelow = math_max(spacing - 4, PET_GAP + 2)
    return PET_GAP + rowHeight + gapBelow - spacing
end

-- Whether this frame has a pet under it (in Edit Mode: the samples with one)
local function HasPet(i)
    local party = GetPartyDb()
    if PetPlace() == "OFF" then return false end
    if IsEditing() then
        local sample = PREVIEW[i - (party.showPlayer and 0 or 1) + 1]
        return sample and sample.pet and true or false
    end
    if UnitExists(PET_UNITS[i]) then return true end
    -- a pet called mid-fight shows at once, but the frames can't move then: room is kept under the
    -- classes with pets (and under anyone whose class can't be read)
    local unit = SLOT_UNITS[i]
    if not UnitExists(unit) then return false end
    local _, class = UnitClass(unit)
    if not canaccessvalue(class) then return true end
    return class == "HUNTER" or class == "WARLOCK"
end

local function FirstSlot()
    return GetPartyDb().showPlayer and 0 or 1
end

-- The frames in order: party order, or by role (an unreadable role counts as none; absent members
-- go last)
local ROLE_RANK = { TANK = 1, HEALER = 2, DAMAGER = 3, NONE = 4 }
local function SlotOrder(first)
    local order = {}
    for i = first, MAX_MEMBERS do order[#order + 1] = i end
    if not GetPartyDb().sortByRole or IsEditing() then return order end
    local rank = {}
    for _, i in ipairs(order) do
        local unit = SLOT_UNITS[i]
        if UnitExists(unit) then
            local role = readable(UnitGroupRolesAssigned(unit))
            rank[i] = ROLE_RANK[role or "NONE"] or 4
        else
            rank[i] = 9
        end
    end
    table.sort(order, function(a, b)
        if rank[a] ~= rank[b] then return rank[a] < rank[b] end
        return a < b
    end)
    return order
end

-- GROWTH CENTRE (Horizontal only): the members there close up and the row stays centred on the party frame.
-- Members join and leave in fights, when secure frames can only be moved by secure code, so a centrer does it
-- (as the boss frames' stacker): one attribute per party slot follows [@partyN,exists], and its snippet places
-- the members there, in the order handed to it out of combat (Sort by Role's too). Each member's pet, target
-- and auras hang off its frame and follow. Your own frame is always there when it shows.
function PF.Centred()
    local party = GetPartyDb()
    return party and party.grow == "CENTER" and Horizontal() or false
end
PF.CENTRE_SNIPPET = [[
    if self:GetAttribute("editing") or not self:GetAttribute("centred") then return end
    if name ~= "relayout" and name:sub(1, 7) ~= "state-m" then return end
    local dx, ox, oy, slots = self:GetAttribute("dx"), self:GetAttribute("ox"), self:GetAttribute("oy"), self:GetAttribute("slots")
    if not (dx and ox and oy and slots) then return end
    local n = 0
    for k = 1, slots do
        local i = self:GetAttribute("order" .. k)
        local v = i and self:GetAttribute("state-m" .. i)
        if i == 0 or v == 1 or v == "1" then n = n + 1 end
    end
    local x = ox + (slots - n) * dx / 2
    for k = 1, slots do
        local i = self:GetAttribute("order" .. k)
        local v = i and self:GetAttribute("state-m" .. i)
        if i == 0 or v == 1 or v == "1" then
            local f = self:GetFrameRef("m" .. i)
            if f then
                f:ClearAllPoints()
                f:SetPoint("TOPLEFT", self, "TOPLEFT", x, oy)
            end
            x = x + dx
        end
    end
]]
function PF.CreateCentrer()
    if holder.Centrer then return holder.Centrer end
    local c = CreateFrame("Frame", nil, holder, "SecureHandlerAttributeTemplate")
    c:SetAllPoints(holder)
    for i = 0, MAX_MEMBERS do SecureHandlerSetFrameRef(c, "m" .. i, members[i]) end
    c:SetAttribute("_onattributechanged", PF.CENTRE_SNIPPET)
    for i = 1, MAX_MEMBERS do
        RegisterAttributeDriver(c, "state-m" .. i, ("[@party%d,exists] 1; 0"):format(i))
    end
    holder.Centrer = c
    return c
end
-- out of combat (LayoutHolder): the places the snippet gives, so both agree; in Edit Mode every sample is there
function PF.CentrePlaces(order, dx, ox, oy, here)
    local n = 0
    for _, i in ipairs(order) do if here(i) then n = n + 1 end end
    local placed, x = {}, ox + (#order - n) * dx / 2
    for _, i in ipairs(order) do
        if here(i) then
            placed[i] = { x, oy }
            x = x + dx
        end
    end
    return placed
end

local function LayoutHolder()
    if not holder then return end
    if InCombatLockdown() then pendingLayout = true return end
    local st = S()
    local first = FirstSlot()
    local count = MAX_MEMBERS - first + 1
    local dx, dy, ox, oy = Step()
    -- each frame's place: the ones before it, and the room their bottom rows take (vertical only)
    local x, y = ox, oy
    local placed = {}
    -- Growth Up: laid out from the last place, so the first member sits at the bottom and the party
    -- grows upward (absent members take the top places)
    local order = SlotOrder(first)
    if GetPartyDb().grow == "UP" then
        local reversed = {}
        for k = #order, 1, -1 do reversed[#reversed + 1] = order[k] end
        order = reversed
    end
    local centred = PF.Centred()
    local c = (centred or holder.Centrer) and PF.CreateCentrer()
    if c then
        local editing = IsEditing()
        c:SetAttribute("editing", editing)
        c:SetAttribute("dx", dx)
        c:SetAttribute("ox", ox)
        c:SetAttribute("oy", oy)
        c:SetAttribute("slots", #order)
        for k = 1, MAX_MEMBERS + 1 do c:SetAttribute("order" .. k, order[k]) end
        c:SetAttribute("centred", centred)
    end
    if centred then
        placed = PF.CentrePlaces(order, dx, ox, oy, function(i)
            if i == 0 or IsEditing() then return true end
            local v = c:GetAttribute("state-m" .. i)
            return v == 1 or v == "1"
        end)
    else
        for _, i in ipairs(order) do
            placed[i] = { x, y }
            x = x + dx
            y = y + dy
            if dy ~= 0 then y = y - BottomRoom(st, SIDE.BottomRow(st, HasPet(i))) end
        end
    end
    for i = 0, MAX_MEMBERS do
        local f = members[i]
        -- your own frame, when it is not shown, waits just outside the first place
        -- (centred: a member not there waits at the row's end, hidden by its unit watch)
        local p = placed[i] or (centred and { ox + (count - 1) * dx, oy }) or { ox - dx, oy - dy }
        f:ClearAllPoints()
        f:SetPoint("TOPLEFT", holder, "TOPLEFT", p[1], p[2])
    end
    if centred then c:SetAttribute("relayout", (c:GetAttribute("relayout") or 0) + 1) end
    if dx ~= 0 then
        holder:SetSize(count * dx - PF.Gap(st, IsRaidStyle() and "raid" or "classic"), st.height or 46)
    else
        holder:SetSize(st.width or 200, math_max(1, -y - PF.Gap(st, IsRaidStyle() and "raid" or "classic")))
    end
end

--------------------------------------------------
-- 7. POSITION (per Edit Mode layout)
--------------------------------------------------
local function GetLayoutStore(layoutName)
    local party = GetPartyDb()
    if not party then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    party.layouts = party.layouts or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(party.layouts, layoutName)
end

local function ApplyPosition(layoutName)
    if not holder then return end
    if InCombatLockdown() then pendingLayout = true return end
    -- FlareUI Style's party (not Raid-Style) has its own default, past the ring
    local base = (RingKind({}) and ns.UFRing.TilePosition("party")) or BASE_POSITION
    for k, v in pairs(base) do DEFAULT_POSITION[k] = v end
    local store = GetLayoutStore(layoutName)
    local pos = (store and store.point) and store or DEFAULT_POSITION
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
end

local function OnFrameMoved(_, layoutName, point, x, y)
    local store = GetLayoutStore(layoutName)
    if not store then return end
    store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
end

--------------------------------------------------
-- 8. VISIBILITY
-- The holder shows in a party, never in a raid (the raid frames take over there); member frames
-- follow their units. In Edit Mode everything shows, with samples.
--------------------------------------------------
local function ApplyVisibility()
    if not holder then return end
    if InCombatLockdown() then pendingLayout = true return end
    local party = GetPartyDb()
    local editing = IsEditing()
    if editing then
        UnregisterStateDriver(holder, "visibility")
        holder:Show()
    else
        -- [group:party] can stay false through a fight after joining one (party1 already exists):
        -- the unit checks cover it, and raid1 hides it in a raid the same way
        -- Show When Solo: your own tile, alone, for click-casting healers
        local solo = party.showSolo and party.showPlayer and "show" or "hide"
        RegisterStateDriver(holder, "visibility", "[group:raid] hide; [@raid1,exists] hide; [group:party] show; [@party1,exists] show; " .. solo)
    end
    for i = 0, MAX_MEMBERS do
        local f, p = members[i], pets[i]
        local wanted = i > 0 or party.showPlayer
        if editing then
            UnregisterUnitWatch(f)
            UnregisterStateDriver(f, "visibility")
            f:SetShown(wanted)
        elseif i == 0 then
            UnregisterUnitWatch(f)
            RegisterStateDriver(f, "visibility", wanted and "show" or "hide")
        else
            RegisterUnitWatch(f)
        end
        if p then
            if editing then
                UnregisterUnitWatch(p)
                local first = party.showPlayer and 0 or 1
                local sample = PREVIEW[i - first + 1]
                p:SetShown(wanted and party.pets and sample and sample.pet and true or false)
            elseif wanted and party.pets then
                RegisterUnitWatch(p)
            else
                UnregisterUnitWatch(p)
                p:Hide()
            end
        end
        local t = targets[i]
        if t then
            if editing then
                UnregisterUnitWatch(t)
                t:SetShown(wanted and party.targets and true or false)
            elseif wanted and party.targets then
                RegisterUnitWatch(t)
            else
                UnregisterUnitWatch(t)
                t:Hide()
            end
        end
    end
end

--------------------------------------------------
-- 9. EDIT MODE PREVIEW
--------------------------------------------------
local function PreviewColor(class)
    local c = ns.ClassHealthOverride(class) or PREVIEW_CLASS_RGB[class]
    if c then return c[1], c[2], c[3] end
    local cc = class and C_ClassColor and C_ClassColor.GetClassColor(class)
    if cc then return cc:GetRGB() end
    return ns.HEALTH_GREEN[1], ns.HEALTH_GREEN[2], ns.HEALTH_GREEN[3]
end

-- A hand-drawn sample aura for tiles without containers (raid and main tank samples), tinted as a
-- real one
local function PreviewAura(f, n, size, isDebuff, texture, dispelKey)
    f.previewAuras = f.previewAuras or {}
    local b = f.previewAuras[n]
    if not b then
        b = CreateFrame("Frame", nil, f)
        f.previewAuras[n] = b
    end
    local look = LaneLook(size, isDebuff, true, f)
    if look and ns.AuraLook then
        ns.AuraLook.Style(b, look)
        b.FlareUI_Icon:SetTexture(texture)
        local c = look.colors[dispelKey or "None"] or look.colors.None
        b.FlareUI_Border:SetVertexColor(c:GetRGBA())
        b.FlareUI_Count:SetText("")
        b.FlareUI_Duration:SetText("")
        if b.FlareUI_Cooldown and b.FlareUI_Cooldown.Clear then b.FlareUI_Cooldown:Clear() end
    else
        b:SetSize(size, size)
        b.Icon = b.Icon or b:CreateTexture(nil, "ARTWORK")
        b.Icon:SetAllPoints()
        b.Icon:SetTexture(texture)
    end
    b:SetFrameLevel(f:GetFrameLevel() + 7)
    b:ClearAllPoints()
    b:Show()
    return b
end

-- Samples the aura containers cannot show in Edit Mode: dispel icons and the dispel highlight
local function PreviewBit(f, used, size)
    f.previewBits = f.previewBits or {}
    local b = f.previewBits[used]
    if not b then
        b = CreateFrame("Frame", nil, f)
        b.Icon = b:CreateTexture(nil, "ARTWORK")
        b.Icon:SetAllPoints()
        f.previewBits[used] = b
    end
    b:SetFrameLevel(f:GetFrameLevel() + 7)
    b:SetSize(size, size)
    b:ClearAllPoints()
    b:Show()
    return b
end

HidePreviewExtras = function(f)
    if f.previewBits then for _, b in ipairs(f.previewBits) do b:Hide() end end
    if f.previewAuras then for _, b in pairs(f.previewAuras) do b:Hide() end end
    if f.HighlightSample then f.HighlightSample:Hide() end
    if f.FlareUI_DispelBar then f.FlareUI_DispelBar:Hide() end
end

local function ApplyPreviewExtras(f, data)
    HidePreviewExtras(f)
    local st = TS(f)
    local used = 0
    local size = ns.AuraSize(st, true, 18)   -- the debuffs' (the dispel samples go with them)
    -- buffs and debuffs drawn by hand where there are no containers to show Edit Mode's samples
    if f.noAuras then
        local auras = 0
        local function Row(place, count, icons, isDebuff)
            if not place or place == "OFF" or (count or 0) <= 0 then return end
            local size = ns.AuraSize(st, isDebuff, 18)
            local max, perRow = AuraFit(st, place, f)
            local point, rel, relPoint, x, y, growH, growV = AuraAnchor(f, place)
            local sx = growH == AnchorUtil.FlowDirection.Left and -1 or 1
            local sy = growV == AnchorUtil.FlowDirection.Up and 1 or -1
            local across, down = size + AURA_SPACING, CellHeight(size) + AURA_SPACING
            count = math_min(count, max)
            -- a middle place: the rows are centred on it, from the top (PlaceAuraContainer)
            if point == "LEFT" or point == "RIGHT" then y = y + (math.ceil(count / perRow) - 1) * down / 2 end
            for i = 1, count do
                auras = auras + 1
                local b = PreviewAura(f, auras, size, isDebuff, icons[(i - 1) % #icons + 1])
                b:SetPoint(point, rel, relPoint, x + sx * ((i - 1) % perRow) * across, y + sy * math_floor((i - 1) / perRow) * down)
            end
        end
        -- (Max Buffs / Max Debuffs set on the raid or main tanks: every sample shows that many)
        Row(st.buffs, PF.InsideAmount(st, st.buffs) or data.buffs, SAMPLE_BUFF_ICONS, false)
        Row(st.debuffs, PF.InsideAmount(st, st.debuffs) or data.debuffs, SAMPLE_DEBUFF_ICONS, true)
    end
    -- the heal spots: every corner in use, on every sample
    for i = 1, #PF.Spots.CORNERS do
        local spell = PF.Spots.Pick(f, st, i)
        if spell then
            local texture = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(spell[1])
            local b = PreviewAura(f, "spot" .. i, PF.Spots.Size(st, f), spell.soul and true or false, texture or SAMPLE_BUFF_ICONS[1])
            PF.Spots.Place(f, b, i)
        end
    end
    -- sample dispel icons at their place (below the debuff rows when shared); the party's on the
    -- portrait of the sample with a dispellable debuff
    local pos = DispelPlace(f, st)
    local sampled = not f.ctx or data.highlight
    if pos == "PORTRAIT" then
        -- three types on the member with a dispellable debuff: the grid's first row and a half
        if data.highlight then
            local cell = DispelGrid(f)
            local point, rel, relPoint, x, y = AuraAnchor(f, pos)
            for i = 1, 3 do
                used = used + 1
                local b = PreviewBit(f, used, cell)
                local atlas = "RaidFrame-Icon-Debuff" .. DISPEL_TYPES[i]
                if K.HasAtlas(atlas) then
                    b.Icon:SetAtlas(atlas, false)
                else
                    local c = DISPEL_RGB[DISPEL_TYPES[i]]
                    b.Icon:SetColorTexture(c[1], c[2], c[3], 1)
                end
                b:SetFrameLevel(f:GetFrameLevel() + (f.ringKind and 10 or 7))
                local col, row = (i - 1) % 2, math_floor((i - 1) / 2)
                b:SetPoint(point, rel, relPoint, x + col * (cell + AURA_SPACING), y - row * (cell + AURA_SPACING))
            end
        end
    elseif pos and pos ~= "OFF" and sampled then
        local point, rel, relPoint, x, y, growH, growV = AuraAnchor(f, pos)
        local sx = growH == AnchorUtil.FlowDirection.Left and -1 or 1
        local sy = growV == AnchorUtil.FlowDirection.Up and 1 or -1
        local max, perRow = AuraFit(st, pos, f)
        local skip = 0
        if st.debuffs == pos then
            skip = math.ceil(max / perRow) * (CellHeight(size) + AURA_SPACING)
        end
        for i = 1, math_min(max, 3) do
            used = used + 1
            local b = PreviewBit(f, used, size)
            local atlas = "RaidFrame-Icon-Debuff" .. DISPEL_TYPES[i]
            if K.HasAtlas(atlas) then
                b.Icon:SetAtlas(atlas, false)
            else
                local c = DISPEL_RGB[DISPEL_TYPES[i]]
                b.Icon:SetColorTexture(c[1], c[2], c[3], 1)
            end
            b:SetPoint(point, rel, relPoint, x + sx * (i - 1) * (size + AURA_SPACING), y + sy * skip)
        end
    end
    -- the dispel highlight, on one sample member
    local onBorder, onBar = PF.DispelParts(st.dispelHighlight or "mine")
    if data.highlight and onBar then
        local c = DISPEL_RGB[data.highlight] or DISPEL_RGB.Magic
        PF.DispelBar(f, f):SetVertexColor(c[1], c[2], c[3], 1)
    end
    if data.highlight and onBorder then
        -- the frame's border again, in the debuff type's colour (as the real one)
        local hl = f.HighlightSample
        if not hl then
            hl = CreateFrame("Frame", nil, f, "BackdropTemplate")
            f.HighlightSample = hl
        end
        local c = DISPEL_RGB[data.highlight] or DISPEL_RGB.Magic
        hl:ClearAllPoints()
        -- Forever Style's plate: the name box's glow instead
        local strip = OnPlate(f) and f.PlateFrame and f.PlateFrame.Strip
        if strip then
            hl:SetAllPoints(strip)
            hl:SetFrameLevel(f.PlateFrame:GetFrameLevel() + 2)
            hl:SetBackdrop(nil)
            if not hl.Glow then
                hl.Glow = hl:CreateTexture(nil, "OVERLAY")
                hl.Glow:SetAllPoints(hl)
            end
            pcall(hl.Glow.SetAtlas, hl.Glow, ns.UFRing.STRIP_ATLAS, false)
            hl.Glow:SetVertexColor(c[1], c[2], c[3], 1)
            hl.Glow:Show()
            -- the plate's bronze border lit in the same colour (as the real one)
            local lit = ns.UFRing.DispelPlate and ns.UFRing.DispelPlate(f, hl)
            for _, tex in ipairs(lit or {}) do
                tex:SetVertexColor(c[1], c[2], c[3], 1)
                tex:Show()
            end
        else
            if hl.Glow then hl.Glow:Hide() end
            if hl.FlareUI_PlateDispel then hl.FlareUI_PlateDispel:Hide() end
            hl:SetAllPoints(f.Border)
            hl:SetFrameLevel(f.Border:GetFrameLevel() + 1)
            hl:SetBackdrop(PF.EdgeBackdrop(f))
            hl:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        end
        -- the portrait's ring border too, and the fast pulse, as the real one
        local tint = ns.UFRing and ns.UFRing.DispelTint and ns.UFRing.DispelTint(f, hl)
        if tint then tint:SetVertexColor(c[1], c[2], c[3], 1); tint:Show() end
        -- the whole sample pulses: the ring's tint is a child of it, so it beats along
        PF.DispelSteady(hl.FlareUI_RingDispel)
        PF.DispelPulse(hl, f)
        hl:Show()
    end
end

ApplyPreview = function(f)
    local data
    if f.ctx then
        data = f.ctx.PreviewData(f)
    else
        local first = GetPartyDb().showPlayer and 0 or 1
        data = PREVIEW[f.index - first + 1] or PREVIEW[1]
    end
    f.preview = data
    f.powerShown = nil
    local st = TS(f)
    local class = data.class
    -- Full Player Names on: the sample's surname too, as ns.UnitDisplayName joins them
    local uf = ns.db and ns.db.profile and ns.db.profile.unitframes
    local full = PF.NameFull(f)
    if full == nil then full = not (uf and uf.fullNames == false) end
    f.Name:SetText(ns.BarText.SampleName(data.name, data.surname, full))
    PF.SetNameAbove(f, data)
    if st.showLevel and data.level == -1 then
        f.Level:SetText("??")
        f.Level:SetTextColor(1, 0.1, 0.1)
    elseif st.showLevel then
        f.Level:SetText(UnitLevel("player") or "")
        f.Level:SetTextColor(1, 0.82, 0)
    else
        f.Level:SetText("")
    end
    K.FillSample(f.Health, data.health or 1)
    K.SampleDamageTrail(f.DamageTrail, data.health or 1, not data.dead and K.DamageTrailOn(st and st.damageTrail))
    K.BarLookUpdate(f.Health, nil, false, data.dead)
    -- (Health Colour: the sample's colour at the sample's health)
    local health = data.health or 1
    if data.rgb then
        f.Health:SetStatusBarColor(K.SampleHealthColor(st, health, data.rgb[1], data.rgb[2], data.rgb[3]))
    elseif ns.ClassColorsOn(st) then
        local r, g, b = PreviewColor(class)
        f.Health:SetStatusBarColor(K.SampleHealthColor(st, health, r, g, b, true))
    else
        f.Health:SetStatusBarColor(K.SampleHealthColor(st, health, ns.HEALTH_GREEN[1], ns.HEALTH_GREEN[2], ns.HEALTH_GREEN[3]))
    end
    local mode = st.healthText or "percent"
    f.HealthText:SetAlpha(1)
    if PF.SlotOn(f) then
        ns.BarText.FillAll(PF.TileSlotTexts(f, "health"), PF.TileSlots(f, "health"),
            (not data.dead) and ns.UnitFrames.SampleSource(data.health or 1, 24000) or nil, data.dead and K.DEAD_TEXT or nil,
            RaidTile(f) and "middle" or nil)
    elseif data.dead then
        f.HealthText:SetText(K.DEAD_TEXT)
    elseif PF.MidOn(f) then
        ns.BarText.Fill(f.HealthText, PF.MidSet(f, "health"), ns.UnitFrames.SampleSource(data.health or 1, 24000))
    elseif mode == "lost" then
        K.SetSampleHealthLost(f.HealthText, data.health or 1)
    else
        K.FormatBarText(f.HealthText, mode, math_floor((data.health or 1) * 24000), (data.health or 1) * 100, 24000)
    end
    f.powerShown = WantsPower(f, class)
    LayoutBars(f)
    K.FillSample(f.Power, data.power or 1)
    local powerToken = PREVIEW_POWER[class] or "MANA"
    local r, g, b = ns.PowerColor(powerToken)
    if r then
        f.Power:SetStatusBarColor(r, g, b)
    else
        local p = PREVIEW_POWER_RGB[powerToken]
        f.Power:SetStatusBarColor(p[1], p[2], p[3])
    end
    if PF.SlotOn(f) then
        ns.BarText.FillAll(PF.TileSlotTexts(f, "power"), PF.TileSlots(f, "power"),
            (not data.dead) and ns.UnitFrames.SampleSource(data.power or 1, 9000) or nil)
    else
        local ptMode = TilePowerMode(f, st)
        if ptMode == "mid" then
            ns.BarText.Fill(f.PowerText, PF.MidSet(f, "power"), ns.UnitFrames.SampleSource(data.power or 1, 9000))
        else
            K.FormatBarText(f.PowerText, ptMode, math_floor((data.power or 1) * 9000), math_floor((data.power or 1) * 100), 9000)
        end
    end
    -- a sample incoming heal and shield past the health, as the unit frames' samples show (without
    -- them they read as missing); none on the dead
    if f.HealBar then
        local on = not data.dead
        f.HealBar:SetMinMaxValues(0, 1)
        f.AbsorbBar:SetMinMaxValues(0, 1)
        -- Show Overheal: on the healthier samples the heal is a fifth of the health too big
        local health = data.health or 1
        local wasted = on and st.showOverheal and health >= 0.6
        f.HealBar:SetValue(wasted and 1 - health or on and 0.12 or 0)
        PF.UpdateOverheal(f, 1, wasted and 1.2 - health or 0)
        f.AbsorbBar:SetValue(on and 0.15 or 0)
        K.HideShieldGlow(f.ShieldGlow)
        K.SetOverAbsorb(f.OverAbsorb, nil, 1, on and 0.15 or 0)
    end

    -- the icons at their size again (Blizzard's role routine narrows the role icon to 1 px when the
    -- unit has no role)
    LayoutIcons(f)
    local function ShowIcon(key, region, fn)
        if IconShown(key, f) and fn() then region:Show() else region:Hide() end
    end
    ShowIcon("role", f.RoleIcon, function()
        -- the flag carriers' samples: their faction crest
        if f.ctx and f.ctx.factionIcon then return PF.PaintFaction(f.RoleIcon, data.faction) end
        local atlas = ROLE_ATLAS[data.role or "DAMAGER"]
        if not (atlas and K.HasAtlas(atlas)) then return false end
        f.RoleIcon:SetAtlas(atlas, false)
        return true
    end)
    ShowIcon("leader", f.LeaderIcon, function()
        if not data.leader then return false end
        K.SetIconArt(f.LeaderIcon, "UI-HUD-UnitFrame-Player-Group-LeaderIcon", "Interface\\GroupFrame\\UI-Group-LeaderIcon")
        return true
    end)
    if f.PvPIcon then
        ShowIcon("pvp", f.PvPIcon, function()
            local faction = data.faction or UnitFactionGroup("player")
            return PF.PaintFaction(f.PvPIcon, canaccessvalue(faction) and faction or nil)
        end)
    end
    if f.ClassIcon then
        -- the sample bosses' dragon (the only Edit Mode sample that shows one)
        PF.SetDragon(f, ns.UFDragon.SampleKind(data.classification))
    end
    ShowIcon("raidIcon", f.RaidIcon, function()
        if not data.marker then return false end
        SetRaidTargetIconTexture(f.RaidIcon, data.marker)
        return true
    end)
    ShowIcon("readyCheck", f.ReadyIcon, function()
        local status = data.ready
        if not status then return false end
        f.ReadyIcon:SetAtlas(READY_ATLAS[status], false)
        return true
    end)
    ShowIcon("status", f.StatusIcon, function()
        local state = data.status
        local atlas = state and STATUS_ATLAS[state]
        if not (atlas and K.HasAtlas(atlas)) then return false end
        f.StatusIcon:SetAtlas(atlas, false)
        return true
    end)
    f:SetAlpha(1)
    f.TargetHighlight:SetAlpha(0)
    -- no Threat Glow on a sample (nor its health bar flash)
    K.SetBorderGlow(f.Border)
    PF.ThreatFlash(f, false)
    PF.UpdateThreatText(f)   -- (Threat Text: its sample number)
    UpdatePortrait(f)
    UpdateCast(f)
    -- the icons and auras of Edit Mode's sample; a settings preview shows the frame alone
    if f.fuiSample then HidePreviewExtras(f) else ApplyPreviewExtras(f, data) end

    local p = not f.ctx and pets[f.index]
    if p then
        p.Health:SetMinMaxValues(0, 1)
        p.Health:SetValue(0.8)
        p.Health:SetStatusBarColor(0, 0.8, 0)
        p.Name:SetText(data.pet or "")
    end

    local t = not f.ctx and targets[f.index]
    if t then
        local first = GetPartyDb().showPlayer and 0 or 1
        local sample = PREVIEW_TARGETS[f.index - first + 1] or PREVIEW_TARGETS[1]
        local r, g, b
        if sample.class then
            r, g, b = PreviewColor(sample.class)
        else
            r, g, b = PREVIEW_HOSTILE_RGB[1], PREVIEW_HOSTILE_RGB[2], PREVIEW_HOSTILE_RGB[3]
        end
        t.Health:SetMinMaxValues(0, 1)
        t.Health:SetValue(sample.health)
        t.Health:SetStatusBarColor(K.SampleHealthColor(TS(t), sample.health, r, g, b, sample.class and ns.ClassColorsOn(TS(t))))
        t.Name:SetText(sample.name)
        -- (the enemy wears the skull)
        local st = TS(t)
        local marked = st and st.targetMarkers and not sample.class
        if marked then SetRaidTargetIconTexture(t.RaidIcon, 8) end
        t.RaidIcon:SetShown(marked and true or false)
    end
end

--------------------------------------------------
-- 10. FRAME CREATION
--------------------------------------------------
local function OnEnter(f)
    f.Highlight:Show()
    if GameTooltip:IsForbidden() or IsEditing() or not f.fuiUnit then return end
    GameTooltip_SetDefaultAnchor(GameTooltip, f)
    GameTooltip:SetUnit(f.fuiUnit)
    GameTooltip:Show()
end

local function OnLeave(f)
    f.Highlight:Hide()
    if not GameTooltip:IsForbidden() then GameTooltip:Hide() end
end

local function SecureUnitButton(name, unit)
    local f = CreateFrame("Button", name, holder, "SecureUnitButtonTemplate,PingableUnitFrameTemplate,BackdropTemplate")
    f.fuiUnit = unit
    f:SetAttribute("unit", unit)
    f:SetAttribute("*type1", "target")
    f:SetAttribute("*type2", "togglemenu")
    f:RegisterForClicks("AnyUp")
    if type(f.SetRolesets) == "function" then pcall(f.SetRolesets, f, "unitFrames") end
    f:SetScript("OnEnter", OnEnter)
    f:SetScript("OnLeave", OnLeave)
    -- after the scripts: a click-cast addon wraps OnEnter / OnLeave as it registers the frame
    _G.ClickCastFrames = _G.ClickCastFrames or {}
    _G.ClickCastFrames[f] = true
    return f
end

-- the unit events every tile with a unit listens to
local MEMBER_UNIT_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH",
    "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FACTION", "UNIT_CONNECTION", "UNIT_FLAGS",
    "UNIT_HEAL_PREDICTION", "UNIT_ABSORB_AMOUNT_CHANGED",
    "UNIT_PHASE", "UNIT_OTHER_PARTY_CHANGED",
}
-- ... and these only while the tile's settings show what they update (PF.SyncTileEvents): no power
-- events with no power bar, no threat events with Threat Glow off, no portrait events with no portrait
PF.EVENT_GROUPS = {
    power = { "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER" },
    threat = { "UNIT_THREAT_SITUATION_UPDATE" },
    portrait = { "UNIT_PORTRAIT_UPDATE", "UNIT_MODEL_CHANGED" },
}
PF.EVENT_GROUP_ORDER = { "power", "threat", "portrait" }

-- Which of those a tile needs now, by the same tests its updaters use: the power bar shows only with a
-- Power Height (or on Forever's plate, which sizes its own); Threat Glow off draws no glow and no flash
-- (a ring keeps its own threat tint, an enemy tile its owner's threat events); the portrait shows off
-- Raid Style with one picked, or in a ring
function PF.WantedEvents(f)
    local st = TS(f)
    if not st then return true, true, true end
    local ring = f.ringKind ~= nil
    local power = OnPlate(f) or (st.powerHeight or 0) > 0
    -- (Only Mana Power Bars: a warrior or rogue shows no bar, so no power events either)
    if power and not OnPlate(f) and st.powerManaOnly and f.fuiUnit then
        local _, class = UnitClass(f.fuiUnit)
        if canaccessvalue(class) and NO_MANA[class] then power = false end
    end
    -- (an enemy tile's owner registers the threat event for the player too: left as it is)
    local threat = ring or (f.ctx and f.ctx.hostile) or st.threatGlow ~= false
    threat = threat and true or false
    local portrait = ring or (not RaidTile(f) and st.portrait and st.portrait ~= "none") and true or false
    return power and true or false, threat, portrait
end

-- registers or lets go of one group; f.fuiEvents[group] holds the unit it is registered for (false: none)
function PF.SetEventGroup(f, group, want, unit)
    local on = f.fuiEvents
    if want and unit then
        if on[group] ~= unit then
            for _, event in ipairs(PF.EVENT_GROUPS[group]) do pcall(f.RegisterUnitEvent, f, event, unit) end
            on[group] = unit
        end
    elseif on[group] then
        for _, event in ipairs(PF.EVENT_GROUPS[group]) do pcall(f.UnregisterEvent, f, event) end
        on[group] = false
    end
end

-- A tile's optional events, from its settings now: at layout, on a new unit, and at the start of each
-- Refresh (a setting changed in a fight, when the layout waits). Not protected: fine in combat.
function PF.SyncTileEvents(f)
    if not (f and f.fuiEvents) or f.fuiSample then return end
    local unit = f.fuiUnit
    local power, threat, portrait
    if unit then power, threat, portrait = PF.WantedEvents(f) end
    PF.SetEventGroup(f, "power", power, unit)
    PF.SetEventGroup(f, "threat", threat, unit)
    PF.SetEventGroup(f, "portrait", portrait, unit)
end

-- UNIT_IN_RANGE_UPDATE only while the tile shows, and never on enemy tiles (they don't fade): the
-- client does extra work for every frame registered for it, as Blizzard's raid frames note
local function SetRangeEvent(f, on)
    if on and f.fuiUnit and not (f.ctx and f.ctx.hostile) then
        pcall(f.RegisterUnitEvent, f, "UNIT_IN_RANGE_UPDATE", f.fuiUnit)
    else
        pcall(f.UnregisterEvent, f, "UNIT_IN_RANGE_UPDATE")
    end
end
local function RangeEventOn(f) SetRangeEvent(f, true) end
local function RangeEventOff(f) SetRangeEvent(f, false) end

-- Builds a tile on a unit button: bars, texts, icons, highlights, heal overlays, auras and events.
-- f.ctx (set first) gives it an owner of its own; f.noAuras leaves out the aura containers (samples).
local function BuildTile(f, unit)
    local level = f:GetFrameLevel()

    f.Health = K.CreateBar(f, level + 1)
    f.Power = K.CreateBar(f, level + 1)
    if unit == "player" and ns.UnitFrames.AttachFsrSpark then ns.UnitFrames.AttachFsrSpark(f) end

    -- levels as on the unit frames: bars +1, overlays +2 / +3, border +4, text +5, inside auras +6
    f.Border = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.Border:SetAllPoints()
    f.Border:SetFrameLevel(level + 4)

    local overlay = CreateFrame("Frame", nil, f)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(level + 5)
    f.Overlay = overlay
    f.Name = overlay:CreateFontString(nil, "OVERLAY")
    f.Name:SetWordWrap(false)
    f.Level = overlay:CreateFontString(nil, "OVERLAY")
    f.Level:SetFontObject(GameFontNormalSmall)   -- never fontless (the ring styles set its own later)
    f.HealthText = overlay:CreateFontString(nil, "OVERLAY")
    f.PowerText = overlay:CreateFontString(nil, "OVERLAY")
    -- never fontless either: a raid tile made at login is laid out a frame or more later (RF.starting), and
    -- text written before that threw "Font not set" and broke the raid frames
    for _, fs in ipairs({ f.Name, f.HealthText, f.PowerText }) do fs:SetFontObject(GameFontHighlightSmall) end

    f.Separator = overlay:CreateTexture(nil, "ARTWORK")
    f.Separator:SetTexture(K.SEPARATOR_TEXTURE)
    f.Separator:Hide()

    f.Portrait = CreateFrame("Frame", nil, f)
    f.Portrait:SetFrameLevel(level + 1)
    f.Portrait.Tex = f.Portrait:CreateTexture(nil, "ARTWORK")
    f.Portrait.Tex:SetAllPoints()
    f.Portrait:Hide()
    f.PortraitDivider = overlay:CreateTexture(nil, "ARTWORK")
    f.PortraitDivider:SetTexture(K.SEPARATOR_TEXTURE)
    f.PortraitDivider:SetTexCoord(0, 0, 1, 0, 0, 1, 1, 1)
    f.PortraitDivider:Hide()

    f.RaidIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 4)
    f.RaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    f.RaidIcon:Hide()
    f.LeaderIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
    f.LeaderIcon:Hide()
    f.PvPIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
    f.PvPIcon:Hide()
    -- the boss frames' Elite & Rare skull (ctx.classIcon), Addon Style only: the ring
    -- styles show the rank with the ring's dragon
    if f.ctx and f.ctx.classIcon then
        f.ClassIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
        f.ClassIcon:Hide()
    end
    f.RoleIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
    f.RoleIcon:Hide()

    -- the centre icons sit above the inside auras
    local top = CreateFrame("Frame", nil, f)
    top:SetAllPoints()
    top:SetFrameLevel(level + 8)
    f.ReadyIcon = top:CreateTexture(nil, "OVERLAY", nil, 2)
    f.ReadyIcon:Hide()
    f.StatusIcon = top:CreateTexture(nil, "OVERLAY", nil, 1)
    f.StatusIcon:Hide()

    f.Highlight = overlay:CreateTexture(nil, "OVERLAY")
    f.Highlight:SetAllPoints(f.Health)
    f.Highlight:SetColorTexture(1, 1, 1, 0.08)
    f.Highlight:Hide()

    -- the target's highlight: the frame's border again, brightened (its backdrop: LayoutMember)
    local hl = CreateFrame("Frame", nil, f)
    hl:SetPoint("TOPLEFT", f, "TOPLEFT", K.INSET - 1, -K.INSET + 1)
    hl:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -K.INSET + 1, K.INSET - 1)
    hl:SetFrameLevel(level + 5)
    hl.Border = CreateFrame("Frame", nil, hl, "BackdropTemplate")
    hl.Border:SetAllPoints(f.Border)
    -- (the Gamepad UI's second copy: UpdateTarget)
    hl.Border2 = CreateFrame("Frame", nil, hl, "BackdropTemplate")
    hl.Border2:SetAllPoints(f.Border)
    hl.Border2:Hide()
    hl:SetAlpha(0)
    f.TargetHighlight = hl

    -- incoming heals and absorbs (UnitFrames.lua CreateIndicators)
    local clip = CreateFrame("Frame", nil, f.Health)
    clip:SetFrameLevel(f.Health:GetFrameLevel() + 1)
    clip:SetClipsChildren(true)
    local heal = CreateFrame("StatusBar", nil, clip)
    heal:SetStatusBarTexture(K.GetBarTexture(K.HEAL_TEXTURE))
    heal:SetStatusBarColor(K.HEAL_COLOR[1], K.HEAL_COLOR[2], K.HEAL_COLOR[3], K.HEAL_COLOR[4])
    heal:SetMinMaxValues(0, 1)
    heal:SetValue(0)
    local absorb = CreateFrame("StatusBar", nil, clip)
    absorb:SetMinMaxValues(0, 1)
    absorb:SetValue(0)
    f.HealClip, f.HealBar, f.AbsorbBar = clip, heal, absorb
    f.ShieldGlow = K.CreateShieldGlow(f.Health, clip)
    f.OverAbsorb = K.CreateOverAbsorb(f.Health, clip)
    -- Damage Trail: in the heal clip, under the heals (UnitFrames.lua UF.CreateDamageTrail)
    f.DamageTrail = K.CreateDamageTrail(f.Health, clip)
    if CreateUnitHealPredictionCalculator then
        local ok, calc = pcall(CreateUnitHealPredictionCalculator)
        if ok and calc then f.HealCalc = calc end
    end

    if not f.ctx or f.ctx.castbar then
        f.Cast = K.CreateCastBar(f, unit, f.fuiSample)
        f.Cast.isEnabled = function() local st = TS(f); return st and st.castbar and true or false end
    end

    if not f.noAuras then PrecreateAuraContainers(f) end

    f:SetScript("OnEvent", OnMemberEvent)
    f.fuiEvents = {}
    if unit then
        for _, event in ipairs(MEMBER_UNIT_EVENTS) do pcall(f.RegisterUnitEvent, f, event, unit) end
        -- every optional group too until the first layout trims them to the settings (LayoutMember)
        for _, group in ipairs(PF.EVENT_GROUP_ORDER) do PF.SetEventGroup(f, group, true, unit) end
        if f.Cast then for _, event in ipairs(K.CAST_EVENTS) do pcall(f.RegisterUnitEvent, f, event, unit) end end
    end
    f:HookScript("OnShow", RangeEventOn)
    f:HookScript("OnHide", RangeEventOff)
    if f:IsVisible() then RangeEventOn(f) end
    f:HookScript("OnShow", UpdateAll)
end

-- A raid header hands its tiles a new unit (in combat too: no protected calls here)
local function SetTileUnit(f, unit)
    if f.fuiUnit == unit then return end
    f.fuiUnit = unit
    -- (its first unit: the aura groups it held back, ConfigureAuras; they take this unit as they are built)
    if unit and f.auraWait then
        local ok, err = pcall(ConfigureAuras, f)
        if not ok then geterrorhandler()(err) end
    end
    if unit and f.dispelWait then
        local ok, err = pcall(ConfigureDispelHighlight, f)
        if not ok then geterrorhandler()(err) end
    end
    f.lastReady, f.flagKey = nil, nil   -- (the last unit's ready check answer, its flags: UNIT_FLAGS)
    f.unitSetAt = GetTime()   -- drawn in full now (or on its OnShow): the roster pass can skip it
    -- registering an event again replaces its unit (Blizzard's own compact frames switch units the
    -- same way): only a tile left with no unit lets go of them, half the calls on a raid reshuffle
    if unit then
        for _, event in ipairs(MEMBER_UNIT_EVENTS) do pcall(f.RegisterUnitEvent, f, event, unit) end
    else
        for _, event in ipairs(MEMBER_UNIT_EVENTS) do pcall(f.UnregisterEvent, f, event) end
    end
    -- the power, threat and portrait events only as its settings use them (none with no unit)
    PF.SyncTileEvents(f)
    SetRangeEvent(f, f:IsVisible())
    local token = unit or "none"   -- no unit: the containers' own null token
    -- only the containers in use: a hidden one listens to nothing, and takes the unit as it is
    -- shown (ConfigurePosition). This spares re-pointing all ten per tile on a raid reshuffle.
    if f.AuraPos then
        for _, entry in pairs(f.AuraPos) do
            if entry.container:IsShown() then pcall(entry.container.SetUnit, entry.container, token) end
        end
    end
    if f.AuraHighlight then pcall(f.AuraHighlight.container.SetUnit, f.AuraHighlight.container, token) end
    if f.HealSpots and f.HealSpots.container:IsShown() then pcall(f.HealSpots.container.SetUnit, f.HealSpots.container, token) end
    -- a raid header hands out most of 40 units in one script: its tiles are drawn a few a frame (ctx.QueueDraw)
    if unit and f:IsVisible() then
        local queue = f.ctx and f.ctx.QueueDraw
        if queue then queue(f) else UpdateAll(f) end
    end
end

local function CreateMember(index)
    local unit = SLOT_UNITS[index]
    local f = SecureUnitButton("FlareUI_Party" .. index, unit)
    f.index = index
    BuildTile(f, unit)
    members[index] = f
    -- LB + D-pad group targeting in the Gamepad UI (PadGroupTargeting.lua)
    if ns.PadGroupTargeting then ns.PadGroupTargeting.Add(f) end
    return f
end

local function CreatePet(index)
    local owner = members[index]
    local p = SecureUnitButton("FlareUI_PartyPet" .. index, PET_UNITS[index])
    p.owner = owner
    p.index = index
    local level = p:GetFrameLevel()
    p.Health = K.CreateBar(p, level + 1)
    p.Border = CreateFrame("Frame", nil, p, "BackdropTemplate")
    p.Body = CreateFrame("Frame", nil, p)   -- (PF.SlideBody)
    p.Border:SetAllPoints(p.Body)
    p.Border:SetFrameLevel(level + 4)
    local overlay = CreateFrame("Frame", nil, p)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(level + 5)
    p.Name = overlay:CreateFontString(nil, "OVERLAY")
    p.Name:SetJustifyH("LEFT")
    p.Name:SetWordWrap(false)
    p.Highlight = overlay:CreateTexture(nil, "OVERLAY")
    p.Highlight:SetAllPoints(p.Health)
    p.Highlight:SetColorTexture(1, 1, 1, 0.08)
    p.Highlight:Hide()
    -- hidden (no pet, or the holder is): OnShow below repaints it when it comes back
    p:SetScript("OnEvent", function(self, event)
        if not self:IsVisible() then return end
        if event == "UNIT_IN_RANGE_UPDATE" then UpdateRange(self) else UpdatePet(self, true) end
    end)
    for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_NAME_UPDATE", "UNIT_CONNECTION" }) do
        pcall(p.RegisterUnitEvent, p, event, p.fuiUnit)
    end
    p:HookScript("OnShow", RangeEventOn)
    p:HookScript("OnHide", RangeEventOff)
    if p:IsVisible() then RangeEventOn(p) end
    p:HookScript("OnShow", function(self) UpdatePet(self) end)
    LEM:AddSelectionArea(p)
    pets[index] = p
    -- LB + D-pad group targeting reaches the pets too, while Party Pets shows them
    if ns.PadGroupTargeting then ns.PadGroupTargeting.Add(p) end
    return p
end

-- Clicking a member's target targets it too (the frame is a unit button like the others)
local function CreatePartyTarget(index)
    local t = SecureUnitButton("FlareUI_PartyTarget" .. index, TARGET_UNITS[index])
    t.owner = members[index]
    t.index = index
    local level = t:GetFrameLevel()
    t.Health = K.CreateBar(t, level + 1)
    t.Border = CreateFrame("Frame", nil, t, "BackdropTemplate")
    t.Body = CreateFrame("Frame", nil, t)   -- (PF.SlideBody)
    t.Border:SetAllPoints(t.Body)
    t.Border:SetFrameLevel(level + 4)
    local overlay = CreateFrame("Frame", nil, t)
    overlay:SetAllPoints()
    overlay:SetFrameLevel(level + 5)
    t.Name = overlay:CreateFontString(nil, "OVERLAY")
    t.Name:SetJustifyH("LEFT")
    t.Name:SetWordWrap(false)
    t.Highlight = overlay:CreateTexture(nil, "OVERLAY")
    t.Highlight:SetAllPoints(t.Health)
    t.Highlight:SetColorTexture(1, 1, 1, 0.08)
    t.Highlight:Hide()
    t.RaidIcon = overlay:CreateTexture(nil, "OVERLAY", nil, 4)
    t.RaidIcon:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    t.RaidIcon:Hide()
    -- the member picks a new target (your own: PLAYER_TARGET_CHANGED, in OnGlobalEvent)
    -- hidden (no target, or the holder is): the OnShow hook repaints it when it comes back
    t:SetScript("OnEvent", function(self) if self:IsVisible() then UpdatePartyTarget(self) end end)
    if index > 0 then pcall(t.RegisterUnitEvent, t, "UNIT_TARGET", SLOT_UNITS[index]) end
    t:HookScript("OnShow", UpdatePartyTarget)
    LEM:AddSelectionArea(t)
    targets[index] = t
    return t
end

--------------------------------------------------
-- 11. BLIZZARD'S PARTY FRAMES (hidden with HardHide)
--------------------------------------------------
local function HideBlizzardParty()
    if _G.PartyFrame then
        K.HardHide("PartyFrame")
        ns.UnitFrames.GroupQuiet.Park("PartyFrame")
    end
end

--------------------------------------------------
-- 12. EDIT MODE SETTINGS
--------------------------------------------------
local Refresh   -- section 14

-- The defaults of the style in use, for the dialog's reset (FlareUI Style's party frames: its look)
local function StyleDefaults()
    local _, key = S()
    local d = ns.defaults and ns.defaults.profile.unitframes.party
    local base = (d and d[key or "classic"]) or {}
    local ring = key ~= "raid" and ns.UFRing and ns.UFRing.TileDefaults("party")
    if not ring then return base end
    return setmetatable({}, { __index = function(_, k)
        if ring[k] ~= nil then return ring[k] end
        return base[k]
    end })
end

local RebuildSettings   -- the dialog is rebuilt when the style changes

local function BuildSettings()
    local D = StyleDefaults()
    -- the style this list was built for. Edit Mode's reset runs every row of the list it has, Style
    -- first: once Style is back to Classic, the other rows would write Raid Style's defaults into the
    -- Classic setup. The list is rebuilt whenever the style changes, so each row writes to its own
    -- style's setup.
    local _, builtKey = S()
    local function OwnS()
        local party = GetPartyDb()
        if not party then return nil end
        party[builtKey] = party[builtKey] or {}
        return party[builtKey]
    end
    local function getS(key)
        return function()
            local st = S()
            local v = st and st[key]
            if v == nil then return D[key] end
            return v
        end
    end
    local function setS(key)
        return function(layoutName, value)
            local st = OwnS()
            if not st then return end
            -- Width and Height per Edit Mode layout, as Blizzard keeps sizes (ProfileLayout.lua)
            local party = GetPartyDb()
            if PF.LAYOUT_SIZES[key] and party and ns.SetLayoutSize then
                party.layouts = party.layouts or {}
                ns.SetLayoutSize(party.layouts, layoutName or LEM:GetActiveLayoutName() or "Modern", builtKey .. ":" .. key, st, key, value)
            else
                st[key] = value
            end
            Refresh()
        end
    end
    local function getP(key, default)
        return function()
            local party = GetPartyDb()
            local v = party and party[key]
            if v == nil then return default end
            return v
        end
    end
    local function setP(key)
        return function(_, value)
            local party = GetPartyDb()
            if not party then return end
            party[key] = value
            Refresh()
        end
    end
    local function classicOnly() return IsRaidStyle() end
    -- Pets / Party Targets: the place, with its switch kept in step
    local SIDE_PLACES = {
        { text = L["Off"], value = "OFF", isRadio = true },
        { text = L["Below the Frame"], value = "BOTTOM", isRadio = true },
        { text = L["Right of the Frame"], value = "RIGHT", isRadio = true },
        { text = L["Left of the Frame"], value = "LEFT", isRadio = true },
    }
    local function SetPlace(key, switch)
        return function(_, value)
            local party = GetPartyDb()
            if not party then return end
            party[key] = value
            party[switch] = value ~= "OFF"
            Refresh()
            LEM:RefreshFrameSettings(holder)
        end
    end
    local ringPortrait = ns.UFRing and ns.UFRing.Style() ~= "addon"
    -- Show Player: FlareUI Style's party leaves you out by default
    local group = ns.UFRing and ns.UFRing.TileDefaults("partyGroup")
    local showPlayerDefault = true
    if group and group.showPlayer ~= nil then showPlayerDefault = group.showPlayer end

    local Section, settings = K.EditSections()

    Section("Party", {
        { name = L["Party Style"], kind = LEM.SettingType.Dropdown, default = "classic", revertFirst = true,
          values = { { text = L["Classic"], value = "classic", isRadio = true }, { text = L["Raid Style"], value = "raid", isRadio = true } },
          desc = L["Classic: the player frame's look. Raid Style: compact tiles with the auras inside. Each style keeps its own settings."],
          get = getP("style", "classic"),
          set = function(_, value)
              local party = GetPartyDb()
              if not party then return end
              party.style = value
              Refresh()
              RebuildSettings()
          end },
        { name = L["Orientation"], kind = LEM.SettingType.Dropdown, default = "VERTICAL",
          values = { { text = L["Vertical"], value = "VERTICAL", isRadio = true }, { text = L["Horizontal"], value = "HORIZONTAL", isRadio = true } },
          get = getP("orientation", "VERTICAL"),
          set = function(layoutName, value) setP("orientation")(layoutName, value); LEM:RefreshFrameSettings(holder) end },
        -- in a row, Down / Up read as Right / Left
        { name = L["Growth"], kind = LEM.SettingType.Dropdown, default = "DOWN",
          values = function()
              -- (Centre in a row only: PF.Centred)
              if Horizontal() then
                  return { { text = L["Right"], value = "DOWN", isRadio = true }, { text = L["Centre"], value = "CENTER", isRadio = true },
                      { text = L["Left"], value = "UP", isRadio = true } }
              end
              return { { text = L["Down"], value = "DOWN", isRadio = true }, { text = L["Up"], value = "UP", isRadio = true } }
          end,
          desc = L["Which way the frames go from the first member."],
          -- (a Centre saved in a row reads as Down in a column, as it lays out)
          get = function(...)
              local v = getP("grow", "DOWN")(...)
              if v == "CENTER" and not Horizontal() then return "DOWN" end
              return v
          end, set = setP("grow") },
        -- ("Frame Gap", as on the raid and boss frames; found by "Spacing" too)
        { name = L["Frame Gap"], search = L["Spacing"], kind = LEM.SettingType.Slider, default = D.spacing, minValue = 0, maxValue = 80, valueStep = 1,
          -- (Raid Style: between the bars, migrated first: PF.Gap)
          get = function() local st, key = S(); if st then PF.Gap(st, key) end; return getS("spacing")() end,
          set = setS("spacing"),
          desc = L["The gap between the frames. In Raid Style it's between the bars: 0 makes them touch. Each style keeps its own."] },
        { name = L["Sort by Role"], kind = LEM.SettingType.Checkbox, default = true, get = getP("sortByRole", true), set = setP("sortByRole"),
          desc = L["Tanks first, then healers, then damage dealers. A change during combat is applied when the fight ends."] },
        { name = L["Show Player"], kind = LEM.SettingType.Checkbox, default = showPlayerDefault, get = getP("showPlayer", showPlayerDefault),
          set = function(layoutName, value)
              setP("showPlayer")(layoutName, value)
              -- Show When Solo shows your own frame: off with it
              if not value then local party = GetPartyDb(); if party then party.showSolo = false end end
              LEM:RefreshFrameSettings(holder)
              if ns.UnitFrames.RefreshPartyHide then ns.UnitFrames:RefreshPartyHide() end
          end,
          desc = L["Your own frame first, with the party."] },
        { name = L["Show When Solo"], kind = LEM.SettingType.Checkbox, default = false,
          get = getP("showSolo", false),
          -- (Refresh applies the visibility)
          set = setP("showSolo"),
          -- only with Show Player, as Hide Player Frame in a Party: without it, your own frame could vanish
          hidden = function() return not getP("showPlayer", showPlayerDefault)() end,
          desc = L["Your party frame shows even when you're not in a group, so you can click-cast on yourself."] },
        { name = L["Show Player Frame in a Party"], kind = LEM.SettingType.Checkbox, default = true,   -- (saved the other way round: hidePlayerInParty)
          get = function(...) return not getP("hidePlayerInParty", false)(...) end,
          set = function(_, value)
              local party = GetPartyDb()
              if not party then return end
              party.hidePlayerInParty = not value
              if ns.UnitFrames.RefreshPartyHide then ns.UnitFrames:RefreshPartyHide() end
          end,
          hidden = function() return not getP("showPlayer", showPlayerDefault)() end,
          desc = L["Your player and pet frames stay shown while you're in a party. Off: they hide in a party and come back solo and in a raid. Your frame in the party has the same right-click menu, and your pet's happiness."] },
    })

    -- Forever Style (classic look): the plate keeps Blizzard's proportions; Scale sizes it
    local function onPlate() return PlateStyle() and not IsRaidStyle() end
    local function textStyle() return IsRaidStyle() and "partytile" or onPlate() and "plate" or "plain" end   -- (as PF.SlotStyle)
    -- the frame's own rows: Size and Text here, Behaviour after Look (Core.lua ns.SplitFrameItems)
    local frameItems = {
        { name = L["Scale"], kind = LEM.SettingType.Slider, default = ns.UFRing and ns.UFRing.PlateDefaultScale("party") or 100,
          minValue = 75, maxValue = 250, valueStep = 5, formatter = function(value) return value end,   -- plain: "100%" clips the value box
          get = function() local st = S(); return st and st.plateScale or (ns.UFRing and ns.UFRing.PlateDefaultScale("party")) or 100 end,
          set = function(layoutName, value)
              -- (a reset that just switched from Raid Style must not size the Classic plate)
              if not onPlate() or builtKey == "raid" then return end
              -- saved for this Edit Mode layout (ProfileLayout.lua)
              local party, st = GetPartyDb(), OwnS()
              if party and st and ns.SetLayoutPlateScale then
                  party.layouts = party.layouts or {}
                  ns.SetLayoutPlateScale(party.layouts, layoutName or LEM:GetActiveLayoutName() or "Modern", "scale",
                      st, value, ns.UFRing.PlateDefaultScale("party"))
              else
                  ns.UFRing.ApplyPlateScale(st, value)
              end
              Refresh()
          end,
          hidden = function() return not onPlate() end,
          desc = L["Each Edit Mode layout keeps its own Scale."] },
        { name = L["Width"], kind = LEM.SettingType.Slider, default = D.width, minValue = 60, maxValue = 400, valueStep = 1, get = getS("width"), set = setS("width") },
        { name = L["Height"], kind = LEM.SettingType.Slider, default = D.height, minValue = 20, maxValue = 120, valueStep = 1, get = getS("height"), set = setS("height"),
          hidden = onPlate },
        -- Portrait Scale (FlareUI Style, as on the unit frames): the ring in proportion, apart from the height
        { name = L["Portrait Scale"], kind = LEM.SettingType.Slider, default = 100, minValue = 50, maxValue = 150, valueStep = 5,
          formatter = function(value) return value end,
          get = function() return getS("portraitScale")() or 100 end, set = setS("portraitScale"),
          hidden = function() return not (ns.UFRing and ns.UFRing.Style() == "flareui" and not IsRaidStyle()) end,
          desc = L["The portrait ring in percent of its usual size. It keeps its shape, and the frame keeps its height."] },
        { name = L["Power Height"], search = L["Power Bar Height"], kind = LEM.SettingType.Slider, default = D.powerHeight, minValue = 0, maxValue = 30, valueStep = 1,
          get = getS("powerHeight"), set = setS("powerHeight"), formatter = function(value) return value == 0 and _G.OFF or value end,
          hidden = onPlate },
        K.PlatePowerSetting(function() local st = S(); return st and st.platePower end,
            function(value)
                -- (Edit Mode's reset runs hidden settings too)
                local st = OwnS()
                if not onPlate() or builtKey == "raid" or not st then return end
                st.platePower = value
                Refresh()
            end, onPlate),
        -- (every style, as on the raid frames)
        { name = L["Only Mana Power Bars"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return getS("powerManaOnly")() and true or false end, set = setS("powerManaOnly"),
          desc = L["Power bars only for classes that use mana. Warriors and rogues get the room for health instead."] },
        -- the ring always holds a portrait (no None; 2D by default)
        -- "3d" is the stored name of the 2D picture (kept for saved setups)
        { name = L["Portrait"], kind = LEM.SettingType.Dropdown, default = ringPortrait and "3d" or D.portrait or "none",
          values = ringPortrait and { { text = L["2D"], value = "3d", isRadio = true }, { text = L["Class Icon"], value = "class", isRadio = true } }
              or { { text = L["None"], value = "none", isRadio = true }, { text = L["2D"], value = "3d", isRadio = true }, { text = L["Class Icon"], value = "class", isRadio = true } },
          get = function()
              local v = getS("portrait")()
              if v == "model" then return "3d" end   -- a saved 3D model setting reads as 2D
              if ringPortrait and (v == nil or v == "none") then return "3d" end
              return v
          end,
          set = setS("portrait"), hidden = classicOnly },
        -- the unit frames' Left / Middle / Right slots, in both styles (an old choice converts
        -- once, BarText.lua BT.Slots). Raid Style's hold no name: it sits on top of the tile.
        ns.BarText.Setting({ name = L["Health Text"], bar = "health", unit = "party", db = function() return (S()) end,
            changed = function() Refresh() end, style = textStyle }),
        ns.BarText.Setting({ name = L["Power Text"], bar = "power", unit = "party", db = function() return (S()) end,
            changed = function() Refresh() end, style = textStyle }),
        -- Name Above Frames (BarText.lua): Classic tiles, not Raid Style nor Forever Style's plate
        ns.NameAbove.Setting({ db = function() return (S()) end, changed = function() Refresh() end,
            hidden = function() return IsRaidStyle() or onPlate() end }),
        -- (Classic off the plate: the name is a Health Text pick)
        -- (Raid Style only: one dropdown, Off and which name. Forever Style's name box has no name
        -- options: it always shows the full name, as Blizzard's)
        ns.BarText.ShowNameSetting({ db = function() return (S()) end, changed = function() Refresh() end,
            hidden = function() return not IsRaidStyle() end,
            first = function() return IsRaidStyle() and ns.BarText.OldFirstOnly() end }),
        { name = L["Show Level"], kind = LEM.SettingType.Checkbox, default = D.showLevel ~= false, get = getS("showLevel"), set = setS("showLevel") },
        K.ValuesOnHoverSetting(getS("valuesOnHover"), setS("valuesOnHover")),
        -- not on Forever Style's plate, nor Raid Style (its name sits on top of the tile)
        K.TwoLineSetting(getS("twoLineText"), setS("twoLineText"), function() return onPlate() or IsRaidStyle() end),
        -- Level Disc Scale (per frame): the ring styles' level disc, with Show Level on
        { name = L["Level Disc Scale"], kind = LEM.SettingType.Slider, default = 100, minValue = 50, maxValue = 100, valueStep = 5,
          formatter = function(value) return value end,   -- plain: "100%" clips the value box
          get = function() local v = getS("levelSize")(); return math.floor((tonumber(v) or 1) * 100 + 0.5) end,
          set = function(layoutName, value) setS("levelSize")(layoutName, value ~= 100 and value / 100 or nil) end,
          hidden = function() return not (ns.UFRing and ns.UFRing.Style() ~= "addon" and not IsRaidStyle()) or not (getS("showLevel")() ~= false) end },
        -- (in Frame: it changes how the frame behaves, not how it looks)
        { name = L["Range Check"], kind = LEM.SettingType.Checkbox, default = true,
          desc = L["The frame fades while the unit is out of range."],
          get = function() return getS("rangeCheck")() ~= false end, set = setS("rangeCheck") },
        -- Behaviour; the pets and party targets follow it
        K.HealthColorSetting(getS("healthColor"), setS("healthColor")),
    }
    local sizeItems, textItems, behaviourItems = ns.SplitFrameItems(frameItems)
    Section("Size", sizeItems)
    Section("Text", textItems)

    -- buffs, debuffs and dispel icons never share a place: clashing places grey out
    local AURA_FIELDS = { "buffs", "debuffs", "dispels" }
    local PARTY_PLACES = PF.AuraPlaces("LEFT")
    local function Place(field)
        return function(_, rootDescription, data)
            local st = S()
            for i, p in ipairs(PARTY_PLACES) do
                -- Dispel Icons: the grid on the portrait (Raid Style: the health bar's middle), right after Off
                if i == 2 and field == "dispels" then
                    rootDescription:CreateRadio(IsRaidStyle() and L["Centre of the Health Bar"] or L["On the Portrait"],
                        function(value) local now = S(); return now and now.dispels == value end,
                        function(value) data.set(nil, value) end, "PORTRAIT")
                end
                -- (Forever Style's plate: no inside places; the centre places are Raid Style's)
                if not (PlateStyle() and not IsRaidStyle() and IsInsidePlace(p.value))
                    and not (PLACE_EDGE[p.value] == "insideMiddle" and not IsRaidStyle()) then
                    local radio = rootDescription:CreateRadio(p.text,
                        function(value) local now = S(); return now and now[field] == value end,
                        function(value) data.set(nil, value) end, p.value)
                    if st and radio.SetEnabled then
                        for _, other in ipairs(AURA_FIELDS) do
                            -- (Buffs and Debuffs stack: PF.AuraStack; Dispel Icons never share a place)
                            local stacks = (field == "buffs" and other == "debuffs") or (field == "debuffs" and other == "buffs")
                            if other ~= field and not stacks and PlacesClash(p.value, st[other]) then radio:SetEnabled(false) end
                        end
                    end
                end
            end
        end
    end
    local overheal, overhealTexture = PF.OverhealSettings(getS, setS)
    Section("Look", {
        { name = L["Bar Texture"], kind = LEM.SettingType.Dropdown, default = D.texture, values = K.BuildTextureValues(),
          get = getS("texture"), set = setS("texture") },
        { name = L["Border"], kind = LEM.SettingType.Dropdown, default = D.border, values = K.BuildBorderValues(false),
          -- (off Forever's plate in every style: Raid Style tiles too)
          get = getS("border"), set = setS("border"), hidden = onPlate },
        { name = L["Absorb Texture"], kind = LEM.SettingType.Dropdown, default = D.absorbTexture, values = K.BuildAbsorbValues(),
          get = getS("absorbTexture"), set = setS("absorbTexture"),
          desc = L["The texture of the shield (absorb) over the health bar."] },
        (function()
            local item = K.BgOpacitySetting(K.BAR_BG_OPACITY,
                function() local v = getS("bgOpacity")(); if v == nil then return K.BAR_BG_OPACITY end; return v end,
                setS("bgOpacity"))
            item.hidden = onPlate
            return item
        end)(),
        K.ClassColorSetting(function() return ns.ClassColorsOn(S()) end, setS("classColor")),
        -- Forever Style plate: a player's name box in the class colour even with Class Colours
        -- off (UnitFramesRing UpdatePlate; off: the name box follows Class Colours)
        { name = L["Class Colour Name Box"], kind = LEM.SettingType.Checkbox, default = false,
          desc = L["Shows a player's name box in their class colour, even with Class Colours off."],
          hidden = function() return not onPlate() end,
          get = function() return getS("nameBoxClass")() or false end, set = setS("nameBoxClass") },
        K.SmoothBarsSetting(getS("smoothBars"), setS("smoothBars")),
        -- (per style, off)
        K.BarEdgeGlowSetting(getS("barEdgeGlow"), setS("barEdgeGlow")),
        K.DamageTrailSetting(getS("damageTrail"), setS("damageTrail")),
        overheal, overhealTexture,
        -- Threat Glow: in Look, right after Class Colours (Core.lua order)
        { name = L["Threat Glow"], kind = LEM.SettingType.Checkbox, default = true,
          -- (raid style: steady, and the health bar warns by role, PF.ThreatWarns)
          desc = L["The border shows the threat colour while this member has aggro. Raid Style keeps it lit and flashes the health bar: tanks about to lose aggro, others about to pull it."],
          get = function() return getS("threatGlow")() ~= false end, set = setS("threatGlow") },
    })
    Section("Behaviour", behaviourItems)

    local function noCast() return not getS("castbar")() end
    Section("Cast Bar", {
        { name = L["Cast Bar"], kind = LEM.SettingType.Checkbox, default = D.castbar or false, get = getS("castbar"),
          set = function(layoutName, value) setS("castbar")(layoutName, value); LEM:RefreshFrameSettings(holder) end },
        { name = L["Bar Texture"], canon = "Cast Bar Texture", search = L["Cast Bar Texture"], kind = LEM.SettingType.Dropdown, default = D.castTexture, values = K.BuildTextureValues(),
          get = getS("castTexture"), set = setS("castTexture"), hidden = noCast, },
        { name = L["Border"], canon = "Cast Bar Border", search = L["Cast Bar Border"], kind = LEM.SettingType.Dropdown, default = D.castBorderTexture, values = K.BuildBorderValues(true),
          get = getS("castBorderTexture"), set = setS("castBorderTexture"),
          hidden = function() return noCast() or onPlate() end,
          desc = L["The cast bar's border. Frame Border matches the frame's own border."] },
        { name = L["Height"], canon = "Cast Bar Height", search = L["Cast Bar Height"], kind = LEM.SettingType.Slider, default = D.castHeight, minValue = 8, maxValue = 40, valueStep = 1,
          get = getS("castHeight"), set = setS("castHeight"), hidden = noCast },
        -- Above or Below, as the boss and flag carrier frames; the auras on that side move past it
        { name = L["Position"], canon = "Cast Bar Position", search = L["Cast Bar Position"], kind = LEM.SettingType.Dropdown, default = "BOTTOM",
          values = { { text = L["Above"], value = "TOP", isRadio = true }, { text = L["Below"], value = "BOTTOM", isRadio = true } },
          get = function() return getS("castbarPosition")() or "BOTTOM" end, set = setS("castbarPosition"), hidden = noCast },
        (function()
            -- the cast bar's own Background (as on the unit frames); unset, the frame's
            local item = K.BgOpacitySetting(K.BAR_BG_OPACITY,
                function() local v = getS("castBgOpacity")(); if v == nil then v = getS("bgOpacity")() end; if v == nil then return K.BAR_BG_OPACITY end; return v end,
                setS("castBgOpacity"))
            item.canon, item.search, item.hidden = "Cast Bar Background", L["Cast Bar Background"], noCast
            return item
        end)(),
        { name = L["Show Icon"], kind = LEM.SettingType.Checkbox, default = true,
          get = function() return getS("castIcon")() ~= false end,
          set = function(layoutName, value) setS("castIcon")(layoutName, value and true or false) end,
          hidden = noCast,
          desc = L["The spell's icon, left of the bar."] },
        { name = L["Show Spell Timer"], kind = LEM.SettingType.Checkbox, default = true,
          get = function() return getS("castTimer")() ~= false end,
          set = function(layoutName, value) setS("castTimer")(layoutName, value and true or false) end,
          hidden = noCast,
          desc = L["The time left, at the right end of the bar."] },
        ns.UnitFrames.CastCenterSetting(function() return { castCenter = getS("castCenter")() } end, setS("castCenter"), noCast),
        { name = L["Edge Glow"], kind = LEM.SettingType.Checkbox, default = ns.CastGlowDefault(),
          get = function() return ns.CastGlowOn(getS("castGlow")()) end,
          set = function(layoutName, value) setS("castGlow")(layoutName, value and true or false) end,
          hidden = noCast, desc = L["A bright edge at the front of the cast, as on Blizzard's cast bars."] },
    })

    Section("Auras", ns.AuraOrder.With({
        { name = L["Buffs"], kind = LEM.SettingType.Dropdown, default = D.buffs, values = PARTY_PLACES, generator = Place("buffs"),
          get = getS("buffs"), set = PF.StackSetter("buffs", S, setS("buffs")),
          desc = L["Buffs as Blizzard's raid frames pick them: mostly your own heals over time and buffs."] },
        { name = L["Debuffs"], kind = LEM.SettingType.Dropdown, default = D.debuffs, values = PARTY_PLACES, generator = Place("debuffs"),
          get = getS("debuffs"), set = PF.StackSetter("debuffs", S, setS("debuffs")),
          desc = L["Debuffs as Blizzard's raid frames pick them: boss and role debuffs, priority debuffs, and the ones you can dispel."] },
        K.HideBuffsSetting("OFF", function() return getS("hideBuffs")() or "OFF" end, setS("hideBuffs")),
        K.HideDebuffsSetting("OFF", function() return getS("hideDebuffs")() or "OFF" end, setS("hideDebuffs")),
        PF.DispelHighlightSetting(D.dispelHighlight, getS("dispelHighlight"), setS("dispelHighlight")),
        { name = L["Buff Size"], kind = LEM.SettingType.Slider, default = D.auraSize, minValue = 8, maxValue = 48, valueStep = 1,
          get = function() return ns.AuraSize(S(), false, D.auraSize) end, set = setS("buffSize") },
        { name = L["Debuff Size"], kind = LEM.SettingType.Slider, default = D.auraSize, minValue = 8, maxValue = 48, valueStep = 1,
          get = function() return ns.AuraSize(S(), true, D.auraSize) end, set = setS("debuffSize") },
        PF.AmountSetting(getS, setS, false),
        PF.PerRowSetting(function() return (S()) end, function() return _G.FlareUI_Party1 end, setS, false),
        PF.AmountSetting(getS, setS, true),
        PF.PerRowSetting(function() return (S()) end, function() return _G.FlareUI_Party1 end, setS, true),
        { name = L["Only My Buffs"], kind = LEM.SettingType.Checkbox, default = true,
          get = function() return getS("onlyMyBuffs")() ~= false end, set = setS("onlyMyBuffs"),
          desc = L["Only the buffs you cast (your heals over time, your blessings). Off: everyone's buffs."] },
        { name = L["Only Dispellable Debuffs"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return getS("dispellableOnly")() and true or false end, set = setS("dispellableOnly"),
          desc = L["Only the debuffs you can dispel, plus boss debuffs and other important ones, as on Blizzard's raid frames."] },
        -- a dispel icon per type you can dispel, on the portrait (or the health bar's middle)
        -- a place in both styles, as the buffs and debuffs: the portrait grid (default) or a line
        -- anywhere else
        { name = L["Dispel Icons"], kind = LEM.SettingType.Dropdown, default = D.dispels, generator = Place("dispels"),
          values = (function()
              local list = { PARTY_PLACES[1], { text = L["On the Portrait"], value = "PORTRAIT", isRadio = true } }
              for i = 2, #PARTY_PLACES do list[#list + 1] = PARTY_PLACES[i] end
              return list
          end)(),
          get = getS("dispels"), set = setS("dispels"),
          desc = L["An icon for each debuff type you can dispel. On the Portrait puts them two to a row in its middle (without a portrait, or in Raid Style, in the middle of the health bar). Anywhere else they line up."] },
    }, getS, setS))

    Section("Heal Spots", PF.SpotSettings(getS, setS, onPlate, function() return members[1] end))

    -- one switch per icon; where they sit is fixed
    local iconItems = {}
    for _, key in ipairs(ICON_ORDER) do
        iconItems[#iconItems + 1] = { name = ICON_LABELS[key], kind = LEM.SettingType.Checkbox, default = not PF.ICON_OFF[key],
            get = function() return IconShown(key) end,
            set = function(_, value)
                local store = IconStore(key, true)
                if not store then return end
                store.shown = value
                Refresh()
            end }
    end
    Section("Icons", iconItems)

    -- the pets' and the members' targets' frames in one section, always there: where each shows (Pets,
    -- Party Targets), then their size and border while on
    local function noPets() return not getP("pets", false)() end
    local function noTargets() return not getP("targets", false)() end
    Section("Pets & Targets", {
        { name = L["Pets"], kind = LEM.SettingType.Dropdown, default = "OFF", values = SIDE_PLACES,
          get = PetPlace, set = SetPlace("petPlace", "pets"),
          desc = L["A small frame for each pet: under its owner, or beside it."] },
        { name = L["Party Targets"], kind = LEM.SettingType.Dropdown, default = "OFF", values = SIDE_PLACES,
          get = TargetPlace, set = SetPlace("targetPlace", "targets"),
          desc = L["What each member is targeting, in a small frame under theirs or beside it. Click one to target it too."] },
        { name = L["Pet Frame Width"], kind = LEM.SettingType.Slider, default = D.petWidth, minValue = 40, maxValue = 300, valueStep = 1,
          get = getS("petWidth"), set = setS("petWidth"), hidden = noPets },
        { name = L["Pet Frame Height"], kind = LEM.SettingType.Slider, default = D.petHeight, minValue = 10, maxValue = 40, valueStep = 1,
          get = getS("petHeight"), set = setS("petHeight"), hidden = noPets },
        { name = L["Pet Border"], kind = LEM.SettingType.Dropdown, default = D.petBorder, values = K.BuildBorderValues(false),
          get = getS("petBorder"), set = setS("petBorder"), hidden = noPets },
        { name = L["Target Frame Width"], kind = LEM.SettingType.Slider, default = D.targetWidth, minValue = 40, maxValue = 300, valueStep = 1,
          get = getS("targetWidth"), set = setS("targetWidth"), hidden = noTargets },
        { name = L["Target Frame Height"], kind = LEM.SettingType.Slider, default = D.targetHeight, minValue = 12, maxValue = 60, valueStep = 1,
          get = getS("targetHeight"), set = setS("targetHeight"), hidden = noTargets },
        { name = L["Target Border"], kind = LEM.SettingType.Dropdown, default = D.targetBorder, values = K.BuildBorderValues(false),
          get = getS("targetBorder"), set = setS("targetBorder"), hidden = noTargets },
        { name = L["Show Target Markers"], kind = LEM.SettingType.Checkbox, default = false,
          get = function() return getS("targetMarkers")() == true end, set = setS("targetMarkers"), hidden = noTargets,
          desc = L["The raid marker of what each member is targeting, on the right edge of its frame."] },
    })
    -- last: Visibility, the fade speeds and Faded Opacity, as on the unit frames (Visibility.lua)
    if ns.Visibility and ns.Visibility.GroupFrameSettings then
        Section("Fading", ns.Visibility:GroupFrameSettings("party"))
    end
    return settings
end

RebuildSettings = function()
    -- (a Reset Settings in Edit Mode rebuilds once, after its last setting: LEM:Defer)
    if LEM:Defer(RebuildSettings) then return end
    if not holder then return end
    LEM:AddFrameSettings(holder, function() return BuildSettings() end)
    C_Timer.After(0, function() if holder then LEM:RefreshFrameSettings(holder) end end)
end

--------------------------------------------------
-- 13. PUBLIC
--------------------------------------------------
-- A member's target sends no health events: the shown ones are re-read while Party Targets is on
local targetTicker
local function UpdateTargetTicker()
    local on = GetPartyDb().targets
    if on and not targetTicker then
        targetTicker = C_Timer.NewTicker(TARGET_INTERVAL, function()
            if not (holder and holder:IsShown()) or IsEditing() then return end
            for i = 0, MAX_MEMBERS do
                local t = targets[i]
                if t and t:IsShown() then UpdatePartyTarget(t) end
            end
        end)
    elseif not on and targetTicker then
        targetTicker:Cancel()
        targetTicker = nil
    end
end

Refresh = function()
    -- (a Reset Settings in Edit Mode runs this once, after its last setting: LEM:Defer)
    if LEM:Defer(Refresh) then return end
    if not holder then return end
    -- the tiles' optional events follow a setting at once, also when a fight holds the layout back
    for i = 0, MAX_MEMBERS do PF.SyncTileEvents(members[i]) end
    if InCombatLockdown() then pendingLayout = true return end
    pendingLayout = false
    for i = 0, MAX_MEMBERS do
        local f = members[i]
        local ok, err = pcall(LayoutMember, f)
        if not ok then geterrorhandler()(err) end
        if pets[i] then pcall(LayoutPet, pets[i]) end
        if targets[i] then pcall(LayoutTarget, targets[i]) end
    end
    LayoutHolder()
    ApplyPosition()
    ApplyVisibility()
    for i = 0, MAX_MEMBERS do
        UpdateAll(members[i])
        if pets[i] then UpdatePet(pets[i]) end
        if targets[i] and targets[i]:IsShown() then UpdatePartyTarget(targets[i]) end
    end
    UpdateTargetTicker()
end

function PF:Refresh()
    Refresh()
end

-- The tile kit (RaidFrames.lua and BossFrames.lua build their tiles with it). A tile's owner sets f.ctx:
--   Settings()     the tile settings (the party style's keys, plus auraMax and auraPerRow)
--   PreviewData(f) the sample shown in Edit Mode
--   ReadyHold()    true while a finished ready check's results stay up
--   classic        the classic look (else Raid-Style); mirror: laid out as the target frame
--   hostile        enemy units: their buffs and the player's debuffs, no range fading
--   castbar        the tile has a cast bar
PF.Tile = {
    Build = BuildTile, SetUnit = SetTileUnit, Layout = LayoutMember, UpdateAll = UpdateAll,
    UpdateRange = UpdateRange, UpdateTarget = UpdateTarget, UpdateRaidIcon = UpdateRaidIcon,
    UpdateLeader = UpdateLeader, UpdateRole = UpdateRole, UpdatePower = UpdatePower, UpdateName = UpdateName,
    UpdateReadyCheck = UpdateReadyCheck, UpdateStatus = UpdateStatus, UpdateThreat = UpdateThreat,
    OnEnter = OnEnter, OnLeave = OnLeave, ICON_ORDER = ICON_ORDER, ICON_LABELS = ICON_LABELS,
    PlacesClash = PlacesClash, ABOVE_PLACES = ABOVE_PLACES, BELOW_PLACES = BELOW_PLACES,
    IconShown = IconShown, IconStore = IconStore, LanesExtent = LanesExtent, AuraFit = AuraFit,
}

-- A settings preview's sample tile: a plain button with no unit, mouse or auras, built and laid
-- out by the tile kit, showing the Edit Mode sample. ctx: the owner's (raid, boss), or nil for the
-- party; index: the party sample's place (PREVIEW)
function PF.SampleTile(parent, ctx, sample, index)
    local f = CreateFrame("Button", nil, parent, "BackdropTemplate")
    f.ctx, f.sample, f.index = ctx, sample, index
    f.noAuras, f.fuiSample = true, true
    BuildTile(f, nil)
    f:EnableMouse(false)
    f:SetScript("OnEnter", nil)
    f:SetScript("OnLeave", nil)
    return f
end
function PF.DrawSampleTile(f)
    LayoutMember(f)
    f.fuiLaid = true
    UpdateAll(f)
    f:Show()
    return f:GetWidth(), f:GetHeight()
end

-- The aura places for a dropdown, without one (the party frames have no Left of the Frame, the
-- boss frames no Right of the Frame: that side faces the screen's edge)
function PF.AuraPlaces(without)
    local list = {}
    for _, p in ipairs(AURA_POSITION_VALUES) do
        if p.value ~= without then list[#list + 1] = p end
    end
    return list
end

function PF:ShouldLoad()
    local db = K and K.GetDb()
    return db and db.enabled and db.party and db.party.enabled and true or false
end

-- Range comes from UNIT_IN_RANGE_UPDATE; every second the shown frames re-check it (in case an event
-- was missed) and their aura reach, which has no event
local rangeTicker
local function StartRangeTicker()
    if rangeTicker then return end
    rangeTicker = C_Timer.NewTicker(RANGE_INTERVAL, function()
        if not (holder and holder:IsShown()) or IsEditing() then return end
        for i = 1, MAX_MEMBERS do
            local f = members[i]
            if f and f:IsShown() then UpdateRange(f) end
        end
        -- the pets too, your own among them (index 0)
        for i = 0, MAX_MEMBERS do
            local p = pets[i]
            if p and p:IsVisible() then UpdateRange(p) end
        end
    end)
end

-- The roster pass, once for a burst of GROUP_ROSTER_UPDATE (a raid sends it many times a second as it forms;
-- each one drew every tile in full). Another player behind a tile (or one whose GUID can't be read, or a tile
-- never drawn): drawn in full. The same player: only what a roster change can bring them (leader or
-- assistant, role, and the threat flash and power bar that follow the role), as the raid's pass
-- (RaidFrames.lua RF.RosterTile)
function PF.RosterPass()
    PF.rosterPending = nil
    if IsEditing() then return end
    for i = 0, MAX_MEMBERS do
        local f = members[i]
        if f and f:IsVisible() then
            local drawn = f.paintedGUID
            local guid = drawn and f.fuiUnit and UnitGUID(f.fuiUnit)
            if drawn and canaccessvalue(guid) and guid == drawn then
                UpdateLeader(f)
                UpdateRole(f)
                UpdateThreat(f)
                UpdatePower(f)
            else
                UpdateAll(f)
            end
        end
    end
end

function PF:OnGlobalEvent(event, ...)
    if event == "PLAYER_REGEN_ENABLED" then
        if pendingLayout then Refresh() end
        return
    end
    if IsEditing() then return end
    -- only the party's own pets concern these frames (in a raid every raid pet sends UNIT_PET)
    if event == "UNIT_PET" then
        local unit = ...
        if canaccessvalue(unit) then
            local ours = false
            for i = 0, MAX_MEMBERS do if SLOT_UNITS[i] == unit then ours = true break end end
            if not ours then return end
        end
    end
    -- a new member or role re-places the frames (after combat when in one). While the holder is
    -- hidden (solo, in a raid) that waits for its OnShow (see Init).
    local party = GetPartyDb()
    if ((event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED") and party.sortByRole)
        or ((event == "GROUP_ROSTER_UPDATE" or event == "UNIT_PET") and party.pets) then
        if holder:IsShown() or InCombatLockdown() then
            LayoutHolder()
        else
            holder.layoutStale = true
        end
    end
    if event == "READY_CHECK_FINISHED" then
        if readyCheckHold then readyCheckHold:Cancel() end
        readyCheckHold = C_Timer.NewTimer(READY_CHECK_HOLD, function()
            readyCheckHold = nil
            for i = 0, MAX_MEMBERS do if members[i] then members[i].lastReady = nil; UpdateReadyCheck(members[i]) end end
        end)
    elseif event == "READY_CHECK" then
        if readyCheckHold then readyCheckHold:Cancel(); readyCheckHold = nil end
        for i = 0, MAX_MEMBERS do if members[i] then members[i].lastReady = nil end end   -- (the last check's answers)
    end
    -- (the members' roster pass: next frame, once for the burst)
    if event == "GROUP_ROSTER_UPDATE" and not PF.rosterPending then
        PF.rosterPending = true
        C_Timer.After(0, PF.RosterPass)
    end
    local own = targets[0]
    if event == "PLAYER_TARGET_CHANGED" and own and own:IsShown() then UpdatePartyTarget(own) end
    if event == "RAID_TARGET_UPDATE" and not IsEditing() then
        for i = 0, MAX_MEMBERS do
            local t = targets[i]
            if t and t:IsVisible() then PF.UpdateTargetMarker(t) end
        end
    end
    for i = 0, MAX_MEMBERS do
        local f = members[i]
        if f and f:IsVisible() then
            if event == "PLAYER_TARGET_CHANGED" then
                UpdateTarget(f)
            elseif event == "RAID_TARGET_UPDATE" then
                UpdateRaidIcon(f)
            elseif event == "READY_CHECK" or event == "READY_CHECK_CONFIRM" or event == "READY_CHECK_FINISHED" then
                UpdateReadyCheck(f)
            elseif event == "INCOMING_SUMMON_CHANGED" or event == "INCOMING_RESURRECT_CHANGED" then
                UpdateStatus(f)
            elseif event == "PARTY_LEADER_CHANGED" then
                UpdateLeader(f)
            elseif event == "PORTRAITS_UPDATED" then
                UpdatePortrait(f)
            elseif event == "PLAYER_ROLES_ASSIGNED" then
                UpdateRole(f)
                UpdatePower(f)
                UpdateThreat(f)   -- (raid style: who flashes for what follows the role)
            elseif event ~= "UNIT_PET" and event ~= "GROUP_ROSTER_UPDATE" then   -- (that one: PF.RosterPass)
                UpdateAll(f)
            end
        end
        -- a pet under a hidden holder is repainted by its OnShow instead
        local p = pets[i]
        if p and p:IsVisible() and (event == "GROUP_ROSTER_UPDATE" or event == "UNIT_PET" or event == "PLAYER_ENTERING_WORLD") then
            UpdatePet(p)
        end
    end
end

local GLOBAL_EVENTS = {
    "GROUP_ROSTER_UPDATE", "PARTY_LEADER_CHANGED", "RAID_TARGET_UPDATE", "PLAYER_TARGET_CHANGED",
    "PLAYER_ROLES_ASSIGNED", "READY_CHECK", "READY_CHECK_CONFIRM", "READY_CHECK_FINISHED",
    "INCOMING_SUMMON_CHANGED", "INCOMING_RESURRECT_CHANGED", "PLAYER_ENTERING_WORLD", "UNIT_PET",
    "PLAYER_REGEN_ENABLED", "PORTRAITS_UPDATED",
}

function PF:Init()
    if self.initialized or not K then return end
    if InCombatLockdown() then
        -- secure frames cannot be created in combat (a /reload mid-fight): wait for it to end
        self:RegisterEvent("PLAYER_REGEN_ENABLED", function()
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self:Init()
        end)
        return
    end
    self.initialized = true
    -- its Fading (Visibility.lua): the holder exists now
    if ns.Visibility and ns.Visibility.Refresh then C_Timer.After(0, function() ns.Visibility:Refresh() end) end

    -- Left of the Frame is not offered: saved auras there move to the right (off when taken)
    local party = GetPartyDb()
    for _, key in ipairs({ "classic", "raid" }) do
        local st = party and party[key]
        if st then
            for _, field in ipairs({ "buffs", "debuffs" }) do
                if st[field] == "LEFT" then
                    local other = field == "buffs" and "debuffs" or "buffs"
                    st[field] = st[other] == "RIGHT" and "OFF" or "RIGHT"
                end
            end
        end
    end

    holder = CreateFrame("Frame", "FlareUI_Party", UIParent)
    holder:SetFrameStrata("LOW")
    holder:SetClampedToScreen(true)
    holder:SetSize(200, 200)
    holder.editModeName = "FlareUI " .. L["Party Frames"]
    -- roster and pet changes while hidden skip the layout (OnGlobalEvent): it catches up here
    -- (after combat when it shows in one: LayoutHolder defers to Refresh)
    holder:HookScript("OnShow", function(self)
        if self.layoutStale then
            self.layoutStale = nil
            LayoutHolder()
        end
    end)
    for i = 0, MAX_MEMBERS do CreateMember(i) end
    for i = 0, MAX_MEMBERS do CreatePet(i) end
    for i = 0, MAX_MEMBERS do CreatePartyTarget(i) end

    LEM:AddFrame(holder, OnFrameMoved, DEFAULT_POSITION, holder.editModeName)
    LEM:AddFrameSettings(holder, function() return BuildSettings() end)
    if ns.UFRing then
        ns.UFRing.AfterReset(holder, function(setup)
            local st, key = S()
            return st, setup.party and setup.party[key]
        end, function(layoutName, st, key, value)
            local party, style = GetPartyDb(), select(2, S())
            party.layouts = party.layouts or {}
            ns.SetLayoutSize(party.layouts, layoutName or LEM:GetActiveLayoutName() or "Modern", style .. ":" .. key, st, key, value)
        end, function() Refresh() end)
    end
    HideBlizzardParty()

    for _, event in ipairs(GLOBAL_EVENTS) do self:RegisterEvent(event, "OnGlobalEvent") end

    LEM:RegisterCallback("layout", function(layoutName)
        -- Forever Style's Scale, saved per layout (ProfileLayout.lua); Refresh waits for a fight's end
        local party = GetPartyDb()
        -- sizes first: on the plate its Scale sets the height after them
        local st, styleKey = S()
        local resized = party and st and party.layouts and ns.ApplyLayoutSizes
            and ns.ApplyLayoutSizes(party.layouts, layoutName, styleKey .. ":", st, PF.LAYOUT_SIZE_FIELDS)
        if resized then Refresh() end
        if party and party.layouts and ns.ApplyLayoutPlateScale and PlateStyle() and not IsRaidStyle()
            and ns.ApplyLayoutPlateScale(party.layouts, layoutName, "scale", (S())) then
            Refresh()
        end
        ApplyPosition(layoutName)
    end)
    local function ShowPreview()
        ApplyVisibility()
        LayoutHolder()   -- the sample pets take their room
        -- Hide Buffs is skipped in Edit Mode (samples have no duration): not protected, fine in combat
        for i = 0, MAX_MEMBERS do ConfigureAuras(members[i]) end
        SetAuraPreview(true)
        for i = 0, MAX_MEMBERS do UpdateAll(members[i]) end
    end
    local function EndPreview()
        ApplyVisibility()
        SetAuraPreview(false)
        Refresh()
    end
    LEM:RegisterCallback("enter", ShowPreview)
    LEM:RegisterCallback("exit", EndPreview)
    ns.OnEditFight(function() if IsEditing() then ShowPreview() else EndPreview() end end)

    StartRangeTicker()
    Refresh()
    -- The frame after: the spot and Visibility again (Edit Mode's layout may land after Init). Not a second
    -- full Refresh: that laid every tile out again in one of the worst load frames. The unit frames'
    -- login Refresh lays the party out again when party started first (it reads their fonts and colours).
    C_Timer.After(0, function()
        if InCombatLockdown() then return end
        pcall(ApplyPosition)
        pcall(ApplyVisibility)
    end)
end

-- Total RP 3 sent new data: the names again (Core.lua ns.RP), each frame by its own name rule (the
-- pets' and the party targets' updaters); Edit Mode's samples keep theirs
if ns.RP then
    ns.RP.OnChange(function()
        if IsEditing() then return end
        for i = 0, MAX_MEMBERS do
            local f = members[i]
            if f and f.fuiUnit and UnitExists(f.fuiUnit) then UpdateName(f) end
            if pets[i] then UpdatePet(pets[i]) end
            if targets[i] then UpdatePartyTarget(targets[i]) end
        end
    end)
end
