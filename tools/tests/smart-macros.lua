-- Smart Macros (Modules/SmartMacros.lua): the best item from the real data, the macro's text, and when a
-- macro is made, written or left alone. Run from the repository root with LuaJIT.
local ITEMS = {   -- id = { use spell, required level, class }
    [4540] = { 433, 1 }, [8950] = { 1131, 45 }, [8076] = { 1131, 45 }, [4601] = { 1129, 35 }, [13935] = { 1249516, 45 },
    [19994] = { 24005, 0 }, [159] = { 430, 1 }, [8078] = { 1137, 45 }, [249876] = { 1249919, 45 }, [13724] = { 1226814, 45 },
    [118] = { 439, 1 }, [3928] = { 4042, 35 }, [13446] = { 17534, 45 }, [5512] = { 6262, 1 }, [9421] = { 11732, 48 },
    [11951] = { 15700, 45 }, [13444] = { 17531, 49 }, [13443] = { 17530, 41 }, [8008] = { 10058, 58 }, [5514] = { 5405, 23, 4 },
    [1251] = { 746, 0 }, [14529] = { 18608, 0 }, [14530] = { 18610, 0 }, [2478] = { 437, 1, 4 }, [6948] = { 8690, 0 }, [25] = { nil, 1, 2 },
}

