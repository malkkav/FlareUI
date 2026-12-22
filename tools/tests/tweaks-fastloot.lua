-- Run from the repository root: luajit tools/tests/tweaks-fastloot.lua
-- Focused, isolated regression tests for Faster Auto Loot in Modules/Tweaks.lua.

local NONE, ITEM, MONEY, CURRENCY = 0, 1, 2, 3

local function newHarness(opts)
    opts = opts or {}
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    ui.time = 100

    local lootCalls, closes, fades = {}, 0, {}
    local bags = opts.bags or { [0] = { 5, 0 }, [1] = { 0, 0 }, [2] = { 0, 0 }, [3] = { 0, 0 }, [4] = { 0, 0 } }
    local slots = opts.slots or {}

    env.BACKPACK_CONTAINER, env.NUM_BAG_SLOTS = 0, 4
    env.Enum = { LootSlotType = { None = NONE, Item = ITEM, Money = MONEY, Currency = CURRENCY } }
    env.ERR_INV_FULL = "Inventory is full."
    env.ERR_BAG_FULL = "That bag is full."
    env.ERR_LOOT_NO_SPACE = "You don't have enough room in your bags."
    env.ERR_ITEM_MAX_COUNT = "You can't carry any more of those items."
    env.GetCVar = function() return "0" end
    env.GetCVarBool = function() return false end
    env.SetCVar = function() end
    env.C_CVar = { GetCVarDefault = function() end, GetCVarInfo = function() end }
    env.securecallfunction = function(fn, ...) return fn(...) end
    env.GetLocale = function() return "enUS" end
    env.GetRealmName = function() return "Forever" end
    env.UnitName = function() return "Marin", "Reed" end
    env.UnitGUID = function() return "Player-Test" end
    env.UnitFactionGroup = function() return "Alliance" end
    env.UnitClass = function() return "Hunter", "HUNTER" end
    env.UnitIsUnit = function(a, b) return a == b end
    env.UnitAffectingCombat = function() return false end
    env.UnitExists = function() return false end
    env.canaccessvalue = function(v) return v ~= "secret" end
    env.C_AddOns.IsAddOnLoaded = function() return false end
    env.EventUtil = { ContinueOnAddOnLoaded = function() end }
    env.StaticPopup_Show = function() end
    env.StaticPopup_Hide = function() end
    env.ConfirmLootSlot = function() end
    env.ConfirmLootRoll = function() end
    env.GetPhysicalScreenSize = function() return 2560, 1440 end
    env.SlashCmdList = {}
    env.NUM_CHAT_WINDOWS = 1
    env.C_Container = {
        GetContainerNumFreeSlots = function(bag)
            local info = bags[bag]
            if not info then return 0, 0 end
            return info[1], info[2]
        end,
    }
    env.GetNumLootItems = function() return #slots end
    env.GetLootSlotType = function(i) return slots[i] and slots[i].type or NONE end
    env.GetLootSlotInfo = function(i)
        local s = slots[i]
        return nil, nil, 1, nil, 1, s and s.locked or false
    end
    env.LootSlot = function(slot) lootCalls[#lootCalls + 1] = slot end
    env.CloseLoot = function() closes = closes + 1 end

    local lootFrame = env.CreateFrame("Frame", "LootFrame", env.UIParent)
    lootFrame:Hide()

    local ns = { L = setmetatable({}, { __index = function(_, k) return k end }) }
    ui:load("Libs/LibStub/LibStub.lua", ns)
    ui:load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua", ns)
    ui:load("Libs/AceEvent-3.0/AceEvent-3.0.lua", ns)
    env.LibStub:NewLibrary("AceDB-3.0", 1)
    env.LibStub:NewLibrary("FlareEditMode", 1).IsInEditMode = function() return false end
    ui:load("Core.lua", ns)

    local db = {
        enabled = true, bagModule = true, bagModuleSeeded = true,
        fasterLoot = true, skipLootConfirm = opts.skipLootConfirm == true,
    }
    ns.db = { profile = { tweaks = db }, global = { forcedCVars = {} } }
    if opts.gamepad ~= nil then ns.IsGamepadUI = function() return opts.gamepad end end
    if opts.fadeBlizzard then
        ns.FadeBlizzard = function(region, alpha) fades[#fades + 1] = { region = region, alpha = alpha } end
    end

    ui:load("Modules/TweaksCVars.lua", ns)
    ui:load("Modules/Tweaks.lua", ns)
    ns.Tweaks:Init()

    return {
        ui = ui, env = env, ns = ns, db = db, tweaks = ns.Tweaks,
        lootFrame = lootFrame, lootCalls = lootCalls, fades = fades,
        setSlots = function(s) slots = s end,
        setBags = function(b) bags = b end,
        closes = function() return closes end,
    }
end

-- 1. Full general bags with single or multiple ordinary items: no LootSlot calls, window stays visible
do
    local full = { [0] = { 0, 0 }, [1] = { 0, 0 }, [2] = { 0, 0 }, [3] = { 0, 0 }, [4] = { 0, 0 } }
    local h = newHarness({ bags = full, slots = { { type = ITEM } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    h.ui:flushTimers()
    assert(#h.lootCalls == 0 and h.lootFrame:GetAlpha() == 1, "single item skipped with full general bags")

    local h2 = newHarness({ bags = full, slots = { { type = ITEM }, { type = ITEM }, { type = ITEM } } })
    h2.lootFrame:Show()
    h2.ui:emit("LOOT_READY", true)
    h2.ui:flushTimers()
    assert(#h2.lootCalls == 0 and h2.lootFrame:GetAlpha() == 1, "multiple items skipped with full general bags")
end

-- 2. Full general bags with free profession/ammo bag slots (family ~= 0): treated as full for ordinary items
do
    local h = newHarness({
        bags = { [0] = { 0, 0 }, [1] = { 0, 0 }, [2] = { 0, 0 }, [3] = { 5, 8 }, [4] = { 0, 0 } },
        slots = { { type = ITEM } },
    })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    h.ui:flushTimers()
    assert(h.tweaks.BagsFull() == true, "profession bag slots do not count as general bag space")
    assert(#h.lootCalls == 0 and h.lootFrame:GetAlpha() == 1, "ordinary item skipped and window visible")
end

-- 3. Full general bags: money/currency-only stays hidden and loots; mixed loots only money while showing window
do
    local full = { [0] = { 0, 0 }, [1] = { 0, 0 }, [2] = { 0, 0 }, [3] = { 0, 0 }, [4] = { 0, 0 } }
    local h = newHarness({ bags = full, slots = { { type = MONEY }, { type = CURRENCY } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(table.concat(h.lootCalls, ",") == "2,1", "money and currency still loot with full bags")
    assert(h.lootFrame:GetAlpha() == 0, "money/currency-only corpse stays hidden")
    h.ui:emit("LOOT_CLOSED")
    assert(h.lootFrame:GetAlpha() == 1, "opacity restored on LOOT_CLOSED")

    local h2 = newHarness({ bags = full, slots = { { type = ITEM }, { type = MONEY } } })
    h2.lootFrame:Show()
    h2.ui:emit("LOOT_READY", true)
    assert(table.concat(h2.lootCalls, ",") == "2", "only money slot requested on mixed corpse with full bags")
    assert(h2.lootFrame:GetAlpha() == 1, "window stays visible for the remaining item")
    h2.setSlots({ { type = ITEM }, { type = NONE } })
    h2.ui:flushTimers()
    assert(table.concat(h2.lootCalls, ",") == "2", "retry does not touch item slot once money is taken")
end

-- 4. Inventory error arriving after the first retry stops subsequent retries and reveals window
do
    local h = newHarness({ slots = { { type = ITEM }, { type = ITEM } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(table.concat(h.lootCalls, ",") == "2,1")
    h.setSlots({ { type = ITEM }, { type = NONE } })
    h.ui:flushTimers()
    assert(table.concat(h.lootCalls, ",") == "2,1,1", "first retry ran")
    h.ui:emit("UI_ERROR_MESSAGE", 3, h.env.ERR_INV_FULL)
    assert(h.lootFrame:GetAlpha() == 1, "error reveals window immediately")
    h.ui:flushTimers()
    assert(table.concat(h.lootCalls, ",") == "2,1,1", "no further retries after error")
end

-- 5. Delayed LOOT_OPENED after a BoP confirmation, error, or timeout handoff does not restart looting
do
    -- late handoff near the original REVEAL boundary: takenAt resets on handoff so a duplicate event at 1.51s is blocked
    local h = newHarness({ slots = { { type = ITEM } }, skipLootConfirm = false })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(#h.lootCalls == 1)
    h.ui.time = 101.45
    h.ui:emit("LOOT_BIND_CONFIRM", 1)
    assert(h.lootFrame:GetAlpha() == 1, "BoP confirm reveals window")
    h.ui.time = 101.51
    h.ui:emit("LOOT_OPENED", true)
    h.ui:flushTimers()
    assert(#h.lootCalls == 1 and h.lootFrame:GetAlpha() == 1, "late LOOT_OPENED after BoP handoff does not restart")

    -- timeout reveal also refreshes the handoff window
    local h2 = newHarness({ slots = { { type = ITEM } } })
    h2.lootFrame:Show()
    h2.ui:emit("LOOT_READY", true)
    h2.ui.time = 101.6
    h2.tweaks.loot.driver:RunScript("OnUpdate", 0)
    assert(h2.lootFrame:GetAlpha() == 1, "timeout reveal shows window")
    h2.ui.time = 101.7
    h2.ui:emit("LOOT_OPENED", true)
    h2.ui:flushTimers()
    assert(#h2.lootCalls == 1 and h2.lootFrame:GetAlpha() == 1, "LOOT_OPENED right after timeout reveal does not restart")

    local h3 = newHarness({ slots = { { type = ITEM } } })
    h3.lootFrame:Show()
    h3.ui:emit("LOOT_READY", true)
    h3.ui:emit("UI_ERROR_MESSAGE", 3, h3.env.ERR_ITEM_MAX_COUNT)
    h3.ui.time = 100.55
    h3.ui:emit("LOOT_OPENED", true)
    h3.ui:flushTimers()
    assert(#h3.lootCalls == 1 and h3.lootFrame:GetAlpha() == 1, "late LOOT_OPENED after error does not restart")
end

-- 6. Manual loot starting while an automatic grab is active cancels retries and restores visibility
do
    local h = newHarness({ slots = { { type = ITEM }, { type = ITEM } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(h.lootFrame:GetAlpha() == 0 and #h.lootCalls == 2)
    h.ui:emit("LOOT_OPENED", false)
    assert(h.lootFrame:GetAlpha() == 1, "manual loot immediately restores visibility")
    h.ui:flushTimers()
    assert(#h.lootCalls == 2, "manual loot cancels pending automatic retries")
end

-- 7. Delayed second automatic event at 0.55s with a newly locked slot does not strand loot invisible
do
    local h = newHarness({ slots = { { type = ITEM } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(h.lootFrame:GetAlpha() == 0)
    h.setSlots({ { type = ITEM, locked = true } })
    h.ui.time = 100.55
    h.ui:emit("LOOT_OPENED", true)
    assert(h.tweaks.loot.driver:IsShown(), "driver stays active while hidden")
    h.ui.time = 101.6
    h.tweaks.loot.driver:RunScript("OnUpdate", 0)
    assert(h.lootFrame:GetAlpha() == 1 and not h.tweaks.loot.hidden, "window reveals cleanly at REVEAL")
end

-- 8. Zero-slot LOOT_READY followed by populated LOOT_OPENED still loots normally
do
    local h = newHarness({ slots = {} })
    h.ui:emit("LOOT_READY", true)
    assert(#h.lootCalls == 0 and h.tweaks.loot.state == nil)
    h.setSlots({ { type = ITEM } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_OPENED", true)
    assert(table.concat(h.lootCalls, ",") == "1" and h.lootFrame:GetAlpha() == 0, "late slots still loot")
    h.ui:emit("LOOT_CLOSED")
    assert(h.lootFrame:GetAlpha() == 1)
end

-- 9. Keyboard vs Gamepad fade paths with and without ns.FadeBlizzard
do
    local h = newHarness({ slots = { { type = ITEM } }, gamepad = false, fadeBlizzard = true })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    assert(h.lootFrame:GetAlpha() == 0 and #h.fades == 0, "keyboard uses SetAlpha without animation overlap")
    h.ui:emit("LOOT_CLOSED")
    assert(h.lootFrame:GetAlpha() == 1)

    local h2 = newHarness({ slots = { { type = ITEM } }, gamepad = true, fadeBlizzard = true })
    h2.lootFrame:Show()
    h2.ui:emit("LOOT_READY", true)
    assert(h2.lootFrame:GetAlpha() == 1 and #h2.fades == 1 and h2.fades[1].alpha == 0, "gamepad uses FadeBlizzard only")
    h2.ui:emit("LOOT_CLOSED")
    assert(h2.lootFrame:GetAlpha() == 1 and h2.fades[#h2.fades].alpha == nil, "gamepad fade stops on LOOT_CLOSED")

    local h3 = newHarness({ slots = { { type = ITEM } }, gamepad = true, fadeBlizzard = false })
    h3.lootFrame:Show()
    h3.ui:emit("LOOT_READY", true)
    assert(h3.lootFrame:GetAlpha() == 1, "gamepad never writes SetAlpha even without FadeBlizzard")
end

-- 10. PLAYER_LEAVING_WORLD and turning fasterLoot off clean up active grabs cleanly
do
    local h = newHarness({ slots = { { type = ITEM } } })
    h.lootFrame:Show()
    h.ui:emit("LOOT_READY", true)
    h.ui:emit("PLAYER_LEAVING_WORLD")
    assert(h.lootFrame:GetAlpha() == 1 and h.tweaks.loot.state == nil, "zone change resets active grab immediately")
    h.ui:flushTimers()
    assert(#h.lootCalls == 1, "zone change cancels pending retries")

    local h2 = newHarness({ slots = { { type = ITEM } } })
    h2.lootFrame:Show()
    h2.ui:emit("LOOT_READY", true)
    h2.db.fasterLoot = false
    h2.tweaks:Refresh()
    assert(h2.lootFrame:GetAlpha() == 1, "turning fasterLoot off restores visibility immediately")
    h2.ui:flushTimers()
    assert(#h2.lootCalls == 1, "turning fasterLoot off cancels retries")
end

print("PASS: faster auto loot")
