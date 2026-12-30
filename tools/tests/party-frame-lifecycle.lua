local ui, ns, unit, libEdit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local env = ui.env
local party = ns.db.profile.unitframes.party
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
local Widget = getmetatable(env.UIParent)
env.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetAuraSlotFilterString(key, filter) self.auraSlots[key].filter = filter end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end
local tooltipSettings = ns.db.profile.tooltips
tooltipSettings.enabled, tooltipSettings.visibility.groupAuras = true, "combat"
party.pets, party.targets, party.showSolo = true, true, true
party.classic.portrait = "class"
party.classic.castbar, party.classic.smoothBars = true, true
party.classic.icons.pvp = { shown = true }
party.classic.buffs = "LEFT"
local pf = ns.PartyFrames
assert(pf:ShouldLoad())
ui.combat = true
pf:Init()
assert(not pf.initialized and not env.FlareUI_Party)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
local holder, a, b = env.FlareUI_Party, env.FlareUI_Party1, env.FlareUI_Party2
local pet, targetTile = env.FlareUI_PartyPet1, env.FlareUI_PartyTarget1
assert(pf.initialized and not env.PartyFrame:IsShown() and party.classic.buffs == "RIGHT")
assert(a.unitWatched and pet.unitWatched and targetTile.unitWatched)
assert(a.Health:GetValue() == 80 and a.Power:GetValue() == 60 and a.Name:GetText() == "Mira Reed")
assert(a.Portrait.Tex:GetAtlas() == "class:HUNTER")
assert(pet.Health:GetValue() == 71 and targetTile.Health:GetValue() == 25 and targetTile.Name:GetText() == "Spider")
assert(b.LeaderIcon:IsShown() and b.RoleIcon:IsShown())
assert(select(5, b:GetPoint()) > select(5, a:GetPoint()), "Role order puts the tank first")
assert(holder:GetAttribute("visibility"):find("%[group:raid%] hide"))
assert(env.ClickCastFrames[a] and a:GetAttribute("*type2") == "togglemenu")

-- (12-16) an empty party slot builds no aura rows at login; someone joining brings them, the next frame
do
    local c = env.FlareUI_Party3
    assert(c.auraWait and not c.auraBuilt, "party3 empty: its aura rows wait")
    assert(a.auraBuilt, "a member who is there has them")
    unit.party3 = { name = "Tam", class = "MAGE", level = 40, health = 50, power = 50, role = "DAMAGER" }
    ui:emit("GROUP_ROSTER_UPDATE")
    ui:flushTimers()
    assert(c.auraBuilt and not c.auraWait, "built when the slot fills")
    unit.party3 = nil
