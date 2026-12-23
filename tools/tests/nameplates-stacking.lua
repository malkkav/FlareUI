-- Nameplates with Stacking Nameplates: what the game lays out again as forty plates move every frame.
-- A stacking box per game plate, Blizzard's hidden frame off the plate's layout while we hold it, our own
-- hidden parts unanchored, the plate drawn flattened, the Aggro Flash hidden between flashes.
-- The whole module through its own claim / release events (fixtures/nameplate-claims.lua).
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))(function(env)
    local Widget = getmetatable(env.UIParent)
    function Widget:SetFlattensRenderLayers(on) self.flat = on end
end)
local NP, env = T.NP, T.env

local function anchored(f) return f:GetNumPoints() > 0 or f.allPoints ~= nil end
-- a game plate as the client hands it out: its click area and stacking box are the game's own methods
local function GamePlate(unit, opts)
    local plate = T.plate(unit)
    opts = opts or {}
    plate.clicks = 0
    function plate:CanChangeHitTestPoints() return opts.canChange ~= false end
    function plate:SetAllHitTestPoints(to) self.clicks = self.clicks + 1 self.hitTo = to end
    function plate:ClearAllHitTestPoints() self.hitTo = nil end
    function plate:SetStackingBoundsFrame(f) self.bounds = f end
    local uf = plate.UnitFrame
    uf:SetAllPoints(plate)   -- (NamePlateBaseMixin:AcquireUnitFrame)
    uf.UpdateHitTestArea = function() end
    uf.CastBarsContainer = env.CreateFrame("Frame", nil, uf)
    uf.CastBarsContainer.castBar = env.CreateFrame("StatusBar", nil, uf.CastBarsContainer)
    uf.WidgetContainer = env.CreateFrame("Frame", nil, uf)
    uf.WidgetContainer:SetPoint("TOP", uf.CastBarsContainer.castBar, "BOTTOM")
    uf.SoftTargetFrame = env.CreateFrame("Frame", nil, uf)
    uf.SoftTargetFrame:SetPoint("BOTTOM", uf, "TOP", 0, -8)
    return plate
end

-- S1: one fixed, see-through stacking box per game plate, the plate box's size, kept for good
do
    local plate = GamePlate("nameplate1")
    T.claim("nameplate1")
    local p = assert(T.parts(plate))
    local box = plate.bounds
    assert(box and box:GetParent() == plate, "the game plate is given a stacking box of its own")
    local point, rel, relPoint = box:GetPoint(1)
    assert(point == "CENTER" and rel == plate and relPoint == "CENTER" and box:GetNumPoints() == 1, "fixed in the plate's middle")
    local w, h = NP.BoxSize()
    assert(box:GetWidth() == w and box:GetHeight() == h, "the plate box's size")
    local tex = box.regions[1]
    assert(tex and tex.allPoints == box and box:IsShown(), "one see-through texture fills it: the game measures what is drawn")
    T.release("nameplate1")
    assert(plate.bounds == box and box:IsShown() and box:GetParent() == plate, "let go: the box stays, never emptied")
    plate.bounds = nil
    T.claim("nameplate1")
    assert(plate.bounds == nil, "given once per game plate")
    -- a new plate size: the boxes follow
    NP.SizeStack(box)
    box.w = nil
    NP.SizeStacks()
    assert(box:GetWidth() == w, "resized with the plate box")
    T.release("nameplate1")
    plate.bounds = box
    assert(p)
end

-- (12-18, hubihub) by default Blizzard's hidden frame keeps its anchors: other addons pin their counters
-- to its health bar and name
do
    local plate = GamePlate("nameplate6")
    T.claim("nameplate6")
    assert(T.parts(plate).clickOwn and plate.UnitFrame.allPoints == plate, "Blizzard's frame keeps its place")
    T.release("nameplate6")
end
-- Click-Through: only the picked plate types pass clicks on; the old switch (on) means every type
do
    local plate = GamePlate("nameplate7")
    local db = T.ns.db.profile.nameplates
    local function hit(picked)
        db.clickThrough = picked
        plate.hitTo = "before"
        T.claim("nameplate7")
        local to, kind = plate.hitTo, T.parts(plate).kind
        T.release("nameplate7")
        return to, kind
    end
    local to, kind = hit("none")
    assert(to == plate and kind, "clickable")
    assert(hit(kind) == nil, "its type is picked")
    assert(hit(kind == "friendlyNpc" and "enemyNpc" or "friendlyNpc") == plate, "another type is")
    assert(hit(true) == nil)
    NP.MigratePresets()
    assert(db.clickThrough == table.concat(NP.C.KINDS, ","), "the old switch on: every type picked")
    db.clickThrough = false
    NP.MigratePresets()
    assert(db.clickThrough == "none")
