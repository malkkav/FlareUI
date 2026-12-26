-- Chat > Notifications > Customize Blizzard Toasts: the layer notice, its minimize button and the Battle.net
-- toasts in one Edit Mode box (Modules/Movers.lua), with Modules/Chat.lua handing them over
local ui = dofile("tools/tests/fixtures/settings-ui.lua").new()
local env = ui.env
local edit = { callbacks = {}, frameSelections = {}, rows = {}, move = {}, defaults = {},
    SettingType = { Slider = "slider", Dropdown = "dropdown" } }
function edit:GetActiveLayoutName() return "Modern" end
function edit:AddFrame(holder, onMove, default) self.move[holder], self.defaults[holder] = onMove, default end
function edit:AddFrameSettings(holder, rows)
    if type(rows) == "function" then rows = rows(holder) end
    self.rows[holder] = {}
    for _, row in ipairs(rows) do self.rows[holder][row.name] = row end
end
function edit:RegisterCallback(event, callback) self.callbacks[event] = callback end
env.LibStub = function() return edit end
env.SHARD_TRANSFER_COUNTDOWN_MESSAGE, env.SECONDS = "Changing layer in %d %s", "seconds"

-- (the shared media library)
function edit:IsValid(_, name) return name == "FlareUI Thick" or name == "FlareUI Thin" end
function edit:Fetch(_, name) return "borders/" .. name end
env.canaccessvalue = function(value) return value ~= "secret" end

local left = 45
env.GetEvictionTimeRemaining = function() return left end
env.C_CVar = { GetCVar = function(name) return name == "toastDuration" and "5" or nil end }

local function frame(name, shown)
    local f = env.CreateFrame("Frame", name, env.UIParent)
    f:SetShown(shown or false)
    return f
end
local skin = frame(nil, true)
frame("ChatFrame1", true).FlareUI_Skin = skin
local notice, button = frame("ShardTransferImminentFrame"), frame("ShardTransferImminentMinimizeButton")
local friend, time, speaker = frame("BNToastFrame"), frame("TimeAlertFrame"), frame("Speaker")
local alerts = frame("ChatAlertFrame", true)
alerts.alertFrameSubSystems = { { anchorFrame = friend }, { anchorFrame = time }, { anchorFrame = speaker }, {} }

