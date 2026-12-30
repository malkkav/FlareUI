-- FlareEditMode: FlareUI's modified fork of LibEditMode by Adrian L Lange (p3lim), distributed under
-- the derivative-works terms of its licence (LICENSE.txt in this folder). FlareUI's changes: frames
-- snap to the Edit Mode grid, screen, Blizzard frames and each other, with Blizzard's red lines, and can be pinned together; the settings dialog scrolls once it grows
-- tall; widgets find their dialog through GetDialogOf. Renamed so it never stands in for, or clashes
-- with, the real LibEditMode another addon may load.

local MINOR = 15

local _, ns = ...
local lib
if ns.FlareEditMode then
	lib = ns.FlareEditMode
else
	lib = LibStub:NewLibrary('FlareEditMode', MINOR)
	if not lib then
		-- this or a newer version is already loaded
		return
	end
end

lib.internal = {} -- internal methods, do not use directly
local internal = lib.internal

-- keep a variable stored for the latest version, used to avoid hooks and events
-- firing for older versions of the library when it has been "globally" upgraded with LibStub
lib.hookVersion = MINOR

lib.frameSelections = lib.frameSelections or {}
lib.frameCallbacks = lib.frameCallbacks or {}
lib.frameDefaults = lib.frameDefaults or {}
lib.frameSettings = lib.frameSettings or {}
lib.frameButtons = lib.frameButtons or {}

lib.anonCallbacksEnter = lib.anonCallbacksEnter or {}
lib.anonCallbacksExit = lib.anonCallbacksExit or {}
lib.anonCallbacksLayout = lib.anonCallbacksLayout or {}
lib.anonCallbacksCreate = lib.anonCallbacksCreate or {}
lib.anonCallbacksRename = lib.anonCallbacksRename or {}
lib.anonCallbacksDelete = lib.anonCallbacksDelete or {}
lib.anonCallbacksSelect = lib.anonCallbacksSelect or {}   -- FlareUI: a frame picked (nil: none)

lib.systemSettings = lib.systemSettings or {}
lib.subSystemSettings = lib.subSystemSettings or {}
lib.systemButtons = lib.systemButtons or {}
lib.subSystemButtons = lib.subSystemButtons or {}

lib.layoutCache = lib.layoutCache or {}

-- FlareUI: the preset layouts come first: Modern and Classic, and Gamepad on clients that have it
-- (Forever). Their count comes from the client instead of being taken as 2.
local function numPresets()
	local meta = Enum and Enum.EditModePresetLayoutsMeta
	return meta and meta.NumValues or 2
end

local PRESET_NAMES = {'Modern', 'Classic', 'Gamepad'}
local layoutNames = setmetatable({}, {
	__index = function(t, key)
		local presets = numPresets()
		if key > presets then
			-- the first indices are the preset layouts, anything else are custom ones, although
			-- GetLayouts() doesn't return data for the presets, so we'll have to substract and check
			local layouts = lib.layoutCache
			if (key - presets) <= #layouts then
				return layouts[key - presets].layoutName
			end
		else
			return PRESET_NAMES[key]
		end
	end
})

-- FlareUI: a Blizzard preset's name in the stores, always English (PRESET_NAMES), found by its place in Blizzard's
-- list: the layout itself carries the client's own word. Nil for a layout of the player's
function lib.PresetName(layout)
	local presets = Enum and Enum.EditModeLayoutType and Enum.EditModeLayoutType.Preset
	if not layout or presets == nil or layout.layoutType ~= presets then return nil end
	for index, info in ipairs(EditModePresetLayoutManager and EditModePresetLayoutManager.presetLayoutInfo or {}) do
		if info.layoutName == layout.layoutName then return PRESET_NAMES[index] end
	end
end

-- FlareUI: a new account layout goes in before the character's own ones, so it can take the number the layout on
-- screen had. Same number, another name, and the old one still in the list (a rename's isn't: onEditModeLayoutChanged)
local function otherLayoutSameNumber(layoutInfo)
	local layouts, was, active = layoutInfo.layouts, lib.activeLayoutName, layoutInfo.activeLayout
	if not (layouts and was and active) then return false end
	local first = layouts[1]
	-- (Blizzard puts its presets in front of this same list once it has read it)
	local preset = Enum.EditModeLayoutType and Enum.EditModeLayoutType.Preset
	local withPresets = first and preset ~= nil and first.layoutType == preset
	local layout = layouts[withPresets and active or active - numPresets()]
	if active <= numPresets() or not layout or layout.layoutName == was then return false end
	-- a save still running: this event comes inside it, before the new layout is counted and its spots copied
	-- (onEditModeLayoutChanged). The game sends another once the layout is on screen
	local now, cached = C_EditMode.GetLayouts().layouts, lib.layoutCache
	if #now ~= #cached then return false end
	for index, other in ipairs(now) do
		if other.layoutName ~= cached[index].layoutName then return false end
	end
	for _, other in ipairs(layouts) do if other.layoutName == was then return true end end
	return false
end

local function resetDialogs()
	if internal.dialog then
		internal.dialog:Hide()
	end

	if internal.extension then
		internal.extension:Hide()
	end
end

-- FlareUI: tells the 'select' callbacks which frame is picked (nil: none)
local function fireSelect(frame)
	for _, callback in next, lib.anonCallbacksSelect do
		securecallfunction(callback, frame)
	end
end

local function resetSelection()
	fireSelect(nil)
	for frame, selection in next, lib.frameSelections do
		if selection.isSelected then
			frame:SetMovable(false)
		end

		if not lib.isEditing then
			selection:Hide()
			selection.isSelected = false
		else
			selection:ShowHighlighted()
		end
	end
end

-- FlareUI: while a frame is dragged a ghost shows where it will land, from its own snapper
-- (lib:SetFrameSnapper) or else the grid, and dropping it there places it. All of it needs Edit Mode's
-- Snap to Elements on. Nudging with the arrow keys never snaps.
local snapPreview
local function SnapPreview()
	if snapPreview then return snapPreview end
	snapPreview = CreateFrame('Frame', nil, UIParent)
	snapPreview:SetFrameStrata('TOOLTIP')
	snapPreview:Hide()
	local fill = snapPreview:CreateTexture(nil, 'BACKGROUND')
	fill:SetAllPoints()
	fill:SetColorTexture(1, 0.82, 0, 0.18)
	local edges = {
		{ 'TOPLEFT', 'TOPRIGHT', true }, { 'BOTTOMLEFT', 'BOTTOMRIGHT', true },
		{ 'TOPLEFT', 'BOTTOMLEFT', false }, { 'TOPRIGHT', 'BOTTOMRIGHT', false },
	}
	for _, e in ipairs(edges) do
		local line = snapPreview:CreateTexture(nil, 'BORDER')
		line:SetColorTexture(1, 0.82, 0, 0.9)
		line:SetPoint(e[1])
		line:SetPoint(e[2])
		if e[3] then line:SetHeight(2) else line:SetWidth(2) end
	end
	return snapPreview
end

-- the snapper's target: the centre the frame would land on (in its own coordinates, as GetCenter), or nil
local function snapEnabled()
	local manager = _G.EditModeManagerFrame
	return manager and manager.IsSnapEnabled and manager:IsSnapEnabled()
end

local function snapTarget(frame)
	local snapper = lib.frameSnappers and lib.frameSnappers[frame]
	if not (snapper and snapEnabled()) then return nil end
	local ok, x, y = pcall(snapper, frame)
	if ok and x and y then return x, y end
end

-- the grid's target: filled in below, as snapping sits after the drag code's helpers
local gridTarget

local function onDragUpdate(self)
	local preview = SnapPreview()
	local x, y = snapTarget(self.parent)
	local X, Y
	if not x then x, y, X, Y = gridTarget(self.parent) end
	internal.ShowSnapLines(X, Y)
	if internal.ShowPlace then internal.ShowPlace(self) end
	if x then
		local scale = self.parent:GetEffectiveScale() / UIParent:GetEffectiveScale()
		preview:SetSize(self.parent:GetWidth() * scale, self.parent:GetHeight() * scale)
		preview:ClearAllPoints()
		preview:SetPoint('CENTER', UIParent, 'BOTTOMLEFT', x * scale, y * scale)
		preview:Show()
	else
		preview:Hide()
	end
