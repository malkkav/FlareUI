-- Where dungeon entrances and docks are on the zone maps (Modules/MapPins.lua), in percent of the map.
-- Facts worked out from the game's own tables (build 1.60.1.71427: instance maps, transport paths, map bounds) and
-- checked against other sources; the entrances of Forever's new dungeons aren't in those tables, so they come from
-- spots players reported. Names come from the game: nothing here needs translating.
local _, ns = ...

-- Entrances: [uiMapID] = { { x, y, raid = true, area = areaID that names the pin,
--     { group finder activity, instance map, lowest level, highest level }, ... }, ... }
local BLACKROCK = {     -- one mountain, reached from two zones
    { 811, 230, 52, 60 }, { 812, 229, 55, 60 }, { 837, 229, 59, 60 }, { 839, 409, 60, 60, raid = true },
}
local function Blackrock(x, y)
    return { x, y, area = 25, BLACKROCK[1], BLACKROCK[2], BLACKROCK[3], BLACKROCK[4] }
end

ns.MapPinEntrances = {
    -- Eastern Kingdoms
    [1416] = { { 8.5, 59.3, { 1983, 2959, 28, 35 } } },                             -- City of Dalaran
    [1418] = { { 44.4, 12.0, { 807, 70, 41, 51 } } },                               -- Uldaman
    [1420] = {
        { 82.6, 33.7, area = 796, { 805, 189, 30, 38 }, { 829, 189, 33, 41 }, { 827, 189, 36, 44 }, { 828, 189, 38, 46 } },
        { 63.3, 67.5, { 1982, 2999, 15, 22 } },                                     -- Ruins of Lordaeron
    },
    [1421] = { { 44.7, 67.8, { 800, 33, 20, 30 } } },                               -- Shadowfang Keep
    [1422] = { { 69.1, 73.0, { 797, 289, 58, 60 } } },                              -- Scholomance
    [1423] = { { 26.1, 10.4, { 816, 329, 58, 60 } }, { 41.5, 17.5, { 1603, 329, 58, 60 } } },    -- Stratholme's two gates
    [1426] = { { 24.3, 39.8, { 803, 90, 29, 38 } } },                               -- Gnomeregan
    [1427] = { Blackrock(35.0, 84.4) },
    [1428] = { Blackrock(29.4, 38.2) },
    [1434] = { { 21.4, 27.9, { 1985, 2970, 35, 42 } } },                            -- The Drowned City
    [1435] = { { 69.4, 53.0, { 810, 109, 50, 60 } } },                              -- Sunken Temple
    [1436] = { { 42.5, 71.7, { 799, 36, 17, 26 } } },                               -- Deadmines
    [1437] = { { 48.0, 56.2, { 1981, 2998, 26, 33 } } },                            -- Excavation Site: Wetlands
    [1453] = { { 50.4, 66.2, { 802, 34, 24, 32 } } },                               -- Stockades
    [1455] = { { 27.9, 47.8, { 1984, 3065, 13, 20 } } },                            -- Hall of Thanes
    [1458] = { { 72.7, 11.5, { 1982, 2999, 15, 22 } } },                            -- Ruins of Lordaeron
    [2548] = { { 37.5, 37.4, { 1986, 3039, 40, 47 } } },                            -- Krol'dok Stronghold
    -- Kalimdor
    [1413] = {
        { 45.9, 36.6, { 796, 43, 15, 24 } },                                        -- Wailing Caverns
        { 42.3, 89.9, { 804, 47, 29, 38 } },                                        -- Razorfen Kraul
        { 50.9, 92.9, { 806, 129, 37, 46 } },                                       -- Razorfen Downs
    },
    [1440] = { { 14.3, 13.6, { 801, 48, 24, 32 } } },                               -- Blackfathom Deeps
    [1443] = { { 29.1, 62.9, { 809, 349, 46, 55 } } },                              -- Maraudon
    [1444] = { { 62.0, 33.3, area = 2557, { 813, 429, 54, 60 }, { 814, 429, 56, 60 }, { 815, 429, 56, 60 } } },
    [1445] = {
        { 52.9, 77.7, raid = true, { 838, 249, 60, 60, raid = true } },             -- Onyxia's Lair
        { 75.3, 14.1, { 1980, 2994, 48, 55 } },                                     -- Alcaz Prison
    },
    [1446] = { { 38.7, 19.9, { 808, 209, 44, 54 } } },                              -- Zul'Farrak
    [1447] = { { 38.6, 33.2, { 1979, 2974, 55, 60 } } },                            -- Blackmaw Hold
    [1449] = { { 48.1, 6.1, { 1978, 3001, 58, 60 } } },                             -- The Shaper's Terrace
    [1452] = { { 49.8, 47.2, raid = true, { 1988, 3052, 60, 60, raid = true } } },  -- The Barrow Deeps
    [1454] = { { 53.0, 48.9, { 798, 389, 13, 18 } } },                              -- Ragefire Chasm
    [2482] = {
        { 89.7, 32.7, raid = true, { 1987, 2981, 60, 60, raid = true } },           -- Hyjal Summit
        { 68.9, 62.5, raid = true, { 1988, 3052, 60, 60, raid = true } },           -- The Barrow Deeps
    },
}

-- Docks: [uiMapID] = { { kind, x, y, areas it goes to, in order }, ... }
local ZEPHRAS = { { "airship", 65.8, 83.8, 279 }, { "airship", 57.8, 81.0, 17045 } }
ns.MapPinDocks = {
    [1411] = { { "zeppelin", 50.8, 13.3, 1497, 117 } },                             -- outside Orgrimmar
    [1412] = { { "airship", 34.3, 26.1, 16638 } },                                  -- Skywatcher Plateau
    [1413] = { { "boat", 63.8, 38.8, 35 } },                                        -- Ratchet
    [1416] = { { "airship", 12.8, 51.2, 16638 } },                                  -- Dalaran
    [1420] = { { "zeppelin", 61.2, 58.9, 1637, 117 } },                             -- outside Undercity
    [1424] = { { "boat", 50.7, 70.4, 442, 150 } },                                  -- Southshore
    [1434] = { { "boat", 25.7, 73.1, 392 }, { "zeppelin", 31.3, 29.7, 1637, 1497 } },   -- Booty Bay, Grom'gol
    [1437] = { { "boat", 4.7, 63.8, 513 }, { "boat", 4.5, 56.7, 271, 442 } },       -- Menethil Harbor
    [1438] = { { "boat", 54.8, 97.2, 442 } },                                       -- Rut'theran Village
    [1439] = { { "boat", 32.3, 44.1, 150, 271 }, { "boat", 33.3, 39.8, 702 }, { "boat", 30.5, 40.9, 17203 } },  -- Auberdine
    [1444] = { { "boat", 31.0, 39.5, 1108 }, { "boat", 43.1, 42.8, 1116 } },        -- Feathermoon, the Forgotten Coast
    [1445] = { { "boat", 71.7, 56.7, 150 } },                                       -- Theramore
    [1446] = { { "boat", 68.6, 23.0, 16727 } },                                     -- Steamwheedle Port
    [1453] = { { "boat", 21.8, 56.9, 442 }, { "tram", 67.8, 32.5, 1537 } },         -- Stormwind
    [1455] = { { "tram", 76.4, 51.2, 1519 } },                                      -- Ironforge
    [2521] = ZEPHRAS, [2665] = ZEPHRAS,                                             -- Zephras Isle
    [2548] = { { "boat", 80.6, 54.6, 977 } },                                       -- Powderfuse Port
}
