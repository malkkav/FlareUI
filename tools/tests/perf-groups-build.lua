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
        -- (the pass runs a few tiles a frame: every queued frame)
        while #ui.timers > 0 do ui:flushTimers() end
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
    -- a tile handed a unit during the burst is drawn once, by the queue (the header hands out most of 40
    -- units in one script: drawn a few a frame), not again by the pass
    full, small = 0, 0
    ui.time = ui.time + 1
    rf:OnGlobalEvent("GROUP_ROSTER_UPDATE")
    f:SetAttribute("unit", "raid2")
    assert(f.fuiUnit == "raid2" and full == 0, "a new unit: taken at once, drawn in the next frames")
    while #ui.timers > 0 do ui:flushTimers() end
    assert(f.paintedGUID == "GUID-raid2" and f.Name:GetText() == "Yana", "a new unit: drawn")
    assert(full == 1 and small == 0, "... once, and not again by the pass")
    f:SetAttribute("unit", "raid1")
    Tile.UpdateAll, Tile.UpdateLeader = updateAll, updateLeader
end

-- 2b. Spread over frames: a new raid size and a loading screen's pass draw RF.TILES_PER_FRAME tiles a frame
-- (40 tiles in one script ran too long after a battleground: BearAE 12-14)
do
    local live = {}
    for g = 1, 8 do
        for i = 1, 5 do
            local t = E["FlareUI_RaidGroup" .. g] and E["FlareUI_RaidGroup" .. g][i]
            if t then live[#live + 1] = t end
        end
    end
    for i, t in ipairs(live) do
        unit["raid" .. i] = unit["raid" .. i] or { name = "Member" .. i, class = "MAGE", level = 60, health = 50, power = 50 }
        t:SetAttribute("unit", "raid" .. i)
        t:GetParent():Show()
        t:Show()
    end
    rf:Refresh()
    while #ui.timers > 0 do ui:flushTimers() end
    local drawn, layouts = 0, 0
    local updateAll, layout = Tile.UpdateAll, Tile.Layout
    Tile.UpdateAll = function(tile) drawn = drawn + 1 return updateAll(tile) end
    Tile.Layout = function(tile) layouts = layouts + 1 return layout(tile) end
    db.sizes = { small = { powerHeight = 3 } }
    members = 20
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(#live > rf.TILES_PER_FRAME, "enough tiles to spread")
    assert(drawn == 0 and layouts == 0, "a new raid size: nothing laid out in the event itself")
    local frames = 0
    while #ui.timers > 0 do
        drawn, layouts = 0, 0
        ui:flushTimers()
        frames = frames + 1
        assert(layouts <= rf.TILES_PER_FRAME, "at most TILES_PER_FRAME tiles laid out a frame")
    end
    assert(frames > 1 and not next(rf.jobs), "spread over several frames, then done")
    assert(live[#live].ctx.Settings().powerHeight == 0, "the last tile has the new size's settings")
    -- a full Refresh does everything at once and drops the queue
    members = 7
    ui:emit("GROUP_ROSTER_UPDATE")
    rf:Refresh()
    assert(#rf.jobOrder == 0 and not next(rf.jobs), "a full Refresh: nothing left queued")
    while #ui.timers > 0 do ui:flushTimers() end
    Tile.UpdateAll, Tile.Layout = updateAll, layout
    members, db.sizes = 7, nil
    ui:emit("GROUP_ROSTER_UPDATE")
    while #ui.timers > 0 do ui:flushTimers() end
    for i = 3, #live do live[i]:SetAttribute("unit", nil) end
    rf:Refresh()
end

-- 2c. The other paths that touched every tile in one script: the layout a fight held back, Edit Mode's
-- exit, the unit frames' held-back cascade, and the header handing out units (12-14 research, G1)
do
    local live = {}
    for g = 1, 8 do
        for i = 1, 5 do
            local t = E["FlareUI_RaidGroup" .. g] and E["FlareUI_RaidGroup" .. g][i]
            if t then live[#live + 1] = t end
        end
    end
    local drawn, layouts = 0, 0
    local updateAll, layout = Tile.UpdateAll, Tile.Layout
    Tile.UpdateAll = function(tile) drawn = drawn + 1 return updateAll(tile) end
    Tile.Layout = function(tile) layouts = layouts + 1 return layout(tile) end
    local function spread(what)
        assert(layouts == 0 and drawn == 0, what .. ": nothing laid out or drawn in the event itself")
        local frames = 0
        while #ui.timers > 0 do
            drawn, layouts = 0, 0
            ui:flushTimers()
            frames = frames + 1
            assert(layouts <= rf.TILES_PER_FRAME and drawn <= rf.TILES_PER_FRAME, what .. ": at most TILES_PER_FRAME a frame")
        end
        assert(frames > 1 and not next(rf.jobs), what .. ": spread over several frames, then done")
        drawn, layouts = 0, 0
    end
    -- the header hands out 40 units (a battleground's reshuffle): drawn a few a frame
    for i, t in ipairs(live) do
        unit["raid" .. i] = unit["raid" .. i] or { name = "Member" .. i, class = "MAGE", level = 60, health = 50, power = 50 }
        t:GetParent():Show()
        t:Show()
    end
    drawn, layouts = 0, 0
    for i, t in ipairs(live) do t:SetAttribute("unit", "raid" .. i) end
    assert(live[#live].fuiUnit == "raid" .. #live, "the unit is taken at once")
    spread("the header's unit hand-out")
    -- a layout held back by a fight: spread when it ends
    ui.combat = true
    rf:Refresh()
    assert(layouts == 0, "no layout in a fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    spread("the end of a fight")
    -- Edit Mode's exit
    local lem = E.LibStub("FlareEditMode")
    assert(type(lem.callbacks.exit) == "function", "the raid frames listen for Edit Mode's exit")
    lem.callbacks.exit()
    spread("Edit Mode's exit")
    -- the unit frames' cascade after a fight
    rf.sliceNext = true
    rf:Refresh()
    spread("the unit frames' held-back layout")
    -- a settings change still lays out everything at once
    rf:Refresh()
    assert(layouts > rf.TILES_PER_FRAME and not next(rf.jobs), "a plain Refresh: everything at once")
    Tile.UpdateAll, Tile.Layout = updateAll, layout
    for i = 3, #live do live[i]:SetAttribute("unit", nil) end
    while #ui.timers > 0 do ui:flushTimers() end
    rf:Refresh()
end

-- 2d. A layout with no border change rebuilds no backdrop (shared tables: Blizzard skips the same one)
do
    local parts = { f, f.Border, f.TargetHighlight.Border, f.TargetHighlight.Border2 }
    Tile.Layout(f)
    local before = {}
    for i, frame in ipairs(parts) do before[i] = frame.backdropBuilds or 0 end
    Tile.Layout(f)
    for i, frame in ipairs(parts) do
        assert((frame.backdropBuilds or 0) == before[i], "the same look: backdrop " .. i .. " not rebuilt")
    end
    assert(f.TargetHighlight.Border.backdropInfo == f.Border.backdropInfo, "the highlight shares the border's table")
    -- a new border look does rebuild
    local saved, builds = db.border, f.Border.backdropBuilds or 0
    db.border = (saved == "FlareUI Thin") and "Blizzard" or "FlareUI Thin"
    rf:Refresh()
    while #ui.timers > 0 do ui:flushTimers() end
    Tile.Layout(f)
    assert((f.Border.backdropBuilds or 0) > builds, "a new border look: rebuilt")
    db.border = saved
    rf:Refresh()
    while #ui.timers > 0 do ui:flushTimers() end
end

-- 2e. The unit frames' pass a frame after login leaves the raid frames alone: they lay themselves out a
-- frame after their own start (a /reload ran the raid refresh twice in a row)
do
    local UF = ns.UnitFrames
    local started = UF.initialized
    UF.initialized = true   -- (this fixture builds no unit frames of its own: the cascade is what counts)
    local calls, refresh = 0, rf.Refresh
    rf.Refresh = function(...) calls = calls + 1 return refresh(...) end
    UF:Refresh(true)
    assert(calls == 0, "the login pass: no raid refresh")
    UF:Refresh()
    assert(calls == 1, "a settings change: the raid frames too")
    rf.Refresh = refresh
    UF.initialized = started
    while #ui.timers > 0 do ui:flushTimers() end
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
