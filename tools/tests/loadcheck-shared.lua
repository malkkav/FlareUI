-- LoadCheck: a file added by an update (Shared.lua, 7.1.10) loads only after a game restart. Without it
-- Action Bars stops on its first lines, so the player is told to restart.
local function start(withShared)
    local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
    local env = ui.env
    local messages = {}
    env.print = function(text) messages[#messages + 1] = text end
    env.LibStub = function() return {} end   -- every library there
    env.SlashCmdList = {}
    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        db = {}, SettingsPanel = {}, profileLayoutLoaded = true,
        ACTION_BAR_PREFIXES = withShared and { "ActionButton" } or nil,
    }
    ui:load("LoadCheck.lua", ns)
    ui:emit("PLAYER_LOGIN")
    ui:flushTimers()
    return messages, env
end

local messages, env = start(false)
assert(messages[1] and messages[1]:find("Restart the game", 1, true), "Shared.lua missing: restart message")
assert(env.SLASH_FLAREUI2 == "/fui")

messages, env = start(true)
assert(#messages == 0 and env.SLASH_FLAREUI2 == nil, "every file loaded: nothing said")

print("PASS: load check asks for a restart when an update's new file is missing")
