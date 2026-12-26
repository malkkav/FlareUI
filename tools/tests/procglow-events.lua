-- Run from the repository root with LuaJIT.
local F = dofile("tools/tests/fixtures/doesitdie-frames.lua")
local SECRET = {}
local names = {
    [6572] = "Revenge", [6573] = "Revenge",
    [30455] = "Ice Lance", [400669] = "Fingers of Frost",
    [5143] = "Arcane Missiles", [400588] = "Missile Barrage",
    [17364] = "Stormstrike",
    [403] = "Lightning Bolt", [408505] = "Maelstrom Weapon",
    [11366] = "Pyroblast", [133] = "Fireball",
}

local function setup(class, slots)
    local now, timers, events = 0, {}
    local facts = { auras = {}, locked = false, flagged = {}, cooldowns = {}, usable = {}, short = {}, reads = {}, spellInfo = {}, spellCost = {} }
    local buttons = {}
    local env = setmetatable({}, { __index = _G })
    env._G = env
    function env.wipe(t)
        for key in pairs(t) do t[key] = nil end
    end
    function env.canaccessvalue(value) return value ~= SECRET end
    function env.GetTime() return now end
    function env.InCombatLockdown() return facts.combat or false end
    function env.GetCVarBool(key) return key == "cooldownViewerEnabled" end
    function env.UnitClass() return class, class end
    function env.GetActionInfo(slot)
        facts.reads[slot] = (facts.reads[slot] or 0) + 1
        local action = slots[slot]
        if action then return unpack(action) end
    end
    function env.CreateFrame(kind, _, parent, template)
        local frame = F.frame(kind, parent)
        if template == "ActionButtonSpellAlertTemplate" then
            frame:Hide()
            local function animation()
                return {
                    Play = function(self) self.playing = true end,
                    Stop = function(self) self.playing = false end,
                }
            end
            frame.ProcStartAnim = animation()
            frame.ProcLoop = animation()
            function frame:SetAlphaFromBoolean(value, on, off)
                assert(value == SECRET and on == 1 and off == 0)
                facts.secretAlpha = true
            end
        else
            assert(not events)
            events = frame
        end
        return frame
    end
    env.C_Spell = {
        GetSpellName = function(id) return names[id] end,
        GetSpellCooldown = function(id) return facts.cooldowns[id] end,
        GetSpellInfo = function(query) return facts.spellInfo[query] end,
        GetSpellPowerCost = function(query) return facts.spellCost[query] end,
    }
    env.C_ActionBar = { IsUsableAction = function(slot) return facts.usable[slot], facts.short[slot] end }
    env.C_Secrets = { ShouldAurasBeSecret = function() return facts.locked end }
    env.C_SpellActivationOverlay = { IsSpellOverlayed = function(id) return facts.flagged[id] or false end }
    env.C_UnitAuras = {
        GetPlayerAuraBySpellID = function(id) return facts.auras[id] end,
        GetAuraDataBySpellName = function(_, name) return facts.auras[name] end,
    }
    local function timer(delay, callback, repeating)
        local entry = { due = now + delay, delay = delay, fn = callback, repeating = repeating }
        function entry:Cancel() self.cancelled = true end
        timers[#timers + 1] = entry
        return entry
    end
    env.C_Timer = {
        After = timer, NewTimer = timer,
        NewTicker = function(delay, callback) return timer(delay, callback, true) end,
    }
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
    for slot = 1, #slots + 1 do
        local button = F.frame("CheckButton")
        button.action = slot
        function button:GetSize() return self:GetWidth(), self:GetHeight() end
        button:SetSize(40, 40)
        buttons[slot], env["ActionButton" .. slot] = button, button
    end
    local db = { enabled = true, procGlow = false }
    local ns = { db = { profile = { actionbars = db } } }
    setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)   -- (the shared bar list and spell lookups)
    setfenv(assert(loadfile("Modules/ProcGlow.lua")), env)("FlareUI", ns)
    ns.ProcGlow:Refresh()
    assert(not events, "a disabled feature should not create its event driver")
    local function enable(on)
        db.procGlow = on
        ns.ProcGlow:Refresh()
        advance(0)
    end
    local function send(event, ...)
        local state = F.state[events]
        assert(state.events[event], "event not registered: " .. event)
        state.scripts.OnEvent(events, event, ...)
    end
    local function shown(slot)
        local glow = buttons[slot].FlareUI_ProcGlow
        return glow and glow:IsShown() or false
    end
    return {
        facts = facts, env = env, buttons = buttons, enable = enable, advance = advance, ns = ns,
        send = send, shown = shown, registered = function(key) return F.state[events].events[key] end,
        timers = timers,
        tickers = function()
            local n = 0
            for _, entry in ipairs(timers) do if entry.repeating and not entry.cancelled then n = n + 1 end end
            return n
        end,
    }
