-- First login and About exercise the real setup tour and its deferred save.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S = ui.env, ns.Settings
local gameMeter, gameCooldowns, copied
E.C_CVar = {
    GetCVarBool = function(key)
        assert(key == "damageMeterEnabled" or key == "cooldownViewerEnabled")
        if key == "damageMeterEnabled" then return gameMeter end
        return gameCooldowns
    end,
    SetCVar = function(key, value)
        if key == "damageMeterEnabled" then gameMeter = value == "1" else gameCooldowns = value == "1" end
    end,
}
-- the modules' own samples: a plate and a tracked bar
local drawn, otherPlates = {}, false
ns.Nameplates = {
    CreateSample = function(parent) return E.CreateFrame("Frame", nil, parent) end,
    DrawSample = function(f, view) drawn[f.kind] = view return 120, 40 end,
    OtherAddon = function() return otherPlates end,
}
ns.CooldownManager = {
    BlizzardOn = function() return gameCooldowns == true end,
    CreateSample = function(parent) return E.CreateFrame("Frame", nil, parent) end,
    DrawSample = function() error("a sample that can't be drawn") end,
}
ns.Copy = ns.Copy or {}
ns.Copy.modules = ns.Copy.modules or {}
ns.Copy.modules.np = { title = "Nameplates", desc = "Plates", offCard = "* First thing\n* Second thing" }
E.ERR_NOT_IN_COMBAT = "Not in combat"
ns.Chat = { ShowCopyText = function(text) copied = text end }
ns.HEALTH_GREEN = { 0, 1, 0 }
local moduleKeys = { "uf", "np", "ab", "cdm", "rb", "au", "br", "ch", "dm", "mm", "qt", "bl", "tt", "rm", "qol" }
for _, key in ipairs(moduleKeys) do
    S:Module{ key = key, group = "interface", enabled = key .. ".enabled" }
end
S:Row{ key = "uf.frameStyle", path = "uf.style", kind = "styles", reload = true }
S:Row{ key = "qol.move", path = "qol.move" }
S:Row{ key = "qol.sync", path = "qol.sync" }
ui:load("Settings/EditModeLayout.lua", ns)
ui:load("Settings/Pages/About.lua", ns)
ui:load("Settings/PadNav.lua", ns)
ui:load("Settings/Panel.lua", ns)
ui:load("Settings/Welcome.lua", ns)

local function button(text)
    return assert(ui:find(function(w) return w:IsObjectType("Button") and w:GetText() == text and w:IsVisible() end), text)
end
local function control(key)
    return assert(ui:find(function(w) return w.key == key and w:IsObjectType("CheckButton") and w:IsVisible() end), key)
end

ui:emit("PLAYER_LOGIN")
assert(not E.FlareUI_Tour and not ns.db.global.welcomeSeen, "a fresh account waits for the loading screen")
ui:flushTimers()
local tour = assert(E.FlareUI_Tour)
assert(tour:IsShown())
button("Show Me Around"):Click()
assert(control("uf"):GetChecked() and not S.modules.uf:IsOn(), "the fresh proposal leaves saved modules alone")
local forever = assert(ui:find(function(w) return w.value == "forever" and w.tick and w:IsVisible() end))
control("uf"):Click()
assert(not forever:IsEnabled(), "style controls follow the unit frame switch")
control("uf"):Click()
forever:Click()
assert(forever.tick:IsShown())
button("Next"):Click()
assert(control("np"):GetChecked() and drawn.enemyNpc == "overview" and drawn.friendlyPlayer, "a plate of each side, drawn by the module")
assert(ui:find(function(w) return w:GetText() == "Plates" and w:IsVisible() end), "the page's line is the module's own")
assert(ui:find(function(w) return w:GetText() == "\226\128\162 First thing\n\226\128\162 Second thing" and w:IsVisible() end), "what the module gives, as a list")
button("Next"):Click()
assert(not control("rb"):GetChecked() and not control("cdm"):GetChecked(), "Resource Bars, and Cooldowns with Blizzard's off, require an explicit choice")
control("rb"):Click()
control("cdm"):Click()
button("Next"):Click()
assert(control("au"):GetChecked() and not control("br"):GetChecked(), "so do Buff Reminders")
button("Next"):Click()
assert(ui:find(function(w) return w:GetText() == "/fui" and w:IsVisible() end), "Edit Mode page shows both settings locations")
button("Next"):Click()
assert(not ui:find(function(w) return w.key == "layout" and w:IsVisible() end), "FlareUI can't add it here: the steps")
button("Copy Layout Code"):Click()
assert(copied == ns.EditModeLayout.code and copied:find("UIParent", 1, true), "layout button copies the exported layout")
button("Next"):Click()
assert(control("ch"):GetChecked() and control("dm"):GetChecked())
control("ch"):Click()
button("Next"):Click()
assert(control("mm"):GetChecked() and control("qt"):GetChecked())
button("Next"):Click()
assert(control("bl"):GetChecked(), "Bags & Looting has its own page")
button("Next"):Click()
assert(control("rm"):GetChecked())
button("Next"):Click()
control("move"):Click()
control("sync"):Click()
button("Next"):Click()
local reload = assert(E.FlareUI_TourReload)
assert(reload:IsShown() and reload:GetAttribute("macrotext") == "/stopmacro [combat]\n/reload")
assert(not S.modules.rb:IsOn() and S:GetPath("qol.move") == nil and not gameMeter,
    "the summary still has no effect on saved values")
