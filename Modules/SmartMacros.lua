local _, ns = ...
local L = ns.L

--------------------------------------------------
-- SMART MACROS (Quality of Life > Convenience, tweaks.smartMacros, "none")
-- Character macros for health, mana and bandages that name the best item in the bags. What an
-- item restores comes from its use spell (SmartMacrosData.lua), so it works in every language and for new
-- items with a known spell. A macro can't change in a fight: it is written before one, with what comes next
-- when the first item is gone.
-- A macro is FlareUI's by its name and its form (SM.IsOurs): one the player edited is left alone.
--------------------------------------------------
local SM = { items = {}, waiting = {}, level = 0 }
ns.SmartMacros = SM

local DATA = ns.SmartMacrosData
local FIRST_AID = 2942
local SEQUENCE = 6            -- items in a sequence: a potion each two minutes, so a long fight
local BODY_LIMIT = 255
local ICON = "INV_MISC_QUESTIONMARK"   -- the game then shows the #showtooltip item's own
local FRIEND_OR_ME = "[@target,help,nodead][@player] "

-- name: never translated, it is how the macro is found again. show: the item pictured with none carried.
-- eat: outside a fight the macro eats or drinks for the same stat, with any carried.
-- was: the macro of 7.4.2 that only ate or drank; Convert and TakeOver turn it into this one.
SM.KINDS = {
    { key = "health", name = "Best Health", use = "potion", first = "stone", stat = "h", show = 118, eat = true,
      was = { key = "food", name = "Best Food" } },
    { key = "mana", name = "Best Mana", use = "potion", first = "stone", stat = "m", show = 2455, mana = true, eat = true,
      was = { key = "water", name = "Best Water" } },
    { key = "bandage", name = "Best Bandage", use = "bandage", stat = "h", show = 1251, cond = FRIEND_OR_ME },
}
local NO_MANA = { WARRIOR = true, ROGUE = true }

-- a number the addon may read, or nil
local function Number(value)
    if canaccessvalue(value) and type(value) == "number" then return value end
end

