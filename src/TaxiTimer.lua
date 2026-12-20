local AddOn = _G[select(1, ...)]
local L = AddOn.L
--------------------------------
local BAR_WIDTH = 280
local BAR_HEIGHT = 18
local BAR_BORDER = 5
local NAME_HEIGHT = 20
local EDGE_SIZE = 16
local HEADER_OVERLAP = 4
local HEADER_BOTTOM_REVEAL = BAR_BORDER
local FILL_SMOOTHING = 12
local LEARNING_FADE_DELAY = 3
local LEARNING_FADE_DURATION = 3
local BRAND_LOGO_SIZE = 32
local BRAND_LOGO_GAP = 2.5
local BRAND_LOGO_FADE_DURATION = 3
local BRAND_LOGO_TEXTURE = "Interface\\AddOns\\FlightMaster\\assets\\icon.tga"
local BAR_STRATA = "MEDIUM"
local MOVE_STRATA = "TOOLTIP"
local SIDE_ICON_GAP = 4
local BACKDROP = {
	bgFile = "Interface\\Buttons\\WHITE8X8",
	edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
	tile = true,
	tileSize = 16,
	edgeSize = EDGE_SIZE,
	insets = { left = 4, right = 4, top = 4, bottom = 4 },
}

local SOUND_ON_TEXTURE = "Interface\\Common\\VoiceChat-On"
local SOUND_OFF_TEXTURE = "Interface\\Common\\VoiceChat-Muted"
--------------------------------
local flightTimerState
local flightTimerMoving
local flightTimerFrame
local flightTimerHeaderClip
local flightTimerHeader
local flightTimerBarFrame
local flightTimerBar
local flightTimerFill
local flightTimerLogo
local flightTimerMover
local flightTimerEarlyLandingButton
local flightTimerSoundButton
local flightTimerHeaderBottomReveal = 0
local flightTimerBarPositionSnapshot
local flightTimerBarPositionAtMoveStart
local flightTimerLiveSnapshot
local flightCancelledFloater
--------------------------------
local function isFlightTimerBarEnabled()
	return AddOn:GetEnabled() and AddOn:GetShowFlightTimes()
end
--------------------------------
function AddOn:IsFlightTimerMoving()
	return not not flightTimerMoving
end
--------------------------------
function AddOn:IsFlightTimerInRealFlight()
	return flightTimerState ~= nil and not flightTimerState.preview
end
--------------------------------
function AddOn:StopFlightTimerBarMove()
	flightTimerMoving = false
	AddOn:UpdateFlightTimerMover()
end
--------------------------------
local vehicleLeaveButtonHooked

local function shouldHideStockVehicleLeaveButton()
	local hops = flightTimerState and tonumber(flightTimerState.numHops)
	return flightTimerState
		and not flightTimerState.preview
		and hops
		and hops > 1
		and flightTimerFrame
		and flightTimerFrame:IsShown()
end
--------------------------------
local function hideStockVehicleLeaveButton()
	if not shouldHideStockVehicleLeaveButton() then
		return
	end
	local btn = _G.MainMenuBarVehicleLeaveButton
	if btn and btn:IsShown() then
		btn:Hide()
	end
end
--------------------------------
local function restoreStockVehicleLeaveButton()
	if shouldHideStockVehicleLeaveButton() then
		return
	end
	if type(_G.MainMenuBarVehicleLeaveButton_Update) == "function" then
		_G.MainMenuBarVehicleLeaveButton_Update()
		return
	end
	local btn = _G.MainMenuBarVehicleLeaveButton
	if btn and UnitOnTaxi("player") then
		btn:Show()
	end
end
--------------------------------
local function hookStockVehicleLeaveButton()
	if vehicleLeaveButtonHooked then
		return
	end
	local btn = _G.MainMenuBarVehicleLeaveButton
	if not btn then
		return
	end
	vehicleLeaveButtonHooked = true
	btn:HookScript("OnShow", function(self)
		if shouldHideStockVehicleLeaveButton() then
			self:Hide()
		end
	end)
	if type(_G.MainMenuBarVehicleLeaveButton_Update) == "function" then
		hooksecurefunc("MainMenuBarVehicleLeaveButton_Update", function()
			if shouldHideStockVehicleLeaveButton() then
				hideStockVehicleLeaveButton()
			end
		end)
	end
end
--------------------------------
local function displayTaxiName(name)
	if type(name) ~= "string" or name == "" then
		return ""
	end
	local short = name:match("^%s*([^,]+)")
	short = short or name
	return (short:match("^%s*(.-)%s*$")) or short
end
--------------------------------
local BAR_TEXTURES = {
	blizzard = "Interface\\TargetingFrame\\UI-StatusBar",
	smooth = "Interface\\RaidFrame\\Raid-Bar-Hp-Fill",
	skill = "Interface\\PaperDollInfoFrame\\UI-Character-Skills-Bar",
	flat = "Interface\\Buttons\\WHITE8X8",
}

local function applyRoundedBackdrop(frame, background, border)
	if not frame.SetBackdrop then
		return
	end
	frame:SetBackdrop(BACKDROP)
	background = background or { 0, 0, 0, 0.65 }
	border = border or { 0.75, 0.75, 0.85, 1 }
	frame:SetBackdropColor(background[1], background[2], background[3], background[4] or 1)
	frame:SetBackdropBorderColor(border[1], border[2], border[3], border[4] or 1)
end
--------------------------------
local function setTextureGradient(tex, fromColor, toColor)
	if not tex or not tex.SetGradient then
		return false
	end
	local r1, g1, b1, a1 = fromColor[1], fromColor[2], fromColor[3], fromColor[4] or 1
	local r2, g2, b2, a2 = toColor[1], toColor[2], toColor[3], toColor[4] or 1
	if CreateColor then
		local ok = pcall(function()
			tex:SetGradient("HORIZONTAL", CreateColor(r1, g1, b1, a1), CreateColor(r2, g2, b2, a2))
		end)
		if ok then
			return true
		end
	end
	return pcall(function()
		tex:SetGradient("HORIZONTAL", r1, g1, b1, r2, g2, b2)
	end)
end
--------------------------------
function AddOn:FormatArrivalClock(remaining)
	remaining = math.max(0, math.floor((remaining or 0) + 0.5))
	local hours, minutes = GetGameTime()
	hours = tonumber(hours) or 0
	minutes = tonumber(minutes) or 0
	local seconds = 0
	if GetServerTime then
		seconds = GetServerTime() % 60
	end
	local arrive = (hours * 3600 + minutes * 60 + seconds + remaining) % 86400
	local h = math.floor(arrive / 3600)
	local m = math.floor((arrive % 3600) / 60)
	local s = math.floor(arrive % 60)
	h = h % 12
	if h == 0 then
		h = 12
	end
	return string.format("%d:%02d:%02d", h, m, s)
