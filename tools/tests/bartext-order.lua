-- Bar Text: numbers in a slot show in the order they were ticked; older saves keep the old order.
local ns = { L = setmetatable({}, { __index = function(_, k) return k end }), ShortNumber = function(n) return tostring(n) end }
_G.canaccessvalue = function() return true end
_G.unpack = _G.unpack or table.unpack
assert(loadfile("Modules/BarText.lua"))("FlareUI", ns)
local BT = ns.BarText

local function text(set)
    local fs = { SetAlpha = function() end, SetText = function(self, t) self.t = t end,
                 SetFormattedText = function(self, fmt, ...) self.t = string.format(fmt, ...) end }
    BT.Fill(fs, set, { cur = 1800, max = 2000, percent = 90, lost = 200 })
    return fs.t
end
local function tick(udb, ...)
    for _, v in ipairs({ ... }) do BT.Toggle(udb, "health", "right", "plain", v, false, nil, nil, "player") end
    return BT.Slots(udb, "health", "plain", nil, nil, "player").right
end

-- Percent then Value
local a = {}
tick(a, "value")                          -- default right = { value }: untick it first
assert(text(tick(a, "percent", "value")) == "90% / 1800", text(tick(a)))
-- Value then Percent
local b = {}
tick(b, "value")
assert(text(tick(b, "value", "percent")) == "1800 / 90%")
-- untick the first: the rest moves up, a new tick goes last
assert(text(tick(b, "value")) == "90%")
assert(text(tick(b, "max", "value")) == "90% / 2000 / 1800")
assert(BT.Place(BT.Slots(b, "health", "plain").right, "value") == 3)
-- older saves (true) keep the fixed order; an old "Value | Percent" choice converts as Value first
assert(text({ percent = true, value = true }) == "90% / 1800")
local old = { healthText = "valuepct" }
assert(text(BT.Slots(old, "health", "plain").right) == "1800 / 90%")
-- the closed box follows the same order
assert(BT.Summary(BT.Slots(b, "health", "plain")):find("% / Max / Value", 1, true))
-- Last Name (11-24): a name of its own, as First Name and Full Name
local n = {}
tick(n, "value", "lastname")
assert(BT.NameOf(BT.Slots(n, "health", "plain").right) == "lastname" and BT.FullOf("lastname") == "lastname")
assert(not tick(n, "firstname").lastname and BT.NameOf(tick(n, "fullname")) == "fullname")
local one = {}
BT.Toggle(one, "health", "left", "plain", "lastname")
local left = BT.Slots(one, "health", "plain").left
assert(left.lastname and not left.fullname and not left.firstname, "one name at a time")
BT.Toggle(one, "health", "left", "plain", "percent")
left = BT.Slots(one, "health", "plain").left
assert(left.percent and not left.lastname, "a number clears it")
assert(BT.FullOf("fullname") == true and BT.FullOf("firstname") == false and BT.FullOf(nil) == false)
assert(BT.SampleName("Elysande", "Brightvale", "lastname") == "Brightvale" and BT.SampleName("Wolf", "", "lastname") == "Wolf")
assert(BT.SampleName("Elysande", "Brightvale", true) == "Elysande Brightvale" and BT.SampleName("Elysande", "Brightvale", false) == "Elysande")
-- the plate and the tiles offer no name in their slots
assert(not BT.Slots({ barText = { health = { left = { lastname = 1 } } } }, "health", "plate").left.lastname)
-- Name Above Frames
local NA = ns.NameAbove
assert(select(2, NA.Get({ nameAbove = "left:lastname" })) == "lastname" and NA.Get({ nameAbove = "left:nickname" }) == nil)
local above = { NameAboveText = { SetText = function(self, t) self.t = t end } }
NA.SetSample(above, { nameAbove = "right:lastname" }, "Elysande", "Brightvale")
assert(above.NameAboveText.t == "Brightvale")
-- ... with the sample's level
ns.HIGH_LEVEL_SKULL = "SKULL"
NA.SetSample(above, { nameAbove = "right:firstname" }, "Elysande", "Brightvale", 42)
assert(above.NameAboveText.t == "|cffffd10042|r Elysande")
NA.SetSample(above, { nameAbove = "right:firstname" }, "Onyxia", nil, -1)
assert(above.NameAboveText.t == "SKULL Onyxia")
NA.SetSample(above, { nameAbove = "right:firstname" }, "Onyxia", nil, -1, { highSkull = { shown = false } })
assert(above.NameAboveText.t == "|cffff1a1a??|r Onyxia", "High Level Skull off: ??")
-- (11-24) a live name that is hidden is handed to the text unread, never tested
do
    local secret = setmetatable({}, { __eq = function() error("compared") end })
    local exists, access, display = _G.UnitExists, _G.canaccessvalue, ns.UnitDisplayName
    _G.UnitExists = function(unit) return unit == "target" end
    _G.canaccessvalue = function(v) return not rawequal(v, secret) end
    ns.UnitDisplayName = function() return secret end
    NA.SetName(above, { nameAbove = "left:firstname" }, "target")
    assert(rawequal(above.NameAboveText.t, secret))
    NA.SetName(above, { nameAbove = "left:firstname" }, "focus")
    assert(above.NameAboveText.t == "", "nobody there")
    ns.UnitDisplayName = function() return nil end
    NA.SetName(above, { nameAbove = "left:firstname" }, "target")
    assert(above.NameAboveText.t == "")
    _G.UnitExists, _G.canaccessvalue, ns.UnitDisplayName = exists, access, display
