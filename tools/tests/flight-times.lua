-- Flight Times (Modules/FlightTimes.lua and its data): the flight map's real route, its built-in time, your own
-- times over it, Frequent Flier, and what /fui flights gives out.
local function Eq(got, want, what)
    if got ~= want then error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2) end
end
local function Near(got, want, what)
    if type(got) ~= "number" or math.abs(got - want) > 0.05 then error(("%s: got %s, want %s"):format(what, tostring(got), want), 2) end
end

-- a small world: 1 Start, 2 Middle, 3 End, 4 Far, 5 a point of another map layer
local NAMES = { "Start, Zone", "Middle, Zone", "End, Zone", "Far, Zone", "Layer" }
local function World(o)
    o = o or {}
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local w = { env = env, here = 1, map = 1415, perk = false, build = "71619", printed = {}, open = true, chars = {}, guid = 1,
                hops = { [2] = { 1, 2 }, [3] = { 1, 2, 3 }, [4] = { 1, 2, 3, 4 } } }
    env.GetTaxiMapID = function() return w.open and w.map or nil end
    env.NumTaxiNodes = function() return w.open and #NAMES or 0 end
    env.TaxiNodeName = function(slot) return w.names and w.names[slot] or NAMES[slot] end
    env.TaxiNodeGetType = function(slot) return slot == w.here and "CURRENT" or "REACHABLE" end
    env.GetNumRoutes = function(slot) return w.hops[slot] and #w.hops[slot] - 1 or 0 end
    env.TaxiGetNodeSlot = function(slot, hop, from) return w.hops[slot][from and hop or hop + 1] end
    env.C_TaxiMap = { GetAllTaxiNodes = function()
        local nodes = {}
        for slot, name in ipairs(NAMES) do
            nodes[slot] = { nodeID = slot * 10, slotIndex = slot, name = name, isMapLayerTransition = slot == 5 }
        end
        return nodes
    end }
    env.GetBuildInfo = function() return "1.60.1", w.build end
    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        db = { global = {}, profile = {} },
        CharDB = function() w.chars[w.guid] = w.chars[w.guid] or {} return w.chars[w.guid] end,
        HasLegacyTalent = function(id) if id == 1225490 then return w.perk end end,
        Print = function(text) w.printed[#w.printed + 1] = text end,
        Perf = { ShowText = function(title, text) w.title, w.text = title, text end },
    }
    ui:load("Modules/FlightTimes.lua", ns)
    if o.data then ui:load("Modules/FlightTimesData.lua", ns) return ns.FlightTimes, w, ns end
    local FT = ns.FlightTimes
    FT.LEGS = { [10] = { [20] = 100 }, [20] = { [30] = 60.4 }, [30] = { [40] = 50 } }
    FT.CUTS = { ["10>20>30"] = 40 }
    FT.EST_CUTS = { ["20>30>40"] = 5 }
    return FT, w, ns
end

do  -- the route is the game's own, stop by stop
    local FT = World()
    Eq(FT.Route(2), "10>20", "a direct flight")
    Eq(FT.Route(4), "10>20>30>40", "a flight with stops")
    Eq(FT.Route(1), nil, "where you stand")
end

do  -- Blizzard's flight map, when it is the one open, names the map
    local FT, w = World()
    local asked
    w.env.C_TaxiMap.GetAllTaxiNodes = (function(all) return function(id) asked = id return all(id) end end)(w.env.C_TaxiMap.GetAllTaxiNodes)
    w.env.FlightMapFrame = { IsShown = function() return true end, GetMapID = function() return 947 end }
    Eq(FT.Route(2), "10>20", "on Blizzard's flight map")
    Eq(asked, 947, "its own map ID")
    w.env.FlightMapFrame.IsShown = function() return false end
    FT.Route(2)
    Eq(asked, 1415, "the taxi window's when it is closed")
end

