-- Run from the repository root with Lua 5.1 or LuaJIT.
-- Buffs & Debuffs: with Arrival Animation off, the player's aura removals (many a minute) start no timer and
-- touch no button; switched on, a removal takes the animation off and its timer puts it back, as before.
local H = dofile("tools/tests/perf-helpers.lua")
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = {
    enabled = true, style = "square", swipe = "both", timer = "below", arrive = false, timerColor = true,
    font = { face = "Test Face", size = 11, flags = "NONE" }, countFont = {},
    buffs = { size = 30, perRow = 3, max = 5, spacing = 4, grow = "LEFT", wrap = "DOWN", font = {}, countFont = {} },
    debuffs = { size = 24, perRow = 4, max = 4, spacing = 3, grow = "RIGHT", wrap = "UP", font = {}, countFont = {} },
}
local wakes, reminders = 0, 0
local ns = {
    modules = {}, L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { auras = db } }, defaults = { profile = { auras = { buffs = {}, debuffs = {} } } },
    IsGamepadUI = function() return ui.gamepad == true end,
    EditPreviewing = function() return ui.editing == true end,
    OnEditFight = function(callback) ui.editFight = callback end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFont = function(frame, ...) frame:SetFont(...) end,
    ApplyShadow = noop, RawHide = function(frame) frame:Hide() end,
    Visibility = { Wake = function() wakes = wakes + 1 end },
    BuffReminders = { Refresh = function() reminders = reminders + 1 end },
    OrderEditSettings = noop,
}
env.ns = ns
env.C_AddOns.DoesAddOnExist = function() return true end
env.C_AddOns.IsAddOnLoaded = function() return ui.auraLoaded == true end
env.C_AddOns.LoadAddOn = function(name) assert(name == "Blizzard_AuraContainer"); ui.auraLoaded = true end
env.C_StringUtil = { CreateNumericRuleFormatter = function() end }
env.Enum = { CustomAuraButtonDispelTypeTextureStyle = { PreserveAsset = 1, Icon = 2, CustomAsset = 3 } }
env.AuraUtil = { SetAuraDispelTypeIcon = function(texture, kind) texture:SetAtlas("Dispel/" .. kind) end }
local editMode = { SettingType = { Dropdown = 1, Slider = 2, Expander = 3 }, callbacks = {} }
function editMode:AddFrame(holder, moved) holder.moved = moved end
function editMode:AddFrameSettings(holder, settings)
    if type(settings) == "function" then settings = settings(holder) end -- builders, as the library builds them
    holder.settings = settings
end
function editMode:GetActiveLayoutName() return "Modern" end
function editMode:Defer() return false end
function editMode:IsInEditMode() return false end
function editMode:RegisterCallback(event, callback)
    self.callbacks[event] = self.callbacks[event] or {}
    table.insert(self.callbacks[event], callback)
end
env.LibStub = function(name) assert(name == "FlareEditMode"); return editMode end
local weapon = { hasEnchant = true, timeLeft = 100000, enchantType = 1, enchantID = 100, charges = 5, enchantIconID = 999 }
env.C_Item = { GetWeaponEnchantInfo = function(slot) return slot == 0 and { weapon } or {} end }
env.GetInventoryItemTexture = function() return 123 end
env.GetCVarBool = function(name) return name == "displayTemporaryEnchantIcon" end
local anchors, nextAnchor = {}, 0
env.C_UnitAuras = {
    AddPrivateAuraAnchor = function(opts) nextAnchor = nextAnchor + 1; anchors[nextAnchor] = opts; return nextAnchor end,
    RemovePrivateAuraAnchor = function(id) assert(anchors[id]); anchors[id] = nil end,
}
H.loadCore(env, ns)
ns.AuraPolicy = { PlayerListLane = function(debuff) return { filter = debuff and "HARMFUL" or "HELPFUL" } end }
ns.AuraPolicy.LayoutFrame = function(kind, parent) return env.CreateFrame(kind, nil, parent) end

local Widget = getmetatable(env.UIParent)
function Widget:SetDrawSwipe(value) self.drawSwipe = value end
function Widget:SetDrawEdge(value) self.drawEdge = value end
function Widget:SetUseCircularEdge(value) self.circular = value end
function Widget:SetReverse(value) self.reverse = value end
function Widget:SetEdgeTexture(texture) self.edge = texture end
function Widget:SetOffset(x, y) self.offset = { x, y } end
function Widget:SetSmoothing(value) self.smoothing = value end
function Widget:SetVertexColor(...) self.color = { ... } end
function Widget:SetSwipeTexture(texture) self.swipeTexture = texture end
dofile("tools/tests/fixtures/aura-containers.lua")(env)

