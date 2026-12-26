local _, ns = ...
local L = ns.L

--------------------------------------------------
-- FlareUI's own stance, pet, possess and totem bars, beside its bars 1-8 (ActionBarsOwn.lua).
-- Blizzard's buttons (StanceButton1-10, PetActionButton1-10, PossessButton1-2) move into FlareUI's frames:
-- Blizzard keeps updating them (its bars still get their events while parked),
-- their clicks and key bindings stay Blizzard's own (StanceBar:Select, PetActionBar:PetActionButtonDown), and
-- FlareUI's skins find them where they were (PetActionBar.actionButtons). Blizzard's bars are parked.
-- The frames take Edit Mode's snapping and pinning, Fading (Visibility.lua, OWN_KEYS) and Hide Bars.
-- Only out of combat: the buttons are protected.
--------------------------------------------------
local LEM = LibStub("FlareEditMode")
local OB = ns.OwnBars
if not OB then return end

local SB = {}
OB.Small = SB
SB.SIZE = 30         -- a small action button's side (SmallActionButtonTemplate)
SB.LEVEL = 180       -- over bars 1-8 (OB.BarLevel), as Blizzard's pet bar sits over its bars
SB.RANGE_TIME = 0.2  -- the pet bar's range check (PetActionBarMixin:OnUpdate, TOOLTIP_UPDATE_TIME)

-- small = true: OB.Defaults gives these their own defaults. hide: Visibility's Hide Bars switch. tick: the bar's
-- checkbox in Blizzard's Edit Mode window (Enum.EditModeAccountSetting)
SB.BARS = {
    { key = "stance", blizz = "StanceBar", tick = "ShowStanceBar", name = "FlareUI_StanceBar", buttons = 10, small = true,
      label = "HUD_EDIT_MODE_STANCE_BAR_LABEL", fallback = "Stance Bar", hide = "hideStanceBar",
      driver = "[petbattle][vehicleui][overridebar][possessbar] hide; show", y = 100 },
    { key = "pet", blizz = "PetActionBar", tick = "ShowPetActionBar", name = "FlareUI_PetBar", buttons = 10, small = true,
      label = "HUD_EDIT_MODE_PET_ACTION_BAR_LABEL", fallback = "Pet Bar", hide = "hidePetBar",
      driver = "[petbattle][vehicleui][overridebar] hide; [@pet,exists] show; hide", y = 140 },
    { key = "possess", blizz = "PossessActionBar", tick = "ShowPossessActionBar", name = "FlareUI_PossessBar", buttons = 2, small = true,
      label = "HUD_EDIT_MODE_POSSESS_ACTION_BAR_LABEL", fallback = "Possess Bar", hide = "hidePossessBar",
      driver = "[possessbar] show; hide", y = 180 },
    -- the shaman's totem bar: Blizzard's whole bar (summon, slots, the three pages, recall, the flyout) moves in as
    -- it is, laid out by Blizzard's own code, and turned by Orientation and Growth (SB.TurnTotems); its Scale is the
    -- profile's (ActionBars.lua TotemSizeSetting)
    { key = "totem", blizz = "MultiCastActionBarFrame", tick = "ShowTotemActionBar", name = "FlareUI_TotemBar", totem = true, small = true,
      label = "HUD_EDIT_MODE_TOTEM_ACTION_BAR_LABEL", fallback = "Totem Bar", hide = "hideTotemBar",
      driver = "[petbattle][vehicleui][overridebar] hide; show", y = 220 },
}
SB.TOTEM_W, SB.TOTEM_H = 230, 38   -- Blizzard's totem bar (MultiCastActionBarFrame.xml)
SB.TOTEM_EDGE, SB.TOTEM_GAP = 3, 8 -- its buttons' distance from the edge and from each other
SB.BY_KEY = {}
for _, def in ipairs(SB.BARS) do SB.BY_KEY[def.key] = def end

function SB.Label(def)
    local text = _G[def.label]
    return type(text) == "string" and text or L[def.fallback]
end

-- Blizzard's buttons of a bar (its own list, the same table FlareUI's skins read)
function SB.Buttons(def)
    if def.totem then return {} end
    local bar = _G[def.blizz]
    return bar and bar.actionButtons or {}
end

--------------------------------------------------
-- SETTINGS: per Edit Mode layout, in the same store as bars 1-8 (OB.Store)
--------------------------------------------------
function SB.Defaults()
    return { horizontal = true, rows = 1, size = 100, padding = 2 }
end

