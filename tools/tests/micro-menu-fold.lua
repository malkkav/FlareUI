-- Collapsible Micro Menu (12-03): the arrow folds the menu per character, Blizzard's shows stay folded,
-- and unfolding never brings back a menu that Gamepad Mode hid.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local character = {}
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = { enabled = true }, fcm = { bars = {} }, tweaks = {} }, global = {} },
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.3, a = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    CharDB = function() return character end,
    IsGamepadUI = function() return false end,
}
function ns.db.RegisterCallback() end
local ace = { Embed = noop }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function() return "x" end } end
    if name == "FlareEditMode" then return { SettingType = { Slider = 1 } } end
    return ace
end
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.C_AddOns.IsAddOnLoaded = function() return false end

local box = env.CreateFrame("Frame", "MicroMenuContainer", env.UIParent)
box:SetSize(200, 30)
box:SetPoint("BOTTOMRIGHT", env.UIParent, "BOTTOMRIGHT", 0, 0)
function box:Layout() end
local menu = env.CreateFrame("Frame", "MicroMenu", box)
menu.isHorizontal = true
local gamepadInit, mkbUninit = 0, 0
env.MainActionBar_InitializeGamepad = function() gamepadInit = gamepadInit + 1 end
env.MainActionBar_UnInitializeMKB = function() mkbUninit = mkbUninit + 1 end

setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)
ui:load("Modules/ActionBars.lua", ns)
local AB = ns.ActionBars

-- off: no arrow, the menu untouched
AB.ApplyMicroFold(false)
assert(menu:IsShown() and not _G.FlareUI_MicroMenuToggle)

-- on and open: an arrow, the menu shown
AB.ApplyMicroFold(true)
local arrow = assert(env.FlareUI_MicroMenuToggle, "arrow made")
assert(arrow:IsShown() and menu:IsShown())

-- a click folds it and keeps that per character
arrow:GetScript("OnClick")(arrow)
assert(character.microMenuFolded == true and not menu:IsShown())
-- Blizzard showing it again (after a vehicle) folds it again
menu:Show()
assert(not menu:IsShown(), "folded menu stays folded on Show")
-- a second click opens it
arrow:GetScript("OnClick")(arrow)
assert(character.microMenuFolded == nil and menu:IsShown())

-- switching the option off while folded gives the menu back
arrow:GetScript("OnClick")(arrow)
assert(not menu:IsShown())
AB.ApplyMicroFold(false)
assert(menu:IsShown() and not arrow:IsShown())

-- Gamepad Mode hides the menu while folded: unfolding leaves Blizzard's hide alone
AB.ApplyMicroFold(true)
assert(not menu:IsShown())
env.MainActionBar_InitializeGamepad()
menu:Hide()
assert(gamepadInit == 1)
arrow:GetScript("OnClick")(arrow)
assert(not menu:IsShown(), "unfold never undoes Gamepad Mode's hide")

-- away from home (a vehicle borrows it): no arrow, no fold
character.microMenuFolded = true
menu:Show()
menu:SetParent(env.UIParent)
menu:Show()
AB.ApplyMicroFold(true)
assert(menu:IsShown() and not arrow:IsShown(), "borrowed menu left alone")

print("PASS: collapsible micro menu folds per character, survives Blizzard's shows, respects Gamepad Mode")
