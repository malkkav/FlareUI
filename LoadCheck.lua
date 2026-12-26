local _, ns = ...

--------------------------------------------------
-- LOAD CHECK
-- First in the TOC and needs nothing else, so it still runs when other files didn't load.
-- Without the libraries most files stop on their first lines and the errors stay hidden.
--------------------------------------------------

--------------------------------------------------
-- EVERY FLAREUI ERROR INTO THE LOG (/fui errors, Core.lua ns.LogError)
-- An error in any event handler, hook or file load goes to the game's error handler alone. FlareUI reads
-- it from the game's error window (a post-hook, below), set up in the first file so load errors count
-- too: an error whose text or stack names a FlareUI file is written down. A bug addon's handler is
-- wrapped instead, and the error handed on unchanged (a tail call: the next handler sees the same error
-- and stack). Errors before the saved settings open wait in ns.earlyErrors.
--------------------------------------------------
-- Every FlareUI line in the chat: one prefix in one colour; an error's text in red. Here, first in the
-- TOC, so every file can use it, even when others didn't load.
function ns.Print(text, isError)
    text = tostring(text or "")
    if isError then text = "|cffff4040" .. text .. "|r" end
    print("|cff00ccffFlareUI:|r " .. text)
end

-- A module that could not start: one line the player can act on, the detail to the error log. module: its
-- saved table's name, shown as the settings name it
function ns.StartFailed(module, err)
    local title = module
    for _, m in pairs(ns.Settings and ns.Settings.modules or {}) do
        if m.enabled == module:lower() .. ".enabled" then title = m:Title() end
    end
    ns.Print(ns.L["%s couldn't start. Please report it on Discord."]:format(title), true)
    ns.LogError(module .. " start", err)
end

local Errors = { PATH = "AddOns[/\\]FlareUI[/\\]", MAX_TEXT = 900, MAX_EARLY = 20, LINES = 12 }
ns.ErrorCatch = Errors
ns.earlyErrors = {}
local canRead = canaccessvalue or function() return true end

