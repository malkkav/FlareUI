local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local function noop() end
local Widget = getmetatable(env.UIParent)
function Widget:SetID(id) self.id = id end
function Widget:SetHighlightAtlas(atlas) self:SetHighlightTexture(atlas) end

function Widget:GetID() return self.id end
function Widget:GetBagID() return self.bagID end
function Widget:GetItemButtonIconTexture() return self.Icon end
function Widget:SetDesaturated(value) self.desaturated = value end
function Widget:IsProtected() return self.protected == true end
function Widget:IsClampedToScreen() return true end

local createFrame = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = createFrame(kind, name, parent, template)
    if kind == "ItemButton" then
        frame.Icon, frame.IconBorder = frame:CreateTexture(), frame:CreateTexture()
        frame.Count = frame:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        frame.BagIndicator = frame:CreateTexture()
    end
    return frame
end
env.Mixin = function(target, source) for key, value in pairs(source) do target[key] = value end end
env.SetItemButtonTexture = function(button, texture) button.Icon:SetTexture(texture) end
env.SetItemButtonCount = function(button, count) button.Count:SetText(count) end
env.SetItemButtonDesaturated = function(button, value) button.Icon:SetDesaturated(value) end
env.GameTooltip.IsOwned = function(self, owner) return self:GetOwner() == owner end
env.GameTooltip.SetInventoryItem = function(self, unit, slot) self.inventory = { unit, slot } end
env.GameTooltip.AddDoubleLine = function(self, key, value) self:AddLine(key .. "=" .. value) end
env.GameTooltip_Hide = function() env.GameTooltip:Hide() end
env.GameTooltip_SetTitle = function(tooltip, label) tooltip.lines = { label } end
env.GameTooltip_AddNormalLine = function(tooltip, label) tooltip:AddLine(label) end
env.GameTooltip_AddColoredLine = env.GameTooltip_AddNormalLine
env.NumberFontNormal = "Native Counts"
env.GetMoney = function() return 12345 end
env.GetMoneyString = function(value) return value .. "c" end
env.RAID_CLASS_COLORS = { MAGE = { colorStr = "ff55aaff" } }
env.GetCursorInfo = function() return ui.cursor ~= nil and "item" or nil end
env.CursorHasItem = function() return ui.cursor ~= nil end
env.ResetCursor = function() ui.resetCursor = true end
env.PutItemInBag = function(slot) ui.putInBag = slot end
env.PickupBagFromSlot = function(slot) ui.pickedBag = slot end
env.GetInventoryItemTexture = function(_, id) if id == 21 then return 123 end end
env.GetInventorySlotInfo = function() return 21, 345 end
env.UnitExists = function(unit) return unit == "target" end
env.UnitIsDeadOrGhost = function() return ui.dead == true end
env.canaccessvalue = function() return true end
env.NUM_BAG_SLOTS, env.NUM_CONTAINER_FRAMES, env.NUM_BAG_FRAMES = 2, 1, 2
env.Constants = { InventoryConstants = { NumReagentBagSlots = 1 } }
env.Enum = {
    BagIndex = { Keyring = -1, ReagentBag = 5 }, ItemQuality = { Poor = 0 },
    ItemBind = { OnEquip = 2 }, ItemClass = { Weapon = 2, Armor = 4, Consumable = 0, Tradegoods = 7, Reagent = 5 },
    InventoryType = { IndexNonEquipType = 0, IndexBagType = 18, IndexQuiverType = 27, IndexAmmoType = 24 },
    ItemReagentSubclass = { Reagent = 1 },
}
env.GetKeyRingSize = function() return 0 end
env.C_AddOns.IsAddOnLoaded = function(name) return name == ui.bagAddon end
env.C_CVar = { GetCVarBool = function(key) return key == "combinedBags" end }
env.InputUtil = { IsGamepadUIEnabled = function() return ui.gamepad == true end }
env.C_Bank = { ShouldUsePlayerBagsInBank = function() return true end }
env.EventRegistry = env.CreateFrame("Frame")
env.UpdateContainerFrameAnchors = noop
local addonLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback) addonLoaded[name] = callback end }
local sorts, opens = 0, {}
local contents = {
    [1] = { itemID = 11, hyperlink = "item:11", quality = 3, stackCount = 1 },
    [2] = { itemID = 12, hyperlink = "item:12", quality = 0, stackCount = 1 },
    [3] = { itemID = 13, hyperlink = "item:13", quality = 1, stackCount = 3 },
    [4] = { itemID = 14, hyperlink = "item:14", quality = 1, stackCount = 1 },
}
env.C_Container = {
    GetContainerNumSlots = function(id) return id == 0 and 8 or 0 end,
    GetContainerItemInfo = function(bag, slot) if bag == 0 then return contents[slot] end end,
    GetContainerItemQuestInfo = function(_, slot) return { isQuestItem = slot == 4 } end,
    GetContainerItemEquipmentSetInfo = function(bag, slot) return bag == 0 and slot == 1, "PvP" end,
    ContainerIDToInventoryID = function(id) return 20 + id end,
    SortBags = function() sorts = sorts + 1 end,
    UseContainerItem = function(bag, slot)
        assert(bag == 0)
        opens[#opens + 1] = contents[slot].itemID
        if slot == 3 then contents[slot] = nil end
    end,
}
local function itemID(value) return tonumber(tostring(value):match("%d+")) end
env.C_Item = {
    GetItemInfoInstant = function(value)
        local id = itemID(value)
        return id, nil, nil, id == 11 and "INVTYPE_CHEST" or "", nil,
            id == 11 and 4 or id == 13 and 7 or id == 14 and 0 or 12
    end,
    GetItemInventoryTypeByID = function(id) return id == 11 and 5 or 0 end,
    IsItemDataCachedByID = function() return true end,
    GetDetailedItemLevelInfo = function(value) return itemID(value) == 11 and 39 or nil end,
    GetItemQualityColor = function(q) return q == 3 and 0 or 0.6, 0.4, 1 end,
    GetItemInfo = function(value)
        return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, itemID(value) == 11 and 2 or nil
    end,
}
env.C_TransmogCollection = {
    GetItemInfo = function(link) assert(link == "item:11"); return 100, 500 end,
    GetSourceInfo = function(id) assert(id == 500); return { isCollected = ui.collected } end,
    GetAppearanceInfoBySource = function() return { appearanceIsCollected = false } end,
    PlayerCanCollectSource = function() return true, true end,
}

local combined = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
combined:SetSize(460, 200)
combined.left = 300
combined.MoneyFrame = env.CreateFrame("Frame", nil, combined)
for _, key in ipairs({ "GoldButton", "SilverButton", "CopperButton" }) do
    local coin = env.CreateFrame("Button", nil, combined.MoneyFrame)
    coin.Text = coin:CreateFontString(nil, "OVERLAY", "Native Coin Font")
    combined.MoneyFrame[key] = coin
end
local items = {}
for slot = 1, 5 do
    local button = env.CreateFrame("ItemButton", nil, combined)
    button:SetID(slot)
    button.bagID = 0
    button:SetSize(37, 37)
    items[slot] = button
end
combined.UpdateItems = noop
function combined:EnumerateValidItems() return ipairs(items) end
local search = env.CreateFrame("EditBox", "BagItemSearchBox", combined)
local sort = env.CreateFrame("Button", "BagItemAutoSortButton", combined)
sort:SetSize(26, 18)
function combined:UpdateSearchBox()
    search:ClearAllPoints()
    search:SetPoint("TOPLEFT", self, "TOPLEFT", 62, -37)
    search:SetWidth(330)
end
combined:UpdateSearchBox()
local separ = env.CreateFrame("Frame", "ContainerFrame1", env.UIParent)
separ.EnumerateValidItems = function() return noop end
separ:Hide()
local bank = env.CreateFrame("Frame", "BankFrame", env.UIParent)
local bankPanel = env.CreateFrame("Frame", nil, bank)
bank.BankPanel = bankPanel
bankPanel:SetSize(560, 480)
bankPanel.purchasedBankTabData = { { ID = 102 }, { ID = 101 } }
bankPanel.GenerateItemSlotsForSelectedTab = noop
local bankItems = {}
for i, data in ipairs({ { 101, 2 }, { 102, 1 }, { 101, 1 } }) do
    local item = env.CreateFrame("ItemButton", nil, bankPanel)
    item:SetSize(40, 40)
    item.GetBankTabID = function() return data[1] end
    item.GetContainerSlotID = function() return data[2] end
    bankItems[i] = item
end
function bankPanel:EnumerateValidItems()
    local index = 0
    return function()
        index = index + 1
        return bankItems[index]
    end
end
bank:Hide()
local character = env.CreateFrame("Frame", "CharacterFrame", env.UIParent)
local head = env.CreateFrame("ItemButton", "CharacterHeadSlot", character)
head:SetID(1)
character:Hide()
env.GetInventoryItemLink = function(_, slot) if slot == 1 then return "item:11" end end
env.GetInventoryItemID = function(_, slot) if slot == 1 then return 11 end end
env.GetInventoryItemQuality = function() return 3 end
env.OpenAllBags = function(owner) ui.openOwner = owner end
env.CloseAllBags = function(owner) ui.closeOwner = owner end
local inspect = env.CreateFrame("Frame", "InspectFrame", env.UIParent)
inspect.unit = "target"
local inspectSlot = env.CreateFrame("ItemButton", "InspectHeadSlot", inspect)
inspectSlot:SetID(1)
env.InspectLevelText = inspect:CreateFontString()
env.C_PaperDollInfo = { GetInspectItemLevel = function(unit) assert(unit == "target"); return 33.6 end }

local db = {
    bagView = "all", bagFilters = "buttons", bagAutoSort = true, bagAutoOpen = true, bagButtons = true,
    bagJunkIcon = true, bagItemLevel = true, bagUncollected = true, bagBoE = true, bagPlainEmpty = true, bagSetIcon = true,
    bankColumns = 10, bankGaps = true, bankTight = true,
    bagItemFont = { face = "Test", flags = "NONE", size = 15 },
    bagMoneyFont = { face = "Test", size = 13 },
}
local char = {}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {}, db = { profile = { tweaks = db } },
    IsGamepadUI = env.InputUtil.IsGamepadUIEnabled,
    BagModuleOn = function() return true end,
    CharDB = function() return char end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFont = function(font, ...) font:SetFont(...) end,
    ApplyShadow = noop,
    BORDER_COLOR = env.CreateColor(0.7, 0.5, 0.3, 1),
}
env.LibStub = function(name)
    assert(name == "LibSharedMedia-3.0")
    return { Fetch = function(_, _, value) return "Media/" .. value end }
