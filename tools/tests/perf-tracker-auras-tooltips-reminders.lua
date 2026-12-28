-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Buff Reminders' garbage in a fight and in group checks, through the whole module:
-- * the fight's row (a 1 s ticker) reuses its entries, each cleared before reuse, and skips Enabled()
--   for entries that can't show in a fight (elixirs, food, flasks, group buffs...);
-- * Your Buffs where auras are secret: the spell ID lists are built once, and again only when a new rank
--   is seen (the containers then take it);
-- * Automatic blessings: the same read-only lists, and no "also" list unless a second blessing is known.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 }, callbacks = {} }
function edit:IsInEditMode() return false end
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(frame, moved) frame.moved = moved end
function edit:AddFrameSettings(frame, rows)
    if type(rows) == "function" then rows = rows(frame) end -- builders, as the library builds them
    frame.settings = rows
end
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
function edit:Defer() return false end
function edit:RefreshFrameSettings() end
env.LibStub = function(name) return name == "FlareEditMode" and edit or {} end
env.GetLocale = function() return "enUS" end
env.canaccessvalue = function(value) return value ~= "hidden" end
env.UnitGUID = function(unit) return "Unit-" .. unit end
env.RegisterStateDriver = function(frame, attribute, rule) frame.driver = { attribute, rule } end
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.tContains = function(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
local widget = getmetatable(env.UIParent)
if not widget.SetLooping then function widget:SetLooping(mode) self.looping = mode end end

local class, roles, powers = "PRIEST", {}, {}
local secret = false
local auras, known = {}, {}
local names = { [10938] = "Fortitude", [1243] = "Fortitude", [10952] = "Inner Fire", [588] = "Inner Fire" }
env.UnitName = function() return "Alba" end
env.UnitClass = function(unit)
    local token = unit == "party1" and "DRUID" or class
    return token, token
end
env.UnitGroupRolesAssigned = function(unit) return roles[unit] or "DAMAGER" end
env.UnitPowerType = function(unit) return 0, powers[unit] or "MANA" end
env.UnitExists = function(unit) return unit == "player" or unit == "party1" end
env.UnitIsDeadOrGhost = function() return false end
env.UnitIsConnected = function() return true end
env.UnitIsVisible = function() return true end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsDead = function() return false end
env.UnitOnTaxi = function() return false end
env.UnitLevel = function() return 60 end
env.IsInGroup = function() return true end
env.IsInRaid = function() return false end
env.IsResting = function() return false end
env.IsMounted = function() return false end
env.IsInInstance = function() return false end
local gear = {}
env.GetInventoryItemID = function(_, slot) return gear[slot] end
env.C_Secrets = { ShouldAurasBeSecret = function() return secret end }
env.C_SpellBook = { IsSpellKnown = function(id) return known[id] end }
env.C_Spell = {
    GetSpellName = function(id) return names[id] or "Spell " .. id end,
    GetSpellTexture = function(id) return id + 1000000 end,
    GetSpellLevelLearned = function() return 1 end,
    GetSpellCooldown = function() return nil end,
    IsSpellInRange = function() return true end,
}
env.C_UnitAuras = {
    GetAuraDataBySpellName = function(unit, name)
        local value = auras[unit] and auras[unit][name]
        if value and (value.expirationTime == 0 or value.expirationTime > env.GetTime()) then return value end
    end,
    GetAuraDataByIndex = function() end,
    GetPlayerAuraBySpellID = function(id)
        return env.C_UnitAuras.GetAuraDataBySpellName("player", env.C_Spell.GetSpellName(id))
    end,
}
env.C_Item = {
    GetItemCount = function() return 0 end,
    GetItemIconByID = function(id) return id + 2000000 end,
    GetItemNameByID = function(id) return "Item " .. id end,
    GetItemSpell = function() return nil end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 2, 1 end,
    GetWeaponEnchantInfo = function() return {} end,
}
env.C_Container = {
    GetContainerNumSlots = function() return 0 end,
    GetContainerItemID = function() return nil end,
    GetContainerItemInfo = function() return nil end,
}
ui:load("Core.lua", ns)
local db = { classScope = "always", petScope = "always", weaponScope = "always" }
ns.db = { profile = { auras = { enabled = true, reminders = true, reminder = db } }, global = {} }
known[10938], known[1243], known[10952] = true, true, true
auras.player = { Fortitude = { expirationTime = 1000 }, ["Inner Fire"] = { expirationTime = 1000 } }
auras.party1 = { Fortitude = { expirationTime = 1000 } }
-- (Modules/Chat.lua: the one player of every alert sound)
ns.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", alarm = "ALARM_CLOCK_WARNING_3", whisper = "TELL_MESSAGE" }
ns.PlayAlertSound = function(pick) ns.lastAlert = pick; if ui.env.PlaySound then ui.env.PlaySound(pick, "Master") end end
ui:load("Modules/BuffReminders.lua", ns)
local br = ns.BuffReminders
assert(br:ShouldLoad())
br:Init()
ui:flushTimers()
br.Update()

local function fight() ui.combat = true; ui:emit("PLAYER_REGEN_DISABLED") end
local function peace() ui.combat = false; ui:emit("PLAYER_REGEN_ENABLED"); ui:flushTimers() end
local function combatIcons()
    local row, n = br.combatRow, 0
    if not (row and row:IsShown()) then return 0 end
    for _, b in ipairs(row.icons) do if b:IsShown() then n = n + 1 end end
    return n
end

-- 1. The fight's row: the same entry tables every second, nothing carried over
do
    class, roles.player, known, names[8024] = "SHAMAN", "HEALER", { [8024] = true }, "Flametongue Weapon"
    gear[16], gear[17] = 100, 200
    br.Resolve()
    br.Update()
    db.inCombat = "weapon"
    fight()
    assert(br.combatTicker, "the fight's ticker runs")
    assert(combatIcons() == 2, "both bare hands show in the fight")
    local first, second = br.combatShows[1], br.combatShows[2]
    assert(first and second and first ~= second, "two entries")
    -- a field left from an earlier use must not leak into the next second
    first.left, first.charges, first.action, first.aura = 30, 4, { text = "old" }, true
    br.CombatUpdate()
    assert(br.combatShows[1] == first and br.combatShows[2] == second, "the next second reuses the same entries")
    assert(first.left == nil and first.charges == nil and first.action == nil and first.aura == nil,
        "a reused entry is cleared")
    assert(first.running == false and first.missing == 1 and first.total == 1 and first.entry, "and filled again")
    assert(combatIcons() == 2, "the row still shows both")
    assert(br.combatRow.icons[1].expires == nil and br.combatRow.icons[1].charges == nil, "no timer or charges on the icon")
    -- a pass with fewer entries drops the rest from the list (the pool keeps them)
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot == 0 then return { { hasEnchant = true, enchantType = 3, enchantID = 5, timeLeft = 60000 } } end
        return {}
    end
    br.CombatUpdate()
    assert(#br.combatShows == 1 and combatIcons() == 1, "one weapon buffed: one entry, one icon")
    env.C_Item.GetWeaponEnchantInfo = function() return {} end
    peace()
    assert(not br.combatTicker and combatIcons() == 0, "the fight's end stops the ticker")
    class, roles.player, gear[16], gear[17] = "PRIEST", nil, nil, nil
    db.inCombat = nil
end

-- 2. Your Buffs where auras are secret: the spell ID lists are built again only for a new rank
do
    dofile("tools/tests/fixtures/aura-containers.lua")(env)
    local loaded = {}
    env.C_AddOns.IsAddOnLoaded = function(name) return loaded[name] == true end
    env.C_AddOns.LoadAddOn = function(name) loaded[name] = true end
    br.native.ready = nil
    known = { [10952] = true }
    br.Resolve()
    auras.player["Inner Fire"] = { expirationTime = 1000, spellId = 999588 }
    db.inCombat = "self"
    br.Update()
    local st = assert(br.native.states["aura:innerFire"], "Inner Fire's pieces made out of a fight")
    secret = true
    fight()
    assert(st.on and br.native.root:IsShown(), "the containers judge Inner Fire")
    local realSelfIDs, built = br.SelfIDs, 0
    br.SelfIDs = function(entry) built = built + 1; return realSelfIDs(entry) end
    for _ = 1, 5 do br.CombatUpdate() end
    assert(built == 0, "five seconds of a fight build no spell ID lists (built " .. built .. ")")
    assert(st.on and br.native.root:IsShown(), "and Inner Fire stays on")
    -- the icon is painted again only when its picture, size or glow changed
    do
        local v, paints = st.visual, 0
        local setTexture, own = v.icon.SetTexture, rawget(v.icon, "SetTexture")
        v.icon.SetTexture = function(self, ...) paints = paints + 1; return setTexture(self, ...) end
        for _ = 1, 3 do br.CombatUpdate() end
        assert(paints == 0, "nothing changed: no repaint (" .. paints .. ")")
        assert(v.pulse:IsPlaying(), "the pulse keeps playing")
        local size = db.size
        db.size = (size or 36) + 4
        br.CombatUpdate()
        assert(paints == 1, "a new size repaints once")
        br.CombatUpdate()
        assert(paints == 1)
        local glow = db.glowMissing
        db.glowMissing = not glow
        br.CombatUpdate()
        assert(paints == 2 and v.glow:IsShown() == (db.glowMissing and true or false), "the glow follows its switch")
        db.glowMissing, db.size = glow, size
        br.CombatUpdate()
        assert(paints == 3 and v.glow:IsShown() == (glow and true or false), "and back")
        v.icon.SetTexture = own
    end
    -- a rank seen once more is no new rank
    br.SeeRank("Inner Fire", { spellId = 999588 })
    br.CombatUpdate()
    assert(built == 0, "a rank already seen changes nothing")
    -- a new rank: the lists are built again and every container takes it
    br.SeeRank("Inner Fire", { spellId = 777001 })
    br.CombatUpdate()
    assert(built == 1, "a new rank builds the lists once")
    assert(st.gate.groups.fui.candidates.includeSpellIDs[777001], "the gate takes the new rank")
    assert(st.measure.groups.fui.candidates.includeSpellIDs[777001], "the measure too")
    br.CombatUpdate()
    assert(built == 1, "and not again the next second")
    br.SelfIDs = realSelfIDs
    secret = false
    peace()
    assert(not st.on, "all off after the fight")
    db.inCombat = nil
end

-- 3. Automatic blessings: the same read-only lists, by role and power
do
    local a = br.AutoBlessings("player", "WARRIOR")
    assert(a == br.AutoBlessings("player", "WARRIOR"), "the same list on each call")
    assert(#a == 1 and a[1] == "might", "a warrior: Might")
    assert(br.AutoBlessings("player", "MAGE")[1] == "wisdom", "a mage: Wisdom")
    roles.player = "TANK"
    local t = br.AutoBlessings("player", "WARRIOR")
    assert(#t == 2 and t[1] == "kings" and t[2] == "might", "a warrior tank: Kings, then Might")
    t = br.AutoBlessings("player", "PALADIN")
    assert(#t == 2 and t[1] == "kings" and t[2] == "wisdom", "a paladin tank: Kings, then Wisdom")
    roles.player = "DAMAGER"
    assert(br.AutoBlessings("player", "PALADIN")[1] == "might", "a paladin in the damage role: Might")
    powers.party1 = "ENERGY"
    local d = br.AutoBlessings("party1", "DRUID")
    assert(#d == 2 and d[1] == "might" and d[2] == "wisdom", "a cat: Might, Wisdom counts")
    powers.party1 = "MANA"
    d = br.AutoBlessings("party1", "DRUID")
    assert(#d == 2 and d[1] == "wisdom" and d[2] == "might", "a caster druid: Wisdom, Might counts")
    roles.party1 = "TANK"
    powers.party1 = "RAGE"
    d = br.AutoBlessings("party1", "DRUID")
    assert(#d == 3 and d[1] == "kings" and d[2] == "might" and d[3] == "wisdom", "a bear tank: Kings, Might, Wisdom")
    powers.party1 = "MANA"
    d = br.AutoBlessings("party1", "DRUID")
    assert(#d == 3 and d[1] == "kings" and d[2] == "wisdom" and d[3] == "might", "a tank druid out of form")
end

-- 4. The fight's 1 s tick skips Enabled() on non-combat entries (elixirs, consumables, group buffs)
do
    local itemReads, hideKeys = 0, 0
    local realCount, realHideKey = env.C_Item.GetItemCount, br.HideKey
    env.C_Item.GetItemCount = function(...) itemReads = itemReads + 1; return realCount(...) end
    br.HideKey = function(entry) hideKeys = hideKeys + 1; return realHideKey(entry) end
    local wasConsumables, wasElixirOn, wasElixirSource = db.consumables, db.elixirOn, db.elixirSource
    db.inCombat, db.consumables, db.elixirOn, db.elixirSource = "self", "always", true, "bags"
    fight()
    itemReads, hideKeys = 0, 0
    br.CombatUpdate()
    assert(itemReads == 0, "elixirs aren't scanned in bags during a fight (got " .. itemReads .. " GetItemCount calls)")
    assert(hideKeys == 2, "only the one combat-eligible buff asks HideKey (got " .. hideKeys .. ")")
    peace()
    env.C_Item.GetItemCount, br.HideKey = realCount, realHideKey
    db.inCombat, db.consumables, db.elixirOn, db.elixirSource = nil, wasConsumables, wasElixirOn, wasElixirSource
end

print("PASS perf-tracker-auras-tooltips-reminders")
