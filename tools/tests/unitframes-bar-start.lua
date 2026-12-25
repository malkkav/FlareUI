-- Run from the repository root: luajit tools/tests/unitframes-bar-start.lua
-- FlareUI Style only: on every frame with the portrait ring, a bar's values start where the ring ends, not behind it.
-- The bar keeps its place; 0 is empty and anything above fills it up to there. The other styles take the plain value.
local function near(a, b, what)
    assert(math.abs(a - b) < 0.01, ("%s: %s, wanted %s"):format(what, tostring(a), tostring(b)))
end
-- the client's curves: linear between the points; "hidden" (a secret) goes in and out unread
local function curves(env)
    env.C_CurveUtil = { CreateCurve = function()
        local c = { points = {} }
        function c:SetType() end
        function c:AddPoint(x, y) self.points[#self.points + 1] = { x, y } end
        return c
    end }
end
local function evaluate(curve, x)
    if type(x) ~= "number" then return x end
    for i = 2, #curve.points do
        local a, b = curve.points[i - 1], curve.points[i]
        if x <= b[1] then return a[2] + (b[2] - a[2]) * (x - a[1]) / (b[1] - a[1]) end
    end
    return curve.points[#curve.points][2]
end

-- 1. THE UNIT FRAMES
do
    local units = {}
    for _, unit in ipairs({ "player", "target" }) do
        units[unit] = { enabled = true, width = 200, height = 60, powerHeight = 15, showLevel = true, mirror = unit == "target" or nil }
    end
    local db = { styleStart = true, frameFontsSeeded = true, castTimeSeeded = true, units = units,
        layouts = { Main = {} }, party = { size = {}, auras = {}, enabled = false }, boss = { enabled = true } }
    local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
    local env = ui.env
    curves(env)
    local UF, Ring = ns.UnitFrames, ns.UFRing
    ns.EditPreviewing = function() return false end
    local health, power = 0.5, 0.5
    env.UnitHealth, env.UnitHealthMax = function() return health * 400 end, function() return 400 end
    env.UnitHealthPercent = function(_, _, curve) return evaluate(curve, health) end
    env.UnitPower, env.UnitPowerMax = function() return power * 100 end, function() return 100 end
    env.UnitPowerPercent = function(_, _, _, curve) return evaluate(curve, power) end
    ns.SetBarValue = function(bar, value) bar:SetValue(value) end
    local function sample(unit, style)
        local f = UF.CreateSample(env.UIParent, unit)
        assert(UF.DrawSample(f, style))
        return f
    end

    for _, style in ipairs({ "addon", "forever" }) do
        Ring.SetStyle(style)
        local f = sample("player", style)
        assert(not f.Health.fuiCurve and not f.Health.fuiStart and not f.Power.fuiCurve, style .. ": the plain value")
        UF.FillHealth(f.Health, "player")
        assert(f.Health:GetValue() == 200 and select(2, f.Health:GetMinMaxValues()) == 400, style)
        UF.FillPower(f.Power, "player", 1)
        assert(f.Power:GetValue() == 50 and select(2, f.Power:GetMinMaxValues()) == 100, style)
    end

    Ring.SetStyle("flareui")
    -- the ring is 80 across on a 60 high frame, its centre 22.46 outside: 13.54 past the bars' edge at its deepest
    local deepest = 40 - math.sqrt(1600 - 900)
    local f = sample("player", "flareui")
    local bar = f.Health
    assert(math.abs(bar.fuiStart - deepest) < 0.2, "the health's values start at the ring's deepest point")
    assert(f.Power.fuiStart > 0 and f.Power.fuiStart < bar.fuiStart, "the ring reaches less deep into the power bar's row")
    local first = { bar:GetPoint(1) }
    assert(first[1] == "TOPLEFT" and first[4] == 4, "the bar itself stays in its place, under the ring")
    -- the length filled, in pixels of the 192 long bar
    local function filled() return select(2, UF.FillHealth(bar, "player")) or bar:GetValue() * 192 end
    health = 0
    assert(filled() == 0, "empty at 0")
    health = 0.01
    assert(filled() > deepest, "1% shows past the ring")
    health = 0.5
    assert(math.abs(filled() - bar.fuiStart - (192 - bar.fuiStart) / 2) < 0.2, "half of what shows")
    health = 1
    near(filled(), 192, "full")
    health = "hidden"
    UF.FillHealth(bar, "player")
    assert(bar:GetValue() == "hidden", "a secret health is only passed on")
    health = 0.5
    power = 0.1
    UF.FillPower(f.Power, "player", 1)
    assert(f.Power:GetValue() * 192 > f.Power.fuiStart + 15, "10 rage shows")
    env.UnitPowerMax = function() return 0 end
    UF.FillPower(f.Power, "target", 1)
    assert(f.Power:GetValue() == 0, "a unit with no power: empty")
    UF.FillSample(bar, 0)
    assert(bar:GetValue() == 0)
    UF.FillSample(bar, 1)
    near(bar:GetValue(), 1, "a full sample")

    -- the Damage Trail on the same scale; the overlays as long as the scale, not the bar
    f.DamageTrail = UF.CreateDamageTrail(bar)
    UF.SetDamageTrail(f.DamageTrail, "player", false, true)
    UF.FillHealth(bar, "player")
    assert(f.DamageTrail:GetValue() == bar:GetValue() and select(2, f.DamageTrail:GetMinMaxValues()) == 1)
    local over = UF.CreateOverAbsorb(bar)
    UF.PlaceOverAbsorb(over, bar, 100, false, "Tex")
    assert(select(4, over.Bar:GetPoint(1)) == bar.fuiStart, "a shield over the health counts from the same line")
    UF.PlaceOverAbsorb(over, bar, 100, true, "Tex")
    assert(select(4, over.Bar:GetPoint(1)) == -bar.fuiStart, "and from the right on a mirrored bar")

    -- the target: the ring on the right, the bars fill from there
    assert(sample("target", "flareui").Health.fuiStart > 13)
    units.target.mirror = false
    assert(not sample("target", "flareui").Health.fuiCurve, "filled towards the ring: as before")
    units.player.portraitScale = 50
    assert(not sample("player", "flareui").Health.fuiCurve, "a small portrait leaves the start in sight: as before")
end

-- 2. PARTY AND BOSS TILES
for _, style in ipairs({ "flareui", "forever", "addon" }) do
    local ui, ns, unit = dofile("tools/tests/fixtures/party-world.lua")
    local E = ui.env
    curves(E)
    E.UnitHealthPercent = function(token, _, curve)
        local v = unit[token].health
        return curve and curve.points and evaluate(curve, v / 100) or v
    end
    E.UnitPowerPercent = function(token, _, _, curve)
        local v = unit[token].power
        return curve and curve.points and evaluate(curve, v / 100) or v
    end
    ui:installGroupHeaders()
    E.UnitSelectionColor = function() return 1, 0, 0 end
    ui:load("ProfileLayout.lua", ns)
    local profile = ns.db.profile.unitframes
    profile.foreverStyle, profile.plateStyle = style ~= "addon", style == "forever"
    profile.boss.enabled = true
    unit.boss1 = { name = "Dreadseer", level = -1, health = 80, power = 35, hostile = true }
    E.CreateFrame("Frame", "BossTargetFrameContainer", E.UIParent)
    ui:load("Modules/BossFrames.lua", ns)
    ns.PartyFrames:Init()
    ns.BossFrames:Init()
    for _ = 1, 20 do ui:flushTimers() end
    for name, f in pairs({ party1 = E.FlareUI_Party1, boss1 = E.FlareUI_Boss1 }) do
        local health, power = f.Health, f.Power
        if style ~= "flareui" then
            assert(not health.fuiCurve and health:GetValue() == 80 and select(2, health:GetMinMaxValues()) == 100, name .. " " .. style)
            assert(not power.fuiCurve and power:GetValue() == unit[name].power, name .. " " .. style)
        else
            near(health:GetValue(), health.fuiShare + (1 - health.fuiShare) * (0.8 - 0.001) / 0.999, name .. ": the health")
            near(power:GetValue(), power.fuiShare + (1 - power.fuiShare) * (unit[name].power / 100 - 0.001) / 0.999, name .. ": the power")
            assert(select(2, health:GetMinMaxValues()) == 1 and select(2, power:GetMinMaxValues()) == 1)
            near(f.HealBar:GetWidth(), f:GetWidth() - 8 - health.fuiStart, name .. ": heals on the same scale")
        end
    end
end

print("PASS: FlareUI Style's values start at the ring on every ring frame; the other styles take the plain value")
