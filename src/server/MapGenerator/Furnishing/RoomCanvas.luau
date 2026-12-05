--[[
	LOCKDOWN :: RoomCanvas
	Collision-free furnishing helper for one module, working in the module's local, unrotated
	frame (origin = footprint centre at floor height, X across W, Z across D).

	Walkability rules enforced here (independent of the recipe):
	  * a clear zone in front of every ground floor opening (door leaf swing + entry space)
	  * a clear 4 stud walkway from every ground opening to the room centre, and the centre
	    itself, so every door of a room is connected to every other door
	  * structures (stairs, catwalk supports, ladders) reserve their own rectangles
	Props are only placed on free rectangles; wall mounted props avoid openings.
]]

local PropLibrary = require(script.Parent.Parent.Props.PropLibrary)
local Markers = require(script.Parent.Parent.Markers)
local LightFixtures = require(script.Parent.Parent.Geometry.LightFixtures)

local RoomCanvas = {}
RoomCanvas.__index = RoomCanvas

local CELL = 20
local SIDES = { "N", "S", "W", "E" }
local YAW = { N = math.pi, S = 0, W = -math.pi / 2, E = math.pi / 2 }

function RoomCanvas.new(ctx, room)
	local info = room.info
	local self = setmetatable({}, RoomCanvas)
	self.ctx = ctx
	self.room = room
	self.info = info
	self.th = ctx.theme
	self.rng = room.rng
	self.W, self.D = info.W, info.D
	self.hx, self.hz = info.W / 2 - 1, info.D / 2 - 1
	self.ceil = if info.storeys > 1 then info.ceilRel else info.ceilRel
	self.groundCeil = if info.storeys > 1 then 23 else info.ceilRel
	self.rects = {}
	self.mounts = { N = {}, S = {}, W = {}, E = {} }
	self.doors = {}
	self.upperDoors = {}
	for _, op in ipairs(info.openings) do
		local lp, ld = op.localPos, op.localDir
		local side
		if ld.Z < -0.5 then
			side = "N"
		elseif ld.Z > 0.5 then
			side = "S"
		elseif ld.X < -0.5 then
			side = "W"
		else
			side = "E"
		end
		local door = { x = lp.X, z = lp.Z, side = side, width = op.o.width, kind = op.o.kind, storey = op.storey, op = op }
		if op.storey == 0 then
			table.insert(self.doors, door)
			self:reserveDoor(door)
		else
			table.insert(self.upperDoors, door)
			table.insert(self.mounts[side], { a = (if side == "N" or side == "S" then lp.X else lp.Z) - door.width / 2 - 1,
				b = (if side == "N" or side == "S" then lp.X else lp.Z) + door.width / 2 + 1, y0 = 24, y1 = 24 + 10 })
		end
	end
	self:reserve(-2, 2, -2, 2) -- centre
	return self
end

---------------------------------------------------------------------------- reservations

function RoomCanvas:reserve(x0, x1, z0, z1, tag)
	table.insert(self.rects, { x0 = math.min(x0, x1), x1 = math.max(x0, x1), z0 = math.min(z0, z1), z1 = math.max(z0, z1), tag = tag })
end

function RoomCanvas:reserveDoor(door)
	local w = door.width
	local depth = math.max(w + 1, 5)
	local half = w / 2 + 1.5
	local hx, hz = self.hx, self.hz
	if door.side == "N" then
		self:reserve(door.x - half, door.x + half, -hz, -hz + depth, "door")
		self:reserve(door.x - 2, door.x + 2, -hz, 0, "walk")
		self:reserve(math.min(door.x, 0) - 2, math.max(door.x, 0) + 2, -2, 2, "walk")
	elseif door.side == "S" then
		self:reserve(door.x - half, door.x + half, hz - depth, hz, "door")
		self:reserve(door.x - 2, door.x + 2, 0, hz, "walk")
		self:reserve(math.min(door.x, 0) - 2, math.max(door.x, 0) + 2, -2, 2, "walk")
	elseif door.side == "W" then
		self:reserve(-hx, -hx + depth, door.z - half, door.z + half, "door")
		self:reserve(-hx, 0, door.z - 2, door.z + 2, "walk")
		self:reserve(-2, 2, math.min(door.z, 0) - 2, math.max(door.z, 0) + 2, "walk")
	else
		self:reserve(hx - depth, hx, door.z - half, door.z + half, "door")
		self:reserve(0, hx, door.z - 2, door.z + 2, "walk")
		self:reserve(-2, 2, math.min(door.z, 0) - 2, math.max(door.z, 0) + 2, "walk")
	end
	-- doors block wall mounts across their width (full height of the opening + header)
	local along = if door.side == "N" or door.side == "S" then door.x else door.z
	table.insert(self.mounts[door.side], { a = along - w / 2 - 1.2, b = along + w / 2 + 1.2, y0 = 0, y1 = 12 })
