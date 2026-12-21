-- Gathering nodes: the skill a herb or ore node asks on its tooltip, and your own skill when you have
-- the profession. Loads the whole Tooltips module.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local tip = env.GameTooltip
local function noop() end
local secret = {}
env.issecretvalue = function(value) return value == secret end
env.canaccessvalue = function(value) return value ~= secret end
env.WorldFrame = env.CreateFrame("Frame", "WorldFrame", env.UIParent)
env.WorldFrame.IsMouseMotionFocus = function() return true end
env.GameTooltipStatusBar = env.CreateFrame("StatusBar", "GameTooltipStatusBar", tip)
env.GameTooltipDefaultContainer = env.CreateFrame("Frame", "GameTooltipDefaultContainer", env.UIParent)
env.ItemRefTooltip = env.CreateFrame("GameTooltip", "ItemRefTooltip", env.UIParent)
for _, name in ipairs({ "GameTooltipHeaderText", "GameTooltipText", "GameTooltipTextSmall" }) do env.CreateFont(name) end
local Widget = getmetatable(tip)
function Widget:GetPadding() return 0, 0, 0, 0 end
Widget.SetPadding = noop
function Widget:IsTooltipType(kind) return self.tooltipType == kind end
function Widget:GetUnit() return nil, nil end
function Widget:NumLines() return self.lineCount or 0 end
-- the added lines with their colour
function Widget:AddLine(text, r, g, b)
    self.added = self.added or {}
    table.insert(self.added, { text = text, color = { r, g, b } })
end
env.TooltipUtil = { GetDisplayedUnit = function() return nil, nil end, GetDisplayedItem = noop }
local kinds = { Unit = 1, Item = 2, Spell = 3, UnitAura = 4, Object = 5 }
env.Enum = { TooltipDataType = kinds, TooltipDataLineType = { ItemLevel = 1, UnitThreat = 2 } }
local callbacks = {}
env.TooltipDataProcessor = {
    AllTypes = "all",
    AddTooltipPostCall = function(kind, callback) callbacks[kind] = callback end,
    AddLinePreCall = noop,
}
env.GameTooltip_SetDefaultAnchor = noop
env.SharedTooltip_SetBackdropStyle = noop
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.GetCVar = function() return "1" end
env.SetCVar = noop
env.LibStub = function() return { Fetch = function(_, _, value) return value end } end
local locale = "deDE"
env.GetLocale = function() return locale end

-- your professions: [skill line] = { name, rank, modifier }
local skills = {}
env.C_SkillInfo = {
    GetSkillLineInfoByID = function(id)
        local s = skills[id]
        return s and { name = s[1], rank = s[2], modifier = s[3] or 0 } or nil
    end,
}
local displayNames = { [182] = "Kräuterkunde", [186] = "Bergbau" }
env.C_TradeSkillUI = { GetTradeSkillDisplayName = function(id) return displayNames[id] or "" end }

local db = { enabled = true }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tooltips = db } }, PALETTE = { ground = { 0.15, 0.1, 0.06 } },
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    Tweaks = { ForcedCVars = function() return {} end },
    auraTipKind = {}, IsGamepadUI = function() return false end,
    BorderEdgeSize = function(_, size) return size end,
    GetFontPath = function(face) return face end,
    SetFontObjectFace = noop, ApplyShadow = noop,
}
ui:load("Modules/Tooltips.lua", ns)
local tooltips = ns.Tooltips
tooltips:Init()
local onObject = callbacks[kinds.Object]
assert(onObject, "world objects get a post-call")

-- A world object tooltip as the game builds it: its lines, and the GUID naming its entry
local function show(lines, entry)
    tip.lineCount = #lines
    tip.added = nil
    for i, text in ipairs(lines) do
        local name = "GameTooltipTextLeft" .. i
        local fs = env[name] or tip:CreateFontString(name)
        fs:SetText(text)
        fs.textColor = nil
    end
    local guid = entry and ("GameObject-0-4170-0-12-" .. entry .. "-0000ABCDEF")
    onObject(tip, { guid = guid, lines = {} })
end
local function line(i) return env["GameTooltipTextLeft" .. i] end
local function same(color, expected)
    return color[1] == expected[1] and color[2] == expected[2] and color[3] == expected[3]
end
local C = tooltips.GATHER_COLORS