-- the stack's FlareUI lines, shortened ("Modules/ActionBars.lua:52: in main chunk")
function Errors.FlareLines(stack)
    if type(stack) ~= "string" then return "" end
    local out = {}
    for line in stack:gmatch("[^\n]+") do
        if line:find(Errors.PATH) then
            out[#out + 1] = (line:gsub("^%s+", ""):gsub("%[?@?Interface[/\\]AddOns[/\\]FlareUI[/\\]", ""):gsub("(%.lua)%]:", "%1:"))
        end
    end
    return table.concat(out, " < ")
end

-- the line for the log, or nil when the error isn't FlareUI's
function Errors.Describe(err, stack)
    if not canRead(err) then return nil end
    local text = tostring(err)
    if stack ~= nil and not canRead(stack) then stack = nil end
    local mine = text:find(Errors.PATH) or (type(stack) == "string" and stack:find(Errors.PATH))
    if not mine then return nil end
    text = text:gsub("[\r\n]+", " "):gsub("Interface[/\\]AddOns[/\\]FlareUI[/\\]", "")
    local lines = Errors.FlareLines(stack)
    if lines ~= "" then text = text .. " | " .. lines end
    if #text > Errors.MAX_TEXT then text = text:sub(1, Errors.MAX_TEXT) .. "..." end
    return text
end

function Errors.Catch(err, stack)
    local text = Errors.Describe(err, stack)
    if not text then return end
    -- (a handler that calls the one before it, which is ours too: the same error once)
    local now = GetTime and GetTime() or 0
    if text == Errors.lastText and now == Errors.lastTime then return end
    Errors.lastText, Errors.lastTime = text, now
    if ns.LogError and ns.db then
        ns.LogError("lua error", text)
    elseif #ns.earlyErrors < Errors.MAX_EARLY then
        ns.earlyErrors[#ns.earlyErrors + 1] = text
    end
end

-- the saved settings are open (Core.lua, right after AceDB): the waiting errors go in
function ns.FlushEarlyErrors()
    local early = ns.earlyErrors
    ns.earlyErrors = {}
    for _, text in ipairs(early) do ns.LogError("lua error", text) end
end

function Errors.Wrap(handler)
    local wrapped
    wrapped = function(err, ...)
        local stack = debugstack and debugstack(2, Errors.LINES, 0)
        pcall(Errors.Catch, err, stack)   -- (the log never breaks the error report)
        if handler then return handler(err, ...) end
    end
    Errors.wrapped[wrapped] = true
    return wrapped
end
Errors.wrapped = setmetatable({}, { __mode = "k" })

-- The game's own handler is never wrapped while its error window takes the errors: a wrapper is
-- FlareUI code, so Blizzard's handler and its window then ran as FlareUI's on every error of any addon,
-- which taints the Gamepad UI's window focus (its action bars are blocked in a fight).
-- FlareUI reads the errors after the window has them instead (a post-hook). A handler another
-- addon sets (a bug addon) isn't Blizzard's and is wrapped as before.
Errors.start = geterrorhandler and geterrorhandler()
function Errors.HookWindow()
    local frame = _G.ScriptErrorsFrame
    if Errors.hooked or not (hooksecurefunc and frame and type(frame.DisplayMessageInternal) == "function") then return end
    Errors.hooked = true
    -- (warnings come without a stack)
    hooksecurefunc(frame, "DisplayMessageInternal", function(_, message, _, stack)
        if stack ~= nil then pcall(Errors.Catch, message, stack) end
    end)
end

-- the handler in place now, wrapped unless it already is ours or the game's own (read through its window)
function Errors.Ensure()
    if not (geterrorhandler and seterrorhandler) then return end
    local current = geterrorhandler()
    local blizzard = Errors.hooked and Errors.start ~= nil and not _G.BugGrabber
    -- the game's handler wrapped before its window could be hooked: back to the game's own
    if blizzard and current == Errors.startWrap then
        seterrorhandler(Errors.start)
        return
    end
    if Errors.wrapped[current] or (blizzard and current == Errors.start) then return end
    local wrap = Errors.Wrap(current)
    if current == Errors.start then Errors.startWrap = wrap end
    seterrorhandler(wrap)
end
pcall(Errors.HookWindow)
pcall(Errors.Ensure)
-- another addon's handler set later (a bug addon, as it loads): wrapped after each addon loads and at login.
-- (Forever forbids hooking seterrorhandler: a hook stops this whole file)
Errors.watch = CreateFrame("Frame")
Errors.watch:RegisterEvent("ADDON_LOADED")
Errors.watch:RegisterEvent("PLAYER_LOGIN")
Errors.watch:SetScript("OnEvent", function()
    pcall(Errors.HookWindow)
    pcall(Errors.Ensure)
end)

local LIBRARIES = {
    "CallbackHandler-1.0", "AceDB-3.0", "AceEvent-3.0", "AceTimer-3.0", "AceHook-3.0",
    "LibSharedMedia-3.0", "FlareEditMode",
}

local function FilesLoaded()
    if not LibStub then return false end
    for _, name in ipairs(LIBRARIES) do
        if not LibStub(name, true) then return false end
    end
    -- the saved settings, and the settings panel (the TOC's last file)
    -- (and ProfileLayout.lua: a file an update adds loads only after a restart, not a /reload)
    -- (and Shared.lua: without it Action Bars stops on its first lines)
    return ns.db ~= nil and ns.SettingsPanel ~= nil and ns.profileLayoutLoaded == true and ns.ACTION_BAR_PREFIXES ~= nil
end

local function ShowMessage()
    -- (Locales may be among the files that didn't load)
    local L = ns.L or setmetatable({}, { __index = function(_, key) return key end })
    ns.Print(L["FlareUI's files didn't load completely. Restart the game. If this keeps happening, reinstall FlareUI."], true)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    -- next frame: after every file's own login code, /fui's included
    C_Timer.After(0, function()
        if FilesLoaded() then return end
        ShowMessage()
        SLASH_FLAREUI1 = "/flareui"
        SLASH_FLAREUI2 = "/fui"
        SlashCmdList.FLAREUI = ShowMessage
    end)
end)
