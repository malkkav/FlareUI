-- Blizzard's unit frames are pooled: on NAME_PLATE_UNIT_REMOVED the game plate gives its unit frame back,
-- and the next NAME_PLATE_UNIT_ADDED can hand that same frame to another game plate (Blizzard_NamePlates
-- AcquireUnitFrame / ReleaseUnitFrame). Letting go of the plate that held it before must not show it again
-- under the plate that holds it now (bearae 12-14: faint Blizzard bars behind names after battlegrounds).
-- The whole Nameplates module runs (fixtures/nameplate-claims.lua).
local T = dofile('tools/tests/fixtures/nameplate-claims.lua')
local E, NP = T.env, T.NP

-- a unit frame moves from game plate A to game plate B before our plate on A was let go
-- (the sync pass catches A's lost unit afterwards)
local a = T.plate('nameplate1')
local shared = a.UnitFrame
T.claim('nameplate1')
assert(T.parts(a) and shared:GetAlpha() == 0, 'our plate hides Blizzard\'s unit frame')
a.unitToken, a.UnitFrame = nil, nil            -- Blizzard: A cleared, its frame back in the pool
local b = T.plate('nameplate2', true)
b.UnitFrame = shared                           -- Blizzard: the pooled frame acquired for B
shared:SetParent(b)
T.claim('nameplate2')
assert(T.parts(b) and shared:GetAlpha() == 0, 'B\'s plate hides the frame it was handed')
NP.Sync()
assert(T.parts(a) == nil, 'the sync pass lets go of A')
assert(T.parts(b), 'B keeps its plate')
assert(shared:GetAlpha() == 0, 'letting go of A must not show the unit frame B now holds')
shared:SetAlpha(1)                             -- Blizzard fading the frame in again (KeepHidden still applies)
assert(shared:GetAlpha() == 0, 'B\'s unit frame stays muted')
T.release('nameplate2')
assert(shared:GetAlpha() == 1, 'B lets go: the frame is Blizzard\'s again')

-- two plates swap frames on a re-add, ours claimed in the order the game sends them
local c, d = T.plate('nameplate3'), T.plate('nameplate4')
local fc, fd = c.UnitFrame, d.UnitFrame
T.claim('nameplate3'); T.claim('nameplate4')
c.UnitFrame, d.UnitFrame = fd, fc
fd:SetParent(c); fc:SetParent(d)
T.claim('nameplate3')                          -- c's plate let go and claimed again: it now holds fd
T.claim('nameplate4')                          -- d's old plate let go: fd is c's now, not given back
assert(fc:GetAlpha() == 0 and fd:GetAlpha() == 0, 'both swapped frames hidden under our plates')
T.release('nameplate3'); T.release('nameplate4')
assert(fc:GetAlpha() == 1 and fd:GetAlpha() == 1, 'both frames back to Blizzard')

-- a frame handed to another plate and back while our first plate still holds it: letting go of the
-- second plate leaves it hidden under the first (bearae 12-16: Blizzard's bars still under NPC and minion names)
local e, f = T.plate('nameplate5'), T.plate('nameplate6')
local fe = e.UnitFrame
T.claim('nameplate5')
f.UnitFrame = fe
fe:SetParent(f)
T.claim('nameplate6')                          -- f's plate now holds fe
f.UnitFrame = nil
e.UnitFrame = fe
fe:SetParent(e)                                -- and back on e, whose plate never let it go
T.release('nameplate6')
assert(fe:GetAlpha() == 0, 'still hidden under the plate on e')
fe:SetAlpha(1)
assert(fe:GetAlpha() == 0, 'and kept hidden')
NP.Sync()
assert(fe:GetAlpha() == 0)
T.release('nameplate5')
assert(fe:GetAlpha() == 1, 'e lets go: Blizzard\'s again')

-- (12-16, Archy: 58 > 73 FPS) Blizzard's frame is hidden, not only see-through: a hidden frame is not laid out
-- each time Stacking Nameplates moves the plate. Shown again by Blizzard: hidden again. Protected: alpha only.
local g = T.plate('nameplate7')
local fg = g.UnitFrame
T.claim('nameplate7')
assert(not fg:IsShown() and fg:GetAlpha() == 0, 'hidden under our plate')
fg:Show()
assert(not fg:IsShown(), 'Blizzard shows it: hidden again')
fg:SetShown(true)
assert(not fg:IsShown(), 'SetShown too')
T.release('nameplate7')
fg:Show()
assert(fg:IsShown() and fg:GetAlpha() == 1, 'let go: Blizzard shows it as before')
local h = T.plate('nameplate8')
h.UnitFrame.protected = true
T.claim('nameplate8')
assert(h.UnitFrame:IsShown() and h.UnitFrame:GetAlpha() == 0, 'a protected frame keeps the alpha way')
T.release('nameplate8')

-- a glow out of sight keeps no anchors (laid out with every move of the plate); placed when it shows
local k = T.plate('nameplate9')
T.claim('nameplate9')
local pk = T.parts(k)
local glow = pk.targetGlow
glow:Hide()
NP.PlaceGlow(glow, pk.box, 100, 12)
assert(glow.allPoints == nil and #glow.parts[1].points == 0, "hidden: no anchors")
glow:Show()
assert(glow.allPoints == pk.box and #glow.parts[1].points > 0, "shown: placed")
glow:Hide()
assert(glow.allPoints == nil and #glow.parts[5].points == 0, "hidden again: let go")
T.release('nameplate9')

-- (12-16, Prisma) the quest marks' side: picked, or the side the level leaves free
assert(NP.QuestSide({ level = "box", levelSide = "left" }) == "right")
assert(NP.QuestSide({ level = "box", levelSide = "right" }) == "left", "level on the right: the left")
assert(NP.QuestSide({ level = "off", levelSide = "right" }) == "right", "no level shown: the right")
assert(NP.QuestSide({ level = "box", levelSide = "right", questSide = "right" }) == "right", "picked: kept past the level")
assert(NP.QuestSide({ levelSide = "right", questSide = "right" }, nil, true) == "left", "auto: as if not picked")
local q = T.plate('nameplate10')
T.claim('nameplate10')
local pq = T.parts(q)
pq.tdb = setmetatable({ questSide = "left" }, { __index = pq.tdb })
NP.PlaceSides(pq, true, true)
assert(pq.questSide == "left" and pq.quest.points[1][1] == "RIGHT", "picked Left: on the left of the plate")
pq.tdb = setmetatable({ questSide = "right" }, { __index = pq.tdb })
NP.PlaceSides(pq, true, true)
assert(pq.questSide == "right" and pq.quest.points[1][1] == "LEFT")
T.release('nameplate10')

assert(#T.errors == 0, tostring(T.errors[1]))
print('PASS: pooled Blizzard unit frames moving between game plates stay hidden under the plate that holds them')
