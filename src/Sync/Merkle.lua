local AddOn = _G[select(1, ...)]
--------------------------------
local BUCKETS = 32
--------------------------------
local function bucketIndex(self, originID)
	return (self:SyncAdler32(tostring(originID)) % BUCKETS) + 1
end
--------------------------------
local function hashList(self, entries)
	table.sort(entries, function(a, b)
		return a.key < b.key
	end)
	local chunks = {}
	for i = 1, #entries do
		local h = entries[i].hash % 4294967296
		local b1 = h % 256
		h = (h - b1) / 256
		local b2 = h % 256
		h = (h - b2) / 256
		local b3 = h % 256
		h = (h - b3) / 256
		local b4 = h % 256
		chunks[i] = string.char(b1, b2, b3, b4)
	end
	return self:SyncAdler32(table.concat(chunks))
end
--------------------------------
local function rebuild(self)
	local s = self:EnsureSyncState()
	if not s.merkleDirty and s.timeKeyLists and s.pathKeyLists then
		return
	end
	local timeLists = {}
	local pathLists = {}
	for i = 1, BUCKETS do
		timeLists[i] = {}
		pathLists[i] = {}
	end
	if self.ForEachFlightTime then
		self:ForEachFlightTime(function(originID, destID, seconds, n)
			local i = bucketIndex(self, originID)
			timeLists[i][#timeLists[i] + 1] = {
				key = originID .. ":" .. destID,
				hash = self:HashFlightTimeRecord(originID, destID, seconds, n),
				o = originID,
				d = destID,
				s = seconds,
				n = n,
			}
		end)
	end
	if self.ForEachFlightPath then
		self:ForEachFlightPath(function(originID, destID, samples, n, gen)
			local h = self:HashFlightPathRecord(originID, destID, samples, n, gen)
			if not h then
				return
			end
			local i = bucketIndex(self, originID)
			pathLists[i][#pathLists[i] + 1] = {
				key = originID .. ":" .. destID,
				hash = h,
				o = originID,
				d = destID,
			}
		end)
	end
	s.timeBuckets = {}
	s.pathBuckets = {}
	s.timeKeyLists = timeLists
	s.pathKeyLists = pathLists
	for i = 1, BUCKETS do
		s.timeBuckets[i] = hashList(self, timeLists[i])
		s.pathBuckets[i] = hashList(self, pathLists[i])
	end
	s.timeRoot = self:SyncAdler32(self:PackBucketHashes(s.timeBuckets))
	s.pathRoot = self:SyncAdler32(self:PackBucketHashes(s.pathBuckets))
	s.merkleDirty = false
end
--------------------------------
function AddOn:InvalidateSyncMerkle()
	self:EnsureSyncState().merkleDirty = true
end
--------------------------------
function AddOn:GetSyncTimeDigest()
	rebuild(self)
	local s = self.sync
	return s.timeRoot, s.timeBuckets
end
--------------------------------
function AddOn:GetSyncPathDigest()
	rebuild(self)
	local s = self.sync
	return s.pathRoot, s.pathBuckets
end
--------------------------------
function AddOn:GetSyncBucketCount()
	return BUCKETS
end
--------------------------------
function AddOn:GetSyncBucketIndex(originID)
	originID = tonumber(originID)
	if not originID then
		return nil
	end
	return bucketIndex(self, originID)
end
--------------------------------
function AddOn:CollectSyncBucketTimes(index)
	index = tonumber(index)
	if not index or index < 1 or index > BUCKETS then
		return nil
	end
	rebuild(self)
	local list = self.sync.timeKeyLists and self.sync.timeKeyLists[index]
	if not list then
		return {}
	end
	local recs = {}
	for i = 1, #list do
		local e = list[i]
		recs[i] = { o = e.o, d = e.d, s = e.s, n = e.n }
	end
	return recs
end
--------------------------------
function AddOn:CollectSyncBucketPathKeys(index)
	index = tonumber(index)
	if not index or index < 1 or index > BUCKETS then
		return nil
	end
	rebuild(self)
	local list = self.sync.pathKeyLists and self.sync.pathKeyLists[index]
	if not list then
		return {}
	end
	local recs = {}
	for i = 1, #list do
		local e = list[i]
		recs[i] = { o = e.o, d = e.d, h = e.hash }
	end
	return recs
end
--------------------------------
function AddOn:DifferingBuckets(localHashes, remoteBlob)
	local remote = self:UnpackBucketHashes(remoteBlob)
	if not remote or type(localHashes) ~= "table" then
		return nil
	end
	local diff = {}
	for i = 1, BUCKETS do
		if (localHashes[i] or 0) ~= (remote[i] or 0) then
			diff[#diff + 1] = i
		end
	end
	return diff
end
