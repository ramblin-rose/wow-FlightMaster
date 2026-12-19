-- Saved settings, AceDB, and Get/Set. Options UI lives in Config.lua.
local AddOn = _G[select(1, ...)]
local L = AddOn.L
--------------------------------
AddOn.NO_ARRIVAL_SOUND = "NO_ARRIVAL_SOUND"
AddOn.ADD_ARRIVAL_SOUND = "ADD_ARRIVAL_SOUND"
AddOn.DEFAULT_ARRIVAL_SOUND = "assets/arrived.ogg"
AddOn.DEFAULT_SOUND_CHANNEL = "MASTER"
--------------------------------
local CUSTOM_SOUND_PREFIX = "custom:"
local ARRIVAL_SOUND_NAME_MAX = 40
local FILEDATA_ID_MAX = 2147483647
local BUILTIN_ARRIVAL_SOUND_ORDER = {
	AddOn.NO_ARRIVAL_SOUND,
	"assets/arrived.ogg",
	"assets/dang.ogg",
	"assets/frenzy.ogg",
	"assets/joyous.ogg",
	"assets/light.ogg",
	"assets/oring.ogg",
	"assets/ringo.ogg",
	"assets/serious.ogg",
	"assets/smile.ogg",
}
local enabled = true
local flightTimerBarStyleSnapshot
--------------------------------
function AddOn:SanitizeArrivalSoundName(name)
	if type(name) ~= "string" then
		return ""
	end
	name = strtrim(name)
	name = name:gsub("|", "")
	name = name:gsub("[%c]", "")
	name = strtrim(name)
	if #name > ARRIVAL_SOUND_NAME_MAX then
		name = name:sub(1, ARRIVAL_SOUND_NAME_MAX)
	end
	return name
end
--------------------------------
function AddOn:ValidArrivalSoundFileID(fileID)
	fileID = tonumber(fileID)
	if not fileID or fileID ~= fileID then
		return nil
	end
	fileID = math.floor(fileID)
	if not (fileID >= 1 and fileID <= FILEDATA_ID_MAX) then
		return nil
	end
	return fileID
end
--------------------------------
function AddOn:CustomArrivalSoundKey(id)
	return CUSTOM_SOUND_PREFIX .. tostring(id)
end
--------------------------------
function AddOn:ParseCustomArrivalSoundId(key)
	if type(key) ~= "string" then
		return nil
	end
	local id = key:match("^custom:(%d+)$")
	return id and tonumber(id) or nil
end
--------------------------------
local function ensureCustomSoundList()
	local db = AddOn.db and AddOn.db.global
	if not db then
		return nil
	end
	if type(db.customArrivalSounds) ~= "table" then
		db.customArrivalSounds = {}
	end
	if type(db.customArrivalSoundSeq) ~= "number" then
		db.customArrivalSoundSeq = 0
	end
	return db
end
--------------------------------
function AddOn:GetCustomArrivalSound(id)
	id = tonumber(id)
	local db = ensureCustomSoundList()
	if not id or not db then
		return nil
	end
	for i = 1, #db.customArrivalSounds do
		local rec = db.customArrivalSounds[i]
		if rec and rec.id == id then
			return rec
		end
	end
end
--------------------------------
function AddOn:AddCustomArrivalSound(name, fileID)
	name = AddOn:SanitizeArrivalSoundName(name)
	fileID = AddOn:ValidArrivalSoundFileID(fileID)
	if name == "" or not fileID then
		return nil
	end
	local db = ensureCustomSoundList()
	if not db then
		return nil
	end
	db.customArrivalSoundSeq = db.customArrivalSoundSeq + 1
	local id = db.customArrivalSoundSeq
	db.customArrivalSounds[#db.customArrivalSounds + 1] = {
		id = id,
		name = name,
		fileID = fileID,
	}
	return id
