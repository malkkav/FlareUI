local addonName, ns = ...
local L = ns.L

--------------------------------------------------
-- GAMEPAD MODE
-- Switches the InputDeviceInterfaceStyle CVar (reloads the UI): offered on the first controller press
-- with keyboard and mouse (once a session, never in combat, unless switched off in Quality of Life),
-- or via /fui pad. Also: the controller key names radials use, controller rumble, the login line.
--------------------------------------------------

--------------------------------------------------
-- 1. SWITCHING
--------------------------------------------------
local GAMEPAD, MKB = 1, 0           -- Enum.InputDeviceInterfaceType.Gamepad / .Mkb
local CVAR = "InputDeviceInterfaceStyle"

local declined, pendingOffer, padActive
-- After a reload the controller can still read as active: the offer waits for keyboard or mouse
-- input first. A fresh login starts armed.
local armed

local function CheckSwitched(on)
    -- still here a moment later: the switch did not go through
    C_Timer.After(1, function()
        if ns.IsGamepadUI() ~= on then
            ns.Print(L["The switch did not go through. Use Blizzard's Settings > Gamepad > Enable Gamepad UI."])
        end
    end)
end

-- The pad's yes: the client allows this from a controller press, not a mouse click
local function SetGamepadMode(on)
    if InCombatLockdown() then
        ns.Print(L["Gamepad Mode can't be switched in combat."])
        return
    end
    SetCVar(CVAR, on and GAMEPAD or MKB)
    CheckSwitched(on)
end

-- A click or Enter runs this through the dialog's secure button
local function SwitchMacro(on)
    return ('/run SetCVar("%s", %d)'):format(CVAR, on and GAMEPAD or MKB)
end

-- Controller addons that bind the pad's buttons themselves: with one loaded, FlareUI binds no
-- controller button (two owners of a stick press leave it stuck or dead) and never offers the switch
local CONTROLLER_ADDONS = { "ConsolePort", "ImprovedForever", "ImprovedForever_Wheel", "EasyController", "ControllerForever" }

-- the first one loaded, or nil
function ns.OtherControllerAddon()
    for _, name in ipairs(CONTROLLER_ADDONS) do
        if C_AddOns.IsAddOnLoaded(name) then return name end
    end
end

--------------------------------------------------
-- 2. STICK-PRESS COMBOS AND KEY TEXT
-- In the Gamepad UI, LT and RT are not keys: they hold the bar's crossbar modifiers (GAMEPADLEFTMOD /
-- GAMEPADRIGHTMOD), and LB / RB are its targeting. So a radial's controller key is saved as a combo,
-- "PADCOMBO-<side>-<stick>": the stick pressed (L3 or R3) and the triggers held (TOP for none, LT, RT
-- or LTRT). The radial reads the triggers itself when the stick is pressed.
--------------------------------------------------
local COMBO_STICKS = { L3 = "PADLSTICK", R3 = "PADRSTICK" }
local COMBO_SIDES = { TOP = true, LT = true, RT = true, LTRT = true }

-- stick ("L3" / "R3") and side, or nil for any other key
function ns.ParsePadCombo(key)
    if type(key) ~= "string" then return nil end
    local side, stick = key:match("^PADCOMBO%-(%u+)%-(%w+)$")
    if not side then
        stick = key:match("^PADCOMBO%-(%w+)$")
        side = "TOP"
    end
    if stick and COMBO_STICKS[stick] and COMBO_SIDES[side] then return stick, side end
end

function ns.PadComboKey(stick, side)
    return side == "TOP" and ("PADCOMBO-" .. stick) or ("PADCOMBO-" .. side .. "-" .. stick)
end

function ns.PadStickKey(stick) return COMBO_STICKS[stick] end

-- The button each crossbar modifier is on (the Gamepad UI keeps its bindings in mode 1), or the
-- default trigger
function ns.PadTriggerKey(side)
    local action = side == "LT" and "GAMEPADLEFTMOD" or "GAMEPADRIGHTMOD"
    local ok, key = pcall(GetBindingKey, action, 1)
    return (ok and key) or (side == "LT" and "PADLTRIGGER" or "PADRTRIGGER")
end

