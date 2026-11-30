-- Run from the repository root with Lua 5.1 or LuaJIT.
-- The Damage Meter's live combat timer, through the whole module in a 40-player raid: the group's
-- combat state is polled at most twice a second, a hidden window is never painted, and roster changes and
-- the player's own fight start or end are picked up at once (no wait for the next poll).
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true, combatTimer = true }
local function applyFont(frame, ...) frame:SetFont(...) end
local visibility = {}
function visibility:ElementShown() return true end
function visibility:HasToken() return false end
function visibility:GetMinAlpha() return 0 end
function visibility:GetMaxAlpha() return 100 end
function visibility:GetFadeDelay() return 0 end
function visibility:GetFadeIn() return "instant" end
function visibility:GetFadeOut() return "instant" end
local ns = {
    Dialogs = {}, ShowDialog = noop,
    modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { damagemeter = db } }, ShortNumber = tostring, THREAT_MAX = 999,
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.4, a = 1 },
    BorderEdgeSize = function(_, size) return size end,
    BronzeIcon = { Apply = function(texture, file) texture:SetTexture(file) end, Paint = noop },
    UnitFrames = { Kit = { GetBarTexture = function(name) return "Bars/" .. name end } },
    SetFont = applyFont, SetFontFamily = applyFont,
    GetWantedFont = function(frame) return frame:GetFont() end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    CyrillicTwin = function(face) return "Cyrillic/" .. face end,
    HasCyrillic = function() return false end,
    CopyStrata = function(frame, other) frame:SetFrameStrata(other:GetFrameStrata()) end,
    ApplyShadow = noop, FadeTime = function() return 0 end,
    CharDB = function() return {} end,
    Visibility = visibility,
    IsGamepadUI = function() return false end,
    EditSections = function()
        local rows = {}
        return function(_, settings) for _, setting in ipairs(settings) do rows[#rows + 1] = setting end end, rows
    end,
    LayoutHome = function(layouts, name) layouts[name] = layouts[name] or {}; return layouts[name] end,
}
local media = { IsValid = function() return true end, Fetch = function(_, kind, name) return kind .. "/" .. name end }
local edit = { callbacks = {}, SettingType = { Slider = 1 } }
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
function edit:AddFrame() end
function edit:AddFrameSettings() end
function edit:GetActiveLayoutName() return "Modern" end
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return media end
    if name == "AceEvent-3.0" then return { Embed = noop } end
    if name == "FlareEditMode" then return edit end
    error("unexpected library " .. name)
end

