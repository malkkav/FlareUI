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
    -- (12-16) the Status Colours the buttons are made with
    OwnColorConfig = function() return { range = { 1, 0.25, 0.25 }, mana = { 0.25, 0.25, 1 } }, "button" end,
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
local LAB = { callbacks = {}, libEvents = {} }
-- (as the library: its event frame exists from load, its handler only from the first button, 12-16)
LAB.eventFrame = env.CreateFrame("Frame")
function LAB:CreateButton(id, name, header, config)
    if not LAB.eventFrame:GetScript("OnEvent") then
        LAB.eventFrame:SetScript("OnEvent", function(_, event) LAB.libEvents[#LAB.libEvents + 1] = event end)
    end
    local button = env.CreateFrame("CheckButton", name, header, "ActionButtonTemplate, SecureActionButtonTemplate")
    button.id, button.config, button.states, button.configUpdates = id, config, {}, 0
    function button:SetState(state, kind, action) self.states[state] = { kind, action } end
    function button:SetStateFromHandlerInsecure(state, kind, action) self.states[state] = { kind, action } end
    button.header = header
    -- (its slot changed: the redraw, the secure run on its header, then the callback, as the library does)
    function button:OnActionBarSlotChanged()
        self.redraws = (self.redraws or 0) + 1
        self.header:Execute("self:GetName()")
        LAB.callbacks.OnButtonUpdate[2](nil, self)
    end
    -- (its OnShow: the full update, ending in the secure run on its header out of combat)
    button:SetScript("OnShow", function(self)
        self.showUpdates = (self.showUpdates or 0) + 1
        self.header:Execute("self:GetName()")
    end)
    function button:UpdateConfig(c) self.config = c; self.configUpdates = self.configUpdates + 1 end
    function button:SetButtonState(state) self.buttonState = state end
    -- the template's frame and slot textures
    button.NormalTexture, button.SlotBackground, button.SlotArt = button:CreateTexture(), button:CreateTexture(), button:CreateTexture()
    button.PushedTexture = button:CreateTexture()
    button.HighlightTexture, button.CheckedTexture = button:CreateTexture(), button:CreateTexture()
    button.cooldown = env.CreateFrame("Frame", nil, button)
    button.NormalTexture:SetAtlas("UI-HUD-ActionBar-IconFrame")
    function button:SetNormalAtlas(atlas) self.NormalTexture:SetAtlas(atlas) end
    function button:SetPushedAtlas(atlas) self.PushedTexture:SetAtlas(atlas) end
    function button:AddToMasque(group) group:AddButton(self, nil, "Action") self.MasqueSkinned = true end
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
LEM.buttons = {}
function LEM:AddFrameSettingsButtons(frame, list) self.buttons[frame] = list end
function LEM:RegisterCallback(event, fn) self.cbs[event] = fn end
-- LibButtonGlow double (ConsolePort ships it; LibActionButton would glow our buttons with it)
local LBG = {}
-- Masque double: not loaded until the test loads it (it can load after FlareUI)
MASQUE = nil
local masqueGroups = {}
local MasqueLib = { Group = function(_, addon, name, id)
    local g = { addon = addon, name = name, id = id, buttons = {} }
    function g:AddButton(button, _, kind) self.buttons[#self.buttons + 1] = { button, kind } end
    masqueGroups[#masqueGroups + 1] = g
    return g
end }
function LBG.ShowOverlayGlow(button) button.lbgGlow = true end
function LBG.HideOverlayGlow(button) button.lbgGlow = false end
function env.LibStub(name, silent)
    if name == "LibActionButton-1.0" then return LAB end
    if name == "FlareEditMode" then return LEM end
    if name == "LibButtonGlow-1.0" then return LBG end
    if name == "Masque" then return MASQUE end
    if silent then return nil end
    error("unexpected library " .. name)
end
-- the deprecated action globals LibActionButton calls (Forever has them only with loadDeprecationFallbacks on)
local flyoutSlot = {}
local filled = {}   -- (slots holding an action: the secure HasAction double)
for _, name in ipairs({ "HasAction", "IsUsableAction", "GetActionTexture", "IsActionInRange", "GetActionCount", "IsCurrentAction" }) do
    env[name] = noop
end
env.HasAction = function(slot) return filled[slot] == true end
env.canaccessvalue = env.canaccessvalue or function() return true end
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
env.C_ActionBar = { HasAction = function(slot) return env.HasAction(slot) end,
    GetActionLossOfControlCooldownInfo = function(slot) return slot == 5 and { startTime = 10 } or nil end,
    GetActionCooldown = function() return { isActive = false } end, GetActionCharges = function() return nil end }
local glowing = {}
env.GlowingBars = { RegisterButton = function(button, bar) glowing[#glowing + 1] = { button, bar } end }
local manaRise = {}
env.ManaRise_RegisterBarAddon = function(def) manaRise[#manaRise + 1] = def return true end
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
-- a small restricted environment: snippets run as Lua with self, control, newtable and HasAction; each handler
-- keeps its own globals (Buttons), as the game's
local function RunSnippet(frame, body, control, ...)
    frame.snippetEnv = frame.snippetEnv or setmetatable({}, { __index = {
        pairs = pairs, tonumber = tonumber, newtable = function() return {} end,
        HasAction = function(slot) return env.HasAction(slot) end } })
    local fenv = frame.snippetEnv
    fenv.self, fenv.control = frame, control or frame
    local chunk = assert(loadstring(body))
    setfenv(chunk, fenv)
    return chunk(...)
end
function Widget:GetFrameRef(key) return self.refs and self.refs[key] end
function Widget:Execute(body) return RunSnippet(self, body) end
function Widget:RunAttribute(key, ...) return RunSnippet(self, assert(self:GetAttribute(key), key), nil, ...) end
function Widget:Run(body, ...) return RunSnippet(self, body, nil, ...) end
function Widget:WrapScript(frame, script, body)
    frame.wraps = frame.wraps or {}
    frame.wraps[script] = body
    if script ~= "OnAttributeChanged" then return end
    local set = frame.SetAttribute
    local control = self
    frame.SetAttribute = function(f, name, value)
        set(f, name, value)
        f.snippetEnv = f.snippetEnv or nil
        RunSnippet(f, "local name, value = ... " .. body, control, name, value)   -- (the body sees name, value)
    end
end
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
env.C_AddOns.GetAddOnMetadata = function(name, field) if field == "Title" then return name end return "7.0.4" end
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

-- the copy doc's hover texts (Settings/Copy.lua): each row reads its own entry
ns.Settings = { Text = function(_, key, field) return field == "desc" and ("desc:" .. key) or nil end }
ui:load("Shared.lua", ns)   -- (ns.MacroRedraw)
ui:load("Modules/ActionBarsOwn.lua", ns)
ui:load("Modules/ActionBarsPaging.lua", ns)
local OB = ns.OwnBars

-- 1. When: never with another bar addon or the Gamepad UI
loaded.Bartender4 = true
assert(not OB.Wanted() and OB.OtherAddon() == "Bartender4")
loaded.Bartender4 = nil
-- addons whose bars are a switch step in only while it's on (Compat.lua); unreadable counts as on
do
    -- DruidActionBarPager no longer: FlareUI's bars page themselves (ActionBarsPaging.lua)
    loaded.DruidActionBarPager, playerClass = true, "DRUID"
    assert(OB.OtherAddon() == nil, "DruidActionBarPager: FlareUI's bars stay")
    loaded.DruidActionBarPager, playerClass = nil, "MAGE"
    loaded.ClassicUIForever = true
    assert(OB.OtherAddon() == "ClassicUIForever", "ClassicUIForever's bar on by default")
    env.ForeverClassicUIDB = { classicBar = false }
    assert(OB.OtherAddon() == nil, "its classic bar off: FlareUI's bars")
    env.ForeverClassicUIDB, loaded.ClassicUIForever = nil, nil
    loaded.ElvUI = true
    env.ElvUI = { { private = { actionbar = { enable = false } } } }
    assert(OB.OtherAddon() == nil, "ElvUI with its action bars off: FlareUI's bars")
    env.ElvUI[1].private.actionbar.enable = true
    assert(OB.OtherAddon() == "ElvUI")
    env.ElvUI, loaded.ElvUI = nil, nil
end
env.InputUtil = { IsGamepadUIEnabled = function() return true end }
assert(not OB.Wanted(), "the Gamepad UI keeps Blizzard's bars")
env.InputUtil = nil
env.IsActionInRange = nil
assert(not OB.Wanted(), "LibActionButton needs the deprecated action globals")
env.IsActionInRange = noop
assert(OB.Wanted() and not OB.Active() and OB.Buttons("bar1") == nil)

-- 2. Grid maths (Blizzard's UpdateGridLayout): 12 in 1 row, 8 in 3 rows (stride 3), columns
do
    local w, h, stride = OB.GridSize({ icons = 12, rows = 1, padding = 2 })
    assert(w == 12 * 45 + 11 * 2 and h == 45 and stride == 12)
    w, h, stride = OB.GridSize({ icons = 8, rows = 3, padding = 4 })
    assert(stride == 3 and w == 3 * 45 + 2 * 4 and h == 3 * 45 + 2 * 4, w .. "x" .. h)
    w, h = OB.GridSize({ icons = 8, rows = 1, padding = 0, horizontal = false })
    assert(w == 45 and h == 8 * 45, "(12-07) padding goes down to 0")
    w = OB.GridSize({ icons = 2, rows = 1, padding = -3 })
    assert(w == 87, "(12-07) negative: the buttons overlap")
    w = OB.GridSize({ icons = 2, rows = 1, padding = -15 })
    assert(w == 80, "never under -10")
    local point, x, y = OB.SlotOffset({}, 5, 4, 2)
    assert(point == "BOTTOMLEFT" and x == 0 and y == 47, "the next row goes up")
    point, x, y = OB.SlotOffset({ horizontal = false }, 3, 12, 2)
    assert(point == "TOPLEFT" and x == 0 and y == -94, "columns go down")
    -- Fill Direction: from the top right, rows go left and the next row down
    point, x, y = OB.SlotOffset({ fill = "TOPRIGHT" }, 6, 4, 2)
    assert(point == "TOPRIGHT" and x == -47 and y == -47, point .. " " .. x .. " " .. y)
    point, x, y = OB.SlotOffset({ horizontal = false, fill = "BOTTOMRIGHT" }, 14, 12, 2)
    assert(point == "BOTTOMRIGHT" and x == -47 and y == 47, "columns: up, the next one to the left")
    assert(OB.FillCorner({ fill = "junk" }) == "BOTTOMLEFT" and OB.FillCorner({ horizontal = false }) == "TOPLEFT")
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
-- (12-16) the library's events are wrapped once its handler exists (it comes with the first button)
assert(OB.CooldownWrapped(), "the library's event handler is wrapped after the build")
do
    local b = OB.Holder("bar2").actionButtons[1]
    assert(b.config.colors.range[2] == 0.25 and b.config.outOfRangeColoring == "button", "made with the Status Colours")
end
for n = 1, 8 do
    local holder = OB.Holder("bar" .. n)
    assert(holder and not holder:IsShown() and #holder.actionButtons == 12)
    assert(ns.ACTION_BAR_PREFIXES[n] == "FlareUI_ActionBar" .. n .. "Button")
end
assert(not OB.Cap("capLeft"):IsShown() and OB.Cap("capRight").Texture:GetTexture() == OB.CAP_ART)
assert(#LEM.frames == 10 and LEM.frames[1].name == "Action Bar 1" and LEM.frames[9].name == "Left Gryphon")
-- every bar's dialog has Blizzard's Quick Keybind Mode button: it leaves Edit Mode, then opens it
do
    local kb = LEM.buttons[OB.Holder("bar4")]
    assert(kb and kb[1].text == "Quick Keybind Mode" and kb[1].click == OB.QuickKeybindFromEditMode, "Quick Keybind Mode button")
    local manager = env.EditModeManagerFrame or env.CreateFrame("Frame", "EditModeManagerFrame")
    local changes, opened, hidden = true, 0, 0
    manager.HasActiveChanges = function() return changes end
    local oldOpen, oldHide = ns.OpenQuickKeybind, env.HideUIPanel
    ns.OpenQuickKeybind = function() opened = opened + 1 end
    env.HideUIPanel = function(f) hidden = hidden + 1; f:Hide() end
    manager:Show()
    kb[1].click()
    assert(opened == 0 and hidden == 0 and manager:IsShown(), "unsaved Edit Mode changes: stays")
    changes = false
    kb[1].click()
    assert(opened == 1 and hidden == 1 and not manager:IsShown(), "leaves Edit Mode, opens Quick Keybind Mode")
    ns.OpenQuickKeybind, env.HideUIPanel = oldOpen, oldHide
    manager.HasActiveChanges = nil
end
-- buttons: bar 1 has a state per page; bar 4 reads its page off Blizzard's bar
local b1 = OB.Buttons("bar1")
assert(b1[5].states[3][2] == 29 and b1[5]:GetAttribute("labaction-40") == 473 and b1[5].states[0][2] == 5)
assert(b1[1].config.keyBoundTarget == "ACTIONBUTTON1" and b1[1].commandName == "ACTIONBUTTON1" and b1[1].flareTwin == env.ActionButton1)
assert(OB.Buttons("bar4")[2].states[0][2] == 26 and OB.BY_KEY.bar4.page == 3)
assert(OB.Buttons("bar2")[1].config.keyBoundTarget == "MULTIACTIONBAR1BUTTON1")
-- overlapping bars stack in order, bar 1 on top, all under the keybind text and the gryphons
for n = 1, 7 do
    local upper, lower = OB.Buttons("bar" .. n)[1], OB.Buttons("bar" .. (n + 1))[1]
    assert(upper:GetFrameLevel() >= lower:GetFrameLevel() + OB.LEVEL_STEP, "bar " .. n .. " over bar " .. (n + 1))
end
assert(OB.Holder("bar1"):GetFrameLevel() == 160 and OB.Holder("bar8"):GetFrameLevel() == 20)
assert(b1[1]:GetFrameLevel() + 10 < 500, "the highlight stays under the keybind text")
-- built after ActionBars:Init: its button lists and Proc Glow's are made again from our names
assert(forgot == 1 and rescans == 1)
-- clicks cast as Blizzard's buttons do (Self Cast key, focus, Mouseover Cast), and Lock Action Bars holds the drag; a press that starts a drag never uses the item (unlockedpreventdrag)
for _, key in ipairs({ "checkselfcast", "checkfocuscast", "checkmouseovercast", "buttonlock", "unlockedpreventdrag" }) do
    assert(b1[1]:GetAttribute(key) == true, key)
end
assert(b1[1].config.spellCastVFX == true and b1[1].config.actionButtonUI == true)
-- (12-17, C1) the library's cooldown reads go through the button's own methods
assert(b1[5].GetCooldownInfo == OB.CooldownInfo and b1[5].GetChargeInfo == OB.ChargeInfo)
-- (12-17, P6) a button shown again: the library's full update, without the secure run per button
do
    local button = b1[7]
    local header = button.header
    local runs, execute = 0, header.Execute
    header.Execute = function() runs = runs + 1 end
    button.flareNoChargeSlot = 7
    button:GetScript("OnShow")(button)
    assert(button.showUpdates == 1 and runs == 0 and button.header == header, "updated, no secure run, header back")
    assert(button.flareNoChargeSlot == nil, "its charges asked again")
    header.Execute = execute
end
-- the loss of control swipe reads the button's slot
assert(b1[5].GetLoCCooldownInfo == OB.LossOfControl)
b1[5]._state_type, b1[5]._state_action = "action", 5
assert(OB.LossOfControl(b1[5]).startTime == 10)
b1[5]._state_action = 6
assert(OB.LossOfControl(b1[5]) == nil)
-- Glowing Bars gets each button on its bar number
assert(#glowing == 96 and glowing[1][2] == 1 and glowing[96][2] == 8)
OB.RegisterGlowingBars()
assert(#glowing == 96, "registered once")
-- ManaRise: our buttons through its public registration, the shared library, our names only
assert(#manaRise == 1 and manaRise[1].name == "FlareUI" and manaRise[1].lib == "LibActionButton-1.0"
    and manaRise[1].prefix == "FlareUI_ActionBar", "ManaRise told about our bars")
assert(b1[1]:GetName():sub(1, #manaRise[1].prefix) == manaRise[1].prefix, "the prefix matches our buttons")
OB.RegisterManaRise()
assert(#manaRise == 1, "ManaRise told once")
-- SpellCoda: each own button with the spell of its slot (a macro: its spell), again when it changes; an
-- empty or non-spell slot unregistered. Loaded after us: ADDON_LOADED registers the bars
do
    local coda, oldInfo, oldMacro = { frames = {}, calls = 0 }, env.GetActionInfo, env.GetMacroSpell
    function coda:RegisterFrameAsSpellOverlay(frame, spell) self.frames[frame] = spell self.calls = self.calls + 1 end
    function coda:UnregisterFrameAsSpellOverlay(frame) self.frames[frame] = false end
    local kinds = { [9] = { "spell", 2050 }, [10] = { "macro", 3, "spell" }, [11] = { "macro", 4 }, [12] = { "item", 6948 } }
    env.GetActionInfo = function(slot) local k = kinds[slot] if k then return k[1], k[2], k[3] end end
    env.GetMacroSpell = function(id) return id == 4 and 139 or nil end
    local button = b1[9]
    button._state_type, button._state_action = "action", 9
    OB.SyncSpellCoda(button)
    assert(coda.calls == 0, "no SpellCoda: nothing")
    env.SpellCoda = coda
    OB.RegisterSpellCoda()
    assert(coda.frames[button] == 2050, "a spell")
    local calls = coda.calls
    OB.SyncSpellCoda(button)
    assert(coda.calls == calls, "the same spell: not again")
    button._state_action = 10
    OB.SyncSpellCoda(button)
    assert(coda.frames[button] == 3, "a macro of a spell")
    button._state_action = 11
    OB.SyncSpellCoda(button)
    assert(coda.frames[button] == 139, "a macro: its spell")
    button._state_action = 12
    OB.SyncSpellCoda(button)
    assert(coda.frames[button] == false, "an item: unregistered")
    button._state_type, button._state_action, button.flareCodaSpell = nil, nil, nil
    env.SpellCoda, env.GetActionInfo, env.GetMacroSpell = nil, oldInfo, oldMacro
    for frame in pairs(coda.frames) do frame.flareCodaSpell = nil end
end
-- Masque: a group per bar under FlareUI, each with its 12 buttons; Masque loading after us too
assert(#masqueGroups == 0, "no Masque, no groups")
MASQUE = MasqueLib
ui:emit("ADDON_LOADED", "Masque")
assert(#masqueGroups == 8 and masqueGroups[1].addon == "FlareUI" and masqueGroups[1].id == "bar1", "a group per bar")
assert(#masqueGroups[1].buttons == 12 and masqueGroups[1].buttons[1][1] == b1[1] and masqueGroups[1].buttons[1][2] == "Action")
OB.RegisterMasque()
assert(#masqueGroups == 8, "registered once")
MASQUE = nil
-- LibButtonGlow's second glow leaves our buttons (Proc Glow already glows them), not others
LBG.ShowOverlayGlow(b1[1])
LBG.ShowOverlayGlow(env.ActionButton1)
assert(b1[1].lbgGlow == false and env.ActionButton1.lbgGlow == true)

-- 4. The layout is known: Blizzard's bars copied in, parked, ours laid out and shown
assert(not OB.twinsQuiet, "(12-16) Blizzard's copies keep their events until the swap: they are the bars on screen")
OB.painted = true   -- (ActionBars:Init's pass, which the stub here doesn't run)
local refreshesBefore = refreshes
LEM.cbs.layout("Modern")
ui:flushTimers()
assert(refreshes == refreshesBefore, "(12-16) the first swap after a painted build: no second full pass")
assert(not OB.firstSwap)
assert(OB.swapped and #hidden == 8 and not main:IsShown())
assert(OB.twinsQuiet, "quieted at the swap")
assert(leave:GetParent() == env.UIParent, "Leave Vehicle (flight paths) stays out of the parked bar")
assert(visibility.added == 1 and visibility.refreshed == 1)
local store = db.ownLayouts.Modern
assert(store.bar1.point == "BOTTOM" and store.bar1.x == -79 and store.bar1.y == 20 and store.bar1.hideScroll == true)
local s4 = store.bar4
assert(s4.horizontal == false and s4.icons == 8 and s4.padding == 4 and s4.size == 120)
-- no Bar Visible on bars 2-8: Blizzard's In Combat comes over as Fading's Visibility > In Combat
assert(s4.visible == nil and visibility.show.bar4 == "combat")
assert(s4.point == "RIGHT" and s4.x == -6 and s4.y == 300 + 233 - 540, s4.x .. "," .. s4.y)
assert(store.capLeft.w == 120 and store.capLeft.x == 510)
-- no Hidden switch: Blizzard's Hidden gryphon comes over as Visibility > Never, a choice already
-- made stays (the left one: In Combat)
assert(store.capLeft.hidden == nil and store.capRight.hidden == nil)
assert(visibility.show.capRight == "never" and visibility.show.capLeft == "combat")
-- bar 4: one column of 8 at 120 %
local h4 = OB.Holder("bar4")
assert(h4.grid:GetScale() == 1.2 and math.abs(h4:GetWidth() - 54) < 0.01 and math.abs(h4:GetHeight() - 388 * 1.2) < 0.01)
assert(h4.slots[3]:GetPoint(1) == "TOPLEFT" and select(5, h4.slots[3]:GetPoint(1)) == -98)
assert(OB.Buttons("bar4")[8]:IsShown() and not OB.Buttons("bar4")[9]:IsShown())
assert(h4:GetPoint(1) == "RIGHT" and h4.visibility == nil and h4.hideBarArt == true)
-- shown (Fading fades bar 4 in and out of combat), bar 8 switched off, bar 1 always (not in a pet battle)
assert(h4.drivers.visibility == "[petbattle][vehicleui][overridebar] hide; show")
assert(OB.Holder("bar8").drivers.visibility == "hide")
assert(OB.Holder("bar1").drivers.visibility == "[petbattle] hide; show")
-- bar 1's art: the frame, 11 dividers, Blizzard's page number moved over (hidden: Hide Bar Scrolling)
local h1 = OB.Holder("bar1")
assert(h1.borderArt:IsShown() and #h1.dividers == 11 and h1.dividers[1].flareTemplate == "HorizontalDividerTemplate")
-- the dividers sit under the buttons, as on Blizzard's bar 1 (they drew over the buttons' frames)
assert(h1.dividers[1]:GetFrameLevel() < b1[2]:GetFrameLevel() and h1.dividers[11]:GetFrameLevel() < b1[12]:GetFrameLevel())
-- the frame and dividers in FlareUI's bronze
assert(tinted[h1.borderArt] and tinted[h1.dividers[1]] and tinted[h1.dividers[11]], "bronze bar frame")
local pager = main.ActionBarPageNumber
assert(pager:GetParent() == h1 and pager:GetFrameLevel() == 502 and pager.UpButton:GetFrameLevel() == 503 and not pager:IsShown())
-- the page: one driver, FlareUI's class clauses before the page keys, written onto Blizzard's hidden buttons
local grid = h1.grid
assert(grid.refs.twin1 == env.ActionButton1 and grid.refs.twin12 == env.ActionButton12)
assert(grid:GetAttribute("_onstate-page") == OB.PAGE_SNIPPET)
local driver = grid.drivers.page
-- bonus bars get their own state names: a stance's page (bonus1, bonus2) never matches a paging key's (2) and skips
-- the driver's change
assert(driver:find("[bonusbar:5] bonus5; [bar:2] 2", 1, true) and driver:sub(-1) == "1", driver)
assert(driver:find("[bar:6] 6; [bonusbar:1] bonus1; [bonusbar:2] bonus2; [bonusbar:3] bonus3; [bonusbar:4] bonus4; 1", 1, true), driver)
-- the gryphons: Alliance art, both shown (Visibility fades the Never one out)
local left, right2 = OB.Cap("capLeft"), OB.Cap("capRight")
assert(left:IsShown() and right2:IsShown() and left.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Left[3])
assert(left:GetFrameLevel() == 501 and left:GetPoint(1) == "BOTTOMLEFT")

-- bars 2-8 keep their own page while nothing is picked: no page driver, and (12-17, A4) only their own page's state
-- written (Paging writes each picked page as it applies it)
do
    local h2 = OB.Holder("bar2")
    assert(not (h2.grid.drivers and h2.grid.drivers.page) and OB.Buttons("bar2")[3].states[6] ~= nil)
    assert(OB.Buttons("bar2")[3].states[7] == nil and OB.Buttons("bar2")[3]:GetAttribute("labtype-7") == nil,
        "a page nothing picks is not written")
    assert(h2.grid:GetAttribute("state-page") == "6" and h2.grid:GetAttribute("_onstate-page") == OB.BAR_PAGE_SNIPPET)
    assert(h2.grid:GetAttribute("flare-base") == 6 and h2.grid.refs.twin1 == env.MultiBarBottomLeftButton1)
end
-- 5. Copied only once per layout: a later change to Blizzard's bar doesn't come over; a new layout copies its own
right.numButtonsShowable = 4
local refreshesThen = refreshes
OB.Activate("Modern")
assert(refreshes == refreshesThen + 1, "a later layout refreshes in full")
assert(store.bar4.icons == 8 and #hidden == 8, "parked once")
active = "Classic"
OB.Activate("Classic")
assert(db.ownLayouts.Classic.bar4.icons == 4 and OB.Buttons("bar4")[5]:IsShown() == false)
active = "Modern"
OB.Activate("Modern")

-- 6. Edit Mode dialogs: Blizzard's rows and order (no Bar Visible: Fading does it), the art rows on bar 1
local function Row(frame, name)
    for _, row in ipairs(LEM.settings[frame]) do if row.name == name then return row end end
end
assert(Row(h1, "Bar Frame Art") and not Row(h1, "Hide Bar Art") and not Row(h1, "Bar Visible") and not Row(h4, "Bar Visible") and Row(h1, "Page Arrows"))
assert(not Row(h4, "Page Arrows") and not Row(h1, "Hide Bar Scrolling"))
-- Page Arrows (was Hide Bar Scrolling): on means shown, still saved inverted as hideScroll
do
    local arrows = Row(h1, "Page Arrows")
    assert(arrows.default == true and arrows.get() == false, "Blizzard's Hide Bar Scrolling came over as arrows off")
    arrows.set(nil, true)
    assert(store.bar1.hideScroll == false and arrows.get() == true)
    arrows.set(nil, false)
    assert(store.bar1.hideScroll == true and arrows.get() == false)
end
-- FlareUI's own rows carry their hover text from the copy doc
assert(Row(h4, "Fill Direction").desc == "desc:ab.bar.fill" and Row(h4, "Icon Size").desc == "desc:ab.bar.iconSize")
assert(Row(h4, "Icon Scale").desc == "desc:ab.bar.iconScale" and Row(h4, "Bar Frame Art").desc == "desc:ab.bar.art")
assert(Row(h1, "Page Arrows").desc == "desc:ab.bar.pageArrows" and Row(h4, "Held Keys").desc == "desc:ab.bar.pageKeys")
assert(Row(h4, "Target").desc == "desc:ab.bar.pageTarget" and Row(h1, "Stances and Forms").desc == "desc:ab.bar.pageForms")
-- every bar has Bar Frame Art (was Hide Bar Art, saved inverted): bar 1 starts with it, bars 2-8
-- without; with it Icon Scale grows the whole bar, and Icon Padding starts at Blizzard's 2. Bar 1's page number stays on bar 1
assert(Row(h1, "Bar Frame Art").default == true and Row(h1, "Bar Frame Art").get() == true)
assert(Row(h4, "Bar Frame Art").default == false and Row(h4, "Bar Frame Art").get() == false and not h4.borderArt:IsShown())
Row(h4, "Bar Frame Art").set(nil, true)
assert(store.bar4.hideArt == false and h4.hideBarArt == false and h4.borderArt:IsShown() and LEM.refreshed[h4])
assert(Row(h4, "Icon Padding").hidden == nil and Row(h4, "Icon Scale").hidden == nil, "with the frame: padding and scale")
assert(Row(h4, "Icon Padding").minValue == 2, "with the frame: Blizzard's lowest padding")
assert(main.ActionBarPageNumber:GetParent() == h1, "the page number is bar 1's")
Row(h4, "Bar Frame Art").set(nil, false)
assert(not h4.borderArt:IsShown())
assert(Row(h4, "Icon Padding").hidden == nil and Row(h4, "Icon Scale").hidden == nil)
assert(Row(h4, "Icon Padding").minValue == -10, "without the frame: down to -10")
-- with the bar's art, Blizzard's rule: 2 px at the least, dividers only at 2, a wider gap keeps the
-- frame and drops them (MainActionBarMixin:UpdateDividers)
assert(Row(h1, "Icon Padding").minValue == 2)
Row(h1, "Icon Padding").set(nil, 0)
assert(store.bar1.padding == 0 and h1.borderArt:IsShown() and h1.dividers[1]:IsShown())
assert(select(4, h1.slots[2]:GetPoint(1)) == 47, "below 2 with the art: 2 px")
assert(OB.GridSize({ icons = 2, rows = 1, padding = 0, hideArt = true }) == 90)
assert(OB.GridSize({ icons = 2, rows = 1, padding = 0, hideArt = false }) == 92)
Row(h1, "Icon Padding").set(nil, 6)
assert(h1.borderArt:IsShown() and not h1.dividers[1]:IsShown(), "a wider gap: the frame stays, the dividers go")
assert(select(4, h1.slots[2]:GetPoint(1)) == 51, "6 px with the art")
assert(OB.GridSize({ icons = 2, rows = 1, padding = 6, hideArt = false }) == 96)
Row(h1, "Icon Padding").set(nil, 2)
assert(h1.dividers[1]:IsShown(), "back to 2: the dividers return")
-- Button Scale: each bar's own, the profile's old one (the panel's) until set, then 111
local scaleRow = Row(h4, "Icon Scale")
assert(scaleRow and scaleRow.default == 111 and scaleRow.minValue == 70 and scaleRow.maxValue == 150)
db.buttonScale = 1.005
assert(scaleRow.get() == 100.5, "the panel's value carries over")
db.buttonScale = nil
assert(scaleRow.get() == 111)
scaleRow.set(nil, 95.3)
assert(store.bar4.buttonScale == 95.5 and OB.ButtonScale(OB.BARS[4]) == 95.5 and Row(h1, "Icon Scale").get() == 100, "bar 1 with its art: the whole bar at 100%")
do   -- with Bar Frame Art, Icon Scale grows the whole bar (frame, dividers, buttons): its own artScale
    local artRow = Row(h1, "Icon Scale")
    assert(artRow.default == 100 and scaleRow.default == 111)
    local before = h1.grid:GetScale()
    artRow.set(nil, 120.2)
    assert(store.bar1.artScale == 120 and store.bar1.buttonScale == nil, "the art's scale apart from Button Scale")
    assert(math.abs(h1.grid:GetScale() - before * 1.2) < 0.0001 and h1.borderArt:IsShown())
    artRow.set(nil, 100)
    assert(math.abs(h1.grid:GetScale() - before) < 0.0001)
end
-- bars 2-8 saved before the bar art switch came to them had no art: they keep none
db.ownArtAll = nil
store.bar4.hideArt = false
OB.Seed("Modern")
assert(store.bar4.hideArt == true and store.bar1.hideArt == false and db.ownArtAll == true)
store.bar4.hideArt = false
OB.Seed("Modern")
assert(store.bar4.hideArt == false, "once")
store.bar4.hideArt = true
assert(LEM.settings[h4][1].name == "Orientation" and Row(h4, "Orientation").get() == "v")
-- Fill Direction, right after Orientation: Default first, then a corner
assert(LEM.settings[h4][2].name == "Fill Direction" and Row(h4, "Fill Direction").get() == "default")
Row(h4, "Fill Direction").set(nil, "BOTTOMRIGHT")
assert(store.bar4.fill == "BOTTOMRIGHT" and h4.slots[1]:GetPoint(1) == "BOTTOMRIGHT")
Row(h4, "Fill Direction").set(nil, "default")
assert(store.bar4.fill == nil and h4.slots[1]:GetPoint(1) == "TOPLEFT")
-- sections, as the unit frames': Size (the grid), Look (the switches), Paging
assert(Row(h4, "Orientation").section == "Size" and Row(h4, "Icon Scale").section == "Size" and Row(h4, "Icon Padding").section == "Size")
assert(Row(h4, "Bar Frame Art").section == "Look" and Row(h4, "Always Show Buttons").section == "Look" and Row(h1, "Page Arrows").section == "Look")
-- Paging: every bar, its own section last; three rows, each a menu of submenus as Bar Text's (Held Keys,
-- Target, Stances and Forms: every class's), the page list inside; Keep Page 1 left bar 1's Edit Mode
local function Menu(row)
    local function Node(t)
        t.items = {}
        function t:CreateButton(text) local n = Node({ text = text }) self.items[#self.items + 1] = n return n end
        function t:CreateRadio(text, isSel, setSel) local r = { text = text, isSel = isSel, setSel = setSel } self.items[#self.items + 1] = r return r end
        function t:CreateDivider() self.items[#self.items + 1] = { divider = true } end
        function t:CreateTitle(text) self.items[#self.items + 1] = { title = text } end
        return t
    end
    local root, owner = Node({}), { OverrideText = function(self, text) self.text = text end }
    row.generator(owner, root)
    return root, owner
end
-- picks a page (by its name) for a state (by its label) in a row's menu; returns the box's new text
local function Choose(h, rowName, label, pageName)
    local root, owner = Menu(Row(h, rowName))
    for _, sub in ipairs(root.items) do
        if sub.text == label or (sub.text and sub.text:sub(1, #label + 2) == label .. "  ") then
            for _, radio in ipairs(sub.items) do
                if radio.text == pageName then radio.setSel() return owner.text end
            end
            error("no page " .. pageName .. " under " .. label)
        end
    end
    error("no " .. label .. " in " .. rowName)
end
for _, h in ipairs({ h1, h4 }) do
    local names = {}
    for _, row in ipairs(LEM.settings[h]) do if row.section == "Paging" then names[#names + 1] = row.name end end
    assert(table.concat(names, ",") == "Held Keys,Target,Stances and Forms", table.concat(names, ","))
end
assert(not Row(h1, "Keep Page 1") and not Row(h1, "Shift"))
assert(LEM.settings[h1][#LEM.settings[h1]].section == "Paging" and LEM.settings[h4][#LEM.settings[h4]].section == "Paging")
do
    -- the menus: every key combo; every class's stances and forms under its name
    local keys = Menu(Row(h1, "Held Keys"))
    local list = {}
    for _, sub in ipairs(keys.items) do list[#list + 1] = sub.text end
    assert(table.concat(list, ",") == "Shift,Ctrl,Alt,Ctrl + Shift,Alt + Shift,Ctrl + Alt,Ctrl + Alt + Shift", table.concat(list, ","))
    local forms = Menu(Row(h1, "Stances and Forms"))
    assert(forms.items[1].title and forms.items[5].divider and forms.items[6].title, "class titles, a line between classes")
    local g1 = h1.grid
    local function D() return g1.drivers.page end
    local function Has(text) return D():find("[bonusbar:5] bonus5; " .. text .. "; [bar:2] 2", 1, true) end
    local function Plain() return D():find("[bonusbar:5] bonus5; [bar:2] 2", 1, true) end
    -- a layout put off in a fight pages nothing again after it; paging put off does (ThatFireBoi 12-15:
    -- every bar's driver after each fight cost ~200 ms)
    do
        local paged, apply = 0, OB.ApplyBarPaging
        OB.ApplyBarPaging = function(...) paged = paged + 1 return apply(...) end
        ui.combat = true
        OB.Activate()
        ui.combat = false
        ui:emit("PLAYER_REGEN_ENABLED")
        assert(OB.swapped and paged == 0, "a layout alone: no paging")
        ui.combat = true
        OB.ApplyPaging()
        ui.combat = false
        ui:emit("PLAYER_REGEN_ENABLED")
        assert(paged == #OB.BARS and not OB.pagingPending, "paging put off: once after the fight")
        OB.ApplyBarPaging = apply
    end
    -- warriors: the game's stance pages, or the panel's Keep Page 1 until a page is picked
    playerClass = "WARRIOR"
    OB.ApplyPaging()
    assert(Plain() and Row(h1, "Stances and Forms").get() == "Default" and Row(h1, "Held Keys").get() == "None", D())
    assert(Menu(Row(h1, "Stances and Forms")).items[2].text == "Battle Stance  |cffffd100Action Bar 1 in Battle Stance|r")
    db.noStancePaging = true
    OB.ApplyPaging()
    assert(Has("[actionbar:1,bonusbar:1] 1; [actionbar:1,bonusbar:2] 1; [actionbar:1,bonusbar:3] 1"), D())
    db.noStancePaging = false
    assert(Choose(h1, "Stances and Forms", "Battle Stance", "Action Bar 6") == "Battle Stance: Action Bar 6")
    assert(db.paging.WARRIOR.bar1.battle == 13 and Has("[actionbar:1,bonusbar:1] 13"), D())
    Choose(h1, "Stances and Forms", "Battle Stance", "No Change")
    assert(Has("[actionbar:1,bonusbar:1] 1") and Row(h1, "Stances and Forms").get() == "Battle Stance: No Change", D())
    Row(h1, "Stances and Forms").set(nil, nil, true)
    assert(db.paging.WARRIOR.bar1.battle == nil and Plain(), "a reset: the game's pages again")
    -- rogues: Keep Page 1 In Stealth still read
    playerClass = "ROGUE"
    db.keepStealthPage = true
    OB.ApplyPaging()
    assert(Has("[actionbar:1,stealth] 1; [actionbar:1,bonusbar:1] 1"), D())
    db.keepStealthPage = false
    -- druids: FlareUI's Prowl 8, Cat 7, Bear 9 by the form (Bear 1, Cat 2 here); Moonkin by its spell, only once picked
    playerClass, shapeshift = "DRUID", { 5487, 768, 24858 }
    OB.ApplyPaging()
    assert(Has("[actionbar:1,form:2,stealth] 8; [actionbar:1,bonusbar:2] 8; [actionbar:1,form:2,nostealth] 7; "
        .. "[actionbar:1,bonusbar:1] 7; [actionbar:1,form:1] 9; [actionbar:1,bonusbar:3] 9"), D())
    Choose(h1, "Stances and Forms", "Moonkin Form", "Spare Page 10")
    assert(D():find("[actionbar:1,bonusbar:3] 9; [actionbar:1,form:3] 10; [bar:2] 2", 1, true), D())
    -- the forms the drivers go by, for the forms event: one learnt with no bonus bar (Travel Form) counts too
    do
        local before = OB.FormsKey()
        assert(before == OB.FormsKey())
        shapeshift = { 5487, 768, 24858, 783 }
        assert(OB.FormsKey() ~= before, "Travel Form learnt")
        shapeshift = { 5487, 768, 24858 }
        assert(OB.FormsKey() == before)
    end
    -- held keys and the target: keys first (a combo before its single keys), the target after the game's bonus bars
    Choose(h1, "Held Keys", "Shift", "Spare Page 2")
    assert(Choose(h1, "Held Keys", "Ctrl + Shift", "Spare Page 11") == "Shift, Ctrl + Shift")
    Choose(h1, "Target", "Hostile Target", "Action Bar 4")
    assert(Row(h1, "Target").get() == "Hostile Target: Action Bar 4")
    assert(D():find("[bonusbar:5] bonus5; [mod:ctrl,mod:shift] 11; [mod:shift] 2; [actionbar:1,form:2,stealth] 8", 1, true), D())
    assert(D():find("[bonusbar:4] bonus4; [harm] 3; 1", 1, true), D())
    -- bars 2-8: a driver only once something is picked, forms on any page of bar 1, the bar's own page last
    local h2 = OB.Holder("bar2")
    local g2 = h2.grid
    assert(not g2.drivers or not g2.drivers.page)
    assert(Row(h2, "Stances and Forms").get() == "None")
    Choose(h2, "Stances and Forms", "Cat Form", "Action Bar 6")
    Choose(h2, "Held Keys", "Alt", "Action Bar 3")
    assert(g2.drivers.page == "[mod:alt] 5; [form:2,nostealth] 13; [bonusbar:1] 13; 6", g2.drivers.page)
    -- (12-17, A4) the picked pages are written on bar 2's buttons as the driver comes; other pages stay unwritten
    local b2s = OB.Buttons("bar2")
    assert(b2s[1].states[5] and b2s[12].states[13] and b2s[12]:GetAttribute("labaction-13") == 156,
        "pages 5 and 13 written before the driver can turn to them")
    assert(b2s[1].states[7] == nil, "page 7: nothing picks it")
    -- (12-17, A3) the same driver again, Blizzard's buttons on the page ours show: nothing redone (a loading screen)
    do
        local registers, register = 0, env.RegisterStateDriver
        env.RegisterStateDriver = function(...) registers = registers + 1 return register(...) end
        g2:SetAttribute("state-page", "5")
        g2:SetAttribute("flare-page", 6)   -- (the secure snippet, which this test does not run: its own page)
        OB.ApplyBarPaging(OB.BY_KEY.bar2)
        assert(registers == 0 and g2:GetAttribute("state-page") == "5", "unchanged: the driver stands")
        env.MultiBarBottomLeftButton4:SetAttribute("actionpage", 9)
        OB.ApplyBarPaging(OB.BY_KEY.bar2)
        assert(registers == 1, "a Blizzard button on another page (another pager): applied again")
        env.MultiBarBottomLeftButton4:SetAttribute("actionpage", nil)   -- (the snippet puts it right)
        OB.ApplyBarPaging(OB.BY_KEY.bar2)
        assert(registers == 1, "and then it stands")
        env.RegisterStateDriver = register
    end
    Row(h2, "Stances and Forms").set(nil, nil, true)
    Choose(h2, "Held Keys", "Alt", "No Change")
    assert(g2.drivers.page == nil and g2:GetAttribute("state-page") == "6", "nothing picked: its own page again")
    -- the choices: No Change, the bars (its own left out), bar 1's form pages for the class, then the spare pages
    local pages = {}
    for _, v in ipairs(OB.PageChoices(OB.BY_KEY.bar2)) do pages[#pages + 1] = v.isDivider and "-" or tostring(v.value) end
    assert(table.concat(pages, ",") == "0,-,1,5,3,4,13,14,15,-,7,8,9,-,2,10,11", table.concat(pages, ","))
    db.paging = nil
    playerClass, shapeshift = "MAGE", {}
    OB.ApplyPaging()
    assert(Plain(), "a mage: no clauses")
end
-- imports: another paging addon's pages, once per class, into a class with nothing picked; its own paging switched off
do
    db.paging, db.pagingImported = nil, nil
    playerClass = "WARRIOR"
    loaded.ActionBarPaging = true
    env.ABP_CharDB = { activeProfile = "Default" }
    env.ABP_AccountDB = { profiles = { Default = {
        ACTION = { { cond = "[Mod:Shift, Mod:Ctrl]", target = "VIRTUALPAGE2" }, { cond = "stance:2", target = "CLASSPAGE4" },
                   { cond = "group:raid", target = "MULTIACTIONBAR1" }, { cond = "mod:shift,mod:ctrl", target = "ACTION" } },
        MULTIACTIONBAR3 = { { cond = "mod:alt", target = "MULTIACTIONBAR3" }, { cond = "harm", target = "MULTIACTIONBAR5" } } } } }
    local proxy = env.CreateFrame("Frame", "ABP_StateProxy_Action", nil, "SecureHandlerStateTemplate")
    env.ABP_StateProxy_Action = proxy
    proxy:SetAttribute("_onstate-page", "its code")
    OB.ApplyPaging()
    local w = db.paging.WARRIOR
    assert(w.bar1.ctrlShift == 11 and w.bar1.defensive == 10 and w.bar4.alt == 0 and w.bar4.harm == 13)
    assert(proxy:GetAttribute("_onstate-page") == OB.SILENT and db.pagingImported["ActionBarPaging:WARRIOR"])
    w.bar1.ctrlShift = 2
    OB.ApplyPaging()
    assert(w.bar1.ctrlShift == 2, "once")
    loaded.ActionBarPaging = nil
    -- DruidActionBarPager: a druid's bar 1 form pages, Prowl following Cat Form
    playerClass = "DRUID"
    loaded.DruidActionBarPager = true
    env.DruidActionBarPagerDB = { enabled = true, pages = { bear = 2, cat = 3, travel = 0, moonkin = 4 }, prowlPage = 0 }
    OB.ApplyPaging()
    local d = db.paging.DRUID.bar1
    assert(d.bear == 2 and d.cat == 3 and d.moonkin == 4 and d.travel == nil and d.prowl == 3)
    assert(OB.ReadDABP("WARRIOR") == nil and OB.ABPState("stealth", "DRUID") == "prowl" and OB.ABPState("form:1", "PRIEST") == "shadowform")
    env.DruidActionBarPagerDB, loaded.DruidActionBarPager, env.ABP_AccountDB, env.ABP_CharDB = nil, nil, nil, nil
    db.paging, db.pagingImported = nil, nil
    playerClass = "MAGE"
    OB.ApplyPaging()
end
Row(h4, "# of Icons").set(nil, 6)
assert(store.bar4.icons == 6 and not OB.Buttons("bar4")[7]:IsShown() and Row(h4, "# of Icons").get() == 6)
-- an older save: Hidden becomes Never, Out of Combat (Fading has none) Always; a Visibility already picked stays
do
    store.bar5.visible, store.bar6.visible, store.bar7.visible = "Hidden", "OutOfCombat", "Hidden"
    visibility.show.bar7 = "mouseover"
    OB.Seed("Modern")
    assert(visibility.show.bar5 == "never" and (visibility.show.bar6 or "always") == "always" and visibility.show.bar7 == "mouseover")
    assert(store.bar5.visible == nil and store.bar6.visible == nil and store.bar7.visible == nil)
    visibility.show.bar5, visibility.show.bar7 = nil, nil
end
-- (Wolvegrimm 12-21) a layout the profile hasn't seen keeps the profile's own bars (read through from another
-- layout): Blizzard's Hidden bar 5 there doesn't turn into Never, and no bar takes Blizzard's spot
do
    local plain = ns.LayoutHome
    ns.LayoutHome = function(all, name)
        all[name] = all[name] or setmetatable({}, { __index = function(_, key)
            local home = rawget(all, "Modern")
            return home and rawget(home, key)
        end })
        return all[name]
    end
    env.MultiBarLeft.visibility = "Hidden"
    OB.Seed("Switched")
    local switched = OB.Store("Switched")
    assert(rawget(switched, "bar5") == nil and rawget(switched, "capLeft") == nil, "nothing copied from Blizzard")
    assert(switched.bar5 == store.bar5, "the profile's own bar 5 read through")
    assert(visibility.show.bar5 == nil, "bar 5 stays as the player had it")
    env.MultiBarLeft.visibility = nil
    ns.LayoutHome = plain
end
Row(h4, "Always Show Buttons").set(nil, false)
assert(OB.Buttons("bar4")[1].config.showGrid == false)
Row(h1, "# of Rows").set(nil, 2)
assert(#h1.dividers == 11 and not h1.dividers[1]:IsShown(), "no dividers on two rows")
Row(h1, "# of Rows").set(nil, 1)
Row(h1, "Bar Frame Art").set(nil, false)
assert(not h1.borderArt:IsShown() and left:IsShown(), "Bar Frame Art off leaves the gryphons, as on Forever")
-- Edit Mode open: every bar switched on and every gryphon shows, empty buttons too; bar 8 (switched off in Options)
-- stays hidden, as Blizzard's
LEM.cbs.enter()
assert(OB.Holder("bar8").drivers.visibility == "hide" and left:IsShown() and right2:IsShown())
assert(OB.Holder("bar4").drivers.visibility == "show" and OB.Holder("bar3").drivers.visibility == "show")
assert(OB.Buttons("bar4")[1].config.showGrid == true)
LEM.cbs.exit()
-- out of Edit Mode: the gryphons still show (Bar Frame Art off)
assert(OB.Holder("bar8").drivers.visibility == "hide" and left:IsShown() and right2:IsShown())
Row(h1, "Bar Frame Art").set(nil, true)
assert(left:IsShown())
-- moved: the spot is kept per layout, rounded
LEM.frames[4].moved(h4, "Modern", "CENTER", 10.4, 20.6)
assert(store.bar4.point == "CENTER" and store.bar4.x == 10 and store.bar4.y == 21)
-- dropped against another bar: pinned to it, so it moves with that bar; the plain spot kept beside
assert(LEM.pinnable[h4] and LEM.pinnable[h1], "every bar can be pinned")
LEM.frames[4].moved(h4, "Modern", "BOTTOM", 0, 120, { to = "FlareUI_ActionBar1", point = "BOTTOMLEFT", relativePoint = "TOPLEFT", x = 0.04, y = 2.26 })
assert(store.bar4.point == "BOTTOM" and store.bar4.y == 120 and store.bar4.pin.to == "FlareUI_ActionBar1" and store.bar4.pin.y == 2.3)
OB.LayoutAll()
local point, rel, relPoint, px, py = h4:GetPoint(1)
assert(point == "BOTTOMLEFT" and rel == h1 and relPoint == "TOPLEFT" and px == 0 and py == 2.3, "laid out on bar 1")
-- a bar that can't be found, or one that would end up pinned to this one: the plain spot
store.bar4.pin.to = "NoSuchBar"
OB.LayoutAll()
assert(select(2, h4:GetPoint(1)) == env.UIParent and h4:GetPoint(1) == "BOTTOM")
assert(OB.Pin(h4, { to = "FlareUI_ActionBar4", point = "TOP" }) == false, "never to itself")
-- moved again with no pin (dragged away, nudged, Reset Position): free again
LEM.frames[4].moved(h4, "Modern", "CENTER", 10.4, 20.6)
assert(store.bar4.pin == nil)
LEM.frames[10].moved(right2, "Modern", "BOTTOMLEFT", 1200, 15)
assert(store.capRight.x == 1200 and store.capRight.w == 120)
-- Scale: 50-200 %, about the gryphon's centre (the spot kept in its own scaled units, as Edit Mode gives it)
assert(not Row(right2, "Hidden") and LEM.settings[right2][2].name == "Scale" and Row(right2, "Scale").get() == 100)
local scaleRow = Row(right2, "Scale")
assert(scaleRow.minValue == 50 and scaleRow.maxValue == 200 and scaleRow.valueStep == 5)
right2.left, right2.bottom = 1200, 15
scaleRow.set(nil, 150)
local s = store.capRight
assert(s.scale == 150 and right2:GetScale() == 1.5 and Row(right2, "Scale").get() == 150)
assert(s.point == "BOTTOMLEFT" and math.abs((s.x + 60) * 1.5 - 1260) < 0.01 and math.abs((s.y + 35) * 1.5 - 50) < 0.01, "centre kept")
right2.left, right2.bottom = s.x, s.y
scaleRow.set(nil, 100)
assert(s.scale == nil and right2:GetScale() == 1 and math.abs(s.x - 1200) < 0.01 and math.abs(s.y - 15) < 0.01, "back where it was")
right2.left, right2.bottom = nil, nil
-- Art: Default (the player's faction), or one faction's art whatever the faction; per gryphon
do
    local art = Row(right2, "Art")
    assert(LEM.settings[right2][1] == art and art.values[2].value == "default" and art.get() == "default")
    assert(art.values[3].text == "Alliance Gryphons" and art.values[4].text == "Horde Wyverns")
    -- None first: hides the gryphon; Edit Mode still shows it, faint, to be found and set back
    assert(art.values[1].value == "none" and art.values[1].text == "None")
    art.set(nil, "none")
    assert(s.art == "none" and art.get() == "none" and not right2:IsShown() and left:IsShown())
    LEM.cbs.enter()
    assert(right2:IsShown() and right2.Texture:GetAlpha() == 0.4)
    LEM.cbs.exit()
    assert(not right2:IsShown())
    art.set(nil, "default")
    assert(s.art == nil and right2:IsShown() and right2.Texture:GetAlpha() == 1)
    art.set(nil, "horde")
    assert(s.art == "horde" and art.get() == "horde" and right2.Texture.texCoord[3] == OB.CAP_COORDS.Horde.Right[3])
    assert(left.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Left[3], "the other gryphon keeps its own")
    art.set(nil, "default")
    assert(s.art == nil and right2.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Right[3])
end
-- a Hidden saved before 12-07 moves to Never once
s.hidden = true
visibility.show.capRight = nil
OB.Seed("Modern")
assert(s.hidden == nil and visibility.show.capRight == "never")
visibility.group.capLeft, store.capLeft.hidden, visibility.show.capLeft = 2, true, nil
OB.Seed("Modern")
assert(visibility.show.capLeft == nil, "a gryphon in a fade group keeps the group's choice")
-- a new install's layouts start on Malkkav's bars and gryphons, from the screen's bottom
-- centre; an older account's copy Blizzard's (above)
do
    assert(OB.NewSpot("bar1") == nil, "an older account: no new-player spots")
    ns.db.global = { ownBarsNew = true }
    OB.Seed("Fresh")
    local fresh = db.ownLayouts.Fresh
    assert(fresh.bar1.point == "BOTTOM" and fresh.bar1.y == 37 and fresh.bar1.icons == 9 and fresh.bar1.size == 90)
    assert(fresh.bar3.size == 70 and fresh.bar3.y == 76 and fresh.capLeft.x == -205 and fresh.capRight.scale == 110)
    assert(fresh.bar1 ~= OB.NEW_LAYOUT.bar1, "each layout its own copy")
    fresh.bar1.y = 50
    assert(OB.NEW_LAYOUT.bar1.y == 37, "a change stays in its layout")
    for _, key in ipairs({ "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8", "capLeft", "capRight",
                           "stance", "pet", "possess", "totem" }) do
        assert(OB.NEW_LAYOUT[key].point == "BOTTOM", key .. ": from the screen's bottom, fits any screen")
    end
    ns.db.global = nil
end

-- 7. In a fight nothing secure moves; it waits for the fight to end
ui.combat = true
Row(h4, "# of Icons").set(nil, 12)
assert(not OB.Buttons("bar4")[12]:IsShown() and OB.pending)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(OB.Buttons("bar4")[12]:IsShown() and not OB.pending)

-- 8. Key presses show on our buttons (our own pressed texture); Quick Keybind finds Blizzard's command
env.ActionButtonDown(3)
assert(b1[3].FlarePushed:IsShown())
env.ActionButtonUp(3)
assert(not b1[3].FlarePushed:IsShown())
env.MultiActionButtonDown("MultiBarRight", 2)
assert(OB.Buttons("bar4")[2].FlarePushed:IsShown())
env.MultiActionButtonUp("MultiBarRight", 2)
env.MultiActionButtonDown("PetActionBar", 2)   -- (not ours)
-- a key let go with no key-up (a chat box took it) lets go on the next check; a held key stays pressed
ui:flushTimers()
keysDown["4"] = true
env.ActionButtonDown(4)
env.ActionButtonDown(9)
ui:flushTimers()
assert(b1[4].FlarePushed:IsShown(), "still held")
assert(not b1[9].FlarePushed:IsShown(), "a mouse wheel binding has no key to hold")
keysDown["4"] = nil
OB.downTicker.callback()   -- (the double's ticker runs once a flush: the next check by hand)
assert(not b1[4].FlarePushed:IsShown() and OB.downTicker == nil, "let go, the check stops")
-- a modifier binding counts by its main key
keysDown["7"] = true
assert(not OB.KeysUp({ commandName = "ACTIONBUTTON7" }))
keysDown["7"] = nil
assert(OB.KeysUp({ commandName = "ACTIONBUTTON7" }))
env.ActionButtonUtil.SetAllQuickKeybindButtonHighlights(true)
assert(b1[1].QuickKeybindHighlightTexture:IsShown())
-- in the mode a click binds and never casts; the wheel binds too
assert(b1[1]:GetAttribute("flare-quickbind") == true and b1[1]:GetScript("OnMouseWheel"))
quickMode = true
b1[1]:RunScript("PreClick", "Button4")
b1[1]:GetScript("OnMouseWheel")(b1[1], -1)
quickMode = false
assert(quickClicks[1][1] == b1[1] and quickClicks[1][2] == "Button4" and wheel[1] == -1)
env.ActionButtonUtil.SetAllQuickKeybindButtonHighlights(false)
assert(not b1[1].QuickKeybindHighlightTexture:IsShown())
assert(b1[1]:GetAttribute("flare-quickbind") == nil and b1[1]:GetScript("OnMouseWheel") == nil)
b1[1]:RunScript("PreClick", "LeftButton")
assert(#quickClicks == 1, "a click outside the mode only casts")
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
-- The art is painted once, not on every update (12-16 performance audit): the library skips its art reset for a button
-- flagged as skinned, and FlareUI's update callback leaves the art alone
assert(b1[4].MasqueSkinned == true, "the library leaves the art to FlareUI")
assert(b1[4].HighlightTexture:GetWidth() == 46 and b1[4].cooldown:GetNumPoints() == 2, "the parts the library set, set once")
b1[4]:SetNormalAtlas("UI-HUD-ActionBar-IconFrame-AddRow")
b1[4].NormalTexture:SetSize(46, 45)
cb[2](nil, b1[4])
assert(b1[4].action == 76 and updated[#updated] == b1[4])
assert(b1[4].NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame-AddRow", "an update paints no art")
-- Blizzard's pick (Mainline's UpdateButtonArt) when the look is set: bar 1 with its art the thin frame and slot art
b1[4]:UpdateButtonArt()
assert(b1[4].NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame" and b1[4].NormalTexture:GetWidth() == 46 and b1[4].NormalTexture:GetHeight() == 45)
assert(b1[4].SlotArt:IsShown() and not b1[4].SlotBackground:IsShown())
assert(b1[4].PushedTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame-Down" and b1[4].PushedTexture:GetWidth() == 46)
assert(tinted[b1[4]], "its frame tinted bronze")
-- bars without Bar Frame Art (2-8, and bar 1 with it off): the thick frame at 51 x 51, the frames side by side make
-- the border. The backdrop is Button Backdrop Art's alone, the same with the frame or without
local b2 = OB.Buttons("bar2")[1]
b2:UpdateButtonArt()
assert(b2.NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame-AddRow" and b2.NormalTexture:GetWidth() == 51 and b2.NormalTexture:GetHeight() == 51)
assert(b2.SlotArt:IsShown() and not b2.SlotBackground:IsShown(), "the backdrop without the bar's frame")
db.buttonArt = false
b2:UpdateButtonArt()
assert(not b2.SlotArt:IsShown() and b2.SlotBackground:IsShown())
Row(h1, "Bar Frame Art").set(nil, false)
assert(b1[4].NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame-AddRow" and b1[4].NormalTexture:GetWidth() == 51)
assert(not b1[4].SlotArt:IsShown() and b1[4].SlotBackground:IsShown())
assert(not h1.borderArt:IsShown(), "no bar frame with Bar Frame Art off")
Row(h1, "Bar Frame Art").set(nil, true)
assert(h1.borderArt:IsShown() and not b1[4].SlotArt:IsShown(), "the frame back, still no backdrop: they don't touch")
db.buttonArt = nil
Row(h1, "Bar Frame Art").set(nil, false)
assert(b1[4].SlotArt:IsShown(), "the backdrop without the frame")
Row(h1, "Bar Frame Art").set(nil, true)
assert(b1[4].NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame" and b1[4].NormalTexture:GetWidth() == 46 and h1.borderArt:IsShown())
assert(b1[4].UpdateButtonArt == OB.UpdateButtonArt, "FlareUI's Button Art hooks it as on Blizzard's buttons")

-- 10. Faction: wyverns for the Horde, none when neutral (Edit Mode still shows them)
faction = "Horde"
ui:emit("UPDATE_FACTION")
OB.LayoutCaps()
assert(left.Texture.texCoord[3] == OB.CAP_COORDS.Horde.Left[3] and left:IsShown())
faction = "Neutral"
OB.LayoutCaps()
assert(not left:IsShown() and OB.CapCoords("Left", "Neutral") == nil)
-- a picked Art shows when neutral too, and an Alliance pick stays gryphons on the Horde
Row(left, "Art").set(nil, "alliance")
assert(left:IsShown() and left.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Left[3])
faction = "Horde"
OB.LayoutCaps()
assert(left.Texture.texCoord[3] == OB.CAP_COORDS.Alliance.Left[3])
faction = "Neutral"
Row(left, "Art").set(nil, "default")
assert(not left:IsShown())

-- 11. A game option switching a bar on comes over at once
bar8.isShownExternal = true
local checks, realAll = 0, OB.UpdateVisibilityAll
OB.UpdateVisibilityAll = function() checks = checks + 1 return realAll() end
env.MultiActionBar_Update()
env.MultiActionBar_Update()
env.MultiActionBar_Update()
assert(checks == 0, "(12-16) a burst waits for the next frame")
ui:flushTimers()
OB.UpdateVisibilityAll = realAll
assert(checks == 1, "and is checked once")
assert(OB.Holder("bar8").drivers.visibility == "[petbattle][vehicleui][overridebar] hide; show")

-- 12. Lock Action Bars follows the game's option; a change in a fight waits for its end
lockSetting = false
ui:emit("CVAR_UPDATE", "lockActionBars")
assert(b1[1]:GetAttribute("buttonlock") == false and OB.Buttons("bar8")[12]:GetAttribute("buttonlock") == false)
lockSetting = true
ui.combat = true
ui:emit("CVAR_UPDATE", "lockActionBars")
assert(b1[1]:GetAttribute("buttonlock") == false and OB.lockPending)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(b1[1]:GetAttribute("buttonlock") == true and not OB.lockPending)

-- 12b. Right-Click Self-Cast puts "player" on right-clicks, only out of combat; Show Casting Animations off
-- turns LibActionButton's cast animations off at once, in a fight too
do
    local last = OB.Buttons("bar8")[12]
    assert(b1[1]:GetAttribute("*unit2") == nil and b1[1].config.spellCastVFX == true)
    db.rightClickSelfCast, db.castAnimations = true, false
    ui.combat = true
    OB.ApplyButtonOptionsAll()
    assert(b1[1]:GetAttribute("*unit2") == nil and b1[1].config.spellCastVFX == false and OB.pending)
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(b1[1]:GetAttribute("*unit2") == "player" and last:GetAttribute("*unit2") == "player" and not OB.pending)
    db.rightClickSelfCast, db.castAnimations = nil, nil
    OB.ApplyButtonOptionsAll()
    assert(b1[1]:GetAttribute("*unit2") == nil and b1[1].config.spellCastVFX == true)
end

-- 13. Keys on a flyout slot click our button (its flyout shows); written only on a change, and after a fight
ui:flushTimers()
b1[7]._state_type, b1[7]._state_action = "action", 7
flyoutSlot[7] = true
ui:emit("ACTIONBAR_SLOT_CHANGED", 7)
ui:emit("UPDATE_BINDINGS")
ui:flushTimers()
assert(overrides["7"] == "FlareUI_ActionBar1Button7:Keybind" and overrides["SHIFT-7"] == "FlareUI_ActionBar1Button7:Keybind")
local writes = cleared
ui:emit("UPDATE_BINDINGS")   -- (fired by the overrides themselves)
ui:flushTimers()
assert(cleared == writes, "no change, nothing written")
flyoutSlot[7] = nil
ui.combat = true
ui:emit("ACTIONBAR_SLOT_CHANGED", 7)
ui:flushTimers()
assert(overrides["7"] and OB.flyoutPending, "waits for the fight to end")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(next(overrides) == nil and cleared == writes + 1 and not OB.flyoutPending)

-- 14. Flyouts open as Blizzard's do: a row up below the middle of the screen, down above; a column left on the
-- right half, right on the left half
h1.left, h1.top = 600, 100
assert(OB.FlyoutDirection(h1, {}) == "UP")
h1.top = 1000
assert(OB.FlyoutDirection(h1, {}) == "DOWN")
h1.top = nil
h4.left, h4.top = 1800, 700
assert(OB.FlyoutDirection(h4, { horizontal = false }) == "LEFT")
local updatesBefore = OB.Buttons("bar4")[1].configUpdates
OB.Layout(OB.BY_KEY.bar4, "Modern")
assert(OB.Buttons("bar4")[1].config.flyoutDirection == "LEFT")
-- (12-16) the direction alone changed: the attribute the library reads, no config rebuild
assert(OB.Buttons("bar4")[1]:GetAttribute("flyoutDirection") == "LEFT")
assert(OB.Buttons("bar4")[1].configUpdates == updatesBefore, "a flyout-only change rebuilds no config")
h4.left = 10
assert(OB.FlyoutDirection(h4, { horizontal = false }) == "RIGHT")

-- 14a. (12-16) a bar switched off last session gets no buttons at login; they are made when it comes on, out of a fight
do
    local char = {}
    local CharDB = ns.CharDB
    ns.CharDB = function() return char end
    local def = OB.BY_KEY.bar7
    local blizz = env[def.blizz]
    local holder = OB.Holder("bar7")
    local kept = OB.buttons.bar7
    def.lazy, OB.buttons.bar7 = true, {}
    holder.actionButtons = OB.buttons.bar7
    blizz.isShownExternal = false
    OB.UpdateVisibility(def)
    assert(char.ownBarsOff.bar7 == true and #OB.Buttons("bar7") == 0, "off: noted for the next login, no buttons")
    blizz.isShownExternal = true
    ui.combat = true
    OB.UpdateVisibility(def)
    assert(#OB.Buttons("bar7") == 0 and OB.visibilityPending, "switched on in a fight: made after it")
    -- (paged while it had no buttons: only Blizzard's hidden ones are on the page)
    ui.combat = false
    OB.ApplyBarPaging(def)
    holder.grid:SetAttribute("flare-page", def.page)
    holder.grid:SetAttribute("state-page", "stale")
    ui.combat = true
    assert(not OB.pending, "(12-17) only which bars show waits, not the whole swap")
    ui.combat = false
    OB.visibilityPending = nil
    OB.UpdateVisibility(def)
    assert(#OB.Buttons("bar7") == 12 and not def.lazy and holder.actionButtons == OB.buttons.bar7, "on: its 12 buttons")
    assert(char.ownBarsOff.bar7 == nil, "and noted on")
    assert(holder.grid:GetAttribute("state-page") ~= "stale", "the page is sent again, as the new buttons have not had it")
    assert(OB.buttons.bar7[1]:GetParent() == holder.grid)
    for _, b in ipairs(kept) do b:Hide() end
    ns.CharDB = CharDB
end

-- 14b. after a cast's animation the swipe goes back to Forever's 0.64, not LibActionButton's solid black
do
    local button = OB.Buttons("bar2")[1]
    local anim = env.CreateFrame("Frame", nil, button)
    local colour
    local saved = button.cooldown
    button.cooldown = { SetSwipeColor = function(_, ...) colour = { ... } end }
    OB.CastAnimDone(anim)
    assert(colour[1] == 0 and colour[4] == 0.64)
    env.ActionButtonCastingAnimFrameMixin = { GetCooldownFrameAlpha = function() return 0.5 end }
    env.COOLDOWN_TYPE_LOSS_OF_CONTROL = 1
    button.cooldown.currentCooldownType = 1
    OB.CastAnimDone(anim)
    assert(colour[1] == 0.17 and colour[4] == 0.5, "loss of control stays dark red")
    env.ActionButtonCastingAnimFrameMixin, env.COOLDOWN_TYPE_LOSS_OF_CONTROL = nil, nil
    button.cooldown = nil
    OB.CastAnimDone(anim)
    button.cooldown = saved
end

-- 15. A new spell flies to our button, not to Blizzard's hidden one
local intro = env.CreateFrame("Frame")
intro.icon = { button = env.ActionButton3 }
local free = env.CreateFrame("Frame")
free.isFree, free.icon = true, { button = env.ActionButton4 }
env.IconIntroTracker.iconList = { intro, free }
env.IconIntroTracker:PushSpellToActionBar()
assert(intro:GetPoint(1) == "CENTER" and select(2, intro:GetPoint(1)) == b1[3] and intro:GetFrameLevel() == b1[3]:GetFrameLevel() + 1)
assert(free:GetPoint(1) == nil, "a finished intro is left alone")

-- an empty slot takes no click, as Blizzard's hidden one; it does when Blizzard would show it
do
    local b = b1[3]
    assert(b:GetAttribute("flare-grid") == true, "Always Show Buttons (on by default) is the grid")
    local function Page() b:Run(b:GetAttribute("OnStateChanged")) end   -- (LibActionButton's page change)
    b:SetAttribute("flare-grid", nil)
    b:SetAttribute("type", "action"); b:SetAttribute("action", 3)
    filled[3] = nil
    Page()
    assert(not b:IsMouseEnabled(), "empty: clicks go through")
    filled[3] = true
    Page()
    assert(b:IsMouseEnabled(), "an action: it takes clicks")
    filled[3] = nil
    Page()
    -- a drag, told by Blizzard's bar 1 even in a fight: every empty slot takes the drop
    ui.combat = true
    env.ActionButton1:SetAttribute("showgrid", 2)
    assert(b:IsMouseEnabled(), "dragging: the empty slot takes the drop")
    env.ActionButton1:SetAttribute("showgrid", 1)   -- (Blizzard's CVar bit alone is no drag)
    assert(not b:IsMouseEnabled())
    -- the page changes in a fight: the snippet still runs
    filled[3] = true
    Page()
    assert(b:IsMouseEnabled())
    filled[3] = nil
    Page()
    OB.RefreshMouse()
    assert(OB.mousePending, "a refresh in a fight waits")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(not OB.mousePending and not b:IsMouseEnabled())
    -- out of a fight the game's drag events do it too
    ui:emit("ACTIONBAR_SHOWGRID")
    assert(b:IsMouseEnabled())
    ui:emit("ACTIONBAR_HIDEGRID")
    assert(not b:IsMouseEnabled())
    -- a pickup out of a fight, the drop in one (unheard out of the secure code): cleared when it ends
    ui:emit("ACTIONBAR_SHOWGRID")
    ui.combat = true
    ui:emit("ACTIONBAR_HIDEGRID")
    assert(b:IsMouseEnabled(), "the drop in a fight is not heard here")
    ui.combat = false
    env.GetCursorInfo = function() return nil end
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(not b:IsMouseEnabled(), "the fight's end clears a drag the cursor no longer holds")
    -- a mouseover macro redraws its slot each time the mouse moves on or off a unit: no pass over the buttons
    -- while the slot holds the same kind, and one a frame when slots fill or empty
    do
        ui:flushTimers()
        local refresh, passes = OB.RefreshMouse, 0
        OB.RefreshMouse = function() passes = passes + 1 return refresh() end
        filled[3] = true
        ui:emit("ACTIONBAR_SLOT_CHANGED", 3)
        ui:emit("ACTIONBAR_SLOT_CHANGED", 4)
        ui:flushTimers()
        assert(passes == 1 and b:IsMouseEnabled(), "filled: one pass, its mouse on")
        for _ = 1, 50 do ui:emit("ACTIONBAR_SLOT_CHANGED", 3) ui:flushTimers() end
        assert(passes == 1 and not OB.flyoutQueued, "redrawn: nothing to do")
        filled[3] = nil
        ui:emit("ACTIONBAR_SLOT_CHANGED", 3)
        ui:flushTimers()
        assert(passes == 2 and not b:IsMouseEnabled(), "emptied: its mouse off")
        ui:emit("ACTIONBAR_SLOT_CHANGED", 0)
        ui:flushTimers()
        assert(passes == 3 and next(OB.slotKinds) == nil, "slot 0: every slot")
        OB.RefreshMouse = refresh
    end
    -- (the state driver double shows nothing: bar 1 shown by hand for the redraw cases below)
    OB.Holder("bar1"):Show()
    -- the same event on the button itself: a macro followed by a macro is drawn again without the secure run
    do
        local button, kinds, oldInfo = OB.Buttons("bar1")[5], {}, env.GetActionInfo
        env.GetActionInfo = function(slot) return kinds[slot] end
        local header, runs, marks = button.header, 0, {}
        local execute, looks = header.Execute, ns.ActionBars.OwnButtonUpdated
        header.Execute = function() runs = runs + 1 end
        ns.ActionBars.OwnButtonUpdated = function(b) marks[#marks + 1] = b.flareSameMacro or false end
        button._state_type, button._state_action, button.redraws = "action", 5, 0
        local function Changed(kind) kinds[5] = kind button:OnActionBarSlotChanged() end
        Changed("macro")
        assert(runs == 1 and marks[1] == false, "a macro put in the slot: the full update")
        for _ = 1, 20 do Changed("macro") end
        assert(runs == 1 and button.redraws == 21 and marks[21] == true, "a mouseover: drawn again, no secure run")
        assert(button.header == header and not button.flareSameMacro, "its header is back")
        Changed(nil)
        assert(runs == 2 and marks[22] == false, "emptied: the full update")
        Changed("macro")
        Changed("spell")
        Changed("spell")
        assert(runs == 5, "a spell: the full update each time")
        kinds[17] = "macro"
        Changed("macro")
        button._state_action = 17
        button:OnActionBarSlotChanged()
        assert(runs == 7, "another page's macro: the full update")
        -- an error in the redraw is reported and leaves the header in place
        local reported
        local oldHandler = env.geterrorhandler
        env.geterrorhandler = function() return function(e) reported = e end end
        ns.ActionBars.OwnButtonUpdated = function() error("redraw") end
        button:OnActionBarSlotChanged()
        assert(reported and reported:find("redraw") and button.header == header and not button.flareSameMacro)
        env.geterrorhandler = oldHandler
        header.Execute, ns.ActionBars.OwnButtonUpdated, env.GetActionInfo = execute, looks, oldInfo
        button._state_type, button._state_action, button.flareMacroSlot = nil, nil, nil
    end
    -- a mouseover macro over a crowd: the first redraw of a sweep in full at once; the rest draw only the icon, the
    -- count and the cooldown; one full redraw when the mouse rests, and one each REDRAW_MAX while it keeps sweeping;
    -- another macro in the slot is drawn in full at once
    do
        local button, oldInfo, oldTexture, id, texture = OB.Buttons("bar1")[6], env.GetActionInfo, env.GetActionTexture, 17962, 136197
        env.GetActionInfo = function(slot) if slot == 6 then return "macro", id, "spell" end end
        env.GetActionTexture = function() return texture end
        local looks, dim = ns.ActionBars.OwnButtonUpdated, ns.ActionBars.OnUpdateCooldown
        local dims, cooldowns, icon = 0, 0, button.icon
        ns.ActionBars.OwnButtonUpdated = function() end
        ns.ActionBars.OnUpdateCooldown = function() dims = dims + 1 end
        button.icon = button:CreateTexture()
        button.UpdateAlpha = function() cooldowns = cooldowns + 1 end
        local oldTime = ui.time
        ui.time = 500
        ui:flushTimers()
        button._state_type, button._state_action, button.redraws = "action", 6, 0
        local function Hover(step) ui.time = ui.time + (step or 0.01) button:OnActionBarSlotChanged() end
        Hover()                                -- put in the slot
        Hover()                                -- first seen as the same macro
        Hover()                                -- the first redraw of a sweep: in full at once
        assert(button.redraws == 3, "the first redraws go in full")
        texture = 135924
        for _ = 1, 10 do Hover() end
        assert(button.redraws == 3 and cooldowns == 1 and dims == 1, "the rest: icon, count and cooldown, once per new icon")
        assert(button.icon:GetTexture() == 135924, "the icon follows the macro's spell at once")
        texture = 136197
        Hover()
        assert(cooldowns == 2 and button.icon:GetTexture() == 136197, "the macro switched spells: drawn again")
        assert(OB.Sweeping(), "a light redraw just now: the mouse is sweeping")
        assert(#ui.timers == 1 and button.flareRedrawQueued, "one full redraw queued, not one per event")
        ui.time = ui.time + OB.REDRAW_GAP
        ui:flushTimers()
        assert(button.redraws == 4 and not button.flareRedrawQueued and not button.flareStormStart, "resting: one full redraw")
        -- 2.95 s of sweeping, an event every 0.05 s: one full redraw to start, then one at 1 s and at 2 s
        for _ = 1, 60 do Hover(0.05) ui:flushTimers() end
        assert(button.redraws == 7, "sweeping: a full redraw each REDRAW_MAX, got " .. button.redraws)
        ui.time = ui.time + OB.REDRAW_GAP
        ui:flushTimers()
        assert(button.redraws == 8 and not button.flareStormStart, "and one when the mouse rests")
        id = 585
        Hover()
        Hover()
        assert(button.redraws == 10, "another macro in the slot: drawn in full at once")
        -- (12-17, D1) a bar out of sight: no redraw of any kind; the queued full one is dropped too
        Hover() Hover()
        assert(button.flareRedrawQueued, "a full redraw queued")
        local redraws, lights = button.redraws, cooldowns
        OB.Holder("bar1"):Hide()
        texture = 135924   -- (a light redraw would draw this)
        for _ = 1, 10 do Hover() end
        assert(button.redraws == redraws and cooldowns == lights, "hidden: not drawn at all")
        ui.time = ui.time + OB.REDRAW_GAP
        ui:flushTimers()
        assert(button.redraws == redraws and not button.flareStormStart, "hidden: the queued full redraw dropped")
        -- (a full redraw, as the library's OnShow does, forgets the last light icon: the next light one draws)
        OB.Holder("bar1"):Show()
        button.flareLightTexture = 136197
        LAB.callbacks.OnButtonUpdate[2](nil, button)
        assert(button.flareLightTexture == nil, "drawn in full: the light icon forgotten")
        ns.ActionBars.OwnButtonUpdated, ns.ActionBars.OnUpdateCooldown = looks, dim
        env.GetActionInfo, env.GetActionTexture, ui.time, button.icon, button.UpdateAlpha = oldInfo, oldTexture, oldTime, icon, nil
        button._state_type, button._state_action, button.flareMacroSlot, button.flareStormStart = nil, nil, nil, nil
    end
    OB.Holder("bar1"):Hide()
    -- the library's own events: a slot change goes only to that slot's buttons; cooldown passes while the mouse
    -- sweeps come at most each COOLDOWN_GAP, with one more after the last; a newer library's handler is left alone
    do
        local frame, passes, slots = env.CreateFrame("Frame"), {}, {}
        frame:SetScript("OnEvent", function(_, event, arg1) passes[#passes + 1] = event .. ":" .. tostring(arg1) end)
        local function Btn(slot)
            local b = { _state_type = "action", _state_action = slot }
            function b:OnActionBarSlotChanged() slots[#slots + 1] = slot end
            return b
        end
        local five, alsoFive, six = Btn(5), Btn(5), Btn(6)
        local lib = { eventFrame = frame, buttonsByAction = { [5] = { [five] = true, [alsoFive] = true }, [6] = { [six] = true } } }
        OB.WrapLibraryEvents(lib)
        local wrapped = frame:GetScript("OnEvent")
        OB.WrapLibraryEvents(lib)
        assert(frame:GetScript("OnEvent") == wrapped, "wrapped once")
        wrapped(frame, "ACTIONBAR_SLOT_CHANGED", 5)
        assert(#slots == 2 and slots[1] == 5 and slots[2] == 5 and #passes == 0, "slot 5: its two buttons, no walk over all")
        wrapped(frame, "ACTIONBAR_SLOT_CHANGED", 0)
        assert(#passes == 1 and passes[1] == "ACTIONBAR_SLOT_CHANGED:0", "slot 0: the library's own walk")
        local oldTime = ui.time
        ui.time, OB.lastLight, OB.cooldownAt = 900, nil, nil
        ui:flushTimers()
        -- (12-17, player log: 3 ms a pass) every cooldown event, in a fight or not: one pass each COOLDOWN_GAP
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(#passes == 2, "the first goes at once")
        for _ = 1, 5 do ui.time = ui.time + 0.01 wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN") end
        assert(#passes == 2 and OB.cooldownQueued and #ui.timers == 1, "the rest wait for one pass")
        ui.time = ui.time + OB.COOLDOWN_GAP
        ui:flushTimers()
        assert(#passes == 3 and passes[3] == "ACTIONBAR_UPDATE_COOLDOWN:nil" and not OB.cooldownQueued, "and one after the last")
        -- the player's own cast: its cooldown event goes at once (the global cooldown shows in the same frame)
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(#passes == 3, "within the gap: waits")
        ui:emit("UNIT_SPELLCAST_SENT", "player")
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(#passes == 4 and not OB.castOpen, "after a cast: at once")
        ui.time = ui.time + OB.COOLDOWN_GAP
        ui:flushTimers()
        -- (12-17, C5) the pass the cast let through drew what the waiting one would: it is dropped
        assert(#passes == 4 and not OB.cooldownQueued, "the waiting pass dropped: no event since the last pass")
        -- an event after that pass, within its gap: the waiting pass still comes
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        ui.time = ui.time + OB.COOLDOWN_GAP
        ui:flushTimers()
        assert(#passes == 5, "the one that waited still comes")
        -- (12-17, C6) the cast comes after its cooldown event, in the same frame: that event waits for its turn,
        -- and the cast draws it in the next frame, not a gap later
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(#passes == 6, "out of the gap: at once")
        ui.time = ui.time + 0.01
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(#passes == 6 and OB.cooldownQueued, "the global cooldown's event, before the cast: waits")
        ui:emit("UNIT_SPELLCAST_SENT", "player")
        local due
        for _, t in ipairs(ui.timers) do if t.callback == OB.KickCooldown then due = true end end
        assert(due, "the cast moves the waiting pass to the next frame (a timer of 0)")
        ui:flushTimers()
        assert(#passes == 7, "drawn in the next frame")
        ui.time = ui.time + OB.COOLDOWN_GAP
        ui:flushTimers()
        assert(#passes == 7, "and not again a gap later")
        OB.castOpen = nil
        wrapped(frame, "SPELL_UPDATE_COOLDOWN")
        assert(#passes == 8, "other events pass")
        OB.cooldownAt = nil
        -- (12-16 audit) FlareUI's cooldown pass rides on the library's: after it, over its filled buttons only
        -- (12-17, D3) the library's walk is ours: its cooldown read on each filled button but our hidden ones, and
        -- FlareUI's dim in the same walk
        local AB, dims, keyed, reads = ns.ActionBars, {}, {}, {}
        local oldDim, oldKeys = AB.OnUpdateCooldown, AB.UpdateHotkeyText
        AB.OnUpdateCooldown = function(button) dims[#dims + 1] = button end
        AB.UpdateHotkeyText = function(button) keyed[#keyed + 1] = button end
        local function Filled(name, bar, visible)
            local fb = { name = name, flareBar = bar }
            function fb:IsVisible() return visible end
            function fb:UpdateAlpha() reads[#reads + 1] = name end
            return fb
        end
        -- (bars with no holder of ours: the game's IsVisible answers; the holders' own flag is tested below)
        local shownOwn, hiddenOwn, other = Filled("shown", "barA", true), Filled("hidden", "barB", false), Filled("other", nil, false)
        lib.actionButtons = { [shownOwn] = true, [hiddenOwn] = true, [other] = true }
        OB.lastLight = nil
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        table.sort(reads)
        assert(#passes == 8, "the library's own walk does not run as well")
        assert(#reads == 2 and reads[1] == "other" and reads[2] == "shown", "a hidden own button waits for its OnShow")
        assert(#dims == 1 and dims[1] == shownOwn, "FlareUI's dim in the same walk, on own buttons in sight")
        local tipped
        shownOwn.UpdateTooltip = function() tipped = true end
        env.GameTooltip.owner = shownOwn
        OB.cooldownAt = nil
        wrapped(frame, "ACTIONBAR_UPDATE_COOLDOWN")
        assert(tipped, "the tooltip of the button under the mouse, as the library does")
        env.GameTooltip.owner = nil
        assert(OB.CooldownWrapped(), "ActionBars.lua's own cooldown frame stands down")
        -- the usable answers of ACTION_USABLE_CHANGED reach FlareUI's colour hook while the library paints
        local seen
        frame.flareWrapped = nil
        frame:SetScript("OnEvent", function(_, event) seen = { OB.UsableFor(5) } passes[#passes + 1] = event end)
        OB.WrapLibraryEvents(lib)
        frame:GetScript("OnEvent")(frame, "ACTION_USABLE_CHANGED", { { slot = 5, usable = false, noMana = true } })
        assert(seen[1] == false and seen[2] == true, "the event's answer, not asked again")
        assert(OB.UsableFor(5) == nil, "only while the library paints")
        -- (12-17, D3) a slot only a hidden own button holds is left out; none left: the library is not called
        local got
        frame.flareWrapped = nil
        frame:SetScript("OnEvent", function(_, event, changes)
            got = {}
            for _, c in ipairs(type(changes) == "table" and changes or {}) do got[#got + 1] = c.slot end
            passes[#passes + 1] = event
        end)
        OB.WrapLibraryEvents(lib)
        lib.buttonsByAction[7] = { [hiddenOwn] = true }
        local before = #passes
        frame:GetScript("OnEvent")(frame, "ACTION_USABLE_CHANGED", { { slot = 7, usable = true, noMana = false } })
        assert(#passes == before, "only hidden: no pass")
        frame:GetScript("OnEvent")(frame, "ACTION_USABLE_CHANGED",
            { { slot = 7, usable = true, noMana = false }, { slot = 5, usable = true, noMana = false } })
        assert(#got == 1 and got[1] == 5, "slot 5 kept, slot 7 left out")
        lib.buttonsByAction[7] = nil
        -- a binding change: the raw keys the library just wrote get FlareUI's text in the same frame
        frame:GetScript("OnEvent")(frame, "UPDATE_BINDINGS")
        assert(#keyed > 0 and keyed[1].fuiKeysDone == nil, "keys again, at once")
        AB.OnUpdateCooldown, AB.UpdateHotkeyText = oldDim, oldKeys
        frame:SetScript("OnEvent", function() end)   -- (a newer copy of the library sets its handler again)
        assert(frame:GetScript("OnEvent") ~= wrapped)
        assert(not OB.CooldownWrapped(), "replaced: the fallback frame takes over")
        -- (12-16, A8) a spell's icon changed: only the buttons holding that spell update; no spell named: all, as before
        do
            local updates = {}
            local function SpellBtn(id)
                local b = { _state_type = "spell", _state_action = id }
                function b:UpdateAction(force) updates[#updates + 1] = id end
                return b
            end
            local fire, frost = SpellBtn(133), SpellBtn(116)
            local item = { _state_type = "item", _state_action = 6948, UpdateAction = function() updates[#updates + 1] = "item" end }
            lib.activeButtons = { [fire] = true, [frost] = true, [item] = true }
            local before = #passes
            frame.flareWrapped = nil
            frame:SetScript("OnEvent", function(_, event) passes[#passes + 1] = event end)
            OB.WrapLibraryEvents(lib)
            frame:GetScript("OnEvent")(frame, "SPELL_UPDATE_ICON", 133)
            assert(#updates == 1 and updates[1] == 133 and #passes == before, "only Fireball's button, not the library's pass")
            frame:GetScript("OnEvent")(frame, "SPELL_UPDATE_ICON")
            assert(#passes == before + 1, "no spell named: the library updates all")
            lib.activeButtons = nil
        end
        -- (12-16, A1) Blizzard's event frames: the parked buttons leave the per-action list (and stay off it); the
        -- per-button frame's busy events go off, the cooldown and form ones back while the extra button shows
        do
            local parkedA, parkedB, extraBtn = { name = "A" }, { name = "B" }, { name = "extra" }
            local saved = { ns.ActionBars.IsParkedTwin, env.ActionBarActionEventsFrame, env.ActionBarButtonEventsFrame,
                env.ExtraActionBarFrame, env.OverrideActionBar, env.UnitClass, env.hooksecurefunc }
            local asked = {}
            ns.ActionBars.IsParkedTwin = function(f) asked[f] = true return f == parkedA or f == parkedB end
            local actionFrame = { frames = { [parkedA] = parkedA, [extraBtn] = extraBtn } }
            function actionFrame:RegisterFrame(f) self.frames[f] = f end
            local hooks = {}
            env.hooksecurefunc = function(t, name, fn)
                local orig = t[name]
                t[name] = function(...) orig(...) fn(...) end
                hooks[#hooks + 1] = name
            end
            local registered = { ACTIONBAR_SLOT_CHANGED = true, PLAYER_ENTERING_WORLD = true, UPDATE_BINDINGS = true,
                ACTIONBAR_UPDATE_COOLDOWN = true, UPDATE_SHAPESHIFT_FORM = true, UNIT_AURA = true, PET_BAR_UPDATE = true }
            local buttonFrame = {
                RegisterEvent = function(_, e) registered[e] = true end,
                UnregisterEvent = function(_, e) registered[e] = nil end,
            }
            local scripts, extraShown = {}, false
            local extraBar = {
                IsShown = function() return extraShown end,
                HookScript = function(_, script, fn) scripts[script] = fn end,
            }
            env.ActionBarActionEventsFrame, env.ActionBarButtonEventsFrame = actionFrame, buttonFrame
            env.ExtraActionBarFrame, env.OverrideActionBar = extraBar, nil
            env.UnitClass = function() return "Mage", "MAGE" end
            OB.twinsQuiet, OB.twinFrame, OB.twinEventsOn = nil, nil, nil
            OB.QuietTwins()
            assert(actionFrame.frames[parkedA] == nil and actionFrame.frames[extraBtn] == extraBtn, "parked off, extra kept")
            -- (12-17, D4) every bar's Blizzard buttons asked once at the swap: the hooks then know them by one lookup
            assert(asked[env.ActionButton1] and asked[env.MultiBar7Button12], "bars 1-8's buttons noted at the swap")
            actionFrame:RegisterFrame(parkedB)
            assert(actionFrame.frames[parkedB] == nil, "a slot change adding one back: off again")
            actionFrame:RegisterFrame(extraBtn)
            assert(actionFrame.frames[extraBtn] == extraBtn)
            assert(registered.ACTIONBAR_SLOT_CHANGED and registered.PLAYER_ENTERING_WORLD and registered.UPDATE_BINDINGS,
                "key presses and key text keep their events")
            assert(not registered.UNIT_AURA and not registered.PET_BAR_UPDATE, "the busy events off")
            -- (12-16) the cooldown and form events stay Blizzard's own: registered by us, every button on the list
            -- updated tainted and the vehicle bar was refused a protected call. Nothing re-registers them.
            local calls = 0
            buttonFrame.RegisterEvent = function() calls = calls + 1 end
            assert(registered.ACTIONBAR_UPDATE_COOLDOWN and registered.UPDATE_SHAPESHIFT_FORM, "the vehicle bar's events kept")
            extraShown = true
            if scripts.OnShow then scripts.OnShow() end
            assert(calls == 0 and scripts.OnShow == nil, "no registration of ours when the vehicle or extra bar shows")
            extraShown = false
            OB.QuietTwins()
            assert(#hooks == 1, "once a session")
            -- a shaman: the per-button frame untouched (the totem bar is Blizzard's)
            registered.ACTIONBAR_UPDATE_COOLDOWN = true
            OB.twinsQuiet, OB.twinFrame, OB.twinEventsOn = nil, nil, nil
            env.UnitClass = function() return "Shaman", "SHAMAN" end
            OB.QuietTwins()
            assert(registered.ACTIONBAR_UPDATE_COOLDOWN and registered.UNIT_AURA == nil, "shaman: nothing more turned off")
            ns.ActionBars.IsParkedTwin, env.ActionBarActionEventsFrame, env.ActionBarButtonEventsFrame,
                env.ExtraActionBarFrame, env.OverrideActionBar, env.UnitClass, env.hooksecurefunc = unpack(saved, 1, 7)
            OB.twinFrame = nil
        end
        -- (12-16, A2) a hidden Blizzard button turns its slot's range check off: back on for a slot an own button shows
        do
            local states = {}
            env.C_ActionBar.EnableActionRangeCheck = function(s, on) states[#states + 1] = { s, on } end
            five.flareBar = "bar1"
            local fiveShown = true
            function five:IsVisible() return fiveShown end
            OB.rangeKept = nil
            OB.KeepRangeChecks(lib)
            env.C_ActionBar.EnableActionRangeCheck(5, false)
            assert(#states == 2 and states[2][1] == 5 and states[2][2] == true, "ours shows slot 5: on again")
            env.C_ActionBar.EnableActionRangeCheck(6, false)
            assert(#states == 3, "slot 6 has no own button: left off")
            env.C_ActionBar.EnableActionRangeCheck(9, false)
            assert(#states == 4, "no buttons at all: left off")
            env.C_ActionBar.EnableActionRangeCheck, five.flareBar = nil, nil
        end
        -- (12-17 pass 2) the library's other events, through a fresh wrap
        do
            local f2, got = env.CreateFrame("Frame"), {}
            f2:SetScript("OnEvent", function(_, event, arg1) got[#got + 1] = { event, arg1 } end)
            local reads = 0
            local function Own(slot, shown)
                local b = { _state_type = "action", _state_action = slot, flareBar = shown and "barA" or "barB",
                    Count = { SetText = function(self, t) self.text = t end } }
                function b:IsVisible() return shown end
                function b:UpdateAlpha() reads = reads + 1 end
                function b:GetDisplayCount() return "3" end
                function b:UpdateAction(force) self.updated = (self.updated or 0) + 1 end
                return b
            end
            local seen, unseen = Own(1, true), Own(2, false)
            local lib2 = { eventFrame = f2, buttonsByAction = {}, actionButtons = { [seen] = true, [unseen] = true },
                activeButtons = { [seen] = true, [unseen] = true }, buttonRegistry = { [seen] = true, [unseen] = true },
                nonActionButtons = {} }
            OB.WrapLibraryEvents(lib2)
            local h = f2:GetScript("OnEvent")
            local AB, oldWatched, oldDim = ns.ActionBars, ns.ActionBars.CooldownWatched, ns.ActionBars.OnUpdateCooldown
            local dims = 0
            AB.OnUpdateCooldown = function() dims = dims + 1 end
            -- C7: whether the dim / Flash When Ready / Fake Cooldown Manager is on, asked once a pass
            local asked = 0
            AB.CooldownWatched = function() asked = asked + 1 return false end
            local oldLoC = env.C_LossOfControl
            local locCount = 0
            env.C_LossOfControl = { GetActiveLossOfControlDataCount = function() return locCount end }
            OB.cdLive, OB.cooldownAt, OB.castOpen, OB.cooldownQueued = nil, nil, nil, nil
            ui.time = 2000
            h(f2, "ACTIONBAR_UPDATE_COOLDOWN")
            assert(reads == 1 and asked == 1 and dims == 0, "one read in sight, asked once, no dim with all off")
            seen.FlareUI_OnCD = true
            OB.cooldownAt, OB.cdLive = nil, nil
            h(f2, "ACTIONBAR_UPDATE_COOLDOWN")
            assert(dims == 1, "a button still dimmed: its dim ends even with the options off")
            seen.FlareUI_OnCD = nil
            -- C3: the pass found nothing of ours running and no loss of control: asleep after the wake window
            assert(OB.cdLive == false and OB.locOn == false, "nothing running")
            ui.time = ui.time + OB.CD_AWAKE + 1
            OB.cooldownAt = nil
            local before = reads
            h(f2, "ACTIONBAR_UPDATE_COOLDOWN")
            assert(reads == before and #ui.timers == 0, "asleep: the heartbeat draws nothing")
            h(f2, "PLAYER_EQUIPMENT_CHANGED")
            h(f2, "ACTIONBAR_UPDATE_COOLDOWN")
            assert(reads == before + 1, "gear changed: awake")
            -- a cooldown read running keeps it awake (OB.CooldownInfo)
            local cdActive = true
            local oldCD = env.C_ActionBar.GetActionCooldown
            env.C_ActionBar.GetActionCooldown = function() return { isActive = cdActive } end
            OB.CooldownInfo(seen)
            assert(OB.cdLive == true and seen.flareCDActive == true and seen.flareCDStamp == OB.cdStamp)
            cdActive = false
            OB.cdLive = false
            OB.CooldownInfo(seen)
            assert(OB.cdLive == false and seen.flareCDActive == false)
            -- C1: no duration object asked for a stopped cooldown (the library clears it on nil)
            local durations = 0
            env.C_ActionBar.GetActionCooldownDuration = function() durations = durations + 1 return {} end
            assert(OB.CooldownDuration(seen) == nil and durations == 0, "stopped: no duration read")
            cdActive = true
            OB.CooldownInfo(seen)
            assert(OB.CooldownDuration(seen) ~= nil and durations == 1, "running: read")
            -- another addon's button: its cooldowns are not ours to know, the pass stays awake
            local foreign = { _state_type = "action", _state_action = 3, UpdateAlpha = function() reads = reads + 1 end }
            lib2.actionButtons[foreign] = true
            cdActive = false
            OB.cooldownAt = nil
            ui.time = ui.time + OB.CD_AWAKE + 1
            h(f2, "ACTIONBAR_UPDATE_COOLDOWN")
            assert(OB.cdLive == true, "a foreign button keeps it awake")
            lib2.actionButtons[foreign] = nil
            env.C_ActionBar.GetActionCooldown, env.C_ActionBar.GetActionCooldownDuration = oldCD, nil
            -- C1: charges: a slot with one charge or none is not asked again until redrawn or the spellbook changes
            local charges, oldCharges = 0, env.C_ActionBar.GetActionCharges
            env.C_ActionBar.GetActionCharges = function() charges = charges + 1 return { isActive = false, maxCharges = 1 } end
            OB.ForgetCharges(seen)
            OB.ChargeInfo(seen) OB.ChargeInfo(seen)
            assert(charges == 1 and OB.ChargeInfo(seen) == nil, "one charge: asked once")
            OB.ForgetCharges(seen)
            OB.ChargeInfo(seen)
            assert(charges == 2, "redrawn: asked again")
            h(f2, "SPELLS_CHANGED")
            OB.ChargeInfo(seen)
            assert(charges == 3, "the spellbook changed: asked again")
            env.C_ActionBar.GetActionCharges = function() charges = charges + 1 return { isActive = false, maxCharges = 2 } end
            OB.ForgetCharges(seen)
            OB.ChargeInfo(seen) OB.ChargeInfo(seen)
            assert(charges == 5, "two charges: asked each time")
            env.C_ActionBar.GetActionCharges = oldCharges
            -- C1/C4: loss of control read only while one is on the player; its events go through the capped pass
            local locReads, oldLoCInfo = 0, env.C_ActionBar.GetActionLossOfControlCooldownInfo
            env.C_ActionBar.GetActionLossOfControlCooldownInfo = function() locReads = locReads + 1 return { isActive = true } end
            OB.ReadLoC()
            assert(OB.LossOfControl(seen) == nil and locReads == 0, "no loss of control: not read")
            locCount = 1
            OB.cooldownAt, OB.cdLive = nil, false
            local gotBefore, readsBefore = #got, reads
            h(f2, "LOSS_OF_CONTROL_ADDED")
            assert(#got == gotBefore and reads == readsBefore + 1, "the library's uncapped walk replaced by one pass in sight")
            assert(OB.locOn and OB.cdLive, "a stun keeps the pass awake")
            assert(OB.LossOfControl(seen).isActive and locReads == 1)
            h(f2, "LOSS_OF_CONTROL_UPDATE")
            assert(#ui.timers == 1 and OB.cooldownQueued, "within the gap: waits, as the cooldown event does")
            ui:flushTimers()
            locCount = 0
            env.C_ActionBar.GetActionLossOfControlCooldownInfo = oldLoCInfo
            -- C1/C6 kick and C5 drop are tested above; P1: the pet's auras and flags, with no pet buttons in the library
            gotBefore = #got
            h(f2, "UNIT_AURA", "pet")
            h(f2, "UNIT_FLAGS", "pet")
            assert(#got == gotBefore, "no pet buttons: dropped")
            lib2.nonActionButtons[{}] = true
            h(f2, "UNIT_AURA", "pet")
            assert(#got == gotBefore + 1, "a pet button in the library: passed on")
            lib2.nonActionButtons = {}
            -- P2: a cast hides a ground-target circle only once one is up
            gotBefore = #got
            h(f2, "UNIT_SPELLCAST_SENT", "player")
            h(f2, "UNIT_SPELLCAST_FAILED", "player")
            assert(#got == gotBefore, "no circle up: nothing to hide")
            local circle = { shown = false, IsShown = function(self) return self.shown end }
            seen.TargetReticleAnimFrame = circle
            h(f2, "UNIT_SPELLCAST_RETICLE_TARGET", "player")
            circle.shown = true
            assert(#got == gotBefore + 1 and OB.reticleLive, "a circle up")
            h(f2, "UNIT_SPELLCAST_FAILED", "player")
            assert(#got == gotBefore + 2 and OB.reticleLive, "passed on: still up")
            circle.shown = false
            h(f2, "UNIT_SPELLCAST_RETICLE_CLEAR", "player")
            assert(#got == gotBefore + 3 and not OB.reticleLive, "passed on, and down now")
            h(f2, "UNIT_SPELLCAST_SENT", "player")
            assert(#got == gotBefore + 3)
            seen.TargetReticleAnimFrame = nil
            -- P3: charges once a frame, the buttons in sight
            gotBefore = #got
            h(f2, "SPELL_UPDATE_CHARGES")
            unseen.Count.text = nil
            seen.Count.text = nil
            h(f2, "SPELL_UPDATE_CHARGES")
            assert(#got == gotBefore and seen.Count.text == nil, "the same frame: once")
            ui.time = ui.time + 0.01
            h(f2, "SPELL_UPDATE_CHARGES")
            assert(seen.Count.text == "3" and unseen.Count.text == nil, "next frame: in sight only")
            -- P4: a vehicle's bar or a loading screen: the buttons in sight redrawn now
            h(f2, "UPDATE_VEHICLE_ACTIONBAR")
            h(f2, "PLAYER_ENTERING_WORLD")
            assert(seen.updated == 2 and unseen.updated == nil and #got == gotBefore, "in sight only")
            -- P5: mounting: the usable tint through the library's slot path, for slots in sight only
            local last
            f2.flareWrapped = nil
            f2:SetScript("OnEvent", function(_, event, list)
                last = { event = event, n = type(list) == "table" and #list or 0, slot = type(list) == "table" and list[1] and list[1].slot }
            end)
            OB.WrapLibraryEvents(lib2)
            h = f2:GetScript("OnEvent")
            h(f2, "PLAYER_MOUNT_DISPLAY_CHANGED")
            assert(last.event == "ACTION_USABLE_CHANGED" and last.n == 1 and last.slot == 1, "slot 1 only")
            lib2.activeButtons[{ _state_type = "item" }] = true
            h(f2, "PLAYER_MOUNT_DISPLAY_CHANGED")
            assert(last.event == "PLAYER_MOUNT_DISPLAY_CHANGED", "another kind of button: the library's own walk")
            AB.CooldownWatched, AB.OnUpdateCooldown, env.C_LossOfControl = oldWatched, oldDim, oldLoC
            OB.cdLive, OB.locOn, OB.reticleLive = nil, true, nil
        end
        -- V1: a bar's buttons are in sight by its holder's flag, from its show and hide
        do
            local holder = OB.Holder("bar3")
            local button = OB.Buttons("bar3")[1]
            holder:Hide()
            assert(holder.flareShown == false and not OB.InSight(button))
            holder:Show()
            assert(holder.flareShown == true and OB.InSight(button))
            holder:Hide()
        end
        -- A1: the drag's secure run only on a change
        do
            local runs, execute = 0, OB.mouseControl.Execute
            OB.mouseControl.Execute = function(...) runs = runs + 1 return execute(...) end
            OB.dragOn, OB.dragFought = nil, nil
            OB.SetDrag(true) OB.SetDrag(true)
            assert(runs == 1, "the same drag: once")
            ui.combat = true
            OB.SetDrag(false)
            assert(runs == 1 and OB.dragFought, "in a fight: noted")
            ui.combat = false
            OB.SetDrag(true)
            assert(runs == 2, "after the fight: set again even when the same")
            OB.SetDrag(false)
            assert(runs == 3)
            OB.mouseControl.Execute = execute
        end
        -- A6: flyout keys with no table per button
        do
            local want = {}
            OB.AddFlyoutKeys(want, "Btn", "A", "SHIFT-B")
            OB.AddFlyoutKeys(want, "Btn2")
            assert(#want == 2 and want[1] == "A\tBtn" and want[2] == "SHIFT-B\tBtn")
        end
        ui.time, OB.lastLight, OB.cooldownAt = oldTime, nil, nil
    end
    -- Quick Keybind Mode and Always Show Buttons: empty slots take clicks
    b:SetAttribute("flare-bind", true); OB.RefreshMouse()
    assert(b:IsMouseEnabled(), "Quick Keybind Mode binds empty slots")
    b:SetAttribute("flare-bind", nil); OB.RefreshMouse()
    assert(not b:IsMouseEnabled())
    -- a faded bar (Visibility.lua) takes none, then the rule again
    filled[3] = true
    b:flareSetFaded(true)
    assert(not b:IsMouseEnabled(), "faded: no clicks")
    b:flareSetFaded(false)
    assert(b:IsMouseEnabled(), "back with its action")
    filled[3] = nil
    -- the Fake Cooldown Manager's refresh turned every slot's mouse back on: it goes through the rule now
    b:flareSetClickThrough(false)
    assert(not b:IsMouseEnabled(), "not click-through: the empty slot still takes none")
    filled[3] = true
    b:flareSetClickThrough(true)
    assert(not b:IsMouseEnabled(), "click-through: no clicks, action or not")
    b:flareSetClickThrough(false)
    assert(b:IsMouseEnabled(), "back with its action")
    filled[3] = nil
    b:flareSetClickThrough(false)
    -- the layout puts Always Show Buttons back
    OB.LayoutAll()
    assert(b:GetAttribute("flare-grid") == true and b:IsMouseEnabled())
end
-- (12-17, D2) Visibility > Never hides an own bar by its driver, not only to alpha 0; Edit Mode still shows it,
-- Mouseover keeps it shown (faded)
do
    local h4, def = OB.Holder("bar4"), OB.BY_KEY.bar4
    local never = {}
    ns.Visibility.OwnBarNever = function(key) return never[key] == true end
    OB.UpdateVisibility(def)
    assert(h4.drivers.visibility == "[petbattle][vehicleui][overridebar] hide; show", "Always: shown")
    never.bar4 = true
    OB.UpdateVisibility(def)
    assert(h4.drivers.visibility == "hide", "Never: hidden outright")
    OB.editing = true
    OB.UpdateVisibility(def)
    assert(h4.drivers.visibility == "show", "Edit Mode: shown, to be found")
    OB.editing = false
    ui.combat = true
    never.bar4 = nil
    OB.UpdateVisibility(def)
    assert(h4.drivers.visibility == "show" and OB.visibilityPending and not OB.pending, "in a fight: after it")
    -- (12-17, player log) after the fight only which bars show is redone, not the whole swap (~30 ms)
    local activate, activated = OB.Activate, 0
    OB.Activate = function(...) activated = activated + 1 return activate(...) end
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(activated == 0 and not OB.visibilityPending, "no swap after the fight")
    assert(h4.drivers.visibility == "[petbattle][vehicleui][overridebar] hide; show", "the bar back")
    -- paging asked for in a fight: only the paging after it
    local paging, paged = OB.ApplyPaging, 0
    OB.ApplyPaging = function() paged = paged + 1 end
    OB.pagingPending = true
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(activated == 0 and paged == 1, "paging only")
    OB.ApplyPaging, OB.Activate, OB.pagingPending = paging, activate, nil
    ns.Visibility.OwnBarNever = nil
end
-- (12-17) a bar going out of sight or back in sight never switches range checks itself: the game counts those
-- calls per slot, and unbalanced addon calls broke that count (a client crash in another addon)
do
    local h4 = OB.Holder("bar4")
    local states = {}
    local saved = env.C_ActionBar.EnableActionRangeCheck
    env.C_ActionBar.EnableActionRangeCheck = function(s, on) states[#states + 1] = { s, on } end
    h4:Show()
    h4:Hide()
    h4:Show()
    h4:Hide()
    assert(#states == 0, "no range calls from showing or hiding a bar")
    env.C_ActionBar.EnableActionRangeCheck = saved
end
-- (12-16) every bar laid out: one secure mouse run, not one a bar
do
    local refresh, passes = OB.RefreshMouse, 0
    OB.RefreshMouse = function() passes = passes + 1 return refresh() end
    OB.LayoutAll()
    OB.RefreshMouse = refresh
    assert(passes == 1 and not OB.layingAll, "LayoutAll: one mouse run, got " .. passes)
end
-- (12-16, Phenra) a key's release goes to the slot its press used, though the press paged the bar (Bear Form)
do
    local pre = assert(loadstring("local self, button, down = ...\n" .. OB.CLICK_PRE))
    local post = assert(loadstring("local self, message, button, down = ...\n" .. OB.CLICK_POST))
    local attrs = { action = 1 }
    local b = { GetAttribute = function(_, k) return attrs[k] end, SetAttribute = function(_, k, v) attrs[k] = v end }
    assert(pre(b, "Keybind", true) == nil and attrs["flare-pressed"] == 1, "the press keeps its slot")
    attrs.action = 97   -- (Bear Form paged bar 1 to the bear page)
    local newButton, message = pre(b, "Keybind", false)
    assert(newButton == nil and message == "lent" and attrs["*action1"] == 1 and attrs["flare-pressed"] == nil,
        "the release names the pressed slot")
    post(b, message, "LeftButton", false)
    assert(attrs["*action1"] == nil, "and gives it back")
    -- no page change, a mouse click, Quick Keybind: nothing lent
    pre(b, "Keybind", true)
    assert(select(2, pre(b, "Keybind", false)) == nil and attrs["*action1"] == nil)
    assert(pre(b, "LeftButton", true) == nil and attrs["flare-pressed"] == nil)
    attrs["flare-quickbind"] = true
    assert(pre(b, "Keybind", true) == false)
end
print("PASS: own action bars: switch, grid, build, per-layout copy, Edit Mode rows, paging, visibility, presses, gryphons, lock, flyout keys, quick keybind, glows, intros")