end

local function revenge()
    local kind = { { "spell", 6573 }, { "macro", 6573, "spell" }, { "item", 42 } }
    local t = setup("WARRIOR", kind)
    -- each glow that lights asks for Rumble on Procs (GamepadMode.lua throttles it)
    local rumbles = 0
    t.ns.ProcRumble = function() rumbles = rumbles + 1 end
    t.facts.usable[1], t.facts.usable[2] = true, true
    t.enable(true)
    assert(t.registered("UNIT_HEALTH")[1] == "target" and t.registered("UNIT_COMBAT")[1] == "player")
    assert(t.shown(1) and t.shown(2) and not t.shown(3) and not t.shown(4))
    assert(rumbles == 2, "a lit glow asks for a rumble")
    local glow = t.buttons[1].FlareUI_ProcGlow
    assert(glow:GetWidth() == 56 and glow.ProcStartAnim.playing)

    -- A cast consumes the usable window. Avoiding another hit reopens it.
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 6572)
    t.advance(0)
    assert(not t.shown(1) and not t.shown(2) and not glow.ProcStartAnim.playing)
    t.send("UNIT_COMBAT", "player", "WOUND", "BLOCK")
    t.advance(0)
    assert(t.shown(1) and t.shown(2))

    -- A GCD should still allow the glow. A real cooldown should suppress it.
    t.facts.cooldowns[6573] = { isActive = true, isOnGCD = true }
    t.send("SPELL_UPDATE_COOLDOWN")
    t.advance(0.1)
    assert(t.shown(1) and t.shown(2))
    t.facts.cooldowns[6573].isOnGCD = false
    t.send("SPELL_UPDATE_COOLDOWN")
    t.advance(0.1)
    assert(not t.shown(1) and not t.shown(2))

    t.facts.cooldowns[6573] = nil
    t.facts.usable[1] = SECRET
    local reads = t.facts.reads[2]
    kind[2] = { "macro", 42, "item" }
    local before = rumbles
    for _ = 1, 8 do t.send("ACTIONBAR_UPDATE_USABLE") end
    t.advance(0.1)
    assert(t.shown(1) and t.facts.secretAlpha and glow.ProcLoop.playing)
    assert(rumbles == before, "a secret usable may be dark: no rumble")
    assert(not t.shown(2) and t.facts.reads[2] == reads + 1, "macros refresh, including after a burst of usable events")

    -- A flag by spell name lights all ranks. Blizzard's own visible alert wins on its button.
    t.facts.usable[1] = false
    t.buttons[1].SpellActivationAlert = F.frame("Frame")
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 6572)
    t.advance(0)
    assert(not t.shown(1))
    t.buttons[1].SpellActivationAlert:Hide()
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 6572)
    t.advance(0)
    assert(t.shown(1))
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 6572)
    t.advance(0)
    assert(not t.shown(1))

    kind[3] = { "spell", 6572 }
    t.facts.usable[3] = true
    t.send("ACTIONBAR_SLOT_CHANGED", 3)
    t.advance(0.1)
    assert(t.shown(3), "a slot change must evict its cached item")
    -- a short window stays lit while only rage is short; out of the window it goes dark
    t.facts.usable[3], t.facts.short[3] = false, true
    t.send("ACTIONBAR_UPDATE_USABLE")
    t.advance(0.1)
    assert(t.shown(3), "Revenge short of rage stays lit")
    t.facts.short[3] = false
    t.send("ACTIONBAR_UPDATE_USABLE")
    t.advance(0.1)
    assert(not t.shown(3), "the window closed")
    t.enable(false)
    assert(not t.shown(3) and not t.registered("UNIT_COMBAT"))
