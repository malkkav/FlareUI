local _, ns = ...
local L = ns.L
local S = ns.Settings

--------------------------------------------------
-- BAGS & LOOTING (out of Quality of Life)
-- Bags tab: the bag window (Modules/Bags.lua's layout), what is drawn on the item slots, and
-- tweaks. Looting tab: Faster Auto Loot, Skip Loot Confirmations (Tweaks.lua), the Loot Roll Window
-- (LootRolls.lua), the Loot Window (LootWindow.lua) and the Loot Feed (LootFeed.lua). Bank & Vendor tab: the bank window, the vendor options and Restock at Vendors (Restock.lua). Fonts tab: the bags' texts, Loot Rolls and Loot Feed. The saved values stay in tweaks.*; the module's
-- own switch is tweaks.bagModule (ns.BagModuleOn: on for anyone who had Quality of Life on).
--------------------------------------------------
local function Refresh() if ns.Tweaks then ns.Tweaks:Refresh() end end
local function RefreshBags() if ns.Bags then ns.Bags:Refresh() end end
-- another bag addon greys the bag rows; the layout rows also need Blizzard's Combined Bags
local function BagAddon() return ns.Bags and ns.Bags.GetOtherBagAddon and ns.Bags:GetOtherBagAddon() and true or false end
local function NotCombined() return BagAddon() or not (ns.Bags and ns.Bags:IsCombined()) end

S:Module{
    key = "bl", group = "interface", order = 35, enabled = "tweaks.bagModule",
    tabs = { { key = "bags" }, { key = "looting" }, { key = "bank" }, { key = "fonts" } },
}

local function AddonNote()
    local name = ns.Bags and ns.Bags.GetOtherBagAddon and ns.Bags:GetOtherBagAddon() or "?"
    return L["%s is handling your bags: turn it off to use these options."]:format(name)   -- (one line)
end

-- BAGS: the window ------------------------------
-- a note says why the options are greyed, above them:
-- another bag addon in charge (named), or Blizzard's combined bags off
S:Row{ key = "bl.bagAddonNote", kind = "text", noTitle = true, tab = "bags", section = "bl.bagWindow",
    hidden = function() return not BagAddon() end,
    textFn = AddonNote }
S:Row{ key = "bl.combinedNote", kind = "text", noTitle = true, tab = "bags", section = "bl.bagWindow",
    hidden = function() return BagAddon() or (ns.Bags and ns.Bags.IsCombined and ns.Bags:IsCombined()) or false end }
-- Combined Backpack (it explains why the rows below are greyed): Blizzard's own Use
-- Combined Bags, switched from here. FlareUI saves nothing: Blizzard's checkbox and this one always agree.
S:Row{ key = "bl.bagCombined", lead = true, reloadNote = true, tab = "bags", disabled = BagAddon,   -- (lead: every row below reads it)
    get = function() return GetCVarBool("combinedBags") and true or false end,
    set = function(on)
        SetCVar("combinedBags", on and 1 or 0)
        -- switched from here, Blizzard's bags run as FlareUI's until a reload: item clicks and the
        -- bank's buttons could be blocked. Never un-pending: switching back leaves the same mark.
        S:TrackReload("bl.bagCombined", true, false)
    end,
    apply = function()
        -- the rows below follow once Blizzard has switched (USE_COMBINED_BAGS_CHANGED, Bags.lua)
        C_Timer.After(0, function()
            if ns.SettingsPanel and ns.SettingsPanel.Refresh then ns.SettingsPanel:Refresh() end
        end)
    end }
local BAG_COLUMNS = { { 0, L["Default"] } }
for n = 6, 20 do BAG_COLUMNS[#BAG_COLUMNS + 1] = { n, tostring(n) } end
S:Row{ key = "bl.bagColumns", kind = "range", tab = "bags", path = "tweaks.bagColumns", choices = BAG_COLUMNS, needs = "bl.bagCombined",
    apply = RefreshBags, disabled = NotCombined }
S:Row{ key = "bl.bagGaps", half = true, tab = "bags", path = "tweaks.bagGaps", apply = RefreshBags, disabled = NotCombined, needs = "bl.bagCombined" }
S:Row{ key = "bl.bagButtons", half = true, tab = "bags", path = "tweaks.bagButtons", apply = RefreshBags, disabled = NotCombined, needs = "bl.bagCombined" }
-- the keyring and the crafting bag as sections of the combined backpack (Bags.lua 0)
S:Row{ key = "bl.bagKeyring", half = true, tab = "bags", path = "tweaks.bagKeyring", apply = RefreshBags, disabled = NotCombined }
S:Row{ key = "bl.bagReagent", half = true, tab = "bags", path = "tweaks.bagReagent", apply = RefreshBags, disabled = NotCombined }
-- Reverse Bag Fill: the grid from the top left, the combined empty slot last (Bags.lua Bags.Reverse); with
-- Category Rows, each section on its own (Bags.ReverseSection)
S:Row{ key = "bl.bagReverse", half = true, tab = "bags", path = "tweaks.bagReverse", apply = RefreshBags, disabled = NotCombined }
-- one empty slot with the free count in place of every empty slot (Bags.lua 1c)
S:Row{ key = "bl.bagCombineEmpty", half = true, tab = "bags", path = "tweaks.bagCombineEmpty", apply = RefreshBags, disabled = NotCombined }
-- Bag View (one question: how the bags sort your items): All Items, Category Filters (Bags.lua 4b:
-- a row of buttons by the search box where there's room, else a filter button and drawer; separate
-- bags too), Category Rows, Category Rows + Sets (Bags.lua 1: the combined backpack in sections, +
-- one per equipment set). Bags.View carries the older Category Filters choice over.
S:Row{ key = "bl.bagView", kind = "choice", tab = "bags", path = "tweaks.bagView", disabled = BagAddon,
    choices = { "all", "filters", "rows", "rowsSets" },
    get = function() return ns.Bags and ns.Bags.View and ns.Bags.View() or S:GetPath("tweaks.bagView") or "all" end,
    set = function(v) S:SetPath("tweaks.bagView", v) end,
    resetValue = function() return "all" end,
    apply = function()
        RefreshBags()
        if ns.Bags and ns.Bags.Filter then ns.Bags.Filter.Refresh() end
    end }

-- BAGS: the item slots --------------------------
-- Skin Item Slots (one choice): Off (Blizzard's slots), Thin Borders or Thick
-- Borders. A skinned slot always takes its item's quality colour.
-- Skin Item Slots: Off, Thin or Thick Borders, and under a line Colour by Rarity (tweaks.bagRarity,
-- on) and Plain Empty Slots (tweaks.bagPlainEmpty, on: works with the skin off too). Saved in
-- tweaks.bagSkinSlots and tweaks.bagThickBorders.
local SKIN_SPEC = { exclusive = { "off" }, tokens = { "thin", "thick", "rarity", "plain" }, rivals = { thin = "thick", thick = "thin" }, empty = "off" }
local function SkinValue(read)
    local list = {}
    if read("tweaks.bagSkinSlots") ~= false then
        list[1] = read("tweaks.bagThickBorders") and "thick" or "thin"
        if read("tweaks.bagRarity") ~= false then list[#list + 1] = "rarity" end
    end
    if read("tweaks.bagPlainEmpty") then list[#list + 1] = "plain" end
    return #list > 0 and table.concat(list, ",") or "off"
end
S:Row{ key = "bl.bagSkinSlots", kind = "dropdown", tab = "bags", toggles = SKIN_SPEC,
    choices = { "off", "thin", "thick", { divider = true }, "rarity", "plain" },
    apply = RefreshBags, disabled = BagAddon,
    get = function() return SkinValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local set = (value == nil or value == "") and {} or ns.Conditions.Set(value, SKIN_SPEC)
        S:SetPath("tweaks.bagPlainEmpty", set.plain and true or false)
        -- (Colour by Rarity alone keeps a border: thin, the default)
        local skin = set.thin or set.thick or set.rarity
        S:SetPath("tweaks.bagSkinSlots", skin and true or false)
        if not skin then return end
        S:SetPath("tweaks.bagThickBorders", set.thick and true or false)
        S:SetPath("tweaks.bagRarity", set.rarity and true or false)
    end,
    resetValue = function() return SkinValue(function(p) return S:DefaultPath(p) end) end }
-- Item Icons: Junk Coin, Item Level, Uncollected Appearances, Pet Food Marker,
-- BoE Text, Equipment Set Icon, Equipment Set Name and Unusable Items in Red as toggles, each its own saved switch. Not greyed beside a bag addon: Item Level
-- (the character sheet) and Pet Food Marker (Tweaks.lua) work without FlareUI's bags.
local ITEM_ICONS = {
    { "junk", "tweaks.bagJunkIcon" }, { "itemLevel", "tweaks.bagItemLevel" }, { "uncollected", "tweaks.bagUncollected" },
    { "petFood", "tweaks.petFood" }, { "boe", "tweaks.bagBoE" }, { "set", "tweaks.bagSetIcon" },
    { "setName", "tweaks.bagSetName" }, { "unusable", "tweaks.bagUnusable" },
}
local ITEM_ICONS_SPEC = { exclusive = { "none" }, tokens = { "junk", "itemLevel", "uncollected", "petFood", "boe", "set", "setName", "unusable" }, empty = "none" }
local function ItemIconsValue(read)
    local on = {}
    for _, t in ipairs(ITEM_ICONS) do if read(t[2]) then on[#on + 1] = t[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "bl.bagItemIcons", kind = "dropdown", tab = "bags", toggles = ITEM_ICONS_SPEC,
    choices = { "none", { divider = true }, "junk", "itemLevel", "uncollected", "petFood", "boe", "set", "setName", "unusable" },
    get = function() return ItemIconsValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local on = ns.Conditions.Set(value, ITEM_ICONS_SPEC)
        for _, t in ipairs(ITEM_ICONS) do S:SetPath(t[2], on[t[1]] and true or false) end
    end,
    resetValue = function() return ItemIconsValue(function(p) return S:DefaultPath(p) end) end,
    apply = function()
        RefreshBags()
        Refresh()
        if ns.Bags and ns.Bags.UpdateCharacterLevels then ns.Bags.UpdateCharacterLevels() end
    end }

-- BAGS: tweaks -----------------------------------
S:Row{ key = "bl.delete", half = true, tab = "bags", path = "tweaks.autoDelete", apply = Refresh }
-- (a bag-space tool, Auto Type "delete"'s partner)
S:Row{ key = "bl.deleteJunkFull", half = true, tab = "bags", path = "tweaks.deleteJunkWhenFull" }
-- Blizzard's clean-up each time the bags open
S:Row{ key = "bl.bagAutoSort", half = true, tab = "bags", path = "tweaks.bagAutoSort", disabled = BagAddon }
-- clams, loot bags and opened lockboxes open themselves (Bags.lua 1d; beside another bag addon too, by its own listener)
S:Row{ key = "bl.bagAutoOpen", half = true, tab = "bags", path = "tweaks.bagAutoOpen",
    apply = function()
        if not (ns.Bags and ns.Bags.AutoOpen) then return end
        ns.Bags.AutoOpen.Listen()
        ns.Bags.AutoOpen.Next()
    end }

-- LOOTING ----------------------------------------
S:Row{ key = "bl.fastLoot", half = true, tab = "looting", path = "tweaks.fasterLoot", apply = Refresh }
S:Row{ key = "bl.skipLoot", half = true, tab = "looting", path = "tweaks.skipLootConfirm" }
-- Loot Roll Window: FlareUI's roll window in place of Blizzard's roll frames (LootRolls.lua);
-- placed in Edit Mode. Its own section, alone, so a full row. Off, Grow Down or Grow Up, as the Loot
-- Window: one choice over the switch (tweaks.lootRolls) and the growth (tweaks.lootRollGrowth: which
-- edge stays at the Edit Mode spot). On and off take a reload; the growth is live.
local startRolls
S:Row{ key = "bl.lootRolls", kind = "choice", reloadNote = true, tab = "looting", choices = { "off", "down", "up" },
    get = function()
        if not S:GetPath("tweaks.lootRolls") then return "off" end
        return S:GetPath("tweaks.lootRollGrowth") == "up" and "up" or "down"
    end,
    set = function(v)
        if startRolls == nil then startRolls = S:GetPath("tweaks.lootRolls") and true or false end
        S:SetPath("tweaks.lootRolls", v ~= "off")
        if v ~= "off" then S:SetPath("tweaks.lootRollGrowth", v) end
    end,
    resetValue = function()
        if not S:DefaultPath("tweaks.lootRolls") then return "off" end
        return S:DefaultPath("tweaks.lootRollGrowth") == "up" and "up" or "down"
    end,
    apply = function(v)
        S:TrackReload("bl.lootRolls", v ~= "off", startRolls)
        if v ~= "off" and ns.LootRolls and ns.LootRolls.Place then ns.LootRolls.Place() end
    end }
-- (no Background Opacity: the window reads badly see-through)
-- Loot Window (built like the loot roll window, no look options of
-- its own): FlareUI's loot window in place of Blizzard's (LootWindow.lua). Its item marks follow the
-- Bags options; Show Free Bag Slots, Growth and Row Order are its extras. On and off take a reload.
-- Loot Window: Off, Grow Down or Grow Up, one choice over the switch (tweaks.lootWindow) and Growth
-- (tweaks.lootWindowGrowth: which edge stays at the Edit Mode spot), as Loot Feed. Turning it on or off
-- asks for a reload; the growth is live. Then Row Order and Show Free Bag Slots.
local startWindow
S:Row{ key = "bl.lootWindow", kind = "choice", reloadNote = true, tab = "looting", choices = { "off", "down", "up" },
    get = function()
        if not S:GetPath("tweaks.lootWindow") then return "off" end
        return S:GetPath("tweaks.lootWindowGrowth") == "up" and "up" or "down"
    end,
    set = function(v)
        if startWindow == nil then startWindow = S:GetPath("tweaks.lootWindow") and true or false end
        S:SetPath("tweaks.lootWindow", v ~= "off")
        if v ~= "off" then S:SetPath("tweaks.lootWindowGrowth", v) end
    end,
    resetValue = function()
        if not S:DefaultPath("tweaks.lootWindow") then return "off" end
        return S:DefaultPath("tweaks.lootWindowGrowth") == "up" and "up" or "down"
    end,
    apply = function(v)
        S:TrackReload("bl.lootWindow", v ~= "off", startWindow)
        if v ~= "off" and ns.LootWindow and ns.LootWindow.Replace then ns.LootWindow:Replace() end
    end }
S:Row{ key = "bl.lootWindowOrder", kind = "choice", tab = "looting", path = "tweaks.lootWindowOrder",
    choices = { "top", "bottom" }, disabled = function() return not S:GetPath("tweaks.lootWindow") end, needs = "bl.lootWindow",
    apply = function() if ns.LootWindow and ns.LootWindow.Refresh then ns.LootWindow:Refresh() end end }
S:Row{ key = "bl.lootWindowFreeSlots", tab = "looting", path = "tweaks.lootWindowFreeSlots",
    disabled = function() return not S:GetPath("tweaks.lootWindow") end, needs = "bl.lootWindow",
    apply = function() if ns.LootWindow and ns.LootWindow.Refresh then ns.LootWindow:Refresh() end end }
-- Loot Feed: what you loot floats up beside you (LootFeed.lua); placed in Edit Mode
-- Loot Feed: Off, Square Icons or Round Icons. Saved in tweaks.lootFeed,
-- and the shape in tweaks.lootFeedIcons (square unset). Turning it on or off asks for a reload; the shape is live.
local startFeed
S:Row{ key = "bl.lootFeed", kind = "choice", reloadNote = true, tab = "looting", choices = { "off", "square", "round" },
    get = function()
        if not S:GetPath("tweaks.lootFeed") then return "off" end
        return S:GetPath("tweaks.lootFeedIcons") == "round" and "round" or "square"
    end,
    set = function(value)
        if startFeed == nil then startFeed = S:GetPath("tweaks.lootFeed") and true or false end
        local on = value == "square" or value == "round"
        S:SetPath("tweaks.lootFeed", on)
        if on then S:SetPath("tweaks.lootFeedIcons", value) end
        S:TrackReload("bl.lootFeed", on, startFeed)
    end,
    resetValue = function()
        if not S:DefaultPath("tweaks.lootFeed") then return "off" end
        return S:DefaultPath("tweaks.lootFeedIcons") == "round" and "round" or "square"
    end }
local LOOT_QUALITY = {}
-- Poor (0) is the lowest, so it lets every item through: named All Items (a player read it as grey only)
for quality = 0, 4 do
    LOOT_QUALITY[#LOOT_QUALITY + 1] = { quality, quality == 0 and L["All Items"] or _G["ITEM_QUALITY" .. quality .. "_DESC"] or tostring(quality) }
end
local function NoFeed() return not S:GetPath("tweaks.lootFeed") end
S:Row{ key = "bl.lootFeedQuality", kind = "choice", tab = "looting", parent = "bl.lootFeed", path = "tweaks.lootFeedQuality",
    choices = LOOT_QUALITY, disabled = NoFeed }
-- Show: Money, Skill-Ups and Owned Count (the count in your bags on each item icon) as toggles,
-- saved in tweaks.lootFeedMoney / lootFeedSkills / lootFeedOwned
local FEED_SHOW = { { "money", "tweaks.lootFeedMoney" }, { "skills", "tweaks.lootFeedSkills" }, { "owned", "tweaks.lootFeedOwned" } }
local FEED_SHOW_SPEC = { exclusive = { "none" }, tokens = { "money", "skills", "owned" }, empty = "none" }
local function FeedShowValue(read)
    local on = {}
    for _, t in ipairs(FEED_SHOW) do if read(t[2]) then on[#on + 1] = t[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "bl.lootFeedShow", kind = "dropdown", tab = "looting", parent = "bl.lootFeed", toggles = FEED_SHOW_SPEC,
    choices = { "none", { divider = true }, "money", "skills", "owned" }, disabled = NoFeed,
    get = function() return FeedShowValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local on = ns.Conditions.Set(value, FEED_SHOW_SPEC)
        for _, t in ipairs(FEED_SHOW) do S:SetPath(t[2], on[t[1]] and true or false) end
    end,
    apply = function() if ns.LootFeed and ns.LootFeed.UpdateAllOwned then ns.LootFeed.UpdateAllOwned() end end,
    resetValue = function() return FeedShowValue(function(p) return S:DefaultPath(p) end) end }
S:Row{ key = "bl.lootFeedPosition", kind = "choice", tab = "looting", parent = "bl.lootFeed", path = "tweaks.lootFeedPosition",
    choices = { "cursor", "placed" }, disabled = NoFeed,
    apply = function() if ns.LootFeed and ns.LootFeed.Refresh then ns.LootFeed:Refresh() end end }
S:Row{ key = "bl.lootFeedAlign", kind = "choice", tab = "looting", parent = "bl.lootFeed", path = "tweaks.lootFeedAlign",
    choices = { "left", "center", "right" }, disabled = NoFeed }
-- Line Time (accessibility): seconds a line takes to rise, 3 to 15
local FEED_TIMES = {}
for s = 3, 15 do FEED_TIMES[#FEED_TIMES + 1] = { s, s .. " s" } end
S:Row{ key = "bl.lootFeedTime", kind = "range", tab = "looting", parent = "bl.lootFeed", path = "tweaks.lootFeedTime",
    choices = FEED_TIMES, disabled = NoFeed }

-- BANK & VENDOR (the Bags tab had grown too long): the bank window (Bags.lua 4e). Forever's bank is one window
-- whatever Combined Bags says, so only another bag addon greys these.
local BANK_COLUMNS = { { 0, L["Default"] } }
for n = 6, 20 do BANK_COLUMNS[#BANK_COLUMNS + 1] = { n, tostring(n) } end
S:Row{ key = "bl.bankAddonNote", kind = "text", noTitle = true, tab = "bank", section = "bl.bankWindow",
    hidden = function() return not BagAddon() end, textFn = AddonNote }
S:Row{ key = "bl.bankColumns", kind = "range", tab = "bank", path = "tweaks.bankColumns", choices = BANK_COLUMNS,
    apply = RefreshBags, disabled = BagAddon }
S:Row{ key = "bl.bankGaps", half = true, tab = "bank", path = "tweaks.bankGaps", apply = RefreshBags, disabled = BagAddon }
S:Row{ key = "bl.bankTight", half = true, tab = "bank", path = "tweaks.bankTight", apply = RefreshBags, disabled = BagAddon }

-- VENDOR (from Quality of Life): selling, repairing and buying; the switches stay in tweaks.*
S:Row{ key = "qol.repair", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.autoRepair", apply = Refresh }
-- the guild bank pays Auto Repair first; greyed with Auto Repair off
S:Row{ key = "qol.repairGuild", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.repairGuild",
    disabled = function() return not S:GetPath("tweaks.autoRepair") end, needs = "qol.repair" }
S:Row{ key = "qol.sellJunk", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.sellJunk", apply = Refresh }
S:Row{ key = "qol.merchantKnown", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.merchantKnown", apply = Refresh }
S:Row{ key = "qol.bulkBuy", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.bulkBuy", apply = Refresh }
S:Row{ key = "qol.merchantWide", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.merchantWide", reload = true }
-- set items (EquipmentSets.lua): the offer to buy one back, and the stop on the first right-click
local function SetsRefresh() if ns.EquipmentSets then ns.EquipmentSets:Refresh() end end
S:Row{ key = "qol.setBuyBack", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.setBuyBack", apply = SetsRefresh }
S:Row{ key = "qol.setSellGuard", half = true, module = "bl", tab = "bank", section = "qol.vendor", path = "tweaks.setSellGuard", apply = SetsRefresh }

-- Restock at Vendors (Restock.lua): the kinds as toggles, saved as "none" or the ticked tokens
-- ("reagents,water"), then how many stacks of each to keep
local RESTOCK_SPEC = { exclusive = { "none" }, tokens = { "reagents", "ammo", "water" }, empty = "none" }
local function RestockRefresh() if ns.Restock then ns.Restock:Refresh() end end
S:Row{ key = "qol.restock", kind = "dropdown", module = "bl", tab = "bank", section = "qol.restocking",
    toggles = RESTOCK_SPEC, choices = { "none", { divider = true }, "reagents", "ammo", "water" },
    get = function() return S:GetPath("tweaks.restock") or "none" end,
    set = function(value)
        local on, picked = ns.Conditions.Set(value, RESTOCK_SPEC), {}
        for _, token in ipairs(RESTOCK_SPEC.tokens) do if on[token] then picked[#picked + 1] = token end end
        S:SetPath("tweaks.restock", #picked > 0 and table.concat(picked, ",") or "none")
    end,
    resetValue = function() return S:DefaultPath("tweaks.restock") or "none" end,
    apply = RestockRefresh }
local function RestockStacks(key, path, kind, most, name)
    local choices = {}
    for n = 1, most do choices[n] = { n, tostring(n) } end
    S:Row{ key = key, kind = "range", module = "bl", tab = "bank", section = "qol.restocking", path = path, choices = choices,
        disabled = function() return not ns.Conditions.Set(S:GetPath("tweaks.restock") or "none", RESTOCK_SPEC)[kind] end, needs = name }
end
RestockStacks("qol.restockReagents", "tweaks.restockReagents", "reagents", 10, L["Reagents"])
RestockStacks("qol.restockAmmo", "tweaks.restockAmmo", "ammo", 20, L["Ammo"])
RestockStacks("qol.restockWater", "tweaks.restockWater", "water", 10, L["Water"])

-- FONTS: the bag icons' text and the loot feed's lines (live)
S:FontRows{ module = "bl", tab = "fonts", section = "bl.fonts", fonts = {
    -- the stack counts and cooldown numbers on the bag icons (Bags.lua StyleIconTexts)
    { key = "bagItems", path = "tweaks.bagItemFont", optional = true, disabled = BagAddon },
    -- Item Level's numbers, in the bags, on the character sheet and in the loot window: shown while
    -- it's on
    { key = "itemLevel", path = "tweaks.bagItemLevelFont", optional = true,
      disabled = function() return not (S:GetPath("tweaks.bagItemLevel") or S:GetPath("tweaks.bagBoE")) end },
    -- the free bag slots on the backpack button (too small to read)
    { key = "freeSlots", path = "tweaks.bagFreeSlotsFont", optional = true },
    -- the gold, silver and copper at the bags' foot
    { key = "money", path = "tweaks.bagMoneyFont", optional = true, disabled = BagAddon },
}, apply = function()
    if ns.Bags and ns.Bags.Refresh then ns.Bags:Refresh() end
    if ns.Bags and ns.Bags.StyleFreeSlots then ns.Bags.StyleFreeSlots() end
    -- (the loot window's item levels take the Item Level font too)
    if ns.LootWindow and ns.LootWindow.ApplyFont then ns.LootWindow:ApplyFont() end
end }
-- the loot window, the loot roll window and the loot feed in a section of their own
S:FontRows{ module = "bl", tab = "fonts", section = "bl.fontsLoot", fonts = {
    { key = "lootWindow", path = "tweaks.lootWindowFont" },
    { key = "lootRolls", path = "tweaks.lootRollFont" },
    { key = "lootFeed", path = "tweaks.lootFeedFont" },
}, apply = function()
    if ns.LootWindow and ns.LootWindow.ApplyFont then ns.LootWindow:ApplyFont() end
    if ns.LootRolls and ns.LootRolls.ApplyFont then ns.LootRolls:ApplyFont() end
    if ns.LootFeed and ns.LootFeed.ApplyFont then ns.LootFeed:ApplyFont() end
end }
