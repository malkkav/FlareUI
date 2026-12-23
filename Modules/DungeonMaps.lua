local _, ns = ...
local L = ns.L

--------------------------------------------------
-- DUNGEON MAPS (part of Quality of Life: always on with it, no option of its own)
-- Inside an old dungeon the world map only shows the zone outside. This lays Blizzard's own drawing
-- of the dungeon over it (DungeonMapsData.lua): a menu or the mouse wheel changes the floor, World Map
-- or a right-click goes back to the world, and so does moving the map to another zone.
-- No player arrow: the game gives addons no position inside an instance.
-- Nothing of Blizzard's is written to: our frames lie on top, and the map is only hooked.
--------------------------------------------------
local Maps = {}
ns.DungeonMaps = Maps
ns.modules["DungeonMaps"] = Maps

local WIDTH, HEIGHT, TILE = 1002, 668, 256      -- a drawing, cut from four by three files of 256
local LEVEL = 9000                              -- above every pin (Blizzard's pins stop at 9000)
local STRIP, CORNER = 34, 36                     -- the bottom strip and its open corner: Blizzard's quest log button
local PATH = "Interface\\WorldMap\\"

Maps.chosen = {}        -- instance and wing -> the drawing picked, until the next reload
Maps.world = false      -- the world map is wanted, until the map closes
Maps.base = nil         -- the zone the map opened on (nil: closed)

-- the names of the drawings that are a dungeon of their own (DungeonMapsData.lua)
Maps.WING_NAMES = {
    Graveyard = L["Graveyard"], Library = L["Library"], Armory = L["Armory"], Cathedral = L["Cathedral"],
    Lower = L["Lower Spire"], Upper = L["Upper Spire"], East = L["East"], West = L["West"], North = L["North"],
}

-- Addons with a dungeon map of their own on the map key. A function says theirs is switched off.
Maps.OTHERS = {
    HiddenMaps = true, OpenMap = true, MapUtils = true, MelloUI_Map = true, OneForAll = true, DungeonNav = true,
    ForeverWorldMap = true,
    Leatrix_Maps = function() return type(LeaMapsDB) == "table" and LeaMapsDB.ShowDungeonMaps == "Off" end,
    NeedRoll = function() return type(NeedRollDB) == "table" and NeedRollDB.dungeonMap == "game" end,
    ForeverDungeonJournal = function()
        return type(ForeverDungeonJournalDB) == "table" and ForeverDungeonJournalDB.worldMapOverlay == false
    end,
}

function Maps.OtherMap()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return false end
    for name, off in pairs(Maps.OTHERS) do
        if C_AddOns.IsAddOnLoaded(name) and (off == true or not off()) then return true end
    end
    return false
end

function Maps:ShouldLoad()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and not Maps.OtherMap() or false
end

local function Number(value)
    if canaccessvalue(value) and type(value) == "number" then return value end
end

local function File(drawing)
    return PATH .. (type(drawing) == "table" and drawing[1] or drawing)
end

-- the instance you are in and its drawings, or nil (outside, or a dungeon without any)
function Maps.Current()
    local inside = IsInInstance()
    if not (canaccessvalue(inside) and inside) then return end
    local _, _, _, _, _, _, _, id, _, finder = GetInstanceInfo()
    id = Number(id)
    local drawings = id and Maps.DRAWINGS[id]
    -- a client without the files: the map stays as it is
    if not drawings or (Number(GetFileIDFromPath(File(drawings[1]) .. "1")) or 0) <= 0 then return end
    return id, drawings, Number(finder)
end

function Maps.Label(drawings, index)
    local drawing = drawings[index]
    if type(drawing) ~= "table" then return L["Map %d of %d"]:format(index, #drawings) end
    local wing = Maps.WING_NAMES[drawing[2]]
    return drawing[3] and ("%s %d"):format(wing, drawing[3]) or wing
end

-- The drawing scaled to the map window. In a fight the window's size can be secret: the last one known
-- does then. False without any.
function Maps.Layout()
    local width, height = Maps.container:GetSize()
    width, height = Number(width), Number(height)
    if width and height and width > 0 and height > STRIP then
        Maps.scale = math.min(width / WIDTH, (height - STRIP) / HEIGHT)
    end
    if not Maps.scale then return false end
    Maps.page:SetScale(Maps.scale)
    return true
end

local function Build(map)
    local container = map.ScrollContainer
    Maps.container = container

    local cover = CreateFrame("Frame", nil, container)
    cover:SetPoint("TOPLEFT")
    cover:SetPoint("BOTTOMRIGHT", 0, STRIP)
    cover:Hide()
    -- the strip under it ends short of the quest log button, which would be lost below the drawing
    local strip = CreateFrame("Frame", nil, cover)
    strip:SetPoint("TOPLEFT", cover, "BOTTOMLEFT")
    strip:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", -CORNER, 0)
    for _, part in ipairs({ cover, strip }) do
        part:EnableMouse(true)      -- (the zone's pins below stay out of reach)
        part:EnableMouseWheel(true)
        part:SetScript("OnMouseWheel", function(_, delta) Maps.Select(Maps.index - delta) end)
        part:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then Maps.ShowWorld(true) end end)
        local back = part:CreateTexture(nil, "BACKGROUND")
        back:SetAllPoints()
        back:SetColorTexture(0, 0, 0, 1)
        ns.IgnorePadNav(part)
    end
    Maps.cover = cover

    local page = CreateFrame("Frame", nil, cover)
    page:SetSize(WIDTH, HEIGHT)
    page:SetPoint("CENTER")
    Maps.page, Maps.tiles = page, {}
    for i = 1, 12 do
        local column, row = (i - 1) % 4, math.floor((i - 1) / 4)
        local w, h = math.min(TILE, WIDTH - column * TILE), math.min(TILE, HEIGHT - row * TILE)
        local tile = page:CreateTexture(nil, "ARTWORK")
        tile:SetSize(w, h)
        tile:SetPoint("TOPLEFT", column * TILE, -row * TILE)
        tile:SetTexCoord(0, w / TILE, 0, h / TILE)
        Maps.tiles[i] = tile
    end

    -- right of the game's own pin button in the corner, on the layer of its map buttons
    local button = CreateFrame("Button", nil, container, "UIPanelButtonTemplate")
    button:SetFrameStrata("HIGH")
    button:SetSize(120, 22)
    button:SetPoint("TOPLEFT", 40, -4)
    button:SetScript("OnClick", function() Maps.ShowWorld(not Maps.world) end)
    button:Hide()
    Maps.button = button

    local menu = CreateFrame("DropdownButton", nil, container, "WowStyle1DropdownTemplate")
    menu:SetFrameStrata("HIGH")
    menu:SetWidth(130)
    menu:SetPoint("LEFT", button, "RIGHT", 6, 0)
    menu:Hide()
    Maps.menu = menu
    ns.IgnorePadNav(button)
    ns.IgnorePadNav(menu)

    container:HookScript("OnSizeChanged", function() if cover:IsShown() then Maps.Layout() end end)
end

-- filled again at every change: that renews the text on the menu
local function FillMenu()
    local drawings = Maps.drawings
    Maps.menu:SetShown(#drawings > 1)
    if #drawings < 2 then return end
    Maps.menu:SetupMenu(function(_, root)
        for index = 1, #drawings do
            root:CreateRadio(Maps.Label(drawings, index), function() return Maps.index == index end,
                function() Maps.Select(index) end)
        end
    end)
end

local function Draw()
    local file = File(Maps.drawings[Maps.index])
    for i, tile in ipairs(Maps.tiles) do tile:SetTexture(file .. i) end
    FillMenu()
end

function Maps.Select(index)
    if not Maps.drawings or index == Maps.index or not Maps.drawings[index] then return end
    Maps.index, Maps.chosen[Maps.key] = index, index
    Draw()
end

-- the drawing away, and its files let go (a hidden texture still holds its file)
local function Cover(on)
    if on or not Maps.cover:IsShown() then return end
    Maps.cover:Hide()
    Maps.menu:Hide()
    for _, tile in ipairs(Maps.tiles) do tile:SetTexture(nil) end
end

function Maps.Update()
    local map = _G.WorldMapFrame
    if not Maps.hooked then return end
    local id, drawings, finder
    if Maps.base and map:IsShown() and Maps:ShouldLoad() then id, drawings, finder = Maps.Current() end
    if not id then
        if Maps.cover then
            Cover(false)
            Maps.button:Hide()
        end
        return
    end
    if not Maps.cover then Build(map) end
    local wing = finder and Maps.WINGS[finder]
    if not drawings[wing] then wing = 1 end
    -- (the wings share one instance: a floor picked in one is not the other's)
    Maps.key, Maps.drawings = id .. ":" .. wing, drawings
    Maps.index = Maps.chosen[Maps.key] or wing
    local shown = not Maps.world and Maps.Layout()
    Maps.button:SetText(shown and L["World Map"] or L["Dungeon Map"])
    Maps.button:Show()
    if not shown then
        Maps.world = true
        Cover(false)
        return
    end
    Maps.cover:SetFrameLevel(LEVEL)
    Maps.cover:Show()
    Draw()
end

function Maps.ShowWorld(world)
    Maps.world = world
    -- from here on, only a change away from the zone shown now goes back to the world
    Maps.base = _G.WorldMapFrame:GetMapID()
    Maps.Update()
end

local function Attach()
    local map = _G.WorldMapFrame
    if Maps.hooked or not (map and map.ScrollContainer) then return end
    Maps.hooked = true
    local function Opened()
        Maps.world, Maps.base = false, map:GetMapID()
        Maps.Update()
    end
    map:HookScript("OnShow", Opened)        -- (after Blizzard's own, which sets the zone)
    map:HookScript("OnHide", function()
        Maps.base = nil
        Maps.Update()
    end)
    -- the zone bar, a quest or another addon moved the map: you want to see that zone
    hooksecurefunc(map, "OnMapChanged", function()
        if not Maps.base or Maps.world or map:GetMapID() == Maps.base then return end
        Maps.world = true
        Maps.Update()
    end)
    -- (a map left open through a loading screen: in or out of a dungeon now)
    local zone = CreateFrame("Frame")
    zone:RegisterEvent("PLAYER_ENTERING_WORLD")
    zone:SetScript("OnEvent", function() if map:IsShown() then Opened() end end)
    if map:IsShown() then Opened() end
end

function Maps:Init()
    if self.initialized then return end
    self.initialized = true
    EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", Attach)
end

-- at once, on an open map too
function Maps:Refresh()
    if self:ShouldLoad() then self:Init() end
    Maps.Update()
end
