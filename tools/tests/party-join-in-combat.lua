local ui, ns, unit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local env = ui.env
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
env.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local Widget = getmetatable(env.UIParent)
function Widget:SetReverse() end
function Widget:SetMouseMotionEnabled() end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end

local blocked = 0
function Widget:SetPropagateMouseClicks(value)
    if ui.combat then blocked = blocked + 1 return end
    self.propagate = value
end

local pf = ns.PartyFrames
assert(pf:ShouldLoad())
pf:Init()
local tile = env.FlareUI_Party3
assert(tile.auraWait, "the empty slot has no aura rows yet")

ui.combat = true
ui:emit("PLAYER_REGEN_DISABLED")
unit.party3 = { name = "Tam", class = "MAGE", level = 40, health = 50, power = 50, role = "DAMAGER" }
tile:Show()
assert(tile.auraBuilt, "the new member's aura rows are built during the fight")

local inside = tile.AuraPos.INSIDE_TOPRIGHT.container
local _, group = next(inside.groups)
local button = env.CreateFrame("Frame", nil, inside)
group.opts.initializeFrame(button)
assert(blocked == 0, "no protected call during the fight")
assert(not button.propagate)

ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(button.propagate, "clicks reach the tile once the fight ends")
print("PASS: party join in combat")
