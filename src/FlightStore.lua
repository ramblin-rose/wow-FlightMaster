-- Directed origin→destination flight times and paths, keyed by C_TaxiMap nodeID.
-- Session slots and localized names are never persisted.
local AddOn = _G[select(1, ...)]
--------------------------------
local FLIGHT_DATA_VERSION = 1
local PATH_SCHEMA_GENERATION = 1
local MAX_PATH_GENERATION = 255
--------------------------------
local function tableGet(t, key)
	if type(t) ~= "table" or key == nil then
		return nil
	end
	local value = t[key]
	if value ~= nil then
		return value
	end
	if type(key) == "number" then
		return t[tostring(key)]
	end
	local asNumber = tonumber(key)
	if asNumber then
		return t[asNumber]
	end
end
--------------------------------
local function factionStoreValid(store, era, mapKey)
	return type(store) == "table"
		and store.version == FLIGHT_DATA_VERSION
		and store.era == era
		and type(store[mapKey]) == "table"
end
--------------------------------
local function ensureFactionStore(owner, field, mapKey)
	if not owner or not owner.db or not owner.db.faction then
		return nil
	end
	local era = owner:GetClientFamily()
	local store = owner.db.faction[field]
	if not factionStoreValid(store, era, mapKey) then
		store = {
			version = FLIGHT_DATA_VERSION,
			era = era,
			[mapKey] = {},
		}
		owner.db.faction[field] = store
	end
	return store
end
--------------------------------
local function ensureStore(owner)
	return ensureFactionStore(owner, "flightTimes", "times")
end
--------------------------------
local function ensurePathStore(owner)
	return ensureFactionStore(owner, "flightPaths", "paths")
end
--------------------------------
local function readTimeRecord(value)
	if type(value) ~= "table" then
		return nil
	end
	local seconds = tonumber(value.seconds)
	if seconds and seconds > 0 then
		return seconds, math.max(1, math.floor(tonumber(value.n) or 1))
	end
end
--------------------------------
local function normalizePathGeneration(v)
	v = tonumber(v)
	if not v or v ~= v or v < 0 or v > MAX_PATH_GENERATION then
		return 0
	end
	return math.floor(v)
