local _, ns = ...

--------------------------------------------------
-- RESTEDXP GUIDES: a FlareUI theme in its own theme list (its options > Choose Theme). Only offered: the
-- player picks it there, so no option here. RestedXP reads the global RXPGuides_Themes once, when it
-- starts; when another addon made it start before us, its RegisterTheme takes the theme instead.
-- Its button and class art stay its own (the dark set), and its new window (V2) makes its colours from
-- these same fields. The arrow is ours: the dark set's is black, and a theme can't change it alone.
--------------------------------------------------
local RestedXP = {}
ns.RestedXP = RestedXP

RestedXP.NAME = "FlareUI"   -- (saved by RestedXP as the picked theme: never rename)
local WHITE = "Interface/BUTTONS/WHITE8X8"
-- FlareUI Thin in the frame bronze: RestedXP draws a border file as it is, with no tint
local BORDER = "Interface/AddOns/FlareUI/Media/Borders/FlareUI-Thin-Bronze"

RestedXP.ARROW = "Interface/AddOns/FlareUI/Media/Art/GuideArrow"   -- (tools/arrowart.js)

local function Color(c, alpha) return { c[1], c[2], c[3], alpha or 1 } end

function RestedXP.Theme()
    local P = ns.PALETTE
    local light = P.bronze5
    return {
        name = RestedXP.NAME, displayName = "FlareUI", author = "Malkkav",
        applicable = true,
        background = Color(P.ground),
        bottomFrameBG = Color(ns.WINDOW_STYLE.top),
        bottomFrameHighlight = Color(P.bronze1),   -- the step under the mouse; V2: the inner borders
        borderColor = Color(P.bronze3),            -- V2: the outer borders
        mapPins = Color(P.bronze4),                -- pin numbers and route lines on the map
        tooltip = string.format("|cFF%02X%02X%02X", light[1] * 255 + 0.5, light[2] * 255 + 0.5, light[3] * 255 + 0.5),
        textColor = { 0.93, 0.91, 0.87 },
        -- the game's font, as its own themes: it sets a font once and writes at once, which throws
        -- while a font file of ours is still loading
        font = (GameFontNormal:GetFont()),
        texturePath = "Interface/AddOns/RXPGuides/Textures/DarkMode/",
        headerTexture = "rxp-banner",
        bgTextures = { edge = WHITE, bottom = WHITE, guideName = WHITE },
        edges = { edge = BORDER, guideName = BORDER },
    }
end

function RestedXP.Offer()
    local C_AddOns = _G.C_AddOns
    if not (C_AddOns and C_AddOns.DoesAddOnExist and C_AddOns.DoesAddOnExist("RXPGuides")) then return end
    local rxp = _G.RXP
    if type(rxp) == "table" and rxp.activeTheme and type(rxp.RegisterTheme) == "function" then
        -- already started: a picked FlareUI theme wasn't there yet and its default stood in
        rxp:RegisterTheme(RestedXP.Theme())
        local profile = rxp.settings and rxp.settings.profile
        if profile and profile.activeTheme == RestedXP.NAME and type(rxp.UpdateTheme) == "function" then
            local before = rxp.activeTheme
            rxp.activeTheme = nil   -- (it keeps a theme once set)
            local ok, err = pcall(rxp.UpdateTheme, rxp)
            rxp.activeTheme = rxp.activeTheme or before
            if not ok then error(err, 0) end
        end
        return
    end
    local themes = _G.RXPGuides_Themes
    if type(themes) ~= "table" then
        themes = {}
        _G.RXPGuides_Themes = themes
    end
    themes[#themes + 1] = RestedXP.Theme()
end

-- RestedXP sets its own arrow each time it applies a theme; ours goes on after it, on our theme only
function RestedXP.PaintArrow(arrow)
    local rxp = _G.RXP
    local theme = type(rxp) == "table" and rxp.activeTheme
    if theme and theme.name == RestedXP.NAME and arrow.texture then arrow.texture:SetTexture(RestedXP.ARROW) end
end

-- true once there is nothing left to wait for
function RestedXP.HookArrow()
    local rxp = _G.RXP
    local arrow = type(rxp) == "table" and rxp.arrowFrame
    if not arrow then return false end
    if type(arrow.UpdateSubTheme) == "function" then
        hooksecurefunc(arrow, "UpdateSubTheme", RestedXP.PaintArrow)
        RestedXP.PaintArrow(arrow)   -- (it may have applied its theme already)
    end
    return true
end

local function Try(func)
    local ok, result = pcall(func)
    if not ok and ns.LogError then ns.LogError("RestedXP theme", result) end
    return ok and result
end

Try(RestedXP.Offer)
if not Try(RestedXP.HookArrow) then
    local wait = CreateFrame("Frame")
    wait:RegisterEvent("ADDON_LOADED")
    wait:SetScript("OnEvent", function(self, _, name)
        if name ~= "RXPGuides" then return end
        self:UnregisterEvent("ADDON_LOADED")
        Try(RestedXP.HookArrow)
    end)
end
