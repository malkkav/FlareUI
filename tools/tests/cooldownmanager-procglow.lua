-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Cooldown Manager Proc Glow (Modules/CooldownManager.lua + Modules/ProcGlow.lua):
-- Single proc-state engine driving Cooldown Manager icons for every class:
-- * Shaman: Maelstrom Weapon 5-stack saturation glow (Tracked Buffs / Tracked Bars)
--   and Improved Stormstrike reset glow (Essential)
-- * Warrior: reactive abilities (Overpower) including secret usable values & multi-rank name lookup
-- * Mage: cooldown-bearing buff procs (Wake of Fire -> Fire Blast in Essential) without glowing
--   non-stack Tracked Buff icons
local F = dofile("tools/tests/fixtures/doesitdie-frames.lua")
local SECRET = {}
local NAMES = {
    [408505] = "Maelstrom Weapon",
    [403] = "Lightning Bolt",
    [324] = "Lightning Shield",
    [17364] = "Stormstrike",
    [7384] = "Overpower",
    [24275] = "Hammer of Wrath",
    [11078] = "Wake of Fire",
    [2136] = "Fire Blast",
}

local function setup(class, slots, opts)
    opts = opts or {}
    local now, timers, watchFrames, glows = 0, {}, {}, {}
    local state = {
        combat = false, locked = false, auras = {}, cvarOn = true, editMode = false,
        spellInfo = { ["Lightning Bolt"] = { castTime = 2000 } },
        spellCost = { ["Lightning Bolt"] = { { type = 0, cost = 200 } } },
        cooldowns = {}, usable = {}, actionUsable = {}, overlay = {}, cdmInfo = {},
        cdmLookups = 0,
    }
    local env = setmetatable({}, { __index = _G })
    env._G = env
    function env.wipe(t) for key in pairs(t) do t[key] = nil end end
    function env.issecretvalue(v) return v == SECRET end
    function env.canaccessvalue(v) return v ~= SECRET end
    function env.GetTime() return now end
    function env.InCombatLockdown() return state.combat end
    function env.GetCVarBool(key) return key == "cooldownViewerEnabled" and state.cvarOn end
    env.EditModeManagerFrame = { IsEditModeActive = function() return state.editMode end }
    function env.UnitClass() return class, class end
    function env.GetActionInfo(slot)
        local action = slots and slots[slot]
        if action then return unpack(action) end
    end
    function env.hooksecurefunc(object, method, hook)
        local original = object[method]
        object[method] = function(...)
            original(...)
            hook(...)
        end
    end
    function env.CreateFrame(kind, _, parent, template)
        local frame = F.frame(kind, parent)
        if template == "ActionButtonSpellAlertTemplate" then
            frame:Hide()
            local function anim()
                return {
                    Play = function(self) self.playing = true end,
                    Stop = function(self) self.playing = false end,
                }
            end
            frame.ProcStartAnim = anim()
            frame.ProcLoop = anim()
            local origSetSize = frame.SetSize
            frame.sizeCalls = 0
            function frame:SetSize(w, h)
                self.sizeCalls = self.sizeCalls + 1
                return origSetSize(self, w, h)
            end
            function frame:SetAlphaFromBoolean(value, on, off)
                assert(value == SECRET and on == 1 and off == 0)
                state.secretAlpha = true
            end
            glows[parent] = frame
        elseif not parent then
            watchFrames[#watchFrames + 1] = frame
        end
        return frame
    end
    local function timer(delay, fn, repeating)
        local entry = { due = now + delay, delay = delay, fn = fn, repeating = repeating }
        function entry:Cancel() self.cancelled = true end
        timers[#timers + 1] = entry
        return entry
    end
    env.C_Timer = {
        After = timer, NewTimer = timer,
        NewTicker = function(delay, fn) return timer(delay, fn, true) end,
    }
    env.C_Spell = {
        GetSpellName = function(id) return NAMES[id] end,
        GetSpellInfo = function(q) return state.spellInfo[q] end,
        GetSpellPowerCost = function(q) return state.spellCost[q] end,
        GetSpellCooldown = function(id) return state.cooldowns[id] end,
        IsSpellUsable = function(q) return state.usable[q] end,
    }
    env.C_ActionBar = { IsUsableAction = function(slot) return state.actionUsable[slot] end }
    env.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id) return state.auras[id] end,
        GetAuraDataBySpellName = function(_, name) return state.auras[name] end,
    }
    env.C_Secrets = { ShouldAurasBeSecret = function() return state.locked end }
    env.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return state.overlay[id] or false end }
    env.C_CooldownViewer = {
        GetCooldownViewerCooldownInfo = function(id)
            state.cdmLookups = state.cdmLookups + 1
            return state.cdmInfo[id]
        end,
    }
    env.EventUtil = { ContinueOnAddOnLoaded = function(_, cb) cb() end }
    env.C_AddOns = { IsAddOnLoaded = function() return true end }

    local buttons = {}
    for slot = 1, #(slots or {}) do
        local button = F.frame("CheckButton")
        button.action = slot
        function button:GetSize() return self:GetWidth(), self:GetHeight() end
        button:SetSize(40, 40)
        buttons[slot], env["ActionButton" .. slot] = button, button
    end

    local function Viewer(items)
        local viewer = F.frame("Frame")
        viewer:SetSize(200, 50)
        viewer.itemFramePool = {
            EnumerateActive = function()
                local i = 0
                return function() i = i + 1; return items[i] end
            end,
        }
        function viewer:OnAcquireItemFrame() end
        function viewer:RefreshData() end
        function viewer:UpdateShownState() end
        return viewer
    end
    local function Item(cfg)
        local item = F.frame("Frame")
        item:SetSize(cfg.w or 50, cfg.h or 50)
        item.cooldownInfo = cfg.info
        item.cooldownID = cfg.cid
        item.isActive = cfg.isActive
        item.auraInstanceID = cfg.inst
        function item:UpdateShownState() end
        function item:ResetCooldownData() end
        function item:GetScale() return 1 end
        if cfg.bar then
            item.Icon = F.frame("Frame", item)
            item.Icon:SetSize(cfg.iconSize or 30, cfg.iconSize or 30)
            item.Bar = F.frame("StatusBar", item)
        end
        return item
    end

    local buffItems, barItems, essItems = {}, {}, {}
    if opts.setupItems then opts.setupItems(Item, state, buffItems, barItems, essItems) end
    env.BuffIconCooldownViewer = Viewer(buffItems)
    env.BuffBarCooldownViewer = Viewer(barItems)
    env.EssentialCooldownViewer = Viewer(essItems)
    env.UtilityCooldownViewer = Viewer({})

    local abDb = { enabled = true, procGlow = opts.abProcGlow or false }
    local cmDb = { enabled = true, movedFromAuras = true, procGlow = opts.cmProcGlow ~= false }
    local ns = { modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }) }
    setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)
    setfenv(assert(loadfile("Modules/ProcGlow.lua")), env)("FlareUI", ns)
    setfenv(assert(loadfile("Modules/CooldownManager.lua")), env)("FlareUI", ns)
    ns.IsGamepadUI = function() return false end
    ns.db = { profile = { actionbars = abDb, cooldownmanager = cmDb } }
    ns.CooldownManager:Init()

    local function advance(seconds)
        local finish = now + seconds
        while true do
            local first
            for _, entry in ipairs(timers) do
                if not entry.cancelled and entry.due <= finish and (not first or entry.due < first.due) then
                    first = entry
                end
            end
            if not first then break end
            now = first.due
            if first.repeating then first.due = now + first.delay else first:Cancel() end
            first.fn()
        end
        now = finish
    end
    local pgFrame
    local function pgWatch()
        if pgFrame then return pgFrame end
        for _, f in ipairs(watchFrames) do
            if F.state[f].events.SPELLS_CHANGED then pgFrame = f; return f end
        end
    end
    local function send(event, ...)
        local f = pgWatch()
        assert(f, "ProcGlow event frame was not created")
        local fstate = F.state[f]
        assert(fstate.events[event], "event not registered: " .. event)
        fstate.scripts.OnEvent(f, event, ...)
    end
    local function glowing(target)
        local g = glows[target]
        return g and g:IsShown() or false
    end
    local function tickers()
        local n = 0
        for _, entry in ipairs(timers) do if entry.repeating and not entry.cancelled then n = n + 1 end end
        return n
    end
    local function cvarWatch()
        for _, f in ipairs(watchFrames) do
            if F.state[f].events.CVAR_UPDATE then return f end
        end
    end
    local function setBlizzardCDM(on)
        state.cvarOn = on
        local f = cvarWatch()
        assert(f, "CVAR_UPDATE watch frame not found")
        F.state[f].scripts.OnEvent(f, "CVAR_UPDATE", "cooldownViewerEnabled")
    end

    return {
        env = env, ns = ns, abDb = abDb, cmDb = cmDb, state = state, glows = glows,
        buttons = buttons, buffItems = buffItems, barItems = barItems, essItems = essItems,
        advance = advance, send = send, glowing = glowing, tickers = tickers, pgWatch = pgWatch,
        setBlizzardCDM = setBlizzardCDM,
    }
