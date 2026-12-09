local _, ns = ...
local L = ns.L

--------------------------------------------------
-- EDIT MODE OVERLAYS
-- An eye button beside Edit Mode's close button hides every selection box (alpha 0: they still drag
-- and click), saved per profile. Edit Mode's Frames checkboxes also toggle FlareUI's frames.
--------------------------------------------------
local EYE_TEXTURE      = "Interface\\LFGFrame\\LFG-Eye"
local EYE_FRAME_OPEN   = 0
local EYE_FRAME_CLOSED = 4
local EYE_FRAME_SIZE   = 64
local EYE_TEXTURE_W, EYE_TEXTURE_H = 512, 256

local eyeButton
local LEM = LibStub("FlareEditMode")
-- the dialogs' Reset Settings button, beside FlareUI Settings and Reset Position (dialog.lua)
LEM.resetSettingsText = L["Reset Settings"]
LEM.resetPositionText = L["Default Position"]
-- Reset Settings wipes every setting of the frame and FlareUI has no undo: it asks first
ns.Dialogs = ns.Dialogs or {}
ns.Dialogs["FLAREUI_RESET_FRAME"] = {
    text = L["Reset every %s setting to its default? Its position stays."],
    button1 = L["Reset"],
    button2 = L["Cancel"],
    OnAccept = function(data) if data and data.reset then data.reset() end end,
    hideOnEscape = true,
}
function LEM.ConfirmReset(name, reset)
    ns.ShowDialog("FLAREUI_RESET_FRAME", name, { reset = reset })
end

--------------------------------------------------
-- 1. HIDING FLAREUI'S FRAMES IN EDIT MODE
-- A frame hidden for any reason goes invisible with its selection box until no reason is left. A
-- frame never hidden here keeps its module's alpha.
--------------------------------------------------
local hiddenFor = {}   -- frame -> { reason = true }

local function EditModeHide(frame, reason, hide)
    if not frame then return end
    local reasons = hiddenFor[frame]
    if not hide and not (reasons and reasons[reason]) then return end
    reasons = reasons or {}
    hiddenFor[frame] = reasons
    reasons[reason] = hide and true or nil
    local off = next(reasons) ~= nil
    frame:SetAlpha(off and 0 or 1)
    local selection = LEM.frameSelections and LEM.frameSelections[frame]
    if not selection then return end
    if not selection.FlareUI_HideHooked then
        selection.FlareUI_HideHooked = true
        hooksecurefunc(selection, "Show", function(s) if s.FlareUI_Hidden then s:Hide() end end)
    end
    selection.FlareUI_Hidden = off
    if off then
        selection:Hide()
    elseif LEM:IsInEditMode() then
        selection:Show()
    end
end

