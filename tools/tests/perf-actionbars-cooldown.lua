-- Own bars' cooldown pass (the whole ActionBars module): it runs on the action bar cooldown event only,
-- as Blizzard's buttons do, not on the spell cooldown event too; the dim and Flash When Ready still follow it.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true, colors = { enableRange = true } }
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db, fcm = { bars = {} } }, global = {} },
    BORDER_COLOR = { r = 0.6, g = 0.5, b = 0.3, a = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    BorderEdgeSize = function(_, size) return size end,
    FCMActive = function() return false end,
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
}
function ns.db.RegisterCallback() end
local ace = { Embed = noop }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function(_, kind, file) return kind .. "/" .. file end } end
    if name == "FlareEditMode" then return { SettingType = { Slider = 1 } } end
    if name == "AceEvent-3.0" or name == "AceTimer-3.0" or name == "AceHook-3.0" then return ace end
    error("unexpected library " .. name)
end
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.UnitClass = function() return "Warrior", "WARRIOR" end
env.Enum = { EditModeBagsSetting = { Size = 1 } }
env.RegisterStateDriver = noop
env.print = noop
env.canaccessvalue = function() return true end

-- the game's cooldown reads: slot 5 holds spell 100; its cooldown is set by each step below
local cd = { isActive = false, isOnGCD = false, startTime = 0, duration = 0 }
local reads = 0
env.C_ActionBar = {
    HasAction = function(slot) return slot == 5 end,
    GetActionCooldown = function() reads = reads + 1; return cd end,
}
env.GetActionInfo = function() return "spell", 100 end
env.C_LevelLink = { IsActionLocked = function() return false end }
env.C_Spell = {
    GetSpellName = function() return nil end,
    GetSpellCooldown = function() return { isActive = false, startTime = 0, duration = 0 } end,
}

-- every frame made is kept, to find the cooldown watcher; the ready burst's template gets its animation
local frames, bursts = {}, 0
local create = env.CreateFrame
env.CreateFrame = function(kind, name, parent, template)
    local frame = create(kind, name, parent, template)
    frames[#frames + 1] = frame
    if template == "ActionButtonSpellAlertTemplate" then
        frame.ProcStartAnim = { SetScript = noop, Stop = noop, Play = function() bursts = bursts + 1 end }
    end
    return frame
end

setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)
ui:load("Modules/ActionBars.lua", ns)
local bars = assert(ns.ActionBars)

-- one own button on bar 1, plus 11 empty slots
local button = env.CreateFrame("Button", nil, env.UIParent)
button.icon = button:CreateTexture()
button.action = 5
local own = { button }
for i = 2, 12 do
    local empty = env.CreateFrame("Button", nil, env.UIParent)
    empty.icon, empty.action = empty:CreateTexture(), 100 + i
    own[i] = empty
end
ns.OwnBars = { Buttons = function(key) return key == "bar1" and own or nil end }

bars.WatchOwnCooldowns()
local watcher
for _, frame in ipairs(frames) do
    if frame:IsEventRegistered("ACTIONBAR_UPDATE_COOLDOWN") then watcher = frame end
end
assert(watcher, "the own bars' pass listens to the action bar cooldown event")
assert(not watcher:IsEventRegistered("SPELL_UPDATE_COOLDOWN"), "and not to the spell cooldown event")
bars.WatchOwnCooldowns()   -- (each Refresh asks again)
assert(not watcher:IsEventRegistered("SPELL_UPDATE_COOLDOWN"), "asked again: still not the spell event")
local function fire() watcher:GetScript("OnEvent")(watcher, "ACTIONBAR_UPDATE_COOLDOWN") end

-- a real cooldown starts: the button dims (Status Colours On Cooldown)
ui.time = 100
cd.isActive, cd.isOnGCD, cd.startTime, cd.duration = true, false, 100, 30
reads = 0
fire()
assert(reads == 1, "one cooldown read: the button with an action")
assert(button.FlareUI_OnCD == 100 and button.FlareUI_Dimmed, "a real cooldown dims the button")

-- the global cooldown alone never dims
button.FlareUI_OnCD, button.FlareUI_Dimmed = nil, nil
cd.isOnGCD, cd.duration = true, 1.5
fire()
assert(not button.FlareUI_OnCD and not button.FlareUI_Dimmed, "the global cooldown does not dim")
cd.isOnGCD = false
fire()
assert(not button.FlareUI_OnCD, "a cooldown of 2 seconds or less counts as the global one")

