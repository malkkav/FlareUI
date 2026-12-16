local H = dofile("tools/tests/perf-helpers.lua")
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = {
    enabled = true, style = "square", swipe = "both", timer = "below", arrive = true, timerColor = true,
    font = { face = "Test Face", size = 11, flags = "NONE" }, countFont = {},
    buffs = { size = 30, perRow = 3, max = 5, spacing = 4, grow = "LEFT", wrap = "DOWN", font = {}, countFont = {} },
    debuffs = { size = 24, perRow = 4, max = 4, spacing = 3, grow = "RIGHT", wrap = "UP", font = {}, countFont = {} },
}
local wakes, reminders = 0, 0
local ns = {
    modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { auras = db } }, defaults = { profile = { auras = { buffs = {}, debuffs = {} } } },
    IsGamepadUI = function() return ui.gamepad == true end,
    EditPreviewing = function() return ui.editing == true end,
    OnEditFight = function(callback) ui.editFight = callback end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFont = function(frame, ...) frame:SetFont(...) end,
    ApplyShadow = noop, RawHide = function(frame) frame:Hide() end,
    Visibility = { Wake = function() wakes = wakes + 1 end },
    BuffReminders = { Refresh = function() reminders = reminders + 1 end },
    OrderEditSettings = noop,
}
env.ns = ns
env.C_AddOns.DoesAddOnExist = function() return true end
env.C_AddOns.IsAddOnLoaded = function() return ui.auraLoaded == true end
env.C_AddOns.LoadAddOn = function(name) assert(name == "Blizzard_AuraContainer"); ui.auraLoaded = true end
env.C_StringUtil = { CreateNumericRuleFormatter = function() end }
env.Enum = { CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1, Icon = 2, CustomAsset = 3 } }
env.AuraUtil = { SetAuraDispelTypeIcon = function(texture, kind) texture:SetAtlas("Dispel/" .. kind) end }
local editMode = { SettingType = { Dropdown = 1, Slider = 2, Expander = 3 }, callbacks = {} }
function editMode:AddFrame(holder, moved) holder.moved = moved end
function editMode:AddFrameSettings(holder, settings)
    if type(settings) == "function" then settings = settings(holder) end -- builders, as the library builds them
    holder.settings = settings
end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:Defer() return false end
function editMode:IsInEditMode() return false end
function editMode:RegisterCallback(event, callback)
    self.callbacks[event] = self.callbacks[event] or {}
    table.insert(self.callbacks[event], callback)
end
env.LibStub = function(name) assert(name == "FlareEditMode"); return editMode end
local weapon = { hasEnchant = true, timeLeft = 100000, enchantType = 1, enchantID = 100, charges = 5, enchantIconID = 999 }
env.C_Item = { GetWeaponEnchantInfo = function(slot) return slot == 0 and { weapon } or {} end }
env.GetInventoryItemTexture = function() return 123 end
env.GetCVarBool = function(name) return name == "displayTemporaryEnchantIcon" end
local anchors, nextAnchor = {}, 0
env.C_UnitAuras = {
    AddPrivateAuraAnchor = function(opts) nextAnchor = nextAnchor + 1; anchors[nextAnchor] = opts; return nextAnchor end,
    RemovePrivateAuraAnchor = function(id) assert(anchors[id]); anchors[id] = nil end,
}
H.loadCore(env, ns)
ns.AuraPolicy = { PlayerListLane = function(debuff) return { filter = debuff and "HARMFUL" or "HELPFUL" } end }
-- as in game: an aura container takes only frames made with Blizzard's layout template, in a fight or not
local layoutFrames, refuseAll = {}, false
ns.AuraPolicy.LayoutFrame = function(kind, parent)
    local frame = env.CreateFrame(kind, nil, parent)
    layoutFrames[frame] = true
    return frame
end

local Widget = getmetatable(env.UIParent)
local setPoint = Widget.SetPoint
function Widget:SetPoint(point, rel, ...)
    if type(rel) == "table" and rel.groups and (refuseAll or not layoutFrames[self]) then
        error("Anchoring disallowed as dependent object would inherit forbidden aspects")
    end
    return setPoint(self, point, rel, ...)
