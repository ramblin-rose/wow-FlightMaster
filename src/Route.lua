local AddOn = _G[select(1, ...)]
--------------------------------
function AddOn:InitRoute()
	AddOn.routeLines = {}
	AddOn.corridorLines = {}
end
--------------------------------
function AddOn:GetRouteLine(lineIndex)
	local routeLines = AddOn.routeLines
	local line
	if lineIndex > #routeLines then
		line = AddOn.frameRouteMap:CreateTexture(nil, "BACKGROUND")
		line:SetTexture("Interface\\TaxiFrame\\UI-Taxi-Line")
		table.insert(routeLines, line)
	else
		line = routeLines[lineIndex]
	end
	return line
end
--------------------------------
function AddOn:GetCorridorLine(lineIndex)
	local corridorLines = AddOn.corridorLines
	local line
	if lineIndex > #corridorLines then
		line = AddOn.frameRouteMap:CreateTexture(nil, "BACKGROUND")
		-- Same file as taxi hover; Classic will not load a custom PNG, and a
		-- newly added TGA is often invisible until a full client restart.
		line:SetTexture("Interface\\TaxiFrame\\UI-Taxi-Line")
		line:SetBlendMode("BLEND")
		line:SetVertexColor(1.0, 0.9, 0.45)
		line:SetAlpha(0.45)
		table.insert(corridorLines, line)
	else
		line = corridorLines[lineIndex]
	end
	return line
end
--------------------------------
function AddOn:HideRouteLines()
	local routeLines = AddOn.routeLines
	for i = 1, #routeLines do
		AddOn:GetRouteLine(i):Hide()
	end
	local corridorLines = AddOn.corridorLines
	if corridorLines then
		for i = 1, #corridorLines do
			AddOn:GetCorridorLine(i):Hide()
		end
	end
	if AddOn.HideInFlightPathMarkers then
		AddOn:HideInFlightPathMarkers()
	end
end
--------------------------------
function AddOn:PerformRouteLineDraw(line, taxiNodeIndex, routeNodeIndex, frame)
	local srcSlot = TaxiGetNodeSlot(taxiNodeIndex, routeNodeIndex, true)
	local dstSlot = TaxiGetNodeSlot(taxiNodeIndex, routeNodeIndex, false)
	local src = srcSlot and AddOn:GetTaxiNodePosition(srcSlot)
	local dst = dstSlot and AddOn:GetTaxiNodePosition(dstSlot)
	if not dst and routeNodeIndex == GetNumRoutes(taxiNodeIndex) then
		dst = AddOn:GetTaxiNodePosition(taxiNodeIndex)
	end

	if src and dst then
		local w, h = AddOn:GetFrameDim(frame)
		local sx, sy = AddOn:GetPositionXY(src.position)
		local dx, dy = AddOn:GetPositionXY(dst.position)
		if sx and sy and dx and dy and w and h and w > 0 and h > 0 then
			DrawLine(line, frame, sx * w, (1.0 - sy) * h, dx * w, (1.0 - dy) * h, 32, TAXIROUTE_LINEFACTOR)
			line:Show()
		end
	end
end
--------------------------------
local function hideUnusedRouteLines(used)
	local routeLines = AddOn.routeLines
	for i = used + 1, #routeLines do
		AddOn:GetRouteLine(i):Hide()
	end
end
--------------------------------
local function hideUnusedCorridorLines(used)
	local corridorLines = AddOn.corridorLines
	if not corridorLines then
		return
	end
	for i = used + 1, #corridorLines do
		AddOn:GetCorridorLine(i):Hide()
	end
end
--------------------------------
local function drawSmoothOriginDest(originID, destID)
	local frame = AddOn.lineCanvas or AddOn.frameRouteMap
	AddOn:HideRouteLines()
	local used = 0
	if originID and destID and AddOn.DrawSmoothFlightPath then
		used = AddOn:DrawSmoothFlightPath(originID, destID, frame, 1) or 0
	end
	return used, frame
