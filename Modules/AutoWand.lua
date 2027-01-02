local _, ns = ...

--------------------------------------------------
-- AUTO WAND (off; Quality of Life > Gameplay > Combat)
-- A right-click on a living enemy uses Shoot instead of the melee attack while a wand is equipped. The secure state
-- driver gives right-click to a hidden macro button only while the pointer is on such an enemy, in a fight too; on
-- anything else the click is the game's own. Only where right-click is still the game's turn/interact binding.
-- The method is Flare Extras' by MattMckenzy (MIT License, LICENSES/FlareExtras.txt).
--------------------------------------------------
local W = {}
ns.AutoWand = W

local ipairs, pcall, type = ipairs, pcall, type

W.SHOOT = 5019
W.KEY, W.NATIVE = "BUTTON2", "TURNORACTION"
W.BUTTON = "FlareUIWandButton"
W.COMMAND = "CLICK " .. W.BUTTON .. ":LeftButton"
W.DRAG = 6          -- pixels a held right-click moves before it turns the camera
W.REBOUND = 0.05    -- seconds after a switch of ours in which UPDATE_BINDINGS is taken for it
W.MODIFIERS = { "SHIFT-", "CTRL-", "ALT-", "CTRL-SHIFT-", "ALT-SHIFT-", "ALT-CTRL-", "ALT-CTRL-SHIFT-" }

local function Db()
    local tweaks = ns.db and ns.db.profile and ns.db.profile.tweaks
    return tweaks and tweaks.enabled ~= false and tweaks.autoWand and tweaks or nil
end

-- Right-click changes hands each time the pointer meets or leaves an enemy, and the game sends UPDATE_BINDINGS for
-- it: every listener that redraws key texts asks here first, as no key it shows has changed.
function ns.WandRebound()
    return W.switchedAt ~= nil and GetTime() - W.switchedAt < W.REBOUND
end

-- a name that can stand in a macro condition (any language)
local function Literal(value)
    return type(value) == "string" and value ~= "" and not value:find("[%c%[%];,:|/]") and value or nil
end
function W.Names()
    local wand = Literal(C_Item.GetItemSubClassInfo(Enum.ItemClass.Weapon, Enum.ItemWeaponSubclass.Wand))
    local shoot = Literal(C_Spell.GetSpellName(W.SHOOT))
    if wand and shoot then return wand, shoot end
end

