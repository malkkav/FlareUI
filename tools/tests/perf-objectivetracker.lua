-- Run from the repository root with Lua 5.1 or LuaJIT.
-- The objective tracker's By Distance check, through the whole module: each distance tick reads the
-- quest log again only when the quests' order by distance has really changed (checked against a full sort
-- of 500 random cases, with ties and quests off the continent), and it sorts the last order once, reusing
-- it while the player moves without changing it.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
local function noop() end
Widget.GetRect = function(self) return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end

local le = { SettingType = { Slider = "slider", Dropdown = "dropdown" }, callbacks = {} }
function le:GetActiveLayoutName() return "Modern" end
function le:AddFrame() end
function le:AddFrameSettings() end
function le:RegisterCallback(event, callback) self.callbacks[event] = callback end
env.LibStub = function(name)
    if name == "FlareEditMode" then return le end
    return { IsValid = function() return false end, Fetch = function(_, kind, name) return kind .. "/" .. name end }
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
env.GetMoney = function() return 0 end
env.GetMoneyString = function(amount) return amount .. "c" end
env.MenuUtil = { CreateContextMenu = noop }
env.C_TradeSkillUI = { GetRecipesTracked = function() return {} end }

-- the quest log: one zone, every quest tracked; a false distance is a quest off this continent
local count, distances = 0, {}
local logReads = 0
env.C_QuestLog = {
    GetNumQuestLogEntries = function() logReads = logReads + 1; return count + 1 end,
    GetMaxNumQuestsCanAccept = function() return 25 end,
    GetInfo = function(index)
        if index == 1 then return { isHeader = true, title = "Westfall" } end
        return { questID = index - 1, title = "Quest " .. (index - 1), level = 10 }
    end,
    GetTitleForQuestID = function(id) return "Quest " .. id end,
    GetLogIndexForQuestID = function(id) return id + 1 end,
    GetQuestWatchType = function() return 1 end,
    IsOnMap = function() return true end,
    GetDistanceSqToQuest = function(id)
        local distance = distances[id]
        if not distance then return nil, false end
        return distance, true
    end,
    IsComplete = function() return false end,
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

-- sorts made by the module, counted
local sorts = 0
env.table = setmetatable({ sort = function(...) sorts = sorts + 1; return table.sort(...) end }, { __index = table })

local db = { enabled = true, frameStyle = "custom", sortByDistance = true, zoneFirst = false, maxHeight = 400 }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    BronzeIcon = {
        Apply = function(icon, path) icon:SetTexture(path); icon.FlareUI_Light = icon.FlareUI_Light or icon:GetParent():CreateTexture() end,
        Paint = noop,
    },
    modules = { Tweaks = { initialized = true } },
    db = { profile = { objectivetracker = db, tweaks = {} } },
    PALETTE = { bronze4 = { 0.7, 0.4, 0.2 }, bronze5 = { 0.8, 0.6, 0.3 } },
    BORDER_COLOR = env.CreateColor(0.7, 0.4, 0.2, 1),
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
    SoftColor = function(r, g, b) return r, g, b end,
    LayoutHome = function(layouts, key) layouts[key] = layouts[key] or {}; return layouts[key] end,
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
    OwnGameTooltip = function(owner, anchor) env.GameTooltip:SetOwner(owner, anchor) end,
    ShowDialog = noop,
}
ui:load("Modules/ObjectiveTracker.lua", ns)
local ot = ns.ObjectiveTracker
-- the distance check's ticker, kept to be run by the test (the fixture would run it once and drop it)
local sortTick
local newTicker = env.C_Timer.NewTicker
env.C_Timer.NewTicker = function(delay, callback)
    if delay == ot.C.SORT_TICK then
        assert(not sortTick, "one distance ticker")
        sortTick = callback
        return { Cancel = noop }
    end
    return newTicker(delay, callback)
end
env.ObjectiveTrackerFrame = env.CreateFrame("Frame", nil, env.UIParent)
assert(ot:ShouldLoad())
ot:Init()
assert(sortTick, "By Distance checks on a ticker")

-- a quest log with these distances, drawn: the tracker's last sort saw them
local function drawn(list)
    count = #list
    distances = {}
    for i, distance in ipairs(list) do distances[i] = distance end
    ui:emit("QUEST_LOG_UPDATE")
    ui:flushTimers()
    ui:flushTimers()
