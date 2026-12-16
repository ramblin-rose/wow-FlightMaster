local AddOn = _G[select(1, ...)]
--------------------------------
local peersByState = setmetatable({}, { __mode = "k" })
local digestPendingByState = setmetatable({}, { __mode = "k" })
--------------------------------
local function peersOf(s)
	if type(s) ~= "table" then
		return nil
	end
	local peers = peersByState[s]
	if not peers then
		peers = {}
		peersByState[s] = peers
	end
	return peers
end
--------------------------------
function AddOn:CreateSyncState()
	local s = {
		started = false,
		digestTimer = nil,
		periodicTimer = nil,
		lastDigestWhisper = 0,
		lastRumorAt = nil,
		lastRumorKind = nil,
		lastMismatch = nil,
		timeReplyQueue = {},
		pathReplyQueue = {},
		replyBusy = false,
		rumors = {},
		gossipTimer = nil,
		lastSend = 0,
		merkleDirty = true,
		timeRoot = nil,
		timeBuckets = nil,
		pathRoot = nil,
		pathBuckets = nil,
		timeKeyLists = nil,
		pathKeyLists = nil,
		inbound = {},
		channelId = nil,
		joinTimer = nil,
		joinAttempts = 0,
		loopback = false,
		playerName = nil,
	}
	peersByState[s] = {}
	digestPendingByState[s] = {}
	return s
end
--------------------------------
function AddOn:EnsureSyncState()
	if type(self.sync) ~= "table" then
		self.sync = AddOn.CreateSyncState(self)
	end
	return self.sync
end
--------------------------------
function AddOn:TouchSyncPeer(sender)
	if type(sender) ~= "string" or sender == "" then
		return
	end
	local peers = peersOf(self:EnsureSyncState())
	local isNew = peers[sender] == nil
	peers[sender] = GetTime()
	return isNew
end
--------------------------------
function AddOn:CountSyncPeers()
	local peers = peersOf(self:EnsureSyncState())
	local n = 0
	for _ in pairs(peers) do
		n = n + 1
	end
	return n
end
--------------------------------
function AddOn:RandomRecentSyncPeer(ttl)
	ttl = tonumber(ttl) or 0
	local now = GetTime()
	local list = {}
	for name, seen in pairs(peersOf(self:EnsureSyncState())) do
		if now - seen <= ttl then
			list[#list + 1] = name
		end
	end
	if #list < 1 then
		return nil
	end
	return list[math.random(1, #list)]
end
--------------------------------
function AddOn:WipeSyncPeers()
	local s = self.sync
	if type(s) ~= "table" then
		return
	end
	local peers = peersByState[s]
	if peers then
		wipe(peers)
	end
end
--------------------------------
local function digestPendingOf(s)
	if type(s) ~= "table" then
		return nil
	end
	local pending = digestPendingByState[s]
	if not pending then
		pending = {}
		digestPendingByState[s] = pending
	end
	return pending
end
--------------------------------
function AddOn:IsSyncPeerDigestPending(sender)
	local pending = digestPendingOf(self.sync)
	return pending and pending[sender] == true
end
--------------------------------
function AddOn:MarkSyncPeerDigestPending(sender)
	if type(sender) ~= "string" or sender == "" then
		return
	end
	digestPendingOf(self:EnsureSyncState())[sender] = true
end
--------------------------------
function AddOn:ClearSyncPeerDigestPending(sender)
	local pending = digestPendingOf(self.sync)
	if pending then
		pending[sender] = nil
	end
end
--------------------------------
function AddOn:WipeSyncPeerDigestPending()
	local pending = digestPendingOf(self.sync)
	if pending then
		wipe(pending)
	end
end
