local AddOn = _G[select(1, ...)]
--------------------------------
-- World-yard Ramer–Douglas–Peucker. Dense in-flight samples are compressed
-- at persist and again for the sync wire. Vertices stay on the recorded path.
local DEFAULT_EPSILON = 20
local DEFAULT_MAX_POINTS = 48
--------------------------------
local function copyPoint(p)
	return {
		x = p.x,
		y = p.y,
		z = p.z,
		instanceID = p.instanceID,
	}
end
--------------------------------
local function densePoints(samples)
	local points = {}
	for i = 1, #samples do
		local p = samples[i]
		if type(p) == "table" then
			local x, y = tonumber(p.x), tonumber(p.y)
			if x and y then
				points[#points + 1] = {
					x = x,
					y = y,
					z = p.z,
					instanceID = p.instanceID,
				}
			end
		end
	end
	return points
end
--------------------------------
local function perpDist(px, py, ax, ay, bx, by)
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
local function rdpKeep(points, epsilon)
	local n = #points
	local keep = {}
	keep[1] = true
	keep[n] = true
	if n <= 2 then
		return keep
	end
	local stack = { { 1, n } }
	while #stack > 0 do
		local range = stack[#stack]
		stack[#stack] = nil
		local first, last = range[1], range[2]
		local ax, ay = points[first].x, points[first].y
		local bx, by = points[last].x, points[last].y
		local maxDist, maxI = 0, nil
		for i = first + 1, last - 1 do
			local d = perpDist(points[i].x, points[i].y, ax, ay, bx, by)
			if d > maxDist then
				maxDist = d
				maxI = i
			end
		end
		if maxI and maxDist > epsilon then
			keep[maxI] = true
			stack[#stack + 1] = { first, maxI }
			stack[#stack + 1] = { maxI, last }
		end
	end
	return keep
end
--------------------------------
local function collectKept(points, keep)
	local out = {}
	for i = 1, #points do
		if keep[i] then
			out[#out + 1] = copyPoint(points[i])
		end
	end
	return out
end
--------------------------------
local function runRdp(points, epsilon)
	return collectKept(points, rdpKeep(points, epsilon))
end
--------------------------------
local function capPoints(points, maxPoints)
	local n = #points
	if n <= maxPoints then
		return points
	end
	local out = { copyPoint(points[1]) }
	if maxPoints == 2 then
		out[2] = copyPoint(points[n])
		return out
	end
	for i = 1, maxPoints - 2 do
		local idx = 1 + math.floor(i * (n - 1) / (maxPoints - 1) + 0.5)
		if idx <= 1 then
			idx = 2
		elseif idx >= n then
			idx = n - 1
		end
		out[#out + 1] = copyPoint(points[idx])
	end
	out[#out + 1] = copyPoint(points[n])
	return out
end
--------------------------------
function AddOn:SimplifyFlightPath(samples, epsilon, maxPoints)
	if type(samples) ~= "table" then
		return nil
	end
	local points = densePoints(samples)
	local n = #points
	if n < 1 then
		return nil
	end
	if n <= 2 then
		local out = {}
		for i = 1, n do
			out[i] = copyPoint(points[i])
		end
		return out
	end
	epsilon = tonumber(epsilon) or DEFAULT_EPSILON
	if not epsilon or epsilon < 0 then
		epsilon = DEFAULT_EPSILON
	end
	maxPoints = math.floor(tonumber(maxPoints) or DEFAULT_MAX_POINTS)
	if maxPoints < 2 then
		maxPoints = 2
	end
	local out = runRdp(points, epsilon)
	if #out <= maxPoints then
		return out
	end
	local lo, hi = epsilon, epsilon
	while #runRdp(points, hi) > maxPoints and hi < 1e7 do
		hi = hi * 2
	end
	out = runRdp(points, hi)
	for _ = 1, 20 do
		local mid = (lo + hi) / 2
		local cand = runRdp(points, mid)
		if #cand > maxPoints then
			lo = mid
		else
			hi = mid
			out = cand
		end
	end
	if #out > maxPoints then
		return capPoints(out, maxPoints)
	end
	return out
end
