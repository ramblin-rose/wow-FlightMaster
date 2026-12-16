-- AceConfig options UI. Saved settings live in Settings.lua; slash in Slash.lua.
local AddOn = _G[select(1, ...)]
local L = AddOn.L

local optn = 0
local function optIndex()
	optn = optn + 1
	return optn
end

local addingArrivalSound
local draftArrivalSoundName = ""
local draftArrivalSoundFileID = ""
local playButtonWidget, saveButtonWidget

local function customSoundKey(id)
	return AddOn:CustomArrivalSoundKey(id)
end
--------------------------------
local function parseCustomSoundId(key)
	return AddOn:ParseCustomArrivalSoundId(key)
end
--------------------------------
local function sanitizeArrivalSoundName(name)
	return AddOn:SanitizeArrivalSoundName(name)
end
--------------------------------
local function validFileDataID(fileID)
	return AddOn:ValidArrivalSoundFileID(fileID)
end
--------------------------------
local function draftArrivalFileID()
	local raw = strtrim(draftArrivalSoundFileID or "")
	if not raw:match("^%d+$") then
		return nil
	end
	return validFileDataID(raw)
end
--------------------------------
local function syncAddSoundButtons()
	local hasFileID = draftArrivalFileID() ~= nil
	if playButtonWidget then
		playButtonWidget:SetDisabled(not hasFileID)
	end
	if saveButtonWidget then
		local name = sanitizeArrivalSoundName(draftArrivalSoundName)
		saveButtonWidget:SetDisabled(name == "" or not hasFileID)
	end