-- the triggers a side holds, as text, in a list the caller adds to
local function TriggersText(side)
    local parts = {}
    if side == "LT" or side == "LTRT" then parts[#parts + 1] = GetBindingText(ns.PadTriggerKey("LT")) end
    if side == "RT" or side == "LTRT" then parts[#parts + 1] = GetBindingText(ns.PadTriggerKey("RT")) end
    return parts
end

-- "LT + R3", with the client's controller icons where it has them; nil for any other key
function ns.PadComboText(key)
    local stick, side = ns.ParsePadCombo(key)
    if not stick then return nil end
    local parts = TriggersText(side)
    parts[#parts + 1] = GetBindingText(COMBO_STICKS[stick])
    return table.concat(parts, " + ")
end

-- A slot of the controller bar: "PADBAR-<side>-<button>", the triggers held (TOP, LT, RT or LTRT)
-- and the face button or D-pad direction pressed
function ns.PadBarKey(side, button)
    return "PADBAR-" .. side .. "-" .. button
end

function ns.ParsePadBar(key)
    if type(key) ~= "string" then return nil end
    local side, button = key:match("^PADBAR%-(%u+)%-(%w+)$")
    if side and COMBO_SIDES[side] then return side, button end
end

-- any key as text: a stick combo or bar slot ("LT + A"), else Blizzard's name for it
function ns.KeyText(key)
    if not key or key == "" then return "" end
    local combo = ns.PadComboText(key)
    if combo then return combo end
    local side, button = ns.ParsePadBar(key)
    if side then
        local parts = TriggersText(side)
        parts[#parts + 1] = GetBindingText(button)
        return table.concat(parts, " + ")
    end
    return (GetBindingText and GetBindingText(key)) or key
end

--------------------------------------------------
-- 3. SWITCH DIALOGS
--------------------------------------------------
ns.Dialogs = ns.Dialogs or {}

ns.Dialogs["FLAREUI_GAMEPAD_ON"] = {
    text = L["Switch to Gamepad Mode?\n\nThe UI reloads into Blizzard's Gamepad UI. Type /fui pad to switch back."],
    button1 = L["Switch"],
    button2 = L["Not Now"],
    OnAccept = function() SetGamepadMode(true) end,
    macro = SwitchMacro(true),
    OnMacro = function() CheckSwitched(true) end,
    OnCancel = function() declined = true end,
    hideOnEscape = true,
    padInput = true,
}

ns.Dialogs["FLAREUI_GAMEPAD_OFF"] = {
    text = L["Switch to keyboard and mouse mode?\n\nThe UI reloads without Blizzard's Gamepad UI. Type /fui pad to switch back."],
    button1 = L["Switch"],
    button2 = L["Cancel"],
    OnAccept = function() SetGamepadMode(false) end,
    macro = SwitchMacro(false),
    OnMacro = function() CheckSwitched(false) end,
    hideOnEscape = true,
}

-- /fui pad
function ns.ToggleGamepadMode()
    if InCombatLockdown() then
        ns.Print(L["Gamepad Mode can't be switched in combat."])
        return
    end
    ns.ShowDialog(ns.IsGamepadUI() and "FLAREUI_GAMEPAD_OFF" or "FLAREUI_GAMEPAD_ON")
end

--------------------------------------------------
-- 4. THE OFFER
--------------------------------------------------
local function Offer()
    if declined or ns.IsGamepadUI() or ns.AnyDialogShown() or ns.OtherControllerAddon() then return end
    -- Quality of Life's Gamepad Mode Prompt, only while Quality of Life is on
    local qol = ns.db.profile.tweaks
    if not (qol.enabled and qol.gamepadPrompt) then return end
    if InCombatLockdown() then pendingOffer = true return end
    ns.ShowDialog("FLAREUI_GAMEPAD_ON", nil, { uninvited = true })
end

--------------------------------------------------
-- FADING A BLIZZARD WINDOW IN THE GAMEPAD UI
-- Any property FlareUI writes on a window the controller can focus (SetAlpha, SetScale, Hide) taints its
-- focus, and closing it later is refused ("Interface action failed"). A looping Alpha animation on
-- FlareUI's own frame, aimed at the window, fades it without touching it.
-- alpha nil stops the fade and the window's own alpha shows again.
--------------------------------------------------
ns.blizzardFades = setmetatable({}, { __mode = "k" })
function ns.FadeBlizzard(region, alpha)
    local fade = ns.blizzardFades[region]
    if alpha == nil then
        if fade then fade.group:Stop() fade.alpha = nil end
        return
    end
    if not fade then
        ns.blizzardFadeOwner = ns.blizzardFadeOwner or CreateFrame("Frame")
        local group = ns.blizzardFadeOwner:CreateAnimationGroup()
        local anim = group:CreateAnimation("Alpha")
        anim:SetTarget(region)
        anim:SetDuration(3600)
        group:SetLooping("REPEAT")
        fade = { group = group, anim = anim }
        ns.blizzardFades[region] = fade
    end
    if fade.alpha == alpha and fade.group:IsPlaying() then return end
    fade.alpha = alpha
    fade.anim:SetFromAlpha(alpha)
    fade.anim:SetToAlpha(alpha)
    if fade.group:IsPlaying() then fade.group:Restart() else fade.group:Play() end
end

--------------------------------------------------
-- 5. RUMBLE
-- Quality of Life > Controller: the controller rumbles for alerts (the same events as Alert Sounds)
-- and briefly when a spell lights up (Blizzard's action bar proc glow); also, each its own choice, when you
-- lose control of your character and on whispers. Only while the controller is
-- what you play with: the Gamepad UI, or a controller press last. A pulse is the vibration sent
-- again every quarter second for its length, then stopped. Not while a controller addon is loaded.
--------------------------------------------------
local RUMBLE_ALERTS = { READY_CHECK = true, CONFIRM_SUMMON = true, RESURRECT_REQUEST = true,
                        PARTY_INVITE_REQUEST = true, LFG_PROPOSAL_SHOW = true }
local PROC_GAP = 1          -- seconds between two proc rumbles
local WHISPER_GAP = 2       -- seconds between two whisper rumbles (a chatty friend)
-- A rumble fades by itself after about a second; sent again every quarter second it holds
local PULSE_STEP = 0.25
local pulseTicker, lastProc, lastWhisper = nil, 0, 0

-- (a controller addon rumbles too: one's stop would cut the other's pulse short, so FlareUI steps aside;
-- and Rumble is a Quality of Life option: off with it, like every other helper there)
local function PadInUse()
    local qol = ns.db and ns.db.profile.tweaks
    if not (qol and qol.enabled) then return false end
    return (ns.IsGamepadUI() or padActive == true) and not ns.OtherControllerAddon()
end

local function Pulse(kind, strength, seconds)
    if not (C_GamePad and C_GamePad.SetVibration) or not PadInUse() then return end
    if pulseTicker then pulseTicker:Cancel() end
    local left = math.max(1, math.floor(seconds / PULSE_STEP + 0.5))
    C_GamePad.SetVibration(kind, strength)
    pulseTicker = C_Timer.NewTicker(PULSE_STEP, function(self)
        left = left - 1
        if left <= 0 then
            self:Cancel()
            pulseTicker = nil
            C_GamePad.StopVibration()
        else
            C_GamePad.SetVibration(kind, strength)
        end
    end)
end

-- A spell lights up: Blizzard's glow for a proc the game flags, or Proc Glow's own (Modules/ProcGlow.lua
-- ShowGlow: reaction abilities, resets, buff procs). In Forever most glows are Proc Glow's.
-- Once a second at most, so one proc lighting both never rumbles twice.
function ns.ProcRumble()
    local db = ns.db and ns.db.profile.tweaks
    if not (db and db.rumbleProcs) or GetTime() - lastProc < PROC_GAP then return end
    lastProc = GetTime()
    Pulse("Low", 0.6, 0.2)
end

local rumble = CreateFrame("Frame")
for event in pairs(RUMBLE_ALERTS) do rumble:RegisterEvent(event) end
rumble:RegisterEvent("SPELL_ACTIVATION_OVERLAY_GLOW_SHOW")
-- the game's big proc art round the character: Clearcasting and the other procs that light no one
-- button. A proc raising both rumbles once (PROC_GAP).
rumble:RegisterEvent("SPELL_ACTIVATION_OVERLAY_SHOW")
rumble:RegisterEvent("PLAYER_LOGIN")
-- Your own loss of control (stun, fear, silence...) and whispers.
-- The unit event filters to the player, so the unit token is never compared.
pcall(rumble.RegisterUnitEvent, rumble, "LOSS_OF_CONTROL_ADDED", "player")
pcall(rumble.RegisterEvent, rumble, "CHAT_MSG_WHISPER")
pcall(rumble.RegisterEvent, rumble, "CHAT_MSG_BN_WHISPER")

-- Clearcasting and its kin raise no proc alert in Forever: the spells they make free just cost
-- nothing while the buff lasts. A spell's cost is never secret.
-- Rumble when a watched spell turns free. A spell is looked up by name, which gives your highest rank and
-- nothing for a spell you don't know. "others" free too = Inner Focus (it frees everything), not a proc.
ns.ProcCost = {
    WATCH = {
        MAGE = { spells = { 116, 133 } },                          -- Clearcasting: Frostbolt, Fireball
        DRUID = { spells = { 5176, 5185, 1082, 5221, 6807 } },     -- Omen of Clarity: Wrath, Healing Touch, Claw, Shred, Maul
        SHAMAN = { spells = { 403, 421 }, skipInstant = true },    -- Elemental Focus: Lightning Bolt, Chain Lightning
        PRIEST = { spells = { 15237 }, others = { 585, 2050 } },   -- Searing Light: Holy Nova (not Smite, Lesser Heal)
    },
    EVENTS = { "UNIT_AURA", "SPELL_UPDATE_USABLE", "ACTIONBAR_UPDATE_USABLE", "SPELLS_CHANGED", "PLAYER_REGEN_DISABLED" },
    base = {}, free = false, queued = false,
}
local PC = ns.ProcCost
-- The cost that applies now: the first not tied to an aura you lack (forms list their own costs). 0 for
-- an empty list, nil for a spell you don't know or a cost that can't be read.
function PC.Cost(id)
    local name = C_Spell.GetSpellName and C_Spell.GetSpellName(id)
    if not name or not C_Spell.GetSpellPowerCost then return nil end
    local list = C_Spell.GetSpellPowerCost(name)
    if type(list) ~= "table" or not canaccessvalue(list) then return nil end
    if list[1] == nil then return 0 end
    for _, e in ipairs(list) do
        if type(e) == "table" then
            local aura, has = e.requiredAuraID, e.hasRequiredAura
            if not (type(aura) == "number" and aura ~= 0 and has ~= true) then
                return type(e.cost) == "number" and e.cost or nil
            end
        end
    end
    return nil
end
-- Free now, against the highest cost seen for it (nil: unknown, or never seen to cost anything)
function PC.Free(id, skipInstant)
    local cost = PC.Cost(id)
    if cost == nil then return nil end
    if cost > (PC.base[id] or 0) then PC.base[id] = cost end
    if skipInstant then
        local info = C_Spell.GetSpellInfo and C_Spell.GetSpellInfo(C_Spell.GetSpellName(id))
        if type(info) == "table" and info.castTime == 0 then return nil end
    end
    return (PC.base[id] or 0) > 0 and cost == 0
end
function PC.Check()
    PC.queued = false
    local w = PC.watch
    if not w then return end
    local free = false
    for _, id in ipairs(w.spells) do
        if PC.Free(id, w.skipInstant) then free = true break end
    end
    -- (read every time, so their usual cost is known before Inner Focus frees them)
    for _, id in ipairs(w.others or {}) do
        if PC.Free(id) then free = false end
    end
    if free and not PC.free then ns.ProcRumble() end
    PC.free = free
end
-- Each event asks for one check on the next frame, however many arrive together
function PC.OnEvent(_, event, unit)
    local db = ns.db and ns.db.profile.tweaks
    if not (db and db.rumbleProcs) or PC.queued then return end
    if event == "UNIT_AURA" and not (canaccessvalue(unit) and unit == "player") then return end
    PC.queued = true
    C_Timer.After(0, PC.Check)
end
-- Listens only while Rumble on Procs is on: the switch and a profile change call this again
function PC.Refresh()
    local frame = PC.frame
    if not frame then return end
    local db = ns.db and ns.db.profile.tweaks
    local on = (db and db.enabled and db.rumbleProcs) and true or false
    if on == PC.listening then return end
    PC.listening = on
    if on then
        for _, event in ipairs(PC.EVENTS) do
            if event == "UNIT_AURA" then frame:RegisterUnitEvent(event, "player") else frame:RegisterEvent(event) end
        end
    else
        frame:UnregisterAllEvents()
    end
end
-- Only the classes with such a proc listen
function PC.Start()
    local _, class = UnitClass("player")
    PC.watch = PC.WATCH[class]
    if not PC.watch or PC.frame then return end
    PC.frame = CreateFrame("Frame")
    PC.frame:SetScript("OnEvent", PC.OnEvent)
    PC.Refresh()
    if ns.db and ns.db.RegisterCallback then
        pcall(ns.db.RegisterCallback, PC, "OnProfileChanged", PC.Refresh)
        pcall(ns.db.RegisterCallback, PC, "OnProfileCopied", PC.Refresh)
        pcall(ns.db.RegisterCallback, PC, "OnProfileReset", PC.Refresh)
    end
end
rumble:SetScript("OnEvent", function(_, event, arg1)
    local db = ns.db and ns.db.profile.tweaks
    if not db then return end
    if event == "SPELL_ACTIVATION_OVERLAY_GLOW_SHOW" or event == "SPELL_ACTIVATION_OVERLAY_SHOW" then
        ns.ProcRumble()
        return
    end
    if event == "PLAYER_LOGIN" then ns.ProcCost.Start() return end
    if event == "LOSS_OF_CONTROL_ADDED" then
        if db.rumbleControl then Pulse("Low", 1, 0.4) end
        return
    end
    if event == "CHAT_MSG_WHISPER" or event == "CHAT_MSG_BN_WHISPER" then
        if db.rumbleWhispers and GetTime() - lastWhisper >= WHISPER_GAP then
            lastWhisper = GetTime()
            Pulse("High", 0.7, 0.25)
        end
        return
    end
    if not db.rumbleAlerts then return end
    -- not for the ready check you started yourself
    if event == "READY_CHECK" and canaccessvalue(arg1) and arg1 and UnitIsUnit("player", arg1) then return end
    Pulse("High", 0.8, 0.5)
end)

--------------------------------------------------
-- 6. EVENTS
--------------------------------------------------
local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:SetScript("OnEvent", function(self, event, arg1)
    if event == "PLAYER_ENTERING_WORLD" then
        self:UnregisterEvent("PLAYER_ENTERING_WORLD")
        local isInitialLogin = arg1
        armed = isInitialLogin and true or false
        -- after Chat's restored history (a second after login)
        if isInitialLogin then
            C_Timer.After(2, function()
                local version = C_AddOns.GetAddOnMetadata(addonName, "Version") or ""
                -- the Gamepad UI has no keyboard: the game menu's FlareUI button, while it's there
                local escButton = ns.db and ns.db.global and ns.db.global.escMenuButton
                local line = ns.IsGamepadUI() and escButton
                    and L["%s by |cffb39ddbMalkkav|r. Open its settings from the game menu (|cffffff00Esc > FlareUI|r)."]
                    or L["%s by |cffb39ddbMalkkav|r. Type |cffffff00/fui|r for settings."]
                -- (that button off: /fui typed there can hang the client, Launcher.lua, so the other ways in are named)
                if ns.IsGamepadUI() and not escButton then
                    line = "%s: " .. L["Open FlareUI's settings from the minimap's addon button or FlareUI's key binding."]
                end
                print(("|cff00ccffFlareUI|r " .. line):format(version))
            end)
        end
        if not ns.IsGamepadUI() then
            self:RegisterEvent("GAME_PAD_ACTIVE_CHANGED")
            self:RegisterEvent("PLAYER_REGEN_ENABLED")
        end
    elseif event == "GAME_PAD_ACTIVE_CHANGED" then
        padActive = arg1
        if not arg1 then
            armed = true
        elseif armed then
            Offer()
        end
    elseif event == "PLAYER_REGEN_ENABLED" then
        -- only if the controller is still the last input
        if pendingOffer then
            pendingOffer = false
            if padActive then Offer() end
        end
    end
end)
