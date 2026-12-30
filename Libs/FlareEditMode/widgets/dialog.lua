local _, ns = ...
local lib
if ns.FlareEditMode then
	lib = ns.FlareEditMode
else
	local MINOR, prevMinor = 15
	lib, prevMinor = LibStub('FlareEditMode')
	if prevMinor > MINOR then
		return
	end
end

local CENTER = {
	point = 'CENTER',
	x = 0,
	y = 0,
}

local internal = lib.internal

-- replica of EditModeSystemSettingsDialog
local dialogMixin = {}
-- FlareUI: the settings list scrolls once it grows past this height. Unset (the default): the whole dialog takes up to about 65% of the screen's height, the list never under 420.
function lib:SetDialogMaxHeight(height)
	lib.dialogMaxHeight = height
end
function internal.DialogMaxHeight()
	if lib.dialogMaxHeight then return lib.dialogMaxHeight end
	local screen = UIParent:GetHeight() or 768
	return math.max(420, math.floor(screen * 0.65) - 150)
end

-- FlareUI: one section open at a time. Before the widgets are set up, the sections
-- (Expander rows) are put in order: a box with one section shows it open, as a plain title; otherwise
-- the first section starts open until the player opens or closes one in that box, which is then
-- remembered for the session (the open state itself lives in the settings, Core.lua EditSections).
internal.sectionsTouched = internal.sectionsTouched or {}
local function IsHiddenData(data, layout)
	if type(data.hidden) == 'function' then return data.hidden(layout) and true or false end
	return data.hidden and true or false
