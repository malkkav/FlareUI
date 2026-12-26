-- Restock at Vendors (Modules/Restock.lua): the arithmetic, what each class buys, and every stop.
-- A small vendor sells for real gold: purchases take money at once and reach the bags later, on a clock.
local function Eq(got, want, what)
    if got ~= want then error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2) end
end

-- id = { class, subclass, item level, needed level, stack, drink }
local ITEMS = {
    [17020] = { 15, 1, 1, 0, 20 }, [17031] = { 15, 1, 1, 0, 10 }, [17030] = { 15, 1, 1, 0, 5 },
    [5140] = { 15, 1, 1, 0, 20 }, [17029] = { 15, 1, 1, 0, 20 }, [17028] = { 15, 1, 1, 0, 20 }, [21177] = { 15, 1, 1, 0, 100 },
    [17034] = { 15, 1, 1, 0, 20 }, [17035] = { 15, 1, 1, 0, 20 },
    [159] = { 0, 5, 5, 1, 20, true }, [1645] = { 0, 5, 45, 35, 20, true }, [8766] = { 0, 5, 55, 45, 20, true },
    [19301] = { 0, 5, 55, 45, 20, true }, [8079] = { 0, 5, 65, 55, 20, true }, [4540] = { 0, 5, 5, 1, 20 },
    [2512] = { 6, 2, 5, 1, 200 }, [2515] = { 6, 2, 15, 10, 200 }, [11285] = { 6, 2, 45, 40, 200 },
    [12654] = { 6, 2, 59, 54, 200 }, [11284] = { 6, 3, 45, 40, 200 },
    [100] = { 2, 2, 50, 1, 1 }, [101] = { 2, 3, 50, 1, 1 }, [102] = { 2, 16, 50, 1, 1 },
}

