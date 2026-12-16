-- (12-16) Out of a raid at login the raid frames are built a moment later, out of a fight, or at once when a raid
-- forms first; in a raid at login, at once (raid-frame-lifecycle.lua).
local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = false
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
assert(rf:ShouldLoad())
rf:Init()
assert(not rf.initialized and rf.buildQueued and not E.FlareUI_Raid, "solo at login: not in the login frame")
rf:Init()
assert(not rf.initialized, "asked again: still once")
-- a raid forms first: built at once
ui.inRaid = true
ui:emit("GROUP_ROSTER_UPDATE")
assert(rf.initialized and E.FlareUI_Raid and not rf.buildWaiter, "a raid formed: built now")
-- the timer that follows changes nothing
ui:flushTimers()
assert(rf.initialized)
print("PASS: raid frames wait out of a raid at login, build when one forms")
