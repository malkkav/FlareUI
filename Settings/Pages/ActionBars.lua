local _, ns = ...
local L = ns.L
local S = ns.Settings

--------------------------------------------------
-- ACTION BARS
-- Settings for Modules/ActionBars.lua, Visibility.lua and XPBar.lua; per-bar visibility and fading
-- live in Edit Mode.
--------------------------------------------------
local function Refresh()
    if ns.ActionBars and ns.ActionBars.Refresh then ns.ActionBars:Refresh() end
    if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
end

S:Module{
    key = "ab", group = "combat", order = 10, enabled = "actionbars.enabled",
    -- the XP Bar has its own tab, "xp"; Hide Bars sits at the bottom of Settings
    tabs = { { key = "settings" }, { key = "xp" }, { key = "fcm" }, { key = "fonts" } },
    -- Blizzard's bars: no FlareUI frame to select, so plain Edit Mode
    editMode = function() return nil end,
    -- the XP bar is FlareUI's own frame; each bar's fade settings sit in Blizzard's bar dialogs
    editFrames = { function() return _G.FlareUI_XPBar end },
    editSystems = function() return ns.Visibility and ns.Visibility.EditSystems and ns.Visibility:EditSystems() or {} end,
    -- another action bar addon in charge: FlareUI's own bars stay off and the page says why (Compat.lua)
    banner = function()
        local other = ns.OwnBars and ns.OwnBars.OtherAddon and ns.OwnBars.OtherAddon()
        if other then return S:ModuleText("ab", "banner"):format(other) end
        -- the Gamepad UI keeps Blizzard's controller bars (ActionBarsOwn.lua OB.Wanted)
        if ns.IsGamepadUI() then return S:ModuleText("ab", "banner2") end
    end,
}

-- three sections: Buttons, Behaviour, Hide Bars. Switches about one thing are one tick-list
-- dropdown (None first), so every section fills its rows: Button Text, Button Effects and Spells keep each
-- switch's saved key and value (Toggles below). The rest sit in pairs.
local function OwnApply() if ns.OwnBars and ns.OwnBars.ApplyButtonOptionsAll then ns.OwnBars.ApplyButtonOptionsAll() end end