end
--------------------------------
local function remainingFillColor(pct)
	if pct > 0.5 then
		local t = (pct - 0.5) / 0.5
		return 0.95 - 0.75 * t, 0.80 + 0.05 * t, 0.15 + 0.10 * t, 1
	end
	local t = pct / 0.5
	return 0.90 + 0.05 * t, 0.15 + 0.65 * t, 0.15, 1
end
--------------------------------
function AddOn:ApplyFlightTimerBarStyle(remainingPct)
	local fill = flightTimerFill
	local barFrame = flightTimerBarFrame
	local header = flightTimerHeader
	if not fill or not barFrame then
		return
	end
	local style = AddOn:GetFlightTimerBarStyle()
	applyRoundedBackdrop(barFrame, style.background, style.border)
	if header then
		applyRoundedBackdrop(header, style.background, style.border)
		if header.nameText then
			local c = style.nameText
			header.nameText:SetTextColor(c[1], c[2], c[3], c[4] or 1)
		end
	end

	local texture = BAR_TEXTURES[style.texture] or BAR_TEXTURES.blizzard
	fill:SetTexture(texture)
	fill:SetHorizTile(false)

	local mode = style.colorMode
	if mode == "gradient" then
		fill:SetVertexColor(1, 1, 1, 1)
		setTextureGradient(fill, style.gradientFrom, style.gradientTo)
	elseif mode == "remaining" then
		fill:SetVertexColor(remainingFillColor(remainingPct or 1))
	else
		local c = style.bar
		fill:SetVertexColor(c[1], c[2], c[3], c[4] or 1)
	end

	if barFrame.timeText then
		local c = style.timeText
		barFrame.timeText:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	end
	if flightTimerState and flightTimerState.preview then
		flightTimerState.arrivalLabel = nil
		AddOn:UpdateFlightTimerBar(0)
	end
end
--------------------------------
function AddOn:SaveFlightTimerBarPosition()
	local frame = flightTimerFrame
	if not frame or not AddOn.db then
		return
	end
	local x, y = frame:GetCenter()
	if not x or not y then
		return
	end
	local scale = frame:GetEffectiveScale()
	if not scale or scale == 0 then
		scale = 1
	end
	AddOn.db.global.flightTimerBarPosition = {
		x = x * scale,
		y = y * scale,
	}
end
--------------------------------
local POSITION_EPSILON = 2
--------------------------------
local function scaledCentersNear(x1, y1, x2, y2)
	return x1 and y1 and x2 and y2 and math.abs(x1 - x2) < POSITION_EPSILON and math.abs(y1 - y2) < POSITION_EPSILON
end
--------------------------------
function AddOn:GetFlightTimerBarScaledCenter()
	local frame = flightTimerFrame
	if frame then
		local x, y = frame:GetCenter()
		if x and y then
			local scale = frame:GetEffectiveScale() or 1
			if scale == 0 then
				scale = 1
			end
			return x * scale, y * scale
		end
	end
	local pos = AddOn.db and AddOn.db.global and AddOn.db.global.flightTimerBarPosition
	if pos and pos.x and pos.y then
		return pos.x, pos.y
	end
end
--------------------------------
function AddOn:GetFlightTimerBarDefaultScaledCenter()
	local ux, uy = UIParent:GetCenter()
	if not ux or not uy then
		return
	end
	local scale = UIParent:GetEffectiveScale() or 1
	if scale == 0 then
		scale = 1
	end
	return ux * scale, (uy + UIParent:GetHeight() / 3) * scale
end
--------------------------------
function AddOn:IsFlightTimerBarAtDefaultPosition()
	local x, y = AddOn:GetFlightTimerBarScaledCenter()
	if not x then
		return true
	end
	local dx, dy = AddOn:GetFlightTimerBarDefaultScaledCenter()
	if not dx then
		local pos = AddOn.db and AddOn.db.global and AddOn.db.global.flightTimerBarPosition
		return not pos or not pos.x
	end
	return scaledCentersNear(x, y, dx, dy)
end
--------------------------------
function AddOn:IsFlightTimerBarHorizontallyCentered()
	local x = AddOn:GetFlightTimerBarScaledCenter()
	if not x then
		return true
	end
	local ux = UIParent:GetCenter()
	if not ux then
		return true
	end
	local scale = UIParent:GetEffectiveScale() or 1
	if scale == 0 then
		scale = 1
	end
	return math.abs(x - ux * scale) < POSITION_EPSILON
end
--------------------------------
function AddOn:CenterFlightTimerBarHorizontally()
	if not flightTimerFrame or not flightTimerFrame:IsShown() then
		AddOn:RefreshFlightTimerBarPreview()
	end
	local frame = flightTimerFrame
	if not frame then
		return
	end
	local _, y = frame:GetCenter()
	local ux = UIParent:GetCenter()
	if not y or not ux then
		return
	end
	frame:ClearAllPoints()
	frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", ux, y)
	AddOn:SaveFlightTimerBarPosition()
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:IsFlightTimerBarAtOptionsOpenPosition()
	local snap = flightTimerBarPositionSnapshot
	if snap == nil then
		return true
	end
	if snap == false then
		return AddOn:IsFlightTimerBarAtDefaultPosition()
	end
	local x, y = AddOn:GetFlightTimerBarScaledCenter()
	if not x then
		return true
	end
	---@diagnostic disable-next-line: need-check-nil
	return scaledCentersNear(x, y, snap.x, snap.y)
end
--------------------------------
function AddOn:ResetFlightTimerBarPosition()
	flightTimerMoving = false
	if AddOn.db and AddOn.db.global then
		AddOn.db.global.flightTimerBarPosition = nil
	end
	AddOn:PositionFlightTimerBar()
	AddOn:UpdateFlightTimerMover()
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:PositionFlightTimerBar()
	local frame = flightTimerFrame
	if not frame then
		return
	end
	frame:ClearAllPoints()
	local pos = AddOn.db and AddOn.db.global and AddOn.db.global.flightTimerBarPosition
	if pos and pos.x and pos.y then
		local scale = frame:GetEffectiveScale()
		if scale == 0 then
			scale = 1
		end
		frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", pos.x / scale, pos.y / scale)
	else
		frame:SetPoint("CENTER", UIParent, "TOP", 0, -(UIParent:GetHeight() / 7))
	end
