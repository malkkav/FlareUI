-- Run from the repository root: luajit tools/tests/perf-bags-events.lua
-- Bags.lua loaded whole with client doubles. Work that only matters while a window shows is listened to
-- only then: the character window's gear events and the inspect window's (raid-wide) gear event stop
-- when the window hides and start again when it shows. Junk Coin's grey and the category filter's dimming
-- share one hook on SetItemButtonDesaturated, installed once.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:GetID() return self.id end
function Widget:SetID(id) self.id = id end
function Widget:GetItemButtonIconTexture() return self.Icon end
function Widget:SetDesaturated(value) self.desaturated = value end
env.Enum = { ItemQuality = { Poor = 0, Uncommon = 2 }, ItemClass = { Weapon = 2, Armor = 4 }, ItemBind = { OnEquip = 2 } }
env.canaccessvalue = function() return true end
env.C_Item = {
    IsItemDataCachedByID = function() return true end,
    GetItemInfoInstant = function() return nil, nil, nil, "INVTYPE_HEAD", nil, 4 end,
    GetDetailedItemLevelInfo = function() return 39 end,
    GetItemQualityColor = function() return 1, 1, 1 end,
}
env.GetInventoryItemLink = function(_, slot) if slot == 1 then return "item:11" end end
env.GetInventoryItemID = function(_, slot) if slot == 1 then return 11 end end
env.GetInventoryItemQuality = function() return 3 end
env.UnitExists = function(unit) return unit == "target" end
local addonLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback) addonLoaded[name] = callback end }

-- every hook placed on SetItemButtonDesaturated
local desatHooks = 0
env.SetItemButtonDesaturated = function(button, value) button.Icon:SetDesaturated(value) end
local hook = env.hooksecurefunc
env.hooksecurefunc = function(target, key, callback)
    if target == "SetItemButtonDesaturated" then desatHooks = desatHooks + 1 end
    return hook(target, key, callback)
end

local character = env.CreateFrame("Frame", "CharacterFrame", env.UIParent)
local head = env.CreateFrame("ItemButton", "CharacterHeadSlot", character)
head:SetID(1)
character:Hide()
local inspect = env.CreateFrame("Frame", "InspectFrame", env.UIParent)
inspect.unit = "target"
inspect:Hide()

local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {}, db = { profile = { tweaks = { bagItemLevel = true } } },
    BagModuleOn = function() return true end,
}
ui:load("Modules/Bags.lua", ns)
local Bags = assert(ns.Bags)

-- the frames listening for a gear event
local function listeners(event)
    local n = 0
    for _, frame in ipairs(ui.widgets) do if frame.events[event] then n = n + 1 end end
    return n
end
local function label(parent)
    return ui:find(function(w) return w:GetParent() == parent and w:GetText() == "39" and w:IsShown() end)
end

-- the character window
ui:emit("PLAYER_LOGIN")
assert(listeners("UNIT_INVENTORY_CHANGED") == 0 and listeners("PLAYER_EQUIPMENT_CHANGED") == 0,
    "character window closed: no gear events")
character:Show()
assert(listeners("UNIT_INVENTORY_CHANGED") == 1 and listeners("PLAYER_EQUIPMENT_CHANGED") == 1, "open: listening")
assert(label(head), "open: the worn item's level shows")
-- a gear change while open repaints
local link = env.GetInventoryItemLink
env.GetInventoryItemLink = function() return nil end
ui:emit("PLAYER_EQUIPMENT_CHANGED")
assert(not label(head), "a gear change while open repaints the slot")
env.GetInventoryItemLink = link
character:Hide()
assert(listeners("UNIT_INVENTORY_CHANGED") == 0 and listeners("PLAYER_EQUIPMENT_CHANGED") == 0, "closed again: quiet")
character:Show()
assert(listeners("PLAYER_EQUIPMENT_CHANGED") == 1 and label(head), "opened again: listening and painted")
character:Hide()

-- the inspect window: INSPECT_READY always (it is what opens the window), anyone's gear only while it shows
local inspectSlot = env.CreateFrame("ItemButton", "InspectHeadSlot", inspect)
inspectSlot:SetID(1)
addonLoaded.Blizzard_InspectUI()
assert(listeners("INSPECT_READY") == 1 and listeners("UNIT_INVENTORY_CHANGED") == 0, "inspect closed: no raid gear events")
inspect:Show()
assert(listeners("UNIT_INVENTORY_CHANGED") == 1, "inspect open: listening")
ui:flushTimers()
assert(label(inspectSlot), "inspect open: the item's level shows")
ui:emit("UNIT_INVENTORY_CHANGED", "target")
assert(#ui.timers == 1, "a gear change while open queues a repaint")
ui:flushTimers()
inspect:Hide()
assert(listeners("UNIT_INVENTORY_CHANGED") == 0 and listeners("INSPECT_READY") == 1, "inspect closed again: quiet")
inspect:Show()
assert(listeners("UNIT_INVENTORY_CHANGED") == 1, "inspect opened again: listening")
inspect:Hide()

-- one SetItemButtonDesaturated hook, whatever asks for it and how often
local button = env.CreateFrame("ItemButton", nil, env.UIParent)
button.Icon = button:CreateTexture()
assert(desatHooks == 0, "no hook before a grey is wanted")
Bags.GreyJunk(button, true)
Bags.GreyJunk(button, true)
Bags.HookDesaturate()
assert(desatHooks == 1, "installed once")
env.SetItemButtonDesaturated(button, false)
assert(button.Icon.desaturated == true, "grey junk stays grey after an unlock")
env.SetItemButtonDesaturated(button, true)
assert(button.Icon.desaturated == true, "a locked slot is grey")
Bags.GreyJunk(button, false)
env.SetItemButtonDesaturated(button, false)
assert(button.Icon.desaturated == false, "no longer junk: in colour after an unlock")
print("PASS: gear events only while the character and inspect windows show; one desaturate hook for both greys")
