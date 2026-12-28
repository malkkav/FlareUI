local _, ns = ...
local S = ns.Settings
local L = ns.L

--------------------------------------------------
-- DAMAGE METER
-- Settings for Modules/DamageMeter.lua.
--------------------------------------------------
local function Refresh()
    if ns.DamageMeter and ns.DamageMeter.Refresh then ns.DamageMeter:Refresh() end
end

local function BlizzardMeterOn()
    return C_CVar.GetCVarBool("damageMeterEnabled") and true or false
end

S:Module{
    key = "dm", group = "interface", order = 15, enabled = "damagemeter.enabled",
    tabs = { { key = "settings" }, { key = "threat" }, { key = "fonts" } },   -- "settings" is the Damage tab
    -- its Fading rows sit in Blizzard's meter dialog and the threat window's dialog in Edit Mode
    -- (Modules/Visibility.lua): found by search. The header's Edit button opens plain Edit Mode
    editMode = function() return nil end,
    editSystems =function() return ns.Visibility and ns.Visibility.EditSystems and ns.Visibility:EditSystems("dm") or {} end,
    editFrames = { function() return _G.FlareUI_ThreatMeter end },
    -- FlareUI's meter restyles Blizzard's, which needs "Enable Damage Meter" on
    banner = function()
        -- another addon turned Blizzard's meter off for its own: no button that would undo its choice
        local other = ns.Compat and ns.Compat.Owner("meter")
        if other and not BlizzardMeterOn() then
            return L["%s shows its own damage meter in place of Blizzard's, so FlareUI's meter has nothing to style."]:format(other)
        end
        if not BlizzardMeterOn() then
            return S:ModuleText("dm", "banner"), S:ModuleText("dm", "bannerButton"), function()
                pcall(C_CVar.SetCVar, "damageMeterEnabled", "1")
                Refresh()
            end
        end
        -- Blizzard's own Edit Mode visibility re-applies itself when a fight starts, and an addon can't
        -- show the meter again in a fight (it would taint Blizzard's meter). In Combat is no trouble:
        -- Blizzard shows it in fights then.
        -- Transparency under 100% too: it keeps the meter see-through whatever FlareUI's Opacity says
        local dm = ns.DamageMeter
        local blocking, faint = false, false
        if dm and dm.BlizzardSettingsWrong then blocking, faint = dm.BlizzardSettingsWrong() end
        if blocking or faint then
            return S:ModuleText("dm", "banner2"), S:ModuleText("dm", "banner2Button"), function()
                if not S:OpenEditMode("dm") and InCombatLockdown() then
                    ns.Print(L["Edit Mode can't open during a fight."])
                end
            end, true   -- (it opens Edit Mode: a secure click, Settings.EditBox)
        end
    end,
}

-- the meter stays shown on this page so Frame Opacity can be seen
S:On("PageShown", function(key)
    if ns.DamageMeter and ns.DamageMeter.SetSettingsPreview then ns.DamageMeter:SetSettingsPreview(key == "dm") end
end)

-- Frame Style: Modern (default) or FlareUI, as the chat's; first in Frame, Border hides with FlareUI
S:Row{ key = "dm.frameStyle", kind = "choice", path = "damagemeter.frameStyle", choices = { "flareui", "modern" },
    apply = Refresh, section = "dm.frame" }
S:Row{ key = "dm.opacity", kind = "range", path = "damagemeter.opacity", choices = S:OpacityChoices(), apply = Refresh, section = "dm.frame" }

local function ApplyVisibility()
    if ns.DamageMeter and ns.DamageMeter.ApplyVisibility then ns.DamageMeter:ApplyVisibility() end
end
-- Meter Tab in the Chat needs the Chat module; the meter then has the chat's size, the tab shows
-- it and Open the Meter Tab picks it, so Match Chat Size waits (and the meter's Edit Mode Fading)
local function ChatOff() return not S:GetPath("chat.enabled") end
local function InChat() return S:GetPath("damagemeter.chatTab") and not ChatOff() or false end
local function NotInChat() return not InChat() end

-- (the meter's and the threat window's fading is set in their Edit Mode dialogs)
S:Row{ key = "dm.border", kind = "choice", path = "damagemeter.borderTexture", choices = S.BorderChoices,
    apply = Refresh, section = "dm.frame", hidden = function() return S:GetPath("damagemeter.frameStyle") == "flareui" end }
-- Bar Texture: Blizzard's own bar first (the default), then the unit frames' list
local function BarTextures()
    local list = { { "", L["Blizzard"] }, { divider = true } }
    local values = ns.UnitFrames and ns.UnitFrames.Kit and ns.UnitFrames.Kit.BuildTextureValues
    local made = values and values()
    if type(made) == "function" then made = made() end
    for _, v in ipairs(made or {}) do
        if v.isDivider then list[#list + 1] = { divider = true }
        elseif v.value then list[#list + 1] = { v.value, v.text } end
    end
    return list
end
S:Row{ key = "dm.barTexture", kind = "choice", path = "damagemeter.barTexture", choices = BarTextures,
    apply = Refresh, section = "dm.frame" }
S:Row{ key = "dm.headerButtons", kind = "dropdown", path = "damagemeter.headerButtons", apply = Refresh, section = "dm.frame",
    choices = { "none", { divider = true }, "ready", "countdown", "segments", "settings" },
    toggles = { exclusive = { "none" }, tokens = { "ready", "countdown", "segments", "settings" }, empty = "none" } }

-- Auto Reset: Each Fight, Reset on Entering a Dungeon and Reset on Leaving a Group as toggles
local RESETS = { { "fight", "resetOnFight" }, { "dungeon", "resetOnInstance" }, { "group", "resetOnGroupLeave" } }
local RESET_SPEC = { exclusive = { "none" }, tokens = { "fight", "dungeon", "group" }, empty = "none" }
local function ResetValue(read)
    local on = {}
    for _, r in ipairs(RESETS) do if read("damagemeter." .. r[2]) then on[#on + 1] = r[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "dm.autoReset", kind = "dropdown", section = "dm.tweaks", toggles = RESET_SPEC,
    choices = { "none", { divider = true }, "fight", "dungeon", "group" },
    get = function() return ResetValue(function(p) return S:GetPath(p) end) end,
    set = function(v)
        local on = ns.Conditions.Set(v, RESET_SPEC)
        for _, r in ipairs(RESETS) do S:SetPath("damagemeter." .. r[2], on[r[1]] and true or false) end
    end,
    resetValue = function() return ResetValue(function(p) return S:DefaultPath(p) end) end }
-- (Combat Timer before Match Chat Size)
S:Row{ key = "dm.combatTimer", path = "damagemeter.combatTimer", apply = Refresh, section = "dm.tweaks", half = true }
S:Row{ key = "dm.matchChat", path = "damagemeter.matchChatSize", apply = Refresh, section = "dm.tweaks", half = true,
    disabled = function() return ChatOff() or InChat() end }   -- (greyed with Chat off: turning Chat on makes it work)

-- Meter Tab in the Chat: one dropdown of toggles over the old switch (chatTab) and Open the
-- Meter Tab (chatTabOpen). Disable (the default) or Open When Clicked stand alone; In Combat, In a Group and
-- At Login can be ticked together (DamageMeter.lua ApplyChatTab reads them as a set).
local TAB_OPEN = { "combat", "group", "login" }
S:Row{ key = "dm.chatTab", kind = "dropdown", section = "dm.meterTab", disabled = ChatOff, needs = L["Chat"],
    choices = { "off", { divider = true }, "click", "combat", "group", "login" },
    toggles = { exclusive = { "off", "click" }, tokens = TAB_OPEN, empty = "off" },
    get = function()
        if not S:GetPath("damagemeter.chatTab") then return "off" end
        return S:GetPath("damagemeter.chatTabOpen") or "combat"
    end,
    set = function(value)
        local on = value ~= nil and value ~= "" and value ~= "off"
        S:SetPath("damagemeter.chatTab", on)
        if on then S:SetPath("damagemeter.chatTabOpen", value) end
    end,
    resetValue = function() return "off" end,
    apply = function() Refresh(); ApplyVisibility() end }
-- greyed while the tab is off (no indent)
S:Row{ key = "dm.chatTabIgnoreFade", path = "damagemeter.chatTabIgnoreFade", apply = Refresh, section = "dm.meterTab",
    disabled = function() return ChatOff() or NotInChat() end, needs = "dm.chatTab" }

-- Threat tab options: a change shows the Threat tab, with sample rows when nothing is targeted
local function PreviewThreat()
    if ns.DamageMeter and ns.DamageMeter.PreviewThreat then ns.DamageMeter.PreviewThreat() end
end
-- Threat Meter: Threat Window (where threat shows) first, Threat Numbers second. Threat Window is one
-- choice over damagemeter.threatWindow, threatBeside and autoThreat. Separate Window (the FlareUI Threat
-- Window in Edit Mode) appears right above or below the meter (DamageMeter.PlaceThreatWindow)
S:Row{ key = "dm.threatMode", kind = "choice", tab = "threat", section = "dm.threat", choices = { "off", "window", "beside", "combat" },
    get = function()
        if S:GetPath("damagemeter.threatWindow") then return "window" end
        if S:GetPath("damagemeter.threatBeside") then return "beside" end
        return S:GetPath("damagemeter.autoThreat") and "combat" or "off"
    end,
    set = function(value)
        -- Beside the Meter: the meter itself splits, damage left and threat right
        -- (DamageMeter.Split); no separate window
        S:SetPath("damagemeter.threatWindow", value == "window")
        S:SetPath("damagemeter.threatBeside", value == "beside")
        S:SetPath("damagemeter.autoThreat", value == "combat")
    end,
    resetValue = function() return "off" end,
    apply = function(value)
        Refresh()
        if value == "window" and ns.DamageMeter and ns.DamageMeter.PlaceThreatWindow then ns.DamageMeter.PlaceThreatWindow() end
    end }
S:Row{ key = "dm.threatValue", kind = "choice", path = "damagemeter.threatValueDisplay",
    choices = { "both", "percent", "value" }, apply = PreviewThreat, tab = "threat", section = "dm.threat" }
-- Threat Bars: Pull Warning (what you see), Pull Warning Sound (what you hear), then Tank's Lead
-- Pull Warning: Flash (threatPullFlash) and Pull Aggro Line (threatPullLine) as toggles, each on its own
local PULL = { { "flash", "threatPullFlash" }, { "line", "threatPullLine" } }
local PULL_SPEC = { exclusive = { "none" }, tokens = { "flash", "line" }, empty = "none" }
local function PullValue(read)
    local on = {}
    for _, p in ipairs(PULL) do if read("damagemeter." .. p[2]) then on[#on + 1] = p[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
S:Row{ key = "dm.pullWarning", kind = "dropdown", tab = "threat", section = "dm.threatBars", toggles = PULL_SPEC,
    choices = { "none", { divider = true }, "flash", "line" }, apply = PreviewThreat,
    get = function() return PullValue(function(p) return S:GetPath(p) end) end,
    set = function(v)
        local on = ns.Conditions.Set(v, PULL_SPEC)
        for _, p in ipairs(PULL) do S:SetPath("damagemeter." .. p[2], on[p[1]] and true or false) end
    end,
    resetValue = function() return PullValue(function(p) return S:DefaultPath(p) end) end }
-- Pull Warning Sound: the shared alert list (Chat page), Off first. Off is threatPullSound false;
-- a sound turns it on and saves which in threatPullSoundKit, so the old saved values read as before
local function PullSoundValue(read)
    if not read("damagemeter.threatPullSound") then return "off" end
    return read("damagemeter.threatPullSoundKit") or "raidwarning"
end
S:Row{ key = "dm.pullSound", kind = "choice", tab = "threat", section = "dm.threatBars", choices = S.ALERT_SOUND_CHOICES,
    get = function() return PullSoundValue(function(p) return S:GetPath(p) end) end,
    set = function(v)
        S:SetPath("damagemeter.threatPullSound", v ~= "off")
        if v ~= "off" then S:SetPath("damagemeter.threatPullSoundKit", v) end
    end,
    resetValue = function() return PullSoundValue(function(p) return S:DefaultPath(p) end) end,
    soundPreview = function(v) S:PlayAlertSound(v) end, apply = function(v) S:PlayAlertSound(v) end }
S:Row{ key = "dm.tankLead", path = "damagemeter.threatTankLead", apply = PreviewThreat, tab = "threat", section = "dm.threatBars" }

-- (the loot window's and loot rolls' titles take the Header font too)
S:FontRows{ module = "dm", tab = "fonts", section = "dm.fonts", apply = function()
    Refresh()
    if ns.LootWindow and ns.LootWindow.ApplyFont then ns.LootWindow:ApplyFont() end
    if ns.LootRolls and ns.LootRolls.StyleTitle then ns.LootRolls.StyleTitle() end
end, fonts = {
    { key = "header", path = "damagemeter.headerFont" },
    { key = "bars", path = "damagemeter.barFont" },
} }

