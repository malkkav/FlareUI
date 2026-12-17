-- Buff proc expiry timers (: the whole ProcGlow module, driven by its events).
-- Only the nearest readable expiry holds a timer: a buff refresh replaces it, its firing chains to the
-- next one, a spent or endless buff leaves none, and switching off cancels it.
local F = dofile("tools/tests/fixtures/doesitdie-frames.lua")
local names = { [30455] = "Ice Lance", [400669] = "Fingers of Frost", [5143] = "Arcane Missiles", [400588] = "Missile Barrage" }
local now, timers, events = 10, {}, nil
local auras = {}
local env = setmetatable({}, { __index = _G })
env._G = env
function env.wipe(t) for key in pairs(t) do t[key] = nil end end
function env.canaccessvalue() return true end
function env.GetTime() return now end
function env.InCombatLockdown() return false end
function env.GetCVarBool() return false end
function env.UnitClass() return "MAGE", "MAGE" end
local slots = { { "spell", 30455 }, { "spell", 5143 } }
function env.GetActionInfo(slot) local action = slots[slot]; if action then return unpack(action) end end
function env.CreateFrame(kind, _, parent, template)
    local frame = F.frame(kind, parent)
    if template == "ActionButtonSpellAlertTemplate" then
        frame:Hide()
        local function animation() return { Play = function(self) self.playing = true end, Stop = function(self) self.playing = false end } end
        frame.ProcStartAnim, frame.ProcLoop = animation(), animation()
    else
        events = frame
    end
    return frame
end
env.C_Spell = { GetSpellName = function(id) return names[id] end, GetSpellCooldown = function() return nil end }
env.C_ActionBar = { IsUsableAction = function() return false end }
env.C_Secrets = { ShouldAurasBeSecret = function() return false end }
env.C_SpellActivationOverlay = { IsSpellOverlayed = function() return false end }
env.C_UnitAuras = {
    GetPlayerAuraBySpellID = function(id) return auras[id] end,
    GetAuraDataBySpellName = function() return nil end,
}
local function timer(kind)
    return function(delay, callback)
        local entry = { due = now + delay, delay = delay, fn = callback, kind = kind }
        function entry:Cancel() self.cancelled = true end
        timers[#timers + 1] = entry
        return entry
    end
end
env.C_Timer = { After = timer("after"), NewTimer = timer("expiry"), NewTicker = timer("ticker") }
-- runs every one-shot timer due by then, in order (tickers are not this test's business)
local function advance(seconds)
    local finish = now + seconds
    while true do
        local first
        for _, entry in ipairs(timers) do
            if entry.kind ~= "ticker" and not entry.cancelled and entry.due <= finish and (not first or entry.due < first.due) then
                first = entry
            end
        end
        if not first then break end
        now = first.due
        first:Cancel()
        first.fn()
    end
    now = finish
end
-- the expiry timers made so far, and the ones still waiting
local function expiries()
    local made, live = 0, {}
    for _, entry in ipairs(timers) do
        if entry.kind == "expiry" then
            made = made + 1
            if not entry.cancelled then live[#live + 1] = entry end
        end
    end
    return made, live
end
-- repaints waiting for the next frame (a proc change lights or darks the buttons then)
local function pendingFrames()
    local n = 0
    for _, entry in ipairs(timers) do
        if entry.kind == "after" and entry.delay == 0 and not entry.cancelled then n = n + 1 end
    end
    return n
end
local buttons = {}
for slot = 1, 2 do
    local button = F.frame("CheckButton")
    button.action = slot
    function button:GetSize() return self:GetWidth(), self:GetHeight() end
    button:SetSize(40, 40)
    buttons[slot], env["ActionButton" .. slot] = button, button
end
local db = { enabled = true, procGlow = true }
local ns = { db = { profile = { actionbars = db } } }
setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)   -- (the shared bar list and spell lookups)
setfenv(assert(loadfile("Modules/ProcGlow.lua")), env)("FlareUI", ns)
local function send(event, ...) F.state[events].scripts.OnEvent(events, event, ...) end
local function shown(slot)
    local glow = buttons[slot].FlareUI_ProcGlow
    return glow and glow:IsShown() or false
end
local function near(a, b) return math.abs(a - b) < 1e-6 end

-- Two timed procs: one timer, for the nearer one.
auras[400669] = { expirationTime = 20 }    -- Fingers of Frost
auras[400588] = { expirationTime = 30 }    -- Missile Barrage
ns.ProcGlow:Refresh()
advance(0)
local made, live = expiries()
assert(made == 1 and #live == 1 and near(live[1].due, 20.05), "one timer, for the nearest expiry")
assert(shown(1) and shown(2))

-- The same buffs read again: no new timer and no repaint.
send("UNIT_AURA", "player")
made, live = expiries()
assert(made == 1 and #live == 1, "nothing changed: the timer is kept")
assert(pendingFrames() == 1, "only the Cooldown Manager read is queued, no repaint")
advance(0)

-- Fingers of Frost refreshed to 40: the old timer is replaced by one for Missile Barrage at 30.
auras[400669].expirationTime = 40
send("UNIT_AURA", "player")
advance(0)
made, live = expiries()
assert(made == 2 and #live == 1 and near(live[1].due, 30.05), "a refresh replaces the timer, never adds one")

-- At 30 Missile Barrage ends: its glow goes out and the next timer is for Fingers of Frost.
advance(20.1)
made, live = expiries()
assert(not shown(2) and shown(1), "the ended proc darkens, the other stays lit")
assert(made == 3 and #live == 1 and near(live[1].due, 40.05), "the expiry chains to the next one")

-- Fingers of Frost used up: no timer is left waiting.
auras[400669], auras[400588] = nil, nil
send("UNIT_AURA", "player")
assert(pendingFrames() == 2, "a proc that changed queues one repaint (beside the Cooldown Manager read)")
advance(0)
made, live = expiries()
assert(#live == 0 and made == 3 and not shown(1), "a spent buff cancels its timer")

-- A buff with no end time glows without a timer.
auras[400669] = { expirationTime = 0 }
send("UNIT_AURA", "player")
advance(0)
made, live = expiries()
assert(shown(1) and made == 3 and #live == 0, "an endless buff needs no timer")

-- (12-17) a button out of sight is skipped; its bar showing again asks for one pass that lights it
do
    ns.ActionBars = { Dormant = function(button) return button.away == true end }
    auras[400669] = nil
    send("UNIT_AURA", "player")
    advance(0)
    assert(not shown(1))
    buttons[1].away = true
    auras[400669] = { expirationTime = 0 }
    send("UNIT_AURA", "player")
    advance(0)
    assert(not shown(1), "a hidden button isn't painted")
    buttons[1].away = nil
    ns.ProcGlow.ShownAgain()
    advance(0)
    assert(shown(1), "shown again: lit in the next frame")
    ns.ActionBars = nil
end
-- Switching off cancels a waiting timer.
auras[400669] = { expirationTime = now + 10 }
send("UNIT_AURA", "player")
made, live = expiries()
assert(made == 4 and #live == 1)
db.procGlow = false
ns.ProcGlow:Refresh()
made, live = expiries()
assert(#live == 0 and not shown(1), "switching off cancels the timer")

print("PASS: one proc expiry timer, refresh replacement, expiry chaining, consumption and stop cancellation")
