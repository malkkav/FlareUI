-- Run from the repository root with LuaJIT.
-- Character Sheet Enchants (Modules/CharacterEnchants.lua): the enchant beside its slot, "No Enchant" on gear
-- that takes one, nothing while Off, and the "Enchanted: " prefix stripped in any language.
local noOp = function() end

local function FontString()
    local fs = { shown = false, text = "" }
    function fs:SetText(t) self.text = t end
    function fs:SetTextColor(r, g, b) self.color = { r, g, b } end
    function fs:Show() self.shown = true end
    function fs:Hide() self.shown = false end
    function fs:SetPoint(...) self.point = { ... } end
    fs.SetWordWrap, fs.SetMaxLines, fs.SetWidth, fs.SetJustifyH = noOp, noOp, noOp, noOp
    return fs
end

local slotIDs = { Head = 1, Neck = 2, Shoulder = 3, Shirt = 4, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9,
    Hands = 10, Finger0 = 11, Finger1 = 12, Trinket0 = 13, Trinket1 = 14, Back = 15, MainHand = 16,
    SecondaryHand = 17, Ranged = 18, Tabard = 19 }
local links, lines, itemTypes = {}, {}, {}
local hooks, onEvent = {}, nil
local sheet = { shown = true, IsShown = function(self) return self.shown end,
    HookScript = function(_, _, fn) hooks[#hooks + 1] = fn end }
local db = { profile = { tweaks = { charEnchants = "off" } } }

local env = setmetatable({
    ENCHANTED_TOOLTIP_LINE = "Enchanted: %s",
    Enum = { TooltipDataLineType = { ItemEnchantmentPermanent = 15 } },
    CharacterFrame = sheet,
    CreateFrame = function()
        return { RegisterEvent = noOp, RegisterUnitEvent = noOp, SetScript = function(_, _, fn) onEvent = fn end }
    end,
    GetInventoryItemLink = function(_, id) return links[id] end,
    C_TooltipInfo = { GetInventoryItem = function(_, id) return { lines = lines[id] or {} } end },
    C_Item = { GetItemInfoInstant = function(link) local t = itemTypes[link] or {} return nil, nil, nil, nil, nil, t[1], t[2] end },
}, { __index = _G })
for name, id in pairs(slotIDs) do
    env["Character" .. name .. "Slot"] = { GetID = function() return id end, CreateFontString = function() return FontString() end }
end

env._G = env
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), db = db }
local chunk = assert(loadfile("Modules/CharacterEnchants.lua"))
setfenv(chunk, env)
chunk("FlareUI", ns)
local CE = ns.CharacterEnchants
onEvent(CE.events, "PLAYER_LOGIN")
assert(#hooks == 1, "the sheet's OnShow refreshes it")

-- gear: an enchanted cloak, a plain chest, a plain neck (takes none), a shield, a wand
links[15] = "|Hitem:100:249:0|h[Cloak]|h"
lines[15] = { { type = 0, leftText = "Cloak" }, { type = 15, leftText = "Enchanted: +3 Agility" } }
links[5] = "|Hitem:101:0:0|h[Vest]|h"
links[2] = "|Hitem:102:0:0|h[Amulet]|h"
links[17] = "|Hitem:103:0:0|h[Shield]|h"
itemTypes[links[17]] = { 4, 6 }
links[18] = "|Hitem:104:0:0|h[Wand]|h"
itemTypes[links[18]] = { 2, 19 }

local function Shown(name)
    local fs = CE.texts[env["Character" .. name .. "Slot"]]
    return fs and fs.shown and fs.text or nil, fs
end

-- Off: nothing made
CE.Update()
assert(next(CE.texts) == nil, "Off adds nothing to the sheet")

-- Show Enchants: only the enchant, green, its prefix gone; beside the left column on the model's side
db.profile.tweaks.charEnchants = "show"
CE.Update()
local text, fs = Shown("Back")
assert(text == "+3 Agility" and fs.color[2] == 1 and fs.point[1] == "LEFT" and fs.point[3] == "RIGHT", tostring(text))
assert(not Shown("Chest") and not Shown("Neck"), "no enchant: nothing in this mode")

-- (Malkkav 12-08) Show Missing ticked alone: only the gaps, no green enchants
db.profile.tweaks.charEnchants = "missing"
CE.Update()
assert(Shown("Chest") == "No Enchant" and not Shown("Back"), "Show Missing alone: only the gaps")

-- both ticked: red No Enchant on gear that takes one; never a neck, a wand or an empty slot
db.profile.tweaks.charEnchants = "show,missing"
CE.Update()
assert(Shown("Back") == "+3 Agility" and CE.Mode() == "show,missing")
local chest, chestFs = Shown("Chest")
assert(chest == "No Enchant" and chestFs.color[1] == 1 and chestFs.color[2] < 0.5)
assert(Shown("SecondaryHand") == "No Enchant", "a shield takes one")
assert(not Shown("Neck") and not Shown("Ranged") and not Shown("Feet"))
local _, shieldFs = Shown("SecondaryHand")
assert(shieldFs.point[1] == "BOTTOM", "weapon row: above the slot")

-- a new enchant changes the link: the event repaints it
links[5] = "|Hitem:101:41:0|h[Vest]|h"
lines[5] = { { type = 15, leftText = "+4 All Stats" } }
onEvent(CE.events, "PLAYER_EQUIPMENT_CHANGED")
assert(Shown("Chest") == "+4 All Stats")

-- an enchant ID whose line isn't in yet: nothing remembered, nothing shown (it waits for the item)
env.Item = { CreateFromItemLink = function() return { IsItemEmpty = function() return false end, ContinueOnItemLoad = noOp } end }
links[10] = "|Hitem:105:900:0|h[Gloves]|h"
CE.Update()
assert(not Shown("Hands") and CE.cache[links[10]] == nil)

-- (Malkkav 12-08) a Quality of Life row: with the module off, nothing shows
db.profile.tweaks.charEnchants = "show"
db.profile.tweaks.enabled = false
assert(CE.Mode() == "off", "Quality of Life off: off")
db.profile.tweaks.enabled = nil
assert(CE.Mode() == "show")

-- back to Off: everything hidden
db.profile.tweaks.charEnchants = "off"
CE.Update()
assert(not Shown("Back") and not Shown("Chest"))

-- another language's prefix and colour codes come off
env.ENCHANTED_TOOLTIP_LINE = "Verzaubert: %s"
assert(CE.Bare("Verzaubert: |cff1eff00Kreuzfahrer|r") == "Kreuzfahrer")
print("PASS: character sheet enchants: off, show, missing, weapons row, repaint, waiting items, prefix")