end
ui:load("Modules/Bags.lua", ns)
local bags = ns.Bags
assert(bags:ShouldLoad())
bags:Init()
bags:Refresh()
-- (12-18 audit B4) the pointer passing over NPCs: no work without the keyring or crafting bag in the backpack
assert(not bags.bagEvents:IsEventRegistered("CURSOR_CHANGED"), "no cursor event with neither in the backpack")
do
    local slots = env.C_Container.GetContainerNumSlots
    env.C_Container.GetContainerNumSlots = function(id) return id == 5 and 16 or slots(id) end
    db.bagReagent = true
    bags.WatchCursor()
    assert(bags.bagEvents:IsEventRegistered("CURSOR_CHANGED"), "the crafting bag follows the cursor")
    db.bagReagent = nil
    env.C_Container.GetContainerNumSlots = slots
    bags.WatchCursor()
    assert(not bags.bagEvents:IsEventRegistered("CURSOR_CHANGED"), "off again")
end
assert(db.bagView == "filters" and db.bagFilters == nil, "legacy category options migrate once")
local function overlay(slot)
    return assert(ui:find(function(w) return w:GetParent() == items[slot] and w.ilvl end))
end
local weapon, junk, empty = overlay(1), overlay(2), overlay(5)
assert(weapon.ilvl:GetText() == "39" and weapon.ilvl:IsShown() and weapon.eye:IsShown() and weapon.boe:IsShown())
-- Equipment Set Icon: the shield on the item in a set only
assert(weapon.set:IsShown() and not junk.set:IsShown() and not empty.set:IsShown())
-- the padlock: FlareUI's own white one with a black outline
do
    local w, h = weapon.set:GetSize()
    assert(w == 16 and h == 16, "16 px")
    assert(tostring(weapon.set:GetTexture()):find("SetLock", 1, true), "the white padlock")
