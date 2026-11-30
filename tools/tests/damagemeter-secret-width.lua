-- Run from the repository root with Lua 5.1 or LuaJIT.
-- The Damage Meter title's click area ends at its text. The game hides a width while the region's
-- anchoring is secret: then the last width read stands in, a header width it hides leaves the size alone,
-- and a title whose width was never read is not resized from a guess. None of it throws.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true }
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

-- a secret number: any sum with it throws, as in the game
local SECRET = setmetatable({}, {
    __add = function() error("arithmetic on a secret number value") end,
    __sub = function() error("arithmetic on a secret number value") end,
})
env.canaccessvalue = function(value) return value ~= SECRET end
env.canaccessallvalues = function() return true end
env.C_CVar = { GetCVarBool = function() return true end }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_DamageMeter = {
    IsDamageMeterAvailable = function() return true end,
    GetSessionDurationSeconds = function() return 0 end,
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
env.UnitAffectingCombat = function() return false end
env.UnitName = function() return "Juniper" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitExists = function() return false end
env.IsInGroup = function() return false end
env.IsInRaid = env.IsInGroup
env.GetNumGroupMembers = function() return 0 end
env.GetNumSubgroupMembers = env.GetNumGroupMembers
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
local windows = {}
function meter:ForEachSessionWindow(callback) for _, window in ipairs(windows) do callback(window) end end
function meter:HideSessionWindow(frame) frame:Hide() end
function meter:GetWindowAlpha() return 1 end
-- the title text's width, as the test sets it
local function sessionWindow(index, width)
    local window = env.CreateFrame("Frame", "DamageMeterSessionWindow" .. index, meter)
    window:SetSize(400, 190)
    field(window, "Background")
    field(window, "Header")
    field(window, "ScrollBar")
    field(window.ScrollBar, "Thumb")
    local scroll = field(window, "ScrollBox")
    function scroll:ForEachFrame() end
    local title = field(window, "DamageMeterTypeDropdown", "Button")
    title.TypeName = title:CreateFontString()
    title.TypeName.textWidth = width
    function title.TypeName:GetUnboundedStringWidth() return self.textWidth end
    title.TypeName:SetText("Damage Done")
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
    windows[#windows + 1] = window
    return window
end
local window = sessionWindow(1, 60)
-- this one's title was secret from the start
local unread = sessionWindow(2, SECRET)

ui:load("Modules/DamageMeter.lua", ns)
local meterUI = ns.DamageMeter
meterUI.RegisterEvent = noop
meterUI:Init()

local dd, name = window.DamageMeterTypeDropdown, window.DamageMeterTypeDropdown.TypeName
local skin = assert(window.FlareUI_DMSkin, "the window is skinned")
-- the header's width, as the test sets it
local headerWidth = 400
function skin:GetWidth() return headerWidth end

-- readable: the click area ends at the text, and grows with it
name:SetText("Damage Done")
local short = dd:GetWidth()
assert(short >= 68 and short < 100, "ends just past the text, not across the header: " .. short)
name.textWidth = 70
name:SetText("Damage Taken")
assert(dd:GetWidth() == short + 10, "the click area follows the text: " .. short .. " -> " .. dd:GetWidth())

-- the title's width turns secret: the last width read stands in
name.textWidth = SECRET
dd:SetSize(1, 22)
name:SetText("Healing Done")
assert(dd:GetWidth() == short + 10, "a secret title width keeps the last size: " .. dd:GetWidth())

-- the header's width turns secret: the size is left alone
headerWidth = SECRET
dd:SetSize(1, 22)
name:SetText("Damage Done")
window:RunScript("OnSizeChanged")
assert(dd:GetWidth() == 1, "a secret header width leaves the size alone")

-- a title never read: no width is guessed
local otherTitle = unread.DamageMeterTypeDropdown
otherTitle:SetSize(5, 22)
otherTitle.TypeName:SetText("Damage Taken")
unread:RunScript("OnSizeChanged")
assert(otherTitle:GetWidth() == 5, "a width never read doesn't resize the title")

print("PASS: a secret title or header width neither throws nor resizes from a guess")