end
--------------------------------
local function addMoverCorner(parent, anchor)
	local size = 10
	local h = parent:CreateTexture(nil, "OVERLAY")
	h:SetColorTexture(1, 0.82, 0, 1)
	h:SetSize(size, 2)
	local v = parent:CreateTexture(nil, "OVERLAY")
	v:SetColorTexture(1, 0.82, 0, 1)
	v:SetSize(2, size)
	if anchor == "TOPLEFT" then
		h:SetPoint("TOPLEFT")
		v:SetPoint("TOPLEFT")
	elseif anchor == "TOPRIGHT" then
		h:SetPoint("TOPRIGHT")
		v:SetPoint("TOPRIGHT")
	elseif anchor == "BOTTOMLEFT" then
		h:SetPoint("BOTTOMLEFT")
		v:SetPoint("BOTTOMLEFT")
	else
		h:SetPoint("BOTTOMRIGHT")
		v:SetPoint("BOTTOMRIGHT")
	end
end
--------------------------------
function AddOn:EnsureFlightTimerMover()
	local frame = flightTimerFrame
	if not frame or flightTimerMover then
		return flightTimerMover
	end
	local template = BackdropTemplateMixin and "BackdropTemplate" or nil
	local overlay = CreateFrame("Frame", nil, frame, template)
	overlay:SetAllPoints()
	overlay:SetFrameLevel(frame:GetFrameLevel() + 20)
	overlay:EnableMouse(true)
	overlay:RegisterForDrag("LeftButton")
	overlay:Hide()
	if overlay.SetBackdrop then
		overlay:SetBackdrop({
			bgFile = "Interface\\Buttons\\WHITE8X8",
			edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
			tile = true,
			tileSize = 16,
			edgeSize = 16,
			insets = { left = 3, right = 3, top = 3, bottom = 3 },
		})
		overlay:SetBackdropColor(0, 0, 0, 0.45)
		overlay:SetBackdropBorderColor(1, 0.82, 0, 1)
	end
	addMoverCorner(overlay, "TOPLEFT")
	addMoverCorner(overlay, "TOPRIGHT")
	addMoverCorner(overlay, "BOTTOMLEFT")
	addMoverCorner(overlay, "BOTTOMRIGHT")

	local label = overlay:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	label:SetPoint("CENTER")
	label:SetText(AddOn.L.flightTimerMoveHint or "Drag to move")
	overlay.label = label

	overlay:SetScript("OnDragStart", function()
		if not flightTimerMoving then
			return
		end
		frame:StartMoving()
	end)
	overlay:SetScript("OnDragStop", function()
		frame:StopMovingOrSizing()
		local x, y = frame:GetCenter()
		if x and y then
			frame:ClearAllPoints()
			frame:SetPoint("CENTER", UIParent, "BOTTOMLEFT", x, y)
		end
		AddOn:SaveFlightTimerBarPosition()
		LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
	end)
	overlay:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(AddOn.L.flightTimerMoveHint or "Drag to move", 1, 0.82, 0)
		GameTooltip:Show()
	end)
	overlay:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)

	frame:SetMovable(true)
	flightTimerMover = overlay
	return overlay
end
--------------------------------
function AddOn:UpdateFlightTimerMover()
	local overlay = AddOn:EnsureFlightTimerMover()
	local frame = flightTimerFrame
	if not overlay or not frame then
		return
	end
	local canMove = flightTimerMoving
		and AddOn:IsFlightTimerOptionsOpen()
		and isFlightTimerBarEnabled()
		and frame:IsShown()
	if canMove then
		frame:SetFrameStrata(MOVE_STRATA)
		frame:SetToplevel(true)
		overlay:SetFrameStrata(MOVE_STRATA)
		overlay:SetFrameLevel(frame:GetFrameLevel() + 20)
		overlay.label:SetText(AddOn.L.flightTimerMoveHint or "Drag to move")
		overlay:Show()
	else
		frame:StopMovingOrSizing()
		frame:SetToplevel(false)
		frame:SetFrameStrata(BAR_STRATA)
		overlay:Hide()
	end
end
--------------------------------
function AddOn:BeginFlightTimerBarMove()
	if not isFlightTimerBarEnabled() or not AddOn:IsFlightTimerOptionsOpen() then
		return
	end
	if not flightTimerFrame or not flightTimerFrame:IsShown() then
		AddOn:RefreshFlightTimerBarPreview()
	end
	if not flightTimerFrame or not flightTimerFrame:IsShown() then
		return
	end
	if AddOn:IsFlightTimerBarAtDefaultPosition() then
		flightTimerBarPositionAtMoveStart = false
	else
		local x, y = AddOn:GetFlightTimerBarScaledCenter()
		if x and y then
			flightTimerBarPositionAtMoveStart = { x = x, y = y }
		else
			flightTimerBarPositionAtMoveStart = false
		end
	end
	flightTimerMoving = true
	AddOn:UpdateFlightTimerMover()
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:CancelFlightTimerBarMove()
	flightTimerMoving = false
	local snap = flightTimerBarPositionAtMoveStart
	flightTimerBarPositionAtMoveStart = nil
	if AddOn.db and AddOn.db.global then
		if snap == false then
			AddOn.db.global.flightTimerBarPosition = nil
		elseif type(snap) == "table" then
			AddOn.db.global.flightTimerBarPosition = { x = snap.x, y = snap.y }
		end
	end
	AddOn:PositionFlightTimerBar()
	AddOn:UpdateFlightTimerMover()
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:CaptureFlightTimerBarPositionSnapshot()
	if flightTimerBarPositionSnapshot ~= nil then
		return
	end
	local pos = AddOn.db and AddOn.db.global and AddOn.db.global.flightTimerBarPosition
	if pos and pos.x and pos.y then
		flightTimerBarPositionSnapshot = { x = pos.x, y = pos.y }
	else
		flightTimerBarPositionSnapshot = false
	end
