local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local function noop() end
local Widget = getmetatable(env.UIParent)
function Widget:SetID(id) self.id = id end
function Widget:GetID() return self.id end
function Widget:GetBagID() return self.bagID end
function Widget:GetItemButtonIconTexture() return self.Icon end
function Widget:SetDesaturated(value) self.desaturated = value end
function Widget:SetMatchesSearch(matched) self.matchesSearch = matched end

local items = {
    ["0:1"] = { hyperlink = "|Hitem:100|h[BoE Sword]|h", itemID = 100, quality = 2, stackCount = 1, isBound = false, hasLoot = false },
    ["0:2"] = { hyperlink = "|Hitem:200|h[Soulbound Helm]|h", itemID = 200, quality = 3, stackCount = 1, isBound = true, hasLoot = false },
    ["0:3"] = nil, -- empty slot
    ["0:4"] = { hyperlink = "secret", itemID = "secret", quality = 1, stackCount = 1, isBound = false, hasLoot = false },
}

env.canaccessvalue = function(v) return v ~= "secret" end
env.NUM_BAG_SLOTS, env.NUM_CONTAINER_FRAMES, env.NUM_BAG_FRAMES = 0, 1, 0
env.Enum = {
    BagIndex = { Keyring = -1, ReagentBag = 5 }, ItemQuality = { Poor = 0 },
    ItemBind = { OnEquip = 2 }, ItemClass = { Weapon = 2, Armor = 4, Consumable = 0, Tradegoods = 7, Reagent = 5 },
    InventoryType = { IndexNonEquipType = 0, IndexBagType = 18, IndexQuiverType = 27, IndexAmmoType = 24 },
    ItemReagentSubclass = { Reagent = 1 },
}
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_CVar = { GetCVarBool = function(key) return key == "combinedBags" end }
env.InputUtil = { IsGamepadUIEnabled = function() return ui.gamepad == true end }
env.EventRegistry = env.CreateFrame("Frame")
env.EventRegistry.RegisterCallback = noop
env.UpdateContainerFrameAnchors = noop
env.ItemLocation = { CreateFromBagAndSlot = function(_, bagID, slot) return { bagID = bagID, slotIndex = slot } end }
env.C_TooltipInfo = { GetBagItem = function(bagID, slot) return { bagID = bagID, slot = slot } end }
local equipSets = {
    ["0:2"] = { true, "Enhancement, PvP" },
}
env.C_Container = {
    GetContainerNumSlots = function(bagID) return bagID == 0 and 4 or 0 end,
    GetContainerItemInfo = function(bagID, slot) return items[bagID .. ":" .. slot] end,
    GetContainerItemEquipmentSetInfo = function(bagID, slot)
        local s = equipSets[bagID .. ":" .. slot]
        if s then return s[1], s[2] end
        return false, nil
    end,
}

local combined = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
local buttons = {}
for slot = 1, 4 do
    local b = env.CreateFrame("ItemButton", nil, combined)
    b.bagID = 0
    b:SetID(slot)
    b.Icon = b:CreateTexture()
    buttons[slot] = b
end
combined.EnumerateValidItems = function() return ipairs(buttons) end
combined.UpdateItems = noop
combined.UpdateSearchResults = noop
combined:Show()

local searchBox = env.CreateFrame("EditBox", "BagItemSearchBox", combined)
searchBox:SetText("")

local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {},
    db = { profile = { tweaks = { enabled = true, bagModule = true, bagView = "all" } } },
    GetFontPath = function(face) return face or "font" end,
    SetFont = noop,
    BagModuleOn = function() return true end,
    IsGamepadUI = function() return ui.gamepad == true end,
}
ui:load("Modules/Bags.lua", ns)
local Bags = ns.Bags
Bags:Init()

-- Without Syndicator, Blizzard's search is left alone
searchBox:SetText("boe")
combined:UpdateSearchResults()
assert(Bags.Search.Query() == nil and buttons[1].matchesSearch == nil, "no-op without Syndicator")

