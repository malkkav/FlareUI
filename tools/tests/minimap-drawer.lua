local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
function Widget:SetNormalAtlas(atlas) self:SetNormalTexture(atlas) end
function Widget:SetPushedAtlas(atlas) self:SetPushedTexture(atlas) end
function Widget:SetHighlightAtlas(atlas) self:SetHighlightTexture(atlas) end
function Widget:IsProtected() return false end
function Widget:IsOwned(owner) return self:GetOwner() == owner end
env.MinimapCluster = env.CreateFrame("Frame", "MinimapCluster", env.UIParent)
env.MinimapCluster.DielFrame = env.CreateFrame("Frame", nil, env.MinimapCluster)
env.Minimap = env.CreateFrame("Minimap", "Minimap", env.MinimapCluster)
env.GameTimeFrame = env.CreateFrame("Button", "GameTimeFrame", env.MinimapCluster)
env.C_Texture = { GetAtlasInfo = function(key) return key == "journal-atlas" and {} end }
env.C_AddOns = { IsAddOnLoaded = function() return false end, GetAddOnTitle = function() return nil end }
local menuOpen = false
env.Menu = { GetManager = function() return { IsAnyMenuOpen = function() return menuOpen end } end }
local fired = {}
local objects = {
    Alpha = {
        label = "|cff33bb22Alpha|r", icon = "journal-atlas", type = "launcher",
        OnTooltipShow = function(tip) tip:AddLine("Alpha launcher") end,
        OnClick = function(_, button) fired[#fired + 1] = "alpha:" .. button; menuOpen = button == "RightButton" end,
    },
    Beta = {
        type = "data source", text = "Time left 00:59", icon = 200, iconCoords = { 0.1, 0.9, 0.1, 0.9 },
        OnEnter = function() fired[#fired + 1] = "beta:enter" end,
        OnLeave = function() fired[#fired + 1] = "beta:leave" end,
    },
}
local icons = {}
for _, name in ipairs({ "Alpha", "Beta" }) do
    icons[name] = env.CreateFrame("Button", "LibDBIcon10_" .. name, env.Minimap)
    icons[name]:SetScript("OnClick", function() error("original broker frame should be parked") end)
end
env.AddonCompartmentFrame = {
    registeredAddons = {
        { text = "Alpha", icon = "journal-atlas", func = function() error("duplicated broker entry") end },
        { text = "FlareUI", icon = 300, func = function(_, state) fired[#fired + 1] = "flare:" .. state.buttonName end },
        { text = "Zephyr", icon = 400, func = function(_, state) fired[#fired + 1] = "zephyr:" .. state.buttonName end },
    },
}
local foreign = env.CreateFrame("Button", "SomeOtherMinimapButton", env.Minimap)
foreign:SetSize(32, 32)

foreign:SetScript("OnClick", function() fired[#fired + 1] = "foreign" end)
local pin = env.CreateFrame("Button", "QuestiePin12", env.Minimap)
pin:SetSize(14, 14)
pin:SetScript("OnClick", function() error("a pin cannot be an addon button") end)
-- TomTom's waypoint pins are pins, not an addon (the list showed "TTMinimapButton2")
local waypoint = env.CreateFrame("Button", "TTMinimapButton2", env.Minimap)
waypoint:SetSize(16, 16)
waypoint:SetScript("OnClick", function() error("a TomTom waypoint cannot be an addon button") end)
local brokerCallback
env.LibStub = function(name)
    if name == "LibSharedMedia-3.0" then
        return { IsValid = function() return true end, Fetch = function(_, _, key) return "Media/" .. key end }
    elseif name == "LibDBIcon-1.0" then
        return {
            GetButtonList = function()
                local names = {}
                for key in pairs(icons) do names[#names + 1] = key end
                return names
            end,
            GetMinimapButton = function(_, key) return icons[key] end,
            RegisterCallback = function(_, event, callback)
                assert(event == "LibDBIcon_IconCreated"); brokerCallback = callback
            end,
        }
    elseif name == "LibDataBroker-1.1" then
        return { GetDataObjectByName = function(_, key) return objects[key] end }
    end
end

local db = { sundial = false, bagHover = true, bagButtonSize = 125 }
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    db = { profile = { minimap = db } },
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    BorderEdgeSize = function(_, v) return v end,
    CopyStrata = function(target, source) target:SetFrameStrata(source:GetFrameStrata()) end,
    OwnGameTooltip = function(owner, anchor)
        env.GameTooltip:SetOwner(owner, anchor)
        env.GameTooltip.lines = nil
    end,
    Conditions = { Set = function(value)
        local t = {}
        for token in value:gmatch("[^,]+") do t[token] = true end
        return t
    end },
    Minimap = { UpdateFlareButton = function() ui.flareUpdates = (ui.flareUpdates or 0) + 1 end },
}
ui:load("Modules/MinimapBag.lua", ns)
local bag = ns.MinimapBag
assert(bag.Style() == "blizzard" and bag:IsOn() and bag.ButtonSize() == 30)
assert(bag.ButtonSize(12) == 12 and bag.ButtonSize(999) == 36)
bag.ApplyStyle()
local dial = env.MinimapCluster.DielFrame
dial:SetAlpha(0.75)
assert(dial:IsShown() and dial:GetAlpha() == 0, "hidden sundial stays active without showing")
-- the settings' list asks for the buttons while no drawer runs: they stay on the map
do
    local names = {}
    for _, choice in ipairs(bag.AddonChoices()) do names[choice[2]] = true end
    assert(names.Alpha and names.Beta, "listed")
    assert(icons.Alpha:GetParent() == env.Minimap and icons.Beta:GetParent() == env.Minimap and foreign:GetParent() == env.Minimap)
end
bag:Init()
ui:flushTimers()
local drawer, badge = env.FlareUI_MinimapBag, env.FlareUI_DrawerButton
assert(not drawer:IsShown() and badge.Text:GetText() == "5")
assert(icons.Alpha:GetParent() ~= env.Minimap and foreign:GetParent() == drawer and pin:GetParent() == env.Minimap)
assert(bag.FlareIn())
local function button(name)
    return ui:find(function(w)
        return w:GetParent() == drawer and w:IsVisible() and w.entry and w.entry.name == name
    end)
end
badge:Click()
assert(drawer:IsShown() and button("Alpha").icon:GetAtlas() == "journal-atlas")
assert(button("Beta").entry.label == "Beta" and button("Alpha"):GetWidth() == 30)
button("Alpha"):RunScript("OnEnter")
assert(env.GameTooltip:IsShown() and env.GameTooltip.lines[1] == "Alpha launcher")
button("Beta"):RunScript("OnEnter")
button("Beta"):RunScript("OnLeave")
assert(fired[1] == "beta:enter" and fired[2] == "beta:leave" and not env.GameTooltip:IsShown())
button("Alpha"):Click("RightButton")
ui:flushTimers()
assert(drawer:IsShown() and fired[3] == "alpha:RightButton", "an addon's open menu keeps its owner visible")
menuOpen = false
button("Zephyr"):Click()
ui:flushTimers()
assert(not drawer:IsShown() and fired[4] == "zephyr:LeftButton")
assert(waypoint:GetParent() == env.Minimap, "TomTom's waypoint stays a pin on the map")
-- an addon's own menu docked to the icon (ItemRack's set list) keeps the drawer open too
do
    badge:Click()
    env.ItemRackMenuFrame = env.CreateFrame("Frame", "ItemRackMenuFrame", env.UIParent)
    button("Zephyr"):Click()
    ui:flushTimers()
    assert(drawer:IsShown(), "ItemRack's menu open: the drawer it docks to stays")
    env.ItemRackMenuFrame:Hide()
    button("Zephyr"):Click()
    ui:flushTimers()
    assert(not drawer:IsShown(), "no menu: the drawer closes after the click")
    env.ItemRackMenuFrame = nil
    fired[#fired] = nil; fired[#fired] = nil
end

badge:RunScript("OnEnter")
assert(drawer:IsShown() and badge.Add:IsShown())
local hover = ui:find(function(w) return w:IsShown() and w ~= drawer and w:GetScript("OnUpdate") end)
drawer.mouseOver = true
hover:RunScript("OnUpdate", 0.2)
assert(drawer:IsShown())
drawer.mouseOver = false
hover:RunScript("OnUpdate", 0.1)
assert(drawer:IsShown())
hover:RunScript("OnUpdate", 0.06)
assert(not drawer:IsShown())
badge:RunScript("OnLeave")
assert(not badge.Add:IsShown())

badge:Click()
local handle = bag.GetCatcher(1)
handle:RunScript("OnDragStart")
ui.cursorX, ui.cursorY = drawer:GetLeft() + 9 + 34 * 2, drawer:GetTop() - 10
drawer:RunScript("OnUpdate", 0.1)
assert(select(2, button("Alpha"):GetPoint()) == env.UIParent)
ui:emit("GLOBAL_MOUSE_UP")
assert(db.bagOrder[3] == "ldb:Alpha")
ui:flushTimers()
db.bagButtonSize = 150
bag.SizeChanged()
assert(button("Alpha"):GetWidth() == 36)
-- smaller than the normal 24 px too, down to half, and the drawer shrinks with them
do
    local wide = drawer:GetWidth()
    db.bagButtonSize = 50
    bag.SizeChanged()
    assert(button("Alpha"):GetWidth() == 12 and drawer:GetWidth() < wide)
    db.bagButtonSize = 10
    assert(bag.ButtonSize() == 12, "never under half")
    db.bagButtonSize = 150
    bag.SizeChanged()
    assert(button("Alpha"):GetWidth() == 36 and drawer:GetWidth() == wide)
end
badge.left = 1700
bag.Reanchor()
assert(drawer:GetPoint():find("RIGHT", 1, true))
-- Drawer Opens (12-18): Left and Right override the side; Centre puts it straight under or over the badge
db.bagSide = "right"
bag.Reanchor()
assert(select(1, drawer:GetPoint()):find("LEFT", 1, true) and select(3, drawer:GetPoint()):find("RIGHT", 1, true), "opens right of the badge")
db.bagSide = "center"
bag.Reanchor()
local point, _, relative = drawer:GetPoint()
assert((point == "TOP" and relative == "BOTTOM") or (point == "BOTTOM" and relative == "TOP"), point .. " " .. tostring(relative))
db.bagSide = "left"
badge.left = 10
bag.Reanchor()
assert(select(1, drawer:GetPoint()):find("RIGHT", 1, true), "opens left of the badge on the left of the screen too")
db.bagSide, badge.left = nil, 1700
bag.Reanchor()
ui:emit("GLOBAL_MOUSE_DOWN")
assert(not drawer:IsShown())

bag.AddonChoices()
bag.SetInDrawer("alpha,beta,zephyr")
assert(not bag.FlareSelected() and not bag.FlareIn() and ui.flareUpdates == 1)
badge:Click()
assert(not button("FlareUI") and button("Zephyr"))
local sample = bag.CreateSample(env.UIParent)
local width, height, count = bag.DrawSample(sample, { flareIn = true, buttonSize = 36 })
assert(width > height and count == 5 and sample.icons[3].icon:GetTexture():find("Icon.png", 1, true))
assert(not sample.icons[4]:IsShown())
local extra = env.CreateFrame("Button", "LibDBIcon10_Later", env.Minimap)
icons.Later, objects.Later = extra, { label = "Later", icon = 500 }
brokerCallback(nil, extra, "Later")
assert(extra:GetParent() ~= env.Minimap)
ui:emit("ADDON_LOADED")
ui:flushTimers()
assert(button("Later") and badge.Text:GetText() == "5")
-- (12-18, #322) a button its addon hides (LibDBIcon's hide) leaves the drawer too
ui:emit("GLOBAL_MOUSE_DOWN")
extra.db = { hide = true }
badge:Click()
assert(not button("Later") and extra:GetParent() ~= env.Minimap, "hidden by its addon: out of the drawer, still off the map")
ui:emit("GLOBAL_MOUSE_DOWN")
extra.db = nil
db.flareButton = false
bag.FlareChanged()
assert(not bag.FlareOn() and not bag.FlareIn())
-- a button faded on the map's edge isn't a blank cell in the drawer; an unticked button
-- keeps its addon's compartment entry out (it showed twice); a button named only by its frame takes
-- its compartment title (one row in Addons in the Drawer, not two)
function Widget:GetTextureFileID() return type(self.texture) == "number" and self.texture or nil end
local function NewButton(name, icon)
    local b = env.CreateFrame("Button", name, env.Minimap)
    b:SetSize(31, 31)
    b:SetScript("OnClick", function() end)
    b:CreateTexture():SetTexture(icon)
    return b
end
local wl, lfg = NewButton("wlMinimapButton", 700), NewButton("LFGForeverMinimapButton", 800)
wl:SetAlpha(0)
wl.FlareUI_EdgeFaded = true
local listed = env.AddonCompartmentFrame.registeredAddons
listed[#listed + 1] = { text = "Wowhead Looter", icon = 700, func = function() error("shown twice") end }
listed[#listed + 1] = { text = "LFG Forever", icon = "friends-atlas", func = function() error("shown twice") end }
db.bagLeave["frame:LFGForeverMinimapButton"] = true
ui:emit("GLOBAL_MOUSE_DOWN")
badge:Click()
assert(wl:GetParent() == drawer and wl:GetAlpha() == 1 and not wl.FlareUI_EdgeFaded, "a faded button shows")
assert(lfg:GetParent() == env.Minimap and not button("LFG Forever") and not button("Wowhead Looter"))
local rows = {}
for _, row in ipairs(bag.AddonChoices()) do rows[row[2]] = (rows[row[2]] or 0) + 1 end
assert(rows["Wowhead Looter"] == 1 and not rows.wlMinimapButton and rows["LFG Forever"] == 1 and not rows.LFGForeverMinimapButton)
ui:emit("GLOBAL_MOUSE_DOWN")
-- an unticked button whose compartment entry has a longer title: the entry stays out with it
do
    listed[#listed + 1] = { text = "Beta! Damage Reader", icon = 901, func = function() error("back in the drawer") end }
    db.bagLeave["ldb:Beta"] = true
    badge:Click()
    assert(not button("Beta") and not button("Beta! Damage Reader"))
    ui:emit("GLOBAL_MOUSE_DOWN")
    db.bagLeave["ldb:Beta"] = nil
    listed[#listed] = nil
end
-- a button whose name and icon don't match its menu entry: the addon that made it tells. One row, one button
do
    local wse, biome = NewButton("WSEMinimapButton", 910), NewButton("BiomeInfoMinimapButton", 911)
    function wse:GetSourceLocation() return "Interface/AddOns/WowSimsExporter/Minimap.lua:41" end
    function biome:GetSourceLocation() return "Interface/AddOns/BiomeTracker/Button.lua:3" end
    local title = env.C_AddOns.GetAddOnTitle
    env.C_AddOns.GetAddOnTitle = function(addon) return addon == "BiomeTracker" and "|cff00ff00Biome Ahead|r" or nil end
    listed[#listed + 1] = { text = "WowSims Exporter", icon = 920, func = function() error("shown twice") end }
    listed[#listed + 1] = { text = "Biome Ahead", icon = 921, func = function() error("shown twice") end }
    db.bagLeave["compartment:Biome Ahead"] = true   -- the workaround: one of the two unticked
    badge:Click()
    assert(wse:GetParent() == drawer and biome:GetParent() == drawer, "both buttons in the drawer")
    assert(not button("WowSims Exporter") and not button("Biome Ahead"), "and no second entry")
    assert(not db.bagLeave["compartment:Biome Ahead"], "the unticked duplicate is forgotten")
    local count = {}
    for _, row in ipairs(bag.AddonChoices()) do count[row[2]] = (count[row[2]] or 0) + 1 end
    assert(count["WowSims Exporter"] == 1 and count["Biome Ahead"] == 1 and not count.WSEMinimapButton and not count.BiomeInfoMinimapButton)
    ui:emit("GLOBAL_MOUSE_DOWN")
    listed[#listed], listed[#listed - 1] = nil, nil
    env.C_AddOns.GetAddOnTitle = title
end
-- a frame with thousands of children (a gathering addon's pins) is not listed
local crowded = env.CreateFrame("Frame", nil, env.UIParent)
env.CreateFrame("Button", nil, crowded)
assert(#bag.Children(crowded) == 1 and #bag.Children(nil) == 0)
function crowded:GetNumChildren() return 9000 end
function crowded:GetChildren() error("stack overflow") end
assert(#bag.Children(crowded) == 0 and #bag.ForeignButtons(crowded) == 0)
print("PASS: minimap drawer deduplication, click routing, hover, ordering, sizing and late registrations")

-- the sweeps match a named frame against the skip and pin lists once: the verdict is kept per frame
do
    local field = env.CreateFrame("Frame", nil, env.UIParent)
    local function Clickable(name)
        local b = env.CreateFrame("Button", name, field)
        b:SetSize(20, 20)
        b:SetScript("OnClick", function() end)
        return b
    end
    local pin, own, addon = Clickable("GatherMatePin7"), Clickable("MiniMapTracking2"), Clickable("SomeAddonMinimapButton")
    local found = bag.ForeignButtons(field)
    assert(#found == 1 and found[1] == addon, "pins and Blizzard's buttons left out, the addon's button found")
    assert(bag.namePasses[pin] == false and bag.namePasses[own] == false and bag.namePasses[addon] == true)
    -- (a name the client never changes: the kept verdict answers, no list is matched again)
    pin.name = "SomeOtherMinimapButton"
    found = bag.ForeignButtons(field)
    assert(#found == 1 and found[1] == addon, "the kept verdicts answer the next sweep")
    -- a library-made icon named after the map is still an addon's
    local lib = Clickable("MinimapButton_Lib_LibDBIcon_Thing")
    found = bag.ForeignButtons(field)
    assert(#found == 2 and bag.namePasses[lib] == true)
end
print("PASS: minimap drawer keeps each frame's name verdict")
