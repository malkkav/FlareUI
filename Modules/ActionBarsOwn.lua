local _, ns = ...
local L = ns.L

--------------------------------------------------
-- FLAREUI'S OWN ACTION BARS (bars 1-8) AND GRYPHONS
-- Part of the Action Bars module. Bars 1-8 are FlareUI's own frames on LibActionButton-1.0 (BSD, unmodified,
-- Libs/LibActionButton-1.0); Blizzard's bars 1-8 are parked out of sight under FlareUI's hidden parent
-- (Core.lua ns.HideFrameSecurely), and its stance, pet, possess, vehicle and extra bars stay Blizzard's.
--
-- The switch must go unnoticed (Malkkav 12-02): each Edit Mode layout's position, size and settings of
-- Blizzard's bars and gryphons are copied once, the first time that layout is seen (Seed), so the bars come up
-- where they were, as they were. From then on they are set in their own Edit Mode dialogs, with Blizzard's rows
-- under Blizzard's own names, in Blizzard's order.
--
-- Keybinds (way A, Malkkav 12-02): the binds stay on Blizzard's own commands (ACTIONBUTTON1 ...). A key press runs
-- Blizzard's binding, which clicks Blizzard's hidden button: cast on key down and hold to keep casting stay the
-- game's own. So that the hidden button casts what ours shows, bar 1's page is decided once (a secure state driver,
-- Paging) and written onto both. Ours only show the key and the pressed look.
--
-- Not with the Gamepad UI (Blizzard's own bars come back there), nor with another action bar addon.
--------------------------------------------------
local LAB = LibStub("LibActionButton-1.0", true)
local LEM = LibStub("FlareEditMode")

ns.OwnBars = ns.OwnBars or {}
local OB = ns.OwnBars

OB.SIZE = 45            -- a Blizzard bar button's side (ActionButtonTemplate)
OB.MIN_PAD = 2          -- Blizzard's smallest Icon Padding (ActionBarMixin minButtonPadding)
OB.STATES = 40          -- bar 1's pages (the game's vehicle / override / temporary bars sit in the 30s on Forever)
OB.CAP_LEVEL = 501      -- the gryphons over the keybind text (as ActionBars.RaiseEndCaps did for Blizzard's)

-- bar key, Blizzard's bar, its page when the bar has none of its own (bar 1 pages), Edit Mode index
OB.BARS = {
    { key = "bar1", n = 1, blizz = "MainActionBar",       prefix = "ActionButton",              page = 1,  main = true },
    { key = "bar2", n = 2, blizz = "MultiBarBottomLeft",  prefix = "MultiBarBottomLeftButton",  page = 6 },
    { key = "bar3", n = 3, blizz = "MultiBarBottomRight", prefix = "MultiBarBottomRightButton", page = 5 },
    { key = "bar4", n = 4, blizz = "MultiBarRight",       prefix = "MultiBarRightButton",       page = 3 },
    { key = "bar5", n = 5, blizz = "MultiBarLeft",        prefix = "MultiBarLeftButton",        page = 4 },
    { key = "bar6", n = 6, blizz = "MultiBar5",           prefix = "MultiBar5Button",           page = 13 },
    { key = "bar7", n = 7, blizz = "MultiBar6",           prefix = "MultiBar6Button",           page = 14 },
    { key = "bar8", n = 8, blizz = "MultiBar7",           prefix = "MultiBar7Button",           page = 15 },
}
OB.BY_KEY = {}
for _, def in ipairs(OB.BARS) do OB.BY_KEY[def.key] = def end

-- other action bar addons own the bars: FlareUI's stay away
OB.OTHER_ADDONS = { "Bartender4", "Dominos", "ElvUI", "EllesmereUIActionBars", "DaylightUI_ActionBars", "ConsolePort_Bar" }

OB.holders, OB.buttons = {}, {}

--------------------------------------------------
-- 1. WHEN
--------------------------------------------------
local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.actionbars
end

function OB.OtherAddon()
    if not (C_AddOns and C_AddOns.IsAddOnLoaded) then return nil end
    for _, name in ipairs(OB.OTHER_ADDONS) do
        if C_AddOns.IsAddOnLoaded(name) then return name end
    end
end

-- FlareUI's bars for this session: decided once, when they are built (a reload switches)
function OB.Wanted()
    local db = GetDb()
    if not (LAB and db and db.enabled) then return false end
    if db.ownBars == false then return false end      -- (/fui ownbars off: Blizzard's bars, for comparing)
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return false end
    if OB.OtherAddon() then return false end
    return true
end

function OB.Active() return OB.built == true end

-- a bar's 12 buttons (FlareUI's), or nil while Blizzard's bars are in use
function OB.Buttons(key)
    return OB.built and OB.buttons[key] or nil
end

function OB.Holder(key)
    return OB.built and OB.holders[key] or nil
end

--------------------------------------------------
-- 2. SETTINGS, PER EDIT MODE LAYOUT
-- Each layout keeps every bar's and gryphon's spot and settings (actionbars.ownLayouts, a layout with none of its own
-- reads the profile's home layout's: ProfileLayout.lua). Blizzard's values are copied once per layout (Seed).
--------------------------------------------------
function OB.Store(layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.ownLayouts = db.ownLayouts or {}
    return ns.LayoutHome(db.ownLayouts, layoutName)
end

-- Blizzard's defaults for a bar with nothing copied (EditModePresetLayouts: Modern)
function OB.Defaults(def)
    local vertical = def.key == "bar4" or def.key == "bar5"
    return { horizontal = not vertical, rows = 1, icons = 12, size = 100, padding = OB.MIN_PAD, hideArt = false,
             hideScroll = false, visible = "Always", alwaysShow = true }
end

function OB.Settings(def, layoutName)
    local store = OB.Store(layoutName)
    local s = store and store[def.key]
    if type(s) ~= "table" then s = OB.Defaults(def) end
    return s
end

-- the point of a rect (in UIParent's units) and its offset from the same point of UIParent
function OB.PointOffset(point, left, bottom, width, height)
    local pw, ph = UIParent:GetSize()
    local x, y
    if point:find("LEFT") then x = left elseif point:find("RIGHT") then x = left + width - pw
    else x = left + width / 2 - pw / 2 end
    if point:find("BOTTOM") then y = bottom elseif point:find("TOP") then y = bottom + height - ph
    else y = bottom + height / 2 - ph / 2 end
    return x, y
end

-- a frame's rect in UIParent's units, or nil
local function ScreenRect(frame)
    if not (frame and frame.GetRect) then return nil end
    local ok, left, bottom, width, height = pcall(frame.GetRect, frame)
    if not (ok and type(left) == "number" and type(width) == "number" and width > 0) then return nil end
    local k = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
    return left * k, bottom * k, width * k, height * k
end

local function SettingBool(bar, setting)
    if not (setting and bar.GetSettingValueBool) then return nil end
    local ok, value = pcall(bar.GetSettingValueBool, bar, setting)
    if ok and type(value) == "boolean" then return value end
end

-- Blizzard's bar as it stands now (Edit Mode has applied the active layout to it, parked or not)
function OB.ReadBlizzard(def)
    local bar = _G[def.blizz]
    if not bar then return nil end
    local s = OB.Defaults(def)
    if bar.isHorizontal ~= nil then s.horizontal = bar.isHorizontal and true or false end
    if type(bar.numRows) == "number" then s.rows = bar.numRows end
    if type(bar.numButtonsShowable) == "number" then s.icons = bar.numButtonsShowable end
    if type(bar.buttonPadding) == "number" then s.padding = math.max(OB.MIN_PAD, bar.buttonPadding) end
    local first = bar.actionButtons and bar.actionButtons[1]
    if first and first.container then s.size = math.floor(first.container:GetScale() * 100 + 0.5) end
    s.hideArt = bar.hideBarArt and true or false
    if type(bar.visibility) == "string" then s.visible = bar.visibility end
    local E = Enum.EditModeActionBarSetting
    local always = E and SettingBool(bar, E.AlwaysShowButtons)
    if always ~= nil then s.alwaysShow = always end
    if def.main then
        local scroll = E and SettingBool(bar, E.HideBarScrolling)
        if scroll ~= nil then s.hideScroll = scroll end
    end
    local left, bottom, width, height = ScreenRect(bar)
    if left then
        local point = bar:GetPoint(1)
        if type(point) ~= "string" or point == "" then point = "CENTER" end
        s.point = point
        s.x, s.y = OB.PointOffset(point, left, bottom, width, height)
    end
    return s
end

-- a gryphon (each is its own Edit Mode system on Forever): its art's place and size, and Hidden
OB.CAPS = { { key = "capLeft", cap = "LeftEndCap", side = "Left" }, { key = "capRight", cap = "RightEndCap", side = "Right" } }
function OB.ReadCap(c)
    local caps = _G.MainActionBar and _G.MainActionBar.EndCaps
    local cap = caps and caps[c.cap]
    if not cap then return nil end
    local art = cap.Texture or cap
    local left, bottom, width, height = ScreenRect(art)
    if not left then return nil end
    local s = { point = "BOTTOMLEFT", w = width, h = height }
    s.x, s.y = OB.PointOffset("BOTTOMLEFT", left, bottom, width, height)
    local E = Enum.EditModeMainActionBarEndCapSetting
    local hidden = E and SettingBool(cap, E.Hidden)
    s.hidden = hidden or false
    return s
end

-- the first time a layout is seen, Blizzard's bars and gryphons are copied into it (only with the layout's name
-- known: Blizzard's bars then stand as that layout has them)
function OB.Seed(layoutName)
    layoutName = layoutName or LEM:GetActiveLayoutName()
    if not layoutName then return end
    local store = OB.Store(layoutName)
    if not store then return end
    for _, def in ipairs(OB.BARS) do
        if rawget(store, def.key) == nil then
            local s = OB.ReadBlizzard(def)
            if s and s.point then store[def.key] = s end
        end
    end
    for _, c in ipairs(OB.CAPS) do
        if rawget(store, c.key) == nil then
            local s = OB.ReadCap(c)
            if s then store[c.key] = s end
        end
    end
end

--------------------------------------------------
-- 3. BUILDING
--------------------------------------------------
-- LibActionButton's look: FlareUI's own fonts and colours go on afterwards (ActionBars.lua)
local function ButtonConfig(def, i)
    return {
        outOfRangeColoring = "button",
        tooltip = "enabled",
        showGrid = true,
        colors = { range = { 0.8, 0.1, 0.1 }, mana = { 0.5, 0.5, 1.0 } },
        hideElements = { macro = false, hotkey = false, equipped = false, border = false, borderIfEmpty = false },
        keyBoundTarget = def.command and (def.command .. i) or false,
        keyBoundClickButton = "LeftButton",
        flyoutDirection = "UP",
        text = {
            hotkey = { font = { font = false, size = 14, flags = "OUTLINE" }, color = { 0.75, 0.75, 0.75 },
                position = { anchor = "TOPRIGHT", relAnchor = "TOPRIGHT", offsetX = -2, offsetY = -4 }, justifyH = "RIGHT" },
            count = { font = { font = false, size = 16, flags = "OUTLINE" }, color = { 1, 1, 1 },
                position = { anchor = "BOTTOMRIGHT", relAnchor = "BOTTOMRIGHT", offsetX = -2, offsetY = 4 }, justifyH = "RIGHT" },
            macro = { font = { font = false, size = 10, flags = "OUTLINE" }, color = { 1, 1, 1 },
                position = { anchor = "BOTTOM", relAnchor = "BOTTOM", offsetX = 0, offsetY = 2 }, justifyH = "CENTER" },
        },
    }
end
OB.ButtonConfig = ButtonConfig

-- Blizzard's own button of the same place: its binding command and page are read off it
local function BlizzardButton(def, i) return _G[def.prefix .. i] end

local function MakeBar(def)
    local bar = _G[def.blizz]
    -- its page: the one Blizzard's bar has (MultiActionBars.xml), else the table's
    local page = bar and tonumber(bar:GetAttribute("actionpage")) or def.page
    def.page = page
    local first = BlizzardButton(def, 1)
    def.command = first and first.commandName and first.commandName:gsub("%d+$", "") or nil
    def.label = (bar and bar.GetSystemName and select(2, pcall(bar.GetSystemName, bar))) or (L["Action Bar"] .. " " .. def.n)
    if type(def.label) ~= "string" then def.label = L["Action Bar"] .. " " .. def.n end

    -- the Edit Mode frame (plain), the grid inside it (the secure header, scaled by Icon Size)
    local holder = CreateFrame("Frame", "FlareUI_ActionBar" .. def.n, UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(50)
    holder:SetSize(1, 1)
    holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 2 + (def.n - 1) * 48)
    holder.def = def
    holder.editModeName = def.label
    local grid = CreateFrame("Frame", "FlareUI_ActionBar" .. def.n .. "Grid", holder, "SecureHandlerStateTemplate")
    grid:SetPoint("BOTTOMLEFT")
    grid:SetSize(1, 1)
    holder.grid = grid
    -- the grid's own extent (the art and dividers hang off it)
    grid.box = CreateFrame("Frame", nil, grid)
    holder.slots = {}
    local buttons = {}
    for i = 1, 12 do
        local slot = CreateFrame("Frame", nil, grid)
        slot:SetSize(OB.SIZE, OB.SIZE)
        holder.slots[i] = slot
        local button = LAB:CreateButton(i, "FlareUI_ActionBar" .. def.n .. "Button" .. i, grid, ButtonConfig(def, i))
        button:SetPoint("CENTER", slot, "CENTER")
        button.flareBar = def.key
        button.flareIndex = i
        button.bar = holder          -- (Blizzard's UpdateButtonArt reads bar.hideBarArt)
        local twin = BlizzardButton(def, i)
        button.commandName = twin and twin.commandName or nil
        button.flareTwin = twin
        OB.SetupQuickKeybind(button)
        if def.main then
            -- every page written at once (SetState would update the button once per page)
            for state = 1, OB.STATES do
                local slotID = (state - 1) * 12 + i
                button:SetStateFromHandlerInsecure(state, "action", slotID)
                button:SetAttribute("labtype-" .. state, "action")
                button:SetAttribute("labaction-" .. state, slotID)
            end
            button:SetState(0, "action", i)
        else
            button:SetState(0, "action", (page - 1) * 12 + i)
        end
        buttons[i] = button
    end
    OB.holders[def.key], OB.buttons[def.key] = holder, buttons
    holder.actionButtons = buttons   -- (Visibility.lua fades, dims the texts and takes the mouse by this list)
    return holder
end

--------------------------------------------------
-- 4. LAYOUT (Blizzard's grid: ActionBarMixin:UpdateGridLayout)
-- Buttons in rows (horizontal: from the bottom left, the next row above) or columns (vertical: from the top
-- left, the next column to the right), stride = ceil(icons / rows), Icon Padding between. Icon Size scales the
-- grid (Blizzard scales each button's container the same).
--------------------------------------------------
function OB.GridSize(s)
    local icons = math.max(1, math.min(12, tonumber(s.icons) or 12))
    local rows = math.max(1, math.min(4, tonumber(s.rows) or 1))
    local stride = math.ceil(icons / rows)
    local lines = math.ceil(icons / stride)
    local pad = math.max(OB.MIN_PAD, tonumber(s.padding) or OB.MIN_PAD)
    local long = stride * OB.SIZE + (stride - 1) * pad
    local short = lines * OB.SIZE + (lines - 1) * pad
    if s.horizontal ~= false then return long, short, stride, pad, icons end
    return short, long, stride, pad, icons
end

-- slot i's offset from the grid's corner (BOTTOMLEFT for rows, TOPLEFT for columns)
function OB.SlotOffset(s, i, stride, pad)
    local along, across = (i - 1) % stride, math.floor((i - 1) / stride)
    local step = OB.SIZE + pad
    if s.horizontal ~= false then return "BOTTOMLEFT", along * step, across * step end
    return "TOPLEFT", across * step, -along * step
end

local function Layout(def, layoutName)
    local holder = OB.holders[def.key]
    if not holder then return end
    if InCombatLockdown() then OB.pending = true return end
    local s = OB.Settings(def, layoutName)
    local scale = math.max(0.5, math.min(2, (tonumber(s.size) or 100) / 100))
    local grid = holder.grid
    grid:SetScale(scale)
    local w, h, stride, pad, icons = OB.GridSize(s)
    grid:SetSize(w, h)
    grid.box:ClearAllPoints()
    grid.box:SetAllPoints(grid)
    for i, slot in ipairs(holder.slots) do
        slot:ClearAllPoints()
        local point, x, y = OB.SlotOffset(s, i, stride, pad)
        slot:SetPoint(point, grid, point, x, y)
        local button = OB.buttons[def.key][i]
        if i <= icons then
            button:Show()
        else
            button:Hide()
        end
    end
    holder:SetSize(w * scale, h * scale)
    holder:ClearAllPoints()
    if s.point then
        holder:SetPoint(s.point, UIParent, s.point, s.x or 0, s.y or 0)
    else
        holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 2 + (def.n - 1) * 48)
    end
    holder.hideBarArt = def.main and s.hideArt or (not def.main)
    holder.layoutSettings = s
    holder.visibility = (not def.main) and (s.visible or "Always") or nil   -- (Visibility.lua's "Bar Visible above" line)
    -- Blizzard's slot art: bar 1 with its art, the others plain (UpdateButtonArt reads bar.hideBarArt)
    for _, button in ipairs(OB.buttons[def.key]) do
        if button.UpdateButtonArt then button:UpdateButtonArt() end
        local config = button.config
        if config and config.showGrid ~= ((s.alwaysShow ~= false) or OB.editing) then
            config.showGrid = (s.alwaysShow ~= false) or OB.editing or false
            button:UpdateConfig(config)
        end
    end
    if def.main then OB.MainArt(holder, s, scale) end
    OB.UpdateVisibility(def)
end
OB.Layout = Layout

function OB.LayoutAll(layoutName)
    for _, def in ipairs(OB.BARS) do Layout(def, layoutName) end
    OB.LayoutCaps(layoutName)
    if ns.ActionBars and ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
end

--------------------------------------------------
-- 5. BAR 1'S ART: Blizzard's frame behind the buttons, the dividers between them, the page number
-- (MainActionBar.xml: BorderArt, UpdateDividers, ActionBarPageNumber). Shown as Blizzard shows them:
-- the art and dividers without Hide Bar Art, dividers on one row with the smallest padding only.
--------------------------------------------------
function OB.MainArt(holder, s, scale)
    local grid = holder.grid
    if not holder.borderArt then
        local art = grid:CreateTexture(nil, "BACKGROUND", nil, -3)
        art:SetAtlas("UI-HUD-ActionBar-Frame")
        art:SetPoint("TOPLEFT", grid.box, "TOPLEFT", -6, 6)
        art:SetPoint("BOTTOMRIGHT", grid.box, "BOTTOMRIGHT", 4, -5)
        holder.borderArt = art
        holder.dividers = {}
    end
    local showArt = not s.hideArt
    holder.borderArt:SetShown(showArt)
    -- dividers: one before each shown button after the first
    for _, d in ipairs(holder.dividers) do d:Hide() end
    local wantDividers = showArt and (tonumber(s.rows) or 1) <= 1 and (tonumber(s.padding) or OB.MIN_PAD) <= OB.MIN_PAD
    if wantDividers then
        local template = (s.horizontal ~= false) and "HorizontalDividerTemplate" or "VerticalDividerTemplate"
        local n = 0
        local buttons = OB.buttons[holder.def.key]
        for i = 2, math.min(12, tonumber(s.icons) or 12) do
            local button = buttons[i]
            n = n + 1
            local d = holder.dividers[n]
            if not d or d.flareTemplate ~= template then
                if d then d:Hide() end
                d = CreateFrame("Frame", nil, grid, template)
                d.flareTemplate = template
                holder.dividers[n] = d
            end
            d:ClearAllPoints()
            if s.horizontal ~= false then
                d:SetPoint("TOP", button, "TOP", 0, 0)
                d:SetPoint("BOTTOM", button, "BOTTOM", 0, 0)
                d:SetPoint("RIGHT", button, "LEFT", 5, 0)
            else
                d:SetPoint("LEFT", button, "LEFT", 0, 0)
                d:SetPoint("RIGHT", button, "RIGHT", 0, 0)
                d:SetPoint("BOTTOM", button, "TOP", 0, -5)
            end
            d:Show()
        end
    end
    -- the page number and its arrows: Blizzard's own (its arrows page the bar for us), moved onto ours
    local pager = _G.MainActionBar and _G.MainActionBar.ActionBarPageNumber
    if pager then
        if pager:GetParent() ~= holder then pager:SetParent(holder) end
        pager:ClearAllPoints()
        pager:SetPoint("BOTTOMRIGHT", holder, "BOTTOMLEFT", -4 * scale, 9 * scale)
        pager:SetScale(scale < 1 and scale or 1)
        pager:SetFrameLevel(OB.CAP_LEVEL + 1)
        for _, arrow in ipairs({ pager.UpButton, pager.DownButton }) do
            if arrow then arrow:SetFrameLevel(OB.CAP_LEVEL + 2) end
        end
        pager:SetShown(not s.hideScroll)
    end
end

--------------------------------------------------
-- 6. SHOWN OR NOT: a state driver per bar (Blizzard's Bar Visible: Always, In Combat, Out of Combat, Hidden) for a
-- bar the game has switched on (Options > Action Bars: bars 2-8; Blizzard keeps isShownExternal current while
-- its bar is parked). Edit Mode shows every bar.
--------------------------------------------------
function OB.BarOn(def)
    if def.main then return true end
    local bar = _G[def.blizz]
    if not bar then return false end
    if bar.isShownExternal ~= nil then return bar.isShownExternal and true or false end
    return true
end

function OB.VisibilityDriver(def, s)
    if OB.editing then return "show" end
    if not OB.BarOn(def) then return "hide" end
    local base = def.main and "[petbattle] hide; " or "[petbattle][vehicleui][overridebar] hide; "
    local visible = s and s.visible or "Always"
    if def.main or visible == "Always" then return base .. "show" end
    if visible == "InCombat" then return base .. "[combat] show; hide" end
    if visible == "OutOfCombat" then return base .. "[combat] hide; show" end
    return "hide"
end

function OB.UpdateVisibility(def)
    local holder = OB.holders[def.key]
    if not holder or not OB.swapped then return end   -- (Blizzard's bars still up: Activate)
    if InCombatLockdown() then OB.pending = true return end
    local driver = OB.VisibilityDriver(def, holder.layoutSettings)
    if holder.flareDriver == driver then return end
    holder.flareDriver = driver
    RegisterStateDriver(holder, "visibility", driver)
end

function OB.UpdateVisibilityAll()
    for _, def in ipairs(OB.BARS) do OB.UpdateVisibility(def) end
end

--------------------------------------------------
-- 7. BAR 1'S PAGE (secure): one state driver in the game's order (override, vehicle, possess, temporary
-- shapeshift, a page picked by hand, then forms and stances), with FlareUI's Keep Page 1 and druid form clauses
-- (ActionBars.ClassPagingClauses) before the page picked by hand. The page goes to FlareUI's buttons (their state)
-- and onto Blizzard's hidden bar 1 ("actionpage", read by its click: SecureActionButtonMixin:CalculateAction).
--------------------------------------------------
OB.PAGE_SNIPPET = [[
    local page = newstate
    if page == "special" or page == "bonus" then
        if HasVehicleActionBar() then page = GetVehicleBarIndex()
        elseif HasOverrideActionBar() then page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar() then page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar() and GetActionBarPage() == 1 then page = GetBonusBarIndex()
        else page = GetActionBarPage() end
    end
    page = tonumber(page) or 1
    self:SetAttribute("flare-page", page)
    control:ChildUpdate("state", page)
    for i = 1, 12 do
        local twin = self:GetFrameRef("twin" .. i)
        if twin then twin:SetAttribute("actionpage", page) end
    end
]]

function OB.PageDriver()
    local clauses = ns.ActionBars and ns.ActionBars.ClassPagingClauses and ns.ActionBars.ClassPagingClauses() or ""
    if clauses ~= "" then clauses = clauses .. "; " end
    return "[overridebar] special; [vehicleui] special; [possessbar] special; [shapeshift] special; [bonusbar:5] special; "
        .. clauses
        .. "[bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
        .. "[bonusbar:1] bonus; [bonusbar:2] bonus; [bonusbar:3] bonus; [bonusbar:4] bonus; 1"
end

function OB.ApplyPaging()
    local holder = OB.holders.bar1
    if not holder then return end
    if InCombatLockdown() then OB.pending = true return end
    local grid = holder.grid
    if not grid.flarePager then
        grid.flarePager = true
        local def = OB.BY_KEY.bar1
        for i = 1, 12 do
            local twin = BlizzardButton(def, i)
            if twin then grid:SetFrameRef("twin" .. i, twin) end
        end
        grid:SetAttribute("_onstate-page", OB.PAGE_SNIPPET)
    end
    local driver = OB.PageDriver()
    -- emptied first, so the page is written even when the state didn't change
    grid:SetAttribute("state-page", nil)
    RegisterStateDriver(grid, "page", driver)
    OB.pageDriver = driver
end

--------------------------------------------------
-- 8. KEYBINDS: Blizzard's bindings press its hidden buttons; ours show the press
--------------------------------------------------
local function Pressed(def, id, down)
    local buttons = OB.buttons[def.key]
    local button = buttons and buttons[id]
    if not button then return end
    pcall(button.SetButtonState, button, down and "PUSHED" or "NORMAL")
end

function OB.HookPresses()
    if OB.pressHooked then return end
    OB.pressHooked = true
    if _G.ActionButtonDown then
        hooksecurefunc("ActionButtonDown", function(id) Pressed(OB.BY_KEY.bar1, id, true) end)
        hooksecurefunc("ActionButtonUp", function(id) Pressed(OB.BY_KEY.bar1, id, false) end)
    end
    if _G.MultiActionButtonDown then
        local byBar = {}
        for _, def in ipairs(OB.BARS) do byBar[def.blizz] = def end
        hooksecurefunc("MultiActionButtonDown", function(barName, id)
            local def = byBar[barName]
            if def then Pressed(def, id, true) end
        end)
        hooksecurefunc("MultiActionButtonUp", function(barName, id)
            local def = byBar[barName]
            if def then Pressed(def, id, false) end
        end)
    end
end

-- Quick Keybind (Blizzard's Game Menu > Edit Mode > Quick Keybind Mode): pointing at one of our buttons picks its
-- Blizzard command (commandName) as Blizzard's own buttons do; the highlight shows on ours with Blizzard's
local function QuickHighlight(button)
    local tex = button.QuickKeybindHighlightTexture
    if not tex then
        tex = button:CreateTexture(nil, "OVERLAY", nil, 7)
        tex:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
        tex:SetBlendMode("ADD")
        tex:SetAlpha(0.4)
        tex:SetAllPoints(button)
        tex:Hide()
        button.QuickKeybindHighlightTexture = tex
    end
    return tex
end

local function InQuickKeybind()
    return KeybindFrames_InQuickKeybindMode and KeybindFrames_InQuickKeybindMode() and QuickKeybindButtonTemplateMixin and true or false
end

function OB.SetupQuickKeybind(button)
    QuickHighlight(button)
    button:HookScript("OnEnter", function(self)
        if not (InQuickKeybind() and self.commandName) then return end
        if not self.QuickKeybindButtonSetTooltip then Mixin(self, QuickKeybindButtonTemplateMixin) end
        QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnEnter(self)
    end)
    button:HookScript("OnLeave", function(self)
        if not (QuickKeybindButtonTemplateMixin and self.QuickKeybindButtonSetTooltip) then return end
        QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnLeave(self)
    end)
end

function OB.HookQuickKeybind()
    if OB.quickHooked or not (ActionButtonUtil and ActionButtonUtil.SetAllQuickKeybindButtonHighlights) then return end
    OB.quickHooked = true
    hooksecurefunc(ActionButtonUtil, "SetAllQuickKeybindButtonHighlights", function(show)
        for _, def in ipairs(OB.BARS) do
            for _, button in ipairs(OB.buttons[def.key] or {}) do
                local tex = QuickHighlight(button)
                tex:SetShown(show and true or false)
                if show then tex:SetAlpha(0.5) end
            end
        end
    end)
end

--------------------------------------------------
-- 9. THE GRYPHONS (Malkkav 12-02): drawn by FlareUI from the game's own art (file 7948326, the action bar sheet;
-- nothing of Blizzard's is shipped): gryphons for the Alliance, wyverns for the Horde, none when neutral (Blizzard's
-- MainActionBarMixin:UpdateEndCaps). Each keeps its own spot and Hidden per layout, and they go with Hide Bar Art,
-- as Blizzard's did. Over the keybind text, always.
--------------------------------------------------
OB.CAP_ART = 7948326
OB.CAP_COORDS = {
    Alliance = { Left = { 0.000977, 0.469727, 0.000977, 0.274414 }, Right = { 0.471680, 0.940430, 0.000977, 0.274414 } },
    Horde    = { Left = { 0.000977, 0.469727, 0.276367, 0.549805 }, Right = { 0.471680, 0.940430, 0.276367, 0.549805 } },
}
OB.CAP_W, OB.CAP_H = 120, 70   -- (240 x 140 at the sheet's double size) until a layout gives its own

function OB.CapCoords(side, faction)
    local set = OB.CAP_COORDS[faction]
    return set and set[side] or nil
end

local function MakeCap(c)
    local frame = CreateFrame("Frame", "FlareUI_Gryphon" .. c.side, UIParent)
    frame:SetFrameStrata("MEDIUM")
    frame:SetFrameLevel(OB.CAP_LEVEL)
    frame:SetSize(OB.CAP_W, OB.CAP_H)
    frame.editModeName = c.side == "Left" and L["Left Gryphon"] or L["Right Gryphon"]
    local tex = frame:CreateTexture(nil, "ARTWORK")
    tex:SetAllPoints(frame)
    tex:SetTexture(OB.CAP_ART)
    frame.Texture = tex
    frame.capDef = c
    OB.caps = OB.caps or {}
    OB.caps[c.key] = frame
    return frame
end

function OB.Cap(key) return OB.built and OB.caps and OB.caps[key] or nil end

function OB.LayoutCaps(layoutName)
    if not OB.caps then return end
    local faction = UnitFactionGroup("player")
    local store = OB.Store(layoutName)
    local main = OB.Settings(OB.BY_KEY.bar1, layoutName)
    for _, c in ipairs(OB.CAPS) do
        local frame = OB.caps[c.key]
        local s = store and store[c.key]
        if type(s) ~= "table" then s = {} end
        frame:SetSize(s.w or OB.CAP_W, s.h or OB.CAP_H)
        frame:ClearAllPoints()
        if s.point then
            frame:SetPoint(s.point, UIParent, s.point, s.x or 0, s.y or 0)
        else
            local bar = OB.holders.bar1
            if c.side == "Left" then
                frame:SetPoint("BOTTOMRIGHT", bar, "BOTTOMLEFT", 30, -10)
            else
                frame:SetPoint("BOTTOMLEFT", bar, "BOTTOMRIGHT", -30, -10)
            end
        end
        local coords = OB.CapCoords(c.side, faction)
        if coords then frame.Texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
        frame.capHidden = s.hidden and true or false
        local show = OB.swapped and (OB.editing or (coords ~= nil and not s.hidden and not main.hideArt))
        frame:SetShown(show and true or false)
    end
end

--------------------------------------------------
-- 10. EDIT MODE: each bar its own frame, with Blizzard's rows (its own names and order: EditModeSettingDisplayInfo)
-- and FlareUI's Fading after them (Visibility.lua). Number of Icons goes down to 1 (#245).
--------------------------------------------------
local function SetSetting(def, field, value)
    local store = OB.Store()
    if not store then return end
    local s = rawget(store, def.key)
    if type(s) ~= "table" then
        s = {}
        for k, v in pairs(OB.Settings(def)) do s[k] = v end
        store[def.key] = s
    end
    s[field] = value
    Layout(def)
    if ns.ActionBars and ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
    if def.main then OB.LayoutCaps() end
end

local function GetSetting(def, field, fallback)
    local s = OB.Settings(def)
    local value = s[field]
    if value == nil then return fallback end
    return value
end

function OB.BarSettings(def)
    local T = LEM.SettingType
    local function G(name, fallback) return _G[name] or fallback end
    local rows = {
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION", L["Orientation"]), kind = T.Dropdown, default = "h",
          values = {
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL", L["Horizontal"]), value = "h", isRadio = true },
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL", L["Vertical"]), value = "v", isRadio = true },
          },
          get = function() return GetSetting(def, "horizontal", true) == false and "v" or "h" end,
          set = function(_, value) SetSetting(def, "horizontal", value ~= "v") end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ROWS", L["# of Rows"]), kind = T.Slider, default = 1,
          minValue = 1, maxValue = 4, valueStep = 1,
          get = function() return GetSetting(def, "rows", 1) end,
          set = function(_, value) SetSetting(def, "rows", value) end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ICONS", L["# of Icons"]), kind = T.Slider, default = 12,
          minValue = 1, maxValue = 12, valueStep = 1,
          get = function() return GetSetting(def, "icons", 12) end,
          set = function(_, value) SetSetting(def, "icons", value) end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE", L["Icon Size"]), kind = T.Slider, default = 100,
          minValue = 50, maxValue = 200, valueStep = 10,
          formatter = function(value) return value end,
          get = function() return GetSetting(def, "size", 100) end,
          set = function(_, value) SetSetting(def, "size", value) end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_PADDING", L["Icon Padding"]), kind = T.Slider, default = OB.MIN_PAD,
          minValue = OB.MIN_PAD, maxValue = 10, valueStep = 1,
          get = function() return GetSetting(def, "padding", OB.MIN_PAD) end,
          set = function(_, value) SetSetting(def, "padding", value) end },
    }
    if not def.main then
        rows[#rows + 1] = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING", L["Bar Visible"]), kind = T.Dropdown, default = "Always",
          values = {
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_ALWAYS", L["Always"]), value = "Always", isRadio = true },
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_IN_COMBAT", L["In Combat"]), value = "InCombat", isRadio = true },
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_OUT_OF_COMBAT", L["Out of Combat"]), value = "OutOfCombat", isRadio = true },
              { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_VISIBLE_SETTING_HIDDEN", L["Hidden"]), value = "Hidden", isRadio = true },
          },
          get = function() return GetSetting(def, "visible", "Always") end,
          set = function(_, value) SetSetting(def, "visible", value) end }
    end
    rows[#rows + 1] = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ALWAYS_SHOW_BUTTONS", L["Always Show Buttons"]), kind = T.Checkbox, default = true,
        get = function() return GetSetting(def, "alwaysShow", true) ~= false end,
        set = function(_, value) SetSetting(def, "alwaysShow", value and true or false) end }
    if def.main then
        rows[#rows + 1] = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_HIDE_BAR_ART", L["Hide Bar Art"]), kind = T.Checkbox, default = false,
            get = function() return GetSetting(def, "hideArt", false) and true or false end,
            set = function(_, value) SetSetting(def, "hideArt", value and true or false) end }
        rows[#rows + 1] = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_HIDE_BAR_SCROLLING", L["Hide Bar Scrolling"]), kind = T.Checkbox, default = false,
            get = function() return GetSetting(def, "hideScroll", false) and true or false end,
            set = function(_, value) SetSetting(def, "hideScroll", value and true or false) end }
    end
    return rows
end

local function CapSettings(c)
    local T = LEM.SettingType
    return {
        { name = _G.HUD_EDIT_MODE_SETTING_END_CAP_HIDDEN or L["Hidden"], kind = T.Checkbox, default = false,
          get = function()
              local store = OB.Store()
              local s = store and store[c.key]
              return type(s) == "table" and s.hidden and true or false
          end,
          set = function(_, value)
              local store = OB.Store()
              if not store then return end
              local s = rawget(store, c.key)
              if type(s) ~= "table" then
                  s = {}
                  local from = store[c.key]
                  if type(from) == "table" then for k, v in pairs(from) do s[k] = v end end
                  store[c.key] = s
              end
              s.hidden = value and true or false
              OB.LayoutCaps()
          end },
    }
end

local function OnBarMoved(holder, layoutName, point, x, y)
    local def = holder.def
    local store = OB.Store(layoutName)
    if not (def and store) then return end
    local s = rawget(store, def.key)
    if type(s) ~= "table" then
        s = {}
        for k, v in pairs(OB.Settings(def, layoutName)) do s[k] = v end
        store[def.key] = s
    end
    s.point, s.x, s.y = point, math.floor(x + 0.5), math.floor(y + 0.5)
end

local function OnCapMoved(frame, layoutName, point, x, y)
    local c = frame.capDef
    local store = OB.Store(layoutName)
    if not (c and store) then return end
    local s = rawget(store, c.key)
    if type(s) ~= "table" then
        s = {}
        local from = store[c.key]
        if type(from) == "table" then for k, v in pairs(from) do s[k] = v end end
        store[c.key] = s
    end
    s.point, s.x, s.y = point, math.floor(x + 0.5), math.floor(y + 0.5)
    s.w, s.h = frame:GetSize()
end

function OB.AddEditMode()
    for _, def in ipairs(OB.BARS) do
        local holder = OB.holders[def.key]
        LEM:AddFrame(holder, OnBarMoved, { point = "BOTTOM", x = 0, y = 2 + (def.n - 1) * 48 }, def.label)
        LEM:AddFrameSettings(holder, OB.BarSettings(def))
    end
    for _, c in ipairs(OB.CAPS) do
        local frame = OB.caps[c.key]
        LEM:AddFrame(frame, OnCapMoved, { point = "BOTTOM", x = c.side == "Left" and -300 or 300, y = 0 }, frame.editModeName)
        LEM:AddFrameSettings(frame, CapSettings(c))
    end
    -- a layout loaded or switched: a moment later, once Blizzard has applied it to its own bars (copied from)
    LEM:RegisterCallback("layout", function(layoutName)
        C_Timer.After(0.1, function() OB.Activate(layoutName) end)
    end)
    LEM:RegisterCallback("enter", function()
        OB.editing = true
        OB.LayoutAll()
        OB.UpdateVisibilityAll()
    end)
    LEM:RegisterCallback("exit", function()
        OB.editing = false
        OB.LayoutAll()
        OB.UpdateVisibilityAll()
    end)
end

--------------------------------------------------
-- 11. BUILD (from ActionBars:Init, out of combat) AND ACTIVATE (each layout: its copy first, then the swap)
--------------------------------------------------
-- The layout is known: copied once if new, Blizzard's bars and gryphons parked (the first time), ours laid out
-- and shown. Waits for the game's own settings (UI scale, bars switched on) and for a fight to end.
function OB.Activate(layoutName)
    if not OB.built then return end
    if InCombatLockdown() then OB.pending = true return end
    layoutName = layoutName or LEM:GetActiveLayoutName()
    if not layoutName then return end
    if ns.SettingsReady and not ns.SettingsReady() then
        if not OB.activateHeld then
            OB.activateHeld = true
            ns.AfterSettingsLoaded(function() OB.activateHeld = nil OB.Activate() end)
        end
        return
    end
    OB.Seed(layoutName)
    if not OB.swapped then
        OB.swapped = true
        for _, def in ipairs(OB.BARS) do
            local bar = _G[def.blizz]
            if bar then ns.HideFrameSecurely(bar, true) end
        end
        OB.ApplyPaging()
    end
    OB.LayoutAll(layoutName)
    OB.UpdateVisibilityAll()
end

local events = CreateFrame("Frame")
events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_REGEN_ENABLED" then
        if OB.waitingToBuild then OB.waitingToBuild = nil OB.Build() end
        if OB.pending then
            OB.pending = nil
            OB.Activate()
            if OB.swapped then OB.ApplyPaging() end
        end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "UPDATE_FACTION" or event == "NEUTRAL_FACTION_SELECT_RESULT" then
        if OB.built then OB.LayoutCaps() end
    end
end)

function OB.Build()
    if OB.built or OB.tried then return OB.built end
    if not OB.Wanted() then OB.tried = true return false end
    if InCombatLockdown() then
        OB.waitingToBuild = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    OB.tried = true
    for _, def in ipairs(OB.BARS) do
        local holder = MakeBar(def)
        holder:Hide()   -- (until a layout is known: Activate)
    end
    for _, c in ipairs(OB.CAPS) do MakeCap(c):Hide() end
    OB.built = true
    -- Proc Glow and the Cooldown Manager's keys find the bars' buttons by these names (Shared.lua): ours now
    for _, def in ipairs(OB.BARS) do
        ns.ACTION_BAR_PREFIXES[def.n] = "FlareUI_ActionBar" .. def.n .. "Button"
    end
    OB.HookPresses()
    OB.HookQuickKeybind()
    OB.AddEditMode()

    -- a bar switched on or off in the game's options (Action Bars), or a vehicle / override bar
    if _G.MultiActionBar_Update then
        hooksecurefunc("MultiActionBar_Update", function()
            if InCombatLockdown() then OB.pending = true else OB.UpdateVisibilityAll() end
        end)
    end
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("NEUTRAL_FACTION_SELECT_RESULT")

    -- LibActionButton's updates: FlareUI's own looks on top (ActionBars.lua)
    LAB.RegisterCallback(OB, "OnButtonUpdate", function(_, button)
        if not button.flareBar then return end
        local action = button._state_type == "action" and button._state_action or nil
        button.action = action
        if ns.ActionBars and ns.ActionBars.OwnButtonUpdated then ns.ActionBars.OwnButtonUpdated(button) end
    end)

    -- Visibility's Fading rows and fades reach the new frames
    if ns.Visibility and ns.Visibility.Refresh then
        C_Timer.After(0, function()
            if ns.Visibility.AddEditModeSettings then ns.Visibility.AddEditModeSettings() end
            ns.Visibility:Refresh()
        end)
    end
    return true
end