-- 1. Kingsblood (entry 1624, needs 125) without enough skill: the game's red line gets the number,
-- then your skill
skills[182] = { "Kräuterkunde", 18 }
show({ "Königsblut", "Benötigt Kräuterkunde" }, 1624)
assert(line(2):GetText() == "Benötigt Kräuterkunde: 125", line(2):GetText())
assert(same({ line(2):GetTextColor() }, C.red), "too low: red")
assert(tip.added and #tip.added == 1 and tip.added[1].text == "Your skill: 18", "your skill under it")
assert(same(tip.added[1].color, { 1, 1, 1 }), "your skill in white")

-- 2. Peacebloom (needs 1) at 18: orange, as the game colours it
show({ "Friedensblume", "Kräuterkunde" }, 1618)
assert(line(2):GetText() == "Kräuterkunde: 1")
assert(same({ line(2):GetTextColor() }, C.orange))
assert(tip.added[1].text == "Your skill: 18")

-- 3. Tin Vein (needs 65) without Mining: only the requirement, in the game's own colour
show({ "Zinnader", "|cffff2020Benötigt Bergbau|r" }, 1732)
assert(line(2):GetText() == "|cffff2020Benötigt Bergbau: 65|r", line(2):GetText())
assert(line(2).textColor == nil, "the game's colour stays")
assert(tip.added == nil, "no skill line without the profession")
-- (no name to read at all: the line under the node's name still gets it)
displayNames[186] = nil
show({ "Zinnader", "Benötigt Bergbau" }, 1732)
assert(line(2):GetText() == "Benötigt Bergbau: 65")
displayNames[186] = "Bergbau"

-- 4. The colour bands past the requirement (orange 25, yellow 25 more, green to 100, grey after)
local band = tooltips.GatherColor
assert(band(125, 18, 18) == "red" and band(125, 124, 124) == "red")
assert(band(125, 125, 125) == "orange" and band(125, 149, 149) == "orange")
assert(band(125, 150, 150) == "yellow" and band(125, 174, 174) == "yellow")
assert(band(125, 175, 175) == "green" and band(125, 224, 224) == "green")
assert(band(125, 225, 225) == "grey")
assert(band(125, 120, 130) == "orange", "gear or a buff reaching it: gatherable, skill-ups as orange")
skills[182] = { "Kräuterkunde", 160 }
show({ "Königsblut", "Kräuterkunde" }, 1624)
assert(same({ line(2):GetTextColor() }, C.yellow) and tip.added[1].text == "Your skill: 160")
skills[182] = { "Kräuterkunde", 300 }
show({ "Königsblut", "Kräuterkunde" }, 1624)
assert(same({ line(2):GetTextColor() }, C.grey))
assert(tip.added == nil, "at 300 every node is open: no Your skill line (Kelvan 12-14)")
skills[182] = { "Kräuterkunde", 299 }
show({ "Königsblut", "Kräuterkunde" }, 1624)
assert(tip.added[1].text == "Your skill: 299")

-- 5. No profession line from the game but the profession known: a line of ours in its colour
skills[186] = { "Bergbau", 70, 0 }
show({ "Zinnader" }, 1732)
assert(#tip.added == 2 and tip.added[1].text == "Bergbau: 65" and same(tip.added[1].color, C.orange))
assert(tip.added[2].text == "Your skill: 70")
skills[186] = nil

-- 6. A node not in the table and a world object that is no node: untouched
show({ "Kiste", "Benötigt Schlossknacken" }, 2843)
assert(line(2):GetText() == "Benötigt Schlossknacken" and tip.added == nil, "unknown entry untouched")
show({ "Briefkasten" }, 32349)
assert(line(1):GetText() == "Briefkasten" and tip.added == nil, "not a gathering node")
show({ "Königsblut", "Kräuterkunde" }, nil)
assert(line(2):GetText() == "Kräuterkunde" and tip.added == nil, "no GUID, no English client: untouched")

-- 7. English client: a node with an unknown entry (new to Forever) found by its name
locale = "enUS"
skills[186] = { "Mining", 10 }
show({ "Poor Copper Vein", "Mining" }, 999999)
assert(line(2):GetText() == "Mining: 1" and tip.added[1].text == "Your skill: 10")
skills[186] = nil
locale = "deDE"

-- 7b. No entry on the tooltip (Forever, ruRU 12-15), any language: a herb node bears its herb's name,
-- read from the herb item; one not loaded yet is asked for and found on a later hover. Veins stay English-only
do
    locale = "ruRU"
    local itemNames, asked = {}, {}
    env.C_Item = {
        GetItemNameByID = function(id) return itemNames[id] end,
        RequestLoadItemDataByID = function(id) asked[id] = true end,
    }
    tooltips.herbNames, tooltips.herbsLeft = nil, nil
    skills[182] = { "Травничество", 160 }
    show({ "Королевская кровь", "Травничество" }, nil)
    assert(tip.added == nil and asked[3356], "not loaded yet: asked for, tooltip untouched")
    itemNames[3356] = "Королевская кровь"
    itemNames[3358] = "Кадгаров ус"
    show({ "Королевская кровь", "Травничество" }, nil)
    assert(line(2):GetText() == "Травничество: 125" and tip.added[1].text == "Your skill: 160", "found by the herb's name")
    show({ "Кадгаров ус", "Травничество" }, nil)
    assert(line(2):GetText() == "Травничество: 185", "Khadgar's Whisker too (apostrophe-free here)")
    assert(tooltips.GatherKey("Khadgar\226\128\153s Whisker") == "khadgar's whisker", "typographic apostrophes and case")
    -- veins by the game's names in each language (Wowhead's data, 12-16); both spellings where versions differ
    skills[186] = { "Горное дело", 120 }
    show({ "Медная жила", "Горное дело" }, nil)
    assert(line(2):GetText() == "Горное дело: 1" and tip.added[1].text == "Your skill: 120", "a Russian vein")
    skills[186] = nil
    for name, required in pairs({ ["Kupfervorkommen"] = 1, ["Kupferader"] = 1, ["Filon d'argent"] = 75,
            ["Filon d\226\128\153argent"] = 75, ["Залежи истинного серебра"] = 230, ["秘银矿脉"] = 175,
            ["真銀礦床"] = 230, ["Vena Ricca di Torio"] = 275, ["풍부한 토륨 광맥"] = 275, ["Veio de Tório Escasso"] = 245 }) do
        tip.lineCount = 1
        line(1):SetText(name)
        local node = tooltips.GatherNode({})
        assert(node and node[1] == 186 and node[2] == required, name)
    end
    -- a vein the game never translated keeps its English name, on any client
    line(1):SetText("Ooze Covered Iron Deposit")
    assert(tooltips.GatherNode({})[2] == 125, "Ooze Covered Iron Deposit: English in every language")
    line(1):SetText("Hakkari Thorium Vein")
    assert(tooltips.GatherNode({})[2] == 275, "English on a Russian client")
    skills[182] = nil
    env.C_Item = nil
    locale = "deDE"
end

-- 8. Secret GUID or line text: nothing read, nothing changed
skills[182] = { "Kräuterkunde", 18 }
tip.lineCount = 2
line(1):SetText("Königsblut"); line(2):SetText("Kräuterkunde"); tip.added = nil
onObject(tip, { guid = secret })
assert(line(2):GetText() == "Kräuterkunde" and tip.added == nil, "secret GUID: untouched")

-- 9. The module switched off (until the reload): untouched
db.enabled = false
show({ "Königsblut", "Kräuterkunde" }, 1624)
assert(line(2):GetText() == "Kräuterkunde" and tip.added == nil, "module off: untouched")
db.enabled = true

-- 9b. A gathering addon in charge of the skill line (mrray9553 12-19): the game's line is left for it
ns.Compat = { Owner = function(part) return part == "gatherTooltip" and "GatherLite" or nil end }
show({ "Königsblut", "Kräuterkunde" }, 1624)
assert(line(2):GetText() == "Kräuterkunde" and tip.added == nil, "a gathering addon: untouched")
ns.Compat = nil

-- 10. The same tooltip built twice keeps one number
show({ "Königsblut", "Kräuterkunde" }, 1624)
onObject(tip, { guid = "GameObject-0-4170-0-12-1624-0000ABCDEF" })
assert(line(2):GetText() == "Kräuterkunde: 125", line(2):GetText())

print("PASS: gathering node tooltips: required skill, your skill, colours, untouched objects")
