-- Short key names (the whole ActionBars module): a binding's short name is worked out once, then
-- given again from memory on every later button update, with the same text as before.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true }
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db, fcm = { bars = {} } }, global = {} },
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.3, a = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    BorderEdgeSize = function(_, size) return size end,
    FCMActive = function() return false end,
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
}
function ns.db.RegisterCallback() end
local ace = { Embed = noop }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function(_, kind, file) return kind .. "/" .. file end } end
    if name == "FlareEditMode" then return { SettingType = { Slider = 1 } } end
    if name == "AceEvent-3.0" or name == "AceTimer-3.0" or name == "AceHook-3.0" then return ace end
    error("unexpected library " .. name)
end
env.C_Spell = { GetSpellName = function() return nil end }
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.UnitClass = function() return "Warrior", "WARRIOR" end
env.Enum = { EditModeBagsSetting = { Size = 1 } }
env.RegisterStateDriver = noop
env.print = noop
env.canaccessvalue = function() return true end
setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)
ui:load("Modules/ActionBars.lua", ns)
local short = assert(ns.ActionBars.ShortenKey)

-- (string methods go through the string table: its gsub is counted)
-- (coverage runs, as on GitHub, call gsub from their line hook: it is paused while counting)
local gsub, calls = string.gsub, 0
string.gsub = function(...) calls = calls + 1; return gsub(...) end -- luacheck: ignore 122
local hook, mask, count = debug.gethook()
debug.sethook()

local expect = {
    ["SHIFT-BUTTON4"] = "SM4", ["CTRL-NUMPADDECIMAL"] = "CN.", ["alt-mousewheelup"] = "AWU",
    ["SPACE"] = "SP", ["F"] = "F", ["Q"] = "Q",
}
for key, want in pairs(expect) do
    calls = 0
    assert(short(key) == want, key .. " -> " .. tostring(short(key)))
    local first = calls
    assert(first > 0, "worked out the first time")
    calls = 0
    for _ = 1, 50 do assert(short(key) == want) end
    assert(calls == 0, key .. ": asked again, given from memory with no string work")
end
-- nothing to shorten: given back as it came
assert(short(nil) == nil and short("") == "")
string.gsub = gsub -- luacheck: ignore 122
if hook then debug.sethook(hook, mask, count) end

print("PASS: short key names are worked out once per binding and given back unchanged after")