-- With Syndicator loaded, queries delegate to Syndicator.Search.CheckItem with base info caching
local baseCalls, pending = 0, true
env.Syndicator = {
    Search = {
        GetBaseInfo = function(data)
            baseCalls = baseCalls + 1
            return { itemLink = data.itemLink, itemID = data.itemID, isBound = data.isBound }
        end,
        CheckItem = function(details, query)
            assert(details.itemLocation and details.itemLocation.bagID ~= nil, "itemLocation attached")
            assert(type(details.tooltipGetter) == "function", "tooltipGetter attached")
            if details.itemID == 200 and pending then return nil end
            if query == "boe" then return not details.isBound end
            if query == "soulbound" then return details.isBound end
            if query == "set" then return details.setInfo ~= nil end
            if query == "enhancement" then
                if details.setInfo then
                    for _, s in ipairs(details.setInfo) do
                        if s.name:lower() == "enhancement" then return true end
                    end
                end
                return false
            end
            return false
        end,
    },
}

assert(Bags.Search.Query() == "boe")
combined:UpdateSearchResults()
assert(buttons[1].matchesSearch == true, "BoE sword matches 'boe'")
assert(buttons[2].matchesSearch == nil, "pending item waits for cache instead of dimming early")
assert(buttons[3].matchesSearch == false, "empty slot dimmed during active search")
assert(buttons[4].matchesSearch == nil, "secret slot left untouched")
assert(baseCalls == 2, "GetBaseInfo built once per readable non-empty slot")

