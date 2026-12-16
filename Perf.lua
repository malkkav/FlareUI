local ADDON_NAME, ns = ...

--------------------------------------------------
-- PERF (/fui perf)
-- Measures FlareUI with Blizzard's addon profiler (C_AddOnProfiler, always on in the client), so the
-- performance work can be ranked on real numbers and each fix shown to help.
--   /fui perf              a snapshot in chat
--   /fui perf start [name] start recording a scenario (city, dummy, dungeon, raid...)
--   /fui perf stop         stop and save it
--   /fui perf report       every saved recording in a window, ready to copy
--   /fui perf clear        forget the saved recordings
--   /fui perf trace        start / stop a trace (PerfTrace.lua; needs the trace build)
--   /fui perf profile ...  which FlareUI functions take the time (section 4: start, stop, report, login)
-- A recording samples twice a second: the profiler's average over the last 60 frames for FlareUI, all
-- addons and the whole game, plus FPS, split by combat. Spikes come from the profiler's own counters
-- (frames over 1/5/10/50/100 ms), read at start and stop. Memory is read only out of combat, because
-- refreshing it walks every addon (reported to hitch). Nothing runs until a command is typed.
-- Plain English on purpose: the output is for pasting into a bug report, not for reading in game.
--------------------------------------------------

local Perf = {}
ns.Perf = Perf

local MAX_RUNS = 30
local SAMPLE_EVERY = 0.5

local P = C_AddOnProfiler
local M = Enum and Enum.AddOnProfilerMetric

local function Say(text) print("|cff00ccffFlareUI perf:|r " .. text) end

local function Available()
    return P and M and P.IsEnabled and P.IsEnabled()
end

local function Addon(metric) return P.GetAddOnMetric(ADDON_NAME, metric) or 0 end
local function Overall(metric) return P.GetOverallMetric(metric) or 0 end
local function Game(metric) return P.GetApplicationMetric(metric) or 0 end

-- frames over 1, 5, 10, 50, 100, 500 and 1000 ms (the last two: long freezes)
Perf.SPIKE_LIMITS = { 1, 5, 10, 50, 100, 500, 1000 }
local function SpikeCounts()
    local counts = {}
    for i, limit in ipairs(Perf.SPIKE_LIMITS) do
        local metric = M["CountTimeOver" .. limit .. "Ms"]
        counts[i] = metric and Addon(metric) or 0
    end
    return counts
end

-- FlareUI's share as the game's AddOns list shows it: of the game's time, less the other addons'
function Perf.ListShare(addon, all, game)
    local base = game - all + addon
    return base > 0 and (addon / base * 100) or 0
end

-- KB, or nil in combat (UpdateAddOnMemoryUsage walks every addon)
local function MemoryKB()
    if InCombatLockdown() then return nil end
    UpdateAddOnMemoryUsage()
    return GetAddOnMemoryUsage(ADDON_NAME)
end

