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
        IsGamepadUI = function() return false end,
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
    if edgeIcons then
        local function decorateEye(eye)
            eye.texture = eye:CreateTexture()
            for key, texture in pairs({
                EyeInitial = "EyeInitialTexture", EyeSearchingLoop = "EyeSearchingTexture",
                EyeMouseOver = "EyeMouseOverTexture", EyeFoundInitial = "EyeFoundInitialTexture", EyeFoundLoop = "EyeFoundLoopTexture",
                EyePokeInitial = "EyePokeInitialTexture", EyePokeLoop = "EyePokeLoopTexture", EyePokeEnd = "EyePokeEndTexture",
            }) do
                local animation = env.CreateFrame("Frame", nil, eye)
                animation[texture] = animation:CreateTexture()
                eye[key] = animation
            end
            eye.StartInitialAnimation = function(self) self.animation = "initial" end
            eye.StartSearchingAnimation = function(self) self.animation = "searching" end
            eye.StartFoundAnimationInit = function(self) self.animation = "found" end
            eye.SetStaticMode = function(self, value) self.static = value end
            eye.IsStaticMode = function(self) return self.static end
            eye.OnEnter = function(self) self.hover = true end
            eye.OnLeave = function(self) self.hover = false end
        end
        local makeFrame = env.CreateFrame
        env.CreateFrame = function(kind, name, parent, template)
            local frame = makeFrame(kind, name, parent, template)
            if template == "LFGEyeTemplate" then decorateEye(frame) end
            return frame
        end
        local nativeEye = env.CreateFrame("Button", "QueueStatusButton", env.UIParent)
        nativeEye.Eye = env.CreateFrame("Frame", nil, nativeEye, "LFGEyeTemplate")
        nativeEye.Selection = env.CreateFrame("Frame", nil, nativeEye)
        nativeEye:Hide()
        local nativeExit = env.CreateFrame("Button", "MainMenuBarVehicleLeaveButton", env.UIParent)
        nativeExit.Selection = env.CreateFrame("Frame", nil, nativeExit)
        local nativeDurability = env.CreateFrame("Frame", "DurabilityFrame", env.UIParent)
        nativeDurability.Selection = env.CreateFrame("Frame", nil, nativeDurability)
        env.QueueStatusFrame = env.CreateFrame("Frame", "QueueStatusFrame", env.UIParent)
        env.QueueStatusFrame:Hide()
        env.LFDMicroButton = env.CreateFrame("Button", "LFDMicroButton", env.UIParent)
        env.EventRegistry = env.CreateFrame("Frame")
        env.EditModeManagerFrame = { IsEditModeActive = function() return ui.editing end }
        env.GameTooltip.IsOwned = function(self, owner) return self:GetOwner() == owner end
        env.GameTooltip_SetTitle = function(self, text) self.lines = { text } end
        env.GameTooltip_AddNormalLine = function(self, text) self:AddLine(text) end
        env.REPAIR_ARMOR_TOOLTIP_TITLE = "Repair armor"
        env.REPAIR_ARMOR_TOOLTIP_BROKEN, env.REPAIR_ARMOR_TOOLTIP_BREAKING = "Broken", "Breaking"
        env.LEAVE_VEHICLE, env.TAXI_CANCEL, env.TAXI_CANCEL_DESCRIPTION = "Leave vehicle", "Land early", "Exit at the next stop"
        env.UnitOnTaxi = function() return ui.onTaxi end
        env.GetInventoryAlertStatus = function(slot) return slot == 4 and ui.durability or 0 end
        env.RegisterStateDriver = function(button, event, condition)
            assert(event == "visibility" and not ui.combat)
            button.condition = condition
            button:SetShown(condition == "show" or (condition:find("canexitvehicle", 1, true) and ui.canExit and not ui.petBattle))
        end
        db.finderEye, db.vehicleExit, db.durability = true, true, true
        ui:load("Modules/MinimapEye.lua", ns)
        ui:load("Modules/MinimapVehicle.lua", ns)
        ui:load("Modules/MinimapDurability.lua", ns)
    end
    ui:load("Modules/Minimap.lua", ns)
    local minimap = ns.Minimap
    -- (what an addon placing its button at its own ADDON_LOADED, or in a login callback, reads)
    case.shapeBeforeInit = env.GetMinimapShape()
    assert(not minimap:SetMapFaded(true))
    minimap:Init()
    case:loadAddon("Blizzard_TimeManager")
    case:loadAddon("Blizzard_ObjectiveTracker")
    ui:flushTimers()
    ui:flushTimers()
    case.ui, case.ns, case.db, case.map, case.minimap, case.cluster = ui, ns, db, map, minimap, cluster
    case.libButton, case.pin = libButton, pin
    case.surface = ui:find(function(w) return w:GetParent() == map and w:GetScript("OnMouseUp") end)
    case.bar = ui:find(function(w) return w.Plates ~= nil end)
    function case:barText(needle)
        for fs in pairs(minimap.infoTexts) do
            if fs:GetText():find(needle, 1, true) then return fs end
        end
    end
    return case
end

local square = setup("square")
local ui, minimap, map, db, cluster = square.ui, square.minimap, square.map, square.db, square.cluster
local env, bar, surface = ui.env, square.bar, square.surface
-- (12-16 audit) M5: a refresh with nothing changed writes no size or point on the map
do
    minimap:Refresh()
    local writes, wasSize, wasClear = 0, map.SetSize, map.ClearAllPoints
    map.SetSize = function(...) writes = writes + 1 return wasSize(...) end
    map.ClearAllPoints = function(...) writes = writes + 1 return wasClear(...) end
    minimap:Refresh()
    map.SetSize, map.ClearAllPoints = wasSize, wasClear
    assert(writes == 0, "unchanged map not rewritten: " .. writes)
end
-- M3 / M4: addons loading in a row pull the buttons in once, after a short wait; one pass reads the
-- button list once for the packed row, not once per button
do
    local lib = env.LibStub("LibDBIcon-1.0")
    local reads, wasList = 0, lib.GetButtonList
    lib.GetButtonList = function(...) reads = reads + 1 return wasList(...) end
    ui:emit("ADDON_LOADED", "A") ui:emit("ADDON_LOADED", "B") ui:emit("ADDON_LOADED", "C")
    assert(reads == 0, "no pull straight away")
    ui:flushTimers()
    local afterPull = reads
    assert(afterPull > 0, "pulled in once the addons loaded")
    reads = 0
    minimap.PlaceAllButtons()
    assert(reads <= 2 and minimap.stackOrder == nil and not minimap.stackPassing, "one list read for the row: " .. reads)
    lib.GetButtonList = wasList
end
-- M6: a key press that leaves Shift and Ctrl as they were (Alt, a repeat) walks no icons
do
    local walks, wasUpdate = 0, minimap.Moves.UpdateHandles
    minimap.Moves.UpdateHandles = function(...) walks = walks + 1 return wasUpdate(...) end
    ui:emit("MODIFIER_STATE_CHANGED", "LALT", 1)
    ui:emit("MODIFIER_STATE_CHANGED", "LALT", 0)
    assert(walks <= 1, "Alt walks the icons at most once: " .. walks)
    local wasShift = env.IsShiftKeyDown
    env.IsShiftKeyDown = function() return true end
    walks = 0
    ui:emit("MODIFIER_STATE_CHANGED", "LSHIFT", 1)
    assert(walks == 1, "Shift walks them")
    env.IsShiftKeyDown = wasShift
    ui:emit("MODIFIER_STATE_CHANGED", "LSHIFT", 0)
    minimap.Moves.UpdateHandles = wasUpdate
