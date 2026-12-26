local _, ns = ...
local L = ns.L

--------------------------------------------------
-- EQUIPMENT SETS (all off: the talent sets in Quality of Life > Gameplay > Combat, the two vendor switches in
-- Bags & Looting > Bank & Vendor; the Data Bar's Equipment Set)
-- The Equipment Manager's sets: which one you wear, a set for each of your two talent groups, an offer to
-- buy back a set item you sold, and a stop on the first right-click that would sell one.
-- Never C_EquipmentSet.GetItemLocations: for some sets it can close the game.
--------------------------------------------------
local E = {}
ns.EquipmentSets = E

local ipairs, pairs, type, tonumber = ipairs, pairs, type, tonumber

E.RETRY, E.GIVE_UP = 0.15, 8   -- seconds between two tries to put a set on, and in all
E.SETTLE = 5                   -- seconds after login before a change of talents counts
E.MATCH = 3                    -- seconds between an item leaving the bags and turning up in Buyback
E.AGAIN = 3                    -- seconds a second right-click has to sell the item after all
E.ICON = 132624                -- a chest piece, for no set at all

local function Db()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and tweaks or nil
end
-- the vendor switches go with Bags & Looting, not with Quality of Life
local function VendorDb()
    return ns.BagModuleOn() and ns.db.profile.tweaks or nil
end
local function Plain(value) return not canaccessvalue or canaccessvalue(value) end
local function Refuse(text)
    if UIErrorsFrame and text then UIErrorsFrame:AddMessage(text, 1, 0.25, 0.25) end
end
local function Say(text) ns.Print(text) end

--------------------------------------------------
-- 1. THE SETS, AND THE ONE YOU WEAR
--------------------------------------------------
-- { id, name, icon, worn (all of it), pieces, on (pieces worn) }, or nil when there is no such set
function E.Info(id)
    local api = C_EquipmentSet
    if not (api and id) then return nil end
    local name, icon, _, worn, pieces, on = api.GetEquipmentSetInfo(id)
    if not name then return nil end
    return { id = id, name = name, icon = icon, worn = worn == true, pieces = pieces or 0, on = on or 0 }
end

function E.List()
    local list = {}
    for _, id in ipairs(C_EquipmentSet and C_EquipmentSet.GetEquipmentSetIDs() or {}) do list[#list + 1] = E.Info(id) end
    return list
end

-- A set is remembered by its number and name: the game gives a deleted set's number to the next one made.
-- Returns the set's number, or nil when it is gone.
function E.Resolve(saved)
    if type(saved) ~= "table" then return nil end
    local info = E.Info(saved.id)
    if info and info.name == saved.name then
        saved.lost = nil
        return info.id
    end
    for _, set in ipairs(E.List()) do
        if set.name == saved.name then
            saved.id, saved.lost = set.id, nil
            return set.id
        end
    end
    -- the same number under another name: renamed, unless the set was seen gone in between
    if info and not saved.lost then
        saved.name = info.name
        return info.id
    end
    return nil
end
-- (EQUIPMENT_SETS_CHANGED: renames are followed, deleted sets are marked)
function E.Follow()
    wipe(E.firstNames)
    local char = ns.CharDB()
    local talents = type(char.setTalents) == "table" and char.setTalents or {}
    for _, saved in ipairs({ talents[1] or false, talents[2] or false, char.setWorn or false }) do
        if saved and not E.Resolve(saved) then saved.lost = true end
    end
end

-- The set you wear, or the last one you wore whole: it keeps its name while a piece is changed. Two sets can
-- be worn at once (one ignores some slots): the last one put on is it.
function E.Worn()
    local char = ns.CharDB()
    local last = E.Info(E.Resolve(char.setWorn))
    if last and last.worn then return last end
    for _, set in ipairs(E.List()) do
        if set.worn then
            char.setWorn = { id = set.id, name = set.name }
            return set
        end
    end
    return last
end

-- why no set can be put on right now, or nil
function E.Busy(id)
    if InCombatLockdown() then return ERR_NOT_IN_COMBAT or "Can't do that in combat" end
    if UnitCastingInfo("player") ~= nil or UnitChannelInfo("player") ~= nil or C_EquipmentSet.EquipmentSetContainsLockedItems(id) then
        return ERR_CLIENT_LOCKED_OUT or "Can't do that right now"
    end
    return nil
end
function E.Wear(id)
    local busy = E.Busy(id)
    if busy then Refuse(busy) return false end
    E.waiting = nil   -- (the player's own pick beats one still on its way)
    C_EquipmentSet.UseEquipmentSet(id)
    return true
end

-- Saves what you wear to a set, keeping the slots the set ignores: the game takes those from the list the
-- Equipment Manager fills when it opens
function E.Save(id)
    local api = C_EquipmentSet
    if not E.Info(id) then return end
    if InCombatLockdown() then Refuse(ERR_NOT_IN_COMBAT) return end
    api.ClearIgnoredSlotsForSave()
    for slot, ignored in pairs(api.GetIgnoredSlots(id) or {}) do
        if ignored then api.IgnoreSlotForSave(slot) end
    end
    api.SaveEquipmentSet(id)
    api.ClearIgnoredSlotsForSave()
    ns.CharDB().setWorn = { id = id, name = E.Info(id).name }
end
ns.Dialogs["FLAREUI_SAVE_SET"] = {
    text = L["Save the gear you're wearing to your %s set?\n\nThis replaces what the set holds now."],
    button1 = L["Save"], button2 = L["Cancel"], hideOnEscape = true,
    OnAccept = function(id) E.Save(id) end,
}

--------------------------------------------------
-- 2. THE DATA BAR'S ITEM (DataBar.lua UNITS.equipment)
--------------------------------------------------
E.SLOTS = { "HEADSLOT", "NECKSLOT", "SHOULDERSLOT", "SHIRTSLOT", "CHESTSLOT", "WAISTSLOT", "LEGSSLOT", "FEETSLOT", "WRISTSLOT",
    "HANDSSLOT", "FINGER0SLOT", "FINGER1SLOT", "TRINKET0SLOT", "TRINKET1SLOT", "BACKSLOT", "MAINHANDSLOT", "SECONDARYHANDSLOT",
    "RANGEDSLOT", "TABARDSLOT" }

function E.BarText()
    local set = E.Worn()
    if not set then return L["No Set"] end
    if set.worn then return set.name end
    return ("%s %d/%d"):format(set.name, set.on, set.pieces)
end
function E.BarIcon(texture)
    local set = E.Worn()
    texture:SetTexture(set and set.icon or E.ICON)
    texture:SetDesaturated(not (set and set.worn))
    return true
end
-- the pieces of the set you don't wear: { slot's name, item }
function E.Missing(id)
    local out, items = {}, C_EquipmentSet.GetItemIDs(id) or {}
    local ignored = C_EquipmentSet.GetIgnoredSlots(id) or {}
    for slot, label in ipairs(E.SLOTS) do
        local item = items[slot]
        -- (0 and 1 stand for an empty and an ignored slot)
        if item and item > 1 and not ignored[slot] and GetInventoryItemID("player", slot) ~= item then
            local name, link = C_Item.GetItemInfo(item)
            out[#out + 1] = { slot = _G[label] or label, item = link or name or "..." }
        end
    end
    return out
end
function E.BarTip()
    GameTooltip:AddLine(L["Equipment Set"])
    local set = E.Worn()
    if set then
        GameTooltip:AddDoubleLine(set.name, ("%d/%d"):format(set.on, set.pieces), 1, 1, 1, 1, 1, 1)
        for _, piece in ipairs(set.worn and {} or E.Missing(set.id)) do
            GameTooltip:AddDoubleLine(piece.slot, piece.item, 0.7, 0.7, 0.7, 1, 1, 1)
        end
    elseif #E.List() == 0 then
        GameTooltip:AddLine(L["Make sets in the Equipment Manager on your character sheet."], 1, 1, 1, true)
        return
    end
    if ns.IsGamepadUI() then return end
    GameTooltip:AddLine(L["Click: Change Set"], 0.7, 0.7, 0.7)
    GameTooltip:AddLine(L["Right-click: Save Worn Gear to a Set"], 0.7, 0.7, 0.7)
end
function E.WearMenu(owner)
    local list = E.List()
    if #list == 0 then return end
    GameTooltip_Hide()
    local worn = E.Worn()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        ns.MenuTitle(root, L["Equipment Sets"])
        for _, set in ipairs(list) do
            root:CreateRadio(set.name, function(id) return worn ~= nil and worn.worn and worn.id == id end, function(id)
                E.Wear(id)
                return MenuResponse and MenuResponse.CloseAll   -- (a radio button keeps its menu open, still on the old set)
            end, set.id)
        end
    end)
end
function E.SaveMenu(owner)
    local list = E.List()
    if #list == 0 then return end
    GameTooltip_Hide()
    MenuUtil.CreateContextMenu(owner, function(_, root)
        ns.MenuTitle(root, L["Save Worn Gear To"])
        for _, set in ipairs(list) do
            root:CreateButton(set.name, function() ns.ShowDialog("FLAREUI_SAVE_SET", "|cffffd100" .. set.name .. "|r", set.id) end)
        end
    end)
end

--------------------------------------------------
-- 3. A SET FOR EACH TALENT GROUP
-- Kept per character (ns.CharDB().setTalents). Blizzard's own "assign to a spec" can't tell the two groups apart.
-- Acts on a change of group alone: never at login, nor when a dropdown is set.
--------------------------------------------------
function E.Group()
    local api = C_SpecializationInfo
    local group = api and api.GetActiveSpecGroup and api.GetActiveSpecGroup()
    return (group == 1 or group == 2) and group or nil
end
function E.TalentSet(group)
    local saved = ns.CharDB().setTalents
    return E.Resolve(type(saved) == "table" and saved[group] or nil) or "none"
end
function E.SetTalentSet(group, id)
    local char = ns.CharDB()
    if type(char.setTalents) ~= "table" then char.setTalents = {} end
    local info = E.Info(tonumber(id))
    char.setTalents[group] = info and { id = info.id, name = info.name } or nil
end
function E.TalentChoices()
    local list = { { "none", L["None"] } }
    for i, set in ipairs(E.List()) do
        if i == 1 then list[#list + 1] = { divider = true } end
        list[#list + 1] = { set.id, set.name }
    end
    return list
end

function E.TryTalentSet(job)
    if E.waiting ~= job then return end
    local set = E.Info(job.id)
    if not set or set.worn then E.waiting = nil return end
    if not E.Busy(job.id) then
        E.waiting = nil
        E.expected = job.id   -- (Swapped tells what stayed behind)
        if C_EquipmentSet.UseEquipmentSet(job.id) == false then
            E.expected = nil
            Say(L["Your %s set couldn't be put on."]:format(set.name))
        end
        return
    end
    if GetTime() - job.at >= E.GIVE_UP then
        E.waiting = nil
        Say(L["Your %s set couldn't be put on."]:format(set.name))
        return
    end
    C_Timer.After(E.RETRY, function() E.TryTalentSet(job) end)
end
function E.TalentsChanged()
    local group = E.Group()
    if not group or group == E.group then return end
    E.group = group
    if not E.settled then return end
    E.waiting = nil
    local id = Db() and E.TalentSet(group)
    if not id or id == "none" then return end
    local job = { id = id, at = GetTime() }
    E.waiting = job
    -- (the change itself may still hold the character for a moment)
    C_Timer.After(E.RETRY, function() E.TryTalentSet(job) end)
end

-- EQUIPMENT_SWAP_FINISHED
function E.Swapped(done, id)
    local set = E.Info(id)
    if set and (done or set.worn) then ns.CharDB().setWorn = { id = set.id, name = set.name } end
    if set and E.expected == id then
        E.expected = nil
        -- (a moment later: the last pieces may still be on their way)
        C_Timer.After(0.5, function()
            local now = E.Info(id)
            if now and now.on < now.pieces then
                Say(L["Your %s set isn't complete: %d of %d pieces are on."]:format(now.name, now.on, now.pieces))
            end
        end)
    end
end

--------------------------------------------------
-- 4. AT A VENDOR: WHICH BAG ITEMS ARE IN A SET
--------------------------------------------------
-- a bag item's sets as the game names them ("Tank, PvP"), or nil
function E.SetNames(bag, slot)
    local api = C_Container and C_Container.GetContainerItemEquipmentSetInfo
    if not (api and bag and slot) then return nil end
    local ok, inSet, names = pcall(api, bag, slot)
    if not (ok and Plain(inSet) and Plain(names)) or inSet ~= true then return nil end
    return type(names) == "string" and names ~= "" and names or nil
end
-- the first of them. The game parts them with commas, which a set's own name may hold too: the longest set
-- name the list starts with. (kept until a set changes: the bags ask for every set item on each redraw)
E.firstNames = {}
function E.FirstName(names)
    if not names then return nil end
    local best = E.firstNames[names]
    if best then return best end
    for _, set in ipairs(E.List()) do
        local rest = names:sub(#set.name + 1)
        if names:sub(1, #set.name) == set.name and (rest == "" or rest:match("^%s*,")) and (not best or #set.name > #best) then
            best = set.name
        end
    end
    best = best or names:match("^%s*([^,]+)")
    E.firstNames[names] = best
    return best
end

-- an item without what may differ between a bag's link and Buyback's: its number, enchant, gems and suffix
function E.Key(link)
    if not (link and Plain(link)) or type(link) ~= "string" then return nil end
    local text = link:match("item:([%-%d:]+)")
    if not text then return nil end
    local parts = {}
    for part in (text .. ":"):gmatch("([%-%d]*):") do
        parts[#parts + 1] = part == "0" and "" or part
        if #parts == 7 then break end
    end
    for i = #parts + 1, 7 do parts[i] = "" end
    return table.concat(parts, ":")
end

--------------------------------------------------
-- 5. OFFER TO BUY BACK (tweaks.setBuyBack)
-- A set item that leaves the bags as the same item turns up in Buyback was sold. No bag button is touched.
--------------------------------------------------
function E.ReadBags()
    local count, names, links = {}, {}, {}
    for bag = 0, NUM_BAG_SLOTS or 4 do
        for slot = 1, C_Container.GetContainerNumSlots(bag) or 0 do
            local set = E.SetNames(bag, slot)
            local link = set and C_Container.GetContainerItemLink(bag, slot)
            local key = E.Key(link)
            if key then count[key], names[key], links[key] = (count[key] or 0) + 1, set, link end
        end
    end
    return count, names, links
end
function E.ReadBuyback()
    local count = {}
    for i = 1, GetNumBuybackItems() or 0 do
        local key = E.Key(GetBuybackItemLink(i))
        if key then count[key] = (count[key] or 0) + 1 end
    end
    return count
end

local function Note(list, before, now, shop)
    for key, n in pairs(before) do
        for _ = 1, n - (now[key] or 0) do
            list[#list + 1] = { key = key, at = GetTime(), name = E.FirstName(shop.names[key]), link = shop.links[key] }
        end
    end
end
local function DropOld(list)
    for i = #list, 1, -1 do if GetTime() - list[i].at > E.MATCH then table.remove(list, i) end end
end
function E.CheckSold()
    local shop = E.shop
    if not shop then return end
    local bags, names, links = E.ReadBags()
    local back = E.ReadBuyback()
    DropOld(shop.gone)
    DropOld(shop.came)
    Note(shop.gone, shop.bags, bags, shop)
    Note(shop.came, back, shop.back, shop)
    shop.bags, shop.back = bags, back
    for key, name in pairs(names) do shop.names[key], shop.links[key] = name, links[key] end
    -- the bags and Buyback can answer in either order
    for i = #shop.gone, 1, -1 do
        for j = #shop.came, 1, -1 do
            if shop.gone[i].key == shop.came[j].key then
                shop.offers[#shop.offers + 1] = table.remove(shop.gone, i)
                table.remove(shop.came, j)
                break
            end
        end
    end
    E.NextOffer()
end
-- several updates come with one sale: read once
function E.QueueCheck()
    local shop = E.shop
    if not shop or shop.queued then return end
    shop.queued = true
    C_Timer.After(0.1, function()
        shop.queued = nil
        if E.shop == shop then E.CheckSold() end
    end)
end

function E.NextOffer()
    local shop = E.shop
    if not shop or shop.asking then return end
    local offer = table.remove(shop.offers, 1)
    if not offer then return end
    shop.asking = offer
    ns.ShowDialog("FLAREUI_BUY_BACK", L["You sold %s.\n\nIt's part of your %s set."]:format(offer.link or "?", offer.name or "?"), offer)
end
-- the newest one of that item: Buyback adds at the end
function E.BuyBack(offer)
    if not (E.shop and offer) then return end
    for i = GetNumBuybackItems() or 0, 1, -1 do
        if E.Key(GetBuybackItemLink(i)) == offer.key then BuybackItem(i) return end
    end
end
local function Answered(offer)
    local shop = E.shop
    if not shop or shop.asking ~= offer then return end
    shop.asking = nil
    E.NextOffer()
end
ns.Dialogs["FLAREUI_BUY_BACK"] = {
    text = "%s", button1 = L["Buy Back"], button2 = L["Keep Sold"], hideOnEscape = true, uninvited = true,
    OnAccept = function(offer) E.BuyBack(offer) Answered(offer) end,
    OnCancel = function(offer) Answered(offer) end,
}

--------------------------------------------------
-- 6. STOP THE FIRST CLICK (tweaks.setSellGuard)
-- A plain frame of ours lies over the slot you point at while it holds a set item and a vendor is open. It takes
-- the right-click and says so, then steps aside: the second one is a click on Blizzard's own button, which no
-- FlareUI code runs in, before or after. Nothing is put on the button, not even a hook: Blizzard announces the
-- slot you point at (EventRegistry). An addon's script on a bag button stops items from being used, so keep it so.
-- Left-clicks and the tooltip pass through. Never in a fight.
--------------------------------------------------
E.allowed = {}   -- bag -> slot -> until when a right-click may sell

function E.GuardOn()
    local db = VendorDb()
    return db ~= nil and db.setSellGuard == true and E.atVendor == true and not InCombatLockdown() and not ns.IsGamepadUI()
end
function E.HideGuard()
    if E.guard then E.guard:Hide() end
    E.guarded = nil
end
local function BuildGuard()
    local guard = CreateFrame("Frame", nil, UIParent)
    guard:Hide()
    guard:EnableMouse(true)
    -- (both only outside a fight, as GuardOn has it)
    guard:SetPropagateMouseMotion(true)
    guard:SetPassThroughButtons("LeftButton", "MiddleButton", "Button4", "Button5")
    guard:SetScript("OnMouseUp", function(_, button) if button == "RightButton" then E.Stopped() end end)
    guard:SetScript("OnUpdate", function(self) if not self:IsMouseOver() then E.HideGuard() end end)
    return guard
end
function E.Point(button)
    if not (button and button.GetBagID and button.GetID) then return end
    E.pointed = button
    if not E.GuardOn() then E.HideGuard() return end
    local bag, slot = button:GetBagID(), button:GetID()
    local free = E.allowed[bag] and E.allowed[bag][slot]
    if (free and free > GetTime()) or not E.SetNames(bag, slot) then E.HideGuard() return end
    if E.guarded == button and E.guard:IsShown() then return end
    local guard = E.guard or BuildGuard()
    E.guard, E.guarded = guard, button
    guard:SetFrameStrata(button:GetFrameStrata())
    guard:SetFrameLevel(math.min(9000, button:GetFrameLevel() + 50))
    guard:ClearAllPoints()
    guard:SetAllPoints(button)
    guard:Show()
end
function E.Stopped()
    local button = E.guarded
    if not button then return end
    local bag, slot = button:GetBagID(), button:GetID()
    local name = E.FirstName(E.SetNames(bag, slot))
    E.HideGuard()
    if not name then return end
    E.allowed[bag] = E.allowed[bag] or {}
    E.allowed[bag][slot] = GetTime() + E.AGAIN
    Refuse(L["Part of your %s set. Right-click again to sell it."]:format(name))
    -- still pointed at when the time is up: covered again
    C_Timer.After(E.AGAIN + 0.05, function()
        if E.atVendor and button:IsVisible() and button:IsMouseOver() then E.Point(button) end
    end)
end

-- the vendor opened (the interact key) or a fight ended with the pointer already on an item: no slot says so again
function E.PointAgain()
    local button = E.pointed
    if E.GuardOn() and button and button:IsVisible() and button:IsMouseOver() then E.Point(button) end
end

--------------------------------------------------
-- 7. EVENTS
--------------------------------------------------
function E.OpenVendor()
    E.atVendor = true
    local db = VendorDb()
    if db and db.setBuyBack and not E.shop then
        local bags, names, links = E.ReadBags()
        E.shop = { bags = bags, names = names, links = links, back = E.ReadBuyback(), gone = {}, came = {}, offers = {} }
    end
    E.PointAgain()
end
function E.CloseVendor()
    E.atVendor = nil
    E.HideGuard()
    E.allowed = {}
    if E.shop then
        E.shop = nil
        ns.CancelDialog("FLAREUI_BUY_BACK")
    end
end

local ON = {
    PLAYER_LOGIN = function() E:Refresh() end,
    -- while logging in the game can name the wrong group for a moment: that is no change
    PLAYER_ENTERING_WORLD = function()
        if E.settling then return end
        E.settling = true
        C_Timer.After(E.SETTLE, function()
            E.group = E.Group()
            E.settled = true
        end)
    end,
    EQUIPMENT_SETS_CHANGED = function() E.Follow() end,
    EQUIPMENT_SWAP_FINISHED = function(done, id)
        E.Swapped(done, id)
        if ns.DataBar and ns.DataBar.Update then ns.DataBar.Update("EQUIPMENT_SWAP_FINISHED") end
    end,
    ACTIVE_TALENT_GROUP_CHANGED = function() E.TalentsChanged() end,
    ACTIVE_COMBAT_CONFIG_CHANGED = function() E.TalentsChanged() end,
    PLAYER_TALENT_UPDATE = function() E.TalentsChanged() end,
    MERCHANT_SHOW = E.OpenVendor,
    MERCHANT_CLOSED = E.CloseVendor,
    MERCHANT_UPDATE = E.QueueCheck,
    BAG_UPDATE_DELAYED = E.QueueCheck,
    PLAYER_REGEN_DISABLED = E.HideGuard,
    PLAYER_REGEN_ENABLED = E.PointAgain,
}
E.events = CreateFrame("Frame")
E.events:SetScript("OnEvent", function(_, event, ...) ON[event](...) end)
for _, event in ipairs({ "PLAYER_LOGIN", "PLAYER_ENTERING_WORLD", "EQUIPMENT_SETS_CHANGED", "EQUIPMENT_SWAP_FINISHED",
    "ACTIVE_TALENT_GROUP_CHANGED", "ACTIVE_COMBAT_CONFIG_CHANGED", "PLAYER_TALENT_UPDATE" }) do
    pcall(E.events.RegisterEvent, E.events, event)
end

-- the vendor's events and the slot announcements only while an option needs them
function E:Refresh()
    local db = VendorDb()
    local buyBack, guard = db ~= nil and db.setBuyBack == true, db ~= nil and db.setSellGuard == true
    local function Listen(event, on)
        if on then E.events:RegisterEvent(event) else E.events:UnregisterEvent(event) end
    end
    Listen("MERCHANT_SHOW", buyBack or guard)
    Listen("MERCHANT_CLOSED", buyBack or guard)
    Listen("MERCHANT_UPDATE", buyBack)
    Listen("BAG_UPDATE_DELAYED", buyBack)
    Listen("PLAYER_REGEN_DISABLED", guard)
    Listen("PLAYER_REGEN_ENABLED", guard)
    if guard ~= (E.pointing == true) and EventRegistry then
        E.pointing = guard
        if guard then
            EventRegistry:RegisterCallback("ContainerFrameItemButton.EnterButton", function(_, button) E.Point(button) end, E)
        else
            EventRegistry:UnregisterCallback("ContainerFrameItemButton.EnterButton", E)
        end
    end
    if not (buyBack or guard) then E.CloseVendor() return end
    if not buyBack and E.shop then E.shop = nil ns.CancelDialog("FLAREUI_BUY_BACK") end
    if not guard then E.HideGuard() end
    -- turned on with a vendor open
    if _G.MerchantFrame and MerchantFrame:IsShown() then E.OpenVendor() end
end
