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
-- The global cooldown (ns.GCD_SPELL), read once a frame for everyone who asks: the Fake Cooldown Manager asks it
-- per button on a cooldown, per event, and the Cooldown Manager per icon. Only cooldown event
-- handlers (and what they start) ask, and those run after the game has started that frame's GCD: one read holds
-- for the frame. Returns the game's table or nil; its values may be secret (canaccessvalue before comparing).
ns.gcdSeen = {}
function ns.GcdInfo()
    local seen, now = ns.gcdSeen, GetTime()
    if seen.at ~= now then
        local ok, info = pcall(C_Spell.GetSpellCooldown, ns.GCD_SPELL)
        seen.info, seen.at = ok and info or nil, now
    end
    return seen.info
end
-- UPDATE_SHAPESHIFT_FORM comes in floods on some clients with the form the same (the button library holds it to one
-- a second for that). Whether this one is such a repeat: the form is the one seen at the last event. Kept for the
-- frame, as above, so every listener gets the same answer and none misses a real change.
ns.formSeen = {}
function ns.FormRepeat()
    local seen, now = ns.formSeen, GetTime()
    if seen.at == now then return seen.same end
    local ok, form = pcall(GetShapeshiftForm)
    form = ok and canaccessvalue(form) and form or nil
    seen.same = form ~= nil and seen.form == form
    seen.form, seen.at = form, now
    return seen.same
end
-- WORK SPREAD OVER FRAMES: every queue that spreads work over frames (raid tiles, spare nameplates)
-- shares one time budget a frame, ns.WORK_MS, counted from the first queue to run that frame. A queue always does
-- one item, so each moves on; then more while the frame has time left. Counting items (5 tiles, 4 plates) let
-- a frame of slow items run 40-136 ms. cap: the most items a frame where no clock can be read.
ns.WORK_MS = 6
ns.work = {}
function ns.WorkLeft(done, cap)
    local w, now = ns.work, GetTime()
    local clock = debugprofilestop
    if w.at ~= now then w.at, w.start = now, clock and clock() end
    if done == 0 then return true end
    if not (clock and w.start) then return done < (cap or 1) end
    return clock() - w.start < ns.WORK_MS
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

--------------------------------------------------
-- WINDOW HELPERS shared by the Loot Window, Loot Rolls and Movers
--------------------------------------------------
-- the loot windows' frame: FlareUI's thick border a little darker than its bronze, on Blizzard's rock with a
-- shade toward the bottom (always full strength: see-through reads badly)
function ns.LootPanel(frame, LSM)
    local edge = LSM:Fetch("border", "FlareUI Thick")
    frame:SetBackdrop({ edgeFile = edge, edgeSize = ns.BorderEdgeSize(edge, 16) })
    local c, dim = ns.BORDER_COLOR, 0.75
    frame:SetBackdropBorderColor(c.r * dim, c.g * dim, c.b * dim, c.a)
    if frame.skin then return end
    local rock = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
    rock:SetPoint("TOPLEFT", 3, -3)
    rock:SetPoint("BOTTOMRIGHT", -3, 3)
    rock:SetTexture("Interface\\FrameGeneral\\UI-Background-Rock", "REPEAT", "REPEAT")
    rock:SetHorizTile(true)
    rock:SetVertTile(true)
    local shade = frame:CreateTexture(nil, "BACKGROUND", nil, 3)
    shade:SetAllPoints(rock)
    shade:SetColorTexture(1, 1, 1)
    shade:SetGradient("VERTICAL", CreateColor(0, 0, 0, 0.45), CreateColor(0, 0, 0, 0))
    frame.skin = { rock, shade }
end

-- a loot window's title in the meters' header font, its close cross as tall as the title's capitals
function ns.StyleLootTitle(win)
    local title = win and win.title
    if not title then return end
    local DM = ns.DamageMeter
    local dm = ns.db and ns.db.profile and ns.db.profile.damagemeter
    local font = DM and DM.HeaderFontDb and DM.HeaderFontDb(dm)
    if not font then return end
    local flags = font.flags or "NONE"
    if flags == "NONE" then flags = "" end
    ns.SetFont(title, ns.GetFontPath(font.face or "Friz Quadrata TT"), font.size or 12, flags)
    if ns.ApplyShadow then ns.ApplyShadow(title, font) end
    local c = font.color or { r = 0.80, g = 0.60, b = 0.34 }
    title:SetTextColor(c.r, c.g, c.b, c.a or 1)
    local close = win.close
    if close and close.icon then
        local size = math.floor((font.size or 12) * 0.95 + 0.5)
        close.icon:SetSize(size, size)
    end
end

-- a mover's saved spot in an Edit Mode layout (tweaks.moverLayouts[layout][key]); a layout with no spot of
-- its own starts from the profile's home layout's (ProfileLayout.lua). layoutName: the active one when nil
function ns.MoverStore(LEM, key, layoutName)
    local db = ns.db and ns.db.profile and ns.db.profile.tweaks
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.moverLayouts = db.moverLayouts or {}
    local store = ns.LayoutHome(db.moverLayouts, layoutName)
    if rawget(store, key) == nil then
        local home = store[key]
        store[key] = type(home) == "table" and CopyTable(home) or {}
    end
    return store[key]
end
