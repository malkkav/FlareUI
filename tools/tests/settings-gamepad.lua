-- Controller navigation in FlareUI windows and dropdown lists.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S = ui.env, ns.Settings
ui.gamepad = true
ns.KeyText = tostring
local ignored = {}
ns.IgnorePadNav = function(w) ignored[w] = true end
ui:load("Settings/PadNav.lua", ns)
local pad = ns.PadNav
local window = E.CreateFrame("Frame", nil, E.UIParent)
local header = E.CreateFrame("Button", nil, window)
header.left, header.top = 0, 600
local scroll = E.CreateFrame("ScrollFrame", nil, window)
scroll:SetHeight(120)
local content = E.CreateFrame("Frame", nil, scroll)
content:SetHeight(400)
scroll:SetScrollChild(content)

local function control(kind, parent, left, top)
    local object = E.CreateFrame(kind, nil, parent)
    object:SetSize(30, 20)
    object.left, object.top = left, top
    return object
end
local initial = control("Button", content, 30, 475)
local skipped = control("Button", content, 0, 485)
skipped.padSkip = true
local disabled = control("Button", content, 1, 495)
disabled:Disable()
local slider = control("Slider", content, 120, 475)
local rowBox = E.CreateFrame("Frame", nil, content)
S:Module{ key = "test", group = "interface" }
local row = S:Row{ key = "test.choice", kind = "choice", path = "test.choice", choices = { "a", { divider = true }, "b" } }
rowBox.row = row
local dropdown = control("DropdownButton", rowBox, 120, 395)
local tab, page, clicks, hovered, removed = 0, 0, 0, 0, 0
initial:SetScript("OnEnter", function() hovered = hovered + 1 end)
initial:SetScript("OnClick", function() clicks = clicks + 1 end)
initial.padX = function() removed = removed + 1 end
slider:SetMinMaxValues(0, 3)
slider.padCycle = function(delta) slider:SetValue(math.max(0, math.min(3, slider:GetValue() + delta))) end
local trackerClosed
ns.PadTracker = { Close = function() trackerClosed = true end }
pad.Attach(window, {
    close = function() window:Hide() end,
    tab = function(delta) tab = tab + delta end,
    page = function(delta) page = page + delta end,
    start = function() return content end,
})
local listener = assert(E.FlareUI_PadNav)
local function press(key) listener:RunScript("OnGamePadButtonDown", key) end
local function up(key) listener:RunScript("OnGamePadButtonUp", key) end
local ring = assert(ui:find(function(w) return w.edges ~= nil end))
local function focused() local _, object = ring:GetPoint(); return object end
ui:flushTimers()
assert(trackerClosed, "the quest tracker gives the pad up")
assert(ignored[window] and ignored[listener] and listener.gamepadEnabled and focused() == initial and hovered == 1,
    "controller focus starts on an enabled content control")
