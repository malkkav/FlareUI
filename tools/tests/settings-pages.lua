-- Settings page callbacks bridge saved settings, game CVars and running modules.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S = ui.env, ns.Settings
-- the real Conditions (Core.lua): the Tooltips page needs SplitKeep for its Out of Combat tick
local coreUi, coreNs = dofile("tools/tests/fixtures/core.lua")()
coreUi.env.tContains = function(list, value) for _, v in ipairs(list) do if v == value then return true end end return false end
ns.Conditions = coreNs.Conditions
local calls, cvars, bits = {}, { combinedBags = "1", WorldTextScale = "1" }, {}
local function record(name) return function() calls[name] = (calls[name] or 0) + 1 end end
local function getCVar(key) return cvars[key] end
local function getBool(key) return cvars[key] == "1" end
local function setCVar(key, value) cvars[key] = tostring(value) end
E.GetCVar, E.GetCVarBool, E.SetCVar = getCVar, getBool, setCVar
E.C_CVar = { GetCVar = getCVar, GetCVarBool = getBool, SetCVar = setCVar,
    GetCVarInfo = getCVar, GetCVarBitfield = function(_, index) return bits[index] end,
    SetCVarBitfield = function(_, index, value) bits[index] = value end }
local fonts = {}
ns.UnitFrames = {
    FontElements = function(unit) return unit == "player" and { "names", "auras", "level" } or { "names" } end,
    FontDb = function(unit, element)
        fonts[unit] = fonts[unit] or {}
        fonts[unit][element] = fonts[unit][element] or { face = "Custom", size = 12 }
        return fonts[unit][element]
    end,
    Refresh = record("unit"),
}
ns.ResourceBars = { SetTimerBars = record("timers") }
ns.UFFontDefault = function() return { face = "Custom", size = 12, enableShadow = false } end
ns.Bags = {
    GetOtherBagAddon = function() return ui.otherBag end,
    IsCombined = function() return getBool("combinedBags") end,
    View = function() return S:GetPath("tweaks.bagView") or "all" end,
    Refresh = record("bags"), Filter = { Refresh = record("bag filter") },
}
ns.Chat = { RefreshAll = record("chat"), GetOtherChatAddon = function() return ui.otherChat end, GetClashingChatAddon = function() return ui.clash end,
    EditBoxBorder = function(db) return db.editBoxBorder or "thick" end }
ns.Tweaks = {
    CameraDefault = function(name) return name == "cameraZoomSpeed" and 20 or 1.9 end,
    Refresh = record("tweaks"), UIScale = { Remember = record("scale") },
}
ns.Minimap = { Refresh = record("map"), PlaceAllButtons = record("buttons"), LoadedScanners = function() return { "Scanner" } end }
local inDrawer = "none"
ns.MinimapBag = {
    AddonChoices = function() return { { "A", "Addon A" }, { "B", "Addon B" } } end,
    SetInDrawer = function(value) inDrawer = value == "" and "none" or value end,
    InDrawer = function() return inDrawer end,
}
local mouseAll, mouseKinds
ns.Tooltips = {
    Mouseover = function(kind) return mouseAll or mouseKinds and mouseKinds[kind] end,
    SetMouseover = function(value) mouseAll, mouseKinds = value, {} end,
    SetKindMouseover = function(kind, value) mouseKinds[kind] = value end,
    Refresh = record("tips"),
}
ns.DamageMeter = { Refresh = record("meter"), ApplyVisibility = record("meter visibility"), PlaceThreatWindow = record("threat placement") }
ns.BuffReminders = {
    Update = record("reminders"), ExtraKeys = function() return {} end,
    ElixirKeys = function() return {} end, ExtraChoices = function() return {} end, ElixirChoices = function() return {} end,
}
ns.OtherControllerAddon = function() return ui.otherController end
local hiddenAuras, shownAuras = { [101] = "target" }, { [102] = "party" }
ns.HiddenAuras = {
    PLACES = { "auras", "target", "party" }, stamp = 0,
    Saved = function(list) return list == "shown" and shownAuras or hiddenAuras end,
    ListOf = function(id) return hiddenAuras[id] and "hidden" or shownAuras[id] and "shown" end,
    Changed = function() ns.HiddenAuras.stamp = ns.HiddenAuras.stamp + 1 end,
    Add = function(id) hiddenAuras[id] = ""; ns.HiddenAuras.Changed() end,
}
E.C_Spell = { GetSpellName = function(id) return ({ [101] = "Shield", [102] = "Blessing", [103] = "Renew" })[id] end,
    GetSpellTexture = function(id) return id + 1000 end, IsSpellHarmful = function() return false end }
E.C_UnitAuras = { GetAuraDataByIndex = function(_, index, filter) if index == 1 and filter == "HELPFUL" then return { spellId = 103 } end end,
    GetPlayerAuraBySpellID = function() return nil end }
E.C_Secrets = { GetSpellAuraSecrecy = function() return 0 end }
E.canaccessvalue = function() return true end
for _, file in ipairs({
    "About", "ActionBars", "CooldownManager", "UnitFrames", "ResourceBars", "Nameplates", "Chat", "DamageMeter",
    "Tooltips", "Auras", "BuffReminders", "Minimap", "QuestTracker", "RadialMenu", "QualityOfLife", "BagsLooting", "Advanced", "Language",
}) do
    ui:load("Settings/Pages/" .. file .. ".lua", ns)
end
for _, module in pairs(S.modules) do
    if module.enabled then S:SetPath(module.enabled, true) end
end

local function row(key) return assert(S.rows[key], key) end
local function setting(path) return S:GetPath(path) end
local function set(key, value) row(key):Set(value) end