end
--------------------------------
function AddOn:RevertFlightTimerBarPosition()
	local snap = flightTimerBarPositionSnapshot
	if AddOn.db and AddOn.db.global then
		if snap == false then
			AddOn.db.global.flightTimerBarPosition = nil
		elseif type(snap) == "table" then
			AddOn.db.global.flightTimerBarPosition = { x = snap.x, y = snap.y }
		end
	end
	AddOn:PositionFlightTimerBar()
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:LayoutFlightTimerBar()
	local frame = flightTimerFrame
	local clip = flightTimerHeaderClip
	local barFrame = flightTimerBarFrame
	if not frame or not clip or not barFrame then
		return
	end
	local barOuterHeight = BAR_HEIGHT + BAR_BORDER * 2
	local barOuterWidth = BAR_WIDTH + BAR_BORDER * 2
	barFrame:ClearAllPoints()
	barFrame:SetSize(barOuterWidth, barOuterHeight)
	local headerShown = clip:IsShown()
	local visibleHeight = NAME_HEIGHT + BAR_BORDER
	local headerHeight = headerShown and visibleHeight or 0
	local overlap = headerShown and HEADER_OVERLAP or 0
	local reveal = headerShown and (flightTimerHeaderBottomReveal or 0) or 0
	clip:ClearAllPoints()
	clip:SetPoint("BOTTOM", barFrame, "TOP", 0, -(overlap + reveal))

	local extraLeft = 0
	local extraRight = 0
	local headerW = headerShown and clip:GetWidth() or 0
	local earlyBtn = flightTimerEarlyLandingButton
	local soundBtn = flightTimerSoundButton
	local earlyY = 0
	if earlyBtn and earlyBtn:IsShown() and soundBtn and soundBtn:IsShown() then
		earlyY = ((soundBtn:GetHeight() - earlyBtn:GetHeight()) / 2)
	end
	if earlyBtn and earlyBtn:IsShown() then
		earlyBtn:ClearAllPoints()
		if headerShown then
			earlyBtn:SetPoint("BOTTOMRIGHT", clip, "TOPLEFT", 0, -visibleHeight / 2 + earlyY)
		else
			earlyBtn:SetPoint("BOTTOMRIGHT", barFrame, "TOPLEFT", -SIDE_ICON_GAP, overlap + earlyY)
		end
		extraLeft = math.max(0, headerW / 2 + earlyBtn:GetWidth() + SIDE_ICON_GAP - barOuterWidth / 2)
	end
	if soundBtn and soundBtn:IsShown() then
		soundBtn:ClearAllPoints()
		if headerShown then
			soundBtn:SetPoint("BOTTOMLEFT", clip, "TOPRIGHT", SIDE_ICON_GAP, -visibleHeight / 2)
		else
			soundBtn:SetPoint("BOTTOMLEFT", barFrame, "TOPRIGHT", SIDE_ICON_GAP, overlap)
		end
		extraRight = math.max(0, headerW / 2 + soundBtn:GetWidth() + SIDE_ICON_GAP - barOuterWidth / 2)
	end

	frame:SetSize(barOuterWidth + extraLeft + extraRight, headerHeight + barOuterHeight - overlap)
	barFrame:SetPoint("BOTTOM", frame, "BOTTOM", (extraLeft - extraRight) / 2, 0)
	local logo = flightTimerLogo
	if logo then
		logo:ClearAllPoints()
		logo:SetPoint("TOP", clip, "BOTTOM", 0, -BRAND_LOGO_GAP)
	end
end
--------------------------------
function AddOn:SizeFlightTimerHeader(name)
	local clip = flightTimerHeaderClip
	local header = flightTimerHeader
	if not clip or not header then
		return
	end
	name = name or ""
	if name == "" then
		clip:Hide()
		AddOn:LayoutFlightTimerBar()
		return
	end

	local nameText = header.nameText
	nameText:SetWidth(1024)
	nameText:SetText("M")
	local letterWidth = nameText:GetStringWidth()
	if not letterWidth or letterWidth < 1 then
		letterWidth = 8
	end
	nameText:SetText(name)
	local textWidth = nameText:GetStringWidth() or 0
	local innerWidth = math.min(BAR_WIDTH, textWidth + letterWidth * 2)
	local width = innerWidth + BAR_BORDER * 2
	local visibleHeight = NAME_HEIGHT + BAR_BORDER
	local reveal = flightTimerHeaderBottomReveal or 0
	local clipHeight = visibleHeight + reveal
	clip:SetSize(width, clipHeight)
	if reveal > 0 then
		header:SetSize(width, clipHeight)
	else
		header:SetSize(width, visibleHeight + EDGE_SIZE)
	end
	nameText:SetWidth(innerWidth)
	clip:SetVerticalScroll(0)
	clip:Show()
	AddOn:LayoutFlightTimerBar()
end
--------------------------------
function AddOn:UpdateFlightTimerEarlyLandingButton()
	local btn = flightTimerEarlyLandingButton
	local state = flightTimerState
	if state and state.earlyLandingRequested and not state.preview then
		AddOn:HideFlightTimerBar()
		return
	end
	if not btn then
		return
	end
	local hops = state and tonumber(state.numHops)
	local show = state and (state.preview or (hops and hops > 1 and UnitOnTaxi("player")))
	if show then
		btn:Show()
	else
		btn:Hide()
	end
	AddOn:LayoutFlightTimerBar()
end
--------------------------------
function AddOn:ShouldFlightTimerPlayArrivalSound()
	if AddOn.playArrivalSoundThisFlight ~= nil then
		return not not AddOn.playArrivalSoundThisFlight
	end
	local sound = AddOn.db and AddOn.db.global and AddOn.db.global.arrivalSound
	return sound ~= nil and sound ~= AddOn.NO_ARRIVAL_SOUND
end
--------------------------------
function AddOn:InitFlightTimerArrivalSound()
	local sound = AddOn.db and AddOn.db.global and AddOn.db.global.arrivalSound
	AddOn.playArrivalSoundThisFlight = sound ~= nil and sound ~= AddOn.NO_ARRIVAL_SOUND
end
--------------------------------
function AddOn:ToggleFlightTimerArrivalSound()
	AddOn.playArrivalSoundThisFlight = not AddOn:ShouldFlightTimerPlayArrivalSound()
	AddOn:UpdateFlightTimerSoundButton()
end
--------------------------------
local function showFlightTimerSoundTooltip(self)
	GameTooltip:SetOwner(self, "ANCHOR_TOP")
	GameTooltip:SetText(AddOn.L.flightTimerArrivalSound, 1, 1, 1)
	GameTooltip:AddLine(AddOn.L.flightTimerArrivalSoundTip, 0.8, 0.8, 0.8, true)
	GameTooltip:Show()
end
--------------------------------
function AddOn:UpdateFlightTimerSoundButton()
	local btn = flightTimerSoundButton
	if not btn then
		return
	end
	local clip = flightTimerHeaderClip
	local show = flightTimerFrame and flightTimerFrame:IsShown() and clip and clip:IsShown()

	if show then
		btn:Show()
		local speaker = btn.speaker
		if speaker then
			if AddOn:ShouldFlightTimerPlayArrivalSound() then
				speaker:SetTexture(SOUND_ON_TEXTURE)
			else
				speaker:SetTexture(SOUND_OFF_TEXTURE)
			end
		end
		if GameTooltip:IsOwned(btn) then
			showFlightTimerSoundTooltip(btn)
		end
	else
		btn:Hide()
	end

	AddOn:LayoutFlightTimerBar()
