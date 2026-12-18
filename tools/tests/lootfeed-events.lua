local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local function noop() end
local callbacks, edit = {}, { SettingType = { Slider = "slider" } }
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(_, move) self.move = move end
function edit:AddFrameSettings(_, settings)
    if type(settings) == "function" then settings = settings(nil) end -- builders, as the library builds them
    self.scale = settings[1]
end
function edit:RegisterCallback(event, fn) callbacks[event] = fn end
env.LibStub = function(name) assert(name == "FlareEditMode"); return edit end
env.LOOT_ITEM_SELF_MULTIPLE = "Received (%2$d) %1$s."
env.LOOT_ITEM_SELF = "Received %s."
env.SKILL_RANK_UP = "%2$d reached in %1$s."
env.UnitGUID = function() return "Player-1" end
local cash = 10000
env.GetMoney = function() return cash end
env.GetMoneyString = function(value) return value .. "c" end
env.ITEM_QUALITY_COLORS = { [3] = { r = 0, g = 0.5, b = 1 } }
env.C_Item = {
    GetItemQualityByID = function(id) return id == 1 and 3 or id == 2 and 0 or nil end,
    GetItemIconByID = function(id) return id + 100 end,
    GetItemCount = function(id) return ({ [1] = 12 })[id] or 0 end,
    GetItemNameByID = function(id) return ({ [2589] = "Linen Cloth", [2770] = "Copper Ore", [2447] = "Peacebloom" })[id] end,
}
env.C_Spell = { GetSpellTexture = function(name) return name == "Mining" and 300 end }
env.canaccessvalue = function() return true end
env.issecretvalue = function(text) return text == "Secret" end
local db = { lootFeed = true, lootFeedAlign = "center", lootFeedQuality = 2, lootFeedSkills = true, lootFeedIcons = "round" }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tweaks = db } },
    BagModuleOn = function() return true end,
    LayoutHome = function(layouts, key)
        layouts[key] = layouts[key] or {}
        return layouts[key]
    end,
    EditSection = function(_, settings) return settings end,
    SetFont = function(w, ...) w:SetFont(...) end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    ApplyShadow = noop,
}
ui:load("Modules/LootFeed.lua", ns)
local feed = ns.LootFeed
assert(feed:ShouldLoad())
feed:Init()
local holder = env.FlareUI_LootFeed
assert(holder:GetWidth() == 220 and edit.scale.get() == 100)
callbacks.enter()
assert(not holder:IsShown(), "cursor mode has nothing to place")
assert(holder:GetFrameStrata() == "HIGH", "behind Blizzard's Edit Mode dialog (11-27)")
callbacks.exit()
assert(holder:IsShown() and holder:GetFrameStrata() == "FULLSCREEN_DIALOG", "out of Edit Mode: above every window again")

local function textIs(text)
    -- the line's own text, before Owned Count's "(25 in bags)"
    return ui:find(function(w) return w:GetParent() == holder and w:IsVisible() and w.text and (w.base or w.text:GetText()) == text end)
end
local function loot(text, guid)
    ui:emit("CHAT_MSG_LOOT", text, nil, nil, nil, nil, nil, nil, nil, nil, nil, nil, guid)
end
local linen = "|Hitem:1:0|h[Linen Cloth]|h"
local rare = "|cff8844ee|Hitem:3|h[Enchanting Dust]|h|r"
ui.cursorX, ui.cursorY = 500, 320
loot("Received (2) " .. linen .. ".")
local cloth = assert(textIs("Linen Cloth x2"))
assert(cloth.icon:GetTexture() == 101 and cloth.mask:GetAtlas() == "talents-node-circle-mask")
assert(holder:GetPoint() == "BOTTOM" and select(4, holder:GetPoint()) == 500 and select(5, holder:GetPoint()) == 336)
ui.cursorX, ui.cursorY = 100, 200
loot("Received " .. linen .. ".")
assert(textIs("Linen Cloth x3") == cloth and select(4, holder:GetPoint()) == 500)
-- Owned Count (on by default): how many you have, in the text after the looted amount, in grey;
-- again after the bags update. No number in the icon's corner (it read as the amount looted).
assert(cloth.text:GetText() == "Linen Cloth x3 |cff999999(12 in bags)|r", tostring(cloth.text:GetText()))
assert(cloth.owned == nil, "no corner number")
env.C_Item.GetItemCount = function(id) return id == 1 and 15 or 0 end
ui:emit("BAG_UPDATE_DELAYED")
assert(cloth.text:GetText() == "Linen Cloth x3 |cff999999(15 in bags)|r")
db.lootFeedOwned = false
feed.UpdateAllOwned()
assert(cloth.text:GetText() == "Linen Cloth x3", "Owned Count off: only the looted amount")
db.lootFeedOwned = nil
feed.UpdateAllOwned()
loot("Received " .. linen .. ".")
assert(cloth.text:GetText() == "Linen Cloth x4 |cff999999(15 in bags)|r", "a repeat keeps both numbers")
loot("Received |Hitem:2|h[Junk]|h.")
assert(not textIs("Junk"))
loot("Different locale " .. rare .. " × 4", "Other")
assert(not textIs("Enchanting Dust x4"))
loot("Different locale " .. rare .. " x 4", "Player-1")
local dust = assert(textIs("Enchanting Dust x4"))
assert(dust.text:GetTextColor() == 0x88 / 255)
-- (12-18 audit L4) an item the game hasn't loaded yet: its link's colour tells the quality for Minimum Quality
env.ITEM_QUALITY_COLORS[1] = { r = 1, g = 1, b = 1, hex = "|cffffffff" }
loot("Received |cffffffff|Hitem:4|h[Light Leather]|h|r.", "Player-1")
assert(not textIs("Light Leather"), "a white link under Minimum Quality")
loot("Received |cnIQ1:|Hitem:5|h[Ruined Pelt]|h|r.", "Player-1")
assert(not textIs("Ruined Pelt"), "the new link quality tag")

