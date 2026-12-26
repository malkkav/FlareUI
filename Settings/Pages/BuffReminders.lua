local _, ns = ...
local S = ns.Settings
local L = ns.L

--------------------------------------------------
-- BUFF REMINDERS (its own page, out of Buffs & Debuffs)
-- Modules/BuffReminders.lua. Three tabs: what it watches (Reminders), when and where (When and Where),
-- how it warns you (Alerts). What is judged by eye lives in its Edit Mode window instead: size,
-- direction, count text, the glows, the time left, and when the frame shows (Fading). The saved values
-- stay in auras.reminder.*; the switch is auras.reminders.
--------------------------------------------------
local function Refresh() if ns.BuffReminders and ns.BuffReminders.Update then ns.BuffReminders.Update() end end
local function BR() return ns.BuffReminders end

S:Module{
    key = "br", group = "combat", order = 51, enabled = "auras.reminders",
    tabs = { { key = "reminders" }, { key = "when" }, { key = "fonts" } },
    editMode = function() return BR() and BR().GetFrame and BR():GetFrame() end,
}

local function Row(def)
    def.apply = def.apply or Refresh
    S:Row(def)
end

-- REMINDERS: what it watches ------------------
-- Class Buffs
Row{ key = "br.group", kind = "choice", tab = "reminders", path = "auras.reminder.group", choices = { "all", "party", "self" } }
-- (full rows: a dropdown and a choice side by side were cramped)
Row{ key = "br.extras", kind = "dropdown", tab = "reminders", path = "auras.reminder.extras",
    choices = function() return BR() and BR().ExtraChoices() or {} end,
    toggles = { exclusive = { "none" }, tokens = BR() and BR().ExtraKeys() or {}, empty = "none" } }
