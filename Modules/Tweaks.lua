local _, ns = ...
local L = ns.L

--------------------------------------------------
-- QUALITY OF LIFE (Tweaks)
-- The Quality of Life toggles: windows, Sync Blizzard UI, vendor, camera, convenience,
-- hiding, /way, plus the always-on party unclamp and Edit Mode layout per input mode. Most apply
-- live; the ones that replace Blizzard scripts need a reload.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Tweaks = ns.Tweaks or {}
local Tweaks = ns.Tweaks
ns.modules["Tweaks"] = Tweaks

LibStub("AceEvent-3.0"):Embed(Tweaks)

--------------------------------------------------
-- 2. UPVALUES
--------------------------------------------------
local ipairs, pairs, type = ipairs, pairs, type
local math_floor, math_max, math_min = math.floor, math.max, math.min
local CreateFrame = CreateFrame
local InCombatLockdown = InCombatLockdown
local IsShiftKeyDown, IsControlKeyDown = IsShiftKeyDown, IsControlKeyDown

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.tweaks
end

local function Print(msg)
    ns.Print(msg)
end

--------------------------------------------------
-- 3. MOVE ANY FRAME
-- Every UIPanelWindows panel (plus bags and a few other windows) drags by its header; Ctrl+wheel
-- scales, Shift+right-click resets the position, Ctrl+right-click the scale. Saved per frame name,
-- re-applied after Blizzard's panel manager places the frame.
--------------------------------------------------
local MIN_SCALE, MAX_SCALE, SCALE_STEP = 0.5, 2.0, 0.1
-- panels that must stay where Blizzard puts them
local MOVE_EXCLUDED = {
    EditModeManagerFrame = true, GameMenuFrame = true, SettingsPanel = true, HelpFrame = true,
    ChatConfigFrame = true, StaticPopup1 = true,
    LootFrame = true,   -- an Edit Mode system: Edit Mode moves it
}
-- Full-screen panels (the barber shop, cinematics, the Trading Post) are pinned to all four screen corners
-- and their buttons hang off those edges: one saved point would take their size away and put the buttons
-- off the screen. Panels with area "full" are skipped too, so a new one never gets moved.
local FULL_SCREEN = { BarberShopFrame = true, CinematicFrame = true, PerksProgramFrame = true }
local function IsFullScreenPanel(name)
    if FULL_SCREEN[name] then return true end
    local windows = _G.UIPanelWindows
    local info = type(windows) == "table" and windows[name]
    return type(info) == "table" and info.area == "full"
end
local moveFrames = {}          -- name -> frame (already set up)
local moveApplyQueued = false
local moveDragWatch            -- watches the cursor between a press on a title bar and the first movement
local movePending = {}         -- frames whose saved position must be applied after combat
local setupPending = {}        -- protected windows that loaded in combat: set up when it ends
local moveSuspended = false    -- the gamepad UI came on mid-session; see StartMoveAnyFrame

local function GetFrameStore(name, create)
    local db = GetDb()
    if not db then return nil end
    db.frames = db.frames or {}
    if create and not db.frames[name] then db.frames[name] = {} end
    return db.frames[name]
end

local function CanTouch(frame)
    return not (InCombatLockdown() and frame:IsProtected())
end

-- A maximized world map stays where Blizzard puts it
local function IsMaximized(frame)
    return frame.IsMaximized and frame:IsMaximized() and true or false
end

-- Bag windows are held by their bottom left corner, as Blizzard stacks them (UpdateContainerFrameAnchors):
-- a bag that gets taller grows up. Every other window is held by its top left.
function Tweaks.IsBagWindow(frame)
    local name = frame and frame.moveName
    return type(name) == "string" and name:find("^ContainerFrame") ~= nil
end

-- A bag spot saved by its top left (older saves) becomes its bottom left once, where the window is now
function Tweaks.ConvertBagSpot(frame, store)
    if store.point ~= "TOPLEFT" or not Tweaks.IsBagWindow(frame) then return end
    local height = frame:GetHeight()
    if not (height and height > 0) then return end
    store.point, store.y = "BOTTOMLEFT", math_floor((store.y or 0) - height + 0.5)
end

-- Already where it was saved (one anchor, the same spot): the panel hooks run for every shown window on each
-- open and close, and a window that hasn't moved needs no new anchor
function Tweaks.AtSavedPoint(frame, store)
    if frame:GetNumPoints() ~= 1 then return false end
    local point, relativeTo, relativePoint, x, y = frame:GetPoint(1)
    return point == store.point and relativeTo == UIParent and relativePoint == (store.relativePoint or "BOTTOMLEFT")
        and x == (store.x or 0) and y == (store.y or 0)
end

local function ApplySavedPosition(frame)
    if moveSuspended or IsMaximized(frame) then return end
    -- Bag windows held off screen must keep their temporary anchor.
    local bags = ns.Bags
    if bags and bags.IsNativeBagWindowParked and bags:IsNativeBagWindowParked(frame) then return end
    local store = GetFrameStore(frame.moveName)
    if not store then return end
    if not CanTouch(frame) then movePending[frame] = true return end
    if store.scale and frame:GetScale() ~= store.scale then
        frame:SetScale(store.scale)
    end
    if store.point then
        Tweaks.ConvertBagSpot(frame, store)
        if Tweaks.AtSavedPoint(frame, store) then return end
        frame:ClearAllPoints()
        frame:SetPoint(store.point, UIParent, store.relativePoint or "BOTTOMLEFT", store.x or 0, store.y or 0)
    end
end

local function ApplyAll()
    if moveSuspended then return end
    for _, frame in pairs(moveFrames) do
        if frame:IsShown() then ApplySavedPosition(frame) end
    end
end

-- Once more on the next frame, for anything that re-anchors a window after the hooks ran
local function QueueApplyAll()
    if moveApplyQueued or moveSuspended then return end
    moveApplyQueued = true
    C_Timer.After(0, function()
        moveApplyQueued = false
        ApplyAll()
    end)
end

-- Right after Blizzard places the windows, so a moved one never shows at Blizzard's spot first
local function ApplyAllNowAndNext()
    ApplyAll()
    QueueApplyAll()
end

local function SavePosition(frame)
    local store = GetFrameStore(frame.moveName, true)
    if not store then return end
    local left, top, bottom = frame:GetLeft(), frame:GetTop(), frame:GetBottom()
    if not (left and top and bottom) then return end
    local bag = Tweaks.IsBagWindow(frame)
    store.point, store.relativePoint = bag and "BOTTOMLEFT" or "TOPLEFT", "BOTTOMLEFT"
    store.x, store.y = math_floor(left + 0.5), math_floor((bag and bottom or top) + 0.5)
end

-- Bag windows are placed by Blizzard's bag stacking, not its panel layout: a reset bag went back only the next time
-- the bags opened. Only once Blizzard has listed the open bags: building that list from here
-- would be FlareUI's write in Blizzard's table.
function Tweaks.Restack(frame)
    local manager = rawget(_G, "ContainerFrameSettingsManager")
    if not (Tweaks.IsBagWindow(frame) and CanTouch(frame) and type(manager) == "table" and rawget(manager, "bagsShown")
        and UpdateContainerFrameAnchors) then return false end
    pcall(UpdateContainerFrameAnchors)
    return true
end

-- A window's own size: a bag's is Blizzard's bag size (Interface options), every other window's 100%
function Tweaks.DefaultScale(frame)
    local scale = Tweaks.IsBagWindow(frame) and GetContainerScale and GetContainerScale()
    return type(scale) == "number" and scale > 0 and scale or 1
end

local function ResetPosition(frame)
    local store = GetFrameStore(frame.moveName)
    if store then store.point, store.relativePoint, store.x, store.y = nil, nil, nil, nil end
    if Tweaks.Restack(frame) then return end
    if CanTouch(frame) and UpdateUIPanelPositions then pcall(UpdateUIPanelPositions, frame) end
end

local function SetFrameScale(frame, scale)
    scale = math_max(MIN_SCALE, math_min(MAX_SCALE, math_floor(scale * 100 + 0.5) / 100))
    if not CanTouch(frame) then return end
    -- the top-left corner stays put (a bag window's bottom left)
    local left, top, bottom = frame:GetLeft(), frame:GetTop(), frame:GetBottom()
    local oldScale = frame:GetScale()
    frame:SetScale(scale)
    if left and top and bottom then
        local bag = Tweaks.IsBagWindow(frame)
        frame:ClearAllPoints()
        frame:SetPoint(bag and "BOTTOMLEFT" or "TOPLEFT", UIParent, "BOTTOMLEFT", left * oldScale / scale,
            (bag and bottom or top) * oldScale / scale)
    end
    local store = GetFrameStore(frame.moveName, true)
    if store then
        store.scale = scale ~= 1 and scale or nil
        SavePosition(frame)
    end
end

local function OnDragStart(handle)
    local frame = handle.moveTarget or handle
    moveDragWatch:Hide()
    -- (the Gamepad UI suspends the feature: no drag either)
    if moveSuspended or frame.moveDragging or not CanTouch(frame) or IsMaximized(frame) then return end
    frame:SetMovable(true)
    frame:StartMoving()
    frame.moveDragging = true
end

-- The client only reports a drag after the cursor has gone several pixels, which felt like a dead zone:
-- the move starts on the first pixel instead. A click without movement leaves the window alone.
moveDragWatch = CreateFrame("Frame")
moveDragWatch:Hide()
moveDragWatch:SetScript("OnUpdate", function(self)
    if not IsMouseButtonDown("LeftButton") then
        self:Hide()
        return
    end
    local x, y = GetCursorPosition()
    if x ~= self.x or y ~= self.y then OnDragStart(self.handle) end
end)

local function OnMouseDown(handle, button)
    if moveSuspended or button ~= "LeftButton" then return end
    moveDragWatch.handle = handle
    moveDragWatch.x, moveDragWatch.y = GetCursorPosition()
    moveDragWatch:Show()
end

local function OnDragStop(handle)
    local frame = handle.moveTarget or handle
    moveDragWatch:Hide()
    if not frame.moveDragging then return end
    frame.moveDragging = false
    frame:StopMovingOrSizing()
    SavePosition(frame)
end

local function OnMouseWheel(handle, delta)
    if moveSuspended or not IsControlKeyDown() then return end
    local frame = handle.moveTarget or handle
    if IsMaximized(frame) then return end
    SetFrameScale(frame, frame:GetScale() + SCALE_STEP * delta)
end

local function OnMouseUp(handle, button)
    if button == "LeftButton" then OnDragStop(handle) end
    if button ~= "RightButton" then return end
    local frame = handle.moveTarget or handle
    if IsShiftKeyDown() then ResetPosition(frame) end
    if IsControlKeyDown() and CanTouch(frame) then
        local store = GetFrameStore(frame.moveName)
        if store then store.scale = nil end
        -- a window that was never moved stays where Blizzard's layout puts it; a moved one keeps its corner
        if store and store.point then
            SetFrameScale(frame, Tweaks.DefaultScale(frame))
            store.scale = nil
        elseif not Tweaks.Restack(frame) then
            frame:SetScale(Tweaks.DefaultScale(frame))
        end
    end
end

-- Only the header drags: a mouse-enabled window would swallow every click inside it
local HEADER_HEIGHT = 26
local CLOSE_BUTTON_ROOM = 40
-- A title bar takes the mouse here, level with the close and maximize buttons, and on a window that hides
-- its portrait it runs the whole width over them: its right end stays clear of clicks.
local TITLE_BUTTONS_ROOM = 60

local function SetupHandle(frame, handle)
    if not handle or handle.moveHooked then return end
    handle.moveHooked = true
    handle.moveTarget = frame
    if handle.EnableMouse then handle:EnableMouse(true) end
    if handle.RegisterForDrag then handle:RegisterForDrag("LeftButton") end
    if handle ~= frame.moveStrip and handle.SetHitRectInsets then handle:SetHitRectInsets(0, TITLE_BUTTONS_ROOM, 0, 0) end
    handle:HookScript("OnMouseDown", OnMouseDown)
    handle:HookScript("OnDragStart", OnDragStart)
    handle:HookScript("OnDragStop", OnDragStop)
    handle:HookScript("OnMouseUp", OnMouseUp)
end

-- Ctrl+wheel scales from anywhere over the window (scroll frames keep their own wheel). A window
-- without a wheel of its own takes it only while Ctrl is down, so a plain wheel still zooms the camera.
local wheelOnCtrl = {}
local wheelWatcher

local function UpdateWheels()
    local ctrl = IsControlKeyDown() and not moveSuspended
    for frame in pairs(wheelOnCtrl) do
        if CanTouch(frame) then frame:EnableMouseWheel(ctrl) end
    end
end

local function SetupWheel(frame, target)
    if frame.moveWheelHooked or not frame.EnableMouseWheel then return end
    frame.moveWheelHooked = true
    frame.moveTarget = target or frame
    frame:HookScript("OnMouseWheel", OnMouseWheel)
    if frame:IsMouseWheelEnabled() then return end
    wheelOnCtrl[frame] = true
    if not wheelWatcher then
        wheelWatcher = CreateFrame("Frame")
        wheelWatcher:RegisterEvent("MODIFIER_STATE_CHANGED")
        wheelWatcher:SetScript("OnEvent", function(_, _, key)
            if key == "LCTRL" or key == "RCTRL" then UpdateWheels() end
        end)
    end
end

-- The title bar if the frame has one, otherwise a strip across the top short of the close button
local function GetHeaderHandle(frame)
    if frame.TitleContainer then return frame.TitleContainer end
    local border = frame.BorderFrame
    if type(border) == "table" and border.TitleContainer then return border.TitleContainer end
    if frame.moveStrip then return frame.moveStrip end
    local strip = CreateFrame("Frame", nil, frame)
    strip:SetPoint("TOPLEFT", frame, "TOPLEFT", 0, 0)
    strip:SetPoint("TOPRIGHT", frame, "TOPRIGHT", -CLOSE_BUTTON_ROOM, 0)
    strip:SetHeight(HEADER_HEIGHT)
    -- above the window itself: at its level the window (mouse-enabled) would take the press
    strip:SetFrameLevel(frame:GetFrameLevel() + 2)
    frame.moveStrip = strip
    return strip
end

-- TSM parks the mail window too (Move.SetDefaultUIOffScreen), and CraftFrame for a craft
local TSM_WINDOWS = { ProfessionsFrame = true, MerchantFrame = true, AuctionHouseFrame = true, MailFrame = true,
    CraftFrame = true }
local function SetupMovableFrame(name)
    if moveSuspended or moveFrames[name] or MOVE_EXCLUDED[name] or IsFullScreenPanel(name) then return end
    -- OpenMap and Leatrix Maps place and scale the map themselves, and put it back whenever anything
    -- else changes it
    if name == "WorldMapFrame" and (C_AddOns.IsAddOnLoaded("OpenMap") or C_AddOns.IsAddOnLoaded("Leatrix_Maps")) then return end
    local frame = _G[name]
    if type(frame) ~= "table" or not frame.GetObjectType or not frame.StartMoving then return end
    -- a forbidden window (the shop) can't be touched at all
    if frame.IsForbidden and frame:IsForbidden() then return end
    -- a protected window (the spellbook) loaded in combat is set up after it (SetMovable is blocked)
    if InCombatLockdown() and frame:IsProtected() then
        setupPending[name] = true
        return
    end
    setupPending[name] = nil
    frame.moveName = name
    moveFrames[name] = frame
    frame:SetMovable(true)
    -- TradeSkillMaster parks Blizzard's window off the screen while its own is open: kept on the screen,
    -- both showed
    frame:SetClampedToScreen(not (TSM_WINDOWS[name] and C_AddOns.IsAddOnLoaded("TradeSkillMaster")))
    SetupHandle(frame, GetHeaderHandle(frame))
    SetupWheel(frame)
    -- the panel manager has placed the window by OnShow: the saved position goes back before it draws
    frame:HookScript("OnShow", function(f)
        ApplySavedPosition(f)
        C_Timer.After(0, function() ApplySavedPosition(f) end)
    end)
    if frame:IsShown() then ApplySavedPosition(frame) end
    -- a window that closes while it is dragged (walked out of range) never hears the mouse-up: the drag
    -- ends here, where it was let go, so the next drag works
    frame:HookScript("OnHide", function(f)
        if not f.moveDragging then return end
        if InCombatLockdown() and f:IsProtected() then
            f.moveDragging = false
            return
        end
        OnDragStop(f)
    end)
end

-- windows Blizzard shows without registering them as panels (the clock, opened mail, the stable,
-- loot history, the group finder, the dressing preview): each one once it exists
local EXTRA_WINDOWS = {
    "TimeManagerFrame", "OpenMailFrame", "StableFrame", "PetStableFrame", "GroupLootHistoryFrame",
    "LFGParentFrame", "ModelPreviewFrame", "CinematicsMenu", "CooldownViewerSettings",
}

-- The group finder's pages fill its window and hold the only title bar, so they move the window. Moved
-- on their own they would come apart from it and its tabs.
local LFG_PAGES = { "LFGBrowseFrame", "LFGListingFrame", "LFGWhoListFrame" }

local function SetupLFGPages()
    local parent = moveFrames.LFGParentFrame
    if not parent then return end
    for _, name in ipairs(LFG_PAGES) do
        local page = _G[name]
        if type(page) == "table" and page.TitleContainer then
            SetupHandle(parent, page.TitleContainer)
            SetupWheel(page, parent)
        end
    end
end

-- Saved positions that must not be applied: the group finder pages belong inside their window, and
-- the loot window is an Edit Mode system (moving it from addon code taints Edit Mode)
local function ForgetLFGPagePositions()
    local db = GetDb()
    if not (db and db.frames) then return end
    for _, name in ipairs(LFG_PAGES) do db.frames[name] = nil end
    db.frames.LootFrame = nil
    for name in pairs(FULL_SCREEN) do db.frames[name] = nil end
end

-- A full-screen panel moved by an earlier save lost its corner anchors, and the client may also have
-- remembered the drag (layout-local.txt). Each time it shows broken, it is pinned to the screen again. A healthy one
-- (two anchors, not user placed) is never touched.
function Tweaks.RepinFullScreen(frame)
    if not (frame and frame.GetNumPoints) or (frame.IsForbidden and frame:IsForbidden()) then return end
    local placed = frame.IsUserPlaced and frame:IsUserPlaced()
    if frame:GetNumPoints() >= 2 and not placed then return end
    if InCombatLockdown() and frame:IsProtected() then return end
    if placed then
        local movable = frame:IsMovable()
        frame:SetMovable(true)   -- the client only takes this from a movable frame
        frame:SetUserPlaced(false)
        frame:SetMovable(movable)
    end
    frame:ClearAllPoints()
    frame:SetPoint("TOPLEFT", UIParent, "TOPLEFT", 0, 0)
    frame:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", 0, 0)
end

local function KeepFullScreenPinned()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_BarbershopUI", function()
        local frame = _G.BarberShopFrame
        if type(frame) ~= "table" or not frame.HookScript then return end
        frame:HookScript("OnShow", Tweaks.RepinFullScreen)
        Tweaks.RepinFullScreen(frame)
    end)
end

-- The client also remembers a dragged frame by name (layout-local.txt, per character) and puts it back
-- at login. A page found away from its window returns to it, and the client forgets its place.
local function ReattachLFGPage(page)
    local parent = _G.LFGParentFrame
    if not parent or not CanTouch(page) then return end
    local _, relativeTo = page:GetPoint(1)
    if relativeTo == parent and not page:IsUserPlaced() then return end
    local movable = page:IsMovable()
    page:SetMovable(true)   -- the client only takes this from a movable frame
    page:SetUserPlaced(false)
    page:SetMovable(movable)
    page:ClearAllPoints()
    page:SetAllPoints(parent)
end

-- Whether Move Any Frame is on or not: a page dragged while it was on stays detached after it goes off
local function KeepLFGPagesAttached()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_GroupFinder_VanillaStyle", function()
        for _, name in ipairs(LFG_PAGES) do
            local page = _G[name]
            if type(page) == "table" and page.HookScript then
                page:HookScript("OnShow", ReattachLFGPage)
                ReattachLFGPage(page)
            end
        end
    end)
end

local function ScanUIPanels()
    local windows = _G.UIPanelWindows
    if type(windows) == "table" then
        for name in pairs(windows) do SetupMovableFrame(name) end
    end
    for _, name in ipairs(EXTRA_WINDOWS) do SetupMovableFrame(name) end
    SetupLFGPages()
end

-- A bag's title only drags: Blizzard's button over it opens the bag's menu on the press, so
-- every drag would open it too. It takes no mouse; the title bar under it is the drag handle. The bag's icon
-- keeps that menu (left-click), all Blizzard's: never opened or closed from here, as whatever is picked in
-- a menu FlareUI opened counts as FlareUI's, and item clicks are then blocked after a bank visit.
local function SetupBagTitle(frame)
    if frame.bagRouterChecked then return end
    frame.bagRouterChecked = true   -- the button comes with the frame: a frame without one never gets one
    for _, child in ipairs({ frame:GetChildren() }) do
        if child.routeToSibling == "PortraitButton" and child.EnableMouse then child:EnableMouse(false) end
    end
end

-- The bag header's "Backpack / <click for bag settings>" tooltip, from the portrait (the title's
-- button shows it too): always hidden
local function HideBagTooltip(region)
    local portrait = region.routeToSibling and region:GetParent()[region.routeToSibling] or region
    if GameTooltip:IsOwned(portrait) then GameTooltip:Hide() end
end

-- index 0 is the combined bag, 1-13 the single bag windows
local function InitBagTooltip()
    for i = 0, 13 do
        local frame = _G[i == 0 and "ContainerFrameCombinedBags" or "ContainerFrame" .. i]
        if type(frame) == "table" and frame.GetChildren then
            if frame.PortraitButton and frame.PortraitButton.HookScript then
                frame.PortraitButton:HookScript("OnEnter", HideBagTooltip)
            end
            for _, child in ipairs({ frame:GetChildren() }) do
                if child.routeToSibling == "PortraitButton" and child.HookScript then
                    child:HookScript("OnEnter", HideBagTooltip)
                end
            end
        end
    end
end

