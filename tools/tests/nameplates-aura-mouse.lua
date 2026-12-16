-- Run from the repository root: luajit tools/tests/nameplates-aura-mouse.lua
-- A plate's aura icons never show tooltips and never take the mouse, as Blizzard's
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

-- (12-16) spare plates make their aura rows at their first layout, not at login
local waiting = T.NP.sparesToLayOut
local spareP = waiting and waiting[#waiting]
assert(spareP and spareP.wantsAuras and not spareP.auras, "a spare plate has no aura rows at login")
-- (12-16) nor when it is laid out after login, with no unit yet: a claim makes them
for _ = 1, 60 do
    if #T.NP.sparesToLayOut == 0 then break end
    T.NP.LayOutSpares()
end
assert(spareP.laid and not spareP.auras, "a spare laid out after login still has no aura rows")
-- (12-16, N5) a plate showing up reads its title and quest mark (the tooltip) a frame later, in the plate queue
local titles, quests = 0, 0
local Title, Quest = T.NP.UpdateTitle, T.NP.UpdateQuest
T.NP.UpdateTitle = function(...) titles = titles + 1 return Title(...) end
T.NP.UpdateQuest = function(...) quests = quests + 1 return Quest(...) end
local game = T.plate("nameplate1")
T.claim("nameplate1")
local p = assert(T.parts(game), "the plate is claimed")
assert(titles == 0 and quests == 0, "no tooltip reads as the plate shows up")
assert(T.NP.updateQueue.plates[p], "they wait in the plate queue")
T.NP.updateQueue.driver:RunScript("OnUpdate", 0)
assert(titles == 1 and quests == 1, "and come the next frame")
T.NP.UpdateTitle, T.NP.UpdateQuest = Title, Quest
assert(p.auras and next(p.auras), "the plate has aura rows")
-- (12-16) a new plate's rows come one a frame, debuffs first: each first group makes ten buttons
do
    local built, waiting = 0, 0
    for _, entry in pairs(p.auras) do
        if entry.all then built = built + 1 elseif not entry.used then waiting = waiting + 1 end
    end
    assert(p.auras.debuffs.all and built == 1 and waiting > 0 and p.rowsQueued, "one row in the claim frame, the rest wait")
    for _ = 1, 6 do
        if not p.rowsQueued then break end
        T.NP.RowQueue.at = nil   -- (a new frame)
        T.NP.RowQueue.driver:RunScript("OnUpdate", 0)
    end
    assert(not p.rowsQueued and p.auras.buffs.all and p.auras.cc.all, "then the rest, a frame each")
end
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