end
--------------------------------
function AddOn:EnsureFlightTimerBar()
	if flightTimerBar then
		return flightTimerBar
	end

	local template = BackdropTemplateMixin and "BackdropTemplate" or nil
	local frame = CreateFrame("Frame", "FlightMasterFlightTimerBar", UIParent)
	frame:SetFrameStrata(BAR_STRATA)
	frame:SetClampedToScreen(true)
	frame:EnableMouse(false)
	frame:Hide()

	local barFrame = CreateFrame("Frame", nil, frame, template)
	barFrame:SetPoint("BOTTOMLEFT", frame, "BOTTOMLEFT")
	barFrame:SetPoint("BOTTOMRIGHT", frame, "BOTTOMRIGHT")
	barFrame:EnableMouse(false)
	applyRoundedBackdrop(barFrame)
	barFrame:SetFrameLevel(frame:GetFrameLevel() + 3)

	local clip = CreateFrame("ScrollFrame", nil, frame)
	clip:EnableMouse(false)
	clip:SetFrameLevel(frame:GetFrameLevel() + 1)

	local header = CreateFrame("Frame", nil, clip, template)
	header:EnableMouse(false)
	applyRoundedBackdrop(header)
	clip:SetScrollChild(header)

	local nameText = header:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	nameText:SetPoint("TOP", header, "TOP", 0, -4)
	nameText:SetHeight(NAME_HEIGHT)
	nameText:SetJustifyH("CENTER")
	nameText:SetJustifyV("MIDDLE")
	nameText:SetWordWrap(false)
	header.nameText = nameText
	-- earlyBtn allows player to interrupt flight and land at next hop if more than one hop exists.
	local earlyBtn = CreateFrame("Button", nil, frame)
	earlyBtn:SetSize(28, 28)
	earlyBtn:SetNormalTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Up")
	earlyBtn:SetPushedTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down")
	earlyBtn:SetHighlightTexture("Interface\\Vehicles\\UI-Vehicles-Button-Exit-Down", "ADD")
	earlyBtn:SetFrameLevel(frame:GetFrameLevel() + 6)
	earlyBtn:Hide()
	earlyBtn:SetScript("OnClick", function()
		if flightTimerState and flightTimerState.preview then
			return
		end
		if TaxiRequestEarlyLanding then
			TaxiRequestEarlyLanding()
		end
		if flightTimerState then
			flightTimerState.earlyLandingRequested = true
		end
		AddOn:UpdateFlightTimerEarlyLandingButton()
	end)
	earlyBtn:SetScript("OnEnter", function(self)
		GameTooltip:SetOwner(self, "ANCHOR_TOP")
		GameTooltip:SetText(AddOn.L.flightTimerEarlyLanding, 1, 1, 1)
		GameTooltip:AddLine(AddOn.L.flightTimerEarlyLandingTip, 0.8, 0.8, 0.8, true)
		GameTooltip:Show()
	end)
	earlyBtn:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	flightTimerEarlyLandingButton = earlyBtn
	-- soundBtn allows user to enable or disable the arrival sound for the current flight only.
	local soundBtn = CreateFrame("Button", nil, frame)
	soundBtn:SetSize(20, 20)
	soundBtn:SetFrameLevel(frame:GetFrameLevel() + 6)
	soundBtn:RegisterForClicks("LeftButtonUp")
	soundBtn:SetHighlightTexture("Interface\\Buttons\\UI-Common-MouseHilight", "ADD")
	soundBtn:Hide()
	local speaker = soundBtn:CreateTexture(nil, "ARTWORK")
	speaker:SetAllPoints()
	speaker:SetTexture("Interface\\Common\\VoiceChat-Speaker")
	local speakerOn = soundBtn:CreateTexture(nil, "OVERLAY")
	speakerOn:SetAllPoints()
	speakerOn:SetTexture(SOUND_ON_TEXTURE)
	soundBtn.speaker = speakerOn
	soundBtn:SetScript("OnClick", function()
		AddOn:ToggleFlightTimerArrivalSound()
	end)
	soundBtn:SetScript("OnEnter", showFlightTimerSoundTooltip)
	soundBtn:SetScript("OnLeave", function()
		GameTooltip:Hide()
	end)
	flightTimerSoundButton = soundBtn

	local fillClip = CreateFrame("ScrollFrame", nil, barFrame)
	fillClip:SetPoint("TOPLEFT", BAR_BORDER, -BAR_BORDER)
	fillClip:SetPoint("BOTTOMLEFT", BAR_BORDER, BAR_BORDER)
	fillClip:SetWidth(0.001)
	fillClip:EnableMouse(false)

	local fillChild = CreateFrame("Frame", nil, fillClip)
	fillChild:SetSize(BAR_WIDTH, BAR_HEIGHT)
	fillClip:SetScrollChild(fillChild)

	local fill = fillChild:CreateTexture(nil, "ARTWORK")
	fill:SetAllPoints()
	fill:SetHorizTile(false)
	fill:SetTexture(BAR_TEXTURES.blizzard)
	fillClip:SetFrameLevel(barFrame:GetFrameLevel() + 1)

	local textFrame = CreateFrame("Frame", nil, barFrame)
	textFrame:SetAllPoints()
	textFrame:EnableMouse(false)
	textFrame:SetFrameLevel(barFrame:GetFrameLevel() + 5)

	local text = textFrame:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
	text:SetPoint("CENTER")
	text:SetJustifyH("CENTER")
	barFrame.timeText = text

	frame:SetScript("OnUpdate", function(_, dt)
		AddOn:UpdateFlightTimerBar(dt)
	end)
	frame:SetScript("OnEvent", function()
		AddOn:PositionFlightTimerBar()
	end)
	frame:RegisterEvent("DISPLAY_SIZE_CHANGED")
	frame:RegisterEvent("UI_SCALE_CHANGED")

	local logo = CreateFrame("Frame", nil, frame)
	logo:SetSize(BRAND_LOGO_SIZE, BRAND_LOGO_SIZE)
	logo:SetFrameLevel(frame:GetFrameLevel() + 4)
	logo:EnableMouse(false)
	logo:SetAlpha(0)
	logo:Hide()
	local logoTex = logo:CreateTexture(nil, "ARTWORK")
	logoTex:SetAllPoints()
	logoTex:SetTexture(BRAND_LOGO_TEXTURE)
	flightTimerLogo = logo

	flightTimerFrame = frame
	flightTimerHeaderClip = clip
	flightTimerHeader = header
	flightTimerBarFrame = barFrame
	flightTimerBar = fillClip
	flightTimerFill = fill
	AddOn:LayoutFlightTimerBar()
	AddOn:PositionFlightTimerBar()
	AddOn:ApplyFlightTimerBarStyle(1)
	return fillClip
