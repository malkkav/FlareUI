-- Run from the repository root: luajit tools/tests/cast-interrupt-shake.lua
-- (ipulse 12-02) Your own cast bar shakes when its cast is interrupted or fails, as Blizzard's player cast
-- bar does: Blizzard's steps, only while the game's UI Shake is above 0. Only the standalone Player Cast Bar.
local db = {
    styleStart = true, frameFontsSeeded = true, castTimeSeeded = true,
    units = { player = { enabled = true } }, layouts = { Modern = {} },
    party = { size = {}, auras = {}, enabled = false }, boss = { enabled = false },
}
local ui, ns = dofile("tools/tests/fixtures/unitframes-ui.lua")(db)
local env = ui.env
local UF = ns.UnitFrames
env.C_Timer = env.C_Timer or {}
env.C_Timer.NewTimer = function() return { Cancel = function() end } end
local shake = "1"
env.GetCVar = function(name) if name == "ShakeStrengthUI" then return shake end end

local function region()
    local r = { shown = true }
    function r:Show() self.shown = true end
    function r:Hide() self.shown = false end
    function r:SetShown(v) self.shown = v and true or false end
    function r:IsShown() return self.shown end
    function r:SetAlpha() end
    function r:SetText(t) self.text = t end
    function r:SetFormattedText(f, ...) self.text = f:format(...) end
    function r:SetTexture() end
    function r:SetVertexColor() end
    function r:SetAllPoints() end
    function r:GetTexture() return "bar" end
    return r
end
local function newCast(unit, standalone)
    local cast = region()
    cast.unit, cast.standalone = unit, standalone
    cast.Text, cast.Time, cast.fill = region(), region(), region()
    function cast:CreateTexture() return region() end
    function cast:GetStatusBarTexture() return self.fill end
    function cast:CreateAnimationGroup()
        local g = { plays = 0, steps = {} }
        function g:CreateAnimation(kind)
            local a = { kind = kind }
            function a:SetOrder(n) self.order = n end
            function a:SetDuration(d) self.duration = d end
            function a:SetStartDelay(d) self.delay = d end
            function a:SetOffset(x, y) self.x, self.y = x, y end
            self.steps[#self.steps + 1] = a
            return a
        end
        function g:Play() self.plays = self.plays + 1 end
        function g:Stop() end
        return g
    end
    return cast
end

-- interrupted: Blizzard's shake, a pause then four jumps that end where they started
local cast = newCast("player", true)
UF.FlashInterrupted(cast, nil)
local anim = assert(cast.fuiShake, "your own interrupted cast bar shakes")
assert(anim.plays == 1 and #anim.steps == 5)
assert(anim.steps[1].duration == 0.1 and anim.steps[1].x == 0 and anim.steps[1].y == 0)
local x, y = 0, 0
for i = 2, 5 do
    local s = anim.steps[i]
    assert(s.kind == "Translation" and s.order == i and s.delay == 0.05 and s.duration == 0)
    x, y = x + s.x, y + s.y
end
assert(x == 0 and y == 0, "it ends where it started")

-- failed: it shakes too, on the same animation
UF.FlashInterrupted(cast, nil, true)
assert(anim.plays == 2 and cast.fuiShake == anim, "a failed cast shakes it again")

-- the cast bar on the player frame stays still, as Blizzard's does
local attached = newCast("player")
UF.FlashInterrupted(attached, nil)
assert(attached.fuiShake == nil, "the player frame's own cast bar stays still")
-- anyone else's bar never shakes
for _, unit in ipairs({ "target", "focus", "pet", "party1", "nameplate1" }) do
    local other = newCast(unit)
    UF.FlashInterrupted(other, nil)
    assert(other.fuiShake == nil, unit .. "'s cast bar stays still")
end

-- UI Shake at 0 (Accessibility): no shake
shake = "0"
local still = newCast("player", true)
UF.FlashInterrupted(still, nil)
assert(still.fuiShake == nil, "UI Shake off: the bar stays still")

print("PASS: the standalone Player Cast Bar shakes on an interrupt or a failed cast, as Blizzard's does")
