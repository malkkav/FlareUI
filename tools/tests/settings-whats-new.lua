-- What's New: opens by itself only after an update with something new or a Heads up, and shows the
-- versions new to the player in full, the ones they already had folded to their first sentence.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S = ui.env, ns.Settings

ns.WhatsNew = {
    { version = "7.0.4", text = "Small fixes. More here.\n\n|cffffd100Fixed|r\n• A fix." },
    { version = "7.0.3", text = "A new option and a fix.\n\n|cffffd100New|r\n• An option." },
    { version = "7.0.2", text = "Read this first! Then more.\n\n|cffffd100Heads up|r\n• Restart the game." },
    { version = "7.0.1", text = "Fixes only.\n\n|cffffd100Fixed|r\n• Another fix." },
}
S:Module{ key = "about", group = "top" }
ui:load("Settings/PadNav.lua", ns)
ui:load("Settings/Panel.lua", ns)
local P = ns.SettingsPanel

-- how many versions came after the player's own, and whether they hold something new
assert(P.NewsSince(nil) == 1, "a fresh install: the newest only")
assert(P.NewsSince("7.0.3") == 1 and P.NewsSince("7.0.1") == 3 and P.NewsSince("6.9") == 4)
assert(P.NewsSince("7.0.4-beta2") == 0, "a beta counts as its release")
assert(not P.NewsWorthOpening("7.0.3"), "a fixes-only update doesn't open the window")
assert(P.NewsWorthOpening("7.0.2"), "a New part opens it")
assert(P.NewsSummary(ns.WhatsNew[3].text) == "Read this first!" and P.NewsSummary("One line") == "One line")

-- login after a fixes-only update: the notes stay in the tab
local opened = 0
local openWhatsNew = P.OpenWhatsNew
P.OpenWhatsNew = function(self) opened = opened + 1 return openWhatsNew(self) end
ns.db.global.welcomeSeen, ns.db.global.whatsNewSeen = true, "7.0.3"
ui:emit("PLAYER_LOGIN")
ui:flushTimers()
assert(opened == 0 and ns.db.global.whatsNewSeen == "7.0.4" and ns.db.global.whatsNewFrom == "7.0.3")

-- the window: 7.0.4 in full, the versions the player had folded; a click unfolds one
P:OpenWhatsNew()
local function Card(version)
    return assert(ui:find(function(w) return w.entry and w.entry.version == version end), version)
end
assert(not Card("7.0.4").folded and Card("7.0.4").notes:GetText():find("A fix.", 1, true))
local older = Card("7.0.2")
assert(older.folded and older.notes:GetText() == "Read this first!", "an older version shows its first sentence")
older:RunScript("OnMouseUp")
assert(not older.folded and older.notes:GetText():find("Restart the game", 1, true), "a click unfolds it")
older:RunScript("OnMouseUp")
assert(older.folded, "and folds it again")

print("PASS: What's New opens for something new and folds the versions the player had")
