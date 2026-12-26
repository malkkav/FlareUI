-- Equipment sets (Modules/EquipmentSets.lua): the worn set and its Data Bar texts, a set per talent group, the
-- offer to buy back, and the stop on the first right-click at a vendor.
local function Eq(got, want, what)
    if got ~= want then error(("%s: got %s, want %s"):format(what, tostring(got), tostring(want)), 2) end
end

local function World(tweaks)
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local w = { env = env, now = 100, timers = {}, sets = {}, order = {}, bags = {}, buyback = {}, used = {}, saved = {}, ignored = {},
        said = {}, refused = {}, char = {}, group = 1, dialogs = {}, bought = {} }
    function w.run(seconds)
        local stop = w.now + seconds
        while true do
            local first
            for i, t in ipairs(w.timers) do if t.at <= stop + 1e-9 and (not first or t.at < w.timers[first].at) then first = i end end
            if not first then break end
            local t = table.remove(w.timers, first)
            w.now = math.max(w.now, t.at)
            t.fn()
        end
        w.now = stop
    end
    function w.set(id, name, on, pieces, extra)
        if not w.sets[id] then w.order[#w.order + 1] = id end
        w.sets[id] = { name = name, on = on, pieces = pieces, items = extra or {} }
    end
    function w.drop(id)
        w.sets[id] = nil
        for i, v in ipairs(w.order) do if v == id then table.remove(w.order, i) end end
    end
    env.C_Timer = { After = function(delay, fn) w.timers[#w.timers + 1] = { at = w.now + delay, fn = fn } end }
    env.GetTime = function() return w.now end
    env.canaccessvalue = function(v) return v ~= "SECRET" end
    env.InCombatLockdown = function() return w.combat == true end
    env.UnitCastingInfo = function() return w.casting end
    env.UnitChannelInfo = function() return nil end
    env.ERR_NOT_IN_COMBAT, env.ERR_CLIENT_LOCKED_OUT = "combat", "locked"
    env.UIErrorsFrame = { AddMessage = function(_, text) w.refused[#w.refused + 1] = text end }
    env.NUM_BAG_SLOTS = 1
    env.HEADSLOT, env.CHESTSLOT = "Head", "Chest"
    env.MenuResponse = { CloseAll = 4 }
    env.GetInventoryItemID = function(_, slot) return slot == 1 and 11 or 99 end
    env.C_Item = { GetItemInfo = function(id) return "Item " .. id, "link" .. id end }
    env.C_SpecializationInfo = { GetActiveSpecGroup = function() return w.group end }
    env.C_EquipmentSet = {
        GetEquipmentSetIDs = function() return { unpack(w.order) } end,
        GetEquipmentSetInfo = function(id)
            local s = w.sets[id]
            if s then return s.name, 1000 + id, id, s.on == s.pieces, s.pieces, s.on end
        end,
        GetItemIDs = function(id) return w.sets[id].items end,
        GetIgnoredSlots = function(id) return w.sets[id].ignored or {} end,
        EquipmentSetContainsLockedItems = function() return w.locked == true end,
        UseEquipmentSet = function(id) w.used[#w.used + 1] = id return w.refuses ~= true end,
        ClearIgnoredSlotsForSave = function() w.ignored = {} end,
        IgnoreSlotForSave = function(slot) w.ignored[slot] = true end,
        SaveEquipmentSet = function(id) w.saved[#w.saved + 1] = { id = id, slot4 = w.ignored[4] } end,
        GetItemLocations = function() error("can close the game") end,
    }
    env.C_Container = {
        GetContainerNumSlots = function() return 4 end,
        GetContainerItemLink = function(bag, slot) local s = w.bags[bag .. ":" .. slot] return s and s.link end,
        GetContainerItemEquipmentSetInfo = function(bag, slot)
            local s = w.bags[bag .. ":" .. slot]
            return s ~= nil and s.sets ~= nil, s and s.sets or ""
        end,
        UseContainerItem = function() error("FlareUI must never sell or use an item itself") end,
    }
    env.GetNumBuybackItems = function() return #w.buyback end
    env.GetBuybackItemLink = function(i) return w.buyback[i] end
    env.BuybackItem = function(i) w.bought[#w.bought + 1] = i end
    local W = getmetatable(env.UIParent).__index
    W.SetPropagateMouseMotion = function(self, on) assert(not w.combat); self.motionThrough = on end
    W.SetPassThroughButtons = function(self, ...) assert(not w.combat); self.through = { ... } end
    W.IsMouseOver = function(self) return self.over ~= false end
    local callbacks = {}
    w.callbacks = callbacks
    env.EventRegistry = {
        RegisterCallback = function(_, event, fn, owner) callbacks[event] = function(...) fn(owner, ...) end end,
        UnregisterCallback = function(_, event) callbacks[event] = nil end,
    }
    env.MerchantFrame = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
    env.MerchantFrame:Hide()
    env.GameTooltip.AddDoubleLine = function(self, a, b) self:AddLine(a .. "=" .. b) end
    env.GameTooltip_Hide = function() end
    env.MenuUtil = { CreateContextMenu = function(_, build)
        w.menu = {}
        build(nil, {
            CreateRadio = function(_, text, on, pick, id) w.menu[#w.menu + 1] = { text = text, on = on(id), pick = function() return pick(id) end } end,
            CreateButton = function(_, text, pick) w.menu[#w.menu + 1] = { text = text, pick = pick } end,
        })
    end }
    w.tweaks = tweaks or {}
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }), Dialogs = {},
        Print = function(text) w.said[#w.said + 1] = text end,
        db = { profile = { tweaks = w.tweaks } }, CharDB = function() return w.char end,
        BagModuleOn = function() return w.bagsOff ~= true end,
        IsGamepadUI = function() return w.pad == true end, MenuTitle = function() end,
        ShowDialog = function(key, text, data) w.dialogs[#w.dialogs + 1] = { key = key, text = text, data = data } end,
        CancelDialog = function(key) w.cancelled = key end,
        DataBar = { Update = function(event) w.barEvent = event end },
    }
    w.ns = ns
    setfenv(assert(loadfile("Modules/EquipmentSets.lua")), env)("FlareUI", ns)
    w.E = ns.EquipmentSets
    function w.fire(event, ...) w.E.events:GetScript("OnEvent")(w.E.events, event, ...) end
    w.fire("PLAYER_LOGIN")
    return w
end

-- 1. the worn set
do
    local w = World()
    local E = w.E
    Eq(E.BarText(), "No Set", "no sets")
    E.BarTip()
    w.set(0, "Tank", 16, 16, { [1] = 11, [5] = 22, [3] = 1, [4] = 0 })
    w.set(1, "PvP", 3, 16)
    Eq(E.BarText(), "Tank", "worn whole")
    -- one piece changed: the same set, with the count
    w.sets[0].on = 15
    Eq(E.BarText(), "Tank 15/16", "a piece off")
    local missing = E.Missing(0)
    Eq(#missing, 1, "only the piece not worn")
    Eq(missing[1].slot .. missing[1].item, "Chestlink22", "which piece")
    w.sets[0].ignored = { [5] = true }
    Eq(#E.Missing(0), 0, "an ignored slot is not missing")
    -- two worn at once: the last one put on
    w.sets[0].on, w.sets[1].on = 16, 16
    w.fire("EQUIPMENT_SWAP_FINISHED", true, 1)
    Eq(E.BarText(), "PvP", "the last one put on")
    Eq(w.barEvent, "EQUIPMENT_SWAP_FINISHED", "the bar reads again")
    -- renamed, then deleted and its number reused
    w.sets[1].name = "Arena"
    w.fire("EQUIPMENT_SETS_CHANGED")
    Eq(E.BarText(), "Arena", "renamed")
    w.sets[0].on = 0
    w.drop(1)
    w.fire("EQUIPMENT_SETS_CHANGED")
    w.set(1, "Fishing", 0, 2)
    w.fire("EQUIPMENT_SETS_CHANGED")
    Eq(E.BarText(), "No Set", "a new set with an old number is another set")
    -- icon and tooltip
    local icon = { SetTexture = function(s, t) s.t = t end, SetDesaturated = function(s, g) s.g = g end }
    E.BarIcon(icon)
    Eq(icon.t, E.ICON, "an icon with no set")
    w.sets[0].on = 16
    E.BarIcon(icon)
    Eq(icon.t, 1000, "the set's icon")
    Eq(icon.g, false, "in colour")
    E.BarTip()
    w.pad = true
    E.BarTip()
    w.pad = nil
    -- the menus
    E.WearMenu()
    Eq(w.menu[1].on, true, "the worn set is ticked")
    Eq(w.menu[2].pick(), 4, "a pick closes the menu")
    Eq(w.used[1], 1, "picked")
    w.combat = true
    w.menu[2].pick()
    Eq(#w.used, 1, "nothing in a fight")
    Eq(w.refused[1], "combat", "says why")
    w.combat, w.casting = nil, "Fireball"
    w.menu[2].pick()
    Eq(w.refused[2], "locked", "nor while casting")
    w.casting = nil
    -- saving asks, and keeps the set's ignored slots
    w.sets[0].ignored = { [4] = true, [5] = false }
    E.SaveMenu()
    w.menu[1].pick()
    Eq(#w.saved, 0, "asked first")
    Eq(w.dialogs[1].text, "|cffffd100Tank|r", "for which set, its name in gold")
    w.ns.Dialogs.FLAREUI_SAVE_SET.OnAccept(w.dialogs[1].data)
    Eq(w.saved[1].id, 0, "saved")
    Eq(w.saved[1].slot4, true, "ignored slots stay ignored")
    Eq(next(w.ignored), nil, "and are cleared after")
    w.combat = true
    E.Save(0)
    Eq(#w.saved, 1, "not in a fight")
end

-- 2. a set for each talent group
do
    local w = World()
    local E = w.E
    w.set(0, "Tank", 0, 16)
    w.set(1, "Heal", 16, 16)
    Eq(#E.TalentChoices(), 4, "None, a divider, two sets")
    E.SetTalentSet(1, 1)
    E.SetTalentSet(2, 0)
    Eq(E.TalentSet(2), 0, "saved for this character")
    -- logging in: the group read wrong for a moment swaps nothing
    w.group = 2
    w.fire("PLAYER_TALENT_UPDATE")
    w.fire("PLAYER_ENTERING_WORLD")
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.group = 1
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.run(10)
    Eq(#w.used, 0, "never at login")
    -- a real change waits for the cast to end
    w.group, w.casting = 2, "Activating"
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.fire("PLAYER_TALENT_UPDATE")
    w.run(2)
    Eq(#w.used, 0, "not while casting")
    w.casting = nil
    w.run(1)
    Eq(#w.used, 1, "once, though two events came")
    Eq(w.used[1], 0, "the second group's set")
    w.sets[0].on = 14
    w.fire("EQUIPMENT_SWAP_FINISHED", true, 0)
    w.run(1)
    Eq(#w.said, 1, "a missing piece is said once")
    -- already worn: nothing to do
    w.group = 1
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.run(1)
    Eq(#w.used, 1, "already worn")
    -- never ready: gives up, and says so
    w.group, w.locked = 2, true
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.run(20)
    Eq(#w.used, 1, "locked all the time")
    Eq(#w.said, 2, "says it gave up")
    Eq(#w.timers, 0, "and stops trying")
    w.locked = nil
    -- the game refuses
    w.group = 1 w.fire("ACTIVE_TALENT_GROUP_CHANGED") w.run(1)
    w.group, w.refuses = 2, true
    w.fire("ACTIVE_TALENT_GROUP_CHANGED")
    w.run(1)
    Eq(#w.said, 3, "a refusal is said")
    -- None, and the module off
    E.SetTalentSet(1, "none")
    Eq(E.TalentSet(1), "none", "None")
    local before = #w.used
    w.sets[1].on = 0
    w.group = 1 w.fire("ACTIVE_TALENT_GROUP_CHANGED") w.run(1)
    w.tweaks.enabled = false
    w.group = 2 w.fire("ACTIVE_TALENT_GROUP_CHANGED") w.run(1)
    Eq(#w.used, before, "nothing for None or with Quality of Life off")
end

-- 3. names
do
    local w = World()
    w.set(0, "Tank", 0, 1)
    w.set(1, "Tank, big", 0, 1)
    Eq(w.E.FirstName("Tank, PvP"), "Tank", "the first of two")
    Eq(w.E.FirstName("Tank, big"), "Tank, big", "a comma in the name")
    Eq(w.E.FirstName("Other, Tank"), "Other", "an unknown name")
    Eq(w.E.FirstName(nil), nil, "no set")
    -- kept until a set changes, then worked out again
    w.set(2, "Tank, PvP", 0, 1)
    Eq(w.E.FirstName("Tank, PvP"), "Tank", "the kept answer")
    w.fire("EQUIPMENT_SETS_CHANGED")
    Eq(w.E.FirstName("Tank, PvP"), "Tank, PvP", "a new set: asked again")
    w.bags["0:1"] = { sets = "SECRET", link = "x" }
    Eq(w.E.SetNames(0, 1), nil, "a value the game hides is never read")
    Eq(w.E.Key("|Hitem:10:0:0:0:0:0:5:77:60|h"), w.E.Key("|Hitem:10::::::5:88:60|h"), "the same item")
    assert(w.E.Key("|Hitem:10:1::::::|h") ~= w.E.Key("|Hitem:10:2::::::|h"), "another enchant is another item")
end

-- 4. buy back
do
    local w = World({ setBuyBack = true })
    w.set(0, "Tank", 0, 16)
    local ring, sword = "|Hitem:10::::::|h[Ring]", "|Hitem:20::::::|h[Sword]"
    w.bags["0:1"], w.bags["0:2"] = { link = ring, sets = "Tank" }, { link = ring }
    w.bags["1:1"], w.bags["1:2"] = { link = sword, sets = "Tank" }, { link = "|Hitem:30::::::|h" }
    w.fire("MERCHANT_SHOW")
    -- the same ring outside the set, and any other item: no question
    w.bags["0:2"], w.buyback[1] = nil, ring
    w.fire("BAG_UPDATE_DELAYED") w.fire("MERCHANT_UPDATE") w.run(1)
    Eq(#w.dialogs, 0, "a copy that isn't in the set")
    w.run(5)
    -- the bags first, Buyback a moment later; then the other way round, two in a row
    w.bags["0:1"] = nil
    w.fire("BAG_UPDATE_DELAYED") w.run(0.5)
    Eq(#w.dialogs, 0, "not until it is in Buyback")
    w.buyback[2] = ring
    w.fire("MERCHANT_UPDATE") w.run(0.5)
    Eq(#w.dialogs, 1, "asked")
    w.buyback[3] = sword
    w.fire("MERCHANT_UPDATE") w.run(0.5)
    w.bags["1:1"] = nil
    w.fire("BAG_UPDATE_DELAYED") w.run(0.5)
    Eq(#w.dialogs, 1, "one question at a time")
    local d = w.ns.Dialogs.FLAREUI_BUY_BACK
    d.OnAccept(w.dialogs[1].data)
    Eq(w.bought[1], 2, "the newest of that item")
    Eq(#w.dialogs, 2, "then the next")
    d.OnCancel(w.dialogs[2].data)
    Eq(#w.bought, 1, "Keep Sold buys nothing")
    -- put on instead of sold
    w.bags["0:3"] = { link = "|Hitem:40::::::|h", sets = "Tank" }
    w.fire("BAG_UPDATE_DELAYED") w.run(1)
    w.bags["0:3"] = nil
    w.fire("BAG_UPDATE_DELAYED") w.run(5)
    Eq(#w.dialogs, 2, "equipped, not sold")
    w.fire("MERCHANT_CLOSED")
    Eq(w.cancelled, "FLAREUI_BUY_BACK", "the question goes with the vendor")
    d.OnAccept(w.dialogs[2].data)
    Eq(#w.bought, 1, "nothing bought with the vendor gone")
end

-- 5. the first right-click
do
    local w = World({ setSellGuard = true })
    local env, E = w.env, w.E
    w.set(0, "Tank", 0, 16)
    w.bags["0:1"], w.bags["0:2"] = { link = "a", sets = "Tank" }, { link = "b" }
    local function Slot(slot)
        local b = env.CreateFrame("Button", nil, env.UIParent)
        b.GetBagID, b.GetID = function() return 0 end, function() return slot end
        b.SetScript = function() error("no script on a bag button") end
        b.HookScript = b.SetScript
        return b
    end
    local set, plain = Slot(1), Slot(2)
    local point = w.callbacks["ContainerFrameItemButton.EnterButton"]
    point(set)
    Eq(E.guard, nil, "nothing away from a vendor")
    w.fire("MERCHANT_SHOW")
    Eq(E.guard and E.guard:IsShown(), true, "the vendor opened with the pointer already on it")
    point(plain)
    Eq(E.guard:IsShown(), false, "nothing over an item in no set")
    point(set)
    local guard = E.guard
    Eq(guard:IsShown(), true, "over the set item")
    Eq(guard:GetParent(), env.UIParent, "not a child of the button")
    Eq(guard.motionThrough, true, "the tooltip stays Blizzard's")
    Eq(table.concat(guard.through, ","), "LeftButton,MiddleButton,Button4,Button5", "only the right button is taken")
    -- the first click warns and steps aside; the second reaches the button
    guard:GetScript("OnMouseUp")(guard, "RightButton")
    Eq(guard:IsShown(), false, "stepped aside")
    Eq(#w.refused, 1, "warned")
    point(set)
    Eq(guard:IsShown(), false, "and stays aside")
    w.run(3.1)
    Eq(guard:IsShown(), true, "back once the time is up")
    guard.over = false
    guard:GetScript("OnUpdate")(guard)
    Eq(guard:IsShown(), false, "gone with the pointer")
    guard.over = nil
    point(set)
    point(plain)
    Eq(guard:IsShown(), false, "the next slot has no set item")
    -- a fight, a closed vendor, the Gamepad UI, the option off
    point(set)
    w.combat = true
    w.fire("PLAYER_REGEN_DISABLED")
    Eq(guard:IsShown(), false, "gone in a fight")
    point(set)
    Eq(guard:IsShown(), false, "and not back during it")
    w.combat = nil
    w.fire("PLAYER_REGEN_ENABLED")
    Eq(guard:IsShown(), true, "back as the fight ends")
    w.pad = true
    point(set)
    Eq(guard:IsShown(), false, "not with the Gamepad UI")
    w.pad = nil
    point(set)
    w.fire("MERCHANT_CLOSED")
    Eq(guard:IsShown(), false, "gone with the vendor")
    env.MerchantFrame:Show()
    w.tweaks.setSellGuard = false
    E:Refresh()
    Eq(w.callbacks["ContainerFrameItemButton.EnterButton"], nil, "off: nothing listens")
    w.tweaks.setSellGuard, w.tweaks.setBuyBack = true, true
    E:Refresh()
    Eq(E.atVendor, true, "turned on with a vendor open")
    w.tweaks.setBuyBack = false
    E:Refresh()
    Eq(E.shop, nil, "buy back off again")
    -- they go with Bags & Looting, not with Quality of Life
    w.tweaks.enabled, w.tweaks.setBuyBack = false, true
    E:Refresh()
    Eq(E.shop ~= nil and E.GuardOn(), true, "on with Quality of Life off")
    w.bagsOff = true
    E:Refresh()
    Eq(E.shop, nil, "no offer with Bags & Looting off")
    Eq(E.GuardOn(), false, "no stop either")
    Eq(w.callbacks["ContainerFrameItemButton.EnterButton"], nil, "and nothing listens")
end
print("PASS equipment-sets")