end
function Widget:SetDrawSwipe(value) self.drawSwipe = value end
function Widget:SetDrawEdge(value) self.drawEdge = value end
function Widget:SetUseCircularEdge(value) self.circular = value end
function Widget:SetReverse(value) self.reverse = value end
function Widget:SetEdgeTexture(texture) self.edge = texture end
function Widget:SetOffset(x, y) self.offset = { x, y } end
function Widget:SetSmoothing(value) self.smoothing = value end
function Widget:SetVertexColor(...) self.color = { ... } end
function Widget:SetSwipeTexture(texture) self.swipeTexture = texture end
dofile("tools/tests/fixtures/aura-containers.lua")(env)

env.BuffFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.DebuffFrame = env.CreateFrame("Frame", nil, env.UIParent)
ui:load("Modules/Auras.lua", ns)
local auras = ns.Auras
ui.gamepad = true
assert(not auras:ShouldLoad())
ui.gamepad = false
assert(auras:ShouldLoad())
auras:Init()
local buffs, debuffs = auras:GetFrame("buffs"), auras:GetFrame("debuffs")
local buffKey, debuffKey = buffs.groupKey, debuffs.groupKey
assert(ui.auraLoaded and not env.BuffFrame:IsShown() and not env.DebuffFrame:IsShown())
assert(buffs.container.unit[1] == "player" and buffs:GetWidth() == 98 and debuffs.container.corner[1] == "BOTTOMLEFT")
assert(buffs.container.groups.lead.enabled and buffs.container.groups.lead.layout.elementWidth == 30)
assert(buffs.container.groups[buffKey].maxFrameCount == 4 and debuffs.container.groups[debuffKey].filter == "HARMFUL")
assert(buffs.enchants[1].FlareUI_Icon:GetTexture() == 999 and buffs.enchants[1].FlareUI_Count:GetText() == "5")
assert(buffs.enchants[1].FlareUI_Duration:GetText() == "2m" and auras.KindFont("buffs", "countFont").face == "Test Face")
assert(anchors[debuffs.privateAnchors[4].anchorID].auraIndex == 4)

local function auraButton(holder)
    local frame = env.CreateFrame("Frame", nil, holder.container)
    -- Forever refuses scripts on Blizzard's aura buttons (7.2.5: "blocked by secret aspects")
    frame.HookScript = function() error("Cannot assign script handler (blocked by secret aspects)") end
    frame.SetScript = frame.HookScript
    holder.container.groups[holder.groupKey].opts.initializeFrame(frame)
    return frame
end
-- (12-16, performance audit U12) the player's UNIT_AURA is heard only while a button has Arrival Animation on
local arrivalEvents = auras.arrivalEvents
assert(not arrivalEvents:IsEventRegistered("UNIT_AURA"), "no button with Arrival Animation yet: not listening")
local buff, debuff = auraButton(buffs), auraButton(debuffs)
assert(arrivalEvents:IsEventRegistered("UNIT_AURA"), "a button with Arrival Animation: listening")
assert(buff.auraIcon == buff.FlareUI_Icon and buff.auraCooldown == buff.FlareUI_Cooldown)
assert(buff.arrival and buff.cancelClick == "RightButtonUp" and not debuff.cancelClick)
-- an aura re-applied (gone and back within half a second) skips Arrival Animation; a new one plays it.
-- Told by the player's UNIT_AURA removals, either order (the icon may show before the event reaches us)
do
    local arrive = buff.FlareUI_Arrive
    ui.time = 200
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 7 } })
    ui.time = 200.2
    arrive:Play(); arrive:RunScript("OnPlay")
    assert(not arrive:IsPlaying(), "a re-applied aura should not replay Arrival Animation")
    ui.time = 201
    arrive:Play(); arrive:RunScript("OnPlay")
    assert(arrive:IsPlaying(), "a new aura should play Arrival Animation")
    ui:emit("UNIT_AURA", "player", { addedAuras = { {} } })
    assert(arrive:IsPlaying(), "an aura arriving without one going should keep its animation")
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 8 } })
    assert(not arrive:IsPlaying(), "the removal arriving after the icon showed should stop it too")
    ui.time = 203
    arrive:Play(); arrive:RunScript("OnPlay")
    ui:emit("UNIT_AURA", "player", nil)
    assert(arrive:IsPlaying())
    arrive:Stop()
    ui.time = nil
