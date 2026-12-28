local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = {
    enabled = true, combatTimer = true, threatTankLead = true, threatPullFlash = true, threatPullLine = true,
    threatValueDisplay = "both", resetOnInstance = true, resetOnGroupLeave = true,
    barTexture = "Custom", barFont = { size = 13 }, headerFont = { size = 14, flags = "NONE" },
}
local saved, resetCount = {}, 0
local visibility = { wanted = true }
local function applyFont(frame, ...) frame:SetFont(...) end
local ns = {
    Dialogs = {}, ShowDialog = function() end,
    modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { damagemeter = db } }, ShortNumber = tostring, THREAT_MAX = 999,
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.4, a = 1 },
    BorderEdgeSize = function(_, size) return size end,
    BronzeIcon = {
        Apply = function(texture, file) texture:SetTexture(file) end,
        Paint = function(texture, _, hover) texture.highlighted = hover end,
    },
    UnitFrames = { Kit = { GetBarTexture = function(name) return "Bars/" .. name end } },
    SetFont = applyFont, SetFontFamily = applyFont,
    GetWantedFont = function(frame) return frame:GetFont() end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    CyrillicTwin = function(face) return "Cyrillic/" .. face end,
    HasCyrillic = function(text)
        if text == "hidden" then return nil end
        return text:find("[\208\209]") ~= nil
    end,
    CopyStrata = function(frame, other) frame:SetFrameStrata(other:GetFrameStrata()) end,
    ApplyShadow = noop, FadeTime = function(speed) return speed == "fast" and 0.2 or 0 end,
    CharDB = function() return saved end,
    Visibility = visibility,
    IsGamepadUI = function() return false end,
}
function visibility:ElementShown() return self.wanted end
function visibility:HasToken(_, token) return token == "mouseover" and self.mouseover end
function visibility:GetMinAlpha() return self.min or 0 end
function visibility:GetMaxAlpha() return self.max or 100 end
function visibility:GetFadeDelay() return self.delay or 0 end
function visibility:GetFadeIn() return "fast" end
function visibility:GetFadeOut() return "fast" end
local media = { IsValid = function() return true end, Fetch = function(_, kind, name) return kind .. "/" .. name end }
local edit = { callbacks = {}, SettingType = { Slider = 1 } }
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
function edit:AddFrame(frame, moved, _, name) frame.testMoved, frame.testName = moved, name end
function edit:AddFrameSettings(frame, settings)
    if type(settings) == "function" then settings = settings(frame) end -- builders, as the library builds them
    frame.testSettings = settings
end
function edit:GetActiveLayoutName() return "Modern" end
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return media end
    if name == "AceEvent-3.0" then return { Embed = noop } end
    if name == "FlareEditMode" then return edit end
    error("unexpected library " .. name)
