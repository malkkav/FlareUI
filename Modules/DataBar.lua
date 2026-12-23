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
DB.ITEMS = { "micro", "zone", "clock", "professions", "hearthstone", "gold", "bags", "durability", "ammo", "shards",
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
-- Blizzard's Game Menu button only works with the pointer on that very button. ShowUIPanel hands the work to
-- Blizzard's own secure code, so the menu opened here is as good as Escape's. Not in a fight: refused there.
function DB.ToggleGameMenu()
    local menu = _G.GameMenuFrame
    if not menu or InCombatLockdown() then return end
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

-- professions: your two main ones, each with a thin line for the skill. Pointing at one lists them all.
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
UNITS.professions = {}
for slot = 1, 2 do
    UNITS.professions[slot] = {
        text = function()
            local p = Profession((select(slot, GetProfessions())))
            return p and p.name or nil
        end,
        skill = function()
            local p = Profession((select(slot, GetProfessions())))
            if not p then return nil end
            -- mastered: no line. (75 of 75 keeps its full line: a trainer can take it further)
            if p.max >= C.SKILL_CAP and p.rank >= p.max then return nil end
            return p.max > 0 and math_min(1, p.rank / p.max) or 0
        end,
        events = { "SKILL_LINES_CHANGED", "SPELLS_CHANGED" }, reclick = true,
        tip = ProfessionTip,
        clicks = function() return ProfessionClicks(slot) end,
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
    tip = function() GameTooltip:SetItemByID(C.HEARTHSTONE) end,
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

-- reputation: the faction tracked on the game's Reputation tab, read as the XP bar reads it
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
        if rep then ns.XPBar.TipLines(rep) return end
        GameTooltip:AddLine(_G.REPUTATION or "Reputation")
        GameTooltip:AddLine(L["No faction tracked. Pick one on the Reputation tab of your character window."], 1, 1, 1, true)
    end,
    clicks = function() return { type1 = "click", clickbutton1 = _G.CharacterMicroButton } end,
} }

-- the master volume, as the chat's button: the speaker alone, the volume on its tooltip; click to mute, the wheel to change it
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
        if now > 0 then DB.volumeWas = now end
        DB.SetVolume(cell, now > 0 and 0 or DB.volumeWas or 1)
    end,
    wheel = function(cell, delta) DB.SetVolume(cell, DB.Volume() + delta * 0.05) end,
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
            end or source.text,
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
    local width = 0
    if self.used then
        local iconWidth = icon and self.iconWidth or 0
        local textWidth = text and math_max(self.text:GetUnboundedStringWidth() or 0, self.sampleWidth or 0) or 0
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

-- The cells in their places. Centre: the clock at the bar's exact middle when it is there, with the items
-- before it on its left and the ones after it on its right; else the whole section centred.
function DB.Place()
    if not bar then return end
    local width = bar:GetWidth()
    local x = C.PAD
    for _, cell in ipairs(bar.sides.left) do Put(cell, x); x = x + (cell.width or 0) end
    x = width - C.PAD - WidthOf(bar.sides.right)
    for _, cell in ipairs(bar.sides.right) do Put(cell, x); x = x + (cell.width or 0) end
    local centre = bar.sides.center
    x = (width - WidthOf(centre)) / 2
    for i, cell in ipairs(centre) do
        if cell.unit.clock then x = (width - (cell.width or 0)) / 2 - WidthOf(centre, 1, i - 1) break end
    end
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

local function OnEvent(_, event, arg)
    if event == "PLAYER_ENTERING_WORLD" then DB.Update() return end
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
        holder:SetFrameStrata("LOW")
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
            -- Friends, Guild and Gold: a right-click goes through to the cell, for its menu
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
        { name = L["Width"], kind = kinds.Slider, default = C.WIDTH, minValue = 300, maxValue = 2560, valueStep = 10,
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
    -- under the action bars, so a bar placed over it keeps its clicks
    bar:SetFrameStrata("LOW")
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