end
-- Show Name (the raid tiles): Off and which name
_G.LibStub = function() return { SettingType = { Dropdown = 1 } } end
local frame, changes, first = { showName = false }, 0, false
local row = BT.ShowNameSetting({ db = function() return frame end, changed = function() changes = changes + 1 end, first = function() return first end })
assert(row.get() == "off" and row.values[1].value == "off", "the old switch's off stays Off, first in the list")
row.set(nil, "lastname")
assert(frame.showName == true and frame.nameShown == "lastname" and row.get() == "lastname" and changes == 1)
row.set(nil, "off")
assert(frame.showName == false and frame.nameShown == "lastname", "the pick is kept while off")
row.set(nil, "fullname", true)
assert(frame.showName == true and frame.nameShown == nil and row.get() == "fullname")
first = true
assert(row.get() == "firstname", "a setup that had Full Player Names off starts as First Name")
ns.db = { profile = { unitframes = { fullNames = false } } }
assert(BT.OldFirstOnly())
ns.db.profile.unitframes.fullNames = nil
assert(not BT.OldFirstOnly())
-- the unit's own name (Core.lua)
do
    local units = { player = { "Juniper", "Vale" }, wolf = { "Wolf" }, hidden = { "Secret", "Hush" } }
    local ui, ns = dofile("tools/tests/fixtures/core.lua")()
    ui.env.UnitName = function(u) return units[u][1], units[u][2] end
    ui.env.canaccessvalue = function(v) return v ~= "Hush" end
    assert(ns.UnitDisplayName("player", nil, "lastname") == "Vale" and ns.UnitDisplayName("player", nil, true) == "Juniper Vale")
    assert(ns.UnitDisplayName("player", nil, false) == "Juniper" and ns.UnitDisplayName("player", "targetof", "lastname") == "Juniper")
    assert(ns.UnitDisplayName("wolf", nil, "lastname") == "Wolf", "no surname: the name")
    assert(ns.UnitDisplayName("hidden", nil, "lastname") == "Secret", "a hidden surname: the name")
