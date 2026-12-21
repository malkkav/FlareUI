-- Run from the repository root: luajit tools/tests/perf-minimap.lua
-- The sundial guard (KeepSunPlaced): the whole of Minimap.lua loaded with client doubles and started with
-- Minimap:Init. The guard lives on the map (asleep when it hides), checks on a timer four times a second
-- instead of an OnUpdate, repairs only when the badge moved, repairs on show, and each outside move is
-- repaired once.
local Fixture = dofile("tools/tests/fixtures/settings-ui.lua")
local function noop() end

local function setup(style, edgeIcons)
    local ui = Fixture.new()
    local env = ui.env
    local Widget = getmetatable(env.UIParent)
    function Widget:GetNumChildren() return #self.children end
    function Widget:IsProtected() return self.protected == true end
    function Widget:SetPassThroughButtons(...) self.passThrough = { ... } end
    function Widget:SetMaskTexture(mask) self.mask = mask end
    function Widget:SetIconScale(scale) self.iconScale = scale end
    function Widget:EnableMouseWheel(value) self.wheelEnabled = value end
    -- (as the client: EnableMouse is both channels)
    function Widget:EnableMouse(value) self.mouseEnabled, self.clickEnabled, self.motionEnabled = value, value, value end
    function Widget:SetMouseClickEnabled(value) self.clickEnabled = value end
    function Widget:SetMouseMotionEnabled(value) self.motionEnabled = value end

    local cluster = env.CreateFrame("Frame", "MinimapCluster", env.UIParent)
    local container = env.CreateFrame("Frame", nil, cluster)
    cluster.MinimapContainer = container
    container:SetSize(200, 200)
    local map = env.CreateFrame("Minimap", "Minimap", container)
    map:SetSize(200, 200)
    map:SetMaskTexture("NativeMask")
    map.SetQuestBlobRingScalar = function(self, value) self.questRing = value end
    map.SetTaskBlobRingScalar = function(self, value) self.taskRing = value end
    map.SetArchBlobRingScalar = function(self, value) self.archRing = value end
    function map:SetZoom(value) self.zoom = value; self.zoomChanges = self.zoomChanges + 1 end
    function map:GetZoom() return self.zoom end
    function map:GetZoomLevels() return 6 end
    map.zoom, map.zoomChanges = 0, 0
    function map:AdjustPointsOffset(x, y)
        local point, anchor, relative, oldX, oldY = self:GetPoint()
        self:SetPoint(point or "CENTER", anchor or container, relative or "CENTER", (oldX or 0) + x, (oldY or 0) + y)
    end
    function map:SetMouseClickEnabled(enabled) self.clickEnabled = enabled end
    function map:PingLocation(x, y) self.ping = { x, y } end
    local rotating = true
    env.GetCVarBool = function(key) return key == "rotateMinimap" and rotating end
    env.SetCVar = function(key, value) assert(key == "rotateMinimap"); rotating = value ~= "0" end
    cluster.SetRotateMinimap = function(_, enabled) rotating = enabled end
    cluster.SetEditModeScale, cluster.SetHeaderUnderneath = noop, noop
    cluster.SetIconScale = function(_, scale) env.Minimap:SetIconScale(scale) end
    cluster.HasSetting = function() return true end
    cluster.GetSettingValue = function() return 125 end

    cluster.ZoneTextButton = env.CreateFrame("Button", nil, cluster)
    cluster.Tracking = env.CreateFrame("Frame", nil, cluster)
    cluster.Tracking.Button = env.CreateFrame("Button", nil, cluster.Tracking)
    cluster.IndicatorFrame = env.CreateFrame("Frame", nil, cluster)
    cluster.DielFrame = env.CreateFrame("Frame", nil, container)
    cluster.DielFrame:SetSize(30, 30)
    container.PlayerCoords = env.CreateFrame("Frame", nil, container)
    container.PlayerCoords.CoordText = container.PlayerCoords:CreateFontString()
    env.MinimapCompassTexture = container:CreateTexture()
    env.MinimapCompassTextureUnderlay = container:CreateTexture()
    env.MinimapZoneText = cluster.ZoneTextButton:CreateFontString()
    env.GameTimeFrame = env.CreateFrame("Button", "GameTimeFrame", cluster)
    env.TimeManagerClockButton = env.CreateFrame("Button", "TimeManagerClockButton", cluster)
    env.TimeManagerClockTicker = env.TimeManagerClockButton:CreateFontString()
    env.TimeManagerClockTicker:SetText("12:00")
    env.GameTime_UpdateTooltip, env.TimeManagerClockButton_Update, env.TimeManagerClockButton_UpdateTooltip = noop, noop, noop
    env.MiniMapIndicatorFrame_UpdatePosition = noop
    env.GetMinimapShape = function() return "ROUND" end
    env.Minimap_ZoomIn = function() map:SetZoom(map:GetZoom() + 1) end
    env.Minimap_ZoomOut = function() map:SetZoom(map:GetZoom() - 1) end
    env.GameTooltip_Hide = function() env.GameTooltip:Hide() end
    env.GameTooltip.AddDoubleLine = function(self, label, value) self:AddLine(label .. ": " .. value) end
    env.GetFramerate = function() return 60 end
    env.GetNetStats = function() return 0, 0, 24, 38 end
    env.GetMoney = function() return ui.money or 10239 end
    env.GetInventoryItemDurability = function(slot) if slot == 1 then return 3, 20 elseif slot == 16 then return 20, 20 end end
    env.C_Container = {
        GetContainerNumSlots = function(bag) return ({ [0] = 16, [1] = 12, [2] = 6 })[bag] or 0 end,
        GetContainerNumFreeSlots = function(bag)
            if bag == 0 then return ui.free or 2, 0 end
            if bag == 1 then return 1, 4 end
            return 0, 0
        end,
    }
    env.C_Map = {
        GetBestMapForUnit = function() return 31 end,
        GetPlayerMapPosition = function() return { GetXY = function() return 0.453, 0.621 end } end,
    }
    env.UnitXP, env.UnitXPMax = function() return 75 end, function() return 150 end
    env.GetXPExhaustion, env.UnitLevel = function() return 15 end, function() return 27 end
    env.IsInInstance = function() return ui.pvp == true, ui.pvp and "pvp" or "none" end
    env.canaccessvalue = function() return true end

    local case = { epochs = {}, editCallbacks = {}, events = {}, dialogs = {}, settingsClicks = 0 }
    local nativeLayout = { TopLeftCorner = { x = 2, y = 3 }, TopRightCorner = { x = 0, y = 3 },
        BottomLeftCorner = {}, BottomRightCorner = {}, LeftEdge = {}, RightEdge = {}, TopEdge = {}, BottomEdge = {} }
    env.NineSliceUtil = {
        GetLayout = function(name) assert(name == "ButtonFrameTemplateNoPortrait"); return nativeLayout end,
        ApplyLayout = function(border, layout)
            case.layout = layout
            for key in pairs(layout) do
                border[key] = border[key] or border:CreateTexture()
            end
        end,
    }
    env.Enum = { EditModeSystem = { Minimap = 1 }, EditModeMinimapSetting = { Size = 1, RotateMinimap = 2, HeaderUnderneath = 3 },
        UITextureSliceMode = { Stretched = 0 } }
    env.C_Texture = { GetAtlasInfo = function() return { width = 24, height = 24 } end }
    env.C_AddOns.IsAddOnLoaded = function(name) return name == "NodeSight" or name == "FarmHud" end
