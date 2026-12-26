-- Run from the repository root: luajit tools/tests/lootrolls-matching.lua
-- A roll you can still answer keeps its card: the game files two drops under one loot history key, and two
-- copies of one item are told apart by a guess, so the end of another drop must never close it. A roll whose
-- start was missed comes back by itself. The whole of LootRolls.lua loaded with client doubles.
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
env.canaccessvalue = function() return true end
env.GetNumGroupMembers = function() return 5 end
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

local NEED, GREED, NOT_YET = 0, 3, 4   -- Enum.EncounterLootDropRollState
local active, links, history = {}, {}, {}
local clock = 100000   -- the history's own clock, in milliseconds
local function Link(item) return "|Hitem:" .. item .. ":0|h[Item]|h" end
env.GetActiveLootRollIDs = function() return active end
env.C_Loot = { GetLootRollDuration = function() return 60000 end }
env.GetLootRollItemInfo = function(id) return id + 1000, "Item " .. id, 1, 3, false, true, true end
env.GetLootRollItemLink = function(id) return links[id] end
env.GetLootRollTimeLeft = function() return 50000 end
env.C_Item = {
    GetItemInfoInstant = function() return 101, "Armor", "Cloth", "", nil, 15, 0 end,
    GetDetailedItemLevelInfo = function() return 1 end,
}
env.C_LootHistory = {
    GetLootHistoryTime = function() return clock end,
    GetAllEncounterInfos = function() return { { encounterID = 0 } } end,
    GetSortedDropsForEncounter = function() return history end,
    -- the first drop under the key, as the game answers
    GetSortedInfoForDrop = function(_, key)
        for _, drop in ipairs(history) do
            if drop.lootListKey == key then return drop end
        end
    end,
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

local function Shown(id, big)
    return ui:find(function(w) return w.big == big and w:IsVisible() and w.session and w.session.rollID == id end)
end
local function Open(id) return Shown(id, true) end
local function Drop(key, item, mine)
    local drop = { lootListKey = key, itemHyperlink = Link(item), startTime = clock, duration = 60000,
        playerRollState = mine or NOT_YET, rollInfos = {} }
    history[#history + 1] = drop
    return drop
end
local function End(drop) drop.winner = { playerName = "Needle", state = GREED, roll = 50 } end
local function Start(id, item, silent)
    links[id] = Link(item)
    active[#active + 1] = id
    if not silent then ui:emit("START_LOOT_ROLL", id, 60000) end
end
local function Answered(id)   -- the game took your choice: off its list, then its event
    for i = #active, 1, -1 do if active[i] == id then table.remove(active, i) end end
    ui:emit("CANCEL_LOOT_ROLL", id)
end
local function Update(key) ui:emit("LOOT_HISTORY_UPDATE_DROP", 0, key) end
local function Reset()
    ui:emit("CANCEL_ALL_LOOT_ROLLS")
    ui:emit("LOOT_HISTORY_CLEAR_HISTORY")
    active, history = {}, {}
end

-- an older drop of another item, long over, sits under the same key: the game answers with that one
End(Drop(1, 700))
Start(301, 701)
local own = Drop(1, 701)
ui:emit("LOOT_HISTORY_UPDATE_ENCOUNTER", 0)
assert(Open(301).session.drop == own)
Update(1)
assert(Open(301), "another item's end under the same key leaves the card")
-- and the roll still follows its own drop, though the game only hands over the first one
own.currentLeader = { playerName = "Needle", state = NEED, roll = 88 }
Update(1)
assert(Open(301).sub:GetText():find("88", 1, true), "its own leader shows")

-- two open rolls under one key: the first to end takes only itself
Reset()
local first, second = Drop(1, 710), Drop(1, 711)
Start(310, 710)
Start(311, 711)
assert(Open(310).session.drop == first and Open(311).session.drop == second)
Answered(310)
End(first)
Update(1)
assert(not Open(310) and Open(311), "the second roll stays")

-- the game wipes its loot history while a roll is open: the roll takes its drop again from the next update
Reset()
local wiped = Drop(1, 715)
Start(315, 715)
assert(Open(315).session.drop == wiped)
history = {}
ui:emit("LOOT_HISTORY_CLEAR_HISTORY")
assert(Open(315) and Open(315).session.drop == nil and Open(315).session.key == nil, "the old drop is let go")
local again = Drop(1, 715)
Update(1)
assert(Open(315).session.drop == again, "and the new one taken")

-- two copies of one item, paired the wrong way round: the copy you chose on takes the drop that ended
Reset()
local late, early = Drop(2, 720), Drop(1, 720)
Start(320, 720)
Start(321, 720)
local chose, open = Open(320).session, Open(321).session
assert(chose.drop == late and open.drop == early, "a guess, wrong here")
env.RollOnLoot(320, 2)
Answered(320)
early.playerRollState = GREED
End(early)
Update(1)
assert(Open(321) and open.choice == nil and open.drop == late, "the copy you can still roll on stays")
assert(chose.drop == early and chose.status == "done" and chose.choice == 2)
End(late)
late.playerRollState = NEED
env.RollOnLoot(321, 1)
Answered(321)
Update(2)
assert(open.status == "done" and open.choice == 1, "and it ends with its own drop")

-- a roll found after a /reload doesn't take an old drop of the same item that is long over
Reset()
End(Drop(1, 730))
history[1].startTime = 10
Start(330, 730, true)
ui:emit("PLAYER_ENTERING_WORLD")
Update(1)
assert(Open(330) and Open(330).session.key == nil)

-- the history's clock runs in milliseconds: a drop made a moment before the roll's event is still its own
Reset()
local mine = Drop(1, 740)
clock = clock + 400
Start(340, 740)
assert(Open(340).session.drop == mine)

-- a missed start comes back with the next loot event, and so does one whose card went though it is still open
Reset()
Start(350, 750, true)
Start(351, 751)
assert(Open(350) and Open(351), "the next roll's start brings the missed one")
Reset()
Start(352, 752, true)
Update(9)
assert(Open(352), "as does any change in the loot history")
-- one you answered doesn't, even while the game is slow to take it off its list
ui:emit("CANCEL_LOOT_ROLL", 352)
Update(9)
assert(not Open(352), "an answered roll stays answered")
ui:emit("PLAYER_ENTERING_WORLD")
assert(not Open(352), "also over a loading screen")
-- a new roll with an ended one's number gets its card
Start(352, 753)
assert(Open(352) and Open(352).session.link == Link(753))

print("PASS: a roll you can still answer keeps its card, and a missed one comes back")
