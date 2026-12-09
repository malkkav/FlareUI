-- Run from the repository root: luajit tools/tests/perf-settings.lua
-- Performance of the settings area, each with the same result as before:
-- 1. Edit Mode snapping (runs every frame while a frame is dragged) makes no lists of its own, and picks
--    the same snap as the list-building way did, over many random layouts.
-- 2. A frame's Edit Mode settings can be given as a builder that runs once, on first use.
-- 3. Pick Your Colours (Resource Bars) works out the palette once per repaint, not once per row.

--------------------------------------------------
-- 1. SNAPPING
--------------------------------------------------
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:GetRect() return self:GetLeft(), self:GetBottom(), self:GetWidth(), self:GetHeight() end
env.EventRegistry = { RegisterFrameEventAndCallback = function() end, RegisterCallback = function() end }
local snapOn = true
env.EditModeManagerFrame = env.CreateFrame("Frame")
function env.EditModeManagerFrame:IsSnapEnabled() return snapOn end
env.EditModeManagerFrame.SelectSystem = function() end
env.EditModeManagerFrame.ShowNewLayoutDialog = function() end
env.Enum = { EditModeSettingDisplayType = { Dropdown = 0, Checkbox = 1, Slider = 2 } }
env.CopyTable = function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
env.EditModeSystemSettingsDialog = env.CreateFrame("Frame")
local grid = { vertical = {}, horizontal = {} }
env.EditModeMagnetismManager = { magneticFrames = {}, magneticGridLines = grid }
env.UIParent.left, env.UIParent.top, env.UIParent.width, env.UIParent.height = 0, 1080, 1920, 1080

local lib = {}
ui:load("Libs/FlareEditMode/FlareEditMode.lua", { FlareEditMode = lib })
local I = lib.internal
local UIParent = env.UIParent

