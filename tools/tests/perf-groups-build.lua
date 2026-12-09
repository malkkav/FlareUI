-- Raid tiles: settings read from a plain copy that every change drops, a roster pass that draws in
-- full only the tiles whose player changed, and unit events only for what a tile's settings show.
local ui, ns, unit = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.raid
db.buffs, db.debuffs, db.dispels = "OFF", "OFF", "OFF"
db.mainTanks.enabled, db.mainTanks.tankTargets = true, "OFF"
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
unit.raid2 = { name = "Yana", class = "PRIEST", level = 60, health = 80, power = 60, role = "HEALER" }
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
local members = 7
E.GetNumGroupMembers = function() return members end
ui:load("Modules/RaidFrames.lua", ns)
local rf, PF = ns.RaidFrames, ns.PartyFrames
local Tile = PF.Tile
local function option(holder, label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
rf:Init()
assert(rf.initialized)
local holder, tanks = E.FlareUI_Raid, E.FlareUI_RaidTanks
local f = E.FlareUI_RaidGroup1[1]
f:SetAttribute("unit", "raid1")
holder:Show()
f:Show()
rf:Refresh()
assert(f.fuiUnit == "raid1" and f:IsVisible())
ui.time = 200

-- 1. Settings copy ---------------------------------------------------------------------------------
do
    local copy = f.ctx.Settings()
    db.smoothBars = true
    assert(copy.smoothBars == true and rawget(copy, "smoothBars") == true, "a read keeps the value on the copy")
    db.smoothBars = false
    assert(copy.smoothBars == true, "the same frame: the copy (nothing changed it through a setter)")
    rf:Refresh()
    assert(f.ctx.Settings().smoothBars == false, "Refresh drops the copy")
    db.smoothBars = true
    ui.time = 201
    assert(f.ctx.Settings().smoothBars == true, "a new frame drops it too")
    -- a key read as nil isn't asked again, and a value set later shows after a Refresh
    db.rangeCheck = nil
    assert(f.ctx.Settings().rangeCheck == nil and rawget(f.ctx.Settings(), "rangeCheck") == nil)
    option(holder, "Range Check").set("Modern", false)
    assert(f.ctx.Settings().rangeCheck == false and db.rangeCheck == false, "an Edit Mode setter reaches the copy")
    -- a write through the copy is saved, and the copy starts again
    f.ctx.Settings().healthColor = "class"
    assert(db.healthColor == "class" and f.ctx.Settings().healthColor == "class", "a write through the copy is saved")
    -- per raid size: a new size drops the copy, and the Raid Size setter's values follow
    db.sizes = { small = { powerHeight = 3 } }
    rf:Refresh()
    assert(f.ctx.Settings().powerHeight == 3, "up to 10: its own Power Height")
    members = 20
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(f.ctx.Settings().powerHeight == 0, "a 20-player raid (same frame): the shared one")
    members = 7
    ui:emit("GROUP_ROSTER_UPDATE")
    ui:flushTimers()
    db.sizes = nil
    rf:Refresh()
    -- a main tank tile reads its own copy, with its own Power Height first
    local t = E.FlareUI_RaidTanksHeader[1]
    db.mainTanks.powerHeight = 5
    rf:Refresh()
    assert(t.ctx.Settings().powerHeight == 5 and f.ctx.Settings().powerHeight == 0, "main tanks keep their own copy")
    option(tanks, "Power Height").set("Modern", 0)
    assert(t.ctx.Settings().powerHeight == 0, "a main tank setter reaches their copy")
    db.mainTanks.powerHeight = nil
    -- the panel's previews read the view itself
    local preview = rf.PreviewCtx.Settings()
    db.smoothBars = false
    assert(preview.smoothBars == false and rawget(preview, "smoothBars") == nil, "previews: no copy")
    db.smoothBars, db.rangeCheck, db.healthColor = nil, nil, nil
    rf:Refresh()
end

-- 2. Roster pass ------------------------------------------------------------------------------------
do
    local full, small = 0, 0
    local updateAll, updateLeader = Tile.UpdateAll, Tile.UpdateLeader
    Tile.UpdateAll = function(tile) if tile == f then full = full + 1 end return updateAll(tile) end
    Tile.UpdateLeader = function(tile) if tile == f then small = small + 1 end return updateLeader(tile) end
    local function pass(event)
        full, small = 0, 0
        ui.time = ui.time + 1
        rf:OnGlobalEvent(event or "GROUP_ROSTER_UPDATE")
        ui:flushTimers()
    end
    Tile.UpdateAll(f)   -- (drawn for raid1's player)
    pass()
    assert(full == 0 and small == 1, "the same player: leader and role only, no full redraw")
    unit.raid1.leader = true
    pass()
    assert(f.LeaderIcon:IsShown(), "a new leader still shows")
    unit.raid1.leader = nil
    unit.raid1.guid = "Player-Other"
    pass()
    assert(full == 1, "another player behind the unit: drawn in full")
    unit.raid1.guid = "hidden"
    pass()
    assert(full == 1, "a GUID that can't be read: drawn in full")
    unit.raid1.guid = nil
    Tile.UpdateAll(f)
    pass("PLAYER_ENTERING_WORLD")
    assert(full == 1, "after a loading screen: every tile in full")
    pass()
    assert(full == 0, "and the next roster change is small again")
    -- a tile handed a unit during the burst was drawn then, and is not drawn again
    full, small = 0, 0
    ui.time = ui.time + 1
    rf:OnGlobalEvent("GROUP_ROSTER_UPDATE")
    f:SetAttribute("unit", "raid2")
    assert(f.paintedGUID == "GUID-raid2" and f.Name:GetText() == "Yana", "a new unit: drawn at once")
    ui:flushTimers()
    assert(full == 0 and small == 0, "... and not again by the pass")
    f:SetAttribute("unit", "raid1")
    Tile.UpdateAll, Tile.UpdateLeader = updateAll, updateLeader
end

-- 3. Events by settings -----------------------------------------------------------------------------
do
    local function has(group, frame)
        frame = frame or f
        for _, event in ipairs(PF.EVENT_GROUPS[group]) do
            if not frame:IsEventRegistered(event) then return false end
        end
        return true
    end
    assert(db.powerHeight == 0 and not has("power"), "Power Height 0: no power events")
    assert(has("threat") and not has("portrait"), "Threat Glow on: threat events; a raid tile has no portrait")
    assert(f:IsEventRegistered("UNIT_HEALTH") and f:IsEventRegistered("UNIT_NAME_UPDATE"), "the rest always")
    option(holder, "Power Height").set("Modern", 4)
    assert(has("power"), "a Power Height: power events")
    -- what it shows still updates: a power tick moves the bar
    unit.raid1.power = 44
    f:RunScript("OnEvent", "UNIT_POWER_UPDATE", "raid1")
    assert(f.Power:GetValue() == 44, "the power bar follows the event")
    -- (Threat Glow sits in a combined dropdown: its setter saves, then refreshes)
    db.threatGlow = false
    rf:Refresh()
    assert(not has("threat"), "Threat Glow off: no threat events")
    db.threatGlow = true
    rf:Refresh()
    assert(has("threat"), "back on: threat events again")
    -- changed in a fight: the events follow at once, the layout after the fight
    ui.combat = true
    option(holder, "Power Height").set("Modern", 0)
    assert(not has("power"), "in a fight: the power events go at once")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(not has("power"))
    -- a new unit takes the same set; no unit: none
    f:SetAttribute("unit", "raid2")
    assert(has("threat") and not has("power") and f.fuiEvents.threat == "raid2", "a new unit: its settings' set")
    f:SetAttribute("unit", nil)
    assert(not has("threat") and not f:IsEventRegistered("UNIT_HEALTH"), "no unit: none")
    f:SetAttribute("unit", "raid1")
    assert(has("threat"))
    -- per raid size: a size with its own Power Height brings its power events with it
    db.sizes = { small = { powerHeight = 6 } }
    rf:Refresh()
    assert(has("power"), "up to 10 with a Power Height: power events")
    members = 20
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(not has("power"), "a 20-player raid with the shared 0: none")
    members = 7
    db.sizes = nil
    rf:Refresh()
end

print("PASS: raid tile settings copy, roster pass by player, and unit events by settings")
