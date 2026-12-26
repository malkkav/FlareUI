local _, ns = ...
local L = ns.L
local S = ns.Settings

--------------------------------------------------
-- PROFILES
-- Switch, create, duplicate or delete a profile, and reset FlareUI. A profile switch asks for a
-- reload (Core.lua OnProfileChanged).
--------------------------------------------------
-- a trimmed, unused profile name or nil (SetProfile on an existing name would switch to it)
local function FreeName(text)
    text = text and strtrim(text) or ""
    if not ns.db then return nil end
    if text == "" then
        UIErrorsFrame:AddMessage(L["Type a name first."], 1, 0.1, 0.1)
        return nil
    end
    for _, name in ipairs(ns.db:GetProfiles() or {}) do
        if name == text then
            UIErrorsFrame:AddMessage(L["There's already a profile with that name."], 1, 0.1, 0.1)
            return nil
        end
    end
    return text
end

-- a name that can't be used: the same question again, with what was typed
local function AskNameAgain(key, textArg, from, typed)
    C_Timer.After(0, function() ns.ShowDialog(key, textArg, { from = from, typed = typed }) end)
end

-- Creates the profile p with an Edit Mode layout of its own, added by the reload that loads it
-- (ProfileLayout.lua). Where that can't be, it keeps the layout on screen, and so does the reload question.
local function CreateProfile(name, p)
    local db = ns.db
    local cant = not ns.PlanOwnLayout or ns.PlanOwnLayout(p, name)
    db.sv.profiles = db.sv.profiles or {}
    db.sv.profiles[name] = p
    ns.keepLayout, ns.layoutsFull = cant and true or nil, cant == "full" or nil
    db:SetProfile(name)
    ns.keepLayout, ns.layoutsFull = nil, nil
    -- nor does it offer to switch after the reload (a Switch there moved the Cooldown Manager and hid
    -- Action Bar 5, the other layout's)
    if cant and ns.PlayerGUID and ns.PlayerGUID() and ns.CharDB then ns.CharDB().offerLayout = nil end
end

-- New asks first: a copy of the profile in use (the Duplicate dialog) or FlareUI's defaults. Escape
-- doesn't answer it (it would pick defaults): either choice leads to a name dialog that can cancel.
ns.Dialogs["FLAREUI_NEW_PROFILE_FROM"] = {
    text = L["Start the new profile as a copy of |cffffff00%s|r, or from FlareUI's defaults?"],
    button1 = L["Copy"],
    button2 = L["Defaults"],
    OnAccept = function(data)
        if data and data.from then ns.ShowDialog("FLAREUI_DUPLICATE_PROFILE", data.from, data) end
    end,
    OnCancel = function() ns.ShowDialog("FLAREUI_NEW_PROFILE") end,
}

ns.Dialogs["FLAREUI_NEW_PROFILE"] = {
    text = L["Name the new profile. It starts from FlareUI's defaults, with every module off: turn them on in /fui, or type /fui tour."],
    button1 = L["Create"],
    button2 = L["Cancel"],
    hasEditBox = true,
    maxLetters = 32,
    editText = function(data) return data and data.typed or "" end,
    OnAccept = function(_, text)
        local name = FreeName(text)
        if not name then AskNameAgain("FLAREUI_NEW_PROFILE", nil, nil, text) return end
        CreateProfile(name, {})
    end,
    hideOnEscape = true,
}

-- the copy takes the current profile's settings and becomes current
ns.Dialogs["FLAREUI_DUPLICATE_PROFILE"] = {
    text = L["Name the copy of |cffffff00%s|r."],
    button1 = L["Duplicate"],
    button2 = L["Cancel"],
    hasEditBox = true,
    maxLetters = 32,
    editText = function(data) return data and data.typed or "" end,
    OnAccept = function(data, text)
        if not (data and data.from) then return end
        local typed = text
        text = FreeName(text)
        if not text then AskNameAgain("FLAREUI_DUPLICATE_PROFILE", data.from, data.from, typed) return end
        -- copy first, then switch once: switching to an empty profile and copying after left every module
        -- refreshing on defaults in between (and asked to reload twice)
        local db = ns.db
        local source = db.sv and db.sv.profiles and db.sv.profiles[data.from]
        if not source then return end
        local copy = CopyTable(source)
        copy.layoutPlan, copy.layoutTried = nil, nil
        CreateProfile(text, copy)
    end,
    hideOnEscape = true,
}

-- Renames the profile in use: its saved table moves to the new name, so nothing reloads. Every
-- character that chose the old name follows it.
ns.Dialogs["FLAREUI_RENAME_PROFILE"] = {
    text = L["Rename the profile |cffffff00%s|r."],
    button1 = L["Rename"],
    button2 = L["Cancel"],
    hasEditBox = true,
    maxLetters = 32,
    editText = function(data) return data and (data.typed or data.from) or "" end,
    OnAccept = function(data, text)
        local old = data and data.from
        local db = ns.db
        if not (old and db and db.sv and db.keys and db.keys.profile == old) then return end
        if text and strtrim(text) == old then return end
        local new = FreeName(text)
        if not new then AskNameAgain("FLAREUI_RENAME_PROFILE", old, old, text) return end
        local sv = db.sv
        sv.profiles = sv.profiles or {}
        sv.profiles[new], sv.profiles[old] = sv.profiles[old], nil
        db.keys.profile = new
        for key, name in pairs(sv.profileKeys or {}) do
            if name == old then sv.profileKeys[key] = new end
        end
        for _, entry in pairs(db.global and db.global.characters or {}) do
            if type(entry) == "table" and entry.profileName == old then entry.profileName = new end
        end
        if ns.SettingsPanel then ns.SettingsPanel:Refresh() end
    end,
    hideOnEscape = true,
}

ns.Dialogs["FLAREUI_DELETE_PROFILE"] = {
    text = L["Delete the profile |cffffff00%s|r?"],
    button1 = L["Delete"],
    button2 = L["Cancel"],
    OnAccept = function(data)
        if data and data.name and ns.db then
            if ns.KeepProfileCopies then ns.KeepProfileCopies(L["Delete"], { data.name }) end
            pcall(ns.db.DeleteProfile, ns.db, data.name, true)
        end
        if ns.SettingsPanel then ns.SettingsPanel:Refresh() end
    end,
    hideOnEscape = true,
    showAlert = true,
}

--------------------------------------------------
-- SHARE
-- A profile as one line of text: Blizzard's own pipeline (as Cooldown Manager strings) of CBOR,
-- Deflate and Base64 behind a "FlareUI1:" tag. Only the profile's changes from the defaults travel
-- (in play AceDB keeps the defaults in the saved table, until logout); an import becomes a new profile.
--------------------------------------------------
local SHARE_TAG = "FlareUI1:"

-- A shared string is anyone's text. At every level: a key whose type differs from its default goes
-- back to the default; numbers must be finite and within reason (up to spell and item IDs, counts
-- within their sliders); strings are kept short; nesting and size have limits. Keys the defaults
-- don't name (saved layouts, styles) stay, with the same checks on what they hold.
local MAX_NUMBER, MAX_STRING, MAX_DEPTH, MAX_NODES = 1e8, 512, 12, 50000
local COUNT_LIMITS = { max = 100, perRow = 100, rows = 100, columns = 100 }
-- keys saved as a second type beside their default's: a choice with an off that is false, or an older
-- string's switch, which the module turns into the choice it is now
local OTHER_TYPE = { bubbles = "number", threatPercent = "string", nameOnlyFull = "string", clickThrough = "boolean" }

local function Sanitize(profile, defaults, depth, budget)
    for key, value in pairs(profile) do
        budget.nodes = budget.nodes + 1
        local default
        if type(defaults) == "table" then default = defaults[key] end
        local kind = type(value)
        local keep = budget.nodes <= MAX_NODES and (type(key) == "string" or type(key) == "number")
        if keep and default ~= nil and kind ~= type(default) then keep = kind == OTHER_TYPE[key] end
        if keep then
            if kind == "number" then
                local limit = COUNT_LIMITS[key] or MAX_NUMBER
                keep = value == value and value >= -MAX_NUMBER and value <= limit
            elseif kind == "string" then
                keep = #value <= MAX_STRING
            elseif kind == "table" then
                keep = depth < MAX_DEPTH
                if keep then Sanitize(value, default, depth + 1, budget) end
            else
                keep = kind == "boolean"
            end
        end
        if not keep then profile[key] = nil end
    end
end

local function DropWrongTypes(profile, defaults)
    Sanitize(profile, defaults, 1, { nodes = 0 })
end

local function ExportString()
    local name = ns.db and ns.db:GetCurrentProfile()
    local saved = name and ns.db.sv and ns.db.sv.profiles and ns.db.sv.profiles[name]
    if not saved then return "" end
    -- only the changes; AceDB's "*" and "**" sections aren't compared, so they travel whole
    local changes = ns.ProfileChanges(saved, ns.defaults and ns.defaults.profile or {})
    -- (its layout travels as the string's own, below)
    changes.layoutCode, changes.layoutPlan, changes.layoutTried = nil, nil, nil
    -- the Edit Mode layout, as Blizzard's share code
    local layoutName, layoutCode
    if ns.ProfileLayoutCode then layoutName, layoutCode = ns.ProfileLayoutCode() end
    local payload = { addon = "FlareUI", name = name, profile = changes,
        layout = layoutCode and { name = layoutName, code = layoutCode } or nil,
        version = C_AddOns.GetAddOnMetadata("FlareUI", "Version"), uiScale = UIParent:GetScale() }
    local ok, text = pcall(function()
        local cbor = C_EncodingUtil.SerializeCBOR(payload)
        return C_EncodingUtil.EncodeBase64(C_EncodingUtil.CompressString(cbor, Enum.CompressionMethod.Deflate))
    end)
    return ok and text and (SHARE_TAG .. text) or ""
end

-- the payload, or nil
local MAX_TEXT, MAX_DATA = 256 * 1024, 4 * 1024 * 1024
local function ReadString(text)
    text = text and strtrim(text) or ""
    if text:sub(1, #SHARE_TAG) ~= SHARE_TAG or #text > MAX_TEXT then return nil end
    local ok, payload = pcall(function()
        local packed = C_EncodingUtil.DecodeBase64(text:sub(#SHARE_TAG + 1))
        local data = C_EncodingUtil.DecompressString(packed, Enum.CompressionMethod.Deflate)
        if type(data) ~= "string" or #data > MAX_DATA then return nil end
        return C_EncodingUtil.DeserializeCBOR(data)
    end)
    if not (ok and type(payload) == "table" and payload.addon == "FlareUI" and type(payload.profile) == "table") then
        return nil
    end
    -- its Edit Mode layout: only a plain name and a code this game can read
    local layout = payload.layout
    if not (type(layout) == "table" and type(layout.name) == "string" and layout.name ~= "" and #layout.name <= 120
            and not layout.name:find("[%c|]") and ns.ReadLayoutCode and ns.ReadLayoutCode(layout.code)) then
        payload.layout = nil
    end
    payload.profile.layoutCode, payload.profile.layoutPlan, payload.profile.layoutTried = nil, nil, nil
    return payload
end

-- the shared name, or with " (2)", " (3)"... when taken
local function ImportName(base)
    base = (type(base) == "string" and strtrim(base) ~= "") and strtrim(base) or L["Imported"]
    -- at most 28 bytes, cut between characters (never inside a multi-byte one)
    if #base > 28 then
        local cut = 28
        while cut > 0 and base:byte(cut + 1) and base:byte(cut + 1) >= 0x80 and base:byte(cut + 1) < 0xC0 do cut = cut - 1 end
        base = base:sub(1, cut)
    end
    local taken = {}
    for _, name in ipairs(ns.db:GetProfiles() or {}) do taken[name] = true end
    if not taken[base] then return base end
    local n = 2
    while taken[("%s (%d)"):format(base, n)] do n = n + 1 end
    return ("%s (%d)"):format(base, n)
end

ns.Dialogs["FLAREUI_EXPORT_PROFILE"] = {
    text = L["Copy this text (Ctrl+C) to share the profile |cffffff00%s|r."],
    button1 = L["Close"],
    hasEditBox = true,
    editText = function() return ExportString() end,
    hideOnEscape = true,
}

--------------------------------------------------
-- IMPORT PREVIEW
-- After a string is pasted: which parts to take, as a new profile or into this one, with the
-- FlareUI version and UI scale it was made with, and the fonts and textures it names that this
-- game doesn't have.
--------------------------------------------------
-- saved roots of each part (a module's own, plus the ones that serve it)
local EXTRA_ROOTS = { ab = { "fcm", "visibility" } }

-- { title, roots } for every part the profile holds, in the panel's module order
local function ImportParts(profile)
    local parts, byRoot = {}, {}
    for _, key in ipairs(S.order or {}) do
        local module = S.modules[key]
        local root = module and type(module.enabled) == "string" and module.enabled:match("^([^.]+)")
        if root then
            local part = byRoot[root]
            if not part then
                part = { titles = {}, roots = {} }
                byRoot[root] = part
                parts[#parts + 1] = part
                part.roots[#part.roots + 1] = root
                for _, extra in ipairs(EXTRA_ROOTS[key] or {}) do
                    part.roots[#part.roots + 1] = extra
                    byRoot[extra] = part
                end
            end
            part.titles[#part.titles + 1] = module:Title() or key
        end
    end
    local out = {}
    for _, part in ipairs(parts) do
        for _, root in ipairs(part.roots) do
            if profile[root] ~= nil then
                part.title = table.concat(part.titles, ", ")
                out[#out + 1] = part
                break
            end
        end
    end
    -- anything else the string holds comes as one more part
    local rest = { title = L["Other Settings"], roots = {} }
    for root in pairs(profile) do
        if not byRoot[root] then rest.roots[#rest.roots + 1] = root end
    end
    if #rest.roots > 0 then out[#out + 1] = rest end
    return out
end

-- media names the profile asks for that LibSharedMedia doesn't know here
local MEDIA_FIELDS = {
    face = "font", font = "font",
    texture = "statusbar", barTexture = "statusbar", statusbar = "statusbar",
    borderTexture = "border", border = "border",
    background = "background", backgroundTexture = "background",
}
local function MissingMedia(profile, roots)
    local LSM = LibStub and LibStub("LibSharedMedia-3.0", true)
    if not LSM then return {} end
    local missing, seen = {}, {}
    local function Walk(t, depth)
        if depth > 12 then return end
        for key, value in pairs(t) do
            if type(value) == "table" then
                Walk(value, depth + 1)
            elseif type(value) == "string" and MEDIA_FIELDS[key] and value ~= "" and value ~= "None" and value ~= ns.GLOBAL_FONT then
                local kind = MEDIA_FIELDS[key]
                if not seen[kind .. value] and not LSM:IsValid(kind, value) then
                    seen[kind .. value] = true
                    missing[#missing + 1] = value
                end
            end
        end
    end
    for _, root in ipairs(roots) do
        if type(profile[root]) == "table" then Walk(profile[root], 1) end
    end
    table.sort(missing)
    return missing
end

-- "4.3.2" against this FlareUI's: true when the string's is newer. A beta ("6.11-beta2") is
-- compared by its number before the "-" and counts as older than that release itself.
local function Newer(theirs)
    local mine = C_AddOns.GetAddOnMetadata("FlareUI", "Version") or ""
    if type(theirs) ~= "string" then return false end
    local theirBase, theirTest = theirs:match("^([^-]*)(.*)$")
    local myBase, myTest = mine:match("^([^-]*)(.*)$")
    local a, b = {}, {}
    for n in theirBase:gmatch("%d+") do a[#a + 1] = tonumber(n) end
    for n in myBase:gmatch("%d+") do b[#b + 1] = tonumber(n) end
    for i = 1, math.max(#a, #b) do
        local x, y = a[i] or 0, b[i] or 0
        if x ~= y then return x > y end
    end
    if theirTest == myTest then return false end
    if theirTest == "" or myTest == "" then return theirTest == "" end
    -- two betas of one version: "-beta2" against "-beta10"
    return (tonumber(theirTest:match("%d+")) or 0) > (tonumber(myTest:match("%d+")) or 0)
end

local picker
local function BuildPicker()
    local f = CreateFrame("Frame", "FlareUI_ImportPicker", UIParent, "BackdropTemplate")
    f:SetSize(380, 200)
    f:SetPoint("CENTER", 0, 60)
    f:SetFrameStrata("FULLSCREEN_DIALOG")
    f:SetToplevel(true)
    f:EnableMouse(true)
    f:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
                    edgeSize = 14, insets = { left = 3, right = 3, top = 3, bottom = 3 } })
    f:SetBackdropColor(0.05, 0.04, 0.03, 0.95)
    f:SetBackdropBorderColor(ns.BORDER_COLOR.r, ns.BORDER_COLOR.g, ns.BORDER_COLOR.b, 1)
    tinsert(UISpecialFrames, "FlareUI_ImportPicker")

    f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
    f.title:SetPoint("TOP", 0, -14)
    f.title:SetText(L["Import Profile"])
    f.info = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
    f.info:SetPoint("TOP", f.title, "BOTTOM", 0, -6)
    f.info:SetWidth(340)

    f.checks = {}
    f.newRadio = CreateFrame("CheckButton", nil, f, "UIRadioButtonTemplate")
    f.newRadio.text:SetText(L["As a new profile:"])
    f.intoRadio = CreateFrame("CheckButton", nil, f, "UIRadioButtonTemplate")
    f.intoRadio.text:SetText(L["Into this profile (the ticked parts are replaced)"])
    f.name = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
    f.name:SetSize(150, 20)
    f.name:SetAutoFocus(false)
    f.name:SetMaxLetters(32)
    local function Mode(into)
        f.into = into
        f.newRadio:SetChecked(not into)
        f.intoRadio:SetChecked(into)
        f.name:SetEnabled(not into)
    end
    f.newRadio:SetScript("OnClick", function() Mode(false) end)
    f.intoRadio:SetScript("OnClick", function() Mode(true) end)
    f.Mode = Mode

    f.missing = f:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
    f.missing:SetWidth(340)
    f.missing:SetJustifyH("LEFT")
    f.missing:SetTextColor(1, 0.6, 0.2)

    f.import = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    if ns.SkinButton then ns.SkinButton(f.import) end
    f.import:SetSize(110, 22)
    f.import:SetText(L["Import"])
    f.cancel = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
    if ns.SkinButton then ns.SkinButton(f.cancel) end
    f.cancel:SetSize(110, 22)
    f.cancel:SetText(L["Cancel"])
    f.cancel:SetScript("OnClick", function() f:Hide() end)
    f.import:SetPoint("BOTTOMRIGHT", f, "BOTTOM", -4, 12)
    f.cancel:SetPoint("BOTTOMLEFT", f, "BOTTOM", 4, 12)
    f:Hide()
    return f
end

local function ChosenRoots(f)
    local roots = {}
    for _, check in ipairs(f.checks) do
        if check:IsShown() and check:GetChecked() then
            for _, root in ipairs(check.part.roots) do roots[#roots + 1] = root end
        end
    end
    return roots
end

local function LayoutChosen(f)
    for _, check in ipairs(f.checks) do
        if check:IsShown() and check:GetChecked() and check.part.layout then return check.part.layout end
    end
end

-- The layout was given another name here (this character has one by its own): the frames' spots, saved per
-- layout name, follow
local function RenameLayoutStores(profile, old, new)
    ns.EachLayoutStores(profile, function(stores)
        if type(stores[old]) == "table" then stores[new], stores[old] = stores[old], nil end
    end)
end

-- The shared layout becomes the profile's, its code kept so any character can add it
local function TakeLayout(profile, name, code)
    ns.SetHomeLayout(profile, name)
    profile.layoutCode, profile.layoutPlan, profile.layoutTried = { name = name, code = code }, nil, nil
end

local function UpdateMissing(f)
    local missing = MissingMedia(f.payload.profile, ChosenRoots(f))
    if #missing > 0 then
        f.missing:SetText(L["Not on this computer (FlareUI's default is used): %s"]:format(table.concat(missing, ", ")))
    else
        f.missing:SetText("")
    end
end

-- A part's changes laid over a copy of its defaults: the running modules read whole settings until
-- the reload. A list in the changes comes whole, as ns.ProfileChanges sends it.
local function WithDefaults(changes, defaults)
    if type(defaults) ~= "table" then return changes end
    if changes == nil then return CopyTable(defaults) end
    if type(changes) ~= "table" or changes[1] ~= nil then return changes end
    local out = CopyTable(defaults)
    for key, value in pairs(changes) do out[key] = WithDefaults(value, defaults[key]) end
    return out
end

function ns.ShowImportPicker(payload)
    picker = picker or BuildPicker()
    local f = picker
    f.payload = payload
    local profile = payload.profile

    -- made with: version (orange when newer than this FlareUI) and UI scale
    local bits = {}
    if type(payload.version) == "string" then
        local text = L["Made with FlareUI %s"]:format(payload.version)
        if Newer(payload.version) then text = "|cffff9933" .. text .. " (" .. L["newer than yours"] .. ")|r" end
        bits[#bits + 1] = text
    end
    if type(payload.uiScale) == "number" then
        bits[#bits + 1] = L["UI scale %.2f (yours %.2f)"]:format(payload.uiScale, UIParent:GetScale())
    end
    f.info:SetText(table.concat(bits, "  " .. ns.DOT .. "  "))

    -- one box per part, all ticked
    for _, check in ipairs(f.checks) do
        check:Hide()
        check.label:Hide()
    end
    local y = -54
    local parts = ImportParts(profile)
    if payload.layout then
        parts[#parts + 1] = { title = L["Edit Mode Layout (%s)"]:format(payload.layout.name), roots = {}, layout = payload.layout }
    end
    for i, part in ipairs(parts) do
        local check = f.checks[i]
        if not check then
            check = CreateFrame("CheckButton", nil, f, "UICheckButtonTemplate")
            check:SetSize(22, 22)
            check.label = f:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
            check.label:SetPoint("LEFT", check, "RIGHT", 2, 0)
            check.label:SetWidth(320)
            check.label:SetJustifyH("LEFT")
            check.label:SetWordWrap(false)
            check:SetScript("OnClick", function() UpdateMissing(f) end)
            f.checks[i] = check
        end
        check.part = part
        check.label:SetText(part.title)
        check:ClearAllPoints()
        check:SetPoint("TOPLEFT", 20, y)
        check:SetChecked(true)
        check:Show()
        check.label:Show()
        y = y - 24
    end

    y = y - 6
    f.newRadio:ClearAllPoints()
    f.newRadio:SetPoint("TOPLEFT", 20, y)
    f.name:ClearAllPoints()
    f.name:SetPoint("LEFT", f.newRadio.text, "RIGHT", 10, 0)
    f.name:SetText(ImportName(payload.name))
    y = y - 22
    f.intoRadio:ClearAllPoints()
    f.intoRadio:SetPoint("TOPLEFT", 20, y)
    y = y - 26
    f.missing:ClearAllPoints()
    f.missing:SetPoint("TOPLEFT", 22, y)
    f.Mode(false)
    UpdateMissing(f)
    f:SetHeight(-y + 30 + math.max(14, f.missing:GetStringHeight()) + 20)

    f.import:SetScript("OnClick", function()
        local roots, layout = ChosenRoots(f), LayoutChosen(f)
        local layoutName = layout and ns.LayoutImportName(layout.name, layout.code)
        if #roots == 0 then
            -- the layout alone: no profile changes
            if layout then
                f:Hide()
                ns.TakeSharedLayout(type(payload.name) == "string" and payload.name or L["Imported"], layoutName, layout.code)
            else
                UIErrorsFrame:AddMessage(L["Tick at least one part first."], 1, 0.1, 0.1)
            end
            return
        end
        local chosen = {}
        for _, root in ipairs(roots) do chosen[root] = profile[root] end
        DropWrongTypes(chosen, ns.defaults and ns.defaults.profile or {})
        if layout and layoutName ~= layout.name then
            chosen = CopyTable(chosen)   -- (the string's own table stays as it came)
            RenameLayoutStores(chosen, layout.name, layoutName)
            if chosen.homeLayout == layout.name then chosen.homeLayout = layoutName end
        end
        if f.into then
            -- the ticked parts replace this profile's; the rest stays as it is
            local current = ns.db:GetCurrentProfile()
            local saved = ns.db.sv.profiles and ns.db.sv.profiles[current]
            if not saved then return end
            local defaults = ns.defaults and ns.defaults.profile or {}
            local platesChanged = false
            if ns.KeepProfileCopies then ns.KeepProfileCopies(L["Import"], { current }) end
            for _, root in ipairs(roots) do
                saved[root] = WithDefaults(chosen[root], defaults[root])
                if root == "nameplates" or root == "tweaks" then platesChanged = true end
            end
            if layout then
                TakeLayout(saved, layoutName, layout.code)
                ns.CharDB().offerLayout = true   -- after the reload (ProfileLayout.lua)
            end
            -- Importing into the active profile bypasses AceDB's profile callbacks.
            if platesChanged and ns.Nameplates then ns.Nameplates:ProfileChanged() end
            f:Hide()
            -- (with the layout: one reload for both)
            if layout then ns.AskProfileReload() else ns.ShowDialog("FLAREUI_RELOAD_IMPORT") end
        else
            local name = FreeName(f.name:GetText())
            if not name then return end
            ns.db.sv.profiles = ns.db.sv.profiles or {}
            ns.db.sv.profiles[name] = chosen
            if layout then TakeLayout(chosen, layoutName, layout.code) end
            f:Hide()
            -- its layout left out on purpose: not offered either
            local keep = payload.layout and not layout
            ns.keepLayout = keep or nil
            ns.db:SetProfile(name)
            ns.keepLayout = nil
            if keep then ns.CharDB().offerLayout = nil end
        end
    end)
    f:Show()
end

-- imported into this profile (a new profile asks through the profile switch, Core.lua)
ns.Dialogs["FLAREUI_RELOAD_IMPORT"] = {
    text = L["Profile imported. Reload now to load it?"],
    button1 = L["Reload Now"],
    button2 = L["Later"],
    reloads = true,
    hideOnEscape = true,
}

ns.Dialogs["FLAREUI_IMPORT_PROFILE"] = {
    text = L["Paste a FlareUI profile string (Ctrl+V). Next, you pick which parts to take."],
    button1 = L["Next"],
    button2 = L["Cancel"],
    hasEditBox = true,
    OnAccept = function(_, text)
        local payload = ReadString(text)
        if not (payload and ns.db and ns.db.sv) then
            -- the About page's Edit Mode layout code pasted here: say where it goes.
            -- Blizzard's layout code is plain text: "5 0 59 ..." then each system anchored to UIParent
            local raw = type(text) == "string" and strtrim(text) or ""
            if raw:match("^%d+ %d+ %d+ ") and raw:find("UIParent", 1, true) then
                UIErrorsFrame:AddMessage(L["That's an Edit Mode layout code. Import it in Esc > Edit Mode > Layout > Import."], 1, 0.82, 0)
                return
            end
            UIErrorsFrame:AddMessage(L["That isn't a FlareUI profile string."], 1, 0.1, 0.1)
            return
        end
        -- the next step after this dialog closes
        C_Timer.After(0, function() ns.ShowImportPicker(payload) end)
    end,
    hideOnEscape = true,
}

local function Profiles()
    local list = {}
    if not ns.db then return list end
    local names = ns.db:GetProfiles() or {}
    table.sort(names)
    for _, name in ipairs(names) do list[#list + 1] = { name, name } end
    return list
end

-- the profiles that can be deleted (all but the current one)
local function Others()
    local list, current = {}, ns.db and ns.db:GetCurrentProfile()
    for _, p in ipairs(Profiles()) do
        if p[1] ~= current then list[#list + 1] = p end
    end
    return list
end

S:Module{
    key = "adv", group = "top", order = 2,
    noReset = true,   -- (no Reset on its sections)
    navIcon = "Interface\\Icons\\INV_Misc_Note_01", navIconRound = true,
}

-- the profile dropdown spans the width of the New / Rename / Duplicate / Delete buttons under it
local BUTTON_W, BUTTON_GAP = 108, 6
local PROFILE_W = BUTTON_W * 3 + BUTTON_GAP * 2
local MANAGE_W = (PROFILE_W - BUTTON_GAP * 2) / 3

-- what a profile saves, and where the rest comes from (ProfileLayout.lua): a section of its own above
-- Profile, its title the section's; registered first so the section comes first
-- the warning first, big and red (players can take Blizzard's frames for part of a profile)
S:Row{ key = "adv.warning", kind = "text", noTitle = true, alert = true, section = "adv.saves" }
S:Row{ key = "adv.holds", kind = "text", noTitle = true, section = "adv.saves" }

S:Row{
    key = "adv.profiles", kind = "dropdown", choices = Profiles, dropdownWidth = PROFILE_W,
    get = function() return ns.db and ns.db:GetCurrentProfile() end,
    set = function(name) if ns.db and name ~= ns.db:GetCurrentProfile() then ns.db:SetProfile(name) end end,
}

-- The Edit Mode layout that goes with the profile (ProfileLayout.lua), and the way to it when another one is on
-- screen. rank: right under the profile.
local function LayoutKind()
    local state = ns.ProfileLayoutState and ns.ProfileLayoutState()
    return state and state.kind, state
end
S:Row{
    key = "adv.layout", kind = "text", rank = 1.1,
    hidden = function() return LayoutKind() == nil end,
    textFn = function()
        local kind, state = LayoutKind()
        local function Name(name) return "|cffffffff" .. tostring(name):gsub("|", "||") .. "|r" end
        if kind == "match" then return L["%s: the layout this profile was set up on."]:format(Name(state.active)) end
        if kind == "none" then return L["%s: this profile takes the layout you first move a FlareUI frame in."]:format(Name(state.active)) end
        if kind == "switch" then return L["You're on %s. This profile was set up on %s."]:format(Name(state.active), Name(state.home)) end
        if kind == "add" then
            return L["You're on %s. This profile's layout, %s, isn't in Edit Mode yet."]:format(Name(state.active), Name(state.home))
        end
        if kind == "missing" then
            return L["You're on %s. This profile was set up on %s, which this character doesn't have."]:format(Name(state.active), Name(state.home))
        end
    end,
}
S:Row{
    key = "adv.layoutSwitch", kind = "button", center = true, rank = 1.2,
    hidden = function() return LayoutKind() ~= "switch" end,
    disabled = function() return InCombatLockdown() end,
    apply = function() ns.OfferLayout() end,
}
S:Row{
    key = "adv.layoutGet", kind = "button", center = true, rank = 1.2,
    hidden = function()
        local kind = LayoutKind()
        return kind ~= "missing" and kind ~= "add"
    end,
    disabled = function() return InCombatLockdown() end,
    apply = function() ns.OfferLayout() end,
}

S:Row{
    key = "adv.manage", kind = "buttons", labelFn = function() return "" end,
    fitButtonsWidth = PROFILE_W,
    buttons = {
        { text = L["New"], width = MANAGE_W, onClick = function()
              local current = ns.db and ns.db:GetCurrentProfile()
              if current then ns.ShowDialog("FLAREUI_NEW_PROFILE_FROM", current, { from = current }) end
          end },
        { text = L["Rename"], width = MANAGE_W, onClick = function()
              local current = ns.db and ns.db:GetCurrentProfile()
              if current then ns.ShowDialog("FLAREUI_RENAME_PROFILE", current, { from = current }) end
          end },
        -- its list is a Blizzard menu, which hangs the client when addon code opens it in the Gamepad UI
        { text = L["Delete"], width = MANAGE_W, disabled = function() return #Others() == 0 or ns.IsGamepadUI() end,
          onClick = function(button)
              MenuUtil.CreateContextMenu(button, function(_, root)
                  for _, other in ipairs(Others()) do
                      root:CreateButton(other[2], function()
                          ns.ShowDialog("FLAREUI_DELETE_PROFILE", other[1], { name = other[1] })
                      end)
                  end
              end)
          end },
    },
}


-- Export / Import: two buttons as wide as the three above
local SHARE_W = (BUTTON_W * 3 + BUTTON_GAP) / 2
S:Row{
    key = "adv.share", kind = "buttons", labelFn = function() return "" end, gapAbove = 12,
    buttons = {
        { text = L["Export"], width = SHARE_W, onClick = function()
              local current = ns.db and ns.db:GetCurrentProfile()
              if current then ns.ShowDialog("FLAREUI_EXPORT_PROFILE", current) end
          end },
        { text = L["Import"], width = SHARE_W, onClick = function() ns.ShowDialog("FLAREUI_IMPORT_PROFILE") end },
    },
}

-- SAFETY COPIES (ProfileLayout.lua): one comes back as a profile of its own, so nothing is replaced
local function Copies()
    local kept = ns.ProfileCopies and ns.ProfileCopies() or {}
    local list = { { 0, #kept > 0 and L["Pick a Copy"] or L["None"] } }
    for i, copy in ipairs(kept) do
        if i == 1 then list[#list + 1] = { divider = true } end
        list[#list + 1] = { i, ("%s  |cffffd100%s, %s|r"):format((copy.name:gsub("|", "||")), copy.reason, date("%Y-%m-%d %H:%M", copy.when)) }
    end
    return list
end
S:Row{
    key = "adv.copies", kind = "dropdown", section = "adv.safety", choices = Copies,
    disabled = function() return #Copies() == 1 end,
    get = function() return 0 end,
    set = function(i)
        local copy = i > 0 and ns.ProfileCopies()[i]
        if copy then ns.ShowDialog("FLAREUI_RESTORE_PROFILE", (copy.name:gsub("|", "||")), copy) end
    end,
}
ns.Dialogs["FLAREUI_RESTORE_PROFILE"] = {
    text = L["Bring back |cffffff00%s|r from this copy?\n\nIt becomes a separate profile and you switch to it. Your other profiles stay as they are."],
    button1 = L["Restore"],
    button2 = L["Cancel"],
    OnAccept = function(copy)
        if not (copy and ns.db) then return end
        local db = ns.db
        db.sv.profiles = db.sv.profiles or {}
        -- (its own name when free)
        local name = copy.name
        for _, taken in ipairs(db:GetProfiles() or {}) do
            if taken == name then name = ImportName(name) break end
        end
        db.sv.profiles[name] = CopyTable(copy.profile)
        db:SetProfile(name)
    end,
    hideOnEscape = true,
}

-- (its own section, so players see it matters). Reset Profile first: the safe choice (Reset FlareUI
-- wipes every character's profiles, when only one setup went wrong)
S:Row{ key = "adv.resetProfile", kind = "button", center = true, section = "adv.addonReset",
    apply = function()
        local current = ns.db and ns.db:GetCurrentProfile()
        if current then ns.ShowDialog("FLAREUI_RESET_PROFILE", current) end
    end }
S:Row{ key = "adv.reset", kind = "button", center = true, section = "adv.addonReset",
    apply = function() ns.ShowDialog("FLAREUI_RESET") end }
