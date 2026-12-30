-- Run from the repository root: luajit tools/tests/edit-dialog-buttons.lua
-- The bar under a FlareUI frame's Edit Mode settings: Revert Changes, Reset Settings and Default Position side by
-- side, then a line and the frame's own buttons. Names too long for one row get smaller text, then stack.
local function start(names)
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
    env.GameFontNormal, env.GameFontNormalSmall = { size = 6 }, { size = 4 }
    env.HUD_EDIT_MODE_REVERT_CHANGES = names.revert
    local internal = { PlaceSaved = function() end, SaveDialogPos = function() end }
    local lib = { internal = internal, isEditing = true, frameSelections = {}, resetSettingsText = names.reset,
        resetPositionText = names.position, SettingType = {} }
    function lib:GetActiveLayoutName() return "Layout" end
    function lib:GetFrameDefaultPosition() return nil end
    -- a button whose text width follows its font: 6 per letter, 4 in the small font
    local made = {}
    internal.GetPool = function()
        return { Acquire = function(_, parent)
            local button = env.CreateFrame("Button", nil, parent)
            function button:SetNormalFontObject(font) self.font = font end
            function button:GetFontString()
                local owner = self
                return { GetUnboundedStringWidth = function() return #owner:GetText() * (owner.font or env.GameFontNormal).size end }
            end
            made[#made + 1] = button
            return button
        end }
    end
    function internal:GetFrameSettings() return {}, 0 end
    function internal:GetFrameButtons() return names.frameButtons, names.frameButtons and #names.frameButtons or 0 end
    if names.place then
        internal.CenterOffset = function() return names.place[1], names.place[2] end
        internal.MoveCenterTo = function(_, x, y) names.moved = { x, y } end
    end
    ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })
    local dialog = internal:CreateDialog()
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    frame:SetPoint("CENTER", env.UIParent, "CENTER", 0, 0)
    dialog.selection = { parent = frame }
    dialog.numSettings = 1
    dialog:UpdateButtons()
    return dialog, made, env
end

local setUp
-- short names: one row, in the row frame, the bar's first place; the frame's buttons after a line
do
    local dialog, made, env = start({ revert = "Revert Changes", reset = "Reset Settings", position = "Default Position",
        frameButtons = { { text = "FlareUI Settings", click = function() end,
            onSetup = function(button) setUp = button end } } })
    local bar, row = dialog.Buttons, dialog.Buttons.ResetRow
    assert(setUp == made[4], "(kylie 12-18) the back link handed over for its secure box")
    assert(row:IsShown() and row.layoutIndex == 1, "the three share one row at the top")
    for i = 1, 3 do
        assert(made[i]:GetParent() == row and made[i].ignoreInLayout, "button " .. i .. " sits in the row")
        assert(made[i].font == env.GameFontNormal, "normal text when it fits")
    end
    assert(select(4, made[2]:GetPoint()) > select(4, made[1]:GetPoint()), "side by side, left to right")
    assert(made[3]:GetText() == "Default Position", "the position button reads Default Position")
    assert(bar.Line:IsShown() and bar.Line.layoutIndex == 2, "a line under the row")
    assert(made[4]:GetText() == "FlareUI Settings" and made[4].layoutIndex == 3, "the frame's buttons below the line")
end

-- names a little long: the same row in the smaller font
do
    local _, made, env = start({ revert = "Revert All Your Changes", reset = "Reset Settings", position = "Default Position" })
    assert(made[1].font == env.GameFontNormalSmall, "smaller text to keep one row")
end

-- names far too long: stacked full width; no frame buttons, no line
do
    local dialog, made = start({ revert = string.rep("x", 40), reset = "Reset Settings", position = "Default Position" })
    local bar = dialog.Buttons
    assert(not bar.ResetRow:IsShown() and bar.ResetRow.ignoreInLayout, "the row steps aside")
    for i = 1, 3 do
        assert(made[i]:GetParent() == bar and made[i].layoutIndex == i * 0.1, "button " .. i .. " stacked in order")
    end
    assert(not bar.Line:IsShown() and bar.Line.ignoreInLayout, "no frame buttons: no line")
end

-- X and Y over the buttons: the place in numbers; Enter moves, Escape and nonsense don't
do
    local names = { revert = "a", reset = "b", position = "c", place = { -12.04, 300 } }
    local dialog = start(names)
    local row = dialog.Buttons.PlaceRow
    assert(row.layoutIndex < 0.1, "over the buttons, stacked or not")
    assert(row.X:GetText() == "-12" and row.Y:GetText() == "300", "rounded to a tenth")
    row.X:SetFocus()
    row.X:SetText("45,5")
    dialog:UpdatePlace()
    assert(row.X:GetText() == "45,5", "typing isn't overwritten")
    row.X:RunScript("OnEnterPressed")
    assert(names.moved[1] == 45.5 and names.moved[2] == nil, "a decimal comma works; the other axis stays")
    names.moved = nil
    row.Y:SetFocus()
    row.Y:SetText("abc")
    row.Y:RunScript("OnEnterPressed")
    assert(names.moved == nil and row.Y:GetText() == "300", "not a number: put back")
    row.Y:SetFocus()
    row.Y:SetText("7")
    row.Y:RunScript("OnEscapePressed")
    assert(names.moved == nil and row.Y:GetText() == "300", "Escape changes nothing")
    row.X:SetFocus()
    row.X:SetText("9")
    row.X:RunScript("OnTabPressed")
    assert(names.moved[1] == 9 and row.Y.focus, "Tab moves it and goes on to Y")
end

print("PASS: the Edit Mode dialog's reset buttons share a row above a line and the frame's own buttons")