assert(S:Groups()[1].modules[1].key == "about" and S:Groups()[2].modules[1].key == "np")
assert(#S:Search("transparency") > 0 and #S:Search("!nothing-to-match") == 0)
-- search: a page name links its page first; the slash commands are found; US spellings find British labels;
-- the first tabs once called Settings still answer to that word
do
    local first = S:Search("chat")[1]
    assert(first.key == "link:ch:" and first:Label() == "Chat" and first.tab == nil, "a page name links its page first")
    local function Has(results, key)
        for _, r in ipairs(results) do if r.key == key then return r end end
    end
    local kb = assert(Has(S:Search("quick keybind"), "cmd:/kb"), "a command is found by its text")
    assert(kb:Label() == "/kb or /fui kb" and kb:Description():find("Quick Keybind Mode", 1, true) and kb.module == "about")
    assert(Has(S:Search("/kb"), "cmd:/kb"), "a command is found by itself")
    assert(#S:Search("center") > 0 and #S:Search("center") == #S:Search("centre"), "center finds Centre")
    assert(#S:Search("gray") == #S:Search("grey") and #S:Search("behavior") == #S:Search("behaviour"))
    assert(Has(S:Search("settings"), "link:uf:settings"), "the renamed first tab keeps the word settings")
    assert(S:ModuleText("uf", "tabs")[1] == "Frames" and S:ModuleText("tt", "tabs")[1] == "Look")
end
-- Chat, Meters and Minimap: an Edit ... in Edit Mode button in the page header, which opens plain Edit Mode
for key, text in pairs({ ch = "Edit Chat in Edit Mode", dm = "Edit Meters in Edit Mode", mm = "Edit Minimap in Edit Mode" }) do
    assert(S.modules[key].editMode and S.modules[key].editMode() == nil and S:ModuleText(key, "editButton") == text, key)
end
assert(S:ModuleText("mm", "editNote") == "The minimap's fading is set in Edit Mode.")
assert(row("ch.editBoxBorder"):Get() == "thick")
set("ch.editBoxStyle", "flareui")
assert(row("ch.editBoxBorder"):IsHidden())
set("ch.headerButtons", "channels,volume")
assert(row("ch.headerButtons"):Get() == "channels,volume" and setting("chat.socialHide") and not setting("chat.channelHide"))
assert(not setting("chat.copyHeader") and row("ch.copyButton").section == "ch.frame")
set("ch.headerButtons", "copy,volume")
assert(row("ch.headerButtons"):Get() == "copy,volume" and setting("chat.copyHeader") == true)
set("ch.headerButtons", "channels,volume")
assert(setting("chat.copyHeader") == false)
set("ch.icons", "raceIcons,classIcons")
assert(row("ch.icons"):Get() == "raceIcons,classIcons" and setting("chat.linkIcons") == false and setting("chat.allyIcon") == false)
set("ch.icons", "allyIcon")
assert(setting("chat.allyIcon") == true and setting("chat.raceIcons") == false)
set("ch.channelNames", "short")
assert(row("ch.channelNames"):Get() == "short" and setting("chat.shortChannels"))
ui.otherChat = "Prat"
assert(S.modules.ch.banner():find("Prat", 1, true) and calls.chat == 7)
ui.otherChat, ui.clash = nil, "Chatter"
assert(S.modules.ch.banner():find("Chatter changes the chat too", 1, true))
ui.clash = nil
assert(S.modules.ch.banner() == nil)
ui.otherChat = "Prat"

local pending = S:PendingCount()
assert(row("ab.xpBar"):Get() == "split")
set("ab.xpBar", "off")
assert(row("ab.xpText"):IsDisabled() and S:PendingCount() == pending + 1)
set("ab.xpBar", "double")
assert(row("ab.xpBar"):Get() == "double" and S:PendingCount() == pending)
S:SetPath("actionbars.xpbar.bubbles", true)
assert(row("ab.xpBubbles"):Get() == "20", "old separator switch reads as 20")
set("ab.xpBubbles", "10")
assert(row("ab.xpBubbles"):Get() == "10" and setting("actionbars.xpbar.bubbles") == 10)
assert(row("ab.xpRestStyle"):Get() == "original")
set("ab.xpRestStyle", "stripes")
assert(row("ab.xpRestStyle"):Get() == "stripes" and setting("actionbars.xpbar.restStyle") == "stripes")
set("ab.xpRestStyle", "original")
assert(row("ab.xpRestStyle"):Get() == "original")
set("ab.xpQuest", "zone")
assert(row("ab.xpQuest"):Get() == "zone" and setting("actionbars.xpbar.questXP"))
set("qt.sort", "progress")
assert(not row("qt.zoneHeaders"):IsDisabled(), "(11-26) never greyed: its text says it needs a zone sort")
set("qt.sort", "zone")
assert(not row("qt.zoneHeaders"):IsDisabled())
-- Button Text, Button Effects and Spells tick the old switches, saved as they were (keybinds and
-- macro names saved inverted as the hide values)
local textWas = row("ab.buttonTextShow"):Get()
assert(textWas:find("keybind") and textWas == row("ab.buttonTextShow").resetValue(), textWas)
set("ab.buttonTextShow", "macro,rank")
assert(setting("actionbars.hideHotkeys") == true and setting("actionbars.hideMacroText") == false and setting("actionbars.showSpellRank") == true)
assert(row("ab.buttonTextShow"):Get() == "macro,rank")
set("ab.buttonTextShow", "none")
assert(setting("actionbars.hideHotkeys") == true and setting("actionbars.hideMacroText") == true and setting("actionbars.showSpellRank") == false)
set("ab.buttonTextShow", row("ab.buttonTextShow").resetValue())
assert(row("ab.buttonTextShow"):Get() == textWas and setting("actionbars.hideHotkeys") == false, "back to the defaults")
-- Clean Keybinds (Core.lua's default on: core-profile-lifecycle.lua): ticked next to Keybind; unticked it
-- is saved off; a save from before the pick existed (no value) reads as ticked, so nobody's keys change
ns.defaults.profile.actionbars = { cleanHotkeys = true }
set("ab.buttonTextShow", "keybind,clean")
assert(setting("actionbars.cleanHotkeys") == true and row("ab.buttonTextShow"):Get() == "keybind,clean")
set("ab.buttonTextShow", "keybind")
assert(setting("actionbars.cleanHotkeys") == false and setting("actionbars.hideHotkeys") == false)
assert(row("ab.buttonTextShow"):Get() == "keybind")
S:SetPath("actionbars.cleanHotkeys", nil)
assert(row("ab.buttonTextShow"):Get() == "keybind,clean", row("ab.buttonTextShow"):Get())
ns.defaults.profile.actionbars = nil
for _, key in ipairs({ "procGlow", "activeHighlight", "castAnimations" }) do S:SetPath("actionbars." .. key, true) end
S:SetPath("actionbars.equippedBorder", false)
assert(row("ab.buttonEffects"):Get() == "procGlow,activeHighlight,castAnimations", row("ab.buttonEffects"):Get())
set("ab.buttonEffects", "equippedBorder")
assert(setting("actionbars.equippedBorder") == true and setting("actionbars.procGlow") == false and setting("actionbars.castAnimations") == false)
set("ab.buttonEffects", "procGlow,equippedBorder")
assert(setting("actionbars.procGlow") == true and setting("actionbars.equippedBorder") == true)
-- Cooldown Flash: Off first (the Flash When Ready switch off), else the switch on and its shortest cooldown
assert(row("ab.cooldownFlash"):Get() == "off", row("ab.cooldownFlash"):Get())
set("ab.cooldownFlash", "30")
assert(setting("actionbars.flashReady") == true and setting("actionbars.flashMinimum") == "30" and row("ab.cooldownFlash"):Get() == "30")
set("ab.cooldownFlash", "off")
assert(setting("actionbars.flashReady") == false and row("ab.cooldownFlash"):Get() == "off")
set("ab.cooldownFlash", "0")
assert(setting("actionbars.flashReady") == true and row("ab.cooldownFlash"):Get() == "0", "Any Length")
set("ab.cooldownFlash", "off")
assert(row("ab.spells"):Get() == row("ab.spells").resetValue() and not row("ab.spells"):Get():find("rightClick"), row("ab.spells"):Get())
set("ab.spells", "rightClickSelfCast")
assert(setting("actionbars.rightClickSelfCast") == true and setting("actionbars.stopAutoAddSpells") == false and setting("actionbars.autoRanks") == false)
set("ab.spells", "stopAutoAdd,autoRanks")
assert(setting("actionbars.stopAutoAddSpells") == true and setting("actionbars.autoRanks") == true and setting("actionbars.rightClickSelfCast") == false)

assert(not row("bl.bagColumns"):IsDisabled() and row("bl.combinedNote"):IsHidden())
set("bl.bagCombined", false)
assert(row("bl.bagColumns"):IsDisabled() and not row("bl.bankColumns"):IsDisabled())
assert(not row("bl.combinedNote"):IsHidden())
ui.otherBag = "Bagnon"
assert(row("bl.bankColumns"):IsDisabled() and row("bl.bagAddonNote").textFn():find("Bagnon", 1, true))
assert(not row("bl.bankAddonNote"):IsHidden() and row("bl.bankAddonNote").textFn():find("Bagnon", 1, true))
assert(row("bl.bankColumns").tab == "bank" and row("qol.repair").tab == "bank" and row("bl.delete").tab == "bags")
ui.otherBag = nil
set("bl.bagView", "rowsSets")
assert(row("bl.bagView"):Get() == "rowsSets" and calls["bag filter"] == 1)
set("bl.bagSkinSlots", "thick,rarity")
assert(row("bl.bagSkinSlots"):Get() == "thick,rarity" and setting("tweaks.bagThickBorders") and setting("tweaks.bagRarity"))
set("bl.bagSkinSlots", "off")
assert(row("bl.bagSkinSlots"):Get() == "off" and setting("tweaks.bagSkinSlots") == false and setting("tweaks.bagPlainEmpty") == false)
-- Plain Empty Slots lives in Skin Item Slots and works with the skin off
set("bl.bagSkinSlots", "plain")
assert(row("bl.bagSkinSlots"):Get() == "plain" and setting("tweaks.bagSkinSlots") == false and setting("tweaks.bagPlainEmpty"))
set("bl.bagSkinSlots", "rarity,plain")
assert(row("bl.bagSkinSlots"):Get() == "thin,rarity,plain" and setting("tweaks.bagSkinSlots") and not setting("tweaks.bagThickBorders"))
-- Item Icons: six switches in one dropdown, saved as before
set("bl.bagItemIcons", "itemLevel,set")
assert(row("bl.bagItemIcons"):Get() == "itemLevel,set" and setting("tweaks.bagSetIcon") and setting("tweaks.bagItemLevel"))
assert(setting("tweaks.bagJunkIcon") == false and setting("tweaks.petFood") == false and setting("tweaks.bagBoE") == false)
set("bl.bagItemIcons", "setName")
assert(row("bl.bagItemIcons"):Get() == "setName" and setting("tweaks.bagSetName") and not setting("tweaks.bagSetIcon"))
set("bl.bagItemIcons", "unusable")
assert(row("bl.bagItemIcons"):Get() == "unusable" and setting("tweaks.bagUnusable") and not setting("tweaks.bagSetName"))
set("bl.bagItemIcons", "none")
assert(row("bl.bagItemIcons"):Get() == "none" and setting("tweaks.bagItemLevel") == false)
-- Loot Feed Show: Money, Skill-Ups and Owned Count
set("bl.lootFeedShow", "owned")
assert(row("bl.lootFeedShow"):Get() == "owned" and setting("tweaks.lootFeedOwned") and setting("tweaks.lootFeedMoney") == false)
set("bl.lootFeed", "round")
assert(row("bl.lootFeed"):Get() == "round" and not row("bl.lootFeedQuality"):IsDisabled())
set("bl.lootFeed", "off")
assert(row("bl.lootFeedQuality"):IsDisabled() and setting("tweaks.lootFeedIcons") == "round")
assert(row("bl.lootFeedTime"):IsDisabled(), "Line Time greys with the feed off")

assert(row("qol.cameraMaxZoom"):Get() == 1.9)
set("qol.cameraMaxZoom", 2.4)
assert(setting("tweaks.cameraMaxZoom") == 2.4)
set("qol.cameraMaxZoom", 1.9)
assert(setting("tweaks.cameraMaxZoom") == nil and row("qol.cameraMaxZoom"):Get() == 1.9)
-- (the flight list took Coordinates on the World Map's place)
assert(S.rows["qol.mapCoords"] == nil)
set("qol.flightDestinations", true)
assert(setting("tweaks.flightDestinations") == true and row("qol.flightDestinations"):Get())
-- Auto Wand: off for everyone; the modifier switch greys without it
assert(not setting("tweaks.autoWand") and row("qol.autoWandKeep"):IsDisabled())
set("qol.autoWand", true)
assert(setting("tweaks.autoWand") == true and not row("qol.autoWandKeep"):IsDisabled())
set("qol.autoWand", false)
-- World Map (12-18): Fade While Moving, Zone Levels and Unexplored Areas as toggles over their own saved switches;
-- an open map follows Unexplored Areas
ns.MapReveal = { Refresh = record("reveal") }
for _, key in ipairs({ "qol.mapFade", "qol.zoneLevels", "qol.mapReveal" }) do assert(S.rows[key] == nil, key .. " is in World Map now") end
-- Equipment Sets: a set per talent group (this character's, not the profile's), and the vendor switches
do
    local sets, refreshed = { 3, "none" }, 0
    ns.EquipmentSets = { TalentChoices = function() return { { "none", "None" }, { 3, "Tank" } } end,
        TalentSet = function(group) return sets[group] end, SetTalentSet = function(group, value) sets[group] = value end,
        Refresh = function() refreshed = refreshed + 1 end }
    assert(row("qol.setPrimary"):Get() == 3 and row("qol.setSecondary"):Get() == "none", "each row its own group")
    set("qol.setSecondary", 3)
    assert(sets[2] == 3 and row("qol.setSecondary"):Choices()[2].text == "Tank" and row("qol.setPrimary").resetValue() == "none")
    assert(not setting("tweaks.setBuyBack") and not setting("tweaks.setSellGuard"), "off for everyone")
    set("qol.setBuyBack", true)
    set("qol.setSellGuard", true)
    assert(setting("tweaks.setBuyBack") and setting("tweaks.setSellGuard") and refreshed == 2)
    set("qol.setBuyBack", false)
    set("qol.setSellGuard", false)
    ns.EquipmentSets = nil
end
assert(row("qol.worldMap"):Get() == "none" and row("qol.worldMap").resetValue() == "none")
set("qol.worldMap", "zoneLevels,reveal")
assert(setting("tweaks.mapReveal") == true and setting("tweaks.zoneLevels") == true and setting("tweaks.mapNoFade") == false)
assert(row("qol.worldMap"):Get() == "zoneLevels,reveal" and calls.reveal == 1)
set("qol.worldMap", "none")
assert(setting("tweaks.mapReveal") == false and setting("tweaks.zoneLevels") == false and calls.reveal == 2)
-- the pins: a saved switch each, at once. Dungeon Maps has no option: always on with the module
ns.MapPins = { Refresh = record("pins") }
set("qol.worldMap", "dungeons,flights,boats")
assert(setting("tweaks.mapDungeons") and setting("tweaks.mapFlights") and setting("tweaks.mapBoats"))
assert(row("qol.worldMap"):Get() == "dungeons,flights,boats" and calls.pins == 1)
set("qol.worldMap", "none")
assert(setting("tweaks.mapDungeons") == false)
ns.MapPins = nil
-- Restock at Vendors: the ticked kinds in one saved value; each kind's stacks grey until it is ticked
ns.Restock = { Refresh = record("restock") }
assert(row("qol.restock"):Get() == "none" and row("qol.restockAmmo"):IsDisabled())
set("qol.restock", "reagents,ammo")
assert(setting("tweaks.restock") == "reagents,ammo" and calls.restock == 1)
assert(not row("qol.restockAmmo"):IsDisabled() and not row("qol.restockReagents"):IsDisabled() and row("qol.restockWater"):IsDisabled())
set("qol.restock", "none")
assert(setting("tweaks.restock") == "none" and row("qol.restock").resetValue() == "none")
ns.Restock = nil
-- Best Item Macros: a tick asks for the macro on the cursor
do
    local ticked
    ns.SmartMacros = { Apply = function(now) ticked = now end }
    set("qol.smartMacros", "health,bandage")
    assert(setting("tweaks.smartMacros") == "health,bandage" and ticked == true)
    set("qol.smartMacros", "none")
    assert(setting("tweaks.smartMacros") == "none" and row("qol.smartMacros").resetValue() == "none")
    ns.SmartMacros = nil
end
-- Space and Number Keys in NPC Dialogs, off at first, each on its own; Upkeep's two newest choices
ns.QuestRewards = { Apply = record("dialogKeys") }
assert(not row("qt.dialogSpace"):Get() and not row("qt.dialogNumbers"):Get())
set("qt.dialogSpace", true)
assert(setting("objectivetracker.dialogSpace") == true and not setting("objectivetracker.dialogNumbers") and calls.dialogKeys == 1)
set("qt.dialogSpace", false)
set("qt.dialogNumbers", true)
assert(setting("objectivetracker.dialogNumbers") == true and calls.dialogKeys == 3)
set("qt.dialogNumbers", false)
ns.QuestRewards = nil
do
    local was = row("br.upkeepPick"):Get()
    set("br.upkeepPick", "training,talents")
    assert(setting("auras.reminder.training") and setting("auras.reminder.talents") and row("br.upkeepPick"):Get() == "training,talents")
    set("br.upkeepPick", was)
    assert(not setting("auras.reminder.training"))
end
-- (12-18) the fade choice is Stop Fading While Moving: its own saved switch, not the old tweaks.mapFade
set("qol.worldMap", "fade")
assert(setting("tweaks.mapNoFade") == true and setting("tweaks.mapFade") == nil and row("qol.worldMap"):Get() == "fade")
set("qol.worldMap", "none")
assert(setting("tweaks.mapNoFade") == false)
-- the gryphons left Quality of Life: Blizzard's Edit Mode option hides them
assert(not S.rows["qol.gryphons"])

set("mm.style", "round")
assert(row("mm.squareBorder"):IsHidden() and row("mm.barLeft"):IsDisabled() and not row("mm.barCenter"):IsDisabled())
set("mm.style", "square")
set("mm.squareBorder", "header")
assert(row("mm.squareBorder"):Get() == "header" and setting("minimap.squareHeader") == "art" and calls.buttons == 1)
set("mm.squareBorder", "thick")
assert(row("mm.squareBorder"):Get() == "thick" and setting("minimap.squareHeader") == "headerless")
set("mm.icons", "vehicleExit,durability")
assert(row("mm.icons"):Get() == "vehicleExit,durability" and row("mm.drawerStyle"):Get() == "blizzard")
assert(#row("mm.drawerStyle"):Choices() == 2 and row("mm.bagAddons"):Choices()[3].value == "A")
set("mm.bagAddons", "B")
assert(row("mm.bagAddons"):Get() == "B" and not row("mm.nodeScanNote"):IsHidden())

assert(row("tt.cursorX"):IsDisabled())
set("tt.mouseover", "world,auras")
assert(row("tt.mouseover"):Get() == "world,auras" and not row("tt.cursorX"):IsDisabled())
set("tt.mouseover", "all")
assert(row("tt.mouseover"):Get() == "all" and ns.Tooltips.Mouseover("other"))
-- Out of Combat: its own tick, which All Tooltips and None never clear
do
    local spec = row("tt.mouseover").toggles
    local C = ns.Conditions
    set("tt.mouseover", C.Toggle(row("tt.mouseover"):Get(), "outOfCombat", spec))
    assert(row("tt.mouseover"):Get() == "all,outOfCombat" and setting("tooltips.mouseoverOutOfCombat") == true)
    assert(C.Ticked("all,outOfCombat", "all", spec) and C.Ticked("all,outOfCombat", "outOfCombat", spec))
    set("tt.mouseover", C.Toggle(row("tt.mouseover"):Get(), "world", spec))
    assert(row("tt.mouseover"):Get() == "world,outOfCombat", "a kind ticked: Out of Combat stays")
    set("tt.mouseover", C.Toggle(row("tt.mouseover"):Get(), "all", spec))
    assert(row("tt.mouseover"):Get() == "all,outOfCombat", "All Tooltips keeps it")
    set("tt.mouseover", C.Toggle(row("tt.mouseover"):Get(), "outOfCombat", spec))
    assert(row("tt.mouseover"):Get() == "all" and setting("tooltips.mouseoverOutOfCombat") == nil)
end
set("tt.showWorld", "combat")
assert(setting("tooltips.visibility.worldUnits") == "combat" and setting("tooltips.visibility.worldObjects") == "combat")
set("tt.ids", true)
assert(setting("tooltips.showItemID") and setting("tooltips.showSpellID"))
set("tt.healthBar", "inside")
set("tt.healthBar", "off")
assert(row("tt.healthBar"):Get() == "off" and setting("tooltips.healthBarPlace") == "inside")
-- Health Numbers: a tick under the line; alone it turns the bar on, Below
set("tt.healthBar", "numbers")
assert(row("tt.healthBar"):Get() == "below,numbers" and setting("tooltips.hideHealthBar") == false)
set("tt.healthBar", "inside,numbers")
assert(row("tt.healthBar"):Get() == "inside,numbers" and setting("tooltips.healthBarNumbers") == true)
set("tt.healthBar", "inside")
assert(row("tt.healthBar"):Get() == "inside" and setting("tooltips.healthBarNumbers") == false)
set("tt.healthBar", "off")
assert(row("tt.healthBar"):Get() == "off")
ui.gamepad = true
assert(row("tt.mouseover"):IsDisabled() and row("au.shape"):IsDisabled())
-- the quest helper's On() is off in the Gamepad UI: Skip Gossip and Open Flight Map at Once grey there too
assert(row("qol.skipGossip"):IsDisabled() and row("qol.taxiMap"):IsDisabled(), "quest helpers grey in the Gamepad UI")
ui.gamepad = false
assert(not row("qol.skipGossip"):IsDisabled() and not row("qol.taxiMap"):IsDisabled())

-- (Audit 12-18 D6) another addon turned Blizzard's meter off for its own: named, no button that undoes it
do
    local compat = ns.Compat
    ns.Compat = { Owner = function(part) if part == "meter" then return "EllesmereUI Damage Meters" end end }
    local text, button = S.modules.dm.banner()
    assert(text:find("EllesmereUI Damage Meters", 1, true) and button == nil)
    ns.Compat = compat
end
local _, _, enableMeter = S.modules.dm.banner()
assert(enableMeter and not getBool("damageMeterEnabled"))
enableMeter()
assert(getBool("damageMeterEnabled") and calls.meter == 1)
set("dm.chatTab", "group,login")
assert(row("dm.chatTab"):Get() == "group,login" and row("dm.matchChat"):IsDisabled() and calls["meter visibility"] == 1)
-- the Header font restyles the loot window and loot roll titles too, live
do
    local meter = calls.meter or 0
    ns.LootWindow, ns.LootRolls = { ApplyFont = record("loot window font") }, { StyleTitle = record("loot roll title") }
    set("dm.font.header.size", 15)
    assert(calls.meter == meter + 1 and calls["loot window font"] == 1 and calls["loot roll title"] == 1)
    ns.LootWindow, ns.LootRolls = nil, nil
    set("dm.font.header.size", 12)
    assert(calls.meter == meter + 2)
end
set("dm.threatMode", "window")
assert(calls["threat placement"] == 1 and row("dm.threatMode"):Get() == "window" and not setting("damagemeter.autoThreat"))
-- Beside the Meter: the separate window, glued; its width starts again as the meter's
S:SetPath("damagemeter.threatWindowWidth", 222)
set("dm.threatMode", "beside")
assert(row("dm.threatMode"):Get() == "beside" and not setting("damagemeter.threatWindow") and setting("damagemeter.threatBeside"), "Beside the Meter splits the meter: no separate window")
set("dm.threatMode", "window")
assert(row("dm.threatMode"):Get() == "window" and not setting("damagemeter.threatBeside"))
set("dm.threatMode", "combat")
assert(row("dm.threatMode"):Get() == "combat" and not setting("damagemeter.threatWindow") and not setting("damagemeter.threatBeside"))

set("qt.autoMinimize", "instances,taxi")
assert(row("qt.autoMinimize"):Get() == "instances,taxi" and setting("objectivetracker.autoMinimize.raid") == "minimize"
    and setting("objectivetracker.autoMinimize.combat") == "none")
set("au.totemShape", "square")
assert(row("au.totemShape"):Get() == "square" and setting("unitframes.totems.shape") == "square")
set("br.upkeepPick", "camping,durability")
assert(row("br.upkeepPick"):Get() == "durability,camping" and setting("auras.reminder.gathering") == false)
-- Consumables to Watch: food, flask and elixirs, each on its own
assert(row("br.consumables"):Get() == "none" and row("br.elixirs"):IsDisabled() and row("br.consumablesWhere"):IsDisabled())
set("br.consumables", "food")
assert(row("br.consumables"):Get() == "food" and setting("auras.reminder.consumables") == "instance")
assert(not row("br.consumablesWhere"):IsDisabled())
-- Elixirs and More: All in Your Bags on top replaces Elixirs to Watch
set("br.consumables", "food,elixirs")
set("br.elixirs", "bags")
assert(row("br.elixirs"):Get() == "bags" and setting("auras.reminder.elixirSource") == "bags")
set("br.elixirs", "none")
assert(setting("auras.reminder.elixirSource") == "ticked" and row("br.elixirs"):Get() == "none")
set("br.consumables", "food")
assert(setting("auras.reminder.food") == true and setting("auras.reminder.flask") == false and setting("auras.reminder.elixirOn") == false)
assert(row("br.elixirMode"):IsDisabled() and row("br.elixirs"):IsDisabled(), "no elixirs")
set("br.consumables", "none")
assert(setting("auras.reminder.consumables") == "off" and row("br.consumables"):Get() == "none")
set("br.consumables", "food,flask,elixirs")
assert(row("br.consumables"):Get() == "food,flask,elixirs" and setting("auras.reminder.consumables") == "instance")
assert(not row("br.elixirs"):IsDisabled() and not row("br.elixirMode"):IsDisabled())
local before = calls.reminders
set("br.elixirs", "bags")
assert(calls.reminders == before + 1, "a change refreshes the reminders")
local owned = row("au.hidePick"):Choices()
assert(#owned == 3 and owned[2].divider and owned[3].value == 103)
row("au.hidePick"):Set(103)
assert(hiddenAuras[103] == "" and #row("au.hidePick"):Choices() == 1)
assert(row("au.1.filterOn"):Label():find("Blessing", 1, true) and #row("au.1.filterOn"):Choices() == 4)
row("au.1.filterOn"):Set("target")
assert(shownAuras[102] == "target" and hiddenAuras[101] == "target")
-- more than 60 filtered auras: the ones late in the alphabet still get a row
for id = 1001, 1070 do hiddenAuras[id] = "" end
ns.HiddenAuras.Changed()
assert(row("au.73.filterOn") and not row("au.73.filterOn"):IsHidden(), "the 73rd filtered aura has a row")
for id = 1001, 1070 do hiddenAuras[id] = nil end
ns.HiddenAuras.Changed()

set("uf.main", true)
assert(row("uf.main"):Get() and setting("unitframes.units.focus.enabled") and setting("unitframes.units.pet.enabled"))
set("rb.timer", true)
assert(row("rb.timer"):Get() and calls.timers == 1)
assert(ns.Settings.pending["rb.timer"], "off at login: the bar is made by a reload")
set("rb.timer", false)
assert(not ns.Settings.pending["rb.timer"], "off works at once")
set("rb.timer", true)
assert(row("uf.font.target_names").pageHidden())
row("uf.font.target_names").beforeJump()
assert(not row("uf.font.target_names").pageHidden() and row("uf.font.player_names").pageHidden())
-- (Pip 12-19) the frames share what is open: a heading or section opened on one frame is open on the next
do
    local tNames, pNames = row("uf.font.target_names"), row("uf.font.player_names")
    assert(not tNames.isOpen() and not pNames.isOpen())
    tNames.toggle()
    assert(pNames.isOpen() and not row("uf.font.player_auras").isOpen(), "Names opened on Target: open on Player, nothing else")
    tNames.toggle()
    assert(not pNames.isOpen())
    assert(S.FoldKey(tNames.section) == S.FoldKey(pNames.section) and tNames.section ~= pNames.section,
        "their sections fold together")
    assert(S.FoldKey("np.fonts") == "np.fonts", "other pages keep their own")
end
ns.UnitFrames.FontDb("target", "names").size = 17
set("uf.fontCopyAll", true)
local copy = ui.dialogs[#ui.dialogs]
assert(copy.key == "FLAREUI_UF_FONT_COPYALL" and copy.data.frame == "target")
ns.Dialogs[copy.key].OnAccept(copy.data)
assert(ns.UnitFrames.FontDb("player", "names").size == 17 and ns.UnitFrames.FontDb("player", "auras").size == 12)
local shadow = row("uf.font.player_auras.shadow")
shadow:Set("strong")
assert(shadow:Get() == "strong" and ns.UnitFrames.FontDb("player", "auras").shadowY == -2 and S:AnyFontChanged())
S:ResetAllFonts()
assert(shadow:Get() == "none" and not S:AnyFontChanged(), "reset restores path and per-frame font defaults")

-- one Language list: Game Language first, then each language
assert(row("language.override"):Get() == "game" and not row("language.override"):IsDisabled())
set("language.override", "frFR")
assert(ns.db.global.useGameLanguage == false and ns.db.global.language == "frFR" and S.pending.language)
set("language.override", "game")
assert(ns.db.global.useGameLanguage == true and not S.pending.language, "returning to the game's language clears the reload")
set("qol.move", false)
assert(not setting("tweaks.moveAnyFrame") and setting("tweaks.moveLootToasts") ~= false, "(12-09) the movers have their own switches")
set("qol.move", true)
assert(setting("tweaks.moveAnyFrame"))
set("qol.moveObjectives", false)
assert(setting("tweaks.moveObjectives") == false and S.pending)
set("qol.moveObjectives", true)
set("qol.uiScale", "custom")
assert(row("qol.uiScale"):Get() == "custom" and calls.scale == 1)
set("fonts.combatSize", 130)
assert(cvars.WorldTextScale == "1.3" and row("fonts.combatSize"):Get() == 130)

set("rm.names", "always")
assert(row("rm.names"):Get() == "always" and setting("radialmenu.showNames"))
set("rm.spellRank", "both")
assert(setting("radialmenu.spellRank") == "both" and row("rm.spellRank"):Get() == "both")
set("rm.names", "off")
assert(row("rm.names"):Get() == "off" and not setting("radialmenu.showNames"))
ui.otherController = "ConsolePort"
assert(row("rm.pad"):IsDisabled())

-- Blizzard's Cooldown Manager switch: refused in a fight, kept from a character, or not kept by the game
do
    local errors, logged, access = {}, {}, nil
    E.UIErrorsFrame, E.ERR_NOT_IN_COMBAT = { AddMessage = function(_, text) errors[#errors + 1] = text end }, "Not in combat"
    E.C_CooldownViewer = { IsCooldownViewerAvailable = function() return access == nil, access end }
    local log, cm = ns.LogError, ns.CooldownManager
    ns.LogError = function(where, err) logged[#logged + 1] = where .. ": " .. err end
    ns.CooldownManager = { BlizzardOn = function() return getBool("cooldownViewerEnabled") end }
    cvars.cooldownViewerEnabled = "0"
    ui.combat = true
    set("cdm.blizzard", true)
    ui:flushTimers()
    assert(cvars.cooldownViewerEnabled == "0" and errors[1] == "Not in combat" and #logged == 0)
    ui.combat = false
    set("cdm.blizzard", true)
    ui:flushTimers()
    assert(row("cdm.blizzard"):Get() == true and #errors == 1 and #logged == 0)
    set("cdm.blizzard", false)
    access = "Available at level 10"
    set("cdm.blizzard", true)
    ui:flushTimers()
    assert(errors[2] == "Available at level 10" and #logged == 0)
    access = nil
    cvars.cooldownViewerEnabled = "0"
    E.SetCVar = function() end
    set("cdm.blizzard", true)
    ui:flushTimers()
    assert(#logged == 1 and logged[1] == "Cooldown Manager switch: stayed off")
    E.SetCVar, ns.LogError, ns.CooldownManager = setCVar, log, cm
end

-- the panel's new toggle dropdowns write the old switches, each on its own
do
    set("ab.keepPage", "stealth,shapeshift")
    assert(setting("actionbars.keepStealthPage") == true and setting("actionbars.noStancePaging") == false
        and setting("actionbars.keepFormPage") == true)
    -- FlareUI's own bars set bar 1's pages in its Edit Mode: the row hides while they're on
    assert(not row("ab.keepPage"):IsHidden())
    local own = ns.OwnBars
    ns.OwnBars = { Active = function() return true end }
    assert(row("ab.keepPage"):IsHidden())
    ns.OwnBars = own
    set("ab.fcmBars", "bar2,bar5")
    assert(setting("fcm.bars.bar2.enabled") == true and setting("fcm.bars.bar1.enabled") == false
        and row("ab.fcmBars"):Get() == "bar2,bar5")
    set("ab.fcmBars", "none")
    set("tt.guild", "rank")
    assert(setting("tooltips.showGuild") == true and setting("tooltips.showGuildRank") == true)
    set("tt.guild", "off")
    assert(setting("tooltips.showGuild") == false and row("tt.guild"):Get() == "off")
    -- Pull Warning: Flash and Pull Aggro Line (the old switch's saved key), each on its own
    set("dm.pullWarning", "flash,line")
    assert(setting("damagemeter.threatPullFlash") == true and setting("damagemeter.threatPullLine") == true)
    assert(S.rows["dm.pullLine"] == nil, "Pull Aggro Line is a Pull Warning choice now")
    set("dm.pullWarning", "line")
    assert(setting("damagemeter.threatPullFlash") == false and setting("damagemeter.threatPullLine") == true)
    set("dm.pullWarning", "none")
    assert(setting("damagemeter.threatPullLine") == false and row("dm.pullWarning"):Get() == "none")
    -- Pull Warning Sound: its own row, Off first, never greyed; Off is threatPullSound false
    assert(row("dm.pullSound"):Get() == "off" and not row("dm.pullSound"):IsDisabled())
    set("dm.pullSound", "bosswhisper")
    assert(setting("damagemeter.threatPullSound") == true and setting("damagemeter.threatPullSoundKit") == "bosswhisper")
    assert(row("dm.pullWarning"):Get() == "none", "the sound plays without Flash or the line")
    set("dm.pullSound", "off")
    assert(setting("damagemeter.threatPullSound") == false and setting("damagemeter.threatPullSoundKit") == "bosswhisper",
        "Off keeps the last sound picked")
    -- a sound saved by the old two rows reads as before
    S:SetPath("damagemeter.threatPullSound", true)
    S:SetPath("damagemeter.threatPullSoundKit", "readycheck")
    assert(row("dm.pullSound"):Get() == "readycheck")
    set("dm.pullSound", "off")
    assert(row("dm.pullSound"):ResetValue() == "off", "reset: Off, the default")
    set("dm.pullWarning", "flash,line")
    -- Boss Whisper: Classic's boss warning; the modern whisper kit (37666) plays nothing on Forever
    assert(ns.Settings.ALERT_SOUNDS.bosswhisper == "RAID_BOSS_EMOTE_WARNING")
    -- One alert sound list for Whisper Sound and Pull Warning Sound: Off first, each previewed
    assert(row("ch.sounds").choices == row("dm.pullSound").choices, "the same list")
    local whisperChoices = row("ch.sounds").choices()
    assert(whisperChoices[1] == "off", "Off first")
    for i = 2, #whisperChoices do assert(S.ALERT_SOUNDS[whisperChoices[i]], "previewed: " .. whisperChoices[i]) end
    -- (12-16, aiurjordan) LibSharedMedia's sounds under a line, saved as lsm:<name>, played from its file
    do
        local wasShared = ns.SharedSounds
        ns.SharedSounds = function() return { "Bell", "Gong" } end
        local list = row("ch.sounds").choices()
        assert(list[#whisperChoices + 1].divider and list[#list][1] == "lsm:Gong" and list[#list][2] == "Gong")
        local shown = row("dm.pullSound"):Choices()
        assert(shown[#shown].value == "lsm:Gong" and shown[#shown].text == "Gong" and shown[2].text ~= "lsm:whisper")
        ns.SharedSounds = wasShared
    end
    -- Chat Sounds: one pick per kind of message, the same list in each; the box names the kinds with a sound
    do
        local sounds, played, mutes = row("ch.sounds"), {}, 0
        ns.PlayAlertSound = function(pick) played[#played + 1] = pick end
        ns.Chat.ApplyWhisperMute = function() mutes = mutes + 1 end
        local before = sounds:ResetValue()
        assert(before == "whisper=whisper;guild=off;leader=off", before)
        sounds:Set(before)
        assert(sounds.boxText() == ns.L["Whispers"], sounds.boxText())
        played = {}
        sounds:Set(sounds.slotToggle("guild", "toast"))
        sounds:Set(sounds.slotToggle("leader", "raidwarning"))
        assert(setting("chat.guildSound") == "toast" and setting("chat.raidLeaderSound") == "raidwarning")
        assert(setting("chat.whisperSound") ~= "toast", "the whisper sound is left alone")
        assert(sounds.slotTicked("guild", "toast") and not sounds.slotTicked("guild", "off") and not sounds.slotTicked("leader", "toast"))
        assert(#played == 2 and played[1] == "toast" and played[2] == "raidwarning", "a pick plays, once")
        sounds:Set(sounds.slotToggle("guild", "toast"))
        assert(#played == 2, "the same pick again: nothing")
        assert(sounds.boxText() == "Whispers, Guild, Raid Leader", sounds.boxText())
        -- a shared sound's whole name is kept, whatever is in it
        sounds:Set(sounds.slotToggle("guild", "lsm:Bell 2 (loud)"))
        assert(setting("chat.guildSound") == "lsm:Bell 2 (loud)", tostring(setting("chat.guildSound")))
        sounds:Set("whisper=off;guild=off;leader=off")
        assert(sounds.boxText() == ns.L["Off"] and mutes >= 3)
        sounds:Set(before)
        assert(sounds:Get() == before)
        -- the speaker buttons of every sound list go the same way
        played = {}
        for _, key in ipairs({ "ch.sounds", "dm.pullSound", "br.sound" }) do row(key).soundPreview("whisper") end
        assert(#played == 3 and played[2] == "whisper", "one player for all three")
        ns.PlayAlertSound, ns.Chat.ApplyWhisperMute = nil, nil
    end
    set("dm.autoReset", "group")
    assert(setting("damagemeter.resetOnInstance") == false and setting("damagemeter.resetOnGroupLeave") == true)
    set("ch.names", "npc,level")
    assert(setting("chat.formatPlayer") == false and setting("chat.formatNPC") == true and setting("chat.showLevel") == true)
    -- the proc watcher follows the switch live (it listens only while Rumble on Procs is on)
    local procCost, procRefreshes = ns.ProcCost, 0
    ns.ProcCost = { Refresh = function() procRefreshes = procRefreshes + 1 end }
    set("qol.rumble", "procs")
    assert(setting("tweaks.rumbleAlerts") == false and setting("tweaks.rumbleProcs") == true)
    set("qol.rumble", "control,whispers")
    assert(setting("tweaks.rumbleProcs") == false and setting("tweaks.rumbleControl") == true and setting("tweaks.rumbleWhispers") == true)
    assert(procRefreshes == 2, "each rumble change refreshes the proc watcher")
    ns.ProcCost = procCost
    set("bl.lootWindow", "up")
    assert(setting("tweaks.lootWindow") == true and setting("tweaks.lootWindowGrowth") == "up")
    set("bl.lootWindow", "off")
end

-- the Info Panel's meta line and gold choice names
do
    local meta = S:RowMeta(row("qol.uiScale"))
    assert(meta and meta:find("Needs a reload", 1, true) and meta:find("All characters", 1, true), tostring(meta))
    local feed = S:RowMeta(row("bl.lootFeedShow"))
    assert(feed == nil or not feed:find("Needs a reload", 1, true))
    assert(S:Format("Pick one:\n* Fast: quick\n* Slow: calm"):find("|cffffd100Fast|r:", 1, true))
    assert(S:Format("* First: at the start"):find("^%* |cffffd100First|r:"))
    assert(S:RowMeta(row("ab.fcmSetup")) == nil, "buttons have no meta line")
    -- the XP bar's Bar Style says it needs a reload in its meta line, not in its tip
    local xp = S:RowMeta(row("ab.xpBar"))
    assert(xp and xp:find("Needs a reload", 1, true), tostring(xp))
    -- the Cooldowns rows name Blizzard's switch they need, not a tip
    for _, key in ipairs({ "cdm.skin", "cdm.keybinds", "cdm.press", "cdm.softOverlay", "cdm.effectCooldown" }) do
        assert(row(key).needs == "cdm.blizzard", key)
    end
end

-- the rows a page shows, in order, whose keys match pattern ("|" after a half row)
local function PageOrder(module, tab, pattern, sectionKey)
    local got = {}
    for _, section in ipairs(S.modules[module]:Sections(tab)) do
        for _, r in ipairs(section.rows) do
            if r.key:find(pattern) and (not sectionKey or section.key == sectionKey) then got[#got + 1] = r.key .. (r.half and "|" or "") end
        end
    end
    return table.concat(got, " ")
end
-- Action Bars: Stop Auto-Add Spells before Update Spell Ranks (12-08: in the Spells list)
assert(table.concat(row("ab.spells").choices, " ", 3) == "stopAutoAdd autoRanks rightClickSelfCast")
-- XP Bar, its own tab, one column: Look (Bar Style, XP Bar Colours, the bar), Content, Text

do
    local got = PageOrder("ab", "xp", "^ab%.xp")
    assert(got == "ab.xpBar ab.xpColors ab.xpTexture ab.xpBorder ab.xpBubbles ab.xpQuest ab.xpRestStyle ab.xpPet| ab.xpWatchRep| ab.xpText ab.xpTooltip", got)
    local keys = {}
    for _, section in ipairs(S.modules.ab:Sections("xp")) do keys[#keys + 1] = section.key end
    assert(table.concat(keys, " ") == "ab.xpLook ab.xpContent ab.xpInfo", table.concat(keys, " "))
end
-- Action Bars > Settings: Buttons, Behaviour, Hide Bars. Lists of switches are tick-list dropdowns,
-- the switches left in pairs
do
    local keys = {}
    for _, section in ipairs(S.modules.ab:Sections("settings")) do keys[#keys + 1] = section.key end
    assert(table.concat(keys, " ") == "ab.buttonAppearance ab.spellBehavior ab.hideBlizzardElements", table.concat(keys, " "))
    local got = PageOrder("ab", "settings", "^ab%.", "ab.buttonAppearance")
    assert(got == "ab.statusPick ab.buttonTextShow ab.buttonEffects ab.cooldownFlash ab.buttonScale ab.flareBorders| ab.buttonArt|", got)
    got = PageOrder("ab", "settings", "^ab%.", "ab.spellBehavior")
    assert(got == "ab.spells ab.keepPage ab.borderlessMenu| ab.collapsibleBags|", got)
    got = PageOrder("ab", "settings", "^ab%.", "ab.hideBlizzardElements")
    assert(got == "ab.hideMicroMenu| ab.hideBagBar| ab.hidePetBar| ab.hideStanceBar| ab.hideTotemBar| ab.hidePossessBar|", got)
    for _, key in ipairs({ "ab.procGlow", "ab.hideKeybinds", "ab.stopAutoAdd", "ab.rightClickSelfCast", "ab.castAnimations" }) do
        assert(S.rows[key] == nil, key .. " is in a list now")
    end
end
-- Minimap: FPS/Latency on Clock, then Middle-Click Menu
do
    local tab = S.modules.mm.tabs and S.modules.mm.tabs[1].key
    local got = PageOrder("mm", tab, "^mm%.[cm][li][oc][cr]")
    assert(got:find("mm.clockStats| mm.microMenu|", 1, true), got)
end
-- Minimap > Addon Buttons: FlareUI Minimap Button whole, the two mouseover switches paired below
do
    local got = PageOrder("mm", "buttons", "^mm%.[fbu][lau][agt]")
    assert(got:find("mm.flareButton mm.bagHover| mm.buttonsHover|", 1, true), got)
    -- Drawer Style | Drawer Opens on one line (12-18)
    got = PageOrder("mm", "buttons", "^mm%.[db][ra][ag][wS]")
    assert(got == "mm.drawerStyle| mm.bagSide|", got)
    assert(row("mm.bagSide"):Choices()[1].value == "auto" and #row("mm.bagSide"):Choices() == 4, "Automatic first")
end
-- Minimap > Info Bar: Position a whole row, Show Box | Only on Mouseover below; same saved switch
do
    local got = PageOrder("mm", "settings", "^mm%.bar[BH]")
    assert(got == "mm.barBelow mm.barBox| mm.barHover|", got)
    local saved = setting("minimap.infoBarBelow")
    set("mm.barBelow", "below")
    assert(setting("minimap.infoBarBelow") == true and row("mm.barBelow"):Get() == "below")
    set("mm.barBelow", "map")
    assert(setting("minimap.infoBarBelow") == false and row("mm.barBelow"):Get() == "map")
    set("mm.barBelow", saved and "below" or "map")
end
-- Quest Tracker > Quests: order | order, Show | Show, Collapse Completed | Keep Quest Focus, then the quest helpers and the two quest level switches
-- (the helpers from Quality of Life, same saved values): greyed in the Gamepad UI
do
    local got = PageOrder("qt", "behaviour", "^qt%.", "qt.quests")
    assert(got == "qt.sort qt.completeSound qt.autoTrack qt.completedLast| qt.focusedFirst| qt.untracked| qt.hideFinished| qt.collapseCompleted| qt.keepFocus| qt.autoAcceptQuests| qt.autoTurnInQuests| qt.questLevelWindow| qt.questLevelNpc| qt.dialogSpace| qt.dialogNumbers|", got)
    -- Quest Complete Sound: the chat's alert list (Off first); a pick and the speaker play it (default: core-profile-lifecycle)
    do
        local sound, played = row("qt.completeSound"), {}
        assert(sound.choices == row("ch.sounds").choices and sound.choices()[1] == "off", "the shared list, Off first")
        ns.PlayAlertSound = function(pick) played[#played + 1] = pick end
        set("qt.completeSound", "toast")
        sound.soundPreview("readycheck")
        assert(setting("objectivetracker.completeSound") == "toast" and played[1] == "toast" and played[2] == "readycheck")
        set("qt.completeSound", "off")
        ns.PlayAlertSound = nil
    end
    assert(S.rows["qol.autoAcceptQuests"] == nil and S.rows["qt.autoAcceptQuests"].path == "tweaks.autoAcceptQuests")
    ui.gamepad = true
    assert(row("qt.autoTurnInQuests"):IsDisabled())
    ui.gamepad = false
    set("qt.autoAcceptQuests", true)
    assert(setting("tweaks.autoAcceptQuests") and setting("tweaks.questsMoved"), "picked here: the login check keeps it")
    set("qt.autoAcceptQuests", false)
end
-- Meters > Tweaks: Combat Timer before Match Chat Size
do
    local tab = S.modules.dm.tabs and S.modules.dm.tabs[1].key
    local got = PageOrder("dm", tab, "^dm%.", "dm.tweaks")
    assert(got:find("dm.combatTimer| dm.matchChat|", 1, true), got)
end
-- Tooltips > Items: Simplified Item Stats (with Healing & Damage's choices) first, a whole row; Show IDs |
-- Show Item Level; Hold Shift for Details a whole row
do
    assert(S.rows["tt.healingDamage"] == nil)
    local got = PageOrder("tt", "tweaks", "^tt%.", "tt.items")
    assert(got == "tt.shortItemStats tt.ids| tt.itemLevel| tt.compareShift", got)
end
-- Simplified Item Stats: one dropdown over shortItemStats and healingDamage, saved values kept
do
    S:SetPath("tooltips.shortItemStats", true)
    S:SetPath("tooltips.healingDamage", "power")
    assert(row("tt.shortItemStats"):Get() == "power", "an old setup reads as before")
    set("tt.shortItemStats", "off")
    assert(setting("tooltips.shortItemStats") == false and setting("tooltips.healingDamage") == "power", "Off keeps the healing pick")
    set("tt.shortItemStats", "on")
    assert(setting("tooltips.shortItemStats") == true and setting("tooltips.healingDamage") == "off")
    set("tt.shortItemStats", "damage")
    assert(setting("tooltips.healingDamage") == "damage" and row("tt.shortItemStats"):Get() == "damage")
    assert(row("tt.shortItemStats"):ResetValue() == "off")
    set("tt.shortItemStats", "off")
end
-- Meters: the threat window's Edit Mode name is the one the Threat Window row's text uses
assert(S:Text("dm.threatMode", "desc"):find("FlareUI Threat Window", 1, true))
-- Buff Reminders > When and Where > Where: Group Size and Hide (out of Edit Mode) above the four kinds;
-- no Playstyle row
do
    assert(S.rows["br.playstyle"] == nil)
    local got = PageOrder("br", "when", "^br%.", "br.where")
    assert(got == "br.groupSize br.hideWhere br.classScope| br.weaponScope| br.petScope| br.consumablesWhere|", got)
    -- Group Size: the saved show switches (unset = shown)
    assert(row("br.groupSize"):Get() == "solo,party,raid" and row("br.groupSize"):ResetValue() == "solo,party,raid")
    set("br.groupSize", "party,raid")
    assert(setting("auras.reminder.showSolo") == false and setting("auras.reminder.showRaid") == true)
    assert(row("br.groupSize").choices[1] == "none")
    set("br.groupSize", "none")
    assert(row("br.groupSize"):Get() == "none" and setting("auras.reminder.showParty") == false)
    set("br.groupSize", "solo,party,raid")
    -- Hide: None first; the saved hide switches
    assert(row("br.hideWhere"):Get() == "none" and row("br.hideWhere").choices[1] == "none")
    set("br.hideWhere", "mounted")
    assert(setting("auras.reminder.hideMounted") == true and setting("auras.reminder.hideRested") == false)
    S:SetPath("auras.reminder.hideRested", true)
    assert(row("br.hideWhere"):Get() == "rested,mounted", "set in Edit Mode before: still read")
    set("br.hideWhere", "none")
    assert(not setting("auras.reminder.hideRested") and not setting("auras.reminder.hideMounted"))
end
-- Delete Junk When Full moved to Bags > Tweaks, Auto Type "delete"'s partner; same saved switch
do
    assert(S.rows["qol.deleteJunkFull"] == nil and S.rows["bl.deleteJunkFull"].path == "tweaks.deleteJunkWhenFull")
    local got = PageOrder("bl", "bags", "^bl%.", "bl.tools")
    assert(got == "bl.delete| bl.deleteJunkFull| bl.bagAutoSort| bl.bagAutoOpen|", got)
end
-- Quality of Life > Map & Mail: Open Flight Map at Once last
do
    local got = PageOrder("qol", "gameplay", "^qol%.", "qol.mapMail")
    assert(got:find("qol.taxiMap|$"), got)
    assert(got:find("qol.flightDestinations| qol.taxiMap|$"), "the two flight options share a row: " .. got)
    assert(got:find("^qol.worldMap qol.way| qol.mailBook|"), "World Map first, then two switches on one line: " .. got)
end
-- Quality of Life > Convenience: Alert Sounds before Double Click to Fish, Fishing Sounds after it
do
    local got = PageOrder("qol", "gameplay", "^qol%.", "qol.other")
    -- the movers, the NPC helpers, then accepting for you at the bottom
    assert(got:find("qol.keyDown| qol.alerts| qol.fishCast| qol.fishSound| qol.moveLootToasts| qol.moveObjectives| qol.skipGossip| qol.trainAll| qol.acceptRes| qol.acceptSummon|", 1, true), got)
end
-- Quality of Life > Hide Clutter: messages, group frames, screen announcements
do
    local got = PageOrder("qol", "interface", "%.", "qol.hideClutter")
    assert(got == "qol.hideErrors| qol.hideTips| ab.hideRaidManager| qol.hideFrameNumbers| qol.hideZoneText| qol.hideLootAlerts|", got)
end
-- Quality of Life > Gameplay: Convenience, Map & Mail, Combat
do
    local got = {}
    for _, section in ipairs(S.modules.qol:Sections("gameplay")) do got[#got + 1] = section.key end
    assert(table.concat(got, " ") == "qol.other qol.mapMail qol.combat", table.concat(got, " "))
    -- Bags & Looting > Bank & Vendor: the bank window, Vendor, Restock
    got = {}
    for _, section in ipairs(S.modules.bl:Sections("bank")) do got[#got + 1] = section.key end
    assert(table.concat(got, " ") == "bl.bankWindow qol.vendor qol.restocking", table.concat(got, " "))
    assert(PageOrder("bl", "bank", "%.", "qol.vendor"):find("qol.setBuyBack| qol.setSellGuard", 1, true), "the set switches share a line")
end
-- Quality of Life > Gameplay > Combat: the set for each talent group, Auto Wand, then Scrolling Combat Text, off at first, asking for a reload; its font
-- greys while it is off, and has no size (each box has its own, in Edit Mode)
do
    local got = PageOrder("qol", "gameplay", "%.", "qol.combat")
    assert(got == "qol.setPrimary| qol.setSecondary| qol.autoWand qol.autoWandKeep qol.scrollingText", got)
    local text = row("qol.scrollingText")
    assert(text.path == "tweaks.scrollingText" and text.reload and not text:Get())
    assert(row("qol.font.scrollingText.face"):IsDisabled() and S.rows["qol.font.scrollingText.size"] == nil)
    S:SetPath("tweaks.scrollingText", true)
    assert(not row("qol.font.scrollingText.face"):IsDisabled())
    S:SetPath("tweaks.scrollingText", false)
end
-- Unit Frames > Frames: Target of Target | Target of Focus on the bottom line
do
    local got = PageOrder("uf", "settings", "^uf%.%a+$")
    assert(got:find("uf.boss| uf.flagCarriers| uf.tot| uf.tof|", 1, true), got)
end

-- a section is sorted when first read, not after every row it gets
do
    local _, module = next(S.modules)
    local section = module and module.sections and module.sections[1]
    assert(section, "a section to look at")
    section.dirtyOrder = true
    local rows = S.SectionRows(section)
    assert(rows == section.rows and not section.dirtyOrder, "read: sorted once, the same table")
    assert(#rows == #section.added, "every row there")
end

-- a row's Reset and its "Default:" line follow the saved defaults, not a value written in the row
local profileDefaults = ns.defaults.profile
ns.defaults.profile = {
    tweaks = { lootWindow = true, lootWindowGrowth = "down", lootFeed = true, lootFeedIcons = "round",
        lootRolls = true, lootRollGrowth = "up" },
    minimap = { sundial = true, finderEye = true, vehicleExit = true, durability = true },
}
assert(row("bl.lootWindow").resetValue() == "down", row("bl.lootWindow").resetValue())
assert(row("bl.lootFeed").resetValue() == "round", row("bl.lootFeed").resetValue())
assert(row("bl.lootRolls").resetValue() == "up", row("bl.lootRolls").resetValue())
assert(row("mm.icons").resetValue() == "sundial,finderEye,vehicleExit,durability", row("mm.icons").resetValue())
ns.defaults.profile.tweaks.lootWindow, ns.defaults.profile.tweaks.lootFeed = false, false
ns.defaults.profile.minimap = { sundial = true }
assert(row("bl.lootWindow").resetValue() == "off" and row("bl.lootFeed").resetValue() == "off")
assert(row("mm.icons").resetValue() == "sundial", row("mm.icons").resetValue())
ns.defaults.profile = profileDefaults

-- no note to the writer or translator reaches players
assert(type(ns.Copy) == "table", "the panel copy is loaded")
local function CheckText(value, where)
    if type(value) == "string" then
        for _, mark in ipairs({ "T: keep", "New T:", "[check]", "→", "Gating" }) do
            assert(not value:find(mark, 1, true), where .. " holds a writer's note: " .. value)
        end
    elseif type(value) == "table" then
        for k, v in pairs(value) do CheckText(v, where .. "." .. tostring(k)) end
    end
end
CheckText(ns.Copy, "Copy")

print("PASS: settings pages preserve saved values, dependencies and live callbacks")