end
-- S2 (off since 12-18, NP.LOOSE_BLIZZARD): Blizzard's hidden frame keeps no anchors while our click area is
-- on the plate; all back on give-back
NP.LOOSE_BLIZZARD = true
do
    local plate = GamePlate("nameplate2")
    local uf = plate.UnitFrame
    T.claim("nameplate2")
    local p = assert(T.parts(plate))
    assert(p.clickOwn and plate.hitTo == plate, "the click area is ours")
    assert(not anchored(uf) and uf:GetParent() == plate, "Blizzard's frame: no anchors, same parent")
    local wc, st = uf.WidgetContainer, uf.SoftTargetFrame
    assert(wc:GetParent() == plate and select(2, wc:GetPoint(1)) == plate, "widgets on the plate, anchored to it")
    assert(st:GetParent() == plate and select(2, st:GetPoint(1)) == plate and select(5, st:GetPoint(1)) == -8)
    -- Blizzard writes its own click area: ours goes back on; refused, its frame goes back in place
    uf:UpdateHitTestArea()
    assert(not anchored(uf), "ours again: still loose")
    function plate:CanChangeHitTestPoints() return false end
    uf:UpdateHitTestArea()
    assert(uf.allPoints == plate and not p.clickOwn, "refused: Blizzard's area round its own bars, so its frame is placed")
    function plate:CanChangeHitTestPoints() return true end
    uf:UpdateHitTestArea()
    assert(not anchored(uf), "ours once more: loose again")
    -- given back while it still shows its unit: placed as Blizzard places it, its parts at home
    T.release("nameplate2")
    assert(uf.allPoints == plate, "give-back: SetAllPoints on the plate")
    assert(wc:GetParent() == uf and select(2, wc:GetPoint(1)) == uf.CastBarsContainer.castBar, "widgets under its cast bar")
    assert(st:GetParent() == uf and select(2, st:GetPoint(1)) == uf and select(3, st:GetPoint(1)) == "TOP")
end
NP.LOOSE_BLIZZARD = false
-- no click area of ours (the game refused it on the claim): Blizzard's frame stays in place
do
    local plate = GamePlate("nameplate3", { canChange = false })
    T.claim("nameplate3")
    local p = assert(T.parts(plate))
    assert(not p.clickOwn and plate.UnitFrame.allPoints == plate, "Blizzard's area stays: its frame keeps its anchors")
    T.release("nameplate3")
end
-- a protected frame keeps its anchors (the alpha way, as before)
do
    local plate = GamePlate("nameplate4")
    plate.UnitFrame.protected = true
    T.claim("nameplate4")
    assert(plate.UnitFrame.allPoints == plate, "protected: untouched")
    T.release("nameplate4")
end

-- S3: our own hidden parts keep no anchors, and are placed again as they show
do
    local plate = GamePlate("nameplate5")
    T.claim("nameplate5")
    local p = assert(T.parts(plate))
    local cast, castAnchor = p.cast, p.castAnchor
    if cast:IsShown() then cast:Hide() end
    assert(castAnchor:GetNumPoints() == 0, "no cast: the cast bar's anchor has none, so neither has the cast bar")
    cast:Show()
    local _, rel, _, x = castAnchor:GetPoint(1)
    assert(castAnchor:GetNumPoints() == 2 and rel == p.health and x < 0, "a cast shows: under the bar again")
    cast:Hide()
    assert(castAnchor:GetNumPoints() == 0)
    -- the target outline
    assert(not p.outline:IsShown() and not anchored(p.outline), "outline hidden: unanchored")
    p.outline:Show()
    assert(select(2, p.outline:GetPoint(1)) == p.box and p.outline:GetNumPoints() == 2, "shown: round the plate")
    p.outline:Hide()
    assert(not anchored(p.outline))
    -- Aggro Flash: hidden, with no anchors, between flashes
    assert(not p.flash:IsShown() and not anchored(p.flash), "no flash: hidden, unanchored")
    NP.Flash(p)
    assert(p.flash:IsShown() and p.flash.allPoints == p.box and p.flashAnim:IsPlaying(), "a flash: shown over the plate")
    p.flashAnim:RunScript("OnFinished", p.flashAnim)
    assert(not p.flash:IsShown() and not anchored(p.flash), "done: hidden again")
    NP.Flash(p)
    p.flashAnim:Stop()
    p.flashAnim:RunScript("OnStop", p.flashAnim)
    assert(not p.flash:IsShown(), "stopped: hidden")
    -- S4: a live plate is drawn flattened; the settings preview is not
    assert(p.holder.flat == true, "live plate flattened")
    assert(NP.Build(env.UIParent, true).holder.flat == nil, "preview: not flattened")
    T.release("nameplate5")
end

-- standing down: every game plate measures itself again and the boxes come home
do
    local plates = {}
    for plate in pairs(NP.stack.of) do plates[#plates + 1] = plate end
    assert(#plates >= 1)
    NP.StacksOff()
    for _, plate in ipairs(plates) do assert(plate.bounds == plate, "the plate its own box again") end
    assert(next(NP.stack.of) == nil)
end
assert(#T.errors == 0, T.errors[1])
print("PASS: nameplate stacking box, Blizzard's frame and hidden parts unanchored, flattened plates")
