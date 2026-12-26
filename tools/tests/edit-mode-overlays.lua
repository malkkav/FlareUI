-- The Edit Mode eye and account controls coordinate Blizzard and FlareUI frames.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local edit = { frameSelections = {}, callbacks = {} }
local ui, ns = setup(function(state) state.editMode = edit end)
local E = ui.env
local function make(name, parent, kind) return E.CreateFrame(kind or "Frame", name, parent or E.UIParent) end
local function callback(event, ...)
    for _, f in ipairs(edit.callbacks[event] or {}) do f(...) end
end
function edit:AddFrame() end
function edit:IsInEditMode() return ui.editing == true end
function edit:RegisterCallback(event, f)
    self.callbacks[event] = self.callbacks[event] or {}
    table.insert(self.callbacks[event], f)
end

local manager = make("EditModeManagerFrame")
manager:Hide()
manager.CloseButton = make(nil, manager, "Button")
local account = make(nil, manager)
manager.AccountSettings = account
local scroll = { BasicOptionsContainer = make(nil, account), AdvancedOptionsContainer = make(nil, account) }
account.SettingsContainer = { ScrollChild = scroll }
local layouts = 0
local function layout() layouts = layouts + 1 end
manager.Layout = layout
scroll.BasicOptionsContainer.Layout = layout
scroll.AdvancedOptionsContainer.Layout = layout
local child = make(nil, scroll.BasicOptionsContainer)
child.Layout = layout

local boxes = {}
for _, key in ipairs({ "StanceBar", "PetActionBar", "VehicleLeaveButton", "GroupFinder", "TimerBars", "SwingTimer" }) do
    local box = make(nil, account)
    box.Button = make(nil, box, "CheckButton")
    box.Label = box:CreateFontString()
    box.isBasicOption = key ~= "PetActionBar"
    box.UpdateDisplay = function(self) self.Button:Disable() end
    boxes[key] = box
end
account.settingsCheckButtons = boxes
function account:LayoutSettings()
    for _, box in pairs(boxes) do box:SetShown(not box.shouldHide and (ui.advanced or box.isBasicOption)) end
end
function manager:AreAdvancedOptionsEnabled() return ui.advanced end
local values, saved = { [1] = false, [2] = false }, {}
function manager:GetAccountSettingValueBool(key) return values[key] end
function account:SetTargetAndFocusShown(shown) values[1] = shown end
function account:SetTimerBarsShown(shown) values[2] = shown end
function manager:SelectSystem(system) if system and system.Selection then system.Selection:SetAlpha(1) end end

E.Enum.EditModeAccountSetting = { ShowTargetAndFocus = 1, ShowTimerBars = 2 }
E.Enum.EditModeSystem = { ActionBar = 4 }
E.C_EditMode = { SetAccountSetting = function(key, value) saved[key] = value end }
E.canaccessvalue = function(value) return value ~= "secret" end
local ownFrame = make("FlareUI_UF_Target")
local ownSelection = make(nil, ownFrame)
edit.frameSelections[ownFrame] = ownSelection
local timerFrame = make("FlareUI_Resource_timer")
local timerSelection = make(nil, timerFrame)
edit.frameSelections[timerFrame] = timerSelection
local blizz = make(nil, manager)
blizz.Selection = make(nil, blizz)
blizz.system = E.Enum.EditModeSystem.ActionBar
manager.registeredSystemFrames = { blizz }
local walk = make(nil, manager)
walk.ShowHighlighted, walk.ShowSelected, walk.MouseOverHighlight = function() end, function() end, {}
local otherSelection = make(nil, manager)
local oldLibStub = E.LibStub
E.LibStub = setmetatable({
    IterateLibraries = function() return pairs({ OtherEditMode = { frameSelections = { unrelated = otherSelection, own = ownSelection } } }) end,
}, { __call = function(_, ...) return oldLibStub(...) end })

local walked = 0
E.EnumerateFrames = function(previous)
    walked = walked + 1
    if not previous then return walk end
end
local tooltip = make("GameTooltipDefaultContainer")
tooltip:SetSize(260, 70)
tooltip:SetFrameLevel(10)
tooltip:Hide()
local gripRefresh = 0
ns.Minimap = { Moves = { UpdateHandles = function() gripRefresh = gripRefresh + 1 end } }
ns.db.profile.actionbars = { enabled = true }
ns.db.profile.visibility = { hideStanceBar = true, hidePetBar = true }
ns.db.profile.minimap = { enabled = true, vehicleExit = true, finderEye = false }
ns.db.profile.chat = { opacity = 0.35 }