end

local function onDragStart(self)
	if InCombatLockdown() then
		-- TODO: maybe add a warning?
		return
	end

	self:RegisterEvent('PLAYER_REGEN_DISABLED')
	self.parent:StartMoving()
	self:SetScript('OnUpdate', onDragUpdate)
end

local function normalizePosition(frame)
	-- the frame's position from its nearest screen edge or centre, on each axis
	local parent = frame:GetParent()
	if not parent then
		return
	end

	local scale = frame:GetScale()
	if not scale then
		return
	end

	local left = frame:GetLeft() * scale
	local top = frame:GetTop() * scale
	local right = frame:GetRight() * scale
	local bottom = frame:GetBottom() * scale

	local parentWidth, parentHeight = parent:GetSize()

	local x, y, point
	if left < (parentWidth - right) and left < math.abs((left + right) / 2 - parentWidth / 2) then
		x = left
		point = 'LEFT'
	elseif (parentWidth - right) < math.abs((left + right) / 2 - parentWidth / 2) then
		x = right - parentWidth
		point = 'RIGHT'
	else
		x = (left + right) / 2 - parentWidth / 2
		point = ''
	end

	if bottom < (parentHeight - top) and bottom < math.abs((bottom + top) / 2 - parentHeight / 2) then
		y = bottom
		point = 'BOTTOM' .. point
	elseif (parentHeight - top) < math.abs((bottom + top) / 2 - parentHeight / 2) then
		y = top - parentHeight
		point = 'TOP' .. point
	else
		y = (bottom + top) / 2 - parentHeight / 2
		point = '' .. point
	end

	if point == '' then
		point = 'CENTER'
	end

	return point, x / scale, y / scale
end

local function updatePosition(selection, xDelta, yDelta, soon, pin)
	if InCombatLockdown() then
		-- TODO: maybe add a warning?
		return
	end

	local parent = selection.parent
	local point, x, y = normalizePosition(parent)
	x, y = x + (xDelta or 0), y + (yDelta or 0)
	parent:ClearAllPoints()
	parent:SetPoint(point, x, y)
	-- FlareUI: pinned to the frame it snapped against; the callback gets the pin after the plain spot
	if pin and _G[pin.to] then
		parent:ClearAllPoints()
		parent:SetPoint(pin.point, _G[pin.to], pin.relativePoint, pin.x, pin.y)
	else
		pin = nil
	end

	internal:TriggerCallback(parent, point, x, y, pin)

	if selection.isSelected then
		if soon then
			internal.UpdateDialogSoon(selection)
		else
			internal.dialog:Update(selection)
		end
	end
end

internal.UpdatePosition = updatePosition   -- (FlareUI: Revert Changes, widgets/dialog.lua)

-- FlareUI: a held arrow key nudges about 30 times a second, and each nudge rebuilt the whole dialog.
-- A nudge only enables Reset Position at once; the dialog rebuilds once the key is let go.
local nudgeTimer
function internal.UpdateDialogSoon(selection)
	local dialog = internal.dialog
	local button = dialog.Buttons and dialog.Buttons.ResetPositionButton
	if not (dialog.selection == selection and dialog:IsShown() and button) then
		dialog:Update(selection)
		return
	end
	button:SetEnabled(true)
	internal.ShowPlace(selection)
	if nudgeTimer then nudgeTimer:Cancel() end
	nudgeTimer = C_Timer.NewTimer(0.2, function()
		nudgeTimer = nil
		if selection.isSelected and dialog.selection == selection and dialog:IsShown() then
			dialog:Update(selection)
		end
	end)
end

-- FlareUI: snapping, after Blizzard's EditModeMagnetismManager: its rules, worked out here for our frames. Nothing of
-- Blizzard's Edit Mode is written to, so none of it is tainted (its manager only reads EditModeSystemMixin frames).
-- Each axis snaps to the closest thing in range: the screen's edges and centre, the grid's lines, or another frame,
-- Blizzard's or FlareUI's, edge against edge. A frame snapped against another also lines up with that one's edges or
-- centre on the other axis (Blizzard's corner snap). Red lines across the screen show what it snaps to, as
-- Blizzard's do. Frames that allow it (lib:SetFramePinnable) are pinned to the frame they snap against: moving that
-- one moves them too, as Blizzard's snapped frames. Dragging or nudging a pinned frame frees it (Blizzard's too).
local SNAP_RANGE = 8

local function frameSides(frame)
	local left, bottom, width, height = frame:GetRect()
	if not left then return end
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	left, bottom, width, height = left * scale, bottom * scale, width * scale, height * scale
	return left, left + width, bottom, bottom + height, left + width / 2, bottom + height / 2
end

local function blizzardSides(frame)
	-- Blizzard systems measure their selection overlay; fall back to the frame rect
	if frame.GetScaledSelectionSides then
		local ok, l, r, b, t = pcall(frame.GetScaledSelectionSides, frame)
		if ok and l then return l, r, b, t, (l + r) / 2, (b + t) / 2 end
	end
	return frameSides(frame)
end

-- anchored to target, directly or through other frames (it moves when target moves: never a snap target)
-- (a drag asks this once a frame for every other frame: the frames already walked go in one table, emptied at
-- the start of each question instead of made new)
local anchoredSeen = {}
local function anchoredTo(frame, target, seen)
	if not (frame and frame.GetNumPoints) then return false end
	if not seen then
		seen = anchoredSeen
		for k in pairs(seen) do seen[k] = nil end
	end
	if seen[frame] then return false end
	seen[frame] = true
	for i = 1, frame:GetNumPoints() do
		local _, relativeTo = frame:GetPoint(i)
		if relativeTo == target or (relativeTo and anchoredTo(relativeTo, target, seen)) then return true end
	end
	return false
end
internal.AnchoredTo = anchoredTo

