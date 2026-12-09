-- DoesItDie Plus finds our health bar through a health-named field on the game plate (FlareUIHealthBar).
-- The whole Nameplates module runs (fixtures/nameplate-claims.lua); plates come and go by the client's events.
local T = dofile('tools/tests/fixtures/nameplate-claims.lua')
local E, NP = T.env, T.NP
E.UsefulPlatesAndTooltips_API = {}

-- the live bar is exported, and only reads as shown while our bar, our plate and the game plate all show
local a = T.plate('nameplate1')
T.claim('nameplate1')
local held = assert(T.parts(a), 'the plate is claimed')
assert(a.FlareUIHealthBar == held.health, 'Plus must find the live replacement through a health-named field')
assert(a.FlareUIHealthBar:IsVisible())
held.health:Hide(); assert(not a.FlareUIHealthBar:IsVisible())
held.health:Show(); held.root:Hide(); assert(not a.FlareUIHealthBar:IsVisible())
held.root:Show(); a:Hide(); assert(not a.FlareUIHealthBar:IsVisible()); a:Show()
assert(a.FlareUIHealthBar:IsVisible())
T.release('nameplate1')
assert(T.parts(a) == nil and a.FlareUIHealthBar == nil and not held.health:IsVisible())

-- the pool (40, as Blizzard's) serves more than 40 distinct game plate objects over its lifetime
local given, used, count = T.stats.given, {}, 0
for _ = 1, 80 do
    local p = T.plate('nameplate2')
    T.claim('nameplate2')
    local mine = assert(T.parts(p), 'every new game plate gets one of ours')
    assert(p.FlareUIHealthBar == mine.health, 'normal cross-plate reuse is preserved')
    if not used[mine] then used[mine], count = true, count + 1 end
    T.release('nameplate2')
    assert(p.FlareUIHealthBar == nil)
end
assert(T.stats.given == given and count <= NP.C.POOL, 'released plates go back to the pool')

-- a bar another addon put under the field is never taken or cleared
local foreign = E.CreateFrame('StatusBar', nil, a)
a.FlareUIHealthBar = foreign
T.claim('nameplate1'); assert(a.FlareUIHealthBar == foreign)
T.release('nameplate1'); assert(a.FlareUIHealthBar == foreign)
a.FlareUIHealthBar = nil
T.claim('nameplate1'); a.FlareUIHealthBar = foreign
T.release('nameplate1'); assert(a.FlareUIHealthBar == foreign)
a.FlareUIHealthBar = nil

-- a claim that fails part way lets the plate go again, and leaves no field behind
assert(#T.errors == 0, 'nothing failed so far: ' .. tostring(T.errors[1]))
local updateAll, errors, failed = NP.UpdateAll, #T.errors, nil
NP.UpdateAll = function(p) failed = p; error('injected update failure') end
T.claim('nameplate1')
NP.UpdateAll = updateAll
assert(#T.errors == errors + 1 and T.errors[#T.errors]:find('^Nameplates Claim: .*injected update failure'), 'the failure is logged')
assert(failed and T.parts(a) == nil and a.FlareUIHealthBar == nil and not failed.health:IsVisible())

-- original DoesItDie caches bars without rechecking their ancestry: no export while it runs
E.DoesItDie = {}
T.claim('nameplate1')
assert(T.parts(a) and a.FlareUIHealthBar == nil, 'do not expose pooled bars to original DoesItDie\'s ancestry-blind cache')
T.release('nameplate1'); E.DoesItDie = nil
-- without Plus: nothing changes on the game plate
E.UsefulPlatesAndTooltips_API = nil
T.claim('nameplate1'); assert(T.parts(a) and a.FlareUIHealthBar == nil, 'unrelated addon configurations stay unchanged')
T.release('nameplate1')
E.UsefulPlatesAndTooltips_API = {}

-- a plate with no unit frame, and a forbidden plate, are left alone
local empty = T.plate('nameplate3', true)
T.claim('nameplate3'); assert(T.parts(empty) == nil and empty.FlareUIHealthBar == nil)
a.IsForbidden = function() return true end
T.claim('nameplate1'); assert(T.parts(a) == nil and a.FlareUIHealthBar == nil)
T.release('nameplate1')
a.IsForbidden = nil

-- and none of that cost the pool a plate: forty game plates at once still each get one of ours
given = T.stats.given
for i = 1, NP.C.POOL do
    local unit = 'nameplate' .. (100 + i)
    local p = T.plate(unit)
    T.claim(unit)
    assert(T.parts(p) and p.FlareUIHealthBar == T.parts(p).health, 'plate ' .. i .. ' of the pool')
end
assert(T.stats.given == given)
-- (12-08) its public bar source: registered once, our live bar for a plate we hold, nothing for any other
local sources = {}
E.UsefulPlatesAndTooltips_API = { Frames = { RegisterPlateBarSource = function(owner, fn) sources[#sources + 1] = { owner, fn } end } }
NP.RegisterWithPlus(); NP.RegisterWithPlus()
assert(#sources == 1 and sources[1][1] == 'FlareUI', 'registered once')
local src = sources[1][2]
T.release('nameplate101')
local b = T.plate('nameplate1'); T.claim('nameplate1')
local bp = T.parts(b)
local bar, path = src(b)
assert(bar == bp.health and path == 'FlareUI nameplate health')
bp.health:Hide(); assert(src(b) == nil, 'no bar shown: nothing'); bp.health:Show()
assert(src({}) == nil, 'not our plate')
T.release('nameplate1'); assert(src(b) == nil, 'let go: nothing')
print('PASS: Plus health export and its bar source, hidden/empty/forbidden plates, ownership, failed claim and 80-object normal pool reuse')