end
-- the player moved: the quests are now this far; what the tick did
local function moved(list)
    distances = {}
    for i, distance in ipairs(list) do distances[i] = distance end
    logReads, sorts = 0, 0
    sortTick()
    return logReads, sorts
end
local function order(list)
    local ids = {}
    for i = 1, #list do ids[i] = i end
    local function far(i) return list[i] or math.huge end
    table.sort(ids, function(x, y) if far(x) ~= far(y) then return far(x) < far(y) end return x < y end)
    return ids
end

-- 500 random cases: the log is read again exactly when a full sort's order changed
math.randomseed(872)
local seen = {}
for _ = 1, 500 do
    local old, new = {}, {}
    local n = math.random(1, 30)
    for i = 1, n do
        old[i] = math.random(0, 10)
        new[i] = math.random(0, 10)
        -- now and then a quest off the continent (no distance)
        if math.random(1, 8) == 1 then old[i] = false end
        if math.random(1, 8) == 1 then new[i] = false end
    end
    local a, b = order(old), order(new)
    local changed = false
    for i = 1, n do if a[i] ~= b[i] then changed = true end end
    drawn(old)
    local reads = moved(new)
    assert((reads > 0) == changed, "the adjacent-order check must match a full sort")
    seen[changed] = true
end

assert(seen[true] and seen[false], "both kinds of case came up")

-- moving without changing the order: the last order is sorted once, then reused
drawn({ 10, 20 })
local reads, sortsMade = moved({ 9, 19 })
assert(reads == 0 and sortsMade == 1, "nearer, same order: no log read, one sort")
reads, sortsMade = moved({ 8, 18 })
assert(reads == 0 and sortsMade == 0, "the sorted order is reused")
reads, sortsMade = moved({ 8, 18 })
assert(reads == 0 and sortsMade == 0, "standing still: nothing")
reads = moved({ 18, 8 })
assert(reads == 1, "the order changed: the log is read once")

-- a quest off the continent sorts last, after every quest with a distance
drawn({ 10, 20, false })
reads = moved({ 9, 19, false })
assert(reads == 0, "a quest with no distance stays last")

-- (12-16 audit Q13) no distance checks in a fight: the order is frozen there anyway
do
    drawn({ 10, 20 })
    ui.combat = true
    local reads = moved({ 30, 5 })
    ui.combat = false
    assert(reads == 0, "a fight skips the distance check")
end
-- the edge fade is never taller than the part cut off: a list a few px too long keeps its last quest readable
do
    db.maxHeight = 5000
    drawn({ 10, 20, 30, 40, 50, 60, 70, 80 })
    local scroll = ui:find(function(w) return w:GetParent() == env.FlareUI_ObjectiveTracker and w:IsObjectType("ScrollFrame") end)
    local content = scroll:GetScrollChild()
    local full = content:GetHeight()
    local function ends()   -- the first and the last line's opacity
        local first, last
        for _, w in ipairs(ui.widgets or ui.frames) do
            if w.ftY and w:GetParent() == content and w:IsShown() then
                if not first or w.ftY > first.ftY then first = w end
                if not last or w.ftY < last.ftY then last = w end
            end
        end
        return first:GetAlpha(), last:GetAlpha()
    end
    local function over(px) db.maxHeight = full - px; ot:Render(); return ends() end
    local first, last = over(0)
    assert(first == 1 and last == 1, "a list that fits doesn't fade")
    for _, px in ipairs({ 1, 4 }) do
        first, last = over(px)
        assert(first == 1 and last >= 0.7, px .. " px too long: the last line stays readable, got " .. last)
    end
    ot.ScrollBy(-1)
    first, last = ends()
    assert(first >= 0.7 and last == 1, "scrolled those 4 px: the first line stays readable, got " .. first)
    scroll:SetVerticalScroll(0)
    first, last = over(60)
    assert(first == 1 and last == ot.C.EDGE_MIN, "a long list still fades at its cut edge")
    db.maxHeight = 400
end
print("PASS: quest rank cache matches 500 full-sort oracles, handles ties/infinite distance and reuses unchanged ranks")