end
-- Reverse Bag Fill in a category section: the rows turned round, the short one at the bottom, left to right
do
    local placed, spots = {}, {}
    local function at(n, col, y)
        local b = env.CreateFrame("Frame", nil, env.UIParent)
        placed[n] = { button = b, col = col, y = y }
        spots[n] = function() local _, _, _, x, py = b:GetPoint(1) return x, py end
    end
    at(1, 0, 100) at(2, 1, 100) at(3, 2, 100) at(4, 0, 140)
    at(5, 0, 300)
    bags.ReverseSection(placed, 1, 4, env.UIParent, 40, 3)
    local x, y = spots[1]()
    assert(x == -80 and y == 140, "the first one top left")
    x, y = spots[4]()
    assert(x == -80 and y == 100, "the short row at the bottom, from the left")
    assert(placed[5].button and not placed[1].button, "other sections stay")
    bags.ReverseSection(placed, 6, 5, env.UIParent, 40, 3)
end
-- Colour by Rarity starts at green
assert(bags.RARITY_FROM == 2)
-- the BoE mark takes the Item Level font and stays green, Blizzard's font back on Default
do
    local green = function() local r, g, b = weapon.boe:GetTextColor() return r == 0.12 and g == 1 and b == 0.12 end
    assert(green())
    bags.StyleBoE(weapon.boe, { bagItemLevelFont = { face = "Test", size = 17 } })
    local path, size = weapon.boe:GetFont()
    assert(path == "Fonts/Test" and size == 17 and green())
    bags.StyleBoE(weapon.boe, { bagItemLevelFont = { face = "" } })
    assert(green())
end
assert(junk.junk:IsShown() and not junk.ilvl:IsShown() and empty.plain:IsShown())
-- Plain Empty Slots drawn on the button, under its highlight and the bag bar's BagIndicator, not on the overlay above them
assert(empty.plain:GetParent() == items[5], "the plain slot sits on the button itself")
-- Junk Coin greys the junk's icon, and keeps it grey after Blizzard unlocks the slot
assert(items[2].Icon.desaturated == true and not items[1].Icon.desaturated, "junk in grey, gear in colour")
env.SetItemButtonDesaturated(items[2], false)
assert(items[2].Icon.desaturated == true, "still grey after an unlock")
db.bagJunkIcon = false
bags:Refresh()
assert(not items[2].Icon.desaturated, "Junk Coin off: in colour again")
db.bagJunkIcon = true
bags:Refresh()
-- ... and a locked slot keeps its padlock
do
    local secured, extended = env.IsAccountSecured, items[5].IsExtended
    items[5].IsExtended = function() return true end
    env.IsAccountSecured = function() return false end
    bags:Refresh()
    assert(not empty.plain:IsShown())
    env.IsAccountSecured = function() return true end
    bags:Refresh()
    assert(empty.plain:IsShown())
    env.IsAccountSecured, items[5].IsExtended = secured, extended
    bags:Refresh()
end
assert(items[1].IconBorder:GetAlpha() == 0 and weapon.border:GetBackdrop().edgeSize == 8)
assert(items[1].Count:GetFont() == "Fonts/Test")
assert(combined.MoneyFrame.GoldButton.Text:GetFont() == "Fonts/Test")

local function filter(key)
    return ui:find(function(w) return w.key == key and w:IsVisible() end)
