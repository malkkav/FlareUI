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
print("PASS: party tile unit events follow Power Height, Threat Glow and the portrait")