-- one axis' best so far: how far, the shift, the line it lands on, and what that is
-- (kind: grid = screen or grid line; butt = against another frame's edge; align = lined up with the butted frame)
local function consider(best, source, target, kind, frame, edge)
	local distance = math.abs(target - source)
	if distance <= SNAP_RANGE and (not best.distance or distance < best.distance) then
		best.distance, best.shift, best.at, best.kind, best.frame, best.edge = distance, target - source, target, kind, frame, edge
	end
end

-- SnapPlan runs once a frame while a frame is dragged, so it makes no lists of its own: each target, source
-- and other frame is looked at in place, in the same order as ever (the first of equally close snaps wins).
local snapNone = {}

-- one line on an axis against the frame's three sources (left, right, centre or top, bottom, centre)
local function considerLine(best, t, a, b, c)
	consider(best, a, t, 'grid')
	consider(best, b, t, 'grid')
	consider(best, c, t, 'grid')
end

-- edge against edge with another frame, where they overlap on the other axis
local function considerOther(X, Y, frame, other, sides, left, right, bottom, top)
	if other ~= frame and other:IsVisible() then
		local oLeft, oRight, oBottom, oTop = sides(other)
		if oLeft then
			if bottom < oTop and top > oBottom then
				consider(X, left, oRight, 'butt', other, 'RIGHT')
				consider(X, right, oLeft, 'butt', other, 'LEFT')
			end
			if left < oRight and right > oLeft then
				consider(Y, bottom, oTop, 'butt', other, 'TOP')
				consider(Y, top, oBottom, 'butt', other, 'BOTTOM')
			end
		end
	end
end

-- the two axes' snaps (UIParent units), each { shift, at, kind, frame, edge } or empty
function internal.SnapPlan(frame)
	if not snapEnabled() then return end
	local left, right, bottom, top, centerX, centerY = frameSides(frame)
	if not left then return end
	local X, Y = {}, {}
	local uiLeft, uiBottom, uiWidth, uiHeight = UIParent:GetRect()
	local magnetism = _G.EditModeMagnetismManager
	local grid = magnetism and magnetism.magneticGridLines
	-- the screen's edges and centre, then the grid's lines
	considerLine(X, uiLeft, left, right, centerX)
	considerLine(X, uiLeft + uiWidth, left, right, centerX)
	considerLine(X, uiLeft + uiWidth / 2, left, right, centerX)
	if grid then
		for _, x in pairs(grid.vertical or snapNone) do considerLine(X, x, left, right, centerX) end
	end
	considerLine(Y, uiBottom, top, bottom, centerY)
	considerLine(Y, uiBottom + uiHeight, top, bottom, centerY)
	considerLine(Y, uiBottom + uiHeight / 2, top, bottom, centerY)
	if grid then
		for _, y in pairs(grid.horizontal or snapNone) do considerLine(Y, y, top, bottom, centerY) end
	end
	-- other frames: Blizzard's, then FlareUI's shown ones not riding along with this one
	for other in pairs(magnetism and magnetism.magneticFrames or snapNone) do
		considerOther(X, Y, frame, other, blizzardSides, left, right, bottom, top)
	end
	for other, selection in pairs(lib.frameSelections) do
		if selection:IsShown() and not anchoredTo(other, frame) then
			considerOther(X, Y, frame, other, frameSides, left, right, bottom, top)
		end
	end
	-- against a frame on one axis: line up with its edges or centre on the other
	if Y.kind == 'butt' and X.kind ~= 'butt' then
		local butted = Y.frame
		local oLeft, oRight, _, _, oX = (butted.GetScaledSelectionSides and blizzardSides or frameSides)(butted)
		if oLeft then
			consider(X, left, oLeft, 'align', butted, 'LEFT')
			consider(X, right, oRight, 'align', butted, 'RIGHT')
			consider(X, centerX, oX, 'align', butted, 'CENTER')
		end
	elseif X.kind == 'butt' and Y.kind ~= 'butt' then
		local butted = X.frame
		local _, _, oBottom, oTop, _, oY = (butted.GetScaledSelectionSides and blizzardSides or frameSides)(butted)
		if oBottom then
			consider(Y, top, oTop, 'align', butted, 'TOP')
			consider(Y, bottom, oBottom, 'align', butted, 'BOTTOM')
			consider(Y, centerY, oY, 'align', butted, 'CENTER')
		end
	end
	return X, Y
end

-- the centre the frame would land on (its own coordinates, as GetCenter), or nil when nothing's in range; and the plan
gridTarget = function(frame)
	local ok, X, Y = pcall(internal.SnapPlan, frame)
	if not (ok and X and (X.shift or Y.shift)) then return nil end
	local x, y = frame:GetCenter()
	if not x then return nil end
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	return x + (X.shift or 0) / scale, y + (Y.shift or 0) / scale, X, Y
end

-- FlareUI: the dialog's X and Y (widgets/dialog.lua): how far the frame's middle is from the screen's, in UIParent
-- units, so frames of any scale and size compare. Nil while the frame's place can't be read.
function internal.CenterOffset(frame)
	local _, _, _, _, x, y = frameSides(frame)
	local uiLeft, uiBottom, uiWidth, uiHeight = UIParent:GetRect()
	if not (x and uiLeft) then return nil end
	return x - (uiLeft + uiWidth / 2), y - (uiBottom + uiHeight / 2)
end

-- the frame's middle put there (nil: that axis stays), never off the screen. As a nudge: no snapping, and a pin is freed
function internal.MoveCenterTo(selection, x, y)
	local frame = selection.parent
	local nowX, nowY = internal.CenterOffset(frame)
	if not nowX or InCombatLockdown() then return end
	local halfWidth, halfHeight = UIParent:GetWidth() / 2, UIParent:GetHeight() / 2
	x = x and math.max(-halfWidth, math.min(halfWidth, x)) or nowX
	y = y and math.max(-halfHeight, math.min(halfHeight, y)) or nowY
	local scale = frame:GetEffectiveScale() / UIParent:GetEffectiveScale()
	updatePosition(selection, (x - nowX) / scale, (y - nowY) / scale)
end

-- a point of the frame (TOPLEFT, BOTTOM, CENTER...) in UIParent units
local function pointAt(frame, point)
	local left, right, bottom, top, centerX, centerY = frameSides(frame)
	if not left then return end
	local x = point:find('LEFT') and left or point:find('RIGHT') and right or centerX
	local y = point:find('TOP') and top or point:find('BOTTOM') and bottom or centerY
	return x, y
end

-- the pin for a frame that has just snapped against a pinnable frame: the facing sides' points, and the offset that
-- keeps the frame where it is. Side by side: on the shared corner when the tops or bottoms lined up (so a bar that
-- grows pushes the bars pinned to it). Above or below: always the facing sides' middles, so a bar in a column grows
-- on both sides like a bar at the screen's bottom centre. Nil when it didn't snap against one.
function internal.PinOf(frame, X, Y)
	local pinnable = lib.pinnable
	if not (pinnable and pinnable[frame]) then return end
	local main, other
	if X and X.kind == 'butt' and pinnable[X.frame] then main, other = X, Y end
	if Y and Y.kind == 'butt' and pinnable[Y.frame] and (not main or Y.distance < X.distance) then main, other = Y, X end
	if not main then return end
	local target = main.frame
	local name = target.GetName and target:GetName()
	if not name or anchoredTo(target, frame) then return end
	local lined = other and other.kind == 'align' and other.frame == target and other.edge
	local point, relativePoint
	if main == Y then
		point = main.edge == 'TOP' and 'BOTTOM' or 'TOP'
		relativePoint = main.edge
	else
		local v = (lined == 'TOP' or lined == 'BOTTOM') and lined or ''
		point = v .. (main.edge == 'RIGHT' and 'LEFT' or 'RIGHT')
		relativePoint = v .. main.edge
	end
	local fx, fy = pointAt(frame, point)
	local tx, ty = pointAt(target, relativePoint)
	if not (fx and tx) then return end
	local k = UIParent:GetEffectiveScale() / frame:GetEffectiveScale()
	return { to = name, point = point, relativePoint = relativePoint, x = (fx - tx) * k, y = (fy - ty) * k }
end

-- Blizzard's red snap lines, across the whole screen through what the frame snaps to
local snapLines
local function ShowSnapLines(X, Y)
	if not snapLines then
		snapLines = CreateFrame('Frame', nil, UIParent)
		snapLines:SetFrameStrata('HIGH')
		snapLines:SetAllPoints(UIParent)
		snapLines.lines = {}
		for i = 1, 2 do
			local line = snapLines:CreateLine(nil, 'OVERLAY')
			line:SetColorTexture(1, 0, 0, 1)
			if SetupLineThickness then SetupLineThickness(line, 1.5) else line:SetThickness(1.5) end
			line:Hide()
			snapLines.lines[i] = line
		end
	end
	local uiLeft, uiBottom = UIParent:GetRect()
	local vertical, horizontal = snapLines.lines[1], snapLines.lines[2]
	if X and X.at then
		vertical:SetStartPoint('BOTTOMLEFT', UIParent, X.at - (uiLeft or 0), 0)
		vertical:SetEndPoint('TOPLEFT', UIParent, X.at - (uiLeft or 0), 0)
		vertical:Show()
	else
		vertical:Hide()
	end
	if Y and Y.at then
		horizontal:SetStartPoint('BOTTOMLEFT', UIParent, 0, Y.at - (uiBottom or 0))
		horizontal:SetEndPoint('BOTTOMRIGHT', UIParent, 0, Y.at - (uiBottom or 0))
		horizontal:Show()
	else
		horizontal:Hide()
	end
end
internal.ShowSnapLines = ShowSnapLines

local function onDragStop(self)
	if InCombatLockdown() then
		return
	end

	local parent = self.parent
	parent:StopMovingOrSizing()
	self:UnregisterEvent('PLAYER_REGEN_DISABLED')
	self:SetScript('OnUpdate', nil)
	if snapPreview then snapPreview:Hide() end
	internal.ShowSnapLines()

	-- the frame's own snapper wins over the grid
	local x, y = snapTarget(parent)
	local X, Y
	if not x then x, y, X, Y = gridTarget(parent) end
	if x then
		parent:ClearAllPoints()
		parent:SetPoint('CENTER', UIParent, 'BOTTOMLEFT', x, y)
	end

	updatePosition(self, nil, nil, nil, X and internal.PinOf(parent, X, Y))
end

local function onMouseDown(self) -- replacement for EditModeSystemMixin:SelectSystem()
	if InCombatLockdown() then
		-- TODO: maybe add a warning?
		return
	end

	EventRegistry:TriggerEvent('EditModeExternal.hideDialog')
	EditModeManagerFrame:ClearSelectedSystem() -- taint

	if not self.isSelected then
		self.parent:SetMovable(true)
		self:ShowSelected(true)

		local newSelection = internal.dialog.selection ~= self
		if newSelection then
			internal.dialog:Reset()
		end

		internal.dialog:Update(self)   -- (FlareUI) at the dialogs' one spot: Reset placed it (extension.lua PlaceSaved)
		fireSelect(self.parent)
	end
end

-- FlareUI: parts standing outside a frame's box still select it (see AddSelectionArea)
local function showSelectionAreas(shown)
	for _, area in ipairs(lib.selectionAreas or {}) do
		area:SetShown(shown)
	end
end

local function onEditModeEnter()
	lib.isEditing = true
	-- (FlareUI) Revert Changes starts from what this session finds (widgets/dialog.lua)
	if internal.ClearReverts then internal.ClearReverts() end
	if internal.HookRevertAll then internal.HookRevertAll() end

	resetDialogs()
	resetSelection()
	showSelectionAreas(true)

	for _, callback in next, lib.anonCallbacksEnter do
		securecallfunction(callback)
	end
end

local function onEditModeExit()
	lib.isEditing = false
	if internal.ClearReverts then internal.ClearReverts() end

	resetDialogs()
	resetSelection()
	showSelectionAreas(false)

	for _, callback in next, lib.anonCallbacksExit do
		securecallfunction(callback)
	end
end

local function onEditModeChanged(_, layoutInfo)
	if lib.paused then return end   -- (FlareUI: see lib:SetPaused)
	local activeLayout = layoutInfo.activeLayout
	if activeLayout ~= lib.activeLayout or otherLayoutSameNumber(layoutInfo) then
		lib.activeLayout = activeLayout
		-- (FlareUI) another layout: nothing of the old one to revert to
		if internal.ClearReverts then internal.ClearReverts() end

		-- update cache
		lib.layoutCache = C_EditMode.GetLayouts().layouts
		lib.activeLayoutName = layoutNames[activeLayout]

		-- trigger callbacks
		for _, callback in next, lib.anonCallbacksLayout do
			securecallfunction(callback, layoutNames[activeLayout], activeLayout)
		end

		-- update dialog
		if internal.dialog and internal.dialog.selection then
			internal.dialog:Update(internal.dialog.selection)
		end

		-- TODO: we should update the position of the button here, let the user not deal with that
	end
end

local function onSpecChanged(_, unit)
	if unit ~= 'player' then
		return
	end

	onEditModeChanged(nil, C_EditMode.GetLayouts())
end

local function onEditModeLayoutChanged()
	if lib.paused then return end
	local layoutInfo = C_EditMode.GetLayouts()
	local layouts = layoutInfo.layouts

	if #layouts > #lib.layoutCache then
		-- a layout was created

		-- (FlareUI) found by what the list had before, not by its place: a new account layout goes in before
		-- the character's own ones, so the last place can hold an old layout
		local known = {}
		for _, layout in next, lib.layoutCache do
			local id = (layout.layoutType or 0) .. ':' .. layout.layoutName
			known[id] = (known[id] or 0) + 1
		end
		for index, layout in ipairs(layouts) do
			local id = (layout.layoutType or 0) .. ':' .. layout.layoutName
			if (known[id] or 0) > 0 then
				known[id] = known[id] - 1
			else
				for _, callback in next, lib.anonCallbacksCreate do
					securecallfunction(callback, layout.layoutName, index, lib._layoutCopySource and (lib.PresetName(lib._layoutCopySource) or lib._layoutCopySource.layoutName))
				end
			end
		end

		-- the game automatically switches to the newly created layout, which triggers
		-- onEditModeChanged so we don't have to deal with that
	elseif #layouts < #lib.layoutCache then
		-- a layout was deleted

		local newNames = {}
		for _, layout in next, layouts do
			newNames[layout.layoutName] = true
		end

		for _, layout in next, lib.layoutCache do
			if not newNames[layout.layoutName] then
				for _, callback in next, lib.anonCallbacksDelete do
					securecallfunction(callback, layout.layoutName)
				end

				break
			end
		end

		-- if the deleted layout was the current one the game automatically switches to Modern,
		-- which triggers onEditModeChanged so we don't have to deal with that
	else
		-- a layout was renamed

		for index, layout in next, layouts do
			if layout.layoutName ~= lib.layoutCache[index].layoutName then
				for _, callback in next, lib.anonCallbacksRename do
					securecallfunction(callback, lib.layoutCache[index].layoutName, layout.layoutName, index)
				end

				if index == (lib.activeLayout - numPresets()) then
					-- the currently active layout was renamed, we trigger a layout update
					lib.activeLayout = nil
					onEditModeChanged(nil, layoutInfo)
					return -- no need to proceed, the remaining tasks are already handled
				end

				break
			end
		end
	end

	lib._layoutCopySource = nil
	lib.layoutCache = layouts
end

-- FlareUI: while a layout is written from addon code the game applies it inside that call. Our frames stay
-- where they are meanwhile (a reload follows at once); resumed, they catch up.
function lib:SetPaused(paused)
	lib.paused = paused or nil
	if not paused then onEditModeChanged(nil, C_EditMode.GetLayouts()) end
end

do -- deal with hooks and events
	-- listen for layout changes
	EventRegistry:RegisterFrameEventAndCallback('EDIT_MODE_LAYOUTS_UPDATED', function(...)
		if lib.hookVersion == MINOR then
			onEditModeChanged(...)
		end
	end)

	EventRegistry:RegisterFrameEventAndCallback('PLAYER_SPECIALIZATION_CHANGED', function(...)
		if lib.hookVersion == MINOR then
			onSpecChanged(...)
		end
	end)
	EventRegistry:RegisterCallback('EditMode.SavedLayouts', function(...)
		if lib.hookVersion == MINOR then
			onEditModeLayoutChanged(...)
		end
	end)

	-- hook EditMode shown state, since QuickKeybindMode will hide/show EditMode
	EditModeManagerFrame:HookScript('OnShow', function(...)
		if lib.hookVersion == MINOR then
			onEditModeEnter(...)
		end
	end)
	EditModeManagerFrame:HookScript('OnHide', function(...)
		if lib.hookVersion == MINOR then
			onEditModeExit(...)
		end
	end)

	-- we don't want any custom frames dangling around
	EditModeSystemSettingsDialog:HookScript('OnHide', function(...)
		if lib.hookVersion == MINOR then
			resetDialogs(...)
		end
	end)

	-- unselect our selections whenever a system is selected and try to add an extension
	hooksecurefunc(EditModeManagerFrame, 'SelectSystem', function(_, systemFrame)
		if lib.hookVersion == MINOR then
			resetDialogs()
			resetSelection()

			if internal.dialog then
				internal.dialog:Reset() -- can this be moved to resetDialogs ?
			end

			local systemID = systemFrame.system
			local subSystemID = systemFrame.systemIndex
			local isKnownSystem = lib.systemSettings[systemID] or lib.systemButtons[systemID]
			local isKnownSubSystem = subSystemID and ((lib.subSystemSettings[systemID] and lib.subSystemSettings[systemID][subSystemID]) or (lib.subSystemButtons[systemID] and lib.subSystemButtons[systemID][subSystemID]))
			if isKnownSystem or isKnownSubSystem then
				internal.extension:Update(systemID, isKnownSubSystem and subSystemID or nil)
			end
			-- (FlareUI) Blizzard's dialog (and FlareUI's box under it) at the dialogs' one spot, after
			-- Blizzard's own anchoring; dragged, it saves the spot too (hooked once, below)
			C_Timer.After(0, function()
				if EditModeSystemSettingsDialog.attachedToSystem ~= systemFrame then return end
				internal.PlaceSaved(EditModeSystemSettingsDialog)
				local ext = internal.extension
				if ext and ext:IsShown() and ext.PlaceSoon then ext:PlaceSoon() end
			end)
			if not internal.blizzardDragHooked then
				internal.blizzardDragHooked = true
				EditModeSystemSettingsDialog:HookScript('OnDragStop', function(self) internal.SaveDialogPos(self) end)
			end
		end
	end)

	hooksecurefunc(EditModeManagerFrame, 'ShowNewLayoutDialog', function(self, sourceLayout)
		if lib.hookVersion == MINOR then
			-- (FlareUI) New Layout names no source: Blizzard copies the layout on screen
			lib._layoutCopySource = sourceLayout or (self.GetActiveLayoutInfo and self:GetActiveLayoutInfo()) or nil
		end
	end)
	-- (FlareUI) an imported layout is no copy, even after a New Layout box that was cancelled
	if EditModeManagerFrame.ShowImportLayoutDialog then
		hooksecurefunc(EditModeManagerFrame, 'ShowImportLayoutDialog', function()
			if lib.hookVersion == MINOR then
				lib._layoutCopySource = nil
			end
		end)
	end