-- The same test Core runs at login, so the list matches what this session started
local function ModulesOn()
    local profile = ns.db and ns.db.profile
    local names = {}
    for name, module in pairs(ns.modules) do
        local on = true
        if module.ShouldLoad then
            local ok, result = pcall(module.ShouldLoad, module)
            on = ok and result and true or false
        end
        local moduleDB = profile and profile[name:lower()]
        if moduleDB and moduleDB.enabled == false then on = false end
        if on then names[#names + 1] = name end
    end
    table.sort(names)
    return names
end

local function Runs()
    local global = ns.db and ns.db.global
    if not global then return nil end
    global.perfRuns = global.perfRuns or {}
    return global.perfRuns
end

--------------------------------------------------
-- 1. SNAPSHOT
--------------------------------------------------
local function PrintSnapshot()
    local recent, all, game = Addon(M.RecentAverageTime), Overall(M.RecentAverageTime), Game(M.RecentAverageTime)
    local share = all > 0 and (recent / all * 100) or 0
    Say(("FlareUI %.3f ms per frame (last 60 frames): %.1f%% in the AddOns list, %.0f%% of all addons (%.3f ms). Whole game %.2f ms, %.0f FPS.")
        :format(recent, Perf.ListShare(recent, all, game), share, all, game, GetFramerate()))
    Say(("This session: FlareUI average %.3f ms, worst frame %.1f ms (loading screens included)."):format(Addon(M.SessionAverageTime), Addon(M.PeakTime)))
    local kb = MemoryKB()
    if kb then Say(("FlareUI memory %.1f MB."):format(kb / 1024)) end
    Say("|cffffff00/fui perf start <name>|r to record a scenario, |cffffff00stop|r, |cffffff00report|r, |cffffff00clear|r.")
end

--------------------------------------------------
-- 2. RECORDING
--------------------------------------------------
local active   -- the recording in progress, or nil
local events = CreateFrame("Frame")

local function NewSide() return { n = 0, addon = 0, addonMax = 0, all = 0, game = 0, fps = 0, fpsMin = math.huge } end

local function Sample()
    local run = active
    if not run then return end
    local side = InCombatLockdown() and run.combat or run.calm
    local recent = Addon(M.RecentAverageTime)
    local fps = GetFramerate()
    side.n = side.n + 1
    side.addon = side.addon + recent
    if recent > side.addonMax then side.addonMax = recent end
    side.all = side.all + Overall(M.RecentAverageTime)
    side.game = side.game + Game(M.RecentAverageTime)
    side.fps = side.fps + fps
    if fps < side.fpsMin then side.fpsMin = fps end
    local group = GetNumGroupMembers()
    if group > run.group then run.group = group end
end

-- Boss fights: the profiler keeps its own average for the encounter, read when it ends
events:SetScript("OnEvent", function(_, event, _, encounterName)
    if not active then return end
    if event == "ENCOUNTER_START" then
        active.encounterName = encounterName
    elseif event == "ENCOUNTER_END" then
        active.encounters[#active.encounters + 1] = {
            name = active.encounterName or encounterName or "?",
            addon = Addon(M.EncounterAverageTime),
            all = Overall(M.EncounterAverageTime),
        }
    end
end)

local function Start(label)
    if active then Say("Already recording \"" .. active.label .. "\". Type |cffffff00/fui perf stop|r first.") return end
    local runs = Runs()
    if not runs then Say("Settings aren't loaded yet.") return end
    if label == "" then label = "run " .. (#runs + 1) end
    local _, instanceType = IsInInstance()
    active = {
        label = label,
        started = GetTime(),
        date = date("%Y-%m-%d %H:%M"),
        instance = instanceType or "none",
        group = GetNumGroupMembers(),
        spikes = SpikeCounts(),
        peak = Addon(M.PeakTime),
        memStart = MemoryKB(),
        calm = NewSide(),
        combat = NewSide(),
        encounters = {},
    }
    active.ticker = C_Timer.NewTicker(SAMPLE_EVERY, Sample)
    events:RegisterEvent("ENCOUNTER_START")
    events:RegisterEvent("ENCOUNTER_END")
    Say("Recording \"" .. label .. "\". Play normally, then type |cffffff00/fui perf stop|r. A reload ends it unsaved.")
end

local function Finish(side)
    if side.n == 0 then return nil end
    return {
        n = side.n,
        addon = side.addon / side.n, addonMax = side.addonMax,
        all = side.all / side.n, game = side.game / side.n,
        fps = side.fps / side.n, fpsMin = side.fpsMin,
    }
end

local function Stop()
    local run = active
    if not run then Say("Nothing is recording. Type |cffffff00/fui perf start <name>|r.") return end
    active = nil
    run.ticker:Cancel()
    events:UnregisterAllEvents()

    local spikes = SpikeCounts()
    for i = 1, #spikes do spikes[i] = spikes[i] - (run.spikes[i] or 0) end
    local peak = Addon(M.PeakTime)
    local _, class = UnitClass("player")
    local saved = {
        label = run.label,
        date = run.date,
        seconds = math.floor(GetTime() - run.started + 0.5),
        version = C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?",
        build = (select(2, GetBuildInfo())),
        class = class,
        instance = run.instance,
        group = run.group,
        calm = Finish(run.calm),
        combat = Finish(run.combat),
        spikes = spikes,
        newPeak = peak > run.peak and peak or nil,
        memStart = run.memStart,
        memEnd = MemoryKB(),
        encounters = #run.encounters > 0 and run.encounters or nil,
        modules = table.concat(ModulesOn(), ", "),
    }
    local runs = Runs()
    runs[#runs + 1] = saved
    while #runs > MAX_RUNS do table.remove(runs, 1) end
    Say(("Saved \"%s\" (%d s). Type |cffffff00/fui perf report|r to copy every recording."):format(saved.label, saved.seconds))
end

--------------------------------------------------
-- 3. REPORT
--------------------------------------------------
local function SideLine(name, s)
    if not s then return nil end
    return ("  %s (%d samples): FlareUI avg %.3f ms, highest 60-frame average %.3f | all addons %.3f | game %.2f ms | FPS avg %.0f, low %.0f")
        :format(name, s.n, s.addon, s.addonMax, s.all, s.game, s.fps, s.fpsMin)
end

local function RunText(i, r)
    local lines = {}
    local function Add(text) if text then lines[#lines + 1] = text end end
    Add(("#%d \"%s\" | %s | %d s | FlareUI %s | build %s | %s | %s | group %d")
        :format(i, r.label, r.date, r.seconds, r.version, tostring(r.build), r.class or "?", r.instance, r.group))
    Add(SideLine("out of combat", r.calm))
    Add(SideLine("in combat", r.combat))
    -- (recordings made before the 500 and 1000 ms counters have five)
    local limits = {}
    for i = 1, #r.spikes do limits[i] = Perf.SPIKE_LIMITS[i] end
    Add(("  FlareUI frames over %s ms: %s"):format(table.concat(limits, "/"), table.concat(r.spikes, "/")))
    if r.newPeak then Add(("  new worst FlareUI frame: %.1f ms"):format(r.newPeak)) end
    if r.memStart or r.memEnd then
        local function MB(kb) return kb and ("%.1f MB"):format(kb / 1024) or "in combat" end
        Add(("  FlareUI memory: %s -> %s"):format(MB(r.memStart), MB(r.memEnd)))
    end
    for _, e in ipairs(r.encounters or {}) do
        Add(("  encounter %s: FlareUI avg %.3f ms | all addons %.3f ms"):format(e.name, e.addon, e.all))
    end
    Add("  modules on: " .. r.modules)
    return table.concat(lines, "\n")
end

local reportFrame
-- A read-only window with text to copy (the perf report, the error log)
function Perf.ShowText(titleText, text)
    local f = reportFrame
    if not f then
        local LSM = LibStub("LibSharedMedia-3.0")
        f = CreateFrame("Frame", "FlareUI_PerfReport", UIParent, "BackdropTemplate")
        f:SetSize(720, 440)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = LSM:Fetch("border", "Blizzard Tooltip"),
                        edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0, 0, 0, 0.95)
        f:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)

        local title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        title:SetPoint("TOPLEFT", 14, -12)
        f.title = title
        local note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        note:SetPoint("BOTTOMLEFT", 14, 10)
        note:SetText("Ctrl+C to copy, then paste it to the developer.")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        close:SetScript("OnClick", function() f:Hide() end)   -- (the template's own is refused in a fight)

        local scroll = CreateFrame("ScrollFrame", nil, f)
        scroll:SetPoint("TOPLEFT", 14, -34)
        scroll:SetPoint("BOTTOMRIGHT", -24, 28)
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetMaxLetters(0)
        box:SetFontObject("ChatFontNormal")
        box:SetWidth(720 - 14 - 24)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        -- read-only: typing puts the text back
        box:SetScript("OnTextChanged", function(self, userInput)
            if not userInput then return end
            self:SetText(f.text or "")
            self:HighlightText()
        end)
        scroll:SetScrollChild(box)
        f.box = box
        if ns.SettingsPanel and ns.SettingsPanel.AttachScrollLine then ns.SettingsPanel.AttachScrollLine(scroll, f) end

        f:SetScript("OnHide", function() box:ClearFocus() end)
        tinsert(UISpecialFrames, "FlareUI_PerfReport")
        reportFrame = f
    end
    f.title:SetText(titleText)
    f.text = text
    f.box:SetText(text)
    f:Show()
    f:Raise()
    f.box:SetFocus()
    f.box:HighlightText()
end

local function ShowReport()
    local runs = Runs()
    if not runs or #runs == 0 then Say("No recordings yet. Type |cffffff00/fui perf start <name>|r.") return end
    local parts = { ("FlareUI perf report, %d recording(s)"):format(#runs) }
    for i, r in ipairs(runs) do parts[#parts + 1] = RunText(i, r) end
    Perf.ShowText("FlareUI perf report", table.concat(parts, "\n\n"))
end

--------------------------------------------------
-- 4. FUNCTION PROFILE (/fui perf profile start | stop | report | login)
-- Blizzard's profiler gives one number for the whole addon; this says which of FlareUI's functions it
-- went to. Off, nothing of it exists in the game: no wrapper, no frame script, no event. Started, the
-- functions on FlareUI's own tables (ns.Nameplates, ns.RaidFrames, ns.OwnBars... and ns itself) are
-- swapped for a wrapper that times and counts each call; stopped, every slot still holding a wrapper
-- gets its own function back, the very same one.
--   * Own time: the time inside a function less the wrapped functions it called, so nested calls are
--     never counted twice; "with" time includes them. Only top-level calls add to the totals.
--   * Also timed: OnEvent / OnUpdate of FlareUI's own event frames found on those tables (plain,
--     parentless, unprotected frames with no name or a FlareUI name), LibActionButton's event frame,
--     and the event callbacks FlareUI's tables registered with AceEvent and LibActionButton.
--   * Never touched: Blizzard's tables, globals and frames, secure or protected frames, buttons, any
--     frame with a parent. Every function swapped is FlareUI's own code (or the library's, run by
--     FlareUI), so whoever calls it runs the same insecure code as before plus the bookkeeping: no
--     new taint. Arguments go through untouched (secret values are never read); the event name on
--     OnEvent is always a plain string.
--   * Not seen: local functions called directly (their time is their caller's own time), hooks,
--     tooltip post-calls, timers and scripts handed to the game before the start ("login" starts
--     before the modules do, so most of those are seen then), scripts on unit frames, plates, tiles
--     and buttons. The report lists this and compares its total with Blizzard's profiler.
-- The clock is GetTimePreciseSec: debugprofilestart (any addon may call it) resets debugprofilestop.
--------------------------------------------------
do
    local Prof = { TOP = 25, SLOW = 10, MAX_LEVEL = 3, FRAME_PARTS = 6 }
    Perf.Profile = Prof

    -- ns tables left alone: this file's, the error and taint tools', the saved settings, panel pages
    Prof.SKIP = {
        Perf = true, T = true, L = true, db = true, modules = true, Copy = true, ErrorCatch = true,
        BlockedLog = true, TaintWatch = true, SettingsLog = true, BarLog = true, SayLog = true, Dialogs = true,
        Settings = true, SettingsPanel = true, SettingsPreview = true, WhatsNew = true, ColorPicker = true,
        RadialEditorEmbed = true,
    }
    -- library frames worth timing (FlareUI's own bars run on LibActionButton)
    Prof.LIB_FRAMES = { { lib = "LibActionButton-1.0", field = "eventFrame", label = "LibActionButton.eventFrame" } }

    local profiling = false
    local now                       -- the clock, in ms (chosen at the start)
    local depth, child = 0, {}      -- open wrapped calls; per level, the time of the wrapped calls inside
    local fight = false
    local statOf = setmetatable({}, { __mode = "k" })         -- function (or key) -> its numbers, kept across runs
    local owned = setmetatable({}, { __mode = "k" })          -- every wrapper made here
    local wrapperOf = setmetatable({}, { __mode = "kv" })     -- function -> its wrapper (one per function)
    local eventWrapperOf = setmetatable({}, { __mode = "kv" })
    local installs = {}             -- { t, key, fn, w } or { frame, key, fn, w }: what stop puts back
    local eventStats = {}
    local run                       -- the run in progress or the last one
    local frameMS, frameTop, frameTopMS = 0, nil, 0
    local frameEvents, frameEventN = {}, 0
    local frameBy = {}              -- this frame's top-level calls: stat -> ms (a slow frame lists its biggest)
    local function ClearFrameBy() for k in pairs(frameBy) do frameBy[k] = nil end end
    local driver

    local function Stat(key, label)
        local s = statOf[key]
        if not s then
            s = { label = label, calls = 0, own = 0, with = 0, fight = 0, worst = 0 }
            statOf[key] = s
        end
        return s
    end

    local function Leave(stat, event, d, t0, ...)
        local with = now() - t0
        if with < 0 then with = 0 end
        local own = with - child[d]
        if own < 0 then own = 0 end
        depth = d - 1
        stat.calls = stat.calls + 1
        stat.own = stat.own + own
        stat.with = stat.with + with
        if fight then stat.fight = stat.fight + own end
        if with > stat.worst then stat.worst = with end
        local ev = event and eventStats[event]
        if event and not ev then
            ev = { name = event, calls = 0, ms = 0 }
            eventStats[event] = ev
        end
        if ev then ev.calls = ev.calls + 1 end
        if d > 1 then
            child[d - 1] = child[d - 1] + with
        else
            -- a top-level call: FlareUI's own total, this frame's, and the event that brought it
            run.top = run.top + with
            if fight then run.topFight = run.topFight + with end
            frameMS = frameMS + with
            if with > frameTopMS then frameTop, frameTopMS = stat, with end
            frameBy[stat] = (frameBy[stat] or 0) + with
            if ev then
                ev.ms = ev.ms + with
                if frameEventN < 6 then
                    local seen = false
                    for i = 1, frameEventN do if frameEvents[i] == event then seen = true break end end
                    if not seen then frameEventN = frameEventN + 1 frameEvents[frameEventN] = event end
                end
            end
        end
        return ...
    end

    -- (a call that errors never leaves: the next one out of its caller, or the next frame, sets the level back)
    local function Plain(stat, fn)
        return function(...)
            if not profiling then return fn(...) end
            local d = depth + 1
            depth = d
            child[d] = 0
            local t0 = now()
            return Leave(stat, nil, d, t0, fn(...))
        end
    end
    -- a frame's OnEvent: counted per event too
    local function OnEvent(stat, fn)
        return function(self, event, ...)
            if not profiling then return fn(self, event, ...) end
            local d = depth + 1
            depth = d
            child[d] = 0
            local t0 = now()
            return Leave(stat, type(event) == "string" and event or nil, d, t0, fn(self, event, ...))
        end
    end
    -- a library callback registered for one event
    local function Callback(stat, event, fn)
        return function(...)
            if not profiling then return fn(...) end
            local d = depth + 1
            depth = d
            child[d] = 0
            local t0 = now()
            return Leave(stat, event, d, t0, fn(...))
        end
    end

    local function IsFrame(v) return type(rawget(v, 0)) == "userdata" end

    -- FlareUI's own event frames only: plain, parentless, unprotected, no name or a FlareUI one
    function Prof.OwnFrame(f)
        if not (f.IsProtected and f.IsForbidden and f.GetParent and f.GetObjectType) then return false end
        if f:IsForbidden() or f:IsProtected() then return false end
        if f:GetObjectType() ~= "Frame" or f:GetParent() ~= nil then return false end
        local name = f:GetName()
        return name == nil or (type(name) == "string" and name:find("^FlareUI") ~= nil)
    end

    local function Libraries()
        local stub = type(LibStub) == "table" and rawget(LibStub, "libs")
        return type(stub) == "table" and stub or {}
    end

    local function WrapSlot(t, key, fn, label)
        local w = wrapperOf[fn]
        if not w then
            w = Plain(Stat(fn, label), fn)
            wrapperOf[fn], owned[w] = w, true
        end
        rawset(t, key, w)
        installs[#installs + 1] = { t = t, key = key, fn = fn, w = w }
        run.functions = run.functions + 1
    end

    local function WrapScript(frame, script, label)
        local fn = frame:GetScript(script)
        if type(fn) ~= "function" or owned[fn] then return end
        local cache = script == "OnEvent" and eventWrapperOf or wrapperOf
        local w = cache[fn]
        if not w then
            local stat = Stat(fn, label .. ":" .. script)
            w = script == "OnEvent" and OnEvent(stat, fn) or Plain(stat, fn)
            cache[fn], owned[w] = w, true
        end
        frame:SetScript(script, w)
        installs[#installs + 1] = { frame = frame, key = script, fn = fn, w = w }
        run.scripts = run.scripts + 1
    end

    -- a table's functions, its frames, and its sub-tables named like namespaces (Capitalised keys);
    -- lower-case keys hold data (plates, tiles, caches) and are left alone
    local function Walk(t, name, level, ctx)
        if ctx.seen[t] or ctx.libs[t] or t == _G then return end
        ctx.seen[t], ctx.owners[t] = true, name
        local keys = {}
        for k in pairs(t) do if type(k) == "string" then keys[#keys + 1] = k end end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local v = rawget(t, k)
            if type(v) == "function" then
                if not owned[v] and not ctx.libFns[v] and _G[k] ~= v then WrapSlot(t, k, v, name .. "." .. k) end
            elseif type(v) == "table" then
                if IsFrame(v) then
                    ctx.frames[#ctx.frames + 1] = { frame = v, label = name .. "." .. k }
                elseif level < Prof.MAX_LEVEL and k:find("^%u") and not Prof.SKIP[k] then
                    Walk(v, name .. "." .. k, level + 1, ctx)
                end
            end
        end
    end

    -- Everything there is to wrap now; run again, it only adds what is new
    local function Install()
        local libs = Libraries()
        local ctx = { seen = {}, owners = {}, frames = {}, libs = {}, libFns = {} }
        for _, lib in pairs(libs) do
            if type(lib) == "table" then
                ctx.libs[lib] = true
                for _, v in pairs(lib) do if type(v) == "function" then ctx.libFns[v] = true end end
            end
        end
        ctx.seen[ns] = true
        local keys = {}
        for k in pairs(ns) do if type(k) == "string" and not Prof.SKIP[k] then keys[#keys + 1] = k end end
        table.sort(keys)
        for _, k in ipairs(keys) do
            local v = rawget(ns, k)
            if type(v) == "function" then
                if not owned[v] and not ctx.libFns[v] and _G[k] ~= v then WrapSlot(ns, k, v, "ns." .. k) end
            elseif type(v) == "table" and k:find("^%u") and not IsFrame(v) then
                Walk(v, k, 1, ctx)
            end
        end
        local names = {}
        for name in pairs(ns.modules or {}) do names[#names + 1] = name end
        table.sort(names)
        for _, name in ipairs(names) do
            local module = ns.modules[name]
            if type(module) == "table" and not IsFrame(module) then Walk(module, name, 1, ctx) end
        end
        for _, f in ipairs(ctx.frames) do
            if not ctx.seen[f.frame] and Prof.OwnFrame(f.frame) then
                ctx.seen[f.frame] = true
                WrapScript(f.frame, "OnEvent", f.label)
                WrapScript(f.frame, "OnUpdate", f.label)
            end
        end
        for _, spec in ipairs(Prof.LIB_FRAMES) do
            local lib = libs[spec.lib]
            local frame = type(lib) == "table" and rawget(lib, spec.field)
            if type(frame) == "table" and IsFrame(frame) and Prof.OwnFrame(frame) and not ctx.seen[frame] then
                ctx.seen[frame] = true
                WrapScript(frame, "OnEvent", spec.label)
                WrapScript(frame, "OnUpdate", spec.label)
            end
        end
        -- event callbacks FlareUI's tables registered with a library (AceEvent's events and messages,
        -- LibActionButton's button updates): CallbackHandler registries only
        for _, lib in pairs(libs) do
            for _, field in ipairs({ "events", "messages", "callbacks" }) do
                local reg = type(lib) == "table" and rawget(lib, field)
                local byEvent = type(reg) == "table" and type(rawget(reg, "Fire")) == "function" and rawget(reg, "events")
                if type(byEvent) == "table" then
                    for event, list in pairs(byEvent) do
                        if type(event) == "string" and type(list) == "table" then
                            for obj, fn in pairs(list) do
                                local owner = ctx.owners[obj]
                                if owner and type(fn) == "function" and not owned[fn] then
                                    local w = Callback(Stat(owner .. " " .. event, owner .. " on " .. event), event, fn)
                                    owned[w] = true
                                    list[obj] = w
                                    installs[#installs + 1] = { t = list, key = obj, fn = fn, w = w }
                                    run.callbacks = run.callbacks + 1
                                end
                            end
                        end
                    end
                end
            end
        end
        run.tables = 0
        for _ in pairs(ctx.owners) do run.tables = run.tables + 1 end
    end
    Prof.Install = Install

    -- Every slot that still holds its wrapper gets its function back; a slot FlareUI has set again
    -- since keeps the new value (its wrapper only passes calls on). Returns how many were left.
    local function Restore()
        local left = 0
        for i = #installs, 1, -1 do
            local x = installs[i]
            if x.frame then
                if x.frame:GetScript(x.key) == x.w then x.frame:SetScript(x.key, x.fn) else left = left + 1 end
            elseif rawget(x.t, x.key) == x.w then
                rawset(x.t, x.key, x.fn)
            else
                left = left + 1
            end
            installs[i] = nil
        end
        return left
    end

    local function KeepSlowFrame()
        local slow = run.slow
        if #slow >= Prof.SLOW and frameMS <= slow[#slow].ms then return end
        local parts = {}
        for stat, ms in pairs(frameBy) do parts[#parts + 1] = { stat.label, ms } end
        table.sort(parts, function(a, b) return a[2] > b[2] end)
        local most = {}
        for i = 1, math.min(Prof.FRAME_PARTS, #parts) do most[i] = ("%s %.2f"):format(parts[i][1], parts[i][2]) end
        slow[#slow + 1] = {
            parts = table.concat(most, ", "),
            at = GetTime() - run.started, ms = frameMS, fight = fight,
            top = frameTop and frameTop.label or "?", topMS = frameTopMS,
            events = table.concat(frameEvents, ", ", 1, frameEventN),
        }
        table.sort(slow, function(a, b) return a.ms > b.ms end)
        while #slow > Prof.SLOW do slow[#slow] = nil end
    end

    -- once a frame while running: the frame's total closes, Blizzard's number for the frame is added
    local function OnFrame()
        local r = run
        r.frames = r.frames + 1
        if r.lastMetric then r.game = r.game + (P.GetAddOnMetric(ADDON_NAME, r.lastMetric) or 0) end
        if frameMS > 0 then KeepSlowFrame() end
        frameMS, frameTop, frameTopMS, frameEventN = 0, nil, 0, 0
        ClearFrameBy()
        depth = 0
    end
    Prof.OnFrame = OnFrame

    -- What one timed call costs on its own, measured on this machine at the start
    local function Calibrate()
        local s = { calls = 0, own = 0, with = 0, fight = 0, worst = 0 }
        local w = Plain(s, function() end)
        local saved = run
        run = { top = 0, topFight = 0 }
        local t0 = now()
        for _ = 1, 1000 do w() end
        local cost = (now() - t0) / 1000
        run = saved
        frameMS, frameTop, frameTopMS, frameEventN = 0, nil, 0, 0
        ClearFrameBy()
        return cost > 0 and cost or 0
    end

    function Prof.Running() return profiling end

    function Prof.Start(atLogin)
        if profiling then Say("The function profile is already running. Type |cffffff00/fui perf profile stop|r.") return end
        if GetTimePreciseSec then
            now = function() return GetTimePreciseSec() * 1000 end
        else
            now = debugprofilestop
        end
        for _, s in pairs(statOf) do s.calls, s.own, s.with, s.fight, s.worst = 0, 0, 0, 0, 0 end
        wipe(eventStats)
        depth, fight = 0, InCombatLockdown() and true or false
        run = {
            started = GetTime(), date = date("%Y-%m-%d %H:%M"), atLogin = atLogin and true or false,
            frames = 0, top = 0, topFight = 0, game = 0, slow = {},
            functions = 0, scripts = 0, callbacks = 0, tables = 0,
            lastMetric = Available() and M.LastTime or nil,
        }
        profiling = true
        run.callCost = Calibrate()
        Install()
        if not driver then driver = CreateFrame("Frame") end
        driver:SetScript("OnEvent", function(_, event)
            if event == "PLAYER_REGEN_DISABLED" then fight = true
            elseif event == "PLAYER_REGEN_ENABLED" then fight = false
            elseif event == "PLAYER_ENTERING_WORLD" then
                -- (started before the modules: what they added while starting is wrapped now)
                driver:UnregisterEvent(event)
                if profiling then Install() end
            end
        end)
        driver:RegisterEvent("PLAYER_REGEN_DISABLED")
        driver:RegisterEvent("PLAYER_REGEN_ENABLED")
        if atLogin then driver:RegisterEvent("PLAYER_ENTERING_WORLD") end
        driver:SetScript("OnUpdate", OnFrame)
        Say(("Function profile running: %d functions, %d frame scripts, %d event callbacks. Do what is slow, then type |cffffff00/fui perf profile stop|r.")
            :format(run.functions, run.scripts, run.callbacks))
    end

    local function Line(s)
        return ("  %s | %d | %.2f | %.2f | %.2f | %.3f | %.2f"):format(s.label, s.calls, s.own, s.with, s.fight,
            s.with / math.max(1, s.calls), s.worst)
    end

    function Prof.Report()
        local r = run
        if not r then return nil end
        local lines = {}
        local function Add(text) lines[#lines + 1] = text end
        local secs = math.max(1, math.floor(((r.stopped or GetTime()) - r.started) + 0.5))
        local calls = 0
        local list = {}
        for _, s in pairs(statOf) do
            if s.calls > 0 then list[#list + 1] = s calls = calls + s.calls end
        end
        table.sort(list, function(a, b)
            if a.own ~= b.own then return a.own > b.own end
            return a.label < b.label
        end)
        Add(("FlareUI function profile | %s | %d s | %d frames | FlareUI %s | build %s%s%s")
            :format(r.date, secs, r.frames, C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "?",
                tostring((select(2, GetBuildInfo()))), r.atLogin and " | started at login" or "",
                r.stopped and "" or " | still running"))
        Add(("Timed: %d functions in %d tables, %d frame scripts, %d event callbacks."):format(r.functions, r.tables, r.scripts, r.callbacks))
        Add(("Seen: %.1f ms of FlareUI work in timed calls (%.3f ms per frame), %.1f ms of it in a fight."):format(
            r.top, r.top / math.max(1, r.frames), r.topFight))
        if r.lastMetric and r.game > 0 then
            Add(("Blizzard's profiler counted %.1f ms for FlareUI (its libraries included) over the same frames: the timed calls saw about %.0f%% of it.")
                :format(r.game, math.min(999, r.top / r.game * 100)))
        end
        Add(("%d calls timed; each adds about %.2f microseconds of its own (measured at the start), so about %.1f ms of the time above is the profile's.")
            :format(calls, r.callCost * 1000, calls * r.callCost))
        if r.left and r.left > 0 then
            Add(("%d places were set again by FlareUI while it ran and keep a wrapper that only passes calls on, until the next /reload."):format(r.left))
        end
        if r.atLogin then
            Add("Started before the modules: handlers they gave the game keep a wrapper that only passes calls on, until the next /reload.")
        end
        Add("")
        Add(("TOP %d BY OWN TIME (own = inside the function, less the timed functions it called; with = including them)"):format(Prof.TOP))
        Add("  name | calls | own ms | with ms | own ms in a fight | average ms | worst call ms")
        for i = 1, math.min(Prof.TOP, #list) do Add(Line(list[i])) end
        if #list == 0 then Add("  nothing was called") end
        Add("")
        Add("EVENTS (event | handler calls | ms in top-level handlers)")
        local evs = {}
        for _, e in pairs(eventStats) do evs[#evs + 1] = e end
        table.sort(evs, function(a, b)
            if a.ms ~= b.ms then return a.ms > b.ms end
            return a.name < b.name
        end)
        for i = 1, math.min(15, #evs) do Add(("  %s | %d | %.2f"):format(evs[i].name, evs[i].calls, evs[i].ms)) end
        if #evs == 0 then Add("  none") end
        Add("")
        Add("SLOWEST FRAMES (s after the start | ms in timed calls | biggest call | events that frame)")
        for _, f in ipairs(r.slow) do
            Add(("  %.1f%s | %.2f | %s (%.2f ms) | %s"):format(f.at, f.fight and " (fight)" or "", f.ms, f.top, f.topMS,
                f.events ~= "" and f.events or "-"))
            if f.parts and f.parts ~= "" then Add("      most: " .. f.parts) end
        end
        if #r.slow == 0 then Add("  none") end
        Add("")
        Add("NOT SEEN (their time is the own time of the timed call that runs them, or missing)")
        Add("  - local functions a file calls directly")
        Add("  - hooks (hooksecurefunc, HookScript), tooltip post-calls, timers and scripts given to the game before the start; /fui perf profile login sees most of them")
        Add("  - scripts on unit frames, nameplates, raid tiles and buttons; secure and protected frames; Blizzard's frames and tables (never touched)")
        Add("  - the game's own work a call asks for (SetPoint, SetFont, textures) is in that call's own time; work the game does later (layout, drawing) is in neither count")
        Add("  - a garbage collection step lands in whichever call is running")
        return table.concat(lines, "\n")
    end

    function Prof.Stop()
        if not profiling then Say("No function profile is running. Type |cffffff00/fui perf profile start|r.") return end
        profiling = false
        driver:SetScript("OnUpdate", nil)
        driver:SetScript("OnEvent", nil)
        driver:UnregisterAllEvents()
        run.left = Restore()
        run.stopped = GetTime()
        depth = 0
        local text = Prof.Report()
        local global = ns.db and ns.db.global
        if global then global.perfProfile = text end
        Say("Stopped; every function is back. Type |cffffff00/fui perf profile report|r to copy the results.")
    end

    function Prof.Command(args)
        local word = ((args or ""):match("^%s*(%S*)") or ""):lower()
        if word == "start" then
            Prof.Start(false)
        elseif word == "stop" then
            Prof.Stop()
        elseif word == "report" then
            local text = Prof.Report() or (ns.db and ns.db.global and ns.db.global.perfProfile)
            if not text then Say("No function profile yet. Type |cffffff00/fui perf profile start|r.") return end
            Perf.ShowText("FlareUI function profile", text)
        elseif word == "login" then
            local global = ns.db and ns.db.global
            if not global then Say("Settings aren't loaded yet.") return end
            global.perfProfileAtLogin = true
            Say("The function profile starts at the next /reload, before FlareUI's modules start. Type |cffffff00/reload|r, do what is slow, then |cffffff00/fui perf profile stop|r.")
        else
            Say(profiling and "The function profile is running: |cffffff00/fui perf profile stop|r, then |cffffff00report|r."
                or "|cffffff00/fui perf profile start|r, |cffffff00stop|r, |cffffff00report|r, or |cffffff00login|r (starts at the next /reload).")
        end
    end

    -- "login": started as FlareUI finishes loading, before the modules start (PLAYER_LOGIN). Once only.
    local loader = CreateFrame("Frame")
    loader:RegisterEvent("ADDON_LOADED")
    loader:SetScript("OnEvent", function(self, _, name)
        if name ~= ADDON_NAME then return end
        self:UnregisterEvent("ADDON_LOADED")
        self:SetScript("OnEvent", nil)
        local sv = _G.FlareUI2_DB
        local global = type(sv) == "table" and type(sv.global) == "table" and sv.global
        if global and global.perfProfileAtLogin then
            global.perfProfileAtLogin = nil
            Prof.Start(true)
        end
    end)
end

--------------------------------------------------
-- 4b. AURA CONTAINER TEST (12-16): does a Blizzard aura container made now, long after login, show auras? FlareUI
-- builds every nameplate's aura rows and every raid tile's at login, on an old finding that ones made later never
-- show; other addons make them later. /fui perf auras, with a target that has buffs or debuffs: a row of its auras
-- at the top of the screen for 20 s, a line in chat, and the result saved (auraTests) for the developer.
--------------------------------------------------
Perf.AURA_TEST_SECONDS = 20
Perf.loginAt = GetTime()   -- (the file loads at login: "how long after login" in the result)
function Perf.AuraTest()
    if not UnitExists("target") then Say("Target something with buffs or debuffs first, then type |cffffff00/fui perf auras|r again.") return end
    local result = { at = date("%Y-%m-%d %H:%M:%S"), fight = InCombatLockdown() and true or false, since = math.floor(GetTime() - (Perf.loginAt or 0)),
        made = false, groups = 0, buttons = 0, shown = 0 }
    local holder = CreateFrame("Frame", nil, UIParent)
    holder:SetSize(1, 1)
    holder:SetPoint("TOP", UIParent, "TOP", 0, -140)
    holder:SetFrameStrata("HIGH")
    local ok, container = pcall(CreateFrame, "AuraContainer", nil, holder, "CustomAuraContainerTemplate")
    local buttons = {}
    if ok and container then
        result.made = true
        pcall(container.SetEditModePreviewEnabled, container, false)
        if ns.AuraPolicy and ns.AuraPolicy.ApplyPolicy then pcall(ns.AuraPolicy.ApplyPolicy, container, "none") end
        container:SetPoint("TOP", holder, "TOP")
        for index, filter in ipairs({ "HELPFUL", "HARMFUL" }) do
            local key = "flareTest" .. index
            local added, err = pcall(container.AddAuraGroup, container, key, filter, {
                maxFrameCount = 8,
                -- (Blizzard's aura button is empty: no size, no icon. Styled as FlareUI's unit frames style theirs, or it
                -- shows nothing even when it works: the first version of this test, 12-16)
                initializeFrame = function(button)
                    buttons[#buttons + 1] = button
                    local kit = ns.UnitFrames and ns.UnitFrames.Kit
                    if kit and kit.InitAuraButton then
                        local styled, err = pcall(kit.InitAuraButton, button, 32, filter == "HARMFUL", "target", nil, false)
                        if not styled then result.err = result.err or tostring(err) end
                    else
                        result.err = result.err or "Unit Frames are off: the icons can't be drawn"
                    end
                end,
                layout = { elementWidth = 32, elementHeight = 32, elementSpacing = 2, lineSpacing = 2,
                    groupSpacing = 8, groupLineSpacing = 2, layoutIndex = index, forceNewLine = false },
            })
            if added then
                result.groups = result.groups + 1
                pcall(container.SetAuraGroupEnabled, container, key, true)
            else
                result.err = tostring(err)
            end
        end
        local set, err = pcall(container.SetUnit, container, "target")
        if not set then result.err = result.err or tostring(err) end
    else
        result.err = tostring(container)
    end
    C_Timer.After(1, function()
        result.buttons = #buttons
        -- (an aura button's shown state is secret for a unit's auras, and the button forbidden in a fight: counted apart)
        result.secret = 0
        for _, button in ipairs(buttons) do
            -- (in a fight the buttons are forbidden to addon code: even IsVisible errors, 12-16)
            local read, visible = pcall(button.IsVisible, button)
            if not read or not canaccessvalue(visible) then result.secret = result.secret + 1
            elseif visible then result.shown = result.shown + 1 end
        end
        local global = ns.db and ns.db.global
        if global then
            global.auraTests = global.auraTests or {}
            table.insert(global.auraTests, 1, result)
            for i = #global.auraTests, 6, -1 do global.auraTests[i] = nil end
        end
        Say(("Aura test (%s, %d s after login): container %s, %d groups, %d buttons made, %d showing, %d unreadable%s. Do your target's auras show at the top of the screen?")
            :format(result.fight and "in a fight" or "out of a fight", result.since, result.made and "made" or "NOT made",
                result.groups, result.buttons, result.shown, result.secret, result.err and (", error: " .. result.err) or ""))
    end)
    C_Timer.After(Perf.AURA_TEST_SECONDS, function()
        if container then pcall(container.SetUnit, container, "none") end
        holder:Hide()
    end)
end

-- /fui perf timers (developer, 12-16, performance audit B2): how often Blizzard redraws an aura's timer text by
-- default. A fresh binding set to its defaults has the interval every aura button's binding starts with (0 = every
-- frame). Saved as global.timerInterval, and printed.
function Perf.TimerInterval()
    local util = C_DurationUtil
    if not (util and util.CreateDurationTextBinding) then Say("No duration text bindings on this client.") return end
    local ok, binding = pcall(util.CreateDurationTextBinding)
    if not ok or not binding then Say("Couldn't make a duration text binding.") return end
    if binding.SetToDefaults then pcall(binding.SetToDefaults, binding) end
    local read, interval = pcall(binding.GetUpdateInterval, binding)
    if not read or not canaccessvalue(interval) then Say("The timer interval can't be read.") return end
    if ns.db and ns.db.global then ns.db.global.timerInterval = interval end
    Say(("Aura timer text: redrawn every %s by default."):format(
        interval == 0 and "frame" or (tostring(interval) .. " s")))
    return interval
end

--------------------------------------------------
-- 5. COMMAND (from Launcher.lua's /fui)
--------------------------------------------------
function Perf.Command(args)
    local word, rest = (args or ""):match("^%s*(%S*)%s*(.-)%s*$")
    word = word:lower()
    -- (the function profile has its own clock: it doesn't need Blizzard's profiler)
    if word == "profile" then Perf.Profile.Command(rest) return end
    if word == "auras" then Perf.AuraTest() return end
    if word == "timers" then Perf.TimerInterval() return end
    if not Available() then Say("Blizzard's addon profiler isn't available on this client.") return end
    if word == "" then
        PrintSnapshot()
    elseif word == "start" then
        Start(rest)
    elseif word == "stop" then
        Stop()
    elseif word == "report" then
        ShowReport()
    elseif word == "trace" then
        ns.T.Toggle()
    elseif word == "clear" then
        if active then
            active.ticker:Cancel()
            events:UnregisterAllEvents()
            active = nil
        end
        local global = ns.db and ns.db.global
        if global then global.perfRuns = nil end
        Say("Recordings cleared.")
    else
        PrintSnapshot()
    end
end
