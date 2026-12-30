-- Run from the repository root: luajit tools/tests/edit-mode-snap.lua
-- FlareEditMode's snapping (own bars didn't snap to Blizzard's red lines or to each other,
-- and bars snapped together didn't move as one): Blizzard's rules for our frames, its red lines while dragging, and
-- pins that tie a dropped frame to the frame it snapped against.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:GetRect() return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end
function Widget:CreateLine()
    local line = env.CreateFrame("Frame", nil, self)
    function line:SetColorTexture(...) self.color = { ... } end
    function line:SetThickness(v) self.thickness = v end
    function line:SetStartPoint(...) self.start = { ... } end
    function line:SetEndPoint(...) self.finish = { ... } end
    return line
end
env.EventRegistry = { RegisterFrameEventAndCallback = function() end, RegisterCallback = function() end }
local snapOn = true
env.EditModeManagerFrame = env.CreateFrame("Frame")
function env.EditModeManagerFrame:IsSnapEnabled() return snapOn end
env.EditModeManagerFrame.SelectSystem = function() end
env.EditModeManagerFrame.ShowNewLayoutDialog = function() end
env.Enum = { EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 } }
env.CopyTable = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
env.EditModeSystemSettingsDialog = env.CreateFrame("Frame")
env.EditModeMagnetismManager = { magneticFrames = {}, magneticGridLines = { vertical = {}, horizontal = { 300 } } }
env.UIParent.left, env.UIParent.top, env.UIParent.width, env.UIParent.height = 0, 1080, 1920, 1080

local lib = {}
ui:load("Libs/FlareEditMode/FlareEditMode.lua", { FlareEditMode = lib })
local I = lib.internal

-- a frame shown in Edit Mode (as AddFrame registers it)
local function Bar(name, left, bottom, width, height)
    local f = env.CreateFrame("Frame", name, env.UIParent)
    f.left, f.top, f.width, f.height = left, bottom + height, width, height
    f:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", left, bottom)
    f:Show()
    local selection = env.CreateFrame("Frame", nil, f)
    selection:Show()
    lib.frameSelections[f] = selection
    return f
end
local bar1 = Bar("Bar1", 700, 20, 500, 50)
local bar2 = Bar("Bar2", 703, 74, 500, 50)      -- 4 px above bar 1, 3 px off its left edge

-- 1. against another FlareUI frame: flush on top of it, lined up with its left edge
local X, Y = I.SnapPlan(bar2)
assert(Y.kind == "butt" and Y.frame == bar1 and Y.edge == "TOP" and Y.shift == -4 and Y.at == 70, "on bar 1's top")
assert(X.kind == "align" and X.frame == bar1 and X.edge == "LEFT" and X.shift == -3 and X.at == 700, "its left edge")

-- 2. Blizzard's red lines across the screen through both
I.ShowSnapLines(X, Y)
local root
for _, child in ipairs(env.UIParent.children) do if child.lines then root = child end end
local vertical, horizontal = root.lines[1], root.lines[2]
assert(vertical:IsShown() and vertical.start[3] == 700 and vertical.color[1] == 1 and vertical.color[2] == 0, "red, at x 700")
assert(horizontal:IsShown() and horizontal.start[4] == 70, "at y 70")
I.ShowSnapLines()
assert(not vertical:IsShown() and not horizontal:IsShown(), "gone on drop")

-- 3. the pin: only between pinnable frames, keeping the snapped spot; above or below always at the centres
-- (a stacked bar pinned at its left corner grew to the right when its padding changed)
assert(I.PinOf(bar2, X, Y) == nil, "not pinnable: no pin")
lib:SetFramePinnable(bar1, true)
lib:SetFramePinnable(bar2, true)
bar2.left, bar2.top = 700, 120          -- (where the drop put it)
local pin = I.PinOf(bar2, X, Y)
assert(pin and pin.to == "Bar1" and pin.point == "BOTTOM" and pin.relativePoint == "TOP" and pin.x == 0 and pin.y == 0,
    "left edges lined up: still the centres")
-- off centre with nothing lined up: the facing sides' middles, with the offset between them
bar2.left = 760
local X2, Y2 = I.SnapPlan(bar2)
assert(Y2.kind == "butt" and X2.kind ~= "align")
pin = I.PinOf(bar2, X2, Y2)
assert(pin.point == "BOTTOM" and pin.relativePoint == "TOP" and pin.x == 60 and pin.y == 0)

-- 4. side by side: left of bar 1, lined up with its top
local side = Bar("Side", 150, 22, 545, 50)   -- right edge 695: 5 px short of bar 1
lib:SetFramePinnable(side, true)
local XS, YS = I.SnapPlan(side)
assert(XS.kind == "butt" and XS.frame == bar1 and XS.edge == "LEFT" and XS.shift == 5)
assert(YS.kind == "align" and YS.edge == "TOP" and YS.shift == -2, "(same height: the top edge first)")
side.left, side.top = 155, 70
pin = I.PinOf(side, XS, YS)
assert(pin.point == "TOPRIGHT" and pin.relativePoint == "TOPLEFT" and pin.x == 0 and pin.y == 0)