end

-- custom global callback hook that all addons that add custom dialogs should respond to
EventRegistry:RegisterCallback('EditModeExternal.hideDialog', function()
	resetDialogs()
	resetSelection()
end)

--[[ FlareEditMode:AddFrame(_frame, callback, default_) ![](https://img.shields.io/badge/function-blue)
Register a frame to be controlled by the Edit Mode.

* `frame`: frame widget to be controlled
* `callback`: callback that triggers whenever the frame has been repositioned
* `default`: table containing the default position of the frame
* `name`: name of the system, if nil, the frame's name will be used

The `default` table must contain the following entries:

* `point`: relative anchor point, e.g. `"CENTER"` _(string)_
* `x`: horizontal offset from the anchor point _(number)_
* `y`: vertical offset from the anchor point _(number)_
--]]
--[[ FlareEditMode:SetFrameSnapper(frame, snapper)
FlareUI: snapper(frame) returns the centre x, y (the frame's own coordinates, as GetCenter) the frame snaps to while
dragged, or nil. A ghost shows the spot during the drag; the arrow keys never snap.
--]]
--[[ FlareEditMode:SetFramePinnable(frame, pinnable)
FlareUI: a frame dropped against another pinnable frame is pinned to it (moving that one moves it too). Its callback then
gets a fifth argument, the pin: { to = the other frame's name, point, relativePoint, x, y } (SetPoint's), after the plain
point, x, y; no fifth argument when it is not pinned. Both frames need a name.
--]]
function lib:SetFramePinnable(frame, pinnable)
	lib.pinnable = lib.pinnable or {}
	lib.pinnable[frame] = pinnable and true or nil
end

function lib:SetFrameSnapper(frame, snapper)
	lib.frameSnappers = lib.frameSnappers or {}
	lib.frameSnappers[frame] = snapper
end

function lib:AddFrame(frame, callback, default, name)
	local selection = CreateFrame('Frame', nil, frame, 'EditModeSystemSelectionTemplate')
	selection:SetAllPoints()
	selection:SetScript('OnMouseDown', onMouseDown)
	selection:SetScript('OnDragStart', onDragStart)
	selection:SetScript('OnDragStop', onDragStop)
	selection:SetScript('OnEvent', onDragStop)
	selection:Hide()

	-- as of 11.2 the template requires a system name to work correctly
	selection.system = {
		GetSystemName = function()
			return name or frame.editModeName or frame:GetName()
		end
	}

	lib.frameSelections[frame] = selection
	lib.frameCallbacks[frame] = callback
	lib.frameDefaults[frame] = default

	if not internal.dialog then
		internal.dialog = internal:CreateDialog()
		internal.dialog:HookScript('OnHide', function()
			resetSelection()
		end)

		-- fetch layout info in case EDIT_MODE_LAYOUTS_UPDATED already fired
		if lib.layoutCache then
			onEditModeChanged(nil, C_EditMode.GetLayouts()) -- introduces a little latency
		end
	end
end

--[[ FlareEditMode:AddSelectionArea(region)
FlareUI: in Edit Mode, clicking or dragging `region` (a frame standing outside the box of the registered frame it
belongs to, like a portrait ring) acts on that frame's selection. The registered frame is found through its parents
when used, so either may come first. An invisible frame over the region, hidden with it and outside Edit Mode.
--]]
local function selectionOf(region)
	local parent = region:GetParent()
	while parent do
		local selection = lib.frameSelections[parent]
		if selection then return selection end
		parent = parent:GetParent()
	end
end

function lib:AddSelectionArea(region)
	local area = CreateFrame('Frame', nil, region)
	area:SetAllPoints()
	area:SetFrameLevel(region:GetFrameLevel() + 10)
	area:EnableMouse(true)
	area:RegisterForDrag('LeftButton')
	local function forward(handler)
		return function()
			local selection = selectionOf(region)
			if selection and selection:IsShown() then handler(selection) end
		end
	end
	local function forwardScript(name)
		return forward(function(selection)
			local script = selection:GetScript(name)
			if script then script(selection) end
		end)
	end
	area:SetScript('OnMouseDown', forward(onMouseDown))
	area:SetScript('OnDragStart', forward(onDragStart))
	area:SetScript('OnDragStop', forward(onDragStop))
	area:SetScript('OnEnter', forwardScript('OnEnter'))
	area:SetScript('OnLeave', forwardScript('OnLeave'))
	area:SetShown(lib.isEditing or false)
	lib.selectionAreas = lib.selectionAreas or {}
	lib.selectionAreas[#lib.selectionAreas + 1] = area
end

--[[ FlareEditMode:AddFrameSettings(_frame, settings_) ![](https://img.shields.io/badge/function-blue)
Register extra settings that will be displayed in a dialog attached to the frame in the Edit Mode.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
* `settings`: table containing [SettingObject](Types#settingobject) entries _(table, number indexed)_

FlareUI: `settings` may also be a function, settings(frame), returning that table. It runs the first time the
settings are needed (the frame's dialog opening, a search, GetFrameSettings), so a frame nobody edits in a session
never builds its rows.
--]]
function lib:AddFrameSettings(frame, settings)
	if not lib.frameSelections[frame] then
		error('frame must be registered')
	end

	lib.frameSettings[frame] = settings
end

--[[ FlareEditMode:ExtendFrameSettings(_frame, extra_) ![](https://img.shields.io/badge/function-blue)
FlareUI addition. Adds rows after a frame's own settings without building them: `extra` is a table of
[SettingObject](Types#settingobject) entries, or a function(frame) returning one. The rows join when the frame's
settings are built (at once if they already are). Returns false, adding nothing, when the frame has no settings.
--]]
function lib:ExtendFrameSettings(frame, extra)
	local settings = lib.frameSettings[frame]
	if settings == nil then
		return false
	end
	local function Append(list)
		local rows = extra
		if type(rows) == 'function' then
			rows = rows(frame)
		end
		for _, row in ipairs(rows or {}) do
			list[#list + 1] = row
		end
		return list
	end
	if type(settings) == 'function' then
		lib.frameSettings[frame] = function(owner)
			return Append(settings(owner) or {})
		end
	else
		Append(settings)
	end
	return true
end

--[[ FlareEditMode:EnableFrameSetting(_frame, settingName_) ![](https://img.shields.io/badge/function-blue)
Enables a setting on a frame.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
* `settingName`: a setting already registered with [AddFrameSettings](#libeditmodeaddframesettingsframe-settings-)
--]]
function lib:EnableFrameSetting(frame, settingName)
	local settings = internal:GetFrameSettings(frame)
	if settings then
		for _, setting in next, settings do
			if setting.name == settingName then
				setting.disabled = false
				internal.dialog:Update(internal.dialog.selection)
				break
			end
		end
	end
end

--[[ FlareEditMode:DisableFrameSetting(_frame, settingName_) ![](https://img.shields.io/badge/function-blue)
Disables a setting on a frame.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
* `settingName`: a setting already registered with [AddFrameSettings](#libeditmodeaddframesettingsframe-settings-)
--]]
function lib:DisableFrameSetting(frame, settingName)
	local settings = internal:GetFrameSettings(frame)
	if settings then
		for _, setting in next, settings do
			if setting.name == settingName then
				setting.disabled = true
				internal.dialog:Update(internal.dialog.selection)
				break
			end
		end
	end
end

--[[ FlareEditMode:AddFrameSettingsButton(_frame, data_) ![](https://img.shields.io/badge/function-blue)

> :warning: Deprecated. Please use [`FlareEditMode:AddFrameSettingsButtons(frame, buttons)`](#libeditmodeaddframesettingsbuttonsframe-buttons-) instead.

Register extra button that will be displayed in a dialog attached to the frame in the Edit Mode.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
* `data`: [ButtonObject](Types#buttonobject) _(table)_
--]]
function lib:AddFrameSettingsButton(frame, data)
	if not lib.frameButtons[frame] then
		lib.frameButtons[frame] = {}
	end

	table.insert(lib.frameButtons[frame], data)
end

--[[ FlareEditMode:AddFrameSettingsButtons(_frame, buttons_) ![](https://img.shields.io/badge/function-blue)
Register extra buttons that will be displayed in a dialog attached to the frame in the Edit Mode.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
* `buttons`: table containing [ButtonObject](Types#buttonobject) entries _(table, number indexed)_
--]]
function lib:AddFrameSettingsButtons(frame, buttons)
	if not lib.frameButtons[frame] then
		lib.frameButtons[frame] = {}
	end

	for _, button in next, buttons do
		table.insert(lib.frameButtons[frame], button)
	end
end

--[[ FlareUI addition: Reset Settings calls every setter in a row, and a frame's redraw after each one
can hang the game (a raid's sample tiles rebuilt forty times). A setter's redraw goes through
lib:Defer(fn, arg): during a reset it is queued once per (fn, arg) and run in order after the last
setter; otherwise it returns false and the caller redraws at once.
--]]
function lib:Defer(fn, arg)
	local batch = internal.batch
	if not batch then return false end
	local key = arg == nil and batch or arg
	batch.seen[fn] = batch.seen[fn] or {}
	if not batch.seen[fn][key] then
		batch.seen[fn][key] = true
		batch.list[#batch.list + 1] = { fn, arg }
	end
	return true
end

-- runs fn (every setter of a reset) with the redraws held, then each held redraw once, then redraws
-- the open settings panels
function internal.Batched(fn)
	if internal.batch then return fn() end
	internal.batch = { seen = {}, list = {} }
	local ok, err = pcall(fn)
	local batch = internal.batch
	internal.batch = nil
	for _, entry in ipairs(batch.list) do
		local done, problem = pcall(entry[1], entry[2])
		if not done then geterrorhandler()(problem) end
	end
	if not ok then geterrorhandler()(err) end
	-- every open settings panel (the frame dialog and a Blizzard system's extension) shows the new values
	lib:RefreshOpenSettings()
end

-- FlareUI addition: a slider drag sets a value on every step. Its redraws (lib:Defer) and the dialog's
-- row refresh are held and run once on the next frame, however many steps that frame had.
local function flushFrameBatch()
	local batch = internal.frameBatch
	internal.frameBatch = nil
	if not batch then return end
	for _, entry in ipairs(batch.list) do
		local done, problem = pcall(entry[1], entry[2])
		if not done then geterrorhandler()(problem) end
	end
	if batch.refreshOpen then
		lib:RefreshOpenSettings()
	else
		for dialog in next, batch.dialogs do
			if dialog:IsShown() then dialog:RefreshWidgets() end
		end
	end
end

function internal.NextFrame(fn, dialog)
	if internal.batch then return fn() end
	local batch = internal.frameBatch
	if not batch then
		batch = { seen = {}, list = {}, dialogs = {} }
		internal.frameBatch = batch
		C_Timer.After(0, flushFrameBatch)
	end
	if dialog then batch.dialogs[dialog] = true end
	internal.batch = batch
	local ok, err = pcall(fn)
	internal.batch = nil
	if not ok then geterrorhandler()(err) end
end

--[[ FlareEditMode:RefreshFrameSettings(_frame_) ![](https://img.shields.io/badge/function-blue)
Refresh the dialog attached to the frame.
--]]
function lib:RefreshFrameSettings(frame)
	-- (a held batch redraws the open settings once at the end)
	if internal.batch then internal.batch.refreshOpen = true return end
	local selection = lib.frameSelections[frame]
	if selection and internal.dialog and internal.dialog.selection == selection and internal.dialog:IsVisible() then
		internal.dialog:Update(selection)
	end
end

-- FlareUI addition: redraws whichever settings are open, for rows whose values changed from elsewhere
function lib:RefreshOpenSettings()
	if internal.batch then internal.batch.refreshOpen = true return end
	local extension = internal.extension
	if extension and extension:IsShown() then
		extension:Update(extension.systemID, extension.subSystemID)
	end
	local dialog = internal.dialog
	if dialog and dialog:IsShown() and dialog.selection then
		dialog:Update(dialog.selection)
	end
end

--[[ FlareEditMode:AddSystemSettings(_systemID, settings[, subSystemID]_) ![](https://img.shields.io/badge/function-blue)
Register extra settings for a Blizzard system, it will be displayed in an dialog attached to the system's dialog in the Edit Mode.

* `systemID`: the ID of a system registered with the Edit Mode. See [`Enum.EditModeSystem`](https://warcraft.wiki.gg/wiki/EDIT_MODE_LAYOUTS_UPDATED).
* `settings`: table containing [SettingObject](Types#settingobject) entries _(table, number indexed)_
* `subSystemID`: optional ID of a subsystem of a system registered with the Edit Mode. See [`Enum.EditMode...SystemIndices`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua).
--]]
function lib:AddSystemSettings(systemID, settings, subSystemID)
	if subSystemID then
		if not lib.subSystemSettings[systemID] then
			lib.subSystemSettings[systemID] = {}
		end

		if not lib.subSystemSettings[systemID][subSystemID] then
			lib.subSystemSettings[systemID][subSystemID] = {}
		end

		for _, setting in next, settings do
			table.insert(lib.subSystemSettings[systemID][subSystemID], setting)
		end
	else
		if not lib.systemSettings[systemID] then
			lib.systemSettings[systemID] = {}
		end

		for _, setting in next, settings do
			table.insert(lib.systemSettings[systemID], setting)
		end
	end

	if not internal.extension then
		internal.extension = internal:CreateExtension()
	end

	-- fetch layout info in case EDIT_MODE_LAYOUTS_UPDATED already fired
	-- (FlareUI: only while the layout is unknown; once known, EDIT_MODE_LAYOUTS_UPDATED keeps it current
	-- and each GetLayouts call builds every layout's whole table for nothing)
	if lib.layoutCache and not lib.activeLayout then
		onEditModeChanged(nil, C_EditMode.GetLayouts()) -- introduces a little latency
	end
end

--[[ FlareEditMode:EnableSystemSetting(_systemID, settingName[, subSystemID]_) ![](https://img.shields.io/badge/function-blue)
Enables a setting on a frame.

* `systemID`: the ID of a system registered with the Edit Mode. See [`Enum.EditModeSystem`](https://warcraft.wiki.gg/wiki/EDIT_MODE_LAYOUTS_UPDATED).
* `settingName`: a setting already registered with [AddSystemSettings](#libeditmodeaddsystemsettingssystemid-settings-)
* `subSystemID`: optional ID of a subsystem of a system registered with the Edit Mode. See [`Enum.EditMode...SystemIndices`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua).
--]]
function lib:EnableSystemSetting(systemID, settingName, subSystemID)
	local settings = internal:GetSystemSettings(systemID, subSystemID)
	if settings then
		for _, setting in next, settings do
			if setting.name == settingName then
				setting.disabled = false
				internal.extension:Update(internal.extension.systemID, internal.extension.subSystemID)
				break
			end
		end
	end
end

--[[ FlareEditMode:DisableSystemSetting(_systemID, settingName[, subSystemID]_) ![](https://img.shields.io/badge/function-blue)
Disables a setting on a frame.

* `systemID`: the ID of a system registered with the Edit Mode. See [`Enum.EditModeSystem`](https://warcraft.wiki.gg/wiki/EDIT_MODE_LAYOUTS_UPDATED).
* `settingName`: a setting already registered with [AddSystemSettings](#libeditmodeaddsystemsettingssystemid-settings-)
* `subSystemID`: optional ID of a subsystem of a system registered with the Edit Mode. See [`Enum.EditMode...SystemIndices`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua).
--]]
function lib:DisableSystemSetting(systemID, settingName, subSystemID)
	local settings = internal:GetSystemSettings(systemID, subSystemID)
	if settings then
		for _, setting in next, settings do
			if setting.name == settingName then
				setting.disabled = true
				internal.extension:Update(internal.extension.systemID, internal.extension.subSystemID)
				break
			end
		end
	end
end

--[[ FlareEditMode:AddSystemSettingsButtons(_systemID, buttons[, subSystemID]_) ![](https://img.shields.io/badge/function-blue)
Register extra buttons for a Blizzard system, it will be displayed in a dialog attached to the system's dialog in the Edit Mode.

* `systemID`: the ID of a system registered with the Edit Mode. See [`Enum.EditModeSystem`](https://warcraft.wiki.gg/wiki/EDIT_MODE_LAYOUTS_UPDATED).
* `buttons`: table containing [ButtonObject](Types#buttonobject) entries _(table, number indexed)_
* `subSystemID`: optional ID of a subsystem of a system registered with the Edit Mode. See [`Enum.EditMode...SystemIndices`](https://github.com/Gethe/wow-ui-source/blob/live/Interface/AddOns/Blizzard_APIDocumentationGenerated/EditModeManagerConstantsDocumentation.lua).
--]]
function lib:AddSystemSettingsButtons(systemID, buttons, subSystemID)
	if subSystemID then
		if not lib.subSystemButtons[systemID] then
			lib.subSystemButtons[systemID] = {}
		end

		if not lib.subSystemButtons[systemID][subSystemID] then
			lib.subSystemButtons[systemID][subSystemID] = {}
		end

		for _, setting in next, buttons do
			table.insert(lib.subSystemButtons[systemID][subSystemID], setting)
		end
	else
		if not lib.systemButtons[systemID] then
			lib.systemButtons[systemID] = {}
		end

		for _, button in next, buttons do
			table.insert(lib.systemButtons[systemID], button)
		end
	end

	if not internal.extension then
		internal.extension = internal:CreateExtension()
	end

	-- fetch layout info in case EDIT_MODE_LAYOUTS_UPDATED already fired
	-- (FlareUI: only while the layout is unknown, as in AddSystemSettings)
	if lib.layoutCache and not lib.activeLayout then
		onEditModeChanged(nil, C_EditMode.GetLayouts()) -- introduces a little latency
	end
end

--[[ FlareEditMode:RegisterCallback(_event, callback_) ![](https://img.shields.io/badge/function-blue)
Register extra callbacks whenever an event within the Edit Mode triggers.

* `event`: event name _(string)_
* `callback`: function that will be triggered with the event _(function)_

Possible events:

* `enter`: triggered when the Edit Mode is entered
* `exit`: triggered when the Edit Mode is exited
* `layout`: triggered when the Edit Mode layout is changed (which also occurs at login)
    * signature:
        * `layoutName`: name of the layout
        * `layoutIndex`: index of the layout
* `create`: triggered when a Edit Mode layout has been created
    * signature:
        * `layoutName`: name of the new layout
        * `layoutIndex`: index of the layout
        * `sourceLayoutName`: name of the layout it was copied from, if it was copied
* `rename`: triggered when a Edit Mode layout has been renamed
    * signature:
        * `oldLayoutName`: name of the layout that got renamed
        * `newLayoutName`: new name of the layout
        * `layoutIndex`: index of the layout
* `select`: (FlareUI) triggered when a frame is picked, or with nil when none is
    * signature:
        * `frame`: the frame picked, or nil
* `delete`: triggered when a Edit Mode layout has been deleted
    * signature:
        * `layoutName`: name of the layout that got deleted

Example:

```lua
FlareEditMode:RegisterCallback('rename', function(oldLayoutName, newLayoutName, layoutIndex)
    -- do something
end)
```
--]]
function lib:RegisterCallback(event, callback)
	assert(event and type(event) == 'string', 'event must be a string')
	assert(callback and type(callback) == 'function', 'callback must be a function')

	if event == 'enter' then
		table.insert(lib.anonCallbacksEnter, callback)
	elseif event == 'exit' then
		table.insert(lib.anonCallbacksExit, callback)
	elseif event == 'layout' then
		table.insert(lib.anonCallbacksLayout, callback)

		-- if there's none, then onEditModeChanged will take care of it
		if lib.activeLayout then
			securecallfunction(callback, layoutNames[lib.activeLayout], lib.activeLayout)
		end
	elseif event == 'create' then
		table.insert(lib.anonCallbacksCreate, callback)
	elseif event == 'rename' then
		table.insert(lib.anonCallbacksRename, callback)
	elseif event == 'delete' then
		table.insert(lib.anonCallbacksDelete, callback)
	elseif event == 'select' then
		table.insert(lib.anonCallbacksSelect, callback)
	else
		error('invalid callback event "' .. event .. '"')
	end
end

--[[ FlareEditMode:GetActiveLayout() ![](https://img.shields.io/badge/function-blue)
Returns the active Edit Mode layout.

This will not return valid data until after the layout has been loaded from the server.  
Data will be available for the ["layout" callback](#libeditmoderegistercallbackevent-callback).
--]]
function lib:GetActiveLayout()
	return lib.activeLayout
end

--[[ FlareEditMode:GetActiveLayoutName() ![](https://img.shields.io/badge/function-blue)
Returns the active Edit Mode layout name.

This will not return valid data until after the layout has been loaded from the server.  
Data will be available for the ["layout" callback](#libeditmoderegistercallbackevent-callback).
--]]
function lib:GetActiveLayoutName()
	return lib.activeLayout and layoutNames[lib.activeLayout]
end

--[[ FlareEditMode:SelectFrame(_frame_) ![](https://img.shields.io/badge/function-blue)
FlareUI addition. Opens Edit Mode if it is closed and selects the frame, showing its dialog, as a
click on it would. Returns false in combat, when Edit Mode cannot open, or for an unknown frame.

* `frame`: frame widget already registered with [AddFrame](#libeditmodeaddframeframe-callback-default-)
--]]
function lib:SelectFrame(frame)
	local selection = lib.frameSelections[frame]
	if not selection or InCombatLockdown() then
		return false
	end

	local function select()
		if lib.isEditing and not InCombatLockdown() and selection:IsShown() and not selection.isSelected then
			onMouseDown(selection)
		end
	end

	if lib.isEditing then
		select()
		C_Timer.After(0.1, select)   -- (just opened: the selections show a moment later)
		return true
	end

	local manager = EditModeManagerFrame
	-- FlareUI: opened by a secure click already (FlareUI's Settings.EditBox): selected once it has set up
	if manager:IsShown() then
		C_Timer.After(0.1, select)
		return true
	end
	if manager.CanEnterEditMode and not manager:CanEnterEditMode() then
		return false
	end
	ShowUIPanel(manager)
	-- the selections show as Edit Mode opens; select once they have
	C_Timer.After(0.1, select)
	return true
end

--[[ FlareEditMode:GetFrameName(_frame_) ![](https://img.shields.io/badge/function-blue)
FlareUI addition. The name the frame shows in Edit Mode, or nil for an unknown frame.
--]]
function lib:GetFrameName(frame)
	local selection = lib.frameSelections[frame]
	return selection and selection.system and selection.system.GetSystemName()
end

--[[ FlareEditMode:GetFrameSettings(_frame_) ![](https://img.shields.io/badge/function-blue)
FlareUI addition. The settings registered for the frame with AddFrameSettings, or nil.
--]]
function lib:GetFrameSettings(frame)
	return internal.ResolveFrameSettings(frame)
end

--[[ FlareEditMode:IsInEditMode() ![](https://img.shields.io/badge/function-blue)
Returns whether the Edit Mode is currently active.
--]]
function lib:IsInEditMode()
	return not not lib.isEditing
end

--[[ FlareEditMode:GetFrameDefaultPosition(_frame_) ![](https://img.shields.io/badge/function-blue)
Returns the default position table registered with the frame.

* `frame`: registered frame to return positions for

Returns:

* `defaultPosition`: table registered with the frame in [AddFrame](#libeditmodeaddframeframe-callback-default-) _(table)_
--]]
function lib:GetFrameDefaultPosition(frame)
	return lib.frameDefaults[frame]
end

function internal:TriggerCallback(frame, ...)
	if lib.frameCallbacks[frame] then
		securecallfunction(lib.frameCallbacks[frame], frame, layoutNames[lib.activeLayout], ...)
		-- FlareUI: any frame moved (the profile's home layout, ProfileLayout.lua)
		if lib.onAnyMove then securecallfunction(lib.onAnyMove, layoutNames[lib.activeLayout]) end
	end
end

-- FlareUI: a frame's settings given as a function (AddFrameSettings) are built here, once, on first use.
-- (cleared while it runs, so a builder asking for its own frame's settings gets nil rather than looping; a
-- builder that fails is reported, left in place for the next try, and the frame shows no settings meanwhile)
function internal.ResolveFrameSettings(frame)
	local settings = lib.frameSettings[frame]
	if type(settings) == 'function' then
		local build = settings
		lib.frameSettings[frame] = nil
		local ok, result = pcall(build, frame)
		if not ok then
			if lib.frameSettings[frame] == nil then lib.frameSettings[frame] = build end
			geterrorhandler()(result)
			return nil
		end
		if lib.frameSettings[frame] == nil then lib.frameSettings[frame] = result end
		settings = lib.frameSettings[frame]
	end
	return settings
end

function internal:GetFrameSettings(frame)
	local settings = internal.ResolveFrameSettings(frame)
	if settings then
		return settings, #settings
	else
		return nil, 0
	end
end

function internal:GetFrameButtons(frame)
	if lib.frameButtons[frame] then
		return lib.frameButtons[frame], #lib.frameButtons[frame]
	else
		return nil, 0
	end
end

function internal:MoveParent(selection, x, y)
	updatePosition(selection, x, y, true)
end

function internal:GetSystemSettings(systemID, subSystemID)
	if subSystemID and lib.subSystemSettings[systemID] and lib.subSystemSettings[systemID][subSystemID] then
		return lib.subSystemSettings[systemID][subSystemID], #lib.subSystemSettings[systemID][subSystemID]
	elseif lib.systemSettings[systemID] then
		return lib.systemSettings[systemID], #lib.systemSettings[systemID]
	else
		return nil, 0
	end
end

function internal:GetSystemSettingsButtons(systemID, subSystemID)
	if subSystemID and lib.subSystemButtons[systemID] and lib.subSystemButtons[systemID][subSystemID] then
		return lib.subSystemButtons[systemID][subSystemID], #lib.subSystemButtons[systemID][subSystemID]
	elseif lib.systemButtons[systemID] then
		return lib.systemButtons[systemID], #lib.systemButtons[systemID]
	else
		return nil, 0
	end
end

--[[ Types:header

## SettingObject ![](https://img.shields.io/badge/object-teal)

Table containing the following entries:

| key      | value                                  | type                        | required |
|:---------|:---------------------------------------|:----------------------------|:---------|
| kind     | setting type                           | [SettingType](#settingtype) | yes      |
| name     | label for the setting                  | string                      | yes      |
| desc     | description for the setting            | string                      | no       |
| default  | default value for the setting          | any                         | yes      |
| get      | getter for the current value           | function                    | yes      |
| set      | setter for the new value               | function                    | yes      |
| disabled | whether the setting should be disabled | boolean/function            | no       |
| hidden   | whether the setting should be hidden   | boolean/function            | no       |

- The getter passes `layoutName` as the sole argument and expects a value in return.
- The setter passes (`layoutName`, `newValue`, `fromReset`) and expects no returns.
- The description is shown in a tooltip.
- The `disabled` and `hidden` options, if added as functions, must return a boolean

Depending on the setting type there are additional required and optional entries:

### Dropdown ![](https://img.shields.io/badge/object-teal)

| key       | value                                                                                                                 | type           | required |
|:----------|:----------------------------------------------------------------------------------------------------------------------|:---------------|:---------|
| values    | indexed table containing [DropdownOption](#dropdownoption)s or a function that returns a compatible table             | table/function | no       |
| multiple  | whether the dropdown should allow selecing multiple options                                                           | boolean        | no       |
| generator | [Dropdown `SetupMenu` "generator" (callback)](https://warcraft.wiki.gg/wiki/Patch_11.0.0/API_changes#New_menu_system) | function       | no       |
| height    | max height of the menu                                                                                                | integer        | no       |

- Either `values` or `generator` is required, the former for simple menues and the latter for complex ones.
    - They are not exclusive, but `generator` takes precedence (e.g. `values` will be available but not used).
- `generator` signature is `(dropdown, rootDescription, settingObject)` - `settingObject` being the addition to the default arguments.
	- getters and setters are not handled using `generator`, and must be handled by the layout

## DropdownOption ![](https://img.shields.io/badge/object-teal)

Table containing the following entries:

| key     | value                                                              | type    | required |
|:--------|:-------------------------------------------------------------------|---------|:---------|
| text    | text rendered in the dropdown                                      | string  | yes      |
| value   | value the text represents, defaults to the text if not provided    | any     | no       |

### Slider ![](https://img.shields.io/badge/object-teal)

| key       | value                             | type     | required | default |
|:----------|:----------------------------------|:---------|:---------|:--------|
| minValue  | lower bound for the slider        | number   | no       | 0       |
| maxValue  | upper bound for the slider        | number   | no       | 1       |
| valueStep | step increment between each value | number   | no       | 1       |
| formatter | formatter for the display value   | function | no       |         |

- The formatter passes `value` as the sole argument and expects a number value in return.

### ColorPicker ![](https://img.shields.io/badge/object-teal)

| key        | value                            | type    | required | default |
|:-----------|:---------------------------------|:--------|:---------|:--------|
| hasOpacity | whether or not to enable opacity | boolean | no       | false   |

The `default` field and the getter expects a [ColorMixin](https://warcraft.wiki.gg/wiki/ColorMixin) object, and the setter will pass one as its value.  
Even if `hasOpacity` is set to `false` (which is the default value) the ColorMixin object will contain an alpha value, this is the default behavior of the ColorMixin.

### Divider

| key       | value                            | type    | required | default |
|:----------|:---------------------------------|:--------|:---------|:--------|
| hideLabel | whether or not to hide the label | boolean | no       | false   |

### Expander

| key            | value                            | type    | required | default |
|:---------------|:---------------------------------|:--------|:---------|:--------|
| hideArrow      | whether or not to hide the arrow | boolean | no       | false   |
| expandedLabel  | text to display when expanded    | string  | no       |         |
| collapsedLabel | text to display when collapsed   | string  | no       |         |

For `expandedLabel` or `collapsedLabel` to work _both_ have to be defined. Otherwise the setting `name` will be used.

## ButtonObject ![](https://img.shields.io/badge/object-teal)

Table containing the following entries:

| key   | value                           | type     | required |
|:------|:--------------------------------|----------|:---------|
| text  | text rendered on the button     | string   | yes      |
| click | callback when button is clicked | function | yes      |

## SettingType ![](https://img.shields.io/badge/object-teal)
Table containing available setting types.

One of:
- `Dropdown`
- `Checkbox`
- `Slider`
- `Divider`
- `ColorPicker`
- `Expander`
--]]
lib.SettingType = CopyTable(Enum.EditModeSettingDisplayType)
lib.SettingType.ColorPicker = 10 -- leave some room for blizzard expansion
