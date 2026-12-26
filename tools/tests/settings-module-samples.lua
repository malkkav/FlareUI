-- Run from the repository root: luajit tools/tests/settings-module-samples.lua
-- The settings pictures drawn by the modules themselves (chat, tooltips, tracker, meter, minimap, bags, radial, reminders):
-- every row that leads to one gets a picture, with each module on, off, or left to another addon.
local world = dofile("tools/tests/fixtures/whole-addon.lua")
local OWN = { chat = true, tooltip = true, tracker = true, meter = true, minimap = true, bags = true, radial = true, reminders = true }

local ui, ns, env = world({ verbose = false })
for _, file in ipairs({ "Copy", "Registry", "Preview", "PreviewSamples" }) do ui:load("Settings/" .. file .. ".lua", ns) end
env.Constants.InventoryConstants = { NumReagentBagSlots = 1 }
ns.Bags.RARITY_FROM = 2
env.Enum.ItemQuality = { Poor = 0, Common = 1, Uncommon = 2, Rare = 3, Epic = 4 }
env.C_Item.GetItemQualityColor = function() return 1, 1, 1 end
env.SetItemButtonCount = function() end
env.NineSliceUtil = { GetLayout = function() return {} end, ApplyLayout = function() end }
env.GetQuestDifficultyColor = function() return { r = 1, g = 0.8, b = 0 } end
env.C_QuestLog.GetQuestDifficultyLevel = function() return 5 end
env.SetItemButtonTexture = function(b, t) if b.icon then b.icon:SetTexture(t) end end
env.C_Minimap.GetNumTrackingTypes = function() return 0 end
env.ChatTypeInfo = setmetatable({}, { __index = function() return { r = 1, g = 1, b = 1 } end })
env.SecondsToClock = function(s) return ("%d:%02d"):format(s / 60, s % 60) end
env.BreakUpLargeNumbers, env.AbbreviateNumbers, env.AbbreviateLargeNumbers = tostring, tostring, tostring
do   -- (the wheel's slice lines)
    local class = getmetatable(env.UIParent)
    class.CreateLine = class.CreateTexture
    class.GetNumMaskTextures = function() return 0 end
end
local P = ns.SettingsPreview

local function Draw(label)
    local c = P.Create(env.UIParent, 280, 270)
    local errors, drawn = {}, {}
    env.geterrorhandler = function() return function(err) errors[#errors + 1] = tostring(err) end end
    for key, route in pairs(P.routes) do
        local kind = type(route) == "table" and route.kind or route
        if OWN[kind] then
            c.used = nil
            assert(P.Show(c, { kind = kind, key = key }), label .. ": " .. key .. " " .. tostring(errors[1]))
            assert((c.used or 0) > 0, label .. ": an empty picture for " .. key .. " (" .. kind .. ")")
            drawn[kind] = true
        end
    end
    for kind in pairs(OWN) do assert(drawn[kind], "no row leads to a " .. kind .. " picture") end
end
Draw("as installed")
ns.Chat.otherAddon = "Another Chat"
Draw("another addon draws the chat")
print("PASS: every module draws its own settings picture")
