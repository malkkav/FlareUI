local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local fonts = { face = "Test Font", size = 12, flags = "OUTLINE" }
local db = {
    enabled = true, buttonArt = true, flareBorders = true, activeHighlight = true, equippedBorder = true,
    hotkeyFont = fonts, countFont = fonts, macroFont = fonts, buttonScale = 1.2,
    colors = { enableRange = true }, autoPagingBar = 2, stopAutoAddSpells = true, autoRanks = true,
}
local fcm = { bars = { bar1 = { enabled = true } } }
local character, dbCallbacks, moduleEvents = {}, {}, {}
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db, fcm = fcm, tweaks = { enabled = true } }, global = {} },
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.3, a = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    SetFont = function(widget, ...) widget:SetFont(...) end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    ApplyShadow = noop,
    BorderEdgeSize = function(_, size) return size end,
    FCMActive = function() return fcm.bars.bar1.enabled end,
    CharDB = function() return character end,
    IsGamepadUI = function() return false end,
    SetSystemScale = function(frame, scale) frame:SetScale(scale) frame.keptPlace = true end,
}
function ns.db.RegisterCallback(_, event, callback) dbCallbacks[event] = callback end
local refresh, wakes = 0, 0
ns.Visibility = {
    Refresh = function() refresh = refresh + 1 end,
    Wake = function() wakes = wakes + 1 end,
}
local ace = { Embed = noop }
local media = { Fetch = function(_, kind, name) return kind .. "/" .. name end }
local editMode = { SettingType = { Slider = 1 } }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return media end
    if name == "FlareEditMode" then return editMode end
    if name == "AceEvent-3.0" or name == "AceTimer-3.0" or name == "AceHook-3.0" then return ace end
    error("unexpected library " .. name)
end
local spellNames = { [11] = "Smite", [12] = "Smite", [13] = "Smite", [78] = "Heroic Strike", [71] = "Defensive Stance" }
local slot = {
    { kind = "spell", id = 78, usable = true, current = true, range = true },
    { kind = "item", id = 23, usable = true, equipped = true, range = true },
    [20] = { kind = "spell", id = 11 }, -- lower rank intentionally assigned
    [21] = { kind = "spell", id = 12 },
}
local cursor, picked, spellCount = nil, nil, 2
local function info(action) return slot[action] or {} end
local cvar = "1"
env.C_CVar = {
    GetCVar = function(name) assert(name == "AutoPushSpellToActionBar"); return cvar end,
    SetCVar = function(name, value) assert(name == "AutoPushSpellToActionBar"); cvar = value end,
}
env.C_AddOns.IsAddOnLoaded = function() return false end
local addonLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, callback) addonLoaded[name] = callback end }
env.canaccessvalue = function() return true end
env.UnitClass = function() return "Warrior", "WARRIOR" end
env.UnitFactionGroup = function() return "Alliance" end
env.PetHasActionBar = function() return false end
env.C_Spell = {
    GetSpellName = function(id) return spellNames[id] end,
    GetSpellSubtext = function(id) return id >= 11 and id <= 13 and "Rank " .. (id - 10) or nil end,
    GetSpellCooldown = function() return { isActive = true, startTime = 10, duration = 1.5 } end,
    PickupSpell = function(id) assert(not ui.combat); cursor, picked = "spell", id end,
}
env.C_SpellBook = {
    GetNumSpellBookSkillLines = function() return 1 end,
    GetSpellBookSkillLineInfo = function() return { numSpellBookItems = spellCount, itemIndexOffset = 0 } end,
    GetSpellBookItemInfo = function(i) return { spellID = 10 + i } end,
    IsSpellKnown = function() return true end,
}
env.C_ActionBar = {
    HasAction = function(action) return slot[action] ~= nil end,
    IsAutoRepeatAction = function(action) return info(action).repeatAttack end,
    IsCurrentAction = function(action) return info(action).current end,
    IsAttackAction = function(action) return info(action).attack end,
    IsEquippedAction = function(action) return info(action).equipped end,
    IsUsableAction = function(action) local record = info(action); return record.usable, record.noMana end,
    IsActionInRange = function(action) return info(action).range end,
    GetActionCooldown = function(action) return info(action).cooldown end,
}
env.C_LevelLink = { IsActionLocked = function(action) return info(action).locked end }
env.C_Item = { GetItemQualityByID = function() return 4 end, GetItemQualityColor = function() return 0.6, 0.2, 0.8 end }
function env.GetActionInfo(action) local record = info(action); return record.kind, record.id end
function env.GetCursorInfo() return cursor end
function env.PlaceAction(action) assert(cursor == "spell"); slot[action].id = picked end
function env.ClearCursor() cursor, picked = nil, nil end
env.ActionButton_UpdateCooldown = noop
env.ActionButton_UpdateRangeIndicator = noop
env.RANGE_INDICATOR = "●"
env.Enum = { EditModeBagsSetting = { Size = 1 }, SpellBookSpellBank = { Player = 1 } }
local bindings = { ACTIONBUTTON1 = "SHIFT-NUMPADPLUS", ["CLICK ActionButton2:LeftButton"] = "BUTTON5" }
env.GetBindingKey = function(action) return bindings[action] end
env.IsBindingForGamePad = function(key) return key == "PAD1" end
env.GetBindingText = function() return "<Pad>" end
env.print = noop

local Widget = getmetatable(env.UIParent)
function Widget:GetDrawLayer() return self.layer or "BACKGROUND" end
function Widget:SetDrawLayer(layer) self.layer = layer end
function Widget:SetVertexColor(...) self.color = { ... } end
function Widget:SetDesaturation(amount) self.desaturation = amount end
function Widget:SetDesaturated(on) self.desaturated = on end
function Widget:SetLooping(value) self.looping = value end
function Widget:SetSmoothing(value) self.smoothing = value end
function Widget:SetFrameRef(key, frame) self.refs = self.refs or {}; self.refs[key] = frame end
function Widget:IsProtected() return self.protected == true end
function env.RegisterStateDriver(frame, key, value) frame:SetAttribute(key, value) end
-- The page a state driver picks in a game state, read as the client's SecureCmdOptionParse does: the
-- first clause with a [group] whose conditions all hold (or no group at all). "name:a/b" holds when the
-- state's value is one of them, a bare name when the state has it.
local function PageFor(rule, state)
    for clause in (rule .. ";"):gmatch("([^;]*);") do
        local value = clause:gsub("%[[^%]]*%]", ""):match("^%s*(.-)%s*$")
        local any, matched = false, false
        for group in clause:gmatch("%[([^%]]*)%]") do
            any = true
            local all = true
            for cond in group:gmatch("[^,]+") do
                local name, args = cond:match("^%s*([%w]+):?([%w/]*)%s*$")
                local have = state[name]
                local holds = have and true or false
                if args ~= "" then
                    holds = false
                    for arg in args:gmatch("[^/]+") do if tostring(have) == arg then holds = true end end
                end
                if not holds then all = false end
            end
            if all then matched = true end
        end
        if matched or not any then return tonumber(value) or value end
    end
end