-- Consumables: one dropdown of toggles, food, flask and elixirs (where they show is on the When and Where
-- tab), then the elixirs' rows. auras.reminder.consumables is off with none ticked, else where they show.
local function ConsumablesOn() return (S:GetPath("auras.reminder.consumables") or "off") ~= "off" end
local CONSUMABLES = { { "food", "food" }, { "flask", "flask" }, { "elixirs", "elixirOn" } }
local CONSUMABLE_SPEC = { exclusive = { "none" }, tokens = { "food", "flask", "elixirs" }, empty = "none" }
local function ElixirsOn() return ConsumablesOn() and S:GetPath("auras.reminder.elixirOn") ~= false end
Row{ key = "br.consumables", kind = "dropdown", tab = "reminders", toggles = CONSUMABLE_SPEC,
    choices = { "none", { divider = true }, "food", "flask", "elixirs" },
    get = function()
        if not ConsumablesOn() then return "none" end
        local on = {}
        for _, c in ipairs(CONSUMABLES) do if S:GetPath("auras.reminder." .. c[2]) ~= false then on[#on + 1] = c[1] end end
        return #on > 0 and table.concat(on, ",") or "none"
    end,
    set = function(value)
        local set = ns.Conditions.Set(value, CONSUMABLE_SPEC)
        local any = false
        for _, c in ipairs(CONSUMABLES) do
            any = any or set[c[1]]
            S:SetPath("auras.reminder." .. c[2], set[c[1]] and true or false)
        end
        local mode = "off"
        if any then mode = ConsumablesOn() and S:GetPath("auras.reminder.consumables") or S:GetPath("auras.reminder.consumablesWhere") or "instance" end
        S:SetPath("auras.reminder.consumables", mode)
    end,
    resetValue = function() return "none" end }
-- each or any one of the elixirs
Row{ key = "br.elixirMode", kind = "choice", tab = "reminders", path = "auras.reminder.elixirMode", parent = "br.consumables", needs = L["Elixirs"],
    choices = { "each", "any" }, disabled = function() return not ElixirsOn() end }
-- which elixirs: All in Your Bags (auras.reminder.elixirSource = "bags", every elixir you carry) on top,
-- or the ticked ones (elixirSource "ticked"; the ticks saved in auras.reminder.elixirs)
local ELIXIR_SPEC = { exclusive = { "none", "bags" }, tokens = BR() and BR().ElixirKeys() or {}, empty = "none" }
Row{ key = "br.elixirs", kind = "dropdown", tab = "reminders", parent = "br.consumables", needs = L["Elixirs"], toggles = ELIXIR_SPEC,
    choices = function()
        local list = BR() and BR().ElixirChoices() or {}
        -- after None: All in Your Bags (the list has its divider next)
        local out = {}
        for i, c in ipairs(list) do
            out[#out + 1] = c
            if i == 1 then out[#out + 1] = { "bags", L["All in Your Bags"] } end
        end
        return out
    end,
    get = function()
        if S:GetPath("auras.reminder.elixirSource") == "bags" then return "bags" end
        return S:GetPath("auras.reminder.elixirs") or "none"
    end,
    set = function(value)
        if value == "bags" then
            S:SetPath("auras.reminder.elixirSource", "bags")
        else
            S:SetPath("auras.reminder.elixirSource", "ticked")
            S:SetPath("auras.reminder.elixirs", value)
        end
    end,
    resetValue = function()
        local d = ns.defaults and ns.defaults.profile and ns.defaults.profile.auras and ns.defaults.profile.auras.reminder or {}
        if d.elixirSource == "bags" then return "bags" end
        return d.elixirs or "none"
    end,
    disabled = function() return not ElixirsOn() end }
-- Only Items in Your Bags (off): food, flask and elixirs remind only while you carry one
Row{ key = "br.consumablesInBags", tab = "reminders", path = "auras.reminder.consumablesInBags", parent = "br.consumables",
    disabled = function() return not ConsumablesOn() end }
-- Upkeep: one dropdown of toggles over auras.reminder.<key>
local UPKEEP = { "weaponOil", "supplies", "durability", "trinkets", "camping", "gathering", "training", "talents" }
local UPKEEP_SPEC = { exclusive = { "none" }, tokens = UPKEEP, empty = "none" }
local function UpkeepValue(read)
    local on = {}
    for _, key in ipairs(UPKEEP) do if read(key) then on[#on + 1] = key end end
    return #on > 0 and table.concat(on, ",") or "none"
end
Row{ key = "br.upkeepPick", kind = "dropdown", tab = "reminders", toggles = UPKEEP_SPEC,
    choices = { "none", { divider = true }, "weaponOil", "supplies", "durability", "trinkets", "camping", "gathering",
        "training", "talents" },
    get = function() return UpkeepValue(function(key) return S:GetPath("auras.reminder." .. key) end) end,
    set = function(value)
        local set = ns.Conditions.Set(value, UPKEEP_SPEC)
        for _, key in ipairs(UPKEEP) do S:SetPath("auras.reminder." .. key, set[key] and true or false) end
    end,
    resetValue = function()
        local d = ns.defaults and ns.defaults.profile and ns.defaults.profile.auras and ns.defaults.profile.auras.reminder or {}
        return UpkeepValue(function(key) return d[key] end)
    end }
-- Low Supplies Below: how few of a reagent shows the icon (Automatic: each reagent's own count); ammo keeps 200
Row{ key = "br.supplyMin", kind = "choice", tab = "reminders", path = "auras.reminder.supplyMin",
    choices = { { 0, L["Automatic"] }, { 1, "1" }, { 5, "5" }, { 10, "10" }, { 20, "20" }, { 40, "40" }, { 60, "60" } },
    disabled = function() return S:GetPath("auras.reminder.supplies") ~= true end, needs = L["Low Supplies"] }
-- Your Own: add a custom reminder, remove this class's, bring back the hidden ones
-- (leads Your Own; it is the way in while the lists under it are empty)
Row{ key = "br.custom", kind = "button", center = true, tab = "reminders", lead = true,
    apply = function() ns.ShowDialog("FLAREUI_BR_CUSTOM") end }
-- one by one: each list ticks what's there; unticking one removes that custom reminder or brings that hidden one back. None: all of them.
local customTokens, hiddenTokens = {}, {}
local function ListRow(key, choicesFn, tokensFn, valueFn, setFn)
    Row{ key = key, kind = "dropdown", tab = "reminders",
        choices = function()
            local list = BR() and BR()[choicesFn]() or {}
            local tokens = key == "br.customClear" and customTokens or hiddenTokens
            wipe(tokens)
            for _, c in ipairs(list) do tokens[#tokens + 1] = c[1] end
            table.insert(list, 1, { divider = true })
            table.insert(list, 1, { "none", L["None"] })
            return list
        end,
        toggles = { exclusive = { "none" }, tokens = key == "br.customClear" and customTokens or hiddenTokens, empty = "none" },
        get = function()
            if not BR() then return "none" end
            BR()[choicesFn]()
            return BR()[valueFn]()
        end,
        set = function(value)
            if BR() then BR()[setFn](value) end
            if ns.SettingsPanel and ns.SettingsPanel.Refresh then ns.SettingsPanel:Refresh() end
        end,
        disabled = function() return not (BR() and #BR()[choicesFn]() > 0) end }
end
ListRow("br.customClear", "CustomChoices", "CustomTokens", "CustomValue", "SetCustom")
ListRow("br.hidden", "HiddenChoices", "HiddenTokens", "HiddenValue", "SetHidden")

-- WHEN AND WHERE ------------------------------
-- Timing: before it ends
-- (seconds too, such as 15 seconds before Battle Shout runs out, as fractions of a minute)
local BEFORE = { { 0, L["Only When Missing"] }, { 0.25, "15 s" }, { 0.5, "30 s" }, { 0.75, "45 s" }, { 1, "1 min" }, { 2, "2 min" }, { 3, "3 min" }, { 5, "5 min" }, { 10, "10 min" } }
Row{ key = "br.before", kind = "choice", tab = "when", path = "auras.reminder.before", choices = BEFORE }
-- In Combat: the kinds that still show in a fight (BR.CombatUpdate)
Row{ key = "br.inCombat", kind = "dropdown", tab = "when", path = "auras.reminder.inCombat",
    choices = { "none", { divider = true }, "self", "weapon", "pet" },
    toggles = { exclusive = { "none" }, tokens = { "self", "weapon", "pet" }, empty = "none" } }
-- Where: first what holds the whole row back (Group Size, Hide: full rows), then the four kinds, the
-- same four choices, in two columns. Group Size and Hide were the Edit Mode Fading's Visibility and
-- Hide; the saved switches are the same (showSolo / showParty / showRaid shown unless false,
-- hideRested / hideMounted).
local GROUP_SIZES = { { "solo", "showSolo" }, { "party", "showParty" }, { "raid", "showRaid" } }
local GROUP_SPEC = { exclusive = { "none" }, tokens = { "solo", "party", "raid" }, empty = "none" }
local function GroupSizeValue(read)
    local on = {}
    for _, g in ipairs(GROUP_SIZES) do if read("auras.reminder." .. g[2]) ~= false then on[#on + 1] = g[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
Row{ key = "br.groupSize", kind = "dropdown", tab = "when", toggles = GROUP_SPEC,
    choices = { "none", { divider = true }, "solo", "party", "raid" },
    get = function() return GroupSizeValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local on = ns.Conditions.Set(value, GROUP_SPEC)
        for _, g in ipairs(GROUP_SIZES) do S:SetPath("auras.reminder." .. g[2], on[g[1]] and true or false) end
    end,
    resetValue = function() return GroupSizeValue(function(p) return S:DefaultPath(p) end) end }
local HIDES = { { "rested", "hideRested" }, { "mounted", "hideMounted" } }
local HIDE_SPEC = { exclusive = { "none" }, tokens = { "rested", "mounted" }, empty = "none" }
local function HideValue(read)
    local on = {}
    for _, h in ipairs(HIDES) do if read("auras.reminder." .. h[2]) then on[#on + 1] = h[1] end end
    return #on > 0 and table.concat(on, ",") or "none"
end
Row{ key = "br.hideWhere", kind = "dropdown", tab = "when", toggles = HIDE_SPEC,
    choices = { "none", { divider = true }, "rested", "mounted" },
    get = function() return HideValue(function(p) return S:GetPath(p) end) end,
    set = function(value)
        local on = ns.Conditions.Set(value, HIDE_SPEC)
        for _, h in ipairs(HIDES) do S:SetPath("auras.reminder." .. h[2], on[h[1]] and true or false) end
    end,
    resetValue = function() return HideValue(function(p) return S:DefaultPath(p) end) end }
local WHERE = { "always", "instance", "raid", "mouseover" }
local WHERE_FIGHT = { "always", "instance", "raid", "combat", "mouseover" }   -- (food and flasks: never in a fight)
Row{ key = "br.classScope", kind = "choice", half = true, tab = "when", path = "auras.reminder.classScope", choices = WHERE_FIGHT }
Row{ key = "br.weaponScope", kind = "choice", half = true, tab = "when", path = "auras.reminder.weaponScope", choices = WHERE_FIGHT }
Row{ key = "br.petScope", kind = "choice", half = true, tab = "when", path = "auras.reminder.petScope", choices = WHERE_FIGHT }
-- Consumables' place: kept while Food and Flask is off, and used again when it comes back on
-- (greyed while none is ticked)
Row{ key = "br.consumablesWhere", kind = "choice", half = true, tab = "when", choices = WHERE,
    disabled = function() return not ConsumablesOn() end,
    get = function()
        local mode = S:GetPath("auras.reminder.consumables") or "off"
        if mode ~= "off" then return mode end
        return S:GetPath("auras.reminder.consumablesWhere") or "instance"
    end,
    set = function(v)
        S:SetPath("auras.reminder.consumablesWhere", v)
        if ConsumablesOn() then S:SetPath("auras.reminder.consumables", v) end
    end,
    resetValue = function() return "instance" end }
-- Group buffs: only the one who gives it, and the roles that hide them (one list for the four
-- switches), on the Reminders tab with the Group Buffs row they work with
Row{ key = "br.provider", tab = "reminders", path = "auras.reminder.onlyProvider" }
local ROLE_KEYS = { tank = "hideTank", healer = "hideHealer", damage = "hideDamage", norole = "hideNoRole" }
local ROLE_ORDER = { "tank", "healer", "damage", "norole" }
Row{ key = "br.hideRoles", kind = "dropdown", tab = "reminders",
    choices = { "none", { divider = true }, "tank", "healer", "damage", "norole" },
    toggles = { exclusive = { "none" }, tokens = ROLE_ORDER, empty = "none" },
    get = function()
        local list = {}
        for _, role in ipairs(ROLE_ORDER) do
            if S:GetPath("auras.reminder." .. ROLE_KEYS[role]) then list[#list + 1] = role end
        end
        return #list > 0 and table.concat(list, ",") or "none"
    end,
    set = function(value)
        local set = ns.Conditions.Set(value)
        for _, role in ipairs(ROLE_ORDER) do S:SetPath("auras.reminder." .. ROLE_KEYS[role], set[role] == true) end
    end,
    resetValue = function() return "none" end }

-- NOTIFICATIONS -------------------------------
Row{ key = "br.sound", kind = "choice", tab = "when", path = "auras.reminder.sound", choices = S.SoundChoices and S.SoundChoices({ "off", "raidwarning", "alarm", "whisper" }) or { "off", "raidwarning", "alarm", "whisper" },
    soundPreview = function(v) S:PlayAlertSound(v) end,
    apply = function() Refresh(); if BR() and BR().PlayAlert then BR().PlayAlert(true) end end }
Row{ key = "br.readyCheck", tab = "when", path = "auras.reminder.readyCheck" }

-- TOOLTIPS (so the tooltip needn't cover the action bars mid-fight). The Tooltips page's
-- wording and order; Shift still shows a hidden one.
Row{ key = "br.tooltip", kind = "choice", tab = "when", path = "auras.reminder.tooltip", choices = { "never", "always", "combat" } }

-- FONTS: the counts and the time left on each icon
local function FontsApply() if BR() and BR().Refresh then BR():Refresh() end end
local function ReminderFont(key, name)
    return {
        key = name,
        font = function() return BR() and BR().Font(key) end,
        default = function() return S:DefaultPath("auras.reminder." .. key) end,
    }
end
S:FontRows{ module = "br", tab = "fonts", section = "br.fonts", apply = FontsApply,
    fonts = { ReminderFont("countFont", "counts"), ReminderFont("timeFont", "time") } }