-- 5. a frame pinned to the one being dragged moves with it: never a target (Blizzard's rule)
bar2:ClearAllPoints()
bar2:SetPoint("BOTTOMLEFT", bar1, "TOPLEFT", 0, 0)
assert(I.AnchoredTo(bar2, bar1) and not I.AnchoredTo(bar1, bar2))
bar1.top = 126   -- (dragged up against bar 2's bottom, 4 px under it... but bar 2 rides along)
local XB, YB = I.SnapPlan(bar1)
assert(not (YB.frame == bar2), "never snaps to a frame pinned to it")
assert(I.PinOf(bar1, XB, YB) == nil)
bar1.top = 70

-- 6. the screen and the grid, as before; Blizzard's frames too; nothing with Snap off
bar2:ClearAllPoints()
local lone = Bar("Lone", 4, 296, 100, 50)
lib.frameSelections[bar1], lib.frameSelections[bar2], lib.frameSelections[side] = nil, nil, nil
local XL, YL = I.SnapPlan(lone)
assert(XL.kind == "grid" and XL.shift == -4 and YL.kind == "grid" and YL.shift == 4, "screen edge, grid line")
local blizz = env.CreateFrame("Frame", "Blizz", env.UIParent)
blizz.left, blizz.top, blizz.width, blizz.height = 107, 346, 100, 50
blizz:Show()
env.EditModeMagnetismManager.magneticFrames[blizz] = true
XL = I.SnapPlan(lone)
assert(XL.kind == "butt" and XL.frame == blizz and XL.shift == 3, "Blizzard's frame, as before")
assert(I.PinOf(lone, XL, YL) == nil, "never pinned to Blizzard's frames")
snapOn = false
assert(I.SnapPlan(lone) == nil, "Snap to Elements off: nothing")
-- the X and Y boxes: the frame's middle from the screen's, in screen units at any scale
do
    local f = Bar("Typed", 910, 490, 100, 100)
    local x, y = I.CenterOffset(f)
    assert(x == 0 and y == 0, "centred reads 0, 0")
    local movedX, movedY
    local oldDialog, oldTrigger = I.dialog, I.TriggerCallback
    I.TriggerCallback = function(_, _, _, px, py) movedX, movedY = px, py end
    I.dialog = { Update = function() end }
    local selection = lib.frameSelections[f]
    selection.parent = f
    I.MoveCenterTo(selection, 0, 0)
    local bx, by = movedX, movedY
    I.MoveCenterTo(selection, 120.5, nil)
    assert(movedX and movedX - bx == 120.5 and movedY == by, "X alone, Y stays")
    movedX = nil
    ui.combat = true
    local oldCombat = env.InCombatLockdown
    env.InCombatLockdown = function() return true end
    I.MoveCenterTo(selection, 50, 50)
    assert(movedX == nil, "nothing in a fight")
    env.InCombatLockdown, ui.combat = oldCombat, false
    I.dialog, I.TriggerCallback = oldDialog, oldTrigger
end
-- every file of the library asks for the same version: one bumped alone made the widget files stand down
-- (they load only for a version no newer than theirs), so no Edit Mode dialog was built and every module's setup failed
local function Minor(path)
    local f = assert(io.open(path, "r"))
    local text = f:read("*a")
    f:close()
    return tonumber(text:match("local MINOR = (%d+)") or text:match("local MINOR, prevMinor = (%d+)"))
end
-- (kylie 12-18) Edit Mode already opened by a secure click: the frame is selected, Edit Mode never shown again
do
    local f = env.CreateFrame("Frame", "Picked", env.UIParent)
    local selection = env.CreateFrame("Frame", nil, f)
    selection:Show()
    lib.frameSelections[f] = selection
    local shows = 0
    env.ShowUIPanel = function() shows = shows + 1 end
    env.EditModeManagerFrame.CanEnterEditMode = function() return false end
    env.EditModeManagerFrame:Show()
    lib.isEditing = false
    assert(lib:SelectFrame(f) and shows == 0, "open already: no second show, whatever CanEnterEditMode says")
    env.EditModeManagerFrame:Hide()
    assert(not lib:SelectFrame(f) and shows == 0)
    env.EditModeManagerFrame.CanEnterEditMode = nil
end
local main = Minor("Libs/FlareEditMode/FlareEditMode.lua")
for _, file in ipairs({ "widgets/button.lua", "widgets/checkbox.lua", "widgets/colorpicker.lua", "widgets/dialog.lua",
        "widgets/divider.lua", "widgets/dropdown.lua", "widgets/expander.lua", "widgets/extension.lua",
        "widgets/slider.lua", "pools.lua" }) do
    local path = "Libs/FlareEditMode/" .. file
    local f = io.open(path, "r")
    if f then
        f:close()
        local minor = Minor(path)
        assert(minor == nil or minor == main, path .. " asks for version " .. tostring(minor) .. ", the library is " .. main)
    end
end
print("PASS: Edit Mode snapping: FlareUI's frames snap to each other with Blizzard's red lines and pin together")
