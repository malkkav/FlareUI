local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
local function noop() end
Widget.GetRect = function(self) return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end

local le = { SettingType = { Slider = "slider", Dropdown = "dropdown" }, callbacks = {} }
function le:GetActiveLayoutName() return self.layout or "Modern" end
function le:AddFrame(holder, onMove) self.holder, self.onMove = holder, onMove end
function le:AddFrameSettings(_, settings)
    if type(settings) == "function" then settings = settings(nil) end -- builders, as the library builds them
    self.settings = settings
end
function le:RegisterCallback(event, callback) self.callbacks[event] = callback end
env.LibStub = function(name)
    if name == "FlareEditMode" then return le end
    assert(name == "LibSharedMedia-3.0")
    return {
        IsValid = function(_, _, name) return name == "Test border" end,
        Fetch = function(_, kind, name) return kind .. "/" .. name end,
    }
end
local pad, instance, taxi, fight = false, "none", false, false
env.IsInInstance = function() return instance ~= "none", instance end
env.UnitAffectingCombat = function() return fight end
env.UnitOnTaxi = function() return taxi end
env.IsCursorVisible = function() return true end
env.IsInGroup = function() return true end
env.UnitExists = function() return false end
env.UnitLevel = function() return 35 end
env.GetQuestDifficultyColor = function(level)
    return level > 20 and env.CreateColor(1, 0.2, 0, 1) or env.CreateColor(0.3, 1, 0.2, 1)
end
env.HaveQuestData = function() return false end
env.GetRealZoneText = function() return "Westfall" end
env.GetZoneText = function() return "Westfall" end
env.GetSubZoneText = function() return "Moonbrook" end
env.GetQuestLogSpecialItemInfo = noop
env.GetQuestLogCompletionText = function() return "" end
env.GetQuestProgressBarPercent = function() return 75 end
env.GetQuestLink = function(id) return "|Hquest:" .. id .. "|h[Quest]|h" end
env.GetCurrentKeyBoardFocus = noop
env.C_Texture = { GetAtlasInfo = noop }
env.Enum = {
    QuestTag = { Group = 1, Dungeon = 2, Raid = 3, Raid10 = 4, Raid25 = 5, PvP = 6, Heroic = 7 },
    QuestFrequency = { Daily = 1, Weekly = 2 },
    CraftingReagentType = { Basic = 1 },
}
env.ELITE, env.COMPLETE = "Elite", "Complete"
env.GREEN_FONT_COLOR = env.CreateColor(0, 1, 0, 1)
env.canaccessvalue = function() return true end
env.canaccessallvalues = env.canaccessvalue
local money = 50
env.GetMoney = function() return money end
env.GetMoneyString = function(amount) return amount .. "c" end

local log = {
    { isHeader = true, title = "Elwynn Forest" },
    { questID = 11, title = "Guard Supplies", level = 14, frequency = 1 },
    { questID = 12, title = "Deliver the Note", level = 13 },
    { isHeader = true, title = "Westfall" },
    { questID = 21, title = "Patrol Moonbrook", level = 22, suggestedGroup = 3 },
    { questID = 22, title = "Collect the Oats", difficultyLevel = 19 },
    { questID = 23, title = "Local Untracked", level = 8 },
    { questID = 24, title = "Hidden Task", level = 8, isHidden = true, isTask = true },
}
local watched = { [11] = true, [12] = true, [21] = true, [22] = true }
local done, failed = { [22] = true }, { [12] = true }
local distances = { [11] = 80, [12] = 100, [21] = 30, [22] = 10, [23] = 5 }
local progress = { { text = "Clean up the camp", type = "progressbar", numFulfilled = 3, numRequired = 4 },
    { text = "Scout returned", finished = true } }
