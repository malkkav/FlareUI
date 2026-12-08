-- FlareUI Borders on the pet bar (#185: the whole ActionBars module, driven by Refresh, Blizzard's
-- UpdateButtonArt / SetChecked and the end of combat). The skin keeps Blizzard's checked texture on its
-- button and shows the pet's command over the border and over the optional Active Highlight.
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local noop = function() end
local db = { enabled = true, flareBorders = true, activeHighlight = true }
local ns = {
    modules = {},
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { actionbars = db, fcm = { bars = {} } }, global = {} },
    BORDER_COLOR = { r = 1, g = 1, b = 1 },
    PALETTE = { bronze4 = { 0.80, 0.60, 0.34 } },
    BorderEdgeSize = function(_, size) return size end,
    FCMActive = function() return false end,
    CharDB = function() return {} end,
    IsGamepadUI = function() return false end,
}
function ns.db.RegisterCallback() end
local ace = { Embed = noop }
function env.LibStub(name)
    if name == "LibSharedMedia-3.0" then return { Fetch = function() return "border" end } end
    if name == "FlareEditMode" then return { SettingType = { Slider = 1 } } end
    if name == "AceEvent-3.0" or name == "AceTimer-3.0" or name == "AceHook-3.0" then return ace end
    error("unexpected library " .. name)
end
env.C_ActionBar = {
    HasAction = function() return false end,
    IsAutoRepeatAction = function() return false end,
    IsCurrentAction = function() return false end,
}
env.C_Spell = { GetSpellName = function() return nil end }
function env.GetActionInfo() return nil end
env.EventUtil = { ContinueOnAddOnLoaded = noop }
env.C_AddOns.IsAddOnLoaded = function() return false end
env.C_CVar = { GetCVar = function() return "1" end, SetCVar = noop }
env.UnitClass = function() return "Warlock", "WARLOCK" end
env.Enum = { EditModeBagsSetting = { Size = 1 } }
env.RegisterStateDriver = noop
env.canaccessvalue = function() return true end
env.print = noop
local Widget = getmetatable(env.UIParent)
function Widget:SetFrameRef() end
function Widget:SetLooping() end

-- Nothing may be created on a pet button in combat.
local petButtons = {}
local function onPetButton(frame)
    while frame do
        if petButtons[frame] then return true end
        frame = frame:GetParent()
    end
    return false
end
local createFrame, createTexture = env.CreateFrame, Widget.CreateTexture
function env.CreateFrame(kind, name, parent, template)
    assert(not (ui.combat and onPetButton(parent)), "pet indicator frames must be created outside combat")
    return createFrame(kind, name, parent, template)
end
function Widget:CreateTexture(...)
    assert(not (ui.combat and onPetButton(self)), "pet indicators must be created outside combat")
    return createTexture(self, ...)
end

