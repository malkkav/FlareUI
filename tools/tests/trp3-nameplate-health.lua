-- Drive the host's claim, profile refresh and queued redraw with TRP3 3.5.6 display info.
local token = "nameplate1"
local T = assert(loadfile("tools/tests/fixtures/nameplate-claims.lua"))(function(_, ns)
    ns.db.profile.nameplates.healthColor = "class"
end)
local NP, env = T.NP, T.env
local plate = T.plate(token)
T.claim(token)
local function rgb()
    return { assert(T.parts(plate)).health:GetStatusBarColor() }
end
local function expect(color, why)
    local got = rgb()
    assert(got[1] == color[1] and got[2] == color[2] and got[3] == color[3], why)
end
local function redraw()
    NP.updateQueue.driver:RunScript("OnUpdate", 0)
    assert(#T.errors == 0, T.errors[1])
end

local host = NP.Color("hostile")
expect(host, "no TRP3: ordinary reaction colour")
local custom = { 0.11, 0.22, 0.33 }
local info = { isRoleplayUnit = true, shouldColorHealth = true,
    color = { GetRGB = function() return unpack(custom) end } }
local listener
env.TRP3_NamePlates = {
    RegisterCallback = function(owner) listener = owner end,
    UnregisterCallback = function() listener = nil end,
    GetUnitDisplayInfo = function(_, unit) assert(unit == token); return info end,
}
local function publish(data)
    listener:OnNamePlateDataUpdated("OnNamePlateDataUpdated", plate, token, data)
    redraw()
end

NP.RP.Start()
redraw()
expect(custom, "initial display info recolours an already claimed bar")
publish(nil)
expect(host, "TRP3 withdrawing display info restores the host colour")
info.shouldHide = true
publish(info)
expect(host, "hidden RP data does not colour the bar")
info.shouldHide, info.shouldColorHealth, info.shouldColorName = false, false, true
publish(info)
expect(host, "name colour alone does not colour the bar")
info.shouldColorHealth = true
publish(info)
expect(custom, "health colour enabled again")
info.color = nil
publish(info)
expect(host, "no profile colour restores the host colour")
info.color = { GetRGB = function() return unpack(custom) end }

local access = env.canaccessvalue
env.UnitIsTapDenied = function() return "restricted" end
env.canaccessvalue = function(value) return value ~= "restricted" and access(value) end
publish(info)
expect(host, "unreadable tap state keeps the host fallback")
env.canaccessvalue = access
env.UnitIsTapDenied = function() return true end
publish(info)
expect(NP.Color("tapped"), "tap colour wins")
env.UnitIsTapDenied = function() return false end
env.UnitAffectingCombat = function() return true end
env.UnitThreatSituation = function() return 2 end
NP.TypeSet("enemyNpc", "threat", "always")
NP:Refresh()
expect(NP.Color("aggro"), "threat colour wins")
env.UnitAffectingCombat = function() return false end
local lookup = env.C_NamePlate.GetNamePlateForUnit
env.C_NamePlate.GetNamePlateForUnit = function(unit)
    if unit == "focus" then return plate end
    return lookup(unit)
end
T.ns.db.profile.nameplates.colorFocus = true
NP:Refresh()
expect(NP.Color("focus"), "focus colour wins")
env.C_NamePlate.GetNamePlateForUnit = lookup
NP.TypeSet("enemyNpc", "healthColor", "reaction")
NP:ProfileChanged()
expect(host, "reaction profile restores the host colour")
NP.TypeSet("enemyNpc", "healthColor", "class")
NP:ProfileChanged()
expect(custom, "class profile uses current display info")
T.ns.db.profile.nameplates.enemyNpcs = false
NP:Refresh()
publish(info)
expect(host, "a hidden enemy plate keeps the host colour")
assert(not T.parts(plate).root:IsShown(), "colour callback leaves the host plate hidden")
T.ns.db.profile.nameplates.enemyNpcs = true
NP:Refresh()
expect(custom, "showing the plate restores its current colour")

NP.RP.Stop()
redraw()
expect(host, "unsubscribing restores the host colour")
NP.RP.Start()
redraw()
expect(custom, "resubscribing restores the current profile colour")
T.release(token)
T.claim(token)
expect(host, "recycled token starts without the departed unit's RP colour")

-- A player changes profile while the same plate stays up, then disconnects.
T.release(token)
env.UnitIsPlayer = function() return true end
env.UnitIsConnected = function() return true end
T.claim(token)
local class = rgb()
publish(info)
expect(custom, "connected player uses profile colour")
custom = { 0.41, 0.52, 0.63 }
publish(info)
expect(custom, "profile update repaints a visible player")
publish(nil)
expect(class, "player with no display info returns to host class colour")
env.UnitIsConnected = function() return false end
publish(nil)
local disconnected = rgb()
publish(info)
expect(disconnected, "disconnected player keeps the host colour")
print("PASS: TRP3 health colours follow host redraw, precedence and plate lifetime")
