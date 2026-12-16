-- (12-16, 7.3.11 regression) A raid tile made at login gets its unit before its layout (RF.starting). Text
-- written then threw "Font not set", which stopped the raid frames' setup with Blizzard's frames still up
-- (AV, big raids). Now: every text has a font from the start, an unstyled tile waits, and is drawn once laid out.
local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local E = ui.env
ui:installGroupHeaders()
ui.inRaid = true
E.GameFontHighlightSmall, E.GameFontNormalSmall = E.GameFontHighlightSmall or {}, E.GameFontNormalSmall or {}
ui:load("ProfileLayout.lua", ns)
ui:load("Modules/RaidFrames.lua", ns)
local rf = ns.RaidFrames
rf:Init()
ui:flushTimers()   -- (the delay after login: the build)
local tile = assert(E.FlareUI_RaidGroup1 and E.FlareUI_RaidGroup1[1], "group 1's first tile")
for _, key in ipairs({ "Name", "HealthText", "PowerText", "Level" }) do
    local fs = tile[key]
    assert(fs.fontObject or fs.font, key .. " has a font from the start")
end
assert(rf.initialized and not rf.starting, "the setup finished")

-- a tile not laid out yet: its unit events wait, and it is drawn when its layout comes
local fresh = { Name = tile.Name, PowerText = tile.PowerText }
local laid = tile.fuiLaid
tile.fuiLaid = nil
local drawn = 0
local realSetText = tile.PowerText.SetText
tile.PowerText.SetText = function(self, ...) drawn = drawn + 1 return realSetText(self, ...) end
tile.fuiUnit = tile.fuiUnit or "raid1"
local onEvent = tile:GetScript("OnEvent")
if onEvent then onEvent(tile, "UNIT_MAXPOWER", tile.fuiUnit) end
assert(drawn == 0, "an unstyled tile ignores its unit's events")
ns.PartyFrames.Tile.Layout(tile)
assert(tile.fuiLaid, "laid out")
tile.PowerText.SetText = realSetText
assert(fresh.Name == tile.Name and (laid or tile.fuiLaid))
for _ = 1, 6 do ui:flushTimers() end
print("PASS: raid tiles made at login have fonts, wait for their layout, and the setup finishes")
