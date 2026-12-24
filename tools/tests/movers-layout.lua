local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local edit = { entries = {}, callbacks = {}, frameSelections = {}, SettingType = { Slider = "slider" } }
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(holder, onMove)
    self.entries[holder] = { move = onMove }
    self.frameSelections[holder] = env.CreateFrame("Frame", nil, holder)
end
function edit:AddFrameSettings(holder, rows)
    if type(rows) == "function" then rows = rows(holder) end -- builders, as the library builds them
    self.entries[holder].scale = rows[1]
end
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
env.LibStub = function(name)
    if name == "FlareEditMode" then return edit end
    assert(name == "LibSharedMedia-3.0")
    return { Fetch = function(_, _, value) return "Media/" .. value end }
end
env.C_CVar = { SetCVar = function(name, value) ui.setting = { name, value } end }
local function frame(name) return env.CreateFrame("Frame", name, env.UIParent) end
local container = frame("GroupLootContainer")
local loot = frame("GroupLootFrame1")
loot.Border = loot:CreateTexture()
-- as Blizzard's: the rolls stacked upward from the container's bottom, 100 apart
container.rollFrames, container.reservedSize = {}, 100
env.GroupLootContainer_Update = function(self)
    for i, roll in pairs(self.rollFrames) do
        roll:ClearAllPoints()
        roll:SetPoint("CENTER", self, "BOTTOM", 0, self.reservedSize * (i - 1 + 0.5))
    end
end
local base = frame("AlertFrame")
base.UpdateAnchors = noop
base.baseAnchorFrame = base
local toast, queued, newToast = frame(), frame(), frame()
local list = { queued }
local anchors = {}
base.alertFrameSubSystems = {
    { anchorFrame = container, AdjustAnchors = function() error("the relocated loot frame cannot anchor toasts") end },
    { alertFrame = toast, AdjustAnchors = function(_, target) anchors[1] = target; return toast end },
    { alertFramePool = { EnumerateActive = function()
        local i = 0
        return function() i = i + 1; return list[i] end
    end },
      ShowAlert = function() list[#list + 1] = newToast end,
      AdjustAnchors = function(_, target) anchors[2] = target; return queued end },
}
local objectives = frame("UIWidgetTopCenterContainerFrame")
objectives:SetSize(175, 32)
objectives.numWidgetsShowing = 1
objectives.IsProtected = function() return true end

local db = { lootScale = 1.2, toastScale = 1.1, objectivesScale = 0.8,
    moverLayouts = { Modern = { toast = { point = "TOPLEFT", x = 25, y = -75 } } } }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tweaks = db }, global = { flagCarriersSet = true } },
    IsGamepadUI = function() return ui.gamepad == true end,
    LayoutHome = function(layouts, key)
        layouts[key] = layouts[key] or {}
        return layouts[key]
    end,
    EditSection = function(_, rows) return rows end,
    BorderEdgeSize = function(_, size) return size end,
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    CopyStrata = function(widget, source) widget:SetFrameStrata(source:GetFrameStrata()) end,
}
ui:load("Shared.lua", ns)
ui:load("Modules/Movers.lua", ns)
ui.combat = true
ui:emit("PLAYER_LOGIN")
assert(not ui.setting and ns.db.global.flagCarriersSet)
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(ui.setting[1] == "showArenaEnemyFrames" and ui.setting[2] == "1" and not ns.db.global.flagCarriersSet)
local movers = ns.Movers
assert(movers:ShouldLoad())
ui.gamepad = true
assert(not movers:ShouldLoad())
ui.gamepad = false
-- two Convenience switches; Quality of Life off turns both off
assert(db.moverSplit and movers.Wants("lootToasts") and movers.Wants("objectives"))
db.moveLootToasts = false
assert(not movers.Wants("lootToasts") and movers.Wants("objectives") and movers:ShouldLoad())
db.moveObjectives = false
assert(not movers:ShouldLoad(), "both off: the module stays away")
db.moveLootToasts, db.moveObjectives = nil, nil
db.enabled = false
assert(not movers:ShouldLoad(), "Quality of Life off")
db.enabled = nil
-- once: Move Any Window off had saved moveLootToasts false for all three, so objectives follow it
local old = { moveLootToasts = false }
ns.db.profile.tweaks = old
assert(not movers.Wants("objectives") and old.moverSplit and old.moveObjectives == false)
old.moveObjectives = nil
assert(movers.Wants("objectives"), "the carry-over runs once")
ns.db.profile.tweaks = db
movers:Init()
local rollHolder, toastHolder, objHolder = env.FlareUI_LootRolls, env.FlareUI_Toasts, env.FlareUI_BattlegroundObjectives
assert(select(2, container:GetPoint()) == rollHolder and loot:GetScale() == 1.2)
container:SetPoint("CENTER", env.UIParent, "CENTER")
container:SetHeight(75)
assert(container:GetPoint() == "BOTTOM" and container:GetHeight() == 1)
assert(base:GetPoint() == "BOTTOM" and select(2, base:GetPoint()) == toastHolder)
assert(toastHolder:GetPoint() == "TOPLEFT" and select(4, toastHolder:GetPoint()) == 25)
base:UpdateAnchors()
assert(anchors[1] == base and anchors[2] == toast)
assert(toast:GetScale() == 1.1 and queued:GetScale() == 1.1)
base.alertFrameSubSystems[3]:ShowAlert()
assert(newToast:GetScale() == 1.1)

