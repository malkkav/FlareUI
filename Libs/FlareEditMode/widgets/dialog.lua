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
		if widget.setting and widget.setting.kind == lib.SettingType.Checkbox then Unpair(widget) end
		if widget.SetHalf then
			widget.ignoreInLayout = nil
			widget:SetHalf(false)
		end
	end
	-- FlareUI (12-08): sliders marked half (setting.half: Buff Size | Debuff Size, Width | Height) pair the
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

function dialogMixin:UpdateButtons()
	local parent = self.selection.parent
	local buttons, num = internal:GetFrameButtons(parent)
	if num > 0 then
		for index, data in next, buttons do
			local button = internal:GetPool('button'):Acquire(self.Buttons)
			button.layoutIndex = index
			button:SetText(data.text)
			button:SetOnClickHandler(data.click)
			button:Show()
			button:SetEnabled(true) -- reset from pool
		end
	end

	-- FlareUI: one pinned bar under the list: FlareUI Settings, Reset Settings, Reset
	-- Position (Reset Settings stays in reach, never scrolled away with the list).
	local resetSettings = internal:GetPool('button'):Acquire(self.Buttons)
	resetSettings.layoutIndex = num + 1
	resetSettings:SetText(internal.ResetSettingsText())
	resetSettings:SetOnClickHandler(GenerateClosure(self.ResetSettings, self))
	resetSettings:Show()
	resetSettings:SetEnabled((self.numSettings or 0) > 0)

	local resetPosition = internal:GetPool('button'):Acquire(self.Buttons)
	resetPosition.layoutIndex = num + 2
	resetPosition:SetText(HUD_EDIT_MODE_RESET_POSITION)
	resetPosition:SetOnClickHandler(GenerateClosure(self.ResetPosition, self))
	resetPosition:Show()
	resetPosition:SetEnabled(not isDefaultPosition(parent))
	self.Buttons.ResetPositionButton = resetPosition
end

-- FlareUI: "Reset Settings" in FlareUI's language, set by EditModeOverlays.lua (lib.resetSettingsText);
-- Blizzard's "Reset To Default" otherwise
function internal.ResetSettingsText()
	return lib.resetSettingsText or RESET_TO_DEFAULT
end

function dialogMixin:ResetSettings()
	local settings, num = internal:GetFrameSettings(self.selection.parent)
	if num > 0 then
		-- (FlareUI: the frame redraws once, after the last setter: lib:Defer)
		internal.Batched(function()
			for _, data in next, settings do
				-- (FlareUI: section titles keep their open state)
				if data.set and data.kind ~= lib.SettingType.Expander then
					data.set(lib:GetActiveLayoutName(), data.default, true)
				end
			end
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