end
-- M11: the clock is measured only when its text changed
do
    local ticker = env.TimeManagerClockTicker
    local measures, wasWidth = 0, ticker.GetUnboundedStringWidth
    ticker.GetUnboundedStringWidth = function(...) measures = measures + 1 return wasWidth(...) end
    ticker:SetText("12:00")
    env.TimeManagerClockButton_Update()
    measures = 0
    env.TimeManagerClockButton_Update()
    assert(measures == 0, "same text, no measure")
    ticker:SetText("12:01")
    env.TimeManagerClockButton_Update()
    assert(measures == 1, "new text measured")
    ticker.GetUnboundedStringWidth = wasWidth
end
-- the Info Bar's values are white, as Blizzard's money and bag numbers
for fs in pairs(minimap.infoTexts) do
    local r, g, b = fs:GetTextColor()
    assert(r == 1 and g == 1 and b == 1, "Info Bar text is white")
end
-- no "how to move" line in the icons' tooltips: the hint is gone
assert(minimap.Moves.AddHint == nil and minimap.Moves.hinted == nil)
assert(minimap.IsSquare() and map:GetWidth() == 243 and minimap.Frame:GetWidth() == 248)
assert(map:GetHeight() == map:GetWidth() and map.mask == minimap.SquareMask())
assert(map.questRing == 0 and map.taskRing == 0 and map.archRing == 0 and env.GetMinimapShape() == "SQUARE")
assert(not env.GetCVarBool("rotateMinimap") and not env.MinimapCompassTexture:IsShown())
assert(cluster:GetScale() == 1.25 and cluster:GetWidth() == 260)
assert(square.libButton:GetParent() == minimap.ButtonHolder and square.pin:GetFrameStrata() == "BACKGROUND")
-- HidingBar finds only the map's own children: while it collects, buttons stay on the map
do
    local lib = square.libButton
    local function Lift() lib:SetParent(map); minimap.LiftMapButtons() return lib:GetParent() end
    env.HidingBarAddon = { pConfig = {} }
    assert(Lift() == map, "HidingBar collecting: the button stays for it")
    env.HidingBarAddon.pConfig.grabMinimap = false
    assert(Lift() == minimap.ButtonHolder, "HidingBar not collecting minimap buttons: lifted as before")
    env.HidingBarAddon = nil
    local enableState = env.C_AddOns.GetAddOnEnableState
    env.UnitName = env.UnitName or function() return "Tester" end
    env.C_AddOns.GetAddOnEnableState = function(name) return name == "HidingBar" and 2 or 0 end
    assert(Lift() == map, "HidingBar enabled but not loaded yet: left for it")
    env.C_AddOns.GetAddOnEnableState = function() return 0 end
    assert(Lift() == minimap.ButtonHolder, "no HidingBar: lifted")
    env.C_AddOns.GetAddOnEnableState = enableState
    -- an error in one pass (another addon's broken button) is reported, and the next pass still runs
    local setParent = lib.SetParent
    lib:SetParent(map)
    lib.SetParent = function() error("broken button") end
    assert(not pcall(minimap.LiftMapButtons), "the error is reported")
    lib.SetParent = setParent
    assert(Lift() == minimap.ButtonHolder, "the next pass is not blocked")
end
assert(square.fitEditMode() == minimap.Frame and minimap.SquareBorder().edge == 16)
assert(env.ObjectiveTrackerFrame:GetScale() == (248 - 3) * 1.25 / 288)
-- Scale: FlareUI's own slider in 5% steps, per Edit Mode layout; Blizzard's Size until it moves
do
    local scaleRow
    for _, row in ipairs(square.editRows) do if row.name == "Scale" then scaleRow = row end end
    assert(scaleRow and scaleRow.valueStep == 5 and scaleRow.minValue == 50 and scaleRow.maxValue == 200)
    assert(scaleRow.get() == 125, "no FlareUI Scale yet: Blizzard's Size")
    scaleRow.set(nil, 75)
    assert(scaleRow.get() == 75 and math.abs(cluster:GetScale() - 0.75) < 1e-6, "75% now possible")
    square.layoutName = "Other"
    assert(scaleRow.get() == 125, "another layout keeps its own")
    square.layoutName = nil
    db.scaleLayouts = nil
    minimap:UpdateLayout()
    assert(cluster:GetScale() == 1.25)
end
-- Map Size: the map grows inside its border; the border keeps its edge and the scale stays
do
    local sizeRow
    for _, row in ipairs(square.editRows) do if row.name == "Map Size" then sizeRow = row end end
    assert(sizeRow and sizeRow.get() == 100 and sizeRow.minValue == 70 and sizeRow.maxValue == 160)
    local frameWas, mapWas, edge = minimap.Frame:GetWidth(), map:GetWidth(), minimap.SquareBorder().edge
    sizeRow.set(nil, 150)
    assert(sizeRow.get() == 150 and map:GetWidth() == mapWas + 122 and minimap.Frame:GetWidth() == frameWas + 122,
        "the map and its frame grow by half of 244: " .. map:GetWidth())
    assert(cluster:GetScale() == 1.25 and minimap.SquareBorder().edge == edge, "nothing else scales")
    assert(cluster:GetWidth() == 260 + 122)
    square.layoutName = "Other"
    assert(sizeRow.get() == 100, "per layout, as Scale")
    square.layoutName = nil
    sizeRow.set(nil, 100)
    assert(map:GetWidth() == mapWas and minimap.Frame:GetWidth() == frameWas and cluster:GetWidth() == 260)
    db.scaleLayouts = nil
    minimap:UpdateLayout()
end
-- Hide on Minimap: each part of the top row goes by itself, and the others fill the space
do
    local env, ns = square.ui.env, square.ns
    local zone, clock, calendar, tracking = cluster.ZoneTextButton, env.TimeManagerClockButton, env.GameTimeFrame, cluster.Tracking
    local header = minimap.Header
    local function At(frame, point, to, toPoint)
        local p, rel, relPoint = frame:GetPoint()
        return p == point and rel == to and relPoint == toPoint
    end
    local function Top(frame) return (select(5, frame:GetPoint())) end
    local function hide(value) square.db.hideTop = value; minimap.ApplyTopBar() end
    local wide = header:GetWidth()
    -- the calendar or tracking alone: the zone bar takes its room
    hide("calendar")
    assert(calendar:GetAlpha() == 0 and not calendar:IsMouseEnabled() and tracking:GetAlpha() == 1 and header:IsShown())
    assert(header:GetWidth() > wide and At(header, "LEFT", tracking, "RIGHT"), "the zone bar reaches the right corner")
    hide("tracking")
    assert(tracking:GetAlpha() == 0 and not tracking.Button:IsMouseEnabled() and calendar:GetAlpha() == 1)
    assert(header:GetWidth() > wide and At(header, "TOPLEFT", minimap.Frame, "TOPLEFT"), "and the left one")
    -- the clock alone: the name has its room; the zone alone: a bar as wide as the clock, at the right
    hide("clock")
    assert(clock:GetAlpha() == 0 and zone:GetAlpha() == 1 and header:GetWidth() == wide)
    local _, _, _, clockless = zone:GetPoint(2)
    hide("zone")
    assert(zone:GetAlpha() == 0 and clock:GetAlpha() == 1 and header:IsShown() and header:GetWidth() < wide / 2)
    assert(At(header, "TOPRIGHT", minimap.Frame, "TOPRIGHT") and At(tracking, "TOPLEFT", minimap.Frame, "TOPLEFT"))
    assert(select(4, zone:GetPoint(2)) < clockless)
    -- both: no bar, the buttons one under the other in the right corner
    hide("zone,clock")
    assert(not header:IsShown() and zone:GetAlpha() == 0 and clock:GetAlpha() == 0 and not clock:IsMouseEnabled())
    assert(At(tracking, "TOPRIGHT", minimap.Frame, "TOPRIGHT"))
    -- the mail icon goes up with it, level with tracking
    local mailUp = Top(cluster.IndicatorFrame)
    assert(mailUp == Top(tracking), "mail level with tracking")
    assert(calendar:GetAlpha() == 1 and At(calendar, "TOP", tracking, "BOTTOM"), "the calendar under tracking")
    -- the drawer's small button: under the last one left, or in the corner
    local drawer = env.CreateFrame("Button", "FlareUI_DrawerButton", cluster)
    minimap.ApplyTopBar()
    assert(calendar:GetAlpha() == 1 and At(drawer, "TOP", calendar, "BOTTOM"), "the calendar stays until you pick it")
    hide("zone,clock,tracking")
    assert(At(calendar, "TOPRIGHT", minimap.Frame, "TOPRIGHT") and At(drawer, "TOP", calendar, "BOTTOM"))
    hide("zone,clock,calendar,tracking")
    assert(At(drawer, "TOPRIGHT", minimap.Frame, "TOPRIGHT"), "nothing left: the corner")
    hide("zone,clock,calendar")
    assert(calendar:GetAlpha() == 0 and At(drawer, "TOP", tracking, "BOTTOM"))
    minimap:UpdateLayout()
    assert(At(tracking, "TOPRIGHT", minimap.Frame, "TOPRIGHT") and At(drawer, "TOP", tracking, "BOTTOM"), "a new layout keeps it")
    hide("none")
    assert(Top(cluster.IndicatorFrame) < mailUp, "mail back under the title band")
    assert(header:IsShown() and header:GetWidth() == wide and zone:GetAlpha() == 1 and clock:IsMouseEnabled() and calendar:GetAlpha() == 1)
    assert(At(drawer, "TOP", calendar, "BOTTOM") and At(tracking, "TOPLEFT", minimap.Frame, "TOPLEFT")
        and At(calendar, "LEFT", header, "RIGHT") and tracking.Button:IsMouseEnabled())
    -- the Data Bar's old switch moves here once, as it looked; off, or with no zone or clock on the bar, it did nothing
    local was = ns.db.profile.databar
    local function Moved(bar, style)
        square.db.hideTop, square.db.drawerStyle = nil, style
        ns.db.profile.databar = bar
        minimap.TopHidden()
        assert(bar.hideMinimapBar == nil, "once")
        return square.db.hideTop
    end
    local styleWas = square.db.drawerStyle
    local function Bar(fields)
        local bar = { enabled = true, hideMinimapBar = true, left = "micro", center = "zone,clock", right = "bags" }
        for key, value in pairs(fields or {}) do bar[key] = value end
        return bar
    end
    assert(Moved(Bar(), "blizzard") == "zone,clock,calendar" and Moved(Bar(), "sundial") == "zone,clock")
    assert(Moved(Bar({ hideMinimapBar = false }), "sundial") == nil and Moved(Bar({ center = "clock" }), "sundial") == nil)
    assert(Moved(Bar({ enabled = false }), "sundial") == nil)
    ns.db.profile.databar, square.db.drawerStyle, square.db.hideTop = was, styleWas, nil
    env.FlareUI_DrawerButton = nil
    drawer:Hide()
end
assert(not db.coords and not db.coordsOnHover and not db.fps and not db.latency)
assert(square.dialogs[1][1] == "FLAREUI_NODE_SCAN" and square.dialogs[1][2] == "NodeSight")
minimap.NoticeScanners()
ui:flushTimers()
assert(square.dialogs[2][1] == "FLAREUI_MAP_HUD" and square.dialogs[2][2] == "FarmHud")
minimap.NoticeScanners()
ui:flushTimers()
assert(#square.dialogs == 2)
assert(square:barText("1|A:coin-gold:") and square:barText("20/22") and square:barText("|cffff993315%"))
assert(bar:GetAlpha() == 0 and cluster.MinimapContainer.PlayerCoords:GetAlpha() == 0)
cluster.mouseOver = true
cluster:RunScript("OnEnter")
assert(bar:GetAlpha() == 1 and bar.Plates[1]:IsShown() and not bar.Plates[2]:IsShown())
-- Addon Buttons Only on Mouseover: the buttons on the edge see-through until you point at
-- the map, and back for good when it's off
do
    db.buttonsHover = true
    cluster.mouseOver = false
    minimap:Refresh()
    assert(square.libButton:GetAlpha() == 0, "hidden while the pointer is away")
    -- its addon showing it again itself (Geared Forever after a reload, rudy 12-15): still hidden
    square.libButton:SetAlpha(1)
    assert(square.libButton:GetAlpha() == 0, "an addon's own SetAlpha doesn't bring it back")
    cluster.mouseOver = true
    cluster:RunScript("OnEnter")
    assert(square.libButton:GetAlpha() == 1, "shown while pointing at the map")
    db.buttonsHover = false
    minimap:Refresh()
    cluster.mouseOver = false
    minimap:Refresh()
    assert(square.libButton:GetAlpha() == 1, "off: always shown")
    cluster.mouseOver = true
    cluster:RunScript("OnEnter")   -- (as before this block: pointing at the map)
end
ui.free, ui.money = 0, 10005
ui:emit("BAG_UPDATE_DELAYED")
assert(square:barText("|cffff404022/22"))
db.infoBarBelow, db.infoBarBox = true, false
db.infoBar.left, db.infoBar.center, db.infoBar.right = "coords", "coordsSimple", "xp"
minimap:Refresh()
assert(bar:GetPoint() == "TOPLEFT" and not bar.Plates[1]:IsShown())
assert(square:barText("45.3, 62.1") and square:barText("45, 62") and square:barText("XP 50% |cff4d85e6+10%"))
-- Biome: its cell follows the text, and gives way when the bar is full
do
    local text = "Forest"
    square.ns.InfoSources.biome = { text = function() return text end, events = { "ZONE_CHANGED" }, grows = true }
    db.infoBar.left, db.infoBar.center, db.infoBar.right = "none", "biome", "none"
    minimap:Refresh()
    local cell = square:barText("Forest")
    local short = cell:GetWidth()
    local _, _, _, from = bar.Plates[1]:GetPoint(1)
    local _, _, _, to = bar.Plates[1]:GetPoint(2)
    assert(to - from - short >= 12, "room between the names and the box's ends")
    text = ("Mountain, "):rep(2) .. "City"
    ui:emit("ZONE_CHANGED")
    assert(cell:GetText() == text and cell:GetWidth() > short, "wider for a longer name")
    db.infoBar.left, db.infoBar.right = "xp", "xp"
    text = ("Mountain, "):rep(20)
    minimap:Refresh()
    assert(cell:GetWidth() < 1.2 * (cell:GetUnboundedStringWidth() or 0) / 3, "cut short beside two others")
    db.infoBar.left, db.infoBar.center, db.infoBar.right = "coords", "coordsSimple", "xp"
    minimap:Refresh()
end
-- Friends and Guild: how many are online, and who while you point at the cell
do
    local saved = { db.infoBar.left, db.infoBar.center, db.infoBar.right }
    env.BNGetNumFriends = function() return 2, 1 end
    env.C_BattleNet = { GetFriendAccountInfo = function(i)
        return { accountName = "Ann" .. i, gameAccountInfo = { isOnline = i == 1, characterName = "Fern", classFilename = "MAGE", characterLevel = 31, areaName = "Duskwood" } }
    end }
    env.C_FriendList = { GetNumOnlineFriends = function() return 1 end, GetNumFriends = function() return 2 end,
        GetFriendInfoByIndex = function(i) return { connected = i == 2, name = "Bo" .. i, className = "Magierin", level = 12, area = "Westfall" } end }
    local inGuild = true
    env.IsInGuild = function() return inGuild end
    env.GetNumGuildMembers = function() return 3, 2 end
    env.GetGuildRosterInfo = function(i) return "Cy" .. i, nil, nil, 20, nil, "Loch Modan", nil, nil, i ~= 2, nil, "MAGE" end
    env.RAID_CLASS_COLORS = env.RAID_CLASS_COLORS or { MAGE = { r = 0.2, g = 0.7, b = 0.9 } }
    db.infoBar.left, db.infoBar.center, db.infoBar.right = "friends", "guild", "xp"
    minimap:Refresh()
    assert(square:barText("Friends 2") and square:barText("Guild 2"))
    assert(bar.Hovers[1]:IsShown() and bar.Hovers[2]:IsShown() and not bar.Hovers[3])
    local lines, title, colours = {}, nil, {}
    env.LOCALIZED_CLASS_NAMES_MALE, env.LOCALIZED_CLASS_NAMES_FEMALE = { MAGE = "Magier" }, { MAGE = "Magierin" }
    local tip = env.GameTooltip
    local old = { tip.AddLine, tip.AddDoubleLine }
    tip.AddLine = function(_, text) title = title or text end
    tip.AddDoubleLine = function(_, left, right, r) lines[#lines + 1] = left:gsub("|cffffd100(%d+)|r", "%1") .. "=" .. right; colours[#colours + 1] = r end
    local own = square.ns.OwnGameTooltip
    square.ns.OwnGameTooltip = function() end
    bar.Hovers[1]:RunScript("OnEnter")
    assert(title == "Friends" and table.concat(lines, ";") == "31 Ann1 (Fern)=Duskwood;12 Bo2=Westfall", table.concat(lines, ";"))
    local mage = env.RAID_CLASS_COLORS.MAGE.r
    assert(colours[1] == mage and colours[2] == mage, "friends in their class colour, from the file or the localized name")
    lines, title = {}, nil
    bar.Hovers[2]:RunScript("OnEnter")
    assert(table.concat(lines, ";") == "20 Cy1=Loch Modan;20 Cy3=Loch Modan")
    -- right-click on Friends or Guild: everyone online, each with Whisper and Invite; other buttons pass
    do
        assert(bar.Hovers[1].clicks and bar.Hovers[2].clicks, "Friends and Guild take the right button")
        local people, told, invited = {}, {}, {}
        local menuWas, utilWas, partyWas, titleWas = env.MenuUtil, env.ChatFrameUtil, env.C_PartyInfo, square.ns.MenuTitle
        square.ns.MenuTitle = function() end
        env.MenuUtil = { CreateContextMenu = function(owner, build)
            people = {}
            build(owner, { CreateButton = function(_, name)
                local person = { name = name, actions = {} }
                function person:CreateButton(label, action) self.actions[label] = action end
                people[#people + 1] = person
                return person
            end })
        end }
        env.ChatFrameUtil = {
            SendTell = function(name, frame) told[#told + 1] = name .. (frame == env.DEFAULT_CHAT_FRAME and "@main" or "") end,
            SendBNetTell = function(name) told[#told + 1] = "bnet:" .. name end,
        }
        env.C_PartyInfo = { InviteUnit = function(name) invited[#invited + 1] = name end }
        bar.Hovers[1]:RunScript("OnMouseUp", "LeftButton")
        assert(#people == 0, "a left click is the map's")
        bar.Hovers[1]:RunScript("OnMouseUp", "RightButton")
        assert(#people == 2 and people[1].name == "Ann1 (Fern)" and people[2].name == "Bo2")
        assert(not people[1].actions.Invite, "a Battle.net friend in another game can't be invited")
        people[1].actions.Whisper()
        people[2].actions.Whisper()
        people[2].actions.Invite()
        bar.Hovers[2]:RunScript("OnMouseUp", "RightButton")
        assert(#people == 2 and people[1].name == "Cy1")
        people[1].actions.Invite()
        assert(table.concat(told, ";") == "bnet:Ann1;Bo2@main", table.concat(told, ";"))
        assert(table.concat(invited, ";") == "Bo2;Cy1", table.concat(invited, ";"))
        env.MenuUtil, env.ChatFrameUtil, env.C_PartyInfo, square.ns.MenuTitle = menuWas, utilWas, partyWas, titleWas
    end
    -- a zone matching yours shows green, the others grey
    local zoneColours = {}
    tip.AddDoubleLine = function(_, left, right, _, _, _, zr, zg) zoneColours[#zoneColours + 1] = right .. ":" .. zr .. "," .. zg end
    env.GetRealZoneText = function() return "Westfall" end
    bar.Hovers[1]:RunScript("OnEnter")
    assert(table.concat(zoneColours, ";") == "Duskwood:0.7,0.7;Westfall:0.3,1", table.concat(zoneColours, ";"))
    tip.AddDoubleLine = function(_, left, right) lines[#lines + 1] = left .. "=" .. right end
    env.GetRealZoneText = nil
    inGuild, lines = false, {}
    bar.Hovers[2]:RunScript("OnEnter")
    ui:emit("PLAYER_GUILD_UPDATE")
    assert(#lines == 0 and square:barText("Guild -"))
    tip.AddLine, tip.AddDoubleLine, square.ns.OwnGameTooltip = old[1], old[2], own
    db.infoBar.left, db.infoBar.center, db.infoBar.right = unpack(saved)
    minimap:Refresh()
    assert(not bar.Hovers[1]:IsShown())
end
-- Ammo: the ammo slot, or thrown weapons in the ranged slot, with the item icon; orange under 200, red under 50
do
    local saved = { db.infoBar.left, db.infoBar.center, db.infoBar.right }
    local counts, icons = { [0] = 180 }, { [0] = "Arrow" }
    env.GetInventoryItemCount = function(_, slot) return counts[slot] or 0 end
    env.GetInventoryItemTexture = function(_, slot) return icons[slot] end
    db.infoBar.left, db.infoBar.center, db.infoBar.right = "none", "ammo", "none"
    minimap:Refresh()
    assert(square:barText("|TArrow:0|t |cffff9933180|r"), "ammo slot, orange under 200")
    counts[0] = 600
    ui:emit("UNIT_INVENTORY_CHANGED", "player")
    assert(square:barText("|TArrow:0|t |cffffffff600|r"), "redrawn as you shoot")
    counts[0], icons[0], counts[18], icons[18] = 0, nil, 40, "Knife"
    ui:emit("PLAYER_EQUIPMENT_CHANGED")
    assert(square:barText("|TKnife:0|t |cffff404040|r"), "thrown weapons, red under 50")
    counts[18] = 1
    ui:emit("PLAYER_EQUIPMENT_CHANGED")
    assert(square:barText(" -"), "a bow is no ammo")
    -- Soul Shards: the shards in the bags, red with none, redrawn as the bags change
    local shards = 0
    env.C_Item = setmetatable({ GetItemCount = function(id) return id == 6265 and shards or 0 end,
        GetItemIconByID = function() return "Shard" end }, { __index = env.C_Item })
    db.infoBar.center = "shards"
    minimap:Refresh()
    assert(square:barText("|TShard:0|t |cffff40400|r"), "no shards: red")
    shards = 12
    ui:emit("BAG_UPDATE_DELAYED")
    assert(square:barText("|TShard:0|t |cffffffff12|r"), "shards counted")
    -- (12-16, M7) a bag event redraws only the cells that listen to it: the gold cell is not read again
    db.infoBar.left = "gold"
    minimap:Refresh()
    local reads, wasMoney = 0, env.GetMoney
    env.GetMoney = function() reads = reads + 1 return wasMoney() end
    ui:emit("BAG_UPDATE_DELAYED")
    assert(reads == 0, "gold not refilled by a bag event")
    ui:emit("PLAYER_MONEY")
    assert(reads == 1, "gold refilled by its own event")
    env.GetMoney = wasMoney
    db.infoBar.left, db.infoBar.center, db.infoBar.right = unpack(saved)
    minimap:Refresh()
end
-- standing still, the position is read again only twice a second; moving, on each draw
do
    local reads, speed, at, position, time = 0, 0, 0.453, env.C_Map.GetPlayerMapPosition, env.GetTime
    local now = time() + 10
    env.GetTime = function() return now end
    env.GetUnitSpeed = function() return speed end
    env.C_Map.GetPlayerMapPosition = function()
        reads = reads + 1
        return { GetXY = function() return at, 0.621 end }
    end
    minimap:Refresh()
    reads, at = 0, 0.5
    minimap:Refresh()
    assert(reads == 0 and square:barText("45.3, 62.1"), reads)
    now = now + 0.6
    minimap:Refresh()
    assert(reads == 2 and square:barText("50.0, 62.1"))
    speed, reads = 7, 0
    minimap:Refresh()
    minimap:Refresh()
    assert(reads >= 4)
    env.GetTime, env.GetUnitSpeed, env.C_Map.GetPlayerMapPosition = time, nil, position
    minimap:Refresh()
end
cluster.mouseOver = false
ui:flushTimers()
assert(bar:GetAlpha() == 0)

db.squareHeader = "art"
minimap:Refresh()
assert(minimap.Frame:GetWidth() == 244 and map:GetWidth() == 236 and map.mask:find("WHITE8X8", 1, true))
-- the title bar: the terrain starts under it, and the frame grows as much at its bottom only
do
    local function centre(region) local _, _, _, _, y = region:GetPoint(1) return y end
    local top, bottom = centre(minimap.Frame) + minimap.Frame:GetHeight() / 2, centre(minimap.Frame) - minimap.Frame:GetHeight() / 2
    assert(minimap.TitleRoom() == 16 and top == 122 and bottom == -122 - 16)
    assert(top - (centre(map) + map:GetHeight() / 2) == 20 and (centre(map) - map:GetHeight() / 2) - bottom == 4)
    assert(centre(minimap.Back) == centre(map), "the backing follows the terrain")
end
assert(minimap.Border.TopEdge:GetParent() == minimap.BorderAbove and not minimap.BorderAbove.Flare:IsShown())
db.squareHeader = "headerless"
db.squareBorder = "thin"
minimap:Refresh()
assert(minimap.SquareBorder().edge == 8 and minimap.Frame:GetWidth() == 250 and map:GetWidth() == 243)
assert(minimap.TitleRoom() == 0, "only the Header border has a title bar")
assert(minimap.BorderAbove.Flare:IsShown() and minimap.BorderAbove.Flare:GetBackdrop().edgeSize == 8)
-- Border: None: Thin's layout, no edge, square corners, no bronze
do
    local thinMask = minimap.SquareMask()
    db.squareBorder = "none"
    minimap:Refresh()
    assert(minimap.SquareBorder().none and minimap.Frame:GetWidth() == 250 and map:GetWidth() == 243, "laid out as Thin")
    assert(not minimap.BorderAbove.Flare:IsShown(), "no edge drawn")
    assert(minimap.SquareMask() ~= thinMask, "square corners, not Thin's cut")
    assert(not (minimap.BorderAbove.Bronze and minimap.BorderAbove.Bronze:IsShown()), "no bronze either")
    db.squareBorder = "thin"
    minimap:Refresh()
    assert(minimap.BorderAbove.Flare:IsShown() and minimap.SquareMask() == thinMask)
end
minimap:SetMapFaded(true)
assert(map:IsShown() and map.mask:find("Empty", 1, true))
map:SetMaskTexture("Blizzard attempted a mask")
assert(map.mask:find("Empty", 1, true))
minimap:SetMapFaded(false)
assert(map.mask == minimap.SquareMask())
-- a gathering addon's secure button on the map protects it: a fade asked for in a fight is applied after it
do
    map.protected, ui.combat = true, true
    local mask = map.mask
    assert(minimap:SetMapFaded(true) and map.mask == mask, "untouched in the fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(map.mask:find("Empty", 1, true), "faded once it ends")
    ui.combat = true
    minimap:SetMapFaded(false)
    minimap:SetMapFaded(true)
    minimap:SetMapFaded(false)
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(map.mask == minimap.SquareMask(), "the last answer counts")
    map.protected = nil
end
minimap:SetIconsFaded(true)
assert(map.iconScale == 0)
minimap:SetIconsFaded(false)
assert(map.iconScale == 1)
-- see-through (Opacity) inside: the game draws no map there, so the map itself stays solid
do
    local inside, radius, own = false, 233.3, nil
    local wasIndoors, wasMinimap, wasZoom = env.IsIndoors, env.C_Minimap, map.zoom
    env.IsIndoors = function() return inside end
    env.C_Minimap = setmetatable({ GetViewRadius = function() return radius end }, { __index = wasMinimap })
    map.SetIgnoreParentAlpha = function(_, on) own = on end
    map.zoom = 0
    minimap:KeepSolid(0.9)
    assert(not own, "outside: see-through")
    radius = 150
    ui:emit("MINIMAP_UPDATE_ZOOM")
    assert(own == true, "a city's inner map: solid")
    minimap:KeepSolid(0)
    assert(own == false, "faded")
    radius, inside = 233.3, true
    minimap:KeepSolid(0.9)
    assert(own == true, "a cave")
    map.protected, ui.combat, inside = true, true, false
    ui:emit("ZONE_CHANGED_INDOORS")
    assert(own == true, "protected in a fight: waits")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(own == false, "outside again")
    minimap:KeepSolid(1)
    ui:flushTimers()
    map.protected, map.SetIgnoreParentAlpha, map.zoom = nil, nil, wasZoom
    env.IsIndoors, env.C_Minimap = wasIndoors, wasMinimap
end
-- Edit Mode's Icon Size comes back, and a layout applied while faded draws nothing
env.Enum.EditModeMinimapSetting.IconScale = 9
minimap:SetIconsFaded(true)
cluster:SetIconScale(1.5)
assert(map.iconScale == 0)
minimap:SetIconsFaded(false)
assert(map.iconScale == 1.25)
env.Enum.EditModeMinimapSetting.IconScale = nil

-- it takes clicks, never the hover: the pointer's focus stays the map's
assert(surface.clickEnabled == true and surface.motionEnabled == false, "clicks without hover")
assert(surface.wheelEnabled and #surface.passThrough == 2)
surface:RunScript("OnMouseWheel", 1)
assert(map:GetZoom() == 1)
ui:flushTimers()
assert(map:GetZoom() == 0, "zoom resets after the configured delay")
ui.cursorX, ui.cursorY = map:GetCenter()
ui.cursorX, ui.cursorY = (ui.cursorX + 30) * map:GetEffectiveScale(), (ui.cursorY - 40) * map:GetEffectiveScale()
surface:RunScript("OnMouseUp", "LeftButton")
assert(math.abs(map.ping[1] - 30) < 0.01 and math.abs(map.ping[2] + 40) < 0.01)
ui.pvp = true
ui:emit("ZONE_CHANGED_NEW_AREA")
assert(#surface.passThrough == 4 and surface.passThrough[3] == "LeftButton")
map.ping = nil
surface:RunScript("OnMouseUp", "LeftButton")
assert(not map.ping, "battlegrounds leave pings to Blizzard")
-- a dungeon too: PingLocation is blocked for addons in any instance (Archy 12-15)
ui.pvp = false
local inInstance = env.IsInInstance
env.IsInInstance = function() return true, "party" end
ui:emit("ZONE_CHANGED_NEW_AREA")
surface:RunScript("OnMouseUp", "LeftButton")
assert(not map.ping and surface.passThrough[3] == "LeftButton", "dungeons leave pings to Blizzard")
env.IsInInstance = inInstance
ui:emit("ZONE_CHANGED_NEW_AREA")
surface:RunScript("OnMouseUp", "LeftButton")
assert(map.ping, "the open world pings again")
map.ping = nil
ui.pvp = true
ui:emit("ZONE_CHANGED_NEW_AREA")
surface:RunScript("OnMouseUp", "MiddleButton")
local menu = assert(env.FlareUI_MinimapMenu)
local rows = { menu:GetChildren() }
assert(menu:IsShown() and #rows == 2)
assert(rows[1]:GetAttribute("macrotext") == "/click CharacterMicroButton" and rows[2]:GetAttribute("macrotext") == "/flareui")
menu.mouseOver = true
ui:emit("GLOBAL_MOUSE_DOWN")
assert(menu:IsShown())
rows[1]:Click()
ui:flushTimers()
assert(not menu:IsShown())
ui.combat = true
surface:RunScript("OnMouseUp", "MiddleButton")
assert(not menu:IsShown() and #ui.errors == 1)
ui.combat = false

-- the shape is known before Init: addons place their own buttons before FlareUI's PLAYER_LOGIN
assert(square.shapeBeforeInit == "SQUARE", "square map: SQUARE before Init")

-- an addon's own button (not LibDBIcon) that redraws itself on the round path, at load and on its drop
do
    local own = env.CreateFrame("Button", "LFGForeverMinimapButton", map)
    own:SetSize(31, 31)
    own:SetScript("OnClick", noop)
    local function Place(angle)
        local r = math.rad(angle)
        own:ClearAllPoints()
        own:SetPoint("CENTER", map, "CENTER", math.cos(r) * 126.5, math.sin(r) * 126.5)
    end
    local saved = 200
    own:SetScript("OnDragStart", function(self) self:SetScript("OnUpdate", function() Place(135) end) end)
    own:SetScript("OnDragStop", function(self) self:SetScript("OnUpdate", nil); saved = 135; Place(saved) end)
    Place(saved)
    minimap.AdoptOwnButtons()
    local _, _, _, x, y = own:GetPoint(1)
    assert(y < -100, "adopted into the packed row along the bottom")
    own:RunScript("OnDragStart")
    own:RunScript("OnUpdate", 0.1)
    own:RunScript("OnDragStop")
    assert(math.abs(db.buttonSpots.LFGForeverMinimapButton - 135) < 0.01, "the drop's angle is saved, not the row's spot")
    local _, _, _, dropX, dropY = own:GetPoint(1)
    Place(saved)   -- its own placing after a reload
    local _, _, _, x2, y2 = own:GetPoint(1)
    assert(x2 == dropX and y2 == dropY, "back on its square spot after a reload")
    assert(math.abs(x2 - math.cos(math.rad(135)) * 126.5) > 1, "not on the round path")
    db.buttonSpots.LFGForeverMinimapButton = nil
    own:Hide()
end
-- Whisper Messenger's button is adopted too (rudy.txt 12-14)
do
    local whisper = env.CreateFrame("Button", "WhisperMessengerMinimapIcon", map)
    whisper:SetSize(31, 31)
    whisper:SetScript("OnClick", noop)
    whisper:SetPoint("CENTER", map, "CENTER", 0, 126.5)
    minimap.AdoptOwnButtons()
    local _, _, _, _, y = whisper:GetPoint(1)
    assert(y < -100, "Whisper Messenger's button: in the packed row")
    whisper:Hide()
end
-- Wardrobe Forever's button is adopted too (rudy.txt 12-14)
do
    local wardrobe = env.CreateFrame("Button", "WardrobeMinimapButton", map)
    wardrobe:SetSize(31, 31)
    wardrobe:SetScript("OnClick", noop)
    wardrobe:SetPoint("CENTER", map, "CENTER", math.cos(math.rad(200)) * 76, math.sin(math.rad(200)) * 76)
    minimap.AdoptOwnButtons()
    local _, _, _, _, y = wardrobe:GetPoint(1)
    assert(y < -100, "Wardrobe Forever's button: in the packed row")
    wardrobe:Hide()
end

local flare = assert(minimap.flareButton)
flare:Click()
assert(square.settingsClicks == 1)
flare:RunScript("OnDragStart")
flare:RunScript("OnUpdate", 0.2)
flare:RunScript("OnDragStop")
assert(db.buttonSpots.FlareUI and not flare:GetScript("OnUpdate"))
flare:Click("RightButton")
assert(db.flareButton == false and not flare:IsShown())

local scanFinished = 0
local wantedMask = minimap.SquareMask()
map:AdjustPointsOffset(23, -17)
assert(map.mask:find("Empty", 1, true) and not minimap.Back:IsShown() and not surface.wheelEnabled)
assert(minimap.AfterScan("test", function() scanFinished = scanFinished + 1 end))
map:AdjustPointsOffset(-23, 17)
ui.time = env.GetTime() + 1
ui:flushTimers()
assert(scanFinished == 1 and map.mask == wantedMask and minimap.Back:IsShown() and surface.wheelEnabled)

local home = map:GetParent()
local away = env.CreateFrame("Frame", nil, env.UIParent)
map:SetParent(away)
ui:flushTimers()
assert(minimap.MapAway())
assert(not minimap.Back:IsShown(), "reparenting the map away hides the opaque backing")
assert(minimap.Frame:IsShown(), "stationary border stays visible while map is reparented away")
map:Hide()
assert(not minimap.Back:IsShown() and not minimap.Frame:IsShown())
map:Show()
assert(not minimap.Back:IsShown() and minimap.Frame:IsShown(), "OnShow while away must not restore backing")
map:SetMaskTexture("FarmHud")
assert(map.mask == "FarmHud", "the HUD keeps its own terrain while borrowing the map")
do
    -- our click area and fades stay off the HUD's map
    local scale
    local meta = getmetatable(map).__index
    local old = meta.SetIconScale
    meta.SetIconScale = function(_, value) scale = value end
    minimap:SetIconsFaded(true)
    assert(scale ~= 0, "its dots show whatever our fade is")
    minimap:SetMapFaded(true)
    assert(map.mask == "FarmHud")
    minimap:SetMapFaded(false)
    minimap:SetIconsFaded(false)
    meta.SetIconScale = old
end
do
    -- the badge: an addon that has the map docks it itself; ours stands aside (Audit 12-16 M2)
    local sun = env.MinimapCluster.DielFrame
    sun:SetParent(away)
    sun:ClearAllPoints()
    sun:SetPoint("TOPLEFT", away, "TOPLEFT", 3, -3)
    ui.time = env.GetTime() + 1
    ui:flushTimers()
    assert(sun:GetParent() == away and select(4, sun:GetPoint(1)) == 3, "the badge stays where the map addon put it")
end
map:SetParent(home)
ui:flushTimers()
ui:flushTimers()
assert(not minimap.MapAway() and map.mask == wantedMask)
assert(env.MinimapCluster.DielFrame:GetParent() == env.MinimapCluster.MinimapContainer, "the badge comes home with the map")
assert(minimap.Back:IsShown() and minimap.Frame:IsShown(), "returning home restores backing and border")
-- returning home while hidden keeps both hidden until shown again
map:SetParent(away)
ui:flushTimers()
map:Hide()
map:SetParent(home)
ui:flushTimers()
ui:flushTimers()
assert(not minimap.Back:IsShown() and not minimap.Frame:IsShown(), "hidden return keeps art hidden")
map:Show()
assert(minimap.Back:IsShown() and minimap.Frame:IsShown(), "normal show restores backing and border")
map:Hide()
assert(not minimap.Back:IsShown() and not minimap.Frame:IsShown(), "normal hide hides backing and border")
map:Show()
assert(minimap.Back:IsShown() and minimap.Frame:IsShown())

-- a Shared Media map border: the Info Bar's plates are boxes in it, under the cells
do
    db.infoBarBox, db.squareBorder = true, "Pixel Edge"
    minimap:Refresh()
    local box = assert(bar.Boxes)[1]
    assert(box:IsShown() and not bar.Plates[1]:IsShown())
    assert(not bar.Boxes[2]:IsShown())                  -- one box for the run of three cells
    assert(box:GetBackdrop().edgeFile == "Media/Pixel Edge")
    assert(box:GetBackdrop().edgeSize == math.min(minimap.SquareBorder().edge, bar:GetHeight() / 2))
    assert(box:GetFrameLevel() < bar:GetFrameLevel())
    db.infoBarBox = false                               -- Show Box off: the text alone
    minimap:Refresh()
    assert(not box:IsShown() and not bar.Plates[1]:IsShown())
    db.infoBarBox, db.squareBorder = true, "thin"       -- FlareUI's own borders keep the plate
    minimap:Refresh()
    assert(bar.Plates[1]:IsShown() and not box:IsShown())
end

db.style = "round"
minimap:Refresh()
assert(minimap.IsSquare(), "style changes wait for reload")
db.clockStats = true
env.GameTooltip:SetOwner(env.TimeManagerClockButton, "ANCHOR_TOP")
env.GameTime_UpdateTooltip()
assert(env.GameTooltip.lines[1] == "Framerate: 60 fps" and env.GameTooltip.lines[3] == "Latency (World): 38 ms")

local round = setup("round", true)
local roundMap, roundMinimap = round.map, round.minimap
assert(not roundMinimap.IsSquare() and not roundMinimap.Frame and roundMap:GetWidth() == 200)
assert(round.ui.env.GetCVarBool("rotateMinimap") and round.ui.env.GetMinimapShape() == "ROUND")
assert(round.shapeBeforeInit == "ROUND", "round map: the earlier answer stands before Init too")
-- once the settings are read, a round map gives the global back (OpenMap - MiniMap stands aside for
-- any GetMinimapShape of another addon's: #313); a square one keeps it
local ours = round.ui.env.GetMinimapShape
round.ns.MinimapShapeSettled()
assert(round.ui.env.GetMinimapShape ~= ours and round.ui.env.GetMinimapShape() == "ROUND", "round: the global goes back")
local squareShape, savedStyle = env.GetMinimapShape, square.db.style
square.db.style = "square"
square.ns.MinimapShapeSettled()
assert(env.GetMinimapShape == squareShape and env.GetMinimapShape() == "SQUARE", "square: FlareUI keeps it")
square.db.enabled = false
square.ns.MinimapShapeSettled()
assert(env.GetMinimapShape() == "ROUND", "switched off: the global goes back")
square.db.enabled, square.db.style = true, savedStyle
env.GetMinimapShape = squareShape
assert(round:barText("20/22") and not round:barText("1|A:coin-gold:") and not round:barText("15%"))
roundMap:SetMaskTexture("Player round mask")
roundMinimap:SetMapFaded(true)
roundMinimap:SetMapFaded(false)
assert(roundMap.mask == "Player round mask")
assert(round.ui.env.ObjectiveTrackerFrame:GetScale() == 200 / 288)
round.db.infoBar.center = "none"
roundMinimap:Refresh()
assert(not round.bar:IsShown())
local rui, renv = round.ui, round.ui.env
local finder, vehicle, durability = renv.FlareUIFinderEye, renv.FlareUIVehicleExit, renv.FlareUIDurability
local nativeEye, nativeExit = renv.QueueStatusButton, renv.MainMenuBarVehicleLeaveButton
assert(not finder:IsShown() and not vehicle:IsShown() and not durability:IsShown())
assert(nativeEye:GetAlpha() == 0 and nativeExit:GetAlpha() == 0 and renv.DurabilityFrame:GetAlpha() == 0)
assert(not nativeEye.Selection:IsMouseEnabled() and not nativeExit.Selection:IsMouseEnabled())
nativeEye:Show()
nativeEye.Eye:StartSearchingAnimation()
assert(finder:IsShown() and finder.Eye.animation == "searching" and finder:GetAttribute("clickbutton1") == nativeEye)
finder:RunScript("OnEnter")
assert(renv.QueueStatusFrame:IsShown() and select(2, renv.QueueStatusFrame:GetPoint()) == finder)
finder:RunScript("OnLeave")
assert(not renv.QueueStatusFrame:IsShown())

rui.canExit, rui.onTaxi = true, true
round.ns.MinimapVehicle.Update()
assert(vehicle:IsShown() and vehicle:GetAttribute("clickbutton1") == nativeExit)
assert(vehicle:GetScale() == round.ns.MinimapEye.ROUND_SCALE)
vehicle:RunScript("OnMouseDown")
assert(vehicle.Icon:GetTexture():find("Exit-Down", 1, true))
vehicle:RunScript("OnEnter")
assert(renv.GameTooltip.lines[1] == "Land early" and renv.GameTooltip.lines[2] == "Exit at the next stop")
vehicle:RunScript("OnLeave")
assert(not renv.GameTooltip:IsShown())

rui.durability = 2
rui:emit("UPDATE_INVENTORY_ALERTS")
assert(durability:IsShown() and durability.level == 2)
durability:RunScript("OnEnter")
assert(renv.GameTooltip.lines[2] == "Broken")
assert(select(4, finder:GetPoint()) ~= select(4, vehicle:GetPoint())
    and select(4, vehicle:GetPoint()) ~= select(4, durability:GetPoint()), "three visible icons use distinct spots")
round.cluster:SetAlpha(0.4)
assert(finder:GetAlpha() == 0.4 and vehicle:GetAlpha() == 0.4 and durability:GetAlpha() == 0.4)
do
    -- a node addon's scan slides the round map: the edge icons wait until it is home
    local function Spot(f) return select(4, f:GetPoint()), select(5, f:GetPoint()) end
    local vx, vy = Spot(vehicle)
    local dx, dy = Spot(durability)
    local left = roundMap.left
    roundMap.left = (left or 0) + 300
    roundMap:AdjustPointsOffset(300, 0)
    round.ns.MinimapVehicle.PlaceNow()
    round.ns.MinimapDurability.PlaceNow()
    assert(Spot(vehicle) == vx and Spot(durability) == dx, "mid-scan: the icons stay where they were")
    roundMap.left = left
    roundMap:AdjustPointsOffset(-300, 0)
    rui.time = renv.GetTime() + 1
    rui:flushTimers()
    assert(Spot(vehicle) == vx and select(2, Spot(vehicle)) == vy, "home: the vehicle icon is placed again")
    assert(Spot(durability) == dx and select(2, Spot(durability)) == dy, "home: the durability icon is placed again")
end
nativeEye:Hide()
rui:flushTimers()
assert(not finder:IsShown() and finder:GetAttribute("clickbutton1") == renv.LFDMicroButton)
rui.combat = true
round.db.vehicleExit = false
round.ns.MinimapVehicle.Update()
assert(vehicle:IsShown() and nativeExit:GetAlpha() == 0, "combat defers the secure swap as a unit")
rui.combat = false
rui:emit("PLAYER_REGEN_ENABLED")
assert(not vehicle:IsShown() and nativeExit:GetAlpha() == 1 and nativeExit.Selection:IsMouseEnabled())
roundMap:Hide()
assert(not durability:IsShown())
roundMap:Show()
assert(durability:IsShown())
rui.durability, rui.editing = 0, true
renv.EventRegistry:TriggerEvent("EditMode.Enter")
assert(finder:IsShown() and durability:IsShown(), "Edit Mode previews inactive icons")
rui.editing = false
renv.EventRegistry:TriggerEvent("EditMode.Exit")
assert(not finder:IsShown() and not durability:IsShown())
round.db.durability, round.db.finderEye = false, false
round.ns.MinimapDurability.Update()
round.ns.MinimapEye.Update()
-- Edit Mode's sliders: the icons on the map's edge stand on the screen, so they are placed again as the map changes
do
    local placed = 0
    for _, module in ipairs({ round.ns.MinimapEye, round.ns.MinimapVehicle, round.ns.MinimapDurability }) do
        assert(module.initialized)
        local place = module.Place
        module.Place = function(...) placed = placed + 1 module.Place = place return place(...) end
    end
    round.cluster:SetEditModeScale(1.1)
    assert(placed == 3, "all three follow the map: " .. placed)
end
assert(renv.DurabilityFrame:GetAlpha() == 1 and nativeEye:GetAlpha() == 1)
-- a Shared Media border on the square map: laid out as Thick, at 16 px
do
    local MMx = round.ns.Minimap
    local spec = MMx.CustomBorderSpec("Pixel Edge")
    local thick = MMx.SQUARE_BORDERS.thick
    assert(spec and spec.lsm == "Pixel Edge" and spec.style.flare == spec)
    assert(spec.edge == 16 and spec.grow == thick.grow and spec.mask == thick.mask)
    assert(MMx.CustomBorderSpec("thin") == nil and MMx.CustomBorderSpec("Not There") == nil)
    assert(MMx.CustomBorderSpec("Pixel Edge") == spec, "made once")
end
-- a lifted button's child frames go with it, by as much as the button moved: an icon on a
-- child stayed under the border or the drawer, and a backdrop meant to sit under the icon keeps sitting under it
do
    local MMx = round.ns.Minimap
    local button = renv.CreateFrame("Button", nil, renv.UIParent)
    button:SetFrameStrata("MEDIUM")
    button:SetFrameLevel(5)
    local backdrop = renv.CreateFrame("Frame", nil, button)   -- one level under the icon, on purpose
    backdrop:SetFrameStrata("MEDIUM")
    backdrop:SetFrameLevel(4)
    local iconFrame = renv.CreateFrame("Frame", nil, button)
    iconFrame:SetFrameStrata("MEDIUM")
    iconFrame:SetFrameLevel(7)
    local inner = renv.CreateFrame("Frame", nil, iconFrame)
    inner:SetFrameStrata("MEDIUM")
    inner:SetFrameLevel(8)
    local above = renv.CreateFrame("Frame", nil, button)
    above:SetFrameStrata("DIALOG")
    above:SetFrameLevel(3)
    -- the lift: MEDIUM 5 to HIGH 20
    button:SetFrameStrata("HIGH")
    button:SetFrameLevel(20)
    MMx.RaiseChildren(button, "MEDIUM", 5)
    assert(backdrop:GetFrameStrata() == "HIGH" and backdrop:GetFrameLevel() == 19, "the backdrop stays under the button")
    assert(iconFrame:GetFrameStrata() == "HIGH" and iconFrame:GetFrameLevel() == 22, "the icon frame stays over it")
    assert(inner:GetFrameStrata() == "HIGH" and inner:GetFrameLevel() == 23, "and its own child, by as much")
    assert(above:GetFrameStrata() == "DIALOG" and above:GetFrameLevel() == 3, "a child already above is left alone")
    -- nothing moved: nothing happens (the lift runs again on every pass)
    MMx.RaiseChildren(button, "HIGH", 20)
    assert(backdrop:GetFrameLevel() == 19 and iconFrame:GetFrameLevel() == 22)
    -- (Questie's pins by name: never lifted or hooked)
    round.ns.MinimapBag = round.ns.MinimapBag or { PIN_NAMES = { "^Questie" } }   -- (the drawer's list)
    local pin = renv.CreateFrame("Button", "QuestieFrame12", renv.UIParent)
    assert(MMx.IsPinByName(pin) and not MMx.IsPinByName(button))
end
-- World map coordinates: restyled by default, yielded to Leatrix Maps and OpenMap
do
    local function worldMapCoordsStyled(loadedAddon)
        local c = setup("square")
        local e = c.ui.env
        local origLoaded = e.C_AddOns.IsAddOnLoaded
        e.C_AddOns.IsAddOnLoaded = function(name) return (loadedAddon and name == loadedAddon) or origLoaded(name) end
        local wm = e.CreateFrame("Frame", "WorldMapFrame", e.UIParent)
        local overlay = e.CreateFrame("Frame", nil, wm)
        overlay.PlayerCoords = e.CreateFrame("Frame", nil, overlay)
        overlay.PlayerCoords.Label = overlay.PlayerCoords:CreateFontString()
        overlay.CursorCoords = e.CreateFrame("Frame", nil, overlay)
        overlay.CursorCoords.Label = overlay.CursorCoords:CreateFontString()
        wm.overlayFrames = { overlay }
        c:loadAddon("Blizzard_WorldMap")
        return overlay.PlayerCoords.Label.FlareUI_Styled, overlay.CursorCoords.Label.FlareUI_Styled
    end
    local pDefault, cDefault = worldMapCoordsStyled(nil)
    assert(pDefault and cDefault, "world map coords restyled when no map addon is loaded")
    local pOpenMap, cOpenMap = worldMapCoordsStyled("OpenMap")
    assert(not pOpenMap and not cOpenMap, "world map coords yielded when OpenMap is loaded")
    local pLeatrix, cLeatrix = worldMapCoordsStyled("Leatrix_Maps")
    assert(not pLeatrix and not cLeatrix, "world map coords yielded when Leatrix_Maps is loaded")
end
-- a long zone name shrinks to fit the bar, never under 75%; a short one keeps its size
do
    local zoneText = env.MinimapZoneText
    local hadWidth, hadScale = zoneText.width, zoneText.SetTextScale
    zoneText.width = 120
    zoneText.SetTextScale = function(self, scale) self.textScale = scale end
    zoneText:SetText("Elwynn Forest")                -- 13 letters x 6 = 78 px
    assert(zoneText.textScale == 1, "fits: full size")
    zoneText:SetText("The Stockade Courtyard")       -- 22 x 6 = 132 px into 120
    assert(math.abs(zoneText.textScale - 120 / 132) < 1e-6, "a little long: shrinks just enough")
    zoneText:SetText(string.rep("x", 40))            -- 240 px: past the floor, the game cuts it
    assert(zoneText.textScale == 0.75, "far too long: stops at 75%")
    zoneText:SetText("Goldshire")
    assert(zoneText.textScale == 1, "a short name again: back to full size")
    zoneText.width, zoneText.SetTextScale = hadWidth, hadScale
end
print("PASS: minimap borders, info bar, pings, scanning, HUD handoff and edge icons")