end
--------------------------------
do
	local AceGUI = LibStub("AceGUI-3.0")

	local function EditBox_OnEnter(frame)
		frame.obj:Fire("OnEnter")
	end
	local function EditBox_OnLeave(frame)
		frame.obj:Fire("OnLeave")
	end
	local function EditBox_OnEscapePressed(frame)
		AceGUI:ClearFocus()
	end
	local function EditBox_OnEnterPressed(frame)
		frame.obj:Fire("OnEnterPressed", frame:GetText())
	end
	local function EditBox_OnTextChanged(frame)
		local self = frame.obj
		local value = frame:GetText()
		if tostring(value) ~= tostring(self.lasttext) then
			self.lasttext = value
			self:Fire("OnTextChanged", value)
		end
	end
	local function EditBox_OnFocusGained(frame)
		AceGUI:SetFocus(frame.obj)
	end

	AceGUI:RegisterWidgetType("FMEditBox", function()
		local num = AceGUI:GetNextWidgetNum("FMEditBox")
		local frame = CreateFrame("Frame", nil, UIParent)
		frame:Hide()

		local editbox = CreateFrame("EditBox", "AceGUI-3.0FMEditBox" .. num, frame, "InputBoxTemplate")
		editbox:SetAutoFocus(false)
		editbox:SetFontObject(ChatFontNormal)
		editbox:SetScript("OnEnter", EditBox_OnEnter)
		editbox:SetScript("OnLeave", EditBox_OnLeave)
		editbox:SetScript("OnEscapePressed", EditBox_OnEscapePressed)
		editbox:SetScript("OnEnterPressed", EditBox_OnEnterPressed)
		editbox:SetScript("OnTextChanged", EditBox_OnTextChanged)
		editbox:SetScript("OnEditFocusGained", EditBox_OnFocusGained)
		editbox:SetTextInsets(0, 0, 3, 3)
		editbox:SetMaxLetters(256)
		editbox:SetPoint("BOTTOMLEFT", 6, 0)
		editbox:SetPoint("BOTTOMRIGHT")
		editbox:SetHeight(19)

		local label = frame:CreateFontString(nil, "OVERLAY", "GameFontNormalSmall")
		label:SetPoint("TOPLEFT", 0, -2)
		label:SetPoint("TOPRIGHT", 0, -2)
		label:SetJustifyH("LEFT")
		label:SetHeight(18)

		local widget = {
			alignoffset = 30,
			editbox = editbox,
			label = label,
			frame = frame,
			type = "FMEditBox",
		}

		function widget:OnAcquire()
			self:SetWidth(200)
			self:SetDisabled(false)
			self:SetLabel()
			self:SetText()
			self:SetMaxLetters(0)
			self.fmField = nil
			self:SetCallback("OnTextChanged", function(w, _, text)
				if w.fmField == "name" then
					draftArrivalSoundName = sanitizeArrivalSoundName(text)
				elseif w.fmField == "fileID" then
					draftArrivalSoundFileID = strtrim(text or "")
				else
					return
				end
				syncAddSoundButtons()
			end)
		end

		function widget:OnRelease()
			self:ClearFocus()
			self.fmField = nil
		end

		function widget:SetCustomData(field)
			self.fmField = field
		end

		function widget:SetDisabled(disabled)
			self.disabled = disabled
			if disabled then
				self.editbox:EnableMouse(false)
				self.editbox:ClearFocus()
				self.editbox:SetTextColor(0.5, 0.5, 0.5)
				self.label:SetTextColor(0.5, 0.5, 0.5)
			else
				self.editbox:EnableMouse(true)
				self.editbox:SetTextColor(1, 1, 1)
				self.label:SetTextColor(1, 0.82, 0)
			end
		end

		function widget:SetText(text)
			self.lasttext = text or ""
			self.editbox:SetText(text or "")
			self.editbox:SetCursorPosition(0)
		end

		function widget:GetText()
			return self.editbox:GetText()
		end

		function widget:SetLabel(text)
			if text and text ~= "" then
				self.label:SetText(text)
				self.label:Show()
				self.editbox:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 7, -18)
				self:SetHeight(44)
				self.alignoffset = 30
			else
				self.label:SetText("")
				self.label:Hide()
				self.editbox:SetPoint("TOPLEFT", self.frame, "TOPLEFT", 7, 0)
				self:SetHeight(26)
				self.alignoffset = 12
			end
		end

		function widget:SetMaxLetters(num)
			self.editbox:SetMaxLetters(num or 0)
		end

		function widget:ClearFocus()
			self.editbox:ClearFocus()
		end

		function widget:SetFocus()
			self.editbox:SetFocus()
		end

		editbox.obj = widget
		return AceGUI:RegisterAsWidget(widget)
	end, 1)

	AceGUI:RegisterWidgetType("FMButton", function()
		local name = "AceGUI30FMButton" .. AceGUI:GetNextWidgetNum("FMButton")
		local frame = CreateFrame("Button", name, UIParent, "UIPanelButtonTemplate")
		frame:Hide()
		frame:EnableMouse(true)
		frame:SetScript("OnClick", function(btn, ...)
			AceGUI:ClearFocus()
			PlaySound(852)
			btn.obj:Fire("OnClick", ...)
		end)
		frame:SetScript("OnEnter", function(btn)
			btn.obj:Fire("OnEnter")
		end)
		frame:SetScript("OnLeave", function(btn)
			btn.obj:Fire("OnLeave")
		end)

		local text = frame:GetFontString()
		text:ClearAllPoints()
		text:SetPoint("TOPLEFT", 15, -1)
		text:SetPoint("BOTTOMRIGHT", -15, 1)
		text:SetJustifyV("MIDDLE")

		local widget = {
			text = text,
			frame = frame,
			type = "FMButton",
		}

		function widget:OnAcquire()
			self:SetHeight(24)
			self:SetWidth(200)
			self:SetDisabled(false)
			self:SetText()
			self.fmKind = nil
		end

		function widget:OnRelease()
			if playButtonWidget == self then
				playButtonWidget = nil
			end
			if saveButtonWidget == self then
				saveButtonWidget = nil
			end
			self.fmKind = nil
		end

		function widget:SetCustomData(kind)
			self.fmKind = kind
			if kind == "play" then
				playButtonWidget = self
			elseif kind == "save" then
				saveButtonWidget = self
			end
			syncAddSoundButtons()
		end

		function widget:SetText(value)
			self.text:SetText(value)
		end

		function widget:SetDisabled(disabled)
			self.disabled = disabled
			if disabled then
				self.frame:Disable()
			else
				self.frame:Enable()
			end
		end

		return AceGUI:RegisterAsWidget(widget)
	end, 1)
