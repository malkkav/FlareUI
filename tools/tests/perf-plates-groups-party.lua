-- Party tiles: a cast event goes to the cast bar by a set lookup; other unit events don't.
local ui, ns = dofile("tools/tests/fixtures/party-world.lua")
local env = ui.env
local party = ns.db.profile.unitframes.party
party.showSolo = true
party.classic.castbar = true
local pf = ns.PartyFrames
pf:Init()
assert(pf.initialized)
local tile = env.FlareUI_Party1
assert(tile.Cast and tile:IsVisible(), "a shown member tile with a cast bar")
local K = ns.UnitFrames.Kit
local casts = {}
local update = K.UpdateCastBar
K.UpdateCastBar = function(bar, enabled, event, ...)
    casts[#casts + 1] = event
    return update(bar, enabled, event, ...)
end
for _, event in ipairs(K.CAST_EVENTS) do
    assert(pf.IS_CAST[event], event .. " in the set")
    tile:RunScript("OnEvent", event, "party1")
end
assert(#casts == #K.CAST_EVENTS and casts[1] == K.CAST_EVENTS[1], "every registered cast event reaches the cast bar")
for _, event in ipairs({ "UNIT_FLAGS", "UNIT_FACTION", "UNIT_CONNECTION", "UNIT_HEALTH" }) do
    tile:RunScript("OnEvent", event, "party1")
end
assert(#casts == #K.CAST_EVENTS, "other unit events never reach the cast bar")
K.UpdateCastBar = update
print("PASS: party tile cast events by set lookup")
