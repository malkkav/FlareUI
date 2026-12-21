-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Buff Reminders' per-pass caches, through the whole module in a 40-player raid: each aura, roster and
-- reach answer is read once per pass; UNIT_AURA re-reads only its unit (and the tokens that are the same
-- player); a burst of events makes one pass; a full or direct update re-reads everything; combat does
-- no work; a cached aura that has run out is read again; an icon whose place is unchanged keeps its anchor.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
local edit = { SettingType = { Dropdown = 1, Slider = 2, Checkbox = 3, Expander = 4 }, callbacks = {} }
function edit:IsInEditMode() return false end
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(frame, moved) frame.moved = moved end
function edit:AddFrameSettings(frame, rows)
    if type(rows) == "function" then rows = rows(frame) end -- builders, as the library builds them
    frame.settings = rows
end
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
function edit:Defer() return false end
function edit:RefreshFrameSettings() end
env.LibStub = function(name) return name == "FlareEditMode" and edit or {} end
env.GetLocale = function() return "enUS" end
env.canaccessvalue = function() return true end
env.UnitGUID = function(unit) return "Unit-" .. unit end
env.RegisterStateDriver = function(frame, attribute, rule) frame.driver = { attribute, rule } end
env.C_Timer.NewTimer = env.C_Timer.NewTicker
env.tContains = function(list, value)
    for _, item in ipairs(list) do if item == value then return true end end
    return false
end
local Widget = getmetatable(env.UIParent)
if not Widget.SetLooping then function Widget:SetLooping(mode) self.looping = mode end end

-- the player is raid1
local function canonical(unit) return unit == "player" and "raid1" or unit end
local auras, known = {}, { [10938] = true, [10958] = true, [10952] = true }
for i = 1, 40 do auras["raid" .. i] = { Fortitude = { expirationTime = 1000 }, ["Shadow Protection"] = { expirationTime = 1000 } } end
auras.raid1["Inner Fire"] = { expirationTime = 1000 }
local names = {}
for _, id in ipairs({ 10938, 10937, 2791, 1245, 1244, 1243, 21564, 21562 }) do names[id] = "Fortitude" end
for _, id in ipairs({ 10958, 10957, 976, 27683 }) do names[id] = "Shadow Protection" end
for _, id in ipairs({ 10952, 10951, 1006, 602, 7128, 588 }) do names[id] = "Inner Fire" end

-- what each pass asks the game
local reads, rosterReads, reachReads, classReads = {}, 0, {}, 0
local function readCount()
    local n = 0
    for _, count in pairs(reads) do n = n + count end
    return n
end
local function readUnits()
    local set = {}
    for key in pairs(reads) do set[key:match("^[^|]+")] = true end
    return set
end
local function reset() reads, rosterReads, reachReads, classReads = {}, 0, {}, 0 end
-- a whole pass: every member's auras read again, each once
local function wholePass(what)
    for key, count in pairs(reads) do assert(count == 1, what .. ": " .. key .. " read " .. count .. " times in one pass") end
    for i = 1, 40 do assert(reads["raid" .. i .. "|Shadow Protection"], what .. ": raid" .. i .. " read again") end
    assert(reads["player|Inner Fire"], what)
end

env.UnitName = function() return "Alba" end
env.UnitClass = function(unit)
    if unit ~= "player" then classReads = classReads + 1 end
    return "PRIEST", "PRIEST"
end
env.UnitGroupRolesAssigned = function() return "DAMAGER" end
env.UnitExists = function(unit)
    if unit:find("^raid%d") then reachReads[unit] = (reachReads[unit] or 0) + 1 end
    return unit == "player" or unit:find("^raid%d") ~= nil
end
env.UnitIsDeadOrGhost = function() return false end
env.UnitIsConnected = function() return true end
env.UnitIsVisible = function() return true end
local aliasAsks = {}   -- [second unit] = UnitIsUnit calls
env.UnitIsUnit = function(a, b)
    aliasAsks[b] = (aliasAsks[b] or 0) + 1
    return canonical(a) == canonical(b)