-- runs on every bag update, so no list is built
local function ScanBagFrames()
    for i = 0, 13 do
        local name = i == 0 and "ContainerFrameCombinedBags" or "ContainerFrame" .. i
        SetupMovableFrame(name)
        local frame = moveFrames[name]
        if frame then SetupBagTitle(frame) end
    end
end

local function InitMoveAnyFrame()
    ForgetLFGPagePositions()
    ScanUIPanels()
    ScanBagFrames()
    -- load-on-demand panels register themselves when their addon loads
    -- (several addons loading in one frame: one scan on the next)
    Tweaks:RegisterEvent("ADDON_LOADED", function()
        if Tweaks.panelScanQueued then return end
        Tweaks.panelScanQueued = true
        C_Timer.After(0, function()
            Tweaks.panelScanQueued = nil
            ScanUIPanels()
        end)
    end)
    -- Blizzard's panel manager re-anchors panels as they open / close; saved positions go back after
    hooksecurefunc("UpdateUIPanelPositions", ApplyAllNowAndNext)
    -- bags re-anchor (and re-scale) themselves every time they open or the layout changes
    hooksecurefunc("UpdateContainerFrameAnchors", function() ScanBagFrames() ApplyAllNowAndNext() end)
    Tweaks:RegisterEvent("BAG_UPDATE_DELAYED", ScanBagFrames)
    Tweaks:RegisterEvent("PLAYER_REGEN_ENABLED", function()
        if next(setupPending) then
            for name in pairs(setupPending) do SetupMovableFrame(name) end
            ScanBagFrames()   -- a bag window set up late still needs its title bar
        end
        for frame in pairs(movePending) do movePending[frame] = nil; if frame:IsShown() then ApplySavedPosition(frame) end end
    end)
end

-- The Gamepad UI trips over this feature (taint, client freezes), and hooks cannot be undone, so it
-- only starts in keyboard mode. A switch to the Gamepad UI suspends it until the switch back.
local moveStarted = false

local function OnInterfaceTransition()
    if ns.IsGamepadUI() then
        if moveStarted and not moveSuspended then
            moveSuspended = true
            -- the Ctrl watcher goes quiet too, and no window keeps the wheel
            if wheelWatcher then wheelWatcher:UnregisterEvent("MODIFIER_STATE_CHANGED") end
            UpdateWheels()
        end
    else
        if moveSuspended and wheelWatcher then wheelWatcher:RegisterEvent("MODIFIER_STATE_CHANGED") end
        moveSuspended = false
        if moveStarted then
            QueueApplyAll()
        else
            moveStarted = true
            InitMoveAnyFrame()
        end
    end
end

local function StartMoveAnyFrame()
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("INPUT_DEVICE_INTERFACE_TRANSITION")
    listener:SetScript("OnEvent", OnInterfaceTransition)
    OnInterfaceTransition()
end

--------------------------------------------------
-- 4. SYNC BLIZZ UI
-- The source character's per-character Blizzard settings (CVars, Edit Mode layout by name, chat
-- windows, bag flags...) are kept account-wide (db.global.uiSync), saved on logout and after
-- changes, and applied at login to every other character once per snapshot. The source is named
-- by GUID. A new snapshot only exists when a value changed, and each value carries the time it last
-- changed, so another character copies only what is new to it.
--------------------------------------------------
local SYNC_CVARS = ns.SYNC_CVARS or {}   -- filled in Modules/TweaksCVars.lua
local syncSaveTimer

-- These drift with play (camera distance, windows left open): copied, but no reason to ask for a reload
Tweaks.SYNC_NO_RELOAD = {
    cameraSavedDistance = true, cameraSavedPitch = true, cameraSavedVehicleDistance = true,
    cameraSavedPetBattleDistance = true, minimapZoom = true, minimapInsideZoom = true,
    questLogOpen = true, miniWorldMap = true, characterFrameCollapsed = true, closedInfoFrames = true,
    friendsSmallView = true, friendsViewButtons = true, guildRosterView = true,
    miniCommunitiesFrame = true, miniDressUpFrame = true,
    -- tutorials seen, panel tabs and sorts, the raid manager's open state: no reload either
    closedExtraAbiltyTutorials = true, lastVoidStorageTutorial = true, covenantMissionTutorial = true,
    orderHallMissionTutorial = true, lastGarrisonMissionTutorial = true, shipyardMissionTutorialAreaBuff = true,
    shipyardMissionTutorialBlockade = true, shipyardMissionTutorialFirst = true,
    dangerousShipyardMissionWarningAlreadyShown = true, soulbindsActivatedTutorial = true,
    soulbindsLandingPageTutorial = true, soulbindsViewedTutorial = true, guildNewsFilter = true,
    guildRewardsCategory = true, guildRewardsUsable = true, auctionSortByBuyoutPrice = true,
    auctionSortByUnitPrice = true, raidOptionIsShown = true, showBattlefieldMinimap = true,
    -- flipped with a key or a click while playing, and shown at once
    nameplateShowAll = true, nameplateShowEnemies = true, nameplateShowFriendlyPlayers = true,
    nameplateShowFriendlyNpcs = true, nameplateShowFriendlyPlayerMinions = true, nameplateShowEnemyMinions = true,
    nameplateShowEnemyMinus = true, nameplateShowEnemyGuardians = true, nameplateShowEnemyPets = true,
    nameplateShowEnemyTotems = true, collapseExpandBuffs = true, consolidateBuffs = true,
}

-- The Gamepad UI puts its own values in these while it is on (Blizzard_Gamepad/Core.lua), and takes them out
-- after: they are neither the player's picks to copy nor to write over
function Tweaks.GamepadOwns(name)
    if not ns.IsGamepadUI() then return false end
    name = name:lower()
    return name:find("^softtarget") ~= nil or name:find("^targetauto") ~= nil or name == "targetenemyattacker"
end

-- AceEvent keeps one callback per object per event, so the sync has its own object
local SyncEvents = {}
LibStub("AceEvent-3.0"):Embed(SyncEvents)

-- The logged-in character as a source record: the GUID identifies it, the rest is for display.
local function Me()
    local guid, name = ns.PlayerGUID(), UnitName("player")
    if not (guid and name) then return nil end
    local _, class = UnitClass("player")
    -- full: first and second name, for the options' label
    local _, surname = UnitName("player")
    local full = (type(surname) == "string" and surname ~= "") and (name .. " " .. surname) or name
    return { guid = guid, name = name, full = full, realm = GetRealmName(), class = class }
end

local function IsSource(store)
    local source, guid = store and store.source, ns.PlayerGUID()
    return type(source) == "table" and guid ~= nil and source.guid == guid
end

-- the character's name for display (first and second name; no realm)
local function SourceLabel(source)
    if type(source) ~= "table" then return nil end
    return source.full or source.name or "?"
end

local function GetSyncStore()
    if not ns.db or not ns.db.global then return nil end
    local store = ns.db.global.uiSync or {}
    ns.db.global.uiSync = store
    return store
end

local function CVarKnown(name)
    local ok, value = pcall(C_CVar.GetCVarInfo, name)
    return ok and value ~= nil
end

local function SaveSync(event)
    local db = GetDb()
    if not (db and db.syncUI) or InCombatLockdown() then return end
    local account = GetSyncStore()
    if not account then return end
    if Tweaks.syncLoading then return end

    -- only the source writes; with no source yet, the first character to save becomes it
    if not account.source then account.source = Me() end
    if not IsSource(account) then return end
    -- The snapshot is built fresh, then compared with the last one: savedAt (and each part's stamp)
    -- only moves when a value really changed, so a session that changed nothing doesn't ask every
    -- other character to reload.
    local old = account.snapshot or {}
    local store = {}

    -- CVars
    store.cvars = {}
    for _, name in ipairs(SYNC_CVARS) do
        if CVarKnown(name) then
            local ok, value = pcall(GetCVar, name)
            if Tweaks.GamepadOwns(name) then ok, value = true, old.cvars and old.cvars[name] end
            if ok and value ~= nil then store.cvars[name] = value end
        end
    end
    -- Enemy Nameplates in Combat Only holds the CVar at 0 out of combat: the player's own value travels
    local forced = ns.db.global and Tweaks.ForcedCVars("combatPlates")
    if forced and forced.combatPlates ~= nil and store.cvars.nameplateShowEnemies ~= nil then
        store.cvars.nameplateShowEnemies = forced.combatPlates
    end
    local NP = ns.Nameplates
    local heldFriendly = ns.db.global and NP and NP.FriendlyHeld and NP.FriendlyHeld()
    if heldFriendly then
        for i, cvar in ipairs(NP.FRIENDLY_CVARS) do
            if store.cvars[cvar] ~= nil then store.cvars[cvar] = heldFriendly:sub(i, i) end
        end
    end

    -- Edit Mode layout, by name and kind, from the manager's presets-then-saved list (the only place
    -- where the active index and the names agree)
    local manager = EditModeManagerFrame
    if manager and manager.GetActiveLayoutInfo then
        local ok, active = pcall(manager.GetActiveLayoutInfo, manager)
        if ok and type(active) == "table" then
            store.editModeLayout = active.layoutName
            store.editModeLayoutType = active.layoutType
        end
    end

    -- Chat windows
    store.chat = {}
    for i = 1, Constants.ChatFrameConstants.MaxChatWindows do
        local name, size, r, g, b, a, shown, locked, docked, uninteractable = GetChatWindowInfo(i)
        local point, x, y = GetChatWindowSavedPosition(i)
        local width, height = GetChatWindowSavedDimensions(i)
        store.chat[i] = {
            name = name, size = size, r = r, g = g, b = b, a = a,
            shown = shown, locked = locked, docked = docked, uninteractable = uninteractable,
            point = point, x = x, y = y, width = width, height = height,
            messages = { GetChatWindowMessages(i) },
            channels = { GetChatWindowChannels(i) },
        }
    end

    -- At a real logout GetSortBagsRightToLeft already returns false while the setting is still true
    -- (it reads true again after the relog), and that false went to every other character: the
    -- last snapshot's bag values are kept there, and the next login reads the real ones.
    if event == "PLAYER_LOGOUT" then
        store.bags, store.bagFlags = old.bags, old.bagFlags
    else
        store.bags = {
            sortRightToLeft = C_Container.GetSortBagsRightToLeft(),
            insertLeftToRight = C_Container.GetInsertItemsLeftToRight(),
            bankAutosortDisabled = C_Container.GetBankAutosortDisabled(),
            backpackSellJunkDisabled = C_Container.GetBackpackSellJunkDisabled(),
            backpackAutosortDisabled = C_Container.GetBackpackAutosortDisabled(),
        }

        -- each bag slot's flags (Assign To, Ignore This Bag, junk selling), slot onto slot
        store.bagFlags = {}
        for bag = 1, NUM_BAG_SLOTS do
            local flags = {}
            for _, flag in pairs(Enum.BagSlotFlags) do
                local ok, set = pcall(C_Container.GetBagSlotFlag, bag, flag)
                if ok and type(set) == "boolean" then flags[flag] = set end
            end
            store.bagFlags[bag] = flags
        end
    end

    -- Social > Block Guild Invites. Server-side, per character.
    local okDecline, decline = pcall(GetAutoDeclineGuildInvites)
    if okDecline and type(decline) == "boolean" then store.declineGuildInvites = decline end

    -- which action bars show is server state, not a CVar
    store.actionBars = { GetActionBarToggles() }

    -- chat colours per message type, and Color Name by Class (kept in ChatTypeInfo)
    store.chatColors = {}
    store.chatClassNames = {}
    for chatType, info in pairs(ChatTypeInfo) do
        local ok, r, g, b = pcall(GetMessageTypeColor, chatType)
        if ok and r then store.chatColors[chatType] = { r, g, b } end
        if type(info) == "table" and info.colorNameByClass ~= nil then
            store.chatClassNames[chatType] = info.colorNameByClass and true or false
        end
    end

    Tweaks.SaveSyncSnapshot(account, old, store)
end

