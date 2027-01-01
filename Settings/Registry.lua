local ADDON_NAME, ns = ...
local L = ns.L

--------------------------------------------------
-- SETTINGS REGISTRY
-- Every settings page and row as data, read by the panel, its search, the reload footer and the
-- Edit Mode links. All text comes from ns.Copy (Settings/Copy.lua) by row key.
--------------------------------------------------
local Settings = {
    modules = {},       -- key -> module
    order = {},         -- module keys, in list order
    rows = {},          -- key -> row
    pending = {},       -- row key -> true while its value differs from the session start
}
ns.Settings = Settings

local buttonTextMeasure
local function MeasureButtonFont(text, font)
    if not font then return 0 end
    if not buttonTextMeasure then
        buttonTextMeasure = UIParent:CreateFontString(nil, "ARTWORK")
        buttonTextMeasure:Hide()
    end
    buttonTextMeasure:SetFontObject(font)
    buttonTextMeasure:SetText(text)
    return buttonTextMeasure:GetUnboundedStringWidth() or 0
end

function Settings.ButtonWidthForText(button, minWidth, padding)
    local text = button:GetText()
    local label = button:GetFontString()
    local textWidth = math.max(
        label:GetUnboundedStringWidth() or 0,
        MeasureButtonFont(text, label:GetFontObject()),
        MeasureButtonFont(text, button:GetNormalFontObject()),
        MeasureButtonFont(text, button:GetHighlightFontObject()),
        MeasureButtonFont(text, button:GetDisabledFontObject())
    )
    return math.max(minWidth, math.ceil(textWidth) + (padding or 24))
end

local GROUPS = { "top", "combat", "map", "interface", "bottom" }

-- Rows that get a NEW badge, by row key -> the version that added them ("2.5"). The badge shows while
-- FlareUI's version starts with it, until the player has opened the row's page once (db.global.newSeen).
-- Filled by tools/newtags.js on each release.
Settings.NEW = {
    ["adv.copies"] = "7.4",
    ["adv.layoutGet"] = "7.4",
    ["adv.layoutSwitch"] = "7.4",
    ["ch.moveToasts"] = "7.4",
    ["db.border"] = "7.4",
    ["db.center"] = "7.4",
    ["db.centerClock"] = "7.4",
    ["db.em.content"] = "7.4",
    ["db.em.fullWidth"] = "7.4",
    ["db.em.show"] = "7.4",
    ["db.font.clock"] = "7.4",
    ["db.font.text"] = "7.4",
    ["db.left"] = "7.4",
    ["db.opacity"] = "7.4",
    ["db.progress"] = "7.4",
    ["db.reorder"] = "7.4",
    ["db.right"] = "7.4",
    ["dm.headerButtons"] = "7.4",
    ["np.textOnTarget"] = "7.4",
    ["qol.acceptInvites"] = "7.4",
    ["qol.autoWand"] = "7.4",
    ["qol.autoWandKeep"] = "7.4",
    ["qol.restock"] = "7.4",
    ["qol.restockAmmo"] = "7.4",
    ["qol.restockReagents"] = "7.4",
    ["qol.restockWater"] = "7.4",
    ["qol.setBuyBack"] = "7.4",
    ["qol.setPrimary"] = "7.4",
    ["qol.setSecondary"] = "7.4",
    ["qol.setSellGuard"] = "7.4",
    ["qol.smartMacros"] = "7.4",
    ["qt.autoTrack"] = "7.4",
    ["qt.clickCtrl"] = "7.4",
    ["qt.clickLeft"] = "7.4",
    ["qt.clickMiddle"] = "7.4",
    ["qt.clickRight"] = "7.4",
    ["qt.clickShift"] = "7.4",
    ["qt.dialogNumbers"] = "7.4",
    ["qt.dialogSpace"] = "7.4",
}

--------------------------------------------------
-- 1. TEXT
--------------------------------------------------
local function CopyRow(key)
    return ns.Copy and ns.Copy.rows and ns.Copy.rows[key]
end

-- A row's text field; falls back to a wildcard entry ("uf.*.healthText" serves "uf.target.healthText")
function Settings:Text(key, field, optional)
    local row = CopyRow(key)
    if not (row and row[field]) then
        local wild = key:gsub("^([^.]+)%.[^.]+%.", "%1.*.")
        row = CopyRow(wild)
    end
    -- font controls ("ch.font.text.size") share one entry per control ("font.size")
    if not (row and row[field]) then
        local control = key:match("%.font%.[^.]+%.(%w+)$")
        if control then row = CopyRow("font." .. control) end
    end
    -- a section's own copy of a shared text ("uf.font.player_names" -> "uf.font.names")
    if not (row and row[field]) then
        local base, name = key:match("^(.-%.font%.)[^._]+_([^._]+)$")
        if base then row = CopyRow(base .. name) end
    end
    local text = row and row[field]
    if text == nil and field == "label" and not optional then return key end
    return text
end

function Settings:ModuleText(key, field)
    local m = ns.Copy and ns.Copy.modules and ns.Copy.modules[key]
    local text = m and m[field]
    if text == nil and field == "title" then return key end
    return text
end

function Settings:SectionText(key)
    local text = ns.Copy and ns.Copy.sections and ns.Copy.sections[key]
    return text or key
end

function Settings:WindowText(key, fallback)
    local text = ns.Copy and ns.Copy.window and ns.Copy.window[key]
    return text or fallback
end

