local _, ns = ...

--------------------------------------------------
-- SHOW UNEXPLORED MAP AREAS (Quality of Life > Map & Mail; tweaks.mapReveal, off)
-- A zone's map hides the parts you haven't explored. Blizzard's exploration pin draws the explored
-- pieces; the missing ones go under them on the same pin, a little darker, so you still see where you
-- have been. The game only tells which pieces are explored, so the full list is in MapRevealData.lua.
-- The world map and the zone map (Shift+M) both get them.
-- Nothing of Blizzard's is written to: the textures are our own, and the pin's functions are only hooked.
--------------------------------------------------
local Reveal = {}
ns.MapReveal = Reveal
ns.modules["MapReveal"] = Reveal

local SHADE = 0.7           -- brightness of an unexplored piece

Reveal.pins = {}            -- Blizzard's exploration pin of each map, once hooked -> { textures, used }
Reveal.parsed = {}          -- map art ID -> its pieces, read from the data once
Reveal.layers = {}          -- map ID -> its zoom levels (C_Map.GetMapArtLayers), asked once
Reveal.explored = {}        -- (reused each draw) a piece's first file -> explored

-- Leatrix Maps shows unexplored areas itself (on by default): ours steps aside rather than draw twice
function Reveal.OtherReveal()
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("Leatrix_Maps") or false
end

function Reveal:ShouldLoad()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and tweaks.mapReveal == true and not Reveal.OtherReveal() or false
end

-- hidden, and their files let go (a hidden texture still holds its file)
local function Clear(pin)
    local state = Reveal.pins[pin]
    if not state then return end
    local textures = state.textures
    for i = 1, state.used do
        textures[i]:Hide()
        textures[i]:SetTexture(nil)
    end
    state.used = 0
end

-- The part of a tile row or column that has art, and the size of its file: whole tiles, then
-- the rest in the smallest power of two from 16 that holds it (as Blizzard's pin reads them)
local function TileSize(index, count, total, tile)
    if index < count then return tile, tile end
    local size, file = total - (count - 1) * tile, 16
    while file < size do file = file * 2 end
    return size, file
end

-- an art's pieces as { width, height, x, y, files = { file IDs } }, read from its data string once
local function Pieces(artID)
    if not artID then return false end     -- (C_Map.GetMapArtID may return nothing)
    local pieces = Reveal.parsed[artID]
    if pieces ~= nil then return pieces end
    local text = Reveal.OVERLAYS[artID]
    pieces = false
    if text then
        pieces = {}
        for width, height, x, y, files in text:gmatch("(%d+),(%d+),(%d+),(%d+),([%d,]+)") do
            local piece = { tonumber(width), tonumber(height), tonumber(x), tonumber(y), files = {} }
            for file in files:gmatch("%d+") do piece.files[#piece.files + 1] = tonumber(file) end
            pieces[#pieces + 1] = piece
        end
    end
    Reveal.parsed[artID] = pieces
    return pieces
end

local function DrawPiece(pin, state, piece, tileWidth, tileHeight, layer, subLevel)
    local width, height, x, y = piece[1], piece[2], piece[3], piece[4]
    local columns, rows = math.ceil(width / tileWidth), math.ceil(height / tileHeight)
    local textures = state.textures
    for index, file in ipairs(piece.files) do
        local column, row = (index - 1) % columns + 1, math.floor((index - 1) / columns) + 1
        local w, fileWidth = TileSize(column, columns, width, tileWidth)
        local h, fileHeight = TileSize(row, rows, height, tileHeight)
        state.used = state.used + 1
        local texture = textures[state.used]
        if not texture then
            texture = pin:CreateTexture()
            texture:SetVertexColor(SHADE, SHADE, SHADE)
            textures[state.used] = texture
        end
        texture:SetDrawLayer(layer, subLevel)
        texture:SetTexture(file, nil, nil, "TRILINEAR")
        texture:SetTexCoord(0, w / fileWidth, 0, h / fileHeight)
        texture:SetSize(w, h)
        texture:SetPoint("TOPLEFT", x + (column - 1) * tileWidth, -(y + (row - 1) * tileHeight))
        texture:Show()
    end
end

local function Draw(pin)
    local state = Reveal.pins[pin]
    if not state then return end
    Clear(pin)
    if not Reveal:ShouldLoad() then return end
    -- a closed map has no zoom levels to ask for yet; it redraws as it opens
    local map = pin:GetMap()
    if not (map and map:IsVisible()) then return end
    local mapID = map:GetMapID()
    local pieces = mapID and Pieces(C_Map.GetMapArtID(mapID))
    if not pieces then return end
    local layers = Reveal.layers[mapID]
    if not layers then
        layers = C_Map.GetMapArtLayers(mapID)
        Reveal.layers[mapID] = layers
    end
    local art = layers and layers[map:GetCanvasContainer():GetCurrentLayerIndex()]
    if not art then return end

    local explored = wipe(Reveal.explored)     -- by a piece's first file: no two pieces share one
    for _, info in ipairs(C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}) do
        local file = info.fileDataIDs[1]
        if file then explored[file] = true end      -- (some areas have no art of their own)
    end
    local layer, subLevel = pin.dataProvider:GetDrawLayer()
    for _, piece in ipairs(pieces) do
        if not explored[piece.files[1]] then
            DrawPiece(pin, state, piece, art.tileWidth, art.tileHeight, layer, subLevel - 1)
        end
    end
end

-- a map's single exploration pin: hooked once, drawn at once if the map is open
local function Attach(map)
    if not (map and map.EnumeratePinsByTemplate) then return end
    local nextPin, pool, start = map:EnumeratePinsByTemplate("MapExplorationPinTemplate")
    local pin = nextPin(pool, start)
    if not pin or Reveal.pins[pin] then return end
    Reveal.pins[pin] = { textures = {}, used = 0 }
    -- the pin redraws for another zone, when the map opens and when you explore
    hooksecurefunc(pin, "RefreshOverlays", Draw)
    hooksecurefunc(pin, "RemoveAllData", Clear)
    Draw(pin)
end

function Reveal:Init()
    if self.initialized then return end
    self.initialized = true
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", function() Attach(_G.WorldMapFrame) end)
    EventUtil.ContinueOnAddOnLoaded("Blizzard_BattlefieldMap", function() Attach(_G.BattlefieldMapFrame) end)
end

-- the switch in the settings: at once, on an open map too
function Reveal:Refresh()
    if next(self.pins) then
        for pin in pairs(self.pins) do Draw(pin) end
    elseif self:ShouldLoad() then
        self:Init()
    end
end
