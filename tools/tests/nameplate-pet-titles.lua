local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")({})
local env = ui.env
env.IsInInstance = function() return false end
env.GetCVar = function() return "0" end
env.canaccessvalue = function() return true end
env.UnitName = function() return "Wolf" end
local units = {
    nameplate1 = { owner = "Player-1", line = "Alice's Pet" },
    nameplate2 = { line = "Level 10 Beast" },
}
env.UnitOwnerGUID = function(unit) return units[unit].owner end
env.C_TooltipInfo = { GetUnit = function(unit)
    return { lines = { [2] = { leftText = units[unit].line } } }
end }
ui:load("Modules/Nameplates.lua", ns)

local title = ns.Nameplates.NPCTitle
assert(title("nameplate1") == "Alice's Pet")
assert(title("nameplate2") == nil, "a wild wolf must not inherit a same-named pet's owner")
units.nameplate2 = { owner = "Player-2", line = "Bob's Pet" }
assert(title("nameplate2") == "Bob's Pet", "after taming, ignore the wild wolf's cached absence of a title")
assert(title("nameplate1") == "Alice's Pet", "each wolf still shows its own owner")
-- a language whose line writes the level word another way: its own line format tells it isn't a title
ns.Tooltips = { LevelPatterns = function() return { "^Stufe %d+" } end }
units.nameplate2 = { line = "Stufe 10 Wildtier" }
env.UnitName = function() return "Bear" end
assert(title("nameplate2") == nil, "a level line is no title")
print("PASS: same-named wolves show their current owner's title after taming")