local objectives = { [11] = { { text = "1/4 Crates", numFulfilled = 1, numRequired = 4 } }, [21] = progress }
local questTimes, focused = { { questID = 11, questTimer = 75 } }, 21
local watchChanges, focusChanges = {}, {}
env.C_QuestLog = {
    GetNumQuestLogEntries = function() return #log end,
    GetMaxNumQuestsCanAccept = function() return 25 end,
    GetInfo = function(index)
        local result = {}
        for key, value in pairs(log[index]) do result[key] = value end
        return result
    end,
    GetTitleForQuestID = function(id)
        for _, quest in ipairs(log) do if quest.questID == id then return quest.title end end
    end,
    GetLogIndexForQuestID = function(id)
        for index, quest in ipairs(log) do if quest.questID == id then return index end end
    end,
    GetQuestWatchType = function(id) if watched[id] then return 1 end end,
    AddQuestWatch = function(id) watched[id] = true; watchChanges[#watchChanges + 1] = id end,
    RemoveQuestWatch = function(id) watched[id] = nil; watchChanges[#watchChanges + 1] = -id end,
    IsOnMap = function(id) return id >= 20 end,
    GetDistanceSqToQuest = function(id) return distances[id], true end,
    IsComplete = function(id) return done[id] or false end,
    IsFailed = function(id) return failed[id] or false end,
    GetQuestObjectives = function(id) return objectives[id] end,
    GetQuestTimers = function() return questTimes end,
    GetTimeAllowed = function() return 100 end,
    GetQuestTagInfo = function(id) if id == 11 then return { tagID = 1, tagName = "Elite" } end end,
    GetNextWaypointText = function(id) return id == 21 and "Investigate the inn" or "" end,
    GetRequiredMoney = function(id) return id == 21 and 100 or 0 end,
    IsPushableQuest = function(id) return id == 21 end,
}
env.C_SuperTrack = {
    GetSuperTrackedQuestID = function() return focused end,
    SetSuperTrackedQuestID = function(id) focused = id; focusChanges[#focusChanges + 1] = id end,
}
local allowUntrack, shared, abandoned, chatLink, chatActive = true
env.QuestUtil = {
    CanRemoveQuestWatch = function() return allowUntrack end,
    ShareQuest = function(id) shared = id end,
}
env.QuestMapQuestOptions_AbandonQuest = function(id) abandoned = id end
env.ChatFrameUtil = {
    GetActiveWindow = function() return chatActive end,
    InsertLink = function(link) chatLink = link; return true end,
}

local recipeTracked, openedRecipe = true, nil
env.C_TradeSkillUI = {
    GetRecipesTracked = function() return recipeTracked and { 101 } or {} end,
    GetRecipeSchematic = function()
        return { name = "Linen Boots", reagentSlotSchematics = {
            { reagentType = 1, quantityRequired = 3, reagents = { { itemID = 2589 } } },
            { reagentType = 2, quantityRequired = 7, reagents = { { itemID = 144 } } },
        } }
    end,
    SetRecipeTracked = function(id, track, recraft)
        assert(id == 101 and not track and not recraft)
        recipeTracked = track
    end,
    OpenRecipe = function(id) openedRecipe = id end,
}
env.C_Item = {
    GetItemCount = function(id) assert(id == 2589); return 2 end,
    GetItemNameByID = function(id) assert(id == 2589); return "Linen Cloth" end,
}

local menu, dialog
env.MenuUtil = {
    CreateContextMenu = function(owner, draw)
        menu = { owner = owner }
        local root = {
            SetTag = function(_, tag) menu.tag = tag end,
            CreateTitle = function(_, title) menu.title = title end,
            CreateDivider = noop,
            CreateButton = function(_, label, callback)
                local button = { run = callback, enabled = true }
                function button:SetEnabled(enabled) self.enabled = enabled end
                menu[label] = button
                return button
            end,
        }
        draw(owner, root)
    end,
}

local char, tweaks = {}, {}
local db = {
    enabled = true, frameStyle = "custom", zoneHeaders = true, zoneFirst = true, showUntracked = true,
    showTags = true, colorNames = true, completedLast = true, focusButtons = true, autoButtons = true,
    hideFinished = true, showRecipes = true, maxHeight = 100, collapseCompleted = true,
    autoMinimize = { dungeon = "minimize", taxi = "minimize", combat = "minimize" },
}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    -- (the header icons,: Core.lua ns.BronzeIcon)
    BronzeIcon = {
        Apply = function(icon, path) icon:SetTexture(path); icon.FlareUI_Light = icon.FlareUI_Light or icon:GetParent():CreateTexture() end,
        Paint = function(icon) icon.bronzePainted = true end,
    },
    modules = {},   -- (the "!" and "?" need no Quality of Life)
    db = { profile = { objectivetracker = db, tweaks = tweaks } },
    PALETTE = { bronze4 = { 0.7, 0.4, 0.2 }, bronze5 = { 0.8, 0.6, 0.3 } },
    BORDER_COLOR = env.CreateColor(0.7, 0.4, 0.2, 1),
    CharDB = function() return char end,
    IsGamepadUI = function() return pad end,
    SoftColor = function(r, g, b) return (r + 0.5) / 2, (g + 0.5) / 2, (b + 0.5) / 2 end,
    LayoutHome = function(layouts, key)
        layouts[key] = layouts[key] or {}
        return layouts[key]
    end,
    EditSections = function()
        local settings = {}
        return function(_, entries) for _, entry in ipairs(entries) do settings[#settings + 1] = entry end end, settings
    end,
    GetFontPath = function(name) return "Fonts/" .. name end,
    SetFont = function(widget, ...) widget:SetFont(...) end,
    GetWantedFont = function(widget) return widget:GetFont() end,
    ApplyShadow = noop,
    PixelSize = function() return 1 end,
    BorderEdgeSize = function(_, size) return size end,
    OwnGameTooltip = function(owner, anchor)
        env.GameTooltip.lines = nil
        env.GameTooltip:SetOwner(owner, anchor)
    end,
    ShowDialog = function(key, _, data) dialog = { key, data } end,
}
ui:load("Modules/ObjectiveTracker.lua", ns)
local ot = ns.ObjectiveTracker
env.ObjectiveTrackerFrame = env.CreateFrame("Frame", nil, env.UIParent)
assert(ot:ShouldLoad())
ot:Init()
local holder = env.FlareUI_ObjectiveTracker
local header = ui:find(function(w) return w:GetParent() == holder and w.zone and w.title end)
local scroll = ui:find(function(w) return w:GetParent() == holder and w:IsObjectType("ScrollFrame") end)
assert(ot:GetFrame() == holder and holder:IsShown())

local function lineContains(text)
    return ui:find(function(w)
        return w:GetParent() == scroll:GetScrollChild() and w:IsShown()
            and w.text and w.text:GetText():find(text, 1, true)
    end)
end
local function event(name, ...)
    ui:emit(name, ...)
    ui:flushTimers()
end
local function click(text, button)
    assert(lineContains(text), text):Click(button)
    ui:flushTimers()
end

assert(header.title:GetText():find("5/25", 1, true))
assert(lineContains("Westfall").ftY > lineContains("Elwynn Forest").ftY, "current zone sorts first")
assert(lineContains("Patrol Moonbrook").ftY > lineContains("Collect the Oats").ftY, "completed quests sort last in their zone")
assert(lineContains("Local Untracked").text:GetAlpha() == ot.C.UNTRACKED_ALPHA)
assert(not lineContains("Hidden Task") and not lineContains("Scout returned"))
assert(lineContains("[14+ !]") and lineContains("[22 g3]"))
assert(lineContains("(Complete)") and not lineContains("Ready to turn in"))
assert(lineContains("Clean up the camp (75%)") and lineContains("Investigate the inn"))
assert(lineContains("50c / 100c") and lineContains("2/3 Linen Cloth"))
assert(holder.ScrollThumb:IsShown())
-- a click on a quest opens the world map on that quest's zone, and Blizzard points the quest
-- system there (C_QuestLog.SetMapForQuestPOIs): IsOnMap then answers for that zone. The list must not
-- jump to it, and Current Zone Only must not drop the quests of the zone you are in.
do
    local isOnMap, poiMap = env.C_QuestLog.IsOnMap, 1436   -- Westfall
    env.C_Map = { GetBestMapForUnit = function() return 1436 end }
    env.C_QuestLog.GetMapForQuestPOIs = function() return poiMap end
    log[4].title = "Defias Brotherhood"   -- a heading that is no zone name: IsOnMap decides
    event("QUEST_LOG_UPDATE")
    local function westFirst() return lineContains("Defias Brotherhood").ftY > lineContains("Elwynn Forest").ftY end
    assert(westFirst(), "the quests on the player's map sort first")
    -- the map opens on Elwynn Forest
    poiMap = 1429
    env.C_QuestLog.IsOnMap = function(id) return id < 20 end
    event("QUEST_LOG_UPDATE")
    assert(westFirst(), "the world map on another zone doesn't move the list")
    header.zone:Click()
    assert(db.zoneOnly and lineContains("Patrol Moonbrook") and not lineContains("Deliver the Note"),
        "Current Zone Only keeps the player's zone, not the map's")
    header.zone:Click()
    -- the map closes: Blizzard points the quest system back at the player's map
    poiMap = 1436
    env.C_QuestLog.IsOnMap = isOnMap
    event("QUEST_LOG_UPDATE")
    assert(westFirst())
    log[4].title = "Westfall"
    env.C_Map, env.C_QuestLog.GetMapForQuestPOIs = nil, nil
    event("QUEST_LOG_UPDATE")
end
-- a quest with no Blizzard header opens its details popup, never the world map from addon code
do
    local opened, map, popup, util = nil, env.QuestMapFrame_OpenToQuestDetails, env.QuestLogPopupDetailFrame, env.QuestUtil
    env.QuestUtil = setmetatable({ OpenQuestDetails = function(id) opened = id end }, { __index = util })
    env.QuestLogPopupDetailFrame = {}
    env.QuestMapFrame_OpenToQuestDetails = function() error("the world map was opened from addon code") end
    click("Patrol Moonbrook", "LeftButton")
    assert(type(opened) == "number", "the quest's details popup opened")
    -- a quest log addon with a public way to open quests gets the click, as from Blizzard's tracker
    local asked
    env.KerzosQuestLogAPI = { OpenQuest = function(_, id) asked = id return true end }
    opened = nil
    click("Patrol Moonbrook", "LeftButton")
    assert(type(asked) == "number" and opened == nil, "the quest log addon opened it")
    -- with its log already open, the details panel shows and redraws for the new quest
    local panel, redrawn
    env.KerzosQuestLog = { cfg = { ModoTracker = "questlog" },
        ActivarPanel = function(_, name) panel = name end, Refrescar = function() redrawn = true end }
    click("Patrol Moonbrook", "LeftButton")
    assert(panel == "VisorDetalle" and redrawn, "the open log shows the clicked quest")
    env.KerzosQuestLogAPI.OpenQuest = function() return false end
    panel, redrawn = nil, nil
    click("Patrol Moonbrook", "LeftButton")
    assert(panel == nil and not redrawn, "no redraw when the log couldn't open it")
    env.KerzosQuestLogAPI.OpenQuest = function(_, id) asked = id return true end
    -- its own setting sends tracker clicks to the map or leaves them to Blizzard: the details popup as before
    for _, mode in ipairs({ "worldmap", "default" }) do
        env.KerzosQuestLog = { cfg = { ModoTracker = mode } }
        asked, opened = nil, nil
        click("Patrol Moonbrook", "LeftButton")
        assert(asked == nil and type(opened) == "number", mode)
    end
    -- it couldn't open it: the details popup
    env.KerzosQuestLog = nil
    env.KerzosQuestLogAPI.OpenQuest = function() return false end
    opened = nil
    click("Patrol Moonbrook", "LeftButton")
    assert(type(opened) == "number", "falls back to the popup")
    env.KerzosQuestLogAPI = nil
    env.QuestUtil, env.QuestLogPopupDetailFrame, env.QuestMapFrame_OpenToQuestDetails = util, popup, map
end
-- (JANGIREY 12-20) the list fades out at the edge it is cut at, in place of a hard cut
local function edgeLines()
    local first, faded = nil, 0
    for _, w in ipairs(ui.widgets) do if w.ftY ~= nil and w:IsShown() then
        if w.ftY == 0 then first = w end
        if w:GetAlpha() < 1 then faded = faded + 1 end end
    end
    return first, faded
end
local first, faded = edgeLines()
assert(first and first:GetAlpha() == 1 and faded > 0, "at the top: the first line clear, lines at the bottom edge fade")
scroll:RunScript("OnMouseWheel", -1)
assert(scroll:GetVerticalScroll() == 40)
assert(first:GetAlpha() < 1, "scrolled down: the top edge fades too")
scroll:RunScript("OnMouseWheel", 1)
assert(scroll:GetVerticalScroll() == 0)
assert(first:GetAlpha() == 1)

header.zone:Click()
assert(db.zoneOnly and lineContains("Time Remaining: 1:15"), "active timers stay visible outside the current zone")
assert(not lineContains("Deliver the Note"))
questTimes[1].questTimer = 25
ui:flushTimers()
-- Tick explicitly via a stale-then-current quest log; the UI fixture only fires each ticker once.
event("QUEST_LOG_UPDATE")
local timed = assert(lineContains("Time Remaining: 0:25"))
assert(timed.timerBar:GetValue() == 0.25)
questTimes[1].questTimer = 0
event("QUEST_LOG_UPDATE")
assert(lineContains("Time's up!").timerBar:GetValue() == 0)
header.zone:Click()
assert(not db.zoneOnly and lineContains("Deliver the Note"))

-- By Zone and Level: the zones stay, with their quests by level
header.sort:Click("LeftButton")
assert(db.zoneFirst and db.zoneLevel and ot.Build.SortMode(db) == "zonelevel" and lineContains("Westfall"))
header.sort:Click("LeftButton")
assert(db.sortByDistance and not db.zoneLevel and ot.Build.SortMode(db) == "distance")
header.sort:Click("LeftButton")
assert(db.sortByLevel and not lineContains("Westfall"))
header.sort:Click("LeftButton")
assert(db.sortByProgress and not lineContains("Elwynn Forest"))
header.sort:Click("RightButton")
assert(db.sortByLevel)
header.sort:Click("RightButton")
header.sort:Click("RightButton")
assert(db.zoneFirst and db.zoneLevel)
header.sort:Click("RightButton")
assert(db.zoneFirst and not db.zoneLevel and lineContains("Westfall"))

header.autoAccept:Click()
assert(tweaks.autoAcceptQuests and tweaks.questsMoved and header.autoAccept.active)
header.autoTurnIn:Click()
assert(tweaks.autoTurnInQuests and header.autoTurnIn.active)
header.autoAccept:RunScript("OnLeave")
assert(not env.GameTooltip:IsShown())

click("Westfall", "LeftButton")
assert(char.objectiveTracker.collapsedZones.Westfall and not lineContains("Patrol Moonbrook"))
click("Westfall", "LeftButton")
assert(not char.objectiveTracker.collapsedZones.Westfall and lineContains("Patrol Moonbrook"))
click("Collect the Oats", "MiddleButton")
assert(lineContains("Ready to turn in"), "an explicit expansion overrides auto-collapse")
click("Collect the Oats", "MiddleButton")
assert(not lineContains("Ready to turn in"))

click("Patrol Moonbrook", "RightButton")
assert(menu.title == "Patrol Moonbrook" and menu.tag == "MENU_QUEST_OBJECTIVE_TRACKER" and menu.owner.questID == 21
    and menu["Share Quest"].enabled)
menu["Share Quest"].run()
menu["Wowhead Link"].run()
menu["|cffff4040Abandon Quest|r"].run()
assert(shared == 21 and abandoned == 21 and dialog[1] == "FLAREUI_QUEST_LINK" and dialog[2]:find("quest=21", 1, true))
menu["Pin to Top"].run()
ui:flushTimers()
assert(char.objectiveTracker.pinned[21])
ui.combat = true
click("Patrol Moonbrook", "RightButton")
ui.combat = false
assert(menu.tag == nil, "combat menu omits tag while Forever's Combat restriction is active")

ui.control = true
click("Patrol Moonbrook", "LeftButton")
ui.control = false
assert(focused == 0 and focusChanges[#focusChanges] == 0)
assert(lineContains("Patrol Moonbrook").focusButton:IsShown())
lineContains("Patrol Moonbrook").focusButton:Click()
assert(focused == 21)

ui.shift, chatActive = true, true
click("Patrol Moonbrook", "LeftButton")
assert(chatLink == "|Hquest:21|h[Quest]|h" and watched[21])
-- where the game refuses addon links in chat (battlegrounds): no link goes in, a red line says why
do
    local said
    local oldInfo, oldErrors = env.C_ChatInfo, env.UIErrorsFrame
    env.C_ChatInfo = { InChatMessagingLockdown = function() return true end }
    env.UIErrorsFrame = { AddMessage = function(_, text) said = text end }
    chatLink = nil
    click("Patrol Moonbrook", "LeftButton")
    assert(chatLink == nil and watched[21] and said and said:find("link quests in chat"), "no link in lockdown, the quest stays tracked")
    env.C_ChatInfo.InChatMessagingLockdown = function() return false end
    click("Patrol Moonbrook", "LeftButton")
    assert(chatLink == "|Hquest:21|h[Quest]|h", "links as before elsewhere")
    env.C_ChatInfo, env.UIErrorsFrame = oldInfo, oldErrors
end
chatActive, allowUntrack = false, false
click("Patrol Moonbrook", "LeftButton")
assert(watched[21] and #watchChanges == 0)
allowUntrack, ui.combat = true, true
click("Patrol Moonbrook", "LeftButton")
click("Patrol Moonbrook", "LeftButton")
assert(watched[21] and #watchChanges == 0, "combat toggles are deferred")
click("Collect the Oats", "LeftButton")
ot.SetWatched(999, true)
ot.SetFocus(11)
ot.SetFocus(21)
assert(#focusChanges == 2)
ui.shift, ui.combat = false, false
event("PLAYER_REGEN_ENABLED")
assert(watched[21] and not watched[22] and not watched[999] and watchChanges[1] == -22)
assert(#focusChanges == 3 and focused == 21, "apply only the latest deferred focus")
event("PLAYER_REGEN_ENABLED")
assert(#watchChanges == 1 and #focusChanges == 3)
-- a focus asked for in a fight on a quest handed in meanwhile is dropped
do
    local find = env.C_QuestLog.GetLogIndexForQuestID
    ui.combat = true
    ot.SetFocus(11)
    env.C_QuestLog.GetLogIndexForQuestID = function(id) if id ~= 11 then return find and find(id) or 1 end end
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(#focusChanges == 3 and focused == 21, "a quest no longer in the log isn't focused")
    env.C_QuestLog.GetLogIndexForQuestID = find
end
click("Local Untracked", "RightButton")
menu["Track Quest"].run()
assert(watched[23])

click("Linen Boots", "RightButton")
assert(menu.title == "Linen Boots" and menu.tag == nil)
menu["Open Recipe"].run()
assert(openedRecipe == 101)
ui.shift = true
click("Linen Boots", "LeftButton")
ui.shift = false
event("TRACKED_RECIPE_UPDATE")
assert(not recipeTracked and not lineContains("Linen Boots"))

money = 150
event("PLAYER_MONEY")
assert(not lineContains("50c / 100c"))
event("PLAYER_ENTERING_WORLD")
assert(env.ObjectiveTrackerFrame:IsShown() and env.ObjectiveTrackerFrame:GetScale() == 0.001
    and env.ObjectiveTrackerFrame:GetAlpha() == 0, "park Blizzard's tracker without hiding it")
-- the Gamepad UI: no property of Blizzard's tracker is written (it taints its controller focus); a looping
-- alpha animation of FlareUI's own draws it at 0, and this tracker lies above it
do
    Widget.SetLooping = function(self, mode) self.looping = mode end
    Widget.SetTarget = function(self, target) self.target = target end
    local blizz = env.ObjectiveTrackerFrame
    blizz:SetScale(1)
    blizz:SetAlpha(1)
    pad = true
    event("PLAYER_REGEN_ENABLED")
    assert(blizz:GetScale() == 1 and blizz:GetAlpha() == 1, "Blizzard's tracker keeps its own scale and alpha")
    local fade = ot.trackerFade
    assert(fade and fade:IsPlaying() and fade.looping == "REPEAT", "faded by a looping animation")
    local anim = ui:find(function(w) return w.kind == "Alpha" and w.target == blizz end)
    assert(anim, "the animation is aimed at Blizzard's tracker")
    assert(env.FlareUI_ObjectiveTracker:GetFrameLevel() > blizz:GetFrameLevel(), "this tracker lies above it")
    pad = false
    event("PLAYER_REGEN_ENABLED")
    assert(blizz:GetScale() == 0.001 and blizz:GetAlpha() == 0, "keyboard mode parks it as before")
end
instance = "party"
event("ZONE_CHANGED_NEW_AREA")
assert(char.objectiveTracker.minimized and not scroll:IsShown())
instance = "none"
event("ZONE_CHANGED_NEW_AREA")
assert(not char.objectiveTracker.minimized and scroll:IsShown())
taxi = true
event("PLAYER_CONTROL_LOST")
assert(char.objectiveTracker.minimized)
taxi = false
event("PLAYER_CONTROL_GAINED")
assert(not char.objectiveTracker.minimized)

db.minimizeStyle = "button"
env.FlareUI_ToggleObjectiveTracker()
local mini = env.FlareUI_ObjectiveTrackerButton
assert(mini:IsShown() and not holder:IsShown())
mini:Click()
assert(not mini:IsShown() and holder:IsShown())
ot:SetNever(true)
assert(not holder:IsShown())
-- (12-16 audit Q8) hidden by Visibility Never: a redraw reads the log and stops there
do
    local wasPlace = holder.SetShown
    local drew = 0
    holder.SetShown = function(...) drew = drew + 1 return wasPlace(...) end
    ot:Render()
    assert(drew == 0 and not holder:IsShown(), "nothing drawn while Never hides it")
    holder.SetShown = wasPlace
end
ot:SetNever(false)
assert(holder:IsShown())
ot:SetFadeAlpha(0.4)
assert(mini:GetAlpha() == 0.4)

local width, anchor = le.settings[1], le.settings[4]
assert(width.get() == 250 and anchor.get() == "auto")
width.set(nil, 320)
assert(holder:GetWidth() == 320)
anchor.set(nil, "BOTTOM")
assert(ot:ListBottom() and db.layouts.Modern.corner == "BOTTOMLEFT")
le.callbacks.layout("Modern")
ui:flushTimers()
assert(holder:GetPoint() == "BOTTOMLEFT")
if le.callbacks.enter then le.callbacks.enter(); le.callbacks.exit() end

local sample = ot.CreateSample(env.UIParent)
local minimized = ot.CreateSample(env.UIParent, "header")
local sampleWidth, sampleHeight = ot.DrawSample(sample)
assert(sampleWidth == 320 and sampleHeight == ot.C.HEADER + 100 + ot.C.LIST_TOP + ot.C.LIST_BOTTOM)
assert(sample.Window.ScrollThumb:IsShown() and sample.Bars[1]:GetValue() == 285 / 300)
assert(not sample.Lines[1]:IsMouseEnabled())
ot.DrawSample(minimized)
assert(minimized.Lone:IsShown() and not minimized.Window:IsShown())
db.minimizeStyle, db.frameStyle = "header", "blizzard"
ot:Refresh()
ot.DrawSample(minimized)
assert(not minimized.Lone:IsShown() and minimized.Window:GetHeight() == ot.C.HEADER + 3)
local _, _, _, alpha = holder:GetBackdropColor()
assert(alpha == 0)

-- Exercise the native header click and the log picker when the native tracker has no header.
env.IsModifierKeyDown = function() return ui.shift or ui.control end
env.GetQuestLogQuestText = function() return "", "Patrol the road and report to the inn." end
env.GetNumSubgroupMembers = function() return 1 end
env.C_TooltipInfo = { GetQuestPartyProgress = function()
    return { lines = { { leftText = "Aria: 4/4", leftColor = env.CreateColor(0.5, 0.5, 0.5, 1) } } }
end }
env.BreakUpLargeNumbers = tostring
env.GetQuestLogRewardXP = function() return 120 end
env.GetQuestLogRewardMoney = function() return 40 end
env.GetNumQuestLogRewards = function() return 1 end
env.GetNumQuestLogChoices = function() return 1 end
local rewardReady = false
env.GetQuestLogRewardInfo = function() if rewardReady then return "Moonbrook Banner", 2289, 2 end end
env.GetQuestLogChoiceInfo = function() return "Hat", 1122, 1 end
env.GameTooltip.IsOwned = function(self, owner) return self:GetOwner() == owner end
local nativeHeader = env.CreateFrame("Button", nil, env.UIParent)
env.QuestObjectiveTracker = { GetExistingBlock = function(_, id) if id == 21 then return { HeaderButton = nativeHeader } end end }
local patrol = assert(lineContains("Patrol Moonbrook"))
patrol.mouseOver = true
patrol:RunScript("OnEnter")
assert(ot.secureClick:GetAttribute("type1") == "click" and ot.secureClick:GetAttribute("clickbutton1") == nativeHeader)
assert(ot.secureClick:IsShown() and scroll:GetScrollChild().Highlight:IsShown())
local rewards = table.concat(env.GameTooltip.lines, "\n")
assert(rewards:find("120 XP", 1, true) and rewards:find("Hat", 1, true) and rewards:find("Aria: 4/4", 1, true))
assert(not rewards:find("Moonbrook Banner", 1, true))
rewardReady = true
ui:flushTimers()
assert(table.concat(env.GameTooltip.lines, "\n"):find("Moonbrook Banner x2", 1, true))
-- the list scrolls under the mouse: the click must not stay with the quest that was there
scroll:RunScript("OnVerticalScroll", 10)
assert(not ot.secureClick:IsShown())
patrol:RunScript("OnEnter")
assert(ot.secureClick:IsShown())
-- a redraw under a still mouse: the quest there gets the click back (Audit 12-16 Q1)
ot:Render()
assert(ot.secureClick:IsShown() and ot.secureClick.line == patrol, "the click is back after a redraw")
-- (12-16 audit Q6) a redraw with nothing new measures and moves no line again; a font file that came in
-- late (ns.FontRedraw.gen) has every line measured again
do
    local measures, moves = 0, 0
    local text, wasH, wasSH, wasClear = patrol.text, patrol.text.GetHeight, patrol.text.GetStringHeight, patrol.ClearAllPoints
    text.GetHeight = function(...) measures = measures + 1 return wasH(...) end
    text.GetStringHeight = function(...) measures = measures + 1 return wasSH(...) end
    patrol.ClearAllPoints = function(...) moves = moves + 1 return wasClear(...) end
    ot:Render()
    assert(measures == 0 and moves == 0, "unchanged line left alone: " .. measures .. " " .. moves)
    local wasRedraw = ns.FontRedraw
    ns.FontRedraw = { gen = ((wasRedraw and wasRedraw.gen) or 0) + 1 }
    ot:Render()
    assert(measures == 1, "measured again after a font redraw")
    ns.FontRedraw = wasRedraw
    text.GetHeight, text.GetStringHeight, patrol.ClearAllPoints = wasH, wasSH, wasClear
    ot:Render()
end
ot.secureClick:RunScript("OnLeave")
ui:flushTimers()
assert(not env.GameTooltip:IsShown() and not ot.secureClick:IsShown())
patrol.mouseOver = false
-- a quest log addon that opens quests itself: no overlay, the line's own click reaches it;
-- the Gamepad UI keeps the overlay
env.KerzosQuestLogAPI = { OpenQuest = function() return true end }
ot.ShowSecureClick(patrol)
assert(not ot.secureClick:IsShown(), "Kerzo's log gets the line's click")
pad = true
ot.ShowSecureClick(patrol)
assert(ot.secureClick:IsShown(), "the Gamepad UI keeps the overlay")
pad = false
ot.HideSecureClick()
env.KerzosQuestLogAPI = nil

local questButton = env.CreateFrame("Button", nil, env.UIParent)
env.QuestLogMicroButton = env.CreateFrame("Button", nil, env.UIParent)
env.QuestLogQuests_GetQuestButton = function(id) if id == 11 then return questButton end end
env.WorldMapFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.WorldMapFrame:Hide()
env.QuestMapFrame = env.CreateFrame("Frame", nil, env.WorldMapFrame)
env.QuestMapFrame.DetailsFrame = env.CreateFrame("Frame", nil, env.QuestMapFrame)
env.QuestMapFrame.DetailsFrame:Hide()
local back = env.CreateFrame("Button", nil, env.QuestMapFrame.DetailsFrame)
env.QuestMapFrame.DetailsFrame.BackFrame = { BackButton = back }
local guard = assert(lineContains("Guard Supplies"))
ot.ShowSecureClick(guard)
local secure, picker = ot.secureClick, env.FlareUIQuestPick
assert(secure:GetAttribute("type1") == "macro" and not secure:GetAttribute("clickbutton1"))
secure:RunScript("PreClick", "LeftButton")
assert(secure:GetAttribute("macrotext1"):find("^/click QuestLogMicroButton"))
env.WorldMapFrame:Show()
env.QuestMapFrame:Hide()
secure:RunScript("PreClick", "LeftButton")
assert(secure:GetAttribute("macrotext1"):find("^/click QuestLogMicroButton"), "the map open without its log")
env.QuestMapFrame:Show()
secure:RunScript("PreClick", "LeftButton")
assert(secure:GetAttribute("macrotext1") == "/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick")
picker:RunScript("PreClick")
assert(picker:GetAttribute("useOnKeyDown") == false, "the macro's /click is a release")
assert(picker:GetAttribute("clickbutton") == questButton)
-- a title under a folded heading: the heading first, only while it is folded
do
    local info, headerOf = env.C_QuestLog.GetInfo, env.C_QuestLog.GetHeaderIndexForQuest
    local heading = env.CreateFrame("Button", nil, env.WorldMapFrame)
    heading.questLogIndex = 77
    local folded = true
    env.C_QuestLog.GetHeaderIndexForQuest = function(id) if id == 11 then return 77 end end
    env.C_QuestLog.GetInfo = function(index)
        if index == 77 then return { isHeader = true, isCollapsed = folded } end
        return info(index)
    end
    env.QuestScrollFrame = { headerFramePool = { EnumerateActive = function() return pairs({ [heading] = true }) end } }
    questButton:Hide()
    picker:RunScript("PreClick")
    assert(picker:GetAttribute("clickbutton") == heading)
    folded = false
    picker:RunScript("PreClick")
    assert(picker:GetAttribute("clickbutton") == back, "Back draws the list at once; Blizzard's own comes a frame later")
    picker:RunScript("PreClick")
    assert(picker:GetAttribute("clickbutton") == nil, "once, and never folds it again")
    questButton:Show()
    picker:RunScript("PreClick")
    assert(picker:GetAttribute("clickbutton") == questButton)
    -- a quest with no place on the map (a writ), from another quest's open details: every step, in order
    local details = env.QuestMapFrame.DetailsFrame
    local drawn, steps = false, {}
    folded = true
    details.questID = 21
    details:Show()
    for i = 1, 4 do
        if drawn and not folded then questButton:Show() else questButton:Hide() end
        picker:RunScript("PreClick")
        local step = picker:GetAttribute("clickbutton")
        steps[i] = step == back and "back" or step == heading and "heading" or step == questButton and "quest" or "none"
        if step == back then details:Hide() drawn = not folded end
        if step == heading then folded = false end
    end
    assert(table.concat(steps, " ") == "back heading back quest", table.concat(steps, " "))
    details.questID = nil
    env.C_QuestLog.GetInfo, env.C_QuestLog.GetHeaderIndexForQuest, env.QuestScrollFrame = info, headerOf, nil
end
env.QuestMapFrame.DetailsFrame.questID = 21
env.QuestMapFrame.DetailsFrame:Show()
picker:RunScript("PreClick")
assert(picker:GetAttribute("clickbutton") == back)
-- BINDS: every click does what it is set to; the ones set to Open Quest go through Blizzard's own buttons
do
    local ran = {}
    local was = {}
    for action, fn in pairs(ot.CLICK_ACTIONS) do
        was[action] = fn
        ot.CLICK_ACTIONS[action] = function(questID) ran[#ran + 1] = action .. questID end
    end
    local patrol = assert(lineContains("Patrol Moonbrook"))
    local function press(button, fixed)
        ran = {}
        if fixed then ot.Pad.LineClick(patrol, button) else patrol:GetScript("OnClick")(patrol, button) end
        return table.concat(ran, " ")
    end
    -- the overlay's click: what its PreClick and PostClick leave to the line, and what it hands to Blizzard
    local function over(button)
        ran = {}
        secure:RunScript("PreClick", button)
        secure:RunScript("PostClick", button)
        return table.concat(ran, " ")
    end
    -- nothing saved: the clicks the tracker always had
    assert(press("LeftButton") == "open21" and press("RightButton") == "menu21" and press("MiddleButton") == "collapse21")
    ui.shift = true
    assert(press("LeftButton") == "track21")
    ui.shift, ui.control = false, true
    assert(press("LeftButton") == "focus21")
    ui.control = false
    ot.ShowSecureClick(patrol)
    assert(secure:GetAttribute("clickbutton1") == nativeHeader and not secure:GetAttribute("type2")
        and not secure:GetAttribute("type3") and not secure:GetAttribute("ctrl-type1"))
    assert(over("LeftButton") == "" and over("RightButton") == "menu21")

    db.clickLeft, db.clickRight, db.clickMiddle, db.clickCtrl, db.clickShift = "focus", "open", "open", "open", "wowhead"
    ot.ShowSecureClick(patrol)
    assert(not secure:GetAttribute("type1") and not secure:GetAttribute("clickbutton1"))
    assert(secure:GetAttribute("ctrl-type1") == "click" and secure:GetAttribute("ctrl-clickbutton1") == nativeHeader)
    assert(over("LeftButton") == "focus21")
    -- a right or middle click on Blizzard's header would open its menu: the picker clicks it with the left button
    assert(over("RightButton") == "" and secure:GetAttribute("type2") == "macro"
        and secure:GetAttribute("macrotext2") == "/click FlareUIQuestPick")
    assert(over("MiddleButton") == "" and secure:GetAttribute("macrotext3") == "/click FlareUIQuestPick")
    picker:RunScript("PreClick")
    assert(picker:GetAttribute("clickbutton") == nativeHeader)
    ui.control = true
    assert(over("LeftButton") == "", "Ctrl opens it")
    ui.control, ui.shift = false, true
    assert(over("LeftButton") == "wowhead21" and over("RightButton") == "open21", "no secure click with Shift held")
    ui.shift = false
    -- a quest Blizzard's tracker has no header for: the log's own list, from a right click too
    ot.ShowSecureClick(guard)
    secure:RunScript("PreClick", "RightButton")
    assert(secure:GetAttribute("macrotext2"):find("FlareUIQuestPick\n/click FlareUIQuestPick", 1, true) and picker.header == nil)
    -- the controller's press keeps the default clicks
    assert(press("LeftButton") == "focus21" and press("LeftButton", true) == "open21")

    -- no click opens quests: the overlay stays away; None does nothing; Shift can't be Open Quest
    db.clickRight, db.clickMiddle, db.clickCtrl, db.clickShift = "none", "link", "none", "open"
    ot.ShowSecureClick(patrol)
    assert(not secure:IsShown() and press("RightButton") == "" and press("MiddleButton") == "link21")
    assert(ot.ClickAction("clickShift") == "track")
    db.clickLeft, db.clickRight, db.clickMiddle, db.clickCtrl, db.clickShift = nil, nil, nil, nil, nil
    for action, fn in pairs(was) do ot.CLICK_ACTIONS[action] = fn end
    -- the Gamepad UI: no menu, no text box
    menu, dialog, pad = nil, nil, true
    ot.CLICK_ACTIONS.menu(21, patrol)
    ot.CLICK_ACTIONS.wowhead(21)
    assert(not menu and not dialog)
    pad = false
    ot.CLICK_ACTIONS.wowhead(21)
    assert(dialog[2]:find("quest=21", 1, true))
    ot.ShowSecureClick(guard)
end
ui.combat = true
ot.HideSecureClick()
assert(secure:IsShown(), "a protected hover cannot hide in lockdown")
ui.combat = false
ot.HideSecureClick()
assert(not secure:IsShown())

-- the Gamepad UI: FlareUI only says to open the quest log. It never turns Blizzard's page itself, even once
-- the log is open (that ran Blizzard's controller focus in FlareUI's name)
local details
env.QuestMapFrame_ShowQuestDetails = function(id) details = id end
pad = true
env.WorldMapFrame:Hide()
local before = #ui.errors
guard:Click()
assert(not details and #ui.errors == before + 1)
env.WorldMapFrame:Show()
ui:flushTimers()
assert(not details)
ui.combat = true
ot.PickForQuestLog()
ui.combat = false
assert(#ui.errors == before + 2)
pad = false

-- what the controller's navigation uses (PadTracker.lua; its own test: pad-tracker.lua)
local padded = env.CreateFrame("Button", nil, env.UIParent)
assert(ot.Pad.Parts().holder == holder and ot.Pad.Parts().scroll == scroll and #ot.Pad.Parts().lines > 0)
assert(ot.Pad.AimDetails(padded, 21) and padded:GetAttribute("clickbutton") == nativeHeader)
nativeHeader:SetParent(nil)
assert(not ot.Pad.QuestIcon(21) and not ot.Pad.QuestIcon(11))
local block = env.CreateFrame("Frame", nil, env.UIParent)
nativeHeader:SetParent(block)
block.poiButton = env.CreateFrame("Button", nil, block)
assert(ot.Pad.QuestIcon(21) == block.poiButton)
env.WorldMapFrame:Hide()
assert(ot.Pad.AimDetails(padded, 11) and padded:GetAttribute("type") == "macro" and picker.questID == 11)
assert(padded:GetAttribute("macrotext") == "/click QuestLogMicroButton\n/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick")
env.WorldMapFrame:Show()
assert(ot.Pad.AimDetails(padded, 11) and padded:GetAttribute("macrotext") == "/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick\n/click FlareUIQuestPick")
assert(not ot.Pad.AimDetails(padded, 999), "no such quest in the log")
local wasPinned = ot.Pad.IsPinned(11)
ot.Pad.TogglePinned(11)
ui:flushTimers()
assert((ot.Pad.IsPinned(11) and true or false) ~= (wasPinned and true or false))
ot.Pad.TogglePinned(11)
ui:flushTimers()
local drawn = 0
ns.PadTracker = { OnTrackerDrawn = function() drawn = drawn + 1 end }
ot:Render()
assert(drawn > 0 and not ot:IsSettingsPreview())
ns.PadTracker.open = "list"
assert(ot:IsSettingsPreview(), "a faded tracker shows while the controller is in it")
ns.PadTracker = nil

-- Quest items are assigned secure attributes outside combat and keep their slot during lockdown.
for _, state in ipairs({ "Normal", "Pushed", "Highlight" }) do
    Widget["Set" .. state .. "Atlas"] = function(self, atlas) self["Set" .. state .. "Texture"](self, atlas) end
end
local itemRange = 0
env.GetQuestLogSpecialItemInfo = function(logIndex)
    if logIndex == 2 then return "|Hitem:99|h[Beacon]|h", 2000, 2, false end
end
env.GetQuestLogSpecialItemCooldown = function() return 3, 5, true end
env.CooldownFrame_Set = function(widget, start, duration) widget:SetCooldown(start, duration) end
env.IsQuestLogSpecialItemInRange = function() return itemRange end
env.UnitExists = function() return true end
-- the public API: each row in view, where another addon's button goes beside it
local api, seen = assert(env.FlareUI_QuestTrackerAPI), nil
assert(api.version == 1 and api:IsActive())
api:RegisterCallback("Next", function(rows) seen = rows end)
api:RegisterCallback("Broken", function() error("theirs") end)
local caught = 0
env.geterrorhandler = function() return function() caught = caught + 1 end end
ot:UpdateItemButtons()
local item = assert(env.FlareUI_TrackerItem1)
assert(seen and #seen > 0 and seen == api:GetRows() and caught == 1, "every callback, one failing")
do
    local withItem, plain
    for _, row in ipairs(seen) do
        assert(type(row.questID) == "number" and row.size > 0 and row.point:find("^TOP") and row.line)
        if row.hasItem then withItem = row else plain = row end
    end
    assert(withItem and plain, "a row with the quest's item and one without")
    local _, _, _, itemX = item:GetPoint(1)
    local dir = withItem.point == "TOPRIGHT" and -1 or 1
    assert(withItem.x == itemX + dir * (withItem.size + 3), "past the item button")
end
api:UnregisterCallback("Broken")
api:UnregisterCallback("Next")
assert(not pcall(api.RegisterCallback, api, nil, nil))
assert(item:IsShown() and item:GetAttribute("item") == "item:99" and item.count:GetText() == "2")
assert(item.cooldown.cooldown[2] == 5 and item.out)
itemRange = 1
ui:emit("PLAYER_TARGET_CHANGED")
assert(not item.out)
-- the log's order moves: the button follows its quest, and its charges follow the bags
do
    local index, info = env.C_QuestLog.GetLogIndexForQuestID, env.GetQuestLogSpecialItemInfo
    assert(item.questID)
    env.C_QuestLog.GetLogIndexForQuestID = function(id) return id == item.questID and 7 or index(id) end
    assert(ot.ItemIndex(item) == 7)
    env.GetQuestLogSpecialItemInfo = function(logIndex) if logIndex == 7 then return "|Hitem:99|h[Beacon]|h", 2000, 5 end end
    ot:UpdateItemCounts()
    assert(item.count:GetText() == "5")
    env.C_QuestLog.GetLogIndexForQuestID, env.GetQuestLogSpecialItemInfo = index, info
    ot:UpdateItemCounts()
end
-- in a fight the button cannot move: a render keeps its quest's title where the button is (Audit 12-16 Q4)
do
    local title
    for _, row in ipairs(api:GetRows()) do if row.hasItem then title = row.line end end
    assert(title and ot.secureClick and title.ftY < 0, "an item quest below the first line")
    ui.combat = true
    ot:Render()
    local _, _, _, _, y = title:GetPoint(1)
    assert(math.abs(y) < 0.01, "its title stays at the button's top, got " .. tostring(y))
    ui.combat = false
    ot:Render()
    _, _, _, _, y = title:GetPoint(1)
    assert(y == title.ftY, "after the fight the list is back in place")
end
-- faded right out, its button takes no clicks; a fight's start gives them back
ot:SetFadeAlpha(0)
assert(not item:IsMouseEnabled())
ot.ItemMouse(true)
assert(item:IsMouseEnabled())
ot:SetFadeAlpha(1)
assert(item:IsMouseEnabled())
item.mouseOver = true
assert(ot:IsMouseOverExtras())
item.mouseOver = false
ui:emit("PLAYER_REGEN_DISABLED")
ui.combat = true
ot:SetMinimized(true)
assert(item:IsShown(), "combat keeps existing secure item positions")
-- a click on the minimize button in a fight hides the item buttons and brings them back: a secure click over it
do
    local host, over = assert(env.FlareUI_TrackerItems), env.FlareUI_TrackerFightMinimize
    assert(item:GetParent() == host and host:IsShown())
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(not (over and over:IsShown()), "out of a fight the plain button takes the click")
    ot:SetMinimized(false)
    local wasPoint, wasStyle, wasAnchor = { ot:GetFrame():GetPoint(1) }, db.minimizeStyle, db.anchor
    db.anchor = "TOP"
    ot:GetFrame():ClearAllPoints()
    ot:GetFrame():SetPoint("TOPRIGHT", env.UIParent, "TOPRIGHT", -50, -50)
    Widget.GetFrameRef = function(self, key) return self.testRefs[key] end
    Widget.SetFrameRef = function(self, key, frame) self.testRefs = self.testRefs or {}; self.testRefs[key] = frame end
    Widget.GetCenter = Widget.GetCenter or function(self) return self:GetLeft() + self:GetWidth() / 2, self:GetBottom() + self:GetHeight() / 2 end
    local function click()
        local body = over:GetAttribute("_onclick"):gsub('"%$screen"', "nil")
        assert(loadstring("local self = ... " .. body))(over)
        over:GetScript("PostClick")(over)
    end
    for _, style in ipairs({ "header", "button" }) do
        db.minimizeStyle = style
        ot:Render()
        assert(item:IsShown())
        ui:emit("PLAYER_REGEN_DISABLED")
        over = assert(env.FlareUI_TrackerFightMinimize)
        assert(over:IsShown())
        ui.combat = true
        click()
        assert(not host:IsShown() and not item:IsVisible() and char.objectiveTracker.minimized, style .. ": minimized, icons gone")
        assert(over:GetWidth() == over:GetAttribute("shutsize"))
        click()
        assert(host:IsShown() and item:IsVisible() and not char.objectiveTracker.minimized, style .. ": open, icons back")
        click()
        ui.combat = false
        event("PLAYER_REGEN_ENABLED")
        assert(host:IsShown() and not item:IsShown() and not over:IsShown(), "the fight's end: no secure click left")
        ot:SetMinimized(false)
    end
    -- held by its bottom, the header moves with the list: no secure click
    db.anchor = "BOTTOM"
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(not over:IsShown())
    event("PLAYER_REGEN_ENABLED")
    db.anchor, db.minimizeStyle = wasAnchor, wasStyle
    ot:GetFrame():ClearAllPoints()
    ot:GetFrame():SetPoint(unpack(wasPoint))
    ot:SetMinimized(true)
end
assert(not item:IsShown())
ot:SetMinimized(false)
assert(item:IsShown())

-- Scenario criteria cover weighted, ordinary, and formatted progress.
env.C_Scenario = {
    IsInScenario = function() return true end,
    GetInfo = function() return "Trial at the Inn" end,
    GetStepInfo = function() return "Secure the Cellar", nil, 3 end,
}
env.C_ScenarioInfo = { GetCriteriaInfo = function(i)
    return ({
        { description = "Search crates", quantity = 40, totalQuantity = 100, isWeightedProgress = true },
        { description = "Rescue scouts", quantity = 2, totalQuantity = 5 },
        { description = "Signal sent", quantity = 1, totalQuantity = 1, completed = true, isFormatted = true },
    })[i]
end }
ot:Render()
assert(lineContains("Trial at the Inn") and lineContains("Secure the Cellar"))
assert(lineContains("Search crates (40%)") and lineContains("2/5 Rescue scouts") and lineContains("Signal sent"))
click("Trial at the Inn", "LeftButton")
assert(not lineContains("Search crates"))
click("Trial at the Inn", "LeftButton")
assert(lineContains("Search crates (40%)"))
env.C_Scenario = nil

-- Use the real quest button and Wayfarer's queue contract through the title-row controls.
local queue = { items = {} }
function queue:RemoveWhere(match)
    for i, row in ipairs(self.items) do if match(row) then table.remove(self.items, i); break end end
end
env.WayfarerRU = {
    Core = { QuestVoice = function(_, id) if id == 21 then return "Voice line" end end },
    QuestLog = { Play = function(_, id) queue.items[1] = { questID = id } end },
    Queue = queue,
}
db.playButtons, db.questIcons, db.focusButtons = true, true, false
ot:Render()
patrol = lineContains("Patrol Moonbrook")
assert(patrol.questIcon:IsShown() and patrol.questIcon.glow:IsShown())
patrol.questIcon:RunScript("OnMouseDown")
assert(patrol.questIcon.ring:GetAtlas():find("Pressed", 1, true))
patrol.questIcon:RunScript("OnMouseUp")
local voice = patrol.playButton
assert(voice:IsShown() and voice.ftVoice == "play")
voice:Click()
assert(voice.ftVoice == "stop" and queue.items[1].questID == 21)
voice:Click()
assert(voice.ftVoice == "replay" and #queue.items == 0)
assert(not (lineContains("Guard Supplies").playButton and lineContains("Guard Supplies").playButton:IsShown()))

-- Accepted quests slide in, and progress updates animate the matching line.
local newQuest = { questID = 26, title = "Fresh Orders", level = 23 }
log[#log + 1] = newQuest
watched[26] = true
db.keepFocus = true
ui.time = 150
ot.KeepFocusChanged()
event("QUEST_ACCEPTED", 26)
assert(lineContains("Fresh Orders").moveAnim:IsPlaying())
focused = 26
event("SUPER_TRACKING_CHANGED")
assert(focused == 21, "accepting a quest restores the player's existing focus")
objectives[21][1].numFulfilled = 4
event("QUEST_LOG_UPDATE")
local progressLine = assert(lineContains("Clean up the camp"))
assert(progressLine.sheen and progressLine.sheen.anim:IsPlaying())
progressLine.sheen.anim:RunScript("OnFinished")
assert(not progressLine.sheen:IsShown())

-- QUEST_LOG_UPDATE with nothing new skips the redraw; a real change or another event still redraws (Audit 12-16 Q5)
do
    local renders, real = 0, ot.Render
    ot.Render = function(self, ...) renders = renders + 1 return real(self, ...) end
    event("QUEST_LOG_UPDATE")
    assert(renders == 0, "nothing changed: no redraw")
    objectives[21][1].numFulfilled = 5
    event("QUEST_LOG_UPDATE")
    assert(renders == 1, "an objective moved: one redraw")
    event("QUEST_LOG_UPDATE")
    assert(renders == 1)
    event("QUEST_WATCH_LIST_CHANGED")
    assert(renders == 2, "other events redraw as before")
    ot.Render = real
end

-- (12-16 audit Q9) a subzone event with the same zone, subzone and map: no redraw; a new subzone redraws
do
    local renders, real = 0, ot.Render
    ot.Render = function(self, ...) renders = renders + 1 return real(self, ...) end
    event("ZONE_CHANGED")
    renders = 0
    event("ZONE_CHANGED")
    event("ZONE_CHANGED_INDOORS")
    assert(renders == 0, "same names: no redraw")
    local wasSub = env.GetSubZoneText
    env.GetSubZoneText = function() return "Jangolode Mine" end
    event("ZONE_CHANGED")
    assert(renders == 1, "a new subzone redraws")
    env.GetSubZoneText = wasSub
    ot.Render = real
end
-- (12-16 audit Q14) a recipe opens only out of a fight, and an unlearned profession's recipe is only shown
do
    local inspected
    env.Professions = { InspectRecipe = function(id) inspected = id end }
    local learned = true
    env.C_TradeSkillUI.IsRecipeProfessionLearned = function() return learned end
    openedRecipe = nil
    ui.combat = true
    ot.OpenRecipe(77)
    assert(openedRecipe == nil, "not in a fight")
    ui.combat = false
    ot.OpenRecipe(77)
    assert(openedRecipe == 77)
    learned, openedRecipe = false, nil
    ot.OpenRecipe(78)
    assert(openedRecipe == nil and inspected == 78, "unlearned: shown, not opened")
    env.Professions, env.C_TradeSkillUI.IsRecipeProfessionLearned = nil, nil
end

-- what a redraw shows is in the log's key: a quest that failed, a new next step, a bar that moved
do
    local renders, real = 0, ot.Render
    ot.Render = function(self, ...) renders = renders + 1 return real(self, ...) end
    local quest, percent, waypoint = env.C_QuestLog, env.GetQuestProgressBarPercent, env.C_QuestLog.GetNextWaypointText
    event("QUEST_WATCH_LIST_CHANGED")
    renders = 0
    failed[21] = true
    event("QUEST_LOG_UPDATE")
    assert(renders == 1, "a quest that failed redraws")
    failed[21] = nil
    event("QUEST_LOG_UPDATE")
    renders = 0
    quest.GetNextWaypointText = function(id) return id == 21 and "Take the boat" or "" end
    event("QUEST_LOG_UPDATE")
    assert(renders == 1, "the focused quest's next step redraws")
    objectives[21][1].finished = nil
    env.GetQuestProgressBarPercent = function() return 80 end
    event("QUEST_LOG_UPDATE")
    assert(renders == 2, "a progress bar that moved redraws")
    event("QUEST_LOG_UPDATE")
    assert(renders == 2, "nothing new: no redraw")
    env.GetQuestProgressBarPercent, quest.GetNextWaypointText, ot.Render = percent, waypoint, real
    event("QUEST_LOG_UPDATE")
end

-- in a fight a second click on a quest's focus undoes the first, whichever way the first went
do
    local before = #focusChanges
    ot.SetFocus(21)
    before = #focusChanges
    ui.combat = true
    ot.Pad.ToggleFocus(21)
    ot.Pad.ToggleFocus(21)
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(focused == 21, "unfocused and focused again: still focused, got " .. tostring(focused))
    ui.combat = true
    ot.Pad.ToggleFocus(11)
    ot.Pad.ToggleFocus(21)
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(focused == 21, "the last quest clicked has the focus, got " .. tostring(focused))
end

-- a tracked recipe doesn't keep a quest item's charges from following the bags in a fight
do
    recipeTracked, db.showRecipes = true, true
    ot:Render()
    assert(item:IsShown() and item.count:GetText() == "2")
    local info = env.GetQuestLogSpecialItemInfo
    env.GetQuestLogSpecialItemInfo = function(logIndex) if logIndex == 2 then return "|Hitem:99|h[Beacon]|h", 2000, 4, false end end
    ui.combat = true
    event("BAG_UPDATE_DELAYED")
    assert(item.count:GetText() == "4", "the charges follow, got " .. tostring(item.count:GetText()))
    ui.combat = false
    env.GetQuestLogSpecialItemInfo = info
    event("PLAYER_REGEN_ENABLED")
end

-- hidden by Visibility Never with a timed quest: the once-a-second timer stops with the drawing
do
    questTimes[1] = { questID = 11, questTimer = 40 }
    ot:Render()
    local st = ot.Pad.Parts().state
    assert(st.timerTicker, "a timer drawn runs the ticker")
    ot:SetNever(true)
    ot:Render()
    assert(not st.timerTicker, "hidden: no ticker")
    ot:SetNever(false)
    assert(st.timerTicker, "shown again: the timer runs")
end

pad, db.padBlizzard = true, true
assert(not ot:ShouldLoad())
db.padBlizzard = false
assert(ot:ShouldLoad())
-- folding a quest twice in a fight leaves it as it was (what shows holds still until the fight ends)
do
    ot:ShouldLoad()
    ot:Render()
    local was = ot.Pad.IsCollapsed(21)
    ui.combat = true
    event("PLAYER_REGEN_DISABLED")
    local said = {}
    local errors = env.UIErrorsFrame
    env.UIErrorsFrame = { AddMessage = function(_, text) said[#said + 1] = text end }
    ot.Pad.ToggleCollapsed(21)
    ot.Pad.ToggleCollapsed(21)
    assert(said[1] == "This happens when the fight ends.", "a held click says so")
    env.UIErrorsFrame = errors
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    assert(ot.Pad.IsCollapsed(21) == was, "folded and unfolded")
end
-- opened by hand in a dungeon: a fight closes it for the fight only
do
    local rules, instance, fighting, taxi = db.autoMinimize, env.IsInInstance, env.UnitAffectingCombat, env.UnitOnTaxi
    local fight = false
    db.autoMinimize = { dungeon = "minimize", combat = "minimize", taxi = "none" }
    env.IsInInstance = function() return true, "party" end
    env.UnitAffectingCombat = function() return fight end
    env.UnitOnTaxi = function() return false end
    local parts = ot.Pad.Parts()
    parts.state.context = "world"
    ot:SetMinimized(false)
    ot:CheckContext()
    assert(not parts.scroll:IsShown(), "closed on the way in")
    ot:SetMinimized(false)
    fight = true
    ot:CheckContext()
    assert(not parts.scroll:IsShown(), "closed in the fight")
    fight = false
    ot:CheckContext()
    assert(parts.scroll:IsShown(), "open again as before the fight")
    ot:SetMinimized(true)
    fight = true
    ot:CheckContext()
    fight = false
    ot:CheckContext()
    assert(not parts.scroll:IsShown(), "closed by hand before the fight: stays closed")
    db.autoMinimize, env.IsInInstance, env.UnitAffectingCombat, env.UnitOnTaxi = rules, instance, fighting, taxi
    ot:SetMinimized(false)
end
-- Auto Track Zone Quests: this zone's quests tracked, and with Track and Untrack off again as you leave
do
    local was, acceptedWas, zoneText, taxiWas = {}, db.autoTrack, env.GetRealZoneText, env.UnitOnTaxi
    for id in pairs(watched) do was[id] = true end
    local zone, flying = "Westfall", false
    env.GetRealZoneText = function() return zone end
    env.GetZoneText = env.GetRealZoneText
    env.UnitOnTaxi = function() return flying end
    env.Constants = { QuestWatchConsts = { MAX_QUEST_WATCHES = 25 } }
    local onMap = env.C_QuestLog.IsOnMap
    env.C_QuestLog.IsOnMap = function(id) return (id >= 20) == (zone == "Westfall") end
    local function set(list)
        for id in pairs(watched) do watched[id] = nil end
        for _, id in ipairs(list) do watched[id] = true end
    end
    local function go(to) zone = to; event("ZONE_CHANGED_NEW_AREA"); ui:flushTimers() end
    local me = char.objectiveTracker
    set({ 21 })
    db.autoTrack = "off"
    go("Westfall")
    assert(not watched[22] and not watched[23], "off: nothing tracked")
    db.autoTrack = "track"
    ot:Refresh()
    ui:flushTimers()
    assert(watched[21] and watched[22] and watched[23] and not watched[24] and not watched[11], "this zone's, no hidden task")
    go("Elwynn Forest")
    assert(watched[11] and watched[12] and watched[22], "Track: the last zone's stay")
    -- Track and Untrack: only those it tracked go; yours, a pinned and a focused one stay
    db.autoTrack = "both"
    me.pinned[23] = true
    go("Westfall")
    assert(not watched[11] and not watched[12], "left: untracked")
    go("Elwynn Forest")
    assert(watched[21] and not watched[22] and watched[23] and watched[11], "yours and the pinned one stay")
    me.pinned[23] = nil
    -- untracked by hand: off until you leave the zone
    watched[11] = nil
    event("QUEST_WATCH_LIST_CHANGED", 11, false)
    ot:Refresh()
    ui:flushTimers()
    assert(not watched[11] and watched[12], "your choice stays")
    go("Westfall")
    event("QUEST_WATCH_LIST_CHANGED", 12, false)
    go("Elwynn Forest")
    assert(watched[11] and watched[12], "asked again on the next visit; its own untracking is no choice of yours")
    -- one the game tracked as you took it here goes with the zone
    set({})
    me.autoTracked = {}
    watched[22] = true
    go("Westfall")
    set({ 22 })
    me.autoTracked = {}
    event("QUEST_ACCEPTED", 22)
    ui:flushTimers()
    go("Elwynn Forest")
    assert(not watched[22], "taken here: untracked as you leave")
    -- a fight or a flight: later
    flying = true
    go("Westfall")
    assert(not watched[23])
    flying = false
    event("PLAYER_CONTROL_GAINED")
    ui:flushTimers()
    assert(watched[23], "landed")
    ui.combat = true
    go("Elwynn Forest")
    assert(watched[23], "nothing in a fight")
    ui.combat = false
    event("PLAYER_REGEN_ENABLED")
    ui:flushTimers()
    assert(watched[11])
    -- a full list takes no more
    env.Constants.QuestWatchConsts.MAX_QUEST_WATCHES = 1
    set({ 11 })
    go("Westfall")
    local n = 0
    for _ in pairs(watched) do n = n + 1 end
    assert(n <= 1, "never past the game's limit")
    env.GetRealZoneText, env.GetZoneText, env.UnitOnTaxi, env.C_QuestLog.IsOnMap, env.Constants = zoneText, zoneText, taxiWas, onMap, nil
    db.autoTrack = acceptedWas
    for id in pairs(watched) do watched[id] = nil end
    for id in pairs(was) do watched[id] = true end
end
print("PASS: quest tracker sorting, watch and focus, timers, recipes, auto-minimize and preview")
