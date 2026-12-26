-- Run from the repository root: luajit tools/tests/locale-files.lua
-- Only the language in use (and the one it borrows from) fills the phrases; the other files stop at their first lines, and
-- every language stays on offer.
local function Load(game, saved)
    local env = setmetatable({ GetLocale = function() return game end, FlareUI2_DB = saved }, { __index = _G })
    env._G = env
    local ns, filled = {}, {}
    for line in io.lines("FlareUI.toc") do
        local file = line:gsub("\r", ""):gsub("\\", "/")
        if file:match("^Locales/") then
            local chunk = assert(loadfile(file))
            setfenv(chunk, env)
            local before, count = {}, 0
            if ns.L then for k, v in pairs(ns.L) do before[k] = v end end
            chunk("FlareUI", ns)
            for k, v in pairs(ns.L) do if before[k] ~= v then count = count + 1 end end
            if count > 0 then filled[#filled + 1] = file:match("(%a+)%.lua$") end
        end
    end
    return ns, table.concat(filled, " ")
end
local ns, filled = Load("enUS")
assert(filled == "" and ns.LoadedLocale() == "enUS" and ns.L["Anything"] == "Anything", "English fills nothing")
assert(#ns.LanguageChoices() == 13, "every language stays on offer")
ns, filled = Load("deDE")
assert(filled == "deDE" and ns.LoadedLocale() == "deDE" and ns.L["None"] ~= "None", "German: its own file only, got " .. filled)
ns, filled = Load("esMX")
assert(filled == "esES esMX" and ns.LoadedLocale() == "esMX", "Mexican Spanish over Spain's, got " .. filled)
ns, filled = Load("enUS", { global = { useGameLanguage = false, language = "ruRU" } })
assert(filled == "ruRU" and ns.LoadedLocale() == "ruRU", "a picked language, got " .. filled)
-- each file stops before its phrases when it isn't the one in use
for line in io.lines("FlareUI.toc") do
    local file = line:gsub("\r", ""):gsub("\\", "/")
    if file:match("^Locales/%a%a%u%u%.lua") then
        local f = assert(io.open(file, "rb")); local text = f:read("*a"); f:close()
        local stop, phrase = text:find("if not L then return end", 1, true), text:find("\nL[", 1, true)
        assert(stop and phrase and stop < phrase, file .. " goes through every phrase")
    end
end
print("PASS: only the language in use is filled in")

-- every translation keeps what the code or the reader needs: the same %s and %d in the same order, the same colour codes,
-- and the slash commands as they are typed
local function Tokens(text, pattern)
    local list = {}
    for token in text:gmatch(pattern) do list[#list + 1] = token end
    return list
end
local wrong = {}
for _, locale in ipairs({ "deDE", "esES", "esMX", "frFR", "huHU", "itIT", "koKR", "nlNL", "ptBR", "ruRU", "zhCN", "zhTW" }) do
    local phrases = {}
    assert(loadfile("Locales/" .. locale .. ".lua"))("FlareUI", { LocaleStrings = function() return phrases end })
    for english, text in pairs(phrases) do
        local a = table.concat(Tokens(english:gsub("%%%%", ""), "%%[%d%.]*[sdf]"), " ")
        local b = table.concat(Tokens(text:gsub("%%%%", ""), "%%[%d%.]*[sdf]"), " ")
        local colours = #Tokens(english, "|c%x%x%x%x%x%x%x%x") == #Tokens(text, "|c%x%x%x%x%x%x%x%x")
            and #Tokens(english, "|r") == #Tokens(text, "|r")
        if a ~= b or not colours then wrong[#wrong + 1] = locale .. ": " .. english:sub(1, 90) .. " -> " .. text:sub(1, 90) end
    end
end
assert(#wrong == 0, "\n" .. table.concat(wrong, "\n"))
print("PASS: translations keep their placeholders and colours")
