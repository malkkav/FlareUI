-- Run from the repository root: luajit tools/tests/edit-dialog-pair-twice.lua
-- Edit Mode's switches in two columns: a switch listed twice is never paired with itself
-- ("Cannot anchor to a region dependent on it" in PairCheckboxes) .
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

local anchorOf = {}   -- (each fake row's last anchor: a loop is the game's error)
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
        local r = relative
        while r do
            assert(r ~= self, "Cannot anchor to a region dependent on it")
            r = anchorOf[r]
        end
        anchorOf[self] = relative
        return SetPoint(self, point, relative, ...)
    end
    local Clear = w.ClearAllPoints
    function w:ClearAllPoints()
        anchorOf[self] = nil
        if Clear then return Clear(self) end
    end
    return w
end
local a, b = Switch(1), Switch(2)
internal.PairCheckboxes({ widgets = { a, a } })
assert(not a.flarePaired, "one switch listed twice stays on its own row")
internal.PairCheckboxes({ widgets = { a, b, a } })
assert(a.flarePaired and b.flarePaired and b.ignoreInLayout, "two switches still pair")

-- (12-16) the last layout placed a switch under the one that now pairs onto it (Bar Frame Art turned on): pairing
-- lets go of every row's anchor first, so no loop
local c, d = Switch(1), Switch(2)
d:SetPoint("TOPLEFT", env.UIParent, "TOPLEFT", 0, 0)
c:SetPoint("TOPLEFT", d, "BOTTOMLEFT", 0, 0)   -- (the old layout: c under d)
internal.PairCheckboxes({ widgets = { c, d } })
assert(d.ignoreInLayout and anchorOf[d] == c, "d pairs onto c")

print("PASS: a switch listed twice in an Edit Mode dialog is never paired with itself; old layout anchors never loop")
