local createWorld = dofile("tools/tests/fixtures/unitframes-ui.lua")

-- Each standalone druid bar replaces Blizzard's display even when it is the only bar enabled.
for _, key in ipairs({ "energy", "rage" }) do
    local resource = { enabled = true, bars = { [key] = { enabled = true } } }
    local ui, ns = createWorld({ resource = resource, units = { player = {} } })
    local env = ui.env
    ns.defaults.profile.unitframes.resource = { bars = {} }
    env.Enum = { PowerType = { Mana = 0, Rage = 1, Energy = 3, ComboPoints = 4 } }
    env.UnitClass = function() return "Druid", "DRUID" end
    env.UnitPowerType = function()
        if key == "energy" then return 3, "ENERGY" end
        return 1, "RAGE"
    end
    env.UnitPower = function() return 30 end
    env.UnitPowerMax = function() return 100 end
    env.EventUtil = { ContinueOnAddOnLoaded = function() end }

    local editMode = env.LibStub("FlareEditMode")
    editMode.SettingType = { Slider = 1, Checkbox = 2, Dropdown = 3, Expander = 4 }
    function editMode:AddFrame() end
    function editMode:AddFrameSettings() end
    function editMode:GetActiveLayoutName() return "Modern" end

    local display = env.CreateFrame("Frame", "PersonalResourceDisplayFrame", env.UIParent)
    display:Show()
    ui:load("Modules/ResourceBars.lua", ns)
    ns.ResourceBars:Init()

    assert(ns.ResourceBars:GetHolder(key):IsShown(), key .. " bar should be shown")
    assert(not display:IsShown(), key .. " bar should hide Blizzard's Personal Resource Display")
end

print("PASS: each standalone druid bar replaces Blizzard's Personal Resource Display")
