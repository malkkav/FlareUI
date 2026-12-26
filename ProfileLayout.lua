local _, ns = ...
local L = ns.L

--------------------------------------------------
-- PROFILES AND EDIT MODE LAYOUTS
-- FlareUI's frames save their spots per Edit Mode layout name, and Blizzard's layout is per
-- character, so on a character using another layout a profile's frames sat at their defaults.
-- 1. Each profile remembers its home layout: the one its frames were last moved in. A layout with no
--    spot saved for a frame reads the home layout's (a metatable on that layout's store: reads fall
--    back, writes stay in it). Layouts that have their own spots keep them.
-- 2. A profile switch asks for one reload that also switches to the profile's home layout, when this
--    character has it (ns.AskProfileReload). Otherwise, and on a character's first FlareUI login, the
--    layout is offered after the reload: a switch, the code a shared profile brought along, or where
--    to get it (Copy Layout Code, Sync Blizzard UI).
-- 3. A shared profile carries its layout's code (ns.ProfileLayoutCode).
-- 4. A new or copied profile gets a layout of its own, "FlareUI - <profile>" (ns.PlanOwnLayout), and a shared
--    one its layout. FlareUI adds it to Edit Mode only inside the dialog's reload click (ns.AddLayout).
--    Where it can't, the player pastes the code into Blizzard's own Import.
--------------------------------------------------
local LEM = LibStub("FlareEditMode")
ns.profileLayoutLoaded = true   -- LoadCheck.lua: a file added since the game started is missing

-- the layout name with the most saved spots, for profiles saved before home layouts were kept
local GUESS_ROOTS = { { "unitframes", "layouts" }, { "objectivetracker", "layouts" } }
-- a layout's store with a spot in it (store.values holds per-layout Scales, not spots)
local function HasSpots(store)
    if type(store) ~= "table" then return false end
    for key in pairs(store) do
        if key ~= "values" then return true end
    end
    return false
end

local function GuessHome(p)
    local counts = {}
    for _, root in ipairs(GUESS_ROOTS) do
        local t = p[root[1]]
        local layouts = type(t) == "table" and rawget(t, root[2])
        if type(layouts) == "table" then
            for name, store in pairs(layouts) do
                if type(name) == "string" and HasSpots(store) then
                    counts[name] = (counts[name] or 0) + 1
                end
            end
        end
    end
    local best, most = nil, 0
    for name, n in pairs(counts) do
        if n > most then best, most = name, n end
    end
    return best
end

function ns.HomeLayout()
    local p = ns.db and ns.db.profile
    if not p then return nil end
    if type(p.homeLayout) ~= "string" then
        local guess = GuessHome(p)
        if guess then p.homeLayout = guess end
    end
    return p.homeLayout
end

-- The other layout in this store list with the most spots saved
local function FullestOther(layouts, name)
    local best, most = nil, 0
    for other, store in pairs(layouts) do
        if other ~= name and type(store) == "table" then
            local n = 0
            for _ in pairs(store) do n = n + 1 end
            if rawget(store, "values") then n = n - 1 end   -- (per-layout Scales, not spots)
            if n > most then best, most = store, n end
        end
    end
    return best
end

-- A layout's store (layouts[name], made if missing). What it lacks is read from the first of these that has
-- it: the home layout, the homes before it (newest first), the fullest other layout. Moving one frame in
-- a second layout makes it the home, so with the home alone every other frame of a third layout jumped to
-- its default. Each is read with rawget, so layouts reading each other never loop. Scales
-- ("values") stay a layout's own.
local function Spot(p, layouts, name, key)
    local function From(other)
        local store = type(other) == "string" and other ~= name and rawget(layouts, other)
        if type(store) == "table" then return rawget(store, key) end
    end
    local value = From(p.homeLayout)
    if value ~= nil then return value end
    for _, past in ipairs(type(p.homeLayoutPast) == "table" and p.homeLayoutPast or {}) do
        value = From(past)
        if value ~= nil then return value end
    end
    value = From(p.homeLayoutPrev)   -- (saved before the list was)
    if value ~= nil then return value end
    local fullest = FullestOther(layouts, name)
    return fullest and rawget(fullest, key)
end

function ns.LayoutHome(layouts, name)
    layouts[name] = layouts[name] or {}
    local store = layouts[name]
    ns.HomeLayout()   -- (guessed for a profile saved before homes were kept)
    local p = ns.db and ns.db.profile
    local meta = getmetatable(store)
    if not (type(meta) == "table" and meta.flareLayouts == layouts and meta.flareProfile == p) then
        setmetatable(store, p and { flareLayouts = layouts, flareProfile = p, __index = function(_, key)
            if key ~= "values" then return Spot(p, layouts, name, key) end
        end } or nil)
    end
    return store
