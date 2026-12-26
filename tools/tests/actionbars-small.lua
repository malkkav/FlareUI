-- FlareUI's own stance, pet, possess and totem bars (Modules/ActionBarsSmall.lua): Blizzard's buttons in FlareUI's frames,
-- copied from Blizzard's bars once per Edit Mode layout, shown by state drivers, Hide Bars, pins and the pet range.
-- (The doubles are the own bars test's: actionbars-own.lua.)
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
-- (Core.lua's sections: each row tagged with its section, in the order the sections are made)
ns.EditSections = function()
    local all = {}
    return function(key, rows)
        for _, row in ipairs(rows) do row.section = key all[#all + 1] = row end
    end, all
end
local hidden = {}
function ns.HideFrameSecurely(frame) hidden[#hidden + 1] = frame; frame:Hide() end
local refreshes, updated = 0, {}
local forgot, rescans = 0, 0
ns.ProcGlow = { Rescan = function() rescans = rescans + 1 end }
local tinted = {}
ns.ActionBars = {
    TintArt = function(tex) tinted[tex] = true end,
    TintRegions = function(frame) tinted[frame] = true end,
    TintButtonFrame = function(button) tinted[button] = true end,
    ForgetButtons = function() forgot = forgot + 1 end,
    Refresh = function() refreshes = refreshes + 1 end,
    OwnButtonUpdated = function(button) updated[#updated + 1] = button end,
    DRUID_FORMS = { [768] = "cat", [5487] = "bear", [9634] = "bear" },
}
local visibility = { refreshed = 0, added = 0, show = { capLeft = "combat" }, group = {} }
ns.Visibility = {
    Refresh = function() visibility.refreshed = visibility.refreshed + 1 end,
    AddEditModeSettings = function() visibility.added = visibility.added + 1 end,
}
function ns.Visibility:GetShow(key) return visibility.show[key] or "always" end
function ns.Visibility:SetShow(key, show) visibility.show[key] = show end
function ns.Visibility:GetGroup(key) return visibility.group[key] or 0 end

-- LibActionButton double: what ActionBarsOwn calls on it
local LAB = { callbacks = {} }
function LAB:CreateButton(id, name, header, config)
    local button = env.CreateFrame("CheckButton", name, header, "ActionButtonTemplate, SecureActionButtonTemplate")
    button.id, button.config, button.states, button.configUpdates = id, config, {}, 0
    function button:SetState(state, kind, action) self.states[state] = { kind, action } end
    function button:SetStateFromHandlerInsecure(state, kind, action) self.states[state] = { kind, action } end
    function button:UpdateConfig(c) self.config = c; self.configUpdates = self.configUpdates + 1 end
    function button:SetButtonState(state) self.buttonState = state end
    -- the template's frame and slot textures
    button.NormalTexture, button.SlotBackground, button.SlotArt = button:CreateTexture(), button:CreateTexture(), button:CreateTexture()
    button.PushedTexture = button:CreateTexture()
    button.NormalTexture:SetAtlas("UI-HUD-ActionBar-IconFrame")
    function button:SetNormalAtlas(atlas) self.NormalTexture:SetAtlas(atlas) end
    function button:SetPushedAtlas(atlas) self.PushedTexture:SetAtlas(atlas) end
    return button
end
function LAB.RegisterCallback(owner, event, fn) LAB.callbacks[event] = { owner, fn } end

-- FlareEditMode double
local active = "Modern"
local LEM = { SettingType = { Dropdown = "dropdown", Slider = "slider", Checkbox = "checkbox" }, frames = {}, settings = {}, cbs = {}, refreshed = {} }
function LEM:RefreshFrameSettings(frame) self.refreshed[frame] = true end
function LEM:GetActiveLayoutName() return active end
function LEM:AddFrame(frame, onMoved, default, name) self.frames[#self.frames + 1] = { frame = frame, moved = onMoved, default = default, name = name } end
function LEM:AddFrameSettings(frame, rows)
    if type(rows) == "function" then rows = rows(frame) end -- builders, as the library builds them
    self.settings[frame] = rows
end
LEM.pinnable = {}
function LEM:SetFramePinnable(frame, on) self.pinnable[frame] = on end
function LEM:RegisterCallback(event, fn) self.cbs[event] = fn end
-- LibButtonGlow double (ConsolePort ships it; LibActionButton would glow our buttons with it)
local LBG = {}
function LBG.ShowOverlayGlow(button) button.lbgGlow = true end
function LBG.HideOverlayGlow(button) button.lbgGlow = false end
function env.LibStub(name, silent)
    if name == "LibActionButton-1.0" then return LAB end
    if name == "FlareEditMode" then return LEM end
    if name == "LibButtonGlow-1.0" then return LBG end
    if silent then return nil end
    error("unexpected library " .. name)
end
-- the deprecated action globals LibActionButton calls (Forever has them only with loadDeprecationFallbacks on)
local flyoutSlot = {}
for _, name in ipairs({ "HasAction", "IsUsableAction", "GetActionTexture", "IsActionInRange", "GetActionCount", "IsCurrentAction" }) do
    env[name] = noop
end
env.GetActionInfo = function(slot) if flyoutSlot[slot] then return "flyout", 1 end end
local bindings = { ACTIONBUTTON4 = { "4" }, ACTIONBUTTON7 = { "7", "SHIFT-7" }, ACTIONBUTTON9 = { "MOUSEWHEELUP" } }
env.GetBindingKey = function(command) return unpack(bindings[command] or {}) end
local keysDown = {}
env.IsKeyDown = function(key) return keysDown[key] == true end
local overrides, cleared = {}, 0
env.ClearOverrideBindings = function() overrides = {}; cleared = cleared + 1 end
env.SetOverrideBindingClick = function(_, _, key, name, mouse) overrides[key] = name .. ":" .. mouse end
env.GetScreenWidth, env.GetScreenHeight = function() return 1920 end, function() return 1080 end
env.GetCursorInfo = function() return nil end
local lockSetting = true
env.Settings = { GetValue = function(key) if key == "lockActionBars" then return lockSetting end end, SetOnValueChangedCallback = noop }
env.C_ActionBar = { GetActionLossOfControlCooldownInfo = function(slot) return slot == 5 and { startTime = 10 } or nil end }
local glowing = {}
env.GlowingBars = { RegisterButton = function(button, bar) glowing[#glowing + 1] = { button, bar } end }
env.IconIntroTracker = { iconList = {}, PushSpellToActionBar = noop }

local Widget = getmetatable(env.UIParent)
function Widget:GetRect()
    local r = self.rect
    if not r then return nil end
    return r[1], r[2], r[3], r[4]
end
function Widget:SetTexCoord(...) self.texCoord = { ... } end
function Widget:SetBlendMode(mode) self.blend = mode end
function Widget:SetDesaturated(on) self.desaturated = on end
function Widget:SetVertexColor(...) self.color = { ... } end
function Widget:GetBlendMode() return self.blend or "BLEND" end
function Widget:GetTexCoord() return unpack(self.texCoord or { 0, 1, 0, 1 }) end
function Widget:SetFrameRef(key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
-- the action buttons' empty-slot mouse runs secure snippets: tested in actionbars-own.lua, quiet here
function Widget:GetFrameRef(key) return self.refs and self.refs[key] end
function Widget:Execute() end
function Widget:RunAttribute() end
function env.UnregisterStateDriver(frame, key) if frame.drivers then frame.drivers[key] = nil end end
function env.RegisterStateDriver(frame, key, value)
    frame.drivers = frame.drivers or {}
    frame.drivers[key] = value
end
local playerClass, shapeshift = "MAGE", {}
env.UnitClass = function() return "Class", playerClass end
env.GetNumShapeshiftForms = function() return #shapeshift end
env.GetShapeshiftFormInfo = function(i) return nil, nil, nil, shapeshift[i] end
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
local quickEntered, quickClicks = 0, {}
env.QuickKeybindButtonTemplateMixin = {
    QuickKeybindButtonSetTooltip = noop,
    QuickKeybindButtonOnEnter = function() quickEntered = quickEntered + 1 end,
    QuickKeybindButtonOnLeave = noop,
    QuickKeybindButtonOnClick = function(button, mouse) quickClicks[#quickClicks + 1] = { button, mouse } end,
}
local wheel = {}
env.QuickKeybindFrame = { OnMouseWheel = function(_, delta) wheel[#wheel + 1] = delta end }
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
local leave = env.CreateFrame("Button", "MainMenuBarVehicleLeaveButton", main)

-- Blizzard's stance, pet and possess bars as Edit Mode left them
visibility.hides = {}
ns.Visibility.BarHidden = function(key) return visibility.hides[key] == true end
local function SmallBar(name, prefix, count)
    local bar = env.CreateFrame("Frame", name, env.UIParent)
    bar.isHorizontal, bar.numRows, bar.buttonPadding = true, 1, 4
    bar.rect = { 700, 120, 300, 30 }
    bar:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 700, 120)
    bar.actionButtons = {}
    for i = 1, count do
        local button = env.CreateFrame("CheckButton", prefix .. i, bar)
        button.container = env.CreateFrame("Frame", nil, bar)
        button:SetPoint("CENTER", button.container, "CENTER")
        button.HotKey = button:CreateFontString()
        bar.actionButtons[i] = button
    end
    return bar
end
-- (parked while it still holds its buttons: Core.lua parks a bar protected through them)
local parkedWith = {}
local hideSecurely = ns.HideFrameSecurely
local unhid = {}
function ns.HideFrameSecurely(frame, on)
    if on == false then
        unhid[frame], frame.FlareUI_Hidden = true, nil
        frame:Show()
        return
    end
    if frame.actionButtons then parkedWith[frame] = frame.actionButtons[1]:GetParent() == frame end
    return hideSecurely(frame, on)
end
local stanceBar = SmallBar("StanceBar", "StanceButton", 10)
stanceBar.actionButtons[1].container:SetScale(1.5)
local petBar = SmallBar("PetActionBar", "PetActionButton", 10)
function petBar:Update() end   -- (Blizzard's redraw of its buttons: the range check starts over after it)
petBar.isHorizontal, petBar.numRows = false, 2
petBar.rect = { 100, 400, 64, 160 }
petBar:ClearAllPoints()
petBar:SetPoint("LEFT", env.UIParent, "LEFT", 100, 0)
local possessBar = SmallBar("PossessActionBar", "PossessButton", 2)
env.HUD_EDIT_MODE_STANCE_BAR_LABEL = "Stance Bar (Blizzard)"
-- the totem bar: its parts anchored to it or to each other (MultiCastActionBarFrame.xml), hidden before by Hide Bars
local totemBar = env.CreateFrame("Frame", "MultiCastActionBarFrame", env.UIParent)
totemBar.rect = { 400, 200, 230, 38 }
totemBar:SetPoint("BOTTOMLEFT", env.UIParent, "BOTTOMLEFT", 400, 200)
local summon = env.CreateFrame("CheckButton", "MultiCastSummonSpellButton", totemBar)
summon:SetPoint("BOTTOMLEFT", totemBar, "BOTTOMLEFT", 3, 3)
local slot1 = env.CreateFrame("CheckButton", "MultiCastSlotButton1", totemBar)
slot1:SetPoint("BOTTOMLEFT", totemBar, "BOTTOMLEFT", 36, 3)
local slot2 = env.CreateFrame("CheckButton", "MultiCastSlotButton2", totemBar)
slot2:SetPoint("LEFT", slot1, "RIGHT", 8, 0)
local function TotemPart(name, ...)
    local b = env.CreateFrame("CheckButton", name, totemBar)
    b:SetPoint(...)
    return b
end
local slot3 = TotemPart("MultiCastSlotButton3", "LEFT", slot2, "RIGHT", 8, 0)
local slot4 = TotemPart("MultiCastSlotButton4", "LEFT", slot3, "RIGHT", 8, 0)
local totemPage = TotemPart("MultiCastActionPage1", "BOTTOMLEFT", totemBar, "BOTTOMLEFT", 36, 3)
for i = 1, 4 do
    local b = env.CreateFrame("CheckButton", "MultiCastActionButton" .. i, totemPage)
    if i == 1 then b:SetPoint("LEFT", totemPage, "LEFT", 0, 0) else b:SetPoint("LEFT", env["MultiCastActionButton" .. (i - 1)], "RIGHT", 8, 0) end
end
local recall = TotemPart("MultiCastRecallSpellButton", "LEFT", slot4, "RIGHT", 8, 0)
local totemArrow, totemList = TotemPart("MultiCastFlyoutFrameOpenButton", "BOTTOM"), TotemPart("MultiCastFlyoutFrame", "BOTTOM")
totemBar.numActiveSlots = 4
-- Blizzard's update: the first slot and the pages to their parent's corner, recall past the last totem
function env.MultiCastActionBarFrame_Update(bar)
    local x = summon:IsShown() and 41 or 3
    totemPage:SetPoint("BOTTOMLEFT", totemPage:GetParent(), "BOTTOMLEFT", x, 3)
    slot1:SetPoint("BOTTOMLEFT", summon:GetParent(), "BOTTOMLEFT", x, 3)
    recall:SetPoint("LEFT", env["MultiCastSlotButton" .. bar.numActiveSlots], "RIGHT", 8, 0)
end
function env.MultiCastFlyoutFrameOpenButton_Show(arrow, _, button) arrow:SetPoint("BOTTOM", button, "TOP", 0, 0) end
function env.MultiCastFlyoutFrame_ToggleFlyout(list, _, button)
    list:SetShown(not list:IsShown())
    if list:IsShown() then list:SetPoint("BOTTOM", button, "TOP", 0, 0) end
end
totemBar.FlareUI_Hidden = true
db.totemScale = 150

ui:load("Modules/ActionBarsOwn.lua", ns)
ui:load("Modules/ActionBarsPaging.lua", ns)
ui:load("Modules/ActionBarsSmall.lua", ns)
local OB = ns.OwnBars
local SB = OB.Small
assert(SB and #SB.BARS == 4, "the module hangs off FlareUI's own bars")

-- 1. Grid: Blizzard's at 30 px, # of Rows never over the buttons, the stance bar as many as its forms
do
    local w, h, stride = SB.GridSize({ rows = 1, padding = 2 }, 10)
    assert(w == 10 * 30 + 9 * 2 and h == 30 and stride == 10, w .. "x" .. h)
    w, h, stride = SB.GridSize({ rows = 2, padding = 0, horizontal = false }, 10)
    assert(stride == 5 and w == 60 and h == 150, "columns: two of five")
    w, h = SB.GridSize({ rows = 4, padding = 2 }, 2)
    assert(w == 30 and h == 62, "two buttons make two rows at most")
    w = SB.GridSize({ rows = 1, padding = -20 }, 2)
    assert(w == 50, "never under -10")
    local point, x, y = SB.SlotOffset({ fill = "TOPRIGHT" }, 3, 2, 2)
    assert(point == "TOPRIGHT" and x == 0 and y == -32, point .. " " .. x .. " " .. y)
    local d = OB.Defaults({ small = true, key = "pet" })
    assert(d.size == 100 and d.padding == 2 and d.icons == nil and d.hideArt == nil, "their own defaults")
    shapeshift = {}
    assert(SB.Count(SB.BY_KEY.stance) == 1 and SB.Count(SB.BY_KEY.pet) == 10 and SB.Count(SB.BY_KEY.possess) == 2)
    OB.editing = true
    assert(SB.Count(SB.BY_KEY.stance) == 10, "Edit Mode lays out all ten, as Blizzard's")
    OB.editing = nil
    shapeshift = { 1, 2, 3 }
    assert(SB.Count(SB.BY_KEY.stance) == 3)
end

-- 2. Build: three hidden frames with Edit Mode (pinnable, Size rows); Blizzard's buttons stay put until the swap
assert(OB.Build() == true)
local stance, pet, possess = OB.Holder("stance"), OB.Holder("pet"), OB.Holder("possess")
assert(stance and pet and possess and stance:GetName() == "FlareUI_StanceBar" and pet:GetName() == "FlareUI_PetBar")
assert(not stance:IsShown() and not pet:IsShown() and not possess:IsShown())
assert(pet.actionButtons == petBar.actionButtons, "Fading reads Blizzard's own list")
assert(#LEM.frames == 14 and LEM.frames[11].name == "Stance Bar (Blizzard)" and LEM.frames[12].name == "Pet Bar")
assert(LEM.frames[14].name == "Totem Bar" and #LEM.settings[OB.Holder("totem")] == 2, "Orientation and Growth; Visibility adds its Scale and Fading")
assert(LEM.frames[12].moved == SB.OnMoved and LEM.pinnable[pet] == true)
local rows = LEM.settings[possess]
assert(#rows == 5 and rows[1].section == "Size" and rows[3].maxValue == 2, "possess: two rows at most")
assert(LEM.settings[pet][3].maxValue == 4)
assert(env.PetActionButton1:GetParent() == petBar, "not before the swap")

-- 3. The swap: each layout copies Blizzard's bars once; the buttons move into FlareUI's frames, Blizzard's bars park
OB.Activate("Modern")
local store = db.ownLayouts.Modern
assert(store.stance.size == 150 and store.stance.padding == 4 and store.stance.point == "BOTTOMLEFT")
assert(store.stance.x == 700 and store.stance.y == 120)
assert(store.pet.horizontal == false and store.pet.rows == 2 and store.pet.point == "LEFT" and store.pet.x == 100)
local parked = {}
for _, f in ipairs(hidden) do parked[f] = true end
assert(parked[stanceBar] and parked[petBar] and parked[possessBar], "Blizzard's small bars parked")
assert(parkedWith[stanceBar] and parkedWith[petBar] and parkedWith[possessBar], "parked before the buttons leave")
assert(env.StanceButton1:GetParent() == stance.grid and env.PetActionButton10:GetParent() == pet.grid)
assert(env.PossessButton2:GetParent() == possess.grid)
assert(select(2, env.StanceButton2:GetPoint(1)) == stance.slots[2], "each on its slot")
-- three forms at 150%: 3 x 30 + 2 x 4, scaled
assert(stance.grid:GetScale() == 1.5 and stance:GetWidth() == 98 * 1.5 and stance:GetHeight() == 45)
assert(stance:GetPoint(1) == "BOTTOMLEFT" and select(4, stance:GetPoint(1)) == 700)
-- two columns of five, at 4 px
assert(pet:GetWidth() == 64 and pet:GetHeight() == 5 * 30 + 4 * 4, pet:GetWidth() .. "x" .. pet:GetHeight())
assert(stance.drivers.visibility == SB.BY_KEY.stance.driver)
assert(pet.drivers.visibility:find("%[@pet,exists%] show; hide$"), "the pet bar with a pet")
assert(not pet.drivers.visibility:find("possessbar"), "a possessed unit's spells show on the pet bar")
assert(possess.drivers.visibility == "[possessbar] show; hide")
-- a second layout: copied again, the buttons don't move twice
local took = 0
for _, f in ipairs(hidden) do if f == stanceBar then took = took + 1 end end
active = "Raid"
OB.Activate("Raid")
assert(db.ownLayouts.Raid.stance and db.ownLayouts.Raid.stance.size == 150)
local again = 0
for _, f in ipairs(hidden) do if f == stanceBar then again = again + 1 end end
assert(again == took, "parked once")
active = "Modern"
OB.Activate("Modern")

-- the totem bar: Blizzard's parts in FlareUI's frame, re-pointed at it; Blizzard's bar under a hidden parent, still
-- shown (its update runs only then), after Hide Bars let go of it; the profile's Scale; a shaman's only
local totem = OB.Holder("totem")
assert(unhid[totemBar] and totemBar:IsShown() and totemBar:GetParent() == SB.parking and not SB.parking:IsShown())
assert(summon:GetParent() == totem.parts and select(2, summon:GetPoint(1)) == totem.parts and select(4, summon:GetPoint(1)) == 3)
assert(totem.parts:GetParent() == totem.grid and not totem.turned, "as Blizzard lays it out")
assert(select(2, slot1:GetPoint(1)) == totem.parts and select(2, slot2:GetPoint(1)) == slot1, "the rest keep their anchors")
assert(totem.grid:GetScale() == 1.5 and totem:GetWidth() == 230 * 1.5 and totem:GetHeight() == 38 * 1.5)
assert(store.totem.point == "BOTTOMLEFT" and store.totem.x == 400 and store.totem.y == 200)
assert(totem.drivers.visibility == "hide" and totem.actionButtons == nil, "not on a mage")
playerClass = "SHAMAN"
OB.UpdateVisibilityAll()
assert(totem.drivers.visibility == SB.BY_KEY.totem.driver)
visibility.hides.hideTotemBar = true
OB.UpdateVisibilityAll()
assert(totem.drivers.visibility == "hide")
visibility.hides.hideTotemBar = nil
db.totemScale = nil
SB.Layout(SB.BY_KEY.totem)
assert(totem:GetWidth() == 230 and totem.drivers.visibility == SB.BY_KEY.totem.driver)

-- its Orientation and Growth
do
    local def = SB.BY_KEY.totem
    local orientation, growth = unpack(LEM.settings[totem])
    local function at(frame)   -- a part's bottom left corner in the bar, through its anchors
        local point, rel, relPoint, x, y = frame:GetPoint(1)
        assert(frame:GetNumPoints() == 1, "one point each")
        if rel == totem.grid then return x, y end
        if point == "LEFT" and relPoint == "RIGHT" then x = x + 30 end
        local px, py = at(rel)
        return px + x, py + y
    end
    local function spots(expect, what)
        for i, b in ipairs({ summon, slot1, slot2, slot3, slot4, recall }) do
            local x, y = at(b)
            assert(x == expect[i][1] and y == expect[i][2], what .. " " .. i .. ": " .. x .. "," .. y)
        end
        for i = 1, 4 do
            local ax, ay = at(env["MultiCastActionButton" .. i])
            local sx, sy = at(env["MultiCastSlotButton" .. i])
            assert(ax == sx and ay == sy, what .. ": totem " .. i .. " on its slot")
        end
    end
    env.MultiCastActionBarFrame_Update(totemBar)
    assert(not totem.turned, "Blizzard's own layout is left alone")
    assert(growth.values()[1].text == "Right" and growth.get() == "FORWARD" and orientation.get() == "h")
    growth.set(nil, "BACK")
    spots({ { 197, 3 }, { 159, 3 }, { 121, 3 }, { 83, 3 }, { 45, 3 }, { 7, 3 } }, "left")
    orientation.set(nil, "v")
    assert(totem:GetWidth() == 38 and totem:GetHeight() == 230 and growth.values()[2].text == "Up" and LEM.refreshed[totem])
    spots({ { 3, 3 }, { 3, 41 }, { 3, 79 }, { 3, 117 }, { 3, 155 }, { 3, 193 } }, "up")
    growth.set(nil, "FORWARD")
    local down = { { 3, 197 }, { 3, 159 }, { 3, 121 }, { 3, 83 }, { 3, 45 }, { 3, 7 } }
    spots(down, "down")
    env.MultiCastActionBarFrame_Update(totemBar)
    spots(down, "after Blizzard's update")
    -- in a fight Blizzard's update replaces recall's point, never adds one; the fight's end puts it back
    ui.combat, OB.pending = true, nil
    env.MultiCastActionBarFrame_Update(totemBar)
    -- (12-17, A2) only the totem bar waits for the fight's end, not the whole swap (~30 ms after every fight)
    assert(OB.Small.totemPending and not OB.pending, "the totem bar's turn waits, not the swap")
    -- a bar's layout in a fight: only that bar after it
    OB.Small.Layout(OB.Small.BY_KEY.totem)
    assert(OB.Small.layoutPending.totem and not OB.pending, "the totem bar's layout waits")
    assert(recall:GetNumPoints() == 1 and select(3, recall:GetPoint(1)) == "RIGHT")
    assert(select(2, at(slot1)) == 159, "the totems stay put")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(not OB.Small.layoutPending.totem and not OB.Small.totemPending, "done after the fight")
    spots(down, "after the fight")
    -- without the summon spell the totems start at the end
    summon:Hide()
    env.MultiCastActionBarFrame_Update(totemBar)
    assert(select(2, at(slot1)) == 197)
    summon:Show()
    env.MultiCastActionBarFrame_Update(totemBar)
    -- a column's totem list opens beside the bar, towards the middle of the screen
    totem.GetCenter = function() return 100, 100 end
    env.MultiCastFlyoutFrameOpenButton_Show(totemArrow, "slot", slot2)
    assert(totemArrow:GetNumPoints() == 1 and totemArrow:GetPoint(1) == "BOTTOMLEFT" and select(3, totemArrow:GetPoint(1)) == "BOTTOMRIGHT")
    totem.GetCenter = function() return env.UIParent:GetWidth() - 100, 100 end
    totemList:Hide()
    env.MultiCastFlyoutFrame_ToggleFlyout(totemList, "slot", slot2)
    assert(totemList:GetPoint(1) == "BOTTOMRIGHT" and select(2, totemList:GetPoint(1)) == slot2)
    -- back to a row: Blizzard's places, and the list above its totem again
    orientation.set(nil, "h")
    spots({ { 3, 3 }, { 41, 3 }, { 79, 3 }, { 117, 3 }, { 155, 3 }, { 193, 3 } }, "right")
    env.MultiCastFlyoutFrameOpenButton_Show(totemArrow, "slot", slot2)
    assert(totemArrow:GetNumPoints() == 1 and totemArrow:GetPoint(1) == "BOTTOM")
    totem.GetCenter = nil
    assert(def.totem and store.totem.horizontal == true and store.totem.back == nil)
end
playerClass = "MAGE"
OB.UpdateVisibilityAll()

-- 4. Forms come and go: no forms hides the bar; new forms grow it (out of combat)
shapeshift = {}
ui:emit("UPDATE_SHAPESHIFT_FORMS")
assert(stance.drivers.visibility == "hide" and stance:GetWidth() == 30 * 1.5)
shapeshift = { 1, 2, 3, 4 }
ui.combat = true
OB.pending = nil
ui:emit("UPDATE_SHAPESHIFT_FORMS")
assert(stance.drivers.visibility == "hide", "waits for the fight to end")
assert(OB.pending == nil, "a form change in a fight rebuilds no other bar after it (ThatFireBoi 12-15)")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(stance.drivers.visibility == SB.BY_KEY.stance.driver and stance:GetWidth() == (4 * 30 + 3 * 4) * 1.5)
-- a stance switch (same forms) in a fight: nothing waits for its end
ui.combat = true
ui:emit("UPDATE_SHAPESHIFT_FORMS")
assert(OB.pending == nil and not SB.events:IsEventRegistered("PLAYER_REGEN_ENABLED"), "a switch lays nothing out")
ui.combat = false

-- 5. Edit Mode shows every bar to be placed; Hide Bars hides one for good, even there
assert(not pet.slots[1].previewArt:IsShown(), "no preview outside Edit Mode")
for _, bar in ipairs({ stanceBar, petBar, possessBar }) do for _, b in ipairs(bar.actionButtons) do b:Hide() end end
LEM.cbs.enter()
assert(stance.drivers.visibility == "show" and pet.drivers.visibility == "show" and possess.drivers.visibility == "show")
-- Edit Mode previews every slot, petless or not: Blizzard's slot and a bronze frame, under the buttons
for i = 1, 10 do assert(pet.slots[i].previewArt:IsShown() and pet.slots[i].previewFrame:IsShown()) end
assert(pet.slots[3].previewArt:GetParent() == pet.grid and pet.slots[3].previewArt:GetAtlas() == "ui-hud-actionbar-iconframe-slot")
assert(tinted[pet.slots[3].previewFrame] and stance.slots[4].previewArt:IsShown() and not stance.slots[5].previewArt:IsShown(), "as many as its forms")
assert(possess.slots[2].previewFrame:IsShown() and totem.slots[1] == nil)
-- the frame sits as Blizzard's does on a small button: 35 px from the top left corner (pro100tom 12-23)
do
    local frame = pet.slots[3].previewFrame
    local point, rel, relPoint, x, y = frame:GetPoint()
    assert(point == "TOPLEFT" and rel == pet.slots[3] and (relPoint or point) == "TOPLEFT" and (x or 0) == 0 and (y or 0) == 0)
    assert(frame:GetWidth() == 35 and frame:GetHeight() == 35)
end
-- a shown button draws its own frame: no preview under it (pro100tom 12-23, a double border)
env.PetActionButton3:Show()
SB.UpdatePreview(SB.BY_KEY.pet)
assert(not pet.slots[3].previewArt:IsShown() and not pet.slots[3].previewFrame:IsShown() and pet.slots[4].previewFrame:IsShown())
env.PetActionButton3:Hide()
SB.UpdatePreview(SB.BY_KEY.pet)
assert(pet.slots[3].previewFrame:IsShown(), "back with the button gone")
-- Blizzard's checkboxes in the Edit Mode window: unticked, a bar shows only when it would in play
do
    local ticks = { [4] = true, [5] = false, [6] = true }
    env.Enum.EditModeAccountSetting = { ShowStanceBar = 4, ShowPetActionBar = 5, ShowPossessActionBar = 6 }
    env.EditModeManagerFrame = { accountSettings = {}, GetAccountSettingValueBool = function(_, key) return ticks[key] end,
        OnAccountSettingChanged = function(_, key, on) ticks[key] = on end }
    env._G.EditModeManagerFrame = env.EditModeManagerFrame
    SB.WatchTicks()
    SB.WatchTicks()
    env.EditModeManagerFrame:OnAccountSettingChanged(6, false)
    assert(pet.drivers.visibility == SB.BY_KEY.pet.driver and possess.drivers.visibility == SB.BY_KEY.possess.driver, "unticked")
    assert(stance.drivers.visibility == "show", "ticked")
    env.EditModeManagerFrame:OnAccountSettingChanged(5, true)
    env.EditModeManagerFrame:OnAccountSettingChanged(6, true)
    assert(pet.drivers.visibility == "show" and possess.drivers.visibility == "show", "ticked again")
    env.EditModeManagerFrame, env._G.EditModeManagerFrame, env.Enum.EditModeAccountSetting = nil, nil, nil
end
visibility.hides.hidePetBar = true
OB.UpdateVisibilityAll()
assert(pet.drivers.visibility == "hide" and possess.drivers.visibility == "show")
LEM.cbs.exit()
assert(pet.drivers.visibility == "hide" and stance.drivers.visibility == SB.BY_KEY.stance.driver)
assert(not pet.slots[1].previewArt:IsShown() and not stance.slots[1].previewFrame:IsShown(), "gone after Edit Mode")
visibility.hides.hidePetBar = nil
OB.UpdateVisibilityAll()
assert(pet.drivers.visibility == SB.BY_KEY.pet.driver)

-- 6. Edit Mode rows save per layout and lay the bar out again
local stanceRows = LEM.settings[stance]
stanceRows[1].set(nil, "v")
assert(store.stance.horizontal == false and stanceRows[1].get() == "v")
assert(stance:GetWidth() == 45 and stance:GetHeight() == (4 * 30 + 3 * 4) * 1.5, "a column now")
-- (row 2 is the stance bar's Growth; Fill Direction, # of Rows, Icon Size, Icon Padding follow)
assert(stanceRows[2].name == "Growth" and stanceRows[3].name == "Fill Direction")
stanceRows[6].set(nil, 0)
assert(stanceRows[6].get() == 0 and stance:GetHeight() == 120 * 1.5)
stanceRows[3].set(nil, "junk")
assert(store.stance.fill == nil and stanceRows[3].get() == "default")
stanceRows[5].set(nil, 100)
assert(stance.grid:GetScale() == 1)
-- Growth (stance only, Centre by default): one edge of the bar as Edit Mode placed it stays put
local growth = stanceRows[2]
assert(growth.get() == "CENTRE" and growth.values()[1].value == "CENTRE", "Centre first: Blizzard's")
assert(growth.values()[2].text == "Down" and growth.values()[3].text == "Up", "a column: Down and Up")
assert(select(2, stance:GetPoint(1)) == env.UIParent, "Centre: placed as ever")
growth.set(nil, "FORWARD")
assert(store.stance.growth == "FORWARD" and growth.get() == "FORWARD")
local point, box, relPoint = stance:GetPoint(1)
assert(point == "TOP" and relPoint == "TOP" and box == stance.growBox, "Down: the top edge stays")
assert(box:GetHeight() == 10 * 30, "the box is the bar with every slot, as in Edit Mode")
growth.set(nil, "BACK")
assert(select(1, stance:GetPoint(1)) == "BOTTOM", "Up: the bottom edge stays")
stanceRows[1].set(nil, "h")
assert(growth.values()[2].text == "Right" and select(1, stance:GetPoint(1)) == "RIGHT", "a row: Left keeps the right edge")
growth.set(nil, "FORWARD")
assert(select(1, stance:GetPoint(1)) == "LEFT")
growth.set(nil, "CENTRE")
assert(store.stance.growth == nil and select(2, stance:GetPoint(1)) == env.UIParent)
for _, row in ipairs(LEM.settings[pet]) do assert(row.name ~= "Growth", "the pet bar has no Growth") end
-- (AB-1) Edit Mode reports where the bar itself stands, forms and all: a drag, or Growth picked, leaves it there
do
    local def, s = SB.BY_KEY.stance, store.stance
    local kept = { point = s.point, x = s.x, y = s.y, growth = s.growth, horizontal = s.horizontal }
    -- the bar's middle on screen, worked out from its saved box
    local function Middle()
        local scale = (s.size or 100) / 100
        local w, h = SB.GridSize(s, SB.Count(def))
        local bw, bh = SB.GridSize(s, def.buttons)
        local edge = SB.GrowthEdge(s)
        if not edge then bw, bh = w, h end
        local sx = s.point:find("LEFT") and 0 or s.point:find("RIGHT") and 1000 or 500
        local sy = s.point:find("BOTTOM") and 0 or s.point:find("TOP") and 800 or 400
        local px = s.point:find("LEFT") and 1 or s.point:find("RIGHT") and -1 or 0
        local py = s.point:find("BOTTOM") and 1 or s.point:find("TOP") and -1 or 0
        local cx, cy = sx + s.x + px * bw * scale / 2, sy + s.y + py * bh * scale / 2
        if edge == "LEFT" then cx = cx - (bw - w) * scale / 2 elseif edge == "RIGHT" then cx = cx + (bw - w) * scale / 2 end
        if edge == "BOTTOM" then cy = cy - (bh - h) * scale / 2 elseif edge == "TOP" then cy = cy + (bh - h) * scale / 2 end
        return cx, cy
    end
    for _, horizontal in ipairs({ true, false }) do
        for _, point in ipairs({ "CENTER", "BOTTOMLEFT", "TOPRIGHT", "RIGHT", "BOTTOM" }) do
            s.horizontal, s.growth, s.point, s.x, s.y = horizontal, nil, point, 10, 20
            local x, y = Middle()
            for _, value in ipairs({ "FORWARD", "BACK", "CENTRE", "BACK", "FORWARD" }) do
                SB.SetGrowth(def, value)
                local nx, ny = Middle()
                assert(math.abs(nx - x) < 0.01 and math.abs(ny - y) < 0.01, point .. " " .. value .. ": the bar moved")
            end
            -- dropped at a spot: the bar stands on that spot
            SB.OnMoved(stance, "Modern", "CENTER", 0, 0)
            local mx, my = Middle()
            assert(math.abs(mx - 500) < 0.51 and math.abs(my - 400) < 0.51, "dropped in the middle: " .. mx .. "," .. my)
        end
    end
    for _, key in ipairs({ "point", "x", "y", "growth", "horizontal" }) do s[key] = kept[key] end
    SB.Layout(def)
end
stanceRows[1].set(nil, "v")

-- 7. Moved and pinned to bar 1: kept per layout, laid out against it
OB.OnBarMoved(pet, "Modern", "CENTER", 10.4, 20.6, { to = "FlareUI_ActionBar1", point = "BOTTOM", relativePoint = "TOP", x = 0, y = 4.04 })
assert(store.pet.point == "CENTER" and store.pet.x == 10 and store.pet.y == 21 and store.pet.pin.y == 4)
SB.Layout(SB.BY_KEY.pet)
assert(select(2, pet:GetPoint(1)) == OB.Holder("bar1") and select(3, pet:GetPoint(1)) == "TOP")
OB.OnBarMoved(pet, "Modern", "CENTER", 10, 20, nil)
SB.Layout(SB.BY_KEY.pet)
assert(store.pet.pin == nil and select(2, pet:GetPoint(1)) == env.UIParent)

-- 8. The pet bar's range colour goes on while Blizzard's bar is parked (its OnUpdate stops there)
local ranged = {}
local far, target = 2, true
env.UnitExists = function(unit) return unit == "target" and target end
env.canaccessvalue = env.canaccessvalue or function() return true end
env.GetPetActionInfo = function(i) return nil, nil, nil, nil, nil, nil, nil, true, i ~= far end
env.ActionButton_UpdateRangeIndicator = function(button, checks, inRange) ranged[#ranged + 1] = { button, checks, inRange } end
local onUpdate = pet:GetScript("OnUpdate")
assert(onUpdate and stance:GetScript("OnUpdate") == nil)
onUpdate(pet, 1)
assert(#ranged == 10 and ranged[2][1] == env.PetActionButton2 and ranged[2][3] == false and ranged[1][3] == true)
onUpdate(pet, 0.05)
assert(#ranged == 10, "every 0.2 s")
-- (12-17, R3) a button is painted again only when its answer changed (FlareUI's colour hook repaints each one)
onUpdate(pet, 0.2)
assert(#ranged == 10, "nothing changed: nothing painted")
far = 3
onUpdate(pet, 0.2)
assert(#ranged == 12 and ranged[11][1] ~= ranged[12][1], "buttons 2 and 3 changed: those two painted")
-- the key text hidden or rewritten since (Blizzard's SetHotkeys hides the range dot): painted again
env.PetActionButton5.HotKey:Hide()
onUpdate(pet, 0.2)
assert(#ranged == 13 and ranged[13][1] == env.PetActionButton5, "a hidden key text: painted again")
-- no target: one pass, then the check rests until there is one
target = false
local flip = 0
env.GetPetActionInfo = function() flip = flip + 1 return nil, nil, nil, nil, nil, nil, nil, true, flip % 3 == 0 end
onUpdate(pet, 0.2)
local rested = #ranged
assert(rested > 13, "the target gone: one pass")
onUpdate(pet, 0.2) onUpdate(pet, 0.2)
assert(#ranged == rested, "no target: nothing checked")
-- Blizzard's pet bar redrew its buttons (a new pet): every button painted at the next check
petBar:Update()
onUpdate(pet, 0.01)
assert(#ranged == rested + 10, "after Blizzard's redraw: all ten again")
target = true

print("PASS: own stance, pet, possess and totem bars: grid, build, swap, per-layout copy, forms, visibility, Hide Bars, Edit Mode rows, pins, pet range")
