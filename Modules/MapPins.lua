-- Dungeon entrances, flight masters, and boats and zeppelins on the zone maps of the world map. Three choices of
-- Quality of Life's World Map row, all off by default.
-- The pins are our own frames on the map's canvas, never Blizzard's: a pin taken from the map's pools, or a data provider
-- added to it, carries the addon's taint into the map and gets it blocked in combat. For the same reason a click does
-- nothing here: opening another zone's map from addon code taints it.
local _, ns = ...
local L = ns.L

local Pins = { active = {}, free = {} }
ns.MapPins = Pins
ns.modules = ns.modules or {}
ns.modules["MapPins"] = Pins

local SAME_SPOT = 0.03            -- two pins closer than this (of the map's width) stand for the same thing
local FALLBACK_LEVEL = 2100     -- among Blizzard's pins, when the map doesn't say where they sit
local SIZE = { dungeon = 26, raid = 26, flight = 20, boat = 22, zeppelin = 28, airship = 28, tram = 22 }
local ATLAS = {
    dungeon = "dungeon", raid = "raid", boat = "flightmasterferry", zeppelin = "vehicle-air-horde",
    airship = "vehicle-air-alliance", tram = "vehicle-alliancecart",
}
local TRAVEL = {
    boat = L["Boat to %s"], zeppelin = L["Zeppelin to %s"], airship = L["Airship to %s"], tram = L["Tram to %s"],
}

-- ---------------------------------------------------------------- settings

local function Wants(key)
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and tweaks[key] == true or false
end

-- These two put the same pins on the map themselves
function Pins.OtherPins()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded
    return loaded and (loaded("Leatrix_Maps") or loaded("OpenMap")) or false
end

function Pins:ShouldLoad()
    return (Wants("mapDungeons") or Wants("mapFlights") or Wants("mapBoats")) and not Pins.OtherPins()
end

-- ---------------------------------------------------------------- pins

local function OnEnter(pin)
    GameTooltip:SetOwner(pin, "ANCHOR_RIGHT")
    pin.fill(pin.data)
    GameTooltip:Show()
end

local function OnLeave(pin)
    if GameTooltip:GetOwner() == pin then GameTooltip:Hide() end
end

local function NewPin(canvas)
    local pin = CreateFrame("Frame", nil, canvas)
    pin.icon = pin:CreateTexture(nil, "ARTWORK")
    pin.icon:SetAllPoints()
    pin:SetScript("OnEnter", OnEnter)
    pin:SetScript("OnLeave", OnLeave)
    pin:SetMouseMotionEnabled(true)
    pin:SetMouseClickEnabled(false)     -- clicks go to the map under it
    return pin
end

local function Clear()
    for i = #Pins.active, 1, -1 do
        local pin = Pins.active[i]
        OnLeave(pin)
        pin:Hide()
        Pins.free[#Pins.free + 1] = pin
        Pins.active[i] = nil
    end
end

-- A pin keeps its size on screen at every zoom
-- (the game can hide the map's size in a fight: false, and the pin stays where it was)
local function Place(pin, canvas, scale)
    local width, height = canvas:GetWidth(), canvas:GetHeight()
    if not (canaccessvalue(width) and canaccessvalue(height)) then return false end
    pin:SetScale(1 / scale)
    pin:ClearAllPoints()
    pin:SetPoint("CENTER", canvas, "TOPLEFT", pin.x * width * scale, -pin.y * height * scale)
    return true
end

local function CanvasScale(map)
    local scale = map:GetCanvasScale()
    if not canaccessvalue(scale) then return Pins.lastScale or 1 end
    Pins.lastScale = scale and scale > 0 and scale or 1
    return Pins.lastScale
end

local function Rescale()
    if not Pins.active[1] then return end
    local canvas, scale = Pins.map.ScrollContainer.Child, CanvasScale(Pins.map)
    for _, pin in ipairs(Pins.active) do Place(pin, canvas, scale) end
end

-- Where Blizzard's own pins of that kind sit; only read, asking the map for a level would write to it
local function Level(map, kind)
    local levels = map.pinFrameLevelsManager and map.pinFrameLevelsManager.definitions
    local own = levels and levels[kind]
    return own and own.startLevel or FALLBACK_LEVEL
end

function Pins.DrawAfterFight()
    if not Pins.waiter then
        Pins.waiter = CreateFrame("Frame")
        Pins.waiter:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            Pins.Draw()
        end)
    end
    Pins.waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
end

local function Add(kind, x, y, atlas, fill, data)
    local map = Pins.map
    local canvas = map.ScrollContainer.Child
    if not C_Texture.GetAtlasInfo(atlas) then return end
    local pin = table.remove(Pins.free) or NewPin(canvas)
    pin.x, pin.y, pin.fill, pin.data = x, y, fill, data
    pin.icon:SetAtlas(atlas)
    pin:SetSize(SIZE[kind], SIZE[kind])
    pin:SetFrameLevel(Level(map, kind == "flight" and "PIN_FRAME_LEVEL_FLIGHT_POINT" or "PIN_FRAME_LEVEL_DUNGEON_ENTRANCE"))
    -- (a pin used before still sits at its old spot: one that can't be placed waits for the fight's end)
    pin:SetShown(Place(pin, canvas, CanvasScale(map)))
    if not pin:IsShown() then Pins.DrawAfterFight() end
    Pins.active[#Pins.active + 1] = pin
end

-- ---------------------------------------------------------------- dungeon entrances

-- An instance's name and levels, from the group finder in the player's language
local function Instance(entry)
    local info = C_LFGList and C_LFGList.GetActivityInfoTable and C_LFGList.GetActivityInfoTable(entry[1])
    local name = info and info.fullName
    if not name or name == "" then name = GetRealZoneText(entry[2]) end
    local low, high = info and info.minLevelSuggestion or 0, info and info.maxLevelSuggestion or 0
    if low <= 0 or high <= 0 then low, high = entry[3], entry[4] end
    return name, low, high
end

local function Levels(low, high)
    if low == high then return LFD_LEVEL_FORMAT_SINGLE:format(low) end
    return LFD_LEVEL_FORMAT_RANGE:format(low, high)
end

local function FillEntrance(spot)
    local title = spot.area and C_Map.GetAreaInfo(spot.area)
    if title then GameTooltip:AddLine(title) end
    for _, entry in ipairs(spot) do
        if type(entry) == "table" then
            local name, low, high = Instance(entry)
            local colour = GetQuestDifficultyColor(low)
            if title then
                local what = entry.raid and ("%s, %s"):format(LFG_TYPE_RAID, Levels(low, high)) or Levels(low, high)
                GameTooltip:AddDoubleLine(name, what, 1, 1, 1, colour.r, colour.g, colour.b)
            else
                GameTooltip:AddLine(name)
                GameTooltip:AddLine(("%s %s"):format(entry.raid and LFG_TYPE_RAID or LFG_TYPE_DUNGEON, Levels(low, high)),
                    colour.r, colour.g, colour.b)
            end
        end
    end
end

-- The entrances the game draws on this map by itself: none on Forever so far
local function GameEntrances(mapID)
    if not (C_EncounterJournal and C_EncounterJournal.GetDungeonEntrancesForMap) then return end
    if not C_CVar.GetCVarBool("showDungeonEntrancesOnMap") then return end
    return C_EncounterJournal.GetDungeonEntrancesForMap(mapID)
end

local function Drawn(entrances, x, y)
    for _, entrance in ipairs(entrances or {}) do
        local spot = entrance.position
        if spot and math.abs(spot.x - x) < SAME_SPOT and math.abs(spot.y - y) < SAME_SPOT then return true end
    end
    return false
end

local function AddEntrances(mapID)
    local spots = ns.MapPinEntrances[mapID]
    if not spots then return end
    local drawn = GameEntrances(mapID)
    for _, spot in ipairs(spots) do
        local x, y = spot[1] / 100, spot[2] / 100
        if not Drawn(drawn, x, y) then
            local kind = spot.raid and "raid" or "dungeon"
            Add(kind, x, y, ATLAS[kind], FillEntrance, spot)
        end
    end
end

-- ---------------------------------------------------------------- flight masters

local function Learned(node)
    if node.isUndiscovered then return false end
    local seen = ns.CharDB().flightPoints
    return seen and seen[node.nodeID]
end

local function FillFlight(node)
    GameTooltip:AddLine(node.name)
    GameTooltip:AddLine(MINIMAP_TRACKING_FLIGHTMASTER, 1, 1, 1)
    if Learned(node) == false then
        GameTooltip:AddLine(TAXI_PATH_UNREACHABLE, RED_FONT_COLOR.r, RED_FONT_COLOR.g, RED_FONT_COLOR.b)
    end
end

local function AddFlights(mapID)
    if C_TaxiMap.ShouldMapShowTaxiNodes(mapID) then return end      -- the game draws them here
    local faction = UnitFactionGroup("player")
    local mine = Enum.FlightPathFaction[faction or ""]
    for _, node in ipairs(C_TaxiMap.GetTaxiNodesForMap(mapID) or {}) do
        local x, y = node.position.x, node.position.y
        -- (the list also holds the neighbour zones' points, and retired ones named "zz...")
        if x > 0 and x < 1 and y > 0 and y < 1 and not node.name:find("^[zZ][zZ]")
            and (node.faction == Enum.FlightPathFaction.Neutral or node.faction == mine) then
            local atlas = node.atlasName
            if Learned(node) == false then
                atlas = "taxinode_undiscovered"
            elseif not atlas or atlas == "" then
                atlas = node.faction == Enum.FlightPathFaction.Neutral and "taxinode_neutral" or "taxinode_" .. faction:lower()
            end
            Add("flight", x, y, atlas, FillFlight, node)
        end
    end
end

-- The world map can't tell learned points from the rest on Forever; the map a flight master opens can. What it shows is
-- kept for this character, and a point no flight master has shown yet gets no remark.
local function ReadFlightMap()
    local mapID = GetTaxiMapID()
    local nodes = mapID and C_TaxiMap.GetAllTaxiNodes(mapID)
    if not nodes then return end
    local char = ns.CharDB()
    char.flightPoints = char.flightPoints or {}
    local seen, changed = char.flightPoints, false
    for _, node in ipairs(nodes) do
        local learned = node.state ~= Enum.FlightPathState.Unreachable
        -- (a learned point with no route from here reads as unreachable: once learned, always learned)
        if seen[node.nodeID] ~= learned and not seen[node.nodeID] then
            seen[node.nodeID], changed = learned, true
        end
    end
    if changed then Pins.Draw() end
end

-- ---------------------------------------------------------------- boats, zeppelins, the tram

local function FillDock(dock)
    for i = 4, #dock do
        local place = C_Map.GetAreaInfo(dock[i])
        if place then GameTooltip:AddLine(TRAVEL[dock[1]]:format(place)) end
    end
end

local function AddDocks(mapID)
    for _, dock in ipairs(ns.MapPinDocks[mapID] or {}) do
        Add(dock[1], dock[2] / 100, dock[3] / 100, ATLAS[dock[1]], FillDock, dock)
    end
end

-- ---------------------------------------------------------------- the map

-- Zone and city maps only: on a continent they would pile up
function Pins.Draw()
    if not Pins.map then return end
    Clear()
    if not Pins:ShouldLoad() then return end
    local mapID = Pins.map:GetMapID()
    local info = mapID and C_Map.GetMapInfo(mapID)
    if not info or info.mapType ~= Enum.UIMapType.Zone then return end
    if Wants("mapFlights") then AddFlights(mapID) end
    if Wants("mapBoats") then AddDocks(mapID) end
    if Wants("mapDungeons") then AddEntrances(mapID) end
end

local function Attach()
    local map = _G.WorldMapFrame
    if Pins.map or not (map and map.ScrollContainer and map.ScrollContainer.Child) then return end
    Pins.map = map
    hooksecurefunc(map, "OnMapChanged", Pins.Draw)
    hooksecurefunc(map, "OnCanvasScaleChanged", Rescale)
    hooksecurefunc(map, "OnCanvasSizeChanged", Rescale)
    Pins.Draw()
end

local function WatchFlightMasters()
    if Pins:ShouldLoad() and Wants("mapFlights") then
        if not Pins.events then
            Pins.events = CreateFrame("Frame")
            Pins.events:SetScript("OnEvent", ReadFlightMap)
        end
        Pins.events:RegisterEvent("TAXIMAP_OPENED")
    elseif Pins.events then
        Pins.events:UnregisterEvent("TAXIMAP_OPENED")
    end
end

function Pins:Init()
    WatchFlightMasters()
    if self.initialized then return end
    self.initialized = true
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", Attach)
end

-- The World Map setting changed
function Pins:Refresh()
    if self.initialized then
        WatchFlightMasters()
        Pins.Draw()
    elseif self:ShouldLoad() then
        self:Init()
    end
end
