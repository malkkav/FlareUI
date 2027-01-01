local _, ns = ...
local L = ns.L

--------------------------------------------------
-- ACTION BARS
-- Styles Blizzard's action bars (slot art, scale, hotkey/count text, range and mana colouring) and
-- runs the Fake Cooldown Manager (click-through bars), spell rank updates and Auto-Paging.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.ActionBars = ns.ActionBars or {}
local ActionBars = ns.ActionBars
ns.modules["ActionBars"] = ActionBars

LibStub("AceEvent-3.0"):Embed(ActionBars)
LibStub("AceTimer-3.0"):Embed(ActionBars)
LibStub("AceHook-3.0"):Embed(ActionBars)

--------------------------------------------------
-- 2. UPVALUES
--------------------------------------------------
local _G = _G
local ipairs = ipairs
local table_insert = table.insert
local InCombatLockdown = InCombatLockdown
local GetActionInfo = GetActionInfo
local GetPetActionInfo = GetPetActionInfo
local GetPetActionSlotUsable = GetPetActionSlotUsable
local C_Spell = C_Spell
local C_Timer = C_Timer
local canaccessvalue = canaccessvalue

--------------------------------------------------
-- 3. CONSTANTS & DATA
--------------------------------------------------
local RANGE_INDICATOR = _G.RANGE_INDICATOR
local BUTTON_SCALE = 1.11   -- Button Scale's default (actionbars.buttonScale)

-- text offsets from the button's corner: hotkey top right, count bottom right, macro name bottom
local HOTKEY_X, HOTKEY_Y = -4, -4
local COUNT_X, COUNT_Y = -4, 4
local MACRO_X, MACRO_Y = 0, 4   -- centred under the icon, as Blizzard's

-- bars 1-8 from Shared.lua's ns.ACTION_BAR_PREFIXES (shared with Proc Glow and the Cooldown Manager), then the rest
local BAR_DATA = {
    { key = "pet",     prefix = "PetActionButton",           count = 10 },
    { key = "stance",  prefix = "StanceButton",              count = 10 },
    { key = "possess", prefix = "PossessButton",             count = 2 },
}
for i = #ns.ACTION_BAR_PREFIXES, 1, -1 do
    table.insert(BAR_DATA, 1, { key = "bar" .. i, prefix = ns.ACTION_BAR_PREFIXES[i], count = 12 })
end

--------------------------------------------------
-- 4. FAKE COOLDOWN MANAGER (FCM) STATE
--------------------------------------------------
ActionBars.fcm = {
    unlockMode = false,
    wasDragging = false,
    dragWatching = nil,
}

--------------------------------------------------
-- 5. HELPERS
--------------------------------------------------
local function GetBarConfig()
    if not ns.db or not ns.db.profile or not ns.db.profile.actionbars then
        return nil
    end
    return ns.db.profile.actionbars
end

-- Blizzard creates the buttons before any addon loads, so each list is built once
local buttonsByKey = {}
local function GetButtonsForBarKey(key)
    local buttons = buttonsByKey[key]
    if buttons then return buttons end
    -- bars 1-8: FlareUI's own buttons while they're in use (ActionBarsOwn.lua)
    local own = ns.OwnBars and ns.OwnBars.Buttons and ns.OwnBars.Buttons(key)
    if own then
        buttonsByKey[key] = own
        return own
    end
    for _, data in ipairs(BAR_DATA) do
        if data.key == key then
            buttons = {}
            for i = 1, data.count do
                local btn = _G[data.prefix .. i]
                if btn then table_insert(buttons, btn) end
            end
            if #buttons > 0 then buttonsByKey[key] = buttons end
            return buttons
        end
    end
    return {}
end

