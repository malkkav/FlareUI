local _, ns = ...

--------------------------------------------------
-- FLIGHT TIMES: how long a flight takes, for the Flight Timer (ResourceBars.lua 10b) and the flight map
-- A route is its flight points' IDs in order, "8>6>74" (Thelsamar, Ironforge, Thorium Point): the game
-- picks the stops from the points your character knows, so the same two places can be two flights.
-- FlightTimesData.lua holds the times: every direct flight (FT.LEGS), and what a flight saves by cutting
-- the corner at a stop (FT.CUTS from timed flights, FT.EST_CUTS estimated). tools/flighttimes.js writes it,
-- and docs/flight-times.md, the table with what players have confirmed.
-- Your own flights win over it: db.global.flightRoutes[route] = { off = { seconds, build }, on = the same for a
-- flight with Frequent Flier, its seconds as at normal speed }. When the client can't say whether a character has
-- it, the flight stays that character's: CharDB().flightRoutes[route] = { seconds as flown, build }.
--------------------------------------------------
local FT = {}
ns.FlightTimes = FT
FT.PERK = 1225490       -- Frequent Flier, a Legacy talent: flight path mounts are 20% faster
FT.PERK_SPEED = 1.2
FT.APART = 3            -- seconds a time from an older build may differ from the built-in one

local function Build()
    local version, number = GetBuildInfo()
    return ("%s.%s"):format(version or "?", number or "?")
end

local function Routes(perk)
    local store = perk == "unknown" and ns.CharDB() or ns.db and ns.db.global
    if not store then return {} end
    store.flightRoutes = store.flightRoutes or {}
    return store.flightRoutes
end

--------------------------------------------------
-- 1. THE ROUTE ON THE OPEN FLIGHT MAP
--------------------------------------------------
-- the open flight map's ID, and which map it is: Blizzard's flight map, or the old taxi window
local function OpenMap()
    local map = _G.FlightMapFrame
    if map and map:IsShown() then return map:GetMapID(), "map" end
    return GetTaxiMapID and GetTaxiMapID() or nil, "window"
end

-- the slot you stand at
local function Here()
    for slot = 1, NumTaxiNodes() do
        if TaxiNodeGetType(slot) == "CURRENT" then return slot end
    end
end

-- the open flight map's flight point IDs by slot, or nil
local function Points()
    local mapID = OpenMap()
    if not (type(mapID) == "number" and mapID > 0 and TaxiNodeName and C_TaxiMap and C_TaxiMap.GetAllTaxiNodes) then return nil end
    local ids = {}
    for _, node in ipairs(C_TaxiMap.GetAllTaxiNodes(mapID) or {}) do
        -- (slot numbers are the open map's own: the name says the node is the slot's)
        if not node.isMapLayerTransition and node.slotIndex and node.name == TaxiNodeName(node.slotIndex) then
            ids[node.slotIndex] = node.nodeID
        end
    end
    return ids
end

-- The route to a slot of the open flight map as "8>6>74", or nil when any part of it can't be told for sure
function FT.Route(slot)
    if not (slot and NumTaxiNodes and TaxiNodeGetType and GetNumRoutes and TaxiGetNodeSlot) then return nil end
    local here, ids = Here(), Points()
    if not (here and ids) or here == slot then return nil end
    local at, route = here, ids[here]
    for hop = 1, GetNumRoutes(slot) or 0 do
        local from, to = TaxiGetNodeSlot(slot, hop, true), TaxiGetNodeSlot(slot, hop, false)
        if from ~= at or not (route and ids[to]) then return nil end
        at, route = to, route .. ">" .. ids[to]
    end
    if at ~= slot then return nil end
    return route
end

-- The route last pointed at, for a pick whose route can't be read any more. It counts only while the same
-- flight map is open on the same layer, from the same point, with the same destination in the slot: a slot
-- number means another flight on the next map. ResourceBars.lua forgets it when a flight map opens, closes or
-- changes layer.
function FT.Remember(slot)
    local route = FT.Route(slot)
    FT.seen = nil
    if route then
        local mapID, kind = OpenMap()
        FT.seen = { route = route, slot = slot, mapID = mapID, kind = kind }
    end
    return route
