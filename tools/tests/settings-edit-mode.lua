-- Settings links its own frames to Edit Mode and keeps binding changes outside combat.
local setup = dofile("tools/tests/fixtures/settings-addon.lua")
local edit = { SettingType = { Divider = "divider", Expander = "expander" }, callbacks = {}, buttons = {} }
local function configure(ui) ui.editMode = edit end
local ui, ns = setup(configure)
local E, S = ui.env, ns.Settings
local frame = E.CreateFrame("Frame", "UnitFrame", E.UIParent)
local manager = E.CreateFrame("Frame", "EditModeManagerFrame", E.UIParent)
manager:Hide()
local canEnter = true
function manager:CanEnterEditMode() return canEnter end
E.ShowUIPanel = function(panel) panel:Show() end
E.HideUIPanel = function(panel) panel:Hide() end
local opened = {}
local panelShown, refreshes = true, 0
ns.SettingsPanel = {
    IsShown = function() return panelShown end,
    Hide = function() panelShown = false end,
    Open = function(_, key) opened[#opened + 1] = key; panelShown = true end,
    Refresh = function() refreshes = refreshes + 1 end,
}
function edit:GetFrameSettings(which)
    assert(which == frame)
    return {
        { name = "Fade Speed", hidden = function(layout) return layout == "Fading Off" end },
        { name = "Layout Balance", search = "Relative Offset" },
        { kind = "divider", name = "Skip Divider" },
    }
end
function edit:GetActiveLayoutName() return self.layout end
function edit:GetFrameName(which) return which:GetName() end
function edit:SelectFrame(which)
    assert(which == frame)
    manager:Show()
    return true
end
function edit:AddFrameSettingsButton(which, option) self.buttons[which] = option end
function edit:RegisterCallback(key, f) self.callbacks[key] = f end
edit.systemSettings = { [1] = { { name = "Size Method" }, { name = "|cffff0000Hidden Note|r" } } }
edit.subSystemSettings = { [2] = { [1] = { { search = "Fade Direction" }, { kind = "expander", name = "Skip Expander" } } } }

S:Module{ key = "sample", group = "combat", editFrames = { function() return frame end }, editSystems = function()
    return { { system = 1, name = "Action Bar" }, { system = 2, index = 1, name = "Secondary Bar" } }
end }
ns.Copy.rows["sample.fade"] = { label = "Fade Speed", desc = "Rate at which the frame fades.", tip = "The slider is adjustable." }
ns.Copy.rows["sample.iconScale"] = { label = "Icon Scale", desc = "Grows the buttons.", tags = { "button size" } }
S:Row{ key = "sample.edit", kind = "frame", frame = function() return frame end }
ns.db.global = {}
local rows = S.modules.sample:EditModeRows()
assert(#rows == 4, "Edit Mode search deduplicates frames and omits structural labels")
assert(rows[1]:Label() == "Fade Speed" and rows[1]:Description() == "Rate at which the frame fades." and rows[1]:Tip() == "The slider is adjustable.")
assert(rows[2]:Label() == "Relative Offset" and rows[3].frame == nil and rows[4].frameName == "Secondary Bar")
assert(rows[1]:Get() == nil and not rows[1]:IsDisabled())
local result = S:Search("fade direction")
assert(#result == 1 and result[1] == rows[4], "system settings participate in the ordinary settings search")
edit.layout = "Fading Off"
assert(rows[1]:IsHidden() and #S:Search("fade speed") == 0)
ui:emit("PLAYER_LOGIN")
assert(not edit.buttons[frame], "the player login defers linking until frames exist")
ui:flushTimers()
local back = assert(edit.buttons[frame])
assert(back.text ~= "" and not S:LinkEditMode())

assert(S:EditFrame(frame, "sample") and manager:IsShown() and not panelShown)
edit.callbacks.enter()
assert(S.modules.sample:EditModeRows() ~= rows, "entering Edit Mode invalidates the search cache")
edit.callbacks.exit()
assert(#opened == 0)
ui:flushTimers()
assert(opened[1] == "sample" and panelShown, "leaving Edit Mode reopens the originating page")
-- with Edit Mode changes not saved yet it says so and closes nothing
local unsaved, notices = true, {}
manager.HasActiveChanges = function() return unsaved end
local errorsFrame = E.UIErrorsFrame
E.UIErrorsFrame = { AddMessage = function(_, text) notices[#notices + 1] = text end }
back.click()
assert(manager:IsShown() and #opened == 1 and notices[1]:find("Save or revert", 1, true))
unsaved, E.UIErrorsFrame = false, errorsFrame
back.click()
assert(not manager:IsShown() and opened[2] == "sample" and #notices == 1)
canEnter = false
assert(not S:OpenEditMode("sample"))
canEnter = true
assert(S:OpenEditMode("sample") and manager:IsShown() and not panelShown)
ui.gamepad = true
assert(not S:CanEditFrames() and not S:EditFrame(frame, "sample"))
ui.gamepad = false
ui.combat = true
edit.callbacks.exit()
ui:flushTimers()
assert(#opened == 2 and not S:CanEditFrames(), "combat blocks protected Edit Mode operations")

local set = { A = "TARGET", B = "TARGET", C = "OTHER" }
E.GetBindingKey = function(action)
    local keys = {}
    for key, value in pairs(set) do if value == action then keys[#keys + 1] = key end end
    table.sort(keys)
    return unpack(keys)
end
E.GetBindingAction = function(key) return set[key] or "" end
E.GetBindingName = function(action) return action == "OTHER" and "Existing Action" or action end
E.GetBindingText = function(key) return "[" .. key .. "]" end
E.SetBinding = function(key, action) set[key] = action end
E.GetCurrentBindingSet = function() return 2 end
local saved = 0
E.SaveBindings = function(which) assert(which == 2); saved = saved + 1 end
E.print = function() end
local binding = S:BindingAccessors("TARGET")
assert(binding.get() == "A")
binding.set("D")
assert(set.A == "TARGET" and not set.D and saved == 0)
ui.combat = false
binding.set("C")
local conflict = ui.dialogs[#ui.dialogs]
assert(conflict.key == "FLAREUI_KEY_TAKEN" and conflict.message:find("[C]", 1, true) and conflict.message:find("Existing Action", 1, true))
assert(set.C == "OTHER" and saved == 0, "a conflicting binding waits for consent")
ns.Dialogs[conflict.key].OnAccept(conflict.data)
assert(not set.A and not set.B and set.C == "TARGET" and saved == 1 and refreshes == 1)
binding.set("")
assert(binding.get() == "" and saved == 2, "clearing a binding removes the selected key and saves it")

-- rows folded away in a closed dialog section are still found; the result opens their section
do
    local openedSection
    local folded = { name = "Icon Scale", hidden = function() return true end, inSection = "Look", ownHidden = nil,
        openSection = function() openedSection = "Look" end }
    local notHere = { name = "Hidden Rule", hidden = function() return true end, inSection = "Look", ownHidden = true }
    local ownText = { name = "Fade Speed", desc = "This frame's own text.", inSection = "Fading" }
    local getSettings = edit.GetFrameSettings
    function edit:GetFrameSettings() return { folded, notHere, ownText } end
    S.modules.sample.editRows = nil
    local list = S.modules.sample:EditModeRows()
    assert(not list[1]:IsHidden(), "a closed section does not hide a row from search")
    assert(list[2]:IsHidden(), "the row's own rule still hides it")
    assert(list[3]:Description() == "This frame's own text.", "the dialog's own text comes before a copy entry found by label")
    local found = S:Search("button size")
    assert(#found >= 1 and found[1] == list[1], "the copy entry's search words reach the Edit Mode row")
    edit.GetFrameSettings = getSettings
    S.modules.sample.editRows = nil
    assert(openedSection == nil)
end

-- the shared Fading rows on a module with no copy entry of its own: the action bars' Visibility and Fade
-- Group entries give them their tip and search words; a module's own entry still wins
do
    ns.Copy.rows["ab.bar.show"] = { label = "Visibility", desc = "When it shows.", tip = "Tick Out of Combat.", tags = { "hide in combat" } }
    ns.Copy.rows["ab.bar.group"] = { label = "Fade Group", desc = "Frames fade together." }
    local getSettings = edit.GetFrameSettings
    function edit:GetFrameSettings() return { { name = "Visibility" }, { name = "Fade Group" }, { name = "Show Speed" } } end
    S.modules.sample.editRows = nil
    local list = S.modules.sample:EditModeRows()
    assert(list[1].copyKey == "ab.bar.show" and list[1]:Tip() == "Tick Out of Combat." and list[1]:Description() == "When it shows.")
    assert(list[2].copyKey == "ab.bar.group" and list[3].copyKey == nil)
    local found = S:Search("hide in combat")
    assert(#found >= 1 and found[1] == list[1], "the shared search words reach every frame's Visibility")
    -- (the label map is made once per module: a fresh module reads the new entry)
    S:Module{ key = "sample2", group = "combat", editFrames = { function() return frame end } }
    ns.Copy.rows["sample2.show"] = { label = "Visibility", desc = "Sample two's own." }
    assert(S.modules.sample2:EditModeRows()[1].copyKey == "sample2.show", "a module's own entry wins")
    edit.GetFrameSettings = getSettings
    S.modules.sample.editRows, S.modules.sample2.editRows = nil, nil
    ns.Copy.rows["ab.bar.show"], ns.Copy.rows["ab.bar.group"], ns.Copy.rows["sample2.show"] = nil, nil, nil
end

-- the unit frames' real copy: "class icon" finds Portrait, and the aura timer's size words find
-- Aura Timer and the Fonts tab's Aura Timers (players couldn't find either)
do
    assert(ns.Copy.rows["uf.*.portrait"] and ns.Copy.rows["uf.auraTimer"].tip:find("Fonts tab", 1, true))
    local getSettings = edit.GetFrameSettings
    function edit:GetFrameSettings() return { { name = "Portrait" } } end
    S:Module{ key = "uf", group = "combat", editFrames = { function() return frame end } }
    local list = S.modules.uf:EditModeRows()
    assert(list[1].copyKey == "uf.*.portrait" and list[1]:Description():find("Class Icon", 1, true))
    local found = S:Search("class icon")
    local hit = false
    for _, r in ipairs(found) do if r == list[1] then hit = true end end
    assert(hit, "class icon finds each frame's Portrait")
    local tags = table.concat(ns.Copy.rows["uf.font.auras"].tags, ",") .. "," .. table.concat(ns.Copy.rows["uf.auraTimer"].tags, ",")
    assert(tags:find("timer size", 1, true) and table.concat(ns.Copy.rows["uf.font.auraCount"].tags, ","):find("stack size", 1, true))
    edit.GetFrameSettings = getSettings
end

-- (kylie 12-18) FlareUI's buttons never open or close Edit Mode from FlareUI's code (the stance bar's Edit Mode
-- flag stayed FlareUI's, and shapeshifts in a fight were blocked): a secure box runs Blizzard's own /editmode
do
    ui.combat = false
    manager:Hide()
    panelShown = true
    local fromCode = 0
    E.ShowUIPanel = function(panel) fromCode = fromCode + 1; panel:Show() end
    E.HideUIPanel = function(panel) fromCode = fromCode + 1; panel:Hide() end
    local clicks = 0
    local button = E.CreateFrame("Button", nil, E.UIParent)
    button:SetSize(80, 22)
    button:SetPoint("CENTER")
    button:SetScript("OnClick", function() clicks = clicks + 1; S:OpenEditMode("sample") end)
    S.EditBox.Cover(button, function() return "open" end)
    button:RunScript("OnEnter")
    local box = assert(S.EditBox.box)
    assert(box:IsShown() and box.owner == button, "the box over the button")
    box:RunScript("PreClick", "LeftButton")
    assert(box:GetAttribute("type") == "macro" and box:GetAttribute("macrotext") == "/editmode", "Blizzard's /editmode")
    manager:Show()   -- (the secure click: Blizzard's /editmode)
    box:RunScript("PostClick", "LeftButton")
    assert(clicks == 1 and manager:IsShown() and not panelShown and fromCode == 0,
        "the button's own click follows; Edit Mode never shown from FlareUI's code")
    -- Blizzard refused: the button's click waits
    manager:Hide()
    box:RunScript("PreClick", "LeftButton")
    box:RunScript("PostClick", "LeftButton")
    assert(clicks == 1 and fromCode == 0)
    -- the dialogs' back link clicks Blizzard's own close button
    manager.CloseButton = E.CreateFrame("Button", nil, manager)
    manager:Show()
    local link = E.CreateFrame("Button", nil, E.UIParent)
    link:SetSize(200, 22)
    link:SetPoint("CENTER")
    link.onClickHandler = back.click
    link:SetScript("OnClick", function(self) self.onClickHandler() end)
    back.onSetup(link)
    link:RunScript("OnEnter")
    assert(box.owner == link)
    box:RunScript("PreClick", "LeftButton")
    assert(box:GetAttribute("type") == "click" and box:GetAttribute("clickbutton") == manager.CloseButton)
    manager:Hide()   -- (Blizzard's close button)
    local before = #opened
    box:RunScript("PostClick", "LeftButton")
    assert(#opened == before + 1 and fromCode == 0, "FlareUI's settings open after Blizzard closed it")
    -- a pooled button given another click: its own click only
    link.onClickHandler = function() end
    manager:Show()
    box:RunScript("PreClick", "LeftButton")
    assert(box:GetAttribute("type") == nil)
    link:Hide()
    assert(not box:IsShown() and box.owner == nil, "the box leaves with its button")
end
print("PASS: settings Edit Mode search, return links and binding conflicts")