end

function RoomCanvas:free(x0, x1, z0, z1): boolean
	if x0 < -self.hx - 0.01 or x1 > self.hx + 0.01 or z0 < -self.hz - 0.01 or z1 > self.hz + 0.01 then
		return false
	end
	for _, r in ipairs(self.rects) do
		if x0 < r.x1 and x1 > r.x0 and z0 < r.z1 and z1 > r.z0 then
			return false
		end
	end
	return true
end

local function footprint(def, yaw: number)
	local s = def.size
	local q = math.round(yaw / (math.pi / 2)) % 2
	if q == 1 then
		return s.Z, s.X
	end
	return s.X, s.Z
end

---------------------------------------------------------------------------- placement

-- Places a floor prop centred at (x, z) with yaw (radians, multiples of 90 degrees)
function RoomCanvas:put(name: string, x: number, z: number, yaw: number?, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	if def == nil then
		return nil
	end
	local y = yaw or 0
	local fx, fz = footprint(def, y)
	local m = opts.margin or 0.3
	local x0, x1, z0, z1 = x - fx / 2 - m, x + fx / 2 + m, z - fz / 2 - m, z + fz / 2 + m
	if not opts.force and not self:free(x0 + m * 0.5, x1 - m * 0.5, z0 + m * 0.5, z1 - m * 0.5) then
		return nil
	end
	if not opts.noReserve then
		self:reserve(x0, x1, z0, z1, name)
	end
	local cf = CFrame.new(x, opts.y or 0, z) * CFrame.Angles(0, y, 0)
	if opts.jitter then
		cf = cf * CFrame.Angles(0, math.rad(self.rng:range(-opts.jitter, opts.jitter)), 0)
	end
	local model = PropLibrary.place(self.ctx, self.room, name, cf, opts)
	if model and opts.overturned then
		-- knocked over: rotate every part around the prop's floor origin
		local w = self.room.lb.frame * cf
		local t = w * CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(84), 0, math.rad(self.rng:range(-20, 20))) * w:Inverse()
		for _, d in ipairs(model:GetDescendants()) do
			if d:IsA("BasePart") then
				d.CFrame = t * d.CFrame
			end
		end
		model:SetAttribute("Overturned", true)
	end
	return model
end

-- Position for a prop with its back against wall `side` at `along` (local coordinate)
function RoomCanvas:wallPos(def, side: string, along: number, inset: number?)
	local s = def.size
	local off = (inset or 0.05) + s.Z / 2
	if side == "N" then
		return along, -self.hz + off
	elseif side == "S" then
		return along, self.hz - off
	elseif side == "W" then
		return -self.hx + off, along
	else
		return self.hx - off, along
	end
end

function RoomCanvas:wallLength(side: string): number
	if side == "N" or side == "S" then
		return self.hx * 2
	end
	return self.hz * 2
end