local create = env.CreateFrame
function env.CreateFrame(kind, name, parent, template)
    local frame = create(kind, name, parent, template)
    if template == "ActionButtonSpellAlertTemplate" then frame.ProcStartAnim = frame:CreateAnimationGroup() end
    return frame
end
local function actionButton(name, number)
    local btn = env.CreateFrame("CheckButton", name, env.UIParent)
    btn.action = number
    btn:SetSize(45, 45)
    btn.icon = btn:CreateTexture()
    btn.icon:SetSize(45, 45)
    btn.NormalTexture, btn.PushedTexture = btn:CreateTexture(), btn:CreateTexture()
    btn.HighlightTexture, btn.CheckedTexture = btn:CreateTexture(), btn:CreateTexture()
    btn.SlotArt, btn.SlotBackground, btn.Border = btn:CreateTexture(), btn:CreateTexture(), btn:CreateTexture()
    btn.NormalTexture:SetAtlas("Default Normal")
    btn.NormalTexture:SetSize(47, 46)
    btn.PushedTexture:SetAtlas("Default Pushed")
    btn.SlotArt:Hide()
    btn.HotKey, btn.Count, btn.Name = btn:CreateFontString(), btn:CreateFontString(), btn:CreateFontString()
    btn.cooldown = env.CreateFrame("Cooldown", nil, btn)
    local countdown = btn.cooldown:CreateFontString()
    function btn.cooldown:GetCountdownFontString() return countdown end
    function btn:SetNormalAtlas(atlas) self.NormalTexture:SetAtlas(atlas) end
    function btn:SetPushedAtlas(atlas) self.PushedTexture:SetAtlas(atlas) end
    btn.UpdateHotkeys, btn.UpdateUsable, btn.UpdateAction, btn.Update, btn.UpdateButtonArt = noop, noop, noop, noop, noop
    return btn
end
local a, b = actionButton("ActionButton1", 1), actionButton("ActionButton2", 2)
a.bindingAction, b.bindingAction = "ACTIONBUTTON1", "ACTIONBUTTON2"
local main = env.CreateFrame("Frame", "MainActionBar", env.UIParent)
local caps = env.CreateFrame("Frame", nil, main)
caps.LeftEndCap, caps.RightEndCap = env.CreateFrame("Frame", nil, caps), env.CreateFrame("Frame", nil, caps)
main.EndCaps = caps
caps:SetFrameLevel(100)
local pageNumber = env.CreateFrame("Frame", nil, main)
pageNumber:SetFrameLevel(100)
main.ActionBarPageNumber = pageNumber
function main:UpdateEndCaps() self.EndCaps:Hide() end
env.MAIN_ACTION_BAR_MANAGE_END_CAPS = false
local bag = env.CreateFrame("Frame", "BagsBar", env.UIParent)
bag.protected = true
function bag:GetSettingValue(setting) assert(setting == 1); return 75 end
function bag:UpdateSystemSettingSize() self:SetScale(0.75) end
local totem = env.CreateFrame("Frame", "MultiCastActionBarFrame", env.UIParent)

setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)   -- (the shared bar list and spell lookups)
ui:load("Modules/ActionBars.lua", ns)
local bars = ns.ActionBars
function bars:RegisterEvent(event, callback) moduleEvents[event] = callback end
function bars:SecureHook(...) return env.hooksecurefunc(...) end
function bars:ScheduleTimer(callback, delay) return env.C_Timer.After(delay, callback) end
local function send(event, ...)
    local cb = assert(moduleEvents[event], event)
    if type(cb) == "string" then bars[cb](bars, event, ...) else cb(event, ...) end
end
ui:emit("PLAYER_LOGIN")
assert(cvar == "0" and ns.db.global.autoPushSet)
bars:Init()
ui:emit("PLAYER_ENTERING_WORLD")
assert(a.SlotArt:IsShown() and not a.SlotBackground:IsShown() and a.NormalTexture:GetAlpha() == 0)
assert(a:GetScale() == 1.2 and a.FlareUI_Border:IsShown() and a.FlareUI_CountdownLift == a.cooldown:GetCountdownFontString():GetParent())
assert(a.HotKey:GetText() == "SN+" and b.HotKey:GetText() == "M5")
assert(a.FlareUI_Active:IsShown() and a.FlareUI_Active.pulse:IsPlaying() and not a:IsMouseEnabled())
assert(b.FlareUI_EquipGlow:IsShown() and not a.FlareUI_EquipGlow)
-- a /reload ends its loading screen in the frame the bars started in: no second full pass then; zoning
-- (a later frame) refreshes as before (12-14 login work)
do
    local passes, menuBags = 0, bars.ApplyMenuBags
    bars.ApplyMenuBags = function(...) passes = passes + 1 return menuBags(...) end
    local saved = ui.time
    ui.time = 50
    bars:Refresh()
    passes = 0
    send("PLAYER_ENTERING_WORLD")
    assert(passes == 0, "the frame the bars refreshed in: no second pass")
    ui.time = 51
    send("PLAYER_ENTERING_WORLD")
    assert(passes == 1, "a later loading screen refreshes")
    bars.ApplyMenuBags, ui.time = menuBags, saved
    while #ui.timers > 0 do ui:flushTimers() end
