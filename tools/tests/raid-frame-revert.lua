-- Edit Mode's Revert Changes on the raid frames, whose rows show whichever Raid Size is picked: every size's settings
-- and spots come back, and looking at a size costs nothing. Also: Groups per Line follows the raid's size, All Sizes
-- moved a pixel at a time, and a raid that changes size while Edit Mode is open.
local function World(preset)
    local ui, ns, unit, edit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
    local E = ui.env
    E.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
    E.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
    E.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
    local Widget = getmetatable(E.UIParent)
    function Widget:SetReverse() end
    function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
    function Widget:SetMouseMotionEnabled() end
    function Widget:SetDontSavePosition() end
    function Widget:SetHideIfUnscrollable() end
    function Widget:SetPropagateKeyboardInput() end
    function Widget:SetOnClickHandler(callback) self.handler = callback end
    E.Mixin = function(object, mixin) for k, v in pairs(mixin) do object[k] = v end return object end
    E.GenerateClosure = function(f, ...) local first = ... return function(...) return f(first, ...) end end
    ui:installGroupHeaders()
    ui.inRaid = true
    ui:load("ProfileLayout.lua", ns)
    local db = ns.db.profile.unitframes.raid
    for key, value in pairs(preset or {}) do db[key] = value end
    unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
    E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
    local w = { db = db, players = 8, ui = ui, ns = ns }
    E.GetNumGroupMembers = function() return w.players end
    ui:load("Modules/RaidFrames.lua", ns)
    ns.RaidFrames:Init()
    ui:emit("PLAYER_REGEN_ENABLED")
    local function Settle() while #ui.timers > 0 do ui:flushTimers() end end
    Settle()
    w.holder = E.FlareUI_Raid
    function w.raid(n) w.players = n ui:emit("GROUP_ROSTER_UPDATE") Settle() end
    function w.editing(on) ui.editing = on edit.callbacks[on and "enter" or "exit"]() Settle() end
    function w.row(name) for _, row in ipairs(w.holder.settings) do if row.name == name then return row end end end
    function w.size(value) w.row("Raid Size").set("Modern", value) end
    function w.move(point, x, y) w.holder.moved(w.holder, "Modern", point, x, y) end
    -- the real dialog's Revert over the real rows
    local internal = { PlaceSaved = function() end, SaveDialogPos = function() end, Batched = function(run) run() end }
    local lib = { internal = internal, isEditing = true, frameSelections = {}, pinnable = {}, SettingType = edit.SettingType,
                  revertState = edit.revertState }
    function lib:GetActiveLayoutName() return "Modern" end
    function internal:GetFrameSettings(f) return f.settings, #f.settings end
    ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })
    lib.frameSelections[w.holder] = { parent = w.holder }
    w.state = edit.revertState[w.holder]
    function w.remember() internal.Remember(w.holder) end
    function w.changed() return internal.HasChanges(w.holder) end
    function w.revert() internal.Revert({ [w.holder] = true }) end
    return w
end

-- a size picked only to look: nothing to revert, and nothing lost
do
    local w = World({ sizes = { large = { width = 60, height = 30, spacing = 1, powerHeight = 3 } } })
    w.editing(true) w.remember()
    w.size("large")
    assert(not w.changed(), "picking a Raid Size is no change")
    w.revert()
    local own = w.db.sizes.large
    assert(own.width == 60 and own.height == 30 and own.spacing == 1 and own.powerHeight == 3, "the size keeps its own")
end

-- a change to the picked size comes back, the shared value is left alone; the main tanks keep theirs
do
    local w = World({ width = 90, sizes = { large = { width = 60 } }, mainTanks = { w = 150 } })
    w.editing(true) w.remember()
    w.size("large")
    w.row("Width").set("Modern", 77)
    assert(w.changed() and w.db.sizes.large.width == 77)
    w.db.mainTanks.w = 160
    w.db.layouts.Modern.values["tanks:w"] = 160
    w.revert()
    assert(w.db.sizes.large.width == 60 and w.db.width == 90, "the size's width is back")
    assert(w.db.mainTanks.w == 160 and w.db.layouts.Modern.values["tanks:w"] == 160, "the main tanks' box has its own Revert")
    assert(not w.changed(), "nothing left to revert")
