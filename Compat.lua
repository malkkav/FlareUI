local _, ns = ...

--------------------------------------------------
-- COMPAT: other addons that take over a part of the game FlareUI also changes. FlareUI's part steps aside only
-- while the other addon really draws it:
-- * an addon that always replaces the part (Bartender4, Plater, Baganator...): loaded means in charge
-- * a suite or a small addon whose part is a switch (ElvUI, EnhanceQoL's bags, DruidActionBarPager,
--   ClassicUIForever): its own setting decides, read once FlareUI's module loads (PLAYER_LOGIN: every
--   addon's saved settings are there)
-- A setting that can't be read counts as on: the part stays the other addon's.
-- Each module's settings page names the addon (its banner), so a stepped-aside part is never silent.
--------------------------------------------------
local Compat = {}
ns.Compat = Compat

local function Loaded(name)
    return C_AddOns and C_AddOns.IsAddOnLoaded and C_AddOns.IsAddOnLoaded(name) and true or false
end
Compat.Loaded = Loaded

-- a table field down a path, or nil when any step is missing
local function Field(root, ...)
    local t = root
    for i = 1, select("#", ...) do
        if type(t) ~= "table" then return nil end
        t = t[select(i, ...)]
    end
    return t
end
Compat.Field = Field

-- ElvUI's private settings for a module (E.private.<key>.enable, default true): on unless it says false
local function ElvUIOn(key)
    local E = Field(_G, "ElvUI", 1)
    local enable = Field(E, "private", key, "enable")
    if enable == nil then return true end
    return enable ~= false
end
Compat.ElvUIOn = ElvUIOn