end
ns.EditSections = function()
    local rows = {}
    return function(_, settings) for _, setting in ipairs(settings) do rows[#rows + 1] = setting end end, rows
end
ns.LayoutHome = function(layouts, name) layouts[name] = layouts[name] or {}; return layouts[name] end
env.canaccessvalue = function() return true end
env.canaccessallvalues = function() return true end
env.C_CVar = { GetCVarBool = function() return ui.enabled ~= false end }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_DamageMeter = {
    IsDamageMeterAvailable = function() return true end,
    GetSessionDurationSeconds = function() return 50 end,
    ResetAllCombatSessions = function() resetCount = resetCount + 1 end,
}
env.Enum = {
    DamageMeterStyle = { Default = 1 },
    DamageMeterSessionType = { Current = 1, Overall = 2 },
    DamageMeterNumbers = { Minimal = 1, Compact = 2, Complete = 3 },
}
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.EventRegistry = env.CreateFrame("Frame")
env.EditModeManagerFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.EditModeManagerFrame:Hide()
env.UnitAffectingCombat = function() return ui.combat == true end
env.UnitName = function() return "Juniper", "Vale" end
-- (as Core.lua: the surname only when asked for)
ns.UnitDisplayName = function(unit, _, full, gameName)
    local name, surname = env.UnitName(unit)
    return full == true and gameName == true and name .. " " .. surname or name
end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitExists = function() return false end
env.IsInGroup = function() return false end
env.IsInRaid = env.IsInGroup
env.IsInInstance = function() return ui.instance ~= nil, "party" end
env.GetInstanceInfo = function() return nil, nil, nil, nil, nil, nil, nil, ui.instance end
env.time = function() return ui.epoch or 1000 end
env.GetNumSubgroupMembers = function() return 0 end
env.GetNumGroupMembers = env.GetNumSubgroupMembers
env.RAID_CLASS_COLORS = { MAGE = { r = 0.3, g = 0.7, b = 1 } }
env.GetClassAtlas = function(class) return "Class/" .. class end
env.AbbreviateLargeNumbers = tostring
env.Round = function(value) return math.floor(value + 0.5) end
env.SecondsToClock = function(value) return ("%d:%02d"):format(math.floor(value / 60), value % 60) end
env.Mixin = function(frame, mixin) for key, method in pairs(mixin) do frame[key] = method end; return frame end
env.tIndexOf = function(values, want)
    for i, value in ipairs(values) do if value == want then return i end end
end
env.tContains = function(values, want) return env.tIndexOf(values, want) ~= nil end
local menus, menuHooks = {}, {}
local function menu()
    local root = { entries = {} }
    function root:CreateButton(label, action)
        local button = { label = label, action = action }
        function button:SetEnabled(enabled) self.disabled = not enabled end
        function button:SetTooltip(callback) self.tooltip = callback end
        function button:AddInitializer(callback) self.initializer = callback end
        self.entries[label] = button
        return button
    end
    function root:CreateDivider() end
    function root:EnumerateElementDescriptions() return pairs(self.entries) end
    return root
end
env.MenuUtil = {
    CreateContextMenu = function(owner, build)
        local root = menu()
        menus[owner] = root
        build(owner, root)
    end,
    GetElementText = function(desc) return desc.label end,
}
env.Menu = { ModifyMenu = function(name, build) menuHooks[name] = build end }
env.DAMAGE_METER_SHOW_NEW_WINDOW = "Show New Window"

local Widget = getmetatable(env.UIParent)
local setTexture = Widget.SetStatusBarTexture
function Widget:SetStatusBarTexture(value)
    if type(value) == "table" then self.barTexture = value else setTexture(self, value) end
end
function Widget:SetVertexColor(...) self.color = { ... } end
function Widget:SetLooping(value) self.looping = value end
function Widget:SetSmoothing(value) self.smoothing = value end
function Widget:GetShadowOffset() return 1, -1 end
function Widget:GetShadowColor() return 0, 0, 0, 1 end
function Widget:SetPassThroughButtons(button) self.passThrough = button end
function Widget:RegisterForMouse(...) self.mouseButtons = { ... } end
function Widget:GetRect() return self:GetLeft(), self:GetBottom(), self:GetSize() end

local function field(parent, key, kind)
    local frame = env.CreateFrame(kind or "Frame", nil, parent)
    parent[key] = frame
    return frame
end
local meter = env.CreateFrame("Frame", "DamageMeter", env.UIParent)
function meter:UpdateShownState() self:SetShown(ui.nativeShow ~= false) end
function meter:ShouldBeShown() return ui.nativeShow ~= false end
function meter:ForEachSessionWindow(callback)
    callback(env.DamageMeterSessionWindow1)
    if env.DamageMeterSessionWindow2 then callback(env.DamageMeterSessionWindow2) end
end
function meter:HideSessionWindow(frame) frame:Hide() end
function meter:OnWindowAlphaChanged(alpha)
    self.windowAlpha = alpha
    self:ForEachSessionWindow(function(frame) frame:SetAlpha(alpha) end)
end
function meter:GetWindowAlpha() return self.windowAlpha or 1 end
function meter:SetupSessionWindow(_, data) data.sessionWindow:Show() end
function meter:ShowNewSecondarySessionWindow() self:SetupSessionWindow(nil, { sessionWindow = env.DamageMeterSessionWindow2 }) end
local function sessionWindow(index, name)
    local window = env.CreateFrame("Frame", "DamageMeterSessionWindow" .. index, meter)
    window:SetSize(320, 190)
    window.left, window.bottom = 40, 60
    field(window, "Background")
    field(window, "Header")
    field(window, "ScrollBar")
    field(window.ScrollBar, "Thumb")
    field(window, "ScrollBox")
    local title = field(window, "DamageMeterTypeDropdown", "Button")
    title.TypeName = title:CreateFontString()
    title.TypeName:SetText(name)
    field(window, "SettingsDropdown", "Button")
    local segments = field(window, "SessionDropdown", "Button")
    segments.SessionName = segments:CreateFontString()
    window.SessionTimer = window:CreateFontString()
    window.SessionTimer:SetText("[0:12]")
    field(window, "MinimizeButton", "Button")
    field(window, "ResizeButton", "Button")
    function window:IsMinimized() return ui.minimized end
    function window:GetBarHeight() return ui.barHeight or 25 end
    function window:GetBarSpacing() return 4 end
    function window:GetTextScale() return 1 end
    function window:ShouldShowBarIcons() return true end
    function window:ShouldUseClassColor() return true end
    function window:GetNumberDisplayType() return ui.numberType or env.Enum.DamageMeterNumbers.Compact end
    function window:GetSessionType() return env.Enum.DamageMeterSessionType.Current end
    function window:GetResizeButton() return self.ResizeButton end
    return window
end
local window = sessionWindow(1, "Healing Done")
local scroll, title = window.ScrollBox, window.DamageMeterTypeDropdown

ui:load("Modules/DamageMeter.lua", ns)
local meterUI = ns.DamageMeter
function meterUI:RegisterEvent(event) self.loggedEvents = self.loggedEvents or {}; self.loggedEvents[event] = true end
local row = meterUI.NewSampleRow(scroll)
window.LocalPlayerEntry = row
function scroll:ForEachFrame(callback) callback(row) end
meterUI:Init()
assert(window.FlareUI_DMSkin and window.Header:GetAlpha() == 0 and window.Background:GetAlpha() == 0)
assert(not window.ScrollBar:IsMouseEnabled() and window.ScrollBar.Thumb:GetAlpha() == 0)
assert(select(2, scroll:GetPoint()) == window.FlareUI_DMSkin)
assert(window.SettingsDropdown.FlareUI_Icon:GetTexture():find("DMSettings", 1, true))
assert(not window.MinimizeButton:IsShown() and meterUI.loggedEvents.GROUP_LEFT)
-- only a name with Russian letters takes the Cyrillic twin; the row is reused, so a
-- new name picks again
row:GetName():SetText("1. Tester")
assert(not row:GetName():GetFont():find("Cyrillic/", 1, true) and row:GetStatusBar():GetStatusBarTexture():GetTexture() == "Bars/Custom")
row:GetName():SetText("2. Имя")
assert(row:GetName():GetFont():find("Cyrillic/", 1, true), "a Russian name takes the twin")
row:GetName():SetText("3. Aeloria")
assert(not row:GetName():GetFont():find("Cyrillic/", 1, true), "a Latin name goes back")
-- (aleksandr, 7.1) a name that can't be read (in a group) takes the twin: it may be Russian
row:GetName():SetText("hidden")
assert(row:GetName():GetFont():find("Cyrillic/", 1, true), "an unreadable name takes the twin")
row:GetName():SetText("4. Aeloria")
assert(not row:GetName():GetFont():find("Cyrillic/", 1, true), "a readable Latin name goes back after it")
title.TypeName:SetText("Damage Done to Enemy")
assert(title:GetWidth() >= #title.TypeName:GetText() * 6)
local settings = window.SettingsDropdown
settings:RunScript("OnEnter")
assert(settings.FlareUI_Icon.highlighted)
settings:RunScript("OnLeave")
assert(not settings.FlareUI_Icon.highlighted)

local sample = meterUI.CreateSample(env.UIParent, "damage")
local width, height = meterUI.DrawSample(sample, "damage")
assert(width == 300 and height == 180 and sample.Timer:IsShown())
-- a hovered settings row previews before it's picked, on a copy (Frame Style, Bar Texture...)
do
    local hovered = meterUI.SampleDb(db, { key = "dm.combatTimer", path = "damagemeter.combatTimer", value = false })
    assert(hovered ~= db and hovered.combatTimer == false and db.combatTimer == true, "nothing saved")
    assert(meterUI.SampleDb(db, { key = "dm.pullWarning", value = "line" }) == db, "no saved key to swap: the saved table")
    ns.SettingsPreview = { activeSpec = { key = "dm.combatTimer", path = "damagemeter.combatTimer", value = false } }
    meterUI.DrawSample(sample, "damage")
    assert(not sample.Timer:IsShown() and db.combatTimer == true)
    ns.SettingsPreview = nil
    meterUI.DrawSample(sample, "damage")
    assert(sample.Timer:IsShown())
end
assert(sample.DamageView.rows[1]:GetName():GetText():find("Pyroblastoise", 1, true))
local damageRow = sample.DamageView.rows[1]
assert(damageRow.Icon:IsShown() and damageRow:GetStatusBar():GetValue() == 1920000)
ui.numberType, ui.barHeight = env.Enum.DamageMeterNumbers.Complete, 55
meterUI.DrawSample(sample, "damage")
assert(damageRow:GetValue():GetText():find("%%") and not sample.DamageView.rows[3]:IsShown())
ui.numberType, ui.barHeight = env.Enum.DamageMeterNumbers.Minimal, 25
meterUI.DrawSample(sample, "damage")
assert(damageRow:GetValue():GetText() == "1920000")
meterUI.DrawSample(sample, "threat")
assert(sample.ThreatView.frame:IsShown() and not sample.DamageView.frame:IsShown())
assert(sample.ThreatView.rows[2]:GetName():GetText() == "2. Juniper Vale", "full names, as the damage rows")
assert(sample.ThreatView.rows[1]:GetValue():GetText():find("  104%", 1, true), "the tank's percent is its threat against second place")
assert(sample.ThreatView.rows[1]:GetValue():GetText():find("^10000  "), "the threat as the game gives it, not /100 (12-21)")
-- Pull Warning Sound: the pick goes to the shared player (Modules/Chat.lua), once as you near the pull
do
    local played, wasCombat = {}, ui.combat
    ns.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", whisper = "TELL_MESSAGE" }
    ns.PlayAlertSound = function(pick) played[#played + 1] = pick end
    ui.combat, db.threatPullSound = true, true
    for _, case in ipairs({ { "whisper", "whisper" }, { nil, "raidwarning" }, { "gone", "raidwarning" } }) do
        db.threatPullSoundKit, meterUI.pullWarned = case[1], nil
        local n = #played
        meterUI.DrawSample(sample, "threat")
        meterUI.DrawSample(sample, "threat")
        assert(#played == n + 1 and played[#played] == case[2], "once: " .. tostring(played[#played]))
    end
    ui.combat, db.threatPullSound, db.threatPullSoundKit, meterUI.pullWarned = wasCombat, nil, nil, nil
end
db.threatTankLead = false
meterUI.DrawSample(sample, "threat")
assert(sample.ThreatView.rows[1]:GetValue():GetText():find("  100%", 1, true))
db.threatTankLead = true
meterUI.DrawSample(sample, "threat")
assert(sample.ThreatView.rows[2].FlareUI_Flash.anim:IsPlaying() and sample.ThreatView.pullLine:IsShown())
-- (Audit 12-18 D3) sizes the game hides (a secure frame anchors the meter): never used, no error
do
    local secret, access, handler = {}, env.canaccessvalue, env.geterrorhandler
    local errors = {}
    env.geterrorhandler = function() return function(e) errors[#errors + 1] = e end end
    env.canaccessvalue = function(v) return v ~= secret end
    local view = sample.ThreatView
    local bar = view.rows[1]:GetStatusBar()
    local frameHeight, barWidth = view.frame.GetHeight, bar.GetWidth
    view.frame.GetHeight = function() return secret end
    bar.GetWidth = function() return secret end
    view.lineRetry = nil
    meterUI.DrawSample(sample, "threat")
    assert(#errors == 0 and view.rows[1]:IsShown(), tostring(errors[1]))
    view.frame.GetHeight, bar.GetWidth, env.canaccessvalue, env.geterrorhandler = frameHeight, barWidth, access, handler
end

local function tick(dt)
    for _, widget in ipairs(ui.widgets) do
        if widget:IsShown() and widget:GetScript("OnUpdate") then widget:RunScript("OnUpdate", dt) end
    end
end
visibility.wanted, visibility.mouseover, visibility.min = false, true, 25
meterUI:ApplyVisibility()
tick(0.25)
assert(meter:IsShown() and meter:GetAlpha() == 0.25)
meter.mouseOver = true
tick(0.25)
assert(meter:GetAlpha() == 1)
env.WorldMapFrame = field(env.UIParent, "testMap")
tick(0.25)
assert(meter:GetAlpha() == 0.25)
env.WorldMapFrame:Hide()
-- shown by the pointer, it stays its Fade Delay after the pointer leaves, then fades
visibility.delay = 2
meter.mouseOver = true
tick(0.25)
assert(meter:GetAlpha() == 1)
meter.mouseOver = false
ui.time = (ui.time or 100) + 1
tick(0.25)
assert(meter:GetAlpha() == 1, "the pointer left a second ago: still up")
ui.time = ui.time + 1.5
tick(0.25)
tick(0.25)
assert(meter:GetAlpha() == 0.25, "Fade Delay over: faded")
visibility.delay = nil
meter.mouseOver = false
meterUI.HideUntilGroup()
assert(not meter:IsShown())
visibility.wanted = true
ui:emit("GROUP_JOINED")
tick(0.25)
assert(meter:IsShown() and meter:GetAlpha() == 1)
-- Opacity: the meter shows at it, never under its Faded Opacity; the pointer brings it to Opacity too
visibility.max = 60
meterUI:ApplyVisibility()
tick(0.25)
assert(math.abs(meter:GetAlpha() - 0.6) < 1e-6, "shown at its Opacity")
visibility.max = 10
assert(meterUI.UpAlpha() == 0.25, "never under Faded Opacity")
visibility.max = nil
meterUI:ApplyVisibility()
tick(0.25)
assert(meter:GetAlpha() == 1)

-- Never: gone at once, whatever its Fade Delay and Faded Opacity, also under the pointer; Edit Mode still shows it
visibility.wanted, visibility.mouseover, visibility.min, visibility.delay = false, nil, 25, 5
visibility.GetShow = function() return "never" end
meter.mouseOver = true
meterUI:ApplyVisibility()
assert(not meter:IsShown(), "no Fade Delay, no Faded Opacity")
env.EditModeManagerFrame:Show()
meterUI:ApplyVisibility()
assert(meter:IsShown() and meter:GetAlpha() == 1)
env.EditModeManagerFrame:Hide()
meterUI:ApplyVisibility()
assert(not meter:IsShown(), "Edit Mode closed: gone at once")
meter:UpdateShownState()
ui:flushTimers()
tick(1)
assert(not meter:IsShown(), "Blizzard's own check doesn't bring it back")
-- any other choice keeps its Fade Delay
visibility.GetShow = function() return "combat" end
visibility.wanted, visibility.min, meter.mouseOver = true, 0, false
meterUI:ApplyVisibility()
tick(0.25)
visibility.wanted = false
meterUI:ApplyVisibility()
assert(meter:IsShown() and meter:GetAlpha() == 1, "Fade Delay: still up")
visibility.GetShow, visibility.wanted, visibility.min, visibility.delay = nil, true, 25, nil
meterUI:ApplyVisibility()
tick(0.25)
assert(meter:IsShown() and meter:GetAlpha() == 1)

ui.combat = true
meterUI.SetThreatWindow(true)
assert(not env.FlareUI_ThreatMeter and meterUI.threatPlacePending)
ui.combat, ui.time = false, 101
meterUI:PLAYER_REGEN_ENABLED()
ui:flushTimers()
local solo = assert(env.FlareUI_ThreatMeter)
assert(solo:IsShown() and solo:GetWidth() == 320 and solo:GetPoint() == "BOTTOMLEFT")
-- one name for it: the Separate Window is the FlareUI Threat Window in Edit Mode
assert(solo.testName == "FlareUI Threat Window", tostring(solo.testName))
-- the meter's own Opacity reaches the separate threat window's parts (its own alpha is its Visibility's)
do
    local threat, meter = env.FlareUI_ThreatMeter, env.DamageMeter
    local opacity, get, was = 0.4, meter.GetWindowAlpha, meter.windowAlpha
    meter.GetWindowAlpha = function() return opacity end
    meterUI.ApplyThreatWindow()
    assert(threat.skin:GetAlpha() == 0.4 and threat.title:GetAlpha() == 0.4 and threat:GetAlpha() == 1)
    opacity = 0.9
    meter:OnWindowAlphaChanged(opacity)
    assert(threat.skin:GetAlpha() == 0.9)
    meter.GetWindowAlpha = get
    meter:OnWindowAlphaChanged(was or 1)
    meter.windowAlpha = was
end
-- Beside the Meter: the meter itself splits, damage bars in the left half, the threat
-- list in the right half, both shown; 7.1.5's glued window (threatWindow + threatBeside) becomes it once
do
    local src = env.DamageMeterSessionWindow1
    local sb = src.ScrollBox
    local wasWindow = db.threatWindow
    db.threatWindow, db.threatBeside = true, true
    ui.time = (ui.time or 100) + 0.5
    meterUI:Refresh()
    assert(db.threatWindow == false and meterUI.Split(src), "the glued pair turns into the split, once")
    local _, rel, relPoint = sb:GetPoint(2)
    assert(relPoint == "BOTTOM" and rel == (src.FlareUI_DMSkin or src), "damage bars end in the middle")
    assert(sb:IsShown(), "both lists show")
    -- the meter in the chat: no split
    meterUI.chatTabApplied = true
    assert(not meterUI.Split(src))
    meterUI.chatTabApplied = nil
    -- Move to Own Window ends it
    meterUI.SetThreatWindow(true)
    assert(db.threatBeside == false and not meterUI.Split(src))
    ui:flushTimers()
    ui.time = (ui.time or 100) + 0.5
    meterUI:Refresh()
    local _, _, relPoint2 = sb:GetPoint(2)
    assert(relPoint2 == "BOTTOMRIGHT", "the damage bars take the whole width again")
    db.threatWindow = wasWindow
    ui.time = (ui.time or 100) + 0.5
    meterUI:Refresh()
end
-- a window being dragged hides the pointer's answer from addons: read as "not over it"
do
    local access, over, hidden = env.canaccessvalue, meter.IsMouseOver, {}
    env.canaccessvalue = function(v) return v ~= hidden end
    meter.IsMouseOver = function() return hidden end
    assert(not meterUI.Over(meter) and meterUI.FadeMouse() == false)
    meter.IsMouseOver, env.canaccessvalue = over, access
end
-- the Meter tab: the chat's alpha changes while the meter still fades in, and the meter ends at the new one
do
    local chatFrame, wasAlpha, wasShown = env.ChatFrame1, meter:GetAlpha(), meter:IsShown()
    ns.db.profile.chat = { enabled = true }
    env.ChatFrame1 = env.CreateFrame("Frame", nil, env.UIParent)
    env.ChatFrame1.FlareUI_Skin = env.CreateFrame("Frame", nil, env.ChatFrame1)
    env.ChatFrame1.FlareUI_TargetAlpha = 0.5
    db.chatTab, db.chatTabOpen = true, ""
    ns.Conditions = { Set = function() return {} end }
    meterUI:ApplyVisibility()
    meter:SetAlpha(0)
    meterUI:SetChatTab(true)
    assert(meterUI:ChatTabAvailable() and meterUI.chatTabActive and meter:GetAlpha() < 0.5, "fading in")
    env.ChatFrame1.FlareUI_TargetAlpha = 1
    meterUI:SetChatTabAlpha(1)
    for _ = 1, 30 do
        for _, frame in ipairs(ui.widgets) do
            local update = frame:IsShown() and frame.GetScript and frame:GetScript("OnUpdate")
            if update and frame.stageHold == nil and frame.restWait then update(frame, 0.1) end
        end
    end
    assert(meter:GetAlpha() == 1, "at the chat's alpha: " .. meter:GetAlpha())
    ui:flushTimers()
    db.chatTab, db.chatTabOpen, ns.db.profile.chat, env.ChatFrame1 = nil, nil, nil, chatFrame
    meterUI:ApplyVisibility()
    meter:SetAlpha(wasAlpha)
    meter:SetShown(wasShown)
    ui:flushTimers()
end
-- a row whose fill is Blizzard's atlas again gets the chosen Bar Texture back
do
    local bar = row:GetStatusBar()
    local fill = bar:GetStatusBarTexture()
    assert(bar.fuiBarTexture == "Custom" or bar.fuiBarTexture ~= "")
    fill:SetAtlas("UI-HUD-CoolDownManager-Bar")
    fill:SetTexture(nil)
    fill.atlas = "UI-HUD-CoolDownManager-Bar"
    local set = fill.SetTexture
    fill.SetTexture = function(self, path) self.atlas = nil return set(self, path) end
    meterUI.KeepBarTexture(row)
    assert(not fill:GetAtlas() and fill:GetTexture() == "Bars/Custom")
    -- back to Blizzard: Blizzard's atlas, also when none was read off the bar
    bar.fuiAtlas = nil
    db.barTexture = ""
    meterUI.ApplyBarTexture(bar, db)
    assert(fill:GetAtlas() == meterUI.BLIZZARD_BAR_ATLAS and bar.fuiBarTexture == "", "Blizzard's bar again")
    -- a row kept aside while the choice changed takes the choice when it is set up again
    bar.fuiBarTexture = "Custom"
    fill:SetTexture("Bars/Custom")
    meterUI.KeepBarTexture(row)
    assert(fill:GetAtlas() == meterUI.BLIZZARD_BAR_ATLAS and bar.fuiBarTexture == "", "the reused row follows")
    db.barTexture = "Custom"
    meterUI.KeepBarTexture(row)
    assert(fill:GetTexture() == "Bars/Custom" and bar.fuiBarTexture == "Custom", "and back to the picked one")
    -- a row never styled before (a player joining) takes the choice when it is set up
    bar.fuiBarTexture = nil
    fill:SetAtlas("UI-HUD-CoolDownManager-Bar")
    meterUI.KeepBarTexture(row)
    assert(fill:GetTexture() == "Bars/Custom" and bar.fuiBarTexture == "Custom", "a new row gets the Bar Texture")
    -- each row's bar in FlareUI Thin over a dark fill; Blizzard's edge and shadow hidden
    bar.Background = bar.Background or bar:CreateTexture()
    bar.BackgroundEdge = bar.BackgroundEdge or bar:CreateTexture()
    meterUI.KeepBarTexture(row)
    local border = assert(bar.fuiRowBorder, "a row border")
    -- eight plain textures, no backdrop: a backdrop measures the row, and its size can be secret (Show Spec Icon)
    assert(border:IsShown() and border.fill:IsShown() and border.backdrop == nil)
    local pieces = 0
    for _, tex in pairs(border.pieces) do pieces = pieces + 1; assert(tex:GetTexture() == "border/FlareUI Thin") end
    assert(pieces == 8 and border.pieces.TopLeftCorner:GetWidth() == 8, "eight pieces, 8 px corners")
    assert(bar.Background:GetAlpha() == 0 and bar.BackgroundEdge:GetAlpha() == 0, "Blizzard's own background goes")
    -- the module off: Blizzard's own back, ours hidden
    db.enabled = false
    meterUI.ApplyRowBorder(bar, db)
    assert(not border:IsShown() and bar.Background:GetAlpha() == 1 and bar.BackgroundEdge:GetAlpha() == 1)
    db.enabled = true
    meterUI.ApplyRowBorder(bar, db)
    assert(border:IsShown() and bar.BackgroundEdge:GetAlpha() == 0)
    -- it runs for every shown row on each meter update: no table made per call
    -- (a coverage run's line hook allocates on every line, as on GitHub: it is paused while measuring)
    do
        local hook, mask, count = debug.gethook()
        debug.sethook()
        collectgarbage("collect")
        collectgarbage("stop")
        local before = collectgarbage("count")
        for _ = 1, 2000 do meterUI.ApplyRowBorder(bar, db) end
        local grew = collectgarbage("count") - before
        collectgarbage("restart")
        if hook then debug.sethook(hook, mask, count) end
        assert(grew < 16, "a row border update makes no garbage (" .. grew .. " KB)")
    end
    -- Blizzard's pinned own row is hidden whenever it shows: no Pin Your Bar option
    do
        local pinned = env.CreateFrame("Button", nil, window)
        local savedGet = window.GetLocalPlayerEntry
        window.GetLocalPlayerEntry = function() return pinned end
        pinned:Show()
        meterUI.HidePinned(window)
        assert(not pinned:IsShown(), "no pinned row")
        assert(db.pinOwnBar == nil, "no Pin Your Bar default")
        db.enabled = false
        pinned:Show()
        meterUI.HidePinned(window)
        assert(pinned:IsShown(), "module off: Blizzard's meter as it is")
        db.enabled = true
        window.GetLocalPlayerEntry = savedGet
    end
    -- class icons hidden: the bar starts on the list's edge, so its left end moves in by the border's reach
    local icons = false
    row.ShouldShowBarIcons = function() return icons end
    bar:ClearAllPoints()
    bar:SetPoint("LEFT", row, "LEFT", 0, 0)
    meterUI.KeepBarTexture(row)
    local point, rel, relPoint, x = bar:GetPoint(1)
    assert(point == "LEFT" and rel == row and relPoint == "LEFT" and x == meterUI.ROW_BORDER.inset, "room for the border")
    icons = true
    bar:ClearAllPoints()
    bar:SetPoint("LEFT", row, "LEFT", 0, 0)
    meterUI.KeepBarTexture(row)
    -- with icons the bar starts clear of the icon's own border, on the icon's frame
    do
        local p, r, rp, x = bar:GetPoint(1)
        assert(p == "LEFT" and r == row.Icon and rp == "RIGHT" and x == meterUI.ROW_BORDER.inset + 2, "room for the icon's border")
    end
    -- Thin style: the bar under the name starts the border's reach lower, clear of the text
    local oldEnum, nameText = env.Enum.DamageMeterStyle, row:CreateFontString()
    env.Enum.DamageMeterStyle = { Default = 0, Thin = 3 }
    local style = 3
    row.GetStyle, row.GetName = function() return style end, function() return nameText end
    bar:ClearAllPoints()
    bar:SetPoint("TOP", nameText, "BOTTOM", 0, 0)
    meterUI.KeepBarTexture(row)
    local found
    for i = 1, bar:GetNumPoints() do
        local p, r, rp, _, y = bar:GetPoint(i)
        if p == "TOP" then found = r == nameText and rp == "BOTTOM" and y == -meterUI.ROW_BORDER.inset end
    end
    assert(found, "Thin: the bar's top moves down")
    -- Blizzard's style set-up (the breakdown window runs it after Init) puts the bar's top back
    -- on the name: the UpdateStyle hook moves it down again
    do
        local entry = env.CreateFrame("Button", nil, row:GetParent())
        entry.UpdateStyle = function() end
        entry.SetTextScale = function() end
        entry.Init = function() end
        entry.GetStatusBar = function() return bar end
        meterUI.HookEntry(entry)
        bar:ClearAllPoints()
        bar:SetPoint("TOP", nameText, "BOTTOM", 0, 0)
        entry.ShouldShowBarIcons, entry.GetStyle, entry.GetName = function() return true end, function() return 3 end, function() return nameText end
        entry:UpdateStyle()
        local moved
        for i = 1, bar:GetNumPoints() do
            local p, _, _, _, y = bar:GetPoint(i)
            if p == "TOP" then moved = y == -meterUI.ROW_BORDER.inset end
        end
        assert(moved, "a style set-up keeps the Thin bar clear of the name")
    end
    env.Enum.DamageMeterStyle, row.GetStyle, row.GetName, row.ShouldShowBarIcons = oldEnum, nil, nil, nil
end
-- the row's class / spec / spell icon wears FlareUI's square icon border while it shows a picture
do
    local holder = row.Icon
    local tex = holder.Icon
    local masks = {}
    holder.fuiIcon = nil   -- (made by the row set-ups above, before the mask was watched)
    tex.AddMaskTexture = function(_, m) masks[m] = true end
    tex.RemoveMaskTexture = function(_, m) masks[m] = nil end
    local icons = true
    row.ShouldShowBarIcons = function() return icons end
    tex:SetTexture(nil)
    tex:SetAtlas(nil)
    meterUI.RowIcon(row, db)
    local p = assert(holder.fuiIcon, "an icon border")
    assert(p.border:GetTexture() == meterUI.ROW_ICON.border and masks[p.mask], "the bevel art, the icon clipped to it")
    assert(not p.frame:IsShown(), "no picture (a creature): no border")
    tex:SetAtlas("classicon-paladin")
    meterUI.RowIcon(row, db)
    assert(p.frame:IsShown(), "a class icon: the border shows")
    local _, _, _, x = tex:GetPoint(1)
    assert(x and x > 0 and x < 2, "the icon sits a little in, under the bevel")
    icons = false
    meterUI.RowIcon(row, db)
    assert(not p.frame:IsShown(), "icons off: no border")
    icons = true
    db.enabled = false
    meterUI.RowIcon(row, db)
    assert(not p.frame:IsShown() and not masks[p.mask], "module off: Blizzard's icon back")
    assert(select(4, tex:GetPoint(1)) == nil or select(4, tex:GetPoint(1)) == 0, "the icon fills its frame again")
    db.enabled = true
    meterUI.RowIcon(row, db)
    assert(p.frame:IsShown() and masks[p.mask], "and on again")
    -- the icon follows the bar height; back to Blizzard's 24 px with the module off
    meterUI.KeepIconSize(row, 36)
    assert(holder:GetWidth() == 36 and holder:GetHeight() == 36, "a 36 px row: a 36 px icon")
    assert(math.abs(select(4, tex:GetPoint(1)) - 36 * meterUI.ROW_ICON.inset) < 1e-6, "the inset follows the size")
    db.enabled = false
    meterUI.RowIcon(row, db)
    assert(holder:GetWidth() == 24, "off: Blizzard's size")
    db.enabled = true
    -- (12-16) a row whose SetBarHeight wasn't heard takes the meter's bar height, not 24 px
    local keptHeight, keptGet = row.fuiBarHeight, meter.GetBarHeight
    row.fuiBarHeight = nil
    meter.GetBarHeight = function() return 31 end
    meterUI.RowIcon(row, db)
    assert(holder:GetWidth() == 31 and holder:GetHeight() == 31, "no height heard: the meter's 31 px")
    meter.GetBarHeight = function() return nil end
    meterUI.RowIcon(row, db)
    assert(holder:GetWidth() == 24, "nothing to read: Blizzard's 24 px")
    row.fuiBarHeight, meter.GetBarHeight = keptHeight, keptGet
    meterUI.RowIcon(row, db)
    tex.AddMaskTexture, tex.RemoveMaskTexture, row.ShouldShowBarIcons = nil, nil, nil
end
-- pointing at the threat window counts as pointing at the meter while it shows and fades with it, and only then
do
    local was, over = meter.mouseOver, solo.mouseOver
    meterUI.AttachThreatWindow(true)
    meter.mouseOver, solo.mouseOver = false, true
    assert(meterUI.FadeMouse(), "with the meter: it brings the meter back")
    meterUI.AttachThreatWindow(false)
    assert(not meterUI.FadeMouse(), "on its own: it shows itself only")
    meter.mouseOver, solo.mouseOver = was, over
end
meterUI.AttachThreatWindow(false)
assert(solo:GetParent():GetParent() == env.UIParent)
-- on its own it is drawn whatever the meter's alpha, and held back only by its own
do
    local driver = assert(ui:find(function(f) return f:IsEventRegistered("UNIT_THREAT_LIST_UPDATE") and f:GetScript("OnUpdate") end))
    local function redraw()
        driver.stale = true
        driver:RunScript("OnUpdate", 1)
        for _, event in ipairs({ "PLAYER_TARGET_CHANGED" }) do driver:RunScript("OnEvent", event) end
        driver:RunScript("OnUpdate", 1)
        return not driver.stale
    end
    local alpha = meter:GetAlpha()
    meter:SetAlpha(0)
    assert(redraw(), "the meter faded out: still drawn")
    solo:SetAlpha(0)
    assert(not redraw(), "faded out itself: only marked")
    solo:SetAlpha(1)
    assert(redraw())
    -- a live list: full names, as the damage rows
    local was = {}
    for name, fn in pairs({ UnitExists = function(unit) return unit == "player" or unit == "target" end,
        UnitIsDeadOrGhost = function() return false end, UnitCanAttack = function() return true end,
        UnitIsUnit = function(a, b) return a == b end,
        UnitDetailedThreatSituation = function() return true, 3, 100, 100, 5000 end }) do
        was[name] = env[name] or false
        env[name] = fn
    end
    -- (the row template's own setters)
    local create = env.CreateFrame
    env.CreateFrame = function(kind, name, parent, template)
        local frame = create(kind, name, parent, template)
        if template == "DamageMeterEntryTemplate" then
            local bar, texts = create("StatusBar", nil, frame), { name = frame:CreateFontString(), value = frame:CreateFontString() }
            local icon = frame:CreateTexture()
            for _, key in ipairs({ "SetBarHeight", "SetTextScale", "SetShowBarIcons", "SetStyle", "SetUseClassColor" }) do frame[key] = function() end end
            frame.GetStatusBar, frame.GetIcon = function() return bar end, function() return icon end
            frame.GetName, frame.GetValue = function() return texts.name end, function() return texts.value end
        end
        return frame
    end
    assert(redraw())
    env.CreateFrame = create
    assert(ui:find(function(w) return w.GetText and w:GetText() == "1. Juniper Vale" end), "the live rows too")
    for name, fn in pairs(was) do env[name] = fn or nil end
    assert(redraw())
    meter:SetAlpha(alpha)
end
env.FlareUI_ToggleThreatMeter()
assert(not solo:IsShown())
env.FlareUI_ToggleThreatMeter()
assert(solo:IsShown())

-- A second window opens as the active tab. Its native title retains right-click,
-- while moving it out keeps its own saved position and size on subsequent refreshes.
ui.time = 102
meterUI.SetThreatWindow(false)
local second = sessionWindow(2, "Damage Taken")
second:Hide()
meter:ShowNewSecondarySessionWindow()
ui.time = 103
ui:flushTimers()
assert(second.FlareUI_Docked and second:GetAlpha() == 1 and window:GetAlpha() == 0)
assert(not second.ResizeButton:IsShown() and second:IsMouseEnabled() and not window:IsMouseEnabled())
local firstTab = second.FlareUI_DockLabels[window]
firstTab:Click()
assert(window:GetAlpha() == 1 and second:GetAlpha() == 0)
local secondTab = window.FlareUI_DockLabels[second]
assert(secondTab.Text:GetText() == "Damage Taken")
secondTab:RunScript("OnEnter")
secondTab:RunScript("OnLeave")
meter:OnWindowAlphaChanged(0.8)
assert(window:GetAlpha() == 0.8 and second:GetAlpha() == 0)
local gearMenu = menu()
local newWindow = gearMenu:CreateButton("Show New Window")
menuHooks.MENU_DAMAGE_METER_WINDOW_SETTINGS(second.SettingsDropdown, gearMenu)
-- Blizzard's entry reads Create a New Tab: only its drawn text, its own text and click stay
do
    local drawn = { SetText = function(self, text) self.text = text end, SetWidth = function(self, w) self.width = w end,
        GetUnboundedStringWidth = function() return 80.2 end }
    newWindow.initializer({ fontString = drawn })
    assert(drawn.text == "Create a New Tab" and drawn.width == 81 and newWindow.label == "Show New Window" and newWindow.action == nil)
end
assert(newWindow.disabled and newWindow.tooltip, "the gear menu enforces the window limit")
ns.IsGamepadUI = function() return true end
secondTab:Click("RightButton")
assert(not menus[secondTab], "no addon menu in the Gamepad UI: it breaks the pad's focus")
ns.IsGamepadUI = function() return false end
ui.combat = true
secondTab:Click("RightButton")
local moveOut = menus[secondTab].entries["Move to Own Window"]
assert(moveOut.tooltip)
moveOut.action()
assert(second.FlareUI_Docked and db.freeWindows[2])
ui.combat, ui.time = false, 104
meterUI:PLAYER_REGEN_ENABLED()
ui:flushTimers()
assert(not second.FlareUI_Docked and second.ResizeButton:IsShown() and second:GetPoint() == "TOPLEFT")
assert(db.freeWindows[2].x == 40 and db.freeWindows[2].w == 320)
second.left, second.top = 550.7, 302.1
second:SetSize(290.6, 189.4)
second:RunScript("OnDragStop")
assert(db.freeWindows[2].x == 551 and db.freeWindows[2].y == 302 and db.freeWindows[2].w == 291)
local typeMenu = menu()
menuHooks.MENU_DAMAGE_METER_WINDOW_TRACKED_TYPE(second.DamageMeterTypeDropdown, typeMenu)
typeMenu.entries["Dock as a Tab"].action()
assert(second.FlareUI_Docked and second:GetAlpha() == 0.8 and not db.freeWindows)
meter:HideSessionWindow(second)
assert(not second:IsShown() and not second.FlareUI_Docked and window:IsMouseEnabled())

ui.instance = 5
meterUI:CheckInstanceReset(false)
assert(saved.meterInstance == 5 and resetCount == 1)
meterUI:PLAYER_LEAVING_WORLD()
meterUI:CheckInstanceReset(false)
assert(resetCount == 1, "a short return to the same instance keeps the meter")
meterUI:PLAYER_LEAVING_WORLD()
ui.epoch = 1601
meterUI:CheckInstanceReset(false)
assert(resetCount == 2)
ui.instance = 6
meterUI:CheckInstanceReset(true)
assert(saved.meterInstance == 6 and resetCount == 2, "a reload keeps the meter")
meterUI:GROUP_LEFT()
assert(resetCount == 3)
-- Auto Reset > Each Fight: a fight starting clears the meter; off by default
meterUI:PLAYER_REGEN_DISABLED()
assert(resetCount == 3, "off: a fight keeps the meter")
db.resetOnFight = true
meterUI:PLAYER_REGEN_DISABLED()
assert(resetCount == 4, "each fight starts clean")
db.resetOnFight = nil

-- Blizzard's own Visibility (Hidden / In a Group) and Transparency under 100%
-- (its Modern preset sets 50) both get in the way: the check names each, and the warning shows once
do
    env.Enum = env.Enum or {}
    local kinds = env.Enum.DamageMeterVisibility or { Always = 0, InCombat = 1, Hidden = 2, InGroup = 3 }
    env.Enum.DamageMeterVisibility = kinds
    local DM = ns.DamageMeter
    local oldVisibility, oldAlpha = meter.visibility, meter.windowAlpha
    meter.visibility, meter.windowAlpha = kinds.Always, 1
    local blocking, faint = DM.BlizzardSettingsWrong()
    assert(blocking == false and faint == false)
    meter.windowAlpha = 0.5
    blocking, faint = DM.BlizzardSettingsWrong()
    assert(blocking == false and faint == true, "Transparency 50 is caught")
    meter.visibility, meter.windowAlpha = kinds.InGroup, 1
    blocking, faint = DM.BlizzardSettingsWrong()
    assert(blocking == true and faint == false)
    local shown = 0
    local oldShow = ns.ShowDialog
    ns.ShowDialog = function(name) assert(name == "FLAREUI_METER_VISIBILITY"); shown = shown + 1 end
    meter.visibility, meter.windowAlpha = kinds.Always, 0.5
    DM.visibilityWarned, db.visibilityNoWarn = nil, nil
    DM.CheckBlizzardVisibility()
    DM.CheckBlizzardVisibility()
    assert(shown == 1, "once per session: " .. shown)
    if shown == 1 then assert(ns.Dialogs.FLAREUI_METER_VISIBILITY.text:find("Transparency: 100%", 1, true)) end
    -- (kylie 12-18) it never opens Edit Mode itself: its yes is Okay, Don't Show Again a button of its own
    local opens = 0
    local oldOpen = ns.Settings and ns.Settings.OpenEditMode
    if ns.Settings then ns.Settings.OpenEditMode = function() opens = opens + 1 end end
    env.ShowUIPanel = function() opens = opens + 1 end
    assert(not ns.Dialogs.FLAREUI_METER_VISIBILITY.OnAccept, "Okay silences nothing")
    ns.Dialogs.FLAREUI_METER_VISIBILITY.OnAlt()
    assert(opens == 0 and db.visibilityNoWarn == true, "Don't Show Again, and no Edit Mode from here")
    db.visibilityNoWarn = nil
    if ns.Settings then ns.Settings.OpenEditMode = oldOpen end
    ns.ShowDialog, meter.visibility, meter.windowAlpha = oldShow, oldVisibility, oldAlpha
end
-- threat: an event the game can't compare (nil) may be the shown mob's; a member whose
-- values are hidden is left out and the rest still listed, "hidden" only when nobody can be read
do
    local isUnit, exists, detailed, inRaid, sub = env.UnitIsUnit, env.UnitExists, env.UnitDetailedThreatSituation, env.IsInRaid, env.GetNumSubgroupMembers
    local access, accessAll = env.canaccessvalue, env.canaccessallvalues
    local secret = {}
    env.canaccessvalue = function(v) return v ~= secret end
    env.canaccessallvalues = function(...)
        for i = 1, select("#", ...) do if select(i, ...) == secret then return false end end
        return true
    end
    local answer
    env.UnitIsUnit = function() return answer end
    answer = nil
    assert(meterUI.ThreatEventForMob("nameplate3", "targettarget"), "can't compare: kept")
    answer = false
    assert(not meterUI.ThreatEventForMob("nameplate3", "targettarget"), "a readable no: another mob")
    answer = true
    assert(meterUI.ThreatEventForMob("nameplate3", "targettarget"))
    env.UnitIsUnit = function(a, b) return a == b end
    local hidden = {}
    env.IsInRaid, env.GetNumSubgroupMembers = function() return false end, function() return 1 end
    env.UnitExists = function(unit) return unit == "player" or unit == "party1" end
    env.UnitDetailedThreatSituation = function(unit)
        if hidden[unit] then return secret, nil, secret, nil, secret end
        return false, 1, 50, 50, 1000
    end
    hidden.party1 = true
    local list, isHidden = meterUI.CollectThreat("target")
    assert(#list == 1 and not isHidden, "one hidden member: the others still listed")
    hidden.player = true
    list, isHidden = meterUI.CollectThreat("target")
    assert(#list == 0 and isHidden, "nobody readable: hidden")
    env.UnitIsUnit, env.UnitExists, env.UnitDetailedThreatSituation, env.IsInRaid, env.GetNumSubgroupMembers = isUnit, exists, detailed, inRaid, sub
    env.canaccessvalue, env.canaccessallvalues = access, accessAll
end
-- a pooled row no refresh reached gets the Bar Texture when the list hands it out again
do
    local watched = {}
    env.ScrollUtil = { AddAcquiredFrameCallback = function(box, callback, owner)
        assert(type(owner) == "table")
        watched[box] = (watched[box] or 0) + 1
        box.fuiAcquired = callback
    end }
    meterUI.WatchRows(scroll)
    meterUI.WatchRows(scroll)
    assert(watched[scroll] == 1, "watched once")
    local pooled = meterUI.NewSampleRow(scroll)
    local fill = pooled:GetStatusBar():GetStatusBarTexture()
    fill:SetAtlas(meterUI.BLIZZARD_BAR_ATLAS)
    assert(pooled:GetStatusBar().fuiBarTexture == nil)
    scroll.fuiAcquired(scroll, pooled, {}, false)
    assert(fill:GetTexture() == "Bars/Custom" and pooled:GetStatusBar().fuiBarTexture == "Custom", "styled as it is handed out")
    assert(pooled:GetStatusBar().fuiRowBorder, "with its row border")
    env.ScrollUtil = nil
end

-- Header Buttons: unticked ones go, the rest close up; the group's two still wait for a group
do
    local grouped = { env.IsInGroup, env.IsInRaid, env.UnitIsGroupLeader, env.UnitIsGroupAssistant }
    env.IsInGroup, env.IsInRaid = function() return true end, function() return false end
    env.UnitIsGroupLeader, env.UnitIsGroupAssistant = function() return true end, function() return false end
    local was = db.headerButtons
    local function refresh() ui.time = ui.time + 1 meterUI:Refresh() end   -- (one pass per moment)
    local function x(button) return select(4, button:GetPoint(1)) end
    local function groupIcons()
        local shown = {}
        for _, child in ipairs({ window:GetChildren() }) do
            local art = child.FlareUI_Icon and child:IsShown() and child.FlareUI_Icon:GetTexture()
            if type(art) == "string" then
                if art:find("Countdown") then shown.countdown = child elseif art:find("Ready") then shown.ready = child end
            end
        end
        return shown
    end
    db.headerButtons = nil
    refresh()
    local gear, segments, icons = window.SettingsDropdown, window.SessionDropdown, groupIcons()
    local first, step = x(gear), x(segments) - x(gear)
    assert(gear:IsShown() and segments:IsShown() and icons.ready and icons.countdown, "unset: all four")
    assert(step < 0 and x(icons.countdown) == first + 2 * step and x(icons.ready) == first + 3 * step, "one after another")
    db.headerButtons = "ready,segments"
    refresh()
    icons = groupIcons()
    assert(not gear:IsShown() and segments:IsShown() and icons.ready and not icons.countdown, "the ticked ones only")
    assert(x(segments) == first and x(icons.ready) == first + step, "no gaps")
    meterUI.DrawSample(sample, "damage")
    assert(not sample.Icons.settings:IsShown() and x(sample.Icons.segments) == first, "the picture too")
    db.headerButtons = "none"
    refresh()
    assert(not gear:IsShown() and not segments:IsShown() and not next(groupIcons()), "none")
    db.headerButtons = "ready,countdown,segments,settings"
    env.IsInGroup = function() return false end
    refresh()
    assert(gear:IsShown() and segments:IsShown() and not next(groupIcons()), "alone: no group buttons")
    env.IsInGroup, env.IsInRaid, env.UnitIsGroupLeader, env.UnitIsGroupAssistant = unpack(grouped, 1, 4)
    db.headerButtons = was
    refresh()
end
print("PASS: damage meter windows, preview bars, fades, separate threat and instance resets")
