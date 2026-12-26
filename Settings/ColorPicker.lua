local _, ns = ...
local L = ns.L

--------------------------------------------------
-- PICK YOUR COLOURS
-- The Custom Colour Palette's own window: every colour the unit frames (or the resource bars) draw,
-- each a row with its swatch, and the frames themselves beside them (the modules' settings-preview
-- samples), repainted on every change. A click opens Blizzard's colour picker; a right-click gives
-- the row back to the palette Custom started from. The settings' Colour Palette row is only the button
-- that opens it: the palettes themselves are picked here, in the foot; Apply keeps the changes. The
-- colours: unitframes.customColors and unitframes.resource.customColors (UnitFrames.lua UF.ApplyPalette, ResourceBars.lua RB.ApplyPalette).
--------------------------------------------------
local CP = {}
ns.ColorPicker = CP

local WIDTH, HEIGHT = 980, 640
local LIST_W, ROW_H, PAD = 330, 26, 16
local LIST_Y, LIST_INSET, LIST_GUTTER = 62, 8, 18

local function CLASS_NAME(class)
    return (LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class]) or class
end

-- the rows, in groups: { title, { key, label } ... }
local function UnitRows()
    local classes = {}
    for _, class in ipairs(ns.UnitFrames.CLASSES) do classes[#classes + 1] = { "class:" .. class, CLASS_NAME(class) } end
    return {
        { L["Health"], { { "health", L["Default Health"] }, { "grey", L["Tapped / Offline"] } } },
        { L["Class Colours"], classes },
        { L["Reaction"], { { "hostile", L["Hostile"] }, { "neutral", L["Neutral"] }, { "friendly", L["Friendly"] } } },
        { L["Power"], { { "mana", _G.MANA or L["Mana"] }, { "rage", _G.RAGE or "Rage" }, { "energy", _G.ENERGY or "Energy" },
            { "focus", (_G.FOCUS or "Focus") .. " (" .. L["Pets"] .. ")" } } },
        { L["Cast Bars"], { { "cast", L["Cast"] }, { "castChannel", L["Channel"] }, { "castNoInterrupt", L["Uninterruptible"] },
            { "interrupted", L["Interrupted"] }, { "kickReady", L["Kick Ready"] } } },
        { L["Your Cast Bar"], { { "playerCast", L["Your Cast"] }, { "playerChannel", L["Your Channel"] }, { "latency", L["Latency Zone"] } } },
        { L["Heals and Shields"], { { "heal", L["Incoming Heals"] }, { "absorb", L["Shields"] }, { "trail", L["Damage Trail"] } } },
    }
end

local function ResourceRows()
    return {
        { L["Health"], { { "health", L["Default Health"] }, { "classHealth", L["Your Class"] }, { "low", L["Low Health Colour"] } } },
        { L["Power"], { { "mana", _G.MANA or L["Mana"] }, { "rage", _G.RAGE or "Rage" }, { "energy", _G.ENERGY or "Energy" },
            { "druidMana", L["Druid Mana"] } } },
        -- the bar only: the gems of FlareUI and Forever Style are Blizzard's own art, in its colours
        { L["Combo Points"], { { "combo", L["Combo Points (Bar Only)"] } } },
        { L["Swing Timers"], (function()
            local list = { { "swingMain", L["Main-Hand Swing"] }, { "swingOff", L["Off-Hand Swing"] }, { "swingRanged", L["Ranged Swing"] },
                { "outOfRange", L["Out of Range"] }, { "waiting", L["Waiting State"] }, { "zone", L["Stand-Still Zone"] } }
            -- the main-hand bar while an on-next-swing attack waits: each attack by its own
            -- name, on every class (ResourceBars.lua RB.QUEUED_SPELLS)
            local RB = ns.ResourceBars
            for _, s in ipairs(RB and RB.QUEUED_SPELLS or {}) do
                local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(s[1])
                list[#list + 1] = { s[2], name or s[3] }
            end
            return list
        end)() },
        { L["Heals and Shields"], { { "heal", L["Incoming Heals"] }, { "absorb", L["Shields"] }, { "trail", L["Damage Trail"] } } },
        { L["Paladin Seals"], (function()
            -- each seal by its own name (a seal this client lacks is left out)
            local list = {}
            for _, s in ipairs({ { "sealRighteousness", 20293 }, { "sealCrusader", 20308 }, { "sealCommand", 20920 },
                                 { "sealJustice", 20164 }, { "sealLight", 20349 }, { "sealWisdom", 20357 },
                                 { "sealFury", 20423 }, { "sealMartyrdom", 407798 } }) do
                local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(s[2])
                if name then list[#list + 1] = { s[1], name } end
            end
            return list
        end)() },
        { L["Flight Timer"], { { "flight", L["Flight Timer"] } } },
        { L["Duration Bars"], { { "timerBreath", L["Breath"] }, { "timerFatigue", L["Fatigue"] }, { "timerFeign", L["Feign Death"] } } },
    }
end

-- where a module's custom colours live, and how they are put to use
local KINDS = {
    -- the XP bar's colours; FlareUI's are Blizzard's own, so no Blizzard palette
    xp = {
        title = function() return L["XP Bar"] end,
        store = function()
            local db = ns.db.profile.actionbars.xpbar
            db.customColors = db.customColors or {}
            return db.customColors
        end,
        color = function(key) return ns.XPBar.Color(key) end,
        palette = function() return ns.XPBar.Palette() end,
        base = function() return "flareui" end,
        setPalette = function(p) ns.db.profile.actionbars.xpbar.palette = p ~= "flareui" and p or nil end,
        palettes = { "flareui", "custom" },
        apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end,
        rows = function()
            return {
                { L["Experience"], { { "xp", L["XP"] }, { "rested", L["Rested XP"] }, { "restBonus", L["Rested Bonus"] },
                    { "quest", L["Quest XP"] } } },
                { _G.REPUTATION or L["Reputation"], { { "repHostile", _G.FACTION_STANDING_LABEL2 or "Hostile" },
                    { "repUnfriendly", _G.FACTION_STANDING_LABEL3 or "Unfriendly" }, { "repNeutral", _G.FACTION_STANDING_LABEL4 or "Neutral" },
                    { "repFriendly", L["Friendly and Up"] }, { "renown", L["Renown"] } } },
                { _G.HONOR or L["Honor"], { { "honor", _G.HONOR or L["Honor"] } } },
            }
        end,
    },
    -- Status Colouring's colours, each with its strength (alpha)
    ab = {
        title = function() return L["Action Bars"] end,
        alpha = true,
        store = function()
            local db = ns.db.profile.actionbars
            db.colors = db.colors or {}
            db.colors.custom = db.colors.custom or {}
            return db.colors.custom
        end,
        color = function(key) return ns.ActionBars.StatusColor(key) end,
        palette = function() return ns.ActionBars.StatusPalette() end,
        base = function() return ns.db.profile.actionbars.colors.customBase end,
        setPalette = function(p, base)
            -- (a colour changed with Range Check Off: Custom from FlareUI's)
            if base == "disabled" then base = "flareui" end
            ns.ActionBars.SetStatusPalette(p, base)
        end,
        -- Range Check Off: FlareUI leaves the buttons' colours alone (the old switch off)
        palettes = { "flareui", "blizzard", "disabled", "custom" },
        apply = function()
            ns.ActionBars.RepaintStatus()
            if ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
        end,
        rows = function()
            return { { L["Status Colours"], { { "range", L["Out of Range"] }, { "mana", L["Out of Mana"] },
                { "unusable", L["Unusable"] }, { "cooldown", L["On Cooldown"] } } } }
        end,
    },
    -- the Cooldown Manager's Tracked Bars (CooldownManager.lua CM.COLORS): FlareUI's or yours
    cdm = {
        title = function() return L["Cooldown Manager"] end,
        store = function()
            local db = ns.db.profile.cooldownmanager
            db.customColors = db.customColors or {}
            return db.customColors
        end,
        color = function(key) return ns.CooldownManager.Color(key) end,
        palette = function() return ns.CooldownManager.Palette() end,
        base = function() return "flareui" end,
        setPalette = function(p) ns.db.profile.cooldownmanager.palette = p ~= "flareui" and p or nil end,
        palettes = { "flareui", "custom" },
        apply = function() if ns.CooldownManager and ns.CooldownManager.Refresh then ns.CooldownManager:Refresh() end end,
        rows = function() return { { L["Tracked Bars"], { { "bar", L["Bar"] } } } } end,
    },
    -- the Nameplates module's colours (Nameplates.lua C.COLORS): FlareUI's or yours
    np = {
        title = function() return L["Nameplates"] end,
        store = function()
            local db = ns.db.profile.nameplates
            db.customColors = db.customColors or {}
            return db.customColors
        end,
        color = function(key) return ns.Nameplates.Color(key, true) end,
        palette = function() return ns.Nameplates.Palette() end,
        base = function() return "flareui" end,
        setPalette = function(p) ns.db.profile.nameplates.palette = p ~= "flareui" and p or nil end,
        palettes = { "flareui", "custom" },
        apply = function() if ns.Nameplates and ns.Nameplates.Refresh then ns.Nameplates:Refresh() end end,
        rows = function()
            return {
                { L["Reaction"], { { "hostile", L["Hostile"] }, { "neutral", L["Neutral"] }, { "friendly", L["Friendly"] },
                    { "tapped", L["Tapped"] } } },
                { L["Threat as a Tank"], { { "holding", L["You Hold It"] }, { "losing", L["Losing It"] }, { "lost", L["Lost It"] },
                    { "offtank", L["Another Tank Has It"] } } },
                { L["Threat as Damage or Healer"], { { "gaining", L["Above the Tank"] }, { "aggro", L["It's on You"] },
                    { "safe", L["On Someone Else"] } } },
                { L["Mob Types"], { { "boss", L["Boss"] }, { "elite", L["Elite"] }, { "caster", L["Caster"] }, { "trivial", L["Trivial"] } } },
                { L["Cast Bar"], { { "cast", L["Cast"] }, { "channel", L["Channel"] }, { "castNoInterrupt", L["Uninterruptible"] },
                    { "kickReady", L["Kick Ready"] }, { "important", L["Important Cast Glow"] } } },
                { L["Plate"], { { "focus", L["Focus"] }, { "group", L["Party Members"] }, { "raid", L["Raid Members"] },
                    { "execute", L["Execute Range"] }, { "heal", L["Incoming Heals"] }, { "absorb", L["Shields"] } } },
            }
        end,
    },
    uf = {
        title = function() return L["Unit Frames"] end,
        store = function()
            local db = ns.db.profile.unitframes
            db.customColors = db.customColors or {}
            return db.customColors
        end,
        color = function(key) return ns.UnitFrames.Color(key) end,
        palette = function()
            local p = ns.db.profile.unitframes.palette
            return (p == "blizzard" or p == "custom") and p or "flareui"
        end,
        base = function() return ns.db.profile.unitframes.customBase end,
        setPalette = function(p, base)
            local db = ns.db.profile.unitframes
            db.palette = p
            if base then db.customBase = base end
        end,
        apply = function()
            ns.UnitFrames.ApplyPalette()
            if ns.UnitFrames.Refresh then ns.UnitFrames:Refresh() end
            if ns.PartyFrames and ns.PartyFrames.Refresh then ns.PartyFrames:Refresh() end
            if ns.RaidFrames and ns.RaidFrames.Refresh then ns.RaidFrames:Refresh() end
            if ns.BossFrames and ns.BossFrames.Refresh then ns.BossFrames:Refresh() end
            -- Resource Bars that follow the unit frames' palette follow its base too
            if ns.ResourceBars and ns.ResourceBars.Refresh then ns.ResourceBars:Refresh() end
        end,
        rows = UnitRows,
    },
    rb = {
        title = function() return L["Resource Bars"] end,
        store = function()
            local db = ns.db.profile.unitframes.resource
            db.customColors = db.customColors or {}
            return db.customColors
        end,
        color = function(key)
            local RB = ns.ResourceBars
            RB.ApplyPalette()
            return RB.colors[key] or { 1, 1, 1 }
        end,
        -- the list's repaint: the palette worked out once for all its rows (prepare), then each row's colour
        prepare = function() ns.ResourceBars.ApplyPalette() end,
        prepared = function(key) return ns.ResourceBars.colors[key] or { 1, 1, 1 } end,
        -- until set, the unit frames' palette (RB.PaletteName)
        palette = function() return ns.ResourceBars.PaletteName() end,
        savedPalette = function() return ns.db.profile.unitframes.resource.palette end,
        base = function() return ns.db.profile.unitframes.resource.customBase end,
        setPalette = function(p, base)
            local db = ns.db.profile.unitframes.resource
            db.palette = p
            if base then db.customBase = base end
        end,
        apply = function()
            local RB = ns.ResourceBars
            RB.ApplyPalette()
            if RB.Refresh then RB:Refresh() end
        end,
        rows = ResourceRows,
    },
}

local window, kindNow

-- The colour last picked shows on the samples: a health colour on the player's and target's
-- health bars, a power colour on their power bars, a cast colour on the cast bar, whatever the
-- class you play (shown: part -> key, per window kind)
local shown = { uf = {}, rb = {} }
local PARTS = {
    health = "health", grey = "health", hostile = "health", neutral = "health", friendly = "health",
    mana = "power", rage = "power", energy = "power", focus = "power",
    cast = "cast", castChannel = "cast", castNoInterrupt = "cast", interrupted = "cast", kickReady = "cast",
    playerCast = "playerCast", playerChannel = "playerCast",
}
local function PartOf(key)
    if key:match("^class:") then return "health" end
    return PARTS[key]
end
local function Show(key)
    local part = kindNow == "uf" and PartOf(key)
    if part then shown.uf[part] = key end
end

--------------------------------------------------
-- 1. PREVIEWS (the modules' own samples, as the settings pages' pictures)
--------------------------------------------------
local samples = {}


-- The box is filled row by row: each row's frames sized up to fill its width (no more than
-- maxK), side by side in equal columns, then the whole stack shrunk if it is too tall and centred.
-- An item: { frame, ex = { left, top, width, height } } (ex: the drawn extents, the frame's TOPLEFT
-- inset by left / top inside them)
local ROW_GAP, COL_GAP = 18, 24

local function Item(frame, ex)
    if not frame then return nil end
    if not ex then
        local w, h = frame:GetSize()
        if not (w and w > 0 and h and h > 0) then return nil end
        ex = { left = 0, top = 0, width = w, height = h }
    end
    return { frame = frame, ex = ex }
end

-- a row: its items, how much of the width they may take, and their largest scale
local function Row(items, share, maxK)
    local list = {}
    for _, it in ipairs(items) do if it then list[#list + 1] = it end end
    if #list == 0 then return nil end
    return { items = list, share = share or 1, maxK = maxK or 1.5 }
end

local function LayRows(rows)
    local preview = window.preview
    local W, H = preview:GetWidth(), preview:GetHeight()
    local innerW, innerH = W - 2 * PAD, H - 2 * PAD
    local laid, total = {}, 0
    for _, row in ipairs(rows) do
        if row then
            local n = #row.items
            local colW = (innerW * row.share - COL_GAP * (n - 1)) / n
            local k, h = row.maxK, 0
            for _, it in ipairs(row.items) do k = math.min(k, colW / it.ex.width) end
            for _, it in ipairs(row.items) do h = math.max(h, it.ex.height * k) end
            laid[#laid + 1] = { row = row, k = k, h = h, colW = colW }
            total = total + h
        end
    end
    if #laid == 0 then return end
    local gaps = ROW_GAP * (#laid - 1)
    local s = math.min(1, (innerH - gaps) / total)
    local y = PAD + (innerH - total * s - gaps) / 2
    for _, r in ipairs(laid) do
        local k, n = r.k * s, #r.row.items
        local colW = r.colW
        -- the columns as one block, centred
        local blockW = colW * n + COL_GAP * (n - 1)
        if n == 1 then colW = r.row.items[1].ex.width * k; blockW = colW end
        local x0 = PAD + (innerW - blockW) / 2
        for i, it in ipairs(r.row.items) do
            local ex, f = it.ex, it.frame
            local x = x0 + (i - 1) * (colW + COL_GAP) + (colW - ex.width * k) / 2
            local top = y + (r.h * s - ex.height * k) / 2
            f:SetScale(k)
            f:ClearAllPoints()
            f:SetPoint("TOPLEFT", preview, "TOPLEFT", (x + ex.left * k) / k, -(top + ex.top * k) / k)
            f:Show()
        end
        y = y + r.h * s + ROW_GAP
    end
end

-- Incoming heals and a shield after the sample's health (the samples have no unit to predict from):
-- two strips past the fill, in the colours in use
local function HealOverlay(f)
    local UF, health = ns.UnitFrames, f.Health
    if not health then return end
    local o = f.fuiPickHeals
    if not o then
        o = CreateFrame("Frame", nil, health)
        o.heal = o:CreateTexture(nil, "ARTWORK", nil, 1)
        o.absorb = o:CreateTexture(nil, "ARTWORK", nil, 2)
        f.fuiPickHeals = o
    end
    o:SetFrameLevel(health:GetFrameLevel() + 1)
    o:SetAllPoints(health)
    local fill = health:GetStatusBarTexture()
    local inset = health.FlareUI_PlateInset
    local length = inset and inset.length or health:GetWidth()
    local reverse = health.GetReverseFill and health:GetReverseFill()
    local near, far = reverse and "RIGHT" or "LEFT", reverse and "LEFT" or "RIGHT"
    local file = fill and fill:GetTexture()
    for i, part in ipairs({ { o.heal, UF.HEAL_COLOR, 0.12 }, { o.absorb, UF.ABSORB_COLOR, 0.10 } }) do
        local tex, c, share = part[1], part[2], part[3]
        tex:ClearAllPoints()
        local after = i == 1 and fill or o.heal
        tex:SetPoint("TOP" .. near, after, "TOP" .. far, 0, 0)
        tex:SetPoint("BOTTOM" .. near, after, "BOTTOM" .. far, 0, 0)
        tex:SetWidth(math.max(1, length * share))
        if file then tex:SetTexture(file) else tex:SetColorTexture(1, 1, 1) end
        tex:SetVertexColor(c[1], c[2], c[3], 1)
    end
    o:Show()
end

local function UnitSample(id, unit, style)
    local UF = ns.UnitFrames
    local f = samples[id]
    if not f then
        f = UF.CreateSample(window.preview, unit)
        samples[id] = f
    end
    if not f then return nil end
    f:SetScale(1)
    local e = UF.DrawSample(f, style)
    if not e then f:Hide() return nil end
    return f, e
end

local function DrawUnitPreviews()
    local UF = ns.UnitFrames
    local style = ns.UFRing and ns.UFRing.Style() or "addon"
    local units = {}
    local own = shown.uf
    for _, unit in ipairs({ "player", "target" }) do
        local f, e = UnitSample("unit:" .. unit, unit, style)
        if f and e then
            for part, bar in pairs({ health = f.Health, power = f.Power }) do
                local key = own[part]
                if key and bar then
                    local c = UF.Color(key)
                    bar:SetStatusBarColor(c[1], c[2], c[3])
                end
            end
            HealOverlay(f)
            units[#units + 1] = Item(f, e)
        end
    end
    -- the cast bars: yours under the player, the target's under the target
    local casts = {}
    if UF.CreateCastSample then
        for _, info in ipairs({ { "player", "playerCast" }, { "target", "cast" } }) do
            local unit, part = info[1], info[2]
            local cast = samples["cast:" .. unit]
            if not cast then
                cast = UF.CreateCastSample(window.preview, unit)
                samples["cast:" .. unit] = cast
                -- the sample recolours itself on each loop: the shown colour over it
                if cast and cast.Cast then
                    local busy
                    hooksecurefunc(cast.Cast, "SetStatusBarColor", function(bar)
                        local key = shown.uf[part]
                        if busy or not key then return end
                        busy = true
                        local c = UF.Color(key)
                        bar:SetStatusBarColor(c[1], c[2], c[3])
                        busy = false
                    end)
                end
            end
            if cast then
                cast:SetScale(1)
                UF.DrawCastSample(cast)
                local key = shown.uf[part]
                if key and cast.Cast then local c = UF.Color(key); cast.Cast:SetStatusBarColor(c[1], c[2], c[3]) end
                casts[#casts + 1] = Item(cast)
            end
        end
    end
    LayRows({
        Row(units, 1, 1.6),
        Row(casts, 1, 1.6),
    })
end

local function DrawResourcePreviews()
    local RB = ns.ResourceBars
    if not (RB and RB.CreateSample) then return end
    RB.ApplyPalette()
    local rows = {}
    for _, key in ipairs({ "health", "power", "mana", "combo", "swingMain", "swingOff", "swingRanged" }) do
        local holder = samples["rb:" .. key]
        if not holder then holder = RB.CreateSample(window.preview, key); samples["rb:" .. key] = holder end
        if holder then
            holder:SetScale(1)
            RB.DrawSample(holder)
            rows[#rows + 1] = Row({ Item(holder) }, 0.8, 2)
        end
    end
    LayRows(rows)
end

-- the Action Bars window: a button for each state, in the list's order
local function DrawActionPreviews()
    local AB = ns.ActionBars
    if not (AB and AB.CreateSampleButton) then return end
    local states = { "range", "mana", "unusable", "cooldown" }
    local icons = { "Spell_Fire_FireBolt02", "Spell_Holy_Heal", "Spell_Nature_Lightning", "Spell_Holy_HolyBolt" }
    local items = {}
    for i, state in ipairs(states) do
        local b = samples["ab:" .. state]
        if not b then b = AB.CreateSampleButton(window.preview, i); samples["ab:" .. state] = b end
        if b then
            b:SetScale(1)
            AB.DrawSampleButton(b, "Interface\\Icons\\" .. icons[i], L["Spell"])
            if b.cooldown then b.cooldown:Clear() end
            b.icon:SetDesaturated(false)
            if AB.StatusPalette() == "disabled" then
                b.icon:SetVertexColor(1, 1, 1, 1)
            else
                AB.PaintStatus(b.icon, state, true)
            end
            b:Show()
            items[#items + 1] = Item(b)
        end
    end
    LayRows({ Row(items, 0.9, 2.5) })
end

-- the XP Bar window: the bar's own sample (XP with rested bonus, and a reputation)
local function DrawXPPreviews()
    local XPB = ns.XPBar
    if not (XPB and XPB.CreateSample) then return end
    local f = samples["xp"]
    if not f then f = XPB.CreateSample(window.preview); samples["xp"] = f end
    f:SetScale(1)
    XPB.DrawSample(f)
    f:Show()
    LayRows({ Row({ Item(f) }, 0.9, 2) })
end

-- the Nameplates window: the module's own sample plates, as the colour list goes: an enemy, one
-- holding threat, a cast you can't interrupt and your target
local function DrawNameplatePreviews()
    local NPM = ns.Nameplates
    if not (NPM and NPM.CreateSample) then return end
    local items = {}
    for _, kind in ipairs({ "enemy", "threat", "nokick", "target" }) do
        local f = samples["np:" .. kind]
        if not f then f = NPM.CreateSample(window.preview); samples["np:" .. kind] = f end
        f:SetScale(1)
        NPM.DrawSample(f, kind)
        f:Show()
        items[#items + 1] = Item(f)
    end
    LayRows({ Row({ items[1], items[2] }, 1, 1.6), Row({ items[3], items[4] }, 1, 1.6) })
end

-- the Cooldown Manager window: one Tracked Bar, skinned as the module skins Blizzard's
local function DrawCooldownPreviews()
    local CM = ns.CooldownManager
    if not (CM and CM.CreateSample) then return end
    local f = samples["cdm"]
    if not f then f = CM.CreateSample(window.preview); samples["cdm"] = f end
    f:SetScale(1)
    CM.DrawSample(f)
    f:Show()
    LayRows({ Row({ Item(f) }, 0.9, 2) })
end

local function DrawPreviews()
    for _, s in pairs(samples) do s:Hide() end
    local draw = (kindNow == "rb" and DrawResourcePreviews) or (kindNow == "ab" and DrawActionPreviews)
        or (kindNow == "xp" and DrawXPPreviews) or (kindNow == "np" and DrawNameplatePreviews)
        or (kindNow == "cdm" and DrawCooldownPreviews) or DrawUnitPreviews
    local ok, err = pcall(draw)
    if not ok and geterrorhandler then geterrorhandler()(err) end
end

--------------------------------------------------
-- 2. THE LIST
--------------------------------------------------
local function Hex(c) return ("%02X%02X%02X"):format(c[1] * 255 + 0.5, c[2] * 255 + 0.5, c[3] * 255 + 0.5) end

local function Repaint()
    local kind = KINDS[kindNow]
    -- (runs on every colour change while the picker is dragged: a kind that works out its whole palette
    -- to answer one colour does it once here)
    local color = kind.color
    if kind.prepare then
        kind.prepare()
        color = kind.prepared
    end
    for _, row in ipairs(window.rows) do
        if row.key then
            local c = color(row.key)
            row.swatch:SetColorTexture(c[1], c[2], c[3], c[4] or 1)
            -- a colour with a strength under 100% says so after its code
            if c[4] and c[4] < 1 then row.hex:SetText(("%s  %d%%"):format(Hex(c), c[4] * 100 + 0.5)) else row.hex:SetText(Hex(c)) end
            row.own:SetShown(kind.palette() == "custom" and kind.store()[row.key] ~= nil)
        end
    end
    DrawPreviews()
end

-- PALETTES: the foot's dropdown picks FlareUI (the default), Blizzard or Custom, shown
-- at once. FlareUI and Blizzard drop your own colours (Custom brings them back until the window closes); Custom with nothing changed draws FlareUI's.
-- Changing any colour makes it Custom (from the palette shown). Reset (only on Custom with changes)
-- gives every colour back. Apply keeps it all and closes; closing any other way puts back what the
-- window opened with.
local PALETTES = { "flareui", "blizzard", "custom" }
local function PaletteText(p)
    return p == "blizzard" and L["Blizzard"] or p == "custom" and L["Custom"] or p == "disabled" and L["Range Check Off"] or L["FlareUI"]
end
-- the palette in use for the open window (none yet while it is being built: the dropdown builds its
-- menu as it is set up)
local function CurrentPalette() return kindNow and KINDS[kindNow].palette() or "flareui" end

local function UpdatePaletteControls()
    if not window then return end
    local kind = kindNow and KINDS[kindNow]
    window.reset:SetShown(kind and kind.palette() == "custom" and next(kind.store()) ~= nil or false)
    window.palette:GenerateMenu()
end

local function Changed()
    KINDS[kindNow].apply()
    Repaint()
    UpdatePaletteControls()
end

local function SetColor(key, c)
    local kind = KINDS[kindNow]
    Show(key)
    kind.store()[key] = c and { c[1], c[2], c[3], c[4] } or nil
    if c and kind.palette() ~= "custom" then kind.setPalette("custom", kind.palette()) end
    Changed()
end

local function PickPalette(p)
    local kind = KINDS[kindNow]
    if p == kind.palette() then return end
    local kept = window.kept
    if p == "custom" then
        -- your own colours again, when another palette was only looked at
        if kept and kept.kind == kindNow then
            for key, c in pairs(kept.store) do kind.store()[key] = c end
        end
        kind.setPalette("custom", kept and kept.kind == kindNow and kept.base or "flareui")
    else
        if kind.palette() == "custom" then window.kept = { kind = kindNow, base = kind.base(), store = CopyTable(kind.store()) } end
        wipe(kind.store())
        kind.setPalette(p, p)
    end
    Changed()
end

-- what the window opened with, put back unless Apply closed it
local function Snapshot()
    local kind = KINDS[kindNow]
    local copy = {}
    for key, c in pairs(kind.store()) do copy[key] = { c[1], c[2], c[3], c[4] } end
    window.saved = { kind = kindNow, palette = kind.palette(), own = kind.savedPalette and kind.savedPalette(), base = kind.base(), store = copy }
end
local function Restore()
    local s = window.saved
    window.saved = nil
    if not s then return end
    local kind = KINDS[s.kind]
    local store = kind.store()
    wipe(store)
    for key, c in pairs(s.store) do store[key] = c end
    -- (a palette of its own only when it had one: with none, the bars go on following the unit frames')
    if kind.savedPalette then kind.setPalette(s.own, s.base) else kind.setPalette(s.palette, s.base) end
    kind.apply()
end

-- anything changed since the window opened (the palette or a colour)
local function Dirty()
    local s = window and window.saved
    if not s then return false end
    local kind = KINDS[s.kind]
    if kind.palette() ~= s.palette then return true end
    local store = kind.store()
    for key, c in pairs(store) do
        local o = s.store[key]
        if not o or o[1] ~= c[1] or o[2] ~= c[2] or o[3] ~= c[3] or o[4] ~= c[4] then return true end
    end
    for key in pairs(s.store) do if not store[key] then return true end end
    return false
end

-- Escape or the close button with changes not applied: Apply keeps them, Discard drops them
ns.Dialogs = ns.Dialogs or {}
ns.Dialogs["FLAREUI_COLORS_UNSAVED"] = {
    text = L["You changed colours without applying them."],
    button1 = L["Apply"],
    button2 = L["Discard"],
    OnAccept = function()
        if not window then return end
        window.saved = nil
        window:Hide()
    end,
    OnCancel = function()
        if not window then return end
        window.discard = true
        window:Hide()
    end,
}
local function TryClose()
    if Dirty() then ns.ShowDialog("FLAREUI_COLORS_UNSAVED") else window:Hide() end
end

-- The Gamepad UI: Blizzard's colour picker reports to the controller's focus manager as it shows, and opened
-- from here that taints the manager (a forbidden SetPreferredGamepadInteractTarget later). A row there opens
-- FlareUI's own list (PadNav) of ready colours instead, as FlareEditMode's swatches do: the palette's own,
-- then the class colours by the game's class names. A colour with a strength keeps it.
CP.PAD_CLASSES = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "DEATHKNIGHT", "SHAMAN", "MAGE",
    "WARLOCK", "MONK", "DRUID", "DEMONHUNTER", "EVOKER" }
function CP.PadEntries(row)
    local kind = KINDS[kindNow]
    local start = kind.color(row.key)
    local entries = {
        { text = _G.DEFAULT or L["Default"], checked = function() return kind.store()[row.key] == nil end,
          pick = function() SetColor(row.key, nil) end },
        { divider = true },
    }
    local names = _G.LOCALIZED_CLASS_NAMES_MALE or {}
    for _, class in ipairs(CP.PAD_CLASSES) do
        local c = _G.RAID_CLASS_COLORS and _G.RAID_CLASS_COLORS[class]
        if c and names[class] then
            entries[#entries + 1] = {
                text = names[class],
                checked = function()
                    local cur = kind.store()[row.key]
                    return cur ~= nil and math.abs(cur[1] - c.r) < 0.005 and math.abs(cur[2] - c.g) < 0.005
                        and math.abs(cur[3] - c.b) < 0.005
                end,
                pick = function() SetColor(row.key, { c.r, c.g, c.b, kind.alpha and (start[4] or 1) or nil }) end,
                font = function(fs) fs:SetFontObject("GameFontHighlight") fs:SetTextColor(c.r, c.g, c.b) end,
            }
        end
    end
    return entries
end

local function PickColor(row)
    if ns.IsGamepadUI() and ns.PadNav and ns.PadNav.OpenList then
        ns.PadNav.OpenList(row, CP.PadEntries(row))
        return
    end
    local kind = KINDS[kindNow]
    local start = kind.color(row.key)
    local before = kind.store()[row.key]
    -- kinds with a strength (Action Bars) get Blizzard's opacity slider
    local function Picked()
        local r, g, b = ColorPickerFrame:GetColorRGB()
        local a = kind.alpha and ColorPickerFrame:GetColorAlpha() or nil
        SetColor(row.key, { r, g, b, a })
    end
    local info = {
        r = start[1], g = start[2], b = start[3], hasOpacity = kind.alpha and true or false,
        opacity = kind.alpha and (start[4] or 1) or nil,
        swatchFunc = Picked,
        opacityFunc = kind.alpha and Picked or nil,
        cancelFunc = function() SetColor(row.key, before) end,
    }
    Show(row.key)
    DrawPreviews()
    if ColorPickerFrame and ColorPickerFrame.SetupColorPickerAndShow then
        ColorPickerFrame:SetupColorPickerAndShow(info)
    end
end

-- The rows are made once and reused: each open (and each kind) fills them again
local function NewHead(child)
    local Panel = ns.SettingsPanel
    local head = CreateFrame("Frame", nil, child)
    head:SetHeight(ROW_H)
    head.text = head:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontNormalLarge or "GameFontNormalLarge")
    head.text:SetPoint("BOTTOMLEFT", 4, 3)
    local line = head:CreateTexture(nil, "ARTWORK")
    line:SetPoint("BOTTOMLEFT", 0, 0)
    line:SetPoint("BOTTOMRIGHT", 0, 0)
    line:SetHeight(1)
    line:SetColorTexture(0.65, 0.49, 0.27, 0.6)
    return head
end

local function NewRow(child)
    local Panel = ns.SettingsPanel
    local row = CreateFrame("Button", nil, child)
    row:SetHeight(ROW_H)
    row:RegisterForClicks("LeftButtonUp", "RightButtonUp")
    local hl = row:CreateTexture(nil, "HIGHLIGHT")
    Panel.Rounded(hl, 1, 0.82, 0.45, 0.10)
    hl:SetAllPoints()
    local rim = row:CreateTexture(nil, "ARTWORK", nil, 1)
    rim:SetSize(18, 18)
    rim:SetPoint("LEFT", 6, 0)
    rim:SetColorTexture(0.65, 0.49, 0.27)
    row.swatch = row:CreateTexture(nil, "ARTWORK", nil, 2)
    row.swatch:SetPoint("TOPLEFT", rim, "TOPLEFT", 2, -2)
    row.swatch:SetPoint("BOTTOMRIGHT", rim, "BOTTOMRIGHT", -2, 2)
    row.label = row:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontHighlight or "GameFontHighlight")
    row.label:SetPoint("LEFT", rim, "RIGHT", 10, 0)
    row.hex = row:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontDisableSmall or "GameFontDisableSmall")
    row.hex:SetPoint("RIGHT", -6, 0)
    -- a dot beside a colour the player picked (the rest come from the palette)
    row.own = row:CreateTexture(nil, "OVERLAY")
    row.own:SetSize(6, 6)
    row.own:SetPoint("RIGHT", row.hex, "LEFT", -6, 0)
    row.own:SetColorTexture(1, 0.84, 0.50)
    row:SetScript("OnClick", function(self, button)
        ns.ButtonSound()
        if button == "RightButton" then SetColor(self.key, nil) else PickColor(self) end
    end)
    row:SetScript("OnEnter", function(self)
        ns.OwnGameTooltip(self, "ANCHOR_RIGHT")
        GameTooltip:AddLine(self.name, 1, 1, 1)
        GameTooltip:AddLine(L["Click: pick a colour. Right-click: the palette's own."], 0.8, 0.8, 0.8, true)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", GameTooltip_Hide)
    return row
end

local function Place(frame, child, y)
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", child, "TOPLEFT", 0, -y)
    frame:SetPoint("TOPRIGHT", child, "TOPRIGHT", 0, -y)
    frame:Show()
end

local function BuildList()
    local child = window.listChild
    window.headPool = window.headPool or {}
    window.rowPool = window.rowPool or {}
    for _, frame in ipairs(window.headPool) do frame:Hide() end
    for _, frame in ipairs(window.rowPool) do frame:Hide() end
    window.rows = {}
    local heads, items = 0, 0
    local y = 0
    for _, group in ipairs(KINDS[kindNow].rows()) do
        heads = heads + 1
        local head = window.headPool[heads] or NewHead(child)
        window.headPool[heads] = head
        head.text:SetText(group[1])
        Place(head, child, y)
        window.rows[#window.rows + 1] = head
        y = y + ROW_H + 4
        for _, item in ipairs(group[2]) do
            items = items + 1
            local row = window.rowPool[items] or NewRow(child)
            window.rowPool[items] = row
            row.key, row.name = item[1], item[2]
            row.label:SetText(item[2])
            Place(row, child, y)
            window.rows[#window.rows + 1] = row
            y = y + ROW_H
        end
        y = y + 8
    end
    -- The fixed-height rows can be measured before changing the viewport width.
    local needsScroll = y > HEIGHT - 2 * (LIST_Y + LIST_INSET)
    local gutter = needsScroll and LIST_GUTTER or 0
    window.listScroll:SetPoint("BOTTOMRIGHT", -LIST_INSET - gutter, LIST_INSET)
    child:SetSize(LIST_W - (needsScroll and 30 or 2 * LIST_INSET), y)
end

--------------------------------------------------
-- 3. THE WINDOW
--------------------------------------------------
local function Build()
    local Panel = ns.SettingsPanel
    local f = CreateFrame("Frame", "FlareUI_ColorPickerWindow", UIParent, "BackdropTemplate")
    f:SetSize(WIDTH, HEIGHT)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:SetToplevel(true)
    f:SetClampedToScreen(true)
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    local close = Panel.DressWindow(f)
    close:SetScript("OnClick", TryClose)
    tinsert(UISpecialFrames, "FlareUI_ColorPickerWindow")

    f.title = f:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontNormalHuge or "GameFontNormalHuge")
    f.title:SetPoint("TOPLEFT", 24, -20)
    f.title:SetText(L["Pick Your Colours"])
    f.sub = f:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontHighlight or "GameFontHighlight")
    f.sub:SetPoint("LEFT", f.title, "RIGHT", 14, -2)
    f.sub:SetTextColor(0.66, 0.61, 0.53)

    -- the list, left
    local listBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    listBox:SetPoint("TOPLEFT", 20, -LIST_Y)
    listBox:SetPoint("BOTTOMLEFT", 20, LIST_Y)
    listBox:SetWidth(LIST_W)
    Panel.Box(listBox, 0.35)
    local scroll = CreateFrame("ScrollFrame", nil, listBox, "ScrollFrameTemplate")
    scroll:SetPoint("TOPLEFT", LIST_INSET, -LIST_INSET)
    scroll:SetPoint("BOTTOMRIGHT", -LIST_INSET, LIST_INSET)
    f.listScroll = scroll
    f.listChild = CreateFrame("Frame", nil, scroll)
    f.listChild:SetSize(LIST_W - 2 * LIST_INSET, 10)
    scroll:SetScrollChild(f.listChild)
    scroll.ScrollBar:SetHideIfUnscrollable(true)

    -- the samples, right
    local previewBox = CreateFrame("Frame", nil, f, "BackdropTemplate")
    previewBox:SetPoint("TOPLEFT", listBox, "TOPRIGHT", 14, 0)
    previewBox:SetPoint("BOTTOMRIGHT", -20, 62)
    Panel.Box(previewBox, 0.35)
    f.preview = CreateFrame("Frame", nil, previewBox)
    f.preview:SetAllPoints()
    f.preview:SetClipsChildren(true)

    -- the foot: what a click does, then Reset (Custom with changes only), the palettes and Apply
    f.hint = f:CreateFontString(nil, "OVERLAY", Panel.FONT.GameFontDisableSmall or "GameFontDisableSmall")
    f.hint:SetPoint("BOTTOMLEFT", 26, 28)
    f.hint:SetText(L["Click a colour to change it; right-click gives it back to the palette."])
    f.apply = Panel.SkinButton(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
    f.apply:SetSize(100, 28)
    f.apply:SetPoint("BOTTOMRIGHT", -24, 20)
    f.apply:SetText(L["Apply"])
    f.apply:SetScript("OnClick", function()
        ns.ButtonSound()
        f.saved = nil   -- kept
        f:Hide()
    end)
    f.palette = CreateFrame("DropdownButton", nil, f, "WowStyle2DropdownTemplate")   -- (Blizzard's own, as the settings window's)
    f.palette.displacedRegions = nil   -- (no press nudge, as Panel.lua BoxArrow: a lost release left the text off centre)
    f.palette:SetWidth(150)
    f.palette:SetPoint("RIGHT", f.apply, "LEFT", -8, 0)
    local function Picked(p) return CurrentPalette() == p end
    f.palette:SetupMenu(function(_, root)
        for _, p in ipairs((kindNow and KINDS[kindNow].palettes) or PALETTES) do
            root:CreateRadio(PaletteText(p), function() return Picked(p) end, function() PickPalette(p) end)
        end
    end)
    f.palette:HookScript("OnEnter", function(self)
        ns.OwnGameTooltip(self, "ANCHOR_TOP")
        GameTooltip_SetTitle(GameTooltip, L["Colour Palette"], HIGHLIGHT_FONT_COLOR)
        GameTooltip_AddNormalLine(GameTooltip, L["FlareUI is the default. Change any colour and it becomes Custom. Apply keeps your choice."])
        GameTooltip:Show()
    end)
    f.palette:HookScript("OnLeave", GameTooltip_Hide)
    -- the Gamepad UI: FlareUI's plain list in place of Blizzard's menu (PadNav.GuardDropdown)
    if ns.PadNav and ns.PadNav.GuardDropdown then
        ns.PadNav.GuardDropdown(f.palette, function()
            local entries = {}
            for _, p in ipairs((kindNow and KINDS[kindNow].palettes) or PALETTES) do
                entries[#entries + 1] = { text = PaletteText(p), checked = function() return Picked(p) end,
                                          pick = function() PickPalette(p) end }
            end
            return entries
        end)
    end
    f.reset = Panel.SkinButton(CreateFrame("Button", nil, f, "UIPanelButtonTemplate"))
    f.reset:SetSize(100, 28)
    f.reset:SetPoint("RIGHT", f.palette, "LEFT", -12, 0)
    f.reset:SetText(L["Reset"])
    f.reset:SetScript("OnClick", function()
        ns.ButtonSound()
        wipe(KINDS[kindNow].store())
        Changed()
    end)
    f:SetScript("OnHide", function()
        if ColorPickerFrame and ColorPickerFrame:IsShown() then ColorPickerFrame:Hide() end
        -- Escape (UISpecialFrames) with changes not applied: back up, and ask
        if not f.discard and Dirty() then
            C_Timer.After(0, function()
                f:Show()
                ns.ShowDialog("FLAREUI_COLORS_UNSAVED")
            end)
            return
        end
        -- closed without Apply (nothing changed, or Discard): back to what it opened with
        f.discard, f.kept = nil, nil
        Restore()
    end)
    return f
end

-- kind: "uf", "rb", "ab", "xp", "np" or "cdm"
function CP.Open(kind)
    if not KINDS[kind] then return end
    window = window or Build()
    -- another kind's window still open: its changes are asked about first
    if window:IsShown() and kindNow ~= kind then
        if Dirty() then ns.ShowDialog("FLAREUI_COLORS_UNSAVED") return end
        window:Hide()
    end
    kindNow = kind
    if not window.saved then Snapshot() end
    window.sub:SetText(KINDS[kind].title())
    BuildList()
    UpdatePaletteControls()
    window:Show()
    window:Raise()
    -- the samples measure the window once it is laid out
    C_Timer.After(0, Repaint)
    Repaint()
end
