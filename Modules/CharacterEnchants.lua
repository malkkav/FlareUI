local _, ns = ...
local L = ns.L

--------------------------------------------------
-- CHARACTER SHEET ENCHANTS (Quality of Life > Gameplay > Convenience > Character Sheet Enchants):
-- a small square beside each slot, towards the model: the enchanting icon on an enchanted item, and with
-- "missing" a red X on gear that takes one and has none; pointing at it names the enchant. A square with a
-- tooltip, as text there is cut off. One icon for every enchant.
-- Blizzard's sheet is only added to, never moved.
-- tweaks.charEnchants: "off" (default), or the ticked parts of a toggle dropdown: "show", "missing", "show,missing"
--------------------------------------------------
local CE = {}
ns.CharacterEnchants = CE

-- the sheet's columns: text right of the left column, left of the right column, above the weapons
CE.LEFT = { "Head", "Neck", "Shoulder", "Back", "Chest", "Shirt", "Tabard", "Wrist" }
CE.RIGHT = { "Hands", "Waist", "Legs", "Feet", "Finger0", "Finger1", "Trinket0", "Trinket1" }
CE.BOTTOM = { "MainHand", "SecondaryHand", "Ranged" }
-- slots that take a permanent enchant (Enchanting's, plus the head, shoulder and leg ones from reputation)
CE.ENCHANTABLE = { Head = true, Shoulder = true, Back = true, Chest = true, Wrist = true, Hands = true,
                   Legs = true, Feet = true, MainHand = true, SecondaryHand = true, Ranged = true }
CE.SIZE = 18            -- the square's side
CE.GAP = 4              -- from the slot
CE.ICON = "Interface\\Icons\\Trade_Engraving"   -- Enchanting's own icon
CE.MISSING = "UI-LFG-DeclineMark"                -- Blizzard's red X (READY_CHECK_NOT_READY_TEXTURE)
CE.GREEN = { 0.1, 1, 0.1 }
CE.RED = { 1, 0.25, 0.25 }
CE.icons = {}           -- slot button -> its square
CE.cache = {}           -- item link -> enchant text ("" for none)

function CE.Mode()
    local db = ns.db and ns.db.profile and ns.db.profile.tweaks
    if db and db.enabled == false then return "off" end   -- (Quality of Life off: its rows grey, so nothing shows)
    local mode = type(db and db.charEnchants) == "string" and db.charEnchants or "off"
    local show, missing = mode:find("show", 1, true) ~= nil, mode:find("missing", 1, true) ~= nil
    if show and missing then return "show,missing" end
    return show and "show" or missing and "missing" or "off"
end

-- "Enchanted: %s" in the player's language, so only the enchant's own words are kept
function CE.Bare(text)
    local fmt = ENCHANTED_TOOLTIP_LINE
    if type(fmt) == "string" and fmt:find("%s", 1, true) then
        local before, after = fmt:match("^(.-)%%s(.*)$")
        if before and before ~= "" and text:sub(1, #before) == before then text = text:sub(#before + 1) end
        if after and after ~= "" and text:sub(-#after) == after then text = text:sub(1, -#after - 1) end
    end
    return (text:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", ""):gsub("^%s+", ""):gsub("%s+$", ""))
end

-- the item's permanent enchant from its tooltip ("+7 Agility", "Crusader"); "" with none, nil when unreadable
function CE.EnchantOf(slotID, link)
    local id = link:match("item:%-?%d+:(%d*)")
    if not id or id == "" or id == "0" then return "" end
    if CE.cache[link] then return CE.cache[link] end
    local get = C_TooltipInfo and C_TooltipInfo.GetInventoryItem
    if not get then return nil end
    local ok, data = pcall(get, "player", slotID)
    if not (ok and type(data) == "table" and type(data.lines) == "table") then return nil end
    local kind = Enum and Enum.TooltipDataLineType and Enum.TooltipDataLineType.ItemEnchantmentPermanent or 15
    for _, line in ipairs(data.lines) do
        local text = line.leftText
        if line.type == kind and type(text) == "string" and (not canaccessvalue or canaccessvalue(text)) then
            text = CE.Bare(text)
            if text ~= "" then
                CE.cache[link] = text
                return text
            end
        end
    end
    -- an enchant ID with no line yet: the item's data isn't in, so not remembered
    return nil
end

-- an off hand takes one as a weapon or a shield, the ranged slot only as a bow, gun or crossbow (a scope)
function CE.CanEnchant(name, link)
    if not CE.ENCHANTABLE[name] then return false end
    if name ~= "SecondaryHand" and name ~= "Ranged" then return true end
    local get = (C_Item and C_Item.GetItemInfoInstant) or GetItemInfoInstant
    if not get then return false end
    local _, _, _, _, _, class, sub = get(link)
    if name == "Ranged" then return class == 2 and (sub == 2 or sub == 3 or sub == 18) end
    return class == 2 or (class == 4 and sub == 6)
end

-- what the square says when pointed at: the enchant in green, or "No Enchant" in red
function CE.OnEnter(self)
    if not self.text then return end
    if ns.OwnGameTooltip then ns.OwnGameTooltip(self, "ANCHOR_RIGHT") else GameTooltip:SetOwner(self, "ANCHOR_RIGHT") end
    local c = self.missing and CE.RED or CE.GREEN
    GameTooltip:SetText(self.text, c[1], c[2], c[3])
    GameTooltip:Show()
end

function CE.Icon(button, side)
    local b = CE.icons[button]
    if b then return b end
    b = CreateFrame("Frame", nil, button)
    b:SetSize(CE.SIZE, CE.SIZE)
    b:SetFrameLevel(button:GetFrameLevel() + 2)
    if side == "left" then
        b:SetPoint("LEFT", button, "RIGHT", CE.GAP, 0)
    elseif side == "right" then
        b:SetPoint("RIGHT", button, "LEFT", -CE.GAP, 0)
    else
        b:SetPoint("BOTTOM", button, "TOP", 0, CE.GAP)
    end
    -- a thin dark edge round the icon, as on Blizzard's small item icons
    b.edge = b:CreateTexture(nil, "BACKGROUND")
    b.edge:SetAllPoints()
    b.edge:SetColorTexture(0, 0, 0, 0.8)
    b.icon = b:CreateTexture(nil, "ARTWORK")
    b.icon:SetPoint("TOPLEFT", 1, -1)
    b.icon:SetPoint("BOTTOMRIGHT", -1, 1)
    b.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    b.mark = b:CreateTexture(nil, "OVERLAY")
    b.mark:SetPoint("TOPLEFT", 2, -2)
    b.mark:SetPoint("BOTTOMRIGHT", -2, 2)
    b.mark:SetAtlas(CE.MISSING)
    b:EnableMouse(true)
    b:SetScript("OnEnter", CE.OnEnter)
    b:SetScript("OnLeave", GameTooltip_Hide)
    b:Hide()
    CE.icons[button] = b
    return b
end

-- loaded: called once the item's data came in
function CE.UpdateSlot(name, side, mode, loaded)
    local button = _G["Character" .. name .. "Slot"]
    if not button then return end
    local b = CE.icons[button]
    if mode == "off" then
        if b then b:Hide() end
        return
    end
    b = CE.Icon(button, side)
    b:Hide()
    local slotID = button:GetID()
    local link = slotID and GetInventoryItemLink("player", slotID)
    if not link then return end
    local text = CE.EnchantOf(slotID, link)
    if text == nil then
        -- the item isn't loaded yet: again once it is. Only once: an enchant the game has no line for would ask forever
        if loaded then return end
        local item = Item and Item.CreateFromItemLink and Item:CreateFromItemLink(link)
        if item and not item:IsItemEmpty() then
            item:ContinueOnItemLoad(function()
                if GetInventoryItemLink("player", slotID) == link then CE.UpdateSlot(name, side, CE.Mode(), true) end
            end)
        end
        return
    end
    local missing = false
    if text ~= "" then
        if not mode:find("show", 1, true) then return end   -- (Show Missing alone: only the gaps)
    elseif mode:find("missing", 1, true) and CE.CanEnchant(name, link) then
        text, missing = L["No Enchant"], true
    else
        return
    end
    b.text, b.missing = text, missing
    -- enchanted: Enchanting's icon; missing: the same, greyed, under a red X
    b.icon:SetTexture(CE.ICON)
    b.icon:SetDesaturated(missing)
    b.icon:SetAlpha(missing and 0.5 or 1)
    b.mark:SetShown(missing)
    b:Show()
end

-- gear events only while on and the sheet is open: its OnShow reads every slot again anyway
function CE.Listen(on)
    on = on and true or false
    if on == CE.listening then return end
    CE.listening = on
    if on then
        CE.events:RegisterUnitEvent("UNIT_INVENTORY_CHANGED", "player")
        CE.events:RegisterEvent("PLAYER_EQUIPMENT_CHANGED")
    else
        CE.events:UnregisterEvent("UNIT_INVENTORY_CHANGED")
        CE.events:UnregisterEvent("PLAYER_EQUIPMENT_CHANGED")
    end
end

function CE.Update()
    local frame = _G.CharacterFrame
    local mode = CE.Mode()
    local open = frame and frame:IsShown()
    CE.Listen(mode ~= "off" and open)
    if mode ~= "off" and not open then return end
    for _, name in ipairs(CE.LEFT) do CE.UpdateSlot(name, "left", mode) end
    for _, name in ipairs(CE.RIGHT) do CE.UpdateSlot(name, "right", mode) end
    for _, name in ipairs(CE.BOTTOM) do CE.UpdateSlot(name, "bottom", mode) end
end

function CE.StopListening() CE.Listen(false) end

CE.events = CreateFrame("Frame")
CE.events:RegisterEvent("PLAYER_LOGIN")
CE.events:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        local frame = _G.CharacterFrame
        if frame then
            frame:HookScript("OnShow", CE.Update)
            frame:HookScript("OnHide", CE.StopListening)
        end
        return
    end
    -- an enchant put on an item changes its link, so the cache never holds a stale one (off since: unregistered)
    CE.Update()
end)