-- four rolls stay on the screen: downward from a spot in its upper half (the default), upward from the lower half
do
    local height, y = env.UIParent:GetHeight(), nil
    rollHolder.GetCenter = function() return 0, y end
    for i = 1, 4 do container.rollFrames[i] = i == 1 and loot or frame("GroupLootFrame" .. i) end
    local function offsets()
        local list = {}
        for i = 1, 4 do list[i] = select(5, container.rollFrames[i]:GetPoint()) end
        return table.concat(list, ",")
    end
    y = height - 254   -- (the default spot's middle)
    env.GroupLootContainer_Update(container)
    assert(offsets() == "50,-50,-150,-250", "the first stays, the rest go under it: " .. offsets())
    for i = 1, 4 do
        local top = y - 50 + select(5, container.rollFrames[i]:GetPoint()) + 33.5
        assert(top <= height, "roll " .. i .. " is on the screen")
    end
    y = height * 0.2
    edit.callbacks.layout("Modern")
    assert(offsets() == "50,150,250,350", "from low on the screen, upward as Blizzard's: " .. offsets())
    container.rollFrames, rollHolder.GetCenter = {}, nil
end

local box = env.FlareUI_BattlegroundObjectivesBox
assert(box:IsShown() and not box:IsMouseEnabled() and objectives:GetScale() == 0.8)
assert(select(2, objectives:GetPoint()) == objHolder)
objectives.numWidgetsShowing = 0
objectives:RunScript("OnSizeChanged")
assert(not box:IsShown())
objectives.numWidgetsShowing = 2
objectives:RunScript("OnSizeChanged")
assert(box:IsShown())
ui.combat = true
edit.entries[objHolder].scale.set(nil, 125)
objectives:ClearAllPoints()
objectives:SetPoint("CENTER", env.UIParent, "CENTER")
assert(objectives:GetScale() == 0.8 and objectives:GetPoint() == "CENTER")
ui.combat = false
ui:emit("PLAYER_REGEN_ENABLED")
assert(objectives:GetScale() == 1.25 and select(2, objectives:GetPoint()) == objHolder)
env.EnhanceQoL = { Mover = { functions = { IsFrameEnabled = function() return true end } } }
objectives:ClearAllPoints()
objectives:SetPoint("CENTER", env.UIParent, "CENTER")
assert(objectives:GetPoint() == "CENTER", "the mover yields to EnhanceQoL")

-- the sample panels are drawn the first time Edit Mode opens, once
local function Parts(holder) return select("#", holder.preview:GetRegions()) + select("#", holder.preview:GetChildren()) end
for _, holder in ipairs({ rollHolder, toastHolder, objHolder }) do
    assert(Parts(holder) == 0, "no sample art before Edit Mode")
end
edit.callbacks.enter()
local drawn = {}
for _, holder in ipairs({ rollHolder, toastHolder, objHolder }) do
    assert(holder.preview:IsShown())
    assert(edit.frameSelections[holder]:GetFrameLevel() > holder.preview:GetFrameLevel())
    drawn[holder] = Parts(holder)
    assert(drawn[holder] > 0, "the sample is drawn")
end
assert(select("#", rollHolder.preview:GetRegions()) == 10 and select("#", toastHolder.preview:GetRegions()) == 4)
edit.callbacks.exit()
edit.callbacks.enter()
for _, holder in ipairs({ rollHolder, toastHolder, objHolder }) do
    assert(Parts(holder) == drawn[holder], "drawn once, not again on each Edit Mode")
end
edit.entries[toastHolder].move(nil, "Battle", "BOTTOM", 40.5, 155.6)
edit.callbacks.layout("Battle")
assert(toastHolder:GetPoint() == "BOTTOM" and select(4, toastHolder:GetPoint()) == 41)
edit.entries[toastHolder].scale.set(nil, 100)
assert(not db.toastScale and toast:GetScale() == 1 and newToast:GetScale() == 1)
edit.callbacks.exit()
assert(not rollHolder.preview:IsShown() and not toastHolder.preview:IsShown() and not objHolder.preview:IsShown())
print("PASS: movers' native hooks, saved layouts, scaling, combat deferral and Edit Mode")