-- a tick-list over saved switches: { token, path, invert } each (invert: saved as the hide value)
local function Toggles(list)
    local tokens = {}
    for i, t in ipairs(list) do tokens[i] = t[1] end
    local spec = { exclusive = { "none" }, tokens = tokens, empty = "none" }
    local choices = { "none", { divider = true } }
    for _, token in ipairs(tokens) do choices[#choices + 1] = token end
    local function Value(read)
        local on = {}
        for _, t in ipairs(list) do
            local v = read("actionbars." .. t[2])
            if v == nil then v = S:DefaultPath("actionbars." .. t[2]) end   -- (never saved: its default)
            if t[3] then v = not v end
            if v then on[#on + 1] = t[1] end
        end
        return #on > 0 and table.concat(on, ",") or "none"
    end
    return {
        kind = "dropdown", toggles = spec, choices = choices,
        get = function() return Value(function(path) return S:GetPath(path) end) end,
        set = function(v)
            local on = ns.Conditions.Set(v, spec)
            for _, t in ipairs(list) do
                local value = on[t[1]] and true or false
                if t[3] then value = not value end
                S:SetPath("actionbars." .. t[2], value)
            end
        end,
        resetValue = function() return Value(function(path) return S:DefaultPath(path) end) end,
    }
end
local function Row(spec, extra)
    for k, v in pairs(extra) do spec[k] = v end
    S:Row(spec)
end

-- BUTTONS: Pick Your Colours, Button Text, Button Effects, Button Scale (Blizzard's bars), Skin Action Bars | Button Backdrop Art
S:Row{ key = "ab.statusPick", section = "ab.buttonAppearance", kind = "button", lead = true, buttonText = L["Pick Your Colours"],
    apply = function() if ns.ColorPicker then ns.ColorPicker.Open("ab") end end }
-- Keybind and Macro Name: on by default, saved inverted as the hide values; Spell Rank (off): ActionBars.PaintRank.
-- Clean Keybinds (on): the short key names, ActionBars.lua UpdateHotkeyText; does nothing without Keybind
Row(Toggles({ { "keybind", "hideHotkeys", true }, { "clean", "cleanHotkeys" }, { "macro", "hideMacroText", true },
              { "rank", "showSpellRank" } }),
    { key = "ab.buttonTextShow", section = "ab.buttonAppearance",
      apply = function()
          Refresh()
          if ns.ActionBars and ns.ActionBars.PaintRankAll then ns.ActionBars.PaintRankAll() end
          -- (the Cooldown Manager's Show Keybinds follow Clean Keybinds)
          if ns.CooldownManager and ns.CooldownManager.Refresh then ns.CooldownManager:Refresh() end
      end })
-- Casting Animations: FlareUI's own bars only (OB.ApplyButtonOptions)
Row(Toggles({ { "procGlow", "procGlow" }, { "activeHighlight", "activeHighlight" }, { "equippedBorder", "equippedBorder" },
              { "castAnimations", "castAnimations" } }),
    { key = "ab.buttonEffects", section = "ab.buttonAppearance",
      apply = function()
          Refresh()
          if ns.ProcGlow then ns.ProcGlow:Refresh() end
          OwnApply()
      end })
-- Cooldown Flash: Off, or a flash as a cooldown of at least this many seconds ends ("0": any). Saved as the
-- Flash When Ready switch (flashReady) and its shortest cooldown (flashMinimum): ActionBars.lua OnUpdateCooldown, FlashSpan
S:Row{ key = "ab.cooldownFlash", kind = "choice", section = "ab.buttonAppearance",
    choices = { "off", "0", "10", "30", "60", "120" }, apply = Refresh,
    get = function()
        if not S:GetPath("actionbars.flashReady") then return "off" end
        local v = tostring(S:GetPath("actionbars.flashMinimum") or "0")
        for _, c in ipairs({ "0", "10", "30", "60", "120" }) do if c == v then return v end end
        return "0"
    end,
    set = function(v)
        S:SetPath("actionbars.flashReady", v ~= "off")
        if v ~= "off" then S:SetPath("actionbars.flashMinimum", v) end
    end,
    resetValue = function() return "off" end }
-- every button's scale
local SCALES = {}
-- in half-percent steps; kept as tenths of a percent so no float drifts
for tenths = 700, 1500, 5 do
    local percent = tenths / 10
    SCALES[#SCALES + 1] = { tenths / 1000, (percent % 1 == 0 and ("%d"):format(percent) or ("%.1f"):format(percent)) .. "%" }
end
-- FlareUI's own bars set it per bar in Edit Mode: the slider stays for Blizzard's bars only
S:Row{ key = "ab.buttonScale", kind = "range", section = "ab.buttonAppearance", choices = SCALES, apply = Refresh,
    hidden = function() return ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() or false end,
    get = function()
        local v = tonumber(S:GetPath("actionbars.buttonScale")) or 1.11
        return math.floor(v * 200 + 0.5) * 5 / 1000
    end,
    set = function(v) S:SetPath("actionbars.buttonScale", v) end,
    resetValue = function() return S:DefaultPath("actionbars.buttonScale") end }
S:Row{ key = "ab.flareBorders", section = "ab.buttonAppearance", path = "actionbars.flareBorders", apply = Refresh, half = true }
S:Row{ key = "ab.buttonArt", section = "ab.buttonAppearance", path = "actionbars.buttonArt", apply = Refresh, half = true }

-- BEHAVIOUR: Spells, Keep Page 1 (Blizzard's bars), Collapsible Micro Menu | Collapsible Bag Bar
-- Right-Click Self-Cast: FlareUI's own bars only (OB.ApplyButtonOptions)
Row(Toggles({ { "stopAutoAdd", "stopAutoAddSpells" }, { "autoRanks", "autoRanks" }, { "rightClickSelfCast", "rightClickSelfCast" } }),
    { key = "ab.spells", section = "ab.spellBehavior",
      apply = function()
          Refresh()
          if ns.ActionBars and ns.ActionBars.CatchUpRanks then ns.ActionBars:CatchUpRanks() end
          OwnApply()
      end })

-- Keep Page 1: In Stealth (keepStealthPage: rogues, druids' Prowl), In Stances (noStancePaging: warriors)
-- and On Shapeshift (keepFormPage: druids' Cat and Bear) as toggles, shown to every class
local KEEP_PAGE = { { "stealth", "keepStealthPage" }, { "stances", "noStancePaging" }, { "shapeshift", "keepFormPage" } }
local KEEP_SPEC = { exclusive = { "none" }, tokens = { "stealth", "stances", "shapeshift" }, empty = "none" }
local function KeepValue(read)
    local on = {}
    for _, k in ipairs(KEEP_PAGE) do if read(k[2]) then on[#on + 1] = k[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
-- FlareUI's own bars set bar 1's pages in its Edit Mode (Behaviour), which reads these switches until picked
S:Row{ key = "ab.keepPage", kind = "dropdown", section = "ab.spellBehavior", toggles = KEEP_SPEC, apply = Refresh,
    hidden = function() return ns.OwnBars and ns.OwnBars.Active and ns.OwnBars.Active() or false end,
    choices = { "none", { divider = true }, "stealth", "stances", "shapeshift" },
    get = function() return KeepValue(function(key) return S:GetPath("actionbars." .. key) end) end,
    set = function(v)
        local on = ns.Conditions.Set(v, KEEP_SPEC)
        for _, k in ipairs(KEEP_PAGE) do S:SetPath("actionbars." .. k[2], on[k[1]] and true or false) end
    end,
    resetValue = function() return KeepValue(function(key) return S:DefaultPath("actionbars." .. key) end) end }

-- the micro menu and the bag bar (a folded bar needs the frame gone anyway)
S:Row{ key = "ab.borderlessMenu", section = "ab.spellBehavior", path = "actionbars.borderlessMenu", apply = Refresh, half = true }
S:Row{ key = "ab.collapsibleBags", section = "ab.spellBehavior", path = "actionbars.collapsibleBags", apply = Refresh, half = true }


-- the FlareUI XP Bar. One Style choice over the saved switch: Off (Blizzard's bars,
-- saved as enabled = false), Single, Split (the default) or Double (XPBar.lua XPB.Style).
-- Off leaves Blizzard's bars alone, so going to or from Off asks for a reload; the other three change
-- at once. The rows below grey out while it's Off (no indent).
local function XPRefresh() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end
local function XPOff() return S:GetPath("actionbars.xpbar.enabled") == false end
local xpStartOff   -- Off at the session's start (the first change records it), for the reload footer
S:Row{ key = "ab.xpBar", tab = "xp", kind = "choice", lead = true, choices = { "off", "single", "split", "double" }, noReset = true, reloadNote = true,   -- (only to or from Off; the meta line says so)
    get = function()
        if XPOff() then return "off" end
        local v = S:GetPath("actionbars.xpbar.style")
        return (v == "single" or v == "double") and v or "split"
    end,
    set = function(v)
        if xpStartOff == nil then xpStartOff = XPOff() end
        S:SetPath("actionbars.xpbar.enabled", v ~= "off")
        if v ~= "off" then S:SetPath("actionbars.xpbar.style", v) end
    end,
    apply = function(v)
        S:TrackReload("ab.xpBar", v == "off", xpStartOff)
        if v ~= "off" then XPRefresh() end
    end }
-- one column, three sections (copy doc): Look (Bar Style, XP Bar Colours, Bar Texture, Border, Separators),
-- Content (Quest XP, Show Pet XP), Text (XP Text, Show Tooltip)
-- Bar Texture and Border (from its Edit Mode dialog): the bar's fill and its frame
S:Row{ key = "ab.xpTexture", tab = "xp", kind = "choice", path = "actionbars.xpbar.texture", disabled = XPOff,
    choices = function() return ns.XPBar and ns.XPBar.LookChoices and ns.XPBar.LookChoices("texture") or {} end,
    resetValue = function() return ns.XPBar and ns.XPBar.DEFAULT_TEXTURE end,
    apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end }
S:Row{ key = "ab.xpBorder", tab = "xp", kind = "choice", path = "actionbars.xpbar.border", disabled = XPOff,
    choices = function() return ns.XPBar and ns.XPBar.LookChoices and ns.XPBar.LookChoices("border") or {} end,
    resetValue = function() return ns.XPBar and ns.XPBar.DEFAULT_BORDER end,
    apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end }
-- one choice for both settings: Off clears questXP, the rest set it and pick the quests counted
S:Row{ key = "ab.xpQuest", tab = "xp", kind = "choice", choices = { "off", "all", "done", "zone" }, disabled = XPOff,
    get = function()
        if not S:GetPath("actionbars.xpbar.questXP") then return "off" end
        return S:GetPath("actionbars.xpbar.questXPMode") or "done"
    end,
    set = function(v)
        S:SetPath("actionbars.xpbar.questXP", v ~= "off")
        if v ~= "off" then S:SetPath("actionbars.xpbar.questXPMode", v) end
    end,
    apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end }
-- XP Text: one dropdown, as the unit frames' Bar Text with one spot in the middle.
-- Show Always or Show On Mouseover (one of the two, ticking one unticks the other), then any of
-- Percent, Value, Max and Remaining, joined by " / ". It took over XP Text Visibility and the old
-- one-choice XP Text (XPBar.lua XPB.TextValue reads them until this is set).
S:Row{ key = "ab.xpText", tab = "xp", kind = "dropdown", disabled = XPOff,
    choices = { "always", "hover", { divider = true }, "percent", "value", "max", "remaining" },
    toggles = ns.XPBar and ns.XPBar.TEXT_SPEC,
    get = function() return ns.XPBar and ns.XPBar.TextValue() or "hover,value,max" end,
    set = function(v) if ns.XPBar then ns.XPBar.SetTextValue(v) end end,
    resetValue = function() return "hover,value,max" end,
    apply = XPRefresh }
S:Row{ key = "ab.xpRestStyle", tab = "xp", kind = "choice", disabled = XPOff,
    choices = { "original", "stripes" },
    get = function() return S:GetPath("actionbars.xpbar.restStyle") == "stripes" and "stripes" or "original" end,
    set = function(v) S:SetPath("actionbars.xpbar.restStyle", v) end,
    resetValue = function() return "original" end,
    apply = XPRefresh }
-- Separators (saved as bubbles): Off, 10 or 20; the old switch saved true for 20, so true still reads as 20
S:Row{ key = "ab.xpBubbles", tab = "xp", kind = "choice", choices = { "off", "10", "20" }, disabled = XPOff,
    get = function()
        local v = S:GetPath("actionbars.xpbar.bubbles")
        if v == true or v == 20 then return "20" end
        if v == 10 then return "10" end
        return "off"
    end,
    set = function(v) S:SetPath("actionbars.xpbar.bubbles", tonumber(v) or false) end,
    resetValue = function() return "off" end,
    apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end }
-- every colour the XP bar paints, in the colour window: under Bar Style, as Pick Your Colours buttons lead their section
S:Row{ key = "ab.xpColors", tab = "xp", kind = "button", lead = true,
    buttonText = L["Pick Your Colours"], disabled = XPOff,
    apply = function() if ns.ColorPicker then ns.ColorPicker.Open("xp") end end }
-- Show Tooltip: the XP, rested and quest details on mouseover
-- Show Pet XP, Show Tooltip. Pet XP sits in the second section: greyed on Single, which has none
S:Row{ key = "ab.xpPet", tab = "xp", path = "actionbars.xpbar.petXP", apply = XPRefresh, half = true,
    disabled = function() return XPOff() or S:GetPath("actionbars.xpbar.style") == "single" end }
-- Watch Gained Reputation (12-18, #325): the watched faction follows your last gain; Show Pet XP's partner
S:Row{ key = "ab.xpWatchRep", tab = "xp", path = "actionbars.xpbar.watchGained", apply = XPRefresh, half = true,
    disabled = XPOff }
S:Row{ key = "ab.xpTooltip", tab = "xp", path = "actionbars.xpbar.tooltip", disabled = XPOff }

-- Hide Blizzard elements (also removed from Edit Mode): the last section of the Settings tab
local function Hide(key, path)
    S:Row{ key = "ab." .. key, path = "visibility." .. path, apply = Refresh, section = "ab.hideBlizzardElements", half = true }
end
Hide("hideMicroMenu", "hideMicroMenu")
Hide("hideBagBar", "hideBagBar")
Hide("hidePetBar", "hidePetBar")
Hide("hideStanceBar", "hideStanceBar")
Hide("hideTotemBar", "hideTotemBar")
Hide("hidePossessBar", "hidePossessBar")

-- Fake Cooldown Manager tab: no switch, it is on while any bar is picked. First a note on what it is and
-- how to fill it, a section of its own above the bars
S:Row{ key = "ab.fcmNote", kind = "text", noTitle = true, tab = "fcm", section = "ab.fcmAbout" }
-- Bars: the eight bar switches (fcm.bars.barN.enabled) ticked in one dropdown, leading the section
local FCM_BARS = { "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
local FCM_SPEC = { exclusive = { "none" }, tokens = FCM_BARS, empty = "none" }
do
    local choices = { "none", { divider = true }, "bar1", "bar2", "bar3", "bar4", "bar5", "bar6", "bar7", "bar8" }
    S:Row{ key = "ab.fcmBars", kind = "dropdown", tab = "fcm", section = "ab.fakeCooldownManager", lead = true,
        toggles = FCM_SPEC, choices = choices, apply = Refresh,
        get = function()
            local on = {}
            for _, bar in ipairs(FCM_BARS) do if S:GetPath("fcm.bars." .. bar .. ".enabled") then on[#on + 1] = bar end end
            return #on > 0 and table.concat(on, ",") or "none"
        end,
        set = function(v)
            local on = ns.Conditions.Set(v, FCM_SPEC)
            for _, bar in ipairs(FCM_BARS) do S:SetPath("fcm.bars." .. bar .. ".enabled", on[bar] and true or false) end
        end,
        resetValue = function() return "none" end }
end
S:Row{
    -- toggles as on the bars (ns.Conditions), Mouseover one of them: nothing ticked is Always
    key = "ab.fcmShow", kind = "dropdown", tab = "fcm", path = "fcm.show", section = "ab.fakeCooldownManager",
    -- (the same order as the bars' list: In an Instance after In a Group)
    choices = { "always", { divider = true }, "mouseover", "combat", "nocombat", "casting", "hastarget", "attackable", "ingroup", "instance", "pvp", "unmounted", "city", "notcity" }, apply = Refresh,
    toggles = { exclusive = { "always" }, tokens = ns.Conditions.MOUSE_TOKENS, legacy = ns.Conditions.BAR_LEGACY, empty = "always" },
    -- greyed with no bar picked, as Setup Mode
    disabled = function() return not ns.FCMActive() end,
}
-- Show Only When Ready (off): a Fake CM button on cooldown is see-through until it is ready (ActionBars.PaintReady)
S:Row{
    key = "ab.fcmOnlyReady", tab = "fcm", path = "fcm.onlyReady", section = "ab.fakeCooldownManager", apply = Refresh,
    disabled = function() return not ns.FCMActive() end,
}
S:Row{
    key = "ab.fcmSetup", kind = "button", tab = "fcm", center = true, section = "ab.fakeCooldownManager", gapAbove = 12,
    disabled = function() return not ns.FCMActive() end,
    apply = function() if ns.ToggleFCMSetupMode then ns.ToggleFCMSetupMode() end end,
}

S:FontRows{ module = "ab", tab = "fonts", section = "ab.fonts", apply = Refresh, fonts = {
    { key = "keybinds", path = "actionbars.hotkeyFont" },
    { key = "count", path = "actionbars.countFont" },
    { key = "macro", path = "actionbars.macroFont" },
    { key = "cooldown", path = "actionbars.cooldownFont", autoSize = true },
} }
-- the XP bar's numbers in a section of their own
S:FontRows{ module = "ab", tab = "fonts", section = "ab.fontsXp",
    apply = function() if ns.XPBar and ns.XPBar.Refresh then ns.XPBar:Refresh() end end, fonts = {
    { key = "xp", path = "actionbars.xpFont" },
} }
