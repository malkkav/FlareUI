local _, ns = ...
local L = ns.L

--------------------------------------------------
-- SCROLLING COMBAT TEXT (Quality of Life > Gameplay > Combat, off)
-- Blizzard's combat text about you, in three boxes placed in Edit Mode in place of its one column:
-- Damage Taken, Healing Received and Other Messages (power gains, procs, buffs, reputation, honor...).
-- The words, the colours and the bigger crits are Blizzard's (Blizzard_CombatText), and so is the choice
-- of messages: CombatTextTypeInfo and the switches in the game's Options.
-- The amounts and names are secret: they only go whole into a font string, never compared or joined.
-- type(x) == "nil" says whether one came; a power gain's type can't be read either, so it shows as your
-- main power (energy: the number alone, it may be a combo point).
-- The font is in Quality of Life > Fonts (tweaks.scrollingTextFont); each box has its own size.
--------------------------------------------------
local ST = {}
ns.ScrollingText = ST
ns.modules["ScrollingText"] = ST

local ipairs, pcall, type, tonumber = ipairs, pcall, type, tonumber
local math_floor, math_min = math.floor, math.min
local tremove = table.remove
local CreateFrame = CreateFrame
local LEM = LibStub("FlareEditMode")

-- The defaults of each box's Edit Mode rows, then the rest. Blizzard's numbers (CombatTextConstants): a
-- line lives 1.9 s, the last 0.6 s fading, and a crit is 1.2 times a hit. Its crits pop to 2.4 times first;
-- here to 1.6, as the next line sits right against it. The size (Blizzard's is 25) and the spots are FlareUI's own
local LIFE, FADE = 1.9, 0.6
local GAP, MAX_LINES = 0, 9
local SIZE, MIN_SIZE, MAX_SIZE = 20, 10, 60
local CRIT, CRIT_POP, POP_UP, POP_DOWN = 1.2, 1.6, 0.05, 0.2
local WIDTH, HEIGHT = 200, 225
local BURST_FADE = 0.15           -- a line past Max Lines goes this fast
local SLIDE = 0.04                -- how fast the older lines make room (an easing time: there in about 0.15 s)
local LEVEL = 250                 -- above the unit frames and resource bars (ResourceBars.lua, as Blizzard's text)
local LOW = 0.2                   -- Low Health and Low Mana: Blizzard's 20%
local SWITCH = "enableFloatingCombatText"
local LOW_SWITCH, HEALER_SWITCH = "floatingCombatTextLowManaHealth_v2", "floatingCombatTextFriendlyHealers_v2"

local BOXES = {
    { key = "damage", name = L["FlareUI Damage Taken"], default = { point = "CENTER", x = -230, y = -60 } },
    { key = "healing", name = L["FlareUI Healing Received"], default = { point = "CENTER", x = 230, y = -60 } },
    { key = "other", name = L["FlareUI Other Messages"], default = { point = "CENTER", x = 0, y = 172 } },
}
ST.BOXES = BOXES

-- message type -> its box; one not listed is Other Messages
local BOX_OF = {
    HEAL = "healing", HEAL_CRIT = "healing", HEAL_ABSORB = "healing", HEAL_CRIT_ABSORB = "healing",
    PERIODIC_HEAL = "healing", PERIODIC_HEAL_CRIT = "healing", PERIODIC_HEAL_ABSORB = "healing", ABSORB_ADDED = "healing",
    DAMAGE = "damage", DAMAGE_CRIT = "damage", SPELL_DAMAGE = "damage", SPELL_DAMAGE_CRIT = "damage",
    DAMAGE_SHIELD = "damage", SPLIT_DAMAGE = "damage",
}
for _, word in ipairs({ "MISS", "DODGE", "PARRY", "EVADE", "IMMUNE", "DEFLECT", "REFLECT", "MISFIRE", "RESIST", "BLOCK", "ABSORB" }) do
    BOX_OF[word], BOX_OF["SPELL_" .. word] = "damage", "damage"
end
local CRITS = { DAMAGE_CRIT = true, SPELL_DAMAGE_CRIT = true, HEAL_CRIT = true, PERIODIC_HEAL_CRIT = true,
                HEAL_CRIT_ABSORB = true, SPELL_ACTIVE = true }
local TRAILERS = { BLOCK = "BLOCK_TRAILER", ABSORB = "ABSORB_TRAILER", RESIST = "RESIST_TRAILER" }

local holders = {}
local unit = "player"

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.tweaks
end

local NONE = {}   -- (a box on its defaults: no new table each frame; never written to)
local function BoxDb(key)
    local db = GetDb()
    local boxes = db and db.scrollingTextBoxes
    return boxes and boxes[key] or NONE
end
local function SetBox(key, field, value)
    local db = GetDb()
    if not db then return end
    db.scrollingTextBoxes = db.scrollingTextBoxes or {}
    db.scrollingTextBoxes[key] = db.scrollingTextBoxes[key] or {}
    db.scrollingTextBoxes[key][field] = value
end
local function BoxSize(key) return tonumber(BoxDb(key).size) or SIZE end
local function GoesDown(key) return BoxDb(key).direction == "down" end

--------------------------------------------------
-- 1. LINES
--------------------------------------------------
-- A string that had a font of its own keeps it over any font object, so the two looks (Blizzard's
-- font, a picked one) each reuse their own strings
local function OwnFont()
    local db = GetDb()
    local font = db and db.scrollingTextFont
    return font and (font.face or "") ~= "" and font or nil
end

local function Style(fs, size)
    local height = size * (ns.TEXT_SCALE or 1)
    local font = OwnFont()
    if font then
        local flags = font.flags or "OUTLINE"
        if flags == "NONE" then flags = "" end
        ns.SetFont(fs, ns.GetFontPath(font.face), size, flags)
        ns.ApplyShadow(fs, font)
    else
        fs:SetFontObject(_G.CombatTextFont or _G.GameFontNormal)
    end
    fs:SetTextHeight(height)
    return height
end

local function Release(holder, i)
    local line = tremove(holder.lines, i)
    line:Hide()
    local pool = holder.pools[line.own]
    pool[#pool + 1] = line
end

local function Clear(holder)
    for i = #holder.lines, 1, -1 do Release(holder, i) end
    holder:SetScript("OnUpdate", nil)
end

local SIDE = { left = "LEFT", center = "", right = "RIGHT" }

-- A crit pops as it lands, then settles
local function CritHeight(line)
    if line.age < POP_UP then
        return line.height * (1 + (CRIT_POP / CRIT - 1) * line.age / POP_UP)
    elseif line.age < POP_DOWN then
        return line.height * (1 + (CRIT_POP / CRIT - 1) * (POP_DOWN - line.age) / (POP_DOWN - POP_UP))
    end
    line.crit = false
    return line.height
end

local function OnUpdate(holder, elapsed)
    local lines = holder.lines
    local db = BoxDb(holder.key)
    local gap, most = db.gap or GAP, db.maxLines or MAX_LINES
    local life = db.lineTime or LIFE
    local fade = math_min(db.fadeTime or FADE, life)
    -- the newest line at the start, each older one against the line after it: a list that waits, or
    -- (Drifting Lines) lines that also keep moving, across the box in their Line Time
    local drift = db.drift and HEIGHT * elapsed / life or nil
    local place, ease = 0, math_min(1, elapsed / SLIDE)
    for i = #lines, 1, -1 do
        local line = lines[i]
        line.age = line.age + elapsed
        if drift then line.y = line.y + drift end
        if not drift or line.y < place then
            -- (close enough: settled, so it stops being placed again)
            local d = place - line.y
            line.y = (d < 0.01 and d > -0.01) and place or line.y + d * ease
        end
        place = (drift and line.y or place) + line.height + gap
        -- Max Lines: a burst's oldest go first
        if #lines - i >= most then line.over = (line.over or 0) + elapsed end
    end
    local down = GoesDown(holder.key)
    local point = (down and "TOP" or "BOTTOM") .. (SIDE[db.align] or "")
    for i = #lines, 1, -1 do
        local line = lines[i]
        local left = line.age >= life and 0 or fade > 0 and math_min((life - line.age) / fade, 1) or 1
        if line.over then
            -- (pushed out before it was ever seen: gone at once)
            left = line.age > line.over and math_min(left, 1 - line.over / BURST_FADE) or 0
        end
        if left <= 0 then
            Release(holder, i)
        else
            -- placed and faded only when that changed: most lines sit still at full alpha
            local y = down and -line.y or line.y
            if line.point ~= point then line:ClearAllPoints(); line.point, line.placedY = point, nil end
            if line.placedY ~= y then line:SetPoint(point, holder, point, 0, y); line.placedY = y end
            if line.alpha ~= left then line:SetAlpha(left); line.alpha = left end
            if line.crit then line:SetTextHeight(math_floor(CritHeight(line) + 0.5)) end
        end
    end
    if #lines == 0 then holder:SetScript("OnUpdate", nil) end
end

-- One line in a box: a format and what goes in it (secrets allowed, whole)
function ST.Add(key, r, g, b, crit, format, ...)
    local holder = holders[key]
    if not (holder and format) then return end
    local own = OwnFont() and true or false
    -- a font object from the start: SetText errors on a font string with no font yet
    local line = tremove(holder.pools[own])
        or holder:CreateFontString(nil, "OVERLAY", not own and _G.CombatTextFont and "CombatTextFont" or "GameFontNormal")
    line.own = own
    -- the text before the font (a blank string can't show whether a font took)
    if not pcall(line.SetFormattedText, line, format, ...) then
        line:Hide()
        holder.pools[own][#holder.pools[own] + 1] = line
        return
    end
    line.height = Style(line, BoxSize(key) * (crit and CRIT or 1))
    line:SetTextColor(r or 1, g or 1, b or 1)
    line.age, line.y, line.crit, line.over = 0, 0, crit or false, nil
    line.placedY, line.alpha = nil, 1
    line:SetAlpha(1)
    line:Show()
    holder.lines[#holder.lines + 1] = line
    -- placed now: shown before the next frame's update
    OnUpdate(holder, 0)
    holder:SetScript("OnUpdate", OnUpdate)
    return line
end

--------------------------------------------------
-- 2. MESSAGES (Blizzard_CombatText's OnEvent, with secrets left alone)
--------------------------------------------------
local function Came(value) return type(value) ~= "nil" end

local function SwitchOn(cvar)
    return C_CVar.GetCVarBool(cvar) and true or false
end

-- a trailer's number as the plain next one ("%1$d" -> "%d"), so it can follow another
local function Trailer(name)
    return " " .. (_G[name] or "(%d)"):gsub("%%%d+%$", "%%")
end

-- "-123" or "+25 Rage", and nothing at all for a 0 (a hit a shield took whole, energy already full). A secret 0
-- is emptied by the client.
local function Amount(value, before, after)
    if canaccessvalue(value) then
        return value ~= 0 and before .. BreakUpLargeNumbers(value) .. after or ""
    end
    local SU = C_StringUtil
    if SU and SU.TruncateWhenZero and SU.WrapString then
        local ok, text = pcall(function() return SU.WrapString(SU.TruncateWhenZero(value), before, after) end)
        if ok and Came(text) then return text end
    end
    return BreakUpLargeNumbers(value)
end
local function Loss(value) return Amount(value, "-", "") end

-- the healer's name, with Blizzard's own option for it on; never your own
local function Healer(name)
    if not (SwitchOn(HEALER_SWITCH) and Came(name)) then return nil end
    local mine = UnitName(unit)
    if canaccessvalue(name) and canaccessvalue(mine) and name == mine then return nil end
    return name
end

local function Word(messageType)
    return _G["COMBAT_TEXT_" .. messageType] or _G[messageType]
end

local function Power(token)
    if not (Came(token) and canaccessvalue(token) and type(token) == "string") then
        token = select(2, UnitPowerType(unit))
        if not (canaccessvalue(token) and type(token) == "string") then return nil end
        -- (with energy the gain may be a combo point: no name, rather than a wrong one)
        if token == "ENERGY" then return nil end
    end
    return token
end

-- A message's format and values; nil: nothing to show
local function Compose(messageType, data, arg3, arg4)
    local school = messageType:gsub("^SPELL_", "")
    if messageType == "DAMAGE_CRIT" or messageType == "SPELL_DAMAGE_CRIT" or messageType == "DAMAGE"
        or messageType == "SPELL_DAMAGE" or messageType == "DAMAGE_SHIELD" then
        if not Came(data) or (canaccessvalue(data) and data == 0) then return nil end
        return "-%s", BreakUpLargeNumbers(data)
    elseif TRAILERS[school] then
        if not (Came(arg3) and Came(data)) or (canaccessvalue(data) and data == 0) then return "%s", Word(school) end
        return "%s" .. Trailer(TRAILERS[school]), Loss(data), arg3
    elseif messageType:find("HEAL", 1, true) and BOX_OF[messageType] then
        if not Came(arg3) then return nil end
        local format = "+%s"
        local healer = not messageType:find("^PERIODIC") and Healer(data)
        if healer then format = format .. " [%s]" end
        if messageType:find("ABSORB", 1, true) and Came(arg4) then
            format = format .. Trailer("ABSORB_TRAILER")
            if healer then return format, BreakUpLargeNumbers(arg3), healer, arg4 end
            return format, BreakUpLargeNumbers(arg3), arg4
        end
        return format, BreakUpLargeNumbers(arg3), healer or nil
    elseif messageType == "ABSORB_ADDED" then
        if not Came(arg3) then return nil end
        local healer = Healer(data)
        return healer and "+%s (%s) [%s]" or "+%s (%s)", BreakUpLargeNumbers(arg3), _G.COMBAT_TEXT_ABSORB, healer or nil
    elseif messageType == "ENERGIZE" or messageType == "PERIODIC_ENERGIZE" then
        if not Came(data) or (canaccessvalue(data) and (tonumber(data) or 0) <= 0) then return nil end
        local token = Power(arg3)
        if canaccessvalue(data) then data = tonumber(data) end
        return "%s", Amount(data, "+", token and _G[token] and " " .. _G[token] or "")
    elseif messageType == "SPELL_CAST" or messageType == "SPELL_ACTIVE" or messageType == "SPELL_AURA_START"
        or messageType == "SPELL_AURA_START_HARMFUL" then
        if not Came(data) then return nil end
        return "<%s>", data
    elseif messageType == "SPELL_AURA_END" or messageType == "SPELL_AURA_END_HARMFUL" then
        if not Came(data) then return nil end
        return _G.AURA_END, data
    elseif messageType == "FACTION" then
        if not (Came(data) and Came(arg3)) then return nil end
        local gain = canaccessvalue(arg3) and (tonumber(arg3) or 0) > 0
        return gain and "(%s +%s)" or "(%s %s)", data, arg3
    elseif messageType == "HONOR_GAINED" then
        if not Came(data) then return nil end
        if canaccessvalue(data) then
            data = tonumber(data)
            if not data or math.abs(data) < 1 then return nil end
            data = math_floor(data)
            if data > 0 then data = "+" .. data end
        end
        return _G.COMBAT_TEXT_HONOR_GAINED, data
    end
    -- (a spell's miss, dodge or parry: the same word)
    local word = Word(BOX_OF[messageType] == "damage" and school or messageType)
    if type(word) ~= "string" then return nil end
    return "%s", word
end

function ST.Show(messageType, data, arg3, arg4)
    local info = _G.CombatTextTypeInfo and _G.CombatTextTypeInfo[messageType]
    if not info then return end
    local crit = CRITS[messageType] or false
    local format, a, b, c
    -- shown when its switch in the game's Options is on, or when it has none and always shows
    local on = info.show and true or false
    if info.cvar then on = SwitchOn(info.cvar) end
    if on then
        format, a, b, c = Compose(messageType, data, arg3, arg4)
    elseif info.cvar == "floatingCombatTextDamageReduction_v2" and Came(arg3) and Came(data) then
        -- a partly blocked, absorbed or resisted hit, with those off: the damage alone
        if canaccessvalue(data) and data == 0 then return end
        format, a = "%s", Loss(data)
    end
    if not format then return end
    local r, g, bl = info.r, info.g, info.b
    if messageType == "ENERGIZE" or messageType == "PERIODIC_ENERGIZE" then
        local token = Power(arg3)
        local color = token and _G.PowerBarColor and _G.PowerBarColor[token]
        if color and color.r then
            r, g, bl = color.r, color.g, color.b
        elseif not token then
            r, g, bl = 1, 1, 1   -- (no name: white, as Blizzard's blue for gains reads as mana)
        end
    end
    return ST.Add(BOX_OF[messageType] or "other", r, g, bl, crit, format, a, b, c)
end

--------------------------------------------------
-- 3. LOW HEALTH AND LOW MANA
-- Your health is secret, so no line can be sent as it drops under 20%: the two warnings are always
-- there, just before the box's first line, and a curve makes them visible under 20%.
--------------------------------------------------
local low

local function LowCurve()
    local curve = C_CurveUtil.CreateCurve()
    curve:SetType(Enum.LuaCurveType.Step)
    curve:AddPoint(0, 1)
    curve:AddPoint(LOW, 0)
    return curve
end

-- health and power events only while the game's Low Health/Mana switch (and its combat text) is on:
-- a rogue's or warrior's power changes many times a second. CVAR_UPDATE brings both switches here.
function ST.ListenLow(on)
    if on == ST.lowEvents or not ST.events then return end
    ST.lowEvents = on
    for _, event in ipairs({ "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER" }) do
        if on then ST.events:RegisterUnitEvent(event, "player", "vehicle") else ST.events:UnregisterEvent(event) end
    end
end

function ST.UpdateLow()
    local holder = holders.other
    if not holder then return end
    ST.ListenLow(SwitchOn(SWITCH) and SwitchOn(LOW_SWITCH))
    local on = ST.Live() and SwitchOn(LOW_SWITCH) and not UnitIsDeadOrGhost("player")
    if not low then
        if not on then return end
        low = { curve = LowCurve(), own = OwnFont() and true or false }
        for i, word in ipairs({ "HEALTH_LOW", "MANA_LOW" }) do
            local fs = holder:CreateFontString(nil, "OVERLAY", "GameFontNormal")
            fs:SetText(Word(word) or "")
            low[i] = fs
        end
        ST.StyleLow()
    end
    low[1]:SetShown(on)
    low[2]:SetShown(on)
    if not on then return end
    low[1]:SetAlpha(UnitHealthPercent(unit, false, low.curve))
    local token = select(2, UnitPowerType(unit))
    if canaccessvalue(token) and token == "MANA" then
        low[2]:SetAlpha(UnitPowerPercent(unit, Enum.PowerType.Mana, false, low.curve))
    else
        low[2]:SetAlpha(0)
    end
end

function ST.StyleLow()
    if not low then return end
    local down = GoesDown("other")
    local side = SIDE[BoxDb("other").align] or ""
    local from, to = (down and "BOTTOM" or "TOP") .. side, (down and "TOP" or "BOTTOM") .. side
    local info = _G.CombatTextTypeInfo and _G.CombatTextTypeInfo.HEALTH_LOW
    for i = 1, 2 do
        local fs = low[i]
        local height = Style(fs, BoxSize("other"))
        fs:SetTextColor(info and info.r or 1, info and info.g or 0.1, info and info.b or 0.1)
        fs:ClearAllPoints()
        local y = (i - 1) * height
        fs:SetPoint(from, holders.other, to, 0, down and y or -y)
    end
end

--------------------------------------------------
-- 4. BLIZZARD'S TEXT AND ITS SWITCH
--------------------------------------------------
-- The messages only come while the game's own combat text is on: turned on with ours, and back to what it
-- was once ours is off (Tweaks.ForcedCVars keeps the old value). Called at every login, on or off, and
-- never in a fight: Blizzard's code answers the switch at once.
function ST.ApplySwitch()
    local Tweaks = ns.Tweaks
    if not (Tweaks and Tweaks.ForcedCVars and GetDb()) then return end
    local forced = Tweaks.ForcedCVars("combatText")
    local on = ST:ShouldLoad()
    if not on and forced.combatText == nil then return end
    if InCombatLockdown() then
        ST.waiting = ST.waiting or CreateFrame("Frame")
        ST.waiting:RegisterEvent("PLAYER_REGEN_ENABLED")
        ST.waiting:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            ST.ApplySwitch()
        end)
        return
    end
    if on then
        if SwitchOn(SWITCH) then return end
        if forced.combatText == nil then forced.combatText = GetCVar(SWITCH) or "0" end
        pcall(SetCVar, SWITCH, "1")
    else
        pcall(SetCVar, SWITCH, forced.combatText)
        forced.combatText = nil
    end
end
-- (at login whether or not this module loads: switched off, the old value goes back)
ns.AfterSettingsLoaded(function() ST.ApplySwitch() end)

-- Blizzard's column hidden: its code stops at the first line then, so no message shows twice
local function HideBlizzard()
    if _G.CombatText then _G.CombatText:Hide() end
end

--------------------------------------------------
-- 5. POSITION (per Edit Mode layout) AND SAMPLES
--------------------------------------------------
local function GetLayoutStore(key, layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.scrollingTextLayouts = db.scrollingTextLayouts or {}
    db.scrollingTextLayouts[key] = db.scrollingTextLayouts[key] or {}
    return ns.LayoutHome(db.scrollingTextLayouts[key], layoutName)
end

local function ApplyPositions(layoutName)
    for _, box in ipairs(BOXES) do
        local holder, store = holders[box.key], GetLayoutStore(box.key, layoutName)
        local pos = (store and store.point) and store or box.default
        holder:ClearAllPoints()
        holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
    end
end

-- Edit Mode: sample messages run through the boxes, so every row shows at once
local RED, PURPLE, GREEN, GOLD = { 1, 0.1, 0.1 }, { 0.79, 0.3, 0.85 }, { 0.1, 1, 0.1 }, { 1, 0.82, 0 }
local SAMPLES = {
    damage = { { RED, "-%s", 412 }, { RED, "%s", "COMBAT_TEXT_DODGE" }, { PURPLE, "-%s", 268 }, { RED, "-%s", 1236, crit = true } },
    healing = { { GREEN, "+%s", 356 }, { GREEN, "+%s", 85 }, { GREEN, "+%s", 1074, crit = true }, { GREEN, "+%s", 85 } },
    other = { { RED, "%s", "ENTERING_COMBAT" }, { { 0.3, 0.5, 1 }, "+25 %s", "MANA" }, { GOLD, "<%s>", 12536, spell = true, crit = true },
              { RED, "%s", "LEAVING_COMBAT" } },
}
local SAMPLE_EVERY = 0.7
local ticker, sample

local function NextSample()
    if not ns.EditPreviewing() then return end
    sample = sample % 4 + 1
    for _, box in ipairs(BOXES) do
        local s = SAMPLES[box.key][sample]
        local value = s[3]
        if s.spell then
            value = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(value) or "..."
        elseif type(value) == "number" then
            value = BreakUpLargeNumbers(value)
        else
            value = Word(value) or ""
        end
        ST.Add(box.key, s[1][1], s[1][2], s[1][3], s.crit, s[2], value)
    end
end

local function StopSamples()
    if ticker then ticker:Cancel() end
    ticker = nil
    for _, box in ipairs(BOXES) do Clear(holders[box.key]) end
    ST.UpdateLow()
end

local function StartSamples()
    StopSamples()
    sample = 0
    NextSample()
    ticker = C_Timer.NewTicker(SAMPLE_EVERY, NextSample)
end

local function BoxSettings(key)
    local function get(field, default) return function() return BoxDb(key)[field] or default end end
    -- (the default isn't saved)
    local function set(field, default)
        return function(_, value)
            SetBox(key, field, value ~= default and value or nil)
            Clear(holders[key])
            if key == "other" then ST.StyleLow() end
        end
    end
    local function radio(text, value) return { text = text, value = value, isRadio = true } end
    local function slider(name, field, default, low, high, step, desc)
        local save = set(field, default)
        return { name = name, kind = LEM.SettingType.Slider, default = default, minValue = low, maxValue = high, valueStep = step,
                 desc = desc, get = get(field, default),
                 formatter = function(value) return value end,
                 -- (whole numbers, or tenths of a second)
                 set = function(layoutName, value)
                     local parts = step < 1 and 10 or 1
                     save(layoutName, math_floor(value * parts + 0.5) / parts)
                 end }
    end
    local Section, settings = ns.EditSections()
    Section("Text", {
        { name = L["Alignment"], kind = LEM.SettingType.Dropdown, default = "center",
          values = { radio(L["Left"], "left"), radio(L["Centre"], "center"), radio(L["Right"], "right") },
          desc = L["Which side of the box the lines sit on."],
          get = get("align", "center"), set = set("align", "center") },
        slider(L["Font Size"], "size", SIZE, MIN_SIZE, MAX_SIZE, 1, L["Crits are a bit bigger. The font is in Quality of Life > Fonts."]),
        slider(L["Line Gap"], "gap", GAP, 0, 30, 1, L["The space between two lines."]),
        slider(L["Max Lines"], "maxLines", MAX_LINES, 1, 20, 1, L["The most lines shown at once. When many come together, the oldest go first."]),
    })
    Section("Behaviour", {
        { name = L["Direction"], kind = LEM.SettingType.Dropdown, default = "up",
          values = { radio(L["Up"], "up"), radio(L["Down"], "down") },
          desc = L["Which way the text moves."],
          get = get("direction", "up"), set = set("direction", "up") },
        slider(L["Line Time"], "lineTime", LIFE, 0.5, 10, 0.1, L["How many seconds a line stays, with its fade."]),
        slider(L["Fade Time"], "fadeTime", FADE, 0, 5, 0.1, L["How many seconds a line takes to fade out. 0 hides it at once."]),
        { name = L["Drifting Lines"], kind = LEM.SettingType.Checkbox, default = false,
          desc = L["Lines keep moving until they're gone. Off, they wait in a list."],
          get = get("drift", false), set = set("drift", false) },
    })
    return settings
end

--------------------------------------------------
-- 6. SETUP
--------------------------------------------------
-- Fonts changed: lines come and go in two seconds, so the next ones have it
function ST:ApplyFont()
    if not holders.other then return end
    for _, box in ipairs(BOXES) do Clear(holders[box.key]) end
    -- to or from Blizzard's font: new warnings (a string keeps a font of its own over a font object)
    if low and low.own ~= (OwnFont() and true or false) then
        low[1]:Hide()
        low[2]:Hide()
        low = nil
        ST.UpdateLow()
    end
    ST.StyleLow()
end

-- "vehicle" while you are in one that has its own bar, as Blizzard's
local function SetUnit(vehicle)
    unit = vehicle and "vehicle" or "player"
    if C_CombatText and C_CombatText.SetActiveUnit then pcall(C_CombatText.SetActiveUnit, unit) end
    ST.UpdateLow()
end

local function OnEvent(_, event, arg1, arg2)
    if event == "COMBAT_TEXT_UPDATE" then
        if ns.EditPreviewing() or not canaccessvalue(arg1) or type(arg1) ~= "string" then return end
        ST.Show(arg1, C_CombatText.GetCurrentEventInfo())
    elseif event == "PLAYER_REGEN_DISABLED" then
        if ST.Live() then ST.Show("ENTERING_COMBAT") end
    elseif event == "PLAYER_REGEN_ENABLED" then
        if ST.Live() then ST.Show("LEAVING_COMBAT") end
    elseif event == "UNIT_ENTERED_VEHICLE" then
        SetUnit(arg2)
    elseif event == "UNIT_EXITING_VEHICLE" then
        SetUnit(false)
    elseif event ~= "CVAR_UPDATE" or arg1 == LOW_SWITCH or arg1 == SWITCH then
        ST.UpdateLow()
    end
end

-- the game's own combat text on (Options): off there, ours is silent too
function ST.Live() return SwitchOn(SWITCH) and not ns.EditPreviewing() end

function ST:ShouldLoad()
    local db = GetDb()
    return db and db.enabled and db.scrollingText or false
end

function ST:Init()
    if holders.other then return end
    for _, box in ipairs(BOXES) do
        local holder = CreateFrame("Frame", "FlareUI_ScrollingText_" .. box.key, UIParent)
        holder:SetSize(WIDTH, HEIGHT)
        holder:SetFrameStrata("MEDIUM")
        holder:SetFrameLevel(LEVEL)
        holder:SetClampedToScreen(true)
        holder.key, holder.lines, holder.pools = box.key, {}, { [true] = {}, [false] = {} }
        holders[box.key] = holder
    end
    ApplyPositions()
    for _, box in ipairs(BOXES) do
        local key = box.key
        LEM:AddFrame(holders[key], function(_, layoutName, point, x, y)
            local store = GetLayoutStore(key, layoutName)
            if not store then return end
            store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
        end, box.default, box.name)
        LEM:AddFrameSettings(holders[key], BoxSettings(key))
    end
    LEM:RegisterCallback("layout", function(layoutName) ApplyPositions(layoutName) end)
    LEM:RegisterCallback("enter", StartSamples)
    LEM:RegisterCallback("exit", StopSamples)

    HideBlizzard()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_CombatText", HideBlizzard)

    local events = CreateFrame("Frame")
    for _, event in ipairs({ "COMBAT_TEXT_UPDATE", "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED", "CVAR_UPDATE",
                             "PLAYER_ENTERING_WORLD", "PLAYER_DEAD", "PLAYER_ALIVE", "PLAYER_UNGHOST" }) do
        events:RegisterEvent(event)
    end
    events:RegisterUnitEvent("UNIT_ENTERED_VEHICLE", "player")
    events:RegisterUnitEvent("UNIT_EXITING_VEHICLE", "player")
    -- (health and power: ST.ListenLow, from UpdateLow)
    events:SetScript("OnEvent", OnEvent)
    ST.events = events
    SetUnit(UnitHasVehicleUI and UnitHasVehicleUI("player"))
end