end

-- every FlareUI frame moved in Edit Mode: that layout is the profile's home
local PAST_HOMES = 10
function ns.SetHomeLayout(p, layoutName)
    local old = type(p.homeLayout) == "string" and p.homeLayout or nil
    if old and old ~= layoutName then
        -- every home there was, newest first
        local past = { old }
        local before = type(p.homeLayoutPast) == "table" and p.homeLayoutPast or { p.homeLayoutPrev }
        for _, name in ipairs(before) do
            if name ~= old and name ~= layoutName and #past < PAST_HOMES then past[#past + 1] = name end
        end
        p.homeLayoutPast, p.homeLayoutPrev = past, old
    end
    p.homeLayout = layoutName
end
LEM.onAnyMove = function(layoutName)
    local p = ns.db and ns.db.profile
    if not (p and type(layoutName) == "string") then return end
    ns.HomeLayout()   -- (guessed first, for a profile saved before homes were kept)
    ns.SetHomeLayout(p, layoutName)
end

--------------------------------------------------
-- COPYING AND RENAMING LAYOUTS
--------------------------------------------------
-- Hands fn every table of the profile that is keyed by layout name (each "...ayouts"). Scrolling Text
-- keeps one per box.
function ns.EachLayoutStores(t, fn, depth)
    depth = depth or 1
    if depth > 12 then return end
    for key, value in pairs(t) do
        if type(value) == "table" then
            if key == "scrollingTextLayouts" then
                for _, box in pairs(value) do
                    if type(box) == "table" then fn(box) end
                end
            elseif type(key) == "string" and key:find("[lL]ayouts$") then
                fn(value)
            else
                ns.EachLayoutStores(value, fn, depth + 1)
            end
        end
    end
end

-- the old layout's spots and sizes under the new name too
local function CopyLayoutStores(p, old, new)
    ns.EachLayoutStores(p, function(stores)
        if type(stores[old]) == "table" then stores[new] = CopyTable(stores[old]) end
    end)
end

-- A layout renamed in Edit Mode: its spots, sizes and Scales go with it, in every profile (a character's
-- own layout: in the profile in use). The old name's stay too, for another character's layout of that name.
local function LayoutRenamed(old, new, index)
    local db = ns.db
    if not (db and type(old) == "string" and type(new) == "string" and old ~= new) then return end
    local info = C_EditMode and C_EditMode.GetLayouts and C_EditMode.GetLayouts()
    local layouts = info and info.layouts or {}
    local oldLeft = false
    for i, layout in ipairs(layouts) do
        -- (an account and a character layout can share a name)
        if i ~= index and layout.layoutName == new then return end
        if layout.layoutName == old then oldLeft = true end
    end
    local function Follow(p)
        CopyLayoutStores(p, old, new)
        if oldLeft then return end
        if p.homeLayout == old then p.homeLayout = new end
        if p.homeLayoutPrev == old then p.homeLayoutPrev = new end
        for i, name in ipairs(type(p.homeLayoutPast) == "table" and p.homeLayoutPast or {}) do
            if name == old then p.homeLayoutPast[i] = new end
        end
        if p.layoutTried == old then p.layoutTried = new end
        for _, kept in pairs({ p.layoutCode, p.layoutPlan }) do
            if type(kept) == "table" and kept.name == old then kept.name = new end
        end
    end
    local renamed = layouts[index]
    if renamed and renamed.layoutType == Enum.EditModeLayoutType.Account and db.sv and db.sv.profiles then
        for _, p in pairs(db.sv.profiles) do
            if type(p) == "table" and p ~= db.profile then Follow(p) end
        end
    end
    Follow(db.profile)
end
LEM:RegisterCallback("rename", LayoutRenamed)

-- A layout copied in Edit Mode (Copy, or New Layout, which copies the one on screen) starts as its source:
-- the spots, sizes and Scales go with it, in the same profiles as a rename. Sizes never follow the home
-- layout, so without this every frame of the copy went back to the size it had before layouts kept their
-- own. What an older layout of the new name left behind goes. An import has no source: nothing is copied.
local function LayoutCreated(new, index, source)
    local db = ns.db
    if not (db and type(new) == "string" and type(source) == "string" and new ~= source) then return end
    local info = C_EditMode and C_EditMode.GetLayouts and C_EditMode.GetLayouts()
    local layouts = info and info.layouts or {}
    for i, layout in ipairs(layouts) do
        -- (an account and a character layout can share a name, and so their stores)
        if i ~= index and layout.layoutName == new then return end
    end
    local function Copy(p)
        ns.EachLayoutStores(p, function(stores)
            local from = rawget(stores, source)
            if type(from) == "table" then
                stores[new] = CopyTable(from)
            elseif type(rawget(stores, new)) == "table" then
                stores[new] = nil
            end
        end)
    end
    local created = layouts[index]
    if created and created.layoutType == Enum.EditModeLayoutType.Account and db.sv and db.sv.profiles then
        for _, p in pairs(db.sv.profiles) do
            if type(p) == "table" and p ~= db.profile then Copy(p) end
        end
    end
    Copy(db.profile)
