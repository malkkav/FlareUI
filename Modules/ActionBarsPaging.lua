local _, ns = ...
local L = ns.L
local OB = ns.OwnBars   -- (ActionBarsOwn.lua, loaded just before)
if not OB then return end

--------------------------------------------------
-- PAGING ON FLAREUI'S OWN BARS
-- Every bar shows another page of buttons while a key combo is held, by the target, or in a stance or form. Each bar
-- picks a page per state in its Edit Mode dialog (Paging section). Bar 1 also keeps the game's own paging: vehicles,
-- the page keys (Shift+1-6) and, unless picked otherwise, the game's stance and form pages.
-- How it works:
-- * a secure state driver per bar, built from macro conditions in this order: (bar 1: vehicle, override, possess,
--   temporary shapeshift) held keys, stances and forms (bar 1: only on its page 1), (bar 1: the page keys and the game's
--   bonus bars) target, then the bar's own page
-- * druid forms go by their spell's place on the stance bar ([form:N]): after a powershift Forever reports the form but
--   not its bonus bar, so a [bonusbar:N] alone leaves the caster bar up
-- * the page is written onto Blizzard's hidden twin buttons ("actionpage"), which the keybinds press, so a key casts
--   what the button shows (and hold-to-cast keeps working)
-- Saved: actionbars.paging[class][bar][state] = page; nil = the default (bar 1's stances and forms: the game's page,
-- or page 1 while the panel's Keep Page 1 holds it), 0 = No Change (the bar's own page).
--------------------------------------------------

--------------------------------------------------
-- 1. THE STATES
--------------------------------------------------
-- held keys, as the rows list them; the driver tries the most keys first (OB.KEY_ORDER)
OB.PAGE_KEYS = {
    { key = "shift", cond = "[mod:shift]", keys = { "Shift" } },
    { key = "ctrl", cond = "[mod:ctrl]", keys = { "Ctrl" } },
    { key = "alt", cond = "[mod:alt]", keys = { "Alt" } },
    { key = "ctrlShift", cond = "[mod:ctrl,mod:shift]", keys = { "Ctrl", "Shift" } },
    { key = "altShift", cond = "[mod:alt,mod:shift]", keys = { "Alt", "Shift" } },
    { key = "ctrlAlt", cond = "[mod:ctrl,mod:alt]", keys = { "Ctrl", "Alt" } },
    { key = "ctrlAltShift", cond = "[mod:ctrl,mod:alt,mod:shift]", keys = { "Ctrl", "Alt", "Shift" } },
}
OB.KEY_ORDER = { "ctrlAltShift", "ctrlAlt", "altShift", "ctrlShift", "shift", "ctrl", "alt" }
OB.KEY_TEXT = { Shift = L["Shift"], Ctrl = L["Ctrl"], Alt = L["Alt"] }
OB.PAGE_TARGETS = {
    { key = "help", cond = "[help]", label = L["Friendly Target"] },
    { key = "harm", cond = "[harm]", label = L["Hostile Target"] },
}
-- per class: each stance or form, its condition (druids: from the form's place, OB.FormCondition) and its spell (the
-- row's name, in the game's language). Every class sees every row (options stay visible on every class)
OB.PAGE_FORMS = {
    WARRIOR = { { key = "battle", cond = "[bonusbar:1]", spell = 2457, text = L["Battle Stance"] },
                { key = "defensive", cond = "[bonusbar:2]", spell = 71, text = L["Defensive Stance"] },
                { key = "berserker", cond = "[bonusbar:3]", spell = 2458, text = L["Berserker Stance"] } },
    DRUID = { { key = "prowl", spell = 5215, text = L["Prowl"] }, { key = "cat", spell = 768, text = L["Cat Form"] },
              { key = "bear", spell = 5487, text = L["Bear Form"] }, { key = "moonkin", spell = 24858, text = L["Moonkin Form"] },
              { key = "travel", spell = 783, text = L["Travel Form"] }, { key = "aquatic", spell = 1066, text = L["Aquatic Form"] } },
    ROGUE = { { key = "stealth", cond = "[stealth]", spell = 1784, text = L["Stealth"] } },
    PRIEST = { { key = "shadowform", spell = 15473, text = L["Shadowform"] } },
}
OB.FORM_CLASS_ORDER = { "WARRIOR", "DRUID", "ROGUE", "PRIEST" }
-- the forms without a bonus bar, found by their spell on the stance bar
OB.FORM_SPELLS = { moonkin = { [24858] = true }, travel = { [783] = true }, aquatic = { [1066] = true } }
-- bar 1's page in each, as the game gives it (Prowl: FlareUI's, the game's second cat bar), and the ones the game
-- has no bonus bar for: no clause, the bar stays
OB.GAME_PAGE = { battle = 7, defensive = 8, berserker = 9, stealth = 7, prowl = 8, cat = 7, bear = 9 }
OB.MAIN_DEFAULT_PAGE = { prowl = 8, cat = 7, bear = 9 }
-- each with the bonus bar the game gives it, held too
OB.MAIN_BONUS = { prowl = "[actionbar:1,bonusbar:2]", cat = "[actionbar:1,bonusbar:1]", bear = "[actionbar:1,bonusbar:3]",
    stealth = "[actionbar:1,bonusbar:1]" }