end

-- Shaman: Maelstrom Weapon 5-stack glow (Tracked Buffs / Tracked Bars) + Stormstrike reset glow (Essential)
do
    local buffMW, buffOther, barMW, essSS
    local t = setup("SHAMAN", { { "spell", 403 } }, {
        abProcGlow = false,
        setupItems = function(Item, state, buffs, bars, ess)
            buffMW = Item({ cid = 10, isActive = true })
            state.cdmInfo[10] = { spellID = 408505, linkedSpellIDs = {} }
            buffOther = Item({ info = { spellID = 324 }, isActive = true })
            barMW = Item({ info = { spellID = 408505 }, isActive = true, bar = true })
            -- Essential Stormstrike resolved via cooldownID fallback (exercises PG_UI.infoCache)
            essSS = Item({ cid = 20 })
            state.cdmInfo[20] = { spellID = 17364 }
            buffs[1], buffs[2] = buffMW, buffOther
            bars[1] = barMW
            ess[1] = essSS
        end,
    })
    t.advance(0)
    -- Action-bar-only events are NOT registered when Action Bars Proc Glow is off
    assert(not F.state[t.pgWatch()].events.ACTIONBAR_SLOT_CHANGED,
        "action-bar events stay unregistered while only CDM Proc Glow is on")

    -- Out of combat: 1-4 stacks stay dark
    t.state.auras[408505] = { expirationTime = 30 }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.glowing(buffMW) and not t.glowing(barMW.Icon) and not t.glowing(essSS), "4 stacks stay dark")

    -- Out of combat: 5 stacks (free + instant) glow Tracked Buffs & Tracked Bars while Action Bar stays dark
    t.state.spellInfo["Lightning Bolt"] = { castTime = 0 }
    t.state.spellCost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.glowing(buffMW), "Tracked Buffs Maelstrom Weapon glows at 5 stacks")
    assert(t.glowing(barMW.Icon), "Tracked Bars Maelstrom Weapon icon glows at 5 stacks")
    assert(not t.glowing(buffOther) and not t.glowing(essSS), "unrelated icons stay dark")
    assert(not t.glowing(t.buttons[1]), "Action Bar button stays dark while Action Bars Proc Glow is off")
    assert(t.glows[buffMW]:GetWidth() == 70 and t.glows[buffMW]:GetHeight() == 70, "glow scales to icon")
    assert(t.glows[barMW.Icon]:GetWidth() == 42, "bar glow scales to 30px bar icon")
    local sizesBefore = t.glows[buffMW].sizeCalls
    local lookupsBefore = t.state.cdmLookups
    t.ns.CooldownManager.UpdateProcGlows()
    assert(t.glows[buffMW].sizeCalls == sizesBefore, "unchanged glow size is not re-laid out")
    assert(t.state.cdmLookups == lookupsBefore, "cooldownID fallback info is cached across updates")

    -- Tracked Bar in NameOnly mode (hidden Icon) hides the glow; secret icon width on an already-sized
    -- icon keeps its cached dimensions, while an unsized secret Tracked Bar icon falls back to 30px
    barMW.Icon:Hide()
    t.ns.CooldownManager.UpdateProcGlows()
    assert(not t.glowing(barMW.Icon), "hidden Tracked Bar icon (NameOnly) does not glow")
    barMW.Icon:Show()
    barMW.Icon:SetSize(SECRET, SECRET)
    t.ns.CooldownManager.UpdateProcGlows()
    assert(t.glowing(barMW.Icon) and t.glows[barMW.Icon]:GetWidth() == 42,
        "secret Tracked Bar icon width keeps cached 30 * 1.4 = 42")
    barMW.Icon:SetSize(30, 30)

    -- Hidden viewer (e.g. Visibility = In Combat) stops glows immediately
    t.env.BuffIconCooldownViewer:Hide()
    t.env.BuffIconCooldownViewer:UpdateShownState()
    assert(not t.glowing(buffMW), "hidden viewer hides its glows")
    t.env.BuffIconCooldownViewer:Show()
    t.env.BuffIconCooldownViewer:UpdateShownState()
    assert(t.glowing(buffMW), "re-shown viewer restores its glows")

    -- Pool ReleaseAll (ResetCooldownData) clears glows on released frames
    buffMW:ResetCooldownData()
    assert(not t.glowing(buffMW), "ResetCooldownData clears glow on released pooled frame")
    t.ns.CooldownManager.UpdateProcGlows()
    assert(t.glowing(buffMW), "active frame restores glow")

    -- Rectangle Icon Shape resizes glow to match, and keeps rectangular size if width becomes secret
    buffMW.Icon = { SetTexCoord = function() end }
    t.cmDb.shape = { buffs = "rect" }
    t.ns.CooldownManager:Refresh()
    assert(buffMW:GetHeight() == 37.5 and t.glows[buffMW]:GetWidth() == 70 and t.glows[buffMW]:GetHeight() == 52.5,
        "glow follows rectangular Icon Shape")
    buffMW:SetSize(SECRET, SECRET)
    t.ns.CooldownManager.UpdateProcGlows()
    assert(t.glows[buffMW]:GetWidth() == 70 and t.glows[buffMW]:GetHeight() == 52.5,
        "secret icon size does not clobber cached rectangular glow size")
    buffMW:SetSize(50, 37.5)

    -- In combat (auras locked): single combat ticker runs, stacks read via Lightning Bolt castTime + cost
    t.state.combat, t.state.locked = true, true
    t.state.spellInfo["Lightning Bolt"] = { castTime = 400 }
    t.state.spellCost["Lightning Bolt"] = { { type = 0, cost = 40 } }
    t.send("PLAYER_REGEN_DISABLED")
    t.advance(0)
    assert(t.tickers() == 1, "one shared combat safety ticker")
    assert(not t.glowing(buffMW), "4 stacks in combat stay dark")

    -- Nature's Swiftness (instant, still costs mana) stays dark
    t.state.spellInfo["Lightning Bolt"] = { castTime = 0 }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.glowing(buffMW), "Nature's Swiftness without free cost stays dark")

    -- 5 stacks in combat (free + instant) glows, even with a secret auraInstanceID
    buffMW.isActive, buffMW.auraInstanceID = nil, SECRET
    t.state.spellCost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.glowing(buffMW) and t.glowing(barMW.Icon), "5 stacks in combat glows")

    -- Inactive buff icon (false OR nil isActive with no auraInstanceID) stays dark
    buffMW.isActive = false
    buffMW:UpdateShownState()
    assert(not t.glowing(buffMW), "inactive buff icon does not glow")
    buffMW.isActive, buffMW.auraInstanceID = nil, nil
    buffMW:UpdateShownState()
    assert(not t.glowing(buffMW), "placeholder buff slot with nil isActive and nil auraInstanceID fails closed")
    buffMW.isActive = true
    buffMW:UpdateShownState()
    assert(t.glowing(buffMW), "active buff icon glows again")

    -- Edit Mode suppresses combat proc glows on sample icons
    t.state.editMode = true
    t.ns.CooldownManager:Refresh()
    assert(not t.glowing(buffMW) and not t.glowing(barMW.Icon), "Edit Mode hides proc glows")
    t.state.editMode = false
    t.ns.CooldownManager:Refresh()
    assert(t.glowing(buffMW) and t.glowing(barMW.Icon), "leaving Edit Mode restores proc glows")

    -- Casting Lightning Bolt clears glow
    t.state.spellInfo["Lightning Bolt"] = { castTime = 2000 }
    t.state.spellCost["Lightning Bolt"] = { { type = 0, cost = 200 } }
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 403)
    t.advance(0)
    assert(not t.glowing(buffMW) and not t.glowing(barMW.Icon), "casting Lightning Bolt clears glow")

    -- Improved Stormstrike cooldown reset glows Stormstrike in EssentialCooldownViewer
    t.state.cooldowns[17364] = { isActive = true, isOnGCD = false }
    t.send("SPELL_UPDATE_COOLDOWN")
    t.advance(2)
    t.state.cooldowns[17364] = { isActive = false }
    t.send("SPELL_UPDATE_COOLDOWN")
    t.advance(0)
    assert(t.glowing(essSS), "Stormstrike reset glows in EssentialCooldownViewer")

    -- Blizzard's own SpellActivationAlert wins on Essential/Utility icons (and a secret IsShown never throws)
    essSS.SpellActivationAlert = F.frame("Frame")
    t.env.EssentialCooldownViewer:RefreshData()
    assert(not t.glowing(essSS), "no double glow when Blizzard alert is shown (via RefreshData)")
    local origAlertShown = essSS.SpellActivationAlert.IsShown
    essSS.SpellActivationAlert.IsShown = function() return SECRET end
    t.env.EssentialCooldownViewer:RefreshData()
    assert(t.glowing(essSS), "secret SpellActivationAlert:IsShown() is ignored safely without branching")
    essSS.SpellActivationAlert.IsShown = origAlertShown
    essSS.SpellActivationAlert:Hide()
    t.env.EssentialCooldownViewer:RefreshData()
    assert(t.glowing(essSS), "glow returns once Blizzard alert hides")

    -- Leaving combat stops the combat safety ticker
    t.state.combat, t.state.locked = false, false
    t.state.auras[408505] = { expirationTime = 30 }
    t.state.spellInfo["Lightning Bolt"] = { castTime = 0 }
    t.state.spellCost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("PLAYER_REGEN_ENABLED")
    t.advance(0)
    assert(t.tickers() == 0 and t.glowing(buffMW), "leaving combat stops ticker while keeping 5-stack glow")

    -- Pooled frame reused for another buff clears its glow
    buffMW.cooldownID, buffMW.cooldownInfo = nil, { spellID = 324 }
    t.env.BuffIconCooldownViewer:OnAcquireItemFrame(buffMW)
    assert(not t.glowing(buffMW), "reused pooled frame clears glow")

    -- Turning Action Bars Proc Glow off while CDM stays on clears slotSpell so bar edits aren't stale
    local slots = { { "spell", 403 } }
    t.env.GetActionInfo = function(slot) local a = slots[slot]; if a then return unpack(a) end end
    t.abDb.procGlow = true
    t.ns.ProcGlow:Refresh()
    t.advance(0)
    assert(t.glowing(t.buttons[1]) and t.glowing(barMW.Icon), "both Action Bars and CDM glow together")
    assert(F.state[t.pgWatch()].events.ACTIONBAR_SLOT_CHANGED, "Action Bars Proc Glow registers bar events")
    t.abDb.procGlow = false
    t.ns.ProcGlow:Refresh()
    slots[1] = { "spell", 324 } -- slot changed while Action Bars Proc Glow was off (no BAR_EVENTS)
    t.abDb.procGlow = true
    t.ns.ProcGlow:Refresh()
    assert(not t.glowing(t.buttons[1]), "re-enabling Action Bars Proc Glow refreshes slotSpell instead of using stale cache")
    slots[1] = { "spell", 403 }
    t.send("ACTIONBAR_SLOT_CHANGED", 1)
    t.advance(0.1)
    assert(t.glowing(t.buttons[1]), "restored Lightning Bolt slot glows again")
    t.cmDb.procGlow = false
    t.ns.CooldownManager:Refresh()
    t.advance(0)
    assert(t.glowing(t.buttons[1]) and not t.glowing(barMW.Icon),
        "turning CDM Proc Glow off hides only CDM glows while Action Bars stays on")

    -- Turning both OFF unregisters ProcGlow events cleanly
    t.abDb.procGlow = false
    t.ns.ProcGlow:Refresh()
    assert(not t.glowing(t.buttons[1]) and not next(F.state[t.pgWatch()].events),
        "both off unregisters ProcGlow events")

    -- Turning Blizzard's Cooldown Manager CVar off stops ProcGlow cleanly; disabling module cleans up too
    t.cmDb.procGlow = true
    t.ns.CooldownManager:Refresh()
    t.advance(0)
    assert(t.glowing(barMW.Icon), "CDM glow active before CVar toggle")
    t.setBlizzardCDM(false)
    assert(not t.glowing(barMW.Icon) and not next(F.state[t.pgWatch()].events),
        "disabling Blizzard CDM CVar hides glows and unregisters ProcGlow")
    t.setBlizzardCDM(true)
    t.advance(0)
    assert(t.glowing(barMW.Icon), "re-enabling Blizzard CDM CVar restores CDM Proc Glow")
    t.cmDb.enabled = false
    t.ns.CooldownManager:Refresh()
    assert(not t.glowing(barMW.Icon) and not next(F.state[t.pgWatch()].events),
        "disabling Cooldown Manager module hides glows and stops ProcGlow")
