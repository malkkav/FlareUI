local _, ns = ...
local S = ns.Settings

--------------------------------------------------
-- TOOLTIPS
-- Settings for Modules/Tooltips.lua.
--------------------------------------------------
local function Refresh()
    if ns.Tooltips and ns.Tooltips.Refresh then ns.Tooltips:Refresh() end
end

-- one value written to several saved keys
local function Both(keys)
    return {
        get = function() return S:GetPath(keys[1]) end,
        set = function(value) for _, key in ipairs(keys) do S:SetPath(key, value) end end,
    }
end

S:Module{ key = "tt", group = "interface", order = 20, enabled = "tooltips.enabled", tabs = { { key = "settings" }, { key = "tweaks" }, { key = "fonts" } } }

-- SETTINGS TAB: Look, then Position (where each kind sits), then Visibility (when each
-- kind shows). The Tweaks tab holds the content switches.

-- LOOK first (above Position)
local SCALES = {}
for i = 5, 15 do SCALES[#SCALES + 1] = { i / 10, (i * 10) .. "%" } end
S:Row{ key = "tt.scale", kind = "range", path = "tooltips.scale", choices = SCALES, apply = Refresh }
S:Row{ key = "tt.opacity", kind = "range", path = "tooltips.opacity", choices = S:OpacityChoices(), apply = Refresh }
-- POSITION: Tooltip Corner (which corner of the HUD Tooltip box the tooltip grows from, ApplyAnchor),
-- registered after Look so its section comes second
S:Row{ key = "tt.corner", kind = "choice", path = "tooltips.corner", apply = Refresh,
    choices = { "auto", "BOTTOMRIGHT", "BOTTOMLEFT", "TOPRIGHT", "TOPLEFT" } }
-- (Health Bar is content: on the Content tab; see Tweak below)
-- Off, Below the tooltip or Inside it, and under a line Health Numbers: over
-- hideHealthBar + healthBarPlace + healthBarNumbers. Health Numbers alone turns the bar on, Below.
local HEALTH_SPEC = { exclusive = { "off" }, tokens = { "below", "inside", "numbers" }, rivals = { below = "inside", inside = "below" }, empty = "off" }
local function HealthValue(read)
    if read("tooltips.hideHealthBar") then return "off" end
    local value = read("tooltips.healthBarPlace") == "inside" and "inside" or "below"
    if read("tooltips.healthBarNumbers") then value = value .. ",numbers" end
    return value
end
S:Row{ key = "tt.healthBar", kind = "dropdown", apply = Refresh, tab = "tweaks", toggles = HEALTH_SPEC,
    choices = { "off", "below", "inside", { divider = true }, "numbers" },
    get = function() return HealthValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local set = (value == nil or value == "" or value == "off") and {} or ns.Conditions.Set(value, HEALTH_SPEC)
        local on = set.below or set.inside or set.numbers
        S:SetPath("tooltips.hideHealthBar", not on)
        if not on then return end
        S:SetPath("tooltips.healthBarPlace", set.inside and "inside" or "below")
        S:SetPath("tooltips.healthBarNumbers", set.numbers and true or false)
    end,
    resetValue = function() return HealthValue(function(p) return S:DefaultPath(p) end) end }

-- MOUSEOVER: one dropdown of toggles. All Tooltips or None clear the rest; ticking kinds
-- picks only those (each an exception to the main switch, Tooltips.lua TIP.SetKindMouseover); all six
-- ticked is All Tooltips again. Saved in tooltips.mouseover + tooltips.mouseoverKinds.
local KINDS = { "world", "frames", "bars", "auras", "groupAuras", "other" }
-- Out of Combat: a tick under its own divider that All Tooltips and None never clear
-- (spec.keep); in a fight every tooltip goes back to Blizzard's spot (TIP.AtCursor). tooltips.mouseoverOutOfCombat
local MOUSE_SPEC = { exclusive = { "all", "none" }, tokens = KINDS, empty = "none", keep = { outOfCombat = true } }
S:Row{ key = "tt.mouseover", kind = "dropdown", apply = Refresh, toggles = MOUSE_SPEC,
    choices = { "none", "all", { divider = true }, "world", "frames", "bars", "auras", "groupAuras", "other", { divider = true }, "outOfCombat" },
    resetValue = function() return "none" end,
    get = function()
        local TIP = ns.Tooltips
        if not (TIP and TIP.Mouseover) then return "none" end
        local on = {}
        for _, kind in ipairs(KINDS) do if TIP.Mouseover(kind) then on[#on + 1] = kind end end
        local value = #on == #KINDS and "all" or (#on > 0 and table.concat(on, ",") or "none")
        if S:GetPath("tooltips.mouseoverOutOfCombat") then value = value .. ",outOfCombat" end
        return value
    end,
    set = function(value)
        local TIP = ns.Tooltips
        if not (TIP and TIP.SetMouseover) then return end
        local rest, kept = ns.Conditions.SplitKeep(value, MOUSE_SPEC)
        S:SetPath("tooltips.mouseoverOutOfCombat", #kept > 0 or nil)
        value = rest
        local set = ns.Conditions.Set(value, MOUSE_SPEC)
        local count = 0
        for _, kind in ipairs(KINDS) do if set[kind] then count = count + 1 end end
        if value == "all" or count == #KINDS then TIP.SetMouseover(true) return end
        TIP.SetMouseover(false)
        for _, kind in ipairs(KINDS) do if set[kind] then TIP.SetKindMouseover(kind, true) end end
    end }
-- how far from the pointer a mouseover tooltip sits, in pixels (TIP.CursorOffset)
local OFFSETS = {}
for i = -50, 50, 2 do OFFSETS[#OFFSETS + 1] = { i, tostring(i) } end
-- greyed while Mouseover is None: no tooltip sits at the pointer then
local function NoMouseover()
    local TIP = ns.Tooltips
    if not (TIP and TIP.Mouseover) then return true end
    for _, kind in ipairs(KINDS) do if TIP.Mouseover(kind) then return false end end
    return true
end
S:Row{ key = "tt.cursorX", kind = "range", half = true, path = "tooltips.cursorX", choices = OFFSETS, apply = Refresh, disabled = NoMouseover, needs = "tt.mouseover" }
S:Row{ key = "tt.cursorY", kind = "range", half = true, path = "tooltips.cursorY", choices = OFFSETS, apply = Refresh, disabled = NoMouseover, needs = "tt.mouseover" }

-- VISIBILITY: when each kind of tooltip shows; never greyed: Shift shows a hidden tooltip.
-- Two columns, the same order as the Mouseover switches.
local SHOW = { "never", "always", "combat" }   -- (Never first: Off first)
local function Show(key, path, apply)
    local row = { key = key, kind = "choice", half = true, choices = SHOW, apply = apply or Refresh }
    if type(path) == "table" then row.get, row.set = path.get, path.set else row.path = path end
    S:Row(row)
end
local world = Both({ "tooltips.visibility.worldUnits", "tooltips.visibility.worldObjects" })
Show("tt.showWorld", world)
Show("tt.showFrames", "tooltips.visibility.frameUnits")
Show("tt.showBars", "tooltips.visibility.actionBars")
Show("tt.showAuras", "tooltips.visibility.auras")
-- party and raid aura icons only take the mouse when this lets them (PartyFrames.lua)
Show("tt.showGroupAuras", "tooltips.visibility.groupAuras",
    function() if ns.PartyFrames and ns.PartyFrames.ApplyAuraMouse then ns.PartyFrames.ApplyAuraMouse(true) end end)
Show("tt.showOther", "tooltips.visibility.other")

-- TWEAKS TAB: in pairs: units (borders, names, target and threat, guild, faction), then IDs, then items
local ids = Both({ "tooltips.showItemID", "tooltips.showSpellID" })
local borders = Both({ "tooltips.borderByReaction", "tooltips.borderByClass", "tooltips.borderByQuality" })
local function Tweak(row) row.half = true; row.tab = "tweaks"; S:Row(row) end
-- Coloured Borders | Class-Coloured Names: the look, on the first tab with Scale and Background Opacity
S:Row{ key = "tt.borders", half = true, get = borders.get, set = borders.set, apply = Refresh }
S:Row{ key = "tt.classNames", half = true, apply = Refresh,
    get = function() return S:GetPath("tooltips.nameColor") == "class" end,
    set = function(on) S:SetPath("tooltips.nameColor", on and "class" or "none") end }
-- Guild: Off, Name or Name and Rank, one choice over Show Guild Name (on unless false) and Show Guild Ranks
S:Row{ key = "tt.guild", kind = "choice", tab = "tweaks", choices = { "off", "name", "rank" }, apply = Refresh,
    get = function()
        if S:GetPath("tooltips.showGuild") == false then return "off" end
        return S:GetPath("tooltips.showGuildRank") and "rank" or "name"
    end,
    set = function(v)
        S:SetPath("tooltips.showGuild", v ~= "off")
        S:SetPath("tooltips.showGuildRank", v == "rank")
    end,
    resetValue = function()
        if S:DefaultPath("tooltips.showGuild") == false then return "off" end
        return S:DefaultPath("tooltips.showGuildRank") and "rank" or "name"
    end }
Tweak{ key = "tt.showPvP", path = "tooltips.showPvP", apply = Refresh }
Tweak{ key = "tt.showFaction", path = "tooltips.showFaction", apply = Refresh }
Tweak{ key = "tt.showTarget", path = "tooltips.showTarget", apply = Refresh }
Tweak{ key = "tt.showThreat", path = "tooltips.showThreat" }
Tweak{ key = "tt.ids", get = ids.get, set = ids.set, apply = Refresh }
Tweak{ key = "tt.itemLevel", path = "tooltips.itemLevel" }
-- Simplified Item Stats: one dropdown over the switch (shortItemStats) and Healing & Damage
-- (healingDamage: off | damage | power, how "healing ... and damage ..." lines shorten). Off keeps
-- healingDamage as it was; On is shortItemStats with those lines left long.
local function ItemStatsValue(read)
    if not read("tooltips.shortItemStats") then return "off" end
    local mode = read("tooltips.healingDamage")
    return (mode == "damage" or mode == "power") and mode or "on"
end
S:Row{ key = "tt.shortItemStats", kind = "choice", tab = "tweaks", choices = { "off", "on", "damage", "power" },
    get = function() return ItemStatsValue(function(p) return S:GetPath(p) end) end,
    set = function(v)
        S:SetPath("tooltips.shortItemStats", v ~= "off")
        if v ~= "off" then S:SetPath("tooltips.healingDamage", v == "on" and "off" or v) end
    end,
    resetValue = function() return ItemStatsValue(function(p) return S:DefaultPath(p) end) end }
-- Hold Shift for Details covers the comparison, the IDs and the item level; a whole row after the
-- Show IDs | Show Item Level pair
S:Row{ key = "tt.compareShift", tab = "tweaks", path = "tooltips.compareShift", apply = Refresh }

S:FontRows{ module = "tt", tab = "fonts", section = "tt.fonts", apply = Refresh, fonts = {
    { key = "title", path = "tooltips.titleFont" },
    { key = "text", path = "tooltips.contentFont" },
} }
