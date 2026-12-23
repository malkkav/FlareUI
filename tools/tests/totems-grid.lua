local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
env.canaccessvalue = env.canaccessvalue or function() return true end
local db = {
    enabled = true, units = { player = { enabled = true } },
    totems = { size = 110, perRow = 2, swipe = "border", timer = "below" },
}
local ns = {
    BORDER_COLOR = { r = 0.65, g = 0.49, b = 0.27, a = 1 },   -- (Core.lua)
    modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { unitframes = db } },
    LayoutHome = function(layouts, name) layouts[name] = layouts[name] or {}; return layouts[name] end,
    EditPreviewing = function() return ui.editing and not ui.combat end,
    OnEditFight = function(callback) ui.editFight = callback end,
    EditSection = function(section, rows) assert(section == "Frame"); return rows end,
    UnitFrames = { Font = function() return { face = "Timer", size = 0, flags = "NONE" } end },
    SetFont = function(widget, ...) widget:SetFont(...) end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    ApplyShadow = function() end,
    -- (Core.lua's, unit style: bare seconds, m and h)
    FormatAuraTime = function(seconds, kind)
        assert(kind == "unit")
        if seconds >= 3600 then return math.ceil(seconds / 3600) .. "h" end
        if seconds >= 60 then return math.ceil(seconds / 60) .. "m" end
        return tostring(seconds)
    end,
}
local edit = { SettingType = { Slider = 1 } }
function edit:GetActiveLayoutName() return "Modern" end
function edit:Defer() return false end
function edit:IsInEditMode() return ui.editing end
function edit:AddFrame(holder, moved) holder.moved = moved end
function edit:AddFrameSettings(holder, rows)
    if type(rows) == "function" then rows = rows(holder) end -- builders, as the library builds them
    holder.settings = rows
end
function edit:RegisterCallback(event, callback) self[event] = callback end
env.LibStub = function(name) assert(name == "FlareEditMode"); return edit end
local Widget = getmetatable(env.UIParent)
function Widget:SetUseCircularEdge(value) self.circular = value end
function Widget:SetDrawSwipe(value) self.drawSwipe = value end
function Widget:SetDrawEdge(value) self.drawEdge = value end
function Widget:SetSwipeTexture(value) self.swipeTexture = value end
function Widget:SetEdgeTexture(value) self.edgeTexture = value end
function Widget:SetReverse(value) self.reverse = value end
Widget.RemoveMaskTexture = Widget.RemoveMaskTexture or function() end

local parent = env.CreateFrame("Frame", "PlayerFrame", env.UIParent)
local gameTotems = env.CreateFrame("Frame", "TotemFrame", parent)
function gameTotems:Layout() end
local all = {}
for i, layoutIndex in ipairs({ 3, 1, 2, 4 }) do
    local button = env.CreateFrame("Button", nil, gameTotems)
    button.Icon, button.Border = button:CreateTexture(), button:CreateTexture()
    button.Icon.Cooldown = env.CreateFrame("Cooldown", nil, button)
    button.Duration = button:CreateFontString()
    button.layoutIndex = layoutIndex
    -- Blizzard's TotemButtonMixin: its timer text each frame, and a new script on every new totem
    function button:OnUpdate() self.Duration:SetText(math.ceil(env.GetTotemTimeLeft(self.slot)) .. " s") end
    function button:Update() self:SetScript("OnUpdate", self.OnUpdate) end
    all[i] = button
end
all[1]:SetScript("OnUpdate", all[1].OnUpdate)   -- (a totem already down when FlareUI hooks it)
gameTotems.totemPool = { EnumerateActive = function()
    local index = 0
    return function() index = index + 1; return all[index] end
end }
all[4]:Hide()

