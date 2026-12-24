local _, ns = ...
local L = ns.L

--------------------------------------------------
-- NAMEPLATES (Settings > Nameplates, off; a reload turns it on or off)
-- FlareUI's own plates, drawn on top of Blizzard's nameplate frames. Blizzard keeps its plate
-- (position, stacking, clicks, occlusion fading); only its unit frame goes invisible, and ours sits
-- on the plate in its place.
--
-- Safety net (plates that vanish until /reload are the classic failure of this kind of module):
--   * every plate and cast bar is built at login, out of combat, into a pool (frames made on a
--     nameplate in combat come out forbidden); aura rows with a plate's first whole layout
--   * a plate is checked after it is attached; anything wrong and Blizzard keeps its own plate for
--     that unit, so a unit never ends up with no plate at all
--   * a plate that leaves is detached at once; a sync pass every 2 s catches a unit swap that came
--     with no event, and a Blizzard unit frame handed out late
--   * another nameplate addon (by folder name, or one that took Blizzard's unit frame off its plate)
--     makes the module stand down
--   * /fui plates prints what the module sees
--
-- Secret values: health, class, casts, auras and names only ever go into Blizzard's widgets
-- (SetValue, SetText, SetTimerDuration, the "from boolean" helpers, colour curves, aura containers).
-- Threat between you and a nameplate is readable on Forever; when the client says it is hidden, the
-- plate keeps its usual colour. Inside instances friendly plates stay Blizzard's (they are forbidden
-- to addons there).
--------------------------------------------------

ns.Nameplates = ns.Nameplates or {}
local NP = ns.Nameplates
local D = {
    HEALTH = 1, MAXHEALTH = 2, HEALS = 4, ABSORB = 8, COLOR = 16, NAME = 32, LEVEL = 64,
    CAST = 128, RAID = 256, QUEST = 512, TARGET = 1024, FADE = 2048,
    MOUSEOVER = 4096, GROUP = 8192, ROLE = 16384, SPELLS = 32768,
    THREAT = 65536,   -- (a threat event: the colour path with the plate's own colour kept, NP.UpdateColor)
}
local band, bor = bit.band, bit.bor
local healthBits = bor(D.HEALTH, D.MAXHEALTH)
local healBits = bor(D.MAXHEALTH, D.HEALS, D.ABSORB)
local healthOrHealBits = bor(healthBits, healBits)
local nameOrLevelBits = bor(D.NAME, D.LEVEL)
ns.modules["Nameplates"] = NP
LibStub("AceEvent-3.0"):Embed(NP)

--------------------------------------------------
-- 1. CONSTANTS
--------------------------------------------------
local pairs, ipairs, pcall, type, select = pairs, ipairs, pcall, type, select
local math_max, math_floor = math.max, math.floor
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local UF = ns.UnitFrames
local K = UF and UF.Kit
local BT = ns.BarText
local LSM = LibStub("LibSharedMedia-3.0")

-- When several state handlers can change the same widget in a flush, apply that
-- operation once, after the plate has its final state. Direct updates still apply it now.
local paint = {}
local function ApplyVisual(p, method)
    if paint.plate == p then
        paint[method] = true
    else
        NP[method](p, paint.draining and paint or nil)
    end
end

-- every tunable number in one table (the main chunk keeps few locals)
local C = {
    SHARED_VISUALS = { "ApplyScale", "PaintBorder", "PaintGlow", "UpdateFade" },
    -- (their error labels, built once instead of per paint)
    SHARED_LABELS = { ApplyScale = "Nameplates ApplyScale", PaintBorder = "Nameplates PaintBorder",
        PaintGlow = "Nameplates PaintGlow", UpdateFade = "Nameplates UpdateFade" },
    POOL = 40,                -- Blizzard keeps 40 plates at most
    SYNC = 2,                 -- seconds between sync passes
    NAME_GAP = 2,             -- name above the bar
    LEVEL_GAP = 3,            -- level left of the bar
    AURA_GAP = 2,
    CAST_GAP = 0,             -- cast bar right under the bar's frame
    ELITE = 14,               -- elite / rare mark
    RAID = 18,                -- raid marker
    HIGHLIGHT = 0.18,         -- mouseover light
    HOVER_BORDER = 0.35,      -- mouseover: the border this much of the way to white
    SOFT_BORDER = 0.5,        -- your action target's border: this much of the way from bronze to the target's colour
    TEXT_ROOM = 40,           -- what a slot of numbers takes beside the name
    -- Nameplate Colours: FlareUI's palette (muted, as the unit frames'); yours replace any of them
    -- (nameplates.palette "custom", nameplates.customColors), picked in the colour window
    -- (Settings/ColorPicker.lua "np"). A mob on someone else (damage / healer) keeps the plate's own
    -- colour, unless Threat Effects > Safe Colour is on.
    COLORS = {
        hostile = { 0.87, 0.27, 0.27 }, neutral = { 0.93, 0.78, 0.25 }, friendly = { 0.30, 0.78, 0.30 },
        unfriendly = { 0.92, 0.47, 0.18 },   -- orange, as Blizzard's (no colour of its own in the picker)
        tapped = { 0.55, 0.55, 0.55 },
        holding = { 0.29, 0.69, 0.42 },   -- tank: you hold it
        losing  = { 0.95, 0.62, 0.20 },   -- tank: someone is close
        lost    = { 0.86, 0.22, 0.20 },   -- tank: it's on someone else
        offtank = { 0.56, 0.45, 0.86 },   -- tank: another tank has it
        gaining = { 0.95, 0.62, 0.20 },   -- damage / healer: you're above the tank
        aggro   = { 0.86, 0.22, 0.20 },   -- damage / healer: it's on you
        safe    = { 0.29, 0.69, 0.42 },   -- damage / healer: it's on someone else (Safe Colour)
        cast = { 0.80, 0.60, 0.36 }, channel = { 0.30, 0.65, 0.90 }, castNoInterrupt = { 0.55, 0.55, 0.55 },
        important = { 1.00, 0.82, 0.20 },
        target = { 1.00, 0.84, 0.42 },    -- your target's border: bright bronze
        heal = { 0.30, 0.90, 0.30 }, absorb = { 0.90, 0.90, 1.00 },
        -- Phase 2: mob types, focus, execute, your interrupt ready, group members
        boss = { 0.72, 0.25, 0.80 }, elite = { 0.90, 0.55, 0.20 }, caster = { 0.35, 0.55, 0.95 }, trivial = { 0.60, 0.60, 0.50 },
        -- (focus darker than the bright target colour, so the two stand apart)
        focus = { 0.62, 0.42, 0.10 }, targetGlow = { 1.00, 1.00, 1.00 }, execute = { 1.00, 0.95, 0.40 }, kickReady = { 0.30, 0.72, 0.36 }, group = { 0.25, 0.95, 0.65 }, raid = { 1.00, 0.50, 0.00 },
    },
    -- debuffs first in a row, crowd control alone on the right, buffs on the right above the name
    FILTERS = {
        cc = { "HARMFUL|CROWD_CONTROL" },
        -- Defensives: big defensives and the ones others put on the unit (shields, guardians)
        big = { "HELPFUL|BIG_DEFENSIVE" },
        external = { "HELPFUL|EXTERNAL_DEFENSIVE" },
    },
    -- Debuffs and Buffs: Off, All, or filters ticked as toggles ("mine,dispel"); each ticked one
    -- adds its word to the filter, so every one must match (AuraLanes)
    DEBUFF_SPEC = { exclusive = { "off", "all" }, tokens = { "mine", "dispel" }, empty = "all" },
    BUFF_SPEC = { exclusive = { "off", "all" }, tokens = { "purge", "important", "mine" }, empty = "all" },
    -- (dispel: the ones you can dispel)
    FILTER_WORDS = { mine = "|PLAYER", dispel = "|RAID", purge = "|RAID_PLAYER_DISPELLABLE", important = "|IMPORTANT" },
    SIDE_GAP = 1,
    AURA_SIDE_GAP = 4,        -- Crowd Control and Defensives: a little further out (crowded at 1)
    QUEST_WIDTH = 0.5,        -- the quest mark: its art's width, as a share of its height
    QUEST_PAD = 0.14,         -- the empty share of that art on each side of the "!"
    QUEST_GAP = 2,            -- and its distance from the plate
    TARGET_LIGHT = 0.18,      -- Target Highlight's Bar Colour: how much white is added
    PULSE_PERIOD = 0.8,       -- a pulse: one fall and rise, in seconds
    PULSE_LOW = 0.25,         -- and its faintest
    AURA_LINES = 2,           -- debuffs and buffs: two lines each at most
    AGGRO_RGB = { 1, 0.2, 0.15 },      -- Aggro Flash
    WHITE = "Interface\\Buttons\\WHITE8x8",
    TARGETED_RGB = { 1, 0.15, 0.1 },   -- Flash When Targeted
    IMPORTANT_GLOW = 0.8,     -- Highlight Important Casts: its soft glow's strength
    IMPORTANT_SIZE = 7,       -- and its size (the plate glow's is GLOW_SIZE)
    ELITE_IN = 0.25,          -- Rare/Elite Icon: its centre this share of its size inside the top right corner
    -- spells that make you a tank: Defensive Stance, Righteous Fury
    DEFENSIVE_STANCE = 71, RIGHTEOUS_FURY = 25780,
    LEVEL_ATLAS = "ui-hud-nameplates-levelindicator",
    ELITE_GOLD = "nameplates-icon-elite-gold", ELITE_SILVER = "nameplates-icon-elite-silver",
    SHIELD_ATLAS = "nameplates-InterruptShield",
    QUEST_FILE = "Interface\\AddOns\\FlareUI\\Media\\Art\\QuestMark",   -- Development/Tools/quest-mark
    -- Execute Range on Auto: the class's own execute spell, by name (any rank), and where it works
    EXECUTE = { WARRIOR = { 5308, 0.2 }, PALADIN = { 24275, 0.2 } },
    -- Out of Range Opacity: spells by name (any rank answers), never "next swing" attacks (in range
    -- at any distance); any one in range counts. Cat and Bear Form fight in melee.
    RANGE = {
        WARRIOR = { 772, 100 }, ROGUE = { 1752, 2764 }, HUNTER = { 75, 3044, 1978, 2974 }, PALADIN = { 20271, 853 },
        PRIEST = { 585, 589 }, SHAMAN = { 403, 8042 }, MAGE = { 133, 116, 2136 }, WARLOCK = { 686, 348, 172 },
        DRUID = { 5176, 8921 }, DRUID_MELEE = { 1082, 779 },
    },
    MELEE_FORMS = { [1] = true, [5] = true, [8] = true },   -- Cat, Bear, Dire Bear (form IDs)
    RANGE_NAMES = {},         -- spell ID -> name, filled as NP.UpdateRange asks
    -- Blizzard's nameplate CVars the Visibility tab shows (the game saves them itself)
    CVARS = { "nameplateShowAll", "nameplateShowEnemies", "nameplateShowEnemyMinions", "nameplateShowEnemyMinus",
              "nameplateShowFriendlyPlayers", "nameplateShowFriendlyNpcs" },
}
NP.C = C

-- Target Highlight arrows: Blizzard's own art, each with the way it points as drawn; turned to point
-- at the plate on each side (and down from the top)
C.ARROWS = {
    npe = { "NPE_ArrowRight", "right", L["Yellow"] },
    red = { "Soulbinds_Tree_ActivateArrow", "down", L["Red"] },
    npeGlow = { "NPE_ArrowRightGlow", "right", L["Orange"] },
    big = { "ui-journeys-delve-arrow-big-left", "left", L["Big"] },
}
C.ARROW_ORDER = { "npe", "red", "npeGlow", "big" }
C.ARROW_ANGLE = { right = 0, up = math.pi / 2, left = math.pi, down = -math.pi / 2 }
C.TARGET_GLOW = "Interface\\AddOns\\FlareUI\\Media\\Nameplates\\TargetGlow"
C.BG_CORNER = "Interface\\AddOns\\FlareUI\\Media\\Nameplates\\BgCorner"
C.DISC_GLOW = "Interface\\AddOns\\FlareUI\\Media\\Nameplates\\DiscGlow"   -- (round; the disc's edge at 0.6 of its radius)
-- the glow, in the bar's own colour (NP.BarColor): eight plain pieces (four rounded corners, four straight edges) cut from TargetGlow
-- (64 px: the plate's edge 16 px in, a soft fade outside it, corners rounded over the next 12 px),
-- GLOW_SIZE px wide, starting GLOW_IN px under the plate's edge. (The game's nine-slice drawing
-- squashes the fade into a hard band on Forever, so it isn't used.)
C.GLOW_SIZE, C.GLOW_IN, C.GLOW_ALPHA = 11, 1, 0.25
C.GLOW_ART, C.GLOW_FADE, C.GLOW_CORNER = 64, 16, 28   -- (the art's size, its fade, its corner pieces)

local hidden = CreateFrame("Frame")   -- where spare plates wait
hidden:Hide()
local pool = {}           -- every plate we built
local spare = {}          -- plates not on a game plate
local byPlate = {}        -- game plate -> our plate
local stats = { claimed = 0, given = 0, forbidden = 0, secret = 0, failed = 0, stayed = 0, lastError = nil }
NP.stats = stats
local state = { role = "damage", tanks = {}, inGroup = false, mouseover = nil, lookGen = 1 }   -- (lookGen: CacheType)

local function DB() return ns.db and ns.db.profile and ns.db.profile.nameplates end
local settings, pendingSettings   -- applied to live plates, and the selected profile waiting for combat to end
-- During a profile switch in combat only the settings preview uses the new snapshot.
local function SettingsFor(preview)
    return preview and pendingSettings or settings
end
local function SharedSettings(preview)
    local cache = SettingsFor(preview)
    return cache and cache.shared or DB()
end

-- PLATE TYPES: enemyPlayer, enemyNpc, friendlyPlayer, friendlyNpc, minion (Enemy Minions: enemies' pets,
-- totems and guardians), friendlyMinion (Friendly Minions: NP.SplitFriendlyMinions) and
-- minor (minor mobs).
-- Each type keeps its own value of these settings (nameplates.types[kind]); every other setting is
-- shared. A type's view reads its own value first, then the shared one.
-- (open PvP is big on Forever, so players and NPCs are split on both sides; Minion starts with Minor's
-- defaults and setup: NP.SplitMinions)
C.KINDS = { "enemyPlayer", "enemyNpc", "friendlyPlayer", "friendlyNpc", "minion", "friendlyMinion", "minor" }
C.FRIENDLY = { friendlyPlayer = true, friendlyNpc = true, friendlyMinion = true }
-- types that never carry a quest objective (players; pets, totems and guardians of players)
-- or an elite or rare dragon (players; minions; Minor is the "minus" class by definition): no quest marks and no
-- dragon on them, in the Live Preview and Test in Game too
C.NO_QUEST = { enemyPlayer = true, friendlyPlayer = true, minion = true, friendlyMinion = true }
C.NO_RARITY = { enemyPlayer = true, friendlyPlayer = true, minion = true, friendlyMinion = true, minor = true }
C.TYPE_KEYS = {
    plate = true, width = true, height = true, level = true, levelSide = true, barText = true, hideTextAtFull = true, textOnTarget = true,
    healthColor = true, castbar = true, castHeight = true, debuffs = true, debuffSize = true, debuffMax = true,
    buffs = true, buffSize = true, buffMax = true, hideBuffs = true, hideDebuffs = true, cc = true, ccSize = true, defensives = true, ccSwap = true,
    ccStyle = true, ccSwipe = true, ccTimer = true,
    -- (every row on the Style tab is the type's own) the look rows and Name Only Size
    texture = true, border = true, bgOpacity = true, smoothBars = true, edgeGlow = true, damageTrail = true, nameOnlySize = true,
    -- (every row on the Plate, Extras, Cast Bar and Auras tabs is the type's own;
    -- Targeting, Visibility and Fonts stay shared. Role stays shared: it is yours, not the plate's;
    -- so do the colours, picked in their own window)
    rarityIcon = true, factionIcon = true, classIcon = true, combo = true, comboScale = true, questIcon = true, questProgress = true, questStyle = true, questSide = true,
    threat = true, threatGlow = true, aggroFlash = true, threatScale = true, threatPercent = true, threatSafe = true, threatKeepHeld = true,
    threatSide = true, execute = true, colorBoss = true, colorElite = true, colorCaster = true, colorTrivial = true, mobTypesWhere = true,
    groupColor = true, raidColor = true,
    castIcon = true, castTimer = true, castTarget = true, kickReady = true, castKickMark = true, castTargetedFlash = true, castImportant = true,
    -- the Auras and Aura Positions sections
    auraStyle = true, auraSwipe = true, auraTimer = true, auraTimerColor = true, auraRows = true, auraAlign = true, typeScale = true,
    nameAbove = true, nameOnlyFull = true, nameOnlyTarget = true, castGlow = true,
    -- the cast bar's own look; names by class on a full plate, guild colour, titles
    castTexture = true, castBorder = true, nameClassColor = true, nameColor = true, guildColor = true, showTitles = true, showGuild = true,
    -- Show Level in Name Only Mode: the level in front of the name, as Level: Follow Name
    nameOnlyLevel = true,
}
-- these were one shared value in older versions: a preset reads the profile's old shared value, so every
-- type keeps the look it had; a type's Custom keeps its own from then on
C.WAS_SHARED = { texture = true, border = true, bgOpacity = true, smoothBars = true, edgeGlow = true, damageTrail = true,
    rarityIcon = true, questProgress = true, threat = true, threatGlow = true, aggroFlash = true, threatScale = true, threatPercent = true,
    execute = true, colorBoss = true, colorElite = true, colorCaster = true, colorTrivial = true, mobTypesWhere = true,
    groupColor = true, raidColor = true,
    castIcon = true, castTimer = true, castTarget = true, kickReady = true, castKickMark = true, castTargetedFlash = true, castImportant = true,
    auraSwipe = true, auraTimer = true, auraTimerColor = true }
-- PRESETS: each type picks one (types[kind].preset); a preset is a few values over the Core.lua
-- defaults. Changing any of the type's settings turns it into Custom: the preset's values are copied
-- into types[kind].custom, and the change goes there. Custom stays saved while another preset is
-- picked; editing that other preset later starts a new Custom from it.
C.PRESETS = {
    full = {},
    compact = { width = 100, height = 10, level = "off", debuffs = "off", buffs = "off", cc = false },
    tiny = { width = 100, height = 10, level = "off", debuffs = "off", buffs = "off", cc = false, castbar = false },
    -- Name Only is only that: the whole plate it shows in a fight is the type's own (its level,
    -- cast bar and auras), as set for new players
    name = { plate = "name" },
}
-- the older defaults: an account that used FlareUI before keeps these (nameplates.legacyBase, Import.lua 5)
C.OLD_PRESETS = setmetatable({
    name = { plate = "name", castbar = false, debuffs = "off", buffs = "off", cc = false, level = "off" },
}, { __index = C.PRESETS })
C.DEFAULT_PRESET = { enemyPlayer = "full", enemyNpc = "full", friendlyPlayer = "name", friendlyNpc = "name", minion = "full", minor = "full",
    -- Friendly Minions: Enemy Minions' defaults, in Name Only Mode as Friendly NPC
    friendlyMinion = "name",
    -- (not a type of its own: Name Only While Unattackable lays an enemy NPC you can't attack out
    -- with the Name Only preset, NP.Peaceful)
    peaceful = "name" }
-- EACH TYPE'S OWN DEFAULTS: what Full and the other presets build on. Both
-- enemy types and both friendly types share Enemy's; the friendly ones start on Name Only, its
-- name at 140%. Minor (minions too) has its own.
C.OLD_ENEMY_BASE = {
    width = 150, height = 15, level = "box", levelSide = "left", healthColor = "class",
    barText = { health = { left = { firstname = 1 }, middle = {}, right = { percent = 1 } } },
    hideTextAtFull = true, texture = "FlareUI Dark", border = "FlareUI Frames",
    smoothBars = true, edgeGlow = true, damageTrail = true, rarityIcon = false, factionIcon = false, classIcon = "off", questProgress = false,
    execute = "auto", raidColor = false,
    castbar = true, castHeight = 12, castIcon = false, castTarget = false,
    kickReady = true, castKickMark = true, castTargetedFlash = true,
    debuffs = "mine", debuffSize = 18, debuffMax = 8, buffs = "off", buffSize = 18, buffMax = 3,
    cc = false, ccSize = 24, defensives = false,
}
C.OLD_TYPE_BASE = {
    enemyPlayer = C.OLD_ENEMY_BASE, enemyNpc = C.OLD_ENEMY_BASE, peaceful = C.OLD_ENEMY_BASE,   -- (peaceful: NP.Peaceful)
    friendlyPlayer = setmetatable({ nameOnlySize = 140 }, { __index = C.OLD_ENEMY_BASE }),
    friendlyNpc = setmetatable({ nameOnlySize = 140 }, { __index = C.OLD_ENEMY_BASE }),
    minor = {
        width = 100, height = 13, level = "off", levelSide = "left",   -- (Colour By: Core's default)
        hideTextAtFull = false, texture = "FlareUI Dark", border = "FlareUI Frames",
        smoothBars = true, edgeGlow = true, damageTrail = true, rarityIcon = false, factionIcon = false, classIcon = "off", questProgress = false,
        execute = "auto", raidColor = false, combo = false,
        castbar = false, castHeight = 10, castIcon = false, castTarget = false,
        kickReady = true, castKickMark = true, castTargetedFlash = true,
        debuffs = "off", debuffSize = 20, debuffMax = 6, buffs = "off", buffSize = 16, buffMax = 3, hideBuffs = "OFF", hideDebuffs = "OFF",
        cc = false, ccSize = 28, defensives = false,
        typeScale = 80,   -- (Minor at 80% for every account)
    },
}
C.OLD_TYPE_BASE.minion = C.OLD_TYPE_BASE.minor   -- (Minion starts as Minor)
C.OLD_TYPE_BASE.friendlyMinion = C.OLD_TYPE_BASE.minion
-- The defaults for new players: every type with a cast bar, purgeable buffs over your
-- debuffs (buffs on top), timers in the middle, aggro flash, crowd control and defensives (round, in the
-- middle); quest icons on enemy NPCs and Minor, the elite / rare dragon on enemy NPCs, titles on friendly
-- NPCs (Show Level in Name Only stays off). Minor: a little smaller, the percent in the middle, the first
-- name above
C.ENEMY_BASE = {
    width = 150, height = 15, level = "box", levelSide = "left", healthColor = "class",
    barText = { health = { left = { firstname = 1 }, middle = {}, right = { percent = 1 } } },
    hideTextAtFull = true, texture = "FlareUI Dark", border = "FlareUI Frames",
    smoothBars = true, edgeGlow = true, damageTrail = true, rarityIcon = false, factionIcon = false, classIcon = "off", questProgress = false,
    execute = "auto", raidColor = false, aggroFlash = true, showTitles = false,
    castbar = true, castHeight = 12, castIcon = false, castTarget = false,
    kickReady = true, castKickMark = true, castTargetedFlash = true, castImportant = true,
    auraTimer = "middle", auraTimerColor = true, auraRows = "buffsTop", auraAlign = "center", typeScale = 100,
    debuffs = "mine", debuffSize = 24, debuffMax = 6, buffs = "purge", buffSize = 30, buffMax = 3,
    cc = true, ccSize = 32, defensives = true, ccStyle = "round", ccSwipe = "both", ccTimer = "middle",
}
C.TYPE_BASE = {
    enemyPlayer = C.ENEMY_BASE,
    enemyNpc = setmetatable({ rarityIcon = true }, { __index = C.ENEMY_BASE }),
    peaceful = setmetatable({ rarityIcon = true }, { __index = C.ENEMY_BASE }),   -- (peaceful: NP.Peaceful)
    friendlyPlayer = setmetatable({ nameOnlySize = 140 }, { __index = C.ENEMY_BASE }),
    friendlyNpc = setmetatable({ nameOnlySize = 140, showTitles = true, questIcon = false }, { __index = C.ENEMY_BASE }),
    minor = setmetatable({
        width = 100, level = "off", hideTextAtFull = false, combo = false,
        barText = { health = { left = {}, middle = { percent = 1 }, right = {} } }, nameAbove = "middle:firstname",
        castHeight = 10, debuffMax = 4, buffMax = 1, ccSize = 28,
        typeScale = 80,   -- (Minor at 80% for every account)
    }, { __index = C.ENEMY_BASE }),
}
C.TYPE_BASE.minion = C.TYPE_BASE.minor
C.TYPE_BASE.friendlyMinion = C.TYPE_BASE.minion   -- (the same defaults; its preset is Name Only)
-- which tables a profile reads: the old ones for an account that used FlareUI before the new-player defaults (nameplates.legacyBase)
function NP.Bases()
    local db = DB()
    if db and rawget(db, "legacyBase") then return C.OLD_TYPE_BASE, C.OLD_PRESETS end
    return C.TYPE_BASE, C.PRESETS
end
local function Defaults()
    return ns.defaults and ns.defaults.profile and ns.defaults.profile.nameplates or {}
end
local function Copy(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = Copy(x) end
    return t
end
-- a preset's value of a per-type setting: the preset's own, then a value the profile saved when the
-- setting was shared, then the type's own default (C.TYPE_BASE, or the old one: NP.Bases), then Core.lua's
function NP.PresetValue(preset, key, kind)
    local bases, presets = NP.Bases()
    local p = presets[preset] or presets.full
    local v = p[key]
    if v ~= nil then return v end
    if C.WAS_SHARED[key] then
        local db = DB()
        if db and rawget(db, key) ~= nil then return rawget(db, key) end
    end
    local base = kind and bases[kind]
    if base and base[key] ~= nil then return base[key] end
    return Defaults()[key]
end
local function Own(kind)
    local db = DB()
    return db and db.types and db.types[kind]
end
function NP.PresetOf(kind)
    local own = Own(kind)
    local preset = own and own.preset
    if preset == "custom" and not own.custom then preset = nil end
    return preset or C.DEFAULT_PRESET[kind] or "full"
end
local typeViews = {}
function NP.TypeDB(kind, forPlate, preview)
    kind = kind or "enemyNpc"
    local cache = forPlate and SettingsFor(preview)
    if cache and cache.types[kind] then return cache.types[kind] end
    local view = typeViews[kind]
    if not view then
        view = setmetatable({ kind = kind }, { __index = function(_, key)
            local db = DB()
            if not db then return nil end
            if C.TYPE_KEYS[key] then
                local preset = NP.PresetOf(kind)
                if preset == "custom" then
                    local v = Own(kind).custom[key]
                    if v ~= nil then return v end
                    return NP.PresetValue("full", key, kind)
                end
                return NP.PresetValue(preset, key, kind)
            end
            return db[key]
        end })
        typeViews[kind] = view
    end
    return view
end
-- All plates with the same look share one resolved table. Keep its identity across refreshes:
-- parked plates can still hold it, and a reset can remove previously saved options.
local function CacheType(kind, cache)
    if not cache then return end
    local view = cache.types[kind] or {}
    for key in pairs(view) do view[key] = nil end
    for key, value in pairs(cache.shared) do view[key] = value end
    local saved = NP.TypeDB(kind)
    for key in pairs(C.TYPE_KEYS) do view[key] = Copy(saved[key]) end
    view.kind = kind
    cache.types[kind] = view
    state.lookGen = state.lookGen + 1   -- (the aura looks kept for the old values go: NP.LiveLook)
end

local function CombatTypes(value)
    local set = {}
    if type(value) == "string" then
        for kind in value:gmatch("[^,]+") do
            if kind ~= "none" then set[kind] = true end
        end
    end
    return set
end

local function CacheSettings(cache)
    local db = DB()
    if not db then return end
    local shared = {}
    -- Include inherited defaults as well as optional keys such as obscuredAlpha and customColors.
    for key in pairs(Defaults()) do
        if key ~= "types" and rawget(db, key) == nil then shared[key] = Copy(db[key]) end
    end
    for key, value in pairs(db) do
        if key ~= "types" then shared[key] = Copy(value) end
    end
    cache = cache or { types = {} }
    cache.shared = shared
    cache.combatTypes = CombatTypes(shared.combatPlates)
    cache.fightTypes = CombatTypes(shared.fightingPlates)
    cache.outsideTypes = CombatTypes(shared.outsidePlates)
    cache.colors = C.COLORS
    if shared.palette == "custom" and type(shared.customColors) == "table" then
        local colors = setmetatable({}, { __index = C.COLORS })
        for key, rgb in pairs(shared.customColors) do
            if type(rgb) == "table" and rgb[1] then colors[key] = rgb end
        end
        cache.colors = colors
    end
    for _, kind in ipairs(C.KINDS) do CacheType(kind, cache) end
    CacheType("peaceful", cache)
    return cache
end
-- a type's own table, made when first written
function NP.TypeStore(kind)
    local db = DB()
    if not db then return nil end
    db.types = db.types or {}
    db.types[kind] = db.types[kind] or {}
    return db.types[kind]
end
-- pick a preset; Custom brings back the saved one (or starts one from the preset in use)
function NP.SetPreset(kind, preset)
    local own = NP.TypeStore(kind)
    if not own then return end
    if preset == "custom" and not own.custom then
        local from = NP.PresetOf(kind)
        own.custom = {}
        for key in pairs(C.TYPE_KEYS) do own.custom[key] = Copy(NP.PresetValue(from, key, kind)) end
    end
    own.preset = preset
    CacheType(kind, SettingsFor(true))
end
-- change one of a type's settings: a preset becomes a new Custom first
function NP.TypeSet(kind, key, value)
    local own = NP.TypeStore(kind)
    if not own then return end
    local preset = NP.PresetOf(kind)
    if preset ~= "custom" then
        -- (a Reset that changes nothing keeps the preset)
        if NP.SameValue(value, NP.PresetValue(preset, key, kind)) then return end
        own.custom = {}
        for k in pairs(C.TYPE_KEYS) do own.custom[k] = Copy(NP.PresetValue(preset, k, kind)) end
        own.preset = "custom"
    end
    own.custom[key] = Copy(value)
    CacheType(kind, SettingsFor(true))
end
-- Copy From (Plate Setup): the type takes another's whole setup, as its Custom
function NP.CopyType(kind, from)
    local own = NP.TypeStore(kind)
    if not own or kind == from then return end
    local view, custom = NP.TypeDB(from), {}
    for key in pairs(C.TYPE_KEYS) do custom[key] = Copy(view[key]) end
    own.custom, own.preset = custom, "custom"
    CacheType(kind, SettingsFor(true))
end
-- types saved before presets (their own values over the shared ones) become their preset when
-- nothing differs, else Custom with what they showed
local function Same(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for k, v in pairs(a) do if not Same(v, b[k]) then return false end end
    for k, v in pairs(b) do if a[k] == nil and v ~= nil then return false end end
    return true
end
NP.SameValue = Same
-- Click-Through: the plate types picked ("none", or C.KINDS keys with commas), and whether a plate's type is one
function NP.ClickThroughTypes()
    local db = DB()
    local picked = db and db.clickThrough
    if picked == true then return table.concat(C.KINDS, ",") end
    return type(picked) == "string" and picked or "none"
end
function NP.ClicksThrough(kind)
    local picked = NP.ClickThroughTypes()
    return picked ~= "none" and kind ~= nil and ("," .. picked .. ","):find("," .. kind .. ",", 1, true) ~= nil
end
function NP.MigratePresets()
    local db = DB()
    if not db then return end
    -- Click-Through was each type's own and is shared (its row says "all plates"):
    -- on for any type before, on for all of them after this one-time move
    if not db.clickThroughShared then
        db.clickThroughShared = true
        for _, own in pairs(db.types or {}) do
            if type(own) == "table" and (own.clickThrough == true
                or (type(own.custom) == "table" and own.custom.clickThrough == true)) then
                db.clickThrough = true
            end
            if type(own) == "table" and type(own.custom) == "table" then own.custom.clickThrough = nil end
        end
    end
    -- a switch for every type before: on = every type picked
    if type(db.clickThrough) == "boolean" then db.clickThrough = NP.ClickThroughTypes() end
    if db.presetsV1 then return end
    db.presetsV1 = true
    db.types = db.types or {}
    local function MigrateType(kind)
        local own = db.types[kind] or {}
        -- A partial import can already contain the new preset without the migration flag.
        if C.PRESETS[own.preset] or (own.preset == "custom" and type(own.custom) == "table") then return end
        local base = C.DEFAULT_PRESET[kind]
        local custom, differs = {}, false
        for key in pairs(C.TYPE_KEYS) do
            local v = own[key]
            if v == nil then v = select(2, NP.Bases())[base][key] end
            -- (only a value the profile saved: a default read here would hide the type's own default)
            if v == nil then v = rawget(db, key) end
            if v == nil then v = NP.PresetValue(base, key, kind) end
            custom[key] = Copy(v)
            if not Same(v, NP.PresetValue(base, key, kind)) then differs = true end
        end
        local fresh = { preset = base }
        if differs then fresh.preset, fresh.custom = "custom", custom end
        db.types[kind] = fresh
    end
    for _, kind in ipairs(C.KINDS) do MigrateType(kind) end
end
local function PDB(p) return p.tdb or NP.TypeDB("enemyNpc", true) end

function NP.Palette()
    local db = DB()
    return db and db.palette == "custom" and "custom" or "flareui"
end
-- a colour { r, g, b }: yours on the Custom palette, else FlareUI's
-- your target's is fixed (no colour of your own for it: C.FIXED_COLORS)
C.FIXED_COLORS = { target = true }
function NP.Color(key, preview)
    if C.FIXED_COLORS[key] then return C.COLORS[key] end
    local cache = SettingsFor(preview)
    if cache then return cache.colors[key] or C.COLORS.hostile end
    local db = DB()
    local own = db and db.palette == "custom" and db.customColors and db.customColors[key]
    if type(own) == "table" and own[1] then return own end
    return C.COLORS[key] or C.COLORS.hostile
end

--------------------------------------------------
-- 2. LOOK HELPERS
--------------------------------------------------
-- The bar texture and border: FlareUI's by default (FlareUI Thick; "FlareUI Frames" is the border shown as FlareUI Thin)
C.DEFAULT_TEXTURE, C.DEFAULT_BORDER = "FlareUI Light", "FlareUI Thick"
local function Look(db)
    local texture = (db.texture and db.texture ~= "") and db.texture or C.DEFAULT_TEXTURE
    local border = (db.border and db.border ~= "") and db.border or C.DEFAULT_BORDER
    return nil, texture, border
end

local function BorderFile(name)
    if not name or name == "None" or not LSM:IsValid("border", name) then return nil end
    return LSM:Fetch("border", name)
end

local function ApplyFontTo(fs, font)
    if K and K.ApplyFont then K.ApplyFont(fs, font) end
end

-- the colour of a reaction (1..8), or nil when it can't be read
local function ReactionRGB(unit)
    local reaction = UnitReaction(unit, "player")
    if not canaccessvalue(reaction) or type(reaction) ~= "number" then return nil end
    local c = NP.Color(reaction <= 2 and "hostile" or reaction == 3 and "unfriendly" or reaction == 4 and "neutral" or "friendly")
    return c[1], c[2], c[3]
end

-- Pulses (Flash When Targeted, Highlight Important Casts, Threat Glow): a looping alpha animation on
-- each pulsing frame, run by the game with no Lua each frame (one shared Lua clock set the alpha of
-- every pulse on screen each frame: 10-40 calls in a crowd). Each starts as it shows, so they aren't
-- in step. Play / Stop / IsPlaying as any animation; stopped, the frame is at full alpha again.
function NP.ClockPulse(frame)
    local pulse = frame:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(C.PULSE_LOW)
    fade:SetDuration(C.PULSE_PERIOD / 2)
    fade:SetSmoothing("IN_OUT")
    return pulse
end

-- A pulsing border: the frame's own border again, in a colour, laid exactly over it and added to it,
-- with the soft plate glow round it. Highlight Important Casts (on the cast bar: shown from the game's
-- own secret answer on the outer frame's alpha) and Threat Glow (on the plate). NP.Layout gives it the
-- border's art and size; the pulse runs on the inner frame.
C.CAST_TIMER_STEP = 0.1   -- (the time left on a plate's cast bar, NP.Build)
function NP.ImportantGlow(cast)
    local g = CreateFrame("Frame", nil, cast)
    g:SetFrameLevel(cast:GetFrameLevel() + 7)
    g.edge = CreateFrame("Frame", nil, g, "BackdropTemplate")
    g.edge:SetAllPoints(g)
    -- (a soft glow round it for weight, the plate glow's art, pulsing with it. On a live plate it keeps no strata
    -- of its own, so it is drawn in the plate's flat batch, under the bar: NP.LiftPlate)
    g.soft = CreateFrame("Frame", nil, g.edge)
    g.soft:SetFrameLevel(math_max(0, cast:GetFrameLevel() - 2))
    g.soft.parts = {}
    for i = 1, 8 do
        local t = g.soft:CreateTexture(nil, "BACKGROUND", nil, -8)
        t:SetTexture(C.TARGET_GLOW)
        t:SetBlendMode("ADD")
        g.soft.parts[i] = t
    end
    g.pulse = NP.ClockPulse(g.edge)
    -- (played by the layout only with Highlight Important Casts on: NP.Layout)
    return g
end
function NP.PaintImportantGlow(g, c)
    if not g then return end
    g.color = c
    if g.edge:GetBackdrop() then
        g.edge:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        -- (added over the border, not laid on it: brighter than the colour alone; once per backdrop,
        -- NP.LayoutPulseBorder clears the mark)
        if not g.edge.addBlend then
            g.edge.addBlend = true
            for _, region in ipairs({ g.edge:GetRegions() }) do
                if region.SetBlendMode then region:SetBlendMode("ADD") end
            end
        end
    end
    for _, t in ipairs(g.soft.parts) do t:SetVertexColor(c[1], c[2], c[3], C.IMPORTANT_GLOW) end
end
-- its border: the frame's own (border, a BackdropTemplate frame), or a 1 px line round "to" without one
function NP.LayoutPulseBorder(g, border, to, edgeFile)
    g.edge.addBlend = nil
    g.pbBorder, g.pbTo, g.pbOwn = border, to, edgeFile and true or false
    if edgeFile then
        g.edge:SetBackdrop(border:GetBackdrop())
    else
        g.edge:SetBackdrop({ edgeFile = C.WHITE, edgeSize = 1 })
    end
    NP.Anchored(g, NP.PlacePulseBorder)
end
function NP.PlacePulseBorder(g)
    g:ClearAllPoints()
    if g.pbOwn then
        g:SetAllPoints(g.pbBorder)
    else
        g:SetPoint("TOPLEFT", g.pbTo, "TOPLEFT", -1, 1)
        g:SetPoint("BOTTOMRIGHT", g.pbTo, "BOTTOMRIGHT", 1, -1)
    end
end

-- Parts out of sight keep no anchors, as the glows (NP.GlowHidden): anchored, a hidden frame and all
-- inside it were still laid out again on every move of the plate. frame.place(frame) puts its points
-- on as it shows; they go as it hides (its own Hide or its parent's).
function NP.AnchorShown(self)
    if self.aPending and self.place then
        self.aPending = nil
        self:place()
    end
end
function NP.AnchorHidden(self)
    self.aPending = true
    self:ClearAllPoints()
end
function NP.Anchored(frame, place)
    frame.place = place
    if not frame.aHooked then
        frame.aHooked = true
        frame:HookScript("OnShow", NP.AnchorShown)
        frame:HookScript("OnHide", NP.AnchorHidden)
    end
    if frame:IsVisible() then
        frame.aPending = nil
        place(frame)
    else
        NP.AnchorHidden(frame)
    end
end
-- (laid over frame.aTo, as SetAllPoints)
function NP.PlaceOver(frame)
    frame:ClearAllPoints()
    frame:SetAllPoints(frame.aTo)
end
-- Aggro Flash: shown for one flash (the preview's repeats), hidden again as it ends
function NP.Flash(p)
    p.flashAnim:Stop()
    p.flash:Show()
    p.flashAnim:Play()
end
function NP.FlashDone(anim)
    anim:GetParent():Hide()
end
-- The cast bar hangs from p.castAnchor (NP.Layout): its anchor goes while no cast shows, and the whole
-- cast bar with it (about fifty parts a plate). shown: nil asks the cast bar; the preview keeps it.
function NP.AnchorCast(p, shown)
    local a = p.castAnchor
    if not (a and a.aIn) then return end
    if shown == nil then shown = p.sample or p.cast:IsVisible() end
    a:ClearAllPoints()
    if not shown then return end
    a:SetPoint("TOPLEFT", p.health, "TOPLEFT", -a.aIn, 0)
    a:SetPoint("BOTTOMRIGHT", p.health, "BOTTOMRIGHT", a.aIn, -a.aDown)
end
-- (1 px round frame.aTo: the target outline)
function NP.PlaceRound(frame)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", frame.aTo, "TOPLEFT", -1, 1)
    frame:SetPoint("BOTTOMRIGHT", frame.aTo, "BOTTOMRIGHT", 1, -1)
end

--------------------------------------------------
-- 3. THE PLATE (one builder for the live plates and the settings preview)
--------------------------------------------------
local function NewText(parent, layer)
    if UF and UF.NewText then return UF.NewText(parent, layer) end
    local fs = parent:CreateFontString(nil, layer or "OVERLAY", "GameFontHighlightSmall")
    return fs
end

-- sample: the settings preview's plate (no aura containers, no events)
function NP.Build(parent, sample)
    local p = { sample = sample }
    -- the holder carries Out of Range Opacity (a secret range answer sets its alpha unread), the root
    -- Non-Target Opacity and Target Scale: two alphas that multiply without Lua maths
    p.holder = CreateFrame("Frame", nil, parent)
    local root = CreateFrame("Frame", nil, p.holder)
    root:SetSize(1, 1)
    root:Hide()
    p.root = root
    -- a live plate is drawn as one flattened batch, as other plate addons do. (A Lua scale glide rebuilds the
    -- batch each step, 0.8-3 ms a frame: Target Scale is the game's own, NP.EngineTargetScale, and the glide is
    -- left for the rarer scales only.)
    -- Drawn flattened, a frame's parts go by draw layer, not frame level: the border would sit under the bar's fill,
    -- the texts under the auras. So only the plate's back stays in the flat batch (p.batch: glows, backgrounds,
    -- the bar's own textures), their sublayers set to the old order (glows -8 and -7, backgrounds -6); every
    -- other frame gets the plate's strata of its own and draws above that batch at its old level (NP.LiftPlate).
    if not sample and p.holder.SetFlattensRenderLayers then
        p.flat = pcall(p.holder.SetFlattensRenderLayers, p.holder, true)
        p.liftDirty = p.flat or nil
    end

    -- the frame round the bar: background, border and target colour
    local box = CreateFrame("Frame", nil, root, "BackdropTemplate")
    box:SetFrameLevel(root:GetFrameLevel() + 1)
    p.box = box
    local border = CreateFrame("Frame", nil, box, "BackdropTemplate")
    border:SetFrameLevel(box:GetFrameLevel() + 5)
    border:SetAllPoints(box)
    p.border = border
    -- a thin line for the target when the border is None
    local outline = CreateFrame("Frame", nil, box, "BackdropTemplate")
    outline:SetFrameLevel(box:GetFrameLevel() + 6)
    outline:SetBackdrop({ edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
    outline:Hide()
    outline.aTo = box
    NP.Anchored(outline, NP.PlaceRound)
    p.outline = outline

    local health = CreateFrame("StatusBar", nil, box)
    health:SetFrameLevel(box:GetFrameLevel() + 1)
    health:SetMinMaxValues(0, 1)
    health:SetValue(1)
    health.bg = health:CreateTexture(nil, "BACKGROUND")
    health.bg:SetAllPoints()
    p.health = health

    -- incoming heals and absorbs, after the health, clipped to the bar
    local clip = CreateFrame("Frame", nil, health)
    clip:SetAllPoints(health)
    clip:SetFrameLevel(health:GetFrameLevel() + 2)
    -- Bar Effects: Damage Trail (in its own clip of the bar's empty part, under the heals) and Edge
    -- Glow, both the unit frames' own (UnitFrames.lua)
    if UF and UF.CreateDamageTrail then p.trail = UF.CreateDamageTrail(health) end
    clip:SetClipsChildren(true)
    local fill = health:GetStatusBarTexture()
    local function Overlay(color)
        local bar = CreateFrame("StatusBar", nil, clip)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0)
        bar:SetStatusBarColor(color[1], color[2], color[3], color[4] or 1)
        return bar
    end
    p.heal = Overlay({ 1, 1, 1 })
    p.absorb = Overlay({ 1, 1, 1 })
    p.fill = fill
    if not sample and CreateUnitHealPredictionCalculator then
        local ok, calc = pcall(CreateUnitHealPredictionCalculator)
        if ok and calc then
            p.calc = calc
            -- The client owns the defaults. Its mode getters are public even when the amounts are secret.
            local damageModes = Enum and Enum.UnitDamageAbsorbClampMode
            if damageModes and calc.GetDamageAbsorbClampMode then
                local known, mode = pcall(calc.GetDamageAbsorbClampMode, calc)
                p.shieldIgnoresHeals = known and mode ~= nil and (mode == damageModes.MissingHealthWithoutIncomingHeals
                    or mode == damageModes.MaximumHealth)
            end
            local maximumModes = Enum and Enum.UnitMaximumHealthMode
            if maximumModes and calc.GetMaximumHealthMode then
                local known, mode = pcall(calc.GetMaximumHealthMode, calc)
                p.healIgnoresShields = known and mode ~= nil and mode == maximumModes.Default
            end
        end
    end

    local overlay = CreateFrame("Frame", nil, box)
    overlay:SetAllPoints(root)
    overlay:SetFrameLevel(box:GetFrameLevel() + 8)
    p.overlay = overlay

    p.highlight = health:CreateTexture(nil, "OVERLAY")
    p.highlight:SetAllPoints(health)
    p.highlight:SetColorTexture(1, 1, 1, C.HIGHLIGHT)
    p.highlight:SetBlendMode("ADD")
    p.highlight:Hide()
    -- TARGET HIGHLIGHT: a tint over your target's bar, a soft glow round its plate and Blizzard-style
    -- arrows pointing at it (NP.UpdateTargetLook)
    p.targetTint = health:CreateTexture(nil, "ARTWORK", nil, 3)
    p.targetTint:SetBlendMode("ADD")
    p.targetTint:Hide()
    -- (one round the bar, one round the level box, a round one for the level disc)
    local function Glow(n, file)
        local g = CreateFrame("Frame", nil, root)
        g:SetFrameLevel(math_max(0, box:GetFrameLevel() - 1))
        g.parts = {}
        for i = 1, n do
            -- (under the backgrounds' -6: drawn flattened, the sublayer keeps it under the plate)
            local t = g:CreateTexture(nil, "BACKGROUND", nil, -7)
            t:SetTexture(file)
            g.parts[i] = t
        end
        g:Hide()
        return g
    end
    p.targetGlow = Glow(8, C.TARGET_GLOW)
    p.levelGlow = Glow(8, C.TARGET_GLOW)
    p.threatGlow = Glow(8, C.TARGET_GLOW)   -- (the threat box: part of the plate, as the level box)
    p.discGlow = Glow(1, C.DISC_GLOW)
    p.discGlow.parts[1]:SetAllPoints()
    p.arrows = {}
    for _, side in ipairs({ "left", "right", "top" }) do
        local a = CreateFrame("Frame", nil, root)
        -- (under the overlay: the quest mark, raid marker and auras draw above the arrows)
        a:SetFrameLevel(box:GetFrameLevel() + 7)
        a.tex = a:CreateTexture(nil, "OVERLAY")
        a.tex:SetAllPoints()
        -- (it moves 3 px: snapped to whole pixels it went in steps)
        a.tex:SetSnapToPixelGrid(false)
        a.tex:SetTexelSnappingBias(0)
        a:SetScript("OnUpdate", NP.BounceArrow)
        a:Hide()
        p.arrows[side] = a
    end
    -- Aggro Flash: one quick flash over the plate's whole inside when threat turns against you, under
    -- the border, corners cut as the border's (NP.Layout; the preview repeats it)
    p.flash = CreateFrame("Frame", nil, box)
    p.flash:SetFrameLevel(box:GetFrameLevel() + 4)
    p.flash:SetAlpha(0)
    -- (hidden, with no anchors, between flashes: NP.Flash shows it for one)
    p.flash:Hide()
    p.flash.aTo = box
    NP.Anchored(p.flash, NP.PlaceOver)
    p.flashAnim = p.flash:CreateAnimationGroup()
    p.flashAnim:SetScript("OnFinished", NP.FlashDone)
    p.flashAnim:SetScript("OnStop", NP.FlashDone)
    if sample then p.flashAnim:SetLooping("REPEAT") end
    local up = p.flashAnim:CreateAnimation("Alpha")
    up:SetFromAlpha(0) up:SetToAlpha(0.7) up:SetDuration(0.12) up:SetOrder(1)
    local down = p.flashAnim:CreateAnimation("Alpha")
    down:SetFromAlpha(0.7) down:SetToAlpha(0) down:SetDuration(0.5) down:SetOrder(2)
    if sample then
        local rest = p.flashAnim:CreateAnimation("Alpha")
        rest:SetFromAlpha(0) rest:SetToAlpha(0) rest:SetDuration(0.8) rest:SetOrder(3)
    end
    -- Threat Glow: the plate's border pulsing in the threat colour, with a soft glow round it
    p.threatFx = NP.ImportantGlow(box)
    p.threatFx:Hide()

    -- Execute Range: the fill in the execute colour below the threshold (its alpha from a curve on
    -- the health percent, so it works on secret health), and a thin mark where the range starts
    p.execTint = health:CreateTexture(nil, "ARTWORK", nil, 2)
    p.execTint:SetAllPoints(health:GetStatusBarTexture())
    p.execTint:SetAlpha(0)
    p.execMark = health:CreateTexture(nil, "OVERLAY", nil, 1)
    p.execMark:SetColorTexture(1, 1, 1, 0.7)
    p.execMark:SetWidth(1)
    p.execMark:Hide()

    p.name = NewText(overlay)
    p.name:SetWordWrap(false)
    -- an NPC's title ("General Goods") under a Name Only name (NP.UpdateTitle)
    p.npcTitle = NewText(overlay)
    p.npcTitle:SetWordWrap(false)
    p.npcTitle:SetJustifyH("CENTER")
    p.npcTitle:Hide()
    -- a player's guild, under the title or the name (NP.UpdateGuild)
    p.guildName = NewText(overlay)
    p.guildName:SetWordWrap(false)
    p.guildName:SetJustifyH("CENTER")
    p.guildName:Hide()
    -- Quest Marks: the quest "!" and what's left ("3/8") at the name line's right end
    p.quest = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    p.quest:Hide()
    p.questText = NewText(overlay)
    p.questText:SetJustifyH("RIGHT")
    p.questText:Hide()
    -- the level box: the plate's background and border in a square (NP.LayoutLevel)
    p.levelFrame = CreateFrame("Frame", nil, root, "BackdropTemplate")
    p.levelFrame:SetFrameLevel(box:GetFrameLevel())
    p.levelBorder = CreateFrame("Frame", nil, p.levelFrame, "BackdropTemplate")
    p.levelBorder:SetAllPoints(p.levelFrame)
    p.levelBorder:SetFrameLevel(box:GetFrameLevel() + 5)
    -- the threat box: Threat Percentage when there is no level box (NP.LayoutThreat), in its look
    p.threatBox = CreateFrame("Frame", nil, root, "BackdropTemplate")
    p.threatBox:SetFrameLevel(box:GetFrameLevel())
    p.threatBoxBorder = CreateFrame("Frame", nil, p.threatBox, "BackdropTemplate")
    p.threatBoxBorder:SetAllPoints(p.threatBox)
    p.threatBoxBorder:SetFrameLevel(box:GetFrameLevel() + 5)
    p.threatBox:Hide()
    p.levelArt = overlay:CreateTexture(nil, "ARTWORK")
    -- Class Icon (players): the class art under the round aura icons' mask and rim (NP.LayoutClassIcon)
    p.classIcon = overlay:CreateTexture(nil, "ARTWORK", nil, 1)
    p.classMask = overlay:CreateMaskTexture()
    p.classIcon:AddMaskTexture(p.classMask)
    p.classRing = overlay:CreateTexture(nil, "OVERLAY", nil, 1)
    p.classIcon:Hide()
    p.classRing:Hide()
    p.level = NewText(overlay)
    p.level:SetJustifyH("CENTER")
    p.elite = overlay:CreateTexture(nil, "OVERLAY", nil, 2)
    p.raid = overlay:CreateTexture(nil, "OVERLAY", nil, 3)
    p.raid:SetTexture("Interface\\TargetingFrame\\UI-RaidTargetingIcons")
    -- (under the plate, centred: combo points hang from it; NP.PlaceBelow)
    p.below = CreateFrame("Frame", nil, root)
    p.below:SetHeight(1)
    p.raid:Hide()

    -- health text: Left, Middle and Right (Bar Text slots), in a holder so Hide at Full fades them all
    p.textHolder = CreateFrame("Frame", nil, overlay)
    p.textHolder:SetAllPoints(health)
    p.texts = {}
    for _, slot in ipairs(BT and BT.SLOTS or { "left", "middle", "right" }) do
        local fs = NewText(p.textHolder)
        fs:SetWordWrap(false)
        p.texts[slot] = fs
    end
    -- Threat Percentage: outside the holder, so Hide at Full doesn't fade it (NP.UpdateThreatText)
    p.threatText = NewText(overlay)
    p.threatText:SetWordWrap(false)
    p.threatText:Hide()

    -- the cast bar: the unit frames' (its interrupted flash and timer binding come with it)
    if K and K.CreateCastBar then
        p.castAnchor = CreateFrame("Frame", nil, root)
        p.cast = K.CreateCastBar(root, nil, true)
        local cast = p.cast
        -- (the time left on a plate's cast bar: 10 a second, as other plates; the unit frames' 20 a second)
        if cast.TimerBinding and not sample then pcall(cast.TimerBinding.SetUpdateInterval, cast.TimerBinding, C.CAST_TIMER_STEP) end
        -- (the shield on a frame above the bar's border)
        cast.shieldFrame = CreateFrame("Frame", nil, cast)
        cast.shieldFrame:SetAllPoints(cast)
        cast.shieldFrame:SetFrameLevel(cast:GetFrameLevel() + 8)
        cast.shield = cast.shieldFrame:CreateTexture(nil, "OVERLAY", nil, 2)
        if C_Texture.GetAtlasInfo(C.SHIELD_ATLAS) then cast.shield:SetAtlas(C.SHIELD_ATLAS) end
        cast.target = NewText(cast)
        cast.target:SetWordWrap(false)
        -- Highlight Important Casts: a quiet proc-style glow round the bar (NP.ImportantGlow)
        cast.important = NP.ImportantGlow(cast)
        cast.important:SetAlpha(0)
        -- Flash When Targeted: a red pulse round the cast bar while the spell is aimed at you (its frame's
        -- alpha comes from the game's own answer, unread)
        -- (the whole inside of the frame, icon too, under the border; its corners cut as the border's:
        -- NP.Layout)
        cast.targeted = CreateFrame("Frame", nil, cast)
        cast.targeted:SetFrameLevel(cast:GetFrameLevel() + 1)
        cast.targeted.fill = CreateFrame("Frame", nil, cast.targeted)
        cast.targeted.fill:SetAllPoints()
        cast.targetedPulse = NP.ClockPulse(cast.targeted.fill)
        cast.targeted:SetAlpha(0)
        -- Kick Ready Mark: where on the cast your interrupt will be ready. Two invisible bars laid on
        -- the cast's timeline: the first fills to now, the second starts at its end and fills for the
        -- time your interrupt still needs; the mark sits at the second's end. The game places both
        -- from its own (hidden) times: no Lua maths on them.
        cast.kickClip = CreateFrame("Frame", nil, cast)
        cast.kickClip:SetAllPoints(cast)
        cast.kickClip:SetClipsChildren(true)
        cast.kickClip:SetFrameLevel(cast:GetFrameLevel() + 5)
        local function Hidden(parent)
            local bar = CreateFrame("StatusBar", nil, parent)
            bar:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
            bar:GetStatusBarTexture():SetAlpha(0)
            bar:SetMinMaxValues(0, 1)
            bar:SetValue(0)
            return bar
        end
        cast.kickNow = Hidden(cast.kickClip)
        cast.kickNow:SetAllPoints(cast)
        cast.kickWait = Hidden(cast.kickClip)
        cast.kickSpark = cast.kickClip:CreateTexture(nil, "OVERLAY", nil, 4)
        cast.kickSpark:SetTexture("Interface\\CastingBar\\UI-CastingBar-Spark")
        cast.kickSpark:SetBlendMode("ADD")
        cast.kickClip:Hide()
        -- a casting plate stays at full opacity (Non-Target Opacity)
        if not sample then
            -- (anchored only while a cast shows: NP.AnchorCast)
            cast:HookScript("OnShow", function() NP.AnchorCast(p, true) end)
            cast:HookScript("OnHide", function() NP.AnchorCast(p, false) end)
            local function Fade() ApplyVisual(p, "UpdateFade") NP.PlaceBelow(p, true) end
            cast:HookScript("OnShow", Fade)
            cast:HookScript("OnHide", Fade)
            -- the pulses run only while a cast shows
            cast:HookScript("OnShow", function()
                if cast.important and cast.important.pulseWanted then cast.important.pulse:Play() end
            end)
            cast:HookScript("OnHide", function()
                if cast.important then cast.important.pulse:Stop() end
                if cast.targetedPulse then cast.targetedPulse:Stop() end
            end)
        end
    end

    -- aura containers (live plates only: the preview draws plain icons): made by the first whole-plate layout,
    -- NP.EnsureAuras, not here
    if not sample and K and K.HasAuraSupport and K.HasAuraSupport() then
        p.wantsAuras = true
    elseif sample then
        p.sampleIcons = {}
    end

    -- one event frame per plate: unit events for its own unit only
    if not sample then
        p.events = CreateFrame("Frame")
        p.events.plate = p
    end
    if p.flat then
        -- the plate's back: these stay in the flat batch, every other frame draws above it (NP.LiftPlate)
        p.batch = {}
        for _, f in ipairs({ p.holder, root, box, health, p.levelFrame, p.threatBox, p.targetGlow, p.levelGlow,
            p.threatGlow, p.discGlow, p.threatFx.soft, p.below, p.castAnchor, p.cast and p.cast.important.soft }) do
            p.batch[f] = true
        end
    end
    return p
end

-- The flat batch keeps only frames whose sublayers give the old order (p.batch); the rest each get the plate's
-- strata, as other plate addons do for their text, aura and marker frames. A frame with only an inherited strata
-- falls back into the batch, so every one is set (parents first: a parent's strata change resets its children's
-- strata and levels, so each keeps the level it had). Run as a plate is claimed, again for new parts
-- (NP.LateParts, new aura rows); aura buttons made later are lifted as they are styled. A frame left out with
-- only an inherited strata under a lifted one (the soft glows) is drawn in the batch, by its sublayer.
-- (a frame the game won't let us read, like an aura icon on a restricted unit, is left as it is, with its children:
-- an error here would cost the whole claim and leave Blizzard's plate up)
function NP.LiftTree(f, strata, force, batch, list, levels)
    local okF, forbidden = pcall(f.IsForbidden, f)
    if not okF or forbidden then return end
    local lift = not (batch and batch[f])
    if lift and (force or f.npLifted ~= strata) then
        local okL, level = pcall(f.GetFrameLevel, f)
        if not okL then return end
        force = true
        list[#list + 1] = f
        levels[#levels + 1] = level
    end
    -- (children of a frame set again lose theirs: forced)
    local kids = { pcall(f.GetChildren, f) }
    if not kids[1] then return end
    for i = 2, #kids do NP.LiftTree(kids[i], strata, lift and force, batch, list, levels) end
end
function NP.LiftFrom(f, strata, batch, force)
    local list, levels = {}, {}
    NP.LiftTree(f, strata, force, batch, list, levels)
    for i = 1, #list do
        local frame = list[i]
        if pcall(frame.SetFrameStrata, frame, strata) then
            pcall(frame.SetFrameLevel, frame, levels[i])
            frame.npLifted = strata
        end
    end
    return #list
end
-- the parts made after the plate was built: the bar's edge glow, the cast icon divider, the liquid bars' frame (NP.Sab)
function NP.LateParts(p)
    local look, cast = p.health.fuiLook, p.cast
    return look and look.edgeClip, cast and cast.FlareUI_Divider, p.sabTop
end
-- a held plate: its parts lifted to its game plate's strata (once; again only after new parts or another strata)
function NP.LiftPlate(p)
    if not (p.flat and p.gamePlate) then return end
    local ok, strata = pcall(p.gamePlate.GetFrameStrata, p.gamePlate)
    if not ok or type(strata) ~= "string" then return end
    if strata ~= p.liftStrata then p.liftStrata, p.liftDirty = strata, true end
    if not p.liftDirty then
        local a, b, c = NP.LateParts(p)
        if (a and a.npLifted ~= strata) or (b and b.npLifted ~= strata) or (c and c.npLifted ~= strata) then
            p.liftDirty = true
        else
            return
        end
    end
    p.liftDirty = nil
    local ok, err = pcall(NP.LiftFrom, p.holder, strata, p.batch)
    if not ok and ns.LogError then ns.LogError("Nameplates Lift", err) end
end
-- one aura button made later (ns.AuraGroups' initializeFrame): lifted now on a held plate, else at the next claim
function NP.LiftButton(p, button)
    if not p.flat then return end
    if p.liftStrata and p.unit then NP.LiftFrom(button, p.liftStrata, nil) else p.liftDirty = true end
end

--------------------------------------------------
-- 4. LAYOUT (on settings change; never on a health tick)
--------------------------------------------------
-- What Blizzard's own plates show by default (its Info Display setting's default: health value and/or
-- percent), read from the game's stored default in its own bit layout (CvarUtil.lua)
function NP.BlizzardHealthDefault()
    if C.healthDefault then return C.healthDefault end
    local set = {}
    local ok, value = pcall(C_CVar.GetCVarDefault, "nameplateInfoDisplay")
    local T = Enum.NamePlateInfoDisplay
    if ok and type(value) == "string" and T and bit then
        local function Has(index)
            index = index - 1
            local byte = value:byte(2 + math_floor(index / 6))
            return byte ~= nil and bit.band(byte, bit.lshift(1, index % 6)) ~= 0
        end
        local n = 0
        if Has(T.CurrentHealthValue) then n = n + 1; set.value = n end
        if Has(T.CurrentHealthPercent) then n = n + 1; set.percent = n end
    else
        set.percent = 1
    end
    C.healthDefault = set
    return set
end

-- Bar text slots, as the unit frames' (BarText.lua): the saved picks, or Left = First Name and Right =
-- Blizzard's default health text. Plates always show the first name only.
function NP.TextSlots(db)
    local stored = db.barText and db.barText.health
    local out = {}
    for _, slot in ipairs(BT.SLOTS) do
        local set = stored and stored[slot]
        if not set then
            set = (slot == "left" and { firstname = 1 }) or (slot == "right" and NP.BlizzardHealthDefault()) or {}
        end
        -- (Full Name stays Full Name: in older versions it was read as First Name, so plates never showed
        -- surnames; NP.UpdateName reads p.nameFull)
        local copy = {}
        for k, v in pairs(set) do copy[k] = v end
        out[slot] = copy
    end
    return out
end

-- Level: Box (a square in the plate's own background and border) or Disc (the unit frames' level
-- disc), each as tall as the plate, beside the bar on the Level Side; Follow Name puts the level in
-- front of the name. (An old "ring" pick reads as Disc.)
C.LEVEL_DISC = "UI-HUD-UnitFrame-SmallCircle"
C.DISC_SCALE = 1.08   -- the disc a little taller than the plate
C.DISC_INNER = 0.32   -- (the share cut off each side of the disc art for the level box's inside)
C.PLATE_EDGE = 12     -- the border's width on plates (thinner than the 16 of buttons: plates are often drawn larger)
function NP.LayoutLevel(p, db, boxH)
    local mode = db.level or "box"
    if mode == "ring" then mode = "disc" end
    p.levelSide = db.levelSide == "right" and "right" or "left"
    p.levelFollow = mode == "name"
    -- (Follow Name on the Right: the level after the name instead of in front)
    p.levelAfter = p.levelFollow and p.levelSide == "right"
    p.levelShown = mode == "box" or mode == "disc"
    for _, r in ipairs({ p.levelArt, p.levelFrame, p.level }) do r:ClearAllPoints() r:Hide() end
    p.levelAnchor = nil
    if not p.levelShown then return end
    ApplyFontTo(p.level, db.levelFont)
    local right = p.levelSide == "right"
    local holder
    if mode == "box" then
        holder = p.levelFrame
        holder:SetSize(boxH, boxH)
        local bgIn = p.bgInset or 0
        NP.Background(holder, bgIn, p.bgCut or bgIn, (db.bgOpacity or 90) / 100)
        -- (inside the border: the middle of the level disc's art, its dark shaded inside without
        -- the round frame, so the box and the disc look alike behind the number)
        if not p.levelInner then p.levelInner = holder:CreateTexture(nil, "BACKGROUND", nil, -5) end
        local info = C_Texture.GetAtlasInfo(C.LEVEL_DISC)
        if info and info.file and info.leftTexCoord then
            local l, r, t, b = info.leftTexCoord, info.rightTexCoord, info.topTexCoord, info.bottomTexCoord
            local f = C.DISC_INNER
            p.levelInner:SetTexture(info.file)
            p.levelInner:SetTexCoord(l + (r - l) * f, r - (r - l) * f, t + (b - t) * f, b - (b - t) * f)
            p.levelInner:ClearAllPoints()
            local inIn = p.edgeFile and bgIn or 1
            p.levelInner:SetPoint("TOPLEFT", holder, "TOPLEFT", inIn, -inIn)
            p.levelInner:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -inIn, inIn)
            p.levelInner:Show()
        else
            p.levelInner:Hide()
        end
        if p.edgeFile then
            p.levelBorder:SetBackdrop({ edgeFile = p.edgeFile, edgeSize = p.edgeSize })
            local c = ns.BORDER_COLOR
            p.levelBorder:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
            p.levelBorder:Show()
        else
            p.levelBorder:Hide()
        end
        holder:Show()
    else
        holder = p.levelArt
        if C_Texture.GetAtlasInfo(C.LEVEL_DISC) then holder:SetAtlas(C.LEVEL_DISC) else holder:SetTexture("Interface\\CHARACTERFRAME\\TempPortraitAlphaMask") end
        holder:SetSize(boxH * C.DISC_SCALE, boxH * C.DISC_SCALE)
        holder:Show()
    end
    local gap = holder == p.levelArt and -1 or 1   -- (the disc sits 2 px closer than the box)
    holder:SetPoint(right and "LEFT" or "RIGHT", p.box, right and "RIGHT" or "LEFT", right and gap or -gap, 0)
    p.level:SetPoint("CENTER", holder, "CENTER", 0, 0)
    p.level:Show()
    p.levelAnchor = holder
end

-- Class Icon (per type, players only; Off · Left · Right): a round class icon, the round aura
-- icons' look, beside the bar on its side; past the level box or disc when that sits on the same side (never
-- moving it). The threat box goes further out still. Not on Name Only plates.
C.CLASS_RING = "talents-node-circle-gray"   -- (Auras.lua's round rim and mask)
C.CLASS_MASK = "talents-node-circle-mask"
C.CLASS_SCALE = 1.15   -- a little taller than the plate, as the disc
function NP.LayoutClassIcon(p, db, boxH)
    local pick = db.classIcon
    local side = NP.PlayerKind(db.kind) and (pick == "left" or pick == "right") and pick or nil
    p.classSide, p.classAnchor = side, nil
    p.classIcon:ClearAllPoints()
    p.classMask:ClearAllPoints()
    p.classRing:ClearAllPoints()
    p.classIcon:Hide()
    p.classRing:Hide()
    if not side then return end
    local size = math_floor(boxH * C.CLASS_SCALE + 0.5)
    local right = side == "right"
    local inner = (p.levelAnchor and p.levelSide == side) and p.levelAnchor or p.box
    p.classIcon:SetSize(size, size)
    p.classIcon:SetPoint(right and "LEFT" or "RIGHT", inner, right and "RIGHT" or "LEFT", right and 2 or -2, 0)
    local ignore = TextureKitConstants and TextureKitConstants.IgnoreAtlasSize
    p.classMask:SetAtlas(C.CLASS_MASK, ignore)
    p.classMask:SetAllPoints(p.classIcon)
    p.classRing:SetAtlas(C.CLASS_RING, ignore)
    p.classRing:SetAllPoints(p.classIcon)
    local c = ns.BORDER_COLOR
    p.classRing:SetVertexColor(c.r, c.g, c.b)
    p.classAnchor = p.classIcon
    if p.unit and not p.sample then NP.UpdateClassIcon(p) end
end
-- the unit's class art (shown once known; the place is kept either way so the sides don't jump)
function NP.PaintClassIcon(p, class)
    local atlas = class and canaccessvalue(class) and GetClassAtlas and GetClassAtlas(class)
    if p.classAnchor and atlas and C_Texture.GetAtlasInfo(atlas) then
        p.classIcon:SetAtlas(atlas)
        p.classIcon:Show()
        p.classRing:Show()
    else
        p.classIcon:Hide()
        p.classRing:Hide()
    end
end
function NP.UpdateClassIcon(p)
    if not (p.classAnchor and p.unit) then return NP.PaintClassIcon(p, nil) end
    local _, class = UnitClass(p.unit)
    NP.PaintClassIcon(p, class)
end

-- THREAT PERCENTAGE'S PLACE: never over the name. A box in the level box's look,
-- shown while there is threat. Its own box always, never in the
-- level's place. On the side the player picks (threatSide, Right by default), always
-- further out than the level: past the level box or disc on that side, else beside the bar. It fits
-- "100%" in the level's font. The quest icon, marker and Crowd Control on that side move out while it
-- shows. Not on Name Only plates.
C.THREAT_BOX_PAD = 6   -- room round the text in the box
function NP.PlaceThreatBox(box)
    box:ClearAllPoints()
    if box.aLeft then
        box:SetPoint("RIGHT", box.aTo, "LEFT", -1, 0)
    else
        box:SetPoint("LEFT", box.aTo, "RIGHT", 1, 0)
    end
end
function NP.LayoutThreat(p, db)
    local fs, box = p.threatText, p.threatBox
    fs:ClearAllPoints()
    box:ClearAllPoints()
    box:Hide()
    box.place = nil
    p.threatBoxShown = false
    p.threatInLevel = false
    p.threatBoxOn = db.threatPercent and db.threatPercent ~= "off" and not p.nameOnly and not p.hiddenPlate or false
    p.threatSide = db.threatSide == "left" and "left" or "right"
    -- (outside the level box or disc when it sits on the same side; Follow Name has none)
    local inner = (p.classAnchor and p.classSide == p.threatSide and p.classAnchor)
        or (p.levelAnchor and p.levelSide == p.threatSide and p.levelAnchor) or p.box
    local boxH = p.boxH or db.height
    local textW = p.threatTextW
    if db.threatPercent and db.threatPercent ~= "off" and not p.inPlace then
        -- as wide as "100%" in that font (never narrower than a square). Measured while parked, Name Only too; a
        -- switch in place on the game plate (NP.SwitchLook) takes this width (NP.CanSwitch)
        ApplyFontTo(fs, db.levelFont)
        fs:SetText("100%")
        textW = fs:GetStringWidth()
        fs:SetText("")
        if not (canaccessvalue(textW) and type(textW) == "number" and textW > 0) then textW = boxH * 1.7 end
        p.threatTextW, p.threatTextGen = textW, state.lookGen
    end
    if p.threatBoxOn then
        local boxW = math_max(boxH, math_floor((textW or boxH * 1.7) + C.THREAT_BOX_PAD + 0.5))
        box:SetSize(boxW, boxH)
        -- (anchored only while it shows: NP.Anchored)
        box.aTo, box.aLeft = inner, p.threatSide == "left"
        NP.Anchored(box, NP.PlaceThreatBox)
        local bgIn = p.bgInset or 0
        NP.Background(box, bgIn, p.bgCut or bgIn, (db.bgOpacity or 90) / 100)
        if p.edgeFile then
            p.threatBoxBorder:SetBackdrop({ edgeFile = p.edgeFile, edgeSize = p.edgeSize })
            local c = ns.BORDER_COLOR
            p.threatBoxBorder:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
            p.threatBoxBorder:Show()
            p.borderDirty = true   -- (and your target's or threat's colour on it again: NP.PaintBorder)
        else
            p.threatBoxBorder:Hide()
        end
        fs:SetPoint("CENTER", box, "CENTER", 0, 0)
        NP.PlaceGlow(p.threatGlow, box, boxW, boxH)
    end
    -- (a plate laid out again while held: DoesItDie's bar follows, NP.DieProxy)
    if p.gamePlate then pcall(NP.DieProxy, p.gamePlate, p) end
end

-- Debuffs and buffs share the row above the plate, half each; one alone takes the whole width
-- AURA POSITIONS (per type, saved as auraRows): with both rows on, One Line (the
-- default: side by side, half the width each), Buffs on Top or Debuffs on Top (each its own line, the
-- whole width, one line at most, one above the other). Returns "buffsTop" / "debuffsTop", or nil.
function NP.AuraStack(db)
    if db.debuffs == "off" or db.buffs == "off" then return nil end
    local v = db.auraRows
    if v == "buffsTop" or v == "debuffsTop" then return v end
end
-- The rows' room: Width and 4 px on each side, whatever the border takes (with the plate fitted close to its border
-- a row would lose an icon for 2 px). They hang out past the plate by what it is narrower (NP.AuraOverhang).
C.AURA_ROOM = 4
function NP.AuraRoom(p, db)
    return math_max(p.plateW or db.width, db.width + 2 * C.AURA_ROOM)
end
function NP.AuraOverhang(p, db)
    return (NP.AuraRoom(p, db) - (p.plateW or db.width)) / 2
end
function NP.AuraRowWidth(p, db)
    local w = NP.AuraRoom(p, db)
    if db.debuffs ~= "off" and db.buffs ~= "off" and not NP.AuraStack(db) then return math_floor((w - C.AURA_GAP) / 2) end
    return w
end
-- where a row above the plate starts: buffs "left", debuffs "right", the one shown alone (or each of
-- two stacked lines) "center" (nil: not a row above the plate)
function NP.AuraRowSide(db, place)
    if place ~= "debuffs" and place ~= "buffs" then return nil end
    -- (a row with the whole width: Aura Alignment, per type)
    if db.debuffs == "off" or db.buffs == "off" or NP.AuraStack(db) then
        local align = db.auraAlign
        return (align == "left" or align == "right") and align or "center"
    end
    return place == "buffs" and "left" or "right"
end
-- how many icons of a size fit one line of it; each takes two lines at most (C.AURA_LINES), one
-- when the rows are stacked
function NP.AuraPerLine(p, db, size)
    return math_max(1, math_floor((NP.AuraRowWidth(p, db) + C.AURA_GAP) / (size + C.AURA_GAP)))
end
function NP.AuraCount(p, db, size, max)
    local lines = NP.AuraStack(db) and 1 or C.AURA_LINES
    return math_max(1, math.min(max or 1, lines * NP.AuraPerLine(p, db, size)))
end

-- The marks beside the plate (the bar and its level box or disc), SIDE_GAP from it as the level box:
--   the quest mark on the side away from the level (the right with no level beside the bar), its
--   progress outside it; crowd control on the right and defensives on the left, the same distance
--   out, past the quest mark on its side; the raid marker on the left, past the defensives.
-- Target Highlight arrows sit right against the plate; while one shows, everything on its side makes
-- room for it (p.sideRoom). NP.UpdateTargetLook asks for a new layout when they come and go.
-- Name Only plates show the quest mark and its progress right of the name's text, as the type's Quest
-- Marks say. The name string is a whole plate wide, so its text's own width says where the text ends (a
-- secret or unreadable width: right of the plate's box).
function NP.PlaceNameOnlyQuest(p, iconOn)
    if iconOn == nil then iconOn = p.quest:IsShown() end
    p.quest:ClearAllPoints()
    p.questText:ClearAllPoints()
    local ok, width = pcall(p.name.GetStringWidth, p.name)
    local box = p.name:GetWidth()
    if ok and canaccessvalue(width) and type(width) == "number" and width > 0 and canaccessvalue(box) then
        width = math.min(width, box or 0)
        p.quest:SetPoint("LEFT", p.name, "CENTER", width / 2 + C.QUEST_GAP, 0)
    else
        p.quest:SetPoint("LEFT", p.box, "RIGHT", C.QUEST_GAP, 0)
    end
    if iconOn then p.questText:SetPoint("LEFT", p.quest, "RIGHT", 1, 0)
    else p.questText:SetPoint("LEFT", p.quest, "LEFT", 0, 0) end
    p.questText:SetJustifyH("LEFT")
end
-- The quest mark and progress's side: the one picked in Quest Marks (questSide), else the side
-- the level box or disc leaves free, right by default. Past a level or class icon on the same side.
function NP.QuestSide(db, p, auto)   -- (auto: the side with no pick)
    local pick = not auto and db and db.questSide
    if pick == "left" or pick == "right" then return pick end
    if p then
        return ((p.levelAnchor and p.levelSide == "right") or (p.classAnchor and p.classSide == "right")) and "left" or "right"
    end
    local mode = db and db.level or "box"
    local shown = mode == "box" or mode == "disc" or mode == "ring"
    return (shown and db and db.levelSide == "right") and "left" or "right"
end
function NP.PlaceSides(p, iconOn, textOn)
    -- (the threat box is the outermost on its side, past a level there: NP.LayoutThreat)
    local threatShown = p.threatBoxShown
    local leftOf = (threatShown and p.threatSide == "left" and p.threatBox)
        or (p.classAnchor and p.classSide == "left" and p.classAnchor)
        or (p.levelAnchor and p.levelSide ~= "right" and p.levelAnchor) or p.box
    p.rightOf = (threatShown and p.threatSide == "right" and p.threatBox)
        or (p.classAnchor and p.classSide == "right" and p.classAnchor)
        or (p.levelAnchor and p.levelSide == "right" and p.levelAnchor) or p.box
    p.leftOf = leftOf
    if p.questie then pcall(NP.FixQuestie, p) end
    local gap, questGap = C.SIDE_GAP, C.QUEST_GAP
    local roomLeft, roomRight = NP.ArrowRoom(p, "left"), NP.ArrowRoom(p, "right")
    p.sideRoom = p.sideRoom or {}
    p.sideRoom.left, p.sideRoom.right = roomLeft, roomRight
    p.quest:ClearAllPoints()
    p.questText:ClearAllPoints()
    p.raid:ClearAllPoints()
    local questRight = NP.QuestSide(PDB(p), p) == "right"
    p.questSide = questRight and "right" or "left"
    local outer = { left = leftOf, right = p.rightOf }
    -- (placed even while hidden: whatever shows them later finds them in place)
    -- (the progress beside the icon, or in its place with Objective Icon off)
    if iconOn == nil then iconOn, textOn = p.quest:IsShown(), p.questText:IsShown() end
    if p.nameOnly then
        NP.PlaceNameOnlyQuest(p, iconOn)
    elseif questRight then
        p.quest:SetPoint("LEFT", p.rightOf, "RIGHT", questGap + roomRight, 0)
        if iconOn then p.questText:SetPoint("LEFT", p.quest, "RIGHT", 1, 0)
        else p.questText:SetPoint("LEFT", p.rightOf, "RIGHT", gap + 1 + roomRight, 0) end
    else
        p.quest:SetPoint("RIGHT", leftOf, "LEFT", -questGap - roomLeft, 0)
        if iconOn then p.questText:SetPoint("RIGHT", p.quest, "LEFT", -1, 0)
        else p.questText:SetPoint("RIGHT", leftOf, "LEFT", -gap - 1 - roomLeft, 0) end
    end
    p.questText:SetJustifyH(questRight and "LEFT" or "RIGHT")
    if textOn then outer[p.questSide] = p.questText
    elseif iconOn then outer[p.questSide] = p.quest end
    -- (the quest art is mostly empty round its mark: what sits past it comes in by that much)
    local pad = { left = 0, right = 0 }
    if outer[p.questSide] == p.quest then pad[p.questSide] = p.questPad or 0 end
    -- The raid marker: as the quest icon, on the other side of the plate (quest icon
    -- right, marker left; level box on the right moves the quest icon left, the marker right), the
    -- same gap from the plate. The aura row on its side (Defensives left, Crowd Control right) goes past
    -- it. Name Only: over the name (the box is a whole plate wide round a short name).
    local markerSide = (not p.nameOnly) and (questRight and "left" or "right") or nil
    if p.nameOnly then
        p.raid:SetPoint("BOTTOM", p.name, "TOP", 0, 2)
    elseif markerSide == "left" then
        p.raid:SetPoint("RIGHT", leftOf, "LEFT", -gap - roomLeft, 0)
    else
        p.raid:SetPoint("LEFT", p.rightOf, "RIGHT", gap + roomRight, 0)
    end
    -- (past the quest mark or the marker the room is already in)
    local ccRoom = outer.right == p.rightOf and roomRight or 0
    local defRoom = outer.left == leftOf and roomLeft or 0
    local auras = p.auras
    if auras then
        -- (Swap Sides: crowd control left, defensives right; NP.BigSide)
        local tdb = PDB(p)
        for _, place in ipairs(C.BIG_PLACES) do
            local entry = auras[place]
            -- (a row not in use keeps no anchors, as in LayoutAuras)
            if entry then entry.container:ClearAllPoints() end
            if entry and entry.used then
                if NP.BigSide(tdb, place) == "right" then
                    if markerSide == "right" then
                        entry.container:SetPoint("LEFT", p.raid, "RIGHT", C.AURA_SIDE_GAP, 0)
                    else
                        entry.container:SetPoint("LEFT", outer.right, "RIGHT", C.AURA_SIDE_GAP - pad.right + ccRoom, 0)
                    end
                elseif markerSide == "left" then
                    entry.container:SetPoint("RIGHT", p.raid, "LEFT", -C.AURA_SIDE_GAP, 0)
                else
                    entry.container:SetPoint("RIGHT", outer.left, "LEFT", -C.AURA_SIDE_GAP + pad.left - defRoom, 0)
                end
            end
        end
    end
    pad.left, pad.right = pad.left - defRoom, pad.right - ccRoom   -- (the preview's icons: what their side comes in by)
    p.sideLeft, p.sideRight, p.sidePad = outer.left, outer.right, pad
    local arrows = p.arrows
    if arrows then
        local left, right = arrows.left, arrows.right
        left:ClearAllPoints()
        left:SetPoint("RIGHT", leftOf, "LEFT", -1, 0)
        right:ClearAllPoints()
        right:SetPoint("LEFT", p.rightOf, "RIGHT", 1, 0)
        NP.PlaceTopArrow(p)
        for _, a in pairs(arrows) do a:SetSize(a.w or 16, a.h or 16) end
    end
end

-- Arrow Position Top: above everything over the plate, the name above it and both aura rows, each as
-- tall as its icons, so it never sits behind them
C.ABOVE_ROWS = { "debuffs", "buffs" }
function NP.ArrowTop(p)
    local db = PDB(p)
    local top = 0
    for _, place in ipairs(C.ABOVE_ROWS) do
        if db and db[place] and db[place] ~= "off" then
            local isDebuff = place == "debuffs"
            local size = isDebuff and db.debuffSize or db.buffSize or 18
            local look = NP.LiveLook(size, isDebuff, db)
            top = math_max(top, C.AURA_GAP + NP.AuraLift(db, place) + (look and look.cellHeight or size))
        end
    end
    return (p.nameAboveLift or 0) + top + 2
end
function NP.PlaceTopArrow(p)
    local top = p.arrows and p.arrows.top
    if not top then return end
    -- (only Arrow Position Top ever shows it: other positions skip the aura look work, and
    -- NP.UpdateTargetLook places it first if it shows later)
    if (PDB(p).targetArrowSide or "both") ~= "top" then top.unplaced = true return end
    top.unplaced = nil
    top:ClearAllPoints()
    top:SetPoint("BOTTOM", p.box, "TOP", 0, NP.ArrowTop(p))
end

-- CROWD CONTROL right of the plate and DEFENSIVES left, or the other way round with Swap Sides (per type
-- ccSwap, off)
C.BIG_PLACES = { "cc", "defensives" }
function NP.BigSide(tdb, place)
    local right = place == "cc"
    if tdb and tdb.ccSwap then right = not right end
    return right and "right" or "left"
end
-- the room a shown arrow takes on its side of the plate
function NP.ArrowRoom(p, side)
    local a = p.arrows and p.arrows[side]
    return a and a:IsShown() and (a.w or 16) + 1 or 0
end

local function RequestSideLayout(p, iconOn, textOn)
    if paint.plate ~= p then
        NP.PlaceSides(p, iconOn, textOn)
        return
    end
    paint.PlaceSides = true
    if iconOn ~= nil then paint.questIcon, paint.questText = iconOn, textOn end
end

-- Your target stands out: its border in the target colour (Border), a tint over its bar (Bar Colour),
-- a soft glow round it (Outer Glow) and the arrows. Everything else draws as it was.
-- MOUSEOVER HIGHLIGHT (Targeting, shared): which parts light up on the plate under
-- the mouse: Border (a lighter border, NP.PaintBorder), Bar (p.highlight's light) and Outer Glow (the
-- target's glow). Border and Bar by default; saved as a list, "none" for nothing.
function NP.HoverParts()
    local db = DB()
    local v = db and db.mouseoverHighlight
    if type(v) ~= "string" then v = "border,bar" end
    local parts = {}
    for token in v:gmatch("[^,]+") do parts[token] = true end
    return parts
end
function NP.UpdateTargetLook(p)
    local db = PDB(p)
    local plain = not p.nameOnly and not p.hiddenPlate and not p.unitHidden
    local on = p.targetShown and plain
    -- (the plate under the mouse takes the glow too, with Mouseover Highlight's Outer Glow)
    local glow = (on and db.targetGlow) or (plain and not p.sample and state.mouseover == p and NP.HoverParts().glow) or false
    p.targetTint:SetShown(on and db.targetBarColor and true or false)
    p.targetGlow:SetShown(glow and true or false)
    -- (the level box or disc glows with it: they and the bar read as one plate)
    p.levelGlow:SetShown(glow and p.levelFrame:IsShown() and true or false)
    p.threatGlow:SetShown(glow and p.threatBoxShown and true or false)
    p.discGlow:SetShown(glow and p.levelAnchor == p.levelArt and p.levelArt:IsShown() and true or false)
    if glow then ApplyVisual(p, "PaintGlow") end
    local art = C.ARROWS[db.targetArrows or "off"]
    local where = db.targetArrowSide or "both"
    local want = { left = where == "both" or where == "left", right = where == "both" or where == "right", top = where == "top" }
    -- Layout positions even the hidden arrows. Selecting a target only toggles them.
    local moved = false
    for side, a in pairs(p.arrows) do
        local show = (on or (p.sample and p.sampleTarget)) and art and want[side] or false
        if show and not a:IsShown() then a.time = 0 end
        if show and a.unplaced then NP.PlaceTopArrow(p) end
        a:SetShown(show and true or false)
        if side ~= "top" and NP.ArrowRoom(p, side) ~= (p.sideRoom and p.sideRoom[side] or 0) then moved = true end
    end
    -- (what sits beside the plate makes room for the arrows, or comes back)
    if moved and p.quest then RequestSideLayout(p) end
end

-- The soft glow's eight pieces round a frame (to), gw x gh in size: four rounded corners, four
-- straight edges between them (a side shorter than two corners gets none)
-- A glow out of sight keeps no anchors: anchored, its frame and eight pieces were laid out again with every
-- move of the plate, and Stacking Nameplates moves forty plates every frame in a crowd (unanchored: 12-18%
-- more FPS). Its place is kept, and taken as it shows.
function NP.GlowShown(self)
    if self.gPending then NP.PlaceGlow(self, self.gTo, self.gW, self.gH, self.gSize) end
end
function NP.GlowHidden(self)
    self.gPending = true
    self:ClearAllPoints()
    for _, t in ipairs(self.parts) do t:ClearAllPoints() end
end
function NP.PlaceGlow(glowFrame, to, gw, gh, glowSize)
    glowFrame.gTo, glowFrame.gW, glowFrame.gH, glowFrame.gSize = to, gw, gh, glowSize
    if not glowFrame.gHooked then
        glowFrame.gHooked = true
        glowFrame:HookScript("OnShow", NP.GlowShown)
        glowFrame:HookScript("OnHide", NP.GlowHidden)
    end
    if not glowFrame:IsVisible() then
        if not glowFrame.gPending then NP.GlowHidden(glowFrame) end
        return
    end
    glowFrame.gPending = nil
    local size, inset = glowSize or C.GLOW_SIZE, C.GLOW_IN   -- (glowSize: a smaller glow, Highlight Important Casts)
    local k = size / C.GLOW_FADE                      -- (screen px per art px)
    local c = C.GLOW_CORNER / C.GLOW_ART               -- (a corner piece's share of the art)
    local f = C.GLOW_FADE / C.GLOW_ART                 -- (an edge piece's depth in the art)
    local out = size - inset                           -- (how far the glow reaches past the edge)
    local inner = (C.GLOW_CORNER - C.GLOW_FADE) * k + inset   -- (how far a corner reaches in)
    glowFrame:ClearAllPoints()
    glowFrame:SetAllPoints(to)
    local t = glowFrame.parts
    for i = 1, 8 do t[i]:ClearAllPoints() end
    -- corners (each holds the whole rounded curve)
    local cs = C.GLOW_CORNER * k
    t[1]:SetSize(cs, cs) t[1]:SetPoint("TOPLEFT", to, "TOPLEFT", -out, out) t[1]:SetTexCoord(0, c, 0, c)
    t[2]:SetSize(cs, cs) t[2]:SetPoint("TOPRIGHT", to, "TOPRIGHT", out, out) t[2]:SetTexCoord(1 - c, 1, 0, c)
    t[3]:SetSize(cs, cs) t[3]:SetPoint("BOTTOMLEFT", to, "BOTTOMLEFT", -out, -out) t[3]:SetTexCoord(0, c, 1 - c, 1)
    t[4]:SetSize(cs, cs) t[4]:SetPoint("BOTTOMRIGHT", to, "BOTTOMRIGHT", out, -out) t[4]:SetTexCoord(1 - c, 1, 1 - c, 1)
    -- straight edges between them (a side shorter than two corners gets none)
    t[5]:SetPoint("BOTTOMLEFT", to, "TOPLEFT", inner, -inset) t[5]:SetPoint("BOTTOMRIGHT", to, "TOPRIGHT", -inner, -inset)
    t[5]:SetHeight(size) t[5]:SetTexCoord(c, 1 - c, 0, f)
    t[6]:SetPoint("TOPLEFT", to, "BOTTOMLEFT", inner, inset) t[6]:SetPoint("TOPRIGHT", to, "BOTTOMRIGHT", -inner, inset)
    t[6]:SetHeight(size) t[6]:SetTexCoord(c, 1 - c, 1 - f, 1)
    t[7]:SetPoint("TOPRIGHT", to, "TOPLEFT", inset, -inner) t[7]:SetPoint("BOTTOMRIGHT", to, "BOTTOMLEFT", inset, inner)
    t[7]:SetWidth(size) t[7]:SetTexCoord(0, f, c, 1 - c)
    t[8]:SetPoint("TOPLEFT", to, "TOPRIGHT", -inset, -inner) t[8]:SetPoint("BOTTOMLEFT", to, "BOTTOMRIGHT", -inset, inner)
    t[8]:SetWidth(size) t[8]:SetTexCoord(1 - f, 1, c, 1 - c)
    t[5]:SetShown(gw > 2 * inner) t[6]:SetShown(gw > 2 * inner)
    t[7]:SetShown(gh > 2 * inner) t[8]:SetShown(gh > 2 * inner)
end

-- An arrow's small bounce towards the plate and back, C.BOUNCE_TIME each way (only a shown arrow gets an
-- OnUpdate). Not a looping Translation: that draws the arrow unmoved for one frame at each turn.
C.BOUNCE_TIME = 0.45
function NP.BounceArrow(a, elapsed)
    a.time = (a.time or 0) + elapsed
    local k = (1 - math.cos(math.pi * a.time / C.BOUNCE_TIME)) / 2
    local x, y = (a.moveX or 0) * k, (a.moveY or 0) * k
    a.tex:SetPoint("TOPLEFT", a, "TOPLEFT", x, y)
    a.tex:SetPoint("BOTTOMRIGHT", a, "BOTTOMRIGHT", x, y)
end

-- the highlight parts' look, at layout (the arrows' art turned to point at the plate)
function NP.LayoutTargetLook(p, db, boxH)
    -- Bar Colour: white added to the bar's own colour, so it gets brighter and keeps its hue
    p.targetTint:ClearAllPoints()
    p.targetTint:SetAllPoints(p.fill)
    p.targetTint:SetColorTexture(1, 1, 1, C.TARGET_LIGHT)
    p.targetGlow:ClearAllPoints()
    -- (a glow in its own colour behind the plate: the plate hides its middle, so only a soft edge
    -- about 3 px wide shows round the bar and round the level box)
    local lw, lh = p.levelFrame:GetSize()
    NP.PlaceGlow(p.targetGlow, p.box, db.width + boxH - db.height, boxH)
    NP.PlaceGlow(p.levelGlow, p.levelFrame, lw, lh)
    -- the disc's glow: round, centred on the disc (its circle is about the plate's height across)
    p.discGlow:ClearAllPoints()
    p.discGlow:SetPoint("CENTER", p.levelArt, "CENTER", 0, 0)
    p.discGlow:SetSize(boxH * C.DISC_SCALE / 0.6, boxH * C.DISC_SCALE / 0.6)
    p.arrowSize = math_max(12, math_floor(boxH * 1.2 + 0.5))
    local art = C.ARROWS[db.targetArrows or "off"]
    local POINT = { left = 0, right = math.pi, top = -math.pi / 2 }   -- (where each side's arrow points)
    local MOVE = { left = { 3, 0 }, right = { -3, 0 }, top = { 0, -3 } }
    -- each arrow's frame takes the art's own shape, turned (no empty square round a narrow arrow),
    -- p.arrowSize across the way it points
    local info = art and C_Texture.GetAtlasInfo(art[1])
    local aw, ah = info and info.width or 16, info and info.height or 16
    local horizontal = art and (art[2] == "left" or art[2] == "right")
    local along, across = horizontal and aw or ah, horizontal and ah or aw
    local k = p.arrowSize / math_max(1, across)
    for side, a in pairs(p.arrows) do
        if art then
            a.tex:SetAtlas(art[1])
            a.tex:SetRotation(POINT[side] - C.ARROW_ANGLE[art[2]])
        end
        -- (the frame is the turned art's footprint: the art turns inside it without stretching)
        if side == "top" then a.w, a.h = p.arrowSize, along * k else a.w, a.h = along * k, p.arrowSize end
        a.moveX, a.moveY = MOVE[side][1], MOVE[side][2]
    end
end

-- Under the plate, centred: what hangs below it (combo points). It moves below the cast bar while
-- one shows.
-- seen: from the cast bar's OnShow / OnHide, which also fire when the whole plate shows or hides. There the
-- cast bar counts only while it can be seen: a cast bar hidden while the plate was out of view fires no OnHide,
-- and the plate's own OnHide (cast bar still "shown") would otherwise leave the combo points under it.
function NP.PlaceBelow(p, seen)
    local cast = p.cast
    local castOn = cast and (seen and cast:IsVisible() or (not seen and cast:IsShown()))
    local under = castOn and cast or p.box
    p.below:ClearAllPoints()
    p.below:SetPoint("TOPLEFT", under, "BOTTOMLEFT", 0, -1)
    p.below:SetPoint("TOPRIGHT", p.box, "BOTTOMRIGHT", 0, -1)
end

-- The Auras section (per type, as every Auras tab row): Aura Icon Shape, Aura Swipe,
-- Aura Timer and Timer Colour, the unit frames' four, saved on the nameplates' own (auraStyle,
-- auraSwipe, auraTimer, auraTimerColor). Defaults are the look the plates had: square, both, none.
-- big: Crowd Control and Defensives, which have the first three of their own (ccStyle, ccSwipe, ccTimer; until
-- picked, they follow the plate's)
-- Fonts > Buffs & Debuffs: the plates used the target frame's Aura Timers font before it had its own, so it
-- starts as the player's copy of that one, once per profile (only the fields the player changed)
function NP.SeedAuraFont()
    local db = DB()
    if not db or rawget(db, "auraFontSeeded") then return end
    db.auraFontSeeded = true
    local UFM = ns.UnitFrames
    local ok, from = pcall(function() return UFM and UFM.FontDb and UFM.FontDb("target", "auras") end)
    local to = db.auraFont
    if not ok or type(from) ~= "table" or type(to) ~= "table" then return end
    for _, field in ipairs({ "face", "size", "flags", "enableShadow", "shadowX", "shadowY" }) do
        local value = rawget(from, field)
        if value ~= nil then to[field] = value end
    end
end

local function AuraLook(size, isDebuff, db, big)
    local style, swipe, timer = db.auraStyle, db.auraSwipe, db.auraTimer
    if big then style, swipe, timer = db.ccStyle or style, db.ccSwipe or swipe, db.ccTimer or timer end
    -- (the text in the plates' own fonts: Fonts > Buffs & Debuffs, and Crowd Control & Defensives for the big ones)
    NP.SeedAuraFont()
    local look = ns.AuraLook and ns.AuraLook.ForUnit(size, isDebuff, false, style or "square", nil,
        timer or "none", "target", { swipe = swipe or "both", timerColor = db.auraTimerColor ~= false,
        font = big and db.ccFont or db.auraFont })
    -- the debuff's type icon is for what you could dispel: not on an enemy's plate (debuffs only: buffs have
    -- none, and the mark split their look by side for nothing, so plates rebuilt their buff rows)
    if look and isDebuff and not C.FRIENDLY[db.kind] then look.noTypeIcon = true end
    -- (Blizzard plate timers: bare seconds, none on an aura longer than a minute)
    if look then look.timerKind = "plate" end
    return look
end
NP.AuraLook = AuraLook
-- LOOKS KEPT PER SETTINGS: every aura row layout built each lane's look again (three new tables) and its
-- key (a deep string of the look, ns.AuraGroups.Sig) for the same settings: 35 + 96 ms in a 15-mob pull. The live
-- plates' looks are kept until the settings change (state.lookGen, CacheType) or the Global Font does;
-- each look keeps its keys. The settings preview's (another table than the live type's) is built each time.
function NP.LiveLook(size, isDebuff, db, big, stealable)
    local cache = settings
    if not (cache and db and cache.types[db.kind] == db) then
        local look = AuraLook(size, isDebuff, db, big)
        if look and stealable then look.stealable = true end
        return look
    end
    local face = ns.GlobalFontFace and ns.GlobalFontFace() or ""
    local memo = state.looks
    if not memo or memo.gen ~= state.lookGen or memo.face ~= face then
        memo = { gen = state.lookGen, face = face, byDb = {}, sigs = setmetatable({}, { __mode = "k" }) }
        state.looks = memo
    end
    local mine = memo.byDb[db]
    if not mine then mine = {} memo.byDb[db] = mine end
    local key = size * 8 + (isDebuff and 1 or 0) + (big and 2 or 0) + (stealable and 4 or 0)
    local look = mine[key]
    if look == nil then
        look = AuraLook(size, isDebuff, db, big) or false
        if look and stealable then look.stealable = true end
        mine[key] = look
    end
    return look or nil
end
-- a kept look's key for one filter (ns.AuraGroups.Sig of the same values each time; kept beside the look, not
-- on it: the key is made from the look's own fields)
function NP.LookSig(look, size, isDebuff, filter, stamp, maxDuration)
    local memo = state.looks
    if not (look and memo and memo.gen == state.lookGen) then
        return ns.AuraGroups.Sig(size, isDebuff, look, filter, stamp, maxDuration)
    end
    local sigs = memo.sigs[look]
    if not sigs then sigs = {} memo.sigs[look] = sigs end
    local key = tostring(filter) .. "\1" .. tostring(stamp) .. "\1" .. tostring(maxDuration)
    local sig = sigs[key]
    if not sig then
        sig = ns.AuraGroups.Sig(size, isDebuff, look, filter, stamp, maxDuration)
        sigs[key] = sig
    end
    return sig
end
-- the higher of two stacked rows (NP.AuraStack) sits this far further up: the lower row's line
function NP.AuraLift(db, place)
    local stack = NP.AuraStack(db)
    if not stack then return 0 end
    local top = stack == "buffsTop" and "buffs" or "debuffs"
    if place ~= top then return 0 end
    local lowerIsDebuff = top == "buffs"
    local size = lowerIsDebuff and db.debuffSize or db.buffSize
    local look = NP.LiveLook(size, lowerIsDebuff, db)
    return (look and look.cellHeight or size) + C.AURA_GAP
end

-- The dispel type icons only on units you can help. The look already leaves them out on enemy types, but a plate
-- reused in a fight can keep its earlier type's buttons (Blizzard locks them), so the unit is asked too.
function NP.DispelSide(p)
    local AP, look = ns.AuraPolicy, ns.AuraLook
    if not (p.auras and p.unit and AP and look and look.DispelSide) then return end
    look.DispelSide(p.root, not (C.FRIENDLY[p.kind] and AP.CanDispelOn(p.unit)))
end
-- the lanes of each aura place, with Aura Filters' Hide / Show lists for "nameplates"
-- a filter string: base and the words of the ticked toggles (each word once), then rest
function NP.FilterFor(base, set, tokens, rest)
    local out, seen = base, {}
    for _, token in ipairs(tokens) do
        if set[token] then
            for word in C.FILTER_WORDS[token]:gmatch("[^|]+") do
                if not seen[word] then seen[word] = true out = out .. "|" .. word end
            end
        end
    end
    return out .. (rest or "")
end
local function AuraLanes(db)
    local lanes = {}
    local CS = ns.Conditions
    if db.debuffs ~= "off" then
        local set = CS.Set(db.debuffs, C.DEBUFF_SPEC)
        local tokens = C.DEBUFF_SPEC.tokens
        lanes[#lanes + 1] = { key = "debuffs", kind = "debuffs", place = "debuffs", isDebuff = true, policy = "none",
                              filters = { NP.FilterFor("HARMFUL", set, tokens, "|INCLUDE_NAME_PLATE_ONLY|!CROWD_CONTROL"),
                                          NP.FilterFor("HARMFUL", set, tokens) },
                              -- Hide Debuffs: the same rule
                              candidates = ns.AuraPolicy and ns.AuraPolicy.HideBuffs(db.hideDebuffs, false) or nil }
    end
    if db.buffs ~= "off" then
        local set = CS.Set(db.buffs, C.BUFF_SPEC)
        lanes[#lanes + 1] = { key = "buffs", kind = "buffs", place = "buffs", isDebuff = false, policy = "none",
                              filters = { NP.FilterFor("HELPFUL", set, C.BUFF_SPEC.tokens) }, stealable = set.purge or nil,
                              -- Hide Buffs: as the unit frames' (Blizzard's longest full duration)
                              candidates = ns.AuraPolicy and ns.AuraPolicy.HideBuffs(db.hideBuffs, false) or nil }
    end
    if db.defensives then
        lanes[#lanes + 1] = { key = "big", kind = "buffs", place = "defensives", isDebuff = false, policy = "none", filters = C.FILTERS.big }
        lanes[#lanes + 1] = { key = "external", kind = "buffs", place = "defensives", isDebuff = false, policy = "none",
                              filters = C.FILTERS.external, joinPrevious = true }
    end
    if db.cc then
        lanes[#lanes + 1] = { key = "cc", kind = "debuffs", place = "cc", isDebuff = true, policy = "none", filters = C.FILTERS.cc }
    end
    for _, lane in ipairs(lanes) do lane.filter = lane.filters[1] end
    if ns.AuraPolicy and ns.AuraPolicy.ApplyHidden then lanes = ns.AuraPolicy.ApplyHidden(lanes, "nameplates") end
    -- an always-show row sits in its row's place, with that row's fallbacks
    for _, lane in ipairs(lanes) do
        if not lane.filters then lane.filters = { lane.filter } end
    end
    return lanes
end
-- a live type's lanes, grouped by place, kept as its looks are (NP.LiveLook; and Aura Filters' list version)
function NP.LanesFor(db)
    local stamp = ns.HiddenAuras and ns.HiddenAuras.stamp
    local cache, memo = settings, state.lanes
    local live = cache and cache.types[db.kind] == db
    if live and memo and memo.gen == state.lookGen and memo.stamp == stamp and memo.byDb[db] then return memo.byDb[db] end
    local byPlace = { debuffs = {}, buffs = {}, cc = {}, defensives = {} }
    for _, lane in ipairs(AuraLanes(db)) do
        local list = byPlace[lane.place]
        if list then list[#list + 1] = lane end
    end
    if live then
        if not (memo and memo.gen == state.lookGen and memo.stamp == stamp) then
            memo = { gen = state.lookGen, stamp = stamp, byDb = {} }
            state.lanes = memo
        end
        memo.byDb[db] = byPlace
    end
    return byPlace
end

-- WHOSE AURAS (a new plate cost about a millisecond, so a big pull was one long frame). Giving a
-- row (an aura container) its unit makes the game read that unit's auras. So only rows the type uses get one,
-- and when several plates arrive at once their rows follow over the next frames, AURAS_A_FRAME plates each. A
-- plate is asked for its own unit then, so one let go meanwhile is skipped; a row still on an earlier unit is
-- cleared before the plate shows.
C.AURAS_A_FRAME = 2
NP.AuraQueue = { list = {}, driver = CreateFrame("Frame") }
NP.AuraQueue.driver:Hide()
NP.AuraQueue.driver:SetScript("OnUpdate", function(self)
    local list = NP.AuraQueue.list
    for _ = 1, C.AURAS_A_FRAME do
        local p = table.remove(list, 1)
        if not p then break end
        p.aurasQueued = nil
        NP.SetAuraUnits(p)
    end
    if not list[1] then self:Hide() end
end)
-- every row of a plate on the plate's unit now, or on none
function NP.SetAuraUnits(p)
    if not p.auras then return end
    local unit = not (p.hiddenPlate or p.unitHidden) and p.unit or nil
    for _, entry in pairs(p.auras) do
        local want = entry.used and unit or "none"
        if entry.unit ~= want then
            entry.unit = want
            pcall(entry.container.SetUnit, entry.container, want)
        end
    end
end
-- a plate just claimed: its rows now, or after the plates before it
function NP.QueueAuras(p)
    if not p.auras or p.aurasQueued then return end
    p.aurasQueued = true
    local queue = NP.AuraQueue
    queue.list[#queue.list + 1] = p
    queue.driver:Show()
end
-- off the queue only: the rows keep their unit (a plate kept on its game plate, Release)
function NP.UnqueueAuras(p)
    if not p.aurasQueued then return end
    p.aurasQueued = nil
    local list = NP.AuraQueue.list
    for i = #list, 1, -1 do if list[i] == p then table.remove(list, i) end end
end
-- Each SetUnit makes Blizzard's container register its events again and read every aura (so does
-- every show and hide): a plate's four rows are switched only when they must be
function NP.ClearAuras(p)
    if not p.auras then return end
    NP.UnqueueAuras(p)
    for _, entry in pairs(p.auras) do
        if entry.unit ~= "none" then
            entry.unit = "none"
            pcall(entry.container.SetUnit, entry.container, "none")
        end
    end
end

-- NEW ROWS ONE A FRAME. A row's first group makes Blizzard build ten buttons at once (it hides how many auras
-- a unit has), so a live plate's first layout cost 18-38 ms: a pull showing new plates was one long frame. A live
-- plate's rows never built come one a frame, debuffs first, in the frame's time budget (ns.WorkLeft); the rest
-- wait in NP.RowQueue. Built rows, samples and Test in Game: all at once, as before.
C.AURA_ROW_ORDER = { "debuffs", "cc", "buffs", "defensives" }
NP.RowQueue = { list = {}, driver = CreateFrame("Frame"), done = 0 }
NP.RowQueue.driver:Hide()
-- whether one more new row fits in this frame (the first always does)
function NP.RowAllowed()
    local q, now = NP.RowQueue, GetTime()
    if q.at ~= now then q.at, q.done = now, 0 end
    return ns.WorkLeft(q.done, 1)
end
function NP.QueueRows(p)
    if p.rowsQueued then return end
    p.rowsQueued = true
    local q = NP.RowQueue
    q.list[#q.list + 1] = p
    q.driver:Show()
end

-- onlyNew: a later frame's next row (NP.MoreRows, NP.WarmStep): the rows already built and the rows still
-- waiting were laid out by the plate's layout and stay as they are; only the one new row is built
local function LayoutAuras(p, db, onlyNew)
    if not p.auras then return end
    p.testAuras = nil   -- (Test in Game draws its sample auras again, to the new layout)
    local byPlace = NP.LanesFor(db)
    local sortMethod, sortDirection = ns.AuraOrder.Options("default", false, true)
    -- (the one new row this layout may build, if any: NEW ROWS ONE A FRAME above)
    local stagger = (p.unit or p.claimUnit or p.warming) and not p.sample and not NP.testKind and not p.nameOnly
    if not stagger then onlyNew = nil end   -- (no row a frame now, as for Test in Game: every row at once)
    local allowNew, pending
    if stagger then
        for _, place in ipairs(C.AURA_ROW_ORDER) do
            local entry = p.auras[place]
            if entry and not entry.all and #byPlace[place] > 0 then
                if NP.RowAllowed() then
                    allowNew = place
                    NP.RowQueue.done = NP.RowQueue.done + 1
                end
                break
            end
        end
    end
    for place, entry in pairs(p.auras) do
        local container = entry.container
        local list = byPlace[place]
        if onlyNew and place ~= allowNew and (entry.all or entry.waiting) then
            -- (as the last layout left it; a waiting row stays waiting)
            if entry.waiting and #list > 0 then pending = true end
        elseif stagger and not entry.all and #list > 0 and place ~= allowNew then
            -- (a later frame: NP.RowQueue)
            pending = true
            entry.waiting = true
            entry.used = false
            pcall(container.SetEnabled, container, false)
            container:SetShown(false)
            container:ClearAllPoints()   -- (placed by the layout that builds it)
        elseif p.nameOnly then
            -- Name Only: no auras, crowd control or defensives. Its groups aren't built (10 buttons a look,
            -- ~0.5 ms each: a fight start with a crowd of friendly Name Only plates built them all in one frame),
            -- and the rows listen to no unit (NP.SetAuraUnits). A whole plate later builds them as it is laid out.
            entry.waiting = nil
            entry.used = false
            pcall(container.SetEnabled, container, false)
            container:SetShown(false)
            container:ClearAllPoints()
        else
            entry.waiting = nil
            entry.changedOnly = true   -- (only the setters whose value changed: Core.lua ns.AuraGroups.Add)
            ns.AuraGroups.Begin(entry)
            local size = (place == "cc" or place == "defensives") and db.ccSize or (place == "buffs" and db.buffSize or db.debuffSize)
            local max = (place == "cc" and 1) or (place == "defensives" and 2) or NP.AuraCount(p, db, size, place == "buffs" and db.buffMax or db.debuffMax)
            for index, lane in ipairs(list) do
                local look = NP.LiveLook(size, lane.isDebuff, db, place == "cc" or place == "defensives", lane.stealable)
                local key
                for _, filter in ipairs(lane.filters) do
                    key = ns.AuraGroups.Add(container, entry, lane.key, NP.LookSig(look, size, lane.isDebuff, filter, lane.hiddenStamp,
                            lane.candidates and lane.candidates.maxDuration), filter, {
                        maxFrameCount = max,
                        candidateFilters = lane.candidates,
                        sortMethod = sortMethod, sortDirection = sortDirection,
                        initializeFrame = function(button)
                            button.FlareUI_AuraOwner = p.root   -- (its side hides the dispel type icons: NP.DispelSide)
                            K.InitAuraButton(button, size, lane.isDebuff, "target", nil, false, look)
                            -- no tooltips and no mouse, as Blizzard's plates: pointing or
                            -- clicking through a crowd reaches the plate, not the icons on it
                            if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
                            if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
                            NP.LiftButton(p, button)   -- (above the plate's flat batch, as the row: NP.LiftPlate)
                        end,
                        layout = {
                            elementWidth = size, elementHeight = look and look.cellHeight or size,
                            elementSpacing = C.AURA_GAP, lineSpacing = C.AURA_GAP,
                            -- (groupSpacing 0: on top of the gap after each icon it put the icons after two
                            -- groups' join a gap over)
                            groupSpacing = 0, groupLineSpacing = C.AURA_GAP,
                            layoutIndex = index, forceNewLine = false,
                        },
                    })
                    if key then break end   -- (a filter word this client doesn't know: the plainer one)
                end
            end
            ns.AuraGroups.Finish(container, entry)
            entry.used = #list > 0
            -- above the plate, as the unit frames: buffs from the left, debuffs from the right; one alone
            -- centred, as Blizzard's (the container takes its icons' size, so its middle is theirs)
            local row = NP.AuraRowSide(db, place)
            if row then
                container:ClearAllPoints()
                local point = (row == "left" and "BOTTOMLEFT") or (row == "right" and "BOTTOMRIGHT") or "BOTTOM"
                container:SetPoint(point, p.box, (row == "left" and "TOPLEFT") or (row == "right" and "TOPRIGHT") or "TOP",
                    (row == "left" and -1 or row == "right" and 1 or 0) * NP.AuraOverhang(p, db),
                    C.AURA_GAP + NP.AuraLift(db, place) + (p.nameAboveLift or 0))
            end
            -- (crowd control and defensives beside the plate: NP.PlaceSides)
            pcall(container.SetFlowLayoutAxis, container, AnchorUtil.FlowLayoutAxis.Horizontal)
            local big = (place == "cc" or place == "defensives") and NP.BigSide(db, place) or nil
            local side = (big == "right" and "LEFT") or (big == "left" and "RIGHT") or (row == "right" and "BOTTOMRIGHT") or "BOTTOMLEFT"
            pcall(container.SetFlowLayoutAnchorPoint, container, side)
            pcall(container.SetFlowLayoutGrowthDirection, container,
                (big == "left" or (not big and row == "right")) and AnchorUtil.FlowDirection.Left or AnchorUtil.FlowDirection.Right, AnchorUtil.FlowDirection.Up)
            -- debuffs and buffs share the plate's width; one alone takes all of it
            local line = (place == "debuffs" or place == "buffs") and NP.AuraRowWidth(p, db) or db.width
            pcall(container.SetFlowLayoutMaximumLineSize, container, math_max(size, line))
            pcall(container.SetFlowLayoutPadding, container, 0, 0, 0, 0)
            local on = #list > 0
            pcall(container.SetEnabled, container, on)
            container:SetShown(on)
            if not on then container:ClearAllPoints() end
        end
    end
    if pending and not p.warming then NP.QueueRows(p) end
    return pending
end

-- the next new row of each waiting plate, in the frame's budget
function NP.MoreRows(p)
    LayoutAuras(p, PDB(p), true)
    NP.PlaceSides(p)
    if not p.aurasQueued then NP.SetAuraUnits(p) end
end
NP.RowQueue.driver:SetScript("OnUpdate", function(self)
    local list = NP.RowQueue.list
    while list[1] do
        if not NP.RowAllowed() then return end
        local p = table.remove(list, 1)
        p.rowsQueued = nil
        -- (Name Only now: its next whole layout builds them)
        if p.auras and not p.nameOnly then
            if p.unit then
                local ok, err = pcall(NP.MoreRows, p)
                if not ok then ns.LogError("Nameplates Layout", err) end
            else
                -- (let go meanwhile: built while spare, or by the next claim, which lays out only a plate marked so)
                p.warmPending = true
                NP.WarmStart()
            end
        end
    end
    self:Hide()
end)

-- ROWS READY BEFORE THE PULL. A plate's aura rows are built the first time it shows a unit, so a pull
-- with new plates built them in the fight (a 15-mob pull: 19 plates, 300+ ms of row building, frames of 7-21 ms).
-- Out of a fight, in frames with time to spare, the spare plates laid out as whole plates get theirs ahead: the
-- containers, then one row a frame, for their own look. Built rows stay with the plate (Release keeps them), so
-- the next claim of its type only hands the rows its unit. Stops as a fight starts, goes on after it.
C.WARM_PLATES = 24   -- (a crowd's worth; Blizzard has 40 plates at most)
NP.Warm = { driver = CreateFrame("Frame") }
NP.Warm.driver:Hide()
function NP.WarmWanted(p)
    return p.wantsAuras and p.laid and not p.unit and not p.nameOnly and not p.hiddenPlate
        and (not p.auras or p.warmPending) and true or false
end
function NP.WarmNext()
    local ready = 0
    for _, p in ipairs(pool) do
        if p.auras and not p.warmPending then ready = ready + 1 end
    end
    if ready >= C.WARM_PLATES then return nil end
    for i = #spare, 1, -1 do
        if NP.WarmWanted(spare[i]) then return spare[i] end
    end
end
-- one step for a plate: its containers, or its next row
function NP.WarmStep(p)
    if not p.auras then
        NP.EnsureAuras(p)
        p.warmPending = true
        return
    end
    p.warming = true
    local ok, pending = pcall(LayoutAuras, p, PDB(p), true)
    p.warming = nil
    p.warmPending = ok and pending or nil
    if not ok then ns.LogError("Nameplates Layout", pending) return end
    NP.PlaceSides(p)
end
NP.Warm.driver:SetScript("OnUpdate", function(self)
    if InCombatLockdown() or state.combat or NP.testKind or NP.standDown then self:Hide() return end
    -- (only in a frame with time left: ns.WorkLeft counts what ran before)
    if not ns.WorkLeft(1, 1) then return end
    local p = NP.WarmNext()
    if not p then self:Hide() return end
    NP.WarmStep(p)
end)
function NP.WarmStart()
    if NP.ready and not NP.standDown then NP.Warm.driver:Show() end
end

-- A plate's (or level box's) dark background, bgIn px inside the frame, its corners cut on a slant
-- that ends cut px from the frame's edge (no cut when cut <= bgIn). Seven pieces: a middle column,
-- two side strips and four slanted corners (BgCorner, flipped per corner)
C.BG_CORNERS = {
    { "TOPLEFT", 1, -1, 0, 1, 0, 1 }, { "TOPRIGHT", -1, -1, 1, 0, 0, 1 },
    { "BOTTOMLEFT", 1, 1, 0, 1, 1, 0 }, { "BOTTOMRIGHT", -1, 1, 1, 0, 1, 0 },
}
function NP.Background(f, bgIn, cut, alpha, rgb, blend)
    local t = f.bgParts
    if not t then
        t = {}
        for i = 1, 7 do
            -- (sublayer -6: in the flat batch over the glows, -7 and -8, under the bar; NP.LiftPlate)
            t[i] = f:CreateTexture(nil, "BACKGROUND", nil, -6)
            t[i]:SetTexture(i <= 3 and "Interface\\Buttons\\WHITE8x8" or C.BG_CORNER)
        end
        f.bgParts = t
    end
    -- (rgb, blend: Flash When Targeted's red, added over the bar)
    local r, g, b = 0, 0, 0
    if rgb then r, g, b = rgb[1], rgb[2], rgb[3] end
    for i = 1, 7 do
        t[i]:ClearAllPoints()
        t[i]:SetVertexColor(r, g, b, alpha)
        if blend then t[i]:SetBlendMode(blend) end
    end
    local s = cut - bgIn
    if s < 1 then
        t[1]:SetPoint("TOPLEFT", f, "TOPLEFT", bgIn, -bgIn)
        t[1]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -bgIn, bgIn)
        t[1]:Show()
        for i = 2, 7 do t[i]:Hide() end
        return
    end
    t[1]:SetPoint("TOPLEFT", f, "TOPLEFT", cut, -bgIn)
    t[1]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -cut, bgIn)
    t[2]:SetPoint("TOPLEFT", f, "TOPLEFT", bgIn, -cut)
    t[2]:SetPoint("BOTTOMRIGHT", f, "BOTTOMLEFT", cut, cut)
    t[3]:SetPoint("TOPLEFT", f, "TOPRIGHT", -cut, -cut)
    t[3]:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", -bgIn, cut)
    for i, c in ipairs(C.BG_CORNERS) do
        local corner = t[3 + i]
        corner:SetSize(s, s)
        corner:SetPoint(c[1], f, c[1], c[2] * bgIn, c[3] * bgIn)
        corner:SetTexCoord(c[4], c[5], c[6], c[7])
    end
    for i = 1, 7 do t[i]:Show() end
end

-- The border's file, its edge size and the room it takes round the bar: a thin edge needs a
-- little, the 16 px frames more (shrunk on a thin bar)
-- how far in FlareUI's own borders' line ends (a dark gap between the bar and the border):
-- 8 of the art's 32 px, 8 of 16 for the thin cut. What's inside starts right there: no gap, and its square
-- corners stay under the slanted ones (further out, they showed past them). nil for other borders.
function NP.BorderFit(edgeFile, edge)
    if type(edgeFile) ~= "string" then return nil end
    if edgeFile:find("FlareUI%-Frames") or edgeFile:find("FlareUI%-Thick") then return edge / 4 end
    if edgeFile:find("FlareUI%-Thin%.tga") then return edge / 2 end
end
function NP.Edge(db)
    local _, _, borderName = Look(db)
    local edgeFile = BorderFile(borderName)
    local edge = edgeFile and ns.BorderEdgeSize(edgeFile, C.PLATE_EDGE) or 0
    local pad = edgeFile and (edge >= C.PLATE_EDGE and 4 or 2) or 1
    if edge >= C.PLATE_EDGE and db.height + 2 * pad < 22 then edge = math.min(edge, math_max(8, math_floor((db.height + 2 * pad) * 2 / 3))) end
    -- the bar and its background sit inside the border's rounded corners (no square corner poking out).
    -- Other addons' art can't be measured: the bar goes as far as the background always did there
    if edgeFile then pad = NP.BorderFit(edgeFile, edge) or math_max(1, math_max(pad, math.ceil(edge * 0.3)) - 1) end
    return edgeFile, edge, pad
end

-- the cast bar's own Bar Texture and Border, per type, apart from the plate's so
-- changing the health bar never changes it: FlareUI Dark and FlareUI Thin ("FlareUI Frames") by default
C.CAST_TEXTURE, C.CAST_BORDER = "FlareUI Dark", "FlareUI Frames"
function NP.CastTexture(db)
    local own = db.castTexture
    return (type(own) == "string" and own ~= "") and own or C.CAST_TEXTURE
end
-- its border file and edge size; nil for None
function NP.CastBorder(db)
    local own = db.castBorder
    if type(own) ~= "string" or own == "" then own = C.CAST_BORDER end
    local file = BorderFile(own)
    if not file then return nil, 0 end
    return file, math.min(ns.BorderEdgeSize(file, C.PLATE_EDGE), math_max(6, db.castHeight or 12))
end

-- A plate's four aura rows, made as it is first laid out as a whole plate. Made for every plate at login
-- (40 plates x 4 containers, their groups laid out then, 10 styled buttons each) they were most of the nameplates'
-- share of the login freeze. Containers made later show auras, in a fight too (tested in game).
-- A Name Only plate makes none until it shows the whole plate.
function NP.EnsureAuras(p)
    if p.auras or not p.wantsAuras then return end
    local root = p.root
    p.auras = {}
    for _, place in ipairs({ "debuffs", "buffs", "cc", "defensives" }) do
        local ok, container = pcall(CreateFrame, "AuraContainer", nil, root, "CustomAuraContainerTemplate")
        if ok and container then
            container:SetFrameLevel(root:GetFrameLevel() + 12)
            -- (Blizzard's template turns on its Edit Mode sample auras: a plate shows the unit's own)
            pcall(container.SetEditModePreviewEnabled, container, false)
            if ns.AuraPolicy and ns.AuraPolicy.ApplyPolicy then ns.AuraPolicy.ApplyPolicy(container, "none") end
            -- (a group per look, up to 3: a plate that changes kind of unit restyles no icons, ns.AuraGroups.Add)
            -- (unit "none": NP.SetAuraUnits gives the plate's unit to the rows in use)
            p.auras[place] = { container = container, keepLooks = 3, unit = "none" }
        end
    end
    p.liftDirty = p.flat or nil   -- (NP.LiftPlate)
end

-- A moving plate's parts each snapped to whole pixels on their own, so far away, where a pixel is a big part of the
-- plate, the fill shook inside the border. Without the snapping they move as one, as other plate addons do. After
-- every layout: new art can bring the snapping back. Aura rows are left out (their buttons are Blizzard's).
local function UnsnapRegions(...)
    for i = 1, select("#", ...) do
        local region = select(i, ...)
        if region.SetSnapToPixelGrid and region:GetObjectType() ~= "FontString" then   -- (texts stay sharp)
            region:SetSnapToPixelGrid(false)
            region:SetTexelSnappingBias(0)
        end
    end
end
local function UnsnapTree(skip, ...)
    for i = 1, select("#", ...) do
        local f = select(i, ...)
        if not skip[f] and not f:IsForbidden() then
            UnsnapRegions(f:GetRegions())
            UnsnapTree(skip, f:GetChildren())
        end
    end
end
function NP.Unsnap(p)
    if p.sample then return end   -- (the preview stands still: snapped is sharper)
    local skip = {}
    for _, row in pairs(p.auras or {}) do skip[row.container] = true end
    local ok, err = pcall(UnsnapTree, skip, p.holder)
    if not ok and ns.LogError then ns.LogError("Nameplates Unsnap", err) end
end

function NP.WantsAuraRows(p, db)
    if not p.wantsAuras or p.auras then return false end
    if not (p.unit or p.claimUnit or p.sample or NP.testKind) then return false end
    return not (db.plate == "name" and not NP.ShowsFull(db.kind, p))
end

function NP.Layout(p)
    local db = PDB(p)
    if not db then return end
    p.warmPending = nil   -- (laid out whole now: NP.WarmStep)
    -- (its aura rows: made by the first layout that shows the whole plate for a unit. A spare laid out after login
    -- makes none: otherwise 40 spares made them all again. NP.Claim lays out a plate that still needs them)
    if NP.WantsAuraRows(p, db) then NP.EnsureAuras(p) end
    -- (a plate kept on its last game plate goes to the parking frame first: it can't be measured there)
    if p.parkedOn then NP.Park(p) end
    p.barDirty, p.borderDirty = true, true   -- (painted again after a layout: NP.BarColor, NP.PaintBorder)
    p.smoothHealth, p.damageTrail, p.healthEdge = db.smoothBars, db.damageTrail, db.edgeGlow
    p.healthTint, p.hideHealthTextAtFull = db.healthColor == "health", db.hideTextAtFull
    local _, textureName, borderName = Look(db)
    local w, h = db.width, db.height
    local edgeFile, edge, pad = NP.Edge(db)

    p.root:SetSize(w + 2 * pad, h + 2 * pad)
    p.plateW = w + 2 * pad
    p.box:ClearAllPoints()
    p.box:SetAllPoints(p.root)
    -- (the background inside the border, as the bar: its square corners never show past the round ones)
    local bgIn = edgeFile and pad or 0
    p.bgInset = bgIn
    -- (FlareUI Thin and Thick have slanted corners: the background's corners are cut to match, so no dark
    -- square shows past them. Its slant ends 13 of the art's 32 px in)
    p.bgCut = (edgeFile and (edgeFile:find("FlareUI%-Frames") or edgeFile:find("FlareUI%-Thick"))) and math_floor(edge * 13 / 32 + 0.5) or bgIn
    NP.Background(p.box, bgIn, p.bgCut, (db.bgOpacity or 40) / 100)
    NP.Background(p.flash, bgIn, p.bgCut, 1, C.AGGRO_RGB, "ADD")
    p.health:ClearAllPoints()
    p.health:SetPoint("TOPLEFT", p.box, "TOPLEFT", pad, -pad)
    p.health:SetPoint("BOTTOMRIGHT", p.box, "BOTTOMRIGHT", -pad, pad)
    local texture = K and K.GetBarTexture(textureName) or LSM:Fetch("statusbar", textureName)
    p.health:SetStatusBarTexture(texture)
    p.health.bg:SetTexture(texture)
    p.health.bg:SetVertexColor(0.15, 0.15, 0.15, 0.6)
    p.fill = p.health:GetStatusBarTexture()
    p.execTint:ClearAllPoints()
    p.execTint:SetAllPoints(p.fill)
    if UF and UF.PlaceDamageTrail then UF.PlaceDamageTrail(p.trail, false) end
    if UF and UF.BarLook then UF.BarLook(p.health, false, db.edgeGlow) end
    -- (the edge's widths from the known height: its own size event may not come on a plate)
    local edgeLook = p.health.fuiLook
    if edgeLook then
        edgeLook.line:SetWidth(h >= 12 and 5 or 4)
        edgeLook.glow:SetWidth(math_max(14, math.min(36, h * 1.6)))
    end
    for _, bar in ipairs({ p.heal, p.absorb }) do
        bar:SetStatusBarTexture(texture)
        bar:ClearAllPoints()
        bar:SetPoint("TOPLEFT", p.fill, "TOPRIGHT")
        bar:SetPoint("BOTTOMLEFT", p.fill, "BOTTOMRIGHT")
        bar:SetWidth(w)
    end
    -- the palette's colours (laid out again when a colour changes)
    local heal, absorb, target = NP.Color("heal", p.sample), NP.Color("absorb", p.sample), NP.Color("target", p.sample)
    p.heal:SetStatusBarColor(heal[1], heal[2], heal[3], 0.5)
    p.absorb:SetStatusBarColor(absorb[1], absorb[2], absorb[3], 0.6)
    p.outline:SetBackdropBorderColor(target[1], target[2], target[3], 1)
    if p.cast then
        local important = NP.Color("important", p.sample)
        NP.PaintImportantGlow(p.cast.important, important)
    end

    p.edgeFile, p.edgeSize = edgeFile, edge
    if edgeFile then
        p.border:SetBackdrop({ edgeFile = edgeFile, edgeSize = edge })
        p.border:Show()
    else
        p.border:SetBackdrop(nil)
        p.border:Hide()
    end
    p.targetShown, p.softShown, p.interactShown = nil, nil, nil   -- the border colour is set again (NP.UpdateTarget)
    NP.LayoutPulseBorder(p.threatFx, p.border, p.box, edgeFile)
    NP.PlaceGlow(p.threatFx.soft, p.box, w + 2 * pad, h + 2 * pad)

    -- Execute Range: its colour and the mark where it starts
    local exec = NP.Color("execute", p.sample)
    p.execTint:SetColorTexture(exec[1], exec[2], exec[3], 1)
    p.execAt = NP.ExecuteAt(db)
    p.execMark:ClearAllPoints()
    if p.execAt then
        p.execMark:SetPoint("TOP", p.health, "TOPLEFT", math_floor(w * p.execAt + 0.5), 0)
        p.execMark:SetPoint("BOTTOM", p.health, "BOTTOMLEFT", math_floor(w * p.execAt + 0.5), 0)
        p.execMark:Show()
    else
        p.execMark:Hide()
        p.execTint:SetAlpha(0)
    end

    -- Level: a box or a disc beside the bar (Level Side), or in front of the name (Follow Name)
    NP.LayoutLevel(p, db, h + 2 * pad)
    NP.LayoutClassIcon(p, db, h + 2 * pad)

    -- Rare/Elite Icon: on the plate's top right corner, mostly inside it
    p.elite:ClearAllPoints()
    p.elite:SetSize(C.ELITE, C.ELITE)
    p.elite:SetPoint("CENTER", p.box, "TOPRIGHT", -C.ELITE * C.ELITE_IN, -C.ELITE * C.ELITE_IN)
    -- Target Highlight: tint, glow and arrows (shown by NP.UpdateTargetLook)
    NP.LayoutTargetLook(p, db, h + 2 * pad)
    -- quest mark, its progress, crowd control, defensives and the raid marker beside the plate (NP.PlaceSides)
    local markSize = math_max(12, h + 2 * pad)
    p.quest:SetTexture(C.QUEST_FILE, nil, nil, "TRILINEAR")
    p.quest:SetSize(markSize * C.QUEST_WIDTH, markSize)
    p.questSize, p.questArt = markSize, "mark"
    p.questPad = math_floor(markSize * C.QUEST_WIDTH * C.QUEST_PAD + 0.5)
    -- Quest Progress font: split off Health Text, so it starts as the player's Health Text font
    ns.SeedFont(DB(), "healthFont", "questFont", "questFontSeeded")
    ApplyFontTo(p.questText, db.questFont or db.healthFont)
    p.questText:SetTextColor(1, 0.82, 0)
    p.raid:SetSize(markSize, markSize)
    NP.PlaceSides(p)

    NP.LayoutText(p, db, w)
    -- (Threat Percentage's place: NP.LayoutThreat, once the level box is laid out)
    p.boxH = h + 2 * pad

    -- cast bar under the bar's frame, as wide as the bar
    if p.cast then
        local inset = (K and K.INSET) or 4
        p.castAnchor.aIn, p.castAnchor.aDown = inset, pad + C.CAST_GAP
        NP.AnchorCast(p)
        -- (no border from the kit: its border step reads a frame's points, which the game refuses
        -- on a nameplate while addon restrictions are on; the border is set here from known sizes)
        -- the cast bar's own Bar Texture and Border (NP.CastTexture / CastBorder)
        local castTexture = NP.CastTexture(db)
        local castArt, castEdge = NP.CastBorder(db)
        K.LayoutCastBar(p.cast, {
            height = db.castHeight, icon = db.castIcon, timer = db.castTimer ~= false, name = true,
            texture = castTexture, border = false, borderTexture = borderName,
            bgOpacity = db.bgOpacity, glow = ns.CastGlowOn(db.castGlow),
        }, p.castAnchor, "BOTTOM")
        -- (the border's line right on the bar, as the plate's: the kit's backdrop is wrap px round the bar)
        local castFit = NP.BorderFit(castArt, castEdge)
        local _, wrap = K.BorderFit(db.castHeight, false)
        local castIn = castFit and wrap - castFit or 0
        p.cast.Border:ClearAllPoints()
        p.cast.Border:SetPoint("TOPLEFT", p.cast.Backdrop, "TOPLEFT", castIn, -castIn)
        p.cast.Border:SetPoint("BOTTOMRIGHT", p.cast.Backdrop, "BOTTOMRIGHT", -castIn, castIn)
        if castArt then
            p.cast.Border:SetBackdrop({ edgeFile = castArt, edgeSize = castEdge })
            local c = ns.BORDER_COLOR
            p.cast.Border:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
            p.cast.Border:Show()
        else
            p.cast.Border:Hide()
        end
        -- the icon divider, as on every unit frame cast bar (UnitFrames.lua UF.CastIconFrame):
        -- one straight side of the plate's own cast border on the join between the icon and the bar. Its box
        -- ends as far past the bar's left edge as the border does past its right one (wrap - castIn).
        local divider = p.cast.FlareUI_Divider
        if castArt and db.castIcon and K.DividerSide then
            if not divider then
                divider = CreateFrame("Frame", nil, p.cast, "BackdropTemplate")
                divider:SetFrameLevel(p.cast.Border:GetFrameLevel())
                p.cast.FlareUI_Divider = divider
            end
            local out = wrap - castIn
            divider:ClearAllPoints()
            divider:SetPoint("TOPLEFT", p.cast.Border, "TOPLEFT")
            divider:SetPoint("BOTTOMRIGHT", p.cast, "BOTTOMLEFT", out, -out)
            divider:SetBackdrop({ edgeFile = castArt, edgeSize = castEdge })
            local c = ns.BORDER_COLOR
            divider:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
            K.DividerSide(divider, out / 2)
            divider:Show()
        elseif divider then
            divider:Hide()
        end
        ApplyFontTo(p.cast.Text, db.castFont)
        ApplyFontTo(p.cast.Time, db.castFont)
        ApplyFontTo(p.cast.target, db.castFont)
        p.cast.target:ClearAllPoints()
        -- Show Cast Target: right of the bar, clear of the Can't Interrupt shield on its right end
        p.cast.target:SetPoint("LEFT", p.cast.Backdrop, "RIGHT", math_floor(db.castHeight * 0.55) + 3, 0)
        p.cast.target:SetJustifyH("LEFT")
        -- Can't Interrupt: the shield sits on the middle of the bar's right border (clear of the icon)
        p.cast.shield:ClearAllPoints()
        p.cast.shield:SetSize(db.castHeight * 1.1, db.castHeight * 1.3)
        p.cast.shield:SetPoint("CENTER", p.cast.Backdrop, "RIGHT", 0, 0)
        p.cast.shield:SetAlpha(0)
        -- the important glow round the whole bar, icon too (its size from known numbers: a nameplate's
        -- regions can't be measured under addon restrictions)
        local glow = p.cast.important
        NP.LayoutPulseBorder(glow, p.cast.Border, p.cast.Backdrop, castArt)
        if castArt then glow:SetFrameLevel(p.cast.Border:GetFrameLevel() + 1) end
        NP.PaintImportantGlow(glow, glow.color or NP.Color("important", p.sample))
        -- (pulsing only while the cast bar shows: the cast bar's OnShow / OnHide)
        glow.pulseWanted = db.castImportant and true or false
        if glow.pulseWanted and (p.sample or p.cast:IsShown()) then glow.pulse:Play() else glow.pulse:Stop() end
        -- Flash When Targeted: the frame's whole inside, under its border, corners cut as the
        -- border's (as the plate's background, from the cast bar's own edge)
        local fin = castFit or (castArt and math_max(1, math.ceil(castEdge * 0.3) - 1)) or 0
        local slanted = castArt and (castArt:find("FlareUI%-Frames") or castArt:find("FlareUI%-Thick"))
        p.cast.targeted:ClearAllPoints()
        p.cast.targeted:SetAllPoints(p.cast.Border)
        NP.Background(p.cast.targeted.fill, fin, slanted and math_floor(castEdge * 13 / 32 + 0.5) or fin, 0.5, C.TARGETED_RGB, "ADD")
        -- Highlight Important Casts: its soft glow round the frame (the border copy sits on the border)
        local room = 2 * (castFit or 4)
        NP.PlaceGlow(glow.soft, p.cast.Border, w + (db.castIcon and db.castHeight or 0) + room, db.castHeight + room, C.IMPORTANT_SIZE)
        -- Kick Ready Mark: the waiting bar as wide as the cast bar (its icon aside: the kit sets no gap)
        p.cast.kickWait:SetSize(math_max(1, w - (db.castIcon and db.castHeight or 0)), db.castHeight)
        p.cast.kickSpark:SetSize(12, db.castHeight * 2.2)
        local kick = NP.Color("kickReady", p.sample)
        p.cast.kickSpark:SetVertexColor(kick[1], kick[2], kick[3])
    end

    NP.LayoutLook(p, db, w)
    NP.Unsnap(p)
    p.layGen = state.lookGen   -- (NP.CanSwitch)
end
-- the bar's texts and the name in its slot (NP.Layout; NP.SwitchLook again after Name Only)
function NP.LayoutText(p, db, w)
    -- Bar text: Left, Middle and Right inside the bar. The name is one slot's pick and stands alone
    -- there; it gives way to the numbers in the other slots.
    p.slots = NP.TextSlots(db)
    p.nameSlot, p.nameFull = nil, false
    for _, slot in ipairs(BT.SLOTS) do
        local pick = BT.NameOf(p.slots[slot])
        if pick then p.nameSlot, p.nameFull = slot, BT.FullOf(pick) break end
    end
    local POINT = { left = "LEFT", middle = "CENTER", right = "RIGHT" }
    local X = { left = 3, middle = 0, right = -3 }
    p.healthTextSlots, p.healthValues = {}, {}
    for slot, fs in pairs(p.texts) do
        ApplyFontTo(fs, db.healthFont)
        fs:ClearAllPoints()
        fs:SetPoint(POINT[slot], p.health, POINT[slot], X[slot], 0)
        fs:SetJustifyH(POINT[slot])
        fs:SetShown(slot ~= p.nameSlot)
        local fields = p.slots[slot]
        if slot ~= p.nameSlot and BT.HasNumbers(fields) then
            p.healthTextSlots[#p.healthTextSlots + 1] = slot
            local values = p.healthValues
            values.showMax = values.showMax or fields.max
            values.showPercent = values.showPercent or fields.percent
            values.showLost = values.showLost or fields.lost
        else
            fs:SetText("")
        end
    end
    ApplyFontTo(p.name, db.nameFont)
    p.name:ClearAllPoints()
    if p.nameSlot then
        local slot = p.nameSlot
        local room = w - 6
        if slot == "middle" then
            if BT.HasNumbers(p.slots.left) or BT.HasNumbers(p.slots.right) then room = w - 2 * C.TEXT_ROOM end
        else
            local other = slot == "left" and "right" or "left"
            if BT.HasNumbers(p.slots[other]) then room = room - C.TEXT_ROOM end
            if BT.HasNumbers(p.slots.middle) then room = math_floor(w / 2) - C.TEXT_ROOM / 2 end
        end
        p.name:SetPoint(POINT[slot], p.health, POINT[slot], X[slot], 0)
        p.name:SetWidth(math_max(20, room))
        p.name:SetJustifyH(POINT[slot])
        p.name:Show()
    else
        p.name:Hide()
    end
    p.textOn = #p.healthTextSlots > 0
    p.textHolder:SetShown(p.textOn)
    p.textHolder:SetAlpha(1)
end
-- the parts of the layout that Name Only and the whole plate change (NP.Layout; NP.SwitchLook alone)
function NP.LayoutLook(p, db, w)
    -- Plate: Bar (all of the above), Name Only (the name alone, centred, in its colour) or Hidden
    -- (Show Plates in Combat: a Name Only type picked there gets its bar in a fight, NP.CombatFull)
    -- (and Show Target's Plate: a Name Only type gets it while it's your target)
    -- (worked out before Names Above Plate, which reads it: with the last layout's answer a targeted Name Only
    -- plate lost its name above and an untargeted one showed it twice)
    p.layFull = NP.ShowsFull(db.kind, p)
    p.nameOnly = db.plate == "name" and not p.layFull
    NP.LayoutNameAbove(p, db)
    LayoutAuras(p, db)
    -- NAME ONLY SHOWS ONLY ITS OWN PARTS: the name, the lines under it, its level, the raid marker (kept,
    -- over the name) and the quest mark right of the name. No cast bar; the auras are off above. NP.UpdateCast checks it too; back as the whole plate returns.
    if p.nameOnly then
        if p.cast then p.cast:Hide() end
    elseif p.wasNameOnly and p.unit then
        pcall(NP.UpdateCast, p)
    end
    if p.nameOnly ~= p.wasNameOnly and p.unit then pcall(NP.UpdateQuest, p) end
    p.wasNameOnly = p.nameOnly
    NP.PlaceBelow(p)
    p.hiddenPlate = db.plate == "hidden"
    p.health:SetShown(not p.nameOnly)
    if p.nameOnly then
        NP.Background(p.box, p.bgInset or 0, p.bgCut or 0, 0)
        p.border:Hide()
        p.textHolder:Hide()
        p.levelFrame:Hide()
        p.levelArt:Hide()
        p.level:Hide()
        p.levelShown, p.levelAnchor = false, nil
        p.classAnchor = nil
        NP.PaintClassIcon(p, nil)
        -- Show Level (per type, off): the level in front of the name, as Level: Follow Name (never after it)
        p.levelFollow = db.nameOnlyLevel and true or false
        p.levelAfter = false
        p.nameSlot = p.nameSlot or "middle"
        -- Show Name (per type): a player's full name (true), first (false) or last ("lastname")
        p.nameFull = db.nameOnlyFull == "lastname" and "lastname" or db.nameOnlyFull ~= false
        p.name:ClearAllPoints()
        p.name:SetPoint("CENTER", p.box, "CENTER", 0, 0)
        -- its own font, and Name Only Size: this type's name alone, scaled
        -- (through the font family with a size offset, from the font's own size: a SetFont on the
        -- string would beat the family from then on, and each layout would scale it again)
        local scale = (tonumber(db.nameOnlySize) or 100) / 100
        local font = db.nameOnlyFont or db.nameFont
        local base = (font and font.size) or 12
        if K and K.ApplyFont then K.ApplyFont(p.name, font, scale ~= 1 and math_floor(base * (scale - 1) + 0.5) or nil) end
        p.name:SetWidth((w + 40) * math_max(1, scale))
        p.name:SetJustifyH("CENTER")
        p.name:Show()
        -- the NPC title under it, a little smaller (NP.UpdateTitle fills it)
        if p.npcTitle then
            if K and K.ApplyFont then
                K.ApplyFont(p.npcTitle, font, math_floor(base * (scale * C.TITLE_SIZE - 1) + 0.5))
            end
            p.npcTitle:ClearAllPoints()
            p.npcTitle:SetPoint("TOP", p.name, "BOTTOM", 0, -1)
            p.npcTitle:SetWidth((w + 40) * math_max(1, scale))
        end
        if p.guildName then
            if K and K.ApplyFont then
                K.ApplyFont(p.guildName, font, math_floor(base * (scale * C.TITLE_SIZE - 1) + 0.5))
            end
            p.guildName:SetWidth((w + 40) * math_max(1, scale))
        end
    elseif p.npcTitle then
        p.npcTitle:Hide()
        if p.guildName then p.guildName:Hide() end
    end
    NP.LayoutThreat(p, db)
    -- (again now that nameOnly is known: the raid marker's place depends on it)
    NP.PlaceSides(p)
    p.layKind = db.kind
    p.laid = true
    -- (a held plate laid out again: a row just switched on or off)
    if p.unit and not p.sample and not p.aurasQueued then NP.SetAuraUnits(p) end
end

--------------------------------------------------
-- 5. UPDATES (live plates)
--------------------------------------------------
-- Am I a tank? The group role, a raid's main tank, Defensive Stance, Bear Form or Righteous Fury;
-- or the role picked by hand. Read out of combat and on form changes; a hidden answer keeps the last.
local function ResolveRole(db, previous)
    if db and db.role and db.role ~= "auto" then return db.role end
    local tank = false
    local ok, role = pcall(UnitGroupRolesAssigned, "player")
    if ok and canaccessvalue(role) and role == "TANK" then tank = true end
    if not tank and GetPartyAssignment then
        local okA, main = pcall(GetPartyAssignment, "MAINTANK", "player")
        if okA and canaccessvalue(main) and main then tank = true end
    end
    if not tank then
        local _, class = UnitClass("player")
        if class == "WARRIOR" then
            local form = GetShapeshiftForm()
            if form and form > 0 then
                local _, active, _, spellID = GetShapeshiftFormInfo(form)
                tank = active and spellID == C.DEFENSIVE_STANCE or false
            end
        elseif class == "DRUID" then
            local id = GetShapeshiftFormID and GetShapeshiftFormID()
            tank = id ~= nil and id == (_G.DRUID_BEAR_FORM or 8)
        elseif class == "PALADIN" and C_UnitAuras and C_UnitAuras.GetPlayerAuraBySpellID then
            local okF, aura = pcall(C_UnitAuras.GetPlayerAuraBySpellID, C.RIGHTEOUS_FURY)
            if not okF or not canaccessvalue(aura) then return previous end   -- hidden: keep the last answer
            tank = aura ~= nil
        end
    end
    return tank and "tank" or "damage"
end
local function PendingRole(applied)
    local selected = pendingSettings.shared
    if (selected.role or "auto") == (applied and applied.role or "auto") then return state.role end
    return ResolveRole(selected, pendingSettings.role or state.role)
end
local function RedrawOpenPreview()
    if ns.NameplatesPinned and ns.SettingsPanel and ns.SettingsPanel:IsShown() then
        ns.SafeCall("Nameplates Preview", ns.NameplatesPinned.Draw)
    end
end
function NP.UpdateRole()
    local applied = SharedSettings()
    state.role = ResolveRole(applied, state.role)
    if pendingSettings then
        local role = PendingRole(applied)
        if role ~= pendingSettings.role then
            pendingSettings.role = role
            RedrawOpenPreview()
        end
    end
end

-- the other tanks in the group (role or main tank), for "Another Tank Has It"
function NP.UpdateGroup()
    state.inGroup = IsInGroup()
    state.inInstance = (IsInInstance()) and true or false
    wipe(state.tanks)
    local prefix, count = nil, 0
    if IsInRaid() then prefix, count = "raid", GetNumGroupMembers() elseif state.inGroup then prefix, count = "party", 4 end
    for i = 1, count do
        local unit = prefix .. i
        if UnitExists(unit) and not UnitIsUnit(unit, "player") then
            local ok, role = pcall(UnitGroupRolesAssigned, unit)
            local tank = ok and canaccessvalue(role) and role == "TANK"
            if not tank and GetPartyAssignment then
                local okA, main = pcall(GetPartyAssignment, "MAINTANK", unit)
                tank = okA and canaccessvalue(main) and main or false
            end
            if tank then state.tanks[#state.tanks + 1] = unit end
        end
    end
end

local function Readable(v) if canaccessvalue(v) then return v end end

-- PET THREAT: your own pet holding the mob counts as another tank having it
-- (the Another Tank colour), for tanks and damage alike; the game hands pet threat over in a fight
function NP.PetHolds(unit)
    if not UnitExists("pet") then return false end
    local pet = Readable(UnitThreatSituation("pet", unit))
    return type(pet) == "number" and pet >= 2
end

-- Another tank of the group has it, or your pet
function NP.OtherTankHolds(unit)
    if NP.PetHolds(unit) then return true end
    for _, tank in ipairs(state.tanks) do
        local other = Readable(UnitThreatSituation(tank, unit))
        if type(other) == "number" and other >= 2 then return true end
    end
    return false
end

-- the threat colour, or nil for the plate's own colour
local function ThreatRGB(unit, db)
    local mode = db.threat
    if mode == "off" or (mode == "groups" and not state.inGroup) then return nil end
    if C_Secrets and C_Secrets.ShouldUnitThreatStateBeSecret then
        local ok, secret = pcall(C_Secrets.ShouldUnitThreatStateBeSecret, "player", unit)
        if not ok or not canaccessvalue(secret) or secret then return nil end
    end
    local raw = UnitThreatSituation("player", unit)
    local status = Readable(raw)
    -- (not on its threat list yet, as when your pet pulls: only the pet's threat counts; a secret
    -- answer isn't "not on the list")
    if raw == nil and NP.PetHolds(unit) then status = 0 end
    if type(status) ~= "number" then return nil end
    local fighting = Readable(UnitAffectingCombat(unit))
    if not fighting then return nil end
    local key
    if state.role == "tank" then
        if status == 3 then key = "holding"
        elseif status == 2 then key = "losing"
        else
            key = NP.OtherTankHolds(unit) and "offtank" or "lost"
        end
    else
        if status == 1 then key = "gaining" elseif status >= 2 then key = "aggro"
        elseif NP.PetHolds(unit) then key = "offtank"
        elseif db.threatSafe then key = "safe" end
    end
    -- Keep Mob Colour (tanks): a mob you hold keeps its own colour (mob type, reaction);
    -- the key stays, so Bigger Plate still shrinks it
    if key == "holding" and db.threatKeepHeld then return nil, nil, nil, key end
    if key then
        local c = NP.Color(key)
        return c[1], c[2], c[3], key
    end
end

-- Threat Scale (tanks): a mob you lost grows, one someone is taking grows a little, one you hold
-- shrinks a little; another tank's stays as it is. One size per state, never animated (the target's is).
C.THREAT_SCALE = { lost = 1.15, losing = 1.07, holding = 0.92 }

-- A target can exist without a visible plate. Share that lookup across a queued pass.
function NP.HasTarget(targetState)
    local hasTarget = targetState and targetState.hasTarget
    if hasTarget == nil then
        hasTarget = not not UnitExists("target")
        if targetState then targetState.hasTarget = hasTarget end
    end
    return hasTarget
end
-- (no lookup when both settings give the same result)
local function OtherPlateValue(targetState, withTarget, noTarget)
    withTarget, noTarget = withTarget or 1, noTarget or 1
    if withTarget == noTarget then return withTarget end
    return NP.HasTarget(targetState) and withTarget or noTarget
end

function NP.ApplyScale(p, targetState)
    local db = PDB(p)
    -- The settings preview stays at the size of its box.
    local k = 1
    if not p.sample then
        -- your target: the same size as the others (Not Targeted) here, the game's own target zoom grows it the rest
        -- of the way, animated by the game (NP.EngineTargetScale). One target to another: nothing to do here.
        if p.targetShown then k = tonumber(db.notTargetScale) or 1
        elseif p.softShown and (tonumber(db.softTargetScale) or 0) > 0 then k = db.softTargetScale   -- (0: Off)
        else k = OtherPlateValue(targetState, db.notTargetScale, db.noTargetScale) end
        -- with no target, the game's target zoom goes on the action target's plate, or on the NPC the Interact Key
        -- would use: taken back out, so the plate has the size set here
        if (p.softShown or p.interactShown) and not NP.HasTarget(targetState) then
            local zoom = NP.EngineTargetScale(SharedSettings())
            if zoom > 0 then k = k / zoom end
        end
        if db.threatScale and state.role == "tank" and p.threatKey then k = k * (C.THREAT_SCALE[p.threatKey] or 1) end
        -- the type's own Scale: Minor at 80% and the rest at 100%, the target scale on top
        k = k * (tonumber(db.typeScale) or 100) / 100
    end
    -- a plate just taken, a threat change and the previews jump; picking a target grows and shrinks
    local jump = p.sample or p.scaleFresh or not p.scaleNow or p.scaleThreat ~= p.threatKey
    -- (every scale step re-lays out the whole plate, about 1.2 ms a frame with all
    -- plates gliding at once) only the plate that becomes or stops being your target glides; the others
    -- (Non-Target Scale, No Target Scale) take their size in one step
    local wasTarget = p.scaleTarget
    p.scaleTarget = (p.targetShown and "target") or (p.softShown and "soft") or false
    -- (and in one step all at once cost up to 5.6 ms in one frame: those go a few plates a frame)
    local spread = not jump and wasTarget == p.scaleTarget
    p.scaleFresh, p.scaleThreat = nil, p.threatKey
    if p.scaleNow == k then return end
    p.scaleNow = k
    local visible = p.root:IsVisible()
    if spread and visible then NP.SpreadScale(p, k)
    elseif jump or spread or not visible then NP.StopScale(p) p.root:SetScale(k)
    else NP.GlideScale(p, k) end
end

-- TARGET SCALE, as smooth as Blizzard's own plates: one clock over the plates on their way to a new size
C.SCALE_TIME = 0.15
C.SCALE_STEPS_A_FRAME = 3   -- one-step size changes (Non-Target Scale) a frame: each re-lays out a whole plate
NP.Glide = { plates = {}, steps = {}, driver = CreateFrame("Frame") }
NP.Glide.driver:Hide()
function NP.GlideScale(p, k)
    NP.Glide.steps[p] = nil
    local glide = NP.Glide.plates[p] or {}
    glide.from, glide.to, glide.time = p.root:GetScale(), k, 0
    NP.Glide.plates[p] = glide
    NP.Glide.driver:Show()
end
-- the plates whose size changes in one step, a few a frame (the latest size wins)
function NP.SpreadScale(p, k)
    NP.Glide.plates[p] = nil
    NP.Glide.steps[p] = k
    NP.Glide.driver:Show()
end
function NP.StopScale(p)
    NP.Glide.plates[p] = nil
    NP.Glide.steps[p] = nil
end
NP.Glide.driver:SetScript("OnUpdate", function(driver, elapsed)
    local steps, n = NP.Glide.steps, 0
    for p, k in pairs(steps) do
        if n >= C.SCALE_STEPS_A_FRAME then break end
        steps[p] = nil
        p.root:SetScale(k)
        n = n + 1
    end
    for p, glide in pairs(NP.Glide.plates) do
        glide.time = glide.time + elapsed
        local left = 1 - glide.time / C.SCALE_TIME
        if left <= 0 then
            NP.Glide.plates[p] = nil
            p.root:SetScale(glide.to)
        else
            p.root:SetScale(glide.to + (glide.from - glide.to) * left * left)   -- (slows down as it gets there)
        end
    end
    if not next(NP.Glide.plates) and not next(steps) then driver:Hide() end
end)

-- The bar's colour, and the Outer Glow's with it (the glow always takes the bar's colour)
-- the bar, border and level art are painted only when their colour changed; a
-- layout or a claim paints them again (p.barDirty, p.borderDirty). A colour Lua can't read is always written.
function NP.BarColor(p, r, g, b)
    -- a hidden colour is never compared, the new one nor the last one painted: that is an error
    local known = canaccessvalue(r) and canaccessvalue(g) and canaccessvalue(b)
    if known and p.barKnown and not p.barDirty and p.barR == r and p.barG == g and p.barB == b then return end
    p.health:SetStatusBarColor(r, g, b)
    p.barDirty = false
    p.barR, p.barG, p.barB = r, g, b
    p.barKnown, p.barSet = known, true
    if p.targetGlow:IsShown() then ApplyVisual(p, "PaintGlow") end
    -- Name Colour: Same as Bar follows it (the name above too)
    if p.nameFollowsBar and p.unit then
        NP.PaintNameColour(p, PDB(p), p.unit, NP.IsPlayer(p))
        local fs = p.aboveName
        if fs and p.aboveKind and fs:IsShown() then
            if p.aboveColor then fs:SetTextColor(p.aboveColor:GetRGB()) else pcall(fs.SetTextColor, fs, p.name:GetTextColor()) end
        end
    end
end

function NP.PaintGlow(p)
    local r, g, b = 1, 1, 1
    if p.barSet then r, g, b = p.barR, p.barG, p.barB end
    for _, t in ipairs(p.targetGlow.parts) do t:SetVertexColor(r, g, b, C.GLOW_ALPHA) end
    for _, t in ipairs(p.levelGlow.parts) do t:SetVertexColor(r, g, b, C.GLOW_ALPHA) end
    for _, t in ipairs(p.threatGlow.parts) do t:SetVertexColor(r, g, b, C.GLOW_ALPHA) end
    for _, t in ipairs(p.discGlow.parts) do t:SetVertexColor(r, g, b, C.GLOW_ALPHA) end
end

-- The number's colour, by Role: Blizzard's threat colours. Damage and healers: yellow, orange and red
-- as they pull it. A tank the other way round: orange losing it, red lost. All is well (a tank holding it, or another
-- tank or your pet; no threat as damage or healer): the bar's You Hold It green (or your pick). White: not readable.
function NP.ThreatTextRGB(unit, status)
    if not GetThreatStatusColor or type(status) ~= "number" then return 1, 1, 1 end
    local safe = NP.Color("holding")
    if state.role == "tank" then
        if status == 2 then return GetThreatStatusColor(2) end
        if status < 2 and not (unit and NP.OtherTankHolds(unit)) then return GetThreatStatusColor(3) end
    elseif status >= 1 then
        return GetThreatStatusColor(status)
    end
    return safe[1], safe[2], safe[3]
end
-- THREAT PERCENTAGE (Extras > Threat, off): your threat on the unit as a number, in NP.ThreatTextRGB's colours.
-- 100% is where you pull it; a tank holding it reads its lead over the next. Shown in a fight with threat on it, and on
-- the Test plates; never on Name Only plates. A threat the game keeps hidden shows nothing.
-- Off, In a Group ("groups"), In an Instance ("instances") or Always (saved true / false while it
-- was a switch, and still for Always and Off)
function NP.ThreatPercentOn(db)
    local mode = db.threatPercent
    if mode == "groups" then return state.inGroup and true or false end
    -- In a Group or with a Pet: a pet that tanks solo counts as a group
    if mode == "groupsPet" then return (state.inGroup or Readable(UnitExists("pet"))) and true or false end
    if mode == "instances" then return state.inInstance and true or false end
    return mode and mode ~= "off" and true or false
end
-- the threat in the level's place (the level comes back without it), or in its own box
-- (a plain function, not one made on each colour update of every plate)
function NP.PlaceThreatText(p, fs, shown)
    if p.threatInLevel then p.level:SetShown(not shown and p.levelShown or false) end
    if p.threatBox then
        local boxShown = shown and p.threatBoxOn or false
        if p.threatBoxShown ~= boxShown then
            p.threatBox:SetShown(boxShown)
            p.threatBoxShown = boxShown
            p.threatGlow:SetShown(boxShown and p.targetGlow:IsShown() or false)
            -- the pieces on the right make room only while the box shows: out of a
            -- fight they sit right beside the plate
            RequestSideLayout(p)
        end
    end
    fs:SetShown(shown and (p.threatInLevel or p.threatBoxOn) or false)
end
function NP.UpdateThreatText(p, db)
    local fs = p.threatText
    if not fs then return end
    local unit = p.unit
    local display, status
    local Place = NP.PlaceThreatText
    local wanted = NP.ThreatPercentOn(db) or (NP.testKind and db.threatPercent and db.threatPercent ~= "off")
    if wanted and unit and not p.nameOnly then
        if NP.testKind then
            display, status = 75, 1
        else
            -- the numbers are read whenever the game hands them over, even when ShouldUnitThreatStateBeSecret
            -- says yes (or the text never shows in a fight). A secret percent goes into the text unread (ns.ThreatPercent, ns.ThreatPercentText).
            local secret, isLead
            display, status, secret, isLead = ns.ThreatPercent(unit)
            if secret then
                local text, percent = ns.ThreatPercentText(display, isLead)
                if not (text and pcall(fs.SetFormattedText, fs, percent, text)) then Place(p, fs, false) return end
                fs:SetTextColor(NP.ThreatTextRGB(unit, status))
                Place(p, fs, true)
                return
            end
        end
    end
    if type(display) ~= "number" or display <= 0 then Place(p, fs, false) return end
    fs:SetTextColor(NP.ThreatTextRGB(unit, status))
    fs:SetFormattedText("%.0f%%", display)
    Place(p, fs, true)
end

-- the flags UNIT_FLAGS can change that the plate shows: in a fight, tapped, attackable, helpable. True when all
-- read the same as at the last UNIT_FLAGS (one unreadable: never the same)
function NP.FlagsSame(p)
    local unit = p.unit
    local a, b = Readable(UnitAffectingCombat(unit)), Readable(UnitIsTapDenied(unit))
    local c, d = Readable(UnitCanAttack("player", unit)), Readable(UnitCanAssist("player", unit))
    if a == nil or b == nil or c == nil or d == nil then p.flagSig = nil return false end
    local sig = (a and 1 or 0) + (b and 2 or 0) + (c and 4 or 0) + (d and 8 or 0)
    if sig == p.flagSig then return true end
    p.flagSig = sig
    return false
end

-- threatOnly: a threat event (D.THREAT) and nothing else. The plate's own colour (focus, mob type, reaction or
-- class) can't have changed then: once a whole pass has painted it (p.colorDone), a threat look that reads the
-- same only updates the threat text.
function NP.UpdateColor(p, threatOnly)
    local db, unit = PDB(p), p.unit
    if not (db and unit) then return end
    local tapped = UnitIsTapDenied(unit)
    if Readable(tapped) then
        p.colorDone = nil
        -- no threat look: not one it had before the tap, nor the last unit's on this plate
        p.threatRGB = nil
        if p.threatKey then
            p.threatKey = nil
            ApplyVisual(p, "ApplyScale")
        end
        NP.UpdateThreatText(p, db)
        ApplyVisual(p, "PaintBorder")
        local c = NP.Color("tapped")
        NP.BarColor(p, c[1], c[2], c[3])
        return
    end
    local r, g, b, threatKey = ThreatRGB(unit, db)
    if threatOnly and p.colorDone and threatKey == p.threatKey then
        local t = p.threatRGB
        if (r == nil and t == nil) or (r ~= nil and t ~= nil and t[1] == r and t[2] == g and t[3] == b) then
            NP.UpdateThreatText(p, db)
            return
        end
    end
    p.colorDone = true
    if threatKey ~= p.threatKey then
        local before = p.threatKey
        p.threatKey = threatKey
        ApplyVisual(p, "ApplyScale")
        -- Aggro Flash: it turned on you (damage / healer) or away from you (tank)
        if db.aggroFlash and not p.nameOnly and before and (threatKey == "aggro" or threatKey == "lost") then NP.Flash(p) end
    end
    -- (one table per plate, filled again: PaintBorder tells it apart from the target colour by identity)
    if r then
        local t = p.threatBuf or {}
        t[1], t[2], t[3] = r, g, b
        p.threatBuf, p.threatRGB = t, t
    else
        p.threatRGB = nil
    end
    NP.UpdateThreatText(p, db)
    ApplyVisual(p, "PaintBorder")
    if r then NP.BarColor(p, r, g, b) return end
    -- your focus (Focus Colour), then the mob type colours
    if db.colorFocus and p.gamePlate and p.gamePlate == C_NamePlate.GetNamePlateForUnit("focus") then
        local c = NP.Color("focus")
        NP.BarColor(p, c[1], c[2], c[3])
        return
    end
    r, g, b = NP.MobRGB(unit, db)
    if r then NP.BarColor(p, r, g, b) return end
    local mode = db.healthColor
    local rpColor = mode == "class" and NP.RP.active and canaccessvalue(tapped) and NP.RPHealthColor(p)
    if rpColor then
        NP.BarColor(p, rpColor:GetRGB())
        return
    elseif mode == "health" and UF and UF.HealthBarColor then
        r, g, b = UF.HealthBarColor(unit, true, db, true)
    elseif mode == "reaction" then
        r, g, b = ReactionRGB(unit)
    elseif mode == "off" then
        local ok, sr, sg, sb = pcall(UnitSelectionColor, unit, true)
        if ok then r, g, b = sr, sg, sb end
    elseif NP.IsPlayer(p) and K and K.GetHealthColor then
        r, g, b = K.GetHealthColor(unit, true)   -- Class & Reaction: a player's class colour
    else
        r, g, b = ReactionRGB(unit)              -- everyone else in the plates' reaction colours
    end
    -- (type: a hidden colour isn't compared)
    if type(r) == "nil" then r, g, b = ReactionRGB(unit) end
    if type(r) == "nil" then local c = NP.Color("hostile") r, g, b = c[1], c[2], c[3] end
    NP.BarColor(p, r, g, b)
end

-- a dead mob's plate goes at once: the game takes it away a while later on Forever. A
-- player's stays (a friend to resurrect).
function NP.UpdateDead(p)
    local dead = UnitIsDead(p.unit)
    dead = canaccessvalue(dead) and dead and NP.IsPlayer(p) == false or false
    if (p.deadHidden or false) == dead then return end
    p.deadHidden = dead
    p.root:SetShown(not (p.hiddenPlate or p.unitHidden or dead))
end

function NP.UpdateHealth(p, glide, mask)
    local unit, values = p.unit, p.healthValues
    if not p.sample and unit then NP.UpdateDead(p) end
    local shown = not (p.nameOnly or p.hiddenPlate or p.unitHidden)
    if not mask or band(mask, D.MAXHEALTH) ~= 0 then
        values.max = UnitHealthMax(unit)
        p.health:SetMinMaxValues(0, values.max)
        if p.trail and p.damageTrail then p.trail:SetMinMaxValues(0, values.max) end
    elseif shown and values.showMax then
        local _, max = p.health:GetMinMaxValues()
        values.max = max
    end
    -- Other addons can read this StatusBar even when the plate shows just the name.
    values.cur = UnitHealth(unit)
    ns.SetBarValue(p.health, values.cur, glide and p.smoothHealth)
    if shown then
        if UF and UF.SetDamageTrail and (p.damageTrail or not mask) then
            UF.SetDamageTrail(p.trail, unit, glide, p.damageTrail, values)
        end
        local lostAlpha
        if p.textOn then
            K.HealthSource(unit, p.slots, values)
            lostAlpha = values.lostAlpha
            for _, slot in ipairs(p.healthTextSlots) do BT.Fill(p.texts[slot], p.slots[slot], values) end
            if p.hideHealthTextAtFull then
                if not values.showLost then lostAlpha = UnitHealthPercent(unit, true, UF.LostCurve()) end
                p.textHolder:SetAlpha(lostAlpha)
            end
        end
        if p.healthEdge and UF and UF.BarLookUpdate then UF.BarLookUpdate(p.health, unit, glide, nil, lostAlpha) end
        if p.execAt then NP.UpdateExecute(p) end
    end
    values.cur, values.max, values.percent, values.lost, values.lostAlpha = nil, nil, nil, nil, nil
    -- A queued flush also handles threat/colour events and repaints the plate once.
    if not mask and p.healthTint then NP.UpdateColor(p) end
end

function NP.UpdateHeals(p, mask)
    if p.nameOnly or p.hiddenPlate or p.unitHidden then return end
    local unit = p.unit
    local resize = not mask or band(mask, D.MAXHEALTH) ~= 0
    if resize then
        -- The health bar receives the new range first, including when a plate changes units.
        local _, max = p.health:GetMinMaxValues()
        p.heal:SetMinMaxValues(0, max)
        p.absorb:SetMinMaxValues(0, max)
    end
    local heals = resize or band(mask, D.HEALS) ~= 0
    local absorbs = resize or band(mask, D.ABSORB) ~= 0
    local getHeals, getAbsorbs, source = UnitGetIncomingHeals, UnitGetTotalAbsorbs, unit
    local calc = p.calc
    if calc and UnitGetDetailedHealPrediction and pcall(UnitGetDetailedHealPrediction, unit, "player", calc) then
        getHeals, getAbsorbs, source = calc.GetIncomingHeals, calc.GetDamageAbsorbs, calc
        -- MissingHealth subtracts incoming heals from the room for a shield. WithAbsorbs
        -- counts shields in the maximum used to clamp heals. Unknown modes refresh both.
        if (heals and not p.shieldIgnoresHeals) or (absorbs and not p.healIgnoresShields) then
            heals, absorbs = true, true
        end
    end
    if source ~= p.predictionSource then
        -- Switching between calculated and raw amounts also changes the untouched overlay.
        p.predictionSource = source
        heals, absorbs = true, true
    end
    if heals then
        local ok, incoming = pcall(getHeals, source)
        if ok then pcall(p.heal.SetValue, p.heal, incoming) end
    end
    if absorbs then
        local ok, absorbs = pcall(getAbsorbs, source)
        if ok then pcall(p.absorb.SetValue, p.absorb, absorbs) end
    end
end

-- NAMES ABOVE PLATE (per type): the name above the plate, as the unit frames' Name
-- Above Frames: Off, or Left / Centre / Right with First, Full or Last Name (nameAbove =
-- "<slot>:<firstname|fullname|lastname>"). Debuffs and buffs above the plate move up by its height
-- (p.nameAboveLift). Never on a Name Only or hidden plate: the name is the plate there.
function NP.NameAbovePick(db)
    local v = db.nameAbove
    if type(v) ~= "string" then return nil end
    local slot, kind = v:match("^(%a+):(%a+)$")
    if (slot == "left" or slot == "middle" or slot == "right") and BT.NAMES[kind] then
        return slot, kind
    end
end
function NP.LayoutNameAbove(p, db)
    local slot, kind = NP.NameAbovePick(db)
    local nameOnly = db.plate == "name" and not p.layFull
    if not slot or nameOnly or db.plate == "hidden" then
        if p.aboveName then p.aboveName:Hide() end
        p.nameAboveLift, p.aboveKind = 0, nil
        NP.PlaceTopArrow(p)
        return
    end
    local fs = p.aboveName
    if not fs then
        fs = p.root:CreateFontString(nil, "OVERLAY")
        fs:SetWordWrap(false)
        p.aboveName = fs
    end
    ApplyFontTo(fs, db.nameFont)
    local at = (slot == "left" and "LEFT") or (slot == "right" and "RIGHT") or ""
    fs:ClearAllPoints()
    fs:SetPoint("BOTTOM" .. at, p.box, "TOP" .. at, (slot == "left" and 1) or (slot == "right" and -1) or 0, C.AURA_GAP)
    fs:SetJustifyH(at == "" and "CENTER" or at)
    fs:SetWidth(math_max(20, p.plateW or db.width))
    fs:Show()
    local _, size = fs:GetFont()
    p.aboveKind = kind
    p.nameAboveLift = math_floor((tonumber(size) or 12) + C.AURA_GAP + 1)
    NP.PlaceTopArrow(p)
end
-- its text and colour: the unit's, in the bar name's colour (a settings sample: the sample's name)
function NP.UpdateNameAbove(p)
    local fs = p.aboveName
    if not (fs and p.aboveKind and fs:IsShown()) then return end
    if p.unit and UnitExists(p.unit) then
        -- Level: Follow Name goes in front of this name too
        local name = (NP.RPText and NP.RPText(p)) or ns.UnitDisplayName(p.unit, nil, BT.FullOf(p.aboveKind), NP.RP and NP.RP.active)
        NP.SetNameWithLevel(fs, p, p.unit, name)
    else
        fs:SetText(p.sampleName or "")
    end
    local full = p.aboveColor
    if full then fs:SetTextColor(full:GetRGB()) else fs:SetTextColor(p.name:GetTextColor()) end
end

function NP.UpdateName(p)
    NP.UpdateBarName(p)
    NP.UpdateNameAbove(p)
end
function NP.UpdateBarName(p)
    local db, unit = PDB(p), p.unit
    -- the colour even with no name in the bar: Names Above Plate takes it, and it kept
    -- the colour of whichever unit the plate had shown before
    if not (p.nameSlot or p.aboveKind) then return end
    p.aboveColor, p.nameFollowsBar = nil, nil
    -- the first name, or the surname too when Bar Text picks Full Name; Follow Name puts the level in
    -- front, in its colour
    if p.nameSlot then
        -- Total RP 3 on: its plate data decides (NP.RPText); none for this plate: the game name
        local name = (NP.RPText and NP.RPText(p)) or ns.UnitDisplayName(unit, nil, p.nameFull or false, NP.RP and NP.RP.active)
        NP.SetNameWithLevel(p.name, p, unit, name)
        -- a new name moves where its text ends: the quest mark beside it follows
        if p.nameOnly and (p.quest:IsShown() or p.questText:IsShown()) then NP.PlaceNameOnlyQuest(p) end
    end
    -- Party Colour (groupColor) and Raid Colour: your party or raid members' names in their own
    -- colour; other players by class, everyone else white. (Raid Colour never set follows the old
    -- Group Colour switch, which covered both.)
    local rpColor = NP.RPColor and NP.RPColor(p)
    if rpColor then
        p.name:SetTextColor(rpColor:GetRGB())
        return
    end
    local player = Readable(UnitIsPlayer(unit))
    if player then
        local raidOn = db.raidColor
        if raidOn == nil then raidOn = db.groupColor end
        local key
        if IsInRaid() then
            if raidOn and Readable(UnitInRaid(unit)) then key = "raid" end
        elseif db.groupColor and Readable(UnitInParty(unit)) then
            key = "group"
        end
        if key then
            local c = NP.Color(key)
            p.name:SetTextColor(c[1], c[2], c[3])
            return
        end
    end
    -- Colour Guild Members: your guild's names in Blizzard's guild green
    -- on Friendly Player's Name Only plates (off)
    if player and p.nameOnly and db.guildColor and p.kind == "friendlyPlayer" and UnitIsInMyGuild
        and Readable(UnitIsInMyGuild(unit)) then
        local g = ChatTypeInfo and ChatTypeInfo.GUILD
        p.name:SetTextColor(g and g.r or 0.25, g and g.g or 1, g and g.b or 0.25)
        return
    end
    NP.PaintNameColour(p, db, unit, player)
end

-- Name Colour (per type, nameColor; off): Off · Reaction · Class & Reaction · Same as Bar. Off is the
-- default look: white on a full plate, and on a Name Only plate players by class, the rest by reaction. The old
-- Colour Names by Class switch (nameClassColor) reads as Class & Reaction.
function NP.NameColorMode(db)
    local mode = db and db.nameColor
    if mode then return mode end
    return db and db.nameClassColor and "class" or "off"
end
-- A colour Lua can read: lifted towards white when the name sits on a bar of that same colour, or it is
-- lost in it (Names Above Plate keeps the full colour, p.aboveColor)
function NP.PaintNameColour(p, db, unit, player, r, g, b)
    local mode = NP.NameColorMode(db)
    p.nameFollowsBar = mode == "bar" or nil
    if mode == "bar" then
        if p.barSet then r, g, b = p.barR, p.barG, p.barB end
    elseif mode == "reaction" then
        r, g, b = ReactionRGB(unit)
    elseif mode == "class" or p.nameOnly then
        if player then
            local _, class = UnitClass(unit)
            local ok, color = pcall(C_ClassColor.GetClassColor, class)
            if ok and color then r, g, b = color:GetRGB() end
        end
        if r == nil then r, g, b = ReactionRGB(unit) end
    end
    NP.SetNameRGB(p, db, mode, player, r, g, b)
end
-- (the live plates' and the settings preview's)
function NP.SetNameRGB(p, db, mode, player, r, g, b)
    if r == nil then p.name:SetTextColor(1, 1, 1) return end
    local readable = canaccessvalue(r) and canaccessvalue(g) and canaccessvalue(b)
    if not p.nameOnly and p.nameSlot then
        local bars = db.healthColor
        local sameAsBar = mode == "bar"
            or (readable and p.barKnown and p.barR == r and p.barG == g and p.barB == b)
            or (mode == "class" and player and bars ~= "health" and bars ~= "reaction" and bars ~= "off")
        if sameAsBar then
            if not readable then p.name:SetTextColor(1, 1, 1) return end
            p.aboveColor = CreateColor(r, g, b)
            local k = C.NAME_LIFT
            r, g, b = r + (1 - r) * k, g + (1 - g) * k, b + (1 - b) * k
        end
    end
    if not pcall(p.name.SetTextColor, p.name, r, g, b) then p.name:SetTextColor(1, 1, 1) end
end

C.NAME_LIFT = 0.6   -- Name Colour: how far towards white on a bar of the same colour

-- The NPC title is the second tooltip line (one lower in Colourblind Mode), unless
-- that line is its level. A pet's line names its owner, so only cache unowned NPCs by name.
C.TITLE_SIZE = 0.8
C.SAMPLE_SECONDS = { 24, 8, 75, 3, 42, 130, 15, 6 }   -- the settings preview's aura times
C.TITLES = {}   -- NPC name -> its title, or false for none
function NP.NPCTitle(unit)
    if IsInInstance() then return nil end
    local owner = UnitOwnerGUID(unit)
    local key
    if canaccessvalue(owner) and not owner then
        local name = UnitName(unit)
        if canaccessvalue(name) and type(name) == "string" then key = name end
    end
    if key and C.TITLES[key] ~= nil then return C.TITLES[key] or nil end
    if not (C_TooltipInfo and C_TooltipInfo.GetUnit) then return nil end
    local ok, data = pcall(C_TooltipInfo.GetUnit, unit)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
    local colourblind = tonumber(GetCVar("colorblindMode")) or 0
    local line = data.lines[2 + colourblind]
    local text = type(line) == "table" and line.leftText
    local title = false
    if canaccessvalue(text) and type(text) == "string" and text ~= "" then
        -- a level line ("Level 30 Humanoid", "Level ?? Elite") is no title
        local levelWord = _G.LEVEL or "Level"
        if not text:find(levelWord, 1, true) then title = text end
    end
    -- (remembered only once the tooltip has that line: one still loading would be "no title" for good)
    if key and type(line) == "table" then C.TITLES[key] = title end
    return title or nil
end
-- SHOW TITLES (per type): NPC types on by default, players and Minor off
function NP.TitlesOn(db, kind)
    local v = db and db.showTitles
    if v == nil then v = kind == "friendlyNpc" or kind == "enemyNpc" end
    return v and true or false
end
-- a player's title: their PvP name ("Corporal Bob Smith") less their name; nil without one
function NP.PlayerTitle(unit)
    local pvp = UnitPVPName and UnitPVPName(unit)
    local name = ns.UnitDisplayName(unit, nil, true, true)   -- (the game's name: the PvP name holds that one)
    if not (canaccessvalue(pvp) and canaccessvalue(name) and type(pvp) == "string" and type(name) == "string") then return nil end
    if name == "" or pvp == name then return nil end
    local a, b = pvp:find(name, 1, true)
    if not a then return nil end
    local title = (pvp:sub(1, a - 1) .. pvp:sub(b + 1)):gsub("%s+", " ")
    title = title:gsub("^%s*,?%s*", ""):gsub("%s+$", "")
    return title ~= "" and title or nil
end
-- SHOW GUILD NAME (the player types, off): a player's guild on a Name Only plate,
-- under the title when there is one, as Blizzard writes it: <Guild>. A secret one is left out.
function NP.UpdateGuild(p)
    local fs = p.guildName
    if not fs then return end
    local guild
    if p.nameOnly and p.unit and (p.kind == "friendlyPlayer" or p.kind == "enemyPlayer") and PDB(p).showGuild then
        guild = GetGuildInfo(p.unit)
        if not (canaccessvalue(guild) and type(guild) == "string" and guild ~= "") then guild = nil end
    end
    if not guild then fs:Hide() return end
    fs:SetText("<" .. guild .. ">")
    local c = ns.PALETTE.parchment
    fs:SetTextColor(c[1], c[2], c[3], 1)
    fs:ClearAllPoints()
    fs:SetPoint("TOP", (p.npcTitle and p.npcTitle:IsShown()) and p.npcTitle or p.name, "BOTTOM", 0, -1)
    fs:Show()
end
-- the lines under a Name Only name: the title, then the guild
function NP.UpdateTitle(p)
    NP.UpdateTitleLine(p)
    NP.UpdateGuild(p)
end
function NP.UpdateTitleLine(p)
    local fs = p.npcTitle
    if not fs then return end
    local title
    if p.nameOnly and p.unit and NP.TitlesOn(PDB(p), p.kind) then
        if p.kind == "friendlyPlayer" or p.kind == "enemyPlayer" then title = (NP.RPTitle and NP.RPTitle(p)) or NP.PlayerTitle(p.unit)
        else title = NP.NPCTitle(p.unit) end
    end
    if not title then fs:Hide() return end
    fs:SetText(title)
    -- its own colour, apart from the name's: a light parchment, clear of the warrior brown
    local c = ns.PALETTE.parchment
    fs:SetTextColor(c[1], c[2], c[3], 1)
    fs:Show()
end

-- FACTION ICON (Friendly and Enemy Player, off): the player's faction crest where the
-- elite dragon sits on NPC plates. The PvP crest FlareUI's unit frames use (atlas, or the old file).
C.FACTION_ART = {
    Horde = { "UI-HUD-UnitFrame-SmallCircle-Horde", "Interface\\TargetingFrame\\UI-PVP-Horde" },
    Alliance = { "UI-HUD-UnitFrame-SmallCircle-Alliance", "Interface\\TargetingFrame\\UI-PVP-Alliance" },
}
function NP.PlayerKind(kind) return kind == "friendlyPlayer" or kind == "enemyPlayer" end
-- the crest on the icon (faction nil or neutral: hidden)
function NP.PaintFaction(icon, faction)
    local art = type(faction) == "string" and C.FACTION_ART[faction]
    if not art then icon:Hide() return end
    -- (the unit frames' helper: the atlas when the client has it, its lookup cached, else the file)
    if K and K.SetIconArt then
        K.SetIconArt(icon, art[1], art[2])
    elseif C_Texture.GetAtlasInfo(art[1]) then
        icon:SetAtlas(art[1], false)
    else
        icon:SetTexture(art[2])
    end
    icon:Show()
end

-- Faction Icon (per type): true on every player, "pvp" only on those flagged for PvP. In
-- battlegrounds the flag can't be read, but everyone there is flagged: shown then.
function NP.FactionShown(setting, unit)
    if setting ~= "pvp" then return setting and true or false end
    local flagged = UnitIsPVP(unit)
    if not canaccessvalue(flagged) then return true end
    return flagged and true or false
end

function NP.UpdateLevel(p)
    local db, unit = PDB(p), p.unit
    -- player plates: Faction Icon in the dragon's place (players are never elite or rare)
    local playerKind = NP.PlayerKind(p.kind)
    local showRarity = not p.nameOnly and not C.NO_RARITY[p.kind] and db.rarityIcon ~= false
    local classification
    if showRarity or (p.levelShown and not p.levelFollow) then classification = Readable(UnitClassification(unit)) end
    -- elite gold, rare silver
    local atlas
    if showRarity then
        if classification == "elite" or classification == "worldboss" then atlas = C.ELITE_GOLD
        elseif classification == "rare" or classification == "rareelite" then atlas = C.ELITE_SILVER end
    end
    if playerKind and not p.nameOnly and NP.FactionShown(db.factionIcon, unit) then
        NP.PaintFaction(p.elite, Readable(UnitFactionGroup(unit)))
    elseif atlas and C_Texture.GetAtlasInfo(atlas) then p.elite:SetAtlas(atlas) p.elite:Show() else p.elite:Hide() end
    NP.UpdateClassIcon(p)
    if p.levelFollow then NP.UpdateName(p) return end
    if not p.levelShown then return end
    local level = ns.UnitShownLevel(unit)
    if not canaccessvalue(level) then p.level:SetText("") return end
    if type(level) == "number" and level < 0 or classification == "worldboss" then
        ns.SetHighLevelText(p.level)
        return
    end
    p.level:SetText(level)
    local color = ns.UnitLevelColor(unit, level)
    if color then p.level:SetTextColor(color.r, color.g, color.b) else p.level:SetTextColor(1, 0.82, 0) end
end

-- GetRaidTargetIndex can be secret: a secret is never nil, so it means a marker is set
function NP.UpdateRaid(p)
    local index = GetRaidTargetIndex(p.unit)
    local show
    if not canaccessvalue(index) then show = true else show = index ~= nil and index > 0 end
    if show then SetRaidTargetIconTexture(p.raid, index) end
    p.raid:SetShown(show)
end

-- ACTION TARGET: the plate Blizzard's action targeting has picked (soft enemy or friend) and that
-- isn't your target. Blizzard's own plates give it a faint outline; ours give it the target's border at half
-- strength (always on), and the Action Target state's Scale and Opacity when set. Compared by plate, as the target.
-- The two plates are looked up once a frame.
function NP.SoftPlates()
    local now = GetTime()
    if state.softAt ~= now then
        state.softAt = now
        state.softEnemy = C_NamePlate.GetNamePlateForUnit("softenemy")
        state.softFriend = C_NamePlate.GetNamePlateForUnit("softfriend")
        state.softInteract = C_NamePlate.GetNamePlateForUnit("softinteract")
    end
    return state.softEnemy, state.softFriend
end
function NP.IsSoft(p, isTarget)
    if isTarget or p.sample or not p.gamePlate then return false end
    local enemy, friend = NP.SoftPlates()
    return p.gamePlate == enemy or p.gamePlate == friend
end
-- the one the Interact Key would use (an NPC you walk past). Not an action target: no border and no Scale of
-- its own, only the game's target zoom, which NP.ApplyScale takes back out
function NP.IsInteract(p, isTarget)
    if isTarget or p.sample or not p.gamePlate then return false end
    NP.SoftPlates()
    return p.gamePlate == state.softInteract
end
-- the border colour for it: halfway from bronze to the target's. One table, filled again on each call:
-- PaintBorder copies the numbers out at once.
C.SOFT_RGB = {}
function NP.SoftColor(preview)
    local t, b, k, c = NP.Color("target", preview), ns.BORDER_COLOR, C.SOFT_BORDER, C.SOFT_RGB
    c[1], c[2], c[3] = b.r + (t[1] - b.r) * k, b.g + (t[2] - b.g) * k, b.b + (t[3] - b.b) * k
    return c
end

-- Your target: the bright border, Target Scale, full opacity. Compared by plate (UnitIsUnit can be
-- secret; the plate for "target" is a plain frame).
function NP.UpdateTarget(p, targetPlate)
    local db = PDB(p)
    local isTarget = p.gamePlate ~= nil and p.gamePlate == targetPlate
    if p.sample then isTarget = p.sampleTarget or false end
    local soft = NP.IsSoft(p, isTarget)
    local interact = NP.IsInteract(p, isTarget)
    if p.targetShown == isTarget and (p.softShown or false) == soft then
        if (p.interactShown or false) ~= interact then
            p.interactShown = interact
            ApplyVisual(p, "ApplyScale")
        end
        return
    end
    p.targetShown, p.softShown, p.interactShown = isTarget, soft, interact
    -- Bar Text Only on Target: the numbers and the name on the bar (shown as the layout left them, else hidden;
    -- the numbers' alpha stays Hide Value at Full Health's)
    if not p.nameOnly then
        local text = isTarget or not db.textOnTarget
        p.textHolder:SetShown(p.textOn and text)
        p.name:SetShown(p.nameSlot ~= nil and text)
    end
    ApplyVisual(p, "PaintBorder")
    p.outline:SetShown(isTarget and not p.edgeFile and not p.nameOnly and db.targetBorder ~= false)
    NP.UpdateTargetLook(p)
    ApplyVisual(p, "ApplyScale")
    ApplyVisual(p, "UpdateFade")
    if not p.sample and NP.Sab then pcall(NP.Sab.Apply, p) end
end

-- The border: your target's colour, else the threat colour (Threat Glow), else bronze
function NP.PaintBorder(p)
    local db = PDB(p)
    local c
    if p.targetShown and db.targetBorder ~= false then c = NP.Color("target", p.sample)
    -- (your action target over threat, as Blizzard's plates order them)
    elseif p.softShown and db.targetBorder ~= false then c = NP.SoftColor(p.sample)
    elseif db.threatGlow and p.threatRGB and p.threatKey ~= "safe" then c = p.threatRGB end
    -- Threat Glow: the pulsing border and its glow too (not over your target's own border; never for Safe Colour)
    local threat = c ~= nil and c == p.threatRGB and not p.nameOnly
    -- (always on) the plate under the mouse: its border a little lighter, whatever
    -- colour it has (the bronze, your target's or threat's); the bar's light is p.highlight (SetMouseover)
    local hover = state.mouseover == p and NP.HoverParts().border or false
    local r1, g1, b1 = c and c[1], c and c[2], c and c[3]
    if not p.borderDirty and p.paintedThreat == threat and p.paintedHover == hover and p.paintedR == r1 and p.paintedG == g1 and p.paintedB == b1 then return end
    p.paintedThreat, p.paintedHover, p.paintedR, p.paintedG, p.paintedB = threat, hover, r1, g1, b1
    p.borderDirty = false
    p.threatFx:SetShown(threat)
    if threat then
        NP.PaintImportantGlow(p.threatFx, c)
        if not p.threatFx.pulse:IsPlaying() then p.threatFx.pulse:Play() end
    elseif p.threatFx.pulse:IsPlaying() then
        -- (no animation runs while hidden)
        p.threatFx.pulse:Stop()
    end
    -- the level disc takes the same colour (the box's border below, with the plate's)
    if c then p.levelArt:SetVertexColor(c[1], c[2], c[3]) else p.levelArt:SetVertexColor(1, 1, 1) end
    if not p.edgeFile then return end
    local b = ns.BORDER_COLOR
    local r, g, bl, a
    if c then r, g, bl, a = c[1], c[2], c[3], 1 else r, g, bl, a = b.r, b.g, b.b, b.a end
    if hover then
        local k = C.HOVER_BORDER
        r, g, bl = r + (1 - r) * k, g + (1 - g) * k, bl + (1 - bl) * k
    end
    p.border:SetBackdropBorderColor(r, g, bl, a)
    p.levelBorder:SetBackdropBorderColor(r, g, bl, a)
    p.threatBoxBorder:SetBackdropBorderColor(r, g, bl, a)
end

-- whether this plate's casts are an enemy's, which you could interrupt (Kick Ready and its mark)
function NP.Kickable(p)
    if C.FRIENDLY[p.kind] or not p.unit then return false end
    local can = UnitCanAttack("player", p.unit)
    if not canaccessvalue(can) then return true end
    return can and true or false
end

-- Kick Ready Mark: while your interrupt is cooling down, a spark where on this cast it will be ready
-- (none on a cast you can't interrupt; gone once it's ready, when Kick Ready colours the bar)
function NP.UpdateKickMark(p, db, duration, channeling, notInterruptible)
    local cast = p.cast
    local KICK = UF and UF.KICK
    local spellID = db.castKickMark and KICK and KICK.Active and NP.Kickable(p) and KICK.Active()
    local wait = spellID and C_Spell.GetSpellCooldownDuration and C_Spell.GetSpellCooldownDuration(spellID, true)
    if not (spellID and wait and duration) or KICK.IsReady() then cast.kickClip:Hide() return end
    if not pcall(NP.KickBars, cast, duration, wait, channeling) then cast.kickClip:Hide() return end
    NP.PlaceKickMark(cast, channeling)
    if not pcall(cast.kickClip.SetAlphaFromBoolean, cast.kickClip, notInterruptible, 0, 1) then cast.kickClip:SetAlpha(1) end
    cast.kickClip:Show()
end
-- the cast so far and the interrupt's wait, on the mark's two bars (guarded by the caller: a named function, not
-- a new closure per cast)
function NP.KickBars(cast, duration, wait, channeling)
    local total = duration:GetTotalDuration()
    cast.kickNow:SetReverseFill(channeling and true or false)
    cast.kickWait:SetReverseFill(channeling and true or false)
    cast.kickNow:SetMinMaxValues(0, total)
    cast.kickWait:SetMinMaxValues(0, total)
    cast.kickNow:SetValue(duration:GetElapsedDuration())
    cast.kickWait:SetValue(wait:GetRemainingDuration())
end
-- (a channel drains from the right: its timeline runs the other way)
function NP.PlaceKickMark(cast, channeling)
    local nowFill, waitFill = cast.kickNow:GetStatusBarTexture(), cast.kickWait:GetStatusBarTexture()
    cast.kickWait:ClearAllPoints()
    cast.kickSpark:ClearAllPoints()
    if channeling then
        cast.kickWait:SetPoint("TOPRIGHT", nowFill, "TOPLEFT")
        cast.kickSpark:SetPoint("CENTER", waitFill, "LEFT")
    else
        cast.kickWait:SetPoint("TOPLEFT", nowFill, "TOPRIGHT")
        cast.kickSpark:SetPoint("CENTER", waitFill, "RIGHT")
    end
end

-- the cast bar: secret-safe as the unit frames' (the client times the bar; the uninterruptible grey
-- and the shield come from the flag through "from boolean" calls)
local function CastDetails(channel, ...)
    if select("#", ...) == 0 then return end   -- only the result count is always readable
    local name, text, texture = ...
    local notInterruptible, spellID, barID, guid
    if channel then
        notInterruptible, spellID = select(7, ...)
        barID = select(11, ...)
    else
        guid, notInterruptible, spellID, barID = select(7, ...)
    end
    return channel, name, text, texture, notInterruptible, spellID, barID, guid
end

-- Compare cast instances. Channels expose only the bar ID in the live query.
local function SameCast(barID, guid, liveBarID, liveGUID)
    if barID ~= nil then
        local id = Readable(liveBarID)
        if id ~= nil then return barID == id end
    end
    if guid then
        local id = Readable(liveGUID)
        if id then return guid == id end
    end
end

local function ReadCastTarget(unit, db)
    local name, color, readAim, aimedAtPlayer
    if db.castTarget and UnitSpellTargetName then
        local ok
        ok, name = pcall(UnitSpellTargetName, unit)
        if not ok then name = "" end
        local okClass, class = pcall(UnitSpellTargetClass, unit)
        if okClass then
            ok, color = pcall(C_ClassColor.GetClassColor, class)
            if not ok then color = nil end
        end
    end
    if db.castTargetedFlash and PlayerIsSpellTarget then
        readAim, aimedAtPlayer = pcall(PlayerIsSpellTarget, unit)
    end
    return name, color, readAim, aimedAtPlayer
end

local function PaintCastTarget(cast, unit, db, start)
    local name, color, readAim, aimedAtPlayer
    if start then
        name, color, readAim, aimedAtPlayer = start.targetName, start.targetColor, start.readAim, start.aimedAtPlayer
    else
        name, color, readAim, aimedAtPlayer = ReadCastTarget(unit, db)
    end
    if db.castTarget and UnitSpellTargetName then
        cast.target:SetText(name)
        if color then cast.target:SetTextColor(color:GetRGB()) else cast.target:SetTextColor(1, 1, 1) end
        cast.target:Show()
    else
        cast.target:Hide()
    end
    if db.castTargetedFlash and PlayerIsSpellTarget then
        if not (readAim and pcall(cast.targeted.SetAlphaFromBoolean, cast.targeted, aimedAtPlayer, 1, 0)) then
            cast.targeted:SetAlpha(0)
        end
        if not cast.targetedPulse:IsPlaying() then cast.targetedPulse:Play() end
    else
        cast.targeted:SetAlpha(0)
        cast.targetedPulse:Stop()
    end
end

function NP.UpdateCast(p, pending)
    local cast, unit, db = p.cast, p.unit, PDB(p)
    if not cast or NP.testing then return end   -- (Test on Plates draws its own casts)
    if not (unit and db.castbar) or p.nameOnly then cast:Hide() return end
    local channeling, name, text, texture, notInterruptible, spellID, castBarID, liveGUID = CastDetails(false, UnitCastingInfo(unit))
    if channeling == nil then
        channeling, name, text, texture, notInterruptible, spellID, castBarID = CastDetails(true, UnitChannelInfo(unit))
    end
    -- A follow-up STOP has no interrupter, and the client may already be casting
    -- something else. A live cast wins unless we can identify it as the interrupted one.
    if pending and pending.interrupt and (channeling == nil or
        SameCast(pending.barID, pending.interruptGUID, castBarID, liveGUID)) then
        if pending.start then
            -- A cast can start and get kicked before this plate is next painted.
            -- The client may already have cleared its icon and target.
            UF.EndCastFlash(cast)
            local icon = pending.texture
            if UF.CastIcon then icon = UF.CastIcon(icon, pending.spellID, false) end
            cast.Icon:SetTexture(icon)
            cast.castBarID, cast.castGUID, cast.isChannel = pending.startBarID, pending.guid, pending.channel
            PaintCastTarget(cast, unit, db, pending)
            cast:Show()
        end
        if cast:IsShown() and not cast.flashing then
            UF.FlashInterrupted(cast, pending.by)
            cast.kickClip:Hide()
            cast.shield:SetAlpha(0)
            cast.important:SetAlpha(0)
            return
        end
        if cast.flashing then return end
    end
    if channeling == nil then
        if pending and pending.start then UF.EndCastFlash(cast) end
        if not cast.flashing then cast:Hide() end
        return
    end
    UF.EndCastFlash(cast)
    local start = pending and pending.start and pending
    if start then
        local same = SameCast(start.startBarID, start.guid, castBarID, liveGUID)
        if start.channel ~= channeling or same == false
            or (same == nil and (start.ended or start.interrupt or start.startBarID ~= nil)) then
            start = nil
        end
    end
    if start then
        cast.castGUID = start.guid or liveGUID
    elseif not channeling then
        cast.castGUID = liveGUID
    elseif pending or not cast.isChannel then
        cast.castGUID = nil
    end
    cast.castBarID, cast.isChannel = castBarID, channeling
    local duration
    if channeling then duration = UnitChannelDuration(unit) else duration = UnitCastingDuration(unit) end
    if canaccessvalue(duration) and not duration then cast:Hide() return end
    local direction = channeling and Enum.StatusBarTimerDirection.RemainingTime or Enum.StatusBarTimerDirection.ElapsedTime
    cast:SetTimerDuration(duration, Enum.StatusBarInterpolation.Immediate, direction)
    if cast.TimerBinding then pcall(cast.TimerBinding.SetDuration, cast.TimerBinding, duration) end
    local label = text
    if canaccessvalue(text) and not text then
        label = name
        if canaccessvalue(name) and not name then label = "" end
    end
    cast.Text:SetText(label)
    if UF.CastIcon then texture = UF.CastIcon(texture, spellID, false) end
    cast.Icon:SetTexture(texture)
    local base = NP.Color(channeling and "channel" or "cast")
    -- Kick Ready: an enemy cast you could interrupt, while your interrupt is ready
    if db.kickReady and UF.KICK and NP.Kickable(p) and UF.KICK.IsReady() then base = NP.Color("kickReady") end
    if canaccessvalue(notInterruptible) then
        local color = notInterruptible and NP.Color("castNoInterrupt") or base
        cast:SetStatusBarColor(color[1], color[2], color[3])
        cast.shield:SetAlpha(notInterruptible and 1 or 0)
    else
        local nk = NP.Color("castNoInterrupt")
        cast.noKick = cast.noKick or CreateColor(1, 1, 1)
        cast.noKick:SetRGB(nk[1], nk[2], nk[3])
        cast.baseColor = cast.baseColor or CreateColor(1, 1, 1)
        cast.baseColor:SetRGB(base[1], base[2], base[3])
        cast:GetStatusBarTexture():SetVertexColorFromBoolean(notInterruptible, cast.noKick, cast.baseColor)
        if not pcall(cast.shield.SetAlphaFromBoolean, cast.shield, notInterruptible, 1, 0) then cast.shield:SetAlpha(0) end
    end
    NP.UpdateKickMark(p, db, duration, channeling, notInterruptible)
    -- Highlight Important Casts and casts at you: Blizzard's own flags, through the alpha
    local important = false
    if db.castImportant and C_Spell and C_Spell.IsSpellImportant then
        local ok, v = pcall(C_Spell.IsSpellImportant, spellID)
        if ok then important = v end
    end
    if not pcall(cast.important.SetAlphaFromBoolean, cast.important, important, 1, 0) then cast.important:SetAlpha(0) end
    PaintCastTarget(cast, unit, db, start)
    cast:Show()
end

--------------------------------------------------
-- 5b. PHASE 2: EXECUTE, MOB TYPES, QUESTS, TITLES, FADING
--------------------------------------------------
-- Execute Range: where it starts (0..1), or nil when it's off or your class has none on Auto. A
-- spell name only finds a spell you know (any rank).
function NP.ExecuteAt(db)
    local v = db.execute
    if not v or v == "off" then return nil end
    if v ~= "auto" then return (tonumber(v) or 0) / 100 end
    local _, class = UnitClass("player")
    local e = C.EXECUTE[class]
    local name = e and C_Spell.GetSpellName(e[1])
    local ok, info = false, nil
    if name then ok, info = pcall(C_Spell.GetSpellInfo, name) end
    if ok and info then return e[2] end
end

local execCurves = {}
local function ExecCurve(at)
    local curve = execCurves[at]
    if curve == nil then
        curve = false
        local ok, made = pcall(C_CurveUtil.CreateCurve)
        if ok and made then
            made:SetType(Enum.LuaCurveType.Step)
            made:AddPoint(0, 1)
            made:AddPoint(at, 0)
            curve = made
        end
        execCurves[at] = curve
    end
    return curve or nil
end

-- the tint shows below the threshold: the client turns the percent into its alpha
function NP.UpdateExecute(p)
    local at = p.execAt
    if not at then return end
    local curve = ExecCurve(at)
    if curve then p.execTint:SetAlpha(UnitHealthPercent(p.unit, false, curve)) end
end

-- Mob type colours (Boss, Elite, Caster, Trivial; each its own switch), in instances only unless set
-- otherwise. A caster is an NPC with mana: how much is hidden in dungeons, whether it has any is not
-- (UnitHasPowerType).
function NP.MobRGB(unit, db)
    if not (db.colorBoss or db.colorElite or db.colorCaster or db.colorTrivial) then return nil end
    if db.mobTypesWhere ~= "everywhere" then
        local inside, kind = IsInInstance()
        if not inside or (kind ~= "party" and kind ~= "raid") then return nil end
    end
    if Readable(UnitIsPlayer(unit)) then return nil end
    local classification = Readable(UnitClassification(unit))
    local level = Readable(UnitLevel(unit))
    local c
    if db.colorBoss and (classification == "worldboss" or level == -1) then c = NP.Color("boss")
    elseif db.colorElite and (classification == "elite" or classification == "rareelite") then c = NP.Color("elite")
    elseif db.colorTrivial and (classification == "trivial" or classification == "minus") then c = NP.Color("trivial")
    elseif db.colorCaster then
        if Readable(UnitPowerType(unit)) == 0 then
            local max = Readable(UnitPowerMax(unit, 0))
            local mana = type(max) == "number" and max > 0
            if max == nil and UnitHasPowerType then mana = Readable(UnitHasPowerType(unit, 0)) end
            if mana then c = NP.Color("caster") end
        end
    end
    if c then return c[1], c[2], c[3] end
end

-- Quest Marks: the "!" on units your quests need, with what's left of the first objective not done
-- ("3/8", "40%"), read from the unit's tooltip. Open world only (inside, quest data is hidden).
-- Returns the text ("" with no number), nil for no quest, or false when it can't be read now.
function NP.QuestProgress(unit)
    local related = C_QuestLog.UnitIsRelatedToActiveQuest and C_QuestLog.UnitIsRelatedToActiveQuest(unit)
    if not canaccessvalue(related) then return false end
    -- the game answers "no" for mobs that only drop a quest item (Hillsbrad's turtles for
    -- Turtle Meat), though their tooltip lists the quest and its count. So the tooltip is read for every
    -- NPC too, and marks only an open objective of yours
    if not related then
        local text, kind = NP.QuestLines(unit, true)
        if text == nil then return NP.QuestieMark(unit) end
        return text, kind
    end
    if IsInInstance() then return "" end
    return NP.QuestLines(unit, false)
end
-- Questie loaded (its own nameplate icons off): the marks the game's data lacks. On Forever the game often lists
-- nothing for a mob that only drops a quest item, while Questie's database knows it. Its public API
-- (Questie.API, stable): an icon for an open objective of yours, nil for none. Mark only, no count; its icon
-- gives the Objective Icon's kind. Open world only, NPCs only.
function NP.QuestieMark(unit)
    local q = _G.Questie
    local api = type(q) == "table" and q.API
    if not (type(api) == "table" and api.isReady and type(api.GetQuestObjectiveIconForUnit) == "function") then return nil end
    if IsInInstance() then return nil end
    local guid = UnitGUID(unit)
    if not (canaccessvalue(guid) and type(guid) == "string") then return nil end
    local what = guid:match("^(%a+)%-")
    if what ~= "Creature" and what ~= "Vehicle" then return nil end
    local ok, icon = pcall(api.GetQuestObjectiveIconForUnit, guid)
    if not (ok and icon) or NP.QuestieDone(guid) then return nil end
    local path = type(icon) == "string" and icon:lower() or ""
    return "", (path:find("slay", 1, true) and "monster") or (path:find("loot", 1, true) and "item") or nil
end
-- Questie's extra objectives (an item a quest needs on the way, like The Angry Scytheclaws' feathers) are never marked
-- done, so its icon stays on after the quest is complete. True when every open objective it lists for this
-- NPC belongs to a complete quest; its list can't be read: false, its icon counts
function NP.QuestieDone(guid)
    local loader, npc = _G.QuestieLoader, guid:match("%-(%d+)%-%x+$")
    if not (npc and type(loader) == "table" and loader.ImportModule and C_QuestLog.IsComplete) then return false end
    local ok, tips = pcall(loader.ImportModule, loader, "QuestieTooltips")
    local list = ok and type(tips) == "table" and type(tips.lookupByKey) == "table" and tips.lookupByKey["m_" .. npc]
    if type(list) ~= "table" then return false end
    local done = false
    for _, tip in pairs(list) do
        local objective = type(tip) == "table" and tip.objective
        if type(objective) == "table" and not objective.Completed and type(tip.questId) == "number" then
            local complete = C_QuestLog.IsComplete(tip.questId)
            if not canaccessvalue(complete) or not complete then return false end
            done = true
        end
    end
    return done
end
-- Questie's quest updates (a kill or loot it counted) read the marks again, as the game's quest events do: one
-- pass a second at most. Hooked once, when Questie is there
function NP.HookQuestie()
    local q = _G.Questie
    local api = type(q) == "table" and q.API
    if NP.questieHooked or not (type(api) == "table" and type(api.RegisterForQuestUpdates) == "function") then return end
    NP.questieHooked = true
    pcall(api.RegisterForQuestUpdates, NP.QuestieUpdated)
    if type(api.RegisterOnReady) == "function" then pcall(api.RegisterOnReady, NP.QuestieUpdated) end
end
-- The unit's tooltip quest lines: what is left of the first open objective of yours, nil when all are done.
-- strict (the game said the unit isn't related): only an open objective counts, never a bare quest; players,
-- instances and an empty quest log are skipped.
-- An NPC kind with no open objective of yours is remembered (by its NPC ID) until your own quest
-- log changes (a quest taken, dropped or handed in), so the tooltip isn't read again for every such plate on each
-- quest update. Plates that are quest mobs are always read afresh: their count moves.
-- Remembered for QUEST_NONE_TIME only, and never with an empty quest log: at login the log and the item names in
-- the tooltips come after the first plates, and an accepted quest can reach the tooltip after its event.
NP.questNone = {}
NP.QUEST_NONE_TIME = 15
function NP.NpcKey(unit)
    local guid = UnitGUID(unit)
    if not (canaccessvalue(guid) and type(guid) == "string") then return nil end
    return guid:match("^%a+%-%d+%-%d+%-%d+%-%d+%-(%d+)")
end
function NP.QuestLines(unit, strict)
    local key = strict and NP.NpcKey(unit)
    local till = key and NP.questNone[key]
    if till and GetTime() < till then return nil end
    local result, kind = NP.ReadQuestLines(unit, strict)
    if key then
        local none = result == nil and NP.QuestCount() ~= 0
        NP.questNone[key] = none and GetTime() + NP.QUEST_NONE_TIME or nil
    end
    return result, kind
end
-- the quests in your log (nil when it can't be read)
function NP.QuestCount()
    local count = C_QuestLog.GetNumQuestLogEntries and select(2, C_QuestLog.GetNumQuestLogEntries())
    if canaccessvalue(count) then return count end
end
function NP.ReadQuestLines(unit, strict)
    if strict then
        if IsInInstance() then return nil end
        local isPlayer = UnitIsPlayer(unit)
        if not canaccessvalue(isPlayer) or isPlayer then return nil end
        if NP.QuestCount() == 0 then return nil end
    end
    local tips = C_TooltipInfo
    local ok, data = false, nil
    if tips and tips.GetUnit then ok, data = pcall(tips.GetUnit, unit) end
    if not (ok and data and data.lines) then return (not strict) and "" or nil end
    local T = Enum.TooltipDataLineType
    local me = UnitName("player")
    local mine, objectives, title = false, 0, nil
    for i = 2, #data.lines do
        local line = data.lines[i]
        local text = line.leftText
        if not canaccessvalue(text) then return false end
        if type(text) == "string" then
            if line.type == T.QuestTitle then
                mine, title = true, text
            elseif line.type == T.QuestPlayer then
                -- (in a group: whose lines follow, by GUID; the name alone can be shown in full)
                local guid = line.guid
                if canaccessvalue(guid) and type(guid) == "string" then mine = guid == UnitGUID("player") else mine = text == me end
            elseif line.type == T.QuestObjective and mine then
                objectives = objectives + 1
                local cur, goal = text:match("(%d+)%s*/%s*(%d+)")
                if cur and tonumber(cur) < tonumber(goal) then return cur .. "/" .. goal, NP.ObjectiveKind(title, text) end
                local pct = not cur and text:match("(%d+)%%")
                if pct and tonumber(pct) < 100 then return pct .. "%", NP.ObjectiveKind(title, text) end
            end
        end
    end
    -- objectives listed and all done: nothing left to do on this unit
    if objectives > 0 or strict then return nil end
    return ""
end

-- OBJECTIVE ICON (Quest Marks > Objective Icon): what an open objective asks of the unit, from your
-- quest log (no word lists, so every language works): the tooltip's quest
-- title finds the quest, its objective with the same text gives the type ("monster", "item", ...).
-- Quest IDs by title are kept until your quest log changes (NP.questIDs, wiped with NP.questNone).
NP.questIDs = nil
function NP.QuestIDByTitle(title)
    if not NP.questIDs then
        NP.questIDs = {}
        local n = C_QuestLog.GetNumQuestLogEntries and C_QuestLog.GetNumQuestLogEntries() or 0
        for i = 1, (canaccessvalue(n) and type(n) == "number") and n or 0 do
            local info = C_QuestLog.GetInfo and C_QuestLog.GetInfo(i)
            if type(info) == "table" and not info.isHeader and type(info.title) == "string" and info.questID then
                NP.questIDs[info.title] = info.questID
            end
        end
    end
    return NP.questIDs[title]
end
function NP.ObjectiveKind(title, text)
    local id = title and C_QuestLog.GetQuestObjectives and NP.QuestIDByTitle(title)
    if not id then return nil end
    local ok, list = pcall(C_QuestLog.GetQuestObjectives, id)
    if not (ok and type(list) == "table") then return nil end
    -- the same line, or the same objective with another count ("Vermin slain: 3/10")
    local name = text:match("^(.-):")
    for _, o in ipairs(list) do
        if type(o) == "table" and type(o.text) == "string" then
            if o.text == text or (name and o.text:match("^(.-):") == name) then return o.type end
        end
    end
    return nil
end
-- the art: a sword for a unit to kill, a bag for an item it drops, the quest mark for the rest
C.OBJECTIVE_ART = { monster = "Crosshair_Attack_96", item = "Crosshair_lootall_96" }
function NP.SetQuestArt(p, kind)
    local tdb = PDB(p)
    -- (no Objective Icon on Friendly NPC: never a kill or loot target)
    local atlas = tdb.questStyle == "objective" and p.kind ~= "friendlyNpc" and C.OBJECTIVE_ART[kind] or nil
    if p.questArt == (atlas or "mark") then return false end
    p.questArt = atlas or "mark"
    local h = p.questSize or 12
    if atlas then
        p.quest:SetAtlas(atlas)
        p.quest:SetSize(h, h)
    else
        p.quest:SetTexture(C.QUEST_FILE, nil, nil, "TRILINEAR")
        p.quest:SetSize(h * C.QUEST_WIDTH, h)
    end
    return true
end

-- Objective Icon (nameplates.questMarks) and Objective Progress
-- (nameplates.questProgress; never set, it follows the icon)
-- Objective Icon and Progress, per type: the icon needs the shared quest switch
-- and the type's own Objective Icon; Progress never set follows the icon.
-- With no plate: whether any type shows them (the module's quest events).
local function TypeQuest(tdb, master)
    local icon = master and tdb.questIcon ~= false
    local progress = tdb.questProgress
    if progress == nil then progress = icon end
    return icon and true or false, progress and true or false
end
-- Questie draws its own quest icons on nameplates. Read each time: its option applies live
function NP.QuestieHasIcons()
    local questie = _G.Questie
    local db = type(questie) == "table" and questie.db
    local profile = type(db) == "table" and db.profile
    return type(profile) == "table" and profile.nameplateEnabled == true
end
-- Questie hangs its icon on the game's plate, which stays one size while ours grows and shrinks around
-- your target, so the icon sat elsewhere on your target's plate, over the level box. Its left
-- point goes on the leftmost of our parts instead (the bar, the level box, a marker beside them); its settings,
-- size and parent stay Questie's. The same point goes back when the unit's plate does (Questie's own
-- SetPoint replaces it on reuse anyway).
function NP.FixQuestie(p)
    local plate = p.gamePlate
    if not (plate and NP.QuestieHasIcons()) then return end
    local profile = _G.Questie.db.profile
    local x, y = tonumber(profile.nameplateX), tonumber(profile.nameplateY)
    if not (x and y) then return end
    local outer = (not p.nameOnly and p.questSide == "right" and p.raid and p.raid:IsShown() and p.raid)
        or p.leftOf or p.root
    for _, child in ipairs({ plate:GetChildren() }) do
        if not child:IsForbidden() and child.Icon and child.lastIcon then
            p.questie = child
            child:SetPoint("LEFT", outer, "LEFT", x, y)
        end
    end
end
function NP.ReturnQuestie(p)
    local child, plate = p.questie, p.gamePlate
    p.questie = nil
    if not (child and plate and child:GetParent() == plate and NP.QuestieHasIcons()) then return end
    local profile = _G.Questie.db.profile
    child:SetPoint("LEFT", plate, "LEFT", tonumber(profile.nameplateX) or 0, tonumber(profile.nameplateY) or 0)
end
function NP.QuestParts(p, preview)
    local shared = SharedSettings(preview or (p and p.sample))
    local master = (shared and shared.questMarks) and true or false
    if NP.QuestieHasIcons() then return false, false end
    if p then
        if C.NO_QUEST[p.kind] then return false, false end
        return TypeQuest(PDB(p), master)
    end
    local anyIcon, anyProgress = false, false
    for _, kind in ipairs(C.KINDS) do
        local i, pr = false, false
        if not C.NO_QUEST[kind] then i, pr = TypeQuest(NP.TypeDB(kind, true, preview), master) end
        anyIcon, anyProgress = anyIcon or i, anyProgress or pr
    end
    return anyIcon, anyProgress
end
-- SHOW PLATES IN COMBAT (Plate > Name Only Mode): the unit types picked there leave
-- Name Only Mode while you are in a fight and show their whole plate (nameplates.combatPlates, a list
-- of types, "none" first). Entering and leaving combat lays the plates out again (NP.Relayout).
function NP.CombatList(preview)
    local cache = SettingsFor(preview)
    if cache then return cache.combatTypes end
    local db = DB()
    return CombatTypes(db and db.combatPlates)
end
function NP.CombatFull(kind, preview)
    return state.combat and kind ~= nil and NP.CombatList(preview)[kind] or false
end
-- SHOW WHOLE PLATE > WHEN IT FIGHTS: the types picked (nameplates.fightingPlates) leave Name Only
-- Mode while the unit itself is in a fight, with you or anyone. A unit's combat state is never secret;
-- UNIT_FLAGS (its combat flag) lays that plate out again. Samples stay Name Only.
function NP.FightList(preview)
    local cache = SettingsFor(preview)
    if cache then return cache.fightTypes end
    local db = DB()
    return CombatTypes(db and db.fightingPlates)
end
function NP.FightFull(kind, p)
    if kind == nil or p.sample or not NP.FightList()[kind] then return false end
    local unit = p.claimUnit or p.unit
    if not unit then return false end
    local fighting = UnitAffectingCombat(unit)
    return canaccessvalue(fighting) and fighting == true
end
-- SHOW WHOLE PLATE > OUTSIDE CITIES (off): the types picked (nameplates.outsidePlates) leave
-- Name Only Mode while you are not resting, so a city (or an inn: IsResting)
-- keeps names only. PLAYER_UPDATE_RESTING lays the plates out again. Samples stay Name Only.
function NP.OutsideList(preview)
    local cache = SettingsFor(preview)
    if cache then return cache.outsideTypes end
    local db = DB()
    return CombatTypes(db and db.outsidePlates)
end
function NP.OutsideFull(kind, p)
    if kind == nil or p.sample or not NP.OutsideList()[kind] then return false end
    return not state.resting
end
function NP.UpdateResting()
    local resting = (IsResting and IsResting()) and true or false
    if state.resting == resting then return end
    state.resting = resting
    if next(NP.OutsideList()) then NP.Relayout() end
end
-- SHOW TARGET'S PLATE (per type, off): a Name Only type shows its whole plate while it is your target, in
-- a fight and out of it. A new target lays out the two plates it changes (NP.Relayout).
function NP.TargetFull(kind, preview)
    return kind ~= nil and NP.TypeDB(kind, true, preview).nameOnlyTarget == true
end
function NP.AnyTargetFull()
    for _, kind in ipairs(C.KINDS) do if NP.TargetFull(kind) then return true end end
    return false
end
function NP.IsTarget(unit)
    local plate = unit and C_NamePlate.GetNamePlateForUnit("target")
    return plate ~= nil and plate == C_NamePlate.GetNamePlateForUnit(unit)
end
-- the whole plate for a Name Only type now; p: the plate (its unit, or the one it's being claimed for)
function NP.ShowsFull(kind, p)
    if NP.CombatFull(kind, p.sample) then return true end
    if NP.FightFull(kind, p) then return true end
    if NP.OutsideFull(kind, p) then return true end
    if not NP.TargetFull(kind, p.sample) then return false end
    if p.sample then return p.sampleTarget or false end
    return NP.IsTarget(p.claimUnit or p.unit)
end
-- A fight began or ended (or a target change, When It Fights, Outside Cities): only the plates on screen whose look
-- changes (Name Only <-> the whole plate) are laid out again, where they stand: no letting go and claiming again
-- (Blizzard's frame, events, auras and scale all stay). Your target's plate and a few more at once, the rest a few a
-- frame, so a pull doesn't lay out every plate in one frame. No settings or game options touched: fine in a fight.
-- Spare plates are laid out when claimed (NP.Claim checks layFull).
C.LAYOUTS_PER_FRAME = 4
NP.toLayOut = {}
function NP.Relayout()
    if not NP.ready then return end
    for _, p in pairs(byPlate) do
        if p.layFull ~= NP.ShowsFull(p.layKind, p) then NP.toLayOut[p] = true end
    end
    if next(NP.toLayOut) then NP.LayOutSome() end
end
function NP.QueueLayOut(p)
    NP.toLayOut[p] = true
    if not NP.layOutWaiting then
        NP.layOutWaiting = true
        C_Timer.After(0, NP.LayOutSome)
    end
end
function NP.LayOutSome()
    NP.layOutWaiting = false
    local list, done = NP.toLayOut, 0
    local targetPlate = C_NamePlate.GetNamePlateForUnit("target")
    local target = targetPlate and byPlate[targetPlate]
    if target and list[target] then
        list[target] = nil
        NP.LayOutHeld(target)
        done = 1
    end
    for p in pairs(list) do
        if done >= C.LAYOUTS_PER_FRAME then break end
        list[p] = nil   -- (an existing key cleared while pairs() walks: allowed)
        NP.LayOutHeld(p)
        done = done + 1
    end
    if next(list) and not NP.layOutWaiting then
        NP.layOutWaiting = true
        C_Timer.After(0, NP.LayOutSome)
    end
end
-- NAME ONLY <-> WHOLE PLATE IN PLACE: a fight start or end, When It Fights and Show Target's Plate switched
-- every changed plate with a park, a whole layout and a move back (2.7 ms each; a raid pull did 39 friendly
-- players). The sizes, art and fonts don't change with it: only the parts the look shows (NP.LayoutLook and the
-- parts Name Only hid) are set again, where the plate stands. Only for a plate laid out whole for its type since
-- the settings last changed, with Threat Percentage's box measured then (nothing is measured on a game plate).
function NP.CanSwitch(p)
    local db = PDB(p)
    if not (db and p.laid and not p.sample and p.boxH and p.layKind == db.kind and p.layGen == state.lookGen) then
        return false
    end
    if db.threatPercent and db.threatPercent ~= "off" and p.threatTextGen ~= state.lookGen then return false end
    return true
end
function NP.SwitchLook(p)
    local db = PDB(p)
    if not db then return end
    p.warmPending = nil
    if NP.WantsAuraRows(p, db) then NP.EnsureAuras(p) end
    p.barDirty, p.borderDirty = true, true
    p.targetShown, p.softShown, p.interactShown = nil, nil, nil
    local w = db.width
    -- (what Name Only hid: the box's background, the border, the level box or disc, the class icon, the texts)
    NP.Background(p.box, p.bgInset or 0, p.bgCut or p.bgInset or 0, (db.bgOpacity or 40) / 100)
    p.border:SetShown(p.edgeFile ~= nil)
    NP.LayoutLevel(p, db, p.boxH)
    NP.LayoutClassIcon(p, db, p.boxH)
    NP.LayoutText(p, db, w)
    p.inPlace = true
    local ok, err = pcall(NP.LayoutLook, p, db, w)
    p.inPlace = nil
    if not ok then error(err, 0) end
    stats.switched = (stats.switched or 0) + 1
end
-- one held plate, laid out again on its game plate (as NP.Claim does: measured while parked, then put back)
function NP.LayOutHeld(p)
    local plate, unit = p.gamePlate, p.unit
    -- (let go meanwhile, or its look turned back before its turn)
    if not (plate and unit) or byPlate[plate] ~= p or plate:IsForbidden() then return end
    if p.layFull == NP.ShowsFull(p.layKind, p) then return end
    local inPlace = NP.CanSwitch(p)
    if inPlace then
        local ok, err = pcall(NP.SwitchLook, p)
        if not ok then ns.LogError("Nameplates Layout", err) end
        -- (its bar's first time with the liquid: NP.Sab.Prepare moves the plate to measure it, so parked and back below)
        if NP.Sab and not p.sabMade then
            local okS, waits = pcall(NP.Sab.Waits, p, unit)
            inPlace = okS and not waits
        end
    end
    if not inPlace then
        NP.Park(p)
        local ok, err = pcall(NP.Layout, p)
        if not ok then ns.LogError("Nameplates Layout", err) end
        if NP.Sab then pcall(NP.Sab.Prepare, p, unit) end
        p.holder:SetParent(plate)
        p.holder:ClearAllPoints()
        p.holder:SetAllPoints(plate)
        p.root:ClearAllPoints()
        p.root:SetPoint("CENTER", plate, "CENTER", 0, 0)
    end
    -- (a dead mob's plate stays hidden: NP.UpdateDead acts only on a change)
    p.root:SetShown(not (p.hiddenPlate or p.unitHidden or p.deadHidden))
    NP.LiftPlate(p)
    local okU, errU = pcall(NP.UpdateAll, p)
    if not okU then ns.LogError("Nameplates Layout", errU) end
    NP.ComboIfTarget(plate)
    -- (laid out while parked, DoesItDie's bar was hidden: shown again with the plate)
    pcall(NP.DieProxy, plate, p)
end

-- Combo Points per type: asked before the points go on your target's plate (NameplateExtras.lua)
function NP.ComboAllowed(unit)
    if not NP.ready or NP.standDown then return true end
    local want, kind = NP.WantsPlate(unit)
    if not want or not kind then return true end
    local tdb = NP.TypeDB(kind, true)
    -- a Name Only plate has no bar to hang them from (unless Show Plates in Combat gives it one)
    if tdb.plate == "name" and not NP.ShowsFull(kind, { unit = unit }) then return false end
    return tdb.combo ~= false
end
function NP.QuestOn(preview)
    local icon, progress = NP.QuestParts(nil, preview)
    return icon or progress
end

function NP.UpdateQuest(p)
    local icon, showProgress = NP.QuestParts(p)
    local progress, kind
    if icon or showProgress then
        progress, kind = NP.QuestProgress(p.unit)
        if progress == false then return end   -- unreadable now: kept as it was
        p.questText:SetText(progress or "")
    end
    local artChanged = icon and NP.SetQuestArt(p, kind) or false
    local showIcon = icon and progress ~= nil or false
    local showText = showProgress and progress ~= nil and progress ~= "" or false
    local iconChanged = p.quest:IsShown() ~= showIcon
    local textChanged = p.questText:IsShown() ~= showText
    if iconChanged then p.quest:SetShown(showIcon) end
    if textChanged then p.questText:SetShown(showText) end
    if iconChanged or textChanged or (artChanged and showIcon) or (paint.plate == p and paint.PlaceSides)
        or p.questSidesStale then
        p.questSidesStale = nil
        RequestSideLayout(p, showIcon, showText)
    end
end

-- Follow Name: the level, coloured, to go beside the name (nil when unreadable)
function NP.LevelTag(unit)
    local level = ns.UnitShownLevel(unit)
    if not canaccessvalue(level) or type(level) ~= "number" then return nil end
    local classification = Readable(UnitClassification(unit))
    if level < 0 or classification == "worldboss" then return ns.HIGH_LEVEL_SKULL end
    local c = ns.UnitLevelColor(unit, level) or { r = 1, g = 0.82, b = 0 }
    return ("|cff%02x%02x%02x%d|r"):format(c.r * 255 + 0.5, c.g * 255 + 0.5, c.b * 255 + 0.5, level)
end
-- a name with Follow Name's level: in front, or after it on the Right (p.levelAfter)
function NP.SetNameWithLevel(fs, p, unit, name)
    local tag = p.levelFollow and NP.LevelTag(unit)
    if not tag then fs:SetText(name)
    elseif p.levelAfter then fs:SetFormattedText("%s %s", name, tag)
    else fs:SetFormattedText("%s %s", tag, name) end
end

-- Non-Target Opacity: with a target, other plates dim; your target and casting units stay full
function NP.UpdateFade(p, targetState)
    local db = PDB(p)
    if not (db and p.unit) then return end
    -- Targeting: your target's opacity, the others' while you have one, or every plate's with no
    -- target; the plate under the mouse and a casting one stay clear
    local alpha
    if p.targetShown then alpha = db.targetAlpha or 1
    elseif p.softShown and (tonumber(db.softTargetAlpha) or -1) >= 0 then alpha = db.softTargetAlpha   -- (-1: Off)
    else alpha = OtherPlateValue(targetState, db.nonTargetAlpha, db.noTargetAlpha) end
    if alpha < 1 and not p.targetShown and (state.mouseover == p or (p.cast and p.cast:IsShown())) then alpha = 1 end
    -- (written only when it changes: nothing else sets the root's opacity)
    if p.fadeAlpha ~= alpha then
        p.fadeAlpha = alpha
        p.root:SetAlpha(alpha)
    end
end

-- Out of Range Opacity: your class's spells by name (any rank); in range if any one is. A secret
-- answer goes to the holder's alpha unread.
-- the alpha is written only when it changes (p.rangeAlphaNow; nil after a claim
-- or a secret answer), friendly plates are never checked (the list is attack spells)
function NP.SetRangeAlpha(p, a)
    if p.rangeAlphaNow == a then return end
    p.rangeAlphaNow = a
    p.holder:SetAlpha(a)
end
function NP.UpdateRange(p)
    local db = PDB(p)
    local alpha = db and db.rangeAlpha or 1
    if alpha >= 1 or not p.unit or C.FRIENDLY[p.kind] then NP.SetRangeAlpha(p, 1) return end
    local _, class = UnitClass("player")
    local list = C.RANGE[class]
    if class == "DRUID" and C.MELEE_FORMS[GetShapeshiftFormID and GetShapeshiftFormID() or 0] then list = C.RANGE.DRUID_MELEE end
    if not list then NP.SetRangeAlpha(p, 1) return end
    local out, hasSecret, secret = false, false, nil
    for _, id in ipairs(list) do
        -- (spell names by ID never change: looked up once)
        local name = C.RANGE_NAMES[id]
        if not name then
            name = C_Spell.GetSpellName(id)
            C.RANGE_NAMES[id] = name
        end
        local ok, r = false, nil
        if name then ok, r = pcall(C_Spell.IsSpellInRange, name, p.unit) end
        if ok then
            if not canaccessvalue(r) then
                if not hasSecret then hasSecret, secret = true, r end
            elseif r == true then
                NP.SetRangeAlpha(p, 1)
                return
            elseif r == false then
                out = true
            end
        end
    end
    -- a hunter up close, between Wing Clip and the shots' reach: measured with items, as the unit frames do
    -- (ns.HunterClose, not Wing Clip's range: "no answer" from Wing Clip would count as close too, and
    -- below level 12, with no Wing Clip, plates would never fade)
    if out and class == "HUNTER" and ns.HunterClose(p.unit) then out = false end
    if hasSecret and pcall(p.holder.SetAlphaFromBoolean, p.holder, secret, 1, alpha) then p.rangeAlphaNow = nil return end
    NP.SetRangeAlpha(p, out and alpha or 1)
end

-- claim: a plate just given its unit (NP.Claim). Its title and quest mark read the unit's tooltip, the dearest part
-- of a plate showing up: they come with the plate queue a frame later, and hide
-- until then so nothing of the last unit shows. A crowd of plates arriving at once spreads that work.
function NP.UpdateAll(p, claim)
    if not p.unit then return end
    NP.UpdateHealth(p, false)
    NP.UpdateHeals(p)
    if not p.healthTint then NP.UpdateColor(p) end
    NP.UpdateName(p)
    if claim then
        if p.npcTitle then p.npcTitle:Hide() end
        if p.guildName then p.guildName:Hide() end
    else
        NP.UpdateTitle(p)
    end
    NP.UpdateLevel(p)
    NP.UpdateRaid(p)
    NP.UpdateTarget(p, C_NamePlate.GetNamePlateForUnit("target"))
    NP.UpdateCast(p)
    if claim then
        if p.quest:IsShown() or p.questText:IsShown() then
            p.quest:Hide()
            p.questText:Hide()
            p.questSidesStale = true   -- (NP.UpdateQuest places the sides again, quest or none)
        end
        NP.QueuePlate(p, bor(D.NAME, D.QUEST))
    else
        NP.UpdateQuest(p)
    end
    NP.UpdateFade(p)
    NP.UpdateRange(p)
end

--------------------------------------------------
-- 6. EVENTS PER PLATE
--------------------------------------------------
local UNIT_EVENTS = {
    "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_ABSORB_AMOUNT_CHANGED",
    "UNIT_HEAL_PREDICTION", "UNIT_NAME_UPDATE", "UNIT_FACTION", "UNIT_THREAT_LIST_UPDATE", "UNIT_LEVEL",
    "UNIT_CLASSIFICATION_CHANGED", "UNIT_FLAGS",
}
local CAST_EVENTS = (K and K.CAST_EVENTS) or {}
-- the same events as a set: every routed unit event asks it (no top-level locals: C.CastSet)
function C.CastSet(list)
    local set = {}
    for _, event in ipairs(list) do set[event] = true end
    return set
end
C.IS_CAST = C.CastSet(CAST_EVENTS)

-- Only public flags enter the mask. Health, absorbs and cast data stay in the client-facing helpers.
local queue = { plates = {}, processing = {}, world = 0, driver = CreateFrame("Frame") }
NP.updateQueue = queue
queue.driver:Hide()
local function WakeQueue()
    if queue.scheduled then return end
    queue.scheduled = true
    queue.driver:Show()
end
function NP.QueuePlate(p, mask)
    if not p.unit then return end
    queue.plates[p] = bor(queue.plates[p] or 0, mask)
    WakeQueue()
end
local function QueueWorld(mask)
    queue.world = bor(queue.world, mask)
    WakeQueue()
end
-- A plate's unit, or you, changed sides (a duel, a PvP flag): claimed again as the new type, or back to Blizzard
function NP.CheckSide(p)
    if not p.unit then return end
    local want, kind = NP.WantsPlate(p.unit)
    if not want or kind ~= p.kind then
        local unit = p.unit
        NP.ReleasePlate(p)
        if want then NP.Claim(unit) end
        return
    end
    NP.DispelSide(p)
    NP.QueuePlate(p, bor(D.COLOR, D.LEVEL))
end
-- yours: every plate hears it, so one pass a frame later
function NP.CheckSides()
    if NP.sidesQueued then return end
    NP.sidesQueued = true
    C_Timer.After(0, function()
        NP.sidesQueued = nil
        local held = {}
        for _, p in pairs(NP.HeldPlates()) do held[#held + 1] = p end
        for _, p in ipairs(held) do ns.SafeCall("Nameplates Side", NP.CheckSide, p) end
    end)
end
local function OnUnitEvent(self, event, unit)
    local p = self.plate
    if not p.unit then return end
    if event == "UNIT_HEALTH" then
        NP.QueuePlate(p, D.HEALTH)
    elseif event == "UNIT_MAXHEALTH" then
        NP.QueuePlate(p, D.MAXHEALTH)
    elseif event == "UNIT_ABSORB_AMOUNT_CHANGED" then
        NP.QueuePlate(p, D.ABSORB)
    elseif event == "UNIT_HEAL_PREDICTION" then
        NP.QueuePlate(p, D.HEALS)
    elseif event == "UNIT_HEAL_ABSORB_AMOUNT_CHANGED" then
        NP.QueuePlate(p, bor(D.HEALS, D.ABSORB))
    elseif event == "UNIT_FACTION" then
        if unit == "player" then NP.CheckSides() else NP.CheckSide(p) end
    elseif event == "UNIT_THREAT_LIST_UPDATE" or event == "UNIT_FLAGS" then
        -- (UNIT_FLAGS comes for every combat flag of every mob: nothing to do while the flags read here are
        -- the same as last time, NP.FlagsSame)
        if event == "UNIT_FLAGS" and NP.FlagsSame(p) then return end
        -- Name Only While Unattackable: it became attackable (or stopped being): laid out again
        if event == "UNIT_FLAGS" and not NP.testKind and NP.Peaceful(p.unit, p.kind) ~= (p.layKind == "peaceful") then
            local unit = p.unit
            NP.ReleasePlate(p)
            NP.Claim(unit)
            return
        end
        -- When It Fights: the unit began or stopped fighting
        if p.layKind and NP.FightList()[p.layKind] and p.layFull ~= NP.ShowsFull(p.layKind, p) then
            NP.QueueLayOut(p)   -- (laid out again where it stands, next frame: a pull sends many)
            return
        end
        if event == "UNIT_FLAGS" and C.FRIENDLY[p.kind] then NP.DispelSide(p) end
        -- a pull sends many of these per mob in one frame: one repaint per frame (a threat change only: the
        -- plate's own colour kept, NP.UpdateColor)
        NP.QueuePlate(p, event == "UNIT_FLAGS" and D.COLOR or D.THREAT)
    elseif event == "UNIT_NAME_UPDATE" then
        NP.QueuePlate(p, bor(D.NAME, D.COLOR))
    elseif event == "UNIT_LEVEL" or event == "UNIT_CLASSIFICATION_CHANGED" then
        NP.QueuePlate(p, bor(D.LEVEL, D.COLOR))   -- (the mob type colours read both: NP.MobRGB)
    end
end

function NP.ResetPendingCast(p)
    p.pendingCast = nil
    if p.cast then p.cast.castBarID, p.cast.castGUID, p.cast.isChannel = nil, nil, nil end
end

function NP.FlushCast(p)
    local pending = p.pendingCast
    p.pendingCast = nil
    NP.UpdateCast(p, pending)
end

local function OnCastEvent(self, event, unit, castGUID, spellID, by, barID)
    local p = self.plate
    if not p.unit then return end
    if not C.IS_CAST[event] then
        OnUnitEvent(self, event, unit)
        return
    end
    local db = PDB(p)
    if not p.cast or not db.castbar or NP.testing or p.nameOnly then return end
    local pending = p.pendingCast
    local captureTarget
    if event == "UNIT_SPELLCAST_START" or event == "UNIT_SPELLCAST_CHANNEL_START" then
        pending = { start = true, channel = event == "UNIT_SPELLCAST_CHANNEL_START", spellID = spellID, guid = Readable(castGUID) }
        p.pendingCast = pending   -- a new cast replaces an older interrupt, even on the same unit
        if pending.channel then
            local _, _, icon, _, _, _, _, _, _, _, id = UnitChannelInfo(p.unit)
            pending.texture, pending.startBarID = icon, Readable(id)
        else
            local _, _, icon, _, _, _, guid, _, _, id = UnitCastingInfo(p.unit)
            pending.texture, pending.startBarID = icon, Readable(id)
            if not pending.guid and not pending.startBarID then pending.guid = Readable(guid) end
        end
        -- START carries the bar ID in the fourth event argument.
        if not pending.startBarID then pending.startBarID = Readable(by) end
        captureTarget = true
    elseif event == "UNIT_SPELLCAST_INTERRUPTED" or
        (event == "UNIT_SPELLCAST_CHANNEL_STOP" and not (canaccessvalue(by) and by == nil)) then
        local currentID, currentGUID, isChannel
        if pending and pending.start then
            currentID, currentGUID, isChannel = pending.startBarID, pending.guid, pending.channel
        else
            currentID, currentGUID, isChannel = Readable(p.cast.castBarID), Readable(p.cast.castGUID), p.cast.isChannel
        end
        local guid, id = Readable(castGUID), Readable(barID)
        if (event == "UNIT_SPELLCAST_INTERRUPTED" or isChannel)
            and (not guid or not currentGUID or guid == currentGUID)
            and (not id or not currentID or id == currentID) then
            pending = pending or {}
            if not pending.interrupt or not (canaccessvalue(by) and by == nil) then pending.by = by end
            -- An unreadable event ID cannot identify the live cast by itself.
            -- Its START's bar ID is usable only when the event GUID matches that START.
            pending.interrupt = true
            pending.interruptGUID = guid or pending.interruptGUID
            pending.barID = id or (guid and guid == currentGUID and currentID) or pending.barID
            p.pendingCast = pending
        end
    elseif pending and pending.start and (event == "UNIT_SPELLCAST_STOP" or event == "UNIT_SPELLCAST_CHANNEL_STOP"
            or event == "UNIT_SPELLCAST_FAILED") then
        pending.ended = true
    elseif pending and pending.start and not pending.interrupt then
        captureTarget = event == "UNIT_SPELLCAST_DELAYED" or event == "UNIT_SPELLCAST_CHANNEL_UPDATE"
                     or event == "UNIT_SPELLCAST_INTERRUPTIBLE" or event == "UNIT_SPELLCAST_NOT_INTERRUPTIBLE"
    end
    if captureTarget then
        -- Once interrupted, a spell no longer exposes its target. Keep the latest one with its icon.
        pending.targetName, pending.targetColor, pending.readAim, pending.aimedAtPlayer = ReadCastTarget(p.unit, db)
    end
    NP.QueuePlate(p, D.CAST)
end

--------------------------------------------------
-- 7. CLAIM / RELEASE (the safety net)
--------------------------------------------------
local Release

-- Blizzard's unit frame goes invisible; its widgets (quest progress, gather icons) and the
-- soft-target icon move onto the plate so they still show. Blizzard sets the frame's alpha on its own
-- updates (its range fade), so a hook puts it back to 0 while we hold the frame.
-- Its unit events go quiet too (no work for a plate nobody sees). Blizzard registers them again
-- itself whenever it hands the frame a new unit (CompactUnitFrame_SetUnit, the cast bar's SetUnit,
-- OnUnitSet), so only a plate handed back while its unit is still there (it turned friendly, a
-- failed check) needs them back: each one is noted with its units and registered again then.
C.QUIET = {
    frame = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_MAX_HEALTH_MODIFIERS_CHANGED", "UNIT_ABSORB_AMOUNT_CHANGED",
              "UNIT_HEAL_ABSORB_AMOUNT_CHANGED", "UNIT_HEAL_PREDICTION", "UNIT_AURA", "UNIT_THREAT_LIST_UPDATE",
              "UNIT_THREAT_SITUATION_UPDATE", "UNIT_NAME_UPDATE", "UNIT_LEVEL", "UNIT_FLAGS", "UNIT_FACTION",
              "UNIT_POWER_UPDATE", "UNIT_MAXPOWER", "UNIT_DISPLAYPOWER", "UNIT_CONNECTION", "UNIT_PHASE",
              "UNIT_IN_RANGE_UPDATE", "UNIT_DISTANCE_CHECK_UPDATE", "PLAYER_TARGET_CHANGED", "PLAYER_FOCUS_CHANGED",
              "RAID_TARGET_UPDATE",
              -- (each mouseover and soft-target change redrew every held frame's highlight, name and widget set,
              -- as the target change above; behind-camera only shows an icon on the hidden frame)
              "UPDATE_MOUSEOVER_UNIT", "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_SOFT_FRIEND_CHANGED",
              "NAME_PLATE_UNIT_BEHIND_CAMERA_CHANGED" },
    cast = { "UNIT_SPELLCAST_START", "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
             "UNIT_SPELLCAST_DELAYED", "UNIT_SPELLCAST_CHANNEL_START", "UNIT_SPELLCAST_CHANNEL_UPDATE",
             "UNIT_SPELLCAST_CHANNEL_STOP", "UNIT_SPELLCAST_INTERRUPTIBLE", "UNIT_SPELLCAST_NOT_INTERRUPTIBLE" },
    -- (its aura frame: the loss of control icon, worked out in Lua on each crowd control in a fight)
    loc = { "LOSS_OF_CONTROL_UPDATE", "LOSS_OF_CONTROL_ADDED" },
}
-- The lists cut once to the events this client has, so each claim asks the frame
-- straight out, with no error guard around every one of some forty calls (an unknown event errors)
C.QUIET_OK = {}
function C.QuietList(list)
    local ok = C.QUIET_OK[list]
    if ok == nil then
        local valid = C_EventUtils and C_EventUtils.IsEventValid
        if not valid then C.QUIET_OK[list] = false return nil end
        ok = {}
        for _, event in ipairs(list) do if valid(event) then ok[#ok + 1] = event end end
        C.QUIET_OK[list] = ok
    end
    return ok or nil
end
local function Quiet(p, frame, list)
    if not frame or frame:IsForbidden() then return end
    local known = C.QuietList(list)
    if known then
        for _, event in ipairs(known) do
            local registered, unit1, unit2 = frame:IsEventRegistered(event)
            if registered then
                local rec = table.remove(p.quietSpare) or {}
                rec[1], rec[2], rec[3], rec[4] = frame, event, unit1, unit2
                p.quieted[#p.quieted + 1] = rec
                frame:UnregisterEvent(event)
            end
        end
        return
    end
    for _, event in ipairs(list) do
        local ok, registered, unit1, unit2 = pcall(frame.IsEventRegistered, frame, event)
        if ok and registered then
            -- (the records are used again: a claim made some twenty new tables)
            local rec = table.remove(p.quietSpare) or {}
            rec[1], rec[2], rec[3], rec[4] = frame, event, unit1, unit2
            p.quieted[#p.quieted + 1] = rec
            pcall(frame.UnregisterEvent, frame, event)
        end
    end
end
local function Unquiet(p, live)
    for i, rec in ipairs(p.quieted) do
        if live then
            local frame, event, unit1, unit2 = rec[1], rec[2], rec[3], rec[4]
            if unit1 then pcall(frame.RegisterUnitEvent, frame, event, unit1, unit2)
            else pcall(frame.RegisterEvent, frame, event) end
        end
        rec[1], rec[2], rec[3], rec[4] = nil, nil, nil, nil
        p.quietSpare[#p.quietSpare + 1] = rec
        p.quieted[i] = nil
    end
end
local muted = setmetatable({}, { __mode = "k" })
local hooked = setmetatable({}, { __mode = "k" })
local inAlphaHook = false
-- Hidden, not only see-through: at alpha 0 Blizzard's frame was still laid out, with every child, on each move
-- of the plate, and Stacking Nameplates moves forty plates every frame in a crowd (58 > 73 FPS
-- hidden). Hidden again whenever Blizzard shows it. Only its children are moved
-- elsewhere (WidgetContainer, SoftTargetFrame), never the frame itself (that broke click-targeting). A protected
-- frame keeps the alpha way: it could not be hidden in a fight.
local function KeepHidden(frame)
    if inAlphaHook or not muted[frame] then return end
    inAlphaHook = true
    frame:SetAlpha(0)
    if frame:IsShown() and not frame:IsProtected() then frame:Hide() end
    inAlphaHook = false
end
local function HideBlizzard(p, unitFrame)
    p.blizz = unitFrame
    muted[unitFrame] = p   -- (the plate holding it: Blizzard pools its unit frames, ShowBlizzard)
    if not hooked[unitFrame] then
        hooked[unitFrame] = true
        hooksecurefunc(unitFrame, "SetAlpha", KeepHidden)
        hooksecurefunc(unitFrame, "Show", KeepHidden)
        hooksecurefunc(unitFrame, "SetShown", KeepHidden)
    end
    KeepHidden(unitFrame)
    p.quieted, p.quietSpare = p.quieted or {}, p.quietSpare or {}
    Quiet(p, unitFrame, C.QUIET.frame)
    Quiet(p, unitFrame.CastBarsContainer and unitFrame.CastBarsContainer.castBar, C.QUIET.cast)
    Quiet(p, unitFrame.AurasFrame, C.QUIET.loc)
    p.moved = p.moved or {}
    for _, key in ipairs({ "WidgetContainer", "SoftTargetFrame" }) do
        local child = unitFrame[key]
        if child and not child:IsForbidden() then
            child:SetParent(p.gamePlate)
            p.moved[key] = child
        end
    end
    NP.LooseBlizzard(p, unitFrame)
end
-- Blizzard's hidden frame also off the plate's layout: with no anchors, it and every part inside it are no
-- longer laid out again as the plate moves. It keeps its parent (moving the frame itself broke
-- click-targeting). Only while the click area is ours (NP.WatchClickArea puts it back after each of
-- Blizzard's writes): Blizzard's own area is drawn round its health bar and name, which then have no place.
-- The parts moved to the game plate are anchored to the plate in the same place; ShowBlizzard puts all back.
-- (Off: other addons pin their own counters and icons to Blizzard's health bar and name, which lost their
-- place with no anchors. Measured, the gain was too small to notice.)
NP.LOOSE_BLIZZARD = false
function NP.LooseBlizzard(p, unitFrame)
    if not NP.LOOSE_BLIZZARD then return end
    if p.blizzLoose or not (p.clickOwn and NP.clickWatched[unitFrame]) then return end
    if unitFrame:IsProtected() or unitFrame:GetParent() ~= p.gamePlate then return end
    local plate = p.gamePlate
    unitFrame:ClearAllPoints()
    p.blizzLoose = true
    local moved = p.moved or {}
    local widgets, soft = moved.WidgetContainer, moved.SoftTargetFrame
    -- (as Blizzard's: under its cast bar, which sits on the plate's bottom; the soft target icon over its top)
    if widgets then widgets:ClearAllPoints() widgets:SetPoint("TOP", plate, "BOTTOM") end
    if soft then soft:ClearAllPoints() soft:SetPoint("BOTTOM", plate, "TOP", 0, -8) end
    p.movedPlaced = (widgets or soft) and true or nil
end
-- Blizzard's frame back on its plate as its own code places it (NamePlateBaseMixin:AcquireUnitFrame and its
-- template). home: its moved parts are back in it (ShowBlizzard), placed as its template does.
function NP.TightBlizzard(p, unitFrame, home)
    if p.blizzLoose then
        p.blizzLoose = nil
        local plate = unitFrame:GetParent()
        if plate then pcall(unitFrame.SetAllPoints, unitFrame, plate) end
    end
    if not (home and p.movedPlaced) then return end
    p.movedPlaced = nil
    local widgets, soft = unitFrame.WidgetContainer, unitFrame.SoftTargetFrame
    local castBar = unitFrame.CastBarsContainer and unitFrame.CastBarsContainer.castBar
    if widgets and castBar and not widgets:IsForbidden() and widgets:GetParent() == unitFrame then
        widgets:ClearAllPoints()
        widgets:SetPoint("TOP", castBar, "BOTTOM")
    end
    if soft and not soft:IsForbidden() and soft:GetParent() == unitFrame then
        soft:ClearAllPoints()
        soft:SetPoint("BOTTOM", unitFrame, "TOP", 0, -8)
    end
end

-- Everything back as Blizzard had it: the unit frame visible, its children at home. live: the frame
-- still shows its unit on this plate, so its quieted events come back (otherwise Blizzard has let
-- go of it and registers them itself for its next unit).
local function ShowBlizzard(p, live)
    local unitFrame = p.blizz
    if not unitFrame then return end
    p.blizz = nil
    -- Blizzard pools its unit frames: one let go of here may already sit on another game plate, held
    -- by another of our plates (else Blizzard's bars showed faintly behind names after a battleground).
    -- That plate owns it now: nothing is given back.
    local mine = muted[unitFrame] == p
    if p.quieted then Unquiet(p, live and mine) end
    if p.moved then
        for key, child in pairs(p.moved) do
            if mine and not child:IsForbidden() then child:SetParent(unitFrame) end
            p.moved[key] = nil
        end
    end
    -- (handed to another plate, Blizzard anchored it there again: AcquireUnitFrame)
    if not mine then p.blizzLoose, p.movedPlaced = nil, nil return end
    -- back on a game plate another of ours holds (the pool gave it there and back): that plate keeps it
    -- hidden. Shown, Blizzard's bars sat under ours (NPCs and minions after a battleground)
    local holder = byPlate[unitFrame:GetParent()]
    if holder and holder ~= p and holder.blizz == unitFrame then
        p.blizzLoose, p.movedPlaced = nil, nil
        muted[unitFrame] = holder
        KeepHidden(unitFrame)
        -- (Blizzard anchored it again as it handed it there: off that plate's layout again)
        holder.blizzLoose = nil
        NP.LooseBlizzard(holder, unitFrame)
        return
    end
    NP.TightBlizzard(p, unitFrame, true)
    muted[unitFrame] = nil
    unitFrame:SetAlpha(1)
    -- (still showing its unit here: shown again. Let go of, Blizzard's pool hides it and shows it with its next unit)
    if live and not unitFrame:IsShown() and not unitFrame:IsProtected() then unitFrame:Show() end
end

-- One frame listens for every plate's unit events, registered once, and hands each to the plate
-- showing that unit (NP.byUnit): registering 21-31 events on each plate's own frame per claim cost too
-- much, as plates come and go several times a second out of a fight. The plate's frame keeps the handler.
-- Cast events come for every plate too: OnCastEvent drops them where the type has no cast bar.
NP.byUnit = {}
NP.Router = CreateFrame("Frame")
NP.Router:SetScript("OnEvent", function(_, event, unit, ...)
    -- your own side changed: every plate's side is checked once
    if unit == "player" then
        if event == "UNIT_FACTION" then NP.CheckSides() end
        return
    end
    local p = NP.byUnit[unit]
    if p and p.events then OnCastEvent(p.events, event, unit, ...) end
end)
function NP.ListenAll(on)
    local r = NP.Router
    r:UnregisterAllEvents()
    if not on then return end
    for _, event in ipairs(UNIT_EVENTS) do r:RegisterEvent(event) end
    for _, event in ipairs(CAST_EVENTS) do r:RegisterEvent(event) end
end
local function RegisterUnit(p, unit)
    NP.byUnit[unit] = p
    p.events:SetScript("OnEvent", OnCastEvent)
end

-- A unit's plate type: enemyPlayer, enemyNpc, friendlyPlayer, friendlyNpc, minion or minor (NP.WantsPlate
-- checks the type's Plate). nil: the game couldn't say yet (a plate far away can arrive before its
-- unit's reaction).
function NP.Kind(unit)
    local canAttack = Readable(UnitCanAttack("player", unit))
    local friend = Readable(UnitIsFriend("player", unit))
    if canAttack == nil and friend == nil then return nil end
    local player = Readable(UnitIsPlayer(unit))
    -- (pets, totems and guardians: Friendly or Enemy Minions by side, the game's own check, as Blizzard's
    -- plates use; a mob under Mind Control stays what it is)
    local minion
    if not player then
        if UnitIsMinion then minion = Readable(UnitIsMinion(unit)) else minion = Readable(UnitPlayerControlled(unit)) end
    end
    if not canAttack and friend ~= false then
        if minion then return "friendlyMinion" end
        return player and "friendlyPlayer" or "friendlyNpc"
    end
    if player then return "enemyPlayer" end
    if minion then return "minion" end
    if Readable(UnitClassification(unit)) == "minus" then return "minor" end
    return "enemyNpc"
end
-- NAME ONLY WHILE UNATTACKABLE: an
-- enemy NPC you can't attack (an event mob, a quest giver of the other side) shows only its name, as
-- the Name Only preset, until you can attack it. Off by default (nameplates.peacefulNames).
function NP.Peaceful(unit, kind)
    local db = SharedSettings()
    if not (db and db.peacefulNames) or kind ~= "enemyNpc" then return false end
    if Readable(UnitIsPlayer(unit)) then return false end
    return Readable(UnitCanAttack("player", unit)) == false
end
-- ENEMY PLAYERS / ENEMY NPCS (the Plates' Enemy Types): the game has no switch for these two, so
-- FlareUI hides its own plate for them (as Plate: Hidden). Both on by default (nameplates.enemyPlayers,
-- nameplates.enemyNpcs).
function NP.UnitHidden(unit, kind)
    local db = SharedSettings()
    if not db then return false end
    if kind == "enemyPlayer" then return db.enemyPlayers == false end
    if kind == "enemyNpc" then return db.enemyNpcs == false end
    return false
end
-- whether FlareUI draws this unit's plate (its type's Plate isn't Blizzard), its type, and whether the
-- game couldn't say yet
function NP.WantsPlate(unit)
    -- objects (chairs, signs, mailboxes, herbs and ore with the interact key) and widget-only plates:
    -- Blizzard's own plate shows them without a bar, so they stay Blizzard's (they read as
    -- Enemy NPCs and got a full plate with level and health)
    if UnitIsGameObject and Readable(UnitIsGameObject(unit)) then return false, nil end
    if UnitNameplateShowsWidgetsOnly and Readable(UnitNameplateShowsWidgetsOnly(unit)) then return false, nil end
    local kind = NP.Kind(unit)
    if not kind then return false, nil, true end
    if kind == "friendlyPlayer" and Readable(UnitIsUnit(unit, "player")) then return false, kind end
    return NP.TypeDB(kind, true).plate ~= "blizzard", kind
end

-- A plate whose unit couldn't be read yet: asked again a few times, soon
local retries = {}
local function Retry(unit)
    local n = (retries[unit] or 0) + 1
    if n > 4 then retries[unit] = nil return end
    retries[unit] = n
    C_Timer.After(0.25, function()
        if retries[unit] then NP.Claim(unit) end
    end)
end

-- Clicks: the game plate's own box (sized to our plate, NP.ApplySize) is the click area. The game
-- allows the change only on the moment a unit arrives; any other time Blizzard's own area stays.
-- true: the area is ours now.
local function SetClickArea(plate, none)
    local okC, can = pcall(plate.CanChangeHitTestPoints, plate)
    if not (okC and can) then return false end
    if none then return (pcall(plate.ClearAllHitTestPoints, plate)) end
    return (pcall(plate.SetAllHitTestPoints, plate, plate))
end

-- Blizzard writes its own click area back on a plate (UpdateHitTestArea: nameplate option and
-- display changes, the friendly plates' widget and name-only settings, which Show Friendly Plates: In Combat
-- flips at each fight's start), which would make a Click-Through or hidden plate clickable again. Right after
-- Blizzard's write, in the same moment the game allows a change, ours goes back on a plate we still hold.
NP.clickWatched = setmetatable({}, { __mode = "k" })
function NP.WatchClickArea(unitFrame)
    if not unitFrame or NP.clickWatched[unitFrame] or type(unitFrame.UpdateHitTestArea) ~= "function" then return end
    NP.clickWatched[unitFrame] = true
    hooksecurefunc(unitFrame, "UpdateHitTestArea", function(frame)
        local plate = frame:GetParent()
        local p = plate and byPlate[plate]
        if not (p and p.unit) then return end
        p.clickOwn = SetClickArea(plate, p.hiddenPlate or p.unitHidden or NP.ClicksThrough(p.kind))
        -- (refused: Blizzard's area stays, round its own bars, so its frame goes back in place: NP.LooseBlizzard)
        if p.blizz == frame then
            if p.clickOwn then NP.LooseBlizzard(p, frame) else NP.TightBlizzard(p, frame) end
        end
    end)
end

-- DOESITDIE: DoesItDie draws its marker and kill icon on nameplates itself, on the
-- health bar it finds on the game's plate: Blizzard's (hidden under ours) or a field named like
-- "health". Each game plate we hold gets an invisible bar under that name, laid over our health bar,
-- so its marker lands on ours with all of its own settings. One per game plate (DoesItDie remembers
-- the bar it found per plate), hidden when we let the plate go or show no bar on it.
-- (Does It Die Advanced searches the same way but leaves no global: found by name. Without the bar it drew only
-- its kill icon on our plates, and walked every plate's frames again every 5 seconds.)
function NP.DieWanted()
    if _G.DoesItDie then return true end
    if NP.dieAdvanced == nil then
        local loaded = C_AddOns and C_AddOns.IsAddOnLoaded or IsAddOnLoaded
        NP.dieAdvanced = loaded and loaded("DoesItDieAdvanced") and true or false
    end
    return NP.dieAdvanced
end
function NP.DieProxy(plate, p)
    if not (plate and NP.DieWanted()) then return end
    local proxy = plate.FlareUI_DieHealth
    if not p then
        if proxy then proxy:Hide() end
        return
    end
    local health = p.health
    local barShown = health and health:IsVisible() and not (p.hiddenPlate or p.unitHidden or p.nameOnly)
    if not barShown then
        if proxy then proxy:Hide() end
        return
    end
    if not proxy then
        proxy = CreateFrame("StatusBar", nil, plate)
        proxy:SetStatusBarTexture("Interface\\Buttons\\WHITE8x8")
        proxy:SetStatusBarColor(0, 0, 0, 0)
        proxy:SetMinMaxValues(0, 1)
        proxy:SetValue(1)
        plate.FlareUI_DieHealth = proxy
    end
    proxy:ClearAllPoints()
    proxy:SetAllPoints(health)
    proxy:SetFrameStrata(health:GetFrameStrata())
    proxy:SetFrameLevel(health:GetFrameLevel())
    proxy:SetReverseFill(health:GetReverseFill() and true or false)
    proxy:Show()
end

-- DOESITDIE PLUS: its public way for nameplate addons to hand it their health bar, so it asks us first and
-- never searches our plates. Nothing while the plate shows no bar.
function NP.PlusBar(plate)
    if NP.standDown then return nil end
    local p = byPlate[plate]
    local health = p and p.unit and p.health
    if not health or p.hiddenPlate or p.unitHidden or p.nameOnly or not health:IsVisible() then return nil end
    return health, "FlareUI nameplate health"
end
function NP.RegisterWithPlus()
    local api = _G.UsefulPlatesAndTooltips_API
    local frames = type(api) == "table" and api.Frames
    if NP.plusRegistered or type(frames) ~= "table" or type(frames.RegisterPlateBarSource) ~= "function" then return end
    if pcall(frames.RegisterPlateBarSource, "FlareUI", NP.PlusBar) then NP.plusRegistered = true end
end
if EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("UsefulPlatesAndTooltips", function() pcall(NP.RegisterWithPlus) end)
end

function NP.Claim(unit)
    if NP.standDown or not NP.ready then return end
    if not canaccessvalue(unit) or type(unit) ~= "string" then stats.secret = stats.secret + 1 return end
    local plate = C_NamePlate.GetNamePlateForUnit(unit)
    if not plate or plate:IsForbidden() then stats.forbidden = stats.forbidden + 1 return end
    local unitFrame = plate.UnitFrame
    if not unitFrame or unitFrame:IsForbidden() then stats.forbidden = stats.forbidden + 1 return end
    -- another addon took Blizzard's unit frame off its plate: it runs the nameplates
    if unitFrame:GetParent() ~= plate then
        NP.otherAddon = true
        NP.StandDown()
        return
    end
    local mine = byPlate[plate]
    if mine then
        if mine.unit == unit and mine.blizz == unitFrame then return end
        Release(mine)
    end
    local want, kind, unknown = NP.WantsPlate(unit)
    if not want then
        if unknown then Retry(unit) end
        return
    end
    retries[unit] = nil
    -- a spare plate already laid out for this type, else any (Test: every plate as the picked type)
    local look = NP.testKind or (NP.Peaceful(unit, kind) and "peaceful") or kind
    -- (and laid out for the fight as it stands now: Show Plates in Combat, NP.CombatFull)
    local full = NP.ShowsFull(look, { unit = unit })
    local p
    -- (first the one kept on this very game plate: nothing to move, Release)
    for i = #spare, 1, -1 do
        local s = spare[i]
        if s.parkedOn == plate and s.layKind == look and s.layFull == full then p = NP.TakeSpare(i) break end
    end
    if not p then
        -- (one with its aura rows built first: NP.WarmStep)
        local at
        for i = #spare, 1, -1 do
            local s = spare[i]
            if s.layKind == look and s.layFull == full then
                if s.auras and not s.warmPending then at = i break end
                at = at or i
            end
        end
        if at then p = NP.TakeSpare(at) end
    end
    -- (else the one let go longest ago: the last ones are the types in use, and a new layout costs the most)
    if not p then
        local at = 1
        for i = #spare, 1, -1 do if spare[i].layKind == look then at = i break end end
        p = NP.TakeSpare(at)
    end
    if not p then stats.given = stats.given + 1 return end
    p.kind, p.tdb = kind, NP.TypeDB(look, true)
    p.unitHidden = NP.UnitHidden(unit, kind)
    p.claimUnit = unit
    -- (laid out as a spare, its aura rows not made yet: NP.WantsAuraRows)
    local rows = NP.WantsAuraRows(p, PDB(p) or {})
    p.claimUnit = nil
    -- (rows built ahead and not finished: the layout builds the rest, NP.WarmStep)
    if p.layKind ~= look or p.layFull ~= full or rows or p.warmPending then
        p.warmPending = nil
        p.claimUnit = unit
        -- (only Name Only and the whole plate swapped, on a spare left on this game plate: in place there)
        local inPlace = not rows and p.layKind == look and p.parkedOn == plate and NP.CanSwitch(p)
        local okL, errL
        if inPlace then okL, errL = pcall(NP.SwitchLook, p) else okL, errL = pcall(NP.Layout, p) end
        p.claimUnit = nil
        if not okL then ns.LogError("Nameplates Layout", errL) end
    end
    if NP.Sab then pcall(NP.Sab.Prepare, p, unit) end
    local ok, err = pcall(NP.Attach, p, plate, unit, unitFrame)
    if ok then
        stats.claimed = stats.claimed + 1
        -- (Questie may make its icon after us)
        if NP.QuestieHasIcons() then
            C_Timer.After(0, function() if p.unit == unit and p.gamePlate == plate then pcall(NP.FixQuestie, p) end end)
        end
        NP.ComboIfTarget(plate)
    else
        stats.failed = stats.failed + 1
        stats.lastError = err
        ns.LogError("Nameplates Claim", err)
        Release(p)
    end
end

-- A claimed plate onto its game plate, over Blizzard's hidden frame (NP.Claim; a named function, not a new
-- closure per claim)
function NP.Attach(p, plate, unit, unitFrame)
    p.gamePlate, p.unit = plate, unit
    byPlate[plate] = p
    -- (still on this game plate from its last unit, laid out the same: only shown again)
    local stays = p.parkedOn == plate
    if stays then
        stats.stayed = stats.stayed + 1
        -- (its points went as it was let go, Release)
        p.holder:SetAllPoints(plate)
        p.root:SetPoint("CENTER", plate, "CENTER", 0, 0)
    else
        p.holder:SetParent(plate)
        p.holder:ClearAllPoints()
        p.holder:SetAllPoints(plate)
        p.root:ClearAllPoints()
        p.root:SetPoint("CENTER", plate, "CENTER", 0, 0)
    end
    p.parkedOn = nil
    NP.LiftPlate(p)
    p.holder:SetAlpha(1)
    p.rangeAlphaNow = 1
    p.barDirty, p.borderDirty = true, true   -- (a new unit: its colours painted afresh)
    -- rows kept on another unit (a plate that came from another game plate) go to none before
    -- they show: shown, they would read that unit's auras until the queue reaches them
    if p.auras then
        for _, entry in pairs(p.auras) do
            if entry.unit ~= "none" and entry.unit ~= unit then NP.ClearAuras(p) break end
        end
    end
    p.holder:Show()
    p.clickOwn = SetClickArea(plate, p.hiddenPlate or p.unitHidden or NP.ClicksThrough(p.kind))
    NP.WatchClickArea(unitFrame)
    NP.StackOn(plate)
    -- the check: our frame must be usable on this plate
    -- (nothing is measured here: the game refuses measuring nameplate parts under restrictions)
    if p.root:IsForbidden() then error("forbidden after attach") end
    HideBlizzard(p, unitFrame)
    -- (Musician's name frame, if it made one before we took the plate: NP:Init)
    local musicianFrame = plate.musicianUnitFrame
    if musicianFrame and not musicianFrame:IsForbidden() then musicianFrame:Hide() end
    -- Blizzard marks minions, minor mobs and (by its setting) friends "simplified", and the game
    -- then shrinks the whole plate, ours with it (Minor names tiny even at 200%). Ours has
    -- its own sizes: off while we hold the plate, Blizzard's value back on release.
    if C_NamePlateManager and C_NamePlateManager.SetNamePlateSimplified then
        pcall(C_NamePlateManager.SetNamePlateSimplified, unit, false)
    end
    NP.DispelSide(p)
    NP.QueueAuras(p)
    RegisterUnit(p, unit)
    p.targetShown, p.softShown, p.interactShown = nil, nil, nil
    p.seenHasTarget = nil   -- (FlushTarget: the last unit's answer isn't this one's)
    state.softAt = nil      -- (NP.SoftPlates: looked up earlier in this frame, this plate wasn't there yet)
    NP.StopScale(p)
    p.root:SetScale(1)
    p.scaleNow, p.threatKey, p.threatRGB, p.scaleFresh = 1, nil, nil, true
    p.colorDone, p.flagSig = nil, nil   -- (NP.UpdateColor, NP.FlagsSame: a new unit)
    -- (a unit is a player or not for as long as it holds the plate: NP.IsPlayer)
    p.isPlayer, p.isPlayerOf = Readable(UnitIsPlayer(unit)), unit
    p.deadHidden = false
    p.root:SetShown(not (p.hiddenPlate or p.unitHidden))
    NP.UpdateAll(p, true)
    -- Plus discovers health-named fields on the game plate and rechecks cached bar ancestry.
    -- Original DoesItDie does not recheck ancestry: keep its existing behavior when also loaded.
    if _G.UsefulPlatesAndTooltips_API and not _G.DoesItDie
        and canaccessvalue(plate.FlareUIHealthBar) and plate.FlareUIHealthBar == nil then
        plate.FlareUIHealthBar = p.health
    end
    pcall(NP.DieProxy, plate, p)
end

function Release(p)
    if not p then return end
    -- A recycled Blizzard token may have exactly the same string on the next claim.
    queue.plates[p], queue.processing[p] = nil, nil
    NP.ResetPendingCast(p)
    if p.events then p.events:UnregisterAllEvents() end
    -- (a plate that stays on its game plate keeps its rows on that plate's unit token: the game names
    -- the next unit there the same, so NP.Claim has nothing to switch. Hidden rows listen to nothing.)
    if p.gamePlate and not p.gamePlate:IsForbidden() then NP.UnqueueAuras(p) else NP.ClearAuras(p) end
    if p.cast then
        if UF and UF.EndCastFlash then UF.EndCastFlash(p.cast) end
        if UF and UF.SetDamageTrail then UF.SetDamageTrail(p.trail, nil, false, false) end
        p.cast:Hide()
    end
    -- (a let-go plate's threat glow stops pulsing; the next claim paints the border afresh)
    if p.threatFx and p.threatFx.pulse:IsPlaying() then p.threatFx.pulse:Stop() end
    -- only a unit whose plate stays on screen (NAME_PLATE_UNIT_REMOVED: no plate left to move to)
    local token = p.gamePlate and p.gamePlate.unitToken
    local unit = (canaccessvalue(token) and token ~= nil and token == p.unit) and p.unit or nil
    local live = unit ~= nil and p.blizz ~= nil and p.gamePlate.UnitFrame == p.blizz
    if live and C_NamePlateManager and C_NamePlateManager.SetNamePlateSimplified then
        pcall(C_NamePlateManager.SetNamePlateSimplified, unit, p.blizz.isSimplified == true)
    end
    pcall(ShowBlizzard, p, live)
    p.clickOwn = nil
    if p.gamePlate and canaccessvalue(p.gamePlate.FlareUIHealthBar) and p.gamePlate.FlareUIHealthBar == p.health then
        p.gamePlate.FlareUIHealthBar = nil
    end
    pcall(NP.DieProxy, p.gamePlate, nil)
    pcall(NP.ReturnQuestie, p)
    if p.gamePlate and byPlate[p.gamePlate] == p then byPlate[p.gamePlate] = nil end
    if p.unit and NP.byUnit[p.unit] == p then NP.byUnit[p.unit] = nil end
    -- (moving the whole plate off the game plate and back takes
    -- about 0.5 ms each way, and turning the camera out of a fight adds and removes plates all the time):
    -- the plate stays on its game plate, hidden. The game hands the same plate out again for the next
    -- unit, and NP.Claim then only shows it. NP.Park moves it to the parking frame when it must go.
    local onPlate = p.gamePlate
    if onPlate and not onPlate:IsForbidden() then
        p.holder:Hide()
        -- (hidden, but its anchors would still be worked out as that game plate moves with a unit we don't
        -- draw: kept on the plate, its points cleared; NP.Claim puts them back)
        p.holder:ClearAllPoints()
        p.root:ClearAllPoints()
        p.parkedOn = onPlate
    else
        NP.Park(p)
    end
    p.gamePlate, p.unit, p.targetShown, p.softShown, p.interactShown = nil, nil, nil, nil, nil
    p.isPlayer, p.isPlayerOf = nil, nil
    p.root:Hide()
    p.highlight:Hide()
    if state.mouseover == p then state.mouseover = nil end
    if not p.inSpare then
        p.inSpare = true
        spare[#spare + 1] = p
    end
    if unit then NP.ComboIfTarget(onPlate) end
end
NP.ReleasePlate = Release
-- a spare out of the list (p.inSpare: Release puts each in once)
function NP.TakeSpare(i)
    local p = table.remove(spare, i)
    if p then p.inSpare = nil end
    return p
end
-- Combo points follow your target's plate: only a claim or release of that plate moves them
function NP.ComboIfTarget(plate)
    if not (NP.ComboPlateChanged and plate) then return end
    if plate == C_NamePlate.GetNamePlateForUnit("target") then pcall(NP.ComboPlateChanged) end
end
-- UnitIsPlayer of the plate's unit, read once as it was claimed
function NP.IsPlayer(p)
    if p.isPlayerOf == p.unit and p.isPlayer ~= nil then return p.isPlayer end
    return Readable(UnitIsPlayer(p.unit))
end

-- A spare plate to the parking frame, off the game plate it was kept on (Release)
function NP.Park(p)
    p.parkedOn = nil
    p.holder:SetParent(hidden)
    p.holder:ClearAllPoints()
    p.root:ClearAllPoints()
end

function NP.ReleaseUnit(unit)
    if not canaccessvalue(unit) then return end
    local p = NP.byUnit[unit]
    if p and p.unit == unit then Release(p) return end
    -- (one the lookup missed)
    for _, q in pairs(byPlate) do
        if q.unit == unit then Release(q) end
    end
end

-- A unit swap with no event, or a unit frame handed out late: put right
function NP.Sync()
    if not NP.ready or NP.standDown then return end
    -- (Righteous Fury has no event of its own: the role is read again out of a fight)
    if not InCombatLockdown() then
        local before = state.role
        NP.UpdateRole()
        if before ~= state.role then QueueWorld(D.COLOR) end
    end
    -- (claimed after the loop: a new key while pairs() walks the table is not allowed)
    local reclaim = {}
    for plate, p in pairs(byPlate) do
        local unit = plate.unitToken
        if type(unit) ~= "nil" and not canaccessvalue(unit) then unit = nil end
        if not unit or unit ~= p.unit or plate.UnitFrame == nil then
            Release(p)
            if unit then reclaim[#reclaim + 1] = unit end
        elseif plate.UnitFrame ~= p.blizz then
            pcall(ShowBlizzard, p)
            if not plate.UnitFrame:IsForbidden() then HideBlizzard(p, plate.UnitFrame) end
        elseif p.blizz and muted[p.blizz] ~= p and not p.blizz:IsForbidden() then
            -- its Blizzard frame let go by another plate in between: hidden again
            muted[p.blizz] = p
            KeepHidden(p.blizz)
            p.blizzLoose = nil   -- (Blizzard anchored it again as it handed it back)
            NP.LooseBlizzard(p, p.blizz)
        end
        if p.unit then pcall(NP.FixQuestie, p) end
    end
    if NP.Sab then NP.Sab.ApplyAll() end
    for _, unit in ipairs(reclaim) do NP.Claim(unit) end
    for _, plate in ipairs(C_NamePlate.GetNamePlates()) do
        local unit = plate.unitToken
        if canaccessvalue(unit) and unit and not byPlate[plate] then NP.Claim(unit) end
    end
end

function NP.StandDown()
    if NP.standDown then return end
    NP.standDown = true
    settings, pendingSettings = nil, nil
    local held = {}
    for _, p in pairs(byPlate) do held[#held + 1] = p end
    for _, p in ipairs(held) do Release(p) end
    -- (nothing of ours left on the game's plates for the addon that takes over)
    for _, p in ipairs(pool) do if p.parkedOn then NP.Park(p) end end
    NP.StacksOff()
    queue.scheduled, queue.world = false, 0
    queue.driver:Hide()
    NP:UnregisterAllEvents()
    NP.ListenAll(false)
    if NP.RP and NP.RP.Stop then NP.RP.Stop() end   -- (Total RP 3 needn't build plate text for nobody)
    -- Blizzard's own plate size back (the other addon sets its own if it wants)
    if state.blizzW and not InCombatLockdown() then pcall(C_NamePlate.SetNamePlateSize, state.blizzW, state.blizzH) end
    NP.RestoreZoom()
end

-- Another nameplate addon in charge (its title; Compat.lua, part "nameplates"), or true for one the runtime check in
-- Claim caught
function NP.OtherAddon()
    local owner = ns.Compat and ns.Compat.Owner("nameplates")
    if owner then return owner end
    if NP.otherAddon then return true end
end

-- (NameplateExtras.lua) our plates on the game's, for Smooth Animated Bars
function NP.HeldPlates() return byPlate end
-- every plate we built (tests, NP.WarmNext)
function NP.Pool() return pool end
-- Our parts of a game plate, for the combo points
function NP.PartsFor(plate)
    local p = plate and byPlate[plate]
    if p and p.unit then return p end
end

--------------------------------------------------
-- 8. TARGET, MOUSEOVER, GLOBAL EVENTS
--------------------------------------------------
-- Leaving a unit with the mouse fires no event: a small watcher runs only while a plate is lit
local watcher = CreateFrame("Frame")
NP.mouseWatcher = watcher
watcher:Hide()
local function SetMouseover(p)
    local before = state.mouseover
    if before and before ~= p then before.highlight:Hide() end
    state.mouseover = p
    if p and NP.HoverParts().bar then p.highlight:Show() end
    if p then watcher:Show() else watcher:Hide() end
    if before and before ~= p then NP.QueuePlate(before, D.FADE) end
    if p and before ~= p then NP.QueuePlate(p, D.FADE) end
    -- (the lighter border and the outer glow on the plate under the mouse: NP.PaintBorder, UpdateTargetLook)
    if before ~= p then
        if before and before.unit then NP.PaintBorder(before) NP.UpdateTargetLook(before) end
        if p and p.unit then NP.PaintBorder(p) NP.UpdateTargetLook(p) end
    end
end
-- (asked 10 times a second, not every frame: the mouse leaving a plate fires no event)
C.MOUSEOVER_STEP = 0.1
watcher:SetScript("OnShow", function(self) self.wait = C.MOUSEOVER_STEP end)
watcher:SetScript("OnUpdate", function(self, elapsed)
    self.wait = (self.wait or 0) - (elapsed or 0)
    if self.wait > 0 then return end
    self.wait = C.MOUSEOVER_STEP
    local p = state.mouseover
    if not p or not p.gamePlate or C_NamePlate.GetNamePlateForUnit("mouseover") ~= p.gamePlate then SetMouseover(nil) end
end)

local function FlushHealth(p, mask)
    -- Prediction bars use the range written by UpdateHealth on a maximum-health change.
    if band(mask, healthBits) ~= 0 then NP.UpdateHealth(p, true, mask) end
    if band(mask, healBits) ~= 0 then NP.UpdateHeals(p, mask) end
end

local function FlushNameAndLevel(p, mask)
    local level = band(mask, D.LEVEL) ~= 0
    if level then NP.UpdateLevel(p) end
    if band(mask, D.NAME) ~= 0 then
        if not (level and p.levelFollow) then NP.UpdateName(p) end
        NP.UpdateTitle(p)
    end
end

local function FlushTarget(p, targetPlate)
    local isTarget = p.gamePlate == targetPlate
    local hasTarget = NP.HasTarget(paint)   -- (a target can have no plate: yourself, or one far away)
    if p.targetShown ~= isTarget or (p.softShown or false) ~= NP.IsSoft(p, isTarget)
        or (p.interactShown or false) ~= NP.IsInteract(p, isTarget) then
        p.seenHasTarget = hasTarget
        NP.UpdateTarget(p, targetPlate)
    elseif p.seenHasTarget ~= hasTarget then
        -- Other plates' scale and opacity also depend on whether you have a target: only when that changed
        -- (one target to another leaves them as they are)
        p.seenHasTarget = hasTarget
        ApplyVisual(p, "ApplyScale")
        ApplyVisual(p, "UpdateFade")
    end
end

-- QUEST PASS SPREAD: after a kill or loot the quest pass reads the plates' tooltips C.QUESTS_A_FRAME plates a
-- frame, not all in one; the plates waiting in NP.questWaiting
C.QUESTS_A_FRAME = 4
NP.questWaiting = {}
function NP.QuestSpread(pending)
    local done = 0
    for p in pairs(NP.questWaiting) do
        if done >= C.QUESTS_A_FRAME then return end
        NP.questWaiting[p] = nil   -- (an existing key cleared while pairs() walks: allowed)
        if p.unit then
            pending[p] = bor(pending[p] or 0, D.QUEST)
            done = done + 1
        end
    end
end
local function FlushPlate(p, mask, targetPlate)
    -- An error in one widget must not discard other pending work for this plate.
    local full = band(mask, D.COLOR) ~= 0 or (p.healthTint and band(mask, healthBits) ~= 0)
    local color = full or band(mask, D.THREAT) ~= 0
    local cast, quest = band(mask, D.CAST) ~= 0, band(mask, D.QUEST) ~= 0
    local target, fade = band(mask, D.TARGET) ~= 0, band(mask, D.FADE) ~= 0
    local shared = (color and (quest or target)) or (cast and (target or fade))
    if shared then paint.plate = p end
    if band(mask, healthOrHealBits) ~= 0 then ns.SafeCall("Nameplates Health", FlushHealth, p, mask) end
    if color then ns.SafeCall("Nameplates Color", NP.UpdateColor, p, not full) end
    if band(mask, nameOrLevelBits) ~= 0 then ns.SafeCall("Nameplates Name and Level", FlushNameAndLevel, p, mask) end
    if cast then ns.SafeCall("Nameplates Cast", NP.FlushCast, p) end
    if band(mask, D.RAID) ~= 0 then ns.SafeCall("Nameplates Raid Marker", NP.UpdateRaid, p) end
    if quest then ns.SafeCall("Nameplates Quest", NP.UpdateQuest, p) end
    if target then
        ns.SafeCall("Nameplates Target", FlushTarget, p, targetPlate)
    elseif fade then
        if shared then paint.UpdateFade = true else ns.SafeCall("Nameplates Opacity", NP.UpdateFade, p, paint) end
    end
    if shared then
        paint.plate = nil
        if paint.PlaceSides then
            ns.SafeCall("Nameplates Side Layout", NP.PlaceSides, p, paint.questIcon, paint.questText)
            paint.PlaceSides, paint.questIcon, paint.questText = nil, nil, nil
        end
        for _, method in ipairs(C.SHARED_VISUALS) do
            if paint[method] then
                paint[method] = nil
                ns.SafeCall(C.SHARED_LABELS[method], NP[method], p, paint)
            end
        end
    end
end

queue.driver:SetScript("OnUpdate", function(self)
    local world = queue.world
    queue.world = 0
    local all = band(world, bor(D.COLOR, D.TARGET, D.RAID))
    -- the quest pass (a tooltip read per plate) goes to every plate over the next frames (NP.QuestSpread)
    if band(world, D.QUEST) ~= 0 then
        for _, p in pairs(byPlate) do NP.questWaiting[p] = true end
    end
    if band(world, D.GROUP) ~= 0 then
        NP.UpdateGroup()
        NP.UpdateRole()
        all = bor(all, D.COLOR)
    elseif band(world, D.ROLE) ~= 0 then
        local before = state.role
        NP.UpdateRole()
        if before ~= state.role then all = bor(all, D.COLOR) end
    end
    if band(world, D.SPELLS) ~= 0 then
        local at = NP.ExecuteAt({ execute = "auto" })
        if at ~= state.execAt then
            state.execAt = at
            NP:Refresh()
        end
    end
    if band(world, D.MOUSEOVER) ~= 0 then
        local plate = C_NamePlate.GetNamePlateForUnit("mouseover")
        SetMouseover(plate and byPlate[plate] or nil)
    end
    local pending = queue.plates
    if all ~= 0 then
        for _, p in pairs(byPlate) do pending[p] = bor(pending[p] or 0, all) end
    end
    if next(NP.questWaiting) then NP.QuestSpread(pending) end
    local targetPlate
    if band(all, D.TARGET) ~= 0 then targetPlate = C_NamePlate.GetNamePlateForUnit("target") end
    paint.draining, paint.hasTarget = true, targetPlate and true or nil
    -- Work requested by a widget callback during this pass belongs to the following frame.
    queue.plates, queue.processing = queue.processing, pending
    for p, mask in pairs(pending) do
        pending[p] = nil
        if p.unit then FlushPlate(p, mask, targetPlate) end
    end
    paint.draining, paint.hasTarget = nil, nil
    if queue.world == 0 and not next(queue.plates) and not next(NP.questWaiting) then
        queue.scheduled = false
        self:Hide()
    end
end)

function NP:OnEvent(event, unit)
    if event == "NAME_PLATE_UNIT_ADDED" then
        NP.Claim(unit)
    elseif event == "NAME_PLATE_UNIT_REMOVED" then
        NP.ReleaseUnit(unit)
        -- (TRP3's plate text goes with the game's plate, not with a release: a plate re-claimed for the same
        -- unit (a target change, a fight, a settings change) keeps its roleplay name)
        if NP.RP and canaccessvalue(unit) and unit then NP.RP.info[unit] = nil end
    elseif event == "PLAYER_TARGET_CHANGED" then
        QueueWorld(D.TARGET)
        if NP.AnyTargetFull() then NP.Relayout() end
    elseif event == "PLAYER_SOFT_ENEMY_CHANGED" or event == "PLAYER_SOFT_FRIEND_CHANGED"
        or event == "PLAYER_SOFT_INTERACT_CHANGED" then
        state.softAt = nil   -- (looked up again in the pass: NP.SoftPlates)
        QueueWorld(D.TARGET)
    elseif event == "UPDATE_MOUSEOVER_UNIT" then
        QueueWorld(D.MOUSEOVER)
    elseif event == "RAID_TARGET_UPDATE" then
        QueueWorld(D.RAID)
    elseif event == "GROUP_ROSTER_UPDATE" or event == "PLAYER_ROLES_ASSIGNED" then
        QueueWorld(D.GROUP)
    elseif event == "PLAYER_REGEN_DISABLED" then
        state.combat = true
        if next(NP.CombatList()) then NP.Relayout() end
    elseif event == "UPDATE_SHAPESHIFT_FORM" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_REGEN_ENABLED" then
            local was = state.combat
            state.combat = false
            if pendingSettings then
                if not InCombatLockdown() then
                    settings, pendingSettings = pendingSettings, nil
                    state.role = settings.role
                    NP.ApplyPlateSettings()
                end
            elseif was and next(NP.CombatList()) then
                NP.Relayout()
            end
        end
        if event == "PLAYER_REGEN_ENABLED" and state.sizePending then NP.ApplySize() end
        if event == "PLAYER_REGEN_ENABLED" then NP.WarmStart() end
        QueueWorld(event == "PLAYER_REGEN_ENABLED" and bor(D.ROLE, D.COLOR) or D.ROLE)
    elseif event == "PLAYER_UPDATE_RESTING" then
        NP.UpdateResting()
    elseif event == "PLAYER_ENTERING_WORLD" then
        NP.HookQuestie()
        NP.UpdateGroup()
        NP.UpdateRole()
        NP.UpdateResting()
        NP.Sync()
        -- (zoning in, as into a dungeon: the spare plates' aura rows topped up before the first pull)
        NP.WarmStart()
    elseif event == "QUEST_LOG_UPDATE" or event == "UNIT_QUEST_LOG_CHANGED" then
        -- (your own quest log changed: NPC kinds with no objective of yours are read again)
        -- (the log can fill after that event, at login or on accepting: a new number of quests counts too)
        local count = NP.QuestCount()
        local mine = (event == "UNIT_QUEST_LOG_CHANGED" and unit == "player") or count ~= state.questCount
        if mine then
            state.questCount = count
            wipe(NP.questNone)
            NP.questIDs = nil
        else
            -- (any other update: QUEST_LOG_UPDATE comes with each kill, loot and group member's change. One pass a
            -- second at most for those; your own log changing is read at once)
            if not state.questWait then
                state.questWait = true
                C_Timer.After(C.QUEST_WAIT, NP.QuestWaitOver)
            end
            return
        end
        -- Once scheduled, finish the pass even if quest marks were turned off:
        -- UpdateQuest also removes marks that are already on screen.
        if band(queue.world, D.QUEST) == 0 and NP.QuestOn() then QueueWorld(D.QUEST) end
    elseif event == "PLAYER_FOCUS_CHANGED" then
        local db = SharedSettings()
        if db and db.colorFocus then QueueWorld(D.COLOR) end
    elseif event == "SPELLS_CHANGED" then
        QueueWorld(D.SPELLS)
    end
end

C.QUEST_WAIT = 1
function NP.QuestWaitOver()
    state.questWait = false
    if NP.ready and band(queue.world, D.QUEST) == 0 and NP.QuestOn() then QueueWorld(D.QUEST) end
end
function NP.QuestieUpdated()
    if state.questWait then return end
    state.questWait = true
    C_Timer.After(C.QUEST_WAIT, NP.QuestWaitOver)
end

-- Out of Range Opacity: a few plates per tick, in turn (8 each 0.2 s: 40 plates a second)
C.RANGE_STEP = 0.2
function NP.RangeTick()
    local db = SharedSettings()
    if not db or (db.rangeAlpha or 1) >= 1 then return end
    local checked, n = 0, #pool
    for _ = 1, n do
        state.rangeAt = (state.rangeAt or 0) % n + 1
        local p = pool[state.rangeAt]
        if p.unit then
            NP.UpdateRange(p)
            checked = checked + 1
            if checked >= 8 then return end
        end
    end
end

local GLOBAL_EVENTS = {
    "NAME_PLATE_UNIT_ADDED", "NAME_PLATE_UNIT_REMOVED", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT",
    "RAID_TARGET_UPDATE", "GROUP_ROSTER_UPDATE", "PLAYER_ROLES_ASSIGNED", "UPDATE_SHAPESHIFT_FORM",
    "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_ENTERING_WORLD", "QUEST_LOG_UPDATE", "UNIT_QUEST_LOG_CHANGED",
    "PLAYER_FOCUS_CHANGED", "SPELLS_CHANGED", "PLAYER_SOFT_ENEMY_CHANGED", "PLAYER_SOFT_FRIEND_CHANGED",
    "PLAYER_SOFT_INTERACT_CHANGED", "PLAYER_UPDATE_RESTING",
}

--------------------------------------------------
-- 9. SETTINGS PREVIEW (the settings panel's picture: our own plate code with sample values)
--------------------------------------------------
local SAMPLE_ICONS = { "Spell_Shadow_ShadowWordPain", "Spell_Shadow_AbominationExplosion", "Ability_Warrior_Sunder",
                       "Spell_Shadow_CurseOfTounges", "Spell_Nature_FaerieFire", "Spell_Shadow_UnholyStrength" }
C.SAMPLE_DISPEL = { "Magic", "None", "None", "Curse", "Magic", "Disease" }
C.SAMPLE_BUFFS = { "Spell_Holy_PowerWordShield", "Spell_Nature_Rejuvenation", "Spell_Holy_Renew" }
-- kind given (the settings panel's picture): its parts can be clicked to open their setting. The
-- colour window's samples are plain pictures.
function NP.CreateSample(parent, kind)
    local f = CreateFrame("Frame", nil, parent)
    f.plates = {}
    f.clickable = kind ~= nil
    return f
end

-- The page's own picture shows each state in turn
C.CYCLE = { "enemy", "target", "cast", "threat" }
C.CYCLE_SECONDS = 2.5
local function CycleTick(f, elapsed)
    f.cycleElapsed = (f.cycleElapsed or 0) + elapsed
    if f.cycleElapsed < C.CYCLE_SECONDS then return end
    f.cycleElapsed = 0
    f.cycleAt = f.cycleAt % #C.CYCLE + 1
    NP.DrawSample(f, "overview")
end

-- Clicking a part of the picture opens its setting (the panel's search jump)
C.HITS = {
    { "name", "np.barText" }, { "level", "np.level" }, { "health", "np.healthColor" },
    { "cast", "np.castbar" }, { "quest", "np.questMarks" }, { "questText", "np.questMarks" }, { "debuffIcon", "np.debuffs" },
    { "buffIcon", "np.buffs" }, { "ccIcon", "np.bigAuras" }, { "defIcon", "np.bigAuras" },
}
local function HitEnter(self)
    self.light:Show()
    local row = ns.Settings and ns.Settings.rows and ns.Settings.rows[self.rowKey]
    if not row then return end
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(row:Label() or "", 1, 0.82, 0)
    GameTooltip:AddLine(L["Click to go to this setting."], 1, 1, 1)
    GameTooltip:Show()
end
local function HitLeave(self)
    self.light:Hide()
    GameTooltip:Hide()
end
local function HitClick(self)
    local row = ns.Settings and ns.Settings.rows and ns.Settings.rows[self.rowKey]
    local panel = ns.SettingsPanel
    if row and panel and panel.JumpTo then panel:JumpTo(row) end
end
local function PlaceHits(p)
    p.hits = p.hits or {}
    for _, h in ipairs(C.HITS) do
        local region, key = p[h[1]], h[2]
        local hit = p.hits[key]
        if not hit then
            hit = CreateFrame("Button", nil, p.overlay)
            hit:SetFrameLevel(p.overlay:GetFrameLevel() + 10)
            hit.light = hit:CreateTexture(nil, "OVERLAY")
            hit.light:SetAllPoints()
            hit.light:SetColorTexture(1, 1, 1, 0.18)
            hit.light:SetBlendMode("ADD")
            hit.light:Hide()
            hit.rowKey = key
            hit:SetScript("OnEnter", HitEnter)
            hit:SetScript("OnLeave", HitLeave)
            hit:SetScript("OnClick", HitClick)
            p.hits[key] = hit
        end
        hit:ClearAllPoints()
        local shown = region and region:IsShown() and region:IsVisible()
        if region == p.name and shown then shown = (p.name:GetText() or "") ~= "" end
        if shown then
            hit:SetPoint("TOPLEFT", region, "TOPLEFT", -1, 1)
            hit:SetPoint("BOTTOMRIGHT", region, "BOTTOMRIGHT", 1, -1)
            hit:Show()
        else
            hit:Hide()
        end
    end
end

-- The sample aura rows, styled as the live ones: the settings preview, and Test in Game on live plates
-- (p.sampleIcons holds the icons)
function NP.SampleAuras(p, db)
    -- the aura rows: styled as the live ones (the unit frames' aura look, border and all), above the
    -- arrows; as many as fit the row (debuffs and buffs share it, one alone fills it)
    local icons = p.sampleIcons
    for _, t in ipairs(icons) do t:Hide() end
    p.debuffIcon, p.buffIcon, p.ccIcon, p.defIcon = nil, nil, nil, nil
    -- Name Only plates show no auras, crowd control or defensives: the preview neither
    if p.nameOnly then return end
    local n = 0
    local function Icon(path, size, isDebuff, dispelType, point, rel, relPoint, x, y, big)
        n = n + 1
        local b = icons[n]
        if not b then
            b = CreateFrame("Frame", nil, p.root)
            b:SetFrameLevel(p.root:GetFrameLevel() + 12)
            icons[n] = b
        end
        local look = AuraLook(size, isDebuff, db, big)
        if look and ns.AuraLook and ns.AuraLook.Style then
            look.preview = true
            ns.AuraLook.Style(b, look)
            local c = look.colors and (look.colors[dispelType] or look.colors.None)
            if c then b.FlareUI_Border:SetVertexColor(c:GetRGBA()) end
            b.FlareUI_Count:SetText("")
            -- a sample time and swipe, so Aura Timer, Timer Colour and Aura Swipe show here
            local secs = C.SAMPLE_SECONDS[(n - 1) % #C.SAMPLE_SECONDS + 1]
            b.FlareUI_Duration:SetText(look.timer ~= "none" and ns.FormatAuraTime(secs, "plate") or "")
            if look.timerColor and secs < 5 then b.FlareUI_Duration:SetTextColor(1, 0.2, 0.2)
            elseif look.timerColor and secs < 10 then b.FlareUI_Duration:SetTextColor(1, 0.82, 0)
            else b.FlareUI_Duration:SetTextColor(1, 1, 1) end
            b.FlareUI_Cooldown:SetCooldown(GetTime() - (secs % 7), secs + (secs % 7))
        else
            -- (no aura look: a plain icon on a black edge)
            if not b.FlareUI_Icon then
                local bg = b:CreateTexture(nil, "BACKGROUND")
                bg:SetAllPoints()
                bg:SetColorTexture(0, 0, 0, 1)
                b.FlareUI_Icon = b:CreateTexture(nil, "ARTWORK")
                b.FlareUI_Icon:SetPoint("TOPLEFT", 1, -1)
                b.FlareUI_Icon:SetPoint("BOTTOMRIGHT", -1, 1)
                b.FlareUI_Icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            end
            b:SetSize(size, size)
        end
        b.FlareUI_Icon:SetTexture("Interface\\Icons\\" .. path)
        b:ClearAllPoints()
        b:SetPoint(point, rel, relPoint, x, y)
        b:Show()
        NP.LiftButton(p, b)   -- (Test in Game: above the plate's flat batch, NP.LiftPlate)
    end
    -- (as many as the row holds, in up to two lines; the second line above the first)
    -- an icon's place: point, the plate's point, x, y (centred: the first line's middle on the plate's)
    local function Spot(i, size, isDebuff, count)
        local per = NP.AuraPerLine(p, db, size)
        local look = AuraLook(size, isDebuff, db)
        local cell = (look and look.cellHeight or size) + C.AURA_GAP
        local place = isDebuff and "debuffs" or "buffs"
        local x, y = (i - 1) % per * (size + C.AURA_GAP), C.AURA_GAP + math_floor((i - 1) / per) * cell + NP.AuraLift(db, place) + (p.nameAboveLift or 0)
        local row = NP.AuraRowSide(db, place)
        if row == "right" then return "BOTTOMRIGHT", "TOPRIGHT", -x, y end
        if row == "left" then return "BOTTOMLEFT", "TOPLEFT", x, y end
        local n = math.min(count, per)
        return "BOTTOMLEFT", "TOP", x - (n * size + (n - 1) * C.AURA_GAP) / 2, y
    end
    p.debuffIcon, p.buffIcon, p.ccIcon = nil, nil, nil
    if db.debuffs ~= "off" then
        local count = NP.AuraCount(p, db, db.debuffSize, db.debuffMax)
        for i = 1, count do
            local point, to, x, y = Spot(i, db.debuffSize, true, count)
            Icon(SAMPLE_ICONS[(i - 1) % #SAMPLE_ICONS + 1], db.debuffSize, true, C.SAMPLE_DISPEL[(i - 1) % #C.SAMPLE_DISPEL + 1],
                point, p.box, to, x, y)
            if i == 1 then p.debuffIcon = icons[n] end
        end
    end
    if db.buffs ~= "off" then
        local count = NP.AuraCount(p, db, db.buffSize, db.buffMax)
        for i = 1, count do
            local point, to, x, y = Spot(i, db.buffSize, false, count)
            Icon(C.SAMPLE_BUFFS[(i - 1) % #C.SAMPLE_BUFFS + 1], db.buffSize, false, "None",
                point, p.box, to, x, y)
            if i == 1 then p.buffIcon = icons[n] end
        end
    end
    -- (each on its side: NP.BigSide)
    local function Big(place, texture, isDebuff, kind)
        if NP.BigSide(db, place) == "right" then
            Icon(texture, db.ccSize, isDebuff, kind, "LEFT", p.sideRight or p.rightOf or p.box, "RIGHT",
                C.AURA_SIDE_GAP - (p.sidePad and p.sidePad.right or 0), 0, true)
        else
            Icon(texture, db.ccSize, isDebuff, kind, "RIGHT", p.sideLeft or p.box, "LEFT",
                -C.AURA_SIDE_GAP + (p.sidePad and p.sidePad.left or 0), 0, true)
        end
        return icons[n]
    end
    if db.cc then p.ccIcon = Big("cc", "Spell_Nature_Polymorph", true, "Magic") end
    p.defIcon = nil
    if db.defensives then p.defIcon = Big("defensives", "Spell_Holy_DivineIntervention", false, "None") end
end

-- kind: "enemy", "target", "cast", "nokick", "kick", "threat", "execute", or "overview" (each in turn)
-- A view (one state) as a set of states: the preview strip's chips can set several at once
C.VIEWS = {
    enemy = {}, target = { target = true }, cast = { cast = true }, nokick = { cast = true, nokick = true },
    kick = { cast = true, kick = true }, threat = { threat = true }, execute = { execute = true },
}
-- kind: a view name ("enemy", "target", "cast", "nokick", "kick", "threat", "execute"), "overview"
-- (each in turn), or a table of states: target, cast, nokick, kick, important, threat, focus,
-- execute, quest, combo. A state shows only what its setting draws (a quest mark needs Quest Marks).
function NP.DrawSample(f, kind)
    if not SharedSettings(true) then return end
    local db = NP.TypeDB(f.kind, true, true)
    if kind == "overview" then
        f.cycleAt = f.cycleAt or 1
        if not f.cycling then
            f.cycling = true
            f.cycleElapsed = 0
            f:SetScript("OnUpdate", CycleTick)
        end
        kind = C.CYCLE[f.cycleAt]
    elseif f.cycling then
        f.cycling = nil
        f:SetScript("OnUpdate", nil)
    end
    local st = type(kind) == "table" and kind or C.VIEWS[kind] or C.VIEWS.enemy
    f.states = st
    -- a single view keeps the cast bar on show whenever it's on
    local showCast = st.cast or (type(kind) ~= "table" and db.castbar)
    local p = f.plates[1]
    if not p then
        p = NP.Build(f, true)
        f.plates[1] = p
    end
    p.kind, p.tdb = db.kind, db
    NP.Layout(p)
    p.holder:SetParent(f)
    p.holder:ClearAllPoints()
    p.holder:SetAllPoints(f)
    p.holder:SetAlpha(1)
    p.rangeAlphaNow = 1
    p.holder:Show()
    p.root:ClearAllPoints()
    -- (room above for the aura lines the preview draws)
    local function Lines(on, size, max)
        if not on then return 0 end
        local lines = math.ceil(NP.AuraCount(p, db, size, max) / NP.AuraPerLine(p, db, size))
        local look = AuraLook(size, on == "debuff", db)
        return lines * ((look and look.cellHeight or size) + C.AURA_GAP)
    end
    local dLines = Lines(db.debuffs ~= "off" and "debuff", db.debuffSize, db.debuffMax)
    local bLines = Lines(db.buffs ~= "off" and "buff", db.buffSize, db.buffMax)
    -- (stacked rows: one above the other)
    local top = 12 + (NP.AuraStack(db) and (dLines + bLines) or math_max(dLines, bLines)) + (p.nameAboveLift or 0)
    p.root:SetPoint("TOP", f, "TOP", 0, -top)
    p.root:Show()
    -- sample values
    local share = (st.execute and 0.15) or f.demoShare or (st.threat and 0.64) or 0.72
    p.health:SetMinMaxValues(0, 1)
    p.health:SetValue(share)
    if UF and UF.SampleDamageTrail then UF.SampleDamageTrail(p.trail, share, db.damageTrail) end
    if UF and UF.BarLookUpdate then UF.BarLookUpdate(p.health, nil, false) end
    p.heal:SetMinMaxValues(0, 1); p.heal:SetValue(0.08)
    p.absorb:SetMinMaxValues(0, 1); p.absorb:SetValue(0)
    local hostile = NP.Color("hostile", true)
    local r, g, b = hostile[1], hostile[2], hostile[3]
    -- threat: the warning state for your role (damage / healer: it's on you; tank: you lost it), so
    -- Threat Glow, Aggro Flash and Threat Scale show with it
    -- (shown whenever the preview asks for it: Colour by Threat may still be off while you look at its options)
    local role = pendingSettings and pendingSettings.role or state.role
    local threatKey = st.threat and (role == "tank" and "lost" or "aggro") or nil
    if threatKey then
        local c = NP.Color(threatKey, true)
        r, g, b = c[1], c[2], c[3]
    elseif st.focus and db.colorFocus then
        local c = NP.Color("focus", true)
        r, g, b = c[1], c[2], c[3]
    elseif db.colorElite then
        local c = NP.Color("elite", true)   -- (the sample is an elite)
        r, g, b = c[1], c[2], c[3]
    elseif db.healthColor == "health" and UF and UF.SampleHealthColor then
        r, g, b = UF.SampleHealthColor({ healthColor = "health" }, share, r, g, b)
    end
    if C.FRIENDLY[db.kind] then local c = NP.Color("friendly", true) r, g, b = c[1], c[2], c[3] end
    NP.BarColor(p, r, g, b)
    -- the execute tint below its threshold
    p.execTint:SetAlpha((p.execAt and share < p.execAt) and 1 or 0)
    local color = GetQuestDifficultyColor and GetQuestDifficultyColor(12) or { r = 1, g = 0.82, b = 0 }
    if p.levelFollow and p.levelAfter then
        p.name:SetFormattedText("%s |cff%02x%02x%02x12|r", L["Forest Spider"], color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5)
    elseif p.levelFollow then
        p.name:SetFormattedText("|cff%02x%02x%02x12|r %s", color.r * 255 + 0.5, color.g * 255 + 0.5, color.b * 255 + 0.5, L["Forest Spider"])
    else
        p.name:SetText(L["Forest Spider"])
    end
    p.name:SetTextColor(1, 1, 1)
    -- players: a player's name in your class colour
    -- (the friendly sample is a player: you, in your class colour)
    if db.kind == "friendlyPlayer" then
        local _, class = UnitClass("player")
        local cc = class and C_ClassColor.GetClassColor(class)
        -- (Full Name in Bar Text, or Show Full Name on a Name Only plate: your surname too)
        p.name:SetText(ns.UnitDisplayName("player", nil, p.nameFull or false))
        -- (as the real plates: the class colour only on a Name Only plate)
        if cc and p.nameOnly then p.name:SetTextColor(cc:GetRGB()) end
    end
    -- Name Colour on the sample (a hostile spider, or you on the friendly types)
    do
        local mode = NP.NameColorMode(db)
        local you = db.kind == "friendlyPlayer"
        local reaction = NP.Color(C.FRIENDLY[db.kind] and "friendly" or "hostile", true)
        local nr, ng, nb
        if mode == "bar" then nr, ng, nb = p.barR, p.barG, p.barB
        elseif mode == "reaction" then nr, ng, nb = reaction[1], reaction[2], reaction[3]
        elseif mode == "class" then
            local _, class = UnitClass("player")
            local cc = you and class and C_ClassColor.GetClassColor(class)
            if cc then nr, ng, nb = cc:GetRGB() else nr, ng, nb = reaction[1], reaction[2], reaction[3] end
        end
        if nr ~= nil then NP.SetNameRGB(p, db, mode, you, nr, ng, nb) end
    end
    p.sampleName = (db.kind == "friendlyPlayer") and ns.UnitDisplayName("player", nil, BT.FullOf(p.aboveKind)) or L["Forest Spider"]
    NP.UpdateNameAbove(p)
    local questOn = NP.QuestOn(true) and (st.quest or type(kind) ~= "table")
    local questIcon, questProgress = NP.QuestParts(p)
    NP.SetQuestArt(p, "monster")   -- (the sample spider is one to kill)
    p.quest:SetShown(questOn and questIcon)
    p.questText:SetText("3/8")
    p.questText:SetShown(questOn and questProgress)
    NP.PlaceSides(p)
    p.level:SetText("12")
    p.level:SetTextColor(color.r, color.g, color.b)
    if NP.PlayerKind(p.kind) then
        -- (Faction Icon: your own faction's crest on the sample)
        NP.PaintFaction(p.elite, db.factionIcon and not p.nameOnly and UnitFactionGroup("player") or nil)
        -- (Class Icon: your own class on the sample)
        NP.PaintClassIcon(p, (select(2, UnitClass("player"))))
    else
        if C_Texture.GetAtlasInfo(C.ELITE_GOLD) then p.elite:SetAtlas(C.ELITE_GOLD) end
        p.elite:SetShown(db.rarityIcon ~= false and not p.nameOnly and not C.NO_RARITY[p.kind])
    end
    if p.textOn then
        local src = { cur = math_floor(share * 1840), max = 1840, percent = share * 100, lost = math_floor((1 - share) * 1840) }
        BT.FillAll(p.texts, p.slots, src)
        p.textHolder:SetAlpha(1)
    end
    p.sampleTarget = st.target or false
    p.targetShown, p.softShown, p.interactShown = nil, nil, nil
    p.scaleNow = nil
    p.threatRGB = threatKey and { r, g, b } or nil
    -- (no Aggro Flash on a Name Only plate, as on the live ones)
    if threatKey and db.aggroFlash and not p.nameOnly then
        if not p.flashAnim:IsPlaying() then NP.Flash(p) end
    else
        p.flashAnim:Stop()
    end
    p.threatKey = threatKey
    NP.UpdateTarget(p)
    -- the cast bar
    local cast = p.cast
    if cast then
        if db.castbar and showCast then
            cast:SetMinMaxValues(0, 1)
            cast:SetValue(0.55)
            cast.Text:SetText(L["Shadow Bolt"])
            cast.Time:SetText("1.2")
            cast.Icon:SetTexture("Interface\\Icons\\Spell_Shadow_ShadowBolt")
            local nokick = st.nokick
            local c = NP.Color(nokick and "castNoInterrupt" or (st.kick and db.kickReady and "kickReady") or "cast", true)
            cast:GetStatusBarTexture():SetAlpha(1)
            cast:SetStatusBarColor(c[1], c[2], c[3])
            cast.shield:SetAlpha(nokick and 1 or 0)
            -- Highlight Important Casts: the glow, pulsing as it would
            cast.important:SetAlpha((st.important and db.castImportant) and 1 or 0)
            -- Kick Ready Mark: your interrupt ready a quarter of the cast from now
            if db.castKickMark then
                cast.kickNow:SetReverseFill(false)
                cast.kickWait:SetReverseFill(false)
                cast.kickNow:SetMinMaxValues(0, 1)
                cast.kickWait:SetMinMaxValues(0, 1)
                cast.kickNow:SetValue(0.55)
                cast.kickWait:SetValue(0.25)
                NP.PlaceKickMark(cast, false)
                cast.kickClip:SetAlpha(1)
                cast.kickClip:Show()
            else
                cast.kickClip:Hide()
            end
            -- Flash When Targeted
            if st.targeted and db.castTargetedFlash then
                cast.targeted:SetAlpha(1)
                cast.targetedPulse:Play()
            else
                cast.targeted:SetAlpha(0)
                cast.targetedPulse:Stop()
            end
            if db.castTarget then
                cast.target:SetText(UnitName("player"))
                local _, class = UnitClass("player")
                local cc = class and C_ClassColor.GetClassColor(class)
                if cc then cast.target:SetTextColor(cc:GetRGB()) end
                cast.target:Show()
            else
                cast.target:Hide()
            end
            cast:Show()
        else
            cast:Hide()
        end
    end
    -- combo points under the plate (below the cast bar while it shows), 3 of 5, as the live ones
    NP.PlaceBelow(p)
    -- (the unit type's own Combo Points too, and never on a Name Only plate: NP.ComboAllowed)
    local shared = SharedSettings(true)
    local comboOn = shared and shared.comboPoints
        and db.combo ~= false and not p.nameOnly
        and (st.combo or type(kind) ~= "table")
    p.sampleCombo = p.sampleCombo or {}
    local gemSize = 14 * (NP.ComboScale and NP.ComboScale(db.width, db.comboScale) or 1)
    local step = ns.ComboPointStep and ns.ComboPointStep(gemSize) or gemSize + 2
    for i = 1, 5 do
        local gem = p.sampleCombo[i]
        if comboOn and not gem and ns.CreateComboPoint then
            gem = ns.CreateComboPoint(p.overlay, i, gemSize)
            p.sampleCombo[i] = gem
        end
        if gem then
            gem:ClearAllPoints()
            if ns.SizeComboPoint then ns.SizeComboPoint(gem, gemSize) end
            gem:SetPoint("TOP", p.below, "BOTTOM", (i - 3) * step, -4)
            if comboOn then
                if ns.SetComboPoint then ns.SetComboPoint(gem, 3, false) end
                gem:Show()
            else
                gem:Hide()
            end
        end
    end
    NP.SampleAuras(p, db)
    if f.clickable then PlaceHits(p) end
    local castRoom = (cast and db.castbar and showCast) and (db.castHeight + C.CAST_GAP + 16) or 0
    -- (room for the quest mark and its progress on one side, crowd control or defensives on both)
    local w = db.width + 2 * (db.ccSize + db.height + 16) + 40 + (questOn and 40 or 0)
    local h = top + db.height + 8 + castRoom + 6 + (comboOn and 22 or 0)
    f:SetSize(w, h)
    return w, h
end

-- Bar Effects in the preview: a hit (or a heal back up once low), as a live plate takes it, so
-- Animations glides, the Damage Trail holds then shrinks, and the Edge Glow flashes
function NP.SampleHit(f)
    local p = f.plates and f.plates[1]
    local db = SharedSettings(true)
    if not (p and db and p.health:IsVisible()) or (f.states and f.states.execute) then return end
    local before = f.demoShare or 0.72
    local after = before - 0.16
    if after < 0.3 then after = 0.9 end
    f.demoShare = after
    ns.SetBarValue(p.health, after, db.smoothBars)
    local trail = p.trail
    if trail then
        if db.damageTrail and after < before then
            trail:SetMinMaxValues(0, 1)
            trail:SetValue(before)
            trail:Show()
            C_Timer.After(UF and UF.TRAIL_DELAY or 0.4, function()
                if trail:IsShown() then ns.SetBarValue(trail, after, true) end
            end)
        elseif db.damageTrail then
            trail:SetValue(after)
        else
            trail:Hide()
        end
    end
    local look = p.health.fuiLook
    if look and look.edgeClip:IsShown() then
        look.pulse:Stop()
        look.pulse:Play()
    end
    if p.textOn then
        BT.FillAll(p.texts, p.slots, { cur = math_floor(after * 1840), max = 1840, percent = after * 100, lost = math_floor((1 - after) * 1840) })
    end
    p.execTint:SetAlpha((p.execAt and after < p.execAt) and 1 or 0)
end

--------------------------------------------------
-- 10. CVARS, DIAGNOSTICS, REFRESH, INIT
--------------------------------------------------
function NP.SetCVar(name, on)
    if InCombatLockdown() then return end
    SetCVar(name, on and "1" or "0")
end

-- Test on Plates (the preview strip's button): for 20 seconds every plate FlareUI draws shows a
-- looping sample cast; every second one is an important cast, every third one you can't interrupt
C.TEST_SECONDS, C.TEST_LOOP = 20, 2.5
-- kind: the type every plate shows while the test runs (the one picked in the settings)
function NP.TestMode(on, kind, endless)
    if on == nil then on = not NP.testing end
    if not on then
        local was = NP.testKind
        NP.testing, NP.testKind = nil, nil
        if NP.testTicker then NP.testTicker:Cancel() NP.testTicker = nil end
        -- the test's sample combo points go
        for _, p in ipairs(pool) do
            for _, gem in ipairs(p.testCombo or {}) do gem:Hide() end
            for _, icon in ipairs(p.sampleIcons or {}) do icon:Hide() end
            p.testIcons, p.testAuras = nil, nil
        end
        if was then NP:Refresh() else for _, p in pairs(byPlate) do NP.UpdateAll(p) end end
        return
    end
    -- (endless: runs until stopped, the settings' Stop Testing button)
    NP.testing = endless and math.huge or GetTime() + C.TEST_SECONDS
    if kind ~= NP.testKind then
        NP.testKind = kind
        for _, p in ipairs(pool) do p.testIcons, p.testAuras = nil, nil end
        NP:Refresh()
    end
    if not NP.testTicker then NP.testTicker = C_Timer.NewTicker(0.05, NP.TestTick) end
end
function NP.TestTick()
    local db = SharedSettings()
    if not NP.testing or GetTime() > NP.testing or not db then
        NP.TestMode(false)
        if ns.NameplatesPinned then ns.NameplatesPinned.Draw() end
        return
    end
    local share = (GetTime() % C.TEST_LOOP) / C.TEST_LOOP
    local n = 0
    for _, p in pairs(byPlate) do
        n = n + 1
        local cast = p.cast
        local tdb = PDB(p)
        if cast and tdb.castbar and not p.nameOnly then
            if UF and UF.EndCastFlash then UF.EndCastFlash(cast) end
            cast:SetMinMaxValues(0, 1)
            cast:SetValue(share)
            cast.Text:SetText(L["Shadow Bolt"])
            cast.Icon:SetTexture("Interface\\Icons\\Spell_Shadow_ShadowBolt")
            local nokick = n % 3 == 0
            local c = NP.Color(nokick and "castNoInterrupt" or "cast")
            cast:GetStatusBarTexture():SetVertexColor(1, 1, 1)
            cast:SetStatusBarColor(c[1], c[2], c[3])
            cast.shield:SetAlpha(nokick and 1 or 0)
            cast.important:SetAlpha((n % 2 == 0 and tdb.castImportant) and 1 or 0)
            cast.target:SetShown(false)
            if not cast:IsShown() then cast:Show() end
        end
        NP.TestIcons(p, tdb, n)
    end
end

-- the test shows every icon the type's settings draw: the rarity dragon (elite and rare in turn), the
-- quest mark and its progress, combo points under the plate, and sample auras, crowd control and
-- defensives in place of the unit's own (kept up on each tick: the plate's own updates hide them)
function NP.TestIcons(p, tdb, n)
    if p.nameOnly then
        for _, icon in ipairs(p.sampleIcons or {}) do icon:Hide() end
        p.testAuras = nil
        -- the quest mark right of the name
        local icon, progress = NP.QuestParts(p)
        NP.SetQuestArt(p, "monster")
        p.quest:SetShown(icon)
        if p.questText:GetText() ~= "3/8" then p.questText:SetText("3/8") end
        p.questText:SetShown(progress)
        if icon or progress then NP.PlaceNameOnlyQuest(p, icon) end
        return
    end
    if NP.PlayerKind(p.kind) then
        if tdb.factionIcon then NP.PaintFaction(p.elite, (n or 1) % 2 == 0 and "Horde" or "Alliance") end
    elseif tdb.rarityIcon ~= false and not C.NO_RARITY[p.kind] then
        local atlas = (n or 1) % 2 == 0 and C.ELITE_SILVER or C.ELITE_GOLD
        if C_Texture.GetAtlasInfo(atlas) then p.elite:SetAtlas(atlas) end
        p.elite:Show()
    end
    -- (made out of combat only, as the combo points; drawn once, again after a layout: LayoutAuras)
    if not p.sampleIcons and not InCombatLockdown() then p.sampleIcons = {} end
    if p.sampleIcons then
        if p.auras then for _, entry in pairs(p.auras) do entry.container:Hide() end end
        if not p.testAuras and not InCombatLockdown() then
            p.testAuras = true
            NP.SampleAuras(p, tdb)
        end
    end
    local questOn = NP.QuestOn()
    if questOn then
        -- (the plate's own quest check may have hidden them since the last tick: shown again, the
        -- side auras move back out past them)
        local icon, progress = NP.QuestParts(p)
        local changed = NP.SetQuestArt(p, "monster") or p.quest:IsShown() ~= icon or p.questText:IsShown() ~= progress
        p.quest:SetShown(icon)
        if p.questText:GetText() ~= "3/8" then p.questText:SetText("3/8") end
        p.questText:SetShown(progress)
        if changed and p.testIcons then NP.PlaceSides(p) end
    end
    local shared = SharedSettings()
    local comboOn = shared and shared.comboPoints and ns.CreateComboPoint and PDB(p).combo ~= false and not p.nameOnly
    -- (made out of combat only: frames made on a nameplate in a fight come out forbidden)
    if comboOn and not p.testCombo and not InCombatLockdown() then
        p.testCombo = {}
        for i = 1, 5 do p.testCombo[i] = ns.CreateComboPoint(p.overlay, i, 14) end
    end
    if not p.testIcons then
        -- once per test: placed, and set to 3 of 5
        p.testIcons = true
        if questOn then NP.PlaceSides(p) end
        local gemSize = 14 * (NP.ComboScale and NP.ComboScale(PDB(p).width, PDB(p).comboScale) or 1)
        local step = ns.ComboPointStep and ns.ComboPointStep(gemSize) or 16
        for i, gem in ipairs(p.testCombo or {}) do
            gem:ClearAllPoints()
            if ns.SizeComboPoint then ns.SizeComboPoint(gem, gemSize) end
            gem:SetPoint("TOP", p.below, "BOTTOM", (i - 3) * step, -4)
            if ns.SetComboPoint then ns.SetComboPoint(gem, 3, false) end
        end
    end
    for _, gem in ipairs(p.testCombo or {}) do gem:SetShown(comboOn and true or false) end
end

-- /fui plates
function NP.Report()
    local db = DB()
    local onPlates, mine = 0, 0
    for _ in ipairs(C_NamePlate.GetNamePlates()) do onPlates = onPlates + 1 end
    for _ in pairs(byPlate) do mine = mine + 1 end
    local lines = {
        "|cffffd100FlareUI Nameplates|r",
        ("Module: %s%s"):format(db and db.enabled and "on" or "off", NP.standDown and " (standing down: another nameplate addon)" or ""),
        ("Plates now: %d from the game, %d drawn by FlareUI, %d spare"):format(onPlates, mine, #spare),
        ("Since login: %d drawn, %d left to Blizzard (forbidden), %d (hidden unit), %d (none spare), %d failed"):format(
            stats.claimed, stats.forbidden, stats.secret, stats.given, stats.failed),
        ("Kept on their game plate: %d of %d drawn"):format(stats.stayed, stats.claimed),
        ("Enemy plates: %s, friendly players: %s, always: %s"):format(tostring(GetCVarBool("nameplateShowEnemies")),
            tostring(GetCVarBool("nameplateShowFriendlyPlayers")), tostring(GetCVarBool("nameplateShowAll"))),
        ("Role: %s"):format(state.role),
    }
    if stats.lastError then lines[#lines + 1] = "Last error: " .. tostring(stats.lastError) end
    for _, line in ipairs(lines) do print(line) end
end

-- The game plate's box (stacking and clicks) sized to our plate: the bar, its border and the name
-- above, with a little room to click. Blizzard's friendly plates share the box (the game has one size
-- for all); Blizzard builds them up from the box's bottom, so a shorter box leaves them as they look.
-- Refused in a fight: done when it ends.
-- Written only when the size changed: the game keeps the size it was given, and every
-- write makes it lay its plates out again. force: the game has just put its own size back (its option
-- CVars, the aura CVars, a display change: NP.WatchSize), so ours goes on again. Never from inside
-- Blizzard's own size update: SetNamePlateSize is known to disturb Edit Mode on Forever ("breaks Edit
-- Mode"), so no hook on NamePlateDriverFrame.UpdateNamePlateSize calls it.
C.CLICK_ROOM = 4
function NP.ApplySize(force)
    if not NP.ready or NP.standDown then return end
    if InCombatLockdown() then state.sizePending = force and "force" or state.sizePending or true return end
    force = force or state.sizePending == "force"
    state.sizePending = nil
    local w, h = NP.BoxSize()
    if not force and w == state.ourW and h == state.ourH then return end
    if force then NP.NoteBlizzardSize() end   -- (the game's own, for standing down)
    if pcall(C_NamePlate.SetNamePlateSize, w, h) then
        state.ourW, state.ourH = w, h
        NP.SizeStacks()
    end
end
function NP.BoxSize()
    local db = NP.TypeDB("enemyNpc", true)
    local _, _, pad = NP.Edge(db)
    return db.width + 2 * pad + 2 * C.CLICK_ROOM, db.height + 2 * pad + 2 * C.CLICK_ROOM
end

-- STACKING BOX. With Stacking Nameplates the game spaces plates by what is drawn on each, unless a plate is
-- given a frame to measure (SetStackingBoundsFrame): then only that frame. Ours is one plain frame per game
-- plate, the size of the plate's box (NP.ApplySize) and fixed in its middle, holding one see-through texture
-- (the game measures what is drawn, not the frame's size). Never moved, emptied or hidden while in use, and
-- not scaled or resized with the plate's parts: a box that changed made the game space the plates again.
-- Made at login (frames made on a nameplate in a fight come out forbidden), then kept on its game plate for
-- good. (Blizzard's NamePlateScriptBaseMixin, which has an empty SetStackingBoundsFrame, is only on the
-- settings preview's plate; the game's plates carry the game's own method.)
NP.stack = { spare = {}, of = setmetatable({}, { __mode = "k" }) }
function NP.NewStack()
    local f = CreateFrame("Frame", nil, hidden)
    local t = f:CreateTexture(nil, "BACKGROUND")
    t:SetColorTexture(0, 0, 0, 0)
    t:SetAllPoints(f)
    return f
end
function NP.BuildStacks()
    local S = NP.stack
    for _ = #S.spare + 1, C.POOL do S.spare[#S.spare + 1] = NP.NewStack() end
end
function NP.SizeStack(f)
    local w, h = state.ourW, state.ourH
    if not w then w, h = NP.BoxSize() end
    if f.w ~= w or f.h ~= h then
        f.w, f.h = w, h
        f:SetSize(w, h)
    end
end
function NP.SizeStacks()
    for _, f in pairs(NP.stack.of) do NP.SizeStack(f) end
end
-- the game plate's stacking box, put on it the first time
function NP.StackOn(plate)
    local S = NP.stack
    local f = S.of[plate]
    if f then return f end
    -- (more game plates than boxes made: one more, as each is kept for its game plate)
    f = table.remove(S.spare) or NP.NewStack()
    S.of[plate] = f
    f:SetParent(plate)
    f:ClearAllPoints()
    f:SetPoint("CENTER", plate, "CENTER")
    NP.SizeStack(f)
    f:Show()
    pcall(plate.SetStackingBoundsFrame, plate, f)
    return f
end
-- standing down: each game plate measures itself again, as with no box given, and the boxes come home
function NP.StacksOff()
    local S = NP.stack
    for plate, f in pairs(S.of) do
        if not plate:IsForbidden() then pcall(plate.SetStackingBoundsFrame, plate, plate) end
        f:SetParent(hidden)
        f:ClearAllPoints()
        S.of[plate] = nil
        S.spare[#S.spare + 1] = f
    end
end
function NP.NoteBlizzardSize()
    local ok, w, h = pcall(C_NamePlate.GetNamePlateSize)
    if ok and type(w) == "number" and type(h) == "number" and not (w == state.ourW and h == state.ourH) then
        state.blizzW, state.blizzH = w, h
    end
end

-- When the game puts its own plate size back (Blizzard_NamePlates: its option CVars, the aura scale and
-- debuff padding CVars, DISPLAY_SIZE_CHANGED and VARIABLES_LOADED run UpdateNamePlateOptions /
-- UpdateNamePlateSize), ours goes on again a frame later, after Blizzard's own handler.
-- A UI scale change only needs ours checked.
C.SIZE_CVARS = { nameplateaurascale = true, nameplatedebuffpadding = true }
function NP.SizeEvent(event, name)
    if NP.standDown then return end
    if event == "UI_SCALE_CHANGED" then NP.ApplySize() return end
    if event == "CVAR_UPDATE" then
        if type(name) ~= "string" then return end
        local driver = _G.NamePlateDriverFrame
        local lower = name:lower()
        local mine = C.SIZE_CVARS[lower]
        if not mine and driver and type(driver.optionCVars) == "table" then
            for option in pairs(driver.optionCVars) do
                if type(option) == "string" and option:lower() == lower then mine = true break end
            end
        end
        if not mine then return end
    end
    -- (a burst of these in one frame: one write after it)
    if state.sizeQueued then return end
    state.sizeQueued = true
    C_Timer.After(0, function()
        state.sizeQueued = nil
        NP.ApplySize(true)
    end)
end
function NP.WatchSize()
    if state.sizeWatch then return end
    state.sizeWatch = CreateFrame("Frame")
    for _, event in ipairs({ "CVAR_UPDATE", "DISPLAY_SIZE_CHANGED", "VARIABLES_LOADED", "UI_SCALE_CHANGED" }) do
        state.sizeWatch:RegisterEvent(event)
    end
    state.sizeWatch:SetScript("OnEvent", function(_, event, name) NP.SizeEvent(event, name) end)
end

-- A settings change: every plate comes off its nameplate, is laid out while parked (a plate on a
-- nameplate can't be measured under addon restrictions), and the sync pass puts them back
function NP.ApplyPlateSettings()
    local held = {}
    for _, p in pairs(byPlate) do held[#held + 1] = p end
    for _, p in ipairs(held) do Release(p) end
    for _, p in ipairs(pool) do
        -- A parked plate may still point into the profile that was active in combat.
        if p.tdb then p.tdb = NP.TypeDB(p.tdb.kind, true) end
        local ok, err = pcall(NP.Layout, p)
        if not ok then ns.LogError("Nameplates Layout", err) end
    end
    NP.ApplySize()
    NP.PinZoom()   -- (the game settings FlareUI sets: out of a fight only)
    NP.Sync()
end

local function CachePendingSettings()
    pendingSettings = CacheSettings(pendingSettings)
    if pendingSettings then pendingSettings.role = PendingRole(SharedSettings()) end
end

function NP:Refresh()
    if not NP.ready then return end
    -- (Kick Ready may have just been picked: the interrupts' state read now, UnitFrames.lua KICK.Wanted)
    local kick = UF and UF.KICK
    if kick and next(kick.known) and UF.kickPlates and UF.kickPlates() then pcall(kick.Refresh, false) end
    if pendingSettings then
        CachePendingSettings()
        return
    end
    settings = CacheSettings(settings)
    NP.ApplyPlateSettings()
    if NP.ApplyCombo then NP.ApplyCombo() end
    if NP.ApplyLevelBox then NP.ApplyLevelBox() end
end

-- The game's own plate zoom (distance, larger plates) is set to 1 while the module is on, and its target zoom to
-- what Target Scale needs on top of Not Targeted Scale (NP.EngineTargetScale), so those two are the only zoom, and its fades with distance and for plates that aren't your
-- target are off, so Out of Range, Out of Sight and the target options are the only ones. Each setting is backed up first and put back when the module is off
-- (at the next login: ShouldLoad runs either way) or stands down.
C.ZOOM_CVARS = { "nameplateSelectedScale", "nameplateMinScale", "nameplateMaxScale", "nameplateLargerScale",
    "nameplateMinAlpha", "nameplateMaxAlpha", "nameplateSelectedAlpha", "nameplateNotSelectedAlpha" }
-- What each is set to when not 1. Not Targeted opacity: -1 switches the game's override off (Forever's default,
-- as on Retail). Any other value REPLACES Out of Sight on every plate but your target's while you have one, so
-- plates behind walls show in full (a known engine bug).
C.ZOOM_VALUES = { nameplateNotSelectedAlpha = "-1" }
C.MOTION_SPEED = 1.5
-- Keep Target on Screen: the game's own setting (its name differs between game versions)
C.CLAMP_CVARS = { "nameplateTargetRadialPosition", "clampTargetNameplateToScreen" }
function NP.ClampCVar()
    for _, name in ipairs(C.CLAMP_CVARS) do
        if C_CVar.GetCVar(name) ~= nil then return name end
    end
end
-- The game settings FlareUI sets while the module is on: the plate zoom at 1, Out of Sight opacity
-- (once picked) and Keep Target on Screen. Each is backed up first and put back when FlareUI stops
-- setting it (the setting turned off, the module off at the next login, or standing down).
-- Target Scale through the game's own target zoom (the game animates it, no Lua per frame). The
-- target plate keeps Not Targeted Scale in Lua, as the others, so the game's zoom is the ratio of the two.
function NP.EngineTargetScale(db)
    local target, other = tonumber(db and db.targetScale) or 1, tonumber(db and db.notTargetScale) or 1
    if other <= 0 then other = 1 end
    return target / other
end
function NP.PinZoom()
    -- (once the game has loaded its own settings: a backup taken before could be a default)
    if NP.HoldForSettings("pin", NP.PinZoom) then return end
    if InCombatLockdown() or not (ns.db and ns.db.global) then return end
    local db = SharedSettings() or {}
    local want = {}
    for _, name in ipairs(C.ZOOM_CVARS) do want[name] = C.ZOOM_VALUES[name] or "1" end
    want.nameplateSelectedScale = string.format("%.3f", NP.EngineTargetScale(db))
    -- stacking plates slide into place at C.MOTION_SPEED times the game's default speed (the game moves them:
    -- no Lua per frame)
    local motion = C_CVar.GetCVarDefault and tonumber(C_CVar.GetCVarDefault("nameplateMotionSpeed"))
    if motion and motion > 0 then want.nameplateMotionSpeed = string.format("%.4g", motion * C.MOTION_SPEED) end
    if db.obscuredAlpha then want.nameplateOccludedAlphaMult = string.format("%.2f", db.obscuredAlpha) end
    local clamp = NP.ClampCVar()
    if clamp and db.clampTarget then want[clamp] = "1" end
    local global, char = NP.ZoomBackups()
    for name, value in pairs(want) do
        local now = C_CVar.GetCVar(name)
        if now ~= nil then
            local backup = NP.ZoomBackupFor(name, global, char)
            if backup[name] == nil then backup[name] = now end
            if tonumber(now) ~= tonumber(value) then pcall(SetCVar, name, value) end
        end
    end
    -- no longer set by FlareUI: back as it was
    for _, backup in ipairs({ global, char }) do
        for name, value in pairs(backup) do
            if want[name] == nil then
                if C_CVar.GetCVar(name) ~= nil then pcall(SetCVar, name, value) end
                backup[name] = nil
            end
        end
    end
end
-- The zoom backups: a setting the game saves per character is backed up per character (so one character's
-- value is never put back on another), the rest account-wide
function NP.ZoomBackups()
    local global, char = ns.db.global, ns.CharDB()
    global.nameplateZoomBackup = global.nameplateZoomBackup or {}
    char.nameplateZoomBackup = char.nameplateZoomBackup or {}
    return global.nameplateZoomBackup, char.nameplateZoomBackup
end
function NP.ZoomBackupFor(name, global, char)
    local perCharacter = ns.Tweaks and ns.Tweaks.SavedPerCharacter and ns.Tweaks.SavedPerCharacter(name)
    if not perCharacter then return global end
    -- a value backed up account-wide before moves to this character
    if global[name] ~= nil and char[name] == nil then char[name] = global[name] end
    global[name] = nil
    return char
end
-- a Blizzard setting written before the game loads its own is overwritten: held until then, once
-- per kind however often it is asked for (Core.lua ns.AfterSettingsLoaded)
C.HELD = {}
function NP.HoldForSettings(kind, fn)
    if not ns.AfterSettingsLoaded or ns.SettingsReady() then return false end
    if not C.HELD[kind] then
        C.HELD[kind] = true
        ns.AfterSettingsLoaded(function() C.HELD[kind] = nil fn() end)
    end
    return true
end
function NP.RestoreZoom()
    if NP.HoldForSettings("restore", NP.RestoreZoom) then return end
    if not (ns.db and ns.db.global) or InCombatLockdown() then return end
    local global, char = NP.ZoomBackups()
    for _, backup in ipairs({ global, char }) do
        for name, value in pairs(backup) do
            if C_CVar.GetCVar(name) ~= nil then pcall(SetCVar, name, value) end
            backup[name] = nil
        end
    end
end

-- Minion split from Minor: each profile's Minor setup is copied to Minion once, and Minion joins
-- every Show Whole Plate list Minor is on, so nothing anyone set changes
C.WHOLE_LISTS = { "combatPlates", "fightingPlates", "outsidePlates" }
function NP.SplitMinions(db)
    if not db or db.minionSplitV1 then return end
    db.minionSplitV1 = true
    local t = rawget(db, "types")
    if type(t) == "table" and type(t.minor) == "table" and t.minion == nil then t.minion = Copy(t.minor) end
    for _, key in ipairs(C.WHOLE_LISTS) do
        local v = rawget(db, key)
        if type(v) == "string" and ("," .. v .. ","):find(",minor,", 1, true) and not ("," .. v .. ","):find(",minion,", 1, true) then
            db[key] = v .. ",minion"
        end
    end
end
-- Friendly Minions split from Minion (Minion is Enemy Minions now): a profile that has its own
-- Minion setup gets it copied to Friendly Minions once, so a friendly pet looks as it did; Friendly Minions
-- joins every Show Whole Plate list Minion is on. With no Minion setup it starts on its own defaults.
function NP.SplitFriendlyMinions(db)
    if not db or db.friendlyMinionSplitV1 then return end
    db.friendlyMinionSplitV1 = true
    local t = rawget(db, "types")
    if type(t) == "table" and type(t.minion) == "table" and t.friendlyMinion == nil then
        t.friendlyMinion = Copy(t.minion)
        -- (on no preset of its own, Minion was on Full: keep that, not Friendly Minions' Name Only)
        if t.friendlyMinion.preset == nil then t.friendlyMinion.preset = C.DEFAULT_PRESET.minion end
    end
    for _, key in ipairs(C.WHOLE_LISTS) do
        local v = rawget(db, key)
        if type(v) == "string" and ("," .. v .. ","):find(",minion,", 1, true) and not ("," .. v .. ","):find(",friendlyMinion,", 1, true) then
            db[key] = v .. ",friendlyMinion"
        end
    end
end
local function MigrateProfile()
    local db = DB()
    -- text slots saved by the first version kept the Left slot empty; they start over once
    if db and db.barText and not db.textV2 then db.barText = nil end
    if db then db.textV2 = true end
    -- Friendly Plates (Blizzard / FlareUI) became the Friendly type's Plate
    if db and rawget(db, "friendly") == "flareui" then NP.TypeStore("friendly").plate = "bar" end
    if db then db.friendly = nil end
    -- Enemy and Friendly split again into players and NPCs (each side keeps the one setup it
    -- had, copied to both); Minions went into Minor (Minor's setup stays). Once per profile.
    if db and not db.typesV3 then
        db.typesV3 = true
        local t = db.types
        if t then
            local function Split(from, player, npc)
                local own = t[from]
                if own then
                    t[player] = t[player] or Copy(own)
                    t[npc] = t[npc] or Copy(own)
                end
                t[from] = nil
            end
            Split("enemy", "enemyPlayer", "enemyNpc")
            Split("friendly", "friendlyPlayer", "friendlyNpc")
            t.minion = nil
        end
        if type(db.combatPlates) == "string" and db.combatPlates ~= "none" then
            local MAP = { enemy = "enemyPlayer,enemyNpc", friendly = "friendlyPlayer,friendlyNpc", minion = "minor", minor = "minor" }
            local seen, out = {}, {}
            for token in db.combatPlates:gmatch("[^,]+") do
                for k in (MAP[token] or token):gmatch("[^,]+") do
                    if not seen[k] then seen[k] = true out[#out + 1] = k end
                end
            end
            db.combatPlates = #out > 0 and table.concat(out, ",") or "none"
        end
    end
    NP.SplitMinions(db)   -- (after typesV3, which drops the old Minion setup)
    NP.SplitFriendlyMinions(db)   -- (after the Minion split, which makes the Minion setup)
    -- Combo Points, Quest Objective and the In Combat plates were saved with Quality of Life. Once
    -- per profile (a Quality of Life import later on never reaches the plates). In Combat only worked with
    -- Quality of Life on: with it off nothing is carried over, so no one's plates start to hide.
    if db and not db.ownSwitches then
        db.ownSwitches = true
        local tw = ns.db.profile.tweaks
        if tw then
            if tw.nameplateCombo then db.comboPoints = true end
            if tw.nameplateQuest then db.questMarks = true end
            if tw.enabled then
                if tw.combatPlates then db.enemyInCombat = true end
                if tw.combatFriendly then db.friendlyInCombat = true end
            end
            for _, key in ipairs({ "nameplateCombo", "nameplateQuest", "combatPlates", "combatFriendly", "nameplateHideLevel",
                    "nameplateHideNames", "nameplateLevelName" }) do tw[key] = nil end
        end
    end
    NP.MigratePresets()
    -- the plates read the unit frames' Aura Swipe, Aura Timer and Timer Colour before they had
    -- their own: those values are saved here once as the old shared ones (C.WAS_SHARED), so every
    -- type's preset keeps them and no plate changes
    if db and not db.auraLookV1 then
        db.auraLookV1 = true
        local uf = ns.db.profile.unitframes or {}
        for _, key in ipairs({ "auraSwipe", "auraTimer", "auraTimerColor" }) do
            if uf[key] ~= nil and rawget(db, key) == nil then db[key] = uf[key] end
        end
    end
    -- Name Only plates have their own font: it starts as the Names font they used until now
    if db and not db.nameOnlyFontV1 then
        db.nameOnlyFontV1 = true
        if type(db.nameFont) == "table" then
            db.nameOnlyFont = type(db.nameOnlyFont) == "table" and db.nameOnlyFont or {}
            for key, value in pairs(db.nameFont) do db.nameOnlyFont[key] = Copy(value) end
        end
    end
    -- the Chevron and Hook arrows went (Chevron was the Yellow one turned)
    if db and (db.targetArrows == "chevron" or db.targetArrows == "hook") then db.targetArrows = "npe" end
    return db
end
NP.MigrateProfile = MigrateProfile

function NP:ProfileChanged()
    if not self.ready or self.standDown then return end
    MigrateProfile()
    if InCombatLockdown() then
        CachePendingSettings()
        -- The panel's AceDB callback can run before ours. Repaint an already open preview.
        RedrawOpenPreview()
    else
        pendingSettings = nil
        self:Refresh()
    end
end

function NP:ShouldLoad()
    local db = MigrateProfile()
    if not (db and db.enabled) then NP.RestoreZoom() return false end
    if not (K and BT and K.CreateCastBar) then return false end
    if NP.OtherAddon() then NP.standDown = true NP.RestoreZoom() return false end
    return true
end

-- the pool, all at once (their aura rows wait for their first layout: NP.EnsureAuras)
local function BuildPool()
    -- laid out for the types as they usually come, so the first ones need no layout as they appear
    local share = { "enemyNpc", "friendlyNpc", "enemyNpc", "friendlyPlayer", "enemyNpc", "minion", "enemyNpc", "enemyPlayer" }
    -- (none laid out in the login frame: after it, in the frame's time budget, NP.LayOutSpares. A plate claimed
    -- before its turn is laid out by the claim, as any spare of another type)
    local later = {}
    for i = 1, C.POOL do
        local p = NP.Build(hidden, false)
        p.kind = share[(i - 1) % #share + 1]
        p.tdb = NP.TypeDB(p.kind, true)
        if i <= C.POOL_AT_LOGIN then
            local ok, err = pcall(NP.Layout, p)
            if not ok then ns.LogError("Nameplates Layout", err) end
        else
            later[#later + 1] = p
        end
        pool[#pool + 1] = p
        spare[#spare + 1] = p
        p.inSpare = true
    end
    NP.sparesToLayOut = later
    if #later > 0 then C_Timer.After(0, NP.LayOutSpares) end
end
C.POOL_AT_LOGIN = 0
C.SPARES_PER_FRAME = 1   -- (a plate's layout is 10-35 ms at login: 4 a frame were 40-136 ms hitches)
function NP.LayOutSpares()
    local list, done = NP.sparesToLayOut, 0
    -- (the frame's shared time budget, ns.WorkLeft; C.SPARES_PER_FRAME only where no clock can be read)
    while #list > 0 and ns.WorkLeft(done, C.SPARES_PER_FRAME) do
        local p = table.remove(list, 1)
        -- (claimed meanwhile, or laid out by a settings change: nothing to do)
        if not p.unit and not p.laid then
            local ok, err = pcall(NP.Layout, p)
            if not ok then ns.LogError("Nameplates Layout", err) end
            done = done + 1
        end
    end
    if #list > 0 then C_Timer.After(0, NP.LayOutSpares) else NP.WarmStart() end
end

function NP:Init()
    if self.initialized then return end
    if InCombatLockdown() then
        -- a /reload in a fight: the plates are built when it ends
        self:RegisterEvent("PLAYER_REGEN_ENABLED", function()
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            self:Init()
        end)
        return
    end
    self.initialized = true
    -- Total RP 3 already up: take its plate data (end of this file)
    if _G.TRP3_Addon then C_Timer.After(0, function() NP.RP.Start() end) end
    settings = CacheSettings(settings)
    if K.HasAuraSupport then K.HasAuraSupport() end
    BuildPool()
    NP.BuildStacks()
    NP.ready = true
    NP.ListenAll(true)   -- (every plate's unit events, once: NP.Router)
    if ns.db.RegisterCallback then
        for _, event in ipairs({ "OnProfileChanged", "OnProfileCopied", "OnProfileReset" }) do
            ns.db.RegisterCallback(self, event, "ProfileChanged")
        end
    end
    -- Musician: out of a fight it swaps a friendly player's plate for its own name frame, which
    -- showed next to ours. Its API for nameplate addons turns that off, as its
    -- own nameplate-addon support does (NP.Claim hides a frame it already made)
    local musician = _G.Musician and _G.Musician.NamePlates
    if musician and musician.ForbidHideHealthBars then pcall(musician.ForbidHideHealthBars) end
    NP.PinZoom()
    NP.NoteBlizzardSize()
    NP.WatchSize()
    NP.ApplySize()
    pcall(NP.UpdateGroup)
    pcall(NP.UpdateRole)
    for _, event in ipairs(GLOBAL_EVENTS) do self:RegisterEvent(event, "OnEvent") end
    C_Timer.NewTicker(C.SYNC, NP.Sync)
    C_Timer.NewTicker(C.RANGE_STEP, NP.RangeTick)
    state.execAt = NP.ExecuteAt({ execute = "auto" })
    -- whether any plate type shows Kick Ready (UnitFrames.lua KICK.Wanted: the cooldown reads only then)
    UF.kickPlates = function()
        for _, kind in ipairs(C.KINDS) do
            local tdb = NP.TypeDB(kind, true)
            if tdb and (tdb.kickReady or tdb.castKickMark) then return true end
        end
        return false
    end
    -- Kick Ready: casts on screen take the new colour when your interrupt comes back or goes
    UF.onKickChanged = function()
        -- (per type: each plate checks its own)
        for _, p in pairs(byPlate) do
            local tdb = PDB(p)
            if (tdb.kickReady or tdb.castKickMark) and p.cast and p.cast:IsShown() and not p.cast.flashing then NP.QueuePlate(p, D.CAST) end
        end
    end
    NP.Sync()
    if NP.ApplyCombo then NP.ApplyCombo() end
    if NP.ApplyLevelBox then NP.ApplyLevelBox() end
end

--------------------------------------------------
-- TOTAL RP 3 (Apache-2.0). TRP3 builds each plate's roleplay text from the player's own TRP3
-- nameplate settings (names, titles, icons, the OOC marker, colours, hiding non-RP units, off in combat or
-- instances) and hands it to nameplate addons through its NamePlates module.
-- FlareUI subscribes while its plates are on and draws that text; with no data for a plate, the game name.
-- NP.RP.info[unitToken] = TRP3's display info for that plate.
--------------------------------------------------
NP.RP = { info = {}, active = false }
function NP.RP.Module()
    local mod = _G.TRP3_NamePlates
    if type(mod) ~= "table" then
        local addon = _G.TRP3_Addon
        if addon and type(addon.GetModule) == "function" then
            local ok, found = pcall(addon.GetModule, addon, "NamePlates", true)
            if ok and type(found) == "table" then mod = found end
        end
    end
    if type(mod) == "table" and type(mod.RegisterCallback) == "function" then return mod end
end
-- TRP3 calls this for each plate it decorates: its CallbackHandler passes (event, nameplate, unitToken,
-- displayInfo). The plate is redrawn on the next frame (name, title and bar colour, once however many
-- passes came, under the queue's error guard)
function NP.RP:OnNamePlateDataUpdated(_, _, unit, info)
    if not canaccessvalue(unit) or type(unit) ~= "string" then return end
    NP.RP.info[unit] = type(info) == "table" and info or nil
    local p = NP.byUnit[unit]
    if p and p.unit == unit then NP.QueuePlate(p, bor(D.NAME, D.COLOR)) end
end
function NP.RP.Stop()
    if not NP.RP.active then return end
    local mod = NP.RP.Module()
    if mod and type(mod.UnregisterCallback) == "function" then pcall(mod.UnregisterCallback, NP.RP, "OnNamePlateDataUpdated") end
    NP.RP.active = false
    wipe(NP.RP.info)
    for _, p in pairs(NP.byUnit) do NP.QueuePlate(p, bor(D.NAME, D.COLOR)) end
end
function NP.RP.Start()
    if NP.RP.active then return end
    local mod = NP.RP.Module()
    if not mod then return end
    local ok = pcall(mod.RegisterCallback, NP.RP, "OnNamePlateDataUpdated")
    NP.RP.active = ok
    if ok and NP.byUnit then
        for unit, p in pairs(NP.byUnit) do
            -- (data for plates already up: TRP3 asks again on its next pass; ask now where it can)
            if type(mod.GetUnitDisplayInfo) == "function" then
                local got, info = pcall(mod.GetUnitDisplayInfo, mod, unit)
                if got and type(info) == "table" then NP.RP.info[unit] = info end
            end
            NP.QueuePlate(p, bor(D.NAME, D.COLOR))
        end
    end
end
local function RPInfo(p)
    if not (NP.RP.active and p and p.unit) then return nil end
    return NP.RP.info[p.unit]
end
function NP.RPHealthColor(p)
    if p.nameOnly or p.hiddenPlate or p.unitHidden then return end
    local info = RPInfo(p)
    if not info or info.shouldHide or not info.shouldColorHealth then return end
    local c = info.color
    if type(c) ~= "table" or type(c.GetRGB) ~= "function" then return end
    -- Keep the host's fallback for an unknown unit type or a disconnected player.
    local player = UnitIsPlayer(p.unit)
    if canaccessvalue(player) and (not player or Readable(UnitIsConnected(p.unit))) then return c end
end
-- the name text for this plate, or nil for the game name
function NP.RPText(p)
    local info = RPInfo(p)
    if not info then return nil end
    if info.shouldHide then return "" end
    if not info.isRoleplayUnit then return nil end
    local name = info.name or info.nameUncropped
    if type(name) ~= "string" or name == "" then return nil end
    local util = _G.TRP3_NamePlatesUtil
    if info.roleplayStatus and util and type(util.PrependRoleplayStatusToText) == "function" then
        local ok, text = pcall(util.PrependRoleplayStatusToText, name, info.roleplayStatus)
        if ok and type(text) == "string" then name = text end
    end
    if type(info.icon) == "string" and info.icon ~= "" then
        local size = 16
        if util and type(util.GetPreferredIconSize) == "function" then
            local ok, s = pcall(util.GetPreferredIconSize)
            if ok and type(s) == "number" then size = s end
        end
        name = ("|TInterface\\Icons\\%s:%d|t %s"):format(info.icon, size, name)
    end
    return name
end
-- TRP3's custom name colour, when its settings colour names
function NP.RPColor(p)
    local info = RPInfo(p)
    local c = info and info.isRoleplayUnit and not info.shouldHide and info.shouldColorName and info.color
    if type(c) == "table" and type(c.GetRGB) == "function" then return c end
end
-- the full title for the line under a Name Only name, when TRP3's settings show it
function NP.RPTitle(p)
    local info = RPInfo(p)
    if not (info and info.isRoleplayUnit) or info.shouldHide then return nil end
    local util = _G.TRP3_NamePlatesUtil
    if util and type(util.IsFullTitleEnabled) == "function" then
        local ok, on = pcall(util.IsFullTitleEnabled)
        if ok and not on then return nil end
    end
    local title = info.fullTitle or info.fullTitleUncropped
    if type(title) == "string" and title ~= "" then return title end
end
if EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("totalRP3", function()
        -- (its modules start at PLAYER_LOGIN)
        C_Timer.After(0, function() if NP.initialized then NP.RP.Start() end end)
    end)
end

-- PUBLIC API (API.md): FlareUI_NameplatesAPI, version 1. For addons that change Blizzard's nameplates
-- (Total RP 3's Blizzard plates): FlareUI draws its own plates over the game's, so those changes don't show.
FlareUI_NameplatesAPI = {
    version = 1,
    -- true while FlareUI's nameplates are on and drawing (not stood down for another nameplate addon)
    IsActive = function() return NP.ready == true and not NP.standDown end,
}
-- TRP3's Blizzard nameplates module turns itself off when the global
-- TRP3_NAMEPLATES_ADDON is set as it starts. FlareUI loads first: set as soon as the settings load, while
-- FlareUI's plates are on (TRP3 already steps aside for Plater, Platynator and ElvUI itself).
function ns.FlagNameplatesForTRP3()
    local db = DB()
    if db and db.enabled then TRP3_NAMEPLATES_ADDON = "FlareUI" end
end