end
--------------------------------
local function drawHopOrSmooth(taxiNodeIndex, routeNodeIndex, frame, startIndex)
	if AddOn.DrawSmoothFlightPath then
		local originID, destID = AddOn:GetHopTaxiNodeIDs(taxiNodeIndex, routeNodeIndex)
		local drawn = AddOn:DrawSmoothFlightPath(originID, destID, frame, startIndex)
		if drawn and drawn > 0 then
			return drawn
		end
	end
	local line = AddOn:GetRouteLine(startIndex)
	if line then
		AddOn:PerformRouteLineDraw(line, taxiNodeIndex, routeNodeIndex, frame)
	end
	return 1
end
--------------------------------
function AddOn:DrawHighlightedRoute(taxiNodeIndex)
	if not taxiNodeIndex or taxiNodeIndex < 1 or taxiNodeIndex > NumTaxiNodes() then
		return
	end
	if TaxiNodeGetType(taxiNodeIndex) ~= "REACHABLE" then
		return
	end

	local numRoutes = GetNumRoutes(taxiNodeIndex)
	if not numRoutes or numRoutes < 1 then
		return
	end

	local originID = AddOn:GetOriginTaxiNodeID()
	local destID = AddOn:GetTaxiNodeIDForSlot(taxiNodeIndex)
	local used, frame = drawSmoothOriginDest(originID, destID)
	if used < 1 then
		for i = 1, numRoutes do
			used = used + drawHopOrSmooth(taxiNodeIndex, i, frame, used + 1)
		end
	end
	hideUnusedRouteLines(used)
end
--------------------------------
function AddOn:DrawInFlightRoute()
	if not AddOn:GetShowSmoothRoutes() then
		AddOn:HideRouteLines()
		return
	end
	local originID, destID = AddOn:GetActiveFlightNodeIDs()
	if not originID or not destID then
		AddOn:HideRouteLines()
		return
	end
	local frame = AddOn.lineCanvas or AddOn.frameRouteMap
	AddOn:HideRouteLines()
	local used = 0
	if AddOn.DrawCorridorFlightPath then
		used = AddOn:DrawCorridorFlightPath(originID, destID, frame, 1) or 0
	end
	if used < 1 and AddOn.DrawSmoothFlightPath then
		used = AddOn:DrawSmoothFlightPath(originID, destID, frame, 1) or 0
		hideUnusedRouteLines(used)
	else
		hideUnusedCorridorLines(used)
	end
	if AddOn.ShowInFlightPathMarkers then
		AddOn:ShowInFlightPathMarkers(originID, destID, frame)
	end
end
--------------------------------
function AddOn:DrawOneHopLines()
	local numNodes = NumTaxiNodes()
	if numNodes > 0 then
		local numLines = 0
		local numSingleHops = 0
		local nodeType
		local originID = AddOn.GetOriginTaxiNodeID and AddOn:GetOriginTaxiNodeID()
		local frame = AddOn.frameRouteMap

		for i = 1, numNodes do
			nodeType = TaxiNodeGetType(i)
			-- Stock Classic/TBC uses GetNumRoutes == 1; TaxiIsDirectFlight is later-only.
			if nodeType == "REACHABLE" and GetNumRoutes(i) == 1 then
				numSingleHops = numSingleHops + 1
				local destID = AddOn.GetTaxiNodeIDForSlot and AddOn:GetTaxiNodeIDForSlot(i)
				local drawn = 0
				if originID and destID and AddOn.DrawSmoothFlightPath then
					drawn = AddOn:DrawSmoothFlightPath(originID, destID, frame, numLines + 1) or 0
				end
				if drawn < 1 then
					drawn = drawHopOrSmooth(i, 1, frame, numLines + 1)
				end
				numLines = numLines + drawn
			end
		end
		hideUnusedRouteLines(numLines)

		if numSingleHops == 0 then
			UIErrorsFrame:AddMessage(ERR_TAXINOPATHS, 1.0, 0.1, 0.1, 1.0)
		end
	end
end
