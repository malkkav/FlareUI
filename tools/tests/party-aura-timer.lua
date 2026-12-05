-- Run from the repository root: luajit tools/tests/party-aura-timer.lua
-- (Tumorito 12-02, Malkkav 12-03) Party and raid aura icons follow the unit frames' Aura Timer.
-- Outside the frame, where it's set; inside the frame, in the middle of the icon (never under it,
-- where it would cover the bars); none while Aura Timer is off.
local ui, ns = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local env = ui.env
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
env.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local Widget = getmetatable(env.UIParent)
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end
for _, method in ipairs({ "SetDrawSwipe", "SetUseCircularEdge", "SetEdgeTexture" }) do
    Widget[method] = function(self, value) self[method .. "Value"] = value end
end
ns.SetAuraDurationText = function(button, text) button:SetDurationText(text) end
ns.db.profile.auras = {}
ui:load("Modules/Auras.lua", ns)

local party = ns.db.profile.unitframes.party
party.showSolo = true
party.classic.buffs = "RIGHT"
party.classic.debuffs = "INSIDE_TOPRIGHT"
local pf = ns.PartyFrames
pf:Init()
local tile = env.FlareUI_Party1
local uf = ns.db.profile.unitframes

-- where the timer of a new icon in this row sits: its anchor point, or "none"
local function Timer(pos)
    local container = assert(tile.AuraPos[pos], pos).container
    local group
    for _, g in pairs(container.groups) do if g.enabled then group = g end end
    local button = env.CreateFrame("Frame", nil, container)
    group.opts.initializeFrame(button)
    assert(button.FlareUI_TimerShown ~= nil, "the icon takes the aura look")
    if not button.FlareUI_TimerShown then return "none" end
    return (button.FlareUI_Duration:GetPoint())
end

uf.auraTimer = "below"
pf:Refresh()
assert(Timer("RIGHT") == "TOP", "outside the frame: under the icon, as the unit frames")
assert(Timer("INSIDE_TOPRIGHT") == "CENTER", "inside the frame: in the middle of the icon")

uf.auraTimer = "bottom"
pf:Refresh()
assert(Timer("RIGHT") == "BOTTOM")
assert(Timer("INSIDE_TOPRIGHT") == "CENTER")

uf.auraTimer = "none"
pf:Refresh()
assert(Timer("RIGHT") == "none" and Timer("INSIDE_TOPRIGHT") == "none", "Aura Timer off: no timer anywhere")

print("PASS: party and raid aura timers follow Aura Timer, in the middle of the icon inside the frame")
