-- Raid frames: the Tank Targets re-read runs only while Tank Targets is on, and a tile's settings
-- ask the raid size only when some size keeps values of its own.
local ui, ns, unit = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.raid
db.buffs, db.debuffs, db.dispels = "OFF", "OFF", "OFF"
db.mainTanks.enabled, db.mainTanks.tankTargets = true, "OFF"
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
unit.raid1target = { name = "Sentinel", level = 60, health = 44, power = 0, hostile = true }
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
local members = 7
E.GetNumGroupMembers = function() return members end
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
rf:Init()
assert(rf.initialized)
local tanks = E.FlareUI_RaidTanks
local tank = E.FlareUI_RaidTanksHeader[1]
tank:SetAttribute("unit", "raid1")
tank:Show()
rf:Refresh()

-- Tank Targets Off: no re-read ticking
assert(not tank.TankTarget:IsShown(), "Off: the target frame never shows")
local live = 0
for _, timer in ipairs(ui.timers) do if timer.Cancel and not timer.cancelled then live = live + 1 end end
-- (the only live tickers: the range sweep, and the tank targets' one only while on)
option(tanks, "Tank Targets").set("Modern", "BOTTOM")
local on = 0
local tick
for _, timer in ipairs(ui.timers) do
    if timer.Cancel and not timer.cancelled then
        on = on + 1
        tick = timer
    end
end
assert(on == live + 1, "Below the Frame: the re-read starts")
assert(tank.TankTarget.unitWatched and tank.TankTarget:IsShown())
-- it re-reads a shown target frame
unit.raid1target.health = 12
tick.callback()
assert(tank.TankTarget.Health:GetValue() == 12, "the ticker re-reads the tank's target")
option(tanks, "Tank Targets").set("Modern", "RIGHT")
local again = 0
for _, timer in ipairs(ui.timers) do if timer.Cancel and not timer.cancelled then again = again + 1 end end
assert(again == on, "a new place keeps the one ticker")
option(tanks, "Tank Targets").set("Modern", "OFF")
assert(tick.cancelled and not tank.TankTarget:IsShown(), "Off again: the re-read stops")
option(tanks, "Tank Targets").set("Modern", "BOTTOM")
local back = 0
for _, timer in ipairs(ui.timers) do if timer.Cancel and not timer.cancelled then back = back + 1 end end
assert(back == on, "On again: it starts again")
option(tanks, "Tank Targets").set("Modern", "OFF")

-- per-size settings: the raid size is asked only when some size keeps its own values
do
    local view = rf.SettingsView
    local asked = 0
    local count = E.GetNumGroupMembers
    E.GetNumGroupMembers = function() asked = asked + 1 return count() end
    db.sizes = nil
    db.width = 77
    assert(view.width == 77 and asked == 0, "no size of its own: the shared value, no roster asked")
    db.sizes = {}
    assert(view.width == 77 and asked == 0, "an empty store: the same")
    db.sizes = { small = { width = 66 } }
    assert(view.width == 66 and asked >= 1, "up to 10 has its own width: read for the raid in use")
    members = 30
    assert(view.width == 77, "a 30-player raid: the shared width")
    db.sizes = { small = {} }
    members = 7
    assert(view.width == 77, "a size with nothing of its own left: the shared value")
    db.sizes = nil
    E.GetNumGroupMembers = count
end
-- a tile handed another unit registers its events for it once, with no unregistering first; a tile
-- left with no unit lets go of them
do
    local Tile = ns.PartyFrames.Tile
    local f = E.FlareUI_RaidGroup1[1]
    Tile.SetUnit(f, "raid1")
    local reg, unreg = {}, 0
    local register, unregister = f.RegisterUnitEvent, f.UnregisterEvent
    f.RegisterUnitEvent = function(self, event, token) reg[#reg + 1] = token return register(self, event, token) end
    f.UnregisterEvent = function(self, event) if event ~= "UNIT_IN_RANGE_UPDATE" then unreg = unreg + 1 end return unregister(self, event) end
    Tile.SetUnit(f, "raid2")
    local health = 0
    for _, token in ipairs(reg) do assert(token == "raid2") health = health + 1 end
    -- (11 for every tile, plus the threat one: the raid's Power Height is 0 and raid tiles have no portrait)
    assert(health >= 12 and unreg == 0 and f:IsEventRegistered("UNIT_HEALTH"), "another unit: registered again, once")
    reg = {}
    Tile.SetUnit(f, nil)
    assert(#reg == 0 and unreg >= 12 and not f:IsEventRegistered("UNIT_HEALTH"), "no unit: every event let go")
    f.RegisterUnitEvent, f.UnregisterEvent = nil, nil
end
print("PASS: raid tank target re-read only with Tank Targets on; raid size read only when a size keeps its own values")