end

-- Hot Streak: Pyroblast lights while it casts faster than Fireball (Forever: 3 stacks, full about half the cast, never
-- instant; d3rburn3r 12-21: 7.3.15 waited for instant and never lit)
local function hotStreak()
    local t = setup("MAGE", { { "spell", 11366 } })
    local info = t.facts.spellInfo
    info.Pyroblast, info.Fireball = { castTime = 6000 }, { castTime = 3500 }
    t.enable(true)
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(not t.shown(1), "usual speed: dark")
    info.Pyroblast.castTime, info.Fireball.castTime = 4500, 2625   -- (haste speeds both)
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(not t.shown(1), "haste is no proc")
    info.Pyroblast.castTime = 2970   -- (2 stacks, with the haste above)
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(not t.shown(1), "2 stacks: still slower than Fireball, dark")
    info.Pyroblast.castTime = 2070   -- (full Hot Streak, with the haste above)
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(t.shown(1), "full Hot Streak lights")
    info.Pyroblast.castTime = 0
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(t.shown(1), "instant Pyroblast lights too")
    info.Fireball.castTime = 0
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(not t.shown(1), "Presence of Mind makes everything instant: not Hot Streak")
    -- one odd reading never keeps it lit: back at a normal cast time, dark again
    info.Pyroblast.castTime, info.Fireball.castTime = 1000, 3500
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(t.shown(1))
    info.Pyroblast.castTime, info.Fireball.castTime = 6000, 3000   -- (Improved Fireball)
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(not t.shown(1), "nothing learned: dark at the usual speed")
    info.Pyroblast.castTime = 2760
    t.send("UNIT_AURA", "player")
    t.advance(0.1)
    assert(t.shown(1), "full Hot Streak lights with Improved Fireball too")
    info.Pyroblast.castTime, info.Fireball.castTime = 6000, 3500
    -- the new cast time comes after the aura event: read again a moment later, and when spells change
    info.Pyroblast.castTime = 0
    t.send("UNIT_AURA", "player")
    t.advance(0.3)
    assert(t.shown(1))
    t.send("UNIT_AURA", "player")
    info.Pyroblast.castTime = 6000
    t.advance(0.3)
    assert(not t.shown(1), "read again after the aura event: dark")
    -- the second read is one shared function, not a new closure per aura event or cast
    local base = #t.timers
    t.send("UNIT_AURA", "player")
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 133)
    local again = {}
    for i = base + 1, #t.timers do
        if t.timers[i].delay == 0.2 then again[#again + 1] = t.timers[i].fn end
    end
    assert(#again == 1 and again[1] == t.ns.ProcGlow.CT.Again, "one re-read waits, whatever comes meanwhile")
    -- (and once more after it, for the change that came while it waited)
    t.advance(0.21)
    info.Pyroblast.castTime = 0
    t.advance(0.21)
    t.advance(0)
    assert(t.shown(1), "the later change is read too")
    info.Pyroblast.castTime = 6000
    t.advance(0.3)
    info.Pyroblast.castTime = 0
    t.send("SPELLS_CHANGED")
    t.advance(0.1)
    assert(t.shown(1), "spells changed: read again")
    info.Pyroblast.castTime = 6000
    t.send("SPELLS_CHANGED")
    t.advance(0.1)
    assert(not t.shown(1))
    t.enable(false)
end

local function mage()
    local slots = { { "spell", 30455 }, { "spell", 5143 } }
    local t = setup("MAGE", slots)
    t.facts.auras[400669] = { expirationTime = 3 }
    t.facts.auras["Missile Barrage"] = { expirationTime = 0 }
    t.enable(true)
    assert(t.shown(1) and t.shown(2) and not t.registered("UNIT_HEALTH"))
    t.advance(3.1)
    assert(not t.shown(1) and t.shown(2), "only the timed proc expires")
    -- the Cooldown Manager safety read runs in a fight only
    local outside = t.tickers()
    t.send("PLAYER_REGEN_DISABLED")
    assert(t.tickers() == outside + 1, "a fight starts the safety read")
    t.send("PLAYER_REGEN_ENABLED")
    t.advance(0)
    assert(t.tickers() == outside, "and its end stops it")

    t.facts.locked = true
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 5143)
    t.advance(0)
    assert(not t.shown(2))
    t.send("SPELL_ACTIVATION_OVERLAY_SHOW", 400669)
    t.advance(0)
    assert(t.shown(1))
    t.send("SPELLS_CHANGED")
    t.advance(0.1)
    assert(t.shown(1), "rebuilding the spell list preserves a combat proc")
    t.send("SPELL_ACTIVATION_OVERLAY_HIDE")
    t.advance(0)
    assert(not t.shown(1))

    local icon = { cooldownID = 7, isActive = true }
    local viewer = F.frame("Frame")
    function viewer:GetChildren() return icon end
    function viewer:UpdateShownState() end
    function t.env.hooksecurefunc(frame, method, callback)
        local original = frame[method]
        frame[method] = function(...)
            original(...)
            callback(...)
        end
    end
    t.env.BuffIconCooldownViewer = viewer
    t.env.C_CooldownViewer = {
        GetCooldownViewerCooldownInfo = function(id)
            assert(id == 7)
            return { overrideSpellID = SECRET, linkedSpellIDs = { 12, 400669 } }
        end,
    }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "a Cooldown Manager link follows its buff while auras are locked")
    icon.isActive = false
    viewer:UpdateShownState()
    t.advance(0)
    assert(not t.shown(1))
    icon.isActive, icon.auraInstanceID = nil, SECRET
    viewer:UpdateShownState()
    t.advance(0)
    assert(t.shown(1), "an opaque aura instance still signals presence")
    t.facts.locked = false
    t.facts.auras = {}
    t.send("PLAYER_REGEN_ENABLED")
    t.advance(0)
    assert(not t.shown(1), "readable auras take precedence over a lagging viewer")
    t.enable(false)
    assert(not t.registered("UNIT_AURA"))
    -- the viewer hook outlives the option: switched off, it reads nothing
    local reads = 0
    t.env.GetCVarBool = function(key) reads = reads + 1 return key == "cooldownViewerEnabled" end
    viewer:UpdateShownState()
    t.advance(1)
    assert(reads == 0 and t.tickers() == 0, "a viewer change while switched off reads nothing")