do  -- anything that doesn't add up is no route, never part of one
    local FT, w = World()
    w.hops[4] = { 1, 2 }
    Eq(FT.Route(4), nil, "a route that ends elsewhere")
    w.hops[4] = { 3, 2, 4 }
    Eq(FT.Route(4), nil, "a route that starts elsewhere")
    w.hops[4] = { 1, 5, 4 }
    Eq(FT.Route(4), nil, "over another map layer's point")
    w.names = { NAMES[1], "Someone Else, Zone", NAMES[3], NAMES[4], NAMES[5] }
    Eq(FT.Route(3), nil, "a slot whose node has another name")
    w.names = nil
    w.env.GetNumRoutes = nil
    Eq(FT.Route(2), nil, "a client without the function")
end

do  -- legs added up, less the corner cut at a stop
    local FT = World()
    local seconds, guess = FT.Estimate("10>20")
    Near(seconds, 100, "a direct flight") Eq(guess, false, "is no guess")
    seconds, guess = FT.Estimate("10>20>30")
    Near(seconds, 120.4, "a timed stop") Eq(guess, false, "is no guess")
    seconds, guess = FT.Estimate("10>20>30>40")
    Near(seconds, 165.4, "an estimated stop") Eq(guess, true, "is a guess")
    FT.EST_CUTS = {}
    seconds, guess = FT.Estimate("10>20>30>40")
    Near(seconds, 170.4, "a stop nothing is known of saves nothing") Eq(guess, true, "and is a guess")
    Eq(FT.Estimate("10>30"), nil, "a flight the data doesn't have")
    Eq(FT.Estimate(nil), nil, "no route")
end

do  -- your own time wins over the built-in one, and is no guess
    local FT = World()
    FT.Learn("10>20>30>40", 160.2, "off")
    local seconds, guess = FT.Time("10>20>30>40", "off")
    Eq(seconds, 160, "your time") Eq(guess, false, "no guess")
    FT.Learn("70>80", 90, "off")
    Eq(FT.Time("70>80", "off"), 90, "a route the data doesn't have")
    Eq(FT.Time("80>70", "off"), nil, "one nobody knows")
end

do  -- after a patch, your time only stands while the built-in one agrees
    local FT, w = World()
    FT.Learn("10>20", 90, "off")
    FT.Learn("10>20>30", 118, "off")
    FT.Learn("10>20>30>40", 140, "off")
    w.build = "72000"
    Near(FT.Time("10>20", "off"), 100, "10 seconds off: the built-in one")
    Eq(FT.Time("10>20>30", "off"), 118, "2 seconds off: yours")
    Eq(FT.Time("10>20>30>40", "off"), 140, "a guess is no reason to drop yours")
end

do  -- Frequent Flier: 20% faster, and kept at normal speed
    local FT, w = World()
    Eq(FT.Perk(), "off", "without it")
    w.perk = true
    Eq(FT.Perk(), "on", "with it")
    w.perk = nil
    Eq(FT.Perk(), "unknown", "a client that can't say")
    Near(FT.Time("10>20", "on"), 100 / 1.2, "a built-in time")
    FT.Learn("10>20", 80, "on")
    Near(FT.Time("10>20", "on"), 80, "your time with it")
    Near(FT.Time("10>20", "off"), 96, "and for a character without")
    FT.Learn("10>20", 99, "off")
    FT.Learn("10>20", 80, "on")
    Eq(FT.Time("10>20", "off"), 99, "a normal flight comes before one with it")
end

