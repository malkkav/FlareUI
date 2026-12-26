-- Map pins: dungeon entrances, flight masters and docks on the zone maps, and when they stay off.
-- Run from the repository root with LuaJIT.
local function near(a, b) return math.abs(a - b) < 0.01 end

local function World(tweaks)
    local w = { tweaks = tweaks or {}, loaded = {}, frames = {}, hooks = 0, mapID = 1413, mapType = 3, scale = 0.5,
                char = {}, atlases = {}, activities = {}, nodes = {}, taxi = nil, gameFlights = false, tooltip = {}, reads = 0 }

    local function Frame(parent)
        local f = { shown = true, scripts = {}, events = {}, parent = parent }
        function f:SetScript(name, fn) self.scripts[name] = fn end
        function f:RegisterEvent(e) self.events[e] = true end
        function f:UnregisterEvent(e) self.events[e] = nil end
        function f:CreateTexture()
            return { SetAllPoints = function() end, SetAtlas = function(t, atlas) t.atlas = atlas end }
        end
        function f:SetMouseMotionEnabled(on) self.motion = on end
        function f:SetMouseClickEnabled(on) self.click = on end
        function f:SetScale(s) self.scale = s end
        function f:SetSize(size) self.size = size end
        function f:SetFrameLevel(l) self.level = l end
        function f:ClearAllPoints() self.at = nil end
        function f:SetPoint(_, _, _, x, y) self.at = { x, y } end
        function f:Show() self.shown = true end
        function f:Hide() self.shown = false end
        function f:SetShown(on) self.shown = on end
        function f:IsShown() return self.shown end
        w.frames[#w.frames + 1] = f
        return f
    end

    local canvas = { GetWidth = function() return w.width or 1000 end, GetHeight = function() return 600 end }
    -- anything of the map's own that isn't here must not be called: the fields are only read
    w.map = setmetatable({
        ScrollContainer = { Child = canvas },
        pinFrameLevelsManager = { definitions = { PIN_FRAME_LEVEL_FLIGHT_POINT = { startLevel = 2040 } } },
        GetMapID = function() return w.mapID end,
        GetCanvasScale = function() return w.scale end,
        OnMapChanged = function() end, OnCanvasScaleChanged = function() end, OnCanvasSizeChanged = function() end,
    }, { __index = function(_, key) error("the map was asked for " .. key) end })

    local tip = {}
    w.tip = tip
    function tip:SetOwner(owner) self.owner, w.tooltip = owner, {} end
    function tip:GetOwner() return self.owner end
    function tip:AddLine(text) w.tooltip[#w.tooltip + 1] = text end
    function tip:AddDoubleLine(left, right) w.tooltip[#w.tooltip + 1] = left .. "|" .. right end
    function tip:Show() end
    function tip:Hide() self.owner = nil end

    local env = setmetatable({
        canaccessvalue = function(value) return value ~= w.secret end,
        GameTooltip = tip,
        CreateFrame = function(_, _, parent) return Frame(parent) end,
        hooksecurefunc = function(object, name, fn)
            local original = object[name]
            w.hooks = w.hooks + 1
            rawset(object, name, function(...) original(...) fn(...) end)
        end,
        EventUtil = { ContinueOnAddOnLoaded = function(name, fn) assert(name == "Blizzard_WorldMap") w.loadMap = fn end },
        C_AddOns = { IsAddOnLoaded = function(name) return w.loaded[name] or false end },
        C_Texture = { GetAtlasInfo = function(atlas) return not w.atlases[atlas] and {} or nil end },
        C_CVar = { GetCVarBool = function() return not w.cvarOff end },
        C_EncounterJournal = { GetDungeonEntrancesForMap = function() return w.entrances end },
        C_LFGList = { GetActivityInfoTable = function(id) return w.activities[id] end },
        C_Map = {
            GetAreaInfo = function(id) return id ~= w.noArea and "area" .. id or nil end,
            GetMapInfo = function() w.reads = w.reads + 1 return w.mapType and { mapType = w.mapType } or nil end,
        },
        C_TaxiMap = {
            ShouldMapShowTaxiNodes = function() return w.gameFlights end,
            GetTaxiNodesForMap = function() return w.nodes end,
            GetAllTaxiNodes = function() return w.taxi end,
        },
        GetTaxiMapID = function() return w.taxi and 1414 or nil end,
        GetRealZoneText = function(id) return "instance" .. id end,
        GetQuestDifficultyColor = function() return { r = 1, g = 1, b = 0 } end,
        UnitFactionGroup = function() return "Horde" end,
        Enum = {
            UIMapType = { Zone = 3 }, FlightPathFaction = { Neutral = 0, Horde = 1, Alliance = 2 },
            FlightPathState = { Current = 0, Reachable = 1, Unreachable = 2 },
        },
        RED_FONT_COLOR = { r = 1, g = 0, b = 0 },
        LFG_TYPE_RAID = "Raid", LFG_TYPE_DUNGEON = "Dungeon", TAXI_PATH_UNREACHABLE = "Not Discovered",
        MINIMAP_TRACKING_FLIGHTMASTER = "Flight Master",
        LFD_LEVEL_FORMAT_SINGLE = "(%d)", LFD_LEVEL_FORMAT_RANGE = "(%d - %d)",
    }, { __index = _G })
    env._G = env
    env.WorldMapFrame = w.map
    w.env = env
    w.ns = { L = setmetatable({}, { __index = function(_, k) return k end }), CharDB = function() return w.char end,
             db = { profile = { tweaks = w.tweaks } } }
    for _, path in ipairs({ "Modules/MapPinsData.lua", "Modules/MapPins.lua" }) do
        setfenv(assert(loadfile(path)), env)("FlareUI", w.ns)
    end
    w.pins = w.ns.MapPins
    assert(w.ns.modules.MapPins == w.pins)

    function w:start()
        if self.pins:ShouldLoad() then self.pins:Init() end
        if self.loadMap then self.loadMap() end
        return self
    end
    function w:open(mapID) self.mapID = mapID self.map:OnMapChanged() end
    function w:shown()
        local list = {}
        for _, f in ipairs(self.frames) do if f.icon and f.shown then list[#list + 1] = f end end
        return list
    end
    function w:hover(pin) pin.scripts.OnEnter(pin) return table.concat(self.tooltip, "\n") end
    function w:taxiOpens() for _, f in ipairs(self.frames) do if f.events.TAXIMAP_OPENED then f.scripts.OnEvent(f) end end end
    return w
end

local function Node(id, x, y, faction, extra)
    local n = { nodeID = id, name = "node" .. id, position = { x = x, y = y }, faction = faction, atlasName = "" }
    for k, v in pairs(extra or {}) do n[k] = v end
    return n
end

local cases = {}

function cases.off_by_default_touches_nothing()
    local w = World()
    w:start()
    assert(not w.pins:ShouldLoad() and w.hooks == 0 and #w.frames == 0)
    w.pins:Refresh()
    assert(w.hooks == 0 and not w.loadMap)
    w.ns.db = nil
    assert(not w.pins:ShouldLoad())
end

function cases.quality_of_life_off_or_another_map_addon()
    assert(not World({ enabled = false, mapDungeons = true }).pins:ShouldLoad())
    for _, addon in ipairs({ "Leatrix_Maps", "OpenMap" }) do
        local w = World({ mapDungeons = true })
        w.loaded[addon] = true
        assert(not w.pins:ShouldLoad())
    end
end

function cases.entrances_where_they_belong()
    local w = World({ mapDungeons = true }):start()
    local pins = w:shown()
    assert(#pins == 3, "The Barrens has three entrances")
    local wc = pins[1]
    assert(wc.icon.atlas == "dungeon" and wc.motion and wc.click == false)
    assert(wc.scale == 2 and near(wc.at[1], 0.459 * 1000 * 0.5) and near(wc.at[2], -0.366 * 600 * 0.5))
    assert(wc.level == 2100, "no level of its own on this map")
    assert(w:hover(wc) == "instance43\nDungeon (15 - 24)")
    wc.scripts.OnLeave(wc)
    assert(not w.tip.owner)
end

function cases.names_and_levels_come_from_the_group_finder()
    local w = World({ mapDungeons = true })
    w.activities[796] = { fullName = "Höhlen", minLevelSuggestion = 16, maxLevelSuggestion = 25 }
    w:start()
    assert(w:hover(w:shown()[1]) == "Höhlen\nDungeon (16 - 25)")
end

function cases.raids_and_shared_entrances()
    local w = World({ mapDungeons = true }):start()
    w:open(1445)
    assert(w:shown()[1].icon.atlas == "raid")
    assert(w:hover(w:shown()[1]) == "instance249\nRaid (60)")
    w:open(1427)
    assert(#w:shown() == 1)
    assert(w:hover(w:shown()[1]) ==
        "area25\ninstance230|(52 - 60)\ninstance229|(55 - 60)\ninstance229|(59 - 60)\ninstance409|Raid, (60)")
end

function cases.zone_maps_only_and_pins_are_reused()
    local w = World({ mapDungeons = true }):start()
    local made = #w.frames
    w.mapType = 2
    w:open(1414)
    assert(#w:shown() == 0)
    w.mapType = nil
    w:open(9999)
    assert(#w:shown() == 0)
    w.mapType = 3
    w:open(1413)
    assert(#w:shown() == 3 and #w.frames == made)
    w:open(1411)
    assert(#w:shown() == 0, "no entrance in Durotar itself")
end

function cases.zooming_keeps_the_size_on_screen()
    local w = World({ mapDungeons = true }):start()
    local pin = w:shown()[1]
    w.scale = 2
    w.map:OnCanvasScaleChanged()
    assert(pin.scale == 0.5 and near(pin.at[1], 0.459 * 1000 * 2))
    w.scale = 0
    w.map:OnCanvasSizeChanged()
    assert(pin.scale == 1)
end

function cases.a_map_size_the_game_hides_moves_no_pin()
    local w = World({ mapDungeons = true }):start()
    local pin = w:shown()[1]
    local x, scale = pin.at[1], pin.scale
    w.secret = 1000   -- (the canvas's width)
    w.map:OnCanvasSizeChanged()
    assert(pin.at[1] == x)
    w.scale = 3
    w.secret = 3
    w.map:OnCanvasScaleChanged()
    assert(pin.scale == scale and pin.at[1] == x, "a hidden scale: the last one known")
end

function cases.the_games_own_entrances_are_left_to_it()
    local w = World({ mapDungeons = true })
    w.entrances = { { position = { x = 0.46, y = 0.36 } } }
    w:start()
    assert(#w:shown() == 2)
    w.cvarOff = true
    w:open(1413)
    assert(#w:shown() == 3)
    w.env.C_EncounterJournal = nil
    w:open(1413)
    assert(#w:shown() == 3)
end

function cases.missing_art_draws_no_pin()
    local w = World({ mapDungeons = true })
    w.atlases.dungeon = true
    w:start()
    assert(#w:shown() == 0)
end

function cases.flight_masters_of_your_side()
    local w = World({ mapFlights = true })
    w.nodes = {
        Node(1, 0.5, 0.5, 1), Node(2, 0.6, 0.5, 0), Node(3, 0.7, 0.5, 2),       -- yours, neutral, theirs
        Node(4, 1.2, 0.5, 1), Node(5, 0.4, 0.4, 1, { name = "zzOld" }),         -- next zone, retired
        Node(6, 0.3, 0.3, 1, { atlasName = "taxinode_special" }), Node(7, 0.2, 0.3, 1, { isUndiscovered = true }),
    }
    w:start()
    local pins = w:shown()
    assert(#pins == 4)
    assert(pins[1].icon.atlas == "taxinode_horde" and pins[2].icon.atlas == "taxinode_neutral")
    assert(pins[3].icon.atlas == "taxinode_special" and pins[4].icon.atlas == "taxinode_undiscovered")
    assert(pins[1].level == 2040)
    assert(w:hover(pins[1]) == "node1\nFlight Master", "nothing said about a point not seen yet")
    assert(w:hover(pins[4]) == "node7\nFlight Master\nNot Discovered")
    w.gameFlights = true
    w:open(1413)
    assert(#w:shown() == 0, "the game draws them on this map")
    w.gameFlights, w.nodes = false, nil
    w:open(1413)
    assert(#w:shown() == 0)
end

function cases.a_flight_master_tells_which_points_are_learned()
    local w = World({ mapFlights = true })
    w.nodes = { Node(1, 0.5, 0.5, 1), Node(2, 0.6, 0.5, 1) }
    w:start()
    w:taxiOpens()                                   -- no flight map to read
    assert(w.char.flightPoints == nil)
    w.taxi = { { nodeID = 1, state = 0 }, { nodeID = 2, state = 2 } }
    w:taxiOpens()
    assert(w.char.flightPoints[1] == true and w.char.flightPoints[2] == false)
    assert(w:shown()[2].icon.atlas == "taxinode_undiscovered")
    w.taxi = { { nodeID = 1, state = 2 }, { nodeID = 2, state = 1 } }
    w:taxiOpens()
    assert(w.char.flightPoints[1] == true, "learned stays learned without a route")
    assert(w.char.flightPoints[2] == true and w:shown()[2].icon.atlas == "taxinode_horde")
    local reads = w.reads
    w:taxiOpens()
    assert(w.reads == reads, "nothing new, nothing redrawn")
end

function cases.docks_say_where_they_go()
    local w = World({ mapBoats = true }):start()
    w:open(1434)
    local pins = w:shown()
    assert(#pins == 2)
    assert(w:hover(pins[1]) == "Boat to area392")
    assert(w:hover(pins[2]) == "Zeppelin to area1637\nZeppelin to area1497")
    w.noArea = 1637
    assert(w:hover(pins[2]) == "Zeppelin to area1497")
    w:open(1453)
    assert(w:hover(w:shown()[2]) == "Tram to area1537")
    w:open(1416)
    assert(w:hover(w:shown()[1]) == "Airship to area16638")
end

function cases.settings_apply_live()
    local w = World()
    w:start()
    w.tweaks.mapFlights = true
    w.nodes = { Node(1, 0.5, 0.5, 1) }
    w.pins:Refresh()
    w.loadMap()
    w.loadMap()                                     -- a second time changes nothing
    assert(#w:shown() == 1 and w.hooks == 3)
    w:hover(w:shown()[1])
    w.tweaks.mapFlights = false
    w.pins:Refresh()
    assert(#w:shown() == 0 and not w.tip.owner, "the tooltip leaves with its pin")
    w.taxi = { { nodeID = 1, state = 0 } }
    w:taxiOpens()
    assert(w.char.flightPoints == nil, "off reads nothing")
    w.map:OnCanvasScaleChanged()
    w.tweaks.mapDungeons = true
    w.pins:Refresh()
    w.pins:Init()
    assert(#w:shown() == 3 and w.hooks == 3)
end

-- another zone opened while the game hides the map's size: no pin at the old zone's spot, all of them after the fight
function cases.a_zone_opened_in_a_fight()
    local w = World({ mapDungeons = true }):start()
    local before = #w:shown()
    assert(before > 0)
    w.secret, w.width = 777, 777
    w:open(1436)
    assert(#w:shown() == 0)
    w.width = nil
    local waiter = w.pins.waiter
    assert(waiter.events.PLAYER_REGEN_ENABLED)
    waiter.scripts.OnEvent(waiter)
    assert(#w:shown() > 0 and w:shown()[1].at and not waiter.events.PLAYER_REGEN_ENABLED)
end

function cases.no_map_no_pins()
    local w = World({ mapDungeons = true })
    w.env.WorldMapFrame = nil
    w:start()
    w.pins:Refresh()
    assert(w.hooks == 0 and #w.frames == 0)
end

function cases.every_spot_in_the_data_is_sound()
    local ns = World().ns
    local spots = 0
    for mapID, list in pairs(ns.MapPinEntrances) do
        for _, spot in ipairs(list) do
            spots = spots + 1
            assert(spot[1] > 0 and spot[1] < 100 and spot[2] > 0 and spot[2] < 100, mapID)
            assert(type(spot[3]) == "table" and (spot.area or not spot[4]), "a shared entrance needs a name")
            for i = 3, #spot do assert(#spot[i] == 4 and spot[i][3] <= spot[i][4], mapID) end
        end
    end
    for mapID, list in pairs(ns.MapPinDocks) do
        for _, dock in ipairs(list) do
            assert(ns.L and ({ boat = 1, zeppelin = 1, airship = 1, tram = 1 })[dock[1]], mapID)
            assert(dock[2] > 0 and dock[2] < 100 and dock[3] > 0 and dock[3] < 100 and dock[4], mapID)
        end
    end
    assert(spots > 30)
end

local count = 0
for name, case in pairs(cases) do
    local ok, err = pcall(case)
    if not ok then error(name .. ": " .. tostring(err), 0) end
    count = count + 1
end
print("PASS: map pins (" .. count .. " cases)")
