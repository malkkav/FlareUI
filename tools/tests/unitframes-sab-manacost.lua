-- The mana cost preview (the darker block at the end of the mana bar while a cast will spend mana) steps
-- aside on a bar Smooth Animated Bars owns, and comes back when the bar is ours again
-- (NATEwiththeweather 12-08: a dark mana-blue block over SAB's liquid)
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true, foreverStyle = true,
    units = { player = { enabled = true, width = 190, height = 60, powerHeight = 15 } },
    layouts = { Main = { player = { point = "CENTER", x = 0, y = 0 } } },
    party = { size = {}, auras = {}, enabled = false }, boss = { enabled = true },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
local UF, S = ns.UnitFrames, ns.SAB
env.Enum = env.Enum or {}
env.Enum.PowerType = env.Enum.PowerType or { Mana = 0 }
local MANA = env.Enum.PowerType.Mana

local bar = env.CreateFrame("StatusBar", nil, env.UIParent)
bar:SetSize(180, 15)
bar:SetMinMaxValues(0, 1000)
bar:SetValue(800)
bar:SetStatusBarTexture("Bars/Plain")
local cost = UF.CreateManaCost(bar, function() return 120 end, function() return 0.2, 0.4, 1 end)
local clip = cost:GetParent()
assert(bar.fuiManaCost == cost, "the bar knows its preview")

cost:Refresh(MANA)
assert(clip:IsShown(), "our bar: the preview shows")

-- Smooth Animated Bars takes the bar: the preview goes, now and on later refreshes
S.owned[bar] = true
UF.BarLookOwnerChanged(bar)
assert(not clip:IsShown(), "SAB's bar: no preview")
cost:Refresh(MANA)
assert(not clip:IsShown(), "and none on the next cast")

-- given back: the preview comes back at once
S.owned[bar] = nil
UF.BarLookOwnerChanged(bar)
assert(clip:IsShown(), "ours again: the preview is back")
print("PASS: mana cost preview steps aside for Smooth Animated Bars")