end

-- Improved Stormstrike: its cooldown ending early lights Stormstrike until it is cast again
local function stormstrike()
    local t = setup("SHAMAN", { { "spell", 17364 } })
    t.enable(true)
    assert(t.registered("SPELL_UPDATE_COOLDOWN"), "a reset is read from the cooldown events")
    local cd = t.facts.cooldowns
    cd[17364] = { isActive = true, isOnGCD = false }          -- cast: its own 8 s start
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0.1)
    assert(not t.shown(1))
    t.advance(2.9)
    cd[17364] = { isActive = true, isOnGCD = true }           -- reset at 3 s: only the global cooldown left
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(not t.shown(1), "(judged once it is ready: a global cooldown can stand in for its own)")
    t.advance(1)
    cd[17364] = { isActive = false }                          -- the global cooldown ends at 4 s: ready
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(t.shown(1), "a reset lights it")
    cd[17364] = { isActive = true, isOnGCD = false }          -- cast again: spent
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(not t.shown(1), "casting it puts the glow out")
    t.advance(7.6)
    cd[17364] = { isActive = false }                          -- runs out on its own at 7.6 s: no reset
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(not t.shown(1), "a cooldown running out is not a reset")
    -- another spell's global cooldown, longer than the second left: no reset
    cd[17364] = { isActive = true, isOnGCD = false }
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(7)
    cd[17364] = { isActive = true, isOnGCD = true }           -- Lightning Shield at 7 s: its 1.5 s global shows
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(1.5)
    cd[17364] = { isActive = false }                          -- ready at 8.5 s
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(not t.shown(1), "a global cooldown over its last second is not a reset")
    cd[17364] = { isActive = true, isOnGCD = false }
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(1)
    cd[17364] = { isActive = false }
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0)
    assert(t.shown(1))
    t.advance(8.1)
    assert(not t.shown(1), "an unused reset fades after the cooldown length")
    -- no event when a cooldown ends: the poll sees it. A cast after an unseen end
    -- starts a new cooldown, and a reset early in it lights once the global cooldown ends, also unseen
    cd[17364] = { isActive = true, isOnGCD = false }          -- cast
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(8)
    cd[17364] = { isActive = false }                          -- runs out at 8 s, no event
    t.advance(0.5)
    assert(not t.shown(1), "running out, seen by the poll, is no reset")
    cd[17364] = { isActive = true, isOnGCD = false }          -- cast again: one event
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(2)
    cd[17364] = { isActive = true, isOnGCD = true }           -- reset 2 s in, inside a global cooldown
    t.send("SPELL_UPDATE_COOLDOWN"); t.advance(0.5)
    assert(not t.shown(1))
    cd[17364] = { isActive = false }                          -- the global cooldown ends: no event
    t.advance(0.2)
    assert(t.shown(1), "a reset early in the next cooldown lights, seen by the poll")
    t.enable(false)
    assert(not t.shown(1))
