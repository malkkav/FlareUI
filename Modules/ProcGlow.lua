local _, ns = ...

--------------------------------------------------
-- PROC GLOW
-- Blizzard's proc glow on the action bars for game-flagged procs (matched by spell name, so every
-- rank lights) and for reaction abilities (Overpower, Execute...) while usable and off cooldown.
-- Glows are FlareUI frames from ActionButtonSpellAlertTemplate; Blizzard's alert manager is never
-- touched, so the buttons stay untainted.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE AND DATA
--------------------------------------------------
local PG = {}
ns.ProcGlow = PG

-- one rank's spell ID each; the name covers every rank. By class: names can match other classes' spells
-- in some languages (French Revenge is "Vengeance", also a paladin talent)
local REACTIVE_IDS = {
    WARRIOR = {
        7384,   -- Overpower
        6572,   -- Revenge
        5308,   -- Execute
        402927, -- Victory Rush
    },
    ROGUE = { 14251 },              -- Riposte
    HUNTER = { 19306, 1495 },       -- Counterattack, Mongoose Bite
    PALADIN = { 24275 },            -- Hammer of Wrath
}
-- the classes above with one that lights by the target's health (Execute, Hammer of Wrath): only they
-- listen to the target's health, the others' windows come with the usable events
local TARGET_HEALTH_CLASSES = { WARRIOR = true, PALADIN = true }
-- the short windows stay lit while only rage or mana is short, so the glow never
-- flickers with the rage bar; a state (Execute, Hammer of Wrath) still needs the power
PG.WINDOW = { [7384] = true, [6572] = true, [14251] = true, [19306] = true, [1495] = true }

-- Revenge: no cooldown, and its cast doesn't close its window, so the game goes on calling it usable.
-- After a cast it stays dark until the window closes or you avoid another attack.
local ONE_USE_ID = 6572
local ONE_USE_SECONDS = 5
local AVOIDED = { BLOCK = true, DODGE = true, PARRY = true }

-- Buff procs: a buff on you that empowers other spells (Fingers of Frost -> Ice Lance). The game doesn't
-- flag those spells for the bars, and hides your buffs from addons in combat, so a buff proc is followed
-- three ways (BP below): the game's own proc alert (SPELL_ACTIVATION_OVERLAY_SHOW names the buff), your
-- buffs while they can be read (out of combat), and Blizzard's Cooldown Manager icons, which stay live in
-- combat when you track the buff there yourself (read only: FlareUI never changes its setup).
-- Forever's buff IDs: sources in LICENSES; `name` is the English name, used
-- when an ID is unknown or doesn't resolve. glows: { spellID, English name } of the spells it lights.
-- The rune procs' IDs were read from the client. Forever has one Eclipse, from Wrath, empowering
-- Starfire (no Solar half). Searing Light's free Holy Nova buff has another name, still unknown: by name only.
local BUFF_PROCS = {
    MAGE = {
        { buffs = { 400669 }, name = "Fingers of Frost", glows = { { 30455, "Ice Lance" } } },
        { buffs = { 400588 }, name = "Missile Barrage", glows = { { 5143, "Arcane Missiles" } } },
        { buffs = { 11078 }, name = "Wake of Fire", glows = { { 2136, "Fire Blast" } } },
    },
    WARLOCK = {
        { buffs = { 17941 }, name = "Shadow Trance", glows = { { 686, "Shadow Bolt" } } },
        { buffs = { 440873 }, name = "Decimation", glows = { { 6353, "Soul Fire" } } },
    },
    DRUID = {
        { buffs = { 408255, 441260 }, name = "Eclipse", glows = { { 2912, "Starfire" } } },
    },
    SHAMAN = {
        { buffs = { 408505 }, name = "Maelstrom Weapon", freeInstant = 403, glows = { { 403, "Lightning Bolt" } } },
    },
    HUNTER = {
        { buffs = { 415407 }, name = "Rapid Killing", glows = { { 19434, "Aimed Shot" }, { 3044, "Arcane Shot" }, { 2643, "Multi-Shot" } } },
    },
    PRIEST = {
        { name = "Searing Light", glows = { { 15237, "Holy Nova" } } },
    },
    PALADIN = {
        { buffs = { 437063 }, name = "Infusion of Light", glows = { { 635, "Holy Light" } } },
    },
}
-- Cooldown resets: a talent that ends a spell's cooldown early (Improved Stormstrike).
-- The game neither flags the spell nor shows a buff, so the reset is read from the cooldown itself
-- (RS below). cooldown: the spell's own length, in seconds.
local COOLDOWN_RESETS = {
    SHAMAN = { { id = 17364, name = "Stormstrike", cooldown = 8 } },
}
local CDM_VIEWERS = { "BuffIconCooldownViewer", "BuffBarCooldownViewer" }
local CDM_INTERVAL = 1   -- a safety net: the reads follow aura changes, fights and the viewers themselves

local BAR_PREFIXES = ns.ACTION_BAR_PREFIXES   -- (Shared.lua)