end
--------------------------------
function AddOn:ShowFlightCancelledMessage()
	local msg = AddOn.L.flightTimerCancelled or "Flight Cancelled"
	pcall(UIParentLoadAddOn, "Blizzard_CombatText")
	local f = flightCancelledFloater
	if not f then
		f = CreateFrame("Frame", nil, UIParent)
		f:SetSize(600, 48)
		f:SetFrameStrata("HIGH")
		f:SetFrameLevel(100)
		local fs = f:CreateFontString(nil, "OVERLAY")
		fs:SetFontObject(CombatTextFont or GameFontNormalHuge)
		fs:SetAllPoints()
		fs:SetTextColor(1, 1, 0)
		f.text = fs
		flightCancelledFloater = f
	end
	f.text:SetText(msg)
	local cx, cy = UIParent:GetCenter()
	f.startX = cx or 0
	f.startY = cy or 0
	f.elapsed = 0
	f:ClearAllPoints()
	f:SetPoint("CENTER", UIParent, "BOTTOMLEFT", f.startX, f.startY)
	f:SetAlpha(1)
	f:Show()
	f:SetScript("OnUpdate", function(self, dt)
		self.elapsed = (self.elapsed or 0) + dt
		local duration = 1.8
		if self.elapsed >= duration then
			self:Hide()
			self:SetScript("OnUpdate", nil)
			return
		end
		self:ClearAllPoints()
		self:SetPoint("CENTER", UIParent, "BOTTOMLEFT", self.startX, self.startY + 80 * self.elapsed)
		if self.elapsed > duration * 0.45 then
			self:SetAlpha(1 - (self.elapsed - duration * 0.45) / (duration * 0.55))
		end
	end)
end
--------------------------------
function AddOn:HideFlightTimerBar()
	local cancelled = flightTimerState and flightTimerState.earlyLandingRequested and not flightTimerState.preview
	if flightTimerFrame then
		flightTimerFrame:StopMovingOrSizing()
		flightTimerFrame:SetAlpha(1)
		flightTimerFrame:Hide()
	end
	if flightTimerBarFrame then
		flightTimerBarFrame:SetAlpha(1)
		flightTimerBarFrame:Show()
	end
	if flightTimerLogo then
		flightTimerLogo:SetAlpha(0)
		flightTimerLogo:Hide()
	end
	flightTimerHeaderBottomReveal = 0
	if flightTimerMover then
		flightTimerMover:Hide()
	end
	flightTimerState = nil
	if cancelled then
		AddOn:ShowFlightCancelledMessage()
	end
	restoreStockVehicleLeaveButton()
end
--------------------------------
function AddOn:StartFlightTimerBar(
	originID,
	destID,
	duration,
	destName,
	estimated,
	elapsedAlready,
	arrivalClock,
	numHops,
	known
)
	if not isFlightTimerBarEnabled() then
		AddOn:HideFlightTimerBar()
		return
	end
	elapsedAlready = tonumber(elapsedAlready) or 0
	if elapsedAlready < 0 then
		elapsedAlready = 0
	end

	duration = duration or 0

	if type(arrivalClock) ~= "string" or arrivalClock == "" then
		arrivalClock = AddOn:FormatArrivalClock(math.max(0, (duration or 0) - elapsedAlready))
	end
	flightTimerState = {
		startTime = GetTime() - elapsedAlready,
		duration = duration,
		originID = originID,
		destID = destID,
		destName = displayTaxiName(destName),
		displayedElapsed = math.min(elapsedAlready, duration),
		estimated = not not estimated,
		arrivalClock = arrivalClock,
		numHops = tonumber(numHops),
		known = known,
	}

	AddOn:EnsureFlightTimerBar()
	AddOn:InitFlightTimerArrivalSound()
	if flightTimerBarFrame then
		flightTimerBarFrame:SetAlpha(1)
		flightTimerBarFrame:Show()
	end
	flightTimerHeaderBottomReveal = 0
	flightTimerFrame:SetAlpha(1)
	AddOn:SizeFlightTimerHeader(flightTimerState.destName)
	AddOn:PositionFlightTimerBar()
	AddOn:ApplyFlightTimerBarStyle(1)
	flightTimerFrame:Show()
	AddOn:UpdateFlightTimerBar(0)
	AddOn:UpdateFlightTimerMover()
	AddOn:UpdateFlightTimerEarlyLandingButton()
	AddOn:UpdateFlightTimerSoundButton()
	hookStockVehicleLeaveButton()
	hideStockVehicleLeaveButton()
end
--------------------------------
-- Learning fade only when there is no usable duration. Reverse-time and
-- hop-sum ≈ values keep the countdown; unknown forward path does not fade.
local function isLearningFlightTimerState(state)
	if not state or state.preview then
		return false
	end
	local duration = tonumber(state.duration)
	if duration and duration >= 1 then
		return false
	end
	return true
end
--------------------------------
function AddOn:RequestFlightTimerEarlyLanding()
	local state = flightTimerState
	if state then
		state.earlyLandingRequested = true
		if AddOn.UpdateFlightTimerEarlyLandingButton then
			AddOn:UpdateFlightTimerEarlyLandingButton()
		end
	end
	local snap = flightTimerLiveSnapshot
	if snap and snap.state then
		snap.state.earlyLandingRequested = true
	end
end
--------------------------------
local function setHeaderBottomBorderReveal(reveal)
	reveal = reveal or 0
	if reveal < 0 then
		reveal = 0
	elseif reveal > HEADER_BOTTOM_REVEAL then
		reveal = HEADER_BOTTOM_REVEAL
	end
	if flightTimerHeaderBottomReveal == reveal then
		return
	end
	flightTimerHeaderBottomReveal = reveal
	local clip = flightTimerHeaderClip
	local header = flightTimerHeader
	if clip and clip:IsShown() then
		local visibleHeight = NAME_HEIGHT + BAR_BORDER
		local clipHeight = visibleHeight + reveal
		clip:SetHeight(clipHeight)
		if header then
			if reveal > 0 then
				header:SetHeight(clipHeight)
			else
				header:SetHeight(visibleHeight + EDGE_SIZE)
			end
		end
		AddOn:LayoutFlightTimerBar()
	end