local function World(o)
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local w = { ui = ui, env = env, money = o.money or 1000000, bags = {}, buys = {}, texts = {}, requested = {},
                now = 0, timers = {}, offers = o.offers or {}, repair = o.repair or 0, uncached = {}, latency = 0.1 }
    -- bags: 0 = backpack, 1 = quiver (family 1) when asked for
    w.size = { [0] = o.slots or 16, [1] = o.quiver or 0 }
    for bag = 0, 4 do w.bags[bag] = {} end
    function w.after(delay, fn) w.timers[#w.timers + 1] = { at = w.now + delay, fn = fn, n = #w.timers } end
    function w.run(seconds)
        local stop = w.now + seconds
        while true do
            local first
            for i, t in ipairs(w.timers) do
                if t.at <= stop + 1e-9 and (not first or t.at < w.timers[first].at) then first = i end
            end
            if not first then break end
            local t = table.remove(w.timers, first)
            w.now = math.max(w.now, t.at)
            t.fn()
        end
        w.now = stop
    end
    function w.add(id, n)
        for bag = 4, 0, -1 do
            local fits = bag ~= 1 or ITEMS[id][1] == 6
            for slot = 1, fits and (w.size[bag] or 0) or 0 do
                local s = w.bags[bag][slot]
                if n > 0 and (not s or (s.itemID == id and s.stackCount < ITEMS[id][5])) then
                    local put = math.min(n, ITEMS[id][5] - (s and s.stackCount or 0))
                    w.bags[bag][slot] = { itemID = id, stackCount = (s and s.stackCount or 0) + put }
                    n = n - put
                end
            end
        end
        assert(n == 0, "no room in the bags for a purchase")
    end
    function w.count(id)
        local n = 0
        for bag = 0, 4 do for _, s in pairs(w.bags[bag]) do if s.itemID == id then n = n + s.stackCount end end end
        return n
    end
    for id, n in pairs(o.carry or {}) do w.add(id, n) end

    env.Enum = { ItemClass = { Consumable = 0, Weapon = 2, Projectile = 6 } }
    env.NUM_BAG_SLOTS = 4
    env.C_Timer = { After = w.after }
    env.C_Container = {
        GetContainerNumSlots = function(bag) return w.size[bag] or 0 end,
        GetContainerItemID = function(bag, slot) local s = w.bags[bag][slot] return s and s.itemID end,
        GetContainerItemInfo = function(bag, slot) return w.bags[bag][slot] end,
        GetContainerNumFreeSlots = function(bag)
            local used = 0
            for _ in pairs(w.bags[bag]) do used = used + 1 end
            return (w.size[bag] or 0) - used, bag == 1 and 1 or 0
        end,
    }
    env.C_Item = {
        GetItemCount = w.count,
        GetItemInfoInstant = function(id) return id, "", "", "", 0, ITEMS[id][1], ITEMS[id][2] end,
        GetItemInfo = function(id)
            local i = ITEMS[id]
            if w.uncached[id] then return nil end
            return "item" .. id, "[" .. id .. "]", 1, i[3], i[4], "", "", i[5]
        end,
        GetItemSpell = function(id) if ITEMS[id][6] then return "Drink", 1 end if ITEMS[id][1] == 0 then return "Food", 2 end end,
        GetItemFamily = function(id) return ITEMS[id][1] == 6 and ITEMS[id][2] == 2 and 1 or 0 end,
        IsItemDataCachedByID = function(id) return not w.uncached[id] end,
        RequestLoadItemDataByID = function(id) w.requested[id] = (w.requested[id] or 0) + 1 end,
    }
    env.C_Spell = { GetSpellName = function(id) return id == 432 and "Drink" or nil end }
    env.C_PaperDollInfo = { AmmoNeeded = function() return o.ammoNeeded ~= false end }
    env.UnitUsesAmmo = function() return o.usesAmmo ~= false end
    env.UnitClass = function() return "x", o.class end
    env.UnitLevel = function() return o.level or 60 end
    env.GetInventoryItemID = function(_, slot) if slot == 18 then return o.weapon end return o.inUse end
    env.GetMoney = function() return w.money end
    env.GetMoneyString = function(copper) return copper .. "c" end
    env.CanMerchantRepair = function() return w.repair > 0 end
    env.GetRepairAllCost = function() return w.repair, w.repair > 0 end
    env.GetMerchantNumItems = function() return #w.offers end
    env.GetMerchantItemID = function(i) return w.offers[i] and w.offers[i].id end
    env.GetMerchantItemMaxStack = function(i) return w.offers[i].max or ITEMS[w.offers[i].id][5] end
    w.junk = o.junk or 0
    env.C_MerchantFrame = {
        IsSellAllJunkEnabled = function() return true end,
        GetNumJunkItems = function() return w.junk end,
        GetItemInfo = function(i)
            local f = w.offers[i]
            return f and { price = f.price or 100, stackCount = f.unit or 1, numAvailable = f.stock or -1,
                           isPurchasable = f.purchasable ~= false, hasExtendedCost = f.extended or false, currencyID = f.currency }
        end,
    }
    env.BuyMerchantItem = function(i, n)
        local f = w.offers[i]
        local unit = f.unit or 1
        assert(n > 0 and n % unit == 0, "part of a bundle asked for")
        assert(n <= (f.max or ITEMS[f.id][5]), "more than one purchase takes")
        assert(not f.extended and not f.currency, "bought for something other than gold")
        local cost = n / unit * (f.price or 100)
        assert(cost <= w.money, "bought without the gold")
        assert(not f.realStock or n / unit <= f.realStock, "more than the vendor has")
        if f.realStock then f.realStock = f.realStock - n / unit end
        w.money = w.money - cost
        w.buys[#w.buys + 1] = { id = f.id, n = n, at = w.now }
        if w.onBuy and w.onBuy(#w.buys, f.id, n) then return end
        w.after(w.latency, function() w.add(f.id, n * (w.times or 1)) ui:emit("BAG_UPDATE_DELAYED") end)
    end
    local tweaks = { enabled = o.enabled, restock = o.restock, restockReagents = o.reagents, restockAmmo = o.ammo, restockWater = o.water,
                     sellJunk = o.sellJunk, autoRepair = o.autoRepair }
    local known = {}
    for _, id in ipairs(o.spells or {}) do known[id] = true end
    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        db = { profile = { tweaks = tweaks }, global = {} },
        IsPlayerSpell = function(id) return known[id] == true end,
        BagModuleOn = function() return o.bagModule ~= false end,
        Print = function(text) w.texts[#w.texts + 1] = text end,
        Compat = {},
    }
    w.ns, w.tweaks = ns, tweaks
    ui:load("Modules/Restock.lua", ns)
    w.R = ns.Restock
    ui:emit("PLAYER_LOGIN")
    function w.open() ui:emit("MERCHANT_SHOW") end
    function w.close() ui:emit("MERCHANT_CLOSED") end
    function w.visit(seconds) w.open() w.run(seconds or 30) w.close() w.run(10) end
    return w
end

local function Listening(w, event) return w.R.events:IsEventRegistered(event) end

-- 1. the arithmetic ------------------------------
do
    local R = World({ class = "MAGE" }).R
    local function A(need, offer, gold, room)
        offer.perCall = offer.perCall or 1000
        local n, cost = R.Amount(need, offer, gold or 1e9, room or 1e9)
        return n .. "/" .. cost
    end
    Eq(A(0, { unit = 1, price = 10 }), "0/0", "nothing needed")
    Eq(A(-5, { unit = 1, price = 10 }), "0/0", "more than enough")
    Eq(A(7, { unit = 1, price = 10 }), "7/70", "single items")
    Eq(A(7, { unit = 5, price = 10 }), "10/20", "bundles round up, by less than one bundle")
    Eq(A(10, { unit = 5, price = 10 }), "10/20", "an exact fit buys no bundle more")
    Eq(A(1, { unit = 200, price = 50 }), "200/50", "one bundle at least")
    Eq(A(50, { unit = 5, price = 10, stock = 3 }), "15/30", "stock counts bundles")
    Eq(A(50, { unit = 5, price = 10, stock = 0 }), "0/0", "sold out")
    Eq(A(50, { unit = 5, price = 10 }, 39), "15/30", "gold")
    Eq(A(50, { unit = 5, price = 10 }, 9), "0/0", "not enough for one bundle")
    Eq(A(50, { unit = 5, price = 10 }, nil, 14), "10/20", "room")
    Eq(A(50, { unit = 5, price = 10 }, nil, 4), "0/0", "no room for a bundle")
    Eq(A(50, { unit = 5, price = 10, perCall = 20 }), "20/40", "one purchase's most")
end

-- 2. off: nothing listens, nothing is bought -----
for _, o in ipairs({ {}, { restock = "none" }, { restock = false }, { restock = "reagents", bagModule = false } }) do
    o.class, o.spells, o.offers = "MAGE", { 23028 }, { { id = 17020 } }
    local w = World(o)
    Eq(Listening(w, "MERCHANT_SHOW"), false, "off: the vendor event")
    w.R.Open() w.run(10)
    Eq(#w.buys, 0, "off: purchases")
end
do
    local w = World({ class = "MAGE" })
    w.ns.db.profile = nil
    Eq(w.R.On(), false, "no settings yet")
    Eq(w.R.Stacks("ammo"), 5, "no settings yet: the default amount")
end

-- 3. reagents by class ---------------------------
do
    local w = World({ class = "MAGE", restock = "reagents", spells = { 23028, 3561 }, carry = { [17020] = 7 },
        offers = { { id = 159, unit = 5 }, { id = 17020, price = 1000 }, { id = 17031, price = 2000 }, { id = 5140 } } })
    Eq(Listening(w, "MERCHANT_SHOW"), true, "on: the vendor event")
    w.visit()
    Eq(w.count(17020), 20, "Arcane Powder to one stack")
    Eq(w.count(17031), 10, "Runes to one stack of their own size")
    Eq(w.count(5140), 0, "another class's reagent")
    Eq(w.count(159), 0, "water isn't ticked")
    Eq(w.money, 1000000 - 13 * 1000 - 10 * 2000, "paid")
    Eq(#w.texts, 1, "one chat line")
    Eq(w.texts[1], "Restocked 13x [17020], 10x [17031] for 33000c.", "the chat line")
    Eq(Listening(w, "BAG_UPDATE_DELAYED") or Listening(w, "UI_ERROR_MESSAGE"), false, "bag events after the pass")
    w.visit()
    Eq(#w.texts, 1, "a full bag: no purchase, no line")
end
local function One(o, id) local w = World(o) w.visit() return w.count(id), w end
Eq(One({ class = "MAGE", restock = "reagents", spells = {}, offers = { { id = 17020 } } }, 17020), 0, "a spell not known")
Eq(One({ class = "SHAMAN", restock = "reagents", spells = { 20608 }, offers = { { id = 17030 } } }, 17030), 5, "Ankhs")
Eq(One({ class = "ROGUE", restock = "reagents", reagents = 2, spells = { 1856 }, offers = { { id = 5140 } } }, 5140), 40, "two stacks, two purchases")
Eq(One({ class = "PALADIN", restock = "reagents", spells = { 25898 }, carry = { [21177] = 95 },
    offers = { { id = 21177, unit = 20 } } }, 21177), 115, "a bundle over, no more")
Eq(One({ class = "DRUID", restock = "reagents", spells = { 20484, 20739 }, offers = { { id = 17034 }, { id = 17035 } } }, 17034), 0,
    "a lower rank's seed")
for _, case in ipairs({ { { 21562 }, 20, 0 }, { { 21562, 21564 }, 0, 20 }, { { 27681 }, 0, 20 }, { { 27683 }, 0, 20 } }) do
    -- Holy Candles for the first Prayer of Fortitude; Sacred for the second, Spirit and Shadow Protection
    local _, w = One({ class = "PRIEST", restock = "reagents", spells = case[1], offers = { { id = 17028 }, { id = 17029 } } }, 17028)
    Eq(w.count(17028), case[2], "Holy Candles, spell " .. case[1][#case[1]])
    Eq(w.count(17029), case[3], "Sacred Candles, spell " .. case[1][#case[1]])
end
Eq(One({ class = "WARRIOR", restock = "reagents", offers = { { id = 17020 } } }, 17020), 0, "a class without reagents")
Eq(One({ class = "MAGE", restock = "reagents", spells = { 23028, 1225503 }, offers = { { id = 17020 } } }, 17020), 0, "Reagent Economy as a spell")
do  -- Reagent Economy as a talent node
    for _, case in ipairs({ { 1, 1225503, 0 }, { 0, 1225503, 20 }, { 1, 5, 20 } }) do
        local w = World({ class = "MAGE", restock = "reagents", spells = { 23028 }, offers = { { id = 17020 } } })
        w.env.Constants = { LegacyConsts = { LEGACY_TREE_PROFESSIONS_ID = 1, LEGACY_TREE_ADVENTURE_ID = 2, LEGACY_TREE_PROGRESSION_ID = 3 } }
        w.env.C_Traits = {
            GetConfigIDByTreeID = function(tree) return tree == 2 and 9 or nil end,
            GetTreeNodes = function() return { 70 } end,
            GetNodeInfo = function() return { activeRank = case[1], activeEntry = { entryID = 71 } } end,
            GetEntryInfo = function() return { definitionID = 72 } end,
            GetDefinitionInfo = function() return { spellID = case[2] } end,
        }
        w.visit()
        Eq(w.count(17020), case[3], "the talent, rank " .. case[1] .. " spell " .. case[2])
        local taken = case[3] == 0
        Eq(w.ns.HasLegacyTalent(1225503), taken or nil, "a tree that can't be read could hold it")
        w.env.C_Traits.GetConfigIDByTreeID = function(tree) assert(tree ~= 0) return 9 end
        Eq(w.ns.HasLegacyTalent(1225503), taken, "every tree read")
        for name, broken in pairs({ GetTreeNodes = false, GetNodeInfo = false, GetEntryInfo = case[1] == 0, GetDefinitionInfo = case[1] == 0 }) do
            local real = w.env.C_Traits[name]
            w.env.C_Traits[name] = function() end
            -- (an untaken talent is known to be untaken without its name)
            local want = nil
            if broken then want = false end
            Eq(w.ns.HasLegacyTalent(1225503), want, name .. " gives nothing, rank " .. case[1])
            w.env.C_Traits[name] = real
        end
        w.env.Constants.LegacyConsts.LEGACY_TREE_PROGRESSION_ID = nil
        Eq(w.ns.HasLegacyTalent(1225503), taken or nil, "a tree the client doesn't name")
    end
end

-- 4. ammo ----------------------------------------
local ARROWS = { { id = 2512, unit = 200 }, { id = 2515, unit = 200 }, { id = 11285, unit = 200 }, { id = 11284, unit = 200 } }
local function Hunter(o)
    o.class, o.restock, o.offers, o.weapon = o.class or "HUNTER", "ammo", o.offers or ARROWS, o.weapon or 100
    o.quiver = o.quiver or 16
    local w = World(o)
    w.visit()
    return w
end
Eq(Hunter({}).count(11285), 1000, "no arrows left: the best, five stacks")
Eq(Hunter({ level = 39 }).count(2515), 1000, "the best this level shoots")
Eq(Hunter({ weapon = 101 }).count(11284), 1000, "a gun takes bullets")
do
    local w = Hunter({ inUse = 2515, carry = { [2515] = 350 } })
    Eq(w.count(2515), 1150, "the arrows in use, up to the amount")
    Eq(w.count(11285), 0, "no other kind")
    w = Hunter({ inUse = 2512, carry = { [2512] = 100, [2515] = 100 } })
    Eq(w.count(2512), 100, "never weaker than carried, though in use")
    Eq(w.count(11285), 800, "all arrows count")
    w = Hunter({ carry = { [12654] = 10 } })
    Eq(#w.buys, 0, "the vendor has only weaker arrows")
    w = Hunter({ level = 39, carry = { [11285] = 200 } })
    Eq(w.count(2515), 1000, "arrows above your level neither count nor stop it")
    w = Hunter({ ammo = 2, carry = { [11284] = 400 } })
    Eq(w.count(11285), 400, "bullets don't count as arrows")
end
Eq(Hunter({ class = "WARRIOR", ammo = 10 }).count(11285), 200, "a warrior: one stack")
Eq(#Hunter({ weapon = 102 }).buys, 0, "thrown weapons")
Eq(#Hunter({ usesAmmo = false }).buys, 0, "no ammo used")
Eq(#Hunter({ ammoNeeded = false }).buys, 0, "no ammo needed")
do
    local w = World({ class = "HUNTER", restock = "ammo", offers = ARROWS })
    w.visit()
    Eq(#w.buys, 0, "no ranged weapon")
    -- the quiver's free slots count, the quiver never holds water
    w = Hunter({ slots = 1, quiver = 2 })
    Eq(w.count(11285), 600, "as many as the quiver and the backpack hold")
    w = World({ class = "HUNTER", restock = "water", slots = 1, quiver = 10, offers = { { id = 8766, unit = 5 } } })
    w.visit()
    Eq(w.count(8766), 20, "water: the backpack only")
end

-- 5. water ---------------------------------------
local WATERS = { { id = 159, unit = 5 }, { id = 4540, unit = 5 }, { id = 8766, unit = 5, price = 200 }, { id = 1645, unit = 5 } }
local function Drinker(o)
    o.class, o.restock, o.offers = o.class or "PRIEST", "water", o.offers or WATERS
    local w = World(o)
    w.visit()
    return w
end
Eq(Drinker({}).count(8766), 40, "the best water, two stacks")
Eq(Drinker({ level = 44 }).count(1645), 40, "the best this level drinks")
Eq(#Drinker({ class = "ROGUE" }).buys, 0, "no mana, no water")
Eq(Drinker({ carry = { [8079] = 33 } }).count(8766), 10, "conjured water counts")
Eq(Drinker({ level = 50, carry = { [8079] = 40 } }).count(8766), 40, "water too high to drink doesn't")
Eq(Drinker({ carry = { [4540] = 40 } }).count(8766), 40, "bread doesn't")
Eq(#Drinker({ offers = { { id = 159, unit = 5 } } }).buys, 0, "beginners' water at 60")
Eq(Drinker({ offers = { { id = 8766, unit = 5, price = 200 }, { id = 19301, unit = 5, price = 150 } } }).count(19301), 40, "the cheaper of two alike")

-- 6. gold ----------------------------------------
local function Mage(o)
    o.class, o.restock, o.spells = "MAGE", "reagents", o.spells or { 23028 }
    o.offers = o.offers or { { id = 17020, price = 1000 } }
    return World(o)
end
local function Bought(o, seconds) local w = Mage(o) w.visit(seconds) return w.count(17020), w end
Eq(Bought({ money = 20000 }), 10, "half of the gold at most")
Eq(Bought({ money = 1999 }), 0, "not enough for one")
Eq(Bought({ money = 30000, repair = 10000 }), 10, "repairs are kept aside first")
Eq(Bought({ money = 5000, repair = 9000 }), 0, "a repair that costs more than you have")
do  -- both purchases together stay within the half
    local w = Mage({ money = 50000, spells = { 23028, 3561 }, offers = { { id = 17020, price = 1000 }, { id = 17031, price = 2000 } } })
    w.visit()
    Eq(w.money, 26000, "the second item gets only what is left of the half")
    -- the player spends gold meanwhile
    w = Mage({ money = 50000, reagents = 2 })
    w.onBuy = function(n) if n == 1 then w.money = 3000 end end
    w.visit()
    Eq(w.count(17020), 23, "never more than the gold there is")
end
for what, offer in pairs({
    ["honour or items"] = { id = 17020, extended = true }, ["a currency"] = { id = 17020, currency = 5 },
    ["not for this character"] = { id = 17020, purchasable = false }, ["no price"] = { id = 17020, price = 0 },
}) do Eq(Bought({ offers = { offer } }), 0, "never bought: " .. what) end
Eq(Bought({ offers = { { id = 17020, extended = true }, { id = 17020, price = 10 } } }), 20, "the line that costs gold")

-- 7. stock, room, purchase size ------------------
do
    local w = Mage({ spells = { 23028, 3561 }, offers = { { id = 17020, stock = 3, realStock = 3 }, { id = 17031 } } })
    w.visit()   -- (the vendor's own number stays at 3 here: it lags)
    Eq(w.count(17020), 3, "limited stock")
    Eq(w.count(17031), 10, "and on to the next item")
    w = Mage({ offers = { { id = 17020, max = 8 } } })
    w.visit()
    Eq(#w.buys, 3, "20 in purchases of 8")
    Eq(w.count(17020), 20, "20 in purchases of 8: all")
    w = Mage({ slots = 1, carry = { [17020] = 5 }, spells = { 23028, 3561 }, offers = { { id = 17031 }, { id = 17020 } } })
    w.visit()
    Eq(w.count(17020), 20, "a started stack has room")
    Eq(w.count(17031), 0, "full bags take no other item")
end

-- 8. what stops or skips it ----------------------
do
    local w = Mage({})
    w.ui.shift = true w.open() w.ui.shift = false w.run(10)
    Eq(#w.buys, 0, "Shift held")
    w.close() w.visit()
    Eq(w.count(17020), 20, "the next visit without Shift")

    w = Mage({}) w.ui.combat = true w.visit()
    Eq(#w.buys, 0, "in a fight")
    w = Mage({ reagents = 5 })
    w.onBuy = function(n) if n == 2 then w.ui.combat = true end end
    w.visit()
    Eq(#w.buys, 2, "a fight starts")
    Eq(w.texts[1], "Restocked 40x [17020] for 40000c.", "a fight starts: what came is reported")

    w = Mage({}) w.open() w.close() w.run(10)
    Eq(#w.buys, 0, "closed at once")
    w = Mage({ reagents = 5 })
    w.open() w.run(0.35) w.close() w.run(10)
    Eq(#w.buys, 1, "closed with a purchase on its way")
    Eq(w.texts[1], "Restocked 20x [17020] for 20000c.", "closed: the last purchase is reported")
    Eq(#w.texts, 1, "closed: one line")

    -- one pass per visit, however often the vendor's event comes
    w = Mage({}) w.open() w.open() w.run(10)
    w.bags[0] = {} w.open() w.run(10)
    Eq(#w.buys, 1, "one pass per visit")

    -- an error, the option going off, nothing arriving, too much arriving
    w = Mage({ reagents = 5 })
    w.onBuy = function(n) if n == 2 then w.after(0.1, function() w.ui:emit("UI_ERROR_MESSAGE", 1, "Inventory is full.") end) return true end end
    w.visit()
    Eq(#w.buys, 2, "an error stops it")
    Eq(w.texts[1], "Restocked 20x [17020] for 20000c.", "an error: only what came is reported")
    w = Mage({ reagents = 5 })
    w.onBuy = function(n) if n == 1 then w.tweaks.restock = "none" w.R:Refresh() end end
    w.visit()
    Eq(#w.buys, 1, "turned off meanwhile")
    Eq(Listening(w, "MERCHANT_SHOW"), false, "turned off: the vendor event")
    w = Mage({}) w.onBuy = function() return true end w.visit()
    Eq(#w.buys, 1, "nothing arrives")
    Eq(#w.texts, 0, "nothing arrives: no line")
    w = Mage({ reagents = 5 }) w.times = 2 w.visit()
    Eq(#w.buys, 1, "more arrives than was asked for")
    -- a purchase in two parts waits for the second
    w = Mage({ reagents = 2 })
    w.onBuy = function(n, id)
        if n > 1 then return end
        w.after(0.1, function() w.add(id, 1) w.ui:emit("BAG_UPDATE_DELAYED") end)
        w.after(0.9, function() Eq(#w.buys, 1, "half of a purchase") w.add(id, 19) w.ui:emit("BAG_UPDATE_DELAYED") end)
        return true
    end
    w.visit()
    Eq(w.count(17020), 40, "a purchase in two parts")
    Eq(w.texts[1], "Restocked 40x [17020] for 40000c.", "a purchase in two parts: the line")
end

-- 9. data that comes late ------------------------
do
    local w = Mage({}) local offers = w.offers w.offers = {}
    w.open() w.run(1) w.offers = offers w.run(5)
    Eq(w.count(17020), 20, "the vendor's list comes late")
    w = Mage({}) w.uncached[17020] = true
    w.open() w.run(1)
    Eq(#w.buys, 0, "an item not loaded yet")
    assert(w.requested[17020], "it is asked for")
    w.uncached = {} w.run(5)
    Eq(w.count(17020), 20, "then loaded")
    w = Mage({}) w.uncached[17020] = true w.visit()
    Eq(#w.buys, 0, "never loaded")
    w = World({ class = "HUNTER", weapon = 100, restock = "ammo", offers = ARROWS, carry = { [12654] = 10 } })
    w.uncached[12654] = true w.visit()
    Eq(#w.buys, 0, "carried arrows it knows nothing about")
    w = World({ class = "PRIEST", restock = "water", offers = WATERS, carry = { [8079] = 40 } })
    w.uncached[8079] = true w.visit()
    Eq(#w.buys, 0, "a carried consumable it knows nothing about: no water")
end

-- 10. selling junk and repairing go first --------
do
    local w = Mage({ sellJunk = true, junk = 3 })
    w.open() w.junk = 0 w.run(30)
    assert(w.buys[1].at > 1.5, "after the junk report")
    w = Mage({ sellJunk = true, junk = 3 })
    w.open() w.run(30)
    assert(w.buys[1].at > 3, "after a second sale's report")
    w = Mage({ junk = 3 })
    w.open() w.run(30)
    assert(w.buys[1].at < 1, "Auto Sell Junk off: no wait")
    w = Mage({ sellJunk = true, junk = 3, bagModule = false })
    w.open() w.run(30)
    Eq(#w.buys, 0, "Bags & Looting off: nothing bought")
    w = Mage({ autoRepair = true, repair = 50 })
    w.open() w.run(30)
    assert(w.buys[1].at >= 1, "after the repair")
    -- FlareUI's own money text when Tweaks is there
    w.ns.Tweaks = { Money = function(copper) return "<" .. copper .. ">" end }
    Eq(w.R.Money(5), "<5>", "the money text")
end

print("PASS restock: amounts, classes, ammo, water, gold, stock, room, stops, late data, junk and repairs first")
