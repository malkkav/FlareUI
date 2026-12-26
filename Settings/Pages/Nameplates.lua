local _, ns = ...
local S = ns.Settings
local L = ns.L

--------------------------------------------------
-- NAMEPLATES
-- Settings for Modules/Nameplates.lua. A preview strip sits pinned above every tab: a real plate drawn
-- by the module's own code (NP.CreateSample / DrawSample), larger, in the states its chips pick, plus
-- the state of the row under the mouse. The Info panel keeps only each row's text.
--------------------------------------------------
local function NP() return ns.Nameplates end
-- the Live Preview is drawn again at once: a toggle dropdown redraws the page only when its menu
-- closes, so ticking Swap Sides would leave the preview as it was
local function Refresh()
    local np = NP()
    if np and np.Refresh then np:Refresh() end
    if ns.NameplatesPinned and ns.NameplatesPinned.Draw then ns.NameplatesPinned.Draw() end
end

-- THE INFO PANEL'S LOWER PART (Panel.lua module.sidePanel)
-- The row's text keeps the top part. Below it, two boxes as the Radial page's:
--   Plate Setup: the unit being edited and its preset, picked from text links (as the Radial
--     Catalog's), and Undo Changes
--   Live Preview: a real plate drawn by the module's own code (NP.CreateSample / DrawSample) showing
--     everything the type's settings draw, and Test in Game
-- The hovered row adds its own state.
local PIN = { hover = nil, scale = 1.5, kind = "enemyNpc" }
-- friendly before enemy, players before NPCs, then the minions and Minor Enemy ("minion" is Enemy Minion's
-- saved key, "minor" Minor Enemy's)
local KINDS = { { "friendlyPlayer", L["Friendly Player"] }, { "enemyPlayer", L["Enemy Player"] }, { "friendlyNpc", L["Friendly NPC"] },
                { "enemyNpc", L["Enemy NPC"] }, { "friendlyMinion", L["Friendly Minion"] }, { "minion", L["Enemy Minion"] },
                { "minor", L["Minor Enemy"] } }
local FRIENDLY_KINDS = { friendlyPlayer = true, friendlyNpc = true, friendlyMinion = true }
local PRESETS = { { "full", L["Full"] }, { "compact", L["Simple"] }, { "tiny", L["Minimal"] }, { "name", L["Name Only"] },
                  { "custom", L["Custom"] } }
local function Named(list, key) for _, e in ipairs(list) do if e[1] == key then return e[2] end end return key end
-- the tabs whose rows every unit type shares (the others are each type's own)
local SHARED_TABS = { targeting = true, visibility = true, fonts = true }
-- a setting of the type being edited
local function TV(key) local np = NP() return np and np.TypeDB(PIN.kind)[key] end
-- what the preview shows: every state the type's settings draw (Can't Interrupt aside: the cast shows
-- as one you can interrupt)
local function Shows(state)
    local cast = TV("castbar") and TV("plate") ~= "name"
    if state == "cast" then return cast and true or false end
    if state == "important" then return (cast and TV("castImportant")) and true or false end
    if state == "kick" then return (cast and TV("kickReady")) and true or false end
    if state == "targeted" then return (cast and TV("castTargetedFlash")) and true or false end
    if state == "threat" then return TV("threat") ~= "off" end
    if state == "focus" then return TV("colorFocus") and true or false end
    if state == "execute" then return TV("execute") ~= "off" end
    if state == "quest" then local np = NP() return (np and np.QuestOn and np.QuestOn(true)) and true or false end
    if state == "combo" then return S:GetPath("nameplates.comboPoints") and true or false end
    return true
end
local STATES = { "target", "cast", "important", "kick", "targeted", "threat", "focus", "execute", "quest", "combo" }
-- the state each row is about, while the mouse is on it
local HOVER = {
    ["np.targetScale"] = { target = true }, ["np.border"] = { target = true },
    -- (threat rows show a plate that isn't your target: your target's own border wins over Threat Glow)
    ["np.threat"] = { threat = true, target = false }, ["np.role"] = { threat = true, target = false },
    ["np.threatEffects"] = { threat = true, target = false },
    ["np.castbar"] = { cast = true }, ["np.castHeight"] = { cast = true }, ["np.castShow"] = { cast = true },
    ["np.castImportant"] = { cast = true, important = true },
    ["np.kickReadyPick"] = { cast = true, kick = true }, ["np.execute"] = { execute = true },
    ["np.colorFocus"] = { focus = true }, ["np.questMarks"] = { quest = true }, ["np.comboPoints"] = { combo = true },
    ["np.castTargetedFlash"] = { cast = true, targeted = true },
    ["np.targetAlpha"] = { target = true }, ["np.targetArrows"] = { target = true },
    ["np.targetHighlight"] = { target = true },
}

local function RefreshAll(draw)
    if ns.SettingsPanel and ns.SettingsPanel.Refresh then ns.SettingsPanel:Refresh() else draw() end
end

-- Bar Effects on: the preview takes a hit every couple of seconds (and heals back up), so the
-- animation, the edge glow and the damage trail show
local DEMO_EVERY = 2
local function DemoTick(host, elapsed)
    host.demoWait = (host.demoWait or 0) + elapsed
    if host.demoWait < DEMO_EVERY then return end
    host.demoWait = 0
    local np = NP()
    local db = S:GetPath("nameplates") or {}
    if np and np.SampleHit and (db.smoothBars or db.edgeGlow or db.damageTrail) and host.sample then np.SampleHit(host.sample) end
end

local DrawSide
local SIDE_PAD, CELL_H, CELL_GAP = 12, 18, 2
-- the picked choice: the rows' soft bronze rounded box behind it
local PICK_COLOR = { 1, 0.84, 0.50, 0.26 }   -- palette goldHighlight

-- Undo Changes: each type's setup (preset and Custom) as it was when the settings window opened
local function CopyOf(v)
    if type(v) ~= "table" then return v end
    local t = {}
    for k, x in pairs(v) do t[k] = CopyOf(x) end
    return t
end
local function Setup(kind)
    local types = S:GetPath("nameplates.types")
    local own = types and types[kind]
    return { preset = own and own.preset, custom = own and CopyOf(own.custom) }
end
local function Changed(kind)
    local snap = PIN.snap and PIN.snap[kind]
    local np = NP()
    if not (snap and np and np.SameValue) then return false end
    local now = Setup(kind)
    return not (now.preset == snap.preset and np.SameValue(now.custom, snap.custom))
end
local function Undo(kind)
    local snap = PIN.snap and PIN.snap[kind]
    local np = NP()
    if not (snap and np) then return end
    local own = np.TypeStore(kind)
    if not own then return end
    own.preset, own.custom = snap.preset, CopyOf(snap.custom)
end

-- a Plate Types row: its name in WoW yellow when picked (on the soft bronze box), white under the mouse
local function PaintType(b)
    if b.on then b.name:SetTextColor(1, 0.82, 0)
    elseif b.hover then b.name:SetTextColor(1, 1, 1)
    else b.name:SetTextColor(0.85, 0.85, 0.85) end
    b.box:SetShown(b.on and true or false)
end

local function Build(host, np)
    local Panel = ns.SettingsPanel
    local function Label(parent, text, font)
        local fs = parent:CreateFontString(nil, "OVERLAY", font or "GameFontNormal")
        fs:SetText(text)
        return fs
    end
    -- a small action link (Undo Changes, Test in Game), as the Radial page's
    local function Action(parent, text, font, onClick)
        local b = CreateFrame("Button", nil, parent)
        b:SetNormalFontObject(font or "GameFontNormalSmall")
        b:SetHighlightFontObject("GameFontHighlightSmall")
        b:SetDisabledFontObject("GameFontDisableSmall")
        b:SetText(text)
        b:SetHeight(18)
        b:SetScript("OnClick", function()
            if ns.ButtonSound then ns.ButtonSound() end
            onClick()
        end)
        return b
    end
    local function Box()
        local box = CreateFrame("Frame", nil, host, "BackdropTemplate")
        Panel.Box(box, 0.40)
        box:SetFrameLevel(host:GetFrameLevel())
        return box
    end
    host.editBox = Box()
    host.editBox:SetPoint("TOPLEFT", host, "TOPLEFT")
    host.editBox:SetPoint("RIGHT", host, "RIGHT")
    host.previewBox = Box()
    host.previewBox:SetPoint("TOPLEFT", host.editBox, "BOTTOMLEFT", 0, -8)
    host.previewBox:SetPoint("BOTTOMRIGHT", host, "BOTTOMRIGHT")

    -- PLATE SETUP: Undo Changes beside the title; Unit and Preset as link lists
    host.editTitle = Label(host.editBox, L["Plate Types"])
    host.editTitle:SetPoint("TOPLEFT", host.editBox, "TOPLEFT", SIDE_PAD, -12)
    host.undo = Action(host.editBox, L["Undo Changes"], nil, function()
        Undo(PIN.kind)
        if np.Refresh then np:Refresh() end
        RefreshAll(DrawSide)
    end)
    -- Reset: the unit back to its default preset (its Custom goes; Undo Changes brings it back)
    host.reset = Action(host.editBox, L["Reset"], nil, function()
        local own = np.TypeStore(PIN.kind)
        if own then own.preset, own.custom = nil, nil end
        if np.Refresh then np:Refresh() end
        RefreshAll(DrawSide)
    end)
    host.reset:SetPoint("RIGHT", host.editBox, "RIGHT", -SIDE_PAD + 3, 0)
    host.reset:SetPoint("BOTTOM", host.editTitle, "BOTTOM", 0, -2)
    host.undo:SetPoint("RIGHT", host.reset, "LEFT", -6, 0)
    host.undo:SetPoint("BOTTOM", host.editTitle, "BOTTOM", 0, -2)
    -- PLATE TYPES (as the Radials tab's list): one row per type, its preset on the right;
    -- the picked one on the soft bronze box. The tabs' strip says which type they edit (Strip below).
    host.unitGroup = { cells = {} }
    for i, e in ipairs(KINDS) do
        local b = CreateFrame("Button", nil, host.editBox)
        b:SetHeight(CELL_H + 4)
        b.name = b:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        b.name:SetPoint("LEFT", 6, 0)
        b.name:SetText(e[2])
        b.preset = b:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
        b.preset:SetPoint("RIGHT", -6, 0)
        b.preset:SetJustifyH("RIGHT")
        b.box = b:CreateTexture(nil, "BACKGROUND")
        b.box:SetAllPoints()
        ns.SettingsPanel.Rounded(b.box, PICK_COLOR[1], PICK_COLOR[2], PICK_COLOR[3], PICK_COLOR[4])
        b.key = e[1]
        b:SetScript("OnClick", function(self)
            if ns.ButtonSound then ns.ButtonSound() end
            PIN.kind = self.key
            if np.testing then np.TestMode(true, PIN.kind) end
            RefreshAll(DrawSide)
        end)
        b:SetScript("OnEnter", function(self) self.hover = true; PaintType(self) end)
        b:SetScript("OnLeave", function(self) self.hover = nil; PaintType(self) end)
        host.unitGroup.cells[i] = b
    end

    -- LIVE PREVIEW: Test in Game beside the title, the plate below
    host.previewTitle = Label(host.previewBox, L["Live Preview"])
    host.previewTitle:SetPoint("TOPLEFT", host.previewBox, "TOPLEFT", SIDE_PAD, -12)
    host.test = Action(host.previewBox, L["Test in Game"], nil, function()
        if np.testing then np.TestMode(false) DrawSide() else ns.NameplatesPinned.StartTest() end
    end)
    host.test:SetPoint("RIGHT", host.previewBox, "RIGHT", -SIDE_PAD + 3, 0)
    host.test:SetPoint("BOTTOM", host.previewTitle, "BOTTOM", 0, -2)
    host.area = CreateFrame("Frame", nil, host.previewBox)
    host.area:SetPoint("TOPLEFT", host.previewBox, "TOPLEFT", SIDE_PAD, -36)
    host.area:SetPoint("BOTTOMRIGHT", host.previewBox, "BOTTOMRIGHT", -SIDE_PAD, SIDE_PAD)
    host.sample = np.CreateSample(host.area, "pinned")
    host:SetScript("OnUpdate", DemoTick)
    -- a fresh Undo each time the settings window opens (the column shows with it)
    local column = host:GetParent()
    -- (not when it comes back from a test: the changes before the test can still be undone)
    if column then column:HookScript("OnShow", function() if not PIN.fromTest then PIN.snap = {} end end) end
end

-- the Plate Types rows, full width under the box's title; returns the y under the last one
local function PlaceTypes(host, y)
    local box, np = host.editBox, NP()
    for i, b in ipairs(host.unitGroup.cells) do
        b:ClearAllPoints()
        b:SetPoint("TOPLEFT", box, "TOPLEFT", SIDE_PAD - 6, y - (i - 1) * (CELL_H + 4 + CELL_GAP))
        b:SetPoint("RIGHT", box, "RIGHT", -SIDE_PAD + 6, 0)
        b.on = b.key == PIN.kind
        b.preset:SetText(np and np.PresetOf and Named(PRESETS, np.PresetOf(b.key)) or "")
        PaintType(b)
    end
    return y - #host.unitGroup.cells * (CELL_H + 4 + CELL_GAP) + CELL_GAP
end

DrawSide = function()
    local host = PIN.host
    local np = NP()
    if not (host and host:IsVisible() and np and np.CreateSample) then return end
    if not host.editBox then Build(host, np) end
    -- Plate Types: one row per type under the title (Preset and Copy From are on the tabs' strip)
    local y = PlaceTypes(host, -36)
    host.editBox:SetHeight(-y + SIDE_PAD)
    -- Undo Changes: from the setup this type had when the window opened
    PIN.snap = PIN.snap or {}
    if not PIN.snap[PIN.kind] then PIN.snap[PIN.kind] = Setup(PIN.kind) end
    host.undo:SetEnabled(Changed(PIN.kind))
    local own = (S:GetPath("nameplates.types") or {})[PIN.kind]
    local default = np.C.DEFAULT_PRESET[PIN.kind] or "full"
    host.reset:SetEnabled((own and ((own.preset and own.preset ~= default) or own.custom)) and true or false)
    host.reset:SetWidth((host.reset:GetFontString():GetStringWidth() or 30) + 6)
    host.undo:SetWidth((host.undo:GetFontString():GetStringWidth() or 60) + 6)
    host.test:SetText(np.testing and L["Stop Testing"] or L["Test in Game"])
    host.test:SetWidth((host.test:GetFontString():GetStringWidth() or 60) + 6)
    -- the preview: everything this type's settings draw, plus the hovered row's state
    local states = {}
    for _, state in ipairs(STATES) do
        if Shows(state) then states[state] = true end
    end
    for k, v in pairs(PIN.hover or {}) do states[k] = v end
    local f = host.sample
    f.kind = PIN.kind
    f:SetScale(1)
    f:Show()
    local w, h = np.DrawSample(f, states)
    if not (w and h and w > 0 and h > 0) then return end
    local aw, ah = host.area:GetWidth(), host.area:GetHeight()
    local k = PIN.scale
    if aw and aw > 0 then k = math.min(k, aw / w) end
    if ah and ah > 0 then k = math.min(k, ah / h) end
    f:SetScale(k)
    f:ClearAllPoints()
    f:SetPoint("CENTER", host.area, "CENTER", 0, 0)
end
ns.NameplatesPinned = { Draw = DrawSide }

-- THE TABS' STRIP: under the tabs, the plate type the four type tabs change, in large text, with its Preset and Copy From; the
-- shared tabs say they change every type. While a friendly type is picked, its line is the red
-- instances note (no addon can touch friendly plates in instances).
-- The name and the boxes share the first row; the line has the second to itself, the strip's whole width.
local Strip = { ROW_Y = -14, LINE_Y = -29 }
Strip.PRESET_TIPS = {
    { "full", L["the whole plate: bar, level, cast bar and auras"] },
    { "compact", L["a slim bar without level, buffs, debuffs or crowd control"] },
    { "tiny", L["Simple without the cast bar"] },
    { "name", L["only the name"] },
    { "custom", L["your own setup. Change any setting and the preset turns to Custom."] },
}
function Strip.Build(host, np)
    local name = host:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    name:SetPoint("LEFT", host, "TOPLEFT", 10, Strip.ROW_Y)
    name:SetJustifyH("LEFT")
    host.name = name
    local line = host:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    line:SetPoint("TOPLEFT", host, "TOPLEFT", 10, Strip.LINE_Y)
    line:SetPoint("TOPRIGHT", host, "TOPRIGHT", -8, Strip.LINE_Y)
    line:SetJustifyH("LEFT")
    host.line = line
    local function Drop()
        local dd = CreateFrame("DropdownButton", nil, host, "WowStyle2DropdownTemplate")
        if ns.SettingsPanel.BoxArrow then ns.SettingsPanel.BoxArrow(dd) end
        dd:SetWidth(130)
        return dd
    end
    local function Redraw()
        if np.Refresh then np:Refresh() end
        RefreshAll(DrawSide)
    end
    host.presetDrop = Drop()
    host.presetDrop:SetupMenu(function(_, root)
        for _, pr in ipairs(PRESETS) do
            -- (the short name: the type's own name stands beside it)
            root:CreateRadio(Named(PRESETS, pr[1]), function() return np.PresetOf(PIN.kind) == pr[1] end, function()
                np.SetPreset(PIN.kind, pr[1])
                Redraw()
            end)
        end
    end)
    -- what each preset gives, on hover (the strip has no row, so no info panel text)
    host.presetDrop:HookScript("OnEnter", function(self)
        ns.OwnGameTooltip(self, "ANCHOR_BOTTOM")
        GameTooltip:SetText(L["Preset"])
        for _, tip in ipairs(Strip.PRESET_TIPS) do
            GameTooltip:AddLine("|cffffd100" .. Named(PRESETS, tip[1]) .. ":|r " .. tip[2], 1, 1, 1, true)
        end
        GameTooltip:Show()
    end)
    host.presetDrop:HookScript("OnLeave", function() GameTooltip:Hide() end)
    -- Copy From: another type's whole setup onto this one (Undo Changes brings its own back); the box
    -- never holds a choice, it only does the copy
    host.copyDrop = Drop()
    if host.copyDrop.SetDefaultText then host.copyDrop:SetDefaultText(L["Pick a Type"]) end
    local function CopyFrom(from)
        np.CopyType(PIN.kind, from)
        Redraw()
    end
    host.copyDrop:SetupMenu(function(_, root)
        for _, k in ipairs(KINDS) do
            if k[1] ~= PIN.kind then root:CreateButton(k[2], function() CopyFrom(k[1]) end) end
        end
    end)
    -- each with its name in front (the boxes alone don't say what they do)
    local function Tag(text, dd)
        local tag = host:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
        tag:SetText(text)
        tag:SetPoint("RIGHT", dd, "LEFT", -6, 0)
        return tag
    end
    host.copyDrop:SetPoint("RIGHT", host, "TOPRIGHT", -8, Strip.ROW_Y)
    host.copyTag = Tag(L["Copy From"], host.copyDrop)
    host.presetDrop:SetPoint("RIGHT", host.copyTag, "LEFT", -16, 0)
    host.presetTag = Tag(L["Preset"], host.presetDrop)
    -- the name ends before the Preset label (a long one is cut, never under the boxes)
    host.name:SetPoint("RIGHT", host.presetTag, "LEFT", -12, 0)
    host.name:SetWordWrap(false)
    host.line:SetWordWrap(false)
    -- the Gamepad UI: FlareUI's plain list in place of Blizzard's menu
    if ns.PadNav and ns.PadNav.GuardDropdown then
        ns.PadNav.GuardDropdown(host.copyDrop, function()
            local list = {}
            for _, k in ipairs(KINDS) do
                if k[1] ~= PIN.kind then
                    list[#list + 1] = { text = k[2], checked = function() return false end, pick = function() CopyFrom(k[1]) end }
                end
            end
            return list
        end)
        ns.PadNav.GuardDropdown(host.presetDrop, function()
            local list = {}
            for _, pr in ipairs(PRESETS) do
                list[#list + 1] = { text = Named(PRESETS, pr[1]), checked = function() return np.PresetOf(PIN.kind) == pr[1] end,
                    pick = function() np.SetPreset(PIN.kind, pr[1]); Redraw() end }
            end
            return list
        end)
    end
end
function Strip.Show(host, _, tabKey)
    local np = NP()
    if not np then return end
    if not host.name then Strip.Build(host, np) end
    PIN.strip = host
    local shared = SHARED_TABS[tabKey] and true or false
    local friendly = FRIENDLY_KINDS[PIN.kind] or false
    host.name:SetText(shared and L["All Nameplates"] or Named(KINDS, PIN.kind))
    if shared then
        host.line:SetText(L["These tabs change every plate type."])
        host.line:SetTextColor(0.72, 0.70, 0.66)
    elseif friendly then
        host.line:SetText(L["In dungeons and raids, the game keeps its own friendly plates."])
        host.line:SetTextColor(1, 0.25, 0.25)
    else
        host.line:SetText(L["You're editing this plate type."])
        host.line:SetTextColor(0.72, 0.70, 0.66)
    end
    host.presetDrop:SetShown(not shared)
    host.copyDrop:SetShown(not shared)
    host.presetTag:SetShown(not shared)
    host.copyTag:SetShown(not shared)
    if not shared then
        host.presetDrop:GenerateMenu()
        host.copyDrop:GenerateMenu()
    end
end
ns.NameplatesPinned.Strip = Strip

-- Test in Game: the settings window steps aside for a single Stop Testing button in the middle of the
-- screen; the test runs until it is pressed, then the window comes back on this page
function ns.NameplatesPinned.StartTest()
    local np = NP()
    if not np then return end
    local stop = PIN.stopButton
    if not stop then
        stop = CreateFrame("Button", nil, UIParent, "UIPanelButtonTemplate")
        stop:SetSize(180, 34)
        stop:SetPoint("CENTER", UIParent, "CENTER", 0, 0)
        stop:SetFrameStrata("DIALOG")
        stop:SetText(L["Stop Testing"])
        stop:SetScript("OnClick", function(self)
            self:Hide()
            np.TestMode(false)
            PIN.fromTest = true
            if ns.SettingsPanel then ns.SettingsPanel:Open("np") end
            PIN.fromTest = nil
        end)
        stop:Hide()
        PIN.stopButton = stop
    end
    np.TestMode(true, PIN.kind, true)
    if ns.SettingsPanel then ns.SettingsPanel:Hide() end
    stop:Show()
end
local STATE_ROWS = { ["np.plateState"] = true, ["np.stateScale"] = true, ["np.stateAlpha"] = true }
function ns.NameplatesPinned.Hover(key)
    local want = key and HOVER[key] or nil
    -- (the state rows show the target plate while Targeted is picked)
    if key and STATE_ROWS[key] and PIN.plateState == "target" then want = HOVER["np.targetScale"] end
    if want == PIN.hover then return end
    PIN.hover = want
    DrawSide()
end

local function TabLabel(name) return rawget(L, name .. " (tab)") end
S:Module{ key = "np", group = "combat", order = 5,   -- (first in Combat)
    enabled = "nameplates.enabled",
    -- another nameplate addon in charge: FlareUI's plates stay off and the page says why (Compat.lua)
    banner = function()
        local other = ns.Nameplates and ns.Nameplates.OtherAddon and ns.Nameplates.OtherAddon()
        if type(other) == "string" then return S:ModuleText("np", "banner"):format(other) end
        if other then return S:ModuleText("np", "banner2") end
    end,
    -- (Targeting sits next to Visibility; it, Visibility and Fonts are shared by every type)
    -- two groups with a label each: the tabs that change only the unit
    -- type picked in Plate Setup, then the ones every plate shares (Panel.lua UpdateHeader, groupLabel)
    -- (label: a language's own shorter word for the tab, where the full one doesn't fit the row: ruRU)
    -- (the "extras" tab is Threat & Icons: the key stays)
    tabs = { { key = "style", groupLabel = L["This Plate Type"], label = TabLabel("Plate") }, { key = "extras", label = TabLabel("Threat & Icons") },
             { key = "cast", label = TabLabel("Cast Bar") }, { key = "auras" },
             { key = "targeting", groupLabel = L["All Nameplates"], label = TabLabel("Targeting") }, { key = "visibility" }, { key = "fonts" } },
    -- the strip under the tabs names what the rows change: the picked type, or every type
    tabStrip = { height = 44, show = function(host, module, tab) Strip.Show(host, module, tab) end },
    sidePanel = {
        -- Plate Setup and Live Preview at the bottom; the text box gets the rest
        height = 360,   -- (Plate Types' rows and the Live Preview)
        show = function(host)
            PIN.host = host
            DrawSide()
            C_Timer.After(0, DrawSide)   -- (again once the column is laid out)
        end,
        hover = function(key) ns.NameplatesPinned.Hover(key) end,
        -- shown while no setting is under the mouse
        idle = { L["How It Works"], L["* Pick the plate type to change in Plate Types: friendly or enemy players, NPCs and minions (pets, totems and guardians), or Minor Enemy (minor mobs).\n* The first four tabs change that plate type. Pick its Preset at their top; change any setting and it becomes Custom.\n* Live Preview shows everything the plate can show. Test in Game puts it on the plates around you."] },
    } }

-- the default preset's value of a per-type setting (what Reset brings back)
local function TypeDefault(key)
    local np = NP()
    if not (np and np.PresetValue) then return nil end
    return np.PresetValue(np.C.DEFAULT_PRESET[PIN.kind] or "full", key, PIN.kind)
end
-- NAME ONLY MODE greys nothing: Show Whole Plate gives a
-- Name Only plate its bar back, so every row stays something the player may want to set
-- the Visibility tab is Blizzard's own nameplate settings, and In Combat keeps
-- working with the module off: its rows stay usable then, so it can be switched back. Only these
-- two act on FlareUI's plates alone.
local FLAREUI_ONLY = { ["np.enemyTypes"] = true, ["np.clampTarget"] = true }
local function Row(def)
    def.apply = def.apply or Refresh
    if def.tab == "visibility" and not FLAREUI_ONLY[def.key] and def.ignoreModule == nil then def.ignoreModule = true end
    if def.path and not def.path:find("%.") then
        local np = NP()
        local key = def.path
        if np and np.C and np.C.TYPE_KEYS[key] then
            -- a per-type setting: the type picked on the strip (a change makes its preset Custom)
            def.path = nil
            def.get = function() return np.TypeDB(PIN.kind)[key] end
            def.set = function(v) np.TypeSet(PIN.kind, key, v) end
            def.resetValue = def.resetValue or function() return TypeDefault(key) end
        else
            def.path = "nameplates." .. key
        end
    end
    return S:Row(def)
end
local function Steps(from, to, step, fmt)
    local list = {}
    for v = from, to + step / 2, step do
        local value = math.floor(v * 100 + 0.5) / 100
        list[#list + 1] = { value, fmt and fmt(value) or tostring(value) }
    end
    return list
end

-- PLATE (tab key "style"): how the plate is built - its look, size, level, bar text and health colour
-- Bar Texture: the unit frames' list (FlareUI's bars, a divider, Shared Media)
local function Textures()
    local list = {}
    local values = ns.UnitFrames and ns.UnitFrames.Kit and ns.UnitFrames.Kit.BuildTextureValues
    local made = values and values()
    if type(made) == "function" then made = made() end
    for _, v in ipairs(made or {}) do
        if v.isDivider then list[#list + 1] = { divider = true }
        elseif v.value then list[#list + 1] = { v.value, v.text } end
    end
    return list
end
-- FRAME: size and background first, then texture, border and level
-- Scale (per type, 100%): the whole plate, its text and auras too, under the target scale
Row{ key = "np.typeScale", kind = "range", path = "typeScale", choices = Steps(50, 150, 5, function(v) return v .. "%" end),
    tab = "style", section = "np.frameSection" }
Row{ key = "np.width", kind = "range", path = "width", choices = Steps(50, 240, 10), tab = "style", section = "np.frameSection" }
-- (down to 5) a slim bar with no text in it; up to 50, big screens
Row{ key = "np.height", kind = "range", path = "height", choices = Steps(5, 50, 1), tab = "style", section = "np.frameSection" }
Row{ key = "np.bgOpacity", kind = "range", path = "bgOpacity", choices = Steps(0, 100, 5, function(v) return v .. "%" end), tab = "style", section = "np.frameSection" }
Row{ key = "np.texture", kind = "choice", path = "texture", choices = Textures, tab = "style", section = "np.frameSection" }
-- Border: None, FlareUI Thin and Thick (the "FlareUI Frames" and "FlareUI Thick" art), Shared Media
local function Borders()
    local list = { { "None", L["None"] }, { "FlareUI Frames", L["FlareUI Thin"] }, { "FlareUI Thick", L["FlareUI Thick"] } }
    local skip = { ["FlareUI Thin"] = true, ["FlareUI Frames"] = true, ["FlareUI Thick"] = true }
    local others = {}
    for _, name in ipairs(ns.AddonMedia and ns.AddonMedia("border") or {}) do
        if not skip[name] then others[#others + 1] = name end
    end
    if #others > 0 then
        list[#list + 1] = { divider = true }
        for _, name in ipairs(others) do list[#list + 1] = { name, name } end
    end
    return list
end
Row{ key = "np.border", kind = "choice", path = "border", choices = Borders, tab = "style", section = "np.frameSection" }
-- Level: Off · Box · Disc · Follow Name, then under a line its side, Left or Right (a radio
-- pair every choice keeps, as Threat Text's). Two saved settings, both per unit type: level, levelSide.
-- Follow Name on the Right puts the level after the name.
local LEVEL_SPEC = { exclusive = { "off", "box", "disc", "name" }, tokens = {}, empty = "off",
    keep = { left = true, right = true }, rivals = { left = "right", right = "left" } }
local function LevelValue(mode, side)
    if mode == "ring" then mode = "disc" end   -- (an old "ring" pick reads as Disc)
    return (mode or "box") .. "," .. (side == "right" and "right" or "left")
end
local function LevelDB()
    local np = NP()
    return np and np.TypeDB(PIN.kind) or {}
end
Row{ key = "np.level", kind = "dropdown", toggles = LEVEL_SPEC, tab = "style", section = "np.frameSection",
    choices = { "off", "box", "disc", "name", { divider = true }, "left", "right" },
    get = function() local db = LevelDB() return LevelValue(db.level, db.levelSide) end,
    set = function(value)
        local np = NP()
        if not np then return end
        local mode, kept = ns.Conditions.SplitKeep(value, LEVEL_SPEC)
        local side
        for _, token in ipairs(kept) do side = token end
        np.TypeSet(PIN.kind, "level", mode)
        if side then np.TypeSet(PIN.kind, "levelSide", side) end
    end,
    resetValue = function() return LevelValue(TypeDefault("level"), TypeDefault("levelSide")) end }
-- Class Icon (players' types only; Off · Left · Right): a round class icon beside the bar, past the level
-- when both sit on the same side
Row{ key = "np.classIcon", kind = "choice", choices = { "off", "left", "right" }, tab = "style", section = "np.frameSection",
    get = function() local v = LevelDB().classIcon return (v == "left" or v == "right") and v or "off" end,
    set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, "classIcon", v) end end,
    resetValue = function() return TypeDefault("classIcon") or "off" end,
    hidden = function() return not (PIN.kind == "enemyPlayer" or PIN.kind == "friendlyPlayer") end }
-- LOOK: Bar Effects, Colour By (how the bar is coloured) and every colour the plates paint
-- Bar Effects: the unit frames' three, ticked together (each its own saved switch)
local EFFECTS = { { "animations", "smoothBars" }, { "glow", "edgeGlow" }, { "trail", "damageTrail" } }
Row{ key = "np.barEffects", kind = "dropdown", tab = "style", section = "np.look",
    choices = { "none", { divider = true }, "animations", "glow", "trail" },
    toggles = { exclusive = { "none" }, tokens = { "animations", "glow", "trail" }, empty = "none" },
    get = function()
        local list = {}
        for _, e in ipairs(EFFECTS) do
            if TV(e[2]) then list[#list + 1] = e[1] end
        end
        return #list > 0 and table.concat(list, ",") or "none"
    end,
    set = function(value)
        local on = {}
        for token in tostring(value or ""):gmatch("[^,]+") do on[token] = true end
        -- the type's own, as every row on this tab
        local np = NP()
        for _, e in ipairs(EFFECTS) do if np then np.TypeSet(PIN.kind, e[2], on[e[1]] and true or false) end end
    end,
    resetValue = function() return "none" end }
Row{ key = "np.healthColor", kind = "choice", path = "healthColor", choices = { "off", "reaction", "class", "health" }, tab = "style", section = "np.look" }
-- every colour the plates paint, in the colour window (Settings/ColorPicker.lua "np")
Row{ key = "np.pickColors", kind = "button", buttonText = L["Pick Your Colours"], tab = "style", section = "np.look", lead = true,
    apply = function() if ns.ColorPicker then ns.ColorPicker.Open("np") end end }
-- Bar text: Left, Middle and Right inside the bar, the unit frames' Health Text items, in the order
-- ticked. First Name stands alone in its slot (ticking it clears the numbers; a number clears it).
-- One dropdown, as on the unit frames: Left, Middle and Right submenus of ticks, numbered in the
-- order ticked; the box sums the three up. The row's value is the three slots in one string,
-- "left=firstname;middle=;right=value,max" (what Reset compares and writes back).
local BAR_SLOTS = { "left", "middle", "right" }
local function TextSlotsNow()
    local np = NP()
    return (np and np.TextSlots) and np.TextSlots(np.TypeDB(PIN.kind)) or { left = {}, middle = {}, right = {} }
end
local function EncodeSlots(all)
    local parts = {}
    for i, slot in ipairs(BAR_SLOTS) do
        parts[i] = slot .. "=" .. table.concat((ns.BarText.Ordered(all[slot] or {})), ",")
    end
    return table.concat(parts, ";")
end
Row{ key = "np.barText", kind = "dropdown", tab = "style", section = "np.health",
    choices = { "none", { divider = true }, "firstname", "lastname", "fullname", "percent", "value", "max", "lost" },
    slots = { { key = "left", text = L["Left"] }, { key = "middle", text = L["Centre"] }, { key = "right", text = L["Right"] } },
    slotTicked = function(slot, value)
        local set = TextSlotsNow()[slot]
        if value == "none" then return next(set) == nil end
        return set[value] and true or false
    end,
    slotPlace = function(slot, value)
        local set = TextSlotsNow()[slot]
        local _, n = ns.BarText.Ordered(set)
        return n > 1 and ns.BarText.Place(set, value) or nil
    end,
    -- the new value after a tick: None empties the slot; the name stands alone (ticking it clears
    -- the numbers, a number clears it); a new number goes last, an untick closes the gap
    slotToggle = function(slot, value)
        local all = TextSlotsNow()
        local out = { left = all.left, middle = all.middle, right = all.right }
        local list, n = ns.BarText.Ordered(all[slot])
        local set = {}
        if ns.BarText.NAMES[value] then
            -- one name at a time: First, Full and Last Name replace each other and the numbers
            if not all[slot][value] then set = { [value] = 1 } end
        elseif value ~= "none" then
            local k = 0
            for i = 1, n do
                local item = list[i]
                if not ns.BarText.NAMES[item] and item ~= value then k = k + 1; set[item] = k end
            end
            if not all[slot][value] then set[value] = k + 1 end
        end
        out[slot] = set
        return EncodeSlots(out)
    end,
    boxText = function() return ns.BarText.Summary(TextSlotsNow()) end,
    get = function() return EncodeSlots(TextSlotsNow()) end,
    set = function(value)
        local np = NP()
        if not np then return end
        local health = { left = {}, middle = {}, right = {} }
        for slot, items in tostring(value or ""):gmatch("(%a+)=([^;]*)") do
            if health[slot] then
                local n = 0
                for item in items:gmatch("[^,]+") do n = n + 1; health[slot][item] = n end
            end
        end
        np.TypeSet(PIN.kind, "barText", { health = health })
    end,
    resetValue = function()
        local default = TypeDefault("barText")
        if default and default.health then
            local h = default.health
            return EncodeSlots({ left = h.left or {}, middle = h.middle or {}, right = h.right or {} })
        end
        local np = NP()
        local right = np and np.BlizzardHealthDefault and np.BlizzardHealthDefault() or {}
        return EncodeSlots({ left = { firstname = true }, middle = {}, right = right })
    end }
-- Name Colour (per type, Off): Off · Reaction · Class & Reaction · Same as Bar. It replaces
-- Colour Names by Class: that switch on reads as Class & Reaction (NP.NameColorMode), and is cleared on a pick
Row{ key = "np.nameColor", kind = "choice", choices = { "off", "reaction", "class", "bar" }, tab = "style", section = "np.health",
    get = function() local np = NP() return np and np.NameColorMode(np.TypeDB(PIN.kind)) or "off" end,
    set = function(v)
        local np = NP()
        if not np then return end
        np.TypeSet(PIN.kind, "nameColor", v)
        np.TypeSet(PIN.kind, "nameClassColor", nil)
    end,
    resetValue = function() return "off" end }
Row{ key = "np.hideTextAtFull", path = "hideTextAtFull", tab = "style", section = "np.health" }
Row{ key = "np.textOnTarget", path = "textOnTarget", tab = "style", section = "np.health" }
-- NAMES ABOVE PLATE: as the unit frames' Name Above Frames, per type (Nameplates.lua
-- NP.LayoutNameAbove); saved as "<slot>:<firstname|fullname|lastname>", nothing for Off
Row{ key = "np.nameAbove", kind = "choice", tab = "style", section = "np.health",
    choices = { "off", "left:firstname", "left:lastname", "left:fullname", "middle:firstname", "middle:lastname", "middle:fullname",
                "right:firstname", "right:lastname", "right:fullname" },
    get = function() local np = NP() return np and np.NameAbovePick(np.TypeDB(PIN.kind)) and TV("nameAbove") or "off" end,
    set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, "nameAbove", v) end end,
    resetValue = function() return TypeDefault("nameAbove") or "off" end,
    disabled = function() return TV("plate") == "hidden" end }

-- NAME ONLY MODE: the switch (the type's Plate: Name Only, as the Name Only preset), the name's
-- size, and which types get their whole plate back in a fight (shared: one list of types)
local function NameOnlyOff() return TV("plate") ~= "name" end
Row{ key = "np.nameOnlyMode", tab = "style", section = "np.nameOnlySection", lead = true,
    get = function() return TV("plate") == "name" end,
    set = function(on) local np = NP() if np then np.TypeSet(PIN.kind, "plate", on and "name" or "bar") end end,
    resetValue = function() return TypeDefault("plate") == "name" end,
    apply = function() Refresh() if ns.SettingsPanel and ns.SettingsPanel.Refresh then ns.SettingsPanel:Refresh() end end }
Row{ key = "np.nameOnlySize", kind = "range", path = "nameOnlySize", choices = Steps(50, 200, 10, function(v) return v .. "%" end),
    tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode" }
-- Show Name (per type): a Name Only plate's player names, First, Full or Last (saved
-- false, true or "lastname")
-- players only: NPCs have one name, so it would do nothing there
Row{ key = "np.nameOnlyFull", kind = "choice", tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode",
    choices = { "firstname", "lastname", "fullname" },
    get = function()
        local v = TV("nameOnlyFull")
        return v == "lastname" and "lastname" or (v == false and "firstname") or "fullname"
    end,
    set = function(v)
        local np = NP()
        if np then np.TypeSet(PIN.kind, "nameOnlyFull", ns.BarText.FullOf(v)) end
    end,
    resetValue = function() return "fullname" end,
    hidden = function() return not (PIN.kind == "enemyPlayer" or PIN.kind == "friendlyPlayer") end }
-- Colour Guild Members (Friendly Player only, off): a full row, as it shows on one type alone
Row{ key = "np.guildColor", path = "guildColor", tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode",
    hidden = function() return PIN.kind ~= "friendlyPlayer" end }
-- Under the Name: the old Show Titles (every type; on for NPC types, off for players and Minor:
-- Nameplates.lua NP.TitlesOn) and Show Guild Name (the player types only: NPCs have no guild) as toggles
local function PlayerKind() return PIN.kind == "enemyPlayer" or PIN.kind == "friendlyPlayer" end
local function TitlesDefault() return PIN.kind == "friendlyNpc" or PIN.kind == "enemyNpc" end
local UNDER_SPEC = { exclusive = { "none" }, tokens = { "title", "guild" }, empty = "none" }
Row{ key = "np.underName", kind = "dropdown", tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode",
    toggles = UNDER_SPEC,
    choices = function()
        if PlayerKind() then return { "none", { divider = true }, "title", "guild" } end
        return { "none", { divider = true }, "title" }
    end,
    get = function()
        local list = {}
        local titles = TV("showTitles")
        if titles == nil then titles = TitlesDefault() end
        if titles then list[#list + 1] = "title" end
        if PlayerKind() and TV("showGuild") then list[#list + 1] = "guild" end
        return #list > 0 and table.concat(list, ",") or "none"
    end,
    set = function(v)
        local np = NP()
        if not np then return end
        local on = ns.Conditions.Set(v, UNDER_SPEC)
        np.TypeSet(PIN.kind, "showTitles", on.title and true or false)
        if PlayerKind() then np.TypeSet(PIN.kind, "showGuild", on.guild and true or false) end
    end,
    resetValue = function()
        local titles = TypeDefault("showTitles")
        if titles == nil then titles = TitlesDefault() end
        return titles and "title" or "none"
    end }
-- Show Level (off)
Row{ key = "np.nameOnlyLevel", path = "nameOnlyLevel", tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode" }
-- Show Whole Plate: when this type leaves Name Only Mode. Per type, in this section: On Your Target
-- (the type's own nameOnlyTarget switch, once Show Target's Plate), When You Fight
-- (nameplates.combatPlates) and When It Fights (nameplates.fightingPlates), each saved as a list of types.
-- Outside Cities (nameplates.outsidePlates): while you are not resting (cities and inns count)
local WHOLE_LISTS = { you = "nameplates.combatPlates", it = "nameplates.fightingPlates", out = "nameplates.outsidePlates" }
local WHOLE_SPEC = { exclusive = { "none" }, tokens = { "target", "you", "it", "out" }, empty = "none" }
local function InList(path, kind, read)
    for token in tostring((read or S.GetPath)(S, path) or "none"):gmatch("[^,]+") do if token == kind then return true end end
    return false
end
local function SetInList(path, kind, on)
    local out = {}
    for token in tostring(S:GetPath(path) or "none"):gmatch("[^,]+") do
        if token ~= "none" and token ~= kind then out[#out + 1] = token end
    end
    if on then out[#out + 1] = kind end
    S:SetPath(path, #out > 0 and table.concat(out, ",") or "none")
end
local function WholeValue(type, read)
    local on = {}
    for _, token in ipairs(WHOLE_SPEC.tokens) do
        if token == "target" then
            if type("nameOnlyTarget") then on[#on + 1] = token end
        elseif InList(WHOLE_LISTS[token], PIN.kind, read) then on[#on + 1] = token end
    end
    return #on > 0 and table.concat(on, ",") or "none"
end
Row{ key = "np.wholePlate", kind = "dropdown", tab = "style", section = "np.nameOnlySection", disabled = NameOnlyOff, needs = "np.nameOnlyMode",
    toggles = WHOLE_SPEC, choices = { "none", { divider = true }, "target", "you", "it", "out" },
    get = function() return WholeValue(TV) end,
    set = function(v)
        local on, np = ns.Conditions.Set(v, WHOLE_SPEC), NP()
        for _, token in ipairs(WHOLE_SPEC.tokens) do
            if token == "target" then
                -- (written only when it changes: the lists are shared, and a type write makes the preset Custom)
                if np and (TV("nameOnlyTarget") and true or false) ~= (on.target or false) then
                    np.TypeSet(PIN.kind, "nameOnlyTarget", on.target and true or false)
                end
            else
                SetInList(WHOLE_LISTS[token], PIN.kind, on[token])
            end
        end
    end,
    resetValue = function() return WholeValue(TypeDefault, S.DefaultPath) end }

-- TARGETING: size and opacity in three states (no target, your target, the others while you have
-- one), out of range, and how your target stands out
local function Scales(from, to)
    return Steps(from, to, 0.05, function(v) return math.floor(v * 100 + 0.5) .. "%" end)
end
-- Opacity: 0% up to 100% in 5% steps (full on the right)
local function Fades()
    local list = {}
    for v = 0, 100, 5 do list[#list + 1] = { v / 100, v .. "%" } end
    return list
end
-- State picker: one state at a time (No Target, Targeted, Not Targeted), its Scale and Opacity below
-- (the pick itself isn't saved)
PIN.plateState = PIN.plateState or "none"
local STATE_KEYS = {
    none = { "noTargetScale", "noTargetAlpha" }, target = { "targetScale", "targetAlpha" },
    other = { "notTargetScale", "nonTargetAlpha" },
    -- Action Target: the plate Blizzard's action targeting picked; its own two rows, Off first
    soft = { "softTargetScale", "softTargetAlpha" },
}
local function StateRow(key, i, choices, soft)
    Row{ key = key, kind = "range", choices = choices, tab = "targeting", section = "np.scaleSection",
        get = function() return S:GetPath("nameplates." .. STATE_KEYS[PIN.plateState][i]) end,
        set = function(v) S:SetPath("nameplates." .. STATE_KEYS[PIN.plateState][i], v) end,
        resetValue = function() return S:DefaultPath("nameplates." .. STATE_KEYS[PIN.plateState][i]) end,
        hidden = function() return (PIN.plateState == "soft") ~= soft end }
end
Row{ key = "np.plateState", kind = "choice", choices = { "none", "target", "other", "soft" }, tab = "targeting", section = "np.scaleSection",
    get = function() return PIN.plateState end,
    set = function(v) PIN.plateState = STATE_KEYS[v] and v or "none" end,
    resetValue = function() return PIN.plateState end }
StateRow("np.stateScale", 1, Scales(0.5, 2), false)
StateRow("np.stateAlpha", 2, Fades(), false)
-- Off (0 / -1): the plate keeps the size and opacity it would have anyway
do
    local scales, fades = Scales(0.5, 2), Fades()
    table.insert(scales, 1, { 0, L["Off"] })
    table.insert(fades, 1, { -1, L["Off"] })
    StateRow("np.softScale", 1, scales, true)
    StateRow("np.softAlpha", 2, fades, true)
end
-- Fading: for every plate, whatever State is picked above
Row{ key = "np.rangeAlpha", kind = "range", path = "rangeAlpha", choices = Fades(), tab = "targeting", section = "np.fadeSection" }
-- Out of Sight: the game's own fade for units behind walls (FlareUI sets it once picked; before that
-- the slider shows the game's value)
Row{ key = "np.obscuredAlpha", kind = "range", choices = Fades(), tab = "targeting", section = "np.fadeSection",
    get = function()
        local db = S:GetPath("nameplates") or {}
        if db.obscuredAlpha then return db.obscuredAlpha end
        local v = tonumber(C_CVar.GetCVar("nameplateOccludedAlphaMult")) or 0.4
        return math.floor(v * 20 + 0.5) / 20   -- (the game's value, on the slider's 5% steps)
    end,
    set = function(v) S:SetPath("nameplates.obscuredAlpha", v) end,
    resetValue = function() return 0.4 end }
-- Arrow: Off or one of Blizzard's arrows, then under a line where they sit, Both Sides · Left · Right · Top
-- (a radio set every arrow keeps, as Level's side). Two shared saved settings: targetArrows, targetArrowSide
local ARROW_SIDES = { "both", "left", "right", "top" }
local ARROW_SPEC = { exclusive = { "off" }, tokens = {}, empty = "off", keep = { both = true, left = true, right = true, top = true } }
for _, a in ipairs(NP() and NP().C and NP().C.ARROW_ORDER or {}) do ARROW_SPEC.exclusive[#ARROW_SPEC.exclusive + 1] = a end
local function ArrowChoices()
    -- (Off and the sides by position in the copy: the arrows between them are named by the module)
    local names = S:Text("np.targetArrows", "choices") or {}
    local list = { { "off", names[1] or L["Off"] } }
    local np = NP()
    for _, a in ipairs(np and np.C.ARROW_ORDER or {}) do
        local art = np.C.ARROWS[a]
        -- (each pictured pointing right, as it does on the plate's left side)
        list[#list + 1] = { a, art[3], icon = { art[1], -np.C.ARROW_ANGLE[art[2]] } }
    end
    list[#list + 1] = { divider = true }
    for i, side in ipairs(ARROW_SIDES) do list[#list + 1] = { side, names[i + 1] or side } end
    return list
end
local function ArrowValue(art, side) return (art or "off") .. "," .. (side or "both") end
Row{ key = "np.targetArrows", kind = "dropdown", toggles = ARROW_SPEC, choices = ArrowChoices, tab = "targeting", section = "np.highlights",
    get = function() return ArrowValue(S:GetPath("nameplates.targetArrows"), S:GetPath("nameplates.targetArrowSide")) end,
    set = function(value)
        local art, kept = ns.Conditions.SplitKeep(value, ARROW_SPEC)
        -- a click on a new side adds it to the old one: the new one wins; unticking the side keeps it
        local was = S:GetPath("nameplates.targetArrowSide") or "both"
        local side = was
        for _, token in ipairs(kept) do if token ~= was then side = token end end
        S:SetPath("nameplates.targetArrows", art)
        S:SetPath("nameplates.targetArrowSide", side)
    end,
    resetValue = function()
        return ArrowValue(S:DefaultPath("nameplates.targetArrows"), S:DefaultPath("nameplates.targetArrowSide"))
    end }
-- Target Highlight: the three switches (targetBorder, on unless false; targetBarColor; targetGlow) as
-- toggles, the same control as Mouseover Highlight under it
local TARGET_HL = { { "border", "targetBorder" }, { "bar", "targetBarColor" }, { "glow", "targetGlow" } }
local TARGET_HL_SPEC = { exclusive = { "none" }, tokens = { "border", "bar", "glow" }, empty = "none" }
local function TargetHLOn(key)
    local v = S:GetPath("nameplates." .. key)
    if key == "targetBorder" then return v ~= false end
    return v and true or false
end
local function TargetHLValue(on)
    local list = {}
    for _, h in ipairs(TARGET_HL) do if on(h[2]) then list[#list + 1] = h[1] end end
    return #list > 0 and table.concat(list, ",") or "none"
end
Row{ key = "np.targetHighlight", kind = "dropdown", tab = "targeting", section = "np.highlights", toggles = TARGET_HL_SPEC,
    choices = { "none", { divider = true }, "border", "bar", "glow" },
    get = function() return TargetHLValue(TargetHLOn) end,
    set = function(v)
        local on = ns.Conditions.Set(v, TARGET_HL_SPEC)
        for _, h in ipairs(TARGET_HL) do S:SetPath("nameplates." .. h[2], on[h[1]] and true or false) end
    end,
    resetValue = function()
        return TargetHLValue(function(key)
            local d = S:DefaultPath("nameplates." .. key)
            if key == "targetBorder" then return d ~= false end
            return d and true or false
        end)
    end }
Row{ key = "np.colorFocus", path = "colorFocus", tab = "targeting", section = "np.highlights" }
-- Mouseover Highlight (shared): which parts light up under the mouse, Border and
-- Bar by default (Nameplates.lua NP.HoverParts)
Row{ key = "np.mouseoverHighlight", kind = "dropdown", tab = "targeting", section = "np.highlights",
    choices = { "none", { divider = true }, "border", "bar", "glow" },
    toggles = { exclusive = { "none" }, tokens = { "border", "bar", "glow" }, empty = "none" },
    get = function() return S:GetPath("nameplates.mouseoverHighlight") or "border,bar" end,
    set = function(v) S:SetPath("nameplates.mouseoverHighlight", v) Refresh() end,
    resetValue = function() return "border,bar" end }

-- THREAT & ICONS (tab key "extras"): what sits on top of the plate - icons, threat and the special colours
-- Elite & Rare on Friendly and Enemy NPC; Faction Icon in its place on Friendly and Enemy Player.
-- minions and Minor are never elite or rare: no row there (Friendly Minions is left with no Icons section)
local function OnPlayerType() return PIN.kind == "enemyPlayer" or PIN.kind == "friendlyPlayer" end
local function NeverRare() return PIN.kind ~= "enemyNpc" and PIN.kind ~= "friendlyNpc" end
Row{ key = "np.rarityIcon", path = "rarityIcon", tab = "extras", section = "np.marks", half = true, hidden = NeverRare }
-- Faction Icon: Off · All Players · Only Flagged for PvP; saved as true / false, or "pvp"
local function FactionChoice(v) return v == "pvp" and "pvp" or (v and "all") or "off" end
Row{ key = "np.factionIcon", kind = "choice", choices = { "off", "all", "pvp" }, tab = "extras", section = "np.marks",
    get = function() return FactionChoice(TV("factionIcon")) end,
    set = function(v)
        local np = NP()
        if np then np.TypeSet(PIN.kind, "factionIcon", v == "pvp" and "pvp" or v == "all") end
    end,
    resetValue = function() return FactionChoice(TypeDefault("factionIcon")) end,
    hidden = function() return not OnPlayerType() end }
-- Combo Points and Objective Icon (per type): the shared switch (nameplates.comboPoints, questMarks)
-- and the type's own; ticking one on turns the shared one on as well
local function TypeSwitch(path, key)
    return function()
        return (S:GetPath(path) and TV(key) ~= false) and true or false
    end, function(on)
        local np = NP()
        if on then S:SetPath(path, true) end
        if np then np.TypeSet(PIN.kind, key, on and true or false) end
    end
end
do
    local get, set = TypeSwitch("nameplates.comboPoints", "combo")
    -- friendly plates never carry combo points: both rows hidden on the friendly types
    local function Friendly() return FRIENDLY_KINDS[PIN.kind] or false end
    Row{ key = "np.comboPoints", tab = "extras", section = "np.marks", half = true, apply = Refresh,
        get = get, set = set, resetValue = function() return false end, hidden = Friendly }
    -- Combo Point Scale (per type, 100%: the size the plate's Width gives): right
    -- after the Combo Points switch, and hidden (not greyed) while it is off. rank 3.5: after the switches (3),
    -- of which Combo Points is the last added, as sliders (2) would otherwise go first
    Row{ key = "np.comboScale", kind = "range", choices = Steps(50, 200, 10, function(v) return v .. "%" end),
        tab = "extras", section = "np.marks", apply = Refresh, rank = 3.5, hidden = function() return Friendly() or not get() end,
        get = function() return TV("comboScale") or 100 end,
        set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, "comboScale", v) end end,
        resetValue = function() return 100 end }
end
-- Quest Marks: Icon (the saved quest switch, shared with Blizzard's plates, and the type's questIcon)
-- and Progress (questProgress; never set, it follows the icon: NP.QuestParts) as toggles, each on its
-- own. Players never carry quest objectives: the row hides on the two player types
-- the icon is one of a radio pair: Exclamation Mark or Objective Icon (the type's questStyle: a
-- sword to kill, a bag to loot); Progress under a line
-- nor do pets, totems and guardians of players: hidden on both minion types too
local function PlayerType() return PIN.kind == "enemyPlayer" or PIN.kind == "friendlyPlayer"
    or PIN.kind == "minion" or PIN.kind == "friendlyMinion" end
-- under a second line, their side: Left or Right, a radio pair kept by every choice (questSide; unpicked, the
-- side the level leaves free: NP.QuestSide), as Threat Text's
local QUEST_SPEC = { exclusive = { "none" }, tokens = { "mark", "objective", "progress" },
    rivals = { mark = "objective", objective = "mark", left = "right", right = "left" }, empty = "none",
    keep = { left = true, right = true } }
do
    local iconGet, iconSet = TypeSwitch("nameplates.questMarks", "questIcon")
    Row{ key = "np.questMarks", kind = "dropdown", tab = "extras", section = "np.marks", apply = Refresh, hidden = PlayerType,
        -- friendly NPCs are never kill or loot targets: no Objective Icon there (its sword and
        -- bag are all it draws; a saved one reads and draws as the Exclamation Mark)
        toggles = QUEST_SPEC, choices = function()
            if PIN.kind == "friendlyNpc" then
                -- (labels go by position in the copy: given here, as one is left out)
                local names = S:Text("np.questMarks", "choices") or {}
                return { { "none", names[1] }, { divider = true }, { "mark", names[2] }, { divider = true }, { "progress", names[4] },
                         { divider = true }, { "left", names[5] }, { "right", names[6] } }
            end
            return { "none", { divider = true }, "mark", "objective", { divider = true }, "progress", { divider = true }, "left", "right" }
        end,
        get = function()
            local list = {}
            if iconGet() then list[#list + 1] = TV("questStyle") == "objective" and PIN.kind ~= "friendlyNpc" and "objective" or "mark" end
            local v = TV("questProgress")
            if v == nil then v = iconGet() end
            if v then list[#list + 1] = "progress" end
            local np = NP()
            local side = np and np.QuestSide and np.QuestSide(np.TypeDB(PIN.kind)) or "right"
            return (#list > 0 and table.concat(list, ",") or "none") .. "," .. side
        end,
        set = function(value)
            local v, kept = ns.Conditions.SplitKeep(value, QUEST_SPEC)
            local on = ns.Conditions.Set(v, QUEST_SPEC)
            local side
            for _, token in ipairs(kept) do side = token end
            local np0 = NP()
            -- (the side the level leaves free is saved as no pick: it keeps following the level)
            if np0 and np0.QuestSide and side then
                np0.TypeSet(PIN.kind, "questSide", np0.QuestSide(np0.TypeDB(PIN.kind), nil, true) ~= side and side or nil)
            end
            iconSet((on.mark or on.objective) and true or false)
            local np = NP()
            if np and (on.mark or on.objective) then np.TypeSet(PIN.kind, "questStyle", on.objective and "objective" or "mark") end
            if np then np.TypeSet(PIN.kind, "questProgress", on.progress and true or false) end
        end,
        resetValue = function()
            local np = NP()
            local icon = S:DefaultPath("nameplates.questMarks") and TypeDefault("questIcon") ~= false
            local progress = TypeDefault("questProgress")
            if progress == nil then progress = icon end
            local v = icon and (TypeDefault("questStyle") == "objective" and PIN.kind ~= "friendlyNpc" and "objective" or "mark") or nil
            if progress then v = v and v .. ",progress" or "progress" end
            return (v or "none") .. "," .. (np and np.QuestSide and np.QuestSide(np.TypeDB(PIN.kind), nil, true) or "right")
        end }
end
Row{ key = "np.threat", kind = "choice", path = "threat", choices = { "off", "groups", "always" }, tab = "extras", section = "np.threatSection" }
Row{ key = "np.role", kind = "choice", path = "role", choices = { "auto", "tank", "damage" }, tab = "extras", section = "np.threatSection",
    apply = function()
        local np = NP()
        if np and np.UpdateRole then np.UpdateRole() end
        Refresh()
    end }
-- Threat Effects: Threat Glow, Aggro Flash and Threat Scale (each the type's own switch) as toggles
local THREAT_FX = { { "glow", "threatGlow" }, { "flash", "aggroFlash" }, { "scale", "threatScale" }, { "safe", "threatSafe" }, { "keep", "threatKeepHeld" } }
local THREAT_FX_SPEC = { exclusive = { "none" }, tokens = { "glow", "flash", "scale", "safe", "keep" }, empty = "none" }
local function TypeToggles(list, spec, defaults)
    return function()
        local on = {}
        for _, t in ipairs(list) do if TV(t[2]) then on[#on + 1] = t[1] end end
        return #on > 0 and table.concat(on, ",") or "none"
    end, function(v)
        local set, np = ns.Conditions.Set(v, spec), NP()
        if not np then return end
        for _, t in ipairs(list) do np.TypeSet(PIN.kind, t[2], set[t[1]] and true or false) end
    end, function()
        local on = {}
        for _, t in ipairs(list) do if TypeDefault(t[2]) then on[#on + 1] = t[1] end end
        return #on > 0 and table.concat(on, ",") or "none"
    end
end
do
    local get, set, reset = TypeToggles(THREAT_FX, THREAT_FX_SPEC)
    Row{ key = "np.threatEffects", kind = "dropdown", tab = "extras", section = "np.threatSection", toggles = THREAT_FX_SPEC,
        choices = { "none", { divider = true }, "glow", "flash", "scale", "safe", "keep" }, get = get, set = set, resetValue = reset }
end
-- (Always and Off are saved as true and false)
-- under a line, its side: Left or Right, a radio pair kept by every "when" choice (threatSide)
local THREAT_SPEC = { exclusive = { "off", "groups", "groupsPet", "instances", "always" }, tokens = {}, empty = "off",
    keep = { left = true, right = true }, rivals = { left = "right", right = "left" } }
local function ThreatValue(when, side)
    if when == true then when = "always" end
    return (when or "off") .. "," .. (side == "left" and "left" or "right")
end
Row{ key = "np.threatPercent", kind = "dropdown", toggles = THREAT_SPEC, tab = "extras", section = "np.threatSection",
    choices = { "off", "groups", "groupsPet", "instances", "always", { divider = true }, "left", "right" },
    get = function() return ThreatValue(TV("threatPercent"), TV("threatSide")) end,
    set = function(value)
        local np = NP()
        if not np then return end
        local when, kept = ns.Conditions.SplitKeep(value, THREAT_SPEC)
        local side
        for _, token in ipairs(kept) do side = token end
        if when == "always" then when = true elseif when == "off" then when = false end
        np.TypeSet(PIN.kind, "threatPercent", when)
        if side then np.TypeSet(PIN.kind, "threatSide", side) end
    end,
    resetValue = function() return ThreatValue(TypeDefault("threatPercent"), TypeDefault("threatSide")) end }
-- Special Colours: each a switch (its colour is picked in Pick Your Colours)
Row{ key = "np.execute", kind = "choice", path = "execute", choices = { "off", "auto", "20", "25", "30", "35" }, tab = "extras", section = "np.specialColors" }
-- Colour Mob Types: the four switches ticked in one dropdown (each its own saved switch), then under a
-- line Everywhere (the type's mobTypesWhere: "everywhere", else "instances"), a tick every pick keeps
local MOB_TYPES = { { "boss", "colorBoss" }, { "elite", "colorElite" }, { "caster", "colorCaster" }, { "trivial", "colorTrivial" } }
local MOB_SPEC = { exclusive = { "none" }, tokens = { "boss", "elite", "caster", "trivial" }, empty = "none", keep = { everywhere = true } }
local function MobValue(read)
    local list = {}
    for _, m in ipairs(MOB_TYPES) do
        if read(m[2]) then list[#list + 1] = m[1] end
    end
    if #list == 0 then list[1] = "none" end
    if read("mobTypesWhere") == "everywhere" then list[#list + 1] = "everywhere" end
    return table.concat(list, ",")
end
Row{ key = "np.mobTypes", kind = "dropdown", tab = "extras", section = "np.specialColors", toggles = MOB_SPEC,
    choices = { "none", { divider = true }, "boss", "elite", "caster", "trivial", { divider = true }, "everywhere" },
    get = function() return MobValue(TV) end,
    set = function(value)
        local np = NP()
        if not np then return end
        local rest, kept = ns.Conditions.SplitKeep(value, MOB_SPEC)
        local on = ns.Conditions.Set(rest, MOB_SPEC)
        -- (only what changed: each write makes the type's preset Custom)
        for _, m in ipairs(MOB_TYPES) do
            if (TV(m[2]) and true or false) ~= (on[m[1]] or false) then np.TypeSet(PIN.kind, m[2], on[m[1]] and true or false) end
        end
        local where = kept[1] == "everywhere" and "everywhere" or "instances"
        if (TV("mobTypesWhere") == "everywhere" and "everywhere" or "instances") ~= where then np.TypeSet(PIN.kind, "mobTypesWhere", where) end
    end,
    resetValue = function() return MobValue(TypeDefault) end }
-- Group Colours: Party (the old Group Colour's saved switch, groupColor) and Raid (raidColor, never set:
-- follows it) as toggles. They colour names, so they count in Name Only Mode too
local GROUP_SPEC = { exclusive = { "none" }, tokens = { "party", "raid" }, empty = "none" }
Row{ key = "np.groupColors", kind = "dropdown", tab = "extras", section = "np.specialColors", toggles = GROUP_SPEC,
    choices = { "none", { divider = true }, "party", "raid" },
    get = function()
        local list = {}
        if TV("groupColor") then list[#list + 1] = "party" end
        local raid = TV("raidColor")
        if raid == nil then raid = TV("groupColor") end
        if raid then list[#list + 1] = "raid" end
        return #list > 0 and table.concat(list, ",") or "none"
    end,
    set = function(v)
        local on, np = ns.Conditions.Set(v, GROUP_SPEC), NP()
        if not np then return end
        np.TypeSet(PIN.kind, "groupColor", on.party and true or false)
        np.TypeSet(PIN.kind, "raidColor", on.raid and true or false)
    end,
    resetValue = function() return "none" end }

-- CAST BAR: the switch alone, then its frame and how it behaves
local function NoCast() return not TV("castbar") end
Row{ key = "np.castbar", path = "castbar", tab = "cast", section = "np.castFrame", lead = true }
-- the cast bar's own Bar Texture and Border, above Cast Bar Height: FlareUI Dark
-- and FlareUI Thin by default, apart from the plate's (Nameplates.lua NP.CastTexture / NP.CastBorder)
Row{ key = "np.castTexture", kind = "choice", tab = "cast", section = "np.castFrame", disabled = NoCast, needs = "np.castbar",
    choices = Textures,
    get = function() return TV("castTexture") or "FlareUI Dark" end,
    set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, "castTexture", v) end end,
    resetValue = function() return "FlareUI Dark" end }
Row{ key = "np.castBorder", kind = "choice", tab = "cast", section = "np.castFrame", disabled = NoCast, needs = "np.castbar",
    choices = Borders,
    get = function() return TV("castBorder") or "FlareUI Frames" end,
    set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, "castBorder", v) end end,
    resetValue = function() return "FlareUI Frames" end }
Row{ key = "np.castHeight", kind = "range", path = "castHeight", choices = Steps(6, 40, 1), tab = "cast", section = "np.castFrame", disabled = NoCast, needs = "np.castbar" }
-- Show: Icon, Spell Timer, Edge Glow and Cast Target ticked in one dropdown, as the Edit Mode cast bars'
-- Show (each the type's own saved switch). Edge Glow is on for new players only (Core.lua ns.CastGlowOn)
do
    local SHOW = { { "icon", "castIcon" }, { "timer", "castTimer" }, { "glow", "castGlow" }, { "target", "castTarget" } }
    local SHOW_SPEC = { exclusive = { "none" }, tokens = { "icon", "timer", "glow", "target" }, empty = "none" }
    local function ShowValue(read)
        local on = {}
        for _, s in ipairs(SHOW) do
            if read(s[2]) then on[#on + 1] = s[1] end
        end
        return #on > 0 and table.concat(on, ",") or "none"
    end
    local function Now(key)
        if key == "castGlow" then return ns.CastGlowOn(TV("castGlow")) end
        return TV(key) and true or false
    end
    Row{ key = "np.castShow", kind = "dropdown", tab = "cast", section = "np.castFrame", disabled = NoCast, needs = "np.castbar", toggles = SHOW_SPEC,
        choices = { "none", { divider = true }, "icon", "timer", "glow", "target" },
        get = function() return ShowValue(Now) end,
        set = function(value)
            local on, np = ns.Conditions.Set(value, SHOW_SPEC), NP()
            if not np then return end
            -- (only what changed: each write makes the type's preset Custom)
            for _, s in ipairs(SHOW) do
                if Now(s[2]) ~= (on[s[1]] or false) then np.TypeSet(PIN.kind, s[2], on[s[1]] and true or false) end
            end
        end,
        resetValue = function()
            return ShowValue(function(key)
                if key == "castGlow" then return ns.CastGlowDefault() end
                return TypeDefault(key)
            end)
        end }
end
-- Kick Ready: Colour (kickReady) and Mark (castKickMark), each the type's own switch, as toggles
do
    local KICK = { { "colour", "kickReady" }, { "mark", "castKickMark" } }
    local KICK_SPEC = { exclusive = { "none" }, tokens = { "colour", "mark" }, empty = "none" }
    local get, set, reset = TypeToggles(KICK, KICK_SPEC)
    Row{ key = "np.kickReadyPick", kind = "dropdown", tab = "cast", section = "np.castBehaviour", toggles = KICK_SPEC,
        choices = { "none", { divider = true }, "colour", "mark" }, get = get, set = set, resetValue = reset, disabled = NoCast, needs = "np.castbar" }
end
Row{ key = "np.castTargetedFlash", path = "castTargetedFlash", tab = "cast", section = "np.castBehaviour", half = true, disabled = NoCast, needs = "np.castbar" }
Row{ key = "np.castImportant", path = "castImportant", tab = "cast", section = "np.castBehaviour", half = true, disabled = NoCast, needs = "np.castbar" }

-- AURAS
-- the unit frames' four aura look rows, the type's own
Row{ key = "np.auraStyle", kind = "choice", path = "auraStyle", choices = { "square", "round" }, tab = "auras", section = "np.auraLook" }
Row{ key = "np.auraSwipe", kind = "choice", path = "auraSwipe", choices = { "none", "icon", "border", "both" }, tab = "auras", section = "np.auraLook" }
Row{ key = "np.auraTimer", kind = "choice", path = "auraTimer", choices = { "none", "below", "bottom", "middle" }, tab = "auras", section = "np.auraLook" }
Row{ key = "np.auraTimerColor", path = "auraTimerColor", tab = "auras", section = "np.auraLook",
    disabled = function() return TV("auraTimer") == "none" end, needs = "np.auraTimer" }
-- Debuffs and Buffs: one dropdown each, Off or All, or filters ticked as toggles (every one
-- ticked must match: Nameplates.lua AuraLanes)
local function BuffsOff() return TV("buffs") == "off" end
local function DebuffsOff() return TV("debuffs") == "off" end
Row{ key = "np.buffs", kind = "dropdown", path = "buffs", tab = "auras", section = "np.buffSection",
    choices = { "off", "all", { divider = true }, "purge", "important", "mine" },
    toggles = { exclusive = { "off", "all" }, tokens = { "purge", "important", "mine" }, empty = "all" } }
-- as the unit frames' Hide Buffs
Row{ key = "np.hideBuffs", kind = "choice", path = "hideBuffs", choices = { "OFF", "PERMANENT", "900", "600", "300", "60" },
    tab = "auras", section = "np.buffSection", disabled = BuffsOff, needs = "np.buffs" }
Row{ key = "np.buffSize", kind = "range", path = "buffSize", choices = Steps(12, 50, 1), tab = "auras", section = "np.buffSection",
    disabled = BuffsOff, needs = "np.buffs" }
Row{ key = "np.buffMax", kind = "range", path = "buffMax", choices = Steps(1, 16, 1), tab = "auras", section = "np.buffSection",
    disabled = BuffsOff, needs = "np.buffs" }
Row{ key = "np.debuffs", kind = "dropdown", path = "debuffs", tab = "auras", section = "np.debuffSection",
    choices = { "off", "all", { divider = true }, "mine", "dispel" },
    toggles = { exclusive = { "off", "all" }, tokens = { "mine", "dispel" }, empty = "all" } }
-- Hide Debuffs: the same choices, in the Debuffs section where Hide Buffs sits in Buffs
Row{ key = "np.hideDebuffs", kind = "choice", path = "hideDebuffs", choices = { "OFF", "PERMANENT", "900", "600", "300", "60" },
    tab = "auras", section = "np.debuffSection", disabled = DebuffsOff, needs = "np.debuffs" }
Row{ key = "np.debuffSize", kind = "range", path = "debuffSize", choices = Steps(12, 50, 1), tab = "auras", section = "np.debuffSection",
    disabled = DebuffsOff, needs = "np.debuffs" }
Row{ key = "np.debuffMax", kind = "range", path = "debuffMax", choices = Steps(1, 16, 1), tab = "auras", section = "np.debuffSection",
    disabled = DebuffsOff, needs = "np.debuffs" }
-- Aura Positions: in the Auras look section, greyed until both Buffs and Debuffs are on
-- (Nameplates.lua NP.AuraStack)
Row{ key = "np.auraRows", kind = "choice", path = "auraRows", choices = { "one", "buffsTop", "debuffsTop" },
    tab = "auras", section = "np.auraLook",
    disabled = function() return BuffsOff() or DebuffsOff() end }
-- Aura Alignment: where a row with the whole width starts (greyed on One Line: there each has its half)
Row{ key = "np.auraAlign", kind = "choice", path = "auraAlign", choices = { "left", "center", "right" },
    tab = "auras", section = "np.auraLook",
    disabled = function() return TV("buffs") ~= "off" and TV("debuffs") ~= "off" and TV("auraRows") == "one" end }
-- Show (lead: everything else in the section needs one of them): Defensives (left of the plate) and Crowd
-- Control (right) as toggles, and under a line Swap Sides (ccSwap). Saved in the
-- defensives / cc switches
local BIG_SPEC = { exclusive = { "none" }, tokens = { "defensives", "cc", "swap" }, empty = "none" }
local BIG_KEYS = { defensives = "defensives", cc = "cc", swap = "ccSwap" }
local function BigValue(read)
    local on = {}
    for _, token in ipairs(BIG_SPEC.tokens) do if read(BIG_KEYS[token]) then on[#on + 1] = token end end
    return #on > 0 and table.concat(on, ",") or "none"
end
Row{ key = "np.bigAuras", kind = "dropdown", tab = "auras", section = "np.ccSection", lead = true, toggles = BIG_SPEC,
    choices = { "none", { divider = true }, "defensives", "cc", { divider = true }, "swap" },
    get = function() return BigValue(TV) end,
    set = function(v)
        local on, np = ns.Conditions.Set(v, BIG_SPEC), NP()
        if not np then return end
        for token, key in pairs(BIG_KEYS) do np.TypeSet(PIN.kind, key, on[token] and true or false) end
    end,
    resetValue = function() return BigValue(TypeDefault) end }
local function NoBigAuras() return not (TV("cc") or TV("defensives")) end
-- their own shape, swipe and timer; until picked they follow the Auras section's
local function BigAuraRow(key, path, follows, default, choices)
    Row{ key = key, kind = "choice", tab = "auras", section = "np.ccSection", choices = choices, disabled = NoBigAuras, needs = "np.bigAuras",
        get = function() return TV(path) or TV(follows) or default end,
        set = function(v) local np = NP() if np then np.TypeSet(PIN.kind, path, v) end end,
        resetValue = function() return TypeDefault(path) or TV(follows) or default end }
end
BigAuraRow("np.ccStyle", "ccStyle", "auraStyle", "square", { "square", "round" })
BigAuraRow("np.ccSwipe", "ccSwipe", "auraSwipe", "both", { "none", "icon", "border", "both" })
BigAuraRow("np.ccTimer", "ccTimer", "auraTimer", "none", { "none", "below", "bottom", "middle" })
Row{ key = "np.ccSize", kind = "range", path = "ccSize", choices = Steps(16, 60, 2), tab = "auras", section = "np.ccSection",
    disabled = NoBigAuras, needs = "np.bigAuras" }

-- VISIBILITY: Blizzard's own nameplate and name settings (the game saves them; not in a fight), in
-- three sections: which plates show and when, how they behave, and the names over heads
local function Locked() return InCombatLockdown() end
local function SetGameCVar(cvar, on)
    if NP() and NP().SetCVar then NP().SetCVar(cvar, on) elseif not InCombatLockdown() then SetCVar(cvar, on and "1" or "0") end
end
local function CombatRefresh() if NP() and NP().ApplyCombatShow then NP().ApplyCombatShow() end end
-- Show Enemy Plates / Show Friendly Plates: Off, Always, or Only in Combat. One choice over the
-- game's master switch and FlareUI's combat-only switch (NameplateExtras.lua holds the master off out of
-- combat, and keeps the player's own value to put back)
local function ShowRow(key, cvar, path)
    Row{ key = key, kind = "choice", choices = { "off", "always", "combat" }, tab = "visibility", section = "np.which",
        get = function()
            if S:GetPath(path) then return "combat" end
            return GetCVarBool(cvar) and "always" or "off"
        end,
        set = function(v)
            if InCombatLockdown() then return end
            S:SetPath(path, v == "combat")
            CombatRefresh()   -- (turning combat-only off puts the player's own value back first)
            if v ~= "combat" then SetGameCVar(cvar, v == "always") end
            -- Always means out of combat too: Blizzard's Always Show Nameplates goes on with it
            if v == "always" then SetGameCVar("nameplateShowAll", true) end
        end,
        resetValue = function() return "always" end,
        disabled = Locked, apply = function() end }
end
-- a toggle dropdown over several of the game's switches (None first)
local function SwitchesRow(key, section, list, setCVar)
    local tokens, choices = {}, { "none", { divider = true } }
    for _, e in ipairs(list) do tokens[#tokens + 1] = e[1]; choices[#choices + 1] = e[1] end
    Row{ key = key, kind = "dropdown", tab = "visibility", section = section, choices = choices,
        toggles = { exclusive = { "none" }, tokens = tokens, empty = "none" },
        get = function()
            local on = {}
            for _, e in ipairs(list) do if GetCVarBool(e[2]) then on[#on + 1] = e[1] end end
            return #on > 0 and table.concat(on, ",") or "none"
        end,
        set = function(value)
            if InCombatLockdown() then return end
            local on = {}
            for token in tostring(value or ""):gmatch("[^,]+") do on[token] = true end
            for _, e in ipairs(list) do
                if GetCVarBool(e[2]) ~= (on[e[1]] or false) then setCVar(e[2], on[e[1]] and true or false) end
            end
        end,
        disabled = Locked, apply = function() end }
end
-- PLATES
ShowRow("np.enemyShow", "nameplateShowEnemies", "nameplates.enemyInCombat")
-- Enemy Types: Players and NPCs too. The game has no switch for those two: they are FlareUI's
-- (nameplates.enemyPlayers / enemyNpcs, Nameplates.lua NP.UnitHidden); Minions and Minor are the game's
do
    local GAME = { minions = "nameplateShowEnemyMinions", minor = "nameplateShowEnemyMinus" }
    local OWN = { players = "nameplates.enemyPlayers", npcs = "nameplates.enemyNpcs" }
    local ORDER = { "players", "npcs", "minions", "minor" }
    local function On(token)
        if OWN[token] then return S:GetPath(OWN[token]) ~= false end
        return GetCVarBool(GAME[token])
    end
    Row{ key = "np.enemyTypes", kind = "dropdown", tab = "visibility", section = "np.which",
        choices = { "none", { divider = true }, "players", "npcs", "minions", "minor" },
        toggles = { exclusive = { "none" }, tokens = ORDER, empty = "none" },
        get = function()
            local on = {}
            for _, t in ipairs(ORDER) do if On(t) then on[#on + 1] = t end end
            return #on > 0 and table.concat(on, ",") or "none"
        end,
        set = function(value)
            if InCombatLockdown() then return end
            local want = {}
            for token in tostring(value or ""):gmatch("[^,]+") do want[token] = true end
            for _, t in ipairs(ORDER) do
                local v = want[t] or false
                if OWN[t] then S:SetPath(OWN[t], v)
                elseif GetCVarBool(GAME[t]) ~= v then SetGameCVar(GAME[t], v) end
            end
        end,
        resetValue = function() return "players,npcs" end,
        disabled = Locked, apply = Refresh }
end
-- Show Friendly Plates / Friendly Types: Forever has no master switch for friendly plates
-- (nameplateShowFriends does not exist), only the three type switches. Off = all three off, Always =
-- at least one on (Players when none is), In Combat = NameplateExtras.lua holds them at 0 out of a fight
-- and keeps the picks (NP.FriendlyHeld), which Friendly Types then reads and writes instead of the game's
do
    local T = NP() or {}
    local FRIENDLY = { "players", "npcs", "minions" }   -- in NP.FRIENDLY_CVARS order
    local function Picks() return (T.FriendlyChoice and T.FriendlyChoice()) or "000" end
    Row{ key = "np.friendlyShow", kind = "choice", choices = { "off", "always", "combat" }, tab = "visibility", section = "np.which",
        get = function()
            if S:GetPath("nameplates.friendlyInCombat") then return "combat" end
            return Picks() ~= "000" and "always" or "off"
        end,
        set = function(v)
            if InCombatLockdown() or not T.SetFriendlyChoice then return end
            local was = T.FriendlyChoice()   -- (before the refresh: it holds Players when nothing is picked)
            S:SetPath("nameplates.friendlyInCombat", v == "combat")
            CombatRefresh()   -- (turning combat-only off puts the player's picks back first; on holds them)
            -- (Off keeps the types picked, and Always or In Combat brings them back)
            local kept, now = ns.Tweaks.ForcedCVars("friendlyOff"), T.FriendlyChoice()
            if v == "off" then
                if now ~= "000" then kept.friendlyOff = now end
                T.SetFriendlyChoice("000")
            elseif was == "000" or now == "000" then
                T.SetFriendlyChoice(kept.friendlyOff or "100")
            end
            if v == "always" then SetGameCVar("nameplateShowAll", true) end   -- (as Show Enemy Plates)
        end,
        resetValue = function() return "always" end,
        disabled = Locked, apply = function() end }
    Row{ key = "np.friendlyTypes", kind = "dropdown", tab = "visibility", section = "np.which",
        choices = { "none", { divider = true }, "players", "npcs", "minions" },
        toggles = { exclusive = { "none" }, tokens = FRIENDLY, empty = "none" },
        get = function()
            local picks, on = Picks(), {}
            for i, t in ipairs(FRIENDLY) do if picks:sub(i, i) == "1" then on[#on + 1] = t end end
            return #on > 0 and table.concat(on, ",") or "none"
        end,
        set = function(value)
            if InCombatLockdown() or not T.SetFriendlyChoice then return end
            local want, picks = {}, ""
            for token in tostring(value or ""):gmatch("[^,]+") do want[token] = true end
            for _, t in ipairs(FRIENDLY) do picks = picks .. (want[t] and "1" or "0") end
            T.SetFriendlyChoice(picks)
        end,
        disabled = Locked, apply = function() end }
    -- (a game switch: the Nameplates module off, it still works, as In Combat)
    Row{ key = "np.friendlyCityHide", tab = "visibility", section = "np.which",
        get = function() return S:GetPath("nameplates.friendlyCityHide") and true or false end,
        set = function(on)
            if InCombatLockdown() then return end
            S:SetPath("nameplates.friendlyCityHide", on and true or false)
            CombatRefresh()
        end,
        disabled = Locked, apply = function() end }
end
-- (Always Show Plates, Blizzard's nameplateShowAll, has no switch here: with it off, Always shows plates
-- only in a fight, so Always in either Show row turns it on.)

-- BEHAVIOUR: Stacking and Click-Through, then the switches
local STACK = { enemy = 1, friendly = 2 }
local function StackOn(index)
    local ok, on = pcall(C_CVar.GetCVarBitfield, "nameplateStackingTypes", index)
    return ok and on and true or false
end
Row{ key = "np.stacking", kind = "dropdown", tab = "visibility", section = "np.platesBehaviour",
    choices = { "none", { divider = true }, "enemy", "friendly" },
    toggles = { exclusive = { "none" }, tokens = { "enemy", "friendly" }, empty = "none" },
    get = function()
        local list = {}
        if StackOn(STACK.enemy) then list[#list + 1] = "enemy" end
        if StackOn(STACK.friendly) then list[#list + 1] = "friendly" end
        return #list > 0 and table.concat(list, ",") or "none"
    end,
    set = function(value)
        if InCombatLockdown() then return end
        local on = {}
        for token in tostring(value or ""):gmatch("[^,]+") do on[token] = true end
        local mask = (on.enemy and 1 or 0) + (on.friendly and 2 or 0)
        pcall(CVarCallbackRegistry.SetCVarBitfieldMask, CVarCallbackRegistry, "nameplateStackingTypes", mask)
    end,
    disabled = Locked, apply = function() end }
-- Click-Through: the plate types that pass clicks on (Nameplates.lua NP.ClicksThrough)
do
    local kinds, choices = {}, { "none", { divider = true } }
    for i, e in ipairs(KINDS) do kinds[i] = e[1]; choices[#choices + 1] = e[1] end
    Row{ key = "np.clickThrough", kind = "dropdown", tab = "visibility", section = "np.platesBehaviour", choices = choices,
        toggles = { exclusive = { "none" }, tokens = kinds, empty = "none" },
        get = function() local np = NP() return np and np.ClickThroughTypes() or "none" end,
        set = function(v) S:SetPath("nameplates.clickThrough", v) end,
        resetValue = function() return "none" end }
end
-- Keep Target on Screen (on): your target's plate stays at the screen's edge when the unit is off it
Row{ key = "np.clampTarget", path = "clampTarget", tab = "visibility", section = "np.platesBehaviour", half = true,
    disabled = function() local np = NP() return not (np and np.ClampCVar and np.ClampCVar()) end }
Row{ key = "np.showOffscreen", tab = "visibility", section = "np.platesBehaviour", half = true,
    get = function() return GetCVarBool("nameplateShowOffscreen") end,
    set = function(on) SetGameCVar("nameplateShowOffscreen", on) end,
    disabled = Locked, apply = function() end }
-- (no Realm Names: Forever has no realms) Name Only While Unattackable, off (Nameplates.lua NP.Peaceful)
Row{ key = "np.peacefulNames", path = "peacefulNames", tab = "visibility", section = "np.platesBehaviour" }

-- WORLD NAMES: the names over units' heads (Blizzard's own switches)
local function SetNameCVar(cvar, on) if not InCombatLockdown() then SetCVar(cvar, on and "1" or "0") end end
-- NPC Names, as Blizzard's own dropdown (the same five settings)
local NPC_NAMES = {
    tracked = { UnitNameFriendlySpecialNPCName = "1", UnitNameNPC = "0", UnitNameHostleNPC = "0", UnitNameInteractiveNPC = "0", ShowQuestUnitCircles = "0" },
    hostile = { UnitNameFriendlySpecialNPCName = "1", UnitNameHostleNPC = "1", UnitNameInteractiveNPC = "0", UnitNameNPC = "0", ShowQuestUnitCircles = "1" },
    interactive = { UnitNameFriendlySpecialNPCName = "1", UnitNameHostleNPC = "1", UnitNameInteractiveNPC = "1", UnitNameNPC = "0", ShowQuestUnitCircles = "1" },
    all = { UnitNameFriendlySpecialNPCName = "0", UnitNameHostleNPC = "0", UnitNameInteractiveNPC = "0", UnitNameNPC = "1", ShowQuestUnitCircles = "1" },
    none = { UnitNameFriendlySpecialNPCName = "0", UnitNameHostleNPC = "0", UnitNameInteractiveNPC = "0", UnitNameNPC = "0", ShowQuestUnitCircles = "1" },
}
Row{ key = "np.npcNames", kind = "choice", tab = "visibility", section = "np.worldNames",
    choices = { "none", "tracked", "hostile", "interactive", "all" },
    get = function()
        if GetCVarBool("UnitNameNPC") then return "all" end
        local special, hostile = GetCVarBool("UnitNameFriendlySpecialNPCName"), GetCVarBool("UnitNameHostleNPC")
        if special and hostile and GetCVarBool("UnitNameInteractiveNPC") then return "interactive" end
        if special and hostile then return "hostile" end
        if special then return "tracked" end
        return "none"
    end,
    set = function(value)
        if InCombatLockdown() then return end
        for cvar, v in pairs(NPC_NAMES[value] or NPC_NAMES.none) do pcall(SetCVar, cvar, v) end
    end,
    disabled = Locked, apply = function() end }
SwitchesRow("np.playerNames", "np.worldNames", { { "own", "UnitNameOwn" }, { "friendly", "UnitNameFriendlyPlayerName" },
    { "enemy", "UnitNameEnemyPlayerName" } }, SetNameCVar)
SwitchesRow("np.minionNames", "np.worldNames", { { "friendly", "UnitNameFriendlyMinionName" }, { "enemy", "UnitNameEnemyMinionName" },
    { "critters", "UnitNameNonCombatCreatureName" } }, SetNameCVar)

-- FONTS
S:FontRows{ module = "np", tab = "fonts", section = "np.fonts", apply = Refresh, fonts = {
    { key = "name", path = "nameplates.nameFont" },
    { key = "nameOnly", path = "nameplates.nameOnlyFont" },
    { key = "health", path = "nameplates.healthFont" },
    { key = "level", path = "nameplates.levelFont" },
    { key = "quest", path = "nameplates.questFont" },
    { key = "cast", path = "nameplates.castFont" },
    { key = "auras", path = "nameplates.auraFont", autoSize = true },
    { key = "cc", path = "nameplates.ccFont", autoSize = true },
} }
