local _, ns = ...
local L = ns.L

--------------------------------------------------
-- TOOLTIPS
-- Tooltip scale, colours, fonts, unit lines, anchoring and per-category visibility, through
-- TooltipDataProcessor post-calls and post-hooks only (never method replacement).
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Tooltips = ns.Tooltips or {}
local TIP = ns.Tooltips
ns.modules["Tooltips"] = TIP

--------------------------------------------------
-- 2. UPVALUES
--------------------------------------------------
local _G = _G
local ipairs, type, select = ipairs, type, select
local pcall = pcall
local UnitExists, UnitName, UnitClass, UnitReaction = UnitExists, UnitName, UnitClass, UnitReaction
local UnitIsPlayer, UnitIsUnit, UnitClassification = UnitIsPlayer, UnitIsUnit, UnitClassification
local UnitAffectingCombat, IsShiftKeyDown = UnitAffectingCombat, IsShiftKeyDown
local canaccessvalue, issecretvalue = canaccessvalue, issecretvalue

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.tooltips
end

--------------------------------------------------
-- 3. CONSTANTS
--------------------------------------------------
-- muted, as the unit frame threat tint
local REACTION_COLORS = {
    [1] = { 0.78, 0.28, 0.24 },   -- hated
    [2] = { 0.78, 0.28, 0.24 },   -- hostile
    [3] = { 0.80, 0.48, 0.25 },   -- unfriendly
    [4] = { 0.80, 0.68, 0.30 },   -- neutral
    [5] = { 0.35, 0.65, 0.38 },   -- friendly
    [6] = { 0.35, 0.65, 0.38 },   -- honored
    [7] = { 0.35, 0.65, 0.38 },   -- revered
    [8] = { 0.35, 0.65, 0.38 },   -- exalted
}
local DEFAULT_BORDER_COLOR = { 0.80, 0.60, 0.34 }   -- #CC9957
-- the palette's warm ground (a cool grey gives a blue cast under the bronze border)
local BACKGROUND = { ns.PALETTE.ground[1], ns.PALETTE.ground[2], ns.PALETTE.ground[3], 0.9 }
local MUTE = 0.85                                   -- class / quality colour multiplier

