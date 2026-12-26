-- Bags & Looting's vendor and looting options live in Modules/Tweaks.lua, Quality of Life's file: they run while
-- Bags & Looting is on, with Quality of Life switched off too.
local function World(bagsOn)
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local w = { ui = ui, env = env, repair = 50, junk = 2, sales = 0, looted = {}, sets = 0 }
    env.GetLocale, env.GetRealmName = function() return "enUS" end, function() return "Forever" end
    env.GetCVar, env.GetCVarBool, env.SetCVar = function() return "0" end, function() return false end, function() end
    env.C_CVar = { GetCVarDefault = function() end, GetCVarInfo = function() end }
    env.securecallfunction = function(callback, ...) return callback(...) end
    env.UnitName, env.UnitGUID = function() return "Marin", "Reed" end, function() return "Player-1" end
    env.UnitClass = function() return "Hunter", "HUNTER" end
    env.UnitAffectingCombat = function() return false end
    env.UnitExists = function(unit) return unit == "player" or unit == "pet" end
    env.canaccessvalue = function() return true end
    env.print, env.SlashCmdList = function() end, {}
    env.StaticPopup_Show, env.StaticPopup_Hide = function() end, function(key) w.hidden = key end
    env.ConfirmLootSlot = function(id) w.confirmed = id end
    env.EventUtil = { ContinueOnAddOnLoaded = function() end }
    local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
    ui:load("Libs/LibStub/LibStub.lua", ns)
    ui:load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua", ns)
    ui:load("Libs/AceEvent-3.0/AceEvent-3.0.lua", ns)
    env.LibStub:NewLibrary("AceDB-3.0", 1)
    env.LibStub:NewLibrary("FlareEditMode", 1).IsInEditMode = function() return false end
    ui:load("Core.lua", ns)
    ns.db = { global = {}, profile = { tweaks = {
        enabled = false, bagModule = bagsOn, bagModuleSeeded = true, questsMoved = true, vendorMoved = true,
        autoRepair = true, sellJunk = true, fasterLoot = true, skipLootConfirm = true, petFood = true, acceptRes = true,
    } } }
    local vendor = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
    vendor.selectedTab = 1
    env.MerchantFrame_UpdateMerchantInfo, env.MerchantFrame_UpdateBuybackInfo = function() end, function() end
    env.GetMoney, env.GetMoneyString = function() return 500 end, function(value) return tostring(value) end
    env.CanMerchantRepair = function() return true end
    env.GetRepairAllCost = function() return w.repair, w.repair > 0 end
    env.RepairAllItems = function() w.repair = 0 end
    env.C_MerchantFrame = {
        IsSellAllJunkEnabled = function() return true end, GetNumJunkItems = function() return w.junk end,
        SellAllJunkItems = function() w.sales, w.junk = w.sales + 1, 0 end,
    }
    env.GetNumLootItems = function() return 2 end
    -- (a taken slot is empty from then on)
    local taken = {}
    env.Enum = env.Enum or {}
    env.Enum.LootSlotType = { None = 0, Item = 1, Money = 2, Currency = 3 }
    env.GetLootSlotType = function(slot) return taken[slot] and 0 or 1 end
    env.LootSlot = function(slot) taken[slot] = true w.looted[#w.looted + 1] = slot end
    env.AcceptResurrect = function() w.resurrected = true end
    local bag = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
    local food = env.CreateFrame("Button", nil, bag)
    food.GetBagID, food.GetID = function() return 0 end, function() return 1 end
    bag.EnumerateValidItems, bag.UpdateItems = function() return ipairs({ food }) end, function() end
    env.C_Container = { GetContainerItemID = function() return 123 end }
    env.C_PetInfo = { CanPetEatItem = function() return true end }
    w.food, w.bag = food, bag
    ui:load("Modules/TweaksCVars.lua", ns)
    ui:load("Modules/Tweaks.lua", ns)
    ns.EquipmentSets = { Refresh = function() w.sets = w.sets + 1 end }
    w.ns, w.tweaks, w.db = ns, ns.Tweaks, ns.db.profile.tweaks
    -- (Core.lua: ShouldLoad is asked, and Init runs only with the module's own switch on)
    assert(w.tweaks:ShouldLoad())
    vendor:Show()
    ui:emit("MERCHANT_SHOW")
    ui:emit("LOOT_READY", true)
    ui:emit("LOOT_BIND_CONFIRM", 4)
    ui:emit("RESURRECT_REQUEST", "Mira")
    bag:UpdateItems()
    ui:flushTimers()
    return w
end

local on = World(true)
assert(on.repair == 0 and on.sales == 1, "repairs and sells junk")
assert(#on.looted == 2, "Faster Auto Loot")
assert(on.confirmed == 4 and on.hidden == "LOOT_BIND", "Skip Loot Confirmations")
assert(on.food.FlareUI_PetFood and on.food.FlareUI_PetFood:IsShown(), "Pet Food in Bags")
assert(not on.resurrected and not on.tweaks.initialized, "Quality of Life's own options stay off")
-- a change on the Bags & Looting page reaches them
on.db.petFood = false
on.tweaks:Refresh()
assert(not on.food.FlareUI_PetFood:IsShown() and on.sets == 1, "the paw goes with its switch")
-- asked twice (a profile change): nothing is set up again
on.junk = 1
assert(on.tweaks:ShouldLoad())
on.ui:emit("MERCHANT_SHOW")
assert(on.sales == 2, "one sale, not two")

local off = World(false)
assert(off.repair == 50 and off.sales == 0 and #off.looted == 0 and not off.confirmed and not off.food.FlareUI_PetFood,
    "Bags & Looting off too: nothing")
off.tweaks:Refresh()
assert(off.sets == 0)
print("PASS: Bags & Looting's vendor and looting options with Quality of Life off")
