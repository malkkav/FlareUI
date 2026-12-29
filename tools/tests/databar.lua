-- The Data Bar: the whole module, its settings page's saving and its click areas, with a fake Edit Mode).
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local function noop() end

-- widget pieces the shared double leaves out
local meta = getmetatable(env.UIParent)
local W = meta.__index
W.SetPassThroughButtons = function(self, ...) self.passes = ... end
W.SetMouseClickEnabled = function(self, on) self.clicksOn = on end
W.SetMouseMotionEnabled = function(self, on) self.motionOn = on end
W.IsOwned = function(self, owner) return self.owner == owner end
W.ClearLines = function(self) self.lines = {} end
W.SetItemByID = function(self, id) self.item = id end
W.AddDoubleLine = function(self, a, b) self:AddLine(a .. "=" .. b) end
-- real places, for frames anchored on one LEFT point to the bar
function W:GetLeft()
    local p = self.points[1]
    if p and p[1] == "LEFT" and type(p[4]) == "number" then return p[4] end
    return self.left or 0
end
function W:GetBottom() return 0 end

local callbacks, edit = {}, { SettingType = { Slider = "slider", Checkbox = "checkbox" }, layout = "Modern" }
function edit:GetActiveLayoutName() return self.layout end
function edit:IsInEditMode() return self.editing == true end
function edit:AddFrame(_, move, default, name) self.move, self.default, self.name = move, default, name end
function edit:SetFrameSnapper(_, fn) self.snap = fn end
function edit:AddFrameSettings(_, rows) self.rows = type(rows) == "function" and rows() or rows end
function edit:RefreshFrameSettings() self.refreshed = true end
function edit:RegisterCallback(event, fn) callbacks[event] = fn end
local media = { IsValid = function(_, _, name) return name == "FlareUI Thick" or name == "Custom" end,
    Fetch = function(_, _, name) return "border/" .. name end }
env.LibStub = function(name) return name == "FlareEditMode" and edit or media end

local calls, cvars, minute = {}, {}, "9:41"
local prof = { [1] = { "Mining", 11, 75, 150, 1, 10, 186 }, [2] = { "Smithing", 12, 150, 150, 1, 20, 164 }, [5] = { "Cooking", 13, 30, 75, 1, 30, 185 } }
local held, skills = {}, {}
env.GetInventoryItemID = function(_, slot) return held[slot] end
env.C_SkillInfo = { GetSkillLineInfoByID = function(id) return skills[id] end }
local hearth, cooldown = 6948, { 0, 0 }
env.canaccessvalue = function(v) return v ~= "SECRET" end
env.GetProfessions = function() return prof[1] and 1, prof[2] and 2, nil, nil, 5 end
env.GetProfessionInfo = function(i) return unpack(prof[i] or {}) end
env.GetBindLocation = function() return "Goldshire" end
env.GameTime_GetTime = function() return minute end
env.GameTime_UpdateTooltip = function() env.GameTooltip:AddLine("time") end
env.GetCVarBool = function(name) return cvars[name] == true end
env.GetServerTime = function() return 30 end
env.date = os.date
local purse, day, char = 1000, "20261222", {}
env.GetMoney = function() return purse end
env.date = function(fmt, ...) return fmt == "%Y%m%d" and day or os.date(fmt, ...) end
env.GetRealmName, env.UnitName, env.UnitClass = function() return "Realm" end, function() return "Me" end, function() return "Mage", "MAGE" end
env.GetMoneyString = function(v) return v .. "c" end
env.SecondsToTime = function(v) return v .. "s" end
env.UnitLevel = function() return 60 end
env.SetPortraitTexture = function(tex) tex:SetTexture("portrait") end
env.Enum = { SpellBookSpellBank = { Player = 0 }, ForbiddenAspect = { ScriptedInput = 1 } }
env.C_Texture = { GetAtlasInfo = function() return { width = 32, height = 41 } end }
env.C_SpellBook = { GetSpellBookItemInfo = function(slot) return { spellID = slot * 100 } end }
env.C_TradeSkillUI = { CanTradeSkillShowCraftingUI = function(id) return id == 2100 end }
env.C_Item = { GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, id < 100 and 2 or 4, id % 100 end, GetItemIconByID = function() return 5 end, GetItemCount = function() return hearth and 1 or 0 end }
env.GetMinimapZoneText = function() return "Deathknell" end
env.GetZoneText, env.GetSubZoneText = function() return "Tirisfal Glades" end, function() return "Deathknell" end
env.C_PvP = { GetZonePVPInfo = function() return "friendly" end }
env.ShowUIPanel, env.HideUIPanel = function(f) f:Show() end, function(f) f:Hide() end
env.GameMenuFrame = env.CreateFrame("Frame", "GameMenuFrame", env.UIParent)
env.GameMenuFrame:Hide()
env.C_Container = { GetItemCooldown = function() return unpack(cooldown) end }
env.RegisterStateDriver = function(frame, state, rule)
    assert(not ui.combat, "no protected change in a fight")
    frame.rule = rule
end
for _, name in ipairs({ "CharacterMicroButton", "ProfessionMicroButton", "SpellbookMicroButton", "TalentMicroButton", "LegacyMicroButton",
    "QuestLogMicroButton", "GuildMicroButton", "LFDMicroButton", "CollectionsMicroButton", "MainMenuMicroButton",
    "MainMenuBarBackpackButton", "QuickJoinToastButton", "GameTimeFrame", "TimeManagerClockButton" }) do
    local button = env.CreateFrame("Button", name, env.UIParent)
    button.HasAccessConstraints = function(self) return self.locked == true end
    button.HasAnyForbiddenAspects = function() return false end
    button.tooltipText = name .. " (K)"
end
env.TalentMicroButton:Disable()
env.MinimapCluster = { ZoneTextButton = env.CreateFrame("Button", nil, env.UIParent) }
env.MinimapCluster.ZoneTextButton.HasAccessConstraints = function() return false end
env.MinimapCluster.ZoneTextButton.HasAnyForbiddenAspects = function() return false end