--------------------------------------------------
-- 2. SAVED VALUES
-- Dot paths into the profile ("actionbars.procGlow").
--------------------------------------------------
local function Walk(path, create)
    local node = ns.db and ns.db.profile
    if not node then return nil end
    local parts = {}
    for part in path:gmatch("[^.]+") do parts[#parts + 1] = part end
    for i = 1, #parts - 1 do
        local nextNode = node[parts[i]]
        if type(nextNode) ~= "table" then
            if not create then return nil end
            nextNode = {}
            node[parts[i]] = nextNode
        end
        node = nextNode
    end
    return node, parts[#parts]
end

function Settings:GetPath(path)
    local node, last = Walk(path, false)
    if node then return node[last] end
end

function Settings:SetPath(path, value)
    local node, last = Walk(path, true)
    if node then node[last] = value end
end

--------------------------------------------------
-- 3. MODULES
--------------------------------------------------
local Module = {}
Module.__index = Module

function Module:Title() return Settings:ModuleText(self.key, "title") end
function Module:Description() return Settings:ModuleText(self.key, "desc") end

-- Pages without a master switch count as on
function Module:IsOn()
    if not self.enabled then return true end
    return Settings:GetPath(self.enabled) and true or false
end

-- Modules start at login, so switching one asks for a reload
function Module:SetOn(on)
    if not self.enabled then return end
    if self.startedOn == nil then self.startedOn = self:IsOn() end
    Settings:SetPath(self.enabled, on and true or false)
    Settings:TrackReload("module:" .. self.key, on and true or false, self.startedOn)
end

-- Sections in order with their visible rows, limited to one tab when the module has tabs
function Module:Sections(tabKey)
    local list = {}
    for _, section in ipairs(self.sections) do
        local rows = {}
        for _, row in ipairs(Settings.SectionRows(section)) do
            -- a row without a tab belongs to the first one
            -- (pageHidden: off the page but still found by search, as the Unit Frames fonts of
            -- frames other than the picked one)
            if not row:IsHidden() and not (row.pageHidden and row.pageHidden())
                and (not self.tabs or (row.tab or self.tabs[1].key) == tabKey) then rows[#rows + 1] = row end
        end
        if #rows > 0 then list[#list + 1] = { key = section.key, title = section.title, rows = rows } end
    end
    return list
end

-- Rows seen on the page open now: their badges stay until the player leaves it
local newShowing = {}

local function NewSeen()
    local global = ns.db and ns.db.global
    if not global then return nil end
    global.newSeen = global.newSeen or {}
    return global.newSeen
end

-- A fresh install: nothing is new to this player
function Settings:MarkAllNewSeen()
    local seen = NewSeen()
    if not seen then return end
    for key, since in pairs(self.NEW) do seen[key] = since end
end

function Settings:EndNewVisit()
    for key, row in pairs(newShowing) do
        row.searchText = nil
        newShowing[key] = nil
    end
end

-- The player opened this page: its badges count as seen, in one tab (or the whole module when tabKey is nil).
-- Saved at once, so a reload on the page counts too.
function Module:MarkNewSeen(tabKey)
    local seen = NewSeen()
    if not seen or not next(Settings.NEW) then return end
    for _, section in ipairs(self.sections) do
        for _, row in ipairs(Settings.SectionRows(section)) do
            if row:IsNew() and not row:IsHidden()
                and (tabKey == nil or not self.tabs or (row.tab or self.tabs[1].key) == tabKey) then
                seen[row.key] = Settings.NEW[row.key]
                newShowing[row.key] = row
                row.searchText = nil
            end
        end
    end
end

-- Any visible row with a NEW badge, in one tab (or the whole module when tabKey is nil)
function Module:HasNew(tabKey)
    for _, section in ipairs(self.sections) do
        for _, row in ipairs(Settings.SectionRows(section)) do
            if row:IsNew() and not row:IsHidden()
                and (tabKey == nil or not self.tabs or (row.tab or self.tabs[1].key) == tabKey) then
                return true
            end
        end
    end
    return false
end

-- Any page the player could open that still has a NEW badge
function Settings:AnyNew()
    for _, module in pairs(self.modules) do
        if module:IsOn() and module:HasNew() then return true end
    end
    return false
end

-- def: key, group, order, enabled ("db.path"), editMode, editFrames, banner, navIcon, navIconRound,
-- headerButton (returns text, onClick: takes the Edit Mode button's place), custom,
-- tabs ({ key, custom = build(host, previewHost), refresh, preview })
function Settings:Module(def)
    assert(type(def.key) == "string", "Settings:Module needs a key")
    local module = setmetatable(def, Module)
    module.group = module.group or "HUD"
    module.order = module.order or 100
    module.sections = {}
    module.sectionByKey = {}
    self.modules[module.key] = module
    self.order[#self.order + 1] = module.key
    self.sorted = nil
    return module
end

-- Modules grouped for the left list: { { group = "HUD", modules = { ... } }, ... }
function Settings:Groups()
    if not self.sorted then
        local byGroup = {}
        for _, key in ipairs(self.order) do
            local module = self.modules[key]
            byGroup[module.group] = byGroup[module.group] or {}
            table.insert(byGroup[module.group], module)
        end
        self.sorted = {}
        for _, group in ipairs(GROUPS) do
            local list = byGroup[group]
            if list then
                table.sort(list, function(a, b)
                    if a.order ~= b.order then return a.order < b.order end
                    return a.key < b.key
                end)
                self.sorted[#self.sorted + 1] = { group = group, modules = list }
            end
        end
    end
    return self.sorted
end

--------------------------------------------------
-- 4. ROWS
--------------------------------------------------
local Row = {}
Row.__index = Row

function Row:Label()
    if self.labelFn then return self.labelFn() end
    if self.kind == "text" then return Settings:Text(self.key, "label", true) or "" end
    return Settings:Text(self.key, "label")
end
function Row:Description() return Settings:Text(self.key, "desc") end
function Row:Tip() return Settings:Text(self.key, "tip") end

local addonVersion   -- read once
function Row:IsNew()
    local since = Settings.NEW[self.key]
    if not since then return false end
    -- a beta ("6.11-beta2") shows the NEW badges of the version it leads to ("6.11")
    addonVersion = addonVersion or (C_AddOns.GetAddOnMetadata(ADDON_NAME, "Version") or ""):match("^[^-]*")
    local version = addonVersion
    if not (version == since or version:sub(1, #since + 1) == since .. ".") then return false end
    if newShowing[self.key] then return true end
    local seen = ns.db and ns.db.global and ns.db.global.newSeen
    return not (seen and seen[self.key] == since)
end

function Row:IsHidden()
    return self.hidden and self.hidden() or false
end

-- What Blizzard's Gamepad UI keeps FlareUI from doing: the modules and rows the code itself turns
-- off there (Bags.lua layout and filters, Auras / BuffReminders ShouldLoad, Tweaks' quest, mail,
-- merchant and camera helpers, Tooltips' visibility and mouseover, the meter's chat tab...). Greyed
-- there, and their section or page says why (Panel.lua GamepadNote).
Settings.GAMEPAD_OFF_MODULES = { au = true, br = true, cdm = true }
Settings.GAMEPAD_OFF = {
    ["bl.bagColumns"] = true, ["bl.bagGaps"] = true, ["bl.bagKeyring"] = true, ["bl.bagReagent"] = true,
    ["bl.bagView"] = true,
    ["bl.bankColumns"] = true, ["bl.bankGaps"] = true, ["bl.bankTight"] = true,
    ["dm.chatTab"] = true, ["dm.chatTabIgnoreFade"] = true, ["tt.mouseover"] = true,
    ["qt.autoAcceptQuests"] = true, ["qt.autoTurnInQuests"] = true, ["qol.mailBook"] = true,
    ["qol.bulkBuy"] = true, ["qol.merchantWide"] = true, ["qol.fishCast"] = true, ["qol.cameraZoomSpeed"] = true,
    ["qol.move"] = true, ["qol.skipGossip"] = true, ["qol.taxiMap"] = true,
    ["ch.headerButtons"] = true, ["ch.copyButton"] = true,
    ["bl.bagButtons"] = true, ["bl.bagReverse"] = true, ["bl.bagCombineEmpty"] = true, ["bl.bagAutoOpen"] = true,
    ["bl.skipLoot"] = true, ["qol.setSellGuard"] = true,
    ["bl.lootWindow"] = true, ["bl.lootWindowOrder"] = true, ["bl.lootWindowFreeSlots"] = true,
}
function Settings:GamepadOff(row)
    if not row then return false end
    if self.GAMEPAD_OFF[row.key] or self.GAMEPAD_OFF_MODULES[row.module] then return true end
    -- the Tooltips page's Mouseover and Visibility sections: shows and mouseover by kind
    local section = row.module == "tt" and self:Text(row.key, "section")
    return section == "tt.mouseoverSection" or section == "tt.visibilitySection"
end
function Settings:SectionGamepadOff(section)
    for _, row in ipairs(Settings.SectionRows(section)) do
        if self:GamepadOff(row) then return true end
    end
    return false
end

-- Greyed when its own check says so or its parent row is off
function Row:IsDisabled()
    if self.disabled and self.disabled() then return true end
    if ns.IsGamepadUI and ns.IsGamepadUI() and Settings:GamepadOff(self) then return true end
    -- a row of a module that is off (found by search) does nothing until the module is on
    -- (ignoreModule: a row drawn by another module works with its page's module off)
    local module = not self.ignoreModule and Settings.modules[self.module]
    if module and module.IsOn and not module:IsOn() then return true end
    -- (inverseParent: a row that greys while its parent is ON sits under it too; its own
    -- disabled check decides)
    local parent = not self.inverseParent and self.parent and Settings.rows[self.parent]
    if parent and not Settings.IsOnValue(parent:Get()) then return true end
    return false
end

-- A parent's value counts as off when it is false/nil, or a dropdown's "none" / "off" / "disabled"
-- first choice, or 0 (Lua alone reads those as on, so children of a dropdown never greyed)
local OFF_VALUES = { none = true, off = true, disabled = true, [""] = true }
function Settings.IsOnValue(value)
    if not value then return false end
    if value == 0 then return false end
    if type(value) == "string" and OFF_VALUES[value] then return false end
    return true
end

-- invert: a Show switch over a saved "hide" value (Show Keybind Text over hideHotkeys): the
-- switch reads and writes the opposite, so saved setups stay as they were
function Row:Get()
    if self.get then return self.get() end
    if self.path then
        local value = Settings:GetPath(self.path)
        if self.invert then return not value end
        return value
    end
end

function Row:Set(value)
    if self.reload and not self.started then
        self.started, self.startValue = true, self:Get()
    end
    if self.set then
        self.set(value)
    elseif self.path then
        if self.invert then Settings:SetPath(self.path, not value) else Settings:SetPath(self.path, value) end
    end
    if self.reload then
        Settings:TrackReload(self.key, value, self.startValue)
    elseif self.apply then
        local ok, err = pcall(self.apply, value)
        if not ok then geterrorhandler()(err) end
    end
    Settings:Fire("RowChanged", self)
end

-- Section resets use profile defaults, never another profile or the current values.
function Settings:DefaultPath(path)
    local value = ns.defaults and ns.defaults.profile
    for part in path:gmatch('[^.]+') do
        if type(value) ~= 'table' then return nil end
        value = value[part]
    end
    return value
end
local resetPaths = {
    ['uf.main']='unitframes.units.player.enabled',
    ['qol.move']='tweaks.moveAnyFrame',
    ['tt.borders']='tooltips.borderByReaction',
    ['tt.ids']='tooltips.showItemID', ['tt.showWorld']='tooltips.visibility.worldUnits',
}
function Row:ResetValue()
    local path = self.path or resetPaths[self.key]
    if self.resetValue then return self.resetValue() end
    if path and self.invert and self.path then return not Settings:DefaultPath(path) end
    if path then return Settings:DefaultPath(path) end
    local function D(p) return Settings:DefaultPath(p) end
    local key = self.key
    if self.previewFont and key:match('%.shadow$') then
        if not D(self.previewFont .. '.enableShadow') then return 'none' end
        return (D(self.previewFont .. '.shadowX') or 1) >= 2 and 'strong' or 'soft'
    end
    if key == 'rm.pad' or key == 'rm.padRelease' then return true end
    if key == 'rm.padRepeat' then return false end
    if self.kind == 'keybind' then return '' end
    if key == 'uf.frameStyle' then return not D('unitframes.foreverStyle') and 'addon' or D('unitframes.plateStyle') and 'forever' or 'flareui' end
    if key == 'ch.channelNames' then return D('chat.channelNames') or (D('chat.shortChannels') and 'number' or 'full') end
    if key == 'qol.uiScale' then return 'blizzard' end
    if key == 'qol.uiScaleCustom' then return 100 end
    if key == 'tt.healthBar' then return D('tooltips.hideHealthBar') and 'off' or ((D('tooltips.healthBarPlace') == 'inside' and 'inside' or 'below') .. (D('tooltips.healthBarNumbers') and ',numbers' or '')) end
    if key == 'tt.classNames' then return D('tooltips.nameColor') == 'class' end
    if key == 'ab.xpQuest' then return D('actionbars.xpbar.questXP') and (D('actionbars.xpbar.questXPMode') or 'done') or 'off' end
    if key == 'qt.sort' then
        return D('objectivetracker.sortByLevel') and 'level' or D('objectivetracker.sortByProgress') and 'progress' or D('objectivetracker.zoneFirst') and 'zone' or 'distance'
    end
    if key == 'qt.minimizeButton' then return D('objectivetracker.minimizeStyle') == 'button' end
end
-- What a section's Reset changes: only rows the player can see and use, that differ from their
-- default. Never a keybind (it would unbind a key), a row that needs a reload (a frame switch, the
-- frame style, UI Scale: too big for a one-click reset), or one marked noReset.
local NO_RESET_KINDS = { expander = true, button = true, buttons = true, text = true, legend = true, keybind = true }
-- (kept: the rows it leaves alone because they need a reload)
function Settings:SectionDefaults(moduleKey, sectionKey, tab, kept)
    local module = self.modules[moduleKey]
    local section = module and module.sectionByKey[sectionKey]
    local list = {}
    for _, row in ipairs(Settings.SectionRows(section)) do
        local onTab = not tab or (row.tab or (module.tabs and module.tabs[1].key) or 'settings') == tab
        if onTab and not NO_RESET_KINDS[row.kind] and (row.reload or false) == (kept or false) and not row.noReset
                and not row:IsHidden() and not row:IsDisabled() then
            local value = row:ResetValue()
            if value ~= nil and row:Get() ~= value then list[#list + 1] = { row = row, value = value } end
        end
    end
    return list
end
function Settings:CanResetSection(moduleKey, sectionKey, tab)
    return #self:SectionDefaults(moduleKey, sectionKey, tab) > 0
end
function Settings:ResetSection(moduleKey, sectionKey, tab)
    -- not in a fight: some setters move frames
    if InCombatLockdown() then return end
    -- Snapshot before setters run: a style change can rebuild controls and other defaults.
    local changes = self:SectionDefaults(moduleKey, sectionKey, tab)
    for _, change in ipairs(changes) do change.row:Set(change.value) end
end

-- Frame Border choices: None, FlareUI's border, then other addons' borders; rebuilt on each open
function Settings:BorderChoices()
    -- (Chat, Damage Meter and Quest Tracker only) FlareUI Frames and the Thick art share 16 px corners:
    -- shown as FlareUI Thin / Thick; "FlareUI Frames" stays the saved name
    local list = { { "None", L["None"] }, { "FlareUI Frames", "FlareUI Thin" }, { "FlareUI Thick", "FlareUI Thick" } }
    local others = ns.AddonMedia("border")
    if #others > 0 then
        list[#list + 1] = { divider = true }
        for _, name in ipairs(others) do list[#list + 1] = { name, name } end
    end
    return list
end

-- The alert sounds (Whisper Sound, Buff Reminders' Sound): one played on its own, for the dropdowns'
-- speaker buttons (Panel.lua, row.soundPreview)
-- Ping, Toast and Invite sit between the quiet Whisper and the loud Raid Warning; Boss
-- Whisper and Ready Check are for Pull Warning Sound
Settings.ALERT_SOUNDS = { raidwarning = "RAID_WARNING", alarm = "ALARM_CLOCK_WARNING_3", whisper = "TELL_MESSAGE",
    toast = "UI_BNET_TOAST", ping = "MAP_PING", invite = "IG_PLAYER_INVITE",
    bosswhisper = "RAID_BOSS_EMOTE_WARNING", readycheck = "READY_CHECK" }
function Settings:PlayAlertSound(value)
    if ns.PlayAlertSound then return ns.PlayAlertSound(value) end   -- (Modules/Chat.lua: heard past a mute)
    local kit = self.ALERT_SOUNDS[value]
    local id = kit and SOUNDKIT and SOUNDKIT[kit]
    if id then PlaySound(id, "Master") end
end

-- every background opacity: 0% to 100% in steps of 1%, stored as 0..1
function Settings:OpacityChoices()
    local list = {}
    for i = 0, 100 do list[#list + 1] = { i / 100, i .. "%" } end
    return list
end

-- Choice names come from the row's own { value, "text" } pairs, else the copy (in order, dividers
-- not counted)
function Row:Choices()
    local list = {}
    local names = Settings:Text(self.key, "choices")
    local choices = self.choices
    if type(choices) == "function" then choices = choices() end
    local n = 0
    for i, choice in ipairs(choices or {}) do
        if type(choice) == "table" and choice.divider then
            list[i] = { divider = true }
        else
            n = n + 1
            local value, text, icon = choice, nil, nil
            if type(choice) == "table" then value, text, icon = choice[1], choice[2], choice.icon end
            -- icon = { atlas, rotation }: a picture on the menu entry (Panel.lua SetupChoiceMenu)
            list[i] = { value = value, text = text or (names and names[n]) or tostring(value), icon = icon }
        end
    end
    return list
end

-- Sections that open and close together (a fold key per section): the Unit Frames Fonts tab's frames, so
-- what you opened on one frame is open on the next you pick. Settings/Fonts.lua fills it.
Settings.foldShared = {}
function Settings.FoldKey(key) return key and Settings.foldShared[key] or key end

-- Search ignores case and accents: "ecran" finds "Écran"
function Settings:Fold(text)
    if CaseAccentInsensitiveParse then text = CaseAccentInsensitiveParse(text) end
    return text:lower()
end

-- Label, info title, description, tip and copy tags, folded and cached
function Row:SearchText()
    if not self.searchText then
        local parts = { self:Label() or "", Settings:Text(self.key, "info") or "", self:Description() or "", self:Tip() or "" }
        for _, tag in ipairs(Settings:Text(self.key, "tags") or {}) do parts[#parts + 1] = tag end
        -- the word "new" finds every row with a NEW badge
        if self:IsNew() then parts[#parts + 1] = L["new"] end
        self.searchText = Settings:Fold(table.concat(parts, " "))
    end
    return self.searchText
end

-- A section's rows in one order (Docs/terminology.md, Ordering): copy text, then dropdowns, then sliders, then
-- switches, then keybinds, buttons and legends. A row with a parent sits under it, among its siblings
-- in the same order; lead = true keeps a row on top (a switch the others read the other way round);
-- rank = n places a row by hand (Fake CM's Visibility: 3.5, between the bar switches and the button).
local KIND_RANK = { text = 0, styles = 1, choice = 1, dropdown = 1, range = 2, toggle = 3, frame = 3, keybind = 4, button = 4, buttons = 4,
                    editmode = 4, legend = 5, expander = 5 }
-- A master, the row others name as parent, comes before the options it turns on: it moves up to
-- the rank of its highest dependent (Combined Backpack over Columns), never further, so a master
-- among peers stays among them. Its dependents follow it straight away. The order is worked out from
-- the registration order (OrderSection), so a master registered after its dependents still comes first.
local function RowRank(row, masters)
    if row.lead then return -1 end
    if row.rank then return row.rank end
    local rank = KIND_RANK[row.kind] or 4
    local childRank = masters and masters[row.key]
    if childRank and childRank < rank then rank = childRank end
    return rank
end
local function OrderSection(section)
    local added = section.added
    local keys, masters, children = {}, {}, {}
    for _, row in ipairs(added) do keys[row.key] = true end
    for _, row in ipairs(added) do
        if row.parent and keys[row.parent] and row.parent ~= row.key then
            local own = row.lead and -1 or row.rank or KIND_RANK[row.kind] or 4
            masters[row.parent] = math.min(masters[row.parent] or own, own)
            local list = children[row.parent] or {}
            children[row.parent] = list
            list[#list + 1] = row
        end
    end
    local function Sorted(list)
        local copy = {}
        for i, row in ipairs(list) do copy[i] = row end
        table.sort(copy, function(a, b)
            local ra, rb = RowRank(a, masters), RowRank(b, masters)
            if ra ~= rb then return ra < rb end
            return a.addedIndex < b.addedIndex
        end)
        return copy
    end
    local rows, placed = {}, {}
    local function Emit(row)
        if placed[row] then return end
        placed[row] = true
        rows[#rows + 1] = row
        for _, child in ipairs(Sorted(children[row.key] or {})) do Emit(child) end
    end
    local roots = {}
    for _, row in ipairs(added) do
        if not (row.parent and keys[row.parent] and row.parent ~= row.key) then roots[#roots + 1] = row end
    end
    for _, row in ipairs(Sorted(roots)) do Emit(row) end
    for _, row in ipairs(added) do Emit(row) end   -- (a parent loop: never lost)
    -- the same table: other code may hold section.rows
    for i = #section.rows, 1, -1 do section.rows[i] = nil end
    for i, row in ipairs(rows) do section.rows[i] = row end
end
-- A section is sorted once, when its rows are first read (Settings.SectionRows), not after every row it
-- gets: re-sorting on every row made about 1.7 MB of garbage and cost 6 ms at login. Until then the
-- new row sits at the end, in the order the pages add them.
local function InsertOrdered(section, row)
    section.added = section.added or {}
    row.addedIndex = #section.added + 1
    section.added[row.addedIndex] = row
    section.rows[#section.rows + 1] = row
    section.dirtyOrder = true
end
-- a section's rows in their order (every reader of section.rows goes through this)
function Settings.SectionRows(section)
    if not section then return {} end
    if section.dirtyOrder then
        section.dirtyOrder = nil
        OrderSection(section)
    end
    return section.rows
end

-- def: key ("module.row"), kind, path ("db.path") or get/set, choices, parent (inverseParent: placed under it only), tab, section, half,
-- reload, apply, hidden, disabled, lead, rank, gapAbove. Kinds: toggle, choice, styles, range, dropdown, keybind, button, buttons, frame,
-- expander, editmode, legend, text (a note row, never searched; all built in Settings/Panel.lua)
function Settings:Row(def)
    assert(type(def.key) == "string", "Settings:Row needs a key")
    local moduleKey = def.module or def.key:match("^([^.]+)")
    local module = self.modules[moduleKey]
    assert(module, "Settings:Row: no module " .. tostring(moduleKey) .. " for " .. def.key)
    local row = setmetatable(def, Row)
    row.module = moduleKey
    row.kind = row.kind or "toggle"
    -- a row that is a section of its own in the copy uses that section
    local copySections = ns.Copy and ns.Copy.sections or {}
    local sectionKey = row.section or Settings:Text(row.key, "section")
        or (copySections[row.key] and row.key) or (moduleKey .. ".main")
    local section = module.sectionByKey[sectionKey]
    if not section then
        local title = ns.Copy and ns.Copy.sections and ns.Copy.sections[sectionKey]
        section = { key = sectionKey, title = title, rows = {} }
        module.sectionByKey[sectionKey] = section
        module.sections[#module.sections + 1] = section
    end
    InsertOrdered(section, row)
    row.section = sectionKey
    self.rows[row.key] = row
    return row
end

--------------------------------------------------
-- 5. RELOAD FOOTER
-- A reload row or module switch is pending while its value differs from the session start.
--------------------------------------------------
function Settings:TrackReload(key, value, startValue)
    if value == startValue then
        self.pending[key] = nil
    else
        self.pending[key] = true
    end
    self:Fire("ReloadChanged")
end

function Settings:PendingCount()
    local n = 0
    for _ in pairs(self.pending) do n = n + 1 end
    return n
end

--------------------------------------------------
-- 6. SEARCH
--------------------------------------------------
-- the tab and section a row sits in, folded and cached: "fonts" finds every Fonts tab's rows
local function ContextText(row)
    if row.contextText then return row.contextText end
    local module = Settings.modules[row.module]
    local parts = {}
    if module and module.tabs and row.tab then
        local names = Settings:ModuleText(module.key, "tabs") or {}
        for i, tab in ipairs(module.tabs) do
            local name = tab.label or names[i]
            if tab.key == row.tab and name then parts[#parts + 1] = name end
        end
    end
    local section = module and row.section and module.sectionByKey[row.section]
    if section and section.title then parts[#parts + 1] = section.title end
    row.contextText = Settings:Fold(table.concat(parts, " "))
    return row.contextText
end

-- Other words for the same thing (folded), so "transparency" finds Opacity and "hotkey" finds Keybind
local SYNONYMS = {
    transparency = { "opacity", "alpha" }, transparent = { "opacity", "alpha" }, alpha = { "opacity" },
    opacity = { "alpha" }, hotkey = { "keybind", "key" }, hotkeys = { "keybind", "key" },
    keybind = { "key" }, binding = { "keybind", "key" }, aggro = { "threat" }, threat = { "aggro" },
    xp = { "experience" }, experience = { "xp" }, exp = { "xp", "experience" },
    plates = { "nameplate" }, plate = { "nameplate" }, inventory = { "bag" }, backpack = { "bag" },
    color = { "colour" }, colour = { "color" }, colors = { "colour" }, hover = { "mouseover" },
    mouse = { "mouseover" }, castbar = { "cast bar" }, buff = { "aura" }, debuff = { "aura" },
    hp = { "health" }, mana = { "power" }, combo = { "combo point" }, ping = { "marker" },
    -- US spellings find the British labels
    center = { "centre" }, centered = { "centre" }, gray = { "grey" }, behavior = { "behaviour" },
    favorite = { "favourite" }, favorites = { "favourite" }, armor = { "armour" },
}

-- One typed word as the patterns that may find it: itself, its singular, its other words. Each must
-- start a word ("ids" finds "Show IDs", not "raids"); a word that begins with no letter or digit
-- ("/way", or a non-Latin script) can't pass that test and may match anywhere.
local function WordPatterns(word)
    local list, seen = {}, {}
    local function Add(text)
        if seen[text] or text == "" then return end
        seen[text] = true
        local escaped = text:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")
        list[#list + 1] = (text:find("^%w") and "%f[%w]" or "") .. escaped
    end
    Add(word)
    if #word > 3 and word:sub(-1) == "s" then Add(word:sub(1, -2)) end
    for _, other in ipairs(SYNONYMS[word] or {}) do Add(other) end
    -- run together ("castbar"): also looked for with the spaces taken out of the text
    list.joined = #word >= 5 and (word:gsub("[%^%$%(%)%%%.%[%]%*%+%-%?]", "%%%0")) or nil
    return list
end

local function AllWords(haystack, words)
    local joined   -- the text without spaces, made only when a word needs it
    for _, patterns in ipairs(words) do
        local found = false
        for _, pattern in ipairs(patterns) do
            if haystack:find(pattern) then found = true break end
        end
        if not found then
            if not patterns.joined then return false end
            joined = joined or haystack:gsub("%s+", "")
            if not joined:find(patterns.joined) then return false end
        end
    end
    return true
end

local function Matches(row, words, moduleTitle)
    if row.kind == "text" then return false end
    -- a row folded away under a closed heading is still found (opening it shows it)
    if row:IsHidden() and not row.collapsedBy then return false end
    return AllWords(row:SearchText() .. " " .. moduleTitle .. " " .. ContextText(row), words)
end

-- A tab or titled section whose name holds every word, as one result that opens it
local function PlaceResult(module, label, tabKey, sectionKey)
    local row = setmetatable({
        key = "link:" .. module.key .. ":" .. (sectionKey or tabKey or ""), kind = "button", module = module.key,
        tab = tabKey, section = sectionKey, buttonText = L["Open"],
        labelFn = function() return label end,
    }, Row)
    row.apply = function() if ns.SettingsPanel then ns.SettingsPanel:JumpTo(row) end end
    function row:SearchText() return "" end
    function row:IsDisabled() return false end   -- opening a page always works (an off module shows its card)
    return row
end

-- The slash commands, one list for About's card and the chat help (Launcher.lua): the about.commands
-- text, one command per line, its commands in backticks first and then what it does.
-- Returns { { commands = "/kb or /fui kb", first = "/kb", text = "Quick Keybind Mode: ..." }, ... }
function Settings:SlashCommands()
    local list = {}
    for line in ((self:Text("about.commands", "text", true) or "") .. "\n"):gmatch("([^\n]*)\n") do
        local commands, text = line:match("^%s*(`.*`)%s+([^`]*)$")
        if commands then
            list[#list + 1] = { commands = commands:gsub("`", ""), first = commands:match("`([^`]+)`"), text = text }
        end
    end
    return list
end

-- A slash command as a search result: its line, and Open goes to the About page that lists it
local function CommandResult(command)
    local row = PlaceResult(Settings.modules.about, command.commands, nil, nil)
    row.key = "cmd:" .. command.first
    function row:Description() return command.text end
    return row
end

-- Page names first, then tabs and sections, then rows and Edit Mode stubs whose text holds every word;
-- within those, rows whose own name holds every word come before rows found by their description
function Settings:Search(text)
    local words = {}
    for word in self:Fold(text):gmatch("%S+") do words[#words + 1] = WordPatterns(word) end
    local results = {}
    if #words == 0 then return results end
    local pages, places, strong, weak = {}, {}, {}, {}
    for _, key in ipairs(self.order) do
        local module = self.modules[key]
        local moduleTitle = self:Fold(module:Title() or "")
        -- a page name links its page
        if moduleTitle ~= "" and AllWords(moduleTitle, words) then
            pages[#pages + 1] = PlaceResult(module, module:Title(), nil, nil)
        end
        -- the slash commands on About (a text row, never searched itself)
        if key == "about" then
            for _, command in ipairs(self:SlashCommands()) do
                local found = self:Fold(command.commands .. " " .. command.text)
                if AllWords(found, words) then strong[#strong + 1] = CommandResult(command) end
            end
        end
        -- the module's tabs and section titles
        if module.tabs then
            local names = self:ModuleText(key, "tabs") or {}
            for i, tab in ipairs(module.tabs) do
                local name = tab.label or names[i]
                -- (the first tabs once called Settings are still found by that word)
                if name and AllWords(self:Fold(name .. (tab.key == "settings" and " settings" or "")), words) then
                    places[#places + 1] = PlaceResult(module, name, tab.key, nil)
                end
            end
        end
        for _, section in ipairs(module.sections) do
            if section.title and AllWords(self:Fold(section.title), words) then
                local first = Settings.SectionRows(section)[1]
                places[#places + 1] = PlaceResult(module, section.title, first and first.tab, section.key)
            end
            for _, row in ipairs(Settings.SectionRows(section)) do
                if Matches(row, words, moduleTitle) then
                    local name = self:Fold(row:Label() or "")
                    if AllWords(name, words) then strong[#strong + 1] = row else weak[#weak + 1] = row end
                end
            end
        end
        -- a module that is off has no frames to search
        if module:IsOn() then
            for _, row in ipairs(module:EditModeRows()) do
                if Matches(row, words, moduleTitle) then weak[#weak + 1] = row end
            end
        end
    end
    for _, list in ipairs({ pages, places, strong, weak }) do
        for _, row in ipairs(list) do results[#results + 1] = row end
    end
    return results
end

--------------------------------------------------
-- 7. CALLBACKS
--------------------------------------------------
local listeners = {}
function Settings:On(event, func)
    listeners[event] = listeners[event] or {}
    table.insert(listeners[event], func)
end

function Settings:Fire(event, ...)
    for _, func in ipairs(listeners[event] or {}) do
        local ok, err = pcall(func, ...)
        if not ok then geterrorhandler()(err) end
    end
end

--------------------------------------------------
-- 8. EDIT MODE
-- Frame rows and module.editFrames name FlareUI frames in Edit Mode: Edit selects the frame, each
-- frame's dialog links back to its page, and its settings are searchable as stub rows. Leaving Edit
-- Mode opened from the panel reopens the panel on the same page.
--------------------------------------------------
local LEM = LibStub and LibStub("FlareEditMode", true)
Settings.editModeReturn = nil   -- module key to reopen when Edit Mode closes

-- Not in the Gamepad UI: Edit Mode opened from addon code registers with Blizzard's controller focus
-- inside FlareUI's call, and its bindings then run tainted (the game menu's Edit Mode is fine there)
function Settings:CanEditFrames()
    return LEM and LEM.SelectFrame and not InCombatLockdown() and not ns.IsGamepadUI()
end

function Settings:EditFrame(frame, moduleKey)
    if not (frame and self:CanEditFrames()) then return false end
    local opened = LEM:SelectFrame(frame)
    if opened then
        self.editModeReturn = moduleKey
        if ns.SettingsPanel and ns.SettingsPanel:IsShown() then ns.SettingsPanel:Hide() end
    end
    return opened
end

-- Edit Mode with nothing selected (for Blizzard's bars). Already open (FlareUI's buttons open it by a secure
-- click, Settings.EditBox): only what comes after
function Settings:OpenEditMode(moduleKey)
    if not (self:CanEditFrames() and EditModeManagerFrame) then return false end
    local open = EditModeManagerFrame:IsShown()
    if not open and EditModeManagerFrame.CanEnterEditMode and not EditModeManagerFrame:CanEnterEditMode() then return false end
    self.editModeReturn = moduleKey
    if ns.SettingsPanel then ns.SettingsPanel:Hide() end
    if not open then ShowUIPanel(EditModeManagerFrame) end
    return true
end

-- EDIT MODE BY A SECURE CLICK. Edit Mode opened or closed from FlareUI's code runs Blizzard's Edit Mode setup as
-- FlareUI's: the stance bar's Edit Mode flag stays FlareUI's, and a later shapeshift in a fight is blocked
-- (StanceButton SetShown). A FlareUI button that opens Edit Mode, and the dialogs' FlareUI Settings
-- link that closes it, get one secure box over them while the pointer is on them. It runs Blizzard's own
-- /editmode, or clicks Blizzard's own close button (its "unsaved changes" question included); the button's own
-- click follows. The box sits on UIParent (a secure child would protect the settings window) under a parent
-- that hides in fights; Edit Mode can't open in a fight anyway.
local EditBox = {}
Settings.EditBox = EditBox

function EditBox.Get()
    if EditBox.box or InCombatLockdown() then return EditBox.box end
    local box = CreateFrame("Button", "FlareUI_EditModeBox", ns.SecureReloadParent(), "SecureActionButtonTemplate")
    box:RegisterForClicks("LeftButtonUp")
    box:SetAttribute("useOnKeyDown", false)
    box:SetScript("PreClick", EditBox.PreClick)
    box:SetScript("PostClick", EditBox.PostClick)
    box:SetScript("OnEnter", function(self)
        local owner = self.owner
        if not owner then return end
        if owner.LockHighlight then owner:LockHighlight() end
        local enter = owner:GetScript("OnEnter")
        if enter then enter(owner) end
    end)
    box:SetScript("OnLeave", function() EditBox.Release() end)
    box:Hide()
    local events = CreateFrame("Frame")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:SetScript("OnEvent", function() EditBox.Release() end)
    EditBox.box = box
    return box
end

-- the box leaves its button (out of a fight only: in one its parent hides it)
function EditBox.Release()
    local box = EditBox.box
    if not box or InCombatLockdown() then return end
    local owner = box.owner
    box.owner = nil
    box:Hide()
    if owner then
        if owner.UnlockHighlight then owner:UnlockHighlight() end
        local leave = owner:GetScript("OnLeave")
        if leave then leave(owner) end
    end
end

-- what a click on the button does to Edit Mode now: "open", "close" or nil (its own click only)
function EditBox.Wants(owner)
    local manager = EditModeManagerFrame
    if not (owner and owner:IsEnabled() and owner.fuiEditWants and manager) then return nil end
    local how = owner.fuiEditWants(owner)
    if how == "open" and Settings:CanEditFrames() and not manager:IsShown()
        and not (manager.CanEnterEditMode and not manager:CanEnterEditMode()) then
        return "open"
    elseif how == "close" and manager:IsShown() and manager.CloseButton then
        return "close"
    end
    return nil
end

function EditBox.PreClick(self)
    if InCombatLockdown() then return end
    local how = EditBox.Wants(self.owner)
    self.how = how
    self:SetAttribute("type", how == "open" and "macro" or how == "close" and "click" or nil)
    self:SetAttribute("macrotext", how == "open" and (SLASH_EDITMODE1 or "/editmode") or nil)
    self:SetAttribute("clickbutton", how == "close" and EditModeManagerFrame.CloseButton or nil)
end

function EditBox.PostClick(self)
    if InCombatLockdown() then return end
    local owner, how = self.owner, self.how
    self.how = nil
    self:SetAttribute("type", nil)
    if not owner or not owner:IsEnabled() then return end
    local shown = EditModeManagerFrame and EditModeManagerFrame:IsShown()
    -- Blizzard refused, or asks about unsaved changes first: the button's click waits for the next one
    if (how == "open" and not shown) or (how == "close" and shown) then return end
    local click = owner:GetScript("OnClick")
    if click then click(owner, "LeftButton", false) end
end

-- covers a button: wants(button) says "open" or "close" when its click opens or closes Edit Mode
function EditBox.Cover(button, wants)
    button.fuiEditWants = wants
    if button.fuiEditCovered then return end
    button.fuiEditCovered = true
    button:HookScript("OnEnter", function(self) EditBox.Place(self) end)
    button:HookScript("OnHide", function(self)
        if EditBox.box and EditBox.box.owner == self then EditBox.Release() end
    end)
end

function EditBox.Place(owner)
    if InCombatLockdown() or not owner:IsVisible() then return end
    local box = EditBox.Get()
    if not box or (box.owner == owner and box:IsShown()) then return end
    local x, y = owner:GetCenter()
    if not x then return end
    if box.owner and box.owner ~= owner then EditBox.Release() end
    box.owner = owner
    box:SetScale(owner:GetEffectiveScale() / UIParent:GetEffectiveScale())
    box:SetSize(owner:GetSize())
    box:SetFrameStrata(owner:GetFrameStrata())
    box:SetFrameLevel(math.min(owner:GetFrameLevel() + 10, 10000))
    box:ClearAllPoints()
    box:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
    box:Show()
end

-- a module's frames: its frame rows plus module.editFrames getters
local function ModuleFrames(module)
    local frames, seen = {}, {}
    local function Add(frame)
        if frame and not seen[frame] then seen[frame] = true; frames[#frames + 1] = frame end
    end
    for _, section in ipairs(module.sections) do
        for _, row in ipairs(Settings.SectionRows(section)) do
            if type(row.frame) == "function" then Add(row.frame()) end
        end
    end
    for _, getter in ipairs(module.editFrames or {}) do Add(getter()) end
    return frames
end

-- a copy entry of this module whose label matches an Edit Mode setting name
-- (one label -> key map per module, made on first use)
local labelKeys = {}
local function CopyKeyForSetting(moduleKey, name)
    local map = labelKeys[moduleKey]
    if not map then
        map = {}
        local prefix = moduleKey .. "."
        for key, entry in pairs(ns.Copy and ns.Copy.rows or {}) do
            if entry.label and key:sub(1, #prefix) == prefix then
                local lower = entry.label:lower()
                -- the first key in sorted order wins, so the pick never changes between sessions
                if not map[lower] or key < map[lower] then map[lower] = key end
            end
        end
        labelKeys[moduleKey] = map
    end
    local lower = name:lower()
    if map[lower] then return map[lower] end
    -- the shared Fading rows (Visibility.lua) on every frame: the action bars' entries, for a module with none
    -- of its own (the speed and opacity rows carry their own text in the dialog)
    for _, shared in ipairs(Settings.SHARED_FADING_KEYS) do
        local label = Settings:Text(shared, "label", true)
        if label and label:lower() == lower then return shared end
    end
    return nil
end
Settings.SHARED_FADING_KEYS = { "ab.bar.show", "ab.bar.group" }

local EditRow = setmetatable({}, { __index = Row })
EditRow.__index = EditRow
function EditRow:Label() return self.name end
-- the dialog's own hover text first: a copy entry found by label may belong to another frame
function EditRow:Description()
    local own = self.setting and self.setting.desc
    if type(own) == "string" and own ~= "" then return own end
    return self.copyKey and Settings:Text(self.copyKey, "desc") or nil
end
-- the copy entry's search words (the row's own key is an "em:" stub with none)
function EditRow:SearchText()
    if not self.searchText then
        local parts = { self:Label() or "", self:Description() or "", self:Tip() or "" }
        for _, tag in ipairs(self.copyKey and Settings:Text(self.copyKey, "tags") or {}) do parts[#parts + 1] = tag end
        self.searchText = Settings:Fold(table.concat(parts, " "))
    end
    return self.searchText
end
function EditRow:Tip() return self.copyKey and Settings:Text(self.copyKey, "tip") or nil end
-- a setting its dialog hides right now (Fade Speed on a frame that's always shown) isn't listed;
-- one only folded away in a closed section is (the result opens that section)
function EditRow:IsHidden()
    local setting = self.setting
    local hidden = setting and (setting.inSection and setting.ownHidden or not setting.inSection and setting.hidden)
    if type(hidden) == "function" then
        local ok, result = pcall(hidden, LEM.GetActiveLayoutName and LEM:GetActiveLayoutName())
        return ok and result and true or false
    end
    return hidden and true or false
end
function EditRow:IsDisabled() return not Settings:CanEditFrames() end
function EditRow:Get() return nil end

-- One stub row per Edit Mode setting of the module's frames, built on first search
function Module:EditModeRows()
    if self.editRows then return self.editRows end
    local rows = {}
    if LEM and LEM.GetFrameSettings then
        for _, frame in ipairs(ModuleFrames(self)) do
            local frameName = LEM:GetFrameName(frame) or "?"
            for _, setting in ipairs(LEM:GetFrameSettings(frame) or {}) do
                local name = type(setting.search) == "string" and setting.search or type(setting.name) == "string" and setting.name
                if name and setting.kind ~= LEM.SettingType.Divider and setting.kind ~= LEM.SettingType.Expander then
                    rows[#rows + 1] = setmetatable({
                        key = "em:" .. frameName .. ":" .. name, kind = "editmode", module = self.key,
                        name = name, frame = frame, frameName = frameName, setting = setting,
                        copyKey = CopyKeyForSetting(self.key, name),
                    }, EditRow)
                end
            end
        end
    end
    -- settings FlareUI adds to Blizzard's own Edit Mode systems (action bars, the minimap): found
    -- the same way; their Edit button opens Edit Mode (selecting a Blizzard system from here could taint)
    local systems = self.editSystems
    if type(systems) == "function" then systems = systems() end
    for _, system in ipairs(LEM and systems or {}) do
        local list
        if system.index then
            list = LEM.subSystemSettings and LEM.subSystemSettings[system.system] and LEM.subSystemSettings[system.system][system.index]
        else
            list = LEM.systemSettings and LEM.systemSettings[system.system]
        end
        local frameName = system.name or "?"
        for _, setting in ipairs(list or {}) do
            local name = type(setting.search) == "string" and setting.search or type(setting.name) == "string" and setting.name
            if name and not name:find("|c", 1, true) and setting.kind ~= LEM.SettingType.Divider
                and setting.kind ~= LEM.SettingType.Expander then
                rows[#rows + 1] = setmetatable({
                    key = "em:" .. frameName .. ":" .. name, kind = "editmode", module = self.key,
                    name = name, frame = nil, frameName = frameName, setting = setting,
                    copyKey = CopyKeyForSetting(self.key, name),
                }, EditRow)
            end
        end
    end
    self.editRows = rows
    return rows
end

-- After the modules made their frames: the back button in each dialog, and the return on exit
function Settings:LinkEditMode()
    -- none in the Gamepad UI: closing Edit Mode from addon code there taints Blizzard's controller focus
    if not (LEM and LEM.AddFrameSettingsButton) or self.linked or ns.IsGamepadUI() then return end
    self.linked = true
    local backText = self:WindowText("editModeDialogsBackLink", L["FlareUI Settings"])
    for _, key in ipairs(self.order) do
        local module = self.modules[key]
        for _, frame in ipairs(ModuleFrames(module)) do
            local back
            back = {
                text = backText,
                -- (closed by Blizzard's own close button through the secure box: Settings.EditBox)
                onSetup = function(button)
                    EditBox.Cover(button, function(self) return self.onClickHandler == back.click and "close" or nil end)
                end,
                click = function()
                    -- closing Edit Mode from here never asks, and Blizzard then throws away every
                    -- change not saved yet. Its own question isn't opened from here: its Save would run
                    -- as FlareUI's.
                    local manager = EditModeManagerFrame
                    if manager and manager:IsShown() and manager.HasActiveChanges and manager:HasActiveChanges() then
                        if UIErrorsFrame then UIErrorsFrame:AddMessage(L["Save or revert your Edit Mode changes first."], 1, 0.1, 0.1) end
                        return
                    end
                    self.editModeReturn = nil
                    if EditModeManagerFrame and EditModeManagerFrame:IsShown() then HideUIPanel(EditModeManagerFrame) end
                    if ns.SettingsPanel then ns.SettingsPanel:Open(key) end
                end,
            }
            LEM:AddFrameSettingsButton(frame, back)
        end
    end
    -- settings added while Edit Mode opens (fade rows) are searchable from then: the stubs are made again
    local function ForgetStubs()
        for _, module in pairs(self.modules) do module.editRows = nil end
    end
    LEM:RegisterCallback("enter", ForgetStubs)
    LEM:RegisterCallback("exit", function()
        ForgetStubs()
        local back = self.editModeReturn
        self.editModeReturn = nil
        if back and ns.SettingsPanel and not InCombatLockdown() then
            C_Timer.After(0, function() ns.SettingsPanel:Open(back) end)
        end
    end)
end

do
    local loader = CreateFrame("Frame")
    loader:RegisterEvent("PLAYER_LOGIN")
    loader:SetScript("OnEvent", function()
        -- one frame later, after Core started the modules
        C_Timer.After(0, function() Settings:LinkEditMode() end)
    end)
end

--------------------------------------------------
-- 9. HELPERS
--------------------------------------------------
-- asked before a key bound to something else is taken over
ns.Dialogs = ns.Dialogs or {}
ns.Dialogs["FLAREUI_KEY_TAKEN"] = {
    text = "%s",
    button1 = L["Use It"],
    button2 = L["Cancel"],
    OnAccept = function(data)
        if data and data.apply then data.apply() end
        if ns.SettingsPanel and ns.SettingsPanel.Refresh then ns.SettingsPanel:Refresh() end
    end,
    hideOnEscape = true,
}

-- get/set for a Bindings.xml action; a new key replaces the old ones, saved to the current binding set
function Settings:BindingAccessors(action)
    return {
        get = function() return GetBindingKey(action) or "" end,
        set = function(key)
            if InCombatLockdown() then
                ns.Print(L["Key bindings can't change during a fight."])
                return
            end
            local function Apply()
                if InCombatLockdown() then return end
                local old1, old2 = GetBindingKey(action)
                if old1 then SetBinding(old1) end
                if old2 then SetBinding(old2) end
                if key and key ~= "" then SetBinding(key, action) end
                SaveBindings(GetCurrentBindingSet())
            end
            local taken = key and key ~= "" and GetBindingAction(key)
            if taken and taken ~= "" and taken ~= action then
                local name = GetBindingName and GetBindingName(taken)
                ns.ShowDialog("FLAREUI_KEY_TAKEN",
                    L["%s is bound to %s. Use it anyway?"]:format(GetBindingText and GetBindingText(key) or key,
                        (name and name ~= "") and name or taken),
                    { apply = Apply })
                return
            end
            Apply()
        end,
    }
end

-- Colours `code` spans of the copy in Blizzard's gold
function Settings:Format(text)
    if not text then return text end
    text = text:gsub("`([^`]+)`", "|cffffd100%1|r")
    -- a list's choice names in gold by themselves: "* Name: what it does"
    text = ("\n" .. text):gsub("\n%* ([^:\n|]+):", "\n* |cffffd100%1|r:"):sub(2)
    return text
end

-- THE INFO PANEL'S META LINE: a short grey line under the title, built from the row itself,
-- so the texts need no "needs a reload" or "for every character" tips. Nil when there is nothing to say.
--   Default: the row's own default, by its choice name (On / Off for a switch)
--   Needs a reload: reload rows
--   Needs <module or row> on: the module or the parent row that greys it (orange while it does)
--   All characters: account = true rows (saved for the whole account)
local function DefaultLabel(row)
    local ok, d = pcall(function()
        if row.resetValue then return row.resetValue() end
        if row.path then return Settings:DefaultPath(row.path) end
    end)
    if not ok or d == nil then return nil end
    if row.invert and type(d) == "boolean" then d = not d end
    local kind = row.kind
    if kind == nil or kind == "toggle" then
        if type(d) ~= "boolean" then return nil end
        return d and L["On"] or L["Off"]
    end
    if kind ~= "choice" and kind ~= "dropdown" and kind ~= "range" then return nil end
    local okC, choices = pcall(row.Choices, row)
    if not okC then return nil end
    -- (a list with extra ticks, as Threat Text's side: Off says only that, as its box does)
    if row.toggles and row.toggles.keep then
        local rest = ns.Conditions.SplitKeep(d, row.toggles)
        if rest == row.toggles.empty then d = rest end
    end
    local names, wanted = {}, {}
    if kind == "dropdown" and type(d) == "string" then
        for token in d:gmatch("[^,]+") do wanted[#wanted + 1] = token end
    else
        wanted[1] = d
    end
    for _, w in ipairs(wanted) do
        for _, c in ipairs(choices) do
            if not c.divider and c.value == w then names[#names + 1] = c.text break end
        end
    end
    if #names == 0 then return nil end
    return table.concat(names, ", ")
end
function Settings:RowMeta(row)
    if not row or row.kind == "text" or row.kind == "button" or row.kind == "buttons" or row.kind == "legend" then return nil end
    local parts = {}
    local d = DefaultLabel(row)
    if d then parts[#parts + 1] = L["Default: %s"]:format(d) end
    if row.reload or row.reloadNote then parts[#parts + 1] = L["Needs a reload"] end
    if row.account then parts[#parts + 1] = L["All characters"] end
    -- what greys it: its module, else the row it needs
    local module = not row.ignoreModule and self.modules[row.module]
    local need
    if module and module.IsOn and not module:IsOn() then need = module:Title() end
    local parent = not need and not row.inverseParent and row.parent and self.rows[row.parent]
    if parent and not Settings.IsOnValue(parent:Get()) then need = parent:Label() end
    -- needs: the key of the row it needs (its label is shown), or a text
    if not need and row.needs then
        local needed = self.rows[row.needs]
        need = needed and needed:Label() or row.needs
    end
    local text = table.concat(parts, ". ")
    if need and need ~= "" then
        local greyed = row:IsDisabled()
        local n = L["Needs %s on"]:format(need)
        if greyed then n = "|cffff9933" .. n .. "|r" end
        text = text ~= "" and (text .. ". " .. n) or n
    end
    return text ~= "" and text or nil
end