end
-- (, 7.2.6) Blizzard's container redraws after the event: the animation comes off every button when an
-- aura goes, and goes back once only the last removal's timer is left
do
    local arrive = buff.FlareUI_Arrive
    ui.timers = {}
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 9 } })
    assert(buff.arrival == nil, "an aura going should take Arrival Animation off until the redraw")
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 10 } })
    assert(#ui.timers == 2)
    ui.timers[1].callback()
    assert(buff.arrival == nil, "an older timer should leave it off while another aura just went")
    local late = auraButton(buffs)
    assert(late.arrival == nil, "a button set up meanwhile should wait for the timer too")
    ui.timers[2].callback()
    assert(buff.arrival == arrive and late.arrival == late.FlareUI_Arrive, "the last timer should put it back")
    ui.timers = {}
end
-- (12-16) a fight: the buttons refuse the animation calls, so an aura going touches none, and a put-back waiting
-- from before the fight waits for its end
do
    local arrive = buff.FlareUI_Arrive
    local secret = false
    env.C_Secrets = { ShouldAurasBeSecret = function() return secret end }
    ui.timers = {}
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 11 } })
    assert(buff.arrival == nil and #ui.timers == 1)
    local putBack = ui.timers[1].callback
    secret = true
    ui.timers = {}
    ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { 12 } })
    assert(#ui.timers == 0, "in a fight an aura going sets no timer and touches no button")
    putBack()
    assert(buff.arrival == nil and #ui.timers == 1, "the put-back waits for the fight to end")
    secret = false
    ui.timers[1].callback()
    assert(buff.arrival == arrive, "and puts it back after")
    ui.timers, env.C_Secrets = {}, nil
end
do
    -- (12-16, U12) the last button with Arrival Animation switched off: the player's UNIT_AURA isn't heard any more
    local on = {}
    for b in pairs(auras.arriveButtons) do on[b] = true; auras.arriveButtons[b] = nil end
    auras.SyncArrivalEvent()
    assert(not arrivalEvents:IsEventRegistered("UNIT_AURA"), "Arrival Animation off everywhere: not listening")
    for b in pairs(on) do auras.arriveButtons[b] = true end
    auras.SyncArrivalEvent()
    assert(arrivalEvents:IsEventRegistered("UNIT_AURA"), "on again: listening")
end
do
    -- (12-16, B3) a buff's border is coloured once, never handed to Blizzard; a debuff's follows its type
    assert(buff.dispelTextures[buff.FlareUI_Border] == nil, "buff border: not a dispel-type texture")
    assert(buff.FlareUI_Border:IsShown(), "buff border shown")
    assert(debuff.dispelTextures[debuff.FlareUI_Border], "debuff border: coloured by its type")
    local options = debuff.dispelTextures[debuff.FlareUI_DispelIcon]
    local assets = options.customDispelAssetMap
    assert(options.style == env.Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset and not options.showWhenHelpful)
    assert(assets.Magic.asset == "RaidFrame-Icon-DebuffMagic" and assets.Curse and assets.Disease and assets.Poison)
    assert(not assets.Bleed and not assets.None, "nothing dispels a bleed")
end
-- a unit frame's type icons go while its unit is an enemy: Blizzard shows the icon, the frame's own mask
-- cuts it. A button that holds an aura is forbidden: nothing in it may be touched when the target changes
do
    local owner, look = env.CreateFrame("Frame", nil, env.UIParent), ns.AuraLook.ForUnit(24, true, false, "square", "both", "none", "target")
    local first, second = env.CreateFrame("Frame", nil, env.UIParent), env.CreateFrame("Frame", nil, env.UIParent)
    first.FlareUI_AuraOwner = owner
    ns.AuraLook.Style(first, look)
    local mask = owner.FlareUI_DispelMask
    assert(mask:GetParent() == owner and mask:GetTexture():find("WHITE8X8", 1, true))
    local function forbidden() error("calling 'SetAlpha' on bad self (Attempt to access forbidden object)") end
    for _, object in ipairs({ first, first.FlareUI_Overlay, first.FlareUI_DispelIcon }) do
        for _, method in ipairs({ "SetAlpha", "Show", "Hide", "SetShown", "SetTexture" }) do object[method] = forbidden end
    end
    ns.AuraLook.DispelSide(owner, true)
    assert(mask:GetTexture():find("Empty", 1, true), "an enemy: the icons are cut away")
    second.FlareUI_AuraOwner = owner
    ns.AuraLook.Style(second, look)
    assert(owner.FlareUI_DispelMask == mask and mask:GetTexture():find("Empty", 1, true), "a button made while the unit is an enemy")
    ns.AuraLook.DispelSide(owner, false)
    assert(mask:GetTexture():find("WHITE8X8", 1, true))
    -- a client that refuses the mask too: no error in the middle of the target switch
    mask.SetTexture = forbidden
    ns.AuraLook.DispelSide(owner, true)
end
assert(ns.auraTipKind[debuff] == "solo" and buff.FlareUI_Cooldown.drawEdge)

-- (05-auras #8) a second enchant: the lead group only grows (each other call rebuilt the container and
-- replayed Arrival Animation on every buff)
do
    local c = buffs.container
    local calls = {}
    for _, name in ipairs({ "SetAuraGroupCandidateFilters", "SetAuraGroupEnabled", "SetAuraGroupLayout", "SetAuraGroupFilterString" }) do
        local orig = c[name]
        c[name] = function(...) calls[name] = (calls[name] or 0) + 1; return orig(...) end
    end
    local getInfo = env.C_Item.GetWeaponEnchantInfo
    env.C_Item.GetWeaponEnchantInfo = function(slot) return slot == 0 and { weapon, weapon } or {} end
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    assert(calls.SetAuraGroupLayout == 1 and not calls.SetAuraGroupCandidateFilters and not calls.SetAuraGroupEnabled
        and not calls.SetAuraGroupFilterString, "only the width changes")
    env.C_Item.GetWeaponEnchantInfo = getInfo
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    for _, name in ipairs({ "SetAuraGroupCandidateFilters", "SetAuraGroupEnabled", "SetAuraGroupLayout", "SetAuraGroupFilterString" }) do c[name] = nil end
end
-- (12-16, performance audit B5) the same enchant on an inventory event: nothing written again, the swipe not
-- restarted, the timer's script not set again; a charge used is drawn at once (poisons)
do
    local b = buffs.enchants[1]
    local cooldowns, scripts, counts = 0, 0, 0
    local setCooldown, setScript, setText = b.FlareUI_Cooldown.SetCooldown, buffs.SetScript, b.FlareUI_Count.SetText
    b.FlareUI_Cooldown.SetCooldown = function(...) cooldowns = cooldowns + 1; return setCooldown(...) end
    buffs.SetScript = function(...) scripts = scripts + 1; return setScript(...) end
    b.FlareUI_Count.SetText = function(...) counts = counts + 1; return setText(...) end
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    ui:emit("PLAYER_EQUIPMENT_CHANGED")
    assert(cooldowns == 0 and scripts == 0 and counts == 0, "an unchanged enchant isn't drawn again")
    assert(b:IsShown() and b.FlareUI_Count:GetText() == "5" and buffs:GetScript("OnUpdate"))
    weapon.charges = 4
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    assert(cooldowns == 1 and b.FlareUI_Count:GetText() == "4" and scripts == 0, "a charge used shows at once")
    weapon.charges = 5
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    b.FlareUI_Cooldown.SetCooldown, buffs.SetScript, b.FlareUI_Count.SetText = nil, nil, nil
    assert(b.FlareUI_Cooldown.SetCooldown == setCooldown and buffs.SetScript == setScript)
end
weapon.timeLeft, weapon.charges = 15000, 1
ui:emit("WEAPON_ENCHANT_CHANGED")
assert(buffs.enchants[1].FlareUI_Duration:GetText() == "15s" and buffs.enchants[1].FlareUI_Count:GetText() == "")
assert(buffs.enchants[1].FlareUI_Cooldown.cooldown[2] == 100, "enchant swipe remembers its full duration")
weapon.hasEnchant = false
ui:emit("UNIT_INVENTORY_CHANGED", "player")
assert(not buffs.enchants[1]:IsShown() and not buffs.container.groups.lead.enabled)
assert(buffs.container.groups[buffKey].maxFrameCount == 5 and not buffs:GetScript("OnUpdate"))

local oldAnchor = debuffs.privateAnchors[1].anchorID
db.style, db.swipe, db.timer = "round", "border", "middle"
auras:SetSettingsPreview(true)
assert(auras:IsSettingsPreview() and not buffs.container:IsShown() and not debuffs.container:IsShown())
assert(#buffs.preview == 3 and #buffs.previewEnchants == 2 and #debuffs.preview == 4)
assert(buff.FlareUI_Cooldown.circular and not buff.FlareUI_Cooldown.drawEdge and buff.FlareUI_PreviewTimer:IsShown())
assert(buff.FlareUI_TimerFrame:GetAlpha() == 0 and not anchors[oldAnchor])
assert(debuffs.preview[1].FlareUI_DispelIcon:GetAtlas() == "Dispel/Magic")
assert(buffs.groupKey == buffKey and debuffs.groupKey == debuffKey and wakes == 1)

ui:emit("PLAYER_REGEN_DISABLED")
assert(not auras:IsSettingsPreview() and buffs.container:IsShown() and not buff.FlareUI_PreviewTimer:IsShown())
ui.combat = true
local size
for _, row in ipairs(debuffs.settings) do if row.name == "Icon Size" then size = row end end
assert(size)
size.set(nil, 17)
assert(debuff:GetWidth() == 24, "the existing button cannot be resized during combat")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(auras:IsSettingsPreview() and debuff:GetWidth() == 17 and not debuff.FlareUI_DispelIcon:IsShown())
auras:SetSettingsPreview(false)
assert(debuffs.container:IsShown() and not debuffs.preview[1]:IsShown() and reminders >= 3)
debuffs.moved(debuffs, "Modern", "BOTTOMLEFT", 15.3, -12.6)
for _, callback in ipairs(editMode.callbacks.layout) do callback("Modern") end
assert(debuffs:GetPoint() == "BOTTOMLEFT" and select(4, debuffs:GetPoint()) == 15)
-- a saved font size of 0 (from the short-lived Auto) is never handed to the client: 11 instead
db.debuffs.font.size, db.debuffs.countFont.size = 0, 0
auras:SetSettingsPreview(true)
assert(select(2, debuffs.preview[1].FlareUI_PreviewTimer:GetFont()) == 10, "the timer: 11 less one")
assert(select(2, debuffs.preview[1].FlareUI_Count:GetFont()) == 11, "the stacks: 11")
db.debuffs.font.size, db.debuffs.countFont.size = 11, nil
auras:SetSettingsPreview(false)
-- Growth Centre: the container fills to the right from its left edge and sits on the
-- frame's top middle (the client sizes it to its icons); the weapon enchants start its row
do
    local growth
    for _, row in ipairs(buffs.settings) do if row.name == "Growth" then growth = row end end
    local listed = {}
    for _, v in ipairs(growth.values) do listed[#listed + 1] = v.value end
    assert(table.concat(listed, ",") == "LEFT,CENTER,RIGHT", "Left, Centre, Right")
    weapon.hasEnchant, weapon.timeLeft = true, 60000
    growth.set(nil, "CENTER")
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    local c = buffs.container
    local point, rel, relPoint = c:GetPoint()
    assert(point == "TOP" and rel == buffs and relPoint == "TOP", "the container on the frame's top middle")
    assert(c.corner[1] == "TOPLEFT" and c.growth[1] == env.AnchorUtil.FlowDirection.Right, "fills to the right")
    local ePoint, eRel, ePointTo, ex = buffs.enchants[1]:GetPoint()
    assert(ePoint == "TOPLEFT" and eRel == c and ePointTo == "TOPLEFT" and ex == 0, "the enchant starts the row")
    -- the game refuses such an icon as a tooltip's owner: its tooltip is the screen's, at the mouse
    local owner, own = nil, ns.OwnGameTooltip
    ns.OwnGameTooltip = function(frame, anchor) owner = { frame, anchor } end
    env.GameTooltip = env.GameTooltip or env.CreateFrame("GameTooltip", "GameTooltip", env.UIParent)
    env.GameTooltip.SetInventoryItem = env.GameTooltip.SetInventoryItem or noop
    local hung = buffs.enchants[1]
    hung:GetScript("OnEnter")(hung)
    assert(owner[1] == env.UIParent and owner[2] == "ANCHOR_CURSOR", "Centre: the tooltip at the mouse")
    growth.set(nil, "LEFT")
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    local plain = buffs.enchants[1]
    assert(plain ~= hung and not layoutFrames[plain] and plain:IsShown() and not hung:IsShown(), "other growths: plain icons")
    plain:GetScript("OnEnter")(plain)
    assert(owner[1] == plain and owner[2] == "ANCHOR_BOTTOMLEFT", "their tooltip beside them")
    growth.set(nil, "CENTER")
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    assert(buffs.enchants[1] == hung and hung:IsShown() and not plain:IsShown(), "back to the first set")
    ns.OwnGameTooltip = own
    -- in a fight too: an icon in its spot stays, a new one is placed at once; one the game refuses
    -- waits at the frame's corner, without an error, and is placed after the fight
    do
        local getInfo = env.C_Item.GetWeaponEnchantInfo
        env.C_Item.GetWeaponEnchantInfo = function(slot) return slot == 0 and { weapon, weapon } or {} end
        ui.combat = true
        local first = buffs.enchants[1]
        local cleared = 0
        local clear = first.ClearAllPoints
        first.ClearAllPoints = function(self) cleared = cleared + 1 return clear(self) end
        ui:emit("UNIT_INVENTORY_CHANGED", "player")
        assert(cleared == 0, "the first icon, already in place, isn't touched in the fight")
        assert(not buffs.enchantsPending and select(2, buffs.enchants[2]:GetPoint()) == c, "the second is placed in the fight")
        refuseAll, buffs.enchants[2].FlareUI_Spot = true, nil
        ui:emit("UNIT_INVENTORY_CHANGED", "player")
        assert(buffs.enchantsPending and select(2, buffs.enchants[2]:GetPoint()) == buffs, "refused: at the frame's corner")
        refuseAll, ui.combat = false, false
        ui:emit("PLAYER_REGEN_ENABLED")
        local _, rel2, _, x2 = buffs.enchants[2]:GetPoint()
        assert(not buffs.enchantsPending and rel2 == c and x2 == (db.buffs.size or 30) + (db.buffs.spacing or 6),
            "placed after the fight: " .. tostring(x2))
        first.ClearAllPoints = nil
        env.C_Item.GetWeaponEnchantInfo = getInfo
        ui:emit("UNIT_INVENTORY_CHANGED", "player")
    end
    -- Edit Mode: 2 sample enchants + 3 samples (Max Icons 5, 3 per row): rows 3 wide, centred
    auras:SetSettingsPreview(true)
    local sPoint, sRel, sRelPoint, sx = buffs.previewEnchants[1]:GetPoint()
    assert(sPoint == "TOPLEFT" and sRel == buffs and sRelPoint == "TOP" and sx == -49, "first sample at -49: " .. tostring(sx))
    assert(select(4, buffs.preview[1]:GetPoint()) == 19, "third in the row")
    assert(select(4, buffs.preview[2]:GetPoint()) == -49, "second row starts at the left edge")
    auras:SetSettingsPreview(false)
    -- debuffs centred: their private anchors centred under the frame too
    db.debuffs.grow = "CENTER"
    auras:Refresh()
    local aPoint, _, aRel, ax = debuffs.privateAnchors[1]:GetPoint()
    assert(aPoint == "BOTTOMLEFT" and aRel == "TOP" and ax == -(4 * db.debuffs.size + 3 * db.debuffs.spacing) / 2, "private anchors centred")
    db.debuffs.grow, db.buffs.grow, weapon.hasEnchant = "RIGHT", "LEFT", false
    auras:Refresh()
end
print("PASS: aura container setup, enchant timing, icon restyles, private anchors and preview combat deferral")
