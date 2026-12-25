-- Run from the repository root: luajit tools/tests/layout-copy-sizes.lua
-- An Edit Mode layout copied: FlareUI's spots, sizes and Scales go with it (ProfileLayout.lua), found by
-- FlareEditMode's "create" event even when Blizzard puts the new layout before the character's own ones.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env, events = ui.env, {}
env.EventRegistry = {
    RegisterFrameEventAndCallback = function(_, event, callback) events[event] = callback end,
    RegisterCallback = function(_, event, callback) events[event] = callback end,
}
local manager = env.CreateFrame("Frame")
env.EditModeManagerFrame = manager
manager.SelectSystem = function() end
manager.ShowNewLayoutDialog = function() end
manager.ShowImportLayoutDialog = function() end
env.EditModeSystemSettingsDialog = env.CreateFrame("Frame")
env.Enum = { EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 }, EditModePresetLayoutsMeta = { NumValues = 1 },
    EditModeLayoutType = { Preset = 0, Account = 1, Character = 2 } }
env.EditModePresetLayoutManager = { presetLayoutInfo = { {} }, GetCopyOfPresetLayouts = function() return { { layoutName = "Modern" } } end }
env.CopyTable = env.CopyTable or function(t)
    local function copy(v)
        if type(v) ~= "table" then return v end
        local out = {}
        for k, x in pairs(v) do out[k] = copy(x) end
        return out
    end
    return copy(t)
end
env.securecallfunction = function(f, ...) return f(...) end
local one = { layoutName = "One", layoutType = 1 }
local mine = { layoutName = "Mine", layoutType = 2 }
local info = { activeLayout = 2, layouts = { one, mine } }
env.C_EditMode = { GetLayouts = function() return info end }
manager.GetActiveLayoutInfo = function() return info.layouts[info.activeLayout - 1] end

local lib = {}
local function Profile()
    return { homeLayout = "Home", unitframes = { layouts = {
        One = { player = { point = "TOP", x = 5 }, values = { ["player:width"] = 260, scale = 120 } },
        Copy = { values = { ["player:width"] = 90 } } } } }
end
local profile, other = Profile(), Profile()
local ns = { FlareEditMode = lib, Dialogs = {}, L = setmetatable({}, { __index = function(_, k) return k end }), db = { profile = profile, sv = { profiles = { a = profile, b = other } } } }
ui:load("Libs/FlareEditMode/FlareEditMode.lua", ns)
env.LibStub = function() return lib end
env.StaticPopupDialogs = env.StaticPopupDialogs or {}
ui:load("ProfileLayout.lua", ns)
events.EDIT_MODE_LAYOUTS_UPDATED(nil, info)

local function Save(layouts, active)
    info = { activeLayout = info.activeLayout, layouts = layouts }
    events["EditMode.SavedLayouts"]()
    info.activeLayout = active
    events.EDIT_MODE_LAYOUTS_UPDATED(nil, info)
end
local stores = profile.unitframes.layouts

-- a copy of One, an account layout: it goes in before the character's own
manager:ShowNewLayoutDialog(one)
local copy = { layoutName = "Copy", layoutType = 1 }
Save({ one, copy, mine }, 3)
assert(ns.LayoutValue(stores, "Copy", "player:width") == 260 and ns.LayoutValue(stores, "Copy", "scale") == 120, "the sizes came along")
assert(stores.Copy.player.x == 5 and stores.Copy.player ~= stores.One.player, "the spots, a copy of their own")
assert(other.unitframes.layouts.Copy.values["player:width"] == 260, "an account layout: every profile")
assert(stores.Mine == nil, "the last layout is not the new one")
-- the settings take the source's size, not the base
local settings = { width = 200, sizeBase = { width = 200 } }
ns.ApplyLayoutSizes(stores, "Copy", "player:", settings, { "width" })
assert(settings.width == 260)

-- New Layout names no source: the one on screen (Copy)
stores.Copy.values["player:width"] = 300
manager:ShowNewLayoutDialog()
local fresh = { layoutName = "Fresh", layoutType = 2 }
Save({ one, copy, mine, fresh }, 5)
assert(stores.Fresh.values["player:width"] == 300)
assert(other.unitframes.layouts.Fresh == nil, "a character layout: the profile in use only")

-- a source FlareUI has nothing for: what an older layout of the new name left goes
stores.Old = { values = { ["player:width"] = 90 } }
manager:ShowNewLayoutDialog({ layoutName = "Modern", layoutType = 0 })
local old = { layoutName = "Old", layoutType = 2 }
Save({ one, copy, mine, fresh, old }, 6)
assert(stores.Old == nil)

-- an import after a cancelled New Layout box is no copy
manager:ShowNewLayoutDialog(one)
manager:ShowImportLayoutDialog()
Save({ one, copy, mine, fresh, old, { layoutName = "Imported", layoutType = 2 } }, 7)
assert(stores.Imported == nil)
print("PASS: a copied layout keeps its source's spots, sizes and Scales")
