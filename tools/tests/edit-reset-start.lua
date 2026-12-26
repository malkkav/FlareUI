-- Run from the repository root: luajit tools/tests/edit-reset-start.lua
-- Edit Mode's Reset Settings on every unit frame, group frame and Resource Bar of a new profile, in both ring styles: it gives
-- back what the player started with, so nothing changes; and a row whose box shows a text (save / restore) comes back after a pick.
local world = dofile("tools/tests/fixtures/whole-addon.lua")

local function Show(v)
    if type(v) ~= "table" then return tostring(v) end
    local t = {}
    for _, x in ipairs(v) do t[#t + 1] = tostring(x) end
    table.sort(t)
    return "{" .. table.concat(t, ",") .. "}"
end

local function Run(style)
    local ui, ns, env, lem = world({ verbose = false, setup = function(p)
        local uf = p.unitframes
        for _, t in pairs(uf) do if type(t) == "table" and t.enabled == false then t.enabled = true end end
        for _, t in pairs(uf.units) do if t.enabled == false then t.enabled = true end end
        for _, t in pairs(uf.resource.bars) do t.enabled = true end
    end })
    env.geterrorhandler = function() return function() end end
    env.AbbreviateNumbers = tostring
    getmetatable(env.UIParent).Execute = function() end
    if ns.UFRing.Style() ~= style then ns.UFRing.SetStyle(style) end
    for _, name in ipairs({ "UnitFrames", "PartyFrames", "RaidFrames", "BossFrames", "FlagCarriers", "ResourceBars" }) do
        local module = ns.modules[name] or ns[name]
        if module and module.Init then pcall(module.Init, module) end
    end
    for _ = 1, 40 do pcall(ui.flushTimers, ui) end
    local seen, wrong = {}, {}
    -- (the main tanks first: they follow the raid's settings they have none of, so the raid's Reset reaches them)
    local order = {}
    for _, r in ipairs(lem.frames) do table.insert(order, r.frame:GetName() == "FlareUI_RaidTanks" and 1 or #order + 1, r) end
    for _, r in ipairs(order) do
        local rows = lem:GetFrameSettings(r.frame)
        if rows and type(r.name) == "string" and r.frame:GetName():find("^FlareUI_[UPRBF]") then
            seen[#seen + 1] = r.frame:GetName()
            local before = {}
            local function Hidden(row)
                local h = row.ownHidden
                if row.inSection == nil then h = row.hidden end
                if type(h) == "function" then return h("Modern") and true or false end
                return h and true or false
            end
            for i, row in ipairs(rows) do
                if row.get and row.set and row.kind ~= "expander" then
                    before[i] = { Show(row.get("Modern")), Hidden(row) }
                    -- its own copy, put back: the same
                    if row.save then
                        row.restore(row.save("Modern"), "Modern")
                        if Show(row.get("Modern")) ~= before[i][1] then wrong[#wrong + 1] = r.name .. " " .. row.name .. ": restore" end
                    end
                end
            end
            for i, row in ipairs(rows) do if before[i] then row.set("Modern", row.default, true) end end
            local after = lem.afterReset and lem.afterReset[r.frame]
            if after then after("Modern") end
            for i, row in ipairs(rows) do
                if before[i] then
                    local now = Show(row.get("Modern"))
                    if now ~= before[i][1] and not (before[i][2] and Hidden(row)) then
                        wrong[#wrong + 1] = ("%s %s: %s -> %s"):format(r.name, row.name, before[i][1], now)
                    end
                end
            end
        end
    end
    assert(#wrong == 0, style .. ": Reset changes a new player's setup:\n" .. table.concat(wrong, "\n"))
    return seen
end

for _, style in ipairs({ "forever", "flareui" }) do
    local seen = " " .. table.concat(Run(style), " ") .. " "
    for _, name in ipairs({ "FlareUI_UF_Player", "FlareUI_UF_Target", "FlareUI_UF_Focus", "FlareUI_UF_Pet", "FlareUI_UF_PlayerCastBar",
        "FlareUI_Party", "FlareUI_Raid", "FlareUI_Boss", "FlareUI_FlagCarriers", "FlareUI_Resource_health", "FlareUI_Resource_swingMain" }) do
        assert(seen:find(" " .. name .. " ", 1, true), style .. ": not checked: " .. name .. " (" .. seen .. ")")
    end
end
print("PASS: Reset Settings gives a new player's setup back on every frame, in both ring styles")
