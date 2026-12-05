local ADDON_NAME, ns = ...
local L = ns.L

--------------------------------------------------
-- LAUNCHER
-- The ways into the settings panel (Settings/Panel.lua): /fui, the key binding, the radial menu,
-- the addon compartment and FlareUI's page in Options > AddOns. Also /rl.
--------------------------------------------------

--------------------------------------------------
-- 1. SLASH COMMANDS
--------------------------------------------------
-- Lists only the commands that currently do something
local function PrintCommands()
    local function Line(command, text) print("  |cffffff00" .. command .. "|r - " .. text) end
    print("|cff00ccffFlareUI:|r " .. L["commands"])
    Line("/flareui, /fui", L["Open configuration."])
    if ns.FCMActive() then Line("/fui cm", L["Toggle Fake CM setup mode."]) end
    Line("/fui pad", L["Switch Gamepad mode on or off."])
    Line("/fui tour", L["Run the setup tour."])
    Line("/fui buff", L["Open the Buff Reminders settings."])
    Line("/fui perf", L["Measure FlareUI's performance (type it alone for the commands)."])
    Line("/fui errors", L["Errors FlareUI caught, to copy into a bug report (\"/fui errors clear\" empties the list)."])
    local qol = ns.db and ns.db.profile.tweaks
    if qol and qol.enabled and qol.way then Line("/way", L["Place a map pin (type it alone for the formats)."]) end
    Line("/fui profile <name>", L["Switch to another profile, as in Settings > Profiles (a macro can do it)."])
    Line("/fui scale reset", L["Turns FlareUI's UI Scale off, back to Blizzard's own scale."])
    Line("/rl", L["Reload UI shortcut."])
end

-- (toonic) /fui profile <name>: the profile switch of Settings > Profiles, for a macro (a radial, a
-- key). The name as a profile has it, any case, quotes allowed; the reload is asked for as there.
function ns.ProfileCommand(arg)
    local db = ns.db
    if not (db and db.GetProfiles and db.SetProfile) then return end
    -- (quotes round the name allowed: /fui profile "TV")
    local want = (arg or ""):match("^%s*(.-)%s*$"):gsub("^[\"']", ""):gsub("[\"']$", "")
    local names = db:GetProfiles()
    table.sort(names)
    if want == "" then
        print("|cff00ccffFlareUI:|r " .. L["Your profiles:"] .. " " .. table.concat(names, ", "))
        return
    end
    local found
    for _, name in ipairs(names) do
        if name:lower() == want:lower() then found = name break end
    end
    if not found then
        print("|cff00ccffFlareUI:|r " .. L["No profile named %s. Your profiles:"]:format(want) .. " " .. table.concat(names, ", "))
    elseif found == db:GetCurrentProfile() then
        print("|cff00ccffFlareUI:|r " .. L["Already on profile %s."]:format(found))
    elseif InCombatLockdown() then
        print("|cff00ccffFlareUI:|r " .. L["Profiles can't be switched in combat."])
    else
        db:SetProfile(found)
    end
end

--------------------------------------------------
-- 2. KEY BINDING
--------------------------------------------------
-- Bindings.xml and the radial menu's FlareUI Settings panel
BINDING_HEADER_FLAREUI = "FlareUI"
BINDING_NAME_FLAREUI_SETTINGS = L["Open Settings"]
function FlareUI_ToggleSettings()
    if ns.SettingsPanel then ns.SettingsPanel:Toggle() end
end