ui:load("EditModeOverlays.lua", ns)
-- the dialogs' Reset Settings asks first, through FlareUI's dialog
do
    local ran = false
    edit.ConfirmReset("FlareUI Player Frame", function() ran = true end)
    local asked = ui.dialogs[#ui.dialogs]
    assert(asked.key == "FLAREUI_RESET_FRAME" and asked.message == "FlareUI Player Frame" and not ran)
    ns.Dialogs.FLAREUI_RESET_FRAME.OnAccept(asked.data)
    assert(ran, "yes resets")
    -- the raid frames' reset reaches every Raid Size, and says so
    assert(not ns.Dialogs.FLAREUI_RESET_FRAME.text:find("Raid Size", 1, true))
    E.FlareUI_Raid = E.FlareUI_Raid or E.CreateFrame("Frame")
    local was = E.FlareUI_Raid.editModeName
    E.FlareUI_Raid.editModeName = "FlareUI Raid Frames"
    edit.ConfirmReset("FlareUI Raid Frames", function() end)
    assert(ns.Dialogs.FLAREUI_RESET_FRAME.text:find("every Raid Size", 1, true))
    E.FlareUI_Raid.editModeName = was
end
ui:emit("PLAYER_LOGIN")
ui:flushTimers()
assert(edit.resetSettingsText == "Reset Settings" and saved[1] == 1 and saved[2] == 1)
assert(ns.db.global.editModeSwitchesSet.ShowTargetAndFocus and ns.db.global.editModeSwitchesSet.ShowTimerBars)
assert(not E.FlareUI_EditModeEye, "the overlay controls are created when Edit Mode opens")
ui.editing = true
ui.advanced = true
manager:Show()
callback("enter")
ui:flushTimers()
assert(ownFrame:GetAlpha() == 1 and timerFrame:GetAlpha() == 1, "newly installed frames are visible before the CVar cache refreshes")
assert(not boxes.StanceBar:IsShown() and not boxes.PetActionBar:IsShown() and not boxes.VehicleLeaveButton:IsShown()
    and boxes.GroupFinder:IsShown() and layouts > 0)
boxes.TimerBars:UpdateDisplay()
assert(boxes.TimerBars.Button:IsEnabled() and boxes.TimerBars.Label:GetFontObject() == "GameFontHighlightMedium",
    "the replacement timer vehicle box stays usable after Blizzard updates it")

account:SetTargetAndFocusShown(false, true)
assert(ownFrame:GetAlpha() == 0 and ownSelection.FlareUI_Hidden and not ownSelection:IsShown())
ownSelection:Show()
assert(not ownSelection:IsShown(), "a disabled frame's selection cannot be restored by Blizzard")
account:SetTargetAndFocusShown(true, true)
assert(ownFrame:GetAlpha() == 1 and ownSelection:IsShown())
account:SetTimerBarsShown(false, true)
assert(timerFrame:GetAlpha() == 0)
ui.editing = false
callback("exit")
assert(timerFrame:GetAlpha() == 1, "Edit Mode visibility switches do not hide live frames")

local eye = assert(E.FlareUI_EditModeEye)
local collapse, small = assert(E.FlareUI_EditModeCollapse), assert(E.FlareUI_EditModeBox)
assert(select(2, eye:GetPoint()) == collapse and select(2, collapse:GetPoint()) == manager.CloseButton)
-- the collapse button: a small box stands in for the window, which stays open off the screen
do
    local close = manager.CloseButton
    E.GameTooltip.IsOwned = function(self, owner) return self:GetOwner() == owner end
    local function parked()
        local point, to, corner, x = manager:GetPoint()
        return point == "TOPRIGHT" and to == E.UIParent and corner == "TOPLEFT" and x < 0
    end
    assert(not small:IsShown() and not ns.db.global.editModeCollapsed and not parked(), "open until collapsed")
    manager.right, manager.top = 900, 700
    collapse:RunScript("OnEnter")
    assert(E.GameTooltip:GetText() == "Collapse")
    collapse:Click()
    assert(small:IsShown() and manager:IsShown() and parked() and ns.db.global.editModeCollapsed)
    assert(select(2, close:GetPoint()) == small, "Blizzard's own close button is on the box")
    local point, to, corner, x, y = small:GetPoint()
    assert(point == "TOPRIGHT" and to == E.UIParent and corner == "BOTTOMLEFT" and x == 900 and y == 700,
        "at the window's corner")
    manager:SetPoint("TOP", E.UIParent, "TOP", 0, -100)
    assert(parked(), "put back in the middle by the game: off the screen again")
    -- dragged, then closed and opened: still collapsed, in its spot
    small.right, small.top = 400, 300
    small:RunScript("OnDragStop")
    assert(ns.db.global.editModeBoxSpot.x == 400 and ns.db.global.editModeBoxSpot.y == 300)
    manager:Hide()
    assert(not small:IsShown() and not eye:IsVisible())
    manager:Show()
    assert(small:IsShown() and eye:IsVisible() and parked())
    collapse:Click()
    point, to, corner, x, y = manager:GetPoint()
    assert(not small:IsShown() and point == "TOPRIGHT" and corner == "BOTTOMLEFT" and x == 400 and y == 300,
        "the window opens where the box was")
    assert(select(2, close:GetPoint()) ~= small and not ns.db.global.editModeCollapsed)
    ui:flushTimers()
end
eye:RunScript("OnEnter")
assert(E.GameTooltip:IsShown() and E.GameTooltip:GetText() == "Toggle Edit Mode Overlays")
eye:RunScript("OnLeave")
assert(not E.GameTooltip:IsShown())
local selections = { ownSelection, timerSelection, blizz.Selection, walk, otherSelection }
local shown = {}
for i, selection in ipairs(selections) do shown[i] = selection:IsShown() end
eye:Click()
assert(ns.db.profile.editModeOverlaysHidden and gripRefresh == 1)
for i, selection in ipairs(selections) do
    assert(selection:GetAlpha() == 0 and selection:IsShown() == shown[i], "the eye only changes selection alpha")
end
manager:SelectSystem(blizz)
assert(blizz.Selection:GetAlpha() == 1)
ui:flushTimers()
assert(blizz.Selection:GetAlpha() == 0 and ns.db.global.editModeHintSeen, "selection is hidden again and the hint is dismissed")
eye:Click()
assert(not ns.db.profile.editModeOverlaysHidden and gripRefresh == 2 and walked == 2, "the costly frame walk is cached")

-- the raid and boss frames are built seconds after login: made with Edit Mode open, their boxes follow the eye
do
    local editing = ui.editing
    local function late(name)
        local f = make(name)
        local box = make(nil, f)
        box.ShowHighlighted = function(self) self:Show() end
        box:Hide()
        edit.frameSelections[f] = box
        edit:AddFrame(f)
        return f, box
    end
    ui.editing = false
    local _, before = late("LateBeforeEditMode")
    assert(not before:IsShown() and before:GetAlpha() == 1, "outside Edit Mode: nothing to do")
    ui.editing = true
    local _, seen = late("LateSeen")
    assert(seen:IsShown() and seen:GetAlpha() == 1, "the eye open: shown at once, like the others")
    eye:Click()
    local _, unseen = late("LateUnseen")
    assert(unseen:IsShown() and unseen:GetAlpha() == 0, "the eye shut: there to click, not to see")
    eye:Click()
    assert(unseen:GetAlpha() == 1, "and the eye finds it again")
    ui:flushTimers()
    -- its Frames checkbox unticked
    E.Enum.EditModeAccountSetting.ShowBossFrames = 3
    values[3] = false
    ns.db.global.editModeSwitchesSet.ShowBossFrames = true
    local boss, box = late("FlareUI_Boss")
    ui:flushTimers()
    assert(boss:GetAlpha() == 0 and not box:IsShown(), "Boss Frames unticked: hidden")
    ui.editing = editing
    gripRefresh = 2
end

local sample = assert(ui:find(function(w) return w.allPoints == tooltip and w.backdrop ~= nil end))
assert(not sample:IsShown() and not sample:IsMouseEnabled())
tooltip:Show()
local _, _, _, opacity = sample.backdrop:GetBackdropColor()
assert(sample:IsShown() and opacity == 0.35 and sample:GetFrameLevel() == 9)
-- overlays showing: Blizzard names the box, so our title hides; the eye shut brings it back
assert(not sample.title:IsShown(), "no second title under Blizzard's")
eye:Click()
assert(ns.db.profile.editModeOverlaysHidden and sample.title:IsShown(), "overlays hidden: our title shows")
eye:Click()
assert(not sample.title:IsShown())
tooltip:Hide()
assert(not sample:IsShown())

ns.db.profile.visibility.hideStanceBar = false
ns.db.profile.visibility.hidePetBar = false
ns.db.profile.minimap.vehicleExit = false
ui.advanced = false
account:LayoutSettings()
assert(boxes.StanceBar:IsShown() and boxes.VehicleLeaveButton:IsShown() and not boxes.PetActionBar:IsShown(),
    "restoring boxes respects the game's Advanced Options filter")
ns.db.profile.visibility.hideStanceBar = true
ui.combat = true
ns.ApplyHiddenBarBoxes()
assert(boxes.StanceBar:IsShown(), "combat leaves the protected layout untouched")
ui.combat = false
ns.ApplyHiddenBarBoxes()
assert(not boxes.StanceBar:IsShown())

print("PASS: Edit Mode overlay eye, frame toggles, hidden boxes and tooltip mover")
