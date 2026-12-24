-- Run from the repository root: luajit tools/tests/bags-set-categories.lua
-- Equipment sets as bag categories (Bags.SetCategories): the whole of Bags.lua loaded with client doubles.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
env.Enum = { ItemQuality = { Poor = 0, Uncommon = 2 }, ItemClass = { Weapon = 2, Armor = 4 }, ItemBind = { OnEquip = 2 } }
-- what the game answers for a slot: the names of the sets its item is in
local held = {
    [0] = { [3] = "Fishing, Tank", [4] = "Tank Two" }, [1] = { [5] = "Tank" },
    [2] = { [1] = "Fishing", [2] = "Heal, Raid" }, [5] = { [2] = "Tank" },
}
local sets = { [7] = "Tank", [4] = "Fishing", [9] = "Empty", [2] = "Heal, Raid" }
env.canaccessvalue = function(value) return value ~= "secret" end
env.C_Container = {
    GetContainerNumSlots = function() return 6 end,
    GetContainerItemEquipmentSetInfo = function(bag, slot)
        if bag == 3 then return "secret", "secret" end
        local names = held[bag] and held[bag][slot]
        return names ~= nil, names or ""
    end,
}
env.C_EquipmentSet = {
    GetEquipmentSetIDs = function() return { 7, 4, 9, 2 } end,
    GetEquipmentSetInfo = function(id) return sets[id] end,
    GetItemLocations = function() error("it can close the game") end,
}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {}, db = { profile = { tweaks = {} } },
}
ui:load("Modules/Bags.lua", ns)
local Bags = assert(ns.Bags)

local list, where = Bags.SetCategories.Read()
assert(#list == 4 and list[1].key == "set:7" and list[1].name == "Tank" and list[2].name == "Fishing")
-- an item in two sets goes in the first (Tank's bag 0 slot 3 is also in Fishing)
assert(where[0][3] == "set:7")
assert(where[1][5] == "set:7" and where[2][1] == "set:4")
-- a name with a comma is one set; a name that only starts like another isn't that one
assert(where[2][2] == "set:2" and not where[0][4])
-- slots outside the bags, and answers the addon can't read, are left out
assert(not where[5] and not where[3])
local count = 0
for _, bag in pairs(where) do for _ in pairs(bag) do count = count + 1 end end
assert(count == 4)
-- the grid's order is bottom first: the sets sit between Junk and Equipment, reading Tank first below Equipment
local order = Bags.SetCategories.Order(list)
local want = { "other", "quest", "materials", "junk", "set:2", "set:9", "set:4", "set:7", "equipment", "consumables" }
assert(#order == #want)
for i, key in ipairs(want) do assert(order[i] == key, "order " .. i .. ": " .. tostring(order[i])) end
-- without the Equipment Manager API, no sets
env.C_EquipmentSet = nil
local none, nowhere = Bags.SetCategories.Read()
assert(#none == 0 and next(nowhere) == nil)
print("PASS: equipment sets become bag categories in Blizzard's order, first set wins, by the game's answer per slot")
