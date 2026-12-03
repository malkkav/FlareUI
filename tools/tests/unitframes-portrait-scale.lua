-- Run from the repository root: luajit tools/tests/unitframes-portrait-scale.lua
-- FlareUI Style's Portrait Scale (ricmkr 12-02): a smaller ring never covers more of the bars than the full-size one
-- (it sat deeper to meet the bars' corners, and 10 rage read as 0 at 75%); a larger one keeps meeting the corners.
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true,
    units = { player = { enabled = true, width = 220, height = 46, powerHeight = 12, showLevel = true } },
    layouts = { Main = {} }, party = { size = {}, auras = {}, enabled = false }, boss = { enabled = true },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
local UF, Ring = ns.UnitFrames, ns.UFRing
ns.EditPreviewing = function() return false end

Ring.SetStyle("flareui")
local f = UF.CreateSample(env.UIParent, "player")
assert(UF.DrawSample(f, "flareui"))

local function reachAt(scale)
    db.units.player.portraitScale = scale
    return Ring.TextPad(f), Ring.Overhang(f)
end
local full, fullOut = reachAt(100)
local small, smallOut = reachAt(75)
local tiny = reachAt(50)
assert(small <= full and tiny <= full, ("a smaller ring reaches no further into the bars (%d, %d, %d)"):format(full, small, tiny))
assert(smallOut < fullOut, "it still stands out less past the frame's edge")
local big = reachAt(150)
assert(big <= full, "a larger ring meets the corners as before")
db.units.player.portraitScale = nil

print("PASS: Portrait Scale under 100% keeps the ring off the bars' first part")