press("PAD1")
assert(clicks == 1 and not listener.propagate)
press("PADBACK")
assert(not listener.propagate, "no button is passed on to the game")
press("PAD3")
assert(removed == 1)
press("PADDRIGHT")
assert(focused() == slider)
up("PADDRIGHT")
press("PAD1")
press("PADDRIGHT")
assert(slider:GetValue() == 1, "a grabbed slider steps horizontally")
ui.time = 100.4
listener:RunScript("OnUpdate", 0.4)
assert(slider:GetValue() == 2, "a held direction repeats")
up("PADDRIGHT")
press("PAD2")
assert(window:IsShown(), "Back releases an adjustment before closing the window")
press("PADDDOWN")
assert(focused() == dropdown and scroll:GetVerticalScroll() > 0, "focus reveals a control deeper in the scroller")
up("PADDDOWN")
press("PAD1")
press("PADDRIGHT")
assert(row:Get() == "a")
up("PADDRIGHT")
press("PADDRIGHT")
assert(row:Get() == "b", "a dropdown skips dividers while stepping")
up("PADDRIGHT")
-- a toggle dropdown (its menu can't open from addon code here): grabbed, left / right move a mark
-- across its choices, A ticks or unticks the marked one and keeps the grab, B lets go
do
    ns.Conditions.Toggle = function(value, token)
        local set = {}
        for t in tostring(value or ""):gmatch("[^,]+") do set[t] = true end
        set[token] = not set[token] or nil
        local out = {}
        for _, t in ipairs({ "x", "y", "z" }) do if set[t] then out[#out + 1] = t end end
        return table.concat(out, ",")
    end
    local toggleBox = E.CreateFrame("Frame", nil, content)
    local toggleRow = S:Row{ key = "test.toggles", kind = "dropdown", path = "test.toggles", toggles = { tokens = { "x", "y", "z" } },
        choices = { "x", "y", { divider = true }, "z" } }
    toggleBox.row = toggleRow
    local toggles = control("DropdownButton", toggleBox, 120, 375)
    press("PAD2")
    press("PADDDOWN")
    up("PADDDOWN")
    assert(focused() == toggles)
    press("PAD1")
    press("PAD1")
    assert(toggleRow:Get() == "x", "A ticks the marked choice")
    press("PADDRIGHT") up("PADDRIGHT")
    press("PADDRIGHT") up("PADDRIGHT")
    press("PAD1")
    assert(toggleRow:Get() == "x,z", "the mark skips dividers and A keeps the grab")
    press("PADDRIGHT") up("PADDRIGHT")
    press("PAD1")
    assert(toggleRow:Get() == "z", "the mark wraps round, and A unticks")
    press("PAD2")
    assert(window:IsShown(), "B lets go first")
    press("PADDUP") up("PADDUP")
    assert(focused() == dropdown)
end
press("PADRSHOULDER")
press("PADLTRIGGER")
ui:flushTimers()
assert(tab == 1 and page == -1)
ui.dialogOpen = true
listener:RunScript("OnUpdate", 0.02)
assert(not listener.gamepadEnabled, "the settings listener is off while a dialog is open")
press("PAD1")
assert(clicks == 1)
ui.dialogOpen = false
listener:RunScript("OnUpdate", 0.02)
assert(listener.gamepadEnabled)
ui.combat = true
ui:emit("PLAYER_REGEN_DISABLED")
assert(not listener.gamepadEnabled and not ring:IsShown())
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(listener.gamepadEnabled and ring:IsShown())
-- the 0.15 s check walks the window again only when the focused control is gone
do
    local walks, getChildren = 0, window.GetChildren
    window.GetChildren = function(self) walks = walks + 1 return getChildren(self) end
    local before = focused()
    listener:RunScript("OnUpdate", 0.2)
    assert(walks == 0 and focused() == before, "a still-focused control is not searched for again")
    before:Hide()
    listener:RunScript("OnUpdate", 0.2)
    assert(walks > 0 and focused() and focused() ~= before, "a focused control that hides hands focus on")
    before:Show()
    window.GetChildren = nil
end

local closings, ticks = 0, 0
local entries = { { divider = true } }
for i = 2, 21 do
    entries[i] = {
        text = "Option " .. i, multi = i == 18, checked = function() return (i == 18 and ticks == 18) or i == 20 end,
        pick = function() ticks = i end,
    }
end
pad.GuardDropdown(dropdown, function() return entries end, function() closings = closings + 1 end)
dropdown.padCatcher:Click()
local list = pad.list
assert(list:IsShown() and list.offset == 5 and list.rows[15].tick:IsShown(),
    "a long menu opens with its selected value in view")
list.rows[13]:Click()
assert(list:IsShown() and ticks == 18 and list.rows[13].tick:IsShown(), "multi-select updates without closing")
list:RunScript("OnMouseWheel", 5)
assert(list.offset == 0 and list.rows[1].line:IsShown() and not list.rows[1].text:IsShown())
list.rows[2]:Click()
assert(not list:IsShown() and ticks == 2 and closings == 1)
dropdown.padCatcher:Click()
list.mouseOver = true
ui:emit("GLOBAL_MOUSE_DOWN")
assert(list:IsShown())
list.mouseOver = nil
ui:emit("GLOBAL_MOUSE_DOWN")
assert(not list:IsShown() and closings == 2, "an outside click closes the list")
dropdown:Disable()
dropdown.padCatcher:Click()
assert(not list:IsShown())
press("PAD2")
assert(not window:IsShown() and not listener.gamepadEnabled, "closing the window releases the controller")

ui:load("Settings/Panel.lua", ns)
ui:load("Settings/Welcome.lua", ns)
ui:emit("PLAYER_LOGIN")
ui:flushTimers()
ui:flushTimers()
assert(E.FlareUI_Welcome:IsShown() and not E.FlareUI_Tour, "Gamepad UI uses the welcome pop-up")
press("PAD2")
assert(not E.FlareUI_Welcome:IsShown() and ns.db.global.welcomeSeen, "Back dismisses and records the welcome")

print("PASS: gamepad focus, repeat, dropdowns, combat and welcome")
-- the options their modules turn off in the Gamepad UI are greyed there, with the red note (Registry.lua GAMEPAD_OFF)
for _, key in ipairs({ "ch.headerButtons", "ch.copyButton", "bl.bagButtons", "bl.bagReverse", "bl.bagCombineEmpty", "bl.bagAutoOpen",
    "bl.skipLoot", "bl.lootWindow", "bl.lootWindowOrder", "bl.lootWindowFreeSlots", "qol.setSellGuard" }) do
    assert(S.GAMEPAD_OFF[key], key .. " does nothing in the Gamepad UI: greyed there")
end