--------------------------------------------------
-- 2. THE FRAMES CHECKBOXES
--------------------------------------------------
-- The checkboxes toggle Blizzard's frames, which FlareUI keeps hidden: in Edit Mode they toggle
-- FlareUI's replacements instead
local SWITCHES = {
    { setter = "SetTargetAndFocusShown", setting = "ShowTargetAndFocus",
      frames = { "FlareUI_UF_Target", "FlareUI_UF_Focus", "FlareUI_UF_TargetOfTarget", "FlareUI_UF_TargetOfFocus" } },
    { setter = "SetPartyFramesShown", setting = "ShowPartyFrames", frames = { "FlareUI_Party" } },
    { setter = "SetRaidFramesShown", setting = "ShowRaidFrames", frames = { "FlareUI_Raid", "FlareUI_RaidTanks" } },
    { setter = "SetBossFramesShown", setting = "ShowBossFrames", frames = { "FlareUI_Boss" } },
    { setter = "SetPetFrameShown", setting = "ShowPetFrame", frames = { "FlareUI_UF_Pet" } },
    { setter = "SetCastBarShown", setting = "ShowCastBar", frames = { "FlareUI_UF_PlayerCastBar" } },
    { setter = "SetBuffsAndDebuffsShown", setting = "ShowBuffsAndDebuffs", frames = { "FlareUI_Buffs", "FlareUI_Debuffs" } },
    -- Resource Bars takes over Duration Bars, Swing Timer and Personal Resource Display
    -- while it runs the matching bars (Blizzard's own are parked then, ResourceBars.lua). box: the
    -- checkbox, enabled here while ours (Blizzard greys Swing Timer and Personal Resource Display
    -- without their CVars, which FlareUI's bars don't need)
    { setter = "SetTimerBarsShown", setting = "ShowTimerBars", box = "TimerBars", frames = { "FlareUI_Resource_timer" } },
    { setter = "SetSwingTimerShown", setting = "ShowSwingTimer", box = "SwingTimer",
      frames = { "FlareUI_Resource_swingMain", "FlareUI_Resource_swingOff", "FlareUI_Resource_swingRanged" } },
    { setter = "SetPersonalResourceDisplayShown", setting = "ShowPersonalResourceDisplay", box = "PersonalResourceDisplay",
      frames = { "FlareUI_Resource_health", "FlareUI_Resource_power", "FlareUI_Resource_mana" } },
}

local switchedOnNow = {}   -- switch -> turned on below: Blizzard's checkbox can't show it until a reload

local function ApplySwitch(switch)
    local manager = EditModeManagerFrame
    local enum = Enum.EditModeAccountSetting and Enum.EditModeAccountSetting[switch.setting]
    if not (manager and enum) then return end
    local ok, shown = pcall(manager.GetAccountSettingValueBool, manager, enum)
    local off = LEM:IsInEditMode() and ok and shown == false and not switchedOnNow[switch] or false
    for _, name in ipairs(switch.frames) do EditModeHide(_G[name], "blizzard", off) end
end

local function ApplySwitches()
    for _, switch in ipairs(SWITCHES) do ApplySwitch(switch) end
end

local function HasFrame(switch)
    for _, name in ipairs(switch.frames) do
        if _G[name] then return true end
    end
    return false
end

-- A switch starts on the first time one of its frames runs on this account, so Edit Mode shows the frame.
-- Once only: unticking it afterwards is the player's choice. Blizzard's setters would taint its raid frame
-- code, so this goes straight to the saved setting.
local function TurnOnNewSwitches()
    local global = ns.db and ns.db.global
    if not global then return end
    global.editModeSwitchesSet = global.editModeSwitchesSet or {}
    for _, switch in ipairs(SWITCHES) do
        local enum = Enum.EditModeAccountSetting and Enum.EditModeAccountSetting[switch.setting]
        if enum and not global.editModeSwitchesSet[switch.setting] and HasFrame(switch) then
            global.editModeSwitchesSet[switch.setting] = true
            C_EditMode.SetAccountSetting(enum, 1)
            switchedOnNow[switch] = true
        end
    end
end

--------------------------------------------------
-- 2b. CHECKBOXES OF HIDDEN BARS
-- Action Bars > Hide Bars is for bars a player never wants to see, Edit Mode included:
-- the bar already stays hidden there (Visibility.lua), and its checkbox in Edit Mode's list goes
-- too. Only Blizzard's stance, pet, possess and totem bars have one (the micro menu and bag bar don't).
-- Blizzard lays the list out in LayoutSettings (on load and when Advanced Options changes); after it,
-- the checkboxes of hidden bars are hidden and the list laid out again with the same two calls
-- LayoutSettings ends with. Nothing runs while no bar is hidden, so nothing of Blizzard's is touched.
--------------------------------------------------
-- the same for Blizzard's minimap pieces FlareUI's minimap icons replace (Minimap >
-- Map Tools): Vehicle Exit Button, Equipment Durability and Group Finder go from the list while ours is
-- on (Blizzard's own are hidden then, MinimapVehicle.lua / MinimapDurability.lua / MinimapEye.lua)
local function MinimapIconOn(key)
    return function()
        local profile = ns.db and ns.db.profile
        local mm = profile and profile.minimap
        return mm and mm.enabled and mm[key] and true or false
    end
end
local HIDDEN_BAR_BOXES = {
    { box = "StanceBar", setting = "hideStanceBar" },
    { box = "PetActionBar", setting = "hidePetBar" },
    { box = "PossessActionBar", setting = "hidePossessBar" },
    { box = "TotemActionBar", setting = "hideTotemBar" },
    { box = "VehicleLeaveButton", hidden = MinimapIconOn("vehicleExit") },
    { box = "DurabilityFrame", hidden = MinimapIconOn("durability") },
    { box = "GroupFinder", hidden = MinimapIconOn("finderEye") },
}
local boxesHidden = {}   -- checkbox -> hidden here

local function BarHidden(setting)
    local profile = ns.db and ns.db.profile
    local vis = profile and profile.visibility
    return vis and vis[setting] and profile.actionbars and profile.actionbars.enabled or false
end

local function ApplyHiddenBarBoxes()
    local account = EditModeManagerFrame and EditModeManagerFrame.AccountSettings
    local boxes = account and account.settingsCheckButtons
    if not boxes or InCombatLockdown() then return end
    local changed = false
    for _, entry in ipairs(HIDDEN_BAR_BOXES) do
        local box = boxes[entry.box]
        if box then
            local hide
            if entry.hidden then hide = entry.hidden() else hide = BarHidden(entry.setting) end
            if hide then
                if box:IsShown() then box:Hide(); changed = true end
                boxesHidden[box] = true
            elseif boxesHidden[box] then
                -- back as Blizzard shows it: its game flavour and Advanced Options decide
                boxesHidden[box] = nil
                local advanced = EditModeManagerFrame:AreAdvancedOptionsEnabled()
                local show = not box.shouldHide and (advanced or box.isBasicOption) or false
                if show ~= box:IsShown() then box:SetShown(show); changed = true end
            end
        end
    end
    -- the taken-over boxes: clickable while FlareUI's bars are theirs (Blizzard's greying is about its
    -- own frames' CVars); the next UpdateDisplay of Blizzard's is followed by this again
    for _, switch in ipairs(SWITCHES) do
        local box = switch.box and boxes[switch.box]
        if box and box.Button and HasFrame(switch) then
            if not box.FlareUI_Owned then
                box.FlareUI_Owned = true
                hooksecurefunc(box, "UpdateDisplay", function(b)
                    if b.FlareUI_Owned and HasFrame(switch) then
                        b.Button:SetEnabled(true)
                        b.Label:SetFontObject("GameFontHighlightMedium")
                    end
                end)
            end
            box.Button:SetEnabled(true)
            box.Label:SetFontObject("GameFontHighlightMedium")
        end
    end
    if not changed then return end
    local scroll = account.SettingsContainer and account.SettingsContainer.ScrollChild
    for _, key in ipairs({ "BasicOptionsContainer", "AdvancedOptionsContainer" }) do
        local container = scroll and scroll[key]
        if container and container.Layout then
            for _, child in ipairs({ container:GetChildren() }) do
                if child.Layout then child:Layout() end
            end
            container:Layout()
        end
    end
    EditModeManagerFrame:Layout()
end
ns.ApplyHiddenBarBoxes = ApplyHiddenBarBoxes

--------------------------------------------------
-- 3. THE EYE BUTTON
--------------------------------------------------
local function IsHidden()
    return ns.db and ns.db.profile and ns.db.profile.editModeOverlaysHidden
end

local function SetEyeFrame(texture, index)
    local cols = EYE_TEXTURE_W / EYE_FRAME_SIZE
    local col, row = index % cols, math.floor(index / cols)
    texture:SetTexCoord(col * EYE_FRAME_SIZE / EYE_TEXTURE_W, (col + 1) * EYE_FRAME_SIZE / EYE_TEXTURE_W,
                        row * EYE_FRAME_SIZE / EYE_TEXTURE_H, (row + 1) * EYE_FRAME_SIZE / EYE_TEXTURE_H)
end

-- Every selection overlay: Blizzard's systems plus addon frames with the selection mixin. The addon
-- ones come from the Edit Mode libraries that made them (FlareEditMode and its LibStub relatives,
-- each with a frameSelections table), read on each visit, plus a walk over every frame in the UI for
-- boxes made any other way. The walk is costly, so it runs once per session, the first time the
-- overlays are hidden.
local addonSelections, walkedSelections
local function WalkedSelections()
    if not walkedSelections then
        walkedSelections = {}
        local frame = EnumerateFrames()
        while frame do
            if frame.ShowHighlighted and frame.ShowSelected and frame.MouseOverHighlight and frame.parent then
                walkedSelections[#walkedSelections + 1] = frame
            end
            frame = EnumerateFrames(frame)
        end
    end
    return walkedSelections
end
local function LibrarySelections(list)
    local libs = { LEM }
    if LibStub and LibStub.IterateLibraries then
        for _, lib in LibStub:IterateLibraries() do libs[#libs + 1] = lib end
    end
    local seen = {}
    for _, lib in ipairs(libs) do
        local selections = type(lib) == "table" and rawget(lib, "frameSelections")
        if type(selections) == "table" and not seen[selections] then
            seen[selections] = true
            for _, selection in pairs(selections) do
                if type(selection) == "table" and selection.SetAlpha then list[#list + 1] = selection end
            end
        end
    end
    return list
end
local function ForEachSelection(fn)
    local seen = {}
    local manager = EditModeManagerFrame
    if manager and manager.registeredSystemFrames then
        for _, system in ipairs(manager.registeredSystemFrames) do
            local selection = system.Selection
            if selection and not seen[selection] then
                seen[selection] = true
                fn(selection)
            end
        end
    end
    if not addonSelections then addonSelections = LibrarySelections({}) end
    for _, list in ipairs({ addonSelections, WalkedSelections() }) do
        for _, frame in ipairs(list) do
            if not seen[frame] then
                seen[frame] = true
                fn(frame)
            end
        end
    end
end

local function ApplyOverlays()
    local alpha = IsHidden() and 0 or 1
    ForEachSelection(function(selection) selection:SetAlpha(alpha) end)
end

local function UpdateEye()
    if not eyeButton then return end
    local hidden = IsHidden()
    SetEyeFrame(eyeButton:GetNormalTexture(), hidden and EYE_FRAME_CLOSED or EYE_FRAME_OPEN)
end

local SyncTooltipSample   -- (3c)

local function ToggleEditModeOverlays()
    if not ns.db or not ns.db.profile then return end
    ns.db.profile.editModeOverlaysHidden = not ns.db.profile.editModeOverlaysHidden
    ApplyOverlays()
    UpdateEye()
    SyncTooltipSample()
    -- the minimap edge icons' grab glow follows the boxes
    local moves = ns.Minimap and ns.Minimap.Moves
    if moves and moves.UpdateHandles then moves.UpdateHandles() end
end

local function CreateEye()
    if eyeButton or not EditModeManagerFrame then return end
    eyeButton = CreateFrame("Button", "FlareUI_EditModeEye", EditModeManagerFrame)
    eyeButton:SetSize(28, 28)
    eyeButton:SetFrameLevel(EditModeManagerFrame:GetFrameLevel() + 10)
    local close = EditModeManagerFrame.CloseButton
    if close then
        eyeButton:SetPoint("RIGHT", close, "LEFT", -2, 0)
    else
        eyeButton:SetPoint("TOPRIGHT", EditModeManagerFrame, "TOPRIGHT", -40, -6)
    end
    eyeButton:SetNormalTexture(EYE_TEXTURE)
    eyeButton:SetHighlightTexture("Interface\\Buttons\\ButtonHilight-Square", "ADD")
    eyeButton:SetScript("OnClick", function() ToggleEditModeOverlays() end)
    eyeButton:SetScript("OnEnter", function(self)
        ns.OwnGameTooltip(self, "ANCHOR_RIGHT")
        GameTooltip:SetText(L["Toggle Edit Mode Overlays"])
        GameTooltip:Show()
    end)
    eyeButton:SetScript("OnLeave", GameTooltip_Hide)
    UpdateEye()
end

--------------------------------------------------
-- 3b. FIRST-TIME HINT
-- Says where the options are, until the first FlareUI frame is clicked (per account, never again after
-- that). A Blizzard frame without FlareUI options doesn't end it: an action bar (FlareUI's options
-- in its dialog while Action Bars is on) does, as FlareUI's own frames do.
--------------------------------------------------
local hint

local function HintSeen()
    local global = ns.db and ns.db.global
    return not global or global.editModeHintSeen
end

local function HideHint(seen)
    if hint then hint:Hide() end
    if seen and ns.db and ns.db.global then ns.db.global.editModeHintSeen = true end
end

local function ShowHint()
    -- (the Gamepad UI has its own way round Edit Mode; only with something of FlareUI's to click)
    local profile = ns.db and ns.db.profile
    local anyFrame = next(LEM.frameSelections or {}) or (profile and profile.actionbars and profile.actionbars.enabled)
    if HintSeen() or ns.IsGamepadUI() or not anyFrame then return end
    if not hint then
        hint = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
        hint:SetFrameStrata("DIALOG")
        hint:SetPoint("TOP", UIParent, "TOP", 0, -70)
        hint:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8X8" })
        hint:SetBackdropColor(0, 0, 0, 0.75)
        hint.text = hint:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        hint.text:SetPoint("CENTER")
        hint.text:SetText(L["Click a FlareUI frame to see its options"])
        hint:SetSize(hint.text:GetStringWidth() + 32, hint.text:GetStringHeight() + 16)
    end
    hint:Show()
end

--------------------------------------------------
-- 3c. HUD TOOLTIP SAMPLE
-- Blizzard's HUD Tooltip mover is an empty box: with the overlays hidden (eye) there is nothing to
-- see or grab. A sample tooltip fills it while it shows. Our own frame anchored to it
-- (nothing added to Blizzard's), drawn under the mover's selection and deaf to the mouse, so drags
-- still reach the mover.
--------------------------------------------------
local tooltipSample

function SyncTooltipSample()
    local box = _G.GameTooltipDefaultContainer
    if not (tooltipSample and box) then return end
    tooltipSample:SetShown(box:IsShown())
    -- with the overlays showing, Blizzard's mover writes its own name on the box: ours would sit
    -- under it twice. Our title only while the overlays are hidden (eye)
    tooltipSample.title:SetShown(IsHidden() and true or false)
    -- the chat window follows its Background Opacity setting live; so does the sample
    local chat = ns.db and ns.db.profile and ns.db.profile.chat
    tooltipSample.backdrop:SetBackdropColor(1, 1, 1, (chat and chat.opacity) or 0.6)
end

local function MakeTooltipSample()
    local box = _G.GameTooltipDefaultContainer
    if tooltipSample or not box then return end
    local f = CreateFrame("Frame", nil, UIParent)
    tooltipSample = f
    f:SetAllPoints(box)
    f:SetFrameStrata(box:GetFrameStrata())
    f:SetFrameLevel(math.max(0, box:GetFrameLevel() - 1))
    f:EnableMouse(false)
    f:Hide()

    -- FlareUI's look: the chat window's background (Chat.WindowBackdrop: dark dialog texture,
    -- white tint, at the chat's Background Opacity, default 0.6) inside FlareUI Thin
    f.backdrop = CreateFrame("Frame", nil, f, "BackdropTemplate")
    f.backdrop:SetAllPoints()
    local LSM = LibStub("LibSharedMedia-3.0")
    local bgFile = LSM:Fetch("background", "Blizzard Dialog Background Dark", true) or "Interface\\DialogFrame\\UI-DialogBox-Background-Dark"
    local edgeFile = LSM:Fetch("border", "FlareUI Thin")
    local inset = 3
    f.backdrop:SetBackdrop({ bgFile = bgFile, edgeFile = edgeFile, tile = false, tileSize = 0, edgeSize = ns.BorderEdgeSize(edgeFile, 16), insets = { left = inset, right = inset, top = inset, bottom = inset } })
    local c = ns.BORDER_COLOR
    f.backdrop:SetBackdropBorderColor(c.r, c.g, c.b, c.a or 1)
    f.backdrop:SetFrameLevel(f:GetFrameLevel())

    -- the chat's selected tab colour for the title, its unselected tab colour for the line (Chat.lua)
    local title = f.backdrop:CreateFontString(nil, "ARTWORK", "GameFontNormalLarge")
    title:SetPoint("TOPLEFT", 12, -12)
    title:SetPoint("RIGHT", -12, 0)
    title:SetJustifyH("LEFT")
    title:SetTextColor(0.80, 0.60, 0.34)
    title:SetText(HUD_EDIT_MODE_HUD_TOOLTIP_LABEL or L["Tooltips"])
    f.title = title
    local line = f.backdrop:CreateFontString(nil, "ARTWORK", "GameTooltipText")
    line:SetPoint("TOPLEFT", title, "BOTTOMLEFT", 0, -6)
    line:SetPoint("RIGHT", -12, 0)
    line:SetJustifyH("LEFT")
    line:SetTextColor(0.56, 0.51, 0.46)
    line:SetText(L["Tooltips show here. Drag this to move them."])

    box:HookScript("OnShow", SyncTooltipSample)
    box:HookScript("OnHide", SyncTooltipSample)
end

--------------------------------------------------
-- 4. HOOKS
--------------------------------------------------
local function OnEditModeShown()
    addonSelections = nil   -- frames made since the last visit are found again
    ApplyHiddenBarBoxes()
    CreateEye()
    UpdateEye()
    ShowHint()
    MakeTooltipSample()
    SyncTooltipSample()
    -- after Blizzard and the libraries show their selections
    if IsHidden() then C_Timer.After(0, ApplyOverlays) end
end

local hooked = false
local function Hook()
    if hooked or not EditModeManagerFrame then return end
    hooked = true
    EditModeManagerFrame:HookScript("OnShow", OnEditModeShown)
    -- a selected system can be re-shown by Blizzard; keep it invisible
    hooksecurefunc(EditModeManagerFrame, "SelectSystem", function(_, systemFrame)
        if IsHidden() then C_Timer.After(0, ApplyOverlays) end
        local profile = ns.db and ns.db.profile
        local bars = profile and profile.actionbars and profile.actionbars.enabled
        local system = systemFrame and systemFrame.system
        if bars and Enum.EditModeSystem and canaccessvalue(system) and system == Enum.EditModeSystem.ActionBar then
            HideHint(true)
        end
    end)
    -- (nil: the selection was only cleared, as Edit Mode opens)
    LEM:RegisterCallback("select", function(frame) if frame then HideHint(true) end end)
    -- the hidden bars' checkboxes, after Blizzard shows the list again (Advanced Options)
    if EditModeManagerFrame.AccountSettings and EditModeManagerFrame.AccountSettings.LayoutSettings then
        hooksecurefunc(EditModeManagerFrame.AccountSettings, "LayoutSettings", ApplyHiddenBarBoxes)
    end
    -- the Frames checkboxes (a click, or Blizzard setting them as Edit Mode opens)
    local account = EditModeManagerFrame.AccountSettings
    for _, switch in ipairs(SWITCHES) do
        if account and type(account[switch.setter]) == "function" then
            hooksecurefunc(account, switch.setter, function(_, _, isUserInput)
                if isUserInput then switchedOnNow[switch] = nil end
                ApplySwitch(switch)
            end)
        end
    end
    -- after the modules show their frames for Edit Mode
    LEM:RegisterCallback("enter", function()
        C_Timer.After(0, function()
            TurnOnNewSwitches()
            ApplySwitches()
        end)
    end)
    LEM:RegisterCallback("exit", ApplySwitches)
    LEM:RegisterCallback("exit", function() HideHint(false) end)
end

local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function()
    Hook()
    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then OnEditModeShown() end
    -- after the modules have made their frames
    C_Timer.After(0, TurnOnNewSwitches)
end)