end

-- Warrior: reactive abilities in EssentialCooldownViewer (name lookup + secret usable)
do
    local essOP
    local t = setup("WARRIOR", nil, {
        setupItems = function(Item, _, _, _, ess)
            essOP = Item({ info = { spellID = 7384 } })
            ess[1] = essOP
        end,
    })
    -- Multi-rank reactive check queries by spell name first (highest trained rank)
    t.state.usable["Overpower"] = true
    t.state.usable[7384] = false
    t.send("SPELL_UPDATE_USABLE")
    t.advance(0.1)
    assert(t.glowing(essOP), "usable Overpower (resolved by name) glows in EssentialCooldownViewer")
    t.state.cooldowns[7384] = { isActive = true, isOnGCD = false }
    t.send("SPELL_UPDATE_COOLDOWN")
    t.advance(0.1)
    assert(not t.glowing(essOP), "Overpower on cooldown hides glow")
    t.state.cooldowns[7384] = nil
    -- Name lookup returning readable nil falls back to spell ID lookup
    t.state.usable["Overpower"] = nil
    t.state.usable[7384] = true
    t.send("SPELL_UPDATE_USABLE")
    t.advance(0.1)
    assert(t.glowing(essOP), "nil name lookup falls back to spell ID lookup")
    -- Hide glow again before secret usable transition so ProcLoop starts fresh
    t.state.usable[7384] = false
    t.send("SPELL_UPDATE_USABLE")
    t.advance(0.1)
    assert(not t.glowing(essOP), "unusable Overpower hides glow")
    -- Secret usable from name lookup must never be compared to nil or fall back to ID lookup
    local origIsUsable = t.env.C_Spell.IsSpellUsable
    local idCalls = 0
    t.env.C_Spell.IsSpellUsable = function(q)
        if q == 7384 then idCalls = idCalls + 1 end
        return origIsUsable(q)
    end
    t.state.usable["Overpower"] = SECRET
    t.state.usable[7384] = false
    t.state.secretAlpha = false
    t.send("SPELL_UPDATE_USABLE")
    t.advance(0.1)
    assert(idCalls == 0, "secret usable from name lookup must not trigger nil-check fallback to spell ID")
    assert(t.glowing(essOP) and t.state.secretAlpha and t.glows[essOP].ProcLoop.playing,
        "secret usable passes unread to SetAlphaFromBoolean on CDM icons")
