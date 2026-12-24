-- The FlareUI theme for RestedXP Guides: offered before it starts, registered after, nothing without it.
local function World(exists, rxp, themes)
    local env = setmetatable({
        C_AddOns = { DoesAddOnExist = function(name) return exists and name == "RXPGuides" end },
        GameFontNormal = { GetFont = function() return "Fonts\\FRIZQT__.TTF", 12, "" end },
        RXP = rxp, RXPGuides_Themes = themes,
    }, { __index = _G })
    env._G = env
    env.frames = {}
    env.CreateFrame = function()
        local frame = { events = {}, scripts = {} }
        function frame:RegisterEvent(e) self.events[e] = true end
        function frame:UnregisterEvent(e) self.events[e] = nil end
        function frame:SetScript(k, v) self.scripts[k] = v end
        env.frames[#env.frames + 1] = frame
        return frame
    end
    env.hooksecurefunc = function(t, k, post)
        local orig = t[k]
        t[k] = function(...) orig(...) post(...) end
    end
    local errors = {}
    local ns = { PALETTE = { ground = { 0.05, 0.04, 0.03 }, bronze1 = { 0.32, 0.24, 0.13 }, bronze3 = { 0.65, 0.49, 0.27 },
                             bronze4 = { 0.80, 0.60, 0.34 }, bronze5 = { 0.85, 0.68, 0.47 } }, WINDOW_STYLE = { top = { 0.085, 0.075, 0.060, 1 } },
                 LogError = function(where, err) errors[#errors + 1] = where .. ": " .. tostring(err) end }
    setfenv(assert(loadfile("Modules/RestedXP.lua")), env)("FlareUI", ns)
    return env, ns, errors
end

-- not installed: nothing is made
local env = World(false)
assert(env.RXPGuides_Themes == nil)

-- the usual order (FlareUI first): in the list RestedXP reads, after another addon's theme
local other = { name = "Other" }
local ns, errors
env, ns, errors = World(true, nil, { other })
assert(#env.RXPGuides_Themes == 2 and env.RXPGuides_Themes[1] == other and #errors == 0)
local theme = env.RXPGuides_Themes[2]
assert(theme.name == "FlareUI" and theme.displayName == "FlareUI" and theme.author == "Malkkav" and theme.applicable == true)
-- every field its own themes give: a missing one is filled with RestedXP's blue
for _, key in ipairs({ "background", "bottomFrameBG", "bottomFrameHighlight", "mapPins", "borderColor" }) do
    assert(#theme[key] == 4, key)
    for _, v in ipairs(theme[key]) do assert(v >= 0 and v <= 1, key) end
end
assert(#theme.textColor == 3 and theme.tooltip == "|cFFD9AD78" and theme.font == "Fonts\\FRIZQT__.TTF")
assert(theme.texturePath:sub(-1) == "/" and theme.headerTexture and theme.bgTextures.edge and theme.bgTextures.bottom)
-- the border file is shipped, and the palette isn't shared: RestedXP may write to a theme
assert(io.open((theme.edges.edge:gsub("^Interface/AddOns/FlareUI/", "")) .. ".tga", "rb"), "the bronze border")
assert(theme.mapPins ~= ns.PALETTE.bronze4)
env = World(true)
assert(#env.RXPGuides_Themes == 1, "no list yet: one is made")

-- RestedXP started first: registered straight away; applied only when it is the picked one
local function Started(picked)
    local rxp = { activeTheme = { name = "RXP Blue" }, themes = {}, settings = { profile = { activeTheme = picked } }, updates = 0 }
    function rxp:RegisterTheme(t) self.themes[t.name] = t end
    function rxp:UpdateTheme()
        self.updates = self.updates + 1
        self.activeTheme = self.activeTheme or self.themes[self.settings.profile.activeTheme]
    end
    return rxp
end
local rxp = Started("RXP Blue")
env = World(true, rxp)
assert(rxp.themes.FlareUI and rxp.updates == 0 and rxp.activeTheme.name == "RXP Blue" and env.RXPGuides_Themes == nil)
rxp = Started("FlareUI")
World(true, rxp)
assert(rxp.updates == 1 and rxp.activeTheme == rxp.themes.FlareUI, "a picked FlareUI theme comes back")

-- a change on RestedXP's side is logged, never thrown
rxp = Started("FlareUI")
rxp.RegisterTheme = function() error("changed") end
env, ns, errors = World(true, rxp)
assert(#errors == 1 and errors[1]:find("changed") and rxp.activeTheme.name == "RXP Blue")

rxp = Started("FlareUI")
rxp.UpdateTheme = function() error("update") end
env, ns, errors = World(true, rxp)
assert(#errors == 1 and rxp.activeTheme.name == "RXP Blue", "its old theme stays when the update fails")

-- the arrow: ours on the FlareUI theme, its own on any other, each time a theme is applied
local OURS, THEIRS = "Interface/AddOns/FlareUI/Media/Art/GuideArrow", "their arrow"
assert(io.open("Media/Art/GuideArrow.tga", "rb"), "the bronze arrow is shipped")
local function WithArrow(theme)
    local rxp = { activeTheme = theme and { name = theme } }
    rxp.arrowFrame = { texture = { SetTexture = function(self, file) self.file = file end } }
    function rxp.arrowFrame:UpdateSubTheme() self.texture:SetTexture(THEIRS) end
    return rxp, rxp.arrowFrame
end
local function Fire(e, name)
    local frame = e.frames[1]
    if frame.events.ADDON_LOADED then frame.scripts.OnEvent(frame, "ADDON_LOADED", name) end
end
env, ns, errors = World(true)
Fire(env, "SomethingElse")
assert(env.frames[1].events.ADDON_LOADED, "still waiting for RestedXP")
local arrow
rxp, arrow = WithArrow()
env.RXP = rxp
Fire(env, "RXPGuides")
assert(not env.frames[1].events.ADDON_LOADED and arrow.texture.file == nil, "hooked, no theme yet")
rxp.activeTheme = { name = "FlareUI" }
arrow:UpdateSubTheme()
assert(arrow.texture.file == OURS)
rxp.activeTheme = { name = "RXP Blue" }
arrow:UpdateSubTheme()
assert(arrow.texture.file == THEIRS, "another theme keeps its own arrow")
assert(#errors == 0)

-- RestedXP started first: painted at once, nothing to wait for
rxp, arrow = WithArrow("FlareUI")
rxp.RegisterTheme, rxp.UpdateTheme = function() end, function() end
env, ns, errors = World(true, rxp)
assert(arrow.texture.file == OURS and #env.frames == 0 and #errors == 0)

-- its arrow changed shape: left alone, no error
rxp, arrow = WithArrow("FlareUI")
arrow.UpdateSubTheme = nil
rxp.RegisterTheme = function() end
env, ns, errors = World(true, rxp)
assert(arrow.texture.file == nil and #errors == 0)

print("PASS: FlareUI theme for RestedXP: offered, registered late, its arrow, nothing without it")
