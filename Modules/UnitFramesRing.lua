local _, ns = ...

--------------------------------------------------
-- FOREVER STYLE UNIT FRAMES
-- The ring styles: Forever's bronze portrait ring beside the player, target, focus, party and boss
-- frames (FlareUI Style), or on Forever's frame plate (Forever Style). The pet joins them with Simple
-- Pet Frame off. UnitFrames.lua and the tile modules call in at their layout points; the style switch
-- lives here too.
--------------------------------------------------
local Ring = {}
ns.UFRing = Ring

-- Both ring styles: Blizzard's gold plate, ring and boss dragon toned down to the bronze of Forever's other
-- frames (the minimap's heavy bronze, the bars' border), so they don't stand out (picked in game).
Ring.PLATE_TINT = { 0.88, 0.80, 0.66 }
function Ring.TintPlateArt(tex)
    local t = Ring.PLATE_TINT
    tex:SetVertexColor(t[1], t[2], t[3])
end

--------------------------------------------------
-- 1. ART AND PLACEMENT
-- The ring and the plate are FlareUI's own pieces, cut from Blizzard's unit frame art (Media/Frames,
-- LICENSES/README.txt): its atlas holds ring and plate in one picture, which no crop takes apart cleanly.
-- The rest (level disc, crests, dragons, skull) is the game's atlases, drawn whole.
-- Everything round the ring sits where Blizzard puts it: each anchor on Blizzard's 232 x 100 frame,
-- taken from Blizzard's ring centre and scaled by ring size over Blizzard's; mirrored on the other side.
-- The ring is centred on the frame's middle, its end tucked under it so the bars start where their
-- corners meet the rim.
--------------------------------------------------
-- (the small frames: only a styled one has a portrait, which Ring.Applies asks for)
local RING_UNITS = { player = true, target = true, focus = true, pet = true, targettarget = true, focustarget = true }
-- the small frames, with the frame each takes its size and look from. Target of Focus too follows
-- the target: half of the focus frame would be too small to read
local SMALL_FRAMES = { pet = "player", targettarget = "target", focustarget = "target" }
-- their saved keys (<unit>Setup, <unit>Stash, <unit>Positions), built once: Ring.On checks them on every call
local SMALL_KEYS = {}
for unit in pairs(SMALL_FRAMES) do SMALL_KEYS[unit] = { unit .. "Setup", unit .. "Stash", unit .. "Positions", unit .. "Sizes" } end