end
--------------------------------
function AddOn:RemoveCustomArrivalSound(key)
	local id = AddOn:ParseCustomArrivalSoundId(key)
	local db = ensureCustomSoundList()
	if not id or not db then
		return
	end
	for i = 1, #db.customArrivalSounds do
		local rec = db.customArrivalSounds[i]
		if rec and rec.id == id then
			table.remove(db.customArrivalSounds, i)
			break
		end
	end
	if db.arrivalSound == key then
		AddOn:SetArrivalSound(AddOn.DEFAULT_ARRIVAL_SOUND)
		AddOn:PlayArrivalSound()
	end
end
--------------------------------
function AddOn:GetArrivalSoundValues()
	local values = {
		[AddOn.NO_ARRIVAL_SOUND] = L.oggNone,
		[AddOn.ADD_ARRIVAL_SOUND] = L.oggAddSound,
		["assets/arrived.ogg"] = L.oggArrive,
		["assets/dang.ogg"] = L.oggDang,
		["assets/frenzy.ogg"] = L.oggFrenzy,
		["assets/joyous.ogg"] = L.oggJoyous,
		["assets/light.ogg"] = L.oggLight,
		["assets/oring.ogg"] = L.oggOring,
		["assets/ringo.ogg"] = L.oggRingo,
		["assets/serious.ogg"] = L.oggSerious,
		["assets/smile.ogg"] = L.oggSmile,
	}
	local db = AddOn.db and AddOn.db.global
	if db and type(db.customArrivalSounds) == "table" then
		for i = 1, #db.customArrivalSounds do
			local rec = db.customArrivalSounds[i]
			if rec and rec.id then
				local label = AddOn:SanitizeArrivalSoundName(rec.name)
				if label == "" then
					label = tostring(rec.fileID or rec.id)
				end
				values[AddOn:CustomArrivalSoundKey(rec.id)] = label
			end
		end
	end
	return values