end
local buffLane, debuffLane = a.AuraPos.RIGHT.container, a.AuraPos.INSIDE_TOPRIGHT.container
local buffKey, buffGroup = next(buffLane.groups)
assert(buffGroup.filter == "HELPFUL|PLAYER" and buffGroup.layout.elementWidth == party.classic.auraSize)
local _, debuffGroup = next(debuffLane.groups)
local auraButton = env.CreateFrame("Frame", nil, debuffLane)
debuffGroup.opts.initializeFrame(auraButton)
assert(ns.auraTipKind[auraButton] == "group" and auraButton.propagate and auraButton.mouseMotion)
-- (GitHub #302) the first fight after a reload: the buttons already have the answer, none is touched
do
    tooltipSettings.visibility.groupAuras = "always"
    pf.auraMouseOn = nil
    debuffGroup.opts.initializeFrame(auraButton)
    local calls, set = 0, auraButton.SetMouseMotionEnabled
    auraButton.SetMouseMotionEnabled = function(self, on) calls = calls + 1 return set(self, on) end
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(calls == 0, "the first fight's start leaves every aura button alone")
    ui:emit("PLAYER_REGEN_ENABLED")
    -- Hide in Combat with the buttons locked (secret auras): one refusal ends the pass, the next event tries again
    tooltipSettings.visibility.groupAuras = "combat"
    auraButton.SetMouseMotionEnabled = function() calls = calls + 1 error("locked") end
    local second = env.CreateFrame("Frame", nil, debuffLane)
    second.SetMouseMotionEnabled = auraButton.SetMouseMotionEnabled
    debuffGroup.opts.initializeFrame(second)
    calls = 0
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(calls == 1 and pf.auraMouseStale, "locked: one refused call, not one per button")
    auraButton.SetMouseMotionEnabled, second.SetMouseMotionEnabled = set, set
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(auraButton.mouseMotion and second.mouseMotion and not pf.auraMouseStale, "unlocked: set on the next try")
end
ui:emit("PLAYER_REGEN_DISABLED")
assert(not auraButton.mouseMotion)
ui:emit("PLAYER_REGEN_ENABLED")
assert(auraButton.mouseMotion)
-- the Tooltips module off: the icons show their tooltips, as on Blizzard's frames, in a fight too
tooltipSettings.enabled = false
ui:emit("PLAYER_REGEN_DISABLED")
assert(auraButton.mouseMotion, "Tooltips off: Blizzard's way, always")
ui:emit("PLAYER_REGEN_ENABLED")
tooltipSettings.enabled = true
pf.ApplyAuraMouse(true)
-- (GitHub #302) Always: the answer never changes, so a fight's start leaves every aura button alone
do
    tooltipSettings.visibility.groupAuras = "always"
    pf.ApplyAuraMouse(true)
    local calls, set = 0, auraButton.SetMouseMotionEnabled
    auraButton.SetMouseMotionEnabled = function(self, on) calls = calls + 1 return set(self, on) end
    ui:emit("PLAYER_REGEN_DISABLED")
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(calls == 0 and auraButton.mouseMotion, "Always: no button touched as a fight starts or ends")
    auraButton.SetMouseMotionEnabled = set
    tooltipSettings.visibility.groupAuras = "combat"
    pf.ApplyAuraMouse(true)
end
local highlight = a.AuraHighlight.container
local highlightKey, highlightSlot = next(highlight.auraSlots)
assert(highlightSlot.filter == "HARMFUL|RAID" and highlightSlot.enabled)
party.classic.dispelHighlight = "all"
pf:Refresh()
assert(highlight.auraSlots[highlightKey].enabled and highlightSlot.filter == "HARMFUL|RAID_PLAYER_DISPELLABLE")
-- (david_ziloth 12-12) a unit you can't help (an enemy target, a mind-controlled friend): the slot goes off,
-- back on when you can help it again; a look built while it is an enemy starts off
do
    local side = pf.DispelHighlightSide
    side(a, true)
    assert(not highlight.auraSlots[highlightKey].enabled, "an enemy: no highlight")
    side(a, true)
    assert(not highlight.auraSlots[highlightKey].enabled)
    pf.DispelHighlight(a, "mine", false, nil, 30)   -- (a new look while it is an enemy)
    for _, slot in pairs(highlight.auraSlots) do assert(not slot.enabled, "built for an enemy: off") end
    side(a, false)
    local on = 0
    for _, slot in pairs(highlight.auraSlots) do if slot.enabled then on = on + 1 end end
    assert(on == 1, "a friend again: the current look on")
    party.classic.dispelHighlight = "all"
    pf:Refresh()
end
-- Dispel Highlight's places: Border, Health Bar or both, each look a slot of its own, coloured by Blizzard
do
    local classic = party.classic
    local function Slot()
        pf:Refresh()
        local on
        for _, slot in pairs(highlight.auraSlots) do
            if slot.enabled then assert(not on, "one look at a time"); on = slot end
        end
        return on
    end
    local function Count(button)
        local n = 0
        for _ in pairs(button.dispelTextures) do n = n + 1 end
        return n
    end
    local row
    for _, entry in ipairs(holder.settings) do if entry.name == "Dispel Highlight" then row = entry end end
    local function Ticked() return table.concat(row.get(), ",") end
    local function Click(value) row.set(nil, value) end
    assert(row.values[1].value == "off" and row.values[4].isDivider)

    -- saved values from before the bar keep the border
    classic.dispelHighlight = "mine"
    assert(Ticked() == "border,mine")
    local edge = Slot()
    local pieces = Count(edge.frame)
    assert(edge.frame.FlareUI_HighlightBorder and not edge.frame.FlareUI_DispelBar and edge.filter == "HARMFUL|RAID")

    Click("bar")
    assert(Ticked() == "border,bar,mine")
    local both = Slot()
    local fill = both.frame.FlareUI_DispelBar.Tex
    assert(Count(both.frame) == pieces + 1 and both ~= edge)
    local opts = both.frame.dispelTextures[fill]
    assert(opts.style == 2 and opts.showWhenHarmful and not opts.showWhenHelpful)
    assert(not fill:IsShown(), "hidden until Blizzard shows it")
    local _, _, blue = opts.customDispelColorMap.Magic:GetRGB()
    assert(blue == 1 and opts.customDispelColorMap.Poison and opts.customDispelColorMap.Curse and opts.customDispelColorMap.Disease)

    Click("border")
    assert(Ticked() == "bar,mine")
    local bar = Slot()
    assert(Count(bar.frame) == 1 and not bar.frame.FlareUI_HighlightBorder)
    Click("all")
    assert(Ticked() == "bar,all" and Slot() == bar and bar.filter == "HARMFUL|RAID_PLAYER_DISPELLABLE")

    -- the last place unticked is Off, and whose dispels count is kept for the next one
    Click("bar")
    assert(Ticked() == "off" and not Slot())
    Click("border")
    assert(classic.dispelHighlight == "all" and Slot() == edge, "the look from before comes back")
    Click("off")
    assert(Ticked() == "off")
    Click("mine")
    assert(classic.dispelHighlight == "mine", "picking whose dispels turns the border on")
    Click("off")
    assert(classic.dispelHighlight == "off")
    row.set(nil, row.default, true)
    assert(classic.dispelHighlight == row.default, "Reset Settings")

    classic.dispelHighlight = "all"
    pf:Refresh()
end
party.classic.hideBuffs = "30"
pf:Refresh()
assert(buffLane.groups[buffKey].candidates.maxDuration == 30)
unit.party1.far = true
a:RunScript("OnEvent", "UNIT_IN_RANGE_UPDATE", "party1")
assert(buffLane.groups[buffKey].enabled == false and buffLane.groups[buffKey].candidates.maxDuration == 30, "out of sight: the filtered row goes")
unit.party1.far = false
a:RunScript("OnEvent", "UNIT_IN_RANGE_UPDATE", "party1")
assert(buffLane.groups[buffKey].enabled and buffLane.groups[buffKey].candidates.maxDuration == 30, "back with its filter")
-- Always Show: its row needs plain rules, so it has a container of its own, on past the buffs
do
    local oldAuras = ns.db.profile.auras
    ns.db.profile.auras = ns.db.profile.auras or {}
    local HA = ns.HiddenAuras
    assert(not a.AuraPos["RIGHT+"], "none made until it is needed")
    HA.Add(1243, "shown")
    pf:Refresh()
    local extra = a.AuraPos["RIGHT+"].container
    local _, always = next(extra.groups)
    assert(extra:IsShown() and always.filter == "HELPFUL" and always.candidates.includeSpellIDs[1243])
    assert(extra.auraPolicy == 0 and a.AuraPos.RIGHT.container.auraPolicy == 1, "plain rules beside Blizzard's")
    assert(extra.unit[1] == "party1")
    local _, over = extra:GetPoint()
    assert(over == a.AuraPos.RIGHT.container)
    for key, group in pairs(a.AuraPos.RIGHT.container.groups) do
        assert(not key:find("always") or not group.enabled, "not in the first one too")
    end
    -- stacked past the buffs, the other kind clears the second container's own line
    local buffs, debuffs, outer = party.classic.buffs, party.classic.debuffs, party.classic.auraOuter
    party.classic.buffs, party.classic.debuffs, party.classic.auraOuter = "ABOVE_WIDE", "ABOVE", "debuffs"
    pf:Refresh()
    assert(a.AuraPos["ABOVE_WIDE+"].lineOwn)
    local _, under = a.AuraStackStrip:GetPoint(3)
    assert(under == a.AuraPos["ABOVE_WIDE+"].container)
    assert(a.AuraStackStrip.template == "DisableUntrustedLayoutScriptsTemplate"
        and under.template:find("DisableUntrustedLayoutScriptsTemplate", 1, true), "both may be anchored to a container")
    party.classic.buffs, party.classic.debuffs, party.classic.auraOuter = buffs, debuffs, outer
    HA.Remove(1243, "shown")
    pf:Refresh()
    assert(not extra:IsShown() and not always.enabled)
    ns.db.profile.auras = oldAuras
end
-- a member under Mind Control: no dispel type icons until they are back
do
    local look = ns.AuraLook
    local seen
    ns.AuraLook = { DispelSide = function(f, hidden) if f == a then seen = hidden end end }
    unit.party1.hostile = true
    a:RunScript("OnEvent", "UNIT_FACTION", "party1")
    assert(seen == true)
    unit.party1.hostile = nil
    a:RunScript("OnEvent", "UNIT_FLAGS", "party1")
    assert(seen == false)
    -- (12-16, F5) the same flags again (a pull: every member fires it): nothing redone
    seen = nil
    a:RunScript("OnEvent", "UNIT_FLAGS", "party1")
    assert(seen == nil, "flags unchanged: no repaint")
    unit.party1.hostile = true
    a:RunScript("OnEvent", "UNIT_FLAGS", "party1")
    assert(seen == true, "charmed: repainted")
    unit.party1.hostile = nil
    a:RunScript("OnEvent", "UNIT_FLAGS", "party1")
    ns.AuraLook = look
end
-- a side on its own takes the tile's whole width; both sides used, half each
do
    local function Line(pos)
        local v = a.AuraPos[pos].container.lineSize
        return type(v) == "table" and v[1] or v
    end
    party.classic.buffs, party.classic.debuffs = "ABOVE", "ABOVE_RIGHT"
    pf:Refresh()
    local half = Line("ABOVE")
    party.classic.debuffs = "BELOW"
    pf:Refresh()
    assert(Line("ABOVE") > half and Line("BELOW") == Line("ABOVE"), "nothing beside it")
    -- Above the Frame: as many as Max Buffs says, on lines the tile's width long
    local function Max(pos)
        for _, group in pairs(a.AuraPos[pos].container.groups) do
            if group.enabled and group.maxFrameCount > 0 then return group.maxFrameCount end
        end
    end
    local amount, width = party.classic.buffAmount, party.classic.width
    party.classic.buffs, party.classic.debuffs, party.classic.buffAmount = "ABOVE_WIDE", "BELOW", 2
    pf:Refresh()
    local narrow = Line("ABOVE_WIDE")
    assert(Max("ABOVE_WIDE") == 2, "Max Buffs")
    party.classic.width, party.classic.buffAmount = (width or 200) + 120, 9
    pf:Refresh()
    assert(Max("ABOVE_WIDE") == 9 and Line("ABOVE_WIDE") > narrow, "a wider tile, a longer line")
    -- Buffs per Row: unset or at the top keeps the line; a set number narrows it
    do
        local st = party.classic
        local wide = Line("ABOVE_WIDE")
        local fit = assert(pf.RowFit(st, false, a), "beside the frame: a top")
        local row = pf.PerRowSetting(function() return st end, function() return a end,
            function(key) return function(_, value) st[key] = value; pf:Refresh() end end, false)
        ns.ApplyLiveMax(row)
        assert(row.maxValue == math.max(2, fit) and row.get() == fit and not row.hidden(), "top = fit: " .. fit)
        row.set(nil, fit)
        assert(st.buffPerRow == nil and Line("ABOVE_WIDE") == wide, "the top keeps today's look")
        local size = ns.AuraSize(st, false, 18)
        row.set(nil, 2)
        assert(st.buffPerRow == 2 and Line("ABOVE_WIDE") == 2 * (size + 2) - 2, "two to a row: " .. tostring(Line("ABOVE_WIDE")))
        assert(pf.PerRow({ buffPerRow = 2 }, true, 6) == 6, "Buffs per Row leaves the debuffs alone")
        assert(pf.TileAmount({ buffAmount = 9 }, true) == pf.TileAmountDefault(), "an unset Max Debuffs is its own default")
        -- both kinds in one place: the one still filling the row keeps it whole
        assert(pf.CapRow({ buffs = "BELOW", debuffs = "BELOW", buffPerRow = 2 }, "BELOW", 18, 6, 120) == 6)
        assert(select(2, pf.CapRow({ buffs = "BELOW", debuffs = "BELOW", buffPerRow = 2, debuffPerRow = 3 }, "BELOW", 18, 6, 120)) == 3 * 20 - 2)
        row.set(nil, row.default, true)
        assert(st.buffPerRow == nil, "a reset clears it")
        -- inside the frame (a fixed grid) the row hides
        assert(pf.RowFit({ buffs = "INSIDE_TOP" }, false) == nil)
    end
    party.classic.buffAmount, party.classic.width = amount, width
    pf:Refresh()
end
party.classic.buffs, party.classic.debuffs, party.classic.auraOuter = "ABOVE_WIDE", "ABOVE", "buffs"
pf:Refresh()
assert(a.AuraPos.ABOVE_WIDE.container:IsShown() and not buffLane:IsShown() and a.AuraStackStrip)
assert(not buffLane.groups[buffKey].enabled and buffLane.groups[buffKey].maxFrameCount == 0)

unit.party1.health, unit.party1.heal, unit.party1.absorb = 40, 15, 10
a:RunScript("OnEvent", "UNIT_HEALTH", "party1")
a:RunScript("OnEvent", "UNIT_HEAL_PREDICTION", "party1")
assert(a.Health:GetValue() == 80, "Health and prediction changes are coalesced until the next frame")
for _, frame in ipairs(ui.widgets) do
    if frame:IsVisible() then frame:RunScript("OnUpdate", 0.1) end
end
assert(a.Health:GetValue() == 40 and a.HealBar:GetValue() == 15 and a.AbsorbBar:GetValue() == 10)
-- (12-16, F1) a health tick redraws the overlays only while a heal or shield is there
do
    local function flush()
        for _, frame in ipairs(ui.widgets) do
            if frame:IsVisible() then frame:RunScript("OnUpdate", 0.1) end
        end
    end
    local reads, SetMax = 0, a.HealBar.SetMinMaxValues
    a.HealBar.SetMinMaxValues = function(...) reads = reads + 1 return SetMax(...) end
    unit.party1.health = 45
    a:RunScript("OnEvent", "UNIT_HEALTH", "party1"); flush()
    assert(reads == 1, "a heal is incoming: the overlays follow the health")
    unit.party1.heal, unit.party1.absorb = 0, 0
    a:RunScript("OnEvent", "UNIT_HEAL_PREDICTION", "party1"); flush()
    assert(reads == 2 and a.predArmed == false, "the heal landed: nothing left to draw")
    unit.party1.health = 50
    a:RunScript("OnEvent", "UNIT_HEALTH", "party1"); flush()
    assert(reads == 2 and a.Health:GetValue() == 50, "a health tick alone skips the overlays")
    unit.party1.absorb = 10
    a:RunScript("OnEvent", "UNIT_ABSORB_AMOUNT_CHANGED", "party1")
    a:RunScript("OnEvent", "UNIT_HEALTH", "party1"); flush()
    assert(reads == 3 and a.AbsorbBar:GetValue() == 10, "a shield with a health tick in the same frame: drawn")
    unit.party1.heal, unit.party1.absorb, unit.party1.health = 15, 10, 40
    a:RunScript("OnEvent", "UNIT_HEAL_PREDICTION", "party1"); a:RunScript("OnEvent", "UNIT_HEALTH", "party1"); flush()
    a.HealBar.SetMinMaxValues = SetMax
end
unit.party1.power = 14
a:RunScript("OnEvent", "UNIT_POWER_UPDATE", "party1")
assert(a.Power:GetValue() == 14)
unit.party1.far, unit.party1.phase = true, 1
a:RunScript("OnEvent", "UNIT_PHASE", "party1")
a:RunScript("OnEvent", "UNIT_IN_RANGE_UPDATE", "party1")
assert(a:GetAlpha() == 0.45 and a.StatusIcon:IsShown())
unit.party1.distance = 100000
a:RunScript("OnEvent", "UNIT_IN_RANGE_UPDATE", "party1")
assert(not a.StatusIcon:IsShown())
unit.party1.far, unit.party1.phase, unit.party1.mark = false, nil, 4
ui:emit("RAID_TARGET_UPDATE")
assert(a.RaidIcon:IsShown() and a.RaidIcon.raidMark == 4)
ui.targetUnit = "party1"
ui:emit("PLAYER_TARGET_CHANGED")
assert(a.TargetHighlight:GetAlpha() > 0 and b.TargetHighlight:GetAlpha() == 0)
unit.party1.ready = "waiting"
ui:emit("READY_CHECK")
assert(a.ReadyIcon:IsShown())
ui:emit("READY_CHECK_FINISHED")
assert(a.ReadyIcon:IsShown())
unit.party1.ready = nil
-- (03-group-frames #8) someone else in party1 during the hold: the last player's answer goes
unit.party1.guid = "GUID-newcomer"
pf.Tile.UpdateAll(a)
assert(not a.ReadyIcon:IsShown(), "a newcomer has no answer")
unit.party1.guid = nil
pf.Tile.UpdateAll(a)
ui:flushTimers()
assert(not a.ReadyIcon:IsShown())
a:RunScript("OnEnter")
assert(a.Highlight:IsShown() and env.GameTooltip.unit == "party1")
a:RunScript("OnLeave")
assert(not a.Highlight:IsShown() and not env.GameTooltip:IsShown())

-- Only Mana Power Bars outside Raid Style too
assert(b.Power:IsShown())
party.classic.powerManaOnly = true
pf:Refresh()
assert(a.Power:IsShown() and not b.Power:IsShown() and b.noPowerBar and not a.noPowerBar, "the hunter keeps it, the warrior doesn't")
party.classic.powerManaOnly = nil
pf:Refresh()
assert(b.Power:IsShown() and not b.noPowerBar)

party.style, party.orientation, party.raid.powerManaOnly = "raid", "HORIZONTAL", true
local originalWidth = a:GetWidth()
ui.combat = true
pf:Refresh()
assert(a:GetWidth() == originalWidth)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(a:GetWidth() == party.raid.width and holder:GetWidth() > a:GetWidth())
assert(a.Power:IsShown() and not b.Power:IsShown(), "Raid Style's mana-only excludes warriors")
-- Raid Style: all three text places, as Classic, with no name in them
local slotTexts = a.btTexts.health
for _, slot in ipairs({ "left", "middle", "right" }) do assert((slotTexts[slot]:GetText() or "") == "", slot .. ": empty to start, nothing left of Classic's") end
local function refreshHealth()
    pf:Refresh()
    a:RunScript("OnEvent", "UNIT_HEALTH", "party1")
    for _, frame in ipairs(ui.widgets) do
        if frame:IsVisible() then frame:RunScript("OnUpdate", 0.1) end
    end
end
-- a pick made with the old Centre-only picker stays in the middle
ns.BarText.Toggle(party.raid, "health", "middle", "tile", "percent", false, nil, nil, "party")
refreshHealth()
assert((slotTexts.middle:GetText() or ""):find("%%") and slotTexts.middle:IsShown(), "the Centre pick: " .. tostring(slotTexts.middle:GetText()))
assert((slotTexts.right:GetText() or "") == "")
ns.BarText.Toggle(party.raid, "health", "left", "partytile", "max", false, nil, nil, "party")
ns.BarText.Toggle(party.raid, "health", "right", "partytile", "value", false, nil, nil, "party")
refreshHealth()
assert(slotTexts.right == a.HealthText and (slotTexts.right:GetText() or "") ~= "" and (slotTexts.left:GetText() or "") ~= "")
local function spot(fs) local p, anchor, r, _, dy = fs:GetPoint() return p, anchor, r, dy end
local lp, lf, lr, ly = spot(slotTexts.left)
assert(lp == "LEFT" and lf == a.Health and lr == "LEFT" and ly == -4, "under the name on top of the tile")
assert(select(1, spot(slotTexts.middle)) == "CENTER" and select(1, spot(slotTexts.right)) == "RIGHT")
assert(select(2, a.Name:GetPoint()) == a.RoleIcon and a.Name:IsShown() and a.Name:GetText() == "Mira Reed", "the name stays on top, beside the role icon")
-- no names in the list, and no level; the party's Show Name keeps deciding
for _, v in ipairs(ns.BarText.Values("health", "partytile")) do assert(v.value ~= "fullname" and v.value ~= "firstname") end
-- a slim power bar: its texts at the health bar's foot
ns.BarText.Toggle(party.raid, "power", "left", "partytile", "percent", false, nil, nil, "party")
party.raid.powerHeight = 6
pf:Refresh()
assert(a.btTexts.power.left:GetPoint() == "BOTTOMLEFT" and select(2, a.btTexts.power.left:GetPoint()) == a.Health)
assert(a.btTexts.power.middle:GetPoint() == "BOTTOM")
party.raid.powerHeight = 12
pf:Refresh()
assert(a.btTexts.power.left:GetPoint() == "LEFT" and select(2, a.btTexts.power.left:GetPoint()) == a.Power)
party.raid.powerHeight = 6
-- Dead and Offline stay in the middle
unit.party1.offline = true
local connected = env.UnitIsConnected
env.UnitIsConnected = function(token) return token ~= "party1" and connected(token) end
refreshHealth()
assert((slotTexts.middle:GetText() or "") ~= "" and (slotTexts.left:GetText() or "") == "" and (slotTexts.right:GetText() or "") == "")
env.UnitIsConnected, unit.party1.offline = connected, nil
refreshHealth()
assert((slotTexts.left:GetText() or "") ~= "")
-- one Health Text and one Power Text row, whatever the style
local rows = { ["Health Text"] = 0, ["Power Text"] = 0 }
for _, entry in ipairs(holder.settings) do if rows[entry.name] then rows[entry.name] = rows[entry.name] + 1 end end
assert(rows["Health Text"] == 1 and rows["Power Text"] == 1)
holder.moved(holder, "Other", "CENTER", 20.6, -30)
libEdit.callbacks.layout("Other")
local point, _, _, x, y = holder:GetPoint()
assert(point == "CENTER" and x == 21 and y == -30)

-- Show Target Markers: off to start; on, the raid marker over the target tile's right border
local token = targetTile.fuiUnit
unit[token].mark = 8
ui:emit("RAID_TARGET_UPDATE")
assert(not targetTile.RaidIcon:IsShown(), "off to start")
local row, seenBorder
for _, entry in ipairs(holder.settings) do
    if entry.name == "Target Border" then seenBorder = true end
    if entry.name == "Show Target Markers" then row = assert(seenBorder and entry, "after the sliders and dropdowns") end
end
assert(row and row.default == false and row.get() == false)
row.set(nil, true)
assert(party.classic.targetMarkers == true, "the dialog was built for Classic")
party.raid.targetMarkers = true
pf:Refresh()
assert(targetTile.RaidIcon:IsShown() and targetTile.RaidIcon.raidMark == 8)
local point2, anchor2, relative2, offX = targetTile.RaidIcon:GetPoint()
assert(point2 == "CENTER" and anchor2 == targetTile.Body and relative2 == "RIGHT" and offX == 0, "half over the right border")
local nameEnd = select(4, targetTile.Name:GetPoint(2))
unit[token].mark = nil
ui:emit("RAID_TARGET_UPDATE")
assert(not targetTile.RaidIcon:IsShown())
unit[token].mark = 1
targetTile:RunScript("OnEvent", "UNIT_TARGET", "party1")
assert(targetTile.RaidIcon:IsShown() and targetTile.RaidIcon.raidMark == 1, "a new target's")
do   -- Left of the Frame: both beside the frame on its left, target on top, the marker on the outer (left) border
    party.targetPlace, party.petPlace = "LEFT", "LEFT"
    pf:Refresh()
    local tp, _, tRel, tx = targetTile:GetPoint()
    assert(tp == "TOPRIGHT" and tRel == "TOPLEFT" and tx < 0, "the target left of the frame, on top")
    local pp, _, pRel, px = pet:GetPoint()
    assert(pp == "BOTTOMRIGHT" and pRel == "BOTTOMLEFT" and px < 0, "the pet left of the frame, under the target")
    assert(select(3, targetTile.RaidIcon:GetPoint()) == "LEFT", "the marker on the side away from the frame")
    -- the target alone there: centred on the frame
    party.petPlace = "BOTTOM"
    pf:Refresh()
    tp, _, tRel = targetTile:GetPoint()
    assert(tp == "RIGHT" and tRel == "LEFT")
    party.targetPlace, party.petPlace = nil, nil
    pf:Refresh()
    assert(select(3, targetTile.RaidIcon:GetPoint()) == "RIGHT", "back on the right")
end
do   -- Below the frame: the pet and the target right under it, and down while the owner's cast bar shows
    local style = party[party.style]
    local wasPosition, wasCast = style.castbarPosition, style.castbar
    party.petPlace, party.targetPlace = "BOTTOM", "BOTTOM"
    style.castbarPosition, style.castbar = "BOTTOM", true
    a.Cast:Hide()
    pf:Refresh()
    local function Drop(f) return select(5, f.Body:GetPoint()) end
    local room = pet:GetHeight() - pet.Body:GetHeight()
    local top = select(5, pet:GetPoint())
    assert(room >= style.castHeight and Drop(pet) == 0 and Drop(targetTile) == 0, "no cast: right under the frame")
    assert(select(2, pet.Health:GetPoint()) == pet.Body and pet.Body:GetWidth() == pet:GetWidth(), "what shows hangs on the body")
    -- in a fight: only the body moves, the secure buttons stay
    ui.combat = true
    local moved = 0
    local petSet, targetSet = pet.SetPoint, targetTile.SetPoint
    pet.SetPoint = function(...) moved = moved + 1 return petSet(...) end
    targetTile.SetPoint = function(...) moved = moved + 1 return targetSet(...) end
    local height = pet:GetHeight()
    a.Cast:Show()
    assert(Drop(pet) == -room and Drop(targetTile) == -room, "a cast: both below its bar")
    assert(Drop(env.FlareUI_PartyPet2) == 0, "another member's pet stays")
    a.Cast:Hide()
    assert(Drop(pet) == 0 and Drop(targetTile) == 0, "the cast over: back up")
    assert(moved == 0 and pet:GetHeight() == height and select(5, pet:GetPoint()) == top, "the buttons never moved")
    ui.combat = false
    pet.SetPoint, targetTile.SetPoint = nil, nil
    -- a layout during a cast keeps them down
    a.Cast:Show()
    pf:Refresh()
    if a.Cast:IsShown() then assert(Drop(pet) == -room) else assert(Drop(pet) == 0) end
    a.Cast:Hide()
    -- Above, beside the frame or without the cast bar: no room, nothing moves
    for _, case in ipairs({ { "TOP", true, "BOTTOM" }, { "BOTTOM", false, "BOTTOM" }, { "BOTTOM", true, "RIGHT" } }) do
        style.castbarPosition, style.castbar, party.petPlace = case[1], case[2], case[3]
        pf:Refresh()
        assert(pet:GetHeight() == pet.Body:GetHeight(), "no room kept for a cast bar")
        a.Cast:Show()
        assert(Drop(pet) == 0)
        a.Cast:Hide()
    end
    style.castbarPosition, style.castbar = wasPosition, wasCast
    party.petPlace, party.targetPlace = nil, nil
    pf:Refresh()
end

ui.editing = true
libEdit.callbacks.enter()
local samples, skulls = 0, 0
for i = 0, 4 do
    local t = env["FlareUI_PartyTarget" .. i]
    if t and t:IsShown() then
        samples = samples + 1
        if t.RaidIcon:IsShown() then skulls = skulls + 1 assert(t.RaidIcon.raidMark == 8) end
    end
end
assert(samples > 0 and skulls > 0 and skulls < samples, "the sample enemies wear the skull, the sample friend nothing")
assert(holder:IsShown() and holder:GetAttribute("visibility") == nil)
assert(a:IsShown() and not a.unitWatched and a.Name:GetText() ~= "Mira Reed")
-- Dispel Highlight's sample wears the places picked, on one member
do
    local st = party.style == "raid" and party.raid or party.classic
    local old = st.dispelHighlight
    local function Worn(value)
        st.dispelHighlight = value
        pf:Refresh()
        local bars, borders = 0, 0
        for i = 0, 4 do
            local t = env["FlareUI_Party" .. i]
            if t and t.FlareUI_DispelBar and t.FlareUI_DispelBar:IsShown() then bars = bars + 1 end
            if t and t.HighlightSample and t.HighlightSample:IsShown() then borders = borders + 1 end
        end
        return bars .. "/" .. borders
    end
    assert(Worn("mine") == "0/1", Worn("mine"))
    assert(Worn("bar,mine") == "1/0", Worn("bar,mine"))
    assert(Worn("border,bar,all") == "1/1")
    assert(Worn("off,all") == "0/0")
    st.dispelHighlight = old
    pf:Refresh()
end
local sample = pf.SampleTile(env.UIParent, nil, nil, 1)
local w, h = pf.DrawSampleTile(sample)
assert(w == party.raid.width and h == party.raid.height and sample.Name:GetText() ~= "")
ui.editing = false
libEdit.callbacks.exit()
assert(a.unitWatched and a.Name:GetText() == "Mira Reed")
assert(targetTile.RaidIcon.raidMark == 1)
party.raid.targetMarkers = false
pf:Refresh()
assert(not targetTile.RaidIcon:IsShown() and select(4, targetTile.Name:GetPoint(2)) > nameEnd, "the name has its room back")

-- the Gamepad UI doubles the target highlight with a second copy; the mouse UI keeps one
local hl, isGamepad = a.TargetHighlight, ns.IsGamepadUI
ui:emit("PLAYER_TARGET_CHANGED")
assert(hl.Border:IsShown() and not hl.Border2:IsShown(), "mouse UI: one highlight")
ns.IsGamepadUI = function() return true end
ui:emit("PLAYER_TARGET_CHANGED")
assert(hl.Border:IsShown() and hl.Border2:IsShown(), "Gamepad UI: the second copy shows")
assert(hl.Border2:GetBackdrop() ~= nil, "the second copy has the border art")
ns.IsGamepadUI = isGamepad
ui:emit("PLAYER_TARGET_CHANGED")
assert(not hl.Border2:IsShown())

-- Show Level puts the level before Name Above Frames too, not in the ring styles
do
    local st, shown = party.classic, party.classic.showLevel
    local tile = setmetatable({ NameAboveText = a:CreateFontString() }, { __index = a })
    local function text(level, ring, sample)
        st.nameAbove, st.showLevel, tile.ringKind = "left:firstname", level, ring
        pf.SetNameAbove(tile, sample)
        return tile.NameAboveText:GetText()
    end
    local db = pf.NameAboveDb(tile)
    local old, oldLevel = db.nameAbove, db.showLevel
    if db ~= st then st = db end
    assert(text(true):find("42|r Mira", 1, true), "the level before the name")
    assert(text(false) == "Mira")
    assert(text(true, "party") == "Mira", "ring styles: the disc has it")
    tile.ringKind = nil
    assert(text(true, nil, { name = "Zorgath", level = 60 }) == "|cffffd10060|r Zorgath")
    db.nameAbove, db.showLevel = old, oldLevel
    party.classic.showLevel = shown
end

-- Forever Style's name box: Show Name picks which name, as in Raid Style
do
    local tile = { index = 1, btTexts = { health = {}, power = {} } }
    local full = ns.BarText.FullOf
    assert(full("lastname") == "lastname" and full("firstname") == false and full("fullname") == true)
    local found
    for _, item in ipairs(holder.settings) do if item.name == "Show Name" then found = (found or 0) + 1 end end
    assert(found == 1, "one Show Name row")
end

-- a secret PvP flag (battlegrounds): the crest is drawn and the flag sets its alpha, unread
do
    local icon, member = a.PvPIcon, unit[a.fuiUnit]
    local alpha
    local raidIcons = party.raid.icons
    party.raid.icons = { pvp = { shown = true } }   -- (the style on now)
    function icon:SetAlphaFromBoolean(value) alpha = value end
    member.pvp = true
    pf.UpdatePvP(a)
    assert(icon:IsShown() and alpha == nil)
    member.pvp = "hidden"
    pf.UpdatePvP(a)
    assert(icon:IsShown() and alpha == "hidden")
    icon:SetAlpha(0)
    member.pvp = true
    pf.UpdatePvP(a)
    assert(icon:IsShown() and icon:GetAlpha() == 1)
    icon.SetAlphaFromBoolean = nil
    member.pvp = "hidden"
    pf.UpdatePvP(a)
    assert(not icon:IsShown())
    member.pvp = false
    pf.UpdatePvP(a)
    assert(not icon:IsShown())
    party.raid.icons = raidIcons
end

-- a tile with Elite & Rare (the boss frames'): the dragon, the border bronze for every unit (11-26: no
-- gold or silver any more); no dragon for the rest and in the ring styles
do
    local tile = { fuiUnit = a.fuiUnit, Border = env.CreateFrame("Frame", nil, a), Overlay = env.CreateFrame("Frame", nil, a), ClassIcon = a:CreateTexture() }
    local function dragon() return tile.FUIDragon and tile.FUIDragon.kind end
    local classify, kind = env.UnitClassification, nil
    env.UnitClassification = function() return kind end
    tile.Border:SetBackdropBorderColor(0.1, 0.2, 0.3, 1)
    -- the border keeps whatever colour it had: the dragon alone shows the rank
    local function at()
        pf.UpdateClassIcon(tile)
        local r, g, b = tile.Border:GetBackdropBorderColor()
        return r == 0.1 and g == 0.2 and b == 0.3
    end
    kind = "worldboss"
    assert(at() and dragon() == "Boss" and not tile.ClassIcon:IsShown())
    kind = "rareelite"
    assert(at() and dragon() == "Rare")
    tile.ringKind = "boss"
    assert(at() and dragon() == nil)
    tile.ringKind, kind = nil, "normal"
    assert(at() and dragon() == nil)
    env.UnitClassification = classify
end

-- raid-style tiles: aggro held is a steady border; the health bar flashes when a
-- tank is about to LOSE aggro (2) and anyone else is about to GET it (1)
do
    local style, threat = party.style, env.UnitThreatSituation
    party.style = "raid"
    ui.combat = false
    pf:Refresh()
    env.UnitThreatSituation = function(first, second) local u = unit[second or first]; return u and u.threat end
    local function hit(tile, token, status)
        unit[token].threat = status
        ui:emit("UNIT_THREAT_SITUATION_UPDATE", token)
        local flash, pulse = tile.FlareUI_ThreatFlash, tile.Border.FlareUI_Pulse
        return flash ~= nil and flash.fuiOn == true, pulse ~= nil and pulse:IsPlaying()
    end
    -- a damage dealer (party1): flashes about to pull, steady once it has aggro
    local flash, pulsing = hit(a, "party1", 1)
    assert(flash, "damage dealer about to get aggro flashes")
    flash, pulsing = hit(a, "party1", 3)
    assert(not flash and not pulsing and a.Border.fuiGlow == true and a.Border:GetAlpha() == 1, "has aggro: steady")
    -- the tank (party2): flashes about to lose it, never for about to get it
    flash = hit(b, "party2", 2)
    assert(flash, "tank about to lose aggro flashes")
    flash, pulsing = hit(b, "party2", 3)
    assert(not flash and not pulsing, "tank holding aggro: steady, no flash")
    assert(not hit(b, "party2", 1), "a tank above the tank is not a warning")
    -- no roles set: nobody is a tank
    unit.party2.role = "NONE"
    assert(hit(b, "party2", 1) and not hit(b, "party2", 2))
    unit.party2.role = "TANK"
    -- other styles keep the pulse and the status-1 flash only
    party.style = "classic"
    pf:Refresh()
    flash, pulsing = hit(a, "party1", 3)
    assert(not flash and pulsing, "classic style: aggro still pulses")
    assert(hit(b, "party2", 1) and not hit(b, "party2", 2))
    -- the raid frames and main tanks (owned tiles) keep the raid look whatever the party's style;
    -- flag carriers and boss frames (classic tiles) the classic one
    do
        local function look()
            pf.Tile.UpdateThreat(a)
            local pulse = a.Border.FlareUI_Pulse
            return pulse ~= nil and pulse:IsPlaying() or false
        end
        a.ctx = { Settings = function() return {} end }
        unit.party1.threat = 3
        assert(not look() and a.Border.fuiGlow == true, "raid tile in a classic party: steady")
        a.ctx.classic, a.ctx.hostile = true, true
        assert(look(), "flag carrier: the classic pulse")
        a.ctx = nil
        assert(look(), "the party's own tiles follow its style")
    end
    hit(a, "party1", nil)
    hit(b, "party2", nil)
    party.style, env.UnitThreatSituation = style, threat
    pf:Refresh()
end
-- a new unit re-points only the containers in use; a hidden one takes it when shown
do
    local shownC, hiddenC
    for _, entry in pairs(a.AuraPos) do
        if entry.container:IsShown() then shownC = shownC or entry.container else hiddenC = hiddenC or entry.container end
    end
    assert(shownC and hiddenC)
    local old, before = a.fuiUnit, hiddenC.unit
    pf.Tile.SetUnit(a, "party4")
    assert(shownC.unit[1] == "party4" and hiddenC.unit == before, "hidden containers are left alone")
    pf.Tile.SetUnit(a, old)
end
-- classic tiles: the name stops short of numbers in the middle, as on the unit frames
do
    local style, text = party.style, party.classic.barText
    party.style = "classic"
    party.classic.barText = { health = { left = { firstname = 1 }, middle = { percent = 1 }, right = {} } }
    pf:Refresh()
    local middle = a.btTexts and a.btTexts.health and a.btTexts.health.middle
    local stops
    for i = 1, a.Name:GetNumPoints() do
        local p, anchor = a.Name:GetPoint(i)
        if p == "RIGHT" and anchor == middle then stops = true end
    end
    assert(middle and stops, "the name ends before the centred numbers")
    party.style, party.classic.barText = style, text
    pf:Refresh()
end
-- Two-Line Text on the party tiles (Classic style): the name above the numbers, then one line
-- again; Raid Style keeps its name on top of the tile
do
    local function Y(fs) for k = 1, #(fs.points or {}) do local y = select(5, fs:GetPoint(k)); if y and y ~= 0 then return y end end return 0 end
    local wasStyle = party.style
    party.style = "classic"
    party.classic.twoLineText = true
    pf:Refresh()
    assert(a.Name:IsShown() and Y(a.Name) > 0 and Y(a.HealthText) < 0, "party: name above, numbers under")
    party.classic.twoLineText = nil
    pf:Refresh()
    assert(Y(a.Name) == 0 and Y(a.HealthText) == 0, "party: one line again")
    -- the name and its numbers sharing the Centre: both centred on two lines; on one line the
    -- numbers move to a free side
    local savedText = party.classic.barText
    party.classic.barText = { health = { left = {}, middle = { fullname = 1, percent = 2 }, right = {} } }
    party.classic.twoLineText = true
    pf:Refresh()
    local mid = a.btTexts.health.middle
    assert((a.Name:GetPoint(1)) == "CENTER" and (mid:GetPoint(1)) == "CENTER", "party: both lines centred")
    assert(Y(a.Name) > 0 and Y(mid) < 0 and a.btSlots.health.middle.percent)
    party.classic.twoLineText = nil
    pf:Refresh()
    assert(a.btSlots.health.right.percent and not a.btSlots.health.middle.percent, "party: one line, numbers off the name")
    party.classic.barText = savedText
    party.style = wasStyle
    pf:Refresh()
end
-- Growth Centre in a row: the members there close up, centred on the party frame, in a fight too
do
    local was = { party.orientation, party.grow, party.showPlayer }
    -- the secure handler, as plain Lua: an attribute change runs _onattributechanged
    local setAttribute = Widget.SetAttribute
    function Widget:SetAttribute(key, value)
        setAttribute(self, key, value)
        local snippet = key ~= "_onattributechanged" and self:GetAttribute("_onattributechanged")
        if snippet then
            setfenv(assert(loadstring(snippet)), setmetatable({ self = self, name = key, value = value }, { __index = env }))()
        end
    end
    function Widget:SetFrameRef(key, frame) self.frameRefs = self.frameRefs or {}; self.frameRefs[key] = frame end
    function Widget:GetFrameRef(key) return self.frameRefs and self.frameRefs[key] end
    env.SecureHandlerSetFrameRef = Widget.SetFrameRef
    env.RegisterAttributeDriver = function(frame, key, rule)
        frame:SetAttribute(key, env.UnitExists(assert(rule:match("@([^,]+)"))) and "1" or "0")
    end
    party.orientation, party.showPlayer, party.grow = "HORIZONTAL", true, "DOWN"
    pf:Refresh()
    local tiles = { [0] = env.FlareUI_Party0, env.FlareUI_Party1, env.FlareUI_Party2, env.FlareUI_Party3, env.FlareUI_Party4 }
    local function X(f) return select(4, f:GetPoint()) end
    local function row(list)
        local xs = {}
        for _, i in ipairs(list) do xs[#xs + 1] = X(tiles[i]) end
        table.sort(xs)
        return xs
    end
    local full = row({ 0, 1, 2, 3, 4 })
    local ox, dx = full[1], full[2] - full[1]
    assert(dx > 0 and not holder.Centrer, "Right: one after another, no centrer made")
    party.grow = "CENTER"
    assert(pf.Centred())
    pf:Refresh()
    local c = holder.Centrer
    assert(c and c:GetFrameRef("m0") == tiles[0] and c:GetAttribute("centred"))
    -- you, party1 and party2 here: three in the middle of five places
    local xs = row({ 0, 1, 2 })
    assert(xs[1] == ox + dx and xs[2] == xs[1] + dx and xs[3] == xs[2] + dx, "centred: " .. table.concat(xs, ","))
    -- someone joins in a fight: the secure code moves them
    ui.combat = true
    unit.party3 = { name = "Tam", class = "MAGE", level = 40, health = 50, power = 50, role = "DAMAGER" }
    c:SetAttribute("state-m3", "1")
    xs = row({ 0, 1, 2, 3 })
    assert(xs[1] == ox + dx / 2 and xs[4] == xs[1] + 3 * dx, "four centred: " .. table.concat(xs, ","))
    unit.party3 = nil
    c:SetAttribute("state-m3", "0")
    xs = row({ 0, 1, 2 })
    assert(xs[1] == ox + dx, "back to three")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    -- Edit Mode shows every sample: the whole row, and the secure code stays out of it
    c:SetAttribute("editing", true)
    c:SetAttribute("state-m4", "1")
    assert(row({ 0, 1, 2 })[1] == ox + dx, "editing: the secure code doesn't move them")
    c:SetAttribute("state-m4", "0")
    -- in a column, a saved Centre lays out as Down
    party.orientation = "VERTICAL"
    assert(not pf.Centred())
    pf:Refresh()
    assert(not c:GetAttribute("centred"))
    party.orientation, party.grow, party.showPlayer = was[1], was[2], was[3]
    pf:Refresh()
    Widget.SetAttribute = setAttribute
end

-- Dispel Icons in Raid Style: "Centre of the Health Bar" (Centre, never Middle); Classic: on the portrait
do
    local row
    for _, entry in ipairs(holder.settings) do if entry.name == "Dispel Icons" then row = entry end end
    assert(row and row.generator, "Dispel Icons has its menu")
    local function choices()
        local seen = {}
        local menu = setmetatable({}, { __index = function() return function() end end })
        function menu:CreateRadio(text) seen[text] = true; return {} end
        row.generator(nil, menu, { set = function() end })
        return seen
    end
    local style = party.style
    party.style = "raid"
    local seen = choices()
    assert(seen["Centre of the Health Bar"] and not seen["Middle of the Health Bar"])
    party.style = "classic"
    assert(choices()["On the Portrait"])
    party.style = style
end
print("PASS: party frames live health, role/order, secure registration, pets, targets, Edit Mode and Centre growth")
