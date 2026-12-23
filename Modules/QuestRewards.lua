local _, ns = ...

--------------------------------------------------
-- QUEST REWARDS AND DIALOG KEYS (part of the Quest Tracker module: they work while it is on)
-- The coin: with two or more rewards to choose from, Blizzard's gold coin marks the one a vendor pays
-- the most for, in the NPC's window and in the quest log. No option.
-- Two switches, both off by default. Space in NPC Dialogs: Space presses Accept, Continue or Complete Quest.
-- Number Keys in NPC Dialogs: 1 to 9 pick a reply, a quest or a reward, with the numbers shown on them.
-- Every press is a secure click on Blizzard's own button, so its handler runs untainted and its
-- confirmations (a turn-in that costs gold, a PvP quest) and its "choose a reward" message stay.
-- Only Blizzard's own windows count: an addon that replaces them keeps them hidden, so it keeps the keys.
--------------------------------------------------
local QR = {}
ns.QuestRewards = QR

QR.BUTTON_NAME = "FlareUI_DialogKey"
QR.HELD_CHECK = 0.05   -- seconds between looks at a key that was already down when the window opened
QR.coins = setmetatable({}, { __mode = "k" })    -- [reward button] = our coin (nothing is written on Blizzard's)
QR.labels = setmetatable({}, { __mode = "k" })   -- [button] = our number
QR.keys = { [0] = "SPACE", "1", "2", "3", "4", "5", "6", "7", "8", "9" }
QR.proxies, QR.bound = {}, {}
QR.page = 0      -- counts the pages an NPC shows
QR.asked = {}    -- [itemID] = "waiting" | "done": this page's item data
QR.events = CreateFrame("Frame")

function QR.GetDb()
    local db = ns.db and ns.db.profile and ns.db.profile.objectivetracker
    return db and db.enabled and db or nil
end

--------------------------------------------------
-- The coin
--------------------------------------------------
-- What a vendor pays for a choice, its count included. Nil while the game doesn't know yet, with the item to wait for.
function QR.Worth(button, index, fromLog)
    if button.objectType == "currency" then return 0 end
    local count, itemID, link, _
    if fromLog then
        _, _, count, _, _, itemID = GetQuestLogChoiceInfo(index)
        link = GetQuestLogItemLink("choice", button:GetID())
    else
        _, _, count, _, _, itemID = GetQuestItemInfo("choice", index)
        link = GetQuestItemLink("choice", index)
    end
    local price = link and select(11, C_Item.GetItemInfo(link)) or itemID and select(11, C_Item.GetItemInfo(itemID))
    if not price then return nil, itemID end
    return price * math.max(1, count or 1)
end

function QR.SetCoin(button, on)
    local coin = QR.coins[button]
    if on and not coin then
        coin = button:CreateTexture(nil, "OVERLAY", nil, 7)
        coin:SetAtlas("coin-gold")
        local size = button.smallItemButton and 12 or 14   -- (the quest log's smaller tiles)
        coin:SetSize(size, size)
        coin:SetPoint("TOPRIGHT", button.Icon or button, "TOPRIGHT", -1, -1)
        QR.coins[button] = coin
    end
    if coin then coin:SetShown(on) end
end

-- After Blizzard fills the rewards. The coin waits until every price is known, so it never jumps.
function QR.UpdateCoins()
    local info = _G.QuestInfoFrame
    local frame = info and info.rewardsFrame
    if not (frame and frame.RewardButtons) then return end
    local active = QR.GetDb() and frame:IsShown()
    local worth, choices, best, complete = {}, 0, 0, true
    for _, button in ipairs(frame.RewardButtons) do
        if active and button.type == "choice" and button:IsShown() then
            choices = choices + 1   -- (choices come first, in the game's order)
            local value, itemID = QR.Worth(button, choices, info.questLog)
            worth[button] = value
            if value then
                best = math.max(best, value)
            else
                complete = false
                if itemID and not QR.asked[itemID] then
                    QR.asked[itemID] = "waiting"
                    QR.events:RegisterEvent("ITEM_DATA_LOAD_RESULT")
                    C_Item.RequestLoadItemDataByID(itemID)
                end
            end
        end
    end
    local mark = complete and choices > 1 and best > 0
    for _, button in ipairs(frame.RewardButtons) do
        QR.SetCoin(button, mark and worth[button] == best or false)
    end
end

-- each item is asked for once a page
function QR.OnItemData(itemID)
    if QR.asked[itemID] ~= "waiting" then return end
    QR.asked[itemID] = "done"
    QR.UpdateCoins()
    for _, state in pairs(QR.asked) do
        if state == "waiting" then return end
    end
    QR.events:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
end

function QR.OnRewards()
    QR.asked = {}
    QR.events:UnregisterEvent("ITEM_DATA_LOAD_RESULT")
    QR.UpdateCoins()
    QR.Queue()
end

--------------------------------------------------
-- What each key presses
--------------------------------------------------
function QR.KeysOn()
    local db = QR.GetDb()
    return db and (db.dialogSpace or db.dialogNumbers) and not ns.IsGamepadUI() or false
end

local function Visible(name)
    local frame = _G[name]
    return frame and frame:IsVisible() and frame or nil
end

-- [0] = Space's button, [1..9] = the numbered entries of the window that is open, in the order shown.
-- Space has nothing to press on a list of replies or quests: there it jumps as usual.
function QR.Targets()
    local targets = {}
    if not QR.KeysOn() then return targets end
    if Visible("QuestFrame") then
        if Visible("QuestFrameRewardPanel") then
            targets[0] = Visible("QuestFrameCompleteQuestButton")
            local frame = Visible("QuestInfoRewardsFrame")
            if frame and GetNumQuestChoices() > 1 then
                for _, button in ipairs(frame.RewardButtons) do
                    if button.type == "choice" and button:IsVisible() and #targets < 9 then targets[#targets + 1] = button end
                end
            end
        elseif Visible("QuestFrameProgressPanel") then
            -- (Continue is greyed while something is missing: Space jumps)
            local button = Visible("QuestFrameCompleteButton")
            targets[0] = button and button:IsEnabled() and button or nil
        elseif Visible("QuestFrameDetailPanel") then
            -- (greyed only while the text writes itself: a press then does nothing)
            targets[0] = Visible("QuestFrameAcceptButton")
        elseif Visible("QuestFrameGreetingPanel") then
            local pool, current = _G.QuestFrameGreetingPanel.titleButtonPool, GetNumActiveQuests()
            for button in pool:EnumerateActive() do
                local slot = button:GetID() + (button.isActive == 1 and 0 or current)
                if slot >= 1 and slot <= 9 then targets[slot] = button end
            end
        end
    elseif Visible("GossipFrame") then
        -- Blizzard numbers the rows itself, quests first; rows scrolled out of view have no button
        _G.GossipFrame.GreetingPanel.ScrollBox:ForEachFrame(function(button, data)
            local slot = data and data.info and data.index
            if slot and slot <= 9 then targets[slot] = button end
        end)
    end
    -- each switch keeps its own keys
    local db = QR.GetDb()
    if not db.dialogSpace then targets[0] = nil end
    if not db.dialogNumbers then targets = { [0] = targets[0] } end
    return targets
end

--------------------------------------------------
-- The numbers
--------------------------------------------------
function QR.ShowLabels(targets)
    local wanted = {}
    for slot = 1, 9 do
        local button = targets[slot]
        if button then
            wanted[button] = true
            local label = QR.labels[button]
            if not label then
                label = button:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
                label:SetDrawLayer("OVERLAY", 7)
                local icon = button.Icon or button
                if button.type == "choice" then
                    label:SetPoint("TOPLEFT", icon, "TOPLEFT", 2, -2)
                else
                    -- a list's 16 px icon: small, on its corner, clear of the "!" or "?"
                    label:SetTextScale(0.8)
                    label:SetPoint("TOPLEFT", icon, "TOPLEFT", -3, 2)
                end
                QR.labels[button] = label
            end
            label:SetText(slot)
            label:Show()
        end
    end
    for button, label in pairs(QR.labels) do
        if not wanted[button] then label:Hide() end
    end
end

--------------------------------------------------
-- The keys: bound only while there is something to press, never in combat
--------------------------------------------------
-- One press, one action: the button is looked up as the key goes down, and a release only counts with its own
-- press on the same page (the game clicks on one or the other, by the player's Cast on Key Down).
function QR.PreClick(self, _, down)
    if InCombatLockdown() then return end
    local target = QR.Targets()[self.slot]
    -- Blizzard is asking to confirm (gold, PvP): Space leaves the question open
    local dialog = self.slot == 0 and _G.QuestFrame.dialog
    if dialog and dialog:IsShown() then target = nil end
    if down then
        self.pressed, self.pressedPage = target, QR.page
    else
        if self.pressed ~= target or self.pressedPage ~= QR.page then target = nil end
        self.pressed = nil
    end
    self:SetAttribute("clickbutton", target)
end

function QR.Proxy(slot)
    local proxy = QR.proxies[slot]
    if not proxy then
        proxy = CreateFrame("Button", QR.BUTTON_NAME .. slot, UIParent, "SecureActionButtonTemplate")
        proxy:RegisterForClicks("AnyDown", "AnyUp")
        proxy:SetAttribute("type", "click")
        proxy:Hide()
        proxy.slot = slot
        proxy:SetScript("PreClick", QR.PreClick)
        proxy:SetScript("PostClick", QR.Queue)
        QR.proxies[slot] = proxy
    end
    return proxy
end

function QR.Sync()
    QR.queued = nil
    if not QR.owner then return end
    if InCombatLockdown() then QR.ShowLabels({}) return end
    local targets, held = QR.Targets(), false
    for slot = 0, 9 do
        local key = QR.keys[slot]
        if not targets[slot] then
            if QR.bound[slot] then
                SetOverrideBinding(QR.owner, true, key, nil)
                QR.bound[slot] = nil
            end
        elseif not QR.bound[slot] then
            -- a key already down (you walked up jumping) stays the game's until it comes up
            if IsKeyDown(key) then
                held = true
            else
                SetOverrideBindingClick(QR.owner, true, key, QR.Proxy(slot):GetName(), "LeftButton")
                QR.bound[slot] = true
            end
        end
    end
    QR.ShowLabels(targets)
    if held then QR.Queue(nil, QR.HELD_CHECK) end
end

-- next frame, once Blizzard has finished the page
function QR.Queue(_, delay)
    if QR.queued or not QR.owner then return end
    QR.queued = true
    C_Timer.After(type(delay) == "number" and delay or 0, QR.Sync)
end

QR.EVENTS = { "GOSSIP_SHOW", "QUEST_GREETING", "QUEST_DETAIL", "QUEST_PROGRESS", "QUEST_COMPLETE",
    "PLAYER_REGEN_DISABLED", "PLAYER_REGEN_ENABLED" }

function QR.OnEvent(_, event)
    if event == "PLAYER_REGEN_DISABLED" then
        -- (the owner's secure driver drops the keys; here too while the game still lets us)
        if QR.owner and not InCombatLockdown() then ClearOverrideBindings(QR.owner) end
        QR.bound = {}
        QR.ShowLabels({})
        return
    end
    if event ~= "PLAYER_REGEN_ENABLED" then QR.page = QR.page + 1 end
    QR.Queue()
end

function QR.BuildKeys()
    if QR.owner then return end
    -- the keys' owner drops them the moment a fight starts: secure, as plain code can't then
    local owner = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    owner:SetAttribute("_onstate-combat", [[ if newstate == "combat" then self:ClearBindings() end ]])
    RegisterStateDriver(owner, "combat", "[combat] combat; peace")
    QR.owner = owner
    -- closed: the keys go back at once
    for _, name in ipairs({ "GossipFrame", "QuestFrame" }) do
        local frame = _G[name]
        if frame then
            frame:HookScript("OnShow", QR.Queue)
            frame:HookScript("OnHide", QR.Sync)
        end
    end
    if _G.QuestFrameGreetingPanel_OnShow then hooksecurefunc("QuestFrameGreetingPanel_OnShow", function() QR.Queue() end) end
    local panel = _G.GossipFrame and _G.GossipFrame.GreetingPanel
    if panel then panel.ScrollBox:RegisterCallback(ScrollBoxListMixin.Event.OnUpdate, function() QR.Queue() end, QR) end
end

--------------------------------------------------
-- Switches
--------------------------------------------------
function QR:Apply()
    if QR.GetDb() and not QR.hooked and _G.QuestInfo_Display then
        QR.hooked = true
        -- (Blizzard's page templates hold the rewards function itself, so a hook on it alone misses them)
        hooksecurefunc("QuestInfo_Display", QR.OnRewards)
        hooksecurefunc("QuestInfo_ShowRewards", QR.OnRewards)
    end
    if InCombatLockdown() then
        QR.events:RegisterEvent("PLAYER_REGEN_ENABLED")   -- a switch flipped in combat
        return
    end
    local on = QR.KeysOn()
    if on then QR.BuildKeys() end
    for _, event in ipairs(QR.EVENTS) do
        if on then QR.events:RegisterEvent(event) else QR.events:UnregisterEvent(event) end
    end
    QR.Sync()
end

QR.events:RegisterEvent("PLAYER_LOGIN")
QR.events:SetScript("OnEvent", function(self, event, ...)
    if event == "ITEM_DATA_LOAD_RESULT" then
        QR.OnItemData((...))
    elseif event == "PLAYER_LOGIN" then
        self:UnregisterEvent(event)
        QR:Apply()
    elseif event == "PLAYER_REGEN_ENABLED" and QR.KeysOn() ~= (self:IsEventRegistered("GOSSIP_SHOW") and true or false) then
        QR:Apply()
    else
        QR.OnEvent(self, event)
    end
end)