local function Button(name, id)
    local button = env.CreateFrame("CheckButton", name, env.UIParent)
    button.id = id
    button.icon = button:CreateTexture()
    button.icon:SetSize(30, 30)
    button.NormalTexture, button.CheckedTexture, button.Flash = button:CreateTexture(), button:CreateTexture(), button:CreateTexture()
    function button:GetID() return self.id end
    -- The reported client loses the association when this native texture is reparented.
    function button:GetCheckedTexture()
        return self.CheckedTexture:GetParent() == self and self.CheckedTexture or nil
    end
    -- The relevant operations in Blizzard's UpdateButtonState, including its alpha change.
    function button:UpdatePetState(active, attack)
        if active then self:GetCheckedTexture():SetAlpha(attack and 0.5 or 1) end
        self:SetChecked(active)
    end
    button.UpdateButtonArt = noop   -- (Blizzard's art refresh: FlareUI skins again after it)
    return button
end
local pet, pet2 = Button("PetActionButton1", 1), Button("PetActionButton2", 2)
petButtons[pet], petButtons[pet2] = true, true
local ordinary = Button("ActionButton1", 1)
ordinary.action = 1
env.PetActionBar = { actionButtons = { pet }, Update = noop }   -- (the second pet slot joins later)

setfenv(assert(loadfile("Shared.lua")), ui.env)("FlareUI", ns)   -- (the shared bar list and spell lookups)
ui:load("Modules/ActionBars.lua", ns)
local bars, moduleEvents = ns.ActionBars, {}
function bars:RegisterEvent(event, method) moduleEvents[event] = method end
function bars:SecureHook(...) return env.hooksecurefunc(...) end
local function send(event) bars[moduleEvents[event]](bars, event) end

-- the pet command's indicator: its own textures above the border, shown and not see-through
local function indicators(button)
    local border = button.FlareUI_Border
    if not border or not border:IsShown() then return 0 end
    local count = 0
    for _, texture in ipairs({ (button.FlareUI_PetState or border):GetRegions() }) do
        if texture:IsShown() and texture:GetAlpha() > 0 then count = count + 1 end
    end
    return count
end
local function visibleIndicator(button) return indicators(button) > 0 end
local function indicatorAlpha(button)
    for _, texture in ipairs({ button.FlareUI_PetState:GetRegions() }) do
        if texture:IsShown() then return texture:GetAlpha() end
    end
end

pet:UpdatePetState(true, false)
bars:Init()
local ok, err = pcall(pet.UpdatePetState, pet, true, false)
assert(ok, "skinning must not break Blizzard GetCheckedTexture: " .. tostring(err))
assert(pet:GetCheckedTexture() == pet.CheckedTexture, "the native checked texture must stay associated with its button")
assert(pet.Flash:GetParent() == pet, "the native attack flash must remain on its button")
assert(visibleIndicator(pet), "a selected pet command must remain visible over the skin")
assert(indicators(pet) >= 2, "a selected pet command needs an icon light as well as an outline")
local activeHighlight = pet.FlareUI_Active
assert(activeHighlight and activeHighlight:IsShown(), "the optional active highlight should be shown when enabled")
assert(pet.FlareUI_PetState and pet.FlareUI_PetState:GetFrameLevel() > activeHighlight:GetFrameLevel(),
    "pet command state must be above the optional active highlight when it is enabled")
db.activeHighlight = false
bars:Refresh()
assert(not activeHighlight:IsShown() and visibleIndicator(pet),
    "turning the optional active highlight off must leave the pet command state visible")
db.activeHighlight = true
bars:Refresh()
assert(activeHighlight:IsShown() and visibleIndicator(pet),
    "turning the optional active highlight back on must leave the pet command state visible")

pet:UpdatePetState(false, false)
assert(not visibleIndicator(pet) and not activeHighlight:IsShown(), "an unselected command must not stay highlighted")
pet:UpdatePetState(true, true)
assert(visibleIndicator(pet) and pet:GetCheckedTexture():GetAlpha() == 0.5, "pet attack must remain visible with Blizzard alpha intact")
assert(indicatorAlpha(pet) == 0.5, "the new indicator must follow Blizzard attack alpha")
pet:UpdatePetState(true, false)
assert(indicatorAlpha(pet) == 1, "the indicator must brighten again for a non-attack command")
pet:UpdateButtonArt()   -- Blizzard may refresh button art repeatedly.
assert(visibleIndicator(pet) and pet:GetCheckedTexture() == pet.CheckedTexture)
db.flareBorders = false
bars:Refresh()
assert(not visibleIndicator(pet) and pet:GetCheckedTexture() == pet.CheckedTexture, "disabling the skin must leave the native state intact")
pet:UpdatePetState(false, false)
pet:UpdatePetState(true, false)
db.flareBorders = true
bars:Refresh()
assert(visibleIndicator(pet), "re-enabling the skin must reflect the current pet command")
ui.combat = true
pet:UpdatePetState(false, false)
assert(not visibleIndicator(pet), "the indicator must clear when the pet state changes in combat")
pet:UpdatePetState(true, true)
pet:UpdateButtonArt()
assert(visibleIndicator(pet), "an existing indicator must continue to update in combat")
ui.combat = false

assert(ordinary.FlareUI_Border and ordinary.FlareUI_Border:IsShown(), "ordinary buttons get the border")
assert(not ordinary.FlareUI_PetState and not visibleIndicator(ordinary), "ordinary action buttons must not receive pet command indicators")

-- A pet slot that appears in combat: its indicator waits for the end of the fight.
assert(not pet2.FlareUI_PetState and not bars._pendingRefresh)
env.PetActionBar.actionButtons[2] = pet2
ui.combat = true
pet2:UpdateButtonArt()
assert(bars._pendingRefresh, "creating the pet indicator in combat must wait until combat ends")
assert(pet2:GetCheckedTexture() == pet2.CheckedTexture, "combat must preserve the native checked texture")
ui.combat = false
send("PLAYER_REGEN_ENABLED")
assert(not bars._pendingRefresh and pet2.FlareUI_PetState)
pet2:UpdatePetState(true, false)
assert(visibleIndicator(pet2), "the deferred update must restore the pet command indicator")

print("PASS: pet skin preserves the native checked texture and shows command state across toggles and combat deferral")