end

-- Maelstrom Weapon: only lights Lightning Bolt at 5 stacks (free and instant), not at 1-4 stacks
local function maelstrom()
    local t = setup("SHAMAN", { { "spell", 403 } })
    local info, cost = t.facts.spellInfo, t.facts.spellCost
    info["Lightning Bolt"] = { castTime = 2000 }
    cost["Lightning Bolt"] = { { type = 0, cost = 200 } }
    t.enable(true)

    -- Out of combat: buff present, but Lightning Bolt still has a cast time / cost (1-4 stacks)
    t.facts.auras[408505] = { expirationTime = 30 }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "Maelstrom Weapon below 5 stacks must not glow Lightning Bolt")

    -- Out of combat expiry clears spellReady so entering combat before UNIT_AURA does not flash
    t.facts.auras[408505] = { expirationTime = 2 }
    info["Lightning Bolt"] = { castTime = 0 }
    cost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "free and instant Lightning Bolt glows out of combat")
    t.advance(2.1)
    assert(not t.shown(1), "timed buff expires out of combat")
    info["Lightning Bolt"] = { castTime = 2000 }
    cost["Lightning Bolt"] = { { type = 0, cost = 200 } }
    t.facts.locked = true
    t.send("PLAYER_REGEN_DISABLED")
    assert(not t.shown(1), "entering combat after expiry does not flash stale spellReady")
    t.advance(0)

    -- Combat WITHOUT Maelstrom Weapon tracked in Cooldown Manager still detects 5 stacks
    info["Lightning Bolt"] = { castTime = 0 }
    cost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "5 stacks in combat glows even without Cooldown Manager tracking")

    -- Casting Lightning Bolt clears immediately without flickering back on if UNIT_AURA lags a frame
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 403)
    t.advance(0)
    assert(not t.shown(1), "casting Lightning Bolt stays dark even before UNIT_AURA strips the buff")

    -- Return out of combat at 5 stacks and enter combat with CDM tracking
    t.facts.locked = false
    t.facts.auras[408505] = { expirationTime = 30 }
    t.send("PLAYER_REGEN_ENABLED")
    t.advance(0)
    assert(t.shown(1), "5 stacks out of combat glows Lightning Bolt")

    -- Entering combat at 5 stacks stays lit cleanly
    local icon = { cooldownID = 99, isActive = true }
    local viewer = F.frame("Frame")
    function viewer:GetChildren() return icon end
    function viewer:UpdateShownState() end
    function t.env.hooksecurefunc(frame, method, callback)
        local original = frame[method]
        frame[method] = function(...) original(...); callback(...) end
    end
    t.env.BuffIconCooldownViewer = viewer
    t.env.C_CooldownViewer = {
        GetCooldownViewerCooldownInfo = function(id)
            if id == 99 then return { spellID = 408505, linkedSpellIDs = {} } end
        end,
    }
    t.facts.locked = true
    t.send("PLAYER_REGEN_DISABLED")
    t.advance(0)
    assert(t.shown(1), "stays glowing into combat at 5 stacks")

    -- Passing the stale pre-combat expiry time while refreshed in combat must not drop a live glow
    t.advance(31)
    assert(t.shown(1), "stale pre-combat expiry timer does not clear live in-combat spellReady")

    -- If combat readiness becomes unreadable while an out-of-combat snapshot is still live, fail closed
    info["Lightning Bolt"] = { castTime = SECRET }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "unknown combat readiness fails closed instead of reusing stale auraUntil")
    info["Lightning Bolt"] = { castTime = 0 }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "glow returns when combat readiness is readable again")

    -- Casting Lightning Bolt spends the 5 stacks
    info["Lightning Bolt"] = { castTime = 2000 }
    cost["Lightning Bolt"] = { { type = 0, cost = 200 } }
    icon.isActive = false
    t.send("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 403)
    t.advance(0)
    assert(not t.shown(1), "casting Lightning Bolt puts the glow out")

    -- In combat with 1-4 stacks: CDM icon is active, but Lightning Bolt still has a cast time
    icon.isActive = true
    info["Lightning Bolt"] = { castTime = 400 }
    cost["Lightning Bolt"] = { { type = 0, cost = 40 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "active CDM icon at 4 stacks must not glow")

    -- Nature's Swiftness (instant, still costs mana): must not trigger Maelstrom glow
    info["Lightning Bolt"] = { castTime = 0 }
    cost["Lightning Bolt"] = { { type = 0, cost = 40 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "instant with mana cost must not glow")

    -- 5 stacks in combat: free and instant -> glows
    cost["Lightning Bolt"] = { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "5 stacks in combat (free and instant) glows Lightning Bolt")

    -- Secret castTime, secret costs table, secret entry, secret cost, or nil costs: all fail closed
    info["Lightning Bolt"] = { castTime = SECRET }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "secret castTime fails safely without glowing")
    info["Lightning Bolt"] = { castTime = 0 }
    cost["Lightning Bolt"] = { { type = 0, cost = SECRET } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "secret cost fails safely without glowing")
    cost["Lightning Bolt"] = { SECRET }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "secret cost entry fails closed without glowing")
    cost["Lightning Bolt"] = SECRET
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "secret costs table fails closed without glowing")
    cost["Lightning Bolt"] = nil
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(not t.shown(1), "nil costs table fails closed without glowing")

    -- Falls back to spellID when name lookup returns nil
    info["Lightning Bolt"], cost["Lightning Bolt"] = nil, nil
    info[403], cost[403] = { castTime = 0 }, { { type = 0, cost = 0 } }
    t.send("UNIT_AURA", "player")
    t.advance(0)
    assert(t.shown(1), "falls back to spell ID when name lookup returns nil")

    t.enable(false)
    assert(not t.shown(1))
