-- Show Unexplored Map Areas: which pieces go on Blizzard's exploration pin, where, and when they leave.
-- Run from the repository root with LuaJIT.
local ART, MAP = 2153, 1429     -- Elwynn Forest, from the real data

local function Texture()
    local t = { shown = true }
    function t:SetDrawLayer(layer, subLevel) self.layer, self.subLevel = layer, subLevel end
    function t:SetTexture(file) self.file = file end
    function t:SetTexCoord(...) self.coords = { ... } end
    function t:SetSize(w, h) self.w, self.h = w, h end
    function t:SetPoint(_, x, y) self.x, self.y = x, y end
    function t:SetVertexColor(r) self.shade = r end
    function t:Show() self.shown = true end
    function t:Hide() self.shown = false end
    return t
end

-- A fresh world: the map's pin, the game's answers, and the module loaded as the game loads it
local function World(enabled)
    local w = { explored = {}, textures = {}, mapID = MAP, artID = ART, hooks = 0, open = true }
    w.tweaks = { enabled = true, mapReveal = enabled }
    local map = {}
    local pin = { dataProvider = { GetDrawLayer = function() return "ARTWORK", 0 end } }
    w.pin = pin
    function pin:GetMap() return not w.pinReleased and map or nil end
    function pin:CreateTexture()
        local t = Texture()
        w.textures[#w.textures + 1] = t
        return t
    end
    function pin:RemoveAllData() end
    function pin:RefreshOverlays() self:RemoveAllData() end
    function map:GetMapID() return w.mapID end
    function map:IsVisible() return w.open end
    -- (Blizzard's map answers with your zone before it was ever open, but has no zoom levels until then)
    function map:GetCanvasContainer()
        return { GetCurrentLayerIndex = function()
            assert(w.open, "the zoom levels were read before the map opened")
            return 1
        end }
    end
    function map:EnumeratePinsByTemplate(name)
        assert(name == "MapExplorationPinTemplate")
        return pairs({ [pin] = true })
    end
    local env = setmetatable({
        C_Map = {
            GetMapArtID = function() return w.artID end,
            GetMapArtLayers = function() return { { tileWidth = 256, tileHeight = 256 } } end,
        },
        C_MapExplorationInfo = { GetExploredMapTextures = function() return w.explored end },
        EventUtil = { ContinueOnAddOnLoaded = function(name, fn)
            assert(name == "Blizzard_WorldMap")
            w.loadMap = fn
        end },
        hooksecurefunc = function(object, name, fn)
            local original = object[name]
            w.hooks = w.hooks + 1
            object[name] = function(...) original(...) fn(...) end
        end,
    }, { __index = _G })
    env._G = env
    env.WorldMapFrame = map
    w.ns = { modules = {}, db = { profile = { tweaks = w.tweaks } } }
    for _, path in ipairs({ "Modules/MapReveal.lua", "Modules/MapRevealData.lua" }) do
        setfenv(assert(loadfile(path)), env)("FlareUI", w.ns)
    end
    w.reveal = w.ns.modules.MapReveal
    function w:start()      -- as Core does at login, then the map's addon loads
        if self.reveal:ShouldLoad() then self.reveal:Init() end
        if self.loadMap then self.loadMap() end
    end
    function w:shown()      -- file ID -> its texture, for what's on the map
        local files, count = {}, 0
        for _, t in ipairs(self.textures) do
            if t.shown then files[t.file] = t count = count + 1 end
        end
        return files, count
    end
    return w
end

local cases = {}

function cases.unexplored_zone_shows_every_piece()
    local w = World(true)
    w:start()
    local files, count = w:shown()
    assert(count == 18, "Elwynn Forest has 18 files, shown " .. count)
    assert(files[8061955] and files[8061984])
end

function cases.zone_never_visited_shows_every_piece()
    local w = World(true)
    w.explored = nil        -- the game answers nothing at all
    w:start()
    assert(select(2, w:shown()) == 18)
end

function cases.pieces_leave_when_blizzard_clears_the_map()
    local w = World(true)
    w:start()
    w.pin:RemoveAllData()
    assert(select(2, w:shown()) == 0)
end

function cases.explored_pieces_are_left_to_blizzard()
    local w = World(true)
    w.explored = { { fileDataIDs = { 8061980, 8061981, 8061982, 8061983 } } }     -- Stormwind's corner
    w:start()
    local files, count = w:shown()
    assert(count == 14 and not files[8061980] and not files[8061983])
end

function cases.explored_area_without_art_is_skipped()
    local w = World(true)
    w.explored = { { fileDataIDs = {} } }
    w:start()
    assert(select(2, w:shown()) == 18)
end

function cases.tiles_sit_where_blizzard_puts_them()
    local w = World(true)
    w:start()
    -- 306 x 233 at 696, 435: a whole tile, then 50 pixels from a file 64 wide
    local files = w:shown()
    local left, right = files[8061976], files[8061977]
    assert(left.x == 696 and left.y == -435 and left.w == 256 and left.h == 233)
    assert(right.x == 952 and right.y == -435 and right.w == 50 and right.h == 233)
    assert(right.coords[2] == 50 / 64 and right.coords[4] == 233 / 256)
    -- 512 x 512 at 0, 0: the third file starts the second row
    assert(files[8061982].x == 0 and files[8061982].y == -256)
end

function cases.pieces_go_under_the_explored_ones_and_darker()
    local w = World(true)
    w:start()
    for _, t in ipairs(w.textures) do
        assert(t.layer == "ARTWORK" and t.subLevel == -1 and t.shade < 1)
    end
end

function cases.exploring_an_area_hands_it_to_blizzard()
    local w = World(true)
    w:start()
    w.explored = { { fileDataIDs = { 8061955 } } }
    w.pin:RefreshOverlays()
    local files, count = w:shown()
    assert(count == 17 and not files[8061955])
end

function cases.changing_map_reuses_textures()
    local w = World(true)
    w:start()
    local made = #w.textures
    w.artID = 2175      -- Moonglade: one piece
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) < 18 and #w.textures == made)
    w.artID = ART
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) == 18 and #w.textures == made)
end

