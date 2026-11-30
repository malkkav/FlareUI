-- Run from the repository root: luajit tools/tests/trp3-names.lua
-- (11-29, Darbii) Total RP 3: FlareUI's frames show a player's roleplay name through its public Player API
-- (Core.lua ns.RP, ns.UnitDisplayName), and redraw when TRP3 sends new data.
local ui, ns = dofile("tools/tests/fixtures/core.lua")({ unitframes = { fullNames = true } })
local env = ui.env

local players = { target = true, party1 = true }
env.UnitIsPlayer = function(unit) return players[unit] == true end
env.UnitName = function(unit)
    if unit == "target" then return "Kaldalar", "Waterlight" end
    if unit == "party1" then return "Mira", "Reed" end
    return "Kobold"
end
env.Constants = { CharacterNameSeparatorConsts = { CHARACTERNAME_SURNAME_SEPARATOR = " " } }

-- no TRP3: the game's names
assert(ns.UnitDisplayName("target") == "Kaldalar Waterlight")
assert(ns.UnitDisplayName("target", nil, false) == "Kaldalar")

-- TRP3 loaded (its Player class with a static constructor); party1 has no profile name
local profiles = { target = { first = "Kaldalar", last = "Rainmist" }, party1 = { first = "", last = "" } }
local function Player(unit)
    local p = profiles[unit] or { first = "", last = "" }
    return {
        GetFirstName = function() return p.first end,
        GetLastName = function() return p.last end,
        GetRoleplayingName = function()
            local full = (p.first .. " " .. p.last):gsub("^%s+", ""):gsub("%s+$", "")
            return full
        end,
    }
end
env.AddOn_TotalRP3 = { Player = { static = { CreateFromUnit = Player } } }
assert(ns.UnitDisplayName("target") == "Kaldalar Rainmist", "full name pick: the roleplay name")
assert(ns.UnitDisplayName("target", nil, false) == "Kaldalar", "first name pick")
assert(ns.UnitDisplayName("target", nil, "lastname") == "Rainmist", "last name pick")
assert(ns.UnitDisplayName("target", "focus", true) == "Kaldalar", "focus and target-of show the first name")
assert(ns.UnitDisplayName("party1") == "Mira Reed", "no roleplay name: the game's")
assert(ns.UnitDisplayName("pet") == "Kobold", "not a player: the game's")
assert(ns.UnitDisplayName("target", nil, true, true) == "Kaldalar Waterlight", "gameName asks for the game's")
-- the constructor straight on Player works too
env.AddOn_TotalRP3 = { Player = { CreateFromUnit = Player } }
assert(ns.UnitDisplayName("target") == "Kaldalar Rainmist")

-- TRP3's own nameplate setting at Original Name turns it off
local setting = "CustomizeNames"
env.TRP3_NamePlatesSettings = { CustomizeNames = setting }
local value = "OriginalName"
env.TRP3_API = { configuration = { getValue = function(key) assert(key == setting); return value end } }
assert(ns.UnitDisplayName("target") == "Kaldalar Waterlight", "TRP3 set to original names")
value = "FirstName"
assert(ns.UnitDisplayName("target") == "Kaldalar Rainmist")

-- TRP3's events redraw the names once, after a short wait
local registered = {}
env.TRP3_Addon = { Events = { REGISTER_DATA_UPDATED = "REGISTER_DATA_UPDATED" } }
env.TRP3_API.RegisterCallback = function(owner, event, fn)
    assert(owner == env.TRP3_Addon)
    registered[event] = fn
end
ns.RP.Hook()
assert(registered.REGISTER_DATA_UPDATED and registered.ROLEPLAY_STATUS_CHANGED and registered.CONFIGURATION_CHANGED)
local redraws = 0
ns.RP.OnChange(function() redraws = redraws + 1 end)
registered.REGISTER_DATA_UPDATED("target")
registered.REGISTER_DATA_UPDATED("party1")
assert(redraws == 0, "not at once")
ui:flushTimers()
assert(redraws == 1, "several updates: one redraw")
ns.RP.Hook()
registered.ROLEPLAY_STATUS_CHANGED()
ui:flushTimers()
assert(redraws == 2)

print("PASS: Total RP 3 roleplay names on FlareUI's frames, by name pick, with TRP3's events")