env.BuffFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.DebuffFrame = env.CreateFrame("Frame", nil, env.UIParent)
ui:load("Modules/Auras.lua", ns)
local auras = ns.Auras
ui.gamepad = true
assert(not auras:ShouldLoad())
ui.gamepad = false
assert(auras:ShouldLoad())
auras:Init()
local buffs, debuffs = auras:GetFrame("buffs"), auras:GetFrame("debuffs")
local buffKey, debuffKey = buffs.groupKey, debuffs.groupKey
assert(ui.auraLoaded and not env.BuffFrame:IsShown() and not env.DebuffFrame:IsShown())
assert(buffs.container.unit[1] == "player" and buffs:GetWidth() == 98 and debuffs.container.corner[1] == "BOTTOMLEFT")
assert(buffs.container.groups.lead.enabled and buffs.container.groups.lead.layout.elementWidth == 30)
assert(buffs.container.groups[buffKey].maxFrameCount == 4 and debuffs.container.groups[debuffKey].filter == "HARMFUL")
assert(buffs.enchants[1].FlareUI_Icon:GetTexture() == 999 and buffs.enchants[1].FlareUI_Count:GetText() == "5")
assert(buffs.enchants[1].FlareUI_Duration:GetText() == "2m" and auras.KindFont("buffs", "countFont").face == "Test Face")
assert(anchors[debuffs.privateAnchors[4].anchorID].auraIndex == 4)

local function auraButton(holder)
    local frame = env.CreateFrame("Frame", nil, holder.container)
    -- Forever refuses scripts on Blizzard's aura buttons (7.2.5: "blocked by secret aspects")
    frame.HookScript = function() error("Cannot assign script handler (blocked by secret aspects)") end
    frame.SetScript = frame.HookScript
    holder.container.groups[holder.groupKey].opts.initializeFrame(frame)
    return frame
end

local function removal(id) ui:emit("UNIT_AURA", "player", { removedAuraInstanceIDs = { id } }) end

-- Arrival Animation off: a removal is not even heard
do
    local buff = auraButton(buffs)
    assert(buff.arrival == nil and not auras.arriveButtons[buff], "off: no animation on the button")
    ui.timers = {}
    ui.time = 300
    for i = 1, 20 do removal(i) end   -- (a pet's twenty hidden auras going at once)
    assert(#ui.timers == 0, "off: no timer per removal (" .. #ui.timers .. " started)")
    assert(not auras.arriveOff, "off: nothing taken off")
    -- (12-16, U12) off everywhere, the player's UNIT_AURA isn't even heard
    assert(not auras.arrivalEvents:IsEventRegistered("UNIT_AURA"), "off: not listening")
    assert(auras.auraGoneAt == nil, "off: the removals never reach the module")
end

-- switched on: a button set up within half a second of a removal has its first play stopped, as before
do
    db.arrive = true
    auras:Refresh()
    ui.timers = {}
    local first = auraButton(buffs)
    assert(first.FlareUI_Arrive and auras.arrivalEvents:IsEventRegistered("UNIT_AURA"), "on: listening again")
    removal(29)
    ui.timers[1].callback()   -- (its put-back)
    ui.timers = {}
    ui.time = 300.2
    local buff = auraButton(buffs)
    local arrive = assert(buff.FlareUI_Arrive, "on: the button gets its animation")
    assert(buff.arrival == arrive, "and it is handed to the button")
    arrive:Play(); arrive:RunScript("OnPlay")
    assert(not arrive:IsPlaying(), "an icon right after an aura went is no arrival")
    -- a removal now takes it off, and the last removal's timer puts it back
    ui.time = 302
    removal(30)
    assert(buff.arrival == nil and auras.arriveOff, "on: taken off as an aura goes")
    assert(#ui.timers == 1, "on: one timer per removal, as before")
    removal(31)
    assert(#ui.timers == 2)
    ui.timers[1].callback()
    assert(buff.arrival == nil, "an older timer leaves it off")
    ui.timers[2].callback()
    assert(buff.arrival == arrive and not auras.arriveOff, "the last timer puts it back")
    ui.timers = {}
    -- switched off again: a button off, the rest quiet again
    db.arrive = false
    auras:Refresh()
    local plain = auraButton(buffs)
    assert(plain.arrival == nil)
end

print("PASS perf-tracker-auras-tooltips-auras")