end
assert(filter("equipment") and filter("resources"), "wide backpacks use inline filters")
filter("equipment"):Click()
assert(not items[1].Icon.desaturated and items[2].Icon.desaturated and overlay(2).filterShade:IsShown())
env.SetItemButtonDesaturated(items[2], false)
assert(items[2].Icon.desaturated, "native unlock keeps an active category dim")
filter("equipment"):Click("RightButton")
assert(not overlay(2).filterShade:IsShown() and not items[3].Icon.desaturated, "a cleared filter puts the colour back")
assert(items[2].Icon.desaturated, "a cleared filter leaves Junk Coin's grey on the junk")
-- Equipment Sets: its button only while you have a set; it dims all but the items in one
do
    assert(not filter("sets"), "no set saved: no button")
    local was, ids = env.C_EquipmentSet, { 1 }
    env.C_EquipmentSet = { GetEquipmentSetIDs = function() return ids end, GetEquipmentSetInfo = function() return "Tank" end }
    ui:emit("EQUIPMENT_SETS_CHANGED")
    assert(filter("sets"), "a set saved: the button comes")
    local at = function(key) return select(4, filter(key):GetPoint(1)) end
    assert(at("equipment") < at("sets") and at("sets") < at("resources"), "after Equipment")
    filter("sets"):Click()
    assert(not items[1].Icon.desaturated and items[3].Icon.desaturated, "only the item in a set stays lit")
    ids = {}
    ui:emit("EQUIPMENT_SETS_CHANGED")
    assert(not filter("sets") and not items[3].Icon.desaturated, "the last set deleted: the filter clears")
    env.C_EquipmentSet = was
end
-- the row of buttons stays while the search box keeps 90
do
    local width = 230
    repeat width = width + 1; combined:SetWidth(width); combined:UpdateSearchBox() until filter("equipment") or width > 460
    assert(filter("equipment") and search:GetWidth() == 90, "search " .. search:GetWidth())
end
combined:SetWidth(230)
combined:UpdateSearchBox()
assert(not filter("equipment"))
local mainFilter = ui:find(function(w) return w:GetParent() == combined and w.edge and w:IsShown() end)
mainFilter:Click()
assert(filter("resources"), "narrow backpacks use a filter drawer")
filter("resources"):Click()
assert(items[1].Icon.desaturated and not items[3].Icon.desaturated)
db.bagView = "all"
bags:Refresh()
assert(not mainFilter:IsShown() and not items[1].Icon.desaturated)
db.bagThickBorders, db.bagSkinSlots = true, false
bags:Refresh()
assert(items[1].IconBorder:GetAlpha() == 1 and not weapon.border:IsShown())
db.bagSkinSlots = true
ui.collected = true
ui:emit("TRANSMOG_COLLECTION_UPDATED")
ui:emit("TRANSMOG_COLLECTION_SOURCE_ADDED")
ui:flushTimers()
assert(not weapon.eye:IsShown() and weapon.border:GetBackdrop().edgeSize == 16)

local firstBag = env.FlareUI_BagButton1
assert(firstBag:GetPoint() == "TOPRIGHT" and firstBag.Icon:GetTexture() == 123)
firstBag:RunScript("OnEnter")
assert(env.GameTooltip.inventory[2] == 21)
firstBag:RunScript("OnLeave")
assert(not env.GameTooltip:IsShown() and ui.resetCursor)
firstBag:Click()
assert(ui.pickedBag == 21)
ui.cursor = true
firstBag:Click()
assert(ui.putInBag == 21)
ui.cursor = nil
-- the bag buttons follow bag and gear changes only while the backpack shows; opening it repaints them
do
    local events = assert(bags.bagButtonEvents)
    assert(events:IsEventRegistered("BAG_UPDATE_DELAYED") and events:IsEventRegistered("PLAYER_EQUIPMENT_CHANGED"), "open: listening")
    combined:Hide()
    assert(not events:IsEventRegistered("BAG_UPDATE_DELAYED") and not events:IsEventRegistered("PLAYER_EQUIPMENT_CHANGED"),
        "closed: no bag or gear events")
    local texture = env.GetInventoryItemTexture
    env.GetInventoryItemTexture = function(_, id) if id == 21 then return 456 end end
    combined:Show()
    assert(events:IsEventRegistered("BAG_UPDATE_DELAYED") and firstBag.Icon:GetTexture() == 456, "opened: listening and repainted")
    env.GetInventoryItemTexture = texture
    ui:emit("PLAYER_EQUIPMENT_CHANGED")
    assert(firstBag.Icon:GetTexture() == 123, "a gear change while open repaints")
end

combined:Hide()
combined:Show()
separ:Show()
ui:flushTimers()
assert(sorts == 1, "multiple opened bags coalesce their cleanup")
combined:Hide()
combined:Show()
ui:flushTimers()
assert(sorts == 1, "rapid reopen is throttled")
ui.time = 102
bank:Show()
combined:Hide()
combined:Show()
ui:flushTimers()
assert(sorts == 1, "open bank inhibits sorting")
bankPanel:GenerateItemSlotsForSelectedTab()
local _, _, _, x, y = bankItems[2]:GetPoint()
local _, _, _, nextX, nextY = bankItems[3]:GetPoint()
assert(x == nextX and y == -63 and nextY == -120)
assert(select(4, bankItems[1]:GetPoint()) == x + 45)
db.bankColumns, db.bankTight, db.bankGaps = 0, false, false
bags.Bank.Refresh()
assert(select(4, bankItems[3]:GetPoint()) == select(4, bankItems[2]:GetPoint()) + 53)
assert(not bags.Bank.owned)
bank:Hide()

