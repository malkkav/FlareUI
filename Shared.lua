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
-- A spell's name (kept: names never change), nil for one Lua can't read
ns.spellNames = {}
function ns.SpellNameOf(id)
    if not (id ~= nil and canaccessvalue(id)) then return nil end
    local name = ns.spellNames[id]
    if name == nil then
        local ok, got = pcall(C_Spell.GetSpellName, id)
        name = ok and got ~= nil and canaccessvalue(got) and type(got) == "string" and got or false
        ns.spellNames[id] = name
    end
    return name or nil
end
-- The spell an action slot casts (a spell, or a macro that casts one) and the slot's kind: id, "spell" or
-- "macro" (a macro's spell follows its conditions: not to be kept); else nil and the kind (nil: empty, "?":
-- unreadable, or "item", "macro" ... with no spell)
function ns.SlotSpell(slot)
    if not (slot ~= nil and canaccessvalue(slot) and type(slot) == "number" and slot > 0) then return nil, "?" end
    local ok, kind, id, subType = pcall(GetActionInfo, slot)
    if not (ok and canaccessvalue(kind)) then return nil, "?" end
    if kind == nil then return nil, nil end
    if kind == "spell" or (kind == "macro" and subType ~= nil and canaccessvalue(subType) and subType == "spell") then
        if id ~= nil and canaccessvalue(id) and type(id) == "number" then return id, kind end
        return nil, "?"
    end
    return nil, kind
end