local function World(option)
    local w = { bags = {}, macros = {}, events = {}, timers = {}, printed = {}, edits = 0, now = 1000, level = 60, class = "MAGE",
                firstAid = 300, reaction = 5, cooldown = {}, uncached = {}, char = {}, asked = {} }
    w.tweaks = { enabled = true, smartMacros = option }
    local frames = {}
    local env = setmetatable({
        canaccessvalue = function(v) return v ~= "secret" end,
        strtrim = function(s) return (s:gsub("^%s+", ""):gsub("%s+$", "")) end,
        Enum = { ItemClass = { Consumable = 0 } },
        NUM_TOTAL_EQUIPPED_BAG_SLOTS = 5,
        Constants = { MacroConsts = { MAX_ACCOUNT_MACROS = 120, MAX_CHARACTER_MACROS = 30 } },
        CreateFrame = function()
            local f = { on = {} }
            function f:RegisterEvent(e) self.on[e] = true end
            function f:UnregisterEvent(e) self.on[e] = nil end
            function f:UnregisterAllEvents() self.on = {} end
            function f:SetScript(_, fn) self.fn = fn end
            frames[#frames + 1] = f
            return f
        end,
        C_Timer = { After = function(s, fn) w.timers[#w.timers + 1] = { at = w.now + s, fn = fn } end },
        GetTime = function() return w.now end,
        InCombatLockdown = function() return w.combat or false end,
        UnitClass = function() return w.class, w.class end,
        UnitLevel = function() return w.level end,
        UnitHealthMax = function() return w.health or 4000 end,
        UnitPowerMax = function() return 5000 end,
        C_SkillInfo = { GetSkillLineInfoByID = function(id) assert(id == 2942) return w.firstAid and { rank = w.firstAid } end },
        C_Reputation = { GetFactionDataByID = function(id) assert(id == 529) return w.reaction and { reaction = w.reaction } end },
        C_Item = {
            IsItemDataCachedByID = function(id) return not w.uncached[id] end,
            RequestLoadItemDataByID = function(id) w.asked[#w.asked + 1] = id end,
            GetItemSpell = function(id) if ITEMS[id][1] then return "Spell", ITEMS[id][1] end end,
            GetItemInfoInstant = function(id) return id, "", "", "", 1, ITEMS[id][3] or 0, 0 end,
            GetItemInfo = function(id) return "Item", "link", 1, 1, ITEMS[id][2] end,
            GetItemCooldown = function(id) local c = w.cooldown[id] if c then return c[1], c[2], true end return 0, 0, true end,
        },
        C_Container = {
            GetContainerNumSlots = function(bag) return bag == 0 and 16 or 0 end,
            GetContainerItemInfo = function(_, slot) local i = w.bags[slot] return i and { itemID = i[1], stackCount = i[2] } end,
        },
        GetNumMacros = function() return 3, #w.macros end,
        GetMacroInfo = function(index) local m = w.macros[index - 120] if m then return m[1], 134400, m[2] end end,
        CreateMacro = function(name, icon, body, perCharacter)
            assert(not w.combat and perCharacter == true and icon and #name <= 16 and #body <= 255)
            w.macros[#w.macros + 1] = { name, body }
            return 120 + #w.macros
        end,
        PickupMacro = function(index) if not w.noPickup then w.cursor = w.macros[index - 120][1] end end,
        GetCursorInfo = function() if w.cursor then return "macro", w.cursor end end,
        EditMacro = function(index, name, icon, body)
            assert(not w.combat and icon == nil and #body <= 255)
            w.edits = w.edits + 1
            w.macros[index - 120][1] = name or w.macros[index - 120][1]
            w.macros[index - 120][2] = body .. "\n"   -- (the game may hand back a line end)
        end,
    }, { __index = _G })
    env._G = env
    w.env = env
    local ns = {
        L = setmetatable({}, { __index = function(_, k) return k end }),
        db = { profile = { tweaks = w.tweaks } },
        CharDB = function() return w.char end,
        Print = function(text) w.printed[#w.printed + 1] = text end,
        Conditions = { Set = function(v) local s = {} for t in v:gmatch("[^,]+") do s[t] = true end return s end },
    }
    for _, file in ipairs({ "Modules/SmartMacrosData.lua", "Modules/SmartMacros.lua" }) do
        setfenv(assert(loadfile(file)), env)("FlareUI", ns)
    end
    w.SM = ns.SmartMacros
    function w.Fire(event, ...)
        for _, f in ipairs(frames) do if f.on[event] then f.fn(f, event, ...) end end
    end
    function w.Wait(seconds)
        local stop = w.now + seconds
        while true do
            local pick
            for i, t in ipairs(w.timers) do if t.at <= stop and (not pick or t.at < w.timers[pick].at) then pick = i end end
            if not pick then break end
            local t = table.remove(w.timers, pick)
            w.now = math.max(w.now, t.at)
            t.fn()
        end
        w.now = stop
    end
    function w.Bags(...) w.bags = { ... } w.Fire("BAG_UPDATE_DELAYED") w.Wait(1) end
    function w.Body(name) for _, m in ipairs(w.macros) do if m[1] == name then return (m[2]:gsub("%s+$", "")) end end end
    function w.Tick(value) w.tweaks.smartMacros = value w.SM.Apply(true) w.Wait(1) end
    function w.Registered() local n = 0 for _ in pairs(w.SM.events.on) do n = n + 1 end return n end
    w.Fire("PLAYER_LOGIN")
    return w
end
local function Is(a, b, what) if a ~= b then error((what or "") .. "\n got: " .. tostring(a) .. "\nwant: " .. tostring(b), 2) end end

-- off, and the option missing: no event, no timer, no macro
for _, option in ipairs({ "none", false }) do
    local w = World(option or nil)
    w.Wait(20)
    Is(w.Registered(), 0) Is(#w.timers, 0) Is(#w.macros, 0) Is(next(w.char), nil)
end
do   -- Quality of Life off
    local w = World("none")
    w.tweaks.enabled = false
    w.Tick("health")
    Is(#w.macros, 0) Is(w.Registered(), 0)
end

-- food: the strongest you can use, conjured on a tie, buff food only with nothing else
do
    local w = World("none")
    w.Tick("health")
    Is(w.Body("Best Health"), "#showtooltip item:118", "nothing carried: a picture, no use")
    Is(#w.printed, 1) Is(w.printed[1], 'Macro "Best Health" created and on your cursor. Drop it on a bar.')
    Is(w.cursor, "Best Health")
    w.Bags({ 13935, 5 })
    Is(w.Body("Best Health"), "#showtooltip item:13935\n/use item:13935", "only buff food")
    w.Bags({ 13935, 5 }, { 4540, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:4540\n/use item:4540", "weak plain food before buff food")
    w.Bags({ 4540, 5 }, { 8950, 5 }, { 8076, 2 }, { 13935, 5 }, { 6948, 1 }, { 25, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:8076\n/use item:8076", "conjured on a tie")
    w.Bags({ 4540, 5 }, { 19994, 5 })
    Is(w.Body("Best Health"), "#showtooltip item:19994\n/use item:19994", "a share of your health")
    w.health = "secret"
    w.Bags({ 4540, 5 }, { 19994, 5 })
    Is(w.Body("Best Health"), "#showtooltip item:4540\n/use item:4540", "health not readable")
    w.level = 44
    w.Bags({ 8076, 5 }, { 4601, 5 })
    Is(w.Body("Best Health"), "#showtooltip item:4601\n/use item:4601", "too high for you")
    w.Fire("PLAYER_LEVEL_UP", 45) w.Wait(1)   -- (UnitLevel still says 44)
    Is(w.Body("Best Health"), "#showtooltip item:8076\n/use item:8076", "a level up")
    local edits = w.edits
    w.Bags({ 8076, 4 }, { 4601, 5 })
    Is(w.edits, edits, "the same text isn't written again")
    Is(#w.printed, 1, "one line in the chat, at the tick")
end

-- water, and a food that is both needs its reputation
do
    local w = World("none")
    w.Tick("mana")
    w.Bags({ 159, 5 }, { 249876, 5 }, { 8078, 5 }, { 13724, 5 })
    Is(w.Body("Best Mana"), "#showtooltip item:13724\n/use item:13724")
    w.reaction = 4
    w.Bags({ 159, 5 }, { 249876, 5 }, { 8078, 5 }, { 13724, 5 })
    Is(w.Body("Best Mana"), "#showtooltip item:8078\n/use item:8078")
    w.class = "WARRIOR"
    w.macros, w.char.smartMacros = {}, nil
    w.Tick("mana")
    Is(#w.macros, 0, "no mana, no macro")
end

-- health: the healthstone, then potions best first
do
    local w = World("none")
    w.Tick("health")
    w.Bags({ 118, 20 }, { 13446, 2 }, { 9421, 1 }, { 11951, 5 })
    Is(w.Body("Best Health"), "#showtooltip\n/castsequence reset=combat item:9421, item:13446, item:13446, item:118, item:118, item:118")
    assert(#w.Body("Best Health") <= 255)
    -- its cooldown runs: left out, back when it is over
    w.cooldown[9421] = { w.now, 120 }
    w.Bags({ 13446, 8 }, { 9421, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:13446\n/use item:13446")
    w.Wait(100)
    Is(w.Body("Best Health"), "#showtooltip item:13446\n/use item:13446")
    w.Wait(30)
    assert(w.Body("Best Health"):find("combat item:9421, item:13446", 1, true))
    w.cooldown[9421] = { "secret", "secret" }
    w.Bags({ 13446, 8 }, { 9421, 1 })
    assert(w.Body("Best Health"):find("combat item:9421", 1, true), "a cooldown that can't be read counts as ready")
    w.Bags({ 9421, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:9421\n/use item:9421", "a stone alone")
    w.Bags()
    Is(w.Body("Best Health"), "#showtooltip item:118")
end

-- mana: the gem (a trinket to the game, but conjured); a real trinket with a potion's spell is no potion
do
    local w = World("none")
    w.Tick("mana")
    w.Bags({ 13443, 1 }, { 13444, 1 }, { 5514, 1 }, { 2478, 1 })
    Is(w.Body("Best Mana"), "#showtooltip\n/castsequence reset=combat item:5514, item:13444, item:13443")
end

-- Best Health and Best Mana eat and drink outside a fight
do
    local w = World("none")
    w.Tick("health,mana")
    w.Bags({ 8950, 5 }, { 8078, 5 })
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950", "food alone")
    Is(w.Body("Best Mana"), "#showtooltip item:8078\n/use item:8078", "water alone")
    w.Bags({ 8950, 5 }, { 13446, 8 }, { 8078, 5 }, { 13444, 1 })
    Is(w.Body("Best Health"), "#showtooltip\n/use [nocombat] item:8950\n/use [combat] item:13446")
    Is(w.Body("Best Mana"), "#showtooltip\n/use [nocombat] item:8078\n/use [combat] item:13444")
    w.Bags({ 8950, 5 }, { 13446, 1 }, { 9421, 1 })
    Is(w.Body("Best Health"), "#showtooltip\n/use [nocombat] item:8950\n/castsequence [combat] reset=combat item:9421, item:13446")
    -- both forms are still FlareUI's: written again as the bags change, back to potions alone too
    w.Bags({ 13446, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:13446\n/use item:13446")
    local SM = w.SM
    for _, kind in ipairs(SM.KINDS) do
        local body = SM.Body(kind, { [8950] = 5, [13724] = 5, [13446] = 9, [118] = 9, [9421] = 1, [13444] = 9, [13443] = 9, [5514] = 1, [14530] = 9 })
        assert(#body <= 255 and SM.IsOurs(kind, body) and not SM.IsOurs(kind, body .. "\n/sit"))
        if not kind.eat then assert(not SM.IsOurs(kind, "#showtooltip\n/use [nocombat] item:1\n/use [combat] item:2")) end
    end
end

-- bandages: the First Aid skill; a friendly target, else yourself
do
    local w = World("none")
    w.Tick("bandage")
    w.Bags({ 1251, 5 }, { 14529, 1 }, { 14530, 1 })
    Is(w.Body("Best Bandage"), "#showtooltip\n/castsequence [@target,help,nodead][@player] reset=combat item:14530, item:14529, item:1251, item:1251, item:1251, item:1251")
    assert(#w.Body("Best Bandage") <= 255)
    w.firstAid = 210
    w.Fire("SKILL_LINES_CHANGED") w.Wait(1)
    assert(w.Body("Best Bandage"):find("combat item:14529", 1, true))
    w.Bags({ 14529, 1 })
    Is(w.Body("Best Bandage"), "#showtooltip item:14529\n/use [@target,help,nodead][@player] item:14529")
    w.firstAid = nil
    w.Fire("SKILL_LINES_CHANGED") w.Wait(1)
    Is(w.Body("Best Bandage"), "#showtooltip item:1251")
end

-- combat: nothing changes; a change still waiting goes in as the fight starts, the rest after it
do
    local w = World("none")
    w.Tick("health")
    w.bags = { { 4540, 1 } }
    w.Fire("BAG_UPDATE_DELAYED")
    w.Fire("PLAYER_REGEN_DISABLED")
    Is(w.Body("Best Health"), "#showtooltip item:4540\n/use item:4540", "written before the fight")
    w.combat = true
    w.Bags({ 8950, 1 })
    w.Tick("health,mana")
    Is(#w.macros, 1)
    w.combat = false
    w.Fire("PLAYER_REGEN_ENABLED") w.Wait(1)
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
    assert(w.Body("Best Mana"))
    Is(#w.printed, 2)
    w.Fire("PLAYER_REGEN_DISABLED")   -- (nothing waiting)
end

-- the player's own: an edited macro, or their own of that name, is never written
do
    local w = World("none")
    w.macros[1] = { "Best Health", "/say lunch" }
    w.Tick("health")
    w.Bags({ 8950, 1 })
    Is(w.Body("Best Health"), "/say lunch") Is(#w.macros, 1) Is(w.edits, 0)
    local SM = w.SM
    for _, kind in ipairs(SM.KINDS) do
        assert(SM.IsOurs(kind, SM.Body(kind, {})))
        assert(not SM.IsOurs(kind, SM.Body(kind, {}) .. "\n/sit"))
        assert(not SM.IsOurs(kind, "secret") and not SM.IsOurs(kind, nil) and not SM.IsOurs(kind, ""))
    end
end

-- something on the cursor, or the game not ready to pick the macro up: the /macro way is told instead
do
    local w = World("none")
    w.cursor = "a sword"
    w.Tick("health")
    Is(w.cursor, "a sword") assert(w.printed[1]:find("^New macro: Best Health"))
    w.cursor, w.noPickup = nil, true
    w.Tick("health,mana")
    Is(w.cursor, nil) assert(w.printed[2]:find("^New macro: Best Mana"))
end

-- deleted by the player: not made again until ticked again. Unticked: it stays, no longer written
do
    local w = World("none")
    w.Tick("health")
    w.macros = {}
    w.Bags({ 8950, 1 })
    Is(#w.macros, 0)
    w.Tick("none")
    Is(w.Registered(), 0)
    w.Tick("health")
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
    w.Tick("none")
    w.Bags({ 4540, 1 })
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
end

-- full: said once, made when a slot is free
do
    local w = World("none")
    for i = 1, 30 do w.macros[i] = { "Mine" .. i, "/dance" } end
    w.Tick("health")
    w.Bags() w.Bags()
    Is(#w.macros, 30) Is(#w.printed, 1)
    w.macros[30] = nil
    w.Bags()
    Is(#w.macros, 30) assert(w.Body("Best Health"))
end

-- login: quiet, and not before the game has sent the macros
do
    local w = World("health")
    w.Wait(2)
    Is(#w.macros, 0)
    w.macros[1] = { "Best Health", "#showtooltip item:4540" }
    w.bags = { { 8950, 1 } }
    w.Fire("UPDATE_MACROS")
    w.Wait(5)
    Is(#w.macros, 1) Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
    w = World("health")   -- a new character, the event missed
    w.Wait(9) Is(#w.macros, 0)
    w.Wait(3) Is(#w.macros, 1) Is(#w.printed, 0) Is(w.cursor, nil)
    Is(w.SM.events.on.UPDATE_MACROS, nil)
end

-- an item the game still loads: asked for once, read when it comes
do
    local w = World("none")
    w.uncached[8950], w.uncached[4601] = true, true
    w.Tick("health")
    w.Bags({ 8950, 1 }, { 4601, 1 })
    w.Bags({ 8950, 1 }, { 4601, 1 })
    Is(#w.asked, 2)
    w.Fire("ITEM_DATA_LOAD_RESULT", 77, true)   -- (someone else's)
    w.uncached[8950] = nil
    w.Fire("ITEM_DATA_LOAD_RESULT", 8950, true) w.Wait(1)
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
    w.Fire("ITEM_DATA_LOAD_RESULT", 4601, false)
    Is(w.SM.items[4601], false)
end

-- the macro window open: written once it closes
do
    local w = World("none")
    local shown, onHide, hooks = true, nil, 0
    w.env.MacroFrame = { IsShown = function() return shown end, HookScript = function(_, _, fn) onHide, hooks = fn, hooks + 1 end }
    w.Tick("health")
    w.Bags({ 8950, 1 })
    Is(#w.macros, 0) Is(hooks, 1)
    shown = false
    onHide() w.Wait(1)
    Is(w.Body("Best Health"), "#showtooltip item:8950\n/use item:8950")
end

-- two cooldowns run: looked at when the shorter one is over, not only after the longer
do
    local w = World("none")
    local looks = 0
    w.SM.Queue = function() looks = looks + 1 end
    w.SM.QueueIn(100) w.SM.QueueIn(10) w.SM.QueueIn(50)
    w.Wait(11) Is(looks, 1)
    w.SM.QueueIn(89) w.SM.QueueIn(89)   -- (that look asks again for the one still running)
    w.Wait(100) Is(looks, 2)
end
-- 7.4.2's Food and Water: the option becomes Health and Mana, and so do the macros, in their place
do
    local function Old(option, made, ...)
        local w = World("none")
        w.macros, w.char.smartMacros, w.tweaks.smartMacros = { ... }, { made = made }, option
        w.bags = { { 8950, 5 }, { 13446, 1 }, { 8078, 5 } }
        w.Fire("PLAYER_LOGIN") w.Fire("UPDATE_MACROS") w.Wait(5)
        return w
    end
    local FOOD, WATER = "#showtooltip item:4540\n/use item:4540", "#showtooltip item:159\n/use item:159"
    local HEALTH = "#showtooltip\n/use [nocombat] item:8950\n/use [combat] item:13446"
    local w = Old("food,water,bandage", { food = true, water = true, bandage = true }, { "Best Food", FOOD }, { "Best Water", WATER })
    Is(w.tweaks.smartMacros, "health,mana,bandage")
    Is(w.macros[1][1], "Best Health") Is(w.Body("Best Health"), HEALTH)
    Is(w.macros[2][1], "Best Mana") Is(w.Body("Best Mana"), "#showtooltip item:8078\n/use item:8078")
    Is(#w.macros, 2) Is(#w.printed, 0) Is(w.char.smartMacros.made.food, nil)
    -- both were there: Best Health goes on, the old one is left as it is
    w = Old("food,health", { food = true, health = true }, { "Best Food", FOOD }, { "Best Health", "#showtooltip item:118" })
    Is(w.tweaks.smartMacros, "health") Is(w.Body("Best Food"), FOOD) Is(w.Body("Best Health"), HEALTH) Is(#w.macros, 2)
    -- edited: left alone, and no second macro beside it. Deleted: stays gone
    w = Old("food", { food = true }, { "Best Food", FOOD .. "\n/sit" })
    Is(w.Body("Best Food"), FOOD .. "\n/sit") Is(#w.macros, 1) Is(w.edits, 0)
    w = Old("food", { food = true })
    Is(#w.macros, 0)
    w.Tick("none") w.Tick("health")
    Is(w.Body("Best Health"), HEALTH, "ticked again: made")
    -- never one of ours: a macro the player named Best Food themselves
    w = Old("health", { health = true }, { "Best Food", FOOD }, { "Best Health", HEALTH })
    Is(w.Body("Best Food"), FOOD)
    -- a second character of the profile, whose option another one has converted already
    w = Old("health", { food = true }, { "Best Food", FOOD })
    Is(w.Body("Best Health"), HEALTH) Is(#w.macros, 1)
    -- nothing old: the option isn't touched
    for _, option in ipairs({ "none", "health,bandage" }) do Is(Old(option, {}).tweaks.smartMacros, option) end
end
print("PASS: smart macros")
