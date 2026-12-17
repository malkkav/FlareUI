-- Run from the repository root: luajit tools/tests/nameplates-aura-warm.lua
-- Aura rows ready before the pull: out of a fight, in frames with time to spare, spare plates build their
-- aura rows ahead (containers, then one row a frame), so plates that show up in a fight build none.
local clock = 0
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))(function(env)
    dofile("tools/tests/fixtures/aura-containers.lua")(env)
    env.C_StringUtil = env.C_StringUtil or { CreateNumericRuleFormatter = function() end }
    env.debugprofilestop = function() return clock end
    local Widget = getmetatable(env.UIParent)
    function Widget:SetMouseMotionEnabled(on) self.motion = on end
    function Widget:SetMouseClickEnabled(on) self.clicks = on end
    for _, method in ipairs({ "SetReverse", "SetDrawSwipe", "SetUseCircularEdge", "SetEdgeTexture" }) do
        Widget[method] = function(self, value) self[method .. "Value"] = value end
    end
end)
local NP, ui = T.NP, T.ui
local driver = NP.Warm.driver
local frameAt = 0
local function NextFrame()
    frameAt = frameAt + 1
    ui.time = 1000 + frameAt
    clock = 0
end
local function Rows(p)
    local n = 0
    for _, entry in pairs(p.auras or {}) do if entry.all then n = n + 1 end end
    return n
end

for _ = 1, 80 do
    if #NP.sparesToLayOut == 0 then break end
    NP.LayOutSpares()
end
assert(#NP.sparesToLayOut == 0 and driver:IsShown(), "the spares laid out: the warm-up starts")

-- a frame with no time left builds nothing
NextFrame()
T.ns.WorkLeft(0)   -- (other work started the frame)
clock = 1000
driver:RunScript("OnUpdate", 0)
for _, s in ipairs(NP.Pool()) do assert(not s.auras, "no time left: nothing built") end

-- in a fight nothing is built, and the warm-up sleeps
ui.combat = true
NextFrame()
driver:RunScript("OnUpdate", 0)
assert(not driver:IsShown(), "in a fight: asleep")
ui.combat = false
NP.WarmStart()

-- out of a fight: one step a frame (the containers, then one new row), until enough plates are ready
local steps, plates, maxNew, unusedSeen = 0, {}, 0, 0
local Step = NP.WarmStep
NP.WarmStep = function(p)
    local before = Rows(p)
    plates[p] = true
    Step(p)
    maxNew = math.max(maxNew, Rows(p) - before)
    -- (a row not built yet, or not in use, keeps no anchors)
    for _, entry in pairs(p.auras or {}) do
        if entry.used == false then
            unusedSeen = unusedSeen + 1
            assert(entry.container:GetNumPoints() == 0, "a row not in use keeps no anchors")
        end
    end
    steps = steps + 1
end
for _ = 1, 400 do
    if not driver:IsShown() then break end
    NextFrame()
    driver:RunScript("OnUpdate", 0)
end
NP.WarmStep = Step
assert(not driver:IsShown(), "done: the warm-up stops")
local ready, any = 0, nil
for p in pairs(plates) do
    assert(not p.unit and p.auras, "spares only")
    if not p.warmPending then
        ready = ready + 1
        if p.layKind == "enemyNpc" then any = p end
    end
end
local total = 0
for _, s in ipairs(NP.Pool()) do if s.auras and not s.warmPending then total = total + 1 end end
assert(ready >= 1 and total <= 24, "plates made ready, a crowd's worth at most: " .. total)
assert(maxNew <= 1, "never more than one new row a frame")
assert(any.auras.debuffs.all and any.auras.debuffs.used, "a ready plate has its debuff row")
for _, entry in pairs(any.auras) do assert(entry.unit == "none", "a spare's rows listen to no unit") end
assert(unusedSeen > 0, "rows waiting to be built were seen")

-- a unit arrives: a ready spare of its type is taken, and nothing is laid out or built
-- (one ready spare among unready ones of the same type: the ready one is taken)
local kinds = {}
for _, s in ipairs(NP.Pool()) do
    kinds[s] = { s.layKind, s.layFull }
    if s ~= any then
        if s.auras then s.layKind = "x" else s.layKind, s.layFull = any.layKind, any.layFull end
    end
end
local laid, Layout = 0, NP.Layout
NP.Layout = function(...) laid = laid + 1 return Layout(...) end
local game = T.plate("nameplate1")
T.claim("nameplate1")
NP.Layout = Layout
local p = assert(T.parts(game))
assert(p == any, "the ready spare is taken")
for s, k in pairs(kinds) do if s ~= p then s.layKind, s.layFull = k[1], k[2] end end
assert(p.auras and not p.warmPending and Rows(p) >= 1, "a plate with its rows built")
assert(laid == 0 and not p.rowsQueued, "no layout, no rows to build in the claim")
NP.AuraQueue.driver:RunScript("OnUpdate", 0)
assert(p.auras.debuffs.unit == "nameplate1", "its rows take the unit")
T.release("nameplate1")

-- a plate whose rows were only partly built is laid out as it is claimed: the layout builds the rest
do
    local half
    for _, s in ipairs(NP.Pool()) do
        if not s.unit and s.auras and not s.warmPending then half = s break end
    end
    half.warmPending = true
    half.layKind = "enemyNpc"
    -- (it alone matches the claim)
    for _, s in ipairs(NP.Pool()) do if s ~= half and s.layKind == "enemyNpc" then s.layKind = "x" end end
    local game2 = T.plate("nameplate2")
    NP.Layout = function(...) laid = laid + 1 return Layout(...) end
    laid = 0
    T.claim("nameplate2")
    NP.Layout = Layout
    assert(T.parts(game2) == half and laid == 1 and not half.warmPending, "partly built: laid out in the claim")
end
assert(#T.errors == 0, T.errors[1])
print("PASS: nameplate aura rows are built ahead out of a fight, one a frame, and a claim reuses them")
