-- Run from the repository root with LuaJIT.
-- Character Sheet Enchants (Modules/CharacterEnchants.lua): a square beside the slot for an enchant, a red X on gear
-- that takes one, the enchant named on hover, nothing while Off, and the "Enchanted: " prefix stripped in any language.
local noOp = function() end

local function Texture()
    local t = { shown = true }
    function t:SetTexture(v) self.texture = v end
    function t:SetAtlas(v) self.atlas = v end
    function t:SetDesaturated(v) self.desaturated = v end
    function t:SetAlpha(v) self.alpha = v end
    function t:SetShown(v) self.shown = v and true or false end
    t.SetAllPoints, t.SetPoint, t.SetColorTexture, t.SetTexCoord = noOp, noOp, noOp, noOp
    return t
end

local function Square()
    local b = { shown = false, scripts = {} }
    function b:CreateTexture() return Texture() end
    function b:SetPoint(...) self.point = { ... } end
    function b:Show() self.shown = true end
    function b:Hide() self.shown = false end
    function b:SetScript(name, fn) self.scripts[name] = fn end
    b.SetSize, b.SetFrameLevel, b.EnableMouse = noOp, noOp, noOp
    return b
end

local slotIDs = { Head = 1, Neck = 2, Shoulder = 3, Shirt = 4, Chest = 5, Waist = 6, Legs = 7, Feet = 8, Wrist = 9,
    Hands = 10, Finger0 = 11, Finger1 = 12, Trinket0 = 13, Trinket1 = 14, Back = 15, MainHand = 16,
    SecondaryHand = 17, Ranged = 18, Tabard = 19 }
local links, lines, itemTypes = {}, {}, {}
local hooks, onEvent = {}, nil
local listening = {}   -- the gear events registered now
local sheet = { shown = true, IsShown = function(self) return self.shown end,
    HookScript = function(_, script, fn) hooks[script] = fn end }
local db = { profile = { tweaks = { charEnchants = "off" } } }
local tip = { text = nil }
function tip:SetOwner(owner) self.owner = owner end
function tip:SetText(text, r, g, b) self.text, self.color = text, { r, g, b } end
tip.Show = noOp

local env = setmetatable({
    ENCHANTED_TOOLTIP_LINE = "Enchanted: %s",
    Enum = { TooltipDataLineType = { ItemEnchantmentPermanent = 15 } },
    CharacterFrame = sheet,
    GameTooltip = tip,
    GameTooltip_Hide = noOp,
    CreateFrame = function(_, _, parent)
        if parent then return Square() end
        return { RegisterEvent = function(_, e) listening[e] = true end,
            RegisterUnitEvent = function(_, e) listening[e] = true end,
            UnregisterEvent = function(_, e) listening[e] = nil end,
            SetScript = function(_, _, fn) onEvent = fn end }
    end,
    GetInventoryItemLink = function(_, id) return links[id] end,
    C_TooltipInfo = { GetInventoryItem = function(_, id) return { lines = lines[id] or {} } end },
    C_Item = { GetItemInfoInstant = function(link) local t = itemTypes[link] or {} return nil, nil, nil, nil, nil, t[1], t[2] end },
}, { __index = _G })
for name, id in pairs(slotIDs) do
    env["Character" .. name .. "Slot"] = { GetID = function() return id end, GetFrameLevel = function() return 3 end }
end

env._G = env
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), db = db }
local chunk = assert(loadfile("Modules/CharacterEnchants.lua"))
setfenv(chunk, env)
chunk("FlareUI", ns)
local CE = ns.CharacterEnchants
onEvent(CE.events, "PLAYER_LOGIN")
assert(hooks.OnShow == CE.Update and hooks.OnHide, "the sheet's OnShow refreshes it")
assert(not listening.UNIT_INVENTORY_CHANGED and not listening.PLAYER_EQUIPMENT_CHANGED, "off: no gear events")

-- gear: an enchanted cloak, a plain chest, a plain neck (takes none), a shield, a wand
links[15] = "|Hitem:100:249:0|h[Cloak]|h"
lines[15] = { { type = 0, leftText = "Cloak" }, { type = 15, leftText = "Enchanted: +3 Agility" } }
links[5] = "|Hitem:101:0:0|h[Vest]|h"
links[2] = "|Hitem:102:0:0|h[Amulet]|h"
links[17] = "|Hitem:103:0:0|h[Shield]|h"
itemTypes[links[17]] = { 4, 6 }
links[18] = "|Hitem:104:0:0|h[Wand]|h"
itemTypes[links[18]] = { 2, 19 }

-- the square's enchant text (what hovering names) while it shows, and the square
local function Shown(name)
    local b = CE.icons[env["Character" .. name .. "Slot"]]
    return b and b.shown and b.text or nil, b
end
local function Hover(name)
    local _, b = Shown(name)
    tip.text = nil
    b.scripts.OnEnter(b)
    return tip.text, tip.color
end

-- Off: nothing made
CE.Update()
assert(next(CE.icons) == nil, "Off adds nothing to the sheet")