-- Retry resolves pending items once Syndicator returns a boolean; secret slot alone does NOT re-queue timers
pending = false
ui:flushTimers()
assert(buttons[2].matchesSearch == false, "soulbound helm dimmed after cache resolves")
assert(baseCalls == 2, "cached base info reused on retry")
assert(#ui.timers == 0, "secret slot never triggers retry loop")

-- Changing the query reuses cached base info and updates via INVENTORY_SEARCH_UPDATE
searchBox:SetText("  soulbound  ")
ui:emit("INVENTORY_SEARCH_UPDATE")
assert(buttons[1].matchesSearch == false and buttons[2].matchesSearch == true, "query trimmed and re-evaluated")
assert(baseCalls == 2, "base info stayed cached across query changes")
assert(#ui.timers == 0, "no timers queued when all readable slots resolved")

-- Permanently pending item stops retrying after MAX_RETRIES so the timer queue settles
pending = true
searchBox:SetText("boe")
ui:emit("INVENTORY_SEARCH_UPDATE")
local flushes = 0
while #ui.timers > 0 and flushes < 20 do
    flushes = flushes + 1
    ui:flushTimers()
end
assert(flushes == Bags.Search.MAX_RETRIES and #ui.timers == 0, "retries bounded by MAX_RETRIES and timer queue settles")
pending = false

-- Bag updates invalidate the cache and re-apply an active search immediately without needing INVENTORY_SEARCH_UPDATE
items["0:1"] = { hyperlink = "|Hitem:101|h[New Bound Sword]|h", itemID = 101, quality = 3, stackCount = 1, isBound = true, hasLoot = false }
searchBox:SetText("soulbound")
ui:emit("BAG_UPDATE_DELAYED")
assert(buttons[1].matchesSearch == true, "updated item matched immediately on BAG_UPDATE_DELAYED")
assert(baseCalls == 4, "cache cleared on BAG_UPDATE_DELAYED")

-- Equipment set membership is attached to details.setInfo and refreshed on EQUIPMENT_SETS_CHANGED
searchBox:SetText("enhancement")
ui:emit("INVENTORY_SEARCH_UPDATE")
assert(buttons[1].matchesSearch == false and buttons[2].matchesSearch == true, "equipment set name matches slot 2")
equipSets["0:2"] = nil
ui:emit("EQUIPMENT_SETS_CHANGED")
assert(buttons[2].matchesSearch == false, "EQUIPMENT_SETS_CHANGED clears cache and updates set search")

-- Hidden or empty search box disables Syndicator override cleanly
searchBox:Hide()
assert(Bags.Search.Query() == nil, "hidden search box ignored")
searchBox:Show()
searchBox:SetText("   ")
assert(Bags.Search.Query() == nil, "whitespace-only query treated as empty")

-- BankFrame.BankPanel + BankItemSearchBox (created lazily on BANKFRAME_OPENED)
items["6:1"] = { hyperlink = "|Hitem:300|h[Bank BoE Cloak]|h", itemID = 300, quality = 2, stackCount = 1, isBound = false, hasLoot = false }
items["6:2"] = { hyperlink = "|Hitem:200|h[Bank Soulbound Helm]|h", itemID = 200, quality = 3, stackCount = 1, isBound = true, hasLoot = false }
items["6:3"] = nil -- empty bank slot

local bankFrame = env.CreateFrame("Frame", "BankFrame", env.UIParent)
local bankPanel = env.CreateFrame("Frame", nil, bankFrame)
bankFrame.BankPanel = bankPanel
bankPanel.GenerateItemSlotsForSelectedTab = noop
bankPanel.RefreshAllItemsForSelectedTab = noop
bankPanel.UpdateSearchResults = noop
local bankButtons = {}
for slot = 1, 4 do
    local b = env.CreateFrame("ItemButton", nil, bankPanel)
    b.bankTabID = 6
    b.containerSlotID = slot
    function b:GetBankTabID() return self.bankTabID end
    function b:GetContainerSlotID() return self.containerSlotID end
    if slot == 4 then b:Hide() end -- hidden pooled button
    bankButtons[slot] = b
end
-- Blizzard BankPanelMixin:EnumerateValidItems() yields the button as the first return value
bankPanel.EnumerateValidItems = function()
    local i = 0
    return function()
        i = i + 1
        return bankButtons[i]
    end
end
bankPanel:Show()

local bankBox = env.CreateFrame("EditBox", "BankItemSearchBox", bankFrame)
bankBox:SetText("")
bankBox:Show()

local function setBoxText(box, text)
    box:SetText(text)
    if box.scripts and box.scripts.OnTextChanged then box.scripts.OnTextChanged(box, true) end
end

-- BANKFRAME_OPENED lazily hooks BankFrame.BankPanel and BankItemSearchBox
ui:emit("BANKFRAME_OPENED")
setBoxText(bankBox, "boe")
bankPanel:UpdateSearchResults()
assert(Bags.Search.Query() == "boe", "BankItemSearchBox supplies active query while bag box is empty")
assert(bankButtons[1].matchesSearch == true, "bank BoE cloak matches 'boe'")
assert(bankButtons[2].matchesSearch == false, "bank soulbound helm dimmed for 'boe'")
assert(bankButtons[3].matchesSearch == false, "empty bank slot dimmed for 'boe'")
assert(bankButtons[4].matchesSearch == nil, "hidden pooled bank button skipped")

-- Pending item on bank panel retries and resolves cleanly via ApplyAll
pending = true
bankButtons[2].matchesSearch = nil
setBoxText(bankBox, "soulbound")
bankPanel:GenerateItemSlotsForSelectedTab()
assert(bankButtons[1].matchesSearch == false and bankButtons[2].matchesSearch == nil, "pending bank slot waits for retry")
pending = false
ui:flushTimers()
assert(bankButtons[2].matchesSearch == true, "pending bank slot resolves after retry")

-- Active-box state machine: opening Bank (empty->empty programmatic SetText("")) does NOT hijack BagItemSearchBox,
-- while clearing a non-empty BankItemSearchBox (X button: userInput=false, "boe"->"") clears the query cleanly
setBoxText(bankBox, "")
setBoxText(searchBox, "soulbound")
assert(Bags.Search.Query() == "soulbound")
bankBox:SetText("")
if bankBox.scripts and bankBox.scripts.OnTextChanged then bankBox.scripts.OnTextChanged(bankBox, false) end
assert(Bags.Search.Query() == "soulbound", "programmatic empty->empty OnTextChanged on BankItemSearchBox preserves active bag query")
setBoxText(bankBox, "boe")
assert(Bags.Search.Query() == "boe", "most recently edited box wins")
bankBox:SetText("")
if bankBox.scripts and bankBox.scripts.OnTextChanged then bankBox.scripts.OnTextChanged(bankBox, false) end
assert(Bags.Search.Query() == nil, "clicking X (non-empty->empty) on active BankItemSearchBox clears query instead of reviving bag box")
bankBox:Hide()
assert(Bags.Search.Query() == "soulbound", "hiding BankItemSearchBox falls back to shown BagItemSearchBox")
bankBox:Show()

-- PLAYERBANKSLOTS_CHANGED clears cache and re-applies active search to open BankPanel
items["6:1"] = { hyperlink = "|Hitem:301|h[Now Bound Cloak]|h", itemID = 301, quality = 3, stackCount = 1, isBound = true, hasLoot = false }
setBoxText(bankBox, "soulbound")
ui:emit("PLAYERBANKSLOTS_CHANGED")
assert(bankButtons[1].matchesSearch == true, "PLAYERBANKSLOTS_CHANGED invalidates cache and updates bank slot")

print("PASS: Syndicator rich bag & bank search delegation, caching, bounded retry, and safety")