local GLOW_SCALE = 1.4      -- Blizzard's alert size around a button

local reactive = {}         -- localised spell name -> true
local flagged = {}          -- localised spell name -> the flagged spell's ID, while the game flags it
local oneUseName            -- this character's Revenge, by name
local spentUntil = 0        -- until when it stays dark after a cast
local cooldownIDs = {}      -- reactive spell ID on the bars -> true
local onGCD = {}            -- spell ID -> its isOnGCD, as read during SPELL_UPDATE_COOLDOWN
local buttons = {}
local slotSpell = {}        -- action slot -> { id, name }, or false: not a spell (macros are read each time)
local pending, pendingNow = false, false
local events
local playerClass
local boosted = {}          -- localised spell name -> true while a buff proc empowers it
local ScheduleNow           -- section 3

local function Enabled()
    local db = ns.db and ns.db.profile and ns.db.profile.actionbars
    return db and db.enabled and db.procGlow and true or false
end

-- Proc Glow off with FlareUI's own action bars: Blizzard's buttons glowed for the game's own procs, and ours have no
-- glow of their own (LibActionButton's needs LibButtonGlow). That glow stays; the option covers FlareUI's extras
local function GameOnly()
    if Enabled() then return false end
    local db = ns.db and ns.db.profile and ns.db.profile.actionbars
    return db and db.enabled and ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() and true or false
end
PG.GameOnly = GameOnly

local function Readable(v)
    return v ~= nil and canaccessvalue(v)
end

local SpellName = ns.SpellNameOf   -- (Shared.lua)

-- the spell in a button's slot (a spell, or a macro that casts one)
local function ButtonSpell(button)
    local slot = button.action
    if not (Readable(slot) and type(slot) == "number" and slot > 0) then return nil end
    local cached = slotSpell[slot]
    if cached then return cached.id, cached.name, slot end
    if cached == false then return nil end
    local id, kind = ns.SlotSpell(slot)   -- (Shared.lua)
    if id then
        local name = SpellName(id)
        if not name then return nil end
        -- a macro's spell changes with its conditions, without an event
        if kind == "spell" then slotSpell[slot] = { id = id, name = name } end
        return id, name, slot
    end
    -- an empty slot or one with no spell (an item...) is kept; a macro or an unreadable slot is read again
    if kind ~= "?" and kind ~= "macro" then slotSpell[slot] = false end
end

--------------------------------------------------
-- 2. GLOWS
--------------------------------------------------
local function Glow(button)
    local glow = button.FlareUI_ProcGlow
    if not glow then
        glow = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
        local w, h = button:GetSize()
        glow:SetSize(w * GLOW_SCALE, h * GLOW_SCALE)
        glow:SetPoint("CENTER", button, "CENTER", 0, 0)
        button.FlareUI_ProcGlow = glow
    end
    return glow
end

-- the buttons whose glow is up (a pass with nothing to light and none of these up has nothing to do)
PG.lit = {}
local function HideGlow(button)
    local glow = button.FlareUI_ProcGlow
    if not glow or not glow:IsShown() then return end
    glow.ProcStartAnim:Stop()
    glow.ProcLoop:Stop()
    glow:Hide()
    glow:SetAlpha(1)
    PG.lit[button] = nil
end

-- on: a boolean, or a secret "usable" fed to SetAlphaFromBoolean unread
local function ShowGlow(button, on)
    local glow = Glow(button)
    if not canaccessvalue(on) then
        glow:SetAlphaFromBoolean(on, 1, 0)
        if not glow:IsShown() then
            glow:Show()
            PG.lit[button] = true
            glow.ProcLoop:Play()
        end
        return
    end
    if not on then HideGlow(button) return end
    glow:SetAlpha(1)
    if not glow:IsShown() then
        glow:Show()
        PG.lit[button] = true
        glow.ProcStartAnim:Play()
        -- Quality of Life's Rumble on Procs (GamepadMode.lua); a secret "usable" above can't be told apart
        -- from a dark button, so only a glow known to be lit rumbles
        if ns.ProcRumble then ns.ProcRumble() end
    end
end

--------------------------------------------------
-- 2b. BUFF PROCS
-- Each proc has three sources: overlay (the game's proc alert is up), cdm (its Cooldown Manager icon is
-- active), aura (seen on you while buffs could be read: until it runs out, or you cast what it empowers).
-- In combat a proc the Cooldown Manager watches follows only the icon and the alert, as the aura is stale.
--------------------------------------------------
local BP = { procs = {}, byID = {}, byName = {}, glowName = {}, cdmProc = {}, hookedViewers = {}, want = {} }

-- Only the nearest readable expiry needs a timer. Buff refreshes/consumption replace it,
-- rather than leaving one callback behind for every previous expiration time.
function BP.ScheduleExpiry()
    local now, soonest = GetTime(), nil
    for _, proc in ipairs(BP.procs) do
        local expires = proc.auraUntil
        if expires and expires > now and expires < math.huge and (not soonest or expires < soonest) then soonest = expires end
    end
    if soonest == BP.expiryAt and BP.expiryTimer then return end
    if BP.expiryTimer then BP.expiryTimer:Cancel(); BP.expiryTimer = nil end
    BP.expiryAt = soonest
    if soonest then
        BP.expiryTimer = C_Timer.NewTimer(soonest - now + 0.05, function()
            BP.expiryTimer, BP.expiryAt = nil, nil
            if not BP.AurasLocked() then
                local t = GetTime()
                for _, proc in ipairs(BP.procs) do
                    if proc.data.freeInstant and proc.auraUntil and proc.auraUntil <= t then
                        proc.spellReady = false
                    end
                end
            end
            BP.Recompute()
        end)
    end
end

-- the class's procs with their names resolved (on setup and when spells change). A proc keeps its
-- state: SPELLS_CHANGED can come in a fight, when the buffs can't be read again.
function BP.Build()
    local old = {}
    for _, proc in ipairs(BP.procs) do old[proc.data] = proc end
    wipe(BP.procs); wipe(BP.byID); wipe(BP.byName); wipe(BP.glowName); wipe(BP.cdmProc)
    for _, data in ipairs(BUFF_PROCS[playerClass] or {}) do
        local was = old[data]
        local proc = { data = data, glows = {}, overlay = was and was.overlay or false, cdm = was and was.cdm or false,
            cdmSeen = was and was.cdmSeen or false, auraUntil = was and was.auraUntil or nil,
            spellReady = was and was.spellReady }
        proc.name = (data.buffs and SpellName(data.buffs[1])) or data.name
        BP.byName[proc.name] = proc
        BP.byName[data.name] = proc
        for _, id in ipairs(data.buffs or {}) do BP.byID[id] = proc end
        for _, g in ipairs(data.glows) do
            local name = SpellName(g[1]) or g[2]
            proc.glows[#proc.glows + 1] = name
            BP.glowName[name] = proc
        end
        BP.procs[#BP.procs + 1] = proc
    end
    BP.ScheduleExpiry()
end

function BP.ForSpell(id)
    if not Readable(id) then return nil end
    return BP.byID[id] or BP.byName[SpellName(id) or ""]
end

function BP.AurasLocked()
    local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    return not ok or not Readable(secret) or secret
end

-- Whether a spell is currently both instant (castTime == 0) and free (every resource cost == 0).
-- Used for stack-threshold procs (Maelstrom Weapon at 5 stacks) when aura stacks are secret in combat.
-- Fails closed (returns nil) if either lookup is missing, errors, or returns a secret value.
function BP.SpellFreeAndInstant(spellID)
    if not (C_Spell and C_Spell.GetSpellInfo and C_Spell.GetSpellPowerCost and Readable(spellID)) then return nil end
    local name = SpellName(spellID)
    local query = name or spellID
    local ok, info = pcall(C_Spell.GetSpellInfo, query)
    if not (ok and Readable(info) and type(info) == "table") and query ~= spellID then
        query = spellID
        ok, info = pcall(C_Spell.GetSpellInfo, query)
    end
    if not (ok and Readable(info) and type(info) == "table") then return nil end
    local castTime = info.castTime
    if not (Readable(castTime) and type(castTime) == "number") then return nil end
    if castTime > 0 then return false end
    local okCost, costs = pcall(C_Spell.GetSpellPowerCost, query)
    if not (okCost and Readable(costs) and type(costs) == "table") then return nil end
    for _, entry in ipairs(costs) do
        if not (Readable(entry) and type(entry) == "table") then return nil end
        local cost = entry.cost
        if not (Readable(cost) and type(cost) == "number") then return nil end
        if cost > 0 then return false end
    end
    return true
end

function BP.IsOn(proc)
    if proc.overlay then return true end
    -- the Cooldown Manager is the truth in combat when it watches this proc; out of combat the buff
    -- itself is (a viewer's icon can lag behind it). For a proc that makes a spell free and instant
    -- (Maelstrom Weapon at 5 stacks), cast time and mana cost decide everywhere (failing closed).
    local locked = BP.AurasLocked()
    if proc.data.freeInstant then
        if not locked then
            return proc.spellReady == true and proc.auraUntil ~= nil and GetTime() < proc.auraUntil
        end
        if proc.cdmSeen and not proc.cdm then return false end
        return proc.spellReady == true
    end
    if proc.cdmSeen and locked then return proc.cdm and true or false end
    return proc.auraUntil ~= nil and GetTime() < proc.auraUntil
end

-- recomputes which spells glow; a change lights or darks them on the next frame
function BP.Recompute()
    local changed = false
    local want = BP.want
    wipe(want)
    for _, proc in ipairs(BP.procs) do
        if BP.IsOn(proc) then
            for _, name in ipairs(proc.glows) do want[name] = true end
        end
    end
    for name in pairs(boosted) do
        if not want[name] then boosted[name] = nil; changed = true end
    end
    for name in pairs(want) do
        if not boosted[name] then boosted[name] = true; changed = true end
    end
    if changed then ScheduleNow() end
    BP.ScheduleExpiry()
end

-- Your buffs, while the game lets addons read them. In combat the last reading is kept.
function BP.ReadAuras()
    if BP.AurasLocked() then return end
    BP.wasLocked = false
    for _, proc in ipairs(BP.procs) do
        local aura
        for _, id in ipairs(proc.data.buffs or {}) do
            local ok, a = pcall(C_UnitAuras.GetPlayerAuraBySpellID, id)
            if ok and a then aura = a break end
        end
        if not aura then
            local ok, a = pcall(C_UnitAuras.GetAuraDataBySpellName, "player", proc.name, "HELPFUL")
            if ok and a then aura = a end
        end
        if proc.data.freeInstant then
            proc.spellReady = aura ~= nil and BP.SpellFreeAndInstant(proc.data.freeInstant) == true
            if not proc.spellReady then aura = nil end
        else
            proc.spellReady = nil
        end
        local expires = aura and aura.expirationTime
        if not aura then
            proc.auraUntil = nil
            -- the game's proc alert only shows with the buff: a missed (or secret) hide ends here
            proc.overlay = false
        elseif Readable(expires) and type(expires) == "number" and expires > 0 then
            proc.auraUntil = expires
        else
            proc.auraUntil = math.huge   -- no end time: until it's gone or spent
        end
    end
    BP.Recompute()
end

-- a cast of an empowered spell spends the proc we can't see any more (charges aren't counted)
function BP.OnCast(spellID)
    local proc = BP.glowName[SpellName(spellID) or ""]
    if proc and BP.AurasLocked() and (proc.auraUntil or proc.spellReady) then
        proc.auraUntil = nil
        if proc.data.freeInstant then proc.spellReady = false end
        BP.Recompute()
    end
end

function BP.OnOverlay(event, spellID)
    if event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
        local proc = BP.ForSpell(spellID)
        if proc then proc.overlay = true; BP.Recompute() end
        return
    end
    -- HIDE with no spell clears every alert; a secret spell can't be matched
    if spellID == nil then
        for _, proc in ipairs(BP.procs) do proc.overlay = false end
        BP.Recompute()
    elseif Readable(spellID) then
        local proc = BP.ForSpell(spellID)
        if proc then proc.overlay = false; BP.Recompute() end
    end
end

-- The proc a Cooldown Manager entry follows (by the spells Blizzard ties to it), cached per entry
function BP.CDMProcFor(cooldownID)
    local cached = BP.cdmProc[cooldownID]
    if cached ~= nil then return cached or nil end
    local ok, info = pcall(C_CooldownViewer.GetCooldownViewerCooldownInfo, cooldownID)
    local proc
    if ok and type(info) == "table" then
        local ids = {}
        local function Add(v) if Readable(v) and type(v) == "number" then ids[#ids + 1] = v end end
        Add(info.spellID); Add(info.overrideSpellID); Add(info.overrideTooltipSpellID)
        local linked = info.linkedSpellIDs
        if Readable(linked) and type(linked) == "table" then
            for _, id in ipairs(linked) do Add(id) end
        end
        for _, id in ipairs(ids) do
            proc = BP.ForSpell(id)
            if proc then break end
        end
    end
    BP.cdmProc[cooldownID] = proc or false
    return proc
end

-- true / false, or nil when the icon shows nothing readable. Blizzard keeps isActive up to date in
-- combat; an aura instance (even a secret one) also means the buff is there.
function BP.IconActive(f)
    local v = f.isActive
    if Readable(v) and type(v) == "boolean" then return v end
    local inst = f.auraInstanceID
    if not canaccessvalue(inst) then return true end
    if inst ~= nil then return true end
end

-- one icon of a viewer: the proc it follows, and whether it's lit
local function VisitIcon(f, seen, on)
    local cid = f.cooldownID
    if Readable(cid) and type(cid) == "number" then
        local proc = BP.CDMProcFor(cid)
        if proc then
            seen[proc] = true
            if BP.IconActive(f) then on[proc] = true end
        end
    end
end

-- a viewer shown or hidden (its Visibility setting, a fight) is read at once. Retried on each read, as
-- the Cooldown Manager can load after FlareUI.
function BP.HookViewers()
    for _, viewerName in ipairs(CDM_VIEWERS) do
        local viewer = _G[viewerName]
        if viewer and viewer.UpdateShownState and not BP.hookedViewers[viewer] then
            BP.hookedViewers[viewer] = true
            hooksecurefunc(viewer, "UpdateShownState", BP.ScheduleCDM)
        end
    end
end

-- Reads the Cooldown Manager's buff icons (never moves, hides or changes them)
BP.seen, BP.on = {}, {}
function BP.ReadCDM()
    BP.HookViewers()
    local seen, on = BP.seen, BP.on
    wipe(seen)
    wipe(on)
    local enabled = C_CooldownViewer and GetCVarBool("cooldownViewerEnabled")
    for _, viewerName in ipairs(CDM_VIEWERS) do
        local viewer = enabled and _G[viewerName]
        -- a hidden viewer stops following auras (its icons keep their last state): shown ones only.
        -- IsShown, not IsVisible: one faded to nothing still follows them
        if viewer and viewer.GetChildren and viewer:IsShown() then
            local pool = viewer.itemFramePool
            if pool and pool.EnumerateActive then
                for f in pool:EnumerateActive() do VisitIcon(f, seen, on) end   -- its icons in use
            else
                for _, f in ipairs({ viewer:GetChildren() }) do VisitIcon(f, seen, on) end
            end
        end
    end
    -- buffs just locked (a fight started): a watched proc now follows its icon, not the old reading
    local locked = BP.AurasLocked()
    local changed = locked ~= BP.wasLocked
    BP.wasLocked = locked
    for _, proc in ipairs(BP.procs) do
        local cdm, cdmSeen = on[proc] or false, seen[proc] or false
        local spellReady = proc.spellReady
        if locked and proc.data.freeInstant then
            proc.auraUntil = nil
            if cdmSeen and not cdm then
                spellReady = false
            else
                spellReady = BP.SpellFreeAndInstant(proc.data.freeInstant) == true
            end
        end
        if cdm ~= proc.cdm or cdmSeen ~= proc.cdmSeen or spellReady ~= proc.spellReady then
            proc.cdm, proc.cdmSeen, proc.spellReady = cdm, cdmSeen, spellReady
            changed = true
        end
    end
    if changed then BP.Recompute() end
end

-- the next frame: the viewer has handled the same aura event by then. The viewer hooks stay after the
-- option is switched off, so they do nothing then.
function BP.ScheduleCDM()
    if BP.cdmPending or not Enabled() then return end
    BP.cdmPending = true
    C_Timer.After(0, function()
        BP.cdmPending = nil
        BP.ReadCDM()
    end)
end

-- The safety net runs in a fight only: out of one, the buffs are readable and UNIT_AURA
-- covers every change
function BP.Tick(on)
    if on and #BP.procs > 0 and not BP.ticker then
        BP.ticker = C_Timer.NewTicker(CDM_INTERVAL, BP.ReadCDM)
    elseif not on and BP.ticker then
        BP.ticker:Cancel()
        BP.ticker = nil
    end
end

function BP.Start()
    if #BP.procs == 0 then return end
    BP.Tick(InCombatLockdown())
    BP.ScheduleCDM()
end

function BP.Stop()
    if BP.expiryTimer then BP.expiryTimer:Cancel(); BP.expiryTimer = nil end
    BP.expiryAt = nil
    BP.Tick(false)
    for _, proc in ipairs(BP.procs) do
        proc.overlay, proc.cdm, proc.cdmSeen, proc.auraUntil, proc.spellReady = false, false, false, nil, nil
    end
    wipe(boosted)
end

--------------------------------------------------
-- 2c. COOLDOWN RESETS
-- Both cooldown flags are never secret, so this works in instances too, where a cast's spell ID can be.
-- At each SPELL_UPDATE_COOLDOWN (the only time isOnGCD is right): the spell's own cooldown starting
-- is a cast; it ending well before its length is a reset, which lights the spell until it's cast
-- again or its length has passed.
--------------------------------------------------
local RS = { spells = {}, lit = {} }
PG.RS = RS
RS.EARLY = 0.6       -- an end this close to the full length is the cooldown running out, not a reset

function RS.Build()
    local old = {}
    for _, s in ipairs(RS.spells) do old[s.data] = s end
    wipe(RS.spells)
    for _, data in ipairs(COOLDOWN_RESETS[playerClass] or {}) do
        local s = old[data] or { data = data }
        s.name = SpellName(data.id) or data.name
        RS.spells[#RS.spells + 1] = s
    end
end

-- what the button shows: "own" (its own cooldown), "gcd" (only a global cooldown) or "none" (ready)
function RS.CooldownState(id)
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if not (ok and type(info) == "table") then return nil end
    if info.isActive ~= true then return "none" end
    return info.isOnGCD == true and "gcd" or "own"
end

-- A reset is judged only once the spell is ready again: a global cooldown longer than what was left of its own
-- one shows in its place, and that switch is no reset (Lightning Shield cast in Stormstrike's last second).
-- Ready well before its full length = reset; a reset during a global cooldown lights as that ends.
-- The game sends no event when a cooldown ends, on its own or by a reset during a global cooldown.
-- So while a cooldown runs, RS.POLL also asks every tenth of a second; a poll trusts only "none" (isActive
-- is read live, isOnGCD only holds at the event). And a cast whose old cooldown ran out unseen starts a new
-- one, so a reset early in the new cooldown is measured from the new cast.
RS.POLL = 0.1
function RS.Poll(on)
    if on and not RS.ticker then
        RS.ticker = C_Timer.NewTicker(RS.POLL, function() RS.OnCooldowns(true) end)
    elseif not on and RS.ticker then
        RS.ticker:Cancel()
        RS.ticker = nil
    end
end

function RS.OnCooldowns(polled)
    local now, changed, running = GetTime(), false, false
    for _, s in ipairs(RS.spells) do
        local state = RS.CooldownState(s.data.id)
        if polled and state ~= "none" then state = nil end
        if state then
            local since = s.startedAt and now - s.startedAt
            if state == "own" and (not s.running or (since and since >= s.data.cooldown)) then
                s.running, s.startedAt = true, now
                if RS.lit[s.name] then RS.lit[s.name] = nil; changed = true end
            elseif state == "none" and s.running then
                s.running = nil
                if s.startedAt and now - s.startedAt < s.data.cooldown - RS.EARLY then
                    local token = {}
                    RS.lit[s.name] = token
                    changed = true
                    C_Timer.After(s.data.cooldown, function()
                        if RS.lit[s.name] == token then RS.lit[s.name] = nil; ScheduleNow() end
                    end)
                end
            end
        end
        if s.running then running = true end
    end
    RS.Poll(running)
    if changed then ScheduleNow() end
end

function RS.Stop()
    RS.Poll(false)
    wipe(RS.lit)
    for _, s in ipairs(RS.spells) do s.running, s.startedAt = nil, nil end
end

--------------------------------------------------
-- 2d. FASTER CASTS: a proc that only shortens a cast, with no alert and a buff that stacks first
-- (Hot Streak on Forever: 3 stacks, each shortening Pyroblast; full is about half its cast, never 0). Lit while the
-- spell casts faster than a reference spell the proc leaves alone (Pyroblast under Fireball: usually 1.7-2x it,
-- full Hot Streak under 0.95x, 2 stacks still over 1.1x). Haste speeds both, so it never counts; both instant =
-- Presence of Mind. Nothing learned: a ratio against the highest ever seen stayed lit for the session after one
-- odd reading, and "instant only" never lit (Pyroblast is never instant on Forever). Cast
-- times are never secret. Checked on your auras changing, again just after (the new cast time can come a
-- moment after the aura event), after a cast and when your spells change.
--------------------------------------------------
local CT = { lit = {}, AGAIN = 0.2,
    SPELLS = { MAGE = { { id = 11366, name = "Pyroblast", ref = 133 } } } }   -- Hot Streak: Pyroblast vs Fireball
PG.CT = CT
function CT.CastTime(name)
    local ok, info = pcall(C_Spell.GetSpellInfo, name)
    if not (ok and type(info) == "table") or not Readable(info.castTime) then return nil end
    return info.castTime
end
-- true when what is lit changed
function CT.Check()
    local spells = CT.SPELLS[playerClass]
    if not spells then return false end
    local changed = false
    for _, data in ipairs(spells) do
        local name, ref = SpellName(data.id), SpellName(data.ref)
        local ct, rt = name and CT.CastTime(name), ref and CT.CastTime(ref)
        local on = false
        if ct and rt then on = rt > 0 and ct < rt end
        if name and (CT.lit[name] or false) ~= on then
            CT.lit[name] = on or nil
            changed = true
        end
    end
    return changed
end

--------------------------------------------------
-- 3. UPDATES
--------------------------------------------------
-- on a real cooldown (not just the global one). Both flags are always readable, but Blizzard only vouches
-- for isOnGCD during SPELL_UPDATE_COOLDOWN, so it's kept from there; isActive is read live
local function OnCooldown(id)
    local ok, info = pcall(C_Spell.GetSpellCooldown, id)
    if not (ok and type(info) == "table" and info.isActive) then return false end
    local gcd = onGCD[id]
    if gcd == nil then gcd = info.isOnGCD end
    return not gcd
end

local function NoteCooldowns()
    for id in pairs(cooldownIDs) do
        local ok, info = pcall(C_Spell.GetSpellCooldown, id)
        if ok and type(info) == "table" then onGCD[id] = info.isOnGCD or false end
    end
end

local function UpdateButton(button, enabled, game)
    if not enabled then
        if not game then HideGlow(button) return end
        local id, name = ButtonSpell(button)
        if id and flagged[name] then ShowGlow(button, true) else HideGlow(button) end
        return
    end
    local id, name, slot = ButtonSpell(button)
    if not id then HideGlow(button) return end
    -- not flagged, empowered or a reaction ability: no glow either way, so Blizzard's own isn't asked about
    if not (flagged[name] or boosted[name] or reactive[name] or RS.lit[name] or CT.lit[name]) then HideGlow(button) return end
    -- Blizzard already glows this exact rank
    local blizzard = button.SpellActivationAlert
    if blizzard and blizzard:IsShown() then HideGlow(button) return end

    if flagged[name] or boosted[name] or RS.lit[name] or CT.lit[name] then
        ShowGlow(button, true)
    elseif reactive[name] then
        cooldownIDs[id] = true
        if OnCooldown(id) then HideGlow(button) return end
        local ok, usable, short = pcall(C_ActionBar.IsUsableAction, slot)
        if not ok then HideGlow(button) return end
        if reactive[name] == "window" and canaccessvalue(usable) and canaccessvalue(short) and not usable and short then
            usable = true
        end
        if name == oneUseName and spentUntil > 0 then
            -- the window has closed: the next "usable" is a new one
            if GetTime() >= spentUntil or (canaccessvalue(usable) and not usable) then
                spentUntil = 0
            else
                HideGlow(button)
                return
            end
        end
        ShowGlow(button, usable)
    else
        HideGlow(button)
    end
end

local function UpdateAll()
    -- nothing flagged, empowered or reactive: every button ends dark, so no slot needs reading
    local enabled = Enabled() and (next(flagged) or next(boosted) or next(reactive) or next(RS.lit) or next(CT.lit)) ~= nil
    local game = not enabled and next(flagged) ~= nil and GameOnly()
    -- (nothing to light and no glow up: every button already ends dark)
    if not enabled and not game and next(PG.lit) == nil then return end
    -- (a button out of sight is skipped: its bar showing again asks for a pass, PG.ShownAgain)
    local AB = ns.ActionBars
    local dormant = AB and AB.Dormant
    for _, button in ipairs(buttons) do
        if not (dormant and dormant(button)) then UpdateButton(button, enabled, game) end
    end
end

function PG.ShownAgain() if ScheduleNow then ScheduleNow() end end

local function UpdateThrottled()
    pending = false
    UpdateAll()
end

local function UpdateNow()
    pendingNow = false
    UpdateAll()
end

-- usable, cooldown and target health events arrive in bursts: one pass per tenth of a second
local function Schedule()
    if pending then return end
    pending = true
    C_Timer.After(0.1, UpdateThrottled)
end

-- a proc lights on the next frame, once Blizzard's own glow has had its turn
function ScheduleNow()
    if pendingNow then return end
    pendingNow = true
    C_Timer.After(0, UpdateNow)
end

-- Faster Casts read again a moment after an aura change or a cast (one function, no closure each time)
-- (one timer at a time: a change while it runs makes it run once more)
function CT.Again()
    CT.waiting = false
    if CT.Check() then ScheduleNow() end
    if CT.more then CT.more = false CT.Later() end
end
function CT.Later()
    if not CT.SPELLS[playerClass] then return end
    if CT.waiting then CT.more = true return end
    CT.waiting = true
    C_Timer.After(CT.AGAIN, CT.Again)
end

local function IsOverlayed(id)
    local ok, on = pcall(C_SpellActivationOverlay.IsSpellOverlayed, id)
    if ok and Readable(on) then return on end
end

-- Asks the game what's flagged: none of the events arrive across a /reload or while switched off, and
-- one missed over a loading screen would leave a glow on
local function SyncFlagged()
    for name, id in pairs(flagged) do
        if IsOverlayed(id) == false then flagged[name] = nil end
    end
    for _, button in ipairs(buttons) do
        local id, name = ButtonSpell(button)
        if id and IsOverlayed(id) then flagged[name] = id end
    end
end

local function OnEvent(_, event, a1, a2, a3)
    if event == "UPDATE_SHAPESHIFT_FORM" and ns.FormRepeat() then return end   -- (the same form again: Shared.lua)
    -- a mouseover macro drawn again, the same spell in its slot: no glow changes (Shared.lua)
    if event == "ACTIONBAR_SLOT_CHANGED" and ns.MacroRedraw(a1) then return end
    if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE" then
        local name = SpellName(a1)
        if name then flagged[name] = event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" and a1 or nil end
        ScheduleNow()
        return
    end
    if event == "SPELL_ACTIVATION_OVERLAY_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_HIDE" then
        BP.OnOverlay(event, a1)
        return
    end
    if event == "UNIT_AURA" or event == "PLAYER_REGEN_ENABLED" then
        if event == "PLAYER_REGEN_ENABLED" then BP.Tick(false) end
        BP.ReadAuras()
        BP.ScheduleCDM()
        if CT.Check() then ScheduleNow() end
        CT.Later()
        return
    end
    if event == "PLAYER_REGEN_DISABLED" then
        BP.Tick(true)
        BP.ScheduleCDM()   -- buffs lock: the watched procs follow their icons now
        return
    end
    if event == "UNIT_SPELLCAST_SUCCEEDED" then
        BP.OnCast(a3)
        CT.Later()
        -- (a3 can be secret in instances: then the glow keeps to what the game says)
        if oneUseName and SpellName(a3) == oneUseName then
            spentUntil = GetTime() + ONE_USE_SECONDS
            ScheduleNow()
            C_Timer.After(ONE_USE_SECONDS + 0.05, Schedule)
        end
        return
    end
    if event == "UNIT_COMBAT" then
        if spentUntil > 0 and ((Readable(a2) and AVOIDED[a2]) or (Readable(a3) and a3 == "BLOCK")) then
            spentUntil = 0
            ScheduleNow()
        end
        return
    end
    if event == "SPELL_UPDATE_COOLDOWN" then
        NoteCooldowns()
        RS.OnCooldowns()
    elseif event == "ACTIONBAR_SLOT_CHANGED" and Readable(a1) and type(a1) == "number" and a1 > 0 then
        -- one slot changed: only its spell is read again (the GCD flags belong to spells, not slots)
        slotSpell[a1] = nil
    elseif event == "ACTIONBAR_SLOT_CHANGED" or event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
        wipe(slotSpell)
        wipe(cooldownIDs)
        wipe(onGCD)
        if event == "PLAYER_ENTERING_WORLD" then SyncFlagged() end
        if event == "SPELLS_CHANGED" or event == "PLAYER_ENTERING_WORLD" then
            BP.Build()
            RS.Build()
            BP.ReadAuras()
        end
        if event == "SPELLS_CHANGED" then CT.Check() end
    end
    Schedule()
end

local EVENTS = {
    "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
    "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR",
    "UPDATE_SHAPESHIFT_FORM", "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED",
}
-- only for classes with reaction abilities: they come in bursts (and a new target only changes those: an Execute
-- window, a reaction usable on this target)
local REACTIVE_EVENTS = {
    "ACTIONBAR_UPDATE_USABLE", "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_COOLDOWN", "SPELL_UPDATE_COOLDOWN",
    "PLAYER_TARGET_CHANGED",
}

--------------------------------------------------
-- 4. PUBLIC
--------------------------------------------------
-- every bar's buttons, by their names (Shared.lua)
local function CollectButtons()
    wipe(buttons)
    for _, prefix in ipairs(BAR_PREFIXES) do
        for i = 1, 12 do
            local button = _G[prefix .. i]
            if button then buttons[#buttons + 1] = button end
        end
    end
end

local function Setup()
    if events then return end
    CollectButtons()
    local _, class = UnitClass("player")
    playerClass = class
    for _, id in ipairs(REACTIVE_IDS[class] or {}) do
        local name = SpellName(id)
        if name then
            reactive[name] = PG.WINDOW[id] and "window" or true
            if id == ONE_USE_ID then oneUseName = name end
        end
    end
    BP.Build()
    RS.Build()
    events = CreateFrame("Frame")
    events:SetScript("OnEvent", OnEvent)
end

-- FlareUI's own bars were built after the list was made (a reload in a fight): it is made again from their names
function PG.Rescan()
    if events then CollectButtons() end
    PG:Refresh()
end

function PG:Refresh()
    if not events and not Enabled() and not GameOnly() then return end
    Setup()
    if GameOnly() then
        -- only the game's own glows: its show and hide, and what puts another spell under a button
        events:UnregisterAllEvents()
        BP.Stop()
        RS.Stop()
        wipe(CT.lit)
        for _, event in ipairs({ "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", "SPELL_ACTIVATION_OVERLAY_GLOW_HIDE",
            "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED", "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM",
            "PLAYER_ENTERING_WORLD", "SPELLS_CHANGED" }) do
            pcall(events.RegisterEvent, events, event)
        end
        SyncFlagged()
    elseif Enabled() then
        for _, event in ipairs(EVENTS) do pcall(events.RegisterEvent, events, event) end
        if #RS.spells > 0 then
            pcall(events.RegisterEvent, events, "SPELL_UPDATE_COOLDOWN")
        end
        if next(reactive) then
            for _, event in ipairs(REACTIVE_EVENTS) do pcall(events.RegisterEvent, events, event) end
            if TARGET_HEALTH_CLASSES[playerClass] then
                pcall(events.RegisterUnitEvent, events, "UNIT_HEALTH", "target")
            end
        end
        if oneUseName then
            pcall(events.RegisterUnitEvent, events, "UNIT_COMBAT", "player")
        end
        if oneUseName or #BP.procs > 0 then
            pcall(events.RegisterUnitEvent, events, "UNIT_SPELLCAST_SUCCEEDED", "player")
        end
        -- buff procs: the game's proc alert, your buffs, and the Cooldown Manager's icons
        if #BP.procs > 0 then
            pcall(events.RegisterEvent, events, "SPELL_ACTIVATION_OVERLAY_SHOW")
            pcall(events.RegisterEvent, events, "SPELL_ACTIVATION_OVERLAY_HIDE")
            pcall(events.RegisterEvent, events, "PLAYER_REGEN_ENABLED")
            pcall(events.RegisterEvent, events, "PLAYER_REGEN_DISABLED")
            pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player")
            BP.Start()
            BP.ReadAuras()
        end
        SyncFlagged()
    else
        events:UnregisterAllEvents()
        BP.Stop()
        RS.Stop()
        wipe(CT.lit)
        -- HIDE events are missed while off: a kept flag would glow on return
        wipe(flagged)
        wipe(slotSpell)
        wipe(cooldownIDs)
        wipe(onGCD)
        spentUntil = 0
    end
    UpdateAll()
end
