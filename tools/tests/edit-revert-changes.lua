-- Run from the repository root: luajit tools/tests/edit-revert-changes.lua
-- Edit Mode's Revert Changes on FlareUI's frames: a frame is put back as this Edit Mode session found it,
-- and Blizzard's Revert All Changes button does the same for every frame (its click only).
local function start()
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local Widget = getmetatable(env.UIParent)
    function Widget:SetDontSavePosition() end
    function Widget:SetHideIfUnscrollable() end
    function Widget:SetPropagateKeyboardInput() end
    function Widget:SetOnClickHandler(callback) self.handler = callback end
    env.Mixin = function(object, mixin)
        for key, value in pairs(mixin) do object[key] = value end
        return object
    end
    env.GenerateClosure = function(f, ...)
        local first = ...
        return function(...) return f(first, ...) end
    end
    local internal = { PlaceSaved = function() end, SaveDialogPos = function() end }
    local lib = { internal = internal, isEditing = true, frameSelections = {}, pinnable = {},
        SettingType = { Expander = "expander", Divider = "divider", Dropdown = 0, Checkbox = 1, Slider = 2 } }
    function lib:GetActiveLayoutName() return "Layout" end
    internal.Batched = function(run) run() end
    local moves = {}
    internal.UpdatePosition = function(selection, x, y, soon, pin)
        moves[#moves + 1] = { selection = selection, pin = pin }
    end
    -- one frame with a slider, a switch, a multi-pick dropdown and a colour
    local db = { size = 100, on = false, ticks = { a = true }, color = { 1, 0, 0, 1 } }
    local settings = {
        { kind = 2, get = function() return db.size end, set = function(_, v) db.size = v end },
        { kind = 1, get = function() return db.on end, set = function(_, v) db.on = v end },
        { kind = 0, multiple = true,
          get = function() local l = {} for k in pairs(db.ticks) do l[#l + 1] = k end table.sort(l) return l end,
          set = function(_, v) db.ticks[v] = not db.ticks[v] or nil end },
        { kind = 10, get = function() return env.CreateColor(unpack(db.color)) end,
          set = function(_, c) db.color = { c:GetRGBA() } end },
        { kind = "expander", get = function() return true end, set = function() error("an expander is never put back") end },
    }
    function internal:GetFrameSettings() return settings, #settings end
    ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })
    local frame = env.CreateFrame("Frame", "FlareUITestFrame", env.UIParent)
    frame:SetPoint("BOTTOM", env.UIParent, "BOTTOM", 0, 100)
    lib.frameSelections[frame] = { parent = frame }
    return { ui = ui, env = env, lib = lib, internal = internal, db = db, frame = frame, moves = moves }
end