end
env.UnitIsDead = function() return false end
env.UnitOnTaxi = function() return false end
env.UnitLevel = function() return 60 end
env.IsInGroup = function() return true end
env.IsInRaid = function() return true end
env.GetNumGroupMembers = function() rosterReads = rosterReads + 1; return 40 end
env.IsResting = function() return false end
env.IsMounted = function() return false end
env.IsInInstance = function() return false end
env.GetInventoryItemID = function() end
env.GetInventoryItemDurability = function() end
env.GetPetActionInfo = function() end
env.C_Secrets = { ShouldAurasBeSecret = function() return false end }
env.C_SpellBook = { IsSpellKnown = function(id) return known[id] end }
env.C_Spell = {
    GetSpellName = function(id) return names[id] or "Spell " .. id end,
    GetSpellTexture = function(id) return id + 1000000 end,
    GetSpellLevelLearned = function() return 1 end,
    GetSpellCooldown = function() end,
    IsSpellInRange = function() return true end,
}
env.C_UnitAuras = {
    GetAuraDataBySpellName = function(unit, name)
        local key = unit .. "|" .. name
        reads[key] = (reads[key] or 0) + 1
        local value = auras[canonical(unit)] and auras[canonical(unit)][name]
        if value and value.expirationTime > env.GetTime() then return value end
    end,
    GetAuraDataByIndex = function() end,
    GetPlayerAuraBySpellID = function() end,
}
env.C_Item = {
    GetItemCount = function() return 0 end,
    GetItemIconByID = function(id) return id + 2000000 end,
    GetItemNameByID = function(id) return "Item " .. id end,
    GetItemSpell = function() end,
    GetItemInfoInstant = function(id) return id, nil, nil, nil, nil, 2, 1 end,
    GetWeaponEnchantInfo = function() return {} end,
}
env.C_Container = { GetContainerNumSlots = function() return 0 end }

-- every pass is queued with C_Timer.After; the ones made so far
local queued = 0
local after = env.C_Timer.After
env.C_Timer.After = function(delay, callback) queued = queued + 1; return after(delay, callback) end
-- runs the one queued pass
local function flush()
    assert(queued == 1, "one pass queued, not " .. queued)
    queued = 0
    ui:flushTimers()
end

ui.time = 100
ui:load("Core.lua", ns)
local db = { group = "all", before = 2, extras = "shadowProt", durability = false }
ns.db = { profile = { auras = { enabled = true, reminders = true, reminder = db } }, global = {} }
-- (Modules/Chat.lua: the one player of every alert sound)
ns.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", alarm = "ALARM_CLOCK_WARNING_3", whisper = "TELL_MESSAGE" }
ns.PlayAlertSound = function(pick) ns.lastAlert = pick; if ui.env.PlaySound then ui.env.PlaySound(pick, "Master") end end
ui:load("Modules/BuffReminders.lua", ns)
local br = ns.BuffReminders
assert(br:ShouldLoad())
br:Init()
-- the login pass, and the group look-in ticker's queued pass, out of the way
ui:flushTimers()
queued = 0
ui:flushTimers()

local function iconFor(key)
    for _, icon in ipairs(br.iconList or {}) do
        if icon:IsShown() and icon.entry and (icon.entry.key or icon.entry.def.key) == key then return icon end
    end
end

-- a direct update: every unit's auras once, the roster once, each member's reach once
reset()
br.Update()
wholePass("a direct update")
assert(reads["raid40|Fortitude"])
assert(rosterReads == 1, "the roster once per pass, not " .. rosterReads)
for i = 1, 40 do assert(reachReads["raid" .. i] == 1, "raid" .. i .. "'s reach once per pass") end
assert(br.shownCount == 0, "nobody misses anything")

-- a burst of UNIT_AURA for one member: one pass, which reads only that member again
reset()
auras.raid5.Fortitude = nil
for _ = 1, 100 do ui:emit("UNIT_AURA", "raid5") end
assert(readCount() == 0, "nothing read before the pass")
aliasAsks = {}
flush()
-- raid1..40 are never one another: only the player is asked about (it may be raid5)
assert(aliasAsks.raid5 == 1, "one alias question for raid5, not " .. tostring(aliasAsks.raid5))
local units = readUnits()
assert(units.raid5 and not units.raid6 and not units.raid1, "only raid5 read again")
assert(rosterReads == 1 and reachReads.raid40 == 1, "roster and reach still asked once in the pass")
local fort = assert(iconFor("fortitude"))
assert(fort.count:GetText() == "1/40" and fort:GetAttribute("*unit*") == "raid5")