--------------------------------------------------
-- 3. BLIZZARD'S OPTIONS > ADDONS
--------------------------------------------------
-- A NEW tag beside FlareUI in Blizzard's AddOns list, while one of FlareUI's own pages still has one.
-- Blizzard's tag only follows list-style pages, and this one is a canvas: so a tag of our own over the
-- row, which only reads Blizzard's list and writes nothing to it. The list recycles and scrolls its rows,
-- so the row is looked up again while the window is open. Not in the Gamepad UI (see below).
local TAG_SCALE, TAG_GAP, TAG_CHECK = 0.75, 4, 0.1
local function AddListTag(category)
    local list = SettingsPanel and SettingsPanel.GetCategoryList and SettingsPanel:GetCategoryList()
    if not (list and list.ScrollBox and list.FindCategoryElementData and ns.SettingsPanel) then return end

    local watcher = CreateFrame("Frame", nil, SettingsPanel)
    local tag = ns.SettingsPanel.NewBadge(watcher)
    tag:SetScale(TAG_SCALE)
    tag:SetFrameStrata("HIGH")
    tag:Hide()

    local wanted, elapsed, placedOn = false, 0, nil
    local function FindRow()
        local data = list:FindCategoryElementData(category)
        return data and list.ScrollBox:FindFrame(data)
    end
    watcher:SetScript("OnShow", function()
        wanted = ns.Settings:AnyNew()
        elapsed, placedOn = TAG_CHECK, nil
        tag:Hide()
    end)
    watcher:SetScript("OnUpdate", function(_, delta)
        if not wanted then return end
        elapsed = elapsed + delta
        if elapsed < TAG_CHECK then return end
        elapsed = 0
        local ok, row = pcall(FindRow)
        local label = ok and row and row:IsVisible() and row.Label
        if not label then
            tag:Hide()
            placedOn = nil
            return
        end
        if placedOn ~= row then
            placedOn = row
            tag:ClearAllPoints()
            tag:SetPoint("LEFT", label, "LEFT", (label:GetStringWidth() + TAG_GAP) / TAG_SCALE, 0)
        end
        tag:Show()
    end)
end

local function RegisterOptionsPage()
    local panel = CreateFrame("Frame", "FlareUI_BlizzOptionsPanel", UIParent)
    panel.name = "FlareUI"

    local banner = panel:CreateTexture(nil, "ARTWORK")
    banner:SetTexture("Interface\\AddOns\\FlareUI\\Media\\Art\\Banner.png")
    banner:SetSize(256, 256)
    banner:SetPoint("CENTER", panel, "CENTER", 0, 60)
    banner:SetAlpha(0.9)

    local title = panel:CreateFontString(nil, "OVERLAY", "GameFontNormalHuge")
    title:SetPoint("TOP", banner, "BOTTOM", 0, -20)
    title:SetText(L["FlareUI"])
    title:SetTextColor(1, 0.82, 0)

    local subtitle = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
    subtitle:SetPoint("TOP", title, "BOTTOM", 0, -5)
    subtitle:SetText(L["Your friendly UI overhowl"])

    local version = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
    version:SetPoint("TOP", subtitle, "BOTTOM", 0, -10)
    version:SetText(L["Version: %s"]:format(C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or "Dev"))
    version:SetTextColor(0.6, 0.6, 0.6)

    local credit = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
    credit:SetPoint("TOP", version, "BOTTOM", 0, -6)
    credit:SetText(L["Doggie art by Clari Turela"])
    credit:SetTextColor(0.6, 0.6, 0.6)

    -- In the Gamepad UI a button here (or /fui) runs FlareUI code inside Blizzard's controller
    -- navigation and hangs the client: the other ways in are named instead
    if ns.IsGamepadUI() then
        local hint = panel:CreateFontString(nil, "OVERLAY", "GameFontHighlightMedium")
        hint:SetPoint("TOP", credit, "BOTTOM", 0, -40)
        hint:SetWidth(420)
        hint:SetText(L["Open FlareUI's settings from the minimap's addon button or FlareUI's key binding."])
    else
        local open = CreateFrame("Button", nil, panel, "UIPanelButtonTemplate")
        open:SetSize(220, 40)
        open:SetPoint("TOP", credit, "BOTTOM", 0, -40)
        open:SetText(L["Open Configuration"])
        -- a family: GameFontNormal's file alone draws Russian as boxes on an English client
        ns.SetFontFamily(open:GetFontString(), (GameFontNormal:GetFont()), 14, "OUTLINE")
        -- Blizzard's Options closes as FlareUI's window opens: its own Close, which keeps
        -- the settings (asking first if some are unapplied) and skips going back to the game menu
        open:SetScript("OnClick", function()
            ns.SettingsPanel:Open()
            if SettingsPanel and SettingsPanel:IsShown() and SettingsPanel.Close then pcall(SettingsPanel.Close, SettingsPanel, true) end
        end)
    end

    local category = Settings.RegisterCanvasLayoutCategory(panel, panel.name)
    Settings.RegisterAddOnCategory(category)
    if not ns.IsGamepadUI() then AddListTag(category) end
