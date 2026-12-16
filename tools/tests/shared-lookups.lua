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
local frameTime, clock = 1, 0
env.GetTime = function() return frameTime end
env.debugprofilestop = function() return clock end
setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)

-- (12-16) queued work shares one time budget a frame: one item always, then more while time is left
do
    assert(ns.WorkLeft(0) == true, "a queue always does one item")
    clock = 2; assert(ns.WorkLeft(1) == true, "time left")
    clock = 7; assert(ns.WorkLeft(3) == false, "budget spent")
    assert(ns.WorkLeft(0) == true, "a second queue the same frame still does one")
    clock = 8; assert(ns.WorkLeft(1) == false, "and shares the spent budget")
    frameTime = 2
    assert(ns.WorkLeft(0) and ns.WorkLeft(1), "a new frame, a new budget")
    -- no clock: a count per frame
    env.debugprofilestop, frameTime = nil, 3
    assert(ns.WorkLeft(0) and ns.WorkLeft(4, 5) and not ns.WorkLeft(5, 5) and not ns.WorkLeft(1))
    env.debugprofilestop = function() return clock end
end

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

-- a mouseover macro drawn again: the same macro spell in the slot as at its last event
do
    local now = 10
    env.GetTime = function() return now end
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    local function event(n) now = now + 0.01 return ns.MacroRedraw(n) end
    actions[20] = { "macro", 17962, "spell" }
    assert(event(20) == false, "first seen: not a redraw")
    assert(event(20) == true and event(20) == true, "the same macro spell again")
    now = now + 0.01
    assert(ns.MacroRedraw(20) == true and ns.MacroRedraw(20) == true, "every listener of one event gets the same answer")
    actions[20] = { "macro", 585, "spell" }
    assert(event(20) == false, "the macro now casts another spell")
    actions[20] = { "spell", 585 }
    assert(event(20) == false and event(20) == false, "a spell is never a redraw")
    actions[20] = { "macro", 585, "spell" }
    assert(event(20) == false, "a macro put back")
    assert(event(20) == true)
    actions[20] = nil
    assert(event(20) == false, "emptied")
    actions[21] = { "macro", SECRET, "spell" }
    assert(event(21) == false and event(21) == false, "an unreadable spell")
    actions[20] = { "macro", 585, "spell" }
    event(20)
    assert(event(20) == true)
    assert(event(0) == false and next(ns.slotMacros) == nil, "slot 0: every slot forgotten")
    assert(event(20) == false, "after slot 0 a slot starts again")
    assert(event(SECRET) == false and event(nil) == false, "no valid slot")
end

print("PASS: shared bar list, GCD and queued attacks, slot spells, cached spell names and macro redraws")
