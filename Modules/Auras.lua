local _, ns = ...
local L = ns.L

--------------------------------------------------
-- BUFFS & DEBUFFS
-- Replaces BuffFrame / DebuffFrame with two Edit Mode frames holding CustomAuraContainers: Blizzard
-- drives the auras (secret-safe), FlareUI draws the look. Also weapon enchants, private aura anchors
-- and the shared aura button look (ns.AuraLook). Stands aside in the Gamepad UI.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Auras = ns.Auras or {}
local AU = ns.Auras
ns.modules["Auras"] = AU

--------------------------------------------------
-- 2. UPVALUES
--------------------------------------------------
local _G = _G
local ipairs, pcall = ipairs, pcall
local math_ceil, math_min, math_max, math_floor = math.ceil, math.min, math.max, math.floor
local CreateFrame, InCombatLockdown = CreateFrame, InCombatLockdown
local LEM = LibStub("FlareEditMode")

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.auras
end

--------------------------------------------------
-- 3. CONSTANTS
--------------------------------------------------
local MEDIA         = "Interface\\AddOns\\FlareUI\\Media\\Auras\\"
-- Square: the classic icon bevel; round: the radial menu's rim. Both grey art, tinted.
local SQUARE_BORDER = MEDIA .. "IconBorder"
-- the icon starts this far in, under the bevel's inner line (the band is 6 of 64 px
-- where the source art has 7, Development/Tools/aura-border-thin: hence the 6/7)
local SQUARE_INSET  = 6 / 128 * 6 / 7
local SQUARE_MASK   = MEDIA .. "IconMask"   -- the icon clipped to the bevel's 45 degree corners
-- bronze, lifted as the tint multiplies the grey art
-- the action bars' border colour (ns.BORDER_COLOR, ActionBars.lua FlareUI Borders)
local SQUARE_TINT   = { ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b }
local ROUND_BORDER  = "talents-node-circle-gray"
local ROUND_MASK    = "talents-node-circle-mask"
local ROUND_TINT    = SQUARE_TINT   -- (the action bars' border colour too)
-- Border swipe outlines: a swipe takes a file, not an atlas
local SWIPE_SQUARE  = MEDIA .. "BorderThick"         -- 5 px wider inward than the border art
local SWIPE_ROUND   = MEDIA .. "BorderRoundThick"
local BORDER_SATURATION = 1.35   -- Border swipe: the tints a little richer
local SWIPE_DISC    = "Interface\\CHARACTERFRAME\\TempPortraitAlphaMask"
local TEMPLATE      = "CustomAuraContainerTemplate"
local TIMER_SPACE   = 13      -- room for a timer below the icon
local SWIPE_ALPHA   = 0.7     -- Border swipe dimming
local ICON_SWIPE_ALPHA = 0.82 -- Icon swipe overlay darkness
local SWIPE_EDGE_SCALE = 1.6
local SWIPE_EDGE    = MEDIA .. "Edge"
local PRIVATE_COUNT = 4       -- private aura anchors beside the debuffs

-- The keys of Blizzard's dispel colour maps ("None" = no dispel type)
local DISPEL_KEYS = { "None", "Magic", "Curse", "Disease", "Poison", "Bleed", "Enrage" }
-- Debuff borders by dispel type (bright, as they multiply the grey art)
local DEBUFF_COLORS = {
    None    = { 0.95, 0.32, 0.28 },
    Magic   = { 0.38, 0.65, 1.00 },
    Curse   = { 0.76, 0.42, 1.00 },
    Disease = { 0.92, 0.70, 0.30 },
    Poison  = { 0.45, 0.85, 0.38 },
}

-- Edit Mode preview samples
local PREVIEW_ICONS = {
    buffs = { "Spell_Holy_WordFortitude", "Spell_Nature_Regeneration", "Spell_Holy_MagicalSentry",
              "Ability_Warrior_BattleShout", "Spell_Holy_GreaterBlessingofKings", "Spell_Nature_Rejuvenation",
              "Spell_Holy_Renew", "Spell_Frost_FrostArmor02", "Spell_Nature_Lightning" },
    debuffs = { "Spell_Shadow_ShadowWordPain", "Spell_Shadow_CurseOfTounges", "Spell_Nature_NullifyDisease",
                "Spell_Nature_CorrosiveBreath", "Ability_Gouge", "Ability_Rogue_Rupture", "Spell_Fire_Immolation" },
}
local PREVIEW_DEBUFF_TYPES = { "Magic", "Curse", "Disease", "Poison", "None" }
local PREVIEW_TIMES = { "5m", "32s", "1h", "12s", "2m", "45m", "8s" }
-- the weapon enchants leading the first row: a sharpening stone and a poison with charges
AU.PREVIEW_ENCHANTS = { { icon = "INV_Stone_SharpeningStone_01", time = "28m" },
                        { icon = "Ability_Poisons", time = "52m", count = "36" } }

local KINDS = {
    buffs   = { label = L["FlareUI Buffs"],   isDebuff = false,
                default = { point = "TOPRIGHT", x = -260, y = -4 } },
    debuffs = { label = L["FlareUI Debuffs"], isDebuff = true,
                default = { point = "TOPRIGHT", x = -260, y = -166 } },
}
local KIND_ORDER = { "buffs", "debuffs" }

--------------------------------------------------
-- 4. STATE
--------------------------------------------------
local frames = {}           -- kind -> holder (the Edit Mode frame)
local pendingLayout = false
local UpdatePreview         -- section 6
local hiddenParent = CreateFrame("Frame", nil, UIParent)
hiddenParent:Hide()

local function KindDb(kind)
    local db = GetDb()
    return db and db[kind]
end

-- Blizzard applies the map with SetVertexColor(color:GetRGBA()); four maps, cached
local colorMaps = {}
local function ColorMap(isDebuff, round, saturate)
    local cacheKey = (isDebuff and "d" or "b") .. (round and "r" or "s") .. (saturate and "+" or "")
    local map = colorMaps[cacheKey]
    if map then return map end
    map = {}
    for _, key in ipairs(DISPEL_KEYS) do
        local c = isDebuff and (DEBUFF_COLORS[key] or DEBUFF_COLORS.None) or (round and ROUND_TINT or SQUARE_TINT)
        local r, g, b = c[1], c[2], c[3]
        if saturate then
            -- away from the grey of the same brightness
            local l = 0.3 * r + 0.59 * g + 0.11 * b
            r = math_min(1, math_max(0, l + (r - l) * BORDER_SATURATION))
            g = math_min(1, math_max(0, l + (g - l) * BORDER_SATURATION))
            b = math_min(1, math_max(0, l + (b - l) * BORDER_SATURATION))
        end
        map[key] = CreateColor(r, g, b, 1)
    end
    colorMaps[cacheKey] = map
    return map
end

-- Icon height plus the timer's room when it sits below
local function CellHeight(size)
    local db = GetDb()
    return size + ((db and db.timer == "below") and TIMER_SPACE or 0)
end

--------------------------------------------------
-- 5. AURA BUTTONS
-- Blizzard calls initializeFrame for every pooled button: the look is built once, restyled later
--------------------------------------------------
-- Blizzard's Edit Mode sample auras have no duration: a sample timer stands in for the timer text
local SAMPLE_TIMERS = { "9s", "24s", "1m", "3s", "45s", "2m", "17s", "6s" }
local styledButtons = setmetatable({}, { __mode = "k" })

-- The sample icons, with their timers where Timer puts them: in Edit Mode, and on this module's
-- settings page. Out of combat only: the real icons' container can't be shown again in a fight
local previewWanted, settingsPreview = false, false
local function Previewing() return ns.EditPreviewing() or settingsPreview end

local function ApplyPreviewTimerNow(button)
    local text, preview = button.FlareUI_Duration, button.FlareUI_PreviewTimer
    if not (text and preview) then return end
    local on = Previewing() and button.FlareUI_TimerShown
    preview:SetShown(on and true or false)
    -- the timer's own frame (the text may refuse it), else the text
    local holder = button.FlareUI_TimerFrame or text
    holder:SetAlpha((button.FlareUI_TimerShown and not on) and 1 or 0)
end

-- Blizzard locks its aura buttons against addon code while auras are secret (combat, instances:
-- DenyTaintedAccessWhenAurasAreSecret), and every call on them then errors. A locked button keeps
-- its timer as it was, so it is tried again each second until it lets go (a sample timer would
-- otherwise stay frozen on a real icon after Edit Mode ends in a fight)
local lockedButtons = setmetatable({}, { __mode = "k" })
local retryTicker
-- Each failed try is an error, and a lock covers every button: the first button still locked ends
-- the round, so it is one try a second while the lock holds. Rounds are never skipped while the game
-- calls auras secret: on Forever that can be nearly always, and the timers Edit Mode hid for its
-- samples would never come back.
local function RetryLockedButtons()
    for button in pairs(lockedButtons) do
        if not pcall(ApplyPreviewTimerNow, button) then return end
        lockedButtons[button] = nil
    end
    if not next(lockedButtons) and retryTicker then
        retryTicker:Cancel()
        retryTicker = nil
    end
end
local function ApplyPreviewTimer(button)
    if pcall(ApplyPreviewTimerNow, button) then
        lockedButtons[button] = nil
        return
    end
    lockedButtons[button] = true
    if not retryTicker then retryTicker = C_Timer.NewTicker(1, RetryLockedButtons) end
end

local function StyleButton(button, look)
    local size, round = look.size, look.style == "round"
    -- the settings window's sample auras stay out: Edit Mode's preview timers are not theirs
    if not look.preview then styledButtons[button] = true end
    button:SetSize(size, look.cellHeight or CellHeight(size))

    if not button.FlareUI_Area then
        local area = CreateFrame("Frame", nil, button)
        button.FlareUI_Area = area

        local bg = area:CreateTexture(nil, "BACKGROUND")
        bg:SetColorTexture(0, 0, 0, 1)
        button.FlareUI_Bg = bg

        local icon = area:CreateTexture(nil, "ARTWORK")
        button.FlareUI_Icon = icon

        local mask = area:CreateMaskTexture()
        icon:AddMaskTexture(mask)
        bg:AddMaskTexture(mask)
        button.FlareUI_Mask = mask

        -- bottom up: icon, border and cooldown (ordered per swipe below), text
        local borderFrame = CreateFrame("Frame", nil, area)
        borderFrame:SetAllPoints(area)
        button.FlareUI_BorderFrame = borderFrame

        local border = borderFrame:CreateTexture(nil, "OVERLAY", nil, 1)
        button.FlareUI_Border = border

        local cd = CreateFrame("Cooldown", nil, area, "CooldownFrameTemplate")
        cd:SetAllPoints(area)
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        cd:SetReverse(true)
        button.FlareUI_Cooldown = cd

        local overlay = CreateFrame("Frame", nil, area)
        overlay:SetAllPoints(area)
        button.FlareUI_Overlay = overlay

        local count = overlay:CreateFontString(nil, "OVERLAY")
        count:SetDrawLayer("OVERLAY", 3)
        count:SetJustifyH("RIGHT")
        button.FlareUI_Count = count

        -- the timer on a frame of its own, shown and hidden as a whole (Aura Timer, Edit Mode's samples):
        -- once Blizzard writes a (secret) duration into the text, the text itself refuses addon changes
        -- such as SetAlpha
        local timerFrame = CreateFrame("Frame", nil, overlay)
        timerFrame:SetAllPoints(overlay)
        button.FlareUI_TimerFrame = timerFrame
        local duration = timerFrame:CreateFontString(nil, "OVERLAY")
        duration:SetDrawLayer("OVERLAY", 3)
        duration:SetJustifyH("CENTER")
        button.FlareUI_Duration = duration
    end

    local area, icon, bg, mask = button.FlareUI_Area, button.FlareUI_Icon, button.FlareUI_Bg, button.FlareUI_Mask
    local cd, border = button.FlareUI_Cooldown, button.FlareUI_Border
    area:ClearAllPoints()
    area:SetPoint("TOP", button, "TOP", 0, 0)
    area:SetSize(size, size)

    -- square: the icon in the bevel's opening, clipped to its cut corners; round: under the ring's mask
    icon:ClearAllPoints()
    mask:ClearAllPoints()
    border:ClearAllPoints()
    if round then
        icon:SetAllPoints(area)
        mask:SetAtlas(ROUND_MASK, TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        mask:SetAllPoints(area)
        border:SetAtlas(ROUND_BORDER, TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        border:SetAllPoints(area)
    else
        local inset = size * SQUARE_INSET
        icon:SetPoint("TOPLEFT", area, "TOPLEFT", inset, -inset)
        icon:SetPoint("BOTTOMRIGHT", area, "BOTTOMRIGHT", -inset, inset)
        mask:SetTexture(SQUARE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        mask:SetAllPoints(area)
        border:SetTexture(SQUARE_BORDER)
        border:SetAllPoints(area)
    end
    -- crop the icon's built-in border
    icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    bg:ClearAllPoints()
    bg:SetAllPoints(icon)

    -- the Border and Both swipes draw above the border art, the Icon swipe below it
    local base = area:GetFrameLevel()
    if look.swipe == "border" or look.swipe == "both" then
        button.FlareUI_BorderFrame:SetFrameLevel(base + 1)
        cd:SetFrameLevel(base + 2)
    else
        cd:SetFrameLevel(base + 1)
        button.FlareUI_BorderFrame:SetFrameLevel(base + 2)
    end
    button.FlareUI_Overlay:SetFrameLevel(base + 4)
    -- square Icon swipe: only the opening, in its cut shape
    local fitIcon = look.swipe == "icon" and not round
    cd:ClearAllPoints()
    cd:SetAllPoints(fitIcon and icon or area)
    if CreateVector2D then
        local edge = fitIcon and SQUARE_INSET or 0
        cd:SetTexCoordRange(CreateVector2D(edge, edge), CreateVector2D(1 - edge, 1 - edge))
    end
    cd:SetUseCircularEdge(round)
    if look.swipe == "none" then
        cd:SetDrawSwipe(false)
        cd:SetDrawEdge(false)
    elseif look.swipe == "border" then
        cd:SetDrawSwipe(true)
        cd:SetDrawEdge(false)
        cd:SetSwipeTexture(round and SWIPE_ROUND or SWIPE_SQUARE)
        cd:SetSwipeColor(0, 0, 0, SWIPE_ALPHA)
    elseif look.swipe == "both" then
        -- one swipe over the icon and its border together (Blizzard drives a single cooldown)
        cd:SetDrawSwipe(true)
        cd:SetSwipeTexture(round and SWIPE_DISC or SQUARE_MASK)
        cd:SetSwipeColor(0, 0, 0, SWIPE_ALPHA)
        cd:SetDrawEdge(true)
        cd:SetEdgeTexture(SWIPE_EDGE, 1, 1, 1, 1)
        if cd.SetEdgeScale then cd:SetEdgeScale(SWIPE_EDGE_SCALE) end
    else
        cd:SetDrawSwipe(true)
        cd:SetSwipeTexture(round and SWIPE_DISC or SQUARE_MASK)
        cd:SetSwipeColor(0, 0, 0, ICON_SWIPE_ALPHA)
        cd:SetDrawEdge(true)
        cd:SetEdgeTexture(SWIPE_EDGE, 1, 1, 1, 1)
        if cd.SetEdgeScale then cd:SetEdgeScale(SWIPE_EDGE_SCALE) end
    end

    local font, countFont = look.font or {}, look.countFont or look.font or {}
    local fontPath = ns.GetFontPath(font.face or "Friz Quadrata TT")
    -- (a size of 0 or none: 11. The client refuses a font height of 0)
    local fontSize = (font.size or 0) > 0 and font.size or 11
    local flags = font.flags or "OUTLINE"
    if flags == "NONE" then flags = "" end   -- not a valid client flag
    local countFlags = countFont.flags or "OUTLINE"
    if countFlags == "NONE" then countFlags = "" end
    local countText, durationText = button.FlareUI_Count, button.FlareUI_Duration
    local timerSize = look.timerSize or math_max(8, fontSize - 1)
    local countSize = (countFont.size or 0) > 0 and countFont.size or fontSize
    ns.SetFont(countText, ns.GetFontPath(countFont.face or "Friz Quadrata TT"), countSize, countFlags)
    ns.SetFont(durationText, fontPath, timerSize, flags)
    ns.ApplyShadow(countText, countFont)
    ns.ApplyShadow(durationText, font)
    countText:ClearAllPoints()
    countText:SetPoint("TOPRIGHT", area, "TOPRIGHT", round and 1 or -1, round and 1 or -1)
    -- the timer and its Edit Mode sample, placed alike (never read back from the timer: once it holds a
    -- secret duration, GetPoint on it errors and the restyle stops there)
    local function PlaceTimer(text)
        text:ClearAllPoints()
        if look.timer == "below" then
            text:SetPoint("TOP", area, "BOTTOM", 0, -1)
        elseif look.timer == "middle" then
            text:SetPoint("CENTER", area, "CENTER", 0, 0)
        else
            text:SetPoint("BOTTOM", area, "BOTTOM", 0, 2)
        end
    end
    PlaceTimer(durationText)
    -- no timer: Blizzard still shows and fills the text, so it is hidden by alpha (its frame's)
    button.FlareUI_TimerShown = look.timer ~= "none"
    ApplyPreviewTimer(button)
    local preview = button.FlareUI_PreviewTimer
    if not preview then
        -- (on the overlay, not the timer's frame: it shows while the real timer hides)
        preview = button.FlareUI_Overlay:CreateFontString(nil, "OVERLAY")
        preview:SetDrawLayer("OVERLAY", 3)
        button.FlareUI_PreviewTimer = preview
        SAMPLE_TIMERS.next = (SAMPLE_TIMERS.next or 0) % #SAMPLE_TIMERS + 1
        preview.sample = SAMPLE_TIMERS[SAMPLE_TIMERS.next]
    end
    -- a font string takes no text without a font
    ns.SetFont(preview, fontPath, timerSize, flags)
    preview:SetText(ns.AuraTimeSample(preview.sample, look.timerKind))
    -- never copied from the real timer: it sits at alpha 0 while previewing, and its colour reads back with that
    preview:SetTextColor(1, 1, 1, 1)
    ns.ApplyShadow(preview, look.font)
    PlaceTimer(preview)
    ApplyPreviewTimer(button)   -- (again: the sample now exists, for its own show / hide)

    AU.StyleDispelIcon(button, look, area, size)

    -- Highlight Purgeable Buffs: Blizzard's stealable border round a buff that can be purged
    local glow = button.FlareUI_Stealable
    if look.stealable then
        if not glow then
            glow = button.FlareUI_BorderFrame:CreateTexture(nil, "OVERLAY", nil, 2)
            glow:SetTexture("Interface\\TargetingFrame\\UI-TargetingFrame-Stealable")
            glow:SetBlendMode("ADD")
            button.FlareUI_Stealable = glow
        end
        glow:ClearAllPoints()
        glow:SetPoint("CENTER", area, "CENTER")
        glow:SetSize(size * 1.4, size * 1.4)
        glow:Show()
    elseif glow then
        glow:Hide()
    end
end

LEM:RegisterCallback("enter", function() for button in pairs(styledButtons) do ApplyPreviewTimer(button) end end)
LEM:RegisterCallback("exit", function() for button in pairs(styledButtons) do ApplyPreviewTimer(button) end end)
ns.OnEditFight(function() for button in pairs(styledButtons) do ApplyPreviewTimer(button) end end)

-- The dispel type icon on debuffs of 18 px and up (smaller ones would be all icon)
AU.DISPEL_ICON_MIN = 18
-- Blizzard's icons of the types that can be dispelled
AU.DISPEL_ASSETS = {}
for _, kind in ipairs({ "Magic", "Curse", "Disease", "Poison" }) do
    AU.DISPEL_ASSETS[kind] = { asset = "RaidFrame-Icon-Debuff" .. kind }
end
function AU.DispelIconWanted(look)
    return look.isDebuff and not look.noTypeIcon and (look.size or 0) >= AU.DISPEL_ICON_MIN or false
end

-- Makes (or hides) the corner icon; shown by Blizzard's button, or by the samples (AU.SampleDispelIcon)
function AU.StyleDispelIcon(button, look, area, size)
    local typeIcon = button.FlareUI_DispelIcon
    if not AU.DispelIconWanted(look) then
        if typeIcon then pcall(typeIcon.Hide, typeIcon) end
        return
    end
    if not typeIcon then
        -- on the text overlay: above the icon, its border and the cooldown swipe in every swipe style
        typeIcon = button.FlareUI_Overlay:CreateTexture(nil, "OVERLAY", nil, 1)
        typeIcon:Hide()   -- until Blizzard shows it for a typed debuff
        button.FlareUI_DispelIcon = typeIcon
        local owner = button.FlareUI_AuraOwner
        if owner then pcall(typeIcon.AddMaskTexture, typeIcon, AU.DispelMask(owner)) end
    end
    local side = math_max(8, math_floor(size * 0.38 + 0.5))
    pcall(typeIcon.ClearAllPoints, typeIcon)
    pcall(typeIcon.SetPoint, typeIcon, "TOPRIGHT", area, "TOPRIGHT", 1, 1)
    pcall(typeIcon.SetSize, typeIcon, side, side)
end

-- DISPELLABLE ONLY: the type icons show on yourself and on units you can help (AP.CanDispelOn, Core.lua), so a unit
-- frame, group tile or nameplate whose unit is neither shows none (sides change: AP.UpdateSide). Enemy plates and
-- boss tiles never make them: look.noTypeIcon.
-- A button that holds an aura is forbidden, with all that is in it (touching it errors "SetAlpha on bad self" at each new target
-- in a fight), so nothing in it can change. Every icon carries one mask that belongs to the unit frame, and the side
-- changes only that mask: white cuts nothing, the empty one cuts the icons away.
AU.DISPEL_MASK = { shown = "Interface\\Buttons\\WHITE8X8", hidden = "Interface\\AddOns\\FlareUI\\Media\\Art\\Empty" }
function AU.SetDispelMask(f)
    local mask = f.FlareUI_DispelMask
    local file, wrap = AU.DISPEL_MASK.shown, "CLAMPTOWHITE"
    if f.FlareUI_DispelEnemy then file, wrap = AU.DISPEL_MASK.hidden, "CLAMPTOBLACKADDITIVE" end
    pcall(mask.SetTexture, mask, file, wrap, wrap)
end
function AU.DispelMask(f)
    if not f.FlareUI_DispelMask then
        f.FlareUI_DispelMask = f:CreateMaskTexture()
        f.FlareUI_DispelMask:SetAllPoints(f)
        AU.SetDispelMask(f)
    end
    return f.FlareUI_DispelMask
end
function AU.DispelSide(f, enemy)   -- enemy: a unit you can't take a debuff off
    enemy = enemy and true or false
    if f.FlareUI_DispelEnemy == enemy then return end
    f.FlareUI_DispelEnemy = enemy
    if f.FlareUI_DispelMask then AU.SetDispelMask(f) end
end

-- An Edit Mode or settings sample: the icon of the given type ("None": no icon)
function AU.SampleDispelIcon(sample, dispelType)
    local typeIcon = sample.FlareUI_DispelIcon
    if not typeIcon then return end
    if dispelType and AU.DISPEL_ASSETS[dispelType] and AuraUtil and AuraUtil.SetAuraDispelTypeIcon then
        AuraUtil.SetAuraDispelTypeIcon(typeIcon, dispelType)
        typeIcon:Show()
    else
        typeIcon:Hide()
    end
end

-- Hands FlareUI's regions to Blizzard's aura button, which drives them
local function HookButton(button, look)
    local icon, cd, border = button.FlareUI_Icon, button.FlareUI_Cooldown, button.FlareUI_Border
    local countText, durationText = button.FlareUI_Count, button.FlareUI_Duration
    pcall(button.SetIcon, button, icon)
    pcall(button.SetDurationCooldown, button, cd)
    pcall(button.SetApplicationCount, button, countText, {})
    -- (a hidden timer, Timer None, stays uncoloured: the colour would bring its alpha back)
    ns.SetAuraDurationText(button, durationText, look.timerColor and look.timer ~= "none", look.timerKind)
    pcall(button.ClearDispelTypeTextures, button)
    -- Blizzard tints the border from the colour map, so a secret dispel type is never read by Lua
    -- A buff's border is the same colour for every type: set once here, not handed to Blizzard, which recoloured it
    -- on every update of every buff button (12-16, performance audit B3). Debuffs keep their type colours.
    if look.isDebuff == false and look.colors and look.colors.None then
        local c = look.colors.None
        border:SetVertexColor(c.r, c.g, c.b, c.a or 1)
        border:Show()
    elseif Enum.CustomAuraButtonDispelTypeTextureStyle then
        local options = {
            style = Enum.CustomAuraButtonDispelTypeTextureStyle.PreserveAsset,
            showAlways = true,
            showWhenHelpful = true,
            showWhenHarmful = true,
            showWithoutDispelType = true,
            customDispelColorMap = look.colors,
        }
        pcall(button.AddDispelTypeTexture, button, border, options)
        -- the debuff's type icon in the top right corner (Magic, Curse, Disease, Poison): Blizzard
        -- picks the icon, so the type is never read by Lua; untyped debuffs show none
        local typeIcon = button.FlareUI_DispelIcon
        if typeIcon and AU.DispelIconWanted(look) then
            pcall(button.AddDispelTypeTexture, button, typeIcon, {
                -- (not style Icon: that has one for bleeds too, which nothing dispels)
                style = Enum.CustomAuraButtonDispelTypeTextureStyle.CustomAsset,
                customDispelAssetMap = AU.DISPEL_ASSETS,
                showWhenHarmful = true, showWhenHelpful = false, showWithoutDispelType = false,
            })
        end
    end
    if not look.isDebuff and look.cancel ~= false and button.SetCancelAuraButtons then
        pcall(button.SetCancelAuraButtons, button, "RightButtonUp")
    end
end

-- Arrival Animation: the icon fades in while dropping into place. Handed to Blizzard's button, which
-- plays it as a hidden button is shown, in combat too. Moves and fades only: a scale would draw the
-- masked icon square
local ARRIVE_DROP, ARRIVE_TIME, ARRIVE_REFRESH = 6, 0.25, 0.5
-- A re-applied aura (Demonic Knowledge, many times a minute) leaves and comes straight back: an icon
-- that shows within moments of an aura going is no arrival. Told by the player's UNIT_AURA (removals),
-- never a script on Blizzard's button: Forever refuses those ("blocked by secret aspects").
-- Stopping the group in its OnPlay comes too late: Forever re-applies Demonic Knowledge as 20 hidden
-- auras every ~5 s. Blizzard's container redraws on its next OnUpdate, after this event, so the
-- animation comes off every button here and goes back once the redraw is over.
AU.arrivedAt = setmetatable({}, { __mode = "k" })   -- animation group -> when it last started
AU.arriveButtons = setmetatable({}, { __mode = "k" })   -- buttons with Arrival Animation on
AU.arriveGen = 0
-- whether a UNIT_AURA payload removed any aura (called through pcall: the payload may be locked)
function AU.AnyRemoved(info)
    return info and info.removedAuraInstanceIDs and #info.removedAuraInstanceIDs > 0
end
-- While auras are secret (a fight) Blizzard's buttons refuse the animation calls: each one failed, twice per button
-- for every aura that went (12-16). The animation stays as it is then, and goes back on once they can be touched.
function AU.Locked()
    if not (C_Secrets and C_Secrets.ShouldAurasBeSecret) then return false end
    local ok, secret = pcall(C_Secrets.ShouldAurasBeSecret)
    return ok and secret == true
end
function AU.RestoreArrival(gen)
    if gen ~= AU.arriveGen then return end   -- another aura went since: its own timer puts them back
    if AU.Locked() then C_Timer.After(1, function() AU.RestoreArrival(gen) end) return end
    AU.arriveOff = nil
    for button in pairs(AU.arriveButtons) do
        if button.FlareUI_Arrive then pcall(button.AddAuraShownAnimation, button, button.FlareUI_Arrive) end
    end
end
function AU.AuraGone()
    local now = GetTime()
    AU.auraGoneAt = now
    -- (a fight: nothing can be taken off. The generation stays, so a put-back still waiting runs after it)
    if AU.Locked() then return end
    AU.arriveGen = AU.arriveGen + 1
    -- Arrival Animation off everywhere, nothing taken off and nothing playing: no animation to take off or
    -- put back, so no timer (the player's auras go many times a minute). A button switched on in the next
    -- moments still has its first play stopped (ArrivalStarted reads auraGoneAt).
    if not AU.arriveOff and not next(AU.arriveButtons) and not next(AU.arrivedAt) then return end
    if not AU.arriveOff then
        AU.arriveOff = true
        for button in pairs(AU.arriveButtons) do
            if button.FlareUI_Arrive then pcall(button.RemoveAuraShownAnimation, button, button.FlareUI_Arrive) end
        end
    end
    local gen = AU.arriveGen
    C_Timer.After(ARRIVE_REFRESH, function() AU.RestoreArrival(gen) end)
    -- the container may show the returning icon before this event reaches us: stop what started this frame
    for g, at in pairs(AU.arrivedAt) do
        if at == now then
            local ok, playing = pcall(g.IsPlaying, g)
            if ok and playing == true then pcall(g.Stop, g) end
        end
        AU.arrivedAt[g] = nil
    end
end
-- The player's UNIT_AURA is heard only while some button has Arrival Animation on: with it off everywhere,
-- each of the player's aura changes woke the frame for nothing. (12-16, performance audit B8 / U12)
function AU.SyncArrivalEvent()
    local events = AU.arrivalEvents
    if not events then return end   -- (Init sets it up, then calls this once)
    local want = next(AU.arriveButtons) ~= nil
    if AU.arrivalListening == want then return end
    AU.arrivalListening = want
    if want then
        pcall(events.RegisterUnitEvent, events, "UNIT_AURA", "player")
    else
        events:UnregisterEvent("UNIT_AURA")
    end
end
local function ArrivalStarted(g)
    local now = GetTime()
    if AU.auraGoneAt and now - AU.auraGoneAt < ARRIVE_REFRESH then g:Stop() return end
    AU.arrivedAt[g] = now
end
local function SetArrival(button, on)
    pcall(button.ClearAuraShownAnimations, button)
    AU.arriveButtons[button] = on and true or nil
    AU.SyncArrivalEvent()
    if not on then return end
    local g = button.FlareUI_Arrive
    if not g then
        g = button.FlareUI_Area:CreateAnimationGroup()
        local hide = g:CreateAnimation("Alpha")
        hide:SetFromAlpha(0)
        hide:SetToAlpha(0)
        hide:SetDuration(0)
        hide:SetOrder(1)
        local lift = g:CreateAnimation("Translation")
        lift:SetOffset(0, ARRIVE_DROP)
        lift:SetDuration(0)
        lift:SetOrder(1)
        local drop = g:CreateAnimation("Translation")
        drop:SetOffset(0, -ARRIVE_DROP)
        drop:SetDuration(ARRIVE_TIME)
        drop:SetOrder(2)
        drop:SetSmoothing("OUT")
        local fade = g:CreateAnimation("Alpha")
        fade:SetFromAlpha(0)
        fade:SetToAlpha(1)
        fade:SetDuration(ARRIVE_TIME)
        fade:SetOrder(2)
        button.FlareUI_Arrive = g
        g:SetScript("OnPlay", ArrivalStarted)   -- (our own group: fine, unlike the button)
    end
    if AU.arriveOff then return end   -- an aura just went: AU.RestoreArrival adds it
    pcall(button.AddAuraShownAnimation, button, g)
end

-- Buffs' and Debuffs' own fonts, for the page's Fonts tab (Settings/Pages/Auras.lua):
-- key "font" (timers) or "countFont" (stacks)
function AU.KindFont(kind, key)
    AU.SeedKindFonts()
    local k = KindDb(kind)
    return k and k[key]
end

-- Each frame's fonts: once per profile, the buffs and the debuffs start from the shared ones
function AU.SeedKindFonts()
    local db = GetDb()
    if not db or rawget(db, "kindFontsSeeded") then return end
    ns.SeedFont(db, "font", "countFont", "countFontSeeded")
    db.kindFontsSeeded = true
    for kind in pairs(KINDS) do
        local kdb = db[kind]
        for _, key in ipairs({ "font", "countFont" }) do
            local from, to = db[key], kdb and kdb[key]
            if type(from) == "table" and type(to) == "table" then
                for _, field in ipairs({ "face", "size", "flags", "enableShadow", "shadowX", "shadowY" }) do
                    if from[field] ~= nil then to[field] = from[field] end
                end
            end
        end
    end
end

-- A snapshot of one frame's settings for the buttons Blizzard initialises
local function Look(kind)
    local db, kdb = GetDb(), KindDb(kind)
    AU.SeedKindFonts()
    return {
        size = kdb.size or 30,
        style = db.style or "square",
        swipe = db.swipe or "both",
        timer = db.timer or "below",
        font = kdb.font or db.font,
        countFont = kdb.countFont or db.countFont,
        isDebuff = KINDS[kind].isDebuff,
        colors = ColorMap(KINDS[kind].isDebuff, db.style == "round", db.swipe == "border"),
        arrive = db.arrive and true or false,
        timerColor = db.timerColor ~= false,
    }
end

-- The same buttons for unit, party and raid frame auras (with or without this module), in the
-- unit frame fonts: Aura timers and Aura stacks, each sized to the icon on Auto (size 0)
ns.AuraLook = {
    DispelSide = AU.DispelSide,
    Style = StyleButton,
    Hook = HookButton,
    -- fontKey: whose Aura Timers and Aura Stacks fonts (UnitFrames.lua UF.Font), player's by default
    -- own: { swipe, timerColor, font } in place of the unit frames' (the nameplates' Auras section; font:
    -- the timers and stacks, Crowd Control and Defensives on the plates)
    ForUnit = function(size, isDebuff, canCancel, style, swipe, timer, fontKey, own)
        local uf = ns.db and ns.db.profile and ns.db.profile.unitframes or {}
        local UFM = ns.UnitFrames
        style, timer = style or "square", timer or "below"
        -- Aura swipe (Unit Frames settings), for every unit, party, raid and boss frame
        swipe = (own and own.swipe) or uf.auraSwipe or swipe or "both"
        local timerColor = uf.auraTimerColor ~= false
        if own and own.timerColor ~= nil then timerColor = own.timerColor end
        local autoSize = math_max(7, math_floor(size * 0.4 + 0.5))
        local timerFont = (own and own.font) or (UFM and UFM.Font and UFM.Font(fontKey, "auras")) or uf.auraFont or {}
        local countFont = (own and own.font) or (UFM and UFM.Font and UFM.Font(fontKey, "auraCount")) or uf.auraCountFont or timerFont
        local timerSize = (timerFont.size or 0) > 0 and timerFont.size or math_max(8, autoSize - 1)
        local countSize = (countFont.size or 0) > 0 and countFont.size or autoSize
        return {
            size = size,
            style = style,
            swipe = swipe,
            timer = timer,
            font = setmetatable({ size = autoSize }, { __index = timerFont }),
            countFont = setmetatable({ size = countSize }, { __index = countFont }),
            timerSize = timerSize,
            isDebuff = isDebuff,
            cancel = canCancel,
            timerColor = timerColor,
            -- (unit frame timers: seconds as a bare number, ns.FormatAuraTime)
            timerKind = "unit",
            colors = ColorMap(isDebuff, style == "round", swipe == "border"),
            -- room under the icon: autoSize + 3 on Auto, a chosen size gets its own
            cellHeight = size + ((timer == "below") and ((timerFont.size or 0) > 0 and timerSize + 4 or autoSize + 3) or 0),
        }
    end,
}

--------------------------------------------------
-- 6. LAYOUT
-- The holder is the grid's full size, so the Edit Mode box shows its reach
--------------------------------------------------
local function GridSize(kdb)
    local size, spacing = kdb.size or 30, kdb.spacing or 6
    local perRow = math_max(1, math_min(kdb.perRow or 12, kdb.max or 32))
    local rows = math_ceil((kdb.max or 32) / perRow)
    local width = perRow * size + (perRow - 1) * spacing
    local height = rows * CellHeight(size) + (rows - 1) * spacing
    return width, height
end

-- Growth: Left, Right or Centre. Centre fills to the right from the container's left edge, and the container,
-- which the client sizes to what it shows (secret in a fight, never read here), sits on the frame's top or
-- bottom middle, so the row stays centred however many icons there are. The weapon enchants and the room the
-- lead group keeps for them are part of that row, so they stay at its start (AU.PlaceEnchants).
function AU.Centred(kdb) return kdb.grow == "CENTER" end
function AU.GrowsRight(kdb) return kdb.grow == "RIGHT" or kdb.grow == "CENTER" end

local function StartCorner(kdb)
    return ((kdb.wrap == "UP") and "BOTTOM" or "TOP") .. (AU.GrowsRight(kdb) and "LEFT" or "RIGHT")
end

-- Edit Mode: where sample i (from 0, the sample enchants first) of total goes. Centred, as the real container:
-- as wide as its longest row and centred on the frame, the rows starting at its left edge.
function AU.PreviewSpot(kdb, i, total)
    local size, spacing = kdb.size or 30, kdb.spacing or 6
    local perRow = math_max(1, kdb.perRow or 12)
    local col, row = i % perRow, math_floor(i / perRow)
    local up = kdb.wrap == "UP"
    local y = row * (CellHeight(size) + spacing) * (up and 1 or -1)
    if AU.Centred(kdb) then
        local cols = math_max(1, math_min(total, perRow))
        local edge = up and "BOTTOM" or "TOP"
        return edge .. "LEFT", edge, -(cols * size + (cols - 1) * spacing) / 2 + col * (size + spacing), y
    end
    local corner = StartCorner(kdb)
    return corner, corner, col * (size + spacing) * (AU.GrowsRight(kdb) and 1 or -1), y
end

-- Edit Mode: plain sample frames in every slot up to "Max Icons"
function UpdatePreview(kind)
    local holder, kdb = frames[kind], KindDb(kind)
    if not (holder and kdb) then return end
    local editing = Previewing()
    holder.container:SetShown(not editing)
    holder.preview = holder.preview or {}
    -- the sample enchants lead the first row and take places from Max Icons, as the real ones do
    local leading = (editing and not KINDS[kind].isDebuff) and #AU.PREVIEW_ENCHANTS or 0
    local count = editing and math_max(0, (kdb.max or 32) - leading) or 0
    local look = editing and Look(kind)
    local total = count + leading
    local icons = PREVIEW_ICONS[kind]
    local now = GetTime()

    for i = 1, math_max(count, #holder.preview) do
        local sample = holder.preview[i]
        if i <= count then
            if not sample then
                sample = CreateFrame("Frame", nil, holder)
                holder.preview[i] = sample
            end
            StyleButton(sample, look)
            sample.FlareUI_Icon:SetTexture("Interface\\Icons\\" .. icons[(i - 1) % #icons + 1])
            local key = look.isDebuff and PREVIEW_DEBUFF_TYPES[(i - 1) % #PREVIEW_DEBUFF_TYPES + 1] or "None"
            sample.FlareUI_Border:SetVertexColor(look.colors[key]:GetRGBA())
            AU.SampleDispelIcon(sample, key)
            sample.FlareUI_Count:SetText(i % 4 == 0 and tostring(i % 9 + 1) or "")
            sample.FlareUI_Duration:SetText(PREVIEW_TIMES[(i - 1) % #PREVIEW_TIMES + 1])
            -- staggered long cooldowns show the swipe
            sample.FlareUI_Cooldown:SetCooldown(now - (i * 37) % 300, 300)
            local point, relative, x, y = AU.PreviewSpot(kdb, i - 1 + leading, total)
            sample:ClearAllPoints()
            sample:SetPoint(point, holder, relative, x, y)
            sample:Show()
        elseif sample then
            sample:Hide()
        end
    end
    AU.PreviewEnchants(kind, holder, kdb, editing and look)
end

-- The weapon enchants' samples, at the start of the first row, as AU.PlaceEnchants places the real ones
function AU.PreviewEnchants(kind, holder, kdb, look)
    holder.previewEnchants = holder.previewEnchants or {}
    local list = (look and not KINDS[kind].isDebuff) and AU.PREVIEW_ENCHANTS or {}
    local total = math_max(kdb.max or 32, #list)
    local now = GetTime()
    for i = 1, math_max(#list, #holder.previewEnchants) do
        local e, sample = list[i], holder.previewEnchants[i]
        if e then
            if not sample then
                sample = CreateFrame("Frame", nil, holder)
                holder.previewEnchants[i] = sample
            end
            StyleButton(sample, look)
            sample.FlareUI_Icon:SetTexture("Interface\\Icons\\" .. e.icon)
            sample.FlareUI_Border:SetVertexColor(look.colors.None:GetRGBA())
            sample.FlareUI_Count:SetText(e.count or "")
            sample.FlareUI_Duration:SetText(e.time)
            sample.FlareUI_Cooldown:SetCooldown(now - 600 * i, 3600)
            local point, relative, x, y = AU.PreviewSpot(kdb, i - 1, total)
            sample:ClearAllPoints()
            sample:SetPoint(point, holder, relative, x, y)
            sample:Show()
        elseif sample then
            sample:Hide()
        end
    end
end

-- Private auras: a row just outside the holder, on the side the grid wraps to
local function LayoutPrivateAnchors(holder, kdb)
    if not (C_UnitAuras and C_UnitAuras.AddPrivateAuraAnchor) then return end
    holder.privateAnchors = holder.privateAnchors or {}
    local size, spacing = kdb.size or 30, kdb.spacing or 6
    local up, right, centred = kdb.wrap == "UP", AU.GrowsRight(kdb), AU.Centred(kdb)
    -- (centred: the row of them centred under the frame)
    local x0 = centred and -(PRIVATE_COUNT * size + (PRIVATE_COUNT - 1) * spacing) / 2 or 0
    for i = 1, PRIVATE_COUNT do
        local slot = holder.privateAnchors[i]
        if not slot then
            slot = CreateFrame("Frame", nil, holder)
            slot.Icon = CreateFrame("Frame", nil, slot)
            slot.Duration = CreateFrame("Frame", nil, slot)
            holder.privateAnchors[i] = slot
        end
        if slot.anchorID then
            pcall(C_UnitAuras.RemovePrivateAuraAnchor, slot.anchorID)
            slot.anchorID = nil
        end
        slot:SetSize(size, CellHeight(size))
        slot:ClearAllPoints()
        local x = x0 + (i - 1) * (size + spacing) * (right and 1 or -1)
        local corner = (up and "BOTTOM" or "TOP") .. (right and "LEFT" or "RIGHT")
        local outer = (up and "TOP" or "BOTTOM") .. (centred and "" or (right and "LEFT" or "RIGHT"))
        slot:SetPoint(corner, holder, outer, x, up and spacing or -spacing)
        slot.Icon:SetSize(size, size)
        slot.Icon:ClearAllPoints()
        slot.Icon:SetPoint("TOP")
        slot.Duration:SetSize(size, TIMER_SPACE)
        slot.Duration:ClearAllPoints()
        slot.Duration:SetPoint("TOP", slot.Icon, "BOTTOM", 0, -1)
        local ok, id = pcall(C_UnitAuras.AddPrivateAuraAnchor, {
            unitToken = "player",
            auraIndex = i,
            parent = slot,
            showCooldownFrame = true,
            showCooldownEdge = false,
            showCountdownNumbers = false,
            showDispelIcon = false,
            isContainer = false,
            iconInfo = {
                iconAnchor = { point = "CENTER", relativeTo = slot.Icon, relativePoint = "CENTER", offsetX = 0, offsetY = 0 },
                iconWidth = size,
                iconHeight = size,
            },
            durationAnchor = { point = "CENTER", relativeTo = slot.Duration, relativePoint = "CENTER", offsetX = 0, offsetY = 0 },
        })
        if ok then slot.anchorID = id end
    end
end

--------------------------------------------------
-- 7. WEAPON ENCHANTS
-- The aura container reads C_PaperDollInfo.GetTemporaryEnchantmentInfo, which Forever leaves empty:
-- FlareUI's own buttons read C_Item.GetWeaponEnchantInfo and lead the first row of buffs, as in
-- Blizzard's buff frame. The container's first group, "lead", keeps room for them (AU.UpdateLead).
--------------------------------------------------
-- Enum.WeaponSlot -> inventory slot
local WEAPON_SLOTS = { { slot = 0, inv = 16 }, { slot = 1, inv = 17 }, { slot = 2, inv = 18 } }
local enchantDurations = {}   -- "slot:type" -> full duration, taken when first seen

-- The timed weapon enchants, in slot order
local function ActiveEnchants()
    local list = {}
    if not (C_Item and C_Item.GetWeaponEnchantInfo) then return list end
    local now = GetTime()
    for _, weapon in ipairs(WEAPON_SLOTS) do
        local ok, enchants = pcall(C_Item.GetWeaponEnchantInfo, weapon.slot)
        for _, e in ipairs(ok and enchants or {}) do
            -- a permanent enchant (no time left) is not a buff
            if e.hasEnchant and (e.timeLeft or 0) > 0 then
                local left = e.timeLeft / 1000
                local key = weapon.slot .. ":" .. (e.enchantType or 0)
                local known = enchantDurations[key]
                -- new, or refreshed: the time left is the full duration
                if not known or known.id ~= e.enchantID or left > known.left + 1 then
                    known = { id = e.enchantID, duration = left }
                    enchantDurations[key] = known
                end
                known.left = left
                list[#list + 1] = {
                    weapon = weapon, type = e.enchantType or 0, charges = e.charges or 0,
                    iconID = e.enchantIconID, expires = now + left, duration = known.duration,
                }
            end
        end
    end
    return list
end

local function EnchantButton(holder, i)
    holder.enchants = holder.enchants or {}
    -- Growth Centre hangs the icons from the aura container, which takes only frames made with Blizzard's template
    -- for it; those can't own a tooltip. So there are two sets, and every other growth keeps plain frames.
    local hung = holder.enchantsHung and true or false
    local b = holder.enchants[i]
    if b and b.FlareUI_Hung == hung then return b end
    holder.enchantSets = holder.enchantSets or { [true] = {}, [false] = {} }
    if b then b.enchant = nil b:Hide() end
    b = holder.enchantSets[hung][i]
    if b then holder.enchants[i] = b return b end
    b = hung and ns.AuraPolicy.LayoutFrame("Frame", holder) or CreateFrame("Frame", nil, holder)
    b.FlareUI_Hung = hung
    holder.enchantSets[hung][i] = b
    b:EnableMouse(true)
    b:SetScript("OnEnter", function(self)
        if not self.enchant then return end
        if hung then ns.OwnGameTooltip(UIParent, "ANCHOR_CURSOR") else ns.OwnGameTooltip(self, "ANCHOR_BOTTOMLEFT") end
        GameTooltip:SetInventoryItem("player", self.enchant.weapon.inv)
        GameTooltip:Show()
    end)
    b:SetScript("OnLeave", function() GameTooltip:Hide() end)
    -- no right-click cancel: blocked for addons on Forever, and the secure cancelaura route reads a
    -- CANCELABLE_ITEMS table Forever never defines
    holder.enchants[i] = b
    return b
end

local function EnchantTimer(holder)
    local now = GetTime()
    for _, b in ipairs(holder.enchants or {}) do
        if b:IsShown() and b.enchant then
            local left = math_max(0, b.enchant.expires - now)
            -- (the text changes once a minute for a long poison: the same text isn't written again every
            -- half second. 12-16, performance audit B8)
            local text = ns.FormatAuraTime(left)
            if b.FlareUI_EnchantText ~= text then
                b.FlareUI_EnchantText = text
                b.FlareUI_Duration:SetText(text)
            end
        end
    end
end

local function EnchantOnUpdate(self, elapsed)
    self.enchantTick = (self.enchantTick or 0) + elapsed
    if self.enchantTick < 0.5 then return end
    self.enchantTick = 0
    EnchantTimer(self)
end

-- The buff grid at its corner (out of combat only)
local function PlaceContainer(holder, kdb, corner, width)
    local container = holder.container
    local step = (kdb.size or 30) + (kdb.spacing or 6)
    container:ClearAllPoints()
    if AU.Centred(kdb) then
        local edge = kdb.wrap == "UP" and "BOTTOM" or "TOP"
        container:SetPoint(edge, holder, edge, 0, 0)
    else
        container:SetPoint(corner, holder, corner, 0, 0)
    end
    pcall(container.SetFlowLayoutMaximumLineSize, container, math_max(step, width))
end

-- The weapon enchants lead the first row. Moving the container along would move every row, so its
-- first group, "lead", holds one buff (any the buffs show) as wide as the enchant icons and no height:
-- the client's flow leaves an empty stretch at the start of the first row only, and the buffs follow
-- it. Groups filter on their own, so that buff still shows in the buffs' group; the lead's button only
-- holds room. The container isn't protected, so this works in combat. With no buff at all there's no
-- stretch, and none is needed.
local function InitSpacer(button)
    button:SetSize(0, 0)
    if button.SetMouseClickEnabled then pcall(button.SetMouseClickEnabled, button, false) end
    if button.SetMouseMotionEnabled then pcall(button.SetMouseMotionEnabled, button, false) end
end

-- holder.leadLane: the buffs' lane (LayoutKind); holder.leadCount: the enchant icons shown
function AU.UpdateLead(holder, kdb)
    local container, lane = holder and holder.container, holder and holder.leadLane
    if not (container and lane and kdb) then return end
    local n = holder.leadCount or 0
    local size, spacing = kdb.size or 30, kdb.spacing or 6
    local layout = {
        -- (its trailing elementSpacing is the gap before the buffs: their groupSpacing is 0)
        elementWidth = math_max(n * (size + spacing) - spacing, 0), elementHeight = 0,
        elementSpacing = spacing, lineSpacing = 0, groupSpacing = 0, groupLineSpacing = 0, forceNewLine = false,
        layoutIndex = 0,
    }
    if not holder.leadMade then
        -- (layoutIndex 0: first in the flow, before the buffs' group)
        local ok = pcall(container.AddAuraGroup, container, "lead", lane.filter, {
            maxFrameCount = 1, layout = layout, candidateFilters = lane.candidates, initializeFrame = InitSpacer,
        })
        if not ok then return end
        holder.leadMade = true
        holder.leadFilter, holder.leadCandidates, holder.leadWidth = lane.filter, lane.candidates, layout.elementWidth
        holder.leadSpacing = spacing
    else
        -- only what changed: each call rebuilds the whole container, which replays Arrival
        -- Animation on every buff (a weapon enchant coming or going)
        if holder.leadFilter ~= lane.filter then
            holder.leadFilter = lane.filter
            pcall(container.SetAuraGroupFilterString, container, "lead", lane.filter)
        end
        if holder.leadCandidates ~= lane.candidates then
            holder.leadCandidates = lane.candidates
            pcall(container.SetAuraGroupCandidateFilters, container, "lead", lane.candidates)
        end
        if holder.leadWidth ~= layout.elementWidth or holder.leadSpacing ~= spacing then
            holder.leadWidth, holder.leadSpacing = layout.elementWidth, spacing
            pcall(container.SetAuraGroupLayout, container, "lead", layout)
        end
    end
    if holder.leadOn ~= (n > 0) then
        holder.leadOn = n > 0
        pcall(container.SetAuraGroupEnabled, container, "lead", n > 0)
    end
end

-- Each enchant shown takes one place from Max Icons, so the grid keeps its size
function AU.BuffRoom(holder, kdb)
    return math_max(1, (kdb.max or 32) - (holder.leadCount or 0))
end

-- The enchant icons, one step apart from the grid's start corner, in the room the lead group keeps
function AU.PlaceEnchants(holder, kdb)
    local buttons = holder and holder.enchants
    if not (buttons and kdb) then return end
    local corner = StartCorner(kdb)
    local step = ((kdb.size or 30) + (kdb.spacing or 6)) * (AU.GrowsRight(kdb) and 1 or -1)
    -- centred: at the start of the container's row, in the room the lead group keeps (only anchored to it:
    -- its size is never read)
    local from = AU.Centred(kdb) and holder.container or holder
    -- the container takes the icons in a fight too (EnchantButton's template). Should the game refuse one all the
    -- same, it waits at the frame's corner and is tried again after the next fight (PLAYER_REGEN_ENABLED)
    local n = 0
    for _, b in ipairs(buttons) do
        if b.enchant then
            local spot = corner .. (n * step)
            if b.FlareUI_Spot ~= spot or b.FlareUI_From ~= from then
                b:ClearAllPoints()
                if pcall(b.SetPoint, b, corner, from, corner, n * step, 0) then
                    b.FlareUI_Spot, b.FlareUI_From = spot, from
                else
                    b:SetPoint(corner, holder, corner, n * step, 0)
                    b.FlareUI_Spot, b.FlareUI_From = nil, nil
                    holder.enchantsPending = true
                end
            end
            n = n + 1
        end
    end
end

-- The enchant icons on a holder (the Buffs frame, or the player unit frame's: UnitFrames.lua), filled
-- from list (AU.ReadEnchants) in look; holder.lookStamp changes when they must be restyled. Placing them
-- is the caller's.
function AU.ShowEnchants(holder, list, look)
    for i = 1, math_max(#list, #(holder.enchants or {})) do
        local e = list[i]
        local b = e and EnchantButton(holder, i) or holder.enchants[i]
        if e then
            -- restyled only after a layout (a look or size change), not on
            -- every inventory event: poison charges and durability fire those often in fights
            local stamp = holder.lookStamp or 0
            if b.FlareUI_LookStamp ~= stamp then
                StyleButton(b, look); b.FlareUI_LookStamp = stamp
                b.FlareUI_EnchantWas, b.FlareUI_EnchantText = nil, nil   -- (restyled: everything written again)
            end
            local icon = GetInventoryItemTexture("player", e.weapon.inv)
            if GetCVarBool and GetCVarBool("displayTemporaryEnchantIcon") and (e.iconID or 0) > 0 then icon = e.iconID end
            icon = icon or 134400
            -- the same enchant as last time (inventory events come often: poison charges, durability, looting):
            -- nothing is written again, and the swipe isn't restarted. The end time is read anew each time, so
            -- it only counts as changed past a second. 12-16, performance audit B5
            local was = b.FlareUI_EnchantWas
            if not (was and b:IsShown() and was.icon == icon and was.charges == e.charges and was.duration == e.duration
                and was.inv == e.weapon.inv and was.type == e.type and math.abs(was.expires - e.expires) < 1) then
                b.FlareUI_Icon:SetTexture(icon)
                b.FlareUI_Border:SetVertexColor(look.colors.None:GetRGBA())
                b.FlareUI_Count:SetText(e.charges > 1 and tostring(e.charges) or "")
                b.FlareUI_Cooldown:SetCooldown(e.expires - e.duration, e.duration)
                b.FlareUI_EnchantWas = {
                    icon = icon, charges = e.charges, duration = e.duration, inv = e.weapon.inv, type = e.type, expires = e.expires,
                }
                b:Show()
            end
            b.enchant = e
        elseif b then
            b.enchant, b.FlareUI_EnchantWas, b.FlareUI_EnchantText = nil, nil, nil
            b:Hide()
        end
    end
    -- (the timer's script set only when the icons come or all go. 12-16, performance audit B5)
    local ticking = #list > 0
    if holder.FlareUI_EnchantTicking ~= ticking then
        holder.FlareUI_EnchantTicking = ticking
        holder:SetScript("OnUpdate", ticking and EnchantOnUpdate or nil)
    end
    EnchantTimer(holder)
end
-- The look the Buffs frame's enchant icons are styled in: built again only after a layout (holder.lookStamp)
function AU.EnchantLook(holder, kind)
    if holder.enchantLook and holder.enchantLookStamp == holder.lookStamp then return holder.enchantLook end
    holder.enchantLook, holder.enchantLookStamp = Look(kind), holder.lookStamp
    return holder.enchantLook
end
AU.ReadEnchants = ActiveEnchants

local function UpdateEnchants(kind)
    local holder, kdb = frames[kind], KindDb(kind)
    if not (holder and kdb) or KINDS[kind].isDebuff then return end
    local list = Previewing() and {} or ActiveEnchants()
    holder.enchantsHung = AU.Centred(kdb)
    AU.ShowEnchants(holder, list, AU.EnchantLook(holder, kind))
    AU.PlaceEnchants(holder, kdb)
    -- the buffs make room (combat included)
    if #list ~= (holder.leadCount or 0) then
        holder.leadCount = #list
        AU.UpdateLead(holder, kdb)
        if holder.groupKey then pcall(holder.container.SetAuraGroupMaxFrameCount, holder.container, holder.groupKey, AU.BuffRoom(holder, kdb)) end
    end
end

local function LayoutKind(kind)
    local holder, kdb = frames[kind], KindDb(kind)
    if not (holder and kdb) then return end
    if InCombatLockdown() then pendingLayout = true return end

    local width, height = GridSize(kdb)
    holder:SetSize(width, height)

    local container = holder.container
    -- one group per look, reused (ns.AuraGroups)
    holder.auraGroups = holder.auraGroups or {}
    ns.AuraGroups.Begin(holder.auraGroups)

    local look = Look(kind)
    local spacing = kdb.spacing or 6
    local corner = StartCorner(kdb)
    pcall(container.SetFlowLayoutAxis, container, AnchorUtil.FlowLayoutAxis.Horizontal)
    pcall(container.SetFlowLayoutAnchorPoint, container, corner)
    pcall(container.SetFlowLayoutGrowthDirection, container,
        AU.GrowsRight(kdb) and AnchorUtil.FlowDirection.Right or AnchorUtil.FlowDirection.Left,
        kdb.wrap == "UP" and AnchorUtil.FlowDirection.Up or AnchorUtil.FlowDirection.Down)
    PlaceContainer(holder, kdb, corner, width)
    pcall(container.SetFlowLayoutPadding, container, 0, 0, 0, 0)

    local layout = {
        elementWidth = look.size, elementHeight = CellHeight(look.size),
        elementSpacing = spacing, lineSpacing = spacing,
        -- (groupSpacing 0: Blizzard adds it on top of the gap after each icon where two groups share a
        -- line, so the icons after the join would sit a gap further over than the row below)
        groupSpacing = 0, groupLineSpacing = spacing,
        layoutIndex = 1,   -- (after the weapon enchants' lead group)
    }
    local adb = GetDb()
    local sortMethod, sortDirection = ns.AuraOrder.Options(adb and adb.sort or "applied", adb and adb.reverse, adb and adb.mineFirst)
    local lane = ns.AuraPolicy.PlayerListLane(KINDS[kind].isDebuff)
    if not KINDS[kind].isDebuff then
        holder.leadLane = lane
        AU.UpdateLead(holder, kdb)
    end
    local key, err = ns.AuraGroups.Add(container, holder.auraGroups, kind, ns.AuraGroups.Sig(look), lane.filter, {
        maxFrameCount = AU.BuffRoom(holder, kdb),
        candidateFilters = lane.candidates,   -- Hide Auras
        styleAll = true,   -- (its maximum follows the weapon enchants, set outside ns.AuraGroups.Add)
        -- Aura Ordering (Order Applied by default); the container compares, never addon code
        sortMethod = sortMethod, sortDirection = sortDirection,
        initializeFrame = function(button)
            ns.MarkAuraTooltip(button, "solo")
            StyleButton(button, look)
            HookButton(button, look)
            SetArrival(button, look.arrive)
        end,
        layout = layout,
    })
    if not key then ns.Print("aura frame failed: " .. tostring(err), true) end
    holder.groupKey = key
    ns.AuraGroups.Finish(container, holder.auraGroups)

    if KINDS[kind].isDebuff then LayoutPrivateAnchors(holder, kdb) end

    pcall(container.SetEnabled, container, true)
    UpdatePreview(kind)
    holder.lookStamp = (holder.lookStamp or 0) + 1   -- the enchant icons restyle once (UpdateEnchants)
    UpdateEnchants(kind)
    if ns.AuraPolicy and ns.AuraPolicy.Watch then ns.AuraPolicy.Watch(container) end   -- (re-read after a removal: Core.lua AP.Watch)
    pcall(container.UpdateAllAuras, container)
end

--------------------------------------------------
-- 8. POSITION (per Edit Mode layout)
--------------------------------------------------
local function GetLayoutStore(layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.layouts = db.layouts or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(db.layouts, layoutName)
end

local function ApplyPosition(kind, layoutName)
    local holder = frames[kind]
    if not holder then return end
    if InCombatLockdown() then pendingLayout = true return end
    local store = GetLayoutStore(layoutName)
    local pos = store and store[kind] or KINDS[kind].default
    holder:ClearAllPoints()
    holder:SetPoint(pos.point or "CENTER", UIParent, pos.point or "CENTER", pos.x or 0, pos.y or 0)
end

local function OnFrameMoved(holder, layoutName, point, x, y)
    local store = GetLayoutStore(layoutName)
    if not store then return end
    store[holder.kind] = { point = point, x = math_floor(x + 0.5), y = math_floor(y + 0.5) }
end

--------------------------------------------------
-- 9. EDIT MODE SETTINGS
--------------------------------------------------
local GROW_VALUES = {
    { text = L["Left"],  value = "LEFT",  isRadio = true },
    { text = L["Centre"], value = "CENTER", isRadio = true },
    { text = L["Right"], value = "RIGHT", isRadio = true },
}
local WRAP_VALUES = {
    { text = L["Down"], value = "DOWN", isRadio = true },
    { text = L["Up"],   value = "UP",   isRadio = true },
}
local function BuildSettings(kind)
    local defaults = ns.defaults and ns.defaults.profile.auras[kind] or {}
    local function get(key) return function() local k = KindDb(kind); return k and k[key] end end
    local function set(key)
        return function(_, value)
            local k = KindDb(kind)
            if not k then return end
            k[key] = value
            -- (a Reset Settings redraws once, after its last setting: LEM:Defer)
            if not LEM:Defer(LayoutKind, kind) then LayoutKind(kind) end
        end
    end
    -- the Frame section (dropdowns, sliders, switches); Fading comes after it (Visibility.lua). Fonts are
    -- on the settings page's Fonts tab.
    local Section, settings = ns.EditSections()
    Section("Frame", {
        { name = L["Icon Size"], kind = LEM.SettingType.Slider, default = defaults.size or 30, minValue = 16, maxValue = 64, valueStep = 1,
          get = get("size"), set = set("size") },
        { name = L["Icons per Row"], kind = LEM.SettingType.Slider, default = defaults.perRow or 12, minValue = 1, maxValue = 40, valueStep = 1,
          get = get("perRow"), set = set("perRow") },
        { name = L["Max Icons"], kind = LEM.SettingType.Slider, default = defaults.max or 32, minValue = 1, maxValue = 40, valueStep = 1,
          get = get("max"), set = set("max") },
        { name = L["Spacing"], kind = LEM.SettingType.Slider, default = defaults.spacing or 6, minValue = 0, maxValue = 20, valueStep = 1,
          get = get("spacing"), set = set("spacing") },
        { name = L["Growth"], kind = LEM.SettingType.Dropdown, default = defaults.grow or "LEFT", values = GROW_VALUES,
          get = get("grow"), set = set("grow") },
        { name = L["Wrap"], kind = LEM.SettingType.Dropdown, default = defaults.wrap or "DOWN", values = WRAP_VALUES,
          get = get("wrap"), set = set("wrap") },
        -- (Aura Swipe and Aura Timer: Settings > Buffs & Debuffs only)
    })
    return settings
end

--------------------------------------------------
-- 9b. THE SHARED ICON LOOK (Buff Reminders and the Cooldown Manager module use it too)
--------------------------------------------------
local BLIZZARD_ICON_OVERLAY = "UI-HUD-CoolDownManager-IconOverlay"

-- An icon in FlareUI's buff look: Blizzard's rounded mask and thick ring go, FlareUI's bevel (or rim)
-- and its cut-corner mask come in. holder: the frame the icon fills.
function AU.StyleIcon(holder, texture, p, round)
    for i = texture:GetNumMaskTextures(), 1, -1 do
        local mask = texture:GetMaskTexture(i)
        if mask and mask ~= p.mask then texture:RemoveMaskTexture(mask) end
    end
    for _, region in ipairs({ holder:GetRegions() }) do
        if region ~= p.border and region.GetAtlas and region:GetAtlas() == BLIZZARD_ICON_OVERLAY then region:SetAlpha(0) end
    end
    if not p.border then
        -- (an icon placed by aura containers, as Buff Reminders' Your Buffs in a fight, passes Blizzard's
        -- layout template for its own frames)
        local frame = CreateFrame("Frame", nil, holder, holder.fuiLayoutTemplate)
        frame:SetAllPoints(holder)
        frame:SetFrameLevel(holder:GetFrameLevel() + 2)
        p.border = frame:CreateTexture(nil, "OVERLAY", nil, 1)
        p.mask = holder:CreateMaskTexture()
        texture:AddMaskTexture(p.mask)
    end
    local border, mask = p.border, p.mask
    texture:ClearAllPoints()
    mask:ClearAllPoints()
    border:ClearAllPoints()
    if round then
        texture:SetAllPoints(holder)
        mask:SetAtlas(ROUND_MASK, TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        border:SetAtlas(ROUND_BORDER, TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        border:SetVertexColor(ROUND_TINT[1], ROUND_TINT[2], ROUND_TINT[3])
    else
        -- (a Tracked Bar's icon made in a fight: its width may be secret)
        local width = holder:GetWidth()
        if not width or (issecretvalue and issecretvalue(width)) then width = 30 end
        local inset = width * SQUARE_INSET
        texture:SetPoint("TOPLEFT", holder, "TOPLEFT", inset, -inset)
        texture:SetPoint("BOTTOMRIGHT", holder, "BOTTOMRIGHT", -inset, inset)
        mask:SetTexture(SQUARE_MASK, "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        border:SetTexture(SQUARE_BORDER)
        border:SetVertexColor(SQUARE_TINT[1], SQUARE_TINT[2], SQUARE_TINT[3])
    end
    mask:SetAllPoints(holder)
    border:SetAllPoints(holder)
    texture:SetTexCoord(0.08, 0.92, 0.08, 0.92)
end

function AU.StackFont(fontString)
    local db = GetDb()
    AU.SeedKindFonts()
    -- the Buffs frame's Aura Stacks font
    local font = (db.buffs and db.buffs.countFont) or db.countFont or {}
    local flags = font.flags or "OUTLINE"
    if flags == "NONE" then flags = "" end
    ns.SetFont(fontString, ns.GetFontPath(font.face or "Friz Quadrata TT"), (font.size or 0) > 0 and font.size or 11, flags)
    ns.ApplyShadow(fontString, font)
end

--------------------------------------------------
-- 10. BLIZZARD'S FRAMES (parked for the session)
--------------------------------------------------
local unparked = {}   -- frames a /reload in combat left in place, parked when it ends

local function ParkBlizzard(frame)
    pcall(ns.RawHide, frame)
    pcall(frame.SetParent, frame, hiddenParent)
end

local function HideBlizzard(name)
    local frame = _G[name]
    if not frame or frame.FlareUI_Hidden then return end
    frame.FlareUI_Hidden = true
    pcall(frame.UnregisterAllEvents, frame)
    if InCombatLockdown() then
        unparked[frame] = true
    else
        ParkBlizzard(frame)
    end
    hooksecurefunc(frame, "Show", function(f) if not InCombatLockdown() then ns.RawHide(f) end end)
end

--------------------------------------------------
-- 11. SETUP
--------------------------------------------------
local function CreateHolder(kind)
    local info = KINDS[kind]
    local holder = CreateFrame("Frame", "FlareUI_" .. (info.isDebuff and "Debuffs" or "Buffs"), UIParent)
    holder:SetClampedToScreen(true)
    holder.kind = kind
    holder:SetFrameStrata("LOW")
    holder:SetSize(1, 1)

    local ok, container = pcall(CreateFrame, "AuraContainer", nil, holder, TEMPLATE)
    if not (ok and container) then return nil end
    pcall(container.SetUnit, container, "player")
    container:SetFrameLevel(holder:GetFrameLevel() + 2)
    holder.container = container

    frames[kind] = holder
    LEM:AddFrame(holder, OnFrameMoved, info.default, info.label)
    LEM:AddFrameSettings(holder, function() return BuildSettings(kind) end)
    return holder
end

local function SetPreview()
    for _, kind in ipairs(KIND_ORDER) do UpdatePreview(kind) end
end

function AU:Refresh()
    if not self.initialized then return end
    for _, kind in ipairs(KIND_ORDER) do LayoutKind(kind) end
    if ns.BuffReminders and ns.BuffReminders.Refresh then ns.BuffReminders:Refresh() end
end

local function ApplySettingsPreview(on)
    settingsPreview = on
    SetPreview()
    for button in pairs(styledButtons) do ApplyPreviewTimer(button) end
    AU:Refresh()
    -- faded frames show while the page is open
    if ns.Visibility and ns.Visibility.Wake then ns.Visibility:Wake() end
end

function AU:IsSettingsPreview() return settingsPreview end

-- This module's settings page is open or closed
function AU:SetSettingsPreview(on)
    on = on and true or false
    previewWanted = on
    if not self.initialized or settingsPreview == on then return end
    -- a fight: PLAYER_REGEN_ENABLED picks it up
    if not InCombatLockdown() then ApplySettingsPreview(on) end
end

-- The Edit Mode holder of "buffs" or "debuffs" (the settings panel's Edit buttons)
function AU:GetFrame(kind)
    return frames[kind]
end

function AU:ShouldLoad()
    -- Blizzard's buff frames take part in the Gamepad UI's controller navigation
    return not ns.IsGamepadUI()
end

function AU:Init()
    if self.initialized then return end
    local db = GetDb()
    if not db then return end
    if C_AddOns.DoesAddOnExist("Blizzard_AuraContainer") and not C_AddOns.IsAddOnLoaded("Blizzard_AuraContainer") then
        pcall(C_AddOns.LoadAddOn, "Blizzard_AuraContainer")
    end
    for _, kind in ipairs(KIND_ORDER) do
        if not CreateHolder(kind) then
            ns.Print("Buffs and Debuffs could not create their frames.", true)
            return
        end
    end
    self.initialized = true

    HideBlizzard("BuffFrame")
    HideBlizzard("DebuffFrame")

    for _, kind in ipairs(KIND_ORDER) do
        ApplyPosition(kind)
        LayoutKind(kind)
    end

    LEM:RegisterCallback("layout", function(layoutName)
        for _, kind in ipairs(KIND_ORDER) do ApplyPosition(kind, layoutName) end
    end)
    -- Edit Mode opening or closing changes no look: the frames are laid out again (LayoutKind draws the
    -- samples itself; in a fight it waits, so the samples are drawn here). Buff Reminders restyles and
    -- redraws on its own enter and exit (BR:Refresh), so AU:Refresh's call to it is left out.
    local function EditModeToggled()
        if InCombatLockdown() then SetPreview() end
        for _, kind in ipairs(KIND_ORDER) do LayoutKind(kind) end
    end
    LEM:RegisterCallback("enter", EditModeToggled)
    LEM:RegisterCallback("exit", EditModeToggled)
    ns.OnEditFight(function() SetPreview() AU:Refresh() end)

    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_REGEN_DISABLED")
    for _, event in ipairs({ "WEAPON_ENCHANT_CHANGED", "WEAPON_SLOT_CHANGED", "PLAYER_EQUIPMENT_CHANGED" }) do
        pcall(events.RegisterEvent, events, event)
    end
    pcall(events.RegisterUnitEvent, events, "UNIT_INVENTORY_CHANGED", "player")
    -- death and coming back: the enchants are read again then, and once more a moment later, since
    -- no weapon event follows the resurrection (an enchant still on would lose its icon)
    local AFTER_DEATH = { PLAYER_DEAD = true, PLAYER_ALIVE = true, PLAYER_UNGHOST = true, PLAYER_ENTERING_WORLD = true }
    for event in pairs(AFTER_DEATH) do pcall(events.RegisterEvent, events, event) end
    -- Arrival Animation's refresh check: the player's UNIT_AURA, while a button has it on (AU.SyncArrivalEvent)
    AU.arrivalEvents = events
    AU.SyncArrivalEvent()
    events:SetScript("OnEvent", function(_, event, _, info)
        if event == "UNIT_AURA" then
            -- (as Blizzard's own bars read it: removedAuraInstanceIDs ~= nil and #... > 0)
            local ok, gone = pcall(AU.AnyRemoved, info)
            if ok and gone then AU.AuraGone() end
            return
        end
        if AFTER_DEATH[event] then
            UpdateEnchants("buffs")
            C_Timer.After(1, function() UpdateEnchants("buffs") end)
            C_Timer.After(3, function() UpdateEnchants("buffs") end)
            return
        end
        -- a fight starting: the real icons come back while they still can (lockdown starts after this)
        if event == "PLAYER_REGEN_DISABLED" then
            if settingsPreview then ApplySettingsPreview(false) end
            return
        end
        if event == "PLAYER_REGEN_ENABLED" and previewWanted ~= settingsPreview then ApplySettingsPreview(previewWanted) end
        if event ~= "PLAYER_REGEN_ENABLED" then
            UpdateEnchants("buffs")
            return
        end
        -- enchant icons the game refused to place (AU.PlaceEnchants)
        local buffs = frames.buffs
        if buffs and buffs.enchantsPending then
            buffs.enchantsPending = nil
            AU.PlaceEnchants(buffs, KindDb("buffs"))
        end
        for frame in pairs(unparked) do
            ParkBlizzard(frame)
            unparked[frame] = nil
        end
        if not pendingLayout then return end
        pendingLayout = false
        for _, kind in ipairs(KIND_ORDER) do
            ApplyPosition(kind)
            LayoutKind(kind)
        end
    end)
end
