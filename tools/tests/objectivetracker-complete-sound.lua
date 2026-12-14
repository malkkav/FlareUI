-- Quest Complete Sound (Modules/ObjectiveTracker.lua OT.CompleteSound): one alert sound when a quest in the
-- log turns complete. Never at login or a reload for quests already complete, never for a quest complete
-- as it is accepted, never twice for one quest, never with the option Off. Loads the whole module.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
local function noop() end
Widget.GetRect = function(self) return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end

local le = { SettingType = { Slider = "slider", Dropdown = "dropdown" }, callbacks = {} }
function le:GetActiveLayoutName() return "Modern" end
function le:AddFrame(holder) self.holder = holder end
function le:AddFrameSettings() end
function le:RegisterCallback(event, callback) self.callbacks[event] = callback end
env.LibStub = function(name)
    if name == "FlareEditMode" then return le end
    return { IsValid = function() return false end, Fetch = function(_, kind, n) return kind .. "/" .. n end }
end
env.IsInInstance = function() return false, "none" end
env.UnitAffectingCombat = function() return false end
env.UnitOnTaxi = function() return false end
env.IsCursorVisible = function() return true end
env.IsInGroup = function() return false end
env.UnitExists = function() return false end
env.UnitLevel = function() return 35 end
env.GetQuestDifficultyColor = function() return env.CreateColor(1, 1, 0, 1) end
env.HaveQuestData = function() return false end
env.GetRealZoneText = function() return "Westfall" end
env.GetZoneText = function() return "Westfall" end
env.GetSubZoneText = function() return "" end
env.GetQuestLogSpecialItemInfo = noop
env.GetQuestLogCompletionText = function() return "" end
env.GetQuestProgressBarPercent = function() return 0 end
env.GetCurrentKeyBoardFocus = noop
env.C_Texture = { GetAtlasInfo = noop }
env.Enum = { QuestTag = {}, QuestFrequency = { Daily = 1, Weekly = 2 }, CraftingReagentType = { Basic = 1 } }
env.ELITE, env.COMPLETE = "Elite", "Complete"
env.GREEN_FONT_COLOR = env.CreateColor(0, 1, 0, 1)
env.canaccessvalue = function() return true end
env.canaccessallvalues = env.canaccessvalue
env.GetMoney = function() return 0 end
env.GetMoneyString = function(amount) return amount .. "c" end
env.C_TradeSkillUI = { GetRecipesTracked = function() return {} end }

-- the quest log: 1 in progress, 2 complete before login, 9 a hidden task
local log = {
    { isHeader = true, title = "Westfall" },
    { questID = 1, title = "Patrol Moonbrook", level = 20 },
    { questID = 2, title = "Collect the Oats", level = 20 },
    { questID = 9, title = "Hidden Task", level = 20, isHidden = true, isTask = true },
}
local done = { [2] = true }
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
    GetQuestWatchType = function() return 1 end,
    IsOnMap = function() return true end,
    GetDistanceSqToQuest = function() return 10, true end,
    IsComplete = function(id) return done[id] or false end,
    IsFailed = function() return false end,
    GetQuestObjectives = function() return {} end,
    GetQuestTimers = function() return {} end,
    GetTimeAllowed = function() return 0 end,
    GetQuestTagInfo = noop,
    GetNextWaypointText = function() return "" end,
    GetRequiredMoney = function() return 0 end,
    IsPushableQuest = function() return false end,
}
env.C_SuperTrack = { GetSuperTrackedQuestID = function() return 0 end, SetSuperTrackedQuestID = noop }

local db = { enabled = true, frameStyle = "custom", zoneHeaders = true, zoneFirst = true, completeSound = "whisper" }
local played = {}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    BronzeIcon = {
        Apply = function(icon, path) icon:SetTexture(path); icon.FlareUI_Light = icon.FlareUI_Light or icon:GetParent():CreateTexture() end,
        Paint = noop,
    },
    modules = {},
    db = { profile = { objectivetracker = db, tweaks = {} } },
    PALETTE = { bronze4 = { 0.7, 0.4, 0.2 }, bronze5 = { 0.8, 0.6, 0.3 } },
    BORDER_COLOR = env.CreateColor(0.7, 0.4, 0.2, 1),
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
    SoftColor = function(r, g, b) return r, g, b end,
    LayoutHome = function(layouts, key) layouts[key] = layouts[key] or {} return layouts[key] end,
    EditSections = function() return noop, {} end,
    GetFontPath = function(name) return "Fonts/" .. name end,
    SetFont = function(widget, ...) widget:SetFont(...) end,
    GetWantedFont = function(widget) return widget:GetFont() end,
    ApplyShadow = noop,
    PixelSize = function() return 1 end,
    BorderEdgeSize = function(_, size) return size end,
    -- the shared alert player (Modules/Chat.lua)
    PlayAlertSound = function(pick) played[#played + 1] = pick end,
}
ui:load("Modules/ObjectiveTracker.lua", ns)
local ot = ns.ObjectiveTracker
env.ObjectiveTrackerFrame = env.CreateFrame("Frame", nil, env.UIParent)

