local AddOn = _G[select(1, ...)]
--------------------------------
local taxiNodePositions = {}
local originTaxiNode
local nodeNameByID = {}
local nodeNameCacheReady = false
--------------------------------
function AddOn:GetTaxiNodeID(node)
	if type(node) ~= "table" then
		return nil
	end
	local id = tonumber(node.nodeID)
	if id and id > 0 then
		return id
	end
end
--------------------------------
function AddOn:ClearTaxiNodePositions()
	wipe(taxiNodePositions)
end
--------------------------------
function AddOn:SetTaxiNodePosition(slot, node)
	if type(slot) ~= "number" then
		return
	end
	taxiNodePositions[slot] = node
end
--------------------------------
function AddOn:GetTaxiNodePosition(slot)
	if type(slot) ~= "number" then
		return nil
	end
	return taxiNodePositions[slot]
end
--------------------------------
function AddOn:SetOriginTaxiNode(node)
	originTaxiNode = node
end
--------------------------------
function AddOn:GetOriginTaxiNode()
	return originTaxiNode
end
--------------------------------
local function rememberTaxiNodeName(node)
	local id = AddOn:GetTaxiNodeID(node)
	if id and type(node.name) == "string" and node.name ~= "" then
		nodeNameByID[id] = node.name
	end
end
--------------------------------
local function ingestTaxiNodeNames(nodes)
	if type(nodes) ~= "table" then
		return
	end
	for _, node in ipairs(nodes) do
		rememberTaxiNodeName(node)
	end
end
--------------------------------
local function addTaxiNameMapID(ids, seen, mapID)
	mapID = tonumber(mapID)
	if mapID and mapID > 0 and not seen[mapID] then
		seen[mapID] = true
		ids[#ids + 1] = mapID
	end
end
--------------------------------
local function taxiNodeNameMapIDs()
	local ids, seen = {}, {}
	if AddOn.mapInfo then
		addTaxiNameMapID(ids, seen, AddOn.mapInfo.mapID)
	end
	if AddOn.GetPlayerContinentMapID then
		addTaxiNameMapID(ids, seen, AddOn:GetPlayerContinentMapID())
	end
	if C_Map and C_Map.GetBestMapForUnit then
		addTaxiNameMapID(ids, seen, C_Map.GetBestMapForUnit("player"))
	end
	if not C_Map or not C_Map.GetMapInfo then
		return ids
	end
	local mapID = ids[1]
	if not mapID then
		return ids
	end
	for _ = 1, 16 do
		local info = C_Map.GetMapInfo(mapID)
		if not info or not info.parentMapID or info.parentMapID == 0 then
			break
		end
		mapID = info.parentMapID
		addTaxiNameMapID(ids, seen, mapID)
	end
	if C_Map.GetMapChildrenInfo then
		local mapType = AddOn.GetContinentMapType and AddOn:GetContinentMapType() or 2
		local ok, children = pcall(C_Map.GetMapChildrenInfo, mapID, mapType)
		if ok and type(children) == "table" then
			for i = 1, #children do
				addTaxiNameMapID(ids, seen, children[i].mapID)
			end
		end
	end
	return ids
end
--------------------------------
function AddOn:RefreshTaxiNodeNameCache()
	wipe(nodeNameByID)
	if originTaxiNode then
		rememberTaxiNodeName(originTaxiNode)
	end
	for _, node in pairs(taxiNodePositions) do
		rememberTaxiNodeName(node)
	end
	if C_TaxiMap then
		local mapIDs = taxiNodeNameMapIDs()
		for i = 1, #mapIDs do
			local mapID = mapIDs[i]
			if C_TaxiMap.GetTaxiNodesForMap then
				local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, mapID)
				if ok then
					ingestTaxiNodeNames(nodes)
				end
			end
			if C_TaxiMap.GetAllTaxiNodes then
				local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
				if ok then
					ingestTaxiNodeNames(nodes)
				end
			end
		end
	end
	nodeNameCacheReady = true
end
--------------------------------
function AddOn:GetTaxiNodeName(nodeID)
	nodeID = tonumber(nodeID)
	if not nodeID then
		return nil
	end
	local name = nodeNameByID[nodeID]
	if name then
		return name
	end
	if not nodeNameCacheReady then
		AddOn:RefreshTaxiNodeNameCache()
	end
	return nodeNameByID[nodeID]
end
--------------------------------
local function lookupNodeIDFromNodes(nodes, name)
	if type(nodes) ~= "table" then
		return nil
	end
	for _, node in ipairs(nodes) do
		if node.name == name then
			local id = AddOn:GetTaxiNodeID(node)
			if id then
				return id
			end
		end
	end
