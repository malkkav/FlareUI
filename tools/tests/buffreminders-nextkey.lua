-- Buff Reminders: the Cast Next Missing Buff key, New Trainer Spells and Unspent Talent Points
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 } }
function edit:IsInEditMode() return ui.editing == true end
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame() end
function edit:AddFrameSettings() end
function edit:RegisterCallback() end
function edit:Defer() return false end
function edit:RefreshFrameSettings() end
env.LibStub = function(name) return name == "FlareEditMode" and edit or {} end
env.GetLocale = function() return "enUS" end
env.canaccessvalue = function(value) return value ~= "hidden" end
env.UnitGUID = function(unit) return "Unit-" .. unit end
env.RegisterStateDriver = function() end
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.tContains = function(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
local widget = getmetatable(env.UIParent)
if not widget.SetLooping then function widget:SetLooping() end end

local class, group, level, money, instance = "PRIEST", true, 60, 0, false
local auras, known, bag, far = { player = {}, party1 = {} }, {}, {}, {}
local names = { [10938] = "Fortitude", [10952] = "Inner Fire", [19705] = "Well Fed" }
env.UnitName = function(unit) return unit end
env.UnitClass = function() return class, class end
env.UnitGroupRolesAssigned = function() return "NONE" end
env.UnitExists = function(unit) return unit == "player" or unit == "party1" and group end
for _, name in ipairs({ "UnitIsDeadOrGhost", "UnitIsDead", "UnitOnTaxi", "IsInRaid", "IsResting", "IsMounted" }) do
    env[name] = function() return false end
end
env.UnitIsConnected = function() return true end
env.UnitIsVisible = function() return true end
env.UnitIsUnit = function(a, b) return a == b end
env.UnitLevel = function() return level end
env.IsInGroup = function() return group end
env.IsInInstance = function() return instance, instance and "party" or nil end
env.GetInventoryItemID = function() end
env.GetInventoryItemDurability = function() end
env.GetMoney = function() return money end
env.C_Spell = {
    GetSpellName = function(id) return names[id] or "Spell " .. id end,
    GetSpellTexture = function(id) return id end,
    GetSpellLevelLearned = function() return 1 end,
    GetSpellCooldown = function() end,
    IsSpellInRange = function(_, unit) return not far[unit] end,
}
env.C_UnitAuras = {
    GetAuraDataBySpellName = function(unit, name) return auras[unit] and auras[unit][name] end,
    GetAuraDataByIndex = function() end,
    GetPlayerAuraBySpellID = function(id) return auras.player[id] end,
}
env.C_Item = {
    GetItemCount = function(id) return bag[id] or 0 end,
    GetItemIconByID = function(id) return id end,
    GetItemNameByID = function(id) return "Item " .. id end,
    GetItemSpell = function(id) if id == 500 then return "Food", 5000 end end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 0, id == 500 and 5 or 1 end,
    GetWeaponEnchantInfo = function() return {} end,
}
env.C_Container = { GetContainerNumSlots = function() return 0 end }
-- the secure wrapper: the snippet says whether the click goes through
env.SecureHandlerWrapScript = function(button, script, header, snippet)
    assert(not ui.combat and script == "OnClick" and header.template == "SecureHandlerBaseTemplate")
    button.pre = setfenv(assert(loadstring(snippet)), { PlayerInCombat = function() return ui.combat == true end })
end

-- THE SPELLBOOK ---------------------------------
env.Enum = {
    SpellBookItemType = { None = 0, Spell = 1, FutureSpell = 2, PetAction = 3, Flyout = 4 },
    SpellBookSpellBank = { Player = 0, Pet = 1 }, TrainerType = { General = 0, Tradeskills = 2, Pet = 3 },
}
local F, S = 2, 1
local book = {
    { name = "General", { 1, "Swords", "", F, 1 } },
    { name = "Holy", { 100, "Smite", "Rank 1", S, 1 }, { 101, "Smite", "Rank 2", F, 8 }, { 102, "Smite", "Rank 3", F, 30 },
        { 103, "Renew", "Rank 1", F, 8 }, { 104, "Holy Nova", "Rank 2", F, 10 }, { 105, "Lightwell", "", F, 10, true },
        { 106, "hidden", "", F, 1 }, { 107, "Dim", "", F, 0 },
        { 108, "Renew", "Rank 2", F, 30 }, { 3599, "Quest Spell", "Rank 1", F, 5 }, { 109, "Quest Spell", "Rank 2", F, 9 } },
    { name = "Shadow", { 110, "Fade", "Rank 1", F, 8 }, { 21562, "Prayer of Fortitude", "Rank 1", F, 10 },
        { 111, "Mind Blast", "Rank 1", F, 10 } },
    { name = "Old", hide = true, { 120, "Gone", "", F, 1 } },
}
local slots, offset = {}, 0
for _, tab in ipairs(book) do
    tab.offset = offset
    for _, spell in ipairs(tab) do offset = offset + 1; slots[offset] = spell end
end
local reads = 0
env.C_SpellBook = {
    IsSpellKnown = function(id) return known[id] end,
    GetNumSpellBookSkillLines = function() reads = reads + 1 return #book end,
    GetSpellBookSkillLineInfo = function(i)
        return { name = book[i].name, itemIndexOffset = book[i].offset, numSpellBookItems = #book[i], shouldHide = book[i].hide or false }
    end,
    GetSpellBookItemInfo = function(slot)
        local s = slots[slot]
        return { spellID = s[1], name = s[2], subName = s[3], itemType = s[4], isOffSpec = false }
    end,
    GetSpellBookItemLevelLearned = function(slot) return slots[slot][5] end,
    IsClassTalentSpellBookItem = function(slot) return slots[slot][6] == true end,
}

ui:load("Core.lua", ns)
local db = { classScope = "always", petScope = "always", weaponScope = "always", countText = "both" }
ns.db = { profile = { auras = { enabled = true, reminders = true, reminder = db } }, global = {} }
ns.ALERT_SOUNDS = {}
known[10938], known[10952] = true, true
ui:load("Modules/TrainerSpells.lua", ns)
ui:load("Modules/BuffReminders.lua", ns)
local br, ts = ns.BuffReminders, ns.TrainerSpells
br:Init()
local function iconFor(key)
    for _, icon in ipairs(br.iconList or {}) do
        if icon:IsShown() and icon.entry and icon.entry.def.key == key then return icon end
    end
end

-- 1. THE KEY ------------------------------------
do
    local xml = io.open("Bindings.xml"):read("*a")
    assert(xml:find('name="CLICK FlareUI_NextBuff:LeftButton" category="BINDING_HEADER_FLAREUI"', 1, true))
    assert(env["BINDING_NAME_CLICK FlareUI_NextBuff:LeftButton"] == "Cast Next Missing Buff")
end
local key = assert(env.FlareUI_NextBuff, "the key has a button to click")
assert(key.template == "SecureActionButtonTemplate" and key:GetAttribute("useOnKeyDown") == false)
-- what a press does: cast / item / macro and on whom, or nothing
local function press()
    local did
    if key.pre() ~= false then
        local kind = key:GetAttribute("type")
        did = kind and (kind == "spell" and key:GetAttribute("spell") .. ">" .. key:GetAttribute("*unit*")
            or kind == "item" and key:GetAttribute("item") or key:GetAttribute("macrotext")) or nil
    end
    key:RunScript("PostClick", "LeftButton", false)
    return did
end
local on = { expirationTime = 0 }
-- Fortitude on both of you, then Inner Fire: one press each, and a failed one doesn't block the next
assert(press() == "Fortitude>player")
assert(press() == "Inner Fire>player", "the next reminder, before the first one's buff is seen")
assert(press() == "Fortitude>player", "both pressed and still missing: the longest ago again")
auras.player.Fortitude = on
br.Update()
assert(press() == "Fortitude>party1", "then the member without it")
auras.party1.Fortitude, auras.player["Inner Fire"] = on, on
br.Update()
assert(press() == nil and key:GetAttribute("type") == nil, "nothing missing: the key does nothing")
assert(next(br.next.pressed) == nil, "the round starts again")
-- a member out of range is left for later; the icon still shows
auras.party1.Fortitude, far.party1 = nil, true
br.Update()
assert(iconFor("fortitude") and press() == nil, "out of range: not cast")
far.party1 = nil
br.Update()
assert(key:GetAttribute("*unit*") == "party1")
-- a fight: emptied at its start, stopped by the snippet too, nothing written in it
ui:emit("PLAYER_REGEN_DISABLED")
assert(key:GetAttribute("type") == nil and br.next.key == nil, "emptied as a fight starts")
ui.combat = true
key.attributes.type = "spell"
assert(press() == nil, "the snippet stops a press in a fight")
br.PickNext(); br.ClearNext()
assert(key.attributes.type == "spell", "no attribute written in a fight")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(key:GetAttribute("type") == nil, "what was there before the fight is gone")
ui:flushTimers()
assert(key:GetAttribute("spell") == "Fortitude", "and it is filled again after it")
-- hidden, On Mouseover and Edit Mode's samples: not for the key
db.hidden = { ["PRIEST:fortitude"] = true }
br.Update()
assert(press() == nil, "a hidden reminder is never cast")
db.hidden, db.classScope = nil, "mouseover"
br.Update()
assert(press() == nil, "On Mouseover: out of sight, so not cast")
db.classScope, ui.editing = "always", true
br.Update()
assert(press() == nil, "Edit Mode: only samples")
ui.editing = false
auras.party1.Fortitude = on

-- consumables: only what the reminders show, and never twice
db.custom = { PRIEST = { { id = 1, spells = {}, items = { 500 } }, { id = 2, spells = { "Potion Buff" }, items = { 501 } } } }
bag[500], bag[501] = 5, 5
br.Resolve(); br.Update()
assert(press() == "item:500", "the food")
assert(press() == "item:501", "the food was just used: on to the other")
assert(press() == nil, "both just used: nothing is used twice")
ui.time = 106
auras.player[5000] = {}   -- still eating
br.PickNext()
assert(press() == "item:501", "not used up after 5 seconds: offered again")
assert(press() == nil, "eating: the food waits")
ui.time = 109
auras.player[5000] = nil
br.PickNext()
assert(press() == "item:500", "stopped eating without the buff: again")
ui.time = 120
auras.player[5000] = "hidden"
assert(br.Eating(500) and not br.Eating(501), "an aura it can't read counts as eating; a potion never")
auras.player[5000] = nil
bag[500], bag[501] = nil, nil
br.Update()
assert(press() == nil, "none in the bags: nothing")
db.custom = nil
br.Resolve(); br.Update()

-- without secure snippets there is no key at all, rather than one that could cast in a fight
do
    local button, wrap = br.next.button, env.SecureHandlerWrapScript
    br.next.button, env.SecureHandlerWrapScript = nil, nil
    assert(br.NextButton() == nil)
    br.PickNext(); br.ClearNext()
    br.next.button, env.SecureHandlerWrapScript = button, wrap
end

-- 2. NEW TRAINER SPELLS -------------------------
local function ids()
    local list = {}
    for i, s in ipairs(ts.Learnable()) do list[i] = s.id end
    return table.concat(list, ",")
end
level = 10
br.Update()
assert(not iconFor("training") and reads == 0 and not ts.watching, "off: no icon, the book is not read")
ui:emit("TRAINER_SHOW"); ui:flushTimers()
assert(reads == 0, "off: a trainer is not read either")
db.training = true
br.Update()
local icon = assert(iconFor("training"))
-- Smite 2, Renew, Fade, Mind Blast; not: level 30, the General tab, a talent, a talent's later rank (Holy Nova 2
-- with no rank 1), an unreadable name, a spell with no level, a hidden tab, a tome's prayer, a quest's spell nor
-- its later rank (the trainer teaches rank 2 only to those who have rank 1)
assert(ids() == "101,103,110,111", ids())
assert(icon.count:GetText() == "4" and icon:GetAttribute("type") == nil, "how many; a click does nothing")
env.GameTooltip.lines = nil
icon:RunScript("OnEnter")
local tip = table.concat(env.GameTooltip.lines, "\n")
assert(tip:find("New Trainer Spells", 1, true) and tip:find("Smite (Rank 2)\nRenew (Rank 1)", 1, true), tip)
assert(press() == nil, "the key has nothing to do with it")
db.countText = "none"
br.Update()
assert(iconFor("training").count:GetText() == "")
db.countText = "both"
local was = reads
br.Update()
assert(reads == was, "the book is read once")
instance = true
br.Update()
assert(not iconFor("training"), "not in an instance")
instance = false
-- more than the tooltip holds
do
    local learnable = ts.Learnable
    ts.Learnable = function()
        local list = {}
        for i = 1, 12 do list[i] = { name = "S" .. i, sub = "" } end
        return list
    end
    local _, _, _, _, _, _, action = br.CheckTraining()
    assert(action.number == 12 and action.text:find("S10\n+2 more", 1, true) and not action.text:find("S11", 1, true))
    ts.Learnable = learnable
end

-- the trainer: prices and what it doesn't sell
local services, filters, trade, kind = {}, { available = true, unavailable = true }, false, 0
env.GetNumTrainerServices = function() return #services end
env.GetTrainerServiceInfo = function(i) local s = services[i] return s[1], s[3] or "available", 1, s[4], s[2] end
env.GetTrainerServiceCost = function(i) return services[i][5] end
env.GetTrainerServiceTypeFilter = function(name) return filters[name] end
env.IsTradeskillTrainer = function() return trade end
env.C_Trainer = { GetTrainerType = function() return kind end }
local function visit(list)
    services = list
    ui:emit("TRAINER_SHOW"); ui:emit("TRAINER_UPDATE")
    ui:flushTimers(); ui:flushTimers()
end
local function store() return ns.CharDB().trainerSpells end
visit({ { "Two-Handed Swords", "", nil, 0, 1000 } })
assert(store() == nil, "a weapon master teaches nothing about the class")
trade = true; visit({ { "Smite", "Rank 2", nil, 8, 1 } }); trade = false
kind = 3; visit({ { "Smite", "Rank 2", nil, 8, 1 } }); kind = 0
assert(store() == nil, "nor a profession's or a pet's trainer")
visit({ { "Fade", "Rank 1", nil, 8, 100 } })
assert(store()[110] == 100 and store()[101] == nil, "one school only: says nothing about the others")
filters.available = false
visit({ { "Fade", "Rank 1", nil, 8, 100 }, { "Smite", "Rank 3", "unavailable", 30, 900 } })
assert(store()[101] == nil, "a filtered list says nothing about what is missing")
filters.available = true
visit({ { "Fade", "Rank 1", nil, 8, 100 }, { "Smite", "Rank 2", nil, 8, 200 } })
assert(store()[103] == false and store()[111] == nil and store()[102] == 900,
    "a trainer that stops at level 8 says nothing about level 10 and up")
money = 150
assert(ids() == "110,111", "Renew is not sold, Smite costs too much: " .. ids())
money = 200
assert(ids() == "101,110,111", "enough money: it counts")
-- a tome's spell this trainer does sell; everything else at 10 is not
visit({ { "Fade", "Rank 1", nil, 8, 100 }, { "Smite", "Rank 3", "unavailable", 30, 900 }, { "Prayer of Fortitude", "Rank 1", nil, 10, 50 } })
assert(ids() == "110,21562", ids())
assert(iconFor("training").count:GetText() == "2", "the reminder follows the visit")
-- learned: gone from the list and the notes
known[110] = true
for i, s in ipairs(slots) do if s[1] == 110 then slots[i][4] = S end end
ui:emit("SPELLS_CHANGED"); ui:flushTimers()
assert(ids() == "21562")
visit({ { "Smite", "Rank 3", "unavailable", 30, 900 }, { "Prayer of Fortitude", "Rank 1", nil, 10, 50 } })
assert(store()[110] == nil, "nothing kept about a spell you know")
level = 30
money = 1000
-- (Renew 1 is not sold here, so Renew 2 isn't to be had either)
assert(ids() == "102,21562", "a new level is seen without an event: " .. ids())
-- the quest done: its next rank counts
known[3599] = true
for i, s in ipairs(slots) do if s[1] == 3599 then slots[i][4] = S end end
ui:emit("SPELLS_CHANGED"); ui:flushTimers()
ns.CharDB().trainerSpells[109] = nil
ts.dirty = true
assert(ids() == "102,109,21562", "rank 1 known: rank 2 is to learn: " .. ids())
-- a missing API, or off again
do
    local api = env.C_SpellBook.GetNumSpellBookSkillLines
    env.C_SpellBook.GetNumSpellBookSkillLines = nil
    ts.dirty = true
    assert(#ts.Learnable() == 0)
    env.C_SpellBook.GetNumSpellBookSkillLines, env.GetTrainerServiceInfo = api, nil
    ts.Learn()
end
ui:emit("TRAINER_SHOW")   -- closed by the option before the list is read
db.training = false
br.Update()
ui:flushTimers()
assert(not iconFor("training") and not ts.watching)

-- 3. UNSPENT TALENT POINTS ----------------------
local points, canUse = 3, true
env.C_SpecializationInfo = { CanPlayerUseTalentUI = function() return canUse end }
env.C_ClassTalents = { HasUnspentTalentPoints = function() return points == "hidden" and "hidden" or points > 0, points, 0 end }
env.TalentMicroButton = env.CreateFrame("Button", nil, env.UIParent)
br.Update()
assert(not iconFor("talents") and br.talentEvents == nil, "off: no icon and no events")
db.talents = true
br.Update()
icon = assert(iconFor("talents"))
assert(icon.count:GetText() == "3" and icon:GetAttribute("type") == "macro"
    and icon:GetAttribute("macrotext") == "/click TalentMicroButton", "a click opens the talents through Blizzard's button")
assert(press() == nil, "the key never opens a window")
points = 0
ui:emit("PLAYER_TALENT_UPDATE"); ui:flushTimers()
assert(not iconFor("talents"), "spent: gone")
points = 1
env.TalentMicroButton = nil
br.Update()
assert(iconFor("talents"):GetAttribute("type") == nil, "no Talents button: a picture only")
points = "hidden"
br.Update()
assert(not iconFor("talents"), "an answer it can't read: quiet")
points, canUse = 1, false
br.Update()
assert(not iconFor("talents"), "too low a level for talents")
canUse, env.C_ClassTalents = true, nil
br.Update()
assert(not iconFor("talents"))
db.talents = false
br.Update()
assert(not br.talentEvents.events.PLAYER_TALENT_UPDATE, "off again: no events")

print("PASS: next missing buff key, new trainer spells and unspent talent points")
