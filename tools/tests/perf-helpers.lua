-- Minimal loader for exercising real addon functions with deterministic client doubles.
local H = {}
function H.read(path)
    local f = assert(io.open(path, 'rb')); local s = f:read('*a'); f:close()
    return (s:gsub('\r\n', '\n'))   -- (: line endings never matter)
end
-- Tests load whole modules: no test cuts production code. H.section and H.load stay only for
-- tools/verify-doesitdieplus.lua, which checks pieces of the separate DoesItDie Plus addon.
function H.section(source, first, last)
    local a = assert(source:find(first, 1, true), first)
    local b = assert(source:find(last, a, true), last)
    return source:sub(a, b - 1)
end
function H.load(code) return assert((loadstring or load)(code))() end

-- The whole of Core.lua into env, with ns (no part cut out,). The doubles a test put in ns before
-- win over what Core.lua sets; libraries the test's LibStub doesn't know are empty while it loads.
function H.loadCore(env, ns)
    local doubles = {}
    for key, value in pairs(ns) do doubles[key] = value end
    local libStub = env.LibStub
    local editMode = { IsInEditMode = function() return false end, SettingType = { Dropdown = 1, Checkbox = 2 } }
    env.LibStub = function(name, ...)
        if libStub then
            local ok, lib = pcall(libStub, name, ...)
            if ok and lib then return lib end
        end
        if name == "FlareEditMode" then return editMode end
        return {}
    end
    env.GetLocale = env.GetLocale or function() return "enUS" end
    env.NUM_CHAT_WINDOWS = env.NUM_CHAT_WINDOWS or 1
    env.CopyTable = env.CopyTable or function(t) local c = {} for k, v in pairs(t) do c[k] = v end return c end
    env.ns = ns
    setfenv(assert(loadfile("Core.lua")), env)("FlareUI", ns)
    setfenv(assert(loadfile("Shared.lua")), env)("FlareUI", ns)   -- (as the TOC: right after Core.lua)
    env.LibStub = libStub
    for key, value in pairs(doubles) do ns[key] = value end
    -- (single buttons handed to aura group initializers, not Blizzard's batch of 10: no bare spares)
    if ns.AuraGroups then ns.AuraGroups.BATCH = 0 end
end
return H
