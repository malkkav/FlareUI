local _, ns = ...
local L = ns.L

--------------------------------------------------
-- RESTOCK AT VENDORS (Bags & Looting > Bank & Vendor, tweaks.restock, off)
-- Opening a vendor buys your class reagents, ammo and water back up to a number of stacks. Only for gold,
-- never more than half of what you have left after repairs, once per visit, one purchase at a time.
-- Shift held as the vendor opens skips it, as it skips selling junk and repairing.
--------------------------------------------------
local R = {}
ns.Restock = R

local floor, ceil, min, max = math.floor, math.ceil, math.min, math.max

R.STACKS = { reagents = 1, ammo = 5, water = 2 }    -- how many stacks, until the player picks
R.KEYS = { reagents = "restockReagents", ammo = "restockAmmo", water = "restockWater" }
R.SHARE = 0.5            -- the part of your gold one visit may spend
R.ARRIVE = 5             -- seconds a purchase has to reach the bags
R.LOAD_TRIES = 10        -- looks, 0.3 s apart, for the vendor's list and its items' data
R.WATER_BEHIND = 20      -- water made for this many levels below yours isn't worth carrying
R.DRINK_SPELL = 432      -- "Drink": every water casts a spell of this name
R.RANGED_SLOT, R.AMMO_SLOT = 18, 0
R.ECONOMY = 1225503      -- Reagent Economy: class spells need no vendor reagents

-- each class's vendor reagents: the spells that use one, and the higher rank that no longer does
R.REAGENTS = {
    MAGE    = { { item = 17020, spells = { 23028 } },                                       -- Arcane Powder
                { item = 17031, spells = { 3561, 3562, 3565, 3567, 3563, 3566 } },          -- Rune of Teleportation
                { item = 17032, spells = { 10059, 11416, 11419, 11417, 11418, 11420 } } },  -- Rune of Portals
    PRIEST  = { { item = 17028, spells = { 21562 }, supersededBy = 21564 },                 -- Holy Candle
                { item = 17029, spells = { 21564, 27681, 27683 } } },                       -- Sacred Candle
    DRUID   = { { item = 17021, spells = { 21849 }, supersededBy = 21850 },                 -- Wild Berries
                { item = 17026, spells = { 21850 } },                                       -- Wild Thornroot
                { item = 17034, spells = { 20484 }, supersededBy = 20739 },                 -- Rebirth's seeds, by rank
                { item = 17035, spells = { 20739 }, supersededBy = 20742 },
                { item = 17036, spells = { 20742 }, supersededBy = 20747 },
                { item = 17037, spells = { 20747 }, supersededBy = 20748 },
                { item = 17038, spells = { 20748 } } },
    PALADIN = { { item = 21177, spells = { 25782, 25916, 25894, 25918, 25898, 25890, 25895, 25899 } },   -- Symbol of Kings
                { item = 17033, spells = { 19752 } } },                                     -- Symbol of Divinity
    SHAMAN  = { { item = 17030, spells = { 20608 } } },                                     -- Ankh
    ROGUE   = { { item = 5140, spells = { 1856, 1857 } } },                                 -- Flash Powder
    WARLOCK = { { item = 5565, spells = { 1122 } },                                         -- Infernal Stone
                { item = 16583, spells = { 18540 } } },                                     -- Demonic Figurine
}
R.NO_MANA = { WARRIOR = true, ROGUE = true }
-- ranged weapon subclass -> the projectile subclass it shoots (bows and crossbows: arrows, guns: bullets)
R.SHOOTS = { [2] = 2, [18] = 2, [3] = 3 }

--------------------------------------------------
-- 1. SETTINGS
--------------------------------------------------
function R.Db()
    return ns.db and ns.db.profile and ns.db.profile.tweaks
end

-- tweaks.restock holds the ticked kinds ("reagents,water"); "none" or unset is off
function R.Wants(kind)
    local db = R.Db()
    if not db or not ns.BagModuleOn() or type(db.restock) ~= "string" then return false end
    return ("," .. db.restock .. ","):find("," .. kind .. ",", 1, true) ~= nil
end

function R.On()
    return R.Wants("reagents") or R.Wants("ammo") or R.Wants("water")
end

function R.Stacks(kind)
    local db = R.Db()
    local n = db and tonumber(db[R.KEYS[kind]])
    if not n or n < 1 then return R.STACKS[kind] end
    return floor(n)
