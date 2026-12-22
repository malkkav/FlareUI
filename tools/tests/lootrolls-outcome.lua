-- Run from the repository root: luajit tools/tests/lootrolls-outcome.lua
-- Loot roll rows know a lost roll and a decided win before the roll ends: the whole of LootRolls.lua loaded
-- with client doubles, driven by START_LOOT_ROLL, the loot history and CANCEL_LOOT_ROLL. A row that is
-- won shows its gold glow (row.won); a lost one is dimmed to 0.6.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
local function noop() end
function Widget:SetHighlightAtlas(atlas) self:SetHighlightTexture(atlas) end
function Widget:SetLooping(value) self.looping = value end
function Widget:SetDuration(value) self.duration = value end
function Widget:GetDuration() return self.duration end
function Widget:IsOwned(owner) return self:GetOwner() == owner end
env.NEED, env.GREED, env.PASS = "Need", "Greed", "Pass"
env.RETRIEVING_ITEM_INFO = "Retrieving"
env.ITEM_QUALITY_COLORS = { [3] = env.CreateColor(0, 0.5, 1, 1) }
local SECRET = {}
env.canaccessvalue = function(value) return value ~= SECRET end
local group = 5
env.GetNumGroupMembers = function() return group end
env.C_ClassColor = { GetClassColor = function() return env.CreateColor(0, 0.5, 1, 1) end }
env.GameEvent = { UnregisterInternalEvent = noop }
local edit = { SettingType = { Slider = "slider", Checkbox = "checkbox" } }
function edit:AddFrame() end
function edit:AddFrameSettings() end
function edit:RefreshFrameSettings() end
function edit:RegisterCallback() end
function edit:GetActiveLayoutName() return "Modern" end
env.LibStub = function(name)
    if name == "FlareEditMode" then return edit end
    return { Fetch = function(_, kind, value) return kind .. "/" .. value end }
end
ui.time = 100
env.GetActiveLootRollIDs = function() return {} end
env.C_Loot = { GetLootRollDuration = function() return 30000 end }
env.GetLootRollItemInfo = function(id) return id + 1000, "Item " .. id, 1, 3, false, true, true end
env.GetLootRollItemLink = function(id) return "|Hitem:" .. (5000 + id) .. ":0|h[Item]|h" end
env.GetLootRollTimeLeft = function() return 20000 end
env.C_Item = {
    GetItemInfoInstant = function() return 101, "Armor", "Cloth", "", nil, 15, 0 end,
    GetDetailedItemLevelInfo = function() return 1 end,
}
local drops = {}
env.C_LootHistory = {
    GetLootHistoryTime = function() return 1000 end,
    GetAllEncounterInfos = function() return { { encounterID = 5 } } end,
    GetSortedDropsForEncounter = function() return drops end,
    GetSortedInfoForDrop = function(_, index) return drops[index] end,
}
env.RollOnLoot = noop
env.ConfirmLootRoll = noop
env.StaticPopup_Hide = noop
env.StaticPopup_FindVisible = noop
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tweaks = { lootRolls = true } } }, PALETTE = { warmGrey = { 0.5, 0.45, 0.4 } },
    BORDER_COLOR = env.CreateColor(0.6, 0.5, 0.4, 1),
    IsGamepadUI = function() return false end,
    BagModuleOn = function() return true end,
    GetFontPath = function(face) return "Fonts/" .. (face or "Default") end,
    SetFont = function(widget, ...) widget:SetFont(...) end,
    SetFontFamily = function(widget, ...) widget:SetFont(...) end,
    ApplyShadow = noop,
    BorderEdgeSize = function(_, size) return size end,
    OwnGameTooltip = function(owner, anchor) env.GameTooltip:SetOwner(owner, anchor) end,
    BronzeIcon = { Apply = function(icon, file) icon:SetTexture(file) end, Paint = noop },
    LayoutHome = function(layouts, key) layouts[key] = layouts[key] or {} return layouts[key] end,
    EditSections = function() return function() end, {} end,
    DamageMeter = { HeaderFontDb = function() return { face = "Medieval", size = 16 } end },
}
ui:load("Shared.lua", ns)
ui:load("Modules/LootRolls.lua", ns)
ns.LootRolls:Init()

-- the game's roll states (Enum.EncounterLootDropRollState): Need 0, Greed 3, Pass 5
local NEED, GREED = 0, 3
local function find(id, big)
    return ui:find(function(w) return w.big == big and w:IsVisible() and w.session and w.session.rollID == id end)
end

