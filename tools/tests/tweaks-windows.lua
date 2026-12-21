local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local env = ui.env
local db = ns.db.profile.tweaks
db.enabled, db.moveAnyFrame, db.way, db.zoneLevels = true, true, true, true
db.bagModule, db.bagModuleSeeded, db.bulkBuy, db.merchantKnown = true, true, true, true
local notes, buys = {}, {}
env.print = function(text) notes[#notes + 1] = text end
env.C_AddOns.IsAddOnLoaded = function(name) return name == "Blizzard_WorldMap" end
local onLoaded = {}
env.EventUtil = { ContinueOnAddOnLoaded = function(name, fn) onLoaded[name] = fn end }
env.C_NamePlate = { GetNamePlates = function() return {} end }
env.SlashCmdList = {}
env.StaticPopup_Show = function() end
env.UpdateContainerFrameAnchors = function() end
env.IsMouseButtonDown = function(button) return ui.leftDown and button == "LeftButton" end
env.GetCVar = function() return "0" end
env.GetCVarBool = function() return false end
env.SetCVar = function() end
env.C_CVar = { GetCVarInfo = function() return nil end }
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.GameTooltip.IsOwned = function(self, frame) return self.owner == frame end

local Widget = getmetatable(env.UIParent)
function Widget:GetID() return self.widgetID end
function Widget:StartMoving() self.moving = true end
function Widget:StopMovingOrSizing() self.moving = false end
function Widget:EnableMouseWheel(value) self.wheel = value end
function Widget:IsMouseWheelEnabled() return self.wheel end
function Widget:IsProtected() return self.protected == true end
function Widget:SetMovable(value) self.movable = value end
function Widget:IsMovable() return self.movable == true end
function Widget:SetUserPlaced(value) assert(self.movable, "only a movable frame"); self.userPlaced = value end
function Widget:IsUserPlaced() return self.userPlaced == true end

local book = env.CreateFrame("Frame", "SpellBookFrame", env.UIParent)
book.TitleContainer = env.CreateFrame("Frame", nil, book)
book.protected = true
-- a bag window: Blizzard's button over the title opens the menu of the bag's icon on the press
local bagWindow = env.CreateFrame("Frame", "ContainerFrame1", env.UIParent)
bagWindow.TitleContainer = env.CreateFrame("Frame", nil, bagWindow)
local bagIcon, bagMenus, bagPress = env.CreateFrame("Button", nil, bagWindow), 0, function() end
bagWindow.PortraitButton = bagIcon
bagIcon.OpenMenu = function() bagMenus = bagMenus + 1 end
bagIcon.CloseMenu, bagIcon.IsMenuOpen = bagIcon.OpenMenu, function() return true end
local bagRouter = env.CreateFrame("Button", nil, bagWindow)
bagRouter.routeToSibling = "PortraitButton"
bagRouter:SetScript("OnMouseDown", bagPress)
-- full-screen panels: never movable, a saved spot is forgotten, a broken one is pinned again
local barber = env.CreateFrame("Frame", "BarberShopFrame")
barber:SetPoint("TOPLEFT", env.UIParent, "BOTTOMLEFT", 10, 900)
barber.userPlaced = true
local perks = env.CreateFrame("Frame", "NewFullScreenFrame")
env.UIPanelWindows = { SpellBookFrame = {}, BarberShopFrame = { area = "full" }, NewFullScreenFrame = { area = "full" } }
db.frames = { BarberShopFrame = { point = "TOPLEFT", relativePoint = "BOTTOMLEFT", x = 10, y = 900, scale = 1.3 } }
env.UpdateUIPanelPositions = function()
    book:ClearAllPoints()
    book:SetPoint("CENTER", env.UIParent, "CENTER")
end
local map = env.CreateFrame("Frame", "WorldMapFrame", env.UIParent)
local areaLabel = env.CreateFrame("Frame", nil, map)
areaLabel.Name = areaLabel:CreateFontString()
map.dataProviders = { [{ Label = areaLabel }] = true }
function map:GetMapID() return 1 end
function map:GetNormalizedCursorPosition() return 0.4, 0.5 end
env.Enum.UIMapType = { Zone = 1, Continent = 2, Dungeon = 3, Micro = 4 }
local maps = {
    [1] = { mapID = 1, name = "Continent", mapType = 2 },
    [5] = { mapID = 5, name = "Élwynn Forest", mapType = 3, parentMapID = 1 },
    [1429] = { mapID = 1429, name = "Élwynn Forest", mapType = 1, parentMapID = 1 },
}
local pin, tracked
env.C_Map = {
    GetBestMapForUnit = function() return 1429 end,
    GetFallbackWorldMapID = function() return 5 end,
    GetMapInfo = function(id) return maps[id] end,
    GetMapChildrenInfo = function() return { maps[5], maps[1429] } end,
    CanSetUserWaypointOnMap = function(id) return id == 1429 end,
    SetUserWaypoint = function(point) pin = point end,
    GetMapInfoAtPosition = function() return maps[1429] end,
    GetMapLevels = function() end,
}
env.UiMapPoint = { CreateFromCoordinates = function(...) return { ... } end }
env.C_SuperTrack = { SetSuperTrackedUserWaypoint = function(value) tracked = value end }
env.GetQuestDifficultyColor = function() return { r = 0, g = 1, b = 0 } end
env.RGBTableToColorCode = function(color) assert(color.g == 1); return "|cff00ff00" end
env.FONT_COLOR_CODE_CLOSE = "|r"

local merchant = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
merchant.selectedTab, merchant.page = 1, 1
local slot = env.CreateFrame("Frame", "MerchantItem1", merchant)
local item = env.CreateFrame("Button", "MerchantItem1ItemButton", slot)
item.widgetID = 1
local split = env.CreateFrame("Frame", "StackSplitFrame", merchant)
split:Hide()
split.StackSplitText = split:CreateFontString()
split.LeftButton = env.CreateFrame("Button", nil, split)
split.RightButton = env.CreateFrame("Button", nil, split)
function split:OpenStackSplitFrame(cap, owner, _, _, unit)
    self.maxStack, self.owner, self.minSplit = cap, owner, unit
    self:Show()
end
local itemID = 200
env.GetMerchantItemID = function(index) if index == 1 then return itemID end end
env.GetMerchantItemMaxStack = function() return 5 end
env.MerchantItemButton_OnModifiedClick = function() split:OpenStackSplitFrame(5, item, nil, nil, 1) end
env.IsModifiedClick = function(key) return key == "SPLITSTACK" end
env.MerchantFrame_UpdateMerchantInfo = function() end
env.MerchantFrame_UpdateBuybackInfo = function() end
env.ITEM_SPELL_KNOWN = "Already known"
env.C_TooltipInfo = { GetMerchantItem = function() return { lines = { { leftText = env.ITEM_SPELL_KNOWN } } } end }
env.SetItemButtonDesaturated = function(button, value) button.desaturated = value end
env.SetItemButtonTextureVertexColor = function(button, ...) button.tint = { ... } end
env.SetItemButtonNameFrameVertexColor = function(button, ...) button.nameTint = { ... } end
env.GetMoney = function() return 160 end
env.C_MerchantFrame = { GetItemInfo = function() return { stackCount = 1, price = 10, numAvailable = 12 } end }
env.C_Item = { GetItemFamily = function() return 0 end, GetItemMaxStackSizeByID = function() return 10 end }
env.C_Container = {
    GetContainerNumFreeSlots = function(bag) return 1, bag == 0 and 0 or 1 end,
    GetContainerNumSlots = function() return 1 end,
    GetContainerItemInfo = function(bag) if bag == 0 then return { itemID = 200, stackCount = 8 } end end,
}
env.BACKPACK_CONTAINER, env.NUM_TOTAL_EQUIPPED_BAG_SLOTS = 0, 1
env.BuyMerchantItem = function(index, amount) buys[#buys + 1] = { index, amount } end

ui:load("Modules/TweaksCVars.lua", ns)
ui:load("Modules/Tweaks.lua", ns)
ui.combat = true
ns.Tweaks:Init()
assert(not book.moveName, "A protected window loaded in combat waits for lockdown to end")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(book.moveName == "SpellBookFrame" and book.TitleContainer.moveTarget == book)
assert(not barber.moveName and not perks.moveName and not barber.moveStrip, "Full-screen panels are never set up to move")
assert(db.frames.BarberShopFrame == nil, "A saved barber spot is forgotten")
assert(onLoaded.Blizzard_BarbershopUI)
onLoaded.Blizzard_BarbershopUI()
assert(barber:GetNumPoints() == 2 and not barber:IsUserPlaced() and not barber:IsMovable())
assert(barber:GetPoint(1) == "TOPLEFT" and barber:GetPoint(2) == "BOTTOMRIGHT")
barber:ClearAllPoints()
barber:SetPoint("CENTER")
barber:Hide()
barber:Show()
assert(barber:GetNumPoints() == 2, "Each show pins a broken barber window again")
-- TradeSkillMaster parks Blizzard's window off the screen: that one isn't kept on it
do
    local loaded, Frame = env.C_AddOns.IsAddOnLoaded, getmetatable(env.UIParent)
    local clamp, set = {}, Frame.SetClampedToScreen
    function Frame:SetClampedToScreen(on) clamp[self:GetName() or self] = on end
    env.CreateFrame("Frame", "ProfessionsFrame", env.UIParent)
    env.CreateFrame("Frame", "FriendsFrame", env.UIParent)
    env.CreateFrame("Frame", "MailFrame", env.UIParent)   -- TSM 4.15.12 parks the mail window too
    env.UIPanelWindows.MailFrame = {}
    env.UIPanelWindows.ProfessionsFrame, env.UIPanelWindows.FriendsFrame = {}, {}
    env.C_AddOns.IsAddOnLoaded = function(name) return name == "TradeSkillMaster" or loaded(name) end
    ui:emit("ADDON_LOADED", "Blizzard_Professions")
    ui:flushTimers()
    assert(clamp.ProfessionsFrame == false and clamp.MailFrame == false and clamp.FriendsFrame == true)
    env.C_AddOns.IsAddOnLoaded, Frame.SetClampedToScreen = loaded, set
end
local title = book.TitleContainer
ui.leftDown = true
title:RunScript("OnMouseDown", "LeftButton")
local watcher = assert(ui:find(function(f) return f:IsShown() and f:GetScript("OnUpdate") and f.handle == title end))
watcher:RunScript("OnUpdate")
assert(not book.moving)
ui.cursorX = 1
watcher:RunScript("OnUpdate")
assert(book.moving)
book.left, book.top = 150.4, 340.6
title:RunScript("OnMouseUp", "LeftButton")
assert(not book.moving and db.frames.SpellBookFrame.x == 150 and db.frames.SpellBookFrame.y == 341)
env.UpdateUIPanelPositions()
local p, _, _, x, y = book:GetPoint()
assert(p == "TOPLEFT" and x == 150 and y == 341)
-- (S14) a window already at its saved spot gets no new anchor when the panel hooks run again
do
    local clears, clear = 0, book.ClearAllPoints
    book.ClearAllPoints = function(self) clears = clears + 1; return clear(self) end
    env.UpdateContainerFrameAnchors()
    ui:flushTimers()
    assert(clears == 0, "already in place: left alone")
    book.ClearAllPoints = nil
end
-- (S13) the Gamepad UI suspends Move Any Window: no drag and no Ctrl+wheel either
do
    local pad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    ui:emit("INPUT_DEVICE_INTERFACE_TRANSITION")
    ui.leftDown = true
    book.TitleContainer:RunScript("OnMouseDown", "LeftButton")
    book.TitleContainer:RunScript("OnDragStart", "LeftButton")
    assert(not book.moving, "no drag in the Gamepad UI")
    ui.control = true
    ui:emit("MODIFIER_STATE_CHANGED", "LCTRL")
    assert(not book.wheel, "Ctrl no longer hands the wheel over")
    local scale = book:GetScale()
    book:RunScript("OnMouseWheel", 1)
    assert(book:GetScale() == scale, "no Ctrl+wheel scaling")
    ui.control, ui.leftDown = false, false
    ns.IsGamepadUI = pad
    ui:emit("INPUT_DEVICE_INTERFACE_TRANSITION")
end
ui.control = true
ui:emit("MODIFIER_STATE_CHANGED", "LCTRL")
assert(book.wheel)
book:RunScript("OnMouseWheel", 2)
assert(book:GetScale() == 1.2 and db.frames.SpellBookFrame.scale == 1.2)
title:RunScript("OnMouseUp", "RightButton")
assert(book:GetScale() == 1 and db.frames.SpellBookFrame.scale == nil)
ui.control, ui.shift = false, true
title:RunScript("OnMouseUp", "RightButton")
assert(book:GetPoint() == "CENTER" and db.frames.SpellBookFrame.point == nil)

local way = env.SlashCmdList.FLAREWAY
assert(way and env.SLASH_FLAREWAY1 == "/way")
way("elwynn forest 42.5, 60")
assert(pin[1] == 1429 and pin[2] == 0.425 and pin[3] == 0.6 and tracked)
way("20 30")
assert(pin[2] == 0.2 and pin[3] == 0.3)
-- (KushGene) TomTom's forms: decimal commas, a comma between, a note after the numbers
way("70,0 51,5")
assert(pin[2] == 0.7 and pin[3] == 0.515, "decimal commas")
way("elwynn forest 42,5 60,25 Goldshire Inn")
assert(pin[1] == 1429 and pin[2] == 0.425 and pin[3] == 0.6025, "zone, decimal commas and a note")
way("33.5 44.5 Hogger")
assert(pin[2] == 0.335 and pin[3] == 0.445, "a note after the numbers")
do
    local P = ns.Tweaks.ParseWay
    local z, x, y = P("70,51")
    assert(z == nil and x == 70 and y == 51, "a comma between whole numbers still splits them")
    z, x, y = P("70.5,51.2")
    assert(x == 70.5 and y == 51.2)
    z, x, y = P("70, 51")
    assert(x == 70 and y == 51)
    z, x, y = P("#1429 40 50")
    assert(z == "#1429" and x == 40 and y == 50)
    assert(P("hello") == nil and select(2, P("hello")) == nil)
end
local oldPin = pin
way("#5 20 40")
assert(pin == oldPin and notes[#notes]:find("not allowed", 1, true))
way("Nowhere 10 20")
assert(pin == oldPin and notes[#notes]:find("Could not find", 1, true))
-- (M13) part of a name finds the one map that has it; a part two maps share finds none
way("elwynn 40 50")
assert(pin ~= oldPin and pin[1] == 1429 and pin[2] == 0.4, "a unique part of a name")
oldPin = pin
way("n 10 20")
assert(pin == oldPin and notes[#notes]:find("Could not find", 1, true), "two maps have it: none")
way(" 101 40 ")
assert(pin == oldPin and notes[#notes]:find("between 0 and 100", 1, true))
areaLabel.Name:SetText("Élwynn Forest")
assert(ns.Tweaks.zoneLevelLine:GetText() == "|cff00ff00(1-10)|r")
areaLabel.Name:SetText("Continent")
assert(ns.Tweaks.zoneLevelLine:GetText() == "")
-- a zone's own map: its name and range in the label's place while nothing is pointed at
do
    local here = ns.Tweaks.zoneHereLine
    assert(here:GetText() == "", "a continent map: nothing")
    function map:GetMapID() return 1429 end
    areaLabel.Name:SetText("")
    assert(here:GetText() == "Élwynn Forest |cff00ff00(1-10)|r", here:GetText())
    areaLabel.Name:SetText("Goldshire")
    assert(here:GetText() == "", "pointing at something: the label's own")
    areaLabel.Name:SetText("")
    db.zoneLevels = false
    ns.Tweaks.UpdateZoneHere()
    assert(here:GetText() == "", "switched off")
    db.zoneLevels = true
    function map:GetMapID() return 1 end
    ns.Tweaks.UpdateZoneHere()
end
-- (M4) the label writes the same name every frame: the zone is looked up once until the name changes
do
    local lookups, lookup = 0, env.C_Map.GetMapInfoAtPosition
    env.C_Map.GetMapInfoAtPosition = function(...) lookups = lookups + 1; return lookup(...) end
    areaLabel.Name:SetText("Continent")
    lookups = 0
    areaLabel.Name:SetText("Élwynn Forest")
    areaLabel.Name:SetText("Élwynn Forest")
    areaLabel.Name:SetText("Élwynn Forest")
    assert(lookups == 1 and ns.Tweaks.zoneLevelLine:GetText() == "|cff00ff00(1-10)|r", "one lookup, the text kept")
    -- (M3) the Gamepad UI: the zone under the gamepad cursor, as Blizzard's label reads it
    env.InputUtil = { IsGamepadUIEnabled = function() return true end }
    function map:HasGamepadCursorInput() return true end
    function map:GetNormalizedGamepadCursorPosition() return 0.7, 0.7 end
    env.C_Map.GetMapInfoAtPosition = function(_, x) return x == 0.7 and maps[1429] or maps[1] end
    areaLabel.Name:SetText("Continent")
    areaLabel.Name:SetText("Élwynn Forest")
    assert(ns.Tweaks.zoneLevelLine:GetText() == "|cff00ff00(1-10)|r", "the gamepad cursor's zone")
    env.InputUtil, map.HasGamepadCursorInput, map.GetNormalizedGamepadCursorPosition = nil, nil, nil
    env.C_Map.GetMapInfoAtPosition = lookup
    areaLabel.Name:SetText("Continent")
    -- (M6) Shen'dralas has its range
    assert(ns.Tweaks.ZoneLevelText(2652):find("(35-45)", 1, true))
end
-- (M5) nothing is hooked until Zone Levels is first on
do
    local T, init, calls = ns.Tweaks, ns.Tweaks.InitZoneLevels, 0
    T.InitZoneLevels, T.zoneLevelsStarted = function() calls = calls + 1 end, nil
    db.zoneLevels = false
    T.StartZoneLevels()
    assert(calls == 0, "off: no hooks")
    db.zoneLevels = true
    T.StartZoneLevels()
    T.StartZoneLevels()
    assert(calls == 1, "on: hooked once")
    T.InitZoneLevels = init
end
-- OpenMap replaces the world map's area label with its own stitched zone levels: InitZoneLevels yields
do
    local savedLine, savedHere = ns.Tweaks.zoneLevelLine, ns.Tweaks.zoneHereLine
    local loaded = env.C_AddOns.IsAddOnLoaded
    ns.Tweaks.zoneLevelLine, ns.Tweaks.zoneHereLine = nil, nil
    env.C_AddOns.IsAddOnLoaded = function(name) return name == "OpenMap" or loaded(name) end
    ns.Tweaks.InitZoneLevels()
    assert(ns.Tweaks.zoneLevelLine == nil and ns.Tweaks.zoneHereLine == nil,
        "InitZoneLevels must yield when OpenMap is loaded")
    env.C_AddOns.IsAddOnLoaded = loaded
    ns.Tweaks.zoneLevelLine, ns.Tweaks.zoneHereLine = savedLine, savedHere
end

env.MerchantFrame_UpdateMerchantInfo()
assert(item.desaturated and item.tint[1] == 0.6)
merchant.selectedTab = 2
env.MerchantFrame_UpdateBuybackInfo()
assert(not item.desaturated)
merchant.selectedTab = 1
-- Gray Out Known Items asks the tooltip once per item link while the vendor is open; learning
-- something, that item's data arriving or the vendor closing asks again
do
    local T, reads, tooltip = ns.Tweaks, 0, env.C_TooltipInfo.GetMerchantItem
    local lines = { { leftText = env.ITEM_SPELL_KNOWN } }
    env.C_TooltipInfo.GetMerchantItem = function() reads = reads + 1; return lines and { lines = lines } end
    env.GetMerchantItemLink = function(index) return "item:" .. index end
    ui:emit("MERCHANT_SHOW")
    assert(T.knownCacheFrame:IsEventRegistered("SPELLS_CHANGED"), "vendor open: listening for learning")
    env.MerchantFrame_UpdateMerchantInfo()
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 1 and item.desaturated, "the second update reuses the answer")
    lines = {}
    ui:emit("SPELLS_CHANGED")
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 2 and not item.desaturated, "learning something asks again")
    lines = { { leftText = env.ITEM_SPELL_KNOWN } }
    ui:emit("BAG_UPDATE_DELAYED")
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 2 and not item.desaturated, "a bag change keeps the answers")
    ui:emit("GET_ITEM_INFO_RECEIVED", 7)
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 2, "another item's data arriving keeps them")
    ui:emit("GET_ITEM_INFO_RECEIVED", 1)
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 3 and item.desaturated, "that item's data arriving asks again")
    lines = nil
    ui:emit("GET_ITEM_INFO_RECEIVED", 1)
    env.MerchantFrame_UpdateMerchantInfo()
    env.MerchantFrame_UpdateMerchantInfo()
    assert(reads == 5 and not item.desaturated, "no tooltip yet: never kept")
    ui:emit("MERCHANT_CLOSED")
    assert(not T.knownCacheFrame:IsEventRegistered("SPELLS_CHANGED") and next(T.knownCache) == nil, "closed: emptied, quiet")
    env.C_TooltipInfo.GetMerchantItem, env.GetMerchantItemLink = tooltip, nil
    env.MerchantFrame_UpdateMerchantInfo()
    assert(item.desaturated)
end
env.MerchantItemButton_OnModifiedClick(item)
assert(split.owner ~= item and split.maxStack == 12, "Stock and compatible bag space cap the amount")
local stack = assert(ui:find(function(f) return f:GetParent() == split and f:GetText() == "Stack" end))
local max = assert(ui:find(function(f) return f:GetParent() == split and f:GetText() == "MAX" end))
stack:Click()
assert(split.split == 10 and split.LeftButton:IsEnabled() and split.RightButton:IsEnabled())
max:Click()
assert(split.split == 12 and not split.RightButton:IsEnabled())
split.owner:SplitStack(split.split)
assert(#buys == 1 and buys[1][1] == 1 and buys[1][2] == 5)
ui:emit("BAG_UPDATE_DELAYED")
ui:emit("BAG_UPDATE_DELAYED")
assert(#buys == 3 and buys[2][2] == 5 and buys[3][2] == 2)
ui:emit("BAG_UPDATE_DELAYED")
local progress = assert(ui:find(function(f)
    return f:GetObjectType() == "FontString" and f:GetParent() == merchant and f:GetText() == "Bought 12 of 12."
end))
split.owner:SplitStack(12)
ui:emit("MERCHANT_CLOSED")
assert(#buys == 4 and progress:GetText() == "Purchase stopped: 0 of 12 bought.")
split:Hide()
assert(not stack:IsShown() and not max:IsShown())
-- a bag's title only drags; its menu is never opened or closed from here, and Blizzard's button and icon keep
-- their own scripts
local bagTitle = bagWindow.TitleContainer
assert(not bagRouter:IsMouseEnabled() and bagTitle:IsMouseEnabled() and bagRouter:GetScript("OnMouseDown") == bagPress)
bagWindow:Show()
ui.leftDown = true
bagTitle:RunScript("OnMouseDown", "LeftButton")
bagTitle:RunScript("OnDragStart", "LeftButton")
assert(bagWindow.moving)
ui.leftDown = false
bagWindow.left, bagWindow.top, bagWindow.bottom = 900.4, 600, 199.6
bagTitle:RunScript("OnMouseUp", "LeftButton")
assert(not bagWindow.moving)
-- a bag window is held by its bottom left, so a taller bag grows up
local bagStore = db.frames.ContainerFrame1
assert(bagStore.point == "BOTTOMLEFT" and bagStore.x == 900 and bagStore.y == 200)
bagStore.point, bagStore.y = "TOPLEFT", 600   -- a spot saved before 12-07: converted once, where it is now
bagWindow:SetHeight(400)
bagWindow:Hide()
bagWindow:Show()
local bp, _, _, bx, by = bagWindow:GetPoint()
assert(bagStore.point == "BOTTOMLEFT" and bagStore.y == 200 and bp == "BOTTOMLEFT" and bx == 900 and by == 200)
bagWindow.bottom = nil
ui.control = true
bagWindow:RunScript("OnMouseWheel", 1)
ui.control = false
bp, _, _, bx, by = bagWindow:GetPoint()
assert(bp == "BOTTOMLEFT" and bagStore.point == "BOTTOMLEFT", "scaling keeps the bottom left")
bagTitle:RunScript("OnMouseUp", "RightButton")
bagIcon.mouseOver = true
bagIcon:RunScript("OnMouseUp", "RightButton")
assert(bagMenus == 0)
-- (mahlster 12-19) a bag reset goes through Blizzard's bag stacking, at Blizzard's bag size
do
    local stacks = 0
    env.GetContainerScale = function() return 0.8 end
    env.UpdateContainerFrameAnchors = function() stacks = stacks + 1; bagWindow:SetScale(0.8) end
    env.ContainerFrameSettingsManager = {}
    ui.control, ui.shift = false, true
    bagTitle:RunScript("OnMouseUp", "RightButton")
    assert(stacks == 0 and bagStore.point == nil, "bags not listed by Blizzard yet: no list built from here")
    env.ContainerFrameSettingsManager.bagsShown = { bagWindow }
    bagStore.point, bagStore.x, bagStore.y = "BOTTOMLEFT", 900, 200
    bagTitle:RunScript("OnMouseUp", "RightButton")
    assert(stacks == 1 and bagStore.point == nil, "Shift: the bags stacked again at once")
    ui.control, ui.shift = true, false
    bagWindow:SetScale(1.3)
    bagStore.scale = 1.3
    bagTitle:RunScript("OnMouseUp", "RightButton")
    assert(stacks == 2 and bagWindow:GetScale() == 0.8 and bagStore.scale == nil, "Ctrl, never moved: Blizzard's size")
    bagStore.point, bagStore.x, bagStore.y = "BOTTOMLEFT", 900, 200
    bagWindow.left, bagWindow.top, bagWindow.bottom = 900, 600, 200
    bagWindow:SetScale(1.3)
    bagTitle:RunScript("OnMouseUp", "RightButton")
    assert(stacks == 2 and bagWindow:GetScale() == 0.8 and bagStore.scale == nil and bagStore.point == "BOTTOMLEFT",
        "Ctrl, moved: Blizzard's size, its corner kept")
    ui.control = false
    env.ContainerFrameSettingsManager, env.GetContainerScale = nil, nil
    env.UpdateContainerFrameAnchors = function() end
end
print("PASS: window drag and scale, map pins, zone levels, and merchant batch buying")