end
function internal.PlanSections(settings, memoryKey)
	local layout = lib:GetActiveLayoutName()
	-- (a static Expander is a note line, like "Bar Visible above also hides this bar": not a section)
	local first
	local visible = {}
	for _, data in next, settings do
		if data.kind == lib.SettingType.Expander and not IsHiddenData(data, layout) then
			first = first or data
			if not data.static then visible[#visible + 1] = data end
		end
	end
	local plan = { first = first, single = #visible == 1 and visible[1] or nil }
	if plan.single then
		plan.single.set(layout, true, false)
	elseif #visible > 1 then
		local touched = memoryKey ~= nil and internal.sectionsTouched[memoryKey]
		local seen = false
		for i, data in ipairs(visible) do
			local open
			if touched then
				open = data.get(layout) and not seen
			else
				open = i == 1
			end
			if open then seen = true end
			if (not not data.get(layout)) ~= open then data.set(layout, open, false) end
		end
	end
	return plan
end
function internal.MarkSection(widget, data, plan)
	if data.kind ~= lib.SettingType.Expander then return end
	widget.single = plan.single == data or nil
	widget.first = plan.first == data or nil
end
-- a section title clicked in a box (dialog or extension): opening it closes the others
function internal.SectionClicked(box, clicked, expanded, memoryKey)
	if memoryKey ~= nil then internal.sectionsTouched[memoryKey] = true end
	if not expanded then return end
	local layout = lib:GetActiveLayoutName()
	for _, widget in next, box.Settings.widgets do
		if widget ~= clicked and widget.setting and widget.setting.kind == lib.SettingType.Expander
			and not widget.setting.static and widget.setting.get(layout) then
			widget.setting.set(layout, false, false)
		end
	end
end

-- FlareUI: the label column of FlareUI's own dialogs is 120 px (100 in Blizzard's),
-- so labels like "Absorb Texture" or "Group Spacing" stay on one line. The box under Blizzard's own
-- dialog (the extension) keeps 100, to stay as wide as the dialog above it.
internal.LABEL_WIDTH, internal.LABEL_WIDTH_BLIZZARD = 120, 100
function internal.LabelWidth(widget)
	return internal:GetDialogOf(widget) == internal.dialog and internal.LABEL_WIDTH or internal.LABEL_WIDTH_BLIZZARD
end

function dialogMixin:SectionClicked(widget, expanded)
	internal.SectionClicked(self, widget, expanded, self.selection and self.selection.parent)
end

-- FlareUI: switches in two columns. Switches that follow one another (hidden rows
-- skipped; a shown row of any other kind, a section title included, ends the run) are paired: the
-- second leaves the list's layout and sits beside the first, each half wide, a long label on two
-- lines. Worked out again at every layout, so a row that hides or shows never leaves a gap. An odd
-- one out keeps its full row.
internal.PAIR = { column = 165, label = 124, labelFull = 300 }
local function Unpair(widget)
	if not widget.flarePaired then return end
	widget.flarePaired = nil
	widget.ignoreInLayout = nil
	widget.Label:SetWidth(internal.PAIR.labelFull)
	widget.Label:SetMaxLines(0)
	if widget.MarkDirty then widget:MarkDirty() end
end
internal.UnpairCheckbox = Unpair
local function Half(widget)
	widget.flarePaired = true
	widget.Label:SetWidth(internal.PAIR.label)
	widget.Label:SetWordWrap(true)
	widget.Label:SetMaxLines(2)
	if widget.MarkDirty then widget:MarkDirty() end
end
function internal.PairCheckboxes(settings)
	-- (each widget once: a rebuild that runs while another is filling the list can hand the same
	-- pooled widget out twice, and pairing a switch with itself anchors it to itself: an error)
	local list, seen = {}, {}
	for _, widget in ipairs(settings.widgets or {}) do
		if not seen[widget] then seen[widget] = true list[#list + 1] = widget end
	end
	table.sort(list, function(a, b) return (a.layoutIndex or 0) < (b.layoutIndex or 0) end)
	for _, widget in ipairs(list) do
		-- every row lets go of its anchor first: a second of a pair keeps one on its old partner, and a row the last
		-- layout placed keeps one on the row above it. When the order or the shown rows change, pairing can anchor a
		-- row to one placed under it: a loop, an error (as when Bar Frame Art is turned on). The layout right after places
		-- every row that isn't paired again.
		widget:ClearAllPoints()
		if widget.setting and widget.setting.kind == lib.SettingType.Checkbox then Unpair(widget) end
		if widget.SetHalf then
			widget.ignoreInLayout = nil
			widget:SetHalf(false)
		end
	end
	-- FlareUI: sliders marked half (setting.half: Buff Size | Debuff Size, Width | Height) pair the
	-- same way, two that follow one another; an odd one out keeps its full row
	local firstSlider
	for _, widget in ipairs(list) do
		if widget:IsShown() then
			if widget.SetHalf and widget.setting and widget.setting.half then
				if firstSlider and firstSlider ~= widget then
					firstSlider:SetHalf(true)
					widget:SetHalf(true)
					widget.ignoreInLayout = true
					widget:ClearAllPoints()
					widget:SetPoint('TOPLEFT', firstSlider, 'TOPLEFT', internal.SLIDER_HALF.width + 8, 0)
					firstSlider = nil
				else
					firstSlider = widget
				end
			else
				firstSlider = nil
			end
		end
	end
	local first
	for _, widget in ipairs(list) do
		if widget:IsShown() then
			if widget.setting and widget.setting.kind == lib.SettingType.Checkbox then
				if first and first ~= widget then
					Half(first)
					Half(widget)
					widget.ignoreInLayout = true
					widget:ClearAllPoints()
					widget:SetPoint('TOPLEFT', first, 'TOPLEFT', internal.PAIR.column, 0)
					first = nil
				else
					first = widget
				end
			else
				first = nil
			end
		end
	end
end

function dialogMixin:UpdateScroll(resetScroll, offset)
	self.flareMeasuring = true
	self:MeasureScroll(resetScroll, offset)
	self.flareMeasuring = nil
end

function dialogMixin:MeasureScroll(resetScroll, offset)
	local settings = self.Settings
	local width, height
	if self == internal.dialog then internal.PairCheckboxes(settings) end
	if #(settings.widgets or {}) == 0 then
		-- no settings: an empty list as wide as the buttons under it
		settings:SetSize(330, 1)
		width, height = 330, 1
	else
		settings:Layout()
		width, height = settings:GetSize()
	end
	local maxHeight = internal.DialogMaxHeight()
	local scrolling = height > maxHeight
	-- leave room for the scroll bar inside the dialog's border when it is needed
	self.Scroll:SetSize(width + (scrolling and 22 or 0), scrolling and maxHeight or height)
	if resetScroll or not scrolling then
		self.Scroll:SetVerticalScroll(0)
	else
		-- keep the user's place, clamped in case the list just got shorter
		local range = math.max(0, height - maxHeight)
		self.Scroll:SetVerticalScroll(math.min(offset or self.Scroll:GetVerticalScroll(), range))
	end
	if self.Scroll.ScrollBar then
		self.Scroll.ScrollBar:SetShown(scrolling)
	end
end

function dialogMixin:Update(selection)
	-- FlareUI: the same frame's dialog rebuilt (a setting that changes the list, a nudge) keeps its
	-- scroll position; another frame's starts at the top
	local sameFrame = self.selection == selection and self:IsShown()
	-- read before the rebuild: releasing the widgets empties the list, and the scroll frame drops to
	-- the top on its own before the new list is measured
	local offset = sameFrame and self.Scroll:GetVerticalScroll() or nil
	self.selection = selection
	-- FlareUI: the frame as it was before this Edit Mode session changed it (Revert Changes)
	if self == internal.dialog then internal.Remember(selection.parent) end

	self.Title:SetText(selection.system:GetSystemName())
	self:UpdateSettings()
	self:UpdateButtons()

	-- show and update layout
	self:Show()
	self:UpdateScroll(not sameFrame, offset)
	self:Layout()
	-- and once more next frame, when the scroll frame has taken the new list's height
	if offset and offset > 0 then
		C_Timer.After(0, function()
			if self.selection == selection and self:IsShown() then self:UpdateScroll(false, offset) end
		end)
	end
end

function dialogMixin:RefreshWidgets()
	for _, widget in next, self.Settings.widgets do
		if widget.Refresh then
			widget:Refresh()
		end
	end
	self:UpdateRevertButton()

	if self:IsShown() then
		self:UpdateScroll()
		self:Layout()
	end
end

function dialogMixin:UpdateSettings()
	internal.ReleaseAllPools()

	self.Settings.widgets = table.wipe(self.Settings.widgets or {})

	local settings, num = internal:GetFrameSettings(self.selection.parent)
	if num > 0 then
		local plan = internal.PlanSections(settings, self.selection.parent)
		for index, data in next, settings do
			local pool = internal:GetPool(data.kind)
			if pool then
				local widget = pool:Acquire(self.Settings)
				widget.layoutIndex = index
				internal.MarkSection(widget, data, plan)
				widget:Setup(data)

				table.insert(self.Settings.widgets, widget)
			end
		end
	end

	-- FlareUI: Reset Settings sits in the button bar under the list (UpdateButtons)
	self.numSettings = num
	self.Settings.ResetButton:Hide()
	self.Settings.ResetButton.ignoreInLayout = true
	self.Settings.Divider.layoutIndex = num + 2
end

function dialogMixin:Reset()
	self.selection = nil
	internal.PlaceSaved(self)   -- (FlareUI) the dialogs' one spot (extension.lua)
end

local function closeEnough(a, b)
	return math.abs(a - b) < 0.01
end

local function isDefaultPosition(parent)
	local point, _, _, x, y = parent:GetPoint()
	local default = lib:GetFrameDefaultPosition(parent) or CENTER   -- (only read)

	return point == default.point and closeEnough(x, default.x) and closeEnough(y, default.y)
end

-- FlareUI: the bar under the list (pinned there, never scrolled away): first the three that put the frame
-- back, side by side (Revert Changes, Reset Settings, Default Position), then a line, then the frame's own
-- buttons (FlareUI Settings, Copy Look to All Frames), full width. A language whose three names don't fit
-- side by side gets smaller text, then the three stacked.
local BAR_WIDTH, ROW_GAP, BUTTON_HEIGHT, TEXT_PAD = 360, 4, 28, 18
local FONTS = {
	{ 'GameFontNormal', 'GameFontHighlight', 'GameFontDisable' },
	{ 'GameFontNormalSmall', 'GameFontHighlightSmall', 'GameFontDisableSmall' },
}
local function SetFonts(button, set)
	if _G[set[1]] then button:SetNormalFontObject(_G[set[1]]) end
	if _G[set[2]] then button:SetHighlightFontObject(_G[set[2]]) end
	if _G[set[3]] then button:SetDisabledFontObject(_G[set[3]]) end
end
internal.SetButtonFonts, internal.BUTTON_FONTS = SetFonts, FONTS

local function TextWidth(button)
	local text = button.GetFontString and button:GetFontString()
	if not text then return 0 end
	return (text.GetUnboundedStringWidth and text:GetUnboundedStringWidth()) or text:GetStringWidth() or 0
end

-- FlareUI: the frame's place in numbers, over the buttons: X and Y from the middle of the screen (CenterOffset).
-- Enter puts the frame there, Tab too and goes on to the other box; Escape or leaving the box changes nothing.
local PLACE_HEIGHT, PLACE_BOX = 26, 70
local function PlaceText(value)
	local text = ('%.1f'):format(value):gsub('%.0$', '')
	return text == '-0' and '0' or text
end

function dialogMixin:PlaceBox(row, axis)
	local box = CreateFrame('EditBox', nil, row, 'InputBoxTemplate')
	box:SetSize(PLACE_BOX, 20)
	box:SetAutoFocus(false)
	box:SetJustifyH('CENTER')
	local label = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
	label:SetText(axis)
	label:SetPoint('RIGHT', box, 'LEFT', -10, 0)
	local function apply()
		-- (a decimal comma counts as a point)
		local value = tonumber((box:GetText():gsub(',', '.')))
		if value and value == value and self.selection then
			internal.MoveCenterTo(self.selection, axis == 'X' and value or nil, axis == 'Y' and value or nil)
		end
	end
	box:SetScript('OnEditFocusGained', function() box.typing = true box:HighlightText() end)
	box:SetScript('OnEditFocusLost', function()
		box.typing = nil
		box:HighlightText(0, 0)
		self:UpdatePlace()
	end)
	box:SetScript('OnEnterPressed', function() apply() box:ClearFocus() end)
	box:SetScript('OnTabPressed', function()
		apply()
		local other = axis == 'X' and row.Y or row.X
		other:SetFocus()
	end)
	box:SetScript('OnEscapePressed', function() box:ClearFocus() end)
	box:SetScript('OnEnter', function()
		if not lib.placeTip then return end
		SettingsTooltip:SetOwner(box, 'ANCHOR_TOP')
		SettingsTooltip:SetText(lib.placeText or axis, 1, 1, 1)
		SettingsTooltip:AddLine(lib.placeTip, nil, nil, nil, true)
		SettingsTooltip:Show()
	end)
	box:SetScript('OnLeave', function() SettingsTooltip:Hide() end)
	return box
end

function dialogMixin:UpdatePlace()
	local row = self.Buttons and self.Buttons.PlaceRow
	if not (row and self.selection) then return end
	local x, y = internal.CenterOffset(self.selection.parent)
	if not row.X.typing then row.X:SetText(x and PlaceText(x) or '') end
	if not row.Y.typing then row.Y:SetText(y and PlaceText(y) or '') end
end

-- the numbers follow a drag or a held arrow key of the frame the dialog is for
function internal.ShowPlace(selection)
	local dialog = internal.dialog
	if dialog and dialog.selection == selection and dialog:IsShown() then dialog:UpdatePlace() end
end

function dialogMixin:UpdatePlaceRow()
	local bar = self.Buttons
	local row = bar.PlaceRow
	if not row then
		row = CreateFrame('Frame', nil, bar)
		row:SetSize(BAR_WIDTH, PLACE_HEIGHT)
		row.layoutIndex = 0.05
		bar.PlaceRow = row
		local title = row:CreateFontString(nil, 'ARTWORK', 'GameFontHighlight')
		title:SetPoint('LEFT', 4, 0)
		title:SetText(lib.placeText or '')
		row.Y = self:PlaceBox(row, 'Y')
		row.Y:SetPoint('RIGHT', row, 'RIGHT', -4, 0)
		row.X = self:PlaceBox(row, 'X')
		row.X:SetPoint('RIGHT', row.Y, 'LEFT', -36, 0)
	end
	self:UpdatePlace()
end

function dialogMixin:UpdateButtons()
	if internal.CenterOffset then self:UpdatePlaceRow() end
	local parent = self.selection.parent
	local bar = self.Buttons
	local pool = internal:GetPool('button')

	local row = bar.ResetRow
	if not row then
		row = CreateFrame('Frame', nil, bar)
		bar.ResetRow = row
		local line = bar:CreateTexture(nil, 'ARTWORK')
		line:SetSize(BAR_WIDTH, 16)
		line:SetTexture([[Interface\FriendsFrame\UI-FriendsFrame-OnlineDivider]])
		bar.Line = line
	end
	row:SetSize(BAR_WIDTH, BUTTON_HEIGHT)

	local revert = pool:Acquire(row)
	revert:SetText(HUD_EDIT_MODE_REVERT_CHANGES or REVERT or 'Revert Changes')
	revert:SetOnClickHandler(function() internal.Revert({ [parent] = true }) end)
	bar.RevertButton = revert

	local resetSettings = pool:Acquire(row)
	resetSettings:SetText(internal.ResetSettingsText())
	resetSettings:SetOnClickHandler(GenerateClosure(self.ResetSettings, self))
	resetSettings:SetEnabled((self.numSettings or 0) > 0)

	local resetPosition = pool:Acquire(row)
	resetPosition:SetText(internal.ResetPositionText())
	resetPosition:SetOnClickHandler(GenerateClosure(self.ResetPosition, self))
	resetPosition:SetEnabled(not isDefaultPosition(parent))
	bar.ResetPositionButton = resetPosition

	local three = { revert, resetSettings, resetPosition }
	local each = (BAR_WIDTH - 2 * ROW_GAP) / 3
	local fits
	for _, fonts in ipairs(FONTS) do
		fits = true
		for _, button in ipairs(three) do
			SetFonts(button, fonts)
			if TextWidth(button) + TEXT_PAD > each then fits = false end
		end
		if fits then break end
	end
	if fits then
		-- one row: the row frame takes its place in the bar, the buttons sit in it
		row.layoutIndex = 1
		row.ignoreInLayout = nil
		row:Show()
		for i, button in ipairs(three) do
			button.ignoreInLayout = true
			button.layoutIndex = nil
			button:SetSize(each, BUTTON_HEIGHT)
			button:ClearAllPoints()
			button:SetPoint('LEFT', row, 'LEFT', (i - 1) * (each + ROW_GAP), 0)
			button:Show()
		end
	else
		-- too long side by side: stacked, full width, in the bar itself
		row.ignoreInLayout = true
		row:Hide()
		for i, button in ipairs(three) do
			SetFonts(button, FONTS[1])
			button:SetParent(bar)
			button.ignoreInLayout = nil
			button.layoutIndex = i * 0.1
			button:SetSize(BAR_WIDTH, BUTTON_HEIGHT)
			button:Show()
		end
	end
	self:UpdateRevertButton()

	-- the frame's own buttons below a line
	local buttons, num = internal:GetFrameButtons(parent)
	bar.Line.layoutIndex = 2
	bar.Line:SetShown(num > 0)
	bar.Line.ignoreInLayout = num == 0 or nil
	if num > 0 then
		for index, data in next, buttons do
			local button = pool:Acquire(bar)
			button.layoutIndex = 2 + index
			button:SetText(data.text)
			button:SetOnClickHandler(data.click)
			if data.onSetup then data.onSetup(button) end -- FlareUI: a button given a secure click over it
			button:SetSize(BAR_WIDTH, BUTTON_HEIGHT)
			button:Show()
			button:SetEnabled(true) -- reset from pool
		end
	end
end

-- FlareUI: Revert Changes is on while the frame differs from how this Edit Mode session found it
function dialogMixin:UpdateRevertButton()
	local button = self.Buttons and self.Buttons.RevertButton
	local parent = self.selection and self.selection.parent
	if button and parent then button:SetEnabled(internal.HasChanges(parent)) end
	internal.UpdateRevertAll()
end

--[[ FlareUI: Revert Changes, as on Blizzard's frames. Our frames save each change at once, so there is no
saved layout to go back to: the first time a frame's dialog opens in an Edit Mode session, its place and the
value of every setting are written down here. Revert puts back what differs: a setting through its own
setter (a multi-pick dropdown one tick at a time, its setter toggles), the place through the frame's move
callback, pinned again when it was pinned. Cleared when Edit Mode opens or closes and when the layout changes.
--]]
internal.reverts = internal.reverts or {}

local function close(a, b) return math.abs(a - b) < 0.01 end

local function Revertable(data)
	return data.get and data.set and data.kind ~= lib.SettingType.Expander and data.kind ~= lib.SettingType.Divider
		and data.kind ~= lib.SettingType.Button
end

-- a row whose get is a text for the box (a menu of several picks) hands over a copy of what it stores instead:
-- data.save() -> copy, data.restore(copy)
local function ReadSetting(data)
	if data.save then
		local ok, value = pcall(data.save, lib:GetActiveLayoutName())
		return value, ok
	end
	local ok, value = pcall(data.get, lib:GetActiveLayoutName())
	if not ok then return nil, false end
	if type(value) == 'table' then
		if value.GetRGBA then return CreateColor(value:GetRGBA()), true end
		return CopyTable(value), true
	end
	return value, true
end

local function SameCopy(a, b)
	if type(a) ~= 'table' or type(b) ~= 'table' then return a == b end
	for key, value in next, a do if not SameCopy(value, b[key]) then return false end end
	for key in next, b do if a[key] == nil then return false end end
	return true
end

local function SameValue(data, a, b)
	if data.save then return SameCopy(a, b) end
	if type(a) == 'table' and type(b) == 'table' then
		if a.GetRGBA and b.GetRGBA then
			local r1, g1, b1, a1 = a:GetRGBA()
			local r2, g2, b2, a2 = b:GetRGBA()
			return close(r1, r2) and close(g1, g2) and close(b1, b2) and close(a1 or 1, a2 or 1)
		end
		local seen = {}
		for _, v in next, a do seen[v] = true end
		for _, v in next, b do
			if not seen[v] then return false end
			seen[v] = nil
		end
		return next(seen) == nil
	end
	if type(a) == 'number' and type(b) == 'number' then return close(a, b) end
	return a == b
end

local function ReadPlace(parent)
	if not parent.GetNumPoints or parent:GetNumPoints() == 0 then return nil end
	local point, relativeTo, relativePoint, x, y = parent:GetPoint(1)
	local place = { point = point, relativeTo = relativeTo, relativePoint = relativePoint, x = x or 0, y = y or 0 }
	-- pinned to another pinnable frame (snapping)
	if lib.pinnable and lib.pinnable[parent] and relativeTo and lib.pinnable[relativeTo] then place.pinTo = relativeTo end
	-- where it sits on screen: a saved move anchors the frame anew (its nearest edge), so the anchor
	-- alone differs after a move and back
	local cx, cy = parent:GetCenter()
	local scale = parent.GetEffectiveScale and parent:GetEffectiveScale() or 1
	if cx and cy then place.cx, place.cy = cx * scale, cy * scale end
	return place
end

local function SamePlace(a, b)
	if not (a and b) then return true end
	if a.pinTo ~= b.pinTo then return false end
	if a.cx and b.cx then
		return math.abs(a.cx - b.cx) < 0.5 and math.abs(a.cy - b.cy) < 0.5
	end
	return a.point == b.point and a.relativeTo == b.relativeTo and a.relativePoint == b.relativePoint
		and close(a.x, b.x) and close(a.y, b.y)
end

function internal.Remember(parent)
	if not (lib.isEditing and parent) or internal.reverts[parent] then return end
	-- a frame whose rows show different settings by a pick of their own (the raid's Raid Size) keeps the copy itself:
	-- lib.revertState[parent] = { save = function() -> copy, same = function(copy), restore = function(copy) }
	local state = lib.revertState and lib.revertState[parent]
	if state then
		internal.reverts[parent] = { state = state, copy = state.save() }
		return
	end
	internal.reverts[parent] = internal.Snapshot(internal:GetFrameSettings(parent), ReadPlace(parent))
end

-- FlareUI's rows under a Blizzard frame's dialog (extension.lua): kept by the box's key, no place of ours
function internal.RememberSystem(key, systemID, subSystemID)
	if not lib.isEditing or internal.reverts[key] then return end
	local settings, num = internal:GetSystemSettings(systemID, subSystemID)
	if num > 0 then internal.reverts[key] = internal.Snapshot(settings) end
end

function internal.Snapshot(settings, place)
	local snap = { values = {}, place = place }
	for _, data in next, settings or {} do
		if Revertable(data) then
			local value, ok = ReadSetting(data)
			if ok then snap.values[data] = { value } end
		end
	end
	return snap
end

function internal.HasChanges(parent)
	local snap = internal.reverts[parent]
	if not snap then return false end
	if snap.state then return not snap.state.same(snap.copy) end
	if snap.place and not SamePlace(snap.place, ReadPlace(parent)) then return true end
	for data, saved in next, snap.values do
		local now, ok = ReadSetting(data)
		if ok and not SameValue(data, now, saved[1]) then return true end
	end
	return false
end

function internal.AnyChanges()
	for parent in next, internal.reverts do
		if internal.HasChanges(parent) then return true end
	end
	return false
end

local function RestoreSetting(data, saved)
	local now, ok = ReadSetting(data)
	if not ok or SameValue(data, now, saved) then return end
	local layout = lib:GetActiveLayoutName()
	if data.save then
		data.restore(type(saved) == 'table' and CopyTable(saved) or saved, layout)
		return
	end
	if data.multiple and type(saved) == 'table' and type(now) == 'table' then
		local want, have = {}, {}
		for _, v in next, saved do want[v] = true end
		for _, v in next, now do have[v] = true end
		for v in next, want do if not have[v] then data.set(layout, v, false) end end
		-- read again: ticking one can untick others (a None, a choice that excludes the rest)
		now, ok = ReadSetting(data)
		if not ok or type(now) ~= 'table' then return end
		for _, v in next, now do
			if not want[v] then data.set(layout, v, false) end
		end
	else
		data.set(layout, saved, false)
	end
end

local function RestorePlace(parent, place)
	if not place or SamePlace(place, ReadPlace(parent)) or InCombatLockdown() then return end
	local selection = lib.frameSelections[parent]
	if not selection then return end
	parent:ClearAllPoints()
	parent:SetPoint(place.point, place.relativeTo or UIParent, place.relativePoint, place.x, place.y)
	-- pinned to another pinnable frame before: pinned to it again
	local to = place.relativeTo
	local pin
	if lib.pinnable and lib.pinnable[parent] and to and lib.pinnable[to] and to.GetName and to:GetName() then
		pin = { to = to:GetName(), point = place.point, relativePoint = place.relativePoint, x = place.x, y = place.y }
	end
	internal.UpdatePosition(selection, 0, 0, nil, pin)
end

-- puts back every frame in the set (frame = true) as the session found it, with one redraw at the end
function internal.Revert(frames)
	if InCombatLockdown() then return end
	internal.Batched(function()
		for parent in next, frames do
			local snap = internal.reverts[parent]
			if snap and snap.state then
				local ok, err = pcall(snap.state.restore, snap.copy)
				if not ok then geterrorhandler()(err) end
			elseif snap then
				-- twice: a setting can change another (a style, a merged dropdown), so the second pass puts
				-- back what the first one moved
				-- revertFirst: a row that picks which settings the others show (Party Style) goes before them
				for pass = 0, 2 do
					for data, saved in next, snap.values do
						if pass > 0 or data.revertFirst then
							local ok, err = pcall(RestoreSetting, data, saved[1])
							if not ok then geterrorhandler()(err) end
						end
					end
				end
				RestorePlace(parent, snap.place)
			end
		end
	end)
	internal.UpdateRevertAll()
end

function internal.ClearReverts()
	wipe(internal.reverts)
end

-- Blizzard's Revert All Changes (Edit Mode's bottom bar) puts back FlareUI's frames too. Its click, not its
-- function: Blizzard also runs RevertAllChanges when Edit Mode closes and when a layout is made, and those
-- must keep our changes (they're saved already). Blizzard greys the button when its own frames have nothing
-- to revert; it is lit while ours do.
function internal.UpdateRevertAll()
	local manager = EditModeManagerFrame
	local button = manager and manager.RevertAllChangesButton
	if not (button and lib.isEditing) then return end
	if internal.AnyChanges() then
		if not button:IsEnabled() then button:Enable() end
	elseif button:IsEnabled() and not (manager.HasActiveChanges and manager:HasActiveChanges()) then
		button:Disable()
	end
end

function internal.HookRevertAll()
	local manager = EditModeManagerFrame
	local button = manager and manager.RevertAllChangesButton
	if internal.revertAllHooked or not button then return end
	internal.revertAllHooked = true
	button:HookScript('OnClick', function()
		local frames = {}
		for parent in next, internal.reverts do frames[parent] = true end
		if next(frames) then internal.Revert(frames) end
	end)
	if manager.SetHasActiveChanges then
		hooksecurefunc(manager, 'SetHasActiveChanges', function() internal.UpdateRevertAll() end)
	end
end
internal.HookRevertAll()

-- FlareUI: "Default Position" in FlareUI's language, set by EditModeOverlays.lua (lib.resetPositionText);
-- Blizzard's "Reset To Default Position" otherwise
function internal.ResetPositionText()
	return lib.resetPositionText or HUD_EDIT_MODE_RESET_POSITION
end

-- FlareUI: "Reset Settings" in FlareUI's language, set by EditModeOverlays.lua (lib.resetSettingsText);
-- Blizzard's "Reset To Default" otherwise
function internal.ResetSettingsText()
	return lib.resetSettingsText or RESET_TO_DEFAULT
end

-- FlareUI: Reset Settings asks first when lib.ConfirmReset is set (EditModeOverlays.lua): there is no
-- undo. It gets the frame's name and the reset to run on yes; without it the reset runs at once.
function internal.AskReset(name, reset)
	if lib.ConfirmReset then
		lib.ConfirmReset(name or '', reset)
	else
		reset()
	end
end

function dialogMixin:ResetSettings()
	local parent = self.selection.parent
	local settings, num = internal:GetFrameSettings(parent)
	if num > 0 then
		internal.AskReset(self.Title and self.Title:GetText(), function()
			-- (FlareUI: the frame redraws once, after the last setter: lib:Defer)
			internal.Batched(function()
				for _, data in next, settings do
					-- (FlareUI: section titles keep their open state)
					if data.set and data.kind ~= lib.SettingType.Expander then
						data.set(lib:GetActiveLayoutName(), data.default, true)
					end
				end
				-- a frame's own last step (lib.afterReset[parent]): values its rows' defaults don't hold
				local after = lib.afterReset and lib.afterReset[parent]
				if after then after(lib:GetActiveLayoutName()) end
			end)
		end)
	end
end

function dialogMixin:ResetPosition()
	if InCombatLockdown() then
		-- TODO: maybe add a warning?
		return
	end

	local parent = self.selection.parent
	local pos = lib:GetFrameDefaultPosition(parent)
	if not pos then
		pos = CopyTable(CENTER)
	end

	parent:ClearAllPoints()
	parent:SetPoint(pos.point, pos.x, pos.y)
	self.Buttons.ResetPositionButton:SetEnabled(false)

	internal:TriggerCallback(parent, pos.point, pos.x, pos.y)
	self:UpdatePlace()
end

local BIG_STEP = 10
local SMALL_STEP = 1

function dialogMixin:OnKeyDown(key)
	if InCombatLockdown() then
		return
	end

	if self.selection then
		self:SetPropagateKeyboardInput(false) -- protected

		if key == 'LEFT' then
			internal:MoveParent(self.selection, IsShiftKeyDown() and -BIG_STEP or -SMALL_STEP)
		elseif key == 'RIGHT' then
			internal:MoveParent(self.selection, IsShiftKeyDown() and BIG_STEP or SMALL_STEP)
		elseif key == 'UP' then
			internal:MoveParent(self.selection, 0, IsShiftKeyDown() and BIG_STEP or SMALL_STEP)
		elseif key == 'DOWN' then
			internal:MoveParent(self.selection, 0, IsShiftKeyDown() and -BIG_STEP or -SMALL_STEP)
		else
			self:SetPropagateKeyboardInput(true) -- protected
		end
	else
		self:SetPropagateKeyboardInput(true) -- protected
	end
end

-- FlareUI: the settings container sits inside a scroll frame, so a widget's dialog isn't simply
-- GetParent():GetParent(): walk up until a frame carrying the dialog mixin is found
function internal:GetDialogOf(widget)
	local frame = widget
	while frame do
		if frame.RefreshWidgets then return frame end
		frame = frame:GetParent()
	end
	return internal.dialog
end

function internal:CreateDialog()
	local dialog = Mixin(CreateFrame('Frame', nil, UIParent, 'ResizeLayoutFrame'), dialogMixin)
	dialog:SetSize(300, 350)
	dialog:SetFrameStrata('DIALOG')
	dialog:SetFrameLevel(200)
	dialog:Hide()
	dialog.widthPadding = 40
	dialog.heightPadding = 40

	dialog:Reset()

	-- make draggable
	dialog:EnableMouse(true)
	dialog:SetMovable(true)
	dialog:SetClampedToScreen(true)
	dialog:SetDontSavePosition(true)
	dialog:RegisterForDrag('LeftButton')
	dialog:SetScript('OnDragStart', dialog.StartMoving)
	dialog:SetScript('OnDragStop', function(self)
		self:StopMovingOrSizing()
		internal.SaveDialogPos(self)   -- (FlareUI) the next dialog opens here
	end)
	dialog:SetScript('OnKeyDown', dialog.OnKeyDown)

	-- FlareUI: in a fight OnKeyDown can't say whether a key goes on to the game, so whatever was
	-- set last holds. A nudge (or nothing yet) would swallow every key of the fight: keys go on from
	-- the moment it starts (the event comes before the lockdown).
	if not InCombatLockdown() then dialog:SetPropagateKeyboardInput(true) end -- protected
	dialog:RegisterEvent('PLAYER_REGEN_DISABLED')
	dialog:SetScript('OnEvent', function(self)
		if not InCombatLockdown() then self:SetPropagateKeyboardInput(true) end -- protected
	end)

	local dialogTitle = dialog:CreateFontString(nil, nil, 'GameFontHighlightLarge')
	dialogTitle:SetPoint('TOP', 0, -15)
	dialog.Title = dialogTitle

	local dialogBorder = CreateFrame('Frame', nil, dialog, 'DialogBorderTranslucentTemplate')
	dialogBorder.ignoreInLayout = true
	dialog.Border = dialogBorder

	local dialogClose = CreateFrame('Button', nil, dialog, 'UIPanelCloseButton')
	dialogClose:SetPoint('TOPRIGHT')
	dialogClose.ignoreInLayout = true
	-- FlareUI: not the template's own click, which the game refuses an addon's window in a fight
	dialogClose:SetScript('OnClick', function()
		dialog:Hide()
		dialog:Reset()
	end)
	dialog.Close = dialogClose

	-- FlareUI: settings live in a scroll frame so long dialogs stay on screen
	local dialogScroll = CreateFrame('ScrollFrame', nil, dialog, 'ScrollFrameTemplate')
	dialogScroll:SetPoint('TOP', dialogTitle, 'BOTTOM', 0, -12)
	dialogScroll:SetSize(1, 1)
	if dialogScroll.ScrollBar then
		dialogScroll.ScrollBar:ClearAllPoints()
		dialogScroll.ScrollBar:SetPoint('TOPRIGHT', dialogScroll, 'TOPRIGHT', 0, 0)
		dialogScroll.ScrollBar:SetPoint('BOTTOMRIGHT', dialogScroll, 'BOTTOMRIGHT', 0, 0)
		dialogScroll.ScrollBar:SetHideIfUnscrollable(true)
	end
	dialog.Scroll = dialogScroll
	-- FlareUI: a row can grow after the list was measured (a paired switch's label wrapping to two lines a
	-- frame later). The template then shows its scroll bar for those few pixels: the list is measured again
	dialogScroll:HookScript('OnScrollRangeChanged', function(self)
		if dialog.flareMeasuring or not dialog:IsShown() then return end
		dialog:UpdateScroll(false, self:GetVerticalScroll())
		dialog:Layout()
	end)

	local dialogSettings = CreateFrame('Frame', nil, dialogScroll, 'VerticalLayoutFrame')
	dialogSettings:SetPoint('TOPLEFT')
	dialogSettings.spacing = 2
	dialogScroll:SetScrollChild(dialogSettings)
	dialog.Settings = dialogSettings

	local resetSettingsButton = CreateFrame('Button', nil, dialogSettings, 'EditModeSystemSettingsDialogButtonTemplate')
	resetSettingsButton:SetText(RESET_TO_DEFAULT)
	resetSettingsButton:SetOnClickHandler(GenerateClosure(dialog.ResetSettings, dialog))
	dialogSettings.ResetButton = resetSettingsButton

	local divider = dialogSettings:CreateTexture(nil, 'ARTWORK')
	divider:SetSize(330, 16)
	divider:SetTexture([[Interface\FriendsFrame\UI-FriendsFrame-OnlineDivider]])
	divider:Hide() -- FlareUI: no line between Reset To Default and Reset To Default Position
	dialogSettings.Divider = divider

	local dialogButtons = CreateFrame('Frame', nil, dialog, 'VerticalLayoutFrame')
	dialogButtons:SetPoint('TOP', dialogScroll, 'BOTTOM', 0, -12)
	dialogButtons.spacing = 2
	dialog.Buttons = dialogButtons

	return dialog
end
