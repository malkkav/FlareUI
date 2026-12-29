-- Biomes: the areas of the game's own tables matched by name, a place on top of its zone, the Info Bar's and the Data Bar's text
local names = { [1] = "Dun Morogh", [33] = "Stranglethorn Vale", [35] = "Booty Bay", [405] = "Desolace", [16017] = "Desolace", [357] = "Feralas" }
local lines, asked = {}, 0
local env = setmetatable({
    C_Map = { GetAreaInfo = function(id) asked = asked + 1 return names[id] end },
    GameTooltip = { AddLine = function(_, text) lines[#lines + 1] = text end, Show = function() end },
}, { __index = _G })
local zone, part = "Dun Morogh", ""
env.GetRealZoneText, env.GetSubZoneText = function() return zone end, function() return part end
local anchor
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), InfoSources = {},
    OwnGameTooltip = function(_, at) anchor = at end }
setfenv(assert(loadfile("Modules/Biomes.lua")), env)("FlareUI", ns)
local B, source = ns.Biomes, assert(ns.InfoSources.biome)
local function plain(text) return text and (text:gsub("|cff%x%x%x%x%x%x", ""):gsub("|r", "")) end

assert(asked == 0, "nothing is read before it is shown")
assert(plain(source.text()) == "Forest, Snow, Mountain", source.text())
local first = asked
zone, part = "Stranglethorn Vale", "Booty Bay"
assert(plain(B.Text()) == "Forest, Mountain, City" and asked == first, "the zone's and the place's, the names read once")
part = "Grom'gol Base Camp"
assert(plain(B.Text()) == "Forest, Mountain")
zone, part = "Feralas", "Booty Bay"
assert(plain(B.Text()) == "Forest, Marsh", "a place counts in its own zone only")
zone = "Desolace"
assert(plain(B.Text()) == "Wasteland, Desert", "two areas of one name, each biome once")
source.tip({})
assert(anchor == "ANCHOR_BOTTOMLEFT" and #lines == 3 and lines[1] == "Biome" and plain(lines[3]) == "Desert")
zone, lines = "Somewhere New", {}
assert(source.text() == "-" and source.barText() == nil, "none: a dash on the Info Bar, no cell on the Data Bar")
source.tip({ tipAnchor = "ANCHOR_TOP" })
assert(anchor == "ANCHOR_TOP" and lines[2] == "None")
-- the data: known keys, each area once in a biome, a name and a colour for all
for _, biome in ipairs(B.LIST) do
    assert(B.NAMES[biome.key] and B.COLORS[biome.key]:find("^|cff%x%x%x%x%x%x$"))
    local seen = {}
    for _, id in ipairs(biome.zones) do assert(not seen[id]) seen[id] = true end
end
assert(#B.LIST == 9)
print("PASS: biomes by zone and place, their text and tooltip")
