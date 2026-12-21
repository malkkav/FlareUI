-- Party tiles: the power, threat and portrait unit events only while the settings show what they update.
local ui, ns, unit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local env = ui.env
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
local Widget = getmetatable(env.UIParent)
env.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end
local party = ns.db.profile.unitframes.party
party.showSolo = true
party.classic.portrait = "class"
local pf = ns.PartyFrames
pf:Init()
assert(pf.initialized)
local a = env.FlareUI_Party1
local function has(group)
    for _, event in ipairs(pf.EVENT_GROUPS[group]) do
        if not a:IsEventRegistered(event) then return false end
    end
    return true
end
local ring = a.ringKind ~= nil   -- (a ring always holds a portrait and keeps its own threat tint)
assert(has("portrait") and has("threat"), "a portrait and Threat Glow: their events")
assert(a:IsEventRegistered("UNIT_HEALTH"), "health always")
party.classic.portrait = "none"
pf:Refresh()
assert(has("portrait") == ring, "no portrait: no portrait events (a ring keeps them)")
party.classic.portrait = "class"
pf:Refresh()
assert(has("portrait"), "a portrait again: back")
-- Power Height 0 (off the plate): no power events; a height brings them back, and the bar follows them
local height = party.classic.powerHeight
party.classic.powerHeight = 0
pf:Refresh()
assert(not has("power") or a.ringKind and ns.UFRing.Plate(a), "Power Height 0: no power events")
party.classic.powerHeight = height ~= 0 and height or 6
pf:Refresh()
assert(has("power"), "a Power Height: power events")
unit.party1.power = 33
a:RunScript("OnEvent", "UNIT_POWER_UPDATE", "party1")
assert(a.Power:GetValue() == 33, "the power bar follows the event")
-- (12-16, F12) Only Mana Power Bars: a warrior shows no bar, so gets no power events; a mana user keeps them
if not (a.ringKind and ns.UFRing.Plate(a)) then
    party.classic.powerManaOnly = true
    unit.party1.class = "WARRIOR"
    pf:Refresh()
    assert(not has("power"), "Only Mana Power Bars on a warrior: no power events")
    unit.party1.class = "HUNTER"
    pf:Refresh()
    assert(has("power"), "a hunter: power events")
    party.classic.powerManaOnly = nil
    pf:Refresh()
end
-- Threat Glow off: none (unless a ring); changed in a fight: at once
ui.combat = true
party.classic.threatGlow = false
pf:Refresh()
assert(has("threat") == ring, "Threat Glow off in a fight: the threat events go at once")
ui.combat = false
party.classic.threatGlow = nil
ui:emit("PLAYER_REGEN_ENABLED")
assert(has("threat"), "back on: threat events")
-- Raid Style: no portrait on the tile
party.style = "raid"
pf:Refresh()
assert(not has("portrait"), "Raid Style: no portrait events")
party.style = "classic"
pf:Refresh()
assert(has("portrait"))
-- (12-16, performance audit F6) a burst of GROUP_ROSTER_UPDATE: one pass next frame; the same player behind a tile
-- keeps it (leader, role, threat, power only), another player is drawn in full
do
    assert(a:IsVisible(), "party1's tile shows")
    local names, SetText = 0, a.Name.SetText
    a.Name.SetText = function(...) names = names + 1 return SetText(...) end
    ui.timers = {}
    for _ = 1, 5 do pf:OnGlobalEvent("GROUP_ROSTER_UPDATE") end
    assert(names == 0 and #ui.timers == 1, "five events: nothing drawn yet, one pass waiting")
    ui:flushTimers()
    assert(names == 0, "the same player: not drawn in full")
    unit.party1.guid = "GUID-someone-else"
    pf:OnGlobalEvent("GROUP_ROSTER_UPDATE")
    ui:flushTimers()
    assert(names >= 1 and a.paintedGUID == "GUID-someone-else", "another player: drawn in full")
    names = 0
    pf:OnGlobalEvent("GROUP_ROSTER_UPDATE")
    ui:flushTimers()
    assert(names == 0, "and kept after that")
    unit.party1.guid = nil
    pf:OnGlobalEvent("PLAYER_ENTERING_WORLD")
    assert(names >= 1, "a loading screen still draws in full at once")
    a.Name.SetText = nil
    ui.timers = {}
end
-- A dead member's range goes by your resurrection spell: the spell book is read once, again only after it changes
do
    local reads, IsSpellKnown = 0, env.C_SpellBook.IsSpellKnown
    env.C_SpellBook.IsSpellKnown = function(...) reads = reads + 1 return IsSpellKnown(...) end
    unit.party1.dead = true
    ui:emit("SPELLS_CHANGED")
    for _ = 1, 3 do pf.Tile.UpdateRange(a) end
    assert(reads == 1, "three range checks on a dead member: the spell book read once")
    ui:emit("SPELLS_CHANGED")
    pf.Tile.UpdateRange(a)
    assert(reads == 2, "a changed spell book: read again")
    unit.party1.dead = nil
    env.C_SpellBook.IsSpellKnown = IsSpellKnown
end
print("PASS: party tile unit events follow Power Height, Threat Glow and the portrait; one roster pass a burst")