end
--------------------------------
local function setBrandLogoAlpha(alpha)
	local logo = flightTimerLogo
	if not logo then
		return
	end
	if not alpha or alpha <= 0 then
		logo:SetAlpha(0)
		logo:Hide()
		return
	end
	if alpha > 1 then
		alpha = 1
	end
	logo:SetAlpha(alpha)
	logo:Show()
end
--------------------------------
local function setTimerBarShown(shown)
	local barFrame = flightTimerBarFrame
	if not barFrame then
		return
	end
	if shown then
		setHeaderBottomBorderReveal(0)
		barFrame:SetAlpha(1)
		barFrame:Show()
		setBrandLogoAlpha(0)
	else
		setHeaderBottomBorderReveal(HEADER_BOTTOM_REVEAL)
		barFrame:SetAlpha(0)
		barFrame:Hide()
	end
end
--------------------------------
local function applyLearningFlightTimerFade(state)
	local barFrame = flightTimerBarFrame
	if not barFrame then
		return
	end
	if not isLearningFlightTimerState(state) then
		setTimerBarShown(true)
		return
	end
	local flightElapsed = GetTime() - (state.startTime or GetTime())
	if flightElapsed < 0 then
		flightElapsed = 0
	end
	if flightElapsed <= LEARNING_FADE_DELAY then
		setTimerBarShown(true)
		return
	end
	setHeaderBottomBorderReveal(HEADER_BOTTOM_REVEAL)
	local fadeElapsed = flightElapsed - LEARNING_FADE_DELAY
	if fadeElapsed >= LEARNING_FADE_DURATION then
		setTimerBarShown(false)
		local logoElapsed = fadeElapsed - LEARNING_FADE_DURATION
		if logoElapsed >= BRAND_LOGO_FADE_DURATION then
			setBrandLogoAlpha(1)
		else
			setBrandLogoAlpha(logoElapsed / BRAND_LOGO_FADE_DURATION)
		end
		return
	end
	setBrandLogoAlpha(0)
	if not barFrame:IsShown() then
		barFrame:Show()
	end
	barFrame:SetAlpha(1 - fadeElapsed / LEARNING_FADE_DURATION)
end
--------------------------------
function AddOn:UpdateFlightTimerBar(dt)
	local bar = flightTimerBar
	local fill = flightTimerFill
	local state = flightTimerState
	local frame = flightTimerFrame
	if not bar or not fill or not frame or not state or not frame:IsShown() then
		return
	end
	if not isFlightTimerBarEnabled() then
		AddOn:HideFlightTimerBar()
		return
	end
	if state.earlyLandingRequested then
		AddOn:HideFlightTimerBar()
		return
	end

	local duration = state.duration
	if state.known and (not duration or duration < 1) then
		AddOn:HideFlightTimerBar()
		return
	end
	dt = dt or 0
	if state.preview then
		dt = 0
	end
	local elapsed = GetTime() - state.startTime
	if elapsed < 0 then
		elapsed = 0
	end
	if duration and duration > 0 and elapsed > duration then
		elapsed = duration
	elseif not duration or duration <= 0 then
		elapsed = 0
	end
	state.displayedElapsed = state.displayedElapsed or 0
	if state.displayedElapsed > elapsed then
		state.displayedElapsed = elapsed
	else
		local factor = 1 - math.exp(-dt * FILL_SMOOTHING)
		state.displayedElapsed = state.displayedElapsed + (elapsed - state.displayedElapsed) * factor
	end

	local pct = 0
	if duration and duration > 0 then
		pct = state.displayedElapsed / duration
		if pct < 0 then
			pct = 0
		elseif pct > 1 then
			pct = 1
		end
	end
	bar:SetWidth(math.max(0.001, BAR_WIDTH * pct))

	local remaining = math.max(0, (duration or 0) - elapsed)
	local timeText = flightTimerBarFrame and flightTimerBarFrame.timeText
	local style = AddOn:GetFlightTimerBarStyle()
	if timeText then
		if isLearningFlightTimerState(state) then
			timeText:SetText(L.learningFlightTime)
		elseif style.timeDisplay == "arrival" and (state.known or state.estimated) then
			if not state.arrivalLabel then
				local clock = state.arrivalClock or AddOn:FormatArrivalClock(duration)
				state.arrivalClock = clock
				if state.estimated then
					state.arrivalLabel = string.format(L.flightTimerArrivesAtEstimated, clock)
				else
					state.arrivalLabel = string.format(L.flightTimerArrivesAt, clock)
				end
			end
			if timeText:GetText() ~= state.arrivalLabel then
				timeText:SetText(state.arrivalLabel)
			end
		elseif state.estimated and duration and duration >= 1 then
			timeText:SetText(AddOn:FormatEstimatedFlightTime(remaining))
		else
			timeText:SetText(AddOn:FormatFlightTime(remaining))
		end
	end
	if style.colorMode == "remaining" then
		fill:SetVertexColor(remainingFillColor(1 - pct))
	elseif timeText then
		local c = style.timeText
		timeText:SetTextColor(c[1], c[2], c[3], c[4] or 1)
	end
	applyLearningFlightTimerFade(state)
end
--------------------------------
local PREVIEW_DURATION = 90
local PREVIEW_ELAPSED = 36
--------------------------------
function AddOn:IsFlightTimerOptionsOpen()
	local dialog = LibStub("AceConfigDialog-3.0", true)
	if not dialog then
		return false
	end
	local standalone = dialog.OpenFrames and dialog.OpenFrames[AddOn.name]
	if standalone then
		local closing = dialog.frame and dialog.frame.closing and dialog.frame.closing[AddOn.name]
		if not closing then
			return true
		end
	end
	local groups = dialog.BlizOptions and dialog.BlizOptions[AddOn.name]
	if groups then
		for _, group in pairs(groups) do
			local frame = group.frame
			if frame and frame:IsVisible() then
				return true
			end
		end
	end
	return false
end
--------------------------------
local function copyFlightTimerState(state)
	if type(state) ~= "table" then
		return nil
	end
	local copy = {}
	for key, value in pairs(state) do
		copy[key] = value
	end
	return copy
end
--------------------------------
local function captureFlightTimerLiveState()
	local state = flightTimerState
	if not state or state.preview then
		return
	end
	flightTimerLiveSnapshot = {
		state = copyFlightTimerState(state),
		playSound = AddOn.playArrivalSoundThisFlight,
	}
