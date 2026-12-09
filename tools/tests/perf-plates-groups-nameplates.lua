-- Nameplates: work that stops while nothing needs it, and comes back when something does.
-- The whole module through its own claim / release events (fixtures/nameplate-claims.lua).
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))()
local NP = T.NP
local token = "nameplate1"
local plate = T.plate(token)
T.claim(token)
local p = assert(T.parts(plate), "the plate is claimed")
local base = p.tdb

-- Threat Glow: the pulse clock runs only while a threat border shows
do
    local pulse, driver = p.threatFx.pulse, NP.Pulse.driver
    p.tdb = setmetatable({ threatGlow = true, targetBorder = true }, { __index = base })
    local red = { 1, 0, 0 }
    local function paint(threat)
        p.threatRGB, p.threatKey = threat and red or nil, threat and "aggro" or nil
        p.borderDirty = true
        NP.PaintBorder(p)
    end
    paint(true)
    assert(p.threatFx:IsShown() and pulse:IsPlaying() and driver:IsShown(), "threat: the border pulses")
    paint(false)
    assert(not p.threatFx:IsShown() and not pulse:IsPlaying(), "threat gone: off the clock")
    assert(not NP.Pulse.set[p.threatFx.edge] and not driver:IsShown(), "nothing pulses: the clock stops")
    paint(true)
    assert(pulse:IsPlaying() and driver:IsShown(), "threat back: it pulses again")
    -- the plate let go while its glow pulsed: off the clock too
    T.release(token)
    assert(not T.parts(plate) and not pulse:IsPlaying() and not driver:IsShown(), "released: the clock stops")
    -- claimed again: the border is painted afresh, so the glow pulses again with threat on the new unit
    T.claim(token)
    p = assert(T.parts(plate))
    p.tdb = setmetatable({ threatGlow = true, targetBorder = true }, { __index = base })
    paint(true)
    assert(p.threatFx:IsShown() and pulse:IsPlaying() and driver:IsShown(), "re-claimed: pulsing with threat")
    paint(false)
    p.tdb = base
end

-- Arrow Position Top: worked out only when that position is in use
do
    local asked, ArrowTop = 0, NP.ArrowTop
    NP.ArrowTop = function(...) asked = asked + 1 return ArrowTop(...) end
    local top = p.arrows.top
    p.tdb = setmetatable({ targetArrows = "npe", targetArrowSide = "both" }, { __index = base })
    NP.PlaceSides(p)
    assert(asked == 0 and top.unplaced, "Left and Right: no top arrow height worked out")
    p.targetShown = true
    NP.UpdateTargetLook(p)
    assert(asked == 0 and p.arrows.left:IsShown() and not top:IsShown(), "your target: the side arrows only")
    -- switched to Top: the next target look places it before it shows
    p.tdb = setmetatable({ targetArrows = "npe", targetArrowSide = "top" }, { __index = base })
    NP.UpdateTargetLook(p)
    assert(asked >= 1 and top:IsShown() and not top.unplaced and not p.arrows.left:IsShown(), "Top: placed, then shown")
    local _, rel, _, _, y = top:GetPoint()
    assert(rel == p.box and y == ArrowTop(p), "at the height the layout gives it")
    -- with Top in use every layout places it, as before
    asked = 0
    NP.PlaceSides(p)
    assert(asked == 1 and select(5, top:GetPoint()) == y)
    NP.ArrowTop = ArrowTop
    p.targetShown, p.tdb = nil, base
    NP.UpdateTargetLook(p)
end

-- Threat Percentage's placing is one shared function, not one made per colour update
do
    local made = 0
    local place = NP.PlaceThreatText
    NP.PlaceThreatText = function(...) made = made + 1 return place(...) end
    NP.UpdateThreatText(p, p.tdb)
    assert(made == 1, "UpdateThreatText places through NP.PlaceThreatText")
    NP.PlaceThreatText = place
end
assert(#T.errors == 0, T.errors[1])
print("PASS: nameplate threat pulse sleeps with no threat border, the top arrow is placed only for Top")
