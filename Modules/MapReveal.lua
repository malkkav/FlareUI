local _, ns = ...

--------------------------------------------------
-- SHOW UNEXPLORED MAP AREAS (Quality of Life > Map & Mail; tweaks.mapReveal, off)
-- A zone's map hides the parts you haven't explored. Blizzard's exploration pin draws the explored
-- pieces; the missing ones go under them on the same pin, a little darker, so you still see where you
-- have been. The game only tells which pieces are explored, so the full list is in MapRevealData.lua.
-- Nothing of Blizzard's is written to: the textures are our own, and the pin's functions are only hooked.
--------------------------------------------------
local Reveal = {}
ns.MapReveal = Reveal
ns.modules["MapReveal"] = Reveal

local SHADE = 0.7           -- brightness of an unexplored piece

local pin                   -- Blizzard's exploration pin on the world map, once hooked
local textures, used = {}, 0

function Reveal:ShouldLoad()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and tweaks.mapReveal == true or false
end

local function Clear()
    for i = 1, used do textures[i]:Hide() end
    used = 0
end

-- The part of a tile row or column that has art, and the size of its file: whole tiles, then
-- the rest in the smallest power of two from 16 that holds it (as Blizzard's pin reads them)
local function TileSize(index, count, total, tile)
    if index < count then return tile, tile end
    local size, file = total - (count - 1) * tile, 16
    while file < size do file = file * 2 end
    return size, file
end

local function DrawPiece(width, height, x, y, files, tileWidth, tileHeight, layer, subLevel)
    local columns, rows = math.ceil(width / tileWidth), math.ceil(height / tileHeight)
    local index = 0
    for file in files:gmatch("%d+") do
        local column, row = index % columns + 1, math.floor(index / columns) + 1
        local w, fileWidth = TileSize(column, columns, width, tileWidth)
        local h, fileHeight = TileSize(row, rows, height, tileHeight)
        used = used + 1
        local texture = textures[used]
        if not texture then
            texture = pin:CreateTexture()
            texture:SetVertexColor(SHADE, SHADE, SHADE)
            textures[used] = texture
        end
        texture:SetDrawLayer(layer, subLevel)
        texture:SetTexture(tonumber(file), nil, nil, "TRILINEAR")
        texture:SetTexCoord(0, w / fileWidth, 0, h / fileHeight)
        texture:SetSize(w, h)
        texture:SetPoint("TOPLEFT", x + (column - 1) * tileWidth, -(y + (row - 1) * tileHeight))
        texture:Show()
        index = index + 1
    end
end

local function Draw()
    Clear()
    if not Reveal:ShouldLoad() then return end
    -- a closed map has no zoom levels to ask for yet; it redraws as it opens
    local map = pin:GetMap()
    if not (map and map:IsVisible()) then return end
    local mapID = map:GetMapID()
    local pieces = mapID and Reveal.OVERLAYS[C_Map.GetMapArtID(mapID)]
    if not pieces then return end
    local layers = C_Map.GetMapArtLayers(mapID)
    local art = layers and layers[map:GetCanvasContainer():GetCurrentLayerIndex()]
    if not art then return end

    local explored = {}     -- by a piece's first file: no two pieces share one
    for _, info in ipairs(C_MapExplorationInfo.GetExploredMapTextures(mapID) or {}) do
        local file = info.fileDataIDs[1]
        if file then explored[file] = true end      -- (some areas have no art of their own)
    end
    local layer, subLevel = pin.dataProvider:GetDrawLayer()
    for width, height, x, y, files in pieces:gmatch("(%d+),(%d+),(%d+),(%d+),([%d,]+)") do
        if not explored[tonumber(files:match("%d+"))] then
            DrawPiece(tonumber(width), tonumber(height), tonumber(x), tonumber(y), files,
                art.tileWidth, art.tileHeight, layer, subLevel - 1)
        end
    end
end

local function Attach()
    local map = _G.WorldMapFrame
    if pin or not (map and map.EnumeratePinsByTemplate) then return end
    -- the map keeps a single exploration pin: take the first one the pool gives
    local nextPin, pool, start = map:EnumeratePinsByTemplate("MapExplorationPinTemplate")
    pin = nextPin(pool, start)
    if not pin then return end
    -- the pin redraws for another zone, when the map opens and when you explore
    hooksecurefunc(pin, "RefreshOverlays", Draw)
    hooksecurefunc(pin, "RemoveAllData", Clear)
    Draw()
end

function Reveal:Init()
    if self.initialized then return end
    self.initialized = true
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", Attach)
end

-- the switch in the settings: at once, on an open map too
function Reveal:Refresh()
    if pin then Draw()
    elseif self:ShouldLoad() then self:Init() end
end
