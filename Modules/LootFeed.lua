local _, ns = ...
local L = ns.L

--------------------------------------------------
-- LOOT FEED (Quality of Life > Bags and Looting > Loot Feed, off)
-- What you loot floats up beside your character: the item's icon and "+3 Name" in its quality
-- colour, and money in coins, so you don't have to read the chat.
-- Items come from your own loot lines in the chat (the game's LOOT_ITEM_* strings
-- turned into patterns, so every language works and other players' loot never matches); money from
-- the rise in your gold paired with the chat's money line, so a split shows only your share. A repeat
-- of the same item joins its line. Placed in Edit Mode ("FlareUI Loot Feed", samples while it's open).
-- Its font is in Quality of Life > Fonts (tweaks.lootFeedFont); Show Skill-Ups adds "Mining 76" lines
-- from the chat's skill lines.
--------------------------------------------------
local LF = {}
ns.LootFeed = LF
ns.modules["LootFeed"] = LF

local ipairs, select, tonumber, type = ipairs, select, tonumber, type
local math_floor, math_max, math_min = math.floor, math.max, math.min
local tremove = table.remove
local CreateFrame, GetTime = CreateFrame, GetTime
local LEM = LibStub("FlareEditMode")

-- six lines' room (MAX_LINES): the lines rise through it and fade at its top
local WIDTH, HEIGHT = 220, 132
local LIFE = 4.5          -- seconds a line lives
local RISE = 40           -- pixels a second
local FADE_IN, FADE_OUT = 0.4, 0.8
local SPACING = 22        -- between lines (more for a font over 14)
local MAX_LINES = 6
local JOIN = 1.5          -- a repeat this soon joins the line
local PAIR = 1.5          -- the gold rise and the chat's money line arrive this close together
local ICON = 18
local TOP_Y = HEIGHT - ICON
-- money has no icon: its text is the coins themselves (a gold icon reads as gold looted)
local MONEY_ICON = false
local DEFAULTS = { point = "CENTER", x = 220, y = 0 }   -- right of your character
-- At the Cursor (lootFeedPosition "cursor", the default): the feed starts where the pointer is as the
-- first line comes (the corpse you just clicked), a little to its right, and stays there while lines
-- rise; "placed" keeps the Edit Mode spot, and only then does Edit Mode show the frame
local CURSOR_X, CURSOR_Y = 18, -8

-- Alignment (lootFeedAlign): "right" puts the icon on the right, the text
-- before it, and stacks the lines from the holder's right edge (at the cursor: left of the pointer)
local function RightAligned()
    local db = ns.db and ns.db.profile and ns.db.profile.tweaks
    return db and db.lootFeedAlign == "right" or false
end

-- "center" (the default): icon and text centred on the line, the lines stacked from the holder's
-- bottom centre (at the cursor: right above the pointer)
local function Centered()
    local db = ns.db and ns.db.profile and ns.db.profile.tweaks
    return db and db.lootFeedAlign == "center" or false
end

local function AtCursor()
    local db = ns.db and ns.db.profile and ns.db.profile.tweaks
    return not (db and db.lootFeedPosition == "placed")
end

local function GetDb()
    return ns.db and ns.db.profile and ns.db.profile.tweaks
end

local holder
local lines, pool = {}, {}

--------------------------------------------------
-- 1. LINES
--------------------------------------------------
local function NewLine(parent)
    local line = CreateFrame("Frame", nil, parent)
    line:SetSize(WIDTH, ICON)
    line.icon = line:CreateTexture(nil, "ARTWORK")
    line.icon:SetSize(ICON, ICON)
    line.icon:SetPoint("LEFT")
    line.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    -- a border in the item's quality colour, square or round as the auras' (Loot Feed: Square
    -- Icons / Round Icons); the icon clipped to its shape
    line.mask = line:CreateMaskTexture()
    line.mask:SetAllPoints(line.icon)
    line.icon:AddMaskTexture(line.mask)
    line.border = line:CreateTexture(nil, "OVERLAY")
    -- a font object first: SetText errors on a font string with no font yet
    line.text = line:CreateFontString(nil, "OVERLAY", "GameFontNormal")
    line.text:SetPoint("LEFT", line.icon, "RIGHT", 5, 0)
    line.text:SetJustifyH("LEFT")
    return line
end

-- (on by default) an item line's owned count, read from your bags: again on BAG_UPDATE_DELAYED,
-- so the item just looted counts too. In the text, after the looted amount, in the Loot Window's grey:
-- "Linen Cloth x3 (25 in bags)" (a number in the icon's corner would read as the amount looted).
function LF.UpdateOwned(line)
    local db = GetDb()
    local id = type(line.key) == "number" and line.key or nil
    local n = 0
    if id and db and db.lootFeedOwned ~= false and C_Item and C_Item.GetItemCount and line.icon:IsShown() then
        local ok, count = pcall(C_Item.GetItemCount, id)
        if ok and type(count) == "number" then n = count end
    end
    if line.base then
        line.text:SetText(n > 0 and (line.base .. " |cff999999" .. L["(%d in bags)"]:format(n) .. "|r") or line.base)
    end
end
function LF.UpdateAllOwned()
    for _, line in ipairs(lines) do LF.UpdateOwned(line) end
end

-- Quality of Life > Fonts > Loot Feed
local function Font()
    local db = GetDb()
    return db and db.lootFeedFont or {}
end

-- room per line: the font's size and a gap, never under the icon's
local function Spacing()
    return math_max(SPACING, (Font().size or 14) + 8)
end

-- r, g, b nil: the line keeps its colour (a font change)
local function Fill(line, icon, text, r, g, b)
    -- false: no icon, the text starts at the line's left (its right, aligned right)
    local right = RightAligned()
    line.icon:SetShown(icon ~= false)
    line.icon:ClearAllPoints()
    line.text:ClearAllPoints()
    if Centered() then
        -- the text centred, shifted right by half the icon's room so icon and text sit centred together
        line.text:SetJustifyH("CENTER")
        if icon == false then
            line.text:SetPoint("CENTER", line, "CENTER", 0, 0)
        else
            line.icon:SetTexture(icon or 134400)
            line.text:SetPoint("CENTER", line, "CENTER", (ICON + 5) / 2, 0)
            line.icon:SetPoint("RIGHT", line.text, "LEFT", -5, 0)
        end
        line.anchor = "BOTTOM"
    else
    line.icon:SetPoint(right and "RIGHT" or "LEFT")
    line.text:SetJustifyH(right and "RIGHT" or "LEFT")
    if icon == false then
        line.text:SetPoint(right and "RIGHT" or "LEFT", line, right and "RIGHT" or "LEFT", 0, 0)
    else
        line.icon:SetTexture(icon or 134400)
        if right then
            line.text:SetPoint("RIGHT", line.icon, "LEFT", -5, 0)
        else
            line.text:SetPoint("LEFT", line.icon, "RIGHT", 5, 0)
        end
    end
    line.anchor = right and "BOTTOMRIGHT" or "BOTTOMLEFT"
    end
    -- FlareUI's font goes on with the text in place (a blank string can't show if a font took)
    line.text:SetText(text)
    local font = Font()
    local flags = font.flags or "OUTLINE"
    if flags == "NONE" then flags = "" end
    ns.SetFont(line.text, ns.GetFontPath(font.face or "Friz Quadrata TT"), font.size or 14, flags)
    ns.ApplyShadow(line.text, font)
    if r then line.text:SetTextColor(r, g, b) end
    -- the border: the shape picked, in the line's colour (an item's quality, a skill's blue)
    local db = GetDb()
    local border = line.border
    LF.Shape(line.icon, line.mask, border, db and db.lootFeedIcons == "round", ICON)
    if r then border:SetVertexColor(r, g, b) end
    border:SetShown(line.icon:IsShown())
end

-- An icon's shape and border, square or round (also drawn by the settings preview, PreviewSamples.lua)
function LF.Shape(icon, mask, border, round, size)
    border:ClearAllPoints()
    if round then
        mask:SetAtlas("talents-node-circle-mask", TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        border:SetAtlas("talents-node-circle-gray", TextureKitConstants and TextureKitConstants.IgnoreAtlasSize)
        border:SetPoint("TOPLEFT", icon, "TOPLEFT", -2, 2)
        border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", 2, -2)
    else
        mask:SetTexture("Interface\\AddOns\\FlareUI\\Media\\Auras\\IconMask", "CLAMPTOBLACKADDITIVE", "CLAMPTOBLACKADDITIVE")
        border:SetTexture("Interface\\AddOns\\FlareUI\\Media\\Auras\\IconBorder")
        -- the bevel's opening: the icon fills it (out = how far the border reaches past the icon)
        local inset = 6 / 128 * 6 / 7   -- (Auras.lua SQUARE_INSET: the thinner bevel)
        local out = size * inset / (1 - 2 * inset)
        border:SetPoint("TOPLEFT", icon, "TOPLEFT", -out, out)
        border:SetPoint("BOTTOMRIGHT", icon, "BOTTOMRIGHT", out, -out)
    end
end

local function Release(i)
    local line = tremove(lines, i)
    line:Hide()
    pool[#pool + 1] = line
end

local function Smooth(t)
    if t <= 0 then return 0 end
    if t >= 1 then return 1 end
    return t * t * (3 - 2 * t)
end

-- Line Time (tweaks.lootFeedTime, 3 s): how long a line takes to rise through the feed.
-- Longer = a slower rise, so a line stays readable in a fight. 3 s is the base speed (RISE, about 2.9 s).
LF.MAX_TIME, LF.DEFAULT_TIME = 15, 3
function LF.Timing()
    local db = GetDb()
    local seconds = tonumber(db and db.lootFeedTime)
    if not seconds or seconds <= LF.DEFAULT_TIME then return RISE, LIFE end
    seconds = math_min(seconds, LF.MAX_TIME)
    return TOP_Y / seconds, seconds + FADE_OUT
end

local function OnUpdate(self, elapsed)
    -- newest first: each line rises, kept a line's height above the one below it
    local below
    local spacing = Spacing()
    local rise, life = LF.Timing()
    for i = #lines, 1, -1 do
        local line = lines[i]
        line.age = line.age + elapsed
        line.y = line.y + rise * elapsed
        if below then line.y = math_max(line.y, below.y + spacing) end
        below = line
    end
    for i = #lines, 1, -1 do
        local line = lines[i]
        if line.age >= life or line.y >= TOP_Y then
            Release(i)
        else
            local anchor = line.anchor or "BOTTOMLEFT"
            if line.placedAt ~= anchor then line:ClearAllPoints(); line.placedAt = anchor end
            line:SetPoint(anchor, holder, anchor, 0, line.y)
            local fadeIn = Smooth(line.age / FADE_IN)
            local fadeOut = Smooth(math_min((life - line.age) / FADE_OUT, (TOP_Y - line.y) / (rise * FADE_OUT)))
            line:SetAlpha(fadeIn * fadeOut)
        end
    end
    if #lines == 0 then self:SetScript("OnUpdate", nil) end
end

local function ItemText(count, label)
    return count > 1 and (label .. " x" .. count) or label
end

-- plain: label is the whole text (a skill-up), and a repeat replaces it instead of counting up
local function Add(key, icon, label, count, r, g, b, plain)
    if not holder then return end
    -- the same item again, still near the bottom: its count grows
    for _, line in ipairs(lines) do
        if key and line.key == key and line.age < JOIN then
            line.count = line.count + count
            line.age = math_min(line.age, FADE_IN)
            line.base = plain and label or ItemText(line.count, label)
            Fill(line, icon, line.base, r or 1, g or 1, b or 1)
            LF.UpdateOwned(line)
            return
        end
    end
    if #lines >= MAX_LINES then Release(1) end
    -- At the Cursor: a new feed (nothing rising) starts at the pointer
    if #lines == 0 and AtCursor() then
        local x, y = GetCursorPosition()
        -- (offsets are in the holder's own units: its Scale too)
        local scale = holder:GetEffectiveScale()
        holder:ClearAllPoints()
        if Centered() then
            holder:SetPoint("BOTTOM", UIParent, "BOTTOMLEFT", x / scale, y / scale + 16)
        elseif RightAligned() then
            holder:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMLEFT", x / scale - CURSOR_X, y / scale + CURSOR_Y)
        else
            holder:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", x / scale + CURSOR_X, y / scale + CURSOR_Y)
        end
    end
    local line = tremove(pool) or NewLine(holder)
    line.key, line.count, line.age, line.y = key, count, 0, 0
    line.base = (key and not plain) and ItemText(count, label) or label
    Fill(line, icon, line.base, r or 1, g or 1, b or 1)
    LF.UpdateOwned(line)
    line:ClearAllPoints()
    line:SetPoint(line.anchor or "BOTTOMLEFT", holder, line.anchor or "BOTTOMLEFT", 0, 0)
    line.placedAt = line.anchor or "BOTTOMLEFT"
    line:SetAlpha(0)
    line:Show()
    lines[#lines + 1] = line
    holder:SetScript("OnUpdate", OnUpdate)
end

--------------------------------------------------
-- 2. ITEMS (your loot lines in the chat)
--------------------------------------------------
-- the game's sentence as a pattern: "%s" (or "%1$s") is the link, "%d" the count
local function Pattern(format)
    if type(format) ~= "string" then return nil end
    local p = format:gsub("%%%d*%$?s", "\001"):gsub("%%%d*%$?d", "\002")
    p = p:gsub("[%(%)%.%%%+%-%*%?%[%]%^%$]", "%%%0")
    p = p:gsub("\001", "(.+)"):gsub("\002", "(%%d+)")
    -- anchored at the start only: some clients end the line with a colour code or a space
    return "^" .. p
end

local patterns
local function Patterns()
    if patterns then return patterns end
    patterns = {}
    -- the "multiple" sentences first: the single ones would match them too
    for _, name in ipairs({ "LOOT_ITEM_SELF_MULTIPLE", "LOOT_ITEM_PUSHED_SELF_MULTIPLE", "LOOT_ITEM_CREATED_SELF_MULTIPLE",
                            "LOOT_ITEM_SELF", "LOOT_ITEM_PUSHED_SELF", "LOOT_ITEM_CREATED_SELF" }) do
        local p = Pattern(_G[name])
        if p then patterns[#patterns + 1] = p end
    end
    return patterns
end

-- the link and the count in a matched line, whatever order the language puts them in
local function LinkAndCount(...)
    local link, count
    for i = 1, select("#", ...) do
        local v = select(i, ...)
        -- a sentence that did not match gives one nil: skipped, so the next sentence is tried
        if type(v) == "string" then
            if v:find("|H") then link = v elseif tonumber(v) then count = tonumber(v) end
        end
    end
    return link, count or 1
end

local function ItemLine(text)
    for _, p in ipairs(Patterns()) do
        local link, count = LinkAndCount(text:match(p))
        if link then return link, count end
    end
end

-- A line the game says is yours (its 12th argument, the looter's GUID, is your own) with an item link:
-- for a client whose loot sentence the patterns miss. The count is the number after the link's "x",
-- or 1.
local function OwnLine(text, guid)
    if not (canaccessvalue(guid) and guid and guid == UnitGUID("player")) then return nil end
    local link = text:match("|c%x+|Hitem:.-|h.-|h|r") or text:match("|Hitem:.-|h.-|h")
    if not link then return nil end
    local after = text:sub((text:find(link, 1, true) or 1) + #link)
    return link, tonumber(after:match("^%s*[x×]%s*(%d+)")) or 1
end

local function OnLoot(text, guid)
    if type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    local link, count = ItemLine(text)
    if not link then link, count = OwnLine(text, guid) end
    if not link then return end
    local db = GetDb()
    local id = tonumber(link:match("item:(%d+)"))
    local name = link:match("%[(.-)%]") or link
    local quality
    if id and C_Item then
        if C_Item.GetItemQualityByID then
            local ok, q = pcall(C_Item.GetItemQualityByID, id)
            if ok then quality = q end
        end
    end
    -- not cached yet: the link's own colour tells the quality (|cnIQ<n>: or a quality's |cff colour)
    if not quality then
        local iq = link:match("|cnIQ(%d+):")
        quality = iq and tonumber(iq)
        local hex = not quality and link:match("|c(%x%x%x%x%x%x%x%x)")
        if hex and ITEM_QUALITY_COLORS then
            hex = hex:lower()
            for q, c in pairs(ITEM_QUALITY_COLORS) do
                if type(c) == "table" and type(c.hex) == "string" and c.hex:lower() == "|c" .. hex then quality = q break end
            end
        end
    end
    if quality and quality < (db and db.lootFeedQuality or 0) then return end
    local icon = id and C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
    local r, g, b = 1, 1, 1
    local color = quality and ITEM_QUALITY_COLORS and ITEM_QUALITY_COLORS[quality]
    if color then
        r, g, b = color.r, color.g, color.b
    else
        -- not cached yet: the link's own colour
        local hex = link:match("|c%x%x(%x%x%x%x%x%x)")
        if hex then
            r = tonumber(hex:sub(1, 2), 16) / 255
            g = tonumber(hex:sub(3, 4), 16) / 255
            b = tonumber(hex:sub(5, 6), 16) / 255
        end
    end
    Add(id or name, icon, name, count, r, g, b)
end

--------------------------------------------------
-- 2b. SKILL-UPS (Show Skill-Ups): the chat's "Your skill in Mining has increased to 76."
--------------------------------------------------
local skillPattern
local SKILL_ICON = "Interface\\Icons\\INV_Misc_Book_09"
local function OnSkill(text)
    local db = GetDb()
    if not (db and db.lootFeedSkills) or type(text) ~= "string" or (issecretvalue and issecretvalue(text)) then return end
    if skillPattern == nil then skillPattern = Pattern(_G.SKILL_RANK_UP) or false end
    if not skillPattern then return end
    local a, b = text:match(skillPattern)
    if not (a and b) then return end
    -- the skill and its new rank, whatever order the language puts them in
    local name, rank = a, b
    if tonumber(a) and not tonumber(b) then name, rank = b, a end
    -- a profession's own icon where its name is a spell's (Mining, Herbalism...), else a book
    local icon = C_Spell and C_Spell.GetSpellTexture and C_Spell.GetSpellTexture(name) or SKILL_ICON
    Add("skill:" .. name, icon, name .. " " .. rank, 0, 0.45, 0.75, 1, true)
end

--------------------------------------------------
-- 3. MONEY (the rise in your gold, when the chat says it was loot)
--------------------------------------------------
local lastMoney, gain, gainAt, chatAt = 0, 0, 0, 0

local function ShowMoney(amount)
    local db = GetDb()
    if not (db and db.lootFeedMoney ~= false) or amount <= 0 then return end
    local text = GetMoneyString and GetMoneyString(amount, true) or GetCoinTextureString(amount)
    Add(nil, MONEY_ICON, text)
end

local function OnMoney()
    local now = GetMoney()
    local delta = now - lastMoney
    lastMoney = now
    if delta <= 0 then return end
    if GetTime() - chatAt <= PAIR then
        chatAt = 0
        ShowMoney(delta)
    else
        gain, gainAt = delta, GetTime()
    end
end

local function OnMoneyChat()
    if gain > 0 and GetTime() - gainAt <= PAIR then
        ShowMoney(gain)
        gain = 0
    else
        chatAt = GetTime()
    end
end

--------------------------------------------------
-- 4. POSITION (per Edit Mode layout) AND SAMPLES
--------------------------------------------------
local function GetLayoutStore(layoutName)
    local db = GetDb()
    if not db then return nil end
    layoutName = layoutName or LEM:GetActiveLayoutName() or "Modern"
    db.lootFeedLayouts = db.lootFeedLayouts or {}
    -- (a layout with no spot of its own reads the profile's home layout's: ProfileLayout.lua)
    return ns.LayoutHome(db.lootFeedLayouts, layoutName)
end

local function ApplyPosition(layoutName)
    local store = GetLayoutStore(layoutName)
    local pos = (store and store.point) and store or DEFAULTS
    holder:ClearAllPoints()
    holder:SetPoint(pos.point, UIParent, pos.point, pos.x or 0, pos.y or 0)
end

local function OnMoved(_, layoutName, point, x, y)
    local store = GetLayoutStore(layoutName)
    if not store then return end
    store.point, store.x, store.y = point, math_floor(x + 0.5), math_floor(y + 0.5)
end

-- Edit Mode samples: real items (Linen Cloth, Copper Ore, Peacebloom), named in your language as the
-- preview opens, and some money
local SAMPLES = { { 2589, 2 }, { 2770, 1 }, { 2447, 3 } }
local function ShowPreview()
    local preview = holder.preview
    if not preview then
        preview = CreateFrame("Frame", nil, holder)
        preview:SetAllPoints()
        preview.lines = {}
        for i = 1, #SAMPLES + 1 do
            local line = NewLine(preview)
            preview.lines[i] = line
        end
        holder.preview = preview
    end
    for i, line in ipairs(preview.lines) do
        line:ClearAllPoints()
        local anchor = Centered() and "BOTTOM" or RightAligned() and "BOTTOMRIGHT" or "BOTTOMLEFT"   -- (Alignment, as the real lines)
        line:SetPoint(anchor, preview, anchor, 0, (#SAMPLES + 1 - i) * Spacing())
    end
    for i, s in ipairs(SAMPLES) do
        local id, count = s[1], s[2]
        local line = preview.lines[i]
        local icon = C_Item.GetItemIconByID and C_Item.GetItemIconByID(id)
        local name = C_Item.GetItemNameByID and C_Item.GetItemNameByID(id)
        Fill(line, icon, ItemText(count, name or ""), 1, 1, 1)
        -- not in the game's item cache yet: the name comes once it loads
        if not name and Item and Item.CreateFromItemID then
            Item:CreateFromItemID(id):ContinueOnItemLoad(function()
                local loaded = C_Item.GetItemNameByID(id)
                if loaded and line:IsVisible() then Fill(line, icon, ItemText(count, loaded), 1, 1, 1) end
            end)
        end
    end
    Fill(preview.lines[#SAMPLES + 1], MONEY_ICON, GetMoneyString and GetMoneyString(12345, true) or "1 23 45", 1, 1, 1)
    preview:Show()
end

--------------------------------------------------
-- 5. SETUP
--------------------------------------------------
-- Position changed in the settings: back to the Edit Mode spot, or to the cursor next time
function LF:Refresh()
    if not holder then return end
    if not AtCursor() then ApplyPosition() end
end

-- Fonts changed: the lines up now and the Edit Mode samples
function LF:ApplyFont()
    if not holder then return end
    for _, line in ipairs(lines) do
        -- (a line without an icon, money, keeps none)
        Fill(line, line.icon:IsShown() and (line.icon:GetTexture() or 134400) or false, line.text:GetText() or "")
    end
    if holder.preview and holder.preview:IsShown() then ShowPreview() end
end

function LF:ShouldLoad()
    local db = GetDb()
    return db and ns.BagModuleOn() and db.lootFeed or false
end

function LF:Init()
    if holder then return end
    holder = CreateFrame("Frame", "FlareUI_LootFeed", UIParent)
    holder:SetSize(WIDTH, HEIGHT)
    holder:SetFrameStrata("FULLSCREEN_DIALOG")   -- above every window (bag addons draw theirs high)
    holder:SetClampedToScreen(true)
    ApplyPosition()
    LEM:AddFrame(holder, OnMoved, DEFAULTS, L["FlareUI Loot Feed"])
    -- Scale, as Loot Rolls and Toasts: tweaks.lootFeedScale, 1 unset; at the cursor too
    local function ApplyScale()
        local db = GetDb()
        holder:SetScale(db and tonumber(db.lootFeedScale) or 1)
    end
    ApplyScale()
    LEM:AddFrameSettings(holder, ns.EditSection("Frame", {
        { name = L["Scale"], kind = LEM.SettingType.Slider, default = 100, minValue = 50, maxValue = 200, valueStep = 5,
          get = function() local db = GetDb(); return math_floor((db and tonumber(db.lootFeedScale) or 1) * 100 + 0.5) end,
          set = function(_, value)
              local db = GetDb()
              if not db then return end
              db.lootFeedScale = value ~= 100 and value / 100 or nil
              ApplyScale()
          end },
    }))
    LEM:RegisterCallback("layout", function(layoutName) ApplyPosition(layoutName) end)
    -- At the Cursor: nothing to place, so Edit Mode leaves the frame out
    -- in Edit Mode one layer down, behind Blizzard's Edit Mode dialog (DIALOG), as Loot Rolls;
    -- out of it, above every window again
    LEM:RegisterCallback("enter", function()
        holder:SetFrameStrata("HIGH")
        if AtCursor() then holder:Hide() else holder:Show(); ShowPreview() end
    end)
    LEM:RegisterCallback("exit", function()
        holder:SetFrameStrata("FULLSCREEN_DIALOG")
        if holder.preview then holder.preview:Hide() end
        holder:Show()
        if not AtCursor() then ApplyPosition() end
    end)

    lastMoney = GetMoney()
    local events = CreateFrame("Frame")
    events:RegisterEvent("CHAT_MSG_LOOT")
    events:RegisterEvent("CHAT_MSG_MONEY")
    events:RegisterEvent("PLAYER_MONEY")
    events:RegisterEvent("CHAT_MSG_SKILL")
    events:RegisterEvent("BAG_UPDATE_DELAYED")
    events:SetScript("OnEvent", function(_, event, text, ...)
        if event == "BAG_UPDATE_DELAYED" then
            if lines[1] then LF.UpdateAllOwned() end
        elseif event == "CHAT_MSG_LOOT" then
            OnLoot(text, (select(11, ...)))   -- the 12th argument: the looter's GUID
        elseif event == "CHAT_MSG_SKILL" then
            OnSkill(text)
        elseif event == "CHAT_MSG_MONEY" then
            OnMoneyChat()
        else
            OnMoney()
        end
    end)
end
