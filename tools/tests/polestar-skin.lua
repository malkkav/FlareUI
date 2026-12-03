-- Tests for Modules/PolestarSkin.lua: Skin-only Polestar Skin API v2 integration.
local function readFile(path)
    local f = assert(io.open(path, "r"))
    local s = f:read("*a")
    f:close()
    return s
end

-- 1. TOC metadata and module placement
do
    local toc = readFile("FlareUI.toc")
    assert(toc:find("## X%-Polestar%-Skin: flareui", 1), "FlareUI.toc must declare X-Polestar-Skin: flareui")
    local localePos = assert(toc:find("Locales\\Locale%.lua", 1), "missing Locales\\Locale.lua in TOC")
    local corePos = assert(toc:find("Core%.lua", 1), "missing Core.lua in TOC")
    local mediaPos = assert(toc:find("Media%.lua", 1), "missing Media.lua in TOC")
    local skinPos = assert(toc:find("Modules\\PolestarSkin%.lua", 1), "missing PolestarSkin.lua in TOC")
    assert(skinPos > localePos and skinPos > corePos and skinPos > mediaPos,
        "Modules\\PolestarSkin.lua must load after Locales\\Locale.lua, Core.lua, and Media.lua")
end

-- Helper: build isolated WoW + Polestar doubles and load Modules/PolestarSkin.lua via loadfile
local GLOBAL_KEYS = { "CreateFrame", "CreateColor", "hooksecurefunc", "C_AddOns", "Polestar" }