-- the real cooldown again, then it ends: the dim goes, and Flash When Ready bursts
db.flashReady = true
cd.duration = 30
fire()
assert(button.FlareUI_Dimmed, "dimmed again")
ui.time = 131
cd.isActive, cd.startTime, cd.duration = false, 0, 0
fire()
assert(not button.FlareUI_OnCD and not button.FlareUI_Dimmed, "ready: the dim goes")
assert(bursts == 1, "Flash When Ready plays its burst when the cooldown ends")

-- Status Colours and Flash When Ready off: no cooldown reads at all
db.flashReady, db.colors.enableRange = nil, false
reads = 0
fire()
assert(reads == 0, "nothing watched: no reads")

-- Blizzard's bars 1-8, parked while the own bars are on: the global hook reads nothing for them; the
-- extra action button keeps it, and so do they with the own bars off (12-14 research, AB2)
db.colors.enableRange = true
local function blizzard(name)
    local b = env.CreateFrame("Button", name, env.UIParent)
    b.icon, b.action = b:CreateTexture(), 5
    return b
end
local twin, multi, five, extra = blizzard("ActionButton3"), blizzard("MultiBarBottomLeftButton7"), blizzard("MultiBar5Button2"), blizzard("ExtraActionButton1")
cd.isActive, cd.isOnGCD, cd.startTime, cd.duration = true, false, 200, 30
ns.OwnBars.Active = function() return true end
reads = 0
for _, b in ipairs({ twin, multi, five }) do bars.OnUpdateCooldown(b) end
assert(reads == 0 and not twin.FlareUI_OnCD, "own bars on: the parked bars 1-8 read no cooldown")
bars.OnUpdateCooldown(extra)
assert(reads == 1 and extra.FlareUI_OnCD, "the extra action button is still watched")
bars.OnUpdateCooldown(button)
assert(reads == 2, "and the own buttons")
-- (own bars stay on for a session once built: a new session, with the remembered answers dropped)
ns.OwnBars.Active = function() return false end
bars.ownBarsOn, bars.parkedSet = nil, {}
bars.OnUpdateCooldown(twin)
assert(reads == 3 and twin.FlareUI_OnCD, "own bars off: Blizzard's bar 1 is watched again")

-- Blizzard's parked bar 1 redraws its dividers on every slot change: not tinted while the own bars are on
local tinted = 0
local tintRegions = bars.TintRegions
bars.TintRegions = function(...) tinted = tinted + 1 return tintRegions(...) end
local divider = env.CreateFrame("Frame", nil, env.UIParent)
env.MainActionBar = env.CreateFrame("Frame", "MainActionBar", env.UIParent)
env.MainActionBar.BorderArt = env.MainActionBar:CreateTexture()
env.MainActionBar.HorizontalDividersPool = { EnumerateActive = function() return next, { [divider] = true } end }
env.MainActionBar.UpdateDividers = noop
ns.OwnBars.Active = function() return true end
bars.TintMainBar()
env.MainActionBar:UpdateDividers()
assert(tinted == 0, "own bars on: the parked bar 1 is not tinted")
ns.OwnBars.Active = function() return false end
bars.ownBarsOn = nil   -- (a new session)
env.MainActionBar:UpdateDividers()
assert(tinted == 1, "own bars off: its dividers are tinted after each redraw")
bars.TintRegions = tintRegions

-- (12-16, audit C4) the global cooldown is read once a frame for every button that asks
do
    local reads, real = 0, env.C_Spell.GetSpellCooldown
    env.C_Spell.GetSpellCooldown = function(id, ...) if id == ns.GCD_SPELL then reads = reads + 1 end return real(id, ...) end
    ns.gcdSeen.at = nil
    for _ = 1, 4 do ns.GcdInfo() end
    assert(reads == 1, "one read a frame")
    ui.time = (ui.time or 0) + 1
    ns.GcdInfo()
    assert(reads == 2, "the next frame reads again")
    env.C_Spell.GetSpellCooldown = real
