-- Run from the repository root: luajit tools/tests/text-scale-fonts.lua
-- Text Scale (Quality of Life): every game font grows by the scale, but FlareUI's own and Blizzard's combat text
-- fonts, which Blizzard draws at a set height (scaled, their letters spread apart: Pat 12-02).
local ui, ns = dofile("tools/tests/fixtures/core.lua")()
local env = ui.env
local function font(name, size)
    local f = env.CreateFont(name)
    f:SetFont("Fonts/FRIZQT__.TTF", size, "")
    return f
end
local plain, world, combat, ours = font("GameFontNormal", 12), font("SystemFont_World", 64),
    font("CombatTextFont", 64), font("FlareUI_Title", 14)
env.GetFonts = function() return { "GameFontNormal", "SystemFont_World", "CombatTextFont", "FlareUI_Title" } end
ns.ScaleGameFonts(1.5)
local function size(f) return select(2, f:GetFont()) end
assert(size(plain) == 18, "a game font grows: " .. tostring(size(plain)))
assert(size(world) == 64 and size(combat) == 64, "the combat text fonts keep their size")
assert(size(ours) == 14, "FlareUI's own keep theirs")
print("PASS: Text Scale grows game fonts, not FlareUI's or the combat text's")
