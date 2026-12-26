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

local internal = lib.internal

local extensionMixin = {}
function extensionMixin:Update(systemID, subSystemID)
	self.systemID = systemID
	self.subSystemID = subSystemID
	-- FlareUI: FlareUI's rows as this Edit Mode session found them (Revert Changes, dialog.lua)
	if internal.RememberSystem then internal.RememberSystem(self:MemoryKey(), systemID, subSystemID) end

	internal.ReleaseAllPools()

	local numSettings = self:UpdateSettings()
	if numSettings == 0 then
		self.Buttons:ClearAllPoints()
		self.Buttons:SetPoint('TOP', 0, -20)
	else
		self.Buttons:ClearAllPoints()
		self.Buttons:SetPoint('TOP', self.Settings, 'BOTTOM', 0, -2)
	end

	self:UpdateButtons(numSettings)

	-- show and update layout
	self:Show()
	-- FlareUI: switches two to a line, as in FlareUI's own frames' dialog (dialog.lua PairCheckboxes;
	-- the chat's Fade Old Lines | Keep Messages Shown)
	if internal.PairCheckboxes then internal.PairCheckboxes(self.Settings) end
	self:Layout()
end

-- after the layout pass has sized the box (never during it: re-anchoring mid-layout left the box with
-- no size, so its frame and background vanished)
function extensionMixin:PlaceSoon()
	if self.placePending then return end
	self.placePending = true
	C_Timer.After(0, function()
		self.placePending = nil
		self:Place()
	end)
end

-- (FlareUI) always right under Blizzard's dialog, so the two read as one panel; when
-- the pair would run off the bottom of the screen (a frame near the bottom, like the chat), Blizzard's
-- dialog moves up just enough for both to fit. The dialog is not protected and players drag it anyway.
function extensionMixin:Place()
	local dialog = EditModeSystemSettingsDialog
	if not (dialog and self:IsShown()) then return end
	local ds, s = dialog:GetEffectiveScale(), self:GetEffectiveScale()
	local top, bottom, left = dialog:GetTop(), dialog:GetBottom(), dialog:GetLeft()
	local h = self:GetHeight()
	if not (top and bottom and left and h and h > 0) then return end
	local short = h * s - bottom * ds          -- screen pixels missing below the dialog
	if short <= 0 then return end
	local screenTop = UIParent:GetTop() * UIParent:GetEffectiveScale()
	local newTop = math.min(top * ds + short, screenTop)
	dialog:ClearAllPoints()
	dialog:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left, newTop / ds)
end

function extensionMixin:RefreshWidgets()
	for _, widget in next, self.Settings.widgets do
		if widget.Refresh then
			widget:Refresh()
		end
	end
	self:UpdateRevertButton()

	if self:IsShown() then
		if internal.PairCheckboxes then internal.PairCheckboxes(self.Settings) end
		self:Layout()
		self:PlaceSoon()   -- a section opened or closed: its height changed
	end
end

function extensionMixin:UpdateSettings()
	self.Settings.widgets = table.wipe(self.Settings.widgets or {})

	local settings, num = internal:GetSystemSettings(self.systemID, self.subSystemID)
	local isEmpty = num == 0
	if not isEmpty then
		local plan = internal.PlanSections(settings, self:MemoryKey())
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

	self.Settings.ignoreInLayout = isEmpty
	self.Settings.ResetButton:SetText(internal.ResetSettingsText())
	self.Settings.RevertButton.layoutIndex = num + 1
	self.Settings.RevertButton.ignoreInLayout = isEmpty
	self.Settings.RevertButton:SetShown(not isEmpty)
	self:UpdateRevertButton()
	self.Settings.ResetButton.layoutIndex = num + 2
	self.Settings.ResetButton.ignoreInLayout = isEmpty
	self.Settings.ResetButton:SetEnabled(not isEmpty)

	return num
end

function extensionMixin:UpdateButtons(numSettings)
	local buttons, num = internal:GetSystemSettingsButtons(self.systemID, self.subSystemID)
	local isEmpty = num == 0
	if not isEmpty then
		if numSettings > 0 then
			local divider = internal:GetPool(lib.SettingType.Divider):Acquire(self.Settings)
			divider.layoutIndex = numSettings + 3 -- + 1 and + 2 are the revert and reset buttons
			divider:Show()
		end

		for index, data in next, buttons do
			local button = internal:GetPool('button'):Acquire(self.Buttons)
			button.layoutIndex = index
			button:SetText(data.text)
			button:SetOnClickHandler(data.click)
			if data.onSetup then data.onSetup(button) end -- FlareUI: a button given a secure click over it
			button:Show()
			button:SetEnabled(true) -- reset from pool
		end
	end

	self.Buttons.ignoreInLayout = isEmpty
end

-- FlareUI: the box's memory of the last open section, per Blizzard system
function extensionMixin:MemoryKey()
	return 'system:' .. tostring(self.systemID) .. ':' .. tostring(self.subSystemID)
end

function extensionMixin:SectionClicked(widget, expanded)
	internal.SectionClicked(self, widget, expanded, self:MemoryKey())
