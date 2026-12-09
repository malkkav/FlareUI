local _, ns = ...

--------------------------------------------------
-- TAINT WATCH (/fui taint), for chasing Gamepad UI bugs
-- The game's taint log breaks post-hooks on Forever, so this watches instead: while it runs, the
-- fields of Blizzard's controller managers are checked with issecurevariable twice a second, in
-- and out of fights, and the first time a field turns insecure it is noted with the addon the game
-- blames and what was going on (a fight starting or ending, a blocked action). Blocked and forbidden
-- actions are noted too. It only reads, and runs only for the session it is started in.
--   /fui taint          start or stop watching
--   /fui taint report   what was noted (kept across sessions, the last 100)
--   /fui taint clear    forget it
--------------------------------------------------
local TW = {}
ns.TaintWatch = TW

local MAX_NOTES = 100
local INTERVAL = 0.5

-- name -> the table, looked up each time (their addons load on demand)
local WATCHED = {
    { "FrameControlsManager", function() return GamepadMode and GamepadMode.FrameControlsManager end },
    { "InputBindingManager", function() return GamepadSharedUtility and GamepadSharedUtility.InputBindingManager end },
    { "GamepadMainActionBarFrame", function() return _G.GamepadMainActionBarFrame end },
    { "PageUnit", function() return _G.GamepadMainActionBarFrame and _G.GamepadMainActionBarFrame.PageUnit end },
    { "SmartNavigation", function() return _G.SmartNavigation end },
    { "GamepadTargetLogic", function() return _G.GamepadTargetLogic end },
    { "GroupTargeting", function() return _G.GroupTargeting end },
    { "GamepadRadial", function() return _G.GamepadRadial end },
    { "GamepadPersistentInputLegend", function() return _G.GamepadPersistentInputLegend end },
    { "GeneralDockManager", function() return _G.GeneralDockManager end },
    { "ChatFrame1", function() return _G.ChatFrame1 end },
    { "ChatFrame1.footer", function() return _G.ChatFrame1 and _G.ChatFrame1.footer end },
    { "ChatFrame1EditBox", function() return _G.ChatFrame1EditBox end },
    { "ChatFrame2", function() return _G.ChatFrame2 end },
}

-- globals the chat's controller focus reads (a tainted one is the dead controller after a tab switch)
local WATCHED_GLOBALS = {
    "LAST_ACTIVE_CHAT_EDIT_BOX", "ACTIVE_CHAT_EDIT_BOX", "SELECTED_CHAT_FRAME", "DEFAULT_CHAT_FRAME",
    "GENERAL_CHAT_DOCK", "isButton", "FCFDock_SelectWindow", "FCFDock_UpdateTabs",
}

local running, ticker, events
local seen = {}   -- "Table.field" -> true once noted this session

local function Say(text) print("|cff00ccffFlareUI taint:|r " .. text) end

local function Notes()
    local global = ns.db and ns.db.global
    if not global then return {} end
    global.taintWatch = global.taintWatch or {}
    return global.taintWatch
end

local function Note(text)
    local notes = Notes()
    notes[#notes + 1] = date("%m-%d %H:%M:%S") .. (InCombatLockdown() and " [combat] " or " ") .. text
    while #notes > MAX_NOTES do table.remove(notes, 1) end
    Say(text)
end

-- the pad's bound keys: one bound in a tainted run keeps its taint until a /reload
local function ScanBindings(trigger)
    local manager = GamepadSharedUtility and GamepadSharedUtility.InputBindingManager
    for _, field in ipairs({ "activeBindings", "bindingSetStack" }) do
        local list = manager and manager[field]
        if type(list) == "table" then
            for key in pairs(list) do
                local secure, blamed = issecurevariable(list, key)
                local id = not secure and (field .. "[" .. tostring(key) .. "]")
                if id and not seen[id] then
                    seen[id] = true
                    Note(("%s is tainted (by %s)%s"):format(id, tostring(blamed or "?"), trigger and (", after " .. trigger) or ""))
                end
            end
        end
    end
end

local function Scan(trigger)
    ScanBindings(trigger)
    for _, name in ipairs(WATCHED_GLOBALS) do
        local secure, blamed = issecurevariable(name)
        if not secure and not seen[name] then
            seen[name] = true
            Note(("%s is tainted (by %s)%s"):format(name, tostring(blamed or "?"), trigger and (", after " .. trigger) or ""))
        end
    end
    for _, watched in ipairs(WATCHED) do
        local name, get = watched[1], watched[2]
        local t = get()
        if type(t) == "table" then
            for key in pairs(t) do
                if type(key) == "string" then
                    local secure, blamed = issecurevariable(t, key)
                    if not secure then
                        local id = name .. "." .. key   -- (built only for an insecure field)
                        if not seen[id] then
                            seen[id] = true
                            Note(("%s is tainted (by %s)%s"):format(id, tostring(blamed or "?"),
                                trigger and (", after " .. trigger) or ""))
                        end
                    end
                end
            end
        end
    end
end

local function Start()
    if running then return end
    running = true
    wipe(seen)
    events = events or CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_ACTION_BLOCKED",
                             "ADDON_ACTION_FORBIDDEN", "GAME_PAD_ACTIVE_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    events:SetScript("OnEvent", function(_, event, addon, func)
        if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
            Note(("%s: %s by %s"):format(event == "ADDON_ACTION_BLOCKED" and "blocked" or "forbidden",
                tostring(func or "?"), tostring(addon or "?")))
        end
        Scan(event)
    end)
    ticker = C_Timer.NewTicker(INTERVAL, function() Scan(nil) end)
    Scan("start")
    Say("watching (" .. (ns.IsGamepadUI() and "Gamepad mode" or "keyboard and mouse") .. "). /fui taint again stops.")
