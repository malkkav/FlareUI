-- Run from the repository root: luajit tools/tests/edit-choice-toggles.lua
-- (Malkkav 12-08) A smaller Auras section: switches about what a dropdown answers join that dropdown,
-- under a line after its choices (Sort By, Filter Buffs, Filter Debuffs), and the aura and size
-- sliders are marked half wide for two columns.
local ui, ns = dofile("tools/tests/fixtures/core.lua")()
local LEM = ui.env.LibStub("FlareEditMode")
LEM.SettingType = LEM.SettingType or { Slider = 1, Checkbox = 2, Dropdown = 3, Expander = 4 }
local T = LEM.SettingType
local saved = {}
local function Switch(name, key, hidden)
    return { name = name, kind = T.Checkbox, default = false, hidden = hidden, desc = name .. " text",
        get = function() return saved[key] end, set = function(_, v) saved[key] = v end }
end
local function Choice(name, key, values)
    return { name = name, kind = T.Dropdown, default = values[1].value, values = values, desc = name .. " text",
        get = function() return saved[key] or values[1].value end, set = function(_, v) saved[key] = v end }
end
local timeOnly = function() return saved.sort ~= "time" end
local items = {
    Choice("Sort By", "sort", { { text = "Default", value = "default" }, { text = "Time Left", value = "time" } }),
    Choice("Filter Buffs", "hideBuffs", { { text = "Off", value = "OFF" }, { text = "Permanent", value = "PERMANENT" } }),
    Choice("Filter Debuffs", "hideDebuffs", { { text = "Off", value = "OFF" }, { text = "Permanent", value = "PERMANENT" } }),
    Switch("Reverse Order", "reverse"), Switch("Your Auras First", "mine", timeOnly),
    Switch("Only My Buffs", "myBuffs"), Switch("Weapon Enchants", "enchants"), Switch("Only My Debuffs", "myDebuffs"),
    { name = "Buff Size", kind = T.Slider }, { name = "Debuff Size", kind = T.Slider },
    { name = "Height", kind = T.Slider, canon = "Cast Bar Height" },
}
ns.MergeEditToggles("Auras", items)
local byName = {}
for _, item in ipairs(items) do byName[item.name] = item end
assert(#items == 6 and not byName["Reverse Order"] and not byName["Only My Buffs"] and not byName["Only My Debuffs"],
    "the switches joined their dropdowns: " .. #items)
local sort = assert(byName["Sort By"])
assert(sort.choiceMerge and sort.search:find("Reverse Order") and sort.desc:find("%* Reverse Order: Reverse Order text"))

-- the menu: the choices, a line, then the switches shown
local function Menu(row)
    local list = {}
    local menu = setmetatable({}, { __index = function() return function() end end })
    function menu:CreateRadio(text, isOn, pick) list[#list + 1] = { text = text, on = isOn, pick = pick } end
    function menu:CreateCheckbox(text, isOn, pick) list[#list + 1] = { text = text, on = isOn, pick = pick, tick = true } end
    local divider = ns.MenuDivider
    ns.MenuDivider = function() list[#list + 1] = { line = true } end
    local owner = { OverrideText = function(self, text) self.text = text end, GetParent = function() return nil end }
    row.generator(owner, menu)
    ns.MenuDivider = divider
    return list, owner
end
local list, owner = Menu(sort)
assert(#list == 4 and list[3].line and list[4].text == "Reverse Order", "Your Auras First hides with Default")
assert(owner.text == "Default", "the box reads the choice: " .. tostring(owner.text))
list[2].pick()
assert(saved.sort == "time", "a choice sets the dropdown's own value")
list = Menu(sort)
assert(#list == 5 and list[5].text == "Your Auras First", "Time Left shows Your Auras First")
list[4].pick()
assert(saved.reverse == true and list[4].on(), "a tick flips its switch")
assert(sort.get() == "Time Left, Reverse Order", "the box: choice, then the ticked switches: " .. sort.get())
local buffs = Menu(byName["Filter Buffs"])
assert(buffs[4].text == "Only My Buffs" and buffs[5].text == "Weapon Enchants")
local debuffs = Menu(byName["Filter Debuffs"])
assert(debuffs[4].text == "Only My Debuffs" and #debuffs == 4)
-- Edit Mode's Reset: the choice and every switch back to their defaults
sort.set(nil, nil, true)
assert(saved.sort == "default" and saved.reverse == false and saved.mine == false)
sort.set(nil, "anything")
assert(saved.sort == "default", "only a reset writes through the merged row")
-- outside Auras nothing merges
local other = { Choice("Sort By", "x", { { text = "A", value = "a" } }), Switch("Reverse Order", "y") }
ns.MergeEditToggles("Look", other)
assert(#other == 2)

-- half sliders: the pairs, never a canon row (the cast bar's Height)
ns.MarkHalfSliders(items)
assert(byName["Buff Size"].half and byName["Debuff Size"].half and not byName["Height"].half)
-- (Malkkav 12-08) Look's colour and glow switches: one Colours & Glows dropdown; Flip Portrait stays a switch
local look = { Switch("Flip Portrait", "flip"), Switch("Class Colours", "cc"), Switch("Threat Glow", "tg"), Switch("Class Colour Name Box", "nb") }
ns.MergeEditToggles("Look", look)
assert(#look == 2 and look[1].name == "Flip Portrait" and look[2].name == "Colours & Glows", "one dropdown: " .. #look)
local texts = {}
for _, v in ipairs(look[2].values()) do texts[#texts + 1] = v.text end
assert(table.concat(texts, ",") == "Class Colours,Class Colour Name Box,Threat Glow", table.concat(texts, ","))
print("PASS: Edit Mode switches join their dropdowns in Auras and Look; aura and size sliders marked half")