end

-- CDM-only consumer (Action Bars Proc Glow off): already-active overlay syncs on reload / refresh
do
    local essSS
    local t = setup("SHAMAN", nil, {
        abProcGlow = false,
        cmProcGlow = true,
        setupItems = function(Item, state, _, _, ess)
            essSS = Item({ info = { spellID = 17364 } })
            ess[1] = essSS
            -- Simulate reload with an activation overlay already active (no GLOW_SHOW event replayed)
            state.overlay[17364] = true
        end,
    })
    assert(t.glowing(essSS), "CDM-only consumer syncs already-active overlay on init/reload")
    assert(not F.state[t.pgWatch()].events.ACTIONBAR_SLOT_CHANGED,
        "CDM-only overlay sync does not enable action bar event listeners")
    -- Clearing overlay on PLAYER_ENTERING_WORLD removes stale glow
    t.state.overlay[17364] = false
    t.send("PLAYER_ENTERING_WORLD")
    t.advance(0.1)
    assert(not t.glowing(essSS), "cleared overlay hides CDM icon after PLAYER_ENTERING_WORLD sync")
    -- Re-activating overlay before PLAYER_ENTERING_WORLD lights it up again without GLOW_SHOW
    t.state.overlay[17364] = true
    t.send("PLAYER_ENTERING_WORLD")
    t.advance(0.1)
    assert(t.glowing(essSS), "PLAYER_ENTERING_WORLD re-syncs active overlay for CDM-only consumer")