-- Tries to place a prop against a wall. opts.side fixes the wall, opts.along a position
function RoomCanvas:againstWall(name: string, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	if def == nil then
		return nil
	end
	local tries = opts.tries or 24
	for _ = 1, tries do
		local side = opts.side or SIDES[self.rng:int(1, 4)]
		local half = self:wallLength(side) / 2 - def.size.X / 2 - 0.2
		if half >= 0 then
			local along = opts.along or (math.round(self.rng:range(-half, half) * 2) / 2)
			local x, z = self:wallPos(def, side, along, opts.inset)
			local mdl = self:put(name, x, z, YAW[side], opts)
			if mdl then
				return mdl, side, along
			end
		end
		if opts.along then
			break
		end
	end
	return nil
end

-- Several props side by side along one wall (lockers, shelves). Returns count placed.
function RoomCanvas:row(name: string, count: number, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	local placed = 0
	local sides = if opts.side then { opts.side } else self.rng:shuffle({ "N", "S", "W", "E" })
	for _, side in ipairs(sides) do
		local half = self:wallLength(side) / 2 - def.size.X / 2 - 0.2
		local step = def.size.X + (opts.gap or 0.1)
		local start = if self.rng:chance(0.5) then -half else half - math.floor(2 * half / step) * step
		local a = start
		while a <= half + 0.01 and placed < count do
			local x, z = self:wallPos(def, side, a, opts.inset)
			if self:put(name, x, z, YAW[side], { margin = 0.05, variant = opts.variant, attrs = opts.attrs }) then
				placed += 1
			end
			a += step
		end
		if placed >= count then
			break
		end
	end
	return placed
end

-- Wall mounted prop (uses def.mount as height). Avoids doors and other mounts.
function RoomCanvas:mount(name: string, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	if def == nil then
		return nil
	end
	local h = opts.height or def.mount or 5
	-- keep wall items below the ceiling of this room's ground storey
	h = math.min(h, self.groundCeil - 0.4 - def.size.Y / 2)
	local y0, y1 = h - def.size.Y / 2, h + def.size.Y / 2
	local wanted = opts.width or def.size.X
	for _ = 1, opts.tries or 20 do
		local side = opts.side or SIDES[self.rng:int(1, 4)]
		-- variable width items (painted signs) shrink to fit short walls
		local sizeX = math.min(wanted, self:wallLength(side) - 2)
		if opts.width then
			opts.width = sizeX
		end
		local half = self:wallLength(side) / 2 - sizeX / 2 - 0.3
		if half >= 0 and sizeX > 1 then
			local along = opts.along or self.rng:range(-half, half)
			local a, b = along - sizeX / 2 - 0.2, along + sizeX / 2 + 0.2
			local ok = true
			for _, mnt in ipairs(self.mounts[side]) do
				if a < mnt.b and b > mnt.a and y0 < mnt.y1 and y1 > mnt.y0 then
					ok = false
					break
				end
			end
			if ok and y0 < 4 then
				-- low mounts must not be hidden behind floor furniture
				local x, z = self:wallPos(def, side, along)
				local fx, fz = footprint({ size = Vector3.new(sizeX, def.size.Y, def.size.Z) }, YAW[side])
				ok = self:free(x - fx / 2, x + fx / 2, z - fz / 2 - 0.5, z + fz / 2 + 0.5)
			end
			if ok then
				table.insert(self.mounts[side], { a = a, b = b, y0 = y0, y1 = y1 })
				local x, z = self:wallPos(def, side, along, 0.02)
				local cf = CFrame.new(x, h, z) * CFrame.Angles(0, YAW[side], 0)
				return PropLibrary.place(self.ctx, self.room, name, cf, opts), side, along
			end
		end
		if opts.along then
			break
		end
	end
	return nil
end

-- Random free spot in the interior
function RoomCanvas:scatter(name: string, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	if def == nil then
		return nil
	end
	for _ = 1, opts.tries or 20 do
		local yaw = (self.rng:int(0, 3)) * math.pi / 2
		local fx, fz = footprint(def, yaw)
		local x = self.rng:range(-self.hx + fx / 2 + 0.5, self.hx - fx / 2 - 0.5)
		local z = self.rng:range(-self.hz + fz / 2 + 0.5, self.hz - fz / 2 - 0.5)
		local mdl = self:put(name, x, z, opts.yaw or yaw, opts)
		if mdl then
			return mdl
		end
	end
	return nil
end

-- Prop standing on a recorded surface (desk top, shelf) – no floor reservation
function RoomCanvas:onSurface(name: string, opts)
	local surfaces = self.room.surfaces
	if #surfaces == 0 then
		return nil
	end
	local idx = self.rng:int(1, #surfaces)
	local wcf = table.remove(surfaces, idx)
	local lcf = self.room.lb.frame:ToObjectSpace(wcf)
	return PropLibrary.place(self.ctx, self.room, name, lcf * CFrame.Angles(0, self.rng:range(-0.6, 0.6), 0), opts)
end

---------------------------------------------------------------------------- markers / lights

function RoomCanvas:marker(markerType: string, x: number, y: number, z: number, attrs)
	return Markers.add(self.ctx, self.room, markerType, self.room.lb.frame * CFrame.new(x, y, z), attrs)
end

function RoomCanvas:markerCount(markerType: string): number
	return Markers.count(self.ctx, markerType, self.room.roomId)
end

-- One ceiling fixture per footprint cell (optionally only every n-th, with kind override)
function RoomCanvas:ceilingLights(opts)
	opts = opts or {}
	local info = self.info
	local nx, nz = math.round(self.W / CELL), math.round(self.D / CELL)
	local y = opts.y or info.ceilRel
	local placed = 0
	for i = 0, nx - 1 do
		for j = 0, nz - 1 do
			if opts.every == nil or ((i + j) % opts.every) == 0 then
				local x = (i + 0.5) * CELL - self.W / 2
				local z = (j + 0.5) * CELL - self.D / 2
				LightFixtures.ceiling(self.ctx, self.room, self.room.lb, CFrame.new(x, y, z), {
					kind = opts.kind, priority = opts.priority or 2, rangeMul = opts.rangeMul, brightnessMul = opts.brightnessMul,
					shadows = opts.shadows, forceOn = opts.forceOn,
				})
				placed += 1
			end
		end
	end
	return placed
end

-- Emergency lamp above the first ground door (inside), or on a free wall
function RoomCanvas:emergencyLight()
	local door = self.doors[1]
	local side, along
	if door then
		side = door.side
		along = (if side == "N" or side == "S" then door.x else door.z) + door.width / 2 + 2.2
	else
		side, along = "N", 0
	end
	local x, z
	if side == "N" then
		x, z = along, -self.hz
	elseif side == "S" then
		x, z = along, self.hz
	elseif side == "W" then
		x, z = -self.hx, along
	else
		x, z = self.hx, along
	end
	x = math.clamp(x, -self.hx + 1, self.hx - 1)
	z = math.clamp(z, -self.hz + 1, self.hz - 1)
	local y = math.min(self.groundCeil - 1.5, 9.5)
	local cf = CFrame.new(x, y, z) * CFrame.Angles(0, YAW[side], 0)
	return LightFixtures.emergency(self.ctx, self.room, self.room.lb, cf)
end

-- Sconce pair on a wall (Illusion)
function RoomCanvas:sconces(count: number)
	local placed = 0
	for _ = 1, count * 4 do
		if placed >= count then
			break
		end
		local side = SIDES[self.rng:int(1, 4)]
		local half = self:wallLength(side) / 2 - 2
		local along = self.rng:range(-half, half)
		local ok = true
		for _, mnt in ipairs(self.mounts[side]) do
			if along - 1 < mnt.b and along + 1 > mnt.a and 6 < mnt.y1 and 8 > mnt.y0 then
				ok = false
				break
			end
		end
		if ok then
			table.insert(self.mounts[side], { a = along - 1, b = along + 1, y0 = 6, y1 = 8 })
			local x, z
			if side == "N" then
				x, z = along, -self.hz
			elseif side == "S" then
				x, z = along, self.hz
			elseif side == "W" then
				x, z = -self.hx, along
			else
				x, z = self.hx, along
			end
			local cf = CFrame.new(x, 7, z) * CFrame.Angles(0, YAW[side], 0)
			LightFixtures.sconce(self.ctx, self.room, self.room.lb, cf)
			placed += 1
		end
	end
	return placed
end

-- Free corner positions (for DarkNiche / HideSpot / WallNiche markers)
function RoomCanvas:corners()
	local out = {}
	for _, sx in ipairs({ -1, 1 }) do
		for _, sz in ipairs({ -1, 1 }) do
			local x, z = sx * (self.hx - 1.5), sz * (self.hz - 1.5)
			if self:free(x - 1.2, x + 1.2, z - 1.2, z + 1.2) then
				table.insert(out, Vector3.new(x, 0, z))
			end
		end
	end
	return out
end

RoomCanvas.YAW = YAW
RoomCanvas.SIDES = SIDES

return RoomCanvas