-- pages no bar shows: bar 1's second page, the form pages a class doesn't use, the skyriding page (none on Forever)
OB.SPARE_PAGES = { 2, 7, 8, 9, 10, 11 }

function OB.PlayerClass()
    local _, class = UnitClass("player")
    return class
end

function OB.KeyLabel(entry)
    local parts = {}
    for _, k in ipairs(entry.keys) do parts[#parts + 1] = OB.KEY_TEXT[k] end
    return table.concat(parts, " + ")
end

-- the game's own spell name (in the player's language), else FlareUI's
function OB.FormLabel(entry)
    local name = C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(entry.spell)
    if type(name) == "string" and name ~= "" and (not canaccessvalue or canaccessvalue(name)) then return name end
    return entry.text
end

-- a druid form's place on the stance bar (by its spell: ActionBars.DRUID_FORMS), or nil. By the form, not the bonus
-- bar: after a powershift Forever reports the form but not its bonus bar (ActionBars.lua DruidFormClauses)
function OB.DruidFormIndex(form)
    local forms = ns.ActionBars and ns.ActionBars.DRUID_FORMS
    if not (forms and GetNumShapeshiftForms and GetShapeshiftFormInfo) then return nil end
    for i = 1, GetNumShapeshiftForms() or 0 do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        if (not canaccessvalue or canaccessvalue(spellID)) and forms[spellID] == form then return i end
    end
end

-- a form's place on the stance bar by its spells, or nil
function OB.FormIndexBySpell(spells)
    if not (GetNumShapeshiftForms and GetShapeshiftFormInfo) then return nil end
    for i = 1, GetNumShapeshiftForms() or 0 do
        local _, _, _, spellID = GetShapeshiftFormInfo(i)
        if (not canaccessvalue or canaccessvalue(spellID)) and spells[spellID] then return i end
    end
end

-- Shadowform has no place on the stance bar, but the conditions call it form 1, as any other form a priest is put in
-- (Spirit of Redemption): only a priest who knows it pages
function OB.KnowsSpell(spell)
    local known = C_SpellBook and C_SpellBook.IsSpellKnown or IsPlayerSpell
    if type(known) ~= "function" then return false end
    local ok, yes = pcall(known, spell)
    return ok and (not canaccessvalue or canaccessvalue(yes)) and yes == true
end

function OB.FormCondition(entry)
    if entry.cond then return entry.cond end
    local key = entry.key
    if key == "shadowform" then return OB.KnowsSpell(entry.spell) and "[form:1]" or nil end
    if OB.FORM_SPELLS[key] then
        local index = OB.FormIndexBySpell(OB.FORM_SPELLS[key])
        return index and ("[form:%d]"):format(index) or nil
    end
    local index = OB.DruidFormIndex(key == "prowl" and "cat" or key)
    if not index then return nil end
    if key == "prowl" then return ("[form:%d,stealth]"):format(index) end
    if key == "cat" then return ("[form:%d,nostealth]"):format(index) end
    return ("[form:%d]"):format(index)
end

