local AddOn = _G[select(1, ...)]
--------------------------------
local MAX_SMOOTH_SEGMENTS = 200
local MIN_PIXELS_PER_STEP = 8
local DRAW_RDP_PIXELS = 5
local FILLET_FRACTION = 0.35
local MAX_FILLET_SHARE = 0.45
local MAX_FILLET_PIXELS = 40
local MIN_FILLET_PIXELS = 3
local MIN_TURN_SIN = 0.12
local CORRIDOR_WIDTH = 44
--------------------------------
local function isOnMap(x, y)
	return x and y and x >= -0.05 and x <= 1.05 and y >= -0.05 and y <= 1.05
end
--------------------------------
local function segmentVisible(a, b)
	if isOnMap(a.x, a.y) or isOnMap(b.x, b.y) then
		return true
	end
	if (a.x < 0 and b.x > 1) or (a.x > 1 and b.x < 0) or (a.y < 0 and b.y > 1) or (a.y > 1 and b.y < 0) then
		return true
	end
	return false
end
--------------------------------
local function samplesToMapPoints(samples, mapID)
	local points = {}
	for i = 1, #samples do
		local s = samples[i]
		if type(s) == "table" and s.x and s.y then
			local mx, my = AddOn:WorldToMapXY(s.x, s.y, s.instanceID, mapID)
			if mx and my then
				points[#points + 1] = { x = mx, y = my }
			end
		end
	end
	return points
end
--------------------------------
local function distPx(a, b, w, h)
	local dx = (b.x - a.x) * w
	local dy = (b.y - a.y) * h
	return math.sqrt(dx * dx + dy * dy)
end
--------------------------------
local function perpDistPx(p, a, b, w, h)
	local px, py = p.x * w, p.y * h
	local ax, ay = a.x * w, a.y * h
	local bx, by = b.x * w, b.y * h
	local dx, dy = bx - ax, by - ay
	local len2 = dx * dx + dy * dy
	if len2 == 0 then
		dx, dy = px - ax, py - ay
		return math.sqrt(dx * dx + dy * dy)
	end
	local t = ((px - ax) * dx + (py - ay) * dy) / len2
	if t < 0 then
		t = 0
	elseif t > 1 then
		t = 1
	end
	dx = px - (ax + t * dx)
	dy = py - (ay + t * dy)
	return math.sqrt(dx * dx + dy * dy)
end
--------------------------------
-- Drop map samples that sit within DRAW_RDP_PIXELS of the chord. Kept
-- vertices are still recorded samples. 5px stays inside the visible stroke
-- so the map cursor remains on the corridor.
local function simplifyMapPoints(points, w, h)
	local n = #points
	if n <= 2 then
		return points
	end
	local keep = {}
	keep[1] = true
	keep[n] = true
	local stack = { { 1, n } }
	while #stack > 0 do
		local range = stack[#stack]
		stack[#stack] = nil
		local first, last = range[1], range[2]
		local maxDist, maxI = 0, nil
		for i = first + 1, last - 1 do
			local d = perpDistPx(points[i], points[first], points[last], w, h)
			if d > maxDist then
				maxDist = d
				maxI = i
			end
		end
		if maxI and maxDist > DRAW_RDP_PIXELS then
			keep[maxI] = true
			stack[#stack + 1] = { first, maxI }
			stack[#stack + 1] = { maxI, last }
		end
	end
	local out = {}
	for i = 1, n do
		if keep[i] then
			out[#out + 1] = points[i]
		end
	end
	return out
end
--------------------------------
local function quadBezier(ax, ay, cx, cy, bx, by, t)
	local omt = 1 - t
	local omt2 = omt * omt
	local mt = 2 * omt * t
	local t2 = t * t
	return omt2 * ax + mt * cx + t2 * bx, omt2 * ay + mt * cy + t2 * by
end
--------------------------------
-- Round corners in map space. Long legs stay straight; the quadratic
-- fillet sits inside the turn (no overshoot past the recorded vertex).
local function filletPolyline(points, w, h)
	local n = #points
	if n <= 2 then
		return points
	end
	local out = {}
	local function emit(x, y)
		local last = out[#out]
		if last and last.x == x and last.y == y then
			return
		end
		if #out >= MAX_SMOOTH_SEGMENTS then
			return
		end
		out[#out + 1] = { x = x, y = y }
	end
	emit(points[1].x, points[1].y)
	for i = 2, n - 1 do
		if #out >= MAX_SMOOTH_SEGMENTS then
			break
		end
		local p0 = points[i - 1]
		local p1 = points[i]
		local p2 = points[i + 1]
		local d1 = distPx(p0, p1, w, h)
		local d2 = distPx(p1, p2, w, h)
		local filleted = false
		if d1 >= 1 and d2 >= 1 then
			local ux1 = (p1.x - p0.x) * w / d1
			local uy1 = (p1.y - p0.y) * h / d1
			local ux2 = (p2.x - p1.x) * w / d2
			local uy2 = (p2.y - p1.y) * h / d2
			local cross = ux1 * uy2 - uy1 * ux2
			if math.abs(cross) >= MIN_TURN_SIN then
				local r = math.min(d1, d2) * FILLET_FRACTION
				r = math.min(r, d1 * MAX_FILLET_SHARE, d2 * MAX_FILLET_SHARE, MAX_FILLET_PIXELS)
				if r >= MIN_FILLET_PIXELS then
					local s1 = r / d1
					local s2 = r / d2
					local t1x = p1.x - (p1.x - p0.x) * s1
					local t1y = p1.y - (p1.y - p0.y) * s1
					local t2x = p1.x + (p2.x - p1.x) * s2
					local t2y = p1.y + (p2.y - p1.y) * s2
					emit(t1x, t1y)
					local steps = math.max(3, math.min(12, math.floor(r / MIN_PIXELS_PER_STEP + 0.5)))
					if #out + steps > MAX_SMOOTH_SEGMENTS then
						steps = math.max(1, MAX_SMOOTH_SEGMENTS - #out)
					end
					for s = 1, steps - 1 do
						local bx, by = quadBezier(t1x, t1y, p1.x, p1.y, t2x, t2y, s / steps)
						emit(bx, by)
					end
					emit(t2x, t2y)
					filleted = true
				end
			end
		end
		if not filleted then
			emit(p1.x, p1.y)
		end
	end
	local last = points[n]
	emit(last.x, last.y)
	return out
end
--------------------------------
local function drawPolyline(points, frame, startIndex, style)
	local w, h = AddOn:GetFrameDim(frame)
	if not w or not h or w <= 0 or h <= 0 then
		return 0
	end
	local used = 0
	local lineFactor = TAXIROUTE_LINEFACTOR or 1
	local width = 32
	local getLine = AddOn.GetRouteLine
	if style == "corridor" then
		width = CORRIDOR_WIDTH
		getLine = AddOn.GetCorridorLine
	end
	for i = 1, #points - 1 do
		local a = points[i]
		local b = points[i + 1]
		if segmentVisible(a, b) then
			used = used + 1
			local line = getLine(AddOn, startIndex + used - 1)
			if line then
				DrawLine(
					line,
					frame,
					a.x * w,
					(1.0 - a.y) * h,
					b.x * w,
					(1.0 - b.y) * h,
					width,
					lineFactor
				)
				if style == "corridor" then
					line:SetBlendMode("BLEND")
					line:SetVertexColor(1.0, 0.9, 0.45)
					line:SetAlpha(0.45)
				end
				line:Show()
			end
		end
	end
	return used
end
--------------------------------
local function prepareFlightPath(originNodeID, destNodeID, frame)
	if not AddOn:GetShowSmoothRoutes() then
		return
	end
	if not originNodeID or not destNodeID or not frame then
		return
	end
	if not AddOn.GetFlightPath then
		return
	end
	local samples = AddOn:GetFlightPath(originNodeID, destNodeID)
	if type(samples) ~= "table" or #samples < 2 then
		return
	end
	local mapID = AddOn.mapInfo and AddOn.mapInfo.mapID
	if not mapID then
		return
	end
	local w, h = AddOn:GetFrameDim(frame)
	if not w or not h or w <= 0 or h <= 0 then
		return
	end
	local mapPoints = samplesToMapPoints(samples, mapID)
	if #mapPoints < 2 then
		return
	end
	mapPoints = simplifyMapPoints(mapPoints, w, h)
	return filletPolyline(mapPoints, w, h)
end
--------------------------------
function AddOn:DrawSmoothFlightPath(originNodeID, destNodeID, frame, startIndex)
	if not startIndex then
		return 0
	end
	local points = prepareFlightPath(originNodeID, destNodeID, frame)
	if not points then
		return 0
	end
	local ok, used = pcall(drawPolyline, points, frame, startIndex)
	if ok and type(used) == "number" and used > 0 then
		return used
	end
	return 0
end
--------------------------------
function AddOn:DrawCorridorFlightPath(originNodeID, destNodeID, frame, startIndex)
	if not startIndex then
		return 0
	end
	local points = prepareFlightPath(originNodeID, destNodeID, frame)
	if not points then
		return 0
	end
	local ok, used = pcall(drawPolyline, points, frame, startIndex, "corridor")
	if ok and type(used) == "number" and used > 0 then
		return used
	end
	return 0
end
--------------------------------
local IN_FLIGHT_MARKER_SIZE = 14
local IN_FLIGHT_MARKER_TEXTURE = "Interface\\AddOns\\FlightMaster\\assets\\icon.tga"
local IN_FLIGHT_MARKER_START_TINT = { 0.45, 1, 0.45 }
local inFlightPathMarkers
--------------------------------
function AddOn:HideInFlightPathMarkers()
	if not inFlightPathMarkers then
		return
	end
	for i = 1, #inFlightPathMarkers do
		inFlightPathMarkers[i]:Hide()
	end
end
--------------------------------
local function ensureInFlightPathMarkers(anchor)
	local level = (anchor:GetFrameLevel() or 0) + 10
	if inFlightPathMarkers then
		for i = 1, #inFlightPathMarkers do
			local marker = inFlightPathMarkers[i]
			if marker:GetParent() ~= anchor then
				marker:SetParent(anchor)
			end
			pcall(marker.SetFrameLevel, marker, level)
		end
		return inFlightPathMarkers
	end
	local markers = {}
	for i = 1, 2 do
		local marker = CreateFrame("Frame", nil, anchor)
		marker:SetWidth(IN_FLIGHT_MARKER_SIZE)
		marker:SetHeight(IN_FLIGHT_MARKER_SIZE)
		marker:EnableMouse(false)
		pcall(marker.SetFrameLevel, marker, level)
		local tex = marker:CreateTexture(nil, "OVERLAY")
		tex:SetAllPoints()
		tex:SetTexture(IN_FLIGHT_MARKER_TEXTURE)
		if i == 1 then
			local tint = IN_FLIGHT_MARKER_START_TINT
			tex:SetVertexColor(tint[1], tint[2], tint[3])
		end
		marker:Hide()
		markers[i] = marker
	end
	inFlightPathMarkers = markers
	return markers
end
--------------------------------
local function placeInFlightPathMarker(marker, anchor, point, w, h)
	if not marker or not point or not point.x or not point.y then
		if marker then
			marker:Hide()
		end
		return
	end
	marker:ClearAllPoints()
	marker:SetPoint("CENTER", anchor, "BOTTOMLEFT", point.x * w, (1.0 - point.y) * h)
	marker:Show()
end
--------------------------------
local function taxiNodeMapPoint(nodeID)
	local mapID = AddOn.mapInfo and AddOn.mapInfo.mapID
	if not mapID or not AddOn.GetTaxiNodeMapXY then
		return
	end
	local x, y = AddOn:GetTaxiNodeMapXY(nodeID, mapID)
	if x and y then
		return { x = x, y = y }
	end
end
--------------------------------
function AddOn:ShowInFlightPathMarkers(originNodeID, destNodeID, frame)
	if not frame then
		AddOn:HideInFlightPathMarkers()
		return
	end
	local w, h = AddOn:GetFrameDim(frame)
	if not w or not h or w <= 0 or h <= 0 then
		AddOn:HideInFlightPathMarkers()
		return
	end
	local startPoint, endPoint
	local points = prepareFlightPath(originNodeID, destNodeID, frame)
	if points and #points >= 2 then
		startPoint = points[1]
		endPoint = points[#points]
	else
		startPoint = taxiNodeMapPoint(originNodeID)
		endPoint = taxiNodeMapPoint(destNodeID)
	end
	if not startPoint and not endPoint then
		AddOn:HideInFlightPathMarkers()
		return
	end
	local markers = ensureInFlightPathMarkers(frame)
	placeInFlightPathMarker(markers[1], frame, startPoint, w, h)
	placeInFlightPathMarker(markers[2], frame, endPoint, w, h)
end
