local _, ns = ...
local P, S, L = ns.SettingsPreview, ns.Settings, ns.L
local R = P.renderers
local aliases = { ['ch.channelNames'] = 'chat.channelNames', ['tt.ids'] = 'tooltips.showItemID', ['tt.showWorld'] = 'tooltips.visibility.worldUnits' }
local function Get(path, default)
    local spec = P.activeSpec
    if spec and spec.value ~= nil then
        if spec.key == 'tt.healthBar' and path == 'tooltips.hideHealthBar' then return spec.value == 'off' end
        if spec.key == 'mm.barBelow' and path == 'minimap.infoBarBelow' then return spec.value == 'below' end
        if spec.key == 'dm.chatTab' and path == 'damagemeter.chatTab' then return spec.value ~= 'off' end
        if spec.key == 'tt.healthBar' and path == 'tooltips.healthBarPlace' then return tostring(spec.value):find('inside', 1, true) and 'inside' or 'below' end
        if spec.key == 'tt.healthBar' and path == 'tooltips.healthBarNumbers' then return tostring(spec.value):find('numbers', 1, true) ~= nil end
        if spec.key == 'tt.classNames' and path == 'tooltips.nameColor' then return spec.value and 'class' or 'none' end
        if spec.key == 'tt.borders' and path:match('^tooltips.borderBy') then return spec.value end
        if spec.key == 'ab.xpQuest' then
            if path == 'actionbars.xpbar.questXP' then return spec.value ~= 'off' end
            if path == 'actionbars.xpbar.questXPMode' then return spec.value end
        end
    end
    if spec and spec.value ~= nil and (spec.path or aliases[spec.key]) == path then return spec.value end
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
local function Atlas(c, id, name, x, y, w, h)
    local t = c:Texture(id, nil, x, y, w, h)
    if C_Texture.GetAtlasInfo(name) then t:SetAtlas(name) end
    return t
end

local function Round(c, id, texture)
    c.masks = c.masks or {}
    if not c.masks[id] then
        local mask = c.frame:CreateMaskTexture()
        mask:SetTexture('Interface\\CHARACTERFRAME\\TempPortraitAlphaMask', 'CLAMPTOBLACKADDITIVE', 'CLAMPTOBLACKADDITIVE')
        texture:AddMaskTexture(mask)
        c.masks[id] = mask
    end
    c.masks[id]:ClearAllPoints(); c.masks[id]:SetAllPoints(texture)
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

