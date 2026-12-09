-- LoadCheck.lua's error catch: every Lua error from a FlareUI file goes into the log (/fui errors), load
-- errors included, and still reaches the game's own handler unchanged.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local secret = {}
env.canaccessvalue = function(v) return v ~= secret end

-- the game's handler, as the client keeps it
local handler, shown = nil, {}
handler = function(err) shown[#shown + 1] = err end
env.geterrorhandler = function() return handler end
env.seterrorhandler = function(h) handler = h end
local stack = ""
env.debugstack = function() return stack end

-- (Forever: hooking seterrorhandler is forbidden, and the error stopped the whole file, 12-01)
local hook = env.hooksecurefunc
env.hooksecurefunc = function(target, ...)
    if target == "seterrorhandler" then error("hooksecurefunc(): seterrorhandler is forbidden for hooking") end
    return hook(target, ...)
end

local logged = {}
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
env.SlashCmdList = {}
ui:load("LoadCheck.lua", ns)
-- the rest of the file still ran: the load check is waiting for login
assert(ui:find(function(w) return w ~= ns.ErrorCatch.watch and w.events and w.events.PLAYER_LOGIN end), "the file ran to its end")
local function raise(err, where)
    stack = where or ""
    env.geterrorhandler()(err)
end

-- 1. an error in a FlareUI file before the settings open: kept, and still shown by the game
local loadErr = "Interface/AddOns/FlareUI/Modules/ActionBars.lua:52: attempt to get length of field 'ACTION_BAR_PREFIXES' (a nil value)"
raise(loadErr, "[Interface/AddOns/FlareUI/Modules/ActionBars.lua]:52: in main chunk")
assert(shown[1] == loadErr, "the game's handler gets the error unchanged")
assert(#ns.earlyErrors == 1 and ns.earlyErrors[1]:find("^Modules/ActionBars.lua:52: attempt"), "kept until the settings open")
assert(ns.earlyErrors[1]:find(" | Modules/ActionBars.lua:52: in main chunk", 1, true), "with its FlareUI stack lines, shortened")

-- 2. the settings open: the waiting errors go into the log
ns.db = {}
ns.LogError = function(where, text) logged[#logged + 1] = { where = where, text = text } end
ns.FlushEarlyErrors()
assert(#logged == 1 and logged[1].where == "lua error" and logged[1].text:find("ACTION_BAR_PREFIXES", 1, true))
assert(#ns.earlyErrors == 0)

-- 3. another addon's error: not ours, not logged, still shown
raise("Interface/AddOns/OtherAddon/Main.lua:3: boom", "[Interface/AddOns/OtherAddon/Main.lua]:3: in function <...>")
assert(#logged == 1 and shown[#shown]:find("OtherAddon", 1, true))

-- 4. a Blizzard function erroring on what FlareUI handed it: FlareUI is on the stack only
ui.time = 101
raise("Interface/AddOns/Blizzard_SharedXML/Util.lua:9: bad argument", table.concat({
    "[Interface/AddOns/Blizzard_SharedXML/Util.lua]:9: in function 'Thing'",
    "[Interface/AddOns/FlareUI/Modules/Tooltips.lua]:300: in function <Interface/AddOns/FlareUI/Modules/Tooltips.lua:280>",
}, "\n"))
assert(#logged == 2 and logged[2].text:find("bad argument | Modules/Tooltips.lua:300: in function <Modules/Tooltips.lua:280>", 1, true))

-- 5. a hidden (secret) error is never read
raise(secret, "[Interface/AddOns/FlareUI/Core.lua]:1: in main chunk")
assert(#logged == 2 and shown[#shown] == secret)

-- 6. a handler another addon sets later (a bug addon) is wrapped too: both see the error, the log once
local theirs = {}
local previous = env.geterrorhandler()
env.seterrorhandler(function(err) theirs[#theirs + 1] = err; return previous(err) end)
ui:emit("ADDON_LOADED", "!SomeBugAddon")   -- (their handler goes in as they load: wrapped right after)
ui.time = 102
raise("Interface/AddOns/FlareUI/Core.lua:10: oops")
assert(theirs[1] == "Interface/AddOns/FlareUI/Core.lua:10: oops", "the other addon's handler still gets it")
assert(#logged == 3 and logged[3].text == "Core.lua:10: oops", "logged once, though two wrapped handlers ran")

-- 7. a long error is cut
ui.time = 103
raise("Interface/AddOns/FlareUI/Core.lua:11: " .. string.rep("x", 2000))
assert(#logged[4].text <= ns.ErrorCatch.MAX_TEXT + 3)

-- 8. with the game's error window there, its handler is never wrapped (a wrapper ran it as FlareUI's, which
-- taints the Gamepad UI's focus): the errors are read after the window has them
do
    local ui2 = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env2 = ui2.env
    env2.canaccessvalue = function() return true end
    local blizz = function() end
    local current = blizz
    env2.geterrorhandler = function() return current end
    env2.seterrorhandler = function(h) current = h end
    local window = { shown = {} }
    function window:DisplayMessageInternal(message, kind, where) self.shown[#self.shown + 1] = message end
    env2.ScriptErrorsFrame = window
    local ns2 = { L = ns.L }
    env2.SlashCmdList = {}
    ui2:load("LoadCheck.lua", ns2)
    assert(current == blizz, "the game's handler stays its own")
    local got = {}
    ns2.db = {}
    ns2.LogError = function(_, text) got[#got + 1] = text end
    window:DisplayMessageInternal("Interface/AddOns/FlareUI/Core.lua:5: bad", 1, "[Interface/AddOns/FlareUI/Core.lua]:5: in main chunk")
    assert(#got == 1 and got[1]:find("^Core.lua:5: bad"), "read from the window")
    window:DisplayMessageInternal("Interface/AddOns/FlareUI/Core.lua:6: a warning", 2, nil)
    assert(#got == 1, "warnings (no stack) aren't logged")
    -- a bug addon's handler, set later, is wrapped
    current = function() end
    ui2:emit("ADDON_LOADED", "!SomeBugAddon")
    assert(ns2.ErrorCatch.wrapped[current], "a bug addon's handler is wrapped")
end

-- 9. the game's handler wrapped before its window loaded: unwrapped once the window can be hooked
do
    local ui3 = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env3 = ui3.env
    local blizz = function() end
    local current = blizz
    env3.geterrorhandler = function() return current end
    env3.seterrorhandler = function(h) current = h end
    env3.SlashCmdList = {}
    local ns3 = { L = ns.L }
    ui3:load("LoadCheck.lua", ns3)
    assert(current ~= blizz and ns3.ErrorCatch.wrapped[current], "no window yet: wrapped")
    env3.ScriptErrorsFrame = { DisplayMessageInternal = function() end }
    ui3:emit("ADDON_LOADED", "Blizzard_ScriptErrorsFrame")
    assert(current == blizz, "back to the game's own handler")
end

print("PASS: every FlareUI Lua error goes into the log and on to the game's handler")