-- Show Enchants: Enchanting's icon, no X; beside the left column on the model's side; hover names the enchant in green
db.profile.tweaks.charEnchants = "show"
CE.Update()
assert(listening.UNIT_INVENTORY_CHANGED and listening.PLAYER_EQUIPMENT_CHANGED, "on: the gear events")
local text, back = Shown("Back")
assert(text == "+3 Agility" and back.icon.texture == CE.ICON and not back.mark.shown, tostring(text))
assert(back.point[1] == "LEFT" and back.point[3] == "RIGHT", "towards the model")
local hoverText, hoverColor = Hover("Back")
assert(hoverText == "+3 Agility" and hoverColor[2] == 1, "hover: the enchant, prefix gone, in green")
assert(not Shown("Chest") and not Shown("Neck"), "no enchant: nothing in this mode")

-- Show Missing ticked alone: only the gaps, no enchants
db.profile.tweaks.charEnchants = "missing"
CE.Update()
assert(Shown("Chest") == "No Enchant" and not Shown("Back"), "Show Missing alone: only the gaps")

-- both ticked: a greyed icon under a red X on gear that takes one; never a neck, a wand or an empty slot
db.profile.tweaks.charEnchants = "show,missing"
CE.Update()
assert(Shown("Back") == "+3 Agility" and CE.Mode() == "show,missing")
local chest, chestB = Shown("Chest")
assert(chest == "No Enchant" and chestB.mark.shown and chestB.mark.atlas == CE.MISSING and chestB.icon.desaturated)
local missText, missColor = Hover("Chest")
assert(missText == "No Enchant" and missColor[1] == 1 and missColor[2] < 0.5, "hover: No Enchant in red")
assert(Shown("SecondaryHand") == "No Enchant", "a shield takes one")
assert(not Shown("Neck") and not Shown("Ranged") and not Shown("Feet"))
local _, shield = Shown("SecondaryHand")
assert(shield.point[1] == "BOTTOM", "weapon row: above the slot")

-- a new enchant changes the link: the event repaints it, and the X goes
links[5] = "|Hitem:101:41:0|h[Vest]|h"
lines[5] = { { type = 15, leftText = "+4 All Stats" } }
onEvent(CE.events, "PLAYER_EQUIPMENT_CHANGED")
assert(Shown("Chest") == "+4 All Stats" and not chestB.mark.shown and not chestB.icon.desaturated)

-- an enchant ID whose line isn't in yet: nothing remembered, nothing shown (it waits for the item)
env.Item = { CreateFromItemLink = function() return { IsItemEmpty = function() return false end, ContinueOnItemLoad = noOp } end }
links[10] = "|Hitem:105:900:0|h[Gloves]|h"
CE.Update()
assert(not Shown("Hands") and CE.cache[links[10]] == nil)

-- the item is in, but the game has no line for its enchant: asked once more, not forever
local waits = 0
env.Item = { CreateFromItemLink = function()
    return { IsItemEmpty = function() return false end, ContinueOnItemLoad = function(_, fn)
        waits = waits + 1
        assert(waits < 10, "an enchant with no line asks for its item again and again")
        fn()
    end }
end }
CE.UpdateSlot("Hands", "right", "show")
assert(waits == 1 and not Shown("Hands"), "asked once, nothing shown")
-- the line came in with the item: shown
env.Item.CreateFromItemLink = function()
    return { IsItemEmpty = function() return false end, ContinueOnItemLoad = function(_, fn)
        lines[10] = { { type = 15, leftText = "+5 Fishing" } }
        fn()
    end }
end
CE.UpdateSlot("Hands", "right", "show")
assert(Shown("Hands") == "+5 Fishing", "shown once the item is in")
links[10], lines[10] = nil, nil

-- a Quality of Life row: with the module off, nothing shows
db.profile.tweaks.charEnchants = "show"
db.profile.tweaks.enabled = false
assert(CE.Mode() == "off", "Quality of Life off: off")
db.profile.tweaks.enabled = nil
assert(CE.Mode() == "show")

-- the sheet closed: no gear events until it opens again (its OnShow reads every slot)
sheet.shown = false
hooks.OnHide(sheet)
assert(not listening.UNIT_INVENTORY_CHANGED and not listening.PLAYER_EQUIPMENT_CHANGED, "closed: no gear events")
CE.Update()
assert(not listening.UNIT_INVENTORY_CHANGED, "a setting changed while closed: still none")
sheet.shown = true
hooks.OnShow(sheet)
assert(listening.UNIT_INVENTORY_CHANGED and listening.PLAYER_EQUIPMENT_CHANGED, "open again: the gear events")

-- back to Off: everything hidden
db.profile.tweaks.charEnchants = "off"
CE.Update()
assert(not Shown("Back") and not Shown("Chest"))
assert(not listening.UNIT_INVENTORY_CHANGED and not listening.PLAYER_EQUIPMENT_CHANGED, "off again: events dropped")

-- another language's prefix and colour codes come off
env.ENCHANTED_TOOLTIP_LINE = "Verzaubert: %s"
assert(CE.Bare("Verzaubert: |cff1eff00Kreuzfahrer|r") == "Kreuzfahrer")
print("PASS: character sheet enchants: off, show, missing, hover, weapons row, repaint, waiting items, prefix")
