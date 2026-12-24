-- The boss frames use live unit watches and pack visible bosses into contiguous slots.
local ui, ns, unit, edit = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui:load("ProfileLayout.lua", ns)
local db = ns.db.profile.unitframes.boss
db.buffs, db.debuffs, db.portrait = "RIGHT", "LEFT", "model"
unit.boss1 = { name = "Dreadseer", level = -1, health = 80, power = 35, hostile = true, classification = "worldboss" }
unit.boss3 = { name = "Guardian", level = -1, health = 55, power = 60, hostile = true, mark = 3 }
local container = E.CreateFrame("Frame", "BossTargetFrameContainer", E.UIParent)
local blizzardBoss = E.CreateFrame("Frame", "Boss1TargetFrame", container)
ui:load("Modules/BossFrames.lua", ns)
local bf = ns.BossFrames
assert(bf:ShouldLoad())
bf:Init()
assert(not bf.initialized and bf.buildQueued, "not in the login frame: a moment later (BF.BUILD_DELAY)")
-- (12-16) the raid frames still building: after them, never in the same frames
do
    ns.RaidFrames = { buildQueued = true }
    ui:flushTimers()
    assert(not E.FlareUI_Boss and bf.waits == 1, "waits for the raid frames")
    ns.RaidFrames = nil   -- (built: the next check goes on, below)
end
ui.combat = true
ui:flushTimers()
assert(not bf.initialized, "in a fight: after it")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(not bf.initialized and E.FlareUI_Boss1 and not E.FlareUI_Boss2 and (bf.laidTiles or 0) == 0, "(12-16) one tile a frame")
ui:flushTimers()
assert(bf.laidTiles == 1 and not E.FlareUI_Boss2, "laid out the frame after it is made")
for _ = 1, 12 do ui:flushTimers() end
do -- filling from the right: the heals in the plain texture, not the mirrored one
    local heal = E.FlareUI_Boss1.HealBar
    assert(heal.reverseFill == true and not heal:GetStatusBarTexture():GetTexture():find("Mirrored"), "boss heals: the plain texture")
end
local holder, a, b, c = E.FlareUI_Boss, E.FlareUI_Boss1, E.FlareUI_Boss2, E.FlareUI_Boss3
local function option(label)
    for _, row in ipairs(holder.settings) do if row.name == label then return row end end
    error("Missing setting " .. label)
end
assert(bf.initialized and not container:IsShown() and not blizzardBoss:IsShown())
assert(db.buffs == "OFF" and db.debuffs == "LEFT" and bf.PreviewCtx.Settings().portrait == "3d", "old aura and portrait settings migrate")
assert(a:IsShown() and not b:IsShown() and c:IsShown() and a.unitWatched)
assert(a.Name:GetText() == "Dreadseer" and c.Health:GetValue() == 55 and E.ClickCastFrames[a])
assert(select(5, a:GetPoint()) - select(5, c:GetPoint()) == holder.Stacker:GetAttribute("step"),
    "visible bosses use adjacent slots even when boss2 does not exist")
ui.targetUnit = "boss3"
ui:emit("PLAYER_TARGET_CHANGED")
assert(c.TargetHighlight:GetAlpha() == 1 and a.TargetHighlight:GetAlpha() == 0)
unit.boss3.mark = 8
ui:emit("RAID_TARGET_UPDATE")
assert(c.RaidIcon.raidMark == 8 and c.RaidIcon:IsShown())
-- Elite & Rare: the winged dragon on a boss, on the tile's right end (the tiles are mirrored)
assert(a.FUIDragon and a.FUIDragon.kind == "Boss" and a.FUIDragon.side == "RIGHT" and not a.ClassIcon:IsShown())
assert(not (c.FUIDragon and c.FUIDragon.kind), "a normal unit: no dragon")

local oldHeight = holder:GetHeight()
option("Cast Bar").set("Modern", false)
assert(holder:GetHeight() < oldHeight, "cast bar space is removed immediately")
option("Growth").set("Modern", "UP")
assert(select(5, c:GetPoint()) > select(5, a:GetPoint()), "growth up places the second active boss above the first")
holder.moved(holder, "Modern", "BOTTOMRIGHT", -110.7, 181.5)
edit.callbacks.layout("Modern")
assert(select(4, holder:GetPoint()) == -111 and select(5, holder:GetPoint()) == 182)

