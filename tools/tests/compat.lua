-- Compat.lua: FlareUI's parts step aside only while another addon really draws them
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local ns = { L = setmetatable({}, { __index = function(_, key) return key end }) }
local loaded, titles = {}, {}
env.C_AddOns.IsAddOnLoaded = function(name) return loaded[name] == true end
env.C_AddOns.GetAddOnMetadata = function(name, field) if field == "Title" then return titles[name] or name end end
local class = "MAGE"
env.UnitClass = function() return "Class", class end
ui:load("Compat.lua", ns)
local C = ns.Compat

-- nothing loaded: every part is FlareUI's
for part in pairs(C.PARTS) do assert(C.Owner(part) == nil, part .. ": nobody else") end

-- an addon that always replaces the part: loaded means in charge; its title, colour codes dropped
loaded.Baganator, titles.Baganator = true, "|cff00ff00Baganator|r"
local title, folder = C.Owner("bags")
assert(title == "Baganator" and folder == "Baganator", "a replacer owns the bags")
loaded.Baganator = nil

-- (the audit's biggest miss) EnhanceQoL's bag module is opt-in: installed alone isn't enough
loaded.EnhanceQoLBags = true
env.EnhanceQoL = { db = { enableBagsModule = false } }
assert(C.Owner("bags") == nil, "EnhanceQoL's bags off: FlareUI's bags")
env.EnhanceQoL.db.enableBagsModule = nil
assert(C.Owner("bags") == nil, "never turned on: FlareUI's bags")
env.EnhanceQoL.db.enableBagsModule = true
assert(C.Owner("bags") == "EnhanceQoLBags", "EnhanceQoL's bags on: theirs")
env.EnhanceQoL = nil
assert(C.Owner("bags") == "EnhanceQoLBags", "unreadable: theirs, as before")
loaded.EnhanceQoLBags = nil

-- ElvUI: each of its parts by its own switch (bags and chat were missing before 12-08)
loaded.ElvUI = true
env.ElvUI = { { private = { bags = { enable = false }, chat = { enable = true }, actionbar = { enable = false },
                            nameplates = { enable = false } } } }
assert(C.Owner("bags") == nil and C.Owner("chat") == "ElvUI" and C.Owner("actionbars") == nil and C.Owner("nameplates") == nil)
env.ElvUI[1].private.bags.enable, env.ElvUI[1].private.chat.enable = true, false
assert(C.Owner("bags") == "ElvUI" and C.Owner("chat") == nil)
env.ElvUI[1].private.bags = nil
assert(C.Owner("bags") == "ElvUI", "a missing ElvUI setting counts as on (its default)")
env.ElvUI = nil
loaded.ElvUI = nil

-- a reader that breaks counts as in charge
local entry = { addon = "Broken", active = function() error("boom") end }
loaded.Broken = true
assert(C.Active(entry) == true, "an error: theirs")
loaded.Broken = nil
assert(C.Active(entry) == false, "not loaded: never theirs")

-- the order is kept: the first addon in charge is named
loaded.Plater, loaded.Platynator = true, true
assert(select(2, C.Owner("nameplates")) == "Plater")
loaded.Plater, loaded.Platynator = nil, nil

-- (12-18 audit B1, L1, L2) DaylightUI's bags by its module switch; loot windows and roll lists of others
loaded.DaylightUI_Bags = true
env.DaylightUI = { API = { IsModuleEnabled = function(name) return name == "Bags" and env.daylightBags end } }
env.daylightBags = false
assert(C.Owner("bags") == nil, "DaylightUI's bags module off: FlareUI's bags")
env.daylightBags = true
assert(C.Owner("bags") == "DaylightUI_Bags", "DaylightUI's bags on: theirs")
loaded.DaylightUI_Bags, env.DaylightUI = nil, nil
loaded.XLoot_Frame, loaded.XLoot_Group = true, true
assert(C.Owner("lootWindow") == "XLoot_Frame" and C.Owner("lootRolls") == "XLoot_Group", "XLoot's window and rolls")
loaded.XLoot_Frame, loaded.XLoot_Group = nil, nil
loaded.EnhanceQoL = true
env.EnhanceQoL = { db = { floatingLootWindow = false, floatingLootGroupRolls = true } }
assert(C.Owner("lootWindow") == nil and C.Owner("lootRolls") == "EnhanceQoL", "EnhanceQoL by each switch")
loaded.EnhanceQoL, env.EnhanceQoL = nil, nil
loaded.EllesmereUIQoL = true
local euiRolls = false
env.EllesmereUI = { _LootRolls = { Get = function(key) return key == "enabled" and euiRolls end } }
assert(C.Owner("lootRolls") == nil, "EllesmereUI's roll frame off (its default)")
euiRolls = true
assert(C.Owner("lootRolls") == "EllesmereUIQoL", "EllesmereUI's roll frame on")
loaded.EllesmereUIQoL, env.EllesmereUI = nil, nil

print("PASS: compat: other addons own a part only while their own switch for it is on")
