local _, ns = ...
local L = ns.L

--------------------------------------------------
-- FLAREUI'S OWN ACTION BARS (bars 1-8) AND GRYPHONS
-- Part of the Action Bars module. Bars 1-8 are FlareUI's own frames on LibActionButton-1.0 (BSD, unmodified,
-- Libs/LibActionButton-1.0); Blizzard's bars 1-8 are parked out of sight under FlareUI's hidden parent
-- (Core.lua ns.HideFrameSecurely), and its stance, pet, possess, vehicle and extra bars stay Blizzard's.
--
-- The switch must go unnoticed: each Edit Mode layout's position, size and settings of
-- Blizzard's bars and gryphons are copied once, the first time that layout is seen (Seed), so the bars come up
-- where they were, as they were. From then on they are set in their own Edit Mode dialogs, with Blizzard's rows
-- under Blizzard's own names, in Blizzard's order.
--
-- Keybinds: the binds stay on Blizzard's own commands (ACTIONBUTTON1 ...). A key press runs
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
OB.MIN_PAD = 2          -- Blizzard's smallest Icon Padding (ActionBarMixin minButtonPadding): its dividers fit that gap only
OB.PAD_FLOOR = -10      -- FlareUI's bars go down to -10: at 0 the frames still leave a gap
OB.BUTTON_SCALE = 111   -- Button Scale's default, in % (ActionBars.lua BUTTON_SCALE)
OB.STATES = 40          -- bar 1's pages (the game's vehicle / override / temporary bars sit in the 30s on Forever)
OB.PAGED_STATES = 15    -- bars 2-8's pages: every page Paging can pick (the last bar, 8, is page 15)
OB.CAP_LEVEL = 501      -- the gryphons over the keybind text (as ActionBars.RaiseEndCaps did for Blizzard's)
-- bars that overlap stack in order, bar 1 on top: each bar its own frame level, 20 apart
-- (LibActionButton's highlight sits 10 over its button), all under the keybind text (500)
OB.LEVEL_STEP = 20
function OB.BarLevel(n) return OB.LEVEL_STEP * (#OB.BARS + 1 - n) end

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

-- other action bar addons own the bars: FlareUI's stay away (the list and their switches: Compat.lua, part "actionbars")
-- LibActionButton calls these as globals; Forever defines them only with its deprecation fallbacks on
-- (Blizzard_DeprecatedActionBar): without them, Blizzard's bars stay
OB.LAB_GLOBALS = { "HasAction", "IsUsableAction", "GetActionTexture", "IsActionInRange", "GetActionCount", "IsCurrentAction" }

OB.holders, OB.buttons, OB.byTwin = {}, {}, {}

--------------------------------------------------
-- 1. WHEN
--------------------------------------------------
local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.actionbars
end
OB.GetDb = GetDb

-- the addon whose bars are in use (its title), or nil
function OB.OtherAddon()
    return ns.Compat and ns.Compat.Owner("actionbars") or nil
end

-- FlareUI's bars for this session: decided once, when they are built (a reload switches)
function OB.Wanted()
    local db = GetDb()
    if not (LAB and db and db.enabled) then return false end
    if InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled() then return false end
    if OB.OtherAddon() then return false end
    for _, name in ipairs(OB.LAB_GLOBALS) do
        if type(_G[name]) ~= "function" then return false end
    end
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
    if def.small and OB.Small then return OB.Small.Defaults(def) end   -- (the stance, pet and possess bars: ActionBarsSmall.lua)
    local vertical = def.key == "bar4" or def.key == "bar5"
    return { horizontal = not vertical, rows = 1, icons = 12, size = 100, padding = OB.MIN_PAD, hideArt = not def.main,
             hideScroll = false, alwaysShow = true }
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
    if type(bar.buttonPadding) == "number" then s.padding = math.max(OB.PAD_FLOOR, bar.buttonPadding) end
    local first = bar.actionButtons and bar.actionButtons[1]
    if first and first.container then s.size = math.floor(first.container:GetScale() * 100 + 0.5) end
    -- (Blizzard's other bars have no art: theirs start without it)
    if def.main then s.hideArt = bar.hideBarArt and true or false else s.hideArt = true end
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

-- A NEW PLAYER'S BARS: a fresh install (global.ownBarsNew, Core.lua) starts every layout on
-- FlareUI's own layout, not on Blizzard's bars: nothing to keep unnoticed there. Every spot is from the
-- screen's bottom centre, so it fits any screen. Bars 2-8 still show only when switched on in Options > Action Bars.
-- An account that used FlareUI before keeps the copy of its Blizzard bars (the switch goes unnoticed).
local function NewBar(icons, size, padding, y, extra)
    local s = { alwaysShow = true, hideArt = true, hideScroll = false, horizontal = true, rows = 1, icons = icons,
                size = size, padding = padding, point = "BOTTOM", x = 0, y = y }
    for k, v in pairs(extra or {}) do s[k] = v end
    return s
end
OB.NEW_LAYOUT = {
    bar1 = NewBar(9, 90, -2, 37, { buttonScale = 100, hideScroll = true, visible = "Always" }),
    bar2 = NewBar(9, 90, -2, -1, { buttonScale = 100 }),
    bar3 = NewBar(10, 70, -2, 76, { buttonScale = 100, x = 1 }),
    bar4 = NewBar(12, 100, 2, 146),
    bar5 = NewBar(12, 100, 2, 194),
    bar6 = NewBar(12, 100, 2, 242),
    bar7 = NewBar(12, 100, 2, 290),
    bar8 = NewBar(12, 100, 2, 338),
    capLeft  = { point = "BOTTOM", x = -205, y = -1, w = 154, h = 95, scale = 110 },
    capRight = { point = "BOTTOM", x = 205, y = -1, w = 154, h = 95, scale = 110 },
    stance  = { horizontal = true, rows = 1, size = 70, padding = 1, point = "BOTTOM", x = -39, y = 107 },
    possess = { horizontal = true, rows = 1, size = 70, padding = 2, point = "BOTTOM", x = 127, y = 108 },
    pet     = { horizontal = true, rows = 2, size = 100, padding = -1, point = "BOTTOM", x = -450, y = -3 },
    -- (at the screen's bottom left of centre, on the pet bar's spot: the two never show together)
    totem   = { horizontal = true, rows = 1, size = 100, padding = 2, point = "BOTTOM", x = -448, y = 0 },
}
function OB.NewPlayer()
    local g = ns.db and ns.db.global
    return g and g.ownBarsNew == true or false
end
-- the new player's copy of a bar's or gryphon's spot, or nil
function OB.NewSpot(key)
    local s = OB.NewPlayer() and OB.NEW_LAYOUT[key]
    if not s then return nil end
    local copy = {}
    for k, v in pairs(s) do copy[k] = v end
    return copy
end

-- the first time a layout is seen, Blizzard's bars and gryphons are copied into it (only with the layout's name
-- known: Blizzard's bars then stand as that layout has them); a new player's come from OB.NEW_LAYOUT. A bar the
-- profile already has in another layout (the store reads it from there, ns.LayoutHome) is left to that: a new
-- or switched layout keeps the profile's own bars, and Blizzard's Hidden bar 5 never turns into Never
function OB.Seed(layoutName)
    layoutName = layoutName or LEM:GetActiveLayoutName()
    if not layoutName then return end
    local store = OB.Store(layoutName)
    if not store then return end
    -- every bar has Hide Bar Art: bars 2-8 saved before it had no art, and keep none
    local db = GetDb()
    if db and type(db.ownLayouts) == "table" and not db.ownArtAll then
        for _, layout in pairs(db.ownLayouts) do
            for _, def in ipairs(OB.BARS) do
                local s = type(layout) == "table" and not def.main and rawget(layout, def.key)
                if type(s) == "table" then s.hideArt = true end
            end
        end
        db.ownArtAll = true
    end
    for _, def in ipairs(OB.BARS) do
        if store[def.key] == nil then   -- (read through: another layout of the profile counts)
            local s = OB.NewSpot(def.key) or OB.ReadBlizzard(def)
            if s and s.point then store[def.key] = s end
        end
    end
    -- bars 2-8 have no Bar Visible: Fading does it. Blizzard's choice (copied above, or saved before)
    -- comes over as Fading's Visibility: In Combat as In Combat, Hidden as Never. Fading has no "out of combat", so
    -- Out of Combat becomes Always
    for _, def in ipairs(OB.BARS) do
        local s = not def.main and rawget(store, def.key)
        if type(s) == "table" and s.visible ~= nil then
            local show = OB.VISIBLE_TO_FADING[s.visible]
            if show then OB.FadingShow(def.key, show) end
            s.visible = nil
        end
    end
    for _, c in ipairs(OB.CAPS) do
        if store[c.key] == nil then   -- (read through, as the bars)
            local s = OB.NewSpot(c.key) or OB.ReadCap(c)
            if s then store[c.key] = s end
        end
        local s = rawget(store, c.key)
        if type(s) == "table" and s.hidden ~= nil then
            if s.hidden then OB.FadingShow(c.key, "never") end
            s.hidden = nil
        end
    end
    if OB.Small then OB.Small.Seed(layoutName) end
end

-- the gryphons have no Hidden switch and bars 2-8 no Bar Visible: Fading's Visibility does both.
-- Blizzard's choice comes over into it, unless the player already picked something else there (or grouped it)
OB.VISIBLE_TO_FADING = { InCombat = "combat", Hidden = "never" }
function OB.FadingShow(key, value)
    local V = ns.Visibility
    if not (V and V.GetShow and V.SetShow) then return end
    local show = V:GetShow(key)
    local grouped = V.GetGroup and (V:GetGroup(key) or 0) > 0
    if not grouped and (show == nil or show == "always") then V:SetShow(key, value) end
end

--------------------------------------------------
-- 3. BUILDING
--------------------------------------------------
-- LibActionButton's look: FlareUI's own fonts and colours go on afterwards (ActionBars.lua)
local function ButtonConfig(def, i)
    -- (the Status Colours FlareUI would set next, ActionBars.OwnColorConfig: nothing left to redo then)
    local AB = ns.ActionBars
    local colors, coloring
    if AB and AB.OwnColorConfig then colors, coloring = AB.OwnColorConfig() end
    return {
        outOfRangeColoring = coloring or "button",
        tooltip = "enabled",
        showGrid = true,
        colors = colors or { range = { 0.8, 0.1, 0.1 }, mana = { 0.5, 0.5, 1.0 } },
        hideElements = { macro = false, hotkey = false, equipped = false, border = false, borderIfEmpty = false },
        keyBoundTarget = def.command and (def.command .. i) or false,
        keyBoundClickButton = "LeftButton",
        flyoutDirection = "UP",   -- (per bar shape and screen side: OB.FlyoutDirection, in Layout)
        -- as Blizzard's buttons: the cast and channel animations, and the game drives the checked look
        spellCastVFX = true,
        actionButtonUI = true,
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

-- Lock Action Bars (Options > Action Bars): a drag pulls a spell off only with the pickup key (Shift), as on Blizzard's
-- buttons. LibActionButton reads its "buttonlock" attribute (set out of combat; a change in a fight waits)
function OB.Locked()
    local ok, locked = pcall(function() return Settings and Settings.GetValue and Settings.GetValue("lockActionBars") end)
    if ok and locked ~= nil then return locked and true or false end
    return GetCVarBool and GetCVarBool("lockActionBars") or false
end

function OB.UpdateLock()
    if not OB.built then return end
    if InCombatLockdown() then OB.lockPending = true return end
    OB.lockPending = nil
    local locked = OB.Locked()
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do button:SetAttribute("buttonlock", locked) end
    end
end

-- Blizzard's own button of the same place: its binding command and page are read off it
local function BlizzardButton(def, i) return _G[def.prefix .. i] end
OB.BlizzardButton = BlizzardButton

-- A button's frame, as Blizzard's (Mainline ActionButtonOverrides.lua UpdateButtonArt): with the bar's Bar Frame Art the
-- thin frame (46 x 45), without it the thick frame at 51 x 51. Side by side the thick frames touch and make the border
-- players know from Blizzard's bar 1 with its art hidden. The slot's backdrop is the panel's Button Backdrop Art, on
-- every bar alike (the two never touch each other).
-- Runs when the look can change (Layout, settings), not on every update: the library leaves the art alone (OB.FixedArt).
function OB.UpdateButtonArt(self)
    if not (self.SlotArt and self.SlotBackground and self.NormalTexture and self.PushedTexture) then return end
    local art = self.bar and not self.bar.hideBarArt
    local w, h = 51, 51
    if art then w, h = 46, 45 end
    local db = GetDb()
    local backdrop = not db or db.buttonArt ~= false
    self.SlotArt:SetShown(backdrop)
    self.SlotBackground:SetShown(not backdrop)
    self:SetNormalAtlas(art and "UI-HUD-ActionBar-IconFrame" or "UI-HUD-ActionBar-IconFrame-AddRow")
    self.NormalTexture:SetDrawLayer("OVERLAY")
    self.NormalTexture:SetSize(w, h)
    self:SetPushedAtlas(art and "UI-HUD-ActionBar-IconFrame-Down" or "UI-HUD-ActionBar-IconFrame-AddRow-Down")
    self.PushedTexture:SetDrawLayer("OVERLAY")
    self.PushedTexture:SetSize(w, h)
    if ns.ActionBars and ns.ActionBars.TintButtonFrame then ns.ActionBars.TintButtonFrame(self) end
end

-- The library resets a button's art on every update (its frame atlas, icon mask, hover and checked art, cooldown
-- anchors) unless the button is flagged as skinned, as Masque does (LibActionButton's AddToMasque). FlareUI paints its
-- own art anyway, so the flag goes on at creation and the parts the library set go on once, here, as it set them;
-- OB.UpdateButtonArt and the border then hold until the look changes.
function OB.FixedArt(button)
    button.MasqueSkinned = true
    local icon, mask = button.icon, button.IconMask
    if icon and mask and icon.AddMaskTexture then
        if icon.RemoveMaskTexture then icon:RemoveMaskTexture(mask) end
        icon:AddMaskTexture(mask)
    end
    for i = 1, 2 do
        local tex = i == 1 and button.HighlightTexture or button.CheckedTexture
        if tex then
            tex:SetSize(46, 45)
            tex:ClearAllPoints()
            tex:SetPoint("TOPLEFT")
        end
    end
    local cd = button.cooldown
    if cd then
        cd:ClearAllPoints()
        cd:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -2)
        cd:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", -3, 3)
    end
end

-- EMPTY SLOTS TAKE NO CLICKS: Blizzard hides an empty slot (ActionBarMixin:UpdateShownButtons), so a click
-- goes through to the world; LibActionButton only sets it see-through, and it caught every click. An empty slot's
-- mouse is off unless Blizzard would show it: Always Show Buttons or Edit Mode (flare-grid), Quick Keybind Mode
-- (flare-bind) or a spell or item being dragged (flare-drag); a faded bar (Visibility.lua) takes none (flare-faded), nor a
-- Fake Cooldown Manager bar while it is click-through (ActionBars.lua, flare-through). Nothing else may call EnableMouse
-- on these buttons: it undoes the rule until the next refresh.
-- Run in the secure code on every page change (LibActionButton's OnStateChanged), so it holds in a fight. The drag
-- in a fight comes from Blizzard's own bar 1 (parked, still told by the game): its showgrid attribute's drag bit,
-- watched from secure code.
OB.MOUSE_SNIPPET = [[
    local want = self:GetAttribute("flare-grid") or self:GetAttribute("flare-bind") or self:GetAttribute("flare-drag")
    if not want then
        local kind = self:GetAttribute("type")
        if kind == "action" then want = HasAction(self:GetAttribute("action")) else want = kind ~= nil and kind ~= "empty" end
    end
    if self:GetAttribute("flare-faded") or self:GetAttribute("flare-through") then want = false end
    self:EnableMouse(want and true or false)
]]
function OB.MouseControl()
    if OB.mouseControl then return OB.mouseControl end
    local control = CreateFrame("Frame", nil, nil, "SecureHandlerAttributeTemplate")
    control:Execute([[ Buttons = newtable() ]])
    control:SetAttribute("SetDrag", [[
        local on = ...
        for button in pairs(Buttons) do
            button:SetAttribute("flare-drag", on or nil)
            button:RunAttribute("flare-mouse")
        end
    ]])
    control:SetAttribute("Refresh", [[ for button in pairs(Buttons) do button:RunAttribute("flare-mouse") end ]])
    local blizz = _G.ActionButton1
    if blizz and control.WrapScript then
        control:WrapScript(blizz, "OnAttributeChanged", [[
            if name ~= "showgrid" then return end
            control:RunAttribute("SetDrag", (tonumber(value) or 0) % 4 >= 2)
        ]])
    end
    OB.mouseControl = control
    return control
end
function OB.AddMouseButton(button)
    local control = OB.MouseControl()
    button:SetAttribute("flare-mouse", OB.MOUSE_SNIPPET)
    button:SetAttribute("OnStateChanged", [[ self:RunAttribute("flare-mouse") ]])
    button.flareSetFaded = OB.SetFaded
    button.flareSetClickThrough = OB.SetClickThrough
    control:SetFrameRef("flare-add", button)
    control:Execute([[ Buttons[self:GetFrameRef("flare-add")] = true ]])
end
-- every button's mouse again (out of a fight; in one it waits for its end)
function OB.RefreshMouse()
    if not OB.mouseControl then return end
    if InCombatLockdown() then OB.mousePending = true return end
    OB.mousePending = nil
    OB.mouseControl:Execute([[ self:RunAttribute("Refresh") ]])
end
-- the drag out of a fight, should Blizzard's bar 1 not say it. A secure run over every button: only when the drag
-- changed since the last one, or the grid changed in a fight (the secure code then set it on its own)
function OB.SetDrag(on)
    if not OB.mouseControl then return end
    if InCombatLockdown() then OB.dragFought = true return end
    on = on and true or false
    if on == OB.dragOn and not OB.dragFought then return end
    OB.dragOn, OB.dragFought = on, nil
    OB.mouseControl:Execute(on and [[ self:RunAttribute("SetDrag", true) ]] or [[ self:RunAttribute("SetDrag", false) ]])
end
-- Visibility.lua's faded bar: no clicks at all; back to the empty-slot rule after
function OB.SetFaded(button, faded)
    if InCombatLockdown() then return end
    button:SetAttribute("flare-faded", faded and true or nil)
    OB.RefreshButton(button)
end
-- the Fake Cooldown Manager's click-through (ActionBars.lua): no clicks while on; the empty-slot rule when off
function OB.SetClickThrough(button, on)
    if InCombatLockdown() then return end
    button:SetAttribute("flare-through", on and true or nil)
    OB.RefreshButton(button)
end
-- one button's mouse again (out of a fight)
function OB.RefreshButton(button)
    if not OB.mouseControl or InCombatLockdown() then return end
    OB.mouseControl:SetFrameRef("flare-one", button)
    OB.mouseControl:Execute([[ self:GetFrameRef("flare-one"):RunAttribute("flare-mouse") ]])
end

local function MakeBar(def, lazy)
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
    holder:SetFrameLevel(OB.BarLevel(def.n))   -- (before its children: they take theirs from it)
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
    for i = 1, 12 do
        local slot = CreateFrame("Frame", nil, grid)
        slot:SetSize(OB.SIZE, OB.SIZE)
        holder.slots[i] = slot
    end
    OB.holders[def.key] = holder
    -- A bar the game had switched off last session gets no buttons yet: they are made the first time it is on, out of
    -- a fight (OB.FillBar). Each bar's 12 buttons cost ~13 ms of the login frame. Its keys still work then:
    -- they press Blizzard's hidden buttons, as always.
    if lazy then
        def.lazy = true
        OB.buttons[def.key] = {}
        holder.actionButtons = OB.buttons[def.key]
        return holder
    end
    OB.MakeButtons(def)
    return holder
end

-- a bar's 12 buttons, in its slots
function OB.MakeButtons(def)
    local holder = OB.holders[def.key]
    local grid = holder.grid
    local page = def.page
    local buttons = {}
    for i = 1, 12 do
        local slot = holder.slots[i]
        local button = LAB:CreateButton(i, "FlareUI_ActionBar" .. def.n .. "Button" .. i, grid, ButtonConfig(def, i))
        button:SetPoint("CENTER", slot, "CENTER")
        button.flareBar = def.key
        button.bar = holder          -- (UpdateButtonArt reads bar.hideBarArt)
        button.UpdateButtonArt = OB.UpdateButtonArt
        OB.FixedArt(button)
        OB.WatchSlot(button)
        local twin = BlizzardButton(def, i)
        button.commandName = twin and twin.commandName or nil
        button.flareTwin = twin
        -- a click casts as Blizzard's buttons do: Self Cast key, focus and Mouseover Cast (ActionButton.lua)
        button:SetAttribute("checkselfcast", true)
        button:SetAttribute("checkfocuscast", true)
        button:SetAttribute("checkmouseovercast", true)
        button:SetAttribute("buttonlock", OB.Locked())
        -- with the game's Cast on Key Press, a mouse press used food before a drag could start:
        -- LibActionButton holds the press back for a pickup only with this
        button:SetAttribute("unlockedpreventdrag", true)
        if twin then OB.byTwin[twin] = button end
        OB.SlimCooldowns(button)
        OB.QuietShow(button)
        OB.SetupQuickKeybind(button)
        if button.SpellCastAnimFrame then button.SpellCastAnimFrame:HookScript("OnHide", OB.CastAnimDone) end
        -- every page written at once (SetState would update the button once per page): bar 1 every page the game can
        -- give it; bars 2-8 their own page, and the pages Paging picks for them when it applies them (OB.WritePages)
        if def.main then
            for state = 1, OB.STATES do OB.WriteState(button, state, i) end
        else
            OB.WriteState(button, page, i)
        end
        OB.AddMouseButton(button)
        button:SetState(0, "action", ((def.main and 1 or page) - 1) * 12 + i)
        buttons[i] = button
    end
    OB.buttons[def.key] = buttons
    holder.actionButtons = buttons   -- (Visibility.lua fades, dims the texts and takes the mouse by this list)
    def.lazy = nil
    def.pagesWritten = not def.main and { [page] = true } or nil
end

-- one page's state on a button (out of combat: secure attributes)
function OB.WriteState(button, state, i)
    local slotID = (state - 1) * 12 + i
    button:SetStateFromHandlerInsecure(state, "action", slotID)
    button:SetAttribute("labtype-" .. state, "action")
    button:SetAttribute("labaction-" .. state, slotID)
end

-- Bars 2-8 hold their own page's state from the start, and each page Paging picks for them is written before their
-- driver can turn to it (OB.ApplyBarPaging, out of combat; picks change only there). Writing all 15 for every bar cost
-- ~5,000 calls at login for pages nobody pages to.
function OB.WritePages(def)
    local written = def.pagesWritten
    local buttons = OB.buttons[def.key]
    if not (written and buttons and buttons[1]) or InCombatLockdown() then return end
    local picks = OB.Picks and OB.Picks(def.key)
    if not picks then return end
    for _, value in pairs(picks) do
        local page = tonumber(value)
        if page and page >= 1 and page <= OB.PAGED_STATES and page == math.floor(page) and not written[page] then
            written[page] = true
            for i, button in ipairs(buttons) do OB.WriteState(button, page, i) end
        end
    end
end

-- which bars were switched off when last seen, per character (OB.UpdateVisibility keeps it)
function OB.OffBars()
    local char = ns.CharDB and ns.CharDB()
    if not char then return {} end
    char.ownBarsOff = char.ownBarsOff or {}
    return char.ownBarsOff
end

-- A bar made without buttons, now switched on: its buttons, laid out, paged and painted as the others. Out of a fight
-- only (secure frames): in one, after it (OB.pending runs Activate, then UpdateVisibilityAll).
function OB.FillBar(def)
    if not def.lazy then return true end
    if InCombatLockdown() then OB.pending = true return false end
    OB.MakeButtons(def)
    local buttons = OB.buttons[def.key]
    if ns.ActionBars and ns.ActionBars.ForgetButtons then ns.ActionBars.ForgetButtons() end
    if ns.ProcGlow and ns.ProcGlow.Rescan then ns.ProcGlow.Rescan() end
    local group = OB.masque and OB.masque[def.key]
    if group then for _, button in ipairs(buttons) do pcall(button.AddToMasque, button, group) end end
    local glowing = OB.glowingBars and _G.GlowingBars
    if glowing then for _, button in ipairs(buttons) do pcall(glowing.RegisterButton, button, def.n) end end
    if _G.SpellCoda then for _, button in ipairs(buttons) do OB.SyncSpellCoda(button) end end
    OB.Layout(def)   -- (defined further down: through OB)
    -- the driver ran while there were no buttons: started again, or they show the bar's own page while a stance or
    -- held key has the keys on another
    OB.holders[def.key].grid.flarePageDriver = nil
    OB.ApplyBarPaging(def)
    if ns.ActionBars and ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
    if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
    OB.QueueFlyoutKeys()
    return true
end

--------------------------------------------------
-- 4. LAYOUT (Blizzard's grid: ActionBarMixin:UpdateGridLayout)
-- Buttons in rows (horizontal: from the bottom left, the next row above) or columns (vertical: from the top
-- left, the next column to the right), stride = ceil(icons / rows), Icon Padding between. Icon Size scales the
-- grid (Blizzard scales each button's container the same).
--------------------------------------------------
-- Icon Padding's lowest: Blizzard's 2 with the bar's art (the frame needs the room), else FlareUI's -10
function OB.PadFloor(art) return art and OB.MIN_PAD or OB.PAD_FLOOR end
function OB.GridSize(s)
    local icons = math.max(1, math.min(12, tonumber(s.icons) or 12))
    local rows = math.max(1, math.min(4, tonumber(s.rows) or 1))
    local stride = math.ceil(icons / rows)
    local lines = math.ceil(icons / stride)
    local pad = math.max(OB.PAD_FLOOR, tonumber(s.padding) or OB.MIN_PAD)
    -- with the bar's art, Blizzard's range: 2 px at the least (the frame needs the room), wider gaps lose the dividers
    -- (MainActionBarMixin:UpdateDividers)
    if s.hideArt == false then pad = math.max(OB.MIN_PAD, pad) end
    local long = stride * OB.SIZE + (stride - 1) * pad
    local short = lines * OB.SIZE + (lines - 1) * pad
    if s.horizontal ~= false then return long, short, stride, pad, icons end
    return short, long, stride, pad, icons
end

-- Fill Direction: the corner button 1 sits in. Blizzard's: rows from the bottom left (the next row
-- above), columns from the top left (the next column to the right)
OB.FILL_CORNERS = { BOTTOMLEFT = true, BOTTOMRIGHT = true, TOPLEFT = true, TOPRIGHT = true }
function OB.FillCorner(s)
    if s.fill and OB.FILL_CORNERS[s.fill] then return s.fill end
    return (s.horizontal ~= false) and "BOTTOMLEFT" or "TOPLEFT"
end

-- slot i's offset from the grid's corner: along the bar away from it, then the next row or column away from it
function OB.SlotOffset(s, i, stride, pad)
    local along, across = (i - 1) % stride, math.floor((i - 1) / stride)
    local step = OB.SIZE + pad
    local corner = OB.FillCorner(s)
    local sx = corner:find("RIGHT") and -1 or 1
    local sy = corner:find("TOP") and -1 or 1
    if s.horizontal ~= false then return corner, along * step * sx, across * step * sy end
    return corner, across * step * sx, along * step * sy
end

-- Settings > Buttons and Behaviour on FlareUI's own bars:
-- * Show Casting Animations (castAnimations, on): LibActionButton reads spellCastVFX at each cast
-- * Right-Click Self-Cast (rightClickSelfCast, off): a right-click casts on you (the "*unit2"
--   attribute, which can only change out of combat)
function OB.ApplyButtonOptions(button)
    local db = GetDb() or {}
    if button.config then button.config.spellCastVFX = db.castAnimations ~= false end
    if InCombatLockdown() then return end
    local unit = db.rightClickSelfCast and "player" or nil
    if button:GetAttribute("*unit2") ~= unit then button:SetAttribute("*unit2", unit) end
end
function OB.ApplyButtonOptionsAll()
    if not OB.built then return end
    if InCombatLockdown() then OB.pending = true end
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do OB.ApplyButtonOptions(button) end
    end
end

local function Layout(def, layoutName)
    local holder = OB.holders[def.key]
    if not holder then return end
    if InCombatLockdown() then OB.pending = true return end
    local s = OB.Settings(def, layoutName)
    local scale = math.max(0.5, math.min(2, (tonumber(s.size) or 100) / 100))
    -- Bar Frame Art: Icon Scale grows the whole bar, so the frame and dividers fit the buttons at any scale
    if s.hideArt == false then scale = scale * OB.ClampArtScale(s.artScale) / 100 end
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
        if not button then   -- (a bar with no buttons yet: OB.FillBar)
        elseif i <= icons then
            button:Show()
        else
            button:Hide()
        end
    end
    holder:SetSize(w * scale, h * scale)
    holder:ClearAllPoints()
    if OB.Pin(holder, s.pin) then   -- (pinned to the bar it was snapped against: it moves with it)
    elseif s.point then
        holder:SetPoint(s.point, UIParent, s.point, s.x or 0, s.y or 0)
    else
        holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, 2 + (def.n - 1) * 48)
    end
    holder.hideBarArt = s.hideArt and true or false
    holder.layoutSettings = s
    -- Blizzard's slot art: bar 1 with its art, the others plain (UpdateButtonArt reads bar.hideBarArt)
    local flyout = OB.FlyoutDirection(holder, s)
    local showEmpty = (s.alwaysShow ~= false) or OB.editing or false
    for _, button in ipairs(OB.buttons[def.key]) do
        if button.UpdateButtonArt then button:UpdateButtonArt() end
        OB.ApplyButtonOptions(button)
        local config = button.config
        if config and config.showGrid ~= showEmpty then
            config.showGrid, config.flyoutDirection = showEmpty, flyout
            button.fuiKeysDone = nil   -- (UpdateConfig writes the raw key)
            button:UpdateConfig(config)
        elseif config and config.flyoutDirection ~= flyout then
            -- (the library reads the direction from this attribute only: a full config rebuild for it cost every
            -- vertical bar's buttons ~0.3 ms each at every swap and Edit Mode open/close)
            config.flyoutDirection = flyout
            button:SetAttribute("flyoutDirection", flyout)
        end
        button:SetAttribute("flare-grid", showEmpty or nil)
    end
    -- (LayoutAll runs it once after every bar: one secure run, not one a bar)
    if OB.layingAll then OB.mouseAfterAll = true else OB.RefreshMouse() end
    OB.MainArt(holder, s, scale)
    OB.UpdateVisibility(def)
end
OB.Layout = Layout

-- where a flyout opens, as Blizzard decides it (ActionBarMixin:UpdateSpellFlyoutDirection): a row opens up in the
-- lower half of the screen and down in the upper; a column opens left on the right half and right on the left
function OB.FlyoutDirection(holder, s)
    local x, y = holder:GetCenter()
    local horizontal = s.horizontal ~= false
    if not (x and y) then return horizontal and "UP" or "LEFT" end
    local scale = holder:GetEffectiveScale() / UIParent:GetEffectiveScale()
    x, y = x * scale, y * scale
    if horizontal then return y < GetScreenHeight() / 2 and "UP" or "DOWN" end
    return x > GetScreenWidth() / 2 and "LEFT" or "RIGHT"
end

function OB.LayoutAll(layoutName)
    OB.layingAll = true
    local ok, err = pcall(function()
        for _, def in ipairs(OB.BARS) do Layout(def, layoutName) end
    end)
    OB.layingAll = nil
    if OB.mouseAfterAll then OB.mouseAfterAll = nil OB.RefreshMouse() end
    if not ok then error(err, 0) end
    OB.LayoutCaps(layoutName)
    if OB.Small then OB.Small.LayoutAll(layoutName) end
    -- The first swap after a login: ActionBars:Init already painted these buttons (OB.painted), and Layout's
    -- UpdateButtonArt hooks redo what the layout changes (art, scale, borders), so a second full pass was ~13 ms for
    -- nothing in a frame the player sees. Later layouts (Edit Mode, settings) refresh in full.
    if OB.firstSwap and OB.painted then return end
    if ns.ActionBars and ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
end

--------------------------------------------------
-- 5. THE BAR ART: Blizzard's bar 1 frame behind the buttons, the dividers between them (MainActionBar.xml: BorderArt,
-- UpdateDividers), on every bar; bar 1's page number (ActionBarPageNumber). Shown as Blizzard
-- shows them: the art and dividers with Bar Frame Art, dividers on one row with Blizzard's 2 px padding only.
--------------------------------------------------
function OB.MainArt(holder, s, scale)
    local grid = holder.grid
    if not holder.borderArt then
        local art = grid:CreateTexture(nil, "BACKGROUND", nil, -3)
        art:SetAtlas("UI-HUD-ActionBar-Frame")
        if ns.ActionBars and ns.ActionBars.TintArt then ns.ActionBars.TintArt(art) end
        art:SetPoint("TOPLEFT", grid.box, "TOPLEFT", -6, 6)
        art:SetPoint("BOTTOMRIGHT", grid.box, "BOTTOMRIGHT", 4, -5)
        holder.borderArt = art
        holder.dividers = {}
    end
    local showArt = not s.hideArt
    holder.borderArt:SetShown(showArt)
    -- dividers: one before each shown button after the first
    for _, d in ipairs(holder.dividers) do d:Hide() end
    -- Blizzard's rule: one row at its 2 px gap only (a wider Icon Padding keeps the frame, drops the dividers)
    local _, _, _, pad = OB.GridSize(s)
    local wantDividers = showArt and (tonumber(s.rows) or 1) <= 1 and pad <= OB.MIN_PAD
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
                if ns.ActionBars and ns.ActionBars.TintRegions then ns.ActionBars.TintRegions(d) end
            end
            -- under the buttons, as Blizzard's (its dividers sit on the bar, its buttons a level up in their
            -- containers): made after them on the same level, they drew over the buttons' frames
            d:SetFrameLevel(grid:GetFrameLevel())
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
    -- bar 1: the page number and its arrows, Blizzard's own (its arrows page the bar for us), moved onto ours
    local pager = holder.def.main and _G.MainActionBar and _G.MainActionBar.ActionBarPageNumber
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
-- 6. SHOWN OR NOT: a state driver per bar (no Bar Visible: Fading's Visibility does it, OB.Seed) for a
-- bar the game has switched on (Options > Action Bars: bars 2-8; Blizzard keeps isShownExternal current while
-- its bar is parked). Edit Mode shows every bar that is switched on; one switched off stays hidden, as Blizzard's.
--------------------------------------------------
function OB.BarOn(def)
    if def.main then return true end
    local bar = _G[def.blizz]
    if not bar then return false end
    if bar.isShownExternal ~= nil then return bar.isShownExternal and true or false end
    return true
end

-- Visibility > Never: hidden by the driver, not only faded, so its buttons do no work while out of sight (their keys
-- still press Blizzard's hidden buttons). Edit Mode shows it, to be found and set back. Mouseover stays shown.
function OB.NeverShown(def)
    local V = ns.Visibility
    return V and V.OwnBarNever and V.OwnBarNever(def.key) and true or false
end

function OB.VisibilityDriver(def, s)
    if not OB.BarOn(def) then return "hide" end   -- (even in Edit Mode)
    if OB.editing then return "show" end
    if OB.NeverShown(def) then return "hide" end
    local base = def.main and "[petbattle] hide; " or "[petbattle][vehicleui][overridebar] hide; "
    return base .. "show"
end

function OB.UpdateVisibility(def)
    local holder = OB.holders[def.key]
    if not holder or not OB.swapped then return end   -- (Blizzard's bars still up: Activate)
    if InCombatLockdown() then OB.visibilityPending = true return end
    if not def.main then
        local on = OB.BarOn(def)
        OB.OffBars()[def.key] = (not on) or nil   -- (the next login makes no buttons for it: MakeBar)
        if on and def.lazy and not OB.FillBar(def) then return end
    end
    local driver = OB.VisibilityDriver(def, holder.layoutSettings)
    if holder.flareDriver == driver then return end
    holder.flareDriver = driver
    RegisterStateDriver(holder, "visibility", driver)
end

function OB.UpdateVisibilityAll()
    for _, def in ipairs(OB.BARS) do OB.UpdateVisibility(def) end
    if OB.Small then OB.Small.UpdateVisibilityAll() end
end

--------------------------------------------------
-- 7. KEYBINDS: Blizzard's bindings press its hidden buttons; ours show the press
--------------------------------------------------
-- The pressed look is a texture of ours over the button (a copy of its pushed art): SetButtonState on a secure button
-- may be refused in a fight. A key let go while something else took it (a chat box) sends no key-up: while any button
-- shows pressed, a short check lets go of those whose keys are all up.
local function PushedLook(button)
    local tex = button.FlarePushed
    if not tex then
        tex = button:CreateTexture(nil, "OVERLAY", nil, 1)
        tex:Hide()
        button.FlarePushed = tex
    end
    local src = button.GetPushedTexture and button:GetPushedTexture()
    if src then
        -- (copied again only when the pushed art changed: Bar Frame Art or Masque; not on every key press)
        local atlas = src.GetAtlas and src:GetAtlas()
        local file = not atlas and src:GetTexture() or nil
        if tex.fuiSrc ~= src or tex.fuiAtlas ~= atlas or tex.fuiFile ~= file then
            tex.fuiSrc, tex.fuiAtlas, tex.fuiFile = src, atlas, file
            if atlas then tex:SetAtlas(atlas) else tex:SetTexture(file) tex:SetTexCoord(src:GetTexCoord()) end
            tex:ClearAllPoints()
            tex:SetAllPoints(src)
            tex:SetBlendMode(src:GetBlendMode())
        end
    end
    return tex
end

-- (any of the bound keys held; no table per check)
function OB.AnyKeyDown(key, ...)
    if key == nil then return false end
    local main = type(key) == "string" and key:match("([^%-]+)$")
    if main and not main:find("^MOUSEWHEEL") and IsKeyDown(main) then return true end
    return OB.AnyKeyDown(...)
end
function OB.KeysUp(button)
    local command = button.commandName
    if not (command and GetBindingKey and IsKeyDown) then return true end
    return not OB.AnyKeyDown(GetBindingKey(command))
end

local function Pressed(def, id, down)
    local buttons = OB.buttons[def.key]
    local button = buttons and buttons[id]
    if not button then return end
    OB.down = OB.down or {}
    if down then
        PushedLook(button):Show()
        OB.down[button] = true
        if not OB.downTicker then
            OB.downTicker = C_Timer.NewTicker(0.2, function()
                for b in pairs(OB.down) do
                    if OB.KeysUp(b) then
                        OB.down[b] = nil
                        if b.FlarePushed then b.FlarePushed:Hide() end
                    end
                end
                if not next(OB.down) then OB.downTicker:Cancel() OB.downTicker = nil end
            end)
        end
    else
        OB.down[button] = nil
        if button.FlarePushed then button.FlarePushed:Hide() end
    end
end
OB.Pressed = Pressed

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

-- Each own button's click, before and after the library's. Quick Keybind mode: a click binds, never casts.
-- A key's release goes to the slot its press used (else Bear Form cast on and off until out of mana). With
-- Press and Hold Casting the game keeps casting the pressed slot until its key comes up, and the release names a slot:
-- a press that pages the bar (a form, a stance) changed the button's slot meanwhile, so the release named the new
-- page's slot and the held cast never stopped. The pressed slot is lent to the release ("*action1", any modifier, the key's
-- LeftButton), and taken back after it.
OB.CLICK_PRE = [[
    if self:GetAttribute("flare-quickbind") then return false end
    if button ~= "Keybind" then return end
    if down then
        self:SetAttribute("flare-pressed", self:GetAttribute("action"))
        return
    end
    local pressed = self:GetAttribute("flare-pressed")
    self:SetAttribute("flare-pressed", nil)
    if pressed and pressed ~= self:GetAttribute("action") then
        self:SetAttribute("*action1", pressed)
        return nil, "lent"
    end
]]
OB.CLICK_POST = [[ if message == "lent" then self:SetAttribute("*action1", nil) end ]]

function OB.SetupQuickKeybind(button)
    QuickHighlight(button)
    -- in Quick Keybind mode a click binds (mouse buttons 3-5) and never casts, as on Blizzard's buttons
    button:HookScript("PreClick", function(self, mouse)
        if InQuickKeybind() and self.commandName and QuickKeybindButtonTemplateMixin then
            if not self.QuickKeybindButtonSetTooltip then Mixin(self, QuickKeybindButtonTemplateMixin) end
            QuickKeybindButtonTemplateMixin.QuickKeybindButtonOnClick(self, mouse)
        end
    end)
    local grid = button:GetParent()
    if grid and grid.WrapScript then
        grid:WrapScript(button, "OnClick", OB.CLICK_PRE, OB.CLICK_POST)
    end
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
        local secure = not InCombatLockdown()   -- (the mode can't open in a fight)
        for _, def in ipairs(OB.BARS) do
            for _, button in ipairs(OB.buttons[def.key] or {}) do
                local tex = QuickHighlight(button)
                tex:SetShown(show and true or false)
                if show then tex:SetAlpha(0.5) end
                if secure then
                    button:SetAttribute("flare-quickbind", show and true or nil)
                    button:SetAttribute("flare-bind", show and true or nil)   -- (empty slots take a click to bind)
                    -- the mouse wheel binds too (QuickKeybindButtonOnMouseWheel)
                    button:EnableMouseWheel(show and true or false)
                    button:SetScript("OnMouseWheel", show and function(_, delta)
                        if InQuickKeybind() and QuickKeybindFrame then QuickKeybindFrame:OnMouseWheel(delta) end
                    end or nil)
                end
            end
        end
        if secure then OB.RefreshMouse() end
    end)
end

--------------------------------------------------
-- 7b. WHAT ELSE AIMS AT BLIZZARD'S BUTTONS
--------------------------------------------------
-- after a cast's animation LibActionButton puts the cooldown swipe back fully black (Retail's alpha 1),
-- so the spells just cast spun solid black while the others showed their icon through. Forever's buttons use 0.64
-- (Camelot ActionButtonOverrides.lua GetCooldownFrameAlpha, as the template's swipe): put that back after it
OB.SWIPE_ALPHA = 0.64
function OB.CastAnimDone(frame)
    local button = frame:GetParent()
    local cooldown = button and button.cooldown
    if not cooldown then return end
    local mixin = _G.ActionButtonCastingAnimFrameMixin
    local alpha = mixin and mixin.GetCooldownFrameAlpha and mixin.GetCooldownFrameAlpha(frame) or OB.SWIPE_ALPHA
    if type(alpha) ~= "number" then alpha = OB.SWIPE_ALPHA end
    local loc = _G.COOLDOWN_TYPE_LOSS_OF_CONTROL or 1
    if cooldown.currentCooldownType == loc then   -- (loss of control: LibActionButton's dark red)
        cooldown:SetSwipeColor(0.17, 0, 0, alpha)
    else
        cooldown:SetSwipeColor(0, 0, 0, alpha)
    end
end

-- The library's cooldown update asks every filled button for its cooldown, charges and loss of control, each as a
-- table and again as a duration object (asked even when nothing runs): six reads and six new objects per button, the
-- ~3 ms pass with a full set of bars. Our buttons answer through their own methods (the library calls them on the
-- button), with the same result on screen:
-- * loss of control: read only while one is on you (OB.locOn, from the game's count), else none. The library leaves
--   it off outside Retail; ours have it, as Blizzard's buttons do
-- * a duration object only for a cooldown or charge the read just before found running (isActive: the library itself
--   branches on it, so it is never secret); a stopped one is cleared on nil, as before
-- * charges: a slot seen with one charge or none is not asked again until it is redrawn or the spellbook changes
-- Each read that finds something running keeps the cooldown pass awake (OB.cdLive).
local function ActionSlot(button)
    return button._state_type == "action" and button._state_action or nil
end
function OB.Running(active)
    if not canaccessvalue(active) then return nil end
    return active and true or false
end
function OB.CooldownInfo(button)
    local slot = ActionSlot(button)
    if not slot then button.flareCDActive = false return nil end
    local info = C_ActionBar.GetActionCooldown(slot)
    local active = OB.Running(info and info.isActive)
    button.flareCDActive, button.flareCDInfo, button.flareCDStamp = active, info, OB.cdStamp
    if active ~= false then OB.cdSeen, OB.cdLive = true, true end
    return info
end
function OB.CooldownDuration(button)
    local slot = ActionSlot(button)
    if not slot or button.flareCDActive == false then return nil end
    return C_ActionBar.GetActionCooldownDuration(slot)
end
function OB.ChargeInfo(button)
    local slot = ActionSlot(button)
    if not slot or (button.flareNoChargeSlot == slot and button.flareNoChargeGen == OB.chargeGen) then
        button.flareChargeActive = false
        return nil
    end
    local info = C_ActionBar.GetActionCharges(slot)
    local active = OB.Running(info and info.isActive)
    button.flareChargeActive = active
    if active ~= false then
        OB.cdSeen, OB.cdLive = true, true
    else
        local most = info and info.maxCharges
        if info == nil or (canaccessvalue(most) and type(most) == "number" and most <= 1) then
            button.flareNoChargeSlot, button.flareNoChargeGen = slot, OB.chargeGen
        end
    end
    return info
end
function OB.ChargeDuration(button)
    local slot = ActionSlot(button)
    if not slot or button.flareChargeActive == false then return nil end
    return C_ActionBar.GetActionChargeDuration(slot)
end
function OB.LossOfControl(button)
    button.flareLoCActive = false
    local slot = ActionSlot(button)
    if not (slot and OB.locOn) then return nil end
    local ok, info = pcall(C_ActionBar.GetActionLossOfControlCooldownInfo, slot)
    if not ok then return nil end
    button.flareLoCActive = OB.Running(info and info.isActive)
    return info
end
function OB.LossOfControlDuration(button)
    local slot = ActionSlot(button)
    if not (slot and OB.locOn) or button.flareLoCActive == false then return nil end
    local ok, duration = pcall(C_ActionBar.GetActionLossOfControlCooldownDuration, slot)
    return ok and duration or nil
end
-- is a loss of control on you? (unknown: yes, read as before)
function OB.ReadLoC()
    local count = C_LossOfControl and C_LossOfControl.GetActiveLossOfControlDataCount
    local ok, n = false, nil
    if count then ok, n = pcall(count) end
    OB.locOn = not (ok and canaccessvalue(n) and type(n) == "number" and n == 0)
    if OB.locOn then OB.cdLive = true end
    return OB.locOn
end
-- a redraw may hold another spell: its charges are asked again
function OB.ForgetCharges(button)
    button.flareNoChargeSlot = nil
end
OB.chargeGen = 0
OB.cdStamp = 0
function OB.SlimCooldowns(button)
    local A = C_ActionBar
    if not A then return end
    if A.GetActionCooldown then button.GetCooldownInfo = OB.CooldownInfo end
    if A.GetActionCooldownDuration then button.GetCooldownDuration = OB.CooldownDuration end
    if A.GetActionCharges then button.GetChargeInfo = OB.ChargeInfo end
    if A.GetActionChargeDuration then button.GetChargeDuration = OB.ChargeDuration end
    if A.GetActionLossOfControlCooldownInfo then button.GetLoCCooldownInfo = OB.LossOfControl end
    if A.GetActionLossOfControlCooldownDuration then button.GetLoCCooldownDuration = OB.LossOfControlDuration end
end

-- A bar back in sight (a vehicle left, a pet battle over, Alt-Z, Edit Mode) has the library redraw each button in
-- full, and out of combat that redraw ends in a secure run per button for the empty-slot mouse rule: up to 96 in
-- one frame. That rule already follows every slot change while the bar is hidden (OB.QueueMouse), so the redraw
-- on show leaves it out, as the light redraw does (OB.WatchSlot).
function OB.OnButtonShow(self)
    local header = self.header
    self.header = OB.NO_HEADER
    OB.ForgetCharges(self)
    local ok, err = pcall(self.flareLabShow, self)
    self.header = header
    if not ok then geterrorhandler()(err) end
end
function OB.QuietShow(button)
    local show = button:GetScript("OnShow")
    if not show or show == OB.OnButtonShow then return end
    button.flareLabShow = show
    button:SetScript("OnShow", OB.OnButtonShow)
end

-- A key on a flyout slot presses Blizzard's hidden button, and Blizzard opens the flyout on it, out of sight. Keys
-- bound to a slot holding a flyout click our button instead (its own flyout), out of combat; a change in a fight
-- waits for its end
function OB.UpdateFlyoutKeys()
    if not OB.built then return end
    if InCombatLockdown() then OB.flyoutPending = true return end
    OB.flyoutPending = nil
    local owner = OB.flyoutOwner
    if not owner then
        owner = CreateFrame("Frame")
        OB.flyoutOwner = owner
    end
    if not (GetActionInfo and GetBindingKey) then return end
    -- (one list kept, no table per button)
    local want = OB.flyoutWant
    wipe(want)
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do
            local action = button._state_type == "action" and button._state_action
            if action and button.commandName and GetActionInfo(action) == "flyout" then
                OB.AddFlyoutKeys(want, button:GetName(), GetBindingKey(button.commandName))
            end
        end
    end
    -- (setting them fires UPDATE_BINDINGS again: only a change is written)
    local sig = table.concat(want, ";")
    if sig == OB.flyoutSig then return end
    OB.flyoutSig = sig
    ClearOverrideBindings(owner)
    for _, pair in ipairs(want) do
        local key, name = pair:match("^(.-)\t(.+)$")
        SetOverrideBindingClick(owner, false, key, name, "Keybind")
    end
end

OB.flyoutWant = {}
-- each bound key with the button it clicks (a tab between: "=" is a key name)
function OB.AddFlyoutKeys(want, name, key, ...)
    if key == nil then return end
    want[#want + 1] = key .. "\t" .. name
    return OB.AddFlyoutKeys(want, name, ...)
end
function OB.FlushFlyoutKeys()
    OB.flyoutQueued = nil
    OB.UpdateFlyoutKeys()
end
function OB.QueueFlyoutKeys()
    if OB.flyoutQueued then return end
    OB.flyoutQueued = true
    C_Timer.After(0, OB.FlushFlyoutKeys)
end

-- the Leave Vehicle button (flight paths) is a child of Blizzard's bar 1: it stays out when that bar is parked
function OB.FreeVehicleLeave()
    local button = _G.MainMenuBarVehicleLeaveButton
    if button and not InCombatLockdown() and button:GetParent() ~= UIParent then button:SetParent(UIParent) end
end

-- ConsolePort ships LibButtonGlow, which LibActionButton then uses on our buttons too: FlareUI's Proc Glow already
-- glows them, so its second glow goes
function OB.HookButtonGlow()
    local LBG = LibStub("LibButtonGlow-1.0", true)
    if not LBG or OB.glowHooked or not LBG.ShowOverlayGlow then return end
    OB.glowHooked = true
    hooksecurefunc(LBG, "ShowOverlayGlow", function(button)
        if type(button) == "table" and button.flareBar and LBG.HideOverlayGlow then LBG.HideOverlayGlow(button) end
    end)
end

-- Glowing Bars finds our buttons through LibActionButton but on no bar: its public API puts each on its bar number
function OB.RegisterGlowingBars()
    local api = _G.GlowingBars
    if OB.glowingBars or type(api) ~= "table" or type(api.RegisterButton) ~= "function" then return end
    OB.glowingBars = true
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do pcall(api.RegisterButton, button, def.n) end
    end
end

-- ManaRise fills Blizzard's buttons and those of the bar addons it knows; other bar
-- addons register through its public ManaRise_RegisterBarAddon (README "For addon authors"). Ours: the shared
-- LibActionButton, only buttons named like ours. It follows the library's callbacks, so paging is picked up.
function OB.RegisterManaRise()
    local register = _G.ManaRise_RegisterBarAddon
    if OB.manaRise or type(register) ~= "function" then return end
    OB.manaRise = true
    pcall(register, { name = "FlareUI", lib = "LibActionButton-1.0", prefix = "FlareUI_ActionBar" })
end

-- SpellCoda labels Blizzard's buttons (hidden with ours on) and those of the bar addons it knows; other frames
-- register through its public SpellCoda:RegisterFrameAsSpellOverlay(frame, spellId), called again when the
-- spell changes. Ours: each button with the spell of its slot (a macro: its spell), after every update of
-- the library, so paging and new slots follow. SpellCoda skips spells it has no data for.
function OB.CodaSpell(button)
    local action = button._state_type == "action" and button._state_action or nil
    if not (action and GetActionInfo) then return nil end
    local ok, kind, id, subType = pcall(GetActionInfo, action)
    if not (ok and canaccessvalue(kind) and canaccessvalue(id)) then return nil end
    if kind == "spell" then return id end
    if kind == "macro" then
        if subType == "spell" then return id end
        local spell = GetMacroSpell and GetMacroSpell(id)
        if canaccessvalue(spell) then return spell end
    end
    return nil
end
function OB.SyncSpellCoda(button)
    local coda = _G.SpellCoda
    if not (coda and type(coda.RegisterFrameAsSpellOverlay) == "function") then return end
    local spell = OB.CodaSpell(button)
    if spell == button.flareCodaSpell then return end
    button.flareCodaSpell = spell
    if spell then
        pcall(coda.RegisterFrameAsSpellOverlay, coda, button, spell)
    elseif type(coda.UnregisterFrameAsSpellOverlay) == "function" then
        pcall(coda.UnregisterFrameAsSpellOverlay, coda, button)
    end
end
function OB.RegisterSpellCoda()
    if not (OB.built and _G.SpellCoda) then return end
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do OB.SyncSpellCoda(button) end
    end
end

-- Masque skins FlareUI's bars 1-8: a group per bar under "FlareUI" (button:AddToMasque). The stance, pet and possess buttons stay Blizzard's,
-- and Masque skins those itself. Masque may load after FlareUI: ADDON_LOADED tries again.
function OB.RegisterMasque()
    local Masque = LibStub("Masque", true)
    if OB.masque or not (Masque and Masque.Group and OB.built) then return end
    OB.masque = {}
    for _, def in ipairs(OB.BARS) do
        local ok, group = pcall(Masque.Group, Masque, "FlareUI", def.label, def.key)
        if ok and group then
            OB.masque[def.key] = group
            for _, button in ipairs(OB.buttons[def.key] or {}) do pcall(button.AddToMasque, button, group) end
        end
    end
end

-- a new spell flies to its slot on Blizzard's bar 1 or 2 (IconIntroAnimation.lua), now hidden: to ours instead
function OB.HookIconIntro()
    local tracker = _G.IconIntroTracker
    if OB.introHooked or not (tracker and tracker.PushSpellToActionBar) then return end
    OB.introHooked = true
    hooksecurefunc(tracker, "PushSpellToActionBar", function(self)
        for _, intro in ipairs(self.iconList or {}) do
            local ours = not intro.isFree and intro.icon and OB.byTwin[intro.icon.button]
            if ours then
                intro:ClearAllPoints()
                intro:SetPoint("CENTER", ours, 0, 0)
                intro:SetFrameLevel(ours:GetFrameLevel() + 1)
            end
        end
    end)
end

--------------------------------------------------
-- 8. THE GRYPHONS: drawn by FlareUI from the game's own art (file 7948326, the action bar sheet;
-- nothing of Blizzard's is shipped): gryphons for the Alliance, wyverns for the Horde, none when neutral (Blizzard's
-- MainActionBarMixin:UpdateEndCaps). Each keeps its own spot and Hidden per layout. Bar Frame Art leaves them alone, as
-- on Forever (MAIN_ACTION_BAR_MANAGE_END_CAPS = false: each is its own Edit Mode system). Over the keybind text, always.
--------------------------------------------------
OB.CAP_ART = 7948326
OB.CAP_COORDS = {
    Alliance = { Left = { 0.000977, 0.469727, 0.000977, 0.274414 }, Right = { 0.471680, 0.940430, 0.000977, 0.274414 } },
    Horde    = { Left = { 0.000977, 0.469727, 0.276367, 0.549805 }, Right = { 0.471680, 0.940430, 0.276367, 0.549805 } },
}
OB.CAP_W, OB.CAP_H = 120, 70   -- (240 x 140 at the sheet's double size) until a layout gives its own

-- each gryphon's Art: Default (the player's faction, none when neutral), or one faction's art for all
OB.CAP_ART_FACTION = { alliance = "Alliance", horde = "Horde" }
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
    for _, c in ipairs(OB.CAPS) do
        local frame = OB.caps[c.key]
        local s = store and store[c.key]
        if type(s) ~= "table" then s = {} end
        frame:SetSize(s.w or OB.CAP_W, s.h or OB.CAP_H)
        frame:SetScale((s.scale or 100) / 100)   -- (the spot is kept in the gryphon's own scaled units, as Edit Mode gives it)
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
        local coords = OB.CapCoords(c.side, OB.CAP_ART_FACTION[s.art] or faction)
        if coords then frame.Texture:SetTexCoord(coords[1], coords[2], coords[3], coords[4]) end
        -- Art: None hides it; Edit Mode still shows it faintly, to be found and set back
        local none = s.art == "none"
        frame.Texture:SetAlpha(none and 0.4 or 1)
        local show = OB.swapped and (OB.editing or (coords ~= nil and not none))
        frame:SetShown(show and true or false)
    end
end

--------------------------------------------------
-- 9. EDIT MODE: each bar its own frame, with Blizzard's rows (its own names and order: EditModeSettingDisplayInfo)
-- and FlareUI's Fading after them (Visibility.lua). Number of Icons goes down to 1.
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

-- Bar Frame Art on: the frame and dividers round the bar
function OB.HasArt(def) return GetSetting(def, "hideArt", not def.main) == false end
-- with Bar Frame Art, Icon Scale in %: the whole bar's (Layout)
function OB.ClampArtScale(value) return math.max(70, math.min(150, tonumber(value) or 100)) end
function OB.ArtScale(def) return OB.ClampArtScale(GetSetting(def, "artScale", nil)) end

-- a bar's Button Scale in %: its own, else the profile's (the panel's old slider), else 111
function OB.ButtonScale(def)
    local own = tonumber(GetSetting(def, "buttonScale", nil))
    if own then return own end
    local db = GetDb()
    local old = db and tonumber(db.buttonScale)
    if old then return math.floor(old * 200 + 0.5) / 2 end
    return OB.BUTTON_SCALE
end

-- a row's hover text from the copy doc (ab.bar.*), so the dialog and the panel search share one text
function OB.Desc(copyKey)
    return ns.Settings and ns.Settings.Text and ns.Settings:Text(copyKey, "desc") or nil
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
        -- where button 1 sits; the default follows the orientation, as Blizzard's bars
        { name = L["Fill Direction"], kind = T.Dropdown, default = "default",
          values = {
              { text = L["Default"], value = "default", isRadio = true },
              { text = L["Bottom Left"], value = "BOTTOMLEFT", isRadio = true },
              { text = L["Bottom Right"], value = "BOTTOMRIGHT", isRadio = true },
              { text = L["Top Left"], value = "TOPLEFT", isRadio = true },
              { text = L["Top Right"], value = "TOPRIGHT", isRadio = true },
          },
          get = function() return GetSetting(def, "fill", "default") end,
          set = function(_, value) SetSetting(def, "fill", OB.FILL_CORNERS[value] and value or nil) end,
          desc = OB.Desc("ab.bar.fill") },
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
          set = function(_, value) SetSetting(def, "size", value) end,
          desc = OB.Desc("ab.bar.iconSize") },
        -- with the bar's art, Blizzard's 2 to 10, else down to -10: minValue is looked up each time the slider is drawn
        setmetatable({ name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_PADDING", L["Icon Padding"]), kind = T.Slider,
          default = OB.MIN_PAD, maxValue = 10, valueStep = 1,
          get = function() return GetSetting(def, "padding", OB.MIN_PAD) end,
          set = function(_, value) SetSetting(def, "padding", value) end },
          { __index = function(_, key)
              if key == "minValue" then return OB.PadFloor(GetSetting(def, "hideArt", not def.main) == false) end
          end }),
        -- each bar's own, once the panel's one slider: a bar without its own reads the profile's
        -- (named as Blizzard's Icon rows beside it; the panel's slider is Button Scale)
        -- With Bar Frame Art the buttons stay at 100% in their frames (ActionBars.KeepsBronze) and Icon Scale
        -- grows the whole bar, art and dividers too, so the art still fits: its own value (artScale, 100%
        -- until set), so bars that have the art look as they did
        setmetatable({ name = L["Icon Scale"], kind = T.Slider, minValue = 70, maxValue = 150, valueStep = 0.5,
          formatter = function(value) return value end,
          get = function()
              if OB.HasArt(def) then return OB.ArtScale(def) end
              return OB.ButtonScale(def)
          end,
          set = function(_, value)
              SetSetting(def, OB.HasArt(def) and "artScale" or "buttonScale", math.floor(value * 2 + 0.5) / 2)
          end,
          desc = OB.Desc("ab.bar.iconScale") },
          { __index = function(_, key)
              if key == "default" then return OB.HasArt(def) and 100 or OB.BUTTON_SCALE end
          end }),
    }
    -- Paging, on every bar: a page for each held key, target, stance and form (ActionBarsPaging.lua;
    -- it took over bar 1's Keep Page 1)
    if OB.PagingRows then
        for _, row in ipairs(OB.PagingRows(def)) do rows[#rows + 1] = row end
    end
    rows[#rows + 1] = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ALWAYS_SHOW_BUTTONS", L["Always Show Buttons"]), kind = T.Checkbox, default = true,
        get = function() return GetSetting(def, "alwaysShow", true) ~= false end,
        set = function(_, value) SetSetting(def, "alwaysShow", value and true or false) end }
    -- Bar Frame Art (saved inverted as hideArt): the frame round the bar and its dividers,
    -- the buttons in Blizzard's bronze frames at 100%, so Icon Scale and Skin Action Bars'
    -- border sit out. Bar 1 starts with it, the others without
    rows[#rows + 1] = { name = L["Bar Frame Art"], kind = T.Checkbox, default = def.main and true or false,
        get = function() return GetSetting(def, "hideArt", not def.main) == false end,
        set = function(_, value)
            SetSetting(def, "hideArt", not value)
            local holder = OB.holders[def.key]
            if holder then LEM:RefreshFrameSettings(holder) end   -- (Icon Scale shows or hides, Icon Padding's lowest changes)
        end,
        desc = OB.Desc("ab.bar.art") }
    -- Page Arrows (Blizzard's Hide Bar Scrolling, still saved inverted as hideScroll): named for what it
    -- shows, as the rest of the section
    if def.main then
        rows[#rows + 1] = { name = L["Page Arrows"], kind = T.Checkbox, default = true,
            get = function() return not GetSetting(def, "hideScroll", false) end,
            set = function(_, value) SetSetting(def, "hideScroll", not value) end,
            desc = OB.Desc("ab.bar.pageArrows") }
    end
    -- in sections, one open at a time, as the unit frames' dialogs (no scroll bar): Size (the grid),
    -- Look (the art and the empty buttons), Paging (its pages); Visibility.lua adds Fading after
    if not ns.EditSections then return rows end
    local Section, settings = ns.EditSections()
    for _, part in ipairs({ "Size", "Look", "Paging" }) do
        local list = {}
        for _, row in ipairs(rows) do
            if OB.RowPart(row) == part then list[#list + 1] = row end
        end
        Section(part, list)
    end
    return settings
end

-- a bar row's section: switches in Look, the page picks in Paging, the rest (the grid) in Size
function OB.RowPart(row)
    if row.kind == LEM.SettingType.Checkbox then return "Look" end
    if row.flarePage then return "Paging" end
    return "Size"
end

-- the gryphon's saved table in this layout, made its own (not the copy it falls back to)
local function CapStore(c)
    local store = OB.Store()
    if not store then return nil end
    local s = rawget(store, c.key)
    if type(s) ~= "table" then
        s = {}
        local from = store[c.key]
        if type(from) == "table" then for k, v in pairs(from) do s[k] = v end end
        store[c.key] = s
    end
    return s
end

-- Scale (Blizzard gives its gryphons none): grows and shrinks about the gryphon's centre
function OB.SetCapArt(c, value)
    local s = CapStore(c)
    if not s then return end
    s.art = (OB.CAP_ART_FACTION[value] or value == "none") and value or nil
    OB.LayoutCaps()
end

function OB.SetCapScale(c, value)
    local s = CapStore(c)
    local frame = OB.caps and OB.caps[c.key]
    if not (s and frame) then return end
    local old, new = frame:GetScale(), value / 100
    local left, bottom = frame:GetLeft(), frame:GetBottom()
    if left and bottom then
        local w, h = frame:GetSize()
        local cx, cy = (left + w / 2) * old, (bottom + h / 2) * old
        s.point, s.x, s.y = "BOTTOMLEFT", cx / new - w / 2, cy / new - h / 2
        s.w, s.h = w, h
    end
    s.scale = value ~= 100 and value or nil
    OB.LayoutCaps()
end

local function CapSettings(c)
    local T = LEM.SettingType
    return {
        -- None first: hides the gryphon (Fading's Never does too)
        { name = L["Art"], kind = T.Dropdown, default = "default",
          values = {
              { text = L["None"], value = "none", isRadio = true },
              { text = L["Default"], value = "default", isRadio = true },
              { text = L["Alliance Gryphons"], value = "alliance", isRadio = true },
              { text = L["Horde Wyverns"], value = "horde", isRadio = true },
          },
          get = function()
              local store = OB.Store()
              local s = store and store[c.key]
              return type(s) == "table" and (OB.CAP_ART_FACTION[s.art] or s.art == "none") and s.art or "default"
          end,
          set = function(_, value) OB.SetCapArt(c, value) end },
        { name = L["Scale"], kind = T.Slider, default = 100, minValue = 50, maxValue = 200, valueStep = 5,
          formatter = function(value) return value end,   -- (plain: "100%" clips the value box)
          get = function()
              local store = OB.Store()
              local s = store and store[c.key]
              return type(s) == "table" and s.scale or 100
          end,
          set = function(_, value) OB.SetCapScale(c, value) end },
    }
end

-- a bar dropped against another bar in Edit Mode is pinned to it, as Blizzard's snapped bars: moving
-- that bar moves it too. The pin is FlareEditMode's (SetFramePinnable); the plain spot is kept beside it, used when
-- the other bar can't be found or would end up pinned to this one.
function OB.Pin(frame, pin)
    if type(pin) ~= "table" or type(pin.to) ~= "string" or type(pin.point) ~= "string" then return false end
    local target = _G[pin.to]
    if not target or target == frame or not (target.GetNumPoints and target.def) then return false end
    local loops = LEM.internal and LEM.internal.AnchoredTo
    if loops and loops(target, frame) then return false end
    return pcall(frame.SetPoint, frame, pin.point, target, pin.relativePoint or pin.point,
        tonumber(pin.x) or 0, tonumber(pin.y) or 0) and true or false
end

local function OnBarMoved(holder, layoutName, point, x, y, pin)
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
    s.pin = type(pin) == "table" and { to = pin.to, point = pin.point, relativePoint = pin.relativePoint,
        x = math.floor(pin.x * 10 + 0.5) / 10, y = math.floor(pin.y * 10 + 0.5) / 10 } or nil
end
OB.OnBarMoved = OnBarMoved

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

-- Leaves Edit Mode and opens Quick Keybind Mode, as the Settings button in Edit Mode does (Registry.lua):
-- unsaved Blizzard changes first, since Edit Mode's own question isn't opened from FlareUI's code.
function OB.QuickKeybindFromEditMode()
    local manager = _G.EditModeManagerFrame
    if manager and manager:IsShown() then
        if manager.HasActiveChanges and manager:HasActiveChanges() then
            if UIErrorsFrame then UIErrorsFrame:AddMessage(L["Save or revert your Edit Mode changes first."], 1, 0.1, 0.1) end
            return
        end
        HideUIPanel(manager)
    end
    if ns.OpenQuickKeybind then ns.OpenQuickKeybind() end
end

function OB.AddEditMode()
    for _, def in ipairs(OB.BARS) do
        local holder = OB.holders[def.key]
        LEM:AddFrame(holder, OnBarMoved, { point = "BOTTOM", x = 0, y = 2 + (def.n - 1) * 48 }, def.label)
        if LEM.SetFramePinnable then LEM:SetFramePinnable(holder, true) end
        LEM:AddFrameSettings(holder, function() return OB.BarSettings(def) end)
        -- Quick Keybind Mode, as on Blizzard's bar dialogs
        if LEM.AddFrameSettingsButtons then
            LEM:AddFrameSettingsButtons(holder, { { text = _G.QUICK_KEYBIND_MODE or "Quick Keybind Mode",
                click = OB.QuickKeybindFromEditMode } })
        end
    end
    for _, c in ipairs(OB.CAPS) do
        local frame = OB.caps[c.key]
        LEM:AddFrame(frame, OnCapMoved, { point = "BOTTOM", x = c.side == "Left" and -300 or 300, y = 0 }, frame.editModeName)
        LEM:AddFrameSettings(frame, function() return CapSettings(c) end)
    end
    -- a layout loaded or switched: a moment later, once Blizzard has applied it to its own bars (copied from)
    LEM:RegisterCallback("layout", function(layoutName)
        C_Timer.After(0.1, function() OB.Activate(layoutName) end)
    end)
    LEM:RegisterCallback("enter", function()
        OB.editing = true
        if OB.Small then OB.Small.WatchTicks() end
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
-- 10. BUILD (from ActionBars:Init, out of combat) AND ACTIVATE (each layout: its copy first, then the swap)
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
    OB.firstSwap = not OB.swapped
    if not OB.swapped then
        OB.swapped = true
        OB.QuietTwins()   -- (Blizzard's bars hidden from now: their copies stop following cooldowns and forms)
        for _, def in ipairs(OB.BARS) do
            local bar = _G[def.blizz]
            if bar then ns.HideFrameSecurely(bar, true) end
        end
        if OB.Small then OB.Small.Swap() end
        OB.FreeVehicleLeave()
        OB.ApplyPaging()
    end
    local ok, err = pcall(OB.LayoutAll, layoutName)
    OB.firstSwap = nil
    if not ok then error(err, 0) end
    OB.UpdateVisibilityAll()
end

-- A slot's kind: empty, or what it holds. A macro with a mouseover condition fires ACTIONBAR_SLOT_CHANGED each time
-- the mouse moves on or off a unit (its icon is drawn again) with the slot's kind the same; going over every button's
-- mouse in the secure code on each of those slowed the game down while the mouse swept a crowd. So only a slot that
-- was filled, emptied or given another kind counts. Slot 0 (or none) is every slot.
OB.slotKinds = {}
function OB.SlotKindChanged(slot)
    if not canaccessvalue(slot) or type(slot) ~= "number" or slot == 0 then
        wipe(OB.slotKinds)
        return true
    end
    local has, kind = C_ActionBar.HasAction(slot), (GetActionInfo(slot))
    if not (canaccessvalue(has) and canaccessvalue(kind)) then
        OB.slotKinds[slot] = nil
        return true
    end
    local now = has and (kind or "action") or kind or "empty"
    if OB.slotKinds[slot] == now then return false end
    OB.slotKinds[slot] = now
    return true
end
-- The same event redraws the slot's button, and out of a fight LibActionButton then runs the button's OnStateChanged in
-- the secure code as well: a full secure run for every mouseover macro on the bars, on each unit the mouse crosses. That
-- snippet only sets the empty slot's mouse, which a macro followed by a macro in the same slot never changes: the button
-- is drawn again without it (its header stands aside for the redraw) and without setting its key text again.
-- Over a crowd the same macro is drawn again many times a second (ns.MacroRedraw: the slot still holds that macro).
-- The first redraw after a quiet spell goes in full at once. Those after it only draw what can change between two
-- units (OB.LightRedraw: the icon, the count and the cooldown); usable and range tints have their own events. One
-- full redraw follows when the mouse rests for REDRAW_GAP, and at most every REDRAW_MAX while it keeps sweeping, so a
-- macro that switches spells also gets its glow, flyout and border, and the button always ends drawn as the slot is.
OB.NO_HEADER = { SetFrameRef = function() end, Execute = function() end }
OB.REDRAW_GAP, OB.REDRAW_MAX = 0.25, 1
-- The same icon as the last light redraw: the macro still casts that spell, so its count and cooldown stand too
-- (a full redraw forgets the icon, so the first light one after it always draws).
function OB.LightRedraw(button, slot)
    OB.lastLight = GetTime()
    local icon, texture = button.icon, GetActionTexture(slot)
    local readable = canaccessvalue(texture)
    if readable and texture ~= nil and texture == button.flareLightTexture then return end
    button.flareLightTexture = readable and texture or nil
    if icon and (texture or not readable) then icon:SetTexture(texture) end
    if button.Count and button.GetDisplayCount then
        local ok, count = pcall(button.GetDisplayCount, button)
        if ok then button.Count:SetText(count) end
    end
    OB.ForgetCharges(button)
    if button.UpdateAlpha then button:UpdateAlpha() end   -- (LibActionButton's cooldown update)
    if ns.ActionBars and ns.ActionBars.OnUpdateCooldown then ns.ActionBars.OnUpdateCooldown(button) end
end
function OB.WatchSlot(button)
    local redraw = button.OnActionBarSlotChanged
    if not redraw then return end
    local function full(self)
        self.flareLightTexture = nil
        OB.ForgetCharges(self)
        local header = self.header
        self.header, self.flareSameMacro = OB.NO_HEADER, true
        local ok, err = pcall(redraw, self)
        self.header, self.flareSameMacro = header, nil
        if not ok then geterrorhandler()(err) end
    end
    local function later()
        button.flareRedrawQueued = nil
        local start, last = button.flareStormStart, button.flareStormLast
        if not start then return end
        -- (hidden since: the library redraws it in full as it shows)
        if not OB.InSight(button) then button.flareStormStart = nil return end
        local now = GetTime()
        local due = math.min(last + OB.REDRAW_GAP, start + OB.REDRAW_MAX)
        if now < due then
            button.flareRedrawQueued = true
            C_Timer.After(due - now, later)
            return
        end
        -- resting: the sweep is over; still sweeping: the next full redraw at most REDRAW_MAX from now
        button.flareStormStart = now < last + OB.REDRAW_GAP and now or nil
        full(button)
    end
    button.OnActionBarSlotChanged = function(self)
        -- A button out of sight (its bar hidden or switched off, a pet battle, a vehicle) is not drawn: the library
        -- draws it in full as it shows (its OnShow), so it comes back up to date.
        if not OB.InSight(self) then return end
        OB.ForgetCharges(self)
        local slot = self._state_type == "action" and self._state_action or nil
        local kind = slot and (GetActionInfo(slot))
        if not canaccessvalue(kind) then kind = nil end
        local same = kind == "macro" and self.flareMacroSlot == slot
        self.flareMacroSlot = kind == "macro" and slot or nil
        if not same then
            self.flareStormStart = nil
            return redraw(self)
        end
        if not ns.MacroRedraw(slot) then
            self.flareStormStart = nil
            return full(self)
        end
        local now, start = GetTime(), self.flareStormStart
        if not start or now - self.flareStormLast > OB.REDRAW_GAP then
            self.flareStormStart, self.flareStormLast = now, now
            return full(self)
        end
        self.flareStormLast = now
        OB.LightRedraw(self, slot)
        if not self.flareRedrawQueued then
            self.flareRedrawQueued = true
            C_Timer.After(OB.REDRAW_GAP, later)
        end
    end
end
-- LibActionButton's own events, for FlareUI's bars (a newer copy of the library from another addon sets its
-- handler again, and the bars work as before, without these):
-- * ACTIONBAR_SLOT_CHANGED: it walks every button it made to find the slot's. Over a crowd mouseover macros send
--   hundreds a second; its index of buttons by action (buttonsByAction) gives the same buttons at once.
-- * ACTIONBAR_UPDATE_COOLDOWN: each one reads every filled button's cooldown (~3 ms a pass with a full set of
--   bars), and a fight or a mouseover macro sends many. At most one pass each COOLDOWN_GAP, the ones in
--   between folded into one more after it, so the bars always end drawn as the game has them. The player's own cast
--   (OB.CAST_EVENTS) lets the next one through at once: its global cooldown shows in the same frame. A mouseover
--   macro's own button has its cooldown from the light redraw.
OB.COOLDOWN_GAP = 0.1
function OB.Sweeping()
    return OB.lastLight ~= nil and GetTime() - OB.lastLight < OB.REDRAW_GAP
end
-- the slot's buttons, each told its slot changed (no table per event: hundreds a second while mouseover macros sweep).
-- The calls come after the walk: a button's update can move it between the index's lists.
OB.slotHits = {}
function OB.SlotButtons(lib, slot)
    local byAction = lib.buttonsByAction
    local list = byAction and byAction[slot]
    if not list then return 0 end
    -- (a slot event from inside one of these updates gets its own list)
    local nested = OB.slotBusy
    local hits, n = nested and {} or OB.slotHits, 0
    for button in pairs(list) do
        if button._state_type == "action" and tonumber(button._state_action) == slot then n = n + 1 hits[n] = button end
    end
    OB.slotBusy = true
    for i = 1, n do
        local button = hits[i]
        hits[i] = nil
        button:OnActionBarSlotChanged()
    end
    OB.slotBusy = nested
    return n
end
-- Range checking is one switch per slot, shared with Blizzard's buttons, and a Blizzard button turns it off as it
-- hides (ActionBarButtonRangeCheckFrame:UnregisterFrame). Parking Blizzard's bars hid them after the library had turned
-- it on for FlareUI's buttons, so those slots got no ACTION_RANGE_CHECK_UPDATE and nothing went red out of range. A
-- slot one of FlareUI's buttons shows is turned back on. (The fix as VoidBars does it, MIT, by Vede.) The library turns
-- a slot off only when its last button leaves it, so its own switch-offs find no button here and stand.
function OB.KeepRangeChecks(lib)
    if OB.rangeKept or not (C_ActionBar and C_ActionBar.EnableActionRangeCheck and lib and lib.buttonsByAction) then return end
    OB.rangeKept = true
    hooksecurefunc(C_ActionBar, "EnableActionRangeCheck", function(slot, on)
        if on or not canaccessvalue(slot) or type(slot) ~= "number" then return end
        local list = lib.buttonsByAction[slot]
        if not list then return end
        for button in pairs(list) do
            if button.flareBar then
                C_ActionBar.EnableActionRangeCheck(slot, true)
                return
            end
        end
    end)
end
-- (no range switching here: the game counts EnableActionRangeCheck calls per slot, and unbalanced addon calls broke
-- that count past a /reload, up to a client crash. Range stays as Blizzard and the library set it)
-- Each bar keeps whether it is in sight (flareShown, from its own show and hide, which Alt-Z, a vehicle and
-- Visibility > Never all go through): the passes ask one flag per bar, not the game once per button.
function OB.OnBarShow(holder)
    if type(holder) == "table" then holder.flareShown = true end
    -- the Active Highlight walks skip hidden buttons: one full pass for the bar back in sight
    local AB = ns.ActionBars
    if AB and AB.ShownAgain then AB.ShownAgain() end
end
function OB.OnBarHide(holder)
    holder.flareShown = false
end
-- one of our buttons in sight: its bar's flag (a button without one of our bars: the game's answer)
function OB.InSight(button)
    local holder = button.flareBar and OB.holders[button.flareBar]
    local shown = holder and holder.flareShown
    if shown ~= nil then return shown end
    return button:IsVisible()
end
-- the cooldown pass rides on the library's own handler (true while that handler is ours: ActionBars.lua's fallback
-- frame stands down)
function OB.CooldownWrapped()
    local frame = OB.lib and OB.lib.eventFrame
    return frame ~= nil and frame.flareWrapped ~= nil and frame:GetScript("OnEvent") == frame.flareWrapped
end
-- The library's cooldown pass, done here: the same reads on every filled button but those out of sight (the library
-- redraws a button in full as it shows), with FlareUI's dim, Flash When Ready and Fake Cooldown Manager in the same
-- walk (asked once a pass whether any of them is on). The tooltip of the button under the mouse is refreshed, as the
-- library does. The pass also learns whether anything of ours is cooling down (OB.cdLive: the idle sleep).
function OB.CooldownPass(lib)
    local filled = lib.actionButtons
    if not filled then return end
    local AB = ns.ActionBars
    local after = AB and AB.OnUpdateCooldown
    local watch = not (AB and AB.CooldownWatched) or AB.CooldownWatched()
    local tip = GameTooltip
    local owner = tip and not tip:IsForbidden() and tip:GetOwner() or nil
    OB.ReadLoC()
    OB.cdStamp = OB.cdStamp + 1
    OB.cdSeen, OB.cdInPass = false, true
    for button in pairs(filled) do
        local own = button.flareBar
        if not own then OB.cdSeen = true end   -- (another addon's button: its cooldowns are not ours to know)
        if not own or OB.InSight(button) then
            if button.UpdateAlpha then button:UpdateAlpha() end   -- (the library's cooldown update)
            if owner == button and button.UpdateTooltip then button:UpdateTooltip() end
            if after and own and (watch or button.FlareUI_OnCD) then after(button) end
        end
    end
    OB.cdInPass = false
    OB.cdLive = (OB.cdSeen or OB.locOn) and true or false
end
-- ACTION_USABLE_CHANGED without the slots only hidden buttons of ours hold (no table per event)
OB.usableKeep = {}
function OB.UsableInSight(lib, changes)
    local keep, n = OB.usableKeep, 0
    for i = #keep, 1, -1 do keep[i] = nil end
    for _, change in ipairs(changes) do
        local slot = change.slot
        local list = canaccessvalue(slot) and lib.buttonsByAction[slot]
        local wanted = not list
        if list then
            for button in pairs(list) do
                if not button.flareBar or OB.InSight(button) then wanted = true break end
            end
        end
        if wanted then n = n + 1 keep[n] = change end
    end
    return keep, n
end
function OB.KeysAgain()
    local AB = ns.ActionBars
    if not (AB and AB.UpdateHotkeyText) then return end
    for _, def in ipairs(OB.BARS) do
        for _, button in ipairs(OB.buttons[def.key] or {}) do
            button.fuiKeysDone = nil
            AB.UpdateHotkeyText(button)
        end
    end
end
-- ACTION_USABLE_CHANGED carries each slot's usable answer; FlareUI's colour hook takes it from here while the library
-- paints, instead of asking the game again (OB.UsableFor)
function OB.UsableFor(slot)
    local change = OB.usableNow and OB.usableNow[slot]
    if change then return change.usable, change.noMana end
end
-- does the button cast this spell (its base spell, as SPELL_UPDATE_ICON names it)? Unsure (another kind, a value
-- the client hides): yes, so it updates as before
function OB.HoldsSpell(button, spellID)
    local kind, id = button._state_type, button._state_action
    if kind == "action" then
        if not (canaccessvalue(id) and type(id) == "number") then return true end
        kind, id = GetActionInfo(id)
        if kind == "macro" then
            if not GetMacroSpell then return true end
            id = GetMacroSpell(id)
            kind = id and "spell" or "macro"
        end
    end
    if kind == "item" or kind == "macro" or kind == "empty" or kind == nil then return false end
    if kind ~= "spell" then return true end
    if not canaccessvalue(id) then return true end
    if id == spellID then return true end
    local base = FindBaseSpellByID and FindBaseSpellByID(id)
    return canaccessvalue(base) and base == spellID or false
end

-- IDLE SLEEP: the game sends the cooldown event often with nothing changing (standing still too). While the last pass
-- found nothing of ours cooling down (OB.cdLive false) and none of CD_WAKE came in the last CD_AWAKE seconds, a
-- cooldown event draws nothing. Any of them (a cast, a slot, usable, charges, loss of control, gear, a form, a vehicle,
-- a loading screen) wakes it again; a bar coming into sight redraws itself in full.
OB.CD_AWAKE = 2
OB.CD_WAKE = { ACTIONBAR_SLOT_CHANGED = true, ACTION_USABLE_CHANGED = true, SPELL_UPDATE_CHARGES = true,
    LOSS_OF_CONTROL_ADDED = true, LOSS_OF_CONTROL_UPDATE = true, UNIT_SPELLCAST_SENT = true,
    UNIT_SPELLCAST_START = true,
    UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_INTERRUPTED = true, UNIT_SPELLCAST_CHANNEL_START = true,
    UNIT_SPELLCAST_EMPOWER_START = true, PLAYER_EQUIPMENT_CHANGED = true, UNIT_INVENTORY_CHANGED = true,
    UPDATE_SHAPESHIFT_FORM = true, UPDATE_VEHICLE_ACTIONBAR = true, PLAYER_ENTERING_WORLD = true, SPELLS_CHANGED = true,
    PET_BAR_UPDATE = true }
-- the slots' charges are asked again (a spell learnt or changed in place, a vehicle's bar, a loading screen)
OB.CHARGES_AGAIN = { SPELLS_CHANGED = true, UPDATE_VEHICLE_ACTIONBAR = true, PLAYER_ENTERING_WORLD = true }
-- these only hide a ground-target circle: with none up there is nothing to do (OB.reticleLive)
OB.RETICLE_HIDE = { UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_FAILED = true, UNIT_SPELLCAST_RETICLE_CLEAR = true }
function OB.ReticleUp(lib)
    for button in pairs(lib.buttonRegistry or lib.activeButtons or OB.usableKeep) do
        local reticle = button.TargetReticleAnimFrame
        if reticle and reticle:IsShown() then return true end
    end
    return false
end
OB.cdSeq, OB.cdPassSeq = 0, 0
OB.mountList, OB.mountPool, OB.mountSeen = {}, {}, {}
-- PLAYER_MOUNT_DISPLAY_CHANGED: the library tints every filled button again, hidden ones too. The slots of buttons in
-- sight go through its usable path with no answer (it asks the game). Another kind of button: its own walk.
function OB.MountUsable(lib, frame, original, ...)
    local list, pool, seen, n = OB.mountList, OB.mountPool, OB.mountSeen, 0
    wipe(seen)
    for button in pairs(lib.activeButtons) do
        if button._state_type ~= "action" then n = -1 break end
        local slot = button._state_action
        if slot and not seen[slot] and (not button.flareBar or OB.InSight(button)) then
            seen[slot] = true
            n = n + 1
            local change = pool[n] or {}
            pool[n] = change
            change.slot = slot
            list[n] = change
        end
    end
    if n < 0 then
        wipe(list)
        return original(frame, "PLAYER_MOUNT_DISPLAY_CHANGED", ...)
    end
    local ok, err = true, nil
    if n > 0 then ok, err = pcall(original, frame, "ACTION_USABLE_CHANGED", list) end
    wipe(list)
    if not ok then error(err, 0) end
end
-- the player's cast arrived after a cooldown event that is waiting for its turn: that pass in the next frame (the
-- global cooldown's swipe shows then, not up to COOLDOWN_GAP later)
function OB.KickCooldown()
    OB.cdKicked = nil
    if OB.FlushCooldown then OB.FlushCooldown() end
end
function OB.WrapLibraryEvents(lib)
    local frame = lib and lib.eventFrame
    local original = frame and frame:GetScript("OnEvent")
    if not original or frame.flareWrapped == original then return end
    OB.lib = lib
    -- (the library's own pass only if its list of filled buttons is missing)
    local function cooldowns()
        if lib.actionButtons then OB.CooldownPass(lib) else original(frame, "ACTIONBAR_UPDATE_COOLDOWN") end
    end
    local function pass(now)
        OB.cooldownAt = now + OB.COOLDOWN_GAP
        OB.cdPassSeq = OB.cdSeq
        cooldowns()
    end
    -- a waiting pass: none if a pass came since the last event (a cast let one through at once)
    local function flushCooldown()
        OB.cooldownQueued = nil
        if OB.cdSeq == OB.cdPassSeq then return end
        pass(GetTime())
    end
    OB.FlushCooldown = flushCooldown
    local function handler(self, event, arg1, ...)
        if OB.CD_WAKE[event] then OB.cdAwakeUntil = GetTime() + OB.CD_AWAKE end
        if OB.CHARGES_AGAIN[event] then OB.chargeGen = OB.chargeGen + 1 end
        if event == "ACTIONBAR_SLOT_CHANGED" and lib.buttonsByAction and canaccessvalue(arg1)
            and type(arg1) == "number" and arg1 > 0 then
            OB.SlotButtons(lib, arg1)
            return
        end
        -- the cooldown event, and the loss of control ones (the library ran those uncapped over every button, hidden
        -- ones too): one capped pass over the buttons in sight
        if event == "ACTIONBAR_UPDATE_COOLDOWN" or event == "LOSS_OF_CONTROL_ADDED"
            or event == "LOSS_OF_CONTROL_UPDATE" then
            local loc = event ~= "ACTIONBAR_UPDATE_COOLDOWN"
            if loc and not lib.actionButtons then return original(self, event, arg1, ...) end
            local now = GetTime()
            if loc then
                OB.ReadLoC()
            elseif OB.cdLive == false and not OB.castOpen and lib.actionButtons and (OB.cdAwakeUntil or 0) <= now then
                return   -- (asleep)
            end
            OB.cdSeq = OB.cdSeq + 1
            if OB.cooldownAt and now < OB.cooldownAt and not OB.castOpen then
                if not OB.cooldownQueued then
                    OB.cooldownQueued = true
                    C_Timer.After(OB.cooldownAt - now, flushCooldown)
                end
                return
            end
            OB.castOpen = nil
            pass(now)
            return
        end
        -- the library has just written every button's raw key ("SHIFT-R"): FlareUI's key text at once, in the
        -- same frame (no flash of the raw key)
        if event == "UPDATE_BINDINGS" or event == "GAME_PAD_ACTIVE_CHANGED" then
            -- (Auto Wand took or gave back right-click: no button's key changed)
            if event == "UPDATE_BINDINGS" and ns.WandRebound and ns.WandRebound() then return end
            original(self, event, arg1, ...)
            OB.KeysAgain()
            return
        end
        -- a spell's icon changed: the library updates every filled button in full; only the ones holding that spell
        -- need it (the event names the base spell; none named: all, as before)
        if event == "SPELL_UPDATE_ICON" and canaccessvalue(arg1) and type(arg1) == "number" and lib.activeButtons then
            for button in pairs(lib.activeButtons) do
                if OB.HoldsSpell(button, arg1) then
                    OB.ForgetCharges(button)
                    button:UpdateAction(true)
                end
            end
            return
        end
        if event == "ACTION_USABLE_CHANGED" and type(arg1) == "table" then
            local bySlot = OB.usableSlots or {}
            OB.usableSlots = bySlot
            for _, change in ipairs(arg1) do
                if canaccessvalue(change.slot) and canaccessvalue(change.usable) and canaccessvalue(change.noMana) then
                    bySlot[change.slot] = change
                end
            end
            OB.usableNow = bySlot
            -- (only the slots a button in sight holds: a hidden one is redrawn as it shows)
            local keep, n = OB.UsableInSight(lib, arg1)
            local ok, err = true, nil
            if n > 0 then ok, err = pcall(original, self, event, keep, ...) end
            for i = n, 1, -1 do keep[i] = nil end
            OB.usableNow = nil
            wipe(bySlot)
            if not ok then error(err, 0) end
            return
        end
        -- the pet's auras and flags: the library redraws every button's checked and flash state for its pet buttons.
        -- Ours are action buttons whose checked look the game drives (actionButtonUI); the attack flash has its own
        -- events. Only while no button of another kind is in the library
        if (event == "UNIT_AURA" or event == "UNIT_FLAGS") and lib.nonActionButtons
            and not next(lib.nonActionButtons) then
            return
        end
        if OB.RETICLE_HIDE[event] then
            if not OB.reticleLive then return end
            original(self, event, arg1, ...)
            OB.reticleLive = OB.ReticleUp(lib)
            return
        end
        if event == "UNIT_SPELLCAST_RETICLE_TARGET" then
            original(self, event, arg1, ...)
            OB.reticleLive = true
            return
        end
        -- charges: the count of every filled button, hidden ones too, and several times a frame (regeneration ticks).
        -- Once a frame, the buttons in sight (a hidden one is redrawn as it shows)
        if event == "SPELL_UPDATE_CHARGES" and lib.activeButtons then
            local now = GetTime()
            if OB.chargesAt == now then return end
            OB.chargesAt = now
            for button in pairs(lib.activeButtons) do
                if (not button.flareBar or OB.InSight(button)) and button.Count and button.GetDisplayCount then
                    button.Count:SetText(button:GetDisplayCount())
                end
            end
            return
        end
        -- a vehicle's bar or a loading screen: the library redraws every button it made in full. The ones in sight
        -- now; a hidden one is redrawn as it shows
        if (event == "UPDATE_VEHICLE_ACTIONBAR" or event == "PLAYER_ENTERING_WORLD") and lib.buttonRegistry then
            for button in pairs(lib.buttonRegistry) do
                if not button.flareBar or OB.InSight(button) then button:UpdateAction(true) end
            end
            return
        end
        if event == "PLAYER_MOUNT_DISPLAY_CHANGED" and lib.activeButtons then
            return OB.MountUsable(lib, self, original, arg1, ...)
        end
        return original(self, event, arg1, ...)
    end
    frame:SetScript("OnEvent", handler)
    frame.flareWrapped = handler
end

-- one pass a frame, however many slots changed in it
function OB.FlushMouse()
    OB.mouseQueued = nil
    OB.RefreshMouse()
end
function OB.QueueMouse()
    if OB.mouseQueued then return end
    OB.mouseQueued = true
    C_Timer.After(0, OB.FlushMouse)
end

local events = CreateFrame("Frame")
-- the player's casts: sent (its global cooldown), done (the spell's own cooldown), cut short (the global cooldown given
-- back): each lets the next cooldown pass through at once
OB.CAST_EVENTS = { UNIT_SPELLCAST_SENT = true, UNIT_SPELLCAST_SUCCEEDED = true, UNIT_SPELLCAST_INTERRUPTED = true }
OB.FLYOUT_EVENTS = { ACTIONBAR_SLOT_CHANGED = true, UPDATE_BINDINGS = true, ACTIONBAR_PAGE_CHANGED = true,
    UPDATE_BONUS_ACTIONBAR = true, UPDATE_SHAPESHIFT_FORM = true, SPELLS_CHANGED = true }
events:SetScript("OnEvent", function(_, event, arg1)
    if event == "PLAYER_REGEN_ENABLED" then
        if OB.waitingToBuild then OB.waitingToBuild = nil OB.Build() end
        -- Only what waited for the fight's end: a layout (the whole swap again), else the paging, else which bars show.
        -- A shapeshift in a fight runs Blizzard's MultiActionBar_Update, and that alone ran the whole swap after
        -- every fight (~30 ms).
        if OB.pending then
            OB.pending, OB.visibilityPending = nil, nil
            OB.Activate()   -- (its first swap pages the bars itself, clearing pagingPending)
            if OB.pagingPending and OB.swapped then OB.ApplyPaging() end
        else
            if OB.pagingPending and OB.swapped then OB.ApplyPaging() end
            if OB.visibilityPending then OB.visibilityPending = nil OB.UpdateVisibilityAll() end
        end
        -- (the stance, pet and totem bars: only their own layout, not the whole swap)
        if OB.Small and OB.Small.AfterCombat then OB.Small.AfterCombat() end
        if OB.lockPending then OB.UpdateLock() end
        if OB.flyoutPending then OB.UpdateFlyoutKeys() end
        -- (a drop in a fight went unheard out here: the drag is whatever the cursor holds now; OB.SetDrag runs only
        -- on a change)
        if OB.mouseControl then OB.SetDrag(GetCursorInfo() ~= nil) end
        if OB.mousePending then OB.RefreshMouse() end
    elseif event == "ACTIONBAR_SHOWGRID" or event == "ACTIONBAR_HIDEGRID" then
        OB.SetDrag(event == "ACTIONBAR_SHOWGRID")
    elseif OB.FLYOUT_EVENTS[event] then
        if not OB.built then return end
        if event == "UPDATE_SHAPESHIFT_FORM" and ns.FormRepeat() then return end   -- (Shared.lua)
        if event == "UPDATE_BINDINGS" and ns.WandRebound and ns.WandRebound() then return end
        if event == "ACTIONBAR_SLOT_CHANGED" then
            if not OB.SlotKindChanged(arg1) then return end
            OB.QueueMouse()   -- (a slot filled or emptied: its mouse follows)
        end
        OB.QueueFlyoutKeys()
    elseif OB.CAST_EVENTS[event] then
        OB.castOpen = true   -- (the cooldown pass it brings goes at once: OB.WrapLibraryEvents)
        if OB.cooldownQueued and not OB.cdKicked then
            OB.cdKicked = true
            C_Timer.After(0, OB.KickCooldown)
        end
    elseif event == "CVAR_UPDATE" then
        if arg1 == "lockActionBars" then OB.UpdateLock() end
    elseif event == "ADDON_LOADED" then
        if arg1 == "GlowingBars" then OB.RegisterGlowingBars() end
        if arg1 == "ManaRise" and OB.built then OB.RegisterManaRise() end
        if arg1 == "SpellCoda" then OB.RegisterSpellCoda() end
        if arg1 == "Masque" then OB.RegisterMasque() end
    elseif event == "PLAYER_ENTERING_WORLD" or event == "NEUTRAL_FACTION_SELECT_RESULT" then
        if OB.built then OB.LayoutCaps() end
    end
end)

-- Blizzard's two event frames hand every action bar event to every button on their lists, shown or not: with ours
-- in use, ~100 parked buttons did all that work for nothing (in a fight, each cooldown event redrew every one).
-- The per-action frame keeps its list by button: the parked ones come off it (and stay off when a slot change adds
-- one back). The per-button frame's list is a plain array of Blizzard's own buttons, which we never edit (moving its
-- entries would taint the Blizzard buttons after them): its busy events go off instead. Kept: slot changes and the
-- loading screen (a parked button learns its key-press details from them) and key bindings (Clean Keybinds reads
-- the parked button's key text). Also kept: the cooldown and form events, which Blizzard's extra button and
-- vehicle bar ride. Taking them off and registering them again while those show does not work: an event registered
-- by addon code reaches every button on the list tainted, their updates store tainted values, and the vehicle bar's
-- next slot change is refused a protected call ("blocked action" on OverrideActionBarButton1). Nothing of
-- ours ever registers an event on this frame. A shaman keeps them all: the totem bar is Blizzard's, moved onto ours.
-- Decided at build, so for the session: turning our bars off asks for a reload already (OB.Wanted).
OB.TWIN_QUIET = { "PET_BAR_UPDATE", "UNIT_FLAGS", "UNIT_AURA", "PLAYER_MOUNT_DISPLAY_CHANGED" }
function OB.Parked(frame)
    local AB = ns.ActionBars
    return type(frame) == "table" and AB and AB.IsParkedTwin and AB.IsParkedTwin(frame) or false
end
function OB.QuietTwins()
    if OB.twinsQuiet then return end
    OB.twinsQuiet = true
    -- the parked ones known at once: the global cooldown hook and the per-button hooks leave them on one lookup
    for _, def in ipairs(OB.BARS) do
        for i = 1, 12 do
            local twin = BlizzardButton(def, i)
            if twin then OB.Parked(twin) end
        end
    end
    local actionFrame = _G.ActionBarActionEventsFrame
    if actionFrame and type(actionFrame.frames) == "table" and actionFrame.RegisterFrame then
        for frame in pairs(actionFrame.frames) do
            if OB.Parked(frame) then actionFrame.frames[frame] = nil end
        end
        hooksecurefunc(actionFrame, "RegisterFrame", function(self, frame)
            if OB.Parked(frame) then self.frames[frame] = nil end
        end)
    end
    local buttonFrame = _G.ActionBarButtonEventsFrame
    local class = UnitClass and select(2, UnitClass("player"))
    if not (buttonFrame and buttonFrame.UnregisterEvent) or class == "SHAMAN" then return end
    for _, event in ipairs(OB.TWIN_QUIET) do buttonFrame:UnregisterEvent(event) end
end

-- (Blizzard calls MultiActionBar_Update in bursts, ~60 times over a login: the bars are checked once, the next frame)
function OB.FlushVisibility()
    OB.visibilityQueued = nil
    if InCombatLockdown() then OB.visibilityPending = true else OB.UpdateVisibilityAll() end
end
function OB.QueueVisibility()
    if InCombatLockdown() then OB.visibilityPending = true return end
    if OB.visibilityQueued then return end
    OB.visibilityQueued = true
    C_Timer.After(0, OB.FlushVisibility)
end

function OB.Build()
    if OB.built or OB.tried then return OB.built end
    if not OB.Wanted() then OB.tried = true return false end
    if InCombatLockdown() then
        OB.waitingToBuild = true
        events:RegisterEvent("PLAYER_REGEN_ENABLED")
        return false
    end
    OB.tried = true
    OB.KeepRangeChecks(LAB)
    local off = OB.OffBars()
    for _, def in ipairs(OB.BARS) do
        local holder = MakeBar(def, not def.main and off[def.key] == true)
        holder:Hide()   -- (until a layout is known: Activate)
        holder.flareShown = false
        holder:HookScript("OnShow", OB.OnBarShow)
        holder:HookScript("OnHide", OB.OnBarHide)
    end
    -- (after the buttons: the library sets its event handler as its first button is made, so wrapping it before
    -- found nothing and the slot, cooldown and key text work below never ran)
    OB.WrapLibraryEvents(LAB)
    OB.ReadLoC()
    for _, c in ipairs(OB.CAPS) do MakeCap(c):Hide() end
    OB.built = true
    -- (Blizzard's copies are quieted at the swap, OB.Activate: until then they are the bars on screen)
    -- Proc Glow and the Cooldown Manager's keys find the bars' buttons by these names (Shared.lua): ours now
    for _, def in ipairs(OB.BARS) do
        ns.ACTION_BAR_PREFIXES[def.n] = "FlareUI_ActionBar" .. def.n .. "Button"
    end
    -- the button lists already made from Blizzard's (built after a fight, past ActionBars:Init) are made again
    if ns.ActionBars and ns.ActionBars.ForgetButtons then ns.ActionBars.ForgetButtons() end
    if ns.ProcGlow and ns.ProcGlow.Rescan then ns.ProcGlow.Rescan() end
    OB.HookPresses()
    OB.HookQuickKeybind()
    OB.HookButtonGlow()
    OB.HookIconIntro()
    OB.RegisterGlowingBars()
    OB.RegisterManaRise()
    OB.RegisterSpellCoda()
    OB.RegisterMasque()
    OB.AddEditMode()
    if OB.Small then OB.Small.Build() end
    if Settings and Settings.SetOnValueChangedCallback then
        pcall(Settings.SetOnValueChangedCallback, "lockActionBars", function() OB.UpdateLock() end)
    end
    for event in pairs(OB.FLYOUT_EVENTS) do events:RegisterEvent(event) end
    events:RegisterEvent("CVAR_UPDATE")
    events:RegisterEvent("ADDON_LOADED")
    for event in pairs(OB.CAST_EVENTS) do events:RegisterUnitEvent(event, "player") end
    events:RegisterEvent("ACTIONBAR_SHOWGRID")
    events:RegisterEvent("ACTIONBAR_HIDEGRID")
    OB.QueueFlyoutKeys()

    -- a bar switched on or off in the game's options (Action Bars), or a vehicle / override bar
    if _G.MultiActionBar_Update then
        hooksecurefunc("MultiActionBar_Update", OB.QueueVisibility)
    end
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("NEUTRAL_FACTION_SELECT_RESULT")

    -- LibActionButton's updates: FlareUI's own looks on top (ActionBars.lua)
    LAB.RegisterCallback(OB, "OnButtonUpdate", function(_, button)
        if not button.flareBar then return end
        local action = button._state_type == "action" and button._state_action or nil
        button.action = action
        button.flareLightTexture = nil   -- (drawn in full: the next light redraw draws again)
        OB.SyncSpellCoda(button)
        -- (no art here: painted once, OB.FixedArt)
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
