local _, ns = ...
local S = ns.Settings

--------------------------------------------------
-- QUALITY OF LIFE
-- Settings for Modules/Tweaks.lua in Gameplay, Interface and Systems (Camera, Gamepad)
-- tabs (Bags & Looting is its own module, BagsLooting.lua). Options that replace Blizzard scripts
-- ask for a reload; the rest apply live.
--------------------------------------------------
local function Refresh()
    if ns.Tweaks then ns.Tweaks:Refresh() end
end

-- greys the /way row: TomTom keeps the command
local function WayTaken()
    return ns.Tweaks and ns.Tweaks.TomTomOwnsWay and ns.Tweaks:TomTomOwnsWay() or false
end

S:Module{
    key = "qol", group = "interface", order = 40, enabled = "tweaks.enabled",
    tabs = { { key = "gameplay" }, { key = "interface" }, { key = "fonts" } },
}


-- GAMEPLAY ---------------------------------------
-- three sections: Convenience, Map & Mail, Combat; a section shows where its first row registers, so keep this order
-- (Auto Accept and Auto Turn-In Quests are on the Quest Tracker page)
-- Convenience, in pairs: casting and alert sounds, fishing, the movers, NPCs, then accepting for you. Nameplate
-- Combo Points stays last: it shows alone, only with the Nameplates module off
S:Row{ key = "qol.keyDown", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.keyDown", apply = Refresh }
S:Row{ key = "qol.alerts", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.alertSounds" }
S:Row{ key = "qol.fishCast", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.fishCast", apply = Refresh }
S:Row{ key = "qol.fishSound", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.fishSound", apply = Refresh }
-- the Edit Mode movers for Blizzard's loot rolls, toasts and battleground objectives
-- (Movers.lua), on by default as before; each can be turned off
S:Row{ key = "qol.moveLootToasts", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.moveLootToasts", reload = true }
S:Row{ key = "qol.moveObjectives", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.moveObjectives", reload = true }
-- NPCs: the lone banker / vendor / trainer option, and learning everything at once
S:Row{ key = "qol.skipGossip", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.skipGossip" }
S:Row{ key = "qol.trainAll", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.trainAll", apply = Refresh }
-- accepting for you at the bottom
S:Row{ key = "qol.acceptRes", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.acceptRes" }
S:Row{ key = "qol.acceptSummon", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.acceptSummon" }
-- whose group invites are taken for you
S:Row{ key = "qol.acceptInvites", kind = "dropdown", tab = "gameplay", section = "qol.other", path = "tweaks.acceptInvites",
    toggles = { exclusive = { "none" }, tokens = { "friends", "guild" }, empty = "none" },
    choices = { "none", { divider = true }, "friends", "guild" } }
-- each worn item's enchant beside its slot on the character sheet (CharacterEnchants.lua). A toggle
-- dropdown: Off alone, then Show Enchants and Show Missing ticked together or apart; saved as "off" or the
-- ticked tokens ("show,missing"). It sorts first in the section, over the switch pairs
local ENCHANT_SPEC = { exclusive = { "off" }, tokens = { "show", "missing" }, empty = "off" }
S:Row{ key = "qol.charEnchants", kind = "dropdown", tab = "gameplay", section = "qol.other",
    toggles = ENCHANT_SPEC, choices = { "off", { divider = true }, "show", "missing" },
    get = function() return S:GetPath("tweaks.charEnchants") or "off" end,
    set = function(value)
        local on, picked = ns.Conditions.Set(value, ENCHANT_SPEC), {}
        for _, token in ipairs(ENCHANT_SPEC.tokens) do if on[token] then picked[#picked + 1] = token end end
        S:SetPath("tweaks.charEnchants", #picked > 0 and table.concat(picked, ",") or "off")
    end,
    resetValue = function() return S:DefaultPath("tweaks.charEnchants") or "off" end,
    apply = function() if ns.CharacterEnchants then ns.CharacterEnchants.Update() end end }
-- macros that name the best food, water, potion or bandage carried (SmartMacros.lua). A toggle dropdown, saved as
-- "none" or the ticked tokens. Apply(true): a macro just ticked goes on the cursor
local SMART_MACROS_SPEC = { exclusive = { "none" }, tokens = { "health", "mana", "bandage" }, empty = "none" }
S:Row{ key = "qol.smartMacros", kind = "dropdown", tab = "gameplay", section = "qol.other", toggles = SMART_MACROS_SPEC,
    choices = { "none", { divider = true }, "health", "mana", "bandage" },
    get = function() return S:GetPath("tweaks.smartMacros") or "none" end,
    set = function(value)
        local on, picked = ns.Conditions.Set(value, SMART_MACROS_SPEC), {}
        for _, token in ipairs(SMART_MACROS_SPEC.tokens) do if on[token] then picked[#picked + 1] = token end end
        S:SetPath("tweaks.smartMacros", #picked > 0 and table.concat(picked, ",") or "none")
    end,
    resetValue = function() return S:DefaultPath("tweaks.smartMacros") or "none" end,
    apply = function() if ns.SmartMacros then ns.SmartMacros.Apply(true) end end }
-- the one exception to "nameplates only on the Nameplates page": combo points under Blizzard's plates,
-- for those who keep the module off. Gone while it's on: it has its own (np.comboPoints).
S:Row{ key = "qol.plateCombo", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.plateCombo",
    apply = function() if ns.Nameplates and ns.Nameplates.ApplyCombo then ns.Nameplates.ApplyCombo() end end,
    hidden = function() return S:GetPath("nameplates.enabled") and true or false end,
    disabled = function() return ns.Nameplates and ns.Nameplates.OtherAddon and ns.Nameplates.OtherAddon() and true or false end }
-- beside it, with the same rule: Blizzard's level box hidden, the level before the name
-- (NameplateExtras.lua 3c). On applies at once; off brings the box back, the bar's width at Blizzard's next
-- layout of a plate, so switching off asks for a reload
S:Row{ key = "qol.plateLevel", half = true, tab = "gameplay", section = "qol.other", path = "tweaks.plateLevel",
    apply = function(on)
        if ns.Nameplates and ns.Nameplates.ApplyLevelBox then ns.Nameplates.ApplyLevelBox() end
        S:TrackReload("qol.plateLevel", not on, false)
    end,
    hidden = function() return S:GetPath("nameplates.enabled") and true or false end,
    disabled = function() return ns.Nameplates and ns.Nameplates.OtherAddon and ns.Nameplates.OtherAddon() and true or false end }
-- Map & Mail
-- World Map: Stop Fading While Moving, Zone Levels, Unexplored Areas and the pins (MapPins.lua) as toggles, each its own saved switch
-- (were three switches: qol.mapFade, qol.zoneLevels, qol.mapReveal). "fade" saves tweaks.mapNoFade: the old
-- tweaks.mapFade turned on a fade the game already has (Tweaks.ApplyMapFade)
local WORLD_MAP = { { "fade", "tweaks.mapNoFade" }, { "zoneLevels", "tweaks.zoneLevels" }, { "reveal", "tweaks.mapReveal" },
    { "dungeons", "tweaks.mapDungeons" }, { "flights", "tweaks.mapFlights" }, { "boats", "tweaks.mapBoats" } }
local WORLD_MAP_SPEC = { exclusive = { "none" }, empty = "none",
    tokens = { "fade", "zoneLevels", "reveal", "dungeons", "flights", "boats" } }
local function WorldMapValue(read)
    local on = {}
    for _, t in ipairs(WORLD_MAP) do if read(t[2]) then on[#on + 1] = t[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "qol.worldMap", kind = "dropdown", tab = "gameplay", section = "qol.mapMail", toggles = WORLD_MAP_SPEC,
    choices = { "none", { divider = true }, "fade", "zoneLevels", "reveal", "dungeons", "flights", "boats" },
    get = function() return WorldMapValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local on = ns.Conditions.Set(value, WORLD_MAP_SPEC)
        for _, t in ipairs(WORLD_MAP) do S:SetPath(t[2], on[t[1]] and true or false) end
    end,
    resetValue = function() return WorldMapValue(function(p) return S:DefaultPath(p) end) end,
    apply = function()
        Refresh()
        if ns.MapReveal then ns.MapReveal:Refresh() end
        if ns.MapPins then ns.MapPins:Refresh() end
    end }
S:Row{ key = "qol.way", half = true, tab = "gameplay", section = "qol.mapMail", path = "tweaks.way", reload = true, disabled = WayTaken }
S:Row{ key = "qol.mailBook", half = true, tab = "gameplay", section = "qol.mapMail", path = "tweaks.mailBook", apply = Refresh }
-- the flight list
S:Row{ key = "qol.flightDestinations", half = true, tab = "gameplay", section = "qol.mapMail", path = "tweaks.flightDestinations",
    apply = function() if ns.FlightDestinations then ns.FlightDestinations:Refresh() end end }
-- Open Flight Map at Once last, beside the flight list
S:Row{ key = "qol.taxiMap", half = true, tab = "gameplay", section = "qol.mapMail", path = "tweaks.taxiMap" }
-- Combat: the equipment set for each talent group (EquipmentSets.lua), kept per character, not in the profile
for group, key in ipairs({ "qol.setPrimary", "qol.setSecondary" }) do
    S:Row{ key = key, kind = "choice", half = true, tab = "gameplay", section = "qol.combat",
        choices = function() return ns.EquipmentSets and ns.EquipmentSets.TalentChoices() or { { "none", ns.L["None"] } } end,
        get = function() return ns.EquipmentSets and ns.EquipmentSets.TalentSet(group) or "none" end,
        set = function(value) if ns.EquipmentSets then ns.EquipmentSets.SetTalentSet(group, value) end end,
        resetValue = function() return "none" end }
end
-- Auto Wand (AutoWand.lua): an open fight holds the change back until it ends
S:Row{ key = "qol.autoWand", tab = "gameplay", section = "qol.combat", path = "tweaks.autoWand", apply = Refresh }
S:Row{ key = "qol.autoWandKeep", tab = "gameplay", section = "qol.combat", path = "tweaks.autoWandKeepModified",
    parent = "qol.autoWand", apply = Refresh }
-- Scrolling Combat Text (ScrollingText.lua); where it goes and its sizes are in Edit Mode
S:Row{ key = "qol.scrollingText", tab = "gameplay", section = "qol.combat", path = "tweaks.scrollingText", reload = true }
-- EXTRAS (tab key "interface"): Hide Clutter, then Camera and Controller
-- the raid manager, which works with Quality of Life off (ignoreModule).
local function BarsRefresh()
    if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
end
-- Hide Clutter in pairs: messages (Error Messages | Contextual Tips), group frames
-- (Raid Manager | Frame Numbers), screen announcements (Zone Text | Loot Toasts)
S:Row{ key = "qol.hideErrors", half = true, tab = "interface", path = "tweaks.hideErrors", reload = true }
S:Row{ key = "qol.hideTips", half = true, tab = "interface", path = "tweaks.hideTips", apply = Refresh }
S:Row{ key = "ab.hideRaidManager", module = "qol", tab = "interface", section = "qol.hideClutter", ignoreModule = true, half = true,
    path = "visibility.hideRaidManager", apply = BarsRefresh }
S:Row{ key = "qol.hideFrameNumbers", half = true, tab = "interface", path = "tweaks.hidePortraitNumbers", apply = Refresh }
S:Row{ key = "qol.hideZoneText", half = true, tab = "interface", path = "tweaks.hideZoneText", reload = true }
S:Row{ key = "qol.hideLootAlerts", half = true, tab = "interface", path = "tweaks.hideLootAlerts", apply = Refresh }

-- The camera: two sliders. Each starts at Blizzard's own value; back on it,
-- FlareUI leaves the game's setting alone (nil). The old Better Camera switches (tweaks.maxCameraZoom, fasterCameraZoom) read as 2.6 and 50.
local function CameraSlider(key, path, cvar, choices)
    local default = ns.Tweaks and ns.Tweaks.CameraDefault and ns.Tweaks.CameraDefault(cvar)
    S:Row{ key = key, kind = "range", tab = "interface", choices = choices,
        get = function() return S:GetPath(path) or default or choices[1][1] end,
        set = function(value)
            if default and math.abs(value - default) < 0.001 then value = nil end
            S:SetPath(path, value)
        end,
        resetValue = function() return default end,
        apply = Refresh }
end
local ZOOM_CHOICES, SPEED_CHOICES = {}, {}
for n = 10, 26 do ZOOM_CHOICES[#ZOOM_CHOICES + 1] = { n / 10, ("%.1f"):format(n / 10) } end
for n = 5, 50, 5 do SPEED_CHOICES[#SPEED_CHOICES + 1] = { n, tostring(n) } end
CameraSlider("qol.cameraMaxZoom", "tweaks.cameraMaxZoom", "cameraDistanceMaxZoomFactor", ZOOM_CHOICES)
CameraSlider("qol.cameraZoomSpeed", "tweaks.cameraZoomSpeed", "cameraZoomSpeed", SPEED_CHOICES)
-- FONTS: Zone Text and Scrolling Combat Text (the bag and loot feed fonts went with Bags & Looting)
S:FontRows{ module = "qol", tab = "fonts", section = "qol.fonts", fonts = {
    { key = "zoneText", path = "tweaks.zoneTextFont", faceOnly = true },
    -- no size here: each box has its own, in Edit Mode
    { key = "scrollingText", path = "tweaks.scrollingTextFont", optional = true, noSize = true,
      disabled = function() return not S:GetPath("tweaks.scrollingText") end },
}, apply = function()
    if ns.ZoneText then ns.ZoneText:Apply() end
    if ns.ScrollingText then ns.ScrollingText:ApplyFont() end
end }

-- Controller: the Gamepad Mode prompt and rumble (GamepadMode.lua)
S:Row{ key = "qol.gamepadPrompt", half = true, tab = "interface", path = "tweaks.gamepadPrompt" }
-- the quest tracker's own switch (ObjectiveTracker.lua OT.WantedInMode), with the other gamepad ones;
-- greyed while FlareUI's tracker is off, since then Blizzard's shows anyway
S:Row{ key = "qol.padTracker", half = true, tab = "interface", path = "objectivetracker.padBlizzard", reload = true,
    disabled = function() return not S:GetPath("objectivetracker.enabled") end, needs = ns.L["Quest Tracker"] }
-- Rumble: Alerts, Procs, Loss of Control and Whispers as toggles (Gamepad Mode Prompt | Force Blizzard Tracker
-- stay the pair above)
local RUMBLE = { { "alerts", "rumbleAlerts" }, { "procs", "rumbleProcs" }, { "control", "rumbleControl" }, { "whispers", "rumbleWhispers" } }
local RUMBLE_SPEC = { exclusive = { "none" }, tokens = { "alerts", "procs", "control", "whispers" }, empty = "none" }
local function RumbleValue(read)
    local on = {}
    for _, r in ipairs(RUMBLE) do if read("tweaks." .. r[2]) then on[#on + 1] = r[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "qol.rumble", kind = "dropdown", tab = "interface", section = "qol.controller", toggles = RUMBLE_SPEC,
    choices = { "none", { divider = true }, "alerts", "procs", "control", "whispers" },
    get = function() return RumbleValue(function(path) return S:GetPath(path) end) end,
    set = function(v)
        local on = ns.Conditions.Set(v, RUMBLE_SPEC)
        for _, r in ipairs(RUMBLE) do S:SetPath("tweaks." .. r[2], on[r[1]] and true or false) end
    end,
    apply = function() if ns.ProcCost then ns.ProcCost.Refresh() end end,
    resetValue = function() return RumbleValue(function(path) return S:DefaultPath(path) end) end }