env.GetNumSavedInstances, env.RequestRaidInfo = function() return 0 end, noop
local db = {
    enabled = true, borderTexture = "FlareUI Thick", opacity = 0.75, fullWidth = true, width = 1000, height = 28,
    left = "micro", center = "zone,clock,professions", right = "durability,bags,gold,hearthstone",
    font = { face = "A", size = 12, flags = "NONE" }, clockFont = { face = "B", size = 16, flags = "OUTLINE" },
}
local money, show, strips, reads = "12g", "always", nil, 0
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { databar = db } },
    PALETTE = { ground = { 0, 0, 0 }, bronze4 = { 1, 1, 1 } }, BORDER_COLOR = { r = 1, g = 1, b = 1, a = 1 },
    LayoutHome = function(layouts, key) layouts[key] = layouts[key] or {}; return layouts[key] end,
    EditSection = function(_, rows) return rows end,
    SetFont = function(w, ...) w:SetFont(...) end, GetFontPath = function(face) return "Fonts/" .. face end,
    GetWantedFont = function(w) return w:GetFont() end, ApplyShadow = noop,
    BorderEdgeSize = function(_, size) return size end, EdgeBackdropOf = function(file, size) return { edgeFile = file, edgeSize = size } end,
    OwnGameTooltip = function(owner, anchor) env.GameTooltip.lines = nil; env.GameTooltip:SetOwner(owner, anchor) end,
    IsGamepadUI = function() return ui.gamepad == true end,
    Conditions = { Has = function(value, token) return ("," .. value .. ","):find("," .. token .. ",", 1, true) ~= nil end },
    Visibility = { Refresh = noop, GetShow = function() return show end },
    XPBar = { SnapTarget = function() return 700, 14 end, Reputation = function(data) if data then return data.rep end return calls.rep end,
        TipLines = function(rep) env.GameTooltip:AddLine(rep.name) return true end },
    Chat = { VolumeMenu = function(owner) calls.volume = owner end, VolumeIcon = function() return "speaker" end,
        VolumeTip = function() env.GameTooltip:AddLine(env.C_CVar.GetCVar("Sound_MasterVolume")) end },
    ObjectiveTracker = { C = { ART_TITLE = "t", ART_KNOB_IN = 2, ART_TITLE_LEFT = 1, ART_TITLE_RIGHT = 8, ART_FOOT_BAND = {}, ART_FOOT_Y = 2.5 },
        Build = { ArtReach = function() return 4 end, PlaceStrip = function() strips = true end, HideStrip = function() strips = false end } },
    InfoSources = {
        gold = { text = function(size) calls.size = size; return money end, events = { "PLAYER_MONEY" } },
        bags = { text = function() return "|TInterface\\Buttons\\Bag:0:0:0:-1|t 3/16" end, events = { "BAG_UPDATE_DELAYED" } },
        durability = { text = function() return "|T136:0|t 90%" end, events = { "UPDATE_INVENTORY_DURABILITY" } },
        fps = { text = function() reads = reads + 1; return "60 fps" end, every = 1, sample = "888 fps" },
        xp = { text = function() return "XP 25%" end, events = { "PLAYER_XP_UPDATE" }, sample = "XP 88%" },
        biome = { text = function() return calls.biome or "-" end, barText = function() return calls.biome end, events = { "ZONE_CHANGED" } },
        friends = { text = function() return "Friends 1" end, sample = function() return "Friends 88" end, events = { "FRIENDLIST_UPDATE" },
            tip = function(owner) calls.tip = owner.tipAnchor end, menu = function() calls.menu = true end },
    },
}
ns.db.global = { characters = { me = char } }
ns.CharDB = function() return char end
ns.IsPlayerSpell = function() return false end
ns.XPBar.NoteXP = function() calls.noted = (calls.noted or 0) + 1 end
ns.XPBar.Experience = function() return { name = "xp tip" } end
ui:load("Modules/DataBar.lua", ns)
local D = ns.DataBar
assert(ns.modules.DataBar == D and D:ShouldLoad())
D:Init()
ui:flushTimers()
local bar = assert(env.FlareUI_DataBar)
local function texts(side)
    local list = {}
    for _, cell in ipairs(bar.sides[side]) do if cell.used and cell.unit.text then list[#list + 1] = cell.text:GetText() end end
    return table.concat(list, "|")
end

-- look: Full Width, the default border, the money in the bar's own font size
assert(bar:GetWidth() == 1920 and bar:GetHeight() == 28)
assert(strips == nil, "no second line over the border's own bottom edge")
assert(bar.edge:GetBackdrop().edgeFile == "border/FlareUI Thick" and calls.size == 12)
assert(#bar.sides.left == 10 and texts("center") == "|cff1aff1aDeathknell|r|9:41|Mining|Smithing", texts("center"))
assert(texts("right") == "90%|3/16|12g|Goldshire", texts("right"))
-- an icon the Info Bar writes into its text is drawn as the bar's own: in the middle, and round for the bags
do
    local durability, bags = bar.sides.right[1], bar.sides.right[2]
    assert(durability.lead == 136 and bags.lead == "Interface\\Buttons\\Bag" and bags.icon:IsShown())
    assert(bags.unit.round and bags.icon:GetHeight() == 16 and not durability.unit.round and durability.icon:GetHeight() == 14)
    assert(select(5, bags.icon:GetPoint()) == 0 and durability.unit.crop == 0.14 and bags.unit.crop == nil)
    local mining = bar.sides.center[3]
    assert(not mining.icon:IsShown() and mining.track:IsShown() and mining.skill == 0.5, "professions: the name and the skill line only")
    local icon, rest = D.SplitLead("60 fps")
    assert(icon == nil and rest == "60 fps" and D.SplitLead(nil) == nil)
end
-- the clock at the exact middle, in its own font
local clock = bar.sides.center[2]
assert(bar.sides.center[1]:GetLeft() < clock:GetLeft(), "the zone left of the clock")
assert(math.abs(clock:GetLeft() + clock:GetWidth() / 2 - 960) < 0.01 and select(2, clock.text:GetFont()) == 16)
-- Centre the Clock off: the whole section in the middle, by its length
do
    local list = bar.sides.center
    db.centerClock = false
    D.Place()
    local last = list[1]
    for _, cell in ipairs(list) do if cell:IsShown() then last = cell end end
    assert(math.abs((list[1]:GetLeft() + last:GetLeft() + last:GetWidth()) / 2 - 960) < 0.01, "the section centred")
    assert(math.abs(clock:GetLeft() + clock:GetWidth() / 2 - 960) > 1, "so the clock is not")
    db.centerClock = nil
    D.Place()
    assert(math.abs(clock:GetLeft() + clock:GetWidth() / 2 - 960) < 0.01, "on by default")
end
-- a disabled Blizzard button shows its disabled art
assert(bar.sides.left[4].icon:GetAtlas() == "UI-HUD-MicroMenu-SpecTalents-Disabled")

-- click areas: Blizzard's own buttons, on a holder that isn't the bar's
local function click(name, value)
    for _, b in ipairs(D.clicks.buttons) do if b:IsShown() and b:GetAttribute(name) == value then return b end end
end
assert(D.clicks.holder:GetParent() == env.UIParent and D.clicks.holder.rule == "[combat] show; show")
assert(click("clickbutton1", env.CharacterMicroButton) and click("item1", "item:6948") and click("clickbutton1", env.MainMenuBarBackpackButton))
local clockClick = assert(click("clickbutton1", env.GameTimeFrame))
assert(clockClick:GetAttribute("clickbutton2") == env.TimeManagerClockButton and clockClick.motionOn == false)
assert(select(2, clockClick:GetPoint()) == env.UIParent, "never anchored to the bar")
assert(click("spell1", 2100), "a crafting profession opens its window")
assert(click("clickbutton2", env.ProfessionMicroButton).attributes.type1 ~= nil)

-- a change in a fight: the text at once, the protected parts after it
ui.combat = true
hearth, money = nil, "9999999g"
ui:emit("BAG_UPDATE_DELAYED")
ui:emit("PLAYER_MONEY")
assert(texts("right"):find("9999999g", 1, true))
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
hearth = 6948
-- the cooldown: whole minutes, never a global cooldown, never a secret
ui.time = 1000
cooldown = { 900, 3600 }
ui:emit("BAG_UPDATE_COOLDOWN")
assert(texts("right"):find("Goldshire |cff99999959 m", 1, true), texts("right"))
cooldown = { 999, 1.5 }
assert(D.HearthLeft() == 0)
cooldown = { "SECRET", "SECRET" }
assert(D.HearthLeft() == 0)
cooldown = { 0, 0 }
-- the clock follows the minute, and Blizzard's own clock settings only
minute = "9:42"
ui:flushTimers()
assert(texts("center"):find("9:42", 1, true))
minute = "21:42"
ui:emit("CVAR_UPDATE", "somethingElse")
assert(texts("center"):find("|9:42", 1, true))
ui:emit("CVAR_UPDATE", "timeMgrUseMilitaryTime")
assert(texts("center"):find("|21:42", 1, true))

-- a button the game won't let us press gets no click area
env.GameTimeFrame.locked, env.TimeManagerClockButton.locked = true, true
D.PlaceClicks()
assert(not click("clickbutton1", env.GameTimeFrame) and not click("clickbutton2", env.TimeManagerClockButton))
env.GameTimeFrame.locked, env.TimeManagerClockButton.locked = nil, nil

-- every micro picture is drawn the same size, and inside the bar
for i = 2, 10 do
    local icon, micro = bar.sides.left[i].icon, bar.sides.left[i].unit.micro
    assert(math.abs(icon:GetHeight() * micro.drawn / 82 - 14) < 0.01 and bar.sides.left[i]:GetWidth() == bar.sides.left[1]:GetWidth())
end
assert(bar.sides.left[1].icon:GetHeight() == 16 and bar.sides.right[4].icon:GetHeight() == 14)
-- the Game Menu: Blizzard's button ignores a click from elsewhere, so the cell opens the menu; not in a fight
local gameMenu = bar.sides.left[10]
assert(not click("clickbutton1", env.MainMenuMicroButton) and gameMenu.clicksOn == true)
ui.combat = true
env.ERR_NOT_IN_COMBAT = "Not in combat"
local toldOff = #ui.errors
gameMenu:RunScript("OnMouseUp", "LeftButton")
assert(not env.GameMenuFrame:IsShown() and #ui.errors == toldOff + 1, "refused, and says so")
ui.combat = false
gameMenu:RunScript("OnMouseUp", "LeftButton")
assert(env.GameMenuFrame:IsShown())
gameMenu:RunScript("OnMouseUp", "LeftButton")
assert(not env.GameMenuFrame:IsShown())
-- the zone: its tooltip, and a click for the map
bar.sides.center[1]:RunScript("OnEnter")
assert(table.concat(env.GameTooltip.lines, ";") == "Tirisfal Glades;Deathknell;Click: World Map")
bar.sides.center[1]:RunScript("OnLeave")
assert(click("clickbutton1", env.MinimapCluster.ZoneTextButton))
-- Biome: no cell where there is none
do
    local was = db.center
    db.center = "biome"
    D:Refresh()
    ui:flushTimers()
    local cell = bar.sides.center[1]
    assert(not (cell and cell.used))
    calls.biome = "Desert"
    db.center = "clock,biome"
    D:Refresh()
    ui:flushTimers()
    assert(bar.sides.center[2].text:GetText() == "Desert")
    db.center = was
    D:Refresh()
    ui:flushTimers()
end
-- Hide Minimap Top Bar: only with FlareUI's square minimap, the zone and the clock on the bar
assert(not D.CanHideMinimapBar())
ns.db.profile.minimap = { enabled = true, style = "square" }
assert(D.CanHideMinimapBar() and not D.HidesMinimapBar())
db.hideMinimapBar = true
assert(D.HidesMinimapBar())
db.center = "clock"
assert(not D.HidesMinimapBar(), "no zone on the bar: the minimap keeps its own")
db.center, ns.db.profile.minimap.style = "zone,clock", "round"
assert(not D.HidesMinimapBar())

-- tooltips: the profession list, a micro button's name and key
local smith = bar.sides.center[4]
smith:RunScript("OnEnter")
assert(table.concat(env.GameTooltip.lines, ";") == "Professions;Mining=75 / 150;Smithing=150 / 150;Cooking=30 / 75")
smith:RunScript("OnLeave")
assert(not env.GameTooltip:IsShown())
bar.sides.left[2]:RunScript("OnEnter")
assert(env.GameTooltip:GetText() == "ProfessionMicroButton (K)" and bar.sides.left[2].icon:GetAtlas():find("Mouseover"))
bar.sides.left[2]:RunScript("OnLeave")
clock:RunScript("OnEnter")
assert(env.GameTooltip.lines[#env.GameTooltip.lines] == "Right-click: Clock Settings")
clock:RunScript("OnLeave")
bar.sides.right[4]:RunScript("OnEnter")
assert(env.GameTooltip.item == 6948)
bar.sides.right[4]:RunScript("OnLeave")
-- no professions: no cells and no click area for them
local kept = prof
prof = { [5] = kept[5] }
ui:emit("SKILL_LINES_CHANGED")
assert(not texts("center"):find("Mining", 1, true) and not click("spell1", 2100))
prof = { { "Mining", 11, 299, 300, 1, 10, 186 }, { "Smithing", 12, 300, 300, 1, 20, 164 } }
ui:emit("SKILL_LINES_CHANGED")
assert(bar.sides.center[3].track:IsShown() and not smith.track:IsShown() and not smith.fill:IsShown(), "mastered: no line")
prof = kept
ui:emit("SKILL_LINES_CHANGED")
assert(smith.track:IsShown(), "150 of 150: a trainer can take it further")
assert(texts("center"):find("Mining|Smithing", 1, true))

-- the hearthstone's right-click: the teleports you know, made of secure buttons
do
    local known, cell = {}, bar.sides.right[4]
    ns.IsPlayerSpell = function(id) return known[id] == true end
    env.C_Spell = { GetSpellName = function(id) return "Spell " .. id end, GetSpellTexture = function(id) return id end }
    W.SetSpellByID = function(self, id) self.spell = id end
    assert(click("item1", "item:6948").passes == "RightButton" and cell.clicksOn, "the right button is the cell's")
    local function open() cell:RunScript("OnMouseUp", "RightButton") end
    open()
    assert(not D.travel.main, "nothing learned: no menu")
    cell:RunScript("OnEnter")
    assert(#(env.GameTooltip.lines or {}) == 0)
    known[556] = true
    cell:RunScript("OnEnter")
    assert(env.GameTooltip.lines[1] == "Right-click: Teleports")
    open()
    local main, sub = D.travel.main, D.travel.sub
    assert(main:IsShown() and #main.rows == 1 and main.rows[1]:GetAttribute("type") == "spell" and main.rows[1]:GetAttribute("spell") == 556)
    assert(select(2, main:GetPoint()) == env.UIParent, "never anchored to the bar")
    main.rows[1]:RunScript("OnEnter")
    assert(env.GameTooltip.spell == 556)
    main.rows[1]:RunScript("PostClick")
    assert(not main:IsShown(), "cast: closed")
    -- a mage: two sub-menus, only with what is learned
    known = { [3561] = true, [1297659] = true, [10059] = true }
    open()
    assert(#D.TravelList() == 2 and main.rows[1].text:GetText() == "Teleports" and main.rows[2].text:GetText() == "Portals")
    assert(main.rows[1]:GetAttribute("type") == nil and main.rows[1]:GetAttribute("spell") == nil and main.rows[1].arrow:IsShown())
    main.rows[1]:RunScript("OnEnter")
    assert(sub:IsShown() and sub.rows[1]:GetAttribute("spell") == 3561 and sub.rows[2]:GetAttribute("spell") == 1297659)
    main.rows[1]:RunScript("PostClick")
    assert(main:IsShown(), "a sub-menu's row casts nothing")
    main.rows[2]:RunScript("OnEnter")
    assert(sub.rows[1]:GetAttribute("spell") == 10059 and not sub.rows[2]:IsShown())
    -- a press on it keeps it, one elsewhere closes it, one on the hearthstone doesn't open it again
    main.mouseOver = true
    D.travel.watch:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(main:IsShown())
    main.mouseOver, cell.mouseOver = false, true
    D.travel.watch:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "RightButton")
    assert(not main:IsShown() and not sub:IsShown())
    open()
    assert(not main:IsShown())
    cell.mouseOver = false
    open()
    assert(main:IsShown())
    -- a fight closes it, and it stays closed in one
    D.travel.watch:RunScript("OnEvent", "PLAYER_REGEN_DISABLED")
    assert(not main:IsShown())
    ui.combat = true
    toldOff = #ui.errors
    open()
    assert(not main:IsShown() and #ui.errors == toldOff + 1, "refused, and says so")
    ui.combat = false
    known = {}
end

-- Secondary Professions and Weapon Skills: their own items
do
    local was = { db.left, db.center, db.right }
    prof[3], prof[4] = nil, { "Fishing", 14, 300, 300, 1, 40, 356 }
    env.GetProfessions = function() return prof[1] and 1, prof[2] and 2, nil, 4, 5 end
    db.left, db.center, db.right = "weapons", "zone,clock,professions,secondary", "none"
    held = { [16] = 7, [17] = 7, [18] = 2 }
    skills = { [43] = { name = "Swords", rank = 60, maxRank = 120 }, [45] = { name = "Bows", rank = 300, maxRank = 300 },
        [162] = { name = "Unarmed", rank = 5, maxRank = 120 } }
    D:Refresh()
    assert(texts("center"):find("Mining|Smithing|Cooking|Fishing", 1, true), "right of the main ones, only the learned: " .. texts("center"))
    local cooking = bar.sides.center[5]
    assert(cooking.item == "secondary" and cooking.skill == 0.4 and cooking.track:IsShown() and not bar.sides.center[6].track:IsShown())
    assert(texts("left") == "Swords 60|Bows 300", "two swords are one skill: " .. texts("left"))
    local main, ranged = bar.sides.left[1], bar.sides.left[3]
    assert(main.skill == 0.5 and main.track:IsShown() and not ranged.track:IsShown())
    main:RunScript("OnEnter")
    assert(table.concat(env.GameTooltip.lines, ";") == "Weapon Skills;Swords=60 / 120;Unarmed=5 / 120;Bows=300 / 300")
    main:RunScript("OnLeave")
    skills[43].rank = 61
    ui:emit("SKILL_LINES_CHANGED")
    assert(texts("left") == "Swords 61|Bows 300")
    -- Cat and bear forms: Feral Combat in place of the weapons; other forms keep them
    skills[3014] = { name = "Feral Combat", rank = 260, maxRank = 265 }
    local form = 1
    env.GetShapeshiftFormID = function() return form end
    ui:emit("UPDATE_SHAPESHIFT_FORM")
    assert(texts("left") == "Feral Combat 260", "cat form: " .. texts("left"))
    form = 3
    ui:emit("UPDATE_SHAPESHIFT_FORM")
    assert(texts("left") == "Swords 61|Bows 300", "travel form: " .. texts("left"))
    form = 8
    skills[3014] = nil
    ui:emit("UPDATE_SHAPESHIFT_FORM")
    assert(texts("left") == "Swords 61|Bows 300", "no such skill: the weapons")
    env.GetShapeshiftFormID = nil
    held = { [17] = 106 }   -- a shield is no weapon, an empty main hand is
    ui:emit("PLAYER_EQUIPMENT_CHANGED")
    assert(texts("left") == "Unarmed 5")
    skills[162].rank = "SECRET"
    ui:emit("SKILL_LINES_CHANGED")
    assert(texts("left") == "", "can't be read: left out")
    -- the centre gives way where it would run into the right side
    db.right, db.fullWidth, db.width = "durability,bags,gold,hearthstone", false, 1000
    D:Refresh()
    local width, last, first = bar:GetWidth(), bar.sides.center[6], bar.sides.right[1]
    assert(last:GetLeft() + last.width <= first:GetLeft() + 0.01, "no overlap")
    db.width = 420
    D:Refresh()
    last, first = bar.sides.center[6], bar.sides.right[1]
    assert(bar:GetWidth() < width and last:GetLeft() + last.width <= first:GetLeft() + 0.01 or bar.sides.center[1]:GetLeft() >= 10)
    db.fullWidth, db.width = true, 1000
    -- a rogue's Lockpicking: after the secondary professions, with its line, and in the list
    assert(not texts("center"):find("Lockpicking"), "not a rogue: nothing")
    skills[633] = { name = "Lockpicking", rank = 75, maxRank = 150 }
    ui:emit("SKILL_LINES_CHANGED")
    assert(texts("center"):find("Cooking|Fishing|Lockpicking", 1, true), texts("center"))
    local lock
    for _, cell in ipairs(bar.sides.center) do if cell.item == "secondary" and cell.skill == 0.5 then lock = cell end end
    assert(lock and lock.track:IsShown())
    lock:RunScript("OnEnter")
    assert(table.concat(env.GameTooltip.lines, ";"):find("Lockpicking=75 / 150", 1, true))
    lock:RunScript("OnLeave")
    skills[633] = nil
    -- a mage's Comprehension, the same way
    skills[3012] = { name = "Comprehension", rank = 30, maxRank = 75 }
    ui:emit("SKILL_LINES_CHANGED")
    assert(texts("center"):find("Cooking|Fishing|Comprehension", 1, true), texts("center"))
    skills[3012] = nil
    prof[4] = nil
    env.GetProfessions = function() return prof[1] and 1, prof[2] and 2, nil, nil, 5 end
    db.left, db.center, db.right = was[1], was[2], was[3]
    D:Refresh()
end

-- the settings: ticking keeps the order, an item sits in one section only
D.SetItems("center", "clock,fps,gold")
assert(db.center == "clock,fps,gold" and db.right == "durability,bags,hearthstone")
D.SetItems("center", "clock,gold")
D.SetItems("center", "clock,friends,gold")
assert(db.center == "clock,gold,friends", "the new one goes last: " .. db.center)
D.SetItems("right", "none")
assert(db.right == "none" and #D.Items("right") == 0)
D.SetItems("right", "durability,bags,gold,hearthstone", true)
assert(db.right == "durability,bags,gold,hearthstone" and db.center == "clock,friends", "Reset gives the default order")
D.SetItems("center", "friends")
D.SetItems("center", "clock,friends")
assert(db.center == "friends,clock")
D.SetItems("left", "fps")
D:Refresh()
clock = bar.sides.center[2]
assert(math.abs(clock:GetLeft() + clock:GetWidth() / 2 - 960) < 0.01, "still the exact middle with an item before it")
assert(bar.sides.center[1]:GetLeft() < clock:GetLeft())
local friends = bar.sides.center[1]
assert(friends.clicksOn == true and clock.clicksOn == false)
assert(click("clickbutton1", env.QuickJoinToastButton).passes == "RightButton" and click("clickbutton1", env.GameTimeFrame).passes == nil)
assert(D.OPENS.coords == "QuestLogMicroButton" and D.OPENS.guild == "GuildMicroButton")
friends:RunScript("OnEnter")
friends:RunScript("OnMouseUp", "LeftButton")
assert(calls.tip and not calls.menu)
friends:RunScript("OnMouseUp", "RightButton")
assert(calls.menu)

-- the timer runs for FPS, and stops while the bar is faded out: no reads, no clicks, no tooltips
assert(D.ticker and D.ticking == 1)
local before = reads
ui.time = 1010
D.ticker.callback()
assert(reads == before + 1)
show = "nocombat"
bar:SetAlpha(0)
assert(not D.ticker and friends:IsMouseEnabled() == false and D.clicks.holder.rule == "[combat] hide; hide")
before = reads
ui:emit("FRIENDLIST_UPDATE")
D.Update()
assert(reads == before)
bar:SetAlpha(1)
assert(D.ticker and reads == before + 1 and friends:IsMouseEnabled() and D.clicks.holder.rule == "[combat] hide; show")
show = "mouseover"
ns.Visibility.Refresh()
assert(D.clicks.holder.rule == "[combat] show; show")

-- Edit Mode: no click areas, places per layout, Full Width keeps it in the middle, Width hidden with it
edit.editing = true
callbacks.enter()
assert(D.clicks.holder.rule == "[combat] hide; hide")
assert(edit.rows[2].hidden() and edit.rows[4].get() == true)
assert(select(1, edit.snap(bar)) == 960)
edit.move(bar, "Modern", "TOP", 40.4, -3.6)
assert(bar:GetPoint() == "TOP" and select(4, bar:GetPoint()) == 0 and select(5, bar:GetPoint()) == -4)
edit.rows[4].set(nil, false)
assert(bar:GetWidth() == 1000 and select(4, bar:GetPoint()) == 40 and not edit.rows[2].hidden() and edit.refreshed)
assert(edit.rows[2].name == "Width" and edit.rows[2].valueStep == 1, "Width moves by 1, as on every frame")
assert(select(1, edit.snap(bar)) == 700)
edit.rows[2].set(nil, 640)
edit.rows[3].set(nil, 36)
assert(bar:GetWidth() == 640 and bar:GetHeight() == 36 and edit.rows[2].get() == 640 and edit.rows[3].get() == 36)
edit.editing = false
callbacks.exit()
assert(D.clicks.holder.rule == "[combat] show; show")
edit.layout = "Other"
callbacks.layout("Other")
assert(bar:GetPoint() == "BOTTOM")

-- Drag to reorder, from the settings: the window goes, a Done button brings it back; a handle per item where a section has two or more; the drop follows the pointer
do
    db.left, db.center, db.right = "micro", "zone,clock,professions", "bags,durability,fps"
    D:Refresh()
    assert(not D.handles.holder and not D:IsSettingsPreview(), "none until asked for")
    local window = {}
    ns.SettingsPanel = { Hide = function() window.hidden = true end, Open = function(_, key) window.opened = key end }
    bar:SetAlpha(0)
    D.StartReorder()
    local H = D.handles
    assert(window.hidden and D.done:IsShown() and D:IsSettingsPreview() and bar:GetAlpha() == 1)
    assert(H.holder:IsShown() and not (H.micro and H.micro:IsShown()) and H.professions:IsShown() and H.bags:IsShown())
    local pair = D.Blocks("center")
    assert(#pair == 3 and pair[3].item == "professions" and pair[3].right - pair[3].left == bar.sides.center[3].width + bar.sides.center[4].width)
    local function drop(item, x)
        local scale = bar:GetEffectiveScale()
        H[item]:RunScript("OnDragStart")
        ui.cursorX = (x + bar:GetLeft()) * scale
        H[item]:RunScript("OnUpdate", 0.1)
        local line = H.line:IsShown()
        H[item]:RunScript("OnDragStop")
        return line
    end
    local blocks = D.Blocks("right")
    assert(drop("fps", blocks[1].left + 1) and db.right == "fps,bags,durability", db.right)
    assert(bar.sides.right[1].item == "fps" and not H.line:IsShown() and bar.sides.right[1]:GetAlpha() == 1)
    drop("fps", 99999)
    assert(db.right == "bags,durability,fps")
    blocks = D.Blocks("right")
    drop("bags", blocks[1].left)
    assert(db.right == "bags,durability,fps", "dropped where it was")
    drop("professions", 0)
    assert(db.center == "professions,zone,clock")
    -- closed in the middle of a drag: nothing moves
    H.fps:RunScript("OnDragStart")
    H.fps:RunScript("OnHide")
    assert(db.right == "bags,durability,fps" and bar.sides.right[3]:GetAlpha() == 1)
    D.MoveItem("right", "gold", "bags")
    assert(db.right == "bags,durability,fps", "an item of another section stays there")
    D.done:RunScript("OnClick")
    assert(not H.holder:IsShown() and not D.done:IsShown() and window.opened == "db" and not D:IsSettingsPreview())
    window.opened = nil
    D.StartReorder()
    callbacks.enter()
    assert(not D.reordering and window.opened == nil, "Edit Mode ends it, without the window")
    ns.SettingsPanel = nil
end

-- Content: a submenu per section; ticks in the order made, an item in one section, None and Reset
do
    local content = edit.rows[1]
    local subs, buttons = {}, {}
    local function menu()
        for i = #subs, 1, -1 do subs[i] = nil end
        content.generator({ OverrideText = function(_, text) buttons.box = text end }, { CreateButton = function(_, name)
            local sub = { name = name }
            subs[#subs + 1] = sub
            function sub:CreateCheckbox(label, ticked, tick)
                local box = { ticked = ticked, tick = tick, label = function() return label end }
                function box:AddInitializer(init)
                    self.label = function()
                        local shown
                        init({ fontString = { SetText = function(_, text) shown = text end } })
                        return shown
                    end
                end
                sub[#sub + 1], sub[label] = box, box
                return box
            end
            return sub
        end })
    end
    ns.Copy = { rows = { ["db.left"] = { choices = { "None", unpack(D.ITEMS) } } } }
    db.left, db.center, db.right = "none", "clock", "none"
    menu()
    assert(content.name == "Content" and #subs == 3 and subs[1].name == "Left" and #subs[1] == #D.ITEMS + 1)
    assert(subs[1].None.ticked() and not subs[1].bags.ticked() and buttons.box == "Left 0  \194\183  Centre 1  \194\183  Right 0")
    subs[1].bags.tick()
    subs[1].clock.tick()
    subs[1].gold.tick()
    assert(db.left == "bags,clock,gold" and db.center == "none" and not subs[2].clock.ticked())
    assert(subs[1].gold.label() == "gold  |cffffd1003|r" and subs[1].fps.label() == "fps")
    subs[1].bags.tick()
    subs[1].bags.tick()
    assert(db.left == "clock,gold,bags" and content.get():find("Left 3", 1, true), "ticked again: last")
    subs[1].None.tick()
    assert(db.left == "none" and D.PlaceOf("left", "bags") == nil)
    ns.defaults = { profile = { databar = { left = "micro", center = "clock", right = "bags" } } }
    content.set()
    assert(db.left == "none")
    content.set(nil, nil, true)
    assert(db.left == "micro" and db.center == "clock" and db.right == "bags")
end

-- borders: another addon's has no gold line, None no border at all, a lost one falls back to the default
db.borderTexture = "Custom"
D:Refresh()
assert(bar.edge:GetBackdrop().edgeFile == "border/Custom")
db.borderTexture = "None"
D:Refresh()
assert(bar.edge:GetBackdrop() == nil)
db.borderTexture = "Gone"
D:Refresh()
assert(bar.edge:GetBackdrop().edgeFile == "border/FlareUI Thick")

-- Experience: the same line, none at the level cap; Show Progress Bars takes them all off
do
    local xp, capped = 250, false
    env.UnitXP, env.UnitXPMax = function() return xp end, function() return 1000 end
    env.IsPlayerAtEffectiveMaxLevel = function() return capped end
    db.left, db.center = "xp", "clock,professions"
    D:Refresh()
    local cell, mining = bar.sides.left[1], bar.sides.center[2]
    assert(cell.used and cell.skill == 0.25 and cell.track:IsShown() and cell.fill:IsShown() and mining.track:IsShown())
    xp = 500
    ui:emit("PLAYER_XP_UPDATE")
    assert(cell.skill == 0.5)
    db.progress = false
    D:Refresh()
    assert(not cell.track:IsShown() and not cell.fill:IsShown() and not mining.track:IsShown())
    db.progress = true
    D:Refresh()
    assert(cell.track:IsShown() and mining.track:IsShown())
    capped = true
    ui:emit("PLAYER_XP_UPDATE")
    assert(cell.used and not cell.track:IsShown(), "the level cap: no line")
end

-- Reputation: the tracked faction and its line, no line at the top standing, a hint with none tracked
do
    db.left, db.center = "reputation", "clock"
    D:Refresh()
    local cell = bar.sides.left[1]
    assert(cell.text:GetText() == "Reputation -" and not cell.track:IsShown())
    cell:RunScript("OnEnter")
    assert(env.GameTooltip.lines[2]:find("No faction tracked", 1, true))
    cell:RunScript("OnLeave")
    calls.rep = { name = "Argent Dawn", value = 450, max = 1000 }
    ui:emit("UPDATE_FACTION")
    assert(cell.text:GetText() == "Argent Dawn 45%" and cell.skill == 0.45 and cell.track:IsShown())
    cell:RunScript("OnEnter")
    assert(env.GameTooltip.lines[1] == "Argent Dawn")
    cell:RunScript("OnLeave")
    assert(click("clickbutton1", env.CharacterMicroButton))
    calls.rep.capped = true
    ui:emit("UPDATE_FACTION")
    assert(cell.text:GetText() == "Argent Dawn" and not cell.track:IsShown())
    -- right-click: your factions by group; a closed group is read and closed again, inactive ones left out
    local open, watched, menu = false, 72, {}
    local function list()
        local rows = { { name = "Alliance", isHeader = true, factionID = 469 }, { name = "Stormwind", factionID = 72, rep = { standing = "Friendly", value = 4500, max = 6000 } },
            { name = "Other", isHeader = true, isCollapsed = not open, factionID = 0 } }
        if open then
            rows[4] = { name = "Argent Dawn", factionID = 529, rep = { standing = "Exalted", value = 1, max = 1, capped = true } }
            rows[5] = { name = "Old Friends", factionID = 9, inactive = true }
        end
        return rows
    end
    env.C_Reputation = {
        GetNumFactions = function() return #list() end,
        GetFactionDataByIndex = function(i) return list()[i] end,
        IsFactionActive = function(i) return not list()[i].inactive end,
        ExpandFactionHeader = function(i) assert(i == 3) open = true end,
        CollapseFactionHeader = function(i) assert(i == 3) open = false end,
        GetWatchedFactionData = function() return watched ~= 0 and { factionID = watched } or nil end,
        SetWatchedFactionByID = function(id) watched = id end,
    }
    local util, numbers = env.MenuUtil, env.BreakUpLargeNumbers
    env.BreakUpLargeNumbers = tostring
    env.MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, { SetScrollMode = function() end, CreateTitle = function() end,
            CreateRadio = function(_, name, on, pick, id) menu[#menu + 1] = { name = name, on = on, pick = pick, id = id } end })
    end }
    cell:RunScript("OnMouseUp", "RightButton")
    assert(#menu == 3 and not open, "three rows, and the closed group closed again")
    assert(menu[1].id == 0 and menu[2].id == 72 and menu[3].id == 529)
    assert(menu[2].name == "Stormwind |cff999999Friendly 4500 / 6000|r", "each faction shows its numbers")
    assert(menu[3].name == "Argent Dawn |cff999999Exalted|r", "the top standing has none")
    assert(menu[2].on(72) and not menu[1].on(0))
    menu[3].pick(529)
    assert(watched == 529)
    menu[1].pick(0)
    assert(menu[1].on(0), "None tracks nothing")
    env.MenuUtil, env.BreakUpLargeNumbers = util, numbers
end
-- Volume: a click mutes and brings back, the wheel goes 5% at a time and stops at the ends
do
    local volume = "0.5"
    env.C_CVar = { GetCVar = function() return volume end, SetCVar = function(_, v) volume = tostring(v) end }
    db.left = "volume"
    D:Refresh()
    local cell = bar.sides.left[1]
    assert((cell.text:GetText() or "") == "" and cell.icon:IsShown() and cell.clicksOn == true, "the speaker alone")
    cell:RunScript("OnEnter")
    cell:RunScript("OnMouseUp", "LeftButton")
    assert(volume == "0" and #env.GameTooltip.lines == 1 and env.GameTooltip.lines[1] == "0", "the open tooltip follows")
    cell:RunScript("OnMouseUp", "LeftButton")
    assert(volume == "0.5")
    cell:RunScript("OnMouseWheel", 1)
    assert(volume == "0.55" and env.GameTooltip.lines[1] == "0.55")
    volume = "0.98"
    cell:RunScript("OnMouseWheel", 1)
    assert(volume == "1")
    cell:RunScript("OnMouseUp", "RightButton")
    assert(calls.volume == cell and volume == "1", "right-click: the volume panel, no mute")
    cell:RunScript("OnLeave")
end

-- Durability's tooltip: the worst first, low ones in red, and the repair cost of what is damaged
do
    local worn = { [1] = { 50, 100 }, [5] = { 10, 100 }, [16] = { 100, 100 } }
    env.GetInventoryItemDurability = function(slot) return unpack(worn[slot] or {}) end
    env.GetInventoryItemLink = function(_, slot) return "item" .. slot end
    env.C_TooltipInfo = { GetInventoryItem = function(_, slot) return { repairCost = slot == 5 and "SECRET" or 30 } end }
    db.left, db.center, db.right = "durability", "clock", "gold,xp"
    D:Refresh()
    local cell = bar.sides.left[1]
    cell:RunScript("OnEnter")
    local lines = env.GameTooltip.lines
    assert(lines[2] == "item5=10%" and lines[3] == "item1=50%" and lines[4] == "item16=100%", table.concat(lines, ";"))
    assert(lines[#lines] == "Repair Cost=30c", "whole or unreadable items cost nothing")
    -- repaired while pointing at it: the tooltip follows
    worn = {}
    ui:emit("UPDATE_INVENTORY_DURABILITY")
    assert(#env.GameTooltip.lines == 2 and env.GameTooltip.lines[2]:find("Nothing you wear", 1, true))
    cell:RunScript("OnLeave")
end
-- Experience's: the XP bar's own; at the cap, the level
do
    local cell = bar.sides.right[2]
    assert((calls.noted or 0) > 0)
    env.IsPlayerAtEffectiveMaxLevel = function() return false end
    env.UnitXP, env.UnitXPMax = function() return 25 end, function() return 100 end
    cell:RunScript("OnEnter")
    assert(env.GameTooltip.lines[1] == "xp tip")
    env.UnitXPMax = function() return 0 end
    cell:RunScript("OnEnter")
    assert(env.GameTooltip.lines[1]:find("60", 1, true))
    cell:RunScript("OnLeave")
end
-- Gold's: the session, today, and the characters of this realm
do
    char.gold, D.goldRead = nil, nil
    D.NoteGold("PLAYER_ENTERING_WORLD", true)
    purse = 1500
    ui:emit("PLAYER_MONEY")
    assert(char.gold.session == 1000 and char.gold.dayStart == 1000 and char.gold.now == 1500 and char.gold.name == "Me")
    -- past midnight the day starts over, the session goes on
    day, purse = "20261223", 1400
    ui:emit("PLAYER_MONEY")
    assert(char.gold.session == 1000 and char.gold.dayStart == 1500)
    -- a /reload keeps the session, a new login or a long gap starts one
    D.NoteGold("PLAYER_LOGOUT")
    D.goldRead = nil
    D.NoteGold("PLAYER_ENTERING_WORLD", false)
    assert(char.gold.session == 1000)
    char.gold.left, D.goldRead = -1000, nil
    D.NoteGold("PLAYER_ENTERING_WORLD", false)
    assert(char.gold.session == 1400 and char.gold.dayStart == 1500)
    local alt, far = { gold = { now = 9000, name = "Alt", class = "MAGE", realm = "Realm" } }, { gold = { now = 5, name = "Far", realm = "Else" } }
    ns.db.global.characters.alt, ns.db.global.characters.far = alt, far
    local cell = bar.sides.right[1]
    cell:RunScript("OnEnter")
    local all = table.concat(env.GameTooltip.lines, ";")
    assert(all:find("This Session=0c;Today=-100c", 1, true) and all:find("Alt=9000c;Me=1400c", 1, true), all)
    assert(all:find("Gold on This Realm=10400c", 1, true) and not all:find("Far", 1, true), all)
    -- right-click removes another character, never this one
    local buttons = {}
    env.GameTooltip_Hide = noop
    ns.MenuTitle = noop
    env.MenuUtil = { CreateContextMenu = function(_, build)
        build(nil, { CreateButton = function(_, name, fn) buttons[#buttons + 1] = { name, fn } end })
    end }
    cell:RunScript("OnMouseUp", "RightButton")
    assert(#buttons == 1 and buttons[1][1] == "Alt")
    buttons[1][2]()
    assert(not alt.gold and #D.GoldList() == 1)
    D.GoldMenu(cell)
    assert(#buttons == 1, "no menu with nobody else")
    cell:RunScript("OnLeave")
end
-- the clock's: saved raids, world bosses, dungeons, drawn again when the server answers, asked for once
do
    local saved = {}
    env.GetNumSavedInstances = function() return #saved end
    env.GetSavedInstanceInfo = function(i) return unpack(saved[i], 1, 12) end
    env.GetNumSavedWorldBosses, env.GetSavedWorldBossInfo = function() return 1 end, function() return "Azuregos", 1, 70 end
    D.lockoutsAt, calls.asked = nil, 0
    env.RequestRaidInfo = function() calls.asked = calls.asked + 1 end
    local cell = bar.sides.center[1]
    cell:RunScript("OnEnter")
    saved = { { "Scholomance", 1, 50, 1, true, false, 0, false, 5, "Normal", 0, 0 },
        { "Molten Core", 2, 90, 1, true, false, 0, true, 40, "", 10, 3 }, { "Old", 3, 0, 1, false, false, 0, true, 40, "", 0, 0 } }
    ui:emit("UPDATE_INSTANCE_INFO")
    local all = table.concat(env.GameTooltip.lines, ";")
    assert(calls.asked == 1 and all:find("Molten Core |cff9999993/10|r=90s;Azuregos=70s;Scholomance |cff999999Normal|r=50s", 1, true), all)
    assert(not all:find("Old", 1, true), "an expired one is left out")
    cell:RunScript("OnLeave")
end

-- latency: which is home and which is world
env.GetNetStats = function() return 0, 0, 32, 40 end
db.left = "latency"
D:Refresh()
assert(texts("left") == "H 32 / W 40", texts("left"))
bar.sides.left[1]:RunScript("OnEnter")
assert(table.concat(env.GameTooltip.lines, ";") == "Latency (Home)=32 ms;Latency (World)=40 ms")
bar.sides.left[1]:RunScript("OnLeave")

-- a font file that comes in after the bar was laid out: its text is another width, so everything is placed again
do
    ns.FontRedraw = { AFTER_LOAD = { 2, 10 } }
    db.left, db.center = "fps,latency", "zone,clock"
    D:Refresh()
    ui:flushTimers()
    local build, builds = D.Build, 0
    D.Build = function() builds = builds + 1 return build() end
    ui:emit("PLAYER_ENTERING_WORLD")
    ui:flushTimers()
    assert(builds == 0, "same widths: nothing to do")
    local width, zone = W.GetUnboundedStringWidth, bar.sides.center[1]
    local fps, was = bar.sides.left[1], zone:GetWidth()
    local function wide(self) return width(self) * 2 end
    ui:emit("PLAYER_ENTERING_WORLD")
    W.GetUnboundedStringWidth = wide
    ui:flushTimers()
    assert(zone:GetWidth() > was and fps:GetWidth() >= 2 * 6 * #"888 fps" and fps.text:GetText() == "60 fps", "measured again")
    assert(builds == 1, "once, not at both looks: " .. builds)
    -- read again before the look: the text is right by then, its sample is not
    W.GetUnboundedStringWidth, builds, db.center = width, 0, "none"
    D:Refresh()
    ui:flushTimers()
    builds, W.GetUnboundedStringWidth = 0, wide
    ui:emit("PLAYER_ENTERING_WORLD")
    ui:flushTimers()
    assert(builds == 1 and fps:GetWidth() >= 2 * 6 * #"888 fps", "the sample is measured again")
    W.GetUnboundedStringWidth, D.Build, ns.FontRedraw = width, build, nil
    db.left, db.center = "latency", "clock"
    D:Refresh()
end

-- the Gamepad UI: values only, no click areas
ui.gamepad = true
local rule = D.clicks.holder.rule
bar:SetAlpha(0)
assert(D.clicks.holder.rule == rule)

-- the settings page saves through the module
do
    local rows, saved = {}, { ["databar.left"] = "fps", ["databar.right"] = "bags" }
    ns.Settings = {
        Module = function(_, def) rows.module = def end, Row = function(_, def) rows[def.key] = def end,
        FontRows = function(_, def) rows.fonts = def end, OpacityChoices = function() return {} end,
        GetPath = function(_, path) return saved[path] end, DefaultPath = function() return "clock" end,
    }
    ui:load("Settings/Pages/DataBar.lua", ns)
    assert(rows.module.enabled == "databar.enabled" and rows.module.editMode() == bar and #rows.fonts.fonts == 2)
    assert(rows["db.left"].get() == "fps" and rows["db.center"].get() == "none" and rows["db.left"].choices[1] == "none")
    assert(rows["db.right"].resetValue() == "clock")
    rows["db.reorder"].apply()
    assert(D.reordering)
    D.StopReorder()
    db.right = "gold,bags"
    assert(rows["db.right"].place("bags") == 2 and rows["db.right"].place("xp") == nil and rows["db.right"].boxText() == "gold, bags")
    db.right = "none"
    assert(rows["db.right"].boxText() == "None")
    rows["db.right"].set("bags,xp")
    assert(db.right == "bags,xp")
    rows["db.border"].apply()
end
-- the equipment set: its texts and menus come from EquipmentSets.lua
do
    local asked = {}
    ns.EquipmentSets = { BarText = function() return "Tank 15/16" end, BarIcon = function(icon) icon:SetTexture(7) return true end,
        BarTip = function() asked.tip = true end, WearMenu = function(c) asked.wear = c end, SaveMenu = function(c) asked.save = c end }
    local unit, cell = ns.DataBar.UNITS.equipment[1], { icon = env.UIParent:CreateTexture() }
    assert(unit.text() == "Tank 15/16" and unit.icon(cell) == true)
    unit.tip(cell) unit.press(cell) unit.menu(cell)
    assert(asked.tip and asked.wear == cell and asked.save == cell, "click changes the set, right-click saves to one")
end
-- behind the rest of the interface, its click areas with it
assert(bar:GetFrameStrata() == "BACKGROUND" and D.clicks.holder:GetFrameStrata() == "BACKGROUND")
-- the spec: the tree with the most points, both talent groups on the tooltip, a click for the talents
do
    local unit, cell = D.UNITS.spec[1], { icon = env.UIParent:CreateTexture() }
    assert(unit.text() == "Spec" and unit.icon(cell) == false, "no talents to read: the item's own name")
    local active, groups, gamepad = 1, 2, ns.IsGamepadUI
    ns.IsGamepadUI = function() return false end
    local points = { [101] = { 11, 0, 20 }, [102] = { 0, 0, 0 } }
    env.GetNumSpecGroups = function() return groups end
    env.C_SpecializationInfo = { GetActiveSpecGroup = function() return active end,
        GetCombatConfigIDForSpecGroup = function(group) return 100 + group end }
    env.C_Traits = { GetConfigInfo = function() return { treeIDs = { 5 } } end,
        GetGroupDisplayInfoByTreeID = function()
            return { { groupID = 3, orderIndex = 3, displayName = "Frost", icon = 33 }, { groupID = 1, orderIndex = 1, displayName = "Arcane", icon = 11 },
                { groupID = 2, orderIndex = 2, displayName = "Fire", icon = 22 } }
        end,
        GetGroupCurrencyInfo = function(config, ids)
            local list = {}
            for i, id in ipairs(ids) do list[i] = { traitNodeGroupID = id, currencyInfos = { { spent = points[config][id] } } } end
            return list
        end }
    assert(unit.text() == "Frost" and unit.icon(cell) == true and cell.icon:GetTexture() == 33)
    env.GameTooltip:ClearLines()
    unit.tip(cell)
    assert(table.concat(env.GameTooltip.lines, ";") == "Spec;Frost=11 / 0 / 20;None=0 / 0 / 0;Click: Talents;Right-click: Switch Spec", table.concat(env.GameTooltip.lines, ";"))
    -- a right-click switches to the other group: not in a fight, the Gamepad UI, or without dual spec
    local switched = {}
    env.C_SpecializationInfo.SetActiveSpecGroup = function(group) switched[#switched + 1] = group end
    unit.menu(cell)
    active = 2
    unit.menu(cell)
    assert(switched[1] == 2 and switched[2] == 1, "to the other one, and back")
    active = 1
    ui.combat = true
    unit.menu(cell)
    ui.combat = false
    ns.IsGamepadUI = function() return true end
    unit.menu(cell)
    ns.IsGamepadUI = function() return false end
    groups = 1
    unit.menu(cell)
    assert(#switched == 2, "nothing to switch, or not now")
    groups = 1
    env.GameTooltip:ClearLines()
    unit.tip(cell)
    assert(#env.GameTooltip.lines == 3, "no dual spec: one line")
    active = 2
    assert(unit.text() == "Spec" and unit.icon(cell) == false, "no points spent")
    env.TalentMicroButton = env.TalentMicroButton or env.CreateFrame("Button")
    assert(unit.clicks().clickbutton1 == env.TalentMicroButton)
    ns.IsGamepadUI = gamepad
end
print("PASS: data bar items, clock, click areas, fading, Edit Mode, borders and settings")
