-- Drive profile dialogs and the import picker through the same callbacks as the live window.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, db = ui.env, ns.db
local active = { chat = { opacity = 0.2 }, tweaks = { fasterLoot = true } }
db.sv = { profiles = { Main = active, Other = {} }, profileKeys = { player = "Main", alt = "Other" } }
db.keys = { profile = "Main" }
db.global.characters = { player = { profileName = "Main" }, alt = { profileName = "Other" } }
function db:GetCurrentProfile() return self.keys.profile end
function db:GetProfiles()
    local names = {}
    for name in pairs(self.sv.profiles) do names[#names + 1] = name end
    return names
end
function db:SetProfile(name)
    self.keys.profile = name
    self.sv.profiles[name] = self.sv.profiles[name] or {}
end
function db:CopyProfile(name) self.sv.profiles[self.keys.profile] = E.CopyTable(self.sv.profiles[name]) end
function db:DeleteProfile(name) self.sv.profiles[name] = nil end

ns.defaults.profile.chat = { opacity = 0.8, frameStyle = "modern", copyButton = false }
ns.ProfileChanges = function(saved, defaults)
    assert(saved == active and defaults == ns.defaults.profile)
    return { chat = { opacity = 0.2 } }
end
local payload, lastExport
E.Enum.CompressionMethod = { Deflate = 1 }
E.C_EncodingUtil = {
    SerializeCBOR = function(value) lastExport = value; return "cbor" end,
    CompressString = function(value, method) assert(value == "cbor" and method == 1); return "compressed" end,
    EncodeBase64 = function(value) assert(value == "compressed"); return "encoded" end,
    DecodeBase64 = function(value) assert(value == "encoded"); return "compressed" end,
    DecompressString = function(value, method) assert(value == "compressed" and method == 1); return "cbor" end,
    DeserializeCBOR = function(value) assert(value == "cbor"); return payload end,
}
local media = E.LibStub("LibSharedMedia-3.0")
function media:IsValid(_, name) return name == "Known" end
ui:load("Settings/Pages/Chat.lua", ns)
ui:load("Settings/Pages/BagsLooting.lua", ns)
ui:load("Settings/Pages/Advanced.lua", ns)
local D = ns.Dialogs

D.FLAREUI_NEW_PROFILE.OnAccept(nil, " Other ")
assert(#ui.errors == 1 and db:GetCurrentProfile() == "Main", "an existing profile cannot be created over")
-- the question comes back with the name typed; an empty name says so, and asks again too
do
    ui:flushTimers()
    local again = ui.dialogs[#ui.dialogs]
    assert(again.key == "FLAREUI_NEW_PROFILE" and D[again.key].editText(again.data) == " Other ", "the typed name is kept")
    D.FLAREUI_RENAME_PROFILE.OnAccept({ from = "Main" }, "  ")
    ui:flushTimers()
    again = ui.dialogs[#ui.dialogs]
    assert(#ui.errors == 2 and again.key == "FLAREUI_RENAME_PROFILE" and again.data.from == "Main", "an empty name asks again")
    assert(D.FLAREUI_RENAME_PROFILE.editText({ from = "Main" }) == "Main", "Rename starts with the old name")
end
-- (Wolvegrimm 12-20) a change of profile offers its Edit Mode layout after the reload (Core.lua); a copy doesn't
local char = {}
ns.PlayerGUID, ns.CharDB = ns.PlayerGUID or function() return "Player-1" end, function() return char end
local setProfile = db.SetProfile
function db:SetProfile(name) setProfile(self, name); char.offerLayout = true end
local copied, setTo = false, nil
local copyProfile = db.CopyProfile
function db:CopyProfile(name) copied = true; copyProfile(self, name) end
local setProfile2 = db.SetProfile
function db:SetProfile(name)
    setTo = name
    assert(self.sv.profiles[name] and self.sv.profiles[name].chat and self.sv.profiles[name].chat.opacity == 0.2,
        "duplicate: the copy is in place before the switch (no refresh on defaults)")
    setProfile2(self, name)
end
D.FLAREUI_DUPLICATE_PROFILE.OnAccept({ from = "Main" }, "  Backup  ")
assert(setTo == "Backup" and not copied, "duplicate: one switch, no copy into the live profile")
db.SetProfile, db.CopyProfile = setProfile2, copyProfile
assert(char.offerLayout == nil, "a duplicate: no offer to switch Edit Mode layout")
db.SetProfile = setProfile
assert(db:GetCurrentProfile() == "Backup" and db.sv.profiles.Backup ~= active and db.sv.profiles.Backup.chat.opacity == 0.2,
    "duplication trims the new name and copies the selected profile")
db:SetProfile("Main")
D.FLAREUI_DELETE_PROFILE.OnAccept({ name = "Backup" })
assert(db.sv.profiles.Backup == nil, "accepting delete removes the selected copy")

db:SetProfile("Main")
D.FLAREUI_RENAME_PROFILE.OnAccept({ from = "Main" }, "Renamed")
assert(db:GetCurrentProfile() == "Renamed" and db.sv.profiles.Renamed == active and not db.sv.profiles.Main,
    "renaming moves the existing profile table")
assert(db.sv.profileKeys.player == "Renamed" and db.global.characters.player.profileName == "Renamed"
    and db.sv.profileKeys.alt == "Other" and db.global.characters.alt.profileName == "Other",
    "only characters using the old name follow the rename")

assert(D.FLAREUI_EXPORT_PROFILE.editText() == "FlareUI1:encoded")
assert(lastExport.name == "Renamed" and lastExport.profile.chat.opacity == 0.2 and lastExport.addon == "FlareUI",
    "export frames the addon version, name, and profile changes")
D.FLAREUI_IMPORT_PROFILE.OnAccept(nil, "5 0 59 UIParent")
assert(ui.errors[#ui.errors]:find("Edit Mode layout code", 1, true))
D.FLAREUI_IMPORT_PROFILE.OnAccept(nil, "FlareUI1:broken")
assert(ui.errors[#ui.errors]:find("isn't a FlareUI profile", 1, true))
payload = {
    addon = "FlareUI", name = "Renamed", version = "9.1-beta3", uiScale = 0.9,
    profile = {
        chat = { opacity = 0.4, copyButton = "wrong type", font = { face = "Missing Face" }, columns = 200 },
        tweaks = { fasterLoot = false, other = string.rep("x", 513) },
        extra = { count = 2, invalidNumber = math.huge },
    },
}
D.FLAREUI_IMPORT_PROFILE.OnAccept(nil, "  FlareUI1:encoded  ")
assert(not E.FlareUI_ImportPicker, "the picker appears after the input dialog closes")
ui:flushTimers()
local picker = assert(E.FlareUI_ImportPicker)
assert(picker:IsShown() and picker.name:GetText() == "Renamed (2)", "the picker suggests a unique name")
assert(picker.info:GetText():find("newer than yours", 1, true) and picker.info:GetText():find("0.90", 1, true))
assert(#picker.checks == 3 and picker.missing:GetText():find("Missing Face", 1, true),
    "the picker separates importable parts and reports missing media")
picker.checks[1]:Click()
assert(picker.missing:GetText() == "", "clearing the owning part clears its missing media warning")
picker.checks[1]:Click()
picker.checks[2]:Click()
picker.checks[3]:Click()
picker.intoRadio:Click()
assert(not picker.name:IsEnabled(), "importing into the current profile disables the new name")
local plateRefreshes = 0
ns.Nameplates = { ProfileChanged = function() plateRefreshes = plateRefreshes + 1 end }
picker.import:Click()
assert(not picker:IsShown() and ui.dialogs[#ui.dialogs].key == "FLAREUI_RELOAD_IMPORT")
assert(active.chat.opacity == 0.4 and active.chat.frameStyle == "modern" and active.chat.copyButton == false and active.chat.columns == nil,
    "selected roots merge with defaults and discard the invalid boolean and oversized count")
assert(active.tweaks.fasterLoot and active.extra == nil, "unticked parts are untouched")
assert(plateRefreshes == 0, "an unrelated import keeps the active plate cache")

ns.ShowImportPicker(payload)
picker.import:Click()
local imported = db.sv.profiles["Renamed (2)"]
assert(db:GetCurrentProfile() == "Renamed (2)" and imported.chat.opacity == 0.4 and imported.extra.count == 2)
assert(imported.tweaks.fasterLoot == false and imported.tweaks.other == nil and imported.extra.invalidNumber == nil,
    "a new profile keeps valid false values and removes invalid lengths and numbers")

ns.ShowImportPicker(payload)
picker.intoRadio:Click()
picker.import:Click()
assert(plateRefreshes == 1, "importing shared plate options refreshes the cache once")

-- The current profile is edited in place. The cache callback must see all selected
-- sections from the same import, even when only nameplate settings were selected.
local observed = {}
ns.Nameplates.ProfileChanged = function()
    local saved = db.sv.profiles[db:GetCurrentProfile()]
    observed[#observed + 1] = { alpha = saved.nameplates.rangeAlpha, quest = saved.tweaks.autoRepair }
end
local function importIntoCurrent(changes)
    ns.ShowImportPicker({ addon = "FlareUI", name = "Plate settings", profile = changes })
    picker.intoRadio:Click()
    picker.import:Click()
end
imported.tweaks.autoRepair = true
importIntoCurrent({ nameplates = { rangeAlpha = 0.45 } })
assert(#observed == 1 and observed[1].alpha == 0.45 and observed[1].quest == true,
    "a nameplates-only import notifies the cache with the new range setting")
importIntoCurrent({ nameplates = { rangeAlpha = 0.8 }, tweaks = { autoRepair = false } })
assert(#observed == 2 and observed[2].alpha == 0.8 and observed[2].quest == false,
    "the cache is notified once, after both plate-related sections have been replaced")

-- a second type a key is saved as: the XP bar's separators (false, 10 or 20), and an older string's switch
-- that is a choice now, for the module to convert
do
    local kept = ns.defaults.profile.nameplates
    ns.defaults.profile.nameplates = { clickThrough = "none", rangeAlpha = 0.8, arrows = "off" }
    ns.Nameplates.ProfileChanged = function() end
    importIntoCurrent({ nameplates = { clickThrough = true, arrows = true } })
    local now = db.sv.profiles[db:GetCurrentProfile()].nameplates
    assert(now.clickThrough == true, "Click-Through of an older string is kept")
    assert(now.arrows == "off", "any other wrong type goes back to the default")
    ns.defaults.profile.nameplates = kept
    ns.defaults.profile.actionbars = { xpbar = { bubbles = false, tooltip = false } }
    importIntoCurrent({ actionbars = { xpbar = { bubbles = 20, tooltip = 3 } } })
    local bar = db.sv.profiles[db:GetCurrentProfile()].actionbars.xpbar
    assert(bar.bubbles == 20 and bar.tooltip == false, "the XP bar's separators are kept")
    ns.defaults.profile.actionbars = nil
end

-- the red warning sits first in What a Profile Saves, above the explanation
do
    local S = ns.Settings
    local warning = S.rows["adv.warning"]
    assert(warning and warning.alert and warning.kind == "text", "the profile warning is an alert text row")
    local list = S.SectionRows(S.modules.adv.sectionByKey["adv.saves"])
    assert(list[1].key == "adv.warning" and list[2].key == "adv.holds", "the warning comes before the explanation")
    assert(S:Text("adv.warning", "text", true):find("A profile saves FlareUI's settings and frames.", 1, true), "warning copy is loaded, in sentence case")
end

-- (12-23) a shared profile brings its Edit Mode layout
do
    local shown
    ns.ReadLayoutCode = function(code) return code == "good" and {} or nil end
    ns.LayoutImportName = function(name) return name == "Taken" and "Taken (2)" or name end
    ns.SetHomeLayout = function(p, name) p.homeLayout = name end
    ns.EachLayoutStores = function(profile, fn)   -- (the real one: core-profile-lifecycle.lua)
        if profile.chat and profile.chat.layouts then fn(profile.chat.layouts) end
    end
    ns.TakeSharedLayout = function(profile, name, code) shown = { profile, name, code } end
    ns.ProfileLayoutCode = function() return "Mine", "good" end
    local realChanges = ns.ProfileChanges
    ns.ProfileChanges = function() return { layoutCode = { name = "Old", code = "old" } } end
    D.FLAREUI_EXPORT_PROFILE.editText()
    assert(lastExport.layout.name == "Mine" and lastExport.layout.code == "good" and lastExport.profile.layoutCode == nil,
        "export: the layout beside the profile, once")
    ns.ProfileChanges = realChanges

    local function Paste(layout)
        payload = { addon = "FlareUI", name = "Friend", layout = layout, profile = {
            layoutCode = { name = "x", code = "y" }, homeLayout = "Taken",
            chat = { layouts = { Taken = { x = 5 }, Other = { x = 1 } } },
        } }
        D.FLAREUI_IMPORT_PROFILE.OnAccept(nil, "FlareUI1:encoded")
        ui:flushTimers()
        local last
        for _, check in ipairs(picker.checks) do if check:IsShown() then last = check end end
        return last
    end
    for _, bad in ipairs({ { name = "Bad|r", code = "good" }, { name = "Bad", code = "junk" }, { name = 5, code = "good" }, "text" }) do
        assert(not Paste(bad).part.layout, "a bad name or an unreadable code is left out")
    end

    -- a new profile: the frames' spots follow the layout's new name, the code waits in the profile
    local box = Paste({ name = "Taken", code = "good" })
    assert(box.part.layout and box:GetChecked(), "the layout is one of the parts")
    local keptDuring
    local set = db.SetProfile
    function db:SetProfile(name) keptDuring, char.offerLayout = ns.keepLayout, true; set(self, name) end
    picker.import:Click()
    local new = db.sv.profiles[db:GetCurrentProfile()]
    assert(new.homeLayout == "Taken (2)" and new.layoutCode.name == "Taken (2)" and new.layoutCode.code == "good")
    assert(new.chat.layouts["Taken (2)"].x == 5 and new.chat.layouts.Taken == nil and new.chat.layouts.Other.x == 1)
    assert(not keptDuring and char.offerLayout)

    -- unticked: the profile alone, no layout offered
    Paste({ name = "Taken", code = "good" }):Click()
    picker.name:SetText("Friend plain")
    picker.import:Click()
    new = db.sv.profiles["Friend plain"]
    assert(new.layoutCode == nil and new.chat.layouts.Taken.x == 5 and keptDuring and not ns.keepLayout and not char.offerLayout)
    db.SetProfile = set

    -- into the profile in use: one reload for both
    local asked = 0
    ns.AskProfileReload = function() asked = asked + 1 end
    Paste({ name = "Theirs", code = "good" })
    picker.intoRadio:Click()
    picker.import:Click()
    assert(new.homeLayout == "Theirs" and new.layoutCode.code == "good" and char.offerLayout and asked == 1)

    -- the layout alone: only its code
    Paste({ name = "Theirs", code = "good" })
    for _, check in ipairs(picker.checks) do if check:IsShown() and not check.part.layout then check:Click() end end
    local before = db:GetCurrentProfile()
    picker.import:Click()
    assert(shown[1] == "Friend" and shown[2] == "Theirs" and shown[3] == "good" and db:GetCurrentProfile() == before)

    -- the Profiles page: the line under the profile, and the button that fits
    local rows, state = ns.Settings.rows, nil
    ns.ProfileLayoutState = function() return state end
    ns.OfferLayout = function() shown = "offer" end
    assert(rows["adv.layout"]:IsHidden(), "hidden until Edit Mode is ready")
    for _, case in ipairs({ { "match" }, { "none" }, { "switch", "adv.layoutSwitch" }, { "missing", "adv.layoutGet" }, { "add", "adv.layoutGet" } }) do
        state = { kind = case[1], active = "Mine|r", home = "Theirs" }
        assert(not rows["adv.layout"]:IsHidden() and rows["adv.layout"].textFn():find("Mine||r", 1, true))
        for _, key in ipairs({ "adv.layoutSwitch", "adv.layoutGet" }) do
            assert(rows[key]:IsHidden() == (key ~= case[2]), case[1] .. ": " .. key)
        end
    end
    rows["adv.layoutSwitch"].apply()
    assert(shown == "offer" and not rows["adv.layoutSwitch"]:IsDisabled())
    rows["adv.layoutGet"].apply()
    local order = {}
    for i, row in ipairs(ns.Settings.SectionRows(ns.Settings.modules.adv.sectionByKey["adv.profile"])) do order[row.key] = i end
    assert(order["adv.profiles"] < order["adv.layout"] and order["adv.layout"] < order["adv.layoutSwitch"]
        and order["adv.layoutGet"] < order["adv.manage"], "right under the profile")
end

-- (12-23) New and Duplicate: a layout of their own, planned before the switch
do
    local planned, cant, during
    ns.PlanOwnLayout = function(p, name) planned = { p, name }; return cant end
    local set = db.SetProfile
    function db:SetProfile(name)
        during = { ns.keepLayout, ns.layoutsFull, self.sv.profiles[name] }
        char.offerLayout = true
        set(self, name)
    end
    D.FLAREUI_NEW_PROFILE.OnAccept(nil, "Fresh")
    assert(planned[2] == "Fresh" and during[1] == nil and during[3] == planned[1] and next(planned[1]) == nil and char.offerLayout)
    db.sv.profiles.Renamed.layoutPlan, db.sv.profiles.Renamed.layoutTried = { name = "x" }, "x"
    D.FLAREUI_DUPLICATE_PROFILE.OnAccept({ from = "Renamed" }, "Copy")
    assert(planned[1].chat and planned[1] ~= db.sv.profiles.Renamed and planned[1].layoutPlan == nil and planned[1].layoutTried == nil)
    cant = "full"
    D.FLAREUI_DUPLICATE_PROFILE.OnAccept({ from = "Renamed" }, "Copy 2")
    assert(during[1] and during[2] and char.offerLayout == nil and not ns.keepLayout and not ns.layoutsFull)
    db.SetProfile = set
end

-- safety copies: kept before a Delete and an import into the profile in use; one comes back beside the others
do
    local row, kept, copies = ns.Settings.rows["adv.copies"], {}, {}
    assert(row:IsDisabled() and row.choices()[1][2] == "None" and #row.choices() == 1, "greyed while there are none")
    ns.ProfileCopies = function() return copies end
    ns.KeepProfileCopies = function(reason, names)
        kept[#kept + 1] = reason .. ":" .. names[1] .. ":" .. tostring(db.sv.profiles[names[1]] ~= nil)
    end
    E.date = function(_, when) return "day " .. when end
    db.sv.profiles.Gone = { chat = {} }
    D.FLAREUI_DELETE_PROFILE.OnAccept({ name = "Gone" })
    assert(kept[1] == "Delete:Gone:true" and not db.sv.profiles.Gone, "copied before it is deleted")
    local current = db:GetCurrentProfile()
    importIntoCurrent({ chat = { opacity = 0.3 } })
    assert(kept[2] == "Import:" .. current .. ":true")
    ns.ShowImportPicker({ addon = "FlareUI", name = "Fresh", profile = { chat = { opacity = 0.3 } } })
    picker.import:Click()
    assert(#kept == 2, "a new profile replaces nothing")

    copies = { { name = "Gone", reason = "Delete", when = 7, profile = { chat = { opacity = 0.1 } } },
        { name = "Other|r", reason = "Import", when = 5, profile = { chat = { opacity = 0.2 } } } }
    local list = row.choices()
    assert(not row:IsDisabled() and #list == 4 and list[2].divider and list[3][2]:find("Gone  .-Delete, day 7")
        and list[4][2]:find("Other||r", 1, true))
    local asked = #ui.dialogs
    row.set(0)
    assert(#ui.dialogs == asked, "the first line picks nothing")
    row.set(1)
    local question = ui.dialogs[#ui.dialogs]
    assert(#ui.dialogs == asked + 1 and question.key == "FLAREUI_RESTORE_PROFILE" and row.get() == 0)
    D.FLAREUI_RESTORE_PROFILE.OnAccept(copies[1])
    local back = db.sv.profiles.Gone
    assert(db:GetCurrentProfile() == "Gone" and back.chat.opacity == 0.1 and back ~= copies[1].profile, "back under its own name")
    back.chat.opacity = 0.9
    D.FLAREUI_RESTORE_PROFILE.OnAccept(copies[1])
    assert(db:GetCurrentProfile() == "Gone (2)" and db.sv.profiles["Gone (2)"].chat.opacity == 0.1
        and back.chat.opacity == 0.9, "a taken name: beside it, nothing replaced")
end

print("PASS: profile dialogs, selective import, defaults and validation")
