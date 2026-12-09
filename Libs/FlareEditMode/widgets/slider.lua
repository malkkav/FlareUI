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

local function showTooltip(self)
	if self.setting and self.setting.desc then
		SettingsTooltip:SetOwner(self, 'ANCHOR_NONE')
		SettingsTooltip:SetPoint('BOTTOMRIGHT', self, 'TOPLEFT')
		SettingsTooltip:SetText(self.setting.name, 1, 1, 1)
		SettingsTooltip:AddLine(self.setting.desc, nil, nil, nil, true) -- FlareUI: wrapped
		SettingsTooltip:Show()
		-- FlareUI: an opaque background, easier to read over the game world
		if SettingsTooltip.NineSlice and SettingsTooltip.NineSlice.SetCenterColor then SettingsTooltip.NineSlice:SetCenterColor(0, 0, 0, 1) end
	end
end

local sliderMixin = {}
function sliderMixin:Setup(data)
	self.setting = data
	if self.flareHalf then self:SetHalf(false) end -- FlareUI: full row until the dialog pairs it
	-- FlareUI (dialog.lua LabelWidth): Blizzard's template is 343 wide for its 100 px label
	local labelWidth = lib.internal.LabelWidth(self)
	self.Label:SetWidth(labelWidth)
	self:SetWidth(243 + labelWidth)
	self.Label:SetText(data.name)
	self:Refresh()

	self.initInProgress = true
	self.formatters = {}
	self.formatters[MinimalSliderWithSteppersMixin.Label.Right] = CreateMinimalSliderFormatter(MinimalSliderWithSteppersMixin.Label.Right, data.formatter)

	local stepSize = data.valueStep or 1
	local steps = (data.maxValue - data.minValue) / stepSize
	self.Slider:Init(data.get(lib:GetActiveLayoutName()) or data.default, data.minValue or 0, data.maxValue or 1, steps, self.formatters)
	self.initInProgress = false
end

function sliderMixin:Refresh()
	local data = self.setting
	if type(data.disabled) == 'function' then
		self:SetEnabled(not data.disabled(lib:GetActiveLayoutName()))
	else
		self:SetEnabled(not data.disabled)
	end

	if type(data.hidden) == 'function' then
		self:SetShown(not data.hidden(lib:GetActiveLayoutName()))
	else
		self:SetShown(not data.hidden)
	end
end

-- FlareUI (dialog.lua PairCheckboxes): a half-wide slider for two columns, its label over the bar;
-- false: the usual full row, label left of the bar
local HALF = { width = 175, height = 46, label = 16, bar = 128 }
lib.internal.SLIDER_HALF = HALF
function sliderMixin:SetHalf(half)
	if (self.flareHalf or false) == (half or false) then return end
	self.flareHalf = half or nil
	local labelWidth = lib.internal.LabelWidth(self)
	self.Label:ClearAllPoints()
	self.Slider:ClearAllPoints()
	if half then
		self:SetSize(HALF.width, HALF.height)
		self.Label:SetPoint('TOPLEFT', 0, -2)
		self.Label:SetSize(HALF.width - 4, HALF.label)
		self.Label:SetWordWrap(false)
		self.Slider:SetPoint('TOPLEFT', self.Label, 'BOTTOMLEFT', 0, 2)
		self.Slider:SetSize(HALF.bar, 28)
	else
		self:SetSize(243 + labelWidth, 32)
		self.Label:SetPoint('LEFT')
		self.Label:SetSize(labelWidth, 32)
		self.Label:SetWordWrap(true)
		self.Slider:SetPoint('LEFT', self.Label, 'RIGHT', 5, 0)
		self.Slider:SetSize(200, 32)
	end
	if self.MarkDirty then self:MarkDirty() end
end

function sliderMixin:OnSliderValueChanged(value)
	if not self.initInProgress then
		-- FlareUI: the frame's redraws and the row refresh run once per frame while dragging
		local setting = self.setting
		lib.internal.NextFrame(function()
			setting.set(lib:GetActiveLayoutName(), value, false)
		end, lib.internal:GetDialogOf(self))
	end
end

function sliderMixin:SetEnabled(enabled)
	self.Slider:SetEnabled(enabled)
	self.Label:SetTextColor((enabled and WHITE_FONT_COLOR or DISABLED_FONT_COLOR):GetRGB())
	self.EditBox:SetShown(enabled)
end

local function onEditFocus(self)
	local parent = self:GetParent()

	-- hide slider
	parent.Slider:Hide()

	-- resize editbox to take up the available space
	self:ClearAllPoints()
	self:SetPoint('RIGHT', parent.Slider.RightText, 5, 0)
	self:SetPoint('TOPLEFT', parent.Slider)
	self:SetPoint('BOTTOMLEFT', parent.Slider)

	-- set editbox text to current slider value
	-- TODO: maybe flatten the value here
	self:SetText(parent.Slider.Slider:GetValue())
	self:SetCursorPosition(0)
end

local function onEditSubmit(self)
	local parent = self:GetParent()

	-- get bounds and value
	local min, max = parent.Slider.Slider:GetMinMaxValues()
	local value = self:GetText()

	-- trigger change if value is a valid number
	if tonumber(value) then
		-- use bounds when updating value
		parent.Slider:SetValue(math.min(math.max(value, min), max))
	end

	self:ClearFocus()
end

local function onEditReset(self)
	local parent = self:GetParent()
	parent.Slider:Show()

	self:SetText('')
	self:ClearFocus()

	self:ClearAllPoints()
	self:SetPoint('RIGHT', parent.Slider.RightText, 5, 0)
	self:SetPoint('TOPLEFT', parent.Slider.RightText)
	self:SetPoint('BOTTOMLEFT', parent.Slider.RightText)
end

lib.internal:CreatePool(lib.SettingType.Slider, function()
	local frame = CreateFrame('Frame', nil, UIParent, 'EditModeSettingSliderTemplate')
	frame:SetScript('OnLeave', DefaultTooltipMixin.OnLeave)
	frame:SetScript('OnEnter', showTooltip)
	frame.FlareUI_DarkTooltips = true -- FlareUI: opaque tooltip (Settings/Panel.lua)
	Mixin(frame, sliderMixin)

	frame:SetHeight(32)
	frame.Slider:SetWidth(200)
	frame.Slider.MinText:Hide()
	frame.Slider.MaxText:Hide()
	frame.Label:SetPoint('LEFT')

	local editBox = CreateFrame('EditBox', nil, frame, 'InputBoxTemplate')
	editBox:SetPoint('TOPLEFT', frame.Slider.RightText)
	editBox:SetPoint('BOTTOMLEFT', frame.Slider.RightText)
	editBox:SetPoint('RIGHT', frame.Slider.RightText, 5, 0)
	editBox:SetAutoFocus(false)
	editBox:SetJustifyH('CENTER')
	editBox:SetScript('OnEditFocusGained', onEditFocus)
	editBox:SetScript('OnEnterPressed', onEditSubmit)
	editBox:SetScript('OnEscapePressed', onEditReset)
	editBox:SetScript('OnEditFocusLost', onEditReset)
	frame.EditBox = editBox

	frame:OnLoad()
	return frame
end, function(_, frame)
	frame:Hide()
	frame.layoutIndex = nil
	frame:SetHalf(false) -- FlareUI: a pooled slider starts as a full row
end)
