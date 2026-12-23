local _, ns = ...
local L = ns.L

--------------------------------------------------
-- TOTEMS
-- Blizzard's TotemFrame lives in the parked PlayerFrame, so it moves onto FlareUI Totems, an Edit Mode
-- frame with a size and totems per row. Blizzard's code still runs it.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Totems = ns.Totems or {}
local TOT = ns.Totems
ns.modules["Totems"] = TOT

--------------------------------------------------
-- 2. UPVALUES / CONSTANTS
--------------------------------------------------
local LEM = LibStub("FlareEditMode")
local ipairs = ipairs
local math_floor, math_ceil, math_max, math_min = math.floor, math.ceil, math.max, math.min
local table_sort = table.sort

-- under the player frame, beside the pet frame
local DEFAULT_POSITION = { point = "BOTTOM", x = -361, y = 270 }
local DEFAULT_SIZE, DEFAULT_PER_ROW = 90, 4
-- Blizzard's totem button geometry (TotemButtonTemplate)
local BUTTON, ICON, RING = 37, 22, 30
local COL_STEP, ROW_STEP, TEXT_BELOW = 31, 42, 7
local MAX = _G.MAX_TOTEMS or 4
local PREVIEW_ICONS = { "Spell_Nature_StoneSkinTotem", "Spell_Fire_SearingTotem",
                        "Spell_Nature_ManaRegenTotem", "Spell_Nature_GroundingTotem" }
