-- Exercise the Nameplates settings in the real panel while recording module and CVar effects.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local ui, ns = setup()
local E, S = ui.env, ns.Settings
local db = { enabled = true, types = {}, smoothBars = true }
ns.db.profile.nameplates = db
ns.defaults.profile.nameplates = { noTargetScale = 1, targetScale = 1.2, notTargetScale = 0.9, targetAlpha = 1 }
local game = { nameplateShowEnemies = "1", nameplateOccludedAlphaMult = "0.37" }
local function setCVar(key, value) game[key] = tostring(value) end
E.SetCVar = setCVar
E.GetCVarBool = function(key) return game[key] == "1" end
local mask = 0
E.C_CVar = {
    GetCVar = function(key) return game[key] end,
    GetCVarBitfield = function(_, index) return math.floor(mask / 2 ^ (index - 1)) % 2 == 1 end,
}
E.CVarCallbackRegistry = {
    SetCVarBitfieldMask = function(_, key, value) assert(key == "nameplateStackingTypes"); mask = value end,
}
local friendly, held = "000", {}
-- (no Quality of Life: the page must not need it; only its memory of held game settings is shared)
ns.Tweaks = { ForcedCVars = function() return held end }
ns.CastGlowOn = function(value) return value ~= false end
ns.CastGlowDefault = function() return true end
ns.UnitFrames = { Kit = { BuildTextureValues = function()
    return function() return { { value = "FlareUI Flat", text = "Flat" }, { isDivider = true }, { value = "Custom", text = "Custom" } } end
end } }
local defaults = { width = 100, height = 20, typeScale = 100, plate = "bar", level = "box", levelSide = "left", castbar = true,
    castImportant = true, castTargetedFlash = true, kickReady = true, threat = "off", execute = "off", buffs = "all", debuffs = "all",
    groupColor = true, combo = true, auraTimer = "below", targetArrows = "off", nameOnlySize = 100, nameOnlyFull = true }
local types = {}
for key in pairs(defaults) do types[key] = true end
for _, key in ipairs({ "auraRows", "auraTimerColor", "texture", "colorBoss", "border", "questSide" }) do types[key] = true end