end
-- (11-26, Sharkounet) on a mirrored frame the menu's Left is the screen's left: the stored Right
do
    _G.LibStub = function() return { SettingType = { Dropdown = "dropdown" } } end
    local udb, mirrored = {}, true
    local setting = BT.Setting({ name = "Health Text", bar = "health", unit = "target", db = function() return udb end,
        style = function() return "plain" end, mirrored = function() return mirrored end })
    local menus = {}
    local function Menu()
        local m = { boxes = {} }
        function m:CreateCheckbox(label, isOn, toggle) self.boxes[label] = { isOn = isOn, toggle = toggle } return {} end
        return m
    end
    local root = { CreateButton = function(_, label) local m = Menu(); menus[#menus + 1] = { label = label, menu = m } return m end }
    setting.generator({}, root)
    assert(menus[1].label == "Left" and menus[3].label == "Right")
    menus[1].menu.boxes["Health Max"].toggle()
    local stored = BT.Slots(udb, "health", "plain", nil, nil, "target")
    assert(stored.right.max and not stored.left.max, "the screen's left is the stored right on a mirrored frame")
    assert(menus[1].menu.boxes["Health Max"].isOn())
    mirrored = false
    menus = {}
    setting.generator({}, root)
    assert(not menus[1].menu.boxes["Health Max"].isOn(), "not mirrored: Left is the stored left")
    _G.LibStub = nil
end
-- Two-Line Text (#262): both lines only on a bar tall enough for them, and only with numbers to put under
do
    local function font(size) return { GetFont = function() return "font", size end } end
    local function bar(h) return { GetHeight = function() return h end } end
    local name = font(12)
    local slots = { left = { fullname = 1 }, middle = {}, right = { value = 1 } }
    local texts = { left = font(12), middle = font(12), right = font(10) }
    local nameY, numberY = BT.TwoLines(true, bar(30), name, slots, texts, "left")
    assert(nameY == (10 + 1) / 2 and numberY == -(12 + 1) / 2, "the two lines, centred together")
    assert(BT.TwoLines(true, bar(24), name, slots, texts, "left") == nil, "too short: one line")
    assert(BT.TwoLines(false, bar(30), name, slots, texts, "left") == nil, "off: one line")
    assert(BT.TwoLines(true, bar(30), name, slots, texts, nil) == nil, "no name in the bar: one line")
    local nameOnly = { left = { fullname = 1 }, middle = {}, right = {} }
    assert(BT.TwoLines(true, bar(30), name, nameOnly, texts, "left") == nil, "no numbers: one line")
end
-- (#284) with Two-Line Text on, a name shares its slot with numbers; off, a name still stands alone
do
    local udb = { twoLineText = true, barText = { health = { left = {}, middle = {}, right = {} } } }
    BT.Toggle(udb, "health", "middle", "plain", "percent")
    BT.Toggle(udb, "health", "middle", "plain", "fullname")
    local mid = BT.Slots(udb, "health", "plain").middle
    assert(mid.fullname and mid.percent, "a name joins the numbers")
    assert(BT.Ordered(mid)[1] == "fullname", "the name lists first: it is the top line")
    BT.Toggle(udb, "health", "middle", "plain", "value")
    mid = BT.Slots(udb, "health", "plain").middle
    assert(mid.fullname and mid.percent and mid.value, "a number keeps the name")
    BT.Toggle(udb, "health", "middle", "plain", "lastname")
    mid = BT.Slots(udb, "health", "plain").middle
    assert(mid.lastname and not mid.fullname and mid.percent, "one name at a time, the numbers stay")
    BT.Toggle(udb, "health", "middle", "plain", "lastname")
    mid = BT.Slots(udb, "health", "plain").middle
    assert(not mid.lastname and mid.percent and mid.value, "unticking the name leaves the numbers")
    assert(text(mid) == "90% / 1800")
    -- the numbers line comes from the name's own slot when it holds the numbers
    local function font(size) return { GetFont = function() return "font", size end } end
    local slots = { left = {}, middle = { fullname = 1, percent = 2 }, right = {} }
    local nameY = BT.TwoLines(true, { GetHeight = function() return 30 end }, font(12), slots,
        { left = font(12), middle = font(12), right = font(12) }, "middle")
    assert(nameY, "a shared slot puts its numbers under the name")
    udb.twoLineText = nil
    BT.Toggle(udb, "health", "middle", "plain", "fullname")
    mid = BT.Slots(udb, "health", "plain").middle
    assert(mid.fullname and not mid.percent, "off: a name stands alone again")
end
-- (#284) on one line a shared slot's numbers move off the name: to a free slot, the other side first,
-- else onto the other side's numbers
do
    local s1 = { left = { fullname = 1, percent = 2 }, middle = {}, right = {} }
    BT.Unshare(s1, "left")
    assert(s1.left.fullname and not s1.left.percent and s1.right.percent, "to the free side across")
    local s2 = { left = {}, middle = { fullname = 1, value = 2 }, right = { max = 1 } }
    BT.Unshare(s2, "middle")
    assert(s2.left.value and not s2.middle.value and not s2.right.value, "to the free side")
    local s3 = { left = { fullname = 1, value = 2 }, middle = { lost = 1 }, right = { max = 1 } }
    BT.Unshare(s3, "left")
    assert(text(s3.right) == "2000 / 1800" and not s3.left.value, "no free slot: after the other side's numbers")
    local s4 = { left = { fullname = 1 }, middle = {}, right = { value = 1 } }
    BT.Unshare(s4, "left")
    assert(text(s4.right) == "1800" and next(s4.middle) == nil, "a name alone: nothing moves")
    BT.Unshare(s4, nil)
end
print("bartext-order: ok")