-- the class's forms as the drivers find them now: another key, another driver (ActionBars.lua formWatch)
function OB.FormsKey()
    local out = {}
    for _, entry in ipairs(OB.PAGE_FORMS[OB.PlayerClass() or ""] or {}) do
        out[#out + 1] = entry.key .. (OB.FormCondition(entry) or "")
    end
    return table.concat(out, ";")
end

--------------------------------------------------
-- 2. THE PICKS
--------------------------------------------------
function OB.Picks(barKey, create)
    local db = OB.GetDb()
    if not db then return nil end
    local class = OB.PlayerClass() or "ANY"
    if not create then
        local byClass = db.paging and db.paging[class]
        return byClass and byClass[barKey] or nil
    end
    db.paging = db.paging or {}
    db.paging[class] = db.paging[class] or {}
    db.paging[class][barKey] = db.paging[class][barKey] or {}
    return db.paging[class][barKey]
end

function OB.Pick(def, key)
    local picks = OB.Picks(def.key)
    local value = picks and tonumber(picks[key])
    if value and (value < 0 or value > OB.PAGED_STATES) then return nil end
    return value
end

function OB.SetPick(def, key, value)
    local picks = OB.Picks(def.key, value ~= nil)
    if not picks then return end
    picks[key] = value
    OB.ApplyPaging()
end

-- bar 1's page for one form or stance from the panel's Keep Page 1 (Blizzard's bars' option, which bar 1 reads until a
-- page is picked): 1 when held, else 0 (its usual page)
function OB.MainPage(entry)
    local db = OB.GetDb() or {}
    local key = entry.key
    if key == "stealth" then return db.keepStealthPage and 1 or 0 end
    if key == "battle" or key == "defensive" or key == "berserker" then return db.noStancePaging and 1 or 0 end
    -- Prowl with In Stealth alone keeps Cat Form's page; with On Shapeshift too, page 1
    if key == "prowl" then
        if db.keepStealthPage then return db.keepFormPage and 1 or 7 end
        return 0
    end
    if key == "cat" or key == "bear" then return db.keepFormPage and 1 or 0 end
    return 0
end

-- the page a bar shows in a stance or form, 0 for none (bar 1: the game's bonus bar decides)
function OB.StatePage(def, entry)
    local pick = OB.Pick(def, entry.key)
    if def.main then
        if pick == nil then
            local page = OB.MainPage(entry)
            if page < 1 then page = OB.MAIN_DEFAULT_PAGE[entry.key] or 0 end
            return page
        end
        if pick == 0 then return 1 end
        return pick
    end
    return pick or 0
end

-- what a row shows: the pick, or bar 1's default (the game's page; No Change while Keep Page 1 holds page 1)
function OB.ShownPick(def, key, entry)
    local pick = OB.Pick(def, key)
    if pick ~= nil then return pick end
    if def.main and entry then
        local page = OB.MainPage(entry)
        if page == 1 then return 0 end
        if page > 1 then return page end
        return OB.GAME_PAGE[key] or 0
    end
    return 0
end

--------------------------------------------------
-- 3. THE DRIVERS (secure)
--------------------------------------------------
-- bar 1: a page number, or the name of a game bar (each its own name: a state driver only fires on a change, so
-- Battle to Defensive Stance, both bonus bars, must not share one). The page goes to FlareUI's buttons (their state)
-- and onto Blizzard's hidden bar 1 ("actionpage", read by its click: SecureActionButtonMixin:CalculateAction)
OB.PAGE_SNIPPET = [[
    local page = tonumber(newstate)
    if not page then
        if HasVehicleActionBar() then page = GetVehicleBarIndex()
        elseif HasOverrideActionBar() then page = GetOverrideBarIndex()
        elseif HasTempShapeshiftActionBar() then page = GetTempShapeshiftBarIndex()
        elseif HasBonusActionBar() and GetActionBarPage() == 1 then page = GetBonusBarIndex()
        else page = GetActionBarPage() end
    end
    page = tonumber(page) or 1
    if page < 1 then page = 1 end
    self:SetAttribute("flare-page", page)
    control:ChildUpdate("state", page)
    for i = 1, 12 do
        local twin = self:GetFrameRef("twin" .. i)
        if twin then twin:SetAttribute("actionpage", page) end
    end
]]
-- bars 2-8: the page, written onto Blizzard's twin buttons only while it isn't the bar's own (they read their bar's
-- otherwise), and only on a change
OB.BAR_PAGE_SNIPPET = [[
    local base = tonumber(self:GetAttribute("flare-base")) or 1
    local page = tonumber(newstate) or base
    self:SetAttribute("flare-page", page)
    control:ChildUpdate("state", page)
    local want = nil
    if page ~= base then want = page end
    for i = 1, 12 do
        local twin = self:GetFrameRef("twin" .. i)
        if twin and tonumber(twin:GetAttribute("actionpage")) ~= want then twin:SetAttribute("actionpage", want) end
    end
]]

