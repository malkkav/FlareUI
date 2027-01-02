local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 }, callbacks = {} }
function edit:IsInEditMode() return ui.editing == true end
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(frame, moved) frame.moved = moved end
function edit:AddFrameSettings(frame, rows)
    if type(rows) == "function" then rows = rows(frame) end -- builders, as the library builds them
    frame.settings = rows
end
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
function edit:Defer() return false end
function edit:RefreshFrameSettings(frame) self.refreshed = frame end
env.LibStub = function(name) return name == "FlareEditMode" and edit or {} end
env.GetLocale = function() return "enUS" end
env.canaccessvalue = function(value) return value ~= "hidden" end
env.UnitGUID = function(unit) return "Unit-" .. unit end
env.RegisterStateDriver = function(frame, attribute, rule) frame.driver = { attribute, rule } end
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.GameTooltip_Hide = function() env.GameTooltip:Hide() end
env.GameTooltip.SetSpellByID = function(self, id) self.spell = id end
env.GameTooltip.SetItemByID = function(self, id) self.item = id end
env.tContains = function(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
local widget = getmetatable(env.UIParent)
if not widget.SetLooping then function widget:SetLooping(mode) self.looping = mode end end

local class, role = "PRIEST", "HEALER"
local group, rested, mounted, secret = true, false, false, false
local pet, petDead, passive, petHealth = false, false, false, 100
local instance, outOfSpellRange
local auras, known, cooldowns, bag, gear, menus = {}, {}, {}, {}, {}, {}
local names = {
    [10938] = "Fortitude", [1243] = "Fortitude", [10952] = "Inner Fire",
    [883] = "Call Pet", [982] = "Revive Pet", [136] = "Mend Pet", [13165] = "Aspect of the Hawk",
    [19705] = "Well Fed", [688] = "Summon Imp", [697] = "Summon Voidwalker",
    [11730] = "Create Healthstone", [10054] = "Conjure Mana Ruby", [19746] = "Concentration Aura",
}
env.UnitName = function(unit) return unit == "party1" and "Mira" or "Alba" end
env.UnitClass = function(unit)
    local token = unit == "party1" and "WARRIOR" or class
    return token, token
end
env.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or role end
env.UnitExists = function(unit) return unit == "player" or unit == "pet" and pet or unit == "party1" and group end
env.UnitIsDeadOrGhost = function() return false end
env.UnitIsConnected = function() return true end
env.UnitIsVisible = function() return true end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitIsDead = function(unit) return unit == "pet" and petDead end
env.UnitHealth = function() return petHealth end
env.UnitHealthMax = function() return 100 end
env.UnitOnTaxi = function() return false end
env.UnitLevel = function(unit) return unit == "party1" and 10 or 60 end
env.IsInGroup = function() return group end
env.IsInRaid = function() return false end
env.IsResting = function() return rested end
env.IsMounted = function() return mounted end
env.IsInInstance = function() return instance ~= nil, instance end
env.GetInventoryItemID = function(_, slot) return gear[slot] end
env.GetInventoryItemDurability = function(slot) if slot == 1 then return 4, 40 end end
env.GetPetActionInfo = function(slot)
    if slot == 1 and passive then return "PET_MODE_PASSIVE", 132311, false, true end
end
env.C_Secrets = { ShouldAurasBeSecret = function() return secret end }
env.C_SpellBook = { IsSpellKnown = function(id) return known[id] end }
env.C_Spell = {
    GetSpellName = function(id) return names[id] or "Spell " .. id end,
    GetSpellTexture = function(id) return id + 1000000 end,
    GetSpellLevelLearned = function(id) return id == 10938 and 60 or 1 end,
    GetSpellCooldown = function(id) return cooldowns[id] end,
    IsSpellInRange = function(_, unit) return unit ~= outOfSpellRange end,
}
env.C_UnitAuras = {
    GetAuraDataBySpellName = function(unit, name)
        local value = auras[unit] and auras[unit][name]
        if value and (value.expirationTime == 0 or value.expirationTime > env.GetTime()) then return value end
    end,
    GetAuraDataByIndex = function(unit, index)
        local name, value = next(auras[unit] or {})
        if index == 1 and value then return { name = name, sourceUnit = value.sourceUnit } end
    end,
    GetPlayerAuraBySpellID = function(id)
        return env.C_UnitAuras.GetAuraDataBySpellName("player", env.C_Spell.GetSpellName(id))
    end,
}
env.C_Item = {
    GetItemCount = function(id, _, uses) return (bag[id] or 0) * (uses and env.itemUses and env.itemUses[id] or 1) end,
    GetItemIconByID = function(id) return id + 2000000 end,
    GetItemNameByID = function(id) return "Item " .. id end,
    GetItemSpell = function(id)
        local name = id == 123 and "Well Fed" or id == 124 and "Custom Buff" or id == 125 and "Drink" or nil
        return name, name and id + 1000
    end,
    GetItemInfoInstant = function(id)
        if id == 123 or id == 125 or id == 126 then return id, nil, nil, nil, nil, 0, 5 end
        if id == 300 then return id, nil, nil, nil, nil, 2, 4 end   -- a one-handed mace
        return id, nil, nil, nil, nil, 2, 1
    end,
    GetWeaponEnchantInfo = function() return {} end,
}
-- one bag slot per item
env.C_Container = {
    GetContainerNumSlots = function(index) return index == 0 and 3 or 0 end,
    GetContainerItemID = function(_, slot)
        local id = slot == 1 and 123 or slot == 2 and 125 or 126
        return (bag[id] or 0) > 0 and id or nil
    end,
    GetContainerItemInfo = function(_, slot)
        local id = env.C_Container.GetContainerItemID(0, slot)
        return id and { itemID = id, stackCount = bag[id] }
    end,
}
env.MenuUtil = { CreateContextMenu = function(_, build)
    local menu = {
        CreateTitle = function() end,
        CreateDivider = function() end,
        CreateButton = function(_, text, pick) menus[text] = pick end,
        CreateRadio = function(_, text, selected, pick) menus[text] = { selected = selected, pick = pick } end,
    }
    build(nil, menu)
end }
ui:load("Core.lua", ns)
local db = { classScope = "always", petScope = "always", sound = "alarm", glowMissing = true, glowExpiring = true }
ns.db = { profile = { auras = { enabled = true, reminders = true, reminder = db } }, global = {} }
known[10938], known[1243], known[10952] = true, true, true
auras.player = { Fortitude = { expirationTime = 1000 }, ["Inner Fire"] = { expirationTime = 1000 } }
auras.party1 = {}
-- (Modules/Chat.lua: the one player of every alert sound)
ns.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", alarm = "ALARM_CLOCK_WARNING_3", whisper = "TELL_MESSAGE" }
ns.PlayAlertSound = function(pick) ns.lastAlert = pick; if ui.env.PlaySound then ui.env.PlaySound(pick, "Master") end end
ui:load("Modules/BuffReminders.lua", ns)
local br = ns.BuffReminders
assert(br:ShouldLoad())
-- loaded mid-fight (a /reload in combat): In Combat starts at once, and ends with the fight
ui.combat = true
br:Init()
assert(br.inCombat == true, "a reload in a fight starts In Combat")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(br.inCombat == false)
ui:flushTimers()
br.Update()
local holder = br:GetFrame()
assert(holder.driver[2] == "[combat] hide; show")
local function iconFor(key)
    for _, icon in ipairs(br.iconList or {}) do
        if icon:IsShown() and icon.entry and (icon.entry.key or icon.entry.def.key) == key then return icon end
    end
end
local fort = assert(iconFor("fortitude"))
-- (12-21 audit) Class Buffs on In Combat: a group buff can't show in a fight, so it still shows outside one
db.classScope = "combat"
br.Update()
assert(iconFor("fortitude"), "In Combat: Fortitude still shows out of a fight")
db.classScope = "always"
br.Update()
assert(fort:GetAttribute("*unit*") == "party1" and fort:GetAttribute("spell") == 1243 and fort.count:GetText() == "1/2")
assert(fort.glow:IsShown() and ui.sounds[1][2] == "Master")
assert(ns.lastAlert == "alarm", "the picked sound, through the shared player")
do
    local was = db.sound
    db.sound = "whisper"
    ns.BuffReminders.PlayAlert(true)
    assert(ns.lastAlert == "whisper", "Whisper too: heard while the game's own is muted")
    db.sound, ns.lastAlert = "off", nil
    ns.BuffReminders.PlayAlert(true)
    assert(ns.lastAlert == nil, "Off: nothing")
    db.sound = was
end
-- never the plain unit: the game would make it the mouseover unit
assert(fort:GetAttribute("unit") == nil)
assert(not iconFor("innerFire"))
fort:RunScript("OnMouseUp", "RightButton")
menus["Snooze Until Recast"]()
assert(not iconFor("fortitude"))
auras.party1.Fortitude = { expirationTime = 1000 }
ui:emit("UNIT_AURA", "party1")
ui:flushTimers()
auras.party1.Fortitude = nil
ui:emit("UNIT_AURA", "party1")
ui:flushTimers()
assert(iconFor("fortitude") == fort, "A snoozed reminder comes back after the buff was applied and lost again")
-- Snooze Until Next Combat: the buff coming and going doesn't end it, a fight does
do
    fort:RunScript("OnMouseUp", "RightButton")
    menus["Snooze Until Next Combat"]()
    assert(not iconFor("fortitude"), "snoozed")
    for _, aura in ipairs({ { expirationTime = 1000 }, false }) do
        auras.party1.Fortitude = aura or nil
        ui:emit("UNIT_AURA", "party1")
        ui:flushTimers()
        assert(not iconFor("fortitude"), "the buff on or off: still snoozed")
    end
    ui.combat = true
    ui:emit("PLAYER_REGEN_DISABLED")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    ui:flushTimers()
    assert(iconFor("fortitude"), "back after the fight")
end
-- (12-21 audit P1) a member's aura change that touches no buff FlareUI reads on them runs no pass
auras.party1.Fortitude = { expirationTime = 1000 }
ui:emit("UNIT_AURA", "party1", { addedAuras = { { name = "Sprint", auraInstanceID = 7 } } })
ui:flushTimers()
assert(iconFor("fortitude") == fort, "an unrelated buff: no pass")
ui:emit("UNIT_AURA", "party1", { removedAuraInstanceIDs = { 7 } })
ui:flushTimers()
assert(iconFor("fortitude") == fort, "an unrelated buff gone: no pass")
ui:emit("UNIT_AURA", "party1", { addedAuras = { { name = "Fortitude", auraInstanceID = 8 } } })
ui:flushTimers()
assert(not iconFor("fortitude"), "a buff FlareUI reads: a pass")
auras.party1.Fortitude = nil
ui:emit("UNIT_AURA", "party1", { isFullUpdate = true })
ui:flushTimers()
assert(iconFor("fortitude"), "a full update always counts")
-- (12-21 audit P2) the group ticks keep the buffs already read; every 4th tick reads them all again
do
    for _ = 1, 4 do br.GroupTick() end
    ui:flushTimers()
    auras.party1.Fortitude = { expirationTime = 0 }   -- put on with no event
    br.GroupTick()
    ui:flushTimers()
    assert(iconFor("fortitude"), "a group tick keeps the read: still missing")
    for _ = 1, 3 do br.GroupTick() end
    ui:flushTimers()
    assert(not iconFor("fortitude"), "the 4th tick reads everyone again")
    auras.party1.Fortitude = nil
    ui:emit("UNIT_AURA", "party1")
    ui:flushTimers()
end
assert(br.AuraMatters("player", { addedAuras = {} }) and br.AuraMatters("party1", { addedAuras = { { name = "hidden" } } }),
    "the player, and a name that can't be read, always count")
-- Divine Spirit counts mana users only: never the party's warrior, and the member again as a mage
do
    local unitLevel = env.UnitLevel
    env.UnitLevel = function() return 60 end
    known[14752] = true
    auras.player["Spell 14752"] = { expirationTime = 1000 }
    ui:emit("SPELLS_CHANGED")
    ui:flushTimers()
    assert(not iconFor("spirit"), "a warrior needs no Divine Spirit")
    local unitClass = env.UnitClass
    env.UnitClass = function(unit) if unit == "party1" then return "Mage", "MAGE" end return unitClass(unit) end
    ui:emit("SPELLS_CHANGED")
    ui:flushTimers()
    local spirit = assert(iconFor("spirit"), "the mage is missing Divine Spirit")
    env.UnitClass = unitClass
    assert(spirit:GetAttribute("*unit*") == "party1")
    known[14752], auras.player["Spell 14752"], env.UnitLevel = nil, nil, unitLevel
    ui:emit("SPELLS_CHANGED")
    ui:flushTimers()
    assert(not iconFor("spirit"))
end

auras.player["Inner Fire"] = { expirationTime = 140 }
ui:emit("UNIT_AURA", "player")
ui:flushTimers()
local fire = assert(iconFor("innerFire"))
assert(fire.time:GetText() == "40s" and fire.glow:IsShown())
ui.time = 110
fire.expires = 140
-- a ticker while a time shows, not an OnUpdate every frame
assert(br.timeTicker, "the running-out time ticks")
br.TimeTick()
assert(fire.time:GetText() == "30s")
cooldowns[10952] = { startTime = 100, duration = 20 }
br.Update()
assert(not iconFor("innerFire"))
cooldowns[10952] = nil
db.classScope = "mouseover"
br.Update()
assert(fort:GetAlpha() == 0)
-- Total RP 3's card can't show over a reminder's tooltip; after it, it can
local card = env.CreateFrame("GameTooltip", "TRP3_CharacterTooltip", env.UIParent)
card:Hide()
env.TRP3_CharacterTooltip = card
fort:RunScript("OnEnter")
assert(fort:GetAlpha() == 1 and env.GameTooltip.spell == 1243)
card:Show()
assert(not card:IsShown(), "TRP3's card hides over the reminder's tooltip")
fort:RunScript("OnLeave")
env.GameTooltip:Hide()
do
    local wasUnit, wasType, wasEnum = env.UnitIsUnit, env.GameTooltip.IsTooltipType, env.Enum
    env.Enum = { TooltipDataType = { Unit = 2 } }
    local unitTip = false
    env.UnitIsUnit = function(a, b) return a == b or a == "mouseover" end
    env.GameTooltip.IsTooltipType = function() return unitTip end
    for _, unit in ipairs({ "player", "mouseover" }) do
        card.targetType = unit
        card:Show()
        assert(not card:IsShown(), "your own card doesn't follow the mouse off a reminder")
    end
    card.targetType = "target"
    card:Show()
    assert(card:IsShown(), "somebody else's card shows")
    card:Hide()
    card.targetType, unitTip = "player", true
    env.GameTooltip:Show()
    card:Show()
    assert(card:IsShown(), "pointing at your character shows your card")
    card:Hide()
    env.GameTooltip:Hide()
    card:Show()
    assert(card:IsShown(), "and from there it's Total RP 3's own again")
    card:Hide()
    env.UnitIsUnit, env.GameTooltip.IsTooltipType, env.Enum = wasUnit, wasType, wasEnum
end
env.TRP3_CharacterTooltip = nil
ui:flushTimers()
assert(fort:GetAlpha() == 0)
db.classScope = "always"
-- a group buff's tooltip names who is missing it, greyed out of range; alone or with no group buff, no list
do
    local function tipLines()
        env.GameTooltip.lines = nil
        fort:RunScript("OnEnter")
        fort:RunScript("OnLeave")
        return table.concat(env.GameTooltip.lines or {}, " / ")
    end
    local lines = tipLines()
    assert(lines:find("Missing", 1, true) and lines:find("Mira", 1, true), "the missing member is named: " .. lines)
    outOfSpellRange = "party1"
    br.Update()
    assert(tipLines():find("|cff808080Mira|r", 1, true), "out of range: greyed")
    outOfSpellRange = nil
    br.Update()
    local who = fort.entry.who
    group = false
    assert(not tipLines():find("Missing", 1, true), "alone: no list")
    group = true
    -- many missing: the first ones, then how many more
    local many = {}
    for i = 1, br.WHO_MAX + 3 do many[i] = "party1"; many.party1 = "near" end
    env.GameTooltip.lines = nil
    br.AddWhoLines(env.GameTooltip, many)
    assert(table.concat(env.GameTooltip.lines, " / "):find("+3 more", 1, true), "the rest counted")
    assert(who == fort.entry.who, "the list is reused")
end
-- Tooltips: Never, Always or Hide in Combat; Shift shows a hidden one
do
    local function tip()
        env.GameTooltip.spell = nil
        fort:RunScript("OnEnter")
        fort:RunScript("OnLeave")
        return env.GameTooltip.spell ~= nil
    end
    db.tooltip = "never"
    assert(not tip(), "Never: no tooltip")
    ui.shift = true
    assert(tip(), "Shift shows a hidden one")
    ui.shift = false
    db.tooltip = "combat"
    assert(tip(), "Hide in Combat: shown out of a fight")
    ui.combat = true
    assert(not tip(), "and hidden in one")
    ui.combat = false
    db.tooltip = nil
    assert(tip(), "Always by default")
    ui:flushTimers()
end
fort:RunScript("OnMouseUp", "RightButton")
menus["Never Remind Me"]()
assert(not iconFor("fortitude") and #br.HiddenChoices() == 1)
br.SetHidden("none")
assert(iconFor("fortitude") and #br.HiddenChoices() == 0)

db.hideRested, rested = true, true
br.Update()
assert(br.shownCount == 0)
rested, secret = false, true
br.Update()
assert(br.shownCount == 0)
secret, db.hideHealer = false, true
br.Update()
assert(not iconFor("fortitude") and iconFor("innerFire"))
db.hideHealer = false
ui.combat = true
auras.player["Inner Fire"] = nil
br.Update()
assert(fire.time:GetText() == "30s", "A combat-locked refresh leaves secure item state alone")
ui.combat = false

local settings = {}
for _, option in ipairs(holder.settings) do settings[option.name] = option end
-- where it shows (Group Size, Hide) is set in the settings panel's Where section, not in Fading
assert(settings.Visibility == nil and settings.Hide == nil and settings.Opacity and settings["Show Speed"])
settings.Orientation.set("Modern", "VERTICAL")
settings.Growth.set("Modern", "BACK")
assert(settings.Growth.values()[1].text == "Down" and edit.refreshed == holder)
settings["Icon Size"].set("Modern", 42)
assert(holder:GetWidth() == 42 and iconFor("fortitude"):GetPoint() == "BOTTOMLEFT")
-- Down / Up: the frame keeps room for every enabled reminder, so the icons
-- start at its top or bottom edge instead of shrinking around a centre point
do
    local count, spacing = br.EnabledCount, db.spacing or 6
    br.EnabledCount = function() return 4 end          -- four could show, two do
    local full = 4 * 42 + 3 * spacing
    br.Update()
    assert(br.shownCount == 2 and holder:GetHeight() == full, "Up: room for all four, not the two shown")
    local p, _, _, _, y = iconFor("fortitude"):GetPoint()
    assert(p == "BOTTOMLEFT" and y < full / 2, "Up: the icons sit at the bottom edge")
    settings.Growth.set("Modern", "FORWARD")
    br.Update()
    p, _, _, _, y = iconFor("fortitude"):GetPoint()
    assert(holder:GetHeight() == full and p == "TOPLEFT" and -y < full / 2, "Down: full height, icons at the top")
    settings.Growth.set("Modern", "CENTER")
    br.Update()
    p, _, _, _, y = iconFor("fortitude"):GetPoint()
    assert(p == "TOPLEFT" and -y >= (42 + spacing) / 2, "From the Middle: the icons sit in the middle")
    br.EnabledCount = count
    settings.Growth.set("Modern", "BACK")
    br.Update()
end
holder.moved(holder, "Other", "TOP", 15.6, -30.5)
edit.callbacks.layout("Other")
local point, _, _, x, y = holder:GetPoint()
assert(point == "TOP" and x == 16 and y == -30)
-- placed by its centre: one more reminder ticked (Low Durability) grows the frame,
-- but the edge the icons start from stays where it was, now and after a reload
do
    local count = br.EnabledCount
    br.EnabledCount = function() return 3 end
    br.Update()
    holder.moved(holder, "Other", "CENTER", 0, 0)
    edit.callbacks.layout("Other")
    local function edges()
        local p, _, _, _, cy = holder:GetPoint()
        assert(p == "CENTER")
        return cy - holder:GetHeight() / 2, cy + holder:GetHeight() / 2
    end
    local bottom = edges()                              -- Up grows from the bottom edge
    br.EnabledCount = function() return 5 end
    br.Update()
    local bottom2, top2 = edges()
    assert(math.abs(bottom2 - bottom) < 0.01, "Up: the bottom edge stays")
    edit.callbacks.layout("Other")                      -- a reload: the saved spot with its saved size
    br.Update()
    assert(math.abs(edges() - bottom) < 0.01, "after a reload too")
    edit.callbacks.layout("Other")                      -- the spot applied again (a fight's end), no update yet
    local bottom3, top4 = edges()
    assert(math.abs(bottom3 - bottom) < 0.01 and math.abs(top4 - top2) < 0.01, "re-applied: no jump before the update")
    settings.Growth.set("Other", "FORWARD")             -- Down grows from the top edge
    br.Update()
    _, top2 = edges()
    br.EnabledCount = function() return 2 end
    br.Update()
    local _, top3 = edges()
    assert(math.abs(top3 - top2) < 0.01, "Down: the top edge stays")
    br.EnabledCount = count
    settings.Growth.set("Other", "BACK")
    holder.moved(holder, "Other", "TOP", 15.6, -30.5)
    edit.callbacks.layout("Other")
    br.Update()
end
local sample = br.CreateSample(env.UIParent)
br.DrawSample(sample)
assert(#sample.icons == 3 and sample.icons[1].count:GetText() == "2/5" and sample.icons[1]:GetAttribute("type") == nil)

do
    local said, print = {}, ns.Print
    ns.Print = function(text) said[#said + 1] = text end
    local name, item = env.C_Spell.GetSpellName, env.C_Item.GetItemInfoInstant
    env.C_Spell.GetSpellName, env.C_Item.GetItemInfoInstant = function() end, function() end
    br.AddCustom("999999999")
    env.C_Spell.GetSpellName, env.C_Item.GetItemInfoInstant = name, item
    assert(#said == 1 and #br.CustomChoices() == 0, "nothing found: said, not kept")
    ns.Print = print
end
br.AddCustom(" 10952, item:124 ")
br.AddCustom(" item:124 ")
assert(#br.CustomChoices() == 2 and br.CustomChoices()[1][2] == "Inner Fire / Item 124")
assert(br.CustomValue() == "c1,c2")
br.SetCustom("c2")
bag[124] = 3
br.Update()
local custom = assert(iconFor("custom2"), "what is remembered about one follows it, not its place in the list")
assert(custom:GetAttribute("item") == "item:124" and custom.count:GetText() == "3")
env.itemUses = { [124] = 5 }
ui:emit("BAG_UPDATE_DELAYED")
ui:flushTimers()
assert(custom.count:GetText() == "15", "an oil's uses, not its bottles")
env.itemUses = nil
ui:emit("BAG_UPDATE_DELAYED")
ui:flushTimers()
custom:RunScript("OnMouseUp", "RightButton")
menus["Remove This Reminder"]()
assert(#br.CustomChoices() == 0)
-- Never Remind Me stays with its own reminder when another is removed, and goes with it
br.AddCustom("Alpha Buff")
br.AddCustom("Beta Buff")
br.AddCustom("Gamma Buff")
assert(iconFor("custom1") and iconFor("custom2") and iconFor("custom3"))
iconFor("custom2"):RunScript("OnMouseUp", "RightButton")
menus["Never Remind Me"]()
assert(not iconFor("custom2") and db.hidden["PRIEST:custom2"])
br.SetCustom("c2,c3")
assert(#br.CustomChoices() == 2 and not iconFor("custom2") and iconFor("custom3"))
-- the ticks stand for the reminders, not their places: the open menu's others stay theirs
assert(br.CustomValue() == "c2,c3" and br.CustomChoices()[1][1] == "c2" and br.CustomChoices()[1][2] == "Beta Buff")
br.SetCustom("c2,c3")
assert(#br.CustomChoices() == 2, "a second click removes nothing it didn't untick")
br.AddCustom("Delta Buff")
assert(iconFor("custom4") and not iconFor("custom2"))
br.SetCustom("c3,c4")
assert(br.CustomChoices()[1][2] == "Gamma Buff" and iconFor("custom3") and iconFor("custom4"))
assert(db.hidden["PRIEST:custom2"] == nil, "removed: no longer remembered as hidden")
br.SetCustom("none")
assert(#br.CustomChoices() == 0)
-- saved before the ids: each gets its place
db.custom.PRIEST = { { spells = { "Old One" } }, { spells = { "Old Two" } } }
br.Resolve()
br.Update()
assert(iconFor("custom1") and iconFor("custom2") and db.custom.PRIEST[2].id == 2)
br.SetCustom("none")

-- a buff typed by name that the game can't look up: its picture and spell ID are kept the first time it is seen
do
    br.AddCustom("Gift of the Grove")
    local stored = db.custom.PRIEST[1]
    local icon = assert(iconFor("custom" .. stored.id))
    assert(icon.entry.icon == 134400 and not stored.icon, "not known yet: a question mark")
    auras.player = auras.player or {}
    auras.player["Gift of the Grove"] = { expirationTime = 0, sourceUnit = "party1", spellId = 777001, icon = 424242 }
    br.Update()
    assert(stored.icon == 424242 and stored.buffID == 777001, "seen: kept")
    auras.player["Gift of the Grove"] = nil
    br.Update()
    assert(iconFor("custom" .. stored.id).entry.icon == 424242, "its own picture once it is gone")
    br.Resolve()
    br.Update()
    local entry = iconFor("custom" .. stored.id).entry
    assert(entry.icon == 424242 and entry.def.combatIDs[1] == 777001, "after a reload too")
    br.SetCustom("none")
end

do   -- the Food reminder off: a bag change reads no slot
    local was, reads, slots = db.consumables, 0, env.C_Container.GetContainerNumSlots
    env.C_Container.GetContainerNumSlots = function(...) reads = reads + 1 return slots(...) end
    db.consumables = "off"
    ui:emit("BAG_UPDATE_DELAYED")
    assert(reads == 0, "Food off: the bags aren't read")
    db.consumables = "always"
    ui:emit("BAG_UPDATE_DELAYED")
    assert(reads > 0, "on: they are")
    db.consumables, env.C_Container.GetContainerNumSlots = was, slots
end
do   -- in a fight a group member's auras aren't gone through (no pass reads them; its end reads them all)
    local asked, was = 0, br.AuraMatters
    br.AuraMatters = function() asked = asked + 1 end
    ui.combat = true
    ui:emit("UNIT_AURA", "party1", { addedAuras = { { name = "Any" } } })
    assert(asked == 0, "a fight: the group's auras are left alone")
    ui:emit("UNIT_AURA", "player", {})
    assert(asked == 1, "yours are read")
    ui.combat = false
    ui:emit("UNIT_AURA", "party1", {})
    assert(asked == 2, "no fight: the group's too")
    br.AuraMatters = was
end
local consumablesWere = db.consumables
db.consumables = "always"
bag[123], bag[125], bag[126] = 3, 5, 2
names[432] = "Drink"
-- eaten: one less in the bags, and the spell it casts (either may come first)
local function use(id)
    bag[id] = bag[id] - 1
    ui:emit("BAG_UPDATE_DELAYED")
    ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", id + 1000)
end
ui:emit("BAG_UPDATE_DELAYED")
bag[126] = 1
ui:emit("BAG_UPDATE_DELAYED")
assert(not br.pendingFood, "gone from the bags with nothing cast: not eaten")
ui.time = ui.time + 5
bag[123] = 1
ui:emit("BAG_UPDATE_DELAYED")
ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 9999)
assert(not br.pendingFood, "more than one gone: sold or mailed")
bag[123], bag[126] = 9, 9
ui:emit("BAG_UPDATE_DELAYED")
ui.time = ui.time + 5
use(125)
assert(not br.pendingFood)
auras.player["Well Fed"] = { expirationTime = env.GetTime() + 500, duration = 900 }
use(126)
ui:emit("UNIT_AURA", "player")
ui:flushTimers()
assert(ns.CharDB().buffFood == nil and br.pendingFood.item == 126)
use(123)
use(125)
auras.player["Well Fed"] = { expirationTime = env.GetTime() + 900, duration = 900 }
ui:emit("UNIT_AURA", "player")
ui:flushTimers()
assert(ns.CharDB().buffFood == 123 and not br.pendingFood)
-- a drink whose use isn't loaded yet doesn't take the food's place
local loadedSpell = env.C_Item.GetItemSpell
local requested
auras.player["Well Fed"] = nil
env.C_Item.RequestLoadItemDataByID = function(id) requested = id end
use(123)
env.C_Item.GetItemSpell = function(id) if id ~= 125 then return loadedSpell(id) end end
use(125)
assert(requested == 125 and br.pendingFood.item == 123)
env.C_Item.GetItemSpell = loadedSpell
ui:flushTimers()
assert(br.pendingFood.item == 123, "the drink is known by then")
env.C_Item.GetItemSpell = function(id) if id ~= 126 then return loadedSpell(id) end end
use(126)
ui:flushTimers()
assert(br.pendingFood.item == 126, "a food that never says what it does still counts")
br.pendingFood = nil
-- the reminder just switched on: the first food eaten is seen, with no bag change before it
db.consumables = "off"
ui:emit("BAG_UPDATE_DELAYED")
db.consumables = "always"
env.C_Item.GetItemSpell = loadedSpell
br.Update()
ui.time = ui.time + 100
use(123)
assert(br.pendingFood and br.pendingFood.item == 123, "the first food after switching on")
br.pendingFood = nil
db.consumables = consumablesWere
env.C_Item.GetItemSpell = loadedSpell
auras.player["Well Fed"] = nil
ns.CharDB().buffFood = 125
instance, db.consumables, db.flask = "party", "instance", false
br.Update()
assert(ns.CharDB().buffFood == nil, "a drink saved as the food is forgotten")
ns.CharDB().buffFood = 123
instance, db.consumables, db.flask, db.durability = "party", "instance", false, true
br.Update()
assert(iconFor("food"):GetAttribute("item") == "item:123")
-- (12-18, eshreff) In Instances: battlegrounds and arenas too; the open world not
instance = "pvp"
br.Update()
assert(iconFor("food"), "In Instances: in a battleground too")
instance = nil
br.Update()
assert(not iconFor("food"), "In Instances: not in the open world")
instance = "party"
br.Update()
assert(not iconFor("flask"), "food without flask")
assert(iconFor("durability").count:GetText() == "10%")
-- Only Items in Your Bags: food and flask stay quiet while you carry none
do
    local had = bag[123]
    db.flask, db.consumablesInBags = true, true
    br.Update()
    assert(iconFor("food") and not iconFor("flask"), "the food you carry still reminds; no flask, no icon")
    bag[123] = 0
    br.Update()
    assert(not iconFor("food"), "the last food eaten is gone from the bags: no icon")
    -- any other buff food in the bags counts: its tooltip names Well Fed
    local spell, had126 = env.C_Item.GetItemSpell, bag[126]
    names[19705] = "Well Fed"
    env.C_Item.GetItemSpell = function(id) if id == 126 then return "Food", 1126 end return spell(id) end
    local tips = { [126] = "Use: Restores health. If you spend at least 10 seconds eating you will become well fed." }
    env.C_TooltipInfo = { GetItemByID = function(id)
        return { lines = { { leftText = "Item " .. id }, { leftText = tips[id] or "Use: Restores health." } } }
    end }
    bag[126] = 2
    ui:emit("BAG_UPDATE_DELAYED")
    br.pendingFood = nil
    br.Update()
    assert(iconFor("food") and iconFor("food"):GetAttribute("item") == "item:126", "another buff food in the bags reminds")
    br.buffFoods[126], tips[126] = nil, nil
    br.Update()
    assert(not iconFor("food"), "plain food without Well Fed: no icon")
    env.C_TooltipInfo = { GetItemByID = function() return { lines = {} } end }
    br.buffFoods[126] = nil
    assert(br.IsBuffFood(126) == nil and br.buffFoods[126] == nil, "a tooltip not loaded yet is read again later")
    env.C_TooltipInfo, env.C_Item.GetItemSpell, bag[126] = nil, spell, had126
    br.buffFoods[126] = nil
    ui:emit("BAG_UPDATE_DELAYED")
    br.pendingFood = nil
    db.consumablesInBags = false
    br.Update()
    assert(iconFor("food") and iconFor("flask"), "off: both remind as before")
    -- (12-21 audit B2) a Forever flask up: no flask reminder
    local wasAuras = auras.player
    auras.player = { ["Spell 1293742"] = { expirationTime = 0 } }
    br.Update()
    assert(not iconFor("flask"), "Flask of Natural Precision counts as the flask")
    auras.player = wasAuras
    br.Update()
    bag[123], db.flask = had, false
    br.Update()
end

class, role, group = "HUNTER", "DAMAGER", false
known = { [883] = true, [982] = true, [136] = true, [13165] = true }
br.Resolve()
br.Update()
assert(iconFor("pet"):GetAttribute("spell") == "Call Pet" and iconFor("aspect"):GetAttribute("spell") == "Aspect of the Hawk")
pet, petDead = true, true
br.Update()
assert(iconFor("pet"):GetAttribute("spell") == "Revive Pet")
-- (a hurt pet can't be told: its health is hidden from addons)
petDead, petHealth = false, 20
br.Update()
assert(not iconFor("pet"))
-- a short buff runs out in its last quarter at the earliest
assert(br.Before({ duration = 120 }, 120) == 30 and br.Before({ duration = 1800 }, 120) == 120 and br.Before({}, 60) == 60)
passive = true
br.Update()
assert(iconFor("pet"):GetAttribute("macrotext") == "/petdefensive")
mounted = true
br.Update()
assert(not iconFor("pet"))
mounted, passive, petHealth = false, false, 100
auras.player = { ["Aspect of the Hawk"] = { expirationTime = 0, sourceUnit = "player" } }
br.Update()
assert(not iconFor("pet") and not iconFor("aspect"))

class, pet = "WARLOCK", false
known = { [688] = true, [697] = true, [11730] = true }
auras.player = {}
br.Resolve()
br.Update()
assert(iconFor("pet"):GetAttribute("spell") == "Summon Voidwalker")
ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 688)
br.Update()
assert(iconFor("pet"):GetAttribute("spell") == "Summon Imp")
assert(iconFor("healthstone"):GetAttribute("spell") == "Create Healthstone")
-- the pet that's out is the last one used too, however it was summoned
do
    local family = 16
    env.UnitCreatureFamily = function(unit) if unit == "pet" then return "Demon", family end end
    pet = true
    br.Update()
    pet = false
    br.Update()
    assert(ns.CharDB().lastSummon == 697 and iconFor("pet"):GetAttribute("spell") == "Summon Voidwalker")
    -- a hidden or unknown kind keeps what was known
    for _, kind in ipairs({ "hidden", 4 }) do
        family, pet = kind, true
        br.Update()
        pet = false
        br.Update()
        assert(ns.CharDB().lastSummon == 697)
    end
    env.UnitCreatureFamily = nil
    ns.CharDB().lastSummon = 688
    br.Update()
end
-- Demonic Sacrifice: only with Demonic Pact known too (a click on it costs the pet otherwise)
pet, known[18788] = true, true
br.Resolve()
br.Update()
assert(not iconFor("sacrifice"))
-- (redon8324 12-23) no demon and no buff: the pet's icon is Demonic Sacrifice's, its click summons; the buff up: quiet
pet = false
br.Update()
assert(iconFor("pet"):GetAttribute("spell") == "Summon Imp" and not iconFor("sacrifice"))
assert(iconFor("pet").icon:GetTexture() == env.C_Spell.GetSpellTexture(18788), "Demonic Sacrifice's icon")
auras.player = { [env.C_Spell.GetSpellName(18789)] = { expirationTime = 0, sourceUnit = "player" } }
br.Update()
assert(not iconFor("pet"), "its buff up: no demon wanted")
auras.player = {}
pet = true
known[425464] = true
br.Resolve()
br.Update()
assert(iconFor("sacrifice"))
pet, known[18788], known[425464] = false, nil, nil

-- a mage with no mana gem in the bags: a click conjures the best one known
do
    class, known = "MAGE", { [10054] = true }
    br.Resolve()
    br.Update()
    assert(iconFor("manaGem"):GetAttribute("spell") == "Conjure Mana Ruby")
    bag[5513] = 1                     -- a Mana Jade counts too
    br.Update()
    assert(not iconFor("manaGem"))
    bag[5513], known = nil, {}        -- no Conjure spell known: no reminder
    br.Resolve()
    br.Update()
    assert(not iconFor("manaGem"))
end

-- (12-16, ChadGPT) the mage's armor reminder casts the kind you cast last: Ice Armor stays Ice Armor
do
    class, known = "MAGE", { [22783] = true, [10220] = true, [10219] = true, [7301] = true }
    ns.CharDB().lastArmor = nil
    br.Resolve()
    br.Update()
    assert(iconFor("armor"):GetAttribute("spell") == "Spell 22783", "Mage Armor before any armor was cast")
    ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 10219)   -- a lower rank of Ice Armor
    br.Update()
    assert(ns.CharDB().lastArmor == 10219 and iconFor("armor"):GetAttribute("spell") == "Spell 10220",
        "Ice Armor cast: its highest known rank from now on")
    ui:emit("UNIT_SPELLCAST_SUCCEEDED", "player", "cast", 7301)
    br.Update()
    assert(iconFor("armor"):GetAttribute("spell") == "Spell 7301", "Frost Armor")
    known[7301] = nil                                               -- a kind no longer known: the first known
    br.Resolve()
    br.Update()
    assert(iconFor("armor"):GetAttribute("spell") == "Spell 22783")
    ns.CharDB().lastArmor, known = nil, {}
end

-- (12-16) Low Supplies Below: one count for every reagent; Automatic (0) keeps each one's own
do
    class, known, db.supplies = "MAGE", { [23028] = true }, true
    bag[17020] = 8
    br.Resolve()
    br.Update()
    assert(iconFor("supply17020"), "8 Arcane Powder: under the usual 10")
    db.supplyMin = 5
    br.Update()
    assert(not iconFor("supply17020"), "under 5 only")
    db.supplyMin = 20
    br.Update()
    assert(iconFor("supply17020"))
    db.supplyMin, db.supplies, bag[17020], known = nil, nil, nil, {}
end

-- Reagent Economy: no vendor reagents asked for; a warlock's Soul Shards still are
do
    local free = false
    local was = ns.Restock
    ns.Restock = { NoReagents = function() return free end }
    class, known, db.supplies = "MAGE", { [23028] = true }, true
    br.Resolve()
    br.Update()
    assert(iconFor("supply17020"), "without the talent: Arcane Powder")
    free = true
    ui:emit("TRAIT_CONFIG_UPDATED")
    ui:flushTimers()
    br.Update()
    assert(not iconFor("supply17020"), "talent learned: nothing to buy")
    class, known = "WARLOCK", { [693] = true }
    br.Resolve()
    br.Update()
    assert(iconFor("supply6265"), "Soul Shards are still used")
    ns.Restock, db.supplies, known = was, nil, {}
end

-- Low Supplies follows the highest learned rank of Gift of the Wild.
do
    class, known, db.supplies = "DRUID", { [21849] = true }, true
    br.Resolve()
    br.Update()
    assert(iconFor("supply17021") and not iconFor("supply17026"), "rank 1 needs only Wild Berries")
    known[21850] = true
    br.Resolve()
    br.Update()
    assert(iconFor("supply17026") and not iconFor("supply17021"), "rank 2 replaces berries with Wild Thornroot")
    db.supplies = nil
end

-- A priest's candles: Holy for Prayer of Fortitude rank 1, Sacred for rank 2 and the later prayers.
do
    for _, case in ipairs({ { { 21562 }, true, false }, { { 21562, 21564 }, false, true }, { { 27683 }, false, true },
        { { 21562, 27681 }, true, true } }) do
        class, known, db.supplies = "PRIEST", {}, true
        for _, id in ipairs(case[1]) do known[id] = true end
        br.Resolve()
        br.Update()
        local last = case[1][#case[1]]
        assert((iconFor("supply17028") ~= nil) == case[2], "Holy Candle, " .. last)
        assert((iconFor("supply17029") ~= nil) == case[3], "Sacred Candle, " .. last)
    end
    db.supplies, known = nil, {}
end

class = "ROGUE"
gear[16], gear[17], bag[8928], bag[8985], known = 100, 200, 2, 3, { [2842] = true }
br.Resolve()
br.Update()
local onMain, onOff = assert(iconFor("poison")), assert(iconFor("poisonOff"))
assert(onMain:GetAttribute("macrotext"):find("/use 16", 1, true) and onOff:GetAttribute("macrotext"):find("/use 17", 1, true))
env.C_Item.GetWeaponEnchantInfo = function(slot)
    if slot == 0 then return { { hasEnchant = true, enchantType = 3, enchantID = 625, timeLeft = 300000, charges = 3 } } end
    return {}
end
br.Update()
assert(iconFor("poison").time:GetText() == "3x")
assert(ns.CharDB().lastWeapon.poisonMain == "instant")
db.before = 0
br.Update()
assert(not iconFor("poison"), "Only When Missing ignores low poison charges")
gear[17] = nil
br.Update()
assert(not iconFor("poisonOff"))
db.before = 2
-- ( strigefleur) a worn-off poison still listed with no time left: that hand reminds, the other doesn't
gear[17] = 200
env.C_Item.GetWeaponEnchantInfo = function(slot)
    if slot == 0 then return { { hasEnchant = true, enchantType = 3, enchantID = 625, timeLeft = 0, charges = 0 } } end
    return { { hasEnchant = true, enchantType = 3, enchantID = 625, timeLeft = 1200000, charges = 40 } }
end
br.Update()
assert(iconFor("poison") and not iconFor("poisonOff"), "the worn-off hand reminds")
env.C_Item.GetWeaponEnchantInfo = function()
    return { { hasEnchant = true, enchantType = 3, enchantID = 625, timeLeft = 0, charges = 0 } }
end
br.Update()
assert(iconFor("poison") and iconFor("poisonOff"), "both worn off: both remind")
-- ( strigefleur) a poison worn off beside a sharpening stone with time left: the poison still reminds
env.C_Item.GetWeaponEnchantInfo = function()
    return { { hasEnchant = true, enchantType = 3, enchantID = 625, timeLeft = 0, charges = 0 },
             { hasEnchant = true, enchantType = 2, enchantID = 14, timeLeft = 1200000 } }
end
br.Update()
assert(iconFor("poison") and iconFor("poisonOff"), "a stone doesn't hide the poison on the same hand")
-- a stone alone stands in for the poison (Last Used), unless the Weapon Oil / Stone reminder is on
env.C_Item.GetWeaponEnchantInfo = function()
    return { { hasEnchant = true, enchantType = 2, enchantID = 14, timeLeft = 1200000 } }
end
br.Update()
assert(not iconFor("poison"), "a stone alone counts for the poison reminder")
do
    local wasOil = db.weaponOil
    db.weaponOil = true
    br.Resolve()
    br.Update()
    assert(iconFor("poison"), "Weapon Oil / Stone on: the stone has its own reminder, the poison reminds")
    db.weaponOil = wasOil
    br.Resolve()
end
-- (12-16, Боёк) a warlock's Spellstone stacks with an oil: an oil alone never stands in for it
do
    local wasClass, wasKnown = class, known
    class, known = "WARLOCK", { [2362] = true }
    br.Resolve()
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot ~= 0 then return {} end
        return { { hasEnchant = true, enchantType = 2, enchantID = 2628, timeLeft = 1200000 } }
    end
    br.Update()
    assert(iconFor("stone"), "a wizard oil on: the Spellstone still reminds")
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot ~= 0 then return {} end
        return { { hasEnchant = true, enchantType = 2, enchantID = 2628, timeLeft = 1200000 },
                 { hasEnchant = true, enchantType = 3, enchantID = 8059, timeLeft = 1200000 } }
    end
    br.Update()
    assert(not iconFor("stone"), "both on: nothing to remind")
    -- (12-17, Боёк) the other way round: the Spellstone alone never stands in for the oil
    local wasOil, wasScope = db.weaponOil, db.weaponScope
    db.weaponOil, db.weaponScope = true, "always"
    br.Resolve()
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot ~= 0 then return {} end
        return { { hasEnchant = true, enchantType = 2, enchantID = 8059, timeLeft = 1200000 } }
    end
    -- (the stone goes on as an item, like an oil: a temporary enchant)
    br.Update()
    assert(not iconFor("stone") and iconFor("oil"), "the Spellstone on: the oil still reminds")
    -- (12-18, Боёк) an enchant ID we don't know, but the stone's own icon: still the stone, not an oil
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot ~= 0 then return {} end
        return { { hasEnchant = true, enchantType = 2, enchantID = 99999, enchantIconID = 5522 + 2000000,
            timeLeft = 1200000 } }
    end
    br.Update()
    assert(iconFor("oil"), "the Spellstone by its icon: the oil still reminds")
    -- (12-19, Боёк) with Any Weapon Buff picked on the oil icon too: the stone still isn't the oil
    local wasPick = db.oilMain
    db.oilMain = "any"
    br.Update()
    assert(iconFor("oil"), "Any Weapon Buff: the Spellstone still isn't an oil")
    db.oilMain = wasPick
    db.weaponOil, db.weaponScope = wasOil, wasScope
    class, known = wasClass, wasKnown
    br.Resolve()
end
env.C_Item.GetWeaponEnchantInfo = function() return {} end
gear[17] = nil
-- ( Duenke) Weapon Oil / Stone reminds only while an oil or stone is in your bags
do
    local wasOil, wasScope, wasBags = db.weaponOil, db.weaponScope, db.consumablesInBags
    class, known, db.weaponOil, db.weaponScope = "MAGE", {}, true, "always"
    gear[16] = 100
    br.Resolve()
    -- Only Items in Your Bags off: the plain reminder stays, to restock
    db.consumablesInBags = false
    br.Update()
    assert(iconFor("oil"), "setting off, no oil or stone in the bags: the plain reminder still shows")
    db.consumablesInBags = true
    br.Update()
    assert(not iconFor("oil"), "setting on, no oil or stone in the bags: no reminder")
    bag[20749] = 1                    -- Minor Wizard Oil
    br.Update()
    assert(iconFor("oil"), "an oil in the bags: the reminder shows")
    -- a sharpening stone last used, then a mace in that hand: the weightstone is offered
    bag[20749], bag[12404], bag[12643] = nil, 1, 1
    ns.CharDB().lastWeapon = { oilMain = "oil12404" }
    br.Update()
    assert(iconFor("oil"):GetAttribute("macrotext"):find("item:12404", 1, true), "a blade: the last used sharpening stone")
    gear[16] = 300
    br.Update()
    assert(iconFor("oil"):GetAttribute("macrotext"):find("item:12643", 1, true), "swapped to a mace: the weightstone")
    gear[16], bag[12404], bag[12643], ns.CharDB().lastWeapon = 100, nil, nil, {}
    bag[20749], db.weaponOil, db.weaponScope, db.consumablesInBags = nil, wasOil, wasScope, wasBags
end

class, role, group = "PALADIN", "TANK", true
known = { [19740] = true, [19742] = true, [465] = true, [19746] = true, [25780] = true }
names[19740], names[19742], names[465], names[25780] = "Blessing of Might", "Blessing of Wisdom", "Devotion Aura", "Righteous Fury"
auras.player, auras.party1 = {}, {}
br.Resolve()
br.Update()
local blessing = assert(iconFor("blessing"))
assert(blessing:GetAttribute("spell") == "Blessing of Wisdom" and blessing.count:GetText() == "2/2")
assert(iconFor("aura"):GetAttribute("spell") == "Devotion Aura")
assert(iconFor("fury"):GetAttribute("spell") == "Righteous Fury")
outOfSpellRange = "player"
br.Update()
assert(blessing:GetAttribute("spell") == "Blessing of Might" and blessing:GetAttribute("*unit*") == "party1")
outOfSpellRange = nil
auras.player["Blessing of Wisdom"] = { expirationTime = 1000 }
br.Update()
assert(blessing:GetAttribute("spell") == "Blessing of Might" and blessing:GetAttribute("*unit*") == "party1")
db.blessingPlayer = { ["Unit-party1"] = { key = "wisdom" } }
br.Update()
assert(blessing:GetAttribute("spell") == "Blessing of Wisdom")
db.blessingPlayer = nil
-- Automatic gives a hunter Wisdom: Might doesn't raise ranged attacks
do
    local was = env.UnitClass
    env.UnitClass = function(unit) if unit == "party1" then return "Hunter", "HUNTER" end return was(unit) end
    br.Update()
    assert(blessing:GetAttribute("spell") == "Blessing of Wisdom", "a hunter gets Wisdom")
    env.UnitClass = was
    br.Update()
end
-- Automatic by role and form: a druid in cat form gets Might, in caster form Wisdom, and either covers
-- them; a tank gets Kings when you know it
do
    local wasClass, wasPower, wasRole = env.UnitClass, env.UnitPowerType, env.UnitGroupRolesAssigned
    local power = "ENERGY"
    env.UnitClass = function(unit) if unit == "party1" then return "Druid", "DRUID" end return wasClass(unit) end
    env.UnitPowerType = function(unit) if unit == "party1" then return 3, power end return 0, "MANA" end
    env.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "DAMAGER" or role end
    auras.player["Blessing of Wisdom"] = { expirationTime = 1000 }
    br.Update()
    assert(blessing:GetAttribute("spell") == "Blessing of Might" and blessing:GetAttribute("*unit*") == "party1", "cat form: Might")
    auras.party1["Blessing of Might"] = { expirationTime = 1000 }
    power = "MANA"
    br.Update()
    assert(not iconFor("blessing"), "caster form with Might already on: covered, no reminder")
    auras.party1["Blessing of Might"] = nil
    br.Update()
    assert(iconFor("blessing"):GetAttribute("spell") == "Blessing of Wisdom", "caster form, nothing on: Wisdom")
    env.UnitClass = wasClass
    env.UnitGroupRolesAssigned = function(unit) return unit == "party1" and "TANK" or role end
    known[20217], names[20217] = true, "Blessing of Kings"
    br.Resolve()
    br.Update()
    assert(iconFor("blessing"):GetAttribute("spell") == "Blessing of Kings", "a tank gets Kings")
    known[20217] = nil
    env.UnitClass, env.UnitPowerType, env.UnitGroupRolesAssigned = wasClass, wasPower, wasRole
    auras.player["Blessing of Wisdom"] = nil
    br.Resolve()
    br.Update()
end
db.blessingClass = { WARRIOR = "wisdom" }
br.Update()
assert(blessing:GetAttribute("spell") == "Blessing of Wisdom")
-- Greater Blessings: the greater rank you know, for a member whose class all get the same one
do
    known[25782], names[25782] = true, "Greater Blessing of Might"
    db.blessingClass = { WARRIOR = "might" }
    auras.player["Blessing of Wisdom"] = { expirationTime = 1000 }
    br.Resolve()
    br.Update()
    assert(blessing:GetAttribute("spell") == "Blessing of Might", "off: the normal one")
    db.greaterBlessings = true
    br.Update()
    assert(blessing:GetAttribute("spell") == "Greater Blessing of Might" and blessing:GetAttribute("*unit*") == "party1")
    -- one answer per class per check: the second member of a class doesn't walk the group again
    do
        local b, walks = { greater = { 25782 } }, 0
        local was = env.UnitClass
        env.UnitClass = function(unit) walks = walks + 1; return was(unit) end
        local byClass = { WARRIOR = true }
        assert(br.GreaterRank({}, b, "party1", { "player", "party1", "party2" }, byClass) == 25782 and walks == 1,
            "a class already answered: only the member's own class is read")
        byClass.WARRIOR = false
        assert(br.GreaterRank({}, b, "party1", { "player", "party1" }, byClass) == nil)
        env.UnitClass = was
    end
    -- one of the class is picked for another blessing: the normal one for this member
    db.blessingPlayer = { ["Unit-player"] = { key = "wisdom" } }
    local was = env.UnitClass
    env.UnitClass = function(unit) if unit == "player" then return "Warrior", "WARRIOR" end return was(unit) end
    br.Update()
    assert(blessing:GetAttribute("spell") == "Blessing of Might")
    env.UnitClass, db.blessingPlayer, db.greaterBlessings, db.blessingClass = was, nil, nil, nil
    known[25782] = nil
    auras.player = {}
    br.Resolve()
end
auras.player = { ["Concentration Aura"] = { expirationTime = 0, sourceUnit = "player" } }
br.Update()
assert(not iconFor("aura") and ns.CharDB().lastPaladinAura)
auras.player = {}
br.Update()
assert(iconFor("aura"):GetAttribute("spell") == "Concentration Aura")
assert(#br.PaladinAuraChoices() == 2 and br.BlessingChoices()[2][1] == "might")

-- One elixir reminder can stand for the whole watch list and use an available member.
bag[13452], bag[9206] = 0, 2
db.elixirs, db.elixirMode = "mongoose,giants", "any"
br.Update()
assert(iconFor("mongoose"):GetAttribute("item") == "item:9206" and not iconFor("giants"))
-- snoozed: quiet pass after pass (the watched elixirs share one snooze, and the ones with no icon ended it)
iconFor("mongoose"):RunScript("OnMouseUp", "RightButton")
menus["Snooze Until Recast"]()
for _ = 1, 3 do
    br.Update()
    assert(not iconFor("mongoose") and not iconFor("giants"), "stays snoozed")
end
auras.player["Spell 11405"] = { expirationTime = 1000 }
br.Update()
auras.player = {}
br.Update()
assert(iconFor("mongoose"), "drunk and run out: back")
auras.player["Spell 11405"] = { expirationTime = 1000 }
br.Update()
assert(not iconFor("mongoose") and not iconFor("giants"))
auras.player = {}
bag[9206], db.elixirSource = 0, "bags"
br.Update()
assert(iconFor("elixirStock").tipText == "No elixir in your bags.")
-- (Duenke) Only Items in Your Bags quiets the elixirs too: no "none in your bags" icons
db.consumablesInBags = true
br.Update()
assert(not iconFor("elixirStock"), "no elixir carried, no reminder about it")
db.elixirSource, db.elixirMode = nil, nil
br.Update()
assert(not iconFor("mongoose") and not iconFor("giants"), "a ticked elixir you carry none of stays quiet")
db.consumablesInBags = false
br.Update()
assert(iconFor("mongoose") or iconFor("giants"), "off: the ticked ones remind again")
db.elixirSource, db.elixirMode = "bags", "any"
br.Update()
bag[3383] = 19
br.Update()
assert(iconFor("greaterIntellect"):GetAttribute("item") == "item:3383")
for _, buff in ipairs({ 3223, 3222, 3219, 1250984, 3164, 2367, 11328, 3160, 2374, 11390, 1250971, 439959, 1245244,
                        1250931, 1250928, 1250989, 1250988, 1250948, 1250944, 1250942 }) do
    auras.player = { ["Spell " .. buff] = { expirationTime = 1000 } }
    br.Update()
    assert(not iconFor("greaterIntellect") and not iconFor("elixirStock"), "lower elixir rank " .. buff .. " counts")
end
auras.player, bag[3383], bag[2454] = {}, 0, 4
br.Update()
assert(iconFor("giants"):GetAttribute("item") == "item:2454")
bag[2454] = 0
auras.player, bag[3383] = {}, 0
-- the elixir families by what they give, in the game's words where it has them; every key stays pickable
do
    env.SPELL_STAT2_NAME = "Beweglichkeit"
    local list, keys, at = br.ElixirChoices(), {}, {}
    for i, c in ipairs(list) do if c[1] then keys[c[1]], at[c[1]] = c[2], i end end
    env.SPELL_STAT2_NAME = nil
    assert(list[1][1] == "none" and keys.greaterAgility == "Beweglichkeit" and keys.giants == "Strength" and keys.superiorDefense == "Armour")
    assert(keys.mongoose == "Item 13452" and at.mongoose > at.greaterAgility, "the ones of a kind by name, after the families")
    local n = 0
    for _, key in ipairs(br.ElixirKeys()) do assert(keys[key], key) n = n + 1 end
    assert(#list == n + 3, "none and two dividers")
    assert(keys.owl == "Item 250337", "Elixir of the Owl (redon8324 12-23)")
    assert(keys.spirit == "Spirit" and keys.whale and keys.grizzly, "Forever's elixirs are listed (12-21 audit B3)")
end
assert(br.ExtraChoices()[3][1] == br.ExtraKeys()[1])

class, role = "SHAMAN", "HEALER"
known = { [8024] = true }
names[8024] = "Flametongue Weapon"
gear[17] = 200
env.C_Item.GetWeaponEnchantInfo = function() return {} end
br.Resolve()
br.Update()
assert(br.Playstyle() == "healer")
-- no Playstyle setting any more: an old saved one is ignored, the role decides
db.playstyle = "melee"
assert(br.Playstyle() == "healer", "a saved playstyle no longer counts")
db.playstyle = nil
assert(iconFor("imbue"):GetAttribute("spell") == "Flametongue Weapon")
assert(iconFor("imbueOff"):GetAttribute("macrotext") == "/cast Flametongue Weapon\n/use 17")
-- secret auras (battlegrounds): the weapon buffs still remind, read from the weapon
secret = true
local wornWas = db.durability
db.durability = false
br.Update()
assert(iconFor("imbue") and iconFor("imbueOff") and br.shownCount == 2, "weapon reminders with secret auras")
-- and those that read no aura: worn gear
do
    local was, read, unit = wornWas, env.GetInventoryItemDurability, br.shownCount
    db.durability, env.GetInventoryItemDurability = true, function() return 1, 10 end
    br.Update()
    assert(iconFor("durability") and br.shownCount == unit + 1, "worn gear reminds in a battleground")
    db.durability, env.GetInventoryItemDurability = was, read
    br.Update()
end
secret = false
br.Update()
-- In Combat (none by default): weapon buffs and pets still show in a fight, as plain
-- pictures over the row's spot; auras can't be read there, so nothing else does
do
    local function combatIcons()
        local row, n = br.combatRow, 0
        if not (row and row:IsShown()) then return 0 end
        for _, b in ipairs(row.icons) do if b:IsShown() then n = n + 1 end end
        return n
    end
    local function fight() ui.combat = true; ui:emit("PLAYER_REGEN_DISABLED") end
    local function peace() ui.combat = false; ui:emit("PLAYER_REGEN_ENABLED"); ui:flushTimers() end
    fight()
    assert(combatIcons() == 0 and not br.combatTicker, "None: nothing in a fight")
    peace()
    db.inCombat = "weapon"
    fight()
    assert(combatIcons() == 2 and br.combatTicker, "both bare hands show in the fight")
    local b = br.combatRow.icons[1]
    assert(not b:IsMouseEnabled() and b:GetAttribute("type") == nil, "a picture only: no clicks")
    local point, rel, relPoint = br.combatRow:GetPoint(1)
    assert(point == "BOTTOMLEFT" and rel == holder and relPoint == "BOTTOMLEFT", "Up in a column: starts at the row's bottom edge")
    env.C_Item.GetWeaponEnchantInfo = function(slot)
        if slot == 0 then return { { hasEnchant = true, enchantType = 3, enchantID = 5, timeLeft = 60000 } } end
        return {}
    end
    ui:emit("WEAPON_ENCHANT_CHANGED")
    assert(combatIcons() == 1, "a weapon buff put on mid-fight goes at once; running out waits for the fight's end")
    env.C_Item.GetWeaponEnchantInfo = function() return {} end
    db.weaponScope = "mouseover"
    br.CombatUpdate()
    assert(combatIcons() == 0, "Mouseover kinds can't show: the icons can't be pointed at")
    db.weaponScope = "always"
    peace()
    assert(combatIcons() == 0 and not br.combatTicker, "the fight's end hands back to the clickable row")
    db.inCombat = "pet"
    fight()
    assert(combatIcons() == 0, "Pets alone: weapon buffs wait")
    peace()
    -- (rudy 12-19) Weapon Buffs' Where on In Combat: none out of a fight, shown in one with In Combat on None
    local function weaponIcons()
        local n = 0
        for _, icon in ipairs(br.iconList or {}) do
            if icon:IsShown() and icon.entry and icon.entry.def.weapon then n = n + 1 end
        end
        return n
    end
    db.inCombat = nil
    br.Update()
    assert(weaponIcons() == 2, "Always: the bare hands remind out of a fight")
    db.weaponScope = "combat"
    br.Update()
    assert(weaponIcons() == 0, "In Combat: nothing out of a fight")
    fight()
    assert(combatIcons() == 2, "In Combat: the bare hands show once the fight starts")
    peace()
    assert(combatIcons() == 0 and weaponIcons() == 0, "the fight over: gone again")
    db.weaponScope, db.inCombat = "always", "pet"
    -- a hunter's pet gone mid-fight
    local wasClass, wasKnown = class, known
    class, known, pet = "HUNTER", { [883] = true }, false
    br.Resolve()
    br.petSettleAt = nil
    fight()
    assert(combatIcons() == 1 and br.combatRow.icons[1].icon:GetTexture() == env.C_Spell.GetSpellTexture(883), "Call Pet shows")
    pet = true
    ui:emit("UNIT_PET", "player")
    br.petSettleAt = nil
    br.CombatUpdate()
    assert(combatIcons() == 0, "the pet back: gone")
    peace()
    class, known = wasClass, wasKnown
    br.Resolve()
    db.inCombat = nil
end

-- In Combat > Your Buffs: Inner Fire read as usual where auras can be read; where they are
-- secret, through Blizzard's aura containers, with every rank seen on you
do
    dofile("tools/tests/fixtures/aura-containers.lua")(env)
    local loaded = {}
    env.C_AddOns.IsAddOnLoaded = function(name) return loaded[name] == true end
    env.C_AddOns.LoadAddOn = function(name) loaded[name] = true end
    br.native.ready = nil   -- (asked before this fixture had the doubles)
    local function fight() ui.combat = true; ui:emit("PLAYER_REGEN_DISABLED") end
    local function peace() ui.combat = false; ui:emit("PLAYER_REGEN_ENABLED"); ui:flushTimers() end
    local function combatIcons()
        local row, n = br.combatRow, 0
        if not (row and row:IsShown()) then return 0 end
        for _, b in ipairs(row.icons) do if b:IsShown() then n = n + 1 end end
        return n
    end
    -- which reminders count as Your Buffs
    local inner = { def = { key = "innerFire", cast = { 588 } }, classBuff = true, names = {} }
    assert(br.SelfBuff(inner), "Inner Fire is your own buff")
    assert(not br.SelfBuff({ def = { key = "fortitude", cast = { 1243 }, group = true }, classBuff = true }), "never a group buff")
    assert(br.SelfBuff({ def = { key = "shout", cast = { 6673 }, group = true, party = true }, classBuff = true }), "Battle Shout on you")
    assert(not br.SelfBuff({ def = { key = "stance", stance = true, cast = { 2457 } }, classBuff = true }), "never a stance")
    assert(not br.SelfBuff({ def = { key = "flask", buffs = { 17626 } } }), "never a consumable")
    local wasClass, wasKnown = class, known
    class, known = "PRIEST", { [10952] = true }
    br.Resolve()
    -- a rank the list misses, seen on you out of a fight
    auras.player["Inner Fire"] = { expirationTime = 1000, spellId = 999588 }
    db.inCombat = "self"
    br.Update()
    assert(loaded.Blizzard_AuraContainer, "Blizzard's containers loaded out of a fight")
    local st = assert(br.native.states["aura:innerFire"], "Inner Fire's pieces made out of a fight")
    assert(not st.on and not st.gate:IsShown(), "made off")
    -- auras readable in the fight: read as usual
    fight()
    assert(combatIcons() == 0 and not (br.native.root and br.native.root:IsShown()), "Inner Fire on: nothing")
    local kept = auras.player["Inner Fire"]
    auras.player["Inner Fire"] = nil
    br.CombatUpdate()
    assert(combatIcons() == 1 and br.combatRow.icons[1].icon:GetTexture() == env.C_Spell.GetSpellTexture(10952), "gone: shows")
    peace()
    -- auras secret in the fight: the containers judge it
    secret = true
    fight()
    assert(combatIcons() == 0, "no plain row where auras are secret")
    assert(st.on and br.native.root:IsShown() and st.host:IsShown() and st.clip:IsShown(), "the clipped icon is on")
    local ids = st.gate.groups.fui.candidates.includeSpellIDs
    assert(ids[10952] and ids[588] and ids[999588], "every rank in the list, and the one seen on you")
    assert(st.measure.groups.fui.candidates.includeSpellIDs[999588] and st.advance.unit[1] == "player", "the row's containers too")
    assert(st.gate.groups.fui.maxFrameCount == 1 and st.gate.groups.fui.filter == "HELPFUL", "one of your buffs at most")
    local size = db.size or 36
    local step = size + (db.spacing or 6)
    assert(st.measure.groups.fui.layout.elementWidth == step and st.measure.lineSize[1] == step + 1, "a step per buff")
    assert(st.gate.groups.fui.layout.elementWidth == 3 * size + 1, "the gate: one wider than its clip")
    local point, rel, relPoint, x, y = st.clip:GetPoint(1)
    assert(point == "TOPLEFT" and rel == st.gate and relPoint == "TOPRIGHT" and x == -1, "the clip hangs on the gate's edge")
    point, rel, relPoint, x, y = st.gate:GetPoint(1)
    assert(point == "TOPLEFT" and rel == st.host and x == -size and y == size, "the gate starts one icon before it")
    assert(st.visual:GetParent() == st.content and st.content:GetParent() == st.clip, "the icon inside the clip")
    assert(st.visual.fuiLayoutTemplate == br.NATIVE_TEMPLATE and not st.visual:IsMouseEnabled(), "a picture on layout-safe frames")
    -- the chain: the first icon on the spot, the next where the advance leaves off (Up in a column, as left above)
    point, rel = st.host:GetPoint(1)
    assert(point == "CENTER" and rel == br.native.root, "the only icon sits on the row's spot")
    point, rel, relPoint, x, y = br.native.root:GetPoint(1)
    assert(rel == holder and relPoint == "BOTTOMLEFT" and x == size / 2 and y == size / 2, "the spot: the first icon's middle")
    point, rel, relPoint, x, y = st.advance:GetPoint(1)
    assert(point == "TOP" and rel == st.host and y == step, "a column's advance runs up")
    -- the end of the fight hands back to the clickable row
    secret = false
    peace()
    assert(not st.on and not br.native.root:IsShown() and not st.gate:IsShown(), "all off after the fight")
    -- out of a fight where auras are secret (a dungeon): your buffs still remind, after the clickable icons,
    -- with In Combat on None too
    db.inCombat = nil
    secret = true
    br.Update()
    assert(st.on and br.native.root:IsShown(), "Inner Fire through the containers out of a fight")
    point, rel, relPoint, x, y = br.native.root:GetPoint(1)
    assert(rel == holder and relPoint == "BOTTOMLEFT" and y == size / 2 + br.shownCount * step, "after the clickable icons")
    -- From the Middle: centred on their own, on the row's line, or a step beside it next to clickable icons
    do
        local grow, way = db.grow, db.orientation
        db.grow = "CENTER"
        for _, case in ipairs({ { "HORIZONTAL", 0, 0, 0 }, { "HORIZONTAL", 2, 0, step }, { "VERTICAL", 0, 0, 0 }, { "VERTICAL", 2, step, 0 } }) do
            db.orientation = case[1]
            br.NativeOutside(db, case[2])
            point, rel, relPoint, x, y = br.native.root:GetPoint(1)
            assert(rel == holder and relPoint == "CENTER" and x == case[3] and y == case[4], case[1] .. " with " .. case[2] .. " clickable")
            local centred = false
            for _, other in pairs(br.native.states) do
                if other and other.on and select(2, other.host:GetPoint(1)) == br.native.bounds then centred = true end
            end
            assert(centred, "centred by the containers' own length")
        end
        db.grow, db.orientation = grow, way
    end
    secret = false
    br.Update()
    assert(not st.on and not br.native.root:IsShown(), "auras readable again: the clickable row alone")
    auras.player["Inner Fire"] = kept
    db.inCombat = nil
    class, known = wasClass, wasKnown
    br.Resolve()
    -- a pet reminder in that row: gone once the pet is back, and not back with the row in the next fight
    -- (its picture hangs on the row's root, which Your Buffs keeps shown)
    class, known, pet = "HUNTER", { [883] = true, [13165] = true }, false
    br.Resolve()
    br.petSettleAt = nil
    db.inCombat = "self,pet"
    br.Update()
    secret = true
    fight()
    local petState = assert(br.native.states["plain:pet"], "the pet's piece in the containers' row")
    assert(petState.on and petState.visual:IsShown() and br.native.root:IsShown(), "no pet: its icon shows")
    pet = true
    ui:emit("UNIT_PET", "player")
    br.petSettleAt = nil
    br.CombatUpdate()
    assert(br.native.root:IsShown() and not petState.on and not petState.visual:IsShown(), "the pet back: its icon is gone")
    secret = false
    peace()
    secret = true
    fight()
    assert(br.native.root:IsShown() and not petState.visual:IsShown(), "the next fight: still gone")
    pet = false
    br.CombatUpdate()
    assert(petState.on and petState.visual:IsShown(), "gone again: it shows again")
    pet = true
    secret = false
    peace()
    db.inCombat = nil
    class, known = wasClass, wasKnown
    br.Resolve()
    -- the same with a shaman's weapon buff (Windfury put on in the fight, perobutcher's report)
    do
        local wasEnchants = env.C_Item.GetWeaponEnchantInfo
        local on = false
        class, known = "SHAMAN", { [8024] = true, [324] = true }
        env.C_Item.GetWeaponEnchantInfo = function()
            return on and { { hasEnchant = true, enchantType = 3, enchantID = 5, timeLeft = 1800000 } } or {}
        end
        br.Resolve()
        db.inCombat = "self,weapon"
        br.Update()
        secret = true
        fight()
        local weapon = assert(br.native.states["plain:imbue"], "the weapon's piece in the containers' row")
        assert(weapon.visual:IsShown() and br.native.root:IsShown(), "bare: its icon shows")
        on = true
        ui:emit("WEAPON_ENCHANT_CHANGED")
        br.CombatUpdate()
        assert(not weapon.visual:IsShown(), "put on: gone")
        secret = false
        peace()
        secret = true
        fight()
        assert(br.native.root:IsShown() and not weapon.visual:IsShown(), "the next fight: still gone")
        secret = false
        peace()
        db.inCombat = nil
        env.C_Item.GetWeaponEnchantInfo = wasEnchants
        class, known = wasClass, wasKnown
        br.Resolve()
    end
-- a Custom Reminder with a spell ID counts as one of Your Buffs in a fight (Edvard's Touch of Weakness);
-- one with only items is read by the buff its item gives, its use spell (12-18, eshreff: Headmaster's Charge)
    local wasClass, wasKnown, wasCustom = class, known, db.custom
    class, known = "PRIEST", {}
    db.custom = { PRIEST = { { id = 1, spells = { 19266 } }, { id = 2, items = { 124 } } } }
    local list = {}
    br.CustomEntries(list)
    assert(br.SelfBuff(list[1]) and br.SelfIDs(list[1])[19266], "by spell ID: one of Your Buffs")
    assert(br.SelfBuff(list[2]) and br.SelfIDs(list[2])[1124], "items only: by the item's use spell")
    br.Resolve()
    db.inCombat = "self"
    br.Update()
    secret = true
    fight()
    local st = assert(br.native.states["aura:custom1"], "its pieces made for the fight")
    assert(st.on and st.gate.groups.fui.candidates.includeSpellIDs[19266], "the containers read it by its ID")
    assert(br.native.states["aura:custom2"].gate.groups.fui.candidates.includeSpellIDs[1124], "the item's buff read by its ID")
    secret = false
    peace()
    db.inCombat, db.custom = nil, wasCustom
    class, known = wasClass, wasKnown
    br.Resolve()
    br.Update()
    br.Update()
end

local fades = {}
env.UIFrameFadeIn = function(frame, duration, from, to) fades[#fades + 1] = { frame, duration, from, to } end
env.UIFrameFadeOut = env.UIFrameFadeIn
db.fadeIn, db.fadeOut, db.showParty = "fast", "slow", false
br.Update()
assert(fades[1][2] == 0.4 and fades[1][4] == 0)
ui:flushTimers()
assert(br.shownCount == 0 and not iconFor("imbue"))
db.showParty, db.readyCheck = true, true
br.Update()
assert(fades[2][2] == 0.2 and fades[2][4] == 1)
-- Edit Mode's samples go at once when it closes, whatever Hide Speed says; a real reminder still fades
do
    local was = #fades
    db.fadeOut, db.showParty = "slower", false
    ui.editing = true
    br.Update()
    assert(br.shownCount > 0, "samples in Edit Mode")
    ui.editing = false
    br.Update()
    assert(br.shownCount == 0 and not br.fadingOut and not iconFor("imbue"), "closed: gone, no fade")
    db.showParty = true
    br.Update()
    ui:flushTimers()
    db.showParty = false
    br.Update()
    assert(br.fadingOut, "a real reminder fades as before")
    db.fadeOut, db.showParty = "slow", true
    br.Update()
    while #fades > was do fades[#fades] = nil end
end
ui:emit("READY_CHECK")
assert(br.readyUntil == env.GetTime() + 8 and iconFor("imbue").glow:IsShown())
do
    -- a second ready check 4 seconds in: the first one's end leaves its glow alone
    local started = ui.time
    ui.time = started + 4
    ui:emit("READY_CHECK")
    ui.time = started + 8.1
    ui:flushTimers()
    assert(br.readyUntil == started + 12, "the second still runs")
    ui.time = started + 12.1
    ui:emit("READY_CHECK")
    ui.time = ui.time + 8.1
    ui:flushTimers()
    assert(br.readyUntil == nil, "and ends")
end
-- Soulstone, Keep It On: Healers by default, Tanks when picked (the tank in party1)
do
    class, role, group = "WARLOCK", "HEALER", true
    known = { [693] = true }
    auras.player, auras.party1 = {}, {}
    bag[5232] = 1
    db.soulstone = nil
    br.Resolve()
    br.Update()
    local icon = iconFor("soulstone")
    assert(icon and icon:GetAttribute("*unit*") == "player", "Healers: the healer, here you")
    db.soulstone = "tank"
    br.Update()
    assert(iconFor("soulstone"):GetAttribute("*unit*") == "party1", "Tanks: the tank")
    -- Group Buffs on Only Me: the soulstone still goes to the group's tank
    local scope = db.group
    db.group = "self"
    br.Update()
    assert(iconFor("soulstone") and iconFor("soulstone"):GetAttribute("*unit*") == "party1", "Only Me is for buffs")
    db.group = scope
    db.soulstone, bag[5232] = nil, nil
end

-- a reminder with no spell or item tooltip names itself
do
    assert(br.TipTitle({ def = { key = "durability", durability = true }, names = {} }) == "Low Durability")
    assert(br.TipTitle({ def = { key = "camp", camp = true }, names = { ["Cozy Fire"] = true } }) == "Cozy Fire",
        "a buff's name first")
    assert(br.TipTitle({ def = { key = "oil", weapon = "oil" }, names = {} }) == "Weapon Oil / Stone")
    assert(br.TipTitle({ def = { key = "poison", weapon = "poison" }, names = {} }) == "Weapon Buffs")
    assert(br.TipTitle({ def = { key = "pet", pet = "HUNTER" }, names = {} }) == "Pets")
    assert(br.TipTitle({ def = { key = "fortitude", group = true }, castID = 10938, names = {} }) == env.C_Spell.GetSpellName(10938))
    assert(br.TipTitle({ def = { key = "x" }, names = {} }) == "Buff Reminders", "never the bare key")
    assert(br.TipTitle(nil) == nil)
end

-- Soul Link in a battleground: the aura containers match the buff on you (25228), not only the talent
do
    local ids = br.SelfIDs({ def = { key = "soulLink", cast = { 19028 }, buffs = { 19028, 25228 } }, names = {} })
    assert(ids[25228] and ids[19028], "Soul Link: both IDs")
    local src = io.open("Modules/BuffReminders.lua"):read("*a")
    assert(src:find("key = \"soulLink\", cast = { 19028 }, buffs = { 19028, 25228 }", 1, true), "the list carries the buff ID")
end

-- Battlegrounds (eshreff 12-21): out of a fight, a group buff and food / flask / elixirs show while gone from
-- you, through the aura containers; blessings, stones and custom items stay out
do
    local was = env.UnitClass
    local intellect = { def = { key = "intellect", group = true, casters = true, cast = { 1459 }, buffs = { 1459, 23028 },
        stronger = { [11396] = 25 } }, classBuff = true, names = {} }
    local food = { def = { key = "food", consumable = true, buffs = { 19705 }, ids = { 18192 }, lockedIDs = { 24799 } }, names = {} }
    local elixir = { def = { key = "mongoose", elixir = true, buff = 17538 }, names = {} }
    assert(br.LockedOnYou(intellect) and br.LockedOnYou(food) and br.LockedOnYou(elixir))
    assert(not br.LockedOnYou({ def = { key = "blessing", blessing = true, group = true }, classBuff = true, names = {} }))
    assert(not br.LockedOnYou({ def = { key = "healthstone", healthstone = true }, classBuff = true, names = {} }))
    env.UnitClass = function() return "Warrior", "WARRIOR" end
    assert(not br.LockedOnYou(intellect), "a mana buff never reminds a warrior")
    env.UnitClass = was
    local ids = br.SelfIDs(intellect)
    assert(ids[1459] and ids[23028] and ids[11396], "Brilliance and a stronger Intellect buff count as on you")
    ids = br.SelfIDs(food)
    assert(ids[19705] and ids[18192] and ids[24799], "every Well Fed by ID")
    assert(br.SelfIDs(elixir)[17538])
end

-- Battlegrounds (eshreff 12-30): the food reminder's own containers know Forever's Well Fed buffs too, so
-- eating there makes it go away
do
    local wasSecret, was, wasFood = secret, db.consumables, db.food
    db.consumables, db.food = "always", true
    br.Resolve()
    secret = true
    br.Update()
    local st = assert(br.native.states["aura:food"], "the food reminder goes through the containers there")
    local ids = st.gate.groups.fui.candidates.includeSpellIDs
    for _, id in ipairs({ 19705, 24799, 25661, 1225780, 1248406, 1248422, 1249520, 1249926, 1319310, 470361 }) do
        assert(ids[id], "a food buff the reminder misses in a battleground: " .. id)
    end
    assert(not ids[17538], "an elixir's buff is not food")
    secret, db.consumables, db.food = wasSecret, was, wasFood
    br.Resolve()
    br.Update()
end

-- (12-21 audit B1) Only Provider: a warrior in another raid group doesn't give you Battle Shout
do
    local raid, num, exists, cls = env.IsInRaid, env.GetNumGroupMembers, env.UnitExists, env.UnitClass
    env.IsInRaid, env.GetNumGroupMembers = function() return true end, function() return 10 end
    env.UnitExists = function(unit) return unit == "player" or unit == "party1" or unit == "raid5" end
    env.UnitClass = function(unit)
        local token = (unit == "player" or unit == "raid5") and "WARRIOR" or "PRIEST"
        return token, token
    end
    assert(br.OtherProvider(false), "a raid-wide buff: another warrior anywhere in the raid counts")
    assert(not br.OtherProvider(true), "a party-wide buff: only your own group counts")
    env.IsInRaid, env.GetNumGroupMembers, env.UnitExists, env.UnitClass = raid, num, exists, cls
end

-- (12-21 audit B4) a member with Greater Intellect (+25) isn't missing a mage's 22-Intellect rank; the 31 rank still reminds
do
    local wasClass, wasKnown, wasAuras = class, known, auras
    local cls = env.UnitClass
    env.UnitClass = function(unit)
        local token = unit == "party1" and "PRIEST" or class
        return token, token
    end
    class, known = "MAGE", { [10156] = true }
    for k in pairs(auras) do auras[k] = nil end
    auras.player = { ["Spell 10156"] = { expirationTime = 0 } }
    auras.party1 = { ["Spell 11396"] = { expirationTime = 0 } }
    br.Resolve()
    br.Update()
    assert(not iconFor("intellect"), "a stronger Intellect elixir counts as covered")
    known = { [10157] = true }
    auras.player = { ["Spell 10157"] = { expirationTime = 0 } }
    br.Resolve()
    br.Update()
    assert(iconFor("intellect"), "a rank stronger than the elixir still reminds")
    auras.player, auras.party1 = {}, nil
    class, known, env.UnitClass = wasClass, wasKnown, cls
    br.Resolve()
    br.Update()
end

-- Camping and Rest: a click on the camp reminder sits you down, off your mount first
do
    local wasCamping, wasEmote, wasDismount, wasMounted = db.camping, env.C_ChatInfo, env.Dismount, env.IsMounted
    local did = {}
    env.C_ChatInfo = { PerformEmote = function(token) did[#did + 1] = token end }
    env.Dismount = function() did[#did + 1] = "dismount" end
    env.IsMounted = function() return true end
    db.camping = true
    br.Resolve()
    br.Update()
    local icon = assert(iconFor("camp"), "no Camp Benefits")
    icon:RunScript("OnMouseUp", "LeftButton")
    assert(table.concat(did, " ") == "dismount SIT", table.concat(did, " "))
    ui.combat = true
    icon:RunScript("OnMouseUp", "LeftButton")
    ui.combat = false
    assert(#did == 2, "not in a fight")
    db.camping, env.C_ChatInfo, env.Dismount, env.IsMounted = wasCamping, wasEmote, wasDismount, wasMounted
    br.Resolve()
    br.Update()
end
-- Camping and Rest: three Well-Rested stacks remind again as they run out (Remind Before It Ends)
do
    local level, get, wasCamping, wasBefore = env.UnitLevel, env.C_UnitAuras.GetPlayerAuraBySpellID, db.camping, db.before
    local rest
    env.UnitLevel = function() return 30 end
    env.C_UnitAuras.GetPlayerAuraBySpellID = function(id) if id == 429959 then return rest end return get(id) end
    bag[211527], db.camping, db.before = 1, true, 10
    local function Shows(stacks, left)
        rest = stacks and { applications = stacks, duration = 7200, expirationTime = left and env.GetTime() + left or 0 }
        br.Resolve()
        br.Update()
        return iconFor("sleepingBag") ~= nil
    end
    assert(Shows(nil) and Shows(2, 3600), "missing stacks remind")
    assert(not Shows(3, 3600) and not Shows(3), "three stacks with time left, or no end: quiet")
    assert(Shows(3, 300), "three stacks running out remind")
    db.before = 0
    assert(not Shows(3, 300), "Only When Missing")
    env.UnitLevel, env.C_UnitAuras.GetPlayerAuraBySpellID = level, get
    bag[211527], db.camping, db.before = nil, wasCamping, wasBefore
    br.Resolve()
    br.Update()
end


-- Arcane Brilliance picked in the menu: what a click casts, and its icon; a member too low gets Arcane Intellect
do
    local wasClass, wasKnown, wasAuras, level = class, known, auras.player, env.UnitLevel
    class, known = "MAGE", { [10156] = true }
    names[10156], names[10157], names[23028] = "Arcane Intellect", "Arcane Intellect", "Arcane Brilliance"
    auras.player = {}
    env.UnitLevel = function() return 60 end
    local learned = env.C_Spell.GetSpellLevelLearned
    env.C_Spell.GetSpellLevelLearned = function(id) return id == 23028 and 56 or 42 end
    br.Resolve()
    br.Update()
    menus["Arcane Brilliance"] = nil
    iconFor("intellect"):RunScript("OnMouseUp", "RightButton")
    assert(not menus["Arcane Brilliance"], "not offered before you know it")
    known[23028] = true
    br.Resolve()
    br.Update()
    assert(iconFor("intellect"):GetAttribute("spell") == "Arcane Intellect", "the normal one unless picked")
    iconFor("intellect"):RunScript("OnMouseUp", "RightButton")
    assert(menus["Arcane Intellect"].selected() and not menus["Arcane Brilliance"].selected())
    menus["Arcane Brilliance"].pick()
    assert(db.intellectCast == "wide" and iconFor("intellect"):GetAttribute("spell") == "Arcane Brilliance")
    env.UnitLevel = function() return 40 end
    br.Update()
    assert(iconFor("intellect"):GetAttribute("spell") == "Arcane Intellect", "too low for Brilliance")
    db.intellectCast = nil
    env.UnitLevel, env.C_Spell.GetSpellLevelLearned = level, learned
    class, known, auras.player = wasClass, wasKnown, wasAuras
    br.Resolve()
    br.Update()
end

-- a Custom Reminder for a spell of yours goes while the spec doesn't have it (Water Shield in Enhancement)
do
    local wasClass, wasKnown, wasCustom = class, known, db.custom
    class, known = "SHAMAN", { [408510] = true }
    db.custom = { SHAMAN = { { id = 1, spells = { 408510 } }, { id = 2, spells = { "Someone's Buff" } }, { id = 3, spells = { 408510 }, items = { 124 } } } }
    local function keys()
        local list, got = {}, {}
        br.CustomEntries(list)
        for _, entry in ipairs(list) do got[#got + 1] = entry.def.key end
        return table.concat(got, " ")
    end
    assert(keys() == "custom1 custom2 custom3")
    known = {}
    assert(keys() == "custom2 custom3", "the lost spell's goes; another player's buff and one with an item stay")
    known = { [408510] = true }
    assert(keys() == "custom1 custom2 custom3", "back with the spell")
    class, known, db.custom = wasClass, wasKnown, wasCustom
end

print("PASS: buff reminders for group ranks, melee weapons, pets, consumables, dialogs and Edit Mode")