-- Blizzard's bar as the layout has it: copied once per layout (SB.Seed)
function SB.Read(def)
    local bar = _G[def.blizz]
    if not bar then return nil end
    local s = SB.Defaults()
    if bar.isHorizontal ~= nil then s.horizontal = bar.isHorizontal and true or false end
    if type(bar.numRows) == "number" then s.rows = bar.numRows end
    if type(bar.buttonPadding) == "number" then s.padding = math.max(OB.PAD_FLOOR, bar.buttonPadding) end
    local first = bar.actionButtons and bar.actionButtons[1]
    if first and first.container then s.size = math.floor(first.container:GetScale() * 100 + 0.5) end
    if not (bar.GetRect and bar.GetPoint) then return s end
    local ok, left, bottom, width, height = pcall(bar.GetRect, bar)
    if ok and type(left) == "number" and type(width) == "number" and width > 0 then
        local k = bar:GetEffectiveScale() / UIParent:GetEffectiveScale()
        local point = bar:GetPoint(1)
        if type(point) ~= "string" or point == "" then point = "CENTER" end
        s.point = point
        s.x, s.y = OB.PointOffset(point, left * k, bottom * k, width * k, height * k)
    end
    return s
end

function SB.Seed(layoutName)
    local store = OB.Store(layoutName)
    if not store then return end
    for _, def in ipairs(SB.BARS) do
        if store[def.key] == nil then   -- (read through: another layout of the profile counts, OB.Seed)
            local s = OB.NewSpot(def.key) or SB.Read(def)
            if s and s.point then store[def.key] = s end
        end
    end
end

function SB.Get(def, field, fallback)
    local value = OB.Settings(def)[field]
    if value == nil then return fallback end
    return value
end

function SB.Put(def, field, value)
    local store = OB.Store()
    if not store then return end
    local s = rawget(store, def.key)
    if type(s) ~= "table" then
        s = {}
        for k, v in pairs(OB.Settings(def)) do s[k] = v end
        store[def.key] = s
    end
    s[field] = value
end
function SB.Set(def, field, value)
    SB.Put(def, field, value)
    SB.Layout(def)
end

--------------------------------------------------
-- THE FRAMES
--------------------------------------------------
SB.holders = {}