-- the player's aura changed: raid1 is the same player, so both tokens are read again
reset()
auras.raid1.Fortitude = nil
ui:emit("UNIT_AURA", "player")
flush()
units = readUnits()
assert(units.player and units.raid1 and not units.raid2 and not units.raid5, "the player and its alias only")
assert(fort.count:GetText() == "2/40")

-- a unit event and a full event in one burst: the full one wins
reset()
ui:emit("UNIT_AURA", "raid2")
ui:emit("GROUP_ROSTER_UPDATE")
flush()
wholePass("the full event wins")

-- a direct (settings) update never reuses a pass's reads
reset()
br.Update()
wholePass("a full pass")

-- in a fight: no pass queued at all
reset()
ui.combat = true
ui:emit("UNIT_AURA", "raid3")
assert(queued == 0 and readCount() == 0)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
flush()
wholePass("a full pass")

-- close to the end: still there, but running out
ui.time = 900
ui:emit("UNIT_AURA", "raid5")
flush()
local prot = assert(iconFor("shadowProt"), "Shadow Protection runs out on everyone")
assert(prot.count:GetText() == "40/40" and fort.count:GetText() == "40/40")
-- run out: the reads kept from the pass before have ended, so they are asked again
reset()
ui.time = 1001
ui:emit("UNIT_AURA", "raid5")
flush()
assert(reads["raid30|Shadow Protection"] == 1, "a kept aura that has ended is read again")
assert(prot.count:GetText() == "40/40" and iconFor("innerFire"))
assert(classReads == 0, "Fortitude and Shadow Protection never ask a member's class")

-- placement: an icon whose slot didn't change keeps its anchor; a moved slot is anchored again
local counts = {}
for _, key in ipairs({ "fortitude", "shadowProt" }) do
    local icon = iconFor(key)
    counts[key] = { clears = 0 }
    icon.ClearAllPoints = function(self)
        counts[key].clears = counts[key].clears + 1
        return Widget.ClearAllPoints(self)
    end
end
local first, second = iconFor("fortitude"), iconFor("shadowProt")
local function slot(icon) return icon == first and "fortitude" or "shadowProt" end
assert(br.iconList[1] == first or br.iconList[1] == second)
local lead = br.iconList[1]
local later = lead == first and second or first
br.Update()
br.Update()
assert(counts[slot(lead)].clears == 0 and counts[slot(later)].clears == 0, "nothing moved: no re-anchoring")
db.size = 40
br.Update()
assert(counts[slot(lead)].clears == 0, "the first slot stays where it was")
assert(counts[slot(later)].clears == 1, "a later slot moved with the bigger icons")
db.orientation = "VERTICAL"
br.Update()
assert(counts[slot(lead)].clears == 1 and counts[slot(later)].clears == 2, "Orientation moves every slot")
db.grow = "BACK"
br.Update()
assert(counts[slot(lead)].clears == 2 and counts[slot(later)].clears == 3, "Growth moves every slot")
br.Update()
assert(counts[slot(lead)].clears == 2 and counts[slot(later)].clears == 3)

-- secure attributes: a pass that changes nothing writes none; a changed one is written again
do
    local writes = {}
    fort.SetAttribute = function(self, key, value)
        writes[#writes + 1] = key
        return Widget.SetAttribute(self, key, value)
    end
    local unit = fort:GetAttribute("*unit*")
    br.Update()
    br.Update()
    assert(#writes == 0, "nothing changed: no attribute written (" .. table.concat(writes, ", ") .. ")")
    Widget.SetAttribute(fort, "*unit*", "nobody")
    br.Update()
    assert(#writes == 1 and writes[1] == "*unit*" and fort:GetAttribute("*unit*") == unit, "only the changed one")
    fort.SetAttribute = nil
end

print("PASS: reminder caches invalidate units/aliases, full/direct updates and expiry; bursts coalesce, combat skips work, roster/reach and layout reuse")
