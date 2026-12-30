-- Run from the repository root: luajit tools/tests/scrolling-text.lua
-- Scrolling Combat Text (Modules/ScrollingText.lua): which box a message goes to, its words and colours
-- with readable and secret values, Edit Mode's rows and samples, the low warnings, and Blizzard's switch
-- turned on with it and put back without it.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env

-- a secret: no comparing, no joining, only shown whole
local function boom() error("a secret was read") end
local Secret = { __eq = boom, __lt = boom, __le = boom, __concat = boom, __add = boom, __unm = boom,
                 __tostring = function(s) return rawget(s, "shown") end }
local function secret(value) return setmetatable({ shown = tostring(value) }, Secret) end
local function isSecret(v) return getmetatable(v) == Secret end
env.canaccessvalue = function(v) return not isSecret(v) end
env.issecretvalue = isSecret
env.BreakUpLargeNumbers = function(v)
    if isSecret(v) then return secret(v.shown) end
    return (tostring(v):reverse():gsub("(%d%d%d)(%d)", "%1,%2"):reverse())
end
env.C_StringUtil = {
    TruncateWhenZero = function(v) return secret(v.shown == "0" and "" or v.shown) end,
    WrapString = function(v, before, after) return secret(v.shown == "" and "" or before .. v.shown .. after) end,
}

local Widget = getmetatable(env.CreateFrame("Frame")).__index
Widget.SetTextHeight = function(self, h) self.textHeight = h end
Widget.SetFormattedText = function(self, format, ...)
    local args = { ... }
    for i = 1, select("#", ...) do
        if isSecret(args[i]) then args[i] = args[i].shown end
    end
    self:SetText(format:format(unpack(args, 1, select("#", ...))))
end

local cvars = { enableFloatingCombatText = "0" }
local shows = { floatingCombatTextDodgeParryMiss_v2 = true, floatingCombatTextDamageReduction_v2 = true,
                floatingCombatTextEnergyGains_v2 = true, floatingCombatTextCombatState_v2 = true,
                floatingCombatTextRepChanges_v2 = true, floatingCombatTextReactives_v2 = true,
                floatingCombatTextAuras_v2 = true, floatingCombatTextHonorGains_v2 = true }