local allButtons
-- the lists are built again (FlareUI's own bars were made after a list was first asked for)
function ActionBars.ForgetButtons()
    wipe(buttonsByKey)
    allButtons, ActionBars.ourButtons = nil, nil
    if ActionBars.ForgetArtButtons then ActionBars.ForgetArtButtons() end
end
local function GetAllActionButtons()
    if allButtons then return allButtons end
    local all = {}
    for _, data in ipairs(BAR_DATA) do
        for _, b in ipairs(GetButtonsForBarKey(data.key)) do table_insert(all, b) end
    end
    if #all > 0 then allButtons = all end
    return all
end

--------------------------------------------------
-- 6. BUTTON ART
--------------------------------------------------
-- Button Backdrop Art (actionbars.buttonArt, on): the brown slot backdrop with the small wings
-- (SlotArt) behind every button of every bar: bars 1-8, pet, stance, possess and the totem bar. Off: Blizzard's plain
-- dark slot (SlotBackground). Only the backdrop: the button's frame follows the bar's own Bar Frame Art (Blizzard's
-- UpdateButtonArt picks both from the bar's hideBarArt; a post-hook per button sets the backdrop again after it).
local ART_BAR_KEYS = { bar1 = true, bar2 = true, bar3 = true, bar4 = true, bar5 = true, bar6 = true, bar7 = true, bar8 = true,
                       pet = true, stance = true, possess = true }

local artButtons
function ActionBars.ForgetArtButtons() artButtons = nil end
local function GetAllArtButtons()
    if artButtons then return artButtons end
    local all = {}
    for _, data in ipairs(BAR_DATA) do
        if ART_BAR_KEYS[data.key] then
            for _, b in ipairs(GetButtonsForBarKey(data.key)) do table_insert(all, b) end
        end
    end
    -- the totem bar's buttons, its summon and recall too
    for i = 1, 12 do all[#all + 1] = _G["MultiCastActionButton" .. i] end
    all[#all + 1] = _G.MultiCastSummonSpellButton
    all[#all + 1] = _G.MultiCastRecallSpellButton
    if #all > 0 then artButtons = all end
    return all
end

-- Blizzard's bar frame, its dividers and the buttons' frames, greyed and tinted FlareUI's bronze.
-- Only the gold action bar art: the totem bar's coloured slots and the yellow highlights keep their colours.
ActionBars.ART_TINT = ns.PALETTE.bronze4
function ActionBars.TintArt(tex)
    if not (tex and tex.SetVertexColor and tex.SetDesaturated) then return end
    tex:SetDesaturated(true)
    local c = ActionBars.ART_TINT
    tex:SetVertexColor(c[1], c[2], c[3])
end
-- every texture of a frame (a divider's three pieces)
function ActionBars.TintRegions(frame)
    if not (frame and frame.GetRegions) then return end
    for _, region in ipairs({ frame:GetRegions() }) do
        if region.IsObjectType and region:IsObjectType("Texture") then ActionBars.TintArt(region) end
    end
end
local function IsBarAtlas(tex)
    local atlas = tex and tex.GetAtlas and tex:GetAtlas()
    return type(atlas) == "string" and atlas:find("^UI%-HUD%-ActionBar%-IconFrame") ~= nil
end
-- a button's frame and its pressed frame (hidden under FlareUI's border when that is on)
function ActionBars.TintButtonFrame(button)
    if IsBarAtlas(button.NormalTexture) then ActionBars.TintArt(button.NormalTexture) end
    if IsBarAtlas(button.PushedTexture) then ActionBars.TintArt(button.PushedTexture) end
end
-- Blizzard's own bar 1 (FlareUI's bars off): its frame and the dividers it draws again on each change.
-- With FlareUI's bars on it is parked out of sight, yet still draws its dividers on every slot change
-- (each [@mouseover] macro redraw): no tint for a bar nobody sees.
-- (once built, our bars stay for the session: a reload switches. Asked thousands of times a fight, so kept)
function ActionBars.OwnBarsOn()
    if ActionBars.ownBarsOn then return true end
    local on = ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() or false
    if on then ActionBars.ownBarsOn = true end
    return on
end
function ActionBars.TintMainBar()
    local bar = _G.MainActionBar
    if not bar then return end
    if bar.UpdateDividers and not bar.FlareUI_TintHooked then
        bar.FlareUI_TintHooked = true
        hooksecurefunc(bar, "UpdateDividers", function()
            if ActionBars.OwnBarsOn() then return end
            local db = GetBarConfig()
            if db and db.enabled then ActionBars.TintMainBar() end
        end)
    end
    if ActionBars.OwnBarsOn() then return end
    ActionBars.TintArt(bar.BorderArt)
    for _, pool in ipairs({ bar.HorizontalDividersPool or false, bar.VerticalDividersPool or false }) do
        if pool and pool.EnumerateActive then
            for divider in pool:EnumerateActive() do ActionBars.TintRegions(divider) end
        end
    end
end

-- fromHook: run after a button's UpdateButtonArt; FlareUI's own buttons' (OB.UpdateButtonArt) has just tinted
-- the frame itself
local function ApplyButtonArt(button, fromHook)
    local db = GetBarConfig()
    if not (db and db.enabled) then return end
    if not button then return end
    if not (fromHook == true and button.flareBar) then ActionBars.TintButtonFrame(button) end
    if not (button.SlotArt and button.SlotBackground) then return end
    local on = db.buttonArt and true or false
    button.SlotArt:SetShown(on)
    button.SlotBackground:SetShown(not on)
end

--------------------------------------------------
-- 6b. FLAREUI BORDERS (Bar Appearance, actionbars.flareBorders, off)
-- Only the frame changes: Blizzard's bronze frame goes invisible and FlareUI Frames, the chat and
-- meter windows' border, goes where it was. The icon, its rounded corners, the slot art and every
-- other part of the button stay Blizzard's. Off shows Blizzard's frame again.
--------------------------------------------------
-- the border's fit, tuned by eye: how far it reaches past the button's edge (negative: in), and its
-- thickness. Neighbouring buttons' borders meet in the gap between them at 3 px out.
local FLARE_BORDER_OUT, FLARE_BORDER_EDGE = 0, 16

-- The cooldown numbers are drawn by the cooldown frame, which sits under the border, so the border
-- would hide part of them and long ones ("20 min") would slide under the next button's border.
-- The numbers move to a frame of ours made on the cooldown frame (shown and hidden with it), above every
-- button's border and just under the hotkey and count texts; the swipe stays under the border.
function ActionBars.LiftCountdown(button, on)
    local cd = button.cooldown
    local fs = cd and cd.GetCountdownFontString and cd:GetCountdownFontString()
    if not fs then return end
    if on then
        local lift = button.FlareUI_CountdownLift
        if not lift then
            lift = CreateFrame("Frame", nil, cd)
            lift:SetAllPoints(cd)
            button.FlareUI_CountdownLift = lift
        end
        local level = button:GetFrameLevel() + 3
        local texts = button.TextOverlayContainer
        if texts and texts:GetFrameLevel() - 1 > level then level = texts:GetFrameLevel() - 1 end
        lift:SetFrameLevel(level)
        if fs:GetParent() ~= lift then fs:SetParent(lift) end
    elseif button.FlareUI_CountdownLift and fs:GetParent() ~= cd then
        fs:SetParent(cd)
    end
end

function ActionBars.UpdatePetChecked(button)
    local checked, light = button.FlareUI_PetChecked, button.FlareUI_PetLight
    local native = button:GetCheckedTexture()
    if native then
        local alpha = native:GetAlpha()
        checked:SetAlpha(alpha)
        light:SetAlpha(alpha)
    end
    local on = button:GetChecked()
    checked:SetShown(on)
    light:SetShown(on)
end

-- The checked art (the active stance, a pet's mode) and the hover art are Blizzard's frame atlases,
-- anchored TOPLEFT and sized past the button's right and bottom edges: 31.6 x 30.9 on the 30 px
-- buttons, 46 x 45 on every other one. With Blizzard's frame hidden, the part past the edge showed as
-- a gold sliver beside FlareUI's border, so while the border is on they cover the border's box.
function ActionBars.FitStateArt(button, on)
    local b = button.FlareUI_Border
    for i = 1, 2 do
        local tex = i == 1 and button.CheckedTexture or button.HighlightTexture
        if tex and tex.ClearAllPoints then
            tex:ClearAllPoints()
            if on and b then
                tex:SetPoint("TOPLEFT", b, "TOPLEFT")
                tex:SetPoint("BOTTOMRIGHT", b, "BOTTOMRIGHT")
            else
                tex:SetPoint("TOPLEFT", button, "TOPLEFT")
            end
        end
    end
end

-- Bar 1 with its bar art (Bar Frame Art on), Blizzard's or FlareUI's own: the bar's frame and dividers are
-- drawn round the bronze button frames, and FlareUI's border doesn't fit them. Those buttons keep
-- the bronze frame; Bar Frame Art off, they take the border again (the art update re-runs SkinBorder).
function ActionBars.KeepsBronze(button)
    local bar = button.bar
    if not bar or bar.hideBarArt ~= false then return false end
    return bar == _G.MainActionBar or bar.def ~= nil   -- (FlareUI's own bars: any of them)
end

-- Button Scale, except on those bar 1 buttons: at 100% they sit in the bar's frame as Blizzard draws it
function ActionBars.FitButtonScale(button)
    local db = GetBarConfig()
    if not db or not db.enabled or not button.SetScale then return end
    local scale = tonumber(db.buttonScale) or BUTTON_SCALE
    -- FlareUI's own bars: each bar's own (its Edit Mode dialog)
    local own = button.bar and button.bar.def and ns.OwnBars and ns.OwnBars.ButtonScale
    if own then scale = own(button.bar.def) / 100 end
    scale = math.max(0.5, math.min(2, scale))
    if ActionBars.KeepsBronze(button) then scale = 1 end
    if math.abs((button:GetScale() or 1) - scale) < 0.0001 then return end
    if InCombatLockdown() and button.IsProtected and button:IsProtected() then
        ActionBars._pendingRefresh = true
        return
    end
    button:SetScale(scale)
end

-- One backdrop table per border file and size. Blizzard's SetBackdrop skips its work only for the table it already
-- holds (Backdrop.lua HasBackdropInfo), so a new table each time rebuilt all nine pieces of the border.
ActionBars.backdrops = {}
function ActionBars.BorderBackdrop(file, edge)
    local size = ns.BorderEdgeSize(file, edge)
    local byFile = ActionBars.backdrops[file]
    if not byFile then byFile = {} ActionBars.backdrops[file] = byFile end
    local info = byFile[size]
    if not info then info = { edgeFile = file, edgeSize = size } byFile[size] = info end
    return info
end

local function SkinBorder(button, on)
    if on and ActionBars.KeepsBronze(button) then on = false end
    local icon = button.icon or button.Icon
    if not (icon and button.NormalTexture) then return end
    local petBar = _G.PetActionBar
    local id = button.GetID and button:GetID()
    local isPet = petBar and petBar.actionButtons and id and petBar.actionButtons[id] == button
    -- Already bordered, at the same icon size and level: the art update that called this (each redraw of an own bar's
    -- button, many a second while mouseover macros sit on the bars) only reset Blizzard's frame and the hover and
    -- checked art. Those go back; the border, its anchors and levels stay as they are.
    local b = button.FlareUI_Border
    if on and not isPet and button.FlareUI_Bordered and b and b.fuiIconW then
        local iw, ih
        if icon.GetSize then iw, ih = icon:GetSize() end
        if iw == b.fuiIconW and ih == b.fuiIconH and button:GetFrameLevel() == b.fuiLevel then
            button.NormalTexture:SetAlpha(0)
            ActionBars.FitStateArt(button, true)
            return
        end
    end
    -- A pet's checked indicator is created outside combat, then follows Blizzard's SetChecked.
    if on and isPet and not button.FlareUI_PetChecked and InCombatLockdown() then
        ActionBars._pendingRefresh = true
        return
    end
    if on then
        if not button.FlareUI_Border then
            button.FlareUI_Border = CreateFrame("Frame", nil, button, "BackdropTemplate")
        end
        b = button.FlareUI_Border
        b:ClearAllPoints()
        local iw, ih
        if icon.GetSize then iw, ih = icon:GetSize() end
        if not (iw and iw > 0) and button.GetSize then iw, ih = button:GetSize() end
        -- The border's band reaches about 5.5 px into the icon, the same on every size: on the 30 px
        -- icons (stance, pet, possess, totem) it hid a third more of the picture than on the 45 px
        -- main bars. A smaller icon's border is thinner in proportion, so the same share of the icon
        -- shows and the border stays on the icon's edge (further out, neighbours' borders overlapped).
        local out, edge = FLARE_BORDER_OUT, FLARE_BORDER_EDGE
        if iw and iw > 0 and iw < 44 then edge = edge * iw / 45 end
        b.fuiEdge = edge
        -- round the icon, not the button: the pet bar's icon is larger than its 30 px button and would
        -- show past a border fitted to the button
        b:SetPoint("TOPLEFT", icon, "TOPLEFT", -out, out)
        b:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", out, -out)
        local LSM = LibStub("LibSharedMedia-3.0")
        -- FlareUI Frames, the chat and meter windows' border (FlareUI Thin is too faint here)
        local file = LSM:Fetch("border", "FlareUI Frames")
        b:SetBackdrop(ActionBars.BorderBackdrop(file, edge))
        local c = ns.BORDER_COLOR
        b:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
        -- over the cooldown swipe, under the texts' frame
        b:SetFrameLevel(button:GetFrameLevel() + 2)
        -- (what the quick path above compares; the icon's size as read here, before any fallback)
        if icon.GetSize then b.fuiIconW, b.fuiIconH = icon:GetSize() end
        b.fuiLevel = button:GetFrameLevel()
        b:Show()
        if isPet then
            -- Keep the native checked texture on its button: Blizzard needs GetCheckedTexture().
            -- Draw the pet state above both the border and the optional Active Highlight overlay.
            local checked = button.FlareUI_PetChecked
            if not checked then
                local state = CreateFrame("Frame", nil, b)
                state:SetAllPoints(b)
                button.FlareUI_PetState = state
                checked = state:CreateTexture(nil, "OVERLAY", nil, 7)
                checked:SetAtlas("UI-HUD-ActionBar-IconFrame-Mouseover")
                checked:SetBlendMode("ADD")
                checked:SetAllPoints(state)
                button.FlareUI_PetChecked = checked
                -- The native edge alone is easy to miss on the darker FlareUI border.
                local light = state:CreateTexture(nil, "OVERLAY", nil, 6)
                light:SetTexture("Interface\\Buttons\\CheckButtonHilight")
                light:SetBlendMode("ADD")
                light:SetVertexColor(1, 1, 1, 0.65)
                light:SetAllPoints(state)
                if button.IconMask then pcall(light.AddMaskTexture, light, button.IconMask) end
                button.FlareUI_PetLight = light
                hooksecurefunc(button, "SetChecked", ActionBars.UpdatePetChecked)
            end
            if not InCombatLockdown() then
                button.FlareUI_PetState:SetFrameLevel(button:GetFrameLevel() + 4)
            end
            ActionBars.UpdatePetChecked(button)
        end
        ActionBars.LiftCountdown(button, true)
        button.NormalTexture:SetAlpha(0)
        -- the 30 px buttons (stance, pet, possess) keep Blizzard's 45 px icon mask
        -- (SmallActionButtonMixin_OnLoad), so the icon's own edge would show as a second, inner border
        -- once Blizzard's frame is hidden: the mask takes the main bars' share of the border's box
        -- (a 64 px mask on a 45 px icon), so its rounded corners follow the border's as they do there
        local mask = button.IconMask
        if mask and iw and iw > 0 and iw < 44 then
            if not button.FlareUI_MaskW then button.FlareUI_MaskW, button.FlareUI_MaskH = mask:GetSize() end
            mask:SetSize((iw + 2 * out) * 64 / 45, (ih + 2 * out) * 64 / 45)
        end
        ActionBars.FitStateArt(button, true)
        button.FlareUI_Bordered = true
    elseif button.FlareUI_Bordered then
        if button.FlareUI_MaskW and button.IconMask then
            button.IconMask:SetSize(button.FlareUI_MaskW, button.FlareUI_MaskH)
            button.FlareUI_MaskW, button.FlareUI_MaskH = nil, nil
        end
        if button.FlareUI_Border then button.FlareUI_Border:Hide() end
        ActionBars.FitStateArt(button, false)
        ActionBars.LiftCountdown(button, false)
        button.NormalTexture:SetAlpha(1)
        button.FlareUI_Bordered = nil
    end
end

-- every bar's buttons: the bars above, the totem bar (its action buttons and its summon / recall),
-- and the vehicle and override bar (an addon of its own, loaded on demand). The Extra Action and
-- zone ability buttons keep their own decorated art.
local function SkinnedButtons()
    local list = {}
    for _, b in ipairs(GetAllActionButtons()) do list[#list + 1] = b end
    for i = 1, 12 do list[#list + 1] = _G["MultiCastActionButton" .. i] end
    list[#list + 1] = _G.MultiCastSummonSpellButton
    list[#list + 1] = _G.MultiCastRecallSpellButton
    local override = _G.OverrideActionBar
    for i = 1, 6 do list[#list + 1] = override and override["SpellButton" .. i] end
    return list
end

local function UpdateBordersAll()
    local db = GetBarConfig()
    local on = db and db.enabled and db.flareBorders or false
    if on and not ActionBars.overrideWatched and EventUtil and EventUtil.ContinueOnAddOnLoaded then
        ActionBars.overrideWatched = true
        EventUtil.ContinueOnAddOnLoaded("Blizzard_OverrideActionBar", function()
            if not InCombatLockdown() then UpdateBordersAll() end
        end)
    end
    for _, button in pairs(SkinnedButtons()) do
        -- Blizzard's art update sets the frame again: hidden again after it
        if on and not button.FlareUI_BorderHooked and button.UpdateButtonArt then
            button.FlareUI_BorderHooked = true
            hooksecurefunc(button, "UpdateButtonArt", function(self)
                local now = GetBarConfig()
                if now and now.enabled and now.flareBorders then SkinBorder(self, true) end
            end)
        end
        SkinBorder(button, on)
    end
end

local function UpdateButtonArtAll()
    for _, button in ipairs(GetAllArtButtons()) do
        if not button.FlareUI_ArtHooked and button.UpdateButtonArt then
            button.FlareUI_ArtHooked = true
            hooksecurefunc(button, "UpdateButtonArt", function(b) ApplyButtonArt(b, true) end)
            -- (the totem bar keeps its own Size: no Button Scale on it)
            local name = button.GetName and button:GetName() or ""
            if not name:find("^MultiCast") then hooksecurefunc(button, "UpdateButtonArt", ActionBars.FitButtonScale) end
        end
        ApplyButtonArt(button)
    end
    ActionBars.TintMainBar()
end

--------------------------------------------------
-- 6c. ACTIVE HIGHLIGHT (Button Appearance, off)
-- The active stance or form, a queued Heroic Strike / Cleave / Maul / Raptor Strike, auto attack and a
-- repeating Auto Shot or wand, drawn plainly: a gold edge and a light over the icon, pulsing while an
-- attack waits for the next swing. Worked out on events and on each SetChecked (IsActiveButton below).
-- Looks only: nothing secure is touched, so it works in a fight.
--------------------------------------------------
local ACTIVE_COLOR = { 1, 0.82, 0.25 }
local queuedNames
local function QueuedName(name)
    if not queuedNames then
        queuedNames = {}
        for _, attack in ipairs(ns.QUEUED_ATTACKS) do   -- (Shared.lua: Heroic Strike, Cleave, Maul, Raptor Strike)
            local n = C_Spell.GetSpellName(attack[1])
            if n then queuedNames[n] = true end
        end
    end
    return name and queuedNames[name] or false
end

-- the spell's name on an action slot (a macro: the spell it casts)
local function ActionSpellName(action)
    if not (action and GetActionInfo) then return nil end
    local kind, id = GetActionInfo(action)
    if kind == "macro" and id and GetMacroSpell then id = GetMacroSpell(id); kind = id and "spell" end
    if kind ~= "spell" or not id then return nil end
    return C_Spell.GetSpellName(id)
end

-- an on-next-swing attack on this button
local function HoldsQueuedAttack(button)
    return QueuedName(ActionSpellName(button.action))
end

-- the active stance / form / aura's spell name (rank-free), nil out of one
local function ActiveFormName()
    local form = GetShapeshiftForm and GetShapeshiftForm()
    if not form or form == 0 or not GetShapeshiftFormInfo then return nil end
    local _, _, _, spellID = GetShapeshiftFormInfo(form)
    return spellID and C_Spell.GetSpellName(spellID) or nil
end

-- What the highlight shows, worked out here rather than read from Blizzard's checked state. That
-- state also marks a spell for the moment it's cast, and on Forever it is sometimes left on until the
-- button is refreshed (pointing at it): Rend, Thunder Clap and others would stay lit. The action
-- is asked directly, on events: the active stance or form, a
-- queued on-next-swing attack, auto attack and a repeating Auto Shot or wand. The stance and pet bars
-- (no action slot) keep Blizzard's checked state, which follows the form and the pet's mode.
local function ActionActive(action, state)
    if not C_ActionBar.HasAction(action) then return false end
    if C_ActionBar.IsAutoRepeatAction(action) then return true end
    local current = C_ActionBar.IsCurrentAction(action)
    if current and C_ActionBar.IsAttackAction(action) then return true end
    local name = ActionSpellName(action)
    if not name then return false end
    if current and QueuedName(name) then return true end
    if type(state) == "table" then return name == state.form end
    return name == ActiveFormName()
end

local function IsActiveButton(button, state)
    local action = button.action
    if type(action) ~= "number" or not (C_ActionBar and C_ActionBar.HasAction) then
        return button.GetChecked and button:GetChecked() and true or false
    end
    -- (the slot APIs error on a slot number out of range)
    local ok, active = pcall(ActionActive, action, state)
    return ok and active or false
end

local function ActiveOverlay(button)
    local ov = button.FlareUI_Active
    if ov then return ov end
    -- the edge is the button's own frame in gold (a square edge wouldn't match it), set in
    -- UpdateActive; the light takes the icon's rounded mask
    ov = CreateFrame("Frame", nil, button, "BackdropTemplate")
    ov:SetAllPoints(button)
    ov:SetFrameLevel(button:GetFrameLevel() + 3)
    ov.frame = ov:CreateTexture(nil, "OVERLAY", nil, 6)
    ov.frame:SetBlendMode("ADD")
    ov.light = ov:CreateTexture(nil, "OVERLAY")
    ov.light:SetTexture("Interface\\Buttons\\CheckButtonHilight")
    ov.light:SetBlendMode("ADD")
    ov.light:SetAllPoints(button.icon or button)
    ov.light:SetAlpha(0.55)
    if button.IconMask then pcall(ov.light.AddMaskTexture, ov.light, button.IconMask) end
    local pulse = ov:CreateAnimationGroup()
    pulse:SetLooping("BOUNCE")
    local fade = pulse:CreateAnimation("Alpha")
    fade:SetFromAlpha(1)
    fade:SetToAlpha(0.35)
    fade:SetDuration(0.45)
    fade:SetSmoothing("IN_OUT")
    ov.pulse = pulse
    ov:Hide()
    button.FlareUI_Active = ov
    return ov
end

local function UpdateActive(button, state)
    local db = GetBarConfig()
    local on = db and db.enabled and db.activeHighlight and IsActiveButton(button, state) or false
    if not on then
        local ov = button.FlareUI_Active
        if ov then ov.pulse:Stop(); ov:Hide() end
        return
    end
    local ov = ActiveOverlay(button)
    -- already lit the same way: nothing to redo. The events behind this fire dozens of times a second
    -- in a fight. UpdateActiveAll clears fuiAtlas so a settings or scale change repaints.
    local bordered = button.FlareUI_Bordered or false
    local normalTex = button.NormalTexture
    local atlasNow = not bordered and normalTex and normalTex.GetAtlas and normalTex:GetAtlas() or nil
    local queued = HoldsQueuedAttack(button) and true or false
    if ov:IsShown() and ov.fuiBordered == bordered and ov.fuiAtlas == atlasNow and ov.fuiQueued == queued then return end
    ov.fuiBordered, ov.fuiAtlas, ov.fuiQueued = bordered, atlasNow, queued
    -- the edge: the frame the button wears right now, in gold
    local c = ACTIVE_COLOR
    -- the gold edge lies on FlareUI's border, which can sit outside the button on the small bars
    ov:ClearAllPoints()
    ov:SetAllPoints(bordered and button.FlareUI_Border or button)
    if button.FlareUI_Bordered then
        local LSM = LibStub("LibSharedMedia-3.0")
        local file = LSM:Fetch("border", "FlareUI Frames")
        ov:SetBackdrop(ActionBars.BorderBackdrop(file, button.FlareUI_Border.fuiEdge or FLARE_BORDER_EDGE))
        ov:SetBackdropBorderColor(c[1], c[2], c[3], 1)
        ov.frame:Hide()
    else
        ov:SetBackdrop(nil)
        local normal = button.NormalTexture
        local atlas = normal and normal.GetAtlas and normal:GetAtlas()
        if atlas then
            ov.frame:SetAtlas(atlas)
            ov.frame:ClearAllPoints()
            ov.frame:SetPoint("CENTER", normal, "CENTER")
            ov.frame:SetSize(normal:GetSize())
            ov.frame:SetDesaturated(true)
            ov.frame:SetVertexColor(c[1], c[2], c[3], 1)
            ov.frame:Show()
        else
            ov.frame:Hide()
        end
    end
    ov:Show()
    if queued then
        if not ov.pulse:IsPlaying() then ov.pulse:Play() end
    else
        ov.pulse:Stop()
        ov:SetAlpha(1)
    end
end

-- A button out of sight that is painted again as it shows: an own button (the library redraws it in full, then
-- ActionBars.OwnButtonUpdated) or a Blizzard one with FlareUI's hooks (ActionBars.RepaintShown). The passes skip it.
function ActionBars.Dormant(button)
    if button.flareBar then
        local OB = ns.OwnBars
        if OB and OB.InSight then return not OB.InSight(button) end
        return not button:IsVisible()
    end
    if not button.FlareUI_ShowRepaint then return false end
    return not button:IsVisible()
end
-- a bar or button back in sight: one full Active Highlight pass
function ActionBars.ShownAgain()
    ActionBars.activeAll = true
    if ActionBars.QueueActive then ActionBars.QueueActive() end
    if ns.ProcGlow and ns.ProcGlow.ShownAgain then ns.ProcGlow.ShownAgain() end
end

ActionBars.activeLast = setmetatable({}, { __mode = "k" })   -- each action button's last checked state
local activeButtons = {}   -- every hooked button, for the event refresh
local activeState = {}
-- Only a few buttons can ever light: the stance and pet bars, a form or stance spell, auto attack, a queued attack, a
-- macro (its spell can change with a modifier) and whatever is lit now (an Auto Shot or wand repeating). A full pass
-- over every button finds them; the passes after it walk only those. Anything that can change what a button holds or
-- what can light (a slot, page or form list change, a repeat starting, settings, a fight's end) asks for a full pass.
ActionBars.activeAll = true
ActionBars.activeFew = {}
ActionBars.formNames = {}
ActionBars.ACTIVE_FULL = { ACTIONBAR_SLOT_CHANGED = true, ACTIONBAR_PAGE_CHANGED = true, UPDATE_BONUS_ACTIONBAR = true,
    UPDATE_SHAPESHIFT_FORMS = true, START_AUTOREPEAT_SPELL = true, PLAYER_REGEN_ENABLED = true }
function ActionBars.CanLight(button, forms)
    local action = button.action
    if type(action) ~= "number" then return true end   -- (stance and pet buttons: their own checked state)
    if not C_ActionBar.HasAction(action) then return false end
    local kind = GetActionInfo(action)
    if kind == "macro" then return true end
    if C_ActionBar.IsAttackAction(action) then return true end
    local name = ActionSpellName(action)
    return name ~= nil and (QueuedName(name) or forms[name] == true)
end
local function RefreshActive()
    local ok, form = pcall(ActiveFormName)
    activeState.form = ok and form or nil
    local few = ActionBars.activeFew
    if not ActionBars.activeAll then
        for button in pairs(few) do
            if not ActionBars.Dormant(button) then UpdateActive(button, activeState) end
        end
        return
    end
    ActionBars.activeAll = false
    wipe(few)
    local forms = ActionBars.formNames
    wipe(forms)
    local count = GetNumShapeshiftForms and GetNumShapeshiftForms() or 0
    for i = 1, count do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        local name = spellID and C_Spell.GetSpellName(spellID)
        if name then forms[name] = true end
    end
    -- (one out of sight is left out: its bar asks for a full pass as it shows, ActionBars.ShownAgain)
    for button in pairs(activeButtons) do
        if not ActionBars.Dormant(button) then
            UpdateActive(button, activeState)
            local lit = button.FlareUI_Active and button.FlareUI_Active:IsShown()
            local okL, can = pcall(ActionBars.CanLight, button, forms)
            if lit or not okL or can then few[button] = true end
        end
    end
end

-- Coalesce event bursts into one pass next frame. Keep the later safety pass: the game's
-- answers can trail the event (a queued attack used, a cast ended).
local ACTIVE_EVENTS = { "ACTIONBAR_UPDATE_STATE", "ACTIONBAR_SLOT_CHANGED", "ACTIONBAR_PAGE_CHANGED",
    "UPDATE_BONUS_ACTIONBAR", "UPDATE_SHAPESHIFT_FORM", "UPDATE_SHAPESHIFT_FORMS", "START_AUTOREPEAT_SPELL",
    "STOP_AUTOREPEAT_SPELL", "PLAYER_ENTER_COMBAT", "PLAYER_LEAVE_COMBAT", "PLAYER_REGEN_ENABLED" }
local ACTIVE_UNIT_EVENTS = { "UNIT_SPELLCAST_SUCCEEDED", "UNIT_SPELLCAST_FAILED", "UNIT_SPELLCAST_INTERRUPTED",
    "UNIT_SPELLCAST_STOP", "UNIT_SPELLCAST_FAILED_QUIET" }
local activeEvents, activeLater, activeQueued
function ActionBars.ActiveNext()
    activeQueued = nil
    RefreshActive()
end
function ActionBars.ActiveLater()
    activeLater = nil
    RefreshActive()
end
local function OnActiveEvent(_, event, slot)
    -- (the SetChecked hooks stay after the option is switched off, which already put every light out)
    -- a mouseover macro drawn again changes no checked state (Shared.lua)
    if event == "ACTIONBAR_SLOT_CHANGED" and ns.MacroRedraw(slot) then return end
    if event == "UPDATE_SHAPESHIFT_FORM" and ns.FormRepeat() then return end   -- (the same form again)
    local db = GetBarConfig()
    if not (db and db.enabled and db.activeHighlight) then return end
    if event and ActionBars.ACTIVE_FULL[event] then ActionBars.activeAll = true end
    if not activeQueued then
        activeQueued = true
        C_Timer.After(0, ActionBars.ActiveNext)
    end
    if activeLater then return end
    activeLater = true
    C_Timer.After(0.3, ActionBars.ActiveLater)
end

ActionBars.QueueActive = function() OnActiveEvent() end
local function UpdateActiveAll()
    ActionBars.activeAll = true
    local db = GetBarConfig()
    local on = db and db.enabled and db.activeHighlight
    for _, button in pairs(SkinnedButtons()) do
        if on and not button.FlareUI_ActiveHooked and button.SetChecked then
            button.FlareUI_ActiveHooked = true
            -- Blizzard re-checks every button on each cast: an action button only
            -- queues the shared pass, which reads the form once for all. The stance and pet bars (no
            -- action slot) follow Blizzard's checked state, read at once.
            hooksecurefunc(button, "SetChecked", function(self, checked)
                -- (an own bar's button drawn again for a mouseover macro sets the same state again: ActionBarsOwn.lua, WatchSlot)
                if self.flareSameMacro then return end
                if type(self.action) == "number" then
                    -- the same state set again starts no pass: LibActionButton sets it twice on each update and
                    -- again on every pet aura, flag or pet bar change (the casts and forms have their own events)
                    if canaccessvalue(checked) then
                        local was = ActionBars.activeLast[self]
                        ActionBars.activeLast[self] = checked and true or false
                        if was == (checked and true or false) then return end
                    end
                    OnActiveEvent()
                else
                    UpdateActive(self, checked)
                end
            end)
            activeButtons[button] = true
        end
        if button.FlareUI_ActiveHooked then
            if button.FlareUI_Active then button.FlareUI_Active.fuiAtlas = false end   -- (repaint)
            UpdateActive(button)
        end
    end
    if on and not activeEvents then
        activeEvents = CreateFrame("Frame")
        for _, event in ipairs(ACTIVE_EVENTS) do pcall(activeEvents.RegisterEvent, activeEvents, event) end
        for _, event in ipairs(ACTIVE_UNIT_EVENTS) do pcall(activeEvents.RegisterUnitEvent, activeEvents, event, "player") end
    end
    if activeEvents then activeEvents:SetScript("OnEvent", on and OnActiveEvent or nil) end
end

--------------------------------------------------
-- 6d. PET AUTOCAST EDGE (no switch: a readability fix)
-- Blizzard marks an autocast-on pet spell (Lash of Pain) with "ants" circling inside the button. On the
-- 30 px pet button they are a 31 px ring a few pixels thick, so on a small pet bar they all but vanish,
-- while the same spell on a 45 px action button shows plainly. With FlareUI Borders on, autocast on
-- also lights that border in gold, breathing slowly (the Active Highlight edge is steady, so the two
-- read apart); without them the button keeps Blizzard's own look (never a plain square). It hangs on
-- Blizzard's AutoCastOverlay (shown and hidden with it) and follows its ants: looks only, nothing secure.
--------------------------------------------------
function ActionBars.PetAutoCastEdge(overlay)
    local button = overlay:GetParent()
    local edge = overlay.FlareUI_Edge
    local db = GetBarConfig()
    -- only FlareUI's own border glows; without FlareUI Borders, Blizzard's ants alone
    local border = button.FlareUI_Bordered and button.FlareUI_Border
    local on = db and db.enabled and border and overlay.Shine and overlay.Shine:IsShown() or false
    if not on then
        if edge then edge.pulse:Stop(); edge:Hide() end
        return
    end
    if not edge then
        edge = CreateFrame("Frame", nil, overlay, "BackdropTemplate")
        edge.frame = edge:CreateTexture(nil, "OVERLAY", nil, 7)
        edge.frame:SetBlendMode("ADD")
        edge.frame:SetDesaturated(true)
        local pulse = edge:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.4)
        fade:SetDuration(0.9)
        fade:SetSmoothing("IN_OUT")
        edge.pulse = pulse
        overlay.FlareUI_Edge = edge
    end
    edge:SetFrameLevel(button:GetFrameLevel() + 3)
    local c = ACTIVE_COLOR
    -- FlareUI's border glows gold: the same edge, in its shape
    edge:ClearAllPoints()
    edge:SetAllPoints(border)
    local LSM = LibStub("LibSharedMedia-3.0")
    local file = LSM:Fetch("border", "FlareUI Frames")
    edge:SetBackdrop(ActionBars.BorderBackdrop(file, border.fuiEdge or FLARE_BORDER_EDGE))
    edge:SetBackdropBorderColor(c[1], c[2], c[3], 1)
    edge.frame:Hide()
    edge:Show()
    if not edge.pulse:IsPlaying() then edge.pulse:Play() end
end

-- hooked once per pet button; every show, hide and autocast change runs UpdateShineAnim
function ActionBars.SetupPetAutoCast()
    for _, button in ipairs(GetButtonsForBarKey("pet")) do
        local overlay = button.AutoCastOverlay
        if overlay and overlay.UpdateShineAnim and not overlay.FlareUI_EdgeHooked then
            overlay.FlareUI_EdgeHooked = true
            hooksecurefunc(overlay, "UpdateShineAnim", ActionBars.PetAutoCastEdge)
        end
        if overlay and overlay.FlareUI_EdgeHooked then ActionBars.PetAutoCastEdge(overlay) end
    end
end

--------------------------------------------------
-- 6e. MICRO MENU AND BAG BAR (Bars Appearance)
-- Borderless Micro Menu / Borderless Bag Bar: Forever's frame art round each (and the bag bar's
-- dividers) goes invisible; that art only fits the bars' default places.
-- Collapsible Bag Bar (needs Borderless Bag Bar: the frame would stay at full length round a folded
-- bar): an arrow by the backpack folds the bag slots away, as retail's. Forever left
-- Blizzard's own toggle out of its bag bar (BagsBar.hideExpandToggle), so the arrow is FlareUI's, in
-- Blizzard's art. The fold is Blizzard's own "expandBagBar" setting, and Blizzard's bag manager opens
-- it by itself while an item is on the cursor (so it can go in a bag). Nothing is hooked until one of
-- them is on: off leaves Blizzard's bars alone.
--------------------------------------------------
do
    local arrow, hooked, artTouched, collapsible = nil, false, false, false
    local borderlessMenu, borderlessBags = false, false
    local folded = setmetatable({}, { __mode = "k" })   -- bag buttons FlareUI hid

    local function Manager() return _G.MainMenuBarBagManager end
    local function Expanded()
        local m = Manager()
        return not (m and m.ShouldBarExpand) or m:ShouldBarExpand() and true or false
    end

    -- the frame art (alpha only: Blizzard's code never sees a change)
    local function DividerArt()
        local bar = _G.BagsBar
        if not (bar and (borderlessBags or artTouched)) then return end
        local a = borderlessBags and 0 or 1
        for _, pool in ipairs({ bar.HorizontalDividersPool or false, bar.VerticalDividersPool or false }) do
            if pool then for divider in pool:EnumerateActive() do divider:SetAlpha(a) end end
        end
    end
    local function SetArt()
        local menu, bar = _G.MicroMenu, _G.BagsBar
        local m, b = borderlessMenu and 0 or 1, borderlessBags and 0 or 1
        if menu and menu.BorderArt then menu.BorderArt:SetAlpha(m) end
        if menu and menu.BackgroundArt then menu.BackgroundArt:SetAlpha(m) end
        if bar and bar.BorderArt then bar.BorderArt:SetAlpha(b) end
        DividerArt()
    end

    -- the arrow points the way the slots go out (expanded) or come back (folded), as Blizzard's
    local function Rotation(bar)
        local expanded = Expanded()
        if bar:IsHorizontal() then
            if bar:IsDirectionLeft() then return expanded and math.pi or 0 end
            return expanded and 0 or math.pi
        end
        local up, down = 3 * math.pi / 2, math.pi / 2
        if bar:IsDirectionUp() then return expanded and down or up end
        return expanded and up or down
    end

    -- after Blizzard's layout: the arrow by the backpack, the first bag slot past it
    local function PlaceArrow()
        local bar, backpack, m = _G.BagsBar, _G.MainMenuBarBackpackButton, Manager()
        if not (arrow and collapsible and bar and backpack and m) then return end
        local point, relativePoint, x, y = bar:GetBagButtonAnchorPoints()
        local horizontal = bar:IsHorizontal()
        arrow:SetSize(horizontal and 10 or 16, horizontal and 16 or 10)
        arrow:ClearAllPoints()
        arrow:SetPoint(point, backpack, relativePoint, 0, 0)
        local rotation = Rotation(bar)
        arrow.Art:SetRotation(rotation)
        arrow.Glow:SetRotation(rotation)
        for _, button in m:EnumerateBagButtons() do
            if button ~= backpack and button:IsShown() then
                button:ClearAllPoints()
                button:SetPoint(point, arrow, relativePoint, x, y)
                break
            end
        end
        arrow:Show()
    end

    local function CanTouch(button) return not (InCombatLockdown() and button:IsProtected()) end

    -- folded: every bag slot but the backpack hidden (and remembered, so only those come back)
    local function Fold(collapse)
        local bar, backpack, m = _G.BagsBar, _G.MainMenuBarBackpackButton, Manager()
        if not (bar and m) then return end
        local changed = false
        for _, button in m:EnumerateBagButtons() do
            if button ~= backpack and CanTouch(button) then
                if collapse and button:IsShown() then
                    folded[button] = true
                    button:Hide()
                    changed = true
                elseif not collapse and folded[button] then
                    folded[button] = nil
                    button:Show()
                    changed = true
                end
            end
        end
        if changed then bar:Layout() else PlaceArrow() end
    end

    local function Arrow()
        if arrow then return arrow end
        arrow = CreateFrame("Button", "FlareUI_BagBarToggle", _G.BagsBar)
        arrow:SetFrameLevel(_G.BagsBar:GetFrameLevel() + 5)
        arrow.Art = arrow:CreateTexture(nil, "ARTWORK")
        arrow.Art:SetAtlas("bag-arrow")
        arrow.Art:SetSize(10, 16)
        arrow.Art:SetPoint("CENTER")
        arrow.Glow = arrow:CreateTexture(nil, "HIGHLIGHT")
        arrow.Glow:SetAtlas("bag-arrow")
        arrow.Glow:SetSize(10, 16)
        arrow.Glow:SetPoint("CENTER")
        arrow.Glow:SetBlendMode("ADD")
        arrow.Glow:SetAlpha(0.4)
        arrow:RegisterForClicks("LeftButtonUp")
        arrow:SetScript("OnClick", function()
            local m = Manager()
            if m and m.ToggleExpandBar then m:ToggleExpandBar() end
        end)
        arrow:SetScript("OnMouseDown", function(self) self.Art:SetPoint("CENTER", 1, -1) end)
        arrow:SetScript("OnMouseUp", function(self) self.Art:SetPoint("CENTER") end)
        return arrow
    end

    local function Hook()
        if hooked then return end
        local bar, m = _G.BagsBar, Manager()
        if not (bar and m) then return end
        hooked = true
        hooksecurefunc(bar, "Layout", PlaceArrow)
        if bar.UpdateDividers then hooksecurefunc(bar, "UpdateDividers", DividerArt) end
        -- the arrow's click, or an item picked up or put down
        EventRegistry:RegisterCallback("MainMenuBarManager.OnExpandChanged", function()
            if collapsible then Fold(not Expanded()) end
        end, ActionBars)
        -- a slot Blizzard shows again while folded (a bag equipped, the keyring) folds too
        for _, button in m:EnumerateBagButtons() do
            if button ~= _G.MainMenuBarBackpackButton then
                button:HookScript("OnShow", function(self)
                    if collapsible and not Expanded() and CanTouch(self) then
                        folded[self] = true
                        self:Hide()
                    end
                end)
            end
        end
    end

    function ActionBars.ApplyMenuBags()
        local db = GetBarConfig()
        local on = db and db.enabled
        -- the older Borderless Menu and Bags switch, split in two
        if db and db.borderlessMenuBags ~= nil then
            if db.borderlessMenuBags then db.borderlessMenu, db.borderlessBags = true, true end
            db.borderlessMenuBags = nil
        end
        -- the older Borderless Bag Bar, merged into Collapsible Bag Bar: either one on, on
        if db and db.borderlessBags ~= nil then
            if db.borderlessBags then db.collapsibleBags = true end
            db.borderlessBags = nil
        end
        local wantMenu = on and db.borderlessMenu and true or false
        local wantBags = on and db.collapsibleBags and true or false
        if not (wantMenu or wantBags or hooked) then return end
        Hook()
        if not hooked then return end
        borderlessMenu, borderlessBags = wantMenu, wantBags
        if wantMenu or wantBags or artTouched then
            SetArt()
            artTouched = wantMenu or wantBags
        end
        local was = collapsible
        collapsible = wantBags
        if collapsible then
            Arrow()
            Fold(not Expanded())
            PlaceArrow()
        elseif was then
            if arrow then arrow:Hide() end
            Fold(false)
            _G.BagsBar:Layout()   -- the first slot back on the backpack
        end
        ActionBars.ApplyMicroFold(wantMenu)
    end

    -- Collapsible Micro Menu (saved under Borderless Micro Menu's switch): the frame art goes, and an arrow
    -- beside the menu folds it into the Game Menu button (as the bags fold into the backpack), kept per character. Blizzard's menu packs the buttons that show; the box keeps its open size
    -- (HoldMicroBox) so the Game Menu button stays where it was. Only while the menu sits in its own box: a
    -- vehicle or a pet battle borrows it whole.
    -- The arrow sits on the Game Menu button's inner side, which Edit Mode's Orientation and Order decide
    -- (PlaceMicroArrow), and points where a click moves the buttons (Blizzard's bag arrow art points left at 0).
    local micro = { on = false, hid = {} }
    ActionBars.micro = micro
    local function MicroFolded() return ns.CharDB().microMenuFolded and true or false end
    local function MicroHome()
        local menu = _G.MicroMenu
        return menu and _G.MicroMenuContainer and menu:GetParent() == _G.MicroMenuContainer or false
    end
    local function MicroDefaultOrder(menu) return menu.layoutFramesGoingRight ~= false and not menu.layoutFramesGoingUp end
    -- Folded, Blizzard shrank the box around the one button, towards the point Edit Mode saved
    -- (often its centre), so the button jumped away. Blizzard's bag bar keeps its full length while collapsed
    -- (GetBagBarLength counts the hidden bags): do the same, with the menu at the Game Menu button's end.
    function ActionBars.HoldMicroBox()
        local menu, box = _G.MicroMenu, _G.MicroMenuContainer
        if not (menu and box and micro.on and micro.full and MicroFolded() and MicroHome() and next(micro.hid)) then return end
        -- (kept in the menu's own scale and orientation: Edit Mode's Size or Orientation may change while folded)
        local horizontal, scale = menu.isHorizontal ~= false, menu:GetScale()
        local long, short = micro.full[1], micro.full[2]
        if horizontal then box:SetSize(long * scale, short * scale) else box:SetSize(short * scale, long * scale) end
        local edge
        if horizontal then edge = MicroDefaultOrder(menu) and "RIGHT" or "LEFT"
        else edge = MicroDefaultOrder(menu) and "BOTTOM" or "TOP" end
        menu:ClearAllPoints()
        menu:SetPoint(edge, box, edge, 0, 0)
    end
    function ActionBars.PlaceMicroArrow()
        local a, box, menu = micro.arrow, _G.MicroMenuContainer, _G.MicroMenu
        if not (a and box and menu) then return end
        if not (micro.on and MicroHome()) then a:Hide() return end
        local folded = MicroFolded()
        local horizontal = menu.isHorizontal ~= false
        -- the side follows Edit Mode's Order, as the bag arrow follows its Direction, never the
        -- screen side: Default lays the buttons right (or down), so the Game Menu button, the last, ends the row
        -- on the right (or bottom) and the others reach out the other way; Reverse is the mirror
        local default = MicroDefaultOrder(menu)
        -- folded, the arrow sits beside the Game Menu button (the box keeps its open size), as the bag arrow
        -- by the backpack; open, beside the box's far end
        local by = folded and _G.MainMenuMicroButton or box
        a:SetSize(horizontal and 10 or 16, horizontal and 16 or 10)
        a:ClearAllPoints()
        local rotation
        if horizontal then
            local edge, far = "RIGHT", "LEFT"
            if not default then edge, far = "LEFT", "RIGHT" end
            a:SetPoint(edge, by, far, edge == "RIGHT" and -2 or 2, 0)
            local out = edge == "RIGHT" and 0 or math.pi   -- left or right: the way they come out
            rotation = folded and out or (out + math.pi)
        else
            local edge, far = "BOTTOM", "TOP"
            if not default then edge, far = "TOP", "BOTTOM" end
            a:SetPoint(edge, by, far, 0, edge == "TOP" and -2 or 2)
            local up, down = 3 * math.pi / 2, math.pi / 2
            local out = edge == "BOTTOM" and up or down
            rotation = folded and out or (out == up and down or up)
        end
        a.Art:SetRotation(rotation)
        a.Glow:SetRotation(rotation)
        a:Show()
    end
    -- Folds (or unfolds) the menu's buttons, all but the Game Menu button. Unfolding shows only the ones the
    -- fold hid: a button Blizzard keeps hidden (a game rule, a level gate) stays so.
    function ActionBars.FoldMicroButtons(fold)
        local menu, box = _G.MicroMenu, _G.MicroMenuContainer
        local keep = _G.MainMenuMicroButton
        local changed = false
        if fold and not next(micro.hid) then
            -- the open size, taken before the first button goes (HoldMicroBox keeps the box at it)
            local w, h = box:GetSize()
            local scale = menu:GetScale()
            if scale <= 0 then scale = 1 end
            if menu.isHorizontal == false then w, h = h, w end
            micro.full = { w / scale, h / scale }   -- long side, short side, at scale 1
        end
        for _, button in ipairs({ menu:GetChildren() }) do
            if button.layoutIndex and button ~= keep then
                if fold then
                    if not button.FlareUI_MicroFold then
                        button.FlareUI_MicroFold = true
                        -- Blizzard shows a button again (UpdateMicroButtons, a level up): folded, it goes again
                        button:HookScript("OnShow", function(self)
                            if micro.on and MicroFolded() and MicroHome() and not micro.busy then
                                micro.hid[self] = true
                                self:Hide()
                                micro.busy = true
                                _G.MicroMenuContainer:Layout()
                                micro.busy = nil
                            end
                        end)
                    end
                    if button:IsShown() then
                        micro.hid[button] = true
                        button:Hide()
                        changed = true
                    end
                elseif micro.hid[button] then
                    micro.hid[button] = nil
                    button:Show()
                    changed = true
                end
            end
        end
        if changed and not micro.busy then
            micro.busy = true
            if MicroHome() then box:Layout() elseif menu.MarkDirty then menu:MarkDirty() end
            micro.busy = nil
        end
    end
    function ActionBars.ApplyMicroFold(on)
        local menu, box = _G.MicroMenu, _G.MicroMenuContainer
        if not (menu and box) then return end
        micro.on = on and true or false
        if micro.on and not micro.arrow then
            local a = CreateFrame("Button", "FlareUI_MicroMenuToggle", box)
            -- above FlareUI's own bars too (bar 1 at 160, the gryphons at 501): the menu snapped
            -- beside bar 1 put the arrow under its buttons
            a:SetFrameLevel(math.max(box:GetFrameLevel() + 60, 510))
            a.Art = a:CreateTexture(nil, "ARTWORK")
            a.Art:SetAtlas("bag-arrow")
            a.Art:SetSize(10, 16)
            a.Art:SetPoint("CENTER")
            a.Glow = a:CreateTexture(nil, "HIGHLIGHT")
            a.Glow:SetAtlas("bag-arrow")
            a.Glow:SetSize(10, 16)
            a.Glow:SetPoint("CENTER")
            a.Glow:SetBlendMode("ADD")
            a.Glow:SetAlpha(0.4)
            a:RegisterForClicks("LeftButtonUp")
            a:SetScript("OnClick", function()
                local char = ns.CharDB()
                char.microMenuFolded = not char.microMenuFolded or nil
                ActionBars.ApplyMicroFold(micro.on)
            end)
            a:SetScript("OnMouseDown", function(self) self.Art:SetPoint("CENTER", 1, -1) end)
            a:SetScript("OnMouseUp", function(self) self.Art:SetPoint("CENTER") end)
            micro.arrow = a
        end
        if micro.on and not micro.hooked then
            micro.hooked = true
            -- the box lays itself out again (back home after a pet battle or a vehicle, a button added)
            hooksecurefunc(box, "Layout", function()
                if not micro.busy then ActionBars.FoldMicroButtons(micro.on and MicroFolded() and MicroHome()) end
                ActionBars.HoldMicroBox()
                ActionBars.PlaceMicroArrow()
            end)
            -- the menu lays out alone too (MarkDirty), and anchors itself to a corner of the box again
            if menu.Layout then hooksecurefunc(menu, "Layout", ActionBars.HoldMicroBox) end
            -- a vehicle or a pet battle borrows the menu: whole there, folded again back home
            for _, fn in ipairs({ "OverrideMicroMenuPosition", "ResetMicroMenuPosition" }) do
                if menu[fn] then hooksecurefunc(menu, fn, function() ActionBars.ApplyMicroFold(micro.on) end) end
            end
        end
        -- (the menu itself is never hidden: Gamepad Mode's own hide stays Blizzard's)
        ActionBars.FoldMicroButtons(micro.on and MicroFolded() and MicroHome())
        ActionBars.HoldMicroBox()
        ActionBars.PlaceMicroArrow()
    end
end

--------------------------------------------------
-- 7. TYPOGRAPHY & TEXT
--------------------------------------------------
-- Applied in order to the raw (never localised) binding key: NUMPAD before PLUS, SPACEBAR before SPACE
local KEY_SHORT = {
    { "ALT%-", "A" }, { "CTRL%-", "C" }, { "SHIFT%-", "S" }, { "META%-", "M" },
    { "NUMPADDECIMAL", "N." },
    { "NUMPAD", "N" },
    { "PLUS", "+" }, { "MINUS", "-" }, { "MULTIPLY", "*" }, { "DIVIDE", "/" },
    { "BACKSPACE", "BS" }, { "CAPSLOCK", "Cp" }, { "CLEAR", "Cl" }, { "DELETE", "Del" },
    { "MOUSEWHEELDOWN", "WD" }, { "MOUSEWHEELUP", "WU" },
    { "NUMLOCK", "NL" }, { "PAGEDOWN", "PD" }, { "PAGEUP", "PU" },
    { "SCROLLLOCK", "SL" }, { "SPACEBAR", "SP" }, { "SPACE", "SP" }, { "TAB", "Tb" },
    { "DOWNARROW", "Dn" }, { "LEFTARROW", "Lf" }, { "RIGHTARROW", "Rt" }, { "UPARROW", "Up" },
    { "INSERT", "Ins" }, { "HOME", "Hm" }, { "END", "En" },
}

-- (each binding's short name is worked out once: the buttons ask again on every update of theirs)
ActionBars.shortKeys = {}
local function ShortenKey(key)
    if not key or key == "" then return key end
    local known = ActionBars.shortKeys[key]
    if known then return known end
    local whole = key
    key = key:upper()
    key = key:gsub(" ", "")
    key = key:gsub("BUTTON(%d+)", "M%1")
    for _, rule in ipairs(KEY_SHORT) do
        key = key:gsub(rule[1], rule[2])
    end
    ActionBars.shortKeys[whole] = key
    return key
end

-- Blizzard's resolved action, the bar's command name, or the CLICK binding (Blizzard's fallback)
local function GetBindingKeyForButton(button)
    local action = button.bindingAction or button.commandName
    local key = action and GetBindingKey(action)
    if not key then
        local name = button.GetName and button:GetName()
        if name then key = GetBindingKey("CLICK " .. name .. ":LeftButton") end
    end
    return key
end
-- (CooldownManager.lua's Show Keybinds)
ActionBars.ShortenKey, ActionBars.BindingKey = ShortenKey, GetBindingKeyForButton
-- a key as the buttons show it: short with Clean Keybinds (Button Text), Blizzard's own text without
function ActionBars.KeyText(key)
    local db = GetBarConfig()
    if db and db.cleanHotkeys == false then return GetBindingText(key, 1) end
    return ShortenKey(key)
end

-- Blizzard's range dot: the "●" a button without a key shows while you have a target, red out of
-- range. Status Colouring on: no dot, the button's own red says it. Off: Blizzard's dot, in Arial
-- Narrow (Blizzard's keybind font) at the Keybinds size, as a chosen face may have no "●" and draw a
-- "?" box.
local function RangeDotWanted(db)
    return not (db and db.colors and db.colors.enableRange)
end
local function SetRangeDot(hotkey, db)
    if RangeDotWanted(db) then
        local font = db and db.hotkeyFont or {}
        ns.SetFont(hotkey, "Fonts\\ARIALN.TTF", font.size or 12, (font.flags == "NONE" and "") or font.flags or "OUTLINE")
        hotkey.fuiRangeDot = true
        hotkey:SetText(RANGE_INDICATOR)
    else
        hotkey:SetText("")
    end
    hotkey:Hide()   -- (Blizzard shows the dot with a target)
end
-- the pet bar's buttons: only the dot, their keys are looked up another way
function ActionBars.PetRangeDot(button)
    local hotkey = button and button.HotKey
    if not hotkey then return end
    local text = hotkey:GetText()
    if text == RANGE_INDICATOR or (text or "") == "" then SetRangeDot(hotkey, GetBarConfig()) end
end

local function FontArgs(font)
    return ns.GetFontPath(font.face), font.size, (font.flags == "NONE" and "") or font.flags or "OUTLINE"
end

-- after Blizzard's UpdateHotkeys, which rewrites text and anchor
local function UpdateHotkeyText(button)
    local hotkey = button and button.HotKey
    if not hotkey then return end
    local db = GetBarConfig()
    if not db then return end
    if button.flareBar then button.fuiKeysDone = true end

    local key = GetBindingKeyForButton(button)
    if not key or key == "" then
        SetRangeDot(hotkey, db)
        return
    end
    -- a key after a range dot or a shrunk one: the Keybinds font back
    if hotkey.fuiRangeDot or hotkey.fuiFitted then
        hotkey.fuiRangeDot, hotkey.fuiFitted = nil, nil
        ns.SetFont(hotkey, FontArgs(db.hotkeyFont or {}))
    end
    if db.hideHotkeys then
        hotkey:Hide()
        return
    end
    -- Clean Keybinds: short key names; a controller button keeps Blizzard's icon. Off: the text the game
    -- or another keybind addon wrote stays. Only a short name of ours, or LibActionButton's raw key on
    -- FlareUI's own bars ("SHIFT-R"), goes back to Blizzard's own text, which such an addon rewrites again
    local pad = IsBindingForGamePad and IsBindingForGamePad(key)
    local clean = not pad and db.cleanHotkeys ~= false
    if clean then
        local short = ShortenKey(key)
        hotkey.fuiShortKey = short
        hotkey:SetText(short)
    elseif pad and db.cleanHotkeys ~= false then
        hotkey.fuiShortKey = nil
        hotkey:SetText(GetBindingText(key, 1))
    else
        local text = hotkey:GetText()
        -- FlareUI's own bars: a keybind addon writes only on Blizzard's buttons (hidden here), so the
        -- button shows its Blizzard twin's text, and follows it when the addon writes it again
        local twinText = ActionBars.TwinKeyText(button)
        if twinText then
            if text ~= twinText then hotkey:SetText(twinText) end
        elseif text == key or (hotkey.fuiShortKey and text == hotkey.fuiShortKey) then
            hotkey:SetText(GetBindingText(key, 1))
        end
        hotkey.fuiShortKey = nil
    end
    hotkey:Show()
    hotkey:ClearAllPoints()
    hotkey:SetPoint("TOPRIGHT", button, "TOPRIGHT", HOTKEY_X, HOTKEY_Y)
    -- Blizzard's box fits its own small font: the button's width and the text's own height, so a
    -- larger keybind font isn't cut off. One line inside the border, as Blizzard's own box, so a long
    -- name ("Middle Mouse") is cut short instead of wrapping over the icon
    hotkey:SetWordWrap(false)
    -- (a button not sized yet: the text's own width, not a 1 px box that shows nothing)
    local width = button:GetWidth() - (clean and 2 or 8)
    hotkey:SetSize(width > 8 and width or 0, 0)
    if clean then ActionBars.FitKeyText(hotkey, width, db.hotkeyFont) end
end

-- A short key name too wide for its button (the stance and pet bars' are 30 px) drew as "...": the text shrinks to fit
ActionBars.MIN_KEY_SIZE = 6
function ActionBars.FitKeyText(hotkey, width, font)
    local size = font and font.size
    if not (size and width > 8 and hotkey.GetUnboundedStringWidth) then return end
    local wide = hotkey:GetUnboundedStringWidth() or 0
    if wide <= width then return end
    local path, _, flags = FontArgs(font)
    hotkey.fuiFitted = true
    -- measured again at each size: text doesn't shrink evenly with its font, and one hair too wide is cut to "C..."
    local fit = math.min(math.floor(size * width / wide), math.ceil(size) - 1)
    repeat
        fit = math.max(ActionBars.MIN_KEY_SIZE, fit)
        ns.SetFont(hotkey, path, fit, flags)
        fit = fit - 1
    until fit < ActionBars.MIN_KEY_SIZE or (hotkey:GetUnboundedStringWidth() or 0) <= width - 1
end

-- Clean Keybinds off, on FlareUI's own bars: the text on the button's Blizzard twin (what a keybind
-- addon wrote there), or nil to keep the game's. The twin's
-- text is watched, so a rewrite shows on ours too
function ActionBars.TwinKeyText(button)
    local twin = button and button.flareTwin
    local twinKey = twin and twin.HotKey
    if not twinKey then return nil end
    if not twinKey.fuiTwinWatched then
        twinKey.fuiTwinWatched = true
        hooksecurefunc(twinKey, "SetText", function()
            local db = GetBarConfig()
            if db and db.enabled and db.cleanHotkeys == false then UpdateHotkeyText(button) end
        end)
    end
    local text = twinKey:GetText()
    if not (canaccessvalue(text) and type(text) == "string") or text == "" or text == RANGE_INDICATOR then return nil end
    -- (our own short name, left from Clean Keybinds on: not another addon's)
    if twinKey.fuiShortKey and text == twinKey.fuiShortKey then return nil end
    return text
end

-- redraw: the size changed once and back, so the text is drawn anew. The same font again does
-- nothing, and a key drawn at login before its font file loaded stays blank until a real change
-- (a Button Scale change brought the keys back)
local function UpdateButtonText(button, redraw)
    if not button then return end
    local db = GetBarConfig()
    if not db then return end

    if button.HotKey then
        if redraw then
            local path, size, flags = FontArgs(db.hotkeyFont)
            if size then ns.SetFont(button.HotKey, path, size + 1, flags) end
        end
        ns.SetFont(button.HotKey, FontArgs(db.hotkeyFont))
        ns.ApplyShadow(button.HotKey, db.hotkeyFont)
        UpdateHotkeyText(button)
    end

    local count = button.Count
    if count then
        local font = db.countFont
        ns.SetFont(count, FontArgs(font))
        count:ClearAllPoints()
        count:SetPoint("BOTTOMRIGHT", button, "BOTTOMRIGHT", COUNT_X, COUNT_Y)
        ns.ApplyShadow(count, font)
    end

    -- Cooldown Numbers (Fonts): the game's countdown on the cooldown swipe. Size Automatic keeps the game's size
    local cooldown = button.cooldown
    local countdown = cooldown and cooldown.GetCountdownFontString and cooldown:GetCountdownFontString()
    local cdFont = db.cooldownFont
    if countdown and cdFont then
        if not countdown.FlareUI_GameSize then
            local _, size = countdown:GetFont()
            countdown.FlareUI_GameSize = canaccessvalue(size) and type(size) == "number" and size > 0 and size or 16
        end
        local path, size, flags = FontArgs(cdFont)
        if (size or 0) > 0 then
            ns.SetFont(countdown, path, size, flags)
        else
            ns.SetFontUnscaled(countdown, path, countdown.FlareUI_GameSize, flags)
        end
        ns.ApplyShadow(countdown, cdFont)
    end

    local name = button.Name
    if name then
        if db.hideMacroText then
            name:Hide()
        else
            name:Show()
            local font = db.macroFont
            ns.SetFont(name, FontArgs(font))
            name:ClearAllPoints()
            name:SetPoint("BOTTOM", button, "BOTTOM", MACRO_X, MACRO_Y)
            ns.ApplyShadow(name, font)
        end
    end
end

-- A settings preview's sample button: Blizzard's own action button look (ActionButtonTemplate,
-- not secure), styled by FlareUI as the bars are, with action slot i's real keybind. No mouse.
local sampleButtons = 0
function ActionBars.CreateSampleButton(parent, slot)
    sampleButtons = sampleButtons + 1
    -- the template's children are named after the button
    -- (its OnLoad runs Blizzard's art and flyout updates on a button with no action: guarded)
    local ok, b = pcall(CreateFrame, "CheckButton", "FlareUI_PreviewActionButton" .. sampleButtons, parent, "ActionButtonTemplate")
    if not ok or not b then return nil end
    b.commandName = "ACTIONBUTTON" .. slot
    b:EnableMouse(false)
    return b
end

-- icon: a texture, or nil for an empty slot (where Show Button Art shows). skin: Skin Action Bars'
-- border forced on or off (the option's own before / after preview), nil for the setting
function ActionBars.DrawSampleButton(b, icon, macro, skin)
    local db = GetBarConfig() or {}
    if icon then
        b.icon:SetTexture(icon)
        b.icon:SetDesaturated(false)
        b.icon:SetVertexColor(1, 1, 1)
        b.icon:Show()
    else
        b.icon:Hide()
    end
    ApplyButtonArt(b)
    if b.NormalTexture then b.NormalTexture:SetAlpha(1) end
    if skin == nil then skin = db.flareBorders and true or false end
    SkinBorder(b, skin)
    if b.Name then b.Name:SetText(icon and macro or "") end
    UpdateButtonText(b)
    if b.Count then b.Count:SetText("") end
    b:Show()
    return b:GetSize()
end

--------------------------------------------------
-- 8. RANGE & STATUS COLORING
-- Post-hooks on UpdateUsable and ActionButton_UpdateRangeIndicator reuse the values Blizzard passed,
-- so nothing is polled; a repeated colour writes nothing.
--------------------------------------------------
-- what Blizzard's UpdateUsable paints (ActionButton.lua), for switching the colours off: Range Check Off keeps the
-- game's blue for no mana and grey for unusable
local BLIZZARD_TINT = {
    normal   = { 1, 1, 1 },
    mana     = { 0.5, 0.5, 1 },
    unusable = { 0.4, 0.4, 0.4 },
}

-- Dimming on cooldown (section 8b) adds to the desaturation: button.FlareUI_OnCD is set while a real
-- cooldown runs. Part of Status Colouring.
local function DimsOnCooldown(db)
    return db and db.enabled and db.colors and db.colors.enableRange or false
end
local function CooldownDims(button)
    if not button.FlareUI_OnCD then return false end
    return DimsOnCooldown(GetBarConfig())
end

-- A button on cooldown is partly greyed, so its colour still shows:
-- Judgement greyed for no seal and Judgement on cooldown look different. Range, mana and unusable
-- stay fully grey under their tint.
ActionBars.COOLDOWN_DESATURATION = 0.25
function ActionBars.PaintCooldownGrey(icon, dim)
    -- by On Cooldown's strength (Status Colours), once the colours are loaded
    local amount = ActionBars.COOLDOWN_DESATURATION
    if dim and ActionBars.StatusColor then amount = ActionBars.StatusColor("cooldown")[4] or amount end
    if icon.SetDesaturation then
        icon:SetDesaturation(dim and amount or 0)
    else
        icon:SetDesaturated((dim and amount > 0) and true or false)
    end
end

-- STATUS COLOURS: Status Colouring's tints come from a palette (FlareUI, Blizzard) or
-- your own (Custom, picked in the Action Bars colour window, Settings/ColorPicker.lua). Each colour has
-- a strength (its alpha in the picker): 100% paints the full colour and greys the icon fully, less
-- mixes the icon's own colours back in. actionbars.colors.palette / customBase / custom.
-- On Cooldown: a real cooldown (never the global one) greys the icon by its strength, and tints it;
-- FlareUI's is no tint at a quarter grey, Blizzard's none at all
ActionBars.STATUS_PALETTES = {
    flareui = { range = { 1, 0.25, 0.25, 1 }, mana = { 0.25, 0.25, 1, 1 }, unusable = { 0.5, 0.5, 0.5, 1 },
                cooldown = { 1, 1, 1, 0.25 } },
    -- Blizzard's own tints (ActionButton.lua UpdateUsable); its out-of-range red is the keybind's
    blizzard = { range = { 0.8, 0.1, 0.1, 1 }, mana = { 0.5, 0.5, 1, 1 }, unusable = { 0.4, 0.4, 0.4, 1 },
                 cooldown = { 1, 1, 1, 0 } },
}
-- Range Check Off ("disabled") leaves the buttons' colours to Blizzard: it is saved as colors.enableRange false (the
-- older Status Colouring switch off), which a setup from before the palettes reads as
function ActionBars.StatusPalette()
    local db = GetBarConfig()
    local colors = db and db.colors
    local p = colors and colors.palette
    if p == "blizzard" or p == "custom" or p == "disabled" then return p end
    if colors and colors.enableRange == false then return "disabled" end
    return "flareui"
end
-- picks a palette: the colours paint on any but Range Check Off
function ActionBars.SetStatusPalette(p, base)
    local db = GetBarConfig()
    if not db then return end
    db.colors = db.colors or {}
    local colors = db.colors
    colors.palette = p
    if base then colors.customBase = base end
    local on = p ~= "disabled"
    colors.enableRange = on
    colors.unusable = colors.unusable or {}
    colors.unusable.desaturate = on
end
function ActionBars.StatusColor(state)
    local db = GetBarConfig()
    local colors = db and db.colors
    local palette = ActionBars.StatusPalette()
    local base = palette
    if palette == "disabled" then base = "flareui" end   -- (what the window lists meanwhile)
    if palette == "custom" then
        base = (colors and colors.customBase == "blizzard") and "blizzard" or "flareui"
        local own = colors and colors.custom and colors.custom[state]
        if own then return own end
    end
    return ActionBars.STATUS_PALETTES[base][state] or { 1, 1, 1, 1 }
end
-- every coloured button paints again (a colour or the palette changed)
ActionBars.painted = setmetatable({}, { __mode = "k" })
function ActionBars.RepaintStatus()
    for button in pairs(ActionBars.painted) do
        if button.FlareUI_ColorState then
            button.FlareUI_ColorState = nil
            ActionBars.RefreshStatus(button)
        end
    end
end
-- the tint and grey of a state on an icon (also the colour window's samples)
function ActionBars.PaintStatus(icon, state, desaturate)
    local c = ActionBars.StatusColor(state)
    local a = c[4] or 1
    icon:SetVertexColor(1 - a * (1 - c[1]), 1 - a * (1 - c[2]), 1 - a * (1 - c[3]), 1)
    if desaturate then
        if icon.SetDesaturation then icon:SetDesaturation(a) else icon:SetDesaturated(true) end
    end
end

local function PaintStateColor(button, state)
    if button.FlareUI_ColorState == state then return end
    button.FlareUI_ColorState = state
    ActionBars.painted[button] = true

    local icon = button.icon
    if not icon then return end

    -- Blizzard desaturates level-linked actions itself; only its grey tint is undone
    if state == "locked" then
        icon:SetVertexColor(1, 1, 1, 1)
        return
    end

    local desaturate = state == "range" or state == "mana"
    if state == "unusable" then
        local db = GetBarConfig()
        desaturate = db and db.colors and db.colors.unusable and db.colors.unusable.desaturate or false
    end
    if state == "normal" or not ActionBars.STATUS_PALETTES.flareui[state] then
        -- untinted (the states' tints come from the Status Colours palette: ActionBars.PaintStatus)
        icon:SetVertexColor(1, 1, 1, 1)
    else
        ActionBars.PaintStatus(icon, state, desaturate)
    end
    if not desaturate then
        local dim = CooldownDims(button)
        if dim and state == "normal" then
            ActionBars.PaintStatus(icon, "cooldown", true)
        else
            ActionBars.PaintCooldownGrey(icon, dim)
        end
    end
end
-- (FlareUI's own paint: an own button's icon hook below leaves it alone)
local function ApplyStateColor(button, state)
    button.FlareUI_InPaint = true
    PaintStateColor(button, state)
    button.FlareUI_InPaint = nil
end

local OnUpdateUsable

local function RefreshButtonColor(button)
    local db = GetBarConfig()
    if not db or not db.colors or not db.colors.enableRange then
        -- switched off: Blizzard's own look until its next update
        if button.FlareUI_ColorState then
            if button.FlareUI_ColorState ~= "locked" and button.icon then
                local tint = BLIZZARD_TINT[button.FlareUI_Usable] or BLIZZARD_TINT.normal
                button.icon:SetVertexColor(tint[1], tint[2], tint[3], 1)
                ActionBars.PaintCooldownGrey(button.icon, CooldownDims(button))
            end
            button.FlareUI_ColorState = nil
        end
        return
    end
    -- its usable state was skipped while the colours were off: read it now, as that update would have
    if button.FlareUI_UsableSkipped then
        button.FlareUI_UsableSkipped = nil
        OnUpdateUsable(button)
    end
    -- FlareUI's own bars: LibActionButton keeps the range answer itself (button.outOfRange, from the game's
    -- ACTION_RANGE_CHECK_UPDATE) and repaints after each change; the answer read when the action changed
    -- went stale, so out-of-range buttons stayed uncoloured
    if button.flareBar then button.FlareUI_OutOfRange = button.outOfRange == true end
    local usable = button.FlareUI_Usable or "normal"
    if usable == "normal" and button.FlareUI_OutOfRange then usable = "range" end
    ApplyStateColor(button, usable)
end

ActionBars.RefreshStatus = RefreshButtonColor

-- EQUIPPED ITEM BORDER: a button holding an item you wear (a trinket, an engineering helmet) gets a
-- border in the item's quality colour: FlareUI's border with FlareUI Borders on, else Blizzard's own
-- (a faint green by default, made full and coloured). Off: Blizzard's green. Blizzard's Update shows
-- its border again: painted after it.
ActionBars.EQUIP_GREEN = { 0, 1, 0, 0.5 }   -- Blizzard's (ActionButton.lua Update)
-- An equipment set on this slot that you wear now (by its name, or its ID)
function ActionBars.WornSet(slot)
    local api = C_EquipmentSet
    if not (api and api.GetEquipmentSetInfo) then return false end
    local kind, id = GetActionInfo(slot)
    if not (canaccessvalue(kind) and kind == "equipmentset" and canaccessvalue(id) and id) then return false end
    local setID = id
    if type(id) == "string" then setID = api.GetEquipmentSetID and api.GetEquipmentSetID(id) end
    if type(setID) ~= "number" then return false end
    local ok, _, _, _, isEquipped = pcall(api.GetEquipmentSetInfo, setID)
    return ok and isEquipped == true
end
function ActionBars.PaintEquipped(button)
    local db = GetBarConfig()
    local on = db and db.enabled and db.equippedBorder
    local slot = button.action
    local r, g, b
    if on and canaccessvalue(slot) and type(slot) == "number" then
        local worn = C_ActionBar.IsEquippedAction(slot)
        -- an equipment set's button: lit while you wear that set (the game never counts a
        -- set as equipped, only items)
        if not (canaccessvalue(worn) and worn) and ActionBars.WornSet(slot) then r, g, b = 0, 1, 0 end
        if canaccessvalue(worn) and worn then
            local kind, id = GetActionInfo(slot)
            if canaccessvalue(kind) and kind == "item" and canaccessvalue(id) and id then
                local quality = C_Item.GetItemQualityByID(id)
                if quality then r, g, b = C_Item.GetItemQualityColor(quality) end
            end
            if not r then r, g, b = 0, 1, 0 end
        end
    end
    local was = button.FlareUI_EquipPainted
    button.FlareUI_EquipPainted = r and true or nil
    local own = button.FlareUI_Bordered and button.FlareUI_Border
    if own then
        if r then
            own:SetBackdropBorderColor(r, g, b, 1)
            if button.Border then button.Border:Hide() end
        elseif was then
            local c = ns.BORDER_COLOR
            own:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
        end
    elseif button.Border then
        if r then
            button.Border:SetVertexColor(r, g, b, 1)
            button.Border:Show()
        elseif was then
            local e = ActionBars.EQUIP_GREEN
            button.Border:SetVertexColor(e[1], e[2], e[3], e[4])
        end
    end
    ActionBars.PaintEquipGlow(button, r, g, b)
end

-- a soft inner glow in the border's colour, so a worn item reads as worn rather than as one waiting
-- to be put on: a faint additive light over the icon, cut by the icon's own mask so it takes the
-- button's shape with either skin. Made on first use, then only shown, tinted and hidden.
ActionBars.EQUIP_GLOW_ALPHA = 0.3
function ActionBars.PaintEquipGlow(button, r, g, b)
    local glow = button.FlareUI_EquipGlow
    if not r then
        if glow then glow:Hide() end
        return
    end
    if not glow then
        local icon = button.icon or button.Icon
        if not icon then return end
        glow = button:CreateTexture(nil, "ARTWORK", nil, 7)
        glow:SetTexture("Interface\\Buttons\\CheckButtonHilight")
        glow:SetBlendMode("ADD")
        glow:SetAllPoints(icon)
        if button.IconMask then pcall(glow.AddMaskTexture, glow, button.IconMask) end
        button.FlareUI_EquipGlow = glow
    end
    glow:SetVertexColor(r, g, b, ActionBars.EQUIP_GLOW_ALPHA)
    glow:Show()
end
-- (and the items on the bars noted: an item's info arriving repaints only when it is one of them)
ActionBars.barItems = {}
function ActionBars.PaintEquippedAll()
    local items = ActionBars.barItems
    wipe(items)
    for _, button in ipairs(GetAllActionButtons()) do
        -- (one out of sight is painted as it shows)
        if not ActionBars.Dormant(button) then ActionBars.PaintEquipped(button) end
        local slot = button.action
        if canaccessvalue(slot) and type(slot) == "number" then
            local kind, id = GetActionInfo(slot)
            if kind == "item" and canaccessvalue(id) and id then items[id] = true end
        end
    end
end
-- wearing or taking off an item, a slot changing: every button again
do
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    watch:RegisterEvent("ACTIONBAR_SLOT_CHANGED")
    watch:RegisterEvent("GET_ITEM_INFO_RECEIVED")
    -- (a set swapped to, saved or changed: its button lights or goes out)
    watch:RegisterEvent("EQUIPMENT_SETS_CHANGED")
    watch:RegisterEvent("EQUIPMENT_SWAP_FINISHED")
    -- (a stance or page change sends a slot change per button: one pass next frame for the lot)
    local queued = false
    local function PaintQueued()
        queued = false
        ActionBars.PaintEquippedAll()
    end
    watch:SetScript("OnEvent", function(_, event, slot)
        -- (a mouseover macro drawn again: the same thing in the slot, worn or not as before. Asked first, at every
        -- slot event, with any option: Shared.lua's ns.MacroRedraw relies on this listener to see them all)
        if event == "ACTIONBAR_SLOT_CHANGED" and ns.MacroRedraw(slot) then return end
        -- (any item's info arriving: tooltips, bags, loot and chat links send it all the time)
        if event == "GET_ITEM_INFO_RECEIVED" and canaccessvalue(slot) and slot and not ActionBars.barItems[slot] then return end
        local db = GetBarConfig()
        -- (nothing to paint while the border is off: turning it off clears the glows itself, and a burst of
        -- slot changes doesn't walk ~100 buttons for nothing)
        if not (db and db.enabled and db.equippedBorder) then return end
        if queued then return end
        queued = true
        C_Timer.After(0, PaintQueued)
    end)
end

-- Blizzard has just rewritten the tint (and its Update the desaturation): a repeated state paints again
local function ForgetColorState(button)
    local db = GetBarConfig()
    if db and db.colors and db.colors.enableRange then button.FlareUI_ColorState = nil end
end

OnUpdateUsable = function(button, action, isUsable, notEnoughMana)
    local slot = button.action
    if not slot then return end   -- pet bar has its own path; stance buttons keep Blizzard's look
    -- colours off and nothing of ours left to undo: the state is only read once they're back on
    -- (RefreshButtonColor reads it then), so it isn't worked out on every Blizzard update meanwhile
    if not button.FlareUI_ColorState then
        local db = GetBarConfig()
        if not db or not db.colors or not db.colors.enableRange then
            button.FlareUI_UsableSkipped = true
            return
        end
    end
    button.FlareUI_UsableSkipped = nil
    if C_LevelLink.IsActionLocked(slot) then
        button.FlareUI_Usable = "locked"
    else
        if (canaccessvalue(isUsable) and isUsable == nil) or (canaccessvalue(notEnoughMana) and notEnoughMana == nil) then
            isUsable, notEnoughMana = C_ActionBar.IsUsableAction(slot)
        end
        -- an answer the client hides is left to Blizzard's own tint
        if not (canaccessvalue(isUsable) and canaccessvalue(notEnoughMana)) then
            button.FlareUI_ColorState = nil
            return
        end
        button.FlareUI_Usable = isUsable and "normal" or (notEnoughMana and "mana" or "unusable")
    end
    ForgetColorState(button)
    RefreshButtonColor(button)
end

-- Show Spell Rank (actionbars.showSpellRank, off): a spell below the best rank you know shows its rank's number in
-- the top left corner, in the Counts font (the radials' RM.LowRank). The best rank shows nothing.
function ActionBars.PaintRank(button)
    local db = GetBarConfig()
    local rank
    local RM = ns.RadialMenu
    if db and db.enabled and db.showSpellRank and RM and RM.LowRank then
        local slot = button.action
        if canaccessvalue(slot) and type(slot) == "number" then
            local kind, id = GetActionInfo(slot)
            if canaccessvalue(kind) and kind == "spell" and canaccessvalue(id) then rank = RM.LowRank(id) end
        end
    end
    local text = button.FlareUI_Rank
    if not rank then
        if text then text:Hide() end
        return
    end
    if not text then
        text = button:CreateFontString(nil, "OVERLAY", "NumberFontNormal")
        text:SetPoint("TOPLEFT", button, "TOPLEFT", 3, -3)
        button.FlareUI_Rank = text
    end
    local font = db.countFont or {}
    ns.SetFont(text, FontArgs(font))
    ns.ApplyShadow(text, font)
    text:SetText(rank)
    text:Show()
end
function ActionBars.PaintRankAll()
    for _, button in ipairs(GetAllActionButtons()) do ActionBars.PaintRank(button) end
end
-- a rank learned (or the book read for the first time): every button again, once for the lot
do
    local watch, queued = CreateFrame("Frame"), false
    watch:RegisterEvent("SPELLS_CHANGED")
    watch:SetScript("OnEvent", function()
        local db = GetBarConfig()
        if queued or not (db and db.enabled and db.showSpellRank) then return end
        queued = true
        C_Timer.After(0.2, function()
            queued = false
            if ns.RadialMenu and ns.RadialMenu.ForgetRanks then ns.RadialMenu.ForgetRanks() end
            ActionBars.PaintRankAll()
        end)
    end)
end

-- A button's action changed (page, stance, form, a spell dragged in): Blizzard turns range checking
-- on for the new action but doesn't say whether it's in range until it next changes, so the old
-- answer would tint the new spell. Read it now.
ActionBars.activeSlotOf = setmetatable({}, { __mode = "k" })
local function OnUpdateAction(button)
    ActionBars.PaintRank(button)
    local slot = button.action
    -- Active Highlight: a button holding another action now gets a full pass (its short list may be stale)
    if ActionBars.activeSlotOf[button] ~= slot then
        ActionBars.activeSlotOf[button] = slot
        ActionBars.activeAll = true
        if ActionBars.QueueActive then ActionBars.QueueActive() end
    end
    if not (canaccessvalue(slot) and type(slot) == "number") then return end
    -- (an own button: RefreshButtonColor takes the library's own range answer, so none is read here)
    if button.flareBar then return end
    local out = false
    local has = C_ActionBar.HasAction(slot)
    if canaccessvalue(has) and has then
        local r = C_ActionBar.IsActionInRange(slot)
        out = (canaccessvalue(r) and r == false) or false
    end
    if out ~= button.FlareUI_OutOfRange then
        button.FlareUI_OutOfRange = out
        RefreshButtonColor(button)
    end
end

local function OnUpdateRangeIndicator(button, checksRange, inRange)
    if not ActionBars.IsOurs(button) then return end   -- (controller, vehicle and extra buttons keep Blizzard's look)
    if canaccessvalue(checksRange) and canaccessvalue(inRange) then
        button.FlareUI_OutOfRange = (checksRange and not inRange) or false
        RefreshButtonColor(button)
    end
    if button.HotKey then
        local db = GetBarConfig()
        if db and db.hideHotkeys then button.HotKey:Hide() end
    end
end

-- the pet bar has no per-button usable callback: refreshed whole when Blizzard updates it
local function UpdatePetColors()
    local db = GetBarConfig()
    if not db or not db.colors or not db.colors.enableRange then
        for _, button in ipairs(GetButtonsForBarKey("pet")) do RefreshButtonColor(button) end
        return
    end
    -- no pet bar and none on screen (Blizzard's Update has just hidden it, icons blank): nothing to
    -- colour. A pet coming runs Update again (UNIT_PET, PET_BAR_UPDATE) before the bar shows.
    local bar = _G.PetActionBar
    if not PetHasActionBar() and not (bar and bar:IsVisible()) then return end
    for index, button in ipairs(GetButtonsForBarKey("pet")) do
        local _, _, _, _, _, _, spellID, checksRange, inRange = GetPetActionInfo(index)
        local usable, notEnoughMana
        if spellID then
            usable, notEnoughMana = C_Spell.IsSpellUsable(spellID)
        else
            usable = GetPetActionSlotUsable(index)
        end
        if canaccessvalue(usable) and canaccessvalue(notEnoughMana) and canaccessvalue(checksRange) and canaccessvalue(inRange) then
            button.FlareUI_Usable = usable and "normal" or (notEnoughMana and "mana" or "unusable")
            button.FlareUI_OutOfRange = (checksRange and not inRange) or false
            ForgetColorState(button)
            RefreshButtonColor(button)
        end
    end
end

-- one of the bars' own buttons (kept in a set)
function ActionBars.IsOurs(button)
    local set = ActionBars.ourButtons
    if not set then
        set = setmetatable({}, { __mode = "k" })
        for _, own in ipairs(GetAllActionButtons()) do set[own] = true end
        if not next(set) then return true end
        ActionBars.ourButtons = set
    end
    return set[button] or false
end

local function SetupRangeColors()
    if ActionBars.RangeHooked then return end
    ActionBars.RangeHooked = true
    if _G.ActionButton_UpdateRangeIndicator then
        ActionBars:SecureHook("ActionButton_UpdateRangeIndicator", OnUpdateRangeIndicator)
    end
    if _G.PetActionBar then
        ActionBars:SecureHook(_G.PetActionBar, "Update", UpdatePetColors)
    end
end

--------------------------------------------------
-- 8b. COOLDOWNS: DIM ON COOLDOWN, READY BURST
-- A real cooldown (not the global one: ActionBars.IsGlobalLock) is read from isActive, never secret, after
-- each of Blizzard's cooldown updates. Dim on cooldown greys the icon meanwhile; on Fake CM bars the end
-- of one plays the proc alert's opening burst. The game sends no event when a cooldown ends, so the
-- cooldown frame's OnCooldownDone reads it again.
--------------------------------------------------
local fcmButtons = {}        -- button -> on a Fake CM bar (Refresh)
local burstQuietUntil = 0    -- no bursts just after a loading screen: every cooldown is read anew

-- Dim on Cooldown never dims for the global cooldown (or every wand shot would grey the whole bar).
-- isOnGCD alone misses it (Blizzard: only trustworthy inside the cooldown event, and a wand shot's
-- lockout comes as its own short cooldown), so a cooldown of 2 seconds or less, or one that started
-- with the global cooldown, counts as the GCD too. Durations and start times can be secret: then only
-- isOnGCD decides.
ActionBars.GCD_LOCK = 2
function ActionBars.IsGlobalLock(info)
    if info.isOnGCD then return true end
    local duration, start = info.duration, info.startTime
    if not (canaccessvalue(duration) and canaccessvalue(start)) then return false end
    if type(duration) == "number" and duration > 0 and duration <= ActionBars.GCD_LOCK then return true end
    local gcd = ns.GcdInfo()   -- the global cooldown's own spell, read once a frame (Shared.lua)
    if gcd and gcd.isActive and canaccessvalue(gcd.startTime) and gcd.startTime == start then return true end
    return false
end

local function BurstDone(anim) anim:GetParent():Hide() end

local function PlayBurst(button)
    local burst = button.FlareUI_ReadyBurst
    if not burst then
        burst = CreateFrame("Frame", nil, button, "ActionButtonSpellAlertTemplate")
        local w, h = button:GetSize()
        burst:SetSize(w * 1.4, h * 1.4)
        burst:SetPoint("CENTER", button, "CENTER", 0, 0)
        -- the start only: Blizzard's own script would carry on into the endless loop
        burst.ProcStartAnim:SetScript("OnFinished", BurstDone)
        button.FlareUI_ReadyBurst = burst
    end
    burst.ProcStartAnim:Stop()
    burst:Show()
    burst.ProcStartAnim:Play()
end
-- (the Cooldown Manager's Cooldown Flash plays the same burst on its icons: CooldownManager.lua)
ActionBars.PlayBurst = PlayBurst
function ActionBars.BurstQuiet(now) return now < burstQuietUntil end

-- Greys or restores the icon after a change; with the colours painting, they repaint with it. Blizzard's
-- Update clears the desaturation, so a dimmed icon is greyed again on each pass.
local function PaintDim(button)
    local dim = CooldownDims(button)
    local changed = dim ~= (button.FlareUI_Dimmed or false)
    button.FlareUI_Dimmed = dim or nil
    if button.FlareUI_ColorState then
        if changed then
            button.FlareUI_ColorState = nil
            RefreshButtonColor(button)
        end
    elseif (dim or changed) and not C_LevelLink.IsActionLocked(button.action) then
        ActionBars.PaintCooldownGrey(button.icon, dim)
    end
end

-- Fake CM's Show Only When Ready (fcm.onlyReady, off): a Fake CM button on a real
-- cooldown (button.FlareUI_OnCD, the global cooldown left out) is see-through until it is ready again. Only its
-- alpha: secure buttons can't hide or move in a fight, so its place stays. All shown in Setup Mode and Edit
-- Mode, to arrange the bars.
function ActionBars.PaintReady(button)
    local fcm = ns.db and ns.db.profile and ns.db.profile.fcm
    local LEM = ActionBars.LEM or LibStub("FlareEditMode", true)
    ActionBars.LEM = LEM
    local hide = fcmButtons[button] and fcm and fcm.onlyReady and button.FlareUI_OnCD
        and not ActionBars.fcm.unlockMode and not (LEM and LEM.IsInEditMode and LEM:IsInEditMode()) and true or false
    if hide then
        button:SetAlpha(0)
        button.FlareUI_ReadyHidden = true
    elseif button.FlareUI_ReadyHidden then
        button:SetAlpha(button.FlareUI_FadeAlpha or 1)   -- (a bar whose buttons another addon took fades them one by one: Visibility.lua)
        button.FlareUI_ReadyHidden = nil
    end
end
function ActionBars.PaintReadyAll()
    for _, btn in ipairs(GetAllActionButtons()) do ActionBars.PaintReady(btn) end
end

-- The global ActionButton_UpdateCooldown hook also runs for Blizzard's gamepad buttons
-- (Blizzard_GamepadActionBars, all named Gamepad...): FlareUI keeps off them, as fields it writes
-- there would sit on buttons Blizzard's flyout code then runs over (a Lua error from taint)
ActionBars.notOwnCD = setmetatable({}, { __mode = "k" })
local function OwnsButton(button)
    local known = ActionBars.notOwnCD[button]
    if known ~= nil then return not known end
    local name = button.GetName and button:GetName()
    local gamepad = type(name) == "string" and name:find("^Gamepad") ~= nil
    ActionBars.notOwnCD[button] = gamepad
    return not gamepad
end

-- the shortest cooldown that flashes as it ends: longer than a global cooldown, and Flash When Ready's
-- Minimum Cooldown on the bars (the Fake Cooldown Manager's buttons always flash). The span is timed here, from
-- the cooldown seen to its end seen, so it runs a little over: an item in a fight (secret times, and no isOnGCD
-- as spells have) sat through a bear's flat 1.5 s global cooldown and was timed past 1.5 s, flashing every GCD.
-- The same 2 s line as Dim on Cooldown's (ActionBars.GCD_LOCK).
function ActionBars.FlashSpan(button, db)
    if fcmButtons[button] then return ActionBars.GCD_LOCK end
    return math.max(ActionBars.GCD_LOCK, tonumber(db and db.flashMinimum) or 0)
end

-- Back-to-back global cooldowns (still 1 in 5 after the 2 s line): an item's lock runs on through
-- them as one cooldown, long past 2 s, and ends as the last global cooldown ends. The global cooldown's own
-- times can be read in a fight: when each one ends is kept (one read per cooldown event), and a cooldown
-- ending within GCD_END of it is no flash. A real cooldown ending in that same moment loses its flash.
ActionBars.GCD_END = 0.2
function ActionBars.NoteGcd()
    local info = ns.GcdInfo()
    if not info then return end
    local start, duration = info.startTime, info.duration
    if canaccessvalue(start) and canaccessvalue(duration) and type(start) == "number" and type(duration) == "number"
        and duration > 0 then
        ActionBars.gcdEndAt = start + duration
    end
end
function ActionBars.EndsWithGcd(now)
    local gcdEnd = ActionBars.gcdEndAt
    return gcdEnd ~= nil and math.abs(now - gcdEnd) <= ActionBars.GCD_END
end
function ActionBars.WatchGcd()
    if ActionBars.gcdWatch then return end
    ActionBars.gcdWatch = CreateFrame("Frame")
    ActionBars.gcdWatch:RegisterEvent("SPELL_UPDATE_COOLDOWN")
    ActionBars.gcdWatch:SetScript("OnEvent", ActionBars.NoteGcd)
end

-- Blizzard's bars 1-8 while FlareUI's own bars are on: parked out of sight, yet the global cooldown hook
-- still ran on all 96 of them on every cooldown and slot event. The extra, override, vehicle and totem
-- buttons have other names and keep it.
ActionBars.twinCD = setmetatable({}, { __mode = "k" })
-- Our bars are on for the whole session once built, so a parked button stays parked: kept here, the hooks leave it
-- on one lookup (filled at the swap, ActionBarsOwn.lua OB.QuietTwins)
ActionBars.parkedSet = {}
function ActionBars.IsParkedTwin(button)
    if ActionBars.parkedSet[button] then return true end
    local twin = ActionBars.twinCD[button]
    if twin == false or button.flareBar or not ActionBars.OwnBarsOn() then return false end
    if twin == nil then
        local name = button.GetName and button:GetName()
        twin = type(name) == "string" and (name:find("^ActionButton%d+$") or name:find("^MultiBar%w+Button%d+$")) and true or false
        ActionBars.twinCD[button] = twin
    end
    if twin then ActionBars.parkedSet[button] = true end
    return twin
end

local function OnUpdateCooldown(button)
    if ActionBars.parkedSet[button] then return end
    local slot = button.action
    if not (button.icon and OwnsButton(button) and canaccessvalue(slot) and type(slot) == "number") then return end
    if not button.flareBar and ActionBars.IsParkedTwin(button) then return end
    local db = GetBarConfig()
    local watch = db and db.enabled and (fcmButtons[button] or DimsOnCooldown(db) or db.flashReady)
    if not watch and not button.FlareUI_OnCD then return end

    local onCD, id = false, nil
    local has = watch and C_ActionBar.HasAction(slot)
    if canaccessvalue(has) and has then
        -- (an own button in the cooldown pass: the library's read of a moment ago, ActionBarsOwn.lua OB.CooldownInfo)
        local OB = button.flareBar and ns.OwnBars
        local info
        if OB and OB.cdInPass and button.flareCDStamp == OB.cdStamp then
            info = button.flareCDInfo
        else
            info = C_ActionBar.GetActionCooldown(slot)
        end
        onCD = (info and info.isActive and not ActionBars.IsGlobalLock(info)) or false
        -- (a real cooldown keeps the own bars' cooldown pass awake until it ends)
        if onCD and OB then OB.cdLive = true end
        -- the action's ID only tells a cooldown ending from a new action: unarmed and off cooldown, no need
        if onCD or button.FlareUI_OnCD then
            local _, actionID = GetActionInfo(slot)
            id = canaccessvalue(actionID) and actionID or nil
        end
    end
    -- a new action on the button (page, form, a spell dragged in) is no cooldown ending
    local same = id ~= nil and button.FlareUI_CDSlot == slot and button.FlareUI_CDID == id
    button.FlareUI_CDSlot, button.FlareUI_CDID = slot, id
    local armedAt, now = button.FlareUI_OnCD, GetTime()
    if onCD then
        if not (armedAt and same) then button.FlareUI_OnCD = now end
    elseif armedAt then
        button.FlareUI_OnCD = nil
        -- (Flash When Ready, off: the same burst on every bar's buttons)
        if same and (fcmButtons[button] or db.flashReady) and now - armedAt >= ActionBars.FlashSpan(button, db) and now >= burstQuietUntil
            and not ActionBars.EndsWithGcd(now) then
            PlayBurst(button)
        end
    end
    PaintDim(button)
    ActionBars.PaintReady(button)
end

ActionBars.OnUpdateCooldown = OnUpdateCooldown   -- (the global hook's handler, for the tests)
-- is any of the dim, Flash When Ready or a Fake Cooldown Manager bar on? (the own bars' pass asks once, not per button)
function ActionBars.CooldownWatched()
    local db = GetBarConfig()
    return (db and db.enabled and (next(fcmButtons) ~= nil or DimsOnCooldown(db) or db.flashReady)) and true or false
end
ActionBars.UpdateHotkeyText = UpdateHotkeyText

-- A Blizzard button with FlareUI's hooks shows (its bar switched on, a slot filled): what the hooks skipped while it
-- was out of sight (the Live wrapper in ActionBars:Init) is painted now
function ActionBars.RepaintShown(button)
    if ActionBars.parkedSet[button] or ActionBars.IsParkedTwin(button) then return end
    if button.UpdateHotkeys then UpdateHotkeyText(button) end
    if button.UpdateAction then OnUpdateAction(button) end
    if button.UpdateUsable then OnUpdateUsable(button) end
    if button.Update then ActionBars.PaintEquipped(button) end
    ActionBars.ShownAgain()
end

-- the cooldown frame reaches its end a moment before the client may report it over
local function OnCooldownDone(cooldown)
    local button = cooldown:GetParent()
    OnUpdateCooldown(button)
    if button.FlareUI_OnCD then
        local later = button.FlareUI_CDLater
        if not later then
            later = function() OnUpdateCooldown(button) end
            button.FlareUI_CDLater = later
        end
        C_Timer.After(0.1, later)
    end
end

local function SetupCooldowns()
    if ActionBars.CooldownHooked then return end
    ActionBars.CooldownHooked = true
    ActionBars.WatchGcd()
    -- (a plain hook: it runs for every Blizzard button on each cooldown event; parked ones leave on its first line)
    if _G.ActionButton_UpdateCooldown then
        hooksecurefunc("ActionButton_UpdateCooldown", OnUpdateCooldown)
    end
    for _, btn in ipairs(GetAllActionButtons()) do
        if btn.cooldown and btn.action then btn.cooldown:HookScript("OnCooldownDone", OnCooldownDone) end
    end
    -- Show Only When Ready: every button shows in Edit Mode, and the cooldowns hide them again after
    local LEM = LibStub("FlareEditMode")
    if LEM and LEM.RegisterCallback then
        LEM:RegisterCallback("enter", ActionBars.PaintReadyAll)
        LEM:RegisterCallback("exit", ActionBars.PaintReadyAll)
    end
end

--------------------------------------------------
-- 9. ZONE ABILITY BUTTONS
--------------------------------------------------
local function StyleZoneAbilityButtonFonts(container)
    local db = GetBarConfig()
    local font = db and db.countFont
    if not (container and font) then return end
    for _, button in ipairs({ container:GetChildren() }) do
        local count = button:IsObjectType("Button") and button.Count
        if count then
            ns.SetFont(count, FontArgs(font))
            ns.ApplyShadow(count, font)
        end
    end
end

--------------------------------------------------
-- 10. FAKE COOLDOWN MANAGER (FCM) API
--------------------------------------------------
local function ApplyClickthroughToBar(key, enabled)
    -- a drop in combat leaves the bars clickable: the refresh after combat locks them again
    if InCombatLockdown() then
        ActionBars._pendingRefresh = true
        return false
    end
    for _, btn in ipairs(GetButtonsForBarKey(key)) do
        -- (FlareUI's own buttons keep their empty-slot rule: an empty slot takes no click, ActionBarsOwn.lua)
        if btn.flareSetClickThrough then btn:flareSetClickThrough(enabled) else btn:EnableMouse(not enabled) end
    end
    return true
end

local function ForEachFCMBar(fn)
    local fcm = ns.db.profile.fcm
    if not (fcm and ns.FCMActive()) then return end
    for i = 1, 8 do
        local barConfig = fcm.bars["bar" .. i]
        if barConfig and barConfig.enabled then fn("bar" .. i) end
    end
end

-- dragging something shows every faded bar and makes the FCM bars clickable (CURSOR_CHANGED)
local function OnCursorChanged()
    local isDragging = GetCursorInfo() ~= nil
    if isDragging == ActionBars.fcm.wasDragging then return end

    if isDragging then
        ActionBars.fcm.wasDragging = true
        ForEachFCMBar(function(key) ApplyClickthroughToBar(key, false) end)
        -- Visibility shows the bars while wasDragging (a check, not a rebuild: drags come in bursts)
        if ns.Visibility then ns.Visibility:Wake() end
    else
        ActionBars.fcm.wasDragging = false
        -- click-through again after a moment, unless Setup Mode is on
        ActionBars:ScheduleTimer(function()
            if ActionBars.fcm.wasDragging or ActionBars.fcm.unlockMode then return end
            ForEachFCMBar(function(key) ApplyClickthroughToBar(key, true) end)
            if ns.Visibility then ns.Visibility:Wake() end
        end, 0.2)
    end
end

-- Fake CM Setup Mode (session only): the FCM bars take clicks and show
function ns.ToggleFCMSetupMode()
    if InCombatLockdown() then
        ns.Print(L["Setup Mode can't change in combat."], true)
        return
    end
    -- never with the module off (it must leave Blizzard's buttons alone) or no bar picked
    local db = GetBarConfig()
    if not (db and db.enabled and ns.FCMActive()) then return end
    local on = not ActionBars.fcm.unlockMode
    ActionBars:SetFCM_UnlockMode(on)
    ns.Print((on and L["Fake Cooldown Manager Setup Mode on."] or L["Fake Cooldown Manager Setup Mode off."]))
end

function ActionBars:SetFCM_UnlockMode(enabled)
    if InCombatLockdown() then return false end
    self.fcm.unlockMode = enabled
    self:ApplyClickthrough(not enabled)
    ActionBars.PaintReadyAll()   -- (Setup Mode shows every button)
    if ns.Visibility then ns.Visibility:Refresh() end
    return true
end

function ActionBars:ApplyClickthrough(enabled)
    if InCombatLockdown() then return false end

    local db = GetBarConfig()
    if not db or not ns.db.profile.fcm then return false end

    ForEachFCMBar(function(key) ApplyClickthroughToBar(key, enabled) end)
    return true
end

function ActionBars:StartDragDetection()
    if not ns.db.profile.fcm then return false end
    if not self.fcm.dragWatching then
        self.fcm.dragWatching = true
        self:RegisterEvent("CURSOR_CHANGED", OnCursorChanged)
    end
    return true
end

--------------------------------------------------
-- 11. UPDATE SPELL RANKS
-- A newly learned rank replaces the best rank known below it on every bar; lower ranks placed on
-- purpose stay. Out of combat, with nothing on the cursor.
--------------------------------------------------
local MAX_ACTION_SLOT = 180
-- every slot the bars store an action in: the game's own, then the controller bars' (as the radial menu walks them)
function ActionBars.EachActionSlot(callback)
    for slot = 1, MAX_ACTION_SLOT do callback(slot) end
    local ui = _G.C_GamepadUI
    if not (ui and ui.GetFirstGamepadActionStorageSlotIndex and ui.IsValidGamepadActionStorageSlotIndex) then return end
    local slot = ui.GetFirstGamepadActionStorageSlotIndex()
    while slot and ui.IsValidGamepadActionStorageSlotIndex(slot) do
        if slot > MAX_ACTION_SLOT then callback(slot) end
        slot = slot + 1
    end
end
local pendingRanks = {}

local function RankOf(spellID)
    local subtext = C_Spell.GetSpellSubtext(spellID)
    return type(subtext) == "string" and tonumber(subtext:match("(%d+)")) or nil
end

-- The ranks the character knows of the spells just learned: name -> { rank -> spellID }. Low ranks
-- are spellbook items too (Blizzard's book only hides them); future spells aren't known yet.
-- learned = true reads every ranked spell in the book.
local function KnownRanks(learned)
    local known = {}
    local bank = Enum.SpellBookSpellBank.Player
    for line = 1, C_SpellBook.GetNumSpellBookSkillLines() do
        local lineInfo = C_SpellBook.GetSpellBookSkillLineInfo(line)
        -- another specialization's line holds spells the character can't cast now
        local count = (lineInfo and not lineInfo.offSpecID) and lineInfo.numSpellBookItems or 0
        for offset = 1, count do
            local info = C_SpellBook.GetSpellBookItemInfo(lineInfo.itemIndexOffset + offset, bank)
            local spellID = info and info.spellID
            local name = spellID and C_Spell.GetSpellName(spellID)
            if name and (learned == true or learned[name]) and C_SpellBook.IsSpellKnown(spellID, Enum.SpellBookSpellBank.Player) then
                local rank = RankOf(spellID)
                if rank then
                    known[name] = known[name] or {}
                    known[name][rank] = spellID
                end
            end
        end
    end
    return known
end

-- The rank a slot moves to: step up through the new ranks in order, while the slot holds the best
-- rank known below each one. A lower rank with a better one above it was put there on purpose.
local function TargetRank(rank, newRanks, known)
    -- the book should hold the slot's own rank; if not, only the rank just below counts
    local trusted = known[rank] ~= nil
    for _, newRank in ipairs(newRanks) do
        if newRank > rank then
            local below = newRank - 1
            if trusted then
                while below > rank and not known[below] do below = below - 1 end
            end
            if below == rank then rank = newRank end
        end
    end
    return rank
end

-- The top rank of each spell the character has had its bars brought up to: name -> rank, per character
local function TopRanks()
    local char = ns.CharDB()
    char.topRanks = char.topRanks or {}
    return char.topRanks
end

local FlushRanks
local cursorWait = CreateFrame("Frame")
cursorWait:SetScript("OnEvent", function(self)
    if GetCursorInfo() then return end
    self:UnregisterEvent("CURSOR_CHANGED")
    FlushRanks()
end)

local retried = {}   -- spellID -> true: a rank whose text wasn't loaded yet gets one more try
function FlushRanks()
    if InCombatLockdown() then return end   -- OnCombatEnd tries again
    -- with something on the cursor, wait until it's put down
    if GetCursorInfo() then cursorWait:RegisterEvent("CURSOR_CHANGED") return end
    -- slot moves a fight or the cursor stopped carry on first
    ActionBars.PlaceRanks()
    -- Train All teaches several ranks in a row, in any order: all of a spell's go together
    local learned, again = {}, {}
    for _, spellID in ipairs(pendingRanks) do
        local name, rank = C_Spell.GetSpellName(spellID), RankOf(spellID)
        if name and rank then
            learned[name] = learned[name] or {}
            learned[name][rank] = spellID
        elseif not retried[spellID] then
            retried[spellID] = true
            again[#again + 1] = spellID
        end
    end
    wipe(pendingRanks)
    if #again > 0 then
        for _, spellID in ipairs(again) do pendingRanks[#pendingRanks + 1] = spellID end
        C_Timer.After(1, FlushRanks)
    end
    if not next(learned) then return end

    -- remembered, so the next catch-up scan doesn't take these ranks for new ones
    local tops = TopRanks()
    for name, ranks in pairs(learned) do
        for rank in pairs(ranks) do
            if rank > (tops[name] or 0) then tops[name] = rank end
        end
    end

    local known = KnownRanks(learned)
    local ordered = {}
    for name, ranks in pairs(learned) do
        known[name] = known[name] or {}
        local list = {}
        for rank, spellID in pairs(ranks) do
            known[name][rank] = spellID
            list[#list + 1] = rank
        end
        table.sort(list)
        ordered[name] = list
    end

    local moves = ActionBars.rankMoves
    ActionBars.EachActionSlot(function(slot)
        local kind, id = GetActionInfo(slot)
        local name = kind == "spell" and id and C_Spell.GetSpellName(id)
        local rank = name and ordered[name] and RankOf(id)
        if rank then
            local target = TargetRank(rank, ordered[name], known[name])
            if target ~= rank then moves[#moves + 1] = { slot, known[name][target], id } end
        end
    end)
    ActionBars.PlaceRanks()
end

-- Planned slot moves, placed all in one go. A fight or a full cursor
-- stops them; OnCombatEnd and the cursor wait (FlushRanks) carry on, before anything new is planned, so a
-- rank learned meanwhile is planned from the slot as it now is. rankMoves: { slot, new spell, old spell }
ActionBars.rankMoves = {}
function ActionBars.PlaceRanks()
    local moves = ActionBars.rankMoves
    local db = GetBarConfig()
    if not (db and db.enabled and db.autoRanks) then wipe(moves) return end   -- turned off meanwhile
    if #moves == 0 or InCombatLockdown() then return end
    if GetCursorInfo() then cursorWait:RegisterEvent("CURSOR_CHANGED") return end
    while #moves > 0 do
        local move = table.remove(moves, 1)
        -- still the rank it was planned from (the player may have changed the slot since)
        local kind, id = GetActionInfo(move[1])
        if kind == "spell" and id == move[3] then
            C_Spell.PickupSpell(move[2])
            -- with nothing picked up, placing would only empty the slot
            if GetCursorInfo() == "spell" then PlaceAction(move[1]) end
            ClearCursor()
        end
    end
end

-- a level-up or Train All teaches many ranks at once: one flush for the lot, not one each
function ActionBars:OnSpellLearned(_, spellID)
    local db = GetBarConfig()
    if not (db and db.enabled and db.autoRanks and spellID) then return end
    pendingRanks[#pendingRanks + 1] = spellID
    if ActionBars.ranksQueued then return end
    ActionBars.ranksQueued = true
    C_Timer.After(0.2, function()
        ActionBars.ranksQueued = nil
        FlushRanks()
    end)
end

-- Catch-up, at login and when the option is turned on: every rank above the top one the bars were
-- last brought up to counts as new, so ranks learned while the option was off move up too. A
-- character never scanned before has all its ranks moved up once.
function ActionBars:CatchUpRanks()
    local db = GetBarConfig()
    if not (db and db.enabled and db.autoRanks) then return end
    local tops = TopRanks()
    -- (once per character: the controller bars were left out until now, so every rank counts as new)
    local char = ns.CharDB()
    local all = _G.C_GamepadUI and not char.padRanksDone
    if all then char.padRanksDone = true end
    for name, ranks in pairs(KnownRanks(true)) do
        local top = all and 0 or tops[name] or 0
        for rank, spellID in pairs(ranks) do
            if rank > top then pendingRanks[#pendingRanks + 1] = spellID end
        end
    end
    if #pendingRanks > 0 or #ActionBars.rankMoves > 0 then FlushRanks() end
end

-- PET SPELLS (a warlock's Torment stayed rank 1 on the bars after the grimoire). The
-- pet's ranks are in the pet's own book, which teaches them with no LEARNED_SPELL_IN_SKILL_LINE: so
-- whenever the pet's book may have changed (a new pet, SPELLS_CHANGED), its ranks above the top one
-- the bars were brought up to (kept per character as "pet:<name>") move the slots up, by the same
-- rule as the player's. Out of combat, with nothing on the cursor.
ActionBars.PetRanks = { wait = CreateFrame("Frame") }
function ActionBars.PetRanks.Known()
    local known, bank = {}, Enum.SpellBookSpellBank.Pet
    local count = C_SpellBook.HasPetSpells and C_SpellBook.HasPetSpells() or 0
    for index = 1, count or 0 do
        local info = C_SpellBook.GetSpellBookItemInfo(index, bank)
        local spellID = info and (info.spellID or info.actionID)
        local name = spellID and C_Spell.GetSpellName(spellID)
        local rank = name and RankOf(spellID)
        if rank then
            known[name] = known[name] or {}
            known[name][rank] = index
        end
    end
    return known
end
function ActionBars.PetRanks.Scan()
    local P = ActionBars.PetRanks
    P.queued = false
    local db = GetBarConfig()
    if not (db and db.enabled and db.autoRanks) then return end
    if InCombatLockdown() then P.wait:RegisterEvent("PLAYER_REGEN_ENABLED") return end
    if GetCursorInfo() then P.wait:RegisterEvent("CURSOR_CHANGED") return end
    local tops, ordered = TopRanks(), {}
    for name, ranks in pairs(P.Known()) do
        local top, list = tops["pet:" .. name] or 0, {}
        for rank in pairs(ranks) do
            if rank > top then list[#list + 1] = rank end
        end
        if #list > 0 then
            table.sort(list)
            ordered[name] = { list = list, ranks = ranks }
            tops["pet:" .. name] = list[#list]
        end
    end
    if not next(ordered) then return end
    ActionBars.EachActionSlot(function(slot)
        local kind, id = GetActionInfo(slot)
        local name = kind == "spell" and id and C_Spell.GetSpellName(id)
        local entry = name and ordered[name]
        local rank = entry and RankOf(id)
        if rank then
            local target = TargetRank(rank, entry.list, entry.ranks)
            if target ~= rank and entry.ranks[target] then
                C_SpellBook.PickupSpellBookItem(entry.ranks[target], Enum.SpellBookSpellBank.Pet)
                if GetCursorInfo() then PlaceAction(slot) end
                ClearCursor()
            end
        end
    end)
end
function ActionBars.PetRanks.Soon()
    local P = ActionBars.PetRanks
    if P.queued then return end
    P.queued = true
    C_Timer.After(0.5, P.Scan)
end
ActionBars.PetRanks.wait:SetScript("OnEvent", function(self, event)
    if event == "CURSOR_CHANGED" and GetCursorInfo() then return end
    self:UnregisterEvent(event)
    ActionBars.PetRanks.Soon()
end)
do
    local watch = CreateFrame("Frame")
    watch:RegisterEvent("SPELLS_CHANGED")
    watch:RegisterUnitEvent("UNIT_PET", "player")
    -- (spells change often: no scan is queued while Update Spell Ranks is off, Scan would only return)
    watch:SetScript("OnEvent", function()
        local db = GetBarConfig()
        if db and db.enabled and db.autoRanks then ActionBars.PetRanks.Soon() end
    end)
end

-- the book is complete at the first SPELLS_CHANGED after login; a moment later the rank texts are too
local rankScan = CreateFrame("Frame")
rankScan:RegisterEvent("SPELLS_CHANGED")
rankScan:SetScript("OnEvent", function(self)
    self:UnregisterEvent("SPELLS_CHANGED")
    C_Timer.After(3, function() ActionBars:CatchUpRanks() end)
end)

--------------------------------------------------
-- 12. CLASS PAGING
-- A secure state driver sets "actionpage" on bar 1's buttons, which Blizzard's buttons read before their
-- bar's page; works in combat. Everything else on the bars is Blizzard's own paging.
-- Rogues and druids: Stealth and Prowl set no bonus bar of their own on Forever (GetBonusBarIndex
-- stays 0), so bar 1 doesn't page for them unless we do it. Warriors: stances do page bar 1; the toggle holds it on page 1, only while Blizzard
-- would swap it, so page keys and vehicle, override or temporary shapeshift bars stay Blizzard's.
--------------------------------------------------
local CLASS_PAGING = {
    -- Keep Page 1 in Stealth: Forever pages bar 1 in Stealth itself, so the toggle holds page 1 while
    -- the game would swap it. Only
    -- while bar 1 shows page 1: Shift+number (or the page keys) still turn pages. [stealth] is
    -- Shadowmeld too; a rogue's stealth page is bonus bar 1 (held too, should it outlast Stealth).
    ROGUE = { key = "keepStealthPage", driver = "[possessbar][overridebar][vehicleui] default; [actionbar:1,stealth] 1; [actionbar:1,bonusbar:1] 1; default" },
    -- Druids: Prowl keeps Cat Form's page (7, Blizzard's), Shadowmeld in caster form page 1.
    -- offDriver: Forever doesn't page Prowl (rogues' Stealth does), so with the toggle off FlareUI
    -- pages it itself: Prowl turns bar 1 to the prowl page (8, bonus bar 2), only from page 1 (page
    -- keys still turn pages). bonusbar:2 held too, should the game's own prowl page come before or
    -- outlast the stealth
    DRUID = { key = "keepStealthPage", driver = "[possessbar][overridebar][vehicleui] default; [actionbar:1,bonusbar:2] 7; [actionbar:1,stealth,form] 7; [actionbar:1,stealth] 1; default",
              offDriver = "[possessbar][overridebar][vehicleui] default; [actionbar:1,stealth,form] 8; default",
              -- Keep Page 1 On Shapeshift (keepFormPage): Cat (bonus bar 1) and Bear (3) stay on
              -- page 1. With In Stealth too, Prowl stays there as well; without it Prowl still turns to
              -- the prowl page (8)
              formKey = "keepFormPage",
              formDriver = "[possessbar][overridebar][vehicleui] default; [actionbar:1,stealth,form] 8; [actionbar:1,bonusbar:1/3] 1; default",
              bothDriver = "[possessbar][overridebar][vehicleui] default; [actionbar:1,bonusbar:1/2/3] 1; [actionbar:1,stealth] 1; default" },
    WARRIOR = { key = "noStancePaging", driver = "[possessbar][overridebar][vehicleui][shapeshift] default; [actionbar:1,bonusbar:1/2/3] 1; default" },
}
-- Druids: a powershift (casting the form you are in) drops the form and takes it back, and Forever then
-- reports the form but not its bonus bar until the next real form change, so bar 1 stays on the caster page
-- (Blizzard's own bar too) and looks the same in every form. FlareUI's own clauses page by the form
-- itself: [form:N] by the form's place on the
-- stance bar, Cat only out of Prowl (the prowl clause before it keeps that page). Only Cat (bonus bar 1,
-- page 7) and Bear / Dire Bear (3, page 9) have a bonus bar on Forever. With Keep Page 1 On Shapeshift
-- both hold page 1, as the bonus bar clauses do.
ActionBars.DRUID_FORMS = { [768] = "cat", [5487] = "bear", [9634] = "bear" }
ActionBars.DRUID_FORM_PAGE = { cat = 7, bear = 9 }
function ActionBars.DruidFormClauses(keepFormPage)
    local out = {}
    for i = 1, (GetNumShapeshiftForms and GetNumShapeshiftForms() or 0) do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        local form = canaccessvalue(spellID) and ActionBars.DRUID_FORMS[spellID]
        if form then
            local page = keepFormPage and 1 or ActionBars.DRUID_FORM_PAGE[form]
            out[#out + 1] = (form == "cat" and "[actionbar:1,form:%d,nostealth] %d" or "[actionbar:1,form:%d] %d"):format(i, page)
        end
    end
    return table.concat(out, "; ")
end
-- the driver with the form clauses put in just before its last "default"
function ActionBars.WithDruidForms(driver, keepFormPage)
    local clauses = ActionBars.DruidFormClauses(keepFormPage)
    if clauses == "" or type(driver) ~= "string" then return driver end
    return (driver:gsub("default$", clauses .. "; default"))
end
local PAGE_SNIPPET = [[
    local page = newstate ~= "default" and tonumber(newstate) or nil
    for i = 1, 12 do
        local button = self:GetFrameRef("b" .. i)
        if button then button:SetAttribute("actionpage", page) end
    end
]]
local classPager

-- the class's paging driver for the toggles that are on, or nil
function ActionBars.ClassPagingDriver()
    local db = GetBarConfig()
    if not db then return nil end
    local _, class = UnitClass("player")
    local paging = CLASS_PAGING[class]
    if not paging then return nil end
    local on = db.enabled and db[paging.key]
    -- a class whose default is paged by FlareUI too (druids' Prowl): the pager runs either way
    local driver = on and paging.driver or (db.enabled and paging.offDriver) or nil
    if paging.formKey and db.enabled and db[paging.formKey] then
        driver = on and paging.bothDriver or paging.formDriver
    end
    if class == "DRUID" and driver then driver = ActionBars.WithDruidForms(driver, paging.formKey and db[paging.formKey]) end
    return driver
end

-- out of combat (secure frames)
local function ApplyClassPaging()
    if InCombatLockdown() then
        ActionBars._pendingRefresh = true
        return
    end
    local db = GetBarConfig()
    if not db then return end
    -- an older single bar choice, carried over once: none turned Stealth paging off; none or another
    -- bar held stances
    if db.autoPagingBar ~= nil then
        if db.autoPagingBar == 0 then db.stealthPaging = false end
        if db.autoPagingBar ~= 1 then db.noStancePaging = true end
        db.autoPagingBar = nil
    end
    -- the older Auto Paging for Stealth, saved off (bar 1 stayed put in stealth), becomes Keep Page 1
    -- in Stealth on, as the game pages it
    if db.stealthPaging ~= nil then
        if db.stealthPaging == false then db.keepStealthPage = true end
        db.stealthPaging = nil
    end
    -- FlareUI's own bars page bar 1 themselves (ActionBarsPaging.lua OB.ApplyPaging)
    if ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() then
        -- (not twice in one frame: the first swap pages, then its layout's Refresh came here, 8 bars x 12 secure
        -- runs again)
        if ns.OwnBars.swapped and ns.OwnBars.pagedAt ~= GetTime() then ns.OwnBars.ApplyPaging() end
        return
    end
    local driver = ActionBars.ClassPagingDriver()
    if driver and not classPager then
        classPager = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
        for n, button in ipairs(GetButtonsForBarKey("bar1")) do classPager:SetFrameRef("b" .. n, button) end
        classPager:SetAttribute("_onstate-page", PAGE_SNIPPET)
    end
    if not classPager then return end
    -- emptied first, so the state is written to the buttons even when it didn't change: one that another
    -- addon had written over never came back
    classPager:SetAttribute("state-page", nil)
    -- off again: "default" hands the buttons back to their bar's own page
    RegisterStateDriver(classPager, "page", driver or "default")
    if driver and not ActionBars.pageCheck then
        ActionBars.pageCheck = CreateFrame("Frame")
        ActionBars.pageCheck:RegisterEvent("UPDATE_STEALTH")
        ActionBars.pageCheck:SetScript("OnEvent", function() C_Timer.After(0.3, ActionBars.CheckClassPage) end)
    end
end

-- a druid's forms change (one learnt, the stance bar filled in after login): the form clauses again
ActionBars.formWatch = CreateFrame("Frame")
ActionBars.formWatch:RegisterEvent("UPDATE_SHAPESHIFT_FORMS")
ActionBars.formWatch:RegisterEvent("SPELLS_CHANGED")
ActionBars.formWatch:SetScript("OnEvent", function(_, event)
    local _, class = UnitClass("player")
    local own = ns.OwnBars and ns.OwnBars.swapped
    -- (a priest's Shadowform isn't on the stance bar: learning it only changes the spells)
    if event == "SPELLS_CHANGED" then
        if class ~= "PRIEST" or not own then return end
    elseif class ~= "DRUID" or not (classPager or own) then
        return
    end
    local want
    if own then
        want = ns.OwnBars.FormsKey()   -- (they page Moonkin, Travel and Aquatic Form too)
    else
        local db = GetBarConfig()
        want = db and ActionBars.WithDruidForms("default", db[CLASS_PAGING.DRUID.formKey]) or "default"
    end
    -- (only when the clauses differ: this event comes often)
    if ActionBars.formClausesSeen ~= want then
        ActionBars.formClausesSeen = want
        ApplyClassPaging()
    end
end)

-- a moment after entering or leaving Stealth: the buttons on the page FlareUI holds, if it holds one
function ActionBars.CheckClassPage()
    local page = classPager and tonumber(classPager:GetAttribute("state-page"))
    if not page or InCombatLockdown() then return end
    for _, button in ipairs(GetButtonsForBarKey("bar1")) do
        if button:GetAttribute("actionpage") ~= page then
            ApplyClassPaging()
            return
        end
    end
end

-- The spellbook's "not on your bars" glow: in a stance Blizzard counts the stance's page as bar 1 and
-- page 1 as hidden. While Keep Bar 1 in Stances holds page 1 it's the other way round, so a spell put
-- on bar 1 would keep glowing and one left on the hidden stance page wouldn't. The same for a rogue's
-- Keep Page 1 in Stealth: Stealth's page is a bonus bar too. Druids are left out: Prowl holds Cat Form's page, the one Blizzard counts already. After
-- Blizzard's own answer each spell's glow is put right; Blizzard's functions are left alone (taint).
do
    local NOT_MISSING = 1
    -- the warrior or rogue toggle holding page 1 right now: the driver's own conditions
    local HOLDS_PAGE_ONE = { WARRIOR = "noStancePaging", ROGUE = "keepStealthPage" }
    local function HoldingPageOne()
        -- FlareUI's own bar 1 (its pages set in Edit Mode, any class): page 1 shown while the game has a bonus bar
        if ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() then
            if not (ns.OwnBars.MainShownPage and ns.OwnBars.MainShownPage() == 1) then return false end
            if not C_ActionBar.HasBonusActionBar() or GetActionBarPage() ~= 1 then return false end
            return not (C_ActionBar.HasOverrideActionBar() or C_ActionBar.HasVehicleActionBar()
                or C_ActionBar.HasTempShapeshiftActionBar() or (HasPossessBar and HasPossessBar()))
        end
        if not classPager then return false end
        local db = GetBarConfig()
        local _, class = UnitClass("player")
        local key = HOLDS_PAGE_ONE[class]
        if not (db and db.enabled and key and db[key]) then return false end
        if not C_ActionBar.HasBonusActionBar() or GetActionBarPage() ~= 1 then return false end
        return not (C_ActionBar.HasOverrideActionBar() or C_ActionBar.HasVehicleActionBar()
            or C_ActionBar.HasTempShapeshiftActionBar() or (HasPossessBar and HasPossessBar()))
    end
    -- on a bar you can see: page 1, or a shown extra bar (never the hidden stance page)
    local function OnShownBar(slots)
        for _, slot in ipairs(slots) do
            local page = math.floor((slot - 1) / 12) + 1
            if page == 1 then return true end
            local bar = MultiActionBar_GetBarForPage and MultiActionBar_GetBarForPage(page)
            if bar and bar:IsShown() then return true end
        end
        return false
    end
    local function FixGlow(item)
        if not (item.HasValidData and item:HasValidData() and item:IsShown()) then return end
        local anim = item.Button and item.Button.ActionBarHighlight and item.Button.ActionBarHighlight.Anim
        local info = item.spellBookItemInfo
        local spellID = info and (info.spellID or info.actionID)
        if not (anim and spellID and item.elementData and item.elementData.showActionBarStatus) then return end
        if item.spellGrabbed or item.inClickBindMode or not HoldingPageOne() then return end
        if C_Spell.IsSpellPassive(spellID) then return end
        local slots = C_ActionBar.FindSpellActionButtons(spellID, Enum.ActionBarSet.Mkb)
        if not slots then return end          -- on no bar: Blizzard's answer stands (stance buttons too)
        local missing = not OnShownBar(slots) and C_ActionBar.IsHighestSpellRank(spellID)
        if missing then
            if item.actionBarStatus == NOT_MISSING then item:UpdateSynchronizedAnimState(anim, true) end
        elseif anim:IsPlaying() then
            anim:Stop()
        end
    end
    EventUtil.ContinueOnAddOnLoaded("Blizzard_PlayerSpells", function()
        if SpellBookItemMixin and SpellBookItemMixin.UpdateActionBarAnim then
            hooksecurefunc(SpellBookItemMixin, "UpdateActionBarAnim", FixGlow)
        end
    end)
end

--------------------------------------------------
-- 13. PUBLIC API
--------------------------------------------------

-- switching the option off restores Blizzard's default once, then leaves the CVar to the player. The
-- mark is saved: the option or the whole module can go off across a reload (profile switch, module
-- switch), so this also runs at login with the module off.
local function UpdateAutoPushSpells(db)
    local global = ns.db.global
    if db and db.enabled and db.stopAutoAddSpells then
        -- written only when it differs (Refresh runs on every loading screen)
        if C_CVar.GetCVar("AutoPushSpellToActionBar") ~= "0" then C_CVar.SetCVar("AutoPushSpellToActionBar", "0") end
        global.autoPushSet = true
    elseif global.autoPushSet then
        C_CVar.SetCVar("AutoPushSpellToActionBar", "1")
        global.autoPushSet = nil
    end
    ActionBars.autoPushSet = global.autoPushSet
end

local autoPushLoader = CreateFrame("Frame")
autoPushLoader:RegisterEvent("PLAYER_LOGIN")
autoPushLoader:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    if not ns.db then return end
    -- (a Blizzard setting: once the game has loaded its own)
    ns.AfterSettingsLoaded(function() UpdateAutoPushSpells(GetBarConfig()) end)
    -- Reset wipes db.global too, the mark with it: undone now, from the copy kept above
    ns.db.RegisterCallback(ActionBars, "OnDatabaseReset", function()
        if ActionBars.autoPushSet then
            C_CVar.SetCVar("AutoPushSpellToActionBar", "1")
            ActionBars.autoPushSet = nil
        end
    end)
end)

function ActionBars:Refresh(event, zoning)
    if event == "PLAYER_ENTERING_WORLD" then burstQuietUntil = GetTime() + 3 end
    if InCombatLockdown() then
        self._pendingRefresh = true
        return
    end
    -- (a /reload: the loading screen ends in the very frame the bars started in, which refreshed them all;
    -- a second pass is ~60 ms for nothing. Zoning has no start in that frame and refreshes.)
    if event == "PLAYER_ENTERING_WORLD" and self._refreshedAt == GetTime() then return end
    self._pendingRefresh = nil
    local db = GetBarConfig()
    if not db or not db.enabled then return end
    self._refreshedAt = GetTime()

    UpdateAutoPushSpells(db)
    ApplyClassPaging()
    if ActionBars.ApplyTotemScale then ActionBars.ApplyTotemScale() end   -- a profile's totem bar Size
    ActionBars.ApplyMenuBags()
    -- (a loading screen between zones changes no setting: the art and borders stand, their hooks keep them after
    -- Blizzard's own redraws: ~23 ms saved a zone change)
    if not (event == "PLAYER_ENTERING_WORLD" and zoning == true) then
        UpdateButtonArtAll()
        UpdateBordersAll()
    end
    -- (after the borders: a fresh skin starts in the plain colour, and one taken off leaves Blizzard's to show)
    if ActionBars.PaintEquippedAll then ActionBars.PaintEquippedAll() end
    UpdateActiveAll()
    if ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() then
        ActionBars.OwnButtonColors()
        ActionBars.WatchOwnCooldowns()
        ns.OwnBars.painted = true   -- (their first swap needs no second pass: OwnBars LayoutAll)
    end
    ActionBars.SetupPetAutoCast()
    SetupRangeColors()
    SetupCooldowns()
    wipe(fcmButtons)
    ForEachFCMBar(function(key)
        for _, btn in ipairs(GetButtonsForBarKey(key)) do fcmButtons[btn] = true end
    end)
    ActionBars.PaintReadyAll()   -- (Show Only When Ready, or a bar no longer Fake CM's)

    if _G.ExtraActionButton1 then UpdateButtonText(_G.ExtraActionButton1) end
    if _G.ZoneAbilityFrame and _G.ZoneAbilityFrame.SpellButtonContainer then
        StyleZoneAbilityButtonFonts(_G.ZoneAbilityFrame.SpellButtonContainer)
    end

    local buttons = GetAllActionButtons()
    for _, btn in ipairs(buttons) do
        ActionBars.FitButtonScale(btn)
        UpdateButtonText(btn)
        ActionBars.PaintRank(btn)
        -- one-off repaint; the hooks keep it current
        OnUpdateUsable(btn)
        OnUpdateCooldown(btn)
    end
    UpdatePetColors()
    if ns.ProcGlow then ns.ProcGlow:Refresh() end

    -- FCM: click-through unless Setup Mode is on; drag detection for every faded bar
    if ns.db.profile.fcm then
        local fcm = ns.db.profile.fcm
        for i = 1, 8 do
            local bar = fcm.bars and fcm.bars["bar" .. i]
            -- (a bar faded to nothing keeps its mouse off: Visibility.SetBarMouse)
            local off = ns.Visibility and ns.Visibility.mouseOff and ns.Visibility.mouseOff["bar" .. i]
            if not (bar and bar.enabled) and not off then ApplyClickthroughToBar("bar" .. i, false) end
        end
        if not ns.FCMActive() then self.fcm.unlockMode = false end
        self:ApplyClickthrough(not self.fcm.unlockMode)
        self:StartDragDetection()
    end
end

--------------------------------------------------
-- 13b. TOTEM BAR SIZE
-- Blizzard's Totem Bar has no Edit Mode settings, so no Size: FlareUI adds one to its dialog (Visibility.lua
-- puts it above Fading). 100% never touches the bar; its buttons are secure, so out of a fight only
-- (OnCombatEnd tries again).
--------------------------------------------------
local function ApplyTotemScale()
    local bar, db = _G.MultiCastActionBarFrame, GetBarConfig()
    if not (bar and db and db.enabled) then return end
    -- FlareUI's own totem bar holds Blizzard's parts: it lays itself out at this Scale (ActionBarsSmall.lua)
    local own = ns.OwnBars and ns.OwnBars.Small
    if own and own.holders.totem and own.holders.totem.took then own.Layout(own.BY_KEY.totem) return end
    local scale = (db.totemScale or 100) / 100
    if scale == 1 and not bar.FlareUI_Scaled then return end
    if InCombatLockdown() then ActionBars._pendingTotemScale = true return end
    ActionBars._pendingTotemScale = nil
    bar:SetScale(scale)
    bar.FlareUI_Scaled = scale ~= 1 or nil
end
ActionBars.ApplyTotemScale = ApplyTotemScale

function ActionBars.TotemSizeSetting()
    local LEM = LibStub("FlareEditMode")
    return {
        name = L["Scale"], kind = LEM.SettingType.Slider, default = 100, minValue = 50, maxValue = 200, valueStep = 5,
        formatter = function(value) return value end,   -- plain: "100%" clips the value box
        get = function() local db = GetBarConfig(); return db and db.totemScale or 100 end,
        set = function(_, value)
            local db = GetBarConfig()
            if not db then return end
            db.totemScale = value ~= 100 and value or nil
            ApplyTotemScale()
        end,
        -- (with Action Bars off nothing applies it: hidden, as the gryphons' and bag bar's Scale)
        hidden = function() local db = GetBarConfig(); return not (db and db.enabled) end,
    }
end

--------------------------------------------------
-- 13c. BAG BAR SMALLER SIZE (the bag buttons beside the menu stop at Blizzard's 75%)
-- Blizzard's Bags Size runs 75-200%. Smaller Size (Off, 50-70%) sits in the same dialog (Visibility.lua
-- puts it above Fading) and wins over Blizzard's Size while set; Off hands the bar back to it. A hook
-- on the bar's own size update keeps it after Edit Mode applies a layout.
--------------------------------------------------
ActionBars.BAG_SMALL_OFF = 45   -- the slider's Off step, under its 50% minimum
local function ApplyBagBarSize()
    local bar, db = _G.BagsBar, GetBarConfig()
    if not (bar and db and db.enabled) then return end
    if not ActionBars.bagSizeHooked and bar.UpdateSystemSettingSize then
        ActionBars.bagSizeHooked = true
        hooksecurefunc(bar, "UpdateSystemSettingSize", function() ActionBars.ApplyBagBarSize() end)
    end
    local small = db.bagBarSmall
    if not small and not ActionBars.bagSizeSet then return end
    if InCombatLockdown() and bar:IsProtected() then ActionBars._pendingBagSize = true return end
    ActionBars._pendingBagSize = nil
    if small then
        bar:SetScale(small / 100)
        ActionBars.bagSizeSet = true
    else
        -- back to Blizzard's own Size
        ActionBars.bagSizeSet = nil
        local ok, size = pcall(bar.GetSettingValue, bar, Enum.EditModeBagsSetting.Size)
        bar:SetScale((ok and type(size) == "number" and size or 100) / 100)
    end
end
ActionBars.ApplyBagBarSize = ApplyBagBarSize

function ActionBars.BagBarSizeSetting()
    local LEM = LibStub("FlareEditMode")
    local OFF = ActionBars.BAG_SMALL_OFF
    return {
        name = L["Smaller Size"], kind = LEM.SettingType.Slider, default = OFF, minValue = OFF, maxValue = 70, valueStep = 5,
        formatter = function(value) return value <= OFF and _G.OFF or value end,
        desc = L["Shrinks the bag buttons below Blizzard's smallest Size (75). Off: Blizzard's Size above sets it."],
        get = function() local db = GetBarConfig(); return db and db.bagBarSmall or OFF end,
        set = function(_, value)
            local db = GetBarConfig()
            if not db then return end
            db.bagBarSmall = value > OFF and value or nil
            ApplyBagBarSize()
        end,
        hidden = function() local db = GetBarConfig(); return not (db and db.enabled) end,
    }
end

function ActionBars:Init()
    local db = GetBarConfig()
    if not db or not db.enabled then return end

    -- FlareUI's own bars 1-8 first (ActionBarsOwn.lua): every list below then holds their buttons
    if ns.OwnBars and ns.OwnBars.Build and ns.OwnBars.Build() then ActionBars.ForgetButtons() end

    self:Refresh()
    ApplyBagBarSize()

    -- hooked per button: the mixin's functions are copied onto each frame (FlareUI's own buttons report
    -- through LibActionButton instead: ActionBars.OwnButtonUpdated)
    -- (a Blizzard button parked behind FlareUI's own bars, hooked when those were built after a fight: nothing to do)
    -- (one out of sight, a bar switched off: painted as it shows, ActionBars.RepaintShown)
    local function Live(fn)
        return function(b, ...)
            if ActionBars.parkedSet[b] or ActionBars.IsParkedTwin(b) or not b:IsVisible() then return end
            return fn(b, ...)
        end
    end
    for _, btn in ipairs(GetAllActionButtons()) do
        if not btn.FlareUI_ButtonHooked and not btn.flareBar then
            btn.FlareUI_ButtonHooked = true
            btn.FlareUI_ShowRepaint = true
            btn:HookScript("OnShow", ActionBars.RepaintShown)
            if btn.UpdateHotkeys then ActionBars:SecureHook(btn, "UpdateHotkeys", Live(UpdateHotkeyText)) end
            -- (the pet bar's buttons set theirs in SetHotkeys: the range dot as on the others)
            if btn.SetHotkeys and not btn.UpdateHotkeys then ActionBars:SecureHook(btn, "SetHotkeys", ActionBars.PetRangeDot) end
            if btn.UpdateUsable then ActionBars:SecureHook(btn, "UpdateUsable", Live(OnUpdateUsable)) end
            if btn.UpdateAction then ActionBars:SecureHook(btn, "UpdateAction", Live(OnUpdateAction)) end
            -- Equipped Item Border: after Blizzard's own green
            if btn.Update then hooksecurefunc(btn, "Update", Live(ActionBars.PaintEquipped)) end
        end
    end

    -- the extra action button sets its hotkey when it appears
    local extraBtn = _G.ExtraActionButton1
    if extraBtn and extraBtn.UpdateHotkeys then
        ActionBars:SecureHook(extraBtn, "UpdateHotkeys", UpdateHotkeyText)
    end

    self:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", "Refresh")
    self:RegisterEvent("PLAYER_ENTERING_WORLD", "OnEnteringWorld")
    self:RegisterEvent("PLAYER_REGEN_ENABLED", "OnCombatEnd")
    self:RegisterEvent("UPDATE_EXTRA_ACTIONBAR", "OnExtraActionBarUpdate")
    self:RegisterEvent("UPDATE_BINDINGS", "OnBindingsUpdate")
    self:RegisterEvent("LEARNED_SPELL_IN_SKILL_LINE", "OnSpellLearned")
end

--------------------------------------------------
-- 13d. FLAREUI'S OWN BUTTONS (ActionBarsOwn.lua): LibActionButton updates a button (a new action, page or
-- state), then FlareUI's looks go on as they do after Blizzard's updates: range, equipped border, keys, cooldown
-- dim. Its icon colours (range, mana) are FlareUI's Status Colours.
--------------------------------------------------
function ActionBars.OwnButtonUpdated(button)
    local db = GetBarConfig()
    if not (db and db.enabled) then return end
    if not button.FlareUI_OwnCDHooked and button.cooldown then
        button.FlareUI_OwnCDHooked = true
        button.cooldown:HookScript("OnCooldownDone", OnCooldownDone)
    end
    -- LibActionButton repaints the icon on its own usable and range updates (its fixed grey, with no callback):
    -- FlareUI's Status Colours go back on top
    if not button.FlareUI_OwnTintHooked and button.icon then
        button.FlareUI_OwnTintHooked = true
        hooksecurefunc(button.icon, "SetVertexColor", function()
            if button.FlareUI_InPaint then return end
            if not button.FlareUI_ColorState then return end   -- (Range Check Off keeps LibActionButton's grey and blue)
            button.FlareUI_ColorState = nil
            -- (the usable answer the library is painting, when it came with the event: not asked again)
            local usable, noMana
            if ns.OwnBars and ns.OwnBars.UsableFor then usable, noMana = ns.OwnBars.UsableFor(button.action) end
            OnUpdateUsable(button, nil, usable, noMana)
            button.FlareUI_UsablePaintedAt = GetTime()
        end)
    end
    OnUpdateAction(button)
    -- LibActionButton's update of a filled slot sets the icon's colour, and the hook above repainted it in this
    -- same frame: once is enough. An empty slot, or Range Check Off (no repaint there), gets it here.
    if button.FlareUI_UsablePaintedAt ~= GetTime() then OnUpdateUsable(button) end
    button.FlareUI_UsablePaintedAt = nil
    OnUpdateCooldown(button)
    -- the key text only when the library wrote its raw key: made, UpdateConfig, a binding or controller change
    -- (ActionBarsOwn.lua clears fuiKeysDone then). A page, form or spell change keeps the button's key.
    if not button.fuiKeysDone and not button.flareSameMacro then UpdateHotkeyText(button) end
    if ActionBars.PaintEquipped then ActionBars.PaintEquipped(button) end
end

-- LibActionButton's range and mana tints in FlareUI's Status Colours (Blizzard's with them off)
-- The Status Colours an own button is set to: its colour table and how out of range shows. nil while unknown.
-- The bars are made with them (ActionBarsOwn.lua ButtonConfig), so the first pass below has nothing to redo: it made
-- every one of the 96 buttons rebuild its config at login, ~29 ms
function ActionBars.OwnColorConfig()
    local db = GetBarConfig()
    local on = db and db.colors and db.colors.enableRange
    local range = on and ActionBars.StatusColor("range") or ActionBars.STATUS_PALETTES.blizzard.range
    local mana = on and ActionBars.StatusColor("mana") or ActionBars.STATUS_PALETTES.blizzard.mana
    if not (range and mana and range[1] and mana[1]) then return nil end
    return { range = { range[1], range[2], range[3] }, mana = { mana[1], mana[2], mana[3] } }, on and "button" or "hotkey"
end

function ActionBars.OwnButtonColors()
    local buttons = {}
    for i = 1, 8 do
        local own = ns.OwnBars and ns.OwnBars.Buttons and ns.OwnBars.Buttons("bar" .. i)
        if own then for _, b in ipairs(own) do buttons[#buttons + 1] = b end end
    end
    if #buttons == 0 then return end
    local db = GetBarConfig()
    local on = db and db.colors and db.colors.enableRange
    local range = on and ActionBars.StatusColor("range") or ActionBars.STATUS_PALETTES.blizzard.range
    local mana = on and ActionBars.StatusColor("mana") or ActionBars.STATUS_PALETTES.blizzard.mana
    if not (range[1] and mana[1]) then return end
    -- Range Check Off: out of range reddens only the keybind, as on Blizzard's buttons; the whole icon only with
    -- a palette
    local coloring = on and "button" or "hotkey"
    for _, button in ipairs(buttons) do
        local config = button.config
        local colors = config and config.colors
        if colors and (colors.range[1] ~= range[1] or colors.range[2] ~= range[2] or colors.range[3] ~= range[3]
            or colors.mana[1] ~= mana[1] or colors.mana[2] ~= mana[2] or colors.mana[3] ~= mana[3]
            or config.outOfRangeColoring ~= coloring) then
            config.colors = { range = { range[1], range[2], range[3] }, mana = { mana[1], mana[2], mana[3] } }
            config.outOfRangeColoring = coloring
            button.fuiKeysDone = nil   -- (UpdateConfig writes the raw key)
            button:UpdateConfig(config)
        end
    end
end

-- the game's cooldown updates reach FlareUI's own buttons too (Blizzard's hook only fires for its own).
-- Only the action bar cooldown event: Blizzard's buttons and the button library update a slot's cooldown
-- on it alone, so the dim and the ready burst follow the same reads as on Blizzard's bars. The spell
-- cooldown event fires as often again and adds nothing for an action slot; a cooldown that ends with no
-- event is read again by OnCooldownDone.
-- Normally the pass runs inside the button library's cooldown handler, in the same walk (ActionBarsOwn.lua,
-- OB.CooldownPass): only over its filled action buttons in sight, and held back while mouseover macros sweep. An
-- emptied button is disarmed by its own update. This frame is the fallback when another addon's newer copy of the
-- library set its handler again.
do
    local cdEvents = CreateFrame("Frame")
    cdEvents:SetScript("OnEvent", function()
        if ns.OwnBars and ns.OwnBars.CooldownWrapped and ns.OwnBars.CooldownWrapped() then return end
        for i = 1, 8 do
            local own = ns.OwnBars and ns.OwnBars.Buttons and ns.OwnBars.Buttons("bar" .. i)
            -- (one out of sight: the library redraws it as it shows)
            if own then for _, b in ipairs(own) do if b:IsVisible() then OnUpdateCooldown(b) end end end
        end
    end)
    function ActionBars.WatchOwnCooldowns()
        cdEvents:RegisterEvent("ACTIONBAR_UPDATE_COOLDOWN")
    end
end

--------------------------------------------------
-- 14. EVENT HANDLERS
--------------------------------------------------
-- The button texts are set again 3 and 10 seconds after a loading screen: by then the key bindings
-- are in and the Keybinds font's file has loaded, whichever of the two was late (else a bar can have
-- no keys after logging in until a reload)
-- (they are for the login's late bindings and fonts: after the first loading screen of a session only)
function ActionBars.LateTexts()
    local db = GetBarConfig()
    if not (db and db.enabled) then return end
    for _, btn in ipairs(GetAllActionButtons()) do UpdateButtonText(btn, true) end
end
function ActionBars:OnEnteringWorld(event, isLogin, isReload)
    local first = not ActionBars.enteredWorld
    ActionBars.enteredWorld = true
    self:Refresh(event, not (first or isLogin or isReload))
    if not first then return end
    for _, delay in ipairs({ 3, 10 }) do C_Timer.After(delay, ActionBars.LateTexts) end
end

function ActionBars:OnCombatEnd()
    if self._pendingRefresh then
        self:Refresh()
    end
    if #pendingRanks > 0 or #ActionBars.rankMoves > 0 then FlushRanks() end
    if self._pendingTotemScale then ApplyTotemScale() end
    if self._pendingBagSize then ApplyBagBarSize() end
end

-- after Blizzard's own hotkey update: the key bindings can load after the bars were styled, when no
-- key was found yet and the text went blank, so every button reads its key again once the bindings
-- change (the extra button too)
function ActionBars.KeysNext()
    local db = GetBarConfig()
    if not (db and db.enabled) then return end
    -- (FlareUI's own buttons read theirs in the library's event wrapper, OwnBars.KeysAgain)
    local own = ns.OwnBars and ns.OwnBars.CooldownWrapped and ns.OwnBars.CooldownWrapped()
    for _, btn in ipairs(GetAllActionButtons()) do
        if not (own and btn.flareBar) then UpdateHotkeyText(btn) end
    end
end
function ActionBars:OnBindingsUpdate()
    if ns.WandRebound and ns.WandRebound() then return end   -- (AutoWand.lua: no key shown here changed)
    self:OnExtraActionBarUpdate()
    C_Timer.After(0, ActionBars.KeysNext)
end

function ActionBars.ExtraKeysNext()
    local db = GetBarConfig()
    if db and db.enabled and _G.ExtraActionButton1 then
        UpdateHotkeyText(_G.ExtraActionButton1)
    end
end
function ActionBars:OnExtraActionBarUpdate()
    C_Timer.After(0, ActionBars.ExtraKeysNext)
end

--------------------------------------------------
-- GRYPHONS OVER THE KEYBIND TEXT (always on, no option)
-- Blizzard draws every button's keybind and count text at frame level 500 and the main bar's gryphons
-- (MainActionBar.EndCaps) at 100, so the keybinds of the buttons beside them show through. The caps go
-- just above the text; bar 1's page number and arrows go above the caps, or the left one covers them.
-- Nothing else about the gryphons is touched: their place, size and visibility stay Blizzard's.
--------------------------------------------------
ActionBars.CAPS_LEVEL = 501
function ActionBars.RaiseEndCaps()
    -- (FlareUI's own gryphons and page number sit over the keys already: ActionBarsOwn.lua)
    if ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() then return true end
    local bar = _G.MainActionBar
    local caps = bar and bar.EndCaps
    if not (caps and caps.SetFrameLevel) then return false end
    if InCombatLockdown() and (caps:IsProtected() or bar:IsProtected()) then return false end
    if caps:GetFrameLevel() < ActionBars.CAPS_LEVEL then caps:SetFrameLevel(ActionBars.CAPS_LEVEL) end
    local pager = bar.ActionBarPageNumber
    if pager and pager.SetFrameLevel then
        local level = math.max(pager:GetFrameLevel(), caps:GetFrameLevel() + 1)
        pager:SetFrameLevel(level)
        for _, button in ipairs({ pager.UpButton, pager.DownButton }) do
            if button and button.SetFrameLevel then button:SetFrameLevel(level + 1) end
        end
    end
    return true
end
do
    local capsEvents = CreateFrame("Frame")
    capsEvents:RegisterEvent("PLAYER_ENTERING_WORLD")
    capsEvents:SetScript("OnEvent", function(self, event)
        if ActionBars.RaiseEndCaps() then
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
        elseif event ~= "PLAYER_REGEN_ENABLED" then
            self:RegisterEvent("PLAYER_REGEN_ENABLED")   -- a login in a fight: once it ends
        end
    end)
end
