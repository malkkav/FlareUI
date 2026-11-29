-- Run from the repository root: luajit tools/tests/edit-dialog-pair-twice.lua
-- Edit Mode's switches in two columns: a switch listed twice is never paired with itself
-- (Tride, 11-28: "Cannot anchor to a region dependent on it" in PairCheckboxes).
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
local internal = { PlaceSaved = function() end, SaveDialogPos = function() end }
local lib = { internal = internal, SettingType = { Checkbox = 2 } }
ui:load("Libs/FlareEditMode/widgets/dialog.lua", { FlareEditMode = lib })

local function Switch(index)
    local w = env.CreateFrame("Frame", nil, env.UIParent)
    w.Label = env.CreateFrame("Frame", nil, w)
    function w.Label:SetMaxLines() end
    function w.Label:SetWordWrap() end
    w.layoutIndex = index
    w.setting = { kind = 2 }
    w:Show()
    local SetPoint = w.SetPoint
    function w:SetPoint(point, relative, ...)
        assert(relative ~= self, "a switch anchored to itself")
        return SetPoint(self, point, relative, ...)
    end
    return w
end
local a, b = Switch(1), Switch(2)
internal.PairCheckboxes({ widgets = { a, a } })
assert(not a.flarePaired, "one switch listed twice stays on its own row")
internal.PairCheckboxes({ widgets = { a, b, a } })
assert(a.flarePaired and b.flarePaired and b.ignoreInLayout, "two switches still pair")
print("PASS: a switch listed twice in an Edit Mode dialog is never paired with itself")