end
LEM:RegisterCallback("create", LayoutCreated)

--------------------------------------------------
-- VALUES PER LAYOUT (so two layouts at two UI scales can keep two frame Scales)
-- A frame's Edit Mode value (its Scale) is saved in the layout's own store, beside its spot:
-- store.values[key]. Unlike spots these never follow the home layout: a layout with no value of its
-- own uses the frame's base, the value it had before any layout kept its own (saved the first time one
-- is). So setting Scale in one layout never changes another, and nothing changes until a player sets it.
--------------------------------------------------
-- the layout's own value for key, else fallback
function ns.LayoutValue(layouts, name, key, fallback)
    local store = type(layouts) == "table" and type(name) == "string" and rawget(layouts, name)
    local values = type(store) == "table" and rawget(store, "values")
    local value = type(values) == "table" and values[key]
    if value == nil then return fallback end
    return value
end

function ns.SetLayoutValue(layouts, name, key, value)
    if type(layouts) ~= "table" or type(name) ~= "string" then return end
    local store = ns.LayoutHome(layouts, name)
    -- (rawget: the home layout's values, read through the store's metatable, are never written)
    local values = rawget(store, "values")
    if type(values) ~= "table" then
        values = {}
        rawset(store, "values", values)
    end
    values[key] = value
end

-- Forever Style's Scale (settings.plateScale, with the ring size and height it sets) per layout.
-- settings.plateScaleBase: the Scale before any layout kept its own.
function ns.SetLayoutPlateScale(layouts, name, key, settings, value, default)
    if not (settings and ns.UFRing) then return end
    if settings.plateScaleBase == nil then settings.plateScaleBase = settings.plateScale or default or value end
    ns.SetLayoutValue(layouts, name, key, value)
    ns.UFRing.ApplyPlateScale(settings, value)
end

-- The layout's Scale on the settings; true when it changed them (the frame then needs laying out)
function ns.ApplyLayoutPlateScale(layouts, name, key, settings)
    if not (settings and ns.UFRing) then return false end
    local want = tonumber(ns.LayoutValue(layouts, name, key, settings.plateScaleBase))
    if not want or want == settings.plateScale then return false end
    ns.UFRing.ApplyPlateScale(settings, want)
    return true
end

-- SIZES PER LAYOUT: Width and Height, as Blizzard's Edit Mode keeps each frame's size per layout.
-- The same rule as Scale: a layout with no size of its own uses the base, the value the frame had before any
-- layout kept its own (settings.sizeBase[field], saved the first time one is; "default" when it was unset).
-- key: the layout store's name for it ("player:width"). Nothing changes until a player resizes a frame.
function ns.SetLayoutSize(layouts, name, key, settings, field, value)
    if type(settings) ~= "table" then return end
    if type(layouts) == "table" and type(name) == "string" then
        if type(settings.sizeBase) ~= "table" then settings.sizeBase = {} end
        if settings.sizeBase[field] == nil then
            local before = settings[field]
            if before == nil then before = "default" end
            settings.sizeBase[field] = before
        end
        ns.SetLayoutValue(layouts, name, key, value)
    end
    settings[field] = value
end
-- The layout's sizes on the settings (prefix .. field in the store); true when one changed
function ns.ApplyLayoutSizes(layouts, name, prefix, settings, fields)
    local base = type(settings) == "table" and settings.sizeBase
    if type(base) ~= "table" then return false end
    local changed = false
    for _, field in ipairs(fields) do
        local b = base[field]
        if b ~= nil then
            if b == "default" then b = nil end
            local want = ns.LayoutValue(layouts, name, prefix .. field, b)
            if settings[field] ~= want then
                settings[field] = want
                changed = true
            end
        end
    end
    return changed
end

--------------------------------------------------
-- THE OFFER
--------------------------------------------------
local function ActiveLayout()
    local manager = _G.EditModeManagerFrame
    local info = manager and manager.layoutInfo
    if not (info and info.layouts and info.activeLayout) then return nil end
    return info.layouts[info.activeLayout], info
end

-- the name FlareUI's spots are kept under: a Blizzard preset's is always English, whatever the game calls it
local function StoreName(layout)
    return LEM.PresetName and LEM.PresetName(layout) or layout.layoutName
end