ui:load("Modules/Totems.lua", ns)
db.units.player.enabled = false
assert(not ns.Totems:ShouldLoad())
db.units.player.enabled = true
assert(ns.Totems:ShouldLoad())
ns.Totems:Init()
local holder = env.FlareUI_Totems
assert(holder and gameTotems:GetParent() == holder and gameTotems:GetScale() == 1.1)
assert(select(4, all[2]:GetPoint()) == 0 and select(4, all[3]:GetPoint()) == 31)
assert(select(5, all[1]:GetPoint()) == -42 and all[4]:GetNumPoints() == 0)
local cooldown, duration = all[1].Icon.Cooldown, all[1].Duration
assert(select(2, cooldown:GetPoint()) == all[1].Border and cooldown:GetWidth() == 30)
assert(cooldown.drawSwipe and not cooldown.drawEdge and duration:GetParent() == all[1].FlareUI_TextLayer)
local font, size, flags = duration:GetFont()
assert(font == "Fonts/Timer" and size == 10 and flags == "")
-- the timer as the unit frames' and nameplates': no "s", only m and h
do
    local left = 29.2
    env.GetTotemTimeLeft = function(slot) assert(slot == 1 or slot == 2); return left end
    all[1].slot = 1
    all[1]:RunScript("OnUpdate", 0)
    assert(duration:GetText() == "30", "bare seconds: " .. tostring(duration:GetText()))
    left = 150
    all[1]:RunScript("OnUpdate", 0)
    assert(duration:GetText() == "3m")
    -- the next totem: Blizzard sets the script afresh, which dropped a HookScript
    left = 6
    all[1]:Update()
    all[1]:RunScript("OnUpdate", 0)
    assert(duration:GetText() == "6", "still bare after a new totem: " .. tostring(duration:GetText()))
    all[2].slot = 2
    all[2]:Update()   -- (a button first used after FlareUI hooked it)
    all[2]:RunScript("OnUpdate", 0)
    assert(all[2].Duration:GetText() == "6")
    -- formatted once per second, still set on every frame over Blizzard's text
    local formats, format = 0, ns.FormatAuraTime
    ns.FormatAuraTime = function(...) formats = formats + 1; return format(...) end
    left = 4.5
    all[1]:RunScript("OnUpdate", 0)
    left = 4.2
    all[1]:RunScript("OnUpdate", 0)
    assert(formats == 1 and duration:GetText() == "5", "one format for the same second")
    ns.FormatAuraTime = format
    -- in a fight the time is secret: the client's formatter writes it, still with no "s"
    local access = env.canaccessvalue
    env.canaccessvalue = function(v) return v ~= "SECRET" end
    env.GetTotemTimeLeft = function() return "SECRET" end
    -- the client's route: the totem's duration object through a text binding with the unit formatter
    local unitFormatter, totemDuration = {}, {}
    ns.AuraTimerFormatter = function(kind) assert(kind == "unit"); return unitFormatter end
    env.GetTotemDuration = function(slot) assert(slot == 1); return totemDuration end
    local bindings = 0
    env.C_DurationUtil = { CreateDurationTextBinding = function()
        bindings = bindings + 1
        local b = {}
        function b:SetFormatter(f) assert(f == unitFormatter); self.formatter = f end
        function b:SetEnabled(on) self.enabled = on end
        function b:SetDuration(d) assert(d == totemDuration); self.duration = d end
        function b:GetFormattedText() assert(self.formatter and self.duration); return "7" end
        return b
    end }
    ns.FormatSecretTime = function() error("the binding comes first") end
    duration:SetText("7 s")   -- (as Blizzard's OnUpdate writes it)
    ns.Totems.UnitTimer(all[1])
    assert(duration:GetText() == "7", "secret time: " .. tostring(duration:GetText()))
    assert(all[1].FlareUI_TimeBinding.enabled == false, "the binding never writes on its own: set after Blizzard's write")
    ns.Totems.UnitTimer(all[1])
    assert(bindings == 1, "one binding per button")
    -- a client without the binding: the formatter on the hidden number, as before
    env.C_DurationUtil, all[2].FlareUI_TimeBinding = nil, nil
    ns.FormatSecretTime = function(v, kind) assert(v == "SECRET" and kind == "unit"); return "8" end
    all[2].Duration:SetText("8 s")
    env.GetTotemDuration = function() return totemDuration end
    ns.Totems.UnitTimer(all[2])
    assert(all[2].Duration:GetText() == "8", "fallback: " .. tostring(all[2].Duration:GetText()))
    env.canaccessvalue, ns.FormatSecretTime, ns.AuraTimerFormatter = access, nil, nil
    env.GetTotemTimeLeft, env.GetTotemDuration = nil, nil
end
gameTotems:SetParent(parent)
gameTotems:SetPoint("BOTTOM", parent, "BOTTOM", 10, 20)
assert(gameTotems:GetParent() == holder and gameTotems:GetPoint() == "TOPLEFT")

assert(holder.settings[2].name == "Growth" and holder.settings[2].get() == "FORWARD")
holder.settings[3].set(nil, 3)
db.totems.timer, db.totems.swipe = "middle", "icon"
gameTotems:Layout()
assert(select(4, all[1]:GetPoint()) == 62 and select(5, all[1]:GetPoint()) == 0)
assert(cooldown:GetWidth() == 22 and select(2, cooldown:GetPoint()) == all[1] and cooldown.drawEdge)
assert(duration:GetPoint() == "CENTER")
db.totems.timer, db.totems.swipe = "none", "none"
ns.Totems.ApplyLayout()
-- (the layer is hidden: Blizzard colours the text every frame, which shows the text itself again)
duration:SetAlpha(1)
assert(duration:GetEffectiveAlpha() == 0 and not cooldown.drawSwipe)
-- timer None: its time is not formatted or written each frame; switched on again, it is
do
    local asked = 0
    env.GetTotemTimeLeft = function() asked = asked + 1; return 9 end
    all[1].slot = 1
    ns.Totems.UnitTimer(all[1])
    assert(asked == 0, "timer None: no work")
    db.totems.timer = "middle"
    ns.Totems.ApplyLayout()
    ns.Totems.UnitTimer(all[1])
    assert(asked == 1 and duration:GetText() == "9")
    db.totems.timer, env.GetTotemTimeLeft = "none", nil
    ns.Totems.ApplyLayout()
end
assert(holder.preview == nil, "no Edit Mode samples are made until Edit Mode first shows them")
ns.Totems.SetFaded(true)
assert(not all[1]:IsMouseEnabled())
ns.Totems.SetFaded(false)
assert(all[1]:IsMouseEnabled())

-- Aura Icon Shape: Square swaps the round mask and the ring for the square border, and back
do
    local button = all[1]
    local frame = env.CreateFrame("Frame", nil, button)
    frame.Cooldown = cooldown
    frame.Texture, frame.TextureMask = frame:CreateTexture(), frame:CreateMaskTexture()
    local masks = { [frame.TextureMask] = true }
    function frame.Texture:AddMaskTexture(m) masks[m] = true end
    function frame.Texture:RemoveMaskTexture(m) masks[m] = nil end
    local old = button.Icon
    button.Icon = frame
    frame:SetSize(22, 22)
    ns.Totems.ApplyLayout()
    assert(not button.FlareUI_Square and masks[frame.TextureMask], "Round to start: Blizzard's button untouched")
    db.totems.shape, db.totems.swipe, db.totems.timer = "square", "both", "bottom"
    ns.Totems.ApplyLayout()
    local p = button.FlareUI_Square
    assert(p.border:IsShown() and button.Border:GetAlpha() == 0 and masks[p.mask] and not masks[frame.TextureMask])
    assert(p.border:GetTexture():find("IconBorder", 1, true) and frame:GetWidth() > 22 and frame:GetWidth() < p.border:GetWidth())
    assert(cooldown:GetWidth() == p.border:GetWidth() and cooldown.circular == false and cooldown.swipeTexture:find("IconMask", 1, true))
    assert(select(2, duration:GetPoint()) == p.border)
    db.totems.swipe = "icon"
    ns.Totems.ApplyLayout()
    assert(cooldown:GetWidth() == frame:GetWidth() and cooldown.drawEdge)
    db.totems.swipe = "border"
    ns.Totems.ApplyLayout()
    assert(cooldown.swipeTexture:find("BorderThick", 1, true) and not cooldown.drawEdge and cooldown.drawSwipe)
    db.totems.swipe = "none"
    ns.Totems.ApplyLayout()
    assert(not cooldown.drawSwipe and not cooldown.drawEdge)
    db.totems.shape, db.totems.swipe = nil, "both"
    ns.Totems.ApplyLayout()
    assert(not p.border:IsShown() and button.Border:GetAlpha() == 1 and masks[frame.TextureMask] and not masks[p.mask])
    assert(frame:GetWidth() == 22 and cooldown.circular == true)
    button.Icon = old
    db.totems.swipe, db.totems.timer = "none", "none"
    ns.Totems.ApplyLayout()
end

-- Growth: Right (default), Left, Down, Up. Totems in layout order: all[2], all[3], all[1].
-- Left and Up start at the far edge of the full grid; Down and Up make columns.
do
    local function at(b) return select(4, b:GetPoint()), select(5, b:GetPoint()) end
    local function check(grow, perRow, expect)
        holder.settings[2].set(nil, grow)
        holder.settings[3].set(nil, perRow)
        for i, b in ipairs({ all[2], all[3], all[1] }) do
            local x, y = at(b)
            assert(x == expect[i][1] and y == expect[i][2],
                grow .. " totem " .. i .. ": " .. tostring(x) .. ", " .. tostring(y))
        end
    end
    -- (timer none: rows close up to the columns' 31)
    check("FORWARD", 2, { { 0, 0 }, { 31, 0 }, { 0, -31 } })
    check("BACK", 2, { { 31, 0 }, { 0, 0 }, { 31, -31 } })
    check("DOWN", 2, { { 0, 0 }, { 0, -31 }, { 31, 0 } })
    check("UP", 2, { { 0, -31 }, { 0, 0 }, { 31, -31 } })
    -- one column of four: the holder turns tall
    check("DOWN", 4, { { 0, 0 }, { 0, -31 }, { 0, -62 } })
    assert(math.abs(holder:GetWidth() - 37 * 1.1) < 1e-6 and math.abs(holder:GetHeight() - 130 * 1.1) < 1e-6)
    check("UP", 4, { { 0, -93 }, { 0, -62 }, { 0, -31 } })
    db.totems.grow = "nonsense"
    ns.Totems.ApplyLayout()
    assert(select(4, all[3]:GetPoint()) == 31, "an unknown value reads as Right")
    db.totems.grow, db.totems.perRow = nil, 3
    ns.Totems.ApplyLayout()
end

-- the last layout was at time 100; Edit Mode first opens at 130: the samples made now are laid out
-- in the grid and their swipes run from that layout, as samples made at login would
assert(holder.preview == nil)
ui.time = 130
ui.editing = true
edit.enter()
assert(holder.preview:IsShown() and #holder.preview.buttons == 4 and gameTotems:GetAlpha() == 0)
assert(not all[1]:IsMouseEnabled() and holder.preview.buttons[3].Duration:GetText() == "5m")
assert(holder.preview:GetScale() == 1.1, "samples at the Scale")
assert(select(4, holder.preview.buttons[2]:GetPoint()) == 31 and select(5, holder.preview.buttons[4]:GetPoint()) == -31,
    "samples in the grid (3 per row)")
assert(holder.preview.buttons[1].Cooldown.cooldown[1] == 100 - 12, "sample swipe from the last layout")
-- a setting changed with the samples made: they follow at once, their swipes from this layout
holder.settings[2].set(nil, "UP")
holder.settings[3].set(nil, 4)
assert(select(5, holder.preview.buttons[1]:GetPoint()) == -93, "the samples follow the grid")
assert(holder.preview.buttons[1].Cooldown.cooldown[1] == 130 - 12)
holder.settings[2].set(nil, "FORWARD")
holder.settings[3].set(nil, 3)
-- left and entered again: the same samples, not new ones
local samples = holder.preview
ui.editing = false
edit.exit()
assert(not samples:IsShown() and gameTotems:GetAlpha() == 1)
ui.editing = true
edit.enter()
assert(holder.preview == samples and samples:IsShown())
ui.combat = true
ui.editFight()
assert(not holder.preview:IsShown() and gameTotems:GetAlpha() == 1 and all[1]:IsMouseEnabled())
ui.editing, ui.combat = false, false
edit.exit()
holder.moved(holder, "Modern", "RIGHT", -11.5, 14.7)
edit.layout("Modern")
assert(holder:GetPoint() == "RIGHT" and select(5, holder:GetPoint()) == 15)
print("PASS: totems keep Blizzard's buttons, layout and clicks in sync with their settings and preview")
