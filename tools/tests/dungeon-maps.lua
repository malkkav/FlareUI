-- Dungeon Maps: which drawing goes on the world map, when it steps back, and what stays untouched.
-- Run from the repository root with LuaJIT.
local ZONE, OTHER_ZONE = 1436, 1429
local SECRET = {}       -- stands for a value addons can't read

local function Region(w, kind, parent)
    local r = { kind = kind, parent = parent, shown = true, scripts = {}, w = w }
    function r:Show() local was = self.shown self.shown = true if not was and self.scripts.OnShow then self.scripts.OnShow(self) end end
    function r:Hide() local was = self.shown self.shown = false if was and self.scripts.OnHide then self.scripts.OnHide(self) end end
    function r:SetShown(on) if on then self:Show() else self:Hide() end end
    function r:IsShown() return self.shown end
    function r:SetScript(name, fn) self.scripts[name] = fn end
    function r:HookScript(name, fn)
        w.hooks = w.hooks + 1
        local original = self.scripts[name]
        self.scripts[name] = function(...) if original then original(...) end fn(...) end
    end
    function r:SetTexture(file) self.file = file end
    function r:SetTexCoord(...) self.coords = { ... } end
    function r:SetSize(x, y) self.width, self.height = x, y end
    function r:GetSize() return self.width, self.height end
    function r:SetPoint(...) self.point = { ... } end
    function r:SetText(text) self.text = text end
    function r:SetScale(scale) self.scale = scale end
    function r:SetFrameLevel(level) self.level = level end
    function r:SetupMenu(fill)
        self.items = {}
        fill(self, { CreateRadio = function(_, text, selected, pick)
            self.items[#self.items + 1] = { text = text, selected = selected, pick = pick }
        end })
    end
    for _, name in ipairs({ "SetAllPoints", "EnableMouse", "EnableMouseWheel", "SetColorTexture", "SetFrameStrata", "SetWidth" }) do
        r[name] = function() end
    end
    function r:RegisterEvent(event) w.events[event] = self end
    function r:CreateTexture() return Region(w, "Texture", self) end
    return r
end

local function World(options)
    options = options or {}
    local w = { hooks = 0, made = 0, events = {}, loaded = {}, instance = options.instance or 36, inside = true, files = true, zone = ZONE }
    w.tweaks = { enabled = options.off ~= true }
    local map = Region(w, "Frame")
    map.shown = false
    map.ScrollContainer = Region(w, "ScrollFrame", map)
    map.ScrollContainer:SetSize(501, 434)
    map.scripts.OnShow = function(self) self:SetMapID(w.zone) end      -- (as Blizzard's does)
    function map:GetMapID() return self.mapID end
    function map:OnMapChanged() end
    function map:SetMapID(id) if self.mapID ~= id then self.mapID = id self:OnMapChanged() end end
    w.map = map
    local env = setmetatable({
        canaccessvalue = function(value) return value ~= SECRET end,
        C_AddOns = { IsAddOnLoaded = function(name) return w.loaded[name] or false end },
        IsInInstance = function() return w.inside end,
        GetInstanceInfo = function() return "", "party", 1, "", 5, 0, false, w.instance, 5, w.finder end,
        GetFileIDFromPath = function(path) w.asked = path return w.files and 449591 or 0 end,
        CreateFrame = function(kind, _, parent) w.made = w.made + 1 return Region(w, kind, parent) end,
        hooksecurefunc = function(object, name, fn)
            w.hooks = w.hooks + 1
            local original = object[name]
            object[name] = function(...) original(...) fn(...) end
        end,
        EventUtil = { ContinueOnAddOnLoaded = function(name, fn)
            assert(name == "Blizzard_WorldMap")
            w.waiting = (w.waiting or 0) + 1
            if not options.mapLater then fn() else w.loadMap = fn end
        end },
    }, { __index = _G })
    env._G, env.WorldMapFrame = env, map
    w.env = env
    w.ns = { L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
        IgnorePadNav = function() end, db = { profile = { tweaks = w.tweaks } } }
    for _, path in ipairs({ "Modules/DungeonMaps.lua", "Modules/DungeonMapsData.lua" }) do
        setfenv(assert(loadfile(path)), env)("FlareUI", w.ns)
    end
    w.maps = w.ns.modules.DungeonMaps
    if w.maps:ShouldLoad() then w.maps:Init() end
    function w:up() return self.maps.cover ~= nil and self.maps.cover:IsShown() end
    function w:file(i) return self.maps.tiles[i or 1].file end
    return w
end

local BASE = "Interface\\WorldMap\\"
local cases = {}

function cases.map_key_shows_the_dungeon()
    local w = World()
    w.map:Show()
    assert(w:up() and w:file(1) == BASE .. "TheDeadmines\\TheDeadmines1_1" and w:file(12) == BASE .. "TheDeadmines\\TheDeadmines1_12")
    assert(w.maps.button:IsShown() and w.maps.button.text == "World Map")
    assert(w.maps.page.scale == 0.5, "the drawing fits the window's narrow side")
    assert(w.maps.cover.level == 9000, "above the zone's pins")
end

function cases.tiles_are_cut_to_the_drawing()
    local w = World()
    w.map:Show()
    local last, second = w.maps.tiles[12], w.maps.tiles[6]
    assert(last.width == 234 and last.height == 156 and last.coords[2] == 234 / 256 and last.coords[4] == 156 / 256)
    assert(last.point[2] == 768 and last.point[3] == -512)
    assert(second.width == 256 and second.point[2] == 256 and second.point[3] == -256)
end

function cases.floors_by_menu_and_wheel()
    local w = World()
    w.map:Show()
    local menu = w.maps.menu
    assert(menu:IsShown() and #menu.items == 2 and menu.items[2].text == "Map 2 of 2" and menu.items[1].selected())
    menu.items[2].pick()
    assert(w:file() == BASE .. "TheDeadmines\\TheDeadmines2_1" and menu.items[2].selected() and not menu.items[1].selected())
    w.maps.cover.scripts.OnMouseWheel(nil, -1)      -- past the last one: stays
    assert(w.maps.index == 2)
    w.maps.cover.scripts.OnMouseWheel(nil, 1)
    assert(w.maps.index == 1)
    w.maps.cover.scripts.OnMouseWheel(nil, 1)
    assert(w.maps.index == 1)
end

function cases.floor_is_kept_when_the_map_opens_again()
    local w = World()
    w.map:Show()
    w.maps.Select(2)
    w.map:Hide()
    assert(not w:up() and w:file() == nil, "a closed map keeps no files")
    w.map:Show()
    assert(w:up() and w.maps.index == 2)
end

function cases.one_drawing_needs_no_menu()
    local w = World({ instance = 34 })
    w.map:Show()
    assert(w:up() and not w.maps.menu:IsShown())
end

function cases.wings_are_named_and_open_on_yours()
    local w = World({ instance = 429 })
    w.finder = 37
    w.map:Show()
    assert(w:file() == BASE .. "DireMaul\\DireMaul1_1", "Dire Maul North")
    local names = {}
    for i, item in ipairs(w.maps.menu.items) do names[i] = item.text end
    assert(table.concat(names, ",") == "East 1,East 2,West 1,West 2,West 3,North", table.concat(names, ","))
    for _, finder in ipairs({ SECRET, 9999 }) do     -- unknown: the first
        local other = World({ instance = 429 })
        other.finder = finder
        other.map:Show()
        assert(other:up() and other.maps.index == 1)
    end
end

function cases.a_map_left_open_through_a_loading_screen()
    local w = World()
    local function zoned() local frame = w.events.PLAYER_ENTERING_WORLD frame.scripts.OnEvent(frame, "PLAYER_ENTERING_WORLD") end
    w.map:Show()
    assert(w:up())
    w.inside = false
    zoned()
    assert(not w:up() and not w.maps.button:IsShown(), "outside: the drawing goes, on the same zone map too")
    w.map:Hide()
    w.inside = true
    zoned()
    assert(not w:up(), "nothing with the map closed")
end

function cases.a_floor_picked_in_one_wing_stays_there()
    local w = World({ instance = 429 })
    local east, west = 33, 35
    local function open(finder) w.map:Hide() w.finder = finder w.map:Show() return w.maps.index end
    assert(open(east) == 1)
    w.maps.Select(2)
    assert(open(west) == 3, "the other wing opens on its own floor")
    assert(open(east) == 2, "and the first keeps the one picked")
end

function cases.back_to_the_world_and_to_the_dungeon()
    local w = World()
    w.map:Show()
    w.maps.button.scripts.OnClick()
    assert(not w:up() and not w.maps.menu:IsShown() and w.maps.button:IsShown() and w.maps.button.text == "Dungeon Map")
    w.maps.button.scripts.OnClick()
    assert(w:up() and w.maps.menu:IsShown())
    w.maps.cover.scripts.OnMouseUp(nil, "LeftButton")
    assert(w:up())
    w.maps.cover.scripts.OnMouseUp(nil, "RightButton")
    assert(not w:up())
    w.map:Hide()
    w.map:Show()
    assert(w:up(), "the next press of the key shows the dungeon again")
end

function cases.moving_the_map_shows_that_zone()
    local w = World()
    w.map:Show()
    w.map:SetMapID(OTHER_ZONE)
    assert(not w:up())
    w.maps.button.scripts.OnClick()
    assert(w:up(), "back to the dungeon from another zone")
    w.map:SetMapID(ZONE)
    assert(not w:up())
end

function cases.opening_on_another_zone_is_no_move()
    local w = World()
    w.map:Show()
    w.map:Hide()
    w.zone = OTHER_ZONE     -- the map changes zone as it opens
    w.map:Show()
    assert(w:up())
end

function cases.nothing_outside_or_without_a_drawing()
    for _, setup in ipairs({ { "inside", false }, { "inside", SECRET }, { "instance", 2959 }, { "instance", SECRET }, { "files", false } }) do
        local w = World()
        w[setup[1]] = setup[2]
        w.map:Show()
        assert(not w:up() and w.maps.cover == nil, setup[1] .. ": the map must stay Blizzard's")
    end
end

function cases.leaving_the_dungeon_clears_the_map()
    local w = World()
    w.map:Show()
    w.map:Hide()
    w.inside = false
    w.map:Show()
    assert(not w:up() and not w.maps.button:IsShown())
end

function cases.secret_size_in_a_fight()
    local w = World()
    w.map.ScrollContainer:SetSize(SECRET, SECRET)
    w.map:Show()
    assert(not w:up() and w.maps.button.text == "Dungeon Map", "no size known: the world map stays")
    w.map.ScrollContainer:SetSize(1002, 702)
    w.maps.button.scripts.OnClick()
    assert(w:up() and w.maps.page.scale == 1)
    w.map.ScrollContainer:SetSize(SECRET, SECRET)
    w.map:Hide()
    w.map:Show()
    assert(w:up() and w.maps.page.scale == 1, "the last known size does")
end

function cases.resizing_the_map_resizes_the_drawing()
    local w = World()
    w.map:Show()
    w.map.ScrollContainer:SetSize(2004, 1370)
    w.map.ScrollContainer.scripts.OnSizeChanged()
    assert(w.maps.page.scale == 2)
    w.map:Hide()
    w.map.ScrollContainer:SetSize(1002, 668)
    w.map.ScrollContainer.scripts.OnSizeChanged()
    assert(w.maps.page.scale == 2, "nothing to do while it is away")
end

function cases.off_touches_nothing()
    local w = World({ off = true })
    w.map:Show()
    w.maps:Refresh()
    assert(w.hooks == 0 and w.made == 0 and not w.waiting)
    w = World()
    w.tweaks.enabled = false
    assert(not w.maps:ShouldLoad(), "Quality of Life off")
    w.ns.db = nil
    assert(not w.maps:ShouldLoad())
end

function cases.switch_works_at_once()
    local w = World({ off = true })
    w.map:Show()
    w.tweaks.enabled = true
    w.maps:Refresh()
    w.maps:Refresh()
    assert(w:up() and w.waiting == 1)
    w.tweaks.enabled = false
    w.maps:Refresh()
    assert(not w:up() and not w.maps.button:IsShown() and not w.maps.menu:IsShown())
end

function cases.waits_for_the_map_to_load()
    local w = World({ mapLater = true })
    w.maps:Refresh()
    w.map:Show()
    assert(w.made == 0)
    w.loadMap()
    w.loadMap()
    assert(w:up() and w.hooks == 4, "hooked once, " .. w.hooks)
end

function cases.steps_aside_for_other_dungeon_maps()
    for name in pairs(World().maps.OTHERS) do
        local w = World({ off = true })
        w.loaded[name] = true
        w.tweaks.enabled = true
        w.maps:Refresh()
        w.map:Show()
        assert(w.hooks == 0 and w.made == 0, name)
    end
end

function cases.runs_when_the_other_map_is_switched_off()
    local off = { Leatrix_Maps = { "LeaMapsDB", { ShowDungeonMaps = "Off" } }, NeedRoll = { "NeedRollDB", { dungeonMap = "game" } },
        ForeverDungeonJournal = { "ForeverDungeonJournalDB", { worldMapOverlay = false } } }
    for name, saved in pairs(off) do
        local w = World()
        w.loaded[name] = true
        assert(w.maps.OtherMap(), name)
        w.env[saved[1]] = saved[2]
        assert(not w.maps.OtherMap(), name)
    end
end

function cases.every_drawing_is_complete()
    local w = World()
    local maps, art, checked = w.maps, "../Development/Forever Interface Files/Art/WorldMap/", 0
    local probe = io.open(art .. "TheDeadmines/TheDeadmines1_1.blp", "rb")      -- (only where Blizzard's art is exported)
    if probe then probe:close() end
    for id, drawings in pairs(maps.DRAWINGS) do
        for index, drawing in ipairs(drawings) do
            local file = type(drawing) == "table" and drawing[1] or drawing
            assert(file:match("^%w+\\%w+_?$"), id .. ": " .. file)
            if type(drawing) == "table" then assert(maps.WING_NAMES[drawing[2]], id .. ": no name for " .. drawing[2]) end
            assert(maps.Label(drawings, index) ~= "")
            for i = 1, probe and 12 or 0 do
                local f = assert(io.open(art .. file:gsub("\\", "/") .. i .. ".blp", "rb"), "missing " .. file .. i)
                f:close()
                checked = checked + 1
            end
        end
    end
    assert(not probe or checked > 0)
    for finder, index in pairs(maps.WINGS) do
        local id = (finder == 31 or finder == 43) and 229 or 429
        assert(maps.DRAWINGS[id][index], "no drawing for the wing " .. finder)
    end
end

local count = 0
for name, case in pairs(cases) do
    local ok, err = pcall(case)
    assert(ok, name .. ": " .. tostring(err))
    count = count + 1
end
print("PASS: dungeon maps, " .. count .. " cases")