-- Deep compare of two snapshot values (tables by content)
function Tweaks.SyncSame(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for k, v in pairs(a) do
        if not Tweaks.SyncSame(v, b[k]) then return false end
    end
    for k in pairs(b) do
        if a[k] == nil then return false end
    end
    return true
end

-- Stores the snapshot, with a new savedAt, only when something changed. A snapshot from another
-- source (or an old one with no source) counts as all new.
function Tweaks.SaveSyncSnapshot(account, old, store)
    local same = Tweaks.SyncSame
    local fresh = old.sourceGuid ~= nil and old.sourceGuid ~= account.source.guid
        or old.sourceGuid == nil and old.savedAt == nil
    local now = GetServerTime()
    if old.savedAt and now <= old.savedAt then now = old.savedAt + 1 end
    local changed = fresh
    local oldCVars = old.cvars or {}
    for name, value in pairs(store.cvars) do
        -- (a setting new to the list counts too, so the snapshot carries it)
        if oldCVars[name] ~= value then changed = true end
    end
    for name in pairs(oldCVars) do
        if store.cvars[name] == nil then changed = true end
    end
    -- the parts other than CVars; chat filters (messages and channels) apart from the chat look,
    -- as only the filters need a reload
    -- (names only, in no order: the channel lists carry zone IDs and come in the order they were joined)
    local function Names(list)
        local out = {}
        for _, v in ipairs(list or {}) do
            if type(v) == "string" then out[#out + 1] = v end
        end
        table.sort(out)
        return out
    end
    local function Filters(chat)
        local out = {}
        for i, w in pairs(chat or {}) do out[i] = { messages = Names(w.messages), channels = Names(w.channels) } end
        return out
    end
    -- what the windows look like, without their filters
    local function Looks(chat)
        local out = {}
        for i, w in pairs(chat or {}) do
            out[i] = {}
            for k, v in pairs(w) do
                if k ~= "messages" and k ~= "channels" then out[i][k] = v end
            end
        end
        return out
    end
    local parts = {
        layout = function(s) return { s.editModeLayout, s.editModeLayoutType } end,
        chatFilters = function(s) return Filters(s.chat) end,
        chat = function(s) return Looks(s.chat) end,
        bags = function(s) return s.bags end,
        bagFlags = function(s) return s.bagFlags end,
        guild = function(s) return s.declineGuildInvites end,
        actionBars = function(s) return s.actionBars end,
        chatColors = function(s) return { s.chatColors, s.chatClassNames } end,
    }
    for _, read in pairs(parts) do
        if not changed and not same(read(old), read(store)) then changed = true end
    end
    if not changed then return end
    store.sourceGuid = account.source.guid
    store.savedAt = now
    account.snapshot = store
end

local function QueueSaveSync()
    if syncSaveTimer then syncSaveTimer:Cancel() end
    syncSaveTimer = C_Timer.NewTimer(5, function() syncSaveTimer = nil; SaveSync() end)
end

-- Copies all of the source's snapshot onto this character. Never on its own (taking the
-- source's changes at every login, unasked, looks like a settings reset): each other
-- character is asked once (Tweaks.AskSync), and after that only Copy Now in the settings copies.
local function LoadSync()
    local db = GetDb()
    local account = db and db.syncUI and GetSyncStore()
    if not (account and account.source) or IsSource(account) then return end
    local store = account.snapshot
    if not (store and store.savedAt) or InCombatLockdown() then return end
    local charDB = ns.CharDB()
    local sourceName = SourceLabel(account.source) or L["another character"]
    Tweaks.syncLoading = true

    -- "1" and "1.000000" are the same setting
    local function SameCVar(a, b)
        local na, nb = tonumber(a), tonumber(b)
        if na and nb then return math.abs(na - nb) < 1e-4 end
        return tostring(a) == tostring(b)
    end

    -- CVars
    local changed = 0
    local NP = ns.Nameplates
    local forced = ns.db.global and Tweaks.ForcedCVars("combatPlates")
    for name, value in pairs(store.cvars or {}) do
        if Tweaks.GamepadOwns(name) then
            -- the Gamepad UI's own value is in it now
        elseif name == "nameplateShowEnemies" and forced and forced.combatPlates ~= nil then
            -- Enemy Nameplates in Combat Only holds the CVar: the source's value is what comes back later
            forced.combatPlates = tostring(value)
        elseif NP and NP.FriendlyIndex and NP.FriendlyIndex(name) and ns.db.global and NP.FriendlyHeld() then
            -- combat-only holds the friendly switches: the source's pick is what comes back later
            local i, held = NP.FriendlyIndex(name), NP.FriendlyHeld()
            local on = (tostring(value) == "1" or value == true) and "1" or "0"
            Tweaks.ForcedCVars("combatFriendly").combatFriendly = held:sub(1, i - 1) .. on .. held:sub(i + 1)
        elseif NP and NP.FriendlyIndex and NP.FriendlyIndex(name) == 1 and ns.db.global
            and Tweaks.ForcedCVars("cityFriendly").cityFriendly ~= nil then
            -- Hide Friendly Players in Cities holds the players switch: the source's pick comes back on leaving
            Tweaks.ForcedCVars("cityFriendly").cityFriendly = (tostring(value) == "1" or value == true) and "1" or "0"
        elseif CVarKnown(name) then
            local ok, current = pcall(GetCVar, name)
            if ok and not SameCVar(current, value) then
                if ns.IsGamepadUI() then
                    -- a watched setting runs Blizzard's code inside the call, its controller focus too: set
                    -- as the session ends (the reload this asks for, or a logout)
                    Tweaks.SetAtLogout(name, value)
                    changed = changed + 1
                elseif pcall(SetCVar, name, value) and not Tweaks.SYNC_NO_RELOAD[name] then
                    changed = changed + 1
                end
            end
        end
    end

    -- Edit Mode layout, matched on name and kind; the switch rides on the reload dialog's secure
    -- button (from addon code it taints every system). Only a layout of the current input mode, once
    -- per character, as each mode's layout is remembered (section 15).
    local layoutChanged, layoutIndex = false, nil
    local manager = EditModeManagerFrame
    local layoutInfo = manager and manager.layoutInfo
    local expected = ns.IsGamepadUI() and Enum.InputDeviceInterfaceType.Gamepad or Enum.InputDeviceInterfaceType.Mkb
    if store.editModeLayout and layoutInfo and layoutInfo.layouts then
        for index, layout in ipairs(layoutInfo.layouts) do
            local sameKind = store.editModeLayoutType == nil
                or layout.layoutType == store.editModeLayoutType
            if layout.layoutName == store.editModeLayout and sameKind then
                local style = layout.interfaceStyle
                local sameMode = style == expected or (style == nil and expected == Enum.InputDeviceInterfaceType.Mkb)
                if index ~= layoutInfo.activeLayout and sameMode then
                    layoutChanged, layoutIndex = true, index
                    Tweaks.AdoptSyncedLayout(layout)
                end
                break
            end
        end
    end

    -- Chat windows. Tabs only read their filters and channels at login, and writing them live would
    -- taint the chat handler, so a change asks for the reload below.
    local chatChanged = false
    local function Strings(list)
        local out = {}
        for _, v in ipairs(list or {}) do
            if type(v) == "string" then out[#out + 1] = v end
        end
        return out
    end
    local function SameSet(a, b)
        a, b = Strings(a), Strings(b)
        if #a ~= #b then return false end
        local seen = {}
        for _, v in ipairs(a) do seen[v] = true end
        for _, v in ipairs(b) do
            if not seen[v] then return false end
        end
        return true
    end
    -- a reload only for a window whose filters really differ now: a channel this character isn't in can't
    -- be added, and asked again after every change on the source
    local function Changed(before, read, i)
        local ok, after = pcall(function() return { read(i) } end)
        if not ok or not SameSet(before, after) then chatChanged = true end
    end
    if store.chat then
        for i, w in pairs(store.chat) do
            if w.name then pcall(SetChatWindowName, i, w.name) end
            if w.size and w.size >= 10 then pcall(SetChatWindowSize, i, w.size) end
            if w.r then pcall(SetChatWindowColor, i, w.r, w.g, w.b) end
            if w.a then pcall(SetChatWindowAlpha, i, w.a) end
            pcall(SetChatWindowDocked, i, w.docked or false)
            pcall(SetChatWindowLocked, i, w.locked or false)
            pcall(SetChatWindowShown, i, w.shown or false)
            pcall(SetChatWindowUninteractable, i, w.uninteractable or false)
            if w.point and w.x then pcall(SetChatWindowSavedPosition, i, w.point, w.x, w.y) end
            if w.width then pcall(SetChatWindowSavedDimensions, i, w.width, w.height) end
            if w.messages then
                local ok, current = pcall(function() return { GetChatWindowMessages(i) } end)
                current = ok and current or {}
                if not SameSet(current, w.messages) then
                    for _, group in ipairs(current) do pcall(RemoveChatWindowMessages, i, group) end
                    for _, group in ipairs(w.messages) do pcall(AddChatWindowMessages, i, group) end
                    Changed(current, GetChatWindowMessages, i)
                end
            end
            -- only the window assignment; channels are never joined
            if w.channels then
                local ok, current = pcall(function() return { GetChatWindowChannels(i) } end)
                current = ok and current or {}
                if not SameSet(current, w.channels) then
                    for _, name in ipairs(current) do
                        if type(name) == "string" then pcall(RemoveChatWindowChannel, i, name) end
                    end
                    for _, name in ipairs(w.channels) do
                        if type(name) == "string" then pcall(AddChatWindowChannel, i, name) end
                    end
                    Changed(current, GetChatWindowChannels, i)
                end
            end
        end
        -- (the Gamepad UI's chat focus reads what these write, and breaks until a /reload: there the
        -- reload below shows the changes instead)
        if ns.IsGamepadUI() then
            chatChanged = true
        else
            C_Timer.After(1, function()
                for i = 1, Constants.ChatFrameConstants.MaxChatWindows do pcall(FloatingChatFrame_Update, i, true) end
                pcall(FCF_DockUpdate)
            end)
        end
    end

    -- Bag flags
    local b = store.bags
    if b then
        if b.sortRightToLeft ~= nil then pcall(C_Container.SetSortBagsRightToLeft, b.sortRightToLeft) end
        if b.insertLeftToRight ~= nil then pcall(C_Container.SetInsertItemsLeftToRight, b.insertLeftToRight) end
        if b.bankAutosortDisabled ~= nil then pcall(C_Container.SetBankAutosortDisabled, b.bankAutosortDisabled) end
        if b.backpackSellJunkDisabled ~= nil then pcall(C_Container.SetBackpackSellJunkDisabled, b.backpackSellJunkDisabled) end
        if b.backpackAutosortDisabled ~= nil then pcall(C_Container.SetBackpackAutosortDisabled, b.backpackAutosortDisabled) end
    end

    -- bag slot flags, through the API only (the bag frames refresh themselves)
    for bag, flags in pairs(store.bagFlags or {}) do
        for flag, set in pairs(flags) do
            local ok, current = pcall(C_Container.GetBagSlotFlag, bag, flag)
            if ok and current ~= set then pcall(C_Container.SetBagSlotFlag, bag, flag, set) end
        end
    end

    local okDecline, decline = pcall(GetAutoDeclineGuildInvites)
    if store.declineGuildInvites ~= nil and okDecline and decline ~= store.declineGuildInvites then
        pcall(SetAutoDeclineGuildInvites, store.declineGuildInvites)
    end

    -- Chat colours and class-coloured names
    for chatType, c in pairs(store.chatColors or {}) do
        pcall(ChangeChatColor, chatType, c[1], c[2], c[3])
    end
    for chatType, byClass in pairs(store.chatClassNames or {}) do
        local info = ChatTypeInfo[chatType]
        if info and (info.colorNameByClass and true or false) ~= byClass then
            pcall(SetChatColorNameByClass, chatType, byClass)
        end
    end

    -- action bars: delayed (the server mirrors the toggles back), then redrawn
    if store.actionBars then
        local toggles = store.actionBars
        C_Timer.After(4, function()
            if InCombatLockdown() then return end
            pcall(SetActionBarToggles, unpack(toggles))
            C_Timer.After(1, function()
                if not InCombatLockdown() then
                    pcall(securecall, MultiActionBar_Update)
                end
            end)
        end)
    end

    -- A watched CVar runs Blizzard's callback inside this call and taints what it writes (the raid
    -- frame options): any change asks for a clean reload, after the action bar pass.
    if changed > 0 or layoutChanged or chatChanged then
        C_Timer.After(6, function()
            if not InCombatLockdown() then
                ns.ShowDialog("FLAREUI_SYNC_RELOAD", sourceName, { layout = layoutIndex })
            end
        end)
    end

    charDB.syncApplied = store.savedAt
    Tweaks.syncLoading = false
end

function Tweaks.SetAtLogout(name, value)
    local later = Tweaks.atLogout
    if not later then
        later = {}
        Tweaks.atLogout = later
        local ending = CreateFrame("Frame")
        ending:RegisterEvent("PLAYER_LOGOUT")
        ending:SetScript("OnEvent", function()
            for cvar, v in pairs(later) do pcall(SetCVar, cvar, v) end
        end)
    end
    later[name] = value
end

-- A throw halfway releases syncLoading and says so
local function RunLoadSync()
    local ok, err = pcall(LoadSync)
    if not ok then
        Tweaks.syncLoading = false
        ns.Print(L["Sync Blizzard UI stopped partway:"] .. " " .. tostring(err), true)
    end
end

-- Copy Now (the settings) and the first-login question's Copy
function Tweaks:CopySyncNow()
    if InCombatLockdown() then return end
    RunLoadSync()
end

-- Whether Copy Now has something to copy: sync on, this isn't the source, the source saved a snapshot
function Tweaks:CanCopySync()
    local db = GetDb()
    local account = db and db.syncUI and GetSyncStore()
    return account and account.source ~= nil and not IsSource(account)
        and type(account.snapshot) == "table" and account.snapshot.savedAt ~= nil or false
end

-- The once-per-character question, at the first login after the source saved a snapshot. Either answer
-- is kept (charDB.syncAsked), and chat says where later copies come from.
function Tweaks.SyncAnswered()
    local charDB = ns.CharDB()
    charDB.syncAsked = true
    local label = SourceLabel((GetSyncStore() or {}).source) or "?"
    Print(L["To copy %s's settings again, use Copy Now in FlareUI's settings: General > Sync Blizzard UI."]:format(label))
end

function Tweaks.AskSync()
    if not Tweaks:CanCopySync() then return end
    local charDB = ns.CharDB()
    -- (a character that took a sync while copies ran on their own counts as asked, and is told once
    -- that copies are by hand)
    if charDB.syncApplied ~= nil and not charDB.syncAsked then
        charDB.syncAsked = true
        Print(L["Sync Blizzard UI no longer copies on its own. To copy %s's settings again, use Copy Now in FlareUI's settings: General > Sync Blizzard UI."]
            :format(SourceLabel(GetSyncStore().source) or "?"))
        return
    end
    if charDB.syncAsked then return end
    if InCombatLockdown() then
        SyncEvents:RegisterEvent("PLAYER_REGEN_ENABLED", function()
            SyncEvents:UnregisterEvent("PLAYER_REGEN_ENABLED")
            Tweaks.AskSync()
        end)
        return
    end
    ns.ShowDialog("FLAREUI_SYNC_ASK", SourceLabel(GetSyncStore().source) or "?")
end

local function InitSyncUI()
    SyncEvents:RegisterEvent("PLAYER_LOGOUT", SaveSync)
    -- Enemy Nameplates in Combat Only flips its CVar at every fight; the snapshot takes the player's
    -- own value from the forced-CVar memory, so those writes need no new snapshot
    -- only the settings the snapshot keeps: the game writes other CVars on its own all the time
    local watched = {}
    for _, n in ipairs(SYNC_CVARS) do watched[n:lower()] = true end
    SyncEvents:RegisterEvent("CVAR_UPDATE", function(_, name)
        local NP = ns.Nameplates
        if type(name) == "string" and name ~= "nameplateShowEnemies"
            and not (NP and NP.FriendlyIndex and NP.FriendlyIndex(name) and NP.FriendlyHeld())
            and watched[name:lower()] then QueueSaveSync() end
    end)
    SyncEvents:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED", QueueSaveSync)
    SyncEvents:RegisterEvent("UPDATE_CHAT_WINDOWS", QueueSaveSync)
    SyncEvents:RegisterEvent("UPDATE_FLOATING_CHAT_WINDOWS", QueueSaveSync)

    -- (the snapshot reads Blizzard's settings: only once the game has loaded them)
    ns.AfterSettingsLoaded(function() C_Timer.After(3, function()
        -- the once-per-character question (nothing on the source, or with no snapshot yet)
        Tweaks.AskSync()
        -- the source's first snapshot; with no source yet, this character becomes it
        C_Timer.After(1, SaveSync)
    end) end)
end

-- Read by the source button in the options
function Tweaks:IsSyncSource()
    return IsSource(GetSyncStore())
end

function Tweaks:GetSyncSourceLabel()
    local store = GetSyncStore()
    -- a source saved before full names were kept: this character's own full name (read, not saved)
    if store and IsSource(store) and not store.source.full then
        local me = Me()
        if me then return me.full end
    end
    return store and SourceLabel(store.source) or nil
end

-- The snapshot is taken at once, for the other characters' next login
function Tweaks:MakeSyncSource()
    local store, me = GetSyncStore(), Me()
    if not (store and me) then return end
    -- a new source sends everything: the old snapshot's values are another character's
    if not (type(store.source) == "table" and store.source.guid == me.guid) then store.snapshot = nil end
    store.source = me
    -- the source never applies a snapshot, but if it hands the role on it must take the next one
    ns.CharDB().syncApplied = nil
    SaveSync()
end

--------------------------------------------------
-- 5. VENDOR: SELL JUNK / REPAIR
-- Junk is sold by Blizzard's C_MerchantFrame.SellAllJunkItems; the value is the gold that came in.
--------------------------------------------------
-- The gold that came in counts, not prices read beforehand: an item the client hasn't loaded has no
-- price yet, and the server sells in steps, past its rate limit skipping some (a second sale picks
-- those up)
-- the waits below register and drop events on an object of their own, so no other feature's
-- handler for the same events is replaced or dropped with them (AceEvent: one per object and event)
Tweaks.VendorEvents = {}
LibStub("AceEvent-3.0"):Embed(Tweaks.VendorEvents)

-- Gold in chat lines (repairs, junk sold): with the coin icons, as the game's own money lines
function Tweaks.Money(copper)
    if GetMoneyString then return GetMoneyString(copper, true) end
    return C_CurrencyInfo.GetCoinText(copper)
end

-- Half a second after a guild repair: what got repaired is split between the bank (up to its daily limit,
-- -1: none) and your gold, and anything still broken is paid from your gold now. addSpent gets your share
-- (the junk report counts it).
function Tweaks.FinishGuildRepair(cost, limit, addSpent)
    local left, can = GetRepairAllCost()
    left = (can and left and left > 0) and left or 0
    local repaired = math_max(0, cost - left)
    local guildPart = limit < 0 and repaired or math_min(limit, repaired)
    local ownPart = repaired - guildPart
    if guildPart > 0 then Print(L["Repaired for %s from guild funds."]:format(Tweaks.Money(guildPart))) end
    if ownPart > 0 then
        addSpent(ownPart)
        Print(L["Repaired for %s."]:format(Tweaks.Money(ownPart)))
    end
    if left > 0 and CanMerchantRepair() then
        if GetMoney() >= left then
            RepairAllItems()
            addSpent(left)
            Print(L["Repaired for %s."]:format(Tweaks.Money(left)))
        else
            Print(L["Not enough gold to repair (%s)."]:format(Tweaks.Money(left)))
        end
    end
end

local function OnMerchantShow()
    local db = GetDb()
    -- (Vendor sits on Bags & Looting: it follows that page's switch)
    if not db or IsShiftKeyDown() or not ns.BagModuleOn() then return end
    local selling = db.sellJunk and C_MerchantFrame.IsSellAllJunkEnabled() and C_MerchantFrame.GetNumJunkItems() > 0
    local repairing = db.autoRepair and CanMerchantRepair()
    local before, spent, repaired = GetMoney(), 0, not repairing

    -- true once there is nothing left to repair or the repair was paid
    local function TryRepair()
        local cost, canRepair = GetRepairAllCost()
        if not (canRepair and cost and cost > 0) then return true end
        -- Repair with Guild Funds: the guild bank pays first when your rank may, as Blizzard's guild repair
        -- button does, which checks no daily limit: the server takes what the limit allows. Whatever is
        -- still broken a moment later (the bank paid only part, or none) your own gold pays. Only a limit
        -- already used up today (0) goes straight to your gold.
        if db.repairGuild and CanGuildBankRepair and CanGuildBankRepair() then
            local limit = GetGuildBankWithdrawMoney and GetGuildBankWithdrawMoney() or 0
            if limit ~= 0 then
                RepairAllItems(true)
                C_Timer.After(0.5, function() Tweaks.FinishGuildRepair(cost, limit, function(own) spent = spent + own end) end)
                return true
            end
        end
        if GetMoney() < cost then return false end
        RepairAllItems()
        spent = spent + cost
        Print(L["Repaired for %s."]:format(Tweaks.Money(cost)))
        return true
    end
    local function CantAfford()
        local cost = GetRepairAllCost()
        if cost and cost > 0 then
            Print(L["Not enough gold to repair (%s)."]:format(Tweaks.Money(cost)))
        end
    end
    local function Finish()
        Tweaks.VendorEvents:UnregisterEvent("PLAYER_MONEY")
        Tweaks.VendorEvents:UnregisterEvent("MERCHANT_CLOSED")
    end

    if repairing then repaired = TryRepair() end
    if not selling then
        if not repaired then CantAfford() end
        return
    end

    local sold = C_MerchantFrame.GetNumJunkItems()
    C_MerchantFrame.SellAllJunkItems()
    -- The junk gold arrives a moment after the sale, so a repair it has to pay for waits for it
    if not repaired then
        Tweaks.VendorEvents:RegisterEvent("PLAYER_MONEY", function()
            if TryRepair() then
                repaired = true
                Tweaks.VendorEvents:UnregisterEvent("PLAYER_MONEY")
            end
        end)
        Tweaks.VendorEvents:RegisterEvent("MERCHANT_CLOSED", Finish)
    end
    local function Report()
        local gained = GetMoney() - before + spent
        if gained > 0 then Print(L["Sold %d junk items for %s."]:format(sold, Tweaks.Money(gained))) end
        if not repaired then
            Finish()
            CantAfford()
        end
    end
    C_Timer.After(1.5, function()
        -- the second pass asks again: still on, Shift not held, and not on the Buyback tab (an item
        -- bought back just now would be sold again)
        local open = MerchantFrame and MerchantFrame:IsShown() and MerchantFrame.selectedTab == 1
        local db = GetDb()
        if open and db and db.sellJunk and ns.BagModuleOn() and not IsShiftKeyDown() and C_MerchantFrame.GetNumJunkItems() > 0 then
            sold = sold + C_MerchantFrame.GetNumJunkItems()
            C_MerchantFrame.SellAllJunkItems()
            C_Timer.After(1.5, Report)
        else
            Report()
        end
    end)
end

local function InitVendor()
    Tweaks:RegisterEvent("MERCHANT_SHOW", OnMerchantShow)
    -- Blizzard's own Sell All Junk button is redundant with auto-selling
    if MerchantSellAllJunkButton then
        MerchantSellAllJunkButton:HookScript("OnShow", function(btn)
            local db = GetDb()
            if db and db.sellJunk and ns.BagModuleOn() then btn:Hide() end
        end)
    end
end

--------------------------------------------------
-- 7. CAMERA & LOOT
--------------------------------------------------
local ZOOM_STEP = 4.0
local origZoomIn, origZoomOut

-- CameraZoomIn / Out are replaced (the wheel bindings call the globals; no hook can change the
-- step); the originals come back when the option is off. CVars go back to the player's own values
-- only when FlareUI changed them (ForcedCVars).
-- The memory lives where the game keeps the CVar: per character for a CVar saved per character (so
-- one character's switch never writes its value over another's), account-wide otherwise
Tweaks.FORCED_KEYS = {
    maxZoom = "cameraDistanceMaxZoomFactor", zoomSpeed = "cameraZoomSpeed",
    tips = "showTutorials", combatPlates = "nameplateShowEnemies", mapFade = "mapFade",
    combatFriendly = "nameplateShowFriendlyPlayers",   -- Combat Friendly Plates (holds all three type switches)
    cityFriendly = "nameplateShowFriendlyPlayers",     -- Hide Friendly Players in Cities (holds the players switch)
    friendlyOff = "nameplateShowFriendlyPlayers",      -- Show Friendly Plates: Off (keeps the types picked)
    compare = "alwaysCompareItems",   -- the Tooltips module's Compare with Shift
    keyDown = "ActionButtonUseKeyDown",   -- Cast on Key Press
    combatText = "enableFloatingCombatText",   -- Scrolling Combat Text (ScrollingText.lua ST.ApplySwitch)
}

function Tweaks.SavedPerCharacter(cvar)
    if not (C_CVar and C_CVar.GetCVarInfo) then return false end
    local ok, _, _, _, perCharacter = pcall(C_CVar.GetCVarInfo, cvar)
    return ok and perCharacter == true
end

function Tweaks.ForcedCVars(key)
    local global = ns.db and ns.db.global
    if not global then return {} end
    global.forcedCVars = global.forcedCVars or {}
    local cvar = Tweaks.FORCED_KEYS[key]
    if not (cvar and Tweaks.SavedPerCharacter(cvar)) then return global.forcedCVars end
    local char = ns.CharDB()
    char.forcedCVars = char.forcedCVars or {}
    -- a value held account-wide for this key moves to the character
    if global.forcedCVars[key] ~= nil and char.forcedCVars[key] == nil then
        char.forcedCVars[key] = global.forcedCVars[key]
    end
    global.forcedCVars[key] = nil
    return char.forcedCVars
end

-- The value to put back; a stored true (no value was read) puts back Blizzard's default
function Tweaks.StoredCVar(stored, cvar)
    if stored ~= true then return stored end
    local ok, default = pcall(C_CVar.GetCVarDefault, cvar)
    return ok and default or nil
end

function Tweaks.RestoreTips(stored)
    local saved = type(stored) == "table" and stored or {}
    pcall(SetCVar, "showTutorials", saved.tutorials or 1)
    pcall(SetCVar, "showNPETutorials", saved.npe or 1)
    pcall(SetCVar, "hideHelptips", saved.helptips or 0)
end

-- Max Zoom and Zoom Speed: nil = Blizzard's own (left alone). The old Better Camera switches
-- (maxCameraZoom, fasterCameraZoom) carry over as FlareUI's values (2.6 and 50)
function Tweaks.CameraDefault(cvar)
    local ok, v = pcall(C_CVar.GetCVarDefault, cvar)
    return ok and tonumber(v) or nil
end
local function ApplyCamera()
    local db = GetDb()
    if not db then return end
    if db.maxCameraZoom then db.cameraMaxZoom = db.cameraMaxZoom or 2.6; db.maxCameraZoom = false end
    if db.fasterCameraZoom then db.cameraZoomSpeed = db.cameraZoomSpeed or 50; db.fasterCameraZoom = false end
    local forced = Tweaks.ForcedCVars("maxZoom")
    if db.cameraMaxZoom then
        forced.maxZoom = forced.maxZoom or GetCVar("cameraDistanceMaxZoomFactor") or true
        pcall(SetCVar, "cameraDistanceMaxZoomFactor", db.cameraMaxZoom)
    elseif forced.maxZoom then
        pcall(SetCVar, "cameraDistanceMaxZoomFactor", Tweaks.StoredCVar(forced.maxZoom, "cameraDistanceMaxZoomFactor"))
        forced.maxZoom = nil
    end
    -- The gamepad's stick zoom calls the same functions every frame with a small step of its own:
    -- with the Gamepad UI on they stay Blizzard's, and otherwise only the bindings' step of 1 grows
    if db.cameraZoomSpeed and not ns.IsGamepadUI() then
        -- each wheel step also travels further as the speed rises: 1 at Blizzard's speed, ZOOM_STEP at 50
        local base = Tweaks.CameraDefault("cameraZoomSpeed") or 20
        local wheel = 1
        if db.cameraZoomSpeed > base then
            wheel = 1 + (ZOOM_STEP - 1) * math.min(1, (db.cameraZoomSpeed - base) / math.max(1, 50 - base))
        end
        origZoomIn = origZoomIn or _G.CameraZoomIn
        origZoomOut = origZoomOut or _G.CameraZoomOut
        _G.CameraZoomIn = function(step, ...)
            if step == 1 then step = wheel end
            return origZoomIn(step, ...)
        end
        _G.CameraZoomOut = function(step, ...)
            if step == 1 then step = wheel end
            return origZoomOut(step, ...)
        end
        forced = Tweaks.ForcedCVars("zoomSpeed")
        forced.zoomSpeed = forced.zoomSpeed or GetCVar("cameraZoomSpeed") or true
        pcall(SetCVar, "cameraZoomSpeed", db.cameraZoomSpeed)
    else
        if origZoomIn then _G.CameraZoomIn, _G.CameraZoomOut = origZoomIn, origZoomOut end
        forced = Tweaks.ForcedCVars("zoomSpeed")
        if forced.zoomSpeed then
            pcall(SetCVar, "cameraZoomSpeed", Tweaks.StoredCVar(forced.zoomSpeed, "cameraZoomSpeed"))
            forced.zoomSpeed = nil
        end
    end
end

-- LOOT_READY says whether to auto-loot: every eligible slot is taken at once, on the first event only.
-- A duplicate event for the same loot (LOOT_OPENED after LOOT_READY) is skipped while grabbing or after
-- the loot was handed back to the player (bounded by REVEAL so a missed LOOT_CLOSED self-heals), and
-- LOOT_CLOSED clears state so the next loot starts right away.
-- A slot the server turns down in that burst stays, and the window with it (a corpse's several slots
-- now and then, a skin's one never). The slots still full are asked for again, a few times while the
-- window is open (as other fast loot addons retry); when general bags are full, item slots are left to
-- Blizzard's auto-loot (avoiding duplicate full-bag errors) while money and currency still loot.
-- (a table, not locals: this file's main chunk is near its 200 locals)
-- The window (Blizzard's or FlareUI's) would show until the server's LOOT_CLOSED, a moment longer on a
-- corpse with several slots than on a skin. So it goes see-through for the grab, never hidden (hiding
-- either closes the loot), and comes back when the player must act: a slot on a roll, full general bags
-- with an item waiting, a loot error, a bind question, master loot, manual loot, or loot still there
-- after REVEAL seconds.
Tweaks.loot = { takenAt = 0, window = 0, tries = 0, state = nil, hidden = false,
    RETRY = 0.4, TRIES = 3, REVEAL = 1.5, faded = {},
    FRAMES = { "FlareUI_LootWindow", "LootFrame" },
    ERRORS = { "ERR_INV_FULL", "ERR_BAG_FULL", "ERR_LOOT_NO_SPACE", "ERR_ITEM_MAX_COUNT",
        "ERR_LOOT_CANT_LOOT_THAT_NOW", "ERR_LOOT_ROLL_PENDING" } }

-- see-through, or back to full: not the opacity it had before, since Blizzard's close animation leaves
-- LootFrame at 0 and fast loot runs before it opens again
function Tweaks.FadeLoot(on)
    local loot = Tweaks.loot
    for _, name in ipairs(loot.FRAMES) do
        local frame = _G[name]
        -- Blizzard's loot window in the Gamepad UI: the controller focuses it, so it fades by animation
        -- and its alpha is never written (GamepadMode.lua ns.FadeBlizzard)
        local gamepadLoot = name == "LootFrame" and ns.IsGamepadUI()
        if frame and on and not frame.isInEditMode then
            if gamepadLoot then
                if ns.FadeBlizzard then
                    loot.faded[name] = true
                    ns.FadeBlizzard(frame, 0)
                end
            else
                loot.faded[name] = true
                frame:SetAlpha(0)
            end
        elseif frame and not on and loot.faded[name] ~= nil then
            if ns.FadeBlizzard then ns.FadeBlizzard(frame, nil) end
            if not gamepadLoot then frame:SetAlpha(1) end
            loot.faded[name] = nil
        end
    end
end

function Tweaks.StopFade()
    local loot = Tweaks.loot
    loot.hidden = false
    if loot.driver then loot.driver:Hide() end
    Tweaks.FadeLoot(false)
end

function Tweaks.EndLoot()
    local loot = Tweaks.loot
    loot.takenAt, loot.tries, loot.window, loot.state = 0, 0, loot.window + 1, nil
    Tweaks.StopFade()
end

-- close: nothing left to take and the window still open
function Tweaks.RevealLoot(close)
    local loot = Tweaks.loot
    if close then
        if loot.hidden then
            Tweaks.EndLoot()
            CloseLoot()
        end
        return
    end
    loot.window = loot.window + 1
    loot.tries = 0
    if loot.state == "grabbing" then
        loot.state = "handed"
        loot.takenAt = GetTime()
    end
    Tweaks.StopFade()
end

function Tweaks.LootLeft()
    local left = 0
    for slot = 1, GetNumLootItems() do
        if not (GetLootSlotType and Enum.LootSlotType) or GetLootSlotType(slot) ~= Enum.LootSlotType.None then left = left + 1 end
    end
    return left
end

function Tweaks.LootDriver()
    local loot = Tweaks.loot
    if loot.driver then return loot.driver end
    local f = CreateFrame("Frame")
    f:Hide()
    -- every frame: Blizzard's open animation sets the alpha again as it plays
    f:SetScript("OnUpdate", function()
        Tweaks.FadeLoot(true)
        if GetTime() - loot.takenAt < loot.REVEAL then return end
        Tweaks.RevealLoot(Tweaks.LootLeft() == 0)
    end)
    for _, event in ipairs({ "UI_ERROR_MESSAGE", "LOOT_BIND_CONFIRM", "OPEN_MASTER_LOOT_LIST" }) do
        f:RegisterEvent(event)
    end
    f:SetScript("OnEvent", function(_, event, _, message)
        if loot.state ~= "grabbing" then return end
        if event == "LOOT_BIND_CONFIRM" then
            -- Skip Loot Confirmations answers it itself (not in the Gamepad UI)
            local db = GetDb()
            if db and db.skipLootConfirm and not ns.IsGamepadUI() then return end
        end
        if event ~= "UI_ERROR_MESSAGE" then return Tweaks.RevealLoot() end
        if not canaccessvalue(message) then return end
        for _, key in ipairs(loot.ERRORS) do
            if _G[key] and message == _G[key] then return Tweaks.RevealLoot() end
        end
    end)
    loot.driver = f
    return f
end

-- general bags only (family 0): a profession bag, quiver, or soul bag holds only its own items
function Tweaks.BagsFull()
    if not (C_Container and C_Container.GetContainerNumFreeSlots) then return false end
    for bag = _G.BACKPACK_CONTAINER or 0, NUM_BAG_SLOTS or 4 do
        local free, family = C_Container.GetContainerNumFreeSlots(bag)
        if (family or 0) == 0 and type(free) == "number" and free > 0 then return false end
    end
    return true
end

-- asks for every eligible slot still holding something (none waiting on a roll, and no item slots
-- when general bags are full so Blizzard's auto-loot handles stacks/special bags without duplicate errors)
function Tweaks.TakeLootSlots(skipItems)
    local asked = 0
    if skipItems == nil then skipItems = Tweaks.BagsFull() end
    local types = Enum and Enum.LootSlotType
    for slot = GetNumLootItems(), 1, -1 do
        local slotType = GetLootSlotType and GetLootSlotType(slot)
        -- (as Blizzard's LootFrame.lua: an emptied slot is of type None)
        local full = not (types and slotType == types.None)
        local locked = GetLootSlotInfo and select(6, GetLootSlotInfo(slot))
        local itemBlocked = skipItems and not (types and (slotType == types.Money or slotType == types.Currency))
        if full and not locked and not itemBlocked then
            LootSlot(slot)
            asked = asked + 1
        end
    end
    return asked
end

-- full general bags with an unlocked item waiting, or a slot on a roll: the player's to deal with
function Tweaks.NeedsWindow(full)
    if full == nil then full = Tweaks.BagsFull() end
    local types = Enum and Enum.LootSlotType
    for slot = 1, GetNumLootItems() do
        local locked = GetLootSlotInfo and select(6, GetLootSlotInfo(slot))
        if locked then return true end
        if full then
            local slotType = GetLootSlotType and GetLootSlotType(slot)
            if not (types and (slotType == types.Money or slotType == types.Currency or slotType == types.None)) then
                return true
            end
        end
    end
    return false
end

-- one more go for this window's slots, then the next one later (window: the loot it was planned for)
function Tweaks.RetryLoot(window)
    local loot = Tweaks.loot
    if window ~= loot.window or loot.state ~= "grabbing" or loot.tries >= loot.TRIES then return end
    loot.tries = loot.tries + 1
    if Tweaks.TakeLootSlots() > 0 then C_Timer.After(loot.RETRY, function() Tweaks.RetryLoot(window) end) end
end

local function FastLoot(_, autoLoot)
    local db = GetDb()
    local loot = Tweaks.loot
    if not (autoLoot and db and db.fasterLoot and ns.BagModuleOn()) then
        if loot.state or loot.hidden then Tweaks.EndLoot() end
        return
    end
    -- skip duplicate events for the same loot while grabbing or after handing control back (bounded by REVEAL)
    if (loot.state == "grabbing" or loot.state == "handed") and GetTime() - loot.takenAt < loot.REVEAL then return end
    -- an event that comes before the slots are filled must not use up this window's one go
    if GetNumLootItems() == 0 then return end
    loot.takenAt, loot.tries, loot.window, loot.state = GetTime(), 0, loot.window + 1, "grabbing"
    local window = loot.window
    local full = Tweaks.BagsFull()
    local driver = Tweaks.LootDriver()
    if not Tweaks.NeedsWindow(full) then
        loot.hidden = true
        driver:Show()
        Tweaks.FadeLoot(true)
    else
        Tweaks.StopFade()
    end
    if Tweaks.TakeLootSlots(full) > 0 then C_Timer.After(loot.RETRY, function() Tweaks.RetryLoot(window) end) end
end

-- Stop Fading While Moving (tweaks.mapNoFade): the game fades the world map while you move (the mapFade CVar,
-- on by default, offered on no options page); this turns it off and gives your own value back when it goes off.
-- The old switch (tweaks.mapFade) turned the fade on, which it already was: it is dropped, and a value
-- it held is given back once (the same memory slot). Leatrix Maps has its own map fade option and sets the
-- CVar at each login: while it is loaded the CVar is its alone.
function Tweaks.ApplyMapFade()
    local db = GetDb()
    if not db then return end
    db.mapFade = nil
    if C_AddOns.IsAddOnLoaded("Leatrix_Maps") then return end
    local forced = Tweaks.ForcedCVars("mapFade")
    if db.mapNoFade then
        if forced.mapFade == nil then forced.mapFade = GetCVar("mapFade") or "1" end
        pcall(SetCVar, "mapFade", 0)
    elseif forced.mapFade ~= nil then
        pcall(SetCVar, "mapFade", forced.mapFade)
        forced.mapFade = nil
    end
end

-- Cast on Key Press: Blizzard's ActionButtonUseKeyDown CVar, which Forever's Options don't offer;
-- the player's own value comes back when it goes off
-- The game refuses this one in a fight (a login or reload in combat): then it waits for the fight's end.
function Tweaks.ApplyKeyDown()
    local db = GetDb()
    if not db then return end
    local forced = Tweaks.ForcedCVars("keyDown")
    if not db.keyDown and forced.keyDown == nil then return end
    if InCombatLockdown() then
        local waiter = Tweaks.keyDownWaiter
        if not waiter then
            waiter = CreateFrame("Frame")
            Tweaks.keyDownWaiter = waiter
            waiter:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                Tweaks.ApplyKeyDown()
            end)
        end
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    if db.keyDown then
        if forced.keyDown == nil then forced.keyDown = GetCVar("ActionButtonUseKeyDown") or "0" end
        if GetCVar("ActionButtonUseKeyDown") ~= "1" then pcall(SetCVar, "ActionButtonUseKeyDown", 1) end
    elseif forced.keyDown ~= nil then
        pcall(SetCVar, "ActionButtonUseKeyDown", forced.keyDown)
        forced.keyDown = nil
    end
end

local function InitCameraLoot()
    -- Blizzard's settings: once the game has loaded its own (Core.lua ns.AfterSettingsLoaded)
    ns.AfterSettingsLoaded(function()
        ApplyCamera()
        Tweaks.ApplyMapFade()
        Tweaks.ApplyKeyDown()
    end)
end
function Tweaks.InitLoot()
    Tweaks:RegisterEvent("LOOT_READY", FastLoot)
    Tweaks:RegisterEvent("LOOT_OPENED", FastLoot)   -- the second chance, same payload (autoLoot first)
    Tweaks:RegisterEvent("LOOT_CLOSED", Tweaks.EndLoot)
    Tweaks:RegisterEvent("PLAYER_LEAVING_WORLD", Tweaks.EndLoot)
end

--------------------------------------------------
-- 8. HIDE
--------------------------------------------------
-- Hide Error Messages keeps only the errors the player would otherwise miss (loot, money, quest
-- log), shown through Blizzard's TryDisplayMessage. The others keep their sound (Tweaks.ErrorSound)
local KEPT_ERRORS = {
    "ERR_INV_FULL", "ERR_ITEM_MAX_COUNT", "ERR_LOOT_GONE",    -- loot that did not make it into the bags
    "ERR_BAG_FULL", "ERR_LOOT_NO_SPACE",                      -- (only those the client has are kept)
    "ERR_NOT_ENOUGH_MONEY", "ERR_TOO_MUCH_GOLD",              -- money
    "ERR_QUEST_LOG_FULL",                                     -- quests
    -- a vote to remove someone from a dungeon group that could not start: otherwise nothing says why
    "ERR_PARTY_LFG_BOOT_LIMIT", "ERR_PARTY_LFG_BOOT_DUNGEON_COMPLETE", "ERR_PARTY_LFG_BOOT_IN_COMBAT",
    "ERR_PARTY_LFG_BOOT_IN_PROGRESS", "ERR_PARTY_LFG_BOOT_LOOT_ROLLS",
}

-- The sound a hidden error would have made, picked as Blizzard's TryDisplayMessage does. Blizzard holds repeats back
-- while their text is still up; without the text, the same error is silent for half a second.
Tweaks.errorSoundAt = {}
function Tweaks.ErrorSound(frame, messageType, message)
    if type(messageType) ~= "number" or not GetGameMessageInfo then return end
    -- (Flare Extras' own switch for this is on: it plays them)
    local theirs = ns.Settings and ns.Settings.rows and ns.Settings.rows["qol.fe_keepErrorSounds"]
    if theirs and theirs.get and theirs.get() then return end
    if frame:GetMessagesSuppressed() or not frame:ShouldDisplayMessageType(messageType, message) then return end
    local now, last = GetTime(), Tweaks.errorSoundAt[messageType]
    if last and now - last < 0.5 then return end
    Tweaks.errorSoundAt[messageType] = now
    local _, sound, voice = GetGameMessageInfo(messageType)
    if voice then C_Sound.PlayVocalErrorSound(voice) elseif sound then PlaySound(sound) end
end

local function InitHideErrors()
    local frame = _G.UIErrorsFrame
    if not frame then return end
    local kept = {}
    for _, key in ipairs(KEPT_ERRORS) do
        if _G[key] then kept[_G[key]] = true end
    end
    frame:UnregisterEvent("UI_ERROR_MESSAGE")
    -- /uierrorson (or another addon) gives the event back to the errors frame: taken off again, or every
    -- error would show, and the kept ones twice
    hooksecurefunc(frame, "RegisterEvent", function(self, event)
        if event == "UI_ERROR_MESSAGE" then self:UnregisterEvent("UI_ERROR_MESSAGE") end
    end)
    local listener = CreateFrame("Frame")
    listener:RegisterEvent("UI_ERROR_MESSAGE")
    listener:SetScript("OnEvent", function(_, _, messageType, message)
        if message and kept[message] then
            frame:TryDisplayMessage(messageType, message, RED_FONT_COLOR:GetRGB())
        else
            Tweaks.ErrorSound(frame, messageType, message)
        end
    end)
    -- ping errors come through Blizzard's own event router, straight into the errors frame
    local game = _G.GameEvent
    if game and game.UnregisterInternalEvent then
        game.UnregisterInternalEvent("PING_SYSTEM_ERROR")
    end
end

local function InitHideZoneText()
    if ZoneTextFrame then ZoneTextFrame:SetScript("OnShow", ZoneTextFrame.Hide) end
    if SubZoneTextFrame then SubZoneTextFrame:SetScript("OnShow", SubZoneTextFrame.Hide) end
end

-- Frame Numbers: the damage and healing numbers on the player and pet portraits, and the status text
-- (health and power numbers) on Blizzard's player, pet, target and focus frames. The texts fade to
-- nothing rather than hide: Blizzard shows and hides them on its own.
local function StatusBars()
    local bars = {}
    local function Add(bar) if bar then bars[#bars + 1] = bar end end
    if PlayerFrame_GetHealthBar then Add(PlayerFrame_GetHealthBar()) end
    if PlayerFrame_GetManaBar then Add(PlayerFrame_GetManaBar()) end
    Add(_G.PetFrameHealthBar)
    Add(_G.PetFrameManaBar)
    for _, frame in ipairs({ _G.TargetFrame, _G.FocusFrame }) do
        local main = frame and frame.TargetFrameContent and frame.TargetFrameContent.TargetFrameContentMain
        local container = main and main.HealthBarsContainer
        Add(container and container.HealthBar)
        Add(main and main.ManaBar)
    end
    return bars
end

local function ApplyStatusText(hide)
    if not (hide or Tweaks.statusTextHidden) then return end
    for _, bar in ipairs(StatusBars()) do
        -- (any of them can be missing)
        for _, key in ipairs({ "TextString", "LeftText", "RightText" }) do
            local text = bar[key]
            if text and text.SetAlpha then text:SetAlpha(hide and 0 or 1) end
        end
    end
    Tweaks.statusTextHidden = hide or nil
end

local function ApplyPortraitNumbers()
    local db = GetDb()
    if not db then return end
    local hide = db.hidePortraitNumbers
    ApplyStatusText(hide)
    local indicator = PlayerFrame and PlayerFrame.PlayerFrameContent and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
        and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HitIndicator
    if indicator and (hide or Tweaks.hitIndicatorHidden) then
        indicator:SetShown(not hide)
        Tweaks.hitIndicatorHidden = hide or nil
    end
    if PetHitIndicator then
        if hide then
            if not Tweaks.petHitHooked then
                Tweaks.petHitHooked = true
                hooksecurefunc(PetHitIndicator, "Show", function(f) local d = GetDb(); if d and d.hidePortraitNumbers then f:Hide() end end)
            end
            PetHitIndicator:Hide()
        end
    end
end

local function ApplyTips()
    local db = GetDb()
    if not db then return end
    local forced = Tweaks.ForcedCVars("tips")
    if db.hideTips then
        forced.tips = forced.tips or { tutorials = GetCVar("showTutorials"), npe = GetCVar("showNPETutorials"),
            helptips = GetCVar("hideHelptips") }
        pcall(SetCVar, "showTutorials", 0)
        pcall(SetCVar, "showNPETutorials", 0)
        -- the setting Blizzard's help tips read before each one opens (HelpTip:AreHelpTipsEnabled): without it,
        -- tips that open after login still show
        pcall(SetCVar, "hideHelptips", 1)
        -- HideAllSystem() with no system only matches system-less tips: close every active one
        if HelpTip and HelpTip.framePool then
            local open = {}
            for frame in HelpTip.framePool:EnumerateActive() do open[#open + 1] = frame end
            for _, frame in ipairs(open) do frame:Close() end
        end
    elseif forced.tips then
        Tweaks.RestoreTips(forced.tips)
        forced.tips = nil
    end
end

-- Hide Clutter > Loot Alerts: Blizzard's loot pop-ups (items won or looted,
-- upgrades, money) skip their alert while it's on. Each queue's own skip check (the loot one's: the
-- enableLootToasts CVar) still runs; no CVar is changed, so off leaves nothing to put back.
local LOOT_ALERT_SYSTEMS = { "LootAlertSystem", "LootUpgradeAlertSystem", "MoneyWonAlertSystem" }
function Tweaks.ApplyLootAlerts()
    for _, name in ipairs(LOOT_ALERT_SYSTEMS) do
        local queue = _G[name]
        if queue and queue.SetShouldIgnoreAlertsFunction and not queue.FlareUI_LootHooked then
            queue.FlareUI_LootHooked = true
            local own = queue.shouldIgnoreAlertsFunc
            queue:SetShouldIgnoreAlertsFunction(function(...)
                local d = GetDb()
                if d and d.hideLootAlerts then return true end
                return own and own(...) or false
            end)
        end
    end
end

local function InitHide()
    local db = GetDb()
    if not db then return end
    if db.hideErrors then InitHideErrors() end
    if db.hideZoneText then InitHideZoneText() end
    ApplyPortraitNumbers()
    ns.AfterSettingsLoaded(ApplyTips)   -- (a Blizzard setting: once the game has loaded its own)
    if db.hideLootAlerts then Tweaks.ApplyLootAlerts() end
end

--------------------------------------------------
-- 12. PARTY FRAME UNCLAMP (always on)
-- Edit Mode's clamp stops the party frames short of the left edge; switched off once, after combat
-- if need be.
--------------------------------------------------
local function UnclampPartyFrame()
    local party = _G.PartyFrame
    if not party then return end
    if InCombatLockdown() then
        local waiter = CreateFrame("Frame")
        waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
        waiter:SetScript("OnEvent", function(self)
            self:UnregisterAllEvents()
            party:SetClampedToScreen(false)
        end)
        return
    end
    party:SetClampedToScreen(false)
end

--------------------------------------------------
-- 13. AUTO-TYPE DELETE (the word goes into the box; Yes still has to be pressed)
-- The dialog's Enter handler deletes as soon as the word is in, so the box gives up its focus.
--------------------------------------------------
local DELETE_DIALOGS = { DELETE_GOOD_ITEM = true, DELETE_GOOD_QUEST_ITEM = true }

-- the item on the cursor (the one the dialog deletes) can still be refunded
function Tweaks.CursorItemRefundable()
    local location = C_Cursor and C_Cursor.GetCursorItem and C_Cursor.GetCursorItem()
    if not (location and location.IsValid and location:IsValid() and C_Item.CanBeRefunded) then return false end
    local ok, refundable = pcall(C_Item.CanBeRefunded, location)
    return ok and canaccessvalue(refundable) and refundable and true or false
end

local function InitAutoDelete()
    hooksecurefunc("StaticPopup_Show", function(which)
        local db = GetDb()
        if not (db and db.autoDelete and DELETE_DIALOGS[which] and ns.BagModuleOn()) then return end
        -- an item the vendor would still buy back for its full price is one Yes from being lost: the
        -- word is left to you, with a line in chat that says why
        if Tweaks.CursorItemRefundable() then
            Print(L["This item can still be refunded at a vendor: type the word yourself to delete it."])
            return
        end
        local dialog = StaticPopup_FindVisible(which)
        local editBox = dialog and dialog:GetEditBox()
        if editBox then
            editBox:SetText(DELETE_ITEM_CONFIRM_STRING)
            editBox:ClearFocus()
        end
    end)
end

--------------------------------------------------
-- 13b. AUTO ACCEPT AND TURN-IN QUESTS
-- Shift holds both back. Repeatable quests are never touched: accepting and turning them in by
-- themselves would spend every item they take. A choice of rewards, a gold cost and a PvP quest's
-- confirmation still wait for the player. Off in the Gamepad UI: its quest windows are Blizzard's own.
-- Both options are on the Quest Tracker page and follow its switch; Skip Gossip and Open Flight Map at
-- Once follow Quality of Life's. So this starts with either one off.
--------------------------------------------------
-- Listeners that run only while their option is on: a listener's events are registered when its option goes
-- on and dropped when it goes off (UpdateListeners runs after every settings change), so an option that is off
-- costs nothing. An event given as { event, unit } is a unit event.
Tweaks.listeners = {}
function Tweaks.ListenTo(frame, event, on)
    if type(event) == "table" then
        if on then pcall(frame.RegisterUnitEvent, frame, event[1], event[2]) else pcall(frame.UnregisterEvent, frame, event[1]) end
    elseif on then
        pcall(frame.RegisterEvent, frame, event)
    else
        pcall(frame.UnregisterEvent, frame, event)
    end
end
function Tweaks.UpdateListeners()
    local db = GetDb()
    for _, entry in ipairs(Tweaks.listeners) do
        local on = db and entry.isOn(db) and true or false
        if on ~= entry.on then
            entry.on = on
            for _, event in ipairs(entry.events) do Tweaks.ListenTo(entry.frame, event, on) end
            if on and entry.onStart then entry.onStart() end
        end
    end
end
function Tweaks.AddListener(frame, events, isOn, onStart)
    Tweaks.listeners[#Tweaks.listeners + 1] = { frame = frame, events = events, isOn = isOn, onStart = onStart, on = false }
    Tweaks.UpdateListeners()
end
-- every settings row, and the panel's refresh (the quest tracker's "!" and "?" buttons set their switch
-- without a row, then refresh the panel)
function Tweaks.WatchSettings()
    if Tweaks.settingsWatched then return end
    Tweaks.settingsWatched = true
    if ns.Settings and ns.Settings.On then ns.Settings:On("RowChanged", Tweaks.UpdateListeners) end
    if ns.SettingsPanel and ns.SettingsPanel.Refresh then hooksecurefunc(ns.SettingsPanel, "Refresh", Tweaks.UpdateListeners) end
end

local QUEST_OPTION = { autoAcceptQuests = true, autoTurnInQuests = true }
-- the switches the quest and gossip listener serves: it listens while one of them is on
function Tweaks.QuestHelpersOn(db)
    return db.autoAcceptQuests or db.autoTurnInQuests or db.skipGossip or db.taxiMap
end
-- a gossip option the game offers but you can't pick now (greyed, locked, already used) is left alone
function Tweaks.GossipOptionAvailable(option)
    return not Enum.GossipOptionStatus or option.status == Enum.GossipOptionStatus.Available
end
-- a finished quest with nothing to collect ("speak to...") may not count as complete in the NPC's list: the
-- quest log is asked too
function Tweaks.ReadyForTurnIn(questID)
    if not (questID and C_QuestLog.ReadyForTurnIn) then return false end
    local ok, ready = pcall(C_QuestLog.ReadyForTurnIn, questID)
    return ok and ready and true or false
end
-- an NPC with a coloured or "<...>" option (a story choice, a skip ahead) is left to you: a quest picked for
-- you could pass that choice by. Purple lines (Darkmoon Faire's) are plain quests.
function Tweaks.HasSpecialGossip()
    for _, option in ipairs(C_GossipInfo.GetOptions() or {}) do
        local name = option.name
        if type(name) == "string" and canaccessvalue(name) and (name:upper():find("|C", 1, true) or name:find("<", 1, true))
            and not name:upper():find("FF0008E8", 1, true) then
            return true
        end
    end
    return false
end
-- the quest data has arrived (the game knows its level): until then it can't say whether the quest repeats
function Tweaks.QuestDataReady(questID)
    if not (C_QuestLog.GetQuestDifficultyLevel and C_QuestLog.RequestLoadQuestByID) then return true end
    local ok, level = pcall(C_QuestLog.GetQuestDifficultyLevel, questID)
    return ok and level ~= nil and level ~= 0
end
-- battleground marks (worth other rewards), crafting materials (cloth, herbs, ore...), items bound to your
-- account and any currency are worth keeping: a quest that takes them is handed in by hand
Tweaks.MARKS = { [20558] = true, [20559] = true, [20560] = true }   -- Warsong Gulch, Arathi Basin, Alterac Valley
function Tweaks.TakesKeptItems()
    if GetNumQuestCurrencies and (GetNumQuestCurrencies() or 0) > 0 then return true end
    local bind = Enum.ItemBind
    local account = bind and { [bind.ToWoWAccount or 7] = true, [bind.ToBnetAccount or 8] = true,
        [bind.ToBnetAccountUntilEquipped or 9] = true } or { [7] = true, [8] = true, [9] = true }
    for i = 1, GetNumQuestItems() do
        local link = GetQuestItemLink("required", i)
        local itemID = link and canaccessvalue(link) and C_Item.GetItemInfoInstant(link)
        if itemID then
            if Tweaks.MARKS[itemID] then return true end
            if C_Item.GetItemInfo then
                local bindType, _, _, isReagent = select(14, C_Item.GetItemInfo(itemID))
                if isReagent or (bindType and account[bindType]) then return true end
            end
        end
    end
    return false
end

local function InitAutoQuests()
    if Tweaks.autoQuestsStarted then return end
    Tweaks.autoQuestsStarted = true
    -- checked on every event, so a switch to the Gamepad UI after login counts too
    local function On(key)
        local db = GetDb()
        if not db then return false end
        local owner = QUEST_OPTION[key] and ns.db.profile.objectivetracker or db
        return owner.enabled ~= false and db[key] and not IsShiftKeyDown() and not ns.IsGamepadUI()
    end
    -- what the offer itself says (repeatable, daily, weekly) counts first: the quest log answers
    -- from cached quest data, which may not know a quest it hasn't seen yet
    local function Repeatable(questID, repeatable, frequency)
        return repeatable or (frequency and frequency > 0) or C_QuestLog.IsRepeatableQuest(questID)
    end
    -- grey when either the offer or the quest log says so
    local function CanAccept(questID, repeatable, frequency, trivial)
        return questID and not trivial and not Repeatable(questID, repeatable, frequency)
            and not C_QuestLog.IsQuestTrivial(questID)
    end
    local function CanTurnIn()
        local money = GetQuestMoneyToGet()
        return not C_QuestLog.IsRepeatableQuest(GetQuestID()) and not (money and money > 0)
    end

    local TAXI_ICON = 132057   -- the flight master's gossip icon (Interface\GossipFrame\TaxiGossipIcon)
    -- Skip Gossip's icons, looked up by name once (a missing file gives nil and is left out)
    function Tweaks.IsServiceGossip(option)
        if not Tweaks.serviceIcons then
            Tweaks.serviceIcons = { [TAXI_ICON] = true }
            for _, name in ipairs({ "Banker", "Binder", "Taxi", "Trainer", "Vendor", "Tabard", "Petition", "BattleMaster" }) do
                local id = GetFileIDFromPath and GetFileIDFromPath("Interface/GossipFrame/" .. name .. "GossipIcon")
                if id then Tweaks.serviceIcons[id] = true end
            end
        end
        return Tweaks.serviceIcons[option.overrideIconID or option.icon] or false
    end
    local handlers = {}
    function handlers.GOSSIP_SHOW()
        local special = Tweaks.HasSpecialGossip()
        if not special and On("autoTurnInQuests") then
            for _, quest in ipairs(C_GossipInfo.GetActiveQuests()) do
                if (quest.isComplete or Tweaks.ReadyForTurnIn(quest.questID))
                    and not Repeatable(quest.questID, quest.repeatable, quest.frequency) then
                    C_GossipInfo.SelectActiveQuest(quest.questID)
                    return
                end
            end
        end
        if not special and On("autoAcceptQuests") then
            for _, quest in ipairs(C_GossipInfo.GetAvailableQuests()) do
                if not quest.isIgnored and CanAccept(quest.questID, quest.repeatable, quest.frequency, quest.isTrivial) then
                    C_GossipInfo.SelectAvailableQuest(quest.questID)
                    return
                end
            end
        end
        -- Skip Gossip: an NPC with nothing to say but one service (banker,
        -- vendor, trainer, innkeeper...) opens it at once, as Blizzard already does for options it marks.
        -- Not in instances (a lone option there can start an event), never twice in one talk, Shift
        -- talks normally. Only service icons count: a chat option can lead anywhere.
        if On("skipGossip") and not IsInInstance() and #C_GossipInfo.GetAvailableQuests() == 0 and #C_GossipInfo.GetActiveQuests() == 0 then
            local options = C_GossipInfo.GetOptions() or {}
            local option = #options == 1 and options[1]
            if option and option.gossipOptionID and Tweaks.IsServiceGossip(option) and Tweaks.GossipOptionAvailable(option)
                and Tweaks.gossipPicked ~= option.gossipOptionID then
                Tweaks.gossipPicked = option.gossipOptionID
                C_GossipInfo.SelectOption(option.gossipOptionID)
                return
            end
        end
        -- a flight master with nothing else to say opens the flight map at once (Shift talks normally), with
        -- Skip Gossip's guards: once per talk, an option you can pick, and never in a fight
        if On("taxiMap") and not UnitAffectingCombat("player") and #C_GossipInfo.GetAvailableQuests() == 0
            and #C_GossipInfo.GetActiveQuests() == 0 then
            for _, option in ipairs(C_GossipInfo.GetOptions() or {}) do
                if option.gossipOptionID and (option.icon == TAXI_ICON or option.overrideIconID == TAXI_ICON)
                    and Tweaks.GossipOptionAvailable(option) and Tweaks.gossipPicked ~= option.gossipOptionID then
                    Tweaks.gossipPicked = option.gossipOptionID
                    C_GossipInfo.SelectOption(option.gossipOptionID)
                    return
                end
            end
        end
    end
    -- (a new talk may pick again)
    function handlers.GOSSIP_CLOSED() Tweaks.gossipPicked = nil end
    function handlers.QUEST_GREETING()
        if On("autoTurnInQuests") then
            for i = 1, GetNumActiveQuests() do
                local _, isComplete = GetActiveTitle(i)
                local questID = GetActiveQuestID(i)
                if (isComplete or Tweaks.ReadyForTurnIn(questID)) and not C_QuestLog.IsRepeatableQuest(questID) then
                    SelectActiveQuest(i)
                    return
                end
            end
        end
        if On("autoAcceptQuests") then
            for i = 1, GetNumAvailableQuests() do
                local trivial, frequency, repeatable, _, questID = GetAvailableQuestInfo(i)
                if CanAccept(questID, repeatable, frequency, trivial) then
                    SelectAvailableQuest(i)
                    return
                end
            end
        end
    end
    -- An offer page: a daily or weekly says so itself. A quest whose data hasn't arrived can't say whether it
    -- repeats: the data is asked for, and the offer decided when it comes (QUEST_DATA_LOAD_RESULT), if its page
    -- is still open.
    local function DecideOffer(waited)
        local questID = GetQuestID()
        if QuestFlagsPVP() or not CanAccept(questID) then return end
        if (QuestIsDaily and QuestIsDaily()) or (QuestIsWeekly and QuestIsWeekly()) then return end
        if not waited and not Tweaks.QuestDataReady(questID) then
            Tweaks.questWait = questID
            C_QuestLog.RequestLoadQuestByID(questID)
            return
        end
        if QuestGetAutoAccept() then
            if not QuestIsFromAreaTrigger() then AcknowledgeAutoAcceptQuest() end
        else
            AcceptQuest()
        end
    end
    function handlers.QUEST_DETAIL(questStartItemID)
        Tweaks.questWait = nil
        if not On("autoAcceptQuests") then return end
        -- Blizzard offers these through the quest tracker's pop-up instead of this window
        if (questStartItemID and questStartItemID ~= 0) or QuestIsFromAdventureMap() then return end
        DecideOffer(false)
    end
    function handlers.QUEST_DATA_LOAD_RESULT(questID, success)
        if not questID or questID ~= Tweaks.questWait then return end
        Tweaks.questWait = nil
        local frame = _G.QuestFrame
        if success == false or (frame and not frame:IsShown()) or GetQuestID() ~= questID then return end
        if On("autoAcceptQuests") then DecideOffer(true) end
    end
    function handlers.QUEST_FINISHED() Tweaks.questWait = nil end
    function handlers.QUEST_PROGRESS()
        if On("autoTurnInQuests") and IsQuestCompletable() and CanTurnIn() and not Tweaks.TakesKeptItems() then CompleteQuest() end
    end
    function handlers.QUEST_COMPLETE()
        if not (On("autoTurnInQuests") and CanTurnIn()) then return end
        local choices = GetNumQuestChoices()
        if choices <= 1 then GetQuestReward(choices) end
    end
    -- a quest that finishes in the field (the tracker's "Complete" pop-up) opens its turn-in at once, as
    -- clicking the pop-up does
    function handlers.QUEST_AUTOCOMPLETE(questID)
        if not (questID and ShowQuestComplete and On("autoTurnInQuests")) or InCombatLockdown() then return end
        local index = C_QuestLog.GetLogIndexForQuestID and C_QuestLog.GetLogIndexForQuestID(questID)
        local info = index and C_QuestLog.GetInfo(index)
        if info and info.isAutoComplete and not Repeatable(questID, nil, info.frequency) then ShowQuestComplete(questID) end
    end

    local listener = CreateFrame("Frame")
    local events = {}
    for event in pairs(handlers) do events[#events + 1] = event end
    listener:SetScript("OnEvent", function(_, event, ...) handlers[event](...) end)
    Tweaks.questListener = listener
    Tweaks.AddListener(listener, events, Tweaks.QuestHelpersOn)
end

--------------------------------------------------
-- 14. TRAIN ALL
-- Learns every available skill as far as the gold goes; never a new profession, not at pet
-- trainers. Walked from the bottom: a purchase reindexes the entries below it.
--------------------------------------------------
local trainAll

local function TrainableSkills()
    local list, total, money = {}, 0, GetMoney()
    for i = GetNumTrainerServices(), 1, -1 do
        if select(2, GetTrainerServiceInfo(i)) == "available" then
            local cost, isProfession = GetTrainerServiceCost(i)
            cost = cost or 0
            if not isProfession and total + cost <= money then
                total = total + cost
                list[#list + 1] = i
            end
        end
    end
    return list, total
end

local function UpdateTrainAll()
    if not trainAll then return end
    local db = GetDb()
    local show = db and db.trainAll and C_Trainer.GetTrainerType() ~= Enum.TrainerType.Pet
    trainAll:SetShown(show or false)
    if show then trainAll:SetEnabled(#TrainableSkills() > 0) end
end

local function CreateTrainAll()
    local train = _G.ClassTrainerTrainButton
    if trainAll or not train then return end
    trainAll = CreateFrame("Button", nil, train:GetParent(), "MagicButtonTemplate")
    trainAll:SetText(L["Train All"])
    trainAll:SetSize(90, train:GetHeight())
    trainAll:SetPoint("RIGHT", train, "LEFT", 0, 0)
    trainAll:SetScript("OnClick", function()
        for _, index in ipairs((TrainableSkills())) do BuyTrainerService(index) end
    end)
    trainAll:SetScript("OnEnter", function(self)
        local list, total = TrainableSkills()
        ns.OwnGameTooltip(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Train All"], 1, 1, 1)
        if #list == 0 then
            GameTooltip:AddLine(L["Nothing you can afford to learn here."], nil, nil, nil, true)
        else
            local line = #list == 1 and L["Learns 1 skill for %s."]:format(GetMoneyString(total))
                or L["Learns %d skills for %s."]:format(#list, GetMoneyString(total))
            GameTooltip:AddLine(line, nil, nil, nil, true)
        end
        GameTooltip:Show()
    end)
    trainAll:SetScript("OnLeave", GameTooltip_Hide)
    hooksecurefunc("ClassTrainerFrame_Update", UpdateTrainAll)
    UpdateTrainAll()
end

local function InitTrainAll()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_TrainerUI", CreateTrainAll)
end

--------------------------------------------------
-- 15. EDIT MODE LAYOUT PER MODE
-- Switching the Gamepad UI falls back to the new mode's preset layout. FlareUI remembers the layout
-- last used in each mode (per character, by type and name) and offers it back after login. The
-- switch runs from the dialog's secure button, never in combat, and reloads: SetActiveLayout applies
-- the layout inside the call and /run is forced insecure, so without the reload every system kept
-- tainted anchors and Blizzard's bar layout was blocked in the next fight.
--------------------------------------------------
local function ModeKey()
    return ns.IsGamepadUI() and "gamepad" or "keyboard"
end

-- The active layout of Edit Mode's list (presets first, then the saved ones)
local function ActiveLayout()
    local manager = _G.EditModeManagerFrame
    local info = manager and manager.layoutInfo
    if not (info and info.layouts and info.activeLayout) then return nil end
    return info.layouts[info.activeLayout], info
end

-- Not remembered: anything after the input mode changed this session, nor the fallback a restore
-- was offered over
local sessionMode, fallbackLayout

local function SameLayout(a, b)
    return a and b and a.layoutName == b.name and a.layoutType == b.layoutType
end

local function RememberLayout()
    if sessionMode and ModeKey() ~= sessionMode then return end
    local layout = ActiveLayout()
    if not (layout and layout.layoutName) then return end
    if fallbackLayout then
        if SameLayout(layout, fallbackLayout) then return end
        fallbackLayout = nil
    end
    local charDB = ns.CharDB()
    charDB.layoutByMode = charDB.layoutByMode or {}
    charDB.layoutByMode[ModeKey()] = { name = layout.layoutName, layoutType = layout.layoutType }
end

-- Sync Blizzard UI is switching this character to the source's layout (after its reload): remember
-- that one for this mode, and not the layout still active until the reload
function Tweaks.AdoptSyncedLayout(layout)
    if not (layout and layout.layoutName) then return end
    local active = ActiveLayout()
    fallbackLayout = active and { name = active.layoutName, layoutType = active.layoutType }
    local charDB = ns.CharDB()
    charDB.layoutByMode = charDB.layoutByMode or {}
    charDB.layoutByMode[ModeKey()] = { name = layout.layoutName, layoutType = layout.layoutType }
end

-- Index of the remembered layout, when it is not the active one
local function RememberedIndex()
    local saved = ns.CharDB().layoutByMode
    saved = saved and saved[ModeKey()]
    local active, info = ActiveLayout()
    if not (saved and active) then return nil end
    if active.layoutName == saved.name and active.layoutType == saved.layoutType then return nil end
    for index, layout in ipairs(info.layouts) do
        if layout.layoutName == saved.name and layout.layoutType == saved.layoutType then return index, layout end
    end
end

ns.Dialogs["FLAREUI_RESTORE_LAYOUT"] = {
    text = L["Restore your %s Edit Mode layout?"] .. "\n\n" .. L["This reloads your interface."],
    button1 = L["Restore"],
    button2 = L["Not Now"],
    macro = function(data) return "/run C_EditMode.SetActiveLayout(" .. data.index .. ")\n/reload" end,
    -- Restore: noted, so a restore that didn't stick (the /run blocked) isn't offered again
    OnMacro = function(data)
        ns.CharDB().layoutRestoreTried = { name = data.name, layoutType = data.layoutType }
    end,
    -- Not Now: the layout in use becomes this mode's, so the question isn't asked at every login
    OnCancel = function() Tweaks.AdoptActiveLayout() end,
    hideOnEscape = true,
    uninvited = true,
    padSecure = true,
}

function Tweaks.AdoptActiveLayout()
    local layout = ActiveLayout()
    if not (layout and layout.layoutName) then return end
    fallbackLayout = nil
    local charDB = ns.CharDB()
    charDB.layoutByMode = charDB.layoutByMode or {}
    charDB.layoutByMode[ModeKey()] = { name = layout.layoutName, layoutType = layout.layoutType }
end

local function InitLayoutPerMode()
    sessionMode = ModeKey()
    local restored = false
    local events = CreateFrame("Frame")

    local function Restore()
        restored = true
        local index, layout = RememberedIndex()
        -- the last Restore of this layout reloaded without switching: keep the layout in use
        local charDB = ns.CharDB()
        local tried = charDB.layoutRestoreTried
        charDB.layoutRestoreTried = nil
        if index and tried and tried.name == layout.layoutName and tried.layoutType == layout.layoutType then
            Tweaks.AdoptActiveLayout()
            index = nil
        end
        if index then
            local active = ActiveLayout()
            fallbackLayout = active and { name = active.layoutName, layoutType = active.layoutType }
            local mode = ns.IsGamepadUI() and L["gamepad"] or L["keyboard and mouse"]
            ns.ShowDialog("FLAREUI_RESTORE_LAYOUT", mode .. " (|cffffff00" .. layout.layoutName .. "|r)",
                { index = index, name = layout.layoutName, layoutType = layout.layoutType, mode = mode })
        else
            RememberLayout()
        end
    end

    local function TryRestore()
        if InCombatLockdown() then
            events:RegisterEvent("PLAYER_REGEN_ENABLED")
            return
        end
        -- a frame later: not from inside Edit Mode's own handling of the update
        C_Timer.After(0, Restore)
    end

    events:RegisterEvent("EDIT_MODE_LAYOUTS_UPDATED")
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_ENABLED" then
            events:UnregisterEvent("PLAYER_REGEN_ENABLED")
            TryRestore()
        elseif restored then
            RememberLayout()   -- the player picked a layout (or the restore just landed)
        else
            TryRestore()
        end
    end)
    -- Edit Mode may have had its layouts before Tweaks started
    local manager = _G.EditModeManagerFrame
    if manager and manager.IsInitialized and manager:IsInitialized() then TryRestore() end
end

--------------------------------------------------
-- 16. /way MAP PINS
-- "/way 52.3 48.1" pins the current map; "/way Zone Name 52 48" looks the zone up by name.
--------------------------------------------------
local mapNameCache
-- Map names, lower case with accents folded (so "orgrimmar" finds Orgrimmar and "teldrassil" finds an
-- accented name too), read once in one walk of the map tree; on a name clash a zone wins over a
-- continent, then a dungeon, then a micro map
local function MapKey(name)
    -- Latin-1 letters in UTF-8: a capital (second byte 128-158) lowers by 32, then folds to its base letter
    local key = name:lower():gsub("\226\128\153", "'"):gsub("\195([\128-\191])", function(byte)
        local b = byte:byte()
        if b >= 128 and b <= 158 and b ~= 151 then b = b + 32 end
        if b >= 160 and b <= 165 then return "a" end
        if b == 167 then return "c" end
        if b >= 168 and b <= 171 then return "e" end
        if b >= 172 and b <= 175 then return "i" end
        if b == 177 then return "n" end
        if (b >= 178 and b <= 182) or b == 184 then return "o" end
        if b >= 185 and b <= 188 then return "u" end
        if b == 159 then return "ss" end
        return "\195" .. string.char(b)
    end)
    return key
end

local function GetMapIDByName(targetName)
    local target = MapKey(targetName:match("^%s*(.-)%s*$"))
    if target == "" then return nil end
    if not mapNameCache then
        mapNameCache = {}
        local T = Enum.UIMapType
        local RANK = { [T.Zone] = 1, [T.Continent] = 2, [T.Dungeon] = 3, [T.Micro] = 4 }
        local rankOf = {}
        local function Add(info)
            if not (info and info.name and info.mapID) then return end
            local key, rank = MapKey(info.name), RANK[info.mapType] or 9
            if not mapNameCache[key] or rank < rankOf[key] then
                mapNameCache[key], rankOf[key] = info.mapID, rank
            end
        end
        -- up to the top of the tree, then every map below it in one call
        local root = C_Map.GetFallbackWorldMapID and C_Map.GetFallbackWorldMapID()
        local rootInfo = root and C_Map.GetMapInfo(root)
        while rootInfo and rootInfo.parentMapID and rootInfo.parentMapID ~= 0 do
            local parent = C_Map.GetMapInfo(rootInfo.parentMapID)
            if not parent then break end
            rootInfo = parent
        end
        local count = 0
        if rootInfo then
            Add(rootInfo)
            for _, info in ipairs(C_Map.GetMapChildrenInfo(rootInfo.mapID, nil, true) or {}) do
                Add(info)
                count = count + 1
            end
        end
        -- a tree that didn't come back whole: every ID is read instead
        if count < 50 then
            for mapID = 1, 4000 do Add(C_Map.GetMapInfo(mapID)) end
        end
    end
    if mapNameCache[target] then return mapNameCache[target] end
    -- no exact name: part of a name ("elwynn") finds the one map that has it; two maps or more, none
    local found
    for key, mapID in pairs(mapNameCache) do
        if key:find(target, 1, true) then
            if found and found ~= mapID then return nil end
            found = mapID
        end
    end
    return found
end

-- The forms TomTom takes, as websites print them: "70.5 51.2", "70.5, 51.2", decimal
-- commas with a space between the numbers ("70,5 51,2"), a zone or "#mapID" in front, and a note after the
-- numbers (left out: Blizzard's pin has no title). Returns the zone text (nil: none) and x, y in 0-100.
function Tweaks.ParseWay(msg)
    local N = "(%d+[%.,]?%d*)"
    for _, tail in ipairs({ "$", "%s+%D.*$" }) do
        local zone, a, b = msg:match("^(.-)%s*" .. N .. "%s*[,%s]%s*" .. N .. tail)
        if zone then
            local x, y = tonumber((a:gsub(",", "."))), tonumber((b:gsub(",", ".")))
            if x and y then
                zone = zone:match("^%s*(.-)%s*$")
                return zone ~= "" and zone or nil, x, y
            end
        end
    end
end

local function HandleWay(msg)
    local db = GetDb()
    if not db or not db.way then
        ns.Print(L["/way is off in the Quality of Life settings."], true)
        return
    end

    msg = (msg or ""):match("^%s*(.-)%s*$")
    if msg == "" then
        ns.Print(L["/way usage:"])
        print("  /way 50.5 40.2  " .. L["(current zone)"])
        -- (the zone's name as this client has it: names are matched in the player's language)
        local example = C_Map.GetMapInfo(1429)
        print("  /way " .. (example and example.name or "Elwynn Forest") .. " 40 50  " .. L["(named zone)"])
        print("  /way #1429 40 50  " .. L["(map ID)"])
        return
    end

    local zonePart, xNum, yNum = Tweaks.ParseWay(msg)
    if not xNum or not yNum then
        ns.Print(L["Invalid coordinates. Try |cffffff00/way|r for usage."], true)
        return
    end

    local mapID
    if zonePart then
        if zonePart:match("^#%d+$") then
            mapID = tonumber(zonePart:sub(2))
        else
            mapID = GetMapIDByName(zonePart)
            if not mapID then ns.Print(L["Could not find a map named '%s'."]:format(zonePart), true) return end
        end
    else
        mapID = C_Map.GetBestMapForUnit("player")
    end
    if not mapID then ns.Print(L["Could not determine the current map."], true) return end
    if C_Map.CanSetUserWaypointOnMap and not C_Map.CanSetUserWaypointOnMap(mapID) then
        ns.Print(L["Map pins are not allowed on this map."], true)
        return
    end

    local x, y = xNum / 100, yNum / 100
    if x > 1 or y > 1 then ns.Print(L["Coordinates must be between 0 and 100."], true) return end

    C_Map.SetUserWaypoint(UiMapPoint.CreateFromCoordinates(mapID, x, y))
    C_SuperTrack.SetSuperTrackedUserWaypoint(true)

    local mapInfo = C_Map.GetMapInfo(mapID)
    local mapName = mapInfo and mapInfo.name or (L["Map #%d"]:format(mapID))
    ns.Print(string.format(L["Pin set for %s at %.1f, %.1f"], mapName, xNum, yNum))
end

-- ZONE LEVELS ON THE WORLD MAP (tweaks.zoneLevels, off): on a continent map, the zone under the cursor
-- gets its level range under its name, coloured by difficulty, as Blizzard's map does where the game
-- has the numbers (on Forever C_Map.GetMapLevels gives none). The ranges are the original game's, and
-- the ones known for Forever's own zones; cities and battlegrounds have none.
Tweaks.ZONE_LEVELS = {
    -- Kalimdor
    [1411] = { 1, 10 },  [1412] = { 1, 10 },  [1438] = { 1, 10 },     -- Durotar, Mulgore, Teldrassil
    [1439] = { 10, 20 }, [1413] = { 10, 25 }, [1442] = { 15, 27 },    -- Darkshore, The Barrens, Stonetalon Mountains
    [1440] = { 18, 30 }, [1441] = { 25, 35 }, [1443] = { 30, 40 },    -- Ashenvale, Thousand Needles, Desolace
    [1445] = { 35, 45 }, [1444] = { 40, 50 }, [1446] = { 40, 50 },    -- Dustwallow Marsh, Feralas, Tanaris
    [1447] = { 45, 55 }, [1448] = { 48, 55 }, [1449] = { 48, 55 },    -- Azshara, Felwood, Un'Goro Crater
    [1451] = { 55, 60 }, [1452] = { 55, 60 },                         -- Silithus, Winterspring
    -- Eastern Kingdoms
    [1429] = { 1, 10 },  [1426] = { 1, 10 },  [1420] = { 1, 10 },     -- Elwynn Forest, Dun Morogh, Tirisfal Glades
    [1436] = { 10, 20 }, [1432] = { 10, 20 }, [1421] = { 10, 20 },    -- Westfall, Loch Modan, Silverpine Forest
    [1433] = { 15, 25 }, [1431] = { 18, 30 }, [1437] = { 20, 30 },    -- Redridge Mountains, Duskwood, Wetlands
    [1424] = { 20, 30 }, [1416] = { 30, 40 }, [1417] = { 30, 40 },    -- Hillsbrad Foothills, Alterac Mountains, Arathi Highlands
    [1434] = { 30, 45 }, [1418] = { 35, 45 }, [1435] = { 35, 45 },    -- Stranglethorn Vale, Badlands, Swamp of Sorrows
    [1425] = { 40, 50 }, [1427] = { 43, 50 }, [1419] = { 45, 55 },    -- The Hinterlands, Searing Gorge, Blasted Lands
    [1428] = { 50, 58 }, [1422] = { 51, 58 }, [1423] = { 53, 60 },    -- Burning Steppes, Western / Eastern Plaguelands
    [1430] = { 55, 60 },                                              -- Deadwind Pass
    -- Forever's own zones
    [2521] = { 1, 12 }, [2665] = { 1, 12 },                           -- Zephras Isle (two map IDs)
    [2548] = { 35, 45 }, [2652] = { 35, 45 },                         -- Riverglades, Shen'dralas
    [2482] = { 60, 60 },                                              -- Mount Hyjal
}

-- "" for a zone, in the colour Blizzard's map gives it for your level, or nil
function Tweaks.ZoneLevelText(mapID)
    local ok, low, high = pcall(C_Map.GetMapLevels, mapID)
    if not (ok and low and high and low > 0 and high > 0) then
        local known = Tweaks.ZONE_LEVELS[mapID]
        if not known then return nil end
        low, high = known[1], known[2]
    end
    local level = UnitLevel("player") or 1
    local color
    if level < low then
        color = GetQuestDifficultyColor(low)
    elseif level > high then
        color = GetQuestDifficultyColor(high - 2)   -- (as Blizzard's: a zone well below you isn't yellow)
    else
        color = QuestDifficultyColors and QuestDifficultyColors.difficult
    end
    local text = low == high and ("(" .. high .. ")") or ("(" .. low .. "-" .. high .. ")")
    return color and (RGBTableToColorCode(color) .. text .. FONT_COLOR_CODE_CLOSE) or text
end

-- Quest levels (Quests section of the Quest Tracker page, both off by default):
-- Quest Levels in Quest Window puts "[12] Title" on the offer page, which doesn't say it, from the game's own level
-- for that quest (C_QuestLog.GetQuestDifficultyLevel); the log and turn-in pages already say it. Quest Levels in NPC
-- Dialogs does the same on each quest an NPC lists (gossip and the older greeting page). Run with Quality of Life off
-- too (quests left that module). Hooks only: nothing of Blizzard's is written to but the line's text.
function Tweaks.QuestLevelOn(key)
    local db = GetDb()
    return db ~= nil and db[key] == true
end
function Tweaks.InitQuestLevel()
    if Tweaks.questLevelHooked or not hooksecurefunc then return end
    Tweaks.questLevelHooked = true
    if _G.QuestInfo_Display then hooksecurefunc("QuestInfo_Display", Tweaks.ShowQuestLevel) end
    if _G.QuestFrameGreetingPanel_OnShow then hooksecurefunc("QuestFrameGreetingPanel_OnShow", Tweaks.GreetingLevels) end
    local box = _G.GossipFrame and _G.GossipFrame.GreetingPanel and _G.GossipFrame.GreetingPanel.ScrollBox
    if box and ScrollUtil and ScrollUtil.AddInitializedFrameCallback then
        ScrollUtil.AddInitializedFrameCallback(box, function(_, button, elementData) Tweaks.GossipLevel(button, elementData) end, Tweaks, true)
    end
end
-- "[12] " in front of the title inside a line's text (its colour codes stay around the title)
function Tweaks.PrefixLevel(text, title, level)
    if not (canaccessvalue(text) and canaccessvalue(title) and canaccessvalue(level)) then return nil end
    if type(text) ~= "string" or type(title) ~= "string" or title == "" or type(level) ~= "number" or level <= 0 then return nil end
    local at, stop = text:find(title, 1, true)
    if not at or text:sub(at - 5, at - 1):find("%]") then return nil end
    if title:find("^%[%d+%] ") then return nil end
    return text:sub(1, at - 1) .. "[" .. level .. "] " .. title .. text:sub(stop + 1)
end
function Tweaks.QuestIdLevel(id)
    if type(id) ~= "number" or id <= 0 or not (C_QuestLog and C_QuestLog.GetQuestDifficultyLevel) then return nil end
    local ok, level = pcall(C_QuestLog.GetQuestDifficultyLevel, id)
    return ok and level or nil
end
function Tweaks.ShowQuestLevel(template)
    if template == nil or template ~= _G.QUEST_TEMPLATE_DETAIL or not Tweaks.QuestLevelOn("questLevelWindow") then return end
    local header = _G.QuestInfoTitleHeader
    if not (header and GetQuestID) then return end
    local title = header:GetText()
    local text = Tweaks.PrefixLevel(title, title, Tweaks.QuestIdLevel(GetQuestID()))
    if text then header:SetText(text) end
end
-- a gossip quest line: its info carries the level
function Tweaks.GossipLevel(button, elementData)
    if not Tweaks.QuestLevelOn("questLevelNpc") then return end
    local info = type(elementData) == "table" and elementData.info
    if type(info) ~= "table" or not info.questID or not (button and button.GetText) then return end
    local level = info.questLevel
    if type(level) ~= "number" or level <= 0 then level = Tweaks.QuestIdLevel(info.questID) end
    local text = Tweaks.PrefixLevel(button:GetText(), info.title, level)
    if text then
        if button.SetTextAndResize then button:SetTextAndResize(text) else button:SetText(text) end
    end
end
-- the older greeting page: its lines come from a pool, numbered by the list they are in (isActive)
function Tweaks.GreetingLevels()
    if not Tweaks.QuestLevelOn("questLevelNpc") then return end
    local pool = _G.QuestFrameGreetingPanel and _G.QuestFrameGreetingPanel.titleButtonPool
    if not (pool and pool.EnumerateActive) then return end
    for button in pool:EnumerateActive() do
        local i = button:GetID()
        local id, title
        if button.isActive == 1 then
            id = GetActiveQuestID and GetActiveQuestID(i)
            title = GetActiveTitle and GetActiveTitle(i)
        else
            id = GetAvailableQuestInfo and select(5, GetAvailableQuestInfo(i))
            title = GetAvailableTitle and GetAvailableTitle(i)
        end
        local text = Tweaks.PrefixLevel(button:GetText(), title, Tweaks.QuestIdLevel(id))
        if text then button:SetText(text) end
    end
end

-- Our own line under the map's area label. While the cursor is over a named area the label writes the same
-- name every frame, so the hook keeps the last answer (name, map, player level) and does nothing more until one
-- of them changes. It finds the zone under the cursor the way the label does: the gamepad cursor in the
-- Gamepad UI. Nothing of Blizzard's is written to. Set up the first time Zone Levels is on (StartZoneLevels).
-- OpenMap replaces the map's area label with its own stitched zone levels: left alone.
Tweaks.zoneLast = {}
-- the zone under the cursor whose name the label shows, or nil
function Tweaks.ZoneAtCursor(map, name)
    local mapID = map:GetMapID()
    if not mapID then return nil end
    local x, y
    local pad = InputUtil and InputUtil.IsGamepadUIEnabled and InputUtil.IsGamepadUIEnabled()
    if pad and map.GetNormalizedGamepadCursorPosition
        and ((map.HasGamepadCursorInput and map:HasGamepadCursorInput())
            or (map.IsCanvasMouseFocusOrPinFocus and not map:IsCanvasMouseFocusOrPinFocus())) then
        x, y = map:GetNormalizedGamepadCursorPosition()
    else
        x, y = map:GetNormalizedCursorPosition()
    end
    local at = x and y and C_Map.GetMapInfoAtPosition(mapID, x, y)
    -- (a zone on the map shown, not the map itself)
    return at and at.mapID ~= mapID and at.name == name and at or nil
end
function Tweaks.InitZoneLevels()
    if C_AddOns.IsAddOnLoaded("OpenMap") then return end
    local map = _G.WorldMapFrame
    if Tweaks.zoneLevelLine or not (map and map.dataProviders) then return end
    local label
    for provider in pairs(map.dataProviders) do
        if type(provider) == "table" and provider.Label and provider.Label.Name then label = provider.Label break end
    end
    if not label then return end
    local line = label:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    line:SetPoint("TOP", label.Name, "BOTTOM", 0, -2)
    Tweaks.zoneLevelLine = line
    -- the zone the map shows: its name and range in the label's place while the label is empty
    -- (pointing at anything there writes the label, and this steps aside)
    local here = label:CreateFontString(nil, "OVERLAY", "SubZoneTextFont")
    here:SetPoint("TOP", label.Name, "TOP", 0, 0)
    Tweaks.zoneHereLine = here
    local last = Tweaks.zoneLast
    function Tweaks.UpdateZoneHere()
        wipe(last)   -- (a new map, or the map opened again: the next name is looked up afresh)
        here:SetText("")
        local db = GetDb()
        local shown = label.Name:GetText()
        if not (db and db.zoneLevels) or (shown and shown ~= "") then return end
        local mapID = map:GetMapID()
        local info = mapID and C_Map.GetMapInfo(mapID)
        if not (info and Enum.UIMapType and info.mapType == Enum.UIMapType.Zone) then return end
        local text = Tweaks.ZoneLevelText(mapID)
        if text and info.name then here:SetText(info.name .. " " .. text) end
    end
    if map.OnMapChanged then hooksecurefunc(map, "OnMapChanged", Tweaks.UpdateZoneHere) end
    map:HookScript("OnShow", Tweaks.UpdateZoneHere)   -- (the switch may have changed while it was closed)
    Tweaks.UpdateZoneHere()
    hooksecurefunc(label.Name, "SetText", function(_, name)
        local db = GetDb()
        local on = db and db.zoneLevels and true or false
        local mapID, level = map:GetMapID(), UnitLevel("player")
        if last.done and last.name == name and last.mapID == mapID and last.level == level and last.on == on then return end
        last.done, last.name, last.mapID, last.level, last.on = true, name, mapID, level, on
        line:SetText("")
        if not (name and name ~= "") then
            Tweaks.UpdateZoneHere()
            return
        end
        here:SetText("")
        if not on then return end
        local ok, info = pcall(Tweaks.ZoneAtCursor, map, name)
        local text = ok and info and Tweaks.ZoneLevelText(info.mapID)
        -- (where the game has the numbers, Blizzard's label already shows them)
        if text and not name:find("%(%d") then line:SetText(text) end
    end)
end
-- the first time Zone Levels is on, once the world map has loaded (nothing is hooked while it is never used)
function Tweaks.StartZoneLevels()
    local db = GetDb()
    if Tweaks.zoneLevelsStarted or not (db and db.zoneLevels) then return end
    Tweaks.zoneLevelsStarted = true
    if C_AddOns.IsAddOnLoaded("Blizzard_WorldMap") then Tweaks.InitZoneLevels()
    else EventUtil.ContinueOnAddOnLoaded("Blizzard_WorldMap", Tweaks.InitZoneLevels) end
end

-- TomTom keeps /way; Polestar only claims /way when its answerTomTom option is enabled (off by default)
-- or once it has registered SLASH_POLESTARWAY1. Any other addon that registered /way before us keeps it too.
function Tweaks.OtherWayCommand()
    if type(SlashCmdList) ~= "table" then return false end
    for key in pairs(SlashCmdList) do
        if key ~= "FLAREWAY" and type(key) == "string" then
            for i = 1, 9 do
                local command = _G["SLASH_" .. key .. i]
                if command == nil then break end
                if type(command) == "string" and command:lower() == "/way" then return true end
            end
        end
    end
    return false
end
function Tweaks:TomTomOwnsWay()
    if C_AddOns.IsAddOnLoaded("TomTom") then return true end
    if Tweaks.OtherWayCommand() then return true end
    if not C_AddOns.IsAddOnLoaded("Polestar") then return false end
    if _G.SLASH_POLESTARWAY1 then return true end
    local nav = type(_G.PolestarDB) == "table" and type(_G.PolestarDB.settings) == "table" and _G.PolestarDB.settings.nav
    return type(nav) == "table" and nav.answerTomTom == true
end

function Tweaks.InitWay()
    local db = GetDb()
    if db and db.way and not SLASH_FLAREWAY1 and not Tweaks:TomTomOwnsWay() then
        SLASH_FLAREWAY1 = "/way"
        SlashCmdList["FLAREWAY"] = HandleWay
    end
end

--------------------------------------------------
-- 17. MAIL, MERCHANT, ALERTS, PET FOOD, LOOT CONFIRMATIONS
--------------------------------------------------
-- Every character is noted (name, realm, faction, class) for the Mail Address Book, whether the
-- option is on or not, so the list is full the day it is switched on
local function NoteCharacter()
    local me = ns.CharDB and ns.CharDB()
    if not me then return end
    -- first name and surname: Forever's mail needs both, and UnitName gives them apart
    local name, surname = UnitName("player")
    me.mailName = (type(surname) == "string" and surname ~= "") and (name .. " " .. surname) or name
    me.realm = GetRealmName()
    me.faction = UnitFactionGroup("player")
    me.class = select(2, UnitClass("player"))
    me.mailHidden = nil   -- (taken off the address book: back once you log in on it)
end

-- Mail Address Book: a button beside Send Mail's "To:" box lists this character's recent recipients,
-- the account's contacts (friends' alts, whose full names are hard to remember) and the
-- account's other characters, all on this realm and faction
Tweaks.MAIL_RECENT = 5
-- this character's recent recipients, newest first (lastMailTo: an older save's single recipient, moved in)
function Tweaks.MailRecent(me)
    if type(me.recentMail) ~= "table" then
        me.recentMail = {}
        if type(me.lastMailTo) == "string" and me.lastMailTo ~= "" then me.recentMail[1] = me.lastMailTo end
        me.lastMailTo = nil
    end
    return me.recentMail
end
function Tweaks.MailSent(me, name)
    local recent = Tweaks.MailRecent(me)
    for i = #recent, 1, -1 do if recent[i] == name then table.remove(recent, i) end end
    table.insert(recent, 1, name)
    for i = #recent, Tweaks.MAIL_RECENT + 1, -1 do recent[i] = nil end
end
-- the account's contacts for this realm and faction: { [name] = true }
function Tweaks.MailContacts(me)
    local global = ns.db.global
    global.mailContacts = global.mailContacts or {}
    local key = tostring(me.realm) .. "|" .. tostring(me.faction)
    global.mailContacts[key] = global.mailContacts[key] or {}
    return global.mailContacts[key]
end
local function MailMenu(owner)
    local box = _G.SendMailNameEditBox
    if not box then return end
    MenuUtil.CreateContextMenu(owner, function(_, root)
        local me = ns.CharDB and ns.CharDB() or {}
        local function Pick(name) return function() box:SetText(name); box:SetCursorPosition(#name) end end
        local recent, contacts = Tweaks.MailRecent(me), Tweaks.MailContacts(me)
        if #recent > 0 then
            ns.MenuTitle(root, L["Recently Sent To"])
            for _, name in ipairs(recent) do root:CreateButton(name, Pick(name)) end
        end
        local names = {}
        for name in pairs(contacts) do names[#names + 1] = name end
        table.sort(names)
        ns.MenuTitle(root, L["Contacts"])
        if #names == 0 then ns.MenuTitle(root, L["Type a name in To: and pick Add."]) end
        for _, name in ipairs(names) do root:CreateButton(name, Pick(name)) end
        local list = {}
        for _, char in pairs(ns.db.global.characters or {}) do
            if char ~= me and char.mailName and not char.mailHidden and char.realm == me.realm and char.faction == me.faction then
                list[#list + 1] = char
            end
        end
        table.sort(list, function(a, b) return a.mailName < b.mailName end)
        ns.MenuTitle(root, L["Your Characters"])
        if #list == 0 then ns.MenuTitle(root, L["Log in on your other characters to list them."]) end
        for _, char in ipairs(list) do
            local color = char.class and C_ClassColor.GetClassColor(char.class)
            local text = color and color:WrapTextInColorCode(char.mailName) or char.mailName
            root:CreateButton(text, Pick(char.mailName))
        end
        -- the name in To: becomes a contact (not one already listed)
        local typed = box:GetText()
        typed = type(typed) == "string" and typed:gsub("^%s+", ""):gsub("%s+$", "") or ""
        local own = {}
        for _, char in ipairs(list) do own[char.mailName] = true end
        ns.MenuDivider(root)
        if typed ~= "" and not contacts[typed] and not own[typed] and typed ~= me.mailName then
            root:CreateButton(L["Add %s to Contacts"]:format(typed), function() contacts[typed] = true end)
        end
        -- a deleted character, an old recipient, a contact
        if #list == 0 and #recent == 0 and #names == 0 then return end
        local remove = root:CreateButton(L["Remove from the List"])
        local inList = {}
        for _, name in ipairs(names) do
            inList[name] = true
            remove:CreateButton(name, function() contacts[name] = nil end)
        end
        for _, char in ipairs(list) do
            inList[char.mailName] = true
            remove:CreateButton(char.mailName, function()
                char.mailHidden = true
                for i = #recent, 1, -1 do if recent[i] == char.mailName then table.remove(recent, i) end end
            end)
        end
        for _, name in ipairs(recent) do
            if not inList[name] then
                remove:CreateButton(name, function()
                    for i = #recent, 1, -1 do if recent[i] == name then table.remove(recent, i) end end
                end)
            end
        end
    end)
end

Tweaks.MailMenu = MailMenu

-- the address book's arrow, and room for it at the end of the name box's text
function Tweaks.MailButtonShown(shown)
    local button, box = Tweaks.mailButton, _G.SendMailNameEditBox
    if not (button and box) then return end
    button:SetShown(shown)
    if not Tweaks.mailInsets then Tweaks.mailInsets = { box:GetTextInsets() } end
    local l, r, t, b = unpack(Tweaks.mailInsets)
    box:SetTextInsets(l or 0, (r or 0) + (shown and 16 or 0), t or 0, b or 0)
end

local function InitMailBook()
    EventUtil.ContinueOnAddOnLoaded("Blizzard_MailFrame", function()
        local box = _G.SendMailNameEditBox
        -- not in the Gamepad UI: the controller cursor would land on it and run its menu (addon code)
        -- inside Blizzard's navigation, which hangs the client
        if not box or Tweaks.mailButton or ns.IsGamepadUI() then return end
        -- inside the name box's right end (beside it, Blizzard's Postage text grows into it once the
        -- price is longer, "1s 20c"); the box's text stops short of it
        local button = CreateFrame("Button", nil, box)
        button:SetSize(18, 18)
        button:SetPoint("RIGHT", box, "RIGHT", 0, 0)
        button:SetNormalTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Up")
        button:SetPushedTexture("Interface\\ChatFrame\\UI-ChatIcon-ScrollDown-Down")
        button:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
        button:SetScript("OnClick", MailMenu)
        button:SetScript("OnEnter", function(self)
            GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
            GameTooltip:SetText(L["Mail Address Book"])
            GameTooltip:Show()
        end)
        button:SetScript("OnLeave", GameTooltip_Hide)
        Tweaks.mailButton = button
        local db = GetDb()
        Tweaks.MailButtonShown(db and db.mailBook or false)
        -- the last recipient, once the mail has gone
        hooksecurefunc("SendMailFrame_SendMail", function() Tweaks.mailPending = box:GetText() end)
        Tweaks:RegisterEvent("MAIL_SEND_SUCCESS", function()
            local me = ns.CharDB and ns.CharDB()
            local to = Tweaks.mailPending
            if me and to and to ~= "" then Tweaks.MailSent(me, to) end
            Tweaks.mailPending = nil
        end)
    end)
end

local function ApplyMailBook()
    local db = GetDb()
    if Tweaks.mailButton then Tweaks.MailButtonShown(db and db.mailBook or false) end
end

-- Gray Out Known Items: known recipes (or any known item) greyed out at merchants
local knownMarked = {}
local function MarkKnownItems()
    local db = GetDb()
    for button in pairs(knownMarked) do
        SetItemButtonDesaturated(button, false)
        knownMarked[button] = nil
    end
    if not (db and db.merchantKnown and ns.BagModuleOn()) or not (MerchantFrame and MerchantFrame.selectedTab == 1) then return end
    local perPage = MERCHANT_ITEMS_PER_PAGE or 10
    for i = 1, perPage do
        local index = (MerchantFrame.page - 1) * perPage + i
        local button = _G["MerchantItem" .. i .. "ItemButton"]
        if button and button:IsShown() and Tweaks.MerchantItemKnown(index) then
            SetItemButtonDesaturated(button, true)
            SetItemButtonTextureVertexColor(button, 0.6, 0.6, 0.6)
            SetItemButtonNameFrameVertexColor(_G["MerchantItem" .. i], 0.5, 0.5, 0.5)
            knownMarked[button] = true
        end
    end
end

-- "Already known" per item link, while a vendor is open: emptied when the vendor closes and whenever
-- the answer can change (something learnt or collected). Item data arriving forgets only that item's answer
-- (a fresh vendor gets many of these).
Tweaks.knownCache = {}
Tweaks.KNOWN_CLEAR_EVENTS = { "SPELLS_CHANGED", "LEARNED_SPELL_IN_SKILL_LINE", "NEW_RECIPE_LEARNED",
    "NEW_MOUNT_ADDED", "NEW_PET_ADDED", "COMPANION_LEARNED", "NEW_TOY_ADDED", "TOYS_UPDATED", "GET_ITEM_INFO_RECEIVED" }
function Tweaks.MerchantItemKnown(index)
    local link = GetMerchantItemLink and GetMerchantItemLink(index)
    local known = link and Tweaks.knownCache[link]
    if known ~= nil then return known end
    local data = C_TooltipInfo.GetMerchantItem(index)
    known = false
    for _, line in ipairs(data and data.lines or {}) do
        if line.leftText == ITEM_SPELL_KNOWN then known = true break end
    end
    -- (only a full answer is kept: no tooltip yet is asked again next time)
    if link and data and data.lines then Tweaks.knownCache[link] = known end
    return known
end
function Tweaks.KnownCacheEvent(frame, event, itemID)
    if event == "GET_ITEM_INFO_RECEIVED" then
        if type(itemID) ~= "number" then return end
        for link in pairs(Tweaks.knownCache) do
            if tonumber(link:match("item:(%d+)")) == itemID then Tweaks.knownCache[link] = nil end
        end
        return
    end
    wipe(Tweaks.knownCache)
    if event == "MERCHANT_SHOW" then
        for _, name in ipairs(Tweaks.KNOWN_CLEAR_EVENTS) do pcall(frame.RegisterEvent, frame, name) end
    elseif event == "MERCHANT_CLOSED" then
        for _, name in ipairs(Tweaks.KNOWN_CLEAR_EVENTS) do pcall(frame.UnregisterEvent, frame, name) end
    end
end

-- Enhanced Vendor Purchases (tweaks.bulkBuy): Shift+click on a
-- merchant item opens Blizzard's amount box with room for many stacks, or for many of an item that
-- doesn't stack, capped by gold, stock and bag room. Stack and MAX buttons under the box fill in one
-- stack or the most you can buy. It buys one stack (or one item) at a time and waits for each to
-- reach the bags, with its progress above the merchant window; an error, the merchant closing, the
-- item moving on the list or no delivery within five seconds stops it. Items paid in other items or
-- currencies keep Blizzard's own box.
local Bulk = { queue = nil }

-- room in the bags for itemID: empty slots that take it, plus what its partial stacks still hold
function Bulk.BagRoom(itemID, stackSize)
    local family = C_Item.GetItemFamily(itemID) or 0
    local room = 0
    for bag = BACKPACK_CONTAINER, NUM_TOTAL_EQUIPPED_BAG_SLOTS do
        local free, bagFamily = C_Container.GetContainerNumFreeSlots(bag)
        if free and free > 0 and (not bagFamily or bagFamily == 0 or bit.band(bagFamily, family) ~= 0) then
            room = room + free * stackSize
        end
        for slot = 1, C_Container.GetContainerNumSlots(bag) do
            local info = C_Container.GetContainerItemInfo(bag, slot)
            if info and info.itemID == itemID and info.stackCount then
                room = room + math.max(0, stackSize - info.stackCount)
            end
        end
    end
    return room
end

-- the line above the merchant window; hides itself after a while
function Bulk.Say(text, r, g, b, hideAfter)
    local line = Bulk.progress
    if not line then
        line = MerchantFrame:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        line:SetPoint("BOTTOM", MerchantFrame, "TOP", 0, 4)
        Bulk.progress = line
    end
    if Bulk.sayTimer then Bulk.sayTimer:Cancel() Bulk.sayTimer = nil end
    line:SetText(text)
    line:SetTextColor(r or 1, g or 0.82, b or 0)
    line:Show()
    if hideAfter then Bulk.sayTimer = C_Timer.NewTimer(hideAfter, function() line:Hide() end) end
end

function Bulk.Stop(early)
    if Bulk.timer then Bulk.timer:Cancel() Bulk.timer = nil end
    local q = Bulk.queue
    Bulk.queue = nil
    Bulk.events:UnregisterAllEvents()
    if q and early and Bulk.progress then
        Bulk.Say(L["Purchase stopped: %d of %d bought."]:format(q.total - q.left - (q.pending or 0), q.total), 1, 0.3, 0.3, 5)
    end
end

-- buys the next stack, or finishes
function Bulk.Next()
    local q = Bulk.queue
    if Bulk.timer then Bulk.timer:Cancel() Bulk.timer = nil end
    if not q then return end
    q.pending = 0
    if q.left <= 0 then
        Bulk.Say(L["Bought %d of %d."]:format(q.total, q.total), 0.4, 1, 0.4, 3)
        Bulk.Stop()
        return
    end
    -- the merchant closed, or the list changed under the index
    if not (MerchantFrame and MerchantFrame:IsShown()) or GetMerchantItemID(q.index) ~= q.itemID then Bulk.Stop(true) return end
    local amount = math.min(q.left, q.perBuy)
    Bulk.Say(L["Buying %d of %d..."]:format(q.total - q.left, q.total))
    q.left, q.pending = q.left - amount, amount
    BuyMerchantItem(q.index, amount)
    -- nothing reached the bags in five seconds: stop rather than guess
    Bulk.timer = C_Timer.NewTimer(5, function() Bulk.Stop(true) end)
end

function Bulk.Start(index, total, perBuy)
    Bulk.Stop()
    Bulk.queue = { index = index, itemID = GetMerchantItemID(index), total = total, left = total, perBuy = perBuy }
    Bulk.events:RegisterEvent("BAG_UPDATE_DELAYED")
    Bulk.events:RegisterEvent("UI_ERROR_MESSAGE")
    Bulk.events:RegisterEvent("MERCHANT_CLOSED")
    Bulk.Next()
end

-- puts an amount into Blizzard's box, as its arrows would
function Bulk.SetAmount(amount)
    local split = _G.StackSplitFrame
    if not (split and split:IsShown() and split.owner == Bulk.owner) then return end
    amount = math.max(split.minSplit or 1, math.min(split.maxStack or amount, amount))
    split.split, split.typing = amount, 0
    if split.UpdateStackText then split:UpdateStackText() else split.StackSplitText:SetText(amount) end
    if split.LeftButton then split.LeftButton:SetEnabled(amount > (split.minSplit or 1)) end
    if split.RightButton then split.RightButton:SetEnabled(amount < (split.maxStack or amount)) end
end

-- Stack and MAX, under the box while it is FlareUI's
function Bulk.Buttons(split)
    if Bulk.stackButton then return end
    local function Make(text, onClick)
        local b = CreateFrame("Button", nil, split, "UIPanelButtonTemplate")
        b:SetSize(60, 22)
        b:SetText(text)
        b:SetScript("OnClick", onClick)
        b:Hide()
        return b
    end
    Bulk.stackButton = Make(L["Stack"], function() Bulk.SetAmount(Bulk.owner.stack or 1) end)
    Bulk.maxButton = Make(L["MAX"], function() Bulk.SetAmount(Bulk.owner.cap or 1) end)
    Bulk.stackButton:SetPoint("TOPRIGHT", split, "BOTTOM", -2, 2)
    Bulk.maxButton:SetPoint("TOPLEFT", split, "BOTTOM", 2, 2)
    split:HookScript("OnHide", function()
        Bulk.stackButton:Hide()
        Bulk.maxButton:Hide()
    end)
end

function Bulk.Init()
    Bulk.events = CreateFrame("Frame")
    Bulk.events:SetScript("OnEvent", function(_, event)
        if event == "BAG_UPDATE_DELAYED" then Bulk.Next() else Bulk.Stop(true) end
    end)
    -- the amount box answers this frame's SplitStack, so no Blizzard button is changed
    Bulk.owner = CreateFrame("Frame", nil, UIParent)
    Bulk.owner.SplitStack = function(owner, split)
        if split and split > 0 and owner.index then Bulk.Start(owner.index, split, owner.perBuy) end
    end
    if not MerchantItemButton_OnModifiedClick then return end
    hooksecurefunc("MerchantItemButton_OnModifiedClick", function(button)
        local db = GetDb()
        if not (db and db.bulkBuy and ns.BagModuleOn()) or ns.IsGamepadUI() then return end
        if MerchantFrame.selectedTab ~= 1 or not IsModifiedClick("SPLITSTACK") then return end
        local split = _G.StackSplitFrame
        if not split then return end
        -- Blizzard opened its box (stacking items), or opened nothing (an item that doesn't stack);
        -- a chat link or a dress-up leaves it closed for another button
        local index = button:GetID()
        local perBuy = GetMerchantItemMaxStack(index)
        local opened = split:IsShown() and split.owner == button
        if not opened and not (perBuy == 1 and not split:IsShown()) then return end
        -- items paid in other items or currencies keep Blizzard's box. Not showNonrefundablePrompt:
        -- Forever marks nearly every gold item not refundable, which turned this off for all of them
        if button.extendedCost then return end
        -- Shift+click with the chat box open puts a link in it
        if not opened and ChatEdit_GetActiveWindow and ChatEdit_GetActiveWindow() then return end
        local info = C_MerchantFrame.GetItemInfo(index)
        local itemID = GetMerchantItemID(index)
        if not (info and itemID and perBuy and perBuy > 0) or info.hasExtendedCost then return end
        local unit = math.max(1, info.stackCount or 1)
        local cap = math.huge
        if info.price and info.price > 0 then cap = math.floor(GetMoney() / (info.price / unit)) end
        if info.numAvailable and info.numAvailable >= 0 then cap = math.min(cap, info.numAvailable * unit) end
        local stackSize = C_Item.GetItemMaxStackSizeByID(itemID) or perBuy
        cap = math.min(cap, Bulk.BagRoom(itemID, stackSize))
        cap = math.floor(cap / unit) * unit
        if cap < unit then return end   -- nothing affordable or no room: Blizzard's box (or nothing) stays
        local owner = Bulk.owner
        owner.index, owner.perBuy, owner.cap = index, math.max(unit, math.floor(perBuy / unit) * unit), cap
        owner.stack = math.min(cap, math.max(unit, math.floor(stackSize / unit) * unit))
        owner:ClearAllPoints()
        owner:SetAllPoints(button)
        split:OpenStackSplitFrame(cap, owner, "BOTTOMLEFT", "TOPLEFT", unit)
        Bulk.Buttons(split)
        Bulk.stackButton:SetShown(cap > 1)
        Bulk.maxButton:SetShown(cap > 1)
    end)
end

-- Wider Vendor Window (tweaks.merchantWide, reload): 20 items a page in four columns.
-- Blizzard's page size is set before its merchant code first runs; items 13 to 20 are
-- made from Blizzard's own template; the Buyback tab gets Blizzard's narrow window back. Not in the
-- Gamepad UI (its own navigation knows Blizzard's layout).
do
    local Wide = {}
    Tweaks.WideMerchant = Wide
    local NARROW, COLUMN = 336, 165   -- Blizzard's width; one more column of items (153 + 12)
    local PER_PAGE = 20

    function Wide.On()
        local db = GetDb()
        return db and db.merchantWide and ns.BagModuleOn() and not ns.IsGamepadUI() or false
    end

    local rightBorder
    local function Layout(merchantTab)
        local frame = MerchantFrame
        if merchantTab then
            frame:SetWidth(NARROW + 2 * COLUMN)
            local item11 = _G.MerchantItem11
            item11:ClearAllPoints()
            item11:SetPoint("TOPLEFT", _G.MerchantItem2, "TOPRIGHT", 12, 0)
            for i = 11, PER_PAGE do
                local item = _G["MerchantItem" .. i]
                if i > 12 then
                    item:ClearAllPoints()
                    if i % 2 == 1 then
                        item:SetPoint("TOPLEFT", _G["MerchantItem" .. (i - 2)], "BOTTOMLEFT", 0, -8)
                    else
                        item:SetPoint("TOPLEFT", _G["MerchantItem" .. (i - 1)], "TOPRIGHT", 12, 0)
                    end
                end
                item:Show()
            end
            _G.MerchantNextPageButton:ClearAllPoints()
            _G.MerchantNextPageButton:SetPoint("CENTER", frame, "BOTTOMRIGHT", -26, 96)
            -- the bottom border art, on the right as well
            if not rightBorder then
                rightBorder = frame:CreateTexture(nil, "BACKGROUND", nil, 1)
                rightBorder:SetAtlas("UI-Merchant-BotFrame")
                rightBorder:SetSize(334, 61)
                rightBorder:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT", -1, 26)
            end
            rightBorder:Show()
        else
            frame:SetWidth(NARROW)
            local item11 = _G.MerchantItem11
            item11:ClearAllPoints()
            item11:SetPoint("TOPLEFT", _G.MerchantItem9, "BOTTOMLEFT", 0, -15)
            for i = 13, PER_PAGE do _G["MerchantItem" .. i]:Hide() end
            _G.MerchantNextPageButton:ClearAllPoints()
            _G.MerchantNextPageButton:SetPoint("CENTER", frame, "BOTTOMLEFT", 310, 96)
            if rightBorder then rightBorder:Hide() end
        end
    end

    -- the game blocks the vendor window's resize in a fight (an "action blocked" error when
    -- the window updated as a fight began): the layout waits for the fight's end; the window keeps its last one
    function Wide.Apply(merchantTab)
        if not InCombatLockdown() then Layout(merchantTab) return end
        Wide.pending = merchantTab
        if not Wide.waiter then
            Wide.waiter = CreateFrame("Frame")
            Wide.waiter:SetScript("OnEvent", function(waiter)
                waiter:UnregisterEvent("PLAYER_REGEN_ENABLED")
                local tab = Wide.pending
                Wide.pending = nil
                if tab ~= nil and MerchantFrame:IsShown() then Layout(tab) end
            end)
        end
        Wide.waiter:RegisterEvent("PLAYER_REGEN_ENABLED")
    end

    function Wide.Init()
        if not (Wide.On() and MerchantFrame and MerchantFrame_UpdateMerchantInfo and _G.MerchantItem12) then return end
        MERCHANT_ITEMS_PER_PAGE = PER_PAGE
        for i = 13, PER_PAGE do
            if not _G["MerchantItem" .. i] then CreateFrame("Frame", "MerchantItem" .. i, MerchantFrame, "MerchantItemTemplate") end
        end
        hooksecurefunc("MerchantFrame_UpdateMerchantInfo", function() Wide.Apply(true) end)
        if MerchantFrame_UpdateBuybackInfo then hooksecurefunc("MerchantFrame_UpdateBuybackInfo", function() Wide.Apply(false) end) end
    end
end

local function InitMerchantKnown()
    if MerchantFrame_UpdateMerchantInfo then hooksecurefunc("MerchantFrame_UpdateMerchantInfo", MarkKnownItems) end
    -- the Buyback tab reuses the same buttons and never clears their greying itself
    if MerchantFrame_UpdateBuybackInfo then hooksecurefunc("MerchantFrame_UpdateBuybackInfo", MarkKnownItems) end
    -- the clearing events listen only while a vendor is open
    local frame = CreateFrame("Frame")
    frame:RegisterEvent("MERCHANT_SHOW")
    frame:RegisterEvent("MERCHANT_CLOSED")
    frame:SetScript("OnEvent", Tweaks.KnownCacheEvent)
    Tweaks.knownCacheFrame = frame
end

-- Alert Sounds: flashes the game's taskbar icon and plays an alert on the Master channel, so it is
-- heard with sound effects off or the game in the background
local ALERT_EVENTS = { "READY_CHECK", "CONFIRM_SUMMON", "RESURRECT_REQUEST", "PARTY_INVITE_REQUEST", "LFG_PROPOSAL_SHOW" }
-- Blizzard already plays this sound and flashes the icon for these, on the sound effects channel
Tweaks.BLIZZARD_SOUNDS = { READY_CHECK = true, LFG_PROPOSAL_SHOW = true }
local function OnAlert(_, event, initiator)
    local db = GetDb()
    if not (db and db.alertSounds) then return end
    -- a ready check the player started themself asks nothing of them (Blizzard stays quiet too)
    if event == "READY_CHECK" and canaccessvalue(initiator) and initiator and UnitIsUnit("player", initiator) then
        return
    end
    -- heard twice, a beat apart, when Blizzard's own sound already plays
    if Tweaks.BLIZZARD_SOUNDS[event] and GetCVarBool("Sound_EnableSFX") then return end
    if FlashClientIcon then FlashClientIcon() end
    PlaySound(SOUNDKIT.READY_CHECK, "Master")
end

local function InitAlerts()
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", OnAlert)
    Tweaks.AddListener(frame, ALERT_EVENTS, function(db) return db.alertSounds end)
end

-- Pet Food in Bags: a paw on the food the hunter pet eats (C_PetInfo.CanPetEatItem)
local PAW = "Interface\\Icons\\Ability_Hunter_BeastTraining"
-- The pet's answer per item ID: it only changes with the pet (summoned, swapped, dismissed) or its level,
-- and those clear it. A "no" is kept only for an item whose data the game has loaded, so an item seen
-- before its data arrives is asked again.
Tweaks.petDiet = {}
function Tweaks.PetEats(itemID)
    local known = Tweaks.petDiet[itemID]
    if known ~= nil then return known end
    local food = C_PetInfo.CanPetEatItem(itemID) and true or false
    if food or (C_Item and C_Item.IsItemDataCachedByID and C_Item.IsItemDataCachedByID(itemID)) then
        Tweaks.petDiet[itemID] = food
    end
    return food
end
local function MarkPetFood(container)
    local db = GetDb()
    local hasPet = db and db.petFood and ns.BagModuleOn() and UnitExists("pet") and select(2, UnitClass("player")) == "HUNTER"
    -- nothing to mark, and no mark to take back
    if not hasPet and not Tweaks.petFoodMarked then return end
    -- (only a window Blizzard has sized: Bags.lua Bags.Sized)
    if ns.Bags and ns.Bags.Sized and not ns.Bags.Sized(container) then return end
    for _, button in container:EnumerateValidItems() do
        local mark = button.FlareUI_PetFood
        local itemID = hasPet and C_Container.GetContainerItemID(button:GetBagID(), button:GetID())
        local food = itemID and Tweaks.PetEats(itemID)
        if food and not mark then
            mark = button:CreateTexture(nil, "OVERLAY", nil, 2)
            mark:SetSize(14, 14)
            mark:SetPoint("TOPLEFT", 2, -2)
            mark:SetTexture(PAW)
            mark:SetTexCoord(0.08, 0.92, 0.08, 0.92)
            button.FlareUI_PetFood = mark
            Tweaks.petFoodMarked = true
        end
        if mark then mark:SetShown(food and true or false) end
    end
end

local function UpdatePetFood()
    for _, container in ipairs(Tweaks.petFoodBags or {}) do
        if container:IsShown() then MarkPetFood(container) end
    end
end

local function InitPetFood()
    Tweaks.petFoodBags = {}
    local names = { "ContainerFrameCombinedBags" }
    for i = 1, NUM_CONTAINER_FRAMES or 13 do names[#names + 1] = "ContainerFrame" .. i end
    for _, name in ipairs(names) do
        local container = _G[name]
        if type(container) == "table" and container.UpdateItems and container.EnumerateValidItems then
            hooksecurefunc(container, "UpdateItems", MarkPetFood)
            Tweaks.petFoodBags[#Tweaks.petFoodBags + 1] = container
        end
    end
    local frame = CreateFrame("Frame")
    frame:SetScript("OnEvent", function(_, event)
        wipe(Tweaks.petDiet)
        if event == "UNIT_PET" then UpdatePetFood() end
    end)
    -- a new pet or a pet level can change what it eats; only a hunter with the option on listens (answers kept
    -- from before it went off may be another pet's: they go when it comes on)
    local hunter = select(2, UnitClass("player")) == "HUNTER"
    Tweaks.AddListener(frame, { { "UNIT_PET", "player" }, { "UNIT_LEVEL", "pet" } },
        function(db) return hunter and db.petFood end, function() wipe(Tweaks.petDiet) end)
end

-- Skip Loot Confirmations: "will bind to you" when looting, and when rolling Need, Greed or Disenchant
local function InitLootConfirm()
    local frame = CreateFrame("Frame")
    -- (a Disenchant roll asks in the same dialog, with other text)
    Tweaks.AddListener(frame, { "LOOT_BIND_CONFIRM", "CONFIRM_LOOT_ROLL", "CONFIRM_DISENCHANT_ROLL" },
        function(db) return db.skipLootConfirm end)
    frame:SetScript("OnEvent", function(_, event, id, rollType)
        local db = GetDb()
        -- (the Gamepad UI: closing Blizzard's pop-up from here breaks its controller focus, so it asks)
        if ns.IsGamepadUI() or not (db and db.skipLootConfirm and ns.BagModuleOn()) then return end
        -- after Blizzard's own dialog is up, so it can be closed
        C_Timer.After(0, function()
            if event == "LOOT_BIND_CONFIRM" then
                ConfirmLootSlot(id)
                StaticPopup_Hide("LOOT_BIND")
            else
                ConfirmLootRoll(id, rollType)
                StaticPopup_Hide("CONFIRM_LOOT_ROLL")
            end
        end)
    end)
end

--------------------------------------------------
-- 17b. UI SCALE (Quality of Life > Advanced): a preset applied
-- as you log in, account-wide (db.global.uiScale; db.global.uiScaleCustom for Custom). It sets
-- useUiScale and uiscale, then UIParent's scale itself (Blizzard's slider stops at 65%). nil or
-- "blizzard" touches nothing; going back to it puts the two CVars back as they were before.
--------------------------------------------------
do
    local UIScale = {}
    Tweaks.UIScale = UIScale
    -- pixel perfect for each screen height (768 / height), and for Windows' 125% display scaling
    UIScale.PRESETS = { ["4k"] = 768 / 2160, ["1440p"] = 768 / 1440, ["1440p125"] = 768 / 1440 * 1.25,
                        ["1080p"] = 768 / 1080, ["1080p125"] = 768 / 1080 * 1.25 }
    UIScale.CUSTOM_MIN, UIScale.CUSTOM_MAX = 0.3, 2

    -- the scale the preset asks for, or nil for Blizzard's
    function UIScale.Value()
        -- (a General page option: it works with Quality of Life off too)
        local g = ns.db and ns.db.global
        if not g then return nil end
        local preset = g.uiScale
        if preset == "auto" then
            local _, height = GetPhysicalScreenSize()
            if not (height and height > 0) then return nil end
            return 768 / height
        elseif preset == "custom" then
            local value = tonumber(g.uiScaleCustom) or 1
            return math.max(UIScale.CUSTOM_MIN, math.min(UIScale.CUSTOM_MAX, value))
        end
        return UIScale.PRESETS[preset]
    end

    -- the picked scale on UIParent alone, no Blizzard setting read or written (the login moment)
    function UIScale.ParentOnly()
        local value = UIScale.Value()
        if not value or InCombatLockdown() then return end
        if math.abs(UIParent:GetScale() - value) > 0.0001 then
            UIParent:SetScale(value)
            ns.RestoreUndockedChat()
        end
    end

    function UIScale.Apply()
        local g = ns.db and ns.db.global
        if not g or InCombatLockdown() then return end
        local value = UIScale.Value()
        if value then
            if not g.uiScaleBack then
                g.uiScaleBack = { use = GetCVar("useUiScale"), scale = GetCVar("uiscale") }
            end
            if GetCVar("useUiScale") ~= "1" then SetCVar("useUiScale", "1") end
            if math.abs((tonumber(GetCVar("uiscale")) or 0) - value) > 0.0001 then
                SetCVar("uiscale", ("%.6f"):format(value))
            end
            if math.abs(UIParent:GetScale() - value) > 0.0001 then
                UIParent:SetScale(value)
                -- the undocked chat windows were put back at the old scale
                ns.RestoreUndockedChat()
            end
        elseif g.uiScaleBack then
            -- the engine scales UIParent from the two CVars again
            local back = g.uiScaleBack
            g.uiScaleBack = nil
            if back.use then SetCVar("useUiScale", back.use) end
            if back.scale then SetCVar("uiscale", back.scale) end
        end
    end

    -- KEEP OR GO BACK: a change in the settings remembers the scale before it (g.uiScalePrev, the
    -- first one until answered). After the reload a dialog asks to keep it; no answer in 15 seconds
    -- puts the old one back, as Windows does with display settings. Only a new change asks.
    UIScale.CONFIRM_SECONDS = 15
    function UIScale.Remember()
        local g = ns.db and ns.db.global
        if not g or g.uiScalePrev then return end
        g.uiScalePrev = { preset = g.uiScale or "blizzard", custom = g.uiScaleCustom }
    end
    -- the scale is set back to what it was before the change, at once (no reload)
    function UIScale.GoBack()
        local g = ns.db and ns.db.global
        local prev = g and g.uiScalePrev
        if not prev then return end
        g.uiScalePrev = nil
        g.uiScale = prev.preset ~= "blizzard" and prev.preset or nil
        g.uiScaleCustom = prev.custom
        UIScale.Apply()
    end
    -- /fui scale reset: Off, Blizzard's own scale, from chat when the settings are too small to use
    function UIScale.Reset()
        local g = ns.db and ns.db.global
        if not g then return end
        if InCombatLockdown() then ns.Print(L["Try again after the fight."]) return end
        g.uiScalePrev, g.uiScale = nil, nil
        UIScale.Apply()
        ns.Print(L["UI Scale is Off: Blizzard's own scale is back."])
    end
    ns.Dialogs.FLAREUI_KEEP_SCALE = {
        text = L["Keep this interface scale?"] .. "\n\n" .. L["Without an answer, the old scale comes back in 15 seconds."],
        button1 = L["Keep"], button2 = L["Go Back"], hideOnEscape = true, readable = true, padInput = true, uninvited = true,
        OnAccept = function() local g = ns.db and ns.db.global; if g then g.uiScalePrev = nil end end,
        OnCancel = function() UIScale.GoBack() end,
    }
    function UIScale.AskToKeep()
        local g = ns.db and ns.db.global
        local prev = g and g.uiScalePrev
        if not prev then return end
        -- nothing changed after all (picked, then picked back before the reload)
        if (prev.preset ~= "blizzard" and prev.preset or nil) == g.uiScale
            and (g.uiScale ~= "custom" or prev.custom == g.uiScaleCustom) then
            g.uiScalePrev = nil
            return
        end
        ns.ShowDialog("FLAREUI_KEEP_SCALE")
        -- (a question still waiting behind another dialog is left to be asked: never reverted unseen)
        C_Timer.After(UIScale.CONFIRM_SECONDS, function()
            if ns.DialogQueued and ns.DialogQueued("FLAREUI_KEEP_SCALE") then return end
            ns.CancelDialog("FLAREUI_KEEP_SCALE")
        end)
    end

    -- once, as you log in (a change asks for a reload)
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_LOGIN")
    events:SetScript("OnEvent", function()
        -- at login only the scale on screen; Blizzard's two scale settings are read, backed up
        -- and written once the game has loaded its own (its saved uiscale may come in after login: a backup taken
        -- now could keep the engine's default and "restore" it when UI Scale is turned off)
        UIScale.ParentOnly()
        ns.AfterSettingsLoaded(UIScale.Apply)
        -- a moment after the loading screen, so the player sees the new scale first
        C_Timer.After(1, UIScale.AskToKeep)
    end)
end

--------------------------------------------------
-- 18. PUBLIC
--------------------------------------------------
-- Live re-apply for the options that need no reload
function Tweaks:Refresh()
    if not self.initialized then
        if Tweaks.bagsStarted then Tweaks.RefreshBags() end
        return
    end
    Tweaks.UpdateListeners()
    Tweaks.StartZoneLevels()
    ApplyCamera()
    Tweaks.ApplyMapFade()
    Tweaks.ApplyKeyDown()
    if ns.Fishing then ns.Fishing:Apply() end
    if ns.AutoWand then ns.AutoWand.Apply() end
    ApplyPortraitNumbers()
    ApplyTips()
    if (GetDb() or {}).hideLootAlerts then Tweaks.ApplyLootAlerts() end
    UpdateTrainAll()
    ApplyMailBook()
    Tweaks.RefreshBags()
end

-- the Bags & Looting page's options kept here: they follow that module, with Quality of Life on or off
function Tweaks.InitBags()
    if Tweaks.bagsStarted then return end
    Tweaks.bagsStarted = true
    InitVendor()
    Tweaks.InitLoot()
    InitAutoDelete()
    InitMerchantKnown()
    Bulk.Init()
    Tweaks.WideMerchant.Init()
    InitPetFood()
    InitLootConfirm()
end
function Tweaks.RefreshBags()
    Tweaks.UpdateListeners()
    if ns.EquipmentSets then ns.EquipmentSets:Refresh() end
    if not ((GetDb() or {}).fasterLoot and ns.BagModuleOn()) then Tweaks.RevealLoot() end
    UpdatePetFood()
    -- (not on the Buyback tab: its buttons would get the vendor's numbers, and a click buy back another item)
    if MerchantFrame and MerchantFrame:IsShown() and (MerchantFrame.selectedTab or 1) == 1 and MerchantFrame_UpdateMerchantInfo then
        MerchantFrame_UpdateMerchantInfo()
    end
    -- Blizzard's merchant update above shows the button again when Sell Junk goes off
    if MerchantSellAllJunkButton and MerchantSellAllJunkButton:IsShown() then
        local db = GetDb()
        if db and db.sellJunk and ns.BagModuleOn() then MerchantSellAllJunkButton:Hide() end
    end
end

-- With the module off, Init never runs: CVars FlareUI forced go back here (Core asks before the switch)
function Tweaks:ShouldLoad()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    -- the quest options left this module for the Quest Tracker page: with Quality of Life off they did
    -- nothing, so they don't start now. Once per profile
    if tweaks and not tweaks.questsMoved then
        if tweaks.enabled == false then tweaks.autoAcceptQuests, tweaks.autoTurnInQuests = false, false end
        tweaks.questsMoved = true
    end
    -- the vendor and looting options the same way: those that spend, sell, bind or delete by themselves
    if tweaks and not tweaks.vendorMoved then
        if tweaks.enabled == false then
            for _, key in ipairs({ "autoRepair", "sellJunk", "skipLootConfirm", "autoDelete", "deleteJunkWhenFull" }) do
                tweaks[key] = false
            end
        end
        tweaks.vendorMoved = true
    end
    if tweaks and tweaks.enabled == false then
        InitAutoQuests()
        Tweaks.InitQuestLevel()
        Tweaks.WatchSettings()
        -- (the vendor and looting options moved to Bags & Looting, a module of its own)
        if ns.BagModuleOn() then Tweaks.InitBags() end
    end
    if tweaks and tweaks.enabled == false and ns.db.global then
        -- (put back once the game has loaded its own settings, or the saved value would win)
        ns.AfterSettingsLoaded(function()
            if InCombatLockdown() then return end
            local function Take(key)
                local forced = Tweaks.ForcedCVars(key)
                local value = forced[key]
                forced[key] = nil
                return value
            end
            local maxZoom, zoomSpeed, tips = Take("maxZoom"), Take("zoomSpeed"), Take("tips")
            local mapFade = Take("mapFade")
            if mapFade ~= nil then pcall(SetCVar, "mapFade", mapFade) end
            local keyDown = Take("keyDown")
            if keyDown ~= nil then pcall(SetCVar, "ActionButtonUseKeyDown", keyDown) end
            if maxZoom then pcall(SetCVar, "cameraDistanceMaxZoomFactor", Tweaks.StoredCVar(maxZoom, "cameraDistanceMaxZoomFactor")) end
            if zoomSpeed then pcall(SetCVar, "cameraZoomSpeed", Tweaks.StoredCVar(zoomSpeed, "cameraZoomSpeed")) end
            if tips then Tweaks.RestoreTips(tips) end
        end)
        -- Move Any Window and Sync Blizzard UI are General page options: they start
        -- with Quality of Life off too (with it on, Init starts them)
        if not Tweaks.accountStarted then
            Tweaks.accountStarted = true
            if tweaks.moveAnyFrame then StartMoveAnyFrame() end
            if tweaks.syncUI then InitSyncUI() end
        end
    end
    return true
end

-- Accept Resurrections: a resurrection from another player is taken at once, but never
-- while you or the one casting it is in a fight (then the choice stays yours). Blizzard's pop-up goes
-- with it as you come back (PLAYER_ALIVE). On the module table: this file is near Lua's local limit.
function Tweaks.InitAcceptRes()
    local listener = CreateFrame("Frame")
    Tweaks.AddListener(listener, { "RESURRECT_REQUEST" }, function(db) return db.acceptRes end)
    listener:SetScript("OnEvent", function(_, _, inviter)
        local db = GetDb()
        if not (db and db.acceptRes) or InCombatLockdown() then return end
        local fighting = type(inviter) == "string" and select(2, pcall(UnitAffectingCombat, inviter))
        if canaccessvalue(fighting) and fighting then return end
        AcceptResurrect()
    end)
end

-- Accept Invites (tweaks.acceptInvites: "friends,guild"): a group invite from a friend (character or Battle.net) or a
-- guild member is taken at once. Left to you: an invite that asks for a role, one that would end your queue, and one
-- while you're in a group or listed in the Group Finder. Blizzard's pop-up goes once you're in: closed earlier, it
-- declines the invite.
function Tweaks.InviteFrom(guid, db)
    if not (canaccessvalue(guid) and type(guid) == "string") then return false end
    local from = ns.Conditions.Set(db.acceptInvites or "none")
    local function Yes(fn, ...)
        local ok, value = pcall(fn, ...)
        return ok and canaccessvalue(value) and value and true or false
    end
    if from.friends and (Yes(C_FriendList.IsFriend, guid) or Yes(C_BattleNet.GetGameAccountInfoByGUID, guid)) then return true end
    return from.guild and Yes(IsGuildMember, guid) or false
end
function Tweaks.InitAcceptInvites()
    local listener = CreateFrame("Frame")
    Tweaks.AddListener(listener, { "PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE", "PARTY_INVITE_CANCEL" }, function(db)
        return (db.acceptInvites or "none") ~= "none"
    end)
    listener:SetScript("OnEvent", function(self, event, _, tank, healer, damage, _, _, _, guid)
        if event == "PARTY_INVITE_CANCEL" then self.taken = nil return end
        if event == "GROUP_ROSTER_UPDATE" then
            if self.taken and IsInGroup() then
                self.taken = nil
                if not ns.IsGamepadUI() then StaticPopup_Hide("PARTY_INVITE") end   -- (it would break the pad's focus)
            end
            return
        end
        self.taken = nil
        local db = GetDb()
        if not db or tank or healer or damage or IsInGroup() then return end
        if C_LFGList and C_LFGList.HasActiveEntryInfo and C_LFGList.HasActiveEntryInfo() then return end
        if WillAcceptInviteRemoveQueues and WillAcceptInviteRemoveQueues() then return end
        if not Tweaks.InviteFrom(guid, db) then return end
        self.taken = true
        AcceptGroup()
    end)
end

-- Accept Summons: a summon is taken 10 seconds after it comes, unless you cancel. A
-- small window says where to and counts for you: Go Now takes it at once, Cancel leaves Blizzard's own
-- pop-up to answer. Never in a fight or where you can't teleport (Blizzard greys Accept then too): it
-- waits for that to end. Answering Blizzard's pop-up, or the summon running out, closes the window and
-- ends the wait; a new summon counts its own 10 seconds.
Tweaks.SUMMON_SECONDS = 10
function Tweaks.InitAcceptSummon()
    local S = { listener = CreateFrame("Frame") }
    Tweaks.summon = S
    local function Pending() return C_SummonInfo and (C_SummonInfo.GetSummonConfirmTimeLeft() or 0) > 0 end
    local function Stop()
        S.pending = nil
        if S.ticker then S.ticker:Cancel(); S.ticker = nil end
        S.closing = true
        ns.CancelDialog("FLAREUI_ACCEPT_SUMMON")
        S.closing = nil
    end
    local function Take()
        if not (S.pending and Pending()) then Stop() return end
        -- a fight (or a place you can't leave): the ticker asks again every second until it's over
        S.wanted = true
        if UnitAffectingCombat("player") or (PlayerCanTeleport and not PlayerCanTeleport()) then
            ns.UpdateDialog("FLAREUI_ACCEPT_SUMMON", L["Taking the summon to %s as soon as you can leave."]:format(S.area))
            return
        end
        C_SummonInfo.ConfirmSummon()
        if not ns.IsGamepadUI() then StaticPopup_Hide("CONFIRM_SUMMON") end   -- (it would break the pad's focus)
        Stop()
    end
    ns.Dialogs.FLAREUI_ACCEPT_SUMMON = {
        text = "%s", button1 = L["Go Now"], button2 = CANCEL or L["Cancel"], hideOnEscape = true, readable = true, padInput = true, uninvited = true,
        OnAccept = function() Take() end,
        -- Cancel: no more counting; Blizzard's pop-up stays for you to answer
        OnCancel = function() if not S.closing then Stop() end end,
    }
    function S.Start(reason, skipsStart)
        -- two the player answers: out of the starting area (it has its own warning) and into a scenario
        local reasons = _G.Enum and _G.Enum.SummonReason
        local scenario = reasons and reasons.Scenario
        if canaccessvalue(skipsStart) and skipsStart then Stop() return end
        if scenario and canaccessvalue(reason) and reason == scenario then Stop() return end
        local db = GetDb()
        if not (db and db.acceptSummon) or not C_SummonInfo then return end
        Stop()
        S.pending, S.wanted = true, nil
        local area = C_SummonInfo.GetSummonConfirmAreaName and C_SummonInfo.GetSummonConfirmAreaName()
        if not (canaccessvalue(area) and type(area) == "string" and area ~= "") then area = L["your summoner"] end
        S.area = area
        local left = Tweaks.SUMMON_SECONDS
        ns.ShowDialog("FLAREUI_ACCEPT_SUMMON", L["Taking the summon to %s in %d s."]:format(area, left))
        S.ticker = C_Timer.NewTicker(1, function()
            -- answered on Blizzard's pop-up, or run out: nothing left to wait for
            if not Pending() then Stop() return end
            left = left - 1
            if left <= 0 or S.wanted then Take() return end
            ns.UpdateDialog("FLAREUI_ACCEPT_SUMMON", L["Taking the summon to %s in %d s."]:format(area, left))
        end)
    end
    S.listener:SetScript("OnEvent", function(_, event, reason, skipsStart)
        if event == "CANCEL_SUMMON" then Stop() return end
        S.Start(reason, skipsStart)
    end)
    -- On when a summon is already waiting (a /reload while it waits, or the option switched on): its
    -- countdown starts now, with what the game says about it
    local function Resume()
        if not Pending() or S.pending then return end
        local reason = C_SummonInfo.GetSummonReason and C_SummonInfo.GetSummonReason()
        local skipsStart = C_SummonInfo.IsSummonSkippingStartExperience and C_SummonInfo.IsSummonSkippingStartExperience()
        S.Start(reason, skipsStart)
    end
    Tweaks.AddListener(S.listener, { "CONFIRM_SUMMON", "CANCEL_SUMMON" }, function(db) return db.acceptSummon end, Resume)
end

function Tweaks:Init()
    if self.initialized then return end
    local db = GetDb()
    if not db then return end
    self.initialized = true

    KeepLFGPagesAttached()
    KeepFullScreenPinned()
    if db.moveAnyFrame then StartMoveAnyFrame() end
    if db.syncUI then InitSyncUI() end
    InitCameraLoot()
    Tweaks.InitBags()
    InitHide()
    InitAutoQuests()
    Tweaks.InitQuestLevel()
    InitTrainAll()
    InitBagTooltip()
    Tweaks.InitWay()
    Tweaks.StartZoneLevels()
    InitLayoutPerMode()
    NoteCharacter()
    InitMailBook()
    InitAlerts()
    Tweaks.InitAcceptRes()
    Tweaks.InitAcceptSummon()
    Tweaks.InitAcceptInvites()
    Tweaks.WatchSettings()
    UnclampPartyFrame()
end
