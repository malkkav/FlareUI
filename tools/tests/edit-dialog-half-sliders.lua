-- Run from the repository root: luajit tools/tests/edit-dialog-half-sliders.lua
-- Edit Mode sliders in two columns: two half sliders that follow one another share a
-- row (label over the bar); an odd one out, a hidden partner or a full slider between keeps full rows.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
env.Mixin = function(object, mixin)
    for key, value in pairs(mixin) do object[key] = value end
    return object
end
env.GenerateClosure = function(f, ...)
    local first = ...
    return function(...) return f(first, ...) end
end
env.CreateMinimalSliderFormatter = function() return function() end end
env.MinimalSliderWithSteppersMixin = { Label = { Right = 1 } }
env.DefaultTooltipMixin = { OnLeave = function() end }
local color = { GetRGB = function() return 1, 1, 1 end }
env.WHITE_FONT_COLOR, env.DISABLED_FONT_COLOR = color, color
local pools = {}
local internal = { PlaceSaved = function() end, SaveDialogPos = function() end, LabelWidth = function() return 120 end }
function internal:CreatePool(kind, create, release) pools[kind] = { create = create, release = release } end
local lib = { internal = internal, SettingType = { Slider = 1, Checkbox = 2 } }
function lib:GetActiveLayoutName() return "Modern" end
ui:load("Libs/FlareEditMode/widgets/slider.lua", { FlareEditMode = lib })
ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })

-- the pool's own slider, its template's parts made here (EditModeSettingSliderTemplate)
local CreateFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local f = CreateFrame(kind, name, parent, template)
    if template == "EditModeSettingSliderTemplate" then
        f.Label = f:CreateFontString()
        f.Slider = CreateFrame("Frame", nil, f)
        f.Slider.MinText, f.Slider.MaxText = f:CreateFontString(), f:CreateFontString()
        f.Slider.RightText = f:CreateFontString()
        f.Slider.Slider = CreateFrame("Slider", nil, f.Slider)
        function f.Slider:Init() end
        function f:OnLoad() end
    end
    return f
end
local function Slider(index, half, name)
    local w = pools[1].create()
    w:Setup({ name = name or ("S" .. index), kind = 1, half = half, minValue = 1, maxValue = 10, default = 1, get = function() return 1 end })
    w.layoutIndex = index
    w:Show()
    return w
end
local a, b, c = Slider(1, true, "Buff Size"), Slider(2, true, "Debuff Size"), Slider(3, true, "Max Buffs")
internal.PairCheckboxes({ widgets = { a, b, c } })
assert(a.flareHalf and b.flareHalf and b.ignoreInLayout, "the first two share a row")
assert(a:GetWidth() == internal.SLIDER_HALF.width and a:GetHeight() == internal.SLIDER_HALF.height, "half wide, two lines tall")
local _, relative, _, x = b:GetPoint(1)
assert(relative == a and x == internal.SLIDER_HALF.width + 8, "the second beside the first")
assert(not c.flareHalf and not c.ignoreInLayout and c:GetWidth() == 363, "the odd one out keeps its full row")
-- a partner hidden: back to full rows
b:Hide()
internal.PairCheckboxes({ widgets = { a, b, c } })
assert(a.flareHalf and c.flareHalf and not b.flareHalf, "the next half slider pairs instead")
c:Hide()
internal.PairCheckboxes({ widgets = { a, b, c } })
assert(not a.flareHalf and a:GetWidth() == 363 and not a.ignoreInLayout, "alone: a full row again")
-- a full slider between two half ones ends the run
local d, e, f = Slider(4, true), Slider(5, false), Slider(6, true)
internal.PairCheckboxes({ widgets = { d, e, f } })
assert(not d.flareHalf and not e.flareHalf and not f.flareHalf)
-- the order turned round: the old second must not keep its anchor on the old first, which now
-- anchors to it (an anchor loop: "Cannot anchor to a region dependent on it")
do
    local p, q = Slider(7, true), Slider(8, true)
    internal.PairCheckboxes({ widgets = { p, q } })
    assert(select(2, q:GetPoint(1)) == p)
    p.layoutIndex, q.layoutIndex = 8, 7
    internal.PairCheckboxes({ widgets = { p, q } })
    assert(select(2, p:GetPoint(1)) == q and q:GetPoint(1) == nil, "the old anchor let go")
end
-- released to the pool and set up again: a full row
d.flareHalf = nil
internal.PairCheckboxes({ widgets = { a, d } })
assert(a.flareHalf and d.flareHalf)
pools[1].release(nil, d)
assert(not d.flareHalf and d:GetWidth() == 363, "a pooled slider starts full")
print("PASS: Edit Mode sliders marked half pair in two columns; odd ones keep full rows")
