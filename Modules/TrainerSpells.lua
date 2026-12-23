local _, ns = ...

--------------------------------------------------
-- TRAINER SPELLS (Buff Reminders > Upkeep > New Trainer Spells, off)
-- The spells your class trainer can teach you now. The list is the game's own: its spellbook holds the ones
-- you haven't learned (FutureSpell) with their level, and marks them "Trainable" once you reach it. The book
-- can't tell where a spell comes from, so left out are: talents, a later rank of a spell you don't have (a
-- talent's), the ones quests and tomes teach, and what your own trainer turned out not to have.
-- A visit to the class trainer settles it: what it sells and for how much, kept per character.
--------------------------------------------------
local TS = {}
ns.TrainerSpells = TS

local ipairs, wipe = ipairs, wipe

-- Taught by a quest, a tome or a mount vendor in Classic. Forever's trainers may differ: one seen at the
-- trainer counts all the same.
TS.ELSEWHERE = {}
for _, id in ipairs({
    71, 355, 7386, 2458, 20252,                          -- Warrior: stances, Taunt, Sunder Armor, Intercept
    7328, 5502, 13819, 23214,                            -- Paladin: Redemption, Sense Undead, the mounts
    883, 982, 1515, 2641, 6991, 5149,                    -- Hunter: the pet quests
    2842,                                                -- Rogue: Poisons
    688, 697, 712, 691, 1122, 18540, 5784, 23161,        -- Warlock: demons, the mounts
    5487, 6795, 6807, 1066, 8946,                        -- Druid: Bear and Aquatic Form, Cure Poison
    8071, 3599, 5394,                                    -- Shaman: the first totems
    23028, 28271, 28272,                                 -- Mage: Arcane Brilliance, the other Polymorphs
    21562, 21564, 27681, 27683,                          -- Priest: the Prayers
    21849, 21850,                                        -- Druid: Gift of the Wild
}) do TS.ELSEWHERE[id] = true end
-- (the last ranks, from raid tomes)
for id = 25286, 25361 do TS.ELSEWHERE[id] = true end

local function Readable(v) return canaccessvalue == nil or canaccessvalue(v) end
-- "Rank 3" in any language: 3; no rank: 1
local function RankOf(text)
    return Readable(text) and type(text) == "string" and tonumber(text:match("(%d+)%D*$")) or 1
end

-- The class part of the spellbook: { id, name, sub, rank, line, level, future, talent }. line: the school's
-- tab. The first tab (General: racials, weapons, professions) is not the class trainer's.
function TS.ReadBook()
    local out = {}
    local SB, types = C_SpellBook, Enum and Enum.SpellBookItemType
    if not (SB and SB.GetNumSpellBookSkillLines and SB.GetSpellBookItemInfo and types) then return out end
    local bank = Enum.SpellBookSpellBank.Player
    for line = 2, SB.GetNumSpellBookSkillLines() or 0 do
        local tab = SB.GetSpellBookSkillLineInfo(line)
        if tab and not tab.shouldHide and not tab.isGuild and not tab.offSpecID then
            for slot = tab.itemIndexOffset + 1, tab.itemIndexOffset + tab.numSpellBookItems do
                local info = SB.GetSpellBookItemInfo(slot, bank)
                if info and info.spellID and Readable(info.name) and not info.isOffSpec
                        and (info.itemType == types.Spell or info.itemType == types.FutureSpell) then
                    local future = info.itemType == types.FutureSpell and not ns.IsPlayerSpell(info.spellID)
                    out[#out + 1] = {
                        id = info.spellID, name = info.name, sub = info.subName, rank = RankOf(info.subName),
                        line = line, future = future,
                        level = future and SB.GetSpellBookItemLevelLearned(slot, bank) or 0,
                        talent = future and SB.IsClassTalentSpellBookItem(slot, bank) or false,
                    }
                end
            end
        end
    end
    return out
end

-- what the trainer had: [spell ID] = its price, or false (not sold)
local function Seen()
    local me = ns.CharDB and ns.CharDB()
    return me and me.trainerSpells or {}
end

-- whether the class trainer teaches it: what your own trainer had, else not one of the quest and tome spells
local function Sold(id, seen)
    if seen[id] == nil then return not TS.ELSEWHERE[id] end
    return seen[id] ~= false
end

-- the spells to learn at your level, whatever they cost; read again only after a change (TS.dirty) or a level
function TS.Open()
    local level = UnitLevel("player")
    if TS.list and not TS.dirty and TS.level == level then return TS.list end
    TS.dirty, TS.level = nil, level
    local book, seen, list = TS.ReadBook(), Seen(), {}
    -- the lowest rank of each spell you know (0), or could learn from the trainer
    local first = {}
    for _, s in ipairs(book) do
        if not s.future then
            first[s.name] = 0
        elseif not s.talent and s.level <= level and Sold(s.id, seen) then
            first[s.name] = math.min(first[s.name] or s.rank, s.rank)
        end
    end
    for _, s in ipairs(book) do
        if s.future and not s.talent and s.level > 0 and s.level <= level then
            -- a later rank of a talent's or a quest's spell you don't have: no rank 1 known or to learn
            if Sold(s.id, seen) and first[s.name] <= 1 then
                local price = seen[s.id]
                s.price = type(price) == "number" and price or nil
                list[#list + 1] = s
            end
        end
    end
    TS.list = list
    return list
end

-- the ones you can pay for (a price not seen yet counts as one you can)
local affordable = {}
function TS.Learnable()
    wipe(affordable)
    local money = GetMoney and GetMoney() or 0
    if not Readable(money) then money = 0 end
    for _, s in ipairs(TS.Open()) do
        if not s.price or s.price <= money then affordable[#affordable + 1] = s end
    end
    return affordable
end

-- At a trainer: note the price of each spell of yours it lists. One it doesn't list is not sold, but only
-- when the list says so for sure: nothing filtered out, spells of two schools or more (a portal trainer has
-- one), and up to that spell's level (a starting zone's trainer stops early).
function TS.Learn()
    if not (GetNumTrainerServices and GetTrainerServiceInfo) then return end
    if IsTradeskillTrainer and IsTradeskillTrainer() then return end
    if C_Trainer and C_Trainer.GetTrainerType and C_Trainer.GetTrainerType() == Enum.TrainerType.Pet then return end
    local listed, names, top = {}, {}, 0
    for i = 1, GetNumTrainerServices() do
        local name, _, _, level, sub = GetTrainerServiceInfo(i)
        if Readable(name) and name then
            listed[name .. ":" .. RankOf(sub)] = GetTrainerServiceCost(i) or 0
            names[name] = true
            if Readable(level) and type(level) == "number" then top = math.max(top, level) end
        end
    end
    local book, schools, count = TS.ReadBook(), {}, 0
    for _, s in ipairs(book) do
        if names[s.name] and not schools[s.line] then schools[s.line] = true; count = count + 1 end
    end
    if count == 0 then return end   -- (a weapon master)
    local whole = count > 1 and GetTrainerServiceTypeFilter and GetTrainerServiceTypeFilter("available")
        and GetTrainerServiceTypeFilter("unavailable")
    local me = ns.CharDB and ns.CharDB()
    if not me then return end
    -- made anew from what is still to learn, so it never grows
    local old, new = me.trainerSpells or {}, {}
    for _, s in ipairs(book) do
        if s.future then
            local price = listed[s.name .. ":" .. s.rank]
            if price == nil and whole and s.level <= top then price = false end
            if price == nil then price = old[s.id] end
            new[s.id] = price
        end
    end
    me.trainerSpells = new
    TS.dirty = true
end

-- Events only while the reminder is on. changed: called once the list may be another one
local watcher
function TS.Watch(on, changed)
    if on == (TS.watching or false) then return end
    TS.watching = on
    if not watcher then
        watcher = CreateFrame("Frame")
        watcher:SetScript("OnEvent", function(_, event)
            TS.dirty = true
            if event ~= "TRAINER_SHOW" and event ~= "TRAINER_UPDATE" then return end
            -- (the list comes in several updates)
            if TS.pending then return end
            TS.pending = true
            C_Timer.After(0.2, function()
                TS.pending = nil
                if not TS.watching then return end
                TS.Learn()
                if TS.changed then TS.changed() end
            end)
        end)
    end
    TS.changed, TS.dirty = changed, true
    for _, event in ipairs({ "TRAINER_SHOW", "TRAINER_UPDATE", "SPELLS_CHANGED", "PLAYER_LEVEL_UP" }) do
        if on then watcher:RegisterEvent(event) else watcher:UnregisterEvent(event) end
    end
end
