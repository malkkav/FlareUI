local T = dofile('tools/tests/fixtures/nameplate-claims.lua')
local E = T.env
E.DoesItDieAdvancedDB = {}

-- Advanced's cached anchor stays with the game plate while FlareUI reuses its own health bar.
local first = T.plate('nameplate1')
local second = T.plate('nameplate2')
T.claim('nameplate1')
local health = assert(T.parts(first)).health
local firstProxy = assert(first.FlareUI_DieHealth, 'Advanced alone can find a health proxy')
assert(firstProxy:IsVisible() and firstProxy:GetParent() == first and firstProxy.allPoints == health)
T.release('nameplate1')

T.claim('nameplate2')
assert(T.parts(second).health == health, 'the real health bar was reused')
local secondProxy = assert(second.FlareUI_DieHealth)
assert(secondProxy:IsVisible() and secondProxy:GetParent() == second and secondProxy.allPoints == health)
assert(first.FlareUI_DieHealth == firstProxy and not firstProxy:IsVisible(), 'released anchor stays hidden on its original plate')
T.release('nameplate2')

-- With Plus also installed, Advanced must only be able to discover the permanent proxy.
E.UsefulPlatesAndTooltips_API = {}
T.claim('nameplate1')
assert(first.FlareUI_DieHealth == firstProxy and firstProxy:IsVisible(), 'the same game plate keeps its proxy')
assert(first.FlareUIHealthBar == nil, 'Advanced must not cache the live pooled bar while Plus is loaded')
T.release('nameplate1')

assert(#T.errors == 0, T.errors[1])
print('PASS: Advanced nameplate proxy discovery, release and reuse with Plus installed')