-- tooltips that follow the main one's scale and colours
local SATELLITES = {
    "ItemRefTooltip", "ShoppingTooltip1", "ShoppingTooltip2", "EmbeddedItemTooltip",
    "ItemRefShoppingTooltip1", "ItemRefShoppingTooltip2", "FriendsTooltip",
    "AuraButtonTooltip",   -- (the buff frame's own aura tooltip, Blizzard_AuraContainer: rudy 12-15)
}

-- visibility categories (items, spells, auras and plain UI tips always show)
local CAT_WORLD_UNIT   = "worldUnits"
local CAT_WORLD_OBJECT = "worldObjects"
local CAT_FRAME_UNIT   = "frameUnits"
local CAT_ACTION       = "actionBars"
local CAT_AURA         = "auras"
local CAT_OTHER        = "other"   -- Everything Else

--------------------------------------------------
-- 4. SAFETY
-- A forbidden tooltip, a secret width or a child with a secret shownWidgetCount is never restyled
-- (SetBackdrop / SetPadding would poison Blizzard's layout). Every value passes canaccessvalue
-- before it is tested, compared or concatenated.
--------------------------------------------------
-- no table: runs on every tooltip shown. One child at a time through a tail call (select(i, ...) in a
-- loop copies the rest of the list each step)
local function AnySecretWidgetCount(child, ...)
    if not child then return false end
    if issecretvalue(child.shownWidgetCount) then return true end
    return AnySecretWidgetCount(...)
end

-- (no per-frame memo: a widget can join the tooltip between two post-calls of the same build)
local function SafeToTouch(tip)
    if type(tip) ~= "table" or not tip.GetObjectType then return false end
    if tip:IsForbidden() then return false end
    if issecretvalue(tip:GetWidth()) then return false end
    return not AnySecretWidgetCount(tip:GetChildren())
end

-- Colours only (the border and background tints): no layout is touched, so the width isn't read. Reading it
-- while an item tooltip is still being built lays it out early, against a half-built embedded item, and a recipe
-- tooltip whose name only just fits then switches between two widths on every refresh. Every handler but the
-- unit restyle and the health bar's padding uses this, OnShow included.
local function SafeToColor(tip)
    if type(tip) ~= "table" or not tip.GetObjectType then return false end
    if tip:IsForbidden() then return false end
    return not AnySecretWidgetCount(tip:GetChildren())
end

-- The value, or nil when it is secret
local function Readable(value)
    if canaccessvalue(value) then return value end
    return nil
end

-- "GameTooltipTextLeft<i>" names built once: the line walks run on every unit tooltip
local LEFT_LINE_NAMES = setmetatable({}, { __index = function(t, i)
    local name = "GameTooltipTextLeft" .. i
    t[i] = name
    return name
end })

local function LeftLine(i)
    return _G[LEFT_LINE_NAMES[i]]
end

local function ColorToHex(r, g, b)
    return ("|cff%02x%02x%02x"):format(r * 255, g * 255, b * 255)
end

local function Mute(r, g, b)
    return r * MUTE, g * MUTE, b * MUTE
end

--------------------------------------------------
-- 5. COLOURS
--------------------------------------------------
local function GetReactionColor(unit)
    local reaction = Readable(UnitReaction(unit, "player"))
    if not reaction then return nil end
    return REACTION_COLORS[reaction]
end

local function GetClassColor(unit)
    if not Readable(UnitIsPlayer(unit)) then return nil end
    local classFile = select(2, UnitClass(unit))
    if not Readable(classFile) then return nil end
    local color = C_ClassColor.GetClassColor(classFile)
    if not color then return nil end
    -- one table per class, kept while the colour stays the same (a unit tooltip asks 2-3 times per build).
    -- Callers only read it.
    local cached = TIP.classColors[classFile]
    if not (cached and cached[1] == color.r and cached[2] == color.g and cached[3] == color.b) then
        cached = { color.r, color.g, color.b }
        TIP.classColors[classFile] = cached
    end
    return cached
end
TIP.classColors = {}
TIP.WHITE = { 1, 1, 1 }

-- classColor / reactionColor: a settings preview's made-up unit (the real tooltip passes the unit only)
local function GetUnitBorderColor(unit, classColor, reactionColor)
    local db = GetDb()
    if not db then return nil end
    if db.borderByClass then
        local class = classColor or GetClassColor(unit)
        if class then return class end
    end
    if db.borderByReaction then
        return reactionColor or GetReactionColor(unit)
    end
    return nil
end

--------------------------------------------------
-- 6. APPEARANCE
--------------------------------------------------
local applyingBackdrop = false

local function ApplyColors(tip, borderColor)
    if applyingBackdrop or not SafeToColor(tip) or not tip.NineSlice then return end
    applyingBackdrop = true

    local bg = BACKGROUND
    local db = GetDb()
    local alpha = db and tonumber(db.opacity) or bg[4]   -- Background Opacity (Look)
    -- Background Opacity is the background texture's own alpha, not its colour's:
    -- ClassicUI Forever's Bronze theme draws a copy of the background that follows the texture's alpha
    -- only, so a colour alpha left that copy solid black
    pcall(tip.NineSlice.SetCenterColor, tip.NineSlice, bg[1], bg[2], bg[3], 1)
    local center = tip.NineSlice.Center
    if center and center.SetAlpha then pcall(center.SetAlpha, center, alpha) end

    local c = borderColor or DEFAULT_BORDER_COLOR
    pcall(tip.NineSlice.SetBorderColor, tip.NineSlice, c[1], c[2], c[3], 1)
    if TIP.borderColorOf then TIP.borderColorOf[tip] = c end   -- (the health bar's border follows it)

    applyingBackdrop = false
end

local function ApplyScale(tip)
    local db = GetDb()
    if not db or not tip or not tip.SetScale then return end
    pcall(tip.SetScale, tip, db.scale or 1)
end

local function ApplyScaleToAll()
    ApplyScale(GameTooltip)
    for _, name in ipairs(SATELLITES) do
        local tip = _G[name]
        if tip and tip.SetScale and tip.GetObjectType then ApplyScale(tip) end
    end
end

-- FlareUI's look for the unit health bar: the FlareUI Dark texture in a thin FlareUI
-- border, on a dark back. Used on FlareUI's own bars only (the overlay below, the settings sample).
function TIP.StyleHealthBar(bar)
    local LSM = LibStub("LibSharedMedia-3.0", true)
    local tex = LSM and LSM:Fetch("statusbar", "FlareUI Dark", true)
    if tex then bar:SetStatusBarTexture(tex) end
    if bar.fuiBack then return end
    bar.fuiBack = bar:CreateTexture(nil, "BACKGROUND")
    bar.fuiBack:SetAllPoints()
    bar.fuiBack:SetColorTexture(0.04, 0.04, 0.04, 1)
    local edge = LSM and LSM:Fetch("border", "FlareUI Thin", true)
    if not edge then return end
    local border = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    border:SetPoint("TOPLEFT", -2, 2)
    border:SetPoint("BOTTOMRIGHT", 2, -2)
    border:SetFrameLevel(bar:GetFrameLevel() + 1)
    border:SetBackdrop({ edgeFile = edge, edgeSize = ns.BorderEdgeSize(edge, 8) })
    local c = ns.BORDER_COLOR
    border:SetBackdropBorderColor(c.r, c.g, c.b, 1)
    bar.fuiBorder = border
end

-- Health Bar (Content tab): Off, Below the tooltip or Inside it. FlareUI's own bar does both;
-- Blizzard's bar (GameTooltipStatusBar) is only ever hidden: writing to it taints, and its health can be
-- secret. FlareUI's bar reads the same health Blizzard's does (the unit's GUID it watches), and its
-- border takes the tooltip's border colour. Inside: the tooltip grows at the bottom to hold it.
local INSIDE_PAD = 14          -- the room Inside adds under the lines
local INSIDE_X, INSIDE_Y = 10, 10
-- Health Numbers: "385 / 385" on the bar, which grows to hold the text
local BAR_HEIGHT, NUMBERS_HEIGHT = 8, 12
function TIP.HealthBarMode(db)
    db = db or GetDb()
    if not db or db.hideHealthBar then return "off" end
    return db.healthBarPlace == "inside" and "inside" or "below"
end
function TIP.HealthNumbers(db)
    db = db or GetDb()
    return db and not db.hideHealthBar and db.healthBarNumbers == true or false
end
-- the room an Inside bar needs under the lines
function TIP.InsidePad(numbers)
    return INSIDE_PAD + (numbers and NUMBERS_HEIGHT - BAR_HEIGHT or 0)
end
-- the bar's number text, made once per bar, over its border
function TIP.HealthText(bar)
    if bar.fuiText then return bar.fuiText end
    local holder = CreateFrame("Frame", nil, bar)
    holder:SetAllPoints()
    holder:SetFrameLevel(bar:GetFrameLevel() + 2)
    local text = holder:CreateFontString(nil, "OVERLAY", "TextStatusBarText")
    text:SetPoint("CENTER", 0, 0)
    bar.fuiText = text
    return text
end
-- The numbers of the unit behind a GUID. Health can be secret: handed to the text unread
-- (SetFormattedText takes secrets). No readable unit token: no text.
function TIP.SetHealthText(text, guid)
    local unit = guid and UnitTokenFromGUID and UnitTokenFromGUID(guid)
    if not (canaccessvalue(unit) and unit) then
        if text:IsShown() then
            text:SetText("")
            text:Hide()
        end
        return
    end
    local cur, max = UnitHealth(unit), UnitHealthMax(unit)
    if not pcall(text.SetFormattedText, text, "%s / %s", cur, max) then text:SetText("") end
    text:Show()
end
-- where a bar of FlareUI's sits on its tooltip
function TIP.PlaceHealthBar(bar, tip, mode, numbers)
    bar:ClearAllPoints()
    bar:SetHeight(numbers and NUMBERS_HEIGHT or BAR_HEIGHT)
    if mode == "inside" then
        bar:SetPoint("BOTTOMLEFT", tip, "BOTTOMLEFT", INSIDE_X, INSIDE_Y)
        bar:SetPoint("BOTTOMRIGHT", tip, "BOTTOMRIGHT", -INSIDE_X, INSIDE_Y)
    else
        bar:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 2, -4)
        bar:SetPoint("TOPRIGHT", tip, "BOTTOMRIGHT", -2, -4)
    end
end
TIP.INSIDE_PAD = INSIDE_PAD
-- the tooltip border's colour as last set (ApplyColors), for the bar's border
local borderColorOf = setmetatable({}, { __mode = "k" })
TIP.borderColorOf = borderColorOf
-- Blizzard's own colours: green at full health to red at none (HealthBar_OnValueChanged)
local function HealthColor(value)
    if not canaccessvalue(value) or type(value) ~= "number" then return 0, 1, 0 end
    if value > 0.5 then return (1 - value) * 2, 1, 0 end
    return 1, value * 2, 0
end

-- The room is checked against the tooltip's real padding, not remembered: Blizzard clears it (OnHide,
-- backdrop styles, embedded items) and the bar's GUID can arrive after the unit post-call.
-- Returns whether the room is there; false = the bar must not sit inside (it would cover the last line).
local paddedTip
local function SetInsidePadding(tip, on, pad)
    pad = pad or INSIDE_PAD
    -- (never on a tooltip FlareUI leaves alone: SetPadding there would poison Blizzard's layout, section 4)
    if on and not SafeToTouch(tip) then on = false end
    if on then
        local ok, right, bottom, left, top = pcall(tip.GetPadding, tip)
        if not (ok and canaccessvalue(bottom) and canaccessvalue(right) and canaccessvalue(left) and canaccessvalue(top)) then
            return false
        end
        if (bottom or 0) < pad then
            if not pcall(tip.SetPadding, tip, right or 0, pad, left or 0, top or 0) then return false end
        end
        paddedTip = tip
        return true
    elseif paddedTip == tip then
        local ok, right, _, left, top = pcall(tip.GetPadding, tip)
        if ok and canaccessvalue(right) and canaccessvalue(left) and canaccessvalue(top) then
            pcall(tip.SetPadding, tip, right or 0, 0, left or 0, top or 0)
        end
        paddedTip = nil
    end
    return false
end
TIP.SetInsidePadding = SetInsidePadding

local function SetupHealthOverlay()
    local blizz, tip = _G.GameTooltipStatusBar, _G.GameTooltip
    if TIP.healthOverlay or not (blizz and tip) then return end
    local bar = CreateFrame("StatusBar", nil, tip)
    bar:SetMinMaxValues(0, 1)
    TIP.StyleHealthBar(bar)
    bar:Hide()
    TIP.healthOverlay = bar
    -- the Inside room goes with the tooltip (a plain text tooltip after it has none)
    tip:HookScript("OnHide", function() SetInsidePadding(tip, false) end)
    local watcher, wait, lastMode, lastColor, lastNumbers = CreateFrame("Frame", nil, tip), 0, nil, nil, nil
    local text = TIP.HealthText(bar)
    watcher:SetScript("OnUpdate", function(_, elapsed)
        wait = wait + elapsed
        if wait < 0.05 then return end
        wait = 0
        local mode = TIP.HealthBarMode()
        local guid = mode ~= "off" and blizz:GetAttribute("guid")
        -- (a unit whose identity the game hides gives a secret GUID: no truth test on it, and no API call
        -- from addon code takes it, so no bar)
        if not canaccessvalue(guid) then guid = nil end
        if not guid then
            -- from a unit straight onto an object, the tooltip never hides: the Inside room
            -- goes with the bar, or an empty strip stays under the lines
            if bar:IsShown() then
                bar:Hide()
                SetInsidePadding(tip, false)
                lastMode = nil
            end
            return
        end
        -- Inside only with the room under the lines (made here too: the GUID may come after the
        -- post-call); without it, Below for this tooltip, so it never covers a line
        local numbers = TIP.HealthNumbers()
        if mode == "inside" and not SetInsidePadding(tip, true, TIP.InsidePad(numbers)) then mode = "below" end
        if mode ~= lastMode or numbers ~= lastNumbers then
            lastMode, lastNumbers = mode, numbers
            TIP.PlaceHealthBar(bar, tip, mode, numbers)
        end
        TIP.SetHealthText(text, numbers and guid)
        -- (the health can be secret in restricted content: never compared or tested then, only handed to
        -- the bar; a value that can't be read is never nil)
        local value = UnitPercentHealthFromGUID and UnitPercentHealthFromGUID(guid)
        if canaccessvalue(value) then
            if value ~= nil then
                pcall(bar.SetValue, bar, value)
                bar:SetStatusBarColor(HealthColor(value))
            end
        else
            pcall(bar.SetValue, bar, value)
            -- (a hidden value can't pick a shade: green. Without a colour the bar would be white)
            bar:SetStatusBarColor(HealthColor(value))
        end
        local c = borderColorOf[tip]
        if c and c ~= lastColor and bar.fuiBorder then
            lastColor = c
            bar.fuiBorder:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        end
        if not bar:IsShown() then bar:Show() end
    end)
end

-- After each unit tooltip: Blizzard's bar hidden (FlareUI's bar takes its place, or none: Off), and
-- the room for an Inside bar. Hide only: writing to Blizzard's bar taints.
local function HideHealthBar(isUnit)
    local db = GetDb()
    local bar, tip = _G.GameTooltipStatusBar, _G.GameTooltip
    if not (db and bar and tip) then return end
    bar:Hide()
    local guid = bar:GetAttribute("guid")   -- (secret for a hidden unit: no bar, so no room)
    SetInsidePadding(tip, isUnit and TIP.HealthBarMode(db) == "inside" and canaccessvalue(guid) and (guid and true) or false)
end

--------------------------------------------------
-- 7. UNIT TOOLTIP CONTENT
--------------------------------------------------
-- Level line tag: a rare elite counts as rare, a "??" elite as a boss (as Blizzard shows them)
local CLASS_TAGS = {
    boss  = "|cffff4040(" .. L["Boss"] .. ")|r",
    elite = "|cffffd100(" .. L["Elite"] .. ")|r",
    rare  = "|cffffd100(" .. L["Rare"] .. ")|r",
}
local function ClassTag(unit, level)
    local class = Readable(UnitClassification(unit))
    if class == "worldboss" then return CLASS_TAGS.boss end
    if (class == "elite" or class == "rareelite") and level and level < 0 then return CLASS_TAGS.boss end
    if class == "rare" or class == "rareelite" then return CLASS_TAGS.rare end
    if class == "elite" then return CLASS_TAGS.elite end
    return nil
end

-- Drops the "right click for frame settings" line, and the PvP line with Show PvP off
local function ScrubLines(tip)
    local db = GetDb()
    local rightClick = _G.UNIT_POPUP_RIGHT_CLICK
    local pvp = db and db.showPvP == false and _G.PVP_ENABLED or nil
    for i = 2, tip:NumLines() do
        local line = LeftLine(i)
        local text = line and line:GetText()
        if canaccessvalue(text) and type(text) == "string" then
            if rightClick and text == rightClick then
                line:SetText(nil)
                -- with the blank spacer line above it (never the name line)
                local previous = i > 2 and LeftLine(i - 1)
                if previous then previous:SetText(nil) end
            elseif pvp and text == pvp then
                line:SetText(nil)
            end
        end
    end
end

-- Name in class colour (reaction colour for NPCs)
local function ColorName(tip, unit)
    local db = GetDb()
    if not db or db.nameColor ~= "class" then return end
    local line = _G.GameTooltipTextLeft1
    local text = line and line:GetText()
    if not (canaccessvalue(text) and type(text) == "string") then return end
    local color = GetClassColor(unit) or GetReactionColor(unit)
    if not color then return end
    line:SetText(ColorToHex(color[1], color[2], color[3]) .. text .. "|r")
end

-- Quest difficulty colour of a level, by Blizzard's steps (Forever does not load
-- DifficultyUtil.GetRelativeDifficultyColor); nil when the player's level is unreadable
local DIFFICULTY_FALLBACK = {
    impossible = { r = 1, g = 0.1, b = 0.1 }, verydifficult = { r = 1, g = 0.5, b = 0.25 },
    difficult = { r = 1, g = 0.82, b = 0 }, standard = { r = 0.25, g = 0.75, b = 0.25 },
    trivial = { r = 0.5, g = 0.5, b = 0.5 },
}
local function LevelColor(level)
    local key
    if level < 0 then
        key = "impossible"
    else
        local mine = Readable(UnitEffectiveLevel and UnitEffectiveLevel("player")) or Readable(UnitLevel("player"))
        if not mine then return nil end
        local diff = level - mine
        local green = (UnitQuestTrivialLevelRange and Readable(UnitQuestTrivialLevelRange("player"))) or 8
        if diff >= 5 then key = "impossible"
        elseif diff >= 3 then key = "verydifficult"
        elseif diff >= -4 then key = "difficult"
        elseif -diff <= green then key = "standard"
        else key = "trivial" end
    end
    local colors = _G.QuestDifficultyColors
    return (colors and colors[key]) or DIFFICULTY_FALLBACK[key]
end

local function PlayerClassName(unit)
    if not Readable(UnitIsPlayer(unit)) then return nil end
    local name = UnitClass(unit)
    if canaccessvalue(name) and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- "Level N" in the difficulty colour, the rest in the reaction colour (white plus the class name for
-- players); Blizzard's bracketed tags give way to the one ClassTag
local function ColorLevelLine(tip, unit)
    local className = PlayerClassName(unit)
    local color = className and TIP.WHITE or GetReactionColor(unit)
    if not color then return end
    local levelWord = _G.LEVEL
    if not levelWord then return end
    local level = Readable(UnitLevel(unit))
    local difficulty = level and ((not Readable(UnitIsFriend("player", unit)) and ns.LevelDifficultyColor(unit, level))
        or LevelColor(level))
    local tag = ClassTag(unit, level)
    local levelStart = "^" .. levelWord
    for i = 2, tip:NumLines() do
        local line = LeftLine(i)
        local text = line and line:GetText()
        if canaccessvalue(text) and type(text) == "string" and text:find(levelStart) then
            local reaction = ColorToHex(color[1], color[2], color[3])
            local head, rest = text:match("^(" .. levelWord .. "%s+%S+)(.*)$")
            if not head then head, rest = nil, text end
            if tag or className then rest = rest:gsub("%s*%b()", "") end
            if className then rest = rest .. " " .. className end
            local out
            if difficulty and head then
                out = ColorToHex(difficulty.r, difficulty.g, difficulty.b) .. head .. "|r"
            else
                out = reaction .. (head or "") .. "|r"
            end
            if rest ~= "" then out = out .. reaction .. rest .. "|r" end
            if tag then out = out .. " " .. tag end
            line:SetText(out)
            return true
        end
    end
end

-- A player's class line; ColorLevelLine puts the class on the level line
local function RemoveClassLine(tip, unit)
    local className = PlayerClassName(unit)
    if not className then return end
    for i = 2, tip:NumLines() do
        local line = LeftLine(i)
        local text = line and line:GetText()
        if canaccessvalue(text) and text == className then
            line:SetText(nil)
            return
        end
    end
end

-- The guild line as "<Guild>" in your guild chat colour, the rank after it in grey (Malkkav 12-16; the
-- client writes the bare name in white). text: the line as the client wrote it (the name, maybe with -Realm).
TIP.GUILD_GREEN = { 0.25, 1, 0.25 }   -- (Blizzard's guild chat colour, while ChatTypeInfo isn't there)
function TIP.GuildText(text, rank)
    local c = _G.ChatTypeInfo and _G.ChatTypeInfo.GUILD
    local r, g, b = c and c.r or TIP.GUILD_GREEN[1], c and c.g or TIP.GUILD_GREEN[2], c and c.b or TIP.GUILD_GREEN[3]
    if text:sub(1, 1) ~= "<" then text = "<" .. text .. ">" end
    local out = ColorToHex(r, g, b) .. text .. "|r"
    if rank and rank ~= "" then
        local grey = _G.GRAY_FONT_COLOR
        out = out .. " " .. ColorToHex(grey and grey.r or 0.5, grey and grey.g or 0.5, grey and grey.b or 0.5) .. "(" .. rank .. ")|r"
    end
    return out
end

-- Show Guild Name off: no guild line. Show Guild Ranks: the rank after the name. The line has no type of
-- its own, so it is found by the guild's name, in whatever form the client writes it.
local function ApplyGuildLine(tip, unit)
    local db = GetDb()
    if not db then return end
    if not Readable(UnitIsPlayer(unit)) then return end
    local guild, rank = GetGuildInfo(unit)
    if not (canaccessvalue(guild) and type(guild) == "string" and guild ~= "") then return end
    for i = 2, tip:NumLines() do
        local line = LeftLine(i)
        local text = line and line:GetText()
        if canaccessvalue(text) and type(text) == "string" and text:find(guild, 1, true) then
            if db.showGuild == false then
                line:SetText(nil)
            elseif text:find("|c", 1, true) then
                -- (already ours: the tooltip asked again)
            else
                local showRank = db.showGuildRank and canaccessvalue(rank) and type(rank) == "string" and rank ~= ""
                line:SetText(TIP.GuildText(text, showRank and rank or nil))
            end
            return
        end
    end
end

-- Faction line in Blizzard's faction colours, or gone with Show Faction off
local FACTION_LINE_COLORS = {
    { word = "FACTION_HORDE",    hex = "|cffe60d12" },
    { word = "FACTION_ALLIANCE", hex = "|cff4a9eff" },
}
local function ColorFactionLine(tip)
    for i = 2, tip:NumLines() do
        local line = LeftLine(i)
        local text = line and line:GetText()
        if canaccessvalue(text) and type(text) == "string" then
            for _, f in ipairs(FACTION_LINE_COLORS) do
                local word = _G[f.word]
                if word and text == word then
                    local db = GetDb()
                    if db and db.showFaction == false then
                        line:SetText(nil)
                    else
                        line:SetText(f.hex .. text .. "|r")
                    end
                    return
                end
            end
        end
    end
end

local function AddTargetLine(tip, unit)
    local db = GetDb()
    if not (db and db.showTarget) then return end
    local target = unit .. "target"
    -- a truth test or comparison on a secret throws
    if not Readable(UnitExists(target)) then return end
    local prefix = (_G.TARGET or "Target") .. ": "
    if Readable(UnitIsUnit(target, "player")) then
        tip:AddLine(prefix .. "|cffff4040" .. (_G.YOU or "You") .. "|r")
        return
    end
    local color = GetClassColor(target) or GetReactionColor(target) or DEFAULT_BORDER_COLOR
    local name = UnitName(target)
    if not canaccessvalue(name) then
        -- a secret name can still be concatenated and shown
        local ok, text = pcall(function() return prefix .. name end)
        if ok then tip:AddLine(text, color[1], color[2], color[3]) end
        return
    end
    if not name or name == "" then return end
    tip:AddLine(prefix .. ColorToHex(color[1], color[2], color[3]) .. name .. "|r")
end

-- Show Item Level: weapons and armour, in Blizzard's gold, unless the game already put its own item
-- level line in
local ITEM_LEVEL_LINE = Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemLevel
local function AddItemLevelLine(tip, data)
    local db = GetDb()
    if not (db and db.itemLevel and TIP.DetailsShown(db)) then return end
    local lines = data and data.lines
    if ITEM_LEVEL_LINE and type(lines) == "table" then
        for _, line in ipairs(lines) do
            if canaccessvalue(line) and type(line) == "table" and line.type == ITEM_LEVEL_LINE then return end
        end
    end
    local _, link = TooltipUtil.GetDisplayedItem(tip)
    if not (canaccessvalue(link) and link) then return end
    local _, _, _, _, _, classID = C_Item.GetItemInfoInstant(link)
    if classID ~= Enum.ItemClass.Weapon and classID ~= Enum.ItemClass.Armor then return end
    local ok, level = pcall(C_Item.GetDetailedItemLevelInfo, link)
    if not (ok and canaccessvalue(level) and type(level) == "number" and level > 1) then return end
    local c = NORMAL_FONT_COLOR
    tip:AddLine((_G.ITEM_LEVEL or L["Item Level %d"]):format(level), c.r, c.g, c.b)
    -- (no Show here: Blizzard shows the tooltip after every post-call ran, TooltipDataHandler. A Show of our own
    -- would lay it out once more before other addons' lines came in, which can make recipe tooltips flicker)
end

-- "Item ID 12345" / "Spell ID 678" in grey; a secret id is left out
-- Hold Shift for Details (tooltips.compareShift): IDs and the item level wait for
-- Shift, as the comparison with your worn gear does. Off: they always show.
function TIP.DetailsShown(db)
    return not (db and db.compareShift) or IsShiftKeyDown() and true or false
end

local function AddIdLine(tip, key, label, data)
    local db = GetDb()
    local id = data and data.id
    if not (db and db[key] and TIP.DetailsShown(db) and canaccessvalue(id) and type(id) == "number") then return end
    tip:AddDoubleLine(" ", label .. " " .. id, nil, nil, nil, 0.5, 0.5, 0.5)
    -- (no Show: Blizzard lays the tooltip out after the post-calls, see AddItemLevelLine)
end

--------------------------------------------------
-- 8. VISIBILITY
--------------------------------------------------
local ACTION_OWNER_PATTERNS = { "^ActionButton", "^MultiBar", "^PetActionButton", "^StanceButton",
                                "^OverrideActionBarButton", "^ExtraActionButton", "^ZoneAbilityFrame" }

local function OwnerIsActionButton(tip)
    local owner = tip:GetOwner()
    if not owner or owner:IsForbidden() then return false end
    if owner.action ~= nil then return true end
    local name = owner.GetName and owner:GetName()
    if not name then return false end
    for _, pattern in ipairs(ACTION_OWNER_PATTERNS) do
        if name:find(pattern) then return true end
    end
    return false
end

local function MouseIsOverWorld()
    return WorldFrame:IsMouseMotionFocus()
end

-- per category: "always" shows, "combat" hides in combat, "never" hides
local function ShouldHide(category)
    local db = GetDb()
    -- the Gamepad UI keeps the mouse on the world, so world and UI cannot be told apart
    if not db or ns.IsGamepadUI() then return false end
    local mode = db.visibility and db.visibility[category] or "always"
    if mode == "always" then return false end
    if IsShiftKeyDown() then return false end
    if mode == "never" then return true end
    local inCombat = UnitAffectingCombat("player")
    if not canaccessvalue(inCombat) then inCombat = InCombatLockdown() end
    return inCombat and true or false
end

-- Tooltips > On action/data bars, for FlareUI's own bars (the XP bar): true while it hides them (Hold
-- Shift shows them). With the Tooltips module off, nothing is hidden.
function ns.Tooltips.BarTooltipHidden()
    local db = GetDb()
    if not (db and db.enabled) then return false end
    return ShouldHide(CAT_ACTION)
end

local function HideIfNeeded(tip, category)
    if ShouldHide(category) then
        tip:Hide()
        return true
    end
    return false
end

--------------------------------------------------
-- 9. TOOLTIP HOOKS
--------------------------------------------------
-- A usable unit token: a secret one falls back to the owner frame's unit, or "mouseover" over the
-- world; nil leaves the tooltip as Blizzard drew it
local function TooltipUnit(tip)
    local _, unit = TooltipUtil.GetDisplayedUnit(tip)
    if canaccessvalue(unit) and unit == nil then unit = select(2, tip:GetUnit()) end
    if canaccessvalue(unit) and type(unit) == "string" then return unit end
    local owner = tip:GetOwner()
    if owner and not owner:IsForbidden() then
        local ownerUnit = owner.unit
        if canaccessvalue(ownerUnit) and ownerUnit == nil and owner.GetAttribute then ownerUnit = owner:GetAttribute("unit") end
        if canaccessvalue(ownerUnit) and type(ownerUnit) == "string" then return ownerUnit end
    end
    if MouseIsOverWorld() then return "mouseover" end
end

-- A player's tooltip carries secret text and fails SafeToTouch: only the restyling is gated
local function OnTooltipSetUnit(tip)
    if tip ~= GameTooltip or tip:IsForbidden() then return end
    local unit = TooltipUnit(tip)
    local category = MouseIsOverWorld() and CAT_WORLD_UNIT or CAT_FRAME_UNIT
    if not unit then
        HideIfNeeded(tip, category)
        return
    end
    if not Readable(UnitExists(unit)) then return end
    if HideIfNeeded(tip, category) then return end

    AddTargetLine(tip, unit)
    HideHealthBar(true)
    if not SafeToTouch(tip) then return end
    ScrubLines(tip)
    ColorName(tip, unit)
    ApplyGuildLine(tip, unit)
    -- the class line goes only once it is on the level line: on a client whose level line does not
    -- start with LEVEL (ruRU: "60-го уровня") it stays where it is
    if ColorLevelLine(tip, unit) then RemoveClassLine(tip, unit) end
    ColorFactionLine(tip)
    ApplyColors(tip, GetUnitBorderColor(unit))
end

-- "Action bars": every tooltip type an action button shows (spells and items, but also pet actions,
-- macros, mounts, toys and flyouts)
-- (runs for every tooltip of every type: with action bar tips set to "always" nothing is checked)
local function OnTooltipSetAny(tip)
    if tip ~= GameTooltip then return end
    local db = GetDb()
    local mode = db and db.visibility and db.visibility[CAT_ACTION] or "always"
    if mode == "always" then return end
    if SafeToColor(tip) and OwnerIsActionButton(tip) then HideIfNeeded(tip, CAT_ACTION) end
end

-- quality -> muted border colour, one table per quality (item tooltips refresh several times a second)
local qualityBorder = {}

-- The tooltips players read: the main one and its satellites. Other addons' own tooltips (most are
-- hidden scanners that read an item's lines, as #308's) get no colours and no added lines: one table read.
-- Keyed by frame, filled as the globals exist.
TIP.shown, TIP.notShown = {}, setmetatable({}, { __mode = "k" })
function TIP.IsShownTip(tip)
    local shown = TIP.shown
    if shown[tip] then return true end
    if TIP.notShown[tip] then return false end
    if tip == GameTooltip then shown[tip] = true return true end
    for _, name in ipairs(SATELLITES) do
        local frame = _G[name]
        if frame then shown[frame] = true end
    end
    if shown[tip] then return true end
    TIP.notShown[tip] = true
    return false
end

local function OnTooltipSetItem(tip, data)
    if not TIP.IsShownTip(tip) then return end
    if not SafeToColor(tip) then return end   -- (colours and added lines only: no width read, see SafeToColor)

    local db = GetDb()
    local color
    if db and db.borderByQuality then
        local _, link = TooltipUtil.GetDisplayedItem(tip)
        if canaccessvalue(link) and link then
            local quality = select(3, C_Item.GetItemInfo(link))
            if canaccessvalue(quality) and quality then
                color = qualityBorder[quality]
                if not color then
                    local r, g, b = C_Item.GetItemQualityColor(quality)
                    if r then
                        color = { Mute(r, g, b) }
                        qualityBorder[quality] = color
                    end
                end
            end
        end
    end
    ApplyColors(tip, color)
    AddItemLevelLine(tip, data)
    AddIdLine(tip, "showItemID", L["Item ID"], data)
end

local function OnTooltipSetSpell(tip, data)
    if not TIP.IsShownTip(tip) then return end
    if not SafeToColor(tip) then return end
    ApplyColors(tip, nil)
    AddIdLine(tip, "showSpellID", L["Spell ID"], data)
end

local function OnTooltipSetAura(tip, data)
    if not TIP.IsShownTip(tip) then return end
    if tip == GameTooltip and not tip:IsForbidden() and HideIfNeeded(tip, CAT_AURA) then return end
    if not SafeToColor(tip) then return end
    ApplyColors(tip, nil)
    AddIdLine(tip, "showSpellID", L["Spell ID"], data)
end

-- Anything not a unit / item / spell / aura: world objects and plain UI frames
local function OnTooltipShow(tip)
    if tip ~= GameTooltip or not SafeToColor(tip) then return end
    -- a secret name still means a unit, handled in its own post-call
    local unitName = tip:GetUnit()
    if issecretvalue(unitName) or unitName then return end
    if MouseIsOverWorld() and HideIfNeeded(tip, CAT_WORLD_OBJECT) then return end
    -- Everything Else: a tooltip in Blizzard's spot for anything but the world, units and action bars
    if tip.fuiOther and HideIfNeeded(tip, CAT_OTHER) then return end
    -- Blizzard shows a tooltip after its post-calls: an item keeps the quality border just set
    if not tip:IsTooltipType(Enum.TooltipDataType.Item) then ApplyColors(tip, nil) end
    HideHealthBar(false)
end

--------------------------------------------------
-- 9b. GATHERING NODES
--------------------------------------------------
-- A herb or ore node's tooltip gets the skill it asks after the game's own profession line
-- ("Requires Herbalism: 125"), and "Your skill: 18" when you have that profession. Always on with the
-- module. The node is found by the game object entry in its GUID, the same in every client language.
-- [skill line] = { [required skill] = { game object entries } } (classic node data; each comment
-- names the nodes)
TIP.GATHER_NODES = {
    [182] = {   -- Herbalism
        [1] = { 1617, 1618, 3724, 3725 },   -- Silverleaf, Peacebloom
        [15] = { 1619, 3726 },   -- Earthroot
        [50] = { 1620, 3727 },   -- Mageroyal
        [70] = { 1621, 3729 },   -- Briarthorn
        [85] = { 2045 },   -- Stranglekelp
        [100] = { 1622, 3730 },   -- Bruiseweed
        [115] = { 1623 },   -- Wild Steelbloom
        [120] = { 1628 },   -- Grave Moss
        [125] = { 1624 },   -- Kingsblood
        [150] = { 2041 },   -- Liferoot
        [160] = { 2042 },   -- Fadeleaf
        [170] = { 2046 },   -- Goldthorn
        [185] = { 2043 },   -- Khadgar's Whisker
        [195] = { 2044 },   -- Wintersbite
        [205] = { 2866 },   -- Firebloom
        [210] = { 142140, 180165 },   -- Purple Lotus
        [220] = { 142141, 176642 },   -- Arthas' Tears
        [230] = { 142142, 176636, 180164 },   -- Sungrass
        [235] = { 142143, 183046 },   -- Blindweed
        [245] = { 142144 },   -- Ghost Mushroom
        [250] = { 142145, 176637 },   -- Gromsblood
        [260] = { 176583, 176638, 180167 },   -- Golden Sansam
        [270] = { 176584, 176639, 180168 },   -- Dreamfoil
        [280] = { 176586, 176640, 180166 },   -- Mountain Silversage
        [285] = { 176587, 176641 },   -- Plaguebloom
        [290] = { 176588 },   -- Icecap
        [300] = { 176589 },   -- Black Lotus
    },
    [186] = {   -- Mining
        [1] = { 1731, 2055, 3763, 103713, 181248 },   -- Copper Vein
        [65] = { 1610, 1667, 1732, 2054, 3764, 103711, 181249 },   -- Incendicite Mineral Vein, Tin Vein
        [75] = { 1733, 2653, 73940, 105569 },   -- Silver Vein, Lesser Bloodstone Deposit, Ooze Covered Silver Vein
        [125] = { 1735, 73939 },   -- Iron Deposit
        [150] = { 19903 },   -- Indurium Mineral Vein
        [155] = { 1734, 73941, 150080, 181109 },   -- Gold Vein, Ooze Covered Gold Vein
        [175] = { 2040, 123310, 150079, 176645 },   -- Mithril Deposit, Ooze Covered Mithril Deposit
        [230] = { 2047, 123309, 150081, 165658, 181108 },   -- Truesilver Deposit, Ooze Covered Truesilver Deposit, Dark Iron Deposit
        [245] = { 324, 123848, 150082, 176643 },   -- Small Thorium Vein, Ooze Covered Thorium Vein
        [275] = { 175404, 177388, 180215 },   -- Rich Thorium Vein, Ooze Covered Rich Thorium Vein, Hakkari Thorium Vein
        [305] = { 181068, 181069 },   -- Small Obsidian Chunk, Large Obsidian Chunk
    },
}
-- English names, for a node whose entry is not in the list above (a node new to Forever) on an English
-- client: [name] = { skill line, required skill }
TIP.GATHER_NAMES = {
    ["Peacebloom"] = { 182, 1 }, ["Silverleaf"] = { 182, 1 }, ["Wilted Peacebloom"] = { 182, 1 },
    ["Stunted Silverleaf"] = { 182, 1 }, ["Earthroot"] = { 182, 15 }, ["Mageroyal"] = { 182, 50 },
    ["Briarthorn"] = { 182, 70 }, ["Stranglekelp"] = { 182, 85 }, ["Bruiseweed"] = { 182, 100 },
    ["Wild Steelbloom"] = { 182, 115 }, ["Grave Moss"] = { 182, 120 }, ["Kingsblood"] = { 182, 125 },
    ["Liferoot"] = { 182, 150 }, ["Fadeleaf"] = { 182, 160 }, ["Goldthorn"] = { 182, 170 },
    ["Khadgar's Whisker"] = { 182, 185 }, ["Wintersbite"] = { 182, 195 }, ["Firebloom"] = { 182, 205 },
    ["Purple Lotus"] = { 182, 210 }, ["Arthas' Tears"] = { 182, 220 }, ["Sungrass"] = { 182, 230 },
    ["Blindweed"] = { 182, 235 }, ["Ghost Mushroom"] = { 182, 245 }, ["Gromsblood"] = { 182, 250 },
    ["Golden Sansam"] = { 182, 260 }, ["Dreamfoil"] = { 182, 270 }, ["Mountain Silversage"] = { 182, 280 },
    ["Plaguebloom"] = { 182, 285 }, ["Icecap"] = { 182, 290 }, ["Black Lotus"] = { 182, 300 },
    ["Copper Vein"] = { 186, 1 }, ["Poor Copper Vein"] = { 186, 1 }, ["Tin Vein"] = { 186, 65 },
    ["Incendicite Mineral Vein"] = { 186, 65 }, ["Silver Vein"] = { 186, 75 },
    ["Lesser Bloodstone Deposit"] = { 186, 75 }, ["Ooze Covered Silver Vein"] = { 186, 75 },
    ["Iron Deposit"] = { 186, 125 }, ["Indurium Mineral Vein"] = { 186, 150 }, ["Gold Vein"] = { 186, 155 },
    ["Ooze Covered Gold Vein"] = { 186, 155 }, ["Mithril Deposit"] = { 186, 175 },
    ["Ooze Covered Mithril Deposit"] = { 186, 175 }, ["Truesilver Deposit"] = { 186, 230 },
    ["Ooze Covered Truesilver Deposit"] = { 186, 230 }, ["Dark Iron Deposit"] = { 186, 230 },
    ["Small Thorium Vein"] = { 186, 245 }, ["Ooze Covered Thorium Vein"] = { 186, 245 },
    ["Rich Thorium Vein"] = { 186, 275 }, ["Ooze Covered Rich Thorium Vein"] = { 186, 275 },
    ["Hakkari Thorium Vein"] = { 186, 275 }, ["Small Obsidian Chunk"] = { 186, 305 },
    ["Large Obsidian Chunk"] = { 186, 305 },
}
-- Vein names in every client language: [required skill] = { names }. The world object tooltip carries no
-- entry on Forever, so a vein is known by its name (ruRU 12-15). The game's own names, read from Wowhead's
-- classic, TBC, Wrath and retail data for each vein entry above (12-16): both spellings where the versions
-- differ. Two Chinese Ooze Covered names follow their siblings, unconfirmed. A vein the game never
-- translated shows its English name, which GATHER_NAMES finds on every client.
TIP.GATHER_VEINS = {
    [1] = {
        "Copper Vein", "Filon de cuivre", "Filón de cobre", "Kupferader", "Kupfervorkommen", "Veio de Cobre",
        "Vena di Rame", "Медная жила", "銅礦", "銅礦脈", "铜矿", "铜矿脉", "구리 광맥",
    },
    [65] = {
        "Filon d'incendicite", "Filon d'étain", "Filón de estaño", "Filón de incendicita",
        "Incendicite Mineral Vein", "Pyrophor-Mineralvorkommen", "Pyrophormineralvorkommen", "Tin Vein",
        "Veio de Estanho", "Veio de Incendicita", "Vena di Stagno", "Zinnader", "Zinnvorkommen",
        "Ароматитовая жила", "Оловянная Жила", "Оловянная жила", "火岩矿脉", "火岩礦脈", "錫礦", "錫礦脈", "锡矿", "锡矿脉",
        "발연 광맥", "주석 광맥",
    },
    [75] = {
        "Brühschlammbedecktes Silbervorkommen", "Depósito de Pedra-sangrenta Menor",
        "Depósito de Petrosangre inferior", "Depósito de sangrita inferior", "Filon d'argent",
        "Filon d'argent couvert de limon", "Filón de plata", "Filón de plata cubierto de moco",
        "Geringe Blutsteinablagerung", "Geringes Blutsteinvorkommen", "Gisement de pierre de sang inférieure",
        "Lesser Bloodstone Deposit", "Ooze Covered Silver Vein", "Schlammbedecktes Silbervorkommen",
        "Silberader", "Silbervorkommen", "Silver Vein", "Veio de Prata", "Veio de Prata Coberto de Gosma",
        "Vena d'Argento", "Малое месторождение кровавого камня", "Покрытая слизью серебряная жила",
        "Серебряная жила", "次級血石礦脈", "次级血石矿脉", "软泥覆盖的银矿脉", "銀礦", "銀礦脈", "银矿", "은 광맥", "저급 혈석 광맥",
        "진흙으로 덮인 은 광맥",
    },
    [125] = {
        "Deposito di Ferro", "Depósito de Ferro", "Depósito de hierro", "Eisenvorkommen", "Gisement de fer",
        "Iron Deposit", "Ooze Covered Iron Deposit", "Залежи железа", "鐵礦床", "鐵礦石", "铁矿石", "철 광맥",
    },
    [150] = {
        "Filon d'indurium", "Filón de indurio", "Indurium Mineral Vein", "Indurium-Mineralvorkommen",
        "Induriummineralvorkommen", "Veio de Indúrio", "Индарилиевая жила", "精鐵礦脈", "精铁矿脉", "인듀리움 광맥",
    },
    [155] = {
        "Brühschlammbedecktes Goldvorkommen", "Filon d'or", "Filon d'or couvert de limon", "Filón de oro",
        "Filón de oro cubierto de moco", "Gold Vein", "Goldader", "Goldvorkommen", "Ooze Covered Gold Vein",
        "Schlammbedecktes Goldvorkommen", "Veio de Ouro", "Veio de Ouro Coberto de Gosma", "Vena d'Oro",
        "Золотая жила", "Покрытая слизью золотая жила", "软泥覆盖的金矿脉", "金矿", "金矿石", "金礦石", "金礦脈", "금 광맥",
        "진흙으로 덮인 금 광맥",
    },
    [175] = {
        "Brühschlammbedeckte Mithrilablagerung", "Deposito di Mithril", "Depósito de Mithril",
        "Depósito de Mithril Coberto de Gosma", "Depósito de mitril", "Depósito de mitril cubierto de moco",
        "Gisement de mithril", "Gisement de mithril couvert de vase", "Mithril Deposit", "Mithrilablagerung",
        "Mithrilvorkommen", "Ooze Covered Mithril Deposit", "Schlammbedeckte Mithrilablagerung",
        "Мифриловые залежи", "Покрытые слизью мифриловые залежи", "秘銀礦床", "秘銀礦脈", "秘银矿脉", "軟泥覆蓋的祕銀礦脈",
        "軟泥覆蓋的秘銀礦脈", "软泥覆盖的秘银矿脉", "미스릴 광맥", "진흙으로 덮인 미스릴 광맥",
    },
    [230] = {
        "Brühschlammbedeckte Echtsilberablagerung", "Dark Iron Deposit", "Deposito di Ferroscuro",
        "Deposito di Verargento", "Deposito di Verargento Coperto di Melma", "Depósito de Ferro Negro",
        "Depósito de Veraprata", "Depósito de Veraprata Coberto de Gosma", "Depósito de hierro negro",
        "Depósito de los Hierro Negro", "Depósito de veraplata", "Depósito de veraplata cubierta de moco",
        "Dunkeleisenablagerung", "Dunkeleisenvorkommen", "Echtsilberablagerung", "Echtsilbervorkommen",
        "Gisement de sombrefer", "Gisement de vrai-argent", "Gisement de vrai-argent couvert de vase",
        "Ooze Covered Truesilver Deposit", "Schlammbedeckte Echtsilberablagerung",
        "Schlammbedecktes Echtsilbervorkommen", "Truesilver Deposit", "Залежи истинного серебра",
        "Залежи черного железа", "Покрытые слизью залежи истинного серебра", "真銀礦床", "真銀礦石", "真银矿石", "真银矿脉",
        "軟泥覆蓋的真銀礦脈", "软泥覆盖的真银矿脉", "黑鐵礦床", "黑鐵礦脈", "黑铁矿脉", "검은무쇠 광맥", "진은 광맥", "진흙으로 덮인 진은 광맥",
    },
    [245] = {
        "Brühschlammbedecktes Thoriumvorkommen", "Filon de thorium couvert de limon",
        "Filón de torio cubierto de moco", "Filón pequeño de torio", "Kleine Thoriumader",
        "Kleines Thoriumvorkommen", "Ooze Covered Thorium Vein", "Petit filon de thorium",
        "Schlammbedeckte Thoriumader", "Schlammbedecktes Thoriumvorkommen", "Small Thorium Vein",
        "Veio de Tório Coberto de Gosma", "Veio de Tório Escasso", "Vena Piccola di Torio",
        "Vena di Torio Coperta di Melma", "Малая ториевая жила", "Покрытая слизью ториевая жила", "瑟銀礦脈",
        "瑟银矿脉", "軟泥覆蓋的瑟銀礦脈", "软泥覆盖的瑟银矿脉", "작은 토륨 광맥", "진흙으로 덮인 토륨 광맥",
    },
    [275] = {
        "Brühschlammbedecktes reiches Thoriumvorkommen", "Filon de thorium Hakkari", "Filon de thorium hakkari",
        "Filon de torio de Hakkari", "Filón de torio de Hakkari", "Filón de torio enriquecido",
        "Filón de torio enriquecido cubierto de moco", "Hakkari Thorium Vein", "Hakkari Thoriumvorkommen",
        "Ooze Covered Rich Thorium Vein", "Reiche Thoriumader", "Reiches Thoriumvorkommen", "Rich Thorium Vein",
        "Riche filon de thorium", "Riche filon de thorium couvert de limon",
        "Schlammbedecktes reiches Thoriumvorkommen", "Thoriumvorkommen der Hakkari", "Veio de Tório Abundante",
        "Veio de Tório Abundante e Coberto de Gosma", "Veio de Tório Hakkari", "Vena Ricca di Torio",
        "Богатая ториевая жила", "Покрытая слизью богатая ториевая жила", "Ториевая жила Хаккари",
        "Ториевая жила племени Хаккари", "哈卡莱瑟银矿脉", "哈卡萊瑟銀礦脈", "富瑟銀礦", "富瑟銀礦脈", "富瑟银矿", "軟泥覆蓋的富瑟銀礦脈",
        "软泥覆盖的富瑟银矿脉", "진흙으로 덮인 풍부한 토륨 광맥", "풍부한 토륨 광맥", "학카리 토륨 광맥",
    },
    [305] = {
        "Frammento Grande d'Ossidiana", "Frammento Piccolo d'Ossidiana", "Grand morceau d'obsidienne",
        "Grande Estilhaço de Obsidiana", "Großer Obsidianbrocken", "Kleiner Obsidianbrocken",
        "Large Obsidian Chunk", "Pequeno Estilhaço de Obsidiana", "Petit morceau d'obsidienne",
        "Small Obsidian Chunk", "Trozo de Obsidiano grande", "Trozo de obsidiana grande",
        "Trozo de obsidiana pequeño", "Trozo pequeño de obsidiano", "Большая обсидиановая глыба",
        "Маленький кусочек обсидиана", "大型黑曜石碎块", "大黑曜石塊", "小型黑曜石碎块", "小黑曜石塊", "작은 흑요석 덩어리", "커다란 흑요석 덩어리",
    },
}

-- A herb node bears its herb's name, so the herb item names it in every language (the world object
-- tooltip carries no entry on Forever: ruRU 12-15). [herb item] = the node's English name above
TIP.GATHER_HERBS = {
    [2447] = "Peacebloom", [765] = "Silverleaf", [2449] = "Earthroot", [785] = "Mageroyal", [2450] = "Briarthorn",
    [3820] = "Stranglekelp", [2453] = "Bruiseweed", [3355] = "Wild Steelbloom", [3369] = "Grave Moss",
    [3356] = "Kingsblood", [3357] = "Liferoot", [3818] = "Fadeleaf", [3821] = "Goldthorn",
    [3358] = "Khadgar's Whisker", [3819] = "Wintersbite", [4625] = "Firebloom", [8831] = "Purple Lotus",
    [8836] = "Arthas' Tears", [8838] = "Sungrass", [8839] = "Blindweed", [8845] = "Ghost Mushroom",
    [8846] = "Gromsblood", [13464] = "Golden Sansam", [13463] = "Dreamfoil", [13465] = "Mountain Silversage",
    [13466] = "Plaguebloom", [13467] = "Icecap", [13468] = "Black Lotus",
}

-- a name as the lookup keys it: the client writes some apostrophes typographic, and case can differ
function TIP.GatherKey(name)
    return (name:gsub("\226\128\153", "'"):lower())
end

-- The node a herb's name in the client's language names, or nil. Herbs whose item isn't loaded yet are
-- asked for, and read on a later hover
function TIP.HerbByName(name)
    local map = TIP.herbNames
    if not map then map = {} TIP.herbNames = map end
    if TIP.herbsLeft ~= 0 then
        local left = 0
        local get, load = C_Item and C_Item.GetItemNameByID, C_Item and C_Item.RequestLoadItemDataByID
        for item, english in pairs(TIP.GATHER_HERBS) do
            if not map.done or not map.done[item] then
                local ok, herb = pcall(get or error, item)
                if ok and type(herb) == "string" and canaccessvalue(herb) and herb ~= "" then
                    map[TIP.GatherKey(herb)] = TIP.GATHER_NAMES[english]
                    map.done = map.done or {}
                    map.done[item] = true
                else
                    left = left + 1
                    if load then pcall(load, item) end
                end
            end
        end
        TIP.herbsLeft = left
    end
    return map[TIP.GatherKey(name)]
end

-- a vein's name in any client language: { Mining, required skill }, or nil
function TIP.VeinByName(name)
    local map = TIP.veinNames
    if not map then
        map = {}
        for required, list in pairs(TIP.GATHER_VEINS) do
            for _, vein in ipairs(list) do map[TIP.GatherKey(vein)] = { 186, required } end
        end
        TIP.veinNames = map
    end
    return map[TIP.GatherKey(name)]
end

-- The game's gathering colours: red (too low), then orange for 25 points past the requirement (a
-- skill-up every time), yellow for 25 more, green up to 100 past it, grey after
TIP.GATHER_COLORS = {
    red = { 1, 0.1, 0.1 }, orange = { 1, 0.5, 0.25 }, yellow = { 1, 1, 0 },
    green = { 0.25, 0.75, 0.25 }, grey = { 0.5, 0.5, 0.5 },
}