env.UnitCastingInfo, env.UnitChannelInfo = function() end, function() end
contents[2].hasLoot, contents[3].hasLoot = true, true
ui.combat = true
bags.AutoOpen.Next()
assert(#opens == 0)
local waiter = assert(bags.AutoOpen.waiter, "blocked: it waits")
assert(waiter:IsEventRegistered("PLAYER_REGEN_ENABLED") and waiter:IsEventRegistered("LOOT_CLOSED"))
ui.combat = false
env.SpellIsTargeting = function() return true end
bags.AutoOpen.Next()
assert(#opens == 0, "a kit waiting for its item")
env.SpellIsTargeting = nil
-- the fight over: opened with no bag change
waiter:RunScript("OnEvent", "PLAYER_REGEN_ENABLED")
assert(not waiter:IsEventRegistered("LOOT_CLOSED"), "and it listens no more")
for _ = 1, 3 do if #opens == 0 then ui:flushTimers() end end
bags.AutoOpen.Next()
assert(#opens == 1 and opens[1] == 12)
for _ = 1, 12 do ui:flushTimers() end
assert(table.concat(opens, ",") == "12,12,13" and bags.AutoOpen.skip[12] and not bags.AutoOpen.skip[13],
    "a locked or unchanged item is tried twice, then skipped for the session: " .. table.concat(opens, ","))
-- clams: no loot flag, only the tooltip's line; read once per item, a "no" kept only with the item's data in
do
    local A, cached, reads, class = bags.AutoOpen, false, 0, 15
    local was = { env.ITEM_OPENABLE, env.C_TooltipInfo, env.C_Item.IsItemDataCachedByID, env.C_Item.GetItemInfoInstant }
    local lines = {}
    env.ITEM_OPENABLE = "<Right Click to Open>"
    env.C_TooltipInfo = { GetBagItem = function() reads = reads + 1 return { lines = lines } end }
    env.C_Item.IsItemDataCachedByID = function() return cached end
    env.C_Item.GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, class end
    local clam = { itemID = 7973, hasLoot = false }
    assert(not A.Openable(0, 1, clam) and A.opens[7973] == nil, "not loaded yet: asked again")
    lines = { { leftText = "Big-mouth Clam" }, { leftText = "<Right Click to Open>" } }
    assert(A.Openable(0, 1, clam) and A.Openable(0, 1, clam) and reads == 2, "opens, read once")
    lines, cached = {}, true
    assert(not A.Openable(0, 1, { itemID = 5 }) and not A.Openable(0, 1, { itemID = 5 }) and reads == 3, "a no is kept")
    class = 4
    assert(not A.Openable(0, 1, { itemID = 6 }) and reads == 3, "armour is never read")
    env.ITEM_OPENABLE, env.C_TooltipInfo, env.C_Item.IsItemDataCachedByID, env.C_Item.GetItemInfoInstant = unpack(was, 1, 4)
end
-- a loot still open half a second later (no Auto Loot): the item isn't judged until it closed
do
    local loot, A = env.LootFrame, bags.AutoOpen
    env.LootFrame = env.CreateFrame("Frame", nil, env.UIParent)
    env.LootFrame:Hide()
    A.skip[12], opens = nil, {}
    local use = env.C_Container.UseContainerItem
    env.C_Container.UseContainerItem = function(_, slot) opens[#opens + 1] = contents[slot].itemID env.LootFrame:Show() end
    A.Next()
    assert(#opens == 1)
    local id = opens[1]
    ui:flushTimers()
    assert(A.busy and not A.skip[id], "waits for the loot to close")
    env.LootFrame:Hide()
    ui:flushTimers()
    ui:flushTimers()
    assert(A.skip[id], "then judged")
    env.C_Container.UseContainerItem, env.LootFrame = use, loot
    ui:flushTimers()
    ui:flushTimers()
end
-- (12-18 audit B3) beside another bag addon (FlareUI's bag code off) its own listener runs it, only while on
do
    local was = bags.initialized
    bags.initialized = nil
    bags.AutoOpen.Listen()
    assert(bags.AutoOpen.listening == true and bags.AutoOpen.frame:IsEventRegistered("BAG_UPDATE_DELAYED"), "listens beside a bag addon")
    db.bagAutoOpen = false
    bags.AutoOpen.Listen()
    assert(not bags.AutoOpen.frame:IsEventRegistered("BAG_UPDATE_DELAYED"), "off: no listener")
    db.bagAutoOpen = true
    bags.initialized = was
    bags.AutoOpen.Listen()
    assert(not bags.AutoOpen.frame:IsEventRegistered("BAG_UPDATE_DELAYED"), "FlareUI's bags run it themselves")
end

ui:emit("PLAYER_LOGIN")
-- the character window never opens or closes the bags: Blizzard's openers run from
-- FlareUI leave the crafting bag window FlareUI's, and the next bank visit blocks every item use
local openAll, closeBackpack, anyOpen = env.OpenAllBags, env.CloseBackpack, env.IsAnyBagOpen
env.OpenAllBags = function() error("FlareUI opened the bags") end
env.CloseBackpack = function() error("FlareUI closed the backpack") end
env.IsAnyBagOpen = function() return false end
character:Show()
ui:flushTimers()
local headLabel = ui:find(function(w) return w:GetParent() == head and w:GetText() == "39" end)
assert(headLabel and headLabel:IsShown())
character:Hide()
ui:flushTimers()
env.OpenAllBags, env.CloseBackpack, env.IsAnyBagOpen = openAll, closeBackpack, anyOpen
env.ContainerFrameSettingsManager = nil
addonLoaded.Blizzard_InspectUI()
ui:emit("INSPECT_READY")
ui:flushTimers()
local average = ui:find(function(w) return w:GetParent() == inspect and w:GetText() == "Item Level 34" end)
assert(average and average:IsShown())
assert(ui:find(function(w) return w:GetParent() == inspectSlot and w:GetText() == "39" and w:IsShown() end))
db.bagItemLevel = false
bags.UpdateInspectLevels()
assert(not average:IsShown())

db.bagItemLevel, db.bagView, db.bagColumns = true, "rows", 8
db.bagKeyring, db.bagReagent, db.petFood = true, true, true
local sample = bags.CreateSample(env.UIParent)
local width, height = bags.DrawSample(sample)
assert(width > sample.panel:GetWidth() and height > sample.panel:GetHeight() and #sample.bagButtons == 3)
assert(sample.sectionHeaders.equipment:IsShown() and sample.sectionHeaders[-1]:IsShown())
assert(ui:find(function(w) return w.ilvl and w.ilvl:IsShown() and w.ilvl:GetText() == "31" end))
db.bagView, db.bagButtons, db.bagReagent, db.bagKeyring = "filters", false, false, false
bags.DrawSample(sample)
assert(not sample.bagButtons[1]:IsShown() and not sample.sectionHeaders.equipment:IsShown())

local gold = combined.MoneyFrame.GoldButton
env.Syndicator = {
    API = {
        GetAllCharacters = function() return { "One", "Two", "Away" } end,
        GetCharacter = function(name)
            return { details = { character = name, realmNormalized = name == "Away" and "other" or "home", className = "MAGE" },
                money = name == "Two" and 20 or 10 }
        end,
        GetAllGuilds = function() return { "Guild" } end,
        GetGuild = function() return { details = { realmNormalized = "home", guild = "Guild", show = { gold = true } }, money = 100 } end,
    },
    Utilities = { GetConnectedRealms = function() return { "home" } end },
}
env.GameTooltip.lines = {}
gold:RunScript("OnEnter")
assert(env.GameTooltip:IsShown() and env.GameTooltip.lines[1] == "Gold on This Realm=130c")
assert(env.GameTooltip.lines[3] == "<Guild>=100c" and env.GameTooltip.lines[4]:find("Two", 1, true))
gold:RunScript("OnLeave")
assert(not env.GameTooltip:IsShown())
-- Combine Empty Slots: a special bag's free slots are counted apart, locked slots aren't free at all
do
    local container, secured = env.C_Container, env.IsAccountSecured
    local family = { [0] = 0, [1] = 4, [2] = 0 }
    env.C_Container = setmetatable({
        GetContainerItemInfo = function(bag, slot) if bag == 0 and slot == 1 then return { itemID = 1 } end end,
        GetContainerNumFreeSlots = function(bag) return 9, family[bag] end,
    }, { __index = container })
    env.IsAccountSecured = function() return false end
    local function slot(bag, id, locked)
        local b = env.CreateFrame("Button", nil, combined)
        b.GetBagID, b.GetID, b.IsExtended = function() return bag end, function() return id end, function() return locked end
        b.IsProtected = function() return false end
        return b
    end
    local soul1, filled, free1, locked, soul2, free2 = slot(1, 1), slot(0, 1), slot(0, 2), slot(0, 17, true), slot(1, 2), slot(2, 1)
    local kept = bags.CombineEmpty({ soul1, filled, free1, locked, soul2, free2 }, true)
    assert(#kept == 3 and kept[1] == filled and kept[2] == soul1 and kept[3] == free1, "the item, the soul bag's slot, the ordinary one")
    assert(tostring(soul1.fuiFreeCount:GetText()) == "2" and tostring(free1.fuiFreeCount:GetText()) == "2")
    assert(not locked:IsShown() and not soul2:IsShown() and not free2:IsShown())
    bags.CombineEmpty({}, false)
    assert(locked:IsShown() and soul2:IsShown() and free2:IsShown())
    -- the Crafting Bag (5): its free slot placed last, as the backpack's; the keyring (-1): empty slots hidden
    local filledIn = { [5] = { [2] = true }, [-1] = { [3] = true } }
    env.C_Container = setmetatable({
        GetContainerItemInfo = function(bag, s) if filledIn[bag] and filledIn[bag][s] then return { itemID = 1 } end end,
    }, { __index = container })
    db.bagCombineEmpty = true
    local craft = { slot(5, 1), slot(5, 2), slot(5, 3) }
    local order = bags.ExtraSlots(5, 3, function(s) return craft[s] end)
    assert(table.concat(order, ",") == "2,3", "the filled slot, then the free slot last: " .. table.concat(order, ","))
    assert(tostring(craft[3].fuiFreeCount:GetText()) == "2" and not craft[1]:IsShown())
    local keyring = { slot(-1, 1), slot(-1, 2), slot(-1, 3) }
    order = bags.ExtraSlots(-1, 3, function(s) return keyring[s] end)
    assert(table.concat(order, ",") == "3", "only the key: " .. table.concat(order, ","))
    assert(not keyring[1]:IsShown() and not keyring[2]:IsShown() and not keyring[1].fuiFreeCount, "empty key slots hidden, no count")
    db.bagCombineEmpty = nil
    bags.CombineEmpty({}, false)
    assert(keyring[1]:IsShown() and craft[1]:IsShown(), "Combine Empty Slots off: every slot back")
    env.C_Container, env.IsAccountSecured = container, secured
end
bags.otherAddon, ui.bagAddon = nil, "Bagnon"
assert(not bags:ShouldLoad())
-- Bagnon with its bag window turned off: no conflict, FlareUI's bags stay on; its bank window
-- still keeps FlareUI's bank layout away
do
    local enabled = { inventory = false, bank = true }
    env.BagBrother = { player = {}, Frames = { IsEnabled = function(_, id) return enabled[id] end } }
    bags.otherAddon = nil
    assert(bags:ShouldLoad(), "Bagnon's bag off: FlareUI's bags work")
    assert(bags.OtherBankAddon(), "Bagnon's bank on: FlareUI's bank layout steps aside")
    enabled.bank = false
    assert(not bags.OtherBankAddon(), "both off: the bank is FlareUI's too")
    enabled.inventory, bags.otherAddon = true, nil
    assert(not bags:ShouldLoad(), "Bagnon's bag on: FlareUI steps aside")
    env.BagBrother.player, bags.otherAddon = nil, nil
    assert(not bags:ShouldLoad() and bags.otherAddon == nil, "Bagnon not ready: steps aside, asks again later")
    env.BagBrother, bags.otherAddon = nil, nil
end
-- Equipment Set Name: on the set's item alone, below the padlock when both are on
do
    ns.EquipmentSets = { SetNames = function(bag, slot) return bag == 0 and slot == 1 and "PvP, Tank" or nil end,
        FirstName = function(names) return names and names:match("^[^,]+") end }
    local button = env.CreateFrame("ItemButton", nil, env.UIParent)
    button.GetBagID, button.GetID = function() return 0 end, function() return 1 end
    local texts, shades, create = {}, {}, env.CreateFrame
    env.CreateFrame = function(...)
        local frame = create(...)
        local make = frame.CreateFontString
        frame.CreateFontString = function(self, ...) local fs = make(self, ...) texts[#texts + 1] = fs return fs end
        local draw = frame.CreateTexture
        frame.CreateTexture = function(self, ...) local t = draw(self, ...) shades[#shades + 1] = t return t end
        return frame
    end
    local function Shown()
        for _, fs in ipairs(texts) do if fs:IsShown() and fs:GetText() == "PvP" then return fs end end
    end
    -- the dark strip: the texture that hangs on the name
    local function Strip()
        for _, t in ipairs(shades) do
            for _, p in ipairs(t.points or {}) do
                for _, fs in ipairs(texts) do if p[2] == fs then return t end end
            end
        end
    end
    local had, icon = db.bagSetName, db.bagSetIcon
    db.bagSetName, db.bagSetIcon = false, false
    ns.Bags.DecorateButton(button, db, contents[1], 0, 1)
    assert(not Shown(), "off: no name")
    assert(Strip() and not Strip():IsShown(), "nor its dark strip")
    db.bagSetName = true
    ns.Bags.DecorateButton(button, db, contents[1], 0, 1)
    assert(Shown().points[1][3] == -2 or Shown().points[1][5] == -2, "along the top")
    db.bagSetIcon = true
    ns.Bags.DecorateButton(button, db, contents[1], 0, 1)
    assert(Shown().points[1][3] == -17 or Shown().points[1][5] == -17, "below the padlock")
    assert(Strip():IsShown(), "a dark strip behind the name")
    ns.Bags.DecorateButton(button, db, contents[3], 0, 3)
    assert(not Shown(), "an item in no set has none")
    assert(not Strip():IsShown(), "and no strip left behind")
    db.bagSetName, db.bagSetIcon = had, icon
    env.CreateFrame = create
end
-- Unusable Items in Red: read from the tooltip's red lines, asked again after a level or a skill
do
    local RED, WHITE = { r = 1, g = 0.125, b = 0.125 }, { r = 1, g = 1, b = 1 }
    local tips, reads = {}, 0
    env.C_TooltipInfo = { GetBagItem = function(_, slot) reads = reads + 1 return { lines = tips[slot] } end }
    env.C_Item.IsEquippableItem = function(link) return itemID(link) == 11 end
    env.C_Item.GetItemSpell = function(link) return itemID(link) == 13 and "Spell" or nil end
    env.DURABILITY_TEMPLATE, env.ITEM_SPELL_KNOWN, env.ITEM_SPELL_TRIGGER_ONUSE = "Durability %d / %d", "Already known", "Use:"
    env.Enum.ItemClass.Recipe = 9
    local instant = env.C_Item.GetItemInfoInstant
    env.C_Item.GetItemInfoInstant = function(value)
        if itemID(value) == 15 then return 15, nil, nil, "", nil, 9 end
        return instant(value)
    end
    local paint
    local hook = env.hooksecurefunc
    env.SetItemButtonTextureVertexColor = function() end
    env.hooksecurefunc = function(a, b, c) if a == "SetItemButtonTextureVertexColor" then paint = b else return hook(a, b, c) end end
    local B = ns.Bags
    local button = env.CreateFrame("ItemButton", nil, env.UIParent)
    button.GetBagID, button.GetID = function() return 0 end, function() return 1 end
    local icon = button:GetItemButtonIconTexture()
    local color
    icon.SetVertexColor = function(_, r, g, b) color = r .. "," .. g .. "," .. b end
    local function Draw(info, slot) B.DecorateButton(button, db, info, 0, slot) return B.redIcons[button] == true end
    local junk = db.bagJunkIcon
    local chest, potion = { itemID = 11, hyperlink = "item:11", quality = 3 }, { itemID = 13, hyperlink = "item:13", quality = 1 }
    tips[1] = { { leftText = "Chest", leftColor = WHITE }, { leftText = "Chest", leftColor = WHITE, rightText = "Plate", rightColor = RED } }
    tips[3] = { { leftText = "Use: heals", leftColor = WHITE } }
    db.bagUnusable = false
    assert(not Draw(chest, 1) and reads == 0, "off: nothing read")
    db.bagUnusable = true
    assert(Draw(chest, 1) and color == "0.9,0,0", "an armour type you can't wear")
    Draw(chest, 1)
    assert(reads == 1, "read once per item")
    -- Blizzard paints it white on a cooldown update
    color = "1,1,1"
    paint(button)
    assert(color == "0.9,0,0", "red again")
    assert(not Draw(potion, 3) and color == "1,1,1", "another item in the slot: white")
    color = nil
    paint(button)
    assert(color == nil, "a usable item is left to Blizzard")
    -- a broken item is not an unusable one
    B.ForgetUnusable()
    tips[1] = { { leftText = "Durability 0 / 60", leftColor = RED } }
    assert(not Draw(chest, 1), "broken")
    B.ForgetUnusable()
    tips[1] = { { leftText = "Requires Level 60", leftColor = RED } }
    assert(Draw(chest, 1), "a level too high")
    -- a level gained: asked again
    tips[1] = { { leftText = "Requires Level 60", leftColor = WHITE } }
    ui:emit("PLAYER_LEVEL_UP")
    B.unusable["item:11"] = true   -- (a redraw in the half second between read the old level's red again)
    ui:flushTimers()
    assert(not Draw(chest, 1), "old enough now")
    -- recipes: what they make is shown first and doesn't count; known and never kept
    local recipe = { itemID = 15, hyperlink = "item:15", quality = 1 }
    tips[2] = { { leftText = "Plate", leftColor = RED }, { leftText = "Use: Teaches you", leftColor = WHITE } }
    assert(not Draw(recipe, 2), "the item it makes")
    tips[2][3] = { leftText = "Requires Blacksmithing (250)", leftColor = RED }
    assert(Draw(recipe, 2), "a skill you lack")
    tips[2] = { { leftText = "Already known", leftColor = RED }, { leftText = "Use: Teaches you", leftColor = WHITE } }
    assert(Draw(recipe, 2), "already known")
    -- junk in grey stays grey; an empty slot is white
    db.bagJunkIcon = true
    B.ForgetUnusable()
    tips[1] = { { leftText = "Requires Level 60", leftColor = RED } }
    assert(not Draw({ itemID = 11, hyperlink = "item:11", quality = 0 }, 1), "grey junk")
    assert(Draw(chest, 1) and not Draw(nil, 1), "emptied slot")
    -- (only the red answers go after a fight's skill points)
    B.unusable = { a = true, b = false }
    B.ForgetUnusable(true)
    assert(B.unusable.a == nil and B.unusable.b == false)
    db.bagUnusable, db.bagJunkIcon = nil, junk
    env.hooksecurefunc, env.C_Item.GetItemInfoInstant = hook, instant
end
-- Scrap2's marks in the combined backpack: read from the button's own bag, not its window's
do
    local asked
    local wasLocation, wasExist, wasID, wasScrap = env.ItemLocation, env.C_Item.DoesItemExist, env.C_Item.GetItemID, env.Scrap2
    env.ItemLocation = { CreateFromBagAndSlot = function(_, bag, slot) asked = bag .. ":" .. slot return asked end }
    env.C_Item.DoesItemExist = function(at) return at == "3:7" end
    env.C_Item.GetItemID = function() return 2589 end
    local spotlight = { GetItem = function() return "original" end }
    env.Scrap2, bags.scrapFixed = { Spotlight = spotlight }, nil
    ns.Compat = ns.Compat or {}
    local wasField = ns.Compat.Field
    ns.Compat.Field = function(root, a, b) return (root[a] or env[a] or {})[b] end
    bags.FixScrap2()
    local button = { GetBagID = function() return 3 end, GetID = function() return 7 end }
    local id, at = spotlight:GetItem(button)
    assert(id == 2589 and at == "3:7")
    button.GetID = function() return 8 end
    assert(spotlight:GetItem(button) == nil, "an empty slot")
    button.GetBagID = nil
    assert(spotlight:GetItem(button) == "original", "not a bag slot: Scrap2's own way")
    ns.Compat.Field, env.Scrap2, bags.scrapFixed = wasField, wasScrap, nil
    env.ItemLocation, env.C_Item.DoesItemExist, env.C_Item.GetItemID = wasLocation, wasExist, wasID
end
print("PASS: bag filters and overlays, bank layout, safe sorting and opening, item levels and previews")