env.C_AddOns.GetAddOnMetadata = function(name) return name end

    env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback)
        local events = case.events
        events[name] = events[name] or {}
        events[name][#events[name] + 1] = callback
    end }
    function case:loadAddon(name)
        local callbacks = self.events[name] or {}
        self.events[name] = nil
        for _, callback in ipairs(callbacks) do callback() end
    end
    local clientTimers = env.C_Timer
    clientTimers.NewTimer = clientTimers.NewTicker
    local libButton = env.CreateFrame("Button", "RegisteredAddonMinimapButton", map)
    local pin = env.CreateFrame("Button", "MapNodePin", map)
    libButton:SetFrameStrata("BACKGROUND")
    pin:SetFrameStrata("BACKGROUND")
    local lib = {
        ["FlareEditMode"] = {
            AddSystemSettings = function(_, id, rows) assert(id == 1); case.editRows = rows end,
            SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3 },
            GetActiveLayoutName = function() return case.layoutName or "Modern" end,
            RegisterCallback = function(_, event, callback) case.editCallbacks[event] = callback end,
        },
        ["AceEvent-3.0"] = { Embed = function(_, mod)
            function mod:RegisterEvent(event, method) case.epochs[event] = method end
        end },
        ["LibSharedMedia-3.0"] = { Fetch = function(_, _, name) return "Media/" .. name end,
            IsValid = function(_, kind, name) return kind == "border" and (name == "Pixel Edge" or name:find("^FlareUI") ~= nil) end },
        ["LibDBIcon-1.0"] = {
            GetButtonList = function() return { "RegisteredAddon" } end,
            GetMinimapButton = function(_, name) if name == "RegisteredAddon" then return libButton end end,
        },
        ["HereBeDragons-Pins-2.0"] = { activeMinimapPins = { [pin] = true } },
    }
    env.LibStub = function(name) return lib[name] end
    local db = {
        enabled = true, style = style, squareBorder = "thick", microMenu = true, autoZoom = 2,
        infoBar = { left = "gold", center = "bags", right = "durability" },
        infoBarHover = true, infoFont = { face = "Test", size = 15, flags = "NONE" },
        zoneFont = { size = 13 }, clockFont = { size = 12 },
        coords = "legacy", coordsOnHover = true, fps = "hover", latency = "always",
    }
    env.CharacterMicroButton = env.CreateFrame("Button", "CharacterMicroButton", env.UIParent)
    env.ObjectiveTrackerFrame = env.CreateFrame("Frame", nil, env.UIParent)
    local ns = {
        L = setmetatable({}, { __index = function(_, key) return key end }),
        db = { profile = { minimap = db }, global = {} }, modules = {},
        RadialMenu = { MICRO_PANELS = {
            character = { label = "Character", button = "CharacterMicroButton", icon = 100 },
            spellbook = { label = "Spellbook", button = "AbsentButton" },
            flareui = { label = "FlareUI", macrotext = "/flareui" },
        } },
        BORDER_COLOR = env.CreateColor(0.6, 0.5, 0.4, 1),
        -- (Edit Mode rows in sections, saved per layout: as Core.lua's)
        EditSection = function(key, items)
            local rows = { { section = key } }
            for _, item in ipairs(items) do rows[#rows + 1] = item end
            return rows
        end,
        LayoutHome = function(layouts, name) layouts[name] = layouts[name] or {}; return layouts[name] end,
        BorderEdgeSize = function(_, size) return size end,
        SetFont = function(widget, ...) widget:SetFont(...) end,
        GetFontPath = function(face) return "Fonts/" .. face end,
        GetWantedFont = function(widget) return widget:GetFont() end,
        ApplyShadow = noop,
        PixelSize = function() return 1 end,
        SetSystemScale = function(widget, scale) widget:SetScale(scale) end,
        FitEditModeBox = function(_, callback) case.fitEditMode = callback end,
        OwnGameTooltip = function(owner, anchor) env.GameTooltip:SetOwner(owner, anchor) end,
        ShowDialog = function(key, label) case.dialogs[#case.dialogs + 1] = { key, label } end,
        SettingsPanel = { Toggle = function() case.settingsClicks = case.settingsClicks + 1 end },
    }
    -- every ticker the module starts, with its interval
    local tickers = {}
    local newTicker = env.C_Timer.NewTicker
    env.C_Timer.NewTicker = function(every, fn)
        local ticker = newTicker(every, fn)
        ticker.every, ticker.fn = every, fn
        tickers[#tickers + 1] = ticker
        return ticker
    end
    case.tickers = tickers
    ui:load("Modules/Minimap.lua", ns)
    local minimap = ns.Minimap
    minimap:Init()
    ui:flushTimers()
    case.ui, case.ns, case.map, case.minimap, case.cluster = ui, ns, map, minimap, cluster
    return case
end

for _, style in ipairs({ "square", "round" }) do
    local case = setup(style)
    local env, map, cluster, minimap = case.ui.env, case.map, case.cluster, case.minimap
    local Widget = getmetatable(env.UIParent)
    local sun, guard = cluster.DielFrame, assert(minimap.sunGuard, "a guard for the sundial")
    assert(guard:GetParent() == map, "the guard follows the map's visibility")
    assert(sun:GetParent() == cluster.MinimapContainer and sun:GetNumPoints() == 1, "placed at Init")
    -- a timer four times a second while the map shows, no OnUpdate on every frame
    local function guardTickers()
        local list = {}
        for _, t in ipairs(case.tickers) do if t.fn == guard.Check then list[#list + 1] = t end end
        return list
    end
    local ticks = guardTickers()
    assert(guard:GetScript("OnUpdate") == nil and #ticks == 1 and ticks[1].every == 0.25 and guard.ticker == ticks[1])
    -- every placement clears the badge's points first: count those as repairs
    local repairs = 0
    local clear = sun.ClearAllPoints
    sun.ClearAllPoints = function(...) repairs = repairs + 1; return clear(...) end
    ticks[1].fn()
    assert(repairs == 0, style .. ": nothing moved, nothing done")
    -- moved where the hooks can't see (the frame metatable's own SetPoint): the timer puts it back
    local point = { sun:GetPoint(1) }
    Widget.SetPoint(sun, "TOPLEFT", env.UIParent, "TOPLEFT", 5, 5)
    assert(sun:GetNumPoints() == 2)
    ticks[1].fn()
    assert(repairs == 1 and sun:GetNumPoints() == 1 and sun:GetPoint(1) == point[1], style .. ": the timer repairs")
    -- moved by another addon through the frame: put straight back, once
    sun:SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", 0, 0)
    assert(repairs == 2 and sun:GetNumPoints() == 1 and sun:GetPoint(1) == point[1], style .. ": one repair per move")
    sun:SetParent(env.UIParent)
    assert(repairs == 3 and sun:GetParent() == cluster.MinimapContainer, style .. ": a borrowed parent is undone")
    -- the map hides (the client hides its children with it): the timer stops
    map:Hide()
    guard:RunScript("OnHide")
    assert(ticks[1].cancelled and guard.ticker == nil, style .. ": asleep with the map")
    -- shown again: repaired at once and on a timer again
    map:Show()
    guard:RunScript("OnShow")
    ticks = guardTickers()
    assert(repairs == 4 and #ticks == 2 and guard.ticker == ticks[2] and not ticks[2].cancelled, style .. ": awake with the map")
    minimap:Init()
    assert(#guardTickers() == 2, "a second Init starts nothing")
    sun:SetScale(3)
    assert(repairs == 5 and sun:GetScale() ~= 3, style .. ": hooked once")
end
print("PASS: minimap guard is parented to map visibility, on a timer while shown, repairs on show and hooks once")

-- Addon Buttons Only on Mouseover: a hover tick gathers the edge buttons once (the check and the fade
-- walk the same list), and the fade is the same as before
do
    local case = setup("square")
    local env, cluster, minimap = case.ui.env, case.cluster, case.minimap
    local db = case.ns.db.profile.minimap
    db.buttonsHover = true
    case.ui.time = 1000   -- (well past the scan's quiet time)
    local lib = env.LibStub("LibDBIcon-1.0")
    local libButton = lib:GetMinimapButton("RegisteredAddon")
    local lists = 0
    local getList = lib.GetButtonList
    lib.GetButtonList = function(...) lists = lists + 1; return getList(...) end
    cluster.mouseOver = true
    minimap.OnMapEnter()
    local hover
    for _, t in ipairs(case.tickers) do if t.every == 0.2 and not t.cancelled then hover = t end end
    assert(hover, "pointing at the map starts the hover tick")
    assert(libButton:GetAlpha() == 1, "over the map: the edge buttons show")
    -- off the map, on an edge button: one gathering for the tick
    cluster.mouseOver = false
    libButton.mouseOver = true
    libButton:Show()
    lists = 0
    hover.fn()
    assert(lists == 1, "one gathering per tick, not one for the check and one for the fade")
    assert(libButton:GetAlpha() == 1 and not hover.cancelled, "on an edge button: still shown, still ticking")
    -- away from both: faded, and the tick stops
    libButton.mouseOver = false
    lists = 0
    hover.fn()
    assert(lists == 1 and libButton:GetAlpha() == 0 and hover.cancelled, "away: faded and asleep")
    -- the option off: the faded buttons come back
    db.buttonsHover, db.infoBarHover = false, false
    cluster.mouseOver = true
    hover.fn()
    assert(libButton:GetAlpha() == 1, "off: the buttons are back")
end
print("PASS: minimap hover tick gathers the edge buttons once per tick and fades as before")

-- the lift passes: a map pin's name is matched once, then remembered (a name never changes)
do
    local case = setup("square")
    local env, map, minimap = case.ui.env, case.map, case.minimap
    -- no drawer list yet: no answer is kept
    local pin = env.CreateFrame("Button", "QuestieFrame12", map)
    assert(not minimap.IsPinByName(pin) and minimap.pinByName[pin] == nil, "no list: nothing remembered")
    case.ns.MinimapBag = { PIN_NAMES = { "^Questie", "Pin%d*$" } }
    local names = 0
    local getName = pin.GetName
    pin.GetName = function(self) names = names + 1; return getName(self) end
    assert(minimap.IsPinByName(pin) and names == 1)
    minimap.LiftMapButtons()
    minimap.LiftMapButtons()
    assert(names == 1 and minimap.IsPinByName(pin), "matched once across passes")
    local button = env.CreateFrame("Button", "SomeAddonButton", map)
    assert(not minimap.IsPinByName(button) and minimap.pinByName[button] == false, "a button is remembered as one")
    assert(not minimap.IsPinByName(nil) and not minimap.IsPinByName(env.CreateFrame("Button", nil, map)), "no name: no pin")
end
print("PASS: minimap pin names are matched once per frame")

-- the 2 s button watch sleeps while the map is hidden (nothing on it draws) and runs one pass as it shows
do
    local case = setup("square")
    local map, minimap = case.map, case.minimap
    local watch
    for _, t in ipairs(case.tickers) do if t.every == 2 then watch = t end end
    assert(watch, "the button watch ticks every 2 s")
    local lifts, adopts = 0, 0
    local lift, adopt = minimap.LiftMapButtons, minimap.AdoptOwnButtons
    minimap.LiftMapButtons = function(...) lifts = lifts + 1; return lift(...) end
    minimap.AdoptOwnButtons = function(...) adopts = adopts + 1; return adopt(...) end
    case.ui:flushTimers()
    lifts, adopts = 0, 0
    map:Hide()
    for _ = 1, 6 do watch.fn() end
    assert(lifts == 0 and adopts == 0, "hidden map: no passes")
    map:Show()
    case.ui:flushTimers()
    assert(lifts == 1 and adopts == 1, "one pass as the map shows again")
    map:Hide()
    map:Show()
    case.ui:flushTimers()
    assert(lifts == 1, "a show with no missed beat runs nothing")
    for _ = 1, 3 do watch.fn() end
    assert(lifts == 2 and adopts == 2, "shown: the 6 s beat as before")
end
print("PASS: minimap button watch sleeps while the map is hidden and catches up as it shows")