assert(not gameCooldowns)
-- the window dragged on the last page: the secure button moves with the page's button
local finishButton = assert(ui:find(function(w)
    return w ~= reload and w:IsObjectType("Button") and w:GetText() == "Reload and Finish" and w:IsVisible()
end))
local beforeX = select(4, reload:GetPoint())
finishButton.left = (finishButton.left or 0) + 200
tour:RunScript("OnDragStop")
assert(select(4, reload:GetPoint()) ~= beforeX, "the secure reload follows the dragged window")
finishButton.left = nil
tour:RunScript("OnDragStop")
ui.combat = true
reload:RunScript("PreClick")
assert(#ui.errors == 1 and not S.modules.rb:IsOn(), "a combat press leaves choices uncommitted")
ui.combat = false
reload:RunScript("PreClick")
assert(S.modules.uf:IsOn() and S:GetPath("uf.style") == "forever" and S.modules.rb:IsOn() and not S.modules.ch:IsOn())
assert(S:GetPath("qol.move") and S:GetPath("qol.sync") and gameMeter and ns.reloading)
assert(S.modules.np:IsOn() and S.modules.cdm:IsOn() and gameCooldowns, "Cooldowns, newly on, turns Blizzard's on")
assert(ns.db.global.welcomeSeen and ns.db.global.tourRadialKeys, "the next login will offer to configure the newly enabled radial's key")

tour:Hide()
assert(not reload:IsShown())
ns.SettingsPanel:Open("about")
button("Wago.io"):Click()
assert(copied == "https://addons.wago.io/addons/flareui", "About opens its listed site in the copy box")
-- the Supporters card names every Patreon supporter
assert(ui:find(function(w) local t = w.GetText and w:GetText() return type(t) == "string" and t:find("chriiiiiiiiisss", 1, true) and t:find("juneberri", 1, true) and t:find("kiwislop", 1, true) and t:find("MattMckenzy", 1, true) and t:find("seabeard", 1, true) and t:find("sphrog", 1, true) and w:IsVisible() end), "Supporters card")
-- the credits' names copy their links, in WoW yellow
assert(ui:find(function(w) local t = w.GetText and w:GetText() return type(t) == "string"
    and t:find("|Hurl:https://github.com/Jeor|h|cffffd100Jeor|r|h", 1, true)
    and t:find("|Hurl:https://clariturela.itch.io/|h|cffffd100Clari Turela|r|h", 1, true) end), "Credits card links")
ns.reloading = nil   -- (the reload that followed the first tour)
button("Start Tour"):Click()
assert(tour:IsShown() and not ns.SettingsPanel:IsShown())
button("Show Me Around"):Click()
button("Next"):Click()
button("Next"):Click()
assert(control("rb"):GetChecked(), "a repeated tour starts with existing choices")
control("rb"):Click()
tour:Hide()
assert(S.modules.rb:IsOn(), "closing the repeated tour saves nothing")
-- closed midway (the game does it too): the next opening goes on at that page, with the picks
ns.ShowTour()
assert(not control("rb"):GetChecked(), "the page and the pick are kept for the session")
tour:Hide()
-- the Gamepad UI has no tour: the command says so
do
    local pad, print_, said = ns.IsGamepadUI, ns.Print, nil
    ns.IsGamepadUI, ns.Print = function() return true end, function(text) said = text end
    ns.ShowTour()
    assert(not tour:IsShown() and said:find("keyboard and mouse", 1, true))
    ns.IsGamepadUI, ns.Print = pad, print_
end

-- a fresh account with another nameplate addon on: not proposed
for _, key in ipairs(moduleKeys) do S.modules[key]:SetOn(false) end
otherPlates, gameCooldowns = true, true
ns.ShowTour()
button("Show Me Around"):Click()
button("Next"):Click()
assert(not control("np"):GetChecked())
button("Next"):Click()
assert(control("cdm"):GetChecked(), "proposed while Blizzard's is on")
tour:Hide()
-- another addon's chat and meter: not proposed, and its meter choice stays
S.modules.tt:SetOn(true)
ns.ShowTour()
tour:Hide()
S.modules.tt:SetOn(false)
ns.Compat = { Owner = function(part) return (part == "chat" or part == "meter" or part == "unitframes") and "Other UI" or nil end }
-- (its pages are built once: a tour of its own)
ui:load("Settings/Welcome.lua", ns)
local addsLayout, saidLayout = true, 0
ns.CanAddFlareLayout = function() return addsLayout end
ns.AddFlareLayout = function() saidLayout = saidLayout + 1 return true end
ns.db.global.escMenuButton = true
S:Module{ key = "db", group = "interface", enabled = "db.enabled" }
ns.ShowTour()
button("Show Me Around"):Click()
assert(not control("uf"):GetChecked() and control("uf").note:GetText() == "Other UI is handling this.")
for _ = 1, 4 do button("Next"):Click() end
assert(ui:find(function(w) local t = w.GetText and w:GetText() return type(t) == "string" and t:find("^Or press") and w:IsVisible() end), "the menu button is named")
button("Next"):Click()
-- the FlareUI layout: a switch, off to begin with, added by the last click
assert(not control("layout"):GetChecked() and not ui:find(function(w) return w:IsObjectType("Button") and w:GetText() == "Copy Layout Code" and w:IsVisible() end))
control("layout"):Click()
button("Next"):Click()
assert(not control("ch"):GetChecked() and not control("dm"):GetChecked())
assert(control("ch").note:GetText() == "Other UI is handling this.")
button("Skip the Rest"):Click()
assert(ui:find(function(w) local t = w.GetText and w:GetText() return type(t) == "string" and t:find("Data Bar", 1, true) and w:IsVisible() end), "the Data Bar is named while off")
assert(saidLayout == 0)
E.FlareUI_TourReload:RunScript("PreClick")
assert(saidLayout == 1, "added with the reload")
tour = E.FlareUI_Tour
tour:Hide()

print("PASS: setup tour first login, saved choices, combat and About")
