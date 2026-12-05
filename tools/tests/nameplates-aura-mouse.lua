-- Run from the repository root: luajit tools/tests/nameplates-aura-mouse.lua
-- (Coli 12-03, Malkkav) A plate's aura icons never show tooltips and never take the mouse, as Blizzard's
-- plates: pointing or clicking through a crowd reaches the plate.
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))(function(env)
    dofile("tools/tests/fixtures/aura-containers.lua")(env)
    env.C_StringUtil = env.C_StringUtil or { CreateNumericRuleFormatter = function() end }
    local Widget = getmetatable(env.UIParent)
    function Widget:SetMouseMotionEnabled(on) self.motion = on end
    function Widget:SetMouseClickEnabled(on) self.clicks = on end
    for _, method in ipairs({ "SetReverse", "SetDrawSwipe", "SetUseCircularEdge", "SetEdgeTexture" }) do
        Widget[method] = function(self, value) self[method .. "Value"] = value end
    end
end)
local E = T.env

local game = T.plate("nameplate1")
T.claim("nameplate1")
local p = assert(T.parts(game), "the plate is claimed")
assert(p.auras and next(p.auras), "the plate has aura rows")
T.NP:Refresh()

local tried = 0
for place, entry in pairs(p.auras) do
    for key, group in pairs(entry.container.groups or {}) do
        local button = E.CreateFrame("Button", nil, E.UIParent)
        button.motion, button.clicks = true, true
        group.opts.initializeFrame(button)
        assert(button.motion == false, place .. " " .. tostring(key) .. ": the icon shows no tooltip")
        assert(button.clicks == false, place .. " " .. tostring(key) .. ": clicks reach the plate")
        tried = tried + 1
    end
end
assert(tried > 0, "at least one aura group was built")
assert(#T.errors == 0, table.concat(T.errors, "\n"))
print("PASS: nameplate aura icons take no mouse and show no tooltips (" .. tried .. " groups)")