-- settings: changed values go back, unchanged ones aren't touched
do
    local t = start()
    local internal, db = t.internal, t.db
    internal.Remember(t.frame)
    assert(not internal.HasChanges(t.frame), "nothing changed yet")
    db.size, db.on, db.ticks, db.color = 140, true, { b = true }, { 0, 1, 0, 1 }
    assert(internal.HasChanges(t.frame), "a change is seen")
    internal.Remember(t.frame)   -- (a second open keeps the first copy)
    internal.Revert({ [t.frame] = true })
    assert(db.size == 100 and db.on == false, "slider and switch back")
    assert(db.ticks.a and not db.ticks.b, "a multi-pick dropdown is ticked back one tick at a time")
    assert(db.color[1] == 1 and db.color[2] == 0, "the colour is back")
    assert(not internal.HasChanges(t.frame) and #t.moves == 0, "the place didn't change, so it isn't moved")
end

-- a menu whose get is only its box's text (Health Text, Sort By, Paging, Content) hands over a copy of what it stores
do
    local t = start()
    local internal, lib = t.internal, t.lib
    local slots = { left = { percent = true } }
    local rows = { { kind = 0, get = function() return "summary" end, set = function(_, _, reset) if reset then slots = nil end end,
        save = function() return slots and t.env.CopyTable(slots) or nil end, restore = function(copy) slots = copy end } }
    function internal:GetFrameSettings() return rows, #rows end
    internal.Remember(t.frame)
    slots = { left = { percent = true }, right = { value = 1 } }
    assert(internal.HasChanges(t.frame), "a change the box's text doesn't tell is seen")
    internal.Revert({ [t.frame] = true })
    assert(slots.left.percent and slots.right == nil and not internal.HasChanges(t.frame), "the slots are back")
    -- nothing stored (the style's own slots): nothing stored again
    internal.ClearReverts()
    slots = nil
    internal.Remember(t.frame)
    slots = { left = { value = 1 } }
    internal.Revert({ [t.frame] = true })
    assert(slots == nil, "back to the style's own slots")
end

-- a row that picks which settings the others show goes back first, whatever order they come in
for _, names in ipairs({ { "style", "text" }, { "text", "style" } }) do
    local t = start()
    local internal = t.internal
    local style, text = "a", { a = 1, b = 5 }
    local made = {
        style = { kind = 0, revertFirst = true, get = function() return style end, set = function(_, v) style = v end },
        text = { kind = 2, get = function() return text[style] end, set = function(_, v) text[style] = v end },
    }
    local rows = { made[names[1]], made[names[2]] }
    for _ = 1, 20 do rows[#rows + 1] = { kind = 2, get = made.text.get, set = made.text.set } end
    function internal:GetFrameSettings() return rows, #rows end
    internal.Remember(t.frame)
    text.a, style = 2, "b"
    internal.Revert({ [t.frame] = true })
    assert(style == "a" and text.a == 1 and text.b == 5, "the other style keeps its own")
end

-- FlareUI's rows under a Blizzard frame's dialog (chat, minimap, bags): the same, by the box's own key
do
    local t = start()
    local internal, lib, env = t.internal, t.lib, t.env
    env.EditModeSystemSettingsDialog = env.CreateFrame("Frame", nil, env.UIParent)
    local Widget = getmetatable(env.UIParent)
    function Widget:Layout() end
    env.table = setmetatable({ wipe = env.wipe }, { __index = table })
    internal.ReleaseAllPools, internal.PlanSections, internal.MarkSection = function() end, function() end, function() end
    internal.GetPool = function() end
    internal.ResetSettingsText = internal.ResetSettingsText or function() return "Reset Settings" end
    local scale, other = 100, 5
    local chat = { { kind = 2, default = 100, get = function() return scale end, set = function(_, v) scale = v end } }
    local map = { { kind = 2, default = 1, get = function() return other end, set = function(_, v) other = v end } }
    function internal:GetSystemSettings(id) local list = id == 1 and chat or id == 2 and map or {} return list, #list end
    function internal:GetSystemSettingsButtons() return {}, 0 end
    t.ui:load("Libs/FlareEditMode/widgets/extension.lua", { FlareEditMode = lib })
    local box = internal:CreateExtension()
    internal.Batched = function(run) run() box:RefreshWidgets() end
    box.PlaceSoon = function() end
    box:Update(1)
    local revert = box.Settings.RevertButton
    assert(revert:IsShown() and not revert:IsEnabled(), "nothing changed yet")
    scale = 140
    box:RefreshWidgets()
    assert(revert:IsEnabled() and internal.AnyChanges(), "a change lights it")
    box:Update(2)
    assert(not revert:IsEnabled(), "each frame has its own")
    other = 6
    box:Update(1)
    assert(revert:IsEnabled(), "kept while another frame was picked")
    revert.handler()
    assert(scale == 100 and other == 6 and not revert:IsEnabled(), "only this frame's rows go back")
    box:Update(3)
    assert(not revert:IsShown(), "no rows of ours: no button")
end

-- place: back where it was; pinned to the same frame when it was pinned
do
    local t = start()
    local internal, env, frame = t.internal, t.env, t.frame
    frame.left, frame.top = 100, 200
    internal.Remember(frame)
    -- a saved move anchors the frame anew at its nearest edge: same spot, other anchor, no change
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 100, -200)
    assert(not internal.HasChanges(frame), "same spot on screen with a new anchor is no change")
    frame.left = 300
    assert(internal.HasChanges(frame), "a move is a change")
    -- (the game moves the frame with its anchor; the stand-in moves it when the place is saved)
    internal.UpdatePosition = function(selection, x, y, soon, pin)
        t.moves[#t.moves + 1] = { selection = selection, pin = pin }
        frame.left = 100
    end
    internal.Revert({ [frame] = true })
    assert(select(1, frame:GetPoint()) == "BOTTOM" and select(5, frame:GetPoint()) == 100, "back on its old anchor")
    assert(#t.moves == 1 and t.moves[1].pin == nil, "saved through the move callback, not pinned")
    assert(not internal.HasChanges(frame), "after a revert nothing is left to revert")

    local bar = env.CreateFrame("Frame", "FlareUITestBar", env.UIParent)
    t.lib.pinnable[frame], t.lib.pinnable[bar] = true, true
    internal.ClearReverts()
    frame:ClearAllPoints()
    frame:SetPoint("BOTTOM", bar, "TOP", 0, 2)
    internal.Remember(frame)
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", env.UIParent, "CENTER", 0, 0)
    assert(internal.HasChanges(frame), "no longer pinned is a change, even on the same spot")
    internal.Revert({ [frame] = true })
    local pin = t.moves[2].pin
    assert(pin and pin.to == "FlareUITestBar" and pin.point == "BOTTOM" and pin.relativePoint == "TOP", "pinned again")
end

-- a tick dropdown whose None unticks the rest: put back without losing the ticks
do
    local t = start()
    local ticks = { a = true }
    local data = { kind = 0, multiple = true,
        get = function() local l = {} for k in pairs(ticks) do l[#l + 1] = k end if #l == 0 then l[1] = "none" end return l end,
        set = function(_, v) if v == "none" then ticks = {} else ticks[v] = not ticks[v] or nil end end }
    function t.internal:GetFrameSettings() return { data }, 1 end
    t.internal.Remember(t.frame)
    ticks = {}
    t.internal.Revert({ [t.frame] = true })
    assert(ticks.a and not t.internal.HasChanges(t.frame), "None isn't clicked after the ticks come back")
end

-- a new session (or layout) starts from what it finds
do
    local t = start()
    t.internal.Remember(t.frame)
    t.db.size = 50
    t.internal.ClearReverts()
    t.internal.Revert({ [t.frame] = true })
    assert(t.db.size == 50, "nothing to revert to after the copies are cleared")
end

-- Blizzard's Revert All Changes: lit while our frames have changes, and its click puts them back
do
    local t = start()
    local env, internal = t.env, t.internal
    local button = env.CreateFrame("Button", nil, env.UIParent)
    button:Disable()
    local manager = { RevertAllChangesButton = button, HasActiveChanges = function() return false end,
        SetHasActiveChanges = function() end }
    env.EditModeManagerFrame = manager
    internal.HookRevertAll()
    internal.Remember(t.frame)
    t.db.on = true
    internal.UpdateRevertAll()
    assert(button:IsEnabled(), "lit while a FlareUI frame has changes")
    manager.SetHasActiveChanges(manager, false)   -- (Blizzard greys it: lit again)
    assert(button:IsEnabled())
    button:RunScript("OnClick")
    assert(t.db.on == false, "the click puts our frame back")
    assert(not button:IsEnabled(), "nothing left to revert, Blizzard's own frames unchanged: grey")
end

print("PASS: Revert Changes puts a frame back as the Edit Mode session found it, Revert All too")
