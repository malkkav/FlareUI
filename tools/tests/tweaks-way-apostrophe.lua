local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local env = ui.env
ns.db.profile.tweaks.way = true
local notes = {}
env.print = function(text) notes[#notes + 1] = text end
env.SlashCmdList = {}
env.C_AddOns.IsAddOnLoaded = function() return false end
env.Enum.UIMapType = { Zone = 1, Continent = 2, Dungeon = 3, Micro = 4 }
local maps = {
    [1] = { mapID = 1, name = "Kalimdor", mapType = 2 },
    [1422] = { mapID = 1422, name = "Maleterres de l’ouest", mapType = 1, parentMapID = 1 },
    [2652] = { mapID = 2652, name = "Shen’dralas", mapType = 1, parentMapID = 1 },
}
local pin
env.C_Map = {
    GetFallbackWorldMapID = function() return 1 end,
    GetMapInfo = function(id) return maps[id] end,
    GetMapChildrenInfo = function() return { maps[1422], maps[2652] } end,
    CanSetUserWaypointOnMap = function() return true end,
    SetUserWaypoint = function(point) pin = point end,
}
env.UiMapPoint = { CreateFromCoordinates = function(...) return { ... } end }
env.C_SuperTrack = { SetSuperTrackedUserWaypoint = function() end }

ui:load("Modules/TweaksCVars.lua", ns)
ui:load("Modules/Tweaks.lua", ns)
ns.Tweaks.InitWay()
local way = assert(env.SlashCmdList.FLAREWAY)

way("Shen'dralas 50 40")
assert(pin and pin[1] == 2652 and pin[2] == 0.5 and pin[3] == 0.4, notes[#notes])

pin = nil
way("Shen’dralas 50 40")
assert(pin and pin[1] == 2652, notes[#notes])

pin = nil
way("maleterres de l'ouest 30 20")
assert(pin and pin[1] == 1422, notes[#notes])

print("PASS: /way finds a map whose name has a typographic apostrophe")