end

-- FlareUI: Revert Changes for FlareUI's rows; Blizzard's own button above only knows Blizzard's
function extensionMixin:RevertChanges()
	internal.Revert({ [self:MemoryKey()] = true })
end
function extensionMixin:UpdateRevertButton()
	if not internal.HasChanges then return end
	self.Settings.RevertButton:SetEnabled(internal.HasChanges(self:MemoryKey()))
	internal.UpdateRevertAll()
end

function extensionMixin:ResetSettings()
	local settings, num = internal:GetSystemSettings(self.systemID, self.subSystemID)
	if num > 0 then
		local function Reset()
			-- (FlareUI: redraws held until the last setter, as the frame dialog's: lib:Defer)
			internal.Batched(function()
				for _, data in next, settings do
					-- (FlareUI: section titles keep their open state)
					if data.set and data.kind ~= lib.SettingType.Expander then
						-- FlareUI: true = a reset, as the frame dialog's
						data.set(lib:GetActiveLayoutName(), data.default, true)
					end
				end
			end)
		end
		-- FlareUI: asks first, as the frame dialog's (dialog.lua internal.AskReset), with Blizzard's dialog's title
		local blizzard = _G.EditModeSystemSettingsDialog
		local name = blizzard and blizzard.Title and blizzard.Title:GetText()
		if internal.AskReset then internal.AskReset(name, Reset) else Reset() end
	end
end

-- (FlareUI) One spot for every settings dialog, FlareUI's and Blizzard's: a fixed start at the
-- top right, then wherever the player last dragged one. Kept in screen pixels (each dialog has its own
-- scale) in the table lib.GetDialogStore() hands over (FlareUI: the account-wide saved variables), so a
-- dialog dragged away stays where it was left.
local DEFAULT_RIGHT, DEFAULT_TOP = 250, 150
local function DialogStore()
	local get = lib.GetDialogStore
	local ok, store = pcall(get or function() end)
	return ok and type(store) == 'table' and store or nil
end
function internal.PlaceSaved(panel)
	if not panel then return end
	local ps = panel:GetEffectiveScale()
	local store = DialogStore()
	local pos = store and store.editDialogPos
	panel:ClearAllPoints()
	if pos and pos.left and pos.top then
		local us = UIParent:GetEffectiveScale()
		local sw, sh = UIParent:GetWidth() * us, UIParent:GetHeight() * us
		-- (a smaller screen since: kept on it)
		local left = math.max(0, math.min(pos.left, sw - 100 * us))
		local top = math.max(100 * us, math.min(pos.top, sh))
		panel:SetPoint('TOPLEFT', UIParent, 'BOTTOMLEFT', left / ps, top / ps)
	else
		panel:SetPoint('TOPRIGHT', UIParent, 'TOPRIGHT', -DEFAULT_RIGHT, -DEFAULT_TOP)
	end
end
function internal.SaveDialogPos(panel)
	local store = DialogStore()
	if not (store and panel) then return end
	local ps = panel:GetEffectiveScale()
	local left, top = panel:GetLeft(), panel:GetTop()
	if not (left and top) then return end
	store.editDialogPos = { left = left * ps, top = top * ps }
end

function internal:CreateExtension()
	local extension = Mixin(CreateFrame('Frame', nil, UIParent, 'ResizeLayoutFrame'), extensionMixin)
	extension:SetSize(64, 64)
	extension:SetPoint('TOP', EditModeSystemSettingsDialog, 'BOTTOM', 0, 0)
	extension:SetFrameStrata('DIALOG')
	extension:SetFrameLevel(300)
	extension:EnableMouse(true)
	extension:Hide()
	extension.widthPadding = 40
	extension.heightPadding = 40

	local extensionBorder = CreateFrame('Frame', nil, extension, 'DialogBorderTranslucentTemplate')
	extensionBorder.ignoreInLayout = true
	extension.Border = extensionBorder

	local extensionSettings = CreateFrame('Frame', nil, extension, 'VerticalLayoutFrame')
	extensionSettings:SetPoint('TOP', 0, -15)
	extensionSettings.spacing = 2
	extension.Settings = extensionSettings

	local revertButton = CreateFrame('Button', nil, extensionSettings, 'EditModeSystemSettingsDialogButtonTemplate')
	revertButton:SetText(HUD_EDIT_MODE_REVERT_CHANGES or REVERT or 'Revert Changes')
	revertButton:SetOnClickHandler(GenerateClosure(extension.RevertChanges, extension))
	extensionSettings.RevertButton = revertButton

	local resetSettingsButton = CreateFrame('Button', nil, extensionSettings, 'EditModeSystemSettingsDialogButtonTemplate')
	resetSettingsButton:SetText(RESET_TO_DEFAULT)
	resetSettingsButton:SetOnClickHandler(GenerateClosure(extension.ResetSettings, extension))
	extensionSettings.ResetButton = resetSettingsButton

	local extensionButtons = CreateFrame('Frame', nil, extension, 'VerticalLayoutFrame')
	extensionButtons.spacing = 2
	extension.Buttons = extensionButtons

	return extension
end
