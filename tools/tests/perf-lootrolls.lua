-- Run from the repository root: luajit tools/tests/perf-lootrolls.lua
-- A roll card's timer: the whole of LootRolls.lua loaded with client doubles, driven by START_LOOT_ROLL,
-- the card's OnUpdate and CANCEL_LOOT_ROLL. The bar moves every frame; the seconds and the colour are set only
-- when they change; a repainted card starts its caches again; a card whose roll left stops ticking.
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
local left = 59900
env.GetLootRollTimeLeft = function() return left end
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

local function find(id)
    return ui:find(function(w) return w.big == true and w:IsVisible() and w.session and w.session.rollID == id end)
end
ui:emit("START_LOOT_ROLL", 1, 120000)
local card = assert(find(1), "a card for the roll")
assert(card:GetScript("OnUpdate"), "a rolling card ticks")
local values, texts, colors = 0, 0, 0
function card.timer:SetValue(value) values = values + 1; Widget.SetValue(self, value) end
function card.timer:SetStatusBarColor(...) colors = colors + 1; Widget.SetStatusBarColor(self, ...) end
function card.timeText:SetText(value) texts = texts + 1; Widget.SetText(self, value) end
local function tick() card:RunScript("OnUpdate", 0.02) end

-- 120 frames over one second: the bar every frame, the seconds once (60 -> 59), the colour step unchanged
for i = 1, 120 do left = (59.9 - i / 120) * 1000; tick() end
assert(values == 120 and texts == 1 and colors == 0, values .. " " .. texts .. " " .. colors)
assert(card.timeText:GetText() == "59")
left = 90000; tick(); assert(colors == 1 and texts == 2, "a new colour step and second")
-- the window repaints (another roll comes): the card paints its colour and seconds again
ui:emit("START_LOOT_ROLL", 2, 120000)
-- (each repaint paints the colour and the seconds once, though neither changed)
local repaints = colors - 1
assert(repaints >= 1 and texts == 2 + repaints and card:GetScript("OnUpdate"), "a repainted card starts its caches again")
-- no time left: the card still shows 0 and keeps ticking until the roll ends
left = 0
ui:emit("START_LOOT_ROLL", 3, 120000)
assert(card:GetScript("OnUpdate") and card.timeText:GetText() == "0")
-- a time left this code may not read (a secret value): the card's own clock, no error
left = SECRET
tick()
assert(card.timeText:GetText() == "120", "an unreadable time left falls back to the card's own clock")
left = 0
tick()
-- the roll ends with no choice: the card leaves and stops; a tick still queued for it does nothing
local queuedTick = card:GetScript("OnUpdate")
ui:emit("CANCEL_LOOT_ROLL", 1)
assert(card:GetScript("OnUpdate") == nil, "a card that left does not tick")
local before = values
queuedTick(card, 0.02)
assert(values == before and card:GetScript("OnUpdate") == nil, "a late tick stops instead of painting")
print("PASS: loot timer stays smooth, caches seconds/color, repaints reused cards and stops expired updates")