end

-- Blizzard's Quick Keybind Mode: point at a button and press a key to bind it. Not in a fight.
function ns.OpenQuickKeybind()
    if InCombatLockdown() then
        UIErrorsFrame:AddMessage(ERR_NOT_IN_COMBAT, 1, 0.1, 0.1)
        return
    end
    if not QuickKeybindFrame and C_AddOns and C_AddOns.LoadAddOn then
        C_AddOns.LoadAddOn("Blizzard_QuickKeybind")
    end
    if QuickKeybindFrame then
        if ns.SettingsPanel and ns.SettingsPanel.Hide then ns.SettingsPanel:Hide() end
        QuickKeybindFrame:Show()
    end
end

--------------------------------------------------
-- 4. LOGIN
--------------------------------------------------
local loader = CreateFrame("Frame")
loader:RegisterEvent("PLAYER_LOGIN")
loader:SetScript("OnEvent", function(self)
    self:UnregisterAllEvents()
    RegisterOptionsPage()

    SLASH_FLARERL1 = "/rl"
    SlashCmdList.FLARERL = ns.Reload

    -- /kb opens Blizzard's Quick Keybind Mode, unless another addon already owns /kb
    local kbTaken = false
    for name in pairs(SlashCmdList) do
        for i = 1, 9 do
            local cmd = _G["SLASH_" .. name .. i]
            if not cmd then break end
            if cmd:lower() == "/kb" then kbTaken = true end
        end
    end
    if not kbTaken then
        SLASH_FLAREKB1 = "/kb"
        SlashCmdList.FLAREKB = function() ns.OpenQuickKeybind() end
    end

    SLASH_FLAREUI1 = "/flareui"
    SLASH_FLAREUI2 = "/fui"
    SlashCmdList.FLAREUI = function(msg)
        local raw = msg:match("^%s*(.-)%s*$")
        msg = raw:lower()
        if msg == "" then
            ns.SettingsPanel:Toggle()
        elseif msg == "cm" then
            ns.ToggleFCMSetupMode()
        elseif msg == "pad" or msg == "gamepad" then
            ns.ToggleGamepadMode()
        elseif msg == "tour" then
            ns.ShowTour()
        elseif msg == "buff" or msg == "buffs" then
            ns.SettingsPanel:Open("br")   -- the Buff Reminders page (a command, not another button)
        elseif msg == "kb" then
            ns.OpenQuickKeybind()
        elseif msg == "profile" or msg:find("^profile%s") then
            ns.ProfileCommand(raw:sub(9))   -- (the name's own case)
        elseif msg == "perf" or msg:find("^perf%s") then
            ns.Perf.Command(raw:sub(5))   -- keeps the recording name's case
        elseif msg == "mapdebug" then
            -- a developer's probe: the square map's border and every button around it (Minimap.lua)
            if ns.Minimap and ns.Minimap.DebugLayers then ns.Minimap.DebugLayers() end
        elseif msg == "scale reset" then
            -- UI Scale back to Off, for an interface too small to use (Tweaks.lua 17b)
            if ns.Tweaks and ns.Tweaks.UIScale then ns.Tweaks.UIScale.Reset() end
        elseif msg == "ownbars on" or msg == "ownbars off" then
            -- a test switch: FlareUI's own action bars, or Blizzard's (ActionBarsOwn.lua); applies after a reload
            local ab = ns.db and ns.db.profile and ns.db.profile.actionbars
            if ab then
                if msg == "ownbars off" then ab.ownBars = false else ab.ownBars = nil end
                print("|cffFF8000FlareUI|r: " .. (msg == "ownbars off" and "Blizzard's action bars" or "FlareUI's action bars") .. " after a /reload.")
            end
        elseif msg == "errors" or msg:find("^errors%s") then
            ns.ErrorsCommand(msg:sub(8))
        elseif msg == "taint" or msg:find("^taint%s") then
            ns.TaintWatch.Command(msg:sub(6))   -- a developer's Gamepad UI probe (TaintWatch.lua)
        elseif msg == "padlog" then
            -- a developer's probe: the controller radial's stick events (RadialMenu.lua)
            if ns.RadialMenu and ns.RadialMenu.PadLogCommand then ns.RadialMenu.PadLogCommand() end
        elseif msg == "barlog" then
            ns.BarLog.Command()   -- Blizzard's bottom bars as Edit Mode opens and closes (PerfTrace.lua)
        elseif msg == "cvarlog" or msg == "settingslog" then
            ns.SettingsLog.Command()   -- Blizzard settings written at login, and by whom (PerfTrace.lua)
        elseif msg == "saylog" or msg:find("^saylog%s") then
            ns.SayLog.Command(msg:sub(7))   -- a Say / Yell line check for missing-chat reports (SayLog.lua)
        elseif msg == "range" then
            -- a developer's probe for target / focus range fading (UnitFrames.lua), for bug reports
            if ns.UnitFrames and ns.UnitFrames.RangeReport then ns.UnitFrames.RangeReport() end
        elseif msg == "druidbar" then
            -- a developer's test: Mana on Shapeshift on any class (UnitFrames.lua)
            if ns.UnitFrames and ns.UnitFrames.ShiftManaTest then ns.UnitFrames.ShiftManaTest() end
        elseif msg == "plates" then
            -- what the Nameplates module sees, for bug reports (Nameplates.lua)
            if ns.Nameplates and ns.Nameplates.Report then ns.Nameplates.Report() end
        else
            PrintCommands()
        end
    end
end)

--------------------------------------------------
-- 4b. ESC MENU BUTTON: a FlareUI button in the game menu, right under Shop
-- (General > Interface > ESC Menu, off, account-wide: db.global.escMenuButton). Blizzard rebuilds the
-- menu each time it opens (GameMenuFrameMixin:InitButtons); the button is added after that, and its
-- layout index puts it after Shop (Options when the shop is off). Read each time: no reload needed.
--------------------------------------------------
ns.EscMenu = {}
function ns.EscMenu.Add(menu)
    -- (also in the Gamepad UI: controller players use it; GitHub #224)
    if not (ns.db and ns.db.global and ns.db.global.escMenuButton) then return end
    local after
    for _, b in ipairs(menu.buttons or {}) do
        local text = b:GetText()
        if text == _G.BLIZZARD_STORE then after = b break end
        if text == _G.GAMEMENU_OPTIONS then after = b end
    end
    local button = menu:AddButton(L["FlareUI"], function()
        PlaySound(SOUNDKIT.IG_MAINMENU_OPTION)
        HideUIPanel(menu)
        if ns.SettingsPanel then ns.SettingsPanel:Open() end
    end)
    if button and after and after.layoutIndex then
        button.layoutIndex = after.layoutIndex + 0.5
        button.topPadding = nil
    end
    if menu.MarkDirty then menu:MarkDirty() end
end
function ns.EscMenu.Hook()
    local menu = _G.GameMenuFrame
    if ns.EscMenu.hooked or not (menu and menu.InitButtons) then return end
    ns.EscMenu.hooked = true
    hooksecurefunc(menu, "InitButtons", ns.EscMenu.Add)
end
ns.EscMenu.Hook()
if not ns.EscMenu.hooked and EventUtil and EventUtil.ContinueOnAddOnLoaded then
    EventUtil.ContinueOnAddOnLoaded("Blizzard_GameMenu", ns.EscMenu.Hook)
end

--------------------------------------------------
-- 5. ADDON COMPARTMENT (## AddonCompartmentFunc* in the TOC)
--------------------------------------------------
function FlareUI_OnAddonCompartmentClick(_, buttonName)
    if buttonName == "RightButton" then ns.ToggleFCMSetupMode() else ns.SettingsPanel:Toggle() end
end

function FlareUI_OnAddonCompartmentEnter(_, menuButtonFrame)
    ns.OwnGameTooltip(menuButtonFrame, "ANCHOR_LEFT")
    GameTooltip:AddLine(L["FlareUI"])
    GameTooltip:AddLine(L["Left-click: open settings"], 1, 1, 1)
    if ns.FCMActive() then GameTooltip:AddLine(L["Right-click: toggle Fake CM setup mode"], 1, 1, 1) end
    GameTooltip:Show()
end

function FlareUI_OnAddonCompartmentLeave()
    GameTooltip:Hide()
end