-- the option as 7.4.2 saved it: Food is Health now, Water is Mana
function SM.Convert()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    local value = tweaks and tweaks.smartMacros
    if type(value) ~= "string" then return end
    local on, list, old = ns.Conditions.Set(value), {}, false
    for _, kind in ipairs(SM.KINDS) do
        local was = kind.was and on[kind.was.key]
        old = old or was
        if on[kind.key] or was then list[#list + 1] = kind.key end
    end
    if old then tweaks.smartMacros = table.concat(list, ",") end
end

-- the kinds ticked, those the class has a use for; nil with none
function SM.Wanted()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    if not tweaks or tweaks.enabled == false then return nil end
    local on, list = ns.Conditions.Set(tweaks.smartMacros or "none"), nil
    local _, class = UnitClass("player")
    for _, kind in ipairs(SM.KINDS) do
        if on[kind.key] and not (kind.mana and NO_MANA[class]) then
            list = list or {}
            list[#list + 1] = kind
        end
    end
    return list
end

-- WHAT THE BAGS HOLD -----------------------------
-- an item's data, read once: false for one that isn't food, a potion..., nil while the game still loads it
function SM.Item(id)
    local known = SM.items[id]
    if known ~= nil then return known end
    if not C_Item.IsItemDataCachedByID(id) then
        if not SM.waiting[id] then
            SM.waiting[id] = true
            C_Item.RequestLoadItemDataByID(id)
        end
        return nil
    end
    SM.waiting[id] = nil
    local _, spell = C_Item.GetItemSpell(id)
    local data = spell and DATA.SPELLS[spell]
    -- (some trinkets share a potion's spell)
    if data and not DATA.CONJURED[id] and select(6, C_Item.GetItemInfoInstant(id)) ~= Enum.ItemClass.Consumable then data = nil end
    SM.items[id] = data and { id = id, data = data, level = select(5, C_Item.GetItemInfo(id)) or 0,
        conjured = DATA.CONJURED[id] or false } or false
    return SM.items[id]
end

local function CanUse(item)
    if item.level > math.max(SM.level, Number(UnitLevel("player")) or 0) then return false end
    if item.data.rank then
        local skill = C_SkillInfo.GetSkillLineInfoByID(FIRST_AID)
        local rank = canaccessvalue(skill) and skill and Number(skill.rank)
        if not rank or rank < item.data.rank then return false end
    end
    local need = DATA.REPUTATION[item.id]
    if need then
        local faction = C_Reputation.GetFactionDataByID(need[1])
        local reaction = canaccessvalue(faction) and faction and Number(faction.reaction)
        if not reaction or reaction < need[2] then return false end
    end
    return true
end

-- item ID -> how many, over all the bags
function SM.Count()
    local counts = {}
    for bag = 0, NUM_TOTAL_EQUIPPED_BAG_SLOTS or 5 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID then counts[info.itemID] = (counts[info.itemID] or 0) + (info.stackCount or 1) end
        end
    end
    return counts
end

-- the carried items of one use that restore the stat, best first
function SM.Best(counts, use, stat)
    local full = stat == "h" and Number(UnitHealthMax("player")) or stat == "m" and Number(UnitPowerMax("player", 0)) or 0
    local list = {}
    for id, count in pairs(counts) do
        local item = SM.Item(id)
        if item and item.data.use == use then
            local amount = (item.data[stat] or 0) + (item.data[stat .. "p"] or 0) * full / 100
            if amount > 0 and CanUse(item) then
                list[#list + 1] = { id = id, count = count, amount = amount, conjured = item.conjured, buff = item.data.buff or false }
            end
        end
    end
    table.sort(list, function(a, b)
        if a.buff ~= b.buff then return b.buff end                -- buff food only with nothing else left
        -- a healthstone or mana gem before the herbs that share its cooldown
        if use == "stone" and a.conjured ~= b.conjured then return a.conjured end
        if a.amount ~= b.amount then return a.amount > b.amount end
        if a.conjured ~= b.conjured then return a.conjured end    -- saves the bought ones
        return a.id < b.id
    end)
    return list
end

-- seconds until the item is ready (0 now, or when the game doesn't say)
local function Cooldown(id)
    local start, duration = C_Item.GetItemCooldown(id)
    start, duration = Number(start), Number(duration)
    if not (start and duration) or start <= 0 or duration <= 2 then return 0 end
    return math.max(0, start + duration - GetTime())
end

-- THE MACRO'S TEXT -------------------------------
-- Potions and bandages: a sequence, each press after a use taking the next, so one press never uses two and
-- the next best is there when the first runs out. Healthstone or gem first; while its own cooldown runs it is
-- left out (a sequence waits on an item that isn't ready), and the macro is written again when it is over.
function SM.Body(kind, counts)
    local list = SM.Best(counts, kind.use, kind.stat)
    local ids = {}
    if kind.first then
        local stones = SM.Best(counts, kind.first, kind.stat)
        if #list == 0 then
            list = stones
        elseif stones[1] then
            local wait = Cooldown(stones[1].id)
            if wait == 0 then ids[1] = stones[1].id else SM.QueueIn(wait + 0.5) end
        end
    end
    local meal = kind.eat and SM.Best(counts, "eat", kind.stat)[1]
    if #list == 0 and #ids == 0 then
        if meal then return ("#showtooltip item:%d\n/use item:%d"):format(meal.id, meal.id) end
        return "#showtooltip item:" .. kind.show
    end
    for _, item in ipairs(list) do
        for _ = 1, item.count do
            if #ids < SEQUENCE then ids[#ids + 1] = item.id end
        end
    end
    local cond, same = kind.cond or "", true
    for _, id in ipairs(ids) do same = same and id == ids[1] end
    local top = "#showtooltip"
    if meal then
        top, cond = top .. "\n/use [nocombat] item:" .. meal.id, "[combat] "
        if same then return top .. "\n/use [combat] item:" .. ids[1] end
    end
    if same then return ("#showtooltip item:%d\n/use %sitem:%d"):format(ids[1], cond, ids[1]) end
    local body
    repeat
        body = top .. "\n/castsequence " .. cond .. "reset=combat item:" .. table.concat(ids, ", item:")
        ids[#ids] = nil
    until #body <= BODY_LIMIT
    return body
end

-- whether a macro's text is one SM.Body writes, whatever the items
function SM.IsOurs(kind, body)
    if not canaccessvalue(body) or type(body) ~= "string" then return false end
    local form = strtrim(body):gsub("\r", ""):gsub("item:%d+", "item:#"):gsub(", item:#", "")
    local cond = kind.cond or ""
    if kind.eat then
        local top = "#showtooltip\n/use [nocombat] item:#\n"
        if form == top .. "/use [combat] item:#" or form == top .. "/castsequence [combat] reset=combat item:#" then return true end
    end
    return form == "#showtooltip item:#" or form == "#showtooltip item:#\n/use " .. cond .. "item:#"
        or form == "#showtooltip\n/castsequence " .. cond .. "reset=combat item:#"
end

-- THE MACROS -------------------------------------
-- this character's macro of that name: its index and text
local function Find(name)
    local base = Constants.MacroConsts.MAX_ACCOUNT_MACROS
    local _, count = GetNumMacros()
    for index = base + 1, base + (count or 0) do
        local other, _, body = GetMacroInfo(index)
        if canaccessvalue(other) and other == name then return index, body end
    end
end

-- per character: made[key] once its macro was there, so one the player deleted isn't made again;
-- full once the player was told there is no free slot
local function Store()
    local char = ns.CharDB()
    char.smartMacros = char.smartMacros or { made = {} }
    return char.smartMacros
end

local function Create(kind, body, store)
    local _, count = GetNumMacros()
    if (count or 0) >= Constants.MacroConsts.MAX_CHARACTER_MACROS then
        if not store.full then
            store.full = true
            ns.Print(L["Your macro list is full. Delete one and try again."], true)
        end
        return
    end
    local index = CreateMacro(kind.name, ICON, body, true)
    if not index then return end
    store.made[kind.key], store.full = true, nil
    if not SM.announce then return end   -- (a new character's login stays quiet)
    -- just ticked: on the cursor, ready for a bar, unless something is there already
    local free = not GetCursorInfo()
    if free then PickupMacro(index) end
    if free and GetCursorInfo() then
        ns.Print((L["Macro \"{name}\" created and on your cursor. Drop it on a bar."]:gsub("{name}", kind.name)))
    else
        ns.Print(L["New macro: %s. Type /macro, open your character's tab and drag it to an action bar."]:format(kind.name))
    end
end

-- Best Food becomes Best Health where it is, on the bar too, and Best Water Best Mana. One the player edited
-- stays as it is, as does one beside a macro of the new name. One they deleted isn't made again as the new one.
function SM.TakeOver(kind, counts, store)
    local was = kind.was
    if not (was and store.made[was.key]) then return end
    local index, body = Find(was.name)
    if index and SM.IsOurs({}, body) and not Find(kind.name) then
        EditMacro(index, kind.name, nil, SM.Body(kind, counts))
    end
    store.made[was.key], store.made[kind.key] = nil, true
end

function SM.Update()
    SM.pending = nil
    local wanted = SM.Wanted()
    if not wanted then return end
    if InCombatLockdown() then SM.pending = true return end
    -- the macro window writes back the text it shows as it closes: after that
    if MacroFrame and MacroFrame:IsShown() then
        if not SM.hooked then
            SM.hooked = true
            MacroFrame:HookScript("OnHide", function() SM.Queue() end)
        end
        return
    end
    local counts, store = SM.Count(), Store()
    for _, kind in ipairs(wanted) do
        if SM.macrosReady then SM.TakeOver(kind, counts, store) end
        local index, old = Find(kind.name)
        if index then
            store.made[kind.key] = true
            if SM.IsOurs(kind, old) then
                local body = SM.Body(kind, counts)
                if strtrim(old) ~= body then EditMacro(index, nil, nil, body) end
            end
        elseif SM.macrosReady and not store.made[kind.key] then
            Create(kind, SM.Body(kind, counts), store)
        end
    end
    if SM.macrosReady then SM.announce = nil end
end

-- many events, one look half a second later
function SM.Queue()
    if SM.pending then return end
    SM.pending = true
    C_Timer.After(0.5, function() if SM.pending then SM.Update() end end)
end

-- once more when a healthstone or mana gem is ready again; the soonest counts, and that look asks for the other
function SM.QueueIn(seconds)
    local at = GetTime() + seconds
    if SM.dueAt and SM.dueAt <= at + 0.1 then return end
    SM.dueAt = at
    C_Timer.After(seconds, function()
        if SM.dueAt ~= at then return end   -- (a sooner one took over)
        SM.dueAt = nil
        SM.Queue()
    end)
end

-- the game sends the character's macros a little after login: none is made before, or it would be a second one
function SM.MacrosReady()
    if SM.macrosReady then return end
    SM.macrosReady = true
    SM.events:UnregisterEvent("UPDATE_MACROS")
    SM.Queue()
end

SM.events = CreateFrame("Frame")
SM.events:SetScript("OnEvent", function(_, event, arg1, arg2)
    if event == "ITEM_DATA_LOAD_RESULT" then
        if not SM.waiting[arg1] then return end
        SM.waiting[arg1] = nil
        if arg2 == false then SM.items[arg1] = false return end
    elseif event == "PLAYER_LEVEL_UP" then
        SM.level = Number(arg1) or 0   -- (UnitLevel can still give the old one)
    elseif event == "UPDATE_MACROS" then
        C_Timer.After(3, SM.MacrosReady)   -- (it can come more than once while they load)
        return
    elseif event == "PLAYER_REGEN_DISABLED" then
        -- the last moment a macro can change
        if SM.pending then SM.Update() end
        return
    elseif event == "PLAYER_REGEN_ENABLED" then
        SM.pending = nil
    end
    SM.Queue()
end)

-- the option's value now; ticked: changed in the settings, not read at login
function SM.Apply(ticked)
    SM.Convert()
    local wanted = SM.Wanted()
    -- an unticked macro stays as it is; ticked again, one the player deleted is made again
    local char = ns.CharDB()
    if char.smartMacros then
        local on = {}
        for _, kind in ipairs(wanted or {}) do
            on[kind.key] = true
            if kind.was then on[kind.was.key] = true end   -- (until TakeOver has seen it)
        end
        for key in pairs(char.smartMacros.made) do if not on[key] then char.smartMacros.made[key] = nil end end
        if ticked then char.smartMacros.full = nil end
    end
    SM.events:UnregisterAllEvents()
    if not wanted then SM.pending, SM.announce = nil, nil return end
    for _, event in ipairs({ "BAG_UPDATE_DELAYED", "PLAYER_LEVEL_UP", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED",
        "SKILL_LINES_CHANGED", "ITEM_DATA_LOAD_RESULT" }) do
        SM.events:RegisterEvent(event)
    end
    if ticked then SM.announce, SM.macrosReady = true, true end
    if not SM.macrosReady then
        SM.events:RegisterEvent("UPDATE_MACROS")
        C_Timer.After(10, SM.MacrosReady)   -- in case it came before
    end
    SM.Queue()
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function() SM.Apply() end)