end

-- Proc Glow off with FlareUI's own action bars: their buttons have no glow of their own, so the game's
-- flagged procs still glow (as Blizzard's buttons did); FlareUI's extras stay off
local function gameOnly()
    local t = setup("WARRIOR", { { "spell", 6573 }, { "spell", 133 } })
    local active = true
    t.ns.OwnBars = { Active = function() return active end }
    -- built after the list was made: the list comes from the own bars' names
    t.ns.ACTION_BAR_PREFIXES[1] = "OwnButton"
    local own = {}
    for slot = 1, 2 do
        local button = F.frame("CheckButton")
        button.action = slot
        function button:GetSize() return self:GetWidth(), self:GetHeight() end
        button:SetSize(40, 40)
        own[slot], t.env["OwnButton" .. slot] = button, button
    end
    local function lit(button) return button.FlareUI_ProcGlow and button.FlareUI_ProcGlow:IsShown() or false end
    t.ns.ProcGlow.Rescan()
    t.advance(0)
    assert(t.registered("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW") and not t.registered("ACTIONBAR_UPDATE_USABLE"),
        "only the game's own glow events")
    t.facts.usable[1] = true
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 6572)
    t.advance(0)
    assert(lit(own[1]) and not lit(own[2]), "a flagged spell glows (every rank, by name)")
    assert(not t.shown(1), "on the own bars' buttons, not Blizzard's hidden ones")
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 6572)
    t.advance(0)
    assert(not lit(own[1]), "and goes out with the game's")
    -- Blizzard's own bars back: Blizzard's buttons glow themselves, nothing of ours runs
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 6572)
    t.advance(0)
    assert(lit(own[1]))
    active = false
    t.ns.ProcGlow:Refresh()
    t.advance(0)
    assert(not lit(own[1]) and not t.registered("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW"))