function SB.Make(def)
    local holder = CreateFrame("Frame", def.name, UIParent)
    holder:SetFrameStrata("MEDIUM")
    holder:SetFrameLevel(SB.LEVEL)
    holder:SetSize(SB.SIZE, SB.SIZE)
    holder:SetPoint("BOTTOM", UIParent, "BOTTOM", 0, def.y)
    holder.def = def
    holder.editModeName = SB.Label(def)
    local grid = CreateFrame("Frame", nil, holder)
    grid:SetPoint("BOTTOMLEFT")
    grid:SetSize(1, 1)
    holder.grid = grid
    holder.slots = {}
    for i = 1, def.buttons or 0 do
        local slot = CreateFrame("Frame", nil, grid)
        slot:SetSize(SB.SIZE, SB.SIZE)
        holder.slots[i] = slot
        SB.MakePreview(grid, slot)
    end
    -- (Visibility.lua fades and takes the mouse by this list; the totem bar has none, as Blizzard's)
    if not def.totem then holder.actionButtons = SB.Buttons(def) end
    if def.key == "pet" then
        holder:SetScript("OnUpdate", SB.PetRange)
        holder:HookScript("OnShow", SB.PetRangeAgain)
        local bar = _G.PetActionBar
        if bar and bar.Update then hooksecurefunc(bar, "Update", SB.PetRangeAgain) end
    end
    holder:Hide()   -- (until a layout is known: OB.Activate)
    SB.holders[def.key] = holder
    OB.holders[def.key] = holder
    return holder
end

-- Edit Mode's preview of a slot: Blizzard shows no pet buttons without a pet, so the bar could
-- not be placed by its look. An empty button's slot and frame, Blizzard's art (the small button's, no bar art),
-- drawn on the grid: under the buttons, so a real one covers it.
SB.PREVIEW_FRAME = 35   -- the thick frame of a 30 px button (Blizzard's SmallActionButtonMixin:UpdateButtonArt)
function SB.MakePreview(grid, slot)
    local art = grid:CreateTexture(nil, "BACKGROUND")
    art:SetAtlas("ui-hud-actionbar-iconframe-slot")
    art:SetAllPoints(slot)
    local frame = grid:CreateTexture(nil, "BORDER")
    frame:SetAtlas("UI-HUD-ActionBar-IconFrame-AddRow")
    frame:SetSize(SB.PREVIEW_FRAME, SB.PREVIEW_FRAME)
    -- from the corner, as on a button: the art's shadow is on its right and bottom, so centred it sat off the slot
    frame:SetPoint("TOPLEFT", slot, "TOPLEFT")
    if ns.ActionBars and ns.ActionBars.TintArt then ns.ActionBars.TintArt(frame) end
    art:Hide()
    frame:Hide()
    slot.previewArt, slot.previewFrame = art, frame
end

-- the previews show in Edit Mode only, one per button the bar lays out, and only where Blizzard's button is hidden:
-- a shown one draws its own frame, a little off this one, and the two made a double border
function SB.UpdatePreview(def)
    local holder = SB.holders[def.key]
    if not (holder and holder.slots) then return end
    local count, buttons = SB.Count(def), SB.Buttons(def)
    for i, slot in ipairs(holder.slots) do
        local button = buttons[i]
        local show = OB.editing and i <= count and not (holder.took and button and button:IsShown()) or false
        if slot.previewArt then
            slot.previewArt:SetShown(show)
            slot.previewFrame:SetShown(show)
        end
    end
end

-- Blizzard's buttons into FlareUI's frame, each on its slot (Blizzard anchors them only once, at load:
-- ActionBarMixin:ActionBar_OnLoad). Its bar parked: its own updates go on, out of sight.
function SB.TakeButtons(def)
    local holder = SB.holders[def.key]
    local bar = _G[def.blizz]
    if not (holder and bar) or holder.took then return end
    holder.took = true
    if def.totem then return SB.TakeTotems(holder, bar) end
    -- parked first: the bar is protected through its buttons, and only a protected bar goes under the hidden
    -- parent (Core.lua SecureReHide). Without them it would be hidden by hand at each of Blizzard's shows, and
    -- the pet bar's OnHide cancels its icons' loading.
    ns.HideFrameSecurely(bar, true)
    for i, button in ipairs(SB.Buttons(def)) do
        local slot = holder.slots[i]
        if slot then
            button:SetParent(holder.grid)
            button:ClearAllPoints()
            button:SetPoint("CENTER", slot, "CENTER")
            -- (a pet summoned or gone with Edit Mode open)
            local function Again() if OB.editing then SB.UpdatePreview(def) end end
            button:HookScript("OnShow", Again)
            button:HookScript("OnHide", Again)
        end
    end
end

-- The totem bar's parts: Blizzard re-anchors them to their parent (MultiCastSummonSpellButton_Update), so they
-- follow FlareUI's frame; whatever pointed at Blizzard's bar points at it. Blizzard's bar goes under a hidden parent
-- of its own, still shown: its update runs only while shown (MultiCastActionBarFrame_Update). A bar FlareUI hid
-- before (Hide Bars, now the frame's driver) comes back first.
function SB.TakeTotems(holder, bar)
    if bar.FlareUI_Hidden then ns.HideFrameSecurely(bar, false) end
    if not SB.parking then
        SB.parking = CreateFrame("Frame", "FlareUI_TotemBarParked", UIParent)
        SB.parking:SetAllPoints(UIParent)
        SB.parking:Hide()
    end
    bar:SetParent(SB.parking)
    -- the parts' own frame: Blizzard anchors the first slot and the pages to their parent's corner, so moving this
    -- frame moves them, whatever Blizzard's code does later (SB.TurnTotems)
    local parts = CreateFrame("Frame", nil, holder.grid)
    parts:SetSize(SB.TOTEM_W, SB.TOTEM_H)
    parts:SetPoint("BOTTOMLEFT", holder.grid, "BOTTOMLEFT", 0, 0)
    holder.parts = parts
    for _, child in ipairs({ bar:GetChildren() }) do
        local points = {}
        for i = 1, child:GetNumPoints() do points[i] = { child:GetPoint(i) } end
        child:SetParent(parts)
        child:ClearAllPoints()
        for _, p in ipairs(points) do
            if p[2] == bar or p[2] == nil then p[2] = parts end
            child:SetPoint(p[1], p[2], p[3], p[4], p[5])
        end
    end
    -- Blizzard re-anchors some parts at each of its updates (a totem picked, a page changed)
    if _G.MultiCastActionBarFrame_Update then
        hooksecurefunc("MultiCastActionBarFrame_Update", function() SB.TurnTotems(holder) end)
    end
    if _G.MultiCastFlyoutFrameOpenButton_Show then
        hooksecurefunc("MultiCastFlyoutFrameOpenButton_Show", function(arrow, _, button) SB.PlaceTotemFlyout(holder, arrow, button) end)
    end
    if _G.MultiCastFlyoutFrame_ToggleFlyout then
        hooksecurefunc("MultiCastFlyoutFrame_ToggleFlyout", function(list, _, button)
            if list:IsShown() then SB.PlaceTotemFlyout(holder, list, button) end
        end)
    end
end

-- Orientation and Growth on the totem bar: summon, the totems and recall in a row or a column, from either end.
-- Blizzard's order is kept. Nothing is touched until one of them is changed. Blizzard anchors the first slot and the
-- pages BOTTOMLEFT to their parent and recall by its LEFT point: these keep those points, so an update in a fight
-- replaces them instead of adding a second one (recall then sits beside the last totem until the fight ends).
function SB.TurnTotems(holder)
    local s, parts = holder.layoutSettings, holder.parts
    if not (s and parts) then return end
    local vertical, back = s.horizontal == false, s.back and true or false
    if not (vertical or back or holder.turned) then return end
    local summon, slot1 = _G.MultiCastSummonSpellButton, _G.MultiCastSlotButton1
    if not (summon and slot1) then return end
    -- (Blizzard's totem update runs in fights: after it only the totem bar is turned again, not every bar laid out)
    if InCombatLockdown() then SB.totemPending = true return end
    SB.totemPending = nil
    holder.turned = true
    local edge, step = SB.TOTEM_EDGE, SB.SIZE + SB.TOTEM_GAP
    local w, h = SB.TotemBox(s)
    -- the bottom left corner of button k (0 the first)
    local function Corner(k)
        if vertical then return edge, back and edge + k * step or h - edge - SB.SIZE - k * step end
        return back and w - edge - SB.SIZE - k * step or edge + k * step, edge
    end
    local x, y = Corner(0)
    summon:ClearAllPoints()
    summon:SetPoint("BOTTOMLEFT", holder.grid, "BOTTOMLEFT", x, y)
    -- (the first totem takes summon's place while that spell isn't known)
    x, y = Corner(summon:IsShown() and 1 or 0)
    local _, _, _, inX, inY = slot1:GetPoint(1)
    parts:ClearAllPoints()
    parts:SetPoint("BOTTOMLEFT", holder.grid, "BOTTOMLEFT", x - (inX or 0), y - (inY or 0))
    local dx = vertical and 0 or (back and -step or step)
    local dy = vertical and (back and step or -step) or 0
    local function Chain(button, before)
        if not (button and before) then return end
        button:ClearAllPoints()
        button:SetPoint("LEFT", before, "LEFT", dx, dy)
    end
    for i = 2, 4 do Chain(_G["MultiCastSlotButton" .. i], _G["MultiCastSlotButton" .. (i - 1)]) end
    for i = 1, 12 do
        if (i - 1) % 4 ~= 0 then Chain(_G["MultiCastActionButton" .. i], _G["MultiCastActionButton" .. (i - 1)]) end
    end
    local bar = _G.MultiCastActionBarFrame
    local shown = bar and tonumber(bar.numActiveSlots) or 0
    Chain(_G.MultiCastRecallSpellButton, _G["MultiCastSlotButton" .. (shown > 0 and shown or 4)])
end

-- A totem's list opens above its button, with the arrow that opens it: on a column that is the next totem. There
-- both go beside the bar, on the side of the middle of the screen. Plain frames: fine in a fight.
function SB.PlaceTotemFlyout(holder, frame, button)
    local s = holder.layoutSettings
    if not (s and frame and button) then return end
    if s.horizontal ~= false then
        if not frame.FlareUI_Beside then return end
        frame.FlareUI_Beside = nil
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOM", button, "TOP", 0, 0)
        return
    end
    frame.FlareUI_Beside = true
    local x = holder:GetCenter()
    local onRight = type(x) == "number" and x > UIParent:GetWidth() / 2
    frame:ClearAllPoints()
    if onRight then
        frame:SetPoint("BOTTOMRIGHT", button, "BOTTOMLEFT", 0, 0)
    else
        frame:SetPoint("BOTTOMLEFT", button, "BOTTOMRIGHT", 0, 0)
    end
end

function SB.TotemBox(s)
    if s.horizontal == false then return SB.TOTEM_H, SB.TOTEM_W end
    return SB.TOTEM_W, SB.TOTEM_H
end

function SB.TotemScale()
    local db = ns.db and ns.db.profile and ns.db.profile.actionbars
    return math.max(0.5, math.min(2, (tonumber(db and db.totemScale) or 100) / 100))
end

-- how many buttons the bar lays out: the stance bar's forms (all ten in Edit Mode for a class without any), the others all
function SB.Count(def)
    if def.key ~= "stance" then return def.buttons end
    local n = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    if n == 0 and OB.editing then n = def.buttons end
    return math.max(1, math.min(def.buttons, n))
end

-- Blizzard's grid (ActionBarMixin:UpdateGridLayout), as bars 1-8 (OB.GridSize, OB.SlotOffset) at 30 px
function SB.GridSize(s, count)
    local rows = math.max(1, math.min(4, count, tonumber(s.rows) or 1))
    local stride = math.ceil(count / rows)
    local lines = math.ceil(count / stride)
    local pad = math.max(OB.PAD_FLOOR, tonumber(s.padding) or 2)
    local long = stride * SB.SIZE + (stride - 1) * pad
    local short = lines * SB.SIZE + (lines - 1) * pad
    if s.horizontal ~= false then return long, short, stride, pad end
    return short, long, stride, pad
end

function SB.SlotOffset(s, i, stride, pad)
    local along, across = (i - 1) % stride, math.floor((i - 1) / stride)
    local step = SB.SIZE + pad
    local corner = OB.FillCorner(s)
    local sx = corner:find("RIGHT") and -1 or 1
    local sy = corner:find("TOP") and -1 or 1
    if s.horizontal ~= false then return corner, along * step * sx, across * step * sy end
    return corner, across * step * sx, along * step * sy
end

-- Growth (the stance bar): which edge stays put as forms are learnt. nil: Centre, both ways
-- (Blizzard's). Right / Down keep the first edge, Left / Up the last
function SB.GrowthEdge(s)
    local growth = s.growth
    if growth ~= "FORWARD" and growth ~= "BACK" then return nil end
    if s.horizontal == false then return growth == "FORWARD" and "TOP" or "BOTTOM" end
    return growth == "FORWARD" and "LEFT" or "RIGHT"
end

-- With Growth, a bar's saved spot is its box's, the bar with every slot (SB.Layout), while Edit Mode reports where
-- the bar itself stands, forms and all. What to add to the bar's spot for the box's: both share the edge that stays
-- put and the middle of the other side
function SB.BoxShift(def, s)
    local edge = not def.totem and SB.GrowthEdge(s)
    if not edge then return 0, 0 end
    local scale = math.max(0.5, math.min(2, (tonumber(s.size) or 100) / 100))
    local w, h = SB.GridSize(s, SB.Count(def))
    local bw, bh = SB.GridSize(s, def.buttons)
    local dw, dh = (bw - w) * scale, (bh - h) * scale
    local point = s.point or "BOTTOM"
    -- how far each saved point is from the bar's middle, and each box's middle from the bar's
    local px = point:find("LEFT") and -1 or point:find("RIGHT") and 1 or 0
    local py = point:find("BOTTOM") and -1 or point:find("TOP") and 1 or 0
    local cx = edge == "LEFT" and 1 or edge == "RIGHT" and -1 or 0
    local cy = edge == "BOTTOM" and 1 or edge == "TOP" and -1 or 0
    return (px + cx) * dw / 2, (py + cy) * dh / 2
end
function SB.OnMoved(holder, layoutName, ...)
    OB.OnBarMoved(holder, layoutName, ...)
    local store = OB.Store(layoutName)
    local s = store and rawget(store, holder.def.key)
    if type(s) ~= "table" or not s.point then return end
    local dx, dy = SB.BoxShift(holder.def, s)
    s.x, s.y = s.x + dx, s.y + dy
end
-- Growth picked: the bar stays where it is, only what it does with the next form changes
function SB.SetGrowth(def, value)
    local old = OB.Settings(def)
    local dx, dy = SB.BoxShift(def, old)
    local x, y = (old.point and old.x or 0) - dx, (old.point and (old.y or 0) or def.y) - dy
    local growth = value ~= "CENTRE" and value or nil
    local s = {}
    for k, v in pairs(old) do s[k] = v end
    s.growth = growth
    dx, dy = SB.BoxShift(def, s)
    if old.point or dx ~= 0 or dy ~= 0 then
        SB.Put(def, "point", old.point or "BOTTOM")
        SB.Put(def, "x", x + dx)
        SB.Put(def, "y", y + dy)
    end
    SB.Set(def, "growth", growth)
end

function SB.FormCount()
    return GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
end

function SB.Layout(def, layoutName)
    local holder = SB.holders[def.key]
    if not holder then return end
    -- (after the fight only this bar again: SB.AfterCombat)
    if InCombatLockdown() then SB.layoutPending[def.key] = layoutName or true return end
    SB.layoutPending[def.key] = nil
    local s = OB.Settings(def, layoutName)
    local scale, w, h
    local grid = holder.grid
    if def.totem then
        scale, w, h = SB.TotemScale(), SB.TotemBox(s)
    else
        scale = math.max(0.5, math.min(2, (tonumber(s.size) or 100) / 100))
        local count = SB.Count(def)
        local stride, pad
        w, h, stride, pad = SB.GridSize(s, count)
        for i, slot in ipairs(holder.slots) do
            slot:ClearAllPoints()
            local point, x, y = SB.SlotOffset(s, math.min(i, count), stride, pad)
            slot:SetPoint(point, grid, point, x, y)
        end
    end
    grid:SetScale(scale)
    grid:SetSize(w, h)
    holder:SetSize(w * scale, h * scale)
    holder:ClearAllPoints()
    local point, x, y = s.point or "BOTTOM", s.point and (s.x or 0) or 0, s.point and (s.y or 0) or def.y
    local edge = not def.totem and SB.GrowthEdge(s)
    if OB.Pin(holder, s.pin) then
    elseif edge then
        -- Growth: the saved spot is the box's, the bar with every slot (SB.OnMoved); one edge of it stays put
        local box = holder.growBox or CreateFrame("Frame", nil, UIParent)
        holder.growBox = box
        local fw, fh = SB.GridSize(s, def.buttons)
        box:SetSize(fw * scale, fh * scale)
        box:ClearAllPoints()
        box:SetPoint(point, UIParent, point, x, y)
        holder:SetPoint(edge, box, edge)
    else
        holder:SetPoint(point, UIParent, point, x, y)
    end
    holder.layoutSettings = s
    if def.key == "stance" then SB.laidForms = SB.FormCount() end
    if def.totem then SB.TurnTotems(holder) end
    SB.UpdatePreview(def)
    SB.UpdateVisibility(def)
end

function SB.LayoutAll(layoutName)
    for _, def in ipairs(SB.BARS) do SB.Layout(def, layoutName) end
end

-- what waited for a fight's end (OB's PLAYER_REGEN_ENABLED): a bar's layout, or the totem bar's turn
SB.layoutPending = {}
function SB.AfterCombat()
    if InCombatLockdown() then return end
    for _, def in ipairs(SB.BARS) do
        local layoutName = SB.layoutPending[def.key]
        if layoutName then SB.Layout(def, layoutName ~= true and layoutName or nil) end
    end
    local totem = SB.totemPending and SB.holders.totem
    if totem then SB.TurnTotems(totem) end
    SB.totemPending = nil
end

--------------------------------------------------
-- SHOWN OR NOT: a state driver per bar, as Blizzard decides (the stance bar with forms and not while possessing,
-- the pet bar with a pet, the possess bar while possessing). Hide Bars hides it for good, even in Edit Mode
-- (Visibility.lua hands it here); otherwise Edit Mode shows it to be placed.
--------------------------------------------------
function SB.Hidden(def)
    local V = ns.Visibility
    return V and V.BarHidden and V.BarHidden(def.hide) or false
end

-- the bar's checkbox in Blizzard's Edit Mode window; unticked, the bar shows there only when it would in play, as
-- Blizzard's own does. Can't be told: ticked
function SB.Ticked(def)
    local manager, settings = _G.EditModeManagerFrame, Enum.EditModeAccountSetting
    local setting = settings and settings[def.tick]
    if not (setting and manager and manager.GetAccountSettingValueBool and manager.accountSettings) then return true end
    local ok, on = pcall(manager.GetAccountSettingValueBool, manager, setting)
    return not ok or on ~= false
end
-- a checkbox clicked: the bars follow at once
function SB.WatchTicks()
    local manager = _G.EditModeManagerFrame
    if SB.ticksWatched or not (manager and manager.OnAccountSettingChanged) then return end
    SB.ticksWatched = true
    hooksecurefunc(manager, "OnAccountSettingChanged", function()
        if OB.editing then SB.UpdateVisibilityAll() end
    end)
end

function SB.Driver(def)
    if SB.Hidden(def) or not SB.Shown(def) then return "hide" end
    if OB.editing and SB.Ticked(def) then return "show" end
    if def.key == "stance" and (not GetNumShapeshiftForms or GetNumShapeshiftForms() == 0) then return "hide" end
    return def.driver
end

-- (the totem bar: a shaman's only, in Edit Mode too; its parts hide themselves while no totem is known)
function SB.Shown(def)
    if not def.totem then return true end
    local _, class = UnitClass("player")
    return class == "SHAMAN"
end

function SB.UpdateVisibility(def)
    local holder = SB.holders[def.key]
    if not holder or not OB.swapped then return end
    if InCombatLockdown() then OB.visibilityPending = true return end   -- (after the fight: OB.UpdateVisibilityAll)
    local driver = SB.Driver(def)
    if holder.flareDriver == driver then return end
    holder.flareDriver = driver
    RegisterStateDriver(holder, "visibility", driver)
end

function SB.UpdateVisibilityAll()
    for _, def in ipairs(SB.BARS) do SB.UpdateVisibility(def) end
end

-- The pet bar's red key text out of range: Blizzard checks it in its bar's OnUpdate, which stops with the bar
-- parked. The same check here, on FlareUI's frame (it runs only while shown). Only the key text's colour changes.
-- A button is painted only when its answer or its key text changed (Blizzard's paints all ten each time, and
-- FlareUI's colour hook then repaints each); with no target nothing is in or out of range, so after one pass the
-- check rests until there is one.
function SB.PetRange(holder, elapsed)
    holder.rangeTimer = (holder.rangeTimer or 0) - elapsed
    if holder.rangeTimer > 0 then return end
    holder.rangeTimer = SB.RANGE_TIME
    local update = _G.ActionButton_UpdateRangeIndicator
    if not (update and GetPetActionInfo) then return end
    local target = UnitExists("target") and true or false
    if not target and holder.flareNoTarget then return end
    holder.flareNoTarget = not target
    for i, button in ipairs(holder.actionButtons) do
        local hotkey = button.HotKey
        if hotkey then
            local _, _, _, _, _, _, _, checksRange, inRange = GetPetActionInfo(i)
            local text, shown = hotkey:GetText(), hotkey:IsShown()
            local known = canaccessvalue(checksRange) and canaccessvalue(inRange) and canaccessvalue(text)
            if not (known and button.flareRangeChecks == checksRange and button.flareRangeIn == inRange
                and button.flareRangeText == text and button.flareRangeShown == shown) then
                pcall(update, button, checksRange, inRange)
                if known then
                    button.flareRangeChecks, button.flareRangeIn = checksRange, inRange
                    button.flareRangeText, button.flareRangeShown = text, hotkey:IsShown()
                else
                    button.flareRangeChecks, button.flareRangeIn, button.flareRangeText = nil, nil, nil
                end
            end
        end
    end
end
-- Blizzard's pet bar redrew its buttons (a pet summoned, its spells changed): every key text checked again
function SB.PetRangeAgain()
    local holder = SB.holders.pet
    if not holder then return end
    holder.flareNoTarget, holder.rangeTimer = nil, 0
    for _, button in ipairs(holder.actionButtons or {}) do button.flareRangeChecks = nil end
end

--------------------------------------------------
-- EDIT MODE: Blizzard's rows for these bars (Orientation, # of Rows, Icon Size, Icon Padding) and Fill Direction,
-- in Size; Fading after (Visibility.lua)
--------------------------------------------------
function SB.Settings(def)
    local T = LEM.SettingType
    local function G(name, fallback) return _G[name] or fallback end
    local orientation = { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION", L["Orientation"]), kind = T.Dropdown, default = "h",
        values = {
            { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_HORIZONTAL", L["Horizontal"]), value = "h", isRadio = true },
            { text = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ORIENTATION_VERTICAL", L["Vertical"]), value = "v", isRadio = true },
        },
        get = function() return SB.Get(def, "horizontal", true) == false and "v" or "h" end,
        set = function(_, value)
            SB.Set(def, "horizontal", value ~= "v")
            if def.totem and LEM.RefreshFrameSettings then LEM:RefreshFrameSettings(SB.holders[def.key]) end
        end }
    if def.totem then
        -- Blizzard's bar is one row of six: which way it runs, as Buff Reminders' Orientation and Growth
        local own = { orientation,
            { name = L["Growth"], kind = T.Dropdown, default = "FORWARD",
              values = function()
                  local vertical = SB.Get(def, "horizontal", true) == false
                  return { { text = vertical and L["Down"] or L["Right"], value = "FORWARD", isRadio = true },
                           { text = vertical and L["Up"] or L["Left"], value = "BACK", isRadio = true } }
              end,
              desc = L["Which way the icons go from the first one."],
              get = function() return SB.Get(def, "back", false) and "BACK" or "FORWARD" end,
              set = function(_, value) SB.Set(def, "back", value == "BACK" or nil) end } }
        if not ns.EditSections then return own end
        local Section, settings = ns.EditSections()
        Section("Size", own)
        return settings
    end
    local rows = {
        orientation,
        { name = L["Fill Direction"], kind = T.Dropdown, default = "default",
          values = {
              { text = L["Default"], value = "default", isRadio = true },
              { text = L["Bottom Left"], value = "BOTTOMLEFT", isRadio = true },
              { text = L["Bottom Right"], value = "BOTTOMRIGHT", isRadio = true },
              { text = L["Top Left"], value = "TOPLEFT", isRadio = true },
              { text = L["Top Right"], value = "TOPRIGHT", isRadio = true },
          },
          get = function() return SB.Get(def, "fill", "default") end,
          set = function(_, value) SB.Set(def, "fill", OB.FILL_CORNERS[value] and value or nil) end,
          desc = OB.Desc and OB.Desc("ab.bar.fill") or nil },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_NUM_ROWS", L["# of Rows"]), kind = T.Slider, default = 1,
          minValue = 1, maxValue = math.min(4, def.buttons), valueStep = 1,
          get = function() return SB.Get(def, "rows", 1) end,
          set = function(_, value) SB.Set(def, "rows", value) end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_SIZE", L["Icon Size"]), kind = T.Slider, default = 100,
          minValue = 50, maxValue = 200, valueStep = 10,
          formatter = function(value) return value end,
          get = function() return SB.Get(def, "size", 100) end,
          set = function(_, value) SB.Set(def, "size", value) end },
        { name = G("HUD_EDIT_MODE_SETTING_ACTION_BAR_ICON_PADDING", L["Icon Padding"]), kind = T.Slider, default = 2,
          minValue = OB.PAD_FLOOR, maxValue = 10, valueStep = 1,
          get = function() return SB.Get(def, "padding", 2) end,
          set = function(_, value) SB.Set(def, "padding", value) end },
    }
    -- Growth (the stance bar only): which edge stays as forms are learnt (SB.GrowthEdge)
    if def.key == "stance" then
        table.insert(rows, 2, { name = L["Growth"], kind = T.Dropdown, default = "CENTRE",
          values = function()
              local vertical = SB.Get(def, "horizontal", true) == false
              return { { text = L["Centre"], value = "CENTRE", isRadio = true },
                       { text = vertical and L["Down"] or L["Right"], value = "FORWARD", isRadio = true },
                       { text = vertical and L["Up"] or L["Left"], value = "BACK", isRadio = true } }
          end,
          desc = L["Which way the bar grows as you learn more forms. Centre grows both ways."],
          get = function() return SB.Get(def, "growth", "CENTRE") end,
          set = function(_, value) SB.SetGrowth(def, value) end })
    end
    if not ns.EditSections then return rows end
    local Section, settings = ns.EditSections()
    Section("Size", rows)
    return settings
end

function SB.AddEditMode()
    for _, def in ipairs(SB.BARS) do
        local holder = SB.holders[def.key]   -- (none where the game has no such bar)
        if holder then
            LEM:AddFrame(holder, SB.OnMoved, { point = "BOTTOM", x = 0, y = def.y }, holder.editModeName)
            if LEM.SetFramePinnable then LEM:SetFramePinnable(holder, true) end
            -- (Visibility.lua adds the totem bar's Scale, and Fading on every bar)
            LEM:AddFrameSettings(holder, function() return SB.Settings(def) end)
        end
    end
end

--------------------------------------------------
-- BUILD (from OB.Build) AND THE SWAP (OB.Activate, once)
--------------------------------------------------
function SB.Build()
    for _, def in ipairs(SB.BARS) do
        if _G[def.blizz] then SB.Make(def) end
    end
    SB.AddEditMode()
    local events = CreateFrame("Frame")
    SB.events = events
    -- the stance bar's forms come and go (a new form learnt, a talent): its size and whether it shows
    -- (the event also comes on every stance or form switch: only a changed form count lays the bar out
    -- again, and in a fight only the stance bar waits for the fight's end, not a rebuild of every bar)
    events:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
    events:SetScript("OnEvent", function(self, event)
        local def = SB.BY_KEY.stance
        if not (def and SB.holders.stance) then return end
        if event == "PLAYER_REGEN_ENABLED" then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        elseif SB.FormCount() == SB.laidForms then
            return
        end
        if InCombatLockdown() then self:RegisterEvent("PLAYER_REGEN_ENABLED") return end
        SB.Layout(def)
    end)
end

function SB.Swap()
    for _, def in ipairs(SB.BARS) do SB.TakeButtons(def) end
end
