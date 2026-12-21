-- The settings panel draws the Info Panel's picture only when it can be seen: a change to a row with a
-- picture draws that row's picture once (not the page's first), and a custom tab that takes the right
-- column draws none.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S, P = ui.env, ns.Settings, ns.SettingsPreview
ns.db.profile.test = { flag = false }
ns.defaults.profile.test = { flag = false }

local pageDraws, rowDraws, lastRowValue = 0, 0, nil
-- the page's picture ("rm" pages show the radial) and the row's own
P.renderers.radial = function(canvas) pageDraws = pageDraws + 1; canvas:Text("page", "page", 8, 8) end
P.renderers.count = function(canvas, spec)
    rowDraws = rowDraws + 1
    lastRowValue = spec.value
    canvas:Text("row", tostring(spec.value), 8, 8)
end

local built = 0
S:Module{ key = "rm", group = "top", tabs = {
    { key = "settings" },
    { key = "radials", preview = true, custom = function() built = built + 1 end },
} }
S:Row{ key = "rm.flag", path = "test.flag", previewKind = "count", tab = "settings" }
ns.db.profile.test.size = 1
ns.defaults.profile.test.size = 1
-- (only the minimap drawer's picture shows a value before it is saved)
P.renderers.minimapDrawer = P.renderers.count
S:Row{ key = "rm.size", kind = "range", path = "test.size", previewKind = "minimapDrawer", tab = "settings",
    choices = { { 1, "1" }, { 2, "2" }, { 3, "3" }, { 4, "4" } } }

ui:load("Settings/PadNav.lua", ns)
ui:load("Settings/Panel.lua", ns)
local Panel = ns.SettingsPanel

Panel:Open("rm", "settings")
assert(pageDraws == 1 and rowDraws == 0, "opening draws the page's picture once: " .. pageDraws .. "/" .. rowDraws)

-- a change to a row with a picture: its picture, drawn once; the page's isn't drawn and thrown away first
local row = assert(ui:find(function(w) return w.row and w.row.key == "rm.flag" and w:IsVisible() end))
row.control:Click()
assert(ns.db.profile.test.flag == true, "the switch saved")
assert(rowDraws == 1 and lastRowValue == true, "the row's picture shows the new value: " .. rowDraws)
assert(pageDraws == 1, "no page picture drawn under the row's: " .. pageDraws)

-- a refresh by hand still draws the picture shown (the row's, with its saved value), once
Panel:Refresh()
assert(pageDraws == 1 and rowDraws == 2, "a plain refresh draws once: " .. pageDraws .. "/" .. rowDraws)

-- a custom tab that takes the right column: no picture drawn behind it
Panel:Open("rm", "radials")
assert(built == 1, "the custom tab was built")
assert(pageDraws == 1 and rowDraws == 2, "nothing drawn under the custom tab: " .. pageDraws .. "/" .. rowDraws)
Panel:Refresh()
assert(pageDraws == 1 and rowDraws == 2, "nor on its refresh: " .. pageDraws .. "/" .. rowDraws)

-- back on a normal tab the page's picture is drawn again
Panel:Open("rm", "settings")
assert(pageDraws == 2, "the page's picture comes back: " .. pageDraws)

-- toggle menus (toggleHold) wait for the menu to close; the row's picture shows at once
Panel.toggleHold = true
S.rows["rm.flag"]:Set(false)
Panel.toggleHold = nil
assert(Panel.toggleRefreshPending and rowDraws == 3 and lastRowValue == false, "held: the row's picture now, the page later")
Panel.toggleRefreshPending = nil

-- a slider dragged fast: its picture at most every DRAG_GAP seconds, the last value drawn after
local range = assert(ui:find(function(w) return w.row and w.row.key == "rm.size" and w:IsVisible() end))
local before = rowDraws
ui.time, ui.timers = 200, {}
range.slider:GetScript("OnMouseDown")(range.slider)
range.slider:SetValue(2)
range.slider:SetValue(3)
range.slider:SetValue(4)
assert(rowDraws == before + 1 and lastRowValue == 2, "one draw while the drag runs fast: " .. (rowDraws - before) .. " " .. tostring(lastRowValue))
local timers = ui.timers
ui.timers = {}
for _, timer in ipairs(timers) do timer.callback() end
assert(rowDraws == before + 2 and lastRowValue == 4, "then the last value is drawn")
range.slider:GetScript("OnMouseUp")(range.slider)
assert(ns.db.profile.test.size == 4, "saved on release")

print("PASS: settings panel pictures: a row change draws once, a custom tab draws none")
