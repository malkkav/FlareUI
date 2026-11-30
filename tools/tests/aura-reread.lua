-- Run from the repository root: luajit tools/tests/aura-reread.lua
-- (11-29, BorlandC and wolfsoul: copies of Leader of the Pack with two feral druids) FlareUI's aura
-- containers read every aura again after the swap that leaves an icon behind: a spell gone and straight
-- back under a new aura (Core.lua AP.Watch). (11-29, Kohtas and capo: a re-read is Blizzard's full
-- rebuild and blinks every icon, so plain removals and anything in a fight never re-read.)
local ui, ns = dofile("tools/tests/fixtures/core.lua")()
local env = ui.env
local AP = ns.AuraPolicy
local combat, inGroup = false, false
ui.time = 100
env.InCombatLockdown = function() return combat end
env.IsInGroup = function() return inGroup end

local function Container(unit)
    local c = { unit = unit, shown = true, reads = 0 }
    function c:GetUnit() return self.unit end
    function c:IsShown() return self.shown end
    function c:UpdateAllAuras() self.reads = self.reads + 1 end
    AP.Watch(c)
    return c
end
local player, target = Container("player"), Container("target")
local function reset() player.reads, target.reads = 0, 0 end
local function Aura(id, spell) return { auraInstanceID = id, spellId = spell } end
local nextID = 0
local function Swap(unit, spell)
    -- the buff arrives, then the game swaps it for a copy from another caster
    nextID = nextID + 2
    ui:emit("UNIT_AURA", unit, { addedAuras = { Aura(nextID, spell) } })
    ui:emit("UNIT_AURA", unit, { removedAuraInstanceIDs = { nextID }, addedAuras = { Aura(nextID + 1, spell) } })
end

-- the swap: one re-read of that unit's containers, after the wait
Swap("player", 24932)
assert(player.reads == 0, "not at once")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 0, "the unit's containers only")

-- the swap the other way round (the new copy first, the old one gone after): also one
reset()
ui:emit("UNIT_AURA", "target", { addedAuras = { Aura(50, 1126) } })
ui:emit("UNIT_AURA", "target", { addedAuras = { Aura(51, 1126) } })
ui:emit("UNIT_AURA", "target", { removedAuraInstanceIDs = { 50 } })
ui:flushTimers()
assert(target.reads == 1 and player.reads == 0)

-- several swaps in a row: still one each
reset()
Swap("player", 24932)
Swap("player", 24932)
Swap("target", 24932)
ui:flushTimers()
assert(player.reads == 1 and target.reads == 1, "one re-read each")

-- a buff that simply goes, a buff replacing a different one, an aura never seen arriving: no re-read
reset()
ui:emit("UNIT_AURA", "player", { addedAuras = { Aura(60, 168) } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 60 } })
ui:emit("UNIT_AURA", "player", { addedAuras = { Aura(61, 7302) } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 61 }, addedAuras = { Aura(62, 2000) } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 999 } })
ui:flushTimers()
assert(player.reads == 0, "plain removals never re-read (the icons would blink)")

-- the same spell back later than AP.SWAP_WINDOW: a new cast, not a swap
reset()
ui:emit("UNIT_AURA", "player", { addedAuras = { Aura(70, 1459) } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 70 } })
ui.time = (ui.time or 0) + AP.SWAP_WINDOW + 1
ui:emit("UNIT_AURA", "player", { addedAuras = { Aura(71, 1459) } })
ui:flushTimers()
assert(player.reads == 0, "a recast isn't a swap")

-- a full update: Blizzard rebuilds then, no re-read
reset()
ui:emit("UNIT_AURA", "player", { isFullUpdate = true, removedAuraInstanceIDs = { 71 }, addedAuras = { Aura(72, 1459) } })
ui:flushTimers()
assert(player.reads == 0)

-- a unit no container shows: nothing kept, nothing read
reset()
Swap("nameplate3", 24932)
ui:flushTimers()
assert(player.reads == 0 and target.reads == 0)

-- in a fight: never, whatever changes, hidden or not
reset()
combat = true
Swap("player", 24932)
local secret = setmetatable({}, { __index = function() error("read a secret table") end })
env.canaccessvalue = function(v) return v ~= secret and v ~= "secretunit" end
ui:emit("UNIT_AURA", "player", secret)
ui:emit("UNIT_AURA", "secretunit", secret)
ui:flushTimers()
assert(player.reads == 0 and target.reads == 0, "no re-read in a fight (Kohtas: every hit blinked the buffs)")
env.canaccessvalue = function() return true end

-- the end of a fight: one re-read of every shown container in a group; none solo
combat = false
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(player.reads == 0 and target.reads == 0, "solo: no swap partner, no re-read")
inGroup = true
target.shown = false
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 0, "hidden containers are left alone")
target.shown = true

-- containers that rebuild themselves at a fight's end (ProcessAura) are skipped then
reset()
target.FlareUI_SelfRefresh = true
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 0, "no second rebuild of a ProcessAura container")
target.FlareUI_SelfRefresh = nil

-- a group change: no re-read (changed tiles rebuild in AP.UnitChanged; a raid sends it all the time)
reset()
ui:emit("GROUP_ROSTER_UPDATE")
ui:flushTimers()
assert(player.reads == 0 and target.reads == 0)
combat, inGroup = false, false

-- in Edit Mode the samples stay
reset()
local editing = ns.EditPreviewing
ns.EditPreviewing = function() return true end
Swap("player", 24932)
ui:flushTimers()
assert(player.reads == 0, "Edit Mode keeps its sample auras")
ns.EditPreviewing = editing

print("PASS: aura containers re-read only after a buff swap or a fight in a group, never in a fight")