end
-- Skin Action Bars on bar 1 with its bar art: the bronze frame stays (the bar's frame is drawn round it)
a.bar, main.hideBarArt = main, false
a:UpdateButtonArt()
assert(not a.FlareUI_Bordered and not a.FlareUI_Border:IsShown() and a.NormalTexture:GetAlpha() == 1, "bronze kept")
assert(a:GetScale() == 1, "and 100% scale, so the buttons fit the bar's frame")
main.hideBarArt = true
a:UpdateButtonArt()
assert(a.FlareUI_Bordered and a.FlareUI_Border:IsShown() and a.NormalTexture:GetAlpha() == 0, "Hide Bar Art: the border again")
assert(a:GetScale() == 1.2, "and Button Scale again")
-- (12-12) an art update with the border already on (an own bar's button drawn again for a mouseover macro, many a
-- second): the border keeps its anchors and backdrop; Blizzard's frame, which the redraw showed, goes again
do
    local border = a.FlareUI_Border
    local info, anchors, clear = border.backdrop, 0, border.ClearAllPoints
    border.ClearAllPoints = function(self) anchors = anchors + 1 return clear(self) end
    a.NormalTexture:SetAlpha(1)
    a:UpdateButtonArt()
    assert(anchors == 0 and border.backdrop == info and a.NormalTexture:GetAlpha() == 0, "nothing laid out again")
    local w, h = a.icon:GetSize()
    a.icon:SetSize(w - 10, h - 10)
    a:UpdateButtonArt()
    assert(anchors == 1, "a new icon size: laid out again")
    a.icon:SetSize(w, h)
    a:UpdateButtonArt()
    assert(anchors == 2 and border.backdrop == info, "back at its size: the same backdrop table as before")
    border.ClearAllPoints = clear
end
assert(bars.BorderBackdrop("x", 16) == bars.BorderBackdrop("x", 16) and bars.BorderBackdrop("x", 16) ~= bars.BorderBackdrop("x", 8),
    "one backdrop table per border file and size (SetBackdrop skips the one it holds)")
assert(bars.KeepsBronze({ bar = { hideBarArt = false, def = { main = true } } }), "FlareUI's own bar 1 too")
assert(bars.KeepsBronze({ bar = { hideBarArt = false, def = { main = false } } }), "(12-07) any own bar with its art")
assert(not bars.KeepsBronze({ bar = { hideBarArt = true, def = {} } }) and not bars.KeepsBronze({}))
-- an own bar's button takes its bar's Button Scale (Edit Mode), 100% while the bar's art shows
local saved = ns.OwnBars
ns.OwnBars = { ButtonScale = function(def) return def.pct end }
a.bar = { hideBarArt = true, def = { pct = 90 } }
bars.FitButtonScale(a)
assert(math.abs(a:GetScale() - 0.9) < 1e-6)
a.bar.hideBarArt = false
bars.FitButtonScale(a)
assert(a:GetScale() == 1)
ns.OwnBars = saved
a.bar = nil
-- the gryphons draw over the keybind text (level 500), the page number over them
assert(caps:GetFrameLevel() == 501 and pageNumber:GetFrameLevel() == 502)
assert(db.noStancePaging and db.autoPagingBar == nil)
local pager = ui:find(function(frame) return frame.template == "SecureHandlerStateTemplate" end)
assert(pager and pager.refs.b2 == b)
do -- Keep Bar 1 in Stances: a stance holds page 1, other pages and a vehicle stay the game's
    local rule = pager:GetAttribute("page")
    assert(PageFor(rule, { actionbar = 1, bonusbar = 1 }) == 1 and PageFor(rule, { actionbar = 1, bonusbar = 3 }) == 1, rule)
    assert(PageFor(rule, { actionbar = 2, bonusbar = 1 }) == "default" and PageFor(rule, { actionbar = 1 }) == "default")
    assert(PageFor(rule, { actionbar = 1, bonusbar = 1, vehicleui = true }) == "default")
end
-- (7.1.8) Blizzard's own end cap handling: FlareUI no longer shows them again after it
main:UpdateEndCaps()
assert(not caps:IsShown())

-- Status precedence and both kinds of cooldown.
env.ActionButton_UpdateRangeIndicator(a, true, false)
assert(a.FlareUI_ColorState == "range" and a.icon.desaturation == 1)
slot[1].usable, slot[1].noMana = false, true
a:UpdateUsable()
assert(a.FlareUI_ColorState == "mana")
-- Button Backdrop Art: only the backdrop, on every button; the frame is the bar's (Bar Frame Art)
b:SetNormalAtlas("UI-HUD-ActionBar-IconFrame-AddRow")
b.NormalTexture:SetSize(51, 51)
b.SlotArt:Hide(); b.SlotBackground:Show()
b:UpdateButtonArt()
assert(b.SlotArt:IsShown() and not b.SlotBackground:IsShown())
assert(b.NormalTexture:GetAtlas() == "UI-HUD-ActionBar-IconFrame-AddRow" and b.NormalTexture:GetWidth() == 51, "frame left alone")
-- the frame greyed and tinted bronze, so Blizzard's gold matches FlareUI's
assert(b.NormalTexture.desaturated == true and b.NormalTexture.color[1] == 0.80 and b.NormalTexture.color[3] == 0.34, "bronze frame")
do
    local other = env.CreateFrame("Frame", nil, env.UIParent):CreateTexture()
    other:SetAtlas("UI-HUD-ActionBar-Totem-Slot")   -- (any art that is not the gold frame keeps its colour)
    bars.TintButtonFrame({ NormalTexture = other })
    assert(not other.desaturated and not other.color, "only the action bar frame")
end
db.buttonArt = false
b:UpdateButtonArt()
assert(not b.SlotArt:IsShown() and b.SlotBackground:IsShown(), "off: the plain slot")
b.bar = { hideBarArt = false, def = { main = true } }   -- (a bar with its frame: the backdrop still follows the option)
b:UpdateButtonArt()
assert(not b.SlotArt:IsShown() and b.SlotBackground:IsShown())
db.buttonArt, b.bar = true, nil
b:UpdateButtonArt()
assert(b.SlotArt:IsShown())
-- an own bar's button: LibActionButton's own repaint (its fixed grey) gets FlareUI's Status Colours back
bars.OwnButtonUpdated(a)
local tint = a.icon.color
a.icon:SetVertexColor(0.4, 0.4, 0.4)
assert(a.FlareUI_ColorState == "mana" and a.icon.color[1] == tint[1] and a.icon.color[2] == tint[2], "repainted")
-- one LibActionButton update (its colour, then the callback): FlareUI reads the usable state once, not twice
do
    local usable, reads = env.C_ActionBar.IsUsableAction, 0
    env.C_ActionBar.IsUsableAction = function(...) reads = reads + 1 return usable(...) end
    a.icon:SetVertexColor(0.4, 0.4, 0.4)
    bars.OwnButtonUpdated(a)
    assert(reads == 1 and a.icon.color[1] == tint[1], "one usable pass per update, got " .. reads)
    reads = 0
    bars.OwnButtonUpdated(a)
    assert(reads == 1, "no colour from the library (an empty slot): the callback paints it")
    env.C_ActionBar.IsUsableAction = usable
end
-- a mouseover macro's redraw (ActionBarsOwn.lua, WatchSlot) leaves the key text as it is
do
    local key = a.HotKey:GetText()
    a.HotKey:SetText("kept")
    a.flareSameMacro = true
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "kept")
    a.flareSameMacro = nil
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == key)
end
-- Clean Keybinds (Button Text): no saved value (a save from before the pick) shortens as before; off
-- leaves the text of the game or another keybind addon alone on Blizzard's bars and on FlareUI's own
do
    local padText = env.GetBindingText
    env.GetBindingText = function(key) return key == "PAD1" and "<Pad>" or "blizz:" .. key end
    assert(db.cleanHotkeys == nil)
    a:UpdateHotkeys()
    assert(a.HotKey:GetText() == "SN+", "on: the short name")
    assert(bars.KeyText("SHIFT-BUTTON4") == "SM4", "on: the Cooldown Manager's keys short too")
    db.cleanHotkeys = false
    a:UpdateHotkeys()
    assert(a.HotKey:GetText() == "blizz:SHIFT-NUMPADPLUS", "turned off: our short name goes back to Blizzard's text")
    a.HotKey:SetText("s-N+")   -- (another keybind addon's text)
    a:UpdateHotkeys()
    assert(a.HotKey:GetText() == "s-N+", "off: Blizzard's bar keeps another addon's text")
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "s-N+", "off: an own bar keeps another addon's text")
    a.HotKey:SetText("SHIFT-NUMPADPLUS")   -- (LibActionButton's raw key on an own bar)
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "blizz:SHIFT-NUMPADPLUS", "off: an own bar's raw key reads as Blizzard's")
    assert(bars.KeyText("SHIFT-BUTTON4") == "blizz:SHIFT-BUTTON4", "off: the Cooldown Manager's keys as Blizzard's")
    -- an own bar shows its Blizzard twin's text: a keybind addon writes only there (pro100tom 12-15)
    a.flareTwin = b
    b.HotKey:SetText("s-R")
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "s-R", "off: the twin's text from another addon")
    b.HotKey:SetText("c-R")
    assert(a.HotKey:GetText() == "c-R", "the addon writes the twin again: ours follows")
    b.HotKey:SetText("")
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "c-R", "an empty twin: the text stays")
    b.HotKey:SetText(env.RANGE_INDICATOR or "\226\151\143")
    a.HotKey:SetText("SHIFT-NUMPADPLUS")
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "blizz:SHIFT-NUMPADPLUS", "a range dot on the twin is no key text")
    db.cleanHotkeys = true
    b.HotKey:SetText("x-R")
    a:UpdateHotkeys()
    assert(a.HotKey:GetText() == "SN+", "Clean Keybinds on: the twin is not read")
    a.flareTwin = nil
    a:UpdateHotkeys()
    assert(a.HotKey:GetText() == "SN+", "on again: short")
    db.cleanHotkeys, env.GetBindingText = nil, padText
