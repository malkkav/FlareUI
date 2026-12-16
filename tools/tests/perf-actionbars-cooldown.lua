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
ns.OwnBars.Active = function() return false end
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
print("PASS: own bars' cooldown pass runs on the action bar cooldown event only; dim and Flash When Ready follow it")
