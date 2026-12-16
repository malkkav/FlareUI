-- (12-16) Out of a raid, the raid frames' groups are made one a frame after login (five tiles each), not all in one.
local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = false
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
rf:Init()
ui:flushTimers()   -- (the delay after login)
assert(E.FlareUI_Raid and E.FlareUI_RaidTanksHeader and E.FlareUI_RaidGroup1 and not E.FlareUI_RaidGroup2,
    "the frame, the tanks and group 1 first")
assert(not rf.initialized and rf.starting, "not finished: its tiles wait")
ui:flushTimers()
assert(E.FlareUI_RaidGroup2 and not E.FlareUI_RaidGroup3, "one group a frame")
-- a raid forms meanwhile: the rest at once
ui.inRaid = true
ui:flushTimers()
assert(rf.initialized and E.FlareUI_RaidGroup8 and not rf.starting, "a raid: the rest at once, then laid out")
for _ = 1, 6 do ui:flushTimers() end
print("PASS: raid frames made one group a frame out of a raid")