do  -- a client that can't say: the time is that character's own, for that route, and never a normal one
    local FT, w = World()
    FT.Learn("10>20", 80, "unknown")
    Eq(FT.Time("10>20", "unknown"), 80, "shown as flown")
    Near(FT.Time("10>20", "off"), 100, "not at normal speed")
    Near(FT.Time("10>20", "on"), 100 / 1.2, "nor made faster again")
    Near(FT.Time("10>20>30", "unknown"), 120.4, "another route has its built-in time")
    Eq(#FT.Export(), 0, "nothing to send in")
    w.guid = 2
    Near(FT.Time("10>20", "unknown"), 100, "not another character's")
    w.guid, w.build = 1, "72000"
    Near(FT.Time("10>20", "unknown"), 100, "nor another build's")
end

do  -- a flight with the perk after a patch leaves the older normal one to send in
    local FT, w = World()
    FT.Learn("10>20", 99, "off")
    w.build = "72000"
    FT.Learn("10>20", 90, "on")
    Eq(FT.Time("10>20", "off"), 108, "this build's flight is the one shown")
    Eq(FT.Export()[1], "10>20=99@1.60.1.71619", "the normal one is still sent")
end

do  -- a route pointed at stands in for a pick that can't be read, on that flight map only
    local FT, w = World()
    local real = w.env.GetNumRoutes
    local function Unreadable(fn) w.env.GetNumRoutes = function() return 0 end fn() w.env.GetNumRoutes = real end
    FT.Remember(3)
    Unreadable(function()
        Eq(FT.Picked(3), "10>20>30", "the route pointed at")
        Eq(FT.Picked(2), nil, "not another slot's")
        w.map = 947
        Eq(FT.Picked(3), nil, "not on another layer")
        w.map = 1415
        w.env.FlightMapFrame = { IsShown = function() return true end, GetMapID = function() return 1415 end }
        Eq(FT.Picked(3), nil, "not on the other kind of flight map")
        w.env.FlightMapFrame, w.here = nil, 2
        Eq(FT.Picked(3), nil, "not from another place")
        w.here, w.names = 1, { NAMES[1], NAMES[2], "Elsewhere", NAMES[4], NAMES[5] }
        Eq(FT.Picked(3), nil, "not with another destination in the slot")
        w.names = nil
        FT.Forget()
        Eq(FT.Picked(3), nil, "not after the flight map opened again")
    end)
    Eq(FT.Picked(3), "10>20>30", "a readable pick needs none")
    w.open = false
    Eq(FT.Picked(3), nil, "no flight map open")
end

do  -- /fui flights: only flights at normal speed, with their route, seconds and build
    local FT, w = World()
    FT.Command()
    assert(not w.text and #w.printed == 1, "nothing timed: a line in chat, no window")
    FT.Learn("10>20>30", 121, "off")
    FT.Learn("10>20", 80, "on")
    FT.Learn("20>30", 60, "unknown")
    FT.Learn("70>80", 60, "off")   -- (not a flight the table has)
    FT.Command()
    assert(w.text:find("FlareUI flights:\n10>20>30=121@1.60.1.71619\n\n", 1, true), w.text)
    assert(not w.text:find("\n10>20=", 1, true) and not w.text:find("\n20>30=", 1, true) and not w.text:find("70>80", 1, true), "not the others")
end

do  -- the shipped data: every flight has a sound time, and a stop never saves more than its two legs take
    local FT = World({ data = true })
    local legs = 0
    for from, list in pairs(FT.LEGS) do
        for to, seconds in pairs(list) do
            legs = legs + 1
            assert(from ~= to and seconds > 10 and seconds < 1200, from .. ">" .. to)
        end
    end
    assert(legs > 250, "every direct flight: " .. legs)
    for _, name in ipairs({ "CUTS", "EST_CUTS" }) do
        for stop, saved in pairs(FT[name]) do
            local a, via, b = stop:match("^(%d+)>(%d+)>(%d+)$")
            a, via, b = tonumber(a), tonumber(via), tonumber(b)
            local first, second = FT.LEGS[a][via], FT.LEGS[via][b]
            assert(saved >= 0 and saved < first + second, name .. " " .. stop)
            assert(name == "CUTS" or not FT.CUTS[stop], "timed and estimated: " .. stop)
        end
    end
end

do  -- flights timed in the game (tools/flights/reports.csv), direct and through Ironforge
    local FT = World({ data = true })
    for route, timed in pairs({ ["2>5"] = 113, ["6>14"] = 265, ["3242>559"] = 37, ["8>6>74"] = 153, ["8>3276>5"] = 315, ["41>31>32>64"] = 548 }) do
        local seconds = FT.Estimate(route)
        assert(seconds and math.abs(seconds - timed) <= 3, route .. ": " .. tostring(seconds) .. ", timed " .. timed)
    end
end

print("PASS flight times: routes, built-in and own times, Frequent Flier, export, data")