end
--------------------------------
local function restoreFlightTimerLiveState()
	local snap = flightTimerLiveSnapshot
	flightTimerLiveSnapshot = nil
	if not snap or type(snap.state) ~= "table" then
		return false
	end
	local s = snap.state
	if s.earlyLandingRequested or not UnitOnTaxi("player") then
		return false
	end
	local elapsed = GetTime() - (s.startTime or GetTime())
	if elapsed < 0 then
		elapsed = 0
	end
	AddOn:StartFlightTimerBar(
		s.originID,
		s.destID,
		s.duration,
		s.destName,
		s.estimated,
		elapsed,
		nil,
		s.numHops,
		s.known
	)
	if snap.playSound ~= nil then
		AddOn.playArrivalSoundThisFlight = snap.playSound
		if AddOn.UpdateFlightTimerSoundButton then
			AddOn:UpdateFlightTimerSoundButton()
		end
	end
	return flightTimerState and not flightTimerState.preview
end
--------------------------------
function AddOn:OnFlightTimerOptionsClosed()
	if AddOn:IsFlightTimerOptionsOpen() then
		AddOn:UpdateFlightTimerMover()
		return
	end
	flightTimerMoving = false
	flightTimerBarPositionSnapshot = nil
	if AddOn.ClearFlightTimerBarStyleSnapshot then
		AddOn:ClearFlightTimerBarStyleSnapshot()
	end
	if restoreFlightTimerLiveState() then
		AddOn:UpdateFlightTimerMover()
		return
	end
	-- AceConfigDialog:CloseAll runs on ESC (CloseSpecialWindows). Only the
	-- options preview may hide; a live flight timer must stay on screen.
	if flightTimerState and flightTimerState.preview then
		AddOn:HideFlightTimerBar()
	end
	AddOn:UpdateFlightTimerMover()
end
--------------------------------
function AddOn:RefreshFlightTimerBarPreview()
	if AddOn:IsFlightTimerOptionsOpen() then
		AddOn:CaptureFlightTimerBarPositionSnapshot()
		if AddOn.CaptureFlightTimerBarStyleSnapshot then
			AddOn:CaptureFlightTimerBarStyleSnapshot()
		end
		captureFlightTimerLiveState()
	else
		if flightTimerState and not flightTimerState.preview then
			AddOn:UpdateFlightTimerMover()
			return
		end
		if flightTimerState and flightTimerState.preview then
			AddOn:HideFlightTimerBar()
		end
		AddOn:UpdateFlightTimerMover()
		return
	end
	if not isFlightTimerBarEnabled() then
		if flightTimerState and flightTimerState.preview then
			AddOn:HideFlightTimerBar()
		end
		AddOn:UpdateFlightTimerMover()
		return
	end
	if flightTimerState and flightTimerState.preview and flightTimerFrame and flightTimerFrame:IsShown() then
		AddOn:ApplyFlightTimerBarStyle(1 - PREVIEW_ELAPSED / PREVIEW_DURATION)
		AddOn:UpdateFlightTimerBar(0)
		AddOn:UpdateFlightTimerMover()
		return
	end
	local destName = AddOn.L.flightTimerPreviewDest or "Gadgetzan"
	flightTimerState = {
		preview = true,
		startTime = GetTime() - PREVIEW_ELAPSED,
		duration = PREVIEW_DURATION,
		destName = destName,
		displayedElapsed = PREVIEW_ELAPSED,
		estimated = false,
		arrivalClock = AddOn:FormatArrivalClock(PREVIEW_DURATION - PREVIEW_ELAPSED),
		arrivalLabel = nil,
		known = true,
	}
	AddOn:EnsureFlightTimerBar()
	AddOn:InitFlightTimerArrivalSound()
	setTimerBarShown(true)
	flightTimerFrame:SetAlpha(1)
	AddOn:SizeFlightTimerHeader(destName)
	AddOn:PositionFlightTimerBar()
	AddOn:ApplyFlightTimerBarStyle(1 - PREVIEW_ELAPSED / PREVIEW_DURATION)
	flightTimerFrame:Show()
	AddOn:UpdateFlightTimerBar(0)
	AddOn:UpdateFlightTimerMover()
	AddOn:UpdateFlightTimerEarlyLandingButton()
	AddOn:UpdateFlightTimerSoundButton()
end
--------------------------------
function AddOn:InitTaxiTimer()
	hookStockVehicleLeaveButton()
	AddOn:AddMessageHandler(
		AddOn.Message.TAXI_START,
		function(originID, destID, duration, destName, estimated, arrivalClock, numHops, known)
			local snap = flightTimerLiveSnapshot
			if snap and snap.state and snap.state.originID == originID and snap.state.destID == destID then
				return
			end
			local state = flightTimerState
			if state and not state.preview and state.originID == originID and state.destID == destID then
				return
			end
			AddOn:StartFlightTimerBar(
				originID,
				destID,
				duration,
				destName,
				estimated,
				nil,
				arrivalClock,
				numHops,
				known
			)
			if AddOn:IsFlightTimerOptionsOpen() then
				AddOn:RefreshFlightTimerBarPreview()
			end
		end
	)
	AddOn:AddMessageHandler(AddOn.Message.TAXI_END, function()
		flightTimerLiveSnapshot = nil
		AddOn:HideFlightTimerBar()
		AddOn:RefreshFlightTimerBarPreview()
	end)
	local AceConfigDialog = LibStub("AceConfigDialog-3.0", true)
	if AceConfigDialog then
		hooksecurefunc(AceConfigDialog, "Close", function(_, appName)
			if appName == AddOn.name then
				AddOn:OnFlightTimerOptionsClosed()
			end
		end)
		hooksecurefunc(AceConfigDialog, "CloseAll", function()
			AddOn:OnFlightTimerOptionsClosed()
		end)
		hooksecurefunc(AceConfigDialog, "Open", function(_, appName)
			if appName == AddOn.name then
				AddOn:RefreshFlightTimerBarPreview()
			end
		end)
		local groups = AceConfigDialog.BlizOptions and AceConfigDialog.BlizOptions[AddOn.name]
		if groups then
			for _, group in pairs(groups) do
				local frame = group.frame
				if frame and not frame._flightMasterPreviewHooked then
					frame._flightMasterPreviewHooked = true
					frame:HookScript("OnShow", function()
						AddOn:RefreshFlightTimerBarPreview()
					end)
					frame:HookScript("OnHide", function()
						AddOn:OnFlightTimerOptionsClosed()
					end)
				end
			end
		end
	end
	AddOn:RestoreInFlightSession()
end