env.GetCVar = function(name) return cvars[name] end
env.SetCVar = function(name, value) cvars[name] = value end
env.C_CVar = { GetCVarBool = function(name)
    if cvars[name] then return cvars[name] == "1" end
    return shows[name] or false
end }
env.CombatTextFont = { name = "CombatTextFont" }
env.CombatText = env.CreateFrame("Frame", "CombatText")
local R, P, G = { 1, 0.1, 0.1 }, { 0.79, 0.3, 0.85 }, { 0.1, 1, 0.1 }
local function info(c, cvar) return { r = c[1], g = c[2], b = c[3], cvar = cvar, show = not cvar and 1 or nil } end
local REDUCE, MISS = "floatingCombatTextDamageReduction_v2", "floatingCombatTextDodgeParryMiss_v2"
env.CombatTextTypeInfo = {
    DAMAGE = info(R), DAMAGE_CRIT = info(R), SPELL_DAMAGE = info(P), DODGE = info(R, MISS), SPELL_MISS = info(P, MISS),
    ABSORB = info(R, REDUCE), BLOCK = info(R, REDUCE), SPELL_RESIST = info(P, REDUCE),
    HEAL = info(G), HEAL_CRIT = info(G), PERIODIC_HEAL = info(G), HEAL_ABSORB = info(G), ABSORB_ADDED = info(G),
    ENERGIZE = info(R, "floatingCombatTextEnergyGains_v2"), SPELL_ACTIVE = info(R, "floatingCombatTextReactives_v2"),
    SPELL_AURA_END = info(G, "floatingCombatTextAuras_v2"), FACTION = info(R, "floatingCombatTextRepChanges_v2"),
    HONOR_GAINED = info(R, "floatingCombatTextHonorGains_v2"), ENTERING_COMBAT = info(R, "floatingCombatTextCombatState_v2"),
    LEAVING_COMBAT = info(R, "floatingCombatTextCombatState_v2"), HEALTH_LOW = info(R, "floatingCombatTextLowManaHealth_v2"),
    INTERRUPT = { r = 1, g = 1, b = 1 },
}
env.COMBAT_TEXT_DODGE, env.COMBAT_TEXT_MISS, env.COMBAT_TEXT_ABSORB = "Dodge", "Miss", "Absorb"
env.SPELL_MISS = "wrong word"
env.BLOCK_TRAILER, env.ABSORB_TRAILER, env.RESIST_TRAILER = "(%d blocked)", "(%1$d absorbed)", "(%d resisted)"
env.AURA_END, env.COMBAT_TEXT_HONOR_GAINED = "<%s> fades", "Honor %s"
env.ENTERING_COMBAT, env.LEAVING_COMBAT = "Entering Combat", "Leaving Combat"
env.HEALTH_LOW, env.MANA_LOW, env.MANA, env.RAGE = "Low Health", "Low Mana", "Mana", "Rage"
env.PowerBarColor = { MANA = { r = 0, g = 0, b = 1 }, RAGE = { r = 1, g = 0, b = 0 } }
local power, dead = "MANA", false
env.UnitPowerType = function() return 0, power end
env.UnitName = function() return "Me" end
env.UnitIsDeadOrGhost = function() return dead end
env.UnitHasVehicleUI = function() return false end
env.UnitHealthPercent = function(_, _, curve) return curve.health or 1 end
env.UnitPowerPercent = function() return 0.5 end
env.Enum = env.Enum or {}
env.Enum.LuaCurveType, env.Enum.PowerType = { Step = 1 }, { Mana = 0 }
env.C_CurveUtil = { CreateCurve = function()
    return { points = {}, SetType = function() end, AddPoint = function(self, x, y) self.points[#self.points + 1] = { x, y } end }
end }
local current, active = {}, nil
env.C_CombatText = { GetCurrentEventInfo = function() return unpack(current, 1, 3) end, SetActiveUnit = function(u) active = u end }
env.C_Spell = { GetSpellName = function() return "Clearcasting" end }
local tick, cancelled
env.C_Timer = { NewTicker = function(_, fn) tick = fn; cancelled = false; return { Cancel = function() cancelled = true end } end }
env.EventUtil = { ContinueOnAddOnLoaded = function(_, fn) fn() end }

local callbacks, added, rows = {}, {}, {}
local edit = { SettingType = { Slider = "slider", Dropdown = "dropdown", Checkbox = "checkbox" } }
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(frame, move, default, name) added[#added + 1] = { frame = frame, move = move, default = default, name = name } end
function edit:AddFrameSettings(frame, settings) rows[frame] = settings end
function edit:RegisterCallback(event, fn) callbacks[event] = fn end
env.LibStub = function() return edit end

local editing, login = false, nil
local forced = {}
local db = { enabled = true, scrollingText = true, scrollingTextFont = { face = "", flags = "OUTLINE" } }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {}, TEXT_SCALE = 1,
    db = { profile = { tweaks = db } },
    LayoutHome = function(layouts, name) layouts[name] = layouts[name] or {}; return layouts[name] end,
    EditSections = function()
        local all = {}
        return function(key, items) for _, item in ipairs(items) do item.section = key; all[#all + 1] = item end end, all
    end,
    EditPreviewing = function() return editing end,
    SetFont = function(w, ...) w:SetFont(...) end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    ApplyShadow = function(w, font) w.shadow = font end,
    AfterSettingsLoaded = function(fn) login = fn end,
    Tweaks = { ForcedCVars = function() return forced end },
}
ui:load("Modules/ScrollingText.lua", ns)
local ST = ns.ScrollingText

-- SWITCHES: off, or with Quality of Life off, it doesn't load
assert(ST:ShouldLoad())
db.scrollingText = false
assert(not ST:ShouldLoad())
login()
assert(cvars.enableFloatingCombatText == "0" and forced.combatText == nil, "off: Blizzard's switch is left alone")
db.scrollingText, db.enabled = true, false
assert(not ST:ShouldLoad())
db.enabled = true

-- Blizzard's switch: on with ours, never in a fight, and the old value back with ours off
env.InCombatLockdown = function() return true end
login()
assert(cvars.enableFloatingCombatText == "0", "not in a fight")
env.InCombatLockdown = function() return false end
ui:emit("PLAYER_REGEN_ENABLED")
assert(cvars.enableFloatingCombatText == "1" and forced.combatText == "0", "on after the fight, the old value kept")
db.scrollingText = false
login()
assert(cvars.enableFloatingCombatText == "0" and forced.combatText == nil, "off: the old value is back")
db.scrollingText = true
cvars.enableFloatingCombatText = "1"
login()
assert(forced.combatText == nil, "already on: nothing to put back later")

ST:Init()
assert(not env.CombatText:IsShown(), "Blizzard's column is hidden: no message twice")
assert(active == "player" and #added == 3)
local box = { damage = env.FlareUI_ScrollingText_damage, healing = env.FlareUI_ScrollingText_healing, other = env.FlareUI_ScrollingText_other }
assert(select(4, box.damage:GetPoint()) == -230 and select(4, box.healing:GetPoint()) == 230)
assert(select(5, box.damage:GetPoint()) == -60 and select(5, box.healing:GetPoint()) == -60 and select(5, box.other:GetPoint()) == 172)

-- MESSAGES
local function clear()
    for _, b in pairs(box) do
        local update = b:GetScript("OnUpdate")
        if update then update(b, 10) end
        assert(#b.lines == 0 and b:GetScript("OnUpdate") == nil, "a line ends, and so does the update")
    end
end
local function say(messageType, ...)
    clear()
    current = { ... }
    ui:emit("COMBAT_TEXT_UPDATE", messageType)
    for key, b in pairs(box) do
        if b.lines[1] then return key, b.lines[1]:GetText(), b.lines[1] end
    end
end
local function is(key, text, messageType, ...)
    local k, t, line = say(messageType, ...)
    assert(k == key and t == text, messageType .. ": " .. tostring(k) .. " " .. tostring(t))
    return line
end
-- each with readable values, then secret
for _, wrap in ipairs({ function(v) return v end, secret }) do
    local plain = wrap(1) == 1
    is("damage", plain and "-1,234" or "-1234", "DAMAGE", wrap(1234))
    is("damage", "-50", "SPELL_DAMAGE", wrap(50))
    is("damage", "-30 (20 blocked)", "BLOCK", wrap(30), wrap(20))
    is("damage", "-30 (20 resisted)", "SPELL_RESIST", wrap(30), wrap(20))
    is("damage", plain and "Absorb" or " (20 absorbed)", "ABSORB", wrap(0), wrap(20))
    is("healing", "+300", "HEAL", wrap("Pal"), wrap(300))
    is("healing", "+300 (40 absorbed)", "HEAL_ABSORB", wrap("Pal"), wrap(300), wrap(40))
    is("healing", "+80 (Absorb)", "ABSORB_ADDED", wrap("Pal"), wrap(80))
    is("other", "+25 Mana", "ENERGIZE", wrap(25), wrap("MANA"))
    is("other", "<Overpower>", "SPELL_ACTIVE", wrap("Overpower"))
    is("other", "<Renew> fades", "SPELL_AURA_END", wrap("Renew"))
    is("other", plain and "(Ironforge +10)" or "(Ironforge 10)", "FACTION", wrap("Ironforge"), wrap(10))
    is("other", plain and "Honor +12" or "Honor 12.4", "HONOR_GAINED", wrap(12.4))
end
is("damage", "Dodge", "DODGE")
is("damage", "Miss", "SPELL_MISS")
assert(not say("DAMAGE", 0) and not say("ENERGIZE", 0, "MANA") and not say("INTERRUPT") and not say("NEVER_HEARD_OF"))
-- a power gain that can't be read takes your main power's name; one that can, its own
power = "RAGE"
assert(is("other", "+25 Rage", "ENERGIZE", secret(25), secret("MANA")).textColor[1] == 1)
assert(is("other", "+25 Mana", "ENERGIZE", 25, "MANA").textColor[3] == 1)
-- with energy it may be a combo point: the number alone
power = "ENERGY"
local bare = is("other", "+1", "ENERGIZE", secret(1), secret("COMBO_POINTS"))
assert(bare.textColor[1] == 1 and bare.textColor[2] == 1 and bare.textColor[3] == 1, "no name: white, not Blizzard's blue")
is("other", "", "ENERGIZE", secret(0), secret("ENERGY"))   -- energy already full: no "+0"
power = "MANA"
-- the healer's name, Blizzard's own option; never yours
shows.floatingCombatTextFriendlyHealers_v2 = true
is("healing", "+300 [Pal]", "HEAL", "Pal", 300)
is("healing", "+300", "HEAL", "Me", 300)
is("healing", "+300 [Pal]", "HEAL_CRIT", secret("Pal"), secret(300))
is("healing", "+300 [Pal] (40 absorbed)", "HEAL_ABSORB", secret("Pal"), secret(300), secret(40))
is("healing", "+300", "PERIODIC_HEAL", secret("Pal"), secret(300))
is("healing", "+80 (Absorb) [Pal]", "ABSORB_ADDED", secret("Pal"), secret(80))
-- (Only First Names removed 12-16: the game hides healer names from addons, so it never worked)
do
    for _, item in ipairs(rows[box.healing]) do assert(item.name ~= "Only First Names", "Only First Names is gone") end
    is("healing", "+300 [Anna Smith]", "HEAL", "Anna Smith", 300)
end
shows.floatingCombatTextFriendlyHealers_v2 = nil
-- message types off in Blizzard's Options: nothing, and a partial hit as plain damage
shows[MISS], shows[REDUCE] = nil, nil
assert(not say("DODGE") and not say("BLOCK"))
is("damage", "-30", "BLOCK", secret(30), secret(20))
is("damage", "", "ABSORB", secret(0), secret(20))
assert(not say("ABSORB", 0, 20))
shows[MISS], shows[REDUCE] = true, true
-- combat state: its own events
clear()
ui:emit("PLAYER_REGEN_DISABLED")
assert(box.other.lines[1]:GetText() == "Entering Combat")
cvars.enableFloatingCombatText = "0"
clear()
ui:emit("PLAYER_REGEN_ENABLED")
assert(not box.other.lines[1], "Blizzard's combat text off in Options: ours is silent too")
cvars.enableFloatingCombatText = "1"

-- LINES: Blizzard's font and size, crits bigger and popping, a list without gaps
local line = is("damage", "-5", "DAMAGE", 5)
assert(line.textHeight == 20 and line:GetFontObject() == env.CombatTextFont and not line.font)
assert(line.textColor[1] == 1 and line.textColor[2] == 0.1 and (line:GetPoint()) == "BOTTOM")
ST.Show("DAMAGE", 6)
local function pass(seconds) box.damage:GetScript("OnUpdate")(box.damage, seconds) end
pass(0.02)
assert(line.y > 0 and line.y < 20, "the older line slides")
pass(0.5)
assert(select(5, line:GetPoint()) == 20 and box.damage.lines[2].y == 0, "right against the newer one")
pass(0.5)
assert(select(5, line:GetPoint()) == 20 and line:GetAlpha() == 1, "and stays there")
-- a line that sits still at full alpha isn't placed or faded again each frame
local calls = 0
line.SetPoint = function(self, ...) calls = calls + 1; return Widget.SetPoint(self, ...) end
line.SetAlpha = function(self, ...) calls = calls + 1; return Widget.SetAlpha(self, ...) end
pass(0.01)
assert(calls == 0, "a settled line costs no SetPoint or SetAlpha")
line.SetPoint, line.SetAlpha = nil, nil
ST.Show("DAMAGE_CRIT", 7)
pass(0.4)
assert(line.y == 44 and box.damage.lines[2].y == 24, "a crit's line is taller")
assert(line:GetAlpha() > 0 and line:GetAlpha() < 1, "fading at the end")
-- a burst: past Max Lines, the oldest go
clear()
for i = 1, 20 do ST.Show("DAMAGE", i) end
pass(0.1)
pass(0)
assert(#box.damage.lines == 9 and box.damage.lines[1]:GetText() == "-12", #box.damage.lines)
local made = #box.damage.regions
local crit = is("damage", "-9", "DAMAGE_CRIT", 9)
assert(crit.height == 24 and #box.damage.regions == made, "a line is used again")
box.damage:GetScript("OnUpdate")(box.damage, 0.05)
assert(crit.textHeight == 32)
box.damage:GetScript("OnUpdate")(box.damage, 0.2)
assert(crit.textHeight == 24 and not crit.crit)

-- EDIT MODE: Direction, Alignment, Font Size; the defaults aren't saved
local row = {}
for _, item in ipairs(rows[box.damage]) do row[item.name] = item end
assert(#rows[box.damage] == 8 and row["Font Size"].section == "Text" and row.Direction.section == "Behaviour" and row.Direction.get() == "up" and row.Alignment.get() == "center" and row["Font Size"].get() == 20)
row.Direction.set("Modern", "down")
row.Alignment.set("Modern", "left")
row["Font Size"].set("Modern", 18.2)
assert(db.scrollingTextBoxes.damage.size == 18)
line = is("damage", "-5", "DAMAGE", 5)
assert(line.textHeight == 18 and (line:GetPoint()) == "TOPLEFT")
ST.Show("DAMAGE", 6)
pass(0.19)
assert(select(5, line:GetPoint()) == -18, "down")
assert(is("healing", "+3", "HEAL", "Pal", 3).textHeight == 20, "each box its own size")
row["Font Size"].set("Modern", 20)
assert(db.scrollingTextBoxes.damage.size == nil)
row.Direction.set("Modern", "up")
row.Alignment.set("Modern", "center")
-- Line Gap, Max Lines, Line Time, Fade Time, Drifting Lines
assert(row["Line Gap"].get() == 0 and row["Max Lines"].get() == 9 and row["Line Time"].get() == 1.9)
assert(row["Fade Time"].get() == 0.6 and row["Drifting Lines"].get() == false)
row["Line Gap"].set("Modern", 5)
row["Max Lines"].set("Modern", 2)
row["Line Time"].set("Modern", 4.04)
row["Fade Time"].set("Modern", 0)
assert(db.scrollingTextBoxes.damage.lineTime == 4)
line = is("damage", "-5", "DAMAGE", 5)
ST.Show("DAMAGE", 6)
pass(1)
assert(select(5, line:GetPoint()) == 25 and line:GetAlpha() == 1)
ST.Show("DAMAGE", 7)
pass(0.1)
assert(#box.damage.lines == 3 and line:GetAlpha() > 0 and line:GetAlpha() < 1, "the third goes quickly")
pass(0.1)
assert(#box.damage.lines == 2)
pass(2.7)
assert(box.damage.lines[1]:GetAlpha() == 1, "no fade: there until the end")
pass(0.2)
assert(#box.damage.lines == 1)
row["Max Lines"].set("Modern", 9)
row["Fade Time"].set("Modern", 10)
line = is("damage", "-5", "DAMAGE", 5)
pass(1)
assert(line:GetAlpha() == 0.75, "a fade longer than the line fades all along")
row["Fade Time"].set("Modern", 0.6)
row["Drifting Lines"].set("Modern", true)
line = is("damage", "-5", "DAMAGE", 5)
pass(2)
assert(select(5, line:GetPoint()) == 112.5, "half its time, half the box")
ST.Show("DAMAGE", 6)
ST.Show("DAMAGE", 7)
pass(0.5)
assert(box.damage.lines[2].y - box.damage.lines[3].y >= 25, "drifting lines keep their gap")
for name, value in pairs({ ["Line Gap"] = 0, ["Line Time"] = 1.9, ["Drifting Lines"] = false }) do row[name].set("Modern", value) end
assert(next(db.scrollingTextBoxes.damage) == nil, "back on the defaults: nothing saved")
added[1].move(box.damage, "Modern", "LEFT", 10.4, 5.6)
assert(db.scrollingTextLayouts.damage.Modern.point == "LEFT" and db.scrollingTextLayouts.damage.Modern.x == 10)
callbacks.layout("Modern")
assert((box.damage:GetPoint()) == "LEFT" and (box.healing:GetPoint()) == "CENTER")
-- samples while it is open, and no real message among them
clear()
editing = true
callbacks.enter()
assert(box.damage.lines[1]:GetText() == "-412" and box.healing.lines[1] and box.other.lines[1]:GetText() == "Entering Combat")
for _ = 1, 4 do tick() end
assert(not cancelled)
local count = #box.damage.lines
ui:emit("COMBAT_TEXT_UPDATE", "DAMAGE")
assert(#box.damage.lines == count)
editing = false
tick()
assert(#box.damage.lines == count, "a fight in Edit Mode: samples wait")
callbacks.exit()
assert(cancelled and #box.damage.lines == 0 and #box.other.lines == 0)

-- FONT: a picked one, with its outline and shadow; its strings are never shared with Blizzard's font
db.scrollingTextFont.face = "Arial"
ST:ApplyFont()
line = is("damage", "-5", "DAMAGE", 5)
assert(line.font[1] == "Fonts/Arial" and line.font[2] == 20 and line.font[3] == "OUTLINE" and line.shadow == db.scrollingTextFont)
assert(line ~= crit)
db.scrollingTextFont.face = ""
ST:ApplyFont()
assert(not is("damage", "-5", "DAMAGE", 5).font)

-- LOW HEALTH: always there with its option on, seen through a curve; never while dead
local function warning()
    return ui:find(function(w) return w:GetParent() == box.other and w:GetText() == "Low Health" and w:IsShown() end)
end
ui:emit("UNIT_HEALTH", "player")
assert(not warning())
local unitEvents = { "UNIT_HEALTH", "UNIT_MAXHEALTH", "UNIT_POWER_UPDATE", "UNIT_DISPLAYPOWER" }
for _, event in ipairs(unitEvents) do
    assert(not ST.events.events[event], event .. ": not listened to while Low Health/Mana is off")
end
shows.floatingCombatTextLowManaHealth_v2 = true
ui:emit("CVAR_UPDATE", "floatingCombatTextLowManaHealth_v2", "1")
for _, event in ipairs(unitEvents) do assert(ST.events.events[event], event .. ": listened to once it is on") end
assert(warning():GetAlpha() == 1 and (warning():GetPoint()) == "TOP")
db.scrollingTextFont.face = "Arial"
ST:ApplyFont()
assert(warning().font[1] == "Fonts/Arial")
power = "RAGE"
ui:emit("UNIT_DISPLAYPOWER", "player")
assert(ui:find(function(w) return w:GetText() == "Low Mana" and w:IsShown() end):GetAlpha() == 0)
dead = true
ui:emit("PLAYER_DEAD")
assert(not warning())
-- a vehicle's messages while you are in one
ui:emit("UNIT_ENTERED_VEHICLE", "player", true)
assert(active == "vehicle")
ui:emit("UNIT_EXITING_VEHICLE", "player")
assert(active == "player")
shows.floatingCombatTextLowManaHealth_v2 = false
ui:emit("CVAR_UPDATE", "floatingCombatTextLowManaHealth_v2", "0")
for _, event in ipairs(unitEvents) do assert(not ST.events.events[event], event .. ": dropped once it is off") end

print("PASS: scrolling combat text: boxes, words, secrets, Edit Mode, font, low warnings and Blizzard's switch")