end
-- a short key name wider than its button ("AN1" on a 30 px stance button) shrinks to fit instead of drawing "..."
do
    local key, sized, wide = a.HotKey, nil, 56
    local oldWidth, oldFont = a.GetWidth, key.SetFont
    a.GetWidth = function() return 30 end
    key.GetUnboundedStringWidth = function() return wide end
    key.SetFont = function(self, path, size, flags) sized = size return oldFont(self, path, size, flags) end
    a:UpdateHotkeys()
    assert(sized == 6, "28 px of room for 56 px of text: half of 12")
    -- the first size worked out still measures too wide: smaller until it fits
    local last = 12
    key.GetUnboundedStringWidth = function() return last * 3 + 3 end
    key.SetFont = function(self, path, size, flags) last, sized = size, size return oldFont(self, path, size, flags) end
    a:UpdateHotkeys()
    assert(sized == 8, "27 px at 8, 30 px at 9: 8 fits 28")
    key.GetUnboundedStringWidth = function() return wide end
    wide = 20
    a:UpdateHotkeys()
    assert(sized == 12, "a name that fits: the Keybinds size again")
    sized = nil
    a:UpdateHotkeys()
    assert(sized == nil, "and the font is left alone after")
    a.GetWidth, key.SetFont, key.GetUnboundedStringWidth = oldWidth, oldFont, nil
end
slot[1].usable, slot[1].noMana = true, false
a:UpdateUsable()
-- (7.3-beta1 report) an own bar's button out of range: LibActionButton's own range answer (button.outOfRange) and
-- its repaint turn it the Status Colours' range colour, and back when in range again
do
    a.flareBar = "bar1"
    a.outOfRange = true
    a.icon:SetVertexColor(0.8, 0.1, 0.1)     -- (LibActionButton's UpdateUsable after a range change)
    assert(a.FlareUI_ColorState == "range", tostring(a.FlareUI_ColorState))
    a.outOfRange = false
    a.icon:SetVertexColor(1, 1, 1)
    assert(a.FlareUI_ColorState == "normal", tostring(a.FlareUI_ColorState))
    slot[1].usable, slot[1].noMana = false, true
    a.outOfRange = true
    a.icon:SetVertexColor(0.8, 0.1, 0.1)
    assert(a.FlareUI_ColorState == "mana", "out of mana wins over range, as on Blizzard's buttons")
    slot[1].usable, slot[1].noMana = false, false
    a.icon:SetVertexColor(0.4, 0.4, 0.4)
    assert(a.FlareUI_ColorState == "unusable")
    slot[1].usable, slot[1].noMana = true, false
    a.flareBar, a.outOfRange = nil, nil
    a:UpdateUsable()
end
-- (12-16 audit) an own button's update: no range read of its own (the library keeps the answer), the usable answer
-- the library paints with (ActionBarsOwn.lua, OB.UsableFor), and the key text only after the library wrote its raw key
do
    local savedOwn, range, usableReads = ns.OwnBars, env.C_ActionBar.IsActionInRange, 0
    local usable = env.C_ActionBar.IsUsableAction
    local rangeReads = 0
    env.C_ActionBar.IsActionInRange = function(...) rangeReads = rangeReads + 1 return range(...) end
    env.C_ActionBar.IsUsableAction = function(...) usableReads = usableReads + 1 return usable(...) end
    a.flareBar = "bar1"
    bars.OwnButtonUpdated(a)
    assert(rangeReads == 0, "own button: no range read")
    ns.OwnBars = { UsableFor = function(s) if s == a.action then return false, true end end }
    usableReads = 0
    a.icon:SetVertexColor(0.5, 0.5, 1)     -- (the library paints from ACTION_USABLE_CHANGED)
    assert(usableReads == 0 and a.FlareUI_ColorState == "mana", "the event's answer, not asked again")
    ns.OwnBars = savedOwn
    a.fuiKeysDone = nil
    bars.OwnButtonUpdated(a)
    assert(a.fuiKeysDone == true)
    local key = a.HotKey:GetText()
    a.HotKey:SetText("page")
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == "page", "a page or form update keeps the key text")
    a.fuiKeysDone = nil   -- (the library wrote its raw key)
    bars.OwnButtonUpdated(a)
    assert(a.HotKey:GetText() == key, "written again after the library's")
    env.C_ActionBar.IsActionInRange, env.C_ActionBar.IsUsableAction = range, usable
    a.flareBar, a.fuiKeysDone = nil, nil
    a:UpdateUsable()
end
env.ActionButton_UpdateRangeIndicator(a, true, true)
slot[1].cooldown = { isActive = true, duration = 1.5, startTime = 10 }
env.ActionButton_UpdateCooldown(a)
assert(not a.FlareUI_OnCD and a.icon.desaturation == 0)
slot[1].cooldown = { isActive = true, duration = 8, startTime = 90 }
env.ActionButton_UpdateCooldown(a)
assert(a.FlareUI_OnCD and a.icon.desaturation == 0.25)
slot[1].cooldown, ui.time = nil, 108
a.cooldown:RunScript("OnCooldownDone")
assert(a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying() and a.icon.desaturation == 0)
a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
assert(not a.FlareUI_ReadyBurst:IsShown())
-- Show Only When Ready: see-through on a real cooldown, not on the global one, back
-- when ready; every button shows in Setup Mode
fcm.onlyReady = true
slot[1].cooldown = { isActive = true, duration = 1.5, startTime = 120 }
env.ActionButton_UpdateCooldown(a)
assert(a:GetAlpha() == 1, "the global cooldown doesn't hide it")
slot[1].cooldown = { isActive = true, duration = 8, startTime = 130 }
env.ActionButton_UpdateCooldown(a)
assert(a:GetAlpha() == 0 and a.FlareUI_ReadyHidden, "hidden on its cooldown")
bars.fcm.unlockMode = true   -- (as Setup Mode sets it, then repaints)
bars.PaintReadyAll()
assert(a:GetAlpha() == 1, "Setup Mode shows it")
bars.fcm.unlockMode = false
bars.PaintReadyAll()
assert(a:GetAlpha() == 0)
slot[1].cooldown, ui.time = nil, 140
a.cooldown:RunScript("OnCooldownDone")
assert(a:GetAlpha() == 1 and not a.FlareUI_ReadyHidden, "back when ready")
a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
-- Equipped Item Border: an equipment set's button lights while you wear that set
do
    local was, sets = slot[1], env.C_EquipmentSet
    local worn = true
    slot[1] = { kind = "equipmentset", id = "Tank" }
    env.C_EquipmentSet = {
        GetEquipmentSetID = function(name) return name == "Tank" and 3 or nil end,
        GetEquipmentSetInfo = function(id) assert(id == 3) return "Tank", 1, 3, worn end,
    }
    bars.PaintEquipped(a)
    assert(a.FlareUI_EquipPainted, "the worn set lights")
    worn = false
    bars.PaintEquipped(a)
    assert(not a.FlareUI_EquipPainted, "another set worn: dark")
    slot[1], env.C_EquipmentSet = was, sets
    bars.PaintEquipped(a)
