-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Cooldown Flash (Modules/CooldownManager.lua, MITTS 12-16): the action bars' burst on an Essential icon
-- as its ability's cooldown ends; off by default, the same lengths as the action bars' Cooldown Flash,
-- never for a global cooldown or a cooldown ending with one, nor for another spell put on the frame.
local SECRET = {}
issecretvalue = function(value) return value == SECRET end
wipe = function(t) for key in pairs(t) do t[key] = nil end end
hooksecurefunc = function(object, method, hook)
    local original = object[method]
    object[method] = function(...)
        original(...)
        hook(...)
    end
end
C_CooldownViewer = {}
GetCVarBool = function() return true end
local now = 100
GetTime = function() return now end
local later = {}
C_Timer = { After = function(_, fn) later[#later + 1] = fn end }

-- the spell cooldowns: [id] = { isActive, isOnGCD }
local cds = {}
C_Spell = { GetSpellCooldown = function(id)
    local c = cds[id]
    return { isActive = c and c[1] or false, isOnGCD = c and c[2] or false }
end }

local ns = { modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }) }
assert(loadfile("Modules/CooldownManager.lua"))("FlareUI", ns)
ns.IsGamepadUI = function() return false end
ns.CooldownManager.initialized = true
ns.GetFontPath = function(face) return face end
ns.SetFont = function() end
ns.SetFontUnscaled = ns.SetFont
ns.ApplyShadow = function() end
-- the action bars' pieces it borrows (ActionBars.lua)
local bursts, quiet, gcdEnd, watched = {}, false, nil, 0
ns.ActionBars = {
    GCD_LOCK = 2,
    IsGlobalLock = function(info) return info.isOnGCD end,
    EndsWithGcd = function(t) return gcdEnd ~= nil and math.abs(t - gcdEnd) <= 0.2 end,
    BurstQuiet = function() return quiet end,
    PlayBurst = function(item) bursts[#bursts + 1] = item end,
    WatchGcd = function() watched = watched + 1 end,
}
local db = { enabled = true, movedFromAuras = true, skin = false }
ns.db = { profile = { cooldownmanager = db } }

local function Item(spell)
    local item = { cooldownInfo = { spellID = spell }, wasSetFromAura = false }
    item.Cooldown = { scripts = {} }
    function item.Cooldown:HookScript(name, fn) self.scripts[name] = fn end
    function item:RefreshSpellCooldownInfo() end
    function item:GetWidth() return 50 end
    function item:GetFrameLevel() return 1 end
    return item
end
local fireball = Item(100)
local items = { fireball }
EssentialCooldownViewer = { itemFramePool = { EnumerateActive = function()
    local i = 0
    return function() i = i + 1; return items[i] end
end } }
local CM = ns.CooldownManager
local function done(item) item.Cooldown.scripts.OnCooldownDone() end

-- off by default: no hook, no flash
CM:Refresh()
assert(fireball.Cooldown.scripts.OnCooldownDone == nil and CM.FlashSpan(db) == nil, "off: nothing")

-- Any Length ("0"): longer than the global cooldown
db.cooldownFlash = "0"
CM:Refresh()
assert(fireball.Cooldown.scripts.OnCooldownDone and watched == 1, "on: the icon's cooldown watched, the GCD noted")
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 8
cds[100] = nil
done(fireball)
assert(#bursts == 1 and bursts[1] == fireball, "an 8 s cooldown ends: a flash")

-- a global cooldown alone: no flash
cds[100] = { true, true }
fireball:RefreshSpellCooldownInfo()
now = now + 1.5
cds[100] = nil
done(fireball)
assert(#bursts == 1, "the global cooldown is no cooldown")

-- too short for the pick: 30 Seconds
db.cooldownFlash = "30"
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 10
cds[100] = nil
done(fireball)
assert(#bursts == 1, "10 s is under 30 Seconds")
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 45
cds[100] = nil
done(fireball)
assert(#bursts == 2, "45 s: a flash")

-- ending with a global cooldown, or just after a loading screen: quiet
db.cooldownFlash = "0"
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 5
gcdEnd = now
cds[100] = nil
done(fireball)
assert(#bursts == 2, "ends with the global cooldown")
gcdEnd = nil
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 5
quiet = true
cds[100] = nil
done(fireball)
assert(#bursts == 2, "after a loading screen")
quiet = false

-- the client still reports it running at the frame's end: read again a moment later
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 5
done(fireball)
assert(#bursts == 2 and #later == 1, "still running: asked again")
cds[100] = nil
later[1]()
assert(#bursts == 3, "then it flashes")

-- another spell on the frame is no cooldown ending; an unreadable state changes nothing
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
now = now + 5
fireball.cooldownInfo = { spellID = 200 }
done(fireball)
assert(#bursts == 3, "another spell")
fireball.cooldownInfo = { spellID = SECRET }
fireball:RefreshSpellCooldownInfo()
assert(#bursts == 3, "unreadable spell")

-- switched off while on cooldown: nothing when it ends
fireball.cooldownInfo = { spellID = 100 }
cds[100] = { true, false }
fireball:RefreshSpellCooldownInfo()
db.cooldownFlash = "off"
now = now + 5
cds[100] = nil
done(fireball)
assert(#bursts == 3, "option off")
-- (12-16, audit C1) the game's option is kept, not asked per icon; its change asks again
do
    local reads, real = 0, GetCVarBool
    GetCVarBool = function(...) reads = reads + 1 return real(...) end
    ns.CooldownManager.blizzOn = nil
    for _ = 1, 5 do ns.CooldownManager.CheckFlash(fireball) end
    assert(reads <= 1, "read once, not per icon: " .. reads)
    GetCVarBool = function() return false end   -- (switched off in the game's options)
    ns.CooldownManager:Refresh()
    assert(ns.CooldownManager.blizzOn ~= true, "a refresh asks again")
    GetCVarBool = real
    ns.CooldownManager.blizzOn = nil
end
print("PASS: Cooldown Manager Cooldown Flash")