-- the game's answers, counted
local queries, secondsReads, fighting, secretSeconds = 0, 0, true, false
local SECRET = {}
env.canaccessvalue = function(value) return value ~= SECRET end
env.canaccessallvalues = function() return true end
env.C_CVar = { GetCVarBool = function() return true end }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_DamageMeter = {
    IsDamageMeterAvailable = function() return true end,
    GetSessionDurationSeconds = function()
        secondsReads = secondsReads + 1
        if secretSeconds then return SECRET end
        return env.GetTime()
    end,
    ResetAllCombatSessions = noop,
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
-- one raid member, raid40, is in the fight
env.UnitAffectingCombat = function(unit) queries = queries + 1; return unit == "raid40" and fighting end
env.UnitName = function() return "Juniper" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitExists = function() return false end
env.IsInGroup = function() return true end
env.IsInRaid = function() return true end
env.GetNumGroupMembers = function() return 40 end
env.GetNumSubgroupMembers = function() return 4 end
env.UnitIsGroupLeader = function() return false end
env.UnitIsGroupAssistant = function() return false end
env.IsInInstance = function() return false end
env.GetInstanceInfo = function() end
env.time = function() return 1000 end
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
env.MenuUtil = { CreateContextMenu = noop, GetElementText = function(desc) return desc.label end }
env.Menu = { ModifyMenu = noop }

local Widget = getmetatable(env.UIParent)
function Widget:SetLooping(value) self.looping = value end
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
function meter:UpdateShownState() self:SetShown(true) end
function meter:ShouldBeShown() return true end
function meter:ForEachSessionWindow(callback)
    callback(env.DamageMeterSessionWindow1)
    callback(env.DamageMeterSessionWindow2)
end
function meter:HideSessionWindow(frame) frame:Hide() end
function meter:GetWindowAlpha() return 1 end
local function sessionWindow(index, name)
    local window = env.CreateFrame("Frame", "DamageMeterSessionWindow" .. index, meter)
    window:SetSize(320, 190)
    field(window, "Background")
    field(window, "Header")
    field(window, "ScrollBar")
    field(window.ScrollBar, "Thumb")
    local scroll = field(window, "ScrollBox")
    function scroll:ForEachFrame() end
    local title = field(window, "DamageMeterTypeDropdown", "Button")
    title.TypeName = title:CreateFontString()
    title.TypeName:SetText(name)
    field(window, "SettingsDropdown", "Button")
    local segments = field(window, "SessionDropdown", "Button")
    segments.SessionName = segments:CreateFontString()
    window.SessionTimer = window:CreateFontString()
    field(window, "MinimizeButton", "Button")
    field(window, "ResizeButton", "Button")
    function window:IsMinimized() return false end
    function window:GetBarHeight() return 25 end
    function window:GetBarSpacing() return 4 end
    function window:GetTextScale() return 1 end
    function window:ShouldShowBarIcons() return true end
    function window:ShouldUseClassColor() return true end
    function window:GetNumberDisplayType() return env.Enum.DamageMeterNumbers.Compact end
    function window:GetSessionType() return env.Enum.DamageMeterSessionType.Current end
    function window:GetResizeButton() return self.ResizeButton end
    return window
end
local shown, hidden = sessionWindow(1, "Damage Done"), sessionWindow(2, "Healing Done")
hidden:Hide()

ui.time = 0
ui:load("Modules/DamageMeter.lua", ns)
local meterUI = ns.DamageMeter
meterUI.RegisterEvent = noop
meterUI:Init()

-- FlareUI's timer text over each window's Blizzard timer
local function liveText(window)
    for _, region in ipairs(window.regions) do
        local _, rel = region:GetPoint()
        if region.kind == "FontString" and rel == window.SessionTimer then return region end
    end
end
local shownText, hiddenText = assert(liveText(shown)), assert(liveText(hidden))
-- a frame drawn: every shown frame's OnUpdate
local function tick(dt)
    ui.time = ui.time + dt
    for _, widget in ipairs(ui.widgets) do
        if widget:IsShown() and widget:GetScript("OnUpdate") then widget:RunScript("OnUpdate", dt) end
    end
end

-- a roster change: one look over the raid at once, and only the shown window is painted
ui.time = 10
queries, secondsReads = 0, 0
ui:emit("GROUP_ROSTER_UPDATE")
assert(queries == 41, "the player and 40 members once, not " .. queries)
assert(secondsReads == 1, "the hidden window isn't painted: " .. secondsReads)
assert(shownText:IsShown() and shownText:GetText() == "[0:10] " and shown.SessionTimer:GetAlpha() == 0)
assert(hiddenText:GetText() == "")

-- a second of frames: the raid looked at no more than twice a second, the shown window each 0.1 s
for _ = 1, 10 do tick(0.1) end
assert(queries <= 41 * 3, "the raid polled at most twice in a second: " .. queries)
assert(secondsReads == 11, "the shown window painted each tenth of a second: " .. secondsReads)

-- the hidden window shown: painted on the next tick
hidden:Show()
tick(0.1)
assert(secondsReads == 13 and hiddenText:GetText() == "[0:11] ")

-- the raid's fight over: a roster change notices at once and the driver stops
fighting = false
ui:emit("GROUP_ROSTER_UPDATE")
assert(not shownText:IsShown() and shown.SessionTimer:GetAlpha() == 1, "Blizzard's timer back")
queries, secondsReads = 0, 0
for _ = 1, 10 do tick(0.1) end
assert(queries == 0 and secondsReads == 0, "nothing polled out of a fight")

-- the player's own fight: started at once, and its start kept through a roster change
secretSeconds = true   -- the meter's length kept secret: FlareUI's own count shows
ui.time = 20
ui:emit("PLAYER_REGEN_DISABLED")
assert(shownText:IsShown() and shownText:GetText() == "[0:00] ")
ui.time = 23
ui:emit("GROUP_ROSTER_UPDATE")
assert(shownText:GetText() == "[0:03] ", "the fight's start isn't moved by a roster change")
ui:emit("PLAYER_REGEN_ENABLED")
assert(not shownText:IsShown())
queries, secondsReads = 0, 0
for _ = 1, 10 do tick(0.1) end
assert(secondsReads == 0, "the timer stops with the fight")

print("PASS: combat timer bounds roster polling, skips hidden windows and refreshes immediately for roster/player transitions")