end
--------------------------------
function AddOn:GetArrivalSoundSorting()
	local order = {}
	for i = 1, #BUILTIN_ARRIVAL_SOUND_ORDER do
		order[i] = BUILTIN_ARRIVAL_SOUND_ORDER[i]
	end
	local db = AddOn.db and AddOn.db.global
	if db and type(db.customArrivalSounds) == "table" then
		for i = 1, #db.customArrivalSounds do
			local rec = db.customArrivalSounds[i]
			if rec and rec.id then
				order[#order + 1] = AddOn:CustomArrivalSoundKey(rec.id)
			end
		end
	end
	order[#order + 1] = AddOn.ADD_ARRIVAL_SOUND
	return order
end
--------------------------------
function AddOn:MigrateArrivalSound()
	local db = ensureCustomSoundList()
	if not db then
		return
	end
	local sound = db.arrivalSound
	if type(sound) == "number" then
		local id = AddOn:AddCustomArrivalSound(tostring(sound), sound)
		if id then
			db.arrivalSound = AddOn:CustomArrivalSoundKey(id)
		else
			db.arrivalSound = AddOn.DEFAULT_ARRIVAL_SOUND
		end
	elseif sound == "CUSTOM_ARRIVAL_SOUND" or sound == AddOn.ADD_ARRIVAL_SOUND then
		db.arrivalSound = AddOn.DEFAULT_ARRIVAL_SOUND
	end
	for i = 1, #db.customArrivalSounds do
		local rec = db.customArrivalSounds[i]
		if rec then
			if rec.fileID then
				rec.fileID = AddOn:ValidArrivalSoundFileID(rec.fileID)
			end
			local label = AddOn:SanitizeArrivalSoundName(rec.name)
			if rec.name == "Custom" or label == "" then
				label = rec.fileID and tostring(rec.fileID) or ""
			end
			rec.name = label
		end
	end
end
--------------------------------
function AddOn:MigrateDataSharing()
	local g = self.db and self.db.global
	if not g then
		return
	end
	if g.shareFlightData ~= nil or g.shareFlightPaths ~= nil then
		local data = g.shareFlightData
		local paths = g.shareFlightPaths
		if data == nil then
			data = true
		end
		if paths == nil then
			paths = true
		end
		g.dataSharing = not not (data and paths)
		g.shareFlightData = nil
		g.shareFlightPaths = nil
	end
end
--------------------------------
local dbDefaults = {
	faction = {},
	char = {},
	global = {
		showUnknownFlightMasters = false,
		poiPinDimension = 14,
		autoCancelShapeShift = true,
		showFlightTimes = true,
		showSmoothRoutes = true,
		dataSharing = true,
		arrivalSound = AddOn.DEFAULT_ARRIVAL_SOUND,
		customArrivalSounds = {},
		customArrivalSoundSeq = 0,
		flightTimerBarStyle = {
			colorMode = "solid",
			timeDisplay = "remaining",
			texture = "blizzard",
			bar = { 0.25, 0.55, 0.95, 1 },
			gradientFrom = { 0.15, 0.75, 0.25, 1 },
			gradientTo = { 0.90, 0.20, 0.15, 1 },
			background = { 0, 0, 0, 0.65 },
			border = { 0.75, 0.75, 0.85, 1 },
			timeText = { 1, 1, 1, 1 },
			nameText = { 1, 0.82, 0, 1 },
		},
	},
}
--------------------------------
function AddOn:InitSettings()
	AddOn.db = LibStub("AceDB-3.0"):New(AddOn.name .. "DB", dbDefaults, true)
	AddOn:MigrateArrivalSound()
	AddOn:MigrateDataSharing()
	enabled = true
	if AddOn.db.global.version == nil then
		AddOn.db.global.version = 1
	end
end
--------------------------------
function AddOn:SetDefaultOptions()
	self:SetEnabled(true)
	self:SetShowUnknownFlightMasters(AddOn.db.global.showUnknownFlightMasters)
	self:SetPoiDimension(14)
	self:SetAutoCancelShapeShift(AddOn.db.global.autoCancelShapeShift)
	self:SetArrivalSound(AddOn.db.global.arrivalSound)
	self:SetShowSmoothRoutes(true)
	self:SetShowFlightTimes(true)
	self:SetDataSharing(true)
	self:ResetFlightTimerBarStyle()
end
--------------------------------
function AddOn:SetEnabled(enable)
	enabled = enable
	if enable then
		AddOn:SendMessage(AddOn.Message.ENABLE_ADDON)
	else
		AddOn:SendMessage(AddOn.Message.DISABLE_ADDON)
		AddOn:AbortFlightTimeSample()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
	if AddOn.RefreshFlightTimerBarPreview then
		AddOn:RefreshFlightTimerBarPreview()
	end
end
--------------------------------
function AddOn:GetEnabled()
	return enabled
end
--------------------------------
function AddOn:SetShowUnknownFlightMasters(enable)
	AddOn.db.global.showUnknownFlightMasters = enable
end
--------------------------------
function AddOn:GetShowUnknownFlightMasters()
	return AddOn.db.global.showUnknownFlightMasters
end
--------------------------------
function AddOn:SetPoiDimension(val)
	AddOn.db.global.poiPinDimension = val
end
--------------------------------
function AddOn:GetPoiDimension()
	return AddOn.db.global.poiPinDimension
end
--------------------------------
function AddOn:SetAutoCancelShapeShift(val)
	AddOn.db.global.autoCancelShapeShift = val
end
--------------------------------
function AddOn:GetAutoCancelShapeShift()
	return AddOn.db.global.autoCancelShapeShift
end
--------------------------------
function AddOn:SetArrivalSound(val)
	if type(val) ~= "string" then
		return
	end
	local customId = AddOn:ParseCustomArrivalSoundId(val)
	if customId then
		if not AddOn:GetCustomArrivalSound(customId) then
			return
		end
	elseif val ~= AddOn.NO_ARRIVAL_SOUND and val ~= AddOn.DEFAULT_ARRIVAL_SOUND then
		local known
		for i = 1, #BUILTIN_ARRIVAL_SOUND_ORDER do
			if BUILTIN_ARRIVAL_SOUND_ORDER[i] == val then
				known = true
				break
			end
		end
		if not known and not val:match("^assets/[%w%-]+%.ogg$") then
			return
		end
	end
	AddOn.db.global.arrivalSound = val
	local inRealFlight = AddOn.IsFlightTimerInRealFlight and AddOn:IsFlightTimerInRealFlight()
	if not inRealFlight then
		AddOn.playArrivalSoundThisFlight = val ~= AddOn.NO_ARRIVAL_SOUND
	end
	if AddOn.UpdateFlightTimerSoundButton then
		AddOn:UpdateFlightTimerSoundButton()
	end
end
--------------------------------
function AddOn:GetArrivalSound()
	return AddOn.db.global.arrivalSound
end
--------------------------------
function AddOn:PlayArrivalSound()
	local sound = AddOn.db.global.arrivalSound
	if sound == AddOn.NO_ARRIVAL_SOUND then
		if AddOn.playArrivalSoundThisFlight then
			sound = AddOn.DEFAULT_ARRIVAL_SOUND
		else
			return
		end
	end
	if not sound or sound == AddOn.NO_ARRIVAL_SOUND or sound == AddOn.ADD_ARRIVAL_SOUND then
		return
	end
	local customId = AddOn:ParseCustomArrivalSoundId(sound)
	if customId then
		local rec = AddOn:GetCustomArrivalSound(customId)
		local fileID = rec and AddOn:ValidArrivalSoundFileID(rec.fileID)
		if not fileID then
			return
		end
		local played = PlaySoundFile(fileID, AddOn.DEFAULT_SOUND_CHANNEL)
		if not played then
			AddOn:Print(AddOn.L.configArrivalSoundFileIDMissing)
		end
		return
	end
	local fileID = AddOn:ValidArrivalSoundFileID(sound)
	if fileID then
		local played = PlaySoundFile(fileID, AddOn.DEFAULT_SOUND_CHANNEL)
		if not played then
			AddOn:Print(AddOn.L.configArrivalSoundFileIDMissing)
		end
		return
	end
	if type(sound) ~= "string" or not sound:match("^assets/[%w%-]+%.ogg$") then
		return
	end
	PlaySoundFile("Interface\\AddOns\\" .. AddOn.name .. "\\" .. sound, AddOn.DEFAULT_SOUND_CHANNEL)
end
--------------------------------
function AddOn:SetShowFlightTimes(val)
	AddOn.db.global.showFlightTimes = not not val
	if not val then
		AddOn:HideFlightTimerBar()
	end
	if AddOn.RefreshFlightTimerBarPreview then
		AddOn:RefreshFlightTimerBarPreview()
	end
end
--------------------------------
function AddOn:GetShowFlightTimes()
	local val = AddOn.db.global.showFlightTimes
	if val == nil then
		return true
	end
	return val
end
--------------------------------
function AddOn:SetShowSmoothRoutes(val)
	AddOn.db.global.showSmoothRoutes = not not val
	if AddOn.dataProvider and WorldMapFrame and WorldMapFrame:IsShown() then
		AddOn.dataProvider:RefreshAllData()
	end
end
--------------------------------
function AddOn:GetShowSmoothRoutes()
	local val = AddOn.db.global.showSmoothRoutes
	if val == nil then
		return true
	end
	return val
end
--------------------------------
function AddOn:SetDataSharing(val)
	self.db.global.dataSharing = not not val
	if val then
		if self.StartFlightSync then
			self:StartFlightSync()
		end
	elseif self.StopFlightSync then
		self:StopFlightSync()
	end
end
--------------------------------
function AddOn:GetDataSharing()
	local val = self.db and self.db.global and self.db.global.dataSharing
	if val == nil then
		return true
	end
	return val
end
--------------------------------
local FLIGHT_TIMER_BAR_STYLE_DEFAULTS = {
	colorMode = "solid",
	timeDisplay = "remaining",
	texture = "blizzard",
	bar = { 0.25, 0.55, 0.95, 1 },
	gradientFrom = { 0.15, 0.75, 0.25, 1 },
	gradientTo = { 0.90, 0.20, 0.15, 1 },
	background = { 0, 0, 0, 0.65 },
	border = { 0.75, 0.75, 0.85, 1 },
	timeText = { 1, 1, 1, 1 },
	nameText = { 1, 0.82, 0, 1 },
}

local function copyColor(color)
	return { color[1], color[2], color[3], color[4] or 1 }
end
--------------------------------
local function copyFlightTimerBarStyle(style)
	local copy = {}
	for key, value in pairs(style) do
		if type(value) == "table" then
			copy[key] = copyColor(value)
		else
			copy[key] = value
		end
	end
	return copy
end
--------------------------------
local function flightTimerBarStylesEqual(a, b)
	if type(a) ~= "table" or type(b) ~= "table" then
		return a == b
	end
	for key, value in pairs(a) do
		local other = b[key]
		if type(value) == "table" then
			if type(other) ~= "table" then
				return false
			end
			for i = 1, 4 do
				if math.abs((value[i] or 1) - (other[i] or 1)) > 0.001 then
					return false
				end
			end
		elseif value ~= other then
			return false
		end
	end
	for key in pairs(b) do
		if a[key] == nil then
			return false
		end
	end
	return true
end
--------------------------------
function AddOn:GetFlightTimerBarStyle()
	local style = AddOn.db.global.flightTimerBarStyle
	if type(style) ~= "table" then
		style = {}
		AddOn.db.global.flightTimerBarStyle = style
	end
	for key, value in pairs(FLIGHT_TIMER_BAR_STYLE_DEFAULTS) do
		if style[key] == nil then
			if type(value) == "table" then
				style[key] = copyColor(value)
			else
				style[key] = value
			end
		end
	end
	return style
end
--------------------------------
function AddOn:SetFlightTimerBarStyleValue(key, value)
	local style = AddOn:GetFlightTimerBarStyle()
	style[key] = value
	if AddOn.ApplyFlightTimerBarStyle then
		AddOn:ApplyFlightTimerBarStyle()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:CaptureFlightTimerBarStyleSnapshot()
	if flightTimerBarStyleSnapshot ~= nil then
		return
	end
	flightTimerBarStyleSnapshot = copyFlightTimerBarStyle(AddOn:GetFlightTimerBarStyle())
end
--------------------------------
function AddOn:IsFlightTimerBarStyleUnchangedSinceOptionsOpen()
	if type(flightTimerBarStyleSnapshot) ~= "table" then
		return true
	end
	return flightTimerBarStylesEqual(flightTimerBarStyleSnapshot, AddOn:GetFlightTimerBarStyle())
end
--------------------------------
function AddOn:ResetFlightTimerBarStyleToOptionsOpen()
	if type(flightTimerBarStyleSnapshot) ~= "table" then
		return
	end
	AddOn.db.global.flightTimerBarStyle = copyFlightTimerBarStyle(flightTimerBarStyleSnapshot)
	if AddOn.ApplyFlightTimerBarStyle then
		AddOn:ApplyFlightTimerBarStyle()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
--------------------------------
function AddOn:ClearFlightTimerBarStyleSnapshot()
	flightTimerBarStyleSnapshot = nil
end
--------------------------------
function AddOn:ResetFlightTimerBarStyle()
	local style = {}
	for key, value in pairs(FLIGHT_TIMER_BAR_STYLE_DEFAULTS) do
		if type(value) == "table" then
			style[key] = copyColor(value)
		else
			style[key] = value
		end
	end
	AddOn.db.global.flightTimerBarStyle = style
	if AddOn.ApplyFlightTimerBarStyle then
		AddOn:ApplyFlightTimerBarStyle()
	end
	if AddOn.StopFlightTimerBarMove then
		AddOn:StopFlightTimerBarMove()
	end
	LibStub("AceConfigRegistry-3.0"):NotifyChange(AddOn.name)
end
