local _, ns = ...
local L = ns.L

--------------------------------------------------
-- ADDON BUTTON BAG (part of the Minimap module, started from MM:Init)
-- The day/night badge opens a panel with LibDBIcon buttons (redrawn, originals parked), other addons'
-- minimap buttons (moved in) and addon compartment entries, each addon once, in a draggable order.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE AND CONSTANTS
--------------------------------------------------
local Bag = {}
ns.MinimapBag = Bag

local LSM = LibStub("LibSharedMedia-3.0")
local ipairs, pairs, type, wipe = ipairs, pairs, type, wipe

local C = {
    BUTTON = 24,              -- one icon
    SPACING = 4,
    COLUMNS = 6,
    PIN_LIBS = { "HereBeDragons-Pins-2.0", "HereBeDragons-Pins-1.0" },   -- (one table, not one per check)
    PAD = 9,                  -- inside the panel's border
    GAP = 6,                  -- between the badge and the panel
    BORDER = "FlareUI Frames",
    OPACITY = 0.9,
    -- minimap children that are Blizzard's or FlareUI's
    SKIP = { "^Minimap", "^MiniMap", "^GameTime", "^TimeManager", "^QueueStatus", "^Expansion",
             "^GarrisonLandingPage", "^AddonCompartment", "^FlareUI", "^HybridMinimap", "^ExternalEventURL" },
    -- map pins other addons draw on the minimap: small named buttons, but never shortcuts
    -- (also read by Minimap.lua: MM.IsPinByName, through Bag.PIN_NAMES)
    PINS = { "^Questie", "^HandyNotes", "^GatherMate", "^GatherNote", "^TomTom", "^Archy", "^ZGV",
             "^DugisArrow", "^poiMinimap", "^Spy_Map", "^RareTracker", "^Routes", "^WestPointer",
             "^MapNote", "^Carbonite", "^NxMinimap", "Pin%d*$", "^HereBeDragons",
             -- TomTom's waypoint pins (TTMinimapButton1, 2...): not addons for the drawer's list
             "^TTMinimapButton" },
    MAX_FOREIGN = 40,         -- more than this many "buttons" means something is drawing pins
    BUTTON_BORDER_FILE = 136430,   -- Interface\Minimap\MiniMap-TrackingBorder
}

Bag.PIN_NAMES = C.PINS
local panel, badgeButton
local hiddenParent = CreateFrame("Frame")
hiddenParent:Hide()
local entries = {}            -- rebuilt on every open
local buttons = {}            -- the bag's own icon buttons (pool)
local adopted = {}            -- other addons' buttons moved into the bag: frame -> true
local parked = {}             -- parked LibDBIcon buttons: frame -> true
local parkedParent = {}       -- original parent saved before parking: frame -> parent
local privateLdbFrames = {}   -- private LibDBIcon10_* frames matched to an LDB object: id -> frame
local cells = {}              -- index -> frame shown in that cell
local catchers = {}           -- drag handles over the cells (pool)
local drag                    -- { from = index, frame = frame }

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.minimap
end

-- Drawer Style (minimap.drawerStyle, needs a reload):
--   "disabled"  no drawer (Blizzard's own addon compartment is back); the badge stays, a plain badge
--   "sundial"   the badge opens the drawer (the default)
--   "blizzard"  Blizzard's little addon compartment button under the calendar opens it, with the count
-- A saved minimap.buttonBag false (Addons in the Drawer on None) also turns the drawer off and keeps
-- the badge.
function Bag.Style()
    local db = GetDb()
    local style = db and db.drawerStyle
    if style == "disabled" or style == "blizzard" then return style end
    -- Sundial off: the drawer can't open from it (the switch moves a saved Sundial to Blizzard)
    if db and db.sundial == false then return "blizzard" end
    return "sundial"
end

-- Sundial (Map Tools; minimap.sundial, on): the day/night badge shown. Only this switch hides it
-- (Drawer Style Disabled keeps it); without it the minimap icons stack up from the map's bottom-left
-- corner (MinimapEye.lua SquareSpot)
function Bag.SundialShown()
    local db = GetDb()
    return not (db and db.sundial == false)
end

function Bag:IsOn()
    local db = GetDb()
    return db and db.buttonBag ~= false and Bag.Style() ~= "disabled" or false
end

-- Drawer Button Scale: 50..150 percent of C.BUTTON; the panel grows to fit
function Bag.ButtonSize(percent)
    local db = GetDb()
    local pct = tonumber(percent) or tonumber(db and db.bagButtonSize) or 100
    pct = math.max(50, math.min(150, pct))
    return math.floor(C.BUTTON * pct / 100 + 0.5)
end

-- Open on Mouseover (minimap.bagHover, off): pointing at the badge opens the drawer, and it closes a
-- moment after the pointer leaves both
local function HoverOn()
    local db = GetDb()
    return db and db.bagHover == true or false
end

local function StripText(text)
    if type(text) ~= "string" then return "" end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("|T.-|t", ""):gsub("|A.-|a", ""))
end

-- A data object's name in the list: its label, else a launcher's text. A data source's text is what
-- it shows right now, as a quest objective ("Whitestone Oak Lumber: 1/1"), so a data source without a
-- label goes by its registered name instead
function Bag.ObjectLabel(object, name)
    local label = StripText(object.label)
    if label == "" and object.type ~= "data source" then label = StripText(object.text) end
    if label == "" then label = StripText(name) end
    return label
end

--------------------------------------------------
-- 2. SOURCES
--------------------------------------------------
local function LibDBIcon() return LibStub and LibStub("LibDBIcon-1.0", true) end
local function LibDataBroker() return LibStub and LibStub("LibDataBroker-1.1", true) end

-- Addons in the Drawer: a list on the Minimap page. An addon unticked there
-- (minimap.bagLeave[id], id "ldb:<name>" / "frame:<name>" / "compartment:<title>") is left alone: its
-- button isn't parked, moved or redrawn, and it has no icon in the drawer. Ticked is the default, so a
-- new addon goes in. Saved bagKeep choices (an older Shift+Right-Click option) become left-alone
-- ones, once.
local known = {}   -- id -> label, every addon the drawer has seen (for the settings list)

-- OneForAll's "Collect minimap buttons" (OneForAllDB.qol.mmCollect) gathers the same buttons, but only
-- from the minimap: while it is on, the addon buttons stay there for it, or its bar would be empty.
-- The drawer keeps the addon compartment entries. Read as the drawer builds: a change
-- in OneForAll applies at the next reload.
function Bag.OtherCollector()
    local loaded = C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded("OneForAll")
    local qol = type(_G.OneForAllDB) == "table" and type(_G.OneForAllDB.qol) == "table" and _G.OneForAllDB.qol
    return (loaded and qol and qol.mmCollect == true) and true or false
end

local function Left(id)
    if Bag.OtherCollector() and type(id) == "string" and (id:find("^ldb:") or id:find("^frame:")) then return true end
    local db = GetDb()
    if not db then return false end
    if type(db.bagKeep) == "table" then
        db.bagLeave = type(db.bagLeave) == "table" and db.bagLeave or {}
        for keptId in pairs(db.bagKeep) do db.bagLeave[keptId] = true end
        db.bagKeep = nil
    end
    return type(db.bagLeave) == "table" and db.bagLeave[id] or false
end
local function Kept(name) return Left("ldb:" .. name) end
-- the drawer takes this LibDBIcon button (Minimap.lua leaves its place alone)
function Bag.Holds(name) return Bag:IsOn() and not Kept(name) end

-- EnhanceQoL's button sink keeps its own list and can move a button again during a later layout.
-- Forget only buttons the drawer actually takes, without changing EnhanceQoL's saved settings.
local function ReleaseEnhanceQoL(frame)
    local addon = _G.EnhanceQoL
    local vars = type(addon) == "table" and addon.variables
    if not (Bag.initialized and Bag:IsOn() and type(addon) == "table" and type(addon.db) == "table"
        and addon.db.enableMinimapButtonBin and type(vars) == "table" and type(vars.bagButtons) == "table") then return false end
    local released = false
    for name, button in pairs(vars.bagButtons) do
        if button == frame then
            vars.bagButtons[name] = nil
            if type(vars.bagButtonState) == "table" then vars.bagButtonState[name] = nil end
            if type(vars.bagButtonPoint) == "table" then vars.bagButtonPoint[name] = nil end
            released = true
        end
    end
    return released