-- the way snapping was worked out before: a list of targets, sources and other frames, made each call
local Old = {}
do
    local RANGE = 8
    local function sides(frame)
        local left, bottom, width, height = frame:GetRect()
        if not left then return end
        local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
        left, bottom, width, height = left * scale, bottom * scale, width * scale, height * scale
        return left, left + width, bottom, bottom + height, left + width / 2, bottom + height / 2
    end
    local function blizz(frame)
        if frame.GetScaledSelectionSides then
            local ok, l, r, b, t = pcall(frame.GetScaledSelectionSides, frame)
            if ok and l then return l, r, b, t, (l + r) / 2, (b + t) / 2 end
        end
        return sides(frame)
    end
    function Old.anchoredTo(frame, target, seen)
        if not (frame and frame.GetNumPoints) then return false end
        seen = seen or {}
        if seen[frame] then return false end
        seen[frame] = true
        for i = 1, frame:GetNumPoints() do
            local _, relativeTo = frame:GetPoint(i)
            if relativeTo == target or (relativeTo and Old.anchoredTo(relativeTo, target, seen)) then return true end
        end
        return false
    end
    local function consider(best, source, target, kind, frame, edge)
        local distance = math.abs(target - source)
        if distance <= RANGE and (not best.distance or distance < best.distance) then
            best.distance, best.shift, best.at, best.kind, best.frame, best.edge = distance, target - source, target, kind, frame, edge
        end
    end
    local function others(frame)
        local list = {}
        local magnetism = env.EditModeMagnetismManager
        for other in pairs(magnetism and magnetism.magneticFrames or {}) do list[#list + 1] = { other, blizz } end
        for other, selection in pairs(lib.frameSelections) do
            if selection:IsShown() and not Old.anchoredTo(other, frame) then list[#list + 1] = { other, sides } end
        end
        return list
    end
    function Old.SnapPlan(frame)
        if not snapOn then return end
        local left, right, bottom, top, centerX, centerY = sides(frame)
        if not left then return end
        local X, Y = {}, {}
        local uiLeft, uiBottom, uiWidth, uiHeight = UIParent:GetRect()
        local xTargets = { uiLeft, uiLeft + uiWidth, uiLeft + uiWidth / 2 }
        local yTargets = { uiBottom, uiBottom + uiHeight, uiBottom + uiHeight / 2 }
        local g = env.EditModeMagnetismManager.magneticGridLines
        if g then
            for _, x in pairs(g.vertical or {}) do xTargets[#xTargets + 1] = x end
            for _, y in pairs(g.horizontal or {}) do yTargets[#yTargets + 1] = y end
        end
        for _, t in ipairs(xTargets) do
            for _, source in ipairs({ left, right, centerX }) do consider(X, source, t, 'grid') end
        end
        for _, t in ipairs(yTargets) do
            for _, source in ipairs({ top, bottom, centerY }) do consider(Y, source, t, 'grid') end
        end
        for _, o in ipairs(others(frame)) do
            local other, measure = o[1], o[2]
            if other ~= frame and other:IsVisible() then
                local oLeft, oRight, oBottom, oTop = measure(other)
                if oLeft then
                    if bottom < oTop and top > oBottom then
                        consider(X, left, oRight, 'butt', other, 'RIGHT')
                        consider(X, right, oLeft, 'butt', other, 'LEFT')
                    end
                    if left < oRight and right > oLeft then
                        consider(Y, bottom, oTop, 'butt', other, 'TOP')
                        consider(Y, top, oBottom, 'butt', other, 'BOTTOM')
                    end
                end
            end
        end
        local function align(best, butted, mine, theirs, names)
            for i = 1, 3 do consider(best, mine[i], theirs[i], 'align', butted, names[i]) end
        end
        if Y.kind == 'butt' and X.kind ~= 'butt' then
            local oLeft, oRight, _, _, oX = (Y.frame.GetScaledSelectionSides and blizz or sides)(Y.frame)
            if oLeft then align(X, Y.frame, { left, right, centerX }, { oLeft, oRight, oX }, { 'LEFT', 'RIGHT', 'CENTER' }) end
        elseif X.kind == 'butt' and Y.kind ~= 'butt' then
            local _, _, oBottom, oTop, _, oY = (X.frame.GetScaledSelectionSides and blizz or sides)(X.frame)
            if oBottom then align(Y, X.frame, { top, bottom, centerY }, { oTop, oBottom, oY }, { 'TOP', 'BOTTOM', 'CENTER' }) end
        end
        return X, Y
    end
end

local function Same(a, b, what)
    for _, k in ipairs({ "distance", "shift", "at", "kind", "frame", "edge" }) do
        assert(a[k] == b[k], what .. ": " .. k .. " " .. tostring(a[k]) .. " ~= " .. tostring(b[k]))
    end
end

-- a frame shown in Edit Mode (as AddFrame registers it)
local frames = {}
local function Bar(left, bottom, width, height)
    local f = env.CreateFrame("Frame", "PerfBar" .. (#frames + 1), UIParent)
    f.left, f.top, f.width, f.height = left, bottom + height, width, height
    f:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom)
    f:Show()
    local selection = env.CreateFrame("Frame", nil, f)
    selection:Show()
    lib.frameSelections[f] = selection
    frames[#frames + 1] = f
    return f
end

-- a seeded layout: 60 frames packed close (many ties and near misses), some hidden, some chained by anchors,
-- Blizzard frames (some measured by their selection), and grid lines every 40 px
math.randomseed(12345)
for x = 40, 1880, 40 do grid.vertical[#grid.vertical + 1] = x end
for y = 40, 1040, 40 do grid.horizontal[#grid.horizontal + 1] = y end
for _ = 1, 60 do
    Bar(math.random(0, 1800), math.random(0, 1000), math.random(20, 300), math.random(10, 80))
end
for i = 1, 60, 7 do lib.frameSelections[frames[i]]:Hide() end
for i = 2, 60, 9 do frames[i]:ClearAllPoints(); frames[i]:SetPoint("BOTTOMLEFT", frames[i + 1], "TOPLEFT", 0, 0) end
for i = 1, 12 do
    local b = env.CreateFrame("Frame", nil, UIParent)
    b.left, b.top, b.width, b.height = math.random(0, 1800), math.random(100, 1080), math.random(30, 200), math.random(20, 90)
    b:Show()
    if i % 3 == 0 then
        local l, t, w, h = b.left, b.top, b.width, b.height
        function b:GetScaledSelectionSides() return l - 2, l + w + 2, t - h - 2, t + 2 end
    end
    env.EditModeMagnetismManager.magneticFrames[b] = true
end

local snapped = 0
for trial = 1, 400 do
    local f = frames[(trial - 1) % #frames + 1]
    -- dragged to a new spot each time
    f.left, f.top = math.random(0, 1850), math.random(20, 1080)
    local X, Y = I.SnapPlan(f)
    local OX, OY = Old.SnapPlan(f)
    Same(X, OX, "trial " .. trial .. " X")
    Same(Y, OY, "trial " .. trial .. " Y")
    if X.kind == "butt" or Y.kind == "butt" or X.kind == "align" or Y.kind == "align" then snapped = snapped + 1 end
    -- the pin worked out from either plan is the same
    lib:SetFramePinnable(f, trial % 2 == 0)
    local pin, oldPin = I.PinOf(f, X, Y), I.PinOf(f, OX, OY)
    assert((pin == nil) == (oldPin == nil), "same pin")
    if pin then
        for k, v in pairs(oldPin) do assert(pin[k] == v, "pin " .. k) end
    end
end
assert(snapped > 50, "the layout snaps against other frames often (" .. snapped .. ")")

-- anchoredTo: the reused table never carries one question's frames into the next
for i = 1, 60 do
    for j = 1, 60, 5 do
        assert(I.AnchoredTo(frames[i], frames[j]) == Old.anchoredTo(frames[i], frames[j]), "anchored " .. i .. " " .. j)
    end
end
-- a chain asked twice in a row (the second must not stop early on the first walk's frames)
assert(I.AnchoredTo(frames[2], frames[3]) and I.AnchoredTo(frames[2], frames[3]))

-- garbage: the list-building way made a table per target, source and frame each drag frame; this makes two
-- (a coverage run's line hook allocates on every line, as on GitHub: it is paused while measuring)
local function Allocated(fn, f)
    local hook, mask, count = debug.gethook()
    debug.sethook()
    collectgarbage("collect")
    collectgarbage("stop")
    local before = collectgarbage("count")
    for _ = 1, 200 do fn(f) end
    local used = collectgarbage("count") - before
    collectgarbage("restart")
    if hook then debug.sethook(hook, mask, count) end
    return used
end
local dragged = frames[5]
local new, old = Allocated(I.SnapPlan, dragged), Allocated(Old.SnapPlan, dragged)
assert(new * 4 < old, ("dragging allocates far less: %.0f KB now, %.0f KB before"):format(new, old))

-- Snap to Elements off: nothing, as before
snapOn = false
assert(I.SnapPlan(dragged) == nil)
snapOn = true

--------------------------------------------------
-- 2. EDIT MODE SETTINGS BUILT ON FIRST USE
--------------------------------------------------
local built = 0
local lazy = Bar(100, 100, 50, 50)
lib:AddFrameSettings(lazy, function(frame)
    built = built + 1
    assert(frame == lazy, "the builder gets its frame")
    -- a builder asking for its own settings while building gets nothing (no loop)
    assert(lib:GetFrameSettings(frame) == nil)
    return { { name = "Scale", kind = 2 }, { name = "Show", kind = 1 } }
end)
assert(built == 0, "nothing built when registered")
local settings, num = I:GetFrameSettings(lazy)
assert(built == 1 and num == 2 and settings[1].name == "Scale", "built when the dialog asks")
assert(lib:GetFrameSettings(lazy) == settings and built == 1, "built once")
I.dialog = I.dialog or { Update = function() end }
lib:DisableFrameSetting(lazy, "Show")
assert(settings[2].disabled == true, "enable/disable reach the built rows")
-- a table still works as before
local plain = Bar(300, 100, 50, 50)
local list = { { name = "Size", kind = 2 } }
lib:AddFrameSettings(plain, list)
assert(lib:GetFrameSettings(plain) == list and select(2, I:GetFrameSettings(plain)) == 1)
-- a builder that fails: reported, no settings shown, and tried again next time
local broken, tries, reported = Bar(400, 100, 50, 50), 0, {}
lib:AddFrameSettings(broken, function()
    tries = tries + 1
    if tries == 1 then error("broken builder") end
    return { { name = "Later", kind = 1 } }
end)
local handler = env.geterrorhandler
env.geterrorhandler = function() return function(err) reported[#reported + 1] = err end end
assert(select(2, I:GetFrameSettings(broken)) == 0 and #reported == 1 and tostring(reported[1]):find("broken builder"))
env.geterrorhandler = handler
assert(select(2, I:GetFrameSettings(broken)) == 1 and tries == 2, "built on the next try")
-- no settings: nil, 0
local bare = Bar(500, 100, 50, 50)
assert(lib:GetFrameSettings(bare) == nil and select(2, I:GetFrameSettings(bare)) == 0)

-- extra rows (Visibility's Fading) join a builder's rows without building them
local extended, own, extra = Bar(600, 100, 50, 50), 0, 0
lib:AddFrameSettings(extended, function() own = own + 1; return { { name = "Own", kind = 1 } } end)
assert(lib:ExtendFrameSettings(extended, function(frame)
    assert(frame == extended)
    extra = extra + 1
    return { { name = "Fading", kind = 1 } }
end) == true)
assert(own == 0 and extra == 0, "nothing built by adding rows")
local rows = lib:GetFrameSettings(extended)
assert(own == 1 and extra == 1 and #rows == 2 and rows[1].name == "Own" and rows[2].name == "Fading")
assert(lib:GetFrameSettings(extended) == rows and own == 1 and extra == 1, "built once")
-- a table of rows on settings already built: added at once
assert(lib:ExtendFrameSettings(plain, { { name = "More", kind = 1 } }) == true and #list == 2 and list[2].name == "More")
-- a frame with no settings takes none (the caller adds them elsewhere)
assert(lib:ExtendFrameSettings(bare, { { name = "Lost", kind = 1 } }) == false and lib:GetFrameSettings(bare) == nil)

--------------------------------------------------
-- 3. PICK YOUR COLOURS: RESOURCE BARS
--------------------------------------------------
do
    local setup = dofile("tools/tests/fixtures/settings-addon.lua")
    local cui, ns = setup()
    local E = cui.env
    local profile = ns.db.profile
    profile.actionbars = { colors = { palette = "flareui", custom = {} }, xpbar = {} }
    profile.unitframes = { resource = { palette = "flareui" } }
    local function sample(parent)
        local frame = E.CreateFrame("Frame", nil, parent)
        frame:SetSize(96, 30)
        return frame
    end
    -- the bars' palette: every colour worked out at once, as the module does
    local applied, generation = 0, 0
    local RB = { colors = {} }
    function RB.PaletteName() return profile.unitframes.resource.palette end
    function RB.ApplyPalette()
        applied = applied + 1
        generation = generation + 1
        local custom = profile.unitframes.resource.palette == "custom" and profile.unitframes.resource.customColors or {}
        for _, key in ipairs({ "health", "classHealth", "low", "mana", "rage", "energy", "combo", "swingMain",
                "swingOff", "swingRanged", "heal", "absorb" }) do
            local own = custom[key]
            RB.colors[key] = own and { own[1], own[2], own[3] } or { #key / 100, 0.5, 0.25 }
        end
    end
    RB.CreateSample, RB.DrawSample = sample, function(frame) frame:SetSize(120, 30) end
    function RB:Refresh() end
    ns.ResourceBars = RB
    ns.UnitFrames = { CLASSES = {}, Color = function() return { 1, 1, 1 } end, ApplyPalette = function() end,
        CreateSample = sample, DrawSample = function() return { left = 0, top = 0, width = 120, height = 30 } end }
    getmetatable(E.UIParent).SetColorTexture = function(self, ...) self.color = { ... } end
    local picker = E.CreateFrame("Frame", "ColorPickerFrame")
    picker:Hide()
    function picker:SetupColorPickerAndShow(info) self.info = info; self:Show() end
    function picker:GetColorRGB() return 0.1, 0.2, 0.3 end
    cui:load("Settings/Panel.lua", ns)
    cui:load("Settings/ColorPicker.lua", ns)
    ns.ColorPicker.Open("rb")
    local window = assert(E.FlareUI_ColorPickerWindow)
    local function rowOf(key)
        for _, row in ipairs(window.rows) do if row.key == key then return row end end
        error(key)
    end
    local keyed = 0
    for _, row in ipairs(window.rows) do if row.key then keyed = keyed + 1 end end
    assert(keyed > 10, "the Resource Bars list has its rows")
    -- a colour picked: the setter applies once, the list once (not once per row), the samples once
    rowOf("swingMain"):Click()
    applied = 0
    picker.info.swatchFunc()
    -- (the setter, the list and the samples: three, however many rows; was once per row on top)
    assert(applied == 3, "applied " .. applied .. " times for one change")
    -- every swatch shows the palette as it is now
    for _, row in ipairs(window.rows) do
        if row.key and RB.colors[row.key] then
            local r, g, b = unpack(row.swatch.color)
            local c = RB.colors[row.key]
            assert(r == c[1] and g == c[2] and b == c[3], "swatch " .. row.key)
        end
    end
    local r, g, b = 0.1, 0.2, 0.3
    assert(RB.colors.swingMain[1] == r and RB.colors.swingMain[2] == g and RB.colors.swingMain[3] == b,
        "the picked colour is in the palette")
    assert(rowOf("swingMain").own:IsShown(), "the picked colour is marked as the player's")
    assert(rowOf("swingMain").hex:GetText() == "1A334D")
    window.discard = true
    window:Hide()
end

print("PASS: settings performance: snapping makes no lists and snaps the same, Edit Mode settings built on first use, colour list repaints once")
