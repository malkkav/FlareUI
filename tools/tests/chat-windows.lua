local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local Widget = getmetatable(env.UIParent)
local function noop() end
local function isProtected(self) return self.protected == true end
local function isOwned(self, owner) return self:GetOwner() == owner end
Widget.IsProtected, Widget.IsOwned = isProtected, isOwned

function Widget:SetMultiLine(value) self.multiline = value end
function Widget:SetLooping(value) self.looping = value end

function Widget:GetHorizontalScroll() return self.horizontalScroll or 0 end
function Widget:GetHorizontalScrollRange()
    return math.max(0, self:GetScrollChild():GetWidth() - self:GetWidth())
end
function Widget:SetHorizontalScroll(value)
    local old = self:GetHorizontalScroll()
    self.horizontalScroll = value
    if old ~= value then self:RunScript("OnHorizontalScroll", value) end
end

local cv = {
    chatStyle = "classic", Sound_MasterVolume = 0.5, showTimestamps = "none", whisperMode = "inline",
}
env.C_CVar = {
    GetCVar = function(key) return cv[key] end,
    SetCVar = function(key, value) cv[key] = tostring(value); ui:emit("CVAR_UPDATE", key) end,
}
env.C_AddOns.IsAddOnLoaded = function(name) return name == "MisspelledForever" end
env.time = function() return 1000 end
env.TimeUtil = { BetterDate = function(format, at) return os.date("!" .. format, at) end }
env.Constants = { ChatFrameConstants = { MaxChatWindows = 3 } }
env.canaccessvalue = function() return true end
env.canaccesstable = env.canaccessvalue
env.canaccessallvalues = function(...)
    for i = 1, select("#", ...) do if not env.canaccessvalue((select(i, ...))) then return false end end
    return true
end
env.IsInInstance = function() return false, "none" end
env.IsInGuild = function() return true end
env.IsInGroup = function(category) return category == env.LE_PARTY_CATEGORY_HOME end
env.IsInRaid = function() return false end
env.LE_PARTY_CATEGORY_HOME, env.LE_PARTY_CATEGORY_INSTANCE = 1, 2
env.GetChannelName = function(name) return name == "Trade" and 2 or 0 end
env.IsSecureCmd = function(command) return command == "/cast" end
env.IsModifierKeyDown = function() return false end
env.tContains = function(array, value)
    for _, entry in ipairs(array) do if entry == value then return true end end
    return false
end
env.SLASH_SAY1, env.SLASH_GUILD1, env.SLASH_WHISPER1 = "/s", "/g", "/w"
env.CHAT_SAY_GET, env.CHAT_WHISPER_GET, env.CHAT_MONSTER_SAY_GET = "%s says: ", "%s whispers: ", "%s says: "
env.ChatTypeInfo = { SAY = { r = 1, g = 1, b = 1 }, PARTY = { r = 0.6, g = 0.85, b = 1, id = 2 } }
env.ChatTypeGroup = { SAY = { "CHAT_MSG_SAY" }, PARTY = { "CHAT_MSG_PARTY" } }
env.C_ClassColor = { GetClassColor = noop }
env.C_Item = { GetItemNameByID = function() return "Linen Cloth" end }
env.C_Spell = { GetSpellName = function() return "Frostbolt" end }
env.C_Texture = { GetAtlasInfo = noop }
env.GetCVarBool = function() return false end
env.GetQuestDifficultyColor = function() return env.CreateColor(1, 1, 0, 1) end

local hooks, listeners = {}, {}
local callbackRegistry = env.CreateFrame("Frame")
env.EventRegistry = callbackRegistry
env.LinkUtil = { IsLinkHandlerRegistered = function() return false end, RegisterLinkHandler = noop }
env.ChatFrameUtil = { GetTimestampFormat = noop }
local libraries = {
    ["LibSharedMedia-3.0"] = {
        IsValid = function(_, _, name) return name == "Test Border" end,
        Fetch = function(_, _, name) return "Media/" .. name end,
    },
    ["AceEvent-3.0"] = { Embed = function(_, mod)
        function mod:RegisterEvent(event, method) listeners[event] = method end
    end },
    ["AceTimer-3.0"] = { Embed = function(_, mod)
        function mod:ScheduleTimer(callback, delay) env.C_Timer.After(delay, callback) end
    end },
    ["AceHook-3.0"] = { Embed = function(_, mod)
        function mod:SecureHook(...) env.hooksecurefunc(...) end
        function mod:SecureHookScript(frame, script, callback) frame:HookScript(script, callback) end
    end },
}
env.LibStub = function(name) return libraries[name] end

local dock = env.CreateFrame("Frame", "GeneralDockManager", env.UIParent)
dock.DOCKED_CHAT_FRAMES = {}
dock.scrollFrame = env.CreateFrame("ScrollFrame", "GeneralDockManagerScrollFrame", dock)
dock.scrollFrame:SetScrollChild(env.CreateFrame("Frame", nil, dock.scrollFrame))
dock.overflowButton = env.CreateFrame("Button", nil, dock)
env.GENERAL_CHAT_DOCK = dock
env.FCFDock_GetSelectedWindow = function(self) return self.selected end
env.FCFDock_SelectWindow = function(self, frame)
    self.selected = frame
    env.SELECTED_CHAT_FRAME = frame
    for _, window in ipairs(self.DOCKED_CHAT_FRAMES) do window:SetShown(window == frame) end
end
env.FCF_GetChatFrameByID = function(id) return env["ChatFrame" .. id] end
env.FCF_SetWindowName = function(frame, name) frame.name = name; env["ChatFrame" .. frame.id .. "Tab"]:SetText(name) end
for _, name in ipairs({
    "FCF_SelectDockFrame", "FCF_Tab_OnClick", "FCF_OpenNewWindow", "FCF_DockFrame", "FCF_UnDockFrame", "FCF_Close",
    "FCFDock_UpdateTabs", "FCF_StartAlertFlash", "FCF_StopAlertFlash", "FCFTab_UpdateAlpha", "FCFTab_UpdateColors",
    "FCF_OpenTemporaryWindow", "FCF_DockUpdate", "PanelTemplates_TabResize",
}) do
    env[name] = function() hooks[name] = (hooks[name] or 0) + 1 end
end

env.FCF_UnDockFrame = function(frame)
    for i, candidate in ipairs(dock.DOCKED_CHAT_FRAMES) do
        if candidate == frame then table.remove(dock.DOCKED_CHAT_FRAMES, i); break end
    end
    frame.isDocked = false
end
env.FCF_DockFrame = function(frame, at)
    frame.isDocked = true
    table.insert(dock.DOCKED_CHAT_FRAMES, at, frame)