-- A layout made for the input mode in use (keyboard or Gamepad UI). Blizzard's own layout menu greys out the
-- other mode's, and Sync Blizzard UI checks the same (Tweaks.lua): switching to one puts Edit Mode in a state the
-- game's UI never makes (bars can end up at Blizzard's preset spots). A layout with no
-- style is a keyboard one.
function ns.LayoutForThisMode(layout)
    local T = Enum.InputDeviceInterfaceType
    if not (T and layout) then return true end
    local expected = ns.IsGamepadUI and ns.IsGamepadUI() and T.Gamepad or T.Mkb
    local style = layout.interfaceStyle
    return style == expected or (style == nil and expected == T.Mkb)
end

-- the home layout's index in Edit Mode's list: the account's first, then this character's; only a layout of
-- this input mode (none: the "doesn't have it" offer)
local function HomeIndex(info, home)
    local found
    for index, layout in ipairs(info.layouts) do
        if StoreName(layout) == home and ns.LayoutForThisMode(layout) then
            if layout.layoutType == Enum.EditModeLayoutType.Account then return index, layout end
            found = found or index
        end
    end
    if found then return found, info.layouts[found] end
end

--------------------------------------------------
-- LAYOUT CODES (Blizzard's own share text)
--------------------------------------------------
-- Blizzard's Import box takes no more letters than this
local MAX_CODE = 3000
-- the layout in a code, or nil when the game can't read it
function ns.ReadLayoutCode(code)
    local convert = C_EditMode and C_EditMode.ConvertStringToLayoutInfo
    if not convert or type(code) ~= "string" or code == "" or #code > MAX_CODE then return nil end
    local ok, layout = pcall(convert, code)
    if ok and type(layout) == "table" and type(layout.systems) == "table" and #layout.systems > 0 then return layout end
end

local function CodeOf(layout)
    local convert = C_EditMode and C_EditMode.ConvertLayoutInfoToString
    if not (convert and layout) then return nil end
    local ok, code = pcall(convert, layout)
    if ok and type(code) == "string" and code ~= "" and #code <= MAX_CODE then return code end
end

-- the code a shared profile brought for this layout
local function BroughtCode(p, name)
    local kept = p and p.layoutCode
    if type(kept) == "table" and type(name) == "string" and kept.name == name and type(kept.code) == "string" then
        return kept.code
    end
end

-- name and code of the layout that goes with the profile in use: the one on screen, else the home layout. A
-- preset has no code (everyone has it).
function ns.ProfileLayoutCode()
    local active, info = ActiveLayout()
    if not active then return nil end
    local preset = Enum.EditModeLayoutType.Preset
    if active.layoutType ~= preset then
        local code = CodeOf(active)
        if code then return active.layoutName, code end
    end
    local home = ns.HomeLayout()
    local _, layout = HomeIndex(info, home)
    if layout and layout.layoutType == preset then return nil end
    local code = CodeOf(layout) or BroughtCode(ns.db.profile, home)
    if code then return home, code end
end

-- A name for a layout that came with a code: its own, unless this character has another layout by that
-- name (Blizzard's Import refuses a taken one), then "Name (2)". Edit Mode's names hold 30 letters.
local function CutName(name, most)
    if strlenutf8(name) <= most then return name end
    local cut, letters = 0, 0
    for i = 1, #name do
        local byte = name:byte(i)
        if byte < 0x80 or byte >= 0xC0 then
            letters = letters + 1
            if letters > most then break end
        end
        cut = i
    end
    return name:sub(1, cut)
end
function ns.LayoutImportName(name, code)
    local _, info = ActiveLayout()
    local taken = {}
    for _, layout in ipairs(info and info.layouts or {}) do taken[layout.layoutName or ""] = layout end
    if not taken[name] or (code and CodeOf(taken[name]) == code) then return name end
    local base = CutName(name, 25)
    local n = 2
    while taken[("%s (%d)"):format(base, n)] do n = n + 1 end
    return ("%s (%d)"):format(base, n)
end

--------------------------------------------------
-- ADDING A LAYOUT
-- Writing one from addon code taints Edit Mode until the next reload, and the game applies the layouts
-- inside the call. So, as Blizzard's own New Layout does it (EditModeManager MakeNewLayout), and only:
--   * inside the click whose macro reloads right after (the dialogs' OnMacro)
--   * out of combat, with Edit Mode closed, once per session
--   * never in the Gamepad UI: a keyboard layout there can crash the client
--   * as a new layout at the end of the account's: no layout of the player's is changed
--------------------------------------------------
local OWN = "FlareUI - "
local wrote = false

-- why this character can't be given a layout: true, or "full"
local function CantAdd()
    local manager = _G.EditModeManagerFrame
    local C = C_EditMode
    if wrote or (ns.IsGamepadUI and ns.IsGamepadUI()) then return true end
    if not (C and C.GetLayouts and C.SaveLayouts and C.OnLayoutAdded and C.SetActiveLayout and Enum.EditModeLayoutType
        and EditModePresetLayoutManager and EditModePresetLayoutManager.GetCopyOfPresetLayouts) then return true end
    if not (manager and manager.accountSettings and ActiveLayout()) then return true end
    local most = Constants and Constants.EditModeConsts and Constants.EditModeConsts.EditModeMaxLayoutsPerType
    local count = 0
    for _, layout in ipairs(manager.layoutInfo.layouts) do
        if layout.layoutType == Enum.EditModeLayoutType.Account then count = count + 1 end
    end
    if most and count >= most then return "full" end
end
ns.CantAddLayout = CantAdd

-- a layout from a code, when it looks whole: text that isn't quite a layout can still be read into one the
-- game chokes on
local function WholeLayout(code)
    local layout = ns.ReadLayoutCode(code)
    if not (layout and ns.LayoutForThisMode(layout)) then return nil end
    local preset = EditModePresetLayoutManager:GetCopyOfPresetLayouts()[1]
    local systems = preset and preset.systems
    if systems and #layout.systems < #systems * 0.8 then return nil end
    return layout
end

-- what a new layout is made from: { name, code } or { name, from = the layout it copies }, or nil
local function Source(p, home)
    local code = BroughtCode(p, home)
    if code and WholeLayout(code) then return { name = home, code = code } end
    local plan = p.layoutPlan
    if type(plan) == "table" and plan.name == home then return { name = home, from = plan.from } end
    -- its own layout, deleted in Edit Mode since: made again from the one on screen
    if home:sub(1, #OWN) == OWN then return { name = home } end
end

-- Adds the layout and makes it the active one (already there: only that). True, or false when it didn't.
function ns.AddLayout(source)
    local manager = _G.EditModeManagerFrame
    if InCombatLockdown() or CantAdd() == true or manager.editModeActive or manager:IsShown() then return false end
    local info = C_EditMode.GetLayouts()
    if not (info and type(info.layouts) == "table") then return false end
    -- the game counts its presets first, then the account's layouts, then the character's
    local all = EditModePresetLayoutManager:GetCopyOfPresetLayouts()
    local presets = #all
    for _, layout in ipairs(info.layouts) do all[#all + 1] = layout end
    local account = Enum.EditModeLayoutType.Account
    local last, base = presets, all[info.activeLayout]
    for index, layout in ipairs(all) do
        if index > presets and layout.layoutType == account then last = index end
        if layout.layoutName == source.name and ns.LayoutForThisMode(layout) then
            wrote = true
            C_EditMode.SetActiveLayout(index)
            return true
        end
        -- (the client's own word too: a plan saved by 7.4.5)
        if source.from and (StoreName(layout) == source.from or layout.layoutName == source.from)
            and ns.LayoutForThisMode(layout) then base = layout end
    end
    if CantAdd() then return false end
    local new
    if source.code then new = WholeLayout(source.code) elseif base then new = CopyTable(base) end
    if not (new and ns.LayoutForThisMode(new)) then return false end
    new.layoutIndex, new.layoutType, new.layoutName = nil, account, source.name
    local index = last + 1
    table.insert(all, index, new)
    if type(info.activeLayout) == "number" and info.activeLayout >= index then info.activeLayout = info.activeLayout + 1 end
    info.layouts = all
    wrote = true
    LEM:SetPaused(true)
    local ok = pcall(C_EditMode.SaveLayouts, info)
    if ok then C_EditMode.OnLayoutAdded(index, true, source.code ~= nil) end
    -- (only when no reload came after all)
    C_Timer.After(1, function() LEM:SetPaused(false) end)
    return ok
end

-- A layout of its own for a profile about to be created (p: its saved table), added with the reload that loads
-- it: a copy of the one on screen, so Blizzard's frames start where they are. Nil when planned, else why not.
function ns.PlanOwnLayout(p, profile)
    local cant = CantAdd()
    if cant then return cant end
    local active = ActiveLayout()
    local valid = C_EditMode.IsValidLayoutName
    local name = CutName(OWN .. profile, 30)
    if valid and not valid(name) then name = strtrim(CutName(OWN .. profile:gsub("[^%w ]", ""), 30)) end
    if valid and not valid(name) then return true end
    name = ns.LayoutImportName(name)
    p.layoutCode = nil
    p.layoutPlan = { name = name, from = StoreName(active), back = p.homeLayout }
    CopyLayoutStores(p, StoreName(active), name)
    ns.SetHomeLayout(p, name)
end

-- How the profile in use and the layout on screen go together: "match", "switch" (this character has the
-- profile's layout), "add" (FlareUI can add it: state.source), "missing", or "none" (no FlareUI frame moved
-- yet). Nil until Edit Mode is ready.
function ns.ProfileLayoutState()
    local active, info = ActiveLayout()
    if not (active and ns.db) then return nil end
    local home = ns.HomeLayout()
    local state = { active = active.layoutName, home = home }
    if not home then
        state.kind = "none"
    elseif StoreName(active) == home then
        state.kind = "match"
    else
        state.index, state.layout = HomeIndex(info, home)
        state.kind = state.index and "switch" or "missing"
        if not state.index then
            local code = BroughtCode(ns.db.profile, home)
            local layout = code and ns.ReadLayoutCode(code)
            if layout and ns.LayoutForThisMode(layout) then state.code = code end
            local source = not CantAdd() and Source(ns.db.profile, home)
            if source then state.kind, state.source = "add", source end
            state.flare = home:sub(1, #OWN) ~= OWN and home:lower():find("flareui", 1, true) and ns.EditModeLayout and ns.EditModeLayout.Has() or nil
        end
    end
    return state
end

-- (the texts take two names: set as each dialog is shown)
local SWITCH_TEXT = L["The profile |cffffff00%s|r was set up on the Edit Mode layout |cffffff00%s|r. Switch to it?"]
    .. "\n\n" .. L["This reloads your interface."]
local MISSING_TEXT = L["The profile |cffffff00%s|r was set up on the Edit Mode layout |cffffff00%s|r, which this character doesn't have. FlareUI's frames follow the profile anyway. For Blizzard's bars, export that layout in Edit Mode on the other character, or turn on Sync Blizzard UI (General page)."]
-- FlareUI's own layout missing: its code is one click away
local MISSING_FLAREUI_TEXT = L["The profile |cffffff00%s|r was set up on the Edit Mode layout |cffffff00%s|r, which this character doesn't have. FlareUI's frames follow the profile anyway. For Blizzard's bars, copy FlareUI's layout code and import it in Edit Mode (Layout > Import)."]

-- yes pressed in a fight, when no layout can be changed: the same question again once it ends
-- (asked in a fight and answered after it: the question opens again at once, now with the button that works)
local function AskAfterFight(key, textArg, data)
    if not InCombatLockdown() then ns.ShowDialog(key, textArg, data) return end
    local waiter = CreateFrame("Frame")
    waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    waiter:SetScript("OnEvent", function(self)
        self:UnregisterAllEvents()
        ns.ShowDialog(key, textArg, data)
    end)
end
ns.Dialogs["FLAREUI_PROFILE_LAYOUT"] = {
    button1 = L["Switch"],
    button2 = L["Not Now"],
    OnAccept = function(data) AskAfterFight("FLAREUI_PROFILE_LAYOUT", nil, data) end,
    macro = function(data) return "/run C_EditMode.SetActiveLayout(" .. data.index .. ")\n/reload" end,
    -- Quality of Life's layout-per-mode memory takes this layout, so it doesn't offer the old one back
    OnMacro = function(data)
        if ns.Tweaks and ns.Tweaks.AdoptSyncedLayout and data then ns.Tweaks.AdoptSyncedLayout(data.layout) end
    end,
    hideOnEscape = true,
    padSecure = true,
}

-- the layout FlareUI adds, inside the reload click
local function TakeSource(source)
    local p = ns.db.profile
    if not ns.AddLayout(source) then
        -- asked once by itself; the Profiles page still has the button
        p.layoutTried = source.name
        return
    end
    if ns.Tweaks and ns.Tweaks.AdoptSyncedLayout then
        ns.Tweaks.AdoptSyncedLayout({ layoutName = source.name, layoutType = Enum.EditModeLayoutType.Account })
    end
    p.layoutTried = source.name
end
local ADD_TEXT = L["Add the Edit Mode layout |cffffff00%s|r and switch to it?"] .. "\n\n" .. L["This reloads your interface."]
ns.Dialogs["FLAREUI_ADD_LAYOUT"] = {
    text = ADD_TEXT,
    button1 = L["Add"],
    button2 = L["Not Now"],
    macro = "/reload",
    OnMacro = function(data) TakeSource(data.source) end,
    OnAccept = function(data) AskAfterFight("FLAREUI_ADD_LAYOUT", data.source.name, data) end,
    hideOnEscape = true,
}

-- FlareUI's own layout (Settings/EditModeLayout.lua), from the tour's last click: the same way in as above.
-- With other spots saved the home layout stays, so FlareUI's frames don't move.
local function FlareCode()
    local layout = ns.EditModeLayout
    return layout and layout.Has() and strtrim(layout.code) or nil
end
function ns.CanAddFlareLayout()
    local code = FlareCode()
    return code and not CantAdd() and WholeLayout(code) and true or false
end
function ns.AddFlareLayout()
    local p, code = ns.db.profile, FlareCode()
    if not code then return false end
    local source = { name = ns.LayoutImportName("FlareUI", code), code = code }
    if not ns.HomeLayout() then ns.SetHomeLayout(p, source.name) end
    if ns.AddLayout(source) then
        if ns.Tweaks and ns.Tweaks.AdoptSyncedLayout then
            ns.Tweaks.AdoptSyncedLayout({ layoutName = source.name, layoutType = Enum.EditModeLayoutType.Account })
        end
        return true
    end
    -- refused after all (Edit Mode open): asked again after the reload
    if p.homeLayout == source.name then
        p.layoutCode, p.layoutTried = source, nil
        ns.CharDB().offerLayout = true
    end
    return false
end

-- A shared layout taken without its profile: added, or its code to paste
function ns.TakeSharedLayout(profile, name, code)
    if not CantAdd() and WholeLayout(code) then
        ns.ShowDialog("FLAREUI_ADD_LAYOUT", name, { source = { name = name, code = code } })
    else
        ns.ShowLayoutCode(profile, name, code)
    end
end

ns.Dialogs["FLAREUI_PROFILE_LAYOUT_MISSING"] = {
    button1 = OKAY or "Okay",
    hideOnEscape = true,
}
ns.Dialogs["FLAREUI_PROFILE_LAYOUT_MISSING_FLAREUI"] = {
    button1 = L["Copy Layout Code"],
    button2 = OKAY or "Okay",
    OnAccept = function() if ns.EditModeLayout then ns.EditModeLayout.Copy() end end,
    hideOnEscape = true,
}

-- the layout a shared profile brought: its code, and the way into Edit Mode
local CODE_TEXT = L["The profile |cffffff00%s|r comes with the Edit Mode layout |cffffff00%s|r. To add it:"]
    .. "\n\n" .. L["1. Copy this code (Ctrl+C).\n2. Open Edit Mode, then Layout > Import.\n3. Paste the code and use the name |cffffff00%s|r."]
ns.Dialogs["FLAREUI_PROFILE_LAYOUT_CODE"] = {
    button1 = L["Close"],
    hasEditBox = true,
    editText = function(data) return data and data.code or "" end,
    hideOnEscape = true,
}
function ns.ShowLayoutCode(profile, name, code)
    ns.Dialogs.FLAREUI_PROFILE_LAYOUT_CODE.text = CODE_TEXT:format(profile, name, name)
    ns.ShowDialog("FLAREUI_PROFILE_LAYOUT_CODE", nil, { code = code })
end

-- The profile's layout, by what this character has: a switch, adding it, its code, or where to get it.
-- auto: offered after a reload, not asked for
function ns.OfferLayout(auto)
    local state = ns.ProfileLayoutState()
    if not state then return end
    if state.kind == "add" then
        if auto and ns.db.profile.layoutTried == state.home then return end
        ns.ShowDialog("FLAREUI_ADD_LAYOUT", state.home, { source = state.source, uninvited = auto })
        return
    end
    local profile, home = ns.db:GetCurrentProfile(), state.home
    if state.kind == "switch" then
        ns.Dialogs.FLAREUI_PROFILE_LAYOUT.text = SWITCH_TEXT:format(profile, home)
        ns.ShowDialog("FLAREUI_PROFILE_LAYOUT", nil, { index = state.index, layout = state.layout, uninvited = auto })
    elseif state.kind == "missing" and state.code then
        ns.ShowLayoutCode(profile, home, state.code)
    elseif state.kind == "missing" then
        local key = state.flare and "FLAREUI_PROFILE_LAYOUT_MISSING_FLAREUI" or "FLAREUI_PROFILE_LAYOUT_MISSING"
        ns.Dialogs[key].text = (state.flare and MISSING_FLAREUI_TEXT or MISSING_TEXT):format(profile, home)
        ns.ShowDialog(key)
    end
end

-- Another profile picked (Core.lua OnProfileChanged): one question, one reload. It takes the profile's layout
-- too when this character has it; Keep My Layout asks for the plain reload. One dialog key for both, so a
-- second pick replaces the first one's question.
local PLAIN_TEXT = L["You're now on the profile %s. Reload now to load it?"]
local BOTH_TEXT = L["You're now on the profile %s. Reload now to load it and switch to its Edit Mode layout, %s?"]
local ADDS_TEXT = L["You're now on the profile %s. Reload now to load it and add its Edit Mode layout, %s?"]
local FULL_TEXT = L["Edit Mode has no room for another account layout, so this profile shares the one you're on. Delete a layout there to give new profiles their own."]
local function AskReload(state, full)
    local adds = state and state.kind == "add"
    local both = adds or (state and state.kind == "switch")
    local def = ns.Dialogs.FLAREUI_RELOAD_PROFILE
    -- (ShowDialog fills in the profile's name)
    def.text = both and (adds and ADDS_TEXT or BOTH_TEXT):format("%s", (state.home:gsub("%%", "%%%%"))) or PLAIN_TEXT
    if full then def.text = def.text .. "\n\n" .. FULL_TEXT end
    def.button3 = both and L["Keep My Layout"] or nil
    ns.ShowDialog("FLAREUI_RELOAD_PROFILE", ns.db:GetCurrentProfile(),
        both and { index = state.index, layout = state.layout, source = state.source } or nil)
end
-- (the offer after the reload stays: it does nothing once the switch went through)
function ns.AskProfileReload()
    AskReload(not ns.keepLayout and ns.ProfileLayoutState() or nil, ns.layoutsFull)
end
ns.Dialogs["FLAREUI_RELOAD_PROFILE"] = {
    text = PLAIN_TEXT,
    button1 = L["Reload Now"],
    button2 = L["Later"],
    macro = function(data)
        return (data and data.index and ("/run C_EditMode.SetActiveLayout(" .. data.index .. ")\n") or "") .. "/reload"
    end,
    OnMacro = function(data)
        if data and data.source then
            TakeSource(data.source)
            return
        end
        if data and data.layout and ns.Tweaks and ns.Tweaks.AdoptSyncedLayout then ns.Tweaks.AdoptSyncedLayout(data.layout) end
    end,
    OnAlt = function()
        ns.CharDB().offerLayout = nil
        -- a layout of its own that was never made: the profile goes back to the one it had
        local p = ns.db.profile
        local plan = p.layoutPlan
        if type(plan) == "table" and plan.name == p.homeLayout then p.homeLayout, p.layoutPlan = plan.back, nil end
        AskReload()
    end,
    reloads = true,   -- in combat the macro can't run: yes says how to reload
    hideOnEscape = true,
}

--------------------------------------------------
-- SAFETY COPIES
-- What a Delete, a Reset or an import into the profile in use is about to replace, newest first in
-- global.profileCopies: { when, reason, profiles = { { name, profile } } }. Only the changes from the
-- defaults are kept, as in a shared string. A copy that fails never stops the action.
--------------------------------------------------
local MAX_COPIES = 5

-- names: the profiles about to change (nil: every one); reason: the button's own label
function ns.KeepProfileCopies(reason, names)
    local ok, err = pcall(function()
        local all, list = ns.db.sv.profiles or {}, {}
        if not names then
            names = {}
            for name in pairs(all) do names[#names + 1] = name end
            table.sort(names)
        end
        for _, name in ipairs(names) do
            local changes = type(all[name]) == "table" and ns.ProfileChanges(all[name], ns.defaults and ns.defaults.profile or {})
            -- (nothing changed from the defaults: nothing to lose)
            if changes and next(changes) ~= nil then list[#list + 1] = { name = name, profile = CopyTable(changes) } end
        end
        if #list == 0 then return end
        local global = ns.db.global
        global.profileCopies = global.profileCopies or {}
        table.insert(global.profileCopies, 1, { when = time(), reason = reason, profiles = list })
        for i = #global.profileCopies, MAX_COPIES + 1, -1 do table.remove(global.profileCopies, i) end
    end)
    if not ok and ns.LogError then ns.LogError("Profile safety copy", err) end
end

-- every copy as one flat list: { name, profile, when, reason }
function ns.ProfileCopies()
    local list = {}
    for _, entry in ipairs(ns.db and ns.db.global and ns.db.global.profileCopies or {}) do
        for _, kept in ipairs(entry.profiles) do
            list[#list + 1] = { name = kept.name, profile = kept.profile, when = entry.when, reason = entry.reason }
        end
    end
    return list
end

local function Offer()
    local char = ns.CharDB()
    if not char.offerLayout then return end
    if not ActiveLayout() then return end   -- Edit Mode isn't ready: the next update tries again
    char.offerLayout = nil
    ns.OfferLayout(true)
end

local events = CreateFrame("Frame")
events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
events:RegisterEvent("PLAYER_REGEN_ENABLED")
events:SetScript("OnEvent", function(_, event)
    -- the Profiles page names the layout on screen
    local panel = ns.SettingsPanel
    if event == "EDIT_MODE_LAYOUTS_UPDATED" and panel and panel:IsShown() then
        C_Timer.After(0, function() if panel:IsShown() then panel:Refresh() end end)
    end
    if not (ns.db and ns.CharDB().offerLayout) then return end
    if InCombatLockdown() then return end   -- after the fight
    -- after the layout-per-mode check (Tweaks), and not from inside Edit Mode's own update
    C_Timer.After(2, function() if not InCombatLockdown() then Offer() end end)
end)
