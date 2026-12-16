local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local settings = { buffs = "TOP", debuffs = "BOTTOM", onlyMyBuffs = true, onlyMyDebuffs = true, hideBuffs = "30" }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { global = {}, profile = { auras = { hidden = {} }, fonts = { global = { face = "Friz" } } } },
}
local editMode = { IsInEditMode = function() return false end, SettingType = { Dropdown = 1, Checkbox = 2 } }
env.LibStub = function(name) return name == "FlareEditMode" and editMode or {} end
env.GetLocale = function() return "enUS" end
env.UnitClass = function() return "Mage", "MAGE" end
env.CopyTable = function(t)
    local copy = {}
    for key, value in pairs(t) do copy[key] = value end
    return copy
end
env.AuraContainerSortMethod = { Default = 1, AuraInstanceIDOnly = 2, ExpirationOnly = 3, Expiration = 4, NameOnly = 5, Name = 6 }
env.AuraContainerSortDirection = { Normal = 1, Reverse = 2 }
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.CustomAuraContainerAuraProcessingPolicy = { None = 0, ProcessAura = 1 }
env.CustomAuraContainerGroupDefaultOptions = { maxFrameCount = 16, sortMethod = 1, sortDirection = 1 }
local enemy, visible, guid = true, true, "Creature-A"
env.UnitExists = function(unit) return unit ~= "missing" end
env.UnitCanAttack = function() return enemy end
env.UnitCanAssist = function() return not enemy end
env.UnitIsVisible = function() return visible end
env.UnitGUID = function() return guid end
env.canaccessvalue = function(value) return value ~= "hidden" end

ui:load("Core.lua", ns)

local sorts = ns.AuraOrder.With({ { name = "Existing" } },
    function(key) return function() return settings[key] end end,
    function(key) return function(value) settings[key] = value end end, "applied")
assert(sorts[2].get() == "applied" and sorts[4].hidden())
-- Sort By's first choice is Blizzard's order, named Blizzard (not "Default", the meta line's word)
assert(sorts[2].values[1].value == "default" and sorts[2].values[1].text == "Blizzard")
sorts[2].set("time")
sorts[3].set(true)
sorts[4].set(false)
assert(not sorts[4].hidden() and sorts[3].get() and not sorts[4].get())
local sort, direction = ns.AuraOrder.Options(sorts[2].get(), sorts[3].get(), sorts[4].get())
assert(sort == env.AuraContainerSortMethod.ExpirationOnly and direction == env.AuraContainerSortDirection.Reverse)

local refreshes, panelRefreshes = 0, 0
ns.UnitFrames = { Refresh = function() refreshes = refreshes + 1 end }
ns.SettingsPanel = { Refresh = function() panelRefreshes = panelRefreshes + 1 end }
local hidden = ns.HiddenAuras
hidden.Add(11)
hidden.Add(12, "shown")
hidden.Add("12", "shown")
assert(refreshes == 2 and panelRefreshes == 2 and hidden.stamp == 2)
assert(hidden.For("target")[11] and hidden.ShownFor("target")[12] and not hidden.ShownFor("auras"))
local leftOut = hidden.LeftOut("target")
assert(leftOut[11] and leftOut[12] and hidden.LeftOut("target") == leftOut)
hidden.SetList(11, "shown")
assert(hidden.ListOf(11) == "shown" and not hidden.For("target") and not hidden.ShownFor("auras"))
hidden.SetList(11, "hidden")
assert(hidden.For("auras")[11])
hidden.Remove(12, "shown")
assert(not hidden.ShownFor("target") and not hidden.ListOf(12))
hidden.Add(12, "shown")
assert(refreshes == 6 and panelRefreshes == 6)

local aura = ns.AuraPolicy
-- Highlight Purgeable Buffs: only for a character who can purge. The client's RAID_PLAYER_DISPELLABLE
-- also marks an enemy's magic buffs for a paladin's Cleanse (david_ziloth 12-12).
do
    local known, pet = {}, {}
    local book, enum = env.C_SpellBook, env.Enum
    env.Enum = setmetatable({ SpellBookSpellBank = { Player = 0, Pet = 1 } }, { __index = enum })
    env.C_SpellBook = { IsSpellKnown = function(id, bank)
        if bank == 1 then return pet[id] or false end
        return known[id] or false
    end }
    aura.canPurge = nil
    local lanes = aura.UnitLanes("target", settings, false)
    for _, lane in ipairs(lanes) do assert(lane.key ~= "purge", "no purge: no purge row") end
    local buffs
    for _, lane in ipairs(lanes) do if lane.key == "buffs" then buffs = lane end end
    assert(buffs and buffs.filter == "HELPFUL" and buffs.enemyFilter == nil and not buffs.joinPrevious,
        "every enemy buff in the plain row, no border")
    for _, lane in ipairs(aura.TileLanes(settings, { hostile = true, place = "boss" })) do
        assert(lane.key ~= "purge" and lane.filter ~= "HELPFUL|!RAID_PLAYER_DISPELLABLE", "boss tiles: the same")
    end
    -- a spell learned (Purge rank 2): the target, focus and boss rows are built again, once
    local before = refreshes
    known[8012] = true
    ui:emit("SPELLS_CHANGED")
    assert(aura.CanPurge() and refreshes == before + 1, "learned: rebuilt")
    ui:emit("SPELLS_CHANGED")
    assert(refreshes == before + 1, "nothing changed: nothing rebuilt")
    -- a warlock's Felhunter (Devour Magic, the pet's spellbook): purges while it is out
    known[8012] = nil
    ui:emit("SPELLS_CHANGED")
    assert(not aura.CanPurge() and refreshes == before + 2)
    pet[19736] = true
    ui:emit("UNIT_PET", "player")
    assert(aura.CanPurge() and refreshes == before + 3, "the Felhunter called: purges")
    env.C_SpellBook, env.Enum = book, enum
    refreshes = before