end
local savedDock = {}
env.SetChatWindowDocked = function(id, place) savedDock[id] = place end
env.FCF_SaveDock = function() for i, frame in ipairs(dock.DOCKED_CHAT_FRAMES) do env.SetChatWindowDocked(frame:GetID(), i) end end
env.FCF_SetLocked = function(frame, locked) frame.isLocked = locked end
env.FCF_SavePositionAndDimensions = function(frame) frame.savedPosition = { frame:GetPoint() } end
env.FCF_CheckShowChatFrame = function(frame) frame:Show() end
env.FCF_CanOpenNewWindow = function() return true end
env.FCF_PopInWindow = function(frame) frame.poppedIn = true end
env.FCF_SetExpandedUninteractable = function(frame, state) frame.isUninteractable = state end
env.ShowUIPanel = function(panel) panel:Show() end
env.RENAME_CHAT_WINDOW, env.NEW_CHAT_WINDOW, env.CLOSE_CHAT_WINDOW = "Rename", "New Window", "Close"
env.LOCK_WINDOW, env.UNLOCK_WINDOW = "Lock", "Unlock"
env.MAKE_UNINTERACTABLE, env.MAKE_INTERACTABLE = "Disable Interaction", "Enable Interaction"
env.ChatConfigFrame = env.CreateFrame("Frame", nil, env.UIParent)
env.ChatConfigFrame:Hide()
local editMode = env.CreateFrame("Frame", "EditModeManagerFrame", env.UIParent)
editMode.CanEnterEditMode = function() return true end
editMode.IsEditModeActive = function(self) return self:IsShown() end
editMode:Hide()
local menu
env.MenuUtil = { CreateContextMenu = function(owner, build)
    menu = {}
    build(owner, {
        CreateDivider = noop,
        CreateButton = function(_, text, action)
            assert(text)
            local entry = { action = action, enabled = true }
            function entry:SetEnabled(enabled) self.enabled = enabled end
            entry.CreateDivider = noop
            function entry:CreateRadio(label, selected, pick, value)
                self.radios = self.radios or {}
                self.radios[#self.radios + 1] = { label = label, selected = selected, pick = pick, value = value }
            end
            menu[text] = entry
            return entry
        end,
    })
end }

env.CHAT_FRAMES = {}
local function window(id, title)
    local name = "ChatFrame" .. id
    local cf = env.CreateFrame("ScrollingMessageFrame", name, env.UIParent)
    cf.name, cf.id, cf.isDocked = title, id, true
    cf.GetName = function() return name end
    cf.left, cf.bottom = 200, 200
    cf:SetSize(300, 180)
    cf.offset, cf.spacing, cf.fadeResets = 0, 4, 0
    cf.messages = {}
    cf.GetID = function(self) return self.id end
    cf.GetMaxScrollRange = function() return 12 end
    cf.SetScrollOffset = function(self, value) self.offset = value end
    cf.GetScrollOffset = function(self) return self.offset end
    cf.AtBottom = function(self) return self.offset == 0 end
    cf.SetSpacing = function(self, value) self.spacing = value end
    cf.GetSpacing = function(self) return self.spacing end
    cf.SetTimeVisible = function(self, value) self.timeVisible = value end
    cf.maxLines = 128
    cf.GetMaxLines = function(self) return self.maxLines end
    cf.SetMaxLines = function(self, value) self.maxLines = value end
    cf.SetFadeDuration = function(self, value) self.fadeDuration = value end
    cf.SetFading = function(self, value) self.fading = value end
    cf.GetFading = function(self) return self.fading end
    cf.ResetAllFadeTimes = function(self) self.fadeResets = self.fadeResets + 1 end
    cf.AddMessage = function(self, msg, r, g, b, kind) self.messages[#self.messages + 1] = { msg, r, g, b, kind } end
    cf.GetNumMessages = function(self) return #self.messages end
    cf.GetMessageInfo = function(self, index) return unpack(self.messages[index]) end
    cf.RefreshLayout = noop
    cf.visibleLines = { cf:CreateFontString() }
    cf.ScrollToBottomButton = env.CreateFrame("Button", name .. "ScrollToBottomButton", cf)
    cf.ScrollToBottomButton:SetSize(20, 20)
    cf.ScrollBar = env.CreateFrame("Frame", nil, cf)
    cf.ScrollBar:SetScript("OnShow", function(self) self.blizzardRan = true end)

    local eb = env.CreateFrame("EditBox", name .. "EditBox", cf)
    eb.chatFrame, eb.chatType = cf, "SAY"
    eb.header = eb:CreateFontString()
    eb.Deactivate, eb.SetHistoryLines, eb.UpdateHeader = noop, noop, noop
    eb.SetAltArrowKeyMode = function(_, value) error("the chat boxes keep Blizzard's Alt+arrows: " .. tostring(value)) end
    eb.SetCursorPosition = function(self, value) self.cursor = value end
    eb.ClearHistory = function(self) self.historyCleared = (self.historyCleared or 0) + 1 end
    eb.AddHistoryLine = function(self, text) self.seeded = self.seeded or {}; self.seeded[#self.seeded + 1] = text end
    eb.GetChatType = function(self) return self.chatType end
    eb.SetChatType = function(self, value) self.chatType = value end
    eb.SetStickyType = function(self, value) self.stickyType = value end
    eb.SetChannelTarget = function(self, value) self.channel = value end
    eb.GetChannelTarget = function(self) return self.channel end
    eb.GetTellTarget = function(self) return self.tellTarget end
    cf.editBox = eb

    local tab = env.CreateFrame("Button", name .. "Tab", dock)
    tab:SetText(title)
    env.CHAT_FRAMES[#env.CHAT_FRAMES + 1] = name
    dock.DOCKED_CHAT_FRAMES[#dock.DOCKED_CHAT_FRAMES + 1] = cf
    return cf
end

local general, combat, trade = window(1, "General"), window(2, "Combat Log"), window(3, "Trade")
env.DEFAULT_CHAT_FRAME = general
dock.primary = general
env.FCFDock_SelectWindow(dock, general)
trade.channelList, trade.zoneChannelList, trade.messageTypeList = { "Trade" }, { 2 }, {}
general.messageTypeList = { "SAY", "GUILD" }
combat.messageTypeList = { "COMBAT_MISC_INFO" }

local visibility, wakes = "always", 0
local tokens = {}
local char = { sentHistory = { "/s Saved from last time" } }
local db = {
    enabled = true, showVolume = true, copyButton = true, tabChannel = true, opacity = 0.55, fadeLines = true,
    increaseLineHeight = true, editBoxStyle = "modern", editBoxPosition = "inside", hideCombatLog = false,
    chatFont = { face = "Test Chat", size = 16, flags = "NONE" },
    tabFont = { face = "Test Tabs", size = 12, flags = "OUTLINE" },
}
local ns = {
    L = setmetatable({}, { __index = function(_, key) return key end }),
    modules = {}, Dialogs = {},
    Conditions = { Set = function(text)
        local set = {}
        for token in text:gmatch("[^,]+") do set[token] = true end
        return set
    end },
    db = { profile = { chat = db }, global = {} },
    BORDER_COLOR = env.CreateColor(0.6, 0.5, 0.4, 1),
    IsGamepadUI = function() return ui.gamepad == true end,
    CharDB = function() return char end,
    PlayerGUID = function() return "Player-1" end,
    GetFontPath = function(face) return "Fonts/" .. face end,
    SetFont = function(widget, ...) widget:SetFont(...) end,
    ApplyShadow = noop,
    BorderEdgeSize = function(_, size) return size end,
    CopyStrata = function(widget, reference) widget:SetFrameStrata(reference:GetFrameStrata()) end,
    BronzeIcon = { Apply = function(icon, file) icon:SetTexture(file) end, Paint = noop },
    OwnGameTooltip = function(owner, anchor)
        env.GameTooltip.lines = nil
        env.GameTooltip:SetOwner(owner, anchor)
    end,
    ShowDialog = function(key, _, frame) ui.dialogRequest = { key, frame } end,
    SettingsPanel = {
        AttachScrollLine = function(scroll) scroll.attached = true end,
        Open = function(_, section) ui.openSection = section end,
    },
    FadeTime = function(v) return v end,
    Visibility = {
        GetShow = function() return visibility end,
        GetFadeDelay = function() return ui.fadeDelay or 2 end,
        GetMinAlpha = function() return 20 end,
        GetFadeIn = function() return 0.5 end,
        GetFadeOut = function() return 1 end,
        HasToken = function(_, _, key) return tokens[key] end,
        Wake = function() wakes = wakes + 1 end,
    },
}
env.GetDefaultLanguage = function() return "Common", 7 end
local instance = false
env.IsInInstance = function() return instance, instance and "party" or "none" end
function general.editBox:SetGameLanguage(language, id) self.language, self.languageID = language, id end
ui:load("Modules/Chat.lua", ns)
local chat = ns.Chat
chat:Init()
ui:flushTimers()
ui:flushTimers()
assert(listeners.PLAYER_LEAVING_WORLD == "SaveHistory" and listeners.PLAYER_ENTERING_WORLD == "UpdateInstanceBubbles")
assert(general.maxLines == 128 and trade.maxLines == 128 and combat.maxLines == 128, "Blizzard's history is never made anew (11-24)")
local skin, bar = general.FlareUI_Skin, general.FlareUI_TabBar
assert(skin and bar and #bar.buttons == 3 and bar.buttons[1].Text:GetText() == "General")
assert(bar.buttons[1].isSelected and not bar.buttons[2].isSelected)
assert(dock:GetAlpha() == 0 and select(4, dock:GetPoint()) == -10000)
assert(env.ChatFrame1Tab:IsShown() and env.ChatFrame1Tab:GetAlpha() == 0 and not env.ChatFrame1Tab:IsMouseEnabled())

local font, size, flags = general:GetFont()
assert(font == "Fonts/Test Chat" and size == 16 and flags == "")
general:SetFont("Fonts/Blizzard", 20, "")
assert(general:GetFont() == "Fonts/Test Chat", "a native font change keeps FlareUI's configured font")
assert(general:GetSpacing() == 6 and general.fading and general.timeVisible == 3 and general.fadeDuration == 3)
assert(not general.ScrollToBottomButton:IsShown())
general:RunScript("OnMouseWheel", 1)
assert(general:GetScrollOffset() == 3 and general.ScrollToBottomButton:IsShown())
ui.shift = true
general:RunScript("OnMouseWheel", -1)
ui.shift = false
assert(general:GetScrollOffset() == 0 and not general.ScrollToBottomButton:IsShown())
local resets = general.fadeResets
general.mouseOver = true
chat.lineWatcher:RunScript("OnUpdate", 0.3)
assert(not general.fading and general.fadeResets == resets + 1)
chat.lineWatcher:RunScript("OnUpdate", 0.3)
assert(general.fadeResets == resets + 1, "don't reset visible lines on every pointer poll")
general.mouseOver = false
chat.lineWatcher:RunScript("OnUpdate", 0.3)
assert(general.fading and general.fadeResets == resets + 2)

-- the tabs' secure click boxes follow the tab bar's layer: the Meter tab moves the
-- bar up, and a box left under it sent clicks to the FlareUI tab, whose switch waits out a fight
chat.SyncTabHits()
ui:flushTimers()
local hits = assert(bar.FlareUI_Hits and bar.FlareUI_Hits[1], "a click box over the first tab")
local over = { LOW = "MEDIUM", MEDIUM = "HIGH" }
assert(hits:GetFrameStrata() == over[bar:GetFrameStrata()] and hits:GetFrameLevel() == 0,
    "one layer up: a click on the chat raises its window over boxes on its own")
-- a tab under its box lets the mouse through, so the box gets the click whichever is on top
assert(bar.buttons[1]:IsMouseEnabled() == false)
do
    local secureHits = {}
    for i, hit in ipairs(bar.FlareUI_Hits) do secureHits[i] = hit:GetAttribute("type1") end
    hits:SetAttribute("type1", nil)
    ui:emit("PLAYER_REGEN_DISABLED")
    assert(hits:GetAttribute("type1") == "click", "put right as a fight starts (a drag had emptied it)")
    for i, hit in ipairs(bar.FlareUI_Hits) do hit:SetAttribute("type1", secureHits[i]) end
end
-- (#304) a whisper window whose name the game hides: Blizzard's close can't run from addon code, so the tab menu
-- greys it out and the tab's middle-click goes to Blizzard's own tab; a readable one closes as before
do
    local access, accessTable = env.canaccessvalue, env.canaccesstable
    local secretList = { hidden = true }
    env.canaccessvalue = function(v) return v ~= "SECRET" end
    env.canaccesstable = function(t) return t ~= secretList end
    local secretLabel = "Middle-Click the Tab to Close"
    env.CLOSE_CHAT_WHISPER_WINDOW = "Close Whisper Window"
    trade.isTemporary, trade.chatType, trade.poppedIn = true, "WHISPER", nil
    local closes = hooks.FCF_Close or 0
    local function Box()
        chat.SyncTabHits()
        ui:flushTimers()
        for _, hit in ipairs(bar.FlareUI_Hits) do
            if hit:IsShown() and hit.tab and hit.tab.chatFrame == trade then return hit end
        end
    end
    trade.isDocked = true

    for _, case in ipairs({ { "SECRET", nil }, { "ANA", secretList } }) do
        trade.chatTarget, trade.privateMessageList = case[1], case[2]
        assert(chat.WhisperHidden(trade))
        chat:OpenContextMenu(bar.buttons[1], trade)
        assert(menu[secretLabel] and not menu[secretLabel].enabled and not menu["Close Whisper Window"])
        chat.CloseWindow(trade)
        chat.CloseWindow(trade, true)
        assert(not trade.poppedIn and (hooks.FCF_Close or 0) == closes, "never half closed from addon code")
        local hit = assert(Box(), "a click box over the whisper tab")
        assert(hit:GetAttribute("type3") == "click" and hit:GetAttribute("clickbutton") == hit.tab.realTab)
    end
    -- the main window's own list hidden: the same
    trade.chatTarget, trade.privateMessageList = "ANA", { ana = true }
    env.DEFAULT_CHAT_FRAME = env.DEFAULT_CHAT_FRAME or general
    env.DEFAULT_CHAT_FRAME.excludePrivateMessageList = secretList
    assert(chat.WhisperHidden(trade))
    env.DEFAULT_CHAT_FRAME.excludePrivateMessageList = nil

    assert(not chat.WhisperHidden(trade) and not chat.WhisperHidden(general) and not chat.WhisperHidden(nil))
    -- (#331) a readable name too: Blizzard's own tab click closes it, never FlareUI's code (FCF_Close from addon
    -- code tainted the reused whisper window)
    local box = Box()
    assert(box:GetAttribute("type3") == "click", "a readable name: Blizzard's own middle-click")
    local before = hooks.FCF_Close or 0
    box:RunScript("PostClick", "MiddleButton")
    assert((hooks.FCF_Close or 0) == before and not trade.poppedIn, "no second close from addon code")
    chat:OpenContextMenu(bar.buttons[1], trade)
    assert(menu[secretLabel] and not menu[secretLabel].enabled and not menu["Close Whisper Window"],
        "the menu points to the middle-click")
    trade.isTemporary, trade.chatType, trade.chatTarget, trade.privateMessageList, trade.poppedIn = nil, nil, nil, nil, nil
    env.canaccessvalue, env.canaccesstable = access, accessTable
end
-- a tab bar whose place the game hides: the boxes go, nothing errors, and they come back with it
do
    local access, left, width = env.canaccessvalue, bar.GetLeft, bar.GetWidth
    env.canaccessvalue = function(v) return v ~= "SECRET" end
    bar.GetLeft, bar.GetWidth = function() return "SECRET" end, function() return "SECRET" end
    bar.GetRight = bar.GetLeft
    chat:UpdateCustomTabs(general, db)
    chat.SyncTabHits()
    ui:flushTimers()
    assert(not hits:IsShown(), "no box where the place can't be read")
    bar.GetRight = nil
    bar.GetLeft, bar.GetWidth, env.canaccessvalue = left, width, access
    chat.SyncTabHits()
    ui:flushTimers()
    assert(hits:IsShown())
end
-- a line under the pointer doesn't start fading again on a refresh
general.FlareUI_LinesHeld = true
chat.LineFadeOn(general, ns.db.profile.chat)
assert(not general.fading)
general.FlareUI_LinesHeld = nil
chat.LineFadeOn(general, ns.db.profile.chat)
assert(general.fading)
-- the line under the tabs goes with the frame: Border None and Background Opacity 0%
do
    local db = ns.db.profile.chat
    local style, border, opacity = db.frameStyle, db.borderTexture, db.opacity
    db.frameStyle, db.borderTexture, db.opacity = "modern", "None", 0
    assert(chat.NoFrame(db))
    chat.ApplyFrameStyleArt(skin, db)
    local line = skin.Separator
    assert(not line or not line:IsShown() or not ns.ObjectiveTracker)
    db.opacity = 0.5
    assert(not chat.NoFrame(db), "a background left: the line stays")
    db.borderTexture, db.opacity = "FlareUI Thin", 0
    assert(not chat.NoFrame(db), "a border left: the line stays")
    db.frameStyle, db.borderTexture = "flareui", "None"
    assert(not chat.NoFrame(db) and not chat.NoFrame(nil))
    db.frameStyle, db.borderTexture, db.opacity = style, border, opacity
    chat.ApplyFrameStyleArt(skin, db)
end
-- typing: a hidden answer falls back on Blizzard's active box
do
    local access, util = env.canaccessvalue, env.ChatFrameUtil
    local box = { HasFocus = function() return "secret" end }
    env.canaccessvalue = function(value) return value ~= "secret" end
    env.ChatFrameUtil = { GetActiveWindow = function() return box end }
    assert(chat.BoxFocused(box) and not chat.BoxFocused(nil))
    env.ChatFrameUtil = { GetActiveWindow = function() end }
    assert(not chat.BoxFocused(box))
    box.HasFocus = function() return true end
    assert(chat.BoxFocused(box))
    env.canaccessvalue, env.ChatFrameUtil = access, util
end
-- the idle box after a send in a raid: a hidden focus answer is never tested raw (howardapplebaum 12-14:
-- the error broke sending), it goes through BoxFocused and the idle box still holds its window's lines up
do
    local access, util, has, cvar = env.canaccessvalue, env.ChatFrameUtil, general.editBox.HasFocus, env.C_CVar.GetCVar
    local eb = general.editBox
    eb.chatFrame = eb.chatFrame or general
    eb.FlareUI_PushedFrame = nil
    env.canaccessvalue = function(value) return value ~= "secret" end
    env.ChatFrameUtil = { GetActiveWindow = function() end }
    eb.HasFocus = function() return "secret" end
    env.C_CVar.GetCVar = function(name) if name == "chatStyle" then return "im" end return cvar(name) end
    chat.IdlePush(eb, { editBoxPosition = "inside" })
    assert(eb.FlareUI_PushedFrame == eb.chatFrame, "a hidden focus answer: the idle box still holds the lines up")
    chat.IdlePush(eb, { editBoxPosition = "below" })
    env.canaccessvalue, env.ChatFrameUtil, eb.HasFocus, env.C_CVar.GetCVar = access, util, has, cvar
end
-- typing, from the frame with the keyboard: no window is asked unless something has it
do
    local focus, util, has = env.GetCurrentKeyBoardFocus, env.ChatFrameUtil, general.editBox.HasFocus
    local asked, now, active = 0, nil, nil
    env.GetCurrentKeyBoardFocus = function() return now end
    env.ChatFrameUtil = { GetActiveWindow = function() return active end }
    general.editBox.HasFocus = function() asked = asked + 1 return now == general.editBox end
    assert(not chat.Typing() and asked == 0, "nothing has the keyboard")
    now = general.editBox
    assert(chat.Typing() and asked == 1)
    now = {}
    assert(not chat.Typing(), "another addon's box")
    now, active = nil, { HasFocus = function() return true end }
    assert(chat.Typing(), "Blizzard's active box, when the keyboard's frame is hidden")
    env.GetCurrentKeyBoardFocus, active = nil, nil
    assert(not chat.Typing(), "a client without it asks every window")
    env.GetCurrentKeyBoardFocus, env.ChatFrameUtil, general.editBox.HasFocus = focus, util, has
end
-- a whisper wakes the chat for a tab that isn't on screen too; other lines only for a shown window
do
    local woken = {}
    local show = chat.ShowChatFrame
    chat.ShowChatFrame = function(_, frame) woken[#woken + 1] = frame end
    local registered, visible = general.IsEventRegistered, general.IsVisible
    general.IsEventRegistered = function(_, event) return event:find("CHAT_MSG") ~= nil end
    general.IsVisible = function() return false end
    local docked = general.isDocked
    general.isDocked = true
    chat.WakeForLine(ns.db.profile.chat, "CHAT_MSG_BN_WHISPER")
    assert(#woken == 1 and woken[1] == general)
    chat.WakeForLine(ns.db.profile.chat, "CHAT_MSG_SAY")
    assert(#woken == 1)
    general.isDocked = docked
    general.IsEventRegistered, general.IsVisible, chat.ShowChatFrame = registered, visible, show
end
env.DamageMeter = env.DamageMeter or {}
local oldStrata = env.DamageMeter.FlareUI_ChatStrata
env.DamageMeter.FlareUI_ChatStrata = "HIGH"
chat.ApplyHeaderStrata()
ui:flushTimers()
assert(bar:GetFrameStrata() == "HIGH" and hits:GetFrameStrata() == "DIALOG", "the box follows the bar up: " .. tostring(hits:GetFrameStrata()))
env.DamageMeter.FlareUI_ChatStrata = oldStrata
chat.ApplyHeaderStrata()
ui:flushTimers()

env.FCFDock_SelectWindow(dock, trade)
assert(general.editBox.chatType == "CHANNEL" and general.editBox.channel == 2, "classic uses the shared edit box")
trade.channelList = {}
trade.messageTypeList = { "GUILD", "OFFICER" }
cv.chatStyle = "im"
env.FCFDock_SelectWindow(dock, trade)
assert(trade.editBox.chatType == "GUILD" and trade.editBox.stickyType == "GUILD")
trade.messageTypeList = { "PARTY", "PARTY_LEADER", "INSTANCE_CHAT" }
assert(chat.TabChatTarget(trade) == "PARTY")
trade.messageTypeList = { "RAID", "RAID_LEADER" }
assert(chat.TabChatTarget(trade) == "SAY", "out-of-group raid tab falls back to Say")
assert(chat.TabChatTarget(general) == nil, "mixed tabs keep the selected chat target")

-- Alt+Up is Blizzard's own history: FlareUI never empties it or puts text in the box (refused in
-- chat lockdown); it saves the lines Blizzard adds (with Blizzard's own prefix) and puts them back at setup
local eb = trade.editBox
assert(eb.seeded and eb.seeded[1] == "/s Saved from last time", "saved lines go back into Blizzard's list")
eb:AddHistoryLine("/w Aria Ready?")
assert(char.sentHistory[#char.sentHistory] == "/w Aria Ready?")
eb:AddHistoryLine("/2 Trade offer")
eb:AddHistoryLine("/2 Trade offer")
assert(char.sentHistory[#char.sentHistory] == "/2 Trade offer" and char.sentHistory[#char.sentHistory - 1] == "/w Aria Ready?",
    "the same line twice is kept once")
local count = #char.sentHistory
eb:AddHistoryLine("/cast Frostbolt")
assert(#char.sentHistory == count, "secure commands aren't saved: put back by addon code they would not run")
eb:SetText("unsent draft")
ui.alt = true
eb:RunScript("OnKeyDown", "UP")
assert(eb:GetText() == "unsent draft", "FlareUI no longer handles Alt+Up itself")
ui.alt = nil
ui:flushTimers()
assert(not eb.historyCleared, "Blizzard's own list is never emptied")
env.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusGained", eb)
assert(select(5, trade.visibleLines[1]:GetPoint()) == 32)
env.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusLost", eb)
-- IM Inside: the idle box stays over its window, so the lines stay up over it
assert(select(5, trade.visibleLines[1]:GetPoint()) == 32, "IM Inside: the lines stay up after typing")
-- the box's offset comes back secret: no error, FlareUI's own inside spot is used
do
    local access, getPoint = env.canaccessvalue, eb.GetPoint
    env.canaccessvalue = function(v) return v ~= "SECRET" end
    eb.GetPoint = function() return "TOPLEFT", trade, "BOTTOMLEFT", -2, "SECRET" end
    env.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusGained", eb)
    assert(select(5, trade.visibleLines[1]:GetPoint()) == 32, "the inside spot (30) plus the gap")
    env.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusLost", eb)
    env.canaccessvalue, eb.GetPoint = access, getPoint
end
-- the idle IM box: Blizzard's faint clickable box wherever it sits; Inside, its window's lines
-- stay up over it, so no link is under it (the hidden box still took the clicks)
chat.IdleIMBox(eb, db)
assert(eb:GetAlpha() == chat.IM_IDLE_ALPHA and eb:GetFrameStrata() == "LOW", "Inside: Blizzard's idle box, in sight")
-- it follows the chat's fade: full while the window is up, gone at Faded Opacity
do
    local fades, vis, target = chat.Fades, ns.Visibility, trade.FlareUI_TargetAlpha
    chat.Fades = function() return true end
    ns.Visibility = { GetMinAlpha = function() return 20 end }
    trade.FlareUI_TargetAlpha = 1
    assert(chat.IdleAlpha(eb, db) == chat.IM_IDLE_ALPHA, "window up: Blizzard's idle look")
    trade.FlareUI_TargetAlpha = 0.6
    assert(math.abs(chat.IdleAlpha(eb, db) - chat.IM_IDLE_ALPHA / 2) < 1e-9, "half way down: half as strong")
    trade.FlareUI_TargetAlpha = 0.2
    assert(chat.IdleAlpha(eb, db) == 0, "resting at Faded Opacity: gone")
    chat.Fades, ns.Visibility, trade.FlareUI_TargetAlpha = fades, vis, target
end
assert(select(5, trade.visibleLines[1]:GetPoint()) == 32 and eb.FlareUI_PushedFrame == trade, "Inside: the lines over it")
-- the scroll-to-bottom arrow goes up with the lines, above the box: under it, it could not be clicked
assert(select(5, trade.ScrollToBottomButton:GetPoint()) == 35, "the arrow over the box")
db.editBoxPosition = "below"
chat.IdleIMBox(eb, db)
assert(eb:GetAlpha() == chat.IM_IDLE_ALPHA and eb:GetFrameStrata() == "LOW", "Below: Blizzard's idle box")
assert(select(5, trade.visibleLines[1]:GetPoint()) == 0 and not eb.FlareUI_PushedFrame, "Below: the lines come down")
assert(select(5, trade.ScrollToBottomButton:GetPoint()) == 3, "Below: the arrow back in the corner")
db.editBoxPosition = "inside"
chat.IdleIMBox(eb, db)
cv.chatStyle = "classic"
chat.IdleIMBox(eb, db)
assert(select(5, trade.visibleLines[1]:GetPoint()) == 0, "Classic Style: no box at rest, the lines come down")
cv.chatStyle = "im"
db.editBoxPosition = "below"
chat.IdleIMBox(eb, db)
eb:SetAlpha(1)
eb:Deactivate()
assert(eb:GetAlpha() == chat.IM_IDLE_ALPHA, "the Deactivate hook reads the position too")
eb.isGM = true
eb:SetAlpha(1)
chat.IdleIMBox(eb, db)
assert(eb:GetAlpha() == 1, "a GM whisper box is Blizzard's")
eb.isGM = nil
-- the Modern backdrop hugs its line: EDIT_BG_IN px inside Blizzard's box at top and bottom, and the
-- box moves so that edge stays EDIT_BOX_GAP (1 px) from the window; Blizzard art keeps 2 px outside
chat:StyleEditBox(trade, db)
local _, _, _, bgX, bgY = eb.FlareUI_Backdrop:GetPoint(1)
assert(bgX == -2 and bgY == -chat.EDIT_BG_IN, "Modern backdrop: " .. tostring(bgY))
assert(select(5, eb:GetPoint(1)) == -1 + chat.EDIT_BG_IN, "Below: the visible edge 1 px under the window")
db.editBoxStyle = "flareui"
chat:StyleEditBox(trade, db)
assert(select(5, eb:GetPoint(1)) == -3, "Blizzard art: as before")
db.editBoxStyle = "modern"
chat:StyleEditBox(trade, db)
-- Arrow Keys for History: on, Up / Down alone recall; off puts Blizzard's Alt mode back only after FlareUI
-- changed it (off from the start never touches it: the box above errors on any call)
do
    local guard, modes = eb.SetAltArrowKeyMode, {}
    eb.SetAltArrowKeyMode = function(_, value) modes[#modes + 1] = value end
    db.arrowHistory = true
    chat:StyleEditBox(trade, db)
    assert(modes[1] == false, "on: the arrows alone go through the history")
    -- (7.2.5 did nothing: the box is ignoreArrows) FlareUI's own key hook recalls the saved lines
    local ctrl, lockdown = env.IsControlKeyDown, env.C_ChatInfo
    env.IsControlKeyDown = function() return false end
    local list = char.sentHistory
    local newest, older = list[#list], list[#list - 1]
    eb:SetText("half typed")
    eb:RunScript("OnKeyDown", "UP")
    assert(eb:GetText() == newest and eb.cursor == #newest, "Up: the newest sent line")
    eb:RunScript("OnKeyDown", "UP")
    assert(eb:GetText() == older, "Up again: the one before")
    eb:RunScript("OnKeyDown", "LEFT")
    assert(eb:GetText() == older, "other keys left alone")
    eb:RunScript("OnKeyDown", "DOWN"); eb:RunScript("OnKeyDown", "DOWN")
    assert(eb:GetText() == "half typed", "Down past the newest: the draft back")
    eb:RunScript("OnKeyDown", "DOWN")
    assert(eb:GetText() == "half typed")
    env.C_ChatInfo = { InChatMessagingLockdown = function() return true end }
    eb:RunScript("OnKeyDown", "UP")
    assert(eb:GetText() == "half typed", "chat lockdown: the game refuses addon text, so nothing")
    env.C_ChatInfo = lockdown
    eb:RunScript("OnKeyDown", "UP")
    eb:AddHistoryLine("/s A new line")
    assert(not eb.FlareUI_HistoryPos, "a line sent starts the recall again")
    chat:StyleEditBox(trade, db)   -- (hooked once)
    db.arrowHistory = false
    chat:StyleEditBox(trade, db)
    assert(modes[3] == true, "off again: Blizzard's Alt+arrows come back")
    chat:StyleEditBox(trade, db)
    assert(#modes == 3, "off: left alone")
    eb:SetText("x")
    eb:RunScript("OnKeyDown", "UP")
    assert(eb:GetText() == "x", "off: the hook stays quiet")
    env.IsControlKeyDown = ctrl
    eb.SetAltArrowKeyMode, db.arrowHistory = guard, nil
end
db.editBoxPosition = "inside"

cv.chatStyle = "classic"
db.fadeLines, db.increaseLineHeight, db.editBoxPosition, db.hideCombatLog = false, false, "above", true
local logScript = function() end
combat:SetScript("OnEvent", logScript)
local spellchecks = 0
env.Misspelled = { UpdateVisualHighlights = function(_, box) if box == eb then spellchecks = spellchecks + 1 end end }
chat:RefreshAll()
chat.ApplyLineFade()

ui:flushTimers()
assert(not general.fading and not chat.lineWatcher:IsShown() and general:GetSpacing() == 4)
assert(eb:GetPoint() == "BOTTOMLEFT" and spellchecks > 0)
assert(combat:GetScript("OnEvent") == logScript, "Hide Combat Log: its events off, Blizzard's script kept (Audit 12-18 C4)")
general.ScrollBar.blizzardRan = nil
general.ScrollBar:Show()
assert(not general.ScrollBar:IsShown() and general.ScrollBar.blizzardRan, "the scroll bar hides again, Blizzard's OnShow kept (C3)")
assert(not bar.buttons[3]:IsShown() and bar.buttons[2].Text:GetText() == "Trade")
local _, _, _, opacity = skin:GetBackdropColor()
assert(opacity == 0.55)

local volume = general.FlareUI_VolumeBtn
volume:RunScript("OnEnter")
assert(env.GameTooltip.lines[1] == "50%")
volume:RunScript("OnMouseWheel", 2)
assert(tonumber(cv.Sound_MasterVolume) == 0.6 and env.GameTooltip.lines[1] == "60%")
volume:Click()
assert(cv.Sound_MasterVolume == "0" and volume.FlareUI_Icon:GetTexture():find("Mute", 1, true))
volume:Click()
assert(tonumber(cv.Sound_MasterVolume) == 0.6)
-- muted on one window's button, brought back on another's: the volume it had, never full
do
    volume:Click()
    assert(combat.FlareUI_VolumeBtn):Click()
    assert(tonumber(cv.Sound_MasterVolume) == 0.6, "another window's button brings the same volume back")
end
-- right-click: the five volumes, from the chat's button (the Data Bar's opens the same)
do
    cv.Sound_MusicVolume, cv.Sound_SFXVolume, cv.Sound_AmbienceVolume, cv.Sound_DialogVolume = "0.55", "1", "0.3", "0"
    cv.Sound_EnableMusic = "0"
    assert(#env.GameTooltip.lines == 2, "the tooltip: the volume, and what the clicks do")
    local master = cv.Sound_MasterVolume
    local devices, restarts = { "System Default", "Speakers" }, 0
    cv.Sound_OutputDriverIndex = "0"
    env.Sound_GameSystem_GetNumOutputDrivers = function() return #devices end
    env.Sound_GameSystem_GetOutputDriverNameByIndex = function(index) return devices[index + 1] end
    env.Sound_GameSystem_RestartSoundSystem = function() restarts = restarts + 1 end
    volume:RunScript("OnClick", "RightButton")
    local panel = assert(env.FlareUI_VolumePanel)
    assert(panel:IsShown() and #panel.rows == 5 and cv.Sound_MasterVolume == master, "opens, mutes nothing")
    assert(not env.GameTooltip:IsShown(), "the tooltip makes way")
    local rows = panel.rows
    assert(rows[1].slider:GetValue() == 60 and rows[2].slider:GetValue() == 55 and rows[5].slider:GetValue() == 0)
    assert(rows[1].value:GetText() == "60%" and rows[2].value:GetText() == "Off", "a sound switched off says so")
    assert(cv.Sound_EnableMusic == "0" and cv.Sound_MusicVolume == "0.55", "opening changes nothing")
    rows[3].slider:SetValue(41)
    assert(tonumber(cv.Sound_SFXVolume) == 0.41 and rows[3].value:GetText() == "41%", "one step is 1%")
    rows[2].slider:SetValue(56)
    assert(cv.Sound_EnableMusic == "1" and tonumber(cv.Sound_MusicVolume) == 0.56 and rows[2].value:GetText() == "56%", "raised: on again")
    rows[4]:RunScript("OnMouseWheel", 1)
    assert(tonumber(cv.Sound_AmbienceVolume) == 0.35)
    rows[5]:RunScript("OnMouseWheel", -1)
    assert(tonumber(cv.Sound_DialogVolume) == 0, "stops at the ends")
    -- changed elsewhere (the button's wheel, the game's options): it follows
    env.C_CVar.SetCVar("Sound_MasterVolume", 0.25)
    assert(rows[1].slider:GetValue() == 25)
    env.C_CVar.SetCVar("Sound_MasterVolume", master)
    -- the sound's device: the game's list as it is now, a pick restarts the sound, the same one again does nothing
    local menu = panel.output.menu
    local function Devices()
        local radios = {}
        menu.menuBuilder(menu, { CreateRadio = function(_, text, isOn, pick) radios[#radios + 1] = { text = text, isOn = isOn, pick = pick } end })
        return radios
    end
    devices[3] = "Headset"
    local radios = Devices()
    assert(#radios == 3 and radios[1].text == "System Default" and radios[3].text == "Headset")
    assert(radios[1].isOn() and not radios[3].isOn())
    radios[3].pick()
    assert(tonumber(cv.Sound_OutputDriverIndex) == 2 and restarts == 1 and radios[3].isOn())
    radios[3].pick()
    assert(restarts == 1, "already on it")
    -- its open list reaches past the panel: a click there isn't one outside
    menu.menu = env.CreateFrame("Frame")
    menu.menu.mouseOver = true
    panel:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(panel:IsShown())
    menu.menu = nil
    -- a click on it or on its button leaves it; anywhere else closes it
    panel.mouseOver = true
    panel:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    panel.mouseOver, volume.mouseOver = nil, true
    panel:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "RightButton")
    assert(panel:IsShown())
    volume:RunScript("OnClick", "RightButton")
    assert(not panel:IsShown(), "a second right-click closes it")
    volume:RunScript("OnClick", "RightButton")
    volume.mouseOver = nil
    panel:RunScript("OnEvent", "GLOBAL_MOUSE_DOWN", "LeftButton")
    assert(not panel:IsShown())
    local pad = ns.IsGamepadUI
    ns.IsGamepadUI = function() return true end
    volume:RunScript("OnClick", "RightButton")
    assert(not panel:IsShown(), "not in the Gamepad UI")
    ns.IsGamepadUI = pad
end
volume:RunScript("OnLeave")
assert(not env.GameTooltip:IsShown())

local sample = chat.CreateSample(env.UIParent, "chat")
assert(not chat.CreateSample(env.UIParent, "other"))
local width, height = chat.DrawSample(sample)
assert(width == 270 and height > chat.sampleLook.TEXT_HEIGHT and sample.Copy:IsShown())
assert(sample.Window.TabStrip.ftTabs[2].Text:GetText() == "Trade")
assert(sample.Edit:GetPoint() == "BOTTOMLEFT")
db.copyButton, db.editBoxPosition = false, "below"
chat.DrawSample(sample)
assert(not sample.Copy:IsShown() and sample.Edit:GetPoint() == "TOPLEFT")
-- a hovered settings row previews before it's picked, on a copy: the saved table stays as it is
ns.SettingsPreview = { activeSpec = { key = "ch.copyButton", path = "chat.copyButton", value = true } }
chat.DrawSample(sample)
assert(sample.Copy:IsShown() and db.copyButton == false, "hovered Copy Icon in Each Window: the icon, nothing saved")
local names = chat.SampleDb(db, { key = "ch.names", value = "npc,level" })
assert(names ~= db and names.formatNPC == true and names.showLevel == true and names.formatPlayer == false)
assert(chat.SampleDb(db, { key = "ch.channelNames", value = "number" }).shortChannels == true)
assert(chat.SampleDb(db, { key = "ch.unreadGlow", value = "guild" }) == db, "no saved key to swap: the saved table")
ns.SettingsPreview = nil
chat.DrawSample(sample)
assert(not sample.Copy:IsShown())
chat.ShowCopyText("https://example.com")
assert(env.FlareUI_CopyLink.box:GetText() == "https://example.com" and env.FlareUI_CopyLink.box:HasFocus())
env.FlareUI_CopyLink.box:RunScript("OnEscapePressed")
assert(not env.FlareUI_CopyLink:IsShown())
general:AddMessage("|cffaabbccHello |Hitem:2589|h[Linen Cloth]|h|r", 1, 1, 1, 1)
chat:ShowCopyChat(general)
local copy = env.FlareUI_CopyChat
assert(copy.box:GetText() == "Hello [Linen Cloth]" and copy.scroll.attached)
copy.box:RunScript("OnTextChanged", true)
assert(copy.box:GetText() == "Hello [Linen Cloth]")
copy.box:RunScript("OnEscapePressed")
assert(not copy:IsShown() and not copy.box:HasFocus())
-- Header Buttons > Copy Chat: off until ticked, takes a slot of its own, and copies the window whose header it is on
do
    chat:StyleHeaderButtons()
    assert(not env.FlareUI_ChatCopyHeader, "off: never made")
    db.copyHeader = true
    chat:StyleHeaderButtons()
    local btn = assert(env.FlareUI_ChatCopyHeader)
    assert(btn:IsShown() and btn.FlareUI_Icon:GetTexture():find("ChatCopy", 1, true))
    local owner
    for _, cf in ipairs({ general, combat, trade }) do
        if cf.FlareUI_Skin == btn:GetParent() then owner = cf end
    end
    assert(owner, "on a window's header")
    local real, asked = chat.ShowCopyChat, nil
    chat.ShowCopyChat = function(_, cf) asked = cf end
    btn:Click()
    chat.ShowCopyChat = real
    assert(asked == owner)
    chat.DrawSample(sample)
    assert(sample.Window.Buttons.copy:IsShown() and not sample.Copy:IsShown(), "apart from the note icon's switch")
    db.copyHeader = false
    chat:StyleHeaderButtons()
    chat.DrawSample(sample)
    assert(not btn:IsShown() and not sample.Window.Buttons.copy:IsShown())
end

-- Real message hooks light hidden tabs, and context menus update the same settings as the dock.
db.copyButton = true
env.FCFDock_SelectWindow(dock, general)
env.FCFDock_UpdateTabs()
ui:flushTimers()
trade:AddMessage("Party line", 0.6, 0.7, 1, 2, nil, nil, "CHAT_MSG_PARTY")
ui:flushTimers()
assert(chat.unread[trade] and bar.buttons[2].FlareUI_UnreadGlow:IsShown())
-- (Audit 12-18 C1) the Combat Log out of sight: its lines skip the chat's message work
do
    local wasHide = db.hideCombatLog
    db.hideCombatLog = false
    local btn = assert(combat.ScrollToBottomButton, "the Combat Log has its scroll button")
    combat:Hide()
    btn:Show()
    combat:AddMessage("You hit a dummy for 10.", 1, 1, 1, 0)
    assert(btn:IsShown(), "a hidden Combat Log's line does no work")
    combat:Show()
    combat:AddMessage("You hit a dummy for 10.", 1, 1, 1, 0)
    assert(not btn:IsShown(), "in sight, as before")
    combat:Hide()
    db.hideCombatLog = wasHide
end
-- (vex 12-12) a glowing tab scrolled out of the bar's view: an arrow at that end, with the same glow; a click
-- scrolls to it and the arrow goes
do
    local width = bar:GetWidth()
    bar:SetWidth(bar.buttons[1].ftWidth)
    chat.UpdateTabArrows(bar)
    local right = assert(bar.FlareUI_ArrowRight, "an arrow for the hidden tab")
    assert(right:IsShown() and right.FlareUI_UnreadGlow:IsShown() and right.Text:GetText() == chat.ARROW_TEXT.right)
    assert(not (bar.FlareUI_ArrowLeft and bar.FlareUI_ArrowLeft:IsShown()), "nothing hidden to the left")
    right:Click()
    assert(bar:GetHorizontalScroll() > 0 and not right:IsShown(), "scrolled to it: no arrow")
    chat:SetTabScroll(0)
    bar:SetWidth(width)
    chat.UpdateTabArrows(bar)
    assert(not right:IsShown(), "room for every tab: no arrow")
end
bar.buttons[2]:Click("RightButton")
assert(menu["Mute Tab"] and menu["Pop Out"] and menu["New Window"].enabled)
menu["Mute Tab"].action()
ui:flushTimers()
assert(chat.TabMuted(trade, db) and not bar.buttons[2].FlareUI_UnreadGlow:IsShown())
bar.buttons[2]:Click("RightButton")
menu["Unmute Tab"].action()
menu["Rename"].action()
assert(ui.dialogRequest[1] == "FLAREUI_RENAME_CHAT" and ui.dialogRequest[2] == trade)
local rename = ns.Dialogs.FLAREUI_RENAME_CHAT
rename.OnAccept(trade, "Market")
assert(rename.editText(trade) == "Market")
menu["Chat Settings"].action()
assert(ui.openSection == "ch")
menu["Filter Settings"].action()
assert(env.CURRENT_CHAT_FRAME_ID == trade:GetID() and env.ChatConfigFrame:IsShown())
menu["Disable Interaction"].action()
assert(trade.isUninteractable)
assert(not menu["Edit Mode"], "(kylie 12-18) no Edit Mode entry: opened from a menu it runs as FlareUI's")

menu["Pop Out"].action()
assert(not trade.isDocked and trade.FlareUI_Skin:IsMouseEnabled())
trade.FlareUI_Skin:RunScript("OnDragStart")
assert(trade.FlareUI_Moving)
trade.FlareUI_Skin:RunScript("OnDragStop")
assert(not trade.FlareUI_Moving and trade.savedPosition[1] == "BOTTOMLEFT")
chat:OpenContextMenu(bar.buttons[1], trade)
menu["Lock"].action()
assert(trade.isLocked)
menu["Dock"].action()
assert(trade.isDocked and not trade.FlareUI_Skin:IsMouseEnabled())
menu["Close"].action()
assert(trade.poppedIn)
ui:flushTimers()
-- in a fight with the chat protected, a close waits for the fight's end: hidden from
-- addon code it would stay drawn over the main chat
do
    trade.poppedIn = nil
    local Frame = getmetatable(env.UIParent)
    local isProtected = Frame.IsProtected
    Frame.IsProtected = function(self) return self == trade end
    ui.combat = true
    chat:OpenContextMenu(bar.buttons[1], trade)
    menu["Close"].action()
    assert(not trade.poppedIn, "nothing closes in the fight")
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(trade.poppedIn, "closed after it")
    -- a whisper window Blizzard gave to someone else in the meantime stays open
    trade.poppedIn, trade.chatTarget = nil, "Ana"
    ui.combat = true
    local closes = hooks.FCF_Close
    chat.CloseWindow(trade, true)
    trade.chatTarget = "Bo"
    ui.combat = false
    ui:emit("PLAYER_REGEN_ENABLED")
    assert(not trade.poppedIn and hooks.FCF_Close == closes, "a reused window stays")
    trade.chatTarget = nil
    Frame.IsProtected = isProtected
end

-- in a fight with the chat protected, the tab menu's New Window, Pop Out and Dock are greyed out and do
-- nothing: each shows or hides chat windows through Blizzard's dock, which addon code can't do then
do
    local Frame = getmetatable(env.UIParent)
    local isProtected = Frame.IsProtected
    Frame.IsProtected = function(self) return self == general end
    ui.combat = true
    assert(trade.isDocked)
    chat:OpenContextMenu(bar.buttons[1], trade)
    assert(not menu["New Window"].enabled and not menu["Pop Out"].enabled, "greyed out in the fight")
    local opened = hooks.FCF_OpenNewWindow
    menu["New Window"].action()
    menu["Pop Out"].action()
    assert(hooks.FCF_OpenNewWindow == opened and trade.isDocked, "nothing runs in the fight")
    ui.combat = false
    chat:OpenContextMenu(bar.buttons[1], trade)
    assert(menu["New Window"].enabled and menu["Pop Out"].enabled, "back after it")
    Frame.IsProtected = isProtected
end

-- Meter mode temporarily hides docked chat lines and the copy button, then restores them.
general.FontStringContainer = env.CreateFrame("Frame", nil, general)
-- (bron 12-19) a hover answer hidden from addons reads as "not over", never an error that stops the fade
do
    local SECRET = setmetatable({}, { __eq = function() error("compared a secret") end })
    local wasAccess = env.canaccessvalue
    env.canaccessvalue = function(v) return not rawequal(v, SECRET) end
    local frame = env.CreateFrame("Frame")
    frame.IsMouseOver = function() return SECRET end
    assert(chat.Over(frame) == false, "a hidden answer: not over")
    frame.IsMouseOver = function() return true end
    assert(chat.Over(frame) == true)
    env.canaccessvalue = wasAccess
end
-- (#332) a backdrop's border sums wait while the edit box's size is hidden from addons
do
    local SECRET = {}
    local wasSecret = env.issecretvalue
    env.issecretvalue = function(v) return v == SECRET end
    local frame, sums, width = env.CreateFrame("Frame"), 0, SECRET
    frame.SetupTextureCoordinates = function() sums = sums + 1 end
    frame.GetWidth = function() return width end
    frame.GetEffectiveScale = function() return 1 end
    chat.GuardBackdrop(frame)
    frame:SetupTextureCoordinates()
    assert(sums == 0, "a hidden width: no border sums")
    width = 200
    frame:SetupTextureCoordinates()
    assert(sums == 1, "a readable width: the border is laid out")
    env.issecretvalue = wasSecret
end
-- the bottom line's g, y and p keep their tails: the text clip area reaches below the window (pro100tom 12-19)
chat.RoomForDescenders(general)
local point, to, _, x, y = general.FontStringContainer:GetPoint(2)
assert(point == "BOTTOMRIGHT" and to == general and x == 0 and y == -chat.DESCENDER_ROOM and chat.DESCENDER_ROOM > 0)
ns.DamageMeter = {
    ChatTabAvailable = function() return true end,
    ChatTabIgnoresFade = function() return false end,
    SetChatTabAlpha = function(self, alpha) self.alpha = alpha end,
    SetChatTab = function(self, enabled)
        self.chatTabActive, self.chatTabApplied = enabled, enabled
        chat:RefreshMeterTab()
    end,
}
chat:RefreshMeterTab()
db.copyHeader = true
chat:StyleHeaderButtons()
assert(env.FlareUI_ChatCopyHeader:IsShown())
assert(bar.meterButton:IsShown() and bar.meterButton.Text:GetText() == "Meter")
bar.meterButton:Click()
assert(chat:MeterTabActive() and general.FontStringContainer:GetAlpha() == 0 and not general.FlareUI_CopyButton:IsShown())
assert(not env.FlareUI_ChatCopyHeader:IsShown(), "the header's copy button goes too: the chat it would copy is hidden")
general:AddMessage("Hidden under meter", 1, 0.7, 0.8, 2, nil, nil, "CHAT_MSG_PARTY")
ui:flushTimers()
assert(bar.buttons[1].isUnread and bar.buttons[1].FlareUI_UnreadGlow:IsShown())
chat:StyleChatFrame(general, db)
assert(general.ScrollToBottomButton:GetAlpha() == 0, "styled again under the meter: the scroll arrow stays hidden")
chat:SelectMeterTab(false)
assert(general.FontStringContainer:GetAlpha() == 1 and general.FlareUI_CopyButton:IsShown())
assert(env.FlareUI_ChatCopyHeader:IsShown(), "and comes back with the chat")
db.copyHeader = false
chat:StyleHeaderButtons()
-- Keep Messages Shown: the lines ignore the window's fade; off again, they follow it
function Widget:SetIgnoreParentAlpha(value) self.ignoreParentAlpha = value end
db.keepMessages = true
chat.ApplyLineFade()
assert(general.FontStringContainer.ignoreParentAlpha == true, "the messages keep their alpha")
db.keepMessages = nil
chat.ApplyLineFade()
assert(general.FontStringContainer.ignoreParentAlpha == false, "off: they fade with the frame")
assert(not bar.buttons[1].FlareUI_UnreadGlow:IsShown())
ns.DamageMeter = nil

-- The tab order comes back at login as it was left: the game docks the windows by ID, each at its saved place, and
-- saves again after each one
do
    local kept = dock.DOCKED_CHAT_FRAMES
    local function Fake(id) return { GetID = function() return id end } end
    local function Login()
        local restored, ids = {}, {}
        for id in pairs(savedDock) do ids[#ids + 1] = id end
        table.sort(ids)
        dock.DOCKED_CHAT_FRAMES = restored
        for _, id in ipairs(ids) do
            local place = savedDock[id]
            if place <= #restored + 1 then table.insert(restored, place, Fake(id)) else restored[#restored + 1] = Fake(id) end
            env.FCF_SaveDock()
        end
        local order = {}
        for i, frame in ipairs(restored) do order[i] = frame:GetID() end
        return table.concat(order, " ")
    end
    for _, order in ipairs({ { 1, 4, 5, 3, 2 }, { 1, 5, 4, 3, 2 }, { 1, 2, 3, 4, 5 }, { 1, 3, 2, 12, 4 } }) do
        savedDock = {}
        dock.DOCKED_CHAT_FRAMES = {}
        for i, id in ipairs(order) do dock.DOCKED_CHAT_FRAMES[i] = Fake(id) end
        env.FCF_SaveDock()
        local want = table.concat(order, " ")
        assert(Login() == want and Login() == want, "the order survives two logins: " .. want)
    end
    dock.DOCKED_CHAT_FRAMES = kept
end

-- A popped window's own message hold does not keep the dock bright.
local popup = window(4, "Whisper")
popup.isDocked = false
table.remove(dock.DOCKED_CHAT_FRAMES)
dock.primary = general
chat:StyleChatFrame(popup, db)
chat:HookAutoHide(popup)
visibility, tokens.messages = "on", true
ui.time = 200
chat:FadeApply(1)
chat:ShowChatFrame(popup, db)
assert(chat.FadeHold(false, false) and wakes > 0)
chat.ApplyWindowFades(1)
assert(popup:GetAlpha() == 1 and math.abs(trade:GetAlpha() - 0.2) < 0.001)
-- A burst of lines into a shown window (the Combat Log in a raid) wakes the chat once per frame: the
-- first line at once, the rest of that frame's lines add nothing; the next frame's first line wakes again
do
    local holds = {}
    for key, untilTime in pairs(chat.windowHolds) do holds[key] = untilTime end
    local before = wakes
    for i = 1, 50 do popup:AddMessage("Hit " .. i, 1, 1, 1, 1) end
    assert(wakes == before + 1, "one wake for a frame's burst")
    assert(chat.windowHolds[popup] == 200 + chat.HoldTime(chat.LINE_MIN_VISIBLE), "the first line holds the window")
    ui.time = 200.02
    for i = 1, 50 do popup:AddMessage("Hit " .. i, 1, 1, 1, 1) end
    assert(wakes == before + 2 and chat.windowHolds[popup] == 200.02 + chat.HoldTime(chat.LINE_MIN_VISIBLE),
        "the next frame's first line wakes it and holds it again")
    -- the Visibility conditions are read once per window per frame, not per line, also with New Messages
    -- unticked (no wake to stop the rest)
    local asks, showsMessages = 0, chat.ShowsMessages
    chat.ShowsMessages = function(...) asks = asks + 1; return showsMessages(...) end
    tokens.messages = false
    ui.time = 200.04
    for i = 1, 50 do popup:AddMessage("Hit " .. i, 1, 1, 1, 1) end
    assert(asks == 1 and wakes == before + 2, "one conditions check for a frame's burst, and no wake")
    tokens.messages = true
    ui.time = 200.06
    for i = 1, 50 do popup:AddMessage("Hit " .. i, 1, 1, 1, 1) end
    chat.ShowsMessages = showsMessages
    assert(asks == 2 and wakes == before + 3, "ticked again: the next frame's first line wakes it")
    ui.time = 200
    for key in pairs(chat.windowHolds) do chat.windowHolds[key] = nil end
    for key, untilTime in pairs(holds) do chat.windowHolds[key] = untilTime end
end
-- Edit Mode shows every window for as long as it is open: opening it holds the dock only Fade
-- Delay seconds, and a window whose hold ran out faded away under its mover while another held the chat
do
    local holds, holdUntil = {}, chat.holdUntil
    for key, untilTime in pairs(chat.windowHolds) do holds[key] = untilTime end
    chat.windowHolds.dock = nil
    for _ = 1, 10 do chat.ApplyWindowFades(1) end
    assert(chat.lastHeld and math.abs(trade:GetAlpha() - 0.2) < 0.001)
    editMode:Show()
    ui.time = 210
    for _ = 1, 10 do chat.ApplyWindowFades(1) end
    assert(trade:GetAlpha() == 1, "Edit Mode shows every chat window while it's open")
    editMode:Hide()
    ui.time, chat.holdUntil = 200, holdUntil
    for key in pairs(chat.windowHolds) do chat.windowHolds[key] = nil end
    for key, untilTime in pairs(holds) do chat.windowHolds[key] = untilTime end
end
ui.time = 203
assert(not chat.FadeHold(false, false))
chat:FadeApply(0.4)
assert(popup:GetAlpha() == 0.4)
local previous = wakes
tokens.chatonly = true
chat:OnNPCInteractionEnd()
assert(wakes == previous, "Only Chat Messages does not wake for NPC interactions")

-- an alpha the game hides from addons is never compared: the tab goes straight back
do
    local access = env.canaccessvalue
    local tab, secret = env.ChatFrame1Tab, setmetatable({}, { __eq = function() error("a secret compared") end })
    chat:HideBlizzardTabs()
    env.canaccessvalue = function(v) return v ~= nil and not rawequal(v, secret) end
    tab:SetAlpha(secret)
    env.canaccessvalue = access
    assert(tab:GetAlpha() == 0, "back to hidden")
end

ui.gamepad = true
chat:ApplyGamepadChatStyle()
chat:KillGeneralDockManager()
chat:HideBlizzardTabs()
chat:UpdateCustomTabs(general, db)
assert(cv.chatStyle == "im" and env.ChatFrame1Tab:GetAlpha() == 1 and env.ChatFrame1Tab:IsMouseEnabled())
assert(not bar:IsShown() and select(2, dock:GetPoint()) == skin)
-- nothing of Blizzard's dock is run from here, and the Copy button stays off the D-pad's way (11-23: both
-- broke the pad's focus until a /reload)
do
    local updates, resizes = hooks.FCF_DockUpdate, hooks.PanelTemplates_TabResize
    chat:UpdateTabFonts(db)
    assert(hooks.FCF_DockUpdate == updates and hooks.PanelTemplates_TabResize == resizes)
    db.copyButton = true
    chat:StyleChatFrame(general, db)
    assert(not general.FlareUI_CopyButton:IsShown())
    ui.gamepad = false
    chat:StyleChatFrame(general, db)
    chat:UpdateTabFonts(db)
    assert(general.FlareUI_CopyButton:IsShown() and (hooks.FCF_DockUpdate or 0) > (updates or 0))
    ui.gamepad = true
end
-- the Gamepad UI: the chat's alpha is never written (it taints the controller's focus); a looping
-- animation fades it, and stops back on keyboard and mouse
do
    local fades = {}
    ns.FadeBlizzard = function(region, alpha) fades[region] = alpha or "stopped" end
    local own = general:GetAlpha()
    chat:SetChatFrameAlpha(general, 0.3)
    assert(general:GetAlpha() == own and fades[general] == 0.3 and general.FlareUI_TargetAlpha == 0.3, "faded by animation")
    general:SetAlpha(0.9)
    assert(general:GetAlpha() == 0.9, "Blizzard's own write isn't overruled from FlareUI there")
    general:SetAlpha(own)
    chat:FadeApply(0.5)
    assert(fades[env.GeneralDockManager] == 0.5, "the tab bar fades the same way")
    ui.gamepad = false
    chat:SetChatFrameAlpha(general, 0.6)
    assert(fades[general] == "stopped" and general:GetAlpha() == 0.6, "keyboard and mouse: as before")
    ui.gamepad = true
    ns.FadeBlizzard = nil
end
-- The edit box header's font is set once, as the box is styled: a hook switching it on each new header text
-- ran inside Blizzard's UpdateHeader, which then measured a tainted header (fredspi 12-13, "secret number"
-- at ChatFrameEditBox.lua:713). Russian names (aleksandr, 7.1) are drawn by a font family instead.
do
    local header = general.editBox.header
    local chosen = header:GetFont()
    header:SetFormattedText("Tell %s:", "Имя")
    assert(header:GetFont() == chosen, "Blizzard's header text: FlareUI changes no font during its update")
    header:SetText("Say:")
    assert(header:GetFont() == chosen)
    -- drawn with the chosen font as a family (Core.lua ns.SetFontFamily: each alphabet in a font that has it)
    local family = ns.SetFontFamily
    local asked
    ns.SetFontFamily = function(fs, path, size, flags) asked = { fs, path, size, flags } end
    chat.HeaderFont(header, "Fonts\\Chosen.ttf", 14, "", nil)
    ns.SetFontFamily = family
    assert(asked and asked[1] == header and asked[3] == 14, "the header takes the chosen font as a family")
end
-- FlareUI owns each chat window's font size: its own tab menu, kept per character and window
-- (ns.CharDB.chatWindowFont), never through Blizzard's FCF_SetChatWindowFontSize; Blizzard's writes are undone
do
    ui.gamepad = false   -- (no tab menu in the Gamepad UI)
    local shared = db.chatFont.size
    -- the menu: Same as Chat Text first, then the Fonts tab's sizes; Blizzard's font size call is never made
    local called = false
    local was = env.FCF_SetChatWindowFontSize
    env.FCF_SetChatWindowFontSize = function() called = true end
    chat:OpenContextMenu(bar.buttons[1], trade)
    local radios = menu["Font Size"] and menu["Font Size"].radios
    assert(radios and radios[1].label:find("Same as Chat Text", 1, true) and radios[1].label:find(tostring(shared), 1, true))
    assert(#radios == 1 + #chat.FONT_SIZES and radios[2].value == 8 and radios[#radios].value == 24, "8 to 24, as the Fonts tab")
    assert(radios[1].selected(radios[1].value), "no size of its own: following the Fonts tab is ticked")
    -- a pick: this window only, kept for this character
    for _, r in ipairs(radios) do if r.value == 10 then r.pick(r.value) end end
    assert(char.chatWindowFont[trade:GetID()] == 10 and select(2, trade:GetFont()) == 10)
    assert(select(2, general:GetFont()) == shared, "the other windows keep the Fonts tab's size")
    assert(not called, "never Blizzard's FCF_SetChatWindowFontSize")
    env.FCF_SetChatWindowFontSize = was
    -- Blizzard setting the font (its stored size at login, a copy, a reset) gets the window's size back
    trade:SetFont("Fonts/Other", 18, "")
    assert(select(2, trade:GetFont()) == 10, "Blizzard's write undone")
    -- a new Fonts tab size reaches the windows that follow it, and never wipes a pick (the old FollowFontsTab did)
    db.chatFont.size = 18
    chat:RefreshAll()
    assert(select(2, general:GetFont()) == 18 and select(2, trade:GetFont()) == 10, "the pick stays")
    db.chatFont.size = shared
    -- Same as Chat Text: follows the Fonts tab again
    chat.SetWindowFont(trade, nil)
    assert(char.chatWindowFont[trade:GetID()] == nil)
    chat:RefreshAll()
    assert(select(2, trade:GetFont()) == shared)
    -- a temporary (whisper) window keeps its pick for the session only
    local temp = { GetID = function() return 12 end }
    assert(chat.IsTemporaryWindow(12) and not chat.IsTemporaryWindow(2))
    -- once per character: the picks the profile kept (db.windowFontSize) move over; a whisper window's don't
    char.chatWindowFontV1, char.chatWindowFont = nil, nil
    db.windowFontSize = { [general:GetID()] = 16, [12] = 20 }
    chat.MigrateWindowFonts(db)
    assert(char.chatWindowFont[general:GetID()] == 16 and char.chatWindowFont[12] == nil and char.chatWindowFontV1)
    char.chatWindowFont[general:GetID()] = 11
    chat.MigrateWindowFonts(db)
    assert(char.chatWindowFont[general:GetID()] == 11, "once only")
    db.windowFontSize, char.chatWindowFont = nil, nil
    chat:RefreshAll()
    assert(temp)
    -- a closed window forgets its size (Blizzard gives the ID to the next new window)
    chat.SetWindowFont(trade, 14)
    chat.ForgetWindowFont(trade)
    assert(char.chatWindowFont[trade:GetID()] == nil)
    chat:RefreshAll()
    -- the Gamepad UI: Blizzard's Tab Settings > Font Size is kept as a pick, not undone
    ui.gamepad = true
    trade.IsGamepadMenuOpen = function() return true end
    trade:SetFont("Fonts/Blizzard", 16, "")
    assert(char.chatWindowFont[trade:GetID()] == 16 and select(1, trade:GetFont()) ~= "Fonts/Blizzard", "kept, in FlareUI's face")
    trade.IsGamepadMenuOpen = function() return false end
    trade:SetFont("Fonts/Blizzard", 20, "")
    assert(select(2, trade:GetFont()) == 16, "outside the menu: undone as before")
    trade.IsGamepadMenuOpen, ui.gamepad = nil, false
    chat.SetWindowFont(trade, nil)
    -- a whisper window's Mute lasts the session only (its ID is the next session's first whisper)
    local whisper = { GetID = function() return 11 end }
    chat.SetTabMuted(whisper, true)
    assert(chat.TabMuted(whisper) and not (db.mutedTabs and db.mutedTabs[11]))
    chat.SetTabMuted(whisper, false)
    assert(not chat.TabMuted(whisper))
end

-- Fade Delay 0: the pointer and a ticked condition still show the chat while they last
do
    visibility, ui.fadeDelay = "on", 0
    chat.holdUntil = 0
    for key in pairs(chat.windowHolds) do chat.windowHolds[key] = nil end
    ui.time = 500
    assert(not chat.FadeHold(false, true), "nothing to show it")
    general.mouseOver = true
    assert(chat.FadeHold(false, true), "the pointer on the chat shows it at Fade Delay 0")
    chat:FadeApply(1)
    assert(general:GetAlpha() == 1, "the pointed-at window comes up, not only the fader")
    general.mouseOver = false
    ui.time = 500 + chat.HOLD_MIN + 0.01
    assert(not chat.FadeHold(false, true), "gone once the pointer leaves")
    assert(chat.FadeHold(true, false), "a ticked condition shows it at Fade Delay 0")
    ui.time = 501
    assert(not chat.FadeHold(false, false))
    ui.fadeDelay = nil
end
-- (12-16) the window ticker skips a pass while nothing moves and no hold ran out; a hold running out runs one
do
    for key in pairs(chat.windowHolds) do chat.windowHolds[key] = nil end
    local passes, real = 0, chat.ApplyWindowFades
    chat.ApplyWindowFades = function() passes = passes + 1 return false end
    ui.time = 600
    chat.windowHolds.dock, chat.windowsChanged = 602, nil
    chat.StartWindowTicker()
    local ticker = chat.windowTicker
    local tick = ticker:GetScript("OnUpdate")
    tick(ticker, 0.06)
    assert(passes == 1 and ticker:IsShown(), "the first pass runs; the hold keeps it")
    ui.time = 600.5
    tick(ticker, 0.06)
    assert(passes == 1 and ticker:IsShown(), "nothing moving, nothing ran out: skipped")
    ui.time = 602.1
    tick(ticker, 0.06)
    assert(passes == 2 and not ticker:IsShown(), "the hold ran out: one pass, then it stops")
    chat.ApplyWindowFades = real
    chat.windowHolds.dock = nil
end
-- (12-16) the fader's pass with nothing changed is skipped; a new hold or a new alpha runs it
do
    local passes, real = 0, chat.ApplyWindowFades
    chat.ApplyWindowFades = function(...) passes = passes + 1 return real(...) end
    chat:FadeApply(0.8)
    local first = passes
    chat:FadeApply(0.8)
    chat:FadeApply(0.8)
    assert(passes == first, "the same alpha, nothing new: no pass")
    chat:FadeApply(0.7)
    assert(passes == first + 1, "a new alpha: one pass")
    chat.windowsChanged = true
    chat:FadeApply(0.7)
    assert(passes == first + 2 and not chat.windowsChanged, "a window newly held: one pass")
    chat.ApplyWindowFades = real
    chat:FadeApply(1)
end
-- While a popped-out window holds itself up, the docked windows still follow the shared reasons and their own
do
    chat.holdUntil = 0
    for key in pairs(chat.windowHolds) do chat.windowHolds[key] = nil end
    ui.time = 700
    chat:ShowChatFrame(popup, db)
    chat.windowHolds[popup] = 900
    local ticker = chat.windowTicker
    local function Pass(ruled)
        assert(chat.FadeHold(ruled, false))
        chat:FadeApply(1)
        for _ = 1, 60 do ticker:GetScript("OnUpdate")(ticker, 0.06) end
        assert(popup:GetAlpha() == 1)
        return trade:GetAlpha()
    end
    assert(math.abs(Pass(false) - 0.2) < 0.001, "the dock faded alone")
    assert(Pass(true) == 1, "a ticked condition brings the dock back")
    ui.time = 750
    assert(math.abs(Pass(false) - 0.2) < 0.001, "the condition over: the dock fades again")
    chat:ShowChatFrame(general, db)
    assert(Pass(false) == 1, "a new line brings the dock back")
    ui.time = 800
    assert(math.abs(Pass(false) - 0.2) < 0.001, "its hold over, seen by the fader first: it fades")
    chat.windowHolds[popup] = nil
end
-- Spoken language: Blizzard's menu sets the default box only; the other boxes follow it
do
    local box1, box2, box3 = general.editBox, combat.editBox, trade.editBox
    assert(box2.languageID == nil and box3.languageID == nil, "nothing picked: no box is touched")
    box1:SetGameLanguage("Common", 7)
    assert(box3.languageID == nil, "the default language: a box with none already speaks it")
    box1:SetGameLanguage("Darnassian", 2)
    assert(box2.languageID == 2 and box3.language == "Darnassian", "a picked language reaches every box")
    instance = true
    box1:SetGameLanguage("Common", 7)
    assert(box3.languageID == 2, "inside an instance no box is touched")
    instance = false
    env.EventRegistry:TriggerEvent("ChatFrame.OnEditBoxFocusGained", box3)
    assert(box3.languageID == 7 and box2.language == "Common", "a box gaining focus catches up")
end
-- Show/Hide Chat, the key: every window goes, whatever else wants it up, and comes back
do
    ui.gamepad, visibility = false, "on"
    local Peek = chat.Typing
    local typing = false
    chat.Typing = function() return typing end
    local watched = function(seconds) chat.keyWatcher:GetScript("OnUpdate")(chat.keyWatcher, seconds) end
    assert(env.BINDING_NAME_FLAREUI_CHAT == "Show/Hide Chat")
    chat.windowsChanged = true
    chat:FadeApply(1)
    local before = general:GetAlpha()
    assert(before > 0)
    db.keepMessages = true
    env.FlareUI_ToggleChat()
    assert(general:GetAlpha() == 0 and trade:GetAlpha() == 0 and popup:GetAlpha() == 0, "every window hidden")
    assert(not general.FontStringContainer or not general.FontStringContainer.FlareUI_KeepMessages, "its kept lines too")
    chat:ShowChatFrame(general, db)
    chat.windowsChanged = true
    chat:FadeApply(1)
    general:SetAlpha(0.7)
    assert(general:GetAlpha() == 0, "a new line, the fader or Blizzard don't bring it back")
    typing = true
    watched(0.1)
    assert(general:GetAlpha() > 0, "typing shows it")
    typing = false
    watched(0.1)
    assert(general:GetAlpha() == 0, "and it goes again after")
    env.FlareUI_ToggleChat()
    assert(general:GetAlpha() > 0 and trade:GetAlpha() > 0 and not chat.keyWatcher:IsShown(), "the key again: back")
    db.keepMessages = false
    db.enabled = false
    env.FlareUI_ToggleChat()
    assert(not chat.keyHidden, "nothing with the chat module off")
    db.enabled = true
    chat.Typing = Peek
end
-- the layer notice and the Battle.net toast: over the chat's top, and past an edit box that is up there
do
    local position, was, anchored = db.editBoxPosition, env.ChatFrame1EditBox, {}
    env.ChatFrame1EditBox = env.ChatFrame1EditBox or env.ChatFrame1.editBox
    env.ChatFrame1EditBox:SetHeight(32)
    db.editBoxPosition = "below"
    assert(chat.NoticeLift() == 0)
    db.editBoxPosition = "above"
    local lift = chat.NoticeLift()
    assert(lift == chat.EDIT_BOX_GAP + 32 - 2 * chat.EditBoxEdgeIn(db) and lift > 0)
    -- the game hides the box's size: Blizzard's own height, no error
    do
        local eb, readable = env.ChatFrame1EditBox, env.canaccessvalue
        local hidden = {}
        eb.GetHeight = function() return hidden end
        env.canaccessvalue = function(value) return value ~= hidden end
        assert(chat.NoticeLift() == lift, "a height it can't read")
        eb.GetHeight, env.canaccessvalue = nil, readable
    end
    local toast = env.BNToastFrame
    env.BNToastFrame = { FlareUI_Place = function() anchored[#anchored + 1] = true end }
    chat:StyleEditBox(env.ChatFrame1, db)
    assert(#anchored == 1, "placed again with the box")
    env.BNToastFrame, env.ChatFrame1EditBox, db.editBoxPosition = toast, was, position
end
-- Customize Blizzard Toasts: Chat hands the toasts to the movers' box, and keeps voice chat's speakers above the chat
do
    local names = { "ShardTransferImminentFrame", "BNToastFrame", "ChatAlertFrame" }
    local old, toasts = {}, {}
    for _, name in ipairs(names) do old[name] = env[name] end
    for _, name in ipairs(names) do toasts[name] = env.CreateFrame("Frame", name, env.UIParent) end
    local notice, friend, alerts = toasts.ShardTransferImminentFrame, toasts.BNToastFrame, toasts.ChatAlertFrame
    local speaker = env.CreateFrame("Frame", nil, env.UIParent)
    alerts.UpdateAnchors = function() end
    alerts.alertFrameSubSystems = { { anchorFrame = friend }, { anchorFrame = speaker } }
    local held, stacks = false, 0
    ns.Movers = {
        HoldsToast = function(frame) return held and frame == friend end,
        StackToasts = function() if held then stacks = stacks + 1 end return held end,
        PlaceChatToasts = function() return held end,
    }
    chat:SetupImprovements()
    chat:Apply(db)
    local skin = env.ChatFrame1.FlareUI_Skin
    assert(select(2, notice:GetPoint()) == skin and select(2, friend:GetPoint()) == skin, "off: above the chat, as ever")
    held = true
    for _, frame in ipairs({ notice, friend, speaker }) do
        frame:ClearAllPoints()
        frame:SetPoint("CENTER", env.UIParent, "CENTER", 5, 5)
    end
    assert(stacks >= 2, "each placement by Blizzard goes to the box")
    stacks = 0
    alerts:UpdateAnchors()
    assert(friend:GetPoint() == "CENTER", "Chat leaves the toast alone")
    assert(select(2, speaker:GetPoint()) == alerts and stacks == 1, "a speaker starts at the chat, past the held toast")
    chat.PlaceNotices()
    assert(notice:GetPoint() == "CENTER")
    held = false
    chat.PlaceNotices()
    assert(select(2, notice:GetPoint()) == skin)
    ns.Movers = nil
    for _, name in ipairs(names) do env[name] = old[name] end
end
print("PASS: chat window styling, dock tabs, edit box history, previews and independent fading")
