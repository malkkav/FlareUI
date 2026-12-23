-- Run from the repository root: luajit tools/tests/groupframes-party-fixes.lua
-- Party frames: the cast bar moves the auras on the side the style in use puts it, and a Total RP 3
-- update redraws each frame's name by that frame's own rule.
local ui, ns, unit = assert(loadfile("tools/tests/fixtures/party-world.lua"))(true)
local env = ui.env
env.AuraUtil = { AuraUpdateChangedType = { Buff = 1, Dispel = 2 } }
env.Enum.CustomAuraButtonDispelTypeTextureStyle = { Icon = 1, PreserveAsset = 2, Border = 3 }
env.C_StringUtil = { CreateNumericRuleFormatter = function() return nil end }
local Widget = getmetatable(env.UIParent)
function Widget:SetReverse(value) self.reverseCooldown = value end
function Widget:SetMouseMotionEnabled(value) self.mouseMotion = value end

local party = ns.db.profile.unitframes.party
party.showSolo, party.targets, party.pets = true, true, true
party.style = "classic"
party.classic.castbar, party.classic.castbarPosition = true, "BOTTOM"
local pf = ns.PartyFrames
pf:Init()
local a = env.FlareUI_Party1
assert(a.Cast and a.Cast.onShownChanged, "the classic tile has a cast bar")

-- Cast bar Above in the style switched to: a cast pushes the auras above the frame past the bar
do
    party.style = "raid"
    party.raid.castbar, party.raid.castbarPosition, party.raid.castHeight = true, "TOP", 16
    party.raid.buffs, party.raid.debuffs = "ABOVE_WIDE", "INSIDE_TOPRIGHT"
    pf:Refresh()
    local above = assert(a.AuraPos.ABOVE_WIDE).container
    assert(above:IsShown())
    local function lift() return select(5, above:GetPoint()) end
    local before = lift()
    a.Cast:Show()
    a.Cast.onShownChanged(a.Cast)
    assert(lift() > before, "the auras above move past a cast bar shown above (style switched after the first layout)")
    a.Cast:Hide()
    party.style = "classic"
    pf:Refresh()
end

-- Total RP 3 data: the party target keeps its first name only, Edit Mode's samples keep theirs
do
    local target = env.FlareUI_PartyTarget1
    unit.party1target.surname = "Queen"
    pf:Refresh()
    assert(target:IsShown() and target.Name:GetText() == "Spider")
    ns.RP.Changed()
    ui:flushTimers()
    assert(target.Name:GetText() == "Spider", "a party target shows the first name only: " .. tostring(target.Name:GetText()))

    party.classic.castbar = false   -- (no sample cast: the fixture has no duration objects)
    pf:Refresh()
    ui.editing = true
    local libEdit = env.LibStub("FlareEditMode")
    libEdit.callbacks.enter()
    local sample = a.Name:GetText()
    assert(sample ~= "Mira Reed")
    ns.RP.Changed()
    ui:flushTimers()
    assert(a.Name:GetText() == sample, "Edit Mode's sample name stays")
    ui.editing = false
    libEdit.callbacks.exit()
    assert(a.Name:GetText() == "Mira Reed")
    unit.party1target.surname = nil
end

-- (12-16, DamngedEllimist) your weapon enchants lead the buffs row on your own party tile, and only there
do
    party.showPlayer = true
    local enchants, shownCount = {}, nil
    ns.Auras = {
        ReadEnchants = function() return enchants end,
        ShowEnchants = function(holder, list)
            shownCount = #list
            holder.enchants = holder.enchants or {}
            for i = 1, math.max(#list, #holder.enchants) do
                local b = holder.enchants[i] or env.CreateFrame("Frame", nil, holder)
                holder.enchants[i] = b
                b.enchant = list[i]
            end
        end,
    }
    pf:Refresh()
    local me = assert(env.FlareUI_Party0, "your own tile")
    assert(me.fuiUnit == "player")
    local lead = assert(me.enchantLead, "your tile keeps room before its buffs")
    assert(not a.enchantLead, "a party member's tile has none")
    enchants[1] = { weapon = { inv = 16 }, duration = 1800, charges = 0, expires = 0 }
    pf.UpdateEnchants()
    local holder = assert(me.FlareUI_Enchants)
    assert(shownCount == 1 and holder.leadCount == 1, "one enchant shown, room for one")
    -- (7.3.12: anchored to the aura container, the game refused it. On the tile, where the row starts)
    local _, rel = holder.enchants[1]:GetPoint(1)
    assert(rel ~= lead.container, "never anchored to the aura container")
    assert(rel == me or rel == me.Health, "anchored where the buffs row starts")
    -- a cast bar on the buffs' side: the enchants move past it with the buffs, and back
    me.enchantLead.pos = "BELOW"
    pf.PlaceEnchants(me)
    local function height() return select(5, holder.enchants[1]:GetPoint(1)) end
    local rest = height()
    party.classic.castbar, party.classic.castbarPosition = true, "BOTTOM"
    me.Cast:Show()
    me.Cast.onShownChanged(me.Cast)
    assert(height() < rest, "the enchants move past the cast bar with the buffs")
    me.Cast:Hide()
    me.Cast.onShownChanged(me.Cast)
    assert(height() == rest, "and back when the cast ends")
    enchants[1] = nil
    pf.UpdateEnchants()
    assert(shownCount == 0 and holder.leadCount == 0, "gone with the enchant")
    ns.Auras, party.showPlayer = nil, false
    pf:Refresh()
end
print("PASS: party frames cast bar auras follow the style in use; RP names keep each frame's rule")
