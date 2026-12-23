local _, ns = ...

--------------------------------------------------
-- DUNGEON MAPS: the drawings (DungeonMaps.lua)
-- Blizzard's own maps of the old dungeons and raids. The client still holds the pictures, but no map
-- (uiMapID) uses them. Each drawing is 12 files: folder\name1 to name12, four to a row.
-- [instance ID] = { "folder\\name", ... }, or { "folder\\name", wing, number } where one instance ID
-- holds several dungeons. Room names, entrances and boss skulls are part of the drawings.
-- Left out: Zul'Gurub (drawn for its later version) and the dungeons new in Forever (no drawing).
--------------------------------------------------
local Maps = ns.DungeonMaps
if not Maps then return end

Maps.DRAWINGS = {
    [33] = {    -- Shadowfang Keep
        "ShadowfangKeep\\ShadowfangKeep1_", "ShadowfangKeep\\ShadowfangKeep2_", "ShadowfangKeep\\ShadowfangKeep3_",
        "ShadowfangKeep\\ShadowfangKeep4_", "ShadowfangKeep\\ShadowfangKeep5_", "ShadowfangKeep\\ShadowfangKeep6_",
        "ShadowfangKeep\\ShadowfangKeep7_",
    },
    [34] = { "TheStockade\\TheStockade1_" },
    [36] = { "TheDeadmines\\TheDeadmines1_", "TheDeadmines\\TheDeadmines2_" },
    [43] = { "WailingCaverns\\WailingCaverns1_" },
    [47] = { "RazorfenKraul\\RazorfenKraul1_" },
    [48] = { "BlackFathomDeeps\\BlackFathomDeeps1_", "BlackFathomDeeps\\BlackFathomDeeps2_", "BlackFathomDeeps\\BlackFathomDeeps3_" },
    [70] = { "Uldaman\\Uldaman1_", "Uldaman\\Uldaman2_" },
    [90] = { "Gnomeregan\\Gnomeregan1_", "Gnomeregan\\Gnomeregan2_", "Gnomeregan\\Gnomeregan3_", "Gnomeregan\\Gnomeregan4_" },
    [109] = { "TheTempleofAtalhakkar\\TheTempleofAtalhakkar1_" },     -- (the main floor only: no drawing of the others)
    [129] = { "RazorfenDowns\\RazorfenDowns1_" },
    [189] = {   -- Scarlet Monastery
        { "ScarletMonastery\\ScarletMonastery1_", "Graveyard" }, { "ScarletMonastery\\ScarletMonastery2_", "Library" },
        { "ScarletMonastery\\ScarletMonastery3_", "Armory" }, { "ScarletMonastery\\ScarletMonastery4_", "Cathedral" },
    },
    [209] = { "ZulFarrak\\ZulFarrak" },
    [229] = {   -- Blackrock Spire
        { "BlackrockSpire\\BlackrockSpire1_", "Lower", 1 }, { "BlackrockSpire\\BlackrockSpire2_", "Lower", 2 },
        { "BlackrockSpire\\BlackrockSpire3_", "Lower", 3 }, { "BlackrockSpire\\BlackrockSpire4_", "Lower", 4 },
        { "BlackrockSpire\\BlackrockSpire5_", "Lower", 5 }, { "BlackrockSpire\\BlackrockSpire6_", "Lower", 6 },
        { "BlackrockSpire\\BlackrockSpire7_", "Upper" },
    },
    [230] = { "BlackrockDepths\\BlackrockDepths1_", "BlackrockDepths\\BlackrockDepths2_" },
    [249] = { "OnyxiasLair\\OnyxiasLair1_" },
    -- Scholomance as it was first built; the folder without "OLD" is the later, rebuilt one
    [289] = {
        "ScholomanceOLD\\ScholomanceOld1_", "ScholomanceOLD\\ScholomanceOld2_",
        "ScholomanceOLD\\ScholomanceOld3_", "ScholomanceOLD\\ScholomanceOld4_",
    },
    [329] = { "Stratholme\\Stratholme1_", "Stratholme\\Stratholme2_" },
    [349] = { "Maraudon\\Maraudon1_", "Maraudon\\Maraudon2_" },
    [389] = { "Ragefire\\Ragefire1_" },
    [409] = { "MoltenCore\\MoltenCore1_" },
    [429] = {   -- Dire Maul (the wings by the drawings' own titles: Gordok Commons, Capital Gardens, Warpwood Quarter)
        { "DireMaul\\DireMaul5_", "East", 1 }, { "DireMaul\\DireMaul6_", "East", 2 },
        { "DireMaul\\DireMaul2_", "West", 1 }, { "DireMaul\\DireMaul3_", "West", 2 }, { "DireMaul\\DireMaul4_", "West", 3 },
        { "DireMaul\\DireMaul1_", "North" },
    },
    [469] = {
        "BlackwingLair\\BlackwingLair1_", "BlackwingLair\\BlackwingLair2_",
        "BlackwingLair\\BlackwingLair3_", "BlackwingLair\\BlackwingLair4_",
    },
    [509] = { "RuinsofAhnQiraj\\RuinsofAhnQiraj" },
    [531] = { "AhnQiraj\\AhnQiraj1_", "AhnQiraj\\AhnQiraj2_", "AhnQiraj\\AhnQiraj3_" },
}

-- The wing you are in, by the game's dungeon finder ID: the drawing it opens on.
-- The IDs come from OpenMap (MIT License, Copyright (c) 2026 OpenMap contributors).
Maps.WINGS = {
    [31] = 1, [43] = 7,             -- Lower, Upper Blackrock Spire
    [33] = 1, [35] = 3, [37] = 6,   -- Dire Maul East, West, North
}
