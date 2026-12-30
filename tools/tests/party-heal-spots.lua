-- Heal Spots: one icon per corner for the player's own heals, on the party, raid and main tank tiles, off by
-- default. Run: luajit tools/tests/party-heal-spots.lua
local ui, ns, unit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local E = ui.env
E.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
E.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
E.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
dofile("tools/tests/fixtures/aura-containers.lua")(E)
local Widget = getmetatable(E.UIParent)
for _, method in ipairs({ "SetReverse", "SetDrawEdge", "SetDrawBling", "SetHideCountdownNumbers" }) do
    Widget[method] = Widget[method] or function() end
end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
function Widget:SetAuraSlotCandidateFilters(key, candidates) self.auraSlots[key].opts.candidateFilters = candidates end
E.C_Spell = E.C_Spell or {}
E.C_Spell.GetSpellName = function(id) return "Spell " .. id end
E.C_Spell.GetSpellTexture = function(id) return "icon" .. id end

local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
-- the slots switched on, by the spell they look for ("soul": the player's short debuff)
local function live(f)
    local on, n = {}, 0
    for _, slot in pairs(f.HealSpots.container.auraSlots or {}) do
        if slot.enabled then
            local ids = slot.opts.candidateFilters.includeSpellIDs
            on[ids and (ids[139] and "renew" or ids[17] and "shield" or ids[401859] and "mending" or ids[1243] and "fortitude") or "soul"] = slot
            n = n + 1
        end
    end
    return on, n
end
local function buffsLane(f)
    for _, entry in pairs(f.AuraPos) do
        for key, group in pairs(entry.container.groups or {}) do
            if key:find("^buffs") and group.enabled then return group, entry.container end
        end
    end
end

local party = ns.PartyFrames
party:Init()
local holder, f = E.FlareUI_Party, E.FlareUI_Party1
local switch, topLeft = option(holder, "Heal Spots"), option(holder, "Top Left Spot")
assert(switch.get() == false and switch.default == false, "off by default")
assert(not f.HealSpots, "off: nothing is made")
local before = buffsLane(f)
assert(before and not (before.candidates and before.candidates.excludeSpellIDs and before.candidates.excludeSpellIDs[139]))

switch.set("Modern", true)
local on, n = live(f)
assert(n == 4 and on.renew and on.shield and on.mending and on.soul, "a priest's four, with nothing picked")
assert(on.renew.filter == "HELPFUL|PLAYER" and on.renew.opts.candidateFilters.includeSpellIDs[25315], "your own, every rank")
assert(on.soul.filter == "HARMFUL|PLAYER" and on.soul.opts.candidateFilters.maxDuration == 20, "Weakened Soul: no spell IDs")
assert(f.HealSpots.container.unit[1] == "party1" and f.HealSpots.container:IsShown())
assert(f.HealSpots.container.auraPolicy == 0, "plain rules: Blizzard's raid rules would drop some")

-- out of sight the game no longer knows whose buffs they are
unit.party1.far = true
ns.AuraPolicy.UpdateReach(f, "party1")
assert(f.HealSpots.container:GetAlpha() == 0)
unit.party1.far = nil
local reads = f.HealSpots.container.updates or 0
ns.AuraPolicy.UpdateReach(f, "party1")
assert(f.HealSpots.container:GetAlpha() == 1)
assert(f.HealSpots.container.updates == reads + 1, "read again: a heal may have ended out of sight")
ns.AuraPolicy.UpdateReach(f, "party1")
assert(f.HealSpots.container.updates == reads + 1, "once")
-- (eshreff 12-30) the buffs row too: a filtered one goes while the member is out of sight, or every buff comes through
do
    local function onlyMine(on)
        local saved = ns.db.profile.unitframes.party
        saved = saved[saved.style == "raid" and "raid" or "classic"]
        saved.onlyMyBuffs = on
        party:Refresh()
    end
    local function sight(far)
        unit.party1.far = far
        ns.AuraPolicy.UpdateReach(f, "party1")
        return buffsLane(f) ~= nil
    end
    assert(sight(nil) and not sight(true), "Only My Buffs: hidden out of sight")
    party:Refresh()
    assert(buffsLane(f) == nil, "a refresh doesn't bring it back")
    assert(sight(nil), "back in sight, back on")
    sight(true)
    onlyMine(false)
    assert(buffsLane(f) ~= nil, "no filter on: everyone's buffs stay")
    local st = { buffs = "TOP", debuffs = "RIGHT", onlyMyBuffs = false, hideBuffs = "PERMANENT" }
    local function hides(opts)
        for _, l in ipairs(ns.AuraPolicy.TileLanes(st, opts)) do
            if l.hideFar then assert(l.key == "buffs", "only the buffs row") return true end
        end
        return false
    end
    assert(hides({ place = "party" }), "Filter Buffs counts as a filter")
    assert(not hides({ place = "party", editing = true }) and not hides({ place = "boss", hostile = true }))
    onlyMine(true)
    assert(buffsLane(f) == nil and sight(nil))
end
-- a refresh with nothing changed reads nothing again
local updates = f.HealSpots.container.updates
party:Refresh()
assert(f.HealSpots.container.updates == updates)

-- a spell on a spot leaves the buffs row; one from anybody stays where the row shows everyone's
local lane = buffsLane(f)
assert(lane.candidates.excludeSpellIDs[139] and lane.candidates.excludeSpellIDs[17])
local rules = party.SpotRules(f, { healSpots = true, onlyMyBuffs = false, healSpotPRIEST2 = "fortitude" })
assert(rules.soul and rules.ids[1243] and not rules.ids[139], "everyone's buffs: another priest's Renew stays in the row")

-- picks: saved per class, Off first
local values = topLeft.values()
assert(values[1].value == "OFF" and values[2].value == "renew" and values[2].text == "Spell 139")
topLeft.set("Modern", "fortitude")
on, n = live(f)
assert(n == 4 and on.fortitude and not on.renew and on.fortitude.filter == "HELPFUL", "anyone's Fortitude counts")
assert(topLeft.get() == "fortitude")
topLeft.set("Modern", "OFF")
on, n = live(f)
assert(n == 3 and not on.fortitude)
topLeft.set("Modern", "renew")
local made = f.HealSpots.count
topLeft.set("Modern", "shield"); topLeft.set("Modern", "renew")
assert(f.HealSpots.count == made, "the same look uses its slot again")
option(holder, "Spot Size").set("Modern", 20)
assert(f.HealSpots.count > made, "another size: new buttons, styled once")
on, n = live(f)
assert(n == 4, "the old size's slots are off")

-- a row in the same corner starts beside the spot
local T = { INSIDE_TOPLEFT = 22, INSIDE_TOP = 22, INSIDE_TOPRIGHT = 22, INSIDE_LEFT = 0, RIGHT = 0 }
for pos, room in pairs(T) do assert(party.SpotRoom(f, pos) == room, pos) end

-- Edit Mode: samples, no live slots
ui.editing = true
E.LibStub("FlareEditMode").callbacks.enter()
on, n = live(f)
assert(n == 0 and not f.HealSpots.container:IsShown(), "Edit Mode shows samples instead")
assert(f.previewAuras.spot1 and f.previewAuras.spot1:IsShown() and f.previewAuras.spot4:IsShown())
ui.editing = false
E.LibStub("FlareEditMode").callbacks.exit()
on, n = live(f)
assert(n == 4 and not f.previewAuras.spot1:IsShown(), "back to the live ones")

-- an enemy tile has no use for them
assert(party.Spots.Pick({ ctx = { hostile = true } }, { healSpots = true }, 1) == nil)

-- Forever Style's slim bar: two spots, at its ends, no taller than the bar
do
    local ring = ns.UFRing
    local kind, plateOn, style = f.ringKind, false, nil
    ns.UFRing = setmetatable({ Plate = function() return plateOn end, PlateOn = function() return plateOn end }, { __index = ring or function() return function() end end })
    f.ringKind = "party"
    plateOn = true
    f.Health:SetHeight(15)
    local st = { healSpots = true, healSpotSize = 20 }
    assert(party.Spots.Pick(f, st, 1).key == "renew" and party.Spots.Pick(f, st, 2).key == "shield")
    assert(not party.Spots.Pick(f, st, 3) and not party.Spots.Pick(f, st, 4))
    assert(party.Spots.Size(st, f) == 13, "the bar's height, clear of its rims")
    local rules = party.SpotRules(f, st)
    assert(rules.ids[139] and not rules.ids[401859] and not rules.soul, "the spells with no spot stay in the rows")
    local at = {}
    party.Spots.Place(f, { ClearAllPoints = function() end, SetPoint = function(_, ...) at = { ... } end }, 2)
    assert(at[1] == "RIGHT" and at[2] == f.Health and at[3] == "RIGHT" and at[4] == -1)
    local rows = {}
    for _, row in ipairs(party.SpotSettings(function(key) return function() return st[key] end end,
        function() return function() end end, function() return plateOn end, function() return f end)) do rows[row.name] = row end
    assert(not rows["Heal Spots"].hidden and rows["Top Left Spot"].hidden() and not rows["Left Spot"].hidden() and not rows["Right Spot"].hidden())
    rows["Spot Size"].hidden()
    assert(rows["Spot Size"].maxValue == 13 and rows["Spot Size"].get() == 13)
    plateOn = false
    assert(not rows["Top Left Spot"].hidden() and rows["Left Spot"].hidden())
    ns.UFRing, f.ringKind = ring, kind
end

-- another class: its own picks; one with no such spells: nothing to pick
unit.player.class = "DRUID"
assert(topLeft.get() == "rejuvenation", "the priest's picks aren't the druid's")
unit.player.class = "WARRIOR"
assert(topLeft.hidden() == true and party.Spots.Pick(f, { healSpots = true }, 1) == nil)
unit.player.class = "PRIEST"

switch.set("Modern", false)
on, n = live(f)
assert(n == 0 and not f.HealSpots.container:IsShown())
assert(topLeft.hidden() == true, "off: no picks")
lane = buffsLane(f)
assert(not (lane.candidates.excludeSpellIDs and lane.candidates.excludeSpellIDs[139]), "back in the row")

-- the raid's tiles; they follow a new unit
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
unit.raid2 = { name = "Ivo", class = "MAGE", level = 60, health = 90, power = 30, role = "DAMAGER" }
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
local raidSwitch = option(E.FlareUI_Raid, "Heal Spots")
assert(raidSwitch.get() == false and not tile.HealSpots)
raidSwitch.set("Modern", true)
on, n = live(tile)
assert(n == 4 and tile.HealSpots.container.unit[1] == "raid1")
party.Tile.SetUnit(tile, "raid2")
assert(tile.HealSpots.container.unit[1] == "raid2")
print("PASS party heal spots")
