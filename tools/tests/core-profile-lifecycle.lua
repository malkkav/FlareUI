-- Exercise the same saved-variable and event sequence as FlareUI.toc.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local guid = "Player-1"
local messages, dialogs, errors = {}, {}, {}
function env.print(text) messages[#messages + 1] = text end
env.DEFAULT_CHAT_FRAME = { AddMessage = function(_, text) env.print(text) end }
env.C_AddOns = { GetAddOnMetadata = function() return "7.0.4" end }
env.SlashCmdList = {}
env.GetLocale = function() return "enUS" end
env.GetBuildInfo = function() return "1.16", "12345" end
env.GetCurrentRegion = function() return 1 end
env.GetCurrentRegionName = function() return "US" end
env.GetRealmName = function() return "Forever" end
env.UnitFactionGroup = function() return "Alliance" end
env.UnitNameUnmodified = function() return "Alba" end
env.UnitClass = function() return "Mage", "MAGE" end
env.UnitRace = function() return "Human", "Human" end
env.strlenutf8 = string.len
env.UnitLevel = function() return 34 end
env.UnitGUID = function() return guid end
env.canaccessvalue = function(value) return value ~= "hidden-guid" end
env.securecallfunction = function(callback, ...) return callback(...) end
env.date = function() return "2026-01-01 12:00" end
env.geterrorhandler = function() return function(err) errors[#errors + 1] = err end end

local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    LoadedLocale = function() return "frFR" end,
    GameFonts = { OnLoad = function() error("font load failed") end },
    ShowDialog = function(key, message, data) dialogs[#dialogs + 1] = { key = key, message = message, data = data } end,
}
local function load(path)
    ui:load(path, ns)
end

load("LoadCheck.lua")
load("Libs/LibStub/LibStub.lua")
load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua")
load("Libs/AceDB-3.0/AceDB-3.0.lua")
env.LibStub:NewLibrary("FlareEditMode", 1).IsInEditMode = function() return false end
local layoutRenamed
env.LibStub("FlareEditMode").RegisterCallback = function(_, event, callback)
    if event == "rename" then layoutRenamed = callback end
end

load("Core.lua")
load("Shared.lua")   -- (right after Core.lua, as in the TOC: LoadCheck looks for it)
local oldLayout = { point = "CENTER", x = 10, y = -4 }
local old = {
    global = { characters = { ["Player-1"] = { profileName = "Imported" } }, uiSync = { value = 12 }, junk = true },
    profileKeys = { ["Alba - Forever"] = "Default" },
    profiles = {
        Default = {},
        Imported = {
            chat = { enabled = true, opacity = "wrong type", autoHideEnabled = true, showOnCombat = true,
                fadeOutSpeed = 0.2, autoHideDelay = 12 },
            unitframes = { enabled = true, units = { player = { width = 150 } }, fontPower = { size = 15, unknown = 3 }, layouts = { Home = { player = oldLayout } } },
            minimap = { buttonBag = false },
            fcm = { enabled = false, bars = { bar1 = { enabled = true } } },
            notAnOption = true,
        },
        Another = { chat = { autoHideEnabled = true, fadeOutSpeed = 0.8, autoHideDelay = 28 } },
        Broken = 1,
    },
}
env.FlareUI_DB = old
env.FlareUI2_DB = { global = { useGameLanguage = false, textScale = 1.5, whatsNewSeen = "6.0" } }
load("Import.lua")
local ImportOldSettings = ns.ImportOldSettings
load("ProfileLayout.lua")

ui:emit("ADDON_LOADED", "OtherAddon")
assert(ns.db == nil, "The database waits for FlareUI's load event")
ui:emit("ADDON_LOADED", "FlareUI")
assert(ns.ImportOldSettings == nil and ns.NewPlayerDefaults == nil and ns.OLD_DEFAULTS_V2 == nil, "the one-time import code is let go once it has run")
local saved = ns.db.sv
local imported = saved.profiles.Imported
assert(saved.imported == "1.x" and saved.profiles.Broken == nil)
assert(saved.global.junk == nil and saved.global.uiSync.value == 12 and saved.global.uiSync ~= old.global.uiSync)
assert(imported.chat.visibility == "combat" and imported.chat.fadeSpeed == "fast" and imported.chat.autoHideDelay == 10)
assert(imported.chat.opacity == nil and imported.unitframes.fontPower.size == 15 and imported.unitframes.fontPower.unknown == nil)
assert(imported.notAnOption == nil and imported.fcm.bars == nil)
assert(imported.unitframes.styleProfiles.usual.units.player.width == 150)
assert(imported.unitframes.layouts.Home.player ~= oldLayout and imported.unitframes.layouts.Home.player.x == 10)
assert(imported.minimap.drawerStyle == "disabled" and imported.minimap.buttonBag == nil)
assert(old.profiles.Imported.minimap.buttonBag == false, "Import should leave the old database intact")
assert(imported.objectivetracker.frameStyle == "flareui")
assert(saved.profiles.Another.chat.visibility == "interactions")
assert(saved.profiles.Another.chat.fadeSpeed == "slow" and saved.profiles.Another.chat.autoHideDelay == 30)
assert(ns.db.global.language == "frFR" and ns.TEXT_SCALE == 1.5)
-- the loot window as it was: grows down, the first item on top
assert(ns.db.profile.tweaks.lootWindowGrowth == "down" and ns.db.profile.tweaks.lootWindowOrder == "top")
assert(#errors == 1 and errors[1]:find("font load failed", 1, true))
assert(ns.CastGlowDefault() == false and ns.CastGlowOn(true) and not ns.CastGlowOn(false))

local initialized = {}
local function record(name) return function() initialized[name] = ns.db:GetCurrentProfile() end end
ns.modules.Chat = { Init = record("chat") }
ns.modules.Bags = { ShouldLoad = function() return false end, Init = record("bags") }
ns.modules.Minimap = { ShouldLoad = function() error("check failed") end, Init = record("minimap") }
ns.modules.Nameplates = { Init = record("nameplates") }
ns.modules.Optional = { Init = function() error("start failed") end }
local panelRefreshes = 0
ns.SettingsPanel = { IsShown = function() return true end, Refresh = function() panelRefreshes = panelRefreshes + 1 end }
-- The load check must see this library set before its deferred login callback.
for _, name in ipairs({ "AceEvent-3.0", "AceTimer-3.0", "AceHook-3.0", "LibSharedMedia-3.0" }) do
    env.LibStub:NewLibrary(name, 1)
end
ui:emit("PLAYER_LOGIN")
ui:flushTimers()
assert(initialized.chat == "Imported" and initialized.bags == nil and initialized.minimap == nil and initialized.nameplates == nil)
assert(ns.CharDB().profileName == "Imported" and ns.CharDB().offerLayout)
assert(panelRefreshes == 1 and #dialogs == 0, "Restoring a character's profile refreshes the panel without prompting")
assert(#ns.db.global.errors == 2 and #messages == 2 and env.SlashCmdList.FLAREUI == nil)

local results = { ns.SafeCall("sample", function() return nil, 17 end) }
assert(results[1] and results[2] == nil and results[3] == 17)
for i = 1, ns.ERRORS_KEPT + 4 do ns.SafeCall("case", function() error("line one\nline two " .. i, 0) end) end
assert(#ns.db.global.errors == ns.ERRORS_KEPT and ns.db.global.errors[1]:find("line one line two 5", 1, true))
local logTitle, logText
ns.Perf = { ShowText = function(title, text) logTitle, logText = title, text end }
ns.ErrorsCommand()
assert(logTitle == "FlareUI caught errors" and logText:find("7.0.4 | build 12345 | enUS | MAGE 34", 1, true))
ns.ErrorsCommand("clear")
assert(ns.db.global.errors == nil)
-- what the game refused in FlareUI's name is in the log too
env.debugstack = function() return "[C]: in function 'UseAction'\n" .. string.rep("long ", 400) end
ui:emit("ADDON_ACTION_FORBIDDEN", "OtherAddon", "UseAction()")
assert(ns.db.global.errors == nil, "another addon's is its own")
ui:emit("ADDON_ACTION_FORBIDDEN", "FlareUI", "UseAction()")
local blocked = ns.db.global.errors
assert(#blocked == 1 and blocked[1]:find("action forbidden | UseAction(), no fight, keyboard and mouse | [C]: in function", 1, true))
assert(#blocked[1] < 1100 and blocked[1]:find("...", 1, true), "a long stack is cut")
ui:emit("ADDON_ACTION_FORBIDDEN", "FlareUI", "UseAction()")
ui:emit("ADDON_ACTION_FORBIDDEN", "FlareUI", "UseAction()")
assert(#blocked == 1 and blocked[1]:find(" | 3 times", 1, true) and not blocked[1]:find("2 times", 1, true), "once, with a count")
ui.combat = true
ui:emit("ADDON_ACTION_BLOCKED", "FlareUI", "Frame:Hide()")
ui.combat = false
assert(#blocked == 2 and blocked[2]:find("action blocked | Frame:Hide(), in a fight", 1, true))
ui:emit("ADDON_ACTION_BLOCKED", "FlareUI", "hidden-guid")
assert(#blocked == 3 and blocked[3]:find("action blocked | ?, no fight", 1, true), "a value it can't read")
-- menu divider and title lines are left out while the Combat restriction is on: Blizzard's navigation
-- mark on them is refused in a fight and prints "Interface action failed"; the entries are unaffected
do
    local api, enum, active = env.C_RestrictedActions, env.Enum, false
    env.Enum = setmetatable({ AddOnRestrictionType = { Combat = 0 } }, { __index = enum })
    env.C_RestrictedActions = { IsAddOnRestrictionActive = function(kind) assert(kind == 0) return active end }
    local made = {}
    local root = { CreateDivider = function() made[#made + 1] = "divider" return "d" end,
                   CreateTitle = function(_, text) made[#made + 1] = text return "t" end }
    assert(ns.MenuDivider(root) == "d" and ns.MenuTitle(root, "Contacts") == "t" and #made == 2, "out of a fight: as before")
    active = true
    assert(ns.MenuDivider(root) == nil and ns.MenuTitle(root, "Contacts") == nil and #made == 2, "in a fight: no lines")
    env.C_RestrictedActions, env.Enum = api, enum
end
-- blamed on another addon, with FlareUI's code on the stack: logged, the blame noted; without it: not ours
do
    local stack = env.debugstack
    env.debugstack = function() return "[Interface/AddOns/FlareUI/Modules/Chat.lua]:1764: in function 'OpenContextMenu'" end
    ui:emit("ADDON_ACTION_BLOCKED", "OtherAddon", "Frame:SetPropagateKeyboardInput()")
    assert(#blocked == 4 and blocked[4]:find("SetPropagateKeyboardInput() (blamed on OtherAddon)", 1, true), blocked[4])
    env.debugstack = function() return "[Interface/AddOns/OtherAddon/Main.lua]:3: in main chunk" end
    ui:emit("ADDON_ACTION_BLOCKED", "OtherAddon", "Other:Thing()")
    assert(#blocked == 4, "another addon's block, FlareUI nowhere on the stack: not logged")
    -- a refused item use from the bags is logged whoever is blamed
    ui:emit("ADDON_ACTION_BLOCKED", "OtherAddon", "C_Container.UseContainerItem()")
    assert(#blocked == 5 and blocked[5]:find("UseContainerItem() (blamed on OtherAddon)", 1, true), blocked[5])
    env.debugstack = stack
end
ns.ErrorsCommand("clear")
-- and what in the bag and item-use code isn't Blizzard's own any more
do
    local button = { bagID = 0 }
    local secure = env.issecurevariable
    env.ContainerFrameSettingsManager = { bagSetupDirty = false }
    env.C_Container = env.C_Container or { UseContainerItem = function() end }
    env.ContainerFrameCombinedBags = { EnumerateValidItems = function() return ipairs({ button }) end }
    env._G = env._G or env
    env.issecurevariable = function(t, key)
        if key == "bagSetupDirty" or t == button then return false, "FlareUI" end
        return true
    end
    local text = ns.BlockedLog.Insecure()
    assert(text:find("bagSetupDirty by FlareUI", 1, true), text)
    env.issecurevariable = function() return true end
    assert(ns.BlockedLog.Insecure() == "")
    -- an unsized bag window is never walked (that would write its size from FlareUI)
    local walked = false
    env.ContainerFrame1 = { EnumerateValidItems = function() walked = true return ipairs({}) end }
    ns.BlockedLog.Insecure()
    assert(not walked, "an unsized window is left alone")
    env.ContainerFrame1.size = 16
    ns.BlockedLog.Insecure()
    assert(walked, "a sized one is read")
    env.issecurevariable, env.ContainerFrameSettingsManager, env.ContainerFrameCombinedBags = secure, nil, nil
    env.ContainerFrame1 = nil
end
-- the bank's type, the bags' own flags and the bag menu too
do
    local secure = env.issecurevariable
    local flags, portrait, panel = { [1] = 2 }, {}, {}
    env.ContainerFrameSettingsManager = { filterFlags = flags }
    env.ContainerFrameCombinedBags = { PortraitButton = portrait }
    env.BankFrame = { BankPanel = panel }
    env.issecurevariable = function(t, key)
        if t == flags or t == portrait and key == "menu" or t == panel and key == "bankType" then return false, "FlareUI" end
        return true
    end
    local text = ns.BlockedLog.Insecure()
    for _, name in ipairs({ "bankType", "filterFlags", "ContainerFrameCombinedBags menu" }) do
        assert(text:find(name .. " by FlareUI", 1, true), text)
    end
    env.issecurevariable, env.ContainerFrameSettingsManager, env.ContainerFrameCombinedBags, env.BankFrame = secure, nil, nil, nil
end
-- an error that comes again raises its own line's count, and pushes nothing out
do
    ns.db.global.errors = nil
    for _ = 1, 30 do ns.LogError("Painter", "same thing") end
    ns.LogError("Painter", "other thing")
    local list = ns.db.global.errors
    assert(#list == 2 and list[1]:find("same thing | 30 times", 1, true) and list[2]:find("other thing", 1, true))
    ns.ErrorsCommand("clear")
    ns.LogError("Painter", "same thing")
    assert(#ns.db.global.errors == 1, "written again after a clear")
    ns.db.global.errors = nil
end
-- you as the group's Master Looter: party index 0, or your own raid index
do
    local method, partyID, raidID, grouped, raid = 2, 0, nil, true, false
    local party, inGroup, inRaid, isUnit = env.C_PartyInfo, env.IsInGroup, env.IsInRaid, env.UnitIsUnit
    local enum = env.Enum
    env.Enum = { LootMethod = { Masterlooter = 2 } }
    env.C_PartyInfo = { GetLootMethod = function() return method, partyID, raidID end }
    env.IsInGroup, env.IsInRaid = function() return grouped end, function() return raid end
    env.UnitIsUnit = function(unit) return unit == "raid7" end
    assert(ns.IsMasterLooter())
    partyID = 2
    assert(not ns.IsMasterLooter(), "somebody else")
    partyID, raidID, raid = nil, 7, true
    assert(ns.IsMasterLooter())
    raidID = 8
    assert(not ns.IsMasterLooter())
    method, raidID = 3, 7
    assert(not ns.IsMasterLooter(), "Group Loot")
    method, grouped = 2, false
    assert(not ns.IsMasterLooter())
    env.C_PartyInfo, env.IsInGroup, env.IsInRaid, env.UnitIsUnit, env.Enum = party, inGroup, inRaid, isUnit, enum
end
env.debugstack = nil
ui:emit("ADDON_ACTION_FORBIDDEN", "FlareUI", "UseAction()")
assert(#ns.db.global.errors == 1, "written again after a clear")
ns.db.global.errors = nil
ns.ErrorsCommand()
assert(messages[#messages]:find("No errors caught", 1, true))

local stores = ns.db.profile.unitframes.layouts
assert(ns.HomeLayout() == "Home")
local elsewhere = ns.LayoutHome(stores, "Elsewhere")
assert(elsewhere.player.x == 10 and rawget(elsewhere, "player") == nil)
ns.SetLayoutValue(stores, "Home", "player", 1.5)
ns.SetLayoutValue(stores, "Elsewhere", "focus", 1.2)
assert(ns.LayoutValue(stores, "Elsewhere", "player", 1) == 1, "Scale is local to each layout")
elsewhere.target = { x = 40 }
env.LibStub("FlareEditMode").onAnyMove("Elsewhere")
assert(ns.HomeLayout() == "Elsewhere" and ns.db.profile.homeLayoutPrev == "Home")
assert(ns.LayoutHome(stores, "Elsewhere").player.x == 10, "A moved frame should keep other frames' old spots")
-- a third layout keeps every spot the home or an earlier home has, the newest first
local blank = ns.LayoutHome(stores, "Blank")
assert(blank.target.x == 40 and blank.player.x == 10 and blank.nothing == nil and blank.values == nil and next(blank) == nil)
blank.focus = { x = 70 }
elsewhere.focus = { x = 80 }
local move = env.LibStub("FlareEditMode").onAnyMove
move("Blank")
assert(ns.LayoutHome(stores, "Fourth").focus.x == 70 and ns.LayoutHome(stores, "Fourth").target.x == 40
    and ns.LayoutHome(stores, "Fourth").player.x == 10)
assert(ns.LayoutHome(stores, "Blank").target.x == 40 and ns.LayoutHome(stores, "Blank").player.x == 10, "the home itself")
assert(table.concat(ns.db.profile.homeLayoutPast, ",") == "Elsewhere,Home" and ns.db.profile.homeLayoutPrev == "Elsewhere")
move("Elsewhere")
assert(table.concat(ns.db.profile.homeLayoutPast, ",") == "Blank,Home", "each home once")
assert(ns.LayoutHome(stores, "Fourth").focus.x == 80)
elsewhere.focus, stores.Blank, stores.Fourth = nil, nil, nil
-- saved before the list: the one earlier home it kept
ns.db.profile.homeLayoutPast, ns.db.profile.homeLayoutPrev = nil, "Home"
assert(ns.LayoutHome(stores, "Fifth").player.x == 10 and ns.LayoutHome(stores, "Fifth").target.x == 40)
stores.Fifth = nil
ns.UFRing = { ApplyPlateScale = function(settings, value) settings.plateScale = value end }
local plate = { plateScale = 0.9 }
ns.SetLayoutPlateScale(stores, "Elsewhere", "target", plate, 1.4)
assert(plate.plateScaleBase == 0.9 and plate.plateScale == 1.4)
assert(ns.ApplyLayoutPlateScale(stores, "Home", "target", plate) and plate.plateScale == 0.9)
assert(not ns.ApplyLayoutPlateScale(stores, "Home", "target", plate))
-- (12-17, vyf) Width and Height per layout, as Blizzard keeps sizes: the base is what the frame had before,
-- a layout with no size of its own goes back to it, and an unset size goes back to unset (the default)
do
    local unit = { width = 200 }
    ns.SetLayoutSize(stores, "Elsewhere", "player:width", unit, "width", 260)
    ns.SetLayoutSize(stores, "Elsewhere", "player:height", unit, "height", 50)
    assert(unit.width == 260 and unit.height == 50 and unit.sizeBase.width == 200 and unit.sizeBase.height == "default")
    local fields = { "width", "height", "castHeight" }
    assert(ns.ApplyLayoutSizes(stores, "Home", "player:", unit, fields) and unit.width == 200 and unit.height == nil,
        "another layout keeps the old size")
    assert(not ns.ApplyLayoutSizes(stores, "Home", "player:", unit, fields), "nothing changed: no relayout")
    ns.SetLayoutSize(stores, "Home", "player:width", unit, "width", 180)
    assert(unit.sizeBase.width == 200, "the base is kept once")
    assert(ns.ApplyLayoutSizes(stores, "Elsewhere", "player:", unit, fields) and unit.width == 260 and unit.height == 50)
    assert(ns.ApplyLayoutSizes(stores, "Home", "player:", unit, fields) and unit.width == 180 and unit.height == nil)
    -- never resized: nothing to apply, nothing changes
    local untouched = { width = 120 }
    assert(not ns.ApplyLayoutSizes(stores, "Elsewhere", "target:", untouched, fields) and untouched.width == 120)
    -- no layout store (a settings preview): the value only
    local loose = {}
    ns.SetLayoutSize(nil, nil, "x", loose, "width", 90)
    assert(loose.width == 90 and loose.sizeBase == nil)
end

env.Enum = { EditModeLayoutType = { Account = 0, Character = 1 } }
env.CreateFrame("Frame", "EditModeManagerFrame", env.UIParent)
env.EditModeManagerFrame.layoutInfo = { activeLayout = 1, layouts = {
    { layoutName = "Modern", layoutType = 0 },
    { layoutName = "Elsewhere", layoutType = 1 },
    { layoutName = "Elsewhere", layoutType = 0 },
} }
ui.combat = true
ui:emit("EDIT_MODE_LAYOUTS_UPDATED")
ui:flushTimers()
assert(ns.CharDB().offerLayout and #dialogs == 0)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
ui:flushTimers()
local offer = dialogs[#dialogs]
assert(offer.key == "FLAREUI_PROFILE_LAYOUT" and offer.data.index == 3 and not ns.CharDB().offerLayout)
assert(ns.Dialogs[offer.key].macro(offer.data) == "/run C_EditMode.SetActiveLayout(3)\n/reload")
-- yes in a fight can't switch: the question comes back when it ends, for both layout questions
for key, data in pairs({ FLAREUI_PROFILE_LAYOUT = offer.data, FLAREUI_ADD_LAYOUT = { source = { name = "Shared" } } }) do
    local before = #dialogs
    ui.combat = true
    ns.Dialogs[key].OnAccept(data)
    assert(#dialogs == before)
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(#dialogs == before + 1 and dialogs[#dialogs].key == key and dialogs[#dialogs].data == data)
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(#dialogs == before + 1, "asked once")
    -- asked in a fight, answered after it: the question opens again at once
    ns.Dialogs[key].OnAccept(data)
    assert(#dialogs == before + 2 and dialogs[#dialogs].key == key)
end
ns.db.profile.homeLayout = "FlareUI Classic"
ns.CharDB().offerLayout = true
local copied = false
ns.EditModeLayout = { Has = function() return true end, Copy = function() copied = true end }
ui:emit("EDIT_MODE_LAYOUTS_UPDATED")
ui:flushTimers()
assert(dialogs[#dialogs].key == "FLAREUI_PROFILE_LAYOUT_MISSING_FLAREUI")
ns.Dialogs.FLAREUI_PROFILE_LAYOUT_MISSING_FLAREUI.OnAccept()
assert(copied)
ns.db.profile.homeLayout = "Missing"
ns.CharDB().offerLayout = true
ui:emit("EDIT_MODE_LAYOUTS_UPDATED")
ui:flushTimers()
assert(dialogs[#dialogs].key == "FLAREUI_PROFILE_LAYOUT_MISSING")
-- a home layout made for the other input mode is never switched to: Blizzard's menu greys it
do
    env.Enum.InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 }
    local layouts = env.EditModeManagerFrame.layoutInfo.layouts
    layouts[4] = { layoutName = "PadHome", layoutType = 0, interfaceStyle = 1 }
    ns.db.profile.homeLayout = "PadHome"
    ns.CharDB().offerLayout = true
    ui:emit("EDIT_MODE_LAYOUTS_UPDATED")
    ui:flushTimers()
    assert(dialogs[#dialogs].key == "FLAREUI_PROFILE_LAYOUT_MISSING", "keyboard UI: a gamepad layout is not offered")
    -- in the Gamepad UI it is, and a keyboard (no style) layout is not
    local pad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    ns.CharDB().offerLayout = true
    ui:emit("EDIT_MODE_LAYOUTS_UPDATED")
    ui:flushTimers()
    assert(dialogs[#dialogs].key == "FLAREUI_PROFILE_LAYOUT" and dialogs[#dialogs].data.index == 4)
    assert(not ns.LayoutForThisMode(layouts[3]) and ns.LayoutForThisMode(layouts[4]))
    ns.IsGamepadUI, layouts[4], env.Enum.InputDeviceInterfaceType = pad, nil, nil
end

ns.db:SetProfile("Another")
assert(ns.CharDB().profileName == "Another" and ns.CharDB().offerLayout)
assert(dialogs[#dialogs].key == "FLAREUI_RELOAD_PROFILE" and dialogs[#dialogs].message == "Another", "a switch names the new profile")
-- (12-23) one reload for the profile and its Edit Mode layout
do
    local last = function() return dialogs[#dialogs] end
    local D = ns.Dialogs.FLAREUI_RELOAD_PROFILE
    assert(D.button3 == nil and D.macro(last().data) == "/reload", "no layout of its own: the plain reload")
    ns.db.profile.homeLayout = "100% Mine"
    local layouts = env.EditModeManagerFrame.layoutInfo.layouts
    layouts[4] = { layoutName = "100% Mine", layoutType = 1 }
    ns.AskProfileReload()
    assert(D.text:format("Another"):find("100% Mine", 1, true), "the question names the layout")
    assert(D.macro(last().data) == "/run C_EditMode.SetActiveLayout(4)\n/reload" and D.button3 and D.reloads)
    local adopted
    local tweaks = ns.Tweaks
    ns.Tweaks = { AdoptSyncedLayout = function(layout) adopted = layout end }
    D.OnMacro(last().data)
    assert(adopted == layouts[4], "the layout per mode memory follows")
    ns.Tweaks = tweaks
    -- Keep My Layout: the plain question, and nothing offered after the reload
    ns.CharDB().offerLayout = true
    D.OnAlt(last().data)
    assert(last().key == "FLAREUI_RELOAD_PROFILE" and last().data == nil and D.button3 == nil and not ns.CharDB().offerLayout)
    ns.keepLayout = true
    ns.AskProfileReload()
    assert(last().data == nil, "a duplicate keeps the layout on screen")
    ns.keepLayout = nil
    assert(ns.ProfileLayoutState().kind == "switch")

    -- the layout's code: what is on screen, else the home layout, else the code a shared profile brought
    env.C_EditMode = {
        ConvertLayoutInfoToString = function(layout) return "code " .. layout.layoutName end,
        ConvertStringToLayoutInfo = function(code) if code:find("^code ") then return { systems = { {} } } end end,
    }
    env.Enum.EditModeLayoutType.Preset = 9
    layouts[1].layoutType = 9
    local name, code = ns.ProfileLayoutCode()
    assert(name == "100% Mine" and code == "code 100% Mine", "on a preset: the home layout")
    env.EditModeManagerFrame.layoutInfo.activeLayout = 2
    assert(ns.ProfileLayoutCode() == "Elsewhere", "on a layout of their own: that one")
    env.EditModeManagerFrame.layoutInfo.activeLayout = 1
    ns.db.profile.homeLayout = "Modern"
    assert(ns.ProfileLayoutCode() == nil and ns.ProfileLayoutState().kind == "match", "a preset has no code")
    ns.db.profile.homeLayout, ns.db.profile.layoutCode = "Shared", { name = "Shared", code = "code Shared" }
    name, code = ns.ProfileLayoutCode()
    assert(name == "Shared" and code == "code Shared", "shared again before it was added")
    -- missing here, with its code: the code and the steps; without a code this game reads: where to get it
    assert(ns.ProfileLayoutState().kind == "missing" and ns.ProfileLayoutState().code == "code Shared")
    ns.OfferLayout()
    assert(last().key == "FLAREUI_PROFILE_LAYOUT_CODE" and ns.Dialogs[last().key].editText(last().data) == "code Shared")
    ns.db.profile.layoutCode.code = "junk"
    ns.OfferLayout()
    assert(last().key == "FLAREUI_PROFILE_LAYOUT_MISSING")
    assert(ns.ReadLayoutCode("code " .. ("x"):rep(3000)) == nil, "longer than Blizzard's Import box takes")
    -- a taken name gets a number, unless it is the very same layout
    env.strlenutf8 = string.len
    assert(ns.LayoutImportName("Shared", "code Shared") == "Shared")
    assert(ns.LayoutImportName("Elsewhere", "code Elsewhere") == "Elsewhere")
    assert(ns.LayoutImportName("Elsewhere", "code other") == "Elsewhere (2)")
    layouts[5] = { layoutName = ("n"):rep(30), layoutType = 1 }
    assert(ns.LayoutImportName(("n"):rep(30), "code other") == ("n"):rep(25) .. " (2)", "within Edit Mode's 30 letters")
    ns.db.profile.homeLayout, ns.db.profile.layoutCode = nil, nil
    layouts[4], layouts[5], env.C_EditMode = nil, nil, nil
    assert(ns.ProfileLayoutState().kind == "none")
end
-- (12-23) a layout of its own per profile, added inside the reload click
do
    local last = function() return dialogs[#dialogs] end
    local manager, LEM = env.EditModeManagerFrame, env.LibStub("FlareEditMode")
    function LEM:SetPaused(paused) self.paused = paused or nil end
    local before = manager.layoutInfo
    local function Systems(n) local t = {} for i = 1, n do t[i] = { system = i } end return t end
    local function Preset() return { { layoutName = "Modern", layoutType = 9, layoutIndex = 0, systems = Systems(10) } } end
    local game   -- what the game holds: no presets, activeLayout counts them
    local saved, added, switched, pausedDuring = nil, nil, nil, nil
    local function Reset(active, ...)
        game = { activeLayout = active, layouts = { ... } }
        local all = Preset()
        for _, layout in ipairs(game.layouts) do all[#all + 1] = layout end
        manager.layoutInfo = { activeLayout = active, layouts = all }
        saved, added, switched = nil, nil, nil
    end
    env.Enum.EditModeLayoutType = { Account = 0, Character = 1, Preset = 9 }
    env.Constants = env.Constants or {}
    env.Constants.EditModeConsts = { EditModeMaxLayoutsPerType = 5 }
    env.EditModePresetLayoutManager = { GetCopyOfPresetLayouts = Preset }
    env.strlenutf8 = string.len
    manager.accountSettings = {}
    manager:Hide()
    local codes = { good = 10, short = 3 }
    local D
    -- each call is a new session (one write a session): the file is loaded again
    local function Session()
        env.C_EditMode = {
            GetLayouts = function() return env.CopyTable(game) end,
            SaveLayouts = function(info) saved, pausedDuring = info, LEM.paused end,
            OnLayoutAdded = function(...) added = { ... } end,
            SetActiveLayout = function(index) switched = index end,
            IsValidLayoutName = function(name) return not name:find("!") end,
            ConvertLayoutInfoToString = function(layout) return "code " .. layout.layoutName end,
            ConvertStringToLayoutInfo = function(code) return codes[code] and { systems = Systems(codes[code]) } end,
        }
        ui:load("ProfileLayout.lua", ns)
        D = ns.Dialogs.FLAREUI_RELOAD_PROFILE
    end
    local function Layout(name, kind, mark2) return { layoutName = name, layoutType = kind, systems = Systems(10), mark = mark2 } end

    -- planned: named after the profile, the frames' spots copied, nothing written yet
    Reset(2, Layout("Mine", 0, "mine"), Layout("Char", 1))
    Session()
    local p = { homeLayout = "Mine", layoutCode = { name = "Mine", code = "good" },
        tweaks = { scrollingTextLayouts = { damage = { Mine = { point = "TOP", x = 6 } } } },
        unitframes = { layouts = { Mine = { player = { x = 3 }, values = { scale = 2 } } } } }
    assert(ns.PlanOwnLayout(p, "Healer") == nil and saved == nil)
    assert(p.homeLayout == "FlareUI - Healer" and p.layoutPlan.from == "Mine" and p.layoutCode == nil)
    local spots = p.unitframes.layouts
    assert(p.tweaks.scrollingTextLayouts.damage["FlareUI - Healer"].x == 6)
    assert(spots["FlareUI - Healer"].player.x == 3 and spots["FlareUI - Healer"].values.scale == 2
        and spots["FlareUI - Healer"] ~= spots.Mine and spots["FlareUI - Healer"].player ~= spots.Mine.player)

    -- one question; the reload click writes
    local profile = ns.db.profile
    profile.homeLayout, profile.layoutPlan = p.homeLayout, p.layoutPlan
    assert(ns.ProfileLayoutState().kind == "add")
    ns.AskProfileReload()
    assert(D.macro(last().data) == "/reload" and D.button3 and D.text:find("FlareUI - Healer", 1, true) and saved == nil)
    D.OnMacro(last().data)
    assert(#saved.layouts == 4 and saved.layouts[1].layoutType == 9, "the presets first, as the game does")
    assert(saved.layouts[2].layoutName == "Mine" and saved.layouts[4].layoutName == "Char", "the player's own stay as they were")
    local new = saved.layouts[3]
    assert(new.layoutName == "FlareUI - Healer" and new.layoutType == 0 and new.mark == "mine" and new.layoutIndex == nil)
    assert(added[1] == 3 and added[2] == true and added[3] == false and saved.activeLayout == 2)
    assert(pausedDuring, "FlareUI's own frames stay put while the game applies the layouts")
    -- once per session
    saved = nil
    assert(not ns.AddLayout({ name = "Again" }) and saved == nil and ns.CantAddLayout() == true)
    ui:flushTimers()
    assert(not LEM.paused, "no reload came: the frames follow again")

    -- never in a fight, in the Gamepad UI, or with Edit Mode open; asked for by itself only once
    Session()
    assert(profile.layoutTried == "FlareUI - Healer")
    local count = #dialogs
    ns.OfferLayout(true)
    assert(#dialogs == count, "tried before: not offered at each login")
    ns.OfferLayout()
    assert(last().key == "FLAREUI_ADD_LAYOUT", "the button still offers it")
    ui.combat = true
    assert(not ns.AddLayout({ name = "New" }))
    ui.combat = false
    manager:Show()
    assert(not ns.AddLayout({ name = "New" }))
    manager:Hide()
    local pad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    assert(ns.PlanOwnLayout({}, "Pad") == true and not ns.AddLayout({ name = "New" }))
    ns.IsGamepadUI = pad
    assert(saved == nil)

    -- on a character's layout: the new one goes before it, and the active one is counted along
    Reset(3, Layout("Mine", 0), Layout("Char", 1, "char"))
    assert(ns.AddLayout({ name = "New" }) and saved.activeLayout == 4 and added[1] == 3 and saved.layouts[3].mark == "char")
    -- already there: only the switch
    Session()
    Reset(1, Layout("Mine", 0), Layout("New", 0))
    assert(ns.AddLayout({ name = "New" }) and saved == nil and switched == 3)

    -- a shared layout: from its code; one that isn't whole is never written
    Session()
    Reset(1)
    profile.homeLayout, profile.layoutPlan, profile.layoutCode = "Shared", nil, { name = "Shared", code = "short" }
    assert(ns.ProfileLayoutState().kind == "missing" and not ns.AddLayout({ name = "Shared", code = "short" }) and saved == nil)
    ns.TakeSharedLayout("Friend", "Shared", "short")
    assert(last().key == "FLAREUI_PROFILE_LAYOUT_CODE", "its code to paste instead")
    ns.TakeSharedLayout("Friend", "Shared", "good")
    assert(last().key == "FLAREUI_ADD_LAYOUT")
    profile.layoutCode.code = "good"
    assert(ns.ProfileLayoutState().source.code == "good")
    ns.Dialogs.FLAREUI_ADD_LAYOUT.OnMacro(last().data)
    assert(saved.layouts[2].layoutName == "Shared" and added[1] == 2 and added[3] == true)

    -- the game refuses it: said so, nothing switched
    Session()
    Reset(1)
    env.C_EditMode.SaveLayouts = function() error("refused") end
    assert(not ns.AddLayout({ name = "New" }) and added == nil)

    -- no room: the profile shares the layout on screen, and the question says so
    Session()
    Reset(2, Layout("a", 0), Layout("b", 0), Layout("c", 0), Layout("d", 0), Layout("e", 0))
    local full = {}
    assert(ns.PlanOwnLayout(full, "More") == "full" and full.homeLayout == nil)
    ns.keepLayout, ns.layoutsFull = true, true
    ns.AskProfileReload()
    assert(D.text:find("no room", 1, true) and last().data == nil)
    ns.keepLayout, ns.layoutsFull = nil, nil

    -- planned from a Blizzard preset on a client in another language: a copy of that preset, not of the one on screen
    do
        local presets, name = env.EditModePresetLayoutManager.GetCopyOfPresetLayouts, LEM.PresetName
        env.EditModePresetLayoutManager.GetCopyOfPresetLayouts = function()
            local list = Preset()
            list[1].layoutName, list[1].mark = "Moderno", "preset"
            return list
        end
        LEM.PresetName = function(layout) return layout.layoutName == "Moderno" and "Modern" or nil end
        Reset(2, Layout("Mine", 0, "mine"))
        Session()
        assert(ns.AddLayout({ name = "Of Its Own", from = "Modern" }) and saved.layouts[3].mark == "preset")
        env.EditModePresetLayoutManager.GetCopyOfPresetLayouts, LEM.PresetName = presets, name
        ui:flushTimers()
        Session()
    end
    -- the tour's last click adds FlareUI's own layout; a profile with a home layout keeps it
    do
        local was = ns.EditModeLayout
        ns.EditModeLayout = { code = " good ", Has = function() return true end }
        profile.homeLayout, profile.layoutCode = nil, nil
        local spots = profile.unitframes.layouts
        profile.unitframes.layouts = {}
        Reset(1)
        Session()
        assert(ns.CanAddFlareLayout() and ns.AddFlareLayout() and saved.layouts[2].layoutName == "FlareUI")
        assert(profile.homeLayout == "FlareUI" and added[1] == 2 and added[2] == true)
        assert(not ns.CanAddFlareLayout(), "once a session")
        ui:flushTimers()
        profile.homeLayout = "Mine"
        Reset(2, Layout("Mine", 0), Layout("FlareUI", 0))
        Session()
        assert(ns.AddFlareLayout() and saved.layouts[4].layoutName == "FlareUI (2)" and profile.homeLayout == "Mine", "another layout by that name stays")
        ui:flushTimers()
        -- Edit Mode open: asked again after the reload
        profile.homeLayout = nil
        profile.unitframes.layouts = {}
        Reset(1)
        Session()
        manager:Show()
        assert(not ns.AddFlareLayout() and saved == nil and ns.CharDB().offerLayout and profile.layoutCode.name == "FlareUI")
        manager:Hide()
        assert(ns.ProfileLayoutState().kind == "add")
        ns.CharDB().offerLayout, profile.homeLayout, profile.layoutCode = nil, nil, nil
        profile.unitframes.layouts, ns.EditModeLayout = spots, was
        Session()
    end
    -- names: 30 letters at most, letters the game takes, a taken one numbered
    Reset(1, Layout("FlareUI - Main", 0))
    local long, odd, twice = {}, {}, {}
    ns.PlanOwnLayout(long, ("n"):rep(32)); ns.PlanOwnLayout(odd, "Wow!"); ns.PlanOwnLayout(twice, "Main")
    assert(#long.homeLayout == 30 and odd.homeLayout == "FlareUI - Wow" and twice.homeLayout == "FlareUI - Main (2)")

    -- Keep My Layout: a layout never made is forgotten
    profile.layoutCode = nil
    profile.homeLayout, profile.layoutPlan = "FlareUI - Kept", { name = "FlareUI - Kept", from = "Modern", back = "Mine" }
    ns.AskProfileReload()
    D.OnAlt(last().data)
    assert(profile.homeLayout == "Mine" and profile.layoutPlan == nil and last().data == nil)
    -- its own layout deleted in Edit Mode: made again from the one on screen
    profile.homeLayout = "FlareUI - Gone"
    assert(ns.ProfileLayoutState().kind == "add")

    profile.homeLayout, profile.layoutTried, profile.homeLayoutPast, profile.homeLayoutPrev = nil, nil, nil, nil
    manager.layoutInfo, manager.accountSettings, env.C_EditMode = before, nil, nil
end
-- a layout renamed in Edit Mode: its spots, Scales and sizes, and the profile's home, take the new name
do
    local current = ns.db.profile
    local saved = ns.db.sv.profiles
    local layouts = { { layoutName = "Raid 2", layoutType = 0 }, { layoutName = "Mine", layoutType = 1 } }
    env.C_EditMode = { GetLayouts = function() return { activeLayout = 1, layouts = layouts } end }
    local function Fill(p)
        p.homeLayout, p.homeLayoutPast, p.homeLayoutPrev = "Raid", { "Old", "Raid" }, "Raid"
        p.layoutCode = { name = "Raid", code = "good" }
        p.renameTest = { layouts = { Raid = { player = { x = 7 }, values = { player = 1.3 } } },
            scrollingTextLayouts = { damage = { Raid = { point = "TOP", x = 9 } } } }
    end
    saved.Alt = {}
    Fill(current); Fill(saved.Alt)
    layoutRenamed("Raid", "Raid 2", 1)
    for _, p in ipairs({ current, saved.Alt }) do
        local t = p.renameTest
        assert(t.layouts["Raid 2"].player.x == 7 and t.layouts["Raid 2"].values.player == 1.3)
        assert(t.layouts["Raid 2"] ~= t.layouts.Raid and t.layouts.Raid.player.x == 7, "a copy: no table shared")
        assert(t.scrollingTextLayouts.damage["Raid 2"].x == 9, "Scrolling Text keeps its spots per box")
        assert(p.homeLayout == "Raid 2" and p.layoutCode.name == "Raid 2" and p.homeLayoutPrev == "Raid 2"
            and p.homeLayoutPast[2] == "Raid 2" and p.homeLayoutPast[1] == "Old")
    end
    -- a character's own layout: only the profile in use
    layouts[1].layoutType = 1
    Fill(current); Fill(saved.Alt)
    layoutRenamed("Raid", "Raid 2", 1)
    assert(current.homeLayout == "Raid 2" and saved.Alt.homeLayout == "Raid" and not saved.Alt.renameTest.layouts["Raid 2"])
    -- the new name is another layout's too: that one's spots stay
    layouts[2].layoutName = "Raid 2"
    Fill(current)
    current.renameTest.layouts["Raid 2"] = { player = { x = 1 } }
    layoutRenamed("Raid", "Raid 2", 1)
    assert(current.renameTest.layouts["Raid 2"].player.x == 1 and current.homeLayout == "Raid")
    -- another layout still has the old name: the home stays with it
    layouts[2].layoutName = "Raid"
    Fill(current)
    layoutRenamed("Raid", "Raid 2", 1)
    assert(current.renameTest.layouts["Raid 2"].player.x == 7 and current.homeLayout == "Raid")
    current.homeLayout, current.homeLayoutPast, current.homeLayoutPrev, current.layoutCode, current.renameTest = nil, nil, nil, nil, nil
    saved.Alt, env.C_EditMode = nil, nil
end
-- Duplicate: the copy into the new profile right after the switch asks nothing more while the switch's question stands
do
    local asked = #dialogs
    ns.DialogPending = function(key) return key == "FLAREUI_RELOAD_PROFILE" end
    ns.db:CopyProfile("Imported")
    assert(#dialogs == asked, "one reload question for a duplicate")
    ns.DialogPending = function() return false end
    ns.db:CopyProfile("Imported")
    assert(dialogs[#dialogs].key == "FLAREUI_RELOAD", "a copy on its own still asks")
    ns.DialogPending = nil
end
ns.CharDB().forcedCVars = { autoLootDefault = "0" }
ns.db.global.hiddenBubbles = true
ns.db.global.unrelated = true
ns.db.global.nameplateZoomBackup, ns.db.global.uiScaleBack, ns.db.global.padStickKeysRestore = { a = 1 }, { use = "1" }, "1"
ns.reloading = true
-- Reset Profile resets only the profile in use; Reset FlareUI says it reaches every character
ns.db.profile.resetMarker = true
ns.db.sv.profiles.OtherProfile = { otherMarker = true }
assert(ns.Dialogs.FLAREUI_RESET_PROFILE.reloads and ns.Dialogs.FLAREUI_RESET_PROFILE.text:find("%s", 1, true))
-- safety copies: what the reset replaces is kept, only the changes from the defaults
local clock = 100
env.time = function() clock = clock + 1 return clock end
local resetName = ns.db:GetCurrentProfile()
ns.Dialogs.FLAREUI_RESET_PROFILE.OnAccept()
do
    local copies = ns.ProfileCopies()
    assert(#copies == 1 and copies[1].name == resetName and copies[1].profile.resetMarker and copies[1].when == 101)
    assert(copies[1].reason == "Reset Profile")
    ns.KeepProfileCopies("Delete", { "NoSuchProfile" })
    assert(#ns.ProfileCopies() == 1, "nothing to lose: no copy")
    -- a copy is its own table, and the oldest go first
    for i = 1, 6 do
        ns.db.sv.profiles.OtherProfile.run = { i }
        ns.KeepProfileCopies("Import", { "OtherProfile" })
    end
    ns.db.sv.profiles.OtherProfile.run[1] = 99
    copies = ns.ProfileCopies()
    assert(#copies == 5 and copies[1].profile.run[1] == 6 and copies[5].profile.run[1] == 2, "the newest five, newest first")
    ns.db.sv.profiles.OtherProfile.run = nil
    -- a failure never stops the action
    local real, logged, log = ns.ProfileChanges, nil, ns.LogError
    ns.ProfileChanges = function() error("broken") end
    ns.LogError = function(where) logged = where end
    ns.KeepProfileCopies("Delete", { "OtherProfile" })
    ns.ProfileChanges, ns.LogError = real, log
    assert(logged == "Profile safety copy" and #ns.ProfileCopies() == 5)
end
assert(ns.db.profile.resetMarker == nil, "the profile in use is back to its defaults")
assert(ns.db.sv.profiles.OtherProfile.otherMarker, "other profiles stay")
assert(ns.db.global.unrelated, "account-wide data stays")
assert(ns.Dialogs.FLAREUI_RESET.text:find("every character", 1, true), "the full reset warns it reaches every character")
ns.Dialogs.FLAREUI_RESET.OnAccept()
do
    local entry, found = ns.db.global.profileCopies[1], false
    for _, kept in ipairs(entry.profiles) do
        if kept.name == "OtherProfile" then found = kept.profile.otherMarker end
    end
    assert(entry.reason == "Reset FlareUI" and found and #ns.db.global.profileCopies == 5,
        "every changed profile is kept as one entry, and the copies outlive the reset")
end
assert(ns.db.sv.imported == "1.x" and ns.db.global.hiddenBubbles and ns.db.global.unrelated == nil)
assert(ns.CharDB().forcedCVars.autoLootDefault == "0")
assert(ns.db.global.nameplateZoomBackup.a == 1 and ns.db.global.uiScaleBack.use == "1" and ns.db.global.padStickKeysRestore == "1",
    "what undoes FlareUI's own changes outlives the reset")
guid = "hidden-guid"
assert(ns.PlayerGUID() == nil and ns.CharDB() ~= ns.CharDB())

-- The first TOC file reports an incomplete installation even without any libraries.
load("LoadCheck.lua")
env.LibStub = nil
ui:emit("PLAYER_LOGIN")
ui:flushTimers()
assert(env.SLASH_FLAREUI2 == "/fui" and type(env.SlashCmdList.FLAREUI) == "function")
assert(messages[#messages]:find("Restart the game", 1, true))

-- Invalid pre-2.0 saved data is marked and logged once, so it does not repeatedly interrupt startup.
env.FlareUI2_DB = nil
env.FlareUI_DB = { profiles = true }
ImportOldSettings(ns.defaults)
local failedImport = env.FlareUI2_DB
assert(failedImport.imported:find("^failed:") and #failedImport.global.errors == 1)
ImportOldSettings(ns.defaults)
assert(#failedImport.global.errors == 1)

-- item tooltips open away from the nearer screen edge, as Blizzard's bag buttons
do
    local screen = env.GetScreenWidth
    env.GetScreenWidth = function() return 1000 end
    local owner = env.CreateFrame("Frame", nil, env.UIParent)
    owner.GetRight = function() return 900 end
    assert(ns.ItemTipAnchor(owner) == "ANCHOR_LEFT", "right half: opens left")
    owner.GetRight = function() return 300 end
    assert(ns.ItemTipAnchor(owner) == "ANCHOR_RIGHT", "left half: opens right")
    assert(ns.ItemTipAnchor(nil) == "ANCHOR_RIGHT")
    env.GetScreenWidth = screen
end

-- off by default and saved as such: with no default a section's Reset couldn't turn them off again
assert(ns.defaults.profile.nameplates.guildColor == false and ns.defaults.profile.nameplates.nameOnlyLevel == false)
-- Quest Complete Sound starts Off
assert(ns.defaults.profile.objectivetracker.completeSound == "off")
-- the new action bar switches start off; Show Casting Animations (Blizzard's look) on; Cooldown Numbers Automatic
do
    local ab = ns.defaults.profile.actionbars
    assert(ab.flashReady == false and ab.showSpellRank == false and ab.rightClickSelfCast == false)
    assert(ab.castAnimations == true and ab.cooldownFont.size == 0)
    -- Clean Keybinds on (Malkkav 12-14): saves from before it existed keep their short keys
    assert(ab.cleanHotkeys == true)
end

print("PASS: startup, legacy imports, profile changes, Edit Mode layouts and error handling")