-- (in the unit frames' style: bare seconds, m and h; TOT.UnitTimer)
local PREVIEW_TIMES = { "2m", "52", "5m", "12" }

local holder

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.unitframes
end

local function GetSettings()
    local db = GetDb()
    if not db then return DEFAULT_SIZE / 100, DEFAULT_PER_ROW end
    db.totems = db.totems or {}
    local size = db.totems.size or DEFAULT_SIZE
    local perRow = math_max(1, math_min(MAX, db.totems.perRow or DEFAULT_PER_ROW))
    return size / 100, perRow
end

--------------------------------------------------
-- 3. POSITION (per Edit Mode layout)
--------------------------------------------------
local function GetLayoutStore(layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.totemLayouts = db.totemLayouts or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(db.totemLayouts, layoutName)
end

local function ApplyPosition(layoutName)
    if not holder then return end
    local store = GetLayoutStore(layoutName)
    local pos = (store and store.point) and store or DEFAULT_POSITION
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
end

local function OnFrameMoved(_, layoutName, point, x, y)
    local store = GetLayoutStore(layoutName)
    if not store then return end
    store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
end

--------------------------------------------------
-- 4. GRID (slot n, perRow to a row, rows going down; offsets in the scaled frame's units)
--------------------------------------------------
-- Rows keep room for the time only while it shows under the icons; otherwise they close up to the
-- columns' spacing
local function TimerBelow()
    local db = GetDb()
    local totems = db and db.totems
    return (totems and totems.timer or "none") == "below"
end

local function RowStep()
    return TimerBelow() and ROW_STEP or COL_STEP
end

-- Growth: which way the totems go from the first one. Right (the default) and Left fill rows that
-- stack downwards; Down and Up fill columns side by side (Totems per Row then counts down a column).
-- Left and Up start at the far edge of the full grid, so the first totem keeps its spot.
local function Growth()
    local db = GetDb()
    local grow = db and db.totems and db.totems.grow
    return (grow == "BACK" or grow == "DOWN" or grow == "UP") and grow or "FORWARD"
end

-- columns and rows of the full grid (MAX totems)
local function GridSize(perRow)
    local lines = math_ceil(MAX / perRow)
    local grow = Growth()
    if grow == "DOWN" or grow == "UP" then return lines, perRow end
    return perRow, lines
end

local function SlotOffset(n, perRow)
    local along = (n - 1) % perRow
    local across = math_floor((n - 1) / perRow)
    local cols, rows = GridSize(perRow)
    local grow = Growth()
    local col, row
    if grow == "BACK" then col, row = cols - 1 - along, across
    elseif grow == "DOWN" then col, row = across, along
    elseif grow == "UP" then col, row = across, rows - 1 - along
    else col, row = along, across end
    return col * COL_STEP, -row * RowStep()
end

local function PlaceInGrid(buttons, parent, perRow)
    for n, button in ipairs(buttons) do
        local x, y = SlotOffset(n, perRow)
        button:ClearAllPoints()
        button:SetPoint("TOPLEFT", parent, "TOPLEFT", x, y)
    end
end

local function ByLayoutIndex(a, b) return (a.layoutIndex or 0) < (b.layoutIndex or 0) end

-- Aura Swipe and Aura Timer, as on the Buffs & Debuffs icons: the swipe over the icon,
-- round the ring, both (one disc over icon and ring) or none; the time under the icon, along its
-- bottom, in its middle or not at all. On Blizzard's own buttons, and on the Edit Mode samples.
local MEDIA = "Interface\\AddOns\\FlareUI\\Media\\Auras\\"
local SWIPE_ROUND = MEDIA .. "BorderRoundThick"
local SWIPE_EDGE = MEDIA .. "Edge"
local SWIPE_DISC = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
-- Aura Icon Shape, as on the Buffs & Debuffs icons: Round is Blizzard's ring, Square their border
-- (Auras.lua), a little smaller than the ring so the row keeps its gaps
local SQUARE = { SIZE = 28, INSET = 28 * 6 / 128 * 6 / 7, BORDER = MEDIA .. "IconBorder", MASK = MEDIA .. "IconMask",
                 SWIPE = MEDIA .. "BorderThick", CROP = 0.08,
                 TINT = { ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b } }   -- (the action bars' border colour)
SQUARE.OPENING = SQUARE.SIZE - 2 * SQUARE.INSET
local function TotemLook()
    local db = GetDb()
    local t = db and db.totems or {}
    return t.swipe or "both", t.timer or "none", t.shape == "square"
end

-- frame: what the icon's size is set on; art: the icon; mask: its round mask; ring: the ring's art. Only a
-- change of shape touches Blizzard's button. Returns what stands in for the ring.
local function ShapeTotem(button, frame, art, mask, ring, square)
    local p = button.FlareUI_Square
    if not (square or p) or not (frame and art and mask) then return ring end
    if not p then
        p = { border = button:CreateTexture(nil, "OVERLAY"), mask = button:CreateMaskTexture() }
        p.border:SetSize(SQUARE.SIZE, SQUARE.SIZE)
        p.border:SetPoint("CENTER")
        p.border:SetTexture(SQUARE.BORDER)
        p.border:SetVertexColor(SQUARE.TINT[1], SQUARE.TINT[2], SQUARE.TINT[3])
        p.mask:SetTexture(SQUARE.MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        p.mask:SetAllPoints(p.border)
        button.FlareUI_Square = p
    end
    if p.on ~= square then
        p.on = square
        art:RemoveMaskTexture(square and mask or p.mask)
        art:AddMaskTexture(square and p.mask or mask)
        local crop = square and SQUARE.CROP or 0
        art:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
        frame:SetSize(square and SQUARE.OPENING or ICON, square and SQUARE.OPENING or ICON)
        ring:SetAlpha(square and 0 or 1)
        p.border:SetShown(square)
    end
    return square and p.border or ring
end

-- the swipe's art: the part of its file that is drawn (Blizzard's buttons have the round mask's)
local function SwipeRange(cd, square, edge)
    if not CreateVector2D then return end
    if square then
        cd:SetTexCoordRange(CreateVector2D(edge, edge), CreateVector2D(1 - edge, 1 - edge))
        cd.FlareUI_Range = true
    elseif cd.FlareUI_Range then
        cd.FlareUI_Range = nil
        local info = C_Texture.GetAtlasInfo("CircleMask")
        if info then
            cd:SetTexCoordRange(CreateVector2D(info.leftTexCoord, info.topTexCoord), CreateVector2D(info.rightTexCoord, info.bottomTexCoord))
        end
    end
end

-- button: the totem button; cd: its cooldown; text: its time; ring: its border art; frame, art, mask: its
-- icon (ShapeTotem)
local function StyleTotem(button, cd, text, ring, frame, art, mask)
    local swipe, timer, square = TotemLook()
    ring = ShapeTotem(button, frame, art, mask, ring, square)
    if cd then
        SwipeRange(cd, square, swipe == "icon" and 6 / 128 * 6 / 7 or 0)
    end
    if cd and square then
        local whole = swipe == "border" or swipe == "both"
        cd:ClearAllPoints()
        cd:SetPoint("CENTER", button, "CENTER")
        cd:SetSize(whole and SQUARE.SIZE or SQUARE.OPENING, whole and SQUARE.SIZE or SQUARE.OPENING)
        cd:SetFrameLevel(button:GetFrameLevel() + (whole and 3 or 1))
        cd:SetUseCircularEdge(false)
        cd:SetDrawSwipe(swipe ~= "none")
        cd:SetDrawEdge(swipe == "icon" or swipe == "both")
        if swipe ~= "none" then
            cd:SetSwipeTexture(swipe == "border" and SQUARE.SWIPE or SQUARE.MASK)
            cd:SetSwipeColor(0, 0, 0, swipe == "icon" and 0.82 or 0.7)
            cd:SetEdgeTexture(SWIPE_EDGE, 1, 1, 1, 1)
            if cd.SetEdgeScale then cd:SetEdgeScale(1.6) end
        end
    elseif cd then
        cd:ClearAllPoints()
        -- Blizzard draws the ring art 1 px right and 1.5 px down of the icon: only the ring swipe follows
        -- it. A disc stays on the icon at the icon's size, or it reads as a shadow growing bottom right.
        local onRing = swipe == "border"
        cd:SetPoint("CENTER", onRing and ring or button, "CENTER")
        cd:SetSize(onRing and RING or ICON, onRing and RING or ICON)
        cd:SetFrameLevel(button:GetFrameLevel() + ((onRing or swipe == "both") and 3 or 1))
        cd:SetUseCircularEdge(true)
        if swipe == "none" then
            cd:SetDrawSwipe(false)
            cd:SetDrawEdge(false)
        elseif swipe == "border" then
            cd:SetDrawSwipe(true)
            cd:SetDrawEdge(false)
            cd:SetSwipeTexture(SWIPE_ROUND)
            cd:SetSwipeColor(0, 0, 0, 0.7)
        else
            cd:SetDrawSwipe(true)
            cd:SetSwipeTexture(SWIPE_DISC)
            cd:SetSwipeColor(0, 0, 0, swipe == "both" and 0.7 or 0.82)
            cd:SetDrawEdge(true)
            cd:SetEdgeTexture(SWIPE_EDGE, 1, 1, 1, 1)
            if cd.SetEdgeScale then cd:SetEdgeScale(1.6) end
        end
    end
    if text then
        -- the time on a layer of its own, above the swipe (Blizzard keeps writing it)
        local layer = button.FlareUI_TextLayer
        if not layer then
            layer = CreateFrame("Frame", nil, button)
            layer:SetAllPoints(button)
            button.FlareUI_TextLayer = layer
        end
        layer:SetFrameLevel(button:GetFrameLevel() + 5)
        if text:GetParent() ~= layer then text:SetParent(layer) end
        text:SetDrawLayer("OVERLAY")
        text:ClearAllPoints()
        if timer == "middle" then
            text:SetPoint("CENTER", button, "CENTER", 0, 0)
        elseif timer == "bottom" then
            text:SetPoint("BOTTOM", ring or button, "BOTTOM", 0, 2)
        else
            text:SetPoint("TOP", button, "BOTTOM", 0, 5)
        end
        -- (its layer, not the text: Blizzard colours the text every frame, which shows it again)
        layer:SetAlpha(timer == "none" and 0 or 1)
        button.FlareUI_TimerOff = timer == "none" or nil   -- (UnitTimer: no text to write on a hidden layer)
        -- the Unit Frames' Aura Timers font: its face, outline and shadow; Auto keeps Blizzard's size
        -- (the player frame's: totems are the player's)
        local font = ns.UnitFrames and ns.UnitFrames.Font and ns.UnitFrames.Font("player", "auras")
        if font then
            local flags = font.flags or ""
            if flags == "NONE" then flags = "" end
            local size = (font.size and font.size > 0) and font.size or 10
            ns.SetFont(text, ns.GetFontPath(font.face or ns.GLOBAL_FONT), size, flags)
            ns.ApplyShadow(text, font)
        end
    end
end

-- the live totems take clicks unless the samples cover them or Visibility has faded them right out
-- (Never, or a fade at 0%): an unseen totem can't be right-clicked away (plain buttons, safe in a fight)
local previewing, faded = false, false
local function ApplyMouse()
    local frame = _G.TotemFrame
    if not frame then return end
    local on = not previewing and not faded
    for _, button in ipairs({ frame:GetChildren() }) do
        if button.EnableMouse then pcall(button.EnableMouse, button, on) end
    end
end

-- The totem's time left as text in the unit frames' style, from its duration object (GetTotemDuration) through
-- a duration text binding: the client samples and formats it, so a hidden time works too. Automatic updates
-- off: the text is set after Blizzard's own write, each frame. nil when the client can't.
function TOT.BoundTime(button, slot)
    local util = C_DurationUtil
    if not (util and util.CreateDurationTextBinding and GetTotemDuration and ns.AuraTimerFormatter) then return nil end
    local binding = button.FlareUI_TimeBinding
    if binding == nil then
        local formatter = ns.AuraTimerFormatter("unit")
        local ok, made = pcall(util.CreateDurationTextBinding)
        binding = false
        if formatter and ok and made and pcall(made.SetFormatter, made, formatter) then
            pcall(made.SetEnabled, made, false)
            binding = made
        end
        button.FlareUI_TimeBinding = binding
    end
    if not binding then return nil end
    local okD, duration = pcall(GetTotemDuration, slot)
    if not (okD and duration and pcall(binding.SetDuration, binding, duration)) then return nil end
    local okT, text = pcall(binding.GetFormattedText, binding)
    if okT then return text end
end

-- The timer as the unit frames' and nameplates': bare seconds, then m and h.
-- Blizzard writes its buff frame style ("30 s") on every frame (TotemButtonMixin:OnUpdate); this runs right
-- after it. Out of a fight the time is read here; in one it is secret, and the client formats it.
function TOT.UnitTimer(button)
    if button.FlareUI_TimerOff then return end
    local text, slot = button.Duration, button.slot
    if not (text and slot and GetTotemTimeLeft and text:IsShown()) then return end
    local left = GetTotemTimeLeft(slot)
    if not canaccessvalue(left) then
        -- the time is secret there: the client formats it. The client refuses the hidden number in a
        -- formatter, so the totem's duration object goes into a text binding, the client's own route
        -- for hidden times
        -- (a truth test only: the text may be secret, and a secret can't be compared, even with nil)
        local formatted = TOT.BoundTime(button, slot)
        if not formatted and ns.FormatSecretTime then formatted = ns.FormatSecretTime(left, "unit") end
        if formatted then text:SetText(formatted) end
        return
    end
    if not (type(left) == "number" and left > 0) then return end
    -- (Blizzard rewrites it every frame, so it is set every frame; formatted only when the second changes)
    local secs = math.ceil(left)
    if button.FlareUI_TimerSecs ~= secs then
        button.FlareUI_TimerSecs, button.FlareUI_TimerText = secs, ns.FormatAuraTime(secs, "unit")
    end
    text:SetText(button.FlareUI_TimerText)
end

-- Blizzard sets the button's script afresh on every new totem
-- (TotemButtonMixin:Update: SetScript("OnUpdate", self.OnUpdate)), which throws a HookScript away. The
-- button's own OnUpdate is hooked instead, so the script Blizzard sets carries the timer. A totem already
-- running keeps its old script until then: that one takes a HookScript (dropped by the next SetScript, so
-- the timer never runs twice).
function TOT.HookTimer(button)
    if button.FlareUI_TimerHooked or type(button.OnUpdate) ~= "function" then return end
    button.FlareUI_TimerHooked = true
    local running = button:GetScript("OnUpdate")
    hooksecurefunc(button, "OnUpdate", TOT.UnitTimer)
    if running then button:HookScript("OnUpdate", TOT.UnitTimer) end
end

-- After Blizzard's Layout the shown buttons go back into the grid
local active = {}
local function ArrangeTotems()
    local frame = _G.TotemFrame
    if not (frame and frame.totemPool and holder) then return end
    local _, perRow = GetSettings()
    for i = #active, 1, -1 do active[i] = nil end
    for button in frame.totemPool:EnumerateActive() do
        if button:IsShown() then active[#active + 1] = button end
    end
    table_sort(active, ByLayoutIndex)
    PlaceInGrid(active, frame, perRow)
    for _, button in ipairs(active) do
        TOT.HookTimer(button)
        local icon = button.Icon
        StyleTotem(button, icon and icon.Cooldown, button.Duration, button.Border, icon, icon and icon.Texture, icon and icon.TextureMask)
    end
    if previewing or faded then ApplyMouse() end
end

--------------------------------------------------
-- 5. BLIZZARD'S TOTEM FRAME, REHOMED
-- A managed frame: Blizzard re-parents it into PlayerFrame on every show, so it is pulled back
--------------------------------------------------
local anchoring = false
local function AnchorTotemFrame()
    local frame = _G.TotemFrame
    if anchoring or not (frame and holder) then return end
    anchoring = true
    if frame:GetParent() ~= holder then frame:SetParent(holder) end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", holder, "TOPLEFT", 0, 0)
    anchoring = false
end

local function AdoptTotemFrame()
    local frame = _G.TotemFrame
    if not frame then return end
    AnchorTotemFrame()
    hooksecurefunc(frame, "SetParent", AnchorTotemFrame)
    hooksecurefunc(frame, "SetPoint", AnchorTotemFrame)
    if frame.Layout then hooksecurefunc(frame, "Layout", ArrangeTotems) end
end

--------------------------------------------------
-- 6. EDIT MODE PREVIEW (four sample totems in the same grid and size)
--------------------------------------------------
local function CreatePreview()
    local preview = CreateFrame("Frame", nil, holder)
    preview:SetSize(1, 1)
    preview:SetPoint("TOPLEFT")
    preview:Hide()
    preview.buttons = {}
    for i = 1, #PREVIEW_ICONS do
        local b = CreateFrame("Frame", nil, preview)
        b:SetSize(BUTTON, BUTTON)

        local icon = b:CreateTexture(nil, "BACKGROUND", nil, 2)
        icon:SetSize(ICON, ICON)
        icon:SetPoint("CENTER")
        icon:SetTexture("Interface\\Icons\\" .. PREVIEW_ICONS[i])
        local mask = b:CreateMaskTexture()
        mask:SetAtlas("CircleMask")
        mask:SetAllPoints(icon)
        icon:AddMaskTexture(mask)

        local ring = b:CreateTexture(nil, "OVERLAY")
        ring:SetAtlas("UI-HUD-UnitFrame-TotemFrame")
        ring:SetSize(RING, RING)
        ring:SetPoint("CENTER", 1, -1.5)

        local text = b:CreateFontString(nil, "BACKGROUND", "GameFontNormalSmall")
        text:SetPoint("TOP", b, "BOTTOM", 0, 5)
        text:SetText(PREVIEW_TIMES[i])
        local cd = CreateFrame("Cooldown", nil, b, "CooldownFrameTemplate")
        cd:SetHideCountdownNumbers(true)
        cd:SetReverse(true)
        b.Cooldown, b.Duration, b.Ring, b.Icon, b.Mask = cd, text, ring, icon, mask

        preview.buttons[i] = b
    end
    holder.preview = preview
end

-- The samples in the grid, at the size and look of the settings. Their swipes run from the last
-- layout (TOT.layoutAt), so samples made later show the same point of the swipe as ones made at login.
local function LayoutPreview()
    local preview = holder and holder.preview
    if not preview then return end
    local scale, perRow = GetSettings()
    preview:SetScale(scale)
    PlaceInGrid(preview.buttons, preview, perRow)
    local at = TOT.layoutAt or GetTime()
    for i, b in ipairs(preview.buttons) do
        StyleTotem(b, b.Cooldown, b.Duration, b.Ring, b.Icon, b.Icon, b.Mask)
        b.Cooldown:SetCooldown(at - 12 * i, 60)   -- a running sample swipe
    end
end

function TOT.SetFaded(out)
    out = out and true or false
    if out == faded then return end
    faded = out
    ApplyMouse()
end

-- shown: Edit Mode; a fight in it brings the live totems back (ns.OnEditFight)
local function SetPreview(shown)
    if not holder then return end
    shown = shown and ns.EditPreviewing()
    -- (the samples are made the first time they show: most sessions never open Edit Mode)
    if shown and not holder.preview then
        CreatePreview()
        LayoutPreview()
    end
    if holder.preview then holder.preview:SetShown(shown) end
    previewing = shown and true or false
    -- live totems step aside while the samples show
    local frame = _G.TotemFrame
    if frame then frame:SetAlpha(shown and 0 or 1) end
    ApplyMouse()
end

--------------------------------------------------
-- 7. SIZE AND GRID
-- The holder is sized to the grid and the totems scaled inside it, so its position stays put
--------------------------------------------------
local function ApplyLayout()
    if not holder then return end
    local scale, perRow = GetSettings()
    local cols, rows = GridSize(perRow)
    local width = BUTTON + (cols - 1) * COL_STEP
    local height = BUTTON + (rows - 1) * RowStep() + (TimerBelow() and TEXT_BELOW or 0)
    holder:SetSize(width * scale, height * scale)

    TOT.layoutAt = GetTime()
    LayoutPreview()

    local frame = _G.TotemFrame
    if frame then
        frame:SetScale(scale)
        ArrangeTotems()
    end
end
TOT.ApplyLayout = ApplyLayout   -- the Unit Frames' Fonts tab restyles the timers

local function BuildSettings()
    local function get(key, default)
        return function()
            local db = GetDb()
            return db and db.totems and db.totems[key] or default
        end
    end
    local function set(key)
        return function(_, value)
            local db = GetDb()
            if not db then return end
            db.totems = db.totems or {}
            db.totems[key] = value
            -- (a Reset Settings in Edit Mode lays out once, after its last setting: LEM:Defer)
            if not LEM:Defer(ApplyLayout) then ApplyLayout() end
        end
    end
    -- the ring styles have their own defaults
    local style = ns.UFRing and ns.UFRing.On() and ns.UFRing.DefaultTotems() or {}
    local size, perRow = style.size or DEFAULT_SIZE, style.perRow or DEFAULT_PER_ROW
    -- one Frame section (dropdowns, sliders, switches); Fading comes after it (Visibility.lua)
    return ns.EditSection("Frame", {
        { name = L["Scale"], kind = LEM.SettingType.Slider, default = size, minValue = 50, maxValue = 200, valueStep = 5,
          get = get("size", size), set = set("size") },
        { name = L["Growth"], kind = LEM.SettingType.Dropdown, default = "FORWARD",
          values = { { text = L["Right"], value = "FORWARD", isRadio = true }, { text = L["Left"], value = "BACK", isRadio = true },
                     { text = L["Down"], value = "DOWN", isRadio = true }, { text = L["Up"], value = "UP", isRadio = true } },
          desc = L["Which way the totems go from the first one. Down and Up make columns."],
          get = get("grow", "FORWARD"), set = set("grow") },
        { name = L["Totems per Row"], kind = LEM.SettingType.Slider, default = perRow, minValue = 1, maxValue = MAX, valueStep = 1,
          get = get("perRow", perRow), set = set("perRow") },
        -- (Aura Icon Shape, Aura Swipe and Aura Timer: Settings > Buffs & Debuffs > Totems)
    })
end

--------------------------------------------------
-- 8. SETUP
--------------------------------------------------
-- Only with FlareUI's player frame on
function TOT:ShouldLoad()
    local db = GetDb()
    if not (db and db.enabled) then return false end
    local player = db.units and db.units.player
    return not (player and player.enabled == false)
end

function TOT:Init()
    if self.initialized or not _G.TotemFrame then return end
    self.initialized = true

    -- the ring styles have their own default position (a style switch reloads)
    if ns.UFRing and ns.UFRing.On() then
        local _, totemPosition = ns.UFRing.DefaultPositions()
        for key, value in pairs(totemPosition) do DEFAULT_POSITION[key] = value end
    end
    holder = CreateFrame("Frame", "FlareUI_Totems", UIParent)
    holder:SetFrameStrata("LOW")
    holder:SetClampedToScreen(true)
    ApplyPosition()
    LEM:AddFrame(holder, OnFrameMoved, DEFAULT_POSITION, "FlareUI " .. L["Totems"])
    LEM:AddFrameSettings(holder, function() return BuildSettings() end)

    AdoptTotemFrame()
    ApplyLayout()

    LEM:RegisterCallback("layout", function(layoutName) ApplyPosition(layoutName) end)
    LEM:RegisterCallback("enter", function() SetPreview(true) end)
    LEM:RegisterCallback("exit", function() SetPreview(false) end)
    ns.OnEditFight(function() SetPreview(LEM:IsInEditMode()) end)
end