local NP = { C = {
    TYPE_KEYS = types, DEFAULT_PRESET = { enemyNpc = "full", friendlyPlayer = "compact" },
    ARROW_ORDER = { "arrow" }, ARROWS = { arrow = { "TestArrow", "left", "Arrow" } }, ARROW_ANGLE = { left = 1.5 },
} }
ns.Nameplates = NP
function NP.ClickThroughTypes() return ns.db.profile.nameplates.clickThrough or "none" end
-- (as the module's, which nameplates-pooled-unitframes.lua tests on live plates)
function NP.QuestSide(db, _, auto)
    local pick = not auto and db and db.questSide
    if pick == "left" or pick == "right" then return pick end
    local mode = db and db.level or "box"
    return ((mode == "box" or mode == "disc") and db.levelSide == "right") and "left" or "right"
end
function NP.NameColorMode(tdb) return tdb.nameColor or (tdb.nameClassColor and "class") or "off" end
function NP.TypeStore(kind)
    db.types[kind] = db.types[kind] or {}
    return db.types[kind]
end
function NP.PresetOf(kind) return NP.TypeStore(kind).preset or NP.C.DEFAULT_PRESET[kind] or "full" end
function NP.SetPreset(kind, preset)
    local own = NP.TypeStore(kind)
    own.preset = preset
    if preset ~= "custom" then own.custom = nil end
end
function NP.TypeSet(kind, key, value)
    local own = NP.TypeStore(kind)
    own.custom = own.custom or {}
    own.preset = "custom"
    own.custom[key] = value
end
function NP.TypeDB(kind)
    local own = NP.TypeStore(kind)
    local values = E.CopyTable(defaults)
    if own.preset == "name" then values.plate = "name" end
    for key, value in pairs(own.custom or {}) do values[key] = value end
    return values
end
function NP.CopyType(kind, from)
    local own = NP.TypeStore(kind)
    own.custom, own.preset = NP.TypeDB(from), "custom"
end
function NP.PresetValue(_, key) return defaults[key] end
function NP.SameValue(a, b)
    if type(a) ~= "table" or type(b) ~= "table" then return a == b end
    for key, value in pairs(a) do if not NP.SameValue(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end
function NP.TextSlots(data) return data.barText and data.barText.health or { left = {}, middle = {}, right = {} } end
function NP.NameAbovePick(data) return data.nameAbove end
-- A pending profile can enable quest marks while the active plates still have them off.
local previewQuest
function NP.Refresh() previewQuest = S:GetPath("nameplates.questMarks") end
function NP.FriendlyHeld() return held.combatFriendly end
function NP.FriendlyPicks() return friendly end
function NP.SetFriendlyPicks(value) friendly = value end
function NP.FriendlyChoice() return held.combatFriendly or friendly end
function NP.SetFriendlyChoice(value) if held.combatFriendly then held.combatFriendly = value else friendly = value end end
local combatApplied = 0
function NP.ApplyCombatShow() combatApplied = combatApplied + 1 end
function NP.QuestOn(preview) return preview and previewQuest or false end
function NP.CreateSample(parent) return E.CreateFrame("Frame", nil, parent) end
function NP.DrawSample(frame, states) frame.states = states; return 150, 60 end
function NP.SampleHit(frame) frame.hits = (frame.hits or 0) + 1 end
function NP.TestMode(active, kind, full) NP.testing, NP.testedKind, NP.fullTest = active, kind, full end

ui:load("Modules/BarText.lua", ns)
S:Module{ key = "about", group = "top" }
ui:load("Settings/Pages/Nameplates.lua", ns)
ui:load("Settings/PadNav.lua", ns)
ui:load("Settings/Panel.lua", ns)
local P = ns.SettingsPanel
P:Open("np")
-- the tab row in two labelled groups
local function label(text) return ui:find(function(w) return w.GetText and w:GetText() == text and w:IsShown() end) end
assert(label("This Plate Type") and label("All Nameplates"), "the two tab group labels")
local function row(key) return assert(S.rows["np." .. key], key) end
local function set(key, value) row(key):Set(value) end
local function widgetFor(key)
    return assert(ui:find(function(w) return w.row == row(key) and w:IsVisible() end), key)
end
local side = assert(ui:find(function(w) return w.unitGroup ~= nil end))
assert(side:IsVisible() and side.sample.kind == "enemyNpc" and side.sample.states.cast and side.sample.states.important)
assert(not side.sample.states.threat and not side.undo:IsEnabled() and not side.reset:IsEnabled())
side:RunScript("OnUpdate", 2)
assert(side.sample.hits == 1, "bar effects animate the preview through the module")
-- a sound entry's speaker: the entry is wide enough for its whole name
do
    local wasTemplates, heard = ui.env.MenuTemplates, nil
    local click
    ui.env.MenuTemplates = { AttachBasicButton = function()
        return { SetPoint = function() end, SetScript = function(_, _, fn) click = fn end }
    end }
    local option = { AddInitializer = function(self, fn) self.init = fn end }
    local picks = { soundPreview = function(v) heard = v end }
    ns.SettingsPanel.AttachSoundPreview(option, picks, "off")
    assert(not option.init, "Off has no speaker")
    ns.SettingsPanel.AttachSoundPreview(option, picks, "toast")
    local nothing = function() end
    local w, h = option.init({
        AttachTexture = function() return { SetDrawLayer = nothing, SetAllPoints = nothing, SetAtlas = nothing } end,
        leftTexture1 = { GetWidth = function() return 16 end },
        fontString = { SetPoint = nothing, GetUnboundedStringWidth = function() return 90 end },
    })
    assert(w >= 16 + 90 + 16 and h == 20, "dot, name and speaker all fit")
    click()
    assert(heard == "toast")
    ui.env.MenuTemplates = wasTemplates
end
local barText = row("barText")
local dropdown = widgetFor("barText").control
local entries = dropdown:OpenMenu().entries
assert(#entries == 3 and entries[1].text == "Left")
do
    local at, names = {}, {}
    for i, e in ipairs(entries[1].entries) do if e.text then at[e.text] = i; names[#names + 1] = e.text end end
    assert(at["First Name"] < at["Last Name"] and at["Last Name"] < at["Full Name"], table.concat(names, ", "))
    entries[1].entries[at["Full Name"]].pick()
end
dropdown:CloseMenu()
assert(barText.slotTicked("left", "fullname") and barText:Get() == "left=fullname;middle=;right=")
barText:Set(barText.slotToggle("left", "percent"))
barText:Set(barText.slotToggle("left", "max"))
assert(barText:Get() == "left=percent,max;middle=;right=" and barText.slotPlace("left", "max") == 2,
    "number choices replace the name and retain tick order")
barText:Set(barText.slotToggle("left", "percent"))
assert(barText:Get() == "left=max;middle=;right=" and barText.slotPlace("left", "max") == nil)

-- Level: Off · Box · Disc · Follow Name, then Left / Right under a line (two saved settings)
assert(row("level").toggles and row("level"):Get() == "box,left")
set("level", "disc,left")
assert(row("level"):Get() == "disc,left" and NP.TypeDB("enemyNpc").level == "disc")
set("level", "disc,right")
assert(row("level"):Get() == "disc,right" and NP.TypeDB("enemyNpc").levelSide == "right", "the side flips, the style stays")
set("level", "name,right")
assert(row("level"):Get() == "name,right" and NP.TypeDB("enemyNpc").level == "name", "Follow Name keeps the side: after the name")
set("level", "off,right")
assert(row("level"):Get() == "off,right" and NP.TypeDB("enemyNpc").levelSide == "right", "Off remembers the side")
set("level", "disc,right")
NP.TypeSet("enemyNpc", "level", "ring")
assert(row("level"):Get() == "disc,right", "an old Ring pick reads as Disc")
NP.TypeSet("enemyNpc", "level", "disc")
-- Class Icon: players' types only
assert(row("classIcon"):IsHidden(), "an NPC type has no class")
set("nameAbove", "right:fullname")
assert(row("nameAbove"):Get() == "right:fullname")
-- Name Only greys nothing: the plate can show in combat or on the target
set("nameOnlyMode", true)
assert(not row("width"):IsDisabled() and not row("nameOnlySize"):IsDisabled())
-- Show Whole Plate: per type, in Name Only Mode, over the two shared lists of types
local npdb = ns.db.profile.nameplates
npdb.combatPlates = "minor"
set("wholePlate", "you,it")
assert(not row("width"):IsDisabled() and row("wholePlate"):Get() == "you,it")
assert(npdb.combatPlates == "minor,enemyNpc" and npdb.fightingPlates == "enemyNpc", "the picked type joins both lists")
set("wholePlate", "none")
assert(npdb.combatPlates == "minor" and npdb.fightingPlates == "none", "only this type leaves them")
set("wholePlate", "it")
assert(row("wholePlate"):Get() == "it")
-- Outside Cities: its own list, mixed with the others
set("wholePlate", "it,out")
assert(row("wholePlate"):Get() == "it,out" and npdb.outsidePlates == "enemyNpc" and npdb.fightingPlates == "enemyNpc")
set("wholePlate", "it")
assert(npdb.outsidePlates == "none" and row("wholePlate"):Get() == "it")
-- On Your Target: Show Target's Plate folded in, over the type's own nameOnlyTarget switch
do
    assert(not S.rows["np.nameOnlyTarget"], "Show Target's Plate is a Show Whole Plate choice now")
    local values = {}
    for _, c in ipairs(row("wholePlate"):Choices()) do if c.value then values[#values + 1] = c.value end end
    assert(table.concat(values, ",") == "none,target,you,it,out", table.concat(values, ","))
    NP.TypeSet("enemyNpc", "nameOnlyTarget", true)
    assert(row("wholePlate"):Get() == "target,it", "an old Show Target's Plate reads as On Your Target")
    set("wholePlate", "you")
    assert(NP.TypeDB("enemyNpc").nameOnlyTarget == false and npdb.combatPlates == "minor,enemyNpc" and npdb.fightingPlates == "none")
    set("wholePlate", "target,it")
    assert(NP.TypeDB("enemyNpc").nameOnlyTarget == true and row("wholePlate"):Get() == "target,it")
    assert(row("wholePlate"):ResetValue() == "none", "off by default")
    -- a type with no target pick stays on its preset when only the shared lists change
    NP.TypeStore("minor").preset, NP.TypeStore("minor").custom = nil, nil
    side.unitGroup.cells[7]:Click()
    set("wholePlate", "you,it")
    assert(NP.PresetOf("minor") == "full" and NP.TypeStore("minor").custom == nil, "no type write for the shared lists")
    set("wholePlate", "you")
    side.unitGroup.cells[4]:Click()
    set("wholePlate", "it")
    NP.TypeSet("enemyNpc", "nameOnlyTarget", nil)
end
-- Show Level is a full row now (its partner left)
assert(not row("nameOnlyLevel").half)
assert(not S.rows["np.combatPlates"], "Show Plates in Combat left the Visibility tab")
assert(side.reset:IsEnabled() and side.undo:IsEnabled() and NP.PresetOf("enemyNpc") == "custom")
side.reset:Click()
assert(row("level"):Get() == "box,left" and not side.reset:IsEnabled())

-- the tabs' strip: the type being edited, with its Preset and Copy From
local strip = assert(ui:find(function(w) return w.presetDrop ~= nil end))
assert(label("Threat & Icons") and not label("Extras"), "the Extras tab is Threat & Icons")
-- Preset: a hover tooltip lists what each preset gives
do
    strip.presetDrop:RunScript("OnEnter")
    local tip = E.GameTooltip
    local all = table.concat(tip.lines or {}, " / ")
    assert(tip:IsShown() and all:find("Simple", 1, true) and all:find("Custom", 1, true), all)
    strip.presetDrop:RunScript("OnLeave")
    assert(not tip:IsShown())
end
assert(strip:IsShown() and strip.name:GetText() == "Enemy NPC" and strip.presetDrop:IsShown())
assert(strip.presetTag:GetText() == "Preset" and strip.copyTag:GetText() == "Copy From" and strip.presetTag:IsShown(), "each box says what it does")
assert(side.unitGroup.cells[4].on and side.unitGroup.cells[4].preset:GetText() == "Full", "Plate Types: the picked row and its preset")
local presets = strip.presetDrop:OpenMenu().entries
assert(presets[1].selected() and presets[4].text == "Name Only")
presets[4].pick()
assert(row("nameOnlyMode"):Get() and side.undo:IsEnabled())
side.undo:Click()
assert(NP.PresetOf("enemyNpc") == "full" and not side.undo:IsEnabled())

-- Copy From: the other units only; the copy applies at once and Undo Changes takes it back
local copies = strip.copyDrop:OpenMenu().entries
assert(#copies == 6, "the six other types")
for _, entry in ipairs(copies) do assert(entry.text ~= "Enemy NPC") end
NP.TypeSet("minor", "width", 170)
for _, entry in ipairs(strip.copyDrop:OpenMenu().entries) do if entry.text == "Minor Enemy" then entry.pick() end end
assert(NP.TypeDB("enemyNpc").width == 170 and NP.PresetOf("enemyNpc") == "custom" and side.undo:IsEnabled())
side.undo:Click()
assert(NP.PresetOf("enemyNpc") == "full" and NP.TypeDB("enemyNpc").width ~= 170)
NP.TypeStore("minor").preset, NP.TypeStore("minor").custom = nil, nil

-- Show: Defensives, Crowd Control and Swap Sides in one dropdown, each its own saved switch
do
    local draws, draw = 0, NP.DrawSample
    NP.DrawSample = function(...) draws = draws + 1 return draw(...) end
    set("bigAuras", "cc,swap")
    assert(draws > 0, "the Live Preview is drawn again at once")
    NP.DrawSample = draw
    local t = NP.TypeDB("enemyNpc")
    assert(t.cc == true and t.defensives == false and t.ccSwap == true and row("bigAuras"):Get() == "cc,swap")
    set("bigAuras", "none")
    assert(NP.TypeDB("enemyNpc").cc == false and NP.TypeDB("enemyNpc").ccSwap == false)
    NP.TypeStore("enemyNpc").preset, NP.TypeStore("enemyNpc").custom = nil, nil
end
-- Crowd Control: the two switches lead the section, and its rows grey out with both off. Its own shape,
-- swipe and timer follow the Auras look until picked
do
    for _, key in ipairs({ "cc", "defensives" }) do NP.TypeSet("enemyNpc", key, false) end
    assert(row("ccSize"):IsDisabled() and row("ccStyle"):IsDisabled())
    NP.TypeSet("enemyNpc", "cc", true)
    assert(not row("ccSize"):IsDisabled() and not row("ccTimer"):IsDisabled())
    NP.TypeSet("enemyNpc", "auraTimer", "middle")
    assert(row("ccTimer"):Get() == "middle", "follows the Auras section's until picked")
    NP.TypeSet("enemyNpc", "ccTimer", "below")
    assert(row("ccTimer"):Get() == "below" and NP.TypeDB("enemyNpc").ccTimer == "below")
    NP.TypeSet("enemyNpc", "ccTimer", nil)
    NP.TypeSet("enemyNpc", "auraTimer", nil)
    NP.TypeStore("enemyNpc").preset, NP.TypeStore("enemyNpc").custom = nil, nil
end
-- Aura Positions greys, not hides, until both Buffs and Debuffs are on
do
    NP.TypeSet("enemyNpc", "buffs", "off")
    assert(not row("auraRows"):IsHidden() and row("auraRows"):IsDisabled())
    NP.TypeStore("enemyNpc").preset, NP.TypeStore("enemyNpc").custom = nil, nil
end
P:Open("np", "extras")
assert(not row("questMarks"):IsHidden() and not S.rows["np.mobTypesWhere"], "Colour Where joined Colour Mob Types")
set("questMarks", "mark")
assert(row("questMarks"):Get() == "mark,right" and side.sample.states.quest and not side.sample.states.combo,
    "Quest Marks' Icon refreshes the pinned preview")
-- (12-16, Prisma) their side: Left or Right; the side the level leaves free is no pick, and keeps following it
set("questMarks", "mark,progress,left")
assert(NP.TypeDB("enemyNpc").questSide == "left" and row("questMarks"):Get() == "mark,progress,left")
set("questMarks", "mark,right")
assert(NP.TypeDB("enemyNpc").questSide == nil, "right with the level on the left: no pick")
NP.TypeSet("enemyNpc", "levelSide", "right")
assert(row("questMarks"):Get() == "mark,left", "the level moves right: the marks go left by themselves")
set("questMarks", "mark,right")
assert(NP.TypeDB("enemyNpc").questSide == "right", "kept on the right past the level box")
assert(NP.QuestSide(NP.TypeDB("enemyNpc")) == "right")
NP.TypeSet("enemyNpc", "questSide", nil)
NP.TypeSet("enemyNpc", "levelSide", nil)
set("questMarks", "mark")
set("comboPoints", false)
assert(row("comboScale"):IsHidden() and row("comboScale"):Get() == 100, "hidden while Combo Points is off, 100% until set")
set("comboPoints", true)
assert(not row("comboScale"):IsHidden())
-- right after the Combo Points switch
do
    local order = {}
    local section = row("comboScale").module and S.modules and S.modules[row("comboScale").module].sectionByKey["np.marks"]
    for i, r in ipairs(S.SectionRows(section)) do order[r.key] = i end
    assert(order["np.comboScale"] and order["np.comboScale"] == order["np.comboPoints"] + 1, "after the switch")
end
set("comboScale", 150)
assert(row("comboScale"):Get() == 150)
set("mobTypes", "boss,caster")
assert(row("mobTypes"):Get() == "boss,caster" and NP.TypeDB("enemyNpc").colorCaster == true)
-- Everywhere: a tick under the line every pick keeps, saved in the type's mobTypesWhere
do
    local mob = row("mobTypes")
    assert(mob:Choices()[1].value == "none", "None first")
    assert(mob.toggles.keep.everywhere and mob:ResetValue() == "none", "Everywhere is kept by every pick; off by default")
    mob:Set("boss,caster,everywhere")
    assert(mob:Get() == "boss,caster,everywhere" and NP.TypeDB("enemyNpc").mobTypesWhere == "everywhere")
    mob:Set("boss,elite,caster,everywhere")
    assert(mob:Get() == "boss,elite,caster,everywhere" and NP.TypeDB("enemyNpc").colorElite == true)
    mob:Set("none,everywhere")
    assert(mob:Get() == "none,everywhere" and NP.TypeDB("enemyNpc").colorBoss == false, mob:Get())
    mob:Set("none")
    assert(mob:Get() == "none" and NP.TypeDB("enemyNpc").mobTypesWhere == "instances")
    set("mobTypes", "boss,caster")
end
assert(row("questMarks"):Get() == "mark,right" and side.sample.states.quest and side.sample.states.combo)
-- Progress on its own, with no icon
set("questMarks", "progress")
assert(row("questMarks"):Get() == "progress,right" and NP.TypeDB("enemyNpc").questProgress == true)
-- Objective Icon: the other of the radio pair, saved as the type's questStyle
set("questMarks", "objective,progress")
assert(row("questMarks"):Get() == "objective,progress,right" and NP.TypeDB("enemyNpc").questStyle == "objective")
set("questMarks", "progress")
assert(row("questMarks"):Get() == "progress,right" and NP.TypeDB("enemyNpc").questIcon == false, "no icon: the style is kept for later")
set("questMarks", "mark")
assert(NP.TypeDB("enemyNpc").questStyle == "mark")
-- toggle dropdowns over the old switches, each still saved on its own
set("threatEffects", "glow,scale")
assert(NP.TypeDB("enemyNpc").threatGlow == true and NP.TypeDB("enemyNpc").aggroFlash == false and NP.TypeDB("enemyNpc").threatScale == true)
assert(NP.TypeDB("enemyNpc").threatSafe == false, "Safe Colour starts off")
set("threatEffects", "glow,scale,safe")
assert(NP.TypeDB("enemyNpc").threatKeepHeld == false, "Keep Mob Colour starts off")
set("threatEffects", "glow,scale,safe,keep")
assert(NP.TypeDB("enemyNpc").threatKeepHeld == true and row("threatEffects"):Get() == "glow,scale,safe,keep")
assert(NP.TypeDB("enemyNpc").threatSafe == true and row("threatEffects"):Get() == "glow,scale,safe,keep")
set("threatEffects", "glow,scale")
set("kickReadyPick", "mark")
assert(NP.TypeDB("enemyNpc").kickReady == false and NP.TypeDB("enemyNpc").castKickMark == true)
set("groupColors", "raid")
assert(NP.TypeDB("enemyNpc").groupColor == false and NP.TypeDB("enemyNpc").raidColor == true and row("groupColors"):Get() == "raid")
set("targetHighlight", "none")
assert(S:GetPath("nameplates.targetBorder") == false and row("targetHighlight"):Get() == "none")
set("targetHighlight", "border,glow")
assert(S:GetPath("nameplates.targetBorder") == true and S:GetPath("nameplates.targetGlow") == true)
NP.TypeStore("enemyNpc").preset, NP.TypeStore("enemyNpc").custom = nil, nil
widgetFor("threat"):RunScript("OnEnter")
assert(side.sample.states.threat and side.sample.states.target == false, "the Threat row previews a non-target threat plate")
ns.NameplatesPinned.Hover(nil)
assert(not side.sample.states.threat and side.sample.states.target)
-- Show Full Name only for player types
assert(row("nameOnlyFull"):IsHidden(), "an NPC type has no full name")
-- the new rows: guild colour only for Friendly Player, titles on for NPC types, the cast bar's
-- own texture and border with their defaults, class-coloured names off
assert(row("guildColor"):IsHidden() and row("underName"):Get() == "title")
-- Name Colour replaced Colour Names by Class: Off first; a pick clears the old switch
assert(row("nameColor"):Get() == "off")
assert(row("nameColor"):Choices()[1].value == "off")
NP.TypeSet("enemyNpc", "nameClassColor", true)
assert(row("nameColor"):Get() == "class", "the old switch on reads as Class & Reaction")
row("nameColor"):Set("bar")
assert(row("nameColor"):Get() == "bar" and NP.TypeDB("enemyNpc").nameClassColor == nil)
row("nameColor"):Set("off")
do
    local values = {}
    for _, c in ipairs(row("underName"):Choices()) do if c.value then values[#values + 1] = c.value end end
    assert(table.concat(values, ",") == "none,title", "NPCs have no guild")
end
assert(row("castTexture"):Get() == "FlareUI Dark" and row("castBorder"):Get() == "FlareUI Frames")
assert(row("mouseoverHighlight"):Get() == "border,bar", "Mouseover Highlight starts on Border and Bar")
side.unitGroup.cells[2]:Click()
assert(side.sample.kind == "enemyPlayer" and row("questMarks"):IsHidden()
    and NP.TypeDB("enemyPlayer").colorBoss ~= true)
assert(not row("nameOnlyFull"):IsHidden(), "a player type shows Show Name")
do
    local pick = row("nameOnlyFull")
    assert(pick:Get() == "fullname")
    pick:Set("lastname")
    assert(pick:Get() == "lastname")
    pick:Set("firstname")
    assert(pick:Get() == "firstname")
    pick:Set("fullname")
end
assert(row("underName"):Get() == "none", "players start without titles")
-- Class Icon: Off · Left · Right, on player types
do
    local icon = row("classIcon")
    assert(not icon:IsHidden() and icon:Get() == "off", "a player type, off to start")
    icon:Set("right")
    assert(icon:Get() == "right" and NP.TypeDB("enemyPlayer").classIcon == "right")
    icon:Set("off")
    assert(icon:Get() == "off" and NP.TypeDB("enemyPlayer").classIcon == "off")
    NP.TypeStore("enemyPlayer").preset, NP.TypeStore("enemyPlayer").custom = nil, nil
end
-- Faction Icon: Off · All Players · Only Flagged for PvP, saved as true / false / "pvp"
do
    local faction = row("factionIcon")
    assert(not faction:IsHidden(), "a player type")
    local was = NP.TypeDB("enemyPlayer").factionIcon
    faction:Set("pvp")
    assert(faction:Get() == "pvp" and NP.TypeDB("enemyPlayer").factionIcon == "pvp")
    faction:Set("all")
    assert(faction:Get() == "all" and NP.TypeDB("enemyPlayer").factionIcon == true)
    faction:Set("off")
    assert(faction:Get() == "off" and NP.TypeDB("enemyPlayer").factionIcon == false)
    NP.TypeSet("enemyPlayer", "factionIcon", was)
    NP.TypeStore("enemyPlayer").preset, NP.TypeStore("enemyPlayer").custom = nil, nil
end
-- Party and Raid Colour count in Name Only Mode: not greyed there
do
    NP.TypeSet("enemyPlayer", "plate", "name")
    assert(not row("groupColors"):IsDisabled() and not row("debuffs"):IsDisabled())
    NP.TypeStore("enemyPlayer").preset, NP.TypeStore("enemyPlayer").custom = nil, nil
end
set("underName", "guild")

assert(row("underName"):Get() == "guild", "players: Under the Name has Guild")
set("underName", "none")
side.unitGroup.cells[4]:Click()
-- the red instance warning: the strip's line while a friendly type is picked
assert(strip.line:GetText() == "You're editing this plate type.", "no instance note on an enemy type")
do
    local names = {}
    for i, b in ipairs(side.unitGroup.cells) do names[i] = b.name:GetText() end
    assert(table.concat(names, ", ") == "Friendly Player, Enemy Player, Friendly NPC, Enemy NPC, Friendly Minion, Enemy Minion, Minor Enemy",
        table.concat(names, ", "))
end
side.unitGroup.cells[1]:Click()
assert(strip.name:GetText() == "Friendly Player" and strip.line:GetText() == "In dungeons and raids, the game keeps its own friendly plates.")
-- the line has a row of its own under the boxes: the strip's whole width, never cut at the Preset label
do
    local p1, r1, _, _, y1 = strip.line:GetPoint(1)
    local p2, r2, _, x2, y2 = strip.line:GetPoint(2)
    assert(p1 == "TOPLEFT" and p2 == "TOPRIGHT" and r1 == strip and r2 == strip and y1 == y2 and x2 == -8)
    local _, _, rel, _, boxY = strip.copyDrop:GetPoint(1)
    assert(rel == "TOPRIGHT" and boxY > y1, "the boxes on the row above")
end
side.unitGroup.cells[3]:Click()
assert(strip.line:GetText() == "In dungeons and raids, the game keeps its own friendly plates.", "friendly NPCs show it too")
side.unitGroup.cells[4]:Click()
-- the type's own Scale, 100% by default
assert(row("typeScale"):Get() == 100)
set("typeScale", 80)
assert(NP.TypeDB("enemyNpc").typeScale == 80)
set("typeScale", 100)

P:Open("np", "targeting")
assert(strip.name:GetText() == "All Nameplates" and not strip.presetDrop:IsShown(), "the shared tabs: every type")
-- Arrow is a menu of ticks: its arrow choices still draw their picture
do
    local arrows = widgetFor("targetArrows").control
    local withIcon
    for _, e in ipairs(arrows:OpenMenu().entries) do
        if e.initializer then withIcon = e end
    end
    arrows:CloseMenu()
    assert(withIcon, "an arrow choice keeps its picture in the tick menu")
    local drawn = {}
    local fakeTexture = setmetatable({}, { __index = function() return function(_, ...) end end })
    function fakeTexture:SetAtlas(atlas) drawn.atlas = atlas end
    withIcon.initializer({ AttachTexture = function() return fakeTexture end })
    assert(drawn.atlas, "the picture is the arrow's atlas")
end
set("plateState", "target")
set("stateScale", 1.35)
set("stateAlpha", 0.6)
set("plateState", "other")
set("stateScale", 0.75)
assert(db.targetScale == 1.35 and db.targetAlpha == 0.6 and db.notTargetScale == 0.75)
-- Action Target: its own Scale and Opacity rows, Off first; the shared rows step aside
do
    assert(row("softScale"):IsHidden() and not row("stateScale"):IsHidden())
    set("plateState", "soft")
    assert(not row("softScale"):IsHidden() and row("stateScale"):IsHidden() and row("stateAlpha"):IsHidden())
    assert(row("softScale"):Choices()[1].value == 0 and row("softAlpha"):Choices()[1].value == -1, "Off first")
    set("softScale", 1.2)
    set("softAlpha", 1)
    assert(db.softTargetScale == 1.2 and db.softTargetAlpha == 1 and db.notTargetScale == 0.75)
    set("softScale", 0)
    set("softAlpha", -1)
    set("plateState", "none")
end
assert(row("obscuredAlpha"):Get() == 0.35, "the unsaved slider follows the client's 5% step")
set("obscuredAlpha", 0.65)
assert(db.obscuredAlpha == 0.65 and game.nameplateOccludedAlphaMult == "0.37")
assert(row("targetArrows"):Choices()[2].icon[2] == -1.5)
-- Arrow: Off or an arrow, then its side under a line (Arrow Position folded in); both saved as before
do
    local arrow = row("targetArrows")
    assert(not S.rows["np.targetArrowSide"])
    local values = {}
    for _, c in ipairs(arrow:Choices()) do values[#values + 1] = c.value or "|" end
    assert(table.concat(values, ",") == "off,arrow,|,both,left,right,top", table.concat(values, ","))
    assert(arrow:Choices()[4].text == "Both Sides" and arrow:Choices()[7].text == "Top")
    assert(arrow:Get() == "off,both" and arrow.toggles.keep.top)
    set("targetArrows", "arrow,both")
    assert(db.targetArrows == "arrow" and db.targetArrowSide == "both")
    -- a click on a new side adds it to the old one: the new one wins
    set("targetArrows", "arrow,both,top")
    assert(db.targetArrowSide == "top" and arrow:Get() == "arrow,top")
    -- unticking the side keeps it
    set("targetArrows", "arrow")
    assert(db.targetArrowSide == "top" and arrow:Get() == "arrow,top")
    set("targetArrows", "off,top")
    assert(db.targetArrows == "off" and db.targetArrowSide == "top", "Off keeps the side")
    db.targetArrows, db.targetArrowSide = nil, nil
end

P:Open("np", "cast")
-- Show: Icon, Spell Timer, Edge Glow and Cast Target in one dropdown, each its own saved switch
do
    local show = row("castShow")
    local values = {}
    for _, c in ipairs(show:Choices()) do if c.value then values[#values + 1] = c.value end end
    assert(table.concat(values, ",") == "none,icon,timer,glow,target", table.concat(values, ","))
    assert(show:Get() == "glow", "Edge Glow on through ns.CastGlowOn, the rest off: " .. show:Get())
    set("castShow", "icon,glow,target")
    local t = NP.TypeDB("enemyNpc")
    assert(t.castIcon == true and t.castTarget == true and t.castTimer == nil and t.castGlow == nil, "only what changed is written")
    set("castShow", "timer")
    t = NP.TypeDB("enemyNpc")
    assert(t.castIcon == false and t.castTimer == true and t.castGlow == false and t.castTarget == false and show:Get() == "timer")
    assert(show:ResetValue() == "glow")
    NP.TypeStore("enemyNpc").preset, NP.TypeStore("enemyNpc").custom = nil, nil
    widgetFor("castShow"):RunScript("OnEnter")
    assert(side.sample.states.cast, "the Show row previews a cast")
    ns.NameplatesPinned.Hover(nil)
end
set("castbar", false)
assert(row("castHeight"):IsDisabled() and side.sample.states.cast, "the last edited row still explains the cast bar")
ns.NameplatesPinned.Hover(nil)
assert(not side.sample.states.cast, "clearing the row preview restores the selected type's states")
P:Open("np", "auras")
set("buffs", "off")
assert(row("auraRows"):IsDisabled() and not row("auraRows"):IsHidden() and row("buffSize"):IsDisabled())
set("buffs", "all")
assert(not row("auraRows"):IsDisabled())

P:Open("np", "visibility")
set("enemyShow", "combat")
assert(row("enemyShow"):Get() == "combat" and db.enabled and db.enemyInCombat and combatApplied == 1)
set("enemyShow", "off")
assert(row("enemyShow"):Get() == "off" and game.nameplateShowEnemies == "0")
-- Always means out of combat too: Always Show Plates left the page, Always turns it on
assert(not S.rows["np.showAll"])
game.nameplateShowAll = "0"
set("enemyShow", "always")
assert(game.nameplateShowEnemies == "1" and game.nameplateShowAll == "1")
game.nameplateShowAll = "0"
set("enemyShow", "off")
assert(game.nameplateShowAll == "0", "Off leaves Blizzard's own switch alone")
set("enemyTypes", "players,minions")
assert(row("enemyTypes"):Get() == "players,minions" and db.enemyNpcs == false)
game.nameplateShowAll = "0"
set("friendlyShow", "always")
assert(friendly == "100" and row("friendlyShow"):Get() == "always" and game.nameplateShowAll == "1")
set("friendlyTypes", "players,minions")
assert(friendly == "101" and row("friendlyTypes"):Get() == "players,minions")
set("friendlyShow", "off")
assert(friendly == "000")
set("friendlyShow", "always")
assert(friendly == "101", "Off keeps the types picked")
-- Off, then In Combat: the refresh holds Players for an empty pick (NameplateExtras.lua), the types picked come back
do
    local apply = NP.ApplyCombatShow
    set("friendlyShow", "off")
    NP.ApplyCombatShow = function() held.combatFriendly = friendly == "000" and "100" or friendly end
    set("friendlyShow", "combat")
    assert(held.combatFriendly == "101", "In Combat keeps them too")
    NP.ApplyCombatShow, friendly = apply, "101"
end
held.combatFriendly = friendly
set("friendlyShow", "combat")
set("friendlyTypes", "npcs")
assert(held.combatFriendly == "010" and friendly == "101" and row("friendlyShow"):Get() == "combat")
-- Hide Friendly Players in Cities: saved, and the city hold applied at once
do
    local applied = combatApplied
    assert(row("friendlyCityHide"):Get() == false)
    set("friendlyCityHide", true)
    assert(db.friendlyCityHide == true and row("friendlyCityHide"):Get() == true and combatApplied == applied + 1)
    set("friendlyCityHide", false)
    assert(db.friendlyCityHide == false)
end
set("stacking", "enemy,friendly")
assert(mask == 3 and row("stacking"):Get() == "enemy,friendly")
-- Click-Through: picked plate types
assert(row("clickThrough"):Get() == "none")
set("clickThrough", "friendlyPlayer,friendlyNpc")
assert(db.clickThrough == "friendlyPlayer,friendlyNpc" and row("clickThrough"):Get() == "friendlyPlayer,friendlyNpc")
set("clickThrough", "none")
set("npcNames", "interactive")
assert(row("npcNames"):Get() == "interactive" and game.UnitNameNPC == "0" and game.ShowQuestUnitCircles == "1")
set("playerNames", "own,enemy")
assert(row("playerNames"):Get() == "own,enemy" and game.UnitNameOwn == "1")
ui.combat = true
set("npcNames", "all")
set("enemyShow", "always")
assert(row("npcNames"):IsDisabled() and row("npcNames"):Get() == "interactive" and game.nameplateShowEnemies == "0")
ui.combat = false
side.test:Click()
assert(NP.testing and NP.testedKind == "enemyNpc" and NP.fullTest and not P:IsShown())
local lastDraw = side.sample.states
ui:flushTimers()
assert(side.sample.states == lastDraw, "a queued panel redraw skips the preview while testing in game")
local stop = assert(ui:find(function(w) return w:IsObjectType("Button") and w:GetText() == "Stop Testing" and w:IsVisible() end))
stop:Click()
-- the side box's link, while a test runs with the window open, says the same as the button
NP.testing = true
ns.NameplatesPinned.Draw()
assert(side.test:GetText() == "Stop Testing", "one label for stopping the test")
NP.testing = false
ns.NameplatesPinned.Draw()
assert(not NP.testing and P:IsShown() and side.undo:IsEnabled(), "ending the live test keeps the original undo snapshot")

-- Cast Bar > Frame: the four switches are one Show dropdown
do
    local got = {}
    for _, section in ipairs(S.modules.np:Sections("cast")) do
        for _, r in ipairs(section.rows) do got[#got + 1] = r.key end
    end
    got = table.concat(got, " ")
    assert(got:find("np.castShow", 1, true) and not got:find("np.castIcon", 1, true), got)
end
-- Plate Types: Friendly Player, Enemy Player, Friendly NPC, Enemy NPC, Minion, Minor NPC; no combo points on friends
do
    local order = {}
    for i, kind in ipairs({ "friendlyPlayer", "enemyPlayer", "friendlyNpc", "enemyNpc", "friendlyMinion", "minion", "minor" }) do
        side.unitGroup.cells[i]:Click()
        assert(side.sample.kind == kind, kind)
        local friendly = kind == "friendlyPlayer" or kind == "friendlyNpc" or kind == "friendlyMinion"
        assert(row("comboPoints"):IsHidden() == friendly and (not friendly or row("comboScale"):IsHidden()), kind)
        -- Elite & Rare only on the NPC types; quest marks never on players or minions
        local npc = kind == "friendlyNpc" or kind == "enemyNpc"
        assert(row("rarityIcon"):IsHidden() == not npc, kind .. " Elite & Rare")
        local noQuest = kind == "friendlyPlayer" or kind == "enemyPlayer" or kind == "friendlyMinion" or kind == "minion"
        assert(row("questMarks"):IsHidden() == noQuest, kind .. " Quest Marks")
        if kind == "friendlyNpc" then
            local labels = {}
            for _, c in ipairs(row("questMarks"):Choices()) do if c.value then labels[#labels + 1] = c.value .. "=" .. c.text end end
            assert(table.concat(labels, ",") == "none=None,mark=Exclamation Mark,progress=Progress,left=Left,right=Right", table.concat(labels, ","))
            NP.TypeSet("friendlyNpc", "questStyle", "objective")
            assert(not row("questMarks"):Get():find("objective"), "a saved one reads as the mark")
            NP.TypeSet("friendlyNpc", "questStyle", nil)
        elseif kind == "enemyNpc" then
            local n = 0
            for _, c in ipairs(row("questMarks"):Choices()) do if c.value == "objective" then n = n + 1 end end
            assert(n == 1, "Enemy NPC keeps Objective Icon")
        end
        if kind == "friendlyMinion" then
            for _, key in ipairs({ "factionIcon", "classIcon" }) do assert(row(key):IsHidden(), key) end
            local marks = false
            for _, sec in ipairs(S.modules.np:Sections("extras")) do marks = marks or sec.key == "np.marks" end
            assert(not marks, "Friendly Minions: no Icons section")
        end
    end
    side.unitGroup.cells[4]:Click()
end
-- a list with extra ticks says only Off (None) in its box while it is off, and names them again once it's on
do
    local threat = row("threatPercent")
    local before = threat:Get()
    threat:Set("off,left")
    assert(threat:Get() == "off,left", "the side is kept")
    assert(P.OffText(threat) == "Off", tostring(P.OffText(threat)))
    threat:Set("always,left")
    assert(P.OffText(threat) == nil, "on: every tick, as before")
    threat:Set(before)
    local mobs = row("mobTypes")
    before = mobs:Get()
    mobs:Set("none,everywhere")
    assert(P.OffText(mobs) == "None", tostring(P.OffText(mobs)))
    mobs:Set(before)
    assert(P.OffText(row("border")) == nil, "a plain row")
end
print("PASS: nameplate presets, preview states, text slots and game visibility settings")