end
aura.canPurge = true   -- (the rows below: a character who can purge)
local target = aura.UnitLanes("target", settings, false)
assert(#target == 5 and target[1].filter == "HARMFUL" and target[1].enemyFilter == "HARMFUL|PLAYER")
assert(target[2].filter == "HARMFUL" and target[2].candidates.includeSpellIDs[12])
assert(target[3].stealable and target[3].enemyOnly and target[3].candidates.excludeSpellIDs[11])
assert(not target[3].candidates.excludeSpellIDs[12] and target[3].candidates.maxDuration == 30)
assert(target[4].joinPrevious and target[4].candidates.excludeSpellIDs[12])
assert(target[5].enemyFilter == "HELPFUL|!RAID_PLAYER_DISPELLABLE" and target[5].candidates.includeSpellIDs[12])
local player = aura.UnitLanes("player", settings, true)
assert(#player == 2 and player[1].enemyFilter == nil and player[2].filter == "HELPFUL|PLAYER")
assert(not player[2].candidates.maxDuration)
assert(#aura.UnitLanes("focus", { hideAuras = true }, true) == 0)
assert(aura.PlayerListLane(false).candidates.excludeSpellIDs[11] and aura.PlayerListLane(true).isDebuff)
local boss = aura.TileLanes(settings, { hostile = true, place = "boss" })
assert(#boss == 5 and boss[1].filter == "HARMFUL|PLAYER" and boss[5].filter == "HELPFUL|!RAID_PLAYER_DISPELLABLE")
settings.dispellableOnly = true
local party = aura.TileLanes(settings, { place = "party", dispelPlace = "TOP" })
assert(aura.PlacePolicy(party) == "processDispellable")
assert(party[3].kind == "dispels" and party[3].candidates.processedAuraType == 2)
-- a priest's Weakened Soul joins the dispellable debuffs (Blizzard's rule drops it): your own debuffs on the friend
do
    local wasClass = env.UnitClass
    env.UnitClass = function() return "Priest", "PRIEST" end
    local priest = aura.TileLanes(settings, { place = "party", dispelPlace = "TOP" })
    local ws
    for _, lane in ipairs(priest) do if lane.key == "weakenedSoul" then ws = lane end end
    assert(ws and ws.filter == "HARMFUL|PLAYER" and ws.place == settings.debuffs)
    assert(ws.policy == "none" and ws.joinPrevious, "plain rules, on the debuffs' line")
    local first, rest = aura.SplitPlace({ priest[1], ws })
    assert(#first == 1 and rest[1] == ws, "a container of its own beside Blizzard's rule")
    assert(select(3, aura.SplitPlace({ priest[1], ws })) == true, "alone with the debuffs: on their row")
    -- (Edvard) buffs and debuffs in one place: not at the end of the buffs
    for _, lane in ipairs(priest) do
        if lane.key == "buffs" then
            for _, list in ipairs({ { priest[1], ws, lane }, { lane, priest[1], ws } }) do
                local both, own, beside = aura.SplitPlace(list)
                assert(#both == 2 and #own == 1 and own[1] == ws and beside == false, "on a line of its own")
            end
        end
    end
    settings.dispellableOnly = false
    for _, lane in ipairs(aura.TileLanes(settings, { place = "party" })) do
        assert(lane.key ~= "weakenedSoul", "every debuff shows already: no extra row")
    end
    settings.dispellableOnly = true
    for _, lane in ipairs(aura.TileLanes(settings, { place = "party", editing = true })) do
        assert(lane.key ~= "weakenedSoul", "not in Edit Mode")
    end
    env.UnitClass = function() return "Mage", "MAGE" end
    for _, lane in ipairs(aura.TileLanes(settings, { place = "party" })) do assert(lane.key ~= "weakenedSoul", "priests only") end
    env.UnitClass = wasClass
end
-- Only My Buffs = Blizzard's raid rules + PLAYER, as its own raid frames (7.2 had PLAYER alone)
assert(party[4].filter == "HELPFUL|PLAYER" and party[4].policy == "process" and party[4].candidates.processedAuraType == 1)
-- Filter Debuffs: Filter Buffs' rule on the debuff rows of every frame that has
-- Filter Buffs; the dispel icons keep theirs; off and Edit Mode leave the debuffs alone
do
    settings.hideDebuffs = "600"
    local unitLanes = aura.UnitLanes("target", settings, false)
    assert(unitLanes[1].key == "debuffs" and unitLanes[1].candidates.maxDuration == 600, "unit frames")
    local bossLanes = aura.TileLanes(settings, { hostile = true, place = "boss" })
    assert(bossLanes[1].key == "debuffs" and bossLanes[1].candidates.maxDuration == 600, "boss tiles")
    local tiles = aura.TileLanes(settings, { place = "party", dispelPlace = "TOP" })
    assert(tiles[1].key == "debuffs" and tiles[1].candidates.maxDuration == 600, "party and raid tiles")
    assert(tiles[3].kind == "dispels" and not tiles[3].candidates.maxDuration, "dispel icons keep theirs")
    settings.hideDebuffs = "PERMANENT"
    assert(aura.UnitLanes("focus", settings, false)[1].candidates.maxDuration == 999999)
    assert(not (aura.UnitLanes("focus", settings, true)[1].candidates or {}).maxDuration, "Edit Mode: samples have no duration")
    settings.hideDebuffs = "OFF"
    assert(not (aura.UnitLanes("focus", settings, false)[1].candidates or {}).maxDuration, "Off: no filter")
    settings.hideDebuffs = nil
end
party = aura.TileLanes(settings, { place = "party", dispelPlace = "TOP", editing = true })
assert(#party == 3 and aura.PlacePolicy(party) == "process")
assert(party[1].policy == "none" and party[2].policy == "process" and not party[3].candidates.processedAuraType)

local function newContainer()
    local container = { groups = {}, shown = true, updates = 0 }
    function container:AddAuraGroup(key, filter, options)
        assert(not self.groups[key], "The same group must be reused")
        self.groups[key] = { filter = filter, options = options }
    end
    function container:SetAuraGroupFilterString(key, filter) self.groups[key].filter = filter end
    function container:SetAuraGroupMaxFrameCount(key, count) self.groups[key].count = count end
    function container:SetAuraGroupCandidateFilters(key, filters) self.groups[key].filters = filters end
    function container:SetAuraGroupSortMethod(key, method, direction) self.groups[key].sort = { method, direction } end
    function container:SetAuraGroupLayout(key, layout) self.groups[key].layout = layout end
    function container:SetAuraGroupEnabled(key, enabled) self.groups[key].enabled = enabled end
    function container:SetAuraProcessingPolicy(policy, options) self.policy, self.policyOptions = policy, options end
    function container:IsShown() return self.shown end
    function container:UpdateAllAuras() self.updates = self.updates + 1 end
    return container
end

local container = newContainer()
aura.ApplyPolicy(container, "processDispellable")
assert(container.policy == 1 and container.policyOptions.displayOnlyDispellableDebuffs)
aura.ApplyPolicy(container, "process")
assert(container.policy == 1 and not next(container.policyOptions))
aura.ApplyPolicy(container, "none")
assert(container.policy == 0)

local groups, store = ns.AuraGroups, {}
local look = { font = setmetatable({}, { __index = { face = ns.GLOBAL_FONT } }) }
local oldSignature = groups.Sig(look)
ns.db.profile.fonts.global.face = "Alternate"
assert(groups.Sig(look) ~= oldSignature)
assert(groups.Sig({ 8, n = 10 }) == groups.Sig({ n = 10, 8 }))

groups.Begin(store)
local targetFrame = { Auras = { TOP = { container = container } } }
aura.Begin(targetFrame)
local locked = false
env.C_Secrets = { ShouldAurasBeSecret = function() return locked end }
local function setLook(size)
    return function(button)
        if locked then error("locked aura button") end
        button.size = size
    end
end
local keys = {}
for _, lane in ipairs(target) do
    local key = assert(groups.Add(container, store, lane.key, "small", aura.FilterFor(lane, "target"), {
        initializeFrame = setLook(16),
        candidateFilters = lane.candidates,
    }))
    keys[lane.key] = key
    aura.Track(targetFrame, container, key, lane)
end
groups.Finish(container, store)
aura.Done(targetFrame, "target")
assert(container.groups[keys.debuffs].filter == "HARMFUL|PLAYER" and container.groups[keys.purge].enabled)
enemy, visible = "hidden", false
aura.UnitChanged(targetFrame, "target", true)
assert(container.groups[keys.debuffs].filter == "HARMFUL" and not container.groups[keys.purge].enabled)
local distant = container.groups[keys.buffs].filters
assert(distant.maxDuration == nil and distant.excludeSpellIDs[11] and distant.excludeSpellIDs[12])
assert(container.updates == 1)
aura.UnitChanged(targetFrame, "target", true)
assert(container.updates == 1, "A repeated readable GUID does not rebuild visible aura containers")
guid, visible = "hidden", true
aura.UnitChanged(targetFrame, "target", true)
aura.UnitChanged(targetFrame, "target", true)
assert(container.updates == 3 and container.groups[keys.buffs].filters.maxDuration == 30)

local firstButton, pooledButton = {}, {}
local existing = container.groups[keys.buffs]
existing.options.initializeFrame(firstButton)
assert(firstButton.size == 16)
locked = true
groups.Begin(store)
assert(groups.Add(container, store, "buffs", "large", "HELPFUL", {
    initializeFrame = setLook(24), maxFrameCount = 5, sortMethod = 6, sortDirection = 2, layout = "new",
}) == keys.buffs)
assert(firstButton.size == 16 and existing.count == 5 and existing.sort[1] == 6 and existing.sort[2] == 2 and existing.layout == "new")
local retry = ui.timers[#ui.timers]
assert(retry and not retry.cancelled)
retry.callback()
assert(firstButton.size == 16 and not retry.cancelled)
locked = false
retry.callback()
assert(firstButton.size == 24 and retry.cancelled)
existing.options.initializeFrame(pooledButton)
assert(pooledButton.size == 24, "Later pooled buttons should receive the latest group style")
groups.Finish(container, store)
assert(existing.enabled and not container.groups[keys.purge].enabled and container.groups[keys.purge].count == 0)

do   -- (12-16, N3) store.changedOnly: a reused group gets only the setters whose value changed
    local st, c = { changedOnly = true }, newContainer()
    local calls = {}
    for _, name in ipairs({ "SetAuraGroupFilterString", "SetAuraGroupMaxFrameCount", "SetAuraGroupCandidateFilters",
        "SetAuraGroupSortMethod", "SetAuraGroupLayout", "SetAuraGroupEnabled" }) do
        local f = c[name]
        c[name] = function(...) calls[name] = (calls[name] or 0) + 1 return f(...) end
    end
    local function add(max, layoutW, other)
        groups.Begin(st)
        local key = assert(groups.Add(c, st, "debuffs", "look", "HARMFUL", { maxFrameCount = max,
            candidateFilters = { maxDuration = 30 }, layout = { elementWidth = layoutW } }))
        if other then assert(groups.Add(c, st, "buffs", "look", "HELPFUL", {})) end
        groups.Finish(c, st)
        return key
    end
    local key = add(4, 20)
    add(4, 20)   -- (its first reuse sets everything once: what Blizzard made it with isn't taken on trust)
    calls = {}
    add(4, 20)
    assert(next(calls) == nil, "the same values again: no setter (new tables, same contents)")
    add(6, 20)
    assert(calls.SetAuraGroupMaxFrameCount == 1 and c.groups[key].count == 6 and not calls.SetAuraGroupLayout, "only the maximum")
    calls = {}
    add(6, 24)
    assert(calls.SetAuraGroupLayout == 1 and not calls.SetAuraGroupCandidateFilters and not calls.SetAuraGroupFilterString)
    -- switched off by Finish (not used in a pass): everything again when it comes back, enabled
    groups.Begin(st)
    assert(groups.Add(c, st, "buffs", "look", "HELPFUL", {}))
    groups.Finish(c, st)
    assert(not c.groups[key].enabled and c.groups[key].count == 0)
    calls = {}
    add(6, 24)
    assert(c.groups[key].enabled and c.groups[key].count == 6 and calls.SetAuraGroupLayout == 1, "back: all set again")
    -- a store without the flag (the player buffs): every setter every time, as before
    local plain, pc = {}, newContainer()
    groups.Begin(plain) groups.Add(pc, plain, "x", "look", "HELPFUL", {}) groups.Finish(pc, plain)
    local n = 0
    local f = pc.SetAuraGroupFilterString
    pc.SetAuraGroupFilterString = function(...) n = n + 1 return f(...) end
    groups.Begin(plain) groups.Add(pc, plain, "x", "look", "HELPFUL", {}) groups.Finish(pc, plain)
    assert(n == 1, "no flag: unchanged behaviour")
end

do   -- keepLooks: a lane keeps a group per look (nameplates changing kind of unit), the oldest restyled past the limit
    local kept, container = { keepLooks = 2 }, newContainer()
    local restyles = 0
    local function styled(size)
        return function(button) restyles = restyles + 1 button.size = size end
    end
    local function add(lookName, size)
        groups.Begin(kept)
        local key = assert(groups.Add(container, kept, "debuffs", lookName, "HARMFUL", { initializeFrame = styled(size) }))
        groups.Finish(container, kept)
        return key
    end
    local enemyKey = add("enemy", 20)
    local enemyButton = {}
    container.groups[enemyKey].options.initializeFrame(enemyButton)
    local friendKey = add("friend", 14)
    assert(friendKey ~= enemyKey and not (container.groups[enemyKey].enabled ~= false) and (container.groups[friendKey].enabled ~= false))
    restyles = 0
    assert(add("enemy", 20) == enemyKey and (container.groups[enemyKey].enabled ~= false) and not (container.groups[friendKey].enabled ~= false))
    assert(restyles == 0 and enemyButton.size == 20, "A look the lane has kept switches groups without restyling")
    -- a third look: the group used longest ago (friend) takes it
    assert(add("minor", 10) == friendKey and (container.groups[friendKey].enabled ~= false))
    assert(add("enemy", 20) == enemyKey and restyles == 0)
    -- unset: one group per lane, restyled in place (unit frames, tiles)
    local single = {}
    groups.Begin(single)
    local one = assert(groups.Add(container, single, "buffs", "a", "HELPFUL", { initializeFrame = styled(1) }))
    container.groups[one].options.initializeFrame({})
    restyles = 0
    groups.Begin(single)
    assert(groups.Add(container, single, "buffs", "b", "HELPFUL", { initializeFrame = styled(2) }) == one and restyles == 1)
end

ns.db.profile.auras = { hidden = { [99] = "target" } }
assert(hidden.For("target")[99] and not hidden.For("target")[11] and hidden.ShownFor("target") == nil)
do   -- the dispel type icons follow the unit's side, with or without side filters
    local sides, assist, exists = {}, env.UnitCanAssist, env.UnitExists
    env.UnitExists = function() return true end
    ns.AuraLook = { DispelSide = function(_, side) sides[#sides + 1] = side end }
    env.UnitCanAssist = function() return false end   -- an enemy, or a player of the other side who isn't flagged
    aura.UpdateSide({}, "target")
    aura.UpdateSide({}, "player")
    env.UnitCanAssist = function() return true end
    aura.UpdateSide({}, "target")
    assert(#sides == 3 and sides[1] == true and sides[2] == false and sides[3] == false)
    local secret = env.canaccessvalue
    env.canaccessvalue = function() return false end
    assert(not aura.CanDispelOn("target") and aura.CanDispelOn("player"), "unknown: no icons, yourself always")
    env.canaccessvalue = secret
    env.UnitExists = function() return false end
    assert(aura.CanDispelOn("target"), "no unit (Edit Mode): nothing hidden")
    ns.AuraLook, env.UnitCanAssist, env.UnitExists = nil, assist, exists
end

-- A group that shows at most n leaves its first 10 - n buttons bare (Blizzard makes 10 at a time and hands out
-- the last made first): no styling for buttons never seen. One that shows after all is styled then. (12-14)
do
    groups.BATCH = 10   -- (the fixture sets 0 for the single-button tests)
    local store, c = {}, newContainer()
    local styled = 0
    local function style(size) return function(button) styled = styled + 1 button.size = size end end
    groups.Begin(store)
    local key = assert(groups.Add(c, store, "debuffs", "small", "HARMFUL", { initializeFrame = style(16), maxFrameCount = 3 }))
    groups.Finish(c, store)
    local made = {}
    for i = 1, groups.BATCH do
        made[i] = env.CreateFrame("Button", nil, env.UIParent)
        made[i]:Hide()
        c.groups[key].options.initializeFrame(made[i])
    end
    assert(styled == 3, "only the buttons the group can show are styled: " .. styled)
    assert(made[1].size == nil and made[7].size == nil and made[8].size == 16 and made[10].size == 16, "the first 7 stay bare")
    -- a new look restyles only the styled ones
    styled = 0
    store.keepLooks = 1
    groups.Begin(store)
    assert(groups.Add(c, store, "debuffs", "large", "HARMFUL", { initializeFrame = style(24), maxFrameCount = 3 }) == key)
    groups.Finish(c, store)
    assert(styled == 3 and made[8].size == 24 and made[1].size == nil, "a restyle skips bare buttons")
    -- the same maximum again: still bare
    groups.Begin(store)
    groups.Add(c, store, "debuffs", "large", "HARMFUL", { initializeFrame = style(24), maxFrameCount = 3 })
    groups.Finish(c, store)
    assert(styled == 3 and made[1].size == nil, "the same maximum: nothing styled")
    -- a higher maximum can hand them out: all styled then, with the group's look (Forever refuses scripts
    -- on aura buttons, so this is the moment, not their first show); locked ones once auras can be read
    locked = true
    local lockedStyle = function(button) if locked then error("locked aura button") end styled = styled + 1 button.size = 30 end
    store.keepLooks = 1
    groups.Begin(store)
    groups.Add(c, store, "debuffs", "huge", "HARMFUL", { initializeFrame = lockedStyle, maxFrameCount = 6 })
    groups.Finish(c, store)
    assert(made[1].size == nil, "locked: not styled yet")
    locked = false
    local retry = ui.timers[#ui.timers]
    assert(retry, "a retry is waiting")
    retry.callback()
    for i = 1, 10 do assert(made[i].size == 30, "button " .. i .. " styled once auras can be read") end
    -- styleAll (the player buffs: their maximum follows the weapon enchants, set elsewhere): every button styled
    local all, c2 = {}, newContainer()
    groups.Begin(all)
    local allKey = assert(groups.Add(c2, all, "buffs", "small", "HELPFUL", { initializeFrame = style(16), maxFrameCount = 3, styleAll = true }))
    groups.Finish(c2, all)
    assert(c2.groups[allKey].options.styleAll == nil, "our option stays ours")
    styled = 0
    for _ = 1, 10 do c2.groups[allKey].options.initializeFrame(env.CreateFrame("Button", nil, env.UIParent)) end
    assert(styled == 10, "styleAll: every button styled")
    groups.BATCH = 0
end

print("PASS: aura filters, target changes, layout reuse and locked-button restyling")
