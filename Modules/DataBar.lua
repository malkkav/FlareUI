local _, ns = ...
local L = ns.L

--------------------------------------------------
-- DATA BAR (its own module, off)
-- A thin bar across the screen with three sections: the micro menu, a clock, professions, the hearthstone
-- and the Info Bar's own values (Minimap.lua ns.InfoSources). Each section shows the items ticked for it,
-- in the order they were ticked. Placed in Edit Mode ("FlareUI Data Bar").
--
-- The bar holds no protected buttons, or the game would lock it in a fight. The click areas are secure
-- buttons of their own on UIParent, laid over the cells (section 5), and run no addon code: they press
-- Blizzard's own buttons, so no window is opened by an addon. The cells under them keep the tooltips.
--------------------------------------------------
local DB = {}
ns.DataBar = DB
ns.modules["DataBar"] = DB

local _G = _G
local ipairs, pairs, tonumber, type = ipairs, pairs, tonumber, type
local math_max, math_min, math_floor, math_ceil = math.max, math.min, math.floor, math.ceil
local CreateFrame, GetTime, InCombatLockdown = CreateFrame, GetTime, InCombatLockdown
local LSM = LibStub("LibSharedMedia-3.0")
local LEM = LibStub("FlareEditMode")

--------------------------------------------------
-- 1. CONSTANTS AND SAVED VALUES
--------------------------------------------------
DB.SIDES = { "left", "center", "right" }
-- every item, in the dropdowns' order
DB.ITEMS = { "micro", "zone", "biome", "clock", "professions", "secondary", "weapons", "hearthstone", "gold", "bags", "durability", "equipment", "spec", "ammo", "shards",
    "fps", "latency", "coords", "coordsSimple", "xp", "reputation", "friends", "guild", "volume" }
DB.DEFAULT_BORDER = "FlareUI Thick"
local C = {
    POSITION = { point = "BOTTOM", x = 0, y = 0 },
    WIDTH = 1000, HEIGHT = 28,
    INSET = 3,              -- the ground, inside the border's line
    PAD = 10,               -- the first and last cell from the bar's ends
    CELL_PAD = 7,           -- a text cell's room on each side
    ICON_GAP = 4,
    MICRO_ASPECT = 32 / 41, -- a micro button's art, when its size can't be read
    MICRO_ART_HEIGHT = 82,  -- its height in the art's own pixels, which DB.MICRO's drawn sizes are in
    ICON = 0.5,             -- an icon's drawn size, of the bar's height
    MICRO_GAP = 8,          -- between two micro buttons
    SHOWN = 0.05,           -- less opacity than this: faded out
    LEVEL = 10, CLICK_LEVEL = 30,
    HEARTHSTONE = 6948, HEARTH_ICON = 134414,
    GREY = "|cff999999",
    LIGHT = 0.16,
    TRACK = 0.3,
    SKILL_CAP = 300,        -- the last profession rank on Forever (Artisan)
}
DB.C = C

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.databar
end

local KNOWN = {}
for _, key in ipairs(DB.ITEMS) do KNOWN[key] = true end