-- [entry] = { skill line, required skill }, built once from GATHER_NODES
function TIP.GatherEntry(entry)
    local map = TIP.gatherEntries
    if not map then
        map = {}
        for skillLine, byRequired in pairs(TIP.GATHER_NODES) do
            for required, entries in pairs(byRequired) do
                for _, id in ipairs(entries) do map[id] = { skillLine, required } end
            end
        end
        TIP.gatherEntries = map
    end
    return map[entry]
end

-- The colour key for your skill against a requirement. rank is your own skill, effective adds gear and
-- buffs: those let you gather a node above your rank, skill-ups still go by the rank.
TIP.GATHER_MAX = 300   -- the highest skill a gathering profession reaches

function TIP.GatherColor(required, rank, effective)
    if (effective or rank) < required then return "red" end
    local past = rank - required
    if past < 25 then return "orange" end
    if past < 50 then return "yellow" end
    if past < 100 then return "green" end
    return "grey"
end

-- Your profession on a skill line: name, rank, effective skill; nil when you don't have it or it can't
-- be read
function TIP.GatherSkill(skillLine)
    local get = C_SkillInfo and C_SkillInfo.GetSkillLineInfoByID
    if not get then return nil end
    local ok, info = pcall(get, skillLine)
    if not (ok and canaccessvalue(info) and type(info) == "table") then return nil end
    local name, rank, modifier = info.name, info.rank, info.modifier
    if not (canaccessvalue(name) and canaccessvalue(rank) and canaccessvalue(modifier)) then return nil end
    if type(rank) ~= "number" or rank <= 0 then return nil end
    if type(name) == "string" and name ~= "" then
        TIP.gatherNames = TIP.gatherNames or {}
        TIP.gatherNames[skillLine] = name
    end
    return name, rank, rank + (type(modifier) == "number" and modifier > 0 and modifier or 0)
