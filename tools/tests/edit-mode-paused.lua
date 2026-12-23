-- Run from the repository root: luajit tools/tests/edit-mode-paused.lua
-- FlareEditMode:SetPaused: while FlareUI writes an Edit Mode layout (ProfileLayout.lua), the game applies it
-- inside that call. FlareUI's frames stay put until the reload, or catch up when none came.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local events = {}
env.EventRegistry = {
    RegisterFrameEventAndCallback = function(_, event, callback) events[event] = callback end,
    RegisterCallback = function(_, event, callback) events[event] = callback end,
}
env.EditModeManagerFrame = env.CreateFrame("Frame")
env.EditModeManagerFrame.SelectSystem = function() end
env.EditModeManagerFrame.ShowNewLayoutDialog = function() end
env.EditModeSystemSettingsDialog = env.CreateFrame("Frame")
env.Enum = { EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 }, EditModePresetLayoutsMeta = { NumValues = 1 } }
env.EditModePresetLayoutManager = { presetLayoutInfo = { {} }, GetCopyOfPresetLayouts = function() return { {} } end }
local info = { activeLayout = 2, layouts = { { layoutName = "One" }, { layoutName = "Two" } } }
env.C_EditMode = { GetLayouts = function() return info end }
env.securecallfunction = function(f, ...) return f(...) end

local lib = {}
ui:load("Libs/FlareEditMode/FlareEditMode.lua", { FlareEditMode = lib })
local calls, created = {}, 0
lib:RegisterCallback("layout", function(_, index) calls[#calls + 1] = index end)
lib:RegisterCallback("create", function() created = created + 1 end)
local first = #calls
events.EDIT_MODE_LAYOUTS_UPDATED(nil, info)
local base = #calls
assert(base >= first and calls[base] == 2)

lib:SetPaused(true)
info = { activeLayout = 3, layouts = { { layoutName = "One" }, { layoutName = "Two" }, { layoutName = "New" } } }
events.EDIT_MODE_LAYOUTS_UPDATED(nil, info)
events["EditMode.SavedLayouts"]()
assert(#calls == base and created == 0, "paused: no frame moves")
lib:SetPaused(false)
assert(#calls == base + 1 and calls[#calls] == 3, "resumed: the layout on screen now")
lib:SetPaused(false)
assert(#calls == base + 1, "nothing new: nothing moves")
print("PASS: FlareUI's frames stay put while a layout is written")