end

local function Stop()
    if not running then return end
    running = false
    if ticker then ticker:Cancel() ticker = nil end
    if events then events:UnregisterAllEvents() end
    Say("stopped. /fui taint report lists what was noted.")
end

--------------------------------------------------
-- ALWAYS ON IN THE GAMEPAD UI, QUIET
-- The two values whose taint ends in the blocked controller ("Interface action failed", B and the
-- interact icon dead until a /reload): the bar's active page and the focused window. Checked every two
-- seconds and after a fight starts or ends. The first time FlareUI is blamed for one, it goes into the error
-- log (/fui errors) once, with no message in chat; so do actions the game blocks or forbids FlareUI.
--------------------------------------------------
TW.QUIET_INTERVAL = 2
TW.QUIET = {
    { "PageUnit.activeBar", function()
        local bar = _G.GamepadMainActionBarFrame
        return bar and bar.PageUnit, "activeBar"
    end },
    { "FrameControlsManager.focusedFrame", function()
        return GamepadMode and GamepadMode.FrameControlsManager, "focusedFrame"
    end },
}
TW.quietSeen = {}

function TW.QuietCheck(trigger)
    for _, watched in ipairs(TW.QUIET) do
        local name = watched[1]
        local t, key = watched[2]()
        if type(t) == "table" and not TW.quietSeen[name] then
            local ok, secure, blamed = pcall(issecurevariable, t, key)
            if ok and not secure and blamed == "FlareUI" then
                TW.quietSeen[name] = true
                if ns.LogError then
                    ns.LogError("taint", ("%s turned tainted%s"):format(name, trigger and (" (" .. trigger .. ")") or ""))
                end
            end
        end
    end
    -- each logged once already: nothing left for the ticker to find
    for _, watched in ipairs(TW.QUIET) do
        if not TW.quietSeen[watched[1]] then return end
    end
    if TW.quietTicker then TW.quietTicker:Cancel() TW.quietTicker = nil end
end

function TW.StartQuiet()
    if TW.quietFrame or not ns.IsGamepadUI() then return end
    local f = CreateFrame("Frame")
    TW.quietFrame = f
    for _, event in ipairs({ "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "ADDON_ACTION_BLOCKED", "ADDON_ACTION_FORBIDDEN" }) do
        pcall(f.RegisterEvent, f, event)
    end
    f:SetScript("OnEvent", function(_, event, addon, func)
        if event == "ADDON_ACTION_BLOCKED" or event == "ADDON_ACTION_FORBIDDEN" then
            if addon == "FlareUI" and ns.LogError then
                ns.LogError("taint", ("%s: %s"):format(event == "ADDON_ACTION_BLOCKED" and "blocked" or "forbidden", tostring(func or "?")))
            end
            return
        end
        TW.QuietCheck(event == "PLAYER_REGEN_DISABLED" and "fight start" or "fight end")
    end)
    TW.quietTicker = C_Timer.NewTicker(TW.QUIET_INTERVAL, function() TW.QuietCheck(nil) end)
end

TW.loginFrame = CreateFrame("Frame")
TW.loginFrame:RegisterEvent("PLAYER_LOGIN")
TW.loginFrame:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    TW.StartQuiet()
end)

function TW.Command(arg)
    arg = (arg or ""):match("^%s*(.-)%s*$"):lower()
    if arg == "report" then
        local notes = Notes()
        if #notes == 0 then Say("nothing noted.") return end
        for _, line in ipairs(notes) do print("  " .. line) end
    elseif arg == "clear" then
        wipe(Notes())
        Say("cleared.")
    elseif running then
        Stop()
    else
        Start()
    end
end