-- a section's items, in the order they were ticked
function DB.Items(side)
    local db, list = GetDb(), {}
    for key in (db and type(db[side]) == "string" and db[side] or ""):gmatch("[^,]+") do
        if KNOWN[key] then list[#list + 1] = key end
    end
    return list
end

-- Saves a section's items from the settings' tick list, which hands them over in the list's own order: the ones
-- already there keep their places and a new one goes last. An item sits in one section only, so it leaves the
-- other two. exact: the order given is the order wanted (Reset).
function DB.SetItems(side, value, exact)
    local db = GetDb()
    if not db then return end
    local wanted, list = {}, {}
    for key in tostring(value or ""):gmatch("[^,]+") do
        if KNOWN[key] and not wanted[key] then
            wanted[key] = true
            wanted[#wanted + 1] = key
        end
    end
    if not exact then
        for _, key in ipairs(DB.Items(side)) do
            if wanted[key] then list[#list + 1] = key; wanted[key] = nil end
        end
    end
    for _, key in ipairs(wanted) do
        if wanted[key] then
            list[#list + 1] = key
            for _, other in ipairs(DB.SIDES) do
                if other ~= side then
                    local rest = {}
                    for _, item in ipairs(DB.Items(other)) do if item ~= key then rest[#rest + 1] = item end end
                    db[other] = #rest > 0 and table.concat(rest, ",") or "none"
                end
            end
        end
    end
    db[side] = #list > 0 and table.concat(list, ",") or "none"
end
-- an item's place in its section: nil when it isn't there
function DB.PlaceOf(side, item)
    for i, key in ipairs(DB.Items(side)) do if key == item then return i end end
end
-- ticks or unticks one item (a new one goes last); "none" empties the section
function DB.Toggle(side, item)
    if item == "none" then DB.SetItems(side, "none") return end
    local list, had = {}, false
    for _, key in ipairs(DB.Items(side)) do
        if key == item then had = true else list[#list + 1] = key end
    end
    if not had then list[#list + 1] = item end
    DB.SetItems(side, table.concat(list, ","))
end
-- an item's name, from the settings' own choices (None, then DB.ITEMS)
function DB.ItemName(item)
    local row = ns.Copy and ns.Copy.rows and ns.Copy.rows["db.left"]
    for i, key in ipairs(DB.ITEMS) do
        if key == item then return row and row.choices and row.choices[i + 1] or item end
    end
    return L["None"]
end

--------------------------------------------------
-- 2. WHAT THE BAR SHOWS
-- A unit is one cell: an item is one unit, or several (the micro menu's buttons, your professions).
--   text(size): the text, or nil to leave the cell out     icon(cell): draws the icon, true when there is one
--   events / every (seconds) / minute: when it is read again
--   sample: the widest text it shows, so the cell doesn't move with every change
--   tip(cell), menu(cell): pointing at it, right-clicking it     clicks(): the click area's secure attributes
--------------------------------------------------
local UNITS = {}
DB.UNITS = UNITS

-- What a left-click on the Info Bar's values opens, each through the Blizzard button that opens it: the quest log
-- comes with the map beside it, the chat's social button opens the friends list
DB.OPENS = {
    gold = "MainMenuBarBackpackButton", bags = "MainMenuBarBackpackButton",
    coords = "QuestLogMicroButton", coordsSimple = "QuestLogMicroButton",
    friends = "QuickJoinToastButton", guild = "GuildMicroButton",
}

-- the micro menu: Blizzard's own buttons and art (art: UI-HUD-MicroMenu-<art>-Up).
-- drawn: the picture's longest side in that art, down: how far its middle sits above the art's (the art is one size
-- for all, the pictures in it are not: drawn as they are, the exclamation and question marks stand out)
DB.MICRO = {
    { button = "CharacterMicroButton", label = L["Character"], portrait = true },
    { button = "ProfessionMicroButton", label = L["Professions"], art = "Professions", drawn = 40 },
    { button = "SpellbookMicroButton", label = L["Spellbook"], art = "SpellbookAbilities", drawn = 46, down = 1.5 },
    { button = "TalentMicroButton", label = L["Talents"], art = "SpecTalents", drawn = 46, down = 0.5 },
    { button = "LegacyMicroButton", label = L["Legacy"], art = "Legacy", drawn = 44, down = 1.5 },
    { button = "QuestLogMicroButton", label = L["Quest Log"], art = "Questlog", drawn = 46, down = 1.5 },
    { button = "GuildMicroButton", label = L["Guild & Communities"], art = "GuildCommunities", drawn = 44, down = 1.5 },
    { button = "LFDMicroButton", label = L["Group Finder"], art = "Groupfinder", drawn = 39, down = 1 },
    { button = "CollectionsMicroButton", label = L["Collections"], art = "Collections", drawn = 43, down = 1 },
    { button = "MainMenuMicroButton", label = _G.MAINMENU_BUTTON or "Game Menu", art = "GameMenu", drawn = 47, down = 2,
        press = function() DB.ToggleGameMenu() end },
}
-- a click that can't work in a fight says so, in the game's own words; true while in one
function DB.Refused()
    if not InCombatLockdown() then return false end
    if UIErrorsFrame and ERR_NOT_IN_COMBAT then UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1) end
    return true
end
-- Blizzard's Game Menu button only works with the pointer on that very button. ShowUIPanel hands the work to
-- Blizzard's own secure code, so the menu opened here is as good as Escape's. Not in a fight: refused there.
function DB.ToggleGameMenu()
    local menu = _G.GameMenuFrame
    if not menu or DB.Refused() then return end
    if menu:IsShown() then
        PlaySound(SOUNDKIT.IG_MAINMENU_QUIT)
        HideUIPanel(menu)
    else
        PlaySound(SOUNDKIT.IG_MAINMENU_OPEN)
        ShowUIPanel(menu)
    end
end
local MICRO_ART = "UI-HUD-MicroMenu-%s-%s"
UNITS.micro = {}
for i, micro in ipairs(DB.MICRO) do
    local function Paint(cell, over)
        local button = _G[micro.button]
        if not button then return false end
        if micro.portrait then
            SetPortraitTexture(cell.icon, "player")
            return true
        end
        local state = not button:IsEnabled() and "Disabled" or over and "Mouseover" or "Up"
        cell.icon:SetAtlas(MICRO_ART:format(micro.art, state))
        return true
    end
    UNITS.micro[i] = {
        tight = true, micro = micro,
        icon = Paint, hover = Paint,
        events = micro.portrait and { "UNIT_PORTRAIT_UPDATE", "PORTRAITS_UPDATED" } or { "PLAYER_LEVEL_UP" },
        tip = function(cell)
            local button = _G[micro.button]
            local text = button and button.tooltipText
            GameTooltip:SetText(type(text) == "string" and text or micro.label, 1, 1, 1)
            cell:Paint(true)   -- (Talents: it may have been unlocked since)
        end,
        press = micro.press,
        clicks = not micro.press and function() return { type1 = "click", clickbutton1 = _G[micro.button] } end or nil,
    }
end

-- the zone, coloured by who holds it as the minimap's; a click opens the map through Blizzard's own zone button
DB.ZONE_COLORS = { sanctuary = "|cff69ccf0", arena = "|cffff1a1a", friendly = "|cff1aff1a", hostile = "|cffff1a1a", contested = "|cffffb300" }
UNITS.zone = { {
    text = function()
        local name = GetMinimapZoneText()
        if not name or name == "" then return nil end
        return (DB.ZONE_COLORS[C_PvP.GetZonePVPInfo() or ""] or "|cffffd100") .. name .. "|r"
    end,
    events = { "ZONE_CHANGED", "ZONE_CHANGED_INDOORS", "ZONE_CHANGED_NEW_AREA" },
    tip = function()
        local zone, part = GetZoneText(), GetSubZoneText()
        GameTooltip:AddLine(zone, 1, 1, 1)
        if part and part ~= "" and part ~= zone then GameTooltip:AddLine(part) end
        if not ns.IsGamepadUI() then GameTooltip:AddLine(L["Click: World Map"], 0.7, 0.7, 0.7) end
    end,
    clicks = function()
        return { type1 = "click", clickbutton1 = _G.MinimapCluster and _G.MinimapCluster.ZoneTextButton }
    end,
} }

-- the clock: Blizzard's own choice of realm or local time, 12 or 24 hours
UNITS.clock = { {
    clock = true, minute = true, live = true,
    text = function() return GameTime_GetTime(false) end,
    events = { "CVAR_UPDATE", "UPDATE_INSTANCE_INFO" }, cvars = { timeMgrUseLocalTime = true, timeMgrUseMilitaryTime = true },
    sample = "88:88",
    tip = function()
        GameTime_UpdateTooltip()
        DB.LockoutLines()
        if ns.IsGamepadUI() then return end
        GameTooltip:AddLine(" ")
        GameTooltip:AddLine(L["Click: Calendar"], 0.7, 0.7, 0.7)
        GameTooltip:AddLine(L["Right-click: Clock Settings"], 0.7, 0.7, 0.7)
    end,
    clicks = function()
        return { type1 = "click", clickbutton1 = _G.GameTimeFrame, type2 = "click", clickbutton2 = _G.TimeManagerClockButton }
    end,
} }

-- professions: your two main ones, and Secondary Professions (Cooking, Fishing, First Aid, a rogue's
-- Lockpicking and a mage's Comprehension), each with a thin line for the skill. Pointing at one lists them all.
local function Profession(index)
    if not index then return nil end
    local name, _, rank, max, spells, offset = GetProfessionInfo(index)
    if not name then return nil end
    return { name = name, rank = rank or 0, max = max or 0, spells = spells or 0, offset = offset or 0 }
end
local function ProfessionTip()
    GameTooltip:AddLine(L["Professions"])
    local list = { GetProfessions() }
    for i = 1, 7 do
        local p = Profession(list[i])
        if p then GameTooltip:AddDoubleLine(p.name, p.rank .. " / " .. p.max, 1, 1, 1, 1, 1, 1) end
    end
    for _, line in ipairs(DB.CLASS_LINES) do
        local s = DB.WeaponSkill(line)
        if s then GameTooltip:AddDoubleLine(s.name, s.rank .. " / " .. s.max, 1, 1, 1, 1, 1, 1) end
    end
end
-- a crafting profession opens its own window; a gathering one has none, so it opens the professions window
local function ProfessionClicks(slot)
    local p = Profession((select(slot, GetProfessions())))
    if not p then return nil end
    local clicks = { type1 = "click", clickbutton1 = _G.ProfessionMicroButton, type2 = "click", clickbutton2 = _G.ProfessionMicroButton }
    local info = p.spells > 0 and C_SpellBook.GetSpellBookItemInfo(p.offset + 1, Enum.SpellBookSpellBank.Player)
    local spell = info and info.spellID
    if spell and C_TradeSkillUI.CanTradeSkillShowCraftingUI(spell) then
        clicks.type1, clicks.clickbutton1, clicks.spell1 = "spell", nil, spell
    end
    return clicks
end
-- how far along a skill is; mastered: nil, no line. (75 of 75 keeps its full line: a trainer can take it further)
local function SkillShare(rank, max)
    if max >= C.SKILL_CAP and rank >= max then return nil end
    return max > 0 and math_min(1, rank / max) or 0
end
-- (slot: its place in what GetProfessions gives: the two main ones, First Aid, Fishing, Cooking)
local function ProfessionUnit(slot)
    return {
        text = function()
            local p = Profession((select(slot, GetProfessions())))
            return p and p.name or nil
        end,
        skill = function()
            local p = Profession((select(slot, GetProfessions())))
            return p and SkillShare(p.rank, p.max) or nil
        end,
        events = { "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }, reclick = true,
        tip = ProfessionTip,
        clicks = function() return ProfessionClicks(slot) end,
    }
end
UNITS.professions = { ProfessionUnit(1), ProfessionUnit(2) }
UNITS.secondary = { ProfessionUnit(5), ProfessionUnit(4), ProfessionUnit(3) }   -- (in the professions window's order)

-- weapon skills: the ones for the weapons you hold (main hand, off hand, ranged; the same skill once), with the
-- thin line. Pointing at one lists every weapon skill you have.
-- a weapon's item subclass -> its skill line; the lines are the ones Blizzard's Skills tab counts as weapons
DB.WEAPON_SKILLS = { [0] = 44, [1] = 172, [2] = 45, [3] = 46, [4] = 54, [5] = 160, [6] = 229, [7] = 43, [8] = 55,
    [10] = 136, [13] = 162, [15] = 173, [16] = 176, [18] = 226, [19] = 228 }
DB.WEAPON_LINES = { 43, 55, 44, 172, 54, 160, 173, 162, 229, 136, 45, 226, 46, 176, 228, 3014 }
DB.WEAPON_SLOTS = { 16, 17, 18 }
DB.UNARMED = 162
-- Cat and bear forms fight with their own skill, whatever you hold (Blizzard's character sheet does the same)
DB.FERAL = 3014
DB.FERAL_FORMS = { [1] = true, [5] = true, [8] = true }   -- Cat, Bear and Dire Bear Form
function DB.InFeralForm()
    local form = GetShapeshiftFormID and GetShapeshiftFormID()
    return canaccessvalue(form) and form ~= nil and DB.FERAL_FORMS[form] == true
end
-- Lockpicking, Comprehension: no professions but class skills, read as the weapon skills are
DB.CLASS_LINES = { 633, 3012 }
-- name, rank and the most it can be now; nil when you don't have it or it can't be read
function DB.WeaponSkill(line)
    local info = line and C_SkillInfo.GetSkillLineInfoByID(line)
    if not (canaccessvalue(info) and info) then return nil end
    local name, rank, max = info.name, info.rank, info.maxRank
    if not (canaccessvalue(name) and canaccessvalue(rank) and canaccessvalue(max)) then return nil end
    if not name or (rank or 0) <= 0 then return nil end
    return { name = name, rank = rank, max = max or 0 }
end
for _, line in ipairs(DB.CLASS_LINES) do
    table.insert(UNITS.secondary, {
        text = function()
            local s = DB.WeaponSkill(line)
            return s and s.name or nil
        end,
        skill = function()
            local s = DB.WeaponSkill(line)
            return s and SkillShare(s.rank, s.max) or nil
        end,
        events = { "SKILL_LINES_CHANGED" }, live = true,
        tip = ProfessionTip,
    })
end
-- the skill line of the weapon in one of DB.WEAPON_SLOTS; an empty main hand fights unarmed
function DB.WeaponLine(index)
    local item = GetInventoryItemID("player", DB.WEAPON_SLOTS[index])
    if not canaccessvalue(item) then return nil end
    if not item then return index == 1 and DB.UNARMED or nil end
    local _, _, _, _, _, class, subclass = C_Item.GetItemInfoInstant(item)
    return class == 2 and DB.WEAPON_SKILLS[subclass] or nil   -- (2: weapons)
end
function DB.WeaponAt(index)
    if DB.InFeralForm() then
        local feral = DB.WeaponSkill(DB.FERAL)
        if feral then return index == 1 and feral or nil end
    end
    local line = DB.WeaponLine(index)
    for before = 1, index - 1 do if line and DB.WeaponLine(before) == line then return nil end end
    return DB.WeaponSkill(line)
end
local function WeaponTip()
    GameTooltip:AddLine(L["Weapon Skills"])
    for _, line in ipairs(DB.WEAPON_LINES) do
        local s = DB.WeaponSkill(line)
        if s then GameTooltip:AddDoubleLine(s.name, s.rank .. " / " .. s.max, 1, 1, 1, 1, 1, 1) end
    end
end
UNITS.weapons = {}
for index = 1, #DB.WEAPON_SLOTS do
    UNITS.weapons[index] = {
        text = function()
            local s = DB.WeaponAt(index)
            return s and s.name .. " " .. s.rank or nil
        end,
        skill = function()
            local s = DB.WeaponAt(index)
            return s and SkillShare(s.rank, s.max) or nil
        end,
        events = { "SKILL_LINES_CHANGED", "PLAYER_EQUIPMENT_CHANGED", "UPDATE_SHAPESHIFT_FORM" }, live = true,
        tip = WeaponTip,
        clicks = function() return { type1 = "click", clickbutton1 = _G.CharacterMicroButton } end,
    }
end

-- the hearthstone (Forever has the one item): your inn, and the time left while it is on cooldown (the item's
-- cooldown: a spell's can be secret). Counted in the bags: C_Container.PlayerHasHearthstone answers nothing on Forever even with one there
function DB.HasHearthstone() return (C_Item.GetItemCount(C.HEARTHSTONE) or 0) > 0 end
function DB.HearthLeft()
    local start, duration = C_Container.GetItemCooldown(C.HEARTHSTONE)
    if not (canaccessvalue(start) and canaccessvalue(duration)) then return 0 end
    -- (under a minute: only the global cooldown)
    if not (start and duration) or start <= 0 or duration < 60 then return 0 end
    return math_max(0, start + duration - GetTime())
end
UNITS.hearthstone = { {
    minute = function() return DB.HearthLeft() > 0 end,
    text = function()
        local inn = GetBindLocation()
        if not inn or inn == "" then inn = L["Hearthstone"] end
        local left = DB.HearthLeft()
        if left <= 0 then return inn end
        return ("%s %s%s|r"):format(inn, C.GREY, (_G.MINUTE_ONELETTER_ABBR or "%d m"):format(math_ceil(left / 60)))
    end,
    icon = function(cell)
        cell.icon:SetTexture(C_Item.GetItemIconByID(C.HEARTHSTONE) or C.HEARTH_ICON)
        cell.icon:SetDesaturated(not DB.HasHearthstone() or DB.HearthLeft() > 0)
        return true
    end,
    events = { "HEARTHSTONE_BOUND", "BAG_UPDATE_COOLDOWN", "BAG_UPDATE_DELAYED" },
    tip = function()
        GameTooltip:SetItemByID(C.HEARTHSTONE)
        if #DB.TravelList() > 0 and not ns.IsGamepadUI() then GameTooltip:AddLine(L["Right-click: Teleports"], 0.7, 0.7, 0.7) end
    end,
    menu = function(cell) DB.TravelMenu(cell) end,
    clicks = function() return { type1 = "item", item1 = "item:" .. C.HEARTHSTONE } end,
} }

-- latency, and which is which (the tooltip has the unit): there is room here (the minimap's cells hold the bare numbers)
UNITS.latency = { {
    text = function()
        local _, _, home, world = GetNetStats()
        return L["H %d / W %d"]:format(home or 0, world or 0)
    end,
    every = 1, sample = L["H %d / W %d"]:format(888, 888),
    tip = function()
        local _, _, home, world = GetNetStats()
        GameTooltip:AddDoubleLine(L["Latency (Home)"], ("%d ms"):format(home or 0), 1, 0.82, 0, 1, 1, 1)
        GameTooltip:AddDoubleLine(L["Latency (World)"], ("%d ms"):format(world or 0), 1, 0.82, 0, 1, 1, 1)
    end,
} }

-- The Info Bar writes its icon into the text, where it sits a little off the middle and can't be cut round. Here it is
-- taken out and drawn as the other icons are: "|Ticon:0|t 81%" -> icon, "81%"
DB.LEADS = { bags = "round", ammo = "round", shards = "round", durability = "plain" }
DB.CROP = { durability = 0.14 }   -- cut off each side: the anvil has more empty room round it than an item icon
function DB.SplitLead(text)
    if not text then return nil, nil end
    local icon, rest = text:match("^|T([^:|]+)[^|]*|t%s*(.*)$")
    if not icon then return nil, text end
    return tonumber(icon) or icon, rest
end

-- the factions you know, by the Reputation tab's groups: { { name =, { data }, ... }, ... }. A closed group hides its
-- factions from the game's list, so it is opened for the reading and closed again. Inactive ones are left out
function DB.Factions()
    local closed, groups, group = {}, {}, nil
    local i = 1
    while i <= C_Reputation.GetNumFactions() do
        local data = C_Reputation.GetFactionDataByIndex(i)
        if data and data.isHeader then
            if data.isCollapsed then
                C_Reputation.ExpandFactionHeader(i)
                closed[#closed + 1] = i
            end
            if not data.isChild or not group then
                group = { name = data.name }
                groups[#groups + 1] = group
            end
        end
        if data and group and (not data.isHeader or data.isHeaderWithRep) and (data.factionID or 0) > 0
            and C_Reputation.IsFactionActive(i) then
            group[#group + 1] = data
        end
        i = i + 1
    end
    for n = #closed, 1, -1 do C_Reputation.CollapseFactionHeader(closed[n]) end
    return groups
end
-- one row: the name, then the standing and how far into it you are (no numbers at the top standing)
function DB.FactionRow(data)
    local rep = ns.XPBar.Reputation(data)
    local info = rep and rep.standing or nil
    if rep and not rep.capped then
        local progress = BreakUpLargeNumbers(rep.value) .. " / " .. BreakUpLargeNumbers(rep.max)
        info = info and info .. " " .. progress or progress
    end
    return info and ("%s |cff999999%s|r"):format(data.name, info) or data.name
end
-- right-click: every faction with its standing; pick the one to track, as the Reputation tab's own tick does
function DB.ReputationMenu(owner)
    local groups = DB.Factions()
    GameTooltip_Hide()
    local function Tracked(id)
        local data = C_Reputation.GetWatchedFactionData()
        return (data and data.factionID or 0) == id
    end
    local function Track(id) C_Reputation.SetWatchedFactionByID(id) end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        if root.SetScrollMode then root:SetScrollMode(400) end
        root:CreateRadio(L["None"], Tracked, Track, 0)
        for _, group in ipairs(groups) do
            if #group > 0 then
                ns.MenuTitle(root, group.name)
                for _, data in ipairs(group) do
                    root:CreateRadio(DB.FactionRow(data), Tracked, Track, data.factionID)
                end
            end
        end
    end)
end

-- reputation: the faction you track, read as the XP bar reads it; right-click to pick another
UNITS.reputation = { {
    text = function()
        local rep = ns.XPBar.Reputation()
        if not rep then return (_G.REPUTATION or "Reputation") .. " -" end
        if rep.capped then return rep.name end
        return ("%s %d%%"):format(rep.name, math_floor(rep.value / rep.max * 100))
    end,
    skill = function()
        local rep = ns.XPBar.Reputation()
        return rep and not rep.capped and math_max(0, math_min(1, rep.value / rep.max)) or nil
    end,
    events = { "UPDATE_FACTION", "MAJOR_FACTION_RENOWN_LEVEL_CHANGED" },
    tip = function()
        local rep = ns.XPBar.Reputation()
        local pad = ns.IsGamepadUI()   -- (no menu opens there)
        if rep then
            ns.XPBar.TipLines(rep)
            if not pad then GameTooltip:AddLine(L["Right-click: pick a faction."], 0.6, 0.6, 0.6) end
            return
        end
        GameTooltip:AddLine(_G.REPUTATION or "Reputation")
        if not pad then GameTooltip:AddLine(L["No faction tracked. Right-click to pick one."], 1, 1, 1, true) end
    end,
    clicks = function() return { type1 = "click", clickbutton1 = _G.CharacterMicroButton } end,
    menu = function(cell) DB.ReputationMenu(cell) end,
} }

-- the master volume, as the chat's button: the speaker alone, the volume on its tooltip; click to mute, the wheel to change it,
-- right-click for the game's five volumes (Chat.lua VolumeMenu)
function DB.Volume() return tonumber(C_CVar.GetCVar("Sound_MasterVolume")) or 0 end
function DB.SetVolume(cell, value)
    C_CVar.SetCVar("Sound_MasterVolume", math_max(0, math_min(1, value)))
    DB.Update("CVAR_UPDATE", "Sound_MasterVolume")
    if GameTooltip:IsOwned(cell) then
        GameTooltip:ClearLines()
        ns.Chat.VolumeTip()
        GameTooltip:Show()
    end
end
UNITS.volume = { {
    crop = 0,
    icon = function(cell)
        local bronze = ns.PALETTE.bronze4
        cell.icon:SetTexture(ns.Chat.VolumeIcon())
        cell.icon:SetVertexColor(bronze[1], bronze[2], bronze[3])
        return true
    end,
    events = { "CVAR_UPDATE" }, cvars = { Sound_MasterVolume = true },
    tip = function() ns.Chat.VolumeTip() end,
    press = function(cell)
        local now = DB.Volume()
        -- (the chat button's memory: muted on one, the other brings the same volume back)
        if now > 0 then ns.Chat.volumeWas = now end
        DB.SetVolume(cell, now > 0 and 0 or ns.Chat.volumeWas or 1)
    end,
    menu = function(cell) ns.Chat.VolumeMenu(cell) end,
    wheel = function(cell, delta) DB.SetVolume(cell, DB.Volume() + delta * 0.05) end,
} }

-- the equipment set you wear (EquipmentSets.lua): click to change it, right-click to save your gear to one
UNITS.equipment = { {
    text = function() return ns.EquipmentSets.BarText() end,
    icon = function(cell) return ns.EquipmentSets.BarIcon(cell.icon) end,
    events = { "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED", "PLAYER_EQUIPMENT_CHANGED" },
    live = true,
    tip = function() ns.EquipmentSets.BarTip() end,
    press = function(cell) ns.EquipmentSets.WearMenu(cell) end,
    menu = function(cell) ns.EquipmentSets.SaveMenu(cell) end,
} }

-- the talent tree with the most points, by its name and icon; the tooltip has every tree's points, for both talent
-- groups with dual spec. Click for the talents, right-click for the other group.
-- a talent group's trees in their order, { name, icon, spent }, and the one with the most points (the first on a tie,
-- none without points); nil when the game doesn't say
local function ReadSpec(group)
    local config = C_SpecializationInfo.GetCombatConfigIDForSpecGroup(group)
    local info = config and C_Traits.GetConfigInfo(config)
    local tree = info and info.treeIDs and info.treeIDs[1]
    if not tree then return nil end
    local shown = C_Traits.GetGroupDisplayInfoByTreeID(tree)
    table.sort(shown, function(a, b) return a.orderIndex < b.orderIndex end)
    local ids, spent = {}, {}
    for i, g in ipairs(shown) do ids[i] = g.groupID end
    for _, g in ipairs(C_Traits.GetGroupCurrencyInfo(config, ids) or {}) do
        local points = g.currencyInfos and g.currencyInfos[1]
        if points then spent[g.traitNodeGroupID] = points.spent end
    end
    local trees, main = {}, nil
    for i, g in ipairs(shown) do
        trees[i] = { name = g.displayName, icon = g.icon, spent = spent[g.groupID] or 0 }
        if trees[i].spent > (main and main.spent or 0) then main = trees[i] end
    end
    return trees, main
end
function DB.Spec(group)
    local ok, trees, main = pcall(ReadSpec, group)
    if ok then return trees, main end
end
function DB.SpecGroup()
    return C_SpecializationInfo and C_SpecializationInfo.GetActiveSpecGroup and C_SpecializationInfo.GetActiveSpecGroup() or 1
end
-- dual spec: a right-click switches to the other talent group, as the talent window's Activate does (a cast)
function DB.HasDualSpec() return GetNumSpecGroups and GetNumSpecGroups() > 1 or false end
function DB.SwitchSpec()
    if ns.IsGamepadUI() or not DB.HasDualSpec() or DB.Refused() then return end
    pcall(C_SpecializationInfo.SetActiveSpecGroup, DB.SpecGroup() == 1 and 2 or 1)
end
UNITS.spec = { {
    text = function()
        local _, main = DB.Spec(DB.SpecGroup())
        return main and main.name or L["Spec"]
    end,
    icon = function(cell)
        local _, main = DB.Spec(DB.SpecGroup())
        if not (main and main.icon and main.icon ~= 0) then return false end
        cell.icon:SetTexture(main.icon)
        return true
    end,
    events = { "ACTIVE_TALENT_GROUP_CHANGED", "PLAYER_TALENT_UPDATE", "TRAIT_CONFIG_UPDATED", "CHARACTER_POINTS_CHANGED" },
    live = true,
    tip = function()
        GameTooltip:AddLine(L["Spec"])
        local active = DB.SpecGroup()
        for group = 1, DB.HasDualSpec() and 2 or 1 do
            local trees, main = DB.Spec(group)
            if trees then
                local points = {}
                for i, tree in ipairs(trees) do points[i] = tree.spent end
                -- (the one in use in white, the other in grey)
                local c = group == active and 1 or 0.5
                GameTooltip:AddDoubleLine(main and main.name or L["None"], table.concat(points, " / "), c, c, c, c, c, c)
            end
        end
        if not ns.IsGamepadUI() then
            GameTooltip:AddLine(L["Click: Talents"], 0.7, 0.7, 0.7)
            if DB.HasDualSpec() then GameTooltip:AddLine(L["Right-click: Switch Spec"], 0.7, 0.7, 0.7) end
        end
    end,
    menu = function() DB.SwitchSpec() end,
    clicks = function() return { type1 = "click", clickbutton1 = _G.TalentMicroButton } end,
} }

-- how far into the level, for the line under Experience; none at the level cap
function DB.LevelShare()
    local max = UnitXPMax("player") or 0
    if max <= 0 or (IsPlayerAtEffectiveMaxLevel and IsPlayerAtEffectiveMaxLevel()) then return nil end
    return math_min(1, (UnitXP("player") or 0) / max)
end

--------------------------------------------------
-- 2b. TOOLTIPS of the Info Bar's values, which have none on the minimap
--------------------------------------------------
DB.TIPS = {}

-- Durability: each worn item, the worst first, and what a full repair costs
DB.WORN_LOW = 0.2
-- (the cost comes with the item's tooltip data, away from a vendor too; anything unreadable counts as none)
local function RepairCost(slot)
    local ok, cost = pcall(function()
        local data = C_TooltipInfo.GetInventoryItem("player", slot)
        local cost = data and data.repairCost
        return canaccessvalue(cost) and tonumber(cost) or 0
    end)
    return ok and cost or 0
end
function DB.TIPS.durability()
    GameTooltip:AddLine(_G.DURABILITY or "Durability")
    local worn, cost = {}, 0
    for slot = 1, 18 do
        local now, max = GetInventoryItemDurability(slot)
        if canaccessvalue(now) and canaccessvalue(max) and now and max and max > 0 then
            local link = GetInventoryItemLink("player", slot)
            worn[#worn + 1] = { slot = slot, share = now / max, name = canaccessvalue(link) and link or "?" }
            if now < max then cost = cost + RepairCost(slot) end
        end
    end
    if #worn == 0 then GameTooltip:AddLine(L["Nothing you wear can break."], 1, 1, 1) return end
    table.sort(worn, function(a, b)
        if a.share ~= b.share then return a.share < b.share end
        return a.slot < b.slot
    end)
    for _, item in ipairs(worn) do
        local low = item.share < DB.WORN_LOW
        GameTooltip:AddDoubleLine(item.name, ("%d%%"):format(math_floor(item.share * 100)), 1, 1, 1, 1, low and 0.25 or 1, low and 0.25 or 1)
    end
    if cost > 0 then
        GameTooltip:AddLine(" ")
        GameTooltip:AddDoubleLine(L["Repair Cost"], GetMoneyString(cost, true), 1, 0.82, 0, 1, 1, 1)
    end
end

-- Experience: the XP bar's own tooltip; at the level cap, the level alone
function DB.TIPS.xp()
    if not DB.LevelShare() then
        GameTooltip:AddLine((_G.LEVEL or "Level") .. " " .. (UnitLevel("player") or ""))
        return
    end
    ns.XPBar.TipLines(ns.XPBar.Experience())
end

-- Gold: this session's and today's gain or loss, and the gold of your characters on this realm. Kept per character
-- (ns.CharDB().gold) from the first login with the Data Bar on.
DB.SESSION_GAP = 300   -- seconds a /reload may take; anything longer is a new session
function DB.NoteGold(event, isLogin)
    local cash = GetMoney()
    if not (canaccessvalue(cash) and cash) then return end
    local char = ns.CharDB()
    local gold, today, now = char.gold, date("%Y%m%d"), GetServerTime()
    if event == "PLAYER_LOGOUT" then
        if gold then gold.left = now end
        return
    end
    if not gold then
        gold = {}
        char.gold = gold
    end
    if not DB.goldRead then
        DB.goldRead = true
        if isLogin or not (gold.session and gold.left) or now - gold.left > DB.SESSION_GAP then gold.session = cash end
        gold.name, gold.class, gold.realm = UnitName("player"), (select(2, UnitClass("player"))), GetRealmName()
        if gold.day ~= today then gold.now = cash end   -- (the day starts with what you logged in with)
    end
    if gold.day ~= today then gold.day, gold.dayStart = today, gold.now or cash end
    gold.now = cash
end
-- your characters on this realm, the richest first
function DB.GoldList()
    DB.NoteGold()
    local list, mine, realm = {}, ns.CharDB().gold, GetRealmName()
    for _, char in pairs(ns.db.global and ns.db.global.characters or {}) do
        local gold = type(char) == "table" and char.gold
        if gold and gold.now and gold.realm == realm then
            list[#list + 1] = { char = char, name = gold.name or "?", class = gold.class, now = gold.now, mine = gold == mine }
        end
    end
    table.sort(list, function(a, b)
        if a.now ~= b.now then return a.now > b.now end
        return a.name < b.name
    end)
    return list, mine
end
local function GoldChange(label, change)
    local r, g, b = 1, 1, 1
    if change > 0 then r, g, b = 0.3, 1, 0.3 elseif change < 0 then r, g, b = 1, 0.25, 0.25 end
    GameTooltip:AddDoubleLine(label, (change < 0 and "-" or "") .. GetMoneyString(math.abs(change), true), 1, 0.82, 0, r, g, b)
end
function DB.TIPS.gold()
    local list, mine = DB.GoldList()
    GameTooltip:AddLine(_G.MONEY or "Money")
    if mine then
        GoldChange(L["This Session"], mine.now - (mine.session or mine.now))
        GoldChange(L["Today"], mine.now - (mine.dayStart or mine.now))
    end
    if #list < 2 then return end
    GameTooltip:AddLine(" ")
    local total = 0
    for _, entry in ipairs(list) do
        local color = entry.class and RAID_CLASS_COLORS and RAID_CLASS_COLORS[entry.class]
        GameTooltip:AddDoubleLine(entry.name, GetMoneyString(entry.now, true), color and color.r or 1, color and color.g or 1, color and color.b or 1, 1, 1, 1)
        total = total + entry.now
    end
    GameTooltip:AddLine(" ")
    GameTooltip:AddDoubleLine(L["Gold on This Realm"], GetMoneyString(total, true), 1, 0.82, 0, 1, 1, 1)
    if not ns.IsGamepadUI() then GameTooltip:AddLine(L["Right-click: Remove a Character"], 0.7, 0.7, 0.7) end
end
-- right-click: take a character you deleted off the list (one you still play comes back at its next login)
function DB.GoldMenu(owner)
    local others = {}
    for _, entry in ipairs((DB.GoldList())) do
        if not entry.mine then others[#others + 1] = entry end
    end
    if #others == 0 then return end
    GameTooltip_Hide()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        ns.MenuTitle(root, L["Remove a Character"])
        for _, entry in ipairs(others) do
            root:CreateButton(entry.name, function() entry.char.gold = nil end)
        end
    end)
end

-- the clock: your saved raids, dungeons and world bosses, with the time until each resets
DB.LOCKOUTS_EVERY = 30
function DB.LockoutLines()
    -- (the server answers with UPDATE_INSTANCE_INFO, which draws the tooltip again)
    local now = GetTime()
    if not DB.lockoutsAt or now - DB.lockoutsAt > DB.LOCKOUTS_EVERY then
        DB.lockoutsAt = now
        RequestRaidInfo()
    end
    local list = {}
    for i = 1, GetNumSavedInstances() or 0 do
        local name, _, reset, _, locked, extended, _, isRaid, _, difficulty, bosses, killed = GetSavedInstanceInfo(i)
        if name and (locked or extended) then
            if difficulty and difficulty ~= "" then name = ("%s |cff999999%s|r"):format(name, difficulty) end
            if (bosses or 0) > 0 then name = ("%s |cff999999%d/%d|r"):format(name, killed or 0, bosses) end
            list[#list + 1] = { name = name, reset = reset or 0, order = isRaid and 1 or 3 }
        end
    end
    for i = 1, GetNumSavedWorldBosses and GetNumSavedWorldBosses() or 0 do
        local name, _, reset = GetSavedWorldBossInfo(i)
        if name then list[#list + 1] = { name = name, reset = reset or 0, order = 2 } end
    end
    if #list == 0 then return end
    table.sort(list, function(a, b)
        if a.order ~= b.order then return a.order < b.order end
        return a.name < b.name
    end)
    GameTooltip:AddLine(" ")
    GameTooltip:AddLine(L["Saved Raids and Dungeons"])
    for _, entry in ipairs(list) do
        GameTooltip:AddDoubleLine(entry.name, SecondsToTime(entry.reset, true, nil, 2), 1, 1, 1, 1, 1, 1)
    end
end

-- the Info Bar's values, read as the Info Bar reads them
for _, key in ipairs(DB.ITEMS) do
    local source = not UNITS[key] and ns.InfoSources and ns.InfoSources[key]
    if source then
        local opens = DB.OPENS[key]
        UNITS[key] = { {
            text = key == "xp" and function(size)
                ns.XPBar.NoteXP()
                return source.text(size)
            end or source.barText or source.text,
            events = source.events, every = source.every, sample = source.sample,
            tip = DB.TIPS[key] or source.tip, ownTip = not DB.TIPS[key], live = DB.TIPS[key] ~= nil,
            menu = key == "gold" and DB.GoldMenu or source.menu,
            skill = key == "xp" and DB.LevelShare or nil,
            crop = DB.CROP[key], lead = DB.LEADS[key] ~= nil, round = DB.LEADS[key] == "round",
            icon = DB.LEADS[key] and function(cell)
                if cell.lead then cell.icon:SetTexture(cell.lead) end
                return cell.lead ~= nil
            end or nil,
            clicks = opens and function() return { type1 = "click", clickbutton1 = _G[opens] } end or nil,
        } }
    end
end

--------------------------------------------------
-- 3. CELLS
--------------------------------------------------
local bar
local cells = {}      -- the cells in use, left to right in each section
local pool = {}       -- unit -> its cell

local Cell = {}

function Cell:Paint(over)
    local unit = self.unit
    local shown = unit.icon and unit.icon(self, over) or false
    self.icon:SetShown(shown)
    return shown
end

-- Reads the unit again. Returns whether the cell's width changed.
function Cell:Read()
    local unit = self.unit
    self.at = GetTime()
    local text = unit.text and unit.text(self.size)
    if unit.lead then self.lead, text = DB.SplitLead(text) end
    if unit.text then
        if (self.text:GetText() or "") ~= (text or "") then self.text:SetText(text or "") end
    end
    if unit.skill then self.skill = GetDb().progress ~= false and unit.skill() or nil end
    local icon = self:Paint(self.over)
    self.used = icon or (text ~= nil and text ~= "")
    self.measured = self.used and text and self.text:GetUnboundedStringWidth() or 0
    local width = 0
    if self.used then
        local iconWidth = icon and self.iconWidth or 0
        local textWidth = text and math_max(self.measured, self.sampleWidth or 0) or 0
        width = math_ceil(iconWidth + textWidth + (icon and text and C.ICON_GAP or 0)) + 2 * (unit.tight and 0 or C.CELL_PAD)
    end
    local track = self.skill ~= nil and self.used
    self.track:SetShown(track)
    self.fill:SetShown(track and self.skill > 0)
    if track and width > 0 then
        self.fill:SetWidth(math_max(1, (width - 2 * C.CELL_PAD) * self.skill))
    end
    if width == self.width then return false end
    self.width = width
    return true
end

local function OnEnter(cell)
    local unit = cell.unit
    cell.over = true
    for _, half in ipairs(cell.light) do half:SetShown(not unit.tight) end
    if unit.hover then unit.hover(cell, true) end
    if not unit.tip then return end
    if ns.Tooltips and ns.Tooltips.BarTooltipHidden and ns.Tooltips.BarTooltipHidden() then return end
    local _, y = bar:GetCenter()
    cell.tipAnchor = (y or 0) > (UIParent:GetHeight() or 0) / 2 and "ANCHOR_BOTTOM" or "ANCHOR_TOP"
    if unit.ownTip then unit.tip(cell) return end
    ns.OwnGameTooltip(cell, cell.tipAnchor)
    unit.tip(cell)
    GameTooltip:Show()
end
local function OnLeave(cell)
    cell.over = nil
    for _, half in ipairs(cell.light) do half:Hide() end
    if cell.unit.hover then cell.unit.hover(cell, false) end
    if GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
end

local function CellOf(unit)
    local cell = pool[unit]
    if cell then return cell end
    cell = CreateFrame("Frame", nil, bar)
    pool[unit] = cell
    cell.unit = unit
    cell.Paint, cell.Read = Cell.Paint, Cell.Read
    cell:SetFrameLevel(C.LEVEL + 3)
    -- pointed at: a soft light behind the text, brightest in the middle and gone at the cell's ends
    local bronze = ns.PALETTE.bronze4
    local clear, lit = CreateColor(bronze[1], bronze[2], bronze[3], 0), CreateColor(bronze[1], bronze[2], bronze[3], C.LIGHT)
    cell.light = {}
    for i, side in ipairs({ "LEFT", "RIGHT" }) do
        local half = cell:CreateTexture(nil, "BACKGROUND")
        half:SetPoint("TOP" .. side, 0, -C.INSET - 1)
        half:SetPoint("BOTTOM" .. side, 0, C.INSET + 1)
        half:SetPoint(side == "LEFT" and "RIGHT" or "LEFT", cell, "CENTER")
        half:SetColorTexture(1, 1, 1)
        half:SetGradient("HORIZONTAL", i == 1 and clear or lit, i == 1 and lit or clear)
        half:Hide()
        cell.light[i] = half
    end
    cell.icon = cell:CreateTexture(nil, "ARTWORK")
    if unit.round then
        local mask = cell:CreateMaskTexture()
        mask:SetAtlas("CircleMaskScalable")
        mask:SetAllPoints(cell.icon)
        cell.icon:AddMaskTexture(mask)
    end
    cell.text = cell:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    cell.text:SetWordWrap(false)
    -- Show Progress Bars: a thin line under a profession's skill, the level's experience or a faction's standing. The
    -- part still to go is faint, not black: black can't be seen on this dark bar, and a low skill looked like a stray dot
    cell.track = cell:CreateTexture(nil, "ARTWORK")
    cell.track:SetColorTexture(bronze[1], bronze[2], bronze[3], C.TRACK)
    cell.track:SetHeight(2)
    cell.track:SetPoint("BOTTOMLEFT", C.CELL_PAD, C.INSET + 2)
    cell.track:SetPoint("BOTTOMRIGHT", -C.CELL_PAD, C.INSET + 2)
    cell.fill = cell:CreateTexture(nil, "OVERLAY")
    cell.fill:SetColorTexture(bronze[1], bronze[2], bronze[3], 1)
    cell.fill:SetHeight(2)
    cell.fill:SetPoint("BOTTOMLEFT", cell.track, "BOTTOMLEFT")
    cell:SetScript("OnEnter", OnEnter)
    cell:SetScript("OnLeave", OnLeave)
    if unit.wheel then
        cell:SetScript("OnMouseWheel", function(self, delta) if not ns.IsGamepadUI() then unit.wheel(self, delta) end end)
    end
    if unit.menu or unit.press then
        cell:SetScript("OnMouseUp", function(self, button)
            if button == "RightButton" and unit.menu then unit.menu(self) end
            if button == "LeftButton" and unit.press and not ns.IsGamepadUI() then unit.press(self) end
        end)
    end
    return cell
end

-- Pointing at a cell while the bar can be seen; clicks only for the ones with a menu or a press of their own
function DB.CellMouse(cell)
    local on = (bar:GetAlpha() or 1) > C.SHOWN
    cell:EnableMouse(on)
    if cell.unit.wheel then cell:EnableMouseWheel(on) end
    if on and cell.SetMouseClickEnabled then cell:SetMouseClickEnabled(cell.unit.menu ~= nil or cell.unit.press ~= nil) end
end

-- the cell's font, and the sizes that follow from it and from the bar's height
function DB.StyleCell(cell)
    local db, unit = GetDb(), cell.unit
    local font = (unit.clock and db.clockFont or db.font) or {}
    local flags = font.flags or "NONE"
    if flags == "NONE" then flags = "" end
    ns.SetFont(cell.text, ns.GetFontPath(font.face), font.size or 12, flags)
    ns.ApplyShadow(cell.text, font)
    cell.size = tonumber((select(2, ns.GetWantedFont(cell.text)))) or font.size or 12
    -- every icon is drawn the same size: half the bar's height
    -- (an even number of pixels left over, so the same room above as below)
    local height = DB.Height()
    local drawn = math_floor(height * C.ICON + 0.5)
    if (height - drawn) % 2 == 1 then drawn = drawn + 1 end
    local micro = unit.micro
    cell.icon:ClearAllPoints()
    if micro then
        cell.iconWidth = drawn + C.MICRO_GAP
        if micro.portrait then
            cell.icon:SetSize(drawn + 2, drawn + 2)   -- (a round picture: a little larger to match)
            cell.icon:SetPoint("CENTER")
        else
            local scale = drawn / micro.drawn
            local tall = C.MICRO_ART_HEIGHT * scale
            cell.icon:SetSize(tall * DB.MicroAspect(micro.art), tall)
            cell.icon:SetPoint("CENTER", 0, -(micro.down or 0) * scale)
        end
    else
        if unit.round then drawn = drawn + 2 end   -- (as the portrait)
        cell.iconWidth = drawn
        cell.icon:SetSize(drawn, drawn)
        local crop = unit.crop or 0.08
        cell.icon:SetTexCoord(crop, 1 - crop, crop, 1 - crop)
        cell.icon:SetPoint("LEFT", cell, "LEFT", C.CELL_PAD, 0)
    end
    cell.text:ClearAllPoints()
    if unit.icon then cell.text:SetPoint("LEFT", cell.icon, "RIGHT", C.ICON_GAP, 0)
    else cell.text:SetPoint("CENTER", cell, "CENTER", 0, 0) end
    -- the widest text, measured in this font
    local sample = unit.sample
    if type(sample) == "function" then sample = sample() end
    cell.sampleWidth = 0
    if unit.lead then sample = select(2, DB.SplitLead(sample)) end
    cell.sample = sample
    if sample then
        cell.text:SetText(sample)
        cell.sampleWidth = cell.text:GetUnboundedStringWidth() or 0
        cell.text:SetText("")
    end
    cell.width = nil
end

function DB.MicroAspect(art)
    local info = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(MICRO_ART:format(art, "Up"))
    if info and info.width and info.height and info.height > 0 then return info.width / info.height end
    return C.MICRO_ASPECT
end

--------------------------------------------------
-- 4. LAYOUT AND UPDATES
--------------------------------------------------
function DB.Height()
    local db = GetDb()
    return db and tonumber(db.height) or C.HEIGHT
end
function DB.Width()
    local db = GetDb()
    if not db or db.fullWidth ~= false then return UIParent:GetWidth() end
    return math_min(tonumber(db.width) or C.WIDTH, UIParent:GetWidth())
end

-- Whether the bar can be seen: faded out, nothing is read
function DB.Awake()
    return bar ~= nil and bar:IsVisible() and (bar:GetAlpha() or 1) > C.SHOWN
end

local function Put(cell, x)
    cell.x = x
    cell:ClearAllPoints()
    cell:SetPoint("LEFT", bar, "LEFT", x, 0)
    cell:SetSize(math_max(1, cell.width or 1), bar:GetHeight())
    cell:SetShown(cell.used == true)
end
local function WidthOf(list, first, last)
    local total = 0
    for i = first or 1, last or #list do total = total + (list[i].width or 0) end
    return total
end

-- The cells in their places. Centre: with Centre the Clock (on), the clock at the bar's exact middle when it is
-- there, with the items before it on its left and the ones after it on its right; else the whole section centred. It gives way to the
-- side sections where they would overlap (many professions on a narrow screen), the right one first.
function DB.Place()
    if not bar then return end
    local width = bar:GetWidth()
    local x = C.PAD
    for _, cell in ipairs(bar.sides.left) do Put(cell, x); x = x + (cell.width or 0) end
    x = width - C.PAD - WidthOf(bar.sides.right)
    for _, cell in ipairs(bar.sides.right) do Put(cell, x); x = x + (cell.width or 0) end
    local centre = bar.sides.center
    x = (width - WidthOf(centre)) / 2
    for i, cell in ipairs(GetDb().centerClock ~= false and centre or {}) do
        if cell.unit.clock then x = (width - (cell.width or 0)) / 2 - WidthOf(centre, 1, i - 1) break end
    end
    x = math_min(x, width - C.PAD - WidthOf(bar.sides.right) - WidthOf(centre))
    x = math_max(x, C.PAD + WidthOf(bar.sides.left))
    for _, cell in ipairs(centre) do Put(cell, x); x = x + (cell.width or 0) end
    DB.PlaceClicks()
    DB.PlaceHandles()
end

local function Listens(unit, event)
    for _, e in ipairs(unit.events or {}) do if e == event then return true end end
    return false
end

-- Reads every cell (no arguments), the ones listening to an event, or the ones due by the timer
function DB.Update(event, arg)
    if not DB.Awake() then return end
    local moved, clicks = false, false
    for _, cell in ipairs(cells) do
        local unit = cell.unit
        if not event or (Listens(unit, event) and (event ~= "CVAR_UPDATE" or not unit.cvars or unit.cvars[arg])) then
            if cell:Read() then moved = true end
            if unit.reclick then clicks = true end
            -- a tooltip that is open on it follows
            if event and unit.live and cell.over and GameTooltip:IsOwned(cell) then OnEnter(cell) end
        end
    end
    if moved then DB.Place() elseif clicks then DB.PlaceClicks() end
    DB.Minute()
end
local function Tick()
    local now, moved = GetTime(), false
    for _, cell in ipairs(cells) do
        local every = cell.unit.every
        if every and now - (cell.at or 0) >= every - 0.05 and cell:Read() then moved = true end
    end
    if moved then DB.Place() end
end

-- One timer for the items that need it (FPS, Latency, Coords), only while the bar can be seen
function DB.Timer()
    local every
    if DB.Awake() then
        for _, cell in ipairs(cells) do
            local e = cell.unit.every
            if e and (not every or e < every) then every = e end
        end
    end
    if DB.ticker and DB.ticking ~= every then DB.ticker:Cancel(); DB.ticker = nil end
    if every and not DB.ticker then
        DB.ticker = C_Timer.NewTicker(every, Tick)
    end
    DB.ticking = every
end

-- The clock and the hearthstone's cooldown change once a minute: one call as the next minute starts
local function NeedsMinute(unit)
    if type(unit.minute) == "function" then return unit.minute() end
    return unit.minute
end
local function OnMinute()
    DB.minuteWaits = nil
    if not DB.Awake() then return end
    local moved = false
    for _, cell in ipairs(cells) do
        if cell.unit.minute and cell:Read() then moved = true end
    end
    if moved then DB.Place() end
    DB.Minute()
end
function DB.Minute()
    if DB.minuteWaits or not DB.Awake() then return end
    for _, cell in ipairs(cells) do
        if NeedsMinute(cell.unit) then
            DB.minuteWaits = true
            local second = GetCVarBool("timeMgrUseLocalTime") and tonumber(date("%S")) or GetServerTime() % 60
            C_Timer.After(60 - (second or 0) + 0.2, OnMinute)
            return
        end
    end
end

-- shown again after a fade: what changed meanwhile is read now
function DB.Woke()
    DB.Update()
    DB.Timer()
end

-- A font file that comes in late (Core.lua ns.FontRedraw) redraws its text at another width: the bar is
-- built again then, once, or the items would overlap. Looked at a moment after each of those redraws.
local measuring = 0
local function WidthChanged(cell)
    local text, was, shown = cell.text, cell.measured, nil
    -- (a text read since then has its new width already: the sample tells)
    if cell.sample then
        was, shown = cell.sampleWidth, text:GetText()
        text:SetText(cell.sample)
    end
    local now = text:GetUnboundedStringWidth() or 0
    if cell.sample then text:SetText(shown or "") end
    return cell.used and math.abs(now - (was or 0)) > 0.5
end
local function CheckWidths()
    for _, cell in ipairs(cells) do
        if WidthChanged(cell) then DB.Build() return end
    end
end
function DB.MeasureLater()
    measuring = measuring + 1
    local mine = measuring
    for _, delay in ipairs(ns.FontRedraw and ns.FontRedraw.AFTER_LOAD or {}) do
        C_Timer.After(delay + 0.2, function() if mine == measuring then CheckWidths() end end)
    end
end

local function OnEvent(_, event, arg)
    if event == "PLAYER_ENTERING_WORLD" then DB.Update() DB.MeasureLater() return end
    DB.Update(event, arg)
end

-- The items picked in the settings, as cells; their events; then one read of everything
function DB.Build()
    for _, cell in ipairs(cells) do cell:Hide() end
    cells = {}
    bar.sides = { left = {}, center = {}, right = {} }
    bar:UnregisterAllEvents()
    bar:RegisterEvent("PLAYER_ENTERING_WORLD")
    for _, side in ipairs(DB.SIDES) do
        for _, key in ipairs(DB.Items(side)) do
            for _, unit in ipairs(UNITS[key] or {}) do
                local cell = CellOf(unit)
                cell.item = key
                DB.StyleCell(cell)
                DB.CellMouse(cell)
                cells[#cells + 1] = cell
                table.insert(bar.sides[side], cell)
                for _, event in ipairs(unit.events or {}) do
                    if event:find("^UNIT_") then bar:RegisterUnitEvent(event, "player") else bar:RegisterEvent(event) end
                end
            end
        end
    end
    DB.cells = cells
    -- (hidden by a fade: the cells still get their places, so the click areas and the fade back in are right)
    for _, cell in ipairs(cells) do cell:Read() end
    DB.Place()
    DB.Timer()
    DB.Minute()
end

--------------------------------------------------
-- 5. CLICK AREAS
-- Secure buttons over the cells, on a holder of their own. They change only out of a fight; a change
-- wanted in one waits for its end. The holder's state driver, run by the game, decides whether they take
-- clicks: out of a fight as the bar shows or not, in a fight by its Visibility. None in the Gamepad UI:
-- the bar only shows its values there.
--------------------------------------------------
local clicks = { buttons = {} }
DB.clicks = clicks
local afterFight = CreateFrame("Frame")
afterFight:SetScript("OnEvent", function(self)
    self:UnregisterEvent("PLAYER_REGEN_ENABLED")
    DB.PlaceClicks()
end)

local ATTRIBUTES = { "type1", "type2", "clickbutton1", "clickbutton2", "spell1", "item1" }

-- a Blizzard button the game lets a secure button press (as Bags.lua's check)
local function Pressable(button)
    if not button then return false end
    if button.HasAccessConstraints and button:HasAccessConstraints() then return false end
    local aspect = Enum.ForbiddenAspect and Enum.ForbiddenAspect.ScriptedInput
    return not (aspect and button.HasAnyForbiddenAspects and button:HasAnyForbiddenAspects(aspect))
end

local function ClickButton(i)
    local button = clicks.buttons[i]
    if button then return button end
    button = CreateFrame("Button", "FlareUIDataBarClick" .. i, clicks.holder, "SecureActionButtonTemplate")
    clicks.buttons[i] = button
    button:SetFrameLevel(C.CLICK_LEVEL)
    button:RegisterForClicks("AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    -- clicks only: pointing goes through to the cell, whose tooltip runs addon code
    if button.SetMouseMotionEnabled then button:SetMouseMotionEnabled(false) end
    return button
end

-- in a fight the click areas stay only when the bar surely shows there
function DB.ClicksInFight()
    local V = ns.Visibility
    local show = V and V.GetShow and V:GetShow("databar") or "always"
    return show == "always" or ns.Conditions.Has(show, "combat") or ns.Conditions.Has(show, "mouseover")
end

function DB.PlaceClicks()
    if not bar or ns.IsGamepadUI() then return end
    if InCombatLockdown() then
        afterFight:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if not clicks.holder then
        local holder = CreateFrame("Frame", "FlareUIDataBarClicks", UIParent, "SecureHandlerStateTemplate")
        holder:SetAllPoints(UIParent)
        holder:SetFrameStrata("BACKGROUND")   -- (the bar's own)
        clicks.holder = holder
    end
    local editing = LEM:IsInEditMode()
    local used = 0
    for _, cell in ipairs(cells) do
        local wanted = cell.used and cell.unit.clicks and cell.unit.clicks() or nil
        if wanted then
            for i = 1, 2 do
                if wanted["type" .. i] == "click" and not Pressable(wanted["clickbutton" .. i]) then
                    wanted["type" .. i], wanted["clickbutton" .. i] = nil, nil
                end
            end
        end
        local left, bottom = cell:GetLeft(), cell:GetBottom()
        if wanted and (wanted.type1 or wanted.type2) and left and bottom then
            used = used + 1
            local button = ClickButton(used)
            for _, name in ipairs(ATTRIBUTES) do
                if button:GetAttribute(name) ~= wanted[name] then button:SetAttribute(name, wanted[name]) end
            end
            -- Friends, Guild, Gold and the hearthstone: a right-click goes through to the cell, for its menu
            local through = cell.unit.menu ~= nil
            if button.through ~= through and button.SetPassThroughButtons then
                button.through = through
                if through then button:SetPassThroughButtons("RightButton") else button:SetPassThroughButtons() end
            end
            -- placed on UIParent by numbers: anchored to the bar, it would lock the bar in a fight
            button:ClearAllPoints()
            button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
            button:SetSize(cell:GetWidth(), cell:GetHeight())
            button:Show()
        end
    end
    for i = used + 1, #clicks.buttons do clicks.buttons[i]:Hide() end
    local peace = DB.Awake() and not editing
    local rule = ("[combat] %s; %s"):format(DB.ClicksInFight() and not editing and "show" or "hide", peace and "show" or "hide")
    if clicks.rule ~= rule then
        clicks.rule = rule
        RegisterStateDriver(clicks.holder, "visibility", rule)
    end
end

--------------------------------------------------
-- 5b. TELEPORTS: right-click on the hearthstone
-- The other ways to travel you have learned: Astral Recall (shaman) and Teleport: Moonglade (druid) as they are, a
-- mage's in two sub-menus. The game's own menus can't cast a spell, so this one is made of secure buttons, in the
-- look of the game's menus. Out of a fight only: it closes as one starts. Placed on UIParent by numbers, as the
-- click areas are: anchored to the bar, it would lock the bar in a fight.
--------------------------------------------------
DB.TRAVEL = { 556, 18960 }
DB.TELEPORTS = { 3561, 3562, 3565, 3567, 3563, 3566, 1297659 }    -- (the last: Forever's Dalaran)
DB.PORTALS = { 10059, 11416, 11419, 11417, 11418, 11420 }
C.MENU = { ROW = 20, ICON = 16, TOP = 8, SIDE = 8, BOTTOM = 15, TEXT = 24, ARROW = 18, GAP = 2 }   -- (insets: the game's menu)
local travel = {}
DB.travel = travel

-- the spells you know, and the sub-menus with something in them
function DB.TravelList()
    local list = {}
    local function Known(spells)
        local known = {}
        for _, id in ipairs(spells) do if ns.IsPlayerSpell(id) then known[#known + 1] = { spell = id } end end
        return known
    end
    for _, entry in ipairs(Known(DB.TRAVEL)) do list[#list + 1] = entry end
    for _, group in ipairs({ { L["Teleports"], DB.TELEPORTS }, { L["Portals"], DB.PORTALS } }) do
        local known = Known(group[2])
        if #known > 0 then list[#list + 1] = { label = group[1], list = known } end
    end
    return list
end

function DB.TravelClose()
    if not travel.main or InCombatLockdown() then return end
    travel.main:Hide()
    travel.sub:Hide()
end

local function TravelRow(panel, i)
    local row = panel.rows[i]
    if row then return row end
    row = CreateFrame("Button", nil, panel, "SecureActionButtonTemplate")
    panel.rows[i] = row
    row:SetHeight(C.MENU.ROW)
    row:RegisterForClicks("LeftButtonUp")
    row:SetAttribute("useOnKeyDown", false)
    row.icon = row:CreateTexture(nil, "ARTWORK")
    row.icon:SetSize(C.MENU.ICON, C.MENU.ICON)
    row.icon:SetPoint("LEFT", 2, 0)
    row.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    row.text = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
    row.text:SetPoint("LEFT", C.MENU.TEXT, 0)
    row.arrow = row:CreateTexture(nil, "ARTWORK")
    row.arrow:SetSize(16, 16)
    row.arrow:SetTexture("Interface\\ChatFrame\\ChatFrameExpandArrow")
    row.arrow:SetPoint("RIGHT", -2, 0)
    local bronze = ns.PALETTE.bronze4
    row.glow = row:CreateTexture(nil, "BACKGROUND")
    row.glow:SetAllPoints()
    row.glow:SetColorTexture(bronze[1], bronze[2], bronze[3], C.LIGHT)
    row.glow:Hide()
    row:SetScript("OnEnter", function(self)
        self.glow:Show()
        if self.entry.list then DB.TravelOpen(travel.sub, self.entry.list, self) return end
        if panel == travel.main and not InCombatLockdown() then travel.sub:Hide() end
        ns.OwnGameTooltip(self, "ANCHOR_RIGHT")
        GameTooltip:SetSpellByID(self.entry.spell)
        GameTooltip:Show()
    end)
    row:SetScript("OnLeave", function(self)
        self.glow:Hide()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    row:SetScript("PostClick", function(self) if self.entry.spell then DB.TravelClose() end end)
    return row
end

local function TravelPanel(name)
    local panel = CreateFrame("Frame", name, UIParent)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel.ground = panel:CreateTexture(nil, "BACKGROUND")
    panel.ground:SetAtlas("common-dropdown-bg")
    panel.ground:SetPoint("TOPLEFT", -10, 3)
    panel.ground:SetPoint("BOTTOMRIGHT", 10, -3)
    panel.ground:SetAlpha(0.925)
    panel.rows = {}
    panel:Hide()
    return panel
end

-- Fills a panel and puts it by its owner: the bar's cell (above it, or below on a bar at the top), or for a
-- sub-menu the row it belongs to (on the right, or the left where the screen ends)
function DB.TravelOpen(panel, list, owner)
    if InCombatLockdown() then return end
    local m, widest = C.MENU, 0
    for i, entry in ipairs(list) do
        local row = TravelRow(panel, i)
        row.entry = entry
        row:SetAttribute("type", entry.spell and "spell" or nil)
        row:SetAttribute("spell", entry.spell)
        row.icon:SetTexture(C_Spell.GetSpellTexture(entry.spell or entry.list[1].spell))
        row.text:SetText(entry.label or C_Spell.GetSpellName(entry.spell) or "")
        row.arrow:SetShown(entry.list ~= nil)
        row.glow:Hide()
        widest = math_max(widest, row.text:GetUnboundedStringWidth() or 0)
        row:ClearAllPoints()
        row:SetPoint("TOPLEFT", m.SIDE, -m.TOP - (i - 1) * m.ROW)
        row:SetPoint("RIGHT", -m.SIDE, 0)
        row:Show()
    end
    for i = #list + 1, #panel.rows do panel.rows[i]:Hide() end
    local width = math_ceil(widest) + m.TEXT + m.ARROW + 2 * m.SIDE
    local height = #list * m.ROW + m.TOP + m.BOTTOM
    panel:SetSize(width, height)
    panel:ClearAllPoints()
    local left, bottom = owner:GetLeft() or 0, owner:GetBottom() or 0
    if panel == travel.sub then
        local main = travel.main
        local x = (main:GetLeft() or 0) + main:GetWidth() + m.GAP
        if x + width > UIParent:GetWidth() then x = (main:GetLeft() or 0) - width - m.GAP end
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", x, bottom + m.ROW + m.TOP)
    elseif bottom < UIParent:GetHeight() / 2 then
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom + owner:GetHeight() + m.GAP)
    else
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bottom - m.GAP)
    end
    panel:Show()
end

function DB.TravelMenu(cell)
    -- (the press that closed it was on the hearthstone: it stays closed)
    local again = travel.again
    travel.again = nil
    if again or ns.IsGamepadUI() or DB.Refused() then return end
    local list = DB.TravelList()
    if #list == 0 then return end
    if not travel.main then
        travel.main, travel.sub = TravelPanel("FlareUIDataBarTravel"), TravelPanel("FlareUIDataBarTravelSub")
        local watch = CreateFrame("Frame")
        watch:SetScript("OnEvent", function(_, event, button)
            if event == "GLOBAL_MOUSE_DOWN" then
                if travel.main:IsMouseOver() or (travel.sub:IsShown() and travel.sub:IsMouseOver()) then return end
                travel.again = button == "RightButton" and travel.cell:IsMouseOver() or nil
            end
            DB.TravelClose()
        end)
        -- (PLAYER_REGEN_DISABLED comes just before the game locks protected frames)
        travel.main:SetScript("OnShow", function()
            watch:RegisterEvent("GLOBAL_MOUSE_DOWN")
            watch:RegisterEvent("PLAYER_REGEN_DISABLED")
        end)
        travel.main:SetScript("OnHide", function() watch:UnregisterAllEvents() end)
        travel.watch = watch
    end
    travel.cell = cell
    if GameTooltip:IsOwned(cell) then GameTooltip:Hide() end
    travel.sub:Hide()
    DB.TravelOpen(travel.main, list, cell)
end

--------------------------------------------------
-- 6. THE BAR'S LOOK
--------------------------------------------------
function DB.Skin()
    local db = GetDb()
    bar:SetSize(DB.Width(), DB.Height())
    local ground = ns.PALETTE.ground
    bar.ground:SetColorTexture(ground[1], ground[2], ground[3], tonumber(db.opacity) or 0.75)
    local name = db.borderTexture or DB.DEFAULT_BORDER
    if name ~= "None" and not LSM:IsValid("border", name) then name = DB.DEFAULT_BORDER end
    local inset = name == "None" and 0 or C.INSET
    bar.ground:ClearAllPoints()
    bar.ground:SetPoint("TOPLEFT", inset, -inset)
    bar.ground:SetPoint("BOTTOMRIGHT", -inset, inset)
    -- the border art's outer pixel is see-through: the frame may pass the screen's edge by it, no further, or the
    -- bottom line would be cut thinner than the top one
    local out = name == "None" and 0 or 1
    bar:SetClampRectInsets(out, -out, -out, out)
    if name == "None" then
        bar.edge:SetBackdrop(nil)
    else
        local file = LSM:Fetch("border", name)
        bar.edge:SetBackdrop(ns.EdgeBackdropOf(file, ns.BorderEdgeSize(file, 16)))
        local c = ns.BORDER_COLOR
        bar.edge:SetBackdropBorderColor(c.r, c.g, c.b, c.a)
    end
end

--------------------------------------------------
-- 6b. DRAG TO REORDER, from the settings' Reorder Items button: the settings window steps aside, a handle over each
-- item takes the drag, a gold line shows where it would land in its section, and letting go puts it there. Done
-- brings the window back.
--------------------------------------------------
local handles, dragged = {}, nil
DB.handles = handles

-- the items seen in a section, left to right: { item, left, right }. An item may be several cells (the micro menu).
function DB.Blocks(side)
    local list = {}
    for _, cell in ipairs(bar.sides[side]) do
        if cell.used and (cell.width or 0) > 0 then
            local last = list[#list]
            if last and last.item == cell.item then last.right = cell.x + cell.width
            else list[#list + 1] = { item = cell.item, left = cell.x, right = cell.x + cell.width } end
        end
    end
    return list
end

-- Where an item dropped at x lands: the item it goes in front of (nil: last), and where to draw the line
function DB.DropAt(side, item, x)
    local edge
    for _, block in ipairs(DB.Blocks(side)) do
        if block.item ~= item then
            if x < (block.left + block.right) / 2 then return block.item, block.left end
            edge = block.right
        end
    end
    return nil, edge
end

-- Puts an item in front of another one of its section, or last
function DB.MoveItem(side, item, before)
    if item == before or not DB.PlaceOf(side, item) then return end
    local list = {}
    for _, key in ipairs(DB.Items(side)) do
        if key == before then list[#list + 1] = item end
        if key ~= item then list[#list + 1] = key end
    end
    if not before then list[#list + 1] = item end
    GetDb()[side] = table.concat(list, ",")
end

local function CursorX()
    return (GetCursorPosition()) / bar:GetEffectiveScale() - (bar:GetLeft() or 0)
end
local function DragMove()
    local _, edge = DB.DropAt(dragged.side, dragged.item, CursorX())
    local line = handles.line
    line:ClearAllPoints()
    line:SetPoint("TOP", bar, "TOPLEFT", edge or 0, -C.INSET)
    line:SetPoint("BOTTOM", bar, "BOTTOMLEFT", edge or 0, C.INSET)
    line:SetShown(edge ~= nil)
end
local function DragEnd(self, dropped)
    if not dragged or dragged ~= self then return end
    dragged = nil
    self:SetScript("OnUpdate", nil)
    handles.line:Hide()
    for _, cell in ipairs(cells) do cell:SetAlpha(1) end
    if dropped then
        DB.MoveItem(self.side, self.item, (DB.DropAt(self.side, self.item, CursorX())))
        DB.Build()
    end
end

local function HandleOf(item)
    local handle = handles[item]
    if handle then return handle end
    handle = CreateFrame("Frame", nil, handles.holder)
    handles[item] = handle
    handle.item = item
    handle.glow = handle:CreateTexture(nil, "OVERLAY")
    handle.glow:SetAllPoints()
    local bronze = ns.PALETTE.bronze4
    handle.glow:SetColorTexture(bronze[1], bronze[2], bronze[3], 0.3)
    handle.glow:Hide()
    handle:EnableMouse(true)
    handle:RegisterForDrag("LeftButton")
    handle:SetScript("OnEnter", function(self)
        self.glow:Show()
        ns.OwnGameTooltip(self, "ANCHOR_TOP")
        GameTooltip:AddLine(DB.ItemName(self.item), 1, 1, 1)
        GameTooltip:AddLine(L["Drag to reorder"])
        GameTooltip:Show()
    end)
    handle:SetScript("OnLeave", function(self)
        self.glow:Hide()
        if GameTooltip:IsOwned(self) then GameTooltip:Hide() end
    end)
    handle:SetScript("OnDragStart", function(self)
        dragged = self
        GameTooltip:Hide()
        for _, cell in ipairs(cells) do if cell.item == self.item then cell:SetAlpha(0.35) end end
        self:SetScript("OnUpdate", DragMove)
    end)
    handle:SetScript("OnDragStop", function(self) DragEnd(self, true) end)
    handle:SetScript("OnHide", function(self) DragEnd(self, false) end)
    return handle
end

-- over the items of every section that has two or more (one alone has nowhere to go)
function DB.PlaceHandles()
    if dragged then return end
    local on = DB.reordering == true
    if not on and not handles.holder then return end
    if not handles.holder then
        handles.holder = CreateFrame("Frame", nil, bar)
        handles.holder:SetAllPoints()
        -- (over the click areas, so a drag never uses the item)
        handles.holder:SetFrameStrata("HIGH")
        handles.line = handles.holder:CreateTexture(nil, "OVERLAY", nil, 7)
        handles.line:SetColorTexture(1, 0.82, 0, 1)
        handles.line:SetWidth(2)
        handles.line:Hide()
    end
    handles.holder:SetShown(on)
    local used = {}
    for _, side in ipairs(DB.SIDES) do
        local blocks = on and DB.Blocks(side) or {}
        for _, block in ipairs(#blocks > 1 and blocks or {}) do
            local handle = HandleOf(block.item)
            used[block.item] = true
            handle.side = side
            handle:ClearAllPoints()
            handle:SetPoint("LEFT", bar, "LEFT", block.left, 0)
            handle:SetSize(block.right - block.left, bar:GetHeight() - 2 * C.INSET)
            handle:Show()
        end
    end
    for _, item in ipairs(DB.ITEMS) do
        if handles[item] and not used[item] then handles[item]:Hide() end
    end
end

-- the Visibility module keeps the bar shown meanwhile
function DB:IsSettingsPreview() return DB.reordering == true end
function DB.StopReorder(reopen)
    if not DB.reordering then return end
    DB.reordering = nil
    DB.done:Hide()
    DB.PlaceHandles()
    if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
    if reopen and ns.SettingsPanel then ns.SettingsPanel:Open("db") end
end
function DB.StartReorder()
    if not bar or DB.reordering then return end
    if not DB.done then
        local done = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
        done:SetSize(180, 34)
        done:SetPoint("CENTER")
        done:SetFrameStrata("DIALOG")
        done:SetText(L["Done"])
        done:SetScript("OnClick", function() DB.StopReorder(true) end)
        done.hint = done:CreateFontString(nil, "OVERLAY", "GameFontHighlightLarge")
        done.hint:SetPoint("BOTTOM", done, "TOP", 0, 10)
        done.hint:SetText(L["Drag the items on the Data Bar to reorder them."])
        done:Hide()
        DB.done = done
    end
    DB.reordering = true
    if ns.SettingsPanel then ns.SettingsPanel:Hide() end
    if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
    bar:SetAlpha(1)   -- (Visibility on Never sets it once and lets go)
    DB.Update()
    DB.PlaceHandles()
    DB.done:Show()
end

--------------------------------------------------
-- 7. POSITION (per Edit Mode layout) AND EDIT MODE
--------------------------------------------------
local function Store(layoutName)
    local db = GetDb()
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.layouts = db.layouts or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(db.layouts, layoutName)
end

function DB.Position(layoutName)
    if not bar then return end
    local store = Store(layoutName)
    local pos = store.point and store or C.POSITION
    -- Full Width: always across the whole screen, only up and down is yours
    local x = GetDb().fullWidth ~= false and 0 or pos.x or 0
    bar:ClearAllPoints()
    bar:SetPoint(pos.point, UIParent, pos.point, x, pos.y or 0)
    DB.PlaceClicks()
end

local function OnMoved(_, layoutName, point, x, y)
    local store = Store(layoutName)
    store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
    DB.Position(layoutName)
end

-- the XP bar's snapping (the action bars, the screen's top and bottom), kept in the middle at Full Width
function DB.SnapTarget(frame)
    local snap = ns.XPBar and ns.XPBar.SnapTarget
    local x, y
    if snap then x, y = snap(frame) end
    if x and GetDb().fullWidth ~= false then x = UIParent:GetWidth() / 2 end
    return x, y
end

local function Relayout()
    DB.Skin()
    DB.Position()
    DB.Build()
    DB.MeasureLater()
    if ns.Minimap and ns.Minimap.ApplyTopBar then ns.Minimap.ApplyTopBar() end
end

-- Content: one dropdown, a submenu of ticks per section, each tick with its place, as the unit frames' Health Text
DB.SIDE_NAMES = { left = L["Left"], center = L["Centre"], right = L["Right"] }
function DB.Summary()
    local parts = {}
    for i, side in ipairs(DB.SIDES) do parts[i] = DB.SIDE_NAMES[side] .. " " .. #DB.Items(side) end
    return table.concat(parts, "  " .. (ns.DOT or "\194\183") .. "  ")
end
function DB.ContentRow()
    local function Changed(owner)
        Relayout()
        if owner and owner.OverrideText then owner:OverrideText(DB.Summary()) end
    end
    return {
        name = L["Content"], kind = LEM.SettingType.Dropdown,
        desc = L["What the left, centre and right of the bar show. Reorder them with Reorder Items in the settings."],
        generator = function(owner, root)
            for _, side in ipairs(DB.SIDES) do
                local sub = root:CreateButton(DB.SIDE_NAMES[side])
                sub:CreateCheckbox(L["None"], function() return #DB.Items(side) == 0 end, function()
                    DB.Toggle(side, "none")
                    Changed(owner)
                end)
                for _, item in ipairs(DB.ITEMS) do
                    local label = DB.ItemName(item)
                    local box = sub:CreateCheckbox(label, function() return DB.PlaceOf(side, item) ~= nil end, function()
                        DB.Toggle(side, item)
                        Changed(owner)
                    end)
                    if box and box.AddInitializer then
                        box:AddInitializer(function(button)
                            if not button.fontString then return end
                            local place = DB.PlaceOf(side, item)
                            button.fontString:SetText(place and (label .. "  |cffffd100" .. place .. "|r") or label)
                        end)
                    end
                end
            end
            if owner.OverrideText then owner:OverrideText(DB.Summary()) end
        end,
        get = function() return DB.Summary() end,
        -- Edit Mode's Revert Changes: the three sections as stored
        save = function()
            local copy = {}
            for _, side in ipairs(DB.SIDES) do copy[side] = GetDb()[side] end
            return copy
        end,
        restore = function(copy)
            for _, side in ipairs(DB.SIDES) do GetDb()[side] = copy[side] end
            Changed()
        end,
        -- Edit Mode's Reset: every section back to its default
        set = function(_, _, reset)
            if not reset then return end
            local defaults = ns.defaults.profile.databar
            for _, side in ipairs(DB.SIDES) do GetDb()[side] = defaults[side] end
            Changed()
        end,
    }
end

local function EditRows()
    local kinds = LEM.SettingType
    return ns.EditSection("Frame", {
        DB.ContentRow(),
        { name = L["Width"], kind = kinds.Slider, default = C.WIDTH, minValue = 300, maxValue = 2560, valueStep = 1,
          hidden = function() return GetDb().fullWidth ~= false end,
          get = function() return GetDb().width or C.WIDTH end,
          set = function(_, value) GetDb().width = value; Relayout() end },
        { name = L["Height"], kind = kinds.Slider, default = C.HEIGHT, minValue = 20, maxValue = 48, valueStep = 1,
          get = function() return DB.Height() end,
          set = function(_, value) GetDb().height = value; Relayout() end },
        { name = L["Full Width"], kind = kinds.Checkbox, default = true,
          get = function() return GetDb().fullWidth ~= false end,
          set = function(_, value)
              GetDb().fullWidth = value and true or false
              Relayout()
              LEM:RefreshFrameSettings(bar)   -- (Width shows or hides)
          end },
    })
end

--------------------------------------------------
-- 8. PUBLIC
--------------------------------------------------
function DB:ShouldLoad()
    local db = GetDb()
    return db and db.enabled or false
end

-- Hide Minimap Top Bar: the bar shows the zone and the time itself, so the square minimap can do without its own
-- (Minimap.lua MM.ApplyTopBar). CanHideMinimapBar: both are on the bar, and the minimap is FlareUI's square one.
function DB.CanHideMinimapBar()
    local mm = ns.db and ns.db.profile and ns.db.profile.minimap
    if not (mm and mm.enabled and mm.style ~= "round") then return false end
    local found = {}
    for _, side in ipairs(DB.SIDES) do
        for _, item in ipairs(DB.Items(side)) do found[item] = true end
    end
    return found.zone == true and found.clock == true
end
function DB.HidesMinimapBar()
    return bar ~= nil and GetDb().hideMinimapBar == true and DB.CanHideMinimapBar()
end

-- for the Visibility module's fader
function DB:GetFrame() return bar end

function DB:Refresh()
    if bar then Relayout() end
end

function DB:Init()
    if self.initialized or not GetDb() then return end
    self.initialized = true
    bar = CreateFrame("Frame", "FlareUI_DataBar", UIParent)
    -- behind the rest of the interface: a bar, the buffs or the XP bar placed over it stay in front and keep their clicks
    bar:SetFrameStrata("BACKGROUND")
    bar:SetFrameLevel(C.LEVEL)
    bar:SetClampedToScreen(true)
    bar.ground = bar:CreateTexture(nil, "BACKGROUND")
    bar.edge = CreateFrame("Frame", nil, bar, "BackdropTemplate")
    bar.edge:SetAllPoints()
    bar.edge:SetFrameLevel(C.LEVEL + 1)
    bar.sides = { left = {}, center = {}, right = {} }
    bar:SetScript("OnEvent", OnEvent)
    bar:SetScript("OnShow", DB.Woke)
    bar:SetScript("OnHide", DB.Timer)
    -- faded out (Visibility): no tooltips, no clicks, no reads
    local awake = true
    hooksecurefunc(bar, "SetAlpha", function(_, alpha)
        local on = (alpha or 1) > C.SHOWN
        if on == awake then return end
        awake = on
        for _, cell in ipairs(cells) do DB.CellMouse(cell) end
        DB.Woke()
        DB.PlaceClicks()
    end)
    if ns.Visibility and ns.Visibility.Refresh then
        hooksecurefunc(ns.Visibility, "Refresh", function() DB.PlaceClicks() end)
    end

    -- the gold is noted whether or not it is on the bar
    local purse = CreateFrame("Frame")
    for _, event in ipairs({ "PLAYER_ENTERING_WORLD", "PLAYER_MONEY", "PLAYER_LOGOUT" }) do purse:RegisterEvent(event) end
    purse:SetScript("OnEvent", function(_, event, isLogin) DB.NoteGold(event, event == "PLAYER_ENTERING_WORLD" and isLogin) end)

    LEM:AddFrame(bar, OnMoved, C.POSITION, L["FlareUI Data Bar"])
    if LEM.SetFrameSnapper then LEM:SetFrameSnapper(bar, DB.SnapTarget) end
    LEM:AddFrameSettings(bar, EditRows())
    LEM:RegisterCallback("layout", function(layoutName) DB.Position(layoutName) end)
    LEM:RegisterCallback("enter", function() DB.StopReorder(); DB.PlaceClicks() end)
    LEM:RegisterCallback("exit", function() DB.Position() end)

    Relayout()
    C_Timer.After(0, function()
        if ns.Visibility and ns.Visibility.Refresh then ns.Visibility:Refresh() end
        -- (the first frame has the bar's real place)
        DB.PlaceClicks()
    end)
end