local function KeyClauses(def, out)
    local byKey = {}
    for _, entry in ipairs(OB.PAGE_KEYS) do byKey[entry.key] = entry end
    for _, key in ipairs(OB.KEY_ORDER) do
        local page = OB.Pick(def, key)
        if page and page >= 1 then out[#out + 1] = byKey[key].cond .. " " .. page end
    end
end

local function TargetClauses(def, out)
    for _, entry in ipairs(OB.PAGE_TARGETS) do
        local page = OB.Pick(def, entry.key)
        if page and page >= 1 then out[#out + 1] = entry.cond .. " " .. page end
    end
end

-- a bar's form and stance clauses (bar 1: only on its page 1)
local function FormClauses(def, out)
    local forms = OB.PAGE_FORMS[OB.PlayerClass() or ""]
    if not forms then return end
    for _, entry in ipairs(forms) do
        local page = OB.StatePage(def, entry)
        if page >= 1 then
            local cond = OB.FormCondition(entry)
            if cond then
                out[#out + 1] = (def.main and (cond:gsub("^%[", "[actionbar:1,")) or cond) .. " " .. page
            end
            local bonus = OB.MAIN_BONUS[entry.key]
            if bonus then out[#out + 1] = (def.main and bonus or (bonus:gsub("actionbar:1,", ""))) .. " " .. page end
        end
    end
end

-- a bar's driver; nil for bars 2-8 with nothing picked (they keep their own page, no driver)
function OB.PageDriver(def)
    def = def or OB.BY_KEY.bar1
    local keys, forms, targets = {}, {}, {}
    KeyClauses(def, keys)
    FormClauses(def, forms)
    TargetClauses(def, targets)
    local function Join(list) return #list > 0 and (table.concat(list, "; ") .. "; ") or "" end
    if def.main then
        return "[overridebar] override; [vehicleui] vehicle; [possessbar] possess; [shapeshift] shapeshift; [bonusbar:5] bonus5; "
            .. Join(keys) .. Join(forms)
            .. "[bar:2] 2; [bar:3] 3; [bar:4] 4; [bar:5] 5; [bar:6] 6; "
            .. "[bonusbar:1] bonus1; [bonusbar:2] bonus2; [bonusbar:3] bonus3; [bonusbar:4] bonus4; "
            .. Join(targets) .. "1"
    end
    if #keys + #forms + #targets == 0 then return nil end
    return Join(keys) .. Join(forms) .. Join(targets) .. tostring(def.page)
end

-- the page bar 1 shows now (the spellbook's glow: ActionBars.lua HoldingPageOne), or nil
function OB.MainShownPage()
    local holder = OB.holders.bar1
    return holder and tonumber(holder.grid:GetAttribute("flare-page"))
end

function OB.ApplyBarPaging(def)
    local holder = OB.holders[def.key]
    if not holder then return end
    local grid = holder.grid
    if not grid.flarePager then
        grid.flarePager = true
        for i = 1, 12 do
            local twin = OB.BlizzardButton(def, i)
            if twin then grid:SetFrameRef("twin" .. i, twin) end
        end
        grid:SetAttribute("flare-base", def.main and 1 or def.page)
        grid:SetAttribute("_onstate-page", def.main and OB.PAGE_SNIPPET or OB.BAR_PAGE_SNIPPET)
    end
    -- (bars 2-8: every page the picks can turn to is on the buttons before the driver can turn to it)
    if OB.WritePages then OB.WritePages(def) end
    local driver = OB.PageDriver(def)
    -- the same driver as last time, and Blizzard's buttons still on the page ours show: nothing to redo (every
    -- loading screen asked again, ~1 ms a bar)
    local want = driver or ("own " .. tostring(def.page))
    if grid.flarePageDriver == want and OB.TwinsOnPage(def) then return end
    grid.flarePageDriver = want
    -- emptied first, so the page is written even when the state didn't change
    grid:SetAttribute("state-page", nil)
    if driver then
        RegisterStateDriver(grid, "page", driver)
    else
        -- its own page (secure code clears what another pager left on Blizzard's buttons)
        UnregisterStateDriver(grid, "page")
        grid:SetAttribute("state-page", tostring(def.page))
    end
end

-- Blizzard's hidden buttons hold the page ours show (bar 1: always written; bars 2-8: only while not their own page),
-- so a key casts what the button shows. Another addon writing over one is put right by applying the driver again.
function OB.TwinsOnPage(def)
    local grid = OB.holders[def.key].grid
    local page = tonumber(grid:GetAttribute("flare-page"))
    if not page then return false end
    local want = page
    if not def.main and page == def.page then want = nil end
    for i = 1, 12 do
        local twin = OB.BlizzardButton(def, i)
        if twin and tonumber(twin:GetAttribute("actionpage")) ~= want then return false end
    end
    return true
end

function OB.ApplyPaging()
    if not OB.holders.bar1 then return end
    -- (paging again after the fight only when paging was asked for in it: each bar's driver costs ~1 ms)
    if InCombatLockdown() then OB.pagingPending = true return end   -- (after the fight: ActionBarsOwn.lua)
    OB.pagingPending = nil
    OB.pagedAt = GetTime()   -- (paged in this frame: ActionBars.lua ApplyClassPaging doesn't page again)
    OB.ImportPagers()
    OB.SilenceOtherPagers()
    for _, def in ipairs(OB.BARS) do OB.ApplyBarPaging(def) end
end

--------------------------------------------------
-- 4. OTHER PAGING ADDONS: ActionBarPaging and DruidActionBarPager page Blizzard's buttons, the ones FlareUI's keys
-- press. With FlareUI's bars their pages are copied once into Paging (OB.ImportPagers), and their secure code is
-- emptied: it would turn the keys to another page than the buttons show. Turning them off is then the player's.
--------------------------------------------------
OB.OTHER_PAGERS = {
    { addon = "ActionBarPaging", attribute = "_onstate-page", state = "page",
      frames = { "ABP_StateProxy_Action", "ABP_StateProxy_MultiBarBottomLeft", "ABP_StateProxy_MultiBarBottomRight",
                 "ABP_StateProxy_MultiBarRight", "ABP_StateProxy_MultiBarLeft", "ABP_StateProxy_MultiBar5",
                 "ABP_StateProxy_MultiBar6", "ABP_StateProxy_MultiBar7" } },
    { addon = "DruidActionBarPager", attribute = "_onstate-formpage", state = "formpage", frames = { "DruidActionBarPagerHeader" } },
}
OB.SILENT = "-- FlareUI's bars page these buttons (ActionBarsPaging.lua)"

function OB.SilenceOtherPagers()
    if InCombatLockdown() then return end
    for _, pager in ipairs(OB.OTHER_PAGERS) do
        for _, name in ipairs(pager.frames) do
            local frame = _G[name]
            if type(frame) == "table" and frame.SetAttribute and frame:GetAttribute(pager.attribute) ~= OB.SILENT then
                pcall(UnregisterStateDriver, frame, pager.state)
                frame:SetAttribute(pager.attribute, OB.SILENT)
            end
        end
    end
end

-- ActionBarPaging's bars and pages by its names (its Enums.lua)
OB.ABP_BARS = { ACTION = "bar1", MULTIACTIONBAR1 = "bar2", MULTIACTIONBAR2 = "bar3", MULTIACTIONBAR3 = "bar4",
    MULTIACTIONBAR4 = "bar5", MULTIACTIONBAR5 = "bar6", MULTIACTIONBAR6 = "bar7", MULTIACTIONBAR7 = "bar8" }
OB.ABP_PAGES = { ACTION = 1, MULTIACTIONBAR1 = 6, MULTIACTIONBAR2 = 5, MULTIACTIONBAR3 = 3, MULTIACTIONBAR4 = 4,
    MULTIACTIONBAR5 = 13, MULTIACTIONBAR6 = 14, MULTIACTIONBAR7 = 15, CLASSPAGE1 = 7, CLASSPAGE2 = 8, CLASSPAGE3 = 9,
    CLASSPAGE4 = 10, VIRTUALPAGE1 = 2, VIRTUALPAGE2 = 11 }
-- its conditions (lower case, no spaces or brackets, parts sorted) -> FlareUI's state
OB.ABP_STATES = { ["mod:shift"] = "shift", ["mod:ctrl"] = "ctrl", ["mod:alt"] = "alt", ["mod:ctrl,mod:shift"] = "ctrlShift",
    ["mod:alt,mod:shift"] = "altShift", ["mod:alt,mod:ctrl"] = "ctrlAlt", ["mod:alt,mod:ctrl,mod:shift"] = "ctrlAltShift",
    help = "help", harm = "harm" }
OB.WARRIOR_STANCES = { "battle", "defensive", "berserker" }

-- one of ActionBarPaging's conditions as a FlareUI state, or nil
function OB.ABPState(cond, class)
    if type(cond) ~= "string" then return nil end
    local clean = cond:lower():gsub("[%s%[%]]", "")
    local parts = {}
    for part in clean:gmatch("[^,]+") do parts[#parts + 1] = part end
    table.sort(parts)
    clean = table.concat(parts, ",")
    if OB.ABP_STATES[clean] then return OB.ABP_STATES[clean] end
    if clean == "stealth" then return (class == "DRUID" and "prowl") or (class == "ROGUE" and "stealth") or nil end
    local kind, n = clean:match("^(%a+):(%d)$")
    n = tonumber(n)
    if not n then return nil end
    if class == "WARRIOR" and (kind == "stance" or kind == "form" or kind == "bonusbar") then return OB.WARRIOR_STANCES[n] end
    if class == "ROGUE" and n == 1 then return "stealth" end
    if class == "PRIEST" and n == 1 and (kind == "form" or kind == "stance") then return "shadowform" end
    if class == "DRUID" then
        if kind == "bonusbar" then return ({ [1] = "cat", [3] = "bear" })[n] end
        if GetShapeshiftFormInfo then
            local _, _, _, spellID = GetShapeshiftFormInfo(n)
            if spellID and (not canaccessvalue or canaccessvalue(spellID)) then
                local forms = ns.ActionBars and ns.ActionBars.DRUID_FORMS or {}
                if forms[spellID] then return forms[spellID] end
                for key, spells in pairs(OB.FORM_SPELLS) do if spells[spellID] then return key end end
            end
        end
    end
end

-- its active profile's rules as { bar = { state = page } }, and how many rules didn't fit
function OB.ReadABP(class)
    local account, char = _G.ABP_AccountDB, _G.ABP_CharDB
    if type(account) ~= "table" or type(account.profiles) ~= "table" then return nil end
    local profile = account.profiles[type(char) == "table" and char.activeProfile or "Default"] or account.profiles.Default
    if type(profile) ~= "table" then return nil end
    local out, skipped, any = {}, 0, false
    for prefix, barKey in pairs(OB.ABP_BARS) do
        local rules = profile[prefix]
        if type(rules) == "table" then
            for _, rule in ipairs(rules) do
                local state = type(rule) == "table" and OB.ABPState(rule.cond, class)
                local page = type(rule) == "table" and OB.ABP_PAGES[rule.target]
                if state and page then
                    out[barKey] = out[barKey] or {}
                    -- (its first rule wins, as in its driver)
                    if out[barKey][state] == nil then
                        out[barKey][state] = page == OB.BY_KEY[barKey].page and 0 or page
                        any = true
                    end
                else
                    skipped = skipped + 1
                end
            end
        end
    end
    return any and out or nil, skipped
end

-- DruidActionBarPager's form pages (bar 1; 0 = its "don't switch", the game's page here), or nil
function OB.ReadDABP(class)
    local db = _G.DruidActionBarPagerDB
    if class ~= "DRUID" or type(db) ~= "table" or db.enabled == false or type(db.pages) ~= "table" then return nil end
    local bar1, any = {}, false
    for _, key in ipairs({ "cat", "bear", "moonkin", "travel", "aquatic" }) do
        local page = tonumber(db.pages[key])
        if page and page >= 1 and page <= 10 and page == math.floor(page) then
            bar1[key] = page == 1 and 0 or page
            any = true
        end
    end
    -- its Prowl 0 follows Cat Form
    local prowl = tonumber(db.prowlPage)
    if prowl and prowl >= 1 and prowl <= 10 then bar1.prowl = prowl == 1 and 0 or prowl
    elseif bar1.cat then bar1.prowl = bar1.cat end
    return any and { bar1 = bar1 } or nil, 0
end

OB.IMPORTERS = { { addon = "ActionBarPaging", read = OB.ReadABP }, { addon = "DruidActionBarPager", read = OB.ReadDABP } }

-- once per class and addon, and only into a class with nothing picked yet; one line says so
function OB.ImportPagers()
    local db = OB.GetDb()
    local class = OB.PlayerClass()
    if not (db and class) then return end
    for _, importer in ipairs(OB.IMPORTERS) do
        local mark = importer.addon .. ":" .. class
        db.pagingImported = db.pagingImported or {}
        if not db.pagingImported[mark] and ns.Compat and ns.Compat.Loaded(importer.addon) then
            db.pagingImported[mark] = true
            local mine = db.paging and db.paging[class]
            if not (mine and next(mine)) then
                local pages, skipped = importer.read(class)
                if pages then
                    for barKey, states in pairs(pages) do
                        local picks = OB.Picks(barKey, true)
                        for state, page in pairs(states) do picks[state] = page end
                    end
                    ns.Print(L["Your %s pages are now on FlareUI's action bars, in each bar's Paging section in Edit Mode. FlareUI's bars do the paging now, so you can turn %s off."]:format(importer.addon, importer.addon))
                    if (skipped or 0) > 0 then
                        ns.Print(L["Rules not copied (FlareUI's Paging has no such condition): %d."]:format(skipped))
                    end
                end
            end
        end
    end
end

--------------------------------------------------
-- 5. EDIT MODE: the Paging section (ActionBarsOwn.lua OB.BarSettings): Held Keys, Target, Stances and Forms
--------------------------------------------------
-- the pages a bar can show, by name: its own is No Change; the bars, bar 1's form pages (the player's class), the rest
function OB.PageChoices(def)
    local values = { { text = L["No Change"], value = 0, isRadio = true }, { isDivider = true } }
    local named = { [def.main and 1 or def.page] = true }
    for _, d in ipairs(OB.BARS) do
        if not named[d.page] then
            named[d.page] = true
            values[#values + 1] = { text = d.label or (L["Action Bar"] .. " " .. d.n), value = d.page, isRadio = true }
        end
    end
    local formPage = {}
    for _, entry in ipairs(OB.PAGE_FORMS[OB.PlayerClass() or ""] or {}) do
        local page = OB.GAME_PAGE[entry.key]
        if page and not formPage[page] then formPage[page] = entry end
    end
    local first = true
    for _, page in ipairs(OB.SPARE_PAGES) do
        if formPage[page] and not named[page] then
            if first then values[#values + 1] = { isDivider = true } first = false end
            named[page] = true
            values[#values + 1] = { text = L["Action Bar 1 in %s"]:format(OB.FormLabel(formPage[page])), value = page, isRadio = true }
        end
    end
    first = true
    for _, page in ipairs(OB.SPARE_PAGES) do
        if not named[page] then
            if first then values[#values + 1] = { isDivider = true } first = false end
            named[page] = true
            values[#values + 1] = { text = L["Spare Page %d"]:format(page), value = page, isRadio = true }
        end
    end
    return values
end

-- three rows, each one menu as Bar Text's: a submenu per key combo, target, or stance and
-- form, each holding the page list. The box sums up what's picked. Twenty rows were far too long.
function OB.PageName(def, page)
    for _, v in ipairs(OB.PageChoices(def)) do
        if v.value == page then return v.text end
    end
    return tostring(page)
end

-- the row's states: { label, key, entry } in menu order, with a class title before each class's (Stances and Forms)
function OB.PagingGroups()
    local keys, targets, forms = {}, {}, {}
    for _, entry in ipairs(OB.PAGE_KEYS) do keys[#keys + 1] = { label = OB.KeyLabel(entry), key = entry.key } end
    for _, entry in ipairs(OB.PAGE_TARGETS) do targets[#targets + 1] = { label = entry.label, key = entry.key } end
    for _, class in ipairs(OB.FORM_CLASS_ORDER) do
        local title = LOCALIZED_CLASS_NAMES_MALE and LOCALIZED_CLASS_NAMES_MALE[class] or class
        forms[#forms + 1] = { title = title }
        for _, entry in ipairs(OB.PAGE_FORMS[class]) do
            forms[#forms + 1] = { label = OB.FormLabel(entry), key = entry.key, entry = entry }
        end
    end
    return keys, targets, forms
end

-- the box's text: None (bar 1's stances and forms: Default), one pick by its page, several by their names
function OB.PagingSummary(def, items, isForms)
    local picked = {}
    for _, item in ipairs(items) do
        if item.key then
            local pick = OB.Pick(def, item.key)
            -- (bar 1's forms: No Change is a pick of its own there, instead of the game's page)
            if pick ~= nil and ((isForms and def.main) or pick >= 1) then picked[#picked + 1] = item end
        end
    end
    if #picked == 0 then return (isForms and def.main) and L["Default"] or L["None"] end
    if #picked == 1 then
        local item = picked[1]
        return item.label .. ": " .. OB.PageName(def, OB.ShownPick(def, item.key, item.entry))
    end
    local names = {}
    for _, item in ipairs(picked) do names[#names + 1] = item.label end
    return table.concat(names, ", ")
end

function OB.PagingRow(def, name, items, isForms)
    local LEM = LibStub("FlareEditMode")
    local function Summary() return OB.PagingSummary(def, items, isForms) end
    return { name = name, kind = LEM.SettingType.Dropdown, flarePage = true,
        generator = function(owner, rootDescription)
            local first = true
            for _, item in ipairs(items) do
                if item.title then
                    if not first then ns.MenuDivider(rootDescription) end
                    ns.MenuTitle(rootDescription, item.title)
                else
                    -- the submenu's name carries its page while it changes the bar
                    local shown = OB.ShownPick(def, item.key, item.entry)
                    local text = item.label
                    if shown ~= 0 then text = text .. "  |cffffd100" .. OB.PageName(def, shown) .. "|r" end
                    local sub = rootDescription:CreateButton(text)
                    for _, v in ipairs(OB.PageChoices(def)) do
                        if v.isDivider then
                            ns.MenuDivider(sub)
                        else
                            sub:CreateRadio(v.text,
                                function() return OB.ShownPick(def, item.key, item.entry) == v.value end,
                                function()
                                    OB.SetPick(def, item.key, v.value)
                                    if owner and owner.OverrideText then owner:OverrideText(Summary()) end
                                end)
                        end
                    end
                end
                first = false
            end
            if owner and owner.OverrideText then owner:OverrideText(Summary()) end
        end,
        get = function() return Summary() end,
        -- Edit Mode's Revert Changes: every state's pick in the row (nil: none saved)
        save = function()
            local picks, copy = OB.Picks(def.key), {}
            for _, item in ipairs(items) do if picks and item.key then copy[item.key] = picks[item.key] end end
            return copy
        end,
        restore = function(copy)
            local picks = OB.Picks(def.key, true)
            if not picks then return end
            for _, item in ipairs(items) do if item.key then picks[item.key] = copy[item.key] end end
            OB.ApplyPaging()
        end,
        -- Edit Mode's Reset: every state in the row back to its default, nothing saved
        set = function(_, _, reset)
            if not reset then return end
            local picks = OB.Picks(def.key)
            if not picks then return end
            for _, item in ipairs(items) do if item.key then picks[item.key] = nil end end
            OB.ApplyPaging()
        end }
end

function OB.PagingRows(def)
    local keys, targets, forms = OB.PagingGroups()
    local rows = { OB.PagingRow(def, L["Held Keys"], keys), OB.PagingRow(def, L["Target"], targets),
                   OB.PagingRow(def, L["Stances and Forms"], forms, true) }
    -- their hover text, from the copy doc (ActionBarsOwn.lua OB.Desc)
    local copyKeys = { "ab.bar.pageKeys", "ab.bar.pageTarget", "ab.bar.pageForms" }
    for i, row in ipairs(rows) do row.desc = OB.Desc and OB.Desc(copyKeys[i]) or nil end
    return rows
end
-- (the section's title reaches ns.L as a variable: ns.EditSections)
OB.PAGING_TITLE = L["Paging"]
