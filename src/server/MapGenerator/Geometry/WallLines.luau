--[[
	LOCKDOWN :: WallLines
	Builds straight wall runs with openings. A wall line is described in WORLD space:

	  {
	    axis   = "x" | "z",   -- direction the wall runs along
	    fixed  = number,      -- world coordinate of the wall's centre plane on the other axis
	    from, to = number,    -- extent along `axis`
	    y0, y1  = number,     -- bottom (floor top) and top of the wall
	    inward  = 1 | -1,     -- sign of the interior side on the fixed axis (decoration side)
	    thick   = number,     -- thickness (default 1)
	    openings = { { center, width, bottom, top, kind, conn } ... }
	    decor   = bool        -- wainscot / baseboard etc.
	    storeyFloors = { y... } -- floors along this wall (for multi storey walls, decor per floor)
	  }

	Openings are cut fully through the wall. Overlapping openings are merged into one group
	(horizontal union), stacked openings on different storeys are supported.
]]

local Builder = require(script.Parent.Builder)

local WallLines = {}

local function cfAt(line, along: number, y: number, offset: number?)
	local fixed = line.fixed + (offset or 0) * line.inward
	if line.axis == "x" then
		return CFrame.new(along, y, fixed)
	else
		return CFrame.new(fixed, y, along)
	end
end

local function sizeOf(line, len: number, h: number, thick: number)
	if line.axis == "x" then
		return Vector3.new(len, h, thick)
	else
		return Vector3.new(thick, h, len)
	end
end

-- solid block of wall between a..b (along) and ya..yb (height) incl. decoration
local function solid(b, theme, line, a: number, bEnd: number, ya: number, yb: number, decorFloors)
	local len = bEnd - a
	local h = yb - ya
	if len < 0.05 or h < 0.05 then
		return
	end
	local thick = line.thick or 1
	local mid = (a + bEnd) / 2
	local st = theme.style
	local surfUpper = line.surfUpper or theme.wallUpper
	local surfLower = line.surfLower or theme.wallLower
	local split = nil
	if line.decor and st.wainscot then
		-- find the floor this block starts on (for multi storey walls)
		for _, fy in ipairs(decorFloors) do
			if ya <= fy + 0.01 and yb > fy + st.wainscotHeight then
				split = fy + st.wainscotHeight
			end
		end
	end
	if split then
		b:box(sizeOf(line, len, split - ya, thick), cfAt(line, mid, (ya + split) / 2), surfLower, { name = "Wall" })
		b:box(sizeOf(line, len, yb - split, thick), cfAt(line, mid, (split + yb) / 2), surfUpper, { name = "Wall" })
	else
		b:box(sizeOf(line, len, h, thick), cfAt(line, mid, (ya + yb) / 2), surfUpper, { name = "Wall" })
	end
	if not line.decor then
		return
	end
	-- interior decoration strips (only where the block touches a floor)
	for _, fy in ipairs(decorFloors) do
		if ya <= fy + 0.01 and yb >= fy + 1 then
			local off = thick / 2 + 0.12
			b:box(sizeOf(line, len, 0.9, 0.24), cfAt(line, mid, fy + 0.45, off), theme.baseboard,
				{ collide = false, shadow = false, name = "Baseboard" })
			if split and st.chairRail then
				b:box(sizeOf(line, len, 0.3, 0.3), cfAt(line, mid, fy + st.wainscotHeight, thick / 2 + 0.15),
					theme.trim, { collide = false, shadow = false, name = "Rail" })
			end
			if st.lowerBand and not split then
				b:box(sizeOf(line, len, 0.5, 0.12), cfAt(line, mid, fy + (st.lowerBandHeight or 3), thick / 2 + 0.06),
					st.lowerBand, { collide = false, shadow = false, name = "Band" })
			end
		end
	end
end

-- groups overlapping openings
local function groupOpenings(openings)
	local list = {}
	for _, o in ipairs(openings) do
		table.insert(list, { a = o.center - o.width / 2, b = o.center + o.width / 2, items = { o } })
	end
	table.sort(list, function(p, q)
		return p.a < q.a
	end)
	local groups = {}
	for _, g in ipairs(list) do
		local last = groups[#groups]
		if last and g.a < last.b - 0.01 then
			last.b = math.max(last.b, g.b)
			for _, it in ipairs(g.items) do
				table.insert(last.items, it)
			end
		else
			table.insert(groups, g)
		end
	end
	for _, g in ipairs(groups) do
		table.sort(g.items, function(p, q)
			return p.bottom < q.bottom
		end)
	end
	return groups
end

--[[
	Builds the line. Returns list of {a, b, bottom, top, opening} for each cut (used by
	Doors to place frames) in world space coordinates along the axis.
]]
function WallLines.build(b, theme, line)
	local decorFloors = line.storeyFloors or { line.y0 }
	local groups = groupOpenings(line.openings or {})
	local cursor = line.from
	local cuts = {}
	for _, g in ipairs(groups) do
		local ga = math.max(g.a, line.from)
		local gb = math.min(g.b, line.to)
		if gb - ga > 0.05 then
			solid(b, theme, line, cursor, ga, line.y0, line.y1, decorFloors)
			local y = line.y0
			for _, o in ipairs(g.items) do
				local bottom = math.max(o.bottom, y)
				local top = math.min(o.top, line.y1)
				solid(b, theme, line, ga, gb, y, bottom, decorFloors)
				table.insert(cuts, { a = ga, b = gb, bottom = bottom, top = top, opening = o })
				y = math.max(y, top)
			end
			solid(b, theme, line, ga, gb, y, line.y1, {})
			cursor = gb
		end
	end
	solid(b, theme, line, cursor, line.to, line.y0, line.y1, decorFloors)
	return cuts
end

-- World CFrame at the centre of a cut, facing the interior (LookVector = into the room)
function WallLines.cutFrame(line, cut, y: number)
	local mid = (cut.a + cut.b) / 2
	local pos = if line.axis == "x" then Vector3.new(mid, y, line.fixed) else Vector3.new(line.fixed, y, mid)
	local inwardVec = if line.axis == "x" then Vector3.new(0, 0, line.inward) else Vector3.new(line.inward, 0, 0)
	return CFrame.lookAt(pos, pos + inwardVec)
end

return WallLines