end

-- HidingBar replaces button methods while it owns them. Use its release function so those methods
-- and the original placement are restored before the drawer moves the button.
local function ReleaseHidingBar(frame)
    local bar = _G.HidingBarAddon
    if type(bar) ~= "table" or type(bar.btnParams) ~= "table" or not bar.btnParams[frame] then return false, false end
    local params = bar.btnParams[frame]
    if not (Bag.initialized and Bag:IsOn() and type(params) == "table" and params.isShown
        and type(bar.removeMButton) == "function") or (type(bar.manuallyButtons) == "table" and bar.manuallyButtons[frame])
        or frame:IsForbidden() or frame:IsProtected() then return false, true end
    if InCombatLockdown() then Bag.hidingBarPending = true; return false, true end
    local parent = frame:GetParent()
    bar:removeMButton(frame, parent and type(parent.applyLayout) == "function")
    return true, true
end

-- A collector may still be using a button. Take it only after every known owner releases it.
local function ReleaseCollectors(frame)
    local released, owned = ReleaseHidingBar(frame)
    if owned and not released then return false, false end
    return true, ReleaseEnhanceQoL(frame) or released
end

local reparking = false
local function HookParked(frame)
    if frame.FlareUI_ParkHooked or type(frame.SetParent) ~= "function" then return end
    frame.FlareUI_ParkHooked = true
    hooksecurefunc(frame, "SetParent", function(self, parent)
        if reparking or parent == hiddenParent or not (parked[self] and Bag:IsOn()) then return end
        if (self.IsForbidden and self:IsForbidden())
            or (self.IsProtected and self:IsProtected() and InCombatLockdown()) then return end
        local bar = _G.HidingBarAddon
        if type(bar) == "table" and type(bar.btnParams) == "table" and bar.btnParams[self] then return end
        reparking = true
        self:SetParent(hiddenParent)
        reparking = false
    end)
end

-- A LibDBIcon button off the minimap, without touching LibDBIcon's settings
local function ParkIcon(frame, name, isPrivate)
    if not frame or (name and Kept(name)) then return false end
    local available, released = ReleaseCollectors(frame)
    if not available then return false end
    if parked[frame] then
        if isPrivate then HookParked(frame) end
        if (released or isPrivate) and frame:GetParent() ~= hiddenParent then
            if isPrivate then
                reparking = true
                frame:SetParent(hiddenParent)
                reparking = false
            else
                frame:SetParent(hiddenParent)
            end
        end
        return true
    end
    parked[frame] = true
    if isPrivate then
        parkedParent[frame] = frame:GetParent()
        HookParked(frame)
        reparking = true
        frame:SetParent(hiddenParent)
        reparking = false
    else
        frame:SetParent(hiddenParent)
    end
    return true
end

local function HiddenByAddon(frame)
    return type(frame) == "table" and type(frame.db) == "table" and frame.db.hide == true
end

local function ParkAllIcons()
    local lib = LibDBIcon()
    if lib then
        for _, name in ipairs(lib:GetButtonList() or {}) do ParkIcon(lib:GetMinimapButton(name), name) end
    end
    for name, frame in pairs(privateLdbFrames) do
        if not Kept(name) and not HiddenByAddon(frame) then ParkIcon(frame, name, true) end
    end
end

-- A button LibDBIcon really made; look-alike names without the library count as foreign buttons
local function IsLibDBIconButton(frame, name)
    local lib = LibDBIcon()
    local id = name:match("^LibDBIcon10_(.+)$")
    return id ~= nil and lib ~= nil and lib:GetMinimapButton(id) == frame
end

-- Buttons made by a private or renamed LibDBIcon copy that still register a LibDataBroker-1.1 data
-- object (or carry frame.dataObject): parked like LibDBIcon buttons, so another addon's SetPoint or
-- SetParent watchdog and a HUD's Hide() calls can't disturb the drawer cell
local function PrivateLDBMatch(frame, ldb)
    if not frame then return nil, nil end
    local name = frame.GetName and frame:GetName()
    local id = type(name) == "string" and name:match("^LibDBIcon10_(.+)$")
    if not id or IsLibDBIconButton(frame, name) then return nil, nil end
    local object = (ldb and ldb.GetDataObjectByName and ldb:GetDataObjectByName(id))
        or (type(frame.dataObject) == "table" and frame.dataObject)
    if type(object) ~= "table" then return nil, nil end
    -- DungeonJournal without LibDBIcon makes its own button by that name, with a data object that has no
    -- OnClick: the click is the frame's own. Such a button stays an adopted one (its own ring, click and
    -- tooltip), or the drawer's cell would click into nothing.
    if type(object.OnClick) ~= "function" and frame.GetScript
        and (frame:GetScript("OnClick") or frame:GetScript("OnMouseUp")) then return nil, nil end
    return id, object
end

