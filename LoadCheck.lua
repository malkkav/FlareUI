local _, ns = ...

--------------------------------------------------
-- LOAD CHECK
-- First in the TOC and needs nothing else, so it still runs when other files didn't load.
-- Without the libraries most files stop on their first lines and the errors stay hidden.
--------------------------------------------------
--------------------------------------------------
-- EVERY FLAREUI ERROR INTO THE LOG (/fui errors, Core.lua ns.LogError)
-- Before, the log held only errors from a few wrapped calls and blocked actions: an error in any event
-- handler, hook or file load went to the game's error handler alone, so the log stayed empty (Malkkav
-- 11-30). The game's handler is wrapped here, in the first file, so load errors count too: an error whose
-- text or stack names a FlareUI file is written down, then handed on unchanged (a tail call: the next
-- handler, a bug addon's or Blizzard's, sees the same error and stack). A handler another addon sets
-- later is wrapped the same way. Errors before the saved settings open wait in ns.earlyErrors.
--------------------------------------------------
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

-- the handler in place now, wrapped unless it already is ours
function Errors.Ensure()
    if not (geterrorhandler and seterrorhandler) then return end
    local current = geterrorhandler()
    if Errors.wrapped[current] then return end
    seterrorhandler(Errors.Wrap(current))
end
pcall(Errors.Ensure)
-- another addon's handler set later (a bug addon, as it loads): wrapped after each addon loads and at login.
-- (Forever forbids hooking seterrorhandler: 12-01, that stopped this whole file)
Errors.watch = CreateFrame("Frame")
Errors.watch:RegisterEvent("ADDON_LOADED")
Errors.watch:RegisterEvent("PLAYER_LOGIN")
Errors.watch:SetScript("OnEvent", function() pcall(Errors.Ensure) end)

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
    -- (Shared.lua, 7.1.10: without it Action Bars stops on its first lines)
    return ns.db ~= nil and ns.SettingsPanel ~= nil and ns.profileLayoutLoaded == true and ns.ACTION_BAR_PREFIXES ~= nil
end

local function ShowMessage()
    -- (Locales may be among the files that didn't load)
    local L = ns.L or setmetatable({}, { __index = function(_, key) return key end })
    print("|cffff4040FlareUI:|r " .. L["FlareUI's files didn't load completely. Restart the game. If this keeps happening, reinstall FlareUI."])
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
