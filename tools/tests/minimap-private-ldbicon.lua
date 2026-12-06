-- Run from the repository root: luajit tools/tests/minimap-private-ldbicon.lua
-- Verifies MinimapBag handling of private/renamed LibDBIcon10_* buttons backed by LibDataBroker-1.1.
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
env.C_Texture = { GetAtlasInfo = function() return nil end }
env.C_AddOns = { IsAddOnLoaded = function() return false end, GetAddOnTitle = function() return nil end }
env.Menu = { GetManager = function() return { IsAnyMenuOpen = function() return false end } end }

local fired = {}
local objects = {
    StdBroker = {
        label = "StdBroker", icon = 101, type = "launcher",
        OnClick = function(_, btn) fired[#fired + 1] = "std:" .. btn end,
    },
    Compass = {
        label = "Compass", icon = 202, type = "launcher",
        OnTooltipShow = function(tip) tip:AddLine("Compass tooltip") end,
        OnClick = function(_, btn) fired[#fired + 1] = "compass:" .. btn end,
    },
    Muted = {
        label = "Muted", icon = 303, type = "launcher",
        OnClick = function(_, btn) fired[#fired + 1] = "muted:" .. btn end,
    },
}

-- Standard LibDBIcon-1.0 button
local stdIcon = env.CreateFrame("Button", "LibDBIcon10_StdBroker", env.Minimap)
stdIcon:SetSize(31, 31)
stdIcon:SetScript("OnClick", function() error("standard LibDBIcon frame should be parked") end)

-- Private LibDBIcon10_* button (not registered in shared LibDBIcon-1.0, backed by LDB)
local compassBtn = env.CreateFrame("Button", "LibDBIcon10_Compass", env.Minimap)
compassBtn:SetSize(31, 31)
compassBtn:SetPoint("CENTER", env.Minimap, "CENTER", -42, 18)
compassBtn:SetScript("OnClick", function() error("private LibDBIcon frame should be parked, not clicked directly") end)

-- Private LibDBIcon10_* button hidden by its own addon settings at login
local mutedBtn = env.CreateFrame("Button", "LibDBIcon10_Muted", env.Minimap)
mutedBtn:SetSize(31, 31)
mutedBtn:SetPoint("CENTER", env.Minimap, "CENTER", 30, -20)
mutedBtn:SetScript("OnClick", function() end)
mutedBtn.db = { hide = true }
mutedBtn:Hide()

-- Look-alike duplicate frame sharing standard LibDBIcon name
local dupStdBtn = env.CreateFrame("Button", "LibDBIcon10_StdBroker", env.Minimap)
dupStdBtn:SetSize(31, 31)
dupStdBtn:SetScript("OnClick", function() end)

-- AddonCompartment entry duplicating Compass (should be deduplicated both inside drawer and when unticked)
env.AddonCompartmentFrame = {
    registeredAddons = {
        { text = "Compass", icon = 202, func = function() error("duplicate compartment entry for Compass") end },
    },
}

local stdIcons = { StdBroker = stdIcon }
env.LibStub = function(name)
    if name == "LibSharedMedia-3.0" then
        return { IsValid = function() return true end, Fetch = function(_, _, key) return "Media/" .. key end }
    elseif name == "LibDBIcon-1.0" then
        return {
            GetButtonList = function() return { "StdBroker" } end,
            GetMinimapButton = function(_, key) return stdIcons[key] end,
            RegisterCallback = function() end,
        }
    elseif name == "LibDataBroker-1.1" then
        return { GetDataObjectByName = function(_, key) return objects[key] end }
    end
end

local db = { sundial = false, flareButton = false }
local pulls, lifts = 0, 0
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
    Minimap = {
        PullButtonsIn = function() pulls = pulls + 1 end,
        LiftMapButtons = function() lifts = lifts + 1 end,
    },
}

ui:load("Modules/MinimapBag.lua", ns)
local bag = ns.MinimapBag
bag:Init()
ui:flushTimers()

local drawer, badge = env.FlareUI_MinimapBag, env.FlareUI_DrawerButton
local function drawerButtons(name)
    local found = {}
    for _, w in ipairs({ drawer:GetChildren() }) do
        if w:IsVisible() and w.entry and w.entry.name == name then
            found[#found + 1] = w
        end
    end
    return found
end

-- 1. Private LibDBIcon button is parked off Minimap (not adopted into drawer) and shown once as an LDB cell
assert(compassBtn:GetParent() ~= env.Minimap and compassBtn:GetParent() ~= drawer, "private LibDBIcon frame is parked")
assert(mutedBtn:GetParent() == env.Minimap, "addon-hidden private LibDBIcon frame is left alone on Minimap")

badge:Click()
assert(drawer:IsShown())
assert(#drawerButtons("Compass") == 1, "Compass shown once (compartment entry deduplicated)")
assert(#drawerButtons("StdBroker") == 1, "StdBroker shown once (look-alike not duplicated)")
assert(#drawerButtons("Muted") == 0, "addon-hidden button is not force-shown in drawer")

local cell = drawerButtons("Compass")[1]
assert(cell.entry.kind == "ldb" and cell.icon:GetTexture() == 202)
cell:RunScript("OnEnter")
assert(env.GameTooltip:IsShown() and env.GameTooltip.lines[1] == "Compass tooltip")
cell:RunScript("OnLeave")
cell:Click("LeftButton")
ui:flushTimers()
assert(fired[1] == "compass:LeftButton")

-- 2. Watchdog SetPoint & SetParent immunity (scoped strictly to private buttons; standard LibDBIcon untouched)
badge:Click()
cell = drawerButtons("Compass")[1]
local cellPt, cellRel, cellRelPt, cellX, cellY = cell:GetPoint()
compassBtn:SetPoint("CENTER", env.Minimap, "CENTER", 99, 99)
local p2, r2, rp2, x2, y2 = cell:GetPoint()
assert(p2 == cellPt and r2 == cellRel and rp2 == cellRelPt and x2 == cellX and y2 == cellY,
    "watchdog SetPoint on parked frame cannot move drawer cell")
assert(compassBtn.FlareUI_ParkHooked, "private LibDBIcon frame gets SetParent hook")
assert(not stdIcon.FlareUI_ParkHooked, "standard LibDBIcon frame is not hooked by HookParked")
compassBtn:SetParent(env.Minimap)
assert(compassBtn:GetParent() ~= env.Minimap and compassBtn:GetParent() ~= drawer,
    "watchdog SetParent back to Minimap is immediately re-parked without waiting for layout")
local otherParent = env.CreateFrame("Frame", "OtherHolder", env.UIParent)
stdIcon:SetParent(otherParent)
assert(stdIcon:GetParent() == otherParent, "standard LibDBIcon frame is not fought when moved elsewhere")
bag:Layout()
assert(stdIcon:GetParent() == otherParent, "standard LibDBIcon frame is not re-parked on sweep without collector release")
assert(#drawerButtons("Compass") == 1, "re-parking creates no duplicate cell")

-- 3. HUD Hide() immunity (hiding parked frame without setting db.hide keeps drawer cell intact)
compassBtn:Hide()
bag:Layout()
assert(#drawerButtons("Compass") == 1, "HUD Hide() on parked frame does not drop drawer cell")

-- 4. Respect addon's own hide toggle: showing Muted later parks it; setting db.hide = true omits cell
mutedBtn.db.hide = false
mutedBtn:Show()
bag:Layout()
assert(mutedBtn:GetParent() ~= env.Minimap and #drawerButtons("Muted") == 1,
    "private button shown later by its addon is picked up and parked")
mutedBtn.db.hide = true
mutedBtn:Hide()
bag:Layout()
assert(#drawerButtons("Muted") == 0, "setting db.hide = true omits drawer cell")

-- 5. Clean restore on untick (original parent & anchor preserved, compartment entry still deduplicated)
compassBtn:ClearAllPoints()
compassBtn:SetPoint("CENTER", env.Minimap, "CENTER", -42, 18)
bag.AddonChoices()
bag.SetInDrawer("stdbroker")
bag:Layout()
assert(compassBtn:GetParent() == env.Minimap, "unticking restores private button back to Minimap")
local ap, ar, arp, ax, ay = compassBtn:GetPoint()
assert(ap == "CENTER" and ar == env.Minimap and arp == "CENTER" and ax == -42 and ay == 18,
    "unticking preserves original anchor points on Minimap")
assert(#drawerButtons("Compass") == 0, "unticked private button and its compartment entry stay out of drawer")
assert(pulls >= 1 and lifts >= 1, "Minimap button helpers notified on restore")
-- Calling SetParent(Minimap) after untick/unpark stays on Minimap (hook stands down)
compassBtn:SetParent(env.Minimap)
assert(compassBtn:GetParent() == env.Minimap, "SetParent(Minimap) after untick stays on Minimap")

-- 6. (Squints 12-05) DungeonJournal's fallback without LibDBIcon: named LibDBIcon10_*, a data object with no
-- OnClick, the click on the frame itself. Adopted as an addon button (its own ring and click), not an LDB cell.
local journalClicks = 0
local journalBtn = env.CreateFrame("Button", "LibDBIcon10_ForeverDungeonJournal", env.Minimap)
journalBtn:SetSize(31, 31)
journalBtn:SetPoint("CENTER", env.Minimap, "CENTER", 10, 40)
journalBtn.dataObject = { type = "launcher", text = "DungeonJournal", icon = 404 }
journalBtn:SetScript("OnClick", function() journalClicks = journalClicks + 1 end)
bag:Layout()
assert(#drawerButtons("ForeverDungeonJournal") == 0, "no LDB cell that would click into nothing")
assert(journalBtn:GetParent() == drawer, "the button itself goes in the drawer, as before 7.2.4")
journalBtn:Click("LeftButton")
assert(journalClicks == 1, "its own click opens the journal")

print("PASS: minimap drawer parks private LibDBIcon buttons")