end
--------------------------------
local function lookupNodeIDByName(name)
	if type(name) ~= "string" or name == "" or not C_TaxiMap then
		return nil
	end
	local mapIDs, seen = {}, {}
	local function addMapID(mapID)
		if type(mapID) == "number" and mapID > 0 and not seen[mapID] then
			seen[mapID] = true
			mapIDs[#mapIDs + 1] = mapID
		end
	end
	if GetTaxiMapID then
		addMapID(GetTaxiMapID())
	end
	if AddOn.mapInfo then
		addMapID(AddOn.mapInfo.mapID)
	end
	if AddOn.GetPlayerContinentMapID then
		addMapID(AddOn:GetPlayerContinentMapID())
	end
	for i = 1, #mapIDs do
		local mapID = mapIDs[i]
		if C_TaxiMap.GetAllTaxiNodes then
			local id = lookupNodeIDFromNodes(C_TaxiMap.GetAllTaxiNodes(mapID), name)
			if id then
				return id
			end
		end
		if C_TaxiMap.GetTaxiNodesForMap then
			local id = lookupNodeIDFromNodes(C_TaxiMap.GetTaxiNodesForMap(mapID), name)
			if id then
				return id
			end
		end
	end
end
--------------------------------
function AddOn:GetTaxiNodeIDForSlot(slot)
	if type(slot) ~= "number" or slot < 1 then
		return nil
	end
	local id = AddOn:GetTaxiNodeID(taxiNodePositions[slot])
	if id then
		return id
	end
	if TaxiNodeName then
		return lookupNodeIDByName(TaxiNodeName(slot))
	end
end
--------------------------------
function AddOn:GetHopTaxiNodeIDs(taxiNodeIndex, routeNodeIndex)
	if type(taxiNodeIndex) ~= "number" or type(routeNodeIndex) ~= "number" then
		return nil
	end
	local srcSlot = TaxiGetNodeSlot(taxiNodeIndex, routeNodeIndex, true)
	local dstSlot = TaxiGetNodeSlot(taxiNodeIndex, routeNodeIndex, false)
	local numRoutes = GetNumRoutes(taxiNodeIndex)
	if (not dstSlot or dstSlot < 1) and routeNodeIndex == numRoutes then
		dstSlot = taxiNodeIndex
	end
	local originID
	if routeNodeIndex == 1 then
		originID = AddOn:GetOriginTaxiNodeID()
	end
	if not originID then
		originID = AddOn:GetTaxiNodeIDForSlot(srcSlot)
	end
	local destID
	if routeNodeIndex == numRoutes then
		destID = AddOn:GetTaxiNodeIDForSlot(taxiNodeIndex)
	end
	if not destID then
		destID = AddOn:GetTaxiNodeIDForSlot(dstSlot)
	end
	return originID, destID
end
--------------------------------
function AddOn:GetCurrentTaxiSlot()
	local numNodes = NumTaxiNodes()
	if not numNodes or numNodes < 1 then
		return nil
	end
	for i = 1, numNodes do
		if TaxiNodeGetType(i) == "CURRENT" then
			return i
		end
	end
end
--------------------------------
function AddOn:GetOriginTaxiNodeID()
	local originID = AddOn:GetTaxiNodeID(originTaxiNode)
	if originID then
		return originID
	end
	return AddOn:GetTaxiNodeIDForSlot(AddOn:GetCurrentTaxiSlot())
end
--------------------------------
local function findTaxiNodeByIDOnMap(nodeID, mapID)
	if not mapID or not C_TaxiMap then
		return
	end
	local function search(nodes)
		if type(nodes) ~= "table" then
			return
		end
		for _, node in ipairs(nodes) do
			if AddOn:GetTaxiNodeID(node) == nodeID then
				return node
			end
		end
	end
	if C_TaxiMap.GetTaxiNodesForMap then
		local ok, nodes = pcall(C_TaxiMap.GetTaxiNodesForMap, mapID)
		if ok then
			local node = search(nodes)
			if node then
				return node, mapID
			end
		end
	end
	if C_TaxiMap.GetAllTaxiNodes then
		local ok, nodes = pcall(C_TaxiMap.GetAllTaxiNodes, mapID)
		if ok then
			local node = search(nodes)
			if node then
				return node, mapID
			end
		end
	end
end
--------------------------------
function AddOn:GetTaxiNodeMapXY(nodeID, toMapID)
	nodeID = tonumber(nodeID)
	toMapID = tonumber(toMapID)
	if not nodeID or not toMapID then
		return
	end
	local node, fromMapID = findTaxiNodeByIDOnMap(nodeID, toMapID)
	if not node then
		local mapIDs = taxiNodeNameMapIDs()
		for i = 1, #mapIDs do
			local mapID = mapIDs[i]
			if mapID ~= toMapID then
				node, fromMapID = findTaxiNodeByIDOnMap(nodeID, mapID)
				if node then
					break
				end
			end
		end
	end
	if not node then
		return
	end
	local position = node.position
	if fromMapID and fromMapID ~= toMapID and AddOn.ConvertMapPosition then
		position = AddOn:ConvertMapPosition(position, fromMapID, toMapID)
	end
	if not AddOn.GetPositionXY then
		return
	end
	return AddOn:GetPositionXY(position)
end