end
--------------------------------
local function normalizePathSamples(samples)
	if type(samples) ~= "table" then
		return nil
	end
	local out = {}
	local n = #samples
	if n > 0 and type(samples[1]) == "table" then
		for i = 1, n do
			local s = samples[i]
			if type(s) == "table" and s.x and s.y then
				out[#out + 1] = s
			end
		end
	else
		local i = 1
		while true do
			local s = samples[i] or samples[tostring(i)]
			if type(s) ~= "table" or not s.x or not s.y then
				break
			end
			out[i] = s
			i = i + 1
		end
	end
	if #out > 0 then
		return out
	end
end
--------------------------------
function AddOn:NormalizePathSamples(samples)
	return normalizePathSamples(samples)
end
--------------------------------
local function readPathRecord(value)
	if type(value) ~= "table" or not value.samples then
		return nil
	end
	local samples = normalizePathSamples(value.samples)
	if samples then
		return samples, math.max(1, math.floor(tonumber(value.n) or 1)), normalizePathGeneration(value.g)
	end
end
--------------------------------
local function notifyObservation(owner, kind, originID, destID)
	if owner.OnLocalFlightObservation then
		owner:OnLocalFlightObservation(kind, originID, destID)
	end
end
--------------------------------
function AddOn:GetFlightTimeMeta(originNodeID, destNodeID)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	if not originNodeID or not destNodeID then
		return nil
	end
	local store = ensureStore(self)
	if not store then
		return nil
	end
	local from = tableGet(store.times, originNodeID)
	return readTimeRecord(tableGet(from, destNodeID))
end
--------------------------------
function AddOn:GetFlightTime(originNodeID, destNodeID)
	local seconds = self:GetFlightTimeMeta(originNodeID, destNodeID)
	return seconds
end
--------------------------------
function AddOn:GetFlightTimeOrReverse(originNodeID, destNodeID)
	local known = self:GetFlightTime(originNodeID, destNodeID)
	if known then
		return known, false
	end
	local reverse = self:GetFlightTime(destNodeID, originNodeID)
	if reverse then
		return reverse, true
	end
end
--------------------------------
function AddOn:HasCompleteFlightData(originNodeID, destNodeID)
	if not self:GetFlightTime(originNodeID, destNodeID) then
		return false
	end
	local path = self:GetFlightPath(originNodeID, destNodeID)
	return type(path) == "table" and #path >= 2
end
--------------------------------
local function writeTimeRecord(owner, originNodeID, destNodeID, seconds, n, silent)
	local store = ensureStore(owner)
	if not store then
		return false
	end
	local from = store.times[originNodeID]
	if type(from) ~= "table" then
		from = {}
		store.times[originNodeID] = from
	end
	from[destNodeID] = { seconds = seconds, n = n }
	if not silent then
		notifyObservation(owner, "t", originNodeID, destNodeID)
	elseif owner.InvalidateSyncMerkle then
		owner:InvalidateSyncMerkle()
	end
	return true
end
--------------------------------
function AddOn:SetFlightTime(originNodeID, destNodeID, seconds)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	seconds = math.floor(tonumber(seconds) or 0)
	if not originNodeID or not destNodeID or seconds < 1 then
		return
	end
	local oldSeconds, oldN = self:GetFlightTimeMeta(originNodeID, destNodeID)
	local n = 1
	if oldSeconds then
		if math.abs(oldSeconds - seconds) / oldSeconds < 0.15 then
			n = (oldN or 1) + 1
			seconds = math.floor((oldSeconds * (oldN or 1) + seconds) / n + 0.5)
		else
			n = oldN or 1
		end
	end
	writeTimeRecord(self, originNodeID, destNodeID, seconds, n, false)
end
--------------------------------
function AddOn:ApplySyncedFlightTime(originNodeID, destNodeID, seconds, n)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	seconds = math.floor(tonumber(seconds) or 0)
	n = math.max(1, math.floor(tonumber(n) or 1))
	if not originNodeID or not destNodeID or seconds < 1 then
		return
	end
	writeTimeRecord(self, originNodeID, destNodeID, seconds, n, true)
end
--------------------------------
function AddOn:ForEachFlightTime(fn)
	if type(fn) ~= "function" then
		return
	end
	local store = ensureStore(self)
	if not store or type(store.times) ~= "table" then
		return
	end
	for origin, tos in pairs(store.times) do
		origin = tonumber(origin)
		if origin and type(tos) == "table" then
			for dest, value in pairs(tos) do
				dest = tonumber(dest)
				local seconds, n = readTimeRecord(value)
				if dest and seconds then
					fn(origin, dest, seconds, n)
				end
			end
		end
	end
end
--------------------------------
function AddOn:GetFlightPathMeta(originNodeID, destNodeID)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	if not originNodeID or not destNodeID then
		return nil
	end
	local store = ensurePathStore(self)
	if not store then
		return nil
	end
	local from = tableGet(store.paths, originNodeID)
	return readPathRecord(tableGet(from, destNodeID))
end
--------------------------------
function AddOn:GetFlightPath(originNodeID, destNodeID)
	local samples = self:GetFlightPathMeta(originNodeID, destNodeID)
	return samples
end
--------------------------------
local function copyPathSamples(samples)
	local copy = {}
	for i = 1, #samples do
		local p = samples[i]
		if type(p) == "table" and p.x and p.y then
			copy[#copy + 1] = {
				x = p.x,
				y = p.y,
				z = p.z,
				instanceID = p.instanceID,
			}
		end
	end
	if #copy < 1 then
		return nil
	end
	return copy
end
--------------------------------
local function writePathRecord(owner, originNodeID, destNodeID, samples, n, silent, gen)
	local store = ensurePathStore(owner)
	if not store then
		return false
	end
	local from = store.paths[originNodeID]
	if type(from) ~= "table" then
		from = {}
		store.paths[originNodeID] = from
	end
	gen = normalizePathGeneration(gen)
	local rec = { samples = samples, n = n }
	if gen > 0 then
		rec.g = gen
	end
	from[destNodeID] = rec
	if not silent then
		notifyObservation(owner, "p", originNodeID, destNodeID)
	elseif owner.InvalidateSyncMerkle then
		owner:InvalidateSyncMerkle()
	end
	return true
end
--------------------------------
function AddOn:GetPathSchemaGeneration()
	return PATH_SCHEMA_GENERATION
end
--------------------------------
function AddOn:SetFlightPath(originNodeID, destNodeID, samples)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	if not originNodeID or not destNodeID or type(samples) ~= "table" then
		return
	end
	local copy = copyPathSamples(samples)
	if not copy then
		return
	end
	if self.SimplifyFlightPath then
		copy = self:SimplifyFlightPath(copy) or copy
	end
	local oldSamples, oldN, oldGen = self:GetFlightPathMeta(originNodeID, destNodeID)
	if oldSamples and self.HashFlightPathRecord then
		-- n is omitted from the compare (always 1) so observation count
		-- does not look like a geometry change.
		local newHash = self:HashFlightPathRecord(originNodeID, destNodeID, copy, 1, PATH_SCHEMA_GENERATION)
		local oldHash = self:HashFlightPathRecord(originNodeID, destNodeID, oldSamples, 1, oldGen)
		if newHash and newHash == oldHash then
			return
		end
	end
	writePathRecord(self, originNodeID, destNodeID, copy, (oldN or 0) + 1, false, PATH_SCHEMA_GENERATION)
end
--------------------------------
function AddOn:ApplySyncedFlightPath(originNodeID, destNodeID, samples, n, gen)
	originNodeID = tonumber(originNodeID)
	destNodeID = tonumber(destNodeID)
	n = math.max(1, math.floor(tonumber(n) or 1))
	if not originNodeID or not destNodeID or type(samples) ~= "table" then
		return
	end
	local copy = copyPathSamples(samples)
	if not copy then
		return
	end
	writePathRecord(self, originNodeID, destNodeID, copy, n, true, gen)
end
--------------------------------
function AddOn:ForEachFlightPath(fn)
	if type(fn) ~= "function" then
		return
	end
	local store = ensurePathStore(self)
	if not store or type(store.paths) ~= "table" then
		return
	end
	for origin, tos in pairs(store.paths) do
		origin = tonumber(origin)
		if origin and type(tos) == "table" then
			for dest, value in pairs(tos) do
				dest = tonumber(dest)
				local samples, n, gen = readPathRecord(value)
				if dest and samples then
					fn(origin, dest, samples, n, gen)
				end
			end
		end
	end
end
--------------------------------
function AddOn:CountKnownFlightData()
	local times, paths = 0, 0
	self:ForEachFlightTime(function()
		times = times + 1
	end)
	self:ForEachFlightPath(function()
		paths = paths + 1
	end)
	return times, paths
end
--------------------------------
function AddOn:GetKnownFlightPairs()
	local byKey = {}
	local list = {}
	local function pair(origin, dest)
		local key = origin .. ":" .. dest
		local row = byKey[key]
		if not row then
			row = {
				originNodeID = origin,
				destNodeID = dest,
				seconds = nil,
				hasPath = false,
			}
			byKey[key] = row
			list[#list + 1] = row
		end
		return row
	end
	self:ForEachFlightTime(function(origin, dest, seconds)
		pair(origin, dest).seconds = seconds
	end)
	self:ForEachFlightPath(function(origin, dest)
		pair(origin, dest).hasPath = true
	end)
	return list
end
--------------------------------
function AddOn:PrintFlightDataCount()
	local times, paths = self:CountKnownFlightData()
	self:Print(string.format(self.L.flightDataCount, times, paths))
end
--------------------------------
function AddOn:WipeFactionFlightTimes()
	local store = ensureStore(self)
	if store then
		store.times = {}
	end
	local paths = ensurePathStore(self)
	if paths then
		paths.paths = {}
	end
	if self.InvalidateSyncMerkle then
		self:InvalidateSyncMerkle()
	end
end
--------------------------------
function AddOn:EstimateFlightTime(destSlot)
	if type(destSlot) ~= "number" or destSlot < 1 then
		return nil
	end
	local numRoutes = GetNumRoutes(destSlot)
	if not numRoutes or numRoutes < 1 then
		return nil
	end
	local total = 0
	for hop = 1, numRoutes do
		local originID, destID = AddOn:GetHopTaxiNodeIDs(destSlot, hop)
		local leg = AddOn:GetFlightTimeOrReverse(originID, destID)
		if not leg then
			return nil
		end
		total = total + leg
	end
	if total < 1 then
		return nil
	end
	return total
end
--------------------------------
function AddOn:GetDisplayedFlightTime(destSlot)
	local originID = AddOn:GetOriginTaxiNodeID()
	local destID = AddOn:GetTaxiNodeIDForSlot(destSlot)
	local seconds, fromReverse = AddOn:GetFlightTimeOrReverse(originID, destID)
	if seconds then
		return seconds, fromReverse
	end
	local estimate = AddOn:EstimateFlightTime(destSlot)
	if estimate then
		return estimate, true
	end
end
--------------------------------
-- TakeTaxiNode is SecureHook (post-call). The taxi hop list is often already
-- gone, and RefreshAllData may have wiped session slots. Snapshot tooltip
-- times while the taxi session is open; keep that snapshot when NumTaxiNodes
-- is 0 so reverse/hop ≈ duration still exists at takeoff.
local displayedFlightTimeBySlot = {}
--------------------------------
function AddOn:CacheDisplayedFlightTimes()
	if not NumTaxiNodes then
		return
	end
	local n = NumTaxiNodes()
	if not n or n < 1 then
		return
	end
	wipe(displayedFlightTimeBySlot)
	for slot = 1, n do
		local nodeType = TaxiNodeGetType and TaxiNodeGetType(slot)
		if nodeType == "REACHABLE" then
			local seconds, estimated = AddOn:GetDisplayedFlightTime(slot)
			if seconds then
				displayedFlightTimeBySlot[slot] = {
					seconds = seconds,
					estimated = not not estimated,
					originID = AddOn:GetOriginTaxiNodeID(),
					destID = AddOn:GetTaxiNodeIDForSlot(slot),
				}
			end
		end
	end
end
--------------------------------
function AddOn:GetTakeoffFlightTime(destSlot)
	destSlot = tonumber(destSlot)
	if not destSlot or destSlot < 1 then
		return
	end
	local rec = displayedFlightTimeBySlot[destSlot]
	local originID = AddOn:GetOriginTaxiNodeID() or (rec and rec.originID)
	local destID = AddOn:GetTaxiNodeIDForSlot(destSlot) or (rec and rec.destID)
	if originID and destID then
		local seconds, fromReverse = self:GetFlightTimeOrReverse(originID, destID)
		if seconds then
			return seconds, fromReverse, originID, destID
		end
	end
	local seconds, estimated = AddOn:GetDisplayedFlightTime(destSlot)
	if seconds then
		return seconds, estimated, originID, destID
	end
	if rec and rec.seconds then
		return rec.seconds, rec.estimated, rec.originID or originID, rec.destID or destID
	end
	if originID or destID then
		return nil, nil, originID, destID
	end
end
--------------------------------
function AddOn:FormatFlightTime(seconds)
	seconds = math.floor(tonumber(seconds) or 0)
	if seconds < 0 then
		seconds = 0
	end
	local minutes = math.floor(seconds / 60)
	local secs = seconds % 60
	if TIMER_MINUTES_DISPLAY then
		return string.format(TIMER_MINUTES_DISPLAY, minutes, secs)
	end
	return string.format("%d:%02d", minutes, secs)
end
--------------------------------
function AddOn:FormatEstimatedFlightTime(seconds)
	return "\226\137\136 " .. AddOn:FormatFlightTime(seconds)
end
--------------------------------
function AddOn:AddFlightTimeTooltipLine(destSlot)
	if not AddOn:GetShowFlightTimes() then
		return
	end
	local L = AddOn.L
	local seconds, estimated = AddOn:GetDisplayedFlightTime(destSlot)
	if seconds then
		local formatted
		if estimated then
			formatted = AddOn:FormatEstimatedFlightTime(seconds)
		else
			formatted = AddOn:FormatFlightTime(seconds)
		end
		GameTooltip:AddLine("|cffffd100" .. L.flightTimeLabel .. "|r |cffffffff" .. formatted .. "|r", 1, 1, 1)
		return
	end
	GameTooltip:AddLine("|cff808080" .. L.flightTimeLabel .. " " .. L.flightTimeUnknown .. "|r", 0.5, 0.5, 0.5)
end
--------------------------------
function AddOn:InitFlightStore()
	if AddOn.db and AddOn.db.global then
		AddOn.db.global.taxiLog = nil
		AddOn.db.global.flightTimes = nil
		AddOn.db.global.flightPaths = nil
	end
	ensureStore(self)
	ensurePathStore(self)
	if self.InvalidateSyncMerkle then
		self:InvalidateSyncMerkle()
	end
end