-- HereBeDragons' pin lookup tables, read once per sweep rather than once per child
local function PinSets()
    local sets = {}
    for _, major in ipairs(C.PIN_LIBS) do
        local pins = LibStub and LibStub(major, true)
        if pins then
            if pins.minimapPins then sets[#sets + 1] = pins.minimapPins end
            if pins.activeMinimapPins then sets[#sets + 1] = pins.activeMinimapPins end
        end
    end
    return sets
end

-- A minimap pin registered with HereBeDragons
local function IsMapPin(frame, sets)
    sets = sets or PinSets()
    for i = 1, #sets do
        if sets[i][frame] then return true end
    end
    return false
end

-- Wears Blizzard's round minimap button border, the one thing that tells a button with no name from a pin
local function HasButtonBorder(frame)
    for _, region in ipairs({ frame:GetRegions() }) do
        if region:IsObjectType("Texture") then
            local ok, id = pcall(region.GetTextureFileID, region)
            if ok and id == C.BUTTON_BORDER_FILE then return true end
        end
    end
    return false
end

-- Whether a frame's name passes the SKIP and PINS lists, kept per frame: a name never changes, and each
-- sweep would otherwise match every named pin on the map against both lists again
Bag.namePasses = setmetatable({}, { __mode = "k" })
local function NamePasses(frame, name)
    local cached = Bag.namePasses[frame]
    if cached ~= nil then return cached end
    local passes = true
    -- some icon libraries name their buttons "MinimapButton_<lib>_LibDBIcon_<addon>": an addon's, not Blizzard's
    local addonIcon = name:find("^MinimapButton_") and name:find("LibDBIcon", 1, true)
    if not addonIcon then
        for _, pattern in ipairs(C.SKIP) do
            if name:find(pattern) then passes = false; break end
        end
    end
    if passes then
        for _, pattern in ipairs(C.PINS) do
            if name:find(pattern) then passes = false; break end
        end
    end
    Bag.namePasses[frame] = passes
    return passes
end

-- An addon's minimap button: named or wearing the button border, unprotected, small, clickable, and not
-- Blizzard's, LibDBIcon's, FlareUI's or a map pin
local function IsForeignButton(frame, sets)
    if not (frame and frame.IsObjectType and frame:IsObjectType("Button")) then return false end
    -- pins first: the cheapest test, and gathering addons add thousands
    if frame:IsForbidden() or frame:IsProtected() or IsMapPin(frame, sets) then return false end
    local name = frame:GetName()
    if name then
        if IsLibDBIconButton(frame, name) then return false end
        if not NamePasses(frame, name) then return false end
    elseif not HasButtonBorder(frame) then
        return false
    end
    if not (frame:GetScript("OnClick") or frame:GetScript("OnMouseUp")) then return false end
    local w, h = frame:GetSize()
    return (w or 0) > 8 and (w or 0) <= 48 and (h or 0) > 8 and (h or 0) <= 48
end

-- A frame's children as a list. None of a frame with thousands (a gathering addon's
-- pins on the map): listing them overflows Lua's stack, and no button is worth finding among them.
function Bag.Children(parent)
    if not parent or (parent.GetNumChildren and parent:GetNumChildren() > 4000) then return {} end
    return { parent:GetChildren() }
end
-- Other addons' buttons on one of the map's frames (not LibDBIcon's): for Minimap.lua, which lifts the
-- ones left out of the drawer above the border. None when there are too many (some addon's pins).
function Bag.ForeignButtons(parent, sets)
    local found = {}
    for _, child in ipairs(Bag.Children(parent)) do
        if IsForeignButton(child, sets) then found[#found + 1] = child end
    end
    if #found > C.MAX_FOREIGN then wipe(found) end
    return found
end

-- The addon folder that made a button with no name, from where the client says it was created
local function SourceAddon(frame)
    local location = frame.GetSourceLocation and frame:GetSourceLocation()
    return type(location) == "string" and location:match("AddOns[\\/]([^\\/]+)") or nil
end

-- Compartment titles ("Lorever") are matched to button names ("LoreverMinimapButton") loosely:
-- lower case, letters and digits only, the usual button words dropped
local NAME_NOISE = { "libdbicon10", "minimapbutton", "minimap", "button", "btn", "icon", "ldb", "broker" }
local function NameKey(text)
    local key = StripText(text):lower():gsub("[^%w]", "")
    for _, word in ipairs(NAME_NOISE) do key = key:gsub(word, "") end
    return key
end

-- An adopted button's id in the saved order: its frame name, else the addon that made it
local function FrameId(frame)
    return frame:GetName() or SourceAddon(frame) or L["Addon button"]
end

-- An adopted button's label: its data object's text, else its frame name or its addon's title
local function FrameLabel(frame)
    local object = type(frame.dataObject) == "table" and frame.dataObject or nil
    local label = object and Bag.ObjectLabel(object) or ""
    if label ~= "" then return label end
    local name = frame:GetName()
    local addon = SourceAddon(frame)
    if name then
        name = name:gsub("^LibDBIcon10_", "")
        -- its addon's title when it names the same addon: "Social Diary", not "SocialDiaryMinimapButton"
        local title = addon and StripText(C_AddOns.GetAddOnTitle(addon) or "") or ""
        if title ~= "" and NameKey(title) ~= "" and NameKey(title) == NameKey(name) then return title end
        return name
    end
    local title = addon and StripText(C_AddOns.GetAddOnTitle(addon)) or ""
    return title ~= "" and title or FrameId(frame)
end

-- "Graphics Enhanced Forever" -> "gef", for buttons named by the initials
local function Initials(text)
    local letters = {}
    for word in StripText(text):gmatch("%a+") do letters[#letters + 1] = word:sub(1, 1):lower() end
    return table.concat(letters)
end

local function SameName(title, other)
    local a, b = NameKey(title), NameKey(other)
    if a == "" or b == "" then return false end
    if a == b then return true end
    if #a >= 4 and #b >= 4 and (a:find(b, 1, true) or b:find(a, 1, true)) then return true end
    local initials = Initials(title)
    return #initials >= 2 and b == initials
end

-- The textures a minimap button shows: file IDs and atlases
local function FrameArt(frame)
    local art = {}
    local function add(region)
        if not (region and region.IsObjectType and region:IsObjectType("Texture")) then return end
        local ok, id = pcall(region.GetTextureFileID, region)
        if ok and type(id) == "number" and id > 0 then art[id] = true end
        local atlas = region.GetAtlas and region:GetAtlas()
        if type(atlas) == "string" and atlas ~= "" then art[atlas:lower()] = true end
    end
    for _, region in ipairs({ frame:GetRegions() }) do add(region) end
    add(frame.icon or frame.Icon)
    return art
end

local function SameIcon(icon, art)
    if type(icon) == "number" then return art[icon] or false end
    if type(icon) ~= "string" or icon == "" then return false end
    if art[icon:lower()] then return true end
    local ok, id = pcall(GetFileIDFromPath, icon)
    return ok and type(id) == "number" and id > 0 and art[id] or false
end

-- Buttons left alone on the map this sweep (unticked in Addons in the Drawer): their compartment entries
-- stay out of the drawer too, or the addon shows twice
local leftOut = {}

-- Whether the addon named label made this button ("WSEMinimapButton", made by WowSimsExporter: "WowSims Exporter")
local function MadeBy(frame, label)
    local addon = SourceAddon(frame)
    if not addon then return false end
    local key = NameKey(label)
    return key ~= "" and (key == NameKey(addon) or key == NameKey(C_AddOns.GetAddOnTitle(addon) or ""))
end
-- A compartment entry for an addon already in the bag as a button, or left on the map as one (by name
-- or icon). Returns that button's entry, and true when only the addon that made the button tells.
local function AlreadyListed(data, label)
    for _, list in ipairs({ entries, leftOut }) do
        for _, e in ipairs(list) do
            if e.kind ~= "compartment" and (SameName(label, e.label) or SameName(label, e.name)) then return e end
            if e.kind == "frame" then
                e.art = e.art or FrameArt(e.frame)
                if SameIcon(data.icon, e.art) then return e end
            elseif e.kind == "ldb" and data.icon ~= nil and data.icon == e.object.icon then
                return e
            end
        end
    end
    for _, list in ipairs({ entries, leftOut }) do
        for _, e in ipairs(list) do
            if e.kind == "frame" and MadeBy(e.frame, label) then return e, true end
        end
    end
    return nil
end

local function CollectEntries()
    wipe(entries)
    wipe(leftOut)
    local seen, seenLdb = {}, {}
    -- buttons leave the map only for a drawer that runs: with it off, the settings' list and FlareUI's own button
    -- ask here too, and every parked button was gone until a /reload
    local moving = Bag.initialized and Bag:IsOn()

    local lib, ldb = LibDBIcon(), LibDataBroker()
    if lib and ldb then
        for _, name in ipairs(lib:GetButtonList() or {}) do
            seenLdb[name] = true
            local frame = lib:GetMinimapButton(name)
            -- an addon can register its button under another name than its data object
            -- ("RareScannerMinimapIcon" for "RareScannerLDB"): the button carries it
            local object = ldb:GetDataObjectByName(name) or (frame and type(frame.dataObject) == "table" and frame.dataObject)
            if object and frame then
                local label = Bag.ObjectLabel(object, name)
                label = label ~= "" and label or name
                known["ldb:" .. name] = label
                -- one unticked by the name of its compartment entry (the list had both) is left alone too
                if Left("compartment:" .. label) and not Kept(name) then
                    local db = GetDb()
                    if db then db.bagLeave["ldb:" .. name] = true end
                end
                -- left alone but parked earlier this session: back on the minimap where LibDBIcon keeps it
                -- (its points cleared first: LibDBIcon's placing never clears them)
                if Kept(name) and parked[frame] then
                    parked[frame] = nil
                    frame:SetParent(Minimap)
                    frame:ClearAllPoints()
                    if lib.Refresh then pcall(lib.Refresh, lib, name) end
                    if ns.Minimap and ns.Minimap.PullButtonsIn then ns.Minimap.PullButtonsIn() end
                end
                -- (left alone: still "seen", so its compartment entry doesn't slip into the drawer)
                -- (one its addon has hidden stays parked, out of the drawer too)
                if Kept(name) then
                    leftOut[#leftOut + 1] = { kind = "ldb", name = name, label = label, object = object, frame = frame }
                elseif (not moving or ParkIcon(frame, name)) and not HiddenByAddon(frame) then
                    entries[#entries + 1] = { kind = "ldb", name = name, label = label, object = object, frame = frame }
                end
                seen[name:lower()] = true
                seen[label:lower()] = true
            end
        end
    end

    -- other addons' buttons; a flood of them, hidden ones included, is some addon's pins, so none are
    -- taken. One its addon or player has hidden waits on the minimap until it's shown
    local found, seenFrames = {}, {}
    local sets = PinSets()
    local function Consider(child)
        if not seenFrames[child] and not adopted[child] and not parked[child] and IsForeignButton(child, sets) then
            seenFrames[child] = true
            found[#found + 1] = child
        end
    end
    -- Also look in EnhanceQoL's sink: it may have collected the buttons before this drawer started.
    local addon = _G.EnhanceQoL
    local sink = Bag.initialized and Bag:IsOn() and type(addon) == "table" and type(addon.db) == "table"
        and addon.db.enableMinimapButtonBin and type(addon.variables) == "table" and addon.variables.buttonSink
    if sink and type(sink.GetChildren) ~= "function" then sink = nil end
    -- The button holder has left-out buttons Minimap.lua lifted above the border.
    for _, parent in ipairs({ Minimap or false, MinimapBackdrop or false, MinimapCluster or false,
        (ns.Minimap and ns.Minimap.ButtonHolder) or false, sink or false }) do
        for _, child in ipairs(Bag.Children(parent)) do
            Consider(child)
        end
    end
    -- HidingBar keeps its own button list, including buttons whose methods it has temporarily replaced.
    -- Only consider buttons it originally found on the minimap, not its manually grabbed UI frames.
    local bar = _G.HidingBarAddon
    if Bag.initialized and Bag:IsOn() and type(bar) == "table" and type(bar.minimapButtons) == "table"
        and type(bar.btnParams) == "table" then
        for _, child in ipairs(bar.minimapButtons) do
            local params = bar.btnParams[child]
            local parent = type(params) == "table" and params.parent
            if parent and (parent == Minimap or parent == MinimapBackdrop or parent == MinimapCluster
                or (ns.Minimap and parent == ns.Minimap.ButtonHolder)) then Consider(child) end
        end
    end
    if #found <= C.MAX_FOREIGN then
        for _, child in ipairs(found) do
            local pid, pobj = PrivateLDBMatch(child, ldb)
            if pid and pobj then
                if not seenLdb[pid] and (Kept(pid) or (child:IsShown() and not HiddenByAddon(child))) then
                    privateLdbFrames[pid] = child
                end
            else
                local label = FrameLabel(child)
                known["frame:" .. FrameId(child)] = label
                if Left("frame:" .. FrameId(child)) then
                    leftOut[#leftOut + 1] = { kind = "frame", name = FrameId(child), label = label, frame = child }
                    seen[label:lower()] = true
                elseif child:IsShown() then
                    if not moving then
                        entries[#entries + 1] = { kind = "frame", name = FrameId(child), label = label, frame = child }
                        seen[label:lower()] = true
                    elseif ReleaseCollectors(child) then adopted[child] = true end
                end
            end
        end
    end
    for name, frame in pairs(privateLdbFrames) do
        if not seenLdb[name] then
            local object = (ldb and ldb.GetDataObjectByName and ldb:GetDataObjectByName(name))
                or (type(frame.dataObject) == "table" and frame.dataObject)
            if type(object) == "table" and frame then
                local label = Bag.ObjectLabel(object, name)
                label = label ~= "" and label or name
                known["ldb:" .. name] = label
                if Left("compartment:" .. label) and not Kept(name) then
                    local db = GetDb()
                    if db then db.bagLeave["ldb:" .. name] = true end
                end
                if Kept(name) and parked[frame] then
                    parked[frame] = nil
                    privateLdbFrames[name] = nil
                    local origParent = parkedParent[frame]
                    parkedParent[frame] = nil
                    frame:SetParent(origParent or Minimap)
                    if ns.Minimap and ns.Minimap.PullButtonsIn then ns.Minimap.PullButtonsIn() end
                    if ns.Minimap and ns.Minimap.LiftMapButtons then ns.Minimap.LiftMapButtons() end
                end
                if Kept(name) then
                    leftOut[#leftOut + 1] = { kind = "ldb", name = name, label = label, object = object, frame = frame }
                    seen[name:lower()] = true
                    seen[label:lower()] = true
                elseif not HiddenByAddon(frame) and (not moving or ParkIcon(frame, name, true)) then
                    entries[#entries + 1] = { kind = "ldb", name = name, label = label, object = object, frame = frame }
                    seen[name:lower()] = true
                    seen[label:lower()] = true
                end
            end
        end
    end
    for frame in pairs(adopted) do
        -- one its addon has hidden since gets no cell (the panel's being hidden doesn't count)
        if frame:IsShown() then
            local label = FrameLabel(frame)
            known["frame:" .. FrameId(frame)] = label
            entries[#entries + 1] = { kind = "frame", name = FrameId(frame), label = label, frame = frame }
            seen[label:lower()] = true
        end
    end

    local compartment = AddonCompartmentFrame
    for _, data in ipairs(compartment and compartment.registeredAddons or {}) do
        local label = StripText(data.text)
        -- FlareUI's own entry only while FlareUI Minimap Button is on (Bag.FlareOn)
        if label == "FlareUI" and not Bag.FlareOn() then label = "" end
        local match, byAddon = nil, nil
        if label ~= "" and not seen[label:lower()] then match, byAddon = AlreadyListed(data, label) end
        -- its menu entry unticked while the list had both: that was to drop the duplicate, and the button stays
        if byAddon and Left("compartment:" .. label) and not Left("frame:" .. match.name) then
            GetDb().bagLeave["compartment:" .. label] = nil
        end
        -- a button known only by its frame name ("abcMinimapButton") takes its compartment title
        if match and match.kind == "frame" and match.label == match.name then
            match.label = label
            known["frame:" .. match.name] = label
        end
        if label ~= "" and not seen[label:lower()] and not match then
            seen[label:lower()] = true
            known["compartment:" .. label] = label
            if not Left("compartment:" .. label) then
                entries[#entries + 1] = { kind = "compartment", name = label, label = label, data = data }
            end
        end
    end

    -- the dragged order (minimap.bagOrder), then the rest A to Z
    table.sort(entries, function(a, b) return a.label:lower() < b.label:lower() end)
    local db = GetDb()
    local order = db and db.bagOrder
    if type(order) == "table" and #order > 0 then
        local rank = {}
        for i, id in ipairs(order) do rank[id] = i end
        for i, e in ipairs(entries) do e.alpha = i end
        table.sort(entries, function(a, b)
            local ra, rb = rank[a.kind .. ":" .. a.name], rank[b.kind .. ":" .. b.name]
            if ra and rb then return ra < rb end
            if ra or rb then return ra ~= nil end
            return a.alpha < b.alpha
        end)
    end
end

local function EntryId(e) return e.kind .. ":" .. e.name end

-- Addons in the Drawer's list: every addon seen, A to Z, as { token, label } (a comma in an id would
-- split the saved list, so tokens have none), and the drawer's choice for each
-- (one addon can be there twice, its button and its compartment entry: one tick box per name covers
-- both, so unticking it really leaves the button alone)
local tokenIds = {}   -- token -> { id, ... }
function Bag.AddonChoices()
    if not next(known) then pcall(CollectEntries) end
    local list, byKey = {}, {}
    wipe(tokenIds)
    -- while OneForAll collects the minimap buttons, only compartment entries can go in: the buttons it
    -- takes are not offered (ticking them would do nothing)
    local other = Bag.OtherCollector()
    -- one row per addon: its compartment entry, data object and own button are matched loosely by
    -- name (NameKey: "BtWQuests" = "BtWQuestsMinimapButton"), shown by the shortest of their labels
    for id, label in pairs(known) do
        if not (other and (id:find("^ldb:") or id:find("^frame:"))) then
            local key = NameKey(label)
            if key == "" then key = label:lower():gsub("[,%s]", "") end
            local row = byKey[key]
            if not row then
                row = { key, label }
                byKey[key] = row
                tokenIds[key] = {}
                list[#list + 1] = row
            elseif #label < #row[2] then
                row[2] = label
            end
            table.insert(tokenIds[key], id)
        end
    end
    table.sort(list, function(a, b) return a[2]:lower() < b[2]:lower() end)
    return list
end
function Bag.InDrawer()
    local list = {}
    for _, c in ipairs(Bag.AddonChoices()) do
        local inside = true
        for _, id in ipairs(tokenIds[c[1]] or {}) do
            if Left(id) then inside = false end
        end
        if inside then list[#list + 1] = c[1] end
    end
    return #list > 0 and table.concat(list, ",") or "none"
end
function Bag.SetInDrawer(value)
    local db = GetDb()
    if not db then return end
    local ticked = ns.Conditions.Set(value or "")
    db.bagLeave = {}
    for token, ids in pairs(tokenIds) do
        if not ticked[token] then
            for _, id in ipairs(ids) do db.bagLeave[id] = true end
        end
    end
    if ns.Minimap and ns.Minimap.UpdateFlareButton then ns.Minimap.UpdateFlareButton() end
end

-- FlareUI itself (its compartment entry). FlareUI Minimap Button (minimap.flareButton, on) says whether
-- FlareUI has a button at all; the drawer only says where: in it, unless unticked in Addons in the
-- Drawer, then on the minimap (Minimap.lua MM.UpdateFlareButton). Off, it is in neither.
local FLARE_ID = "compartment:FlareUI"   -- (the TOC title, as the compartment lists it)
function Bag.FlareOn()
    local db = GetDb()
    return db ~= nil and db.flareButton ~= false
end
-- Preview the saved membership even before a pending reload creates the drawer.
function Bag.FlareSelected()
    local db = GetDb()
    if not db then return false end
    local left, kept = db.bagLeave, db.bagKeep
    return not ((type(left) == "table" and left[FLARE_ID])
        or (type(kept) == "table" and kept[FLARE_ID] ~= nil))
end
-- FlareUI in the drawer right now
function Bag.FlareIn()
    return Bag.initialized and Bag:IsOn() and Bag.FlareOn() and not Left(FLARE_ID) or false
end
-- the option changed: the drawer redrawn if open, the minimap button shown or hidden
function Bag.FlareChanged()
    known[FLARE_ID] = nil   -- (CollectEntries puts it back while the option is on)
    if panel and panel:IsShown() then Bag:Layout() else pcall(CollectEntries) end
    if ns.Minimap and ns.Minimap.UpdateFlareButton then ns.Minimap.UpdateFlareButton() end
end

-- Drawer Button Scale changed: an open drawer is laid out again (a closed one is on its next open)
function Bag.SizeChanged()
    if panel and panel:IsShown() then Bag:Layout() end
end

--------------------------------------------------
-- 3. THE PANEL
--------------------------------------------------
function Bag:Close()
    if panel then panel:Hide() end
end

local function AnchorTooltip(owner)
    ns.OwnGameTooltip(owner, "ANCHOR_NONE")
    local x = owner:GetCenter()
    if x and x > UIParent:GetWidth() / 2 then
        GameTooltip:SetPoint("TOPRIGHT", owner, "BOTTOMLEFT", 0, -2)
    else
        GameTooltip:SetPoint("TOPLEFT", owner, "BOTTOMRIGHT", 0, 2)
    end
end

local function OnIconEnter(self)
    local e = self.entry
    if not e then return end
    if e.kind == "ldb" then
        local object = e.object
        if object.OnTooltipShow then
            AnchorTooltip(self)
            object.OnTooltipShow(GameTooltip)
            GameTooltip:Show()
        elseif object.OnEnter then
            object.OnEnter(self)
        else
            AnchorTooltip(self)
            GameTooltip:AddLine(e.label)
            GameTooltip:Show()
        end
    elseif e.kind == "compartment" then
        if e.data.funcOnEnter then
            e.data.funcOnEnter(self)
        else
            AnchorTooltip(self)
            GameTooltip:AddLine(e.label)
            GameTooltip:Show()
        end
    end
end

local function OnIconLeave(self)
    local e = self.entry
    if e and e.kind == "ldb" and e.object.OnLeave then e.object.OnLeave(self)
    elseif e and e.kind == "compartment" and e.data.funcOnLeave then e.data.funcOnLeave(self) end
    GameTooltip:Hide()
end

-- a menu an addon opened from its icon (Blizzard's menus, the old dropdown list, or an addon's own menu
-- frame docked to the icon: ItemRack's set list, ItemRack.DockWindows)
Bag.ADDON_MENUS = { "ItemRackMenuFrame" }
local function AnyMenuOpen()
    local manager = Menu and Menu.GetManager and Menu.GetManager()
    if manager and manager:IsAnyMenuOpen() then return true end
    local list = _G.DropDownList1
    if list and list:IsShown() then return true end
    for _, name in ipairs(Bag.ADDON_MENUS) do
        local menu = _G[name]
        if type(menu) == "table" and menu.IsShown and menu:IsShown() then return true end
    end
    return false
end

-- The click runs first and the bag closes a frame later: Blizzard closes a menu whose owner is hidden,
-- so a launcher's right-click menu would vanish at once. A menu it opens keeps the bag open.
local function OnIconClick(self, mouseButton)
    local e = self.entry
    if not e or Bag.justDragged then return end
    GameTooltip:Hide()
    C_Timer.After(0, function()
        if not AnyMenuOpen() then Bag:Close() end
    end)
    if e.kind == "ldb" then
        if e.object.OnClick then e.object.OnClick(self, mouseButton) end
    elseif e.kind == "compartment" then
        if e.data.func then e.data.func(e.data, { buttonName = mouseButton }, nil) end
    end
end

-- The action button look of the bag's own icons (also the settings preview's sample)
function Bag.NewIconButton(parent, size)
    local b = CreateFrame("Button", nil, parent)
    b.icon = b:CreateTexture(nil, "BACKGROUND")
    b.icon:SetAllPoints()
    b.mask = b:CreateMaskTexture()
    b.mask:SetAtlas("UI-HUD-ActionBar-IconFrame-Mask")
    b.mask:SetPoint("CENTER", b.icon, "CENTER")
    b.icon:AddMaskTexture(b.mask)
    b:SetNormalAtlas("UI-HUD-ActionBar-IconFrame")
    b:SetPushedAtlas("UI-HUD-ActionBar-IconFrame-Down")
    b:SetHighlightAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
    for _, t in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetHighlightTexture() }) do
        t:ClearAllPoints()
        t:SetPoint("TOPLEFT")
    end
    Bag.SizeIconButton(b, size or C.BUTTON)
    return b
end

-- the icon, its mask and the frame art at one size (Drawer Button Scale)
function Bag.SizeIconButton(b, size)
    if b.ftSize == size then return end
    b.ftSize = size
    b:SetSize(size, size)
    b.mask:SetSize(size * 1.5, size * 1.5)
    local art = size / 30
    for _, t in ipairs({ b:GetNormalTexture(), b:GetPushedTexture(), b:GetHighlightTexture() }) do
        t:SetSize(31.6 * art, 30.9 * art)
    end
end

-- The bag's own button for a LibDBIcon or compartment entry
local function GetIconButton(i)
    local b = buttons[i]
    if b then return b end
    b = Bag.NewIconButton(panel)
    b:RegisterForClicks("AnyUp")
    b:SetScript("OnEnter", OnIconEnter)
    b:SetScript("OnLeave", OnIconLeave)
    b:SetScript("OnClick", OnIconClick)
    buttons[i] = b
    return b
end

local function SetIcon(texture, icon, object)
    texture:SetTexCoord(0, 1, 0, 1)
    texture:SetVertexColor(1, 1, 1)
    if type(icon) == "string" and C_Texture.GetAtlasInfo(icon) then
        texture:SetAtlas(icon)
    else
        texture:SetTexture(icon or 134400)
        local coords = object and object.iconCoords
        if type(coords) == "table" then texture:SetTexCoord(unpack(coords)) end
    end
    if object and object.iconR then texture:SetVertexColor(object.iconR, object.iconG or 1, object.iconB or 1) end
end

-- Beside the badge, towards the middle of the screen (Drawer Opens: Automatic), or on the side picked: Left,
-- Right, or Centre (straight below the badge, above it on a minimap in the lower half)
local function AnchorPanel()
    -- Blizzard style: beside the compartment button; else beside the badge
    local badge = (Bag.Style() == "blizzard" and badgeButton) or (MinimapCluster and MinimapCluster.DielFrame)
    if not badge then return end
    -- the badge's own units (its scale and Edit Mode's) to UIParent's
    local x, y = badge:GetCenter()
    local k = badge:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local right = x and x * k > UIParent:GetWidth() / 2
    local top = y and y * k > UIParent:GetHeight() / 2
    panel:ClearAllPoints()
    local v = top and "TOP" or "BOTTOM"
    local side = (GetDb() or {}).bagSide
    if side == "center" then
        if top then
            panel:SetPoint("TOP", badge, "BOTTOM", 0, -C.GAP)
        else
            panel:SetPoint("BOTTOM", badge, "TOP", 0, C.GAP)
        end
        return
    end
    if side == "left" then right = true elseif side == "right" then right = false end
    if right then
        panel:SetPoint(v .. "RIGHT", badge, v .. "LEFT", -C.GAP, 0)
    else
        panel:SetPoint(v .. "LEFT", badge, v .. "RIGHT", C.GAP, 0)
    end
end

-- the cell an adopted button sits in; true while FlareUI itself places one
local placing = false
local function PlaceInCell(frame)
    local cell = frame.FlareUI_BagCell
    if not cell then return end
    placing = true
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", panel, "TOPLEFT", cell[1], cell[2])
    placing = false
end

-- A button another addon moves back onto the minimap goes straight back into the bag, and one its addon
-- re-anchors (on its own events) goes back into its cell
local function KeepAdoptedInBag()
    for frame in pairs(adopted) do
        if not frame.FlareUI_BagHooked then
            frame.FlareUI_BagHooked = true
            hooksecurefunc(frame, "SetParent", function(self, parent)
                if parent ~= panel and adopted[self] and Bag:IsOn() then self:SetParent(panel) end
            end)
            hooksecurefunc(frame, "SetPoint", function(self)
                if placing or not (adopted[self] and Bag:IsOn() and self:GetParent() == panel) then return end
                PlaceInCell(self)
            end)
        end
        if not (panel and panel:IsShown()) and frame:GetParent() ~= panel then frame:SetParent(panel) end
    end
end

function Bag:Layout()
    CollectEntries()
    local count = #entries
    local columns = math.max(1, math.min(C.COLUMNS, count))
    local rows = math.max(1, math.ceil(count / columns))
    local size = Bag.ButtonSize()
    local scale = size / C.BUTTON
    local step = size + C.SPACING
    panel:SetSize(C.PAD * 2 + columns * step - C.SPACING, C.PAD * 2 + rows * step - C.SPACING)
    panel.empty:SetShown(count == 0)
    if count == 0 then panel:SetSize(170, 40) end

    local used = 0
    wipe(cells)
    for i, e in ipairs(entries) do
        local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
        local x, y = C.PAD + col * step, -(C.PAD + row * step)
        local frame
        if e.kind == "frame" then
            -- the addon's own button, moved into the cell
            frame = e.frame
            frame:SetParent(panel)
            -- faded on the map's edge (Only on Mouseover) before the drawer took it: it would sit in its
            -- cell see-through, a blank cell
            if frame.FlareUI_EdgeFaded or (frame.GetAlpha and frame:GetAlpha() < 1) then
                frame.FlareUI_EdgeFaded = nil
                frame:SetAlpha(1)
            end
            -- a button that fixed its own strata and level (SetFixedFrameStrata/Level) would stay under
            -- the panel, dimmed and dead; the drawer holds it until a reload, so they're unfixed here
            if frame.HasFixedFrameStrata and frame:HasFixedFrameStrata() then frame:SetFixedFrameStrata(false) end
            if frame.HasFixedFrameLevel and frame:HasFixedFrameLevel() then frame:SetFixedFrameLevel(false) end
            -- its own strata or a lower level would put it under the panel
            local oldStrata = frame.GetFrameStrata and frame:GetFrameStrata()
            local oldLevel = frame.GetFrameLevel and frame:GetFrameLevel()
            -- (the map's lift hooks on this button would start a full map pass for a button it no longer holds)
            local MMx = ns.Minimap
            -- (under pcall: an error in another addon's hook would leave holdLift set until /reload)
            if MMx then MMx.holdLift = true end
            local ok, err = pcall(function()
                ns.CopyStrata(frame, panel)
                frame:SetFrameLevel(panel:GetFrameLevel() + 2)
            end)
            if MMx then MMx.holdLift = nil end
            if not ok then geterrorhandler()(err) end
            -- its child frames too, by as much: an icon on one would stay under the panel
            -- (Minimap.lua MM.RaiseChildren)
            if ns.Minimap and ns.Minimap.RaiseChildren then ns.Minimap.RaiseChildren(frame, oldStrata, oldLevel) end
            -- another addon's button keeps its own art: scaled with Drawer Button Scale, and its
            -- cell's centre given in its own (scaled) units
            if scale ~= 1 or frame.FlareUI_BagScale then
                frame.FlareUI_BagScale = frame.FlareUI_BagScale or frame:GetScale()
                frame:SetScale(frame.FlareUI_BagScale * scale)
            end
            local k = 1 / frame:GetScale()
            frame.FlareUI_BagCell = { (x + size / 2) * k, (y - size / 2) * k }
            PlaceInCell(frame)
        else
            used = used + 1
            frame = GetIconButton(used)
            Bag.SizeIconButton(frame, size)
            frame.entry = e
            SetIcon(frame.icon, e.kind == "ldb" and e.object.icon or e.data.icon, e.kind == "ldb" and e.object or nil)
            frame:SetAlpha(1)
            frame:ClearAllPoints()
            frame:SetPoint("TOPLEFT", panel, "TOPLEFT", x, y)
            -- back under the drag handles (a dragged icon is lifted)
            frame:SetFrameLevel(panel:GetFrameLevel() + 2)
            frame:Show()
        end
        cells[i] = frame
    end
    for i = used + 1, #buttons do buttons[i]:Hide(); buttons[i].entry = nil end
    -- a drag handle over each cell; clicks and mouse-over pass through to the icon
    for i = 1, count do
        local catcher = Bag.GetCatcher(i)
        if catcher then
            local col, row = (i - 1) % columns, math.floor((i - 1) / columns)
            catcher:ClearAllPoints()
            catcher:SetPoint("TOPLEFT", panel, "TOPLEFT", C.PAD + col * step, -(C.PAD + row * step))
            catcher:SetSize(size, size)
            catcher:SetFrameLevel(panel:GetFrameLevel() + 10)
            catcher:Show()
        end
    end
    for i = count + 1, #catchers do catchers[i]:Hide() end
    Bag.columns = columns
    AnchorPanel()
    KeepAdoptedInBag()
end

--------------------------------------------------
-- 4. DRAG TO REORDER
-- The order is saved by entry id (kind and name), so it holds when addons come and go
--------------------------------------------------
local function CursorInUI()
    local x, y = GetCursorPosition()
    local scale = UIParent:GetEffectiveScale()
    return x / scale, y / scale
end

local function FollowCursor()
    if not drag then return end
    local x, y = CursorInUI()
    local frame = drag.frame
    local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
    frame:ClearAllPoints()
    frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x * k, y * k)
end

local function OnDragStart(self)
    local frame = cells[self.index]
    if not frame then return end
    drag = { from = self.index, frame = frame }
    -- drop on any mouse-up: OnDragStop may never come (cursor leaving the game window)
    panel:RegisterEvent("GLOBAL_MOUSE_UP")
    -- skip the icon's click the mouse-up may still bring
    Bag.justDragged = true
    GameTooltip:Hide()
    frame:SetFrameLevel(panel:GetFrameLevel() + 20)
    panel:SetScript("OnUpdate", FollowCursor)
end

local function OnDragStop()
    if not drag then return end
    panel:SetScript("OnUpdate", nil)
    panel:UnregisterEvent("GLOBAL_MOUSE_UP")
    local from = drag.from
    drag = nil
    -- the cell under the cursor, clamped to the bag
    local x, y = CursorInUI()
    local left, top = panel:GetLeft(), panel:GetTop()
    local step = Bag.ButtonSize() + C.SPACING
    local columns = Bag.columns or 1
    local col = math.max(0, math.min(columns - 1, math.floor((x - left - C.PAD) / step)))
    local row = math.max(0, math.floor((top - y - C.PAD) / step))
    local to = math.max(1, math.min(#entries, row * columns + col + 1))
    if to ~= from then
        local moved = table.remove(entries, from)
        table.insert(entries, to, moved)
        local db = GetDb()
        if db then
            db.bagOrder = {}
            for i, e in ipairs(entries) do db.bagOrder[i] = EntryId(e) end
        end
    end
    C_Timer.After(0, function() Bag.justDragged = nil end)
    Bag:Layout()
end

function Bag.GetCatcher(i)
    local catcher = catchers[i]
    if catcher then catcher.index = i; return catcher end
    -- mouse propagation can't be set in combat: no drag handle until the next open
    if InCombatLockdown() then return nil end
    catcher = CreateFrame("Frame", nil, panel)
    catcher:EnableMouse(true)
    catcher:RegisterForDrag("LeftButton")
    if catcher.SetPropagateMouseClicks then catcher:SetPropagateMouseClicks(true) end
    if catcher.SetPropagateMouseMotion then catcher:SetPropagateMouseMotion(true) end
    catcher:SetScript("OnDragStart", OnDragStart)
    catcher:SetScript("OnDragStop", OnDragStop)
    catcher.index = i
    catchers[i] = catcher
    return catcher
end

function Bag:Toggle()
    if not panel then return end
    if panel:IsShown() then
        panel:Hide()
    else
        self:Layout()
        panel:Show()
    end
end

-- Hover mode: how long the pointer may be away from the badge and the drawer before it closes. A
-- menu an icon opened, or an icon being dragged, keeps it open.
local HOVER_CLOSE = 0.15
local hoverWatch = CreateFrame("Frame")
hoverWatch:Hide()
hoverWatch:SetScript("OnUpdate", function(self, elapsed)
    if not (panel and panel:IsShown()) then self:Hide() return end
    if drag or AnyMenuOpen() or panel:IsMouseOver() or (badgeButton and badgeButton:IsMouseOver()) then
        self.away = 0
        return
    end
    self.away = (self.away or 0) + elapsed
    if self.away >= HOVER_CLOSE then
        self:Hide()
        panel:Hide()
    end
end)

local function OpenOnHover()
    if not (panel and HoverOn()) then return end
    if not panel:IsShown() then
        Bag:Layout()
        panel:Show()
    end
    hoverWatch.away = 0
    hoverWatch:Show()
end

-- The panel's backdrop on any BackdropTemplate frame (also the settings preview's sample)
function Bag.StylePanel(f)
    local bg = LSM:Fetch("background", "Blizzard Dialog Background Dark") or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
    local edge = LSM:IsValid("border", C.BORDER) and LSM:Fetch("border", C.BORDER) or nil
    f:SetBackdrop({ bgFile = bg, edgeFile = edge, tile = false, tileSize = 0,
        edgeSize = ns.BorderEdgeSize(edge, 16), insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(1, 1, 1, C.OPACITY)
    local b = ns.BORDER_COLOR
    f:SetBackdropBorderColor(b.r, b.g, b.b, b.a)
end

local function CreatePanel()
    panel = CreateFrame("Frame", "FlareUI_MinimapBag", UIParent, "BackdropTemplate")
    panel:SetFrameStrata("HIGH")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    Bag.StylePanel(panel)

    panel.empty = panel:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
    panel.empty:SetPoint("CENTER")
    panel.empty:SetText(L["No addon buttons"])

    -- closes on Escape and on a click outside the bag and badge
    tinsert(UISpecialFrames, "FlareUI_MinimapBag")
    panel:SetScript("OnShow", function(self) self:RegisterEvent("GLOBAL_MOUSE_DOWN") end)
    panel:SetScript("OnHide", function(self)
        self:UnregisterEvent("GLOBAL_MOUSE_DOWN")
        -- closed mid-drag: the icon returns to its cell next time
        if drag then drag = nil; Bag.justDragged = nil; self:SetScript("OnUpdate", nil); self:UnregisterEvent("GLOBAL_MOUSE_UP") end
    end)
    panel:SetScript("OnEvent", function(self, event)
        if event == "GLOBAL_MOUSE_UP" then OnDragStop() return end
        -- a press on an addon's menu beside the bag: the menu needs its owner until the click lands
        if AnyMenuOpen() then return end
        if self:IsMouseOver() or (badgeButton and badgeButton:IsMouseOver()) then return end
        self:Hide()
    end)
end

--------------------------------------------------
-- 5. BADGE AND SETUP
--------------------------------------------------
-- The click area over the badge (Blizzard's badge takes no mouse)
local function CreateBadgeButton()
    local badge = MinimapCluster and MinimapCluster.DielFrame
    if not badge then return end
    badgeButton = CreateFrame("Button", nil, badge)
    badgeButton:SetAllPoints(badge)
    badgeButton:SetFrameLevel(badge:GetFrameLevel() + 2)
    badgeButton:RegisterForClicks("LeftButtonUp")
    badgeButton:SetHighlightTexture("Interface\\Minimap\\UI-Minimap-ZoomButton-Highlight", "ADD")
    badgeButton:GetHighlightTexture():SetAlpha(0.65)
    local function HideTooltip(self)
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end
    -- with Open on Mouseover a click still toggles it (a quick close, or a second look)
    badgeButton:SetScript("OnClick", function(self)
        HideTooltip(self)
        Bag:Toggle()
    end)
    badgeButton:SetScript("OnEnter", function(self)
        OpenOnHover()
        if panel:IsShown() then return end
        AnchorTooltip(self)
        GameTooltip:AddLine(L["Addon Button Drawer"])
        GameTooltip:AddLine(L["Every addon's minimap button in one drawer. Click the day/night badge to open it."], 1, 1, 1, true)
        GameTooltip:Show()
    end)
    badgeButton:SetScript("OnLeave", HideTooltip)
    badgeButton:SetScript("OnHide", HideTooltip)
    -- Keep the same highlight while the drawer is open, however it was opened or closed.
    panel:HookScript("OnShow", function()
        badgeButton:LockHighlight()
        HideTooltip(badgeButton)
    end)
    panel:HookScript("OnHide", function() badgeButton:UnlockHighlight() end)
end

-- Blizzard style: Blizzard's addon compartment button as it looks (its atlas, its count
-- of addons, its hover light), our own button in its place under the calendar (Blizzard's stays hidden
-- while the drawer is on, Minimap.lua). The count is the drawer's addons.
local function CreateCompartmentButton()
    local calendar = GameTimeFrame
    if not (MinimapCluster and calendar) then return end
    badgeButton = CreateFrame("Button", "FlareUI_DrawerButton", MinimapCluster)
    badgeButton:SetSize(23, 22)
    badgeButton:SetFrameStrata(calendar:GetFrameStrata())
    badgeButton:SetFrameLevel(calendar:GetFrameLevel() + 1)
    -- under the calendar, as Blizzard's (Camelot Minimap.lua: TOP to the calendar's BOTTOM, 1 up)
    badgeButton:SetPoint("TOP", calendar, "BOTTOM", 0, 1)
    local state = badgeButton:CreateTexture(nil, "ARTWORK")
    state:SetAtlas("ui-hud-minimap-addon-indicator", true)
    state:SetPoint("CENTER")
    local add = badgeButton:CreateTexture(nil, "ARTWORK", nil, 1)
    add:SetAtlas("ui-hud-minimap-addon-indicator", true)
    add:SetPoint("CENTER")
    add:SetBlendMode("ADD")
    add:SetAlpha(0.1)
    add:Hide()
    local text = badgeButton:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    text:SetPoint("CENTER")
    text:SetScale(0.9)
    text:SetText("0")
    badgeButton.Text, badgeButton.Add = text, add
    badgeButton:RegisterForClicks("LeftButtonUp")
    badgeButton:SetScript("OnClick", function() Bag:Toggle() end)
    badgeButton:SetScript("OnEnter", function(self)
        self.Add:SetAlpha(0.1)
        self.Add:Show()
        OpenOnHover()
        if panel and panel:IsShown() then return end
        AnchorTooltip(self)
        GameTooltip:AddLine(L["Addon Button Drawer"])
        GameTooltip:Show()
    end)
    badgeButton:SetScript("OnLeave", function(self) self.Add:Hide() GameTooltip:Hide() end)
    badgeButton:SetScript("OnMouseDown", function(self) self.Add:SetAlpha(0.2) end)
    badgeButton:SetScript("OnMouseUp", function(self) self.Add:SetAlpha(0.1) end)
    -- (a button hidden by Hide on Minimap leaves its place)
    if ns.Minimap and ns.Minimap.ApplyTopBar then ns.Minimap.ApplyTopBar() end
end

-- the open drawer beside the badge again after the player slid or resized the sundial along the map's
-- edge (Minimap.lua MM.Moves): it may now be past the screen's middle
function Bag.Reanchor()
    if panel and panel:IsShown() then AnchorPanel() end
end

-- the compartment button's number: how many addons the drawer holds
function Bag.UpdateCount()
    if badgeButton and badgeButton.Text then badgeButton.Text:SetText(#entries) end
end

-- Sundial off hides the day/night badge (its look only: the game still runs it). The game or another
-- addon setting its opacity again puts it straight back to unseen.
function Bag.ApplyStyle()
    local sun = MinimapCluster and MinimapCluster.DielFrame
    if not sun or Bag.SundialShown() then return end
    local function Keep()
        if sun:GetAlpha() ~= 0 then sun:SetAlpha(0) end
    end
    hooksecurefunc(sun, "SetAlpha", Keep)
    sun:HookScript("OnShow", Keep)
    Keep()
end

function Bag:Init()
    if self.initialized or not self:IsOn() then return end
    local blizzard = Bag.Style() == "blizzard"
    if blizzard then
        if not GameTimeFrame then return end
    elseif not (MinimapCluster and MinimapCluster.DielFrame) then
        return
    end
    self.initialized = true
    CreatePanel()
    if blizzard then CreateCompartmentButton() else CreateBadgeButton() end
    -- LibDBIcon buttons are parked as they are made; other buttons have no signal, so a few sweeps
    -- run while addons finish loading
    local lib = LibDBIcon()
    if lib and lib.RegisterCallback then
        lib.RegisterCallback(Bag, "LibDBIcon_IconCreated", function(_, button, name) ParkIcon(button, name) end)
    end
    local sweepPending, hookedEnhanceQoL, hookedHidingBar = false, nil, nil
    local Sweep
    local function QueueSweep()
        if sweepPending or not self:IsOn() then return end
        sweepPending = true
        C_Timer.After(0, function()
            sweepPending = false
            if self:IsOn() then Sweep() end
        end)
    end
    local function HookCollectors()
        local addon = _G.EnhanceQoL
        local functions = type(addon) == "table" and addon.functions
        if type(functions) == "table" and functions ~= hookedEnhanceQoL
            and type(functions.gatherMinimapButtons) == "function" then
            hookedEnhanceQoL = functions
            hooksecurefunc(functions, "gatherMinimapButtons", function()
                if type(addon.db) == "table" and addon.db.enableMinimapButtonBin then QueueSweep() end
            end)
        end
        local bar = _G.HidingBarAddon
        if type(bar) == "table" and bar ~= hookedHidingBar and type(bar.addMButton) == "function" then
            hookedHidingBar = bar
            hooksecurefunc(bar, "addMButton", QueueSweep)
        end
    end
    Sweep = function()
        HookCollectors()
        ParkAllIcons()
        if panel and panel:IsShown() then
            self:Layout()
        else
            CollectEntries()
            KeepAdoptedInBag()
        end
        Bag.UpdateCount()
    end
    Sweep()
    for _, delay in ipairs({ 0, 0.5, 1.5, 4 }) do C_Timer.After(delay, Sweep) end
    -- an addon loaded later (on demand, or one that waits) gets its button parked too: one sweep a
    -- moment after a burst of loads
    local loads = CreateFrame("Frame")
    local pending = false
    loads:RegisterEvent("ADDON_LOADED")
    loads:RegisterEvent("PLAYER_REGEN_ENABLED")
    loads:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            if not self.hidingBarPending then return end
            self.hidingBarPending = nil
        end
        if pending then return end
        pending = true
        C_Timer.After(0.5, function() pending = false; Sweep() end)
    end)
end

--------------------------------------------------
-- 6. SETTINGS PREVIEW SAMPLE (drawn under the Minimap module's sample)
-- The panel's look and grid with one row of icons: the player's own LibDBIcon icons, only read (no
-- button is parked or adopted), else stand-ins
--------------------------------------------------
local SAMPLE_ICONS = { "Interface\\Icons\\INV_Misc_Bag_08", "Interface\\Icons\\INV_Misc_Book_09",
                       "Interface\\Icons\\INV_Misc_Map_01", "Interface\\Icons\\INV_Misc_Gear_01" }
local FLARE_ICON = "Interface\\AddOns\\FlareUI\\Media\\Art\\Icon.png"

function Bag.CreateSample(parent)
    local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    f.fuiSample = true
    f:EnableMouse(false)
    Bag.StylePanel(f)
    f.icons = {}
    for i = 1, C.COLUMNS do
        local b = Bag.NewIconButton(f)
        b:EnableMouse(false)
        f.icons[i] = b
    end
    return f
end

function Bag.DrawSample(f, preview)
    local objects = {}
    local showFlare = preview and preview.flareIn
    local limit = showFlare and C.COLUMNS - 1 or C.COLUMNS
    local lib, ldb = LibDBIcon(), LibDataBroker()
    if lib and ldb then
        for _, name in ipairs(lib:GetButtonList() or {}) do
            local object = ldb:GetDataObjectByName(name)
            if object and object.icon then
                local isFlare = preview and (name == "FlareUI" or object.icon == FLARE_ICON
                    or StripText(object.label or object.text) == "FlareUI")
                if not isFlare then objects[#objects + 1] = object end
            end
            if #objects >= limit then break end
        end
    end
    local count = (#objects > 0 and #objects or #SAMPLE_ICONS) + (showFlare and 1 or 0)
    local size = preview and preview.buttonSize or C.BUTTON
    local step = size + C.SPACING
    for i, b in ipairs(f.icons) do
        if i <= count then
            local object = objects[i]
            local icon = showFlare and i == count and FLARE_ICON or (object and object.icon or SAMPLE_ICONS[i])
            SetIcon(b.icon, icon, object)
            Bag.SizeIconButton(b, size)
            b:ClearAllPoints()
            b:SetPoint("TOPLEFT", f, "TOPLEFT", C.PAD + (i - 1) * step, -C.PAD)
            b:Show()
        else
            b:Hide()
        end
    end
    local width, height = C.PAD * 2 + count * step - C.SPACING, C.PAD * 2 + size
    f:SetSize(width, height)
    f:Show()
    if not preview then return width, height end
    if Bag.initialized then
        -- The compartment counter covers the entire drawer, including additional rows.
        count = #entries
        for _, e in ipairs(entries) do
            if e.label == "FlareUI" or e.name == "FlareUI" then
                count = count - 1
                break
            end
        end
        if showFlare then count = count + 1 end
    end
    return width, height, count
end