-- one roll: it starts, the loot history reports it (your choice, the leader, everyone's rolls), then your part
-- of it ends; returns whether its row shows won and lost, and closes the row
local nextID = 100
local function Outcome(drop)
    nextID = nextID + 1
    local id = nextID
    ui:emit("START_LOOT_ROLL", id, 30000)
    if drop then
        drop.lootListKey, drop.itemHyperlink = id, env.GetLootRollItemLink(id)
        drops[#drops + 1] = drop
        ui:emit("LOOT_HISTORY_UPDATE_DROP", 5, #drops)
    else
        -- no history yet: your own click
        ui.time = ui.time + 1
        assert(find(id, true)).need:Click()
    end
    ui:emit("CANCEL_LOOT_ROLL", id)
    local row = assert(find(id, false), "a row for roll " .. id)
    local won, lost = row.won:IsShown(), row:GetAlpha() == 0.6
    assert(lost == (row:GetAlpha() ~= 1))
    row.close:Click()
    return won, lost
end

-- Beaten: whether the leader already beats your choice and roll (a waiting player keeps it undecided)
local function Lead(state, roll, isSelf, mine, myRoll)
    local me = { playerName = "me", state = mine, roll = myRoll, isSelf = true }
    local lead = isSelf and me or { playerName = "lead", state = state, roll = roll }
    if isSelf then me.state, me.roll = state, roll end
    return { playerRollState = mine, currentLeader = lead, rollInfos = { me, lead, { playerName = "w" } } }
end
local function Lost(drop) local _, lost = Outcome(drop) return lost end
assert(Lost(Lead(NEED, 12, false, GREED, 99)), "Need beats a higher Greed")
assert(not Lost(Lead(GREED, 99, false, NEED, 12)), "Greed never beats Need")
assert(Lost(Lead(NEED, 80, false, NEED, 79)), "the same choice, a higher roll")
assert(not Lost(Lead(NEED, 80, false, NEED, 80)), "a tie is not lost")
assert(not Lost(Lead(NEED, 80, false, NEED, 81)), "a lower leader")
assert(not Lost(Lead(NEED, 80, false, NEED, nil)), "your roll is not known yet")
local won, lost = Outcome(Lead(NEED, 80, true, GREED, 5))
assert(not won and not lost, "you lead")
assert(not Lost({ playerRollState = NEED, rollInfos = {} }), "no leader")
assert(not Lost(nil), "no history at all")
assert(not Lost(Lead(nil, 80, false, NEED, 50)), "a leader with no readable choice")

-- Decided: you lead and everyone in the group has chosen
local function Roll(others, waiting, isSelf)
    local me = { playerName = "me", state = NEED, roll = 90, isSelf = true }
    local infos = { me }
    for i = 1, others do infos[#infos + 1] = { playerName = "p" .. i, state = GREED, roll = i } end
    for i = 1, waiting do infos[#infos + 1] = { playerName = "w" .. i } end
    local lead = isSelf and me or infos[2]
    return { playerRollState = NEED, currentLeader = lead, rollInfos = infos }
end
local function Won(drop) return (Outcome(drop)) end
assert(Won(Roll(4, 0, true)), "you lead and all five chose")
assert(not Won(Roll(3, 1, true)), "one still to choose")
assert(not Won(Roll(3, 0, true)), "the list is shorter than the group")
assert(not Won(Roll(4, 0, false)), "someone else leads")
local hidden = Roll(4, 0, true)
hidden.rollInfos[3].playerName = SECRET
assert(not Won(hidden), "a player the game hides is not counted")
hidden = Roll(4, 0, true)
hidden.rollInfos[3].state = SECRET
assert(not Won(hidden), "a choice the game hides is still to come")
assert(not Won({ playerRollState = NEED, rollInfos = {} }), "no leader")
group = 0
assert(Won(Roll(0, 0, true)), "alone: your own roll decides")
group = 5

-- Outcome: won, lost or neither
won, lost = Outcome(Roll(4, 0, true))
assert(won and not lost, "decided early counts as won")
won, lost = Outcome(Roll(3, 1, true))
assert(not won and not lost, "leading is neither won nor lost")
local beaten = Roll(3, 1, false)
beaten.playerRollState, beaten.currentLeader = GREED, { playerName = "lead", state = NEED, roll = 2 }
won, lost = Outcome(beaten)
assert(not won and lost, "beaten before the roll ends")
local done = Roll(3, 1, true)
done.winner = { playerName = "p1", state = GREED, roll = 1 }
won, lost = Outcome(done)
assert(not won and lost, "ended without a win")
done = Roll(3, 1, true)
done.winner = done.rollInfos[1]
won, lost = Outcome(done)
assert(won and not lost, "the game named you the winner")
-- a roll found running after a /reload binds its own history entry, which began before the
-- reload (before, a "since" mark of the reload dropped it: no leader, "No result")
do
    local id = 900
    env.GetActiveLootRollIDs = function() return { id } end
    ui:emit("PLAYER_ENTERING_WORLD")
    env.GetActiveLootRollIDs = function() return {} end
    local drop = Lead(NEED, 90, false, NEED, 20)
    drop.lootListKey, drop.itemHyperlink, drop.startTime = id + 5000, env.GetLootRollItemLink(id), 900   -- (matched by its item, as in game)
    drops[#drops + 1] = drop
    ui:emit("LOOT_HISTORY_UPDATE_DROP", 5, #drops)
    ui:emit("CANCEL_LOOT_ROLL", id)
    local row = assert(find(id, false), "a row for the resumed roll")
    assert(row:GetAlpha() == 0.6, "its history bound: the leader beats you, so it shows lost")
    row.close:Click()
end
-- (#311) a roll whose end was missed (a loading screen) still shows rolling when the game starts a new item
-- under its number: the new item gets its card at once, not after a /reload
do
    local itemInfo = env.GetLootRollItemInfo
    ui.time = 2000
    ui:emit("START_LOOT_ROLL", 900, 30000)
    assert(find(900, true), "the first roll's card")
    -- (no CANCEL_LOOT_ROLL: missed) the same number, a new item, 40 s on
    env.GetLootRollItemInfo = function(id) return id + 1000, "New Item", 1, 3, false, true, true end
    ui.time = 2040
    ui:emit("START_LOOT_ROLL", 900, 30000)
    local card = assert(find(900, true), "a card for the new roll")
    assert(card.session.name == "New Item" and card.session.t0 == 2040, "the new item, timed from now")
    -- a start found a moment before by Recover is the same roll: kept
    local same = card.session
    ui.time = 2041
    ui:emit("START_LOOT_ROLL", 900, 30000)
    assert(find(900, true).session == same, "the same roll: one card, kept")
    env.GetLootRollItemInfo = itemInfo
    ui:emit("CANCEL_LOOT_ROLL", 900)
end
-- (Awot 12-21) four drops at once, and the 4th roll's card went while the game still waited on it: the game's list
-- wins. A fresh end is trusted (a roll you just answered can be listed a moment longer); after LR.ENDED_TRUST
-- a roll the game still lists gets its card back, buttons and all
do
    local listed = { 911, 912, 913, 914 }
    env.GetActiveLootRollIDs = function() return listed end
    ui.time = 3000
    for _, id in ipairs(listed) do ui:emit("START_LOOT_ROLL", id, 60000) end
    for _, id in ipairs(listed) do assert(find(id, true), "a card for each of the four rolls") end
    ui:emit("CANCEL_LOOT_ROLL", 914)   -- (its card closed, but the game keeps waiting on it)
    assert(not find(914, true))
    ui.time = 3001
    ui:emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 5)   -- (a loot event: Recover runs)
    assert(not find(914, true), "a moment after its end: trusted")
    ui.time = 3006
    ui:flushTimers()   -- (the check timed after its end)
    local card = assert(find(914, true), "the game still lists it: its card is back")
    assert(card.session.status == "rolling" and card.session.choice == nil, "with its buttons")
    listed = {}
    for _, id in ipairs({ 911, 912, 913, 914 }) do ui:emit("CANCEL_LOOT_ROLL", id) end
    ui.time = 3020
    ui:flushTimers()
    assert(not find(914, true), "answered and gone from the list: stays closed")
    env.GetActiveLootRollIDs = function() return {} end
end
-- an item the game hasn't loaded yet is asked for, as its name may never come otherwise
do
    local asked, itemInfo, request = {}, env.GetLootRollItemInfo, env.C_Item.RequestLoadItemDataByID
    env.C_Item.RequestLoadItemDataByID = function(id) asked[#asked + 1] = id end
    env.GetLootRollItemInfo = function() return nil end
    env.GetActiveLootRollIDs = function() return { 920 } end
    ui:emit("START_LOOT_ROLL", 920, 60000)
    assert(#asked >= 1 and asked[1] == tonumber(env.GetLootRollItemLink(920):match("item:(%d+)")), "the roll's item asked for")
    env.GetLootRollItemInfo, env.C_Item.RequestLoadItemDataByID = itemInfo, request
    ui:flushTimers()
    assert(find(920, true) and find(920, true).session.loaded, "its name came: a full card")
    env.GetActiveLootRollIDs = function() return {} end
    ui:emit("CANCEL_LOOT_ROLL", 920)
end
print("PASS: loot roll rows know a lost roll and a decided win before the roll ends")