ui:emit("CHAT_MSG_SKILL", "78 reached in Mining.")
local mining = assert(textIs("Mining 78"))
assert(mining.icon:GetTexture() == 300)
ui:emit("CHAT_MSG_SKILL", "79 reached in Mining.")
assert(textIs("Mining 79") == mining and not textIs("Mining 78"))
cash = 11200
ui:emit("PLAYER_MONEY")
assert(not textIs("1200c"), "money waits for a loot chat event")
ui:emit("CHAT_MSG_MONEY")
local money = assert(textIs("1200c"))
assert(not money.icon:IsShown() and not money.border:IsShown() and money.text:GetText() == "1200c")
ui.time = 102
ui:emit("CHAT_MSG_MONEY")
cash = 11240
ui:emit("PLAYER_MONEY")
assert(textIs("40c"), "pair loot and money events in either order")
ui.time = 106
cash = 13240
ui:emit("PLAYER_MONEY")
ui.time = 109
ui:emit("CHAT_MSG_MONEY")
assert(not textIs("2000c"), "a delayed chat line must not claim unrelated income")

db.lootFeedAlign, db.lootFeedIcons, db.lootFeedFont = "right", "square", { face = "Test", size = 16, flags = "NONE" }
feed:ApplyFont()
holder:RunScript("OnUpdate", 0.1)
assert(cloth:GetPoint() == "BOTTOMRIGHT" and cloth.border:GetTexture():find("IconBorder", 1, true))
assert(cloth.text:GetFont() == "Fonts/Test" and cloth:GetAlpha() > 0 and cloth:GetAlpha() < 1)
holder:RunScript("OnUpdate", 4.5)
assert(not holder:GetScript("OnUpdate") and not cloth:IsShown())
loot("Received " .. linen .. ".")
assert(select(4, holder:GetPoint()) == 82, "a new right-aligned feed starts left of the pointer")
local fadeLine = assert(textIs("Linen Cloth"))
assert(fadeLine:GetAlpha() == 0, "new line starts transparent before fading in")
holder:RunScript("OnUpdate", 0.2)
assert(math.abs(fadeLine:GetAlpha() - 0.5) < 1e-6, "halfway through fade-in")
holder:RunScript("OnUpdate", 0.2)
assert(fadeLine:GetAlpha() == 1, "fully visible after fade-in")
holder:RunScript("OnUpdate", 2.05)
assert(fadeLine:IsShown() and math.abs(fadeLine:GetAlpha() - 0.5) < 1e-6, "fades out smoothly at the top")
holder:RunScript("OnUpdate", 0.45)
assert(not holder:GetScript("OnUpdate") and not fadeLine:IsShown(), "releases once past top")

db.lootFeedPosition = "placed"
edit.move(nil, "Modern", "TOP", 12.4, -230.6)
feed:Refresh()
assert(holder:GetPoint() == "TOP" and select(4, holder:GetPoint()) == 12 and select(5, holder:GetPoint()) == -231)
edit.scale.set(nil, 125)
assert(holder:GetScale() == 1.25 and edit.scale.get() == 125)
callbacks.enter()
assert(holder.preview:IsShown() and holder.preview.lines[1].text:GetText() == "Linen Cloth x2")
callbacks.exit()
assert(not holder.preview:IsShown() and holder:GetPoint() == "TOP")
-- Line Time: 3 s (or unset) keeps the old speed; longer = a slower rise and a longer life
do
    local rise, life = feed.Timing()
    assert(rise == 40 and life == 4.5, "default: the old speed")
    db.lootFeedTime = 3
    rise, life = feed.Timing()
    assert(rise == 40 and life == 4.5, "3 s: the old speed")
    db.lootFeedTime = 10
    rise, life = feed.Timing()
    assert(math.abs(rise * 10 - (132 - 18)) < 1e-6 and life == 10.8, "10 s: rises through the feed in 10 s")
    db.lootFeedTime = 99
    rise = feed.Timing()
    assert(math.abs(rise * 15 - (132 - 18)) < 1e-6, "capped at 15 s")
    loot("Received " .. linen .. ".")
    holder:RunScript("OnUpdate", 5)
    assert(textIs("Linen Cloth"), "still up after 5 s at Line Time 15")
    holder:RunScript("OnUpdate", 11)
    assert(not textIs("Linen Cloth"), "gone after its time")
    db.lootFeedTime = nil
end
-- At the Cursor with a Scale: the feed starts at the pointer; its offsets are in the holder's own,
-- scaled units
do
    db.lootFeedPosition = nil
    assert(holder:GetEffectiveScale() == 1.25)
    ui.cursorX, ui.cursorY = 500, 320
    loot("Received " .. linen .. ".")
    local point, _, _, x, y = holder:GetPoint()
    assert(point == "BOTTOMRIGHT" and x == 500 / 1.25 - 18 and y == 320 / 1.25 - 8,
        "a scaled feed starts at the pointer: " .. tostring(x) .. ", " .. tostring(y))
    holder:RunScript("OnUpdate", 20)
end
print("PASS: loot feed localization, aggregation, money pairing, placement and Edit Mode")