-- part -> { { addon = folder name, active = function or nil (nil: loaded means in charge) }, ... } in order
Compat.PARTS = {
    -- FlareUI's own action bars (Blizzard's stay, as before)
    actionbars = {
        { addon = "Bartender4" }, { addon = "Dominos" },
        { addon = "ElvUI", active = function() return ElvUIOn("actionbar") end },
        { addon = "EllesmereUIActionBars" }, { addon = "DaylightUI_ActionBars" }, { addon = "ConsolePort_Bar" },
        -- (DruidActionBarPager and ActionBarPaging: FlareUI's bars page themselves, their pages copied once and their
        -- paging switched off while FlareUI's bars are on: ActionBarsPaging.lua)
        -- its classic bar takes Blizzard's buttons into its own frame (classicBar, on by default)
        { addon = "ClassicUIForever", active = function() return Field(_G, "ForeverClassicUIDB", "classicBar") ~= false end },
    },
    -- the whole nameplate module (Nameplates.lua's Claim catches an unknown one at run time)
    nameplates = {
        { addon = "Plater" }, { addon = "Kui_Nameplates" }, { addon = "TidyPlates_ThreatPlates" }, { addon = "TidyPlates" },
        { addon = "NeatPlates" }, { addon = "BetterBlizzPlates" }, { addon = "EllesmereUINameplates" },
        { addon = "EUIStandaloneNameplates" }, { addon = "nPlates" }, { addon = "DaylightUI_Nameplates" },
        { addon = "Platynator" }, { addon = "MFNameplates" },
        { addon = "ElvUI", active = function() return ElvUIOn("nameplates") end },
    },
    -- FlareUI's bag windows (Bagnon and Bagnonium go by their own Frames setting: Bags.lua)
    bags = {
        { addon = "LiteBag" }, { addon = "Baganator" }, { addon = "ArkInventory" }, { addon = "AdiBags" },
        { addon = "BetterBags" },
        -- EnhanceQoL's bag module is opt-in (enableBagsModule, off by default): the whole package being installed
        -- isn't enough
        { addon = "EnhanceQoLBags", active = function()
            local db = Field(_G, "EnhanceQoL", "db")
            if type(db) ~= "table" then return true end
            return db.enableBagsModule == true
        end },
        { addon = "EllesmereUIBags" }, { addon = "Inventorian" }, { addon = "Combuctor" }, { addon = "cargBags_Nivaya" },
        { addon = "BagSmith" }, { addon = "Sorted" }, { addon = "BaudBag" }, { addon = "OneBag3" }, { addon = "Bagshui" },
        { addon = "DJBags" },
        -- DaylightUI's bags are a module of its own that can be switched off
        { addon = "DaylightUI_Bags", active = function()
            local api = Field(_G, "DaylightUI", "API")
            if not (api and api.IsModuleEnabled) then return true end
            return api.IsModuleEnabled("Bags") and true or false
        end },
        { addon = "ElvUI", active = function() return ElvUIOn("bags") end },
    },
    -- FlareUI's Loot Window (Plumber's loot window: LootWindow.lua LW.PlumberOwnsLoot)
    lootWindow = {
        { addon = "XLoot_Frame" },
        -- EnhanceQoL's loot window is opt-in (floatingLootWindow)
        { addon = "EnhanceQoL", active = function() return Field(_G, "EnhanceQoL", "db", "floatingLootWindow") == true end },
    },
    -- FlareUI's Loot Rolls
    lootRolls = {
        { addon = "XLoot_Group" },
        { addon = "EnhanceQoL", active = function() return Field(_G, "EnhanceQoL", "db", "floatingLootGroupRolls") == true end },
        -- EllesmereUI's Loot Roll Frame (off by default): in use while it holds back Blizzard's roll popups
        { addon = "EllesmereUIQoL", active = function()
            local rolls = Field(_G, "EllesmereUI", "_LootRolls")
            if not (rolls and rolls.Get) then return false end
            return rolls.Get("enabled") and true or false
        end },
    },
    -- Tooltips' gathering skill line on herb and ore nodes: these add or recolour that line themselves, and GatherLite
    -- finds it by the game's own text, which FlareUI rewrites
    gatherTooltip = {
        { addon = "GatherLite" },
        { addon = "SkillUpForever", active = function()
            local db = rawget(_G, "SkillUpForeverDB")
            return not (type(db) == "table" and db.gatherTooltip == false)
        end },
    },
    -- Blizzard's damage meter: an addon that turns it off for its own meter (the Meters page says so in
    -- place of offering to turn Blizzard's back on)
    meter = {
        { addon = "EllesmereUIDamageMeters" },
    },
    -- unit frames: nothing steps aside, the setup tour only starts with them unticked (Welcome.lua)
    unitframes = {
        { addon = "ShadowedUnitFrames" }, { addon = "PitBull4" }, { addon = "ZPerl" }, { addon = "XPerl" },
        { addon = "EllesmereUIUnitFrames" },
        { addon = "DaylightUI_UnitFrames", active = function()
            local api = Field(_G, "DaylightUI", "API")
            if not (api and api.IsModuleEnabled) then return true end
            return api.IsModuleEnabled("UnitFrames") and true or false
        end },
        { addon = "ElvUI", active = function() return ElvUIOn("unitframe") end },
    },
    -- the whole chat module
    chat = {
        { addon = "Chattynator" },
        { addon = "ElvUI", active = function() return ElvUIOn("chat") end },
        -- (restyles Blizzard's own chat windows, as FlareUI does)
        { addon = "EllesmereUIChat" },
        -- DaylightUI's chat is a module of its own that can be switched off
        { addon = "DaylightUI_Chat", active = function()
            local api = Field(_G, "DaylightUI", "API")
            if not (api and api.IsModuleEnabled) then return true end
            return api.IsModuleEnabled("Chat") and true or false
        end },
    },
}

-- whether one entry is in charge now
function Compat.Active(entry)
    if not Loaded(entry.addon) then return false end
    if not entry.active then return true end
    local ok, on = pcall(entry.active)
    if not ok then return true end   -- (unreadable: the other addon's, as before)
    return on and true or false
end

-- the addon in charge of a part: its title and folder name, or nil
function Compat.Owner(part)
    for _, entry in ipairs(Compat.PARTS[part] or {}) do
        if Compat.Active(entry) then
            local title = C_AddOns.GetAddOnMetadata and C_AddOns.GetAddOnMetadata(entry.addon, "Title") or nil
            if type(title) ~= "string" or title == "" then title = entry.addon end
            -- (a title may carry colour codes)
            title = title:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")
            return title, entry.addon
        end
    end
end