end
--------------------------------
local options = {
	name = L.addOnName,

	type = "group",
	args = {
		desc = {
			order = optIndex(),
			type = "description",
			name = GAME_VERSION_LABEL .. " " .. AddOn.String.SemVer,
			image = "Interface\\AddOns\\FlightMaster\\assets\\icon.tga",
			imageWidth = 32,
			imageHeight = 32,
		},
		div1 = {
			order = optIndex(),
			type = "header",
			name = "",
		},
		enable = {
			order = optIndex(),
			name = ENABLE,
			desc = L.configEnableDesc,
			type = "toggle",

			set = function(info, val)
				AddOn:SetEnabled(val)
			end,
			get = function(info)
				return AddOn:GetEnabled()
			end,
		},
		showUnknownFlightMasters = {
			order = optIndex(),
			name = L.configShowUnknown,
			desc = L.configShowUnknownDesc,
			type = "toggle",

			set = function(info, val)
				AddOn:SetShowUnknownFlightMasters(val)
			end,
			get = function(info)
				return AddOn:GetShowUnknownFlightMasters()
			end,
		},
		poiPinDimension = {
			order = optIndex(),
			name = L.configPOIName,
			desc = L.configPOIDesc,
			type = "range",
			min = 8,
			max = 24,
			step = 1,
			set = function(info, val)
				AddOn:SetPoiDimension(val)
			end,
			get = function(info)
				return AddOn:GetPoiDimension()
			end,
		},
		autoCancelShapeShift = {
			order = optIndex(),
			name = L.configAutoCancelShapeShift,
			desc = L.configAutoCancelShapeShiftDesc,
			type = "toggle",
			width = "double",
			set = function(info, val)
				AddOn:SetAutoCancelShapeShift(val)
			end,
			get = function(info)
				return AddOn:GetAutoCancelShapeShift()
			end,
		},
		showSmoothRoutes = {
			order = optIndex(),
			name = L.configShowSmoothRoutes,
			desc = L.configShowSmoothRoutesDesc,
			type = "toggle",
			width = "double",
			set = function(info, val)
				AddOn:SetShowSmoothRoutes(val)
			end,
			get = function(info)
				return AddOn:GetShowSmoothRoutes()
			end,
		},
		dataSharing = {
			order = optIndex(),
			name = L.configDataSharing,
			desc = L.configDataSharingDesc,
			type = "toggle",
			width = "double",
			disabled = function()
				return not AddOn:GetEnabled()
			end,
			set = function(info, val)
				AddOn:SetDataSharing(val)
			end,
			get = function(info)
				return AddOn:GetDataSharing()
			end,
		},
		arrival = {
			order = optIndex(),
			type = "group",
			inline = true,
			name = "Arrival Notification",
			args = {
				arrivalSound = {
					order = optIndex(),
					name = L.configArrivalSound,
					desc = "",
					type = "select",
					values = function()
						return AddOn:GetArrivalSoundValues()
					end,
					sorting = function()
						return AddOn:GetArrivalSoundSorting()
					end,
					set = function(info, val)
						if val == AddOn.ADD_ARRIVAL_SOUND then
							addingArrivalSound = true
							draftArrivalSoundName = ""
							draftArrivalSoundFileID = ""
							return
						end
						addingArrivalSound = false
						AddOn:SetArrivalSound(val)
						AddOn:PlayArrivalSound()
					end,
					get = function(info)
						if addingArrivalSound then
							return AddOn.ADD_ARRIVAL_SOUND
						end
						return AddOn:GetArrivalSound()
					end,
				},
				arrivalSoundName = {
					order = optIndex(),
					name = L.configArrivalSoundName,
					type = "input",
					dialogControl = "FMEditBox",
					arg = "name",
					width = "normal",
					hidden = function()
						return not addingArrivalSound
					end,
					get = function()
						return draftArrivalSoundName
					end,
					validate = function(info, val)
						if sanitizeArrivalSoundName(val) == "" then
							return L.configArrivalSoundNameInvalid
						end
						return true
					end,
					set = function(info, val)
						draftArrivalSoundName = sanitizeArrivalSoundName(val)
						syncAddSoundButtons()
					end,
				},
				arrivalSoundFileID = {
					order = optIndex(),
					name = L.configArrivalSoundFileID,
					desc = L.configArrivalSoundFileIDDesc,
					type = "input",
					dialogControl = "FMEditBox",
					arg = "fileID",
					width = "normal",
					hidden = function()
						return not addingArrivalSound
					end,
					get = function()
						return draftArrivalSoundFileID
					end,
					validate = function(info, val)
						if type(val) ~= "string" then
							return L.configArrivalSoundFileIDInvalid
						end
						val = strtrim(val)
						if val == "" then
							return true
						end
						if not val:match("^%d+$") then
							return L.configArrivalSoundFileIDInvalid
						end
						if not validFileDataID(val) then
							return L.configArrivalSoundFileIDInvalid
						end
						return true
					end,
					set = function(info, val)
						draftArrivalSoundFileID = strtrim(val or "")
						syncAddSoundButtons()
					end,
				},
				arrivalSoundPlay = {
					order = optIndex(),
					name = L.configArrivalSoundPlay,
					type = "execute",
					dialogControl = "FMButton",
					arg = "play",
					width = "half",
					hidden = function()
						return not addingArrivalSound
					end,
					disabled = function()
						return draftArrivalFileID() == nil
					end,
					func = function()
						local id = draftArrivalFileID()
						if not id then
							return
						end
						local played = PlaySoundFile(id, AddOn.DEFAULT_SOUND_CHANNEL)
						if not played then
							AddOn:Print(L.configArrivalSoundFileIDMissing)
						end
					end,
				},
				arrivalSoundSave = {
					order = optIndex(),
					name = L.configArrivalSoundSave,
					type = "execute",
					dialogControl = "FMButton",
					arg = "save",
					width = "half",
					hidden = function()
						return not addingArrivalSound
					end,
					disabled = function()
						return sanitizeArrivalSoundName(draftArrivalSoundName) == "" or draftArrivalFileID() == nil
					end,
					func = function()
						local id = AddOn:AddCustomArrivalSound(draftArrivalSoundName, draftArrivalSoundFileID)
						if not id then
							return
						end
						addingArrivalSound = false
						draftArrivalSoundName = ""
						draftArrivalSoundFileID = ""
						AddOn:SetArrivalSound(customSoundKey(id))
						AddOn:PlayArrivalSound()
						LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
					end,
				},
				arrivalSoundRemove = {
					order = optIndex(),
					name = L.configArrivalSoundRemove,
					type = "execute",
					width = "half",
					hidden = function()
						if addingArrivalSound then
							return true
						end
						return parseCustomSoundId(AddOn:GetArrivalSound()) == nil
					end,
					func = function()
						AddOn:RemoveCustomArrivalSound(AddOn:GetArrivalSound())
						LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
					end,
				},
			},
		},
		flightTimes = {
			order = optIndex(),
			type = "group",
			inline = true,
			name = L.configFlightTimes,
			args = {
				enabled = {
					order = 1,
					name = L.configShowFlightTimes,
					desc = L.configShowFlightTimesDesc,
					type = "toggle",
					width = "double",
					disabled = function()
						return not AddOn:GetEnabled()
					end,
					set = function(info, val)
						AddOn:SetShowFlightTimes(val)
					end,
					get = function(info)
						return AddOn:GetShowFlightTimes()
					end,
				},
				barAppearance = {
					order = 3,
					type = "header",
					name = L.configFlightTimerBarAppearance,
				},
				barTimeDisplay = {
					order = 3.5,
					name = L.configFlightTimerBarTimeDisplay,
					desc = L.configFlightTimerBarTimeDisplayDesc,
					type = "select",
					values = {
						remaining = L.configFlightTimerBarDisplayRemaining,
						arrival = L.configFlightTimerBarDisplayArrival,
					},
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, val)
						AddOn:SetFlightTimerBarStyleValue("timeDisplay", val)
					end,
					get = function(info)
						return AddOn:GetFlightTimerBarStyle().timeDisplay
					end,
				},
				barColorMode = {
					order = 4,
					name = L.configFlightTimerBarColorMode,
					desc = L.configFlightTimerBarColorModeDesc,
					type = "select",
					values = {
						solid = L.configFlightTimerBarModeSolid,
						gradient = L.configFlightTimerBarModeGradient,
						remaining = L.configFlightTimerBarModeRemaining,
					},
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, val)
						AddOn:SetFlightTimerBarStyleValue("colorMode", val)
					end,
					get = function(info)
						return AddOn:GetFlightTimerBarStyle().colorMode
					end,
				},
				barColor = {
					order = 5,
					name = L.configFlightTimerBarColor,
					type = "color",
					hasAlpha = true,
					hidden = function()
						return AddOn:GetFlightTimerBarStyle().colorMode ~= "solid"
					end,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("bar", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().bar
						return c[1], c[2], c[3], c[4]
					end,
				},
				barGradientFrom = {
					order = 6,
					name = L.configFlightTimerBarGradientFrom,
					type = "color",
					hasAlpha = true,
					hidden = function()
						return AddOn:GetFlightTimerBarStyle().colorMode ~= "gradient"
					end,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("gradientFrom", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().gradientFrom
						return c[1], c[2], c[3], c[4]
					end,
				},
				barGradientTo = {
					order = 7,
					name = L.configFlightTimerBarGradientTo,
					type = "color",
					hasAlpha = true,
					hidden = function()
						return AddOn:GetFlightTimerBarStyle().colorMode ~= "gradient"
					end,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("gradientTo", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().gradientTo
						return c[1], c[2], c[3], c[4]
					end,
				},
				barTexture = {
					order = 8,
					name = L.configFlightTimerBarTexture,
					type = "select",
					values = {
						blizzard = L.configFlightTimerBarTextureBlizzard,
						smooth = L.configFlightTimerBarTextureSmooth,
						skill = L.configFlightTimerBarTextureSkill,
						flat = L.configFlightTimerBarTextureFlat,
					},
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, val)
						AddOn:SetFlightTimerBarStyleValue("texture", val)
					end,
					get = function(info)
						return AddOn:GetFlightTimerBarStyle().texture
					end,
				},
				barBackground = {
					order = 9,
					name = L.configFlightTimerBarBackground,
					type = "color",
					hasAlpha = true,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("background", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().background
						return c[1], c[2], c[3], c[4]
					end,
				},
				barBorder = {
					order = 10,
					name = L.configFlightTimerBarBorder,
					type = "color",
					hasAlpha = true,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("border", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().border
						return c[1], c[2], c[3], c[4]
					end,
				},
				barTimeText = {
					order = 11,
					name = L.configFlightTimerBarTimeText,
					type = "color",
					hasAlpha = true,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("timeText", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().timeText
						return c[1], c[2], c[3], c[4]
					end,
				},
				barNameText = {
					order = 12,
					name = L.configFlightTimerBarNameText,
					type = "color",
					hasAlpha = true,
					disabled = function()
						return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
					end,
					set = function(info, r, g, b, a)
						AddOn:SetFlightTimerBarStyleValue("nameText", { r, g, b, a or 1 })
					end,
					get = function(info)
						local c = AddOn:GetFlightTimerBarStyle().nameText
						return c[1], c[2], c[3], c[4]
					end,
				},
				barAppearanceButtons = {
					order = 13,
					type = "group",
					inline = true,
					name = " ",
					args = {
						defaults = {
							order = 1,
							name = L.configFlightTimerBarDefaults,
							desc = L.configFlightTimerBarDefaultsDesc,
							type = "execute",
							width = 1.4,
							disabled = function()
								return not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes()
							end,
							func = function()
								AddOn:ResetFlightTimerBarStyle()
							end,
						},
						resetAppearance = {
							order = 2,
							name = L.configFlightTimerBarResetAppearance,
							desc = L.configFlightTimerBarResetAppearanceDesc,
							type = "execute",
							width = "half",
							disabled = function()
								if not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes() then
									return true
								end
								return AddOn.IsFlightTimerBarStyleUnchangedSinceOptionsOpen
									and AddOn:IsFlightTimerBarStyleUnchangedSinceOptionsOpen()
							end,
							func = function()
								AddOn:ResetFlightTimerBarStyleToOptionsOpen()
							end,
						},
					},
				},
				barMoveGroup = {
					order = 14,
					type = "group",
					inline = true,
					name = L.configFlightTimerBarMoveGroup,
					args = {
						beginMove = {
							order = 1,
							name = L.configFlightTimerBarMove,
							desc = L.configFlightTimerBarMoveDesc,
							type = "execute",
							width = "half",
							disabled = function()
								return not AddOn:GetEnabled()
									or not AddOn:GetShowFlightTimes()
									or AddOn:IsFlightTimerMoving()
							end,
							func = function()
								AddOn:BeginFlightTimerBarMove()
							end,
						},
						endMove = {
							order = 2,
							name = L.configFlightTimerBarEndMove,
							desc = L.configFlightTimerBarEndMoveDesc,
							type = "execute",
							width = "half",
							disabled = function()
								return not AddOn:IsFlightTimerMoving()
							end,
							func = function()
								AddOn:CancelFlightTimerBarMove()
							end,
						},
						cancelMove = {
							order = 4,
							name = L.configFlightTimerBarMoveCancel,
							desc = L.configFlightTimerBarMoveCancelDesc,
							type = "execute",
							width = "half",
							disabled = function()
								if not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes() then
									return true
								end
								return AddOn.IsFlightTimerBarAtOptionsOpenPosition
									and AddOn:IsFlightTimerBarAtOptionsOpenPosition()
							end,
							func = function()
								AddOn:RevertFlightTimerBarPosition()
							end,
						},
						hCenter = {
							order = 3,
							name = L.configFlightTimerBarHCenter,
							desc = L.configFlightTimerBarHCenterDesc,
							type = "execute",
							width = 1.15,
							disabled = function()
								if not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes() then
									return true
								end
								return AddOn.IsFlightTimerBarHorizontallyCentered
									and AddOn:IsFlightTimerBarHorizontallyCentered()
							end,
							func = function()
								AddOn:CenterFlightTimerBarHorizontally()
							end,
						},
						resetPosition = {
							order = 5,
							name = L.configFlightTimerBarResetPosition,
							desc = L.configFlightTimerBarResetPositionDesc,
							type = "execute",
							--width = 1.15,
							disabled = function()
								if not AddOn:GetEnabled() or not AddOn:GetShowFlightTimes() then
									return true
								end
								return AddOn.IsFlightTimerBarAtDefaultPosition
									and AddOn:IsFlightTimerBarAtDefaultPosition()
							end,
							func = function()
								AddOn:ResetFlightTimerBarPosition()
							end,
						},
					},
				},
			},
		},
	},
}

function AddOn:InitConfig()
	LibStub("AceConfigRegistry-3.0"):RegisterOptionsTable(AddOn.name, options, true)
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
	LibStub("AceConfigDialog-3.0"):SetDefaultSize(AddOn.name, 730, 580)
	LibStub("AceConfigDialog-3.0"):AddToBlizOptions(AddOn.name, options.name)
end
--------------------------------
function AddOn:OpenOptions()
	local dialog = LibStub("AceConfigDialog-3.0")
	dialog:Open(AddOn.name)
	local f = dialog.OpenFrames and dialog.OpenFrames[AddOn.name]
	if f and f.frame and not f._flightMasterCloseHooked then
		f._flightMasterCloseHooked = true
		f.frame:HookScript("OnHide", function()
			if AddOn.OnFlightTimerOptionsClosed then
				AddOn:OnFlightTimerOptionsClosed()
			end
		end)
	end
	if AddOn.RefreshFlightTimerBarPreview then
		AddOn:RefreshFlightTimerBarPreview()
	end
end
--------------------------------
