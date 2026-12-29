local _, ns = ...
local L = ns.L

--------------------------------------------------
-- CHAT
-- Blizzard's chat windows in FlareUI's look: a skin per window with tabs and header buttons,
-- rewritten lines, copyable links, hover tooltips, saved history, pop-out windows, fading and the
-- damage meter as a tab.
--------------------------------------------------

--------------------------------------------------
-- 1. MODULE REGISTRATION
--------------------------------------------------
ns.Chat = ns.Chat or {}
local Chat = ns.Chat
ns.modules["Chat"] = Chat

LibStub("AceEvent-3.0"):Embed(Chat)
LibStub("AceTimer-3.0"):Embed(Chat)
LibStub("AceHook-3.0"):Embed(Chat)

-- The header's own frames (the tab bar, the header buttons, the drag marker) over the window: the
-- chat's strata, high up in it, and the meter's strata while the Meter tab raises it (DamageMeter.lua
-- ApplyChatTabStrata calls Chat.ApplyHeaderStrata). Never DIALOG: that is over every quest, merchant and
-- crafting window (MEDIUM), so those windows' buttons under the chat would take no clicks.
Chat.headerFrames = setmetatable({}, { __mode = "k" })   -- frame -> its level
function Chat.HeaderStrata()
    local meter = _G.DamageMeter
    local raised = meter and meter.FlareUI_ChatStrata
    if raised and raised ~= "BACKGROUND" then return raised end
    local chat = _G.ChatFrame1
    local strata = chat and chat:GetFrameStrata()
    return (canaccessvalue(strata) and strata) or "LOW"
end
function Chat.SetHeaderStrata(frame, level)
    Chat.headerFrames[frame] = level
    frame:SetFrameStrata(Chat.HeaderStrata())
    frame:SetFrameLevel(level)
end
function Chat.ApplyHeaderStrata()
    local strata = Chat.HeaderStrata()
    for frame, level in pairs(Chat.headerFrames) do
        if not frame:IsForbidden() and frame:GetFrameStrata() ~= strata then
            frame:SetFrameStrata(strata)
            frame:SetFrameLevel(level)
        end
    end
    -- the tabs' secure click boxes follow (out of a fight; PLAYER_REGEN_ENABLED syncs them after one)
    if Chat.SyncTabHits then Chat.SyncTabHits() end
end

--------------------------------------------------
-- 2. UPVALUES
--------------------------------------------------
local _G = _G
local pairs, ipairs, select = pairs, ipairs, select
local pcall = pcall
local string_format = string.format
local string_gsub = string.gsub
local math_max = math.max
local math_min = math.min
local math_abs = math.abs
local tonumber = tonumber
local InCombatLockdown = InCombatLockdown
local C_Timer = C_Timer
local C_CVar = C_CVar
local GetPlayerInfoByGUID = GetPlayerInfoByGUID
local C_ClassColor = C_ClassColor
local BetterDate = TimeUtil.BetterDate
local canaccessallvalues = canaccessallvalues
local LSM = LibStub("LibSharedMedia-3.0")
local MenuUtil = MenuUtil
local FCF_DockUpdate = FCF_DockUpdate
local PanelTemplates_TabResize = PanelTemplates_TabResize

--------------------------------------------------
-- 3. CONSTANTS & ASSETS
--------------------------------------------------
local NUM_CHAT_WINDOWS = Constants.ChatFrameConstants.MaxChatWindows
local NPC_COLOR = "|cffFFB033"
local TIMESTAMP_COLOR = "|cff00B2FF"

-- Fixed look
local DEFAULT_BORDER = "FlareUI Frames"
local TEXT_PADDING   = 10   -- between the window's text and its skin's edge
local HEADER_HEIGHT  = 24   -- the tab row above the text
-- the Combat Log's filter bar, between the tab row's separator and the text
local COMBAT_BAR_HEIGHT   = 24
local COMBAT_BAR_TEXT_GAP = 3    -- between the bar and the text
local COMBAT_BAR_TOP_GAP  = -3   -- from the top of the other tabs' text down to the bar (negative: above it)
local COMBAT_BAR_SPACE    = COMBAT_BAR_HEIGHT + COMBAT_BAR_TEXT_GAP + COMBAT_BAR_TOP_GAP
local COMBAT_BAR_INSET    = 5    -- past the text on each side, in line with the separator
local BORDER_SIZE    = 16
local BORDER_INSET   = 3
local TAB_TEXT_Y     = -3
local TAB_ACTIVE_COLOR   = { r = 0.80, g = 0.60, b = 0.34, a = 1 }   -- #CC9957
local TAB_INACTIVE_COLOR = { r = 0.56, g = 0.51, b = 0.46, a = 1 }   -- #8F8275
local HEADER_ICON_COLOR  = { r = 0.61, g = 0.48, b = 0.29, a = 1 }   -- #9C7A4A
local HEADER_ICON_Y      = -14
local HEADER_ICON_SCALE  = 0.6
local SEPARATOR = "Interface\\Common\\UI-TooltipDivider-Transparent"

local ICON_MUTE   = "Interface\\AddOns\\FlareUI\\Media\\Icons\\Volume-Speaker-Mute.tga"
local ICON_LOW    = "Interface\\AddOns\\FlareUI\\Media\\Icons\\Volume-Speaker-Low.tga"
local ICON_MEDIUM = "Interface\\AddOns\\FlareUI\\Media\\Icons\\Volume-Speaker-Medium.tga"
local ICON_HIGH   = "Interface\\AddOns\\FlareUI\\Media\\Icons\\Volume-Speaker-High.tga"

local ICON_CHANNELS = "Interface\\AddOns\\FlareUI\\Media\\Icons\\ChatChannels.tga"
local ICON_MENU     = "Interface\\AddOns\\FlareUI\\Media\\Icons\\ChatOptions.tga"
local ICON_SOCIAL   = "Interface\\AddOns\\FlareUI\\Media\\Icons\\ChatSocial.tga"
Chat.ICON_COPY      = "Interface\\AddOns\\FlareUI\\Media\\Icons\\ChatCopy.tga"

--------------------------------------------------
-- 4. HELPERS
--------------------------------------------------

-- Chat addons that replace Blizzard's chat windows: while one is loaded FlareUI's chat steps back
-- (ShouldLoad), and every check below reads as off. Known once at login. The list: Compat.lua, part "chat"
-- (Chattynator; ElvUI while its chat is on)
function Chat:GetOtherChatAddon()
    if self.otherAddon == nil then
        self.otherAddon = ns.Compat and ns.Compat.Owner("chat") or false
    end
    return self.otherAddon or nil
end

-- Chat addons that change Blizzard's own chat windows, as FlareUI does: both run, so the settings page
-- says so, and the chat once for each addon
local CLASHING_CHAT_ADDONS = { "Prat-3.0", "BasicChatMods", "alaChat", "Chatter", "DejaChat", "ls_Glass", "XanChat", "MinimalistChat" }
function Chat:GetClashingChatAddon()
    for _, name in ipairs(CLASHING_CHAT_ADDONS) do
        if C_AddOns.IsAddOnLoaded(name) then return C_AddOns.GetAddOnMetadata(name, "Title") or name, name end
    end
end
function Chat:WarnOfClash()
    local title, name = Chat:GetClashingChatAddon()
    local global = ns.db and ns.db.global
    if not (name and global) then return end
    global.chatClashSaid = global.chatClashSaid or {}
    if global.chatClashSaid[name] then return end
    global.chatClashSaid[name] = true
    ns.Print(L["%s changes the chat too, so it can look doubled or broken. Use only one of the two."]:format(title))
end

local function GetDb()
    if not ns.db or not ns.db.profile or not ns.db.profile.chat then
        return nil
    end
    if Chat.otherAddon then return nil end
    return ns.db.profile.chat
end

-- The border picked in the options, or the default when LibSharedMedia does not know it
local function GetBorderFile(db)
    -- Frame Style FlareUI: FlareUI Thick, as the quest tracker's (its Border choice hides)
    local name = db and (db.frameStyle == "flareui" and "FlareUI Thick" or db.borderTexture)
    if name == "None" then return nil end   -- Frame Border: None
    if not (name and LSM:IsValid("border", name)) then name = DEFAULT_BORDER end
    return LSM:Fetch("border", name)
end

-- A window popped out of the dock (see POP-OUT WINDOWS)
local function IsPopped(chatFrame)
    local dock = _G.GeneralDockManager
    return chatFrame ~= nil and dock ~= nil and chatFrame ~= dock.primary and not chatFrame.isDocked
end

-- Every chat window, whisper windows (ChatFrame11 and up) included: for _, cf in Windows() do
local function NextWindow(names, i)
    i = i + 1
    local name = names[i]
    if name then return i, _G[name] end
end

local function Windows()
    return NextWindow, CHAT_FRAMES or {}, 0
end

-- BetterDate for one format, kept for the last two seconds: every chat line formats a timestamp
local stampCache = {}
local function CachedDate(fmt, t)
    local c = stampCache
    if c.fmt == fmt then
        if c.t1 == t then return c.s1 end
        if c.t2 == t then return c.s2 end
    else
        c.fmt, c.t1, c.t2 = fmt, nil, nil
    end
    local s = BetterDate(fmt, t)
    c.t2, c.s2 = c.t1, c.s1
    c.t1, c.s1 = t, s
    return s
end

-- Blizzard's timestamp setting, read once and again only when it changes (not on every line)
local stampFormats = {}
local function StampFormats()
    if not stampFormats.read then
        stampFormats.read = true
        stampFormats.blizzard = ChatFrameUtil.GetTimestampFormat and ChatFrameUtil.GetTimestampFormat()
        stampFormats.cvar = C_CVar.GetCVar("showTimestamps")
        if not stampFormats.watched and CVarCallbackRegistry and CVarCallbackRegistry.RegisterCallback then
            stampFormats.watched = true
            pcall(CVarCallbackRegistry.RegisterCallback, CVarCallbackRegistry, "showTimestamps", function()
                stampFormats.read = nil
            end, stampFormats)
        end
    end
    return stampFormats.blizzard, stampFormats.cvar
end

-- Better Timestamps: Blizzard's timestamp in FlareUI's colour, or one added where it has none
local function GetTimestamp(at)
    local _, format = StampFormats()
    if not format or format == "none" then format = "%H:%M" end

    -- Blizzard's formats end in a space, which belongs outside the brackets
    local timeStr = string_gsub(CachedDate(format, at or time()), "%s+$", "")
    return string_format("%s<%s>|r ", TIMESTAMP_COLOR, timeStr)
end

local function GetFontData(fontDB)
    local face  = fontDB and fontDB.face or "Friz Quadrata TT"
    local size  = fontDB and fontDB.size or 14
    local flags = fontDB and fontDB.flags or "OUTLINE"
    if flags == "NONE" then flags = "" end
    if ns.OutlineFlags then flags = ns.OutlineFlags(flags) end   -- (the message windows take it straight)
    local path = ns.GetFontPath(face)
    return path, size, flags
end

local function StripBlizzardChatBackground(chatFrame)
    if not chatFrame or chatFrame:IsForbidden() then return end
    local name = chatFrame:GetName()
    if name then
        local bg = _G[name .. "Background"]
        if bg then if bg.Hide then bg:Hide() end; if bg.SetTexture then bg:SetTexture(nil) end; if bg.SetAlpha then bg:SetAlpha(0) end end
        local pieces = { "TopLeftTexture", "TopRightTexture", "BottomLeftTexture", "BottomRightTexture", "TopTexture", "BottomTexture", "LeftTexture", "RightTexture" }
        for _, piece in ipairs(pieces) do
            local tex = _G[name .. piece]
            if tex then if tex.SetTexture then tex:SetTexture(nil) end; if tex.Hide then tex:Hide() end end
        end
    end
    if chatFrame.SetBackdrop then chatFrame:SetBackdrop(nil) end
    if chatFrame.ScrollBar and chatFrame.ScrollBar.Background then
        chatFrame.ScrollBar.Background:SetAlpha(0); chatFrame.ScrollBar.Background:Hide()
    end
end

local function KillScrollBar(chatFrame)
    if not chatFrame or chatFrame:IsForbidden() then return end
    local sb = chatFrame.ScrollBar
    if not sb then return end
    sb:Hide()
    sb:UnregisterAllEvents()
    sb:EnableMouse(false)
    -- (hooked, not replaced: Blizzard's own OnShow stays)
    Chat.HideOnShow(sb)
end
-- a Blizzard frame FlareUI keeps hidden: hides again whenever shown, once hooked per frame
function Chat.HideOnShow(frame)
    if frame.FlareUI_HideOnShow then return end
    frame.FlareUI_HideOnShow = true
    frame:HookScript("OnShow", frame.Hide)
end

local function HideButtonFrame(chatFrame)
    if not chatFrame or chatFrame:IsForbidden() then return end

    -- the ButtonFrame holds the minimize / close buttons of docked frames
    if chatFrame.buttonFrame then
        chatFrame.buttonFrame:Hide()
        chatFrame.buttonFrame:SetAlpha(0)
        if chatFrame.buttonFrame.HookScript then Chat.HideOnShow(chatFrame.buttonFrame) end
    end

    local name = chatFrame:GetName()
    if name then
        local elements = {
            "ButtonFrameBackground",
            "ButtonFrameTopLeftTexture",
            "ButtonFrameBottomLeftTexture",
            "ButtonFrameTopRightTexture",
            "ButtonFrameBottomRightTexture",
            "ButtonFrameLeftTexture",
            "ButtonFrameRightTexture",
            "ButtonFrameBottomTexture",
            "ButtonFrameTopTexture",
        }
        for _, elem in ipairs(elements) do
            local frame = _G[name .. elem]
            if frame then
                if frame.Hide then frame:Hide() end
                if frame.SetAlpha then frame:SetAlpha(0) end
            end
        end
    end
end

local function UnclampChatFrame(chatFrame)
    if not chatFrame or chatFrame:IsForbidden() then return end
    chatFrame:SetClampedToScreen(false)
    chatFrame:SetClampRectInsets(-50, -50, -50, -50)
end

-- runs on every message (the AddMessage hook), so it only touches the button when it changes
local function UpdateScrollToBottomVisibility(chatFrame)
    local btn = chatFrame and chatFrame.ScrollToBottomButton
    if not btn or chatFrame:IsForbidden() then return end
    local shown = (chatFrame.GetScrollOffset and chatFrame:GetScrollOffset() or 0) ~= 0
    if btn:IsShown() ~= shown then btn:SetShown(shown) end
end

-- Copy Icon in Each Window: a faint note icon in the window's top right corner opens Copy Chat for that
-- window; full strength and bronze while pointed at
local COPY_ICON = "Interface\\Buttons\\UI-GuildButton-PublicNote-Up"
local COPY_ALPHA = 0.35
local COPY_HOVER = { 1.00, 0.78, 0.46 }   -- bright bronze
local function UpdateCopyButton(chatFrame, db)
    if not chatFrame or chatFrame:IsForbidden() then return end
    local btn = chatFrame.FlareUI_CopyButton
    -- (not in the Gamepad UI: the D-pad reaches it inside the chat, and its window takes the keyboard from
    -- the chat's box, which leaves Blizzard's controller focus broken until a /reload)
    if not db.copyButton or ns.IsGamepadUI() then
        if btn then btn:Hide() end
        return
    end
    if not btn then
        btn = CreateFrame("Button", nil, chatFrame)
        btn:SetSize(18, 18)
        btn:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", -2, -2)
        btn:SetNormalTexture(COPY_ICON)
        btn:SetAlpha(COPY_ALPHA)
        btn:SetScript("OnEnter", function(self)
            self:SetAlpha(1)
            local icon = self:GetNormalTexture()
            icon:SetDesaturated(true)
            icon:SetVertexColor(COPY_HOVER[1], COPY_HOVER[2], COPY_HOVER[3])
        end)
        btn:SetScript("OnLeave", function(self)
            self:SetAlpha(COPY_ALPHA)
            local icon = self:GetNormalTexture()
            icon:SetDesaturated(false)
            icon:SetVertexColor(1, 1, 1)
        end)
        btn:SetScript("OnClick", function() Chat:ShowCopyChat(chatFrame) end)
        chatFrame.FlareUI_CopyButton = btn
    end
    btn:SetFrameLevel((chatFrame:GetFrameLevel() or 0) + 3)
    -- a docked window under the Meter tab keeps it hidden (see SetDockedTextShown)
    btn:SetShown(not (chatFrame.isDocked and Chat:MeterTabActive()))
end

-- the bottom right corner, above an Inside input box when the lines are lifted over it (EditExtras.Push):
-- under the box it could not be clicked
function Chat.PlaceScrollButton(chatFrame)
    local btn = chatFrame.ScrollToBottomButton
    if not btn then return end
    btn:ClearAllPoints()
    btn:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", -3, 3 + (chatFrame.FlareUI_LinesUp or 0))
end

local function RepositionScrollToBottomButton(chatFrame)
    if not chatFrame or chatFrame:IsForbidden() then return end
    local btn = chatFrame.ScrollToBottomButton
    if not btn then return end
    btn:SetParent(chatFrame)
    Chat.PlaceScrollButton(chatFrame)
    local level = chatFrame:GetFrameLevel() or 0
    btn:SetFrameLevel(level + 3)
    -- hidden under the Meter tab, as SetDockedTextShown leaves it
    btn:SetAlpha(chatFrame.isDocked and Chat:MeterTabActive() and 0 or 0.8)
    if not btn.FlareUI_Styled then
        btn.FlareUI_Styled = true
        btn:SetNormalTexture("Interface\\Buttons\\UI-ScrollDown-Up")
        btn:SetPushedTexture("Interface\\Buttons\\UI-ScrollDown-Down")
        btn:SetHighlightTexture("Interface\\Buttons\\UI-ScrollDown-Highlight")
        local w, h = btn:GetSize()
        if (w or 0) < 10 or (h or 0) < 10 then btn:SetSize(8, 8) end
    end
    -- MOUSE WHEEL: Blizzard gives a chat window wheel scrolling only when the game's
    -- "chatMouseScroll" setting is on as it loads, and Forever's options have no switch for it. A
    -- window left without it scrolls with FlareUI's own: 3 lines a notch, Shift to the top or bottom.
    -- (set before the hooks below, which would be lost under a new script)
    if not chatFrame.FlareUI_ScrollBottomHooked and not chatFrame:GetScript("OnMouseWheel") then
        chatFrame:EnableMouseWheel(true)
        chatFrame:SetScript("OnMouseWheel", function(self, delta)
            local max = self:GetMaxScrollRange() or 0
            local offset
            if IsShiftKeyDown() then
                offset = delta > 0 and max or 0
            else
                offset = (self:GetScrollOffset() or 0) + delta * 3
            end
            self:SetScrollOffset(math.max(0, math.min(max, offset)))
            if self.ResetAllFadeTimes then self:ResetAllFadeTimes() end
        end)
    end
    if not chatFrame.FlareUI_ScrollBottomHooked then
        chatFrame.FlareUI_ScrollBottomHooked = true
        Chat:SecureHook(chatFrame, "SetScrollOffset", UpdateScrollToBottomVisibility)
        Chat:SecureHookScript(chatFrame, "OnMouseWheel", function(frameParam) UpdateScrollToBottomVisibility(frameParam) end)
    end
    UpdateScrollToBottomVisibility(chatFrame)
end

local function StyleButtonFrame()
    for i = 1, NUM_CHAT_WINDOWS do
        local bf = _G["ChatFrame" .. i .. "ButtonFrame"]
        if bf then
            if bf.GetNumRegions then
                for _, region in ipairs({ bf:GetRegions() }) do
                    if region and region:GetObjectType() == "Texture" then
                        region:SetTexture(nil); region:SetAlpha(0)
                    end
                end
            end
            bf:EnableMouse(false)
        end
    end
end

-- Forever's "Refreshing your world" notice sits just above the chat, its minimize button (to its
-- left) lined up with the chat's left edge. Re-placed on every SetPoint and show.
local SHARD_GAP = 4   -- between the chat's top edge and the notice
-- the toasts' silver border in FlareUI bronze, kept when Blizzard re-applies the backdrop
local function TintToastBorder(frame)
    if not frame.SetBackdropBorderColor then return end
    local c = ns.BORDER_COLOR
    frame.backdropBorderColor = CreateColor(c.r, c.g, c.b, 1)
    frame:SetBackdropBorderColor(c.r, c.g, c.b, 1)
end

-- How far above the chat's top edge the notices start: with Edit Box Position on Above, past the box
function Chat.NoticeLift()
    local db = GetDb()
    local eb = _G.ChatFrame1EditBox
    if not (db and eb and db.editBoxPosition == "above" and _G.ChatFrame1.FlareUI_Skin) then return 0 end
    -- (the game can hide the box's size: Blizzard's own height then)
    local height = eb:GetHeight()
    if not (canaccessvalue(height) and type(height) == "number") then height = 32 end
    return math_max(0, Chat.EDIT_BOX_GAP + height - 2 * Chat.EditBoxEdgeIn(db))
end
-- Edit Box Position changed: the notices again
function Chat.PlaceNotices()
    if ns.Movers and ns.Movers.PlaceChatToasts and ns.Movers.PlaceChatToasts() then return end
    for _, name in ipairs({ "ShardTransferImminentFrame", "BNToastFrame" }) do
        local frame = _G[name]
        if frame and frame.FlareUI_Place then frame.FlareUI_Place() end
    end
end

-- Keeps a Blizzard notice above the chat: again on every SetPoint and show, and when the chat moves
-- (Chat.PlaceNotices). shift: how far right it starts, a function; gap: above the chat's top edge.
local function HoldAboveChat(frame, gap, shift)
    frame.FlareUI_Anchored = true
    TintToastBorder(frame)
    local placing
    local function Place()
        if placing then return end
        -- Customize Blizzard Toasts: their Edit Mode box has them (Movers.lua)
        if ns.Movers and ns.Movers.StackToasts and ns.Movers.StackToasts() then return end
        local chat = _G.ChatFrame1
        local anchor = (chat and chat.FlareUI_Skin) or chat
        if not anchor then return end
        placing = true
        frame:ClearAllPoints()
        frame:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", shift and shift() or 0, gap + Chat.NoticeLift())
        placing = false
    end
    frame.FlareUI_Place = Place
    hooksecurefunc(frame, "SetPoint", Place)
    frame:HookScript("OnShow", Place)
    Place()
end

local function AnchorShardNotice()
    local frame = _G.ShardTransferImminentFrame
    if not frame or frame.FlareUI_Anchored then return end
    HoldAboveChat(frame, SHARD_GAP, function()
        local button = _G.ShardTransferImminentMinimizeButton
        return button and (button:GetWidth() + 7) or 0
    end)
end

-- Battle.net toasts: Forever never moves them from mid screen, so they go just above the chat.
-- Re-placed on every SetPoint and show; Blizzard_BNet can load after FlareUI.
local BN_TOAST_GAP = 4   -- between the chat's top edge and the toast
local function AnchorBNToast()
    local frame = _G.BNToastFrame
    if not frame then
        if not Chat.bnToastWait then
            Chat.bnToastWait = CreateFrame("Frame")
            Chat.bnToastWait:RegisterEvent("ADDON_LOADED")
            Chat.bnToastWait:SetScript("OnEvent", function(self)
                if not _G.BNToastFrame then return end
                self:UnregisterAllEvents()
                AnchorBNToast()
            end)
        end
        return
    end
    if frame.FlareUI_Anchored then return end
    HoldAboveChat(frame, BN_TOAST_GAP)
end

-- Voice chat: Blizzard's alerts (who is speaking) start from its hidden button column, and its mute
-- and deafen buttons hang below the channel button, which FlareUI moved to the chat's header. All go
-- above the chat: the alerts on the left, growing rightwards, and the buttons on the right.
local VOICE_GAP = 4          -- between the chat's top edge and the alerts or buttons
local VOICE_BUTTON_GAP = 2   -- between the two buttons

-- The social button is the first link in Blizzard's alert chain, and every alert change moves it to
-- the container and stacks the others on it. It lives in FlareUI's header, so the speakers sat on the
-- header and jumped whenever the button did. After each change the alerts stack without it, growing
-- rightwards, and it goes straight back. Only anchors are changed: writing the container's
-- justification or subsystems would taint it.
local function StackAlerts(container)
    local social = _G.QuickJoinToastButton
    local relative = container
    local movers = ns.Movers
    for _, system in ipairs(container.alertFrameSubSystems) do
        local frame = system.anchorFrame
        if frame and frame ~= social and frame:IsShown() and not (movers and movers.HoldsToast and movers.HoldsToast(frame)) then
            frame:ClearAllPoints()
            frame:SetPoint("BOTTOMLEFT", relative, relative == container and "BOTTOMLEFT" or "TOPLEFT", 0, 0)
            relative = frame
        end
    end
    if movers and movers.StackToasts then movers.StackToasts() end
    if social and social:IsShown() then Chat:StyleHeaderButtons() end
end

local function AnchorVoiceChat()
    local chat = _G.ChatFrame1
    local anchor = chat and chat.FlareUI_Skin
    if not anchor then return end

    local alerts = _G.ChatAlertFrame
    if alerts then
        alerts:ClearAllPoints()
        alerts:SetPoint("BOTTOMLEFT", anchor, "TOPLEFT", 0, VOICE_GAP + Chat.NoticeLift())
        if not alerts.FlareUI_AnchorsHooked then
            alerts.FlareUI_AnchorsHooked = true
            hooksecurefunc(alerts, "UpdateAnchors", StackAlerts)
        end
        StackAlerts(alerts)
    end

    local deafen, mute = _G.ChatFrameToggleVoiceDeafenButton, _G.ChatFrameToggleVoiceMuteButton
    if deafen and mute then
        deafen:ClearAllPoints()
        deafen:SetPoint("BOTTOMRIGHT", anchor, "TOPRIGHT", 0, VOICE_GAP + Chat.NoticeLift())
        mute:ClearAllPoints()
        mute:SetPoint("RIGHT", deafen, "LEFT", -VOICE_BUTTON_GAP, 0)
    end
end

local function DisableQuickJoinToasts()
    if QuickJoinToastButton then
        QuickJoinToastButton:UnregisterAllEvents()
        if QuickJoinToastButton.Toast then
            QuickJoinToastButton.Toast:Hide()
            QuickJoinToastButton.Toast:SetAlpha(0)
            QuickJoinToastButton.Toast:EnableMouse(false)
            if not QuickJoinToastButton.FlareUI_ToastHooked then
                QuickJoinToastButton.FlareUI_ToastHooked = true
                hooksecurefunc(QuickJoinToastButton, "ShowToast", function(self) self.Toast:Hide() end)
            end
        end
    end
end

--------------------------------------------------
-- 5. LINE REWRITING
-- A post-hook on each window's AddMessage rewrites the newest history entry in place, so Blizzard's
-- own line (player link, report ID, flash, censoring) stays. Replacing AddMessage or the CHAT_*_GET
-- strings would taint Blizzard's handler. Secret lines pass untouched.
--   Channel Names         Full; Short: [2. Trade - City] -> [2. Trade], [Guild] -> [G], [Say] -> [S];
--                         Number: [2] (Short and Number set chat.shortChannels, chat.channelNames picks)
--   Better Player Names   "[Name] says:" -> the class-coloured [Name] without realm or "says:";
--                         a Say line also starts with a clickable [Say]
--   Better NPC Names      "Thrall says:" -> an orange [Thrall]
--   Level Before Names    "(42)" in front of a player's name
--   Better Timestamps     Blizzard's timestamp in FlareUI's colour, or one added where it has none
--   Race / Class Icons    the sender's race and class icons before the name (from the line's GUID)
--   Item and Spell Icons  the icon inside item and spell links
--   Whisper Markers       a green ">" before whispers you get, a red "<" before ones you send
--------------------------------------------------
-- Chat type -> short tag and Blizzard's channel link keyword (raid warnings have no link).
-- Numbered channels become just their number.
local SHORT_TAGS = {
    GUILD = { "G", "GUILD" },
    OFFICER = { "O", "OFFICER" },
    PARTY = { "P", "PARTY" },
    PARTY_LEADER = { "PL", "PARTY" },
    PARTY_GUIDE = { "PG", "PARTY" },
    RAID = { "R", "RAID" },
    RAID_LEADER = { "RL", "RAID" },
    RAID_WARNING = { "RW" },
    INSTANCE_CHAT = { "I", "INSTANCE_CHAT" },
    INSTANCE_CHAT_LEADER = { "IL", "INSTANCE_CHAT" },
}

-- Say has no native prefix. The short tag uses the same Latin style as [G] and [P].
local SAY_TAG = "|Hchannel:SAY|h[" .. (SAY_MESSAGE or "Say") .. "]|h "
local SHORT_SAY_TAG = "|Hchannel:SAY|h[S]|h "

-- Lines whose sender is a player. "full": Better Player Names drops the "says:" too; "name": only the
-- name changes (whispers keep their direction).
local NAME_EVENTS = {
    SAY = "full", YELL = "full", GUILD = "full", OFFICER = "full",
    PARTY = "full", PARTY_LEADER = "full", PARTY_GUIDE = "full",
    RAID = "full", RAID_LEADER = "full", RAID_WARNING = "full",
    INSTANCE_CHAT = "full", INSTANCE_CHAT_LEADER = "full", CHANNEL = "full",
    WHISPER = "name", WHISPER_INFORM = "name",
}
local NPC_EVENTS = { MONSTER_SAY = true, MONSTER_YELL = true, MONSTER_WHISPER = true }

