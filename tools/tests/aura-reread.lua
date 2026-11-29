-- Run from the repository root: luajit tools/tests/aura-reread.lua
-- (11-29, BorlandC and wolfsoul: copies of Leader of the Pack with two feral druids) FlareUI's aura
-- containers read every aura again a moment after one of their unit's auras goes, after a group change
-- and after a fight, so an icon left behind by a missed removal goes away (Core.lua AP.Watch).
local ui, ns = dofile("tools/tests/fixtures/core.lua")()
local env = ui.env
local AP = ns.AuraPolicy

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

-- a removal: one re-read of that unit's containers, after the wait
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 5 } })
assert(player.reads == 0, "not at once")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 0, "the unit's containers only")

-- several removals in a row: still one
reset()
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 6 } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
ui:emit("UNIT_AURA", "target", { removedAuraInstanceIDs = { 8 } })
ui:flushTimers()
assert(player.reads == 1 and target.reads == 1, "one re-read each")

-- nothing removed, or a full update (Blizzard rebuilds then): none
reset()
ui:emit("UNIT_AURA", "player", { addedAuras = { {} } })
ui:emit("UNIT_AURA", "player", { isFullUpdate = true, removedAuraInstanceIDs = { 9 } })
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = {} })
ui:flushTimers()
assert(player.reads == 0, "no removal, no re-read")

-- a group change or the end of a fight: every shown container; hidden ones are left alone
reset()
target.shown = false
ui:emit("GROUP_ROSTER_UPDATE")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 0)
target.shown = true
reset()
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
assert(player.reads == 1 and target.reads == 1)

-- a hidden payload is never read: it counts as a removal, for every container
reset()
local secret = setmetatable({}, { __index = function() error("read a secret table") end })
env.canaccessvalue = function(v) return v ~= secret and v ~= "secretunit" end
ui:emit("UNIT_AURA", "secretunit", secret)
ui:flushTimers()
assert(player.reads == 1 and target.reads == 1, "a hidden change re-reads everything")
env.canaccessvalue = function() return true end

-- in Edit Mode the samples stay
reset()
local editing = ns.EditPreviewing
ns.EditPreviewing = function() return true end
ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 10 } })
ui:flushTimers()
assert(player.reads == 0, "Edit Mode keeps its sample auras")
ns.EditPreviewing = editing

print("PASS: aura containers read their auras again after a removal, a group change and a fight")