end
function FT.Forget() FT.seen = nil end
function FT.Picked(slot)
    local route = FT.Route(slot)
    if route then return route end
    local seen = FT.seen
    if not (seen and seen.slot == slot) then return nil end
    local mapID, kind = OpenMap()
    local here, ids = Here(), Points()
    if mapID ~= seen.mapID or kind ~= seen.kind or not (here and ids and ids[here] and ids[slot]) then return nil end
    local from, to = seen.route:match("^(%d+)>.-(%d+)$")
    if tonumber(from) ~= ids[here] or tonumber(to) ~= ids[slot] then return nil end
    return seen.route
end

--------------------------------------------------
-- 2. ITS TIME
--------------------------------------------------
-- "on" or "off", and "unknown" when the client can't say
function FT.Perk()
    if not ns.HasLegacyTalent then return "unknown" end
    local has = ns.HasLegacyTalent(FT.PERK)
    if has == nil then return "unknown" end
    return has and "on" or "off"
end
local function Speed(perk) return perk == "on" and FT.PERK_SPEED or 1 end

-- The built-in seconds at normal speed, and whether they're a guess (a stop nobody timed). nil: a flight
-- the data doesn't have
function FT.Estimate(route)
    if not (route and FT.LEGS) then return nil end
    local seconds, guess, before, last = 0, false, nil, nil
    for id in route:gmatch("%d+") do
        id = tonumber(id)
        if last then
            local leg = FT.LEGS[last] and FT.LEGS[last][id]
            if not leg then return nil end
            seconds = seconds + leg
            if before then
                local stop = before .. ">" .. last .. ">" .. id
                local saved = FT.CUTS[stop]
                if not saved then guess, saved = true, FT.EST_CUTS[stop] or 0 end
                seconds = seconds - saved
            end
        end
        before, last = last, id
    end
    if seconds <= 0 then return nil end
    return seconds, guess
end

-- What this character's flight takes, and whether that's a guess: your own time for the route, else the
-- built-in one. nil when neither is known
function FT.Time(route, perk)
    if not route then return nil end
    local own, build = Routes(perk)[route] or {}, Build()
    if perk == "unknown" and own.build == build then return own.seconds, false end
    local seconds, guess = FT.Estimate(route)
    -- this build's own time first, and the one at normal speed. A patch may have moved the path since an older
    -- build's: that has to agree with the built-in one
    local function Stands(timed) return timed and (not seconds or guess or math.abs(timed.seconds - seconds) <= FT.APART) end
    local mine = perk ~= "unknown" and (own.off and own.off.build == build and own.off or own.on and own.on.build == build and own.on
        or Stands(own.off) and own.off or Stands(own.on) and own.on)
    if mine then seconds, guess = mine.seconds, false end
    if not seconds then return nil end
    return seconds / Speed(perk), guess
end

-- A flight timed from take-off to landing. Flights with and without the perk are kept apart, as only those
-- without can go to the flight time table
function FT.Learn(route, seconds, perk)
    local routes, timed = Routes(perk), { seconds = math.floor(seconds * Speed(perk) + 0.5), build = Build() }
    if perk == "unknown" then routes[route] = timed return end
    routes[route] = routes[route] or {}
    routes[route][perk] = timed
end

--------------------------------------------------
-- 3. /fui flights: your timed flights, to send in for the table (docs/flight-times.md)
--------------------------------------------------
-- (only flights the data has: tools/flighttimes.js refuses the rest)
function FT.Export()
    local lines = {}
    for route, own in pairs(Routes()) do
        if own.off and FT.Estimate(route) then lines[#lines + 1] = ("%s=%d@%s"):format(route, own.off.seconds, own.off.build) end
    end
    table.sort(lines)
    return lines
end

function FT.Command()
    local L = ns.L
    local lines = FT.Export()
    if #lines == 0 then
        ns.Print(L["No flights to send yet. Fly with the Flight Timer on; flights with Frequent Flier don't count."])
        return
    end
    ns.Perf.ShowText(L["Your timed flights"], "FlareUI flights:\n" .. table.concat(lines, "\n")
        .. "\n\nhttps://github.com/malkkav/FlareUI/blob/main/docs/flight-times.md")
end