end

--------------------------------------------------
-- 2. ITEMS AND BAGS
--------------------------------------------------
function R.Count(id) return C_Item.GetItemCount(id) or 0 end

function R.Class(id)
    local _, _, _, _, _, classID, subclassID = C_Item.GetItemInfoInstant(id)
    return classID, subclassID
end

function R.IsDrink(id)
    if R.Class(id) ~= Enum.ItemClass.Consumable then return false end
    local spell = C_Item.GetItemSpell(id)
    return spell ~= nil and spell == C_Spell.GetSpellName(R.DRINK_SPELL)
end

-- item level, the level it needs, stack size; nil while the client hasn't loaded the item
function R.Facts(id)
    local name, _, _, itemLevel, needs, _, _, stack = C_Item.GetItemInfo(id)
    if not name then return nil end
    return itemLevel or 0, needs or 0, max(1, stack or 1)
end

-- the backpack and the four bags (quivers and pouches are among them)
function R.LastBag() return NUM_BAG_SLOTS or 4 end

-- the different items carried that test(id) accepts
function R.Carried(test)
    local out, seen = {}, {}
    for bag = 0, R.LastBag() do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local id = C_Container.GetContainerItemID(bag, slot)
            if id and not seen[id] then
                seen[id] = true
                if test(id) then out[#out + 1] = id end
            end
        end
    end
    return out
end

-- how many more of an item fit: free slots that take it, and what its started stacks still hold
function R.Room(id, stack)
    local family = C_Item.GetItemFamily(id) or 0
    local room = 0
    for bag = 0, R.LastBag() do
        local free, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (not bagFamily or bagFamily == 0 or bit.band(bagFamily, family) ~= 0) then
            room = room + free * stack
        end
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == id and info.stackCount then room = room + max(0, stack - info.stackCount) end
        end
    end
    return room
end

--------------------------------------------------
-- 3. THE VENDOR
--------------------------------------------------
-- a vendor line sold for gold alone, or nil: price (per bundle), unit (items per bundle), stock (bundles
-- left, nil: no limit), perCall (most items one purchase takes)
function R.Offer(index)
    local id = GetMerchantItemID(index)
    local info = id and C_MerchantFrame.GetItemInfo(index)
    if not info or info.hasExtendedCost or info.currencyID or info.isPurchasable == false then return nil end
    if not info.price or info.price <= 0 then return nil end
    local unit = max(1, info.stackCount or 1)
    local stock = info.numAvailable
    if stock and stock < 0 then stock = nil end
    return { index = index, id = id, price = info.price, unit = unit, stock = stock,
             perCall = max(unit, GetMerchantItemMaxStack(index) or unit) }
end

function R.Offers()
    local out = {}
    for index = 1, GetMerchantNumItems() or 0 do out[#out + 1] = R.Offer(index) end
    return out
end

-- the line that sells this item now: the list can move as limited stock runs out
function R.Find(id)
    for _, offer in ipairs(R.Offers()) do
        if offer.id == id then return offer end
    end
end

-- items to buy in one purchase and their price: whole bundles, as far as stock, gold and room allow
function R.Amount(need, offer, gold, room)
    if need <= 0 then return 0, 0 end
    local bundles = ceil(need / offer.unit)
    if offer.stock then bundles = min(bundles, offer.stock) end
    bundles = min(bundles, floor(gold / offer.price), floor(room / offer.unit), floor(offer.perCall / offer.unit))
    if bundles <= 0 then return 0, 0 end
    return bundles * offer.unit, bundles * offer.price
end

-- what this visit may spend: half of the gold left once the gear is repaired
function R.Budget()
    local repair = 0
    if CanMerchantRepair() then
        local cost, can = GetRepairAllCost()
        if can and cost then repair = cost end
    end
    return floor(max(0, GetMoney() - repair) * R.SHARE)
end

--------------------------------------------------
-- 4. WHAT TO BUY
--------------------------------------------------
-- Whether a talent of the Legacy trees is taken (known as a spell, or by its node); nil when the client can't
-- say. Also Flight Times' (Frequent Flier)
function ns.HasLegacyTalent(spellID)
    if ns.IsPlayerSpell(spellID) then return true end
    local ids = Constants and Constants.LegacyConsts
    if not (ids and C_Traits) then return nil end
    -- anything of the trees that can't be read could be the talent
    local unread
    for _, tree in ipairs({ ids.LEGACY_TREE_PROFESSIONS_ID or 0, ids.LEGACY_TREE_ADVENTURE_ID or 0, ids.LEGACY_TREE_PROGRESSION_ID or 0 }) do
        local config = tree ~= 0 and C_Traits.GetConfigIDByTreeID(tree) or nil
        local nodes = config and C_Traits.GetTreeNodes(tree) or {}
        if #nodes == 0 then unread = true end
        for _, node in ipairs(nodes) do
            local info = C_Traits.GetNodeInfo(config, node)
            if not info then
                unread = true
            elseif (info.activeRank or 0) > 0 then
                local entry = info.activeEntry and info.activeEntry.entryID
                local entryInfo = entry and C_Traits.GetEntryInfo(config, entry)
                local definition = entryInfo and entryInfo.definitionID and C_Traits.GetDefinitionInfo(entryInfo.definitionID)
                if not definition then unread = true
                elseif definition.spellID == spellID then return true end
            end
        end
    end
    if unread then return nil end
    return false
end

-- Reagent Economy
function R.NoReagents() return ns.HasLegacyTalent(R.ECONOMY) or false end

function R.UsesReagent(def)
    if def.supersededBy and ns.IsPlayerSpell(def.supersededBy) then return false end
    for _, id in ipairs(def.spells) do if ns.IsPlayerSpell(id) then return true end end
    return false
end

-- the projectile subclass the equipped weapon shoots, or nil
function R.AmmoKind()
    if C_PaperDollInfo and C_PaperDollInfo.AmmoNeeded and C_PaperDollInfo.AmmoNeeded() == false then return nil end
    if UnitUsesAmmo and not UnitUsesAmmo("player") then return nil end
    local weapon = GetInventoryItemID("player", R.RANGED_SLOT)
    if not weapon then return nil end
    local classID, subclassID = R.Class(weapon)
    return classID == Enum.ItemClass.Weapon and R.SHOOTS[subclassID] or nil
end

function R.IsAmmo(id, kind)
    local classID, subclassID = R.Class(id)
    return classID == Enum.ItemClass.Projectile and subclassID == kind
end

-- the ammo to buy: the one in use when it's sold here, else the best your level can shoot; never weaker
-- than the best you carry
function R.PickAmmo(offers, kind, carried, level)
    local floorLevel = 0
    for _, id in ipairs(carried) do
        local itemLevel = R.Facts(id)
        if not itemLevel then return nil end   -- (not known yet: no guess with real gold)
        floorLevel = max(floorLevel, itemLevel)
    end
    local inUse = GetInventoryItemID("player", R.AMMO_SLOT)
    local best, bestLevel
    for _, offer in ipairs(offers) do
        if R.IsAmmo(offer.id, kind) then
            local itemLevel, needs = R.Facts(offer.id)
            if itemLevel and needs <= level and itemLevel >= floorLevel then
                if offer.id == inUse then return offer end
                if not best or itemLevel > bestLevel then best, bestLevel = offer, itemLevel end
            end
        end
    end
    return best
end

-- the water for the highest level you have reached, then the cheapest
function R.PickWater(offers, level)
    local best, bestNeeds
    for _, offer in ipairs(offers) do
        local _, needs = R.Facts(offer.id)
        if needs and needs <= level and level - needs <= R.WATER_BEHIND and R.IsDrink(offer.id) then
            local cheaper = best and needs == bestNeeds and offer.price * best.unit < best.price * offer.unit
            if not best or needs > bestNeeds or cheaper then best, bestNeeds = offer, needs end
        end
    end
    return best
end

function R.CountAll(ids)
    local n = 0
    for _, id in ipairs(ids) do n = n + R.Count(id) end
    return n
end

-- the shopping list: { id, left = items still to buy }
function R.Plan()
    local offers, list = R.Offers(), {}
    local _, class = UnitClass("player")
    local level = UnitLevel("player")
    local function Want(offer, stacks, have)
        local _, _, stack = R.Facts(offer.id)
        if stack and stacks * stack > have then list[#list + 1] = { id = offer.id, stack = stack, left = stacks * stack - have } end
    end
    if R.Wants("reagents") then
        local free
        for _, def in ipairs(R.REAGENTS[class] or {}) do
            local offer = R.UsesReagent(def) and R.Find(def.item)
            if offer then
                if free == nil then free = R.NoReagents() end
                if not free then Want(offer, R.Stacks("reagents"), R.Count(def.item)) end
            end
        end
    end
    local kind = R.Wants("ammo") and R.AmmoKind()
    if kind then
        -- (ammo above your level is kept for later: it doesn't count, nor set how good the bought one must be)
        local carried = R.Carried(function(id)
            if not R.IsAmmo(id, kind) then return false end
            local _, needs = R.Facts(id)
            return needs == nil or needs <= level
        end)
        local offer = R.PickAmmo(offers, kind, carried, level)
        -- (a warrior or rogue only pulls with it: one stack does)
        local stacks = class == "HUNTER" and R.Stacks("ammo") or 1
        if offer then Want(offer, stacks, R.CountAll(carried)) end
    end
    if R.Wants("water") and not R.NO_MANA[class] then
        local offer = R.PickWater(offers, level)
        if offer then
            -- every water you can drink counts, conjured too
            local unknown = false
            local carried = R.Carried(function(id)
                if R.Class(id) ~= Enum.ItemClass.Consumable then return false end
                local _, needs = R.Facts(id)
                if not needs then unknown = true end
                return needs and needs <= level and R.IsDrink(id)
            end)
            -- (one not known yet may be water: no guess with real gold)
            if not unknown then Want(offer, R.Stacks("water"), R.CountAll(carried)) end
        end
    end
    return list
end

-- true once the client knows every item the plan reads; asks for the others
function R.Loaded()
    local ready = (GetMerchantNumItems() or 0) > 0
    local function Ask(id)
        if C_Item.IsItemDataCachedByID(id) then return end
        C_Item.RequestLoadItemDataByID(id)
        ready = false
    end
    for _, offer in ipairs(R.Offers()) do Ask(offer.id) end
    if R.Wants("ammo") or R.Wants("water") then
        for _, id in ipairs(R.Carried(function(id)
            local classID = R.Class(id)
            return classID == Enum.ItemClass.Projectile or classID == Enum.ItemClass.Consumable
        end)) do Ask(id) end
    end
    return ready
end

--------------------------------------------------
-- 5. BUYING
-- R.visit, from the vendor opening to its closing: list, at (the entry being bought), budget, buy (the
-- purchase on its way: id, base count, amount, cost, unit), bought (items by id), order, spent, done
--------------------------------------------------
function R.Money(copper)
    if ns.Tweaks and ns.Tweaks.Money then return ns.Tweaks.Money(copper) end
    return GetMoneyString(copper, true)
end

function R.Credit(visit, buy, amount)
    if amount <= 0 then return end
    if not visit.bought[buy.id] then
        visit.bought[buy.id] = 0
        visit.order[#visit.order + 1] = buy.id
    end
    visit.bought[buy.id] = visit.bought[buy.id] + amount
    visit.spent = visit.spent + buy.cost * amount / buy.amount
end

-- the pass is over: counts what of a last purchase arrived, and says what was bought
function R.Finish(visit)
    if visit.done then return end
    visit.done = true
    local buy = visit.buy
    visit.buy = nil
    if buy then R.Credit(visit, buy, min(buy.amount, R.Count(buy.id) - buy.base)) end
    if R.passing == visit then
        R.passing = nil
        R.events:UnregisterEvent("BAG_UPDATE_DELAYED")
        R.events:UnregisterEvent("UI_ERROR_MESSAGE")
    end
    if #visit.order == 0 then return end
    local parts = {}
    for i, id in ipairs(visit.order) do
        local name, link = C_Item.GetItemInfo(id)
        parts[i] = visit.bought[id] .. "x " .. (link or name or "")
    end
    ns.Print(L["Restocked %s for %s."]:format(table.concat(parts, ", "), R.Money(floor(visit.spent + 0.5))))
end

-- buys nothing more; a purchase already sent has half a second to arrive, so it's in the report
function R.Halt(visit)
    if visit.halted then return end
    visit.halted = true
    if visit.buy then
        C_Timer.After(0.5, function() R.Finish(visit) end)
    else
        R.Finish(visit)
    end
end

-- still this vendor, still on, and no fight (shots fired would upset the counts)
function R.MayBuy(visit)
    return R.visit == visit and not visit.halted and not visit.done and R.On() and not InCombatLockdown()
end

function R.Next(visit)
    if not R.MayBuy(visit) then R.Halt(visit) return end
    while visit.list[visit.at] do
        local want = visit.list[visit.at]
        local offer = want.left > 0 and R.Find(want.id)
        local amount, cost = 0, 0
        if offer then
            -- (limited stock is counted down here: the vendor's own number can lag behind a purchase)
            if want.stock and offer.stock then offer.stock = min(offer.stock, want.stock) end
            amount, cost = R.Amount(want.left, offer, min(visit.budget, GetMoney()), R.Room(want.id, want.stack))
        end
        if amount > 0 then
            local buy = { id = want.id, base = R.Count(want.id), amount = amount, cost = cost }
            visit.buy = buy
            want.left = want.left - amount
            want.stock = offer.stock and offer.stock - amount / offer.unit
            visit.budget = visit.budget - cost
            BuyMerchantItem(offer.index, amount)
            C_Timer.After(R.ARRIVE, function()
                if visit.buy == buy then R.Halt(visit) end
            end)
            return
        end
        visit.at = visit.at + 1
    end
    R.Finish(visit)
end

-- the bags changed: once the whole purchase is in them, the next one
function R.Arrived(visit)
    local buy = visit.buy
    if not buy or visit.halted then return end
    local got = R.Count(buy.id) - buy.base
    if got < buy.amount then return end
    visit.buy = nil
    R.Credit(visit, buy, buy.amount)
    -- more came than was asked for: stop rather than spend on
    if got > buy.amount then R.Halt(visit) return end
    R.Next(visit)
end

function R.Begin(visit, try)
    if not R.MayBuy(visit) or visit.list then return end
    if not R.Loaded() and try < R.LOAD_TRIES then
        C_Timer.After(0.3, function() R.Begin(visit, try + 1) end)
        return
    end
    visit.list, visit.at = R.Plan(), 1
    if #visit.list == 0 then visit.done = true return end
    visit.budget = R.Budget()
    R.passing = visit
    R.events:RegisterEvent("BAG_UPDATE_DELAYED")
    R.events:RegisterEvent("UI_ERROR_MESSAGE")
    R.Next(visit)
end

-- Auto Sell Junk and Auto Repair go first (Tweaks.lua OnMerchantShow): their gold and bag slots count, and
-- the junk report reads your gold 1.5 s in, or 3 s when a second sale was needed
function R.Open()
    if R.visit then return end
    local visit = { bought = {}, order = {}, spent = 0 }
    R.visit = visit
    if IsShiftKeyDown() or not R.On() then visit.done = true return end
    local db = R.Db()
    local function Junk() return C_MerchantFrame.GetNumJunkItems() > 0 end
    local function Start() R.Begin(visit, 1) end
    if db.sellJunk and C_MerchantFrame.IsSellAllJunkEnabled() and Junk() then
        C_Timer.After(1.45, function() C_Timer.After(Junk() and 1.8 or 0.3, Start) end)
    else
        C_Timer.After(db.autoRepair and CanMerchantRepair() and 1 or 0.3, Start)
    end
end

function R.Close()
    local visit = R.visit
    R.visit = nil
    if visit and not visit.done then R.Halt(visit) end
end

--------------------------------------------------
-- 6. EVENTS: the vendor's only while it's on, the bags' only while buying
--------------------------------------------------
R.events = CreateFrame("Frame")

function R:Refresh()
    if R.On() then
        R.events:RegisterEvent("MERCHANT_SHOW")
        R.events:RegisterEvent("MERCHANT_CLOSED")
    else
        R.events:UnregisterEvent("MERCHANT_SHOW")
        R.events:UnregisterEvent("MERCHANT_CLOSED")
        R.Close()
    end
end

R.events:RegisterEvent("PLAYER_LOGIN")
R.events:SetScript("OnEvent", function(self, event)
    if event == "MERCHANT_SHOW" then
        R.Open()
    elseif event == "MERCHANT_CLOSED" then
        R.Close()
    elseif event == "BAG_UPDATE_DELAYED" then
        if R.passing then R.Arrived(R.passing) end
    elseif event == "UI_ERROR_MESSAGE" then
        -- full bags, not enough gold, sold out: no more purchases
        if R.passing then R.Halt(R.passing) end
    else
        self:UnregisterEvent("PLAYER_LOGIN")
        R:Refresh()
    end
end)
