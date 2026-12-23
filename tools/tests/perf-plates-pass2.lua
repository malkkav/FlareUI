-- Run from the repository root: luajit tools/tests/perf-plates-pass2.lua
-- Nameplates performance pass 2 (12-17): the whole module through its own claim / release events
-- (fixtures/nameplate-claims.lua). Each block is one fix of Development/Research/Performance 2026-12-17/NAMEPLATES-PASS2.md.
local tickers = {}
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))(function(env, ns)
    -- (an aura look per call, as Auras.lua's: a new table each time)
    ns.AuraLook = {
        ForUnit = function(size, isDebuff) return { size = size, isDebuff = isDebuff, cellHeight = size, timer = "none" } end,
        Style = function() end, Hook = function() end, DispelSide = function() end,
    }
    dofile("tools/tests/fixtures/aura-containers.lua")(env)
    env.C_StringUtil = env.C_StringUtil or { CreateNumericRuleFormatter = function() end }
    local Widget = getmetatable(env.UIParent)
    function Widget:SetFlattensRenderLayers(on) self.flat = on end
    env.UnitCanAssist = function() return false end
    function Widget:SetMouseMotionEnabled() end
    function Widget:SetMouseClickEnabled() end
    for _, method in ipairs({ "SetReverse", "SetDrawSwipe", "SetUseCircularEdge", "SetEdgeTexture" }) do
        Widget[method] = function(self, value) self[method .. "Value"] = value end
    end
    -- (the draw layer and sublayer each texture is made in)
    local create = Widget.CreateTexture
    function Widget:CreateTexture(name, layer, template, sublayer)
        local t = create(self, name)
        t.layer, t.sublayer = layer, sublayer
        return t
    end
    -- (each ticker's interval)
    local newTicker = env.C_Timer.NewTicker
    env.C_Timer.NewTicker = function(interval, callback)
        tickers[#tickers + 1] = { interval = interval, callback = callback }
        return newTicker(interval, callback)
    end
    -- (the cast bar's time text binding, its update interval kept)
    env.C_DurationUtil = { CreateDurationTextBinding = function()
        return setmetatable({}, { __index = function(_, key)
            if key == "SetUpdateInterval" then return function(b, v) b.interval = v end end
            return function() end
        end })
    end }
end)
local NP, env, C = T.NP, T.env, T.NP.C

-- a game plate as the client hands it out: click area, stacking box and Blizzard's parts
local function GamePlate(unit)
    local plate = T.plate(unit)
    function plate:CanChangeHitTestPoints() return true end
    function plate:SetAllHitTestPoints(to) self.hitTo = to end
    function plate:ClearAllHitTestPoints() self.hitTo = nil end
    function plate:SetStackingBoundsFrame(f) self.bounds = f end
    local uf = plate.UnitFrame
    uf:SetAllPoints(plate)
    uf.UpdateHitTestArea = function() end
    uf.CastBarsContainer = env.CreateFrame("Frame", nil, uf)
    uf.CastBarsContainer.castBar = env.CreateFrame("StatusBar", nil, uf.CastBarsContainer)
    uf.AurasFrame = env.CreateFrame("Frame", nil, uf)
    return plate
end
local function Flush() NP.updateQueue.driver:RunScript("OnUpdate", 0) end

-- R1: drawn flattened, only the plate's back stays in the flat batch; every other frame gets the game plate's
-- strata of its own (else the border sat under the bar's fill and the texts under the auras), at its old level
do
    local plate = GamePlate("nameplate1")
    plate:SetFrameStrata("LOW")
    local p = NP.Build(env.UIParent, false)
    local borderLevel, overlayLevel = p.border:GetFrameLevel(), p.overlay:GetFrameLevel()
    T.claim("nameplate1")
    p = assert(T.parts(plate))
    assert(p.holder.flat == true, "a live plate is drawn flattened")
    for _, f in ipairs({ p.border, p.outline, p.overlay, p.textHolder, p.flash, p.threatFx, p.threatFx.edge,
        p.levelBorder, p.threatBoxBorder, p.arrows.left, p.cast, p.cast.important, p.cast.important.edge,
        p.cast.Border, p.cast.shieldFrame, p.heal, p.absorb, p.heal:GetParent() }) do
        assert(f.strata == "LOW", "lifted out of the flat batch, in the game plate's strata")
    end
    for _, f in ipairs({ p.holder, p.root, p.box, p.health, p.levelFrame, p.threatBox, p.targetGlow, p.levelGlow,
        p.threatGlow, p.discGlow, p.threatFx.soft, p.cast.important.soft }) do
        assert(f.strata == nil, "the plate's back stays in the flat batch")
    end
    assert(p.threatFx.soft:GetParent() == p.threatFx.edge, "the soft glows keep their parent (its alpha and pulse)")
    for _, entry in pairs(p.auras or {}) do assert(entry.container.strata == "LOW", "aura rows lifted") end
    -- (a plate built the same way keeps the same levels: lifting doesn't move a frame's level)
    assert(p.border:GetFrameLevel() == borderLevel and p.overlay:GetFrameLevel() == overlayLevel, "levels kept")
    -- the batch's order from sublayers: soft glows, glows, backgrounds, the level box's inside, the bar
    assert(p.threatFx.soft.parts[1].sublayer == -8 and p.targetGlow.parts[1].sublayer == -7, "glows at the bottom")
    assert(p.box.bgParts[1].sublayer == -6, "the backgrounds over the glows")
    assert(p.levelInner and p.levelInner.sublayer == -5, "the level box's inside over its background")
    -- an aura button made later is lifted as it is styled
    local entry = p.auras and (p.auras.debuffs or p.auras.buffs)
    local group = entry and select(2, next(entry.container.groups or {}))
    assert(group, "an aura group built")
    do
        local button = env.CreateFrame("Button", nil, entry.container)
        group.opts.initializeFrame(button)
        assert(button.strata == "LOW", "a new aura button lifted")
    end
    -- the same plate on a game plate of another strata: lifted again
    T.release("nameplate1")
    plate:SetFrameStrata("MEDIUM")
    T.claim("nameplate1")
    assert(T.parts(plate) == p and p.border.strata == "MEDIUM" and p.overlay.strata == "MEDIUM", "lifted to the new strata")
    T.release("nameplate1")
    -- (7.3.13) a frame the game won't let us read (an aura icon on a restricted unit) is skipped, with its
    -- children: the claim goes on and the rest is lifted
    do
        plate:SetFrameStrata("HIGH")
        local entry2 = p.auras and (p.auras.debuffs or p.auras.buffs)
        local bad = env.CreateFrame("Button", nil, entry2.container)
        local badKid = env.CreateFrame("Frame", nil, bad)
        function bad:GetFrameLevel() error("Attempt to access forbidden object from code tainted by an AddOn") end
        local okClaim = pcall(T.claim, "nameplate1")
        assert(okClaim and T.parts(plate) == p, "the claim goes through")
        assert(p.border.strata == "HIGH", "the rest lifted")
        assert(bad.strata == nil and badKid.strata == nil, "the refusing frame and its children left as they are")
        function bad:GetFrameLevel() return 1 end
        T.release("nameplate1")
    end
    -- the settings preview is neither flattened nor lifted
    local sample = NP.Build(env.UIParent, true)
    assert(sample.holder.flat == nil and sample.border.strata == nil, "preview: as before")
end

-- E1: a plate let go keeps its game plate but no anchors; taken again there, its points come back
do
    local plate = GamePlate("nameplate2")
    T.claim("nameplate2")
    local p = assert(T.parts(plate))
    T.release("nameplate2")
    assert(p.holder:GetParent() == plate and p.parkedOn == plate, "kept on the game plate")
    assert(p.holder:GetNumPoints() == 0 and p.holder.allPoints == nil and p.root:GetNumPoints() == 0, "no anchors")
    T.claim("nameplate2")
    assert(T.parts(plate) == p, "the same plate, shown again")
    assert(p.holder.allPoints == plate, "its holder on the game plate again")
    local point, rel = p.root:GetPoint(1)
    assert(point == "CENTER" and rel == plate, "its root in the middle again")
    T.release("nameplate2")
end

-- B2: Blizzard's hidden aura frame hears no loss of control events while we hold its plate; back on give-back
do
    local plate = GamePlate("nameplate3")
    local auras = plate.UnitFrame.AurasFrame
    auras:RegisterUnitEvent("LOSS_OF_CONTROL_UPDATE", "nameplate3")
    auras:RegisterUnitEvent("LOSS_OF_CONTROL_ADDED", "nameplate3")
    T.claim("nameplate3")
    assert(not auras:IsEventRegistered("LOSS_OF_CONTROL_UPDATE") and not auras:IsEventRegistered("LOSS_OF_CONTROL_ADDED"),
        "quiet while ours")
    T.release("nameplate3")
    assert(auras:IsEventRegistered("LOSS_OF_CONTROL_UPDATE") and auras:IsEventRegistered("LOSS_OF_CONTROL_ADDED"),
        "given back with its unit: listening again")
end

-- R5 (with S2 on: NP.LOOSE_BLIZZARD): Blizzard's frame handed back to a plate we still hold is taken off that
-- plate's layout again
NP.LOOSE_BLIZZARD = true
do
    local e, f = GamePlate("nameplate4"), GamePlate("nameplate5")
    local fe = e.UnitFrame
    T.claim("nameplate4")
    local pe = assert(T.parts(e))
    assert(pe.blizzLoose and fe:GetNumPoints() == 0 and fe.allPoints == nil, "loose under the plate on e")
    f.UnitFrame = fe
    fe:SetParent(f)
    fe:SetAllPoints(f)   -- (Blizzard anchors it as it hands it out)
    T.claim("nameplate5")
    f.UnitFrame = nil
    e.UnitFrame = fe
    fe:SetParent(e)
    fe:SetAllPoints(e)   -- (and back on e)
    T.release("nameplate5")
    assert(fe:GetAlpha() == 0, "still hidden under the plate on e")
    assert(fe.allPoints == nil and fe:GetNumPoints() == 0 and pe.blizzLoose, "and off e's layout again at once")
    T.release("nameplate4")
end
NP.LOOSE_BLIZZARD = false

-- P2: combo points move only when your target's plate is claimed or let go
do
    local calls = 0
    NP.ComboPlateChanged = function() calls = calls + 1 end
    local plate = GamePlate("nameplate6")
    T.claim("nameplate6")
    T.release("nameplate6")
    assert(calls == 0, "not your target's plate: the points stay")
    local target = GamePlate("nameplate7")
    local GetPlate = env.C_NamePlate.GetNamePlateForUnit
    env.C_NamePlate.GetNamePlateForUnit = function(unit)
        if unit == "target" then return target end
        return GetPlate(unit)
    end
    T.claim("nameplate7")
    assert(calls == 1, "your target's plate claimed: the points follow")
    T.release("nameplate7")
    assert(calls == 2, "and let go")
    env.C_NamePlate.GetNamePlateForUnit = GetPlate
    NP.ComboPlateChanged = nil
    assert(plate)
end

-- T1: Out of Range Opacity checks 8 plates every 0.2 s; C5: a plate's cast time text 10 times a second
do
    local range
    for _, t in ipairs(tickers) do if t.callback == NP.RangeTick then range = t.interval end end
    assert(range == 0.2, "range ticker at 0.2 s: " .. tostring(range))
    local plate = GamePlate("nameplate8")
    T.claim("nameplate8")
    local p = assert(T.parts(plate))
    assert(p.cast.TimerBinding and p.cast.TimerBinding.interval == 0.1, "plate cast timer at 0.1 s")
    local sample = NP.Build(env.UIParent, true)
    assert(sample.cast.TimerBinding.interval == 0.05, "the preview's as the unit frames'")
    T.release("nameplate8")
end

-- T2: the mouse leaving a plate is checked 10 times a second, not every frame
do
    local plate = GamePlate("nameplate9")
    T.claim("nameplate9")
    local p = assert(T.parts(plate))
    local GetPlate = env.C_NamePlate.GetNamePlateForUnit
    local over = plate
    env.C_NamePlate.GetNamePlateForUnit = function(unit)
        if unit == "mouseover" then return over end
        return GetPlate(unit)
    end
    NP:OnEvent("UPDATE_MOUSEOVER_UNIT")
    Flush()
    local watcher = NP.mouseWatcher
    assert(watcher:IsShown() and p.highlight:IsShown(), "under the mouse")
    over = nil
    watcher:RunScript("OnUpdate", 0.016)
    assert(p.highlight:IsShown(), "one frame later: not asked yet")
    watcher:RunScript("OnUpdate", 0.1)
    assert(not p.highlight:IsShown() and not watcher:IsShown(), "after 0.1 s: let go")
    env.C_NamePlate.GetNamePlateForUnit = GetPlate
    T.release("nameplate9")
end

-- T3: the quest pass reads C.QUESTS_A_FRAME plates a frame, not all in one
do
    local list = {}
    for i = 10, 15 do
        GamePlate("nameplate" .. i)
        T.claim("nameplate" .. i)
        list[#list + 1] = "nameplate" .. i
    end
    Flush()
    local read, Update = 0, NP.UpdateQuest
    NP.UpdateQuest = function(...) read = read + 1 return Update(...) end
    NP.updateQueue.world = bit.bor(NP.updateQueue.world, 512)   -- (D.QUEST)
    NP.updateQueue.driver:Show()
    Flush()
    assert(read == C.QUESTS_A_FRAME, "a frame's share: " .. read)
    assert(NP.updateQueue.driver:IsShown(), "the queue stays awake for the rest")
    Flush()
    assert(read == 6, "the rest the next frame: " .. read)
    Flush()
    assert(read == 6 and not NP.updateQueue.driver:IsShown(), "done: asleep")
    NP.UpdateQuest = Update
    for _, unit in ipairs(list) do T.release(unit) end
end

-- R6: more game plates than stacking boxes made: one more is made, never none
do
    local S = NP.stack
    for i = #S.spare, 1, -1 do S.spare[i] = nil end
    local plate = GamePlate("nameplate16")
    T.claim("nameplate16")
    assert(plate.bounds and plate.bounds:GetParent() == plate, "a box made for it")
    T.release("nameplate16")
end

-- R7: zoning in tops up the spare plates' aura rows
do
    NP.Warm.driver:Hide()
    NP:OnEvent("PLAYER_ENTERING_WORLD")
    assert(NP.Warm.driver:IsShown(), "the warm-up starts on PLAYER_ENTERING_WORLD")
    NP.Warm.driver:Hide()
end

-- C4: UnitIsPlayer read once, as the plate is claimed
do
    local plate = GamePlate("nameplate17")
    T.claim("nameplate17")
    local p = assert(T.parts(plate))
    local asked, IsPlayer, IsDead = 0, env.UnitIsPlayer, env.UnitIsDead
    env.UnitIsPlayer = function(...) asked = asked + 1 return IsPlayer(...) end
    env.UnitIsDead = function() return true end
    NP.UpdateDead(p)
    NP.UpdateDead(p)
    assert(asked == 0 and p.deadHidden == true, "a dead mob: its plate goes, UnitIsPlayer not asked again")
    env.UnitIsPlayer, env.UnitIsDead = IsPlayer, IsDead
    NP.UpdateDead(p)
    T.release("nameplate17")
end

-- P3: a plate let go goes into the spare list once (a flag, no walk through the list)
do
    local plate = GamePlate("nameplate18")
    T.claim("nameplate18")
    local p = assert(T.parts(plate))
    assert(not p.inSpare, "held: not spare")
    T.release("nameplate18")
    assert(p.inSpare == true, "let go: spare")
    NP.ReleasePlate(p)
    local n = 0
    for _, s in ipairs(NP.Pool()) do if s == p then n = n + 1 end end
    T.claim("nameplate18")
    assert(T.parts(plate) == p and not p.inSpare, "taken again: out of the list")
    -- a unit let go by its token, through the unit lookup
    NP.ReleaseUnit("nameplate18")
    assert(T.parts(plate) == nil and p.inSpare, "let go by its unit")
    assert(n == 1)
end

-- C1: a threat event that changes nothing on the plate only updates the threat text
do
    local plate = GamePlate("nameplate19")
    T.claim("nameplate19")
    local p = assert(T.parts(plate))
    Flush()
    local mob, MobRGB = 0, NP.MobRGB
    NP.MobRGB = function(...) mob = mob + 1 return MobRGB(...) end
    NP.Router:RunScript("OnEvent", "UNIT_THREAT_LIST_UPDATE", "nameplate19")
    Flush()
    assert(mob == 0, "threat as it was: the plate's own colour kept")
    -- threat on you: the threat colour
    local Situation = env.UnitThreatSituation
    env.UnitThreatSituation = function() return 3 end
    env.UnitAffectingCombat = function() return true end
    NP.Router:RunScript("OnEvent", "UNIT_THREAT_LIST_UPDATE", "nameplate19")
    Flush()
    local key = p.threatKey
    assert(key ~= nil, "a threat change is painted")
    env.UnitThreatSituation = Situation
    env.UnitAffectingCombat = function() return false end
    NP.Router:RunScript("OnEvent", "UNIT_THREAT_LIST_UPDATE", "nameplate19")
    Flush()
    assert(p.threatKey == nil and mob >= 1, "threat gone: the plate's own colour again")
    -- anything else is a whole colour pass
    mob = 0
    NP.Router:RunScript("OnEvent", "UNIT_NAME_UPDATE", "nameplate19")
    Flush()
    assert(mob == 1, "a name change repaints the whole colour")
    NP.MobRGB = MobRGB
    T.release("nameplate19")
end

-- C2: UNIT_FLAGS with the same flags as last time does nothing
do
    local plate = GamePlate("nameplate20")
    T.claim("nameplate20")
    local p = assert(T.parts(plate))
    Flush()
    local colour, Update = 0, NP.UpdateColor
    NP.UpdateColor = function(...) colour = colour + 1 return Update(...) end
    NP.Router:RunScript("OnEvent", "UNIT_FLAGS", "nameplate20")
    Flush()
    assert(colour == 1, "the first flags read: a colour pass")
    NP.Router:RunScript("OnEvent", "UNIT_FLAGS", "nameplate20")
    Flush()
    assert(colour == 1, "the same flags: nothing")
    env.UnitAffectingCombat = function() return true end
    NP.Router:RunScript("OnEvent", "UNIT_FLAGS", "nameplate20")
    Flush()
    assert(colour == 2, "in a fight now: a colour pass")
    env.UnitAffectingCombat = function() return false end
    NP.UpdateColor = Update
    T.release("nameplate20")
    assert(p)
end

-- A1: the live plates' aura looks and keys are made once per settings, not on each layout
do
    local plate = GamePlate("nameplate21")
    T.claim("nameplate21")
    local p = assert(T.parts(plate))
    local db = p.tdb
    local made, Look = 0, NP.AuraLook
    local ForUnit = T.ns.AuraLook.ForUnit
    T.ns.AuraLook.ForUnit = function(...) made = made + 1 return ForUnit(...) end
    local a = NP.LiveLook(db.debuffSize, true, db)
    local b = NP.LiveLook(db.debuffSize, true, db)
    assert(a and a == b, "the same look table for the same settings")
    local s1 = NP.LookSig(a, db.debuffSize, true, "HARMFUL", 1, nil)
    local s2 = NP.LookSig(a, db.debuffSize, true, "HARMFUL", 1, nil)
    assert(s1 == s2 and s1 == T.ns.AuraGroups.Sig(db.debuffSize, true, a, "HARMFUL", 1, nil), "its key, kept")
    -- stealable: a look of its own, never written onto the shared one
    local st = NP.LiveLook(db.buffSize, false, db, nil, true)
    assert(st.stealable == true and not NP.LiveLook(db.buffSize, false, db).stealable, "Purgeable's look apart")
    -- a layout of a held plate builds no new looks
    made = 0
    NP.Layout(p)
    assert(made == 0, "laid out again with the same settings: no look built: " .. made)
    -- a settings change: built again
    NP:Refresh()
    local c = NP.LiveLook(db.debuffSize, true, NP.TypeDB(db.kind, true))
    assert(c ~= a, "new settings: a new look")
    -- the preview's own table: never kept
    local preview = setmetatable({ kind = "enemyNpc" }, { __index = db })
    assert(NP.LiveLook(db.debuffSize, true, preview) ~= NP.LiveLook(db.debuffSize, true, preview), "preview: fresh")
    T.ns.AuraLook.ForUnit = ForUnit
    assert(Look)
    T.release("nameplate21")
end

-- A2: a later frame's new row builds only that row; the rows already built and the waiting ones stay as they are
do
    local p = NP.Build(env.UIParent, false)
    p.kind, p.tdb = "enemyNpc", NP.TypeDB("enemyNpc", true)
    NP.RowQueue.done, NP.RowQueue.at = 0, nil   -- (a new frame)
    p.claimUnit = "nameplate22"
    NP.Layout(p)
    p.claimUnit = nil
    local built, waiting = {}, 0
    for place, entry in pairs(p.auras) do
        if entry.all then built[place] = entry elseif entry.waiting then waiting = waiting + 1 end
    end
    assert(next(built) and waiting >= 2, "one row built in the layout's frame, the rest waiting")
    local begun = {}
    local Begin = T.ns.AuraGroups.Begin
    T.ns.AuraGroups.Begin = function(entry) begun[entry] = true return Begin(entry) end
    T.ui.time = (T.ui.time or 0) + 1
    NP.RowQueue.done, NP.RowQueue.at = 0, nil   -- (a new frame)
    p.unit = "nameplate22"   -- (the queue runs only for a held plate)
    NP.MoreRows(p)
    p.unit = nil
    T.ns.AuraGroups.Begin = Begin
    for _, entry in pairs(built) do assert(not begun[entry], "a row already built is left as it is") end
    local n, still = 0, 0
    for entry in pairs(begun) do n = n + 1 assert(entry.all and not entry.waiting) end
    for _, entry in pairs(p.auras) do if entry.waiting then still = still + 1 end end
    assert(n == 1 and still == waiting - 1, "one new row; the others still wait: " .. n .. " " .. still)
end

-- Smooth Animated Bars with Name Only: a fight turns the plate whole, and its bar is handed over for the first time
-- then. The plate must keep its place on the game plate (12-23: it lost its anchor and wasn't drawn at all)
do
    if not NP.Sab then T.ui:load("Modules/NameplateExtras.lua", T.ns) end
    local bars = {}
    local savedSAB, savedAttack = T.ns.SAB, env.UnitCanAttack
    T.ns.SAB = { owned = {}, MIN_HEIGHT = 6, TrailChanged = function() end }
    env.UnitCanAttack = function() return true end
    env.SmoothAnimatedBars = {
        apiVersion = 2, IsEnabled = function() return true end, RegisterCallback = function() end,
        AddBar = function(bar, token) bars[bar] = token return true end,
        RemoveBar = function(bar) bars[bar] = nil return true end,
    }
    env.SmoothAnimatedBarsDB = { global = { plateHealth = true } }
    local plate = GamePlate("nameplate24")
    local db = T.ns.db.profile.nameplates
    db.types = db.types or {}
    db.types.enemyNpc = { preset = "custom", custom = { plate = "name" } }
    NP:Refresh()
    local full, ShowsFull = false, NP.ShowsFull
    NP.ShowsFull = function(kind, p) if full then return true end return ShowsFull(kind, p) end
    T.claim("nameplate24")
    local p = assert(T.parts(plate))
    p.sabMade = nil
    assert(p.nameOnly and not bars[p.health], "Name Only: no bar to hand over")
    for _, readable in ipairs({ true, false }) do
        p.sabMade = nil
        local measure = p.health.GetWidth
        if not readable then p.health.GetWidth = function() return 0 end end
        full = true
        NP.LayOutHeld(p)
        local point, relative = p.root:GetPoint(1)
        assert(point == "CENTER" and relative == plate, "the whole plate stands on its game plate")
        assert(p.holder:GetParent() == plate and p.holder:IsShown() and p.root:IsShown() and p.health:IsShown(), "and shows")
        if readable then assert(bars[p.health] == "nameplate24", "with the liquid") end
        p.health.GetWidth = measure
        full = false
        NP.LayOutHeld(p)
        assert(p.nameOnly and select(2, p.root:GetPoint(1)) == plate, "and Name Only again")
    end
    -- handed over once: the next fights switch in place
    p.sabMade = true
    local parked, Park = 0, NP.Park
    NP.Park = function(...) parked = parked + 1 return Park(...) end
    full = true
    NP.LayOutHeld(p)
    assert(parked == 0 and select(2, p.root:GetPoint(1)) == plate, "in place from then on")
    NP.Park, NP.ShowsFull = Park, ShowsFull
    T.release("nameplate24")
    db.types.enemyNpc = nil
    env.SmoothAnimatedBars, env.SmoothAnimatedBarsDB = nil, nil
    T.ns.SAB, env.UnitCanAttack = savedSAB, savedAttack
    NP:Refresh()
end

-- L1 / N1: Name Only <-> whole plate switched in place on the game plate (no park, no whole layout)
do
    local plate = GamePlate("nameplate23")
    local db = T.ns.db.profile.nameplates
    db.types = db.types or {}
    db.types.enemyNpc = { preset = "custom", custom = { plate = "name" } }
    NP:Refresh()
    local full = false
    local ShowsFull = NP.ShowsFull
    NP.ShowsFull = function(kind, p) if full then return true end return ShowsFull(kind, p) end
    T.claim("nameplate23")
    local p = assert(T.parts(plate))
    assert(p.nameOnly, "claimed as Name Only")
    do
        local laid, parked, Layout, Park = 0, 0, NP.Layout, NP.Park
        NP.Layout = function(...) laid = laid + 1 return Layout(...) end
        NP.Park = function(...) parked = parked + 1 return Park(...) end
        full = true
        NP.LayOutHeld(p)
        assert(laid == 0 and parked == 0, "switched in place: no park, no whole layout")
        assert(not p.nameOnly and p.layFull and p.health:IsShown() and p.holder:GetParent() == plate, "the whole plate")
        assert(p.border:IsShown() == (p.edgeFile ~= nil), "its border back")
        full = false
        NP.LayOutHeld(p)
        assert(laid == 0 and p.nameOnly and not p.health:IsShown(), "and back to Name Only in place")
        -- settings changed since its layout: the whole layout as before
        NP.Layout, NP.Park = Layout, Park
        local Rel = NP.Layout
        NP.Layout = function(...) laid = laid + 1 return Rel(...) end
        p.layGen = -1
        full = true
        NP.LayOutHeld(p)
        assert(laid == 1, "not laid out for these settings: laid out whole")
        NP.Layout = Rel
    end
    NP.ShowsFull = ShowsFull
    T.release("nameplate23")
    db.types.enemyNpc = nil
    NP:Refresh()
end

-- a target with no plate (yourself, one far away) still counts as a target: the others take Non-Target Scale
do
    local db = T.ns.db.profile.nameplates
    local other, none = db.notTargetScale, db.noTargetScale
    db.notTargetScale, db.noTargetScale = 0.5, 1
    NP:Refresh()
    local Exists, target = env.UnitExists, false
    env.UnitExists = function(unit) if unit == "target" then return target end return Exists(unit) end
    local one, two = GamePlate("nameplate31"), GamePlate("nameplate32")
    T.claim("nameplate31")
    local p = assert(T.parts(one))
    local function Target(on)
        target = on
        NP:OnEvent("PLAYER_TARGET_CHANGED")
        Flush()
    end
    Target(false)
    assert(p.scaleNow == 1, "no target: No Target Scale")
    Target(true)
    assert(p.scaleNow == 0.5, "a target with no plate: Non-Target Scale")
    Target(false)
    assert(p.scaleNow == 1, "and back")
    -- a plate used again: what the last unit's plate saw is not kept
    T.release("nameplate31")
    target = true
    T.claim("nameplate31")
    p = assert(T.parts(one))
    assert(p.scaleNow == 0.5, "claimed with a target")
    Target(false)
    assert(p.scaleNow == 1, "the first change after a claim counts")
    T.release("nameplate31")
    -- your action target's plate, claimed in the same frame as another one before it
    local Get, soft = env.C_NamePlate.GetNamePlateForUnit, nil
    env.C_NamePlate.GetNamePlateForUnit = function(unit)
        if unit == "softenemy" then return soft end
        return Get(unit)
    end
    T.ui.time = (T.ui.time or 0) + 1
    T.claim("nameplate31")
    soft = two
    T.claim("nameplate32")
    assert(T.parts(two).softShown, "the action target's plate is marked")
    env.C_NamePlate.GetNamePlateForUnit = Get
    T.release("nameplate31")
    T.release("nameplate32")
    env.UnitExists = Exists
    db.notTargetScale, db.noTargetScale = other, none
    NP:Refresh()
end

-- a held plate laid out again: a dead mob's stays hidden, DoesItDie's bar comes back, and your target's thin
-- outline (Border: None) is not drawn round a Name Only plate
do
    local db = T.ns.db.profile.nameplates
    db.types = db.types or {}
    db.types.enemyNpc = { preset = "custom", custom = { plate = "name", border = "None" } }
    NP:Refresh()
    env.DoesItDie = {}
    local plate = GamePlate("nameplate33")
    local full, ShowsFull = false, NP.ShowsFull
    NP.ShowsFull = function(kind, p) if full then return true end return ShowsFull(kind, p) end
    T.claim("nameplate33")
    local p = assert(T.parts(plate))
    for _, whole in ipairs({ false, true }) do
        full = true
        if whole then p.layGen = -1 end   -- (parked and laid out whole)
        NP.LayOutHeld(p)
        assert(plate.FlareUI_DieHealth and plate.FlareUI_DieHealth:IsShown(), "DoesItDie's bar shows with the plate")
        full = false
        NP.LayOutHeld(p)
    end
    p.targetShown = nil
    NP.UpdateTarget(p, plate)
    assert(p.nameOnly and not p.edgeFile and p.targetShown and not p.outline:IsShown(), "no box round the name")
    env.UnitIsDead = function() return true end
    NP.UpdateDead(p)
    assert(not p.root:IsShown(), "dead: hidden")
    for _, whole in ipairs({ false, true }) do
        full = true
        if whole then p.layGen = -1 end
        NP.LayOutHeld(p)
        assert(not p.root:IsShown(), "still hidden after the switch")
        full = false
        NP.LayOutHeld(p)
        assert(not p.root:IsShown(), "and after the switch back")
    end
    env.UnitIsDead = function() return false end
    NP.UpdateDead(p)
    assert(p.root:IsShown(), "alive: shown")
    NP.ShowsFull, env.DoesItDie = ShowsFull, nil
    T.release("nameplate33")
    db.types.enemyNpc = nil
    NP:Refresh()
end

-- a plate let go with aura rows still waiting: the rest are built by its next claim
do
    local plate = GamePlate("nameplate34")
    T.claim("nameplate34")
    local p = assert(T.parts(plate))
    assert(p.auras, "a whole plate has rows")
    local entry = p.auras.buffs
    entry.all, entry.waiting = nil, true
    NP.QueueRows(p)
    T.release("nameplate34")
    T.ui.time = (T.ui.time or 0) + 1
    NP.RowQueue.driver:RunScript("OnUpdate", 0)
    assert(p.warmPending, "marked: rows missing")
    T.claim("nameplate34")
    assert(T.parts(plate) == p, "the same plate")
    for _ = 1, 6 do
        T.ui.time = T.ui.time + 1
        NP.RowQueue.driver:RunScript("OnUpdate", 0)
    end
    for place, e in pairs(p.auras) do assert(not e.waiting, place .. " is built") end
    T.release("nameplate34")
end

-- a mob whose level or kind comes late takes its mob type colour then
do
    local db = T.ns.db.profile.nameplates
    db.types = db.types or {}
    db.types.enemyNpc = { preset = "custom", custom = { plate = "bar", colorElite = true, mobTypesWhere = "everywhere" } }
    NP:Refresh()
    local plate = GamePlate("nameplate35")
    T.claim("nameplate35")
    local p = assert(T.parts(plate))
    Flush()
    local Class, BarColor, painted = env.UnitClassification, NP.BarColor, nil
    env.UnitClassification = function() return "elite" end
    NP.BarColor = function(q, r, g, b) if q == p then painted = { r, g, b } end return BarColor(q, r, g, b) end
    p.events:RunScript("OnEvent", "UNIT_CLASSIFICATION_CHANGED", "nameplate35")
    Flush()
    local want = NP.Color("elite")
    assert(painted and painted[1] == want[1] and painted[2] == want[2] and painted[3] == want[3], "the elite colour")
    NP.BarColor, env.UnitClassification = BarColor, Class
    T.release("nameplate35")
    db.types.enemyNpc = nil
    NP:Refresh()
end

assert(#T.errors == 0, tostring(T.errors[1]))
print("PASS: nameplate pass 2: lifted draw order, unanchored spares, quiet Blizzard parts, kept looks, threat colour, switch in place")
