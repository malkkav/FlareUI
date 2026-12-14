local _, ns = ...
local canaccessvalue = canaccessvalue or function() return true end

--------------------------------------------------
-- SHARED: lists and lookups more than one module needs (Action Bars, Proc Glow, the Cooldown Manager,
-- Resource Bars, Unit Frames). Its own small file, loaded right after Core.lua, so a test can load it
-- whole beside the module it tests.
--------------------------------------------------
-- ACTION BARS, shared by Action Bars, Proc Glow and the Cooldown Manager's keybinds: the eight bars' button
-- name prefixes (ActionButton1-12 ...), in bar order
ns.ACTION_BAR_PREFIXES = {
    "ActionButton", "MultiBarBottomLeftButton", "MultiBarBottomRightButton", "MultiBarRightButton",
    "MultiBarLeftButton", "MultiBar5Button", "MultiBar6Button", "MultiBar7Button",
}
-- Spells that only have the global cooldown: their cooldown is the GCD (ns.GCD_SPELL the one every client has)
ns.GCD_SPELLS = { 29515, 61304 }
ns.GCD_SPELL = 61304
-- The on-next-swing attacks (Action Bars' Active Highlight, the swing bar's Queued Attack Colour): spell ID
-- (any rank counts, by name), its colour key, an English name, its class
ns.QUEUED_ATTACKS = {
    { 78,   "queueHeroic", "Heroic Strike", class = "WARRIOR" },
    { 845,  "queueCleave", "Cleave",        class = "WARRIOR" },
    { 6807, "queueMaul",   "Maul",          class = "DRUID" },
    { 2973, "queueRaptor", "Raptor Strike", class = "HUNTER" },
}
-- One backdrop table per look, shared: Blizzard's SetBackdrop skips all its work when handed the table
-- the frame already has, and rebuilds every piece for any other table, even an equal one (a raid
-- refresh rebuilt 160 borders). These tables are read-only: a new look is a new key.
ns.backdrops = {}
function ns.EdgeBackdropOf(edgeFile, edgeSize)
    local key = "e" .. tostring(edgeFile) .. "|" .. tostring(edgeSize)
    local t = ns.backdrops[key]
    if not t then
        t = { edgeFile = edgeFile, edgeSize = edgeSize }
        ns.backdrops[key] = t
    end
    return t
end
function ns.FillBackdropOf(bgFile, inset)
    local key = "b" .. tostring(bgFile) .. "|" .. tostring(inset)
    local t = ns.backdrops[key]
    if not t then
        t = { bgFile = bgFile, insets = { left = inset, right = inset, top = inset, bottom = inset } }
        ns.backdrops[key] = t
    end
    return t
end

-- A spell's name (kept: names never change), nil for one Lua can't read
ns.spellNames = {}
function ns.SpellNameOf(id)
    if not (canaccessvalue(id) and id ~= nil) then return nil end
    local name = ns.spellNames[id]
    if name == nil then
        local ok, got = pcall(C_Spell.GetSpellName, id)
        name = ok and canaccessvalue(got) and got ~= nil and type(got) == "string" and got or false
        ns.spellNames[id] = name
    end
    return name or nil
end
-- The spell an action slot casts (a spell, or a macro that casts one) and the slot's kind: id, "spell" or
-- "macro" (a macro's spell follows its conditions: not to be kept); else nil and the kind (nil: empty, "?":
-- unreadable, or "item", "macro" ... with no spell)
function ns.SlotSpell(slot)
    if not (canaccessvalue(slot) and slot ~= nil and type(slot) == "number" and slot > 0) then return nil, "?" end
    local ok, kind, id, subType = pcall(GetActionInfo, slot)
    if not (ok and canaccessvalue(kind)) then return nil, "?" end
    if kind == nil then return nil, nil end
    if kind == "spell" or (kind == "macro" and canaccessvalue(subType) and subType == "spell") then
        if canaccessvalue(id) and type(id) == "number" then return id, kind end
        return nil, "?"
    end
    return nil, kind
end
-- A macro with a mouseover condition fires ACTIONBAR_SLOT_CHANGED for its slot each time the mouse goes on or off a
-- unit (dozens a second over a crowd), with the same macro in the slot: only its icon is drawn again. Whether a slot
-- event is such a redraw: the slot held this same macro at its last event, and holds it still. Every listener asks
-- within the event, so the answer is kept for the frame (all of them get the same one). Action Bars' Equipped Item
-- Border listener, registered as ActionBars.lua loads, asks at every event before anything else, so no event goes
-- unseen. Slot 0, an empty slot or an unreadable one is never a redraw.
ns.slotMacros, ns.slotRedraws = {}, {}
function ns.MacroRedraw(slot)
    if not (canaccessvalue(slot) and type(slot) == "number") then return false end
    if slot <= 0 then
        wipe(ns.slotMacros)
        wipe(ns.slotRedraws)
        return false
    end
    local now = GetTime()
    local seen = ns.slotRedraws[slot]
    if seen and seen.at == now then return seen.same end
    local ok, kind, id = pcall(GetActionInfo, slot)
    local macro = ok and canaccessvalue(kind) and canaccessvalue(id) and kind == "macro" and id or false
    local same = macro ~= false and ns.slotMacros[slot] == macro
    ns.slotMacros[slot] = macro
    if not seen then seen = {} ns.slotRedraws[slot] = seen end
    seen.at, seen.same = now, same
    return same
end
