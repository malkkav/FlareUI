local _, ns = ...
local P, S, L = ns.SettingsPreview, ns.Settings, ns.L
local R = P.renderers
-- a setting's value: the hovered choice while its row previews, else the saved one
local function Get(path, default)
    local spec = P.activeSpec
    if spec and spec.value ~= nil and spec.path == path then return spec.value end
    local v = S:GetPath(path)
    if v == nil then return default end
    return v
end
-- (path: a profile path, or a function giving the font table: the unit frames' per-style fonts)
local function Font(path)
    local cfg = type(path) == "function" and (path() or {}) or Get(path, {})
    local spec = P.activeSpec
    if spec and spec.font == path and spec.value ~= nil then
        local copy = {}; for k, v in pairs(cfg) do copy[k] = v end
        local field = spec.key:match('%.([^%.]+)$')
        if field == 'shadow' then
            copy.enableShadow = spec.value ~= 'none'
            copy.shadowX = spec.value == 'strong' and 2 or 1; copy.shadowY = -copy.shadowX
        elseif field == 'face' or field == 'size' or field == 'flags' then copy[field] = spec.value end
        return copy
    end
    return cfg
end
local function Note(c, text)
    if text then c:Text('note', text, 8, c.height - 26, c.width - 16, { size = 10 }) end
end
local function Heading(c, text) c:Text('heading', text, 8, 8, c.width - 16) end
local function Icon(c, id, name, x, y, size)
    local t = c:Texture(id, 'Interface\\Icons\\' .. name, x, y, size, size, true)
    t:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    return t
end
-- A module's own sample frame (made once per canvas): drawn by draw(f), which returns its size, then
-- scaled down to fit (never up) and centred at y. Returns the frame and the height it takes.
local function Sample(c, id, create, draw, y, width, maxHeight)
    c.samples = c.samples or {}
    local f = c.samples[id]
    if not f then
        f = create(c.frame)
        if not f then return nil, 0 end
        c.samples[id] = f
        c.objects[id] = f
    end
    f:SetScale(1)
    f:SetAlpha(1)
    f:Show()
    local w, h = draw(f)
    if not w or w <= 0 or not h or h <= 0 then f:Hide() return nil, 0 end
    local k = math.min(1, (width or c.width - 16) / w, (maxHeight or c.height - y - 4) / h)
    f:SetScale(k)
    -- shrunk text can wrap onto one more line (and be cut): measure again at the size it shows
    if k < 1 then
        w, h = draw(f)
        if not w or w <= 0 or not h or h <= 0 then f:Hide() return nil, 0 end
        k = math.min(k, (width or c.width - 16) / w, (maxHeight or c.height - y - 4) / h)
        f:SetScale(k)
    end
    f:ClearAllPoints()
    f:SetPoint('TOPLEFT', c.frame, 'TOPLEFT', (c.width - w * k) / 2 / k, -y / k)
    c.used = math.max(c.used or 0, y + h * k)
    return f, h * k
end

-- The unit frames' own code draws the frame (UnitFrames' UF.CreateSample and DrawSample),
-- in the style given, scaled to width (and to maxHeight); centred unless x is given. Returns the
-- frame and the height it takes. (palette: the live one is the frames' own)
local function Unit(c, id, style, unit, y, width, palette, x, maxHeight, opts)
    local UF = ns.UnitFrames
    if not (UF and UF.CreateSample) then return nil, 0 end
    c.samples = c.samples or {}
    local key = id .. ':' .. unit
    local f = c.samples[key]
    if not f then
        f = UF.CreateSample(c.frame, unit)
        if not f then return nil, 0 end
        c.samples[key] = f
        c.objects[key] = f
    end
    f:SetScale(1)
    f:SetAlpha(1)
    f:Show()
    local e = UF.DrawSample(f, style, opts)
    if not e or e.width <= 0 or e.height <= 0 then f:Hide() return nil, 0 end
    -- never larger than the real frame
    local k = math.min(1, width / e.width)
    if maxHeight then k = math.min(k, maxHeight / e.height) end
    f:SetScale(k)
    local left = x or (c.width - e.width * k) / 2
    f:ClearAllPoints()
    f:SetPoint('TOPLEFT', c.frame, 'TOPLEFT', (left + e.left * k) / k, -(y + e.top * k) / k)
    c.used = math.max(c.used or 0, y + e.height * k)
    return f, e.height * k
end

-- Only what the option changes. Frame Style, Colour Palette and the page: the player. Simple Pet Frame: the pet. Simple "Target Of": target of target and of focus.
function R.unit(c, spec)
    local style = spec.key == 'uf.frameStyle' and spec.value or (ns.UFRing and ns.UFRing.Style() or 'addon')
    if c.height < 120 then
        -- a Frame Style card: the style's own look (not the setup in use), centred in the card
        local opts = { preset = true }
        local _, h = Unit(c, 'playerSample', style, 'player', 3, c.width - 8, nil, nil, c.height - 6, opts)
        if h and h > 0 and h < c.height - 6 then
            Unit(c, 'playerSample', style, 'player', (c.height - h) / 2, c.width - 8, nil, nil, c.height - 6, opts)
        end
        return
    end
    local function Small(path) return (Get(path, true) or style == 'addon') and 'addon' or style end
    if spec.key == 'uf.simplePet' then
        Unit(c, 'petSample', Small('unitframes.simplePet'), 'pet', 4, c.width - 16)
    elseif spec.key == 'uf.simpleTargetOf' then
        local s = Small('unitframes.simpleTargetOf')
        local _, h = Unit(c, 'totSample', s, 'targettarget', 4, c.width - 16)
        Unit(c, 'tofSample', s, 'focustarget', 4 + h + 12, c.width - 16)
    else
        local frame = Unit(c, 'playerSample', style, 'player', 4, c.width - 16)
        -- Colour Palette: FlareUI's colours shown washed, Blizzard's bright
        if frame and spec.key == 'uf.pickColors' and Get('unitframes.palette', 'flareui') ~= 'custom' then
            local flare = Get('unitframes.palette', 'flareui') ~= 'blizzard'
            for _, bar in ipairs({ frame.Health, frame.Power }) do
                local r, g, b = bar:GetStatusBarColor()
                if flare then
                    local grey = (r + g + b) / 3
                    r, g, b = r + (grey - r) * 0.45, g + (grey - g) * 0.45, b + (grey - b) * 0.45
                else
                    local top = math.max(r, g, b, 0.01)
                    r, g, b = r / top, g / top, b / top
                end
                bar:SetStatusBarColor(r, g, b)
            end
        end
    end
end

function R.frames(c, spec)
    local key = spec.key:match('uf%.(.+)')
    if key == 'main' or key == 'tot' or key == 'tof' then
        -- the real frames, in the style in use
        local style = ns.UFRing and ns.UFRing.Style() or 'addon'
        if key == 'main' then
            local _, h = Unit(c, 'framePlayer', style, 'player', 4, c.width - 16)
            Unit(c, 'frameTarget', style, 'target', 4 + h + 12, c.width - 16)
        else
            if Get('unitframes.simpleTargetOf', true) then style = 'addon' end
            Unit(c, 'frameSmall', style, key == 'tot' and 'targettarget' or 'focustarget', 4, c.width - 16)
        end
    elseif key == 'castbar' then
        local UF = ns.UnitFrames
        if UF and UF.CreateCastSample then Sample(c, 'castSample', UF.CreateCastSample, UF.DrawCastSample, 4) end
    else
        -- the tiles themselves (the tile kit's samples), in the style in use
        local PF = ns.PartyFrames
        if not (PF and PF.SampleTile) then return end
        local ctx, samples, count, columns
        if key == 'raid' then
            ctx, samples, count, columns = ns.RaidFrames and ns.RaidFrames.PreviewCtx, ns.RaidFrames and ns.RaidFrames.PreviewSamples, 25, 5
        elseif key == 'boss' then
            ctx, samples, count, columns = ns.BossFrames and ns.BossFrames.PreviewCtx, ns.BossFrames and ns.BossFrames.PreviewSamples, 3, 1
            if not ctx then return end
        else
            count, columns = 3, 1
        end
        if key == 'raid' and not ctx then return end
        Sample(c, 'tiles:' .. key, function(parent)
            local box = CreateFrame('Frame', nil, parent)
            box.tiles = {}
            for i = 1, count do box.tiles[i] = PF.SampleTile(box, ctx, samples and samples[i], i) end
            return box
        end, function(box)
            local gap, left, right, tw, th = 6, 0, 0, 0, 0
            for _, t in ipairs(box.tiles) do
                tw, th = PF.DrawSampleTile(t)
                -- the portrait ring stands out on its side
                if t.ringKind and ns.UFRing then
                    local over = ns.UFRing.Overhang(t)
                    if t.ringSide == 'RIGHT' then right = math.max(right, over) else left = math.max(left, over) end
                    gap = math.max(gap, (t.RingFrame and t.RingFrame:GetHeight() or 0) - th + 6)
                end
            end
            for i, t in ipairs(box.tiles) do
                local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
                t:ClearAllPoints()
                t:SetPoint('TOPLEFT', box, 'TOPLEFT', left + col * (tw + 4), -(gap / 2 + row * (th + gap)))
            end
            local rows = math.ceil(count / columns)
            box:SetSize(left + right + columns * tw + (columns - 1) * 4, rows * th + rows * gap)
            return box:GetSize()
        end, 4)
    end
end

local auraIcons = { 'Spell_Holy_WordFortitude', 'Spell_Holy_DivineSpirit', 'Spell_Nature_Regeneration' }
local function Auras(c, unit, spec)
    local prefix = unit and 'unitframes.' or 'auras.'
    local style = Get(prefix .. (unit and 'auraStyle' or 'style'), 'round')
    local timer = Get(prefix .. (unit and 'auraTimer' or 'timer'), 'below')
    local swipe = Get(prefix .. (unit and 'auraSwipe' or 'swipe'), 'border')
    -- the unit frames: the player frame's Aura Timers and Aura Counts (Fonts tab), as its live auras
    -- (AuraLook.ForUnit); unitframes.auraFont is only the start the first copy was taken from
    local UFM = unit and ns.UnitFrames
    local fontConfig = UFM and UFM.Font and Font(function() return UFM.Font('player', 'auras') end)
        or Font(prefix .. (unit and 'auraFont' or 'font'))
    local countConfig = UFM and UFM.Font and Font(function() return UFM.Font('player', 'auraCount') end)
        or Font(prefix .. (unit and 'auraCountFont' or 'countFont'))
    -- Unit aura fonts use 0 for Auto. Match AuraLook.ForUnit without seeding or
    -- modifying saved variables, and retain dropdown overrides in the copied config.
    local size = unit and 30 or 46
    -- the icons, their timers below and a little room (the picture's height)
    c.used = 16 + size + 26
    local autoSize = math.max(7, math.floor(size * 0.4 + 0.5))
    local font, countFont = {}, {}
    for k, v in pairs(fontConfig) do font[k] = v end
    for k, v in pairs(countConfig) do countFont[k] = v end
    font.size = (font.size or 0) > 0 and font.size or autoSize
    countFont.size = (countFont.size or 0) > 0 and countFont.size or autoSize
    local timerSize = (fontConfig.size or 0) > 0 and fontConfig.size or math.max(8, autoSize - 1)
    -- Timer Colour (unit frames: a switch, on by default; Buffs & Debuffs: always on)
    local colored = not unit or Get('unitframes.auraTimerColor', true) ~= false
    for i, name in ipairs(auraIcons) do
        local b = c:Object('aura' .. i, 'Frame')
        b:SetPoint('TOPLEFT', (c.width - (unit and 2 * 42 + 30 or 2 * 66 + 46)) / 2 + (i - 1) * (unit and 42 or 66), -16)
        -- Use the production aura renderer, including its masks, timer placement and swipe textures.
        ns.AuraLook.Style(b, { preview = true, size = unit and 30 or 46, style = style, swipe = swipe, timer = timer,
            font = font, countFont = countFont, timerSize = timerSize })
        b.FlareUI_Icon:SetTexture('Interface\\Icons\\' .. name)
        b.FlareUI_Border:SetVertexColor(1, 1, 1)
        b.FlareUI_Count:SetText(i == 2 and '3' or '')
        b.FlareUI_Duration:SetAlpha(0)
        b.FlareUI_PreviewTimer:SetShown(timer ~= 'none')
        b.FlareUI_PreviewTimer:SetText(ns.AuraTimeSample(({ '9s', '24s', '1m' })[i], unit and 'unit' or nil))
        b.FlareUI_PreviewTimer:SetTextColor(1, colored and i == 1 and 0.2 or 1, colored and i == 1 and 0.2 or 1)
        b.FlareUI_Cooldown:SetCooldown(GetTime() - i * 2, 12)
    end
    local arrive = Get('auras.arrive')
    local elapsed = 0
    c:Animate(function(_, dt)
        elapsed = elapsed + dt
        if spec.key == 'au.arrive' and arrive then
            local progress = math.min(1, (elapsed % 4) * 2)
            c.objects.aura3:SetAlpha(progress)
            c.objects.aura3:ClearAllPoints(); c.objects.aura3:SetPoint('TOPLEFT', (c.width - (2 * 66 + 46)) / 2 + 2 * 66, -16 + (1 - progress) * 12)
        end
        for i = 1, 3 do c.objects['aura' .. i].FlareUI_PreviewTimer:SetFormattedText('%ds', math.max(1, math.ceil(12 - ((elapsed + i * 2) % 12)))) end
        if elapsed < 12 then return end
        elapsed = 0
        for i = 1, 3 do c.objects['aura' .. i].FlareUI_Cooldown:SetCooldown(GetTime() - i * 2, 12) end
    end)
    Note(c)
end
function R.auras(c, spec) Auras(c, false, spec) end
function R.unitAuras(c, spec) Auras(c, true, spec) end

-- Action Bars: a few real buttons, as FlareUI styles them, and an empty slot (Show
-- Button Art shows there). Status Colouring: out of range and out of mana; Dim on Cooldown; the proc glow.
local ACTION_ICONS = { 'Spell_Frost_FrostBolt02', 'Spell_Fire_FireBolt02', 'Spell_Holy_Heal', 'Spell_Nature_Lightning' }
function R.actions(c, spec)
    local AB = ns.ActionBars
    if not (AB and AB.CreateSampleButton) then return end
    Sample(c, 'actionRow', function(parent)
        local box = CreateFrame('Frame', nil, parent)
        box.buttons = {}
        for i = 1, 5 do box.buttons[#box.buttons + 1] = AB.CreateSampleButton(box, i) end
        if #box.buttons < 5 then return nil end
        return box
    end, function(box)
        local gap, size = 6, 45
        for i, b in ipairs(box.buttons) do
            local icon = ACTION_ICONS[i] and ('Interface\\Icons\\' .. ACTION_ICONS[i]) or nil
            local w = AB.DrawSampleButton(b, icon, L["Spell"])
            size = w or size
            b:ClearAllPoints()
            b:SetPoint('TOPLEFT', box, 'TOPLEFT', 8 + (i - 1) * (size + gap), -8)
            if b.cooldown then b.cooldown:Clear() end
        end
        local range = Get('actionbars.colors.enableRange')
        -- the second on cooldown (dimmed with Status Colouring), the third out of range, the fourth out of mana
        local cd = box.buttons[2]
        if cd.cooldown then cd.cooldown:SetCooldown(GetTime() - 4, 12) end
        if range then AB.PaintStatus(cd.icon, 'cooldown', true) end
        if range then
            -- in the colours Status Colouring paints now (palette or your own)
            AB.PaintStatus(box.buttons[3].icon, 'range', true)
            AB.PaintStatus(box.buttons[4].icon, 'mana', true)
        end
        -- Proc Glow on the first
        local first = box.buttons[1]
        if Get('actionbars.procGlow') then
            if not box.glow then box.glow = CreateFrame('Frame', nil, first, 'ActionButtonSpellAlertTemplate') end
            local glow = box.glow
            glow:ClearAllPoints()
            glow:SetPoint('CENTER', first, 'CENTER')
            glow:SetSize(size * 1.4, size * 1.4)
            glow:Show()
            if glow.ProcLoop then glow.ProcLoop:Play() end
        elseif box.glow then
            if box.glow.ProcLoop then box.glow.ProcLoop:Stop() end
            box.glow:Hide()
        end
        box:SetSize(16 + 5 * size + 4 * gap, size + 16)
        return box:GetSize()
    end, 4)
end

-- Skin Action Bars: the same buttons twice, Blizzard's bronze frame above and FlareUI's
-- border below, the one in use named in gold; two hold spells, the next is empty (its slot art shows)
local SKIN_ICONS = { 'Spell_Frost_FrostBolt02', 'Spell_Holy_Heal', false, 'Spell_Nature_Lightning' }
function R.actionSkin(c, spec)
    local AB = ns.ActionBars
    if not (AB and AB.CreateSampleButton) then return end
    local on = Get('actionbars.flareBorders', true) and true or false
    Sample(c, 'actionSkinRows', function(parent)
        local box = CreateFrame('Frame', nil, parent)
        box.rows = {}
        for r = 1, 2 do
            local row = { buttons = {} }
            for i = 1, #SKIN_ICONS do row.buttons[i] = AB.CreateSampleButton(box, i) end
            if #row.buttons < #SKIN_ICONS then return nil end
            -- the settings window's own font
            local font = ns.SettingsPanel and ns.SettingsPanel.FONT and ns.SettingsPanel.FONT.GameFontNormal
            row.label = box:CreateFontString(nil, 'OVERLAY', font or 'GameFontNormal')
            row.label:SetJustifyH('LEFT')
            box.rows[r] = row
        end
        return box
    end, function(box)
        local gap, size, labelH = 6, 45, 20
        local y = 4
        for r, row in ipairs(box.rows) do
            local skinned = r == 2
            row.label:SetText(skinned and (ns.Settings and ns.Settings:Text('ab.flareBorders', 'label') or 'Skin Action Bars') or L["Blizzard"])
            local active = skinned == on
            row.label:SetTextColor(active and 1 or 0.6, active and 0.83 or 0.6, active and 0.47 or 0.6)
            row.label:ClearAllPoints()
            row.label:SetPoint('TOPLEFT', box, 'TOPLEFT', 8, -y)
            y = y + labelH
            for i, b in ipairs(row.buttons) do
                local name = SKIN_ICONS[i]
                local w = AB.DrawSampleButton(b, name and ('Interface\\Icons\\' .. name) or nil, L["Spell"], skinned)
                size = w or size
                b:ClearAllPoints()
                b:SetPoint('TOPLEFT', box, 'TOPLEFT', 8 + (i - 1) * (size + gap), -y)
                if b.cooldown then b.cooldown:Clear() end
                -- the one not in use, a little faded
                b:SetAlpha(active and 1 or 0.55)
            end
            y = y + size + 14
        end
        box:SetSize(16 + #SKIN_ICONS * size + (#SKIN_ICONS - 1) * gap, y)
        return box:GetSize()
    end, 4)
end

-- the real XP bar (Edit Mode sample values)
function R.xp(c)
    local XPB = ns.XPBar
    if XPB and XPB.CreateSample then Sample(c, 'xpSample', XPB.CreateSample, XPB.DrawSample, 14) end
end

function R.resources(c, spec)
    local key = spec.key:match('^rb%.(.+)$') or 'health'
    if key == 'overview' then key = 'health' end
    local RB = ns.ResourceBars
    if not (RB and RB.CreateSample) then return end
    Sample(c, 'rb:' .. key, function(parent) return RB.CreateSample(parent, key) end, RB.DrawSample, 4)
end

-- The Nameplates page: its picture is the strip pinned above the tabs (Pages/Nameplates.lua); the Info
-- panel only tells it which state the row under the mouse is about
function R.nameplates(c, spec)
    local pinned = ns.NameplatesPinned
    if pinned then pinned.Hover(spec and spec.key ~= 'np.overview' and spec.key or nil) end
end

-- the Player Cast Bar's fonts: the bar itself, casting, in the fonts being set. Edit
-- Mode's own sample closes with Edit Mode when its FlareUI Settings button opens this panel.
function R.castbar(c)
    local UF = ns.UnitFrames
    if UF and UF.CreateCastSample then Sample(c, 'castSample', UF.CreateCastSample, UF.DrawCastSample, 4) end
end

function R.font(c, spec)
    local cfg = Font(spec.font)
    local text = c:Text('fontSample', L["The quick brown fox jumps over the lazy dog"], 16, 16, c.width - 32, cfg)
    text:SetJustifyH('CENTER')
    c:Box('fontBox', 4, 4, c.width - 8, text:GetStringHeight() + 24, 'FlareUI Thin', 0.9)
    c.used = text:GetStringHeight() + 32
end

-- Blizzard's Cooldown Manager (its own page): four cooldown icons over a Tracked Bar, in Blizzard's look
-- until the page and its skin are on. The second icon is on cooldown, the fourth has a stack.
-- The third runs one cast in a loop: its effect, then the rest of its cooldown.
function R.cdm(c)
    Heading(c, L["Cooldown Manager"])
    local on = Get('cooldownmanager.enabled', false)
    local skin = on and Get('cooldownmanager.skin', false)
    -- Auto (0) keeps Blizzard's size: the sample's own
    local function Sized(path, auto)
        local cfg, copy = Font(path), {}
        for k, v in pairs(cfg) do copy[k] = v end
        if not skin then copy.face, copy.flags = nil, 'OUTLINE' end
        if not skin or (copy.size or 0) == 0 then copy.size = auto end
        return copy
    end
    local icons = { 'INV_Sword_04', 'Ability_DualWield', 'Ability_Hunter_Quickshot', 'Spell_Holy_WordFortitude' }
    local size, gap, top = 40, 10, 36
    local left = math.floor((c.width - (#icons * size + (#icons - 1) * gap)) / 2)
    local timeFont = Sized('cooldownmanager.cooldownFont', 16)
    -- the swipe as Blizzard's Cooldown Manager draws it
    local function Swipe(i)
        local cd = c:Object('cdmSwipe' .. i, 'Cooldown', 'CooldownFrameTemplate')
        cd:SetPoint('TOPLEFT', left + (i - 1) * (size + gap), -top)
        cd:SetSize(size, size)
        cd:SetSwipeTexture('Interface\\HUD\\UI-HUD-CoolDownManager-Icon-Swipe')
        cd:SetDrawEdge(false)
        cd:SetDrawBling(false)
        cd:SetHideCountdownNumbers(true)
        cd.FlareUI_Cooldown = cd
        return cd
    end
    local function Time(id, i)
        local text = c:Text(id, '', left + (i - 1) * (size + gap), top + 12, size, timeFont)
        text:SetJustifyH('CENTER')
        return text
    end
    for i, name in ipairs(icons) do
        local x = left + (i - 1) * (size + gap)
        local icon = c:Texture('cdmIcon' .. i, 'Interface\\Icons\\' .. name, x, top, size, size)
        icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        if i == 2 then
            icon:SetDesaturated(true)
        elseif i == 4 then
            c:Text('cdmStack', '3', x, top + size - 14, size - 3, Sized('cooldownmanager.stackFont', 12)):SetJustifyH('RIGHT')
        end
        if on and Get('cooldownmanager.keybinds', false) then
            local font = Font('cooldownmanager.keybindFont')
            local copy = {}
            for k, v in pairs(font) do copy[k] = v end
            if (copy.size or 0) == 0 then copy.size = 12 end
            c:Text('cdmKey' .. i, tostring(i), x, top + 2, size - 2, copy):SetJustifyH('RIGHT')
        end
        if skin then
            -- (over the swipe, as in game)
            c:Box('cdmEdge' .. i, x - 3, top - 3, size + 6, size + 6, 'FlareUI Frames', 0):SetFrameLevel(c.frame:GetFrameLevel() + 2)
        else
            local ring = c:Texture('cdmRing' .. i, nil, x - 4, top - 4, size + 8, size + 8, true)
            if C_Texture.GetAtlasInfo('UI-HUD-CoolDownManager-IconOverlay') then ring:SetAtlas('UI-HUD-CoolDownManager-IconOverlay') end
        end
    end
    local LOOP = 14
    local timer, timerText = Swipe(2), Time('cdmTime', 2)
    timer:SetSwipeColor(0, 0, 0, 0.7)
    -- the third icon's cast: a moment before it (its key held), its effect, the rest of its cooldown
    local HOLD, EFFECT, COOLDOWN = 0.5, 8, 12
    local aura = CooldownViewerConstants and CooldownViewerConstants.ITEM_AURA_COLOR or { r = 1, g = 0.95, b = 0.57, a = 0.7 }
    local soft = on and Get('cooldownmanager.softOverlay', false)
    local cast, castText = Swipe(3), Time('cdmActive', 3)
    local corner
    if on and Get('cooldownmanager.effectCooldown', false) then
        -- (always this small, whatever the Cooldown Numbers size)
        local font = Sized('cooldownmanager.cooldownFont', 11)
        font.size = 11
        corner = c:Text('cdmEffect', '', left + 2 * (size + gap) + 2, top + size - 13, size, font)
    end
    local push
    if on and Get('cooldownmanager.press', false) then
        -- the action buttons' pushed frame
        push = c:Texture('cdmPush', nil, left + 2 * (size + gap), top, size, size, true)
        if C_Texture.GetAtlasInfo('UI-HUD-ActionBar-IconFrame-Down') then push:SetAtlas('UI-HUD-ActionBar-IconFrame-Down') end
    end
    local lap
    local phase
    -- (kept on the canvas: pointing at another row doesn't start the loop again)
    local function Update(dt)
        local t = ((c.cdmTime or 3) + dt) % LOOP
        c.cdmTime = t
        if not lap or t < lap then timer:SetCooldown(GetTime() - t, LOOP) end
        lap = t
        timerText:SetText(math.ceil(LOOP - t))
        local e = t - HOLD
        local now = e < 0 and 'hold' or e < EFFECT and 'effect' or e < COOLDOWN and 'cooldown' or 'ready'
        if now ~= phase then
            phase = now
            if now == 'effect' then
                -- Blizzard's yellow swipe, faint with Soften Active Overlay
                cast:SetSwipeColor(aura.r, aura.g, aura.b, soft and 0.2 or aura.a)
                cast:SetCooldown(GetTime() - e, EFFECT)
            elseif now == 'cooldown' then
                cast:SetSwipeColor(0, 0, 0, 0.7)
                cast:SetCooldown(GetTime() - e, COOLDOWN)
            else
                cast:Clear()
            end
            if push then push:SetShown(now == 'hold') end
        end
        castText:SetText(now == 'effect' and math.ceil(EFFECT - e) or now == 'cooldown' and math.ceil(COOLDOWN - e) or '')
        if corner then corner:SetText(now == 'effect' and math.ceil(COOLDOWN - e) or '') end
    end
    Update(0)
    c:Animate(function(_, dt) Update(dt) end)
    local barTop, barLeft, barWidth = top + size + 16, left + 30, #icons * size + (#icons - 1) * gap - 30
    Icon(c, 'cdmBarIcon', 'Spell_Holy_WordFortitude', left, barTop, 20)
    if skin then
        c:Bar('cdmBar', barLeft, barTop, barWidth, 19, 0.6, (ns.CooldownManager and ns.CooldownManager.Color and ns.CooldownManager.Color('bar') or { 1, 0.5, 0.25 }), Get('unitframes.units.player.texture'))
        c:Box('cdmBarEdge', barLeft - 3, barTop - 3, barWidth + 6, 25, 'FlareUI Thin', 0)
        c:Box('cdmBarIconEdge', left - 3, barTop - 3, 26, 26, 'FlareUI Thin', 0)
    else
        c:Bar('cdmBar', barLeft, barTop, barWidth, 19, 0.6, { 0.9, 0.6, 0.1 }, 'Blizzard')
    end
    local font = Sized('cooldownmanager.barFont', 11)
    c:Text('cdmBarName', L["Spell"], barLeft + 5, barTop + 4, barWidth - 10, font)
    c:Text('cdmBarTime', '8', barLeft + 5, barTop + 4, barWidth - 10, font):SetJustifyH('RIGHT')
    c.used = barTop + 32
end


function R.lootFeed(c, spec)
    Heading(c,L["Loot Feed"])
    if spec.key == 'bl.lootFeed' and not Get('tweaks.lootFeed') then c:Text('feedOff',L["Disabled"],12,90); return end
    local atCursor=Get('tweaks.lootFeedPosition','cursor')=='cursor'
    local x=atCursor and 36 or 12
    if atCursor then c:Texture('feedCursor',P.MEDIA..'Previews\\Cursor.tga',8,98,24,32,true) end
    local entries={}
    local quality=Get('tweaks.lootFeedQuality',0)
    if quality<=1 then entries[#entries+1]={icon='INV_Fabric_Linen_01',r=1,g=1,b=1,owned=14,text='|cffffffff'..L["Linen Cloth"]..' x2|r'} end
    if quality<=2 then entries[#entries+1]={icon='INV_Sword_04',r=0.12,g=1,b=0,text='|cff1eff00'..L["Sword"]..'|r'} end
    if quality>=3 then entries[#entries+1]={icon='INV_Chest_Cloth_25',r=0.64,g=0.21,b=0.93,text='|cffa335ee'..L["Robes of the Archmage"]..'|r'} end
    local itemCount = #entries
    if Get('tweaks.lootFeedMoney',true) then entries[#entries+1]={icon='INV_Misc_Coin_01',r=1,g=0.84,b=0,text='12 |cffffd700'..L["Gold"]..'|r'} end
    -- Show Skill-Ups: the game's own name for Mining
    if Get('tweaks.lootFeedSkills') then entries[#entries+1]={icon='Trade_Mining',r=0.45,g=0.75,b=1,text='|cff73bfff'..((C_Spell.GetSpellName and C_Spell.GetSpellName(2575)) or 'Mining')..' 76|r'} end
    if spec.key == 'bl.lootFeedQuality' then
        -- Reserve the resting height of the longest list across quality choices.
        local maxRows = 2 + #entries - itemCount
        c.used = 65 + maxRows * 28 + 20
    end
    -- the icons' shape and quality border, drawn by the feed's own LF.Shape
    local shape = spec.key == 'bl.lootFeed' and spec.value or (Get('tweaks.lootFeedIcons') == 'round' and 'round' or 'square')
    for i,e in ipairs(entries) do
        local line = c:Object('feedLine'..i, 'Frame')
        line:SetSize(20, 20)
        line:SetPoint('TOPLEFT', x, -(65+i*28))
        if not line.icon then
            line.icon = line:CreateTexture(nil, 'ARTWORK'); line.icon:SetAllPoints()
            line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            line.mask = line:CreateMaskTexture(); line.mask:SetAllPoints(line.icon)
            line.icon:AddMaskTexture(line.mask)
            line.border = line:CreateTexture(nil, 'OVERLAY')
        end
        -- Owned Count: how many are in the bags, after the text in grey, as the feed (LootFeed.lua LF.UpdateOwned)
        local text = e.text
        if e.owned and Get('tweaks.lootFeedOwned', true) then text = text .. ' |cff999999' .. L["(%d in bags)"]:format(e.owned) .. '|r' end
        line.icon:SetTexture('Interface\\Icons\\' .. e.icon)
        if ns.LootFeed and ns.LootFeed.Shape then ns.LootFeed.Shape(line.icon, line.mask, line.border, shape == 'round', 20) end
        line.border:SetVertexColor(e.r, e.g, e.b)
        c:Text('feedText'..i,text,x+25,68+i*28,c.width-x-30,{size=10})
    end
    local elapsed=0
    c:Animate(function(_,dt)
        elapsed=(elapsed+dt)%3
        for i=1,#entries do
            local icon,text=c.objects['feedLine'..i],c.objects['feedText'..i]
            icon:ClearAllPoints(); icon:SetPoint('TOPLEFT',x,-(65+i*28-elapsed*12))
            text:ClearAllPoints(); text:SetPoint('TOPLEFT',x+25,-(68+i*28-elapsed*12))
            local alpha=math.min(1,(3-elapsed)*2); icon:SetAlpha(alpha); text:SetAlpha(alpha)
        end
    end)
end

function R.lootRolls(c, spec)
    Heading(c,L["Loot Rolls"])
    if spec.key == 'bl.lootRolls' and not Get('tweaks.lootRolls') then c:Text('rollsOff',L["Disabled"],12,90); return end
    local x, w = 8, c.width - 16
    local left, right = x + 8, x + w - 8
    local function Line(id, text, tx, ty, width, size)
        local t = c:Text(id, text, tx, ty, width, {size=size})
        t:SetWordWrap(false)
        return t
    end
    local function Mark(choice) return '|A:lootroll-toast-icon-' .. choice .. '-up:11:11|a ' end

    -- the window's own sizes (LootRolls.lua): only the width is the canvas's
    local cy = 64
    local ry = cy + 86
    local STEP = 36
    local box = c:Box('rollsWin', x, 30, w, ry + STEP + 32 + 8 - 30, 'FlareUI Thin', 0)
    if not box.rock then
        box.rock = box:CreateTexture(nil, 'BACKGROUND', nil, 1)
        box.rock:SetPoint('TOPLEFT', 3, -3)
        box.rock:SetPoint('BOTTOMRIGHT', -3, 3)
        box.rock:SetTexture('Interface\\FrameGeneral\\UI-Background-Rock', 'REPEAT', 'REPEAT')
        box.rock:SetHorizTile(true)
        box.rock:SetVertTile(true)
        box.wash = box:CreateTexture(nil, 'BACKGROUND', nil, 2)
        box.wash:SetAllPoints(box.rock)
        -- as the window: the settings window's plain rock, no brown wash (LootRolls.lua Panel)
        box.wash:SetColorTexture(0.05, 0.038, 0.026, 0)
    end
    -- (always full strength: no Background Opacity)
    box.rock:SetAlpha(1)
    box.wash:SetAlpha(1)
    -- on the overlay: the stone would cover a texture of the canvas itself
    local function Button(id, choice, bx, by, size)
        local t = c:Texture(id, nil, bx, by, size, size, true)
        t:SetAtlas('lootroll-toast-icon-' .. choice .. '-up')
        return t
    end
    c:Text('rollsTitle', '|cffcc9957' .. L["Loot Rolls"] .. '|r |cff808080(2)|r', left + 6, 39, w - 50, {size=11})
    local hist = c:Texture('rollsHist', P.MEDIA .. 'Icons\\DMSegments.tga', right - 18, 36, 14, 14, true)
    hist:SetVertexColor(0.61, 0.48, 0.29)
    c:Texture('rollsLine', 'Interface\\Common\\UI-TooltipDivider-Transparent', x + 3, 52, w - 6, 8, true)

    -- a card's or row's box, over the window's stone
    local function ItemBox(id, by, height)
        local f = c:Box(id, left, by, right - left, height, 'FlareUI Thin', 0)
        f:SetBackdropColor(0, 0, 0, 0.3)
        f:SetFrameLevel(box:GetFrameLevel() + 1)
    end
    local il, ir = left + 8, right - 8

    -- a card: a roll still to decide
    ItemBox('rollsCard', cy, 72)
    local it, tx = cy + 8, il + 49
    Icon(c, 'rollsIcon', 'INV_Sword_04', il, it, 40)
    Line('rollsName', '|cff0070dd' .. L["Sample Item"] .. '|r', tx, it + 1, ir - tx - 58, 11)
    Line('rollsMine', '44  |cffb0b0b0' .. (INVTYPE_WEAPON or '') .. '|r', tx, it + 16, ir - tx - 94, 9)
    Line('rollsLead', L["Leading: %s"]:format(Mark('need') .. '|cfff58cbaArvel|r |cffffd100' .. 87 .. '|r'), tx, it + 28, ir - tx - 58, 9)
    Line('rollsCount', '|cff9999993/5|r', ir - 82, it + 16, 24, 9):SetJustifyH('RIGHT')
    Button('rollsBtnpass', 'pass', ir - 21, it + 12, 21)
    Button('rollsBtnneed', 'need', ir - 50, it, 21)
    Button('rollsBtngreed', 'greed', ir - 50, it + 25, 21)
    c:Bar('rollsTimer', il, it + 50, ir - il - 26, 6, 0.7, {1, 0.75, 0.1}, 'FlareUI Dark'):SetFrameLevel(box:GetFrameLevel() + 2)
    Line('rollsTime', '18', ir - 20, it + 48, 20, 9)
    local split = c:Texture('rollsSplit', nil, left, cy + 79, right - left, 1, true)
    local b = ns.BORDER_COLOR
    split:SetColorTexture(b.r, b.g, b.b, 0.35)

    -- the rows: a roll you won (gold), then one you lost (grey, your choice and roll left of the winner)
    local list = {
        { id = 'a', icon = 'INV_Misc_Gem_Emerald_01', name = '|cff1eff00' .. L["Sample Item"] .. '|r', won = true,
          result = Mark('need') .. (UnitName('player') or '') .. ' |cff40ff40' .. 92 .. '|r' },
        { id = 'b', icon = 'INV_Chest_Cloth_25', name = '|cff999999' .. L["Sample Item"] .. '|r', choice = 'greed',
          result = Mark('greed') .. '|cff69ccf0Miri|r |cff40ff40' .. 64 .. '|r', roll = '|cff999999' .. 23 .. '|r' },
    }
    for i, r in ipairs(list) do
        local y = ry + (i - 1) * STEP
        ItemBox('rollsRow' .. r.id, y, 32)
        Icon(c, 'rollsRowIcon' .. r.id, r.icon, left + 6, y + 6, 20):SetDesaturated(not r.won)
        if r.won then
            local gold = c:Texture('rollsRowWon' .. r.id, nil, left + 4, y + 4, right - left - 8, 24, true)
            gold:SetDrawLayer('OVERLAY', -1)
            gold:SetColorTexture(1, 1, 1, 1)
            gold:SetGradient('HORIZONTAL', CreateColor(1, 0.82, 0, 0.28), CreateColor(1, 0.82, 0, 0))
            Line('rollsRowName' .. r.id, r.name, left + 33, y + 11, ir - left - 33 - 100, 9)
        else
            Line('rollsRowName' .. r.id, r.name, left + 33, y + 11, ir - left - 33 - 132, 9)
            Button('rollsRowChoice' .. r.id, r.choice, ir - 126, y + 8, 15):SetDesaturated(true)
            Line('rollsRowRoll' .. r.id, r.roll, ir - 109, y + 11, 14, 9)
            local sep = c:Texture('rollsRowSep' .. r.id, nil, ir - 91, y + 9, 1, 14, true)
            sep:SetColorTexture(b.r, b.g, b.b, 0.6)
        end
        Line('rollsRowResult' .. r.id, r.result, ir - 84, y + 11, 66, 9):SetJustifyH('RIGHT')
        local close = c:Texture('rollsRowClose' .. r.id, 'Interface\\Buttons\\UI-StopButton', ir - 13, y + 9, 13, 13, true)
        close:SetDesaturated(true)
        close:SetVertexColor(0.61, 0.48, 0.29)
    end

    local elapsed = 0
    c:Animate(function(_, dt)
        elapsed = (elapsed + dt) % 12
        local fraction = 1 - elapsed / 12
        local bar = c.objects.rollsTimer
        bar:SetValue(fraction)
        local low = 1 - math.min(1, fraction * 2)
        bar:SetStatusBarColor(1 - 0.1 * low, 0.75 - 0.55 * low, 0.1 + 0.05 * low)
        c.objects.rollsTime:SetText(math.ceil(fraction * 30))
    end)
end

-- The loot window (slimmed as LootWindow.lua): money and item rows in the
-- loot roll window's panel at full strength, the icon edge and marks from the Bags options (Skin Item
-- Slots, Item Level, Junk, BoE, Uncollected), the owned count always, Show Free Bag Slots' footer,
-- Row Order and Growth
function R.lootWindow(c, spec)
    Heading(c,L["Loot Window"])
    -- Loot Window's own choices (Off, Grow Down, Grow Up): the one pointed at
    local growthPick = spec.key == 'bl.lootWindow' and (spec.value == 'down' or spec.value == 'up') and spec.value or nil
    if spec.key == 'bl.lootWindow' and (spec.value == 'off' or (not growthPick and not Get('tweaks.lootWindow'))) then
        c:Text('lootWinOff',L["Disabled"],12,90); return
    end
    local LSM = LibStub('LibSharedMedia-3.0')
    local x, w = 8, c.width - 16
    -- LootWindow.lua's sizes, a little smaller to fit the canvas: header 30, row 41 + 3 gap, icon 31
    local TOP, ROW_H, GAP, ICON, PAD, BOX_PAD = 33, 41, 3, 31, 8, 6
    local wy = 30
    local rowW = w - 2 * PAD
    local bc = ns.BORDER_COLOR

    local function QualityColor(q)
        local r, g, b
        if C_Item and C_Item.GetItemQualityColor then r, g, b = C_Item.GetItemQualityColor(q or 1) end
        return r or 1, g or 1, b or 1
    end

    -- the panel: the thick border a little darker than its bronze, the rock at full strength
    local border = 'FlareUI Thick'
    local rows = {}
    local slotTypes = Enum and Enum.LootSlotType
    local MONEY, ITEM = slotTypes and slotTypes.Money or 'money', slotTypes and slotTypes.Item or 'item'
    do
        rows[1] = { slot = 1, type = MONEY, icon = 'INV_Misc_Coin_01',
            name = (SILVER_AMOUNT or '%d Silver'):format(2) .. ' ' .. (COPPER_AMOUNT or '%d Copper'):format(34) }
        -- (id: the item's own icon, as LootWindow.lua's samples; icon: the file without one)
        rows[2] = { slot = 2, type = ITEM, icon = 'INV_Axe_09', name = L["Barbaric Battle Axe of the Gorilla"], quality = 2, ilvl = 18, boe = true, uncollected = true }
        rows[3] = { slot = 3, type = ITEM, id = 3173, name = L["Bear Meat"], quality = 1, quantity = 4, owned = 4 }
        rows[4] = { slot = 4, type = ITEM, id = 3169, name = L["Large Bear Tooth"], quality = 0, quantity = 4, owned = 4, junk = true }
    end
    -- the footer takes a row's room on the column's canvas: the fixed money row, the one that shows
    -- no option (the Live Preview has room)
    local foot = Get('tweaks.lootWindowFreeSlots') and 26 or 0
    if foot > 0 then table.remove(rows, 1) end
    -- Growth's own picture: a short loot, so the edge the window stays on shows
    if growthPick then for i = #rows, 3, -1 do rows[i] = nil end end
    -- Row Order Bottom to Top: the first row at the bottom
    if Get('tweaks.lootWindowOrder') == 'bottom' then
        for i = 1, math.floor(#rows / 2) do rows[i], rows[#rows - i + 1] = rows[#rows - i + 1], rows[i] end
    end

    local height = TOP + #rows * ROW_H + (#rows - 1) * GAP + foot + PAD
    -- Growth Up: the window stands on the bottom of the picture, room above it to grow
    if (growthPick or Get('tweaks.lootWindowGrowth')) == 'up' then wy = math.max(wy, c.height - height - 8) end
    local box = c:Box('lootWinPanel', x, wy, w, height, border, 0)
    box:SetBackdropBorderColor(bc.r * 0.75, bc.g * 0.75, bc.b * 0.75, bc.a)
    if not box.rock then
        box.rock = box:CreateTexture(nil, 'BACKGROUND', nil, 1)
        box.rock:SetPoint('TOPLEFT', 3, -3)
        box.rock:SetPoint('BOTTOMRIGHT', -3, 3)
        box.rock:SetTexture('Interface\\FrameGeneral\\UI-Background-Rock', 'REPEAT', 'REPEAT')
        box.rock:SetHorizTile(true)
        box.rock:SetVertTile(true)
        box.shade = box:CreateTexture(nil, 'BACKGROUND', nil, 3)
        box.shade:SetAllPoints(box.rock)
        box.shade:SetColorTexture(1, 1, 1)
        box.shade:SetGradient('VERTICAL', CreateColor(0, 0, 0, 0.45), CreateColor(0, 0, 0, 0))
    end

    c:Text('lootWinTitle', '|cffcc9957' .. L["Loot"] .. '|r', x + 17, wy + 9, w - 60, {size=11}):SetWordWrap(false)
    c:Texture('lootWinClose', nil, x + w - 32.5, wy + 4, 22, 22, true):SetAtlas('RedButton-Exit')
    c:Texture('lootWinLine', 'Interface\\Common\\UI-TooltipDivider-Transparent', x + 3, wy + 24, w - 6, 8, true)

    -- (the Bags tab's switches, as the window reads them)
    local thick = Get('tweaks.bagThickBorders') and true or false
    local edgeDef = thick and { 'FlareUI Thick', 16, 2 } or { 'FlareUI Thin', 8, 3 }
    local rarity = Get('tweaks.bagRarity') ~= false
    local showIlvl, showJunk = Get('tweaks.bagItemLevel'), Get('tweaks.bagJunkIcon')
    local showBoE, showEye = Get('tweaks.bagBoE'), Get('tweaks.bagUncollected')
    local function MarkAtlas(t, name, size)
        if C_Texture.GetAtlasInfo(name) then t:SetAtlas(name, not size); if size then t:SetSize(size, size) end end
    end

    for i, r in ipairs(rows) do
        local isMoney = r.type == MONEY
        local ry = wy + TOP + (i - 1) * (ROW_H + GAP)
        local rx = x + PAD
        local qr, qg, qb = QualityColor(r.quality)
        local rowBox = c:Box('lootWinRow' .. i, rx, ry, rowW, ROW_H, 'FlareUI Thin', 0)
        rowBox:SetBackdropColor(0, 0, 0, 0.3)
        rowBox:SetFrameLevel(box:GetFrameLevel() + 1)
        rowBox:SetBackdropBorderColor(bc.r, bc.g, bc.b, bc.a)

        local ix, iy = rx + BOX_PAD, ry + (ROW_H - ICON) / 2
        c:Texture('lootWinBlack' .. i, nil, ix - 1, iy - 1, ICON + 2, ICON + 2, true):SetColorTexture(0, 0, 0, 1)
        local iconTex = Icon(c, 'lootWinIcon' .. i, r.icon or 'INV_Misc_QuestionMark', ix, iy, ICON)
        -- (texture: a rolled row's own, as LW.ReadSlots')
        local itemIcon = r.texture or r.id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(r.id)
        if itemIcon then iconTex:SetTexture(itemIcon) end
        local er, eg, eb = qr, qg, qb
        if isMoney or not rarity then er, eg, eb = bc.r, bc.g, bc.b end
        local edge = c:Box('lootWinEdge' .. i, ix - edgeDef[3], iy - edgeDef[3], ICON + 2 * edgeDef[3], ICON + 2 * edgeDef[3], edgeDef[1], 0)
        edge:SetBackdrop({ edgeFile = LSM:Fetch('border', edgeDef[1]), edgeSize = edgeDef[2] })
        edge:SetBackdropBorderColor(er, eg, eb, 1)
        edge:SetFrameLevel(c.overlay:GetFrameLevel() + 1)

        -- the marks on the icon, above its edge as on the bags
        local marks = c:Object('lootWinMarks' .. i, 'Frame')
        marks:SetPoint('TOPLEFT', ix, -iy)
        marks:SetSize(ICON, ICON)
        marks:SetFrameLevel(c.overlay:GetFrameLevel() + 3)
        if not marks.junk then
            marks.junk = marks:CreateTexture(nil, 'OVERLAY', nil, 7)
            marks.junk:SetPoint('TOPLEFT', 1, 0)
            MarkAtlas(marks.junk, 'bags-junkcoin')
            marks.boe = marks:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall')
            marks.boe:SetPoint('TOPLEFT', 2, -2)
            marks.boe:SetText(L["BoE"])
            marks.boe:SetTextColor(0.12, 1, 0.12)
            marks.ilvl = marks:CreateFontString(nil, 'OVERLAY', 'NumberFontNormalSmall')
            marks.ilvl:SetPoint('BOTTOMLEFT', 2, 2)
            marks.eye = marks:CreateTexture(nil, 'OVERLAY', nil, 7)
            marks.eye:SetPoint('TOPRIGHT', -1, -1)
            MarkAtlas(marks.eye, 'transmog-icon-hidden', 12)
            marks.count = marks:CreateFontString(nil, 'OVERLAY', 'NumberFontNormal')
            marks.count:SetPoint('BOTTOMRIGHT', -2, 2)
        end
        marks.junk:SetShown(showJunk and r.junk or false)
        marks.boe:SetShown(showBoE and r.boe or false)
        marks.eye:SetShown(showEye and r.uncollected or false)
        marks.count:SetShown(r.quantity and r.quantity > 1 or false)
        marks.count:SetText(r.quantity or '')
        if showIlvl and ns.Bags and ns.Bags.StyleIconText then ns.Bags.StyleIconText(marks.ilvl, Get('tweaks.bagItemLevelFont')) end
        if showBoE and ns.Bags and ns.Bags.StyleBoE then ns.Bags.StyleBoE(marks.boe, { bagItemLevelFont = Get('tweaks.bagItemLevelFont') }) end
        marks.ilvl:SetShown(showIlvl and r.ilvl and true or false)
        marks.ilvl:SetText(r.ilvl or '')
        marks.ilvl:SetTextColor(qr, qg, qb)

        local nx = ix + ICON + 8
        local name = c:Text('lootWinName' .. i, r.name, nx, ry + (ROW_H - 11) / 2, rx + rowW - BOX_PAD - 2 - nx, {size=10})
        -- up to two lines, centred on the row, as the window's names
        name:ClearAllPoints()
        name:SetPoint('LEFT', c.overlay, 'TOPLEFT', nx, -(ry + ROW_H / 2))
        if name.SetMaxLines then name:SetMaxLines(2) end
        name:SetTextColor(qr, qg, qb)
        -- the owned count, as the window's grey suffix (LootWindow.lua LW.NameWithCount)
        if r.owned and r.owned > 0 then name:SetText(r.name .. ' |cff999999(' .. r.owned .. ')|r') end
    end
    if foot > 0 then
        local fy = wy + height - PAD - 22   -- the footer's 22 px row, as LootWindow.lua's
        c:Text('lootWinFree', '17', x + w - PAD - 30, fy + 5, 24, { size = 10 }):SetJustifyH('RIGHT')
        c:Texture('lootWinBag', 'Interface\\Buttons\\Button-Backpack-Up', x + w - PAD - 50, fy + 3, 16, 16, true)
    end
    c.used = wy + height
end

--------------------------------------------------
-- MODULES' OWN SAMPLES
-- A module draws its own sample (M.CreateSample(parent, kind) / M.DrawSample(f, kind)), as the unit frames,
-- bars and action buttons do.
--------------------------------------------------
local function ModuleSample(c, mod, kind, spec)
    local M = ns[mod]
    if not (M and M.CreateSample and M.DrawSample) then return nil end
    return Sample(c, mod .. ':' .. kind, function(parent) return M.CreateSample(parent, kind) end,
        function(f) return M.DrawSample(f, kind, spec) end, 4)
end

function R.minimapDrawer(c, spec)
    ModuleSample(c, 'Minimap', 'drawer', spec)
end

local ITEM_TOOLTIP = { ['tt.shortItemStats'] = true, ['tt.ids'] = true, ['tt.itemLevel'] = true }
local THREAT_KEYS = { ['dm.threatValue'] = true, ['dm.pullWarning'] = true, ['dm.tankLead'] = true, ['dm.threatOverview'] = true }
local OWN = {
    tooltip = { 'Tooltips', function(spec) return spec.key == 'tt.compareShift' and 'compare' or spec.key == 'tt.shortItemStats' and (spec.value == 'damage' or spec.value == 'power') and 'healing'
        or ITEM_TOOLTIP[spec.key] and 'item' or 'unit' end },
    reminders = { 'BuffReminders', function() return 'reminders' end },
    radial = { 'RadialMenu', function() return 'radial' end },
    bags = { 'Bags', function() return 'bags' end },
    tracker = { 'ObjectiveTracker', function(spec) return spec.key == 'qt.minimizeButton' and 'header' or 'full' end },
    chat = { 'Chat', function() return 'chat' end },
    meter = { 'DamageMeter', function(spec) return THREAT_KEYS[spec.key] and 'threat' or 'damage' end },
    -- a style card shows its own style (which may not be the one in use)
    minimap = { 'Minimap', function(spec, c)
        if c.isStyleCard or c.height < 120 then
            local v = spec.value
            if v == 'round' then return 'round' end
            -- the Square card shows the square map in the Border in use
            return Get('minimap.squareHeader', 'headerless') == 'art' and 'bordered' or 'headerless'
        end
        return spec.key == 'mm.microMenu' and 'menu' or 'map'
    end },
}
for kind, own in pairs(OWN) do
    R[kind] = function(c, spec) ModuleSample(c, own[1], own[2](spec, c)) end
end
