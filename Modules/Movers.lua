local _, ns = ...
local L = ns.L

--------------------------------------------------
-- MOVERS
-- Edit Mode frames "FlareUI Loot Rolls" (GroupLootContainer), "FlareUI Toasts" (AlertFrame) and
-- "FlareUI Battleground Objectives" (UIWidgetTopCenterContainerFrame), and Chat's "FlareUI Chat Toasts"
-- (the layer notice, Battle.net and voice toasts), each with a sample in Edit Mode. Hooks only: the loot rolls share a layout with protected frames, so they are re-anchored
-- after Blizzard places them.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Movers = ns.Movers or {}
local MOV = ns.Movers
ns.modules["Movers"] = MOV

--------------------------------------------------
-- 2. UPVALUES / CONSTANTS
--------------------------------------------------
local _G = _G
local ipairs, pairs = ipairs, pairs
local math_floor = math.floor
local CreateFrame = CreateFrame
local LEM = LibStub("FlareEditMode")
local LSM = LibStub("LibSharedMedia-3.0")

-- Blizzard's geometry: the first roll frame sits 16.5 above the container's bottom, the first
-- toast 20 above AlertFrame's
local ROLL_W, ROLL_H, ROLL_BOTTOM = 277, 67, 16.5
local TOAST_W, TOAST_H, TOAST_BOTTOM = 312, 89, 20
-- the battleground scores: Blizzard's container sits at TOP 0,-15 and grows down from its top
local OBJ_W, OBJ_H = 180, 36   -- the sample's size: only the scores
-- FlareUI Thick round the scores (the sample and the real ones), PAD out from what they show
local OBJ_BORDER, OBJ_EDGE, OBJ_PAD = "FlareUI Thick", 16, 6