-- Build at the real map's size, then scale the entire specimen including border pieces.
-- Only terrain comes from the shipped sample; no captured frame, coordinates or buttons are used.
function R.minimap(outer, spec)
    if not outer.mapCanvas then
        outer.mapCanvas = P.Create(outer.frame, 280, 280)
        outer.objects.mapCanvasFrame = outer.mapCanvas.frame
    end
    local c = outer.mapCanvas
    c:Reset(); c.frame:Show()
    local card = outer.isStyleCard or outer.height < 120
    local scale = math.min((outer.width - 12) / 280, (outer.height - (card and 4 or 36)) / 280)
    c.frame:SetScale(scale); c.frame:ClearAllPoints()
    c.frame:SetPoint('TOPLEFT', outer.frame, 'TOPLEFT', (outer.width - 280 * scale) / (2 * scale), 0)
    -- Square or Round (the style cards), and the square map's Border: Header is the title-bar look
    local border = spec.key == 'mm.squareBorder' and spec.value
        or (Get('minimap.squareHeader', 'headerless') == 'art' and 'header' or Get('minimap.squareBorder', 'bronze'))
    local round = (spec.key == 'mm.style' and spec.value or Get('minimap.style', 'square')) == 'round'
    local look = round and 'round' or (border == 'header' and 'bordered' or 'headerless')
    local style = look == 'round' and 'round' or 'square'
    local size, x, y = 244, 18, 18
    local terrain = c:Texture(style == 'round' and 'roundTerrain' or 'squareTerrain', P.MEDIA .. 'Art\\Tour\\Minimap.png', x, y, size, size)
    terrain:SetDrawLayer('BACKGROUND')
    terrain:SetTexCoord(35 / 512, 247 / 512, 35 / 512, 247 / 512)
    if look == 'bordered' then
        -- the frame's title bar over the map, the zone and clock in it
        c:Box('mapBorder', x - 4, y - 4, size + 8, size + 8, 'FlareUI Frames', 0)
        c:Box('mapHeader', x - 2, y - 2, size + 4, 29, 'FlareUI Frames', 1)
    elseif style == 'square' then
        -- the square map's Border: the bronze drawn as FlareUI Frames here, or FlareUI Thick / Thin
        -- (a Shared Media border: its own name)
        local edge = ({ thick = 'FlareUI Thick', thin = 'FlareUI Thin' })[border]
            or (border ~= 'bronze' and border ~= 'header' and border) or 'FlareUI Frames'
        c:Box('mapBorder', x - 4, y - 4, size + 8, size + 8, edge, 0)
        c:Box('mapHeader', x + 2, y + 2, size - 4, 25, 'FlareUI Thin', 0.9)
    else
        Round(c, 'mapTerrain', terrain)
        local ring = c:Texture('mapRing', P.MEDIA .. 'Previews\\Ring.tga', x - 4, y - 4, size + 8, size + 8, true)
        Round(c, 'mapRim', ring)
    end
    local round = style == 'round'
    c:Text('zoneName', L["Deathknell"], round and 76 or x + 12, round and 48 or y + 8, round and 128 or size - 80, { size = 12 })
    c:Text('stats', '17:49', round and 108 or x + size - 60, round and 224 or y + 8, 65, { size = 11 })
    -- Icons live on the overlay frame, above every border/backdrop frame.
    c:Texture('dayNight', P.MEDIA .. 'Previews\\Sun.tga', 10, 237, 32, 32, true)
    if spec.key == 'mm.bagHover' and not card then c:Texture('drawerPointer',P.MEDIA..'Previews\\Cursor.tga',20,243,24,32,true) end
    if Get('minimap.buttonBag') and not card and (spec.key == 'mm.bagAddons' or (spec.key == 'mm.bagHover' and Get('minimap.bagHover'))) then
        local drawer = c:Box('drawer', 46, 232, 111, 35, 'FlareUI Thin', 0.95)
        drawer:SetFrameLevel(c.overlay:GetFrameLevel() + 1)
        for i, name in ipairs({ 'INV_Misc_Bag_08', 'INV_Misc_Book_09', 'INV_Misc_Map_01' }) do
            local icon = c:Texture('mapButton' .. i, 'Interface\\Icons\\' .. name, 52 + (i - 1) * 35, 237, 25, 25, true)
            icon:SetParent(drawer)
            icon:ClearAllPoints()
            icon:SetPoint('TOPLEFT', c.frame, 'TOPLEFT', 52 + (i - 1) * 35, -237)
            icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
        end
    end
    if spec.key == 'mm.clockStats' and not card then
        c:Box('clockTooltip', 72, 56, 180, Get('minimap.clockStats') and 92 or 30, 'FlareUI Thin', 0.95)
        c:Text('clockTime', '17:49', 82, 64, 160)
        if Get('minimap.clockStats') then
            c:Text('clockFPS', L["Framerate"] .. ': 60 fps', 82, 84, 160, { size = 10 })
            c:Text('clockHome', L["Latency (Home)"] .. ': 32 ms', 82, 103, 160, { size = 10 })
            c:Text('clockWorld', L["Latency (World)"] .. ': 36 ms', 82, 122, 160, { size = 10 })
        end
    end
    if spec.key == 'mm.microMenu' and Get('minimap.microMenu') then
        c:Box('microPanel', x + 45, y + 65, 154, 72, 'FlareUI Frames', 0.95)
        c:Text('microText', L["Character"] .. '\n' .. L["Spellbook"] .. '\n' .. L["Game Menu"], x + 54, y + 74, 130, { size = 12 })
    end
    -- the Info Bar: Left, Centre and Right cells over the map's bottom edge, or under the map
    -- (Below the Map); the round map keeps the Centre cell alone, inside the circle, unless below it.
    -- Show Box puts the plate behind them.
    if not card then
        local SAMPLE = { gold = '|cffffd56b128g|r', bags = '42/80', durability = '92%', fps = '60 fps', latency = '32 ms',
                         coords = '45.3, 62.1', coordsSimple = '45, 62', xp = '62%' }
        local below = Get('minimap.infoBarBelow')
        local cells = {}
        for _, side in ipairs({ 'left', 'center', 'right' }) do
            local v = Get('minimap.infoBar.' .. side, 'none')
            if round and not below and side ~= 'center' then v = 'none' end
            cells[side] = SAMPLE[v]
        end
        local barRow = spec.key and spec.key:find('^mm%.bar')
        if cells.left or cells.center or cells.right or barRow then
            local bw = round and not below and 120 or size - 8
            local bx = x + (size - bw) / 2
            local by = below and y + size + 2 or (round and y + size - 52 or y + size - 22)
            if Get('minimap.infoBarBox', true) ~= false then
                -- under a Shared Media map border, a box in that border (Minimap.lua Bar.Boxes)
                local shared = look == 'headerless' and border ~= 'bronze' and border ~= 'thick' and border ~= 'thin' and border
                local plate = c:Box('infoBar', bx, by, bw, 18, shared or 'FlareUI Thin', shared and 1 or 0.85)
                plate:SetFrameLevel(c.overlay:GetFrameLevel() + 1)
            end
            local function Cell(id, value, cx, justify, w)
                if not value then return end
                local t = c:Text(id, value, cx, by + 4, w or (bw / 3 - 6), { size = 10 })
                t:SetJustifyH(justify)
                t:SetWordWrap(false)
            end
            Cell('infoLeft', cells.left, bx + 5, 'LEFT')
            -- (the round map's lone Centre cell takes the whole plate)
            if round and not below then Cell('infoCenter', cells.center, bx + 3, 'CENTER', bw - 6)
            else Cell('infoCenter', cells.center, bx + bw / 3 + 3, 'CENTER') end
            Cell('infoRight', cells.right, bx + 2 * bw / 3 + 1, 'RIGHT')
        end
    end
    if not card then Note(outer) end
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

-- a toggle dropdown's picks, also while one is hovered: the hovered row's value, else read()
local function Picks(spec, key, read)
    if spec.key == key and type(spec.value) == 'string' then
        local on = {}
        for token in spec.value:gmatch('[^,]+') do on[token] = true end
        return on
    end
    return read()
end

function R.chat(c, spec)
    local top, height = 43, 125
    -- Frame Style: FlareUI takes the tracker's look (FlareUI Thick, Blizzard's title strip behind the
    -- tabs, a line along the bottom); Modern a plain frame with the chosen border
    local flare = Get('chat.frameStyle', 'modern') == 'flareui'
    c:Box('chatBox', 4, top, c.width - 8, height, flare and 'FlareUI Thick' or Get('chat.borderTexture'), Get('chat.opacity', 0.75))
    if flare then
        local OTC = ns.ObjectiveTracker and ns.ObjectiveTracker.C
        local strip = Atlas(c, 'chatStrip', OTC and OTC.ART_TITLE or 'ui-questtracker-primary-objective-header', 12, top + 4, c.width - 24, 24)
        strip:SetDrawLayer('BACKGROUND', 2)
        c:Texture('chatFoot', 'Interface\\Common\\UI-TooltipDivider-Transparent', 12, top + height - 10, c.width - 24, 8, true)
    end
    c:Text('chatTab', L["General"], 12, top + 8, c.width - 24, Font('chat.tabFont'))
    -- Tab Glow: a second tab lit by a guild line while you read General (any pick lights it)
    local glow = Picks(spec, 'ch.unreadGlow', function()
        local on = {}
        for token in tostring(Get('chat.unreadGlow', 'none')):gmatch('[^,]+') do on[token] = true end
        return on
    end)
    glow.none = nil
    if next(glow) and spec.key ~= 'ch.combatLog' then
        local tab = c:Text('chatTab2', L["Guild"], 85, top + 8, 80, Font('chat.tabFont'))
        tab:SetWordWrap(false)
        local lit = c:Texture('chatTabGlow', ns.Chat and ns.Chat.UNREAD_GLOW or 'Interface\\ChatFrame\\ChatFrameTab-NewMessage', 79, top + 6, 54, 18)
        lit:SetBlendMode('ADD')
        lit:SetVertexColor(0.25, 1, 0.25, 0.8)
    end
    local icons = Picks(spec, 'ch.icons', function()
        return { linkIcons = Get('chat.linkIcons'), raceIcons = Get('chat.raceIcons'), classIcons = Get('chat.classIcons') }
    end)
    -- Better Timestamps: a blue <12:30> before the line (Chat.lua TIMESTAMP_COLOR)
    local stamp = Get('chat.betterTimestamps') and '|cff00b2ff<12:30>|r ' or ''
    local channelMode = Get('chat.channelNames', Get('chat.shortChannels') and 'number' or 'full')
    local channel = channelMode == 'number' and '[2] ' or channelMode == 'short' and '[2. Trade] ' or '[2. Trade - City] '
    -- Names: Better Player Names, Better NPC Names and Level Before Names, also while one is hovered
    local names = Picks(spec, 'ch.names', function()
        return { player = Get('chat.formatPlayer'), npc = Get('chat.formatNPC'), level = Get('chat.showLevel') }
    end)
    local name = names.player and '[|cff69ccf0Flareui|r]' or '[Flareui-Realm]'
    if names.level then name = '(60) ' .. name end
    local spacing = math.max(Get('chat.increaseLineHeight') and 24 or 19, (Font('chat.chatFont').size or 12) + 4)
    local sampleName = name
    if icons.classIcons then sampleName = '|TInterface\\Icons\\ClassIcon_Mage:12|t ' .. sampleName end
    if icons.raceIcons then sampleName = '|TInterface\\CHARACTERFRAME\\TEMPORARYPORTRAIT-MALE-SCOURGE:12|t ' .. sampleName end
    local colon = ' '
    -- Better NPC Names: an orange [Innkeeper] (Chat.lua NPC_COLOR) instead of "Innkeeper says:"
    local npc = names.npc and '|cffffb033[' .. L["Innkeeper"] .. ']|r |cffffd100' or '|cffffd100' .. L["Innkeeper says: "]
    for i, line in ipairs({ stamp .. '|cff40ff40' .. channel .. sampleName .. colon .. L["Ready?"] .. '|r',
        stamp .. '|cff40ff40' .. channel .. '[Aeloria]: ' .. L["Ready!"] .. '|r',
        npc .. L["Welcome!"] .. '|r' }) do
        if i * spacing <= height - 54 then
            local t = c:Text('chatLine' .. i, line, 12, top + 30 + (i - 1) * spacing, c.width - 24, Font('chat.chatFont'))
            t:SetWordWrap(false)
        end
    end
    if spec.key == 'ch.icons' and c.objects.chatLine2 then c.objects.chatLine2:SetText((icons.linkIcons and '|TInterface\\Icons\\Spell_Frost_FrostBolt02:12|t ' or '') .. '|cff71d5ff[' .. L["Frostbolt"] .. ']|r') end
    if spec.key == 'ch.whisperMarkers' then c.objects.chatLine1:SetText((Get('chat.whisperMarkers') and '|cff40ff40> |r' or '') .. '|cffff80ff[Aeloria]: ' .. L["Ready?"] .. '|r') end
    local position = Get('chat.editBoxPosition', 'inside')
    local editY = position == 'above' and top - 27 or position == 'below' and top + height + 4 or top + height - 24
    -- Edit Box Style: FlareUI is Blizzard's own box (its three-part art); Modern a dark box with the
    -- Edit Box Border (none, thin or thick; the chat's when never set: Chat.EditBoxBorder)
    if Get('chat.editBoxStyle', 'modern') == 'flareui' then
        c:Box('editBox', 8, editY, c.width - 16, 23, 'None', 0)
        local art = 'Interface\\ChatFrame\\UI-ChatInputBorder-'
        c:Texture('editLeft', art .. 'Left2', 4, editY - 4, 32, 32)
        c:Texture('editRight', art .. 'Right2', c.width - 36, editY - 4, 32, 32)
        c:Texture('editMid', art .. 'Mid2', 36, editY - 4, c.width - 72, 32)
    else
        local v = (spec.key == 'ch.editBoxBorder' and spec.value)
            or (ns.Chat and ns.Chat.EditBoxBorder and ns.Chat.EditBoxBorder(S:GetPath('chat'))) or 'thin'
        local file = (v == 'thick' and 'FlareUI Thick') or (v == 'none' and 'None') or 'FlareUI Thin'
        c:Box('editBox', 8, editY, c.width - 16, 23, file, Get('chat.editBoxOpacity', 1))
    end
    c:Text('editText', L["Say:"] .. ' ...', 14, editY + 5, c.width - 28, Font('chat.editBoxFont'))
    c.objects.editText:SetWordWrap(false)
    local buttonX = 12
    -- Header Buttons (one toggle dropdown: social, channels, menu, copy, volume)
    local buttons = Picks(spec, 'ch.headerButtons', function()
        return { social = not Get('chat.socialHide'), channels = not Get('chat.channelHide'),
                 menu = not Get('chat.menuHide'), volume = Get('chat.showVolume') and true or false,
                 copy = Get('chat.copyHeader') and true or false }
    end)
    for i, def in ipairs({ { 'social', 'ChatSocial' }, { 'channels', 'ChatChannels' }, { 'menu', 'ChatOptions' }, { 'copy', 'ChatCopy' }, { 'volume', 'Volume-Speaker-High' } }) do
        if buttons[def[1]] then
            c:Texture('chatHeader' .. i, P.MEDIA .. 'Icons\\' .. def[2], buttonX, 13, 18, 18)
            buttonX = buttonX + 24
        end
    end
    -- Copy Chat Button: the note icon in the window's top right corner (Chat.lua COPY_ICON)
    if Get('chat.copyButton') then
        local copy = c:Texture('copyButton', 'Interface\\Buttons\\UI-GuildButton-PublicNote-Up', c.width - 30, top + 30, 16, 16, true)
        copy:SetAlpha(0.35)
    end
    if not Get('chat.hideCombatLog', false) and spec.key == 'ch.combatLog' then c:Text('combatTab', L["Combat Log"], 85, top + 8, c.width - 97, Font('chat.tabFont')) end
    Note(c)
end

function R.tooltip(c, spec)
    local outer = c
    if not outer.tooltipCanvas then
        outer.tooltipCanvas = P.Create(outer.frame, outer.width, outer.height)
        outer.objects.tooltipCanvasFrame = outer.tooltipCanvas.frame
    end
    c = outer.tooltipCanvas
    c:Reset()
    local scale = spec.key == 'tt.scale' and Get('tooltips.scale', 1) / 1.5 or 1
    c.frame:SetScale(scale)
    c.frame:ClearAllPoints(); c.frame:SetPoint('TOPLEFT', (outer.width - c.width * scale) / 2, 0); c.frame:Show()
    local item = spec.key == 'tt.shortItemStats' or spec.key == 'tt.ids' or spec.key == 'tt.itemLevel' or spec.key == 'tt.compareShift'
    local box = c:Object('tooltip', 'Frame', 'BackdropTemplate')
    box:SetPoint('TOPLEFT', 8, -8); box:SetSize(c.width - 16, 182)
    box:SetBackdrop({ bgFile = 'Interface\\Buttons\\WHITE8X8', edgeFile = 'Interface\\Tooltips\\UI-Tooltip-Border', edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
    box:SetBackdropColor(0.05, 0.04, 0.03, 0.9)
    box:SetBackdropBorderColor(0.8, 0.6, 0.34, 1)
    if Get('tooltips.borderByClass') or Get('tooltips.borderByQuality') then box:SetBackdropBorderColor((item and 0.64 or 0.41) * 0.85, (item and 0.21 or 0.8) * 0.85, (item and 0.93 or 0.94) * 0.85, 1) end
    local layout = NineSliceUtil and NineSliceUtil.GetLayout('TooltipDefaultLayout')
    if layout then
        -- Use the client's tooltip art, as the production tooltip module does. The backdrop above
        -- is only for clients without this layout, not a replacement for their native NineSlice.
        box:SetBackdrop(nil)
        NineSliceUtil.ApplyLayout(box, layout)
        local r, g, b = 0.8, 0.6, 0.34
        if Get(item and 'tooltips.borderByQuality' or 'tooltips.borderByClass') then
            r, g, b = (item and 0.64 or 0.41) * 0.85, (item and 0.21 or 0.8) * 0.85, (item and 0.93 or 0.94) * 0.85
        end
        for _, name in ipairs({ 'TopLeftCorner', 'TopRightCorner', 'BottomLeftCorner', 'BottomRightCorner', 'TopEdge', 'BottomEdge', 'LeftEdge', 'RightEdge' }) do
            if box[name] then box[name]:SetVertexColor(r, g, b, 1) end
        end
        if box.Center then box.Center:SetVertexColor(0.05, 0.04, 0.03, 0.9) end
    end
    c:Text('tooltipTitle', item and '|cffa335ee' .. L["Robes of the Archmage"] .. '|r' or (Get('tooltips.nameColor') == 'class' and '|cff69ccf0Aeloria|r' or 'Aeloria'), 16, 18, c.width - 32, Font('tooltips.titleFont')):SetWordWrap(false)
    local lines = {}
    if item then
        lines = { L["Binds when picked up"], L["Chest"] .. ' ' .. ns.DOT .. ' ' .. L["Cloth"], '96 ' .. L["Armor"],
            Get('tooltips.shortItemStats') and '+12 ' .. L["Intellect"] or L["Increases Intellect by 12."],
            '+10 ' .. L["Stamina"], L["Requires Level 57"], '|cff1eff00' .. L["Increases spell damage by 40."] .. '|r' }
        if Get('tooltips.itemLevel') then lines[#lines + 1] = '|cffffd100' .. (_G.ITEM_LEVEL or 'Item Level %d'):format(76) .. '|r' end
        if Get('tooltips.showItemID') then lines[#lines + 1] = 'ID: 14152' end
    else
        if Get('tooltips.showGuild') then
            lines[#lines + 1] = '<Dawnwatch>' .. (Get('tooltips.showGuildRank') and (' (' .. (_G.GUILD_RANK1_DESC or "Officer") .. ')') or '')
        end
        lines[#lines + 1] = L["Level 60 Mage"]
        -- in the faction's colour, as the tooltip shows it
        if Get('tooltips.showFaction') ~= false then lines[#lines + 1] = '|cffff3333' .. L["Horde"] .. '|r' end
        -- Show PvP: Blizzard's own "PvP" line on a flagged player
        if Get('tooltips.showPvP') ~= false then lines[#lines + 1] = _G.PVP or L["PvP"] end
        if Get('tooltips.showTarget') then lines[#lines + 1] = L["Target"] .. ': Aeloria' end
        if Get('tooltips.showThreat') then lines[#lines + 1] = L["Threat"] .. ': 65%' end
    end
    local font = Font('tooltips.contentFont')
    local displayFont = {}; for k, v in pairs(font) do displayFont[k] = v end
    displayFont.size = math.min(font.size or 12, 116 / math.max(1, #lines))
    local content = c:Text('tooltipText', table.concat(lines, '\n'), 16, 42, c.width - 32, displayFont)
    while content:GetStringHeight() > 124 and displayFont.size > 8 do
        displayFont.size = math.max(8, displayFont.size - 1)
        content = c:Text('tooltipText', table.concat(lines, '\n'), 16, 42, c.width - 32, displayFont)
    end
    local bottom = 48 + math.max(content:GetStringHeight(), #lines * (displayFont.size + 1))
    -- Health Bar: FlareUI Dark in a thin FlareUI border, inside the tooltip's bottom or under it
    local barOn = not item and not Get('tooltips.hideHealthBar')
    local inside = barOn and Get('tooltips.healthBarPlace') == 'inside'
    box:SetHeight(bottom + (inside and 22 or 4))
    if barOn then
        local y = inside and bottom or bottom + 12
        c:Bar('tooltipHealthBack', 15, y, c.width - 30, 10, 1, { 0.04, 0.04, 0.04 })
        c:Bar('tooltipHealth', 15, y, c.width - 30, 10, 0.8, ns.HEALTH_GREEN, 'FlareUI Dark'):SetFrameLevel(c.frame:GetFrameLevel() + 3)
        c:Box('tooltipHealthEdge', 11, y - 4, c.width - 22, 18, 'FlareUI Thin', 0):SetFrameLevel(c.frame:GetFrameLevel() + 4)
        if Get('tooltips.healthBarNumbers') then
            local t = c:Text('tooltipHealthText', '307 / 385', 15, y - 1, c.width - 30, { size = 10, flags = 'OUTLINE' })
            t:SetJustifyH('CENTER')
            t:SetDrawLayer('OVERLAY', 7)
        end
    end
    -- Compare with Shift: the item and the one equipped, side by side, whichever way it is set
    if spec.key == 'tt.compareShift' then
        c.frame:SetScale(0.6)
        c.frame:ClearAllPoints(); c.frame:SetPoint('TOPLEFT', 0, 0)
        local x, w = outer.width * 0.6 - 2, outer.width * 0.4 - 4
        local box2 = outer:Object('comparison', 'Frame', 'BackdropTemplate')
        box2:SetPoint('TOPLEFT', x, -5); box2:SetSize(w, 70)
        box2:SetFrameLevel(outer.frame:GetFrameLevel() + 5)
        local layout = NineSliceUtil and NineSliceUtil.GetLayout('TooltipDefaultLayout')
        if layout then
            NineSliceUtil.ApplyLayout(box2, layout)
            for _, name in ipairs({ 'TopLeftCorner', 'TopRightCorner', 'BottomLeftCorner', 'BottomRightCorner', 'TopEdge', 'BottomEdge', 'LeftEdge', 'RightEdge' }) do
                if box2[name] then box2[name]:SetVertexColor(0.8, 0.6, 0.34, 1) end
            end
            if box2.Center then box2.Center:SetVertexColor(0.05, 0.04, 0.03, 0.9) end
        end
        outer:Text('comparisonText', '|cff999999' .. L["Equipped"] .. '|r\n|cff1eff00' .. L["Cloth"] .. '|r\n+8 ' .. L["Intellect"], x + 7, 12, w - 14, { size = 9 })
    end
    Note(outer)
end

-- the tracker's colours in a Colour Scheme (ObjectiveTracker.lua OT.ApplyColorScheme): Blizzard's,
-- or FlareUI's (light bronze headings and titles, every other colour softer)
local function TrackerColors(scheme)
    local OT = ns.ObjectiveTracker
    local out = {}
    for _, key in ipairs({ 'HEADING', 'ZONE', 'TITLE', 'TITLE_DONE', 'TITLE_FOCUS', 'OBJECTIVE', 'OBJECTIVE_DONE' }) do
        local from = OT.blizzColors and OT.blizzColors[key] or OT.SampleColors[key] or { 1, 1, 1 }
        local r, g, b = from[1], from[2], from[3]
        if scheme == 'flareui' then
            local bronze = OT.SCHEME_BRONZE and OT.SCHEME_BRONZE[key] and ns.PALETTE and ns.PALETTE[OT.SCHEME_BRONZE[key]]
            if bronze then r, g, b = bronze[1], bronze[2], bronze[3] elseif ns.SoftColor then r, g, b = ns.SoftColor(r, g, b) end
        end
        out[key] = { r, g, b }
    end
    return out
end
-- the header buttons shown (Header Buttons, also a hovered pick): filter, sort, accept, turnin
local function TrackerButtons(spec)
    if spec.key == 'qt.headerButtons' and type(spec.value) == 'string' then
        local on = {}
        for token in spec.value:gmatch('[^,]+') do on[token] = true end
        return on
    end
    return { filter = Get('objectivetracker.headerFilter', true) ~= false, sort = Get('objectivetracker.headerSort', true) ~= false,
             accept = Get('objectivetracker.autoAcceptButton') and true or false, turnin = Get('objectivetracker.autoTurnInButton') and true or false }
end

function R.tracker(c, spec)
    local style = Get('objectivetracker.frameStyle') or 'flareui'
    local scheme = style == 'blizzard' and 'blizzard'
        or (spec.key == 'qt.colorScheme' and spec.value) or Get('objectivetracker.colorScheme') or 'flareui'
    local colors = TrackerColors(scheme)
    local border = (style == 'blizzard' and 'None') or (style == 'flareui' and 'FlareUI Frames') or Get('objectivetracker.borderTexture')
    c:Box('trackerBox', 4, 12, c.width - 8, 184, border, style == 'blizzard' and 0 or Get('objectivetracker.opacity', 0.75))
    c:Text('trackerTitle', L["Quests"] .. ' (2)', 12, 22, c.width - 24, Font('objectivetracker.headerFont')):SetTextColor(unpack(colors.HEADING))
    -- the header buttons, right to left as the tracker has them: the fold arrow, sort, filter,
    -- then "?" and "!"; bronze or Blizzard's gold by the scheme (OT.IconColors)
    do
        local soft = scheme == 'flareui'
        local h = colors.HEADING
        local rest = soft and { 0.50, 0.38, 0.21 } or { h[1] * 0.75, h[2] * 0.75, h[3] * 0.75 }
        local on, x, size = TrackerButtons(spec), c.width - 26, 13
        local arrow = c:Texture('trackerFold', nil, x, 23, size, size, true)
        if C_Texture.GetAtlasInfo('ui-questtrackerbutton-secondary-collapse') then arrow:SetAtlas('ui-questtrackerbutton-secondary-collapse') end
        arrow:SetDesaturated(soft)
        if soft then arrow:SetVertexColor(h[1], h[2], h[3], 1) end
        for _, b in ipairs({ { 'sort', 'QTSort' }, { 'filter', 'QTFilter' }, { 'turnin', 'QTQuestion' }, { 'accept', 'QTExclaim' } }) do
            if on[b[1]] then
                x = x - size - 4
                local icon = c:Texture('trackerBtn_' .. b[1], P.MEDIA .. 'Icons\\' .. b[2] .. '.tga', x, 23, size, size, true)
                icon:SetVertexColor(rest[1], rest[2], rest[3], 1)
            end
        end
        c.objects.trackerTitle:SetWidth(math.max(40, x - 16))
    end
    -- the scroll bar: a dark bronze thumb in the right margin, unless Hide Scroll Bar (or Blizzard style)
    if style ~= 'blizzard' and not Get('objectivetracker.hideScrollBar') then
        c:Texture('trackerScroll', nil, c.width - 9, 52, 2, 70, true):SetColorTexture(0.32, 0.24, 0.13, 1)
    end
    if spec.key == 'qt.minimizeButton' then
        c.objects.trackerBox:SetHeight(35)
        c.objects.trackerTitle:SetText(Get('objectivetracker.minimizeStyle') == 'button' and '+' or L["Quests"])
        Note(c, L["Minimized appearance"]); return
    end
    local y = 48
    if Get('objectivetracker.zoneHeaders') then c:Text('zone', L["Elwynn Forest"], 12, y, c.width - 24):SetTextColor(unpack(colors.ZONE)); y = y + 22 end
    for i, title in ipairs({ L["A Threat Within"], L["Kobold Camp Cleanup"] }) do
        local text = (Get('objectivetracker.hideLevel') and '' or '[5] ') .. title .. (Get('objectivetracker.showTags') and ' [G]' or '')
        -- the first quest is finished: Show Complete Tag adds the green "(Complete)"
        if i == 1 then
            local tc = colors.TITLE_DONE
            text = text .. (' |cff%02x%02x%02x'):format(tc[1] * 255, tc[2] * 255, tc[3] * 255) .. L["(Complete)"] .. '|r'
        end
        local indent, right = 12, 12
        -- the voice button at the title's right end, as the tracker draws it (box, then Play inside)
        if Get('objectivetracker.playButtons') then
            local art, size = ns.ObjectiveTracker.VoiceArt, 12
            local x = c.width - right - size
            local box = c:Texture('questVoice' .. i, art.BOX_FILE, x, y + 1, size, size, true)
            if C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(art.BOX) then box:SetAtlas(art.BOX) end
            box:SetDrawLayer('OVERLAY', 1)
            local play = art.play
            local h = math.floor(size * art.GLYPH + 0.5)
            local w = math.floor(h * (play.wide or 1) + 0.5)
            local glyph = c:Texture('questVoiceGlyph' .. i, play.file, x + (size - w) / 2, y + 1 + (size - h) / 2, w, h, true)
            glyph:SetTexCoord(unpack(play.coords))
            glyph:SetDrawLayer('OVERLAY', 2)
            glyph:SetAlpha(art.DIM)
            right = right + size + art.GAP
        end
        local t = c:Text('quest' .. i, text, indent, y, c.width - indent - right, Font('objectivetracker.titleFont'))
        -- the first sample is the focused quest: blue only with no Quest Icon or Focus Button
        local focusBlue = i == 1 and not (Get('objectivetracker.questIcons') or Get('objectivetracker.focusButtons'))
        t:SetTextColor(unpack(focusBlue and colors.TITLE_FOCUS or Get('objectivetracker.colorNames') and {1,0.5,0.25} or colors.TITLE))
        t:SetWordWrap(true); t:SetMaxLines(2)
        local h = math.max(18, t:GetStringHeight())
        if y + h + (Font('objectivetracker.objectiveFont').size or 12) > 190 then t:Hide(); break end
        c:Text('objective' .. i, i == 1 and L["Speak to the Marshal"] or '4/8 ' .. L["Kobolds defeated"], 20, y + h, c.width - 32, Font('objectivetracker.objectiveFont')):SetWordWrap(false)
        c.objects['objective' .. i]:SetTextColor(unpack(colors.OBJECTIVE))
        -- a finished objective, greyed, unless Show Completed Objectives is off
        local extra = 0
        if i == 2 and not Get('objectivetracker.hideFinished') then
            local objH = (Font('objectivetracker.objectiveFont').size or 12) + 4
            if y + h + 2 * objH < 190 then
                c:Text('objectiveDone', '1/1 ' .. L["Kobold Candle"], 20, y + h + objH, c.width - 32, Font('objectivetracker.objectiveFont')):SetWordWrap(false)
                c.objects.objectiveDone:SetTextColor(unpack(colors.OBJECTIVE_DONE))
                extra = objH
            end
        end
        y = y + h + 30 + extra
    end
    c.objects.trackerBox:SetHeight(math.min(184, y - 10))
    Note(c)
end

function R.meter(c, spec)
    -- Frame Style: FlareUI is the chat's FlareUI look (FlareUI Thick, Blizzard's title strip behind the
    -- title); Modern a plain frame with the chosen border
    local flare = Get('damagemeter.frameStyle', 'modern') == 'flareui'
    c:Box('meterBox', 4, 25, c.width - 8, 151, flare and 'FlareUI Thick' or Get('damagemeter.borderTexture'), Get('damagemeter.opacity', 0.75))
    if flare then
        local OTC = ns.ObjectiveTracker and ns.ObjectiveTracker.C
        local strip = Atlas(c, 'meterStrip', OTC and OTC.ART_TITLE or 'ui-questtracker-primary-objective-header', 12, 29, c.width - 24, 24)
        strip:SetDrawLayer('BACKGROUND', 2)
    end
    local threat = spec.key:find('threat') or spec.key:find('pull') or spec.key == 'dm.tankLead'
    c:Text('meterTitle', threat and L["Threat"] or L["Damage"], 12, 34, c.width - 24, Font('damagemeter.headerFont'))
    -- Bar Texture: the picked one (Blizzard's own bar drawn flat)
    local texture = Get('damagemeter.barTexture', '')
    for i, name in ipairs({ 'Flareui', 'Aeloria', 'Thorne' }) do
        local y = 61 + (i - 1) * 33
        c:Bar('meterBar' .. i, 10, y, c.width - 20, 27, 1 - (i - 1) * 0.22, ({ { 0.41, 0.8, 0.94 }, { 0.77, 0.12, 0.23 }, { 1, 0.49, 0.04 } })[i],
            texture ~= '' and texture or nil)
        local mode = Get('damagemeter.threatValueDisplay', 'both')
        local percent = i == 1 and (Get('damagemeter.threatTankLead') and '125%' or '100%') or '75%'
        local value = threat and (mode == 'percent' and percent or mode == 'value' and '12.5k' or '12.5k (' .. percent .. ')') or '12.5k'
        c:Text('meterName' .. i, name .. '  ' .. value, 15, y + 6, c.width - 30, Font('damagemeter.barFont')):SetWordWrap(false)
    end
    -- Pull Warning: Flash and Pull Aggro Line, also while one is hovered
    local pull = Picks(spec, 'dm.pullWarning', function()
        return { flash = Get('damagemeter.threatPullFlash'), line = Get('damagemeter.threatPullLine') }
    end)
    if threat and pull.line then
        local line = c:Texture('pullLine', 'Interface\\Buttons\\WHITE8X8', c.width - 42, 60, 2, 94)
        line:SetVertexColor(1, 0.2, 0.1)
    end
    if spec.key == 'dm.pullWarning' and pull.flash then
        local flash = c:Texture('pullFlash', 'Interface\\Buttons\\WHITE8X8', 10, 61, c.width - 20, 27, true)
        flash:SetDrawLayer('OVERLAY', 6); flash:SetVertexColor(1, 0.15, 0.1); flash:SetBlendMode('ADD')
        local elapsed = 0
        c:Animate(function(_, dt)
            elapsed = elapsed + dt
            flash:SetAlpha(0.55 * math.abs(math.sin(elapsed * math.pi / 0.8)))
        end)
    end
    -- Meter Tab in the Chat: the chat's tabs with the Meter tab picked
    if spec.key == 'dm.chatTab' and Get('damagemeter.chatTab') then c:Text('meterChatTab', L["General"] .. '  |cffffd100' .. L["Meter"] .. '|r', 12, 7) end
    if Get('damagemeter.combatTimer') then c:Text('combatTime', '01:24', c.width - 52, 34, 46, { size = 10 }) end
    c:Texture('readyCheck', P.MEDIA .. 'Icons\\DMReadyCheck', 151, 8, 18, 18)
    c:Texture('countdown', P.MEDIA .. 'Icons\\DMCountdown', 176, 8, 18, 18)
    Note(c)
end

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

function R.bags(c)
    c:Box('bagsPanel', 3, 8, c.width - 6, c.height - 16, 'FlareUI Frames', 0.95)
    c:Text('heading', L["Bags"], 13, 17, c.width - 26)
    c:Text('bagMoney', '|cffffd56b128g  42s  16c|r', c.width - 110, c.height - 28, 100, { size = 9 })
    local columns = Get('tweaks.bagColumns', 0); if columns == 0 then columns = 10 end
    local groupGap = Get('tweaks.bagGaps') and 9 or 0
    local gap = 2
    local extras = (Get('tweaks.bagKeyring') and 1 or 0) + (Get('tweaks.bagReagent') and 1 or 0)
    -- Bag View: Category Filters puts the four filter buttons beside the title; Category Rows splits the
    -- slots into sections under gold headings (+ Sets: one for an equipment set too)
    local view = Get('tweaks.bagView', 'all')
    local headings, HEADING_H = {}, 15
    if view == 'rows' or view == 'rowsSets' then
        headings[1] = L["Equipment"]
        if view == 'rowsSets' then headings[2] = L["Equipment Sets"] end
        headings[3] = L["Junk"]
    end
    -- headings at or above a slot row (1 to 3)
    local function HeadingsTo(row)
        local n = 0
        for r = 1, row do if headings[r] then n = n + 1 end end
        return n
    end
    if view == 'filters' then
        for i, icon in ipairs({ 'INV_Scroll_03', 'INV_Sword_27', 'INV_Hammer_20', 'INV_Potion_93' }) do
            Icon(c, 'bagFilter' .. i, icon, c.width - 12 - (5 - i) * 21, 13, 18)
        end
    end
    local available = c.height - 45 - 40 - extras * 25 - (Get('tweaks.bagButtons') and 24 or 0) - HeadingsTo(3) * HEADING_H
    local scale = math.min(1, (c.width - 16) / (columns * 32 + (columns - 1) * gap), available / (100 + groupGap))
    groupGap = groupGap * scale
    local size = 32 * scale
    gap = gap * scale
    for row, text in pairs(headings) do
        local y = 45 + (row - 1) * (size + gap) + (row > 1 and groupGap or 0) + (HeadingsTo(row) - 1) * HEADING_H
        local chevron = c:Texture('bagHeadingArrow' .. row, P.MEDIA .. 'Panel\\Chevron.tga', 8, y + 1, 10, 10, true)
        chevron:SetVertexColor(1, 0.82, 0, 1)
        c:Text('bagHeading' .. row, '|cffffd100' .. text .. '|r', 21, y, c.width - 40, { size = 9 })
    end
    -- the last two slots are empty: each with its bag's picture, or plain (Plain Empty Slots);
    -- Combine Empty Slots shows one, with the free count on it
    local total = columns * 3
    local combine, plain = Get('tweaks.bagCombineEmpty'), Get('tweaks.bagPlainEmpty')
    for i = 1, total do
        local row = math.floor((i - 1) / columns)
        local x, y = 8 + ((i - 1) % columns) * (size + gap), 45 + row * (size + gap) + (i > columns and groupGap or 0) + HeadingsTo(row + 1) * HEADING_H
        local empty = i > total - 2
        if empty and combine and i == total then break end
        if empty then
            local slot = c:Texture('bagEmpty' .. i, nil, x, y, size, size, true)
            if plain or combine then
                slot:SetColorTexture(0.06, 0.05, 0.04, 0.9)
            else
                slot:SetTexture('Interface\\Icons\\INV_Misc_Bag_08')
                slot:SetTexCoord(0.08, 0.92, 0.08, 0.92)
                slot:SetDesaturated(true)
                slot:SetVertexColor(1, 1, 1, 0.3)
            end
            if combine then c:Text('bagFree', '2', x + size * 0.5, y + size * 0.5, size * 0.45, { size = math.max(8, size * 0.4) }) end
        else
        local item = Icon(c, 'bagItem' .. i, ({ 'INV_Potion_54', 'INV_Misc_Bag_08', 'INV_Sword_04', 'INV_Misc_LeatherScrap_01' })[(i - 1) % 4 + 1], x, y, size)
        -- Unusable Items in Red: the second row's sword (the first has the other marks)
        if i == 7 and Get('tweaks.bagUnusable') then item:SetVertexColor(0.9, 0, 0) else item:SetVertexColor(1, 1, 1) end
        end
        local border = c:Box('bagBorder' .. i, x, y, size, size, Get('tweaks.bagThickBorders') and 'FlareUI Thick' or 'FlareUI Thin', 0)
        local thick = Get('tweaks.bagThickBorders')
        local outset = (thick and 2 or 3) * scale
        border:ClearAllPoints(); border:SetPoint('TOPLEFT', x - outset, -(y - outset)); border:SetSize(size + 2 * outset, size + 2 * outset)
        border:SetBackdrop({ edgeFile = LibStub('LibSharedMedia-3.0'):Fetch('border', thick and 'FlareUI Thick' or 'FlareUI Thin'), edgeSize = (thick and 16 or 8) * scale })
        border:SetFrameLevel(c.overlay:GetFrameLevel() + 1)
        if Get('tweaks.bagSkinSlots') ~= false and not empty then border:SetBackdropBorderColor(i % 2 == 0 and 0.1 or 0.64, i % 2 == 0 and 1 or 0.21, i % 2 == 0 and 0.1 or 0.93, 1) end
        if i == 4 and Get('tweaks.petFood') then
            c:Texture('petFood', P.MEDIA .. 'Previews\\Focus.tga', x, y, size * 0.45, size * 0.45, true)
        end
        if i == 3 then c:Text('bagStack', '5', x + size * 0.55, y + size * 0.5, size * 0.45, { size = math.max(8, size * 0.4) }) end
        -- Equipment Set Icon: the padlock, top left
        if i == 2 and Get('tweaks.bagSetIcon') then
            c:Texture('bagSet', P.MEDIA .. 'Icons\\SetLock.tga', x + 1, y + 2, size * 0.38, size * 0.38, true)
        end
        if i == 2 and Get('tweaks.bagSetName') then
            -- (the dark strip behind the name, as in the bags)
            local shade = c:Texture('bagSetShade', 'Interface\\Buttons\\WHITE8X8', x + 1, y + (Get('tweaks.bagSetIcon') and size * 0.45 or 2) - 1, size - 2, math.max(8, size * 0.3) + 3, true)
            shade:SetDrawLayer('ARTWORK')
            shade:SetVertexColor(0, 0, 0, 0.65)
            c:Text('bagSetName', L["Tank"], x + 2, y + (Get('tweaks.bagSetIcon') and size * 0.45 or 2), size - 3, { size = math.max(7, size * 0.3) })
        end
        if i == 1 and Get('tweaks.bagJunkIcon') then c:Texture('junk', P.MEDIA .. 'Previews\\Coin.tga', x, y, size * 0.5, size * 0.5, true) end
        -- the sword's marks, where the bags put them: item level bottom left in its quality
        -- colour, BoE top left, the uncollected eye top right
        if i == 3 then
            local small = { size = math.max(7, size * 0.32) }
            if Get('tweaks.bagItemLevel') then
                c:Text('bagIlvl', '|cff1eff0018|r', x + 2, y + size - small.size - 2, size, small)
            end
            if Get('tweaks.bagBoE') then
                c:Text('bagBoE', '|cff1eff00' .. L["BoE"] .. '|r', x + 2, y + 2, size, small)
            end
            if Get('tweaks.bagUncollected') then
                local eye = c:Texture('bagEye', nil, x + size * 0.6, y + 1, size * 0.38, size * 0.38, true)
                if C_Texture.GetAtlasInfo('transmog-icon-hidden') then eye:SetAtlas('transmog-icon-hidden') end
            end
        end
    end
    local extraY = 45 + 3 * size + 2 * gap + groupGap + HeadingsTo(3) * HEADING_H + 7
    for _, group in ipairs({{'tweaks.bagKeyring', L["Keyring"], 'INV_Misc_Key_01'}, {'tweaks.bagReagent', L["Crafting Bag"], 'INV_Fabric_Linen_01'}}) do
        if Get(group[1]) then
            c:Text(group[1] .. 'Title', group[2], 8, extraY, 100, {size=9})
            for i=1,4 do Icon(c,group[1]..i,group[3],100+(i-1)*24,extraY-3,20) end
            extraY = extraY + 25
        end
    end
    if Get('tweaks.bagButtons') then
        for i = 1, 4 do Icon(c, 'bagButton' .. i, 'INV_Misc_Bag_08', 12 + (i - 1) * 24, extraY, 20) end
    end
    Note(c)
end

-- The Nameplates page: drawn by the module itself (OWN below); this only shows if it can't be
-- The Nameplates page: its picture is the strip pinned above the tabs (Pages/Nameplates.lua); the Info
-- panel only tells it which state the row under the mouse is about
function R.nameplates(c, spec)
    local pinned = ns.NameplatesPinned
    if pinned then pinned.Hover(spec and spec.key ~= 'np.overview' and spec.key or nil) end
end

function R.radial(c, spec)
    local size = math.min(c.width - 24, c.height - 48) * math.min(1.5, Get('radialmenu.scale', 1)) / 1.5
    local x = (c.width - size) / 2
    c:Texture('wheelBackground', P.MEDIA .. 'Previews\\Wheel.tga', x, 12, size, size)
    local sector = c:Texture('wheelSector', P.MEDIA .. 'Previews\\Sector.tga', x, 12, size, size)
    c:Texture('wheelHub', P.MEDIA .. 'Radial\\Ring.tga', c.width / 2 - size * 0.09, 12 + size * 0.41, size * 0.18, size * 0.18)
    for i, name in ipairs({ 'Spell_Frost_FrostBolt02', 'Spell_Holy_Heal', 'INV_Misc_Bag_08', 'Ability_Mount_RidingHorse' }) do
        local a = (i - 1) * math.pi / 2
        local s = size * 0.17
        local px, py = c.width / 2 + math.sin(a) * size * 0.30 - s / 2, 12 + size / 2 - math.cos(a) * size * 0.30 - s / 2
        local icon = Icon(c, 'radialIcon' .. i, name, px, py, s)
        Round(c, 'radial' .. i, icon)
        c:Texture('radialRim' .. i, P.MEDIA .. 'Previews\\Ring.tga', px - 2, py - 2, s + 4, s + 4, true)
    end
    local names = { L["Frostbolt"], L["Heal"], L["Bags"], L["Mount"] }
    -- Show Spell Rank: Frostbolt is a lower rank here
    local level = Get('radialmenu.spellRank', 'off')
    if level == 'label' or level == 'both' then names[1] = ('%s (%s 2)'):format(names[1], RANK or 'Rank') end
    if level == 'icon' or level == 'both' then
        local s = size * 0.17
        c:Text('radialRank', '2', c.width / 2 - s / 2, 12 + size / 2 - size * 0.30 - s / 2, s, { size = 10 }):SetJustifyH('LEFT')
    end
    local showNames = Get('radialmenu.showNames', true)
    local always = showNames and Get('radialmenu.buttonNames', 'hover') == 'always'
    if always then
        -- every button names itself, under its icon
        showNames = false
        local s = size * 0.17
        for i = 1, 4 do
            local a = (i - 1) * math.pi / 2
            local px = c.width / 2 + math.sin(a) * size * 0.30
            local py = 12 + size / 2 - math.cos(a) * size * 0.30 + s / 2 + 2
            c:Text('radialName' .. i, names[i], px - s * 1.2, py, s * 2.4, { size = 9 }):SetJustifyH('CENTER')
        end
    elseif showNames then
        c:Text('radialName', names[1], 12, size + 15, c.width - 24, { size = 10 }):SetJustifyH('CENTER')
    end
    local pointer = c:Texture('wheelPointer', P.MEDIA .. 'Previews\\Cursor.tga', c.width / 2, 12 + size / 2, 20, 24, true)
    local elapsed = 0
    c:Animate(function(_, dt)
        elapsed = elapsed + dt
        local phase = (elapsed / 1.6) % 4
        local selected = math.floor(phase) + 1
        local blend = math.min(1, (phase % 1) / 0.35)
        blend = blend * blend * (3 - 2 * blend)
        local angle = (math.floor(phase) - 1 + blend) * math.pi / 2
        pointer:ClearAllPoints(); pointer:SetPoint('TOPLEFT', c.width / 2 + math.sin(angle) * size * 0.19 - 5, -(12 + size / 2 - math.cos(angle) * size * 0.19 - 7))
        sector:SetRotation(-angle)
        for i = 1, 4 do c.objects['radialRim' .. i]:SetVertexColor(1, i == selected and 0.8 or 1, i == selected and 0.3 or 1) end
        if showNames then c.objects.radialName:SetText(names[selected]) end
    end)
    Note(c)
end

-- a font setting: one line in that font, in a FlareUI border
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


-- Examples only: no protected actions or live settings are used.
function R.reminders(c, spec)
    Heading(c, L["Buff Reminders"])
    if not Get('auras.reminders') then
        c:Text('remindersOff', L["Disabled"], 12, 90); return
    end
    -- pets and the blessing are picked in the icon's right-click menu, so a pet always shows
    local names = {'Spell_Holy_WordFortitude', 'Spell_Holy_MagicalSentry', 'Ability_Hunter_BeastCall'}
    if Get('auras.reminder.consumables', 'off') ~= 'off' then names[#names+1]='INV_Potion_41' end
    if Get('auras.reminder.camping', false) then names[#names+1]='Spell_Fire_Fire' end
    if Get('auras.reminder.gathering', false) then names[#names+1]='INV_Misc_Flower_02' end
    -- as many as fit the picture
    for i = #names, math.max(1, math.floor((c.width - 12) / 48)) + 1, -1 do names[i] = nil end
    for i, name in ipairs(names) do
        local x=12+(i-1)*48
        Icon(c,'reminderIcon'..i,name,x,65,38)
        local glow=Get(i==2 and 'auras.reminder.glowExpiring' or 'auras.reminder.glowMissing',false)
        if glow then
            local edge=c:Box('reminderGlow'..i,x-2,63,42,42,'FlareUI Thin',0)
            edge:SetBackdropBorderColor(1,i==2 and 0.5 or 0.85,0.1,1)
        end
    end
    c:Text('reminderState', L["Missing"] .. ' / ' .. tostring(Get('auras.reminder.before',2)) .. ' min',12,114,c.width-24)
    c:Text('reminderGroup', ({self=L["Player"],party=L["Party"],all=L["Raid"]})[Get('auras.reminder.group','all')],12,140,c.width-24)
    local elapsed=0
    c:Animate(function(_,dt)
        elapsed=elapsed+dt
        for i=1,#names do local edge=c.objects['reminderGlow'..i]; if edge and edge:IsShown() then edge:SetAlpha(0.65+0.35*math.sin(elapsed*3)) end end
    end)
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
-- A module that builds its own sample (M.CreateSample(parent, kind) / M.DrawSample(f, kind), as the
-- unit frames, bars and action buttons do) is shown that way; until it does, its drawing above stays.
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
    local drawn = R[kind]
    R[kind] = function(c, spec)
        local sampleKind = own[2](spec, c)
        if sampleKind and ModuleSample(c, own[1], sampleKind) then return end
        return drawn(c, spec)
    end
end
