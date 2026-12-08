local UI = dofile("tools/tests/fixtures/settings-ui.lua")
local ui = UI.new()
local E = ui.env
local parent = E.UIParent
local Widget = getmetatable(parent)
function Widget:AddMaskTexture(mask)
    self.masks = self.masks or {}
    self.masks[mask] = true
end
function Widget:RemoveMaskTexture(mask) self.masks[mask] = nil end

local focus = E.CreateFrame("Frame", "FlareUI_UF_Focus", parent)
local health = E.CreateFrame("StatusBar", nil, focus)
focus.Health = health
health:SetReverseFill(true)
E.UnitExists = function(unit) return unit == "focus" end
E.canaccessvalue = function() return true end
E.LibStub = function() return {} end
E.DoesItDieAdvancedDB = { customFocusHealthBar = "FlareUI_UF_Focus.Health", focusMode = "markerIcon" }

local function makeMarker(anchor, count, host)
    host = host or E.CreateFrame("Frame", nil, parent)
    local marker = E.CreateFrame("StatusBar", nil, host)
    marker:SetStatusBarTexture("white")
    marker:SetAllPoints(anchor)
    local icon = E.CreateFrame("Frame", nil, host)
    local kill = E.CreateFrame("StatusBar", nil, icon)
    icon:SetPoint("RIGHT", anchor, "LEFT", -4, 0)
    local previous = marker
    local segments = {}
    for i = 1, count do
        local bar = E.CreateFrame("StatusBar", nil, marker)
        bar:SetStatusBarTexture("white")
        bar:SetAllPoints(marker)
        local fill = bar:GetStatusBarTexture()
        local clip = E.CreateFrame("Frame", nil, marker)
        clip:SetPoint("TOPLEFT", previous, i == 1 and "TOPLEFT" or "TOPRIGHT")
        clip:SetPoint("BOTTOMRIGHT", fill, "BOTTOMRIGHT")
        local texture = clip:CreateTexture()
        texture:SetAllPoints(marker)
        segments[i] = { bar = bar, clip = clip, fill = fill, texture = texture }
        previous = fill
    end
    return marker, icon, kill, segments
end

local otherHealth = E.CreateFrame("StatusBar", nil, E.CreateFrame("Frame", "OtherFocus", parent))
local unrelated = makeMarker(health, 1)
local other = makeMarker(otherHealth, 4)
local nativeHost = E.CreateFrame("Frame", nil, parent)

local ns = {}
ui:load("Modules/UnitFramesDoesItDie.lua", ns)
ns.UFDoesItDie:AttachAdvanced()
local function advance()
    for _, frame in ipairs(ui.widgets) do frame:RunScript("OnUpdate", 0.5) end
end
advance()

-- Advanced builds the widget when its first DoT becomes available, after FlareUI is initialized.
local marker, icon, kill, segments = makeMarker(health, 4, nativeHost)
advance()

local function assertMirrored()
    assert(marker:GetReverseFill(), "Advanced's marker follows the mirrored focus health bar")
    local previous = marker
    for i, segment in ipairs(segments) do
        assert(segment.bar:GetReverseFill(), "each cumulative damage bar also fills from the right")
        local texture = segment.texture
        local mask = assert(texture.masks and next(texture.masks), "the per-DoT fill is clipped by its mask")
        assert(texture:GetParent() == marker and texture.allPoints == marker, "the tiled fill keeps the marker's full span")
        local point, anchor, corner = mask:GetPoint(1)
        assert(point == "TOPRIGHT" and anchor == previous and corner == (i == 1 and "TOPRIGHT" or "TOPLEFT"))
        point, anchor, corner = mask:GetPoint(2)
        assert(point == "BOTTOMLEFT" and anchor == segment.fill and corner == "BOTTOMLEFT")
        assert(select(2, segment.clip:GetPoint(2)) == segment.fill, "the native clip's frame anchors stay intact")
        previous = segment.fill
    end
    assert(not kill:GetReverseFill(), "the kill icon retains its clipping direction")
end

local function assertUnmirrored()
    assert(not marker:GetReverseFill())
    for _, segment in ipairs(segments) do
        assert(not segment.bar:GetReverseFill() and segment.texture:GetParent() == segment.clip)
        assert(not next(segment.texture.masks), "the native clips resume drawing the original textures")
    end
end

assertMirrored()
assert(not unrelated:GetReverseFill() and not other:GetReverseFill(), "only the native widget on FlareUI's focus is mirrored")
health:SetReverseFill(false)
assertUnmirrored()
ui.combat = true
segments[2].texture.AddMaskTexture = function() error("mask operation unavailable") end
health:SetReverseFill(true)
assertUnmirrored()
segments[2].texture.AddMaskTexture = nil
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assertMirrored()

marker:SetAllPoints(otherHealth)
icon:SetPoint("RIGHT", otherHealth, "LEFT", -4, 0)
assertUnmirrored()
marker:SetAllPoints(health)
icon:SetPoint("RIGHT", health, "LEFT", -4, 0)
assertMirrored()
assert(E.DoesItDieAdvancedDB.customFocusHealthBar == "FlareUI_UF_Focus.Health", "the explicit path is preserved")

print("PASS: Advanced focus and per-DoT edges follow mirror changes and restore on reattachment")
