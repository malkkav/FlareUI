-- /fui perf profile (Perf.lua section 4): off = nothing wrapped; start wraps and counts; nested calls are
-- not counted twice; stop puts every function back (the same function); the report is ordered by own time.
local Fixture = dofile("tools/tests/fixtures/settings-ui.lua")

-- A fresh game with a small FlareUI: a module table, its own event frame, frames it must not touch,
-- an AceEvent registry and LibActionButton's event frame. clock is the game's time in ms.
local function NewGame()
    local ui = Fixture.new()
    local env = ui.env
    local g = { ui = ui, env = env, clock = 0, messages = {}, gameMS = 0 }
    env.print = function(text) g.messages[#g.messages + 1] = text end
    env.date = function() return "2026-12-14 20:00" end
    env.GetBuildInfo = function() return "1.16", "12345" end
    env.GetTimePreciseSec = function() return g.clock / 1000 end
    env.Enum = { AddOnProfilerMetric = { LastTime = "LastTime", RecentAverageTime = "RecentAverageTime" } }
    env.C_AddOnProfiler = {
        IsEnabled = function() return true end,
        GetAddOnMetric = function(_, metric) return metric == "LastTime" and g.gameMS or 0 end,
        GetOverallMetric = function() return 0 end,
        GetApplicationMetric = function() return 0 end,
    }
    -- (the fixture's frames lack these two: a real frame has its userdata at [0] and IsProtected)
    local Widget = getmetatable(env.UIParent)
    Widget.IsProtected = function(self) return self.protected == true end
    if not Widget.SetMultiLine then function Widget:SetMultiLine(value) self.multiLine = value end end
    local create = env.CreateFrame
    env.CreateFrame = function(...)
        local frame = create(...)
        rawset(frame, 0, newproxy())
        return frame
    end
    local function tick(ms) return function() g.clock = g.clock + ms end end

    local ns = {
        db = { global = {}, profile = {} }, modules = {},
        BORDER_COLOR = { r = 0.6, g = 0.4, b = 0.3 },
        IsGamepadUI = function() return false end,
    }
    g.ns = ns
    local NP = {}
    ns.Nameplates, ns.modules.Nameplates = NP, NP
    function NP.Inner() g.clock = g.clock + 5 end
    function NP.Outer()
        g.clock = g.clock + 3
        NP.Inner()
        return "a", nil, "c", nil
    end
    NP.Sub = { Deep = tick(1) }
    NP.cache = { data = tick(100) }        -- lower-case: data, left alone
    ns.SetThing = tick(2)                  -- a function on ns itself
    env.GlobalHelper = tick(50)
    NP.GlobalHelper = env.GlobalHelper     -- a game function kept on the table: not FlareUI's
    NP.Router = env.CreateFrame("Frame")   -- FlareUI's own event frame
    NP.Router:SetScript("OnEvent", tick(4))
    NP.Router:RegisterEvent("UNIT_AURA")
    NP.Child = env.CreateFrame("Frame", nil, env.UIParent)
    NP.Child:SetScript("OnEvent", tick(70))
    NP.Secure = env.CreateFrame("Frame")
    NP.Secure.protected = true
    NP.Secure:SetScript("OnEvent", tick(70))
    NP.Player = env.CreateFrame("Frame", "PlayerFrame")
    NP.Player:SetScript("OnEvent", tick(70))
    NP.Button = env.CreateFrame("Button")
    NP.Button:SetScript("OnEvent", tick(70))
    -- libraries: AceEvent (embedded into NP) and LibActionButton
    local registry = { Fire = function() end, events = {} }
    local AceEvent = { events = registry, RegisterEvent = function() end }
    NP.RegisterEvent = AceEvent.RegisterEvent
    local other = {}
    g.aceList = { [NP] = tick(6), [other] = tick(80) }
    registry.events.PLAYER_REGEN_DISABLED = g.aceList
    local LAB = { eventFrame = env.CreateFrame("Frame") }
    LAB.eventFrame:SetScript("OnEvent", tick(0.5))
    LAB.eventFrame:SetScript("OnUpdate", tick(0.25))
    env.LibStub = setmetatable({ libs = { ["AceEvent-3.0"] = AceEvent, ["LibActionButton-1.0"] = LAB } }, {
        __call = function(self, name)
            if name == "LibSharedMedia-3.0" then return { Fetch = function() return "border" end } end
            return self.libs[name]
        end,
    })
    g.NP, g.LAB, g.AceEvent, g.other = NP, LAB, AceEvent, other
    return g
end

local function Load(g)
    g.ui:load("Perf.lua", g.ns)
    g.prof = g.ns.Perf.Profile
end

-- every function slot, frame script and callback the profiler could touch, as it is now
local function Snapshot(g)
    local NP = g.NP
    local seen, snap = {}, {}
    local function walk(t, path)
        if seen[t] then return end
        seen[t] = true
        local keys = {}   -- (in order: a table reached twice is named by its first path)
        for k in pairs(t) do keys[#keys + 1] = k end
        table.sort(keys, function(a, b) return tostring(a) < tostring(b) end)
        for _, k in ipairs(keys) do
            local v = t[k]
            if type(v) == "function" then snap[path .. "." .. tostring(k)] = v
            elseif type(v) == "table" and rawget(v, 0) == nil and type(k) == "string" then walk(v, path .. "." .. k) end
        end
    end
    walk(g.ns, "ns")
    for _, key in ipairs({ "Router", "Child", "Secure", "Player", "Button" }) do
        snap[key .. ":OnEvent"] = NP[key]:GetScript("OnEvent")
    end
    snap["LAB:OnEvent"] = g.LAB.eventFrame:GetScript("OnEvent")
    snap["LAB:OnUpdate"] = g.LAB.eventFrame:GetScript("OnUpdate")
    snap["ace:NP"], snap["ace:other"] = g.aceList[NP], g.aceList[g.other]
    return snap
end

local function SameAs(g, before, what)
    local after = Snapshot(g)
    for key, fn in pairs(before) do assert(after[key] == fn, what .. ": " .. key .. " changed") end
end

local function Driver(g)
    return g.ui:find(function(frame) return frame:GetScript("OnUpdate") == g.prof.OnFrame end)
end

-- off: loading the file wraps nothing and leaves no frame running
do
    local g = NewGame()
    local before = Snapshot(g)
    Load(g)
    SameAs(g, before, "off")
    assert(not g.prof.Running() and Driver(g) == nil, "nothing runs until a command")
    g.ns.Perf.Command("profile report")
    assert(g.messages[#g.messages]:find("No function profile yet", 1, true))
    g.ns.Perf.Command("profile stop")
    assert(g.messages[#g.messages]:find("No function profile is running", 1, true))
end

-- start: FlareUI's functions, its own event frame, its callbacks and LibActionButton's frame are wrapped;
-- the game's function, data tables, child, protected, named and button frames and other addons' callbacks are not
do
    local g = NewGame()
    Load(g)
    local NP, before = g.NP, Snapshot(g)
    g.ns.Perf.Command("profile start")
    assert(g.prof.Running() and Driver(g), "running, with its frame driver")
    assert(g.messages[#g.messages]:find("Function profile running", 1, true))
    local after = Snapshot(g)
    for _, key in ipairs({ "ns.Nameplates.Outer", "ns.Nameplates.Inner", "ns.Nameplates.Sub.Deep", "ns.SetThing",
                           "Router:OnEvent", "LAB:OnEvent", "LAB:OnUpdate", "ace:NP" }) do
        assert(after[key] ~= before[key], key .. " is wrapped")
    end
    for _, key in ipairs({ "ns.Nameplates.cache.data", "ns.Nameplates.GlobalHelper", "ns.Nameplates.RegisterEvent",
                           "Child:OnEvent", "Secure:OnEvent", "Player:OnEvent", "Button:OnEvent", "ace:other",
                           "ns.Perf.Command" }) do
        assert(after[key] == before[key], key .. " is left alone")
    end
    -- a wrapped call passes its arguments and every return value through
    local n = select("#", NP.Outer())
    local a, b, c = NP.Outer()
    assert(n == 4 and a == "a" and b == nil and c == "c", "returns unchanged")
    g.ns.Perf.Command("profile stop")
end

-- counting: nested calls are not counted twice (own vs with); events are counted per name
do
    local g = NewGame()
    Load(g)
    local NP = g.NP
    g.prof.Start(false)
    NP.Outer()                                  -- 3 own + 5 in Inner
    NP.Sub.Deep()
    g.ui:emit("UNIT_AURA", "nameplate1")        -- Router: 4
    g.aceList[NP]("PLAYER_REGEN_DISABLED")      -- the AceEvent callback: 6
    g.gameMS = 30
    Driver(g):RunScript("OnUpdate")             -- the frame closes
    local outer = g.prof.Report():match("\n  (Nameplates%.Outer [^\n]+)")
    assert(outer == "Nameplates.Outer | 1 | 3.00 | 8.00 | 0.00 | 8.000 | 8.00", outer)
    local report = g.prof.Report()
    assert(report:find("Nameplates.Inner | 1 | 5.00 | 5.00", 1, true), "Inner's own time once")
    -- 8 + 1 + 4 + 6 = 19 ms of top-level work (not 24: Inner's 5 ms is inside Outer's)
    assert(report:find("Seen: 19.0 ms of FlareUI work", 1, true), report)
    assert(report:find("Blizzard's profiler counted 30.0 ms", 1, true) and report:find("about 63% of it", 1, true))
    assert(report:find("\n  UNIT_AURA | 1 | 4.00", 1, true) and report:find("\n  PLAYER_REGEN_DISABLED | 1 | 6.00", 1, true))
    assert(report:find("Nameplates on PLAYER_REGEN_DISABLED | 1 | 6.00", 1, true))
    assert(report:find("\n  0.0 | 19.00 | Nameplates.Outer (8.00 ms) | UNIT_AURA, PLAYER_REGEN_DISABLED", 1, true), report)
    -- in a fight: own time is also kept apart, and the frame is marked
    g.ui:emit("PLAYER_REGEN_DISABLED")
    NP.Sub.Deep()
    Driver(g):RunScript("OnUpdate")
    g.ui:emit("PLAYER_REGEN_ENABLED")
    NP.Sub.Deep()
    report = g.prof.Report()
    assert(report:find("Nameplates.Sub.Deep | 3 | 3.00 | 3.00 | 1.00", 1, true), report)
    assert(report:find("1.0 ms of it in a fight", 1, true) and report:find("\n  0.0 (fight) | 1.00 | Nameplates.Sub.Deep", 1, true))
    g.prof.Stop()
end

-- a call that errors never leaves: the next top-level call is still top-level once its frame ends
do
    local g = NewGame()
    Load(g)
    local NP = g.NP
    NP.Broken = function() g.clock = g.clock + 1 error("boom") end
    g.prof.Start(false)
    assert(not pcall(NP.Broken))
    Driver(g):RunScript("OnUpdate")
    NP.Inner()
    assert(g.prof.Report():find("Seen: 5.0 ms", 1, true), "Inner counted as top-level after the error")
    g.prof.Stop()
end

-- stop: every slot gets back the very function it had; a slot FlareUI set again keeps the new one
do
    local g = NewGame()
    Load(g)
    local NP, before = g.NP, Snapshot(g)
    g.prof.Start(false)
    NP.Outer()
    local replaced = function() end
    NP.Replaced = nil
    NP.Inner = replaced          -- FlareUI sets the field again while the profile runs
    before["ns.Nameplates.Inner"] = replaced
    g.prof.Stop()
    SameAs(g, before, "stopped")
    assert(not g.prof.Running() and Driver(g) == nil, "the frame driver stops too")
    assert(g.ns.db.global.perfProfile:find("1 places were set again", 1, true))
    assert(g.messages[#g.messages]:find("every function is back", 1, true))
    -- off again: calls are not counted
    NP.Sub.Deep()
    assert(not g.prof.Report():find("Nameplates.Sub.Deep", 1, true))
    -- a second run starts from zero
    g.prof.Start(false)
    NP.Sub.Deep()
    g.prof.Stop()
    SameAs(g, before, "stopped twice")
    local report = g.prof.Report()
    assert(report:find("Nameplates.Sub.Deep | 1 | 1.00", 1, true) and not report:find("Nameplates.Outer |", 1, true))
end

-- the report: top 25 by own time, biggest first, in the copy window
do
    local g = NewGame()
    Load(g)
    local NP = g.NP
    NP.Many = {}
    for i = 1, 30 do NP.Many["F" .. string.format("%02d", i)] = function() g.clock = g.clock + i end end
    g.prof.Start(false)
    for i = 1, 30 do NP.Many["F" .. string.format("%02d", i)]() end
    NP.Sub.Deep()
    g.prof.OnFrame()   -- (the frame closes: a slow frame lists its biggest calls)
    g.ns.Perf.Command("profile report")
    local window = g.env.FlareUI_PerfReport
    assert(window and window:IsShown(), "shown in the copy window")
    local text = window.text
    local order = {}
    local block = text:match("TOP 25 BY OWN TIME[^\n]*\n[^\n]*\n(.-)\n\n")
    for name in block:gmatch("  ([%w%.]+) |") do order[#order + 1] = name end
    assert(#order == 25, "top 25 only: " .. #order)
    assert(order[1] == "Nameplates.Many.F30" and order[25] == "Nameplates.Many.F06", order[1] .. " .. " .. order[25])
    assert(text:find("still running", 1, true) and text:find("NOT SEEN", 1, true))
    assert(text:find("most: Nameplates.Many.F30 30.00, Nameplates.Many.F29 29.00", 1, true), "a slow frame's biggest calls")
    g.prof.Stop()
end

-- login: armed, it starts when FlareUI has loaded (before the modules start) and once only; what the
-- modules add while starting is wrapped at the first loading screen
do
    local g = NewGame()
    Load(g)
    g.ns.Perf.Command("profile login")
    assert(g.ns.db.global.perfProfileAtLogin == true)

    local h = NewGame()
    h.env.FlareUI2_DB = { global = { perfProfileAtLogin = true } }
    Load(h)
    assert(not h.prof.Running(), "not before FlareUI has loaded")
    h.ui:emit("ADDON_LOADED", "OtherAddon")
    assert(not h.prof.Running())
    h.ui:emit("ADDON_LOADED", "FlareUI")
    assert(h.prof.Running() and h.env.FlareUI2_DB.global.perfProfileAtLogin == nil, "started, once")
    local late = function() h.clock = h.clock + 2 end
    h.NP.Late = late
    h.ui:emit("PLAYER_ENTERING_WORLD")
    assert(h.NP.Late ~= late, "added while the modules started: wrapped")
    h.NP.Late()
    h.prof.Stop()
    assert(h.NP.Late == late)
    assert(h.ns.db.global.perfProfile:find("started at login", 1, true))
    assert(h.ns.db.global.perfProfile:find("Nameplates.Late | 1 | 2.00", 1, true))
end

print("PASS: function profile wraps only FlareUI's own code, counts nested calls once, restores every function and ranks the report")
