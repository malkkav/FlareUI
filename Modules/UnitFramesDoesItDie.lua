local _, ns = ...

--------------------------------------------------
-- DOESITDIE
-- With DoesItDie or DoesItDiePlus, its estimate on FlareUI's target and focus frames, which replace the Blizzard
-- frames it draws on: a mark for the damage the player's DoTs still have to deal, and a skull when that is
-- enough to kill. Numbers come from its public API; its marker and skull settings are followed, and a frame
-- it was pointed at by hand under its Advanced options is left to it.
-- Health can be secret, so Lua never compares it: status bars do (the method is DoesItDie's own, MIT).
--------------------------------------------------
local LEM = LibStub("FlareEditMode")

local DIE = {}
ns.UFDoesItDie = DIE

local UNITS = {
    target = { frame = "FlareUI_UF_Target", customBar = "customHealthBar" },
    focus = { frame = "FlareUI_UF_Focus", customBar = "customFocusHealthBar" },
}

local WHITE = "Interface\\Buttons\\WHITE8x8"
local SKULL = "Interface\\TargetingFrame\\UI-RaidTargetingIcon_8"
local MARK_COLOR = { 0.7, 0.3, 1, 0.55 }
local KILL_BAR_LENGTH = 10000           -- the skull rides a bar this long, clipped to its last few pixels
local KILL_ON_PORTRAIT = 0.6            -- of the portrait's width
local KILL_ON_BAR = 1.4                 -- of the health bar's height

local records = {}

-- The mark lies over the whole health bar with the same maximum, so it shares its scale. Above the bars and
-- their heal overlays, under the border and text.
local function Build(f)
    local rec = { frame = f }
    local mark = CreateFrame("StatusBar", nil, f)
    mark:SetAllPoints(f.Health)
    mark:SetFrameLevel(f:GetFrameLevel() + 3)
    mark:SetStatusBarTexture(WHITE)
    mark:SetStatusBarColor(MARK_COLOR[1], MARK_COLOR[2], MARK_COLOR[3], MARK_COLOR[4])
    mark:Hide()
    rec.mark = mark
    rec.edge = mark:CreateTexture(nil, "OVERLAY")
    rec.edge:SetColorTexture(1, 1, 1, 0.9)
    rec.edge:SetWidth(1)

    -- maximum = current health, value = damage: the fill only reaches the end when the damage is enough, and
    -- only the end shows through the window
    local window = CreateFrame("Frame", nil, f)
    window:SetClipsChildren(true)
    window:SetFrameLevel(f:GetFrameLevel() + 12)
    window:Hide()
    rec.window = window
    local killBar = CreateFrame("StatusBar", nil, window)
    killBar:SetPoint("RIGHT", window, "RIGHT")
    killBar:SetStatusBarTexture(WHITE)
    killBar:SetStatusBarColor(0, 0, 0, 0)
    rec.killBar = killBar
    rec.skull = killBar:CreateTexture(nil, "OVERLAY")
    rec.skull:SetTexture(SKULL)
    rec.skull:SetPoint("RIGHT", killBar:GetStatusBarTexture(), "RIGHT")
    return rec
end

-- The mark fills from the side the health does (Mirror), its edge at the far end
local function FollowFill(rec, direction)
    local reverse = rec.frame.Health:GetReverseFill() and true or false
    if direction == "rtl" then reverse = true elseif direction == "ltr" then reverse = false end
    if rec.reverse == reverse then return end
    rec.reverse = reverse
    rec.mark:SetReverseFill(reverse)
    local side = reverse and "LEFT" or "RIGHT"
    local fill = rec.mark:GetStatusBarTexture()
    rec.edge:ClearAllPoints()
    rec.edge:SetPoint("TOP", fill, "TOP" .. side)
    rec.edge:SetPoint("BOTTOM", fill, "BOTTOM" .. side)
end

-- On the portrait while it shows, else on the health bar's far end
local function PlaceSkull(rec)
    local f, window = rec.frame, rec.window
    local portrait = f.Portrait and f.Portrait:IsShown() and f.Portrait or nil
    local size
    if portrait then
        size = portrait:GetWidth() * KILL_ON_PORTRAIT
    else
        size = f.Health:GetHeight() * KILL_ON_BAR
    end
    if portrait == rec.placedOn and size == rec.placedSize and rec.reverse == rec.placedReverse then return end
    rec.placedOn, rec.placedSize, rec.placedReverse = portrait, size, rec.reverse
    window:ClearAllPoints()
    if portrait then
        window:SetPoint("CENTER", portrait, "CENTER")
    else
        local side = rec.reverse and "LEFT" or "RIGHT"
        window:SetPoint("CENTER", f.Health, side)
    end
    window:SetSize(size, size)
    rec.killBar:SetSize(KILL_BAR_LENGTH, size)
    rec.skull:SetSize(size, size)
end

local function HideRecord(rec)
    if not rec then return end
    rec.mark:Hide()
    rec.window:Hide()
end

-- Like DoesItDie's custom-frame resolver, accept a frame/region path, not merely nonblank text.
-- A stale path falls back to our bars without rewriting the user's setting; a late-created frame
-- takes over on the next refresh. Foreign frame fields can throw, so resolve under pcall.
local function ResolveCustomBar(path)
    if type(path) ~= "string" then return end
    local ok, bar = pcall(function()
        local value = _G
        for key in strtrim(path):gmatch("[^%.]+") do
            if not canaccessvalue(value) or type(value) ~= "table" then return end
            value = value[key]
        end
        if canaccessvalue(value) and type(value) == "table" and value ~= _G
            and type(value.GetObjectType) == "function" and type(value.GetWidth) == "function" then
            return value
        end
    end)
    if ok then return bar end
end

-- Keep the original integration first when both addons are loaded. Plus's root lookup omits
-- disabled modules; its legacy DoT global remains present even when the module is off.
local function Source()
    local api = _G.DoesItDie
    if api and type(api.GetRemainingDamage) == "function" and type(api.RegisterCallback) == "function" then
        return api, _G.DoesItDieDB, false
    end
    local root = _G.UsefulPlatesAndTooltips_API
    api = root and type(root.Get) == "function" and root.Get("DoT")
    if api and type(api.GetRemainingDamage) == "function" and type(api.RegisterCallback) == "function" then
        return api, _G.UsefulPlatesAndTooltips_DoTInfoDB, true
    end
end

local function Update(unit)
    local info = UNITS[unit]
    if not info then return end
    local rec = records[unit]
    local api, db, plus = Source()
    if not api then return HideRecord(rec) end
    local custom = type(db) == "table" and db[info.customBar]
    if plus then
        local settings = _G.UsefulPlatesAndTooltipsDB
        local paths = type(settings) == "table" and settings.frames
        custom = type(paths) == "table" and paths[unit]
    end
    local handOver = ResolveCustomBar(custom)
    local off = handOver or (unit == "focus" and type(db) == "table" and db.focusMode == "off")
    if off or ns.EditPreviewing() then return HideRecord(rec) end

    local exists, dead = UnitExists(unit), UnitIsDead(unit)
    if not canaccessvalue(exists) or not exists or (canaccessvalue(dead) and dead) then return HideRecord(rec) end
    local damage, count = api.GetRemainingDamage(unit)
    if not count or count == 0 then return HideRecord(rec) end

    if not rec then
        local f = _G[info.frame]
        if not (f and f.Health) then return end
        rec = Build(f)
        records[unit] = rec
    end
    local direction = plus and type(db) == "table" and db[unit == "target" and "fillDirection" or "plateFillDirection"]
    FollowFill(rec, direction)
    PlaceSkull(rec)
    local showMark = not (type(db) == "table" and db.showMarkers == false)
    local showSkull = not (type(db) == "table" and db.showSkull == false)
    if plus and type(db) == "table" then
        if unit == "target" then
            showMark = showMark and db.targetMarkers ~= false
        else
            -- In Plus, the focus icon belongs to its marker mode; showSkull is target-only.
            showSkull = showMark and db.focusMode == "markerIcon"
        end
    end
    -- (secret numbers go into the bars unread)
    local ok = pcall(rec.mark.SetMinMaxValues, rec.mark, 0, UnitHealthMax(unit))
        and pcall(rec.mark.SetValue, rec.mark, damage)
        and pcall(rec.killBar.SetMinMaxValues, rec.killBar, 0, UnitHealth(unit))
        and pcall(rec.killBar.SetValue, rec.killBar, damage)
    if not ok then return HideRecord(rec) end
    rec.mark:SetShown(showMark)
    rec.window:SetShown(showSkull)
end

function DIE:Refresh()
    for unit in pairs(UNITS) do Update(unit) end
end

local EVENT_UNITS = { PLAYER_TARGET_CHANGED = "target", PLAYER_FOCUS_CHANGED = "focus" }

local loader = CreateFrame("Frame")
local advancedDefaults = {}
local advancedFocusRetry

local function AdvancedFocusError(err, retry)
    if InCombatLockdown() then
        advancedFocusRetry = retry
        loader:RegisterEvent("PLAYER_REGEN_ENABLED")
    elseif ns.LogError then
        ns.LogError("Does It Die Advanced focus", err)
    end
end

-- Advanced 1.3.7 has no focus widget API. Find its anonymous UIParent host by its kill icon's
-- anchor to our focus bar, then verify the four cumulative bars and their native segment clips.
local function IsAdvancedFocusHost(host)
    return not host:IsForbidden() and not host:GetName() and host:GetObjectType() == "Frame"
end

local function AdvancedFocusWidgets(host, health)
    if host.GetNumChildren and host:GetNumChildren() ~= 2 then return end
    local marker, icon, extra = host:GetChildren()
    if not (marker and icon) or extra then return end
    if icon:GetObjectType() == "StatusBar" then marker, icon = icon, marker end
    if marker:GetObjectType() ~= "StatusBar" or marker:GetName() or marker:GetReverseFill()
        or icon:GetObjectType() ~= "Frame" or select(2, icon:GetPoint()) ~= health then return end
    local _, anchor = marker:GetPoint()
    if anchor and anchor ~= health then return end

    local bars, clips, children = {}, {}, { marker:GetChildren() }
    for _, child in ipairs(children) do
        if child:GetObjectType() == "StatusBar" then
            local fill = child:GetStatusBarTexture()
            if fill then bars[fill] = child end
        elseif child:GetObjectType() == "Frame" and child:GetNumPoints() == 2 then
            local anchors = {}
            for i = 1, 2 do
                local point, relative, corner = child:GetPoint(i)
                if point then anchors[point] = { relative, corner } end
            end
            local start, finish = anchors.TOPLEFT, anchors.BOTTOMRIGHT
            local texture, other = child:GetRegions()
            if start and start[1] and finish and finish[2] == "BOTTOMRIGHT"
                and texture and not other and texture:GetObjectType() == "Texture" then
                clips[start[1]] = { clip = child, texture = texture, fill = finish[1], startCorner = start[2] }
            end
        end
    end

    local segments, start = {}, marker
    for i = 1, 4 do
        local segment = clips[start]
        local bar = segment and bars[segment.fill]
        if not bar or segment.startCorner ~= (i == 1 and "TOPLEFT" or "TOPRIGHT") then return end
        segment.bar, segments[i] = bar, segment
        bars[segment.fill] = nil
        start = segment.fill
    end
    if not next(bars) then return marker, icon, segments end
end

local function MirrorAdvancedFocus(health, marker, icon, segments)
    local start = marker
    for i, segment in ipairs(segments) do
        -- Keep each tiled texture full-width. A mask can follow the fill endpoints without
        -- re-anchoring the native clip frame to a potentially secret-sized fill texture.
        local mask = marker:CreateMaskTexture()
        mask:SetTexture(WHITE, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetPoint("TOPRIGHT", start, i == 1 and "TOPRIGHT" or "TOPLEFT")
        mask:SetPoint("BOTTOMLEFT", segment.fill, "BOTTOMLEFT")
        segment.mask, start = mask, segment.fill
    end

    local applied, anchor = false, select(2, icon:GetPoint())
    local function Apply(reverse)
        for _, segment in ipairs(segments) do
            segment.bar:SetReverseFill(reverse)
            local texture = segment.texture
            if reverse then
                texture:SetParent(marker)
                if not segment.masked then
                    texture:AddMaskTexture(segment.mask)
                    segment.masked = true
                end
            else
                if segment.masked then
                    texture:RemoveMaskTexture(segment.mask)
                    segment.masked = nil
                end
                texture:SetParent(segment.clip)
            end
            texture:SetAllPoints(marker)
        end
        marker:SetReverseFill(reverse)
    end
    local function Sync()
        if not canaccessvalue(anchor) then return end
        local reverse = anchor == health and health:GetReverseFill()
        if reverse == applied then return end
        local ok, err = pcall(Apply, reverse)
        if ok then
            applied = reverse
        else
            pcall(Apply, applied)
            AdvancedFocusError(err, Sync)
        end
    end
    hooksecurefunc(health, "SetReverseFill", Sync)
    -- Advanced reuses the marker when its custom path changes and reanchors the icon with it.
    hooksecurefunc(icon, "SetPoint", function(_, _, relative)
        anchor = relative
        Sync()
    end)
    Sync()
end

local function WatchAdvancedFocus(health, db)
    local elapsed, hosts = 0, nil
    loader:SetScript("OnUpdate", function(self, delta)
        elapsed = elapsed + delta
        if elapsed < 0.25 then return end
        elapsed = 0
        local exists = UnitExists("focus")
        if not canaccessvalue(exists) or not exists or db.focusMode == "off" or db.showMarkers == false
            or not health:GetReverseFill() or ResolveCustomBar(db.customFocusHealthBar) ~= health then return end

        -- Advanced creates its host at load time and adds widgets on the first damage estimate.
        -- Collect the anonymous hosts once, then look for the marker among them until it appears.
        if not hosts then
            hosts = {}
            for _, host in ipairs({ UIParent:GetChildren() }) do
                local ok, candidate = pcall(IsAdvancedFocusHost, host)
                if ok and candidate then hosts[#hosts + 1] = host end
            end
        end
        for _, host in ipairs(hosts) do
            local ok, marker, icon, segments = pcall(AdvancedFocusWidgets, host, health)
            if ok and marker then
                local function Install()
                    local installed, err = pcall(MirrorAdvancedFocus, health, marker, icon, segments)
                    if not installed then AdvancedFocusError(err, Install) end
                end
                Install()
                self:SetScript("OnUpdate", nil)
                return
            end
        end
    end)
end

-- Advanced renders its own markers through custom frame paths. Supply session defaults after the unit frames
-- are built, before Advanced attaches on entering the world. The regular and Plus API integrations take priority.
function DIE:AttachAdvanced()
    local db = _G.DoesItDieAdvancedDB
    if type(db) ~= "table" or Source() then return end
    for _, info in pairs(UNITS) do
        local key, frame = info.customBar, _G[info.frame]
        local previous = db[key]
        if frame and frame.Health and (previous == nil or (type(previous) == "string" and strtrim(previous) == "")) then
            local path = info.frame .. ".Health"
            advancedDefaults[key] = { db = db, previous = previous, path = path }
            db[key] = path
        end
    end
    if next(advancedDefaults) then loader:RegisterEvent("PLAYER_LOGOUT") end
    local focus = _G[UNITS.focus.frame]
    if focus and focus.Health then WatchAdvancedFocus(focus.Health, db) end
end

loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self, event, arg)
    if event == "PLAYER_LOGIN" then
        self:UnregisterEvent("PLAYER_LOGIN")
        local api = Source()
        if not api then return end
        api.RegisterCallback("FlareUI", function(_, unit) Update(unit) end)
        self:RegisterEvent("PLAYER_ENTERING_WORLD")
        self:RegisterEvent("PLAYER_TARGET_CHANGED")
        self:RegisterEvent("PLAYER_FOCUS_CHANGED")
        self:RegisterUnitEvent("UNIT_HEALTH", "target", "focus")
        self:RegisterUnitEvent("UNIT_MAXHEALTH", "target", "focus")
        LEM:RegisterCallback("enter", function() DIE:Refresh() end)
        LEM:RegisterCallback("exit", function() DIE:Refresh() end)
        ns.OnEditFight(function() DIE:Refresh() end)
        DIE:Refresh()
    elseif event == "PLAYER_LOGOUT" then
        for key, entry in pairs(advancedDefaults) do
            if entry.db[key] == entry.path then entry.db[key] = entry.previous end
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        self:UnregisterEvent(event)
        local retry = advancedFocusRetry
        advancedFocusRetry = nil
        if retry then retry() end
    elseif event == "PLAYER_ENTERING_WORLD" then
        DIE:Refresh()
    else
        Update(EVENT_UNITS[event] or arg)
    end
end)
