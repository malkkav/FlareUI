-- Run from the repository root: luajit tools/tests/perf-core-qol-auras.lua
-- Core.lua's shared aura helpers, made cheaper without changing what they answer:
--   ns.AuraGroups.Sig reuses its lists, and gives the same key as building them anew each call;
--   AP.Watch's UNIT_AURA watcher asks the containers for their units only when a change can be the swap
--   (added or removed auras, a full update), and asks the container last found for a unit first.
local ui, ns = dofile("tools/tests/fixtures/core.lua")()
local env = ui.env
local AP, Sig = ns.AuraPolicy, ns.AuraGroups.Sig

-- 1. Sig: the key as the lists-per-call way built it
local FONT_FIELDS = { "face", "size", "flags", "enableShadow", "shadowX", "shadowY" }
local function Reference(...)
    local parts = {}
    local function add(value, depth)
        if type(value) ~= "table" then
            parts[#parts + 1] = tostring(value)
            if value == ns.GLOBAL_FONT then parts[#parts + 1] = ns.GlobalFontFace() end
            return
        end
        if depth > 3 then parts[#parts + 1] = "{}" return end
        local keys = {}
        for k in pairs(value) do keys[#keys + 1] = tostring(k) end
        table.sort(keys)
        parts[#parts + 1] = "{"
        for _, k in ipairs(keys) do
            local v = value[k]
            if v == nil then v = value[tonumber(k)] end
            if type(v) ~= "function" then
                parts[#parts + 1] = k .. "="
                add(v, depth + 1)
            end
        end
        for _, field in ipairs(FONT_FIELDS) do
            if rawget(value, field) == nil and value[field] ~= nil then
                parts[#parts + 1] = field .. "=" .. tostring(value[field])
                if value[field] == ns.GLOBAL_FONT then parts[#parts + 1] = ns.GlobalFontFace() end
            end
        end
        parts[#parts + 1] = "}"
    end
    for i = 1, select("#", ...) do add((select(i, ...)), 0) end
    return table.concat(parts, "|")
end

ns.db.profile.fonts = { global = { face = "Morpheus" } }
local inherited = setmetatable({ size = 12 }, { __index = { face = ns.GLOBAL_FONT, flags = "OUTLINE", enableShadow = true } })
local deep = { a = { b = { c = { d = { e = 1 } } } } }
local cases = {
    { 24, true, "square", nil, false },
    { { size = 24, border = { 1, 0.5, 0 }, stealable = true, fn = print, [1] = "one", [2] = 2 } },
    { "kind", 18, false, inherited, deep, { font = inherited, list = { 3, 2, 1 } } },
    { {} , { {} }, ns.GLOBAL_FONT, 0.5, -1 },
    {},
}
for i, args in ipairs(cases) do
    local n = 0
    for k in pairs(args) do if k > n then n = k end end
    local want = Reference(unpack(args, 1, n))
    assert(Sig(unpack(args, 1, n)) == want, "case " .. i .. ": the same key")
    assert(Sig(unpack(args, 1, n)) == want, "case " .. i .. ": the same key again (lists reused)")
end
-- a short key after a long one: nothing of the long one is left in it
assert(Sig(deep, inherited, cases[2][1]) == Reference(deep, inherited, cases[2][1]))
assert(Sig(1) == "1" and Sig() == "")

-- a metamethod asking for a key while one is being built: each gets its own
local nested
local asks = setmetatable({ x = 1 }, { __index = function(_, key)
    if key == "size" then nested = Sig({ inner = 2 }, 7) end
end })
assert(Sig(asks, 3) == Reference(asks, 3))
assert(nested == Reference({ inner = 2 }, 7))

-- an error while building: raised as before, and the next key is whole
local broken = setmetatable({ y = 1 }, { __index = function(_, key) if key == "face" then error("bad face") end end })
local ok, err = pcall(Sig, { a = 1, b = 2 }, broken)
assert(not ok and tostring(err):find("bad face", 1, true))
assert(Sig({ b = 1, a = 2 }, deep) == Reference({ b = 1, a = 2 }, deep), "the lists start clean after an error")

-- 2. the UNIT_AURA watcher
local asked = 0
local function Container(unit)
    local c = { unit = unit, shown = true, reads = 0 }
    function c:GetUnit() asked = asked + 1 return self.unit end
    function c:IsShown() return self.shown end
    function c:UpdateAllAuras() self.reads = self.reads + 1 end
    AP.Watch(c)
    return c
end
local tiles = {}
for i = 1, 40 do tiles[i] = Container("raid" .. i) end
env.InCombatLockdown = function() return false end
env.IsInGroup = function() return true end
ui.time = 100
local function Aura(id, spell) return { auraInstanceID = id, spellId = spell } end

-- an update to auras already there (a stack, a refresh): no container is asked
asked = 0
for i = 1, 40 do
    ui:emit("UNIT_AURA", "raid" .. i, { updatedAuraInstanceIDs = { 5 } })
    ui:emit("UNIT_AURA", "raid" .. i, { addedAuras = {}, removedAuraInstanceIDs = {} })
end
assert(asked == 0, "updates alone never look for the unit's container")

-- an added aura: found once, then the container is asked straight away
ui:emit("UNIT_AURA", "raid17", { addedAuras = { Aura(1, 1126) } })
asked = 0
ui:emit("UNIT_AURA", "raid17", { addedAuras = { Aura(2, 1459) } })
assert(asked == 1, "the container last found is asked first")

-- the swap still re-reads that unit's container, after the wait
ui:emit("UNIT_AURA", "raid17", { removedAuraInstanceIDs = { 1 }, addedAuras = { Aura(3, 1126) } })
ui:flushTimers()
assert(tiles[17].reads == 1 and tiles[16].reads == 0)

-- the unit moves to another tile (a roster change): the old tile no longer answers for it
tiles[17].unit, tiles[18].unit = "raid18", "raid17"
ui:emit("GROUP_ROSTER_UPDATE")
ui.time = ui.time + 5
ui:emit("UNIT_AURA", "raid17", { addedAuras = { Aura(10, 24932) } })
ui:emit("UNIT_AURA", "raid17", { removedAuraInstanceIDs = { 10 }, addedAuras = { Aura(11, 24932) } })
ui:flushTimers()
assert(tiles[18].reads == 1 and tiles[17].reads == 1, "the tile now showing the unit is re-read")

-- a full update still clears what was seen (no swap with an aura from before it)
ui.time = ui.time + 5
ui:emit("UNIT_AURA", "raid5", { addedAuras = { Aura(20, 768) } })
ui:emit("UNIT_AURA", "raid5", { isFullUpdate = true })
ui:emit("UNIT_AURA", "raid5", { removedAuraInstanceIDs = { 20 } })
ui:emit("UNIT_AURA", "raid5", { addedAuras = { Aura(21, 768) } })
ui:flushTimers()
assert(tiles[5].reads == 0, "a full update forgets the auras seen before it")

-- a secret change list: nothing read, no container asked
env.canaccessvalue = function(v) return type(v) ~= "table" or not v.secret end
asked = 0
ui:emit("UNIT_AURA", "raid3", { secret = true })
ui:emit("UNIT_AURA", "raid3", { addedAuras = { secret = true } })
assert(asked == 0)
env.canaccessvalue = function() return true end

print("PASS: Sig gives the same keys with reused lists; the aura watcher skips updates and finds a unit's container first")