function cases.maps_without_pieces_stay_empty()
    local w = World(true)
    w:start()
    w.artID = 1         -- a city, or a zone the data doesn't know
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) == 0)
    w.mapID = nil
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) == 0)
end

function cases.off_touches_nothing()
    for _, setup in ipairs({ { true, false }, { false, true } }) do
        local w = World(setup[2])
        w.tweaks.enabled = setup[1]
        w:start()
        w.reveal:Refresh()
        assert(w.hooks == 0 and #w.textures == 0)
    end
end

function cases.switch_works_at_once()
    local w = World(false)
    w:start()
    w.tweaks.mapReveal = true
    w.reveal:Refresh()
    w.loadMap()
    assert(select(2, w:shown()) == 18)
    w.tweaks.mapReveal = false
    w.reveal:Refresh()
    assert(select(2, w:shown()) == 0)
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) == 0, "the map stays as Blizzard draws it")
end

function cases.closed_map_waits_until_it_opens()
    local w = World(true)
    w.open = false
    w:start()               -- at login
    w.reveal:Refresh()      -- and from the settings
    assert(#w.textures == 0)
    w.open = true
    w.pin:RefreshOverlays()
    assert(select(2, w:shown()) == 18)
end

function cases.switching_off_with_the_map_closed_clears_it()
    local w = World(true)
    w:start()
    w.open = false
    w.tweaks.mapReveal = false
    w.reveal:Refresh()
    assert(select(2, w:shown()) == 0)
end

function cases.pin_removed_by_another_addon_is_left_alone()
    local w = World(true)
    w:start()
    w.pinReleased = true
    w.reveal:Refresh()
    assert(select(2, w:shown()) == 0)
end

function cases.data_has_a_file_for_every_tile()
    local zones, first = 0, {}
    for art, text in pairs(World(true).reveal.OVERLAYS) do
        zones = zones + 1
        for piece in text:gmatch("[^;]+") do
            local w, h, x, y, files = piece:match("^(%d+),(%d+),(%d+),(%d+),([%d,]+)$")
            assert(w and x and y, "unreadable piece in art " .. art .. ": " .. piece)
            local _, count = files:gsub("%d+", "")
            assert(count == math.ceil(w / 256) * math.ceil(h / 256), "wrong file count in art " .. art .. ": " .. piece)
            local key = files:match("%d+")
            assert(not first[key], "two pieces start with file " .. key)
            first[key] = true
        end
    end
    assert(zones >= 45)
end

local count = 0
for name, case in pairs(cases) do
    local ok, err = pcall(case)
    assert(ok, name .. ": " .. tostring(err))
    count = count + 1
end
print("PASS: unexplored map areas, " .. count .. " cases")