end
-- (12-17, D4 + player log: IsParkedTwin 11116 calls, OwnBarsOn 4880 in one fight) a parked button is known at once;
-- whether our bars are on is asked once a session
do
    local asked = 0
    ns.OwnBars.Active = function() asked = asked + 1 return true end
    bars.ownBarsOn, bars.parkedSet = nil, {}
    local parked = blizzard("ActionButton9")
    assert(bars.IsParkedTwin(parked) and bars.parkedSet[parked], "parked: remembered")
    for _ = 1, 20 do bars.OwnBarsOn() bars.IsParkedTwin(extra) end
    assert(asked == 1, "our bars on: asked once, got " .. asked)
    ns.OwnBars.Active = function() error("asked again") end
    bars.ownBarsOn = nil
    assert(not bars.IsParkedTwin(extra), "a button known not to be one: no question asked")
    bars.ownBarsOn = true
    reads = 0
    bars.OnUpdateCooldown(parked)
    assert(reads == 0, "the cooldown hook reads nothing for a parked button")
    local touched
    local proxy = setmetatable({}, { __index = function(_, k) touched = k end })
    bars.parkedSet[proxy] = true
    bars.OnUpdateCooldown(proxy)
    assert(touched == nil, "left on its first line, nothing of the button read (got " .. tostring(touched) .. ")")
    bars.parkedSet = {}
end

-- (12-17, D1/D3) the fallback cooldown frame skips an own button out of sight: the library redraws it as it shows
do
    db.colors.enableRange = true
    ns.OwnBars.Active = function() return true end
    cd.isActive, cd.startTime, cd.duration = true, 300, 30
    button:Hide()
    reads = 0
    fire()
    assert(reads == 0, "hidden: no cooldown read")
    button:Show()
    fire()
    assert(reads == 1, "shown: read again")
end

-- (12-17, D7) the next-frame passes skip a button out of sight that is painted again as it shows
do
    local painted = {}
    local paint = bars.PaintEquipped
    bars.PaintEquipped = function(b) painted[b] = (painted[b] or 0) + 1 end
    bars.ForgetButtons()
    button.flareBar = "bar1"
    button:Hide()
    assert(bars.Dormant(button), "an own button out of sight is dormant")
    local plain = env.CreateFrame("Button", nil, env.UIParent)
    plain:Hide()
    assert(not bars.Dormant(plain), "a button nothing repaints on show is never skipped")
    bars.PaintEquippedAll()
    assert(not painted[button] and painted[own[2]] == 1, "Equipped Item Border: the hidden button skipped")
    button:Show()
    bars.PaintEquippedAll()
    assert(painted[button] == 1, "and painted once in sight")
    bars.PaintEquipped = paint
    -- a bar back in sight asks for one full Active Highlight pass
    bars.activeAll = false
    local queued = 0
    local queue = bars.QueueActive
    bars.QueueActive = function() queued = queued + 1 end
    bars.ShownAgain()
    assert(bars.activeAll and queued == 1, "shown again: a full pass queued")
    bars.QueueActive = queue
    button.flareBar = nil
end

