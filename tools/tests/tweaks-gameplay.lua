local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local texts, opened, loot, confirmations, hidden = {}, {}, {}, {}, {}
local addons = {}
local combatUnits = {}
local guid = "Player-Test"
local cv = {
    cameraDistanceMaxZoomFactor = "1.7", cameraZoomSpeed = "20", mapFade = "1", ActionButtonUseKeyDown = "0",
    showTutorials = "1", showNPETutorials = "0", hideHelptips = "0", nameplateShowEnemies = "1",
    nameplateShowFriendlyPlayers = "1", nameplateShowFriendlyNpcs = "0", nameplateShowFriendlyPlayerMinions = "1",
    useUiScale = "0", uiscale = "0.75", Sound_EnableSFX = "1",
}
env.GetCVar = function(key) return cv[key] end
env.GetCVarBool = function(key) return cv[key] == "1" end
env.SetCVar = function(key, value) cv[key] = tostring(value) end
env.C_CVar = {
    GetCVarDefault = function(key) return key == "cameraZoomSpeed" and "20" or nil end,
    GetCVarInfo = function(key) return cv[key], nil, nil, key == "ActionButtonUseKeyDown" end,
}
env.securecallfunction = function(callback, ...) return callback(...) end
env.GetLocale = function() return "enUS" end
env.GetRealmName = function() return "Forever" end
env.UnitName = function() return "Marin", "Reed" end
env.UnitGUID = function() return guid end
env.UnitFactionGroup = function() return "Alliance" end
env.UnitClass = function() return "Hunter", "HUNTER" end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitAffectingCombat = function(unit) return combatUnits[unit] == true end
env.UnitExists = function(unit) return unit == "player" or unit == "pet" end
env.canaccessvalue = function(value) return value ~= "unreadable" end
env.C_AddOns.IsAddOnLoaded = function(name) return addons[name] == true end
env.C_NamePlate = { GetNamePlates = function() return {} end }
env.print = function(text) texts[#texts + 1] = text end
env.ERR_INV_FULL, env.RED_FONT_COLOR = "Inventory is full", env.CreateColor(1, 0, 0)
env.NUM_CHAT_WINDOWS = 1
env.SlashCmdList = {}
env.CameraZoomIn = function(step) return step end
env.CameraZoomOut = env.CameraZoomIn
env.UIErrorsFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.UIErrorsFrame.TryDisplayMessage = function(_, _, text) texts[#texts + 1] = text end
env.ZoneTextFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.SubZoneTextFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.PetHitIndicator = env.CreateFrame("Frame", nil, env.UIParent)
env.PetFrameHealthBar = env.CreateFrame("StatusBar", nil, env.UIParent)
env.PetFrameHealthBar.TextString = env.PetFrameHealthBar:CreateFontString()
env.GetPhysicalScreenSize = function() return 2560, 1440 end
env.StaticPopup_Show = function() end
env.StaticPopup_Hide = function(key) hidden[#hidden + 1] = key end
env.ConfirmLootSlot = function(id) confirmations[#confirmations + 1] = { "bind", id } end
env.ConfirmLootRoll = function(id, rollType) confirmations[#confirmations + 1] = { "roll", id, rollType } end
env.EventUtil = { ContinueOnAddOnLoaded = function(addon, callback)
    if addons[addon] then callback() end
end }

local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
ui:load("Libs/LibStub/LibStub.lua", ns)
ui:load("Libs/CallbackHandler-1.0/CallbackHandler-1.0.lua", ns)
ui:load("Libs/AceEvent-3.0/AceEvent-3.0.lua", ns)
env.LibStub:NewLibrary("AceDB-3.0", 1)
env.LibStub:NewLibrary("FlareEditMode", 1).IsInEditMode = function() return false end
ui:load("Core.lua", ns)
local db = {
    enabled = true, bagModule = true, bagModuleSeeded = true, autoRepair = true, repairGuild = false,
    fasterCameraZoom = true, maxCameraZoom = true, mapNoFade = true, keyDown = true, hideTips = true,
    hideErrors = true, hideZoneText = true, hidePortraitNumbers = true, hideLootAlerts = true,
    fasterLoot = true, skipLootConfirm = true, combatPlates = true, combatFriendly = true, nameplateCombo = true, alertSounds = true,
    sellJunk = true, acceptRes = true, acceptSummon = true, merchantWide = true, petFood = true,
}
ns.db = { profile = { tweaks = db }, global = { forcedCVars = { keyDown = "0" } } }
ns.ShowDialog = function(key, text) opened[#opened + 1] = { key, text }; return true end
ns.UpdateDialog = function(key, text)
    if opened[#opened] and opened[#opened][1] == key then opened[#opened][2] = text end
end
ns.CancelDialog = function(key)
    if opened[#opened] and opened[#opened][1] == key then
        local last = table.remove(opened)
        ns.Dialogs[last[1]].OnCancel()
    end
end

local vendor = env.CreateFrame("Frame", "MerchantFrame", env.UIParent)
vendor.selectedTab = 1
for i = 1, 12 do env.CreateFrame("Button", "MerchantItem" .. i, vendor) end
env.CreateFrame("Button", "MerchantNextPageButton", vendor)
env.CreateFrame("Button", "MerchantSellAllJunkButton", vendor)
env.MerchantFrame_UpdateMerchantInfo = function() env.MerchantSellAllJunkButton:Show() end
env.MerchantFrame_UpdateBuybackInfo = function() end
local money, junk, repair, sales, guild = 20, 2, 50, 0, false
env.GetMoney = function() return money end
env.CanMerchantRepair = function() return repair > 0 end
env.GetRepairAllCost = function() return repair, repair > 0 end
env.RepairAllItems = function(fromGuild)
    if fromGuild then
        guild = true
    else
        assert(money >= repair)
        money, repair = money - repair, 0
    end
end
env.CanGuildBankRepair = function() return true end
env.GetGuildBankWithdrawMoney = function() return -1 end
env.C_CurrencyInfo = { GetCoinText = function(value) return value .. " copper" end }
-- (kiwi 12-13) gold in chat lines with the coin icons: the game's money string
env.GetMoneyString = function(value, separate) return value .. (separate and " |Tcoin|t" or "?") end
env.C_MerchantFrame = {
    IsSellAllJunkEnabled = function() return true end,
    GetNumJunkItems = function() return junk end,
    SellAllJunkItems = function() sales = sales + 1; junk = 0 end,
}
env.LootAlertSystem = {
    shouldIgnoreAlertsFunc = function(item) return item == "Blizzard ignores it" end,
    SetShouldIgnoreAlertsFunction = function(self, callback) self.shouldIgnoreAlertsFunc = callback end,
}
local slots = 0
env.GetNumLootItems = function() return slots end
env.LootSlot = function(slot) loot[#loot + 1] = slot end
local resurrected, summoned, summonTime = 0, 0, 75
env.AcceptResurrect = function() resurrected = resurrected + 1 end
env.PlayerCanTeleport = function() return not combatUnits.player end
env.C_SummonInfo = {
    GetSummonConfirmTimeLeft = function() return summonTime end,
    GetSummonConfirmAreaName = function() return "Westfall" end,
    ConfirmSummon = function() summoned = summoned + 1 end,
}
local bag = env.CreateFrame("Frame", "ContainerFrameCombinedBags", env.UIParent)
local food = env.CreateFrame("Button", nil, bag)
food.GetBagID = function() return 0 end
food.GetID = function() return 1 end
bag.EnumerateValidItems = function() return ipairs({ food }) end
bag.UpdateItems = function() end
env.C_Container = { GetContainerItemID = function() return 123 end }
env.C_PetInfo = { CanPetEatItem = function(id) return id == 123 end }

ui:load("Modules/TweaksCVars.lua", ns)
ui:load("Modules/Tweaks.lua", ns)
local tweaks = ns.Tweaks

-- Copy Now is unavailable until sync is enabled and another character has saved a snapshot.
do
    db.syncUI = false
    assert(tweaks:CanCopySync() == false, "disabled sync must not try to read an account snapshot")
    db.syncUI = nil
    assert(tweaks:CanCopySync() == false, "an unset sync option cannot be copied")
    db.syncUI = true
    assert(tweaks:CanCopySync() == false, "sync without a source cannot be copied")
    db.syncUI = nil
end

-- (12-16, Prisma) the quest offer page shows the quest's level before the title
local questTitle = { text = "Wanted: Hogger" }
function questTitle:SetText(text) self.text = text end
function questTitle:GetText() return self.text end
env.QuestInfoTitleHeader = questTitle
env.QUEST_TEMPLATE_DETAIL, env.QUEST_TEMPLATE_REWARD = {}, {}
env.QuestInfo_Display = function() questTitle.text = "Wanted: Hogger" end
env.GetQuestID = function() return 176 end
env.C_QuestLog = env.C_QuestLog or {}
env.C_QuestLog.GetQuestDifficultyLevel = function(id) return id == 176 and 11 or 0 end
assert(tweaks:ShouldLoad())
-- (12-17) the NPC dialogs: gossip lines (their info has the level) and the older greeting page
local gossipBox = { ForEachFrame = function() end, RegisterCallback = function(self, _, cb, owner) self.cb, self.owner = cb, owner end }
env.GossipFrame = { GreetingPanel = { ScrollBox = gossipBox } }
env.ScrollBoxListMixin = { Event = { OnInitializedFrame = "OnInitializedFrame" } }
env.ScrollUtil = { AddInitializedFrameCallback = function(box, cb, owner, iterate)
    if iterate then box:ForEachFrame(cb) end
    box:RegisterCallback("OnInitializedFrame", function(o, frame, data) cb(o, frame, data) end, owner)
end }
local greetButtons = {}
env.QuestFrameGreetingPanel = { titleButtonPool = { EnumerateActive = function() return pairs(greetButtons) end } }
env.QuestFrameGreetingPanel_OnShow = function() end
env.GetActiveQuestID = function(i) return i == 1 and 176 or 0 end
env.GetActiveTitle = function() return "Wanted: Hogger" end
env.GetAvailableQuestInfo = function() return false, 0, false, false, 177 end
env.GetAvailableTitle = function() return "The Collector" end
env.C_QuestLog.GetQuestDifficultyLevel = function(id) return (id == 176 and 11) or (id == 177 and 10) or 0 end
local function line(text, id, active)
    return { text = text, isActive = active, GetID = function() return id end,
        GetText = function(self) return self.text end, SetText = function(self, t) self.text = t end,
        SetTextAndResize = function(self, t) self.text, self.resized = t, true end }
end
tweaks:Init()
-- both off by default: nothing changes
env.QuestInfo_Display(env.QUEST_TEMPLATE_DETAIL)
assert(questTitle.text == "Wanted: Hogger", "off by default")
local g = line("|cff000000Wanted: Hogger|r", 1)
gossipBox.cb(gossipBox.owner, g, { info = { questID = 176, title = "Wanted: Hogger", questLevel = 11 } })
assert(g:GetText() == "|cff000000Wanted: Hogger|r", "NPC levels off by default")
ns.db.profile.tweaks.questLevelWindow, ns.db.profile.tweaks.questLevelNpc = true, true
gossipBox.cb(gossipBox.owner, g, { info = { questID = 176, title = "Wanted: Hogger", questLevel = 11 } })
assert(g:GetText() == "|cff000000[11] Wanted: Hogger|r" and g.resized, g:GetText())
gossipBox.cb(gossipBox.owner, g, { info = { questID = 176, title = "Wanted: Hogger", questLevel = 11 } })
assert(g:GetText() == "|cff000000[11] Wanted: Hogger|r", "one level, not two")
greetButtons = { [line("Wanted: Hogger", 1, 1)] = true, [line("The Collector", 1, 0)] = true }
env.QuestFrameGreetingPanel_OnShow()
for b in pairs(greetButtons) do
    assert(b:GetText() == "[11] Wanted: Hogger" or b:GetText() == "[10] The Collector", b:GetText())
end
env.QuestInfo_Display(env.QUEST_TEMPLATE_DETAIL)
assert(questTitle.text == "[11] Wanted: Hogger", questTitle.text)
env.QuestInfo_Display(env.QUEST_TEMPLATE_REWARD)
assert(questTitle.text == "Wanted: Hogger", "the turn-in page is left alone")
env.GetQuestID = function() return 0 end
env.QuestInfo_Display(env.QUEST_TEMPLATE_DETAIL)
assert(questTitle.text == "Wanted: Hogger", "no quest, no level")
ns.Tweaks.InitQuestLevel()   -- (twice: one hook)
env.GetQuestID = function() return 176 end
env.QuestInfo_Display(env.QUEST_TEMPLATE_DETAIL)
assert(questTitle.text == "[11] Wanted: Hogger", "one level, not two")
assert(cv.cameraDistanceMaxZoomFactor == "2.6" and cv.cameraZoomSpeed == "50")
assert(env.CameraZoomIn(1) == 4 and env.CameraZoomOut(0.5) == 0.5)
assert(cv.mapFade == "0", "Stop Fading While Moving: the game's fade (on by default) goes off")
assert(cv.ActionButtonUseKeyDown == "1" and cv.showTutorials == "0")
assert(cv.hideHelptips == "1", "tips that open later stay hidden too")
assert(ns.CharDB().forcedCVars.keyDown == "0" and ns.db.global.forcedCVars.keyDown == nil)
assert(ns.CharDB().mailName == "Marin Reed")
-- the Mail Address Book: a character or an old recipient can be taken off; the character's saved data stays
do
    local entries, menuUtil, guidDb = {}, env.MenuUtil, ns.CharDB()
    local function node(prefix)
        return { CreateTitle = function() end, CreateDivider = function() end,
            CreateButton = function(_, text, pick) entries[prefix .. text] = pick or true; return node(prefix .. text .. "/") end }
    end
    env.MenuUtil = { CreateContextMenu = function(owner, build) entries = {}; build(owner, node("")) end }
    env.SendMailNameEditBox = env.CreateFrame("EditBox", "SendMailNameEditBox", env.UIParent)
    ns.db.global.characters = ns.db.global.characters or {}
    local old = { mailName = "Old Alt", realm = guidDb.realm, faction = guidDb.faction, other = 1 }
    ns.db.global.characters.Old = old
    guidDb.lastMailTo = "Stranger"
    tweaks.MailMenu(env.UIParent)
    assert(entries["Old Alt"] and entries["Stranger"] and entries["Remove from the List/Stranger"])
    entries["Remove from the List/Old Alt"]()
    entries["Remove from the List/Stranger"]()
    tweaks.MailMenu(env.UIParent)
    assert(not entries["Old Alt"] and not entries["Stranger"] and not entries["Remove from the List"])
    assert(old.mailHidden and old.other == 1 and guidDb.lastMailTo == nil and #guidDb.recentMail == 0)
    -- the last 5 recipients, newest first, and contacts added from To:, shared by the account
    for i = 1, 7 do tweaks.MailSent(guidDb, "Friend " .. i) end
    tweaks.MailSent(guidDb, "Friend 5")
    assert(#guidDb.recentMail == 5 and guidDb.recentMail[1] == "Friend 5" and guidDb.recentMail[2] == "Friend 7")
    env.SendMailNameEditBox:SetText("  Bob Smith ")
    tweaks.MailMenu(env.UIParent)
    assert(entries["Friend 7"] and entries["Add Bob Smith to Contacts"])
    entries["Add Bob Smith to Contacts"]()
    tweaks.MailMenu(env.UIParent)
    assert(entries["Bob Smith"] and not entries["Add Bob Smith to Contacts"], "a contact is listed, not offered again")
    assert(tweaks.MailContacts({ realm = guidDb.realm, faction = guidDb.faction })["Bob Smith"], "for every character here")
    assert(not tweaks.MailContacts({ realm = "Elsewhere", faction = guidDb.faction })["Bob Smith"], "only on its realm")
    entries["Remove from the List/Bob Smith"]()
    entries["Remove from the List/Friend 7"]()
    tweaks.MailMenu(env.UIParent)
    assert(not entries["Bob Smith"] and not entries["Friend 7"] and entries["Friend 5"])
    -- the arrow sits inside the name box's end, and the text stops short of it
    local box = env.SendMailNameEditBox
    local insets = { 5, 3, 0, 0 }
    box.GetTextInsets = function() return unpack(insets) end
    box.SetTextInsets = function(_, l, r, t, b) insets = { l, r, t, b } end
    tweaks.mailButton, tweaks.mailInsets = env.CreateFrame("Button", nil, box), nil
    tweaks.MailButtonShown(true)
    assert(tweaks.mailButton:IsShown() and insets[1] == 5 and insets[2] == 19, "room for the arrow")
    tweaks.MailButtonShown(false)
    assert(not tweaks.mailButton:IsShown() and insets[2] == 3, "Blizzard's own room back")
    tweaks.mailButton, tweaks.mailInsets = nil, nil
    guidDb.recentMail, ns.db.global.mailContacts = nil, nil
    env.SendMailNameEditBox:SetText("")
    ns.db.global.characters.Old, env.MenuUtil = nil, menuUtil
end
-- Quality of Life never touches which nameplates show: that is the Nameplates module's
ui:emit("PLAYER_REGEN_DISABLED")
ui:emit("PLAYER_REGEN_ENABLED")
assert(cv.nameplateShowEnemies == "1" and cv.nameplateShowFriendlyPlayers == "1" and cv.nameplateShowFriendlyNpcs == "0")
do
    -- a hidden error keeps its sound: the voice line if it has one, else the plain sound; a quick repeat is silent
    local frame, played = env.UIErrorsFrame, {}
    frame.GetMessagesSuppressed = function(self) return self.quiet == true end
    frame.ShouldDisplayMessageType = function(_, kind) return kind ~= 9 end
    env.GetGameMessageInfo = function(kind) return "ERR", 100 + kind, kind == 2 and 50 or nil end
    env.C_Sound = { PlayVocalErrorSound = function(id) played[#played + 1] = "voice" .. id end }
    local playSound = env.PlaySound
    env.PlaySound = function(id) played[#played + 1] = "sound" .. id end
    local function heard(kind, want, what)
        played = {}
        ui:emit("UI_ERROR_MESSAGE", kind, "Out of range")
        assert(table.concat(played, " ") == want, what)
    end
    ui.time = (ui.time or 0) + 10
    heard(1, "sound101", "the sound")
    heard(2, "voice50", "the voice line")
    heard(1, "", "a quick repeat")
    ui.time = ui.time + 1
    heard(1, "sound101", "again later")
    heard(9, "", "a kind Blizzard never shows")
    ui.time = ui.time + 1
    frame.quiet = true
    heard(1, "", "messages held back by the game")
    frame.quiet = nil
    local settings = ns.Settings
    ns.Settings = { rows = { ["qol.fe_keepErrorSounds"] = { get = function() return true end } } }
    heard(1, "", "another addon plays it")
    ns.Settings = settings
    env.PlaySound = playSound
end
assert(#texts == 0)
ui:emit("UI_ERROR_MESSAGE", 1, env.ERR_INV_FULL)
assert(texts[#texts] == "Inventory is full")
env.ZoneTextFrame:Hide()
env.ZoneTextFrame:Show()
assert(not env.ZoneTextFrame:IsShown())
env.PetHitIndicator:Show()
assert(not env.PetHitIndicator:IsShown() and env.PetFrameHealthBar.TextString:GetAlpha() == 0)
assert(env.LootAlertSystem.shouldIgnoreAlertsFunc("test"))

env.MerchantFrame_UpdateMerchantInfo()
assert(vendor:GetWidth() == 666 and env.MerchantItem20:IsShown() and env.MERCHANT_ITEMS_PER_PAGE == 20)
env.MerchantFrame_UpdateBuybackInfo()
assert(vendor:GetWidth() == 336 and not env.MerchantItem20:IsShown())
-- in a fight the game blocks the resize: the layout waits for the fight's end
do
    ui.combat = true
    vendor:Show()
    env.MerchantFrame_UpdateMerchantInfo()
    assert(vendor:GetWidth() == 336, "nothing resized in a fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(vendor:GetWidth() == 666 and env.MerchantItem20:IsShown(), "laid out after it")
    env.MerchantFrame_UpdateBuybackInfo()
    assert(vendor:GetWidth() == 336)
end
env.MerchantSellAllJunkButton:Hide()
env.MerchantSellAllJunkButton:Show()
assert(not env.MerchantSellAllJunkButton:IsShown())
ui.shift = true
ui:emit("MERCHANT_SHOW")
assert(sales == 0)
ui.shift = false
ui:emit("MERCHANT_SHOW")
assert(sales == 1 and repair == 50)
money, junk = 100, 1
ui:emit("PLAYER_MONEY")
assert(repair == 0 and money == 50)
ui:flushTimers()
assert(sales == 2)
money = 150
ui:flushTimers()
assert(texts[#texts]:find("Sold 3 junk items for 180 |Tcoin|t", 1, true), "coin icons")
db.repairGuild = true
repair = 25
ui:emit("MERCHANT_SHOW")
assert(guild)
ui:flushTimers()
assert(repair == 0 and money == 125, "A failed guild payment falls back to personal funds")

ui:emit("LOOT_READY", true)
slots = 3
ui:emit("LOOT_OPENED", true)
ui:emit("LOOT_READY", true)
assert(table.concat(loot, ",") == "3,2,1", "A second event for the same loot window does not loot twice")
ui:emit("LOOT_CLOSED")
slots = 1
ui:emit("LOOT_READY", true)
assert(loot[4] == 1)

-- a slot the server turned down in the burst is asked for again while the window is open
ui:emit("LOOT_CLOSED")
ui:flushTimers()   -- (the last window's retry finds it closed: nothing)
assert(#loot == 4, "No retry after the loot window closed")
local function ClearLoot() for i = #loot, 1, -1 do loot[i] = nil end end
env.Enum = env.Enum or {}
env.Enum.LootSlotType = env.Enum.LootSlotType or { None = 0, Item = 1, Money = 2 }
local slotType, slotLocked, freeSlots = {}, {}, 5
env.GetLootSlotType = function(slot) return slotType[slot] or 0 end
env.GetLootSlotInfo = function(slot) return nil, nil, 1, nil, 1, slotLocked[slot] end
env.C_Container.GetContainerNumFreeSlots = function() return freeSlots end
-- an item, money, and an item waiting on a roll (locked: never asked for)
slots, slotType, slotLocked = 3, { 1, 2, 1 }, { [3] = true }
ClearLoot()
ui:emit("LOOT_READY", true)
assert(table.concat(loot, ",") == "2,1", "The burst skips a slot waiting on a roll")
slotType[2] = 0   -- the money came, the item didn't
ui:flushTimers()
assert(table.concat(loot, ",") == "2,1,1", "A slot still full is asked for again")
slotType[1] = 0
ui:flushTimers()
assert(#loot == 3 and #ui.timers == 0, "Nothing left to take: no more tries")
-- a slot that never goes: a few tries, then it stays for the player
ui:emit("LOOT_CLOSED")
slots, slotType, slotLocked = 1, { 1 }, {}
ClearLoot()
ui:emit("LOOT_READY", true)
for _ = 1, 5 do ui:flushTimers() end
assert(#loot == 4, "Three more tries at most")
-- bags full: item slots are skipped (left to Blizzard's auto-loot without duplicate full-bag errors)
ui:emit("LOOT_CLOSED")
freeSlots = 0
ClearLoot()
ui:emit("LOOT_READY", true)
ui:flushTimers()
assert(#loot == 0, "No item requests or retries with the bags full")
ui:emit("LOOT_CLOSED")
ui:flushTimers()
-- the loot window goes see-through for the grab and comes back when the player must act
do
    local frame = env.CreateFrame("Frame", nil, env.UIParent)
    env.LootFrame = frame
    local closed = 0
    env.CloseLoot = function() closed = closed + 1 end
    freeSlots, ui.time = 5, 300
    slots, slotType, slotLocked = 2, { 1, 1 }, {}
    ui:emit("LOOT_READY", true)
    assert(frame:GetAlpha() == 0, "see-through for the grab")
    ui:emit("LOOT_CLOSED")
    assert(frame:GetAlpha() == 1, "its own opacity back with LOOT_CLOSED")
    -- Blizzard's close animation leaves its window at 0 before the next loot: it comes back at full
    frame:SetAlpha(0)
    ui.time = 301
    ui:emit("LOOT_READY", true)
    ui:emit("UI_ERROR_MESSAGE", 3, env.ERR_INV_FULL)
    assert(frame:GetAlpha() == 1, "a loot error shows it at once, at full opacity")
    ui:emit("LOOT_CLOSED")
    frame:SetAlpha(1)
    -- loot still there after a moment: back for the player, the loot left open
    ui.time = 302
    ui:emit("LOOT_READY", true)
    local driver = tweaks.loot.driver
    driver:RunScript("OnUpdate", 0)
    assert(frame:GetAlpha() == 0, "held see-through while the grab runs")
    ui.time = 304
    driver:RunScript("OnUpdate", 0)
    assert(frame:GetAlpha() == 1 and closed == 0, "loot left: the window comes back")
    ui:emit("LOOT_CLOSED")
    -- everything taken but no LOOT_CLOSED came: closed, not left open and empty
    ui.time = 306
    ui:emit("LOOT_READY", true)
    slotType = { 0, 0 }
    ui.time = 308
    driver:RunScript("OnUpdate", 0)
    assert(closed == 1, "nothing left: the loot closes")
    ui:emit("LOOT_CLOSED")
    -- a slot on a roll, or full bags: the window stays in sight
    ui.time = 310
    slotType, slotLocked = { 1, 1 }, { [2] = true }
    ui:emit("LOOT_READY", true)
    assert(frame:GetAlpha() == 1, "a roll: the player's")
    ui:emit("LOOT_CLOSED")
    ui.time, slotLocked, freeSlots = 312, {}, 0
    ui:emit("LOOT_READY", true)
    assert(frame:GetAlpha() == 1, "full bags: the player's")
    ui:emit("LOOT_CLOSED")
    -- the Gamepad UI: the window the controller focuses is faded by animation, never written
    do
        local isGamepad, fades = ns.IsGamepadUI, {}
        ns.IsGamepadUI = function() return true end
        ns.FadeBlizzard = function(region, alpha) fades[#fades + 1] = { region, alpha } end
        ui.time, freeSlots = 314, 5
        ui:emit("LOOT_READY", true)
        assert(frame:GetAlpha() == 1 and fades[1][1] == frame and fades[1][2] == 0, "faded by animation")
        ui:emit("LOOT_CLOSED")
        assert(frame:GetAlpha() == 1 and fades[#fades][2] == nil, "the animation stops: its own alpha shows")
        ns.IsGamepadUI, ns.FadeBlizzard = isGamepad, nil
    end
    env.LootFrame, ui.time, freeSlots = nil, nil, 5
    ui:flushTimers()
end
ui:emit("LOOT_BIND_CONFIRM", 4)
ui:emit("CONFIRM_DISENCHANT_ROLL", 5, 3)
assert(#confirmations == 0)
ui:flushTimers()
assert(confirmations[1][1] == "bind" and confirmations[1][2] == 4 and hidden[1] == "LOOT_BIND")
assert(confirmations[2][3] == 3 and hidden[2] == "CONFIRM_LOOT_ROLL")
-- the Gamepad UI: closing Blizzard's pop-up from addon code breaks its controller focus, so it asks
do
    local isGamepad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    ui:emit("LOOT_BIND_CONFIRM", 6)
    ui:flushTimers()
    assert(#confirmations == 2 and #hidden == 2)
    ns.IsGamepadUI = isGamepad
end

ui:emit("READY_CHECK", "player")
ui:emit("READY_CHECK", "party1")
assert(#ui.sounds == 0)
cv.Sound_EnableSFX = "0"
ui:emit("READY_CHECK", "party1")
assert(ui.sounds[1][2] == "Master")
combatUnits.party1 = true
ui:emit("RESURRECT_REQUEST", "party1")
assert(resurrected == 0)
combatUnits.party1 = false
ui:emit("RESURRECT_REQUEST", "party1")
assert(resurrected == 1)

ui:emit("CONFIRM_SUMMON")
assert(opened[#opened][2]:find("Westfall", 1, true))
local countdown = tweaks.summon.ticker
combatUnits.player = true
for _ = 1, 12 do countdown.callback() end
assert(not countdown.cancelled and summoned == 0, "a fight: it asks again every second")
combatUnits.player = false
countdown.callback()
assert(countdown.cancelled and summoned == 1 and hidden[#hidden] == "CONFIRM_SUMMON" and not tweaks.summon.pending)
-- out of the starting area, and into a scenario: the player's to answer
do
    local had = env.Enum
    env.Enum = setmetatable({ SummonReason = { Spell = 0, Scenario = 1 } }, { __index = had })
    ui:emit("CONFIRM_SUMMON", 0, true)
    assert(not tweaks.summon.pending)
    ui:emit("CONFIRM_SUMMON", 1, false)
    assert(not tweaks.summon.pending)
    env.Enum = had
end
ui:emit("CONFIRM_SUMMON", 0, false)
tweaks.summon.ticker.callback()
assert(opened[#opened][2] == "Taking the summon to Westfall in 9 s.", "the text counts down: " .. opened[#opened][2])
ns.CancelDialog("FLAREUI_ACCEPT_SUMMON")
assert(not tweaks.summon.pending and summoned == 1)
-- declined on Blizzard's pop-up while it waits for a fight: the wait ends, and a later summon counts anew
ui:emit("CONFIRM_SUMMON")
combatUnits.player = true
for _ = 1, 11 do tweaks.summon.ticker.callback() end
ui:emit("CANCEL_SUMMON")
assert(not tweaks.summon.pending and not tweaks.summon.ticker)
combatUnits.player = false
ui:emit("CONFIRM_SUMMON")
local first = tweaks.summon.ticker
for _ = 1, 5 do first.callback() end
ui:emit("CONFIRM_SUMMON")
assert(first.cancelled and tweaks.summon.ticker ~= first, "a second summon starts its own 10 seconds")
for _ = 1, 9 do tweaks.summon.ticker.callback() end
assert(summoned == 1)
tweaks.summon.ticker.callback()
assert(summoned == 2 and not tweaks.summon.pending)
-- a settings change on the Buyback tab leaves the vendor's buttons alone
local updates, updateInfo = 0, env.MerchantFrame_UpdateMerchantInfo
env.MerchantFrame_UpdateMerchantInfo = function() updates = updates + 1 end
env.MerchantFrame:Show()
env.MerchantFrame.selectedTab = 2
tweaks:Refresh()
assert(updates == 0)
env.MerchantFrame.selectedTab = 1
tweaks:Refresh()
assert(updates == 1)
env.MerchantFrame_UpdateMerchantInfo = updateInfo

bag:UpdateItems()
assert(food.FlareUI_PetFood:IsShown())
db.petFood = false
ui:emit("UNIT_PET", "player")
assert(not food.FlareUI_PetFood:IsShown())
-- Pet Food in Bags asks the game once per item ID; a new pet or a pet level asks again
do
    local asks, eats, cached, canEat = 0, true, false, env.C_PetInfo.CanPetEatItem
    env.C_PetInfo.CanPetEatItem = function() asks = asks + 1; return eats end
    local cItem = env.C_Item
    env.C_Item = { IsItemDataCachedByID = function() return cached end }
    db.petFood = true
    ui:emit("UNIT_PET", "player")
    bag:UpdateItems()
    assert(asks == 1 and food.FlareUI_PetFood:IsShown(), "a yes is kept")
    eats = false
    ui:emit("UNIT_LEVEL", "pet")
    assert(asks == 1, "a pet level only forgets the answers")
    bag:UpdateItems()
    bag:UpdateItems()
    assert(asks == 3 and not food.FlareUI_PetFood:IsShown(), "a no for an item not loaded yet is asked again")
    cached = true
    bag:UpdateItems()
    bag:UpdateItems()
    assert(asks == 4 and not food.FlareUI_PetFood:IsShown(), "a no for a loaded item is kept")
    eats = true
    ui:emit("UNIT_PET", "player")
    assert(asks == 5 and food.FlareUI_PetFood:IsShown(), "a new pet asks again")
    env.C_PetInfo.CanPetEatItem, env.C_Item = canEat, cItem
    env.wipe(ns.Tweaks.petDiet)
end

local scale = tweaks.UIScale
scale.Remember()
ns.db.global.uiScale = "auto"
scale.Apply()
assert(math.abs(env.UIParent:GetScale() - 768 / 1440) < 0.00001 and cv.useUiScale == "1")
scale.AskToKeep()
assert(opened[#opened][1] == "FLAREUI_KEEP_SCALE")
ui:flushTimers()
assert(ns.db.global.uiScale == nil and cv.useUiScale == "0" and cv.uiscale == "0.75")
ns.db.global.uiScale, ns.db.global.uiScaleCustom = "custom", 0.2
assert(scale.Value() == scale.CUSTOM_MIN)
-- at login only the scale on screen: Blizzard's two settings untouched and no backup taken
-- before the game has loaded them
do
    local use, size = cv.useUiScale, cv.uiscale
    ns.db.global.uiScaleBack = nil
    scale.ParentOnly()
    assert(math.abs(env.UIParent:GetScale() - scale.CUSTOM_MIN) < 0.00001, "the picked scale is on screen")
    assert(cv.useUiScale == use and cv.uiscale == size and ns.db.global.uiScaleBack == nil, "no Blizzard setting read or written")
end

db.cameraZoomSpeed, db.cameraMaxZoom, db.hideTips, db.hidePortraitNumbers = nil, nil, false, false
db.hideLootAlerts, db.mapNoFade, db.keyDown = false, false, false
tweaks:Refresh()
assert(cv.mapFade == "1", "the player's own map fade back")
-- the old Fade While Moving switch (tweaks.mapFade) only turned on what the game already does: dropped, and the
-- value it held is given back once
do
    local forced = ns.db.global.forcedCVars
    db.mapFade, forced.mapFade, cv.mapFade = true, "0", "1"
    tweaks.ApplyMapFade()
    assert(cv.mapFade == "0" and forced.mapFade == nil and db.mapFade == nil, "the old switch's held value back")
    -- Leatrix Maps has its own map fade option: the CVar is left to it
    addons.Leatrix_Maps, db.mapNoFade, cv.mapFade = true, true, "1"
    tweaks.ApplyMapFade()
    assert(cv.mapFade == "1" and forced.mapFade == nil, "with Leatrix Maps loaded nothing is written")
    addons.Leatrix_Maps, db.mapNoFade, cv.mapFade = nil, false, "1"
end
assert(cv.cameraZoomSpeed == "20" and cv.cameraDistanceMaxZoomFactor == "1.7" and env.CameraZoomIn(1) == 1)
assert(cv.hideHelptips == "0", "the player's own value back")
assert(cv.showTutorials == "1" and cv.showNPETutorials == "0" and env.PetFrameHealthBar.TextString:GetAlpha() == 1)
assert(not env.LootAlertSystem.shouldIgnoreAlertsFunc("test") and env.LootAlertSystem.shouldIgnoreAlertsFunc("Blizzard ignores it"))
assert(cv.nameplateShowEnemies == "1" and cv.ActionButtonUseKeyDown == "0")
-- Quest automation leaves repeatable quests, manual reward choices and the Shift override alone.
db.autoAcceptQuests, db.autoTurnInQuests, db.skipGossip = true, true, true
-- (the quest and gossip listener runs only while one of its switches is on)
assert(not tweaks.questListener:IsEventRegistered("GOSSIP_SHOW"), "all four off: not listening")
tweaks:Refresh()
assert(tweaks.questListener:IsEventRegistered("GOSSIP_SHOW"), "one on: listening")
env.Enum = { InputDeviceInterfaceType = { Mkb = 0, Gamepad = 1 } }
local repeated, trivial, cost, choices, marks = false, false, 0, 0, false
env.C_QuestLog = {
    IsRepeatableQuest = function(id) return repeated or id == 3 end,
    IsQuestTrivial = function(id) return trivial or id == 4 end,
}
local available, active, options = {
    { questID = 3 }, { questID = 4 }, { questID = 5 },
}, { { questID = 3, isComplete = true }, { questID = 2, isComplete = true } }, {}
local picked = {}
env.C_GossipInfo = {
    GetAvailableQuests = function() return available end,
    GetActiveQuests = function() return active end,
    GetOptions = function() return options end,
    SelectActiveQuest = function(id) picked[#picked + 1] = "active:" .. id end,
    SelectAvailableQuest = function(id) picked[#picked + 1] = "available:" .. id end,
    SelectOption = function(id) picked[#picked + 1] = "option:" .. id end,
}
env.IsInInstance = function() return false end
env.QuestIsFromAdventureMap = function() return false end
env.QuestFlagsPVP = function() return false end
env.QuestGetAutoAccept = function() return false end
env.GetQuestID = function() return 5 end
env.AcceptQuest = function() picked[#picked + 1] = "accepted" end
env.IsQuestCompletable = function() return true end
env.GetQuestMoneyToGet = function() return cost end
env.GetNumQuestItems = function() return marks and 1 or 0 end
env.GetQuestItemLink = function() return "battleground mark" end
env.C_Item = { GetItemInfoInstant = function() return 20558 end }
env.CompleteQuest = function() picked[#picked + 1] = "completed" end
env.GetNumQuestChoices = function() return choices end
env.GetQuestReward = function(choice) picked[#picked + 1] = "reward:" .. choice end
ui:emit("GOSSIP_SHOW")
active = {}
ui:emit("GOSSIP_SHOW")
available, options = {}, { { gossipOptionID = 11, icon = 132057 } }
ui:emit("GOSSIP_SHOW")
ui:emit("GOSSIP_SHOW")
ui:emit("GOSSIP_CLOSED")
ui:emit("GOSSIP_SHOW")
ui.shift = true
ui:emit("QUEST_DETAIL")
ui.shift = false
ui:emit("QUEST_DETAIL", 7)
trivial = true
ui:emit("QUEST_DETAIL")
trivial = false
ui:emit("QUEST_DETAIL")
marks = true
ui:emit("QUEST_PROGRESS")
marks = false
cost = 100
ui:emit("QUEST_PROGRESS")
cost = 0
ui:emit("QUEST_PROGRESS")
choices = 2
ui:emit("QUEST_COMPLETE")
choices = 1
ui:emit("QUEST_COMPLETE")
assert(table.concat(picked, " ") == "active:2 available:5 option:11 option:11 accepted completed reward:1")
-- the quest options follow the Quest Tracker's switch, Skip Gossip follows Quality of Life's
do
    picked = {}
    db.enabled, ns.db.profile.objectivetracker = false, { enabled = true }
    ui:emit("QUEST_DETAIL")
    ui:emit("GOSSIP_CLOSED")
    ui:emit("GOSSIP_SHOW")
    assert(table.concat(picked, " ") == "accepted", "Quality of Life off: quests only")
    db.enabled, ns.db.profile.objectivetracker.enabled = true, false
    ui:emit("QUEST_DETAIL")
    ui:emit("GOSSIP_SHOW")
    assert(table.concat(picked, " ") == "accepted option:11", "tracker off: Skip Gossip only")
    ns.db.profile.objectivetracker.enabled = true
    -- saved on while Quality of Life was off: they did nothing, so they don't start; asked once
    assert(db.questsMoved and db.autoAcceptQuests, "with Quality of Life on they stay")
    db.enabled, db.questsMoved, db.vendorMoved = false, nil, nil
    local vendor = {}
    for _, key in ipairs({ "autoRepair", "sellJunk", "skipLootConfirm", "autoDelete", "deleteJunkWhenFull" }) do
        vendor[key], db[key] = db[key] or false, true
    end
    local started, global = tweaks.accountStarted, ns.db.global
    tweaks.accountStarted, ns.db.global = true, { forcedCVars = {} }
    tweaks:ShouldLoad()
    assert(db.autoAcceptQuests == false and db.autoTurnInQuests == false and db.questsMoved)
    assert(not (db.autoRepair or db.sellJunk or db.skipLootConfirm or db.autoDelete or db.deleteJunkWhenFull) and db.vendorMoved,
        "the vendor options that act by themselves don't start either")
    for key, value in pairs(vendor) do db[key] = value end
    db.autoAcceptQuests = true
    tweaks:ShouldLoad()
    assert(db.autoAcceptQuests, "picked since: kept")
    picked = {}
    ui:emit("QUEST_DETAIL")
    assert(#picked == 1, "one listener, however often it starts: " .. table.concat(picked, " "))
    db.enabled, ns.db.profile.objectivetracker = true, nil
    tweaks.accountStarted, ns.db.global = started, global
end

-- An unchanged source snapshot keeps its original timestamp. A recipient applies changed fields once.
db.enabled, db.syncUI = false, true
-- Wider Vendor sits on Bags & Looting: it works with Quality of Life off
assert(tweaks.WideMerchant.On(), "Wider Vendor without Quality of Life")
local now, filters, channels, bank, guildInvites = 1000, { "SAY" }, { "General", 1 }, true, true
local chatName, chatSize, updated, actionBar = "Main", 14, 0, true
env.Constants = { ChatFrameConstants = { MaxChatWindows = 1 } }
env.Enum.BagSlotFlags = { Ignore = 10 }
env.NUM_BAG_SLOTS = 1
env.GetServerTime = function() return now end
env.GetChatWindowInfo = function() return chatName, chatSize, 1, 1, 1, 0.8, true, false, true, false end
env.GetChatWindowSavedPosition = function() return "BOTTOMLEFT", 12, 24 end
env.GetChatWindowSavedDimensions = function() return 400, 200 end
env.GetChatWindowMessages = function() return unpack(filters) end
env.GetChatWindowChannels = function() return unpack(channels) end
env.SetChatWindowName = function(_, name) chatName = name end
env.SetChatWindowSize = function(_, size) chatSize = size end
env.RemoveChatWindowMessages = function() filters = {} end
env.AddChatWindowMessages = function(_, group) filters[#filters + 1] = group end
env.RemoveChatWindowChannel = function() channels = {} end
env.AddChatWindowChannel = function(_, channel) channels[#channels + 1] = channel end
env.FloatingChatFrame_Update = function() updated = updated + 1 end
env.GetAutoDeclineGuildInvites = function() return guildInvites end
env.SetAutoDeclineGuildInvites = function(value) guildInvites = value end
env.GetActionBarToggles = function() return actionBar, false end
env.SetActionBarToggles = function(value) actionBar = value end
env.ChatTypeInfo = { SAY = { colorNameByClass = true } }
env.GetMessageTypeColor = function() return 0.1, 0.2, 0.3 end
env.SetChatColorNameByClass = function(chatType, value) env.ChatTypeInfo[chatType].colorNameByClass = value end
env.C_Container.GetSortBagsRightToLeft = function() return bank end
env.C_Container.SetSortBagsRightToLeft = function(value) bank = value end
for _, suffix in ipairs({ "InsertItemsLeftToRight", "BankAutosortDisabled", "BackpackSellJunkDisabled", "BackpackAutosortDisabled" }) do
    env.C_Container["Get" .. suffix] = function() return false end
end
local ignored = true
env.C_Container.GetBagSlotFlag = function() return ignored end
env.C_Container.SetBagSlotFlag = function(_, _, value) ignored = value end
local function newTimer(delay, callback)
    return env.C_Timer.NewTicker(delay, callback)
end
env.C_Timer.NewTimer = newTimer
env.EditModeManagerFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.EditModeManagerFrame.layoutInfo = {
    activeLayout = 1, layouts = { { layoutName = "Source Edit Mode", layoutType = 0 }, { layoutName = "Modern", layoutType = 0 } },
}
function env.EditModeManagerFrame:GetActiveLayoutInfo() return self.layoutInfo.layouts[self.layoutInfo.activeLayout] end
cv.autoLootDefault = "1"
tweaks:MakeSyncSource()
local store = ns.db.global.uiSync
local initial = store.snapshot
assert(initial.savedAt == 1000 and initial.cvars.autoLootDefault == "1")
assert(tweaks:IsSyncSource() and tweaks:GetSyncSourceLabel() == "Marin Reed")
tweaks:MakeSyncSource()
assert(store.snapshot == initial, "An identical snapshot does not request another sync")
cv.autoLootDefault, now, chatSize = "0", 1001, 15
ui:emit("ADDON_LOADED", "AnotherAddon")
tweaks:MakeSyncSource()
assert(store.snapshot ~= initial and store.snapshot.savedAt == 1001 and store.snapshot.cvars.autoLootDefault == "0")
assert(store.snapshot.stamps == nil and store.snapshot.cvarStamps == nil, "no per-part stamps are saved")

guid, cv.autoLootDefault, chatName, chatSize = "Player-Other", "1", "Old", 11
filters, channels, bank, ignored, guildInvites, actionBar = { "YELL" }, { "Trade" }, false, false, false, false
env.ChatTypeInfo.SAY.colorNameByClass = false
env.EditModeManagerFrame.layoutInfo.activeLayout = 2
assert(tweaks:ShouldLoad() and not tweaks:IsSyncSource())
ui:flushTimers()
-- nothing copies on its own: the first login asks once
assert(opened[#opened][1] == "FLAREUI_SYNC_ASK" and opened[#opened][2] == "Marin Reed")
assert(cv.autoLootDefault == "1" and chatName == "Old", "nothing copied before the answer")
ns.Dialogs.FLAREUI_SYNC_ASK.OnAccept()
assert(ns.CharDB().syncAsked and texts[#texts]:find("Copy Now", 1, true), "chat says where later copies come from")
assert(ns.CharDB().syncApplied == 1001 and chatName == "Main" and chatSize == 15 and cv.autoLootDefault == "0")
assert(ignored and bank and guildInvites and env.ChatTypeInfo.SAY.colorNameByClass)
assert(filters[1] == "SAY" and channels[1] == "General")
ui:flushTimers()
assert(actionBar and updated == 1 and opened[#opened][1] == "FLAREUI_SYNC_RELOAD")
-- the next login: no question and no copy, whatever changed; Copy Now copies all of it
do
    cv.autoLootDefault = "1"
    local asked = #opened
    tweaks.accountStarted = nil
    tweaks:ShouldLoad()
    ui:flushTimers()
    assert(#opened == asked and cv.autoLootDefault == "1", "asked once only, never copied on its own")
    assert(tweaks:CanCopySync())
    tweaks:CopySyncNow()
    assert(cv.autoLootDefault == "0", "Copy Now copies everything")
    ui:flushTimers()
end

-- what doesn't ask the other characters to reload: a setting new to the list, channels in
-- another order, a channel this one can't join, a switch flipped while playing
do
    local same = { source = store.source }
    local old = { savedAt = 5, sourceGuid = store.source.guid, cvars = { a = "1" },
        chat = { { name = "Main", messages = { "SAY", "YELL" }, channels = { "General", 1, "Trade", 2 } } } }
    local reordered = { cvars = { a = "1" },
        chat = { { name = "Main", messages = { "YELL", "SAY" }, channels = { "Trade", 7, "General", 1 } } } }
    tweaks.SaveSyncSnapshot(same, old, reordered)
    assert(same.snapshot == nil, "the same channels in another order are no change")
    local new = { cvars = { a = "1", b = "1" }, chat = reordered.chat }
    tweaks.SaveSyncSnapshot(same, old, new)
    assert(same.snapshot == new and new.savedAt > 5, "a setting new to the list is saved")
    local third = { cvars = { a = "2", b = "1" }, chat = new.chat }
    tweaks.SaveSyncSnapshot(same, new, third)
    assert(same.snapshot == third and third.savedAt > new.savedAt)
    local fourth = { cvars = { a = "2", b = "1" }, chat = new.chat }
    tweaks.SaveSyncSnapshot(same, third, fourth)
    assert(same.snapshot == third, "nothing changed: nothing saved")
    assert(tweaks.SYNC_NO_RELOAD.nameplateShowEnemies)
    local isGamepad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    assert(tweaks.GamepadOwns("SoftTargetEnemy") and tweaks.GamepadOwns("TargetAutoLock") and not tweaks.GamepadOwns("autoLootDefault"))
    ns.IsGamepadUI = isGamepad
    assert(not tweaks.GamepadOwns("SoftTargetEnemy"))
    -- another character: the channel isn't one it can have
    local add = env.AddChatWindowChannel
    env.AddChatWindowChannel = function() end
    env.RemoveChatWindowChannel = function() end
    guid, filters, channels = "Player-Third", { "SAY" }, { "Trade" }
    cv.autoLootDefault, env.EditModeManagerFrame.layoutInfo.activeLayout = "0", 1
    tweaks.accountStarted = nil
    tweaks:ShouldLoad()
    ui:flushTimers()
    assert(opened[#opened][1] == "FLAREUI_SYNC_ASK")
    local asked = #opened
    ns.Dialogs.FLAREUI_SYNC_ASK.OnAccept()
    ui:flushTimers()
    assert(ns.CharDB().syncApplied == 1001 and #opened == asked, "no reload asked for what can't change")
    env.AddChatWindowChannel = add
    env.RemoveChatWindowChannel = function() channels = {} end
    channels, filters = { "General" }, { "SAY" }
end

-- the Gamepad UI: synced settings and chat windows wait for the reload it asks for (11-23: applied live they
-- run Blizzard's controller code in FlareUI's name)
do
    local isGamepad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    local dockUpdates = 0
    env.FCF_DockUpdate = function() dockUpdates = dockUpdates + 1 end
    guid, cv.autoLootDefault, chatName, chatSize = "Player-Pad", "1", "Old", 11
    tweaks.accountStarted = nil
    assert(tweaks:ShouldLoad())
    ui:flushTimers()
    local asked = #opened
    ns.Dialogs.FLAREUI_SYNC_ASK.OnAccept()
    ui:flushTimers()
    assert(ns.CharDB().syncApplied == 1001 and cv.autoLootDefault == "1" and dockUpdates == 0)
    assert(#opened > asked and opened[#opened][1] == "FLAREUI_SYNC_RELOAD")
    ui:emit("PLAYER_LOGOUT")
    assert(cv.autoLootDefault == "0", "set as the session ends")
    ns.IsGamepadUI = isGamepad
end

-- Not Now is an answer too: never asked again, nothing copied; a character that took syncs
-- before is told once that copies are by hand now, and isn't asked
do
    guid, cv.autoLootDefault = "Player-Declines", "1"
    tweaks.accountStarted = nil
    tweaks:ShouldLoad()
    ui:flushTimers()
    assert(opened[#opened][1] == "FLAREUI_SYNC_ASK")
    ns.Dialogs.FLAREUI_SYNC_ASK.OnCancel()
    assert(ns.CharDB().syncAsked and cv.autoLootDefault == "1" and texts[#texts]:find("Copy Now", 1, true))
    local asked = #opened
    tweaks.accountStarted = nil
    tweaks:ShouldLoad()
    ui:flushTimers()
    assert(#opened == asked, "Not Now: never asked again")

    guid = "Player-Old"
    ns.CharDB().syncApplied = 900
    tweaks.accountStarted = nil
    tweaks:ShouldLoad()
    ui:flushTimers()
    assert(#opened == asked and ns.CharDB().syncAsked and cv.autoLootDefault == "1", "an old syncing character isn't asked")
    assert(texts[#texts]:find("no longer copies on its own", 1, true))
    -- the source itself has nothing to copy
    guid = store.source.guid
    assert(not tweaks:CanCopySync())
end

-- /way yields to TomTom and to Polestar when Polestar owns /way (answerTomTom enabled or slash claimed)
do
    local prevTomTom, prevPolestar = addons.TomTom, addons.Polestar
    db.way = true

    addons.TomTom, addons.Polestar = false, false
    env.PolestarDB, env.SLASH_POLESTARWAY1 = nil, nil
    env.SLASH_FLAREWAY1, env.SlashCmdList.FLAREWAY = nil, nil
    assert(not tweaks:TomTomOwnsWay(), "FlareUI can own /way without TomTom or Polestar")
    tweaks.InitWay()
    assert(env.SLASH_FLAREWAY1 == "/way" and type(env.SlashCmdList.FLAREWAY) == "function", "InitWay registers /way when uncontested")

    -- Polestar installed with default settings (nav.answerTomTom off): FlareUI keeps /way
    addons.TomTom, addons.Polestar = false, true
    env.PolestarDB = { settings = { nav = { answerTomTom = false } } }
    env.SLASH_POLESTARWAY1 = nil
    env.SLASH_FLAREWAY1, env.SlashCmdList.FLAREWAY = nil, nil
    assert(not tweaks:TomTomOwnsWay(), "Polestar with answerTomTom off does not own /way")
    tweaks.InitWay()
    assert(env.SLASH_FLAREWAY1 == "/way" and type(env.SlashCmdList.FLAREWAY) == "function", "InitWay registers /way while Polestar answerTomTom is off")

    -- Polestar with nav.answerTomTom enabled (before Polestar's PLAYER_LOGIN claims the slash): FlareUI yields
    env.PolestarDB = { settings = { nav = { answerTomTom = true } } }
    env.SLASH_FLAREWAY1, env.SlashCmdList.FLAREWAY = nil, nil
    assert(tweaks:TomTomOwnsWay(), "Polestar with answerTomTom on keeps /way")
    tweaks.InitWay()
    assert(not env.SLASH_FLAREWAY1 and not env.SlashCmdList.FLAREWAY, "InitWay must not register /way while Polestar answerTomTom is on")

    -- Polestar already claimed SLASH_POLESTARWAY1 (e.g. enabled mid-session): FlareUI yields even without DB key
    env.PolestarDB = nil
    env.SLASH_POLESTARWAY1 = "/way"
    env.SLASH_FLAREWAY1, env.SlashCmdList.FLAREWAY = nil, nil
    assert(tweaks:TomTomOwnsWay(), "Polestar with SLASH_POLESTARWAY1 set keeps /way")
    tweaks.InitWay()
    assert(not env.SLASH_FLAREWAY1 and not env.SlashCmdList.FLAREWAY, "InitWay must not register /way once SLASH_POLESTARWAY1 is set")

    addons.TomTom, addons.Polestar = true, false
    env.PolestarDB, env.SLASH_POLESTARWAY1 = nil, nil
    env.SLASH_FLAREWAY1, env.SlashCmdList.FLAREWAY = nil, nil
    assert(tweaks:TomTomOwnsWay(), "TomTom keeps /way")
    tweaks.InitWay()
    assert(not env.SLASH_FLAREWAY1 and not env.SlashCmdList.FLAREWAY, "InitWay must not register /way while TomTom is loaded")

    addons.TomTom, addons.Polestar = prevTomTom, prevPolestar
    env.PolestarDB, env.SLASH_POLESTARWAY1 = nil, nil
    db.way = nil
end

-- another addon that registered /way before us keeps it
do
    env.SlashCmdList.OTHERWAY, env.SLASH_OTHERWAY1, env.SLASH_OTHERWAY2 = function() end, "/waypoint", "/WAY"
    assert(tweaks:TomTomOwnsWay(), "another addon's /way is left alone")
    env.SlashCmdList.OTHERWAY, env.SLASH_OTHERWAY1, env.SLASH_OTHERWAY2 = nil, nil, nil
    assert(not tweaks:TomTomOwnsWay())
end

-- (12-18 audit S10) each helper listens only while its option is on; a settings change turns it on or off
do
    -- (the last one that lists the event: Alert Sounds comes first and shares some)
    local function Listener(event)
        local found
        for _, entry in ipairs(tweaks.listeners) do
            for _, e in ipairs(entry.events) do
                if (type(e) == "table" and e[1] or e) == event then found = entry.frame end
            end
        end
        return found
    end
    local cases = { alertSounds = "READY_CHECK", acceptRes = "RESURRECT_REQUEST", skipLootConfirm = "LOOT_BIND_CONFIRM",
        acceptSummon = "CONFIRM_SUMMON", petFood = "UNIT_PET" }
    local saved = {}
    for key, event in pairs(cases) do
        saved[key] = db[key]
        db[key] = false
        tweaks:Refresh()
        assert(not Listener(event):IsEventRegistered(event), key .. " off: " .. event .. " not listened to")
        db[key] = true
        tweaks:Refresh()
        assert(Listener(event):IsEventRegistered(event), key .. " on: " .. event .. " listened to")
    end
    -- a settings row changing (with Quality of Life off too) re-checks them
    local settings, watched = ns.Settings, nil
    ns.Settings = { On = function(_, event, callback) if event == "RowChanged" then watched = callback end end }
    tweaks.settingsWatched = nil
    tweaks.WatchSettings()
    db.alertSounds = false
    watched()
    assert(not Listener("READY_CHECK"):IsEventRegistered("READY_CHECK"), "a row change turns the listener off")
    ns.Settings = settings
    for key in pairs(cases) do db[key] = saved[key] end
    tweaks:Refresh()
end

-- Accept Invites: friends and guild members only, and never one that asks for a role or costs your queue
do
    local was = { env.IsInGroup, env.C_FriendList, env.C_BattleNet, env.IsGuildMember, env.AcceptGroup, env.C_LFGList, env.WillAcceptInviteRemoveQueues, db.acceptInvites }
    local grouped, listed, queued, taken = false, false, false, 0
    env.IsInGroup = function() return grouped end
    env.C_FriendList = { IsFriend = function(guid) return guid == "friend" end }
    env.C_BattleNet = { GetGameAccountInfoByGUID = function(guid) return guid == "bnet" and {} or nil end }
    env.IsGuildMember = function(guid) return guid == "guild" end
    env.AcceptGroup = function() taken = taken + 1 end
    env.C_LFGList = { HasActiveEntryInfo = function() return listed end }
    env.WillAcceptInviteRemoveQueues = function() return queued end
    local function Invite(guid, tank)
        local before = taken
        ui:emit("PARTY_INVITE_REQUEST", "Juniper", tank or false, false, false, true, false, false, guid, false)
        return taken > before
    end
    db.acceptInvites = "none"
    tweaks:Refresh()
    assert(not Invite("friend"), "off by default")
    db.acceptInvites = "friends"
    tweaks:Refresh()
    assert(Invite("friend") and Invite("bnet") and not Invite("guild") and not Invite("stranger"))
    db.acceptInvites = "friends,guild"
    assert(Invite("guild") and not Invite("stranger") and not Invite(nil))
    assert(not Invite("friend", true), "a role to choose: yours")
    queued = true
    assert(not Invite("friend"), "it would end the queue")
    queued, listed = false, true
    assert(not Invite("friend"), "listed in the Group Finder")
    listed = false
    -- the pop-up closes once you're in the group, not before (closing it declines)
    assert(Invite("friend"))
    local count = #hidden
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(#hidden == count, "not in yet")
    grouped = true
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(hidden[#hidden] == "PARTY_INVITE" and #hidden == count + 1)
    ui:emit("GROUP_ROSTER_UPDATE")
    assert(#hidden == count + 1 and not Invite("friend"), "in a group already")
    env.IsInGroup, env.C_FriendList, env.C_BattleNet, env.IsGuildMember = was[1], was[2], was[3], was[4]
    env.AcceptGroup, env.C_LFGList, env.WillAcceptInviteRemoveQueues, db.acceptInvites = was[5], was[6], was[7], was[8]
    tweaks:Refresh()
end

-- (P7) Accept Summons switched on (or a /reload) while a summon waits: its countdown starts at once
do
    tweaks.summon.ticker = nil
    ns.CancelDialog("FLAREUI_ACCEPT_SUMMON")
    db.acceptSummon = false
    tweaks:Refresh()
    tweaks.summon.pending = nil
    summonTime = 30
    env.C_SummonInfo.GetSummonReason = function() return 0 end
    env.C_SummonInfo.IsSummonSkippingStartExperience = function() return false end
    db.acceptSummon = true
    tweaks:Refresh()
    assert(tweaks.summon.pending and opened[#opened][1] == "FLAREUI_ACCEPT_SUMMON", "a waiting summon is picked up")
    ns.CancelDialog("FLAREUI_ACCEPT_SUMMON")
    assert(not tweaks.summon.pending)
end

-- (S9) Repair with Guild Funds asks the guild even when its daily limit is short, as Blizzard's button does:
-- the guild pays its share and your gold the rest
do
    local repairAll, withdraw = env.RepairAllItems, env.GetGuildBankWithdrawMoney
    local guildCalls = 0
    env.RepairAllItems = function(fromGuild)
        if fromGuild then
            guildCalls = guildCalls + 1
            repair = repair - math.min(repair, 10)   -- (the server took the 10 the limit allows)
        else
            money, repair = money - repair, 0
        end
    end
    env.GetGuildBankWithdrawMoney = function() return 10 end
    db.repairGuild, junk, repair, money = true, 0, 25, 100
    ui:emit("MERCHANT_SHOW")
    assert(guildCalls == 1, "the guild is asked first")
    ui:flushTimers()
    assert(repair == 0 and money == 85, "the rest from your gold")
    local said = table.concat(texts, "\n")
    assert(said:find("Repaired for 10 |Tcoin|t from guild funds.", 1, true) and said:find("Repaired for 15 |Tcoin|t.", 1, true), said)
    -- a limit used up today: straight to your gold
    env.GetGuildBankWithdrawMoney = function() return 0 end
    repair, guildCalls = 20, 0
    ui:emit("MERCHANT_SHOW")
    ui:flushTimers()
    assert(guildCalls == 0 and repair == 0 and money == 65)
    env.RepairAllItems, env.GetGuildBankWithdrawMoney, db.repairGuild = repairAll, withdraw, false
end

-- (S2) /uierrorson gives the errors back to Blizzard's frame: they are taken off it again
do
    env.UIErrorsFrame:RegisterEvent("UI_ERROR_MESSAGE")
    assert(not env.UIErrorsFrame:IsEventRegistered("UI_ERROR_MESSAGE"), "kept hidden after /uierrorson")
end

-- (P9) Auto-type Delete leaves the word to you for an item that can still be refunded
do
    local box = { text = "" }
    function box:SetText(text) self.text = text end
    function box:ClearFocus() end
    env.StaticPopup_FindVisible = function() return { GetEditBox = function() return box end } end
    env.DELETE_ITEM_CONFIRM_STRING = "DELETE"
    local refundable = true
    env.C_Cursor = { GetCursorItem = function() return { IsValid = function() return true end } end }
    env.C_Item.CanBeRefunded = function() return refundable end
    db.autoDelete = true
    env.StaticPopup_Show("DELETE_GOOD_ITEM")
    assert(box.text == "" and texts[#texts]:find("refunded", 1, true), "refundable: not filled, and said why")
    refundable = false
    env.StaticPopup_Show("DELETE_GOOD_ITEM")
    assert(box.text == "DELETE")
    db.autoDelete, env.C_Cursor, env.C_Item.CanBeRefunded = nil, nil, nil
end

-- (12-18 audit, quests) the quest log's own "ready" counts; a special option holds quests back; a turn-in that
-- takes currency, crafting materials or account items waits; an unloaded offer is decided when its data comes;
-- a field-completed quest opens its turn-in; the flight map opens once per talk
do
    picked = {}
    local wasEnabled = db.enabled
    db.enabled = true
    db.autoAcceptQuests, db.autoTurnInQuests, db.skipGossip, db.taxiMap = true, true, false, false
    tweaks:Refresh()
    local ready = {}
    env.C_QuestLog.ReadyForTurnIn = function(id) return ready[id] == true end
    active, available, options = { { questID = 8, isComplete = false } }, {}, {}
    ui:emit("GOSSIP_SHOW")
    assert(#picked == 0, "not complete and not ready")
    ready[8] = true
    ui:emit("GOSSIP_SHOW")
    assert(picked[1] == "active:8", "the quest log says it is ready")
    -- a coloured or "<...>" option: quests are left to the player
    picked, options = {}, { { gossipOptionID = 3, name = "<Skip the story.>" } }
    active = { { questID = 8, isComplete = true } }
    ui:emit("GOSSIP_SHOW")
    assert(#picked == 0, "a skip-ahead option holds quests back")
    options = { { gossipOptionID = 3, name = "|cFF0008E8Darkmoon quest|r" } }
    ui:emit("GOSSIP_SHOW")
    assert(picked[1] == "active:8", "purple lines are plain quests")
    active, options = {}, {}
    -- turn-ins that take something worth keeping
    picked = {}
    local currencies, bindType, reagent = 1, 0, false
    env.GetNumQuestCurrencies = function() return currencies end
    env.C_Item.GetItemInfo = function() return nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, bindType, 0, nil, reagent end
    env.C_Item.GetItemInfoInstant = function() return 2589 end   -- (linen cloth)
    marks = true   -- (one required item)
    ui:emit("QUEST_PROGRESS")
    currencies = 0
    reagent = true
    ui:emit("QUEST_PROGRESS")
    reagent, bindType = false, 7
    ui:emit("QUEST_PROGRESS")
    assert(#picked == 0, "currency, materials and account items wait for the player")
    bindType = 1
    ui:emit("QUEST_PROGRESS")
    assert(picked[1] == "completed", "a plain item is handed in")
    marks, env.GetNumQuestCurrencies = false, nil
    -- an offer whose data hasn't arrived: asked for, decided when it comes
    picked = {}
    local loaded, requested = false, nil
    env.C_QuestLog.GetQuestDifficultyLevel = function() return loaded and 12 or 0 end
    env.C_QuestLog.RequestLoadQuestByID = function(id) requested = id end
    ui:emit("QUEST_DETAIL")
    assert(#picked == 0 and requested == 5, "unknown quest: asked for first")
    loaded = true
    ui:emit("QUEST_DATA_LOAD_RESULT", 5, true)
    assert(picked[1] == "accepted", "decided once the data came")
    -- a daily said so on its own page
    picked = {}
    env.QuestIsDaily = function() return true end
    ui:emit("QUEST_DETAIL")
    assert(#picked == 0, "a daily is left alone")
    env.QuestIsDaily, env.C_QuestLog.RequestLoadQuestByID = nil, nil
    -- a quest completed in the field
    local shown
    env.ShowQuestComplete = function(id) shown = id end
    env.C_QuestLog.GetLogIndexForQuestID = function() return 1 end
    env.C_QuestLog.GetInfo = function() return { isAutoComplete = true, frequency = 0 } end
    ui:emit("QUEST_AUTOCOMPLETE", 9)
    assert(shown == 9, "its turn-in opens")
    -- Open Flight Map at Once: once per talk, an option you can pick, not in a fight
    db.autoAcceptQuests, db.autoTurnInQuests, db.taxiMap = false, false, true
    tweaks:Refresh()
    picked, options = {}, { { gossipOptionID = 12, icon = 132057 } }
    ui:emit("GOSSIP_CLOSED")
    ui:emit("GOSSIP_SHOW")
    ui:emit("GOSSIP_SHOW")
    assert(table.concat(picked, " ") == "option:12", "once per talk")
    ui:emit("GOSSIP_CLOSED")
    combatUnits.player = true
    ui:emit("GOSSIP_SHOW")
    combatUnits.player = false
    assert(#picked == 1, "not in a fight")
    env.Enum.GossipOptionStatus = { Available = 0, Unavailable = 1 }
    options[1].status = 1
    ui:emit("GOSSIP_SHOW")
    assert(#picked == 1, "not an option the game greys")
    env.Enum.GossipOptionStatus, options = nil, {}
    db.taxiMap = false
    tweaks:Refresh()
    assert(not tweaks.questListener:IsEventRegistered("GOSSIP_SHOW"), "all four off again: not listening")
    db.enabled = wasEnabled
end

-- Cast on Key Press: never written in a fight (a login or reload in combat), only once it ends
do
    local was, wasForced, set, writes = db.keyDown, tweaks.ForcedCVars("keyDown").keyDown, env.SetCVar, 0
    env.SetCVar = function(...) writes = writes + 1 return set(...) end
    tweaks.ForcedCVars("keyDown").keyDown = nil
    cv.ActionButtonUseKeyDown, db.keyDown, ui.combat = "0", true, true
    tweaks.ApplyKeyDown()
    assert(writes == 0 and cv.ActionButtonUseKeyDown == "0", "not in the fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(writes == 1 and cv.ActionButtonUseKeyDown == "1", "after it")
    tweaks.ApplyKeyDown()
    assert(writes == 1, "already on: nothing written")
    db.keyDown = false
    tweaks.ApplyKeyDown()
    assert(cv.ActionButtonUseKeyDown == "0", "the player's own value back")
    env.SetCVar, db.keyDown, tweaks.ForcedCVars("keyDown").keyDown = set, was, wasForced
end

print("PASS: Quality of Life vendor, quests, sync, loot, visibility and CVar behavior")
