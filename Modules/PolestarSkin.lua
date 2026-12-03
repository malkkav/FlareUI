local ADDON_NAME, ns = ...
local L = ns.L

--------------------------------------------------
-- POLESTAR SKIN
-- Registers FlareUI's look with Polestar's Skin API v2 as a Skin only (no
-- separate colour scheme), matching FlareUI's warm matte charcoal grounds,
-- parchment text ladder, brushed bronze borders and accents, vertical window
-- gradient, and live Global Font. Loads cleanly whether Polestar loads before
-- or after FlareUI, and leaves no event listeners when Polestar is absent or
-- older than Skin API v2.
--------------------------------------------------
local SKIN_ID = "flareui"
local ACCENT = "#cc9957"
local DEFAULT_TOP = { 0.085, 0.075, 0.060 }
local DEFAULT_BOTTOM = { 0.015, 0.015, 0.015 }

-- Full dark bronze and parchment token set on base = "polestar" so FlareUI
-- overrides every ground and text role across Dusk, Night, and Graphite
-- without registering a separate Scheme entry. textMuted is lifted slightly
-- from PALETTE.warmGrey (#8f8275, 4.49:1 on sky) to #9d8f7e (5.33:1) so it
-- clears Polestar's 4.5:1 WCAG contrast floor with zero adjustments.
local TOKENS = {
    bg = "#0d0a08f7", panel = "#15120ffa", panelAlt = "#1e1914", sidebar = "#0a0806", footer = "#0c0907", sky = "#241c13",
    text = "#f3e6cc", textDim = "#cbb99a", textMuted = "#9d8f7e",
    ink = "#edd9ad", star = "#00000000", shade = "#040302", scrim = "#080604", onAccent = "#0d0a08", shadow = "#000000b3",
    accent = ACCENT, accent2 = "#ffd680", glow = "#ffd140", haze = "#00000000",
    windowBorder = "#a67d45", border = "#806136cc", divider = "#80613666", separator = "#80613666", rowLine = "#80613633",
    title = "#edd9ad", hover = "#ffd6801a", selected = "#cc995724", accentLine = "#a67d4599",
    thumb = "#a67d45", pinRing = "#a67d45", pinFill = ACCENT,
    progress = "#edd9ad14", track = "#edd9ad1f", toggle = "#edd9ad24", box = "#edd9ad38",
    swatch = "#edd9ad40", chip = "#edd9ad12", watermark = "#edd9ad07", mover = "#edd9ad0f",
}

local PRESET = {
    ["ui.band"] = false, ["ui.haze"] = false, ["ui.rim"] = false,
    ["ui.borderSize"] = 1, ["ui.borderAccent"] = false, ["ui.shadow"] = true,
}

local function validRGB(c, alpha)
    if type(c) ~= "table" then return nil end
    local r, g, b = c[1] or c.r, c[2] or c.g, c[3] or c.b
    local a = alpha ~= nil and alpha or (c[4] or c.a or 1)
    if type(r) ~= "number" or type(g) ~= "number" or type(b) ~= "number" or type(a) ~= "number" then
        return nil
    end
    if r ~= r or g ~= g or b ~= b or a ~= a then return nil end
    if r < 0 or r > 1 or g < 0 or g > 1 or b < 0 or b > 1 or a < 0 or a > 1 then return nil end
    return { r, g, b, a }
end

local function gradientColors()
    local ws = type(ns.WINDOW_STYLE) == "table" and ns.WINDOW_STYLE or nil
    local top = ws and validRGB(ws.top) or DEFAULT_TOP
    local bottom = ws and validRGB(ws.bottom) or DEFAULT_BOTTOM
    return top, bottom
end

local function surface(Theme, white, isPanel)
    return function(frame, base, kit)
        base(frame)
        if frame.psBare then return kit.bare(frame) end
        local own = kit.store(frame)
        if isPanel then
            if frame.psNoBorder then
                kit.hideBorder(frame)
            elseif frame.psMenu then
                kit.border(frame, Theme.Color("windowBorder"))
            end
        end
        if not isPanel and validRGB(frame.psBgColor) then
            if own.ground and own.ground[1] then own.ground[1]:Hide() end
            return
        end
        local ground = own.ground
        if not ground then
            ground = {}
            own.ground = ground
        end
        local grad = ground[1]
        if not grad then
            grad = frame:CreateTexture(nil, "BACKGROUND", nil, -6)
            grad:SetTexture(white)
            grad:SetAllPoints(frame)
            ground[1] = grad
        end
        local alpha
        if frame.psMenu then
            alpha = select(4, Theme.Color("menuBg")) or 1
        elseif isPanel then
            alpha = frame.psBgAlpha or select(4, Theme.Color("panel")) or 1
        else
            alpha = frame.psBgAlpha or Theme.GroundAlpha()
        end
        -- Clear the base fill so translucent windows never double-composite.
        kit.fill(frame):SetVertexColor(0, 0, 0, 0)
        local top, bottom = gradientColors()
        local createColor = _G.CreateColor
        if type(createColor) == "function" and grad.SetGradient then
            grad:SetVertexColor(1, 1, 1, 1)
            grad:SetGradient("VERTICAL",
                createColor(bottom[1], bottom[2], bottom[3], alpha),
                createColor(top[1], top[2], top[3], alpha))
        else
            grad:SetVertexColor(top[1], top[2], top[3], alpha)
        end
        grad:Show()
    end
end

local function resolveFlare()
    local rt
    local P = type(ns.PALETTE) == "table" and ns.PALETTE or nil
    if P then
        local out = {}
        local function set(k, src, a)
            local c = validRGB(src, a)
            if c then out[k] = c end
        end
        set("accent", P.bronze4)
        set("pinFill", P.bronze4)
        set("selected", P.bronze4, 0.14)
        set("windowBorder", P.bronze3)
        set("thumb", P.bronze3)
        set("pinRing", P.bronze3)
        set("accentLine", P.bronze3, 0.6)
        set("border", P.bronze2, 0.8)
        set("divider", P.bronze2, 0.4)
        set("separator", P.bronze2, 0.4)
        set("rowLine", P.bronze2, 0.2)
        set("accent2", P.goldHighlight)
        set("hover", P.goldHighlight, 0.1)
        set("glow", P.goldOn)
        set("title", P.parchment)
        if next(out) then rt = out end
    end
    local font
    if type(ns.GetFontPath) == "function" then
        local ok, path = pcall(ns.GetFontPath, ns.GLOBAL_FONT or "__global")
        if ok and type(path) == "string" and path ~= "" then
            -- Normalize forward slashes so Polestar's cold-start addon font redraw matches.
            font = { regular = path:gsub("/", "\\") }
        end
    end
    return rt, font
end

local activeTheme
local applied = false
local hookedSettings, hookedDb
local cbOwner = {}

local function onFlareChanged()
    if activeTheme and activeTheme.SkinId and activeTheme.SkinId() == SKIN_ID then
        activeTheme.Refresh()
    end
end

local function installHooks()
    local settings = ns.Settings
    if hookedSettings ~= settings and type(settings) == "table" and type(settings.ApplyAllFonts) == "function" then
        local hook = _G.hooksecurefunc
        if type(hook) == "function" and pcall(hook, settings, "ApplyAllFonts", onFlareChanged) then
            hookedSettings = settings
        end
    end
    local db = ns.db
    if hookedDb ~= db and type(db) == "table" and type(db.RegisterCallback) == "function" then
        local ok = pcall(function()
            db.RegisterCallback(cbOwner, "OnProfileChanged", onFlareChanged)
            db.RegisterCallback(cbOwner, "OnProfileCopied", onFlareChanged)
            db.RegisterCallback(cbOwner, "OnProfileReset", onFlareChanged)
        end)
        if ok then hookedDb = db end
    end
end

local function onApply()
    applied = true
    installHooks()
end

local function addonVersion()
    local api = _G.C_AddOns
    local fn = type(api) == "table" and api.GetAddOnMetadata
    local version = type(fn) == "function" and fn(ADDON_NAME, "Version") or nil
    if type(version) == "string" and version ~= "" and #version <= 40 then
        return version
    end
    return nil
end

local function buildSpec(Theme)
    local white = Theme.Media and Theme.Media("white") or "Interface\\Buttons\\WHITE8x8"
    return {
        api = 2, name = "FlareUI", addon = ADDON_NAME, author = "Malkkav", version = addonVersion(),
        desc = L and L["Warm dark charcoal, parchment text, and brushed bronze borders matching FlareUI."]
            or "Warm dark charcoal, parchment text, and brushed bronze borders matching FlareUI.",
        base = "polestar", tokens = TOKENS, arrow = "flat", mapIcons = "polestar",
        paint = {
            window = surface(Theme, white, false),
            guide = surface(Theme, white, false),
            toast = surface(Theme, white, false),
            panel = surface(Theme, white, true),
        },
        resolve = resolveFlare, onApply = onApply,
        shadow = { size = 32, drop = 8, alpha = 0.85 }, preset = PRESET,
    }
end

local registered = false

local function tryRegister()
    if registered then return true end
    local polestar = _G.Polestar
    local Theme = type(polestar) == "table" and polestar.Theme or nil
    if type(Theme) ~= "table" then return false end
    registered = true
    if type(Theme.RegisterSkin) ~= "function" or (Theme.API_VERSION or 0) < 2 then
        return true
    end
    activeTheme = Theme
    Theme.RegisterSkin(SKIN_ID, buildSpec(Theme))
    return true
end

local done = tryRegister()
if not done or (applied and not (hookedSettings and hookedDb)) then
    local loader = CreateFrame("Frame")
    if not done then loader:RegisterEvent("ADDON_LOADED") end
    loader:RegisterEvent("PLAYER_LOGIN")
    loader:SetScript("OnEvent", function(self, event, addon)
        if event == "ADDON_LOADED" then
            if addon ~= "Polestar" then return end
            if not tryRegister() then return end
            if not applied or (hookedSettings and hookedDb) then
                self:UnregisterAllEvents()
                self:SetScript("OnEvent", nil)
            else
                self:UnregisterEvent("ADDON_LOADED")
            end
        elseif event == "PLAYER_LOGIN" then
            if not registered then tryRegister() end
            if applied then
                installHooks()
                onFlareChanged()
            end
            self:UnregisterAllEvents()
            self:SetScript("OnEvent", nil)
        end
    end)
end