local DEFAULTS = {
    -- loot: the Loot Roll Window's header uses this spot too
    loot  = { point = "TOP", x = 0, y = -221 },
    toast = { point = "TOP", x = 0, y = -130 },
    objectives = { point = "TOP", x = 0, y = -31 },
    -- not a screen spot: above the chat, from its top left corner (PlaceToastBox keeps y at the notices' height)
    chatToast = { point = "BOTTOMLEFT", x = 0, y = 4 },
}

local holders = {}   -- key -> holder frame

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.tweaks
end

-- FLAG CARRIER FRAMES: an old Hide Clutter option hid them through Blizzard's CVar
-- showArenaEnemyFrames (the Unit Frames page's Flag Carrier Frames covers them). A player who had it
-- on gets the CVar back once, out of combat; it is theirs again after that (quiet defaults).
function ns.ApplyFlagCarriers()
    local global = ns.db and ns.db.global
    if not (global and global.flagCarriersSet) then return end
    if InCombatLockdown() then
        local wait = CreateFrame("Frame")
        wait:RegisterEvent("PLAYER_REGEN_ENABLED")
        wait:SetScript("OnEvent", function(self) self:UnregisterAllEvents(); ns.ApplyFlagCarriers() end)
        return
    end
    global.flagCarriersSet = nil
    C_CVar.SetCVar("showArenaEnemyFrames", "1")
end
do
    local login = CreateFrame("Frame")
    login:RegisterEvent("PLAYER_LOGIN")
    -- (a Blizzard setting: once the game has loaded its own)
    login:SetScript("OnEvent", function() ns.AfterSettingsLoaded(ns.ApplyFlagCarriers) end)
end

--------------------------------------------------
-- 3. POSITION (per Edit Mode layout)
--------------------------------------------------
local function GetLayoutStore(key, layoutName) return ns.MoverStore(LEM, key, layoutName) end

-- the chat toasts' box with no spot of its own: above the chat, moving with it
local function PlaceToastBox(holder)
    local chat = _G.ChatFrame1
    local anchor = chat and chat.FlareUI_Skin or chat
    local home = DEFAULTS.chatToast
    home.y = 4 + (ns.Chat and ns.Chat.NoticeLift and ns.Chat.NoticeLift() or 0)
    holder:ClearAllPoints()
    holder:SetPoint(home.point, anchor or UIParent, anchor and "TOPLEFT" or home.point, home.x, home.y)
end

local function ApplyPosition(key, layoutName)
    local holder = holders[key]
    if not holder then return end
    local store = GetLayoutStore(key, layoutName)
    if key == "chatToast" and not (store and store.point) then return PlaceToastBox(holder) end
    local pos = (store and store.point) and store or DEFAULTS[key]
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
end

local function Mover(key)
    return function(_, layoutName, point, x, y)
        local store = GetLayoutStore(key, layoutName)
        if not store then return end
        -- Default Position: the chat toasts go back above the chat, with no spot saved
        local home = DEFAULTS[key]
        if key == "chatToast" and point == home.point and x == home.x and y == home.y then
            store.point, store.x, store.y = nil, nil, nil
            ApplyPosition(key, layoutName)
            return
        end
        store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
    end
end

local function CreateHolder(key, globalName, label, width, height)
    local holder = CreateFrame("Frame", globalName, UIParent)
    holder:SetSize(width, height)
    holder:SetClampedToScreen(true)
    -- MEDIUM (UIParent's), under Edit Mode's selection box (MEDIUM, level 1000)
    holder.preview = CreateFrame("Frame", nil, holder)
    holder.preview:SetAllPoints()
    holder.preview:Hide()
    holders[key] = holder
    -- in Edit Mode first: a placement that fails must not take the frame out of Edit Mode with it
    LEM:AddFrame(holder, Mover(key), DEFAULTS[key], label)
    if not pcall(ApplyPosition, key) then
        holder:ClearAllPoints()
        holder:SetPoint(DEFAULTS[key].point, UIParent, DEFAULTS[key].point, DEFAULTS[key].x, DEFAULTS[key].y)
    end
    -- the selection box over the sample panel
    local selection = LEM.frameSelections and LEM.frameSelections[holder]
    if selection then selection:SetFrameLevel(holder.preview:GetFrameLevel() + 10) end
    return holder
end

--------------------------------------------------
-- 4. LOOT ROLLS
-- GroupLootContainer goes back on the holder after every placement; its height stays 1 so the
-- bottom managed frames leave no room for it.
--------------------------------------------------
local placingLoot = false
local function PlaceLoot()
    local container, holder = _G.GroupLootContainer, holders.loot
    if placingLoot or not (container and holder) then return end
    placingLoot = true
    -- (an error here left the rolls at Blizzard's spot for the session)
    local ok, err = pcall(function()
        container:ClearAllPoints()
        container:SetPoint("BOTTOM", holder, "BOTTOM", 0, -ROLL_BOTTOM)
    end)
    placingLoot = false
    if not ok then ns.LogError("Movers PlaceLoot", err) end
end

-- Blizzard stacks its rolls upward, 100 apart, from the container's bottom: from a spot in the screen's upper
-- half (the default one) the fourth was above the screen's top. There they stack downward, the first one
-- staying where it was; from a spot in the lower half upward, as Blizzard's.
local ROLL_STEP = 100
local function StackLoot()
    local container, holder = _G.GroupLootContainer, holders.loot
    if not (container and holder and type(container.rollFrames) == "table") then return end
    local _, y = holder:GetCenter()
    local down = y and y * holder:GetEffectiveScale() > UIParent:GetHeight() * UIParent:GetEffectiveScale() / 2
    local step = container.reservedSize or ROLL_STEP
    for i, frame in pairs(container.rollFrames) do
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", container, "BOTTOM", 0, down and step * (1.5 - i) or step * (i - 0.5))
    end
end

local sizingLoot = false
local function FlattenLoot(container, height)
    if sizingLoot or height == 1 then return end
    sizingLoot = true
    container:SetHeight(1)
    sizingLoot = false
end

-- Blizzard's grey roll-frame edge in the frames' bronze: greyed, then tinted, so the art keeps its
-- shading. The sample's and every real roll frame's (GroupLootFrame1-4, made at load).
local function BronzeLootBorder(texture)
    if not texture then return end
    local c = ns.BORDER_COLOR
    texture:SetDesaturated(true)
    texture:SetVertexColor(c.r * 1.25, c.g * 1.25, c.b * 1.25)
end

local function BronzeLootFrames()
    for i = 1, (_G.NUM_GROUP_LOOT_FRAMES or 4) do
        local frame = _G["GroupLootFrame" .. i]
        if frame then BronzeLootBorder(frame.Border) end
    end
end

local function CreateLootPreview(holder)
    local p = holder.preview
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAllPoints()
    bg:SetTexture("Interface\\LootFrame\\LootToast")
    bg:SetTexCoord(0.28222656, 0.55273438, 0.30859375, 0.57031250)
    local border = p:CreateTexture(nil, "BORDER")
    border:SetSize(286, 76)
    border:SetPoint("CENTER")
    border:SetTexture("Interface\\LootFrame\\LootToast")
    border:SetTexCoord(0.00097656, 0.28027344, 0.43750000, 0.73437500)
    BronzeLootBorder(border)

    local icon = p:CreateTexture(nil, "ARTWORK")
    icon:SetSize(34, 34)
    icon:SetPoint("TOPLEFT", 10, -11)
    icon:SetTexture("Interface\\Icons\\INV_Sword_04")
    local ring = p:CreateTexture(nil, "OVERLAY")
    ring:SetAtlas("loottoast-itemborder-green")
    ring:SetSize(42, 42)
    ring:SetPoint("CENTER", icon, "CENTER", 0, -2)

    local name = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetSize(125, 30)
    name:SetPoint("TOPLEFT", 60, -15)
    name:SetJustifyH("LEFT")
    name:SetText(L["|cff1eff00Sample Item|r"])

    local need = p:CreateTexture(nil, "ARTWORK")
    need:SetAtlas("lootroll-toast-icon-need-up")
    need:SetSize(32, 32)
    need:SetPoint("TOPLEFT", name, "TOPRIGHT", 17, 8)
    local pass = p:CreateTexture(nil, "ARTWORK")
    pass:SetAtlas("lootroll-toast-icon-pass-up")
    pass:SetSize(32, 32)
    pass:SetPoint("LEFT", need, "RIGHT", 6, 2)
    local greed = p:CreateTexture(nil, "ARTWORK")
    greed:SetAtlas("lootroll-toast-icon-greed-up")
    greed:SetSize(32, 32)
    greed:SetPoint("TOP", need, "BOTTOM", 0, 5)

    local timer = p:CreateTexture(nil, "ARTWORK")
    timer:SetSize(190, 8)
    timer:SetPoint("BOTTOMLEFT", 3, 2)
    timer:SetColorTexture(0, 0, 0)
    local fill = p:CreateTexture(nil, "ARTWORK", nil, 1)
    fill:SetSize(120, 8)
    fill:SetPoint("LEFT", timer, "LEFT")
    fill:SetTexture("Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar")
    fill:SetVertexColor(1, 1, 0)
end

--------------------------------------------------
-- 5. TOASTS
-- AlertFrame is the base every toast stacks from. The loot rolls are part of that stack, so while
-- they show elsewhere the stack is walked again without them.
--------------------------------------------------
local function PlaceToasts()
    local base, holder = _G.AlertFrame, holders.toast
    if not (base and holder) then return end
    base:ClearAllPoints()
    base:SetPoint("BOTTOM", holder, "BOTTOM", 0, -TOAST_BOTTOM)
end

local walking = false
local function RewalkToasts(container)
    local loot = _G.GroupLootContainer
    if walking or not (loot and holders.loot and loot:IsShown()) then return end
    walking = true
    local relative = container.baseAnchorFrame
    for _, subSystem in ipairs(container.alertFrameSubSystems or {}) do
        if subSystem.anchorFrame ~= loot then
            local result = subSystem:AdjustAnchors(relative)
            if not result or not result.IsInDefaultPosition or result:IsInDefaultPosition() then
                relative = result
            end
        end
    end
    walking = false
end

local function CreateToastPreview(holder)
    local p = holder.preview
    local bg = p:CreateTexture(nil, "BACKGROUND")
    bg:SetAtlas("recipetoast-bg", true)
    bg:SetPoint("CENTER")
    local icon = p:CreateTexture(nil, "BACKGROUND", nil, -1)
    icon:SetSize(64, 64)
    icon:SetPoint("LEFT", 18, 0)
    icon:SetTexture("Interface\\Icons\\INV_Scroll_03")
    local title = p:CreateFontString(nil, "ARTWORK", "GameFontHighlight")
    title:SetPoint("TOP", 31, -15)
    title:SetText(_G.NEW_RECIPE_LEARNED_TITLE or "New Recipe Learned!")
    local name = p:CreateFontString(nil, "ARTWORK", "GameFontNormal")
    name:SetPoint("TOPLEFT", 98, -34)
    name:SetPoint("BOTTOMRIGHT", -32, 17)
    name:SetText(L["Sample Recipe"])
end

--------------------------------------------------
-- 5b. SCALE (Edit Mode): the loot rolls', the toasts' and the battleground objectives' size.
-- Blizzard's frames hang from UIParent, so each one takes the scale as it shows; the holder and its
-- sample grow with it.
--------------------------------------------------
local SCALE_FIELDS = { loot = "lootScale", toast = "toastScale", objectives = "objectivesScale",
    chatToast = "chatToastScale" }
local function Scale(key)
    local db = GetDb()
    local v = db and tonumber(db[SCALE_FIELDS[key]]) or 1
    return math.max(0.5, math.min(2, v))
end

local function ScaleHolder(key, w, h)
    local holder = holders[key]
    if not holder then return end
    local scale = Scale(key)
    holder:SetSize(w * scale, h * scale)
    holder.preview:SetScale(scale)
end

local function ScaleLootFrames()
    local scale = Scale("loot")
    for i = 1, (_G.NUM_GROUP_LOOT_FRAMES or 4) do
        local frame = _G["GroupLootFrame" .. i]
        if frame and not (InCombatLockdown() and frame:IsProtected()) then frame:SetScale(scale) end
    end
end

-- every toast as Blizzard shows it: the queued kinds as each comes out of its pool, the single ones now
local function ScaleToast(frame)
    if frame and frame.SetScale then frame:SetScale(Scale("toast")) end
end
local function ScaleToasts()
    local base = _G.AlertFrame
    for _, sub in ipairs(base and base.alertFrameSubSystems or {}) do
        if sub.alertFramePool and sub.alertFramePool.EnumerateActive then
            for frame in sub.alertFramePool:EnumerateActive() do ScaleToast(frame) end
        elseif sub.alertFrame then
            ScaleToast(sub.alertFrame)
        end
    end
end
local function HookToastScale()
    local base = _G.AlertFrame
    for _, sub in ipairs(base and base.alertFrameSubSystems or {}) do
        if sub.ShowAlert and not sub.FlareUI_Scaled then
            sub.FlareUI_Scaled = true
            hooksecurefunc(sub, "ShowAlert", function(self)
                if self.alertFramePool and self.alertFramePool.EnumerateActive then
                    for frame in self.alertFramePool:EnumerateActive() do ScaleToast(frame) end
                end
            end)
        end
    end
    ScaleToasts()
end

-- the Edit Mode dialogs' Scale
local function ScaleSetting(key, w, h, apply)
    local field = SCALE_FIELDS[key]
    return { name = L["Scale"], kind = LEM.SettingType.Slider, default = 100, minValue = 50, maxValue = 200, valueStep = 5,
        -- plain numbers, as the unit frames' Scale: "100%" runs past the dialog's edge
        get = function() return math.floor(Scale(key) * 100 + 0.5) end,
        set = function(_, value)
            local db = GetDb()
            if not db then return end
            db[field] = value ~= 100 and value / 100 or nil
            ScaleHolder(key, w, h)
            apply()
        end }
end

--------------------------------------------------
-- 6. BATTLEGROUND OBJECTIVES
-- The top-centre widget container (flag and base scores, resources, timers). A plain frame, not an
-- Edit Mode system or a managed frame: it goes back on the holder after anything places it.
--------------------------------------------------
-- EnhanceQoL Mover's own "Top Center Widgets" entry (off by default): turned on, it moves them, not us
local function EQoLMovesObjectives()
    local eqol = _G.EnhanceQoL
    local fns = type(eqol) == "table" and type(eqol.Mover) == "table" and eqol.Mover.functions
    if type(fns) ~= "table" or type(fns.IsFrameEnabled) ~= "function" then return false end
    local ok, on = pcall(fns.IsFrameEnabled, "UIWidgetTopCenterContainerFrame")
    return ok and on == true
end

-- Scale: Blizzard's container takes it (out of a fight while it's protected); the plate behind it
-- follows its corners
local function ScaleObjectives()
    local container = _G.UIWidgetTopCenterContainerFrame
    if not container or (InCombatLockdown() and container:IsProtected()) then return end
    container:SetScale(Scale("objectives"))
end

local placingObjectives = false
local function PlaceObjectives()
    local container, holder = _G.UIWidgetTopCenterContainerFrame, holders.objectives
    if placingObjectives or not (container and holder) or EQoLMovesObjectives() then return end
    if InCombatLockdown() and container:IsProtected() then return end
    placingObjectives = true
    container:ClearAllPoints()
    container:SetPoint("TOP", holder, "TOP", 0, 0)
    placingObjectives = false
end

-- The dark plate in FlareUI Thick: the sample's, and the one behind the real scores
local function ObjectivesBox(frame)
    local file = LibStub("LibSharedMedia-3.0"):Fetch("border", OBJ_BORDER)
    -- the background reaches under the border (an inset of 4 leaves a gap), fully opaque
    local inset = 2
    frame:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = file, edgeSize = ns.BorderEdgeSize(file, OBJ_EDGE),
        insets = { left = inset, right = inset, top = inset, bottom = inset } })
    frame:SetBackdropColor(0, 0, 0, 1)
    local c = ns.BORDER_COLOR
    frame:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
end

-- a faction emblem and its score, twice, each pair centred in its half, icon and text on one line
-- (the PvP currency emblems are square; the target-frame ones sit off-centre in their art)
local function CreateObjectivesPreview(holder)
    local p = holder.preview
    local box = CreateFrame("Frame", nil, p, "BackdropTemplate")
    box:SetAllPoints()
    ObjectivesBox(box)
    local ICON, GAP = 22, 5
    local function Side(icon, score, half)
        local t = box:CreateTexture(nil, "ARTWORK")
        t:SetSize(ICON, ICON)
        t:SetTexture(icon)
        local n = box:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
        n:SetText(score)
        local width = ICON + GAP + (n:GetUnboundedStringWidth() or 30)
        t:SetPoint("LEFT", box, "CENTER", half * OBJ_W / 4 - width / 2, 0)
        n:SetPoint("LEFT", t, "RIGHT", GAP, 0)
    end
    Side("Interface\\PVPFrame\\PVP-Currency-Alliance", "2 / 3", -1)
    Side("Interface\\PVPFrame\\PVP-Currency-Horde", "1 / 3", 1)
end

-- the real scores' plate: behind Blizzard's container, as large as what it shows, only while it shows
-- something (a frame of its own: the container's widgets are Blizzard's)
local objectivesBox
local function UpdateObjectivesBox()
    local container = _G.UIWidgetTopCenterContainerFrame
    if not (container and objectivesBox) then return end
    local w, h = container:GetSize()
    local showing = container:IsVisible() and (container.numWidgetsShowing or 1) > 0 and (w or 0) > 2 and (h or 0) > 2
    objectivesBox:SetShown(showing and true or false)
end

local function CreateObjectivesBox(container)
    objectivesBox = CreateFrame("Frame", "FlareUI_BattlegroundObjectivesBox", UIParent, "BackdropTemplate")
    objectivesBox:SetPoint("TOPLEFT", container, "TOPLEFT", -OBJ_PAD, OBJ_PAD)
    objectivesBox:SetPoint("BOTTOMRIGHT", container, "BOTTOMRIGHT", OBJ_PAD, -OBJ_PAD)
    ObjectivesBox(objectivesBox)
    ns.CopyStrata(objectivesBox, container)
    objectivesBox:SetFrameLevel(math.max(0, container:GetFrameLevel() - 1))
    objectivesBox:EnableMouse(false)
    container:HookScript("OnShow", UpdateObjectivesBox)
    container:HookScript("OnHide", UpdateObjectivesBox)
    container:HookScript("OnSizeChanged", UpdateObjectivesBox)
    UpdateObjectivesBox()
end

--------------------------------------------------
-- 6b. CHAT TOASTS (Chat > Notifications > Customize Blizzard Toasts)
-- The layer notice with its minimize button, the Battle.net toasts and voice chat's prompts, in one box.
-- The layer notice keeps the box's own spot, so its button stays put while it is minimized; the others
-- stack on it. They stack in Blizzard's own order: it anchors each alert to the one before, and another
-- order would anchor two of them to each other. Chat.lua calls StackToasts whenever Blizzard places one.
--------------------------------------------------
local NOTICE_W, NOTICE_H, NOTICE_BUTTON, NOTICE_GAP = 250, 50, 31, 4   -- NOTICE_BUTTON: the button and its gap
local NOTICE_FADE, NOTICE_BACK = 1.5, 30   -- a toast's fade; the notice is back for this long before the change
-- Minimize Button: the button's own corner, the notice's, and which side of the notice that is
local NOTICE_CORNERS = {
    topleft     = { "TOPRIGHT", "TOPLEFT", -5 },
    topright    = { "TOPLEFT", "TOPRIGHT", 5 },
    bottomleft  = { "BOTTOMRIGHT", "BOTTOMLEFT", -5 },
    bottomright = { "BOTTOMLEFT", "BOTTOMRIGHT", 5 },
}
local CHAT_TOASTS = { "BNToastFrame", "TimeAlertFrame", "VoiceChatPromptActivateChannel", "VoiceChatChannelActivatedNotification" }

local function ToastsGrowDown()
    local db = GetDb()
    return db and db.chatToastGrowth == "down" or false
end

-- What the box starts with: no minimize button, FlareUI Thin round a slightly see-through background
local TOAST_DEFAULTS = { button = "off", border = "FlareUI Thin", background = 75 }

-- "off" or a corner; the top left is Blizzard's
local function NoticeButton()
    local db = GetDb()
    local corner = db and db.chatToastButton
    return (corner == "off" or NOTICE_CORNERS[corner]) and corner or TOAST_DEFAULTS.button
end
local function PlaceNoticeButton(button, notice)
    local corner = NOTICE_CORNERS[NoticeButton()]
    if not corner then return end
    button:ClearAllPoints()
    button:SetPoint(corner[1], notice, corner[2], corner[3], 0)
end

local function StackOn(frame, relative, holder)
    local near, far = "BOTTOMLEFT", "TOPLEFT"
    local gap = NOTICE_GAP
    if ToastsGrowDown() then near, far, gap = far, near, -gap end
    frame:ClearAllPoints()
    if relative == holder then
        -- (a button on the left keeps its room in the box)
        local corner = NOTICE_CORNERS[NoticeButton()]
        frame:SetPoint(near, holder, near, corner and corner[3] < 0 and NOTICE_BUTTON or 0, 0)
    else
        frame:SetPoint(near, relative, far, 0, gap)
    end
end

-- one of the toasts in the box (Chat.lua leaves these out of the alerts it keeps above the chat)
function MOV.HoldsToast(frame)
    if not (frame and holders.chatToast) then return false end
    for _, name in ipairs(CHAT_TOASTS) do
        if _G[name] == frame then return true end
    end
    return false
end

-- With Minimize Button on Off the layer notice comes and goes as a toast does: it fades after the game's
-- toast time and is back for the last NOTICE_BACK seconds. Faded, not hidden: hidden, Blizzard's countdown
-- in it stops. The pointer on it keeps it up, as on a toast.
local noticeWatch
local function ShowNotice(shown)
    local notice = _G.ShardTransferImminentFrame
    noticeWatch.faded = not shown
    notice:SetAlpha(shown and 1 or 0)
    notice:EnableMouse(shown)
    MOV.StackToasts()
end
local function WatchNotice(self, elapsed)
    local notice = _G.ShardTransferImminentFrame
    if not notice:IsShown() or NoticeButton() ~= "off" or GetEvictionTimeRemaining() <= NOTICE_BACK then
        self:Hide()
        ShowNotice(true)
        return
    end
    if self.faded then return end
    local stay = tonumber(C_CVar.GetCVar("toastDuration")) or 4
    if notice:IsMouseOver() then
        self.age = math.max(0, stay - 1)   -- (a second more once it leaves, as Blizzard's)
        notice:SetAlpha(1)
        return
    end
    self.age = self.age + elapsed
    if self.age >= stay + NOTICE_FADE then
        ShowNotice(false)
    elseif self.age > stay then
        notice:SetAlpha(1 - (self.age - stay) / NOTICE_FADE)
    end
end
local function StartNoticeWatch()
    local notice = _G.ShardTransferImminentFrame
    if not (notice and noticeWatch) then return end
    noticeWatch.age = 0
    ShowNotice(true)
    noticeWatch:SetShown(notice:IsShown() and NoticeButton() == "off")
end
local function CreateNoticeWatch()
    local notice, button = _G.ShardTransferImminentFrame, _G.ShardTransferImminentMinimizeButton
    if not notice then return end
    noticeWatch = CreateFrame("Frame")
    MOV.noticeWatch = noticeWatch
    noticeWatch:Hide()
    noticeWatch:SetScript("OnUpdate", WatchNotice)
    noticeWatch:SetScript("OnEvent", StartNoticeWatch)
    noticeWatch:RegisterEvent("SHARD_TRANSFER_IMMINENT")   -- (a new change while the notice is still up)
    notice:HookScript("OnShow", StartNoticeWatch)
    if button then
        button:HookScript("OnShow", function(self) if NoticeButton() == "off" then self:Hide() end end)
    end
    StartNoticeWatch()
    if button and NoticeButton() == "off" then button:Hide() end
end
-- the option changed with a layer change under way: Off brings back a minimized notice, a corner the button
local function ApplyNoticeButton()
    local notice, button = _G.ShardTransferImminentFrame, _G.ShardTransferImminentMinimizeButton
    if not (notice and button) then return end
    if NoticeButton() ~= "off" then
        if notice:IsShown() then button:Show() end
    elseif button:IsShown() then
        button:Hide()
        notice:Show()
    end
    StartNoticeWatch()
end

-- Border and Background, in the box's Edit Mode dialog. Blizzard's own backdrop is only made see-through,
-- never replaced: another border is a frame of ours on the toast.
local TOAST_EDGES = { "TopLeftCorner", "TopRightCorner", "BottomLeftCorner", "BottomRightCorner",
    "TopEdge", "BottomEdge", "LeftEdge", "RightEdge" }
local TOAST_BLIZZARD, TOAST_EDGE, TOAST_INSET = "Blizzard Toast", 16, 2   -- 2 in: the background meets the border
local function ToastBorder()
    local db = GetDb()
    return db and db.chatToastBorder or TOAST_DEFAULTS.border
end
local function ToastBackground()
    local db = GetDb()
    return db and tonumber(db.chatToastBackground) or TOAST_DEFAULTS.background
end
-- (a toast's height comes from its text: no edge is measured from a size the game hides)
local function FitToastBorder(border)
    if canaccessvalue(border:GetWidth()) and canaccessvalue(border:GetHeight()) then border:OnBackdropSizeChanged() end
end
local function SkinToast(frame)
    local name = ToastBorder()
    local own = name ~= TOAST_BLIZZARD
    if frame.Center then frame.Center:SetAlpha(ToastBackground() / 100) end
    for _, key in ipairs(TOAST_EDGES) do
        if frame[key] then frame[key]:SetAlpha(own and 0 or 1) end
    end
    local border = frame.FlareUI_ToastBorder
    if not own or name == "None" then
        if border then border:Hide() end
        return
    end
    if not border then
        border = CreateFrame("Frame", nil, frame, "BackdropTemplate")
        border:SetPoint("TOPLEFT", TOAST_INSET, -TOAST_INSET)
        border:SetPoint("BOTTOMRIGHT", -TOAST_INSET, TOAST_INSET)
        border:SetScript("OnSizeChanged", FitToastBorder)
        frame.FlareUI_ToastBorder = border
    end
    border:SetFrameLevel(frame:GetFrameLevel())   -- (under the close button)
    -- (a border whose addon is gone: FlareUI Thick)
    local file = LSM:Fetch("border", LSM:IsValid("border", name) and name or "FlareUI Thick")
    border:SetBackdrop(ns.EdgeBackdropOf(file, ns.BorderEdgeSize(file, TOAST_EDGE)))
    local c = ns.BORDER_COLOR
    border:SetBackdropBorderColor(c.r, c.g, c.b, 1)
    border:Show()
end

local toastHooked, stackingToasts = {}, false
-- true: the box has them, nothing to place above the chat
function MOV.StackToasts()
    local holder = holders.chatToast
    if not holder then return false end
    if stackingToasts then return true end
    stackingToasts = true
    local ok, err = pcall(function()
        local scale, relative = Scale("chatToast"), holder
        local function Take(frame)
            if not toastHooked[frame] then
                toastHooked[frame] = true
                frame:HookScript("OnShow", MOV.StackToasts)
                frame:HookScript("OnHide", MOV.StackToasts)
                SkinToast(frame)
            end
            frame:SetScale(scale)
        end
        local notice, button = _G.ShardTransferImminentFrame, _G.ShardTransferImminentMinimizeButton
        if button then
            button:SetScale(scale)
            if notice then PlaceNoticeButton(button, notice) end
        end
        if notice then
            Take(notice)
            StackOn(notice, holder, holder)
            if notice:IsShown() and not (noticeWatch and noticeWatch.faded) then relative = notice end
        end
        local alerts = _G.ChatAlertFrame
        for _, system in ipairs(alerts and alerts.alertFrameSubSystems or {}) do
            local frame = system.anchorFrame
            if MOV.HoldsToast(frame) then
                Take(frame)
                if frame:IsShown() then
                    StackOn(frame, relative, holder)
                    relative = frame
                end
            end
        end
    end)
    stackingToasts = false
    if not ok then ns.LogError("Movers StackToasts", err) end
    return true
end

-- the chat moved its notices (Edit Box Position, a restyle): the box too, while it has no spot of its own
function MOV.PlaceChatToasts()
    if not holders.chatToast then return false end
    ApplyPosition("chatToast")
    return MOV.StackToasts()
end

-- the box is as large as its two samples, so either one drags it: the layer notice, as tall as its text (it
-- differs by language), and a toast
local function SizeToastBox(holder)
    if not holder.text then
        local text = holder.preview:CreateFontString(nil, "ARTWORK", "FriendsFont_Normal")
        text:SetWidth(NOTICE_W - 20)
        text:SetJustifyH("LEFT")
        text:SetTextColor(0.510, 0.773, 1)
        text:SetFormattedText(_G.SHARD_TRANSFER_COUNTDOWN_MESSAGE or "%d %s", 45, _G.SECONDS or "")
        holder.text = text
        holder.noticeHeight = math.max(NOTICE_H, math.ceil(text:GetStringHeight()) + 20)
    end
    local width = NOTICE_W + (NoticeButton() ~= "off" and NOTICE_BUTTON or 0)
    ScaleHolder("chatToast", width, holder.noticeHeight + NOTICE_GAP + NOTICE_H)
end

-- the samples: the layer notice with its button in the box, a friend's toast stacked on it
local function PlaceToastSamples(holder)
    if not holder.notice then return end
    holder.button:SetShown(NoticeButton() ~= "off")
    PlaceNoticeButton(holder.button, holder.notice)
    StackOn(holder.notice, holder.preview, holder.preview)
    StackOn(holder.friend, holder.notice, holder.preview)
end

local function CreateChatToastPreview(holder)
    local p = holder.preview
    local function Sample(height)
        local box = CreateFrame("Frame", nil, p, "BackdropTemplate")
        box:SetSize(NOTICE_W, height)
        box:SetBackdrop(_G.BACKDROP_TOAST_12_12)
        local c = ns.BORDER_COLOR
        box:SetBackdropBorderColor(c.r, c.g, c.b, 1)
        return box
    end
    local notice = Sample(holder.noticeHeight)
    holder.text:SetParent(notice)
    holder.text:SetPoint("TOPLEFT", notice, "TOPLEFT", 10, -10)
    local button = p:CreateTexture(nil, "ARTWORK")
    button:SetAtlas("RedButton-Expand")
    button:SetSize(24, 24)

    local friend = Sample(NOTICE_H)
    local icon = friend:CreateTexture(nil, "ARTWORK")
    icon:SetTexture("Interface\\FriendsFrame\\UI-Toast-ToastIcons")
    icon:SetTexCoord(0, 0.25, 0, 0.5)
    icon:SetSize(40, 40)
    icon:SetPoint("LEFT", 4, 0)
    local name = friend:CreateFontString(nil, "ARTWORK", "FriendsFont_Normal")
    name:SetPoint("LEFT", 44, 0)
    name:SetPoint("RIGHT", -20, 0)
    name:SetJustifyH("LEFT")
    name:SetText(_G.BATTLENET_FRIEND or "Battle.net")
    holder.notice, holder.friend, holder.button = notice, friend, button
    SkinToast(notice)
    SkinToast(friend)
    PlaceToastSamples(holder)
end

local function GrowthSetting(holder)
    return { name = L["Growth"], kind = LEM.SettingType.Dropdown, default = "up",
        values = { { text = L["Up"], value = "up", isRadio = true }, { text = L["Down"], value = "down", isRadio = true } },
        desc = L["Which way the toasts stack when more than one shows."],
        get = function() return ToastsGrowDown() and "down" or "up" end,
        set = function(_, value)
            local db = GetDb()
            if not db then return end
            db.chatToastGrowth = value == "down" and "down" or nil
            MOV.StackToasts()
            PlaceToastSamples(holder)
        end }
end

local function MinimizeSetting(holder)
    local values = { { text = L["Off"], value = "off", isRadio = true },
        { text = L["Top Left"], value = "topleft", isRadio = true }, { text = L["Top Right"], value = "topright", isRadio = true },
        { text = L["Bottom Left"], value = "bottomleft", isRadio = true }, { text = L["Bottom Right"], value = "bottomright", isRadio = true } }
    return { name = L["Minimize Button"], kind = LEM.SettingType.Dropdown, default = TOAST_DEFAULTS.button, values = values,
        desc = L["The layer notice's button. On Off the notice fades like a toast and comes back 30 seconds before the change."],
        get = NoticeButton,
        set = function(_, value)
            local db = GetDb()
            if not db then return end
            db.chatToastButton = value ~= TOAST_DEFAULTS.button and value or nil
            SizeToastBox(holder)
            ApplyNoticeButton()
            MOV.StackToasts()
            PlaceToastSamples(holder)
        end }
end

-- the real toasts and the two samples, after a change
local function SkinToasts(holder)
    for frame in pairs(toastHooked) do SkinToast(frame) end
    if holder.notice then
        SkinToast(holder.notice)
        SkinToast(holder.friend)
    end
end
local function ToastBorderSetting(holder)
    return { name = L["Border"], kind = LEM.SettingType.Dropdown, default = TOAST_DEFAULTS.border,
        -- None, Blizzard's own, then FlareUI's and other addons', as on the other frames
        values = function()
            local values = ns.UnitFrames.Kit.BuildBorderValues(false)()
            table.insert(values, 2, { text = L["Blizzard"], value = TOAST_BLIZZARD, isRadio = true })
            return values
        end,
        get = ToastBorder,
        set = function(_, value)
            local db = GetDb()
            if not db then return end
            db.chatToastBorder = value ~= TOAST_DEFAULTS.border and value or nil
            SkinToasts(holder)
        end }
end
local function ToastBackgroundSetting(holder)
    return { name = L["Background"], search = L["Background Opacity"], kind = LEM.SettingType.Slider, default = TOAST_DEFAULTS.background,
        minValue = 0, maxValue = 100, valueStep = 5,
        formatter = function(value) return value end,   -- plain: "100%" clips the value box
        desc = L["How dark the toasts' background is."],
        get = ToastBackground,
        set = function(_, value)
            local db = GetDb()
            if not db then return end
            db.chatToastBackground = value ~= TOAST_DEFAULTS.background and value or nil
            SkinToasts(holder)
        end }
end

--------------------------------------------------
-- 7. SETUP
--------------------------------------------------
-- Quality of Life > Convenience: Move Loot Rolls and Toasts, Move Battleground Objectives. Off with
-- Quality of Life off. The Gamepad UI shows its own loot rolls and toasts.
function MOV.Wants(part)
    -- (Chat's own switch: Quality of Life has no say in it)
    if part == "chatToasts" then
        local chat = ns.db and ns.db.profile and ns.db.profile.chat
        if not (chat and chat.enabled and chat.moveToasts) then return false end
        -- (another chat addon has the chat: FlareUI's stands down, and its notices with it)
        return not (ns.Chat and ns.Chat.GetOtherChatAddon and ns.Chat:GetOtherChatAddon())
    end
    local db = GetDb()
    if not db or db.enabled == false then return false end
    -- (once: older saves kept one switch for all three, as moveLootToasts)
    if not db.moverSplit then
        db.moverSplit = true
        if db.moveLootToasts == false then db.moveObjectives = false end
    end
    if part == "objectives" then return db.moveObjectives ~= false end
    return db.moveLootToasts ~= false
end
function MOV:ShouldLoad()
    return (MOV.Wants("lootToasts") or MOV.Wants("objectives") or MOV.Wants("chatToasts")) and not ns.IsGamepadUI() or false
end

function MOV:Init()
    if self.initialized then return end
    self.initialized = true

    -- (with the Loot Roll Window on, LootRolls.lua makes "FlareUI Loot Rolls" instead, on the same
    -- saved spot, moverLayouts[layout].loot, and scale, tweaks.lootScale)
    local loot = MOV.Wants("lootToasts") and _G.GroupLootContainer
    if loot and not (ns.LootRolls and ns.LootRolls:ShouldLoad()) then
        local holder = CreateHolder("loot", "FlareUI_LootRolls", L["FlareUI Loot Rolls"], ROLL_W, ROLL_H)
        holder.buildPreview = CreateLootPreview
        ScaleHolder("loot", ROLL_W, ROLL_H)
        ScaleLootFrames()
        LEM:AddFrameSettings(holder, ns.EditSection("Frame", { ScaleSetting("loot", ROLL_W, ROLL_H, ScaleLootFrames) }))
        hooksecurefunc(loot, "SetPoint", PlaceLoot)
        hooksecurefunc(loot, "SetHeight", FlattenLoot)
        hooksecurefunc("GroupLootContainer_Update", StackLoot)
        PlaceLoot()
        BronzeLootFrames()
    end

    local base = MOV.Wants("lootToasts") and _G.AlertFrame
    if base then
        local holder = CreateHolder("toast", "FlareUI_Toasts", L["FlareUI Toasts"], TOAST_W, TOAST_H)
        holder.buildPreview = CreateToastPreview
        ScaleHolder("toast", TOAST_W, TOAST_H)
        HookToastScale()
        LEM:AddFrameSettings(holder, ns.EditSection("Frame", { ScaleSetting("toast", TOAST_W, TOAST_H, ScaleToasts) }))
        PlaceToasts()
        hooksecurefunc(base, "UpdateAnchors", RewalkToasts)
    end

    local objectives = MOV.Wants("objectives") and _G.UIWidgetTopCenterContainerFrame
    if objectives then
        local holder = CreateHolder("objectives", "FlareUI_BattlegroundObjectives",
            L["FlareUI Battleground Objectives"], OBJ_W, OBJ_H)
        holder.buildPreview = CreateObjectivesPreview
        ScaleHolder("objectives", OBJ_W, OBJ_H)
        ScaleObjectives()
        LEM:AddFrameSettings(holder, ns.EditSection("Frame", { ScaleSetting("objectives", OBJ_W, OBJ_H, ScaleObjectives) }))
        hooksecurefunc(objectives, "SetPoint", PlaceObjectives)
        PlaceObjectives()
        CreateObjectivesBox(objectives)
        -- a placement or scale held back by combat
        local regen = CreateFrame("Frame")
        regen:RegisterEvent("PLAYER_REGEN_ENABLED")
        regen:SetScript("OnEvent", function() PlaceObjectives(); ScaleObjectives() end)
    end

    if MOV.Wants("chatToasts") then
        local holder = CreateHolder("chatToast", "FlareUI_ChatToasts", L["FlareUI Chat Toasts"], NOTICE_W, NOTICE_H)
        holder.buildPreview = CreateChatToastPreview
        SizeToastBox(holder)
        local Section, settings = ns.EditSections()
        Section("Size", { ScaleSetting("chatToast", NOTICE_W, NOTICE_H, function() SizeToastBox(holder); MOV.StackToasts() end) })
        Section("Look", { ToastBorderSetting(holder), ToastBackgroundSetting(holder) })
        Section("Behaviour", { GrowthSetting(holder), MinimizeSetting(holder) })
        LEM:AddFrameSettings(holder, settings)
        MOV.StackToasts()
        CreateNoticeWatch()
    end

    LEM:RegisterCallback("layout", function(layoutName)
        for key in pairs(holders) do ApplyPosition(key, layoutName) end
        StackLoot()
    end)
    -- each sample panel is drawn the first time Edit Mode opens (its art isn't loaded before)
    LEM:RegisterCallback("enter", function()
        for _, holder in pairs(holders) do
            if holder.buildPreview then
                local build = holder.buildPreview
                holder.buildPreview = nil
                build(holder)
            end
            holder.preview:Show()
        end
    end)
    LEM:RegisterCallback("exit", function()
        for _, holder in pairs(holders) do holder.preview:Hide() end
        StackLoot()   -- (moved past the screen's middle with rolls open)
    end)
end
