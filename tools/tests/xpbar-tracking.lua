local ui, ns, unit, edit = dofile("tools/tests/fixtures/party-world.lua")
local env = ui.env
env.BreakUpLargeNumbers = tostring
env.GetXPExhaustion = function() return 90 end
env.MAX_REPUTATION_REACTION = 8
env.REPUTATION, env.HONOR, env.LEVEL, env.HONOR_LEVEL_LABEL = "Reputation", "Honor", "Level", "Honor %d"
env.PLAYER_FACTION_COLOR_ALLIANCE = env.CreateColor(0.25, 0.3, 0.8)
env.FACTION_GREEN_COLOR = env.CreateColor(0, 1, 0)
env.UnitHonorLevel = function() return 5 end
env.UnitHonor = function() return 200 end
env.UnitHonorMax = function() return 400 end
env.UnitSex = function() return 2 end
env.GetText = function(key) return key == "FACTION_STANDING_LABEL5" and "Friendly" or key end
env.SecondsToTime = function(seconds) return seconds .. "s" end
local xp, xpMax, tracksXP, tracksHonor = 300, 1000, true, false
env.UnitXP = function() return xp end
env.UnitXPMax = function() return xpMax end
env.GameRulesUtil = { CanShowExperienceBar = function() return tracksXP end }
env.C_PvP = { IsActiveBattlefield = function() return tracksHonor end }
local faction = { name = "Stormwind", factionID = 72, reaction = 5, currentReactionThreshold = 100, nextReactionThreshold = 500, currentStanding = 200 }
local friend, paragon, major
env.C_Reputation = {
    GetWatchedFactionData = function() return faction end,
    IsFactionParagonForCurrentPlayer = function() return paragon end,
    GetFactionParagonInfo = function() return 150, 100, nil, true end,
    IsMajorFaction = function() return major ~= nil end,
}
env.C_MajorFactions = { GetMajorFactionData = function() return major end }
env.C_GossipInfo = { GetFriendshipReputation = function() return friend end }
local quest = {
    { isHeader = true },
    { questID = 1, title = "Ready quest", ready = true, onMap = true, xp = 200 },
    { questID = 2, title = "Other zone", xp = 100 },
    { questID = 3, title = "Local quest", onMap = true, xp = 50 },
}
local scans = 0
local function questByID(id) return quest[id + 1] end
env.C_QuestLog = {
    GetNumQuestLogEntries = function() scans = scans + 1; return #quest end,
    GetInfo = function(i) return quest[i] end,
    IsOnMap = function(id) return questByID(id).onMap end,
    ReadyForTurnIn = function(id) return questByID(id).ready end,
    IsComplete = function() return false end,
}
env.GetQuestLogRewardXP = function(id) return questByID(id).xp end
env.GameTooltip.IsOwned = function(self, owner) return self.owner == owner end
env.GameTooltip.AddDoubleLine = function(self, left, right)
    self:AddLine(left .. " " .. right)
