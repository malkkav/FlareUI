-- Shared.lua: the lists and lookups several modules share (bar names, the GCD spell, queued attacks,
-- a slot's spell, a spell's name), loaded whole on its own.
local SECRET = {}
local actions, names, asked = {}, { [133] = "Fireball", [78] = "Heroic Strike" }, 0
local env = setmetatable({
    canaccessvalue = function(v) return v ~= SECRET end,
    GetActionInfo = function(slot)
        local a = actions[slot]
        if a == "error" then error("bad slot") end
        if a then return a[1], a[2], a[3] end
    end,
    C_Spell = { GetSpellName = function(id) asked = asked + 1 return names[id] end },
}, { __index = _G })
local ns = {}
setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)

-- the eight bars in order, the GCD spells, the queued attacks
assert(#ns.ACTION_BAR_PREFIXES == 8 and ns.ACTION_BAR_PREFIXES[1] == "ActionButton" and ns.ACTION_BAR_PREFIXES[8] == "MultiBar7Button")
assert(ns.GCD_SPELL == 61304 and ns.GCD_SPELLS[#ns.GCD_SPELLS] == 61304)
assert(#ns.QUEUED_ATTACKS == 4 and ns.QUEUED_ATTACKS[1][1] == 78 and ns.QUEUED_ATTACKS[1].class == "WARRIOR")

-- a slot's spell: a spell, a macro casting one, and the kinds that have none
actions[1] = { "spell", 133 }
actions[2] = { "macro", 133, "spell" }
actions[3] = { "item", 42 }
actions[4] = { "macro", 7, "item" }
actions[5] = { SECRET, 133 }
actions[6] = { "spell", SECRET }
actions[7] = "error"
local function slot(n) return { ns.SlotSpell(n) } end
assert(slot(1)[1] == 133 and slot(1)[2] == "spell")
assert(slot(2)[1] == 133 and slot(2)[2] == "macro", "a macro's spell, marked as a macro")
assert(slot(3)[1] == nil and slot(3)[2] == "item")
assert(slot(4)[1] == nil and slot(4)[2] == "macro", "a macro with no spell")
assert(slot(5)[1] == nil and slot(5)[2] == "?", "an unreadable kind")
assert(slot(6)[1] == nil and slot(6)[2] == "?", "an unreadable spell")
assert(slot(7)[1] == nil and slot(7)[2] == "?", "a slot the game refuses")
assert(slot(8)[1] == nil and slot(8)[2] == nil, "an empty slot")
assert(slot(0)[2] == "?" and slot(SECRET)[2] == "?" and slot(nil)[2] == "?", "no valid slot")

-- a spell's name, asked of the game once
assert(ns.SpellNameOf(133) == "Fireball" and ns.SpellNameOf(133) == "Fireball" and asked == 1)
assert(ns.SpellNameOf(999) == nil and ns.SpellNameOf(999) == nil and asked == 2, "an unknown spell is asked once too")
assert(ns.SpellNameOf(SECRET) == nil and ns.SpellNameOf(nil) == nil and asked == 2)

print("PASS: shared bar list, GCD and queued attacks, slot spells and cached spell names")