end

-- Health Text put back shows on the tiles at once: they read their picks again
do
    local w = World()
    w.editing(true) w.remember()
    local stamp = w.ns.BarText.stamp
    w.db.barText = { health = { raid = { middle = { value = 1 } } } }
    assert(w.changed())
    w.revert()
    assert(w.ns.BarText.stamp > stamp and not w.changed(), "the tiles' kept picks are out of date")
end

-- All Sizes changed and dragged: the sizes' own values and spots come back too
do
    local w = World({ width = 90, sizes = { large = { width = 60 } },
        layouts = { Modern = { point = "LEFT", x = 10, y = 20, large = { point = "TOP", x = 0, y = -9 } } } })
    w.editing(true) w.remember()
    w.row("Width").set("Modern", 100)
    w.move("LEFT", 90, 20)
    assert(w.db.sizes.large.width == nil and not w.db.layouts.Modern.large, "All Sizes reached every size")
    w.revert()
    local store = w.db.layouts.Modern
    assert(w.db.width == 90 and w.db.sizes.large.width == 60, "both widths back")
    assert(store.x == 10 and store.large.point == "TOP" and store.large.y == -9, "both spots back")
end

-- All Sizes moved with the arrow keys, a pixel a press: the sizes follow
do
    local w = World({ layouts = { Modern = { point = "LEFT", x = 10, y = 20, large = { point = "TOP", x = 0, y = -9 } } } })
    w.editing(true)
    w.move("LEFT", 10, 20)
    assert(w.db.layouts.Modern.large, "saved where it already is: no loss")
    w.move("LEFT", 11, 20)
    assert(not w.db.layouts.Modern.large, "one pixel is a move")
end

-- Groups per Line under 8: the frame grows with the raid, after a fight
do
    local w = World({ groupsPerLine = 4 })
    w.raid(8)
    local small = w.holder:GetWidth()
    w.ui.combat = true
    w.raid(38)
    assert(w.holder:GetWidth() == small, "a fight holds it")
    w.ui.combat = false
    w.ui:emit("PLAYER_REGEN_ENABLED")
    while #w.ui.timers > 0 do w.ui:flushTimers() end
    assert(w.holder:GetWidth() > small and w.holder:GetAttribute("maxGroups") == 8, "two lines, centred")
end

-- the raid grows while Edit Mode is open, then shrinks back after it: its small size again
do
    local w = World({ width = 90, sizes = { medium = { width = 60 } } })
    w.raid(8)
    local small = w.holder:GetAttribute("tileW")
    w.editing(true) w.raid(20) w.editing(false)
    assert(w.holder:GetAttribute("tileW") == 60, "twenty players")
    w.raid(8)
    assert(w.holder:GetAttribute("tileW") == small, "eight again")
end

-- the two switches of the raid's own dialog: Main Tank Frames, and Show Player Frame in a Raid drawn at once
do
    local w = World({ hidePlayerInRaid = false })
    local state, refreshed = w.state, 0
    w.ns.UnitFrames.RefreshPartyHide = function() refreshed = refreshed + 1 end
    local copy = state.save()
    w.db.mainTanks = w.db.mainTanks or {}
    w.db.mainTanks.enabled = true
    assert(not state.same(copy), "Main Tank Frames is a change")
    w.db.hidePlayerInRaid = true
    state.restore(copy)
    assert(w.db.mainTanks.enabled == false and w.db.hidePlayerInRaid == false and refreshed == 1, "both back, the player frame at once")
end

print("PASS: the raid frames' Revert Changes, Groups per Line and size changes")
