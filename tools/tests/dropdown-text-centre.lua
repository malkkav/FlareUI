-- Blizzard's WowStyle2 dropdown moves its text on each press and back on release. A release lost to a page redraw left the
-- text off centre, a little more each time, so every such box FlareUI makes turns the move off: through the panel's BoxArrow
-- or by clearing displacedRegions itself, within a few lines of making it.
local files = { "Settings/ColorPicker.lua", "Settings/EditModeLayout.lua", "Settings/Fonts.lua", "Settings/PadNav.lua", "Settings/Panel.lua",
    "Settings/RadialEditor.lua", "Settings/Registry.lua", "Settings/Welcome.lua", "Settings/WhatsNew.lua" }
for line in io.lines("FlareUI.toc") do
    local path = line:gsub("\r", ""):gsub("\\", "/"):match("^(%u[%w_/%-]*%.lua)%s*$")
    if path then files[#files + 1] = path end
end
local seen, boxes = {}, 0
for _, path in ipairs(files) do
    local f = not seen[path] and io.open(path, "rb")
    seen[path] = true
    if f then
        local lines = {}
        for line in (f:read("*a") .. "\n"):gmatch("(.-)\n") do lines[#lines + 1] = line end
        f:close()
        for i, line in ipairs(lines) do
            if line:find('CreateFrame("DropdownButton"', 1, true) and line:find("WowStyle2DropdownTemplate", 1, true) then
                boxes = boxes + 1
                local near = table.concat(lines, "\n", i, math.min(#lines, i + 5))
                assert(near:find("BoxArrow(", 1, true) or near:find("displacedRegions = nil", 1, true), path .. ":" .. i .. " keeps the press nudge")
            end
        end
    end
end
assert(boxes >= 5, "the boxes were found: " .. boxes)
print("PASS: every WowStyle2 dropdown keeps its text centred (" .. boxes .. " boxes)")