-- Threat Text, as on the target frame: off until ticked, in the Text section
local threatRow = option("Threat Text")
assert(threatRow.inSection == "Text" and threatRow.default == false and threatRow.get() == false and not (a.ThreatText and a.ThreatText:IsShown()))
E.UnitDetailedThreatSituation = function() return true, 3, 42 end
E.UnitThreatPercentageOfLead = function() return 0 end
threatRow.set("Modern", true)
assert(db.threatPercent == true and threatRow.get() == true)
assert(a.ThreatText and a.ThreatText:IsShown() and a.ThreatText:GetText():find("42%", 1, true), "your threat on the boss after its health value")
-- (mirrored, as the target frame: the value on the left, the threat after it)
assert(select(1, a.ThreatText:GetPoint()) == "LEFT" and select(2, a.ThreatText:GetPoint()) == a.HealthText)
unit.boss1.health = 79
E.UnitDetailedThreatSituation = function() return true, 3, 64 end
a:GetScript("OnEvent")(a, "UNIT_THREAT_LIST_UPDATE", "boss1")
assert(a.ThreatText:GetText():find("64%", 1, true), "the threat events fill it again")

ui.editing = true
edit.callbacks.enter()
assert(not a.unitWatched and b:IsShown() and b.Name:GetText() == "Ragnaros")
assert(b.ThreatText and b.ThreatText:IsShown() and b.ThreatText:GetText():find("75%", 1, true), "Edit Mode shows a sample number")
threatRow.set("Modern", false)
assert(not b.ThreatText:IsShown() and not a.ThreatText:IsShown(), "off hides it")
assert(b.FUIDragon and b.FUIDragon.kind == "Boss", "the sample bosses show the dragon in Edit Mode")
ui.editing = false
edit.callbacks.exit()
assert(a.unitWatched and not b:IsShown() and a.Name:GetText() == "Dreadseer")

ui.combat = true
option("Width").set("Modern", 185)
assert(holder:GetWidth() ~= 185, "a frame size is deferred during combat")
unit.boss1 = nil
a:Hide()
holder.Stacker:SetAttribute("state-boss1", "0")
assert(select(5, c:GetPoint()) < select(5, b:GetPoint()), "the stacker moves the remaining live slot")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(holder:GetWidth() == 185)

unit.boss3.health = 38
ui:emit("INSTANCE_ENCOUNTER_ENGAGE_UNIT")
assert(c.Health:GetValue() == 38)
unit.boss3.name, unit.boss3.guid, unit.boss3.health = "New Guardian", "Boss-GUID-4", 68
ui:flushTimers()
assert(c.Name:GetText() == "New Guardian" and c.Health:GetValue() == 68, "the next-frame refresh tracks a slot reassignment")

-- (12-17, vyf) Width per Edit Mode layout: the Modern layout keeps 185, another layout its own size
do
    option("Width").set("Raid", 240)
    assert(db.width == 240 and holder:GetWidth() == 240)
    edit.callbacks.layout("Modern")
    assert(db.width == 185 and holder:GetWidth() == 185, "back in Modern: its own width")
    edit.callbacks.layout("Raid")
    assert(db.width == 240 and holder:GetWidth() == 240, "the other layout keeps its width")
    edit.callbacks.layout("Modern")
end

-- High Level Skull: the switch's saved value reaches the tiles through their settings view
do
    local was = db.icons
    db.icons = { highSkull = { shown = false } }
    local icons = ns.BossFrames.PreviewCtx.Settings().icons
    assert(icons.highSkull and icons.highSkull.shown == false, "the switch is seen")
    db.icons = nil
    assert(ns.BossFrames.PreviewCtx.Settings().icons.highSkull == nil, "none saved: the default (shown)")
    db.icons = was
end

print("PASS: boss frames watch units, stack slots and defer layout in combat")
