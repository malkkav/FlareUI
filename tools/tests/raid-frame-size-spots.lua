-- The raid frames' spot per Raid Size: dragged with a size picked, that size keeps its own; All Sizes moves every
-- size; a raid that grows into another size moves there, after a fight. The main tanks keep one spot.
local ui, ns, unit, edit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local E = ui.env
E.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
E.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
E.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local Widget = getmetatable(E.UIParent)
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end
ui:installGroupHeaders()
ui.inRaid = true
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.raid
unit.raid1 = { name = "Ari", class = "WARRIOR", level = 60, health = 90, power = 30, role = "TANK" }
E.CompactRaidFrameContainer = E.CreateFrame("Frame", "CompactRaidFrameContainer", E.UIParent)
local layout, players = "Modern", 8
function edit:GetActiveLayoutName() return layout end
E.GetNumGroupMembers = function() return players end
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
rf:Init()
ui:emit("PLAYER_REGEN_ENABLED")
local function Settle() while #ui.timers > 0 do ui:flushTimers() end end
Settle()
local holder, tanks = E.FlareUI_Raid, E.FlareUI_RaidTanks
local function Raid(n)
    players = n
    ui:emit("GROUP_ROSTER_UPDATE")
    Settle()
end
local function At(point, x, y, why)
    local p, _, _, px, py = holder:GetPoint(1)
    assert(p == point and px == x and py == y, why .. ": " .. tostring(p) .. " " .. tostring(px) .. " " .. tostring(py))
end
local size
for _, row in ipairs(holder.settings) do if row.name == "Raid Size" then size = row end end
local function Edit(on)
    ui.editing = on
    edit.callbacks[on and "enter" or "exit"]()
    Settle()
end

-- nothing set: one spot for every size, as before
db.layouts.Modern = { point = "LEFT", x = 10, y = 20 }
rf:Refresh() Settle()
Raid(30) At("LEFT", 10, 20, "large") Raid(8) At("LEFT", 10, 20, "small")
-- a size's own spot
Edit(true)
size.set("Modern", "large")
At("LEFT", 10, 20, "a size with no spot of its own shows the shared one")
holder.moved(holder, "Modern", "TOPLEFT", 5.4, -30.6)
size.set("Modern", "all") At("LEFT", 10, 20, "All Sizes: the shared spot")
size.set("Modern", "large") At("TOPLEFT", 5, -31, "back on the large raid")
Edit(false)
At("LEFT", 10, 20, "eight players")
Raid(30) At("TOPLEFT", 5, -31, "grown past 25: its own spot")
-- in a fight: after it
ui.combat = true
Raid(8) At("TOPLEFT", 5, -31, "a fight holds it")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED") Settle()
At("LEFT", 10, 20, "then it moves")
-- Revert Changes saves the spot it already has: the sizes keep theirs
Edit(true)
size.set("Modern", "all")
holder.moved(holder, "Modern", "LEFT", 10, 20)
assert(rf.SizeSpot(db.layouts.Modern, "large"), "no move, no loss")
-- a real move in All Sizes: every size follows
holder.moved(holder, "Modern", "LEFT", 60, 20)
assert(not rf.SizeSpot(db.layouts.Modern, "large") and not rf.HasSizeSpots(), "every size follows")
-- another layout: the home layout's spots until it has its own
size.set("Modern", "medium")
holder.moved(holder, "Modern", "RIGHT", -4, 0)
ns.db.profile.homeLayout = "Modern"
layout = "Raid"
edit.callbacks.layout("Raid") At("RIGHT", -4, 0, "a new layout reads the home layout's")
size.set("Raid", "all")
holder.moved(holder, "Raid", "CENTER", 0, 100)
size.set("Raid", "medium") At("CENTER", 0, 100, "placed by hand in this layout: its shared spot wins")
layout = "Modern"
edit.callbacks.layout("Modern") At("RIGHT", -4, 0, "Modern kept its own")
-- the main tanks: one spot, whatever the size
tanks.moved(tanks, "Modern", "BOTTOMLEFT", 7, 8)
assert(db.tankLayouts.Modern.point == "BOTTOMLEFT" and db.tankLayouts.Modern.medium == nil)
Edit(false)
print("PASS: raid frames keep a spot per Raid Size")
