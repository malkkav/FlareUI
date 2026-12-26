local _, ns = ...
local S = ns.Settings

--------------------------------------------------
-- DATA BAR
-- Settings for Modules/DataBar.lua. Size, place and fading are in its Edit Mode dialog.
--------------------------------------------------
local function Refresh()
    if ns.DataBar and ns.DataBar.Refresh then ns.DataBar:Refresh() end
end

S:Module{
    key = "db", group = "interface", order = 25, enabled = "databar.enabled",
    tabs = { { key = "settings" }, { key = "fonts" } },
    editMode = function() return _G.FlareUI_DataBar end,
}

S:Row{ key = "db.border", kind = "choice", path = "databar.borderTexture", choices = S.BorderChoices, apply = Refresh }
S:Row{ key = "db.opacity", kind = "range", path = "databar.opacity", choices = S:OpacityChoices(), apply = Refresh }

-- one dropdown per section; the module keeps the order the items were ticked in, and each item in one section
local items = ns.DataBar and ns.DataBar.ITEMS or {}
local SPEC = { exclusive = { "none" }, tokens = items, empty = "none" }
local CHOICES = { "none", { divider = true } }
for _, item in ipairs(items) do CHOICES[#CHOICES + 1] = item end
for _, side in ipairs({ "Left", "Center", "Right" }) do
    local field = side:lower()
    local path = "databar." .. field
    S:Row{ key = "db." .. field, kind = "dropdown", toggles = SPEC, choices = CHOICES, apply = Refresh,
        get = function() return S:GetPath(path) or "none" end,
        set = function(value) ns.DataBar.SetItems(field, value, value == S:DefaultPath(path)) end,
        -- each tick's place beside it, and the box in that order
        place = function(item) return ns.DataBar.PlaceOf(field, item) end,
        boxText = function()
            local names = {}
            for i, item in ipairs(ns.DataBar.Items(field)) do names[i] = ns.DataBar.ItemName(item) end
            return #names > 0 and table.concat(names, ", ") or ns.L["None"]
        end,
        resetValue = function() return S:DefaultPath(path) end }
end

-- the window steps aside for a Done button while the items are dragged on the bar (DataBar.lua DB.StartReorder)
S:Row{ key = "db.reorder", kind = "button", center = true,
    apply = function() if ns.DataBar and ns.DataBar.StartReorder then ns.DataBar.StartReorder() end end }

-- greyed until the clock is in the Centre section
S:Row{ key = "db.centerClock", path = "databar.centerClock", apply = Refresh,
    disabled = function() return not (ns.DataBar and ns.DataBar.PlaceOf("center", "clock")) end }
S:Row{ key = "db.progress", half = true, path = "databar.progress", apply = Refresh }
-- greyed until the zone and the clock are both on the bar, and on the round map (Blizzard's own, left as it is)
S:Row{ key = "db.hideMinimapBar", half = true, path = "databar.hideMinimapBar", apply = Refresh,
    disabled = function() return not (ns.DataBar and ns.DataBar.CanHideMinimapBar()) end }

S:FontRows{ module = "db", tab = "fonts", section = "db.fonts", apply = Refresh, fonts = {
    { key = "text", path = "databar.font" },
    { key = "clock", path = "databar.clockFont" },
} }
