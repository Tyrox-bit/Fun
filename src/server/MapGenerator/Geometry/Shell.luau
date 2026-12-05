--[[
	LOCKDOWN :: Shell
	Turns the abstract layout into closed architecture:

	  * Shell.prepare(ctx)      -> ctx.info[placementId] (frames, extents, openings) for every
	                               alive placement, ctx.openings (one per connection)
	  * Shell.buildModule(ctx, info)   floor, ceiling, perimeter walls with cut openings
	  * Shell.buildCorridor(ctx, info) auto-tiled corridor cell: core square + arms per connection

	World conventions (see Constants): cell (x, y, z) spans X in [x*20, x*20+20], Z likewise,
	floor top at y * 24. Room walls stand 1 stud INSIDE their own cells, corridor walls hug the
	corridor class width. Every opening is cut in the walls of BOTH placements it connects, with
	the same centre, width and height, so there are never doors into nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Constants = require(Shared.Constants)
local ModuleRegistry = require(Shared.ModuleRegistry)

local Builder = require(script.Parent.Builder)
local WallLines = require(script.Parent.WallLines)

local CELL = Constants.CELL_SIZE
local STOREY = Constants.STOREY_HEIGHT
local HALF = CELL / 2
local DIRS = Constants.DIRS

local Shell = {}

local DOOR_KINDS = { door = true, double = true, security = true, cell = true, blast = true, secret = true }
Shell.DOOR_KINDS = DOOR_KINDS

------------------------------------------------------------------------------- preparation

local function ceilRel(ctx, p): number
	if p.kind == "corridor" then
		return ctx.layout.classById[p.cls].ceil
	end
	local m = ModuleRegistry.byId[p.moduleId]
	if m.ceil then
		return m.ceil
	end
	return (m.size.y - 1) * STOREY + ctx.lv.roomCeil
end

function Shell.prepare(ctx)
	ctx.info = {}
	ctx.openings = {}
	local layout = ctx.layout
	for _, p in ipairs(layout.placements) do
		if not p.removed then
			local minx, miny, minz = math.huge, math.huge, math.huge
			local maxx, maxy, maxz = -math.huge, -math.huge, -math.huge
			for _, c in ipairs(p.cells) do
				minx, miny, minz = math.min(minx, c.x), math.min(miny, c.y), math.min(minz, c.z)
				maxx, maxy, maxz = math.max(maxx, c.x), math.max(maxy, c.y), math.max(maxz, c.z)
			end
			local info = {
				p = p,
				id = p.id,
				isCorridor = p.kind == "corridor",
				m = if p.kind == "module" then ModuleRegistry.byId[p.moduleId] else nil,
				bx0 = minx * CELL, bx1 = (maxx + 1) * CELL,
				bz0 = minz * CELL, bz1 = (maxz + 1) * CELL,
				minY = miny, maxY = maxy,
				floorY = miny * STOREY,
				openings = {},
			}
			info.ceilRel = ceilRel(ctx, p)
			info.ceilY = info.floorY + info.ceilRel
			local cx, cz = (info.bx0 + info.bx1) / 2, (info.bz0 + info.bz1) / 2
			local rot = if info.m then p.rot else 0
			info.rot = rot
			info.frame = CFrame.new(cx, info.floorY, cz) * CFrame.Angles(0, -rot * math.pi / 2, 0)
			if info.m then
				info.W = info.m.size.x * CELL
				info.D = info.m.size.z * CELL
				info.storeys = info.m.size.y
			else
				info.W, info.D, info.storeys = CELL, CELL, 1
				info.cls = layout.classById[p.cls]
			end
			ctx.info[p.id] = info
		end
	end
	for _, c in ipairs(layout.connections) do
		if not c.removed then
			local ia, ib = ctx.info[c.a], ctx.info[c.b]
			if ia and ib then
				local dv = DIRS[c.d]
				local cellA = c.cell
				local cellB = { x = cellA.x + dv.x, y = cellA.y, z = cellA.z + dv.z }
				local bottom = cellA.y * STOREY
				local localCeilA = ia.ceilY - bottom
				local localCeilB = ib.ceilY - bottom
				local height = math.min(c.height, localCeilA - 0.4, localCeilB - 0.4)
				local width = math.min(c.width, CELL - 2)
				local centre = Vector3.new((cellA.x + 0.5) * CELL + dv.x * HALF, bottom, (cellA.z + 0.5) * CELL + dv.z * HALF)
				local o = {
					conn = c, id = c.id, kind = c.kind, width = width, height = height,
					bottom = bottom, top = bottom + height, centre = centre, d = c.d,
					a = ia, b = ib, cellA = cellA, cellB = cellB,
				}
				table.insert(ctx.openings, o)
				table.insert(ia.openings, { o = o, cell = cellA, d = c.d, other = ib })
				table.insert(ib.openings, { o = o, cell = cellB, d = Constants.opposite(c.d), other = ia })
			end
		end
	end
	-- local (unrotated, room-centred) coordinates of every opening, used by furnishing
	for _, info in pairs(ctx.info) do
		for _, op in ipairs(info.openings) do
			local lp = info.frame:PointToObjectSpace(op.o.centre)
			local ld = info.frame:VectorToObjectSpace(Constants.dirVector(op.d))
			op.localPos = lp
			op.localDir = Vector3.new(math.round(ld.X), 0, math.round(ld.Z))
			op.storey = op.cell.y - info.minY
		end
	end
end

----------------------------------------------------------------------------------- helpers

local function floorSurface(ctx, info)
	local th = ctx.theme
	if info.isCorridor then
		local style = info.cls.style
		if style == "duct" then
			return th.metalDark
		elseif style == "service" then
			return th.floorHard
		end
		return th.floor
	end
	return th.floor
end

-- Ceiling plate + optional drop ceiling grid / coffers between x0..x1, z0..z1 (world)
function Shell.ceiling(ctx, b, x0, x1, z0, z1, y, opts)
	opts = opts or {}
	local th = ctx.theme
	local st = th.style
	local sizeX, sizeZ = x1 - x0, z1 - z0
	local mid = Vector3.new((x0 + x1) / 2, y + 0.3, (z0 + z1) / 2)
	b:box(Vector3.new(sizeX, 0.6, sizeZ), CFrame.new(mid), opts.surf or th.ceiling, { name = "Ceiling" })
	if opts.plain then
		return
	end
	if st.dropCeiling then
		local stepX = sizeX / math.max(1, math.round(sizeX / 8))
		local stepZ = sizeZ / math.max(1, math.round(sizeZ / 8))
		local gx = x0 + stepX
		while gx < x1 - 0.5 do
			b:box(Vector3.new(0.25, 0.12, sizeZ), CFrame.new(gx, y - 0.06, mid.Z), th.ceilingGrid,
				{ collide = false, shadow = false, name = "CeilingGrid" })
			gx += stepX
		end
		local gz = z0 + stepZ
		while gz < z1 - 0.5 do
			b:box(Vector3.new(sizeX, 0.12, 0.25), CFrame.new(mid.X, y - 0.06, gz), th.ceilingGrid,
				{ collide = false, shadow = false, name = "CeilingGrid" })
			gz += stepZ
		end
	elseif st.coffered and not opts.noCoffer then
		b:box(Vector3.new(sizeX, 0.8, 0.6), CFrame.new(mid.X, y - 0.4, mid.Z), th.trim,
			{ collide = false, shadow = false, name = "Beam" })
		b:box(Vector3.new(0.6, 0.8, sizeZ), CFrame.new(mid.X, y - 0.4, mid.Z), th.trim,
			{ collide = false, shadow = false, name = "Beam" })
	elseif st.ribs then
		local gz = z0 + 5
		local alongX = sizeX >= sizeZ
		if alongX then
			local gx = x0 + 5
			while gx < x1 - 1 do
				b:box(Vector3.new(0.8, 1, sizeZ), CFrame.new(gx, y - 0.5, mid.Z), th.metalDark,
					{ collide = false, shadow = false, name = "Rib" })
				gx += 10
			end
		else
			while gz < z1 - 1 do
				b:box(Vector3.new(sizeX, 1, 0.8), CFrame.new(mid.X, y - 0.5, gz), th.metalDark,
					{ collide = false, shadow = false, name = "Rib" })
				gz += 10
			end
		end
	end
end

-- Damaged ceiling: a missing tile (dark void) + a fallen tile on the floor
function Shell.missingTile(ctx, b, pos: Vector3, ceilY: number, floorY: number, rng)
	local th = ctx.theme
	b:box(Vector3.new(4, 0.2, 4), CFrame.new(pos.X, ceilY + 0.05, pos.Z), Color3.fromRGB(12, 12, 12),
		{ collide = false, shadow = false, name = "CeilingHole" })
	local tilt = CFrame.Angles(math.rad(rng:range(-25, 25)), math.rad(rng:range(0, 180)), math.rad(rng:range(-15, 15)))
	b:box(Vector3.new(4, 0.25, 4), CFrame.new(pos.X + rng:range(-2, 2), floorY + 0.5, pos.Z + rng:range(-2, 2)) * tilt,
		th.ceiling, { collide = false, name = "FallenTile" })
end

------------------------------------------------------------------------------------ modules

-- Builds a wall line description for one side of a module bounding box
local function moduleWallLine(info, d: number)
	local y0 = info.floorY
	local y1 = info.ceilY + 0.6
	local line
	if d == 3 then -- north (-Z)
		line = { axis = "x", fixed = info.bz0 + 0.5, from = info.bx0, to = info.bx1, inward = 1 }
	elseif d == 1 then -- south
		line = { axis = "x", fixed = info.bz1 - 0.5, from = info.bx0, to = info.bx1, inward = -1 }
	elseif d == 2 then -- west (-X)
		line = { axis = "z", fixed = info.bx0 + 0.5, from = info.bz0, to = info.bz1, inward = 1 }
	else -- east
		line = { axis = "z", fixed = info.bx1 - 0.5, from = info.bz0, to = info.bz1, inward = -1 }
	end
	line.y0, line.y1 = y0, y1
	line.openings = {}
	line.storeyFloors = { y0 }
	return line
end

function Shell.buildModule(ctx, info, b)
	local th = ctx.theme
	local m = info.m
	local skipFloor = m.cat == "hall" or m.cat == "stairs" or m.cat == "ladder"
	-- floor slab (ground storey of the module)
	b:box(Vector3.new(info.bx1 - info.bx0, 1, info.bz1 - info.bz0),
		CFrame.new((info.bx0 + info.bx1) / 2, info.floorY - 0.5, (info.bz0 + info.bz1) / 2),
		if skipFloor then th.floorHard else floorSurface(ctx, info), { name = "Floor" })
	-- ceiling
	Shell.ceiling(ctx, b, info.bx0 + 1, info.bx1 - 1, info.bz0 + 1, info.bz1 - 1, info.ceilY,
		{ plain = m.cat == "stairs" or m.cat == "ladder" })
	-- walls
	local lines = {}
	for d = 0, 3 do
		lines[d] = moduleWallLine(info, d)
		lines[d].decor = m.cat ~= "ladder"
	end
	for _, op in ipairs(info.openings) do
		local o = op.o
		local line = lines[op.d]
		local along = if line.axis == "x" then o.centre.X else o.centre.Z
		table.insert(line.openings, {
			center = along, width = o.width, bottom = o.bottom, top = o.top, kind = o.kind, op = op,
		})
	end
	info.wallLines = lines
	info.cuts = {}
	for d = 0, 3 do
		local cuts = WallLines.build(b, th, lines[d])
		for _, cut in ipairs(cuts) do
			cut.line = lines[d]
			table.insert(info.cuts, cut)
		end
	end
end

---------------------------------------------------------------------------------- corridors

local function addSeg(list, axis, fixed, a, b2, inward)
	if b2 - a > 0.05 then
		table.insert(list, { axis = axis, fixed = fixed, from = a, to = b2, inward = inward })
	end
end

-- merges colinear touching segments
local function mergeSegs(list)
	table.sort(list, function(p, q)
		if p.axis ~= q.axis then
			return p.axis < q.axis
		end
		if math.abs(p.fixed - q.fixed) > 0.01 then
			return p.fixed < q.fixed
		end
		if p.inward ~= q.inward then
			return p.inward < q.inward
		end
		return p.from < q.from
	end)
	local out = {}
	for _, s in ipairs(list) do
		local last = out[#out]
		if last and last.axis == s.axis and math.abs(last.fixed - s.fixed) < 0.01 and last.inward == s.inward
			and s.from <= last.to + 0.01 then
			last.to = math.max(last.to, s.to)
		else
			table.insert(out, { axis = s.axis, fixed = s.fixed, from = s.from, to = s.to, inward = s.inward })
		end
	end
	return out
end

--[[
	Corridor cell in local coordinates u (along X) / v (along Z) around the cell centre.
	Core = w x w square; an arm to every connected side with width a = min(w, opening width).
]]
function Shell.corridorGeometry(ctx, info)
	local p = info.p
	local w = info.cls.w
	local hw = w / 2
	local c = p.cells[1]
	local cx, cz = (c.x + 0.5) * CELL, (c.z + 0.5) * CELL
	local arms = {}
	for _, op in ipairs(info.openings) do
		local a = math.min(w, op.o.width)
		local prev = arms[op.d]
		if prev == nil or a > prev.a then
			arms[op.d] = { a = a, op = op }
		end
	end
	local segs = {}
	-- d: 0 E(+X) 1 S(+Z) 2 W(-X) 3 N(-Z)
	for d = 0, 3 do
		local dv = DIRS[d]
		local arm = arms[d]
		if dv.x ~= 0 then
			-- wall plane perpendicular to X at x = cx + dx*(hw+0.5), runs along Z
			local fixed = cx + dv.x * (hw + 0.5)
			local inward = -dv.x
			if arm == nil then
				addSeg(segs, "z", fixed, cz - hw - 1, cz + hw + 1, inward)
			elseif arm.a < w - 0.01 then
				addSeg(segs, "z", fixed, cz - hw - 1, cz - arm.a / 2, inward)
				addSeg(segs, "z", fixed, cz + arm.a / 2, cz + hw + 1, inward)
			end
			if arm then
				-- arm side walls run along X from the core edge to the cell edge
				local x0 = cx + dv.x * hw
				local x1 = cx + dv.x * HALF
				local lo, hi = math.min(x0, x1), math.max(x0, x1)
				addSeg(segs, "x", cz - arm.a / 2 - 0.5, lo, hi, 1)
				addSeg(segs, "x", cz + arm.a / 2 + 0.5, lo, hi, -1)
			end
		else
			local fixed = cz + dv.z * (hw + 0.5)
			local inward = -dv.z
			if arm == nil then
				addSeg(segs, "x", fixed, cx - hw - 1, cx + hw + 1, inward)
			elseif arm.a < w - 0.01 then
				addSeg(segs, "x", fixed, cx - hw - 1, cx - arm.a / 2, inward)
				addSeg(segs, "x", fixed, cx + arm.a / 2, cx + hw + 1, inward)
			end
			if arm then
				local z0 = cz + dv.z * hw
				local z1 = cz + dv.z * HALF
				local lo, hi = math.min(z0, z1), math.max(z0, z1)
				addSeg(segs, "z", cx - arm.a / 2 - 0.5, lo, hi, 1)
				addSeg(segs, "z", cx + arm.a / 2 + 0.5, lo, hi, -1)
			end
		end
	end
	return { arms = arms, segs = mergeSegs(segs), cx = cx, cz = cz, w = w }
end

function Shell.buildCorridor(ctx, info, b)
	local th = ctx.theme
	local style = info.cls.style
	local geo = Shell.corridorGeometry(ctx, info)
	info.corridor = geo
	local cx, cz = geo.cx, geo.cz
	local y0, ceilY = info.floorY, info.ceilY
	-- floor (whole cell) and ceiling (whole cell, hidden parts are never visible)
	b:box(Vector3.new(CELL, 1, CELL), CFrame.new(cx, y0 - 0.5, cz), floorSurface(ctx, info), { name = "Floor" })
	local hw = geo.w / 2
	if style == "duct" then
		Shell.ceiling(ctx, b, cx - HALF, cx + HALF, cz - HALF, cz + HALF, ceilY, { surf = th.metalDark, plain = true })
	else
		-- visible ceiling only above the walkable area keeps the grid lines inside the corridor
		Shell.ceiling(ctx, b, cx - hw, cx + hw, cz - hw, cz + hw, ceilY, { plain = style == "service" })
		for d, arm in pairs(geo.arms) do
			local dv = DIRS[d]
			local len = HALF - hw
			if len > 0.05 then
				local mx = cx + dv.x * (hw + len / 2)
				local mz = cz + dv.z * (hw + len / 2)
				local sx = if dv.x ~= 0 then len else arm.a
				local sz = if dv.z ~= 0 then len else arm.a
				Shell.ceiling(ctx, b, mx - sx / 2, mx + sx / 2, mz - sz / 2, mz + sz / 2, ceilY, { plain = true })
			end
		end
		-- cap the remaining void so no light leaks between storeys
		b:box(Vector3.new(CELL, 0.4, CELL), CFrame.new(cx, ceilY + 0.8, cz), th.ceiling,
			{ name = "CeilingCap", shadow = true })
	end
	local surfUpper = if style == "duct" then th.metal elseif style == "service" then th.wallAlt else nil
	local surfLower = if style == "duct" then th.metal elseif style == "service" then th.wallAlt else nil
	for _, s in ipairs(geo.segs) do
		WallLines.build(b, th, {
			axis = s.axis, fixed = s.fixed, from = s.from, to = s.to, inward = s.inward,
			y0 = y0, y1 = ceilY + 0.6, decor = style ~= "duct", openings = {},
			storeyFloors = { y0 }, surfUpper = surfUpper, surfLower = surfLower,
		})
	end
	-- lintels at arm ends where the opening is lower than this corridor's ceiling
	for d, arm in pairs(geo.arms) do
		local o = arm.op.o
		local dv = DIRS[d]
		if ceilY - o.top > 0.05 then
			local px = cx + dv.x * (HALF - 0.3)
			local pz = cz + dv.z * (HALF - 0.3)
			local h = ceilY + 0.6 - o.top
			local size = if dv.x ~= 0 then Vector3.new(0.6, h, arm.a) else Vector3.new(arm.a, h, 0.6)
			b:box(size, CFrame.new(px, o.top + h / 2, pz), surfUpper or th.wallUpper, { name = "Lintel" })
		end
	end
	info.wallSegs = geo.segs
end

return Shell