local chatDb, tweaks, lift, other = { enabled = true, moveToasts = false }, { enabled = false }, 0, nil
local sections = {}
local ns = {
    EditSections = function()
        local all = {}
        return function(key, rows)
            local names = {}
            for _, row in ipairs(rows) do all[#all + 1] = row; names[#names + 1] = row.name end
            sections[#sections + 1] = key .. ": " .. table.concat(names, ", ")
        end, all
    end,
    L = setmetatable({}, { __index = function(_, key) return key end }), modules = {},
    db = { profile = { tweaks = tweaks, chat = chatDb }, global = {} },
    IsGamepadUI = function() return ui.gamepad == true end,
    LayoutHome = function(layouts, key) layouts[key] = layouts[key] or {}; return layouts[key] end,
    EditSection = function(_, rows) return rows end,
    LogError = function(where, err) error(where .. ": " .. tostring(err)) end,
    BORDER_COLOR = env.CreateColor(0.8, 0.6, 0.34, 1),
    BorderEdgeSize = function(file, size) return file:find("Thin") and size / 2 or size end,
    UnitFrames = { Kit = { BuildBorderValues = function()
        return function() return { { value = "None" }, { value = "FlareUI Thick" }, { value = "FlareUI Thin" } } end
    end } },
    Chat = { NoticeLift = function() return lift end, GetOtherChatAddon = function() return other end },
}
ui:load("Shared.lua", ns)
ui:load("Modules/Movers.lua", ns)
local movers = ns.Movers

-- off by default, and Quality of Life has no say in it
assert(not movers.Wants("chatToasts") and not movers:ShouldLoad())
assert(movers.StackToasts() == false and movers.PlaceChatToasts() == false, "off: Chat.lua keeps placing them")
assert(not movers.HoldsToast(friend))
chatDb.moveToasts = true
assert(movers.Wants("chatToasts") and movers:ShouldLoad(), "on with Quality of Life off")
other = "Another"
assert(not movers.Wants("chatToasts"), "another chat addon has the chat")
other, chatDb.enabled = nil, false
assert(not movers.Wants("chatToasts"), "the chat module off")
chatDb.enabled, ui.gamepad = true, true
assert(not movers:ShouldLoad(), "not in the Gamepad UI")
ui.gamepad = false

movers:Init()
local box = env.FlareUI_ChatToasts
assert(box and not env.FlareUI_Toasts and not env.FlareUI_LootRolls, "only this box")
local function at(f, point, to, relative, x, y)
    local p, r, rp, px, py = f:GetPoint()
    assert(p == point and r == to and rp == relative and px == x and py == y,
        ("%s %s %s %s %s"):format(tostring(p), tostring(r and r.GetName and r:GetName()), tostring(rp), tostring(px), tostring(py)))
end
-- no spot of its own: above the chat, past an edit box up there
at(box, "BOTTOMLEFT", skin, "TOPLEFT", 0, 4)
lift = 30
assert(movers.PlaceChatToasts())
at(box, "BOTTOMLEFT", skin, "TOPLEFT", 0, 34)
assert(edit.defaults[box].y == 34, "Default Position knows the height")

local rows = edit.rows[box]
-- what it starts with: no minimize button, FlareUI Thin, a slightly see-through background
assert(rows["Minimize Button"].get() == "off" and rows["Minimize Button"].default == "off")
assert(rows["Border"].get() == "FlareUI Thin" and rows["Border"].default == "FlareUI Thin")
assert(rows["Background"].get() == 75 and rows["Background"].default == 75 and box:GetWidth() == 250)
-- (the rest starts from Blizzard's look)
rows["Minimize Button"].set(nil, "topleft")
rows["Border"].set(nil, "Blizzard Toast")
rows["Background"].set(nil, 100)
assert(tweaks.chatToastButton == "topleft" and tweaks.chatToastBorder == "Blizzard Toast" and tweaks.chatToastBackground == 100)

-- the layer notice keeps the box's spot even while minimized, so its button stays there
at(notice, "BOTTOMLEFT", box, "BOTTOMLEFT", 31, 0)
friend:Show()
at(friend, "BOTTOMLEFT", box, "BOTTOMLEFT", 31, 0)
notice:Show()
at(friend, "BOTTOMLEFT", notice, "TOPLEFT", 0, 4)
time:Show()
at(time, "BOTTOMLEFT", friend, "TOPLEFT", 0, 4)
friend:Hide()
at(time, "BOTTOMLEFT", notice, "TOPLEFT", 0, 4)
friend:Show()
notice:Hide()
at(friend, "BOTTOMLEFT", box, "BOTTOMLEFT", 31, 0)
at(notice, "BOTTOMLEFT", box, "BOTTOMLEFT", 31, 0)
notice:Show()
assert(movers.HoldsToast(friend) and movers.HoldsToast(time) and not movers.HoldsToast(speaker) and not movers.HoldsToast(nil))
assert(speaker:GetNumPoints() == 0 and speaker:GetScale() == 1, "voice chat's speakers stay with the chat")

assert(table.concat(sections, " | ") == "Size: Scale | Look: Border, Background | Behaviour: Growth, Minimize Button")

-- Edit Mode: Growth and Scale
assert(rows["Growth"].get() == "up" and rows["Scale"].get() == 100)
edit.callbacks.enter()
assert(box.preview:IsShown())
at(box.friend, "BOTTOMLEFT", box.notice, "TOPLEFT", 0, 4)
rows["Growth"].set(nil, "down")
assert(tweaks.chatToastGrowth == "down" and rows["Growth"].get() == "down")
at(notice, "TOPLEFT", box, "TOPLEFT", 31, 0)
at(friend, "TOPLEFT", notice, "BOTTOMLEFT", 0, -4)
at(box.friend, "TOPLEFT", box.notice, "BOTTOMLEFT", 0, -4)
rows["Growth"].set(nil, "up")
assert(tweaks.chatToastGrowth == nil)
rows["Scale"].set(nil, 150)
for _, f in ipairs({ notice, button, friend, time }) do assert(f:GetScale() == 1.5) end
assert(box:GetWidth() == 281 * 1.5 and box.preview:GetScale() == 1.5)
rows["Scale"].set(nil, 100)
assert(tweaks.chatToastScale == nil and button:GetScale() == 1 and box:GetWidth() == 281)

-- moved: its own spot, per layout; Default Position hands it back to the chat
edit.move[box](nil, "Modern", "TOPRIGHT", -20.4, -60)
edit.callbacks.layout("Modern")
at(box, "TOPRIGHT", env.UIParent, "TOPRIGHT", -20, -60)
lift = 0
movers.PlaceChatToasts()
at(box, "TOPRIGHT", env.UIParent, "TOPRIGHT", -20, -60)
local home = edit.defaults[box]
edit.move[box](nil, "Modern", home.point, home.x, home.y)
assert(tweaks.moverLayouts.Modern.chatToast.point == nil, "no spot saved")
at(box, "BOTTOMLEFT", skin, "TOPLEFT", 0, 4)
edit.callbacks.exit()
assert(not box.preview:IsShown())

-- the box covers both samples, and the notice's sample is as tall as its text
assert(box:GetHeight() == box.noticeHeight + 4 + 50 and box.notice:GetHeight() == box.noticeHeight)
assert(box.noticeHeight >= 50 and box.noticeHeight >= box.text:GetStringHeight() + 20)

-- Minimize Button: Off first, then the corners; a button on the left keeps its room
do
    local row = rows["Minimize Button"]
    assert(row.values[1].value == "off" and #row.values == 5 and row.get() == "topleft")
    at(button, "TOPRIGHT", notice, "TOPLEFT", -5, 0)
    row.set(nil, "bottomright")
    at(button, "BOTTOMLEFT", notice, "BOTTOMRIGHT", 5, 0)
    at(box.button, "BOTTOMLEFT", box.notice, "BOTTOMRIGHT", 5, 0)
    at(notice, "BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    assert(box:GetWidth() == 281)
    row.set(nil, "bottomleft")
    at(button, "BOTTOMRIGHT", notice, "BOTTOMLEFT", -5, 0)
    at(notice, "BOTTOMLEFT", box, "BOTTOMLEFT", 31, 0)
    row.set(nil, "topright")
    at(button, "TOPLEFT", notice, "TOPRIGHT", 5, 0)

    -- Off: the button goes and a minimized notice comes back, then goes as a toast does (5 s, then the fade)
    left = 300
    button:Show(); notice:Hide(); friend:Show()
    row.set(nil, "off")
    assert(not button:IsShown() and notice:IsShown() and notice:GetAlpha() == 1 and not box.button:IsShown())
    assert(box:GetWidth() == 250)
    button:Show()
    assert(not button:IsShown(), "the game shows it with each change: still off")
    local tick = function(seconds) movers.noticeWatch:RunScript("OnUpdate", seconds) end
    tick(4.9)
    assert(notice:GetAlpha() == 1)
    notice.mouseOver = true
    tick(10)
    assert(notice:GetAlpha() == 1, "the pointer keeps it up")
    notice.mouseOver = false
    tick(0.9)
    assert(notice:GetAlpha() == 1)
    tick(0.85)
    assert(math.abs(notice:GetAlpha() - 0.5) < 0.01, "half faded")
    at(friend, "BOTTOMLEFT", notice, "TOPLEFT", 0, 4)
    tick(1)
    assert(notice:GetAlpha() == 0 and notice:IsShown() and not notice:IsMouseEnabled(), "gone, its countdown still running")
    at(friend, "BOTTOMLEFT", box, "BOTTOMLEFT", 0, 0)
    left = 31
    tick(60)
    assert(notice:GetAlpha() == 0)
    left = 30
    tick(0.1)
    assert(notice:GetAlpha() == 1 and notice:IsMouseEnabled() and not movers.noticeWatch:IsShown(), "back for the last 30 seconds")
    at(friend, "BOTTOMLEFT", notice, "TOPLEFT", 0, 4)
    -- a new change while it is up starts over
    left = 300
    ui:emit("SHARD_TRANSFER_IMMINENT")
    assert(movers.noticeWatch:IsShown())
    tick(7)
    assert(notice:GetAlpha() == 0)
    -- cancelled while faded: the next one starts visible
    notice:Hide()
    tick(0.1)
    assert(notice:GetAlpha() == 1 and not movers.noticeWatch:IsShown())
    notice:Show()
    tick(7)
    assert(notice:GetAlpha() == 0)
    -- a corner again: the notice and the button are back
    row.set(nil, "topleft")
    assert(tweaks.chatToastButton == "topleft" and notice:GetAlpha() == 1 and button:IsShown() and not movers.noticeWatch:IsShown())
end

-- Border and Background: Blizzard's art only goes see-through, another border is a frame of ours on the toast
local function art(f)
    f.Center, f.TopEdge, f.TopLeftCorner = f:CreateTexture(), f:CreateTexture(), f:CreateTexture()
    return f
end
do
    for _, f in ipairs({ notice, friend, box.notice, box.friend }) do art(f) end
    local border, background = rows["Border"], rows["Background"]
    local values = border.values()
    assert(values[1].value == "None" and values[2].text == "Blizzard" and values[2].value == "Blizzard Toast", "None first")
    assert(border.get() == "Blizzard Toast" and background.get() == 100, "as Blizzard's until changed")
    border.set(nil, "FlareUI Thin")
    background.set(nil, 40)
    for _, f in ipairs({ notice, friend, box.notice, box.friend }) do
        assert(f.TopEdge:GetAlpha() == 0 and f.TopLeftCorner:GetAlpha() == 0 and f.Center:GetAlpha() == 0.4)
        local own = f.FlareUI_ToastBorder
        assert(own:IsShown() and own:GetBackdrop().edgeFile == "borders/FlareUI Thin" and own:GetBackdrop().edgeSize == 8)
    end
    local own, fitted = friend.FlareUI_ToastBorder, 0
    own.OnBackdropSizeChanged = function() fitted = fitted + 1 end
    own:RunScript("OnSizeChanged")
    assert(fitted == 1)
    own.GetHeight = function() return "secret" end
    own:RunScript("OnSizeChanged")
    assert(fitted == 1, "a size the game hides is left alone")
    border.set(nil, "Gone With Its Addon")
    assert(own:GetBackdrop().edgeFile == "borders/FlareUI Thick")
    border.set(nil, "None")
    assert(not own:IsShown() and friend.TopEdge:GetAlpha() == 0 and friend.Center:GetAlpha() == 0.4)
    tweaks.chatToastBorder = "FlareUI Thick"
end

-- a toast the game makes later joins by itself
local prompt = art(frame("VoiceChatPromptActivateChannel", true))
table.insert(alerts.alertFrameSubSystems, prompt and { anchorFrame = prompt })
movers.StackToasts()
at(prompt, "BOTTOMLEFT", time, "TOPLEFT", 0, 4)
assert(prompt.FlareUI_ToastBorder:IsShown() and prompt.Center:GetAlpha() == 0.4, "and takes the look")
rows["Border"].set(nil, "Blizzard Toast")
rows["Background"].set(nil, 100)
assert(not prompt.FlareUI_ToastBorder:IsShown() and prompt.TopEdge:GetAlpha() == 1 and prompt.Center:GetAlpha() == 1, "Blizzard's again")
rows["Border"].set(nil, rows["Border"].default)
rows["Background"].set(nil, 75)
assert(tweaks.chatToastBorder == nil and tweaks.chatToastBackground == nil, "the defaults aren't saved")
print("PASS: Customize Blizzard Toasts: one box for the layer notice and Battle.net toasts, Scale, Growth, Default Position, Minimize Button and the notice that fades")
