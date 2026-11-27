local AddOn = _G[select(1, ...)]
--------------------------------
local MAX_SMOOTH_SEGMENTS = 200
local MIN_PIXELS_PER_STEP = 8
local FILLET_FRACTION = 0.3
local MAX_FILLET_SHARE = 0.45
local MAX_FILLET_PIXELS = 40
local MIN_TURN_SIN = 0.2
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
				if r >= MIN_PIXELS_PER_STEP then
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