local function runCase(opts)
    opts = opts or {}
    local frames = {}
    local hooked = {}
    local savedGlobals = {}
    for _, k in ipairs(GLOBAL_KEYS) do savedGlobals[k] = _G[k] end

    _G.CreateFrame = function()
        local f = {
            events = {},
            scripts = {},
            unregisteredAll = 0,
            RegisterEvent = function(self, ev) self.events[ev] = true end,
            UnregisterEvent = function(self, ev) self.events[ev] = nil end,
            UnregisterAllEvents = function(self)
                self.events = {}
                self.unregisteredAll = self.unregisteredAll + 1
            end,
            SetScript = function(self, kind, fn) self.scripts[kind] = fn end,
        }
        frames[#frames + 1] = f
        return f
    end

    if opts.noCreateColor then
        _G.CreateColor = nil
    else
        _G.CreateColor = function(r, g, b, a) return { r = r, g = g, b = b, a = a } end
    end

    _G.hooksecurefunc = function(tbl, key, fn)
        local orig = tbl[key]
        hooked[#hooked + 1] = { tbl = tbl, key = key, fn = fn }
        tbl[key] = function(...)
            local r = orig(...)
            fn(...)
            return r
        end
    end

    _G.C_AddOns = opts.cAddOns

    local registeredSkins = {}
    local schemeCalls = 0
    local refreshes = 0
    local activeSkinId = opts.activeSkinId or "flareui"

    local function makePolestar(apiVersion, callOnApply)
        local Theme = {
            API_VERSION = apiVersion,
            Media = function(name) return "Interface\\AddOns\\Polestar\\Media\\" .. name end,
            Color = function(name)
                if name == "windowBorder" then return 0.65, 0.49, 0.27, 1 end
                if name == "menuBg" then return 0.08, 0.07, 0.06, 0.99 end
                if name == "panel" then return 0.08, 0.07, 0.06, 0.98 end
                return 1, 1, 1, 1
            end,
            GroundAlpha = function() return 0.97 end,
            SkinId = function() return activeSkinId end,
            Refresh = function() refreshes = refreshes + 1 end,
            RegisterScheme = function()
                schemeCalls = schemeCalls + 1
                return true
            end,
            RegisterSkin = function(id, spec)
                registeredSkins[#registeredSkins + 1] = { id = id, spec = spec }
                if callOnApply and spec.onApply then spec.onApply(id) end
                return true
            end,
        }
        return { Theme = Theme }
    end

    if opts.polestarAtLoad then
        _G.Polestar = makePolestar(opts.apiVersion or 2, opts.callOnApplyOnRegister)
    else
        _G.Polestar = nil
    end

    local ns = opts.ns or {}
    local chunk = assert(loadfile("Modules/PolestarSkin.lua"))
    chunk("FlareUI", ns)

    local function cleanup()
        for _, k in ipairs(GLOBAL_KEYS) do _G[k] = savedGlobals[k] end
    end

    return {
        frames = frames,
        hooked = hooked,
        ns = ns,
        registeredSkins = registeredSkins,
        makePolestar = makePolestar,
        getSchemeCalls = function() return schemeCalls end,
        getRefreshes = function() return refreshes end,
        setSkinId = function(id) activeSkinId = id end,
        cleanup = cleanup,
    }
end

-- 2. Immediate registration when Polestar API v2 is already loaded
do
    local env = runCase({
        polestarAtLoad = true,
        apiVersion = 2,
        cAddOns = { GetAddOnMetadata = function(addon, key)
            assert(addon == "FlareUI" and key == "Version")
            return "7.2.2"
        end },
    })
    assert(#env.frames == 0, "no event frame needed when Polestar v2 is already loaded and not yet applied")
    assert(env.getSchemeCalls() == 0, "must never call RegisterScheme")
    assert(#env.registeredSkins == 1, "must register skin once")
    local reg = env.registeredSkins[1]
    assert(reg.id == "flareui")
    local spec = reg.spec
    assert(spec.api == 2 and spec.name == "FlareUI" and spec.addon == "FlareUI")
    assert(spec.author == "Malkkav" and spec.version == "7.2.2")
    assert(spec.desc == "Warm dark charcoal, parchment text, and brushed bronze borders matching FlareUI.")
    assert(spec.base == "polestar" and spec.scheme == nil, "must be Skin-only with nil scheme")
    assert(spec.tokens.bg == "#0d0a08f7" and spec.tokens.textMuted == "#9d8f7e")
    assert(spec.tokens.progress == "#edd9ad14" and spec.tokens.box == "#edd9ad38" and spec.tokens.mover == "#edd9ad0f")
    assert(spec.shadow.size == 32 and spec.shadow.drop == 8 and spec.shadow.alpha == 0.85)
    assert(spec.preset["ui.band"] == false and spec.preset["ui.shadow"] == true)
    env.cleanup()
end

-- 2b. Localized description flows from ns.L into spec.desc
do
    local descKey = "Warm dark charcoal, parchment text, and brushed bronze borders matching FlareUI."
    local env = runCase({
        polestarAtLoad = true,
        apiVersion = 2,
        ns = { L = { [descKey] = "Charbon mat, parchemin et bordures bronze assortis à FlareUI." } },
    })
    assert(env.registeredSkins[1].spec.desc == "Charbon mat, parchemin et bordures bronze assortis à FlareUI.",
        "spec.desc must use translated string from ns.L")
    env.cleanup()
end

-- 3. Deferred registration via ADDON_LOADED("Polestar") when FlareUI loads first
do
    local env = runCase({ polestarAtLoad = false })
    assert(#env.frames == 1, "must attach one listener frame when Polestar not yet loaded")
    local f = env.frames[1]
    assert(f.events.ADDON_LOADED and f.events.PLAYER_LOGIN)
    -- Unrelated addon is ignored
    f.scripts.OnEvent(f, "ADDON_LOADED", "SomeOtherAddon")
    assert(#env.registeredSkins == 0 and f.events.ADDON_LOADED)
    -- Polestar event before global exists does not prematurely unregister
    f.scripts.OnEvent(f, "ADDON_LOADED", "Polestar")
    assert(#env.registeredSkins == 0 and f.events.ADDON_LOADED)
    -- Polestar loads and registers
    _G.Polestar = env.makePolestar(2, false)
    f.scripts.OnEvent(f, "ADDON_LOADED", "Polestar")
    assert(#env.registeredSkins == 1 and env.getSchemeCalls() == 0)
    assert(next(f.events) == nil and f.scripts.OnEvent == nil, "listener must clean up after registration")
    env.cleanup()
end

-- 4. No Polestar installed -> PLAYER_LOGIN cleans up all listeners
do
    local env = runCase({ polestarAtLoad = false })
    local f = env.frames[1]
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
    assert(#env.registeredSkins == 0)
    assert(next(f.events) == nil and f.scripts.OnEvent == nil, "must leave zero listeners when Polestar absent")
    env.cleanup()
end

-- 5. Polestar loaded before PLAYER_LOGIN without ADDON_LOADED -> registers on PLAYER_LOGIN and cleans up
do
    local env = runCase({ polestarAtLoad = false })
    local f = env.frames[1]
    _G.Polestar = env.makePolestar(2, false)
    f.scripts.OnEvent(f, "PLAYER_LOGIN")
    assert(#env.registeredSkins == 1)
    assert(next(f.events) == nil and f.scripts.OnEvent == nil)
    env.cleanup()
end

-- 6. Polestar older than Skin API v2 -> no registration, no listener frame
do
    local env = runCase({ polestarAtLoad = true, apiVersion = 1 })
    assert(#env.registeredSkins == 0, "must not register against Skin API v1")
    assert(#env.frames == 0, "must not create listener when Polestar is already present with API < 2")
    env.cleanup()
end

-- 7. Early onApply before ns.Settings / ns.db exist -> completes hooks on PLAYER_LOGIN (both load orders)
do
    local callbacks = {}
    local function attachLater(ns)
        ns.Settings = { ApplyAllFonts = function() end }
        ns.db = { RegisterCallback = function(_, event, fn) callbacks[event] = fn end }
    end

    -- 7a: Polestar loaded before FlareUI, immediately invokes onApply
    local env = runCase({ polestarAtLoad = true, apiVersion = 2, callOnApplyOnRegister = true })
    assert(#env.frames == 1 and not env.frames[1].events.ADDON_LOADED and env.frames[1].events.PLAYER_LOGIN)
    attachLater(env.ns)
    env.frames[1].scripts.OnEvent(env.frames[1], "PLAYER_LOGIN")
    assert(#env.hooked == 1 and callbacks.OnProfileChanged and callbacks.OnProfileCopied and callbacks.OnProfileReset)
    assert(env.getRefreshes() == 1, "early-applied skin must refresh on PLAYER_LOGIN once FlareUI state is ready")
    assert(next(env.frames[1].events) == nil and env.frames[1].scripts.OnEvent == nil)
    env.cleanup()

    -- 7b: ADDON_LOADED("Polestar") invokes onApply before ns.db exists
    callbacks = {}
    local env2 = runCase({ polestarAtLoad = false })
    _G.Polestar = env2.makePolestar(2, true)
    env2.frames[1].scripts.OnEvent(env2.frames[1], "ADDON_LOADED", "Polestar")
    assert(not env2.frames[1].events.ADDON_LOADED and env2.frames[1].events.PLAYER_LOGIN)
    attachLater(env2.ns)
    env2.frames[1].scripts.OnEvent(env2.frames[1], "PLAYER_LOGIN")
    assert(#env2.hooked == 1 and callbacks.OnProfileReset and env2.getRefreshes() == 1)
    assert(next(env2.frames[1].events) == nil and env2.frames[1].scripts.OnEvent == nil)
    env2.cleanup()
end

-- 8. resolve(): live palette mapping, invalid color rejection, and forward-slash font normalization
do
    local fontPath = "Interface/AddOns/FlareUI/Media/Fonts/BarlowCondensed-Regular.ttf"
    local ns = {
        GLOBAL_FONT = "__global",
        PALETTE = {
            bronze4 = { 0.80, 0.60, 0.34 },
            bronze3 = { r = 0.65, g = 0.49, b = 0.27 },
            bronze2 = { 0.50, 0.38, 0.21 },
            goldHighlight = { 1, 0.84, 0.50 },
            goldOn = { 1, 0.82, 0.25 },
            parchment = { 0.93, 0.85, 0.68 },
        },
        GetFontPath = function(face)
            assert(face == "__global")
            return fontPath
        end,
    }
    local env = runCase({ polestarAtLoad = true, apiVersion = 2, ns = ns })
    local resolve = env.registeredSkins[1].spec.resolve

    local rt, font = resolve({})
    assert(rt and rt.accent[1] == 0.80 and rt.windowBorder[2] == 0.49 and rt.border[4] == 0.8)
    assert(rt.selected[4] == 0.14 and rt.hover[4] == 0.1 and rt.title[1] == 0.93)
    assert(font and font.regular == "Interface\\AddOns\\FlareUI\\Media\\Fonts\\BarlowCondensed-Regular.ttf",
        "forward slashes must normalize to backslashes")

    -- Invalid palette values rejected safely
    local nan = 0 / 0
    ns.PALETTE = {
        bronze4 = "not-a-table",
        bronze3 = { "bad", 0.5, 0.5 },
        bronze2 = { nan, 0.5, 0.5 },
        goldHighlight = { 1.5, 0.5, 0.5 },
        goldOn = { -0.1, 0.5, 0.5 },
        parchment = nil,
    }
    ns.GetFontPath = function() error("boom") end
    local rt2, font2 = resolve({})
    assert(rt2 == nil and font2 == nil, "invalid palette values and throwing GetFontPath must fail gracefully")

    -- Empty ns returns nil, nil
    ns.PALETTE = nil
    ns.GetFontPath = nil
    local rt3, font3 = resolve({})
    assert(rt3 == nil and font3 == nil)
    env.cleanup()
end

-- 9. Painters: window, guide, toast, panel + psBare, psNoBorder, psMenu, psBgColor, psBgAlpha, fallback without CreateColor
do
    local function makeTexture()
        return {
            shown = false,
            SetTexture = function(self, p) self.texture = p end,
            SetAllPoints = function(self, f) self.allPoints = f end,
            SetVertexColor = function(self, r, g, b, a) self.vc = { r, g, b, a } end,
            SetGradient = function(self, dir, c1, c2) self.grad = { dir = dir, min = c1, max = c2 } end,
            SetAlpha = function(self, a) self.alpha = a end,
            Show = function(self) self.shown = true end,
            Hide = function(self) self.shown = false end,
        }
    end

    local function makeKit()
        local stores = {}
        local kit = { bareCount = 0, hideBorderCount = 0, borders = {} }
        kit.store = function(f)
            if not stores[f] then stores[f] = {} end
            return stores[f]
        end
        kit.fill = function(f)
            if not f._fill then f._fill = makeTexture() end
            return f._fill
        end
        kit.bare = function() kit.bareCount = kit.bareCount + 1 end
        kit.hideBorder = function() kit.hideBorderCount = kit.hideBorderCount + 1 end
        kit.border = function(_, r, g, b, a) kit.borders[#kit.borders + 1] = { r, g, b, a } end
        return kit
    end

    local function makeFrame(extra)
        local f = extra or {}
        f.textures = {}
        f.CreateTexture = function(self, _, layer, _, sublevel)
            local t = makeTexture()
            t.layer, t.sublevel = layer, sublevel
            self.textures[#self.textures + 1] = t
            return t
        end
        return f
    end

    local ns = {
        WINDOW_STYLE = {
            top = { 0.10, 0.08, 0.06, 1 },
            bottom = { 0.02, 0.02, 0.02, 1 },
        },
    }
    local env = runCase({ polestarAtLoad = true, apiVersion = 2, ns = ns })
    local paint = env.registeredSkins[1].spec.paint
    local kit = makeKit()
    local baseCalls = 0
    local function base() baseCalls = baseCalls + 1 end

    -- Window normal + reuse on repaint
    local win = makeFrame()
    paint.window(win, base, kit)
    assert(baseCalls == 1 and #win.textures == 1)
    local g = win.textures[1]
    assert(g.shown and g.layer == "BACKGROUND" and g.sublevel == -6)
    assert(g.texture == "Interface\\AddOns\\Polestar\\Media\\white")
    assert(win._fill.vc[4] == 0, "base fill must be zeroed to avoid double-compositing")
    assert(g.grad.dir == "VERTICAL" and g.grad.min.r == 0.02 and g.grad.max.r == 0.10 and g.grad.max.a == 0.97)
    assert(g.alpha == nil, "must not call SetAlpha after SetGradient (clobbers vertex alpha on WoW: Forever)")
    -- Repaint with custom psBgAlpha reuses texture
    win.psBgAlpha = 0.5
    paint.window(win, base, kit)
    assert(#win.textures == 1 and g.grad.max.a == 0.5)
    -- Custom psBgColor hides gradient and preserves fill
    win._fill.vc = { 0.2, 0.3, 0.4, 0.9 }
    win.psBgColor = { 0.2, 0.3, 0.4, 0.9 }
    paint.window(win, base, kit)
    assert(not g.shown and win._fill.vc[4] == 0.9)

    -- Bare frame exits via kit.bare
    local bareWin = makeFrame({ psBare = true })
    paint.guide(bareWin, base, kit)
    assert(kit.bareCount == 1 and #bareWin.textures == 0)

    -- Panel variants: normal, psNoBorder, psMenu
    local p1 = makeFrame()
    paint.panel(p1, base, kit)
    assert(p1.textures[1].grad.max.a == 0.98)

    local p2 = makeFrame({ psNoBorder = true })
    paint.panel(p2, base, kit)
    assert(kit.hideBorderCount == 1)

    local p3 = makeFrame({ psMenu = true })
    paint.panel(p3, base, kit)
    assert(#kit.borders == 1 and kit.borders[1][1] == 0.65)
    assert(p3.textures[1].grad.max.a == 0.99)

    -- Fallback when CreateColor is absent and WINDOW_STYLE is absent
    _G.CreateColor = nil
    ns.WINDOW_STYLE = nil
    local toast = makeFrame()
    paint.toast(toast, base, kit)
    local tg = toast.textures[1]
    assert(tg.shown and tg.vc[1] == 0.085 and tg.vc[4] == 0.97 and tg.alpha == nil,
        "must not call SetAlpha after SetVertexColor (clobbers vertex alpha on WoW: Forever)")
    env.cleanup()
end

-- 10. onApply hooks: idempotent hooking + refresh only while "flareui" is active
do
    local callbacks = {}
    local fontApplyCalls = 0
    local ns = {
        Settings = { ApplyAllFonts = function() fontApplyCalls = fontApplyCalls + 1 end },
        db = { RegisterCallback = function(_, event, fn)
            callbacks[event] = (callbacks[event] or 0) + 1
            callbacks[event .. "_fn"] = fn
        end },
    }
    local env = runCase({ polestarAtLoad = true, apiVersion = 2, ns = ns })
    local onApply = env.registeredSkins[1].spec.onApply

    onApply("flareui")
    onApply("flareui") -- second call must be a no-op
    assert(#env.hooked == 1, "ApplyAllFonts must only be hooked once")
    assert(callbacks.OnProfileChanged == 1 and callbacks.OnProfileCopied == 1 and callbacks.OnProfileReset == 1)

    ns.Settings:ApplyAllFonts()
    assert(fontApplyCalls == 1 and env.getRefreshes() == 1)
    callbacks.OnProfileChanged_fn()
    callbacks.OnProfileCopied_fn()
    callbacks.OnProfileReset_fn()
    assert(env.getRefreshes() == 4)

    -- Switching away from flareui suppresses refreshes
    env.setSkinId("polestar")
    ns.Settings:ApplyAllFonts()
    callbacks.OnProfileChanged_fn()
    assert(env.getRefreshes() == 4, "must not refresh Polestar when another skin is active")
    env.cleanup()
end

print("PASS: PolestarSkin registration, load order, resolve, painters, and live hooks")