local function event(name, ...)
    ui:emit(name, ...)
    ui:flushTimers()
end
local function update() event("QUEST_LOG_UPDATE") end
local function case(name, fn)
    local before = #played
    fn()
    return #played - before, name
end

-- login: the tracker starts and the world loads at 100; quest 2 is already complete
ui.time = 100
assert(ot:ShouldLoad())
ot:Init()
ui:flushTimers()
event("PLAYER_ENTERING_WORLD")
update()

local n = case("login", function()
    ui.time = 120
    update()
end)
assert(n == 0, "no sound at login for a quest already complete")

n = case("first seen complete", function()
    -- a quest the log reports late, already complete (no accept): only noted
    log[#log + 1] = { questID = 10, title = "Late in the Log", level = 20 }
    done[10] = true
    update()
end)
assert(n == 0, "no sound for a quest first seen already complete")

n = case("turns complete", function()
    done[1] = true
    update()
end)
assert(n == 1 and played[#played] == "whisper", "one sound, the one picked, as quest 1 turns complete")

n = case("never twice", function()
    update()
    event("UNIT_QUEST_LOG_CHANGED", "player")
    done[1] = false   -- an item dropped: incomplete again, then complete again
    update()
    done[1] = true
    update()
end)
assert(n == 0, "never twice for one quest")

n = case("a hidden task", function()
    done[9] = true
    update()
end)
assert(n == 0, "hidden quests and tasks make no sound")

n = case("complete on accept", function()
    -- accepted with its items already in the bags: complete at once, or a moment after the accept
    log[#log + 1] = { questID = 3, title = "Already Done", level = 20 }
    log[#log + 1] = { questID = 4, title = "Done a Moment Later", level = 20 }
    done[3] = true
    event("QUEST_ACCEPTED", 3)
    event("QUEST_ACCEPTED", 4)
    update()
    ui.time = 121
    done[4] = true
    update()
end)
assert(n == 0, "no sound for a quest complete as it is accepted")

n = case("in progress after the accept", function()
    log[#log + 1] = { questID = 5, title = "Kill Ten Boars", level = 20 }
    event("QUEST_ACCEPTED", 5)
    update()
    ui.time = 200
    done[5] = true
    update()
end)
assert(n == 1, "a quest accepted in progress sounds when it turns complete")

n = case("off", function()
    log[#log + 1] = { questID = 6, title = "Off Quest", level = 20 }
    update()
    db.completeSound = "off"
    done[6] = true
    update()
    -- turned on again: quests completed while it was off stay quiet
    db.completeSound = "toast"
    update()
    update()
end)
assert(n == 0, "no sound while Off, nor for what completed then")

n = case("zoning in", function()
    log[#log + 1] = { questID = 7, title = "Zone Quest", level = 20 }
    update()
    ui.time = 300
    event("PLAYER_ENTERING_WORLD")
    done[7] = true   -- read complete while the log fills in after the loading screen
    update()
end)
assert(n == 0, "no sound while the log fills in after a loading screen")

n = case("after zoning in", function()
    log[#log + 1] = { questID = 8, title = "Late Quest", level = 20 }
    update()
    ui.time = 310
    done[8] = true
    update()
end)
assert(n == 1 and played[#played] == "toast", "sounds again once the log has settled")

n = case("abandoned and taken again", function()
    -- quest 1 left the log (abandoned): taken again later, it may sound once more
    table.remove(log, 2)
    done[1] = nil
    event("QUEST_REMOVED", 1)
    table.insert(log, 2, { questID = 1, title = "Patrol Moonbrook", level = 20 })
    event("QUEST_ACCEPTED", 1)
    update()
    ui.time = 400
    done[1] = true
    update()
end)
assert(n == 1, "a quest taken again sounds again")

print("PASS: quest tracker Quest Complete Sound")
