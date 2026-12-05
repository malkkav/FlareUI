local F = dofile("tools/tests/fixtures/doesitdie-frames.lua")

function CreateFrame(kind, _, parent) return F.frame(kind, parent) end
function LibStub() return { RegisterCallback = function() end } end
function strtrim(s) return s:match("^%s*(.-)%s*$") end

for _, name in ipairs({ "Target", "Focus" }) do
    local frame = F.frame()
    frame.Health = F.frame("StatusBar", frame)
    _G["FlareUI_UF_" .. name] = frame
end

local function attach(db)
    DoesItDieAdvancedDB = db
    local ns = {}
    assert(loadfile("Modules/UnitFramesDoesItDie.lua"))("FlareUI", ns)
    local loader = F.created[#F.created]
    ns.UFDoesItDie:AttachAdvanced()
    return function()
        local state = F.state[loader]
        if state.events.PLAYER_LOGOUT then state.scripts.OnEvent(loader, "PLAYER_LOGOUT") end
    end
end

local db = { customHealthBar = " ", customIconAnchor = "MyAnchor", focusMode = "off" }
local logout = attach(db)
assert(db.customHealthBar == "FlareUI_UF_Target.Health", "Advanced can attach to the target")
assert(db.customFocusHealthBar == "FlareUI_UF_Focus.Health", "Advanced can attach to the focus")
assert(db.customIconAnchor == "MyAnchor" and db.focusMode == "off", "Advanced retains its display settings")
logout()
assert(db.customHealthBar == " " and db.customFocusHealthBar == nil, "automatic paths are removed before saving")

db = { customHealthBar = "AnotherTarget.Health", customFocusHealthBar = "" }
logout = attach(db)
assert(db.customHealthBar == "AnotherTarget.Health", "the player's override takes precedence")
db.customFocusHealthBar = "AnotherFocus.Health"
logout()
assert(db.customFocusHealthBar == "AnotherFocus.Health", "a path edited during play survives logout")

DoesItDie = { GetRemainingDamage = function() return 0, 0 end, RegisterCallback = function() end }
db = { customHealthBar = "", customFocusHealthBar = "" }
attach(db)
assert(db.customHealthBar == "" and db.customFocusHealthBar == "", "the regular integration keeps priority")

print("PASS: Advanced target and focus paths, custom settings, logout cleanup and regular-addon precedence")
