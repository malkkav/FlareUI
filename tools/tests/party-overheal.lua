-- Show Overheal: the wasted part of the incoming heals over the health, off by default, on the party's, the
-- raid's and the main tanks' tiles, and its texture picker. Run: luajit tools/tests/party-overheal.lua
local ui, ns, unit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local E = ui.env
E.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
E.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
E.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
local party = ns.PartyFrames
party:Init()
assert(party.initialized)
local holder, f = E.FlareUI_Party, E.FlareUI_Party1
assert(not f.Overheal, "off: no overheal bar is made")
local show, texture = option(holder, "Show Overheal"), option(holder, "Overheal Texture")
assert(show.get() == false and show.default == false, "off by default")
assert(texture.get() == "FlareUI Striped" and texture.default == "FlareUI Striped", "striped by default")

unit.party1.health, unit.party1.heal, unit.party1.absorb = 80, 45, 30
show.set("Modern", true)
local over = f.Overheal
assert(over and over:IsShown())
assert(over.Bar:GetValue() == 45, "the whole heal: the clip leaves only the wasted part")
assert(select(2, over.Bar:GetMinMaxValues()) == 100)
assert(over.Bar.reverseFill == true, "drawn back from the bar's end")
do -- as high as the bar, in the incoming heals' colour; the shield starts where it ends
    local fill, healed, shield = f.Health:GetStatusBarTexture(), over.Bar:GetStatusBarTexture(), f.OverAbsorb.Bar
    local function at(region, i, point, to, toPoint)
        local a, b, c = region:GetPoint(i)
        return a == point and b == to and c == toPoint
    end
    assert(at(over.Bar, 1, "TOPLEFT", fill, "TOPLEFT") and at(over.Bar, 2, "BOTTOMLEFT", fill, "BOTTOMLEFT"), "full height")
    assert(at(shield, 1, "TOPRIGHT", healed, "TOPLEFT") and at(shield, 2, "BOTTOMRIGHT", healed, "BOTTOMLEFT"), "shield after it")
    assert(at(over.Line, 1, "TOPLEFT", healed, "TOPLEFT"), "a line at its end")
    local r, g, b, a = over.Bar:GetStatusBarColor()
    local r2, g2, b2 = f.HealBar:GetStatusBarColor()
    assert(r == r2 and g == g2 and b == b2 and a < 1, "the heal's colour, see-through")
end
assert(f.OverAbsorb.Bar:GetValue() == 30, "the shield keeps its own bar")

do -- the texture's row shows with the switch on
    local on = false
    local function get(key) return function() if key == "showOverheal" then return on end end end
    local _, row = party.OverhealSettings(get, function() end)
    assert(row.hidden() == true and row.get() == "FlareUI Striped")
    on = true
    assert(row.hidden() == false)
end

-- a hidden (secret) heal goes straight to the bar
unit.party1.heal = "hidden"
party.UpdateOverheal(f, 100)
assert(over.Bar:GetValue() == "hidden")
E.UnitGetIncomingHeals = function() error("no such unit") end
party.UpdateOverheal(f, 100)
assert(over.Bar:GetValue() == 0, "no number: nothing is drawn")
E.UnitGetIncomingHeals = function(token) return unit[token] and unit[token].heal or 0 end
party.UpdateOverheal(f, 1, 0.4)
assert(over.Bar:GetValue() == 0.4 and select(2, over.Bar:GetMinMaxValues()) == 1, "an Edit Mode sample")

texture.set("Modern", "FlareUI Flat")
assert(texture.get() == "FlareUI Flat")
show.set("Modern", false)
assert(not over:IsShown(), "off hides it")
do
    local point, to = f.OverAbsorb.Bar:GetPoint(1)
    assert(point == "TOPLEFT" and to == f.Health:GetStatusBarTexture(), "off: the shield is back at the health's end")
end
unit.party1.heal = 45

-- the raid's and the main tanks' tiles follow the raid's switch
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK", heal = 40 }
ns.db.profile.unitframes.raid.mainTanks.enabled = true
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
E.GetNumGroupMembers = function() return 5 end
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
rf:Init()
local tile = E.FlareUI_RaidGroup1[1]
tile:SetAttribute("unit", "raid1")
E.FlareUI_Raid:Show()
tile:Show()
rf:Refresh()
local raidShow = option(E.FlareUI_Raid, "Show Overheal")
assert(raidShow.get() == false and not tile.Overheal)
raidShow.set("Modern", true)
assert(tile.Overheal and tile.Overheal:IsShown() and tile.Overheal.Bar:GetValue() == 40)
assert(option(E.FlareUI_Raid, "Overheal Texture").get() == "FlareUI Striped")
print("PASS party overheal")
