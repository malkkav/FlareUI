-- Run from the repository root with Lua 5.1 or LuaJIT.
-- The Cooldown Manager in Edit Mode: Blizzard's Visibility and Opacity rows leave a viewer's dialog only
-- while they hold their defaults (Modules/CooldownManager.lua), and Blizzard's Opacity comes back after a
-- FlareUI fade (Modules/Visibility.lua).
local H = dofile("tools/tests/perf-helpers.lua")
hooksecurefunc = function(object, method, hook)
    local original = object[method]
    object[method] = function(...)
        original(...)
        hook(...)
    end
end
C_CooldownViewer = {}
C_AddOns = { IsAddOnLoaded = function() return true end }
C_Timer = { After = function() end }
EventUtil = { ContinueOnAddOnLoaded = function() end }
GetCVarBool = function() return true end
CreateFrame = function() return { RegisterEvent = function() end, SetScript = function() end } end
local VIEWER, VISIBLE, OPACITY, SIZE = 20, 4, 5, 1
Enum = {
    EditModeSystem = { CooldownViewer = VIEWER },
    EditModeCooldownViewerSetting = { VisibleSetting = VISIBLE, Opacity = OPACITY, IconSize = SIZE },
    CooldownViewerVisibleSetting = { Always = 0 },
}

local function Row(setting)
    local row = { setting = setting, shown = true }
    function row:IsShown() return self.shown end
    function row:Hide() self.shown = false end
    return row
end
local values = {}
local system = { system = VIEWER, GetSettingValue = function(_, setting) return values[setting] end }
local visible, opacity, size = Row(VISIBLE), Row(OPACITY), Row(SIZE)
local layouts = 0
EditModeSystemSettingsDialog = {
    attachedToSystem = system,
    Settings = {
        GetChildren = function() return visible, opacity, size end,
        Layout = function() layouts = layouts + 1 end,
    },
    -- (Blizzard shows every row again when it builds the dialog)
    UpdateSettings = function() visible.shown, opacity.shown, size.shown = true, true, true end,
}
local dialog = EditModeSystemSettingsDialog

local ns = { modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }) }
assert(loadfile("Modules/CooldownManager.lua"))("FlareUI", ns)
ns.IsGamepadUI = function() return false end
local CM = ns.CooldownManager
local db = { enabled = false, movedFromAuras = true }
ns.db = { profile = { cooldownmanager = db } }

-- off at login, switched on since: not started until the reload
CM:ShouldLoad()
assert(not CM.Started(), "off at login")
db.enabled = true
assert(not CM.Started(), "switched on, the reload still to come")
CM:ShouldLoad()
assert(CM.Started(), "on at login")

CM:Init()
local function open(visibleValue, opacityValue)
    values[VISIBLE], values[OPACITY], values[SIZE] = visibleValue, opacityValue, 3
    layouts = 0
    dialog:UpdateSettings()
end

open(0, 100)
assert(not visible.shown and not opacity.shown, "both rows at their defaults leave the dialog")
assert(size.shown, "Blizzard's other rows stay")
assert(layouts == 1, "the dialog is laid out again")

open(0, 60)
assert(not visible.shown and opacity.shown, "an Opacity the player set stays, to be set back")

open(1, 100)
assert(visible.shown and not opacity.shown, "a viewer hidden by Blizzard's row keeps the row")

db.enabled = false
open(0, 100)
assert(visible.shown and opacity.shown and layouts == 0, "module off: Blizzard's dialog is left alone")
db.enabled = true

system.system = VIEWER + 1
open(0, 100)
assert(visible.shown and opacity.shown and layouts == 0, "another system's dialog is left alone")

-- Always after a fade: Visibility.lua, loaded whole in its own client double, gives Blizzard's Opacity back
do
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local noop = function() end
    local vdb = { elements = { cdm_buffs = { show = "never" } }, groups = { {}, {}, {}, {}, {} } }
    local vns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        db = { profile = { visibility = vdb } },
        modules = {},
        RawHide = function(frame) frame:Hide() end,
        HideFrameSecurely = function(frame, on) frame.FlareUI_Hidden = on or nil end,
    }
    env.UnitExists = function(unit) return unit == "player" end
    env.UnitAffectingCombat = function() return false end
    env.IsInGroup = function() return false end
    env.IsInInstance = function() return false end
    env.IsMounted = function() return false end
    env.UnitOnTaxi = function() return false end
    env.canaccessvalue = function() return true end
    env.Enum = {
        PowerType = { Mana = 0 }, LuaCurveType = { Step = 1 },
        EditModeCooldownViewerSetting = { Opacity = OPACITY },
        EditModeSystem = { CooldownViewer = VIEWER },
        EditModeCooldownViewerSystemIndices = { BuffIcon = 3 },
    }
    env.C_AddOns.IsAddOnLoaded = function() return false end
    env.tContains = function(values, want)
        for _, value in ipairs(values) do if value == want then return true end end
        return false
    end
    H.loadCore(env, vns)
    vns.OrderEditSettings = noop
    local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 } }
    function edit:RegisterCallback() end
    function edit:Defer() return false end
    function edit:RefreshOpenSettings() end
    function edit:AddSystemSettings() end
    function env.LibStub(name)
        if name == "FlareEditMode" then return edit end
        if name == "AceEvent-3.0" then return { Embed = noop } end
        error("unexpected library " .. name)
    end
    env.HelpTip = { Show = noop, framePool = { EnumerateActive = function() return function() end end } }
    env.EventUtil = { ContinueOnAddOnLoaded = noop }
    env.CompactRaidFrameManager_UpdateShown = noop
    env.QuickKeybindFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.QuickKeybindFrame:Hide()
    env.EditModeManagerFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.EditModeManagerFrame:Hide()
    local Widget = getmetatable(env.UIParent)
    function Widget:SetIgnoreParentAlpha(on) self.ignoreParentAlpha = on end

    -- Blizzard's Buff Icon viewer and its own Opacity setting; what it was asked
    local viewer = env.CreateFrame("Frame", "BuffIconCooldownViewer", env.UIParent)
    local opacity, asked = 60, nil
    function viewer:GetSettingValue(setting)
        asked = setting
        if opacity == "error" then error("no value") end
        return opacity
    end
    vns.CooldownManager = { Started = function() return true end, Enabled = function() return true end }
    ui:load("Modules/Visibility.lua", vns)
    local vis = vns.Visibility
    function vis:RegisterEvent() end
    assert(vis:ShouldLoad())
    vis:Init()
    ui:flushTimers()
    assert(viewer:GetAlpha() == 0, "Never: faded by FlareUI")

    asked = nil
    vis:SetShow("cdm_buffs", "always")
    assert(viewer:GetAlpha() == 0.6, "Blizzard's Opacity is given back")
    assert(asked == OPACITY, "from Blizzard's own setting")
    -- not faded since: the alpha it has stays, and the setting isn't asked again
    asked = nil
    viewer:SetAlpha(0.3)
    vis:SetShow("cdm_buffs", "always")
    assert(viewer:GetAlpha() == 0.3 and asked == nil, "a viewer FlareUI never faded keeps the alpha it has")

    opacity = "error"
    vis:SetShow("cdm_buffs", "never")
    vis:SetShow("cdm_buffs", "always")
    assert(viewer:GetAlpha() == 1, "no value: fully shown")
    opacity = 0
    vis:SetShow("cdm_buffs", "never")
    vis:SetShow("cdm_buffs", "always")
    assert(viewer:GetAlpha() == 1, "never left invisible")
end
print("PASS: Cooldown Manager Edit Mode rows and Opacity given back")
