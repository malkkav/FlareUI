-- Run from the repository root with Lua 5.1/LuaJIT:
--   luajit tools/tests/welcome-buttons.lua
-- Loads the whole Settings/Welcome.lua with the settings UI doubles, opens the real tour (and the
-- Gamepad UI pop-up) and reads the Back/Next/Close button text the module draws, for each pairing of
-- the game client's language and the FlareUI language the player selected.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")

local MODULE_KEYS = { "uf", "np", "ab", "cdm", "rb", "au", "br", "ch", "dm", "mm", "qt", "bl", "tt", "rm", "qol" }

-- clientLocale: GetLocale(); selected: ns.LoadedLocale() (nil = the function is missing);
-- translations: FlareUI's phrases; globals: Blizzard's BACK/NEXT/CLOSE
local function open(clientLocale, selected, translations, globals)
    local ui, ns = setup()
    local E, S = ui.env, ns.Settings
    E.GetLocale = function() return clientLocale end
    ns.LoadedLocale = selected and function() return selected end or nil
    for key, text in pairs(translations) do rawset(ns.L, key, text) end
    E.BACK, E.NEXT, E.CLOSE = globals.BACK, globals.NEXT, globals.CLOSE
    E.C_CVar = { GetCVarBool = function() return false end, SetCVar = function() end }
    ns.CooldownManager = { BlizzardOn = function() return false end }
    for _, key in ipairs(MODULE_KEYS) do S:Module{ key = key, group = "interface", enabled = key .. ".enabled" } end
    S:Row{ key = "uf.frameStyle", path = "uf.style", kind = "styles", reload = true }
    S:Row{ key = "qol.move", path = "qol.move" }
    S:Row{ key = "qol.sync", path = "qol.sync" }
    ui:load("Settings/EditModeLayout.lua", ns)
    ui:load("Settings/Pages/About.lua", ns)
    ui:load("Settings/Panel.lua", ns)
    ui:load("Settings/Welcome.lua", ns)

    local function inside(w, root)
        while w do
            if w == root then return true end
            w = w:GetParent()
        end
    end
    -- the visible buttons of one window, by their text
    local function texts(root)
        local found = {}
        for _, w in ipairs(ui.widgets) do
            if w:IsObjectType("Button") and w:IsVisible() and inside(w, root) and w.GetText then
                local text = w:GetText()
                if text then found[text] = true end
            end
        end
        return found
    end

    -- the tour: Back and Next
    ns.ShowTour()
    local tour = assert(E.FlareUI_Tour, "the tour opens")
    -- (the first page is bare; the footer with Back and Next shows from the second)
    assert(ui:find(function(w)
        return w:IsObjectType("Button") and w:IsVisible() and w:GetText() == "Show Me Around"
    end), "the tour's first page"):Click()
    local tourButtons = texts(tour)
    tour:Hide()
    -- the Gamepad UI pop-up: Close (shown at the first login on a fresh account)
    ns.db.global.welcomeSeen = nil
    ui.gamepad = true
    ui:emit("PLAYER_LOGIN")
    ui:flushTimers()
    ui:flushTimers()
    local small = assert(E.FlareUI_Welcome, "the Gamepad UI pop-up opens")
    assert(small:IsShown())
    local smallButtons = texts(small)
    local function checker(seen)
        return function(expected, other, label)
            for key, text in pairs(expected) do
                assert(seen[text], ("%s: %s should read %q"):format(label, key, text))
                local wrong = other[key]
                if wrong and wrong ~= text then
                    assert(not seen[wrong], ("%s: %s should not read %q"):format(label, key, wrong))
                end
            end
        end
    end
    return checker(tourButtons), checker(smallButtons)
end

local zh = { Back = "返回", Next = "下一步", Close = "关闭" }
local en = { Back = "Back", Next = "Next", Close = "Close" }
local enGlobals = { BACK = "Back", NEXT = "Next", CLOSE = "Close" }
local zhGlobals = { BACK = "返回", NEXT = "下一步", CLOSE = "关闭" }

do
    local tour, small = open("enUS", "zhCN", zh, enGlobals)
    tour({ Back = "返回", Next = "下一步" }, en, "English client with zhCN selected uses addon text")
    small({ Close = "关闭" }, en, "English client with zhCN selected uses addon text")
end

do
    local tour, small = open("zhCN", "enUS", en, zhGlobals)
    tour({ Back = "Back", Next = "Next" }, zh, "Chinese client with enUS selected uses addon text")
    small({ Close = "Close" }, zh, "Chinese client with enUS selected uses addon text")
end

do
    -- (FlareUI's own phrase differs from Blizzard's here, so the check shows which one won)
    local own = { Back = "后退", Next = "继续", Close = "关上" }
    local tour, small = open("zhCN", "zhCN", own, zhGlobals)
    tour({ Back = "返回", Next = "下一步" }, own, "same locale keeps Blizzard Back/Next text")
    small({ Close = "关闭" }, own, "same locale keeps Blizzard Close text")
end

do
    local tour = open("zhCN", "zhCN", zh, zhGlobals)
    tour({ Back = "返回" }, {}, "same locale keeps Blizzard Back text")
end

do
    local tour = open("zhCN", nil, zh, zhGlobals)
    tour({ Back = "返回" }, {}, "missing LoadedLocale keeps Blizzard fallback")
    local tourEn = open("enUS", nil, zh, enGlobals)
    tourEn({ Back = "Back", Next = "Next" }, zh, "missing LoadedLocale keeps Blizzard text over a translation")
end

do
    local tour, small = open("enUS", "zhCN", {}, enGlobals)
    tour({ Back = "Back", Next = "Next" }, {}, "missing translation falls back to Blizzard text")
    small({ Close = "Close" }, {}, "missing translation falls back to Blizzard text")
end

do
    -- no Blizzard global: the built-in English word
    local tour = open("enUS", "enUS", {}, {})
    tour({ Back = "Back", Next = "Next" }, {}, "missing Blizzard global falls back to English")
end

print("PASS: Welcome button locale selection and fallback")
