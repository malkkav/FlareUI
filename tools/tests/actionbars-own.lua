-- FlareUI's own action bars (Modules/ActionBarsOwn.lua): built from LibActionButton (a double here), copied
-- from Blizzard's bars once per Edit Mode layout, laid out on Blizzard's grid, paged and shown by state drivers,
-- and the gryphons drawn from the game's own art.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end

local db = { enabled = true }
local layouts = {}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db } },
    ACTION_BAR_PREFIXES = {},
}
function ns.LayoutHome(store, name) store[name] = store[name] or {}; return store[name] end
local hidden = {}
function ns.HideFrameSecurely(frame) hidden[#hidden + 1] = frame; frame:Hide() end
local refreshes, updated = 0, {}
local clauses = ""
ns.ActionBars = {
    Refresh = function() refreshes = refreshes + 1 end,
    OwnButtonUpdated = function(button) updated[#updated + 1] = button end,
    ClassPagingClauses = function() return clauses end,
}
local visibility = { refreshed = 0, added = 0 }
ns.Visibility = {
    Refresh = function() visibility.refreshed = visibility.refreshed + 1 end,
    AddEditModeSettings = function() visibility.added = visibility.added + 1 end,
}

-- LibActionButton double: what ActionBarsOwn calls on it
local LAB = { callbacks = {} }
function LAB:CreateButton(id, name, header, config)
    local button = env.CreateFrame("CheckButton", name, header, "ActionButtonTemplate, SecureActionButtonTemplate")
    button.id, button.config, button.states, button.configUpdates = id, config, {}, 0
    function button:SetState(state, kind, action) self.states[state] = { kind, action } end
    function button:SetStateFromHandlerInsecure(state, kind, action) self.states[state] = { kind, action } end
    function button:UpdateConfig(c) self.config = c; self.configUpdates = self.configUpdates + 1 end
    function button:SetButtonState(state) self.buttonState = state end
    return button
end
function LAB.RegisterCallback(owner, event, fn) LAB.callbacks[event] = { owner, fn } end

-- FlareEditMode double
local active = "Modern"
local LEM = { SettingType = { Dropdown = "dropdown", Slider = "slider", Checkbox = "checkbox" }, frames = {}, settings = {}, cbs = {} }
function LEM:GetActiveLayoutName() return active end
function LEM:AddFrame(frame, onMoved, default, name) self.frames[#self.frames + 1] = { frame = frame, moved = onMoved, default = default, name = name } end
function LEM:AddFrameSettings(frame, rows) self.settings[frame] = rows end
function LEM:RegisterCallback(event, fn) self.cbs[event] = fn end
function env.LibStub(name)
    if name == "LibActionButton-1.0" then return LAB end
    if name == "FlareEditMode" then return LEM end
    error("unexpected library " .. name)
end

local Widget = getmetatable(env.UIParent)
function Widget:GetRect()
    local r = self.rect
    if not r then return nil end
    return r[1], r[2], r[3], r[4]
end
function Widget:SetTexCoord(...) self.texCoord = { ... } end
function Widget:SetBlendMode(mode) self.blend = mode end
function Widget:SetFrameRef(key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
function env.RegisterStateDriver(frame, key, value)
    frame.drivers = frame.drivers or {}
    frame.drivers[key] = value
end
function env.Mixin(target, mixin) for k, v in pairs(mixin) do target[k] = v end; return target end
env.Enum = { EditModeActionBarSetting = { AlwaysShowButtons = 1, HideBarScrolling = 2 }, EditModeMainActionBarEndCapSetting = { Hidden = 9 } }
local faction = "Alliance"
env.UnitFactionGroup = function() return faction end
local loaded = {}
env.C_AddOns.IsAddOnLoaded = function(name) return loaded[name] == true end
env.ActionButtonDown, env.ActionButtonUp = noop, noop
env.MultiActionButtonDown, env.MultiActionButtonUp = noop, noop
env.MultiActionBar_Update = noop
local quickMode = false
env.KeybindFrames_InQuickKeybindMode = function() return quickMode end
local quickEntered = 0
env.QuickKeybindButtonTemplateMixin = {
    QuickKeybindButtonSetTooltip = noop,
    QuickKeybindButtonOnEnter = function() quickEntered = quickEntered + 1 end,
    QuickKeybindButtonOnLeave = noop,
}
env.ActionButtonUtil = { SetAllQuickKeybindButtonHighlights = noop }

-- Blizzard's bars as Edit Mode left them
local BLIZZ = {
    { "MainActionBar", "ActionButton", "ACTIONBUTTON" },
    { "MultiBarBottomLeft", "MultiBarBottomLeftButton", "MULTIACTIONBAR1BUTTON" },
    { "MultiBarBottomRight", "MultiBarBottomRightButton", "MULTIACTIONBAR2BUTTON" },
    { "MultiBarRight", "MultiBarRightButton", "MULTIACTIONBAR3BUTTON" },
    { "MultiBarLeft", "MultiBarLeftButton", "MULTIACTIONBAR4BUTTON" },
    { "MultiBar5", "MultiBar5Button", "MULTIACTIONBAR5BUTTON" },
    { "MultiBar6", "MultiBar6Button", "MULTIACTIONBAR6BUTTON" },
    { "MultiBar7", "MultiBar7Button", "MULTIACTIONBAR7BUTTON" },
}
for n, b in ipairs(BLIZZ) do
    local bar = env.CreateFrame("Frame", b[1], env.UIParent)
    bar.isHorizontal, bar.numRows, bar.numButtonsShowable, bar.buttonPadding = true, 1, 12, 2
    bar.visibility, bar.isShownExternal = "Always", true
    bar.rect = { 600, 20 + (n - 1) * 50, 562, 49 }
    bar:SetPoint("BOTTOM", env.UIParent, "BOTTOM", 0, 0)
    bar.settings = { [1] = true, [2] = false }
    function bar:GetSettingValueBool(setting) return self.settings[setting] end
    function bar:GetSystemName() return "Action Bar " .. n end
    bar.actionButtons = {}
    for i = 1, 12 do
        local button = env.CreateFrame("CheckButton", b[2] .. i, bar)
        button.commandName = b[3] .. i
        button.container = env.CreateFrame("Frame", nil, bar)
        bar.actionButtons[i] = button
    end
end
local main, right, bar8 = env.MainActionBar, env.MultiBarRight, env.MultiBar7
right:SetAttribute("actionpage", 3)
right.isHorizontal, right.numButtonsShowable, right.buttonPadding, right.visibility = false, 8, 4, "InCombat"
right.actionButtons[1].container:SetScale(1.2)
right:ClearAllPoints()
right:SetPoint("RIGHT", env.UIParent, "RIGHT", 0, 0)
right.rect = { 1860, 300, 54, 466 }
bar8.isShownExternal = false
main.settings[2] = true   -- Hide Bar Scrolling on
main.EndCaps = env.CreateFrame("Frame", nil, main)
for _, side in ipairs({ "Left", "Right" }) do
    local cap = env.CreateFrame("Frame", nil, main.EndCaps)
    cap.Texture = cap:CreateTexture()
    cap.Texture.rect = { side == "Left" and 510 or 1130, 10, 120, 70 }
    function cap:GetSettingValueBool() return side == "Right" end
    main.EndCaps[side .. "EndCap"] = cap
end
main.ActionBarPageNumber = env.CreateFrame("Frame", nil, main)
main.ActionBarPageNumber.UpButton = env.CreateFrame("Button", nil, main.ActionBarPageNumber)

ui:load("Modules/ActionBarsOwn.lua", ns)
local OB = ns.OwnBars

-- 1. When: never with the switch off, another bar addon or the Gamepad UI
db.ownBars = false
assert(not OB.Wanted(), "/fui ownbars off")
db.ownBars = nil
loaded.Bartender4 = true
assert(not OB.Wanted() and OB.OtherAddon() == "Bartender4")
loaded.Bartender4 = nil
env.InputUtil = { IsGamepadUIEnabled = function() return true end }
assert(not OB.Wanted(), "the Gamepad UI keeps Blizzard's bars")
env.InputUtil = nil
assert(OB.Wanted() and not OB.Active() and OB.Buttons("bar1") == nil)

-- 2. Grid maths (Blizzard's UpdateGridLayout): 12 in 1 row, 8 in 3 rows (stride 3), columns
do
    local w, h, stride = OB.GridSize({ icons = 12, rows = 1, padding = 2 })
    assert(w == 12 * 45 + 11 * 2 and h == 45 and stride == 12)
    w, h, stride = OB.GridSize({ icons = 8, rows = 3, padding = 4 })
    assert(stride == 3 and w == 3 * 45 + 2 * 4 and h == 3 * 45 + 2 * 4, w .. "x" .. h)
    w, h = OB.GridSize({ icons = 8, rows = 1, padding = 0, horizontal = false })
    assert(w == 45 and h == 8 * 45 + 7 * 2, "padding never under Blizzard's 2")
    local point, x, y = OB.SlotOffset({}, 5, 4, 2)
    assert(point == "BOTTOMLEFT" and x == 0 and y == 47, "the next row goes up")
    point, x, y = OB.SlotOffset({ horizontal = false }, 3, 12, 2)
    assert(point == "TOPLEFT" and x == 0 and y == -94, "columns go down")
    assert(select(1, OB.PointOffset("TOPRIGHT", 1800, 1000, 100, 50)) == -20 and select(2, OB.PointOffset("TOPRIGHT", 1800, 1000, 100, 50)) == -30)
    local cx, cy = OB.PointOffset("CENTER", 910, 515, 100, 50)
    assert(cx == 0 and cy == 0)
end

-- 3. Build waits for a fight to end, then makes 8 bars and 2 gryphons, all hidden until a layout is known
ui.combat = true
assert(OB.Build() == false and not OB.built)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(OB.Active(), "built after the fight")
for n = 1, 8 do
    local holder = OB.Holder("bar" .. n)
    assert(holder and not holder:IsShown() and #holder.actionButtons == 12)
    assert(ns.ACTION_BAR_PREFIXES[n] == "FlareUI_ActionBar" .. n .. "Button")
end
assert(not OB.Cap("capLeft"):IsShown() and OB.Cap("capRight").Texture:GetTexture() == OB.CAP_ART)
assert(#LEM.frames == 10 and LEM.frames[1].name == "Action Bar 1" and LEM.frames[9].name == "Left Gryphon")
-- buttons: bar 1 has a state per page; bar 4 reads its page off Blizzard's bar
local b1 = OB.Buttons("bar1")
assert(b1[5].states[3][2] == 29 and b1[5]:GetAttribute("labaction-40") == 473 and b1[5].states[0][2] == 5)
assert(b1[1].config.keyBoundTarget == "ACTIONBUTTON1" and b1[1].commandName == "ACTIONBUTTON1" and b1[1].flareTwin == env.ActionButton1)
assert(OB.Buttons("bar4")[2].states[0][2] == 26 and OB.BY_KEY.bar4.page == 3)
assert(OB.Buttons("bar2")[1].config.keyBoundTarget == "MULTIACTIONBAR1BUTTON1")

-- 4. The layout is known: Blizzard's bars copied in, parked, ours laid out and shown
clauses = "[bonusbar:1,stealth] 1"
LEM.cbs.layout("Modern")
ui:flushTimers()
assert(OB.swapped and #hidden == 8 and not main:IsShown())
assert(visibility.added == 1 and visibility.refreshed == 1)
local store = db.ownLayouts.Modern
assert(store.bar1.point == "BOTTOM" and store.bar1.x == -79 and store.bar1.y == 20 and store.bar1.hideScroll == true)
local s4 = store.bar4
assert(s4.horizontal == false and s4.icons == 8 and s4.padding == 4 and s4.size == 120 and s4.visible == "InCombat")
assert(s4.point == "RIGHT" and s4.x == -6 and s4.y == 300 + 233 - 540, s4.x .. "," .. s4.y)
assert(store.capLeft.w == 120 and store.capLeft.x == 510 and store.capLeft.hidden == false and store.capRight.hidden == true)
-- bar 4: one column of 8 at 120 %
local h4 = OB.Holder("bar4")
assert(h4.grid:GetScale() == 1.2 and math.abs(h4:GetWidth() - 54) < 0.01 and math.abs(h4:GetHeight() - 388 * 1.2) < 0.01)
assert(h4.slots[3]:GetPoint(1) == "TOPLEFT" and select(5, h4.slots[3]:GetPoint(1)) == -98)
assert(OB.Buttons("bar4")[8]:IsShown() and not OB.Buttons("bar4")[9]:IsShown())
assert(h4:GetPoint(1) == "RIGHT" and h4.visibility == "InCombat" and h4.hideBarArt == true)
-- shown as Blizzard's were: bar 4 in combat, bar 8 switched off, bar 1 always (not in a pet battle)
assert(h4.drivers.visibility == "[petbattle][vehicleui][overridebar] hide; [combat] show; hide")
assert(OB.Holder("bar8").drivers.visibility == "hide")
assert(OB.Holder("bar1").drivers.visibility == "[petbattle] hide; show")
-- bar 1's art: the frame, 11 dividers, Blizzard's page number moved over (hidden: Hide Bar Scrolling)
local h1 = OB.Holder("bar1")
assert(h1.borderArt:IsShown() and #h1.dividers == 11 and h1.dividers[1].flareTemplate == "HorizontalDividerTemplate")
local pager = main.ActionBarPageNumber
assert(pager:GetParent() == h1 and pager:GetFrameLevel() == 502 and pager.UpButton:GetFrameLevel() == 503 and not pager:IsShown())
-- the page: one driver, FlareUI's class clauses before the page keys, written onto Blizzard's hidden buttons
local grid = h1.grid
assert(grid.refs.twin1 == env.ActionButton1 and grid.refs.twin12 == env.ActionButton12)
assert(grid:GetAttribute("_onstate-page") == OB.PAGE_SNIPPET)
local driver = grid.drivers.page
assert(driver:find("[bonusbar:5] special; [bonusbar:1,stealth] 1; [bar:2] 2", 1, true) and driver:sub(-1) == "1", driver)
-- the gryphons: Alliance art, the left one shown, the right one Hidden as Blizzard's was
local left, right2 = OB.Cap("capLeft"), OB.Cap("capRight")
assert(left:IsShown() and not right2:IsShown() and left.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Left[3])
assert(left:GetFrameLevel() == 501 and left:GetPoint(1) == "BOTTOMLEFT")

-- 5. Copied only once per layout: a later change to Blizzard's bar doesn't come over; a new layout copies its own
right.numButtonsShowable = 4
OB.Activate("Modern")
assert(store.bar4.icons == 8 and #hidden == 8, "parked once")
active = "Classic"
OB.Activate("Classic")
assert(db.ownLayouts.Classic.bar4.icons == 4 and OB.Buttons("bar4")[5]:IsShown() == false)
active = "Modern"
OB.Activate("Modern")

-- 6. Edit Mode dialogs: Blizzard's rows and order; Bar Visible on bars 2-8, the art rows on bar 1
local function Row(frame, name)
    for _, row in ipairs(LEM.settings[frame]) do if row.name == name then return row end end
end
assert(Row(h1, "Hide Bar Art") and not Row(h1, "Bar Visible") and Row(h4, "Bar Visible") and not Row(h4, "Hide Bar Art"))
assert(LEM.settings[h4][1].name == "Orientation" and Row(h4, "Orientation").get() == "v")
Row(h4, "# of Icons").set(nil, 6)
assert(store.bar4.icons == 6 and not OB.Buttons("bar4")[7]:IsShown() and Row(h4, "# of Icons").get() == 6)
Row(h4, "Bar Visible").set(nil, "OutOfCombat")
assert(h4.drivers.visibility == "[petbattle][vehicleui][overridebar] hide; [combat] hide; show")
Row(h4, "Always Show Buttons").set(nil, false)
assert(OB.Buttons("bar4")[1].config.showGrid == false)
Row(h1, "# of Rows").set(nil, 2)
assert(#h1.dividers == 11 and not h1.dividers[1]:IsShown(), "no dividers on two rows")
Row(h1, "# of Rows").set(nil, 1)
Row(h1, "Hide Bar Art").set(nil, true)
assert(not h1.borderArt:IsShown() and not left:IsShown(), "the gryphons go with the bar art")
-- Edit Mode open: every bar and gryphon shows, empty buttons too
LEM.cbs.enter()
assert(OB.Holder("bar8").drivers.visibility == "show" and left:IsShown() and right2:IsShown())
assert(OB.Buttons("bar4")[1].config.showGrid == true)
LEM.cbs.exit()
assert(OB.Holder("bar8").drivers.visibility == "hide" and not left:IsShown())
Row(h1, "Hide Bar Art").set(nil, false)
assert(left:IsShown())
-- moved: the spot is kept per layout, rounded
LEM.frames[4].moved(h4, "Modern", "CENTER", 10.4, 20.6)
assert(store.bar4.point == "CENTER" and store.bar4.x == 10 and store.bar4.y == 21)
LEM.frames[10].moved(right2, "Modern", "BOTTOMLEFT", 1200, 15)
assert(store.capRight.x == 1200 and store.capRight.w == 120)
Row(right2, "Hidden").set(nil, false)
assert(right2:IsShown() and Row(right2, "Hidden").get() == false)

-- 7. In a fight nothing secure moves; it waits for the fight to end
ui.combat = true
Row(h4, "# of Icons").set(nil, 12)
assert(not OB.Buttons("bar4")[12]:IsShown() and OB.pending)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(OB.Buttons("bar4")[12]:IsShown() and not OB.pending)

-- 8. Key presses show on our buttons; Quick Keybind finds Blizzard's command
env.ActionButtonDown(3)
assert(b1[3].buttonState == "PUSHED")
env.ActionButtonUp(3)
assert(b1[3].buttonState == "NORMAL")
env.MultiActionButtonDown("MultiBarRight", 2)
assert(OB.Buttons("bar4")[2].buttonState == "PUSHED")
env.MultiActionButtonDown("PetActionBar", 2)   -- (not ours)
env.ActionButtonUtil.SetAllQuickKeybindButtonHighlights(true)
assert(b1[1].QuickKeybindHighlightTexture:IsShown())
env.ActionButtonUtil.SetAllQuickKeybindButtonHighlights(false)
assert(not b1[1].QuickKeybindHighlightTexture:IsShown())
b1[1]:RunScript("OnEnter")
assert(quickEntered == 0, "only in Quick Keybind Mode")
quickMode = true
b1[1]:RunScript("OnEnter")
assert(quickEntered == 1 and b1[1].QuickKeybindButtonSetTooltip)
b1[1]:RunScript("OnLeave")
quickMode = false

-- 9. LibActionButton's updates hand the button's slot to FlareUI's looks
local cb = LAB.callbacks.OnButtonUpdate
b1[4]._state_type, b1[4]._state_action = "action", 76
cb[2](nil, b1[4])
assert(b1[4].action == 76 and updated[#updated] == b1[4])

-- 10. Faction: wyverns for the Horde, none when neutral (Edit Mode still shows them)
faction = "Horde"
ui:emit("UPDATE_FACTION")
OB.LayoutCaps()
assert(left.Texture.texCoord[3] == OB.CAP_COORDS.Horde.Left[3] and left:IsShown())
faction = "Neutral"
OB.LayoutCaps()
assert(not left:IsShown() and OB.CapCoords("Left", "Neutral") == nil)

-- 11. A game option switching a bar on comes over at once
bar8.isShownExternal = true
env.MultiActionBar_Update()
assert(OB.Holder("bar8").drivers.visibility == "[petbattle][vehicleui][overridebar] hide; show")

print("PASS: own action bars: switch, grid, build, per-layout copy, Edit Mode rows, paging, visibility, presses, gryphons")
