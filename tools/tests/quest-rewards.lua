-- Modules/QuestRewards.lua: the coin on the reward worth most, and Space and Number Keys in NPC Dialogs
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local function Is(a, b, what) if a ~= b then error(("%s: got %s, wanted %s"):format(what, tostring(a), tostring(b)), 2) end end

-- WORLD ------------------------------------------------------------------------------------------
local prices, rewards, requests, down, overrides, clicks = {}, {}, {}, {}, {}, {}
env.C_Item = {
    GetItemInfo = function(item)
        local id = tonumber(tostring(item):match("%d+"))
        if prices[id] then return "n", "l", 1, 1, 1, "", "", 1, "", 1, prices[id] end
    end,
    RequestLoadItemDataByID = function(id) requests[#requests + 1] = id end,
}
local function Info(i) local r = rewards[i] or {} return "n", 1, r.count, 1, true, r.id end
env.GetQuestItemInfo = function(kind, i) assert(kind == "choice") return Info(i) end
env.GetQuestLogChoiceInfo = Info
env.GetQuestItemLink = function(_, i) return rewards[i] and rewards[i].id and "item:" .. rewards[i].id end
env.GetQuestLogItemLink = env.GetQuestItemLink
env.GetNumQuestChoices = function() return #rewards end
env.GetNumActiveQuests = function() return 1 end
env.IsKeyDown = function(key) return down[key] == true end
env.RegisterStateDriver = function(_, state, condition) assert(state == "combat" and condition == "[combat] combat; peace") end
env.SetOverrideBindingClick = function(_, priority, key, name)
    assert(not ui.combat and priority, "bound in combat")
    overrides[key] = name
end
env.SetOverrideBinding = function(_, _, key, action)
    assert(not ui.combat and action == nil)
    overrides[key] = nil
end
env.ClearOverrideBindings = function() assert(not ui.combat) env.wipe(overrides) end
env.ScrollBoxListMixin = { Event = { OnUpdate = "OnUpdate" } }

local function Frame(name, parent)
    local f = env.CreateFrame("Frame", name, parent or env.UIParent)
    f:Hide()
    return f
end
local function Button(name, parent, label)
    local b = env.CreateFrame("Button", name, parent)
    b.Icon = b:CreateTexture()
    b.GetID = function(self) return self.id end
    b:SetScript("OnClick", function() clicks[#clicks + 1] = label or name end)
    return b
end
local quest, gossip = Frame("QuestFrame"), Frame("GossipFrame")
local panels = {}
for _, name in ipairs({ "Reward", "Progress", "Detail", "Greeting" }) do panels[name] = Frame("QuestFrame" .. name .. "Panel", quest) end
Button("QuestFrameCompleteQuestButton", panels.Reward)
Button("QuestFrameCompleteButton", panels.Progress)
Button("QuestFrameAcceptButton", panels.Detail)
local tiles, small = Frame("QuestInfoRewardsFrame", panels.Reward), Frame("MapQuestInfoRewardsFrame")
tiles.RewardButtons, small.RewardButtons = {}, {}
for i = 1, 4 do
    for frame, size in pairs({ [tiles] = "large", [small] = "small" }) do
        local b = Button(nil, frame, size .. i)
        b.id, b.type, b.objectType, b.smallItemButton = i, "choice", "item", size == "small"
        frame.RewardButtons[i] = b
    end
end
env.QuestInfoFrame = { rewardsFrame = tiles }
local function Fill()
    local frame = env.QuestInfoFrame.rewardsFrame
    frame:SetShown(#rewards > 0)
    for i, b in ipairs(frame.RewardButtons) do
        b:SetShown(rewards[i] ~= nil)
        b.type = rewards[i] and rewards[i].fixed and "reward" or "choice"
        b.objectType = rewards[i] and rewards[i].currency and "currency" or "item"
    end
end
env.QuestInfo_ShowRewards = Fill
env.QuestInfo_Display = function() Fill() end
env.QuestFrameGreetingPanel_OnShow = function() end
local greeting = {}
env.QuestFrameGreetingPanel.titleButtonPool = { EnumerateActive = function()
    local set = {}
    for _, b in ipairs(greeting) do set[b] = true end
    return pairs(set)
end }
local rows = {}
gossip.GreetingPanel = env.CreateFrame("Frame", nil, gossip)
local box = env.CreateFrame("Frame", nil, gossip.GreetingPanel)
gossip.GreetingPanel.ScrollBox = box
box.ForEachFrame = function(_, func) for _, r in ipairs(rows) do func(r.button, r.data) end end

local db = {}
local ns = { db = { profile = { objectivetracker = db } }, IsGamepadUI = function() return ui.gamepad end }
ui:load("Modules/QuestRewards.lua", ns)
local QR = ns.QuestRewards

local function Settle() for _ = 1, 3 do ui:flushTimers() end end
local function Coins(frame)
    local out = {}
    for i, b in ipairs(frame.RewardButtons) do
        local coin = QR.coins[b]
        if coin and coin:IsShown() then out[#out + 1] = i end
    end
    return table.concat(out, ",")
end
local function Close() quest:Hide() gossip:Hide() for _, p in pairs(panels) do p:Hide() end end
local function Open(name, event)
    for _, p in pairs(panels) do p:Hide() end
    panels[name]:Show()
    quest:Show()
    ui:emit(event)
    Settle()
end
-- a key as the game sends it: to its override, whose secure click acts on one phase
local keyDownMode = true
local function Phase(key, isDown)
    local name = overrides[key]
    down[key] = isDown or nil
    if not name then return false end
    local proxy = env[name]
    proxy:RunScript("PreClick", "LeftButton", isDown)
    local target = proxy:GetAttribute("clickbutton")
    if isDown == keyDownMode and target then target:Click("LeftButton") end
    proxy:RunScript("PostClick", "LeftButton", isDown)
    return true
end
local function Press(key)
    local count = #clicks
    local ours = Phase(key, true)
    Phase(key, false)
    Settle()
    assert(#clicks <= count + 1, "one press, one action")
    return ours, clicks[count + 1]
end
local function Bound()
    local list = {}
    for key in pairs(overrides) do list[#list + 1] = key end
    table.sort(list)
    return table.concat(list, ",")
end

-- MODULE OFF -------------------------------------------------------------------------------------
rewards = { { id = 1 }, { id = 2 } }
prices = { [1] = 10, [2] = 20, [3] = 0, [4] = 0 }
ui:emit("PLAYER_LOGIN")
env.QuestInfo_Display()
Is(Coins(tiles), "", "module off: no coin")
Is(QR.hooked, nil, "module off: no hooks")

-- COIN -------------------------------------------------------------------------------------------
db.enabled = true
QR:Apply()
Is(QR.owner, nil, "keys off by default: nothing built")
Is(QR.events:IsEventRegistered("GOSSIP_SHOW"), false, "keys off: no events")
local function Coin(list, want, what)
    rewards = list
    env.QuestInfo_Display()
    Is(Coins(env.QuestInfoFrame.rewardsFrame), want, what)
end
Coin({ { id = 1 }, { id = 2 } }, "2", "the dearest")
Is(QR.coins[tiles.RewardButtons[2]]:GetAtlas(), "coin-gold", "Blizzard's coin")
Coin({ { id = 1, count = 5 }, { id = 2 } }, "1", "the stack counts")
Coin({ { id = 1 } }, "", "one choice: no coin")
Coin({ { id = 3 }, { id = 4 } }, "", "nothing sells")
Coin({ { id = 1 }, { id = 1 }, { id = 3 } }, "1,2", "a tie marks both")
Coin({ { currency = true }, { id = 2 } }, "2", "a currency has no price")
Coin({ { id = 1 }, { id = 2, fixed = true } }, "", "a fixed reward is no choice")
Coin({}, "", "cleared with the next quest")

-- prices that come late: none marked before all are known, each asked for once
requests = {}
Coin({ { id = 1 }, { id = 8 }, { id = 9 } }, "", "waits for every price")
Is(table.concat(requests, ","), "8,9", "asked for")
prices[8] = 500
ui:emit("ITEM_DATA_LOAD_RESULT", 777, true)
ui:emit("ITEM_DATA_LOAD_RESULT", 8, true)
Is(Coins(tiles), "", "one still missing")
prices[9] = 30
ui:emit("ITEM_DATA_LOAD_RESULT", 9, true)
Is(Coins(tiles), "2", "late prices")
Is(#requests, 2, "asked once")
Is(QR.events:IsEventRegistered("ITEM_DATA_LOAD_RESULT"), false, "stops listening")
Coin({ { id = 1 }, { id = 50 } }, "", "unknown item")
ui:emit("ITEM_DATA_LOAD_RESULT", 50, false)
Is(Coins(tiles), "", "an item that never loads: no coin, no loop")
Coin({ { id = 1 }, { id = 60 } }, "", "waiting again")
Coin({ { id = 2 }, { id = 1 } }, "1", "another quest meanwhile")
prices[60] = 9999
ui:emit("ITEM_DATA_LOAD_RESULT", 60, true)
Is(Coins(tiles), "1", "the old quest's item is ignored")
Coin({ {}, { id = 1 } }, "", "no item yet")
rewards = { { id = 2 }, { id = 1 } }
env.QuestInfo_ShowRewards()
Is(Coins(tiles), "1", "Blizzard's refill")

-- the quest log
env.QuestInfoFrame.rewardsFrame, env.QuestInfoFrame.questLog = small, true
Coin({ { id = 1 }, { id = 2 } }, "2", "the quest log")
Is(QR.coins[small.RewardButtons[2]]:GetWidth(), 12, "smaller coin on small tiles")
env.QuestInfoFrame.rewardsFrame, env.QuestInfoFrame.questLog = tiles, nil
env.QuestInfoFrame.rewardsFrame = nil
QR.UpdateCoins()
env.QuestInfoFrame.rewardsFrame = tiles

-- KEYS OFF ---------------------------------------------------------------------------------------
Open("Detail", "QUEST_DETAIL")
Is(Bound(), "", "option off: no keys")
Close()

-- SPACE ------------------------------------------------------------------------------------------
db.dialogSpace, db.dialogNumbers = true, true
QR:Apply()
Is(Bound(), "", "no window, no keys")
for _, mode in ipairs({ true, false }) do
    keyDownMode = mode
    Open("Detail", "QUEST_DETAIL")
    Is(Bound(), "SPACE", "offer page: Space only")
    Is(select(2, Press("SPACE")), "QuestFrameAcceptButton", "accepts")
    env.QuestFrameAcceptButton:Disable()
    Is(select(2, Press("SPACE")), nil, "greyed while the text fades in")
    env.QuestFrameAcceptButton:Enable()
    Open("Progress", "QUEST_PROGRESS")
    Is(select(2, Press("SPACE")), "QuestFrameCompleteButton", "continues")
    rewards = {}
    Fill()
    Open("Reward", "QUEST_COMPLETE")
    Is(select(2, Press("SPACE")), "QuestFrameCompleteQuestButton", "hands in")
    Close()
    Is(Bound(), "", "closed: the keys are back at once")
end
env.QuestFrameCompleteButton:Disable()
Open("Progress", "QUEST_PROGRESS")
Is(Bound(), "", "items missing: Space jumps")
env.QuestFrameCompleteButton:Enable()
Close()

-- one press, one page: a page that changes under a held key gets nothing from its release
keyDownMode = false
Open("Progress", "QUEST_PROGRESS")
local before = #clicks
Phase("SPACE", true)
Open("Reward", "QUEST_COMPLETE")
Phase("SPACE", false)
Is(#clicks, before, "a release from the page before")
Settle()
keyDownMode = true
Phase("SPACE", true)
Is(#clicks, before + 1, "the press")
Open("Detail", "QUEST_DETAIL")
Phase("SPACE", false)
Is(#clicks, before + 1, "holding goes no further")
Close()

-- walked up jumping: the key stays the game's until it comes up
down.SPACE = true
Open("Detail", "QUEST_DETAIL")
Is(Bound(), "", "Space already down")
down.SPACE = nil
Settle()
Is(Bound(), "SPACE", "after its release")

-- Blizzard's confirmation stays the player's
quest.dialog = env.CreateFrame("Frame", nil, env.UIParent)
Is(select(2, Press("SPACE")), nil, "a confirmation is up")
quest.dialog:Hide()
Is(select(2, Press("SPACE")), "QuestFrameAcceptButton", "answered")
Close()

-- 1 TO 9 -----------------------------------------------------------------------------------------
rewards = { { id = 1 }, { id = 2 }, { id = 3, fixed = true } }
env.QuestInfo_Display()
Open("Reward", "QUEST_COMPLETE")
Is(Bound(), "1,2,SPACE", "a key for each choice")
Is(select(2, Press("2")), "large2", "picks the reward only")
Is(QR.labels[tiles.RewardButtons[2]]:GetText(), "2", "numbered")
Is(QR.labels[tiles.RewardButtons[3]], nil, "a fixed reward has no number")
-- each switch alone
db.dialogSpace = false
QR:Apply()
Is(Bound(), "1,2", "Number Keys alone")
Is(select(2, Press("1")), "large1", "still picks")
db.dialogSpace, db.dialogNumbers = true, false
QR:Apply()
Is(Bound(), "SPACE", "Space alone")
Is(QR.labels[tiles.RewardButtons[2]]:IsShown(), false, "no numbers shown")
Is(select(2, Press("SPACE")), "QuestFrameCompleteQuestButton", "still hands in")
db.dialogNumbers = true
QR:Apply()
rewards = { { id = 1 } }
env.QuestInfo_Display()
Settle()
Is(Bound(), "SPACE", "one reward: nothing to pick")
Is(QR.labels[tiles.RewardButtons[1]]:IsShown(), false, "its number goes")
Close()

local active, offered = Button(nil, panels.Greeting, "active"), Button(nil, panels.Greeting, "offered")
active.id, active.isActive, offered.id, offered.isActive = 1, 1, 1, 0
greeting = { offered, active }
Open("Greeting", "QUEST_GREETING")
env.QuestFrameGreetingPanel_OnShow()
Is(Bound(), "1,2", "greeting: no Space")
Is(select(2, Press("1")), "active", "current quests first")
Is(select(2, Press("2")), "offered", "then the offered")
Close()

for i = 1, 11 do rows[i] = { button = Button(nil, box, "row" .. i), data = { index = i, info = {} } } end
rows[#rows + 1] = { button = Button(nil, box, "text"), data = {} }
gossip:Show()
ui:emit("GOSSIP_SHOW")
Settle()
Is(Bound(), "1,2,3,4,5,6,7,8,9", "gossip: nine keys, and Space jumps")
Is(select(2, Press("9")), "row9", "ninth row")
Is(QR.labels[rows[1].button]:GetText(), "1", "row numbered")
rows = { rows[1], rows[2] }
box:TriggerEvent("OnUpdate")
Settle()
Is(Bound(), "1,2", "the list changed")

-- COMBAT -----------------------------------------------------------------------------------------
ui:emit("PLAYER_REGEN_DISABLED")
ui.combat = true
Is(Bound(), "", "a fight: the keys go back")
Is(QR.labels[rows[1].button]:IsShown(), false, "and the numbers go")
box:TriggerEvent("OnUpdate")
Settle()
QR.PreClick({ slot = 1 }, nil, true)   -- (touches nothing)
db.dialogSpace, db.dialogNumbers = false, false
QR:Apply()
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
Settle()
Is(Bound(), "", "turned off in the fight")
Is(QR.events:IsEventRegistered("GOSSIP_SHOW"), false, "listens no more")
db.dialogSpace, db.dialogNumbers = true, true
QR:Apply()
Is(Bound(), "1,2", "turned on with the window open")
ui:emit("PLAYER_REGEN_DISABLED")
ui.combat = true
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
Settle()
Is(Bound(), "1,2", "back after the fight")

-- STEPPING ASIDE ---------------------------------------------------------------------------------
gossip:Hide()
Is(Bound(), "", "gossip closed")
ui:emit("GOSSIP_SHOW")   -- another addon's window: Blizzard's stays hidden
ui:emit("QUEST_DETAIL")
Settle()
Is(Bound(), "", "Blizzard's windows hidden: no keys")
ui.gamepad = true
gossip:Show()
Settle()
Is(Bound(), "", "Gamepad UI: no keys")
ui.gamepad = false
db.enabled = false
QR:Apply()
Is(Bound(), "", "module off: no keys")
env.QuestInfo_Display()
Is(Coins(tiles), "", "module off: no coin")

print("PASS quest rewards and dialog keys")