end

-- (12-12) a mouseover macro drawn again, the same spell in its slot: no pass over the buttons. The macro's spell
-- changing still brings one.
local function macroRedraw()
    local kind = { { "spell", 6573 }, { "macro", 6573, "spell" } }
    local t = setup("WARRIOR", kind)
    t.enable(true)
    local function reads()
        local n = 0
        for _, count in pairs(t.facts.reads) do n = n + count end
        return n
    end
    t.send("ACTIONBAR_SLOT_CHANGED", 2)
    t.advance(0.1)
    local before = reads()
    t.send("ACTIONBAR_SLOT_CHANGED", 2)
    t.advance(0.1)
    assert(reads() == before + 1, "only the redraw check reads the slot")
    kind[2] = { "macro", 6572, "spell" }
    t.send("ACTIONBAR_SLOT_CHANGED", 2)
    t.advance(0.1)
    assert(reads() > before + 2, "another spell under the macro: the buttons are read again")
end

-- (12-17 pass 2) V3: a new target matters only to classes with reaction abilities; V2: a pass with nothing to light
-- and no glow up walks no button
local function quietPasses()
    local t = setup("MAGE", { { "spell", 133 }, { "spell", 133 } })
    t.enable(true)
    assert(not t.registered("PLAYER_TARGET_CHANGED"), "a mage: no target event")
    local w = setup("WARRIOR", { { "spell", 6573 } })
    w.enable(true)
    assert(w.registered("PLAYER_TARGET_CHANGED"), "a warrior (Revenge): the target event")
    -- nothing flagged and no glow up: the pass walks no button
    local walked = 0
    t.ns.ActionBars = { Dormant = function() walked = walked + 1 return false end }
    t.advance(1)
    t.send("UNIT_AURA", "player")
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 133)
    t.advance(0.2)
    assert(walked == 0, "nothing to light, nothing lit: no walk")
    -- a glow up, the flag gone: the walk still puts it out
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW", 133)
    t.advance(0)
    assert(t.shown(1) and t.ns.ProcGlow.lit[t.buttons[1]], "lit and known")
    t.send("SPELL_ACTIVATION_OVERLAY_GLOW_HIDE", 133)
    t.advance(0)
    assert(not t.shown(1) and next(t.ns.ProcGlow.lit) == nil, "out, and forgotten")
    t.enable(false)
end

quietPasses()
revenge()
gameOnly()
mage()
hotStreak()
stormstrike()
maelstrom()
macroRedraw()
print("PASS: reactive action glows, cooldowns, buff expiry and combat Cooldown Manager tracking")
