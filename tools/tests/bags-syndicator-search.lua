local function buildFixture(withSyndicator)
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
        ["6:1"] = { hyperlink = "|Hitem:300|h[Bank BoE Cloak]|h", itemID = 300, quality = 2, stackCount = 1, isBound = false, hasLoot = false },
        ["6:2"] = { hyperlink = "|Hitem:200|h[Bank Soulbound Helm]|h", itemID = 200, quality = 3, stackCount = 1, isBound = true, hasLoot = false },
        ["6:3"] = nil, -- empty bank slot
    }
    local equipSets = {
        ["0:2"] = { true, "Enhancement, PvP" },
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
    searchBox:Show()

    local bankFrame, bankPanel, bankBox, bankButtons
    local function createBank()
        bankFrame = env.CreateFrame("Frame", "BankFrame", env.UIParent)
        bankFrame:Show()
        bankPanel = env.CreateFrame("Frame", nil, bankFrame)
        bankFrame.BankPanel = bankPanel
        bankFrame.UpdateSearchResults = noop
        bankPanel.GenerateItemSlotsForSelectedTab = noop
        bankPanel.RefreshAllItemsForSelectedTab = noop
        bankPanel.UpdateSearchResults = noop
        bankButtons = {}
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

        bankBox = env.CreateFrame("EditBox", "BankItemSearchBox", bankFrame)
        bankBox:SetText("")
        bankBox:Show()
        return bankFrame, bankPanel, bankBox, bankButtons
    end

    local state = { baseCalls = 0, pending = true }
    if withSyndicator then
        env.Syndicator = {
            Search = {
                GetBaseInfo = function(data)
                    state.baseCalls = state.baseCalls + 1
                    return { itemLink = data.itemLink, itemID = data.itemID, isBound = data.isBound }
                end,
                CheckItem = function(details, query)
                    assert(details.itemLocation and details.itemLocation.bagID ~= nil, "itemLocation attached")
                    assert(type(details.tooltipGetter) == "function", "tooltipGetter attached")
                    if details.itemID == 200 and state.pending then return nil end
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
    end

    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        modules = {},
        db = { profile = { tweaks = { enabled = true, bagModule = true, bagView = "all" } } },
        GetFontPath = function(face) return face or "font" end,
        SetFont = noop,
        BagModuleOn = function() return true end,
        IsGamepadUI = function() return ui.gamepad == true end,
    }
    return {
        ui = ui, env = env, ns = ns, noop = noop,
        items = items, equipSets = equipSets, state = state,
        combined = combined, buttons = buttons, searchBox = searchBox,
        createBank = createBank,
    }
end

--------------------------------------------------------------------------------
-- 1. Without Syndicator: nothing is hooked and no bank search events are registered
--------------------------------------------------------------------------------
do
    local f = buildFixture(false)
    local bankFrame, bankPanel, bankBox = f.createBank()
    local origCombinedSearch = f.combined.UpdateSearchResults
    local origBankSearch = bankFrame.UpdateSearchResults
    local origPanelRefresh = bankPanel.RefreshAllItemsForSelectedTab
    local origPanelSearch = bankPanel.UpdateSearchResults

    f.ui:load("Modules/Bags.lua", f.ns)
    local Bags = f.ns.Bags
    Bags:Init()

    assert(f.combined.UpdateSearchResults == origCombinedSearch, "no UpdateSearchResults hook without Syndicator")
    assert(bankFrame.UpdateSearchResults == origBankSearch, "no BankFrame.UpdateSearchResults hook without Syndicator")
    assert(bankPanel.RefreshAllItemsForSelectedTab == origPanelRefresh, "no BankPanel refresh hook without Syndicator")
    assert(bankPanel.UpdateSearchResults == origPanelSearch, "no BankPanel search hook without Syndicator")
    assert(not (f.searchBox.hooks and f.searchBox.hooks.OnTextChanged), "no BagItemSearchBox hook without Syndicator")
    assert(not (bankBox.hooks and bankBox.hooks.OnTextChanged), "no BankItemSearchBox hook without Syndicator")
    assert(#f.ui.widgets > 0, "fixture tracks created frames")
    for _, frame in ipairs(f.ui.widgets) do
        assert(not frame:IsEventRegistered("BANKFRAME_OPENED"), "BANKFRAME_OPENED must not be registered without Syndicator")
        assert(not frame:IsEventRegistered("PLAYERBANKSLOTS_CHANGED"), "PLAYERBANKSLOTS_CHANGED must not be registered without Syndicator")
    end

    f.searchBox:SetText("boe")
    f.combined:UpdateSearchResults()
    assert(Bags.Search.Query() == nil and f.buttons[1].matchesSearch == nil, "no-op without Syndicator")
end

--------------------------------------------------------------------------------
-- 2. With Syndicator loaded: bags, equipment sets, bounded retries, and BankPanel
--------------------------------------------------------------------------------
do
    local f = buildFixture(true)
    f.ui:load("Modules/Bags.lua", f.ns)
    local Bags = f.ns.Bags
    Bags:Init()

    local function setBoxText(box, text, userInput)
        box:SetText(text)
        box:RunScript("OnTextChanged", userInput ~= false)
    end

    -- Bag search delegation, base info caching, secret safety, and bounded retry
    setBoxText(f.searchBox, "boe", true)
    assert(Bags.Search.Query() == "boe")
    f.combined:UpdateSearchResults()
    assert(f.buttons[1].matchesSearch == true, "BoE sword matches 'boe'")
    assert(f.buttons[2].matchesSearch == nil, "pending item waits for cache instead of dimming early")
    assert(f.buttons[3].matchesSearch == false, "empty slot dimmed during active search")
    assert(f.buttons[4].matchesSearch == nil, "secret slot left untouched")
    assert(f.state.baseCalls == 2, "GetBaseInfo built once per readable non-empty slot")

    -- Retry resolves pending items once Syndicator returns a boolean; secret slot alone does NOT re-queue timers
    f.state.pending = false
    f.ui:flushTimers()
    assert(f.buttons[2].matchesSearch == false, "soulbound helm dimmed after cache resolves")
    assert(f.state.baseCalls == 2, "cached base info reused on retry")
    assert(#f.ui.timers == 0, "secret slot never triggers retry loop")

    -- Changing the query reuses cached base info and updates via INVENTORY_SEARCH_UPDATE
    setBoxText(f.searchBox, "  soulbound  ", true)
    f.ui:emit("INVENTORY_SEARCH_UPDATE")
    assert(f.buttons[1].matchesSearch == false and f.buttons[2].matchesSearch == true, "query trimmed and re-evaluated")
    assert(f.state.baseCalls == 2, "base info stayed cached across query changes")
    assert(#f.ui.timers == 0, "no timers queued when all readable slots resolved")

    -- Permanently pending item stops retrying after MAX_RETRIES so the timer queue settles
    f.state.pending = true
    setBoxText(f.searchBox, "boe", true)
    f.ui:emit("INVENTORY_SEARCH_UPDATE")
    local flushes = 0
    while #f.ui.timers > 0 and flushes < 20 do
        flushes = flushes + 1
        f.ui:flushTimers()
    end
    assert(flushes == Bags.Search.MAX_RETRIES and #f.ui.timers == 0, "retries bounded by MAX_RETRIES and timer queue settles")
    f.state.pending = false

    -- Bag updates invalidate the cache and re-apply an active search immediately without needing INVENTORY_SEARCH_UPDATE
    f.items["0:1"] = { hyperlink = "|Hitem:101|h[New Bound Sword]|h", itemID = 101, quality = 3, stackCount = 1, isBound = true, hasLoot = false }
    setBoxText(f.searchBox, "soulbound", true)
    f.ui:emit("BAG_UPDATE_DELAYED")
    assert(f.buttons[1].matchesSearch == true, "updated item matched immediately on BAG_UPDATE_DELAYED")
    assert(f.state.baseCalls == 4, "cache cleared on BAG_UPDATE_DELAYED")

    -- Equipment set membership is attached to details.setInfo and refreshed on EQUIPMENT_SETS_CHANGED
    setBoxText(f.searchBox, "enhancement", true)
    f.ui:emit("INVENTORY_SEARCH_UPDATE")
    assert(f.buttons[1].matchesSearch == false and f.buttons[2].matchesSearch == true, "equipment set name matches slot 2")
    f.equipSets["0:2"] = nil
    f.ui:emit("EQUIPMENT_SETS_CHANGED")
    assert(f.buttons[2].matchesSearch == false, "EQUIPMENT_SETS_CHANGED clears cache and updates set search")

    -- Hidden or empty search box disables Syndicator override cleanly
    f.searchBox:Hide()
    assert(Bags.Search.Query() == nil, "hidden search box ignored")
    f.searchBox:Show()
    setBoxText(f.searchBox, "   ", true)
    assert(Bags.Search.Query() == nil, "whitespace-only query treated as empty")

    -- BankFrame.BankPanel + BankItemSearchBox created lazily and hooked on BANKFRAME_OPENED
    local bankFrame, bankPanel, bankBox, bankButtons = f.createBank()
    f.ui:emit("BANKFRAME_OPENED")

    -- No flags written onto Blizzard's frames (state stays in Bags.Search weak-keyed tables)
    assert(bankFrame.fuiSearchHooked == nil and bankPanel.fuiSearchHooked == nil, "no flags written to BankFrame/BankPanel")
    assert(bankBox.fuiSearchHooked == nil and bankBox.fuiPrevText == nil, "no flags written to BankItemSearchBox")
    assert(f.searchBox.fuiSearchHooked == nil and f.searchBox.fuiPrevText == nil, "no flags written to BagItemSearchBox")

    setBoxText(bankBox, "boe", true)
    bankPanel:UpdateSearchResults()
    assert(Bags.Search.Query() == "boe", "BankItemSearchBox supplies active query while bag box is empty")
    assert(bankButtons[1].matchesSearch == true, "bank BoE cloak matches 'boe'")
    assert(bankButtons[2].matchesSearch == false, "bank soulbound helm dimmed for 'boe'")
    assert(bankButtons[3].matchesSearch == false, "empty bank slot dimmed for 'boe'")
    assert(bankButtons[4].matchesSearch == nil, "hidden pooled bank button skipped")

    -- Pending item on bank panel retries and resolves cleanly via ApplyAll
    f.state.pending = true
    bankButtons[2].matchesSearch = nil
    setBoxText(bankBox, "soulbound", true)
    bankPanel:GenerateItemSlotsForSelectedTab()
    assert(bankButtons[1].matchesSearch == false and bankButtons[2].matchesSearch == nil, "pending bank slot waits for retry")
    f.state.pending = false
    f.ui:flushTimers()
    assert(bankButtons[2].matchesSearch == true, "pending bank slot resolves after retry")

    -- Active-box state machine:
    -- 1) Programmatic empty->empty SetText("") on bank open does NOT hijack an active bag search
    -- 2) Clicking X (non-empty->empty, userInput=false) on active BankItemSearchBox clears query
    -- 3) Closing parent BankFrame while BankItemSearchBox remains IsShown() drops stale bank query
    setBoxText(bankBox, "", false)
    setBoxText(f.searchBox, "soulbound", true)
    assert(Bags.Search.Query() == "soulbound")
    setBoxText(bankBox, "", false)
    assert(Bags.Search.Query() == "soulbound", "empty->empty programmatic OnTextChanged preserves active bag query")

    setBoxText(bankBox, "boe", true)
    assert(Bags.Search.Query() == "boe", "most recently edited box wins")
    setBoxText(bankBox, "", false)
    assert(Bags.Search.Query() == nil, "clicking X on active BankItemSearchBox clears query instead of reviving bag box")

    setBoxText(bankBox, "boe", true)
    assert(Bags.Search.Query() == "boe")
    -- Hide parent BankFrame only: child bankBox & bankPanel remain individually IsShown() == true!
    bankFrame:Hide()
    assert(bankBox:IsShown() == true and not bankBox:IsVisible(), "child bankBox stays IsShown while parent BankFrame is hidden")
    assert(Bags.Search.Query() == "soulbound", "closing parent BankFrame drops stale BankItemSearchBox and falls back to visible BagItemSearchBox")
    bankButtons[1].matchesSearch = nil
    Bags.Search.ApplyBank(bankPanel)
    assert(bankButtons[1].matchesSearch == nil, "ApplyBank skips BankPanel while parent BankFrame is hidden")
    bankFrame:Show()

    -- PLAYERBANKSLOTS_CHANGED clears cache and re-applies active search to open BankPanel
    f.items["6:1"] = { hyperlink = "|Hitem:301|h[Now Bound Cloak]|h", itemID = 301, quality = 3, stackCount = 1, isBound = true, hasLoot = false }
    setBoxText(bankBox, "soulbound", true)
    f.ui:emit("PLAYERBANKSLOTS_CHANGED")
    assert(bankButtons[1].matchesSearch == true, "PLAYERBANKSLOTS_CHANGED invalidates cache and updates bank slot")
end

print("PASS: Syndicator rich bag & bank search gating, visibility, weak state, caching, and bounded retry")
