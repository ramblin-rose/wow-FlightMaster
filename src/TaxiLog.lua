-- In-flight session: takeoff, path sampling, landing, and logout restore.
local AddOn = _G[select(1, ...)]
--------------------------------
local TAKEOFF_INTERVAL = 0.1
local TAKEOFF_TIMEOUT = 15
local PATH_SAMPLE_INTERVAL = 0.5
local RESTORE_MAX_WAIT = 60
local GROUNDED_STREAK_NEEDED = 20
local LANDING_STREAK_NEEDED = 5
--------------------------------
local pending
local watchTimer
local pathTimer
local controlEventRegistered
local restoreInProgress
local loadingScreen
--------------------------------
local function nowServerTime()
	if GetServerTime then
		return GetServerTime()
	end
	return time()
end
--------------------------------
local function characterFlightStore()
	return AddOn.db and AddOn.db.char
end
--------------------------------
local function savedActiveFlight()
	local store = characterFlightStore()
	local saved = store and store.activeFlight
	if type(saved) == "table" then
		return saved
	end
end
--------------------------------
local function adoptLegacyActiveFlight()
	local legacy = AddOn.db and AddOn.db.global and AddOn.db.global.activeFlight
	if type(legacy) ~= "table" then
		return
	end
	local store = characterFlightStore()
	if store then
		store.activeFlight = legacy
	end
	AddOn.db.global.activeFlight = nil
	return legacy
end
--------------------------------
local function clearActiveFlight()
	local store = characterFlightStore()
	if store then
		store.activeFlight = nil
	end
end
--------------------------------
local function persistActiveFlight()
	local store = characterFlightStore()
	if not store then
		return
	end
	if not pending then
		return
	end
	if not pending.confirmed then
		store.activeFlight = nil
		return
	end
	local elapsed = 0
	if pending.startTime then
		elapsed = GetTime() - pending.startTime
		if elapsed < 0 then
			elapsed = 0
		end
	end
	store.activeFlight = {
		originID = pending.originID,
		destID = pending.destID,
		destName = pending.destName,
		duration = tonumber(pending.duration) or 0,
		estimated = not not pending.estimated,
		startServerTime = pending.startServerTime,
		elapsed = elapsed,
		invalid = pending.invalid,
		arrivalClock = pending.arrivalClock,
		numHops = pending.numHops,
		known = not not pending.known,
		pathSamples = pending.pathSamples,
	}
	if AddOn.db.global then
		AddOn.db.global.activeFlight = nil
	end
end
--------------------------------
local function flightNodeIDs(flight)
	if type(flight) ~= "table" then
		return
	end
	local originID = tonumber(flight.originID)
	local destID = tonumber(flight.destID)
	if originID and destID and originID > 0 and destID > 0 and originID ~= destID then
		return originID, destID
	end
end
--------------------------------
function AddOn:GetActiveFlightNodeIDs()
	if not UnitOnTaxi("player") then
		return
	end
	local originID, destID = flightNodeIDs(pending)
	if originID then
		return originID, destID
	end
	return flightNodeIDs(savedActiveFlight())
end
--------------------------------
local function stopFlightPathSampling()
	if pathTimer then
		AddOn.Timer:CancelTimer(pathTimer)
		pathTimer = nil
	end