end
env.CreateFrame("Frame", "MainStatusTrackingBarContainer")
env.CreateFrame("Frame", "StatusTrackingBarManager"):RegisterEvent("PLAYER_XP_UPDATE")
ns.AddonMedia = function() return { "External bar" } end
local refreshes = 0
ns.Visibility = { Refresh = function() refreshes = refreshes + 1 end }
ui:load("Modules/XPBar.lua", ns)
local bar = ns.XPBar
local ab = ns.db.profile.actionbars
local db = ab.xpbar
ab.enabled, db.enabled, db.questXP, db.tooltip = true, true, true, true
db.textMode, db.textFormat, db.questXPMode = "HOVER", "BOTH", "zone"
db.bubbles = true
assert(bar:ShouldLoad() and bar.TextValue() == "hover,percent,value,max")
local textureChoices = bar.LookChoices("texture")
assert(textureChoices[#textureChoices][1] == "External bar")
bar:Init()
ui:flushTimers()
local frame = bar:GetFrame()
local left, right = frame.Left, frame.Right
assert(not env.MainStatusTrackingBarContainer:IsShown() and not env.StatusTrackingBarManager:IsEventRegistered("PLAYER_XP_UPDATE"))
assert(refreshes == 1 and frame.Pip:IsShown())
assert(left:GetValue() == 0.3 and right:GetValue() == 0.25)
assert(left.info.quest == 200 and left.info.questOpen == 50 and left.info.rested == 90 and scans == 1)
assert(left.Quest:IsShown() and left.QuestOpen:IsShown() and left.Rested:GetWidth() > left.Quest:GetWidth())
assert(left.Bubbles[19][1]:IsShown() and not left.Text:IsShown())
left:RunScript("OnEnter")
assert(left.Text:IsShown() and env.GameTooltip:IsShown())
assert(table.concat(env.GameTooltip.lines, "\n"):find("Ready quest 200", 1, true))
left:RunScript("OnLeave")
assert(not left.Text:IsShown() and not env.GameTooltip:IsShown())

xp, ui.time = 400, 175
ui:emit("CVAR_UPDATE", "unrelated")
assert(#ui.timers == 0)
ui:emit("PLAYER_XP_UPDATE", "player")
ui:emit("UPDATE_EXHAUSTION")
assert(#ui.timers == 1)
ui:flushTimers()
assert(left:GetValue() == 0.4 and left.Flash.anim:IsPlaying() and scans == 1)
left:RunScript("OnEnter")
assert(table.concat(env.GameTooltip.lines, "\n"):find("XP per hour 4800", 1, true))
left:RunScript("OnLeave")
db.questXPMode, db.style = "all", "double"
bar:Refresh()
assert(left.info.questOpen == 150 and scans == 2 and not frame.Pip:IsShown())
assert(select(2, right:GetPoint()) == left and right:GetWidth() == left:GetWidth())
bar.SetTextValue("remaining")
bar:Refresh()
assert(bar.TextAlways() and left.Text:GetText():find("XP  600 to go", 1, true))
-- Rested XP: the bonus as a share of the level, before the quest XP; no bonus, no text
do
    local rest, want = env.GetXPExhaustion, math.floor(90 / left.info.max * 100 + 0.5)
    assert(not left.Text:GetText():find("Rested", 1, true))
    bar.SetTextValue("always,remaining,rested")
    bar:Refresh()
    assert(left.Text:GetText():find("XP  600 to go  Rested " .. want .. "%  +", 1, true), left.Text:GetText())
    env.GetXPExhaustion = function() return nil end
    bar:Refresh()
    assert(not left.Text:GetText():find("Rested", 1, true))
    env.GetXPExhaustion = rest
    bar.SetTextValue("remaining")
    bar:Refresh()
end
assert(frame:GetFrameStrata() == "MEDIUM", "above the minimap, which a click raises in LOW (11-25)")
frame:SetAlpha(0.01)
assert(not left:IsMouseEnabled())
frame:SetAlpha(1)
assert(left:IsMouseEnabled())

-- Show Pet XP: the pet's XP in the second section, reputation back with no pet out
do
    local petOut = true
    env.GetPetExperience = function() return 250, 1000 end
    local exists, uname, ulevel = env.UnitExists, env.UnitName, env.UnitLevel
    env.UnitExists = function(u) if u == "pet" then return petOut end return exists(u) end
    env.UnitName = function(u) if u == "pet" then return "Wolf" end return uname(u) end
    env.UnitLevel = function(u) if u == "pet" then return 12 end return ulevel(u) end
    assert(right.info.kind == "rep", "off: reputation as before")
    db.petXP = true
    bar:Refresh()
    assert(right.info.kind == "pet" and right:GetValue() == 0.25, "on: the pet's XP")
    right:RunScript("OnEnter")
    assert(table.concat(env.GameTooltip.lines, "\n"):find("Wolf", 1, true))
    right:RunScript("OnLeave")
    petOut = false
    ui:emit("UNIT_PET", "player")
    ui:flushTimers()
    assert(right.info.kind == "rep", "no pet out: reputation")
    db.petXP = false
    env.UnitExists, env.UnitName, env.UnitLevel = exists, uname, ulevel
    bar:Refresh()
end

tracksXP, tracksHonor = false, true
ui:emit("PLAYER_LEVEL_UP")
ui:flushTimers()
assert(left.info.kind == "rep" and right.info.kind == "honor")
-- XP Text's Standing: the standing after the faction's name, only when ticked
-- (the settings dropdown ticks it through the spec, so the spec must know the token)
env.tContains = env.tContains or function(list, value)
    for _, v in ipairs(list) do if v == value then return true end end
    return false
end
assert(ns.Conditions.Toggle("hover,value", "standing", bar.TEXT_SPEC) == "hover,value,standing", "Standing can be ticked")
assert(ns.Conditions.Toggle("hover,value,standing", "standing", bar.TEXT_SPEC) == "hover,value", "and unticked")
assert(left.Text:GetText():find("Stormwind  ", 1, true) and not left.Text:GetText():find("(Friendly)", 1, true), "off: the name alone")
bar.SetTextValue("always,remaining,standing")
bar:Refresh()
assert(left.Text:GetText():find("Stormwind (Friendly)  300 to go", 1, true), left.Text:GetText())
bar.SetTextValue("remaining")
bar:Refresh()
paragon = true
ui:emit("UPDATE_FACTION")
ui:flushTimers()
assert(left.info.value == 150 and left.Text:GetText():find("0 to go", 1, true))
paragon, major = false, { renownLevelThreshold = 1000, renownReputationEarned = 350 }
bar:Refresh()
assert(left:GetValue() == 0.35)
major, friend = nil, { friendshipFactionID = 1, reaction = "Best Friend" }
bar:Refresh()
assert(left.info.capped and left.Text:GetText() == "Stormwind")
friend, faction = nil, nil
bar:Refresh()
assert(left.info.kind == "honor" and not right:IsShown())
tracksHonor = false
bar:Refresh()
assert(not frame:IsShown())
ui.editing = true
edit.callbacks.enter()
assert(frame:IsShown() and left:GetValue() == 0.6 and right:GetValue() == 0.4)
-- a fight in Edit Mode shows the live bar, and the sample again after it
ui:emit("PLAYER_REGEN_DISABLED")
assert(not frame:IsShown())
ui:emit("PLAYER_REGEN_ENABLED")
assert(frame:IsShown())
frame.moved(frame, "Custom", "BOTTOM", 18.2, 23.7)
edit.callbacks.layout("Custom")
local point, _, _, x, y = frame:GetPoint()
assert(point == "BOTTOM" and x == 18 and y == 24)
local sample = bar.CreateSample(env.UIParent)
local width = bar.DrawSample(sample)
assert(width == 248 and not sample.Left:IsMouseEnabled())
-- All 19 dividers keep adjacent one-pixel strokes when the bar moves between pixels.
do
    local pixel = 0.75
    ns.PixelSize = function() return pixel end
    db.bubbles = 20
    for _, origin in ipairs({ 11.25, 11.5 }) do
        left.left = origin
        bar:Refresh()
        for i, pair in ipairs(left.Bubbles) do
            local boundary = math.floor((origin + left:GetWidth() * i / 20) / pixel + 0.5)
            for side, stroke in ipairs(pair) do
                local offset = select(4, stroke:GetPoint())
                assert(stroke:IsShown() and stroke:GetWidth() == pixel)
                assert(math.abs((origin + offset) / pixel - (boundary + side - 2)) < 1e-6)
            end
        end
    end
end
-- The sample has 60% XP, 10% quest XP and 20% rested bonus.
do
    db.questXP, db.restStyle = true, "stripes"
    bar.DrawSample(sample)
    local section = sample.Left
    local w = section:GetWidth()
    assert(section.RestBand:IsShown() and section.XPEdge:IsShown() and not section.Rested:IsShown())
    assert(math.abs(select(4, section.XPEdge:GetPoint()) - w * 0.6) < 0.001)
    assert(math.abs(select(4, section.RestBand:GetPoint()) - w * 0.7) < 0.001)
    assert(math.abs(section.RestBand:GetWidth() - w * 0.2) < 0.001)
    db.restStyle = "original"
    bar.DrawSample(sample)
    assert(section.Rested:IsShown() and not section.RestBand:IsShown() and not section.XPEdge:IsShown())
end
-- Edit Mode snapping: flush on or under the action bars (in their own scale), or on the screen's edges
do
    local xpf = env.CreateFrame("Frame", nil, env.UIParent)
    xpf.left, xpf.width, xpf.height = 300, 560, 14
    local main = env.CreateFrame("Frame", "MainActionBar", env.UIParent)
    main.left, main.width, main.height, main.top = 250, 600, 50, 120
    xpf.top = 128   -- its bottom 6 above the bar's top
    local x, y = bar.SnapTarget(xpf)
    assert(x == 550 and y == 127, "resting on the bar, centred on it: " .. tostring(x) .. " " .. tostring(y))
    xpf.top = 68    -- its top 2 under the bar's bottom (70)
    x, y = bar.SnapTarget(xpf)
    assert(x == 550 and y == 63, "hanging under it")
    -- a bar at 0.5 scale: its edges in the XP bar's units
    main:SetScale(0.5)
    main.left, main.width, main.top, main.height = 500, 1200, 240, 100   -- 250..850, top 120 on screen
    xpf.top = 128
    x, y = bar.SnapTarget(xpf)
    assert(x == 550 and y == 127, "in its scale")
    main:SetScale(1)
    main:Hide()
    xpf.top = 20    -- its bottom 6 above the screen's
    x, y = bar.SnapTarget(xpf)
    assert(x == 580 and y == 7, "on the screen's bottom edge")
    xpf.top = 300
    assert(bar.SnapTarget(xpf) == nil, "nothing near")
end
-- Watch Gained Reputation (12-18): the biggest gain of a frame wins; a tie keeps the watched faction; losses and the
-- switch off never change it
do
    local standings = { [72] = 200, [47] = 1000, [69] = 50 }
    local watchedNow, sets = 72, {}
    env.C_Reputation.GetNumFactions = function() return 3 end
    local ids = { 72, 47, 69 }
    env.C_Reputation.GetFactionDataByIndex = function(i) return { factionID = ids[i], currentStanding = standings[ids[i]] } end
    env.C_Reputation.GetWatchedFactionData = function() return { factionID = watchedNow } end
    env.C_Reputation.SetWatchedFactionByID = function(id) sets[#sets + 1] = id; watchedNow = id end
    ui:flushTimers()
    ui:emit("FACTION_STANDING_CHANGED", 47, 1100)
    ui:flushTimers()
    assert(#sets == 0, "off: the watched faction stays")
    db.watchGained = true
    bar:Refresh()
    -- one quest: +100 Ironforge, +25 Darnassus
    ui:emit("FACTION_STANDING_CHANGED", 69, 75)
    ui:emit("FACTION_STANDING_CHANGED", 47, 1100)
    ui:flushTimers()
    assert(#sets == 1 and sets[1] == 47, "the biggest gain wins")
    -- a tie with the watched faction keeps it
    ui:emit("FACTION_STANDING_CHANGED", 69, 175)
    ui:emit("FACTION_STANDING_CHANGED", 47, 1200)
    ui:flushTimers()
    assert(#sets == 1, "a tie keeps the watched faction")
    -- a loss never switches
    ui:emit("FACTION_STANDING_CHANGED", 72, 100)
    ui:flushTimers()
    assert(#sets == 1, "a loss doesn't switch")
    ui:emit("FACTION_STANDING_CHANGED", 72, 150)
    ui:flushTimers()
    assert(#sets == 2 and sets[2] == 72, "a gain after the loss does")
    db.watchGained = false
    bar:Refresh()
end
-- the Data Bar's Experience and Reputation read the same sections and lines
do
    bar.NoteXP()
    assert(bar.Experience().kind == "xp")
    faction = nil
    env.C_Reputation.GetWatchedFactionData = function() return nil end
    assert(bar.Reputation() == nil and bar.TipLines({ kind = "none" }) == false)
    -- a faction handed in is read the same way, tracked or not (the Data Bar's menu)
    local other = bar.Reputation({ name = "Booty Bay", factionID = 21, reaction = 5, currentReactionThreshold = 3000, nextReactionThreshold = 9000, currentStanding = 4500 })
    assert(other.name == "Booty Bay" and other.value == 1500 and other.max == 6000 and not other.capped)
end
print("PASS: XP/reputation/honor tracking, XP overlays, and layout controls")