end
-- a button faded one by one (another addon took the bar's buttons) comes back at the fade
a.FlareUI_ReadyHidden, a.FlareUI_FadeAlpha = true, 0.3
bars.PaintReady(a)
assert(math.abs(a:GetAlpha() - 0.3) < 0.01 and not a.FlareUI_ReadyHidden)
a.FlareUI_FadeAlpha = nil
a:SetAlpha(1)
fcm.onlyReady = nil
slot[1].range = false
a:UpdateAction()
assert(a.FlareUI_ColorState == "range")
bars.SetStatusPalette("custom", "blizzard")
db.colors.custom = { range = { 0.5, 0, 0, 0.5 } }
bars.RepaintStatus()
assert(a.icon.color[1] == 0.75 and a.icon.desaturation == 0.5)
bars.SetStatusPalette("disabled")
bars:Refresh()
assert(a.icon.color[1] == 1 and a.icon.desaturation == 0 and not a.FlareUI_ColorState)
-- Disabled: FlareUI paints nothing, the game's own blue (no mana) and grey (unusable) stay
slot[1].usable, slot[1].noMana = false, true
a.icon:SetVertexColor(0.5, 0.5, 1)          -- (LibActionButton's blue: the own button's icon hook leaves it)
assert(a.icon.color[1] == 0.5 and a.icon.color[2] == 0.5 and a.icon.color[3] == 1, "no mana: the game's blue")
slot[1].usable, slot[1].noMana = false, false
a.icon:SetVertexColor(0.4, 0.4, 0.4)
assert(a.icon.color[1] == 0.4 and a.icon.color[3] == 0.4 and not a.FlareUI_ColorState, "unusable: the game's grey")
-- switched off while a button is blue: Blizzard's blue takes over at once
bars.SetStatusPalette("flareui")
slot[1].usable, slot[1].noMana = false, true
a:UpdateUsable()
assert(a.FlareUI_ColorState == "mana")
bars.SetStatusPalette("disabled")
bars:Refresh()
assert(a.icon.color[1] == 0.5 and a.icon.color[3] == 1 and not a.FlareUI_ColorState, "off: Blizzard's blue")
slot[1].usable, slot[1].noMana = true, false
a:UpdateUsable()
a.icon:SetVertexColor(1, 1, 1)

-- Click-through is suspended while dragging or in Setup Mode.
cursor = "item"
send("CURSOR_CHANGED")
assert(a:IsMouseEnabled() and bars.fcm.wasDragging and wakes == 1)
cursor = nil
send("CURSOR_CHANGED")
ui:flushTimers()
assert(not a:IsMouseEnabled() and not bars.fcm.wasDragging and wakes == 2)
ns.ToggleFCMSetupMode()
assert(a:IsMouseEnabled() and refresh == 1)
ns.ToggleFCMSetupMode()
assert(not a:IsMouseEnabled() and refresh == 2)

-- Settings can be saved in combat and applied when the secure widgets can change again.
ui.combat = true
bars.TotemSizeSetting().set(nil, 125)
bars.BagBarSizeSetting().set(nil, 55)
assert(totem:GetScale() == 1 and bag:GetScale() == 1)
assert(not bars:SetFCM_UnlockMode(true))
ui.combat = false
send("PLAYER_REGEN_ENABLED")
ui:emit("PLAYER_REGEN_ENABLED")
assert(totem:GetScale() == 1.25 and bag:GetScale() == 0.55)
-- with FlareUI's own totem bar holding Blizzard's parts, Scale lays that out instead (ActionBarsSmall.lua)
do
    local laid = {}
    local def = { key = "totem" }
    ns.OwnBars = { Small = { holders = { totem = { took = true } }, BY_KEY = { totem = def },
        Layout = function(d) laid[#laid + 1] = d end } }
    bars.TotemSizeSetting().set(nil, 150)
    assert(laid[1] == def and totem:GetScale() == 1.25, "Blizzard's parked bar keeps its scale")
    ns.OwnBars.Small.holders.totem.took = nil
    bars.TotemSizeSetting().set(nil, 125)
    assert(#laid == 1 and totem:GetScale() == 1.25)
    ns.OwnBars = nil
end
-- the gryphons are Blizzard's again: FlareUI never sizes them
assert(caps.LeftEndCap:GetScale() == 1 and not ns.Gryphons)
bag:UpdateSystemSettingSize()
assert(bag:GetScale() == 0.55, "the custom bag scale follows Blizzard's layout")
bars.BagBarSizeSetting().set(nil, 45)
assert(bag:GetScale() == 0.75)

-- Keep Page 1 in Stealth (druids): the prowl bar is held too, and a button written over comes back
do
    local class, db, register = env.UnitClass, ns.db.profile.actionbars, env.RegisterStateDriver
    env.UnitClass = function() return "Druid", "DRUID" end
    local drivers = {}
    env.RegisterStateDriver = function(frame, key, value)
        if key ~= "page" then return register(frame, key, value) end
        drivers[#drivers + 1] = value
        frame:SetAttribute("state-page", value == "default" and "default" or 7)
    end
    db.keepStealthPage = true
    bars:Refresh()
    -- Prowl (Cat Form in stealth, or the game's own prowl bar) keeps Cat Form's page 7; Shadowmeld in
    -- caster form page 1; Cat Form out of stealth and other pages stay the game's
    local prowl, cat = { actionbar = 1, bonusbar = 1, stealth = true, form = 1 }, { actionbar = 1, bonusbar = 1, form = 1 }
    assert(PageFor(drivers[1], prowl) == 7 and PageFor(drivers[1], { actionbar = 1, bonusbar = 2, form = 1 }) == 7, drivers[1])
    assert(PageFor(drivers[1], { actionbar = 1, stealth = true }) == 1 and PageFor(drivers[1], cat) == "default")
    assert(PageFor(drivers[1], { actionbar = 2, bonusbar = 2, stealth = true, form = 1 }) == "default")
    assert(bars.pageCheck)
    a:SetAttribute("actionpage", 8)
    bars.CheckClassPage()
    assert(#drivers == 2, "written again")
    ui.combat = true
    bars.CheckClassPage()
    assert(#drivers == 2, "not in a fight")
    ui.combat = false
    -- Keep Page 1 On Shapeshift: Cat and Bear stay on page 1; with In Stealth, Prowl too
    db.keepFormPage = true
    bars:Refresh()
    local bear = { actionbar = 1, bonusbar = 3, form = 1 }
    assert(PageFor(drivers[#drivers], cat) == 1 and PageFor(drivers[#drivers], bear) == 1, drivers[#drivers])
    assert(PageFor(drivers[#drivers], prowl) == 1 and PageFor(drivers[#drivers], { actionbar = 1, bonusbar = 2, form = 1 }) == 1)
    db.keepStealthPage = false
    bars:Refresh()
    -- On Shapeshift alone: Cat and Bear stay on page 1, Prowl turns to the prowl page (8)
    assert(PageFor(drivers[#drivers], cat) == 1 and PageFor(drivers[#drivers], bear) == 1, drivers[#drivers])
    assert(PageFor(drivers[#drivers], prowl) == 8 and PageFor(drivers[#drivers], { actionbar = 1 }) == "default")
    db.keepFormPage = nil
    env.UnitClass, env.RegisterStateDriver = class, register
    db.keepStealthPage = false
    bars:Refresh()
end

-- a powershift leaves Forever reporting the form but no bonus bar: bar 1 pages by the
-- form itself too, Cat to 7 and Bear to 9, page keys and Prowl kept
do
    local class, db, register = env.UnitClass, ns.db.profile.actionbars, env.RegisterStateDriver
    env.UnitClass = function() return "Druid", "DRUID" end
    local drivers = {}
    env.RegisterStateDriver = function(frame, key, value)
        if key ~= "page" then return register(frame, key, value) end
        drivers[#drivers + 1] = value
    end
    local forms = { 5487 }   -- Bear first on the stance bar; Cat learnt later
    env.GetNumShapeshiftForms = function() return #forms end
    env.GetShapeshiftFormInfo = function(i) return nil, nil, nil, forms[i] end
    bars:Refresh()
    local rule = drivers[#drivers]
    -- after a powershift: the form, no bonus bar
    assert(PageFor(rule, { actionbar = 1, form = 1, nostealth = true }) == 9, rule)
    assert(PageFor(rule, { actionbar = 1, nostealth = true }) == "default", "caster form stays the game's")
    assert(PageFor(rule, { actionbar = 2, form = 1, nostealth = true }) == "default", "page keys still turn pages")
    -- Cat learnt: the clauses come again on UPDATE_SHAPESHIFT_FORMS
    forms[2] = 768
    local before = #drivers
    bars.formWatch:GetScript("OnEvent")(bars.formWatch, "UPDATE_SHAPESHIFT_FORMS")
    assert(#drivers == before + 1, "a new form: the pager again")
    bars.formWatch:GetScript("OnEvent")(bars.formWatch, "UPDATE_SHAPESHIFT_FORMS")
    assert(#drivers == before + 1, "the same forms: nothing again")
    rule = drivers[#drivers]
    assert(PageFor(rule, { actionbar = 1, form = 2, nostealth = true }) == 7, rule)
    assert(PageFor(rule, { actionbar = 1, form = 2, stealth = true }) == 8, "Prowl keeps its own page")
    -- FlareUI's own bars page every form (OB.FormsKey), Travel Form too, which adds no clause here
    do
        local own, paged, key = ns.OwnBars, 0, "cat bear"
        ns.OwnBars = { swapped = true, Active = function() return true end, FormsKey = function() return key end,
            ApplyPaging = function() paged = paged + 1 end }
        bars.formWatch:GetScript("OnEvent")(bars.formWatch, "UPDATE_SHAPESHIFT_FORMS")
        assert(paged == 1)
        bars.formWatch:GetScript("OnEvent")(bars.formWatch, "UPDATE_SHAPESHIFT_FORMS")
        assert(paged == 1, "the same forms: nothing again")
        key = "cat bear travel"
        bars.formWatch:GetScript("OnEvent")(bars.formWatch, "UPDATE_SHAPESHIFT_FORMS")
        assert(paged == 2, "Travel Form learnt: the own bars page again")
        -- a priest's Shadowform is not on the stance bar: it comes with the spells
        env.UnitClass = function() return "Priest", "PRIEST" end
        key = "shadowform"
        bars.formWatch:GetScript("OnEvent")(bars.formWatch, "SPELLS_CHANGED")
        assert(paged == 3 and bars.formWatch:IsEventRegistered("SPELLS_CHANGED"))
        bars.formWatch:GetScript("OnEvent")(bars.formWatch, "SPELLS_CHANGED")
        assert(paged == 3, "nothing learnt: nothing again")
        env.UnitClass = function() return "Druid", "DRUID" end
        ns.OwnBars = own
    end
    -- Keep Page 1 On Shapeshift: both forms hold page 1, powershift or not
    db.keepFormPage = true
    bars:Refresh()
    rule = drivers[#drivers]
    assert(PageFor(rule, { actionbar = 1, form = 2, nostealth = true }) == 1 and PageFor(rule, { actionbar = 1, form = 1, nostealth = true }) == 1, rule)
    db.keepFormPage = nil
    env.GetNumShapeshiftForms, env.GetShapeshiftFormInfo = nil, nil
    env.UnitClass, env.RegisterStateDriver = class, register
    bars:Refresh()
end

spellCount = 3
cursor = "item"
send("LEARNED_SPELL_IN_SKILL_LINE", 13)
ui:flushTimers()
assert(slot[21].id == 12 and cursor == "item")
cursor = nil
ui:emit("CURSOR_CHANGED")
assert(slot[21].id == 13 and slot[20].id == 11 and character.topRanks.Smite == 3)
-- (a freeze on level-up) a burst of learned spells is one flush, and every slot moves in
-- that flush; a fight stops the moves and its end carries them on
do
    local subtext = env.C_Spell.GetSpellSubtext
    env.C_Spell.GetSpellSubtext = function(id)
        if id == 14 then return "Rank 4" elseif id == 15 then return "Rank 5" end
        return subtext(id)
    end
    spellNames[14], spellCount = "Smite", 4
    slot[30], slot[31], slot[32] = { kind = "spell", id = 13 }, { kind = "spell", id = 13 }, { kind = "spell", id = 13 }
    send("LEARNED_SPELL_IN_SKILL_LINE", 14)
    send("LEARNED_SPELL_IN_SKILL_LINE", 14)
    assert(#ui.timers == 1, "one flush for the burst")
    ui:flushTimers()
    for _, s in ipairs({ 21, 30, 31, 32 }) do assert(slot[s].id == 14, "every slot moves in the one flush") end
    -- moves a fight stopped are placed before a newer rank is planned, so the slot ends on the newest rank
    slot[31].id = 13
    bars.rankMoves[1] = { 31, 14, 13 }
    ui.combat = true
    bars.PlaceRanks()
    assert(slot[31].id == 13, "no moves in a fight")
    ui.combat = false
    spellNames[15], spellCount = "Smite", 5
    send("LEARNED_SPELL_IN_SKILL_LINE", 15)
    ui:flushTimers()
    assert(slot[31].id == 15 and slot[30].id == 15, "the stopped move first, then the new rank")
    assert(#bars.rankMoves == 0)
    -- Update Spell Ranks turned off meanwhile: moves still queued are dropped
    bars.rankMoves[1] = { 31, 14, 15 }
    db.autoRanks = false
    bars.PlaceRanks()
    assert(slot[31].id == 15 and #bars.rankMoves == 0, "off: queued moves dropped")
    db.autoRanks = true
    env.C_Spell.GetSpellSubtext, spellNames[14], spellNames[15], spellCount = subtext, nil, nil, 3
    slot[30], slot[31], slot[32] = nil, nil, nil
    slot[21].id = 13
end

-- (12-16 audit) an item's info arriving repaints the equipped borders only when it is an item on a bar
do
    while #ui.timers > 0 do ui:flushTimers() end
    bars.barItems = { [6948] = true }
    ui:emit("GET_ITEM_INFO_RECEIVED", 2589)
    assert(#ui.timers == 0, "an item on no bar: nothing")
    ui:emit("GET_ITEM_INFO_RECEIVED", 6948)
    assert(#ui.timers == 1, "the Hearthstone on a bar: one pass")
    while #ui.timers > 0 do ui:flushTimers() end
end

-- Turning off the cosmetic options gives native art/text ownership back.
bindings.ACTIONBUTTON1, db.activeHighlight = "PAD1", false
db.flareBorders, db.buttonArt, db.equippedBorder, db.stopAutoAddSpells = false, false, false, false
bars:Refresh()
assert(a.NormalTexture:GetAlpha() == 1 and a.NormalTexture:GetAtlas() == "Default Normal" and a.NormalTexture:GetWidth() == 47)
assert(not a.SlotArt:IsShown() and a.SlotBackground:IsShown() and a.cooldown:GetCountdownFontString():GetParent() == a.cooldown)
assert(a.HotKey:GetText() == "<Pad>" and not a.FlareUI_Active:IsShown() and not b.FlareUI_EquipGlow:IsShown())
assert(cvar == "1" and not ns.db.global.autoPushSet)
assert(dbCallbacks.OnDatabaseReset)
-- Update Spell Ranks walks the controller bars' slots too, and only those that exist
do
    local seen = {}
    local pad = env.C_GamepadUI
    env.C_GamepadUI = nil
    bars.EachActionSlot(function(i) seen[#seen + 1] = i end)
    assert(#seen == 180)
    seen, env.C_GamepadUI = {}, { GetFirstGamepadActionStorageSlotIndex = function() return 181 end,
        IsValidGamepadActionStorageSlotIndex = function(i) return i <= 183 end }
    bars.EachActionSlot(function(i) seen[#seen + 1] = i end)
    assert(#seen == 183 and seen[183] == 183)
    env.C_GamepadUI = pad
end
-- range colours: only on the bars' own buttons
assert(bars.IsOurs(a) and not bars.IsOurs(env.CreateFrame("CheckButton", "GamepadActionButton1", env.UIParent)))

-- the spellbook's "not on your bars" glow with FlareUI's own bars: put right while their bar 1 shows page 1
-- in a stance (the game counts the stance's page as bar 1)
do
    local item = { spellBookItemInfo = { spellID = 77 }, elementData = { showActionBarStatus = true }, actionBarStatus = 1,
        Button = { ActionBarHighlight = { Anim = { playing = false, IsPlaying = function(self) return self.playing end,
            Stop = function(self) self.playing = false end } } } }
    function item:HasValidData() return true end
    function item:IsShown() return true end
    function item:UpdateSynchronizedAnimState(anim, on) anim.playing = on end
    env.SpellBookItemMixin = { UpdateActionBarAnim = noop }
    addonLoaded.Blizzard_PlayerSpells()
    local savedBar, savedOwn, page = env.C_ActionBar, ns.OwnBars, 1
    local inStance, slots = true, { 30 }         -- on page 3, a hidden page
    env.C_ActionBar = setmetatable({ HasBonusActionBar = function() return inStance end, HasOverrideActionBar = function() return false end,
        HasVehicleActionBar = function() return false end, HasTempShapeshiftActionBar = function() return false end,
        FindSpellActionButtons = function() return slots end, IsHighestSpellRank = function() return true end }, { __index = savedBar })
    env.C_Spell.IsSpellPassive = function() return false end
    env.Enum.ActionBarSet = { Mkb = 1 }
    env.GetActionBarPage = function() return 1 end
    env.MultiActionBar_GetBarForPage = function() return nil end
    ns.OwnBars = { Active = function() return true end, MainShownPage = function() return page end }
    env.SpellBookItemMixin.UpdateActionBarAnim(item)
    assert(item.Button.ActionBarHighlight.Anim.playing == true, "page 1 held in a stance: a spell on no shown bar glows")
    slots = { 5 }
    item.Button.ActionBarHighlight.Anim.playing = true
    env.SpellBookItemMixin.UpdateActionBarAnim(item)
    assert(item.Button.ActionBarHighlight.Anim.playing == false, "one on page 1 (shown) stops glowing")
    page = 7                                     -- the stance's own page shown: Blizzard's answer stands
    item.Button.ActionBarHighlight.Anim.playing = true
    env.SpellBookItemMixin.UpdateActionBarAnim(item)
    assert(item.Button.ActionBarHighlight.Anim.playing == true)
    env.C_ActionBar, ns.OwnBars = savedBar, savedOwn
end

-- Flash When Ready: the ready burst on a button of no Fake CM bar, only with the switch on
do
    fcm.bars.bar1.enabled = false
    bars:Refresh()
    a.FlareUI_ReadyBurst.ProcStartAnim:Stop()
    local function cooldownEnds(start)
        slot[1].cooldown = { isActive = true, duration = 8, startTime = start }
        ui.time = start
        env.ActionButton_UpdateCooldown(a)
        assert(a.FlareUI_OnCD or not db.flashReady, "watched while the switch is on")
        slot[1].cooldown, ui.time = nil, start + 8
        a.cooldown:RunScript("OnCooldownDone")
    end
    cooldownEnds(200)
    assert(not a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "off: no flash outside the Fake CM")
    db.flashReady = true
    cooldownEnds(300)
    assert(a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "on: it flashes")
    a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
    slot[1].cooldown = { isActive = true, duration = 1.5, startTime = 400 }
    ui.time = 400
    env.ActionButton_UpdateCooldown(a)
    slot[1].cooldown, ui.time = nil, 402
    a.cooldown:RunScript("OnCooldownDone")
    assert(not a.FlareUI_ReadyBurst:IsShown(), "never for the global cooldown")
    -- (12-12) an item in a fight: secret times and no isOnGCD, so only the timed span tells. A bear's flat 1.5 s
    -- global cooldown, seen ending a moment late, is no cooldown; one just over 2 s is
    local SECRET_TIME = setmetatable({}, { __index = function() error("secret") end })
    local access = env.canaccessvalue
    env.canaccessvalue = function(v) return v ~= SECRET_TIME and access(v) end
    local function itemGCD(start, seen)
        slot[1].cooldown = { isActive = true, duration = SECRET_TIME, startTime = SECRET_TIME }
        ui.time = start
        env.ActionButton_UpdateCooldown(a)
        assert(a.FlareUI_OnCD, "a secret cooldown is watched")
        slot[1].cooldown, ui.time = nil, start + seen
        a.cooldown:RunScript("OnCooldownDone")
    end
    itemGCD(450, 1.6)
    assert(not a.FlareUI_ReadyBurst:IsShown(), "a global cooldown timed a little long: no flash")
    itemGCD(460, 2.1)
    assert(a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "over 2 s: a real cooldown, it flashes")
    a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
    -- (Kelvan 12-12, again) three global cooldowns back to back, 1.5 s each: the item's lock runs 4.5 s as one
    -- and ends with the last one. The global cooldown's own times can be read: no flash
    -- (ActionBars.lua keeps its own C_Spell: the function is swapped on that table)
    local spell = env.C_Spell
    local getCooldown = spell.GetSpellCooldown
    local gcd = { isActive = false, startTime = 0, duration = 0 }
    spell.GetSpellCooldown = function(id)
        if id == ns.GCD_SPELL then return gcd end
        return getCooldown and getCooldown(id)
    end
    local function gcdStarts(at)
        gcd.isActive, gcd.startTime, gcd.duration = true, at, 1.5
        ui.time = at
        ui:emit("SPELL_UPDATE_COOLDOWN")
    end
    slot[1].cooldown = { isActive = true, duration = SECRET_TIME, startTime = SECRET_TIME }
    gcdStarts(470)
    env.ActionButton_UpdateCooldown(a)
    gcdStarts(471.5)
    gcdStarts(473)
    gcd.isActive, gcd.startTime, gcd.duration = false, 0, 0
    slot[1].cooldown, ui.time = nil, 474.55
    a.cooldown:RunScript("OnCooldownDone")
    assert(not a.FlareUI_ReadyBurst:IsShown(), "global cooldowns back to back: no flash")
    -- a real cooldown ending with no global cooldown near: it flashes
    itemGCD(480, 6)
    assert(a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "a real cooldown away from a global cooldown's end: it flashes")
    a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
    spell.GetSpellCooldown = getCooldown
    env.canaccessvalue = access
    -- Minimum Cooldown: an 8 s cooldown stays quiet at 10 s, flashes again at Any
    db.flashMinimum = "10"
    a.FlareUI_ReadyBurst.ProcStartAnim:Stop()
    cooldownEnds(500)
    assert(not a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "shorter than Minimum Cooldown: no flash")
    db.flashMinimum = "0"
    cooldownEnds(600)
    assert(a.FlareUI_ReadyBurst.ProcStartAnim:IsPlaying(), "Any: it flashes")
    a.FlareUI_ReadyBurst.ProcStartAnim:RunScript("OnFinished")
    db.flashMinimum = nil
    db.flashReady = nil
    fcm.bars.bar1.enabled = true
    bars:Refresh()
end
-- Show Spell Rank: a spell below its best rank shows the rank in the Counts font; the best rank and
-- the switch off show nothing
do
    local was, forgot = slot[1], 0
    ns.RadialMenu = { LowRank = function(id) if id == 11 then return 1, "Rank 1" end end,
        ForgetRanks = function() forgot = forgot + 1 end }
    slot[1] = { kind = "spell", id = 11 }
    bars.PaintRank(a)
    assert(not a.FlareUI_Rank, "off: nothing made")
    db.showSpellRank = true
    bars.PaintRankAll()
    assert(a.FlareUI_Rank:IsShown() and tostring(a.FlareUI_Rank:GetText()) == "1" and a.FlareUI_Rank:GetFont() == "Fonts/Test Font")
    slot[1] = { kind = "spell", id = 12 }
    bars.PaintRank(a)
    assert(not a.FlareUI_Rank:IsShown(), "the best rank shows nothing")
    slot[1] = { kind = "spell", id = 11 }
    ui:emit("SPELLS_CHANGED")
    ui:flushTimers()
    assert(forgot == 1 and a.FlareUI_Rank:IsShown(), "a rank learned: read again")
    db.showSpellRank = nil
    bars.PaintRankAll()
    assert(not a.FlareUI_Rank:IsShown())
    slot[1], ns.RadialMenu = was, nil
end
-- Cooldown Numbers font: a size, or Automatic (0) keeping the game's size
do
    local countdown = a.cooldown:GetCountdownFontString()
    ns.SetFontUnscaled = function(widget, ...) widget:SetFont(...) end
    db.cooldownFont = { face = "Cool", size = 18, flags = "OUTLINE" }
    bars:Refresh()
    local path, size = countdown:GetFont()
    assert(path == "Fonts/Cool" and size == 18, tostring(size))
    db.cooldownFont.size = 0
    bars:Refresh()
    path, size = countdown:GetFont()
    assert(path == "Fonts/Cool" and size == 12, "Automatic: the game's size, read before the first change")
    db.cooldownFont, ns.SetFontUnscaled = nil, nil
end

-- FlareUI's own bars take the palette's range and mana colours; with Status Colours off, Blizzard's
do
    local savedOwn, updates = ns.OwnBars, 0
    local own = { config = { outOfRangeColoring = "button", colors = { range = { 0, 0, 0 }, mana = { 0, 0, 0 } } } }
    function own:UpdateConfig(config) self.config = config; updates = updates + 1 end
    ns.OwnBars = { Buttons = function(key) return key == "bar1" and { own } or nil end }
    bars.SetStatusPalette("disabled")
    bars.OwnButtonColors()
    assert(own.config.colors.range[1] == 0.8 and own.config.colors.mana[1] == 0.5 and updates == 1, "off: Blizzard's colours")
    assert(own.config.outOfRangeColoring == "hotkey", "off: out of range reddens only the keybind")
    bars.OwnButtonColors()
    assert(updates == 1, "nothing changed: no update")
    bars.SetStatusPalette("flareui")
    bars.OwnButtonColors()
    assert(own.config.colors.range[1] == 1 and own.config.colors.mana[1] == 0.25 and updates == 2, "on: FlareUI's colours")
    assert(own.config.outOfRangeColoring == "button", "on: the whole icon")
    ns.OwnBars = savedOwn
end

-- (12-16) own bars paged in this frame (the first swap): Refresh doesn't page them again; a later frame does
do
    local saved, pages = ns.OwnBars, 0
    ns.OwnBars = { Active = function() return true end, swapped = true, pagedAt = env.GetTime(),
        ApplyPaging = function() pages = pages + 1 end }
    bars:Refresh()
    assert(pages == 0, "paged this frame: not again")
    ns.OwnBars.pagedAt = nil
    bars._refreshedAt = nil
    bars:Refresh()
    assert(pages == 1, "not paged yet: paged")
    ns.OwnBars = saved
end

print("PASS: action bar skins, bindings, status, cooldowns, click-through, deferred settings and spell ranks")
