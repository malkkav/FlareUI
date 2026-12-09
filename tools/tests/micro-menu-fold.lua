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
menu.layoutFramesGoingRight, menu.layoutFramesGoingUp = true, false   -- Edit Mode Order: Default
local gamepadInit, mkbUninit = 0, 0
env.MainActionBar_InitializeGamepad = function() gamepadInit = gamepadInit + 1 end
env.MainActionBar_UnInitializeMKB = function() mkbUninit = mkbUninit + 1 end

setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)
ui:load("Modules/ActionBars.lua", ns)
local AB = ns.ActionBars

-- the menu's buttons: Character, Spellbook, Talents (hidden by Blizzard: a level gate), the Game Menu
local buttons = {}
for i, name in ipairs({ "CharacterMicroButton", "SpellbookMicroButton", "TalentMicroButton", "MainMenuMicroButton" }) do
    local b = env.CreateFrame("Button", name, menu)
    b.layoutIndex = i
    buttons[name] = b
end
local char, spell, talent, game = buttons.CharacterMicroButton, buttons.SpellbookMicroButton, buttons.TalentMicroButton, buttons.MainMenuMicroButton
talent:Hide()
local layouts = 0
function box:Layout() layouts = layouts + 1 end

-- off: no arrow, the menu untouched
AB.ApplyMicroFold(false)
assert(menu:IsShown() and char:IsShown() and not _G.FlareUI_MicroMenuToggle)

-- on and open: an arrow, every button shown
AB.ApplyMicroFold(true)
local arrow = assert(env.FlareUI_MicroMenuToggle, "arrow made")
assert(arrow:IsShown() and menu:IsShown() and char:IsShown() and spell:IsShown())
assert(arrow:GetFrameLevel() >= 510, "above FlareUI's own bars (BorlandC 12-08)")

-- (bron7, Malkkav 12-08) a click folds the menu into the Game Menu button, kept per character
local before = layouts
arrow:GetScript("OnClick")(arrow)
assert(character.microMenuFolded == true and menu:IsShown() and game:IsShown(), "the Game Menu button stays")
assert(not char:IsShown() and not spell:IsShown() and layouts > before, "the rest fold; the box packs again")
-- the arrow sits outside the box (its near edge on the box's far one), beside the button
local point, rel, relPoint = arrow:GetPoint(1)
assert(rel == box and point ~= relPoint, "outside the box, beside the folded button: " .. tostring(point) .. " " .. tostring(relPoint))
-- (Malkkav 12-08) the side follows Edit Mode's Order, as the bag arrow follows Direction, never the screen side.
-- Default: the Game Menu button ends the row on the right, so the arrow sits on the box's left
assert(point == "RIGHT" and relPoint == "LEFT", "Default order: arrow on the left")
menu.layoutFramesGoingRight, menu.layoutFramesGoingUp = false, true   -- Reverse
AB.PlaceMicroArrow()
point, rel, relPoint = arrow:GetPoint(1)
assert(point == "LEFT" and relPoint == "RIGHT", "Reverse order: arrow on the right, wherever the menu sits")
menu.isHorizontal = false   -- Vertical, Reverse: the Game Menu button on top, the arrow below the box
AB.PlaceMicroArrow()
point, rel, relPoint = arrow:GetPoint(1)
assert(point == "TOP" and relPoint == "BOTTOM", "Vertical Reverse: below")
menu.layoutFramesGoingRight, menu.layoutFramesGoingUp = true, false   -- Vertical, Default: above
AB.PlaceMicroArrow()
point, rel, relPoint = arrow:GetPoint(1)
assert(point == "BOTTOM" and relPoint == "TOP", "Vertical Default: above")
menu.isHorizontal = true
AB.PlaceMicroArrow()
-- Blizzard showing a button again (a level up) folds it again
spell:Show()
assert(not spell:IsShown(), "a folded button stays folded on Show")
-- a second click opens it; a button Blizzard hid stays hidden
arrow:GetScript("OnClick")(arrow)
assert(character.microMenuFolded == nil and char:IsShown() and spell:IsShown() and not talent:IsShown())

-- switching the option off while folded gives the buttons back
arrow:GetScript("OnClick")(arrow)
assert(not char:IsShown())
AB.ApplyMicroFold(false)
assert(char:IsShown() and spell:IsShown() and not arrow:IsShown())

-- the menu itself is never hidden: Gamepad Mode's hide stays Blizzard's
AB.ApplyMicroFold(true)
menu:Hide()
arrow:GetScript("OnClick")(arrow)
assert(not menu:IsShown(), "unfold never shows a menu Gamepad Mode hid")
menu:Show()

-- away from home (a vehicle borrows it): no arrow, every button back
character.microMenuFolded = true
AB.ApplyMicroFold(true)
assert(not char:IsShown())
menu:SetParent(env.UIParent)
AB.ApplyMicroFold(true)
assert(char:IsShown() and spell:IsShown() and not arrow:IsShown(), "borrowed menu shows whole")
-- home again: folded again
menu:SetParent(box)
AB.ApplyMicroFold(true)
assert(not char:IsShown() and game:IsShown() and arrow:IsShown())

print("PASS: collapsible micro menu folds into the Game Menu button per character, survives Blizzard's shows, leaves Gamepad Mode's hide alone")
