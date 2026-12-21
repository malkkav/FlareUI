-- (12-21) In a new character's opening cinematic the raid groups' headers make no tiles yet: linking a group's
-- first tile to the layout then failed ("Invalid reference frame", Flowers!). The link waits for the tile.
local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = true
ui.screenHidden = true
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
rf:Init()
ui:flushTimers()
local holder, group = assert(E.FlareUI_Raid), assert(E.FlareUI_RaidGroup1)
assert(not group[1] and not holder:GetFrameRef("c1"), "no tile yet, no link and no error")
ui.screenHidden = false
ui:flushTimers()
assert(group[1] and holder:GetFrameRef("c1") == group[1], "the first tile is linked once it exists")
assert(group[1].secureWrap and holder:GetFrameRef("g1") == group, "with its group and its watch")
print("PASS: raid groups link their first tile once the cinematic is over")