end

-- Late-populated CDM item (acquired empty, spell populated in RefreshData after init & PEW)
do
    local makeItem, essList
    local t = setup("SHAMAN", nil, {
        abProcGlow = false,
        cmProcGlow = true,
        setupItems = function(Item, state, _, _, ess)
            makeItem, essList = Item, ess
            state.overlay[17364] = true
        end,
    })
    -- Initial refresh & PLAYER_ENTERING_WORLD saw zero CDM items
    t.send("PLAYER_ENTERING_WORLD")
    t.advance(0.1)
    -- Blizzard acquires an empty item frame first, then populates cooldownInfo in RefreshData
    local lateItem = makeItem({})
    essList[1] = lateItem
    t.env.EssentialCooldownViewer:OnAcquireItemFrame(lateItem)
    assert(not t.glowing(lateItem), "empty acquired item does not glow before spell data arrives")
    lateItem.cooldownInfo = { spellID = 17364 }
    t.env.EssentialCooldownViewer:RefreshData()
    assert(t.glowing(lateItem), "RefreshData re-syncs already-active overlay for late-populated CDM item")
    -- Overlay hide clears the synced flag cleanly
    t.state.overlay[17364] = false
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 17364)
    t.advance(0)
    assert(not t.glowing(lateItem), "GLOW_HIDE clears late-synced CDM overlay")
end

-- Mage: cooldown-bearing buff procs light the empowered spell (Fire Blast), not the non-stack buff icon
do
    local buffWoF, essFB
    local t = setup("MAGE", nil, {
        setupItems = function(Item, _, buffs, _, ess)
            buffWoF = Item({ info = { spellID = 11078 }, isActive = true })
            essFB = Item({ info = { spellID = 2136 } })
            buffs[1], ess[1] = buffWoF, essFB
        end,
    })
    t.state.auras[11078] = { expirationTime = 20 }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.glowing(essFB) and not t.glowing(buffWoF),
        "Wake of Fire lights Fire Blast without glowing the non-stack buff icon")
end

print("PASS: Cooldown Manager Proc Glow across classes, stacks, resets, pools and secret values")