end

-- The profession's name in the client's language without having it: the last one read, else the game's
-- display name
function TIP.GatherProfessionName(skillLine)
    local known = TIP.gatherNames and TIP.gatherNames[skillLine]
    if known then return known end
    local get = C_TradeSkillUI and C_TradeSkillUI.GetTradeSkillDisplayName
    if not get then return nil end
    local ok, name = pcall(get, skillLine)
    if ok and canaccessvalue(name) and type(name) == "string" and name ~= "" then return name end
    return nil
end

-- The node a world object tooltip shows: { skill line, required skill }, or nil
function TIP.GatherNode(data)
    local guid = type(data) == "table" and Readable(data.guid)
    local entry = type(guid) == "string" and tonumber(guid:match("^GameObject%-%d+%-%d+%-%d+%-%d+%-(%d+)"))
    local node = entry and TIP.GatherEntry(entry)
    if node then return node end
    local title = LeftLine(1)
    local name = title and Readable(title:GetText())
    if type(name) ~= "string" or name == "" then return nil end
    -- a herb by its herb's name, any language; the rest (veins) by their English names
    node = TIP.HerbByName(name) or TIP.VeinByName(name)
    if node then return node end
    -- (any client: a node the game never translated shows its English name)
    return TIP.GATHER_NAMES[name]