-- (12-17, D8) own bars off: a Blizzard button out of sight is painted as it shows, not on each update
do
    bars.ownBarsOn, bars.parkedSet = nil, {}
    ns.OwnBars.Active = function() return false end
    local bar = env.CreateFrame("Frame", nil, env.UIParent)
    local b = env.CreateFrame("Button", "MultiBarLeftButton4", bar)
    b.icon, b.action, b.HotKey = b:CreateTexture(), 40, b:CreateFontString()
    local equipped = 0
    local paint = bars.PaintEquipped
    bars.PaintEquipped = function() equipped = equipped + 1 end
    b.Update = noop
    b.FlareUI_ShowRepaint = true
    b:HookScript("OnShow", bars.RepaintShown)
    bar:Hide()
    assert(bars.Dormant(b), "its bar switched off: dormant")
    local queue, queued = bars.QueueActive, 0
    bars.QueueActive = function() queued = queued + 1 end
    bar:Show()
    b:RunScript("OnShow")   -- (the client runs a child's OnShow as its parent shows)
    assert(equipped == 1 and queued == 1, "shown: painted, and a full Active Highlight pass")
    bars.QueueActive, bars.PaintEquipped = queue, paint
end
-- (12-17 pass 2) the own bars' cooldown pass
do
    db.colors.enableRange, db.flashReady = true, nil
    ns.OwnBars.Active = function() return true end
    bars.ownBarsOn, bars.parkedSet = nil, {}
    local OB = ns.OwnBars
    -- C1: in the library's pass the cooldown it just read is used, not read again
    button.flareBar = "bar1"
    cd.isActive, cd.isOnGCD, cd.startTime, cd.duration = true, false, 400, 30
    OB.cdInPass, OB.cdStamp, OB.cdLive = true, 7, false
    button.flareCDStamp, button.flareCDInfo, button.FlareUI_OnCD = 7, cd, nil
    reads = 0
    bars.OnUpdateCooldown(button)
    assert(reads == 0 and button.FlareUI_OnCD, "the pass's own read")
    assert(OB.cdLive == true, "a real cooldown keeps the pass awake")
    button.flareCDStamp = 6
    bars.OnUpdateCooldown(button)
    assert(reads == 1, "an older read: asked again")
    OB.cdInPass = false
    button.flareCDStamp = 7
    bars.OnUpdateCooldown(button)
    assert(reads == 2, "outside the pass: asked")
    -- C7: one answer a pass for whether anything watches cooldowns
    assert(bars.CooldownWatched() == true, "Status Colours on")
    db.colors.enableRange = false
    assert(bars.CooldownWatched() == false, "all off")
    db.flashReady = true
    assert(bars.CooldownWatched() == true, "Flash When Ready on")
    db.flashReady, db.colors.enableRange = nil, true
    -- V1: an own button asks its bar's flag
    button:Hide()
    OB.InSight = function() return true end
    assert(not bars.Dormant(button), "its bar's flag says in sight")
    OB.InSight = function() return false end
    button:Show()
    assert(bars.Dormant(button), "its bar's flag says hidden")
    OB.InSight = nil
    -- C9/G4: the 0.1 s look after a cooldown ends is one function per button, made once
    button.cooldown = env.CreateFrame("Cooldown", nil, button)
    env.C_ActionBar.IsUsableAction = function() return true, false end
    pcall(bars.OwnButtonUpdated, button)   -- (only its cooldown hook matters here)
    button.FlareUI_OnCD = 400
    ui.timers = {}
    button.cooldown:RunScript("OnCooldownDone")
    local first = button.FlareUI_CDLater
    button.FlareUI_OnCD = 400
    button.cooldown:RunScript("OnCooldownDone")
    assert(first and button.FlareUI_CDLater == first, "made once")
    local found = 0
    for _, t in ipairs(ui.timers) do if t.callback == first then found = found + 1 end end
    assert(found == 2, "the same function each time")
    button.flareBar = nil
    -- G1: the Active Highlight's timers are named functions
    db.activeHighlight = true
    ui.timers = {}
    bars.QueueActive()
    assert(#ui.timers == 2 and ui.timers[1].callback == bars.ActiveNext and ui.timers[2].callback == bars.ActiveLater)
    ui:flushTimers()
    -- G2: one table of form names, kept
    local forms = bars.formNames
    bars.activeAll = true
    bars.QueueActive()
    ui:flushTimers()
    assert(bars.formNames == forms, "the same table")
    db.activeHighlight = nil
    -- G3: the key text timers too
    ui.timers = {}
    bars:OnBindingsUpdate()
    assert(#ui.timers == 2 and ui.timers[1].callback == bars.ExtraKeysNext and ui.timers[2].callback == bars.KeysNext)
    ui.timers = {}
    -- A3: a loading screen between zones skips the settings-time art; the late text passes come once a session
    local zoned = {}
    local refresh = bars.Refresh
    bars.Refresh = function(_, event, zoning) zoned[#zoned + 1] = zoning == true end
    bars.enteredWorld = nil
    bars:OnEnteringWorld("PLAYER_ENTERING_WORLD", true, false)
    assert(zoned[1] == false and #ui.timers == 2 and ui.timers[1].callback == bars.LateTexts, "login: in full, two text passes")
    ui.timers = {}
    bars:OnEnteringWorld("PLAYER_ENTERING_WORLD", false, false)
    assert(zoned[2] == true and #ui.timers == 0, "a zone change: light, no text passes")
    bars:OnEnteringWorld("PLAYER_ENTERING_WORLD", false, true)
    assert(zoned[3] == false, "a /reload: in full")
    bars.Refresh = refresh
end
print("PASS: own bars' cooldown pass runs on the action bar cooldown event only; dim and Flash When Ready follow it")