-- right-click, and each modifier with it that has no binding of its own
function W.Keys(keepModified)
    local function Free(key, unset)
        local base, now = GetBindingAction(key, false), GetBindingAction(key, true)
        return (base == W.NATIVE or unset and base == "")
            and (now == W.NATIVE or now == W.COMMAND or unset and now == "")
    end
    if not Free(W.KEY) then return nil end
    local keys = { W.KEY }
    if not keepModified then
        for _, modifier in ipairs(W.MODIFIERS) do
            if Free(modifier .. W.KEY, true) then keys[#keys + 1] = modifier .. W.KEY end
        end
    end
    return keys
end

function W.Build()
    if W.driver then return end
    local driver = CreateFrame("Frame", nil, UIParent, "SecureHandlerStateTemplate")
    -- (the first state after Apply counts as no switch: a real binding change may be why it ran)
    driver.Switched = function()
        if W.settled then W.switchedAt = GetTime() end
        W.settled = true
    end
    driver:SetAttribute("wandButton", W.BUTTON)
    driver:SetAttribute("_onstate-wand", [[
        self:CallMethod("Switched")
        self:ClearBindings()
        if newstate == "shoot" then
            for i = 1, self:GetAttribute("wandKeys") do
                self:SetBindingClick(false, self:GetAttribute("wandKey" .. i), self:GetAttribute("wandButton"), "LeftButton")
            end
        end
    ]])
    local button = CreateFrame("Button", W.BUTTON, UIParent, "SecureActionButtonTemplate")
    button:SetSize(1, 1)
    button:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", -10, -10)
    button:EnableMouse(false)
    -- both halves of the click come here; it shoots on the release, as the game's own right-click
    button:RegisterForClicks("AnyDown", "AnyUp")
    button:SetAttribute("useOnKeyDown", false)
    button:SetAttribute("type", "macro")
    W.driver, W.button = driver, button
end

-- Out of combat only: the driver does the rest. Runs again when a binding, a spell or an option changes.
function W.Apply()
    -- (listening from here on, also when turned on or reloaded in a fight: PLAYER_REGEN_ENABLED asks again)
    if InCombatLockdown() then W.Listen(true) return end
    local db = Db()
    W.Listen(db ~= nil)
    local keep = db and db.autoWandKeepModified == true
    local wand, shoot, keys
    if db and not ns.IsGamepadUI() and C_SpellBook.IsSpellKnown(W.SHOOT) then
        wand, shoot = W.Names()
        keys = wand and W.Keys(keep)
    end
    local signature = keys and table.concat({ wand, shoot, keep and "keep" or "all", unpack(keys) }, "\n") or nil
    if signature == W.signature then return end
    W.signature = signature
    if W.driver then
        UnregisterStateDriver(W.driver, "wand")
        ClearOverrideBindings(W.driver)
    end
    if not signature then return end
    W.Build()
    W.driver:SetAttribute("wandKeys", #keys)
    for i, key in ipairs(keys) do W.driver:SetAttribute("wandKey" .. i, key) end
    local condition = "[@mouseover,harm,nodead," .. (keep and "nomod," or "") .. "equipped:" .. wand .. "]"
    -- "!": a second click never switches Shoot off. The melee attack stops first, or it holds the wand back.
    W.button:SetAttribute("macrotext", ("/target %s\n/stopattack %s\n/cast %s !%s"):format(condition, condition, condition, shoot))
    W.driver:SetAttribute("state-wand", nil)
    W.settled = nil
    RegisterStateDriver(W.driver, "wand", condition .. " shoot; native")
end

--------------------------------------------------
-- THE CAMERA: a right-click held and dragged still turns it, though the press went to the button
--------------------------------------------------
local function Ours()
    local prefix = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "") .. (IsShiftKeyDown() and "SHIFT-" or "")
    return GetBindingAction(prefix .. W.KEY, true) == W.COMMAND
end

function W.Release()
    W.press = nil
    W.events:SetScript("OnUpdate", nil)
    if not W.turning then return end
    -- (next frame: after the game has handled the release; a new press by then keeps the camera)
    C_Timer.After(0, function()
        if W.press or not W.turning or IsMouseButtonDown("RightButton") then return end
        W.turning = nil
        if IsMouselooking() then MouselookStop() end
    end)
end

function W.Drag()
    if not IsMouseButtonDown("RightButton") then W.Release() return end
    local press = W.press
    if W.turning or not press or IsMouselooking() then return end
    local x, y = GetCursorPosition()
    if (x - press.x) ^ 2 + (y - press.y) ^ 2 < W.DRAG ^ 2 then return end
    MouselookStart()
    W.turning = true
end

function W.Press()
    if W.press then return end
    if not W.turning and (not W.signature or IsMouselooking() or not Ours()) then return end
    local x, y = GetCursorPosition()
    W.press = { x = x, y = y }
    W.events:SetScript("OnUpdate", W.Drag)
end

--------------------------------------------------
W.EVENTS = { "PLAYER_REGEN_ENABLED", "SPELLS_CHANGED", "UPDATE_BINDINGS", "GLOBAL_MOUSE_DOWN", "GLOBAL_MOUSE_UP" }
W.events = CreateFrame("Frame")
-- nothing listens while the option is off
function W.Listen(on)
    if on == (W.listening == true) then return end
    W.listening = on
    for _, event in ipairs(W.EVENTS) do
        if on then pcall(W.events.RegisterEvent, W.events, event) else W.events:UnregisterEvent(event) end
    end
    if not on then W.Release() end
end

W.events:SetScript("OnEvent", function(_, event, button)
    if event == "GLOBAL_MOUSE_DOWN" then
        if button == "RightButton" then W.Press() end
    elseif event == "GLOBAL_MOUSE_UP" then
        if button == "RightButton" then W.Release() end
    elseif event ~= "UPDATE_BINDINGS" or not ns.WandRebound() then
        W.Apply()
    end
end)
W.events:RegisterEvent("PLAYER_ENTERING_WORLD")