-- the ring alone, its painted circle in the file's middle: so many art pixels across, 61.8 of them to the
-- ring's diameter (PLATE.ringD). Flipped when the ring is on the left.
local RING_FILE, RING_FILE_SIZE = "Interface\\AddOns\\FlareUI\\Media\\Frames\\Ring", 128
local CIRCLE_MASK   = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local SMALL_CIRCLE  = "UI-HUD-UnitFrame-SmallCircle"
local PORTRAIT_SHARE = 0.90   -- the portrait inside the ring, of its diameter: its edge is under the rim all round
-- A dark disc behind the portrait, out under the rim, for portraits with see-through parts
local PORTRAIT_BACK_SHARE = 0.94
-- The painted ring stands so much further out from the bars, and lower, than the point its elements are
-- placed from (art pixels, Blizzard's layout). Everything of the ring's shape is centred on it: ring.Centre
Ring.PAINTED = { out = 0.87, down = 1.76 }
-- Blizzard's combo arc round its 61.1 px target ring (Camelot ComboFrame.lua POINT_LAYOUT_DATA),
-- started higher while the PvP crest shows; radius in the points' scale, shift from the centre
local RING_COMBO = { radius = 66, start = -10, pvpStart = 2, step = 21, scale = 0.6, shift = { 2, 2 } }
local RING_SHARE    = 1.5     -- the ring's default diameter, of the frame's height
local BAR_INSET     = 4       -- UnitFrames' INSET

-- Blizzard's frames (1x, origin top-left, y negative down): the ring's centre and diameter, and each
-- element's anchor. scale: the art's scale only; size: a fixed size. pvp: placed off the level disc
-- (in disc widths), then shifted by move (PvPSpot).
local BLIZZ = {
    player = {
        -- the target's ring, mirrored
        centre = { 232 - 176.9, -47.9 }, D = 61.1, side = "LEFT",
        -- 1.5 px in from Blizzard's anchor (13, -93), matched to the game
        level   = { atlas = SMALL_CIRCLE, point = "BOTTOMLEFT", x = 14.5, y = -91.5, frame = "player" },
        pvp     = { dx = -0.435, dy = 0.46, share = 0.8, move = { 6, -11.6 } },   -- the target's, mirrored
        leader  = { atlas = "UI-HUD-UnitFrame-Player-Group-LeaderIcon", point = "TOPLEFT", x = 86, y = -10 },
        rest    = { size = 20, point = "TOPLEFT", x = 64, y = -6 },
        raidIcon = { size = 26, point = "CENTER", x = 53.8, y = -19 },   -- the target's spot, mirrored
        corner  = { atlas = "UI-HUD-UnitFrame-Player-PortraitOn-CornerEmbellishment", point = "TOPLEFT", x = 58.5, y = -53.5 },
        attack  = { atlas = "UI-HUD-UnitFrame-Player-CombatIcon", point = "TOPLEFT", x = 64, y = -62 },
        readyCheck = { size = 40, point = "CENTER", x = 53.8, y = -49.6 },   -- on the portrait
    },
    target = {
        centre = { 176.9, -47.9 }, D = 61.1, side = "RIGHT", boss = true,
        pvp     = { dx = 0.435, dy = 0.46, share = 0.8, move = { -6, -11.6 } },   -- the player's, mirrored
        leader  = { atlas = "UI-HUD-UnitFrame-Player-Group-LeaderIcon", point = "TOPRIGHT", x = 147, y = -8 },
        raidIcon = { size = 26, point = "CENTER", x = 177, y = -19 },
        classification = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Star", point = "CENTER", x = 177, y = -77 },
        quest   = { atlas = "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Quest", point = "CENTER", x = 177, y = -77 },
        readyCheck = { size = 40, point = "CENTER", x = 176.9, y = -47.9 },  -- on the portrait, as the player's
    },
}
-- the target's level disc is the player's, mirrored, so the pair matches
BLIZZ.target.level = BLIZZ.player.level
BLIZZ.focus = {
    centre = BLIZZ.target.centre, D = BLIZZ.target.D, side = "RIGHT", boss = true,
    level = BLIZZ.target.level, raidIcon = BLIZZ.target.raidIcon,
    classification = BLIZZ.target.classification, readyCheck = BLIZZ.target.readyCheck,
    -- the target's icons, in the same spots
    pvp = BLIZZ.target.pvp, leader = BLIZZ.target.leader, quest = BLIZZ.target.quest,
}
-- The party and boss tiles (f.ringKind): the party as the player frame (role icon at the PvP crest),
-- the boss as the target frame
BLIZZ.party = {
    centre = BLIZZ.player.centre, D = BLIZZ.player.D, side = "LEFT",
    level = BLIZZ.player.level, pvp = BLIZZ.player.pvp, leader = BLIZZ.player.leader,
    raidIcon = BLIZZ.player.raidIcon, readyCheck = BLIZZ.player.readyCheck,
}
BLIZZ.boss = {
    centre = BLIZZ.target.centre, D = BLIZZ.target.D, side = "RIGHT", boss = true,
    level = BLIZZ.target.level, raidIcon = BLIZZ.target.raidIcon, readyCheck = BLIZZ.target.readyCheck,
    -- the target's PvP crest spot: the flag carriers' faction crest (the boss frames show none)
    pvp = BLIZZ.target.pvp,
}
-- The styled pet: the player frame, small, with no icons on its ring
BLIZZ.pet = {
    centre = BLIZZ.player.centre, D = BLIZZ.player.D, side = "LEFT",
    level = BLIZZ.player.level,
}
-- The styled target of target and target of focus: small, with no icons on the ring. The ring on the
-- left, as Blizzard's own and the pet's: their bars and texts are laid out for a portrait on the
-- left, so a ring on the right would cover the bar's end and its text
BLIZZ.targettarget = {
    centre = BLIZZ.player.centre, D = BLIZZ.player.D, side = "LEFT",
    level = BLIZZ.player.level,
}
BLIZZ.focustarget = BLIZZ.targettarget
-- the small frames' size, of the frame they follow, and their Portrait Size default
local PET_SHARE, PET_RING_D = 0.5, 40
-- the tiles' Portrait Size default (FlareUI Style's party and boss look)
local TILE_RING_D = 66
-- the boss frames' Edit Mode samples, with GetBossPortraitFrameData's art and offsets
local SAMPLE_BOSS_ART = {
    { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", 11, -4 },
    { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", 11, -4 },
    { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold-Winged", 11, -4 },
    { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Gold", 0, 1 },
    { "UI-HUD-UnitFrame-Target-PortraitOn-Boss-Rare-Silver-Winged", 8, -7 },
}
function Ring.SampleBossArt(index)
    local art = SAMPLE_BOSS_ART[index or 1]
    if art then return art[1], art[2], art[3] end
end
local BLIZZ_FRAME_W = 232   -- Blizzard's target frame width (the elite frame anchors to its right edge)
local SKULL = "UI-HUD-UnitFrame-Target-HighLevelTarget_Icon"
local PVP_ICONS = {
    Horde = "UI-HUD-UnitFrame-SmallCircle-Horde",
    Alliance = "UI-HUD-UnitFrame-SmallCircle-Alliance",
    FFA = "UI-HUD-UnitFrame-Player-PVP-FFAIcon",
}
local STATUS_RESTING = { 1.0, 0.82, 0.35 }
local STATUS_COMBAT  = { 1.0, 0.22, 0.18 }
-- the player's rest / combat state tints the ring's own border, pulsing softly: alpha low, high,
-- seconds each way (the ring art is copied in grey, coloured, over the art)
local STATUS_PULSE   = { 0.12, 0.55, 1.2 }
-- in a fight (combat or threat) the pulse never fades below 0.3, so the ring stays red; as the fight
-- starts it flares first: FLARE_COUNT quick bright beats, then the steady pulse
-- STRIP: Forever Style, your own name box in a fight, pulsing with the ring: a hostile unit's colour there
-- (UnitSelectionColor's red)
local FIGHT_PULSE = { 0.3, 0.6, 1.2, FLARE = { 0.3, 0.95, 0.2 }, FLARE_COUNT = 2, STRIP = { 1, 0, 0 } }
local TINT_RIM_SHARE = 1.05   -- the tint's circle, of the ring's diameter (the rim's outer edge)
-- Blizzard's level text (WhiteLargeNumberFont) at 1x
local LEVEL_FONT, LEVEL_FONT_SIZE = "Fonts\\FRIZQT__.TTF", 14
-- the level disc, number and skull, of the atlas size (as Blizzard draws them)
local LEVEL_SCALE = 0.94

-- Each style keeps a whole unit frames setup, swapped on the switch (a reload follows); these keys
-- are shared. So is every option of the settings page's Unit Frames section: those are general.
local SHARED_KEYS = { enabled = true, foreverStyle = true, plateStyle = true, styleProfiles = true, editSections = true,
                      raid = true, resource = true, styleStart = true, tileStyle = true, plateTiles = true,
                      simplePet = true, simpleTargetOf = true, levelSize = true, palette = true, visibility = true, classColor = true, fullNames = true,
                      auraStyle = true, auraTimer = true, font = true, fontPower = true, fontCast = true, auraFont = true,
                      auraCountFont = true, auraCountFontSeeded = true, styleSavesThin = true,
                      -- (frameFonts, each frame's fonts, is NOT shared: every style keeps its own)
                      frameFontsSeeded = true, castTimeSeeded = true }
-- a stored setup may lack these
local TILE_KEYS = { party = true, boss = true }

-- Forever's frame plate, in the pixels of the target's atlas it was cut from (194 x 68): rims with their
-- inner shadow, drawn in front of the bars, over the slots' wood. The frame is x0..x1, y0..y1; cutX / cutY
-- are the piece edges (ends keep their size, the middles stretch). The last piece runs on under the ring.
-- Scale sets its size, with the ring.
local PLATE = {
    file = "Interface\\AddOns\\FlareUI\\Media\\Frames\\Plate", fileW = 256, fileH = 64, fromY = 6,   -- art pixels, and the file's first row
    x0 = 1, x1 = 131, y0 = 8, y1 = 57,
    -- the second row stretches with the height; rowDelta resizes a row by that many art pixels. The last
    -- column (127 on), cut to the ring, keeps rowDelta whatever Power Height does to the rows
    cutX = { 0, 8, 120, 127, 150 }, cutY = { 6, 14, 24, 32, 39, 47, 51, 59 },
    rowDelta = { 0, -3, 0, 2, 0, 1, 0 },
    defaultScale = { player = 130, target = 130, focus = 100, party = 100, boss = 100, pet = 75,
                     targettarget = 65, focustarget = 65 },   -- percent of Blizzard's size
    ringD = 61.8, ringX = 158.6,           -- Blizzard's ring on this art: its diameter and centre
    ringRise = 0.64,                       -- its centre above the plate's, in art pixels
    wood = { 313 / 512, 503 / 512, 9 / 128, 31 / 128 },   -- the slots' wood in the file
    back = { 4.8, 124.7, 10, 25.5 },       -- the name box's
    name   = { 4, 125, 11, 26 },           -- x from, x to, y from, y to
    -- the bars' art, their edges just under the rims; mirrored files for right-to-left fill (a status bar
    -- crops an atlas from the left)
    health = { 4.8, 124.7, 28, 41.9, tex = "Interface\\AddOns\\FlareUI\\Media\\Bars\\FlareUI-Forever.tga",
               mirrored = "Interface\\AddOns\\FlareUI\\Media\\Bars\\FlareUI-Forever-Mirrored.tga" },
    power  = { 4.8, 124.7, 44, 52.9, tex = "Interface\\AddOns\\FlareUI\\Media\\Bars\\FlareUI-Forever-Mana.tga",
               mirrored = "Interface\\AddOns\\FlareUI\\Media\\Bars\\FlareUI-Forever-Mana-Mirrored.tga" },
    strip  = "UI-HUD-UnitFrame-Target-PortraitOn-Type",   -- the name box's reaction glow
    stripRight = 131, stripTop = 10,       -- where Blizzard's anchors put the glow on this art
}
-- (party and boss: the tiles' ring kinds)
Ring.PLATE_UNITS = { player = true, target = true, focus = true, party = true, boss = true, pet = true,
                     targettarget = true, focustarget = true }
Ring.STRIP_ATLAS = PLATE.strip
-- Power Height on the plate: the power slot's height in art pixels; 0 = no power
-- bar. The separator moves: row 4 (inside the health slot) gives or takes what row 6 (inside the
-- power slot) takes or gives. Off folds the separator's row (5) and row 6 into row 4, and the power
-- slot's bottom edge (row 7) closes the health slot.
Ring.PLATE_POWER = { default = 9, min = 4, max = 15 }
PLATE.healthFull = { PLATE.health[1], PLATE.health[2], PLATE.health[3], PLATE.power[4], tex = PLATE.health.tex,
                     mirrored = PLATE.health.mirrored }
-- Mana on Shapeshift: a second power slot, from Blizzard's player plate with two (unused on Forever). Only
-- what is below the power slot comes from it: the last row, 11 longer. It hangs below the frame, which
-- can't resize in a fight; one more piece carries its corner on under the ring.
PLATE.two = {
    file = "Interface\\AddOns\\FlareUI\\Media\\Frames\\PlateTwo", fileW = 256, fileH = 32, fromY = 51,
    from = 51, to = 70, drop = 11,         -- the last row's y, and how much lower it ends (59 to 70)
    under = { 150, 192 },                  -- the piece under the ring: x from, to
    slot = { PLATE.power[1], PLATE.power[2], 55.2, 63.6, tex = PLATE.power.tex, mirrored = PLATE.power.mirrored },
}
local plateRows = {}
-- the rows' deltas for a power slot of that height
local function PlateRows(power)
    if not power or power == Ring.PLATE_POWER.default then return PLATE.rowDelta end
    if plateRows[power] then return plateRows[power] end
    local rows, cy = {}, PLATE.cutY
    for i, d in ipairs(PLATE.rowDelta) do rows[i] = d end
    if power == 0 then
        local r5 = (cy[6] - cy[5]) + rows[5]
        local r6 = (cy[7] - cy[6]) + rows[6]
        rows[4], rows[5], rows[6] = rows[4] + r5 + r6, rows[5] - r5, rows[6] - r6
    else
        local e = power - Ring.PLATE_POWER.default
        rows[4], rows[6] = rows[4] - e, rows[6] + e
    end
    plateRows[power] = rows
    return rows
end
-- an art y -> where it lands once the rows are squeezed or stretched (rowDelta, or a frame's rows)
local function RowY(y, rows)
    rows = rows or PLATE.rowDelta
    local cy, out = PLATE.cutY, PLATE.cutY[1]
    for i = 1, #cy - 1 do
        local a, b = cy[i], cy[i + 1]
        local length = (b - a) + (rows[i] or 0)
        if y <= b or i == #cy - 1 then return out + (y - a) * length / (b - a) end
        out = out + length
    end
end
-- The FlareUI Style preset: a new profile's and a first switch's frame settings, totems and default
-- positions (stored positions are dropped)
local FOREVER = {
    player = { border = "FlareUI Thin", portrait = "3d", width = 200, height = 60, powerHeight = 15, ringSize = 80 },
    target = { border = "FlareUI Thin", portrait = "3d", width = 200, height = 60, powerHeight = 15, ringSize = 80 },
    focus  = { border = "FlareUI Thin", portrait = "3d", width = 136, height = 35, ringSize = 47 },
    pet    = { height = 30 },
}
local FOREVER_TOTEMS = { size = 90, perRow = 2 }
-- the party (Party Style) and boss frames' FlareUI Style look
local FOREVER_TILES = {
    party = {
        showPlayer = false,
        classic = { width = 188, height = 50, powerHeight = 10, ringSize = 66, castHeight = 15, spacing = 14,
                    buffs = "ABOVE", debuffs = "ABOVE_RIGHT", auraSize = 18, portrait = "3d" },
    },
    boss  = { width = 164, height = 50, powerHeight = 10, ringSize = 66, castHeight = 15, spacing = 14,
              buffs = "ABOVE", debuffs = "ABOVE_RIGHT", auraSize = 18 },
}

-- STYLE SETUP: what a style's frames look like when a profile starts in it, on top of its preset
-- (taken from saved FlareUI Style and Forever Style setups; positions are in the POSITIONS tables). A new
-- profile starts in Forever Style (Ring.StartStyle); a profile's first switch to a style gets that style's
-- too. Existing setups are never touched: a preset only runs on a profile's first start or first switch.
-- (the pet and target-of frames' sizes are left out: they follow the player frame, Ring.SyncPetSetup)
Ring.STYLE_SETUP = {
    flareui = {
        boss = {
            auraSize = 18,
            barEdgeGlow = true,
            barText = {
                health = {
                    left = {
                        name = true,
                    },
                    right = {
                        percent = true,
                    },
                },
                power = {
                    right = {
                        value = true,
                    },
                },
            },
            border = "FlareUI Thin",
            buffAmount = 6,
            buffs = "ABOVE",
            castHeight = 15,
            debuffAmount = 6,
            debuffs = "ABOVE_RIGHT",
            height = 50,
            powerHeight = 10,
            ringSize = 66,
            smoothBars = true,
            width = 164,
        },
        flagCarriers = {
            barEdgeGlow = true,
            barText = {
                health = {
                    left = {
                        name = true,
                    },
                    right = {
                        percent = true,
                    },
                },
                power = {
                    right = {
                        value = true,
                    },
                },
            },
            rangeCheck = true,
            smoothBars = true,
            width = 164,
        },
        party = {
            classic = {
                auraSize = 18,
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffAmount = 4,
                buffs = "ABOVE",
                castHeight = 15,
                debuffAmount = 4,
                debuffs = "ABOVE_RIGHT",
                dispellableOnly = true,
                height = 50,
                hideBuffs = "PERMANENT",
                portrait = "class",
                powerHeight = 10,
                ringSize = 66,
                smoothBars = true,
                width = 198,
            },
            raid = {
                barEdgeGlow = true,
                smoothBars = true,
            },
        },
        playerCastbar = {
            width = 300,
            widthWithIcon = true,
        },
        totems = {
            perRow = 2,
        },
        units = {
            focus = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffAmount = 4,
                buffSize = 20,
                debuffSize = 20,
                hideBuffs = "PERMANENT",
                portrait = "class",
                powerHeight = 6,
                ringSize = 47,
                smoothBars = true,
                width = 120,
            },
            focustarget = {
                absorbTexture = "FlareUI Shield",
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                portrait = "class",
                rangeCheck = true,
                smoothBars = true,
            },
            pet = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                showLevel = true,
                smoothBars = true,
            },
            player = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    mana = {
                        right = {
                            value = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffSize = 28,
                debuffAmount = 12,
                debuffSize = 28,
                portrait = "class",
                powerHeight = 12,
                ringSize = 80,
                smoothBars = true,
                width = 200,
            },
            target = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffSize = 28,
                debuffSize = 28,
                hideBuffs = "PERMANENT",
                portrait = "class",
                powerHeight = 12,
                ringSize = 80,
                smoothBars = true,
                width = 200,
            },
            targettarget = {
                absorbTexture = "FlareUI Shield",
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        right = {
                            percent = true,
                        },
                    },
                    power = {
                        right = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                portrait = "class",
                rangeCheck = true,
                smoothBars = true,
            },
        },
    },
    forever = {
        boss = {
            auraSize = 18,
            barEdgeGlow = true,
            barText = {
                health = {
                    left = {
                        name = true,
                    },
                    middle = {
                        percent = 1,
                    },
                },
                power = {
                    middle = {
                        value = 1,
                    },
                },
            },
            border = "FlareUI Thin",
            buffAmount = 6,
            buffSize = 18,
            buffs = "ABOVE",
            castHeight = 15,
            debuffAmount = 6,
            debuffSize = 18,
            debuffs = "ABOVE_RIGHT",
            height = 49,
            platePower = 8,
            plateScale = 100,
            powerHeight = 10,
            ringSize = 62,
            smoothBars = true,
            width = 164,
        },
        flagCarriers = {
            barEdgeGlow = true,
            barText = {
                health = {
                    middle = {
                        percent = true,
                    },
                },
                power = {
                    middle = {
                        value = true,
                    },
                },
            },
            height = 49,
            plateScale = 100,
            ringSize = 62,
            smoothBars = true,
            width = 164,
        },
        party = {
            classic = {
                auraSize = 18,
                barEdgeGlow = true,
                barText = {
                    health = {
                        left = {
                            name = true,
                        },
                        middle = {
                            percent = 1,
                        },
                    },
                    power = {
                        middle = {
                            value = 1,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffSize = 18,
                buffs = "ABOVE",
                castHeight = 15,
                debuffAmount = 4,
                debuffSize = 18,
                debuffs = "ABOVE_RIGHT",
                dispellableOnly = true,
                height = 49,
                icons = {
                    pvp = {
                        shown = false,
                    },
                },
                platePower = 8,
                plateScale = 100,
                portrait = "class",
                powerHeight = 10,
                powerManaOnly = false,
                ringSize = 62,
                smoothBars = true,
                width = 186,
            },
            raid = {
                barEdgeGlow = true,
                smoothBars = true,
            },
        },
        playerCastbar = {
            width = 300,
            widthWithIcon = true,
        },
        totems = {
            perRow = 2,
            size = 95,
        },
        units = {
            focus = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffAmount = 6,
                buffSize = 20,
                debuffAmount = 6,
                debuffSize = 20,
                height = 49,
                platePower = 8,
                plateScale = 100,
                portrait = "class",
                ringSize = 62,
                smoothBars = true,
                width = 146,
            },
            focustarget = {
                absorbTexture = "FlareUI Shield",
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                platePower = 8,
                portrait = "class",
                smoothBars = true,
            },
            pet = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                showLevel = true,
                smoothBars = true,
            },
            player = {
                auraSort = "applied",
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    mana = {
                        middle = {
                            value = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffAmount = 6,
                buffSize = 28,
                combatText = false,
                debuffAmount = 12,
                debuffSize = 28,
                dispelHighlight = "mine",
                healthColor = "off",
                height = 64,
                platePower = 8,
                plateScale = 130,
                portrait = "class",
                ringSize = 80,
                shiftMana = true,
                smoothBars = true,
                valuesOnHover = false,
                width = 200,
            },
            target = {
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                border = "FlareUI Thin",
                buffSize = 28,
                debuffAmount = 6,
                debuffSize = 28,
                height = 64,
                platePower = 8,
                plateScale = 130,
                portrait = "class",
                ringSize = 80,
                smoothBars = true,
                threatPercent = false,
                valuesOnHover = false,
                width = 200,
            },
            targettarget = {
                absorbTexture = "FlareUI Shield",
                barEdgeGlow = true,
                barText = {
                    health = {
                        middle = {
                            percent = true,
                        },
                    },
                    power = {
                        middle = {
                            value = true,
                        },
                    },
                },
                healthText = "percent",
                platePower = 8,
                portrait = "class",
                smoothBars = true,
            },
        },
    },
}
local function FillSetup(dst, src)
    for k, v in pairs(src) do
        if type(v) == "table" then
            if type(dst[k]) ~= "table" then dst[k] = {} end
            FillSetup(dst[k], v)
        else
            dst[k] = v
        end
    end
end
-- the style's setup written over the profile's frames (tables merged, values replaced)
function Ring.ApplySetup(db, style)
    local setup = Ring.STYLE_SETUP[style]
    if db and setup then FillSetup(db, setup) end
end

-- Edit Mode's Reset Settings on a frame: its rows go to their defaults, then the style's setup goes on top, as in a new
-- profile, so Reset gives what a new player has. find(setup) -> the frame's settings and its part of the setup;
-- setSize(layoutName, settings, key, value) keeps a size with the Edit Mode layout; redraw: the frame, once.
Ring.RESET_SIZES = { width = true, height = true, castHeight = true }
-- (the Scale and Height rows own these: the plate's Scale sets the height and the ring, the ring follows the height)
Ring.RESET_SKIP = { plateScale = true, ringSize = true }
function Ring.AfterReset(frame, find, setSize, redraw)
    local lem = LibStub("FlareEditMode")
    lem.afterReset = lem.afterReset or {}
    lem.afterReset[frame] = function(layoutName)
        local setup = Ring.STYLE_SETUP[Ring.Style()]
        if not setup then return end
        local settings, part = find(setup)
        if not (settings and part) then return end
        for key, value in pairs(part) do
            if Ring.RESET_SKIP[key] or (key == "height" and Ring.PlateOn()) then
                -- its own row did it
            elseif Ring.RESET_SIZES[key] and ns.SetLayoutSize then
                setSize(layoutName, settings, key, value)
            elseif type(value) == "table" then
                if type(settings[key]) ~= "table" then settings[key] = {} end
                FillSetup(settings[key], value)
            else
                settings[key] = value
            end
        end
        if ns.BarText then ns.BarText.stamp = ns.BarText.stamp + 1 end
        redraw()
    end
end
-- A new profile only: Forever Style is built on FlareUI Style's setup, so what FlareUI Style's setup sets and
-- Forever Style's doesn't goes back to the default first (the Forever setup has the default there)
function Ring.ClearFlareUISetupOnly(db)
    local function Clear(dst, a, b)
        for k, v in pairs(a) do
            local other = b and b[k]
            if type(v) == "table" then
                if type(dst[k]) == "table" then Clear(dst[k], v, type(other) == "table" and other or nil) end
            elseif other == nil then
                dst[k] = nil
            end
        end
    end
    if db then Clear(db, Ring.STYLE_SETUP.flareui, Ring.STYLE_SETUP.forever) end
end

-- Edit Mode's defaults for the party or boss frames in the ring styles; nil in Addon Style
function Ring.TileDefaults(kind)
    if Ring.Style() == "addon" then return nil end
    -- partyGroup: the party frames' own switches
    if kind == "partyGroup" then return FOREVER_TILES.party end
    return kind == "party" and FOREVER_TILES.party.classic or FOREVER_TILES.boss
end
-- their default positions (the ring stands out past the outer side)
Ring.TILE_POSITIONS = {
    party = { point = "LEFT",  x = 64,  y = 0 },
    boss  = { point = "RIGHT", x = -88, y = 10 },
    flag  = { point = "RIGHT", x = -88, y = 208 },
}
-- Forever Style's
Ring.PLATE_TILE_POSITIONS = {
    party = { point = "LEFT",  x = 75,  y = 0 },
    boss  = { point = "RIGHT", x = -93, y = 11 },
    flag  = { point = "RIGHT", x = -93, y = 203 },
}
function Ring.TilePosition(kind)
    if Ring.PlateOn() then return Ring.PLATE_TILE_POSITIONS[kind] end
    return Ring.TILE_POSITIONS[kind]
end
-- this style's default positions (UnitFrames' and Totems' DEFAULT_POSITIONS)
Ring.POSITIONS = {
    player        = { point = "CENTER",      x = -286, y = -270 },
    target        = { point = "CENTER",      x = 286,  y = -270 },
    targettarget  = { point = "BOTTOM",      x = 236,  y = 238 },
    focus         = { point = "RIGHT",       x = -479, y = -256 },
    focustarget   = { point = "BOTTOMRIGHT", x = -499, y = 264 },
    pet           = { point = "BOTTOM",      x = -236, y = 256 },
    playercastbar = { point = "CENTER",      x = 0,    y = -221 },
}
Ring.TOTEM_POSITION = { point = "BOTTOM", x = -354, y = 242 }
-- the styled pet's size: FlareUI Style's height, Forever Style's Scale
Ring.PET_RING_HEIGHT, Ring.PET_PLATE_SCALE = 35, 75
-- the styled pet's (Simple Pet Frame off; the simple one keeps POSITIONS' pet)
Ring.PET_POSITION = { point = "BOTTOM", x = -236, y = 256 }

-- the styled target of target and target of focus (Simple "Target Of" off; the simple ones keep POSITIONS')
Ring.TARGET_OF_POSITIONS = {
    targettarget = { point = "BOTTOM",      x = 236,  y = 238 },
    focustarget  = { point = "BOTTOMRIGHT", x = -499, y = 264 },
}

-- The Forever Style preset, on top of the FlareUI Style setup it starts from
local PLATE_PRESET = {
    player = { portrait = "class" },
    target = { portrait = "class" },
    focus  = { portrait = "3d", powerText = "value", width = 146 },
}
local PLATE_TOTEMS = { size = 95, perRow = 2 }
Ring.PLATE_POSITIONS = {
    player        = { point = "CENTER",      x = -286, y = -270 },
    target        = { point = "CENTER",      x = 286,  y = -270 },
    targettarget  = { point = "BOTTOM",      x = 238,  y = 236 },
    focus         = { point = "RIGHT",       x = -430, y = -263 },
    focustarget   = { point = "BOTTOMRIGHT", x = -474, y = 250 },
    pet           = { point = "BOTTOM",      x = -238, y = 253 },
    playercastbar = { point = "CENTER",      x = 0,    y = -221 },
}
Ring.PLATE_TOTEM_POSITION = { point = "BOTTOM", x = -369, y = 237 }
Ring.PLATE_PET_POSITION = { point = "BOTTOM", x = -238, y = 253 }
Ring.PLATE_TARGET_OF_POSITIONS = {
    targettarget = { point = "BOTTOM",      x = 238,  y = 236 },
    focustarget  = { point = "BOTTOMRIGHT", x = -474, y = 250 },
}

-- a FlareUI Style preset value, for Edit Mode's defaults
function Ring.PresetValue(unit, key)
    -- Forever Style's own values over FlareUI Style's (its preset starts from that one)
    local plate = Ring.PlateOn() and PLATE_PRESET[unit]
    if plate and plate[key] ~= nil then return plate[key] end
    return FOREVER[unit] and FOREVER[unit][key]
end

-- this style's default positions: the frames', and the totems'
function Ring.DefaultPositions()
    if Ring.PlateOn() then return Ring.PLATE_POSITIONS, Ring.PLATE_TOTEM_POSITION end
    return Ring.POSITIONS, Ring.TOTEM_POSITION
end

-- this style's default position for the styled pet
function Ring.PetPosition()
    return Ring.PlateOn() and Ring.PLATE_PET_POSITION or Ring.PET_POSITION
end

-- this style's default position for a styled target of target or target of focus
function Ring.TargetOfPosition(unit)
    return (Ring.PlateOn() and Ring.PLATE_TARGET_OF_POSITIONS or Ring.TARGET_OF_POSITIONS)[unit]
end

-- this style's totem size and totems per row
function Ring.DefaultTotems()
    return Ring.PlateOn() and PLATE_TOTEMS or FOREVER_TOTEMS
end

-- the icon regions that move onto the ring's layer (UnitFrames' and the tiles' field names)
local RING_ICONS = { "RestIcon", "LeaderIcon", "PvPIcon", "ClassIcon", "QuestIcon", "RaidIcon", "ReadyIcon",
                     "RoleIcon", "StatusIcon" }
-- icon keys -> the BLIZZ entry they use (role: the PvP crest's spot; status: the portrait's middle)
local ICON_KEYS = { rest = "rest", leader = "leader", pvp = "pvp", classification = "classification",
                    quest = "quest", raidIcon = "raidIcon", readyCheck = "readyCheck",
                    role = "pvp", status = "readyCheck" }

--------------------------------------------------
-- 2. HELPERS
--------------------------------------------------
local LEM = LibStub("FlareEditMode")
local LSM = LibStub("LibSharedMedia-3.0")

local frames = {}   -- the ring frames, for the state events

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.unitframes
end

local function UnitDb(unit)
    -- a settings preview's sample, while it is laid out (UnitFrames' UF.DrawSample)
    local sample = ns.UFSample
    if sample and sample.units[unit] then return sample.units[unit] end
    local db = GetDb()
    return db and db.units and db.units[unit]
end

local function Readable(v)
    if canaccessvalue(v) then return v end
end

-- what the ring takes a frame for: its unit (player, target, focus), or a tile's kind (party, boss)
local function Kind(f)
    return f.ringKind or f.fuiUnit
end

-- the frame's settings: the unit frame's, or the tile's own (f.ringDb)
local function Db(f)
    if f.ringDb then return f.ringDb() end
    return UnitDb(f.fuiUnit)
end

-- an Icons switch of the frame (udb.icons)
local function IconOn(f, key, default)
    local udb = Db(f)
    local store = udb and udb.icons and udb.icons[key]
    if store and store.shown ~= nil then return store.shown end
    return default or false
end

-- Threat Glow / Combat Glow (Look; udb.threatGlow, udb.combatGlow, a tile's in its own settings): on
-- unless saved off
function Ring.GlowOn(f, key)
    local udb = Db(f)
    return not (udb and udb[key] == false)
end

function Ring.On()
    if ns.UFSample then return ns.UFSample.style ~= "addon" end
    local db = GetDb()
    if not db then return false end
    if not db.styleStart then Ring.StartStyle(db) end
    if not db.tileStyle then Ring.StartTileStyle(db) end
    if not db.plateTiles then Ring.StartPlateTiles(db) end
    -- once: a style stored in full is cut down to its changes (Ring.StyleChanges)
    if not db.styleSavesThin then
        db.styleSavesThin = true
        for slot, setup in pairs(db.styleProfiles or {}) do
            if type(setup) == "table" then db.styleProfiles[slot] = Ring.StyleChanges(setup) end
        end
    end
    Ring.SyncPetSetup(db)
    return db.foreverStyle and true or false
end

-- Simple Pet Frame is off, in a ring style: the pet follows the style (a reload applies it)
function Ring.PetStyled()
    local db = GetDb()
    return Ring.On() and db.simplePet == false or false
end

-- Simple "Target Of" is off, in a ring style: target of target and of focus follow it (a reload applies it)
function Ring.TargetOfStyled()
    local db = GetDb()
    return Ring.On() and db.simpleTargetOf == false or false
end

-- this frame is drawn in a ring style (FlareUI Style or Forever Style)
function Ring.Applies(f)
    if not (f and f.Portrait) then return false end
    -- the tiles: both ring styles
    if f.ringKind then return Ring.Style() ~= "addon" end
    return RING_UNITS[f.fuiUnit] and Ring.On() or false
end

-- the ring shows the unit's rank itself (the elite / rare frame): target, focus and boss, not the
-- small target of target
function Ring.ShowsRank(f)
    local blizz = BLIZZ[Kind(f)]
    if f.ctx and f.ctx.noRank then return false end   -- the flag carriers: never the boss art
    return Ring.Applies(f) and blizz and blizz.boss or false
end

-- The style in use: "forever" (the ring on Forever's frame plate), "flareui" (the ring beside
-- FlareUI's bars) or "addon" (no ring)
function Ring.Style()
    if ns.UFSample then return ns.UFSample.style end
    if not Ring.On() then return "addon" end
    local db = GetDb()
    return db.plateStyle and "forever" or "flareui"
end

-- Forever Style is in use
function Ring.PlateOn()
    return Ring.Style() == "forever"
end

-- Forever Style has one fixed border (its border options are hidden)
local PLATE_BORDER = "FlareUI Thin"
function Ring.Border(name)
    if Ring.PlateOn() then return PLATE_BORDER end
    return name
end

-- this frame is drawn on Forever's frame plate
function Ring.Plate(f)
    return Ring.Applies(f) and Ring.PLATE_UNITS[Kind(f)] and Ring.PlateOn() or false
end

-- the ring's side (a tile: f.ringSide); Mirror only turns the bars here. Flip Portrait
-- (udb.portraitRight, on by default) picks it on target, focus and the target-of frames: on, the portrait
-- on the right as the target frame; off, on the left as the player frame. The geometry mirrors the
-- frame's Blizzard layout for the other side.
Ring.FLIP_UNITS = { target = true, focus = true, targettarget = true, focustarget = true }
function Ring.Side(f)
    if f.ringKind then return f.ringSide or "LEFT" end
    if Ring.FLIP_UNITS[f.fuiUnit] then
        local udb = Db(f)
        return (udb and udb.portraitRight == false) and "LEFT" or "RIGHT"
    end
    return BLIZZ[f.fuiUnit].side
end

--------------------------------------------------
-- 3. GEOMETRY
--------------------------------------------------
-- The ring's default size for a frame of height h
local function DefaultDiameter(h)
    return math.floor((h or 44) * RING_SHARE + 0.5)
end

-- the screen pixels per art pixel for a ring of diameter D
local function PlateScale(D) return D / PLATE.ringD end
-- Forever Style's Scale (percent of Blizzard's size) writes the ring size and the height
local function ApplyPlateScale(udb, percent)
    local s = percent / 100
    udb.plateScale = math.floor(percent + 0.5)
    udb.ringSize = math.floor(PLATE.ringD * s + 0.5)
    udb.height = math.floor((PLATE.y1 - PLATE.y0) * s + 0.5)
end

function Ring.PlateDefaultScale(unit)
    return PLATE.defaultScale[unit] or 100
end

-- a tile's Scale, on its own settings
function Ring.ApplyPlateScale(settings, percent)
    if settings then ApplyPlateScale(settings, percent) end
end

function Ring.GetPlateScale(unit)
    local udb = UnitDb(unit)
    return udb and udb.plateScale or Ring.PlateDefaultScale(unit)
end

function Ring.SetPlateScale(unit, percent)
    local udb = UnitDb(unit)
    if udb then ApplyPlateScale(udb, percent) end
end

function Ring.PlateMinSize(f)
    local udb = Db(f) or {}
    local s = PlateScale(udb.ringSize or DefaultDiameter(udb.height))
    local fixedH = (RowY(PLATE.y1) - RowY(PLATE.y0)) - (RowY(PLATE.cutY[3]) - RowY(PLATE.cutY[2]))
    local fixedW = (PLATE.x1 - PLATE.x0) - (PLATE.cutX[3] - PLATE.cutX[2])
    -- a few pixels of name box and middle at least
    return math.ceil((fixedW + 12) * s), math.ceil((fixedH + 4) * s)
end

-- FlareUI Style: the ring's size follows the frame's height, 80 for 60 as the player and target
-- presets (every preset keeps it: focus 35 -> 47, party and boss 50 -> 66, pet 30 -> 40). Forever
-- Style's ring follows its Scale (udb.ringSize).
Ring.RING_RATIO = 80 / 60
function Ring.RingDiameter(udb, f)
    if f and Ring.Plate(f) then return udb.ringSize or Ring.DefaultSize(Kind(f)) end
    -- Portrait Scale (FlareUI Style, 100%): the ring larger or smaller than the height gives it
    local scale = (tonumber(udb.portraitScale) or 100) / 100
    return math.floor((udb.height or 44) * Ring.RING_RATIO * scale + 0.5)
end

-- D, R, H, side, centre (from the frame's edge, positive inside), k (Blizzard's ring to this one)
local function Geometry(f)
    local udb = Db(f) or {}
    local H = udb.height or 44
    local D = Ring.RingDiameter(udb, f)
    local R = D / 2
    local g = { D = D, R = R, side = Ring.Side(f), k = D / BLIZZ[Kind(f)].D }
    if Ring.Plate(f) then
        -- on the plate: the ring stands where Blizzard's art has it, past the plate's end
        g.s = PlateScale(D)
        local _, minH = Ring.PlateMinSize(f)
        g.H = math.max(H, minH)
        g.centre = -(PLATE.ringX - PLATE.x1) * g.s
        return g
    end
    local half = H / 2
    -- the bars' corners meet the rim: the frame's edge is a bar inset outside that point
    local chord = half < R and math.sqrt(R * R - half * half) or 0
    g.H, g.centre = H, BAR_INSET - chord
    -- a ring under 100% Portrait Scale would sit deeper to meet the corners and cover the bars' first
    -- part (10 rage would read as 0): it reaches no further into them than the full-size ring does
    local full = H * Ring.RING_RATIO / 2
    if R < full then
        local fullChord = half < full and math.sqrt(full * full - half * half) or 0
        local fullReach = full + BAR_INSET - fullChord
        g.centre = math.min(g.centre, fullReach - R)
    end
    return g
end

-- how far into the frame (from its edge) the ring reaches at `dy` above / below the middle
local function ReachAt(g, dy)
    if dy >= g.R then return 0 end
    return math.max(0, g.centre + math.sqrt(g.R * g.R - dy * dy))
end

-- How far into a bar's row (y1..y2, from the frame's bottom) the ring reaches at its deepest, from the bar's end:
-- its values start there (UnitFrames.lua UF.SetBarStart). 0 when the ring leaves the row's start in sight at its
-- outer edge (a small Portrait Scale): nothing is hidden there.
function Ring.BarStart(f, y1, y2)
    local g = Geometry(f)
    local a, b = y1 - g.H / 2, y2 - g.H / 2
    if ReachAt(g, math.max(math.abs(a), math.abs(b))) <= BAR_INSET then return 0 end
    local nearest = (a <= 0 and b >= 0) and 0 or math.min(math.abs(a), math.abs(b))
    return math.max(0, ReachAt(g, nearest) - BAR_INSET)
end

-- room an aura row or the cast bar needs on the ring's side, at `gap` beyond the frame's edge
function Ring.Clearance(f, gap)
    local g = Geometry(f)
    return math.ceil(ReachAt(g, g.H / 2 + gap)) + 3
end

-- how far the ring stands out past the frame's edge (a horizontal party's spacing)
function Ring.Overhang(f)
    local g = Geometry(f)
    return math.max(0, math.ceil(g.R - g.centre))
end

-- the name's extra inset on the ring's side, from the health bar's edge: clear of the portrait
function Ring.TextPad(f)
    local g = Geometry(f)
    return math.max(0, math.ceil(g.centre + g.R) - BAR_INSET + 3)
end

-- An element's centre (from the ring's centre) and size, from its BLIZZ entry; nil without one
local function Place(f, g, e, atlasOverride)
    if not e then return nil end
    -- e.frame: the entry is in another frame's coordinates
    local blizz = BLIZZ[e.frame or Kind(f)]
    local k = g.D / blizz.D
    local s = e.scale or 1
    local w, h
    if e.size then
        w, h = e.size, e.size
    else
        local info = C_Texture.GetAtlasInfo(atlasOverride or e.atlas)
        if not (info and info.width and info.height) then return nil end
        w, h = info.width, info.height
    end
    w, h = w * s, h * s
    -- the anchor point in Blizzard's frame, then the element's centre
    local ax, ay = e.x, e.y
    local point = e.point
    local cx = point:find("LEFT") and ax + w / 2 or point:find("RIGHT") and ax - w / 2 or ax
    local cy = point:find("TOP") and ay - h / 2 or point:find("BOTTOM") and ay + h / 2 or ay
    local dx, dy = (cx - blizz.centre[1]) * k, (cy - blizz.centre[2]) * k
    if g.side ~= blizz.side then dx = -dx end
    return dx, dy, w * k, h * k
end

-- The PvP crest's centre (from the ring's centre) and size: off the level disc, mirrored with it
local function PvPSpot(f, g)
    local blizz = BLIZZ[Kind(f)]
    local e = blizz.pvp
    if not e then return nil end
    local lx, ly, lw = Place(f, g, blizz.level)
    if not lx then return nil end
    local sign = (g.side ~= blizz.side) and -1 or 1
    local x, y = lx + sign * e.dx * lw, ly + e.dy * lw
    -- the crest has no disc: its top sits where the disc's top would be, moved by e.move (Blizzard px)
    local crest, disc = C_Texture.GetAtlasInfo(PVP_ICONS.Horde), C_Texture.GetAtlasInfo(SMALL_CIRCLE)
    if e.move and disc and disc.width and disc.width > 0 and disc.height then
        local k = lw / disc.width
        local grow = (crest and crest.height) and (crest.height - disc.height) * e.share / 2 or 0
        x = x + sign * e.move[1] * k
        y = y + (e.move[2] - grow) * k
    end
    return x, y, lw * e.share, lw * e.share
end

--------------------------------------------------
-- 4. BUILD
--------------------------------------------------
-- (an atlas found is remembered: GetAtlasInfo makes a new table on each call, and Ring.Update asks often)
Ring.atlasFound = {}
local function SetAtlasSafe(tex, atlas)
    if not (canaccessvalue(atlas) and atlas) then return false end
    if Ring.atlasFound[atlas] or C_Texture.GetAtlasInfo(atlas) then
        Ring.atlasFound[atlas] = true
        tex:SetAtlas(atlas, false)
        return true
    end
    return false
end

-- The ring and level disc stand outside the frame's own box, so each has an invisible button doing what
-- the frame does: target, menu, click casting, ping, and the frame's own tooltip and highlight on hover
local function NewHitButton(f)
    local hit = CreateFrame("Button", nil, f, "SecureUnitButtonTemplate,PingableUnitFrameTemplate")
    hit.fuiUnit = f.fuiUnit
    hit:SetAttribute("unit", f:GetAttribute("unit"))
    hit:SetAttribute("*type1", "target")
    hit:SetAttribute("*type2", "togglemenu")
    hit:RegisterForClicks("AnyUp")
    hit:SetScript("OnEnter", function()
        local script = f:GetScript("OnEnter")
        if script then script(f) end
    end)
    hit:SetScript("OnLeave", function()
        local script = f:GetScript("OnLeave")
        if script then script(f) end
    end)
    -- after the scripts, as the frames' own (a click-cast addon wraps OnEnter / OnLeave as it registers)
    _G.ClickCastFrames = _G.ClickCastFrames or {}
    _G.ClickCastFrames[hit] = true
    return hit
end

-- Out of combat, as the frame's own layout is: just above the frame, under its auras. dx, dy: from the
-- ring's centre. Edit Mode's clicks are for placing the frame, not targeting.
local function PlaceHitButton(hit, f, g, dx, dy, w, h)
    local left = g.side == "LEFT"
    hit:ClearAllPoints()
    hit:SetSize(w, h)
    hit:SetPoint("CENTER", f, left and "LEFT" or "RIGHT", (left and g.centre or -g.centre) + dx, dy)
    hit:SetFrameLevel(f:GetFrameLevel() + 1)
    hit:EnableMouse(not LEM:IsInEditMode())
end

-- A hit button placed (when f is given) and shown or hidden. They are secure: in a fight the change waits
-- for its end (a druid's shapeshift re-lays the bars in combat when Shift Mana comes or goes, and a
-- secure ClearAllPoints is blocked then). The ring itself doesn't move then, so nothing is missed.
local hitWaiting, hitEvents = {}, nil
local function SetHit(hit, shown, f, g, dx, dy, w, h)
    if InCombatLockdown() then
        local wait = hitWaiting[hit] or {}
        wait.shown = shown
        if f then wait.f, wait.g, wait.dx, wait.dy, wait.w, wait.h = f, g, dx, dy, w, h end
        hitWaiting[hit] = wait
        if not hitEvents then
            hitEvents = CreateFrame("Frame")
            hitEvents:RegisterEvent("PLAYER_REGEN_ENABLED")
            hitEvents:SetScript("OnEvent", function()
                for button, w8 in pairs(hitWaiting) do
                    hitWaiting[button] = nil
                    SetHit(button, w8.shown, w8.f, w8.g, w8.dx, w8.dy, w8.w, w8.h)
                end
            end)
        end
        return
    end
    hitWaiting[hit] = nil
    if f then PlaceHitButton(hit, f, g, dx, dy, w, h) end
    hit:SetShown(shown and true or false)
end

-- Edit Mode's box round the whole frame, portrait and level disc in it (both styles): only
-- the box's outline grows, from the frame to the farthest edge of the portrait's and disc's click areas,
-- which sit where the art does. The frame keeps its size, so its saved spot and the snapping don't change.
-- Read in Edit Mode only (out of a fight); back on the frame outside it.
-- The party, boss and flag carrier frames have one box, on the frame that holds their tiles: it goes round
-- every portrait and disc in it (Ring.FitGroup), once the tiles are in their places.
local groupOf, groupsWaiting, groupsFitted = {}, {}, {}   -- tile -> the holder with its box; the holders to fit next frame; fitted ones
local function GroupOf(f)
    if groupOf[f] then return groupOf[f] end
    local parent = f.GetParent and f:GetParent()
    while parent do
        if LEM.frameSelections[parent] then
            groupOf[f] = parent
            -- (Growth, Spacing and a tile more or less move the tiles without laying each one out)
            if parent.HookScript and not parent.FlareUI_FitHooked then
                parent.FlareUI_FitHooked = true
                parent:HookScript("OnSizeChanged", function(self) Ring.FitGroupSoon(self) end)
            end
            return parent
        end
        parent = parent.GetParent and parent:GetParent()
    end
end
local function FitBox(holder, selection, tiles)
    local editing = LEM:IsInEditMode()
    if not editing then
        selection:ClearAllPoints()
        selection:SetAllPoints(holder)
        return
    end
    local fl, fr, ft, fb = holder:GetLeft(), holder:GetRight(), holder:GetTop(), holder:GetBottom()
    local l, r, t, b = fl, fr, ft, fb
    if fl and fr and ft and fb then
        for _, f in ipairs(tiles) do
            local ring = f.RingFrame
            for _, hit in ipairs(ring and ring:IsShown() and { ring.Hit, ring.DiscHit } or {}) do
                if hit and hit:IsShown() then
                    local hl, hr, ht, hb = hit:GetLeft(), hit:GetRight(), hit:GetTop(), hit:GetBottom()
                    if hl and hr and ht and hb then
                        l, r, t, b = math.min(l, hl), math.max(r, hr), math.max(t, ht), math.min(b, hb)
                    end
                end
            end
        end
    end
    local f = holder
    selection:ClearAllPoints()
    if l == fl and r == fr and t == ft and b == fb then
        selection:SetAllPoints(f)
    else
        selection:SetPoint("TOPLEFT", f, "TOPLEFT", l - fl, t - ft)
        selection:SetPoint("BOTTOMRIGHT", f, "BOTTOMRIGHT", r - fr, b - fb)
    end
end
function Ring.FitGroup(holder)
    local selection = LEM.frameSelections[holder]
    if not selection then return end
    local tiles = {}
    for f, itsHolder in pairs(groupOf) do
        if itsHolder == holder and f:IsShown() then tiles[#tiles + 1] = f end
    end
    groupsFitted[holder] = LEM:IsInEditMode() or nil
    FitBox(holder, selection, tiles)
end
local function FitWaiting()
    for holder in pairs(groupsWaiting) do
        groupsWaiting[holder] = nil
        Ring.FitGroup(holder)
    end
end
function Ring.FitGroupSoon(holder)
    if not (LEM:IsInEditMode() or groupsFitted[holder]) then return end   -- (its box is on the holder already)
    if not next(groupsWaiting) then C_Timer.After(0, FitWaiting) end
    groupsWaiting[holder] = true
end
function Ring.FitSelection(f)
    if not f or type(LEM.frameSelections) ~= "table" then return end
    local selection = LEM.frameSelections[f]
    if selection then return FitBox(f, selection, { f }) end
    local holder = GroupOf(f)
    if holder then Ring.FitGroupSoon(holder) end
end
LEM:RegisterCallback("enter", function() for f in pairs(frames) do Ring.FitSelection(f) end end)
LEM:RegisterCallback("exit", function() for f in pairs(frames) do Ring.FitSelection(f) end end)

-- The frame runs on under the ring, which hid its end until the frame faded. A round hole cut in
-- everything there (under the rim, so no gap shows) leaves nothing to see through the portrait.
-- CLAMPTOWHITE: past the mask's own square nothing is cut, however wide the frame.
local BAR_HOLE_FILE = "Interface\\AddOns\\FlareUI\\Media\\Masks\\RingHole"
local BAR_HOLE_BACKDROP = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge", "Center" }

local function BarHoleRegions(f)
    local list = {}
    local function add(region) if region then list[#list + 1] = region end end
    for _, owner in ipairs({ f, f.Border, f.TargetHighlight and f.TargetHighlight.Border }) do
        for _, piece in ipairs(BAR_HOLE_BACKDROP) do add(owner[piece]) end
    end
    for _, key in ipairs({ "Health", "Power", "ShiftMana", "HealBar", "AbsorbBar", "DamageTrail" }) do
        local bar = f[key]
        if bar then
            add(bar:GetStatusBarTexture())
            add(bar.bg)
            -- Bar Edge Glow (UnitFrames.lua UF.BarLook)
            local look = bar.fuiLook
            if look then add(look.line) add(look.glow) end
        end
    end
    add(f.Separator)
    add(f.ShiftManaSeparator)
    add(f.Highlight)
    return list
end

-- Smooth Animated Bars (UnitFrames.lua ns.SAB) takes one mask per bar, the first time only: this one,
-- the frame's for good. It follows the ring hole: cut while ApplyBarHole's is, else it cuts nothing (a
-- white square, CLAMPTOWHITE past it), so the liquid never shows through the portrait.
function Ring.SyncSabHole(f)
    local mask = f and f.FlareUI_SabHole
    if not mask then return end
    local ring = f.RingFrame
    mask:ClearAllPoints()
    if ring and ring.BarHoleCut then
        mask:SetTexture(BAR_HOLE_FILE, "CLAMPTOWHITE", "CLAMPTOWHITE")
        mask:SetAllPoints(ring.Centre)
    else
        mask:SetTexture("Interface\\Buttons\\WHITE8X8", "CLAMPTOWHITE", "CLAMPTOWHITE")
        mask:SetAllPoints(f)
    end
end

function Ring.SabHole(f)
    if not f.FlareUI_SabHole then
        f.FlareUI_SabHole = f:CreateMaskTexture()
        Ring.SyncSabHole(f)
    end
    return f.FlareUI_SabHole
end

local function RemoveBarHole(ring)
    for region in pairs(ring.BarHoleCut or {}) do region:RemoveMaskTexture(ring.BarHole) end
    ring.BarHoleCut = nil
    Ring.SyncSabHole(ring:GetParent())
end

-- after the frame's backdrop and bars are set up: they make the regions it cuts
local function ApplyBarHole(f, ring)
    if not ring.BarHole then
        ring.BarHole = f:CreateMaskTexture()
        ring.BarHole:SetTexture(BAR_HOLE_FILE, "CLAMPTOWHITE", "CLAMPTOWHITE")
    end
    ring.BarHole:ClearAllPoints()
    ring.BarHole:SetAllPoints(ring.Centre)
    ring.BarHoleCut = ring.BarHoleCut or {}
    for _, region in ipairs(BarHoleRegions(f)) do
        if not ring.BarHoleCut[region] then
            region:AddMaskTexture(ring.BarHole)
            ring.BarHoleCut[region] = true
        end
    end
    Ring.SyncSabHole(f)
end

-- The same round hole under the level disc, through the ring and portrait, while the disc shows.
-- The disc's art has wide clear margins: this share of its region puts the hole's edge under its
-- gold rim (measured from a screenshot). size: the disc's width, when it changes.
local DISC_HOLE_SHARE = 0.77
local function SetDiscHole(f, ring, on, size)
    if not ring.DiscHole then
        ring.DiscHole = f:CreateMaskTexture()
        ring.DiscHole:SetTexture(BAR_HOLE_FILE, "CLAMPTOWHITE", "CLAMPTOWHITE")
        ring.DiscHole:SetPoint("CENTER", ring.Disc, "CENTER")
    end
    if size then ring.DiscHole:SetSize(size * DISC_HOLE_SHARE, size * DISC_HOLE_SHARE) end
    if on == (ring.discHoleOn or false) then return end
    for _, region in ipairs({ ring.Art, f.Portrait.Tex, ring.PortraitBack, ring.Boss, ring.Tint }) do
        if on then region:AddMaskTexture(ring.DiscHole) else region:RemoveMaskTexture(ring.DiscHole) end
    end
    ring.discHoleOn = on
end

-- Off the screen's pixel grid, as Blizzard draws its own unit frame art: rounded piece by piece, the
-- plate and the ring miss each other by a pixel
function Ring.NoSnap(tex)
    tex:SetSnapToPixelGrid(false)
    tex:SetTexelSnappingBias(0)
    return tex
end

-- the ring, its masks, the discs, glows and extras: made once
local function Build(f)
    if f.RingFrame then return f.RingFrame end
    local ring = CreateFrame("Frame", nil, f)
    -- (flipped with the ring's side at each layout)
    ring.Art = Ring.NoSnap(ring:CreateTexture(nil, "ARTWORK"))
    -- the ring's size, centred on the painted circle (Ring.PAINTED)
    ring.Centre = CreateFrame("Frame", nil, ring)
    ring.Art:SetTexture(RING_FILE)
    ring.hasArt = true

    -- the portrait's mask, the same shape
    ring.PortraitMask = f.Portrait:CreateMaskTexture()
    ring.PortraitMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    ring.PortraitMask:SetAllPoints(f.Portrait)
    ring.PortraitBack = f.Portrait:CreateTexture(nil, "BACKGROUND", nil, -8)
    ring.PortraitBack:SetColorTexture(0, 0, 0, 1)
    ring.PortraitBackMask = f.Portrait:CreateMaskTexture()
    ring.PortraitBackMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    ring.PortraitBackMask:SetAllPoints(ring.PortraitBack)
    ring.PortraitBack:AddMaskTexture(ring.PortraitBackMask)
    ring.PortraitBack:Hide()

    -- the rest / combat tint: the ring art again, in grey and coloured, cut to its rim (without the
    -- shadow), pulsing
    ring.Tint = Ring.NoSnap(ring:CreateTexture(nil, "ARTWORK", nil, 7))
    ring.Tint:SetDesaturated(true)
    ring.Tint:SetBlendMode("BLEND")
    ring.Tint:Hide()
    ring.TintMask = ring:CreateMaskTexture()
    ring.TintMask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
    ring.TintMask:SetPoint("CENTER", ring.Centre, "CENTER")
    ring.Tint:AddMaskTexture(ring.TintMask)
    ring.Pulse = ring:CreateAnimationGroup()
    ring.Pulse:SetLooping("BOUNCE")
    local fade = ring.Pulse:CreateAnimation("Alpha")
    fade:SetTarget(ring.Tint)
    fade:SetFromAlpha(STATUS_PULSE[1])
    fade:SetToAlpha(STATUS_PULSE[2])
    fade:SetDuration(STATUS_PULSE[3])
    ring.PulseFade, ring.pulseShape = fade, STATUS_PULSE

    -- the icons that live on the ring sit on their own layer above it
    ring.Icons = CreateFrame("Frame", nil, ring)
    ring.Icons:SetAllPoints(f)
    ring.Corner = ring.Icons:CreateTexture(nil, "OVERLAY")
    ring.Corner:Hide()
    ring.Attack = ring.Icons:CreateTexture(nil, "OVERLAY")
    ring.Attack:Hide()

    -- the elite / rare frame wraps the ring, above it
    ring.Boss = ring.Icons:CreateTexture(nil, "ARTWORK")
    ring.Boss:Hide()

    -- the level: Forever's dark disc at the ring's lower outer corner, the skull in it for "??" units
    ring.Disc = CreateFrame("Frame", nil, ring)
    ring.Disc.Tex = ring.Disc:CreateTexture(nil, "ARTWORK")
    ring.Disc.Tex:SetAllPoints()
    if not SetAtlasSafe(ring.Disc.Tex, SMALL_CIRCLE) then
        ring.Disc.Tex:SetTexture(CIRCLE_MASK)
        ring.Disc.Tex:SetVertexColor(0, 0, 0, 0.9)
    end
    ring.Skull = ring.Disc:CreateTexture(nil, "OVERLAY")
    ring.Skull:SetPoint("CENTER")
    ring.Skull:Hide()

    -- the PvP crest's layer, above the dragon frame; PvPDisc only marks the crest's spot (never drawn)
    ring.PvP = CreateFrame("Frame", nil, ring)
    ring.PvP:SetAllPoints(f)
    ring.PvPDisc = ring.PvP:CreateTexture(nil, "ARTWORK")
    ring.PvPDisc:Hide()

    -- the player's PvP timer, beside the crest
    if Kind(f) == "player" then
        ring.PvPTimer = ring.PvP:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        ring.PvPTimer:SetPoint("RIGHT", f.PvPIcon or ring.PvPDisc, "LEFT", 0, 0)
        ring.PvPTimer:Hide()
    end
    -- the PvP countdown's OnUpdate, set while it runs
    ring.Ticker = CreateFrame("Frame", nil, ring)

    -- (a preview's sample takes no clicks)
    if not f.fuiSample then
        ring.Hit = NewHitButton(f)
        ring.DiscHit = NewHitButton(f)
        LEM:AddSelectionArea(ring.Hit)
        LEM:AddSelectionArea(ring.DiscHit)
    end

    f.RingFrame = ring
    return ring
end

--------------------------------------------------
-- 5. LAYOUT
--------------------------------------------------
-- places a region at a BLIZZ element; false without one
local function PlaceRegion(f, g, region, e, atlas)
    local dx, dy, w, h = Place(f, g, e, atlas)
    region:ClearAllPoints()
    if not dx then return false end
    region:SetSize(w, h)
    region:SetPoint("CENTER", f.RingFrame, "CENTER", dx, dy)
    return true
end

-- An addon that draws on the portraits (FlareUI_UnitFramesAPI: MiniAuras) puts its icon up to 13 levels above the
-- ring's rim, over the level disc. While one is registered, everything above the rim goes over its icon.
Ring.ICON_LIFT = 24
function Ring.IconLift(f)
    local api = ns.UnitFrames and ns.UnitFrames.PortraitAPI
    return api and not f.fuiSample and api.UNITS[f.fuiUnit or ""] and next(api.callbacks) ~= nil and Ring.ICON_LIFT or 0
end
-- bottom to top above the frame's own levels: portrait, ring, (+11: the Dispel Highlight's copy of
-- the ring, Ring.SyncDispelTint), icons, level disc, PvP crest (the combo gems above all)
function Ring.SetLevels(f)
    local ring, level, lift = f.RingFrame, f:GetFrameLevel(), Ring.IconLift(f)
    f.Portrait:SetFrameLevel(level + 9)
    ring:SetFrameLevel(level + 10)
    ring.Icons:SetFrameLevel(level + lift + 12)
    ring.Disc:SetFrameLevel(level + lift + 13)
    ring.PvP:SetFrameLevel(level + lift + 14)
    local combo = _G.ComboFrame
    if combo and combo:GetParent() == f then combo:SetFrameLevel(level + lift + 15) end
    -- FlareUI Style: the auras and the cast bar over the ring, the elite / rare frame and the combo
    -- gems (+15), so the bottom corners' icons aren't hidden under the dragon. Forever
    -- Style keeps them under: its plate holds the art clear of them.
    f.auraLift = not Ring.Plate(f) and lift + 16 or nil
    if ns.UnitFrames and ns.UnitFrames.RestackAuras then ns.UnitFrames.RestackAuras(f) end
end
-- an addon registered or left: the levels again, after the fight if one is on
function Ring.RefreshLevels()
    Ring.levelsPending = InCombatLockdown() or nil
    if Ring.levelsPending then return end
    for f in pairs(frames) do
        if f.RingFrame and not f.fuiSample then Ring.SetLevels(f) end
    end
end

-- Lays out the ring, portrait, discs and extras (called from UnitFrames' LayoutBars)
function Ring.Layout(f)
    local ring = Build(f)
    local g = Geometry(f)
    -- FlareUI Style: no plate (Forever Style lays it out from LayoutBars)
    if not Ring.Plate(f) then Ring.HidePlate(f) end
    local left = g.side == "LEFT"
    local blizz = BLIZZ[Kind(f)]
    if not f.fuiSample then frames[f] = true Ring.SyncEvents() end

    Ring.SetLevels(f)
    for _, key in ipairs(RING_ICONS) do
        local region = f[key]
        if region then
            -- where it goes back to (Reset)
            if not region.ringHome then region.ringHome = region:GetParent() end
            -- the PvP crest, and the party's role icon in its place, over the level disc
            region:SetParent((key == "PvPIcon" or key == "RoleIcon") and ring.PvP or ring.Icons)
        end
    end

    ring:ClearAllPoints()
    ring:SetSize(g.D, g.D)
    local plate = Ring.Plate(f)
    local perArt = PlateScale(g.D)
    local outX, down = Ring.PAINTED.out * perArt, Ring.PAINTED.down * perArt
    -- Forever Style: where Blizzard's art has it on the plate. FlareUI Style: the painted circle on the
    -- bars' middle, so the ring and all its elements move by that much
    local x, y = left and g.centre or -g.centre, plate and PLATE.ringRise * g.s or down
    if not plate then x = x + (left and outX or -outX) end
    ring:SetPoint("CENTER", f, left and "LEFT" or "RIGHT", x, y)
    ring.Centre:ClearAllPoints()
    ring.Centre:SetSize(g.D, g.D)
    ring.Centre:SetPoint("CENTER", ring, "CENTER", left and -outX or outX, -down)
    ring.Art:ClearAllPoints()
    ring.Art:SetSize(RING_FILE_SIZE * perArt, RING_FILE_SIZE * perArt)
    ring.Art:SetPoint("CENTER", ring.Centre, "CENTER")
    if left then ring.Art:SetTexCoord(1, 0, 0, 1) else ring.Art:SetTexCoord(0, 1, 0, 1) end
    -- Blizzard's gold ring in Forever's bronze, the same in both ring styles (Ring.PLATE_TINT)
    Ring.TintPlateArt(ring.Art)
    ring:Show()
    -- the tint follows the art exactly
    ring.Tint:SetTexture(ring.Art:GetTexture())
    ring.Tint:SetTexCoord(ring.Art:GetTexCoord())
    ring.Tint:ClearAllPoints()
    ring.Tint:SetAllPoints(ring.Art)
    ring.TintMask:SetSize(g.D * TINT_RIM_SHARE, g.D * TINT_RIM_SHARE)
    -- (pcall: a copy inside Blizzard's aura button is locked to addon code while a secret aura is in it)
    for holder in pairs(ring.DispelTints or {}) do pcall(Ring.SyncDispelTint, ring, holder) end
    if ring.Hit then
        SetHit(ring.Hit, true, f, g, 0, 0, g.D, g.D)
        Ring.FitSelection(f)
    end

    local size = g.D * PORTRAIT_SHARE
    f.Portrait:ClearAllPoints()
    f.Portrait:SetSize(size, size)
    f.Portrait:SetPoint("CENTER", ring.Centre, "CENTER", 0, 0)
    ring.PortraitBack:ClearAllPoints()
    ring.PortraitBack:SetSize(g.D * PORTRAIT_BACK_SHARE, g.D * PORTRAIT_BACK_SHARE)
    ring.PortraitBack:SetPoint("CENTER", ring.Centre, "CENTER", 0, 0)
    if not f.Portrait.ringMasked then
        f.Portrait.Tex:AddMaskTexture(ring.PortraitMask)
        f.Portrait.ringMasked = true
    end
    Ring.SyncBack(f)
    if f.PortraitDivider then f.PortraitDivider:Hide() end

    if blizz.corner then
        SetAtlasSafe(ring.Corner, blizz.corner.atlas)
        PlaceRegion(f, g, ring.Corner, blizz.corner)
        SetAtlasSafe(ring.Attack, blizz.attack.atlas)
        PlaceRegion(f, g, ring.Attack, blizz.attack)
    end
    ring.PvPDisc:ClearAllPoints()
    local px, py, pw, ph = PvPSpot(f, g)
    if px then
        ring.PvPDisc:SetSize(pw, ph)
        ring.PvPDisc:SetPoint("CENTER", ring, "CENTER", px, py)
    end

    -- FlareUI Style only: on Forever Style's plate the ring stands past the frame's end
    if ring.hasArt and not Ring.Plate(f) then ApplyBarHole(f, ring) else RemoveBarHole(ring) end

    Ring.LayoutLevel(f, g)
    Ring.Update(f)
end

-- the level in its disc (always shown in this style)
function Ring.LayoutLevel(f, g)
    local ring = f.RingFrame
    if not ring then return end
    g = g or Geometry(f)
    local e = BLIZZ[Kind(f)].level
    local placed = PlaceRegion(f, g, ring.Disc, e)
    -- Level Disc Scale (each frame's Edit Mode Text section; unset, the old shared size)
    local db, own = GetDb(), Db(f)
    local size = math.min(1, math.max(0.5, tonumber(own and own.levelSize) or tonumber(db and db.levelSize) or 1))
    -- a little under its atlas size, round the same centre
    local w, h = ring.Disc:GetSize()
    ring.Disc:SetSize(w * LEVEL_SCALE * size, h * LEVEL_SCALE * size)
    -- the skull and the number at the disc's own scale
    local k = g.D / BLIZZ[e.frame or Kind(f)].D * LEVEL_SCALE * size
    if SetAtlasSafe(ring.Skull, SKULL) then
        local info = C_Texture.GetAtlasInfo(SKULL)
        ring.Skull:SetSize(info.width * k, info.height * k)
    end
    -- Show Level: the disc goes with the number
    local udb = Db(f)
    ring.Disc:SetShown(udb and udb.showLevel and true or false)
    SetDiscHole(f, ring, placed and ring.Disc:IsShown(), w * LEVEL_SCALE * size)
    local dx, dy, dw, dh = Place(f, g, e)
    if ring.DiscHit then
        if dx then SetHit(ring.DiscHit, ring.Disc:IsShown(), f, g, dx, dy, dw * size, dh * size)
        else SetHit(ring.DiscHit, false) end
    end
    Ring.FitSelection(f)   -- (the portrait and the disc placed: Edit Mode's box round them)
    f.Level:SetParent(ring.Disc)
    f.Level:ClearAllPoints()
    f.Level:SetJustifyH("CENTER")
    f.Level:SetPoint("CENTER", ring.Disc, "CENTER", 0, 0)
    -- through FlareUI's font setter: a file not loaded yet falls back to the client's font and
    -- retries; a raw SetFont left the party tiles' level (no font of its own) blank
    ns.SetFontUnscaled(f.Level, LEVEL_FONT, math.max(8, math.floor(LEVEL_FONT_SIZE * k + 0.5)), "")
    f.Level:SetShadowOffset(1, -1)
    f.Level:SetShadowColor(0, 0, 0, 1)
end

-- Forever Faces ("Forever 3D Portraits", folder ForeverFaces) draws its model under our frame: with it
-- loaded, the ring's black disc goes while the portrait is 2D ("3d"), so its model shows through.
-- mode: the portrait mode (UnitFrames.lua / PartyFrames.lua); none keeps the last one (a ring layout)
function Ring.SyncBack(f, mode)
    local ring = f.RingFrame
    if not (ring and ring.PortraitBack) then return end
    if mode then ring.backMode = mode end
    if Ring.ffOn == nil then
        Ring.ffOn = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("ForeverFaces") and true or false
    end
    -- (only while the ring is on: Ring.Reset hides the disc)
    if not f.Portrait.ringMasked then return end
    ring.PortraitBack:SetShown(not (ring.backMode == "3d" and Ring.ffOn))
end

--------------------------------------------------
-- 5b. FOREVER STYLE: THE FRAME PLATE
-- Forever's plate: the slots' wood behind the bars, the rims in front of them. Ends keep their art size,
-- middles stretch. Mirrored when the ring is on the left.
--------------------------------------------------
-- an edge in art pixels -> its anchor on the frame: the side it hangs from and the offset
local function EdgeX(x, s)
    if x <= PLATE.cutX[2] then return "LEFT", (x - PLATE.x0) * s end
    return "RIGHT", (x - PLATE.x1) * s
end
local function EdgeY(y, s, rows)
    if y <= PLATE.cutY[2] then return "TOP", (RowY(PLATE.y0, rows) - RowY(y, rows)) * s end
    return "BOTTOM", (RowY(PLATE.y1, rows) - RowY(y, rows)) * s
end

-- Puts a region over art rect x1..x2, y1..y2 of the plate (flip: mirrored, ring on the left;
-- rows: the row sizes to use, else the frame's)
local function PlaceOnPlate(region, f, s, flip, x1, x2, y1, y2, rows)
    rows = rows or f.plateRows
    local lSide, lx = EdgeX(x1, s)
    local rSide, rx = EdgeX(x2, s)
    local tSide, ty = EdgeY(y1, s, rows)
    local bSide, by = EdgeY(y2, s, rows)
    if flip then
        -- the art's left edge becomes the frame's right edge
        local function other(side) return side == "LEFT" and "RIGHT" or "LEFT" end
        lSide, lx, rSide, rx = other(rSide), -rx, other(lSide), -lx
    end
    region:ClearAllPoints()
    region:SetPoint("TOPLEFT", f, tSide .. lSide, lx, ty)
    region:SetPoint("BOTTOMRIGHT", f, bSide .. rSide, rx, by)
end

local function BuildPlate(f)
    if f.PlateFrame then return f.PlateFrame end
    local NoSnap = Ring.NoSnap
    local plate = CreateFrame("Frame", nil, f)
    plate:SetAllPoints(f)
    -- the rims: over the bars and their overlays (the Border's level, which the plate hides), under the texts
    plate.Front = CreateFrame("Frame", nil, plate)
    plate.Front:SetAllPoints(f)
    plate.pieces = {}
    for i = 1, (#PLATE.cutX - 1) * (#PLATE.cutY - 1) do
        plate.pieces[i] = NoSnap(plate.Front:CreateTexture(nil, "OVERLAY", nil, -6))
    end
    -- the player's: the second power slot's corner under the ring (PLATE.two)
    if f.ShiftMana or (f.fuiUnit == "player" and not f.fuiSample and not f.ctx) then
        plate.underFrom = #plate.pieces
        plate.pieces[plate.underFrom + 1] = NoSnap(plate.Front:CreateTexture(nil, "OVERLAY", nil, -7))
    end
    -- the wood of the name box, health, power and second power slots
    plate.backs = {}
    for i = 1, 4 do
        local back = plate:CreateTexture(nil, "BACKGROUND")
        back:SetTexture(PLATE.file)
        back:SetTexCoord(unpack(PLATE.wood))
        Ring.TintPlateArt(back)
        back:SetAlpha(i == 1 and 0.5 or 0.7)
        plate.backs[i] = back
    end
    -- Threat / Combat Glow on the plate: a lit copy of its art over it, tinted and
    -- pulsing with the ring's tint (one animation group, so every piece beats together). Added
    -- light: the bright metal glows, the dark slots stay dark.
    plate.glow, plate.GlowFades = {}, {}
    plate.GlowPulse = plate.Front:CreateAnimationGroup()
    plate.GlowPulse:SetLooping("BOUNCE")
    for i = 1, #plate.pieces do
        local g = NoSnap(plate.Front:CreateTexture(nil, "OVERLAY", nil, 5))
        g:SetBlendMode("ADD")
        g:SetDesaturated(true)
        g:Hide()
        plate.glow[i] = g
        local fade = plate.GlowPulse:CreateAnimation("Alpha")
        fade:SetTarget(g)
        fade:SetFromAlpha(STATUS_PULSE[1])
        fade:SetToAlpha(STATUS_PULSE[2])
        fade:SetDuration(STATUS_PULSE[3])
        fade:SetSmoothing("IN_OUT")
        plate.GlowFades[i] = fade
    end
    -- the name box's reaction glow, and an anchor for the name
    plate.Strip = plate:CreateTexture(nil, "BORDER")
    plate.StripPulse = plate:CreateAnimationGroup()
    plate.StripPulse:SetLooping("BOUNCE")
    plate.StripFade = plate.StripPulse:CreateAnimation("Alpha")
    plate.StripFade:SetTarget(plate.Strip)
    plate.StripFade:SetFromAlpha(FIGHT_PULSE[1])
    plate.StripFade:SetToAlpha(FIGHT_PULSE[2])
    plate.StripFade:SetDuration(FIGHT_PULSE[3])
    plate.StripFade:SetSmoothing("IN_OUT")
    plate.NameBox = CreateFrame("Frame", nil, plate)
    f.PlateFrame = plate
    return plate
end

-- A bar over its slot in the frame's Bar Texture (FlareUI Dark: the plate's own bar art); the
-- fill direction must be set first
local function PlaceBar(bar, f, s, flip, slot)
    PlaceOnPlate(bar, f, s, flip, slot[1], slot[2], slot[3], slot[4])
    -- for the heal and absorb overlays (LayoutIndicators): the bar's length
    local length = (f:GetWidth() or 0) - ((slot[1] - PLATE.x0) + (PLATE.x1 - slot[2])) * s
    bar.FlareUI_PlateInset = { length = length }
    local udb = Db(f)
    local name = udb and udb.texture
    if name == "FlareUI Light" and bar:GetReverseFill() then
        -- the light art's own right-to-left copy, as GetBarTexture picks off the plate
        bar:SetStatusBarTexture("Interface\\AddOns\\FlareUI\\Media\\Bars\\FlareUI-Forever-Bright-Mirrored.tga")
    elseif name and name ~= "" and name ~= "FlareUI Dark" and LSM:IsValid("statusbar", name) then
        bar:SetStatusBarTexture(LSM:Fetch("statusbar", name))
    else
        bar:SetStatusBarTexture(bar:GetReverseFill() and slot.mirrored or slot.tex)
    end
    if bar.bg then bar.bg:SetAlpha(0) end   -- the slot is the background
end

-- A piece of the plate, and its lit copy, with art rect x1..x2, y1..y2 of a file (art: PLATE or PLATE.two)
local function DrawPiece(f, plate, i, art, s, flip, x1, x2, y1, y2, rows)
    local u1, u2 = x1 / art.fileW, x2 / art.fileW
    if flip then u1, u2 = u2, u1 end
    local v1, v2 = (y1 - art.fromY) / art.fileH, (y2 - art.fromY) / art.fileH
    local tex, g = plate.pieces[i], plate.glow[i]
    tex:SetTexture(art.file)
    tex:SetTexCoord(u1, u2, v1, v2)
    PlaceOnPlate(tex, f, s, flip, x1, x2, y1, y2, rows)
    g:SetTexture(art.file)
    g:SetTexCoord(u1, u2, v1, v2)
    PlaceOnPlate(g, f, s, flip, x1, x2, y1, y2, rows)
    Ring.TintPlateArt(tex)
end

-- The second power slot (PLATE.two), over the last row's pieces and on under the ring; off: the piece
-- under the ring draws nothing
local function LayoutTwoSlots(f, plate, s, flip, two)
    local T = PLATE.two
    if two then
        local cols = #PLATE.cutX - 1
        local first = (#PLATE.cutY - 2) * cols
        for col = 1, cols do
            DrawPiece(f, plate, first + col, T, s, flip, PLATE.cutX[col], PLATE.cutX[col + 1], T.from, T.to, PLATE.rowDelta)
        end
    end
    if not plate.underFrom then return end
    local i = plate.underFrom + 1
    if two then
        DrawPiece(f, plate, i, T, s, flip, T.under[1], T.under[2], T.from, T.to, PLATE.rowDelta)
        plate.pieces[i]:Show()
    else
        plate.pieces[i]:SetTexture(nil)
        plate.glow[i]:SetTexture(nil)
    end
end

-- The slots' wood under the bars; a slot not in use has none
local function LayoutBacks(f, plate, s, flip, power, two)
    local slots = { PLATE.back, power > 0 and PLATE.health or PLATE.healthFull, power > 0 and PLATE.power or false,
                    two and PLATE.two.slot or false }
    for i, back in ipairs(plate.backs) do
        local slot = slots[i]
        if slot then PlaceOnPlate(back, f, s, flip, slot[1], slot[2], slot[3], slot[4]) end
        back:SetShown(slot and true or false)
    end
end

-- How far the second power slot reaches below the frame (0: not shown)
function Ring.PlateDrop(f)
    return f and f.PlateFrame and f.PlateFrame:IsShown() and f.plateDrop or 0
end
-- the room it needs while its option is on, shown or not
function Ring.PlateReserve(f)
    local udb = f and f.ShiftMana and Db(f)
    local test = ns.UnitFrames and ns.UnitFrames.shiftTest
    if not (udb and (udb.shiftMana or test) and Ring.Plate(f)) then return 0 end
    return PLATE.two.drop * Geometry(f).s
end

-- Lays out the plate and puts the bars in its slots (Forever Style)
function Ring.LayoutPlate(f)
    local g = Geometry(f)
    local s, flip = g.s, g.side == "LEFT"
    local plate = BuildPlate(f)
    plate:SetFrameLevel(f:GetFrameLevel())
    plate.Front:SetFrameLevel(f:GetFrameLevel() + 4)
    plate:Show()
    local power = Ring.PlatePower(f)
    f.plateRows = PlateRows(power)
    local UF = ns.UnitFrames
    local two = f.ShiftMana and UF and UF.ShiftManaShown and UF.ShiftManaShown(f) or nil
    f.plateDrop = two and PLATE.two.drop * s or 0
    do
        local cx, cy, i = PLATE.cutX, PLATE.cutY, 0
        local cols = #cx - 1
        for row = 1, #cy - 1 do
            for col = 1, cols do
                i = i + 1
                local rows = col == cols and PLATE.rowDelta or f.plateRows
                DrawPiece(f, plate, i, PLATE, s, flip, cx[col], cx[col + 1], cy[row], cy[row + 1], rows)
                -- (a row folded away by Power Height Off has no height)
                plate.pieces[i]:SetShown((cy[row + 1] - cy[row]) + (rows[row] or 0) > 0)
            end
        end
    end
    LayoutTwoSlots(f, plate, s, flip, two)
    LayoutBacks(f, plate, s, flip, power, two)
    plate.glowOn = nil   -- the lit copy's art was set again: Ring.PlateGlow redoes its colour
    for holder in pairs(plate.dispelCopies or {}) do Ring.SyncPlateDispel(plate, holder) end
    local n = PLATE.name
    PlaceOnPlate(plate.NameBox, f, s, flip, n[1], n[2], n[3], n[4])
    -- the glow's atlas has clear edges round its colour: they hang outside the name box, as on
    -- Blizzard's frame, so the colour fills the box at any Width
    if SetAtlasSafe(plate.Strip, PLATE.strip) then
        local art = C_Texture.GetAtlasInfo(PLATE.strip)
        local left = n[1] - (PLATE.stripRight - art.width)
        local right = PLATE.stripRight - n[2]
        local top = n[3] - PLATE.stripTop
        local bottom = PLATE.stripTop + art.height - n[4]
        local boxW = (f:GetWidth() or 0) - ((n[1] - PLATE.x0) + (PLATE.x1 - n[2])) * s
        local rows = f.plateRows
        local boxH = (f:GetHeight() or 0) - ((RowY(n[3], rows) - RowY(PLATE.y0, rows)) + (RowY(PLATE.y1, rows) - RowY(n[4], rows))) * s
        local kx = boxW / (art.width - left - right)
        local ky = boxH / (art.height - top - bottom)
        plate.Strip:ClearAllPoints()
        plate.Strip:SetPoint("TOPLEFT", plate.NameBox, "TOPLEFT", -left * kx, top * ky)
        plate.Strip:SetPoint("BOTTOMRIGHT", plate.NameBox, "BOTTOMRIGHT", right * kx, -bottom * ky)
    else
        plate.Strip:Hide()
    end
    local strip, line = f.ShiftMana, f.ShiftManaSeparator
    if strip then
        -- Mana on Shapeshift: in the plate's second power slot, which has its own divider
        if two then
            strip:SetReverseFill(f.Power:GetReverseFill())
            PlaceBar(strip, f, s, flip, PLATE.two.slot)
        end
        strip:SetShown(two and true or false)
        line:Hide()
    end
    if power > 0 then
        PlaceBar(f.Health, f, s, flip, PLATE.health)
        PlaceBar(f.Power, f, s, flip, PLATE.power)
        f.Power:Show()
    else
        -- Power Height Off: the health bar down to the power slot's bottom
        PlaceBar(f.Health, f, s, flip, PLATE.healthFull)
        f.Power:Hide()
    end
    Ring.UpdatePlate(f)
end

-- the dispel highlight tints the plate's bronze too: a grey copy of the plate's art
-- over it in the debuff type's colour, drawn as the portrait ring's dispel tint (DispelTint) so both
-- read as one colour and beat as one (added light washed blue out to white on the bronze). Its own
-- copy: Blizzard shows and tints these for a dispellable debuff. At the rims' level, over the bars like
-- them. parent: the highlight's frame, which pulses. Each piece
-- sits on its plate piece; LayoutPlate keeps their art in step.
function Ring.DispelPlate(f, parent)
    local plate = f.PlateFrame
    local holder = parent and parent.FlareUI_PlateDispel
    if not (plate and plate.pieces and parent) then
        if holder then holder:Hide() end
        return nil
    end
    if not holder then
        holder = CreateFrame("Frame", nil, parent)
        holder.tex = {}
        for i, piece in ipairs(plate.pieces) do
            local tex = Ring.NoSnap(holder:CreateTexture(nil, "OVERLAY"))
            tex:SetAllPoints(piece)
            tex:SetBlendMode("BLEND")
            tex:SetDesaturated(true)
            holder.tex[i] = tex
        end
        parent.FlareUI_PlateDispel = holder
        plate.dispelCopies = plate.dispelCopies or setmetatable({}, { __mode = "k" })
        plate.dispelCopies[holder] = true
    end
    holder:SetAllPoints(plate)
    holder:SetFrameLevel(plate.Front:GetFrameLevel())
    holder:Show()
    Ring.SyncPlateDispel(plate, holder)
    return holder.tex
end
-- the copy takes each piece's art and cut (pcall: a copy inside Blizzard's aura button is locked to
-- addon code while a secret aura is in it)
function Ring.SyncPlateDispel(plate, holder)
    for i, tex in ipairs(holder.tex) do
        local piece = plate.pieces[i]
        if piece then
            pcall(function()
                tex:SetTexture(piece:GetTexture())
                tex:SetTexCoord(piece:GetTexCoord())
            end)
        end
    end
end

-- Forever Style's Power Height (art pixels, 0 = Off) for this frame; Off on a party tile Only Mana Power Bars
-- leaves without one
function Ring.PlatePower(f)
    if f.noPowerBar then return 0 end
    local udb = Db(f)
    return Ring.PlatePowerValue(udb and udb.platePower)
end
-- a stored platePower, read: nil the default, 0 Off, else within the slider's steps
function Ring.PlatePowerValue(p)
    local P = Ring.PLATE_POWER
    if type(p) ~= "number" then return P.default end
    if p < P.min then return 0 end
    return math.min(P.max, math.floor(p + 0.5))
end
-- the plate's power number: only on a power bar tall enough for it
function Ring.PlatePowerText(f)
    return Ring.PlatePower(f) >= 6
end

-- the name box's glow in the unit's reaction colour; a player character's in their class colour while
-- the frame's Class Colours or Class Colour Name Box is on. None on your own frame, as Blizzard's,
-- nor on the pet's.
function Ring.UpdatePlate(f)
    local plate = f.PlateFrame
    if not (plate and plate:IsShown()) then return end
    local unit = f.fuiUnit
    local K = ns.UnitFrames and ns.UnitFrames.Kit
    if unit == "player" and not f.fuiSample then return Ring.FightStrip(f) end
    if unit == "player" or unit == "pet" or f.fuiSample or not UnitExists(unit) then
        plate.Strip:Hide()
        return
    end
    local isPlayer = UnitIsPlayer(unit)
    -- Class Colour Name Box (udb.nameBoxClass, off): the class colour without Class Colours, so
    -- the bar can tint by health from green while the name box keeps the class
    local udb = Db(f)
    local classBox = ns.ClassColorsOn(udb) or (udb and udb.nameBoxClass)
    if canaccessvalue(isPlayer) and isPlayer and K and K.GetHealthColor and classBox then
        local r, g, b = K.GetHealthColor(unit, true)
        plate.Strip:SetVertexColor(r, g, b, 1)
        plate.Strip:Show()
        return
    end
    local r, g, b = UnitSelectionColor(unit)
    plate.Strip:SetVertexColor(r, g, b, 1)
    plate.Strip:Show()
end

-- Your own name box: empty, as Blizzard's, but red and pulsing with the ring while you are in a fight
-- with Combat Glow on (ring.fightStrip, set by Ring.Update). Class Colour Name Box (udb.nameBoxClass,
-- off): out of a fight it holds your class colour, as the target's and party's do.
function Ring.FightStrip(f)
    local plate, ring = f.PlateFrame, f.RingFrame
    if not (plate and plate.StripPulse) then return end
    if ring and ring.fightStrip and plate:IsShown() then
        local c = FIGHT_PULSE.STRIP
        plate.Strip:SetVertexColor(c[1], c[2], c[3], 1)
        if not plate.stripFight then
            plate.stripFight = true
            plate.Strip:Show()
            Ring.SyncPulses(f)
        end
        return
    end
    plate.stripFight = nil
    plate.StripPulse:Stop()
    local udb = Db(f)
    local K = ns.UnitFrames and ns.UnitFrames.Kit
    if plate:IsShown() and udb and udb.nameBoxClass and K and K.GetHealthColor then
        local r, g, b = K.GetHealthColor("player", true)
        plate.Strip:SetVertexColor(r, g, b, 1)
        plate.Strip:SetAlpha(1)
        plate.Strip:Show()
    else
        plate.Strip:Hide()
    end
end

-- the name box, for the name to sit in (nil off the plate)
function Ring.NameBox(f)
    return f.PlateFrame and f.PlateFrame:IsShown() and f.PlateFrame.NameBox or nil
end

local function HidePlate(f)
    if not f.PlateFrame then return end
    f.PlateFrame:Hide()
    if f.Health.bg then f.Health.bg:SetAlpha(1) end
    if f.Power.bg then f.Power.bg:SetAlpha(1) end
    f.Health.FlareUI_PlateInset, f.Power.FlareUI_PlateInset = nil, nil
    f.plateDrop = nil
end
Ring.HidePlate = HidePlate

-- back to Addon Style: levels, parents and masks as UnitFrames made them
function Ring.Reset(f)
    HidePlate(f)
    local ring = f.RingFrame
    if not ring then return end
    frames[f] = nil
    Ring.SyncEvents()
    local level = f:GetFrameLevel()
    ring:Hide()
    RemoveBarHole(ring)
    if ring.Hit then SetHit(ring.Hit, false) end
    if ring.DiscHit then SetHit(ring.DiscHit, false) end
    Ring.FitSelection(f)   -- (no ring: the box back on the frame)
    f.Level:SetAlpha(1)
    f.Portrait:SetFrameLevel(level + 1)
    f.Overlay:SetFrameLevel(level + 5)
    f.auraLift = nil
    if ns.UnitFrames and ns.UnitFrames.RestackAuras then ns.UnitFrames.RestackAuras(f) end
    f.Level:SetParent(f.Overlay)
    ring.Disc:Hide()
    SetDiscHole(f, ring, false)
    for _, key in ipairs(RING_ICONS) do
        local region = f[key]
        if region then region:SetParent(region.ringHome or f.Overlay) end
    end
    ring.PortraitBack:Hide()
    if f.Portrait.ringMasked then
        f.Portrait.Tex:RemoveMaskTexture(ring.PortraitMask)
        f.Portrait.ringMasked = nil
    end
end

-- the mouse is on the ring or level disc
function Ring.MouseOverHit(f)
    local ring = f.RingFrame
    if not (ring and ring.Hit) then return false end
    return (ring.Hit:IsShown() and ring.Hit:IsMouseOver()) or (ring.DiscHit:IsShown() and ring.DiscHit:IsMouseOver()) or false
end

-- An icon's place on the ring: point, relativeTo, relativePoint, x, y, width, height; nil without one
function Ring.IconSpot(f, key)
    local entryKey = ICON_KEYS[key]
    local e = entryKey and BLIZZ[Kind(f)] and BLIZZ[Kind(f)][entryKey]
    if not e or not f.RingFrame then return nil end
    local g = Geometry(f)
    local dx, dy, w, h
    if key == "pvp" or key == "role" then
        -- the crest's atlas size against the disc's
        dx, dy, w, h = PvPSpot(f, g)
        local crest, disc = C_Texture.GetAtlasInfo(PVP_ICONS.Horde), C_Texture.GetAtlasInfo(SMALL_CIRCLE)
        if dx and crest and disc and crest.width and disc.width and disc.width > 0 then
            w, h = w * crest.width / disc.width, h * crest.height / disc.height
        end
        -- a party's role icon: square, the crest's width
        if key == "role" and w then h = w end
    else
        dx, dy, w, h = Place(f, g, e)
    end
    if not dx then return nil end
    -- the crown: 2 px under the frame's top edge, clear of the auras above
    -- (from the frame's middle: FlareUI Style's ring frame stands a little above it)
    if key == "leader" then dy = g.H / 2 - 2 - (Ring.Plate(f) and 0 or Ring.PAINTED.down * PlateScale(g.D)) end
    -- the raid marker: smaller than Blizzard's and a little lower, clear of Show Threat's number
    if key == "raidIcon" then w, h, dy = w * 0.75, h * 0.75, dy - 3 end
    -- the flag carriers' faction crest: big, centred on the ring's outer edge
    if key == "role" and f.ctx and f.ctx.factionIcon then
        local size = g.D * 0.75   -- three quarters of the ring's width
        dx, dy, w, h = (g.side == "RIGHT" and 1 or -1) * (g.R + size * 0.2), 0, size, size
    end
    return "CENTER", f.RingFrame, "CENTER", dx, dy, w, h
end

--------------------------------------------------
-- 6. STATE ART
--------------------------------------------------
-- the Ticker: the PvP countdown
local function Tick(ticker, elapsed)
    local ring = ticker:GetParent()
    local busy = false
    if ring.pvpEnd then
        ring.pvpElapsed = (ring.pvpElapsed or 0) + elapsed
        if ring.pvpElapsed >= 0.2 then
            ring.pvpElapsed = 0
            local left = ring.pvpEnd - GetTime()
            if left < 0 then
                ring.pvpEnd = nil
                ring.PvPTimer:Hide()
            else
                ring.PvPTimer:SetFormattedText(SecondsToTimeAbbrev(math.floor(left)))
            end
        end
        busy = ring.pvpEnd ~= nil
    end
    if not busy then ticker:SetScript("OnUpdate", nil) end
end

local function StartTicker(ring)
    if not ring.Ticker:GetScript("OnUpdate") then ring.Ticker:SetScript("OnUpdate", Tick) end
end

-- the PvP timer, and its Edit Mode sample
local function UpdateExtras(f)
    local ring = f.RingFrame
    local editing = ns.EditPreviewing()
    if ring.PvPTimer then
        local on = IconOn(f, "pvpTimer")
        if on and Readable(IsPVPTimerRunning()) then
            local ms = Readable(GetPVPTimer())
            ring.pvpEnd = ms and GetTime() + ms / 1000 or nil
            ring.pvpElapsed = 1   -- the text at once
            ring.PvPTimer:SetShown(ring.pvpEnd ~= nil)
            if ring.pvpEnd then StartTicker(ring) end
        elseif on and editing then
            ring.pvpEnd = nil
            ring.PvPTimer:SetFormattedText(SecondsToTimeAbbrev(299))
            ring.PvPTimer:Show()
        else
            ring.pvpEnd = nil
            ring.PvPTimer:Hide()
        end
    end
end

-- The state art: PvP crest, elite / rare frame, skull, status glow, corner piece, combat swords and
-- the threat flash. Secret values hide the art.
function Ring.Update(f)
    local ring = f.RingFrame
    if not ring or not Ring.Applies(f) then return end
    Ring.UpdatePlate(f)
    -- a preview's sample has no unit state to show
    if f.fuiSample then return end
    -- Keep badge art, hit region and portrait cutout in sync after a live setting change.
    local udb = Db(f)
    local showLevel = udb and udb.showLevel and true or false
    if not InCombatLockdown() and ring.Disc:IsShown() ~= showLevel then Ring.LayoutLevel(f) end
    local unit, kind = f.fuiUnit, Kind(f)
    local blizz = BLIZZ[kind]
    local exists = Readable(UnitExists(unit))
    -- a boss tile's Edit Mode sample (f.sample): its art as a live boss would have it
    local sample = ns.EditPreviewing() and f.ringKind and f.sample

    -- PvP: the frame's PvP icon, re-arted as Forever's crest
    if blizz.pvp and f.PvPIcon then
        local shown = f.PvPIcon:IsShown()
        if shown then
            local ffa = Readable(UnitIsPVPFreeForAll(unit))
            local faction = Readable(UnitFactionGroup(unit))
            local atlas = ffa and PVP_ICONS.FFA or PVP_ICONS[faction or ""]
            if atlas then SetAtlasSafe(f.PvPIcon, atlas) end
        end
        -- the combo arc starts higher while the crest shows (Blizzard's alternate start)
        local combo = _G.ComboFrame
        if kind == "target" and ring.comboPvP ~= nil and ring.comboPvP ~= (shown and true or false)
            and combo and combo:GetParent() == f then
            Ring.PlaceCombo(combo, f)
        end
    end

    -- the elite / rare frame, as Forever picks it (gold elite, silver rare, winged gold boss)
    ring.Boss:Hide()
    -- not on the flag carriers (ctx.noRank): they borrow the boss ring, not its art
    if blizz.boss and not (f.ctx and f.ctx.noRank) and (exists or sample) and GetBossPortraitFrameData then
        local ok, atlas, ox, oy
        if sample then
            ok, atlas, ox, oy = true, Ring.SampleBossArt(f.index)
        else
            local classification = Readable(UnitClassification(unit))
            ok, atlas, ox, oy = pcall(GetBossPortraitFrameData, unit, classification)
        end
        if ok and atlas and SetAtlasSafe(ring.Boss, atlas) then
            local g = Geometry(f)
            local info = C_Texture.GetAtlasInfo(atlas)
            -- TOPRIGHT at Blizzard's frame's top-right corner plus Forever's offsets
            local e = { point = "TOPRIGHT", x = BLIZZ_FRAME_W + (ox or 0), y = oy or 0 }
            local dx, dy, w, h = Place(f, g, e, atlas)
            if dx then
                ring.Boss:ClearAllPoints()
                ring.Boss:SetSize(w, h)
                ring.Boss:SetPoint("CENTER", ring, "CENTER", dx, dy)
                if g.side ~= blizz.side then ring.Boss:SetTexCoord(1, 0, 0, 1) else ring.Boss:SetTexCoord(0, 1, 0, 1) end
                -- the dragon in the same bronze as the ring
                Ring.TintPlateArt(ring.Boss)
                ring.Boss:SetShown(info ~= nil)
            end
        end
    end

    -- the level disc's skull for a "??" unit (10+ levels higher): target and focus with "High Level
    -- Skull" on; a red "??" everywhere else
    local level = Readable(ns.UnitShownLevel(unit))
    -- (the boss tiles too, Boss > Icons > High Level Skull)
    local isBoss = type(f.fuiUnit) == "string" and f.fuiUnit:find("^boss") ~= nil
    local skull = exists and level and level <= 0 and (f.fuiUnit == "target" or f.fuiUnit == "focus" or isBoss)
        and IconOn(f, "highSkull", true) or false
    ring.Skull:SetShown(skull and ring.Disc:IsShown())
    f.Level:SetAlpha(skull and 0 or 1)

    -- the player: the ring tinted red and swords in combat, else gold and the corner piece resting.
    -- The red with Combat Glow (Look), the gold with the Resting icon's Show switch.
    if kind == "player" then
        local combat = Readable(UnitAffectingCombat("player"))
        local resting = not combat and Readable(IsResting())
        local color
        if combat then
            color = Ring.GlowOn(f, "combatGlow") and STATUS_COMBAT or nil
        elseif resting then
            color = IconOn(f, "rest", true) and STATUS_RESTING or nil
        end
        -- entering a fight: the tint flares first (ApplyTint)
        if combat and color and not ring.wasFighting then ring.flarePending = true end
        ring.wasFighting = combat and true or false
        ring.fightStrip = combat and Ring.GlowOn(f, "combatGlow") and true or false
        Ring.FightStrip(f)
        -- the tint itself is applied by UpdateThreat below (threat, when there is any, comes first)
        ring.statusColor = color
        -- the player's level is white, as on Blizzard's frame
        f.Level:SetTextColor(1, 1, 1)
        ring.Corner:SetShown(resting and true or false)
        ring.Attack:SetShown(combat and true or false)
    end

    UpdateExtras(f)

    Ring.UpdateThreat(f)
end

-- Threat: the ring's border tinted in Blizzard's colours, pulsing; else the player's rest / combat
-- colour. Tiles off the plate use their border instead; on it a party member flashes for its own
-- aggro, a boss for the player's threat on it.
-- The plate's lit copy (Forever Style): shown in the tint's colour, or hidden
function Ring.PlateGlow(f, color)
    local plate = f and f.PlateFrame
    if not (plate and plate.glow) then return end
    local on = color and plate:IsShown()
    -- (threat events come often in a fight: the same state again leaves the pieces as they are)
    local r, gg, b = on and color[1], on and color[2], on and color[3]
    if plate.glowOn == (on and true or false) and plate.glowR == r and plate.glowG == gg and plate.glowB == b then return end
    plate.glowOn, plate.glowR, plate.glowG, plate.glowB = on and true or false, r, gg, b
    for _, g in ipairs(plate.glow) do
        if on then g:SetVertexColor(color[1], color[2], color[3]) end
        g:SetShown(on and true or false)
    end
    if not on then plate.GlowPulse:Stop() end
end

-- every pulse of one frame starts together, so the ring, the plate and the border (Threat / Combat
-- Glow, UnitFrames.lua UF.SetBorderGlow) are bright at the same moment
-- (a numeric loop: a frame without a ring or plate leaves nil holes, where ipairs would stop)
function Ring.SyncPulses(f)
    local ring = f and f.RingFrame
    local plate = f and f.PlateFrame
    local border = f and f.Border and f.Border.FlareUI_Pulse
    local groups = { ring and ring.Tint and ring.Tint:IsShown() and ring.Pulse,
                     plate and plate.glow and plate.glow[1] and plate.glow[1]:IsShown() and plate.GlowPulse,
                     border and border:IsPlaying() and border,
                     plate and plate.StripPulse and plate.Strip:IsShown() and f.fuiUnit == "player" and plate.StripPulse }
    for i = 1, 4 do
        local group = groups[i]
        if group then group:Stop(); group:Play() end
    end
end

-- the pulse's shape (low, high, seconds each way) on the ring's tint and the plate's glow; true when it changed
local function SetPulseShape(f, shape)
    local ring, plate = f.RingFrame, f.PlateFrame
    if ring.pulseShape == shape or not ring.PulseFade then return false end
    ring.pulseShape = shape
    local fades = { ring.PulseFade }
    for _, fade in ipairs(plate and plate.GlowFades or {}) do fades[#fades + 1] = fade end
    if plate and plate.StripFade then fades[#fades + 1] = plate.StripFade end
    for _, fade in ipairs(fades) do
        fade:SetFromAlpha(shape[1])
        fade:SetToAlpha(shape[2])
        fade:SetDuration(shape[3])
    end
    return true
end

local function ApplyTint(ring, color)
    local f = ring:GetParent()
    if color and ring.hasArt and ring.Tint then
        -- the fight just started (Ring.Update): a few quick bright beats, then the steady pulse
        if ring.flarePending then
            ring.flarePending = nil
            ring.flareToken = (ring.flareToken or 0) + 1
            local token = ring.flareToken
            ring.flaring = true
            C_Timer.After(FIGHT_PULSE.FLARE[3] * 2 * FIGHT_PULSE.FLARE_COUNT, function()
                if ring.flareToken ~= token then return end
                ring.flaring = nil
                Ring.UpdateThreat(f)
            end)
        end
        local shape = ring.flaring and FIGHT_PULSE.FLARE or (color == STATUS_RESTING and STATUS_PULSE or FIGHT_PULSE)
        local reshaped = SetPulseShape(f, shape)
        -- (threat events come often in a fight: the same colour again isn't written again)
        if not ring.Tint:IsShown() or ring.tintR ~= color[1] or ring.tintG ~= color[2] or ring.tintB ~= color[3] then
            ring.tintR, ring.tintG, ring.tintB = color[1], color[2], color[3]
            ring.Tint:SetVertexColor(color[1], color[2], color[3])
            ring.Tint:Show()
        end
        Ring.PlateGlow(f, color)
        if reshaped or not ring.Pulse:IsPlaying() then Ring.SyncPulses(f) end
    elseif ring.Tint then
        -- (already off, nothing flaring: only the plate's glow, which checks itself)
        if ring.Tint:IsShown() or ring.flarePending or ring.flaring or ring.Pulse:IsPlaying() then
            ring.flarePending, ring.flaring = nil, nil
            ring.flareToken = (ring.flareToken or 0) + 1
            ring.Tint:Hide()
            ring.Pulse:Stop()
        end
        Ring.PlateGlow(f, nil)
    end
end

-- Dispel Highlight on a ring tile: the portrait border again, in grey, for Blizzard to
-- show and colour with a dispellable debuff (the type can be secret: only Blizzard knows the colour).
-- parent: the highlight's button, or Edit Mode's sample. It follows the ring's layout.
function Ring.SyncDispelTint(ring, holder)
    local tex = holder.Tex
    tex:SetTexture(ring.Art:GetTexture())
    tex:SetTexCoord(ring.Art:GetTexCoord())
    tex:ClearAllPoints()
    tex:SetAllPoints(ring.Art)
    holder.Mask:SetSize(ring.TintMask:GetSize())
    -- over the ring's art, under its icons, disc and crest (as the threat tint)
    holder:SetFrameLevel(ring:GetFrameLevel() + 1)
    holder:SetShown(ring.hasArt and true or false)
end

-- the grey copy's texture (nil: no ring art on this frame)
function Ring.DispelTint(f, parent)
    local ring = f.ringKind and f.RingFrame
    local holder = parent.FlareUI_RingDispel
    if not (ring and ring.Tint and ring.hasArt) then
        if holder then holder:Hide() end
        return nil
    end
    if not holder then
        holder = CreateFrame("Frame", nil, parent)
        holder:SetAllPoints(ring)
        holder.Tex = Ring.NoSnap(holder:CreateTexture(nil, "ARTWORK", nil, 7))
        holder.Tex:SetDesaturated(true)
        holder.Tex:SetBlendMode("BLEND")
        holder.Mask = holder:CreateMaskTexture()
        holder.Mask:SetTexture(CIRCLE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        holder.Mask:SetPoint("CENTER", ring.Centre, "CENTER")
        holder.Tex:AddMaskTexture(holder.Mask)
        parent.FlareUI_RingDispel = holder
    end
    ring.DispelTints = ring.DispelTints or {}
    ring.DispelTints[holder] = true
    Ring.SyncDispelTint(ring, holder)
    return holder.Tex
end

-- Threat Glow (Look) on every frame with a ring, tiles too (their border pulses with it,
-- PartyFrames.lua UpdateThreat); the player's threat goes with Combat Glow. None in Edit Mode.
function Ring.UpdateThreat(f)
    local ring = f.RingFrame
    if not ring then return end
    local unit, kind = f.fuiUnit, Kind(f)
    local status
    if unit == "targettarget" or unit == "focustarget"   -- those two show no threat
        or not Ring.GlowOn(f, kind == "player" and "combatGlow" or "threatGlow") then
        status = nil
    elseif not ns.EditPreviewing() then
        local exists = unit and Readable(UnitExists(unit))
        if kind == "player" then
            status = Readable(UnitThreatSituation("player"))
        elseif kind == "party" or kind == "pet" then
            status = exists and Readable(UnitThreatSituation(unit)) or nil
        elseif exists then
            status = Readable(UnitThreatSituation("player", unit))
        end
    end
    if status and status > 0 and GetThreatStatusColor then
        local r, gg, b = GetThreatStatusColor(status)
        local c = ring.threatRGB or {}
        ring.threatRGB = c
        c[1], c[2], c[3] = r, gg, b
        ApplyTint(ring, c)
    else
        ApplyTint(ring, ring.statusColor)
    end
end

-- The state art follows combat, resting and threat without a full layout. Unit events only for the
-- ring units (threat fires for every group member); RegisterUnitEvent takes two units, so focus and
-- pet have a frame of their own.
do
    local function OnEvent(_, event, unit)
        -- threat only moves the flash, and fires often in a fight: the frame whose unit it names, or
        -- every unit frame for the player's own. Party and boss tiles follow their own threat events.
        if event == "UNIT_THREAT_SITUATION_UPDATE" or event == "UNIT_THREAT_LIST_UPDATE" then
            for f in pairs(frames) do
                if not f.ringKind and f:IsVisible() and (unit == "player" or f.fuiUnit == unit) then
                    Ring.UpdateThreat(f)
                end
            end
            return
        end
        -- another unit's state only changes its own frame; the player's (and combat, resting) all
        local only = unit and unit ~= "player" and unit or nil
        for f in pairs(frames) do
            if not only or f.fuiUnit == only then Ring.Update(f) end
        end
    end
    local events, focusEvents = CreateFrame("Frame"), CreateFrame("Frame")
    events:SetScript("OnEvent", OnEvent)
    focusEvents:SetScript("OnEvent", OnEvent)
    -- Heard only while some frame is drawn in a ring style (Ring.Layout adds it to frames, Ring.Reset takes it
    -- out): otherwise, in Addon Style, every threat event of a fight would wake this listener for nothing
    Ring.eventFrames = { events, focusEvents }
    function Ring.SyncEvents()
        local want = next(frames) ~= nil
        if Ring.listening == want then return end
        Ring.listening = want
        for _, event in ipairs({ "PLAYER_REGEN_ENABLED", "PLAYER_REGEN_DISABLED", "PLAYER_UPDATE_RESTING", "PVP_TIMER_UPDATE" }) do
            if want then pcall(events.RegisterEvent, events, event) else events:UnregisterEvent(event) end
        end
        for _, event in ipairs({ "UNIT_THREAT_SITUATION_UPDATE", "UNIT_THREAT_LIST_UPDATE", "UNIT_CLASSIFICATION_CHANGED",
                "UNIT_FACTION", "PLAYER_FLAGS_CHANGED" }) do
            if want then
                pcall(events.RegisterUnitEvent, events, event, "player", "target")
                pcall(focusEvents.RegisterUnitEvent, focusEvents, event, "focus", "pet")
            else
                events:UnregisterEvent(event)
                focusEvents:UnregisterEvent(event)
            end
        end
    end
    Ring.SyncEvents()

    -- (a frame left in combat is laid out again when it ends, which sets this too)
    local function SetHitMouse(on)
        if InCombatLockdown() then return end
        for f in pairs(frames) do
            f.RingFrame.Hit:EnableMouse(on)
            f.RingFrame.DiscHit:EnableMouse(on)
        end
    end
    LEM:RegisterCallback("enter", function() SetHitMouse(false) end)
    LEM:RegisterCallback("exit", function() SetHitMouse(true) end)
end

--------------------------------------------------
-- 7. CLASSIC COMBO POINTS
--------------------------------------------------
-- Blizzard's combo arc round its target ring, scaled to this one (mirrored on the left). Anchors
-- only: the count may be secret.
function Ring.PlaceCombo(combo, f)
    if Kind(f) ~= "target" or not f.RingFrame then return false end
    local g = Geometry(f)
    local c = RING_COMBO
    local k = g.D / BLIZZ.target.D
    local pvp = f.PvPIcon and f.PvPIcon:IsShown()
    local start = pvp and c.pvpStart or c.start
    f.RingFrame.comboPvP = pvp and true or false
    combo:ClearAllPoints()
    combo:SetAllPoints(f.RingFrame)
    -- above everything on the ring, the PvP crest included
    combo:SetFrameLevel(f.RingFrame.PvP:GetFrameLevel() + 1)
    for i, point in ipairs(combo.ComboPoints) do
        -- Blizzard's arc: point 1 lowest; it fills its last points first, so the top ones light first
        local a = math.rad(start + (i - 1) * c.step)
        point:SetScale(c.scale * k)
        local s = point:GetScale() or 1   -- offsets are in the point's own scale
        local x = (math.cos(a) * c.radius * c.scale + c.shift[1]) * k
        local y = (math.sin(a) * c.radius * c.scale + c.shift[2]) * k
        if g.side == "LEFT" then x = -x end
        point:ClearAllPoints()
        -- round the painted ring (ring.Centre, where the art sits), not the ring frame: on Forever
        -- Style the two are apart and the gems would land off the ring
        point:SetPoint("CENTER", f.RingFrame.Centre or f.RingFrame, "CENTER", x / s, y / s)
    end
    return true
end

--------------------------------------------------
-- 8. STYLE SWITCH
--------------------------------------------------
-- deep copy of a table's own values (AceDB's defaults stay behind their metatables)
local function CopyRaw(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = CopyRaw(x) end
    return t
end

-- empties a table; AceDB's tables (with metatables) are kept, emptied
local function Clear(t)
    for k, v in pairs(t) do
        if type(v) == "table" and getmetatable(v) then Clear(v) else t[k] = nil end
    end
end

-- top: the unit frames table itself, whose shared keys are never taken from a stash
local function Fill(dst, src, top)
    for k, v in pairs(src) do
        if not (top and SHARED_KEYS[k]) then
            if type(v) == "table" and type(rawget(dst, k)) == "table" then Fill(dst[k], v) else dst[k] = CopyRaw(v) end
        end
    end
end

-- FlareUI Style's party and boss look on the setup in use. untouched: only where nothing is set;
-- clear: back to the defaults
local function ApplyTilePreset(db, mode)
    local function Apply(dst, values)
        for field, value in pairs(values) do
            if type(value) == "table" then
                if dst[field] then Apply(dst[field], value) end
            elseif mode == "clear" then
                dst[field] = nil
            elseif mode ~= "untouched" or rawget(dst, field) == nil then
                dst[field] = value
            end
        end
    end
    for key, preset in pairs(FOREVER_TILES) do
        local t = db[key]
        if t then
            Apply(t, preset)
            -- their positions: the style's defaults
            if mode ~= "untouched" then t.layouts = {} end
        end
    end
end

-- the Forever preset on the setup in use
local function ApplyForeverPreset(db)
    ApplyTilePreset(db)
    for unit, keys in pairs(FOREVER) do
        local udb = db.units and db.units[unit]
        if udb then for key, value in pairs(keys) do udb[key] = value end end
    end
    if db.totems then for key, value in pairs(FOREVER_TOTEMS) do db.totems[key] = value end end
    db.layouts = {}
    db.totemLayouts = {}
    Ring.ApplySetup(db, "flareui")
end

-- A styled small frame's sizes: half the frame it follows as that stands, with its look
local function ApplySmallPreset(db, pet, unit)
    local from = SMALL_FRAMES[unit]
    local player = db.units[from] or {}
    -- (the sizes kept per layout were the simple frame's: SwapSmallPositions)
    pet.sizeBase, pet.plateScaleBase = nil, nil
    local function Half(value, default) return math.floor((value or default) * PET_SHARE + 0.5) end
    pet.width = Half(player.width, 200)
    pet.texture, pet.border, pet.absorbTexture = player.texture, player.border, player.absorbTexture
    pet.healthText = player.healthText
    -- the level starts off on target of target and target of focus
    pet.showLevel = unit == "pet" and player.showLevel ~= false
    pet.powerHeight = Half(player.powerHeight, 15)
    if db.plateStyle then
        ApplyPlateScale(pet, Half(player.plateScale, PLATE.defaultScale[from]))
    else
        pet.height = Half(player.height, 60)
        pet.ringSize = Half(player.ringSize, FOREVER[from].ringSize)
    end
    -- the pet a little bigger than half the player frame
    if unit == "pet" then
        if db.plateStyle then ApplyPlateScale(pet, Ring.PET_PLATE_SCALE) else pet.height = Ring.PET_RING_HEIGHT end
    end
end

-- A small frame's stored place in every Edit Mode layout goes into `into` (the layouts' entries are
-- cleared), and `from`'s comes back. So do the sizes and the Scale each layout keeps for it (store.values)
local function SwapSmallPositions(db, unit, into, from, sizesInto, sizesFrom)
    local prefix, scale = "^" .. unit .. ":", unit .. "Scale"
    for layoutName, store in pairs(db.layouts or {}) do
        local values = rawget(store, "values")
        for key, value in pairs(type(values) == "table" and values or {}) do
            if key == scale or type(key) == "string" and key:find(prefix) then
                sizesInto[layoutName] = sizesInto[layoutName] or {}
                sizesInto[layoutName][key] = value
                values[key] = nil
            end
        end
        -- the layout's own spot only: a plain read gives a layout without one the home layout's (ProfileLayout.lua)
        into[layoutName] = rawget(store, unit)
        store[unit] = nil
    end
    db.layouts = db.layouts or {}
    for layoutName, position in pairs(from or {}) do
        db.layouts[layoutName] = db.layouts[layoutName] or {}
        db.layouts[layoutName][unit] = position
    end
    for layoutName, sizes in pairs(sizesFrom or {}) do
        local store = db.layouts[layoutName] or {}
        db.layouts[layoutName] = store
        local values = rawget(store, "values")
        if type(values) ~= "table" then values = {} rawset(store, "values", values) end
        for key, value in pairs(sizes) do values[key] = value end
    end
end

-- The simple and the styled frame each keep their own settings and places, per style: the one the
-- option asks for is put in place here, its own switch aside. The first styled one starts from the
-- preset, at its style's default place. Saved as <unit>Setup, <unit>Stash, <unit>Positions, <unit>Sizes.
local function SyncSmallSetup(db, unit)
    local frame = db.units and db.units[unit]
    local simple = db.simplePet
    if unit ~= "pet" then simple = db.simpleTargetOf end
    local wanted = (db.foreverStyle and simple == false) and "styled" or "simple"
    local keys = SMALL_KEYS[unit]
    local setupKey, stashKey, placesKey, sizesKey = keys[1], keys[2], keys[3], keys[4]
    local current = db[setupKey] or "simple"
    if not frame or current == wanted then return end
    local enabled, saved = frame.enabled, {}
    for key, value in pairs(frame) do saved[key] = CopyRaw(value) end
    db[stashKey] = db[stashKey] or {}
    db[stashKey][current] = saved
    -- (saved up to 7.4.5, before the sizes were kept apart: both frames start from the layout's)
    local shared = db[sizesKey] == nil and db[stashKey][wanted] ~= nil
    db[placesKey] = db[placesKey] or {}
    db[sizesKey] = db[sizesKey] or {}
    local positions, sizes = {}, {}
    db[placesKey][current], db[sizesKey][current] = positions, sizes
    SwapSmallPositions(db, unit, positions, db[placesKey][wanted], sizes, shared and sizes or db[sizesKey][wanted])
    local back = db[stashKey][wanted]
    if back then
        for key in pairs(frame) do frame[key] = nil end
        Fill(frame, back)
    else
        ApplySmallPreset(db, frame, unit)
    end
    frame.enabled = enabled
    db[setupKey] = wanted
end

function Ring.SyncPetSetup(db)
    -- (asked dozens of times each time the target changes; nearly always each frame is set up as asked)
    local pet = db.foreverStyle and db.simplePet == false and "styled" or "simple"
    local of = db.foreverStyle and db.simpleTargetOf == false and "styled" or "simple"
    if (db.petSetup or "simple") == pet and (db.targettargetSetup or "simple") == of
        and (db.focustargetSetup or "simple") == of then return end
    for unit in pairs(SMALL_FRAMES) do SyncSmallSetup(db, unit) end
end

-- A style's first setup starts with the simple frames (Ring.SyncPetSetup then makes styled ones to
-- that style's measure)
local function ResetPetSetup(db)
    for unit in pairs(SMALL_FRAMES) do
        local frame = db.units and db.units[unit]
        local setupKey, stashKey, placesKey = unit .. "Setup", unit .. "Stash", unit .. "Positions"
        local simple = db[stashKey] and db[stashKey].simple
        if frame and db[setupKey] == "styled" and simple then
            local enabled = frame.enabled
            for key in pairs(frame) do frame[key] = nil end
            Fill(frame, simple)
            frame.enabled = enabled
        end
        db[setupKey], db[stashKey], db[placesKey], db[unit .. "Sizes"] = nil, nil, nil, nil
    end
end

-- Once (db.plateTiles): a Forever Style setup without ring tiles takes FlareUI Style's party and boss setup
local function CopyTiles(dst, src)
    if not (dst and src) then return end
    for key in pairs(TILE_KEYS) do
        if src[key] then
            -- the setup in use keeps its tables (their defaults stand behind them)
            if type(rawget(dst, key)) == "table" and getmetatable(dst[key]) then
                Clear(dst[key])
                Fill(dst[key], src[key])
            else
                dst[key] = CopyRaw(src[key])
            end
        end
    end
end
function Ring.StartPlateTiles(db)
    db.plateTiles = true
    local slots = db.styleProfiles
    if not slots then return end
    local flareui = (db.foreverStyle and not db.plateStyle) and db or slots.forever
    if db.foreverStyle and db.plateStyle then
        CopyTiles(db, flareui)
    elseif slots.plate then
        CopyTiles(slots.plate, flareui)
    end
end

-- Once (db.tileStyle): a FlareUI Style profile gets the party and boss look where nothing is set
function Ring.StartTileStyle(db)
    db.tileStyle = true
    if db.foreverStyle and not db.plateStyle then ApplyTilePreset(db, "untouched") end
end

-- A new profile starts in Forever Style, built as a switch from FlareUI Style's preset, so
-- FlareUI Style keeps that preset for a later switch (once: db.styleStart). A profile of an account that
-- used FlareUI before Forever Style became the start (legacyStyle, Import.lua) starts in FlareUI Style.
function Ring.StartStyle(db)
    db.styleStart = true
    db.tileStyle = true
    ApplyForeverPreset(db)
    db.foreverStyle = true
    if not db.legacyStyle then
        Ring.SetStyle("forever")
        Ring.ClearFlareUISetupOnly(db)
        Ring.ApplySetup(db, "forever")
    end
end

-- Every "enabled" below the unit frames table survives a switch
local SWITCH_SKIP = { layouts = true, totemLayouts = true, tankLayouts = true }
local function CaptureSwitches(t, keys, out)
    if t.enabled ~= nil and #keys > 0 then
        local copy = {}
        for i, k in ipairs(keys) do copy[i] = k end
        out[#out + 1] = { keys = copy, value = t.enabled }
    end
    for k, v in pairs(t) do
        if type(k) == "string" and type(v) == "table" and not SWITCH_SKIP[k] and not (#keys == 0 and SHARED_KEYS[k]) then
            keys[#keys + 1] = k
            CaptureSwitches(v, keys, out)
            keys[#keys] = nil
        end
    end
    return out
end

local function RestoreSwitches(db, switches)
    for _, s in ipairs(switches) do
        local t = db
        for _, k in ipairs(s.keys) do
            if type(t[k]) ~= "table" then t[k] = {} end
            t = t[k]
        end
        t.enabled = s.value
    end
end

-- Forever Style's first time: the frames take Blizzard's proportions at the default Scale
local function ApplyPlatePreset(db)
    for unit in pairs(Ring.PLATE_UNITS) do
        local udb = db.units and db.units[unit]
        -- (the small frames' setups are Ring.SyncPetSetup's)
        if udb and not SMALL_FRAMES[unit] then ApplyPlateScale(udb, Ring.PlateDefaultScale(unit)) end
    end
    for unit, keys in pairs(PLATE_PRESET) do
        local udb = db.units and db.units[unit]
        if udb then for key, value in pairs(keys) do udb[key] = value end end
    end
    if db.totems then for key, value in pairs(PLATE_TOTEMS) do db.totems[key] = value end end
    -- the stored positions go, so the style's defaults apply
    db.layouts = {}
    db.totemLayouts = {}
    Ring.ApplySetup(db, "forever")
end

-- A style's setup as stored: only what differs from the defaults, so a later change of a default
-- reaches every style. Party and boss are always there (empty: their defaults), so switching back
-- restores them rather than keeping the other style's.
function Ring.StyleChanges(setup)
    local own = {}
    for k, v in pairs(setup) do
        if not SHARED_KEYS[k] then own[k] = v end
    end
    local defaults = ns.defaults and ns.defaults.profile and ns.defaults.profile.unitframes or {}
    local saved = CopyRaw(ns.ProfileChanges(own, defaults))
    for k in pairs(TILE_KEYS) do saved[k] = saved[k] or {} end
    return saved
end

-- each style's styleProfiles slot (saved names: never rename)
local STYLE_SLOT = { addon = "usual", flareui = "forever", forever = "plate" }

-- Switches the style: the setup in use is stored and the new style's restored. First time: Forever
-- Style starts from FlareUI Style's setup, FlareUI Style from its preset, Addon Style from defaults.
function Ring.SetStyle(style)
    local db = GetDb()
    local current = Ring.Style()
    if not db or not STYLE_SLOT[style] or current == style then return end
    local switches = CaptureSwitches(db, {}, {})
    db.styleProfiles = db.styleProfiles or {}
    db.styleProfiles[STYLE_SLOT[current]] = Ring.StyleChanges(db)
    -- a stored setup without party / boss entries leaves theirs as they are
    local function Restore(back)
        local keepTiles = {}
        for k in pairs(TILE_KEYS) do keepTiles[k] = back[k] == nil end
        for k, v in pairs(db) do
            if not SHARED_KEYS[k] and not keepTiles[k] then
                if type(v) == "table" and getmetatable(v) then Clear(v) else db[k] = nil end
            end
        end
        Fill(db, back, true)
        if style == "addon" and current ~= "addon" and (keepTiles.party or keepTiles.boss) then ApplyTilePreset(db, "clear") end
        -- into FlareUI or Forever Style: the ring tiles' look where nothing is set
        if style ~= "addon" and (keepTiles.party or keepTiles.boss) then ApplyTilePreset(db, "untouched") end
    end
    local back = db.styleProfiles[STYLE_SLOT[style]]
    if back then
        Restore(back)
    elseif style == "forever" then
        -- from FlareUI Style's setup: the one in use, or the stored one, or its preset
        if current ~= "flareui" then
            if db.styleProfiles.forever then Restore(db.styleProfiles.forever) else ApplyForeverPreset(db) end
        end
        ApplyPlatePreset(db)
    elseif style == "flareui" then
        ApplyForeverPreset(db)
    else
        -- Addon Style's first time: the presets' values and positions back to the defaults
        for _, preset in ipairs({ FOREVER, PLATE_PRESET }) do
            for unit, keys in pairs(preset) do
                local udb = db.units and db.units[unit]
                if udb then for key in pairs(keys) do udb[key] = nil end end
            end
        end
        for unit in pairs(Ring.PLATE_UNITS) do
            local udb = db.units and db.units[unit]
            if udb then udb.plateScale = nil end
        end
        if db.totems then for key in pairs(FOREVER_TOTEMS) do db.totems[key] = nil end end
        -- Forever Style's text on the bars leaves the name to its own box, which this style doesn't have: the
        -- frames would show no name at all
        if current == "forever" then
            for _, udb in pairs(db.units or {}) do
                if type(udb) == "table" then udb.barText = nil end
            end
            for _, tiles in pairs({ db.party and db.party.classic, db.boss, db.flagCarriers }) do tiles.barText = nil end
        end
        ApplyTilePreset(db, "clear")
        db.layouts = {}
        db.totemLayouts = {}
    end
    if not back then ResetPetSetup(db) end
    RestoreSwitches(db, switches)
    -- a stored setup holds only its changes: the defaults it left out go back in now, as AceDB puts
    -- them in at load (AceDB's copyDefaults), so the frames keep their size before any reload. A
    -- table's "**" defaults apply to each of its tables; "*" / "**" lookups stay with the tables
    -- that kept them (Clear)
    local function Defaults(dst, src)
        for k, v in pairs(src) do
            if k ~= "*" and k ~= "**" then
                if type(v) == "table" then
                    if rawget(dst, k) == nil then dst[k] = {} end
                    if type(dst[k]) == "table" then
                        Defaults(dst[k], v)
                        if src["**"] then Defaults(dst[k], src["**"]) end
                    end
                elseif rawget(dst, k) == nil then
                    dst[k] = v
                end
            end
        end
    end
    local defaults = ns.defaults and ns.defaults.profile and ns.defaults.profile.unitframes
    if defaults then Defaults(db, defaults) end
    db.foreverStyle = style ~= "addon"
    db.plateStyle = style == "forever"
end

-- The Frame Style picked in the settings waits for the reload (or the logout): the setups are swapped
-- as the profile is saved (AceDB's OnDatabaseShutdown, before it takes the defaults out), so no
-- refresh before the reload draws the new style, and picking the style in use back changes nothing.
-- Ring.choice: { style, db }, the pick and the profile it was made on
function Ring.ChosenStyle()
    local choice = Ring.choice
    if choice and choice.db == GetDb() then return choice.style end
    return Ring.Style()
end

function Ring.ChooseStyle(style)
    local db = GetDb()
    if not db or not STYLE_SLOT[style] then return end
    -- (no AceDB callbacks: switched at once)
    if not (ns.db and ns.db.RegisterCallback) then Ring.SetStyle(style) return end
    Ring.choice = style ~= Ring.Style() and { style = style, db = db } or nil
    if not Ring.choiceHooked then
        Ring.choiceHooked = true
        ns.db.RegisterCallback(Ring, "OnDatabaseShutdown", function()
            local choice = Ring.choice
            Ring.choice = nil
            -- (a pick made on another profile stays with it)
            if choice and choice.db == GetDb() then Ring.SetStyle(choice.style) end
        end)
        -- the profile starts over, or takes another's: its own style counts, not a pick made before
        local function Forget() Ring.choice = nil end
        ns.db.RegisterCallback(Ring, "OnProfileReset", Forget)
        ns.db.RegisterCallback(Ring, "OnProfileCopied", Forget)
    end
end

-- what a profile's first switch to a style gives a frame: its preset, then its setup
local function FirstLook(style, unit)
    local layer = {}
    if style == "addon" then return layer end
    for k, v in pairs(FOREVER[unit] or {}) do layer[k] = v end
    if style == "forever" then
        for k, v in pairs(PLATE_PRESET[unit] or {}) do layer[k] = v end
    end
    local setup = Ring.STYLE_SETUP[style].units
    if setup and setup[unit] then FillSetup(layer, setup[unit]) end
    if style == "forever" and Ring.PLATE_UNITS[unit] and not SMALL_FRAMES[unit] then
        ApplyPlateScale(layer, Ring.PlateDefaultScale(unit))
    end
    return layer
end

-- A style's setup for a unit, for a settings preview's sample. Never written to the profile:
-- writes land on the returned table. The setup in use for the style in use; else the style's stored
-- setup, or the preset a first switch would apply, over the defaults.
-- preset: the style's own look only (the Frame Style cards), never the player's live setup
function Ring.SampleUnitDb(style, unit, preset)
    local db = GetDb()
    if not db or not STYLE_SLOT[style] then return nil end
    local base
    if preset then
        local defaults = ns.defaults and ns.defaults.profile and ns.defaults.profile.unitframes
        defaults = defaults and defaults.units and defaults.units[unit] or {}
        base = setmetatable(FirstLook(style, unit), { __index = defaults })
    elseif style == Ring.Style() then
        base = db.units and db.units[unit]
    else
        local defaults = ns.defaults and ns.defaults.profile and ns.defaults.profile.unitframes
        defaults = defaults and defaults.units and defaults.units[unit] or {}
        local stored = db.styleProfiles and db.styleProfiles[STYLE_SLOT[style]]
        local own = stored and stored.units and stored.units[unit]
        local layer = {}
        if own then
            for k, v in pairs(own) do layer[k] = v end
        else
            layer = FirstLook(style, unit)
        end
        base = setmetatable(layer, { __index = defaults })
    end
    if not base then return nil end
    -- (the text slots are read raw, BarText.lua BT.Slots: handed over, or the sample shows the default texts)
    return setmetatable({ barText = base.barText and CopyTable(base.barText) or nil, healthText = rawget(base, "healthText"),
        powerText = rawget(base, "powerText") }, { __index = base })
end

--------------------------------------------------
-- 9. EDIT MODE
--------------------------------------------------
-- Edit Mode's defaults for the styled small frames: half the player and target frames' presets (the same)
function Ring.PetDefaults(unit)
    local player, own = FOREVER.player, Ring.STYLE_SETUP[Ring.Style()]
    return {
        width = math.floor(player.width * PET_SHARE + 0.5),
        -- the pet's own height (Ring.PET_RING_HEIGHT), the target-of frames half the player's
        height = unit == "pet" and Ring.PET_RING_HEIGHT or math.floor(player.height * PET_SHARE + 0.5),
        powerHeight = math.floor((own and own.units.player.powerHeight or player.powerHeight) * PET_SHARE + 0.5), healthText = "percent", showLevel = unit == "pet",
        powerText = "value", texture = "FlareUI Dark", border = player.border, absorbTexture = "FlareUI Shield",
        buffs = "OFF", debuffs = "OFF", auraSize = 12, castbar = false,
        -- Mirror Bars on for the target-of frames, in every style
        mirror = unit ~= "pet" or nil,
    }
end

-- Portrait Size's default: the preset's
function Ring.DefaultSize(unit)
    if unit == "party" or unit == "boss" then return TILE_RING_D end
    if SMALL_FRAMES[unit] then return PET_RING_D end
    return FOREVER[unit] and FOREVER[unit].ringSize
end
