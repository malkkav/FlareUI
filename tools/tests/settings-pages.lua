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
assert(row("ch.editBoxBorder"):Get() == "thick")
set("ch.editBoxStyle", "flareui")
assert(row("ch.editBoxBorder"):IsHidden())
set("ch.headerButtons", "channels,volume")
assert(row("ch.headerButtons"):Get() == "channels,volume" and setting("chat.socialHide") and not setting("chat.channelHide"))
set("ch.icons", "raceIcons,classIcons")
assert(row("ch.icons"):Get() == "raceIcons,classIcons" and setting("chat.linkIcons") == false and setting("chat.allyIcon") == false)
set("ch.icons", "allyIcon")
assert(setting("chat.allyIcon") == true and setting("chat.raceIcons") == false)
set("ch.channelNames", "short")
assert(row("ch.channelNames"):Get() == "short" and setting("chat.shortChannels"))
ui.otherChat = "Prat"
assert(S.modules.ch.banner():find("Prat", 1, true) and calls.chat == 5)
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
set("ab.xpQuest", "zone")
assert(row("ab.xpQuest"):Get() == "zone" and setting("actionbars.xpbar.questXP"))
set("qt.sort", "progress")
assert(not row("qt.zoneHeaders"):IsDisabled(), "(11-26) never greyed: its text says it needs a zone sort")
set("qt.sort", "zone")
assert(not row("qt.zoneHeaders"):IsDisabled())
-- (Malkkav 12-08) Button Text, Button Effects and Spells tick the old switches, saved as they were (keybinds and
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
for _, key in ipairs({ "procGlow", "activeHighlight", "castAnimations" }) do S:SetPath("actionbars." .. key, true) end
S:SetPath("actionbars.equippedBorder", false)
assert(row("ab.buttonEffects"):Get() == "procGlow,activeHighlight,castAnimations", row("ab.buttonEffects"):Get())
set("ab.buttonEffects", "flashReady")
assert(setting("actionbars.flashReady") == true and setting("actionbars.procGlow") == false and setting("actionbars.castAnimations") == false)
set("ab.buttonEffects", "procGlow,equippedBorder")
assert(setting("actionbars.procGlow") == true and setting("actionbars.equippedBorder") == true and setting("actionbars.flashReady") == false)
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
-- (11-23: the flight list took Coordinates on the World Map's place)
assert(S.rows["qol.mapCoords"] == nil)
set("qol.flightDestinations", true)
assert(setting("tweaks.flightDestinations") == true and row("qol.flightDestinations"):Get())
-- (Malkkav 11-29, 7.1.8) the gryphons left Quality of Life: Blizzard's Edit Mode option hides them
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
-- (12-04) Out of Combat: its own tick, which All Tooltips and None never clear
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
-- (12-04) Health Numbers: a tick under the line; alone it turns the bar on, Below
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
ui.gamepad = false

local _, _, enableMeter = S.modules.dm.banner()
assert(enableMeter and not getBool("damageMeterEnabled"))
enableMeter()
assert(getBool("damageMeterEnabled") and calls.meter == 1)
set("dm.chatTab", "group,login")
assert(row("dm.chatTab"):Get() == "group,login" and row("dm.matchChat"):IsDisabled() and calls["meter visibility"] == 1)
set("dm.threatMode", "window")
assert(calls["threat placement"] == 1 and row("dm.threatMode"):Get() == "window" and not setting("damagemeter.autoThreat"))
-- (11-28) Beside the Meter: the separate window, glued; its width starts again as the meter's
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
-- (11-25) Consumables to Watch: food, flask and elixirs, each on its own
assert(row("br.consumables"):Get() == "none" and row("br.elixirs"):IsDisabled() and row("br.consumablesWhere"):IsDisabled())
set("br.consumables", "food")
assert(row("br.consumables"):Get() == "food" and setting("auras.reminder.consumables") == "instance")
assert(not row("br.consumablesWhere"):IsDisabled())
-- (11-26) Elixirs and More: All in Your Bags on top replaces Elixirs to Watch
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

set("uf.main", true)
assert(row("uf.main"):Get() and setting("unitframes.units.focus.enabled") and setting("unitframes.units.pet.enabled"))
set("rb.timer", true)
assert(row("rb.timer"):Get() and calls.timers == 1)
assert(row("uf.font.target_names").pageHidden())
row("uf.font.target_names").beforeJump()
assert(not row("uf.font.target_names").pageHidden() and row("uf.font.player_names").pageHidden())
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

-- (11-26) one Language list: Game Language first, then each language
assert(row("language.override"):Get() == "game" and not row("language.override"):IsDisabled())
set("language.override", "frFR")
assert(ns.db.global.useGameLanguage == false and ns.db.global.language == "frFR" and S.pending.language)
set("language.override", "game")
assert(ns.db.global.useGameLanguage == true and not S.pending.language, "returning to the game's language clears the reload")
set("qol.move", true)
assert(setting("tweaks.moveAnyFrame") and setting("tweaks.moveLootToasts"))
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

-- (11-24) Blizzard's Cooldown Manager switch: refused in a fight, kept from a character, or not kept by the game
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

-- (11-26) the panel's new toggle dropdowns write the old switches, each on its own
do
    set("ab.keepPage", "stealth,shapeshift")
    assert(setting("actionbars.keepStealthPage") == true and setting("actionbars.noStancePaging") == false
        and setting("actionbars.keepFormPage") == true)
    -- (12-07) FlareUI's own bars set bar 1's pages in its Edit Mode: the row hides while they're on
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
    set("dm.pullWarning", "sound")
    assert(setting("damagemeter.threatPullFlash") == false and setting("damagemeter.threatPullSound") == true)
    -- (12-06) Pull Warning Sound: Raid Warning as before, greyed until Sound is ticked
    assert((row("dm.pullSound"):Get() or "raidwarning") == "raidwarning" and not row("dm.pullSound"):IsDisabled())
    set("dm.pullSound", "bosswhisper")
    assert(setting("damagemeter.threatPullSoundKit") == "bosswhisper")
    -- (gerudoku 12-07) Boss Whisper: Classic's boss warning; the modern whisper kit (37666) plays nothing on Forever
    assert(ns.Settings.ALERT_SOUNDS.bosswhisper == "RAID_BOSS_EMOTE_WARNING")
    set("dm.pullWarning", "flash")
    assert(row("dm.pullSound"):IsDisabled(), "no Sound ticked: greyed")
    set("dm.pullSound", "raidwarning")
    -- (Prisma 12-06) Whisper Sound: three more between Whisper and Raid Warning, each with a sound
    for _, v in ipairs({ "ping", "toast", "invite" }) do
        assert(ns.Chat == nil or ns.Chat.WHISPER_SOUNDS == nil or ns.Chat.WHISPER_SOUNDS[v], v)
        assert(S.ALERT_SOUNDS[v], "previewed: " .. v)
    end
    set("dm.autoReset", "group")
    assert(setting("damagemeter.resetOnInstance") == false and setting("damagemeter.resetOnGroupLeave") == true)
    set("ch.names", "npc,level")
    assert(setting("chat.formatPlayer") == false and setting("chat.formatNPC") == true and setting("chat.showLevel") == true)
    set("qol.rumble", "procs")
    assert(setting("tweaks.rumbleAlerts") == false and setting("tweaks.rumbleProcs") == true)
    set("qol.rumble", "control,whispers")
    assert(setting("tweaks.rumbleProcs") == false and setting("tweaks.rumbleControl") == true and setting("tweaks.rumbleWhispers") == true)
    set("bl.lootWindow", "up")
    assert(setting("tweaks.lootWindow") == true and setting("tweaks.lootWindowGrowth") == "up")
    set("bl.lootWindow", "off")
end

-- (11-26, I2/I3) the Info Panel's meta line and gold choice names
do
    local meta = S:RowMeta(row("qol.uiScale"))
    assert(meta and meta:find("Needs a reload", 1, true) and meta:find("All characters", 1, true), tostring(meta))
    local feed = S:RowMeta(row("bl.lootFeedShow"))
    assert(feed == nil or not feed:find("Needs a reload", 1, true))
    assert(S:Format("Pick one:\n* Fast: quick\n* Slow: calm"):find("|cffffd100Fast|r:", 1, true))
    assert(S:Format("* First: at the start"):find("^%* |cffffd100First|r:"))
    assert(S:RowMeta(row("ab.fcmSetup")) == nil, "buttons have no meta line")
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
-- (Malkkav 11-27) Action Bars: Stop Auto-Add Spells before Update Spell Ranks (12-08: in the Spells list)
assert(table.concat(row("ab.spells").choices, " ", 3) == "stopAutoAdd autoRanks rightClickSelfCast")
-- (Malkkav 12-07) XP Bar, its own tab, one column: Look (Bar Style, XP Bar Colours, the bar), Content, Text

do
    local got = PageOrder("ab", "xp", "^ab%.xp")
    assert(got == "ab.xpBar ab.xpColors ab.xpTexture ab.xpBorder ab.xpBubbles ab.xpQuest ab.xpPet ab.xpText ab.xpTooltip", got)
    local keys = {}
    for _, section in ipairs(S.modules.ab:Sections("xp")) do keys[#keys + 1] = section.key end
    assert(table.concat(keys, " ") == "ab.xpLook ab.xpContent ab.xpInfo", table.concat(keys, " "))
end
-- (Malkkav 12-08) Action Bars > Settings: Buttons, Behaviour, Hide Bars. Lists of switches are tick-list dropdowns,
-- the switches left in pairs
do
    local keys = {}
    for _, section in ipairs(S.modules.ab:Sections("settings")) do keys[#keys + 1] = section.key end
    assert(table.concat(keys, " ") == "ab.buttonAppearance ab.spellBehavior ab.hideBlizzardElements", table.concat(keys, " "))
    local got = PageOrder("ab", "settings", "^ab%.", "ab.buttonAppearance")
    assert(got == "ab.statusPick ab.buttonTextShow ab.buttonEffects ab.buttonScale ab.flareBorders| ab.buttonArt|", got)
    got = PageOrder("ab", "settings", "^ab%.", "ab.spellBehavior")
    assert(got == "ab.spells ab.keepPage ab.borderlessMenu| ab.collapsibleBags|", got)
    got = PageOrder("ab", "settings", "^ab%.", "ab.hideBlizzardElements")
    assert(got == "ab.hideMicroMenu| ab.hideBagBar| ab.hidePetBar| ab.hideStanceBar| ab.hideTotemBar| ab.hidePossessBar|", got)
    for _, key in ipairs({ "ab.procGlow", "ab.hideKeybinds", "ab.stopAutoAdd", "ab.rightClickSelfCast", "ab.castAnimations" }) do
        assert(S.rows[key] == nil, key .. " is in a list now")
    end
end
-- (Malkkav 11-27) Minimap: FPS/Latency on Clock, then Middle-Click Menu
do
    local tab = S.modules.mm.tabs and S.modules.mm.tabs[1].key
    local got = PageOrder("mm", tab, "^mm%.[cm][li][oc][cr]")
    assert(got:find("mm.clockStats| mm.microMenu|", 1, true), got)
end
-- (Malkkav 11-27) Minimap > Addon Buttons: FlareUI Minimap Button whole, the two mouseover switches paired below
do
    local got = PageOrder("mm", "buttons", "^mm%.[fbu][lau][agt]")
    assert(got:find("mm.flareButton mm.bagHover| mm.buttonsHover|", 1, true), got)
end
-- (Malkkav 11-27) Minimap > Info Bar: Position a whole row, Show Box | Only on Mouseover below; same saved switch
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
-- (Malkkav 11-27) Quest Tracker > Quests: order | order, Show | Show, Collapse Completed | Keep Quest Focus
do
    local got = PageOrder("qt", "behaviour", "^qt%.", "qt.quests")
    assert(got == "qt.sort qt.completedLast| qt.focusedFirst| qt.untracked| qt.hideFinished| qt.collapseCompleted| qt.keepFocus|", got)
end
-- (Malkkav 11-27) Meters > Tweaks: Combat Timer before Match Chat Size
do
    local tab = S.modules.dm.tabs and S.modules.dm.tabs[1].key
    local got = PageOrder("dm", tab, "^dm%.", "dm.tweaks")
    assert(got:find("dm.combatTimer| dm.matchChat|", 1, true), got)
end
-- (Malkkav 11-27) Tooltips > Tweaks: Healing and Damage a whole row, after the switches
do
    local got = PageOrder("tt", "tweaks", "^tt%.")
    assert(got:find("tt.healingDamage$") and not got:find("tt.healingDamage|", 1, true), got)
end
-- (Malkkav 11-27) Delete Junk When Full moved to Bags > Tweaks, Auto Type "delete"'s partner; same saved switch
do
    assert(S.rows["qol.deleteJunkFull"] == nil and S.rows["bl.deleteJunkFull"].path == "tweaks.deleteJunkWhenFull")
    local got = PageOrder("bl", "bags", "^bl%.", "bl.tools")
    assert(got == "bl.delete| bl.deleteJunkFull| bl.bagAutoSort| bl.bagAutoOpen|", got)
end
-- (Malkkav 11-27) Quality of Life > Map & Mail: Open Flight Map at Once last
do
    local got = PageOrder("qol", "gameplay", "^qol%.", "qol.mapMail")
    assert(got:find("qol.taxiMap|$"), got)
end
-- (Malkkav 11-27) Quality of Life > Convenience: Alert Sounds before Double Click to Fish, Fishing Sounds after it
do
    local got = PageOrder("qol", "gameplay", "^qol%.", "qol.other")
    assert(got:find("qol.keyDown| qol.alerts| qol.fishCast| qol.fishSound| qol.acceptRes| qol.acceptSummon|", 1, true), got)
end
-- (Malkkav 11-27) Quality of Life > Hide Clutter: messages, group frames, screen announcements
do
    local got = PageOrder("qol", "interface", "%.", "qol.hideClutter")
    assert(got == "qol.hideErrors| qol.hideTips| ab.hideRaidManager| qol.hideFrameNumbers| qol.hideZoneText| qol.hideLootAlerts|", got)
end
-- (Malkkav 11-27) Unit Frames > Frames: Target of Target | Target of Focus on the bottom line
do
    local got = PageOrder("uf", "settings", "^uf%.%a+$")
    assert(got:find("uf.boss| uf.flagCarriers| uf.tot| uf.tof|", 1, true), got)
end

-- (11-29 perf audit) a section is sorted when first read, not after every row it gets
do
    local _, module = next(S.modules)
    local section = module and module.sections and module.sections[1]
    assert(section, "a section to look at")
    section.dirtyOrder = true
    local rows = S.SectionRows(section)
    assert(rows == section.rows and not section.dirtyOrder, "read: sorted once, the same table")
    assert(#rows == #section.added, "every row there")
end

print("PASS: settings pages preserve saved values, dependencies and live callbacks")
