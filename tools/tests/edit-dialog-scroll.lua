-- Run from the repository root: luajit tools/tests/edit-dialog-scroll.lua
-- Edit Mode's FlareUI dialog: a row that grows after the list was measured (a paired switch's label wrapping to two
-- lines a frame later) gets the list measured again, so no scroll bar shows for a list that fits (Malkkav 12-07:
-- switching from another frame back to an action bar or a gryphon showed one).
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:SetDontSavePosition() end
function Widget:SetHideIfUnscrollable() end
function Widget:SetPropagateKeyboardInput() end
function Widget:SetOnClickHandler() end
env.Mixin = function(object, mixin)
    for key, value in pairs(mixin) do object[key] = value end
    return object
end
env.GenerateClosure = function(f, ...)
    local first = ...
    return function(...) return f(first, ...) end
end
env.RESET_TO_DEFAULT = "Reset"
local internal = { PlaceSaved = function() end, SaveDialogPos = function() end }
ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = { internal = internal } })

local dialog = internal:CreateDialog()
local laidOut = 0
function dialog:Layout() laidOut = laidOut + 1 end
local listHeight = 200
dialog.Settings.widgets = { env.CreateFrame("Frame", nil, dialog.Settings) }
function dialog.Settings:Layout() self:SetSize(330, listHeight) end
-- the template's own scroll bar: it shows itself whenever the list is taller than the scroll frame
local bar = env.CreateFrame("Slider", nil, dialog.Scroll)
dialog.Scroll.ScrollBar = bar
-- (the template's script, set at its load; FlareUI's hook runs after it, as in the client)
dialog.Scroll.scripts.OnScrollRangeChanged = function(_, _, range) if range > 0 then bar:Show() end end

dialog:Show()
dialog:UpdateScroll(true)
assert(dialog.Scroll:GetHeight() == 200 and not bar:IsShown(), "a list that fits: no scroll bar")
-- a frame later a label wraps: the template sees 14 px to scroll and shows its bar
listHeight = 214
dialog.Scroll:RunScript("OnScrollRangeChanged", 0, 14)
assert(dialog.Scroll:GetHeight() == 214 and not bar:IsShown() and laidOut == 1, "measured again: still fits, bar gone")
-- a list really too long keeps its bar
listHeight = 2000
dialog.Scroll:RunScript("OnScrollRangeChanged", 0, 1786)
assert(bar:IsShown() and dialog.Scroll:GetHeight() == internal.DialogMaxHeight(), "a long list scrolls")
-- hidden: nothing measured
dialog:Hide()
local before = laidOut
dialog.Scroll:RunScript("OnScrollRangeChanged", 0, 5)
assert(laidOut == before)
print("PASS: the Edit Mode dialog measures its list again when a row grows, so a list that fits shows no scroll bar")