end

function TIP.OnTooltipSetObject(tip, data)
    if tip ~= GameTooltip or not SafeToColor(tip) then return end
    local db = GetDb()
    if not (db and db.enabled) then return end
    local node = TIP.GatherNode(data)
    if not node then return end
    local skillLine, required = node[1], node[2]
    local name, rank, effective = TIP.GatherSkill(skillLine)
    name = name or TIP.GatherProfessionName(skillLine)
    local color = rank and TIP.GATHER_COLORS[TIP.GatherColor(required, rank, effective)]
    local suffix = ": " .. required

    -- the game's own line names the profession ("Herbalism" / "Requires Herbalism"); without a name,
    -- the line under the node's name (a node always shows its requirement there)
    local count = Readable(tip:NumLines()) or 0
    local line
    for i = 2, count do
        local fs = LeftLine(i)
        local text = fs and Readable(fs:GetText())
        if type(text) == "string" and ((name and text:find(name, 1, true)) or (not name and i == 2)) then
            line = fs
            break
        end
    end
    if line then
        local text = line:GetText()
        if text:sub(-#suffix) ~= suffix and text:sub(-#suffix - 2) ~= suffix .. "|r" then
            if color then
                -- coloured by your skill: the game's own colour codes go
                line:SetText((text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) .. suffix)
            else
                local body = text:match("^(.-)|r$")
                line:SetText(body and (body .. suffix .. "|r") or (text .. suffix))
            end
        end
        if color then line:SetTextColor(color[1], color[2], color[3]) end
    elseif name then
        local c = color or TIP.GATHER_COLORS.red
        tip:AddLine(name .. suffix, c[1], c[2], c[3])
    else
        return
    end
    -- (at the top skill every node can be gathered: the line says nothing new, Kelvan 12-14)
    if rank and rank < TIP.GATHER_MAX then tip:AddLine(L["Your skill: %d"]:format(rank), 1, 1, 1) end
    -- (no Show: Blizzard shows the tooltip after every post-call ran, as for the item level line)
end

--------------------------------------------------
-- 10. ANCHORING
--------------------------------------------------
-- Per kind: the world (anchor), unit frames (anchorFrames), action bars (anchorBars) and everything
-- else in Blizzard's spot (anchorOther); the old anchor settings for the last two default to the unit
-- frames' one
local function AnchorKind(tooltip, parent)
    if MouseIsOverWorld() then return "world" end
    if OwnerIsActionButton(tooltip) then return "bars" end
    if parent.IsForbidden and parent:IsForbidden() then return "other" end
    local unit = parent.unit
    if not (canaccessvalue(unit) and unit) and parent.GetAttribute then unit = parent:GetAttribute("unit") end
    if canaccessvalue(unit) and type(unit) == "string" then return "frames" end
    return "other"
end

-- Mouseover on Buffs/Debuffs and Party/Raid Auras: an aura icon's tooltip, once Blizzard has given it its
-- owner, is turned to follow the pointer. Only the anchor type changes, after Blizzard's call.
-- Mouseover: one main switch (tooltips.mouseover, Settings > Look) for every kind, and per kind
-- an exception (tooltips.mouseoverKinds[kind], Settings tab > Mouseover) while it differs. Kinds: world,
-- frames, bars, auras, groupAuras, other. The old per-kind anchor settings convert once (ConvertAnchors).
local MOUSEOVER_KINDS = { "world", "frames", "bars", "auras", "groupAuras", "other" }
TIP.MOUSEOVER_KINDS = MOUSEOVER_KINDS
local function ConvertAnchors(db)
    if db.mouseoverSet then return end
    db.mouseoverSet = true
    local function On(v) return v == "cursorOffset" end
    local old = { world = On(db.anchor), frames = On(db.anchorFrames),
                  bars = On(db.anchorBars or db.anchorFrames), other = On(db.anchorOther or db.anchorFrames),
                  auras = On(db.anchorAuras), groupAuras = On(db.anchorGroupAuras) }
    db.mouseover = old.world
    db.mouseoverKinds = {}
    for _, kind in ipairs(MOUSEOVER_KINDS) do
        if old[kind] ~= old.world then db.mouseoverKinds[kind] = old[kind] end
    end
end
function TIP.Mouseover(kind)
    local db = GetDb()
    if not db then return false end
    ConvertAnchors(db)
    local own = kind and db.mouseoverKinds and db.mouseoverKinds[kind]
    if own ~= nil then return own end
    return db.mouseover == true
end
-- At the Cursor > Out of Combat: in a fight every tooltip goes back to
-- Blizzard's spot. Read when a tooltip opens; the settings page reads TIP.Mouseover, never this.
function TIP.AtCursor(kind)
    if not TIP.Mouseover(kind) then return false end
    local db = GetDb()
    if not (db and db.mouseoverOutOfCombat) then return true end
    local inCombat = UnitAffectingCombat("player")
    if not canaccessvalue(inCombat) then inCombat = InCombatLockdown() end
    return not inCombat
end
-- a kind's switch: the same as the main one is no exception
function TIP.SetKindMouseover(kind, on)
    local db = GetDb()
    if not db then return end
    ConvertAnchors(db)
    db.mouseoverKinds = db.mouseoverKinds or {}
    if (on and true or false) == (db.mouseover == true) then db.mouseoverKinds[kind] = nil else db.mouseoverKinds[kind] = on and true or false end
end
-- the main switch: every kind follows it again
function TIP.SetMouseover(on)
    local db = GetDb()
    if not db then return end
    ConvertAnchors(db)
    db.mouseover = on and true or false
    db.mouseoverKinds = {}
end

-- Offset X / Offset Y: how far a mouseover tooltip sits from the pointer
function TIP.CursorOffset()
    local db = GetDb()
    if not db then return 0, 0 end
    return tonumber(db.cursorX) or 0, tonumber(db.cursorY) or 0
end

local function OnAuraTipOwner(tip, owner)
    local kind = owner and ns.auraTipKind[owner]
    if not kind or ns.IsGamepadUI() then return end
    if TIP.AtCursor(kind == "group" and "groupAuras" or "auras") then pcall(tip.SetAnchorType, tip, "ANCHOR_CURSOR_RIGHT", TIP.CursorOffset()) end
end
local function HookAuraTooltips()
    for _, tip in ipairs({ GameTooltip, _G.AuraButtonTooltip }) do
        if tip and not tip.fuiAuraHooked and not (tip.IsForbidden and tip:IsForbidden()) then
            tip.fuiAuraHooked = true
            hooksecurefunc(tip, "SetOwner", OnAuraTipOwner)
        end
    end
end

local function ApplyAnchor(tooltip, parent)
    local db = GetDb()
    if not (db and tooltip and parent) then return end
    if tooltip ~= GameTooltip then return end
    local kind = AnchorKind(tooltip, parent)
    -- Everything Else's Show is checked as it shows (OnTooltipShow)
    tooltip.fuiOther = kind == "other" or nil

    -- the Gamepad UI has no cursor to follow
    local atCursor = not ns.IsGamepadUI() and TIP.AtCursor(kind)
    TIP.worldAtCursor = (atCursor and kind == "world") or nil
    if atCursor then
        -- (the anchor alone, as for aura tooltips above: a second SetOwner clears the tooltip again, and that
        -- clearing - its money, inserted frames, style - would run as FlareUI). Blizzard's default anchor has
        -- already pinned it to the HUD Tooltip box: that point goes first, or the tooltip hangs off both the
        -- box and the cursor and jumps as it resizes (recipe tooltips)
        tooltip:ClearAllPoints()
        pcall(tooltip.SetAnchorType, tooltip, "ANCHOR_CURSOR_RIGHT", TIP.CursorOffset())
        return
    end
    -- Tooltip Corner: Blizzard grows the tooltip from the HUD Tooltip box's
    -- nearest corner when the box isn't snapped to one, so it jumps sides as the box moves. A fixed
    -- corner puts the tooltip's same corner on the box's.
    local corner = db.corner
    local box = _G.GameTooltipDefaultContainer or _G.SharedTooltipDefaultContainer
    if corner and corner ~= "auto" and box then
        tooltip:ClearAllPoints()
        tooltip:SetPoint(corner, box, corner)
    end
end

--------------------------------------------------
-- 11. PUBLIC
--------------------------------------------------
-- One font setting on a font object (or a settings preview's font string)
function TIP.ApplyFontTo(fontObject, fontDb, sizeOffset)
    if not (fontObject and fontDb) then return end
    local flags = fontDb.flags or "NONE"
    if flags == "NONE" then flags = "" end
    -- member by member: other alphabets keep a face that has their letters
    ns.SetFontObjectFace(fontObject, ns.GetFontPath(fontDb.face or "Friz Quadrata TT"), (fontDb.size or 12) + (sizeOffset or 0), flags)
    ns.ApplyShadow(fontObject, fontDb)
end

-- Blizzard's tooltip font objects; small lines two points under the content size
local function ApplyFonts()
    local db = GetDb()
    if not db then return end
    local Apply = TIP.ApplyFontTo
    Apply(_G.GameTooltipHeaderText, db.titleFont)
    Apply(_G.GameTooltipText, db.contentFont)
    Apply(_G.GameTooltipTextSmall, db.contentFont, -2)
end

-- Compare with Shift: the comparison tooltips show only while Shift is held (Blizzard's
-- alwaysCompareItems off). Off puts back the player's own value, only when FlareUI changed it.
local COMPARE_CVAR = "alwaysCompareItems"
local function Forced()
    return ns.Tweaks and ns.Tweaks.ForcedCVars and ns.Tweaks.ForcedCVars("compare")
end

local function RestoreCompare()
    local forced = Forced()
    if forced and forced.compare ~= nil then
        pcall(SetCVar, COMPARE_CVAR, forced.compare)
        forced.compare = nil
    end
end

local function ApplyCompare()
    local db = GetDb()
    local forced = Forced()
    if not (db and forced) then return end
    if db.compareShift then
        if forced.compare == nil then forced.compare = GetCVar(COMPARE_CVAR) or "1" end
        if GetCVar(COMPARE_CVAR) ~= "0" then pcall(SetCVar, COMPARE_CVAR, 0) end
    else
        RestoreCompare()
    end
end

-- With the module off, Init never runs: the value FlareUI changed goes back here
function TIP:ShouldLoad()
    local db = GetDb()
    if db and db.enabled == false then RestoreCompare() end
    return true
end

function TIP:Refresh()
    if not self.initialized then return end
    ApplyCompare()
    ApplyFonts()
    ApplyScaleToAll()
    if GameTooltip and GameTooltip:IsShown() then
        ApplyColors(GameTooltip, nil)
        HideHealthBar(true)   -- (a unit tooltip keeps its room: the GUID check decides)
    end
end

function TIP:Init()
    if self.initialized then return end
    local db = GetDb()
    if not db then return end
    self.initialized = true
    -- Hide Faction became Show Faction: a saved "hide" turns into "show" off, once
    if db.hideFaction ~= nil then
        if db.hideFaction then db.showFaction = false end
        db.hideFaction = nil
    end
    SetupHealthOverlay()

    -- world object tooltips only fire mouse motion when the world frame tracks it
    WorldFrame:EnableMouseMotion(true)

    local add = TooltipDataProcessor.AddTooltipPostCall
    add(Enum.TooltipDataType.Unit, OnTooltipSetUnit)
    add(Enum.TooltipDataType.Item, OnTooltipSetItem)
    add(Enum.TooltipDataType.Spell, OnTooltipSetSpell)
    add(Enum.TooltipDataType.UnitAura, OnTooltipSetAura)
    if Enum.TooltipDataType.Object then add(Enum.TooltipDataType.Object, TIP.OnTooltipSetObject) end
    add(TooltipDataProcessor.AllTypes, OnTooltipSetAny)

    -- "Show threat" off: a line pre-call returning true drops the threat line without a gap
    if Enum.TooltipDataLineType and Enum.TooltipDataLineType.UnitThreat and TooltipDataProcessor.AddLinePreCall then
        TooltipDataProcessor.AddLinePreCall(Enum.TooltipDataLineType.UnitThreat, function()
            local now = GetDb()
            if now and now.showThreat == false then return true end
        end)
    end

    GameTooltip:HookScript("OnShow", OnTooltipShow)
    GameTooltip:HookScript("OnHide", function(tip) tip.fuiOther = nil; TIP.worldAtCursor = nil end)

    -- Blizzard restyles tooltips often: the colours go back on after each restyle
    hooksecurefunc("SharedTooltip_SetBackdropStyle", function(tip)
        if tip == GameTooltip or tip == _G.ItemRefTooltip or tip == _G.AuraButtonTooltip then ApplyColors(tip, nil) end
    end)
    hooksecurefunc("GameTooltip_SetDefaultAnchor", ApplyAnchor)
    HookAuraTooltips()
    -- (the aura containers' own tooltip comes with Blizzard_AuraContainer)
    if EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("Blizzard_AuraContainer", HookAuraTooltips)
    end

    -- Hold Shift for Details: the open tooltip is built again as Shift goes down or up, through Blizzard's
    -- own refresh, so the IDs and item level come and go with the comparison
    TIP.shiftWatch = TIP.shiftWatch or CreateFrame("Frame")
    TIP.shiftWatch:RegisterEvent("MODIFIER_STATE_CHANGED")
    TIP.shiftWatch:SetScript("OnEvent", function(_, _, key) TIP.OnShiftChanged(key) end)
    TIP.worldWatch = TIP.worldWatch or CreateFrame("Frame")
    TIP.worldWatch:RegisterEvent("WORLD_CURSOR_TOOLTIP_UPDATE")
    TIP.worldWatch:SetScript("OnEvent", function() TIP.OnWorldCursor() end)

    ns.AfterSettingsLoaded(ApplyCompare)   -- (a Blizzard setting: once the game has loaded its own)
    ApplyFonts()
    ApplyScaleToAll()
    -- a translation addon's second tooltip (a plain backdrop frame beside the main one): FlareUI's colours
    if EventUtil and EventUtil.ContinueOnAddOnLoaded then
        EventUtil.ContinueOnAddOnLoaded("MultiLanguage", function() TIP.StyleBackdropTip(_G.TranslationTooltipFrame) end)
    end
end

-- At the Cursor, a world unit or object: Blizzard fades its tooltip out over 1-2 s once the mouse leaves
-- it, and a tooltip on the pointer trails it all that time. Blizzard hides one it put at
-- the cursor itself at once; so does this. Only with nothing left
-- under the mouse: a soft target's tooltip still has content and stays.
function TIP.OnWorldCursor()
    local tip = GameTooltip
    if not (TIP.worldAtCursor and tip and not tip:IsForbidden() and tip:IsShown()) then return end
    local get = C_TooltipInfo and C_TooltipInfo.GetWorldCursor
    if not get or get() then return end
    TIP.worldAtCursor = nil
    tip:Hide()
end

-- only an item or spell tooltip with IDs or the item level on has something to add or take away
function TIP.OnShiftChanged(key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    local db = GetDb()
    if not (db and db.compareShift and (db.showItemID or db.showSpellID or db.itemLevel)) then return end
    local tip = GameTooltip
    if not tip or tip:IsForbidden() or not tip:IsShown() or not tip.RefreshData then return end
    local data = tip.GetPrimaryTooltipData and tip:GetPrimaryTooltipData()
    local T = Enum.TooltipDataType
    local kind = data and canaccessvalue(data.type) and data.type
    if not (T and (kind == T.Item or kind == T.Spell or kind == T.UnitAura)) then return end
    pcall(tip.RefreshData, tip)
end

-- A plain backdrop tooltip from another addon, shown with the main one: its background and border
-- in FlareUI's colours (the border as the main tooltip's: class or reaction colour when that's on)
function TIP.StyleBackdropTip(frame)
    if not (frame and frame.SetBackdropColor and frame.SetBackdropBorderColor and frame.HookScript) then return end
    if frame.FlareUI_TipStyled then return end
    frame.FlareUI_TipStyled = true
    local function Paint(self)
        local db = GetDb()
        local bg = BACKGROUND
        pcall(self.SetBackdropColor, self, bg[1], bg[2], bg[3], db and tonumber(db.opacity) or bg[4])
        local c = borderColorOf[GameTooltip] or DEFAULT_BORDER_COLOR
        pcall(self.SetBackdropBorderColor, self, c[1], c[2], c[3], 1)
    end
    frame:HookScript("OnShow", Paint)
    if frame:IsShown() then Paint(frame) end
end

--------------------------------------------------
-- 12. SETTINGS PREVIEW SAMPLE
-- A made-up tooltip in the module's own look (border, background, colours, fonts). It is a plain
-- frame with the tooltip's NineSlice: a GameTooltip needs an owner to lay out its lines.
--------------------------------------------------
do
    local PAD, GAP, SPACING, WRAP = 10, 15, 2, 230
    local SAMPLE_CLASS = "MAGE"

    local function NewTip(parent)
        local tip = CreateFrame("Frame", nil, parent, "TooltipBackdropTemplate")
        tip.fuiSample = true
        tip:EnableMouse(false)
        tip:SetFrameLevel(parent:GetFrameLevel() + 1)
        if NineSliceUtil and NineSliceUtil.GetLayout then
            pcall(NineSliceUtil.ApplyLayout, tip.NineSlice, NineSliceUtil.GetLayout("TooltipDefaultLayout"))
        end
        tip.left, tip.right = {}, {}
        -- the health bar as Blizzard's template has it: under the tooltip, its full width
        local bar = CreateFrame("StatusBar", nil, tip)
        bar:SetHeight(8)
        bar:SetPoint("TOPLEFT", tip, "BOTTOMLEFT", 2, -1)
        bar:SetPoint("TOPRIGHT", tip, "BOTTOMRIGHT", -2, -1)
        TIP.StyleHealthBar(bar)   -- (FlareUI's look, as the live overlay)
        bar:SetStatusBarColor(0.4, 1, 0)   -- (80%, in Blizzard's green-to-red)
        bar:SetMinMaxValues(0, 1)
        bar:SetValue(0.8)
        bar:Hide()
        tip.bar = bar
        return tip
    end

    local function LineString(tip, side, i)
        local fs = tip[side][i]
        if not fs then
            fs = tip:CreateFontString(nil, "ARTWORK", "GameTooltipText")
            tip[side][i] = fs
        end
        return fs
    end

    -- lines: { text, r, g, b, title = true, wrap = true, right = text, rr, rg, rb }
    -- barMode: the Health Bar's place, "off", "below" or "inside"
    local function Fill(tip, lines, barMode)
        local db = GetDb() or {}
        local width, height = 0, PAD
        for i, line in ipairs(lines) do
            local left = LineString(tip, "left", i)
            left:SetFontObject(line.title and "GameTooltipHeaderText" or "GameTooltipText")
            TIP.ApplyFontTo(left, line.title and db.titleFont or db.contentFont)
            left:SetWidth(line.wrap and WRAP or 0)
            left:SetWordWrap(line.wrap and true or false)
            left:SetJustifyH("LEFT")
            left:SetText(line[1])
            left:SetTextColor(line[2] or 1, line[3] or 1, line[4] or 1)
            left:ClearAllPoints()
            left:SetPoint("TOPLEFT", tip, "TOPLEFT", PAD, -height)
            left:Show()
            local w = left:GetStringWidth()
            if line.wrap and w > WRAP then w = WRAP end
            local h = left:GetStringHeight()
            local right = LineString(tip, "right", i)
            if line.right then
                right:SetFontObject("GameTooltipText")
                TIP.ApplyFontTo(right, db.contentFont)
                right:SetText(line.right)
                right:SetTextColor(line.rr or 1, line.rg or 1, line.rb or 1)
                right:ClearAllPoints()
                right:SetPoint("TOPRIGHT", tip, "TOPRIGHT", -PAD, -height)
                right:Show()
                w = w + GAP + right:GetStringWidth()
                h = math.max(h, right:GetStringHeight())
            else
                right:Hide()
            end
            if w > width then width = w end
            height = height + h + SPACING
        end
        for i = #lines + 1, #tip.left do tip.left[i]:Hide() end
        for i = #lines + 1, #tip.right do tip.right[i]:Hide() end
        width = math.ceil(width + PAD * 2)
        height = math.ceil(height - SPACING + PAD)
        local mode = barMode or "off"
        if mode == "inside" then height = height + TIP.INSIDE_PAD end
        tip:SetSize(width, height)
        if mode ~= "off" then TIP.PlaceHealthBar(tip.bar, tip, mode) end
        tip.bar:SetShown(mode ~= "off")
        tip:Show()
        -- a Below bar hangs under the tooltip: 4 px gap, 8 px bar, 2 px border
        return width, height + (mode == "below" and 14 or 0)
    end

    local function ClassColorOf(classFile)
        local c = C_ClassColor and C_ClassColor.GetClassColor(classFile)
        return c and { c.r, c.g, c.b } or { 1, 1, 1 }
    end

    local function RaceName(raceID, fallback)
        local info = C_CreatureInfo and C_CreatureInfo.GetRaceInfo and C_CreatureInfo.GetRaceInfo(raceID)
        return info and info.raceName or fallback
    end

    -- a friendly player, as the unit post-call leaves the tooltip
    local function UnitLines(db)
        local class = ClassColorOf(SAMPLE_CLASS)
        local className = (_G.LOCALIZED_CLASS_NAMES_MALE and _G.LOCALIZED_CLASS_NAMES_MALE[SAMPLE_CLASS]) or "Mage"
        local horde = Readable(UnitFactionGroup("player")) == "Horde"
        local name = "Elaria"
        if db.nameColor == "class" then name = ColorToHex(class[1], class[2], class[3]) .. name .. "|r" end
        local lines = { { name, title = true } }
        if db.showGuild ~= false then
            lines[#lines + 1] = { TIP.GuildText("Dawnwatch", db.showGuildRank and (_G.GUILD_RANK1_DESC or "Officer") or nil) }
        end
        -- "Level N" in the difficulty colour, the rest white with the class name (ColorLevelLine)
        local level = 60
        local head = (_G.LEVEL or "Level") .. " " .. level
        local difficulty = LevelColor(level)
        local text = difficulty and (ColorToHex(difficulty.r, difficulty.g, difficulty.b) .. head .. "|r") or head
        local race = horde and RaceName(5, "Undead") or RaceName(1, "Human")
        lines[#lines + 1] = { text .. "|cffffffff " .. race .. " " .. className .. "|r" }
        if db.showFaction ~= false then
            local f = FACTION_LINE_COLORS[horde and 1 or 2]
            lines[#lines + 1] = { f.hex .. (_G[f.word] or (horde and "Horde" or "Alliance")) .. "|r" }
        end
        if db.showTarget then
            lines[#lines + 1] = { (_G.TARGET or "Target") .. ": |cffff4040" .. (_G.YOU or "You") .. "|r" }
        end
        return lines, class
    end

    local function Format(pattern, fallback, ...)
        if type(pattern) ~= "string" then return fallback end
        local ok, text = pcall(string.format, pattern, ...)
        return ok and text or fallback
    end

    -- an epic item (equipped: the rare one it is compared with)
    local function ItemLines(db, equipped)
        local id = equipped and 16808 or 16914
        local r, g, b = C_Item.GetItemQualityColor(equipped and 3 or 4)
        r, g, b = r or 1, g or 1, b or 1
        local name = Readable((C_Item.GetItemInfo(id)))
        if type(name) ~= "string" then name = equipped and L["Felheart Horns"] or L["Netherwind Crown"] end
        local lines = {}
        if equipped then lines[1] = { _G.CURRENTLY_EQUIPPED or "Currently Equipped", 0.5, 0.5, 0.5 } end
        lines[#lines + 1] = { name, r, g, b, title = not equipped }
        local cloth = C_Item.GetItemSubClassInfo and C_Item.GetItemSubClassInfo(4, 1)
        local armor = equipped and 81 or 87
        lines[#lines + 1] = { _G.ITEM_BIND_ON_PICKUP or "Binds when picked up" }
        lines[#lines + 1] = { _G.INVTYPE_HEAD or "Head", right = type(cloth) == "string" and cloth or "Cloth" }
        lines[#lines + 1] = { Format(_G.ARMOR_TEMPLATE, armor .. " Armor", armor) }
        lines[#lines + 1] = { "+" .. (equipped and 20 or 16) .. " " .. (_G.SPELL_STAT3_NAME or "Stamina") }
        lines[#lines + 1] = { "+" .. (equipped and 10 or 16) .. " " .. (_G.SPELL_STAT4_NAME or "Intellect") }
        lines[#lines + 1] = { Format(_G.DURABILITY_TEMPLATE, "Durability 70 / 70", 70, 70) }
        lines[#lines + 1] = { Format(_G.ITEM_MIN_LEVEL, "Requires Level 60", 60) }
        -- Simplified Item Stats (ItemStats.lua) writes the short form
        local power = equipped and 15 or 26
        if db.shortItemStats then
            lines[#lines + 1] = { "+" .. power .. " " .. (_G.ITEM_MOD_SPELL_POWER_SHORT or "Spell Power"), 0, 1, 0 }
        else
            lines[#lines + 1] = { Format(_G.TOOLTIP_ITEM_STAT_SPELL_POWER_INCREASE,
                "Equip: Increases damage and healing done by magical spells and effects by up to " .. power .. ".", power),
                0, 1, 0, wrap = true }
        end
        if db.showItemID then
            lines[#lines + 1] = { " ", right = L["Item ID"] .. " " .. id, rr = 0.5, rg = 0.5, rb = 0.5 }
        end
        -- Show Item Level (AddItemLevelLine)
        if db.itemLevel then
            local c = NORMAL_FONT_COLOR
            local level = equipped and 66 or 76
            lines[#lines + 1] = { Format(_G.ITEM_LEVEL, "Item Level " .. level, level), c.r, c.g, c.b }
        end
        local border
        if db.borderByQuality then border = { Mute(r, g, b) } end
        return lines, border
    end

    -- Healing & Damage's own sample: Cauterizing Band, whose line gives healing and damage apart
    local function HealingLines(db)
        local r, g, b = C_Item.GetItemQualityColor(4)
        r, g, b = r or 1, g or 1, b or 1
        local name = Readable((C_Item.GetItemInfo(19140)))
        if type(name) ~= "string" then name = L["Cauterizing Band"] end
        local lines = {}
        lines[#lines + 1] = { name, r, g, b, title = true }
        lines[#lines + 1] = { _G.ITEM_BIND_ON_PICKUP or "Binds when picked up" }
        lines[#lines + 1] = { _G.INVTYPE_FINGER or "Finger" }
        lines[#lines + 1] = { "+9 " .. (_G.SPELL_STAT3_NAME or "Stamina") }
        lines[#lines + 1] = { "+12 " .. (_G.SPELL_STAT4_NAME or "Intellect") }
        lines[#lines + 1] = { Format(_G.ITEM_MIN_LEVEL, "Requires Level 60", 60) }
        -- the long line, or its two short lines (healing first), as ItemStats.lua writes them
        local mode = db.shortItemStats and db.healingDamage
        if mode == "damage" or mode == "power" then
            lines[#lines + 1] = { "+" .. (mode == "power" and 30 or 46) .. " " .. (_G.ITEM_MOD_SPELL_HEALING_DONE_SHORT or "Spell Healing"), 0, 1, 0 }
            lines[#lines + 1] = { "+16 " .. (mode == "power" and (_G.ITEM_MOD_SPELL_POWER_SHORT or "Spell Power")
                or (_G.ITEM_MOD_SPELL_DAMAGE_DONE_SHORT or "Spell Damage")), 0, 1, 0 }
        else
            lines[#lines + 1] = { Format(_G.TOOLTIP_ITEM_STAT_SPELL_HEALING_INCREASE_DAMAGE_INCREASE,
                "Equip: Increases healing done by up to 46 and damage done by up to 16 for all magical spells and effects.", 46, 16),
                0, 1, 0, wrap = true }
        end
        local border
        if db.borderByQuality then border = { Mute(r, g, b) } end
        return lines, border
    end

    local function DrawTip(tip, kind, equipped)
        local db = GetDb() or {}
        local w, h
        if kind == "unit" then
            local lines, class = UnitLines(db)
            w, h = Fill(tip, lines, TIP.HealthBarMode(db))
            ApplyColors(tip, GetUnitBorderColor(nil, class, REACTION_COLORS[5]))
            local c = TIP.borderColorOf[tip]
            if c and tip.bar.fuiBorder then tip.bar.fuiBorder:SetBackdropBorderColor(c[1], c[2], c[3], 1) end
        else
            local lines, border = (kind == "healing" and HealingLines or ItemLines)(db, equipped)
            w, h = Fill(tip, lines, "off")
            ApplyColors(tip, border)
        end
        return w, h
    end

    -- kind: "unit" (default), "item", "healing" (Healing & Damage's item) or "compare" (the item beside
    -- the one it is compared with)
    function TIP.CreateSample(parent, kind)
        kind = kind or "unit"
        if kind == "compare" then
            local holder = CreateFrame("Frame", nil, parent)
            holder.fuiSample, holder.fuiKind = true, kind
            holder:EnableMouse(false)
            holder:SetFrameLevel(parent:GetFrameLevel() + 1)
            holder.item, holder.equipped = NewTip(holder), NewTip(holder)
            return holder
        end
        local tip = NewTip(parent)
        tip.fuiKind = kind
        return tip
    end

    function TIP.DrawSample(f, kind)
        kind = kind or f.fuiKind or "unit"
        if kind ~= "compare" then return DrawTip(f, kind) end
        local w1, h1 = DrawTip(f.item, "item")
        local w2, h2 = DrawTip(f.equipped, "item", true)
        f.item:ClearAllPoints()
        f.item:SetPoint("TOPLEFT", f, "TOPLEFT", 0, 0)
        f.equipped:ClearAllPoints()
        f.equipped:SetPoint("TOPLEFT", f.item, "TOPRIGHT", 4, 0)
        local w, h = w1 + 4 + w2, math.max(h1, h2)
        f:SetSize(w, h)
        f:Show()
        return w, h
    end
end