local Lines = {
    icons = {},         -- GUID .. size .. what -> the race/class icon markup
    iconCount = 0,
    atlases = {},       -- atlas name -> whether the client has it
    -- Whisper Markers: chat type -> its marker
    marks = { WHISPER = "|cff40ff40>|r ", WHISPER_INFORM = "|cffff6060<|r " },
    levels = {},        -- GUID or lower-case name -> level, this session only
    hooked = {},        -- chat frames carrying the AddMessage post-hook (not a field on Blizzard's)
    -- chat type -> its CHAT_<type>_GET global's name, built once per type
    getKeys = setmetatable({}, { __index = function(t, chatType)
        local key = "CHAT_" .. chatType .. "_GET"
        t[chatType] = key
        return key
    end }),
}

-- Splits off Blizzard's timestamp: the line was just formatted, so this second or the one before
-- reproduces it.
-- at: when the line came, for one that isn't new
function Lines.SplitStamp(message, at)
    local fmt = StampFormats()
    if not fmt then return "", message end
    local now = at or time()
    for t = now, now - 1, -1 do
        local stamp = CachedDate(fmt, t)
        if message:sub(1, #stamp) == stamp then return stamp, message:sub(#stamp + 1) end
    end
    return "", message
end

-- Channel Names: "number" ([2]) or "short" ([2. Trade]); both shorten [Guild] to [G]
function Lines.ShortenChannel(body, chatType, mode)
    local short
    if chatType == "CHANNEL" or chatType == "COMMUNITIES_CHANNEL" then
        if mode == "short" then
            -- the zone after " - " goes
            short = string_gsub(body, "(|Hchannel:channel:%d+|h)%[([^%]]*)%]|h", function(head, text)
                return head .. "[" .. (text:gsub("%s+%-%s.*$", "")) .. "]|h"
            end, 1)
        else
            short = string_gsub(body, "(|Hchannel:channel:(%d+)|h)%[[^%]]*%]|h", "%1[%2]|h", 1)
        end
    elseif SHORT_TAGS[chatType] then
        local tag = SHORT_TAGS[chatType][1]
        if SHORT_TAGS[chatType][2] then
            short = string_gsub(body, "(|Hchannel:[^|]+|h)%[[^%]]*%]|h", "%1[" .. tag .. "]|h", 1)
        elseif CHAT_MSG_RAID_WARNING then
            local long = "[" .. CHAT_MSG_RAID_WARNING .. "]"
            local s, e = body:find(long, 1, true)
            if s then short = body:sub(1, s - 1) .. "[" .. tag .. "]" .. body:sub(e + 1) end
        end
    end
    return short or body
end

-- One event argument, or nil where it is secret or not the expected type
local function Arg(args, index, kind)
    local v = args[index]
    if canaccessvalue(v) and type(v) == kind then return v end
    return nil
end

local function NameKey(name)
    return name and (name:gsub("%-.*$", "")):lower() or nil
end

-- Past LEVELS_KEEP entries the list starts over (a long city session sees thousands of players)
local LEVELS_KEEP = 4000
local function Store(key, level)
    local levels = Lines.levels
    if levels[key] == nil then
        Lines.levelCount = (Lines.levelCount or 0) + 1
        if Lines.levelCount > LEVELS_KEEP then
            wipe(levels)
            Lines.levelCount = 1
        end
    end
    levels[key] = level
end

function Lines.Remember(guid, name, level)
    if not (canaccessvalue(level) and type(level) == "number" and level > 0) then return end
    if canaccessvalue(guid) and type(guid) == "string" then Store(guid, level) end
    if canaccessvalue(name) and type(name) == "string" then Store(NameKey(name), level) end
end

function Lines.RememberUnit(unit)
    local ok, exists = pcall(UnitExists, unit)
    if not (ok and canaccessvalue(exists) and exists) then return end
    local okP, isPlayer = pcall(UnitIsPlayer, unit)
    if not (okP and canaccessvalue(isPlayer) and isPlayer) then return end
    local okG, guid = pcall(UnitGUID, unit)
    local okN, name = pcall(UnitName, unit)
    local okL, level = pcall(UnitLevel, unit)
    -- no truth test on the name or GUID: either can be secret
    if okL then Lines.Remember(okG and guid, okN and name, level) end
end

-- The sender's level as the game gives it with the rest of the player's info (the 8th return; nil when
-- it doesn't know it)
function Lines.InfoLevel(guid)
    if not guid then return nil end
    local ok, _, _, _, _, _, _, _, level = pcall(GetPlayerInfoByGUID, guid)
    if ok and canaccessvalue(level) and type(level) == "number" and level > 0 then return level end
end

-- The sender's level: the player's info, what was seen this session (the higher of the two: levels only
-- go up), else a unit token; nil when unknown
function Lines.LevelFor(guid, sender)
    local known = (guid and Lines.levels[guid]) or (sender and Lines.levels[NameKey(sender)])
    local info = Lines.InfoLevel(guid)
    if known or info then return math_max(known or 0, info or 0) end
    if guid then
        local ok, unit = pcall(UnitTokenFromGUID, guid)
        if ok and canaccessvalue(unit) and unit then Lines.RememberUnit(unit) end
        return Lines.levels[guid]
    end
end

local function ColorCode(r, g, b)
    return string_format("|cff%02x%02x%02x", (r or 1) * 255, (g or 1) * 255, (b or 1) * 255)
end

-- the icons' size: the window's font, drawn 1 px down to sit with the letters (too small)
function Lines.IconSize(chatFrame)
    local ok, _, size = pcall(chatFrame.GetFont, chatFrame)
    size = ok and type(size) == "number" and size or 14
    return math.floor(size + 0.5)
end

function Lines.HasAtlas(name)
    local known = Lines.atlases[name]
    if known == nil then
        known = C_Texture and C_Texture.GetAtlasInfo and C_Texture.GetAtlasInfo(name) ~= nil or false
        Lines.atlases[name] = known
    end
    return known
end

-- The race and class icon markup for a race file, sex (3 = female) and class file
function Lines.IconMarkup(raceFile, sex, classFile, size, race, class)
    local out = ""
    local function Add(atlas)
        if atlas and Lines.HasAtlas(atlas) then out = out .. "|A:" .. atlas .. ":" .. size .. ":" .. size .. ":0:-1|a" end
    end
    if race and type(raceFile) == "string" and GetRaceAtlas then
        Add(GetRaceAtlas(raceFile:lower(), sex == 3 and "female" or "male"))
    end
    if class and GetClassAtlas then Add(GetClassAtlas(classFile)) end
    return out
end

-- Race and Class Icons for a GUID ("" when the game doesn't know the player yet)
function Lines.SenderIcons(guid, size, race, class)
    local key = guid .. size .. (race and "r" or "") .. (class and "c" or "")
    local cached = Lines.icons[key]
    if cached then return cached end
    local ok, _, classFile, _, raceFile, sex = pcall(GetPlayerInfoByGUID, guid)
    if not (ok and canaccessvalue(classFile) and canaccessvalue(raceFile) and canaccessvalue(sex)) then return "" end
    if type(classFile) ~= "string" then return "" end
    local out = Lines.IconMarkup(raceFile, sex, classFile, size, race, class)
    -- a city's worth of senders, then the list starts over
    Lines.iconCount = Lines.iconCount + 1
    if Lines.iconCount > 4000 then
        wipe(Lines.icons)
        Lines.iconCount = 1
    end
    Lines.icons[key] = out
    return out
end

-- Item and Spell Icons: the icon goes inside the link, before its [Name]; a link that already has
-- one (another addon's) is left alone
function Lines.LinkIcons(body, size)
    if not (body:find("|Hitem:", 1, true) or body:find("|Hspell:", 1, true)) then return body end
    return (string_gsub(body, "(|H(%a+):(%d+)[^|]*|h)(.)", function(head, kind, id, nextChar)
        if nextChar == "|" then return nil end
        local texture
        if kind == "item" then
            texture = C_Item.GetItemIconByID and C_Item.GetItemIconByID(tonumber(id))
        elseif kind == "spell" then
            texture = C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(tonumber(id))
        end
        if not texture then return nil end
        return head .. "|T" .. texture .. ":" .. size .. ":" .. size .. ":0:-1|t" .. nextChar
    end))
end

-- Whisper Markers: "[Name] whispers: hi" -> "> [Name]: hi", "To [Name]: hi" -> "< [Name]: hi"
function Lines.RewriteWhisper(body, chatType)
    local key = _G[Lines.getKeys[chatType]]
    if type(key) ~= "string" then return body end
    local prefix, suffix = key:match("^(.-)%%s(.*)$")
    if not prefix then return body end
    local s, e = body:find("|Hplayer:[^|]*|h.-|h")
    if not s then return body end
    -- "To " (or nothing) right before the name's link
    local start = s - #prefix
    if start < 1 or body:sub(start, s - 1) ~= prefix then return body end
    local after = body:sub(e + 1)
    local ally, rest = after:match("^( |A[^|]*|a)(.*)$")
    local tail = rest or after
    if suffix ~= "" and tail:sub(1, #suffix) ~= suffix then return body end
    return body:sub(1, start - 1) .. Lines.marks[chatType] .. body:sub(s, e) .. (ally or "") .. ": "
        .. tail:sub(#suffix + 1)
end

-- Race and Class Icons go right before the name's link (and its colour)
function Lines.AddSenderIcons(body, icons)
    local s = body:find("|Hplayer:", 1, true)
    if not s then return body end
    if s > 10 and body:sub(s - 10, s - 1):match("^|c%x%x%x%x%x%x%x%x$") then s = s - 10 end
    return body:sub(1, s - 1) .. icons .. " " .. body:sub(s)
end

-- Better Player Names and Level Before Names change the name inside the line's player link, once the line
-- is in the window. Not through Blizzard's filter for names: whatever a filter hands back,
-- Blizzard's handler goes on with, up to the name it keeps to answer a whisper.
--   Better Player Names   the class-coloured name, without its realm
--   Level Before Names    "(42)" in front of the name
-- Icons on the name stay.
function Lines.DressLink(body, event, args)
    local s, e, head, shown = body:find("(|Hplayer:[^|]*|h)(.-)|h")
    if not s then return body end
    local open, name, close = shown:match("^(%[?)(.-)(%]?)$")
    local sender, guid = Arg(args, 2, "string"), Arg(args, 12, "string")
    local dressed = Lines.SenderName(event, name, sender, guid)
    if not dressed or dressed == name then return body end
    return body:sub(1, s - 1) .. head .. open .. dressed .. close .. "|h" .. body:sub(e + 1)
end
function Lines.SenderName(event, decorated, sender, guid)
    local db = GetDb()
    if not (db and db.enabled and (db.formatPlayer or db.showLevel)) then return nil end
    if type(event) ~= "string" or type(decorated) ~= "string" then return nil end
    local chatType = event:sub(10)
    if chatType:sub(1, 7) == "CHANNEL" then chatType = "CHANNEL" end
    if not NAME_EVENTS[chatType] then return nil end
    if not (canaccessvalue(guid) and type(guid) == "string" and guid ~= "") then guid = nil end
    if not (canaccessvalue(sender) and type(sender) == "string" and sender ~= "") then sender = nil end
    local name = decorated
    if db.formatPlayer then
        if sender then
            -- the realm goes (Blizzard keeps it for other realms)
            local short = sender:gsub("%-.*$", "")
            local s, e = name:find(sender, 1, true)
            if s and short ~= sender then name = name:sub(1, s - 1) .. short .. name:sub(e + 1) end
        end
        -- the class colour, where Blizzard's own class colouring is off for this chat type
        if guid and not name:find("|c", 1, true) then
            local ok, _, classFile = pcall(GetPlayerInfoByGUID, guid)
            if ok and canaccessvalue(classFile) and type(classFile) == "string" then
                name = Lines.DressName(db, name, classFile, nil)
            end
        end
    end
    if db.showLevel then name = Lines.DressName(db, name, nil, Lines.LevelFor(guid, sender)) end
    return name
end

-- The class colour (Better Player Names, where the name has no colour yet) and the "(42)" in front
-- (Level Before Names); also the settings preview's fake senders
function Lines.DressName(db, name, classFile, level)
    if classFile and db.formatPlayer and not name:find("|c", 1, true) then
        local color = C_ClassColor.GetClassColor(classFile)
        if color then name = color:WrapTextInColorCode(name) end
    end
    if level and db.showLevel then
        local c = GetQuestDifficultyColor and GetQuestDifficultyColor(level)
        name = (c and ColorCode(c.r, c.g, c.b) or "|cffffffff") .. "(" .. level .. ")|r " .. name
    end
    return name
end

-- Better Player Names on "says" lines: the rest of CHAT_<type>_GET after the name (" says: ") goes
function Lines.RewriteSender(body, chatType)
    local s, e = body:find("|Hplayer:[^|]*|h.-|h")
    if not s then return body end
    -- after the link, maybe behind an ally icon
    local after = body:sub(e + 1)
    local key = _G[Lines.getKeys[chatType]]
    local suffix = type(key) == "string" and key:match("%%s(.*)$")
    local ally, rest = after:match("^( |A[^|]*|a)(.*)$")
    local tail = rest or after
    if suffix and suffix ~= "" and tail:sub(1, #suffix) == suffix then
        -- the name, then a space
        return body:sub(1, e) .. (ally or "") .. " " .. tail:sub(#suffix + 1)
    end
    return body
end

-- NPC lines have no link: the CHAT_MONSTER_<type>_GET header becomes the orange name
function Lines.RewriteNPC(body, chatType, args)
    local sender = Arg(args, 2, "string")
    local key = _G[Lines.getKeys[chatType]]
    if not sender or sender == "" or type(key) ~= "string" then return body end
    local ok, header = pcall(string_format, key, sender, sender)
    if not ok or body:sub(1, #header) ~= header then return body end
    local verb = chatType == "MONSTER_WHISPER" and key:match("%%s(.-):?%s*$") or ""
    return NPC_COLOR .. "[" .. sender .. "]" .. verb .. "|r " .. body:sub(#header + 1)
end

-- One line rewritten: stamp is Blizzard's timestamp split off (or ""), body the rest. icons: the
-- sender's race / class icons when already known (the settings preview's fake senders), else read
-- from the line's GUID. at: the time Better Timestamps shows (now when nil).
function Lines.Build(db, stamp, body, chatType, args, size, sayTag, icons, at)
    local senderIcons = db.raceIcons or db.classIcons
    if sayTag then
        local rewritten = Lines.RewriteSender(body, chatType)
        if rewritten ~= body then body = sayTag .. rewritten end
    elseif db.shortChannels then
        body = Lines.ShortenChannel(body, chatType, db.channelNames == "short" and "short" or "number")
    end
    if args then
        if NPC_EVENTS[chatType] then
            if db.formatNPC then body = Lines.RewriteNPC(body, chatType, args) end
        elseif db.formatPlayer and not sayTag and NAME_EVENTS[chatType] == "full" then
            body = Lines.RewriteSender(body, chatType)
        end
        if db.whisperMarkers and Lines.marks[chatType] then body = Lines.RewriteWhisper(body, chatType) end
        if senderIcons and NAME_EVENTS[chatType] then
            if icons == nil then
                local guid = Arg(args, 12, "string")
                icons = guid and guid ~= "" and Lines.SenderIcons(guid, size, db.raceIcons, db.classIcons) or ""
            end
            if icons ~= "" then body = Lines.AddSenderIcons(body, icons) end
        end
    end
    if db.linkIcons then body = Lines.LinkIcons(body, size) end
    if db.betterTimestamps then stamp = GetTimestamp(at) end
    return stamp .. body
end

-- RECENT ALLY ICON (Icons > Recent Ally Icon, on = Blizzard's): Blizzard puts a small yellow
-- figure after the name of a player you grouped with lately (ChatFrameOverrides.lua, " " .. CreateAtlasMarkup).
-- Unticked, the stored line drops it with the space before it.
Lines.ALLY_ATLAS = "friendslist-recentallies-yellow"
function Lines.DropAllyIcon(body)
    return (body:gsub(" ?|A:friendslist%-recentallies%-yellow[^|]*|a", ""))
end

-- The text a line gets, or nil where it stays as it is. at: when a revealed line first came.
function Lines.Rewrite(chatFrame, db, message, event, eventArgs, at)
    local chatType = event:sub(10)
    -- with Better Player Names (which drops "says:"), a Say line gets its clickable label instead;
    -- off, the line stays Blizzard's. Short Channel Names picks [S] or [Say].
    local sayTag = chatType == "SAY" and db.formatPlayer and (db.shortChannels and SHORT_SAY_TAG or SAY_TAG)
    local senderIcons = db.raceIcons or db.classIcons
    local address = Lines.URL_TYPES[chatType] and Lines.HasAddress(message)
    local dropAlly = db.allyIcon == false and message:find(Lines.ALLY_ATLAS, 1, true) ~= nil
    if not (sayTag or db.shortChannels or db.formatPlayer or db.formatNPC or db.betterTimestamps or senderIcons
            or db.linkIcons or db.whisperMarkers or db.showLevel or address or dropAlly) then return end
    -- icons follow each window's font
    local size = (senderIcons or db.linkIcons) and Lines.IconSize(chatFrame) or 0
    -- the same line shown in several windows (General and a Guild tab, say) is worked out once
    local line
    local now = time()
    if not at and message == Lines.lastIn and event == Lines.lastEvent and now == Lines.lastAt
            and sayTag == Lines.lastSayTag and size == Lines.lastSize then
        line = Lines.lastOut
    else
        local args = type(eventArgs) == "table" and canaccesstable(eventArgs) and eventArgs or nil
        -- Keep Blizzard's timestamp ahead of the new Say prefix, even if it isn't replaced.
        local stamp, body = "", message
        -- (an NPC's line is matched from its start, so the timestamp comes off there too)
        if db.betterTimestamps or sayTag or (db.formatNPC and NPC_EVENTS[chatType]) then
            stamp, body = Lines.SplitStamp(message, at)
        end
        -- a censored line keeps when it came, for the day it is revealed (Lines.Revealed)
        if args and not at and message:find("censoredmessage:", 1, true) then
            local lineID = Arg(args, 11, "number")
            if lineID then Lines.NoteCensored(lineID, now) end
        end
        if args and (db.formatPlayer or db.showLevel) and NAME_EVENTS[chatType] then
            body = Lines.DressLink(body, event, args)
        end
        if dropAlly then body = Lines.DropAllyIcon(body) end
        line = Lines.Build(db, stamp, body, chatType, args, size, sayTag, nil, at)
        if address then line = Lines.LinkAddresses(line) end
        if not at then
            Lines.lastIn, Lines.lastEvent, Lines.lastOut, Lines.lastAt = message, event, line, now
            Lines.lastSayTag, Lines.lastSize = sayTag, size
        end
    end
    return line ~= message and line or nil
end

-- A line whose text the game hides (a restricted fight) can't be read or changed, but the time can go in
-- front of it: Better Timestamps, where Blizzard's own timestamps are off (with them on, the line has one).
-- Where the client won't join a hidden text to another, the line stays as it is.
Lines.stamped = setmetatable({}, { __mode = "k" })   -- history entry -> true
local function JoinStamp(stamp, message) return stamp .. message end
function Lines.StampHidden(chatFrame, db, event)
    if not db.betterTimestamps or StampFormats() then return end
    if not (canaccessvalue(event) and type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_") then return end
    local entry = chatFrame.historyBuffer and chatFrame.historyBuffer:GetEntryAtIndex(1)
    -- the line that just came, and only it
    if not entry or Lines.stamped[entry] or canaccessvalue(entry.message) then return end
    if not canaccessvalue(entry.timestamp) or entry.timestamp ~= GetTime() then return end
    Lines.stamped[entry] = true
    local ok, stamped = pcall(JoinStamp, GetTimestamp(), entry.message)
    if ok then entry.message = stamped end
end

local function RewriteStoredLine(chatFrame, message, _, _, _, id, _, _, event, eventArgs)
    local db = GetDb()
    if not db then return end
    if not canaccessvalue(message) then Lines.StampHidden(chatFrame, db, event) return end
    if not canaccessallvalues(message, event) or type(message) ~= "string" then return end
    local line
    if type(event) == "string" then
        if event:sub(1, 9) ~= "CHAT_MSG_" then return end
        line = Lines.Rewrite(chatFrame, db, message, event, eventArgs)
    else
        -- the game's own system lines come with no event, only their chat type's number
        local system = ChatTypeInfo.SYSTEM and ChatTypeInfo.SYSTEM.id
        if system and canaccessvalue(id) and id == system and Lines.HasAddress(message) then
            line = Lines.LinkAddresses(message)
        end
    end
    if not line or line == message then return end
    local entry = chatFrame.historyBuffer and chatFrame.historyBuffer:GetEntryAtIndex(1)
    if entry and canaccessallvalues(entry.message) and entry.message == message then
        -- Blizzard's AddMessage has just marked the window for a redraw, which shows the new text
        entry.message = line
    end
end

-- A censored line the player chose to see: Blizzard puts its own text in, so it is rewritten again
-- Kept in two lists of up to CENSORED_KEEP: when the newest fills, it becomes the old one and the one before
-- goes, so the lines still in a window keep their time and a long session doesn't pile them up.
Lines.censoredAt, Lines.censoredOld = {}, {}   -- line ID -> time() it came
Lines.censoredCount, Lines.CENSORED_KEEP = 0, 2000
function Lines.NoteCensored(lineID, at)
    if Lines.censoredAt[lineID] == nil then
        Lines.censoredCount = Lines.censoredCount + 1
        if Lines.censoredCount > Lines.CENSORED_KEEP then
            Lines.censoredOld, Lines.censoredAt, Lines.censoredCount = Lines.censoredAt, {}, 1
        end
    end
    Lines.censoredAt[lineID] = at
end
function Lines.Revealed(lineID)
    local at, db = Lines.censoredAt[lineID] or Lines.censoredOld[lineID], GetDb()
    if not (at and db) then return end
    for frame in pairs(Lines.hooked) do
        local buffer = not frame:IsForbidden() and frame.historyBuffer
        for i = 1, buffer and frame:GetNumMessages() or 0 do
            local entry = buffer:GetEntryAtIndex(i)
            local extra = entry and entry.extraData
            local event, args = extra and extra[4], extra and extra[5]
            if canaccessallvalues(event, args) and type(event) == "string" and type(args) == "table" and canaccesstable(args)
                    and Arg(args, 11, "number") == lineID and event:sub(1, 9) == "CHAT_MSG_"
                    and canaccessvalue(entry.message) and type(entry.message) == "string" then
                local line = Lines.Rewrite(frame, db, entry.message, event, args, at)
                if line then
                    entry.message = line
                    if frame.MarkDisplayDirty then frame:MarkDisplayDirty() end
                end
            end
        end
    end
end

-- Every chat window, temporary whisper windows included
local function HookLineRewrite()
    if not Lines.revealHooked and C_ChatInfo and C_ChatInfo.UncensorChatLine then
        Lines.revealHooked = true
        hooksecurefunc(C_ChatInfo, "UncensorChatLine", function(lineID)
            if not (canaccessvalue(lineID) and type(lineID) == "number") then return end
            -- (Blizzard changes the text right after)
            C_Timer.After(0, function() Lines.Revealed(lineID) end)
        end)
    end
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local frame = _G[name]
        -- (never the Combat Log: its lines carry no chat event, so there is nothing to rewrite, and in a raid
        -- it takes hundreds a second)
        if frame and frame ~= _G.ChatFrame2 and not Lines.hooked[frame] then
            hooksecurefunc(frame, "AddMessage", RewriteStoredLine)
            Lines.hooked[frame] = true
        end
    end
    if not Lines.tempHooked and FCF_OpenTemporaryWindow then
        Lines.tempHooked = true
        hooksecurefunc("FCF_OpenTemporaryWindow", HookLineRewrite)
    end
end

-- GetGuildRosterInfo through pcall: name is its 1st return, level its 4th, GUID its 17th
local function RememberGuildMember(ok, name, _, _, level, ...)
    if ok then Lines.Remember(select(13, ...), name, level) end
end

-- Levels for the senders' names, collected while Level Before Names is on
function Lines.UpdateLevelEvents()
    local db = GetDb()
    local want = db and db.showLevel
    if not Lines.events then
        if not want then return end
        local f = CreateFrame("Frame")
        f:SetScript("OnEvent", function(_, event, unit)
            if event == "GUILD_ROSTER_UPDATE" then
                if not GetGuildRosterInfo then return end
                -- the event comes often and a big guild is a long walk
                local now = GetTime()
                if f.guildReadAt and now - f.guildReadAt < 30 then return end
                local count = GetNumGuildMembers()
                -- (empty at login: the full roster's event still gets through)
                if count > 0 then f.guildReadAt = now end
                for i = 1, count do
                    RememberGuildMember(pcall(GetGuildRosterInfo, i))
                end
            elseif event == "FRIENDLIST_UPDATE" then
                for i = 1, C_FriendList.GetNumFriends() do
                    local info = C_FriendList.GetFriendInfoByIndex(i)
                    if info then Lines.Remember(info.guid, info.name, info.level) end
                end
            elseif event == "WHO_LIST_UPDATE" then
                for i = 1, C_FriendList.GetNumWhoResults() do
                    local info = C_FriendList.GetWhoInfo(i)
                    if info then Lines.Remember(nil, info.fullName, info.level) end
                end
            elseif event == "GROUP_ROSTER_UPDATE" then
                local prefix = IsInRaid() and "raid" or "party"
                for i = 1, IsInRaid() and 40 or 4 do Lines.RememberUnit(prefix .. i) end
            elseif event == "PLAYER_TARGET_CHANGED" then
                Lines.RememberUnit("target")
            elseif event == "UPDATE_MOUSEOVER_UNIT" then
                Lines.RememberUnit("mouseover")
            elseif event == "NAME_PLATE_UNIT_ADDED" or event == "UNIT_LEVEL" then
                Lines.RememberUnit(unit)
            elseif event == "PLAYER_LEVEL_UP" then
                Lines.RememberUnit("player")
            end
        end)
        Lines.events = f
    end
    local f = Lines.events
    if want then
        for _, event in ipairs({ "GUILD_ROSTER_UPDATE", "FRIENDLIST_UPDATE", "WHO_LIST_UPDATE",
                "GROUP_ROSTER_UPDATE", "PLAYER_TARGET_CHANGED", "UPDATE_MOUSEOVER_UNIT", "NAME_PLATE_UNIT_ADDED",
                "UNIT_LEVEL", "PLAYER_LEVEL_UP" }) do
            f:RegisterEvent(event)
        end
        if IsInGuild() and C_GuildInfo and C_GuildInfo.GuildRoster then C_GuildInfo.GuildRoster() end
    else
        f:UnregisterAllEvents()
    end
end

--------------------------------------------------
-- 6. IMPROVEMENTS
--------------------------------------------------

-- Chat bubbles off inside instances. The player's values are saved account-wide while hidden, so a
-- reload or logout inside still restores them.
local BUBBLE_CVARS = { "chatBubbles", "chatBubblesParty" }

local function RestoreBubbles(global)
    for cvar, value in pairs(global.hiddenBubbles) do C_CVar.SetCVar(cvar, value) end
    global.hiddenBubbles = nil
end

function Chat:UpdateInstanceBubbles()
    -- (Blizzard settings: once the game has loaded its own; a value saved before could be a default)
    if ns.SettingsReady and not ns.SettingsReady() then
        if not Chat.bubblesHeld then
            Chat.bubblesHeld = true
            ns.AfterSettingsLoaded(function() Chat.bubblesHeld = nil Chat:UpdateInstanceBubbles() end)
        end
        return
    end
    local db, global = GetDb(), ns.db and ns.db.global
    if not global then return end
    local saved = global.hiddenBubbles
    if db and db.hideBubblesInInstance and IsInInstance() then
        if not saved then
            saved = {}
            for _, cvar in ipairs(BUBBLE_CVARS) do saved[cvar] = C_CVar.GetCVar(cvar) end
            global.hiddenBubbles = saved
        end
        for _, cvar in ipairs(BUBBLE_CVARS) do C_CVar.SetCVar(cvar, "0") end
    elseif saved then
        RestoreBubbles(global)
    end
end

local function HandleCombatLog(db)
    local tab2 = _G.ChatFrame2Tab
    if not tab2 then return end
    if db.hideCombatLog then
        tab2:Hide()
        tab2:SetWidth(0.001)
    end
end

-- Blizzard hides these buttons with ChatFrame1ButtonFrame, which stays hidden, so an OnHide hook
-- re-shows them. Never replace their Hide method: that taints every caller. A button FlareUI hides
-- itself stays hidden, or it would bounce between its OnShow and OnHide hooks.
local PROTECTED_BUTTONS = {
    { name = "ChatFrameMenuButton",    key = "menuHide" },
    { name = "ChatFrameChannelButton", key = "channelHide" },
    { name = "QuickJoinToastButton",   key = "socialHide" },
}

function Chat:ProtectButtons()
    for _, entry in ipairs(PROTECTED_BUTTONS) do
        local btn = _G[entry.name]
        if btn and not btn.FlareUI_Protected then
            btn.FlareUI_Protected = true
            btn:HookScript("OnHide", function(self)
                local db = GetDb()
                if not db or not db.enabled then return end
                if db[entry.key] or self.FlareUI_ForceHidden or InCombatLockdown() then return end
                self:Show()
            end)
        end
    end
    DisableQuickJoinToasts()
end

-- The shared header buttons sit on one skin: the visible one. A new window is selected before it is
-- shown, so the selected frame alone is not enough.
local function VisibleSkinHost()
    local function Usable(cf)
        return cf and not cf:IsForbidden() and cf.FlareUI_Skin and cf:IsShown() and not IsPopped(cf) and cf
    end

    local host = Usable(SELECTED_CHAT_FRAME) or Usable(ChatFrame1)
    if host then return host end
    for i = 1, NUM_CHAT_WINDOWS do
        host = Usable(_G["ChatFrame" .. i])
        if host then return host end
    end
    return ChatFrame1
end

-- Header buttons sit right to left, packed: a hidden one leaves no gap. The Gamepad UI hides them
-- all (its footer prompts replace them).
local HEADER_ORDER = { "volume", "social", "menu", "channel", "copy" }
local HEADER_FIRST_X, HEADER_STEP = -25, -35

local function HeaderButtonShown(db, name)
    if ns.IsGamepadUI() then return false end
    if name == "volume" then return db.showVolume and true or false end
    if name == "copy" then return db.copyHeader and true or false end
    return not db[name .. "Hide"]
end

-- The player's order (dragged on the header), right to left; missing keys go on the end
local function HeaderOrder(db)
    local saved = db and db.headerOrder
    if type(saved) ~= "table" then return HEADER_ORDER end
    local order, seen = {}, {}
    for _, key in ipairs(saved) do
        if tContains(HEADER_ORDER, key) and not seen[key] then
            order[#order + 1] = key
            seen[key] = true
        end
    end
    for _, key in ipairs(HEADER_ORDER) do
        if not seen[key] then order[#order + 1] = key end
    end
    return order
end

local function HeaderButtonX(db, name)
    local slot = 0
    for _, key in ipairs(HeaderOrder(db)) do
        if key == name then return HEADER_FIRST_X + slot * HEADER_STEP end
        if HeaderButtonShown(db, key) then slot = slot + 1 end
    end
    return HEADER_FIRST_X
end

--------------------------------------------------
-- 7. HEADER BUTTONS
-- A header button is dragged onto another's place; a bronze bar marks the target. Blizzard's Chat
-- Menu opens on mouse down, so the drag closes it again.
--------------------------------------------------
-- (one of each, moved to the window in view; Copy Chat's is FlareUI's own)
local HEADER_BLIZZARD = { social = "QuickJoinToastButton", menu = "ChatFrameMenuButton", channel = "ChatFrameChannelButton",
                          copy = "FlareUI_ChatCopyHeader" }
local headerDrag = { key = nil, header = nil, button = nil, marker = nil, driver = CreateFrame("Frame") }

-- The header's button for key (the volume button is each skin's own)
local function HeaderButtonOf(header, key)
    if key == "volume" then
        for _, cf in Windows() do
            if cf and cf.FlareUI_Skin == header then return cf.FlareUI_VolumeBtn end
        end
        return nil
    end
    local btn = _G[HEADER_BLIZZARD[key]]
    if btn and btn:GetParent() == header then return btn end
    return nil
end

-- The visible button nearest the cursor along the header
local function HeaderDropTarget(header)
    local x = GetCursorPosition() / header:GetEffectiveScale()
    local best, bestDistance
    for _, key in ipairs(HEADER_ORDER) do
        local btn = HeaderButtonOf(header, key)
        if btn and btn:IsVisible() then
            local left, right = btn:GetLeft(), btn:GetRight()
            if left and right then
                local scale = btn:GetEffectiveScale() / header:GetEffectiveScale()
                local distance = math_abs((left + right) / 2 * scale - x)
                if not bestDistance or distance < bestDistance then best, bestDistance = key, distance end
            end
        end
    end
    return best
end

local function UpdateHeaderMarker()
    local header = headerDrag.header
    local target = header and HeaderDropTarget(header)
    local btn = target and HeaderButtonOf(header, target)
    local marker = headerDrag.marker
    if not (btn and marker) then return end
    marker:ClearAllPoints()
    marker:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", 0, -1)
    marker:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 0, -1)
    marker:SetShown(target ~= headerDrag.key)
end

local function StartHeaderDrag(key, header)
    if headerDrag.key or not header then return end
    local btn = HeaderButtonOf(header, key)
    if not btn then return end
    -- the press that began this drag opened Blizzard's chat menu
    local menu = _G.ChatFrameMenuButton
    if key == "menu" and menu and menu.IsMenuOpen and menu:IsMenuOpen() then pcall(menu.CloseMenu, menu) end
    if not headerDrag.marker or headerDrag.marker:GetParent() ~= header then
        if headerDrag.marker then headerDrag.marker:Hide() end
        local holder = header.FlareUI_DragMarker
        if not holder then
            holder = CreateFrame("Frame", nil, header)
            holder:SetAllPoints()
            Chat.SetHeaderStrata(holder, 230)
            header.FlareUI_DragMarker = holder
        end
        local marker = holder.bar
        if not marker then
            marker = holder:CreateTexture(nil, "OVERLAY")
            marker:SetHeight(2)
            local c = ns.BORDER_COLOR
            marker:SetColorTexture(c.r, c.g, c.b, 1)
            holder.bar = marker
        end
        headerDrag.marker = marker
    end
    headerDrag.key, headerDrag.header, headerDrag.button = key, header, btn
    btn:SetAlpha(0.5)
    headerDrag.driver:SetScript("OnUpdate", UpdateHeaderMarker)
end

local function StopHeaderDrag()
    local key, header, btn = headerDrag.key, headerDrag.header, headerDrag.button
    if not key then return end
    headerDrag.driver:SetScript("OnUpdate", nil)
    if headerDrag.marker then headerDrag.marker:Hide() end
    headerDrag.key, headerDrag.header, headerDrag.button = nil, nil, nil
    btn:SetAlpha(1)
    local target = HeaderDropTarget(header)
    local db = GetDb()
    if db and target and target ~= key then
        -- the dragged button takes the target's slot; the ones between shift over by one
        local old = HeaderOrder(db)
        local from, to = tIndexOf(old, key), tIndexOf(old, target)
        if not (from and to) then return end   -- a button not in the saved order (hidden, or new)
        local order = {}
        for _, k in ipairs(old) do if k ~= key then order[#order + 1] = k end end
        local at = tIndexOf(order, target)
        table.insert(order, from < to and at + 1 or at, key)
        db.headerOrder = order
        for _, cf in Windows() do
            if cf and cf.FlareUI_Skin then Chat:SetupVolumeButton(cf, db) end
        end
        Chat:StyleHeaderButtons()
    end
end

local function OnHeaderDragStart(self) StartHeaderDrag(self.FlareUI_DragKey, self:GetParent()) end

local function EnableHeaderDrag(btn, key)
    if btn.FlareUI_DragKey then return end
    btn.FlareUI_DragKey = key
    btn:RegisterForDrag("LeftButton")
    btn:SetScript("OnDragStart", OnHeaderDragStart)
    btn:SetScript("OnDragStop", StopHeaderDrag)
end

-- a header button's hover fades the chat in (with Mouseover ticked); its icon lightens
local function HeaderButtonEnter(btn)
    ns.BronzeIcon.Paint(btn.FlareUI_Icon, btn.FlareUI_Color, true)
    GameTooltip:Hide()
    Chat:HoverChat()
end

local function HeaderButtonLeave(btn)
    ns.BronzeIcon.Paint(btn.FlareUI_Icon, btn.FlareUI_Color, false)
end

local function HeaderButtonDown(btn) btn.FlareUI_Icon:SetPoint("TOPLEFT", 1, -1) end
local function HeaderButtonUp(btn) btn.FlareUI_Icon:SetPoint("TOPLEFT", 0, 0) end

-- a flashing button (a new invite, say) fades the chat in
local function HeaderFlashShown()
    Chat:ShowChatFrame(SELECTED_CHAT_FRAME or ChatFrame1, GetDb())
end

local function KillTexture(tex) if tex then tex:SetAlpha(0) end end

-- A header button's icon in struck bronze (also the settings preview's sample buttons)
function Chat.HeaderIcon(btn, iconPath)
    if not btn.FlareUI_Icon then
        btn.FlareUI_Icon = btn:CreateTexture(nil, "ARTWORK")
        btn.FlareUI_Icon:SetAllPoints()
    end
    btn.FlareUI_Color = HEADER_ICON_COLOR
    ns.BronzeIcon.Apply(btn.FlareUI_Icon, iconPath, HEADER_ICON_COLOR)
end

-- An error inside (reported) must not leave the guard up: every later call would be skipped
function Chat:StyleHeaderButtons(chatFrame)
    if self.isStyling then return end
    self.isStyling = true
    local ok, err = pcall(self.StyleHeaderButtonsBody, self, chatFrame)
    self.isStyling = false
    if not ok then geterrorhandler()(err) end
end

function Chat:StyleHeaderButtonsBody(chatFrame)
    local db = GetDb()
    local target = chatFrame or VisibleSkinHost()
    if target and IsPopped(target) then target = VisibleSkinHost() end   -- the buttons stay on the dock
    if not target or not target.FlareUI_Skin then
        target = ChatFrame1
    end
    if not db or not target or not target.FlareUI_Skin then return end
    local header = target.FlareUI_Skin

    local function SetupBtn(btn, iconPath, key)
        if not btn then return end
        EnableHeaderDrag(btn, key)

        -- a post-hook: the social button registers for clicks in Blizzard's own OnShow
        if not btn.FlareUI_ShowHooked then
            btn.FlareUI_ShowHooked = true
            btn:HookScript("OnShow", function(s) if s.FlareUI_ForceHidden then s:Hide() end end)
        end
        -- (under the Meter tab Copy Chat would copy the hidden chat: it goes, its place kept)
        local hide = not HeaderButtonShown(db, key) or key == "copy" and Chat:MeterTabActive()
        btn.FlareUI_ForceHidden = hide
        if hide then
            btn:Hide()
            return
        end

        btn:Show()
        -- on the skin, so it fades with it
        btn:SetParent(header)
        btn:ClearAllPoints()
        btn:SetPoint("TOPRIGHT", header, "TOPRIGHT", HeaderButtonX(db, key), HEADER_ICON_Y)
        btn:SetScale(HEADER_ICON_SCALE)
        Chat.SetHeaderStrata(btn, 210)

        btn:SetSize(22, 22)

        if btn.GetNumRegions then
            for _, reg in ipairs({ btn:GetRegions() }) do
                if reg and reg:GetObjectType() == "Texture" then reg:SetAlpha(0) end
            end
        end

        Chat.HeaderIcon(btn, iconPath)
        btn.FlareUI_Icon:Show()

        if not btn.FlareUI_TextureHooked then
            btn.FlareUI_TextureHooked = true
            Chat:SecureHook(btn, "SetNormalTexture", function(frameParam) KillTexture(frameParam:GetNormalTexture()) end)
            Chat:SecureHook(btn, "SetPushedTexture", function(frameParam) KillTexture(frameParam:GetPushedTexture()) end)
            Chat:SecureHook(btn, "SetHighlightTexture", function(frameParam) KillTexture(frameParam:GetHighlightTexture()) end)
            KillTexture(btn:GetNormalTexture())
            KillTexture(btn:GetPushedTexture())
            KillTexture(btn:GetHighlightTexture())
            if btn.Flash then Chat:SecureHookScript(btn.Flash, "OnShow", HeaderFlashShown) end
        end

        if key == "social" then
            if btn.FriendsButton then btn.FriendsButton:SetAlpha(0) end
            if btn.QueueButton then btn.QueueButton:SetAlpha(0) end
            local count = _G[btn:GetName().."FriendCount"] or btn.FriendCount
            if count then count:SetAlpha(0) end
        end

        btn:SetScript("OnEnter", HeaderButtonEnter)
        btn:SetScript("OnLeave", HeaderButtonLeave)
        btn:SetScript("OnMouseDown", HeaderButtonDown)
        btn:SetScript("OnMouseUp", HeaderButtonUp)
    end

    SetupBtn(_G.QuickJoinToastButton,   ICON_SOCIAL,   "social")
    SetupBtn(_G.ChatFrameChannelButton, ICON_CHANNELS, "channel")
    SetupBtn(_G.ChatFrameMenuButton,    ICON_MENU,     "menu")
    -- Copy Chat: made the first time it's ticked; it copies the window whose header it is on
    local copy = _G.FlareUI_ChatCopyHeader
    if not copy and HeaderButtonShown(db, "copy") then
        copy = CreateFrame("Button", "FlareUI_ChatCopyHeader", header)
        copy:SetScript("OnClick", function(self)
            for _, cf in Windows() do
                if cf and cf.FlareUI_Skin == self:GetParent() then Chat:ShowCopyChat(cf) return end
            end
        end)
    end
    SetupBtn(copy, Chat.ICON_COPY, "copy")
end

--------------------------------------------------
-- 8. COPY CHAT LINKS
-- Web addresses in chat become links that open a box to copy them from.
--------------------------------------------------
-- In the line rewriter (section 5), not a message filter: a filter hands every argument of
-- the line back to Blizzard's handler, the whisper's sender among them.
Lines.URL_TYPES = {}
for _, kind in ipairs({ "SAY", "YELL", "EMOTE", "PARTY", "PARTY_LEADER", "PARTY_GUIDE", "RAID", "RAID_LEADER",
        "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "GUILD", "GUILD_DISCORD", "OFFICER", "CHANNEL",
        "COMMUNITIES_CHANNEL", "WHISPER", "WHISPER_INFORM", "BN_WHISPER", "BN_WHISPER_INFORM", "SYSTEM" }) do
    Lines.URL_TYPES[kind] = true
end
-- most lines hold no address: this spares them the per-word scan
function Lines.HasAddress(text)
    return (text:find("://", 1, true) or text:find("www.", 1, true)) and true or false
end

-- A word is a web address when it starts with a scheme ("https://") or with "www." and a domain.
-- Brackets and punctuation around it stay outside the link.
local function LinkAddress(word)
    -- an icon right before it (a raid mark, a phone)
    local icon, rest = word:match("^(|T[^|]*|t)(.+)$")
    if icon then
        local linked = LinkAddress(rest)
        return linked and icon .. linked or nil
    end
    local head, address, tail = word:match("^([%(%[]*)(.-)([%.,;:!%?%)%]]*)$")
    if address:match("^%a%a+://%S") or address:match("^www%.[%w%-]+%.%a%a") then
        return head .. "|cff00b2ff|Hflareurl:" .. address .. "|h[" .. address .. "]|h|r" .. tail
    end
end

local copyFrame

local function ShowCopyBox(url)
    if not copyFrame then
        local f = CreateFrame("Frame", "FlareUI_CopyLink", UIParent, "BackdropTemplate")
        f:SetSize(420, 70)
        f:SetPoint("CENTER")
        -- above the settings panel (DIALOG, raised to the top when clicked), which opens it from its links
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetToplevel(true)
        f:SetScript("OnHide", function() PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE) end)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = LSM:Fetch("border", "Blizzard Tooltip"),
                        edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0, 0, 0, 0.95)
        f:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)

        local label = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        label:SetPoint("TOPLEFT", 14, -10)
        label:SetText(L["Ctrl+C to copy, Esc to close"])

        local box = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
        box:SetPoint("BOTTOMLEFT", 16, 14)
        box:SetPoint("BOTTOMRIGHT", -14, 14)
        box:SetHeight(22)
        box:SetAutoFocus(not ns.IsGamepadUI())   -- (as ShowCopyChat's: a click takes it there)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        box:SetScript("OnEnterPressed", function() f:Hide() end)
        f.box = box
        tinsert(UISpecialFrames, "FlareUI_CopyLink")
        copyFrame = f
    end
    copyFrame.box:SetText(url)
    copyFrame.box:HighlightText()
    if not ns.IsGamepadUI() then copyFrame.box:SetFocus() end
    if not copyFrame:IsShown() then PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end
    copyFrame:Show()
    copyFrame:Raise()
end

-- The copy box, for other modules and the settings panel's links
function Chat.ShowCopyText(text) ShowCopyBox(text) end

-- A chat line as plain text: colour, icon, link and wrap codes would paste as gibberish. A Battle.net
-- friend's name is a token: their BattleTag's name (tags, Chat.BattleTags) or ???. A typed "|" is "||" in
-- a line: kept out of the codes' way.
function Chat.PlainLine(text, tags)
    text = text:gsub("||", "\1")
        :gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|cn[^:]*:", ""):gsub("|r", "")
        :gsub("|H.-|h(.-)|h", "%1"):gsub("|T.-|t", ""):gsub("|A.-|a", ""):gsub("|[Ww]", "")
        :gsub("|K.-|k", function(token) return tags and tags[token] or "???" end)
        :gsub("\1", "|")
    return text
end

-- Copy Chat (the copy button in each window): a read-only window with a chat window's lines, all selected.
-- Lines the game keeps secret can't be read, so they're left out and the window says so.
function Chat:ShowCopyChat(chatFrame)
    local f = self.copyChatFrame
    if not f then
        f = CreateFrame("Frame", "FlareUI_CopyChat", UIParent, "BackdropTemplate")
        f:SetSize(640, 440)
        f:SetPoint("CENTER")
        f:SetFrameStrata("FULLSCREEN_DIALOG")
        f:SetToplevel(true)
        f:SetClampedToScreen(true)
        f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = LSM:Fetch("border", "Blizzard Tooltip"),
                        edgeSize = 16, insets = { left = 4, right = 4, top = 4, bottom = 4 } })
        f:SetBackdropColor(0, 0, 0, 0.95)
        f:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1)
        f:EnableMouse(true)
        f:SetMovable(true)
        f:RegisterForDrag("LeftButton")
        f:SetScript("OnDragStart", f.StartMoving)
        f:SetScript("OnDragStop", f.StopMovingOrSizing)

        f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        f.title:SetPoint("TOPLEFT", 14, -12)
        f.title:SetPoint("RIGHT", -34, 0)
        f.title:SetJustifyH("LEFT")
        f.title:SetWordWrap(false)
        f.note = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        f.note:SetPoint("BOTTOMLEFT", 14, 10)
        f.note:SetPoint("RIGHT", -14, 0)
        f.note:SetJustifyH("LEFT")
        local close = CreateFrame("Button", nil, f, "UIPanelCloseButton")
        close:SetPoint("TOPRIGHT", -2, -2)
        close:SetScript("OnClick", function() f:Hide() end)   -- (the template's own is refused in a fight)

        local scroll = CreateFrame("ScrollFrame", nil, f)
        scroll:SetPoint("TOPLEFT", 14, -34)
        scroll:SetPoint("BOTTOMRIGHT", -24, 28)
        f.scroll = scroll
        local box = CreateFrame("EditBox", nil, scroll)
        box:SetMultiLine(true)
        box:SetAutoFocus(false)
        box:SetMaxLetters(0)
        box:SetFontObject("ChatFontNormal")
        box:SetWidth(640 - 14 - 24)
        box:SetScript("OnEscapePressed", function() f:Hide() end)
        -- read-only: typing puts the lines back
        box:SetScript("OnTextChanged", function(self, userInput)
            if not userInput then return end
            self:SetText(f.text or "")
            self:HighlightText()
        end)
        scroll:SetScrollChild(box)
        f.box = box
        ns.SettingsPanel.AttachScrollLine(scroll, f)

        f:SetScript("OnHide", function()
            box:ClearFocus()
            PlaySound(SOUNDKIT.IG_MAINMENU_CLOSE)
        end)
        tinsert(UISpecialFrames, "FlareUI_CopyChat")
        self.copyChatFrame = f
    end

    local lines, hidden, tags = {}, 0, Chat.BattleTags()
    for i = 1, chatFrame:GetNumMessages() do
        local msg = chatFrame:GetMessageInfo(i)
        -- canaccessvalue first, before any other test
        if not canaccessvalue(msg) then
            hidden = hidden + 1
        elseif type(msg) == "string" then
            lines[#lines + 1] = Chat.PlainLine(msg, tags)
        end
    end
    f.text = table.concat(lines, "\n")
    -- a whisper window's name can be secret
    local windowName = canaccessvalue(chatFrame.name) and chatFrame.name or ""
    f.title:SetText(L["Copy Chat"] .. ": " .. windowName .. "  |cff808080" .. L["Ctrl+C to copy, Esc to close"] .. "|r")
    f.note:SetText(hidden > 0 and L["Some lines are left out: the game keeps them hidden."] or "")
    f.box:SetText(f.text)
    if not f:IsShown() then PlaySound(SOUNDKIT.IG_MAINMENU_OPEN) end
    f:Show()
    f:Raise()
    if not ns.IsGamepadUI() then f.box:SetFocus() end
    f.box:HighlightText()
    -- newest lines in view, once the box has its height
    C_Timer.After(0.05, function()
        if f:IsShown() then f.scroll:SetVerticalScroll(f.scroll:GetVerticalScrollRange() or 0) end
    end)
end

-- The plain stretches of a line get their addresses linked; a hyperlink (|H...|h...|h) is kept whole
function Lines.LinkAddresses(msg)
    if not msg:find("|H", 1, true) then return (msg:gsub("%S+", LinkAddress)) end
    local out, pos = {}, 1
    while true do
        local s, e = msg:find("|H.-|h.-|h", pos)
        if not s then break end
        out[#out + 1] = msg:sub(pos, s - 1):gsub("%S+", LinkAddress)
        out[#out + 1] = msg:sub(s, e)
        pos = e + 1
    end
    out[#out + 1] = msg:sub(pos):gsub("%S+", LinkAddress)
    return table.concat(out)
end

-- Registered once for the session (LinkUtil asserts on a second registration)
local function RegisterURLHandler()
    if LinkUtil.IsLinkHandlerRegistered("flareurl") then return end
    LinkUtil.RegisterLinkHandler("flareurl", function(link, text)
        ShowCopyBox((link and link:match("^flareurl:(.+)$")) or text)
    end)
end

-- Always on with the chat
function Chat:SetupCopyLinks()
    local db = GetDb()
    if not db then return end
    RegisterURLHandler()
end

--------------------------------------------------
-- 9. HOVER TOOLTIPS
-- Hovering a chat link shows its tooltip until the mouse leaves. Blizzard's chat frames announce
-- link hovers through EventRegistry, so no frame script is touched. Only links the game tooltip can
-- draw; secret links are left alone.
--------------------------------------------------
local HOVER_LINKS = {
    item = true, spell = true, enchant = true, quest = true, talent = true,
    achievement = true, currency = true, instancelock = true,
}
local hover = { owner = nil, registered = false }
-- the link tooltip sits beside the pointer, never under it: a tooltip that takes the mouse (another addon
-- gave it a click script) would take it from the link, which then hid and showed it every frame
hover.X, hover.Y = 16, 0

function hover.Enter(_, chatFrame, link)
    local db = GetDb()
    -- always on with the chat
    if not (db and db.enabled) then return end
    if not (canaccessvalue(link) and type(link) == "string") then return end
    local kind = link:match("^(%a+):")
    if not (kind and HOVER_LINKS[kind]) then return end
    GameTooltip:SetOwner(chatFrame, "ANCHOR_CURSOR_RIGHT", hover.X, hover.Y)
    if pcall(GameTooltip.SetHyperlink, GameTooltip, link) then
        GameTooltip:Show()
        hover.owner, hover.link = chatFrame, link
    else
        GameTooltip:Hide()
    end
end

function hover.Leave()
    if hover.owner and GameTooltip:IsOwned(hover.owner) then GameTooltip:Hide() end
    hover.owner, hover.link = nil, nil
end

-- Shift pressed or let go over a link: drawn again, so the item comparison comes and goes
-- as it does on a bag item (the chat window has no tooltip refresh of its own)
function hover.Modifier(key)
    if key ~= "LSHIFT" and key ~= "RSHIFT" then return end
    local owner, link = hover.owner, hover.link
    if not (owner and link and GameTooltip:IsShown() and GameTooltip:IsOwned(owner)) then return end
    hover.Enter(nil, owner, link)
end

-- Registered once for the session; the setting is read on every hover
function Chat:SetupHoverTooltips()
    if hover.registered or not (EventRegistry and EventRegistry.RegisterCallback) then return end
    hover.registered = true
    EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkEnter", hover.Enter, hover)
    EventRegistry:RegisterCallback("ChatFrame.OnHyperlinkLeave", hover.Leave, hover)
    hover.watch = CreateFrame("Frame")
    hover.watch:RegisterEvent("MODIFIER_STATE_CHANGED")
    hover.watch:SetScript("OnEvent", function(_, _, key) hover.Modifier(key) end)
    Chat.hover = hover
end

--------------------------------------------------
-- 10. TAB MENU AND DOCK
--------------------------------------------------
function Chat:SetupImprovements()
    local db = GetDb()
    if not db then return end

    Chat:SetupCopyLinks()
    Chat:SetupHoverTooltips()
    HookLineRewrite()
    Chat:UpdateInstanceBubbles()
    Chat:StyleHeaderButtons()
    DisableQuickJoinToasts()
    AnchorShardNotice()
    AnchorBNToast()
    if _G.TextToSpeechButton then _G.TextToSpeechButton:Hide(); _G.TextToSpeechButton:SetScript("OnShow", function(s) s:Hide() end) end
end

function Chat:OpenContextMenu(tabButton, chatFrame)
    -- in the Gamepad UI a menu opened from addon code hangs the client; Tab Settings (Y) has these
    if ns.IsGamepadUI() then return end

    -- New Window, Pop Out and Dock show and hide chat windows through Blizzard's dock: in a fight with
    -- the chat protected (Chat.DockProtected) addon code can't, so they are greyed out until it ends
    local function DockLocked() return InCombatLockdown() and (chatFrame:IsProtected() or Chat.DockProtected()) end

    MenuUtil.CreateContextMenu(tabButton, function(owner, rootDescription)
        -- (no Edit Mode entry: opened from a menu it runs as FlareUI's and taints Blizzard's stance bar)
        rootDescription:CreateButton(RENAME_CHAT_WINDOW, function()
            ns.ShowDialog("FLAREUI_RENAME_CHAT", nil, chatFrame)
        end)

        -- greyed out with all ten windows in use, as in Blizzard's menu
        local newWindow = rootDescription:CreateButton(NEW_CHAT_WINDOW, function()
            if DockLocked() then return end
            local baseName = L["New"]
            local name = baseName
            local count = 1
            while true do
                local exists = false
                for i = 1, NUM_CHAT_WINDOWS do
                    local f = _G["ChatFrame"..i]
                    if f and f.name == name and f:IsShown() then
                        exists = true; break
                    end
                end
                if not exists then break end
                name = baseName .. " " .. count
                count = count + 1
            end
            FCF_OpenNewWindow(name)
        end)
        if _G.FCF_CanOpenNewWindow then newWindow:SetEnabled(FCF_CanOpenNewWindow() and not DockLocked()) end

        -- Blizzard's own toggle and text: links off and no resizing, for the docked windows together
        if _G.FCF_SetExpandedUninteractable and _G.MAKE_UNINTERACTABLE and _G.MAKE_INTERACTABLE then
            rootDescription:CreateButton(chatFrame.isUninteractable and MAKE_INTERACTABLE or MAKE_UNINTERACTABLE, function()
                FCF_SetExpandedUninteractable(chatFrame, not chatFrame.isUninteractable)
            end)
        end

        -- Mute Tab: this window's tab never glows for new lines (the Combat Log's never does)
        if chatFrame ~= _G.ChatFrame2 then
            local muted = Chat.TabMuted(chatFrame)
            rootDescription:CreateButton(muted and L["Unmute Tab"] or L["Mute Tab"], function()
                Chat.SetTabMuted(chatFrame, not muted)
            end)
        end

        -- Font Size (FlareUI's own): this window's size, kept by FlareUI for this character
        -- (Chat.SetWindowFont). Never Blizzard's FCF_SetChatWindowFontSize or CHAT_FONT_HEIGHTS: Blizzard puts its
        -- own stored sizes back at login. First choice: follow Settings > Chat > Fonts (Chat Text).
        do
            local sizes = rootDescription:CreateButton(FONT_SIZE or L["Font Size"])
            local chatDb = GetDb()
            local _, shared = GetFontData(chatDb and chatDb.chatFont)
            local own = Chat.WindowFont(chatFrame)
            sizes:CreateRadio(L["Same as Chat Text"] .. " (" .. tostring(shared) .. ")", function() return own == nil end,
                function() Chat.SetWindowFont(chatFrame, nil) end, 0)
            ns.MenuDivider(sizes)
            for _, height in ipairs(Chat.FONT_SIZES) do
                sizes:CreateRadio(tostring(height), function(h) return h == own end, function(h)
                    Chat.SetWindowFont(chatFrame, h)
                end, height)
            end
        end

        ns.MenuDivider(rootDescription)

        rootDescription:CreateButton(L["Chat Settings"], function()
            if ns.SettingsPanel then ns.SettingsPanel:Open("ch") end
        end)

        rootDescription:CreateButton(L["Filter Settings"], function()
            if ChatConfigFrame then
                -- the window the dialog edits, as Blizzard's right click sets it (otherwise the dialog
                -- edits whichever window Blizzard last had; only this dialog reads it)
                _G.CURRENT_CHAT_FRAME_ID = chatFrame:GetID()
                ShowUIPanel(ChatConfigFrame)
            end
        end)

        if IsPopped(chatFrame) then
            ns.MenuDivider(rootDescription)
            local dockButton = rootDescription:CreateButton(L["Dock"], function()
                if not DockLocked() then Chat:DockWindow(chatFrame) end
            end)
            dockButton:SetEnabled(not DockLocked())
            -- not on a whisper window: Blizzard reuses those, and its own code reads the lock
            if not chatFrame.isTemporary then
                rootDescription:CreateButton(chatFrame.isLocked and UNLOCK_WINDOW or LOCK_WINDOW, function()
                    FCF_SetLocked(chatFrame, not chatFrame.isLocked)
                end)
            end
        elseif chatFrame:GetID() ~= 1 and chatFrame ~= _G.ChatFrame2 and not chatFrame.isTemporary then
            ns.MenuDivider(rootDescription)
            local popOut = rootDescription:CreateButton(L["Pop Out"], function()
                if not DockLocked() then Chat:PopOutWindow(chatFrame) end
            end)
            popOut:SetEnabled(not DockLocked())
        end

        if chatFrame:GetID() ~= 1 then
            ns.MenuDivider(rootDescription)
            -- as Blizzard closes it: a window's channels (and a whisper window's person) go back to
            -- the main window first; only other temporary windows (the pet battle log) just close
            local whisper = chatFrame.chatType == "WHISPER" or chatFrame.chatType == "BN_WHISPER"
            local label = whisper and CLOSE_CHAT_WHISPER_WINDOW or CLOSE_CHAT_WINDOW
            -- (a docked whisper window: only the tab's secure middle-click closes it cleanly, TabHit.SecureClose;
            -- a hidden name's can't be closed from here at all, Chat.WhisperHidden)
            local hidden = Chat.WhisperHidden(chatFrame) or (whisper and chatFrame.isTemporary and not IsPopped(chatFrame))
            local close = rootDescription:CreateButton(hidden and L["Middle-Click the Tab to Close"] or label, function()
                Chat.CloseWindow(chatFrame)
            end)
            if hidden then close:SetEnabled(false) end
        end
    end)
end

-- Blizzard's tab dock stays alive but out of sight. In the Gamepad UI its tabs are the tab bar (shown,
-- clickable, across the chat header; Tab Settings (Y) opens on them).
local function ParkDock(dock)
    dock:ClearAllPoints()
    local host = _G.ChatFrame1 and _G.ChatFrame1.FlareUI_Skin
    if ns.IsGamepadUI() and host then
        -- the Gamepad UI uses Blizzard's own tabs, clickable: a tab FlareUI selected from its own
        -- button leaves the game's chat state marked as an addon's, and closing a chat box with Esc
        -- then breaks the controller (ADDON FORBIDDEN SetPreferredGamepadInteractTarget)
        dock:SetPoint("TOPLEFT", host, "TOPLEFT", 0, 0)
        dock:SetPoint("TOPRIGHT", host, "TOPRIGHT", 0, 0)
        -- MEDIUM, as Blizzard's own undocked tabs are (FCF_UnDockFrame): at LOW the toplevel chat
        -- windows rise above the dock, so its tabs over the header would draw under the window's skin.
        -- Docked tabs take the dock's strata (FCFDock_UpdateTabs re-parents them on every update);
        -- the ones docked now are set too.
        dock:SetFrameStrata("MEDIUM")
        local scrollChild = dock.scrollFrame and dock.scrollFrame:GetScrollChild()
        for i = 1, NUM_CHAT_WINDOWS do
            local tab = _G["ChatFrame" .. i .. "Tab"]
            if tab and not Chat.DockBusy(tab) then
                tab:EnableMouse(true)
                local parent = tab:GetParent()
                if parent == dock or (scrollChild and parent == scrollChild) then tab:SetFrameStrata("MEDIUM") end
            end
        end
    else
        dock:SetFrameStrata("LOW")
        dock:SetPoint("BOTTOMLEFT", _G.UIParent, "BOTTOMLEFT", -10000, -10000)
    end
end

-- A dock or tab made protected (a protected frame tied to the chat) can't be moved, re-layered or
-- given the mouse in a fight ("Interface action failed because of an AddOn"): that is left for the
-- fight's end instead. Looks (alpha, colours) still apply.
function Chat.DockBusy(frame)
    if not (frame and InCombatLockdown() and frame:IsProtected()) then return false end
    local retry = Chat.dockRetry
    if not retry then
        retry = CreateFrame("Frame")
        Chat.dockRetry = retry
        retry:SetScript("OnEvent", function(self)
            self:UnregisterEvent("PLAYER_REGEN_ENABLED")
            if not GetDb() then return end
            Chat:KillGeneralDockManager()
            Chat:HideBlizzardTabs()
        end)
    end
    retry:RegisterEvent("PLAYER_REGEN_ENABLED")
    return true
end

function Chat:KillGeneralDockManager()
    local dock = _G.GeneralDockManager
    if dock and Chat.DockBusy(dock) then dock = nil end
    if dock then
        dock.FlareUI_Moving = true
        ParkDock(dock)
        dock.FlareUI_Moving = false
        if ns.IsGamepadUI() then
            if dock.overflowButton then dock.overflowButton:EnableMouse(false) end
        else
            dock:SetWidth(1); dock:SetHeight(1)
        end
        -- the Gamepad UI's tab bar is Blizzard's own tabs, which sit in this dock (at alpha 0 they would
        -- be clickable but invisible): hidden outside the Gamepad UI only. In the Gamepad UI the tabs
        -- fade with the chat (Chat:FadeApply).
        if ns.IsGamepadUI() and ns.FadeBlizzard then ns.FadeBlizzard(dock, Chat.KeyHides() and 0 or Chat.fadeAlpha or 1) else dock:SetAlpha(0) end
        dock:EnableMouse(false)
        dock:SetScript("OnUpdate", nil); dock:SetScript("OnEnter", nil); dock:SetScript("OnLeave", nil)

        if not dock.FlareUI_Hooked then
            Chat:SecureHook(dock, "SetPoint", function(frameParam)
                if not frameParam.FlareUI_Moving and not InCombatLockdown() then
                    frameParam.FlareUI_Moving = true
                    ParkDock(frameParam)
                    frameParam.FlareUI_Moving = false
                end
            end)
            dock.FlareUI_Hooked = true
        end
    end

    local scroll = _G.GeneralDockManagerScrollFrame
    if scroll and not Chat.DockBusy(scroll) then
        if not ns.IsGamepadUI() then scroll:SetWidth(1); scroll:SetHeight(1) end
        scroll:EnableMouse(false)
    end
end

--------------------------------------------------
-- 11. METER TAB
-- Blizzard's damage meter as a tab of the bar (Settings > Damage Meter > Meter Tab in the Chat). The
-- Damage Meter module keeps the meter in the main window and sets its alpha (DamageMeter.lua, METER
-- TAB IN THE CHAT); the chat draws the tab after the windows' tabs, hides the shown window's text
-- under the meter, lends the meter its fades and lights a tab whose lines it hides.
--------------------------------------------------
local meterUnread = {}   -- chat frame -> true: a line arrived while the Meter tab hid it

local function MeterTabAvailable()
    local dm = ns.DamageMeter
    return dm ~= nil and dm.ChatTabAvailable ~= nil and dm:ChatTabAvailable() or false
end

-- asked on every alpha step and every line: two fields, no call
function Chat:MeterTabActive()
    local dm = ns.DamageMeter
    return dm ~= nil and dm.chatTabActive == true and dm.chatTabApplied == true
end

local function SelectedDocked()
    local dock = _G.GeneralDockManager
    return (dock and FCFDock_GetSelectedWindow(dock)) or _G.ChatFrame1
end

-- The docked windows' text, and what goes with it, under the meter or back
local function SetDockedTextShown(shown)
    local dock = _G.GeneralDockManager
    local alpha = shown and 1 or 0
    for _, frame in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
        if not frame:IsForbidden() then
            if frame.FontStringContainer then frame.FontStringContainer:SetAlpha(alpha) end
            if frame.ScrollToBottomButton then frame.ScrollToBottomButton:SetAlpha(alpha) end
            -- under the meter the copy button would copy the hidden chat: it goes too
            if frame.FlareUI_CopyButton then frame.FlareUI_CopyButton:SetShown(shown and (GetDb() or {}).copyButton or false) end
        end
    end
    local bar = _G.CombatLogQuickButtonFrame_Custom
    if bar then bar:SetAlpha(alpha) end
end

-- With the chat fading (Visibility), the meter takes the mouse the window would see: the fader counts
-- a hover over it as one over the chat (Chat.MouseOverHeader, section 16).

-- Called by the Damage Meter module whenever the tab's state may have changed: a click, Visibility,
-- the options, Blizzard's switch. Its Refresh asks often, so an unchanged state is left alone.
function Chat:RefreshMeterTab()
    local db = GetDb()
    if not (db and db.enabled) then return end
    local dm = ns.DamageMeter
    local active = Chat:MeterTabActive()
    local fades = Chat.Fades(db)
    local ignore = dm ~= nil and dm.ChatTabIgnoresFade ~= nil and dm:ChatTabIgnoresFade()
    local state = (MeterTabAvailable() and 1 or 0) + (active and 2 or 0) + (fades and 4 or 0) + (ignore and 8 or 0)
    if state == self.meterTabState then return end
    self.meterTabState = state
    SetDockedTextShown(not active)
    if _G.FlareUI_ChatCopyHeader then Chat:StyleHeaderButtons() end
    if not active then wipe(meterUnread) end
    for _, cf in Windows() do
        if cf and cf.FlareUI_TabBar then Chat:UpdateCustomTabs(cf, db) end
    end
    -- Ignore Chat Fade: a faded window comes up with the tab (Chat.ChatWanted holds it)
    if active and fades and ignore then Chat:ShowChatFrame(SelectedDocked(), db) end
end

-- The Meter tab clicked (true) or a chat tab (false)
function Chat:SelectMeterTab(active)
    local dm = ns.DamageMeter
    if not (dm and dm.SetChatTab) then return end
    dm:SetChatTab(active)   -- comes back through RefreshMeterTab
    Chat:ShowChatFrame(SelectedDocked(), GetDb())
end

-- A line into the window the meter hides: its tab lights up until the chat is back
local function MarkUnread(chatFrame)
    for _, cf in Windows() do
        local bar = cf and cf.FlareUI_TabBar
        for _, btn in ipairs(bar and bar.buttons or {}) do
            if btn.chatFrame == chatFrame and btn:IsShown() then
                btn.isUnread = true
                btn.Text:SetAlpha(1)
            end
        end
    end
end

-- Mute Tab clears a window's meter mark too (Chat.SetTabMuted)
function Chat.ClearMeterUnread(chatFrame) meterUnread[chatFrame] = nil end

--------------------------------------------------
-- 12. TAB BAR
-- FlareUI's own tabs on the skin, one per docked window (a popped window has only its own).
--------------------------------------------------
-- Every docked window has its own tab bar (on its own skin), but they show one strip: one scroll
-- value for all of them, so a tab switch never lands on a bar scrolled somewhere else
Chat.tabScroll = 0
Chat.tabStylePass = 1   -- bumped by Apply: the tab buttons take the font again

local function DockedTabBars()
    local bars = {}
    local dock = _G.GeneralDockManager
    for _, frame in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
        if frame.FlareUI_TabBar then bars[#bars + 1] = frame.FlareUI_TabBar end
    end
    return bars
end

function Chat:SetTabScroll(value)
    Chat.tabScroll = math_max(0, value or 0)
    for _, bar in ipairs(DockedTabBars()) do
        -- (the range can be secret while addon restrictions are on: then only back to the start)
        local max = bar:GetHorizontalScrollRange()
        if canaccessvalue(max) then
            bar:SetHorizontalScroll(math_min(Chat.tabScroll, math_max(0, max or 0)))
        elseif Chat.tabScroll == 0 then
            bar:SetHorizontalScroll(0)
        end
        Chat.UpdateTabArrows(bar)
    end
end

-- OVERFLOW ARROWS: a tab scrolled out of the bar's view that glows (new lines, a whisper) shows
-- as an arrow at that end of the bar, with the same glow; a click scrolls to it. Blizzard's dock has its own
-- overflow button, which FlareUI's bar hides.
Chat.ARROW_TEXT = { left = "«", right = "»" }
function Chat.TabArrow(bar, side)
    local key = side == "left" and "FlareUI_ArrowLeft" or "FlareUI_ArrowRight"
    local arrow = bar[key]
    if not arrow then
        arrow = CreateFrame("Button", nil, bar:GetParent())
        arrow:SetSize(14, 24)
        arrow:SetFrameLevel(bar:GetFrameLevel() + 5)
        arrow.Text = arrow:CreateFontString(nil, "OVERLAY")
        arrow.Text:SetPoint("CENTER", 0, TAB_TEXT_Y)
        arrow:SetScript("OnClick", function(self) if self.target then Chat:SetTabScroll(self.target) end end)
        -- just inside the bar's end, over the cut-off tab there
        arrow:SetPoint(side == "left" and "LEFT" or "RIGHT", bar, side == "left" and "LEFT" or "RIGHT", 0, 0)
        bar[key] = arrow
    end
    return arrow
end
function Chat.UpdateTabArrows(bar)
    local scroll, width = bar:GetHorizontalScroll(), bar:GetWidth()
    if not (canaccessvalue(scroll) and canaccessvalue(width)) then return end
    local found = {}
    for _, btn in ipairs(bar.buttons or {}) do
        if btn:IsShown() and btn.ftLit and btn.ftLeft and btn.ftWidth then
            local left, right = btn.ftLeft, btn.ftLeft + btn.ftWidth
            if right > scroll + width + 1 and not found.right then
                found.right = { lit = btn.ftLit, target = right - width + 10 }
            elseif left < scroll - 1 then
                found.left = { lit = btn.ftLit, target = left - 10 }   -- (the nearest one: the last seen)
            end
        end
    end
    local db = GetDb()
    for _, side in ipairs({ "left", "right" }) do
        local want = found[side]
        local arrow = (want or bar[side == "left" and "FlareUI_ArrowLeft" or "FlareUI_ArrowRight"]) and Chat.TabArrow(bar, side)
        if arrow then
            if want then
                if db then ns.SetFont(arrow.Text, GetFontData(db.tabFont)) end
                arrow.Text:SetText(Chat.ARROW_TEXT[side])
                Chat.PaintTab(arrow.Text, false)
                arrow.Text:SetAlpha(1)
                arrow.target = want.target
                Chat.ShowUnreadDot(arrow, arrow.Text, true, want.lit.whisper, want.lit.color)
                arrow:Show()
            else
                Chat.ShowUnreadDot(arrow, arrow.Text, nil)
                arrow:Hide()
            end
        end
    end
end

-- The selected window's tab into view, on the bar now shown
function Chat:ScrollTabIntoView(chatFrame)
    local dock = _G.GeneralDockManager
    local shown = dock and FCFDock_GetSelectedWindow(dock)
    local bar = shown and shown.FlareUI_TabBar
    if not bar then return end
    for _, btn in ipairs(bar.buttons or {}) do
        if btn.chatFrame == chatFrame and btn:IsShown() then
            local left, right, barLeft = btn:GetLeft(), btn:GetRight(), bar:GetLeft()
            if not (canaccessvalue(left) and canaccessvalue(right) and canaccessvalue(barLeft)) then return end
            if not (left and right and barLeft) then return end
            local scroll = bar:GetHorizontalScroll()
            local width = bar:GetWidth()
            if not (canaccessvalue(scroll) and canaccessvalue(width)) then return end
            local tabLeft, tabRight = left - barLeft + scroll, right - barLeft + scroll
            if tabRight > scroll + width then
                Chat:SetTabScroll(tabRight - width + 10)
            elseif tabLeft < scroll then
                Chat:SetTabScroll(tabLeft - 10)
            end
            return
        end
    end
end

function Chat:CreateCustomTabBar(chatFrame)
    if not chatFrame.FlareUI_Skin then return end
    if chatFrame.FlareUI_TabBar then return end

    local scrollFrame = CreateFrame("ScrollFrame", nil, chatFrame.FlareUI_Skin)
    scrollFrame:SetHeight(24)
    scrollFrame:SetPoint("TOPLEFT", chatFrame.FlareUI_Skin, "TOPLEFT", 10, 0)
    scrollFrame:SetPoint("TOPRIGHT", chatFrame.FlareUI_Skin, "TOPRIGHT", -20, 0)
    Chat.SetHeaderStrata(scrollFrame, 200)

    local scrollChild = CreateFrame("Frame", nil, scrollFrame)
    scrollChild:SetHeight(24)
    scrollChild:SetWidth(1)
    scrollFrame:SetScrollChild(scrollChild)

    scrollFrame:EnableMouseWheel(true)
    scrollFrame:SetScript("OnMouseWheel", function(self, delta)
        local cur = self:GetHorizontalScroll()
        local max = self:GetHorizontalScrollRange()
        if not (canaccessvalue(cur) and canaccessvalue(max)) then return end   -- (hidden under restrictions)
        local step = 30
        local new = cur - (delta * step)
        if new < 0 then new = 0 end
        if new > max then new = max end
        -- a popped window's bar is its own; the docked bars move together
        if IsPopped(chatFrame) then self:SetHorizontalScroll(new) else Chat:SetTabScroll(new) end
    end)

    scrollFrame.buttons = {}
    scrollFrame.FlareUI_Child = scrollChild
    chatFrame.FlareUI_TabBar = scrollFrame
    chatFrame.FlareUI_TabChild = scrollChild
end

-- Reordering tabs by drag: a drop moves the window in Blizzard's dock list and FCF_SaveDock keeps
-- the order. General stays first, as in Blizzard's chat.
local TAB_MARKER_WIDTH, TAB_MARKER_HEIGHT = 2, 16

-- General leads the dock list and stays put. The Combat Log moves freely (Blizzard only docks it second
-- on a chat reset).
local function IsFixedWindow(frame)
    return frame == GeneralDockManager.primary
end

-- The Combat Log's filter buttons: a second header inside the window, under the tab row's separator,
-- with the text below it. Blizzard keeps them on the tab, which FlareUI hides, so they move to the
-- window. COMBAT_BAR_SPACE lowers the docked log and raises its skin by the same amount, so the skin
-- matches the other tabs' exactly.
local StyleCombatLogBar
function StyleCombatLogBar()
    local combatLog, bar = _G.ChatFrame2, _G.CombatLogQuickButtonFrame_Custom
    if not (combatLog and bar) then
        -- Blizzard_CombatLog loads on demand
        if not Chat.combatBarWait then
            Chat.combatBarWait = CreateFrame("Frame")
            Chat.combatBarWait:RegisterEvent("ADDON_LOADED")
            Chat.combatBarWait:SetScript("OnEvent", function(self)
                if not _G.CombatLogQuickButtonFrame_Custom then return end
                self:UnregisterAllEvents()
                StyleCombatLogBar()
            end)
        end
        return
    end
    if bar:GetParent() ~= combatLog then
        local shown = combatLog:IsShown()
        bar:SetParent(combatLog)
        bar:SetShown(shown)   -- shown and hidden with the window from here on (Blizzard's own hooks)
    end
    bar:SetHeight(COMBAT_BAR_HEIGHT)
    bar:ClearAllPoints()
    bar:SetPoint("BOTTOMLEFT", combatLog, "TOPLEFT", -COMBAT_BAR_INSET, COMBAT_BAR_TEXT_GAP)
    bar:SetPoint("BOTTOMRIGHT", combatLog, "TOPRIGHT", COMBAT_BAR_INSET, COMBAT_BAR_TEXT_GAP)
    bar:SetFrameLevel((combatLog:GetFrameLevel() or 1) + 5)
    if ns.IsGamepadUI() then ns.IgnorePadNav(bar) end
    -- Blizzard's arrow for filters that don't fit: taller than the bar, so centred on it
    local more = _G.CombatLogQuickButtonFrame_CustomAdditionalFilterButton
    if more then
        more:ClearAllPoints()
        more:SetPoint("RIGHT", bar, "RIGHT", -2, 0)
    end

    -- the edit box's look, shorter: same border and black fill, in place of Blizzard's dark strip
    local db = GetDb()
    if not db then return end
    local strip = _G.CombatLogQuickButtonFrame_CustomTexture
    if strip then strip:SetAlpha(0) end
    local bg = bar.FlareUI_Backdrop
    if not bg then
        bg = CreateFrame("Frame", nil, bar, "BackdropTemplate")
        bar.FlareUI_Backdrop = bg
        bg:SetAllPoints()
    end
    bg:SetFrameLevel(bar:GetFrameLevel())   -- under the buttons
    local edgeFile = GetBorderFile(db)
    -- a thick border's corners would overlap at this height
    local edgeSize = math_min(ns.BorderEdgeSize(edgeFile, BORDER_SIZE), COMBAT_BAR_HEIGHT / 2)
    local inset = BORDER_INSET
    bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = edgeFile, tile = true, tileSize = 16, edgeSize = edgeSize, insets = { left = inset, right = inset, top = inset, bottom = inset } })
    bg:SetBackdropColor(0, 0, 0, db.editBoxOpacity or 1)
    bg:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1)
end

-- Blizzard re-lays a docked log on every dock update, by the bar's height: back to FlareUI's space
local function KeepCombatLogBelowBar()
    local combatLog = _G.ChatFrame2
    if not combatLog or combatLog:IsForbidden() then return end
    local target = -COMBAT_BAR_SPACE
    if not combatLog.FlareUI_HeightHooked then
        combatLog.FlareUI_HeightHooked = true
        local restoring
        hooksecurefunc(combatLog, "SetPoint", function(self, point, relativeTo, relativePoint, x, y)
            if restoring or point ~= "TOPLEFT" or not self.isDocked or type(y) ~= "number" or y == target then return end
            restoring = true
            self:SetPoint(point, relativeTo, relativePoint, x, target)
            restoring = false
        end)
    end
    if not combatLog.isDocked then return end
    for i = 1, combatLog:GetNumPoints() do
        local point, relativeTo, relativePoint, x, y = combatLog:GetPoint(i)
        if point == "TOPLEFT" then
            if y ~= target then combatLog:SetPoint(point, relativeTo, relativePoint, x, target) end
            return
        end
    end
end

-- an unselected tab's text at rest; hovering lifts it to 1
local TAB_IDLE_ALPHA = 0.6
local SECRET_TAB_WIDTH = 90   -- Blizzard's own docked width for these tabs

-- UNREAD MARKER: Blizzard's own new-message glow behind the name of a tab with lines you haven't seen
-- (another tab was selected when they came), pulsing softly. It goes when the tab is selected. On
-- FlareUI's tab bar, and on Blizzard's tabs in the Gamepad UI.
-- (fields, not locals: the file is near the main chunk's 200 locals)
Chat.unread = {}   -- chat frame -> true
-- the bronze glow's strength (no line colour known); it pulses between full and half of it
Chat.UNREAD_GLOW_ALPHA = 0.12
Chat.UNREAD_GLOW = "Interface\\ChatFrame\\ChatFrameTab-NewMessage"
-- GLOW COLOURS: the glow takes the colour the chat draws the newest line that lit it in (Blizzard's
-- chat colours: guild green, party blue, whisper pink, each channel its own), so a glance tells which
-- kind came. A coloured glow needs more strength than the bronze one to be seen.
Chat.UNREAD_GLOW_COLOR_ALPHA = 0.3
Chat.unreadColor = {}   -- chat frame -> { r, g, b } of the newest line that lights its tab

-- Keeps a line's colour as its window's glow colour; true when it changed. The line's own colour
-- (AddMessage's r, g, b), else its chat type's (CHAT_MSG_GUILD -> ChatTypeInfo.GUILD).
function Chat.SetUnreadColor(frame, r, g, b, event)
    if not (canaccessallvalues(r, g, b) and type(r) == "number" and type(g) == "number" and type(b) == "number") then
        local info = event ~= nil and canaccessvalue(event) and type(event) == "string" and ChatTypeInfo[event:sub(10)]
        if not (info and info.r) then return false end
        r, g, b = info.r, info.g, info.b
    end
    local c = Chat.unreadColor[frame]
    if c and c.r == r and c.g == g and c.b == b then return false end
    if not c then c = {}; Chat.unreadColor[frame] = c end
    c.r, c.g, c.b = r, g, b
    return true
end

-- TAB GLOW: chat.unreadGlow picks which kinds of lines light a tab (toggles; nothing ticked, "none",
-- lights none), and Mute Tab on a tab's right click keeps one window's tab dark whatever comes
-- (chat.mutedTabs[window ID] = true; cleared when the window closes, as Blizzard reuses the ID).
-- The kinds: Chat.GLOW_KIND (section 18).
Chat.GLOW_ALL = "say,yell,party,raid,guild,whisper,channel"

function Chat.GlowKindOn(db, kind)
    if not kind then return false end
    local value = db and db.unreadGlow
    if value == nil then value = Chat.GLOW_ALL end
    return ns.Conditions.Set(value)[kind] == true
end

function Chat.TabMuted(frame, db)
    if frame and frame.GetID and Chat.IsTemporaryWindow(frame:GetID()) then return frame.FlareUI_Muted == true end
    db = db or GetDb()
    local muted = db and db.mutedTabs
    return muted ~= nil and frame ~= nil and muted[frame:GetID()] == true
end

-- muting clears the tab's glow at once
function Chat.SetTabMuted(frame, on)
    local db = GetDb()
    if not (db and frame) then return end
    -- a whisper window's Mute is for this session only: its ID is the next session's first whisper
    if Chat.IsTemporaryWindow(frame:GetID()) then
        frame.FlareUI_Muted = on and true or nil
        if on then
            Chat.unread[frame] = nil
            if Chat.ClearMeterUnread then Chat.ClearMeterUnread(frame) end
        end
        Chat.UnreadChangedSoon()
        return
    end
    if on then
        db.mutedTabs = db.mutedTabs or {}
        db.mutedTabs[frame:GetID()] = true
        Chat.unread[frame] = nil
        if Chat.ClearMeterUnread then Chat.ClearMeterUnread(frame) end
    elseif db.mutedTabs then
        db.mutedTabs[frame:GetID()] = nil
    end
    Chat.UnreadChangedSoon()
end

-- whether this line into this window may light its tab: not muted, its kind ticked
function Chat.LineGlows(chatFrame, typeID, db, event)
    if Chat.TabMuted(chatFrame, db) then return false end
    return Chat.GlowKindOn(db, Chat.LineKind(typeID, event))
end

-- Blizzard's own alert flash (whispers): glows only with Whispers ticked, never on a muted tab
function Chat.FlashGlows(frame, db)
    return not Chat.TabMuted(frame, db) and Chat.GlowKindOn(db, "whisper")
end

function Chat.UnreadGlow(owner, text)
    local glow = owner.FlareUI_UnreadGlow
    if not glow then
        glow = owner:CreateTexture(nil, "BACKGROUND", nil, 7)
        glow:SetTexture(Chat.UNREAD_GLOW)
        glow:SetBlendMode("ADD")
        local pulse = glow:CreateAnimationGroup()
        pulse:SetLooping("BOUNCE")
        local fade = pulse:CreateAnimation("Alpha")
        fade:SetFromAlpha(1)
        fade:SetToAlpha(0.5)
        fade:SetDuration(0.9)
        fade:SetSmoothing("IN_OUT")
        glow.pulse = pulse
        owner.FlareUI_UnreadGlow = glow
    end
    -- under the name, a little wider than it, as Blizzard's tabs draw it
    glow:ClearAllPoints()
    glow:SetPoint("BOTTOMLEFT", text, "BOTTOMLEFT", -6, -4)
    glow:SetPoint("TOPRIGHT", text, "TOPRIGHT", 6, 0)
    return glow
end

-- shown: nil hides; color: the newest line's colour (GLOW COLOURS); whisper: pink for Blizzard's
-- whisper alert with no line of its own; neither: FlareUI's bronze
function Chat.ShowUnreadDot(owner, text, shown, whisper, color)
    if not shown then
        local glow = owner.FlareUI_UnreadGlow
        if glow then glow.pulse:Stop(); glow:Hide() end
        return
    end
    local glow = Chat.UnreadGlow(owner, text)
    if color then
        glow:SetVertexColor(color.r, color.g, color.b, Chat.UNREAD_GLOW_COLOR_ALPHA)
    elseif whisper then
        local c = ChatTypeInfo[whisper] or ChatTypeInfo.WHISPER
        glow:SetVertexColor(c.r or 1, c.g or 0.5, c.b or 1, Chat.UNREAD_GLOW_COLOR_ALPHA)
    else
        -- FlareUI's bronze (the selected tab's colour), not Blizzard's yellow
        glow:SetVertexColor(TAB_ACTIVE_COLOR.r, TAB_ACTIVE_COLOR.g, TAB_ACTIVE_COLOR.b, Chat.UNREAD_GLOW_ALPHA)
    end
    glow:Show()
    if not glow.pulse:IsPlaying() then glow.pulse:Play() end
end

-- the whisper colour a window's dot takes: its own type for a whisper window, WHISPER for an alert
function Chat.UnreadWhisper(frame, flashing)
    if frame.chatType == "BN_WHISPER" then return "BN_WHISPER" end
    if frame.chatType == "WHISPER" or flashing then return "WHISPER" end
end

-- one tab redraw per frame, however many lines came in it
function Chat.UnreadChangedSoon()
    if Chat.unreadPending then return end
    Chat.unreadPending = true
    C_Timer.After(0, function()
        Chat.unreadPending = nil
        local db = GetDb()
        if not (db and db.enabled) then return end
        for _, cf in Windows() do
            if cf and cf.FlareUI_TabBar then Chat:UpdateCustomTabs(cf, db) end
        end
    end)
end

-- GAMEPAD TAB LOOK. The Gamepad UI keeps Blizzard's own tabs as the tab bar (LB / RB, Tab Settings
-- (Y) and a pad press select a window the game's own way; FlareUI's tab bar and its right-click menus
-- stay off there). They wear FlareUI's tab look instead of Blizzard's grey boxes: their art is
-- see-through (region alpha 0, which Blizzard's Show / Hide / SetVertexColor never touch), Blizzard's
-- alert glow and new-message flash draw nothing (FlareUI's unread glow takes their place), and the
-- name is painted as FlareUI's tabs are (bronze when selected, dim grey at rest, full strength while
-- it glows). Looks only: no tab is moved, re-parented or given new clicks.
Chat.TAB_ART = { "Left", "Middle", "Right", "ActiveLeft", "ActiveMiddle", "ActiveRight",
    "HighlightLeft", "HighlightMiddle", "HighlightRight" }

function Chat.StripBlizzardTab(tab)
    if tab.FlareUI_Stripped then return end
    tab.FlareUI_Stripped = true
    for _, key in ipairs(Chat.TAB_ART) do
        local tex = tab[key]
        if tex and tex.SetAlpha then tex:SetAlpha(0) end
    end
    -- the glow's flash animates its own alpha, so it loses its picture instead
    if tab.glow and tab.glow.SetTexture then tab.glow:SetTexture(nil) end
    local name = tab:GetName()
    local flash = name and _G[name .. "Flash"]
    if flash and flash.GetRegions then
        for _, region in ipairs({ flash:GetRegions() }) do
            if region.SetAlpha then region:SetAlpha(0) end
        end
    end
end

-- Gamepad UI: Blizzard's tabs are the bar, so they carry the glow and FlareUI's tab colours
function Chat.UpdateBlizzardTabDots()
    local dock = _G.GeneralDockManager
    local selected = dock and FCFDock_GetSelectedWindow(dock)
    local db = GetDb()
    local pad = ns.IsGamepadUI()
    for _, frame in Windows() do
        local tab = frame and not frame:IsForbidden() and _G[frame:GetName() .. "Tab"]
        local text = tab and not tab:IsForbidden() and tab:GetFontString()
        if text then
            local seen = frame == selected or (IsPopped(frame) and frame:IsShown())
            if seen or Chat.TabMuted(frame, db) then Chat.unread[frame] = nil end
            local flashing = not seen and Chat.FlashGlows(frame, db) and tab.glow and tab.glow:IsShown() or nil
            local shown = not seen and (Chat.unread[frame] or flashing) and pad
            if pad and db then
                Chat.StripBlizzardTab(tab)
                Chat.PaintTab(text, seen)
                if flashing then
                    -- a whisper alert: the name in the whisper colour, as on FlareUI's tabs
                    local w = ChatTypeInfo[frame.chatType == "BN_WHISPER" and "BN_WHISPER" or "WHISPER"]
                    text:SetTextColor(w.r or 1, w.g or 0.5, w.b or 1, 1)
                end
                if shown then text:SetAlpha(1) end
            end
            Chat.ShowUnreadDot(tab, text, shown, Chat.UnreadWhisper(frame, flashing), Chat.unread[frame] and Chat.unreadColor[frame] or nil)
        end
    end
end

-- A tab's text, selected or at rest (also the settings previews' sample tabs)
function Chat.PaintTab(text, selected)
    local c = selected and TAB_ACTIVE_COLOR or TAB_INACTIVE_COLOR
    text:SetTextColor(c.r, c.g, c.b, c.a)
    text:SetAlpha(selected and 1 or TAB_IDLE_ALPHA)
end

local function CursorX(region)
    return GetCursorPosition() / region:GetEffectiveScale()
end

-- The visible tab the dragged one would land in front of (nil = after the last), for this cursor x
local function TabDropTarget(scrollFrame, x)
    for _, btn in ipairs(scrollFrame.buttons) do
        if btn:IsShown() then
            local left, right = btn:GetLeft(), btn:GetRight()
            if left and right and x < (left + right) / 2 then return btn end
        end
    end
end

local function LastShownTab(scrollFrame)
    local last
    for _, btn in ipairs(scrollFrame.buttons) do
        if btn:IsShown() then last = btn end
    end
    return last
end

local function UpdateTabMarker(scrollFrame)
    local marker, dragged = scrollFrame.dropMarker, scrollFrame.draggedTab
    if not (marker and dragged) then return end
    local target = TabDropTarget(scrollFrame, CursorX(scrollFrame))
    if target and IsFixedWindow(target.chatFrame) then
        target = nil
        for _, btn in ipairs(scrollFrame.buttons) do
            if btn:IsShown() and not IsFixedWindow(btn.chatFrame) then target = btn break end
        end
    end
    marker:ClearAllPoints()
    if target then
        marker:SetPoint("RIGHT", target, "LEFT", -1, 0)
    else
        marker:SetPoint("LEFT", LastShownTab(scrollFrame), "RIGHT", 1, 0)
    end
    marker:Show()
end

-- THE SAVED ORDER. At login the game docks the windows by ID, each at its saved place in a list that does not hold
-- the later IDs yet, so an order with a high ID in front of a low one came back changed. Each window's saved place is
-- therefore the one it must be put in at that moment: behind the windows with a lower ID that stand in front of it.
-- After every save of the game's (FCF_SaveDock) and once as the chat loads.
function Chat.SaveDockOrder()
    local list = GeneralDockManager and GeneralDockManager.DOCKED_CHAT_FRAMES
    if not (list and SetChatWindowDocked) then return end
    for i = 1, #list do
        local id, place = list[i]:GetID(), 1
        for j = 1, i - 1 do
            if list[j]:GetID() < id then place = place + 1 end
        end
        if place ~= i then SetChatWindowDocked(id, place) end
    end
end

-- Moves a docked window in front of `before` (or to the end) and saves the new order
local function MoveDockedWindow(frame, before)
    local dock = GeneralDockManager
    local list = dock and dock.DOCKED_CHAT_FRAMES
    if not list or IsFixedWindow(frame) then return end
    local from = tIndexOf(list, frame)
    if not from then return end
    table.remove(list, from)
    local to = before and tIndexOf(list, before) or (#list + 1)
    if to < 2 then to = 2 end       -- never in front of General
    table.insert(list, to, frame)
    if to == from then return end
    dock.isDirty = true
    FCF_SaveDock()
    FCFDock_UpdateTabs(dock)
end

local function OnTabDragStart(self)
    local scrollFrame = self.scrollFrame
    -- a popped window's tab is its handle
    if IsPopped(self.chatFrame) then
        Chat:StartMovingWindow(self.chatFrame)
        return
    end
    if not scrollFrame or IsFixedWindow(self.chatFrame) then return end
    if not scrollFrame.dropMarker then
        local marker = scrollFrame.FlareUI_Child:CreateTexture(nil, "OVERLAY")
        marker:SetSize(TAB_MARKER_WIDTH, TAB_MARKER_HEIGHT)
        local c = ns.BORDER_COLOR
        marker:SetColorTexture(c.r, c.g, c.b, 1)
        scrollFrame.dropMarker = marker
    end
    scrollFrame.draggedTab = self
    self:SetAlpha(0.5)
    scrollFrame:SetScript("OnUpdate", UpdateTabMarker)
end

local function OnTabDragStop(self)
    if self.chatFrame and self.chatFrame.FlareUI_Moving then
        Chat:StopMovingWindow(self.chatFrame)
        -- the release that ends a drag also clicks the tab
        self.justDragged = true
        C_Timer.After(0, function() self.justDragged = nil end)
        return
    end
    local scrollFrame = self.scrollFrame
    if not (scrollFrame and scrollFrame.draggedTab == self) then return end
    scrollFrame:SetScript("OnUpdate", nil)
    scrollFrame.dropMarker:Hide()
    scrollFrame.draggedTab = nil
    self:SetAlpha(1)
    -- the release that ends a drag also clicks the tab; that click is not a selection
    self.justDragged = true
    C_Timer.After(0, function() self.justDragged = nil end)
    local target = TabDropTarget(scrollFrame, CursorX(scrollFrame))
    if target == self then return end
    MoveDockedWindow(self.chatFrame, target and target.chatFrame)
end

-- SECURE TAB CLICKS. FCF_Tab_OnClick called from addon code taints the dock's selected window, so
-- Blizzard's own dock update (a whisper window opening, a tab switch) later runs tainted in a fight
-- and its ChatFrame1:Hide is blocked: chat vanishes until /reload. (The chat window is protected only
-- when a protected frame is tied to it, such as an Edit Mode frame snapped to it.) Each docked tab has
-- an invisible secure button over it that clicks Blizzard's real tab, so the switch runs as Blizzard's
-- code. The boxes sit on UIParent at fixed spots (anchored to the tab bar they would make it
-- protected), move only out of combat, and pass hover, drag and right click on to the FlareUI tab
-- under them.
local TabHit = { bars = {} }

TabHit.OVER = { BACKGROUND = "LOW", LOW = "MEDIUM", MEDIUM = "HIGH", HIGH = "DIALOG", DIALOG = "FULLSCREEN" }
function TabHit.StrataOver(strata) return TabHit.OVER[strata] or strata end

local function TabSwitchAllowed(btn)
    return btn and btn.realTab and btn.chatFrame and not btn.justDragged and not IsPopped(btn.chatFrame)
        and not (_G.EditModeManagerFrame and _G.EditModeManagerFrame:IsShown())
end

-- What a selection does besides Blizzard's switch
local function AfterTabSwitch(btn)
    if Chat:MeterTabActive() then Chat:SelectMeterTab(false) end
    local picked = btn.chatFrame
    C_Timer.After(0.01, function()
        local chatDb = GetDb()
        if chatDb then Chat:UpdateCustomTabs(_G.ChatFrame1, chatDb) end
        -- the picked tab into view if it is cut off, on the bar now shown
        C_Timer.After(0.02, function() Chat:ScrollTabIntoView(picked) end)
    end)
end

local function DockProtected()
    local dock = _G.GeneralDockManager
    for _, frame in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
        if frame:IsProtected() then return true end
    end
    return false
end
Chat.DockProtected = DockProtected   -- (for the tab menu, defined before it)

-- A tab with no box over it (made in a fight): the addon-code switch, after the fight if the chat
-- window is protected now
function TabHit.Fallback(btn, button)
    if InCombatLockdown() and DockProtected() then
        -- the window already on screen (the Meter tab may be over it): nothing of Blizzard's to switch
        if FCFDock_GetSelectedWindow(_G.GeneralDockManager) == btn.chatFrame then
            AfterTabSwitch(btn)
        else
            TabHit.pending = btn
        end
        return
    end
    _G.FCF_Tab_OnClick(btn.realTab, button)
    AfterTabSwitch(btn)
end

-- The tab on screen under a box: after a switch in a fight, the shown window's own bar has it
function TabHit.Under(hit)
    local btn = hit.tab
    if not btn or btn:IsVisible() then return btn end
    for bar in pairs(TabHit.bars) do
        if bar.FlareUI_Docked and bar:IsVisible() then
            for _, other in ipairs(bar.buttons) do
                if other.realTab == btn.realTab and other:IsVisible() then return other end
            end
        end
    end
    return btn
end

-- A tab with a box lets the mouse through to it, so it doesn't matter which of the two is
-- on top: the bar goes up a layer with the Meter tab as a fight starts, where the box can't follow
TabHit.boxed = {}   -- [Blizzard's tab] = true while a box lies over it
function TabHit.LetThrough(btn)
    btn:EnableMouse(not (btn.scrollFrame.FlareUI_Docked and btn.realTab and TabHit.boxed[btn.realTab]))
end

-- A whisper window whose person the game hides from addons (its name is secret, its lists can't be read). Blizzard's
-- FCF_PopInWindow and FCF_Close both look that name up, so from addon code they stop half-way: the window would stay
-- registered, and that person's next whispers would go to a window off screen.
function Chat.WhisperHidden(chatFrame)
    if not (chatFrame and (chatFrame.chatType == "WHISPER" or chatFrame.chatType == "BN_WHISPER")) then return false end
    local function Locked(list) return type(list) == "table" and not canaccesstable(list) end
    local main = _G.DEFAULT_CHAT_FRAME
    return not canaccessvalue(chatFrame.chatTarget) or Locked(chatFrame.privateMessageList)
        or Locked(main and main.excludePrivateMessageList)
end

-- Middle-click on a docked temporary window's tab: the box clicks Blizzard's own tab, which closes it as Blizzard's code.
-- Every one, not only a hidden name's: FCF_Close from addon code wrote the window's inUse, and Blizzard reuses
-- that window for the next whisper, read from there on as FlareUI's ("accessIDs" error, the whisper lost).
function TabHit.SecureClose(btn)
    local frame = btn and btn.realTab and btn.chatFrame
    return frame and frame.isTemporary and not IsPopped(frame) and "click" or nil
end

local function HitPreClick(self)
    if InCombatLockdown() then return end
    local btn = self.tab
    self:SetAttribute("clickbutton", btn and btn.realTab or nil)
    self:SetAttribute("type1", TabSwitchAllowed(btn) and "click" or nil)
    self:SetAttribute("type3", TabHit.SecureClose(btn))
end

-- Closes a chat window as Blizzard does: a window's channels (and a whisper window's person) go back to
-- the main window first; only other temporary windows (the pet battle log) just close. In a fight a
-- protected chat (a protected frame tied to it) can't be hidden from addon code: the window would stay
-- drawn over the main chat until /reload. It closes when the fight ends instead.
-- plain: FCF_Close only, as the whisper tab's middle-click
function Chat.CloseWindow(chatFrame, plain)
    if not chatFrame or Chat.WhisperHidden(chatFrame) then return end
    if InCombatLockdown() and (chatFrame:IsProtected() or DockProtected()) then
        local wait = Chat.closeAfterFight
        if not wait then
            wait = CreateFrame("Frame")
            wait.frames = {}
            Chat.closeAfterFight = wait
            wait:SetScript("OnEvent", function(self)
                self:UnregisterEvent("PLAYER_REGEN_ENABLED")
                local frames = self.frames
                self.frames = {}
                for frame, want in pairs(frames) do
                    -- (a whisper window Blizzard already closed or gave to someone else stays)
                    if frame:IsShown() and frame.inUse ~= false and not Chat.WhisperHidden(frame)
                        and want.target == (frame.chatTarget or false) then
                        Chat.CloseWindow(frame, want.plain)
                    end
                end
            end)
        end
        wait.frames[chatFrame] = { target = chatFrame.chatTarget or false, plain = plain }
        wait:RegisterEvent("PLAYER_REGEN_ENABLED")
        return
    end
    local whisper = chatFrame.chatType == "WHISPER" or chatFrame.chatType == "BN_WHISPER"
    if plain or (chatFrame.isTemporary and not whisper) then
        if _G.FCF_Close then _G.FCF_Close(chatFrame) end
    elseif _G.FCF_PopInWindow then
        _G.FCF_PopInWindow(chatFrame)
    end
end

-- Middle-click on a whisper tab closes it (a hidden name's is closed by the box's secure click: TabHit.SecureClose)
function TabHit.CloseWhisper(btn)
    local frame = btn and btn.chatFrame
    if frame and frame.isTemporary then Chat.CloseWindow(frame, true) end
end

local function HitPostClick(self, button)
    local btn = TabHit.Under(self)
    if not btn then return end
    if not btn:IsVisible() then
        -- in a fight, after a switch: the box is the window's before it (they share one place), and the
        -- secure click has switched
        if InCombatLockdown() and button == "LeftButton" and self:GetAttribute("type1") == "click" then AfterTabSwitch(btn) end
        return
    end
    if button == "MiddleButton" then
        -- (Blizzard's own tab click closed it already: TabHit.SecureClose)
        if self:GetAttribute("type3") ~= "click" then TabHit.CloseWhisper(btn) end
    elseif button == "RightButton" then
        Chat:OpenContextMenu(btn, btn.chatFrame)
    elseif self:GetAttribute("type1") == "click" and TabSwitchAllowed(btn) then
        AfterTabSwitch(btn)
    end
end

local function HitFor(scrollFrame, index)
    local hits = scrollFrame.FlareUI_Hits
    if not hits then
        hits = {}
        scrollFrame.FlareUI_Hits = hits
    end
    if hits[index] or InCombatLockdown() then return hits[index] end
    local hit = CreateFrame("Button", nil, UIParent, "SecureActionButtonTemplate")
    hit:SetFrameStrata(TabHit.StrataOver(scrollFrame:GetFrameStrata()))
    hit:SetFrameLevel(0)
    hit:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
    hit:RegisterForDrag("LeftButton")
    hit:SetAttribute("useOnKeyDown", false)
    hit:SetScript("PreClick", HitPreClick)
    hit:SetScript("PostClick", HitPostClick)
    hit:SetScript("OnEnter", function(self)
        local btn = TabHit.Under(self)
        local f = btn and btn:IsVisible() and btn:GetScript("OnEnter")
        if f then f(btn) end
    end)
    hit:SetScript("OnLeave", function(self)
        local btn = TabHit.Under(self)
        local f = btn and btn:GetScript("OnLeave")
        if f then f(btn) end
    end)
    hit:SetScript("OnDragStart", function(self) if self.tab and self.tab:IsVisible() then OnTabDragStart(self.tab) end end)
    hit:SetScript("OnDragStop", function(self) if self.tab then OnTabDragStop(self.tab) end end)
    hit:Hide()
    hits[index] = hit
    return hit
end

-- Puts every box over its tab, cut to the part of the tab the bar shows. Out of combat only.
function TabHit.Sync()
    -- (PLAYER_REGEN_ENABLED syncs again after the fight)
    if InCombatLockdown() then return end
    local uiScale = UIParent:GetEffectiveScale()
    local boxed = wipe(TabHit.boxed)
    for scrollFrame in pairs(TabHit.bars) do
        local barShown = scrollFrame.FlareUI_Docked and scrollFrame:IsVisible() and not ns.IsGamepadUI()
        local sl, sr, bottom = scrollFrame:GetLeft(), scrollFrame:GetRight(), scrollFrame:GetBottom()
        -- a place the game hides from addons: no boxes, the FlareUI tabs take the clicks
        if not canaccessallvalues(sl, sr, bottom) then barShown, sl, bottom = false, nil, nil end
        local ss = scrollFrame:GetEffectiveScale()
        local count = math_max(#scrollFrame.buttons, scrollFrame.FlareUI_Hits and #scrollFrame.FlareUI_Hits or 0)
        for i = 1, count do
            local btn = scrollFrame.buttons[i]
            local wanted = barShown and sl and btn and btn:IsShown() and btn.realTab
            local hit = wanted and HitFor(scrollFrame, i) or (scrollFrame.FlareUI_Hits and scrollFrame.FlareUI_Hits[i])
            if hit then
                local placed = false
                if wanted then
                    local bl, br, bb, bt = btn:GetLeft(), btn:GetRight(), btn:GetBottom(), btn:GetTop()
                    if canaccessallvalues(bl, br, bb, bt) and bl and br and bb and bt then
                        local bs = btn:GetEffectiveScale()
                        local left, right = math_max(bl * bs, sl * ss), math_min(br * bs, sr * ss)
                        if right - left >= 4 then
                            -- over the tab bar's layer as it is now: the bar moves to
                            -- the meter's layer with the Meter tab (Chat.ApplyHeaderStrata), and a box
                            -- left under it sent clicks to the FlareUI tab, whose switch waits out a fight
                            -- one layer up, at its bottom: a click on the chat raises the whole
                            -- window (toplevel) over boxes on its own layer, which can't follow in a fight
                            hit:SetFrameStrata(TabHit.StrataOver(scrollFrame:GetFrameStrata()))
                            hit:SetFrameLevel(0)
                            hit.tab = btn
                            hit:SetAttribute("clickbutton", btn.realTab)
                            hit:SetAttribute("type1", "click")
                            hit:SetAttribute("type3", TabHit.SecureClose(btn))
                            hit:ClearAllPoints()
                            hit:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left / uiScale, bb * bs / uiScale)
                            hit:SetSize((right - left) / uiScale, (bt - bb) * bs / uiScale)
                            hit:Show()
                            placed = true
                            boxed[btn.realTab] = true
                        end
                    end
                end
                if not placed then
                    hit:Hide()
                    hit.tab = nil
                end
            end
        end
        scrollFrame.FlareUI_HitLeft, scrollFrame.FlareUI_HitBottom = sl, bottom
    end
    for scrollFrame in pairs(TabHit.bars) do
        for _, btn in ipairs(scrollFrame.buttons) do TabHit.LetThrough(btn) end
    end
end

function TabHit.SyncSoon()
    if TabHit.queued then return end
    TabHit.queued = true
    C_Timer.After(0, function()
        TabHit.queued = false
        TabHit.Sync()
    end)
end
Chat.SyncTabHits = TabHit.SyncSoon   -- (for Chat.ApplyHeaderStrata, defined before TabHit)

-- A bar joins the boxes' list on its first lay-out; the events and the slow check start with the first
function TabHit.Watch(scrollFrame)
    if TabHit.bars[scrollFrame] then return end
    TabHit.bars[scrollFrame] = true
    scrollFrame:HookScript("OnShow", TabHit.SyncSoon)
    scrollFrame:HookScript("OnHide", TabHit.SyncSoon)
    scrollFrame:HookScript("OnSizeChanged", TabHit.SyncSoon)
    scrollFrame:HookScript("OnHorizontalScroll", TabHit.SyncSoon)
    if TabHit.driver then return end
    local driver = CreateFrame("Frame")
    TabHit.driver = driver
    driver:RegisterEvent("PLAYER_REGEN_ENABLED")
    driver:RegisterEvent("PLAYER_REGEN_DISABLED")
    driver:RegisterEvent("UI_SCALE_CHANGED")
    driver:RegisterEvent("DISPLAY_SIZE_CHANGED")
    driver:SetScript("OnEvent", function(_, event)
        -- a fight starts: the last moment the boxes can be put right (a frame later is too late)
        if event == "PLAYER_REGEN_DISABLED" then
            TabHit.Sync()
            return
        end
        if event == "PLAYER_REGEN_ENABLED" then
            local btn = TabHit.pending
            TabHit.pending = nil
            if btn and btn:IsVisible() and TabSwitchAllowed(btn) then TabHit.Fallback(btn, "LeftButton") end
        end
        TabHit.SyncSoon()
    end)
    if _G.EditModeManagerFrame then
        _G.EditModeManagerFrame:HookScript("OnHide", TabHit.SyncSoon)
        _G.EditModeManagerFrame:HookScript("OnShow", TabHit.SyncSoon)
    end
    -- the chat window moved (dragged, Edit Mode, another addon): two position reads twice a second
    C_Timer.NewTicker(0.5, function()
        if InCombatLockdown() then return end
        for bar in pairs(TabHit.bars) do
            if bar:IsVisible() then
                local left, bottom = bar:GetLeft(), bar:GetBottom()
                if not canaccessallvalues(left, bottom) then left, bottom = nil, nil end
                if left ~= bar.FlareUI_HitLeft or bottom ~= bar.FlareUI_HitBottom then
                    TabHit.Sync()
                    return
                end
            end
        end
    end)
end

function Chat:UpdateCustomTabs(chatFrame, db)
    local scrollFrame = chatFrame.FlareUI_TabBar
    local scrollChild = chatFrame.FlareUI_TabChild
    if not scrollFrame or not scrollChild then return end

    -- room for the header buttons, which stay on the dock
    local popped = IsPopped(chatFrame)
    -- the secure boxes over the tabs follow every lay-out (SECURE TAB CLICKS)
    scrollFrame.FlareUI_Docked = not popped
    TabHit.Watch(scrollFrame)
    TabHit.SyncSoon()
    local btnCount = 0
    if not popped then
        for _, key in ipairs(HEADER_ORDER) do
            if HeaderButtonShown(db, key) then btnCount = btnCount + 1 end
        end
    end
    local margin = -20 - (btnCount * 30)
    scrollFrame:SetPoint("TOPRIGHT", chatFrame.FlareUI_Skin, "TOPRIGHT", margin, 0)

    for _, btn in ipairs(scrollFrame.buttons) do btn:Hide() end
    if scrollFrame.meterButton then scrollFrame.meterButton:Hide() end
    -- Gamepad UI: Blizzard's own tabs take the clicks (HideBlizzardTabs); no FlareUI bar
    Chat.UpdateBlizzardTabDots()
    if ns.IsGamepadUI() then scrollFrame:Hide() return end

    local dock = _G.GeneralDockManager
    local dockedFrames = dock and dock.DOCKED_CHAT_FRAMES
    if not dockedFrames then return end
    if popped then dockedFrames = { chatFrame } end
    local meterActive = not popped and Chat:MeterTabActive()

    local prevBtn = nil
    local fontPath, fontSize, fontFlags = GetFontData(db.tabFont)
    local totalWidth = 0

    local buttonIndex = 0
    for _, frame in ipairs(dockedFrames) do
        if not (frame == _G.ChatFrame2 and db.hideCombatLog) then
            buttonIndex = buttonIndex + 1
            local tabID = frame:GetID()
            local realTab = _G["ChatFrame"..tabID.."Tab"]

            local btn = scrollFrame.buttons[buttonIndex]
            if not btn then
                btn = CreateFrame("Button", nil, scrollChild)
                btn:SetHeight(24)

                btn.Text = btn:CreateFontString(nil, "OVERLAY")
                btn.Text:SetPoint("CENTER", 0, 0)

                btn:RegisterForClicks("LeftButtonUp", "RightButtonUp", "MiddleButtonUp")
                btn:RegisterForDrag("LeftButton")
                btn.scrollFrame = scrollFrame
                btn:SetScript("OnDragStart", OnTabDragStart)
                btn:SetScript("OnDragStop", OnTabDragStop)
                btn:SetScript("OnClick", function(self, button)
                    if not self.realTab or self.justDragged then return end
                    if button == "MiddleButton" then
                        TabHit.CloseWhisper(self)
                    elseif button == "RightButton" then
                        Chat:OpenContextMenu(self, self.chatFrame)
                    -- a docked tab is clicked through its secure box (SECURE TAB CLICKS); this runs
                    -- only for a tab made in a fight, before its box exists. No switch on a popped
                    -- window (it has only its own tab) or in Edit Mode, where the main window stays
                    -- shown: its selection box and size options hide with it (TabSwitchAllowed).
                    elseif TabSwitchAllowed(self) then
                        TabHit.Fallback(self, button)
                    end
                end)

                btn:SetScript("OnEnter", function(self)
                    self.Text:SetAlpha(1)
                    GameTooltip:Hide()
                    Chat:HoverChat()
                end)

                btn:SetScript("OnLeave", function(self) if not (self.isSelected or self.isFlashing or self.isUnread) then self.Text:SetAlpha(TAB_IDLE_ALPHA) end end)
                scrollFrame.buttons[buttonIndex] = btn
            end

            btn.realTab = realTab
            btn.chatFrame = frame
            TabHit.LetThrough(btn)

            -- the font only when the settings changed (a pass of Apply), the text and its width only
            -- when the name changed: the bars are redrawn on every dock change and whisper flash
            local fontChanged = btn.ftPass ~= Chat.tabStylePass
            if fontChanged then
                btn.ftPass = Chat.tabStylePass
                ns.SetFont(btn.Text, fontPath, fontSize, fontFlags)
                ns.ApplyShadow(btn.Text, db.tabFont)
            end

            -- A whisper tab's name can be secret: it is shown but never tested, at a fixed width
            local tabText = realTab:GetText()
            local readable = canaccessvalue(tabText)
            if readable and not tabText then tabText = "Chat " .. tabID end
            local w
            if readable and not fontChanged and btn.ftText == tabText and btn.ftWidth then
                w = btn.ftWidth
            else
                btn.Text:SetText(tabText)
                local textWidth = btn.Text:GetStringWidth()
                w = (readable and canaccessvalue(textWidth)) and (textWidth + 14) or SECRET_TAB_WIDTH
                btn.ftText = readable and tabText or nil
                btn.ftWidth = w
            end
            -- on the Meter tab the window Blizzard has selected is shown as any other
            local isSelected = popped or (not meterActive and FCFDock_GetSelectedWindow(dock) == frame)
            -- the window on screen has been seen (under the Meter tab its lines count as meterUnread)
            if popped or FCFDock_GetSelectedWindow(dock) == frame then Chat.unread[frame] = nil end
            -- Mute Tab: never lit, whatever came
            if Chat.TabMuted(frame, db) then Chat.unread[frame] = nil; meterUnread[frame] = nil end
            local flashing = not isSelected and Chat.FlashGlows(frame, db) and realTab.glow and realTab.glow:IsShown() or nil
            local dotShown = not isSelected and (Chat.unread[frame] or meterUnread[frame] or flashing) or nil
            btn:SetWidth(w)
            btn.Text:ClearAllPoints()
            btn.Text:SetPoint("CENTER", btn, "CENTER", 0, TAB_TEXT_Y)

            btn.isSelected = isSelected
            btn.isUnread = (meterUnread[frame] or (not isSelected and Chat.unread[frame])) or nil

            Chat.PaintTab(btn.Text, isSelected)
            btn.isFlashing = nil
            if not isSelected then
                btn.isFlashing = flashing
                if btn.isFlashing then
                    -- the player's whisper colour, as set in Blizzard's chat settings. Only a whisper
                    -- window knows its type, so Battle.net whispers on a regular tab stay pink.
                    local whisper = ChatTypeInfo[frame.chatType == "BN_WHISPER" and "BN_WHISPER" or "WHISPER"]
                    btn.Text:SetTextColor(whisper.r or 1, whisper.g or 0.5, whisper.b or 1, 1)
                    btn.Text:SetAlpha(1)
                elseif btn.isUnread then
                    btn.Text:SetAlpha(1)
                end
            end
            local lit = Chat.unread[frame] or meterUnread[frame]
            Chat.ShowUnreadDot(btn, btn.Text, dotShown, Chat.UnreadWhisper(frame, flashing), lit and Chat.unreadColor[frame] or nil)
            -- (for the overflow arrows: where it sits on the strip, and how it glows)
            btn.ftLeft, btn.ftLit = totalWidth, dotShown and { whisper = Chat.UnreadWhisper(frame, flashing), color = lit and Chat.unreadColor[frame] or nil } or nil
            -- the name at full strength while it glows
            if dotShown then btn.Text:SetAlpha(1) end

            btn:ClearAllPoints()
            if prevBtn then
                btn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
            else
                btn:SetPoint("LEFT", scrollChild, "LEFT", 0, 0)
            end

            btn:Show()
            prevBtn = btn
            totalWidth = totalWidth + w + 4
        end
    end

    -- the Meter tab (METER TAB), after the windows' tabs; a popped window has only its own
    local meterBtn = scrollFrame.meterButton
    if not popped and MeterTabAvailable() then
        if not meterBtn then
            meterBtn = CreateFrame("Button", nil, scrollChild)
            meterBtn:SetHeight(24)
            meterBtn.Text = meterBtn:CreateFontString(nil, "OVERLAY")
            meterBtn:RegisterForClicks("LeftButtonUp")
            meterBtn:SetScript("OnClick", function() Chat:SelectMeterTab(true) end)
            meterBtn:SetScript("OnEnter", function(self)
                self.Text:SetAlpha(1)
                GameTooltip:Hide()
                Chat:HoverChat()
            end)
            meterBtn:SetScript("OnLeave", function(self) if not self.isSelected then self.Text:SetAlpha(TAB_IDLE_ALPHA) end end)
            scrollFrame.meterButton = meterBtn
        end
        ns.SetFont(meterBtn.Text, fontPath, fontSize, fontFlags)
        ns.ApplyShadow(meterBtn.Text, db.tabFont)
        meterBtn.Text:SetText(L["Meter"])
        local w = meterBtn.Text:GetStringWidth() + 14
        meterBtn:SetWidth(w)
        meterBtn.Text:ClearAllPoints()
        meterBtn.Text:SetPoint("CENTER", meterBtn, "CENTER", 0, TAB_TEXT_Y)
        meterBtn.isSelected = meterActive
        Chat.PaintTab(meterBtn.Text, meterActive)
        meterBtn:ClearAllPoints()
        if prevBtn then
            meterBtn:SetPoint("LEFT", prevBtn, "RIGHT", 4, 0)
        else
            meterBtn:SetPoint("LEFT", scrollChild, "LEFT", 0, 0)
        end
        meterBtn:Show()
        totalWidth = totalWidth + w + 4
    end

    scrollChild:SetWidth(math_max(1, totalWidth))
    -- the docked bars share one scroll (see Chat:SetTabScroll)
    if not popped then
        local width = scrollFrame:GetWidth()
        if canaccessvalue(width) then
            scrollFrame:SetHorizontalScroll(math_min(Chat.tabScroll or 0, math_max(0, totalWidth - (width or 0))))
        end
    end
    Chat.UpdateTabArrows(scrollFrame)
end

-- Blizzard fades an undocked window's tab in and out on mouse-over and new lines (UIFrameFadeIn / Out)
-- and sets it to full on undocking, which would show it over FlareUI's tab (docked tabs sit in the
-- parked dock). Any alpha Blizzard gives a tab goes straight back to 0 (looks only).
-- The Gamepad UI keeps Blizzard's tabs as the tab bar, so there any alpha goes straight back to 1
-- instead. Blizzard's FCF_OnUpdate fades a chat in while it has the pad and out when the pad leaves
-- (FCF_FadeOutChatFrame), and that fade-out runs UIFrameFadeOut on the tab down to 0.4 (selected) /
-- 0.2 (others) over two seconds: a per-frame SetAlpha the FCFTab_UpdateAlpha hook never sees.
local function KeepTabAlpha(tab)
    if tab.FlareUI_AlphaKept then return end
    tab.FlareUI_AlphaKept = true
    hooksecurefunc(tab, "SetAlpha", function(self, alpha)
        if self.FlareUI_AlphaSetting then return end
        local want = ns.IsGamepadUI() and 1 or 0
        -- (Blizzard can pass an alpha the game hides from addons: it can't be compared, so it is set anyway)
        if canaccessvalue(alpha) and alpha == want then return end
        local db = GetDb()
        if not (db and db.enabled) then return end
        self.FlareUI_AlphaSetting = true
        self:SetAlpha(want)
        self.FlareUI_AlphaSetting = nil
    end)
end

function Chat:HideBlizzardTabs()
    -- Gamepad UI: Blizzard's tabs are the tab bar, so a click selects a window the game's own
    -- way (see ParkDock); FlareUI's bar stays hidden (UpdateCustomTabs)
    if ns.IsGamepadUI() then
        local gdock = _G.GeneralDockManager
        if gdock and gdock.scrollFrame then gdock.scrollFrame:SetAlpha(1) end
        for _, chatFrame in Windows() do
            local tab = chatFrame and _G[chatFrame:GetName() .. "Tab"]
            if tab and not tab:IsForbidden() then
                if not Chat.DockBusy(tab) then tab:EnableMouse(true) end
                -- full strength: Blizzard fades tabs the mouse isn't over, and a controller has no mouse
                KeepTabAlpha(tab)
                tab:SetAlpha(1)
                -- FlareUI's tab look (GAMEPAD TAB LOOK)
                Chat.StripBlizzardTab(tab)
            end
        end
        Chat.UpdateBlizzardTabDots()
        return
    end

    -- The dock's tabs stay shown but invisible and deaf to the mouse (the dock itself is parked off
    -- screen outside the Gamepad UI, see ParkDock). In the Gamepad UI Tab Settings (Y) opens on them.
    -- Never Hide() them: other addons list chat windows by their visible tabs (TSM's settings assert
    -- when its saved "General" tab is missing from that list).
    local dock = _G.GeneralDockManager
    if dock and dock.scrollFrame then
        dock.scrollFrame:SetAlpha(0)
    end

    if dock and dock.overflowButton then
        dock.overflowButton:Hide()
        dock.overflowButton:SetAlpha(0)
    end

    for _, chatFrame in Windows() do
        local tab = chatFrame and _G[chatFrame:GetName() .. "Tab"]
        if tab then
            KeepTabAlpha(tab)
            tab:SetAlpha(0)
            tab:EnableMouse(false)
        end
    end
end

-- Blizzard's hidden tabs get the same font, so their sizes match FlareUI's
function Chat:UpdateTabFonts(db)
    local font = db.tabFont
    local fontPath, fontSize, fontFlags = GetFontData(font)
    local c = TAB_ACTIVE_COLOR

    for i = 1, NUM_CHAT_WINDOWS do
        local tab = _G["ChatFrame"..i.."Tab"]
        if tab then
            local fs = tab:GetFontString()
            if fs then
                ns.SetFont(fs, fontPath, fontSize, fontFlags)
                ns.ApplyShadow(fs, font)
                fs:SetTextColor(c.r, c.g, c.b, c.a)
            end
            -- (not in the Gamepad UI: its controller focus reads what these write; its tabs get their
            -- width from Blizzard's own next update)
            if not ns.IsGamepadUI() then PanelTemplates_TabResize(tab, 10) end
        end
    end
    if not ns.IsGamepadUI() then FCF_DockUpdate() end
end

-- TAB SETS CHANNEL (chat.tabChannel, off by default). Picking a tab (a click on
-- FlareUI's or Blizzard's tab, LB / RB on a pad) makes what the tab shows the kind you type in. Read
-- from the window's chat settings, never its name: exactly one kind you can talk in switches to it,
-- several keep the current one, one that can't be used right now (Party out of a group) gives Say.
-- Whisper windows, the Combat Log and voice text are left to Blizzard. Set only on selection; a group
-- change later doesn't touch it (Blizzard's own open turns a sticky Party / Raid into Say).
-- Blizzard writes these same attributes from its Lua (ChatFrameMixin:UpdateDefaultChatTarget), and its
-- send path runs secure commands before it reads chatType, so an addon write here can't block /target.
Chat.TAB_KIND = {
    SAY = "SAY", YELL = "SAY", EMOTE = "SAY",   -- local chat: one kind, typed as Say
    GUILD = "GUILD",
    OFFICER = "OFFICER",
    PARTY = "PARTY", PARTY_LEADER = "PARTY",
    RAID = "RAID", RAID_LEADER = "RAID", RAID_WARNING = "RAID",
    INSTANCE_CHAT = "INSTANCE_CHAT", INSTANCE_CHAT_LEADER = "INSTANCE_CHAT",
}

-- What a window shows, as the one kind to type in: chatType, channel number (or nil: leave it)
function Chat.TabChatTarget(chatFrame)
    local kinds, count = {}, 0
    for _, group in ipairs(chatFrame.messageTypeList or {}) do
        local kind = canaccessvalue(group) and Chat.TAB_KIND[group]
        if kind and not kinds[kind] then kinds[kind] = true; count = count + 1 end
    end
    -- Instance chat beside Party or Raid is the same group seen from a dungeon or a queued raid
    local withInstance = kinds.INSTANCE_CHAT and (kinds.PARTY or kinds.RAID)
    if withInstance then kinds.INSTANCE_CHAT = nil; count = count - 1 end
    -- Officer beside Guild is still a guild tab
    if kinds.GUILD and kinds.OFFICER then kinds.OFFICER = nil; count = count - 1 end
    local channel
    for _, name in pairs(chatFrame.channelList or {}) do
        if canaccessvalue(name) and name ~= "" then
            count = count + 1
            channel = name
        end
    end
    if count ~= 1 then return nil end

    if channel then
        local id = GetChannelName(channel)
        if id and id ~= 0 then return "CHANNEL", id end
        return "SAY"
    end
    local kind = next(kinds)
    local home, instance = LE_PARTY_CATEGORY_HOME, LE_PARTY_CATEGORY_INSTANCE
    if kind == "PARTY" then
        if IsInGroup(home) then return "PARTY" end
        if withInstance and IsInGroup(instance) then return "INSTANCE_CHAT" end
        return "SAY"
    elseif kind == "RAID" then
        if IsInRaid(home) then return "RAID" end
        if withInstance and IsInRaid(instance) then return "INSTANCE_CHAT" end
        return "SAY"
    elseif kind == "INSTANCE_CHAT" then
        return IsInGroup(instance) and "INSTANCE_CHAT" or "SAY"
    elseif kind == "GUILD" or kind == "OFFICER" then
        return IsInGuild() and kind or "SAY"
    end
    return kind
end

function Chat.ApplyTabChannel(chatFrame)
    local db = GetDb()
    if not (db and db.tabChannel and chatFrame and chatFrame.messageTypeList) then return end
    if chatFrame.isTemporary then return end   -- whisper and pet battle windows: Blizzard's own
    if (IsCombatLog and IsCombatLog(chatFrame)) or (IsVoiceTranscription and IsVoiceTranscription(chatFrame)) then return end
    local chatType, channelTarget = Chat.TabChatTarget(chatFrame)
    if not chatType then return end
    -- the box the next line goes out from (Blizzard's ChooseBoxForSend for this window): classic
    -- style shares the main window's box, IM style (and the Gamepad UI) uses the window's own
    local editBox = C_CVar.GetCVar("chatStyle") == "classic" and DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
        or chatFrame.editBox
    if not (editBox and editBox.SetChatType) then return end
    if editBox:IsProtected() and InCombatLockdown() then return end
    editBox:SetChatType(chatType)
    editBox:SetStickyType(chatType)
    if channelTarget then editBox:SetChannelTarget(channelTarget) end
    if editBox.UpdateHeader then editBox:UpdateHeader() end
end

--------------------------------------------------
-- 13. EDIT BOX
-- * Sent history: Alt+Up / Alt+Down are Blizzard's own (the game fills the box itself, so a recalled line works
--   in chat lockdown and a recalled /cast runs). FlareUI keeps the list across sessions (per character): each
--   line Blizzard adds is saved, and the saved lines go back into Blizzard's list as the box is set up.
-- * Inside: while the box is open over the chat's last lines, the lines move up above it. The chat
--   lays its lines out from the bottom up, so only the first is moved.
--------------------------------------------------
local EDIT_BOX_GAP = 1   -- px between the chat window's border and an edit box below / above it
Chat.EDIT_BOX_GAP = EDIT_BOX_GAP
-- Modern: the backdrop's top and bottom this far inside Blizzard's 32 px box, so it hugs one line of
-- text (2 px outside was too tall). Blizzard art: 2 px outside, as its art.
Chat.EDIT_BG_IN = 1   -- (30 px tall)
function Chat.EditBoxEdgeIn(db) return Chat.EditBoxStyle(db) == "flareui" and -2 or Chat.EDIT_BG_IN end
local EditExtras = { SENT_MAX = 200, SEED = 100, PUSH_GAP = 2 }

-- Arrow Keys for History (off): Up / Down alone go through the sent lines. The game has two modes only
-- (SetAltArrowKeyMode), so no other modifier. Off leaves Blizzard's Alt mode alone, and puts it back only on a
-- box FlareUI changed. Setting the mode alone is not enough: Blizzard's chat box is ignoreArrows="true"
-- (ChatFrameEditBoxTemplate), so out of Alt mode the box drops plain arrows instead of recalling lines. The
-- recall is FlareUI's own: a key hook, put on a box only once the switch is on, walking the
-- saved lines (the same ones Blizzard's own list is seeded with). In chat lockdown (boss fights, rated PvP) the
-- game refuses text an addon puts in the box, so the arrows do nothing there.
function Chat.ApplyArrowHistory(eb, db)
    if not (eb and eb.SetAltArrowKeyMode) then return end
    if db and db.arrowHistory then
        eb:SetAltArrowKeyMode(false)
        eb.FlareUI_ArrowHistory = true
        if not eb.FlareUI_ArrowHooked and eb.HookScript then
            eb.FlareUI_ArrowHooked = true
            eb:HookScript("OnKeyDown", EditExtras.OnArrow)
            eb:HookScript("OnEditFocusLost", EditExtras.ResetRecall)
        end
    elseif eb.FlareUI_ArrowHistory then
        eb:SetAltArrowKeyMode(true)
        eb.FlareUI_ArrowHistory = nil
    end
end

function EditExtras.ChatLocked()
    if not (C_ChatInfo and C_ChatInfo.InChatMessagingLockdown) then return false end
    local ok, locked = pcall(C_ChatInfo.InChatMessagingLockdown)
    return not ok or not canaccessvalue(locked) or locked and true or false
end

function EditExtras.ResetRecall(eb)
    eb.FlareUI_HistoryPos, eb.FlareUI_Draft = nil, nil
end

function EditExtras.OnArrow(eb, key)
    if not eb.FlareUI_ArrowHistory or (key ~= "UP" and key ~= "DOWN") or IsControlKeyDown() then return end
    -- the name list under a half-typed whisper uses the arrows itself
    local auto = _G.AutoCompleteBox
    if auto and auto:IsShown() and auto.parent == eb then return end
    if EditExtras.ChatLocked() then return end
    local list = EditExtras.Sent()
    if #list == 0 then return end
    local pos = eb.FlareUI_HistoryPos or 0
    if key == "UP" then
        if pos == 0 then
            local text = eb:GetText()
            eb.FlareUI_Draft = canaccessvalue(text) and text or ""
        end
        pos = math_min(pos + 1, #list)
    elseif pos == 0 then
        return
    else
        pos = pos - 1
    end
    eb.FlareUI_HistoryPos = pos
    local text = (pos == 0) and (eb.FlareUI_Draft or "") or list[#list - pos + 1]
    eb:SetText(text)
    eb:SetCursorPosition(#text)
end

function EditExtras.Sent()
    local char = ns.CharDB()
    char.sentHistory = char.sentHistory or {}
    return char.sentHistory
end

-- A line Blizzard adds to the box's own history, with its own "/w Name" or "/2" in front and only once it
-- handled the line, is saved. Blizzard's own list does the recall, so Alt+Up works in chat lockdown, where the
-- game refuses text an addon puts in the box. Secure commands (/cast, /use, /target...) are not saved: put back into the list
-- by addon code at the next login they would not run (Blizzard keeps them for the session).
function EditExtras.Record(eb, text)
    if EditExtras.seeding then return end
    EditExtras.ResetRecall(eb)   -- a line sent: Arrow Keys for History starts again from the newest
    if not (canaccessvalue(text) and type(text) == "string" and text ~= "") then return end
    local command = text:match("^(/%S+)")
    if command and IsSecureCmd then
        local ok, secure = pcall(IsSecureCmd, command)
        if not ok or secure then return end
    end
    local list = EditExtras.Sent()
    if list[#list] ~= text then
        list[#list + 1] = text
        while #list > EditExtras.SENT_MAX do table.remove(list, 1) end
    end
end

-- the saved lines back into Blizzard's list, oldest first, once per box (its last EditExtras.SEED)
function EditExtras.Seed(eb)
    if eb.FlareUI_Seeded or not eb.AddHistoryLine then return end
    eb.FlareUI_Seeded = true
    local list = EditExtras.Sent()
    EditExtras.seeding = true
    for i = math.max(1, #list - EditExtras.SEED + 1), #list do pcall(eb.AddHistoryLine, eb, list[i]) end
    EditExtras.seeding = nil
end

-- the chat's newest line sits this far up (0: in place)
function EditExtras.PlaceLines(chatFrame)
    local first = chatFrame.visibleLines and chatFrame.visibleLines[1]
    if not first then return end
    if chatFrame.GetInsertMode and SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP
        and chatFrame:GetInsertMode() == SCROLLING_MESSAGE_FRAME_INSERT_MODE_TOP then return end
    first:SetPoint("BOTTOMLEFT", chatFrame, "BOTTOMLEFT", 0, chatFrame.FlareUI_LinesUp or 0)
end

function EditExtras.Push(chatFrame, up)
    if not chatFrame or chatFrame:IsForbidden() then return end
    if not chatFrame.FlareUI_LinesHooked and chatFrame.RefreshLayout then
        chatFrame.FlareUI_LinesHooked = true
        hooksecurefunc(chatFrame, "RefreshLayout", EditExtras.PlaceLines)
    end
    chatFrame.FlareUI_LinesUp = up
    EditExtras.PlaceLines(chatFrame)
    if chatFrame.ScrollToBottomButton and chatFrame.ScrollToBottomButton.FlareUI_Styled then
        Chat.PlaceScrollButton(chatFrame)
    end
end

-- The window the open box sits over: a docked box covers whichever docked window is shown, which
-- is not its own once a tab is picked with the box open (a whisper you start selects its new tab)
function EditExtras.Target(eb)
    local frame = eb.chatFrame
    local dock = _G.GeneralDockManager
    if frame and frame.isDocked and dock then
        local shown = FCFDock_GetSelectedWindow(dock)
        if shown and not shown:IsForbidden() then return shown end
    end
    return frame
end

-- Edit Box Position "inside": the shown window's lines move up over the open box
Chat.EDIT_INSIDE_Y = 30   -- the Inside edit box's top, above the window's bottom (StyleEditBox)
function EditExtras.PushFor(eb)
    local db = GetDb()
    if not (db and (db.editBoxPosition or "inside") == "inside") then return end
    local frame = EditExtras.Target(eb)
    if not frame or frame == eb.FlareUI_PushedFrame then return end
    if eb.FlareUI_PushedFrame then EditExtras.Push(eb.FlareUI_PushedFrame, 0) end
    -- the offset can come back secret (the box anchored by something else): then
    -- FlareUI's own inside spot (Chat.EDIT_INSIDE_Y, StyleEditBox), which is what it normally is
    local top = select(5, eb:GetPoint(1))
    if not (canaccessvalue(top) and type(top) == "number") then top = Chat.EDIT_INSIDE_Y end
    eb.FlareUI_PushedFrame = frame
    EditExtras.Push(frame, top + EditExtras.PUSH_GAP)
end

-- A tab picked while the box is open: the push moves to the window now shown
function EditExtras.FollowDock()
    local eb = _G.ACTIVE_CHAT_EDIT_BOX
    if eb and eb.FlareUI_EditExtras and Chat.BoxFocused(eb) then EditExtras.PushFor(eb) end
end

function EditExtras.Setup(eb)
    if eb.FlareUI_EditExtras then return end
    eb.FlareUI_EditExtras = true
    EditExtras.Seed(eb)
    if eb.AddHistoryLine then hooksecurefunc(eb, "AddHistoryLine", EditExtras.Record) end
    -- focus and sends through Blizzard's own announcements (run apart from its chat steps), not
    -- hooks on the box: once, for every box set up here
    if EditExtras.callbacks then return end
    EditExtras.callbacks = true
    EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", function(_, box)
        if not (box and box.FlareUI_EditExtras) then return end
        EditExtras.PushFor(box)
        -- auto-hide: an open box keeps its window shown
        if box.chatFrame and box.chatFrame.FlareUI_AutoHideHooked then Chat:ShowChatFrame(box.chatFrame, GetDb()) end
    end, EditExtras)
    EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusLost", function(_, box)
        if not (box and box.FlareUI_EditExtras) then return end
        -- IM Inside: the idle box stays over its own window, and so do the lines (Chat.IdlePush)
        if Chat.IMKeepsPush(GetDb()) and not box.isGM then
            if box.FlareUI_PushedFrame ~= box.chatFrame then Chat.IdlePush(box, GetDb()) end
            return
        end
        if box.FlareUI_PushedFrame then
            EditExtras.Push(box.FlareUI_PushedFrame, 0)
            box.FlareUI_PushedFrame = nil
        end
    end, EditExtras)
end

-- MISSPELLED: FOREVER. Misspelled paints each wrong word as a blue copy over the edit box, placed from
-- the box's width, text insets and font as they were at the last key press, and it redraws only when
-- the text changes. FlareUI changes the box without changing its text: Edit Box Position and the
-- chat's size move or resize it, its font is set (and set again once a font file finishes loading),
-- the window it covers changes. The marks would then sit where the words used to be, out of line with
-- Misspelled's right click menu (which reads the word under the text cursor). Each such change asks
-- Misspelled to redraw the marks for the box as it is. Read-only on its side: only its own public
-- redraw is called, never its files or settings.
function Chat.MisspelledRedraw(eb)
    local m = _G.Misspelled
    if not (m and type(m.UpdateVisualHighlights) == "function" and eb and eb:IsShown()) then return end
    local text = eb:GetText()
    if not (canaccessvalue(text) and type(text) == "string" and text ~= "") then return end
    pcall(m.UpdateVisualHighlights, m, eb)
end

-- redrawn on the next frame, when the box's new size and place have been worked out
function Chat.MisspelledRedrawSoon(eb)
    if not _G.Misspelled or eb.FlareUI_MisspelledQueued then return end
    eb.FlareUI_MisspelledQueued = true
    C_Timer.After(0, function()
        eb.FlareUI_MisspelledQueued = nil
        Chat.MisspelledRedraw(eb)
    end)
end

-- The edit box header's font, as the box is styled (never from Blizzard's header updates): the chosen font
-- as a family, so Russian letters ("Tell Имя:") take a font that has them
function Chat.HeaderFont(header, path, size, flags, fontDb)
    if not (header and path) then return end
    ;(ns.SetFontFamily or ns.SetFont)(header, path, size, flags)
    ns.ApplyShadow(header, fontDb)
end

function Chat.MisspelledFollow(eb)
    if not (_G.Misspelled and C_AddOns.IsAddOnLoaded("MisspelledForever")) then return end
    if not eb.FlareUI_MisspelledHooked then
        eb.FlareUI_MisspelledHooked = true
        eb:HookScript("OnSizeChanged", Chat.MisspelledRedrawSoon)
    end
    Chat.MisspelledRedrawSoon(eb)
    -- a font file still loading switches the box's font a moment later (ns.SetFont's retries)
    C_Timer.After(1, function() Chat.MisspelledRedraw(eb) end)
end

-- Blizzard's own edit box art (ChatFrameEditBoxTemplate), for a chat with no border
Chat.EDIT_BOX_ART = {
    Left = "Interface\\ChatFrame\\UI-ChatInputBorder-Left2", Right = "Interface\\ChatFrame\\UI-ChatInputBorder-Right2",
    Mid = "Interface\\ChatFrame\\UI-ChatInputBorder-Mid2",
    FocusLeft = "Interface\\ChatFrame\\UI-ChatInputBorderFocus-Left", FocusRight = "Interface\\ChatFrame\\UI-ChatInputBorderFocus-Right",
    FocusMid = "Interface\\ChatFrame\\UI-ChatInputBorderFocus-Mid",
}

-- EDIT BOX STYLE: FlareUI = Blizzard's own edit box art, always; Modern (default) =
-- a dark box with its own Edit Box Border (None, FlareUI Thick, FlareUI Thin; shown with Modern only).
-- Edit Box Opacity fades either. Once the box took the chat's Border: a setup that never
-- picked an Edit Box Border keeps the edge it had (FlareUI Thick stays Thick, None stays None, any
-- other border becomes Thin).
Chat.EDIT_BOX_BORDERS = { none = "None", thick = "FlareUI Thick", thin = "FlareUI Thin" }
function Chat.EditBoxStyle(db)
    return (db and db.editBoxStyle == "flareui") and "flareui" or "modern"
end
function Chat.EditBoxBorder(db)
    local v = db and db.editBoxBorder
    if Chat.EDIT_BOX_BORDERS[v] then return v end
    local chat = db and (db.frameStyle == "flareui" and "FlareUI Thick" or db.borderTexture)
    if chat == "None" then return "none" end
    if chat == "FlareUI Thick" then return "thick" end
    return "thin"
end
local function EditBoxBorderFile(db)
    local name = Chat.EDIT_BOX_BORDERS[Chat.EditBoxBorder(db)]
    if name == "None" or not LSM:IsValid("border", name) then return nil end
    return LSM:Fetch("border", name)
end

-- The Modern edit box's look on its backdrop frame: a dark fill inside its Edit Box Border (also the
-- settings preview's sample box)
function Chat.EditBoxBackdrop(bg, db)
    local edgeFile = EditBoxBorderFile(db)
    local inset = edgeFile and BORDER_INSET or 0
    bg:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = edgeFile, tile = true, tileSize = 16,
        edgeSize = edgeFile and ns.BorderEdgeSize(edgeFile, BORDER_SIZE) or nil, insets = { left = inset, right = inset, top = inset, bottom = inset } })
    bg:SetBackdropColor(0, 0, 0, db.editBoxOpacity or 1)
    if edgeFile then bg:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1) end
end

-- Blizzard's silver edit box art in FlareUI's bronze: greyed, then tinted the border
-- bronze brightened by a third (a greyed texture at full bronze comes out darker), as the minimap's eye
function Chat.TintEditArt(tex)
    local c = ns.BORDER_COLOR
    tex:SetDesaturated(true)
    tex:SetVertexColor(math_min(1, c.r * 1.35), math_min(1, c.g * 1.35), math_min(1, c.b * 1.35))
end

-- the FlareUI style on the settings preview's sample box: Blizzard's three pieces, as its template has them
function Chat.SampleEditArt(eb, db)
    local show = Chat.EditBoxStyle(db) == "flareui"
    if show and not eb.ArtLeft then
        eb.ArtLeft = eb:CreateTexture(nil, "BACKGROUND")
        eb.ArtLeft:SetTexture(Chat.EDIT_BOX_ART.Left)
        eb.ArtLeft:SetSize(32, 32)
        eb.ArtLeft:SetPoint("LEFT")
        eb.ArtRight = eb:CreateTexture(nil, "BACKGROUND")
        eb.ArtRight:SetTexture(Chat.EDIT_BOX_ART.Right)
        eb.ArtRight:SetSize(32, 32)
        eb.ArtRight:SetPoint("RIGHT")
        eb.ArtMid = eb:CreateTexture(nil, "BACKGROUND")
        eb.ArtMid:SetTexture(Chat.EDIT_BOX_ART.Mid, "REPEAT")
        eb.ArtMid:SetHorizTile(true)
        eb.ArtMid:SetPoint("TOPLEFT", eb.ArtLeft, "TOPRIGHT")
        eb.ArtMid:SetPoint("BOTTOMRIGHT", eb.ArtRight, "BOTTOMLEFT")
    end
    for _, tex in ipairs({ eb.ArtLeft or {}, eb.ArtRight or {}, eb.ArtMid or {} }) do
        if tex.SetShown then
            tex:SetShown(show)
            tex:SetAlpha(db.editBoxOpacity or 1)
            Chat.TintEditArt(tex)
        end
    end
    eb.Bg:SetShown(not show)
end

-- An idle IM-style edit box (see StyleEditBox): Blizzard's own idle look (ChatFrameEditBoxMixin:Deactivate:
-- 0.35, LOW) wherever it sits, following the chat's fade (Chat.IdleAlpha): in sight while the window is
-- up, gone once it rests at its Faded Opacity. Inside, its window's lines stay up over it, as while typing
-- (Chat.IMKeepsPush), so no line (and no link to click) is under it. The Gamepad UI keeps the hidden
-- Inside box.
Chat.IM_IDLE_ALPHA = 0.35
function Chat.IMKeepsPush(db)
    return C_CVar.GetCVar("chatStyle") == "im" and not ns.IsGamepadUI()
        and db ~= nil and (db.editBoxPosition or "inside") == "inside"
end
-- The idle box's opacity: Blizzard's 0.35 while the window is up, down to nothing as the window falls to
-- its Faded Opacity (the box is the window's child, so the window's own alpha applies on top)
function Chat.IdleAlpha(eb, db)
    local frame, V = eb.chatFrame, ns.Visibility
    if not (frame and db and Chat.Fades and Chat.Fades(db) and V) then return Chat.IM_IDLE_ALPHA end
    local min = V:GetMinAlpha("chat") / 100
    if min >= 1 then return Chat.IM_IDLE_ALPHA end
    local alpha = frame.FlareUI_TargetAlpha or frame.FlareUI_WindowAlpha or Chat.fadeAlpha or 1
    local share = math_max(0, math_min(1, (alpha - min) / (1 - min)))
    return Chat.IM_IDLE_ALPHA * share
end
function Chat.IdleIMBox(eb, db)
    Chat.IdlePush(eb, db)
    if C_CVar.GetCVar("chatStyle") ~= "im" or eb.isGM then return end
    if ns.IsGamepadUI() then
        eb:SetAlpha((not db or (db.editBoxPosition or "inside") == "inside") and 0 or Chat.IM_IDLE_ALPHA)
        return
    end
    eb:SetAlpha(Chat.IdleAlpha(eb, db))
    eb:SetFrameStrata("LOW")
end
-- a window's fade step: its idle IM box follows (Chat:SetChatFrameAlpha)
function Chat.FadeIdleBox(chatFrame)
    local eb = chatFrame.editBox
    if not eb or eb.isGM or eb:IsForbidden() or ns.IsGamepadUI() or Chat.BoxFocused(eb) then return end
    if C_CVar.GetCVar("chatStyle") ~= "im" then return end
    eb:SetAlpha(Chat.IdleAlpha(eb, GetDb()))
end

-- the idle box's own window keeps its lines up while IM Inside holds it; else they come back down
function Chat.IdlePush(eb, db)
    if eb.HasFocus and Chat.BoxFocused(eb) then return end   -- (an open box: EditExtras.PushFor's)
    local frame = eb.chatFrame
    if Chat.IMKeepsPush(db) and not eb.isGM and frame then
        if eb.FlareUI_PushedFrame and eb.FlareUI_PushedFrame ~= frame then EditExtras.Push(eb.FlareUI_PushedFrame, 0) end
        eb.FlareUI_PushedFrame = frame
        EditExtras.Push(frame, Chat.EDIT_INSIDE_Y + EditExtras.PUSH_GAP)
    elseif eb.FlareUI_PushedFrame then
        EditExtras.Push(eb.FlareUI_PushedFrame, 0)
        eb.FlareUI_PushedFrame = nil
    end
end

function Chat:StyleEditBox(chatFrame, db)
    if not chatFrame or chatFrame:IsForbidden() then return end
    local eb = chatFrame.editBox or _G[chatFrame:GetName() .. "EditBox"]
    if not eb then return end
    local name = eb:GetName()
    -- Edit Box Style FlareUI: Blizzard's own art (Edit Box Opacity fades it); Modern: FlareUI's box
    local blizzardArt = Chat.EditBoxStyle(db) == "flareui"
    -- Blizzard colours the inner frame you see while typing by channel (white for Say, blue for
    -- Party...) on every channel change: in the FlareUI style it goes back to the bronze;
    -- the "Say:" text keeps the channel's colour
    if not eb.FlareUI_FocusTintHooked and eb.SetFocusRegionVertexColors then
        eb.FlareUI_FocusTintHooked = true
        hooksecurefunc(eb, "SetFocusRegionVertexColors", function(self)
            if Chat.EditBoxStyle(GetDb()) ~= "flareui" then return end
            for _, key in ipairs({ "focusLeft", "focusMid", "focusRight" }) do
                if self[key] then Chat.TintEditArt(self[key]) end
            end
        end)
    end
    if name then
        local texNames = { "Left", "Right", "Mid", "FocusLeft", "FocusRight", "FocusMid" }
        for _, tName in ipairs(texNames) do
            local tex = _G[name .. tName]
            if tex then
                if blizzardArt then
                    tex:SetTexture(Chat.EDIT_BOX_ART[tName])
                    tex:SetAlpha(db.editBoxOpacity or 1)
                    Chat.TintEditArt(tex)
                    -- (the focus pieces: Blizzard shows them while you type)
                    if not tName:find("^Focus") then tex:Show() end
                else
                    tex:Hide(); if tex.SetAlpha then tex:SetAlpha(0) end; if tex.SetTexture then tex:SetTexture(nil) end
                end
            end
        end
    end
    if eb.headerSuffix then eb.headerSuffix:Hide(); if eb.headerSuffix.SetAlpha then eb.headerSuffix:SetAlpha(0) end; if eb.headerSuffix.SetTexture then eb.headerSuffix:SetTexture(nil) end end

    -- In IM style the idle edit box keeps Blizzard's own idle look (faint, clickable) wherever
    -- it sits; Inside, its window's lines stay up over it (Chat.IdleIMBox), so no line is under it. Never
    -- touch its mouse or hook ActivateChat: both stopped Enter from opening the chat. The Gamepad UI keeps
    -- its strata and the hidden Inside box.
    if not eb.FlareUI_IMHooked then
        eb.FlareUI_IMHooked = true
        hooksecurefunc(eb, "Deactivate", function(self) Chat.IdleIMBox(self, GetDb()) end)
    end
    if eb ~= ACTIVE_CHAT_EDIT_BOX then Chat.IdleIMBox(eb, db) end

    -- Edit Box Position. Outside the window it is as wide as the border, its visible edge EDIT_BOX_GAP
    -- away (the edge: edgeIn px inside the box, Chat.EditBoxEdgeIn).
    eb:ClearAllPoints()
    local position = db.editBoxPosition or "inside"
    local skin = chatFrame.FlareUI_Skin
    local edgeIn = Chat.EditBoxEdgeIn(db)
    if position == "below" and skin then
        eb:SetPoint("TOPLEFT", skin, "BOTTOMLEFT", 2, -EDIT_BOX_GAP + edgeIn)
        eb:SetPoint("TOPRIGHT", skin, "BOTTOMRIGHT", -2, -EDIT_BOX_GAP + edgeIn)
    elseif position == "above" and skin then
        eb:SetPoint("BOTTOMLEFT", skin, "TOPLEFT", 2, EDIT_BOX_GAP - edgeIn)
        eb:SetPoint("BOTTOMRIGHT", skin, "TOPRIGHT", -2, EDIT_BOX_GAP - edgeIn)
    else
        -- over the window's last lines
        eb:SetPoint("TOPLEFT", chatFrame, "BOTTOMLEFT", -2, Chat.EDIT_INSIDE_Y)
        eb:SetPoint("TOPRIGHT", chatFrame, "BOTTOMRIGHT", 2, Chat.EDIT_INSIDE_Y)
    end

    local bg = eb.FlareUI_Backdrop
    if not bg then
        bg = CreateFrame("Frame", nil, eb, "BackdropTemplate")
        eb.FlareUI_Backdrop = bg
        Chat.GuardBackdrop(bg)
        -- DIALOG, where the opened box draws
        bg:SetFrameStrata("DIALOG")
        bg:SetFrameLevel(math_max((eb:GetFrameLevel() or 1) - 1, 0))
    end
    bg:ClearAllPoints()
    bg:SetPoint("TOPLEFT", eb, "TOPLEFT", -2, -Chat.EDIT_BG_IN)
    bg:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", 2, Chat.EDIT_BG_IN)

    Chat.EditBoxBackdrop(bg, db)
    bg:SetShown(not blizzardArt)

    eb:SetHistoryLines(100)
    Chat.ApplyArrowHistory(eb, db)
    EditExtras.Setup(eb)

    local path, size, flags = GetFontData(db.editBoxFont)
    ns.SetFont(eb, path, size, flags)
    ns.ApplyShadow(eb, db.editBoxFont)
    if eb.header then
        -- "Tell Имя:": a font family draws each alphabet in a font that has its letters, so a Russian
        -- name shows without boxes. Set once here, as the reference chat addons do: a font switched from
        -- a hook on the header's text ran inside Blizzard's UpdateHeader, which then measured the header
        -- tainted ("secret number" at ChatFrameEditBox.lua:713).
        Chat.HeaderFont(eb.header, path, size, flags, db.editBoxFont)
    end
    -- Misspelled: Forever's marks follow the box's new place and font
    Chat.MisspelledFollow(eb)
    if chatFrame == _G.ChatFrame1 then Chat.PlaceNotices() end
end

--------------------------------------------------
-- 14. WINDOW SKIN
--------------------------------------------------

-- The speaker for the master volume now
function Chat.VolumeIcon()
    local vol = tonumber(C_CVar.GetCVar("Sound_MasterVolume")) or 0
    if vol <= 0 then return ICON_MUTE elseif vol <= 0.3 then return ICON_LOW elseif vol <= 0.7 then return ICON_MEDIUM end
    return ICON_HIGH
end

-- The volume on the open tooltip: red at 0%, orange at 50%, green at 100% (the Data Bar's Volume shows it too)
function Chat.VolumeTip()
    local vol = tonumber(C_CVar.GetCVar("Sound_MasterVolume")) or 0
    local r, g
    if vol <= 0.5 then
        r, g = 1, vol
    else
        local t = (vol - 0.5) * 2
        r, g = 1 - t, 0.5 + 0.5 * t
    end
    -- (rounded: 0.55 of the setting can come back as 0.54999)
    GameTooltip:AddLine(string_format("%d%%", math.floor(vol * 100 + 0.5)), r, g, 0)
    -- (the Gamepad UI: neither the clicks nor the panel work there)
    if not ns.IsGamepadUI() then
        GameTooltip:AddLine(L["Click: mute. Wheel: volume. Right-click: all volumes."], 0.6, 0.6, 0.6)
    end
end

-- THE VOLUME PANEL: right-click on the chat's Volume button or the Data Bar's. A slider for each of the game's five
-- volumes and the device the sound plays on, with the game's own names, order and settings (Blizzard_SettingsDefinitions_Shared/Audio.lua). Nothing
-- secure: it works in a fight. The look of the game's menus, as the Data Bar's teleports.
Chat.VOLUMES = {
    { "Sound_MasterVolume", "Sound_EnableAllSound", "MASTER_VOLUME" },
    { "Sound_MusicVolume", "Sound_EnableMusic", "MUSIC_VOLUME" },
    { "Sound_SFXVolume", "Sound_EnableSFX", "FX_VOLUME" },
    { "Sound_AmbienceVolume", "Sound_EnableAmbience", "AMBIENCE_VOLUME" },
    { "Sound_DialogVolume", "Sound_EnableDialog", "DIALOG_VOLUME" },
}
Chat.VOLUME_BOX = { ROW = 24, OUTPUT = 32, SIDE = 12, TOP = 8, BOTTOM = 15, SLIDER = 170, VALUE = 40, GAP = 6, WHEEL = 5 }

-- the sliders to the game's volumes; a sound switched off in the game's options says so
function Chat.FillVolumes()
    local panel = Chat.volumePanel
    if not (panel and panel:IsShown()) then return end
    panel.filling = true
    for _, row in ipairs(panel.rows) do
        local value = math.floor((tonumber(C_CVar.GetCVar(row.cvar)) or 0) * 100 + 0.5)
        row.slider:SetValue(value)
        row.holder:UpdateStepperStates()
        local off = C_CVar.GetCVar(row.enable) == "0"
        row.value:SetText(off and (_G.OFF or "Off") or string_format("%d%%", value))
        row.value:SetTextColor(off and 0.5 or 1, off and 0.5 or 1, off and 0.5 or 1)
    end
    panel.filling = nil
end

-- moved by the player: that volume, and its sound on again when it was off
function Chat.SetVolumeRow(row, value)
    if Chat.volumePanel.filling then return end
    value = math_max(0, math_min(100, math.floor(value + 0.5)))
    if value > 0 and C_CVar.GetCVar(row.enable) == "0" then C_CVar.SetCVar(row.enable, "1") end
    C_CVar.SetCVar(row.cvar, value / 100)
    Chat.FillVolumes()
end

-- the device the sound plays on, as in the game's Audio options: 0 is the system's default. The sound restarts,
-- or it stays on the old device
function Chat.SetSoundOutput(index)
    if index == tonumber(C_CVar.GetCVar("Sound_OutputDriverIndex")) then return end
    C_CVar.SetCVar("Sound_OutputDriverIndex", index)
    Sound_GameSystem_RestartSoundSystem()
end

-- read again at each opening: a headset can come and go
function Chat.FillSoundOutputs(menu)
    menu:SetupMenu(function(_, root)
        for index = 0, (Sound_GameSystem_GetNumOutputDrivers() or 0) - 1 do
            root:CreateRadio(Sound_GameSystem_GetOutputDriverNameByIndex(index) or tostring(index),
                function() return index == tonumber(C_CVar.GetCVar("Sound_OutputDriverIndex")) end,
                function() Chat.SetSoundOutput(index) end)
        end
    end)
end

function Chat.BuildVolumePanel()
    local box = Chat.VOLUME_BOX
    local panel = CreateFrame("Frame", "FlareUI_VolumePanel", UIParent)
    panel:SetFrameStrata("FULLSCREEN_DIALOG")
    panel:SetClampedToScreen(true)
    panel:EnableMouse(true)
    panel:Hide()
    panel.ground = panel:CreateTexture(nil, "BACKGROUND")
    panel.ground:SetAtlas("common-dropdown-bg")
    panel.ground:SetPoint("TOPLEFT", -10, 3)
    panel.ground:SetPoint("BOTTOMRIGHT", 10, -3)
    panel.ground:SetAlpha(0.925)
    panel.rows = {}
    local widest = 0
    for i, volume in ipairs(Chat.VOLUMES) do
        local row = CreateFrame("Frame", nil, panel)
        panel.rows[i] = row
        row.cvar, row.enable = volume[1], volume[2]
        row:SetHeight(box.ROW)
        row:SetPoint("TOPLEFT", box.SIDE, -box.TOP - (i - 1) * box.ROW)
        row:SetPoint("RIGHT", -box.SIDE, 0)
        row.label = row:CreateFontString(nil, "OVERLAY", "GameFontNormal")
        row.label:SetPoint("LEFT")
        row.label:SetText(_G[volume[3]] or volume[3])
        widest = math_max(widest, row.label:GetUnboundedStringWidth() or 0)
        row.value = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
        row.value:SetPoint("RIGHT")
        row.value:SetWidth(box.VALUE)
        row.value:SetJustifyH("RIGHT")
        row.value:SetWordWrap(false)
        row.holder = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
        row.holder:SetSize(box.SLIDER, 20)
        row.holder:SetPoint("RIGHT", -box.VALUE - box.GAP, 0)
        row.slider = row.holder.Slider
        row.slider:SetMinMaxValues(0, 100)
        row.slider:SetValueStep(1)
        row.slider:SetObeyStepOnDrag(true)
        row.slider:SetScript("OnValueChanged", function(_, value) Chat.SetVolumeRow(row, value) end)
        local function Wheel(_, delta) Chat.SetVolumeRow(row, row.slider:GetValue() + delta * box.WHEEL) end
        row:EnableMouseWheel(true)
        row:SetScript("OnMouseWheel", Wheel)
        row.slider:EnableMouseWheel(true)
        row.slider:SetScript("OnMouseWheel", Wheel)
    end
    -- under them, the sound's device
    local output = CreateFrame("Frame", nil, panel)
    panel.output = output
    output:SetHeight(box.OUTPUT)
    output:SetPoint("TOPLEFT", box.SIDE, -box.TOP - #panel.rows * box.ROW)
    output:SetPoint("RIGHT", -box.SIDE, 0)
    output.label = output:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    output.label:SetPoint("LEFT")
    output.label:SetText(_G.AUDIO_OUTPUT_DEVICE or "Output Device")
    widest = math_max(widest, output.label:GetUnboundedStringWidth() or 0)
    output.menu = CreateFrame("DropdownButton", nil, output, "WowStyle1DropdownTemplate")
    output.menu:SetWidth(box.SLIDER + box.GAP + box.VALUE)
    output.menu:SetPoint("RIGHT")
    panel:SetSize(math.ceil(widest) + box.GAP + box.SLIDER + box.GAP + box.VALUE + 2 * box.SIDE,
        #panel.rows * box.ROW + box.OUTPUT + box.TOP + box.BOTTOM)
    -- a click anywhere else closes it; one on its button is that button's own (mute, or the right-click that closes it)
    panel:SetScript("OnEvent", function(self, event)
        if event == "CVAR_UPDATE" then Chat.FillVolumes() return end
        if Chat.Over(self) or (self.owner and Chat.Over(self.owner)) then return end
        -- (the list of devices reaches past the panel)
        local list = output.menu.menu
        if list and Chat.Over(list) then return end
        self:Hide()
    end)
    panel:SetScript("OnShow", function(self)
        self:RegisterEvent("GLOBAL_MOUSE_DOWN")
        self:RegisterEvent("CVAR_UPDATE")
    end)
    panel:SetScript("OnHide", function(self) self:UnregisterAllEvents() end)
    tinsert(UISpecialFrames, "FlareUI_VolumePanel")   -- Escape closes it
    Chat.volumePanel = panel
    return panel
end

-- Opens it by the button (above it, or below in the screen's top half); a second right-click closes it
function Chat.VolumeMenu(owner)
    if ns.IsGamepadUI() then return end
    local panel = Chat.volumePanel or Chat.BuildVolumePanel()
    if panel:IsShown() and panel.owner == owner then panel:Hide() return end
    panel.owner = owner
    if GameTooltip:IsOwned(owner) then GameTooltip:Hide() end
    -- (by numbers, in the screen's own scale: the chat's button has a scale of its own)
    local scale = owner:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left, bottom = owner:GetLeft(), owner:GetBottom()
    if not canaccessallvalues(left, bottom) then left, bottom = nil, nil end
    left, bottom = (left or 0) * scale, (bottom or 0) * scale
    panel:ClearAllPoints()
    if bottom < UIParent:GetHeight() / 2 then
        panel:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, bottom + owner:GetHeight() * scale + 2)
    else
        panel:SetPoint("TOPLEFT", UIParent, "BOTTOMLEFT", left, bottom - 2)
    end
    Chat.FillSoundOutputs(panel.output.menu)
    panel:Show()
    Chat.FillVolumes()
end

function Chat:SetupVolumeButton(chatFrame, db)
    if not chatFrame.FlareUI_Skin then return end
    if not HeaderButtonShown(db, "volume") or IsPopped(chatFrame) then
        if chatFrame.FlareUI_VolumeBtn then chatFrame.FlareUI_VolumeBtn:Hide() end
        return
    end

    local btn = chatFrame.FlareUI_VolumeBtn
    local function UpdateIcon()
        local color = HEADER_ICON_COLOR
        local tex = Chat.VolumeIcon()
        if btn then
            -- struck bronze, like the other header icons
            if not btn.FlareUI_Icon then
                btn.FlareUI_Icon = btn:CreateTexture(nil, "ARTWORK")
                btn.FlareUI_Icon:SetAllPoints()
                btn:HookScript("OnMouseDown", HeaderButtonDown)
                btn:HookScript("OnMouseUp", HeaderButtonUp)
            end
            ns.BronzeIcon.Apply(btn.FlareUI_Icon, tex, color)
            if Chat.Over(btn) then ns.BronzeIcon.Paint(btn.FlareUI_Icon, color, true) end
        end
    end

    if not btn then
        btn = CreateFrame("Button", nil, chatFrame.FlareUI_Skin)
        chatFrame.FlareUI_VolumeBtn = btn
        btn:SetSize(28, 28)
        btn:RegisterForClicks("LeftButtonUp", "RightButtonUp")
        btn:EnableMouseWheel(true)

        btn:SetScript("OnEnter", function(self)
            ns.OwnGameTooltip(self, "ANCHOR_TOP")
            Chat.VolumeTip()
            GameTooltip:Show()
            Chat:HoverChat()
            UpdateIcon()
        end)

        btn:SetScript("OnLeave", function()
            GameTooltip:Hide()
            UpdateIcon()
        end)

        btn:RegisterEvent("CVAR_UPDATE")
        btn:SetScript("OnEvent", function(self, event, cvar)
            if event == "CVAR_UPDATE" and cvar == "Sound_MasterVolume" then UpdateIcon() end
        end)

        btn:SetScript("OnMouseWheel", function(self, delta)
            local current = tonumber(C_CVar.GetCVar("Sound_MasterVolume")) or 0
            local new = current + (delta * 0.05)
            if new > 1 then new = 1 elseif new < 0 then new = 0 end
            C_CVar.SetCVar("Sound_MasterVolume", new)
            if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
            if SELECTED_CHAT_FRAME then Chat:ShowChatFrame(SELECTED_CHAT_FRAME, GetDb()) end
        end)

        btn:SetScript("OnClick", function(self, button)
            if button == "RightButton" then Chat.VolumeMenu(self) return end
            local current = tonumber(C_CVar.GetCVar("Sound_MasterVolume")) or 0
            -- (one memory for every window's button: muted on one, another brings the same volume back)
            if current > 0 then Chat.volumeWas = current; C_CVar.SetCVar("Sound_MasterVolume", 0)
            else C_CVar.SetCVar("Sound_MasterVolume", Chat.volumeWas or 1) end
            if GameTooltip:IsOwned(self) then self:GetScript("OnEnter")(self) end
        end)
    end

    btn:Show()
    btn:ClearAllPoints()
    btn:SetScale(HEADER_ICON_SCALE)
    btn:SetPoint("TOPRIGHT", chatFrame.FlareUI_Skin, "TOPRIGHT", HeaderButtonX(db, "volume"), HEADER_ICON_Y)

    Chat.SetHeaderStrata(btn, 210)
    EnableHeaderDrag(btn, "volume")

    UpdateIcon()
end

-- The window's skin: dark dialog background at the chat's opacity, FlareUI's border (also the
-- settings previews' sample windows, here and in the damage meter's Meter tab)
function Chat.WindowBackdrop(skin, db)
    local bgTexture     = LSM:Fetch("background", "Blizzard Dialog Background Dark") or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
    local borderTexture = GetBorderFile(db)
    local inset         = BORDER_INSET
    skin:SetBackdrop({ bgFile = bgTexture, edgeFile = borderTexture, tile = false, tileSize = 0, edgeSize = ns.BorderEdgeSize(borderTexture, BORDER_SIZE), insets = { left = inset, right = inset, top = inset, bottom = inset } })
    skin:SetBackdropColor(1, 1, 1, db.opacity or 1)
    local border = ns.BORDER_COLOR
    skin:SetBackdropBorderColor(border.r, border.g, border.b, border.a)
    Chat.ApplyFrameStyleArt(skin, db)
end

-- Frame Style (chat.frameStyle, Modern by default): FlareUI takes the quest tracker's
-- FlareUI look: Blizzard's tracker title strip behind the tab row, its bottom line with the knobs along
-- the bottom border, FlareUI Thick, and no line under the tabs. The strips are the tracker's own
-- (ObjectiveTracker.lua Build.PlaceStrip), on two bands of the skin.
-- TOP 3.75 and FOOT_Y 2.5: the knobs on the Thick border's curve (measured in game);
-- the strips skip pixel snapping, though the game still draws whole pixels (steps under ~0.5 do not show)
-- no frame left to see: no border and a Background Opacity of 0% (Modern; the chat's and the meters' own). The
-- line under the header goes with it
function Chat.NoFrame(db)
    return db ~= nil and db.frameStyle ~= "flareui" and db.borderTexture == "None" and (tonumber(db.opacity) or 1) <= 0
end
Chat.FRAME_ART = { INSET = 8, TOP = 3.75, FOOT_Y = 2.5 }   -- the bottom line at 2.5 from the frame's bottom edge (its own number, not the tracker's)
-- (also the meters' skins, DamageMeter.PaintSkin; off: none whatever the style, a meter inside the chat)
function Chat.ApplyFrameStyleArt(skin, db, off)
    local OT = ns.ObjectiveTracker
    local B, TC = OT and OT.Build, OT and OT.C
    if not (B and TC and B.PlaceStrip) then return end
    local A = Chat.FRAME_ART
    if not skin.FlareUI_Band then
        local band = CreateFrame("Frame", nil, skin)
        band:SetPoint("TOPLEFT", skin, "TOPLEFT", A.INSET, -A.TOP)
        band:SetPoint("TOPRIGHT", skin, "TOPRIGHT", -A.INSET, -A.TOP)
        band:SetHeight(HEADER_HEIGHT)
        local foot = CreateFrame("Frame", nil, skin)
        foot:SetPoint("BOTTOMLEFT", skin, "BOTTOMLEFT", A.INSET, A.FOOT_Y)
        foot:SetPoint("BOTTOMRIGHT", skin, "BOTTOMRIGHT", -A.INSET, A.FOOT_Y)
        foot:SetHeight(1)
        skin.FlareUI_Band, skin.FlareUI_Foot = band, foot
    end
    local flare = db and db.frameStyle == "flareui" and not off
    if flare then
        local reach = B.ArtReach(TC.ART_TITLE)
        local leftOut = reach - TC.ART_KNOB_IN + TC.ART_TITLE_LEFT
        local rightOut = reach + TC.ART_TITLE_RIGHT - TC.ART_KNOB_IN - TC.ART_TITLE_LEFT
        B.PlaceStrip(skin.FlareUI_Band, TC.ART_TITLE, leftOut, rightOut)
        B.PlaceStrip(skin.FlareUI_Foot, TC.ART_TITLE, leftOut, rightOut, TC.ART_FOOT_BAND)
        for _, owner in ipairs({ skin.FlareUI_Band, skin.FlareUI_Foot }) do
            for _, tex in pairs(owner.ftStrip or {}) do
                tex:SetSnapToPixelGrid(false)
                tex:SetTexelSnappingBias(0)
            end
        end
    else
        B.HideStrip(skin.FlareUI_Band)
        B.HideStrip(skin.FlareUI_Foot)
    end
    if skin.Separator and not off then skin.Separator:SetShown(not flare and not Chat.NoFrame(db)) end
end

-- Details! in a chat tab (its "Tab Embed"): it sizes its windows from the window's Background, which
-- FlareUI hides but which still reaches past FlareUI's panel, and in two-window mode only once, 5 s
-- after login. With Details loaded, the (hidden) Background is the panel's inside, and Details fits
-- its windows again whenever the window changes size.
function Chat.FitDetailsEmbed(chatFrame)
    local details = _G.Details
    if not (type(details) == "table" and type(details.chat_embed) == "table") then return end
    local name = chatFrame and chatFrame:GetName()
    local bg = name and _G[name .. "Background"]
    if bg and bg.ClearAllPoints then
        local pad = TEXT_PADDING - BORDER_INSET
        bg:ClearAllPoints()
        bg:SetPoint("TOPLEFT", chatFrame, "TOPLEFT", -pad, pad)
        bg:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", pad, -pad)
    end
    if chatFrame.FlareUI_DetailsHooked then return end
    chatFrame.FlareUI_DetailsHooked = true
    local pending = false
    chatFrame:HookScript("OnSizeChanged", function(self)
        if pending then return end
        pending = true
        C_Timer.After(0.2, function()
            pending = false
            local embed = details.chat_tab_embed
            if InCombatLockdown() or not (type(embed) == "table" and embed.enabled)
                or details.chat_tab_embed_onframe ~= self or details.chat_embed.startup then return end
            pcall(details.chat_embed.DoEmbed, details.chat_embed)
        end)
    end)
end

-- A backdrop frame of FlareUI's works out its border pieces from its size whenever it changes, as FlareUI's
-- code (it is FlareUI's frame). The edit box can get a size the game hides from addons: the sum then errors
-- (Backdrop.lua SetupTextureCoordinates). It waits for a size it can read.
function Chat.GuardBackdrop(frame)
    if not frame or frame.FlareUI_Guarded or not frame.SetupTextureCoordinates or not issecretvalue then return end
    frame.FlareUI_Guarded = true
    local setup = frame.SetupTextureCoordinates
    frame.SetupTextureCoordinates = function(self, ...)
        if issecretvalue(self:GetWidth()) or issecretvalue(self:GetHeight()) or issecretvalue(self:GetEffectiveScale()) then
            return
        end
        return setup(self, ...)
    end
end

-- Blizzard lays the lines from the window's bottom edge and clips them at that edge (its FontStringContainer):
-- g, y, p and q on the last line lost their tails. The clip area reaches a little lower.
Chat.DESCENDER_ROOM = 3
function Chat.RoomForDescenders(chatFrame)
    local text = chatFrame and not chatFrame:IsForbidden() and chatFrame.FontStringContainer
    if not text or text.FlareUI_Room then return end
    text.FlareUI_Room = true
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", chatFrame, "TOPLEFT")
    text:SetPoint("BOTTOMRIGHT", chatFrame, "BOTTOMRIGHT", 0, -Chat.DESCENDER_ROOM)
end

local function CreateOrGetSkinFrame(chatFrame)
    local skin = chatFrame.FlareUI_Skin
    -- the Combat Log's text starts below its filter bar; its skin and separator stay where the others' are
    local raise = (chatFrame == _G.ChatFrame2) and COMBAT_BAR_SPACE or 0
    if not skin then
        skin = CreateFrame("Frame", nil, chatFrame, "BackdropTemplate")
        chatFrame.FlareUI_Skin = skin
        Chat.RoomForDescenders(chatFrame)
        Chat.windowsChanged = true   -- (a window new to the fades: the next pass, Chat:FadeApply)
        -- keeps Blizzard's gamepad cursor on the edit box, off FlareUI's tabs and buttons
        if ns.IsGamepadUI() then ns.IgnorePadNav(skin) end
        -- the line under the tab row
        local line = skin:CreateTexture(nil, "OVERLAY")
        line:SetTexture(SEPARATOR)
        line:SetHeight(8)
        line:SetPoint("TOPLEFT", chatFrame, "TOPLEFT", -TEXT_PADDING + BORDER_INSET + 2, 10 + raise)
        line:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", TEXT_PADDING - BORDER_INSET - 2, 10 + raise)
        skin.Separator = line
    end

    skin:ClearAllPoints()
    skin:SetPoint("BOTTOMLEFT", chatFrame, "BOTTOMLEFT", -TEXT_PADDING, -TEXT_PADDING)
    skin:SetPoint("TOPRIGHT", chatFrame, "TOPRIGHT", TEXT_PADDING, TEXT_PADDING + HEADER_HEIGHT + raise)
    if chatFrame.Selection then
        ns.FitEditModeBox(chatFrame, function() return chatFrame.FlareUI_Skin, 0, 0, 0, 0 end)
        -- Edit Mode's resize grip in the corner stays hidden
        local grip = chatFrame.EditModeResizeButton
        if grip and not grip.FlareUI_Hidden then
            grip.FlareUI_Hidden = true
            hooksecurefunc(grip, "Show", grip.Hide)
            grip:Hide()
        end
    end
    ns.CopyStrata(skin, chatFrame)
    skin:SetFrameLevel(math_max((chatFrame:GetFrameLevel() or 1) - 1, 0))
    return skin
end

-- A window's message font: FlareUI's chat font (Settings > Chat > Fonts), at the window's own size when
-- one was picked from its tab's Font Size menu (Chat.WindowFont)
function Chat:MessageFont(chatFrame, db)
    local path, size, flags = GetFontData(db.chatFont)
    return path, Chat.WindowFont(chatFrame) or size, flags
end

-- WINDOW FONT SIZES (FlareUI owns them). A tab's Font Size menu keeps a size per chat window
-- and per character (chat windows are each character's own): ns.CharDB().chatWindowFont[window ID]. None:
-- the window follows Settings > Chat > Fonts. Whisper and other temporary windows (IDs past
-- NUM_CHAT_WINDOWS) keep a pick for the session only. Blizzard's own size writes (its stored sizes at login,
-- a copy for a new window, a reset) are undone by the window's SetFont guard (Chat:StyleChatFrame).
-- Older picks saved in the profile (db.windowFontSize) move here once (Chat.MigrateWindowFonts).
Chat.FONT_SIZES = {}
for i = 8, 24 do Chat.FONT_SIZES[#Chat.FONT_SIZES + 1] = i end   -- (the Fonts tab's sizes)
function Chat.WindowFonts()
    local me = ns.CharDB and ns.CharDB()
    if not me then return nil end
    me.chatWindowFont = me.chatWindowFont or {}
    return me.chatWindowFont
end
function Chat.IsTemporaryWindow(id) return id > (NUM_CHAT_WINDOWS or 10) end
-- this window's own size, or nil (it follows the Fonts tab)
function Chat.WindowFont(chatFrame)
    local id = chatFrame and chatFrame.GetID and chatFrame:GetID()
    if type(id) ~= "number" then return nil end
    local size
    if Chat.IsTemporaryWindow(id) then size = chatFrame.FlareUI_FontSize
    else
        local list = Chat.WindowFonts()
        size = list and list[id]
    end
    return type(size) == "number" and size or nil
end
-- a pick from the tab's menu (nil: follow the Fonts tab again)
function Chat.SetWindowFont(chatFrame, size)
    local db = GetDb()
    if not (db and db.enabled and chatFrame and chatFrame.GetID) then return end
    if size ~= nil and type(size) ~= "number" then return end
    local id = chatFrame:GetID()
    if Chat.IsTemporaryWindow(id) then
        chatFrame.FlareUI_FontSize = size
    else
        local list = Chat.WindowFonts()
        if list then list[id] = size end
    end
    Chat:ApplyMessageFont(chatFrame, db)
end
-- a window closed: its own size goes (a whisper window's frame is reused for the next whisper)
function Chat.ForgetWindowFont(chatFrame)
    local id = chatFrame and chatFrame.GetID and chatFrame:GetID()
    if type(id) ~= "number" then return end
    chatFrame.FlareUI_FontSize = nil
    if not Chat.IsTemporaryWindow(id) then
        local list = Chat.WindowFonts()
        if list then list[id] = nil end
    end
end
-- once per character: the picks FlareUI kept in the profile (db.windowFontSize) move to this character
function Chat.MigrateWindowFonts(db)
    local me = ns.CharDB and ns.CharDB()
    if not (db and me) or me.chatWindowFontV1 or not (ns.PlayerGUID and ns.PlayerGUID()) then return end
    me.chatWindowFontV1 = true
    local old = db.windowFontSize
    if type(old) ~= "table" then return end
    local list = Chat.WindowFonts()
    for id, size in pairs(old) do
        if type(id) == "number" and not Chat.IsTemporaryWindow(id) and type(size) == "number" and list[id] == nil then
            list[id] = size
        end
    end
end

-- Increase Line Height: this much over the window's own spacing. Off never touches a window it didn't change.
local EXTRA_LINE_SPACING = 2
local function ApplyLineSpacing(chatFrame, db)
    if db.increaseLineHeight then
        if not chatFrame.FlareUI_BaseSpacing then chatFrame.FlareUI_BaseSpacing = chatFrame:GetSpacing() or 0 end
        chatFrame:SetSpacing(chatFrame.FlareUI_BaseSpacing + EXTRA_LINE_SPACING)
    elseif chatFrame.FlareUI_BaseSpacing then
        chatFrame:SetSpacing(chatFrame.FlareUI_BaseSpacing)
        chatFrame.FlareUI_BaseSpacing = nil
    end
end

-- a size change and back, under FlareUI's own guard (the font hook leaves it alone)
function Chat.RedrawFont(chatFrame, want)
    chatFrame.FlareUI_SettingFont = true
    chatFrame:SetFont(want.path, want.size + 1, want.flags)
    chatFrame:SetFont(want.path, want.size, want.flags)
    chatFrame.FlareUI_SettingFont = false
end

function Chat:ApplyMessageFont(chatFrame, db)
    local path, size, flags = self:MessageFont(chatFrame, db)
    -- (only when something changed: every SetFont lays out all of the window's lines again, and each
    -- Chat settings click reaches every window)
    local nowPath, nowSize, nowFlags = chatFrame:GetFont()
    if not (nowPath == path and nowSize and size and math_abs(nowSize - size) < 0.1 and (nowFlags or "") == (flags or "")) then
        chatFrame.FlareUI_SettingFont = true
        chatFrame:SetFont(path, size, flags)
        chatFrame.FlareUI_SettingFont = false
    end
    -- redrawn after loading screens like every FlareUI font (Core.lua ns.FontRedraw)
    local R = ns.FontRedraw
    if R and size and R.Wanted(path) then
        R.objects[chatFrame] = { path = path, size = size, flags = flags or "", redraw = Chat.RedrawFont }
    elseif R then
        R.objects[chatFrame] = nil
    end
    ns.ApplyShadow(chatFrame, db.chatFont)
    ApplyLineSpacing(chatFrame, db)
end

function Chat:StyleChatFrame(chatFrame, db)
    if not chatFrame or chatFrame:IsForbidden() then return end
    -- the main window is Edit Mode's chat system: its box goes on the skin and keeps it on screen
    -- (ns.FitEditModeBox); the others may be dragged partly off screen
    if not chatFrame.Selection then UnclampChatFrame(chatFrame) end

    StripBlizzardChatBackground(chatFrame)
    KillScrollBar(chatFrame)
    HideButtonFrame(chatFrame)
    RepositionScrollToBottomButton(chatFrame)
    UpdateCopyButton(chatFrame, db)

    if not chatFrame.FlareUI_ScriptHooked then
        chatFrame.FlareUI_ScriptHooked = true
        chatFrame:SetScript("OnUpdate", nil)
    end

    Chat.LineFadeOn(chatFrame, db)   -- Blizzard's line fading off, or Fade Old Lines

    -- (never SetMaxLines: it copies the lines other addons printed into a new history table,
    -- which is theirs from then on. Every line Blizzard adds ran as that addon's: errors every frame in
    -- battlegrounds, whose join and leave list holds hidden names)

    -- Blizzard's own alpha changes are overruled by FlareUI's target alpha
    if not chatFrame.FlareUI_AlphaHooked then
        Chat:SecureHook(chatFrame, "SetAlpha", function(frameParam, alpha)
            if frameParam.FlareUI_IgnoreAlpha or ns.IsGamepadUI() then return end
            local chatDb = GetDb()
            local target = chatDb and not Chat.Fades(chatDb) and 1 or frameParam.FlareUI_TargetAlpha
            if Chat.KeyHides() then target = 0 end
            if target and math_abs(alpha - target) > 0.001 then
                frameParam.FlareUI_IgnoreAlpha = true
                frameParam:SetAlpha(target)
                frameParam.FlareUI_IgnoreAlpha = false
            end
        end)
        chatFrame.FlareUI_AlphaHooked = true
    end

    local skin = CreateOrGetSkinFrame(chatFrame)
    Chat.WindowBackdrop(skin, db)
    Chat.FitDetailsEmbed(chatFrame)

    if not chatFrame.FlareUI_FontHooked then
        chatFrame.FlareUI_FontHooked = true
        -- anything else setting the font (Blizzard's font size) gets FlareUI's back
        Chat:SecureHook(chatFrame, "SetFont", function(frameParam, font, size)
            if frameParam.FlareUI_SettingFont then return end
            local chatDb = GetDb()
            if not (chatDb and chatDb.enabled) then return end
            -- the Gamepad UI has no FlareUI tab menu: Blizzard's Tab Settings > Font Size is a pick, kept
            -- as FlareUI's own (Chat.SetWindowFont) rather than undone
            if ns.IsGamepadUI() and frameParam.IsGamepadMenuOpen and frameParam:IsGamepadMenuOpen()
                    and type(size) == "number" then
                Chat.SetWindowFont(frameParam, math.floor(size + 0.5))
                return
            end
            local myPath, mySize = Chat:MessageFont(frameParam, chatDb)
            if not size or math_abs(size - mySize) > 0.1 or font ~= myPath then Chat:ApplyMessageFont(frameParam, chatDb) end
        end)
    end
    Chat:ApplyMessageFont(chatFrame, db)

    Chat:CreateCustomTabBar(chatFrame)
    Chat:UpdateCustomTabs(chatFrame, db)
    -- during Apply these run once after all windows (see Chat:Apply)
    if not Chat.applying then Chat:HideBlizzardTabs() end

    Chat:SetupVolumeButton(chatFrame, db)
    Chat:ApplyPopState(chatFrame)
    if not Chat.applying then Chat:StyleHeaderButtons() end
end

--------------------------------------------------
-- 15. POP-OUT WINDOWS
-- With Blizzard's tabs hidden, the tab menu's Pop Out undocks a window through Blizzard's functions,
-- which save its state, position and size. A popped window keeps the skin with only its own tab;
-- its tab and header drag it. The shared header buttons stay on the dock.
--------------------------------------------------
local POPOUT_GAP = 8   -- px between the main chat's skin and a popped window's, as first placed

function Chat:StartMovingWindow(chatFrame)
    if chatFrame.isLocked or not IsPopped(chatFrame) then return end
    chatFrame:SetMovable(true)
    chatFrame:StartMoving()
    chatFrame.FlareUI_Moving = true
end

function Chat:StopMovingWindow(chatFrame)
    if not chatFrame.FlareUI_Moving then return end
    chatFrame.FlareUI_Moving = nil
    chatFrame:StopMovingOrSizing()
    FCF_SavePositionAndDimensions(chatFrame)
end

-- The header of a popped window drags it; a docked window's skin takes no mouse
function Chat:ApplyPopState(chatFrame)
    local skin = chatFrame and chatFrame.FlareUI_Skin
    if not skin then return end
    local popped = IsPopped(chatFrame)
    if not skin.FlareUI_DragSetup then
        skin.FlareUI_DragSetup = true
        skin:RegisterForDrag("LeftButton")
        skin:SetScript("OnDragStart", function() Chat:StartMovingWindow(chatFrame) end)
        skin:SetScript("OnDragStop", function() Chat:StopMovingWindow(chatFrame) end)
    end
    skin:EnableMouse(popped)
end

-- Every window's tab bar, header buttons and drag state, after a window docks or pops out
function Chat:RefreshWindows()
    Chat.windowsChanged = true
    local db = GetDb()
    if not db then return end
    for _, cf in Windows() do
        if cf and cf.FlareUI_Skin and not cf:IsForbidden() then
            Chat:SetupVolumeButton(cf, db)
            Chat:UpdateCustomTabs(cf, db)
            Chat:ApplyPopState(cf)
        end
    end
    Chat:HideBlizzardTabs()
    Chat:StyleHeaderButtons()
end

-- Above the main chat at its size, the two skins POPOUT_GAP apart; beside it if that leaves the
-- screen, in the middle if that does too.
function Chat:PopOutWindow(chatFrame)
    local db = GetDb()
    local dock = _G.GeneralDockManager
    local host = dock and dock.primary
    if not (db and host) or not chatFrame.isDocked or chatFrame == host then return end
    local pad, header = TEXT_PADDING, HEADER_HEIGHT
    -- the main chat in UIParent's units (Edit Mode can scale it)
    local s = host:GetEffectiveScale() / UIParent:GetEffectiveScale()
    local left, bottom = (host:GetLeft() or 0) * s, (host:GetBottom() or 0) * s
    local right, top = (host:GetRight() or 0) * s, (host:GetTop() or 0) * s
    local width, height = right - left, top - bottom
    local screenW, screenH = UIParent:GetWidth(), UIParent:GetHeight()

    FCF_UnDockFrame(chatFrame)
    chatFrame:ClearAllPoints()
    local aboveY = top + pad + header + POPOUT_GAP + pad
    local besideX = right + pad + POPOUT_GAP + pad
    if aboveY + height + header + pad <= screenH then
        chatFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", left, aboveY)
    elseif besideX + width + pad <= screenW then
        chatFrame:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", besideX, bottom)
    else
        chatFrame:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
    end
    chatFrame:SetSize(width, height)
    FCF_CheckShowChatFrame(chatFrame)
    FCF_SetLocked(chatFrame, false)
    FCF_SavePositionAndDimensions(chatFrame)
    Chat:RefreshWindows()
    Chat:ShowChatFrame(chatFrame, db)
end

function Chat:DockWindow(chatFrame)
    local dock = _G.GeneralDockManager
    if not (dock and IsPopped(chatFrame)) then return end
    FCF_DockFrame(chatFrame, #dock.DOCKED_CHAT_FRAMES + 1, true)
    Chat:RefreshWindows()
end

--------------------------------------------------
-- 16. FADING
-- The chat's Visibility, fade speeds, Faded Opacity, fade group and Fade Delay are set
-- in its Edit Mode dialog and run by the Visibility module's fader (Modules/Visibility.lua, element
-- "chat"), which gives every chat window one alpha through FadeApply. The chat's own reasons to show
-- (FadeHold): typing (always), the pointer (with Mouseover ticked), New Messages, a window with the
-- gamepad, the Meter tab's Ignore Chat Fade and the settings page; it stays Fade Delay seconds after
-- the last one. ShowChatFrame is every caller's "show it now" (a tab click, a flashing invite).
--------------------------------------------------
Chat.fadeAlpha = 1   -- the fader's last alpha, which a window new to the chat starts at
Chat.holdUntil = 0   -- GetTime() until which the chat stays up (Fade Delay)

-- The chat fades away with any Visibility but Always (its fade group's, in one)
local function Fades(db)
    local V = db and ns.Visibility
    return V ~= nil and V.GetShow ~= nil and V:GetShow("chat") ~= "always"
end
Chat.Fades = Fades

-- Fade Delay, and whether New Messages is ticked (Edit Mode)
function Chat.FadeDelay()
    local V = ns.Visibility
    return V and V.GetFadeDelay and V:GetFadeDelay("chat") or 0
end
-- New Messages or Only Chat Messages ticked: lines wake the chat
function Chat.ShowsMessages()
    local V = ns.Visibility
    if not (V and V.HasToken) then return false end
    return V:HasToken("chat", "messages") or V:HasToken("chat", "chatonly")
end
-- Only Chat Messages ticked: only lines people write wake it (Chat.OnPeopleLine), never loot, skill-ups,
-- XP or system lines, nor a closing quest window. It wins over New Messages when both are ticked.
function Chat.ChatLinesOnly()
    local V = ns.Visibility
    return V and V.HasToken and V:HasToken("chat", "chatonly") or false
end

function Chat:SetChatFrameAlpha(chatFrame, alpha)
    if not chatFrame or chatFrame:IsForbidden() then return end
    if Chat.KeyHides() then alpha = 0 end
    -- the Gamepad UI: the controller focuses the chat (LB+RB+Down), so its alpha is never written there;
    -- an animation fades it (GamepadMode.lua ns.FadeBlizzard). The idle box and the meter tab are off there.
    if ns.IsGamepadUI() and ns.FadeBlizzard then
        chatFrame.FlareUI_TargetAlpha = alpha
        ns.FadeBlizzard(chatFrame, alpha)
        return
    end
    if ns.FadeBlizzard then ns.FadeBlizzard(chatFrame, nil) end
    local now = chatFrame:GetAlpha()
    if chatFrame.FlareUI_TargetAlpha == alpha and canaccessvalue(now) and now == alpha then return end
    chatFrame.FlareUI_TargetAlpha = alpha
    chatFrame.FlareUI_IgnoreAlpha = true
    chatFrame:SetAlpha(alpha)
    chatFrame.FlareUI_IgnoreAlpha = false
    Chat.FadeIdleBox(chatFrame)
    -- on the Meter tab the meter fades with the window it stands in
    if Chat:MeterTabActive() and chatFrame == SelectedDocked() then ns.DamageMeter:SetChatTabAlpha(alpha) end
end

-- The fader's alpha (Visibility.lua) onto every chat window FlareUI skins, docked or not
function Chat:FadeApply(alpha)
    Chat.fadeAlpha = alpha
    if not GetDb() then return end
    -- (the fader calls this ~18 times a second while it watches the pointer: with nothing changed since the
    -- last pass, every window already has its alpha)
    if not Chat.windowsChanged and Chat.FadeKey() == Chat.appliedKey then return end
    Chat.ApplyWindowFades()
    -- the Gamepad UI's tab bar is Blizzard's tabs in the dock: they fade with the chat
    local dock = _G.GeneralDockManager
    if dock and ns.IsGamepadUI() and ns.FadeBlizzard and not dock:IsForbidden() then
        ns.FadeBlizzard(dock, Chat.KeyHides() and 0 or alpha)
    end
end

-- The pointer on a header button, or on the meter in the Meter tab
function Chat.MouseOverHeader()
    for _, name in pairs(HEADER_BLIZZARD) do
        local btn = _G[name]
        if btn and btn:IsVisible() and Chat.Over(btn) then return true end
    end
    if Chat:MeterTabActive() and ns.DamageMeter:ChatTabMouseOver() then return true end
    return false
end

-- whether this edit box is being typed in. A whisper window made while the game hides names can give a
-- hidden answer: then Blizzard's own active box decides
function Chat.BoxFocused(box)
    if not box then return false end
    local focused = box:HasFocus()
    if canaccessvalue(focused) then return focused and true or false end
    return ChatFrameUtil ~= nil and ChatFrameUtil.GetActiveWindow ~= nil and ChatFrameUtil.GetActiveWindow() == box
end

-- Is any chat window being typed in? The frame with the keyboard says it at once (asking
-- every window's box, 20 times a second, was the dearest part of the chat's fading); Blizzard's active
-- box too, for one whose answer is hidden
function Chat.Typing()
    local focus
    if GetCurrentKeyBoardFocus then
        focus = GetCurrentKeyBoardFocus()
        if canaccessvalue(focus) and focus == nil then
            local active = ChatFrameUtil and ChatFrameUtil.GetActiveWindow and ChatFrameUtil.GetActiveWindow()
            return active ~= nil and Chat.BoxFocused(active)
        end
    end
    for _, cf in Windows() do
        if cf and not cf:IsForbidden() and Chat.BoxFocused(cf.editBox) then return true end
    end
    return false
end

-- Reasons that show the chat whatever its Visibility: an open edit box (typing), a window with the
-- gamepad (the Gamepad UI's chat), Ignore Chat Fade on the Meter tab, Settings > Chat open
function Chat.InUse()
    if Chat.settingsPreview or Chat.Typing() then return true end
    if ns.IsGamepadUI() then
        for _, cf in Windows() do
            if cf and not cf:IsForbidden() and cf.HasGamepadFocus and cf:IsVisible() and cf:HasGamepadFocus() then return true end
        end
    end
    return false
end
function Chat.ChatWanted()
    if Chat.InUse() then return true end
    if Chat:MeterTabActive() and ns.DamageMeter:ChatTabIgnoresFade() then return true end
    return false
end

-- FADE OLD LINES (off): Blizzard's own line fading
-- (ScrollingMessageFrame: a line stays Time Visible seconds, then fades over Fade Duration), oldest
-- first. Time Visible is the chat's Fade Delay (at least 3 s, so a line can be read). Lines come back
-- when the pointer is on the window, when typing, and when scrolling (Blizzard's own). Off gives the
-- old FlareUI setting: lines never fade.
Chat.LINE_FADE_TIME = 3      -- seconds a line takes to fade
Chat.LINE_MIN_VISIBLE = 3    -- shortest time a line stays

-- KEEP MESSAGES SHOWN (Edit Mode Fading, beside Fade Old Lines, off): the
-- frame, tabs and buttons follow the chat's Visibility, the lines don't: they ignore the window's fade
-- (any Visibility). Fade Old Lines still fades each line on its own.
function Chat.KeepMessages(chatFrame, db)
    local text = chatFrame and chatFrame.FontStringContainer
    if not (text and text.SetIgnoreParentAlpha) then return end
    local on = db and db.keepMessages and not Chat.KeyHides() and true or false
    if text.FlareUI_KeepMessages ~= on then
        text.FlareUI_KeepMessages = on
        text:SetIgnoreParentAlpha(on)
    end
end

function Chat.LineFadeOn(chatFrame, db)
    if not chatFrame or chatFrame:IsForbidden() then return end
    Chat.KeepMessages(chatFrame, db)
    if db and db.fadeLines then
        Chat.WatchLines(true)
        chatFrame:SetTimeVisible(math_max(Chat.LINE_MIN_VISIBLE, Chat.FadeDelay()))
        chatFrame:SetFadeDuration(Chat.LINE_FADE_TIME)
        chatFrame:SetFading(not chatFrame.FlareUI_LinesHeld)   -- (not under the pointer)
    else
        chatFrame:SetFading(false)
        chatFrame:SetTimeVisible(9999)
    end
end

function Chat.ApplyLineFade()
    local db = GetDb()
    if not db then return end
    for _, cf in Windows() do
        if cf and cf.FlareUI_Skin and not cf:IsForbidden() then
            Chat.LineFadeOn(cf, db)
            if not db.fadeLines and cf.ResetAllFadeTimes then cf:ResetAllFadeTimes() end
        end
    end
    Chat.WatchLines(db.enabled and db.fadeLines)
end

-- The faded lines come back with the pointer on a window or its edit box in use. A light watcher,
-- ten checks a second, only while Fade Old Lines is on. Only the change counts: on arrival the
-- lines come back once and stop fading; on leaving they fade again from then. Resetting them on every
-- check redrew the lines every time, so a link's tooltip flickered and a click on a name
-- or a link was lost.
function Chat.WatchLines(on)
    local watcher = Chat.lineWatcher
    if not on then
        if watcher then watcher:Hide() end
        for _, cf in Windows() do if cf then cf.FlareUI_LinesHeld = nil end end
        return
    end
    if not watcher then
        watcher = CreateFrame("Frame")
        Chat.lineWatcher = watcher
        watcher:SetScript("OnUpdate", function(self, elapsed)
            self.wait = (self.wait or 0) + elapsed
            if self.wait < 0.1 then return end
            self.wait = 0
            for _, cf in Windows() do
                if cf and cf.FlareUI_Skin and not cf:IsForbidden() and cf.ResetAllFadeTimes then
                    local held = cf:IsVisible() and (Chat.Over(cf) or Chat.BoxFocused(cf.editBox)) or false
                    -- (the fading itself is checked too: Blizzard's gamepad focus turns it back on)
                    if held ~= (cf.FlareUI_LinesHeld or false) or (held and cf:GetFading()) then
                        cf.FlareUI_LinesHeld = held or nil
                        cf:ResetAllFadeTimes()
                        cf:SetFading(not held)
                    end
                end
            end
        end)
    end
    watcher:Show()
end

-- POP-OUT WINDOWS FADE ON THEIR OWN: the docked windows share
-- one timer, each popped-out window has its own. A new line, a tab click or the pointer holds only that
-- window's timer, so a loot window lights up alone. The chat's shared reasons (its ticked conditions,
-- typing, the gamepad, the settings page, a fade group) still show every window.
Chat.windowHolds = {}   -- [window or "dock"] = GetTime() until which it stays up

-- (nil: the dock)
local function HoldKey(chatFrame) return chatFrame and IsPopped(chatFrame) and chatFrame or "dock" end

-- How long a reason to show holds the chat: Fade Delay, and never less than HOLD_MIN. (At Fade Delay 0
-- a hold would end the moment it began, so the pointer and every ticked condition would never show the
-- chat. HOLD_MIN outlasts the fader's check, which renews it while the reason lasts.)
Chat.HOLD_MIN = 0.2
function Chat.HoldTime(least)
    return math_max(Chat.FadeDelay(), least or Chat.HOLD_MIN)
end

local function HoldWindow(chatFrame, now, least)
    local key = HoldKey(chatFrame)
    local was = Chat.windowHolds[key] or 0
    if was <= now then Chat.windowsChanged = true end   -- (newly held: its target may change, ApplyWindowFades)
    Chat.windowHolds[key] = math_max(was, now + Chat.HoldTime(least))
end

-- The pointer over a frame, false when the game hides the answer from addons (a hidden answer used raw stopped
-- the whole check, and the window could stop showing on mouseover)
function Chat.Over(frame)
    local over = frame:IsMouseOver()
    return canaccessvalue(over) and over == true
end

-- The pointer on a shown chat window (its skin, its tab bar) holds that window; on a header button or
-- the meter in the Meter tab, the dock
function Chat.HoldMouseWindows(now)
    local any = false
    for _, cf in Windows() do
        if cf and not cf:IsForbidden() and cf:IsVisible() and (Chat.Over(cf)
                or (cf.FlareUI_Skin and Chat.Over(cf.FlareUI_Skin))
                or (cf.FlareUI_TabBar and cf.FlareUI_TabBar:IsVisible() and Chat.Over(cf.FlareUI_TabBar))) then
            HoldWindow(cf, now)
            any = true
        end
    end
    if not any and Chat.MouseOverHeader() then
        HoldWindow(nil, now)
        any = true
    end
    return any
end

-- Is this window up by itself (a shared reason, or its own timer)?
local function WindowHeld(chatFrame, now)
    if now < Chat.holdUntil then return true end
    return now < (Chat.windowHolds[HoldKey(chatFrame)] or 0)
end

-- The fader asks this for the chat (ruled: its ticked conditions hold; mouseOK: Mouseover ticked).
-- A shared reason holds every window Fade Delay seconds from now; a window's own reason, that window.
-- With none left, it shows until the last runs out.
function Chat.FadeHold(ruled, mouseOK)
    if not GetDb() then return true end
    local now = GetTime()
    if ruled or Chat.ChatWanted() then
        -- newly held: a window that faded alone comes back, though the fader's own alpha stays the same
        if Chat.holdUntil <= now then Chat.windowsChanged = true end
        Chat.holdUntil = math_max(Chat.holdUntil, now + Chat.HoldTime())
    end
    if mouseOK then Chat.HoldMouseWindows(now) end
    local held = now < Chat.holdUntil
    for key, untilTime in pairs(Chat.windowHolds) do
        -- (gone from the list, the ticker can't see it ran out: it is told)
        if now < untilTime then held = true else Chat.windowHolds[key], Chat.windowsChanged = nil, true end
    end
    Chat.lastHeld = held
    if held then Chat.StartWindowTicker() end
    return held
end

-- Each window's alpha: a window that is up follows the fader's alpha; one that isn't (another window
-- holds the chat up) fades down to Faded Opacity on its own at the chat's Hide Speed, and comes back at
-- its Show Speed. With the chat shown for a reason outside it (a fade group), every window follows.
local function WindowTarget(cf, now, alpha, minAlpha)
    if not Chat.lastHeld then return alpha end          -- shown by a fade group, or fading out together
    -- Edit Mode shows every window, whatever its Visibility: the fader skips FadeHold there, so lastHeld
    -- is stale, and a window whose own hold ran out would fade away under its mover
    local editMode = _G.EditModeManagerFrame
    if editMode and editMode:IsShown() then return alpha end
    if WindowHeld(cf, now) then return alpha end
    return math_min(alpha, minAlpha)
end

Chat.windowStages = setmetatable({}, { __mode = "k" })   -- window -> its Slower fade's rest timer

-- what the windows' alphas follow, besides their holds (FadeApply skips a pass while it stands)
function Chat.FadeKey()
    local V, db = ns.Visibility, GetDb()
    local fades = db and Fades(db) and V ~= nil
    local editMode = _G.EditModeManagerFrame
    return tostring(Chat.fadeAlpha) .. (Chat.lastHeld and "h" or "-") .. (fades and V:GetMinAlpha("chat") or "off")
        .. ((editMode and editMode:IsShown()) and "e" or "-") .. (ns.IsGamepadUI() and "g" or "-")
end
function Chat.ApplyWindowFades(elapsed)
    Chat.windowsChanged = nil
    Chat.appliedKey = Chat.FadeKey()
    local now, alpha = GetTime(), Chat.fadeAlpha or 1
    local V, db = ns.Visibility, GetDb()
    local fades = db and Fades(db) and V ~= nil
    local minAlpha = fades and V:GetMinAlpha("chat") / 100 or 1
    local inTime = fades and ns.FadeTime(V:GetFadeIn("chat")) or 0
    local outTime = fades and ns.FadeTime(V:GetFadeOut("chat")) or 0
    local staged = fades and V:GetFadeOut("chat") == "slower"
    local span = math_max(0.01, 1 - minAlpha)
    local moving = false
    for _, cf in Windows() do
        -- (the ticker, elapsed, leaves the windows that aren't on screen to the fader's own pass)
        if cf and cf.FlareUI_Skin and not cf:IsForbidden() and (not elapsed or cf:IsVisible()) then
            local target = fades and WindowTarget(cf, now, alpha, minAlpha) or alpha
            local value = cf.FlareUI_WindowAlpha or alpha
            -- a window following the fader stays on it; one that left it (faded alone) moves on its own
            if target < alpha then cf.FlareUI_FadesAlone = true end
            if not cf.FlareUI_FadesAlone then
                value = target
            elseif value > target and target == alpha then
                value = target                               -- the fader is lower: down with it at once
            elseif elapsed then
                if value < target then
                    if Chat.windowStages[cf] then Chat.windowStages[cf].stageHold = nil end
                    value = inTime > 0 and math_min(target, value + span * elapsed / inTime) or target
                elseif value > target then
                    if staged then
                        -- Slower: down to the resting opacity, rest, then finish (Core.lua)
                        Chat.windowStages[cf] = Chat.windowStages[cf] or {}
                        value = ns.StagedFall(Chat.windowStages[cf], value, target, elapsed)
                    else
                        value = outTime > 0 and math_max(target, value - span * elapsed / outTime) or target
                    end
                end
            end
            if value >= target and Chat.windowStages[cf] then Chat.windowStages[cf].stageHold = nil end
            if value == alpha then cf.FlareUI_FadesAlone = nil end
            if value ~= target then moving = true end
            cf.FlareUI_WindowAlpha = value
            Chat:SetChatFrameAlpha(cf, value)
        end
    end
    if moving and not elapsed then
        Chat.StartWindowTicker()
        Chat.windowTicker.moving = true   -- (one already running at rest would skip its passes)
    end
    return moving
end

-- Runs while the chat is held by a window's own reason or a window is still moving to its alpha, so a
-- window's timer running out is seen while the fader itself stands still
function Chat.StartWindowTicker()
    local ticker = Chat.windowTicker
    if not ticker then
        ticker = CreateFrame("Frame")
        Chat.windowTicker = ticker
        ticker:Hide()
        ticker:SetScript("OnUpdate", function(self, elapsed)
            self.wait = (self.wait or 0) + elapsed
            if self.wait < 0.05 then return end
            local step = self.wait
            self.wait = 0
            local now = GetTime()
            local anyOwn, ran = false, false
            local last = self.lastPass or 0
            if Chat.holdUntil > last and Chat.holdUntil <= now then ran = true end
            for _, untilTime in pairs(Chat.windowHolds) do
                if now < untilTime then anyOwn = true end
                if untilTime > last and untilTime <= now then ran = true end
            end
            -- (nothing moving and no window's hold ran out since the last pass: every window would get the
            -- alpha it has. A held chat ticked all of them 20 times a second for nothing)
            if self.moving == false and not ran and not Chat.windowsChanged then
                if not anyOwn then self:Hide() end
                return
            end
            self.lastPass = now
            local moving = Chat.ApplyWindowFades(step)
            self.moving = moving
            if not moving and not anyOwn then self:Hide() end
        end)
    end
    if not ticker:IsShown() then ticker.moving = nil; ticker.wait = 0; ticker:Show() end
end

-- SHOW/HIDE CHAT (Key Bindings > AddOns > FlareUI): the key hides every chat window, whatever the chat's
-- Visibility, new lines, the pointer or Keep Messages Shown say, and pressed again gives them back. Alpha only,
-- so it works in a fight. Typing, the settings page and Edit Mode show it meanwhile. Not saved: a reload shows it.
BINDING_NAME_FLAREUI_CHAT = L["Show/Hide Chat"]
function Chat.KeyHides() return Chat.keyHidden == true and not Chat.keyPeek end
function Chat.KeyPeek()
    local editMode = _G.EditModeManagerFrame
    return editMode ~= nil and editMode:IsShown() or Chat.InUse()
end
function Chat.ApplyKeyHidden()
    local db = GetDb()
    for _, cf in Windows() do
        if cf and cf.FlareUI_Skin and not cf:IsForbidden() then Chat.KeepMessages(cf, db) end
    end
    Chat.windowsChanged = true
    Chat:FadeApply(Chat.fadeAlpha or 1)
end
function Chat:ToggleHidden()
    local db, first = GetDb(), _G.ChatFrame1
    -- (the chat module off, or another chat addon's windows)
    if not (db and db.enabled and first and first.FlareUI_Skin) then return end
    Chat.keyHidden = not Chat.keyHidden or nil
    Chat.keyPeek = Chat.keyHidden and Chat.KeyPeek() or nil
    if not Chat.keyWatcher then
        Chat.keyWatcher = CreateFrame("Frame")
        Chat.keyWatcher:SetScript("OnUpdate", function(self, elapsed)
            self.wait = (self.wait or 0) + elapsed
            if self.wait < 0.05 then return end
            self.wait = 0
            local peek = Chat.KeyPeek() or nil
            if peek == Chat.keyPeek then return end
            Chat.keyPeek = peek
            Chat.ApplyKeyHidden()
        end)
    end
    Chat.keyWatcher:SetShown(Chat.keyHidden == true)
    Chat.ApplyKeyHidden()
end
function FlareUI_ToggleChat() Chat:ToggleHidden() end

-- Shows the chat (fading in) and restarts its hold
function Chat:ShowChatFrame(chatFrame, db)
    if not (chatFrame and db) or chatFrame:IsForbidden() then return end
    if not Fades(db) then
        Chat:SetChatFrameAlpha(chatFrame, 1)
        return
    end
    -- a window new to the chat (a whisper window) starts where the others are
    if chatFrame.FlareUI_TargetAlpha == nil then Chat:SetChatFrameAlpha(chatFrame, Chat.fadeAlpha) end
    -- this window's own timer (the dock's, for a docked one): a popped-out window lights up alone
    -- (with Fade Delay 0 a new line held it for no time at all: it never came back)
    HoldWindow(chatFrame, GetTime(), Chat.LINE_MIN_VISIBLE)
    Chat.StartWindowTicker()
    if Chat.wakeHeld then
        Chat.wakeWanted = true
    elseif ns.Visibility and ns.Visibility.Wake then
        ns.Visibility:Wake()
    end
end

-- Several windows shown together: one fader wake after the last, not one per window (each wake
-- re-checks every faded frame on the spot). An error inside is reported and never leaves wakes held.
function Chat.WithOneWake(fn, ...)
    if Chat.wakeHeld then return fn(...) end
    Chat.wakeHeld, Chat.wakeWanted = true, nil
    local ok, err = pcall(fn, ...)
    Chat.wakeHeld = nil
    if Chat.wakeWanted then
        Chat.wakeWanted = nil
        if ns.Visibility and ns.Visibility.Wake then ns.Visibility:Wake() end
    end
    if not ok then geterrorhandler()(err) end
end

-- A hover on a tab, a header button or the volume: the fader sees the pointer (with Mouseover
-- ticked) on its next check; woken now so it doesn't wait for it
function Chat:HoverChat()
    if ns.Visibility and ns.Visibility.Wake and Fades(GetDb()) then ns.Visibility:Wake() end
end

-- Switching tabs: the window shown takes the chat's alpha at once (a hidden tab's window could still
-- hold an older one)
function Chat:TakeOverFromDock(chatFrame)
    local db = GetDb()
    if not (db and chatFrame and chatFrame.FlareUI_Skin) or chatFrame:IsForbidden() then return end
    if not Fades(db) then Chat:SetChatFrameAlpha(chatFrame, 1) return end
    -- it takes the dock's alpha (a docked window that faded alone takes that, not the fader's)
    local dockAlpha
    for _, cf in Windows() do
        if cf ~= chatFrame and cf and cf.isDocked and cf.FlareUI_WindowAlpha then dockAlpha = cf.FlareUI_WindowAlpha break end
    end
    chatFrame.FlareUI_WindowAlpha = dockAlpha or Chat.fadeAlpha
    chatFrame.FlareUI_FadesAlone = dockAlpha ~= nil and dockAlpha ~= Chat.fadeAlpha or nil
    Chat:SetChatFrameAlpha(chatFrame, chatFrame.FlareUI_WindowAlpha)
end

--------------------------------------------------
-- 17. EVENT HANDLERS
--------------------------------------------------
function Chat:RefreshForEditMode()
    local db = GetDb()
    if not db or not db.enabled then return end
    Chat.WithOneWake(function()
        for _, cf in Windows() do
            if cf and cf.FlareUI_Skin and not cf:IsForbidden() then
                self:ShowChatFrame(cf, db)
            end
        end
    end)
end

-- Settings > Chat open: the windows stay fully shown (Background Opacity can be seen); afterwards they
-- fade on their usual timer
function Chat:SetSettingsPreview(on)
    on = on and true or false
    if self.settingsPreview == on then return end
    self.settingsPreview = on
    self:RefreshForEditMode()   -- shown, their hold restarted
end

-- the chat comes back after a quest or gossip window (with New Messages ticked)
function Chat:OnNPCInteractionEnd()
    if SELECTED_CHAT_FRAME and Chat.ShowsMessages() and not Chat.ChatLinesOnly() then self:ShowChatFrame(SELECTED_CHAT_FRAME, GetDb()) end
end

--------------------------------------------------
-- 18. APPLY
--------------------------------------------------
-- Only lines people write light a tab: said, yelled, party, raid, guild, whispers, channels,
-- instance; never NPCs, loot, money or the system. Each people line's Tab Glow kind
-- (chat.unreadGlow): Say also has emotes, Party the instance chat, Guild the officer chat;
-- CHANNEL1..n count as channel (Chat.LineKind)
Chat.GLOW_KIND = { SAY = "say", EMOTE = "say", TEXT_EMOTE = "say", YELL = "yell",
    PARTY = "party", PARTY_LEADER = "party", INSTANCE_CHAT = "party", INSTANCE_CHAT_LEADER = "party",
    RAID = "raid", RAID_LEADER = "raid", RAID_WARNING = "raid", GUILD = "guild", OFFICER = "guild",
    WHISPER = "whisper", BN_WHISPER = "whisper", CHANNEL = "channel",
    -- community channels shown in the chat come as CHAT_MSG_COMMUNITIES_CHANNEL; Discord guild chat
    COMMUNITIES_CHANNEL = "channel", GUILD_DISCORD = "guild" }
-- a chat type's Tab Glow kind by its name ("GUILD", "CHANNEL5"), nil for lines no person wrote
function Chat.KindOfType(name)
    if type(name) ~= "string" then return nil end
    return Chat.GLOW_KIND[name] or (name:find("^CHANNEL%d") and "channel") or nil
end
-- the line's Tab Glow kind, nil for lines no person wrote. Every line people write reaches AddMessage
-- with its event (CHAT_MSG_GUILD, CHAT_MSG_CHANNEL...) as the 8th value, which names the kind for
-- sure; the chat type number (ChatTypeInfo[type].id, the 5th) is only the fallback. The numbers map
-- to kinds through the people types alone: other ChatTypeInfo entries can share an id (a table copied
-- with CopyTable, as Blizzard's SMART_WHISPER is, or another addon's) and would take the number over.
function Chat.LineKind(typeID, event)
    if event ~= nil and canaccessvalue(event) and type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_" then
        return Chat.KindOfType(event:sub(10))
    end
    if typeID == nil or not canaccessvalue(typeID) or type(typeID) ~= "number" then return nil end
    local byID = Chat.glowKindByID
    if not byID or byID[typeID] == nil then
        byID = {}
        for name, info in pairs(ChatTypeInfo) do
            local kind = Chat.KindOfType(name)
            if kind and type(info) == "table" and type(info.id) == "number" then byID[info.id] = kind end
        end
        Chat.glowKindByID = byID
        -- an id no people type has stays unknown (false), so it isn't looked up again
        if byID[typeID] == nil then byID[typeID] = false end
    end
    return byID[typeID] or nil
end

-- every message (combat log lines included) lands here, so it returns early where it can
local function OnChatMessage(chatFrame, text, r, g, b, typeID, _, _, event)
    local db = GetDb()
    -- the Combat Log out of sight (Hide Combat Log, or another tab picked) still gets every combat line, with
    -- nothing to show or wake
    if chatFrame == _G.ChatFrame2 and ((db and db.hideCombatLog) or not chatFrame:IsVisible()) then return end
    UpdateScrollToBottomVisibility(chatFrame)
    -- a line into a hidden window (another tab is selected) marks its tab unread; never the Combat
    -- Log's, which never stops; only the kinds ticked in Tab Glow, never on a muted tab. Every such
    -- line, not only the first: the glow takes the newest one's colour (GLOW COLOURS)
    if chatFrame ~= _G.ChatFrame2 and not chatFrame:IsShown() and Chat.LineGlows(chatFrame, typeID, db, event) then
        local recoloured = Chat.SetUnreadColor(chatFrame, r, g, b, event)
        if not Chat.unread[chatFrame] or recoloured then
            Chat.unread[chatFrame] = true
            Chat.UnreadChangedSoon()
        end
    end
    -- a line into a window that isn't shown (another tab) doesn't wake the chat: its tab lights up
    -- (New Messages ticked: the chat fades, as Always can't be ticked with it)
    -- One wake per window per frame: a busy window (the Combat Log in a raid) takes hundreds of lines a
    -- second, and every line after the first in the same frame would set the same hold (GetTime() doesn't
    -- move within a frame) and wake the fader again. The first line still wakes it at once. The rest of
    -- the frame's lines also skip the conditions' checks, which give the same answer within the frame.
    local now = GetTime()
    if db and chatFrame.FlareUI_LineWokeAt ~= now and chatFrame:IsVisible() then
        chatFrame.FlareUI_LineWokeAt = now
        if Chat.ShowsMessages() and not Chat.ChatLinesOnly() then Chat:ShowChatFrame(chatFrame, db) end
    end
    -- a line under the Meter tab lights its window's tab (not the Combat Log's, which never stops)
    if Chat:MeterTabActive() and chatFrame ~= _G.ChatFrame2 and chatFrame == SelectedDocked()
        and Chat.LineGlows(chatFrame, typeID, db, event) then
        local recoloured = Chat.SetUnreadColor(chatFrame, r, g, b, event)
        if not meterUnread[chatFrame] then
            meterUnread[chatFrame] = true
            MarkUnread(chatFrame)
            Chat.UnreadChangedSoon()
        elseif recoloured then
            Chat.UnreadChangedSoon()
        end
    end
end

local function OnChatEnter()
    Chat:HoverChat()
end

function Chat:SetupAutoHide(db)
    if not db then return end
    Chat.SetupLineWake()
    -- CHAT_FRAMES also lists the whisper windows (ChatFrame11 and up)
    Chat.WithOneWake(function()
        for _, name in ipairs(CHAT_FRAMES or {}) do
            local frame = _G[name]
            if frame and not frame:IsForbidden() then
                Chat:HookAutoHide(frame)
                Chat:ShowChatFrame(frame, db)
            end
        end
    end)
end

function Chat:HookAutoHide(frame)
    if frame.FlareUI_AutoHideHooked then return end
    frame.FlareUI_AutoHideHooked = true
    Chat:SecureHookScript(frame, "OnEnter", OnChatEnter)
    Chat:SecureHook(frame, "AddMessage", OnChatMessage)
    -- its edit box keeps it shown while open: see EditExtras.Setup (Blizzard's focus announcement)
end

-- New Messages from the chat events as well: a line people write (say, party, raid, instance, guild,
-- officer, whispers, channels) wakes the chat when a shown window takes it. A window takes a chat type
-- when it is registered for its event, which is how Blizzard's chat picks the lines each window shows
-- (party = CHAT_MSG_PARTY and CHAT_MSG_PARTY_LEADER, two message groups); numbered and community
-- channels go by the window's channel list, as in Blizzard's handler. This wake doesn't depend on
-- the AddMessage hook above, which sits in a chain with every other hook on the window's AddMessage.
Chat.WAKE_GROUPS = { "SAY", "EMOTE", "YELL", "WHISPER", "BN_WHISPER", "PARTY", "PARTY_LEADER", "RAID",
    "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "GUILD", "OFFICER",
    "GUILD_DISCORD", "COMMUNITIES_CHANNEL" }
Chat.WAKE_CHANNEL = { CHAT_MSG_CHANNEL = true, CHAT_MSG_COMMUNITIES_CHANNEL = true }

-- whether a window shows this channel's lines (Blizzard's test: the zone channel's ID, or the name
-- without its number); a secret channel can't be checked, so it counts
function Chat.WindowHasChannel(cf, zoneID, name)
    if not (canaccessvalue(zoneID) and canaccessvalue(name)) then return true end
    local upper = type(name) == "string" and name:upper() or nil
    local zones = cf.zoneChannelList
    for index, value in pairs(cf.channelList or {}) do
        if type(zoneID) == "number" and zoneID > 0 and zones and zones[index] == zoneID then return true end
        if upper and type(value) == "string" and value:upper() == upper then return true end
    end
    return false
end

function Chat.OnPeopleLine(_, event, ...)
    local db = GetDb()
    if not (db and db.enabled and Chat.ShowsMessages()) then return end
    -- a sender hidden in a cinematic's letterbox: Blizzard shows the line only there
    local letterbox = select(16, ...)
    if canaccessvalue(letterbox) and letterbox then return end
    Chat.WithOneWake(Chat.WakeForLine, db, event, select(7, ...), select(9, ...))
end

-- Every shown window that takes the line (the docked ones count once). A whisper comes back for its tab in
-- the dock too, whichever tab is on screen: the chat stayed faded while its tab glowed
Chat.WAKE_HIDDEN = { CHAT_MSG_WHISPER = true, CHAT_MSG_BN_WHISPER = true }
function Chat.WakeForLine(db, event, zoneID, name)
    local channel, whisper, dock = Chat.WAKE_CHANNEL[event], Chat.WAKE_HIDDEN[event], false
    for _, cf in Windows() do
        if cf and cf.FlareUI_AutoHideHooked and not cf:IsForbidden() and cf:IsEventRegistered(event)
                and (cf:IsVisible() or (whisper and cf.isDocked and not Chat.TabMuted(cf, db)))
                and (not channel or Chat.WindowHasChannel(cf, zoneID, name)) then
            local popped = IsPopped(cf)
            if popped or not dock then Chat:ShowChatFrame(cf, db) end
            dock = dock or not popped
        end
    end
end

-- once: every event of those message groups (an event this client lacks is skipped)
function Chat.SetupLineWake()
    if Chat.lineWaker then return end
    local f = CreateFrame("Frame")
    Chat.lineWaker = f
    local events = { CHAT_MSG_CHANNEL = true }
    for _, group in ipairs(Chat.WAKE_GROUPS) do
        for _, event in ipairs(ChatTypeGroup and ChatTypeGroup[group] or {}) do
            if type(event) == "string" and event:sub(1, 9) == "CHAT_MSG_" then events[event] = true end
        end
    end
    for event in pairs(events) do pcall(f.RegisterEvent, f, event) end
    f:SetScript("OnEvent", Chat.OnPeopleLine)
end

-- Formatting lives in the line rewriter, which reads the options on every line
function Chat:UpdateFilters()
    HookLineRewrite()
    Lines.UpdateLevelEvents()
end

function Chat:Apply(db)
    if not db then return end

    if db.hideCombatLog and ChatFrame2 then
        -- (its events off is enough: its OnEvent stays Blizzard's)
        ChatFrame2:UnregisterAllEvents()
    end

    KeepCombatLogBelowBar()
    StyleCombatLogBar()
    Chat:KillGeneralDockManager()
    StyleButtonFrame()

    -- a whisper window is skinned when first selected (AfterDockTabs), and follows the settings after that.
    -- The header and Blizzard's tabs are done once after the loop, not once per window.
    Chat.tabStylePass = (Chat.tabStylePass or 0) + 1
    Chat.applying = true
    -- an error inside (reported) must not leave the flag up
    local ok, err = pcall(function()
        for _, frame in Windows() do
            if frame and not frame:IsForbidden() and (frame.FlareUI_Skin or not frame.isTemporary) then
                Chat:StyleChatFrame(frame, db)
                Chat:StyleEditBox(frame, db)
            end
        end
    end)
    Chat.applying = nil
    if not ok then geterrorhandler()(err) end
    Chat:HideBlizzardTabs()
    Chat:StyleHeaderButtons()
    -- again: the Gamepad UI parks the dock at ChatFrame1's skin, made in the loop above
    if ns.IsGamepadUI() then Chat:KillGeneralDockManager() end
    AnchorVoiceChat()

    Chat:SetupAutoHide(db)
    self:UpdateTabFonts(db)
end

--------------------------------------------------
-- 19. INIT
--------------------------------------------------
-- Blizzard's gamepad chat only works in IM style, so the Gamepad UI switches to it; the player's
-- style comes back in keyboard mode. The CVar is account-wide, so the saved style is too.
-- A change while you play runs Blizzard's chat code inside this call, and what that writes (the last active
-- edit box) stays tainted: the controller was dead after the next tab switch until a /reload.
-- So it's set as the session ends, when the next one is known to be a Gamepad one (switching
-- reloads); at login only if that didn't happen.
function Chat:ApplyGamepadChatStyle()
    local global = ns.db.global
    local current = C_CVar.GetCVar("chatStyle")
    if ns.IsGamepadUI() then
        if current ~= "im" then
            global.chatStyleBeforeGamepad = current
            C_CVar.SetCVar("chatStyle", "im")
        end
    elseif global.chatStyleBeforeGamepad then
        if current == "im" then C_CVar.SetCVar("chatStyle", global.chatStyleBeforeGamepad) end
        global.chatStyleBeforeGamepad = nil
    end
end

-- Gamepad UI: LB / RB icons above the header of the chat window that has the pad. Polled: a hook on
-- Blizzard's focus calls would run addon code inside its gamepad focus manager.
local function SetupGamepadTabHints()
    if not ns.IsGamepadUI() then return end
    local function MakeIcon(key)
        local icon = CreateFrame("Frame", nil, UIParent, "InputIconTextureFrameTemplate")
        icon:SetSize(26, 26)
        icon:SetFrameStrata("DIALOG")
        if icon.EnableDropShadow then icon:EnableDropShadow() end
        icon:SetInputKey(key)
        icon:Hide()
        return icon
    end
    local left = MakeIcon(GAMEPAD_SHOULDER_LEFT or "PADLSHOULDER")
    local right = MakeIcon(GAMEPAD_SHOULDER_RIGHT or "PADRSHOULDER")
    local shownFor, elapsed = nil, 0
    local names = {}   -- the windows' global names, built once for the poll
    for i = 1, NUM_CHAT_WINDOWS do names[i] = "ChatFrame" .. i end
    local poll = CreateFrame("Frame")
    poll:SetScript("OnUpdate", function(_, dt)
        elapsed = elapsed + dt
        if elapsed < 0.1 then return end
        elapsed = 0
        local focused
        for i = 1, NUM_CHAT_WINDOWS do
            local cf = _G[names[i]]
            if cf and cf.HasGamepadFocus and cf:IsVisible() and cf:HasGamepadFocus() then
                focused = cf
                break
            end
        end
        if focused == shownFor then return end
        shownFor = focused
        local skin = focused and ((focused.FlareUI_Skin and focused.FlareUI_Skin:IsVisible() and focused.FlareUI_Skin)
            or (ChatFrame1 and ChatFrame1.FlareUI_Skin))
        if skin then
            left:ClearAllPoints()
            left:SetPoint("BOTTOMLEFT", skin, "TOPLEFT", 0, 2)
            right:ClearAllPoints()
            right:SetPoint("BOTTOMRIGHT", skin, "TOPRIGHT", 0, 2)
            left:Show()
            right:Show()
        else
            left:Hide()
            right:Hide()
        end
    end)
end

-- Runs at login even with Chat off (Core asks before it checks the switch): what FlareUI stored while
-- it was on goes back, as Init would otherwise never run to restore it.
function Chat:ShouldLoad()
    local other = Chat:GetOtherChatAddon()
    local db, global = ns.db and ns.db.profile and ns.db.profile.chat, ns.db and ns.db.global
    if global and db and (other or not db.enabled) then
        if global.hiddenBubbles then RestoreBubbles(global) end
        if global.chatStyleBeforeGamepad then
            if C_CVar.GetCVar("chatStyle") == "im" then C_CVar.SetCVar("chatStyle", global.chatStyleBeforeGamepad) end
            global.chatStyleBeforeGamepad = nil
        end
    end
    -- a Chat Style picked last session that the logout didn't write (a crash): set before the chat runs
    Chat.ApplyWantedChatStyle()
    -- Whisper Sound Off mutes Blizzard's whisper sound; a saved Off from before that (whisperSoundV2) becomes
    -- Blizzard once, so nobody loses the sound they heard
    if db and not db.whisperSoundV2 then
        if db.whisperSound == "off" then db.whisperSound = "whisper" end
        db.whisperSoundV2 = true
    end
    -- a sound from another addon was once saved as "lsm" alone, which plays nothing: the kind's default again
    for key, default in pairs({ whisperSound = "whisper", guildSound = "off", raidLeaderSound = "off" }) do
        if db and db[key] == "lsm" then db[key] = default end
    end
    Chat.ApplyWhisperMute()
    return not other
end

-- Chat Style (settings, Chat > Edit Box): Blizzard's chatStyle CVar, IM or Classic. Picked in the
-- panel, it's saved as wanted and written as the session ends (a reload), never live: a change while
-- you play runs Blizzard's chat code inside FlareUI's call and taints the edit box (see the Gamepad
-- note above). In the Gamepad UI the keyboard style is the one kept for after it.
function Chat.ApplyWantedChatStyle()
    local global = ns.db and ns.db.global
    local wanted = global and global.chatStyleWanted
    if not wanted then return end
    global.chatStyleWanted = nil
    if wanted ~= "im" and wanted ~= "classic" then return end
    if global.chatStyleBeforeGamepad then
        global.chatStyleBeforeGamepad = wanted
    elseif C_CVar.GetCVar("chatStyle") ~= wanted then
        C_CVar.SetCVar("chatStyle", wanted)
    end
end

-- The alert sounds FlareUI plays: Whisper Sound (Chat > Notifications) and the meter's Pull Warning
-- Sound share this one list (DamageMeter.lua reads it; Chat.lua loads first). The panel's choices:
-- Settings/Pages/Chat.lua S.ALERT_SOUND_CHOICES.
ns.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", alarm = "ALARM_CLOCK_WARNING_3", whisper = "TELL_MESSAGE",
    toast = "UI_BNET_TOAST", ping = "MAP_PING", invite = "IG_PLAYER_INVITE",
    bosswhisper = "RAID_BOSS_EMOTE_WARNING", readycheck = "READY_CHECK" }
Chat.WHISPER_SOUNDS = ns.ALERT_SOUNDS
-- "whisper" is Blizzard's own sound: the game plays it, FlareUI plays nothing (else it plays twice). Off or another sound mutes the game's file, so only FlareUI's
-- plays. The mute outlives a reload, so it is remembered (global.tellMuted) and lifted when Chat goes off.
Chat.TELL_FILE = 567421   -- the file SOUNDKIT.TELL_MESSAGE plays
function Chat.ApplyWhisperMute()
    local db, global = GetDb(), ns.db and ns.db.global
    local on = db and db.enabled and not Chat:GetOtherChatAddon()
    if on and (db.whisperSound or "whisper") ~= "whisper" then
        if not Chat.tellMuted and MuteSoundFile then
            MuteSoundFile(Chat.TELL_FILE)
            Chat.tellMuted = true
            if global then global.tellMuted = true end
        end
    elseif Chat.tellMuted or (global and global.tellMuted) then
        if UnmuteSoundFile then UnmuteSoundFile(Chat.TELL_FILE) end
        Chat.tellMuted = nil
        if global then global.tellMuted = nil end
    end
end
-- the game's whisper sound played by FlareUI (the speaker button, or picked for another alert): a mute on it is
-- lifted for that moment only
function Chat.PreviewBlizzardWhisper()
    if Chat.tellMuted and UnmuteSoundFile then
        UnmuteSoundFile(Chat.TELL_FILE)
        C_Timer.After(2, function() if Chat.tellMuted and MuteSoundFile then MuteSoundFile(Chat.TELL_FILE) end end)
    end
    if SOUNDKIT and SOUNDKIT.TELL_MESSAGE then PlaySound(SOUNDKIT.TELL_MESSAGE, "Master") end
end
-- Every alert sound FlareUI plays goes through here (Chat Sounds, Pull Warning Sound, Buff Reminders' Sound and
-- their speaker buttons): Whisper is heard even while the game's own is muted
-- LibSharedMedia's sounds: every sound another addon registers there joins the alert lists,
-- saved as "lsm:<name>", so a sound pack works in FlareUI with no addon of its own
ns.LSM_PREFIX = "lsm:"
function ns.SharedSounds()
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not (LSM and LSM.List) then return {} end
    local ok, list = pcall(LSM.List, LSM, "sound")
    local names = {}
    for _, name in ipairs(ok and type(list) == "table" and list or {}) do
        if type(name) == "string" and name ~= "None" then names[#names + 1] = name end
    end
    return names
end
function ns.IsAlertSound(pick)
    return ns.ALERT_SOUNDS[pick] ~= nil or (type(pick) == "string" and pick:sub(1, #ns.LSM_PREFIX) == ns.LSM_PREFIX)
end
function ns.PlaySharedSound(pick)
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not (LSM and LSM.Fetch) then return end
    local ok, file = pcall(LSM.Fetch, LSM, "sound", pick:sub(#ns.LSM_PREFIX + 1), true)
    if ok and file then pcall(PlaySoundFile, file, "Master") end
end
function ns.PlayAlertSound(pick)
    if pick == "whisper" then return Chat.PreviewBlizzardWhisper() end
    if type(pick) == "string" and pick:sub(1, #ns.LSM_PREFIX) == ns.LSM_PREFIX then return ns.PlaySharedSound(pick) end
    local kit = pick and ns.ALERT_SOUNDS[pick]
    local id = kit and SOUNDKIT and SOUNDKIT[kit]
    if id then PlaySound(id, "Master") end
end
function Chat.PlayWhisperSound(always)
    local db = GetDb()
    local pick = db and (db.whisperSound or "whisper")
    if pick == "whisper" then
        if always then Chat.PreviewBlizzardWhisper() end
        return
    end
    local kit = pick and Chat.WHISPER_SOUNDS[pick]
    local id = kit and SOUNDKIT and SOUNDKIT[kit]
    if not id and not ns.IsAlertSound(pick) then return end
    -- one sound for a burst of whispers
    local now = GetTime()
    if not always and Chat.lastWhisperSound and now - Chat.lastWhisperSound < 1 then return end
    Chat.lastWhisperSound = now
    if id then PlaySound(id, "Master") else ns.PlayAlertSound(pick) end
end

-- Battle.net whispers with the game's own sound picked: the game plays it only from a chat window that took the
-- line (that window's tellTimer is set to now + 300). When no window took it, FlareUI plays the same sound, with the
-- game's own five quiet minutes, so it never plays twice.
Chat.TELL_GAP = 300
function Chat.GameTookWhisper(now)
    for _, name in ipairs(CHAT_FRAMES or {}) do
        local frame = _G[name]
        local timer = frame and frame.tellTimer
        if canaccessvalue(timer) and type(timer) == "number" and timer >= now + Chat.TELL_GAP - 1 then return true end
    end
    return false
end
function Chat.OnBnWhisper()
    local db = GetDb()
    if (db and db.whisperSound or "whisper") ~= "whisper" then return Chat.PlayWhisperSound() end
    if Chat:GetOtherChatAddon() then return end
    local now = GetTime()
    C_Timer.After(0, function()
        if Chat.GameTookWhisper(now) then return end
        if Chat.bnTellTimer and now < Chat.bnTellTimer then return end
        Chat.bnTellTimer = now + Chat.TELL_GAP
        Chat.PreviewBlizzardWhisper()
    end)
end

-- Chat Sounds for guild messages and the raid leader: the saved key, and the shortest time between two sounds (guild
-- chat can be busy). Never for your own lines: by their sender's GUID, and for the raid leader also by leading the
-- raid yourself, since a GUID may be hidden in instances.
Chat.LINE_SOUNDS = {
    CHAT_MSG_GUILD = { key = "guildSound", gap = 5 },
    CHAT_MSG_RAID_LEADER = { key = "raidLeaderSound", gap = 1, leader = true },
}
function Chat.OnLineSound(event, guid)
    local def, db = Chat.LINE_SOUNDS[event], GetDb()
    local pick = def and db and db[def.key] or "off"
    if pick == "off" then return end
    if def.leader and UnitIsGroupLeader("player") then return end
    if canaccessvalue(guid) and guid ~= nil then
        local mine = UnitGUID("player")
        if canaccessvalue(mine) and guid == mine then return end
    end
    local now = GetTime()
    if def.last and now - def.last < def.gap then return end
    def.last = now
    ns.PlayAlertSound(pick)
end

-- Spoken language (Common, Darnassian): Blizzard's chat menu sets it on the default window's typing
-- box only (ChatFrameMenuButtonMixin.SetLanguageSelected), and in the IM chat style every window types
-- in its own box, which then speaks the default language. Each other box takes the default box's
-- language when it differs; a box with none speaks the default, so a player who never picks a language
-- has no box touched. Not inside a dungeon, raid or battleground (chat there stays Blizzard's own; the
-- same guard Total RP 3 uses). Runs when the language changes and when a box gains focus.
function Chat.SyncLanguage()
    local main = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
    if not main then return end
    local inInstance, kind = IsInInstance()
    if inInstance and kind ~= "neighborhood" and kind ~= "interior" then return end
    local default = select(2, GetDefaultLanguage())
    local id, name = main.languageID, main.language
    for i = 1, NUM_CHAT_WINDOWS do
        local eb = _G["ChatFrame" .. i .. "EditBox"]
        if eb and eb ~= main and (eb.languageID or default) ~= (id or default) then
            eb.languageID, eb.language = id, name
            if eb.UpdateHeader then eb:UpdateHeader() end
        end
    end
end

function Chat.HookLanguage()
    if Chat.languageHooked then return end
    local main = DEFAULT_CHAT_FRAME and DEFAULT_CHAT_FRAME.editBox
    if not (main and main.SetGameLanguage) then return end
    Chat.languageHooked = true
    hooksecurefunc(main, "SetGameLanguage", Chat.SyncLanguage)
    EventRegistry:RegisterCallback("ChatFrame.OnEditBoxFocusGained", Chat.SyncLanguage, Chat)
end

function Chat:Init()
    Chat.HookLanguage()
    local whispers = CreateFrame("Frame")
    whispers:RegisterEvent("CHAT_MSG_WHISPER")
    whispers:RegisterEvent("CHAT_MSG_BN_WHISPER")
    whispers:SetScript("OnEvent", function(_, event)
        if event == "CHAT_MSG_BN_WHISPER" then Chat.OnBnWhisper() else Chat.PlayWhisperSound() end
    end)
    local lines = CreateFrame("Frame")
    for event in pairs(Chat.LINE_SOUNDS) do lines:RegisterEvent(event) end
    lines:SetScript("OnEvent", function(_, event, ...) Chat.OnLineSound(event, (select(12, ...))) end)
    Chat:ApplyGamepadChatStyle()
    local ending = CreateFrame("Frame")
    ending:RegisterEvent("PLAYER_LOGOUT")
    ending:SetScript("OnEvent", function()
        if ns.IsGamepadUI() then Chat:ApplyGamepadChatStyle() end
        Chat.ApplyWantedChatStyle()
    end)
    SetupGamepadTabHints()
    -- Blizzard's own fading is off per frame (StyleChatFrame); never blank the FCF_Fade* globals
    Chat:ProtectButtons()

    if QuickJoinToastButton then
        local function Restyle()
            if Chat.isStyling then return end
            C_Timer.After(0.05, function() Chat:StyleHeaderButtons() end)
        end
        Chat:SecureHook(QuickJoinToastButton, "SetPoint", Restyle)
        Chat:SecureHook(QuickJoinToastButton, "Show", Restyle)
    end

    Chat:SecureHook("FCF_SelectDockFrame", function(view)
        Chat:StyleHeaderButtons(view)
    end)
    -- (no hooks on Blizzard's FCF_SetChatWindowFontSize, FCF_CopyChatSettings or FCF_ResetChatWindow(s):
    -- FlareUI keeps the sizes itself, Chat.SetWindowFont)
    -- a tab switch shows the new window as the old one was
    hooksecurefunc("FCFDock_SelectWindow", function(dock, chatFrame)
        if dock == _G.GENERAL_CHAT_DOCK then
            Chat:TakeOverFromDock(chatFrame)
            Chat.ApplyTabChannel(chatFrame)   -- Tab Sets Channel: tab clicks and LB / RB
        end
    end)
    -- Tab Sets Channel for a popped-out window's tab (no dock selection behind its click)
    hooksecurefunc("FCF_Tab_OnClick", function(tab, button)
        if button == "RightButton" or button == "MiddleButton" then return end
        local chatFrame = tab and tab.GetID and FCF_GetChatFrameByID(tab:GetID())
        if chatFrame and not chatFrame.isDocked then Chat.ApplyTabChannel(chatFrame) end
    end)

    Chat:KillGeneralDockManager()

    ns.Dialogs["FLAREUI_RENAME_CHAT"] = {
        text = L["Rename Chat Window"],
        button1 = ACCEPT,
        button2 = CANCEL,
        hasEditBox = true,
        maxLetters = 31,
        editText = function(chatFrame)
            local name = chatFrame and chatFrame.name
            return canaccessvalue(name) and name or ""   -- a whisper window's name can be secret
        end,
        OnAccept = function(chatFrame, text)
            if text and text ~= "" and chatFrame then
                FCF_SetWindowName(chatFrame, text)
                Chat:UpdateCustomTabs(chatFrame, GetDb())
            end
        end,
        hideOnEscape = true,
    }

    self:ScheduleTimer(function() Chat:RefreshAll() end, 0.2)
    self:ScheduleTimer(function() Chat:RestoreHistory() end, 1)
    self:ScheduleTimer(function() Chat:WarnOfClash() end, 5)

    if not Chat.npcEventsRegistered then
        self:RegisterEvent("GOSSIP_CLOSED", "OnNPCInteractionEnd")
        self:RegisterEvent("QUEST_FINISHED", "OnNPCInteractionEnd")
        self:RegisterEvent("QUEST_GREETING", "OnNPCInteractionEnd")
        self:RegisterEvent("PLAYER_ENTERING_WORLD", "UpdateInstanceBubbles")
        Chat.npcEventsRegistered = true
    end

    if not Chat._tabsHooked then
        Chat._tabsHooked = true

        -- styles windows that do not have a skin yet
        local function StyleNewWindows(db)
            for i = 1, NUM_CHAT_WINDOWS do
                local cf = _G["ChatFrame" .. i]
                if cf and not cf:IsForbidden() and not cf.FlareUI_Skin then
                    Chat:StyleChatFrame(cf, db)
                    Chat:StyleEditBox(cf, db)
                end
            end
            Chat:HideBlizzardTabs()
        end

        Chat:SecureHook("FCF_OpenNewWindow", function()
            C_Timer.After(0.2, function()
                local db = GetDb()
                if not db then return end
                StyleNewWindows(db)
                if _G.ChatFrame1 then Chat:UpdateCustomTabs(_G.ChatFrame1, db) end
                -- again once the new window has been shown and selected
                Chat:StyleHeaderButtons()
                C_Timer.After(0.4, function() Chat:StyleHeaderButtons() end)
            end)
        end)

        -- a window docked or undocked by Blizzard (at login, Reset Chat Windows) or by Pop Out / Dock
        local function RefreshSoon() C_Timer.After(0, function() Chat:RefreshWindows() end) end
        Chat:SecureHook("FCF_DockFrame", RefreshSoon)
        Chat:SecureHook("FCF_SaveDock", Chat.SaveDockOrder)
        Chat.SaveDockOrder()
        Chat:SecureHook("FCF_UnDockFrame", RefreshSoon)

        Chat:SecureHook("FCF_Close", function(frame, fallback)
            -- a closed window's Mute Tab goes with it: Blizzard gives its ID to the next new window
            local closed = fallback or frame
            if closed and closed ~= _G.DEFAULT_CHAT_FRAME and closed.GetID then
                Chat.SetTabMuted(closed, false)
                Chat.ForgetWindowFont(closed)   -- (and its Font Size: the next window opened there starts fresh)
            end
            C_Timer.After(0.2, function()
                local db = GetDb()
                if not db then return end
                if _G.ChatFrame1 then Chat:UpdateCustomTabs(_G.ChatFrame1, db) end
                Chat:StyleHeaderButtons()
                -- a closed tab leaves the bars scrolled past the tabs that remain: back to the first
                Chat:SetTabScroll(0)
            end)
        end)

        -- the tab bars follow the dock; the selected window stays shown (and styled, if temporary)
        local function AfterDockTabs()
            local db = GetDb()
            if not db then return end
            for _, cf in Windows() do
                if cf and cf.FlareUI_TabBar then Chat:UpdateCustomTabs(cf, db) end
            end
            Chat:StyleHeaderButtons()
            local dock = _G.GeneralDockManager
            local selectedFrame = dock and FCFDock_GetSelectedWindow(dock)
            if selectedFrame and not selectedFrame:IsForbidden() then
                -- (ChatFrame1 is protected in a fight: Blizzard shows the selected window itself then)
                -- (the Gamepad UI: always Blizzard's to show, as it takes the pad)
                if not ns.IsGamepadUI() and not (InCombatLockdown() and selectedFrame:IsProtected()) then selectedFrame:Show() end
                if selectedFrame.isTemporary and not selectedFrame.FlareUI_Skin then
                    Chat:StyleChatFrame(selectedFrame, db)
                    Chat:StyleEditBox(selectedFrame, db)
                    Chat:HookAutoHide(selectedFrame)
                    Chat:ShowChatFrame(selectedFrame, db)
                end
            end
            -- Meter tab up and Blizzard selects another window (a new window, a whisper you start):
            -- that window wins, or its lines would draw under the meter
            if selectedFrame ~= Chat.lastDockSelected then
                if Chat.lastDockSelected and Chat:MeterTabActive() then Chat:SelectMeterTab(false) end
                Chat.lastDockSelected = selectedFrame
            end
            EditExtras.FollowDock()
        end
        -- one pass per frame, however many dock updates and alert flashes came in it
        local afterDockPending = false
        local function AfterDockTabsSoon()
            if afterDockPending then return end
            afterDockPending = true
            C_Timer.After(0, function()
                afterDockPending = false
                AfterDockTabs()
            end)
        end
        Chat:SecureHook("FCFDock_UpdateTabs", function()
            local db = GetDb()
            if db then HandleCombatLog(db) end
            AfterDockTabsSoon()
        end)

        -- a tab's alert colour starts and stops without a dock update
        local AfterAlertFlash = AfterDockTabsSoon
        Chat:SecureHook("FCF_StartAlertFlash", AfterAlertFlash)
        Chat:SecureHook("FCF_StopAlertFlash", AfterAlertFlash)

        -- Blizzard passes the chat frame, not its tab
        Chat:SecureHook("FCFTab_UpdateAlpha", function(chatFrame)
            local tab = chatFrame and _G[chatFrame:GetName() .. "Tab"]
            if not tab or tab:IsForbidden() then return end
            -- the Gamepad UI's tabs stay at full strength: Blizzard's mouse fade would leave them
            -- faint over a dark window
            tab:SetAlpha(ns.IsGamepadUI() and 1 or 0)
        end)

        -- Gamepad UI: Blizzard paints a tab's name gold on every selection and dock update;
        -- FlareUI's colours go straight back (GAMEPAD TAB LOOK), the glows on the next frame
        Chat:SecureHook("FCFTab_UpdateColors", function(tab, selected)
            if not ns.IsGamepadUI() or not tab or tab:IsForbidden() or not GetDb() then return end
            local text = tab:GetFontString()
            if not text then return end
            Chat.StripBlizzardTab(tab)
            Chat.PaintTab(text, selected and true or false)
            Chat.UnreadChangedSoon()
        end)

        -- A new whisper window: Blizzard decides whether it takes the selection (a whisper you start
        -- selects its tab; one you receive only flashes it). FlareUI only styles it.
        Chat:SecureHook("FCF_OpenTemporaryWindow", function()
            C_Timer.After(0, function()
                local db = GetDb()
                if not db then return end
                StyleNewWindows(db)
                local dock = _G.GeneralDockManager
                for _, cf in ipairs(dock and dock.DOCKED_CHAT_FRAMES or {}) do
                    if cf.isTemporary and not cf.FlareUI_Skin and not cf:IsForbidden() then
                        Chat:StyleChatFrame(cf, db)
                        Chat:StyleEditBox(cf, db)
                        Chat:HookAutoHide(cf)
                    end
                end
                if _G.ChatFrame1 then Chat:UpdateCustomTabs(_G.ChatFrame1, db) end
            end)
        end)
    end

    -- Edit Mode keeps the chat shown
    if _G.EditModeManagerFrame and not Chat.editModeHooksAttached then
        Chat:SecureHookScript(_G.EditModeManagerFrame, "OnShow", function() Chat:RefreshForEditMode() end)
        Chat:SecureHookScript(_G.EditModeManagerFrame, "OnHide", function() Chat:RefreshForEditMode() end)
        Chat.editModeHooksAttached = true
    end

    -- Saved on leaving the world (it comes before a reload or logout), not at PLAYER_LOGOUT: AceDB
    -- strips the defaults there first, so saveHistory (on by default) would read as off and wipe it
    if not Chat.historyEventsRegistered then
        self:RegisterEvent("PLAYER_LEAVING_WORLD", "SaveHistory")
        Chat.historyEventsRegistered = true
    end
end

--------------------------------------------------
-- 20. SAVED HISTORY AND REFRESH
--------------------------------------------------
local HISTORY_LINES = 128   -- kept per window

-- A Battle.net friend's name reaches chat as a token (|K...|k) the client only resolves this session:
-- saved as is, it could show another friend's name next time. Saved lines take the BattleTag
-- (without its number) instead, and a line with a token nobody matches is left out. BN links, which
-- point at this session's friend IDs, keep only their text.
local function BattleTagsByToken()
    local map = {}
    if not (C_BattleNet and C_BattleNet.GetFriendAccountInfo and BNGetNumFriends) then return map end
    local ok, count = pcall(BNGetNumFriends)
    if not (ok and canaccessvalue(count) and type(count) == "number") then return map end
    for i = 1, count do
        local got, info = pcall(C_BattleNet.GetFriendAccountInfo, i)
        local token, tag = got and info and info.accountName, got and info and info.battleTag
        if canaccessallvalues(token, tag) and type(token) == "string" and type(tag) == "string" then
            map[token] = tag:match("^[^#]+") or tag
        end
    end
    return map
end
Chat.BattleTags = BattleTagsByToken

-- What a line's links point at only this session: the line's number (the menu's Report goes by it, and
-- another line can have that number next time), a Discord user, a censored line's buttons
local function SettleLinks(msg)
    if not msg:find("|H", 1, true) then return msg end
    msg = msg:gsub("(|Hplayer:[^:|]*):%d+", "%1:0")
    msg = msg:gsub("|H%a*censoredmessage%a*:.-|h(.-)|h", "%1")
    return (msg:gsub("|Hdiscorduser:.-|h(.-)|h", "%1"))
end

local function SafeHistoryLine(msg, tags)
    msg = SettleLinks(msg)
    if not msg:find("|K", 1, true) and not msg:find("|HBNplayer", 1, true) then return msg end
    local missing = false
    msg = msg:gsub("|K.-|k", function(token)
        local name = tags[token]
        if not name then missing = true end
        return name or ""
    end)
    if missing then return nil end
    return (msg:gsub("|HBNplayer:.-|h(.-)|h", "%1"))
end

-- Saved History keeps conversation only: lines from players (and your own), not loot, money, system
-- or addon lines, which have no chat event
local PLAYER_CHAT = {}
for _, kind in ipairs({ "SAY", "YELL", "EMOTE", "TEXT_EMOTE", "WHISPER", "WHISPER_INFORM", "BN_WHISPER",
        "BN_WHISPER_INFORM", "GUILD", "GUILD_DISCORD", "OFFICER", "PARTY", "PARTY_LEADER", "PARTY_GUIDE", "RAID",
        "RAID_LEADER", "RAID_WARNING", "INSTANCE_CHAT", "INSTANCE_CHAT_LEADER", "CHANNEL", "COMMUNITIES_CHANNEL" }) do
    PLAYER_CHAT["CHAT_MSG_" .. kind] = true
end

-- Lines put back from the last session: the text shown -> what was saved (the line without its
-- stamp, when it arrived, its event), so a later save keeps its first time and stays player chat
Chat.restoredLines = Chat.restoredLines or {}

-- The line without the timestamp in front: FlareUI's own (Better Timestamps) or Blizzard's, which
-- was made from when the line arrived (or the second before)
local function StripStamp(msg, at)
    local flare = msg:match("^" .. TIMESTAMP_COLOR .. "<[^>]*>|r (.*)$")
    if flare then return flare end
    local fmt = StampFormats()
    if fmt and at then
        for when = at, at - 1, -1 do
            local stamp = CachedDate(fmt, when)
            if msg:sub(1, #stamp) == stamp then return msg:sub(#stamp + 1) end
        end
    end
    return msg
end

-- A window's player-chat lines, added to out with when each arrived (server time); the newest
-- HISTORY_LINES are kept (Chat:SaveHistory), however much loot came between them
local function ReadHistoryLines(cf, tags, out)
    local num = cf:GetNumMessages()
    local buffer = cf.historyBuffer
    local offset = time() - GetTime()   -- the buffer keeps GetTime(); saved lines keep the clock
    -- never earlier than the line before it, so the window's own order holds
    local last = 0
    for j = 1, num do
        local msg, r, g, b, id, _, _, event = cf:GetMessageInfo(j)
        -- secret lines are skipped; canaccessvalue first, before any other test
        if canaccessvalue(msg) and type(msg) == "string" then
            local back = Chat.restoredLines[msg]
            local raw, at
            if back then
                raw, at, event = back.raw, back.at, back.event
            elseif canaccessvalue(event) and PLAYER_CHAT[event] then
                -- GetMessageInfo counts from the oldest line, the buffer from the newest
                local entry = buffer and buffer:GetEntryAtIndex(num - j + 1)
                local when = entry and entry.timestamp
                at = (canaccessvalue(when) and type(when) == "number") and math.floor(when + offset + 0.5) or time()
                raw = StripStamp(msg, at)
            end
            if raw then raw = SafeHistoryLine(raw, tags) end
            if raw then
                if at < last then at = last end
                last = at
                if not canaccessallvalues(r, g, b) then r, g, b = 1, 1, 1 end
                -- the line, its colour, its chat type (Blizzard recolours by type), when, its event
                local line = { raw, r or 1, g or 1, b or 1, (canaccessvalue(id) and type(id) == "number") and id or false, at, event }
                out[#out + 1] = { line = line, at = at, order = #out + 1 }
            end
        end
    end
    return out
end

-- Where the saved history lives: FlareUI_ChatHistory, saved per character (the TOC), so one character's
-- lines are never loaded on another. lines = the windows' lines; account = the account table's
-- chatHistoryKey it was saved under. Resetting FlareUI empties the account table (a new key), so a
-- character's history from before the reset is dropped, as it was when every character's history
-- lived in that table. Older versions kept it in the account-wide character table: this character's
-- lines move over once (when nothing is saved here yet) and leave that table; other characters' move
-- when they log in. They leave it only once the store came from the saved file: a game not restarted
-- since the update doesn't save the store yet, so until then the lines are kept in both places.
function Chat.HistoryStore()
    local store = _G.FlareUI_ChatHistory
    if Chat.historyOnDisk == nil then Chat.historyOnDisk = type(store) == "table" end
    if type(store) ~= "table" then
        store = {}
        _G.FlareUI_ChatHistory = store
    end
    local global = ns.db and ns.db.global
    if not global then return store end
    if global.chatHistoryKey == nil then global.chatHistoryKey = time() end
    if store.account ~= global.chatHistoryKey then
        store.lines, store.account = nil, global.chatHistoryKey
    end
    -- (a throwaway table while the character isn't known: nothing moves until it is)
    local old = ns.CharDB()
    if old.chatHistory ~= nil then
        if store.lines == nil then store.lines = old.chatHistory end
        if Chat.historyOnDisk then old.chatHistory = nil end
    end
    return store
end

function Chat:SaveHistory()
    local db = GetDb()
    if not db or not db.saveHistory then
        if ns.db then
            Chat.HistoryStore().lines = nil
            ns.CharDB().chatHistory = nil
        end
        return
    end

    local success, err = pcall(function()
        local history = {}
        local tags = BattleTagsByToken()
        for i = 1, NUM_CHAT_WINDOWS do
            local cf = _G["ChatFrame"..i]
            -- not the Combat Log: it rebuilds itself
            if cf and cf ~= _G.ChatFrame2 then
                local lines = ReadHistoryLines(cf, tags, {})
                -- the main window also keeps the open whisper windows' lines: those windows don't
                -- come back after a reload (Blizzard never saves them). In "both" mode the whispers
                -- are in the main window already.
                if i == 1 and C_CVar.GetCVar("whisperMode") == "popout" then
                    for _, name in ipairs(CHAT_FRAMES or {}) do
                        local wf = _G[name]
                        if wf and wf.isTemporary and wf.inUse ~= false and not wf:IsForbidden()
                                and (wf.chatType == "WHISPER" or wf.chatType == "BN_WHISPER") then
                            ReadHistoryLines(wf, tags, lines)
                        end
                    end
                    -- in the order they arrived, the newest HISTORY_LINES
                    table.sort(lines, function(x, y)
                        if x.at ~= y.at then return x.at < y.at end
                        return x.order < y.order
                    end)
                end
                -- the same line twice (same text, same second) is kept once
                local messages, prev = {}, nil
                for k = math_max(1, #lines - (HISTORY_LINES - 1)), #lines do
                    local line = lines[k].line
                    if not (prev and prev[1] == line[1] and prev[6] == line[6]) then messages[#messages + 1] = line end
                    prev = line
                end
                if #messages > 0 then history[i] = messages end
            end
        end
        Chat.HistoryStore().lines = history
        if not Chat.historyOnDisk then ns.CharDB().chatHistory = history end
    end)

    if not success then
        ns.LogError("chat history", err)
    end
end

-- Filled in above what has arrived since login, newest saved line first, so the window reads in
-- order: the last session, then this one. (Older saves hold plain strings, coloured in the text.)
function Chat:RestoreHistory()
    local db = GetDb()
    local history = Chat.HistoryStore().lines
    if not (db and db.saveHistory and history) then return end
    for i, msgs in pairs(history) do
        local cf = _G["ChatFrame"..i]
        if cf and cf ~= _G.ChatFrame2 and cf.BackFillMessage then
            -- where the last session ends and this one begins: filled in first, so the saved lines go
            -- above it (it has no chat event, so it is never saved itself)
            if #msgs > 0 then
                cf:BackFillMessage("|cff808080---------- " .. L["Saved history ends here"] .. " ----------|r")
            end
            for j = #msgs, 1, -1 do
                local line = msgs[j]
                if type(line) == "table" and type(line[1]) == "string" then
                    -- (lines saved by older versions still have their session's links)
                    local raw, at = SettleLinks(line[1]), tonumber(line[6])
                    local text = raw
                    if at then
                        -- stamped again, in today's format, with the time it arrived
                        local fmt = StampFormats()
                        if db.betterTimestamps then
                            text = GetTimestamp(at) .. raw
                        elseif fmt then
                            text = CachedDate(fmt, at) .. raw
                        end
                        Chat.restoredLines[text] = { raw = raw, at = at, event = line[7] }
                    end
                    cf:BackFillMessage(text, line[2], line[3], line[4], line[5] or nil)
                elseif type(line) == "string" then
                    cf:BackFillMessage(SettleLinks(line))
                end
            end
        end
    end
end

function Chat:RefreshAll()
    Chat.windowsChanged = true   -- (settings: the next fade pass runs, Chat:FadeApply)
    local db = GetDb()
    if not db or not db.enabled then return end
    Chat.MigrateWindowFonts(db)
    Chat:Apply(db)
    HandleCombatLog(db)
    Chat:SetupImprovements()
    Chat:UpdateFilters()

    Chat.WithOneWake(function()
        for i = 1, NUM_CHAT_WINDOWS do
            local cf = _G["ChatFrame" .. i]
            if cf then Chat:ShowChatFrame(cf, db) end
        end
    end)
    Chat:RefreshMeterTab()   -- its hover watch follows a changed Visibility
    -- the meter takes the skin's size and place: its own pass at login may have come first
    if ns.DamageMeter and ns.DamageMeter.Refresh then ns.DamageMeter:Refresh() end
end

--------------------------------------------------
-- 21. SETTINGS PREVIEW SAMPLE
-- A chat window for the settings panel's picture, drawn by this module's own look: the skin, tab
-- row, header buttons and edit box, and lines from fake senders put through the same rewriting as
-- real ones. A plain frame: no events, no mouse, Blizzard's chat untouched.
--------------------------------------------------
Chat.sampleLook = {
    TEXT_WIDTH = 250, TEXT_HEIGHT = 190,   -- the window's text area (narrow and tall: the preview shows it near its real size)
    EDIT_HEIGHT = 32,                      -- Blizzard's edit box
    TAB_BAR_MARGIN = 20, TAB_BUTTON_ROOM = 30,
    COPY_SIZE = 18,
    -- race file, sex (2 male, 3 female), class file, level
    senders = {
        Thrallbro = { "Orc", 2, "WARRIOR", 60 },
        Mankrikfan = { "Tauren", 2, "DRUID", 24 },
        Tankyboi = { "Dwarf", 2, "PALADIN", 19 },
        Leeroy = { "Human", 2, "PALADIN", 60 },
        Healbot = { "NightElf", 3, "PRIEST", 58 },
    },
}

-- The tab row as UpdateCustomTabs draws it: tabs = { { text, selected }, ... } left to right on strip
function Chat.DrawSampleTabs(strip, tabs, db)
    strip.ftTabs = strip.ftTabs or {}
    local path, size, flags = GetFontData(db.tabFont)
    local prev
    for i, tab in ipairs(tabs) do
        local btn = strip.ftTabs[i]
        if not btn then
            btn = CreateFrame("Frame", nil, strip)
            btn:SetHeight(24)
            btn.Text = btn:CreateFontString(nil, "OVERLAY")
            strip.ftTabs[i] = btn
        end
        ns.SetFont(btn.Text, path, size, flags)
        ns.ApplyShadow(btn.Text, db.tabFont)
        btn.Text:SetText(tab[1])
        btn:SetWidth(btn.Text:GetStringWidth() + 14)
        btn.Text:ClearAllPoints()
        btn.Text:SetPoint("CENTER", btn, "CENTER", 0, TAB_TEXT_Y)
        Chat.PaintTab(btn.Text, tab[2])
        btn:ClearAllPoints()
        if prev then btn:SetPoint("LEFT", prev, "RIGHT", 4, 0) else btn:SetPoint("LEFT", strip, "LEFT", 0, 0) end
        btn:Show()
        prev = btn
    end
    for i = #tabs + 1, #strip.ftTabs do strip.ftTabs[i]:Hide() end
end

-- The sample window's size: its text area with the skin's padding and the tab row
function Chat.SampleWindowSize()
    local look = Chat.sampleLook
    return look.TEXT_WIDTH + 2 * TEXT_PADDING, look.TEXT_HEIGHT + 2 * TEXT_PADDING + HEADER_HEIGHT
end

-- The sample's tabs: General, the Combat Log unless hidden, Trade, and the Meter tab while it is
-- available. meterSelected: the damage meter's sample, on its Meter tab.
function Chat.SampleTabs(db, meterSelected)
    local tabs = { { L["General"], not meterSelected } }
    if not db.hideCombatLog then tabs[#tabs + 1] = { L["Combat Log"], false } end
    tabs[#tabs + 1] = { _G.TRADE or L["Trade"], false }
    if meterSelected or MeterTabAvailable() then tabs[#tabs + 1] = { L["Meter"], meterSelected and true or false } end
    return tabs
end

-- A skinned window with its tab row, separator and header buttons (CreateOrGetSkinFrame,
-- CreateCustomTabBar, StyleHeaderButtons). Also the damage meter's Meter tab sample.
function Chat.CreateSampleWindow(parent)
    local skin = CreateFrame("Frame", nil, parent, "BackdropTemplate")
    skin:EnableMouse(false)
    local line = skin:CreateTexture(nil, "OVERLAY")
    line:SetTexture(SEPARATOR)
    line:SetHeight(8)
    -- where CreateOrGetSkinFrame puts it, measured from the skin rather than the text
    line:SetPoint("TOPLEFT", skin, "TOPLEFT", BORDER_INSET + 2, -HEADER_HEIGHT)
    line:SetPoint("TOPRIGHT", skin, "TOPRIGHT", -(BORDER_INSET + 2), -HEADER_HEIGHT)
    skin.Separator = line
    local strip = CreateFrame("Frame", nil, skin)
    strip:SetHeight(24)
    strip:SetClipsChildren(true)   -- the real bar is a scroll frame: what doesn't fit is cut off
    skin.TabStrip = strip
    skin.Buttons = {}
    for _, key in ipairs(HEADER_ORDER) do
        local btn = CreateFrame("Frame", nil, skin)
        local side = key == "volume" and 28 or 22
        btn:SetSize(side, side)
        btn:SetScale(HEADER_ICON_SCALE)
        skin.Buttons[key] = btn
    end
    return skin
end

-- Laid out at width x height with the chat's current settings; tabs as for Chat.DrawSampleTabs
function Chat.DrawSampleWindow(skin, db, width, height, tabs)
    skin:SetSize(width, height)
    Chat.WindowBackdrop(skin, db)
    local icons = { social = ICON_SOCIAL, channel = ICON_CHANNELS, menu = ICON_MENU, volume = Chat.VolumeIcon(),
                    copy = Chat.ICON_COPY }
    local shown = 0
    for key, btn in pairs(skin.Buttons) do
        if HeaderButtonShown(db, key) then
            shown = shown + 1
            Chat.HeaderIcon(btn, icons[key])
            btn:ClearAllPoints()
            btn:SetPoint("TOPRIGHT", skin, "TOPRIGHT", HeaderButtonX(db, key), HEADER_ICON_Y)
            btn:Show()
        else
            btn:Hide()
        end
    end
    -- room for the header buttons, as UpdateCustomTabs leaves it
    local look = Chat.sampleLook
    local strip = skin.TabStrip
    strip:ClearAllPoints()
    strip:SetPoint("TOPLEFT", skin, "TOPLEFT", 10, 0)
    strip:SetPoint("TOPRIGHT", skin, "TOPRIGHT", -look.TAB_BAR_MARGIN - shown * look.TAB_BUTTON_ROOM, 0)
    Chat.DrawSampleTabs(strip, tabs, db)
    skin:Show()
end

-- One fake line as Blizzard's chat would print it, then through FlareUI's rewriting (RewriteStoredLine
-- and the sender name filter), with the sender's icons known instead of read from a GUID
function Chat.SampleLine(db, spec, size)
    local look = Chat.sampleLook
    local chatType, who, text = spec[1], spec[2], spec[3]
    local at = time() - (spec.ago or 0)
    local sender = look.senders[who]
    local key = _G[Lines.getKeys[chatType]]
    if type(key) ~= "string" then key = "%s: " end
    text = text:gsub("%%", "%%%%")
    local body
    if NPC_EVENTS[chatType] or not sender then
        body = string_format(key .. text, who, who)
    else
        local name = who
        local info = ChatTypeInfo[spec.info or chatType]
        local color = C_ClassColor.GetClassColor(sender[3])
        if info and info.colorNameByClass and color then name = color:WrapTextInColorCode(name) end
        name = Lines.DressName(db, name, sender[3], sender[4])
        local link = "|Hplayer:" .. who .. ":0:" .. chatType .. "|h[" .. name .. "]|h"
        body = string_format(key .. text, link)
    end
    if spec.channel then
        body = "|Hchannel:channel:" .. spec.channel .. "|h[" .. spec.channel .. ". " .. spec.channelName .. "]|h " .. body
    end
    local fmt = StampFormats()
    local blizzardStamp = fmt and BetterDate(fmt, at) or ""

    -- the same switches RewriteStoredLine checks before it changes anything
    local sayTag = chatType == "SAY" and db.formatPlayer and (db.shortChannels and SHORT_SAY_TAG or SAY_TAG)
    local senderIcons = db.raceIcons or db.classIcons
    if not (sayTag or db.shortChannels or db.formatPlayer or db.formatNPC or db.betterTimestamps or senderIcons
            or db.linkIcons or db.whisperMarkers) then
        return blizzardStamp .. body
    end
    local stamp, rest = "", blizzardStamp .. body
    if db.betterTimestamps or sayTag or (db.formatNPC and NPC_EVENTS[chatType]) then stamp, rest = blizzardStamp, body end
    local icons = ""
    if senderIcons and sender then
        icons = Lines.IconMarkup(sender[1], sender[2], sender[3], size, db.raceIcons, db.classIcons)
    end
    return Lines.Build(db, stamp, rest, chatType, { [2] = who }, size, sayTag, icons, at)
end

-- The lines, oldest first: chat type, sender, text; channels also their number, name and colour key
function Chat.SampleLines(showLinks)
    local itemName = C_Item.GetItemNameByID and C_Item.GetItemNameByID(2589) or L["Linen Cloth"]
    local linen = "|cffffffff|Hitem:2589::::::::1:::::::::|h[" .. itemName .. "]|h|r"
    if showLinks then
        local spellName = C_Spell.GetSpellName and C_Spell.GetSpellName(116) or L["Frostbolt"]
        local frostbolt = "|cff71d5ff|Hspell:116|h[" .. spellName .. "]|h|r"
        return {
            { "SAY", "Healbot", L["%s for bandages."]:format(linen), ago = 20 },
            { "SAY", "Leeroy", L["%s incoming!"]:format(frostbolt), ago = 0 },
        }
    end
    return {
        { "CHANNEL", "Thrallbro", L["WTB %s x20, paying well"]:format(linen), channel = 2, channelName = L["Trade - City"], info = "CHANNEL2", ago = 300 },
        { "SAY", "Mankrikfan", L["anyone know where Mankrik's wife is?"], ago = 240 },
        { "CHANNEL", "Tankyboi", L["LF1M tank for Deadmines, must bring snacks"], channel = 4, channelName = L["LookingForGroup"], info = "CHANNEL4", ago = 180 },
        { "MONSTER_SAY", L["Kobold Tunneler"], L["You no take candle!"], ago = 120 },
        { "GUILD", "Leeroy", L["Alright chums, let's do this."], ago = 60 },
        { "WHISPER", "Healbot", L["inv pls, I have water"], ago = 20 },
        { "WHISPER_INFORM", "Healbot", L["omw, don't pull yet"], ago = 0 },
    }
end

function Chat.CreateSample(parent, kind)
    if kind ~= nil and kind ~= "chat" then return nil end
    local f = CreateFrame("Frame", nil, parent)
    f.fuiSample = true
    f:EnableMouse(false)
    f.Window = Chat.CreateSampleWindow(f)
    f.Text = CreateFrame("Frame", nil, f.Window)
    f.Lines = {}
    for i = 1, 7 do
        local fs = f.Text:CreateFontString(nil, "ARTWORK")
        fs:SetJustifyH("LEFT")
        fs:SetWordWrap(true)
        f.Lines[i] = fs
    end
    f.Copy = f.Text:CreateTexture(nil, "OVERLAY")
    f.Copy:SetTexture(COPY_ICON)
    f.Copy:SetAlpha(COPY_ALPHA)
    -- the edit box: its backdrop under its text, as StyleEditBox has it
    f.Edit = CreateFrame("Frame", nil, f)
    f.Edit:SetFrameLevel(f:GetFrameLevel() + 10)   -- over the lines, as the opened box is
    f.Edit.Bg = CreateFrame("Frame", nil, f.Edit, "BackdropTemplate")
    f.Edit.Bg:SetPoint("TOPLEFT", f.Edit, "TOPLEFT", -2, 2)
    f.Edit.Bg:SetPoint("BOTTOMRIGHT", f.Edit, "BOTTOMRIGHT", 2, -2)
    f.Edit.Bg:SetFrameLevel(f.Edit:GetFrameLevel() + 1)
    local textHolder = CreateFrame("Frame", nil, f.Edit)
    textHolder:SetAllPoints()
    textHolder:SetFrameLevel(f.Edit:GetFrameLevel() + 2)
    f.Edit.Header = textHolder:CreateFontString(nil, "OVERLAY")
    f.Edit.Header:SetPoint("LEFT", f.Edit, "LEFT", 15, 0)   -- Blizzard's header inset
    f.Edit.Typed = textHolder:CreateFontString(nil, "OVERLAY")
    f.Edit.Typed:SetPoint("LEFT", f.Edit.Header, "RIGHT", 0, 0)
    f.Edit.Typed:SetPoint("RIGHT", f.Edit, "RIGHT", -10, 0)
    f.Edit.Typed:SetJustifyH("LEFT")
    f.Edit.Typed:SetWordWrap(false)
    f:Hide()
    return f
end

-- The chat settings with the settings row under the mouse applied (a hovered choice previews before
-- it's picked): a copy, never the saved table. Rows saved under one chat.* key, and the Names, Icons
-- and Channel Names dropdowns, which write several.
Chat.SAMPLE_TOGGLES = {
    ["ch.names"] = { player = "formatPlayer", npc = "formatNPC", level = "showLevel" },
    ["ch.icons"] = { linkIcons = "linkIcons", raceIcons = "raceIcons", classIcons = "classIcons", allyIcon = "allyIcon" },
}
function Chat.SampleDb(db, spec)
    if not (db and spec and spec.value ~= nil) then return db end
    local field = type(spec.path) == "string" and spec.path:match("^chat%.([%w_]+)$")
    local toggles = Chat.SAMPLE_TOGGLES[spec.key]
    if not (field or toggles or spec.key == "ch.channelNames") then return db end
    local copy = {}
    for k, v in pairs(db) do copy[k] = v end
    if field then
        copy[field] = spec.value
    elseif toggles then
        local on = {}
        for token in tostring(spec.value):gmatch("[^,]+") do on[token] = true end
        for token, key in pairs(toggles) do copy[key] = on[token] or false end
    else
        copy.channelNames, copy.shortChannels = spec.value, spec.value ~= "full"
    end
    return copy
end

function Chat.DrawSample(f)
    -- (the saved settings, not GetDb: it gives none while another chat addon draws the chat, and the picture still shows)
    local db = Chat.SampleDb(ns.db and ns.db.profile and ns.db.profile.chat, ns.SettingsPreview and ns.SettingsPreview.activeSpec)
    if not db then f:Hide() return 0, 0 end
    local look = Chat.sampleLook
    local width, height = Chat.SampleWindowSize()

    -- Edit Box Position: outside the window it is EDIT_BOX_GAP away, its backdrop 2 px past it
    local position = db.editBoxPosition or "inside"
    local edgeIn = Chat.EditBoxEdgeIn(db)
    local outside = (position == "above" or position == "below") and (EDIT_BOX_GAP + look.EDIT_HEIGHT - 2 * edgeIn) or 0
    local top = position == "above" and outside or 0

    f.Window:ClearAllPoints()
    f.Window:SetPoint("TOPLEFT", f, "TOPLEFT", 0, -top)
    Chat.DrawSampleWindow(f.Window, db, width, height, Chat.SampleTabs(db))

    local text = f.Text
    text:ClearAllPoints()
    text:SetPoint("TOPLEFT", f.Window, "TOPLEFT", TEXT_PADDING, -(TEXT_PADDING + HEADER_HEIGHT))
    text:SetSize(look.TEXT_WIDTH, look.TEXT_HEIGHT)

    f.Copy:SetShown(db.copyButton and true or false)
    f.Copy:ClearAllPoints()
    f.Copy:SetSize(look.COPY_SIZE, look.COPY_SIZE)
    f.Copy:SetPoint("TOPRIGHT", text, "TOPRIGHT", -2, -2)

    -- the lines, newest at the bottom, in the chat font; over an open edit box inside the window they
    -- move up as EditExtras.PushFor moves them
    local path, size, flags = Chat:MessageFont(nil, db)
    local spacing = db.increaseLineHeight and EXTRA_LINE_SPACING or 0
    local up = position == "inside" and (30 + EditExtras.PUSH_GAP) or 0
    for _, fs in ipairs(f.Lines) do
        ns.SetFont(fs, path, size, flags)
        ns.ApplyShadow(fs, db.chatFont)
        fs:SetWidth(look.TEXT_WIDTH)
    end
    local iconSize = Lines.IconSize(f.Lines[1])
    local preview = ns.SettingsPreview and ns.SettingsPreview.activeSpec
    local specs = Chat.SampleLines(preview and preview.key == "ch.icons")
    local used, prev = up, nil
    for i = #specs, 1, -1 do
        local fs, spec = f.Lines[i], specs[i]
        local info = ChatTypeInfo[spec.info or spec[1]] or ChatTypeInfo.SAY
        fs:SetText(Chat.SampleLine(db, spec, iconSize))
        if info then fs:SetTextColor(info.r, info.g, info.b) end
        fs:ClearAllPoints()
        if prev then
            fs:SetPoint("BOTTOMLEFT", prev, "TOPLEFT", 0, spacing)
        else
            fs:SetPoint("BOTTOMLEFT", text, "BOTTOMLEFT", 0, up)
        end
        used = used + fs:GetStringHeight() + (prev and spacing or 0)
        -- a line that would stick out of the top is left out, as the chat scrolls it away
        fs:SetShown(used <= look.TEXT_HEIGHT)
        prev = fs
    end
    for i = #specs + 1, #f.Lines do f.Lines[i]:Hide() end

    local eb = f.Edit
    eb:ClearAllPoints()
    eb:SetHeight(look.EDIT_HEIGHT)
    if position == "below" then
        eb:SetPoint("TOPLEFT", f.Window, "BOTTOMLEFT", 2, -EDIT_BOX_GAP + edgeIn)
        eb:SetPoint("TOPRIGHT", f.Window, "BOTTOMRIGHT", -2, -EDIT_BOX_GAP + edgeIn)
    elseif position == "above" then
        eb:SetPoint("BOTTOMLEFT", f.Window, "TOPLEFT", 2, EDIT_BOX_GAP - edgeIn)
        eb:SetPoint("BOTTOMRIGHT", f.Window, "TOPRIGHT", -2, EDIT_BOX_GAP - edgeIn)
    else
        eb:SetPoint("TOPLEFT", text, "BOTTOMLEFT", -2, 30)
        eb:SetPoint("TOPRIGHT", text, "BOTTOMRIGHT", 2, 30)
    end
    eb.Bg:ClearAllPoints()
    eb.Bg:SetPoint("TOPLEFT", eb, "TOPLEFT", -2, -Chat.EDIT_BG_IN)
    eb.Bg:SetPoint("BOTTOMRIGHT", eb, "BOTTOMRIGHT", 2, Chat.EDIT_BG_IN)
    Chat.EditBoxBackdrop(eb.Bg, db)
    if eb.Bg and Chat.SampleEditArt then Chat.SampleEditArt(eb, db) end
    local ePath, eSize, eFlags = GetFontData(db.editBoxFont)
    for _, fs in ipairs({ eb.Header, eb.Typed }) do
        ns.SetFont(fs, ePath, eSize, eFlags)
        ns.ApplyShadow(fs, db.editBoxFont)
    end
    local say = ChatTypeInfo.SAY
    eb.Header:SetText(_G.CHAT_SAY_SEND or L["Say: "])
    eb.Typed:SetText(L["brb, buying more snacks"])
    if say then
        eb.Header:SetTextColor(say.r, say.g, say.b)
        eb.Typed:SetTextColor(say.r, say.g, say.b)
    end
    eb:Show()

    f:SetSize(width, height + outside)
    f:Show()
    return width, height + outside
end