end
--------------------------------
local function sampleFlightPath()
	if not pending then
		return
	end
	pending.pathSamples = pending.pathSamples or {}
	if type(AddOn.GetPlayerWorldPosition) == "function" then
		local pos = AddOn:GetPlayerWorldPosition()
		if not pos then
			return
		end
		pending.pathSamples[#pending.pathSamples + 1] = pos
	end
end
--------------------------------
local function startFlightPathSampling()
	stopFlightPathSampling()
	if not pending then
		return
	end
	pending.pathSamples = pending.pathSamples or {}
	sampleFlightPath()
	pathTimer = AddOn.Timer:ScheduleRepeatingTimer(function()
		if pending and pending.confirmed and UnitOnTaxi("player") then
			sampleFlightPath()
		end
	end, PATH_SAMPLE_INTERVAL)
end
--------------------------------
function AddOn:AbortFlightTimeSample()
	local wasFlying = pending and pending.confirmed
	stopFlightPathSampling()
	if watchTimer then
		AddOn.Timer:CancelTimer(watchTimer)
		watchTimer = nil
	end
	if controlEventRegistered then
		AddOn:UnregisterEvent("PLAYER_CONTROL_GAINED")
		controlEventRegistered = false
	end
	pending = nil
	clearActiveFlight()
	if wasFlying then
		AddOn:SendMessage(AddOn.Message.TAXI_END)
	end
end
--------------------------------
local function isDefinitelyGrounded()
	if UnitOnTaxi("player") then
		return false
	end
	if type(HasFullControl) == "function" then
		return HasFullControl() == true
	end
	return false
end
--------------------------------
local function finishFlightTimeSample()
	if not pending or not pending.confirmed then
		return
	end
	if loadingScreen or not isDefinitelyGrounded() then
		return
	end
	local originID = pending.originID
	local destID = pending.destID
	local startTime = pending.startTime
	local invalid = pending.invalid
	local playSound = AddOn.ShouldFlightTimerPlayArrivalSound and AddOn:ShouldFlightTimerPlayArrivalSound()
	sampleFlightPath()
	local pathSamples = pending.pathSamples
	AddOn:AbortFlightTimeSample()
	if invalid then
		return
	end
	local elapsed = math.floor(GetTime() - startTime + 0.5)
	if elapsed > 0 then
		AddOn:SetFlightTime(originID, destID, elapsed)
	end
	if type(pathSamples) == "table" and #pathSamples > 0 then
		AddOn:SetFlightPath(originID, destID, pathSamples)
	end
	if playSound and AddOn.PlayArrivalSound then
		AddOn:PlayArrivalSound()
	end
end
--------------------------------
local function confirmTakeoff()
	if not pending or pending.confirmed then
		return
	end
	pending.confirmed = true
	pending.startTime = GetTime()
	pending.startServerTime = nowServerTime()
	if AddOn.FormatArrivalClock then
		pending.arrivalClock = AddOn:FormatArrivalClock(pending.duration)
	end
	if not controlEventRegistered then
		controlEventRegistered = true
		AddOn:RegisterEvent("PLAYER_CONTROL_GAINED", "OnFlightTimeControlGained")
	end
	startFlightPathSampling()
	persistActiveFlight()
	AddOn:SendMessage(
		AddOn.Message.TAXI_START,
		pending.originID,
		pending.destID,
		pending.duration,
		pending.destName,
		pending.estimated,
		pending.arrivalClock,
		pending.numHops,
		pending.known
	)
end
--------------------------------
local function startFlightTimeWatch()
	if watchTimer then
		AddOn.Timer:CancelTimer(watchTimer)
		watchTimer = nil
	end
	local elapsed = 0
	local landingStreak = 0
	watchTimer = AddOn.Timer:ScheduleRepeatingTimer(function()
		if not pending then
			return
		end
		if not pending.confirmed then
			landingStreak = 0
			if UnitOnTaxi("player") then
				confirmTakeoff()
				return
			end
			elapsed = elapsed + TAKEOFF_INTERVAL
			if elapsed >= TAKEOFF_TIMEOUT then
				AddOn:AbortFlightTimeSample()
			end
			return
		end
		if isDefinitelyGrounded() and not loadingScreen then
			landingStreak = landingStreak + 1
			if landingStreak >= LANDING_STREAK_NEEDED then
				finishFlightTimeSample()
			end
		else
			landingStreak = 0
		end
	end, TAKEOFF_INTERVAL)
end
--------------------------------
function AddOn:OnTakeTaxiNode(index)
	if not AddOn:GetEnabled() then
		return
	end
	AddOn:AbortFlightTimeSample()
	if type(index) ~= "number" or index < 1 then
		return
	end

	local originID = AddOn:GetOriginTaxiNodeID()
	local destID = AddOn:GetTaxiNodeIDForSlot(index)
	local seconds, approx, cachedOriginID, cachedDestID
	if AddOn.GetTakeoffFlightTime then
		seconds, approx, cachedOriginID, cachedDestID = AddOn:GetTakeoffFlightTime(index)
	elseif AddOn.GetDisplayedFlightTime then
		seconds, approx = AddOn:GetDisplayedFlightTime(index)
	end
	originID = originID or cachedOriginID
	destID = destID or cachedDestID
	if not originID or not destID or originID == destID then
		return
	end

	local destName
	local destNode = AddOn:GetTaxiNodePosition(index)
	if destNode and destNode.name then
		destName = destNode.name
	elseif TaxiNodeName then
		destName = TaxiNodeName(index)
	end
	local known = AddOn:HasCompleteFlightData(originID, destID)
	local numHops = GetNumRoutes and GetNumRoutes(index)
	pending = {
		originID = originID,
		destID = destID,
		startTime = GetTime(),
		confirmed = false,
		invalid = false,
		duration = tonumber(seconds) or 0,
		destName = destName,
		estimated = not known or not not approx,
		numHops = tonumber(numHops),
		known = known,
	}

	if UnitOnTaxi("player") then
		confirmTakeoff()
	end
	startFlightTimeWatch()
end
--------------------------------
function AddOn:OnFlightTimeControlGained()
	if pending and pending.confirmed then
		persistActiveFlight()
		if UnitOnTaxi("player") then
			startFlightPathSampling()
		end
	end
end
--------------------------------
function AddOn:OnTaxiEnteringWorld()
	if pending and pending.confirmed then
		persistActiveFlight()
		if UnitOnTaxi("player") then
			startFlightPathSampling()
			sampleFlightPath()
		end
		return
	end
	self:RestoreInFlightSession()
end
--------------------------------
function AddOn:OnTaxiZoneChanged()
	if pending and pending.confirmed then
		persistActiveFlight()
		if UnitOnTaxi("player") then
			startFlightPathSampling()
			sampleFlightPath()
		end
	end
end
--------------------------------
function AddOn:OnTaxiLoadingScreenEnabled()
	loadingScreen = true
	if pending and pending.confirmed then
		persistActiveFlight()
	end
end
--------------------------------
function AddOn:OnTaxiLoadingScreenDisabled()
	loadingScreen = false
	if pending and pending.confirmed and UnitOnTaxi("player") then
		startFlightPathSampling()
		sampleFlightPath()
	end
end
--------------------------------
local function invalidateFlightTimeSample()
	if pending then
		pending.invalid = true
		persistActiveFlight()
	end
	if AddOn.RequestFlightTimerEarlyLanding then
		AddOn:RequestFlightTimerEarlyLanding()
	end
end
--------------------------------
local function restoredElapsed(saved)
	local elapsed = tonumber(saved and saved.elapsed)
	if elapsed and elapsed >= 0 then
		return elapsed
	end
	return 0
end
--------------------------------
local function restoredProgressIsValid(saved, elapsed)
	if type(saved) ~= "table" or saved.invalid then
		return false
	end
	if saved.originID == nil or saved.destID == nil then
		return false
	end
	if type(elapsed) ~= "number" or elapsed < 0 then
		return false
	end
	return true
end
--------------------------------
function AddOn:OnTaxiControlLost()
	if pending and pending.confirmed then
		persistActiveFlight()
		return
	end
	if UnitOnTaxi("player") then
		self:RestoreInFlightSession()
	end
end
--------------------------------
function AddOn:RestoreInFlightSession()
	if restoreInProgress or (pending and pending.confirmed) then
		return
	end
	local saved = savedActiveFlight()
	if type(saved) ~= "table" then
		saved = AddOn.db and AddOn.db.global and AddOn.db.global.activeFlight
	end
	if type(saved) ~= "table" then
		return
	end
	if not tonumber(saved.startServerTime) and not tonumber(saved.elapsed) then
		return
	end
	restoreInProgress = true
	local attempts = 0
	local groundedStreak = 0
	local maxAttempts = math.floor(RESTORE_MAX_WAIT / TAKEOFF_INTERVAL)
	local function finishRestore()
		restoreInProgress = false
	end
	local function tryRestore()
		if pending and pending.confirmed then
			finishRestore()
			return
		end
		if UnitOnTaxi("player") then
			if not savedActiveFlight() then
				saved = adoptLegacyActiveFlight() or saved
			end
			local elapsed = restoredElapsed(saved)
			local samples = saved.pathSamples
			if AddOn.NormalizePathSamples then
				samples = AddOn:NormalizePathSamples(samples) or samples
			end
			local remaining = math.max(0, (tonumber(saved.duration) or 0) - elapsed)
			local arrivalClock = saved.arrivalClock
			if AddOn.FormatArrivalClock then
				arrivalClock = AddOn:FormatArrivalClock(remaining)
			end
			local known = AddOn:HasCompleteFlightData(saved.originID, saved.destID)
			pending = {
				originID = saved.originID,
				destID = saved.destID,
				destName = saved.destName,
				duration = tonumber(saved.duration) or 0,
				estimated = true,
				confirmed = true,
				invalid = saved.invalid,
				startServerTime = saved.startServerTime or (nowServerTime() - elapsed),
				startTime = GetTime() - elapsed,
				arrivalClock = arrivalClock,
				numHops = saved.numHops,
				known = known,
				pathSamples = samples,
			}
			if not controlEventRegistered then
				controlEventRegistered = true
				AddOn:RegisterEvent("PLAYER_CONTROL_GAINED", "OnFlightTimeControlGained")
			end
			startFlightPathSampling()
			startFlightTimeWatch()
			persistActiveFlight()
			if restoredProgressIsValid(saved, elapsed) and AddOn.StartFlightTimerBar then
				AddOn:StartFlightTimerBar(
					pending.originID,
					pending.destID,
					pending.duration,
					pending.destName,
					pending.estimated,
					elapsed,
					arrivalClock,
					pending.numHops,
					pending.known
				)
			end
			finishRestore()
			return
		end
		if isDefinitelyGrounded() then
			groundedStreak = groundedStreak + 1
			if groundedStreak >= GROUNDED_STREAK_NEEDED then
				if savedActiveFlight() then
					clearActiveFlight()
				end
				finishRestore()
				return
			end
		else
			groundedStreak = 0
		end
		attempts = attempts + 1
		if attempts >= maxAttempts then
			if savedActiveFlight() then
				clearActiveFlight()
			end
			finishRestore()
			return
		end
		AddOn.Timer:ScheduleTimer(tryRestore, TAKEOFF_INTERVAL)
	end
	tryRestore()
end
--------------------------------
function AddOn:InitTaxiLog()
	if self.InitFlightStore then
		self:InitFlightStore()
	end
	if AddOn.db and AddOn.db.RegisterCallback then
		AddOn.db.RegisterCallback(AddOn, "OnDatabaseShutdown", function()
			persistActiveFlight()
		end)
	end
	AddOn:RegisterEvent("PLAYER_CONTROL_LOST", "OnTaxiControlLost")
	AddOn:RegisterEvent("PLAYER_ENTERING_WORLD", "OnTaxiEnteringWorld")
	AddOn:RegisterEvent("ZONE_CHANGED_NEW_AREA", "OnTaxiZoneChanged")
	pcall(function()
		AddOn:RegisterEvent("LOADING_SCREEN_ENABLED", "OnTaxiLoadingScreenEnabled")
		AddOn:RegisterEvent("LOADING_SCREEN_DISABLED", "OnTaxiLoadingScreenDisabled")
	end)

	AddOn:SecureHook("TaxiRequestEarlyLanding", invalidateFlightTimeSample)
	if ConfirmSummon then
		AddOn:SecureHook("ConfirmSummon", invalidateFlightTimeSample)
	end
	if C_SummonInfo and C_SummonInfo.ConfirmSummon then
		AddOn:SecureHook(C_SummonInfo, "ConfirmSummon", invalidateFlightTimeSample)
	end
end
