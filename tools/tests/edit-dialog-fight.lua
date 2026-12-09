-- Run from the repository root: luajit tools/tests/edit-dialog-fight.lua
-- Edit Mode's FlareUI dialog in a fight: no key stays with it, and its X closes it without HideUIPanel.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:SetDontSavePosition() end
function Widget:SetHideIfUnscrollable() end
function Widget:SetPropagateKeyboardInput(value)
    assert(not ui.combat, "refused in a fight")
    self.propagate = value
end
function Widget:SetOnClickHandler(callback) self.handler = callback end
env.Mixin = function(object, mixin)
    for key, value in pairs(mixin) do object[key] = value end
    return object
end
env.GenerateClosure = function(f, ...)
    local first = ...
    return function(...) return f(first, ...) end
end
env.RESET_TO_DEFAULT = "Reset"
local moved, placed = 0, 0
local internal = { PlaceSaved = function() placed = placed + 1 end, SaveDialogPos = function() end }
function internal.MoveParent() moved = moved + 1 end
local lib = { internal = internal }
ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })
internal.MoveParent = function() moved = moved + 1 end

local dialog = internal:CreateDialog()
assert(dialog.propagate == true, "keys go on from the start, before any was pressed")
dialog:Show()
dialog.selection = {}
dialog:OnKeyDown("LEFT")
assert(moved == 1 and dialog.propagate == false, "a nudge stays with the dialog")
ui:emit("PLAYER_REGEN_DISABLED")
assert(dialog.propagate == true, "a fight starts: the keys are the game's again")
ui.combat = true
dialog:OnKeyDown("LEFT")
assert(moved == 1 and dialog.propagate == true)
ui:emit("PLAYER_REGEN_DISABLED")   -- (late: nothing it may not do)
dialog.Close:RunScript("OnClick")
assert(not dialog:IsShown() and dialog.selection == nil and placed > 0, "the X closes it in a fight")
ui.combat = false
-- Reset Settings asks first (FlareUI has no undo): the frame's name goes to the question, the reset runs on yes
do
    local resets, asked = 0, nil
    lib.SettingType = { Expander = "expander" }
    function lib:GetActiveLayoutName() return "Layout" end
    internal.Batched = function(run) run() end
    function internal:GetFrameSettings() return { { set = function() resets = resets + 1 end, default = 1 } }, 1 end
    lib.ConfirmReset = function(name, reset) asked = { name = name, reset = reset } end
    dialog.selection = { parent = {} }
    dialog.Title:SetText("FlareUI Player Frame")
    dialog:ResetSettings()
    assert(asked and asked.name == "FlareUI Player Frame" and resets == 0, "Reset Settings asks before it resets")
    asked.reset()
    assert(resets == 1, "yes resets every setting")
    lib.ConfirmReset = nil
    dialog:ResetSettings()
    assert(resets == 2, "without a question hook the reset runs at once")
end
print("PASS: the Edit Mode dialog gives its keys back as a fight starts and closes in one")
