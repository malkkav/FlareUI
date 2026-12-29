local _, ns = ...
local L = ns.L

--------------------------------------------------
-- BIOMES
-- The biomes of where you are, for the Data Bar and the minimap's Info Bar. The game has no call for them:
-- the areas of each come from its own tables (AreaGroupMember and AreaTable, build 1.60.1.71619), matched by
-- the area names it shows. A place has its zone's biomes and its own.
--------------------------------------------------
local Biomes = {}
ns.Biomes = Biomes

-- area groups 9161, 9162, 9163, 9097, 9164, 9165, 9202, 9324 and 9326
-- zones: area ids     places: { area id, its zone's }
Biomes.LIST = {
    { key = "forest", zones = { 1, 8, 10, 11, 12, 15, 16, 28, 33, 38, 40, 44, 45, 47, 85, 130, 139, 141, 148, 209, 215, 267, 331,
            357, 361, 406, 490, 493, 616, 618, 1519, 1657, 1977, 2557, 2597, 3277, 3358, 16554, 16591, 16593,
            16597, 16603, 16606, 16651, 16667, 16732, 16756, 16842, 16870, 17065 },
        places = { { 35, 33 }, { 489, 357 }, { 16638, 16593 }, { 17183, 16871 }, { 17185, 16871 }, { 17188, 16871 } } },
    { key = "marsh", zones = { 8, 11, 15, 148, 357, 490, 718, 1477, 2100, 16550, 16591, 16667, 16732 },
        places = { { 16805, 16597 }, { 17183, 16871 }, { 17185, 16871 }, { 17187, 16871 }, { 17188, 16871 } } },
    { key = "wasteland", zones = { 3, 4, 14, 17, 28, 40, 41, 46, 51, 85, 130, 139, 361, 405, 440, 491, 722, 1176, 1377, 1497, 1637,
            2017, 16611, 16651 },
        places = { { 17181, 16871 }, { 17182, 16871 } } },
    { key = "desert", zones = { 3, 4, 14, 17, 400, 405, 440, 1176, 1337, 1377, 1637, 3428, 3429, 3478, 16017, 16076, 16115 } },
    { key = "snowy", zones = { 1, 36, 618, 2597 },
        places = { { 16587, 16597 }, { 17179, 16871 }, { 17184, 16871 }, { 17186, 16871 } } },
    { key = "mountain", zones = { 1, 3, 16, 17, 25, 33, 36, 38, 41, 44, 45, 46, 47, 51, 215, 267, 400, 406, 616, 618, 1638, 2597,
            3358, 16554, 16593, 16597, 16842, 16870 } },
    { key = "haunted", zones = { 8, 10, 28, 41, 85, 130, 139, 209, 361, 722, 796, 1176, 1477, 1497, 1977, 2017, 2057, 2100, 2557,
            3456, 16394, 16550, 16611, 16651, 16756, 16919, 17065, 17191 },
        places = { { 16590, 16597 }, { 16805, 16597 }, { 17180, 16871 } } },
    { key = "cavern", zones = { 717, 718, 721, 1337, 1497, 1537, 1581, 1583, 1584, 2100, 2159, 2437, 2677, 2717, 16554, 16620,
            16871, 16919 },
        places = { { 16805, 16597 }, { 17179, 16871 }, { 17180, 16871 }, { 17181, 16871 }, { 17182, 16871 }, { 17184, 16871 }, { 17186, 16871 } } },
    { key = "city", zones = { 25, 209, 491, 717, 719, 721, 722, 796, 1176, 1337, 1477, 1497, 1519, 1537, 1581, 1583, 1584, 1637,
            1638, 1657, 1977, 2017, 2057, 2557, 2677, 3277, 3428, 3429, 3456, 3478, 16076, 16394, 16544, 16550,
            16554, 16560, 16603, 16611, 16620, 16756, 16842, 16919, 17065, 17191 },
        places = { { 35, 33 }, { 976, 440 }, { 2255, 618 }, { 16558, 16544 }, { 16638, 16593 }, { 17181, 16871 }, { 17182, 16871 }, { 17184, 16871 } } },
}
Biomes.NAMES = {
    forest = L["Forest"], marsh = L["Marsh"], wasteland = L["Wasteland"], desert = L["Desert"], snowy = L["Snow"],
    mountain = L["Mountain"], haunted = L["Haunted"], cavern = L["Cavern"], city = L["City"],
}
Biomes.COLORS = {
    forest = "|cff6fce5c", marsh = "|cff4fc3a1", wasteland = "|cffe08a4a", desert = "|cfff2d16b", snowy = "|cffa6e3ff",
    mountain = "|cffc9bfae", haunted = "|cffb79cff", cavern = "|cffc79a6b", city = "|cffff9db0",
}
Biomes.EVENTS = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" }

-- area name -> { [biome key] = true }, made at the first look; a place's name follows its zone's
local areas
local function Add(name, key)
    if not name then return end
    areas[name] = areas[name] or {}
    areas[name][key] = true
end
local function Build()
    areas = {}
    local Name = C_Map.GetAreaInfo
    for _, biome in ipairs(Biomes.LIST) do
        for _, id in ipairs(biome.zones) do Add(Name(id), biome.key) end
        for _, place in ipairs(biome.places or {}) do
            local name, zone = Name(place[1]), Name(place[2])
            Add(name and zone and zone .. "\n" .. name, biome.key)
        end
    end
end

-- the biomes here, coloured, in the list's order
function Biomes.Here()
    if not areas then Build() end
    local zone = GetRealZoneText() or ""
    local all, part = areas[zone] or {}, areas[zone .. "\n" .. (GetSubZoneText() or "")] or {}
    local list = {}
    for _, biome in ipairs(Biomes.LIST) do
        local key = biome.key
        if all[key] or part[key] then list[#list + 1] = Biomes.COLORS[key] .. Biomes.NAMES[key] .. "|r" end
    end
    return list
end

-- nil where there is none
function Biomes.Text()
    local list = Biomes.Here()
    return #list > 0 and table.concat(list, ", ") or nil
end

function Biomes.Tip(owner)
    ns.OwnGameTooltip(owner, owner.tipAnchor or "ANCHOR_BOTTOMLEFT")
    GameTooltip:AddLine(L["Biome"])
    local list = Biomes.Here()
    for _, name in ipairs(list) do GameTooltip:AddLine(name) end
    if #list == 0 then GameTooltip:AddLine(_G.NONE or "None", 0.7, 0.7, 0.7) end
    GameTooltip:Show()
end

-- barText: the Data Bar leaves the cell out where there is none     grows: the Info Bar's cell follows the text
if ns.InfoSources then
    ns.InfoSources.biome = {
        text = function() return Biomes.Text() or "-" end, barText = Biomes.Text,
        events = Biomes.EVENTS, tip = Biomes.Tip, grows = true,
    }
end
