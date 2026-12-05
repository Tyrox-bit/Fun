--[[
	LOCKDOWN :: Structures
	Walkable vertical structures and special room geometry, built in the module's local,
	unrotated frame (origin = centre of the module footprint at floor height):

	  stairs        straight stairwell (1 x 2 x 3 cells): lower landing N, ramp, upper landing S
	  ladder        ladder shaft (1 x 2 x 1): climbable truss to an upper landing
	  hallRing      multi storey halls: perimeter catwalk at storey 2 + staircase + railings
	  arc           curved corridor piece (corridor_arc)

	Stair treads are visual only (no collision); an invisible wedge underneath is the walkable
	surface, so humanoids never get stuck on step edges. Returns rectangles {x0, x1, z0, z1}
	that furnishing must keep free.
]]

local Builder = require(script.Parent.Builder)

local Structures = {}

local STOREY = 24

-- visual steps + wedge collider rising along +Z from (z0, 0) to (z1, rise), x centred at xc
local function flight(ctx, b, xc: number, width: number, z0: number, z1: number, rise: number, base: number?)
	local th = ctx.theme
	local y0 = base or 0
	local len = z1 - z0
	local steps = math.max(4, math.floor(rise / 1.2 + 0.5))
	local run = len / steps
	local stepRise = rise / steps
	for i = 1, steps do
		local h = stepRise * i
		b:box(Vector3.new(width, h, run), CFrame.new(xc, y0 + h / 2, z0 + run * (i - 0.5)), th.floorHard,
			{ collide = false, name = "Step", shadow = i % 3 == 0 })
		b:box(Vector3.new(width, 0.12, 0.35), CFrame.new(xc, y0 + h + 0.06, z0 + run * (i - 1) + 0.2), th.metal,
			{ collide = false, shadow = false, name = "Nosing" })
	end
	-- walkable ramp: wedge, full height at +Z
	b:collider(Vector3.new(width, rise, len), CFrame.new(xc, y0 + rise / 2, z0 + len / 2), "wedge")
	return { x0 = xc - width / 2, x1 = xc + width / 2, z0 = z0, z1 = z1 }
end

local function railing(ctx, b, p0: Vector3, p1: Vector3, height: number?)
	local th = ctx.theme
	local hgt = height or 3.4
	local d = p1 - p0
	local len = d.Magnitude
	if len < 0.5 then
		return
	end
	local dir = d.Unit
	local cf = CFrame.lookAt((p0 + p1) / 2, (p0 + p1) / 2 + dir)
	local surf = if th.style.hazardStripes then { mat = "Metal", color = th.hazard } else th.metal
	b:box(Vector3.new(0.3, 0.3, len), cf * CFrame.new(0, hgt, 0), surf, { name = "Handrail", shadow = false })
	b:box(Vector3.new(0.2, 0.2, len), cf * CFrame.new(0, hgt * 0.5, 0), surf, { name = "MidRail", shadow = false })
	local posts = math.max(1, math.floor(len / 4))
	for i = 0, posts do
		local pos = p0 + dir * (len * i / posts)
		b:box(Vector3.new(0.3, hgt, 0.3), CFrame.new(pos + Vector3.new(0, hgt / 2, 0)), surf, { name = "Post", shadow = false })
	end
	-- invisible barrier so players cannot fall through the rails
	b:box(Vector3.new(0.4, hgt, len), cf * CFrame.new(0, hgt / 2, 0), nil, { transparency = 1, shadow = false, name = "RailBarrier" })
end
Structures.railing = railing

-- Straight stairwell: N socket (storey 0) at -Z, S socket (storey 1) at +Z
function Structures.stairs(ctx, room)
	local b = room.lb
	local th = ctx.theme
	local W, D = room.info.W, room.info.D
	local inner = W - 2
	local landing = 12
	local z0 = -D / 2 + 1 + landing
	local z1 = D / 2 - 1 - landing
	local reserved = {}
	table.insert(reserved, flight(ctx, b, 0, inner, z0, z1, STOREY))
	-- upper landing slab
	b:box(Vector3.new(inner, 1, landing), CFrame.new(0, STOREY - 0.5, z1 + landing / 2), th.floorHard, { name = "Landing" })
	table.insert(reserved, { x0 = -W / 2, x1 = W / 2, z0 = z1, z1 = D / 2 })
	table.insert(reserved, { x0 = -W / 2, x1 = W / 2, z0 = -D / 2, z1 = z0 })
	-- wall handrails on both sides of the flight
	for _, s in ipairs({ -1, 1 }) do
		local x = s * (inner / 2 - 0.3)
		local a = Vector3.new(x, 3, z0)
		local c = Vector3.new(x, 3 + STOREY, z1)
		local mid = (a + c) / 2
		b:box(Vector3.new(0.25, 0.25, (c - a).Magnitude), CFrame.lookAt(mid, c), th.metal, { collide = false, name = "WallRail" })
	end
	return reserved
end

-- Ladder shaft: N door storey 0, S door storey 1, landing over the south half
function Structures.ladder(ctx, room)
	local b = room.lb
	local th = ctx.theme
	local W, D = room.info.W, room.info.D
	local inner = W - 2
	local landD = D / 2 - 1
	b:box(Vector3.new(inner, 1, landD), CFrame.new(0, STOREY - 0.5, landD / 2), th.floorAlt or th.floorHard, { name = "Landing" })
	-- truss ladder against the landing edge (climbable)
	local truss = b:truss(STOREY + 2, CFrame.new(0, (STOREY + 2) / 2, -1), th.metal, { name = "Ladder" })
	truss:SetAttribute("Climbable", true)
	-- safety cage hoops
	for y = 8, STOREY + 2, 4 do
		b:box(Vector3.new(3.2, 0.2, 0.2), CFrame.new(0, y, -3.4), th.metalDark, { collide = false, shadow = false })
		b:box(Vector3.new(0.2, 0.2, 2.4), CFrame.new(-1.6, y, -2.2), th.metalDark, { collide = false, shadow = false })
		b:box(Vector3.new(0.2, 0.2, 2.4), CFrame.new(1.6, y, -2.2), th.metalDark, { collide = false, shadow = false })
	end
	railing(ctx, b, Vector3.new(-inner / 2, STOREY, 0), Vector3.new(-1.5, STOREY, 0))
	railing(ctx, b, Vector3.new(1.5, STOREY, 0), Vector3.new(inner / 2, STOREY, 0))
	if th.style.hazardStripes ~= false then
		b:box(Vector3.new(inner, 0.05, 0.8), CFrame.new(0, 0.03, -2.5), { mat = "SmoothPlastic", color = th.hazard },
			{ collide = false, shadow = false, name = "FloorMark" })
	end
	return { { x0 = -W / 2, x1 = W / 2, z0 = -D / 2, z1 = D / 2 } }
end

--[[
	Multi storey hall: catwalk ring on storey 2 + staircase along the west ring. All upper
	sockets of the halls lie on the ring, all ground sockets lie below it.
]]
function Structures.hallRing(ctx, room, ringWidth: number?)
	local b = room.lb
	local th = ctx.theme
	local W, D = room.info.W, room.info.D
	local rw = ringWidth or 6
	local ix0, ix1 = -W / 2 + 1, W / 2 - 1
	local iz0, iz1 = -D / 2 + 1, D / 2 - 1
	local y = STOREY
	local surf = if th.style.grate or th.style.railings then th.floorAlt else th.floorHard
	-- ring slabs: north + south full width, west + east in between
	b:box(Vector3.new(ix1 - ix0, 1, rw), CFrame.new(0, y - 0.5, iz0 + rw / 2), surf, { name = "Catwalk" })
	b:box(Vector3.new(ix1 - ix0, 1, rw), CFrame.new(0, y - 0.5, iz1 - rw / 2), surf, { name = "Catwalk" })
	b:box(Vector3.new(rw, 1, (iz1 - iz0) - 2 * rw), CFrame.new(ix0 + rw / 2, y - 0.5, 0), surf, { name = "Catwalk" })
	b:box(Vector3.new(rw, 1, (iz1 - iz0) - 2 * rw), CFrame.new(ix1 - rw / 2, y - 0.5, 0), surf, { name = "Catwalk" })
	-- support beams under the catwalk
	for _, x in ipairs({ ix0 + rw, ix1 - rw }) do
		for _, z in ipairs({ iz0 + rw, iz1 - rw }) do
			b:box(Vector3.new(0.8, y - 1, 0.8), CFrame.new(x - math.sign(x) * 0.4, (y - 1) / 2, z - math.sign(z) * 0.4), th.metalDark,
				{ name = "Support" })
		end
	end
	-- staircase along the inner edge of the west ring, rising towards north
	local sw = 5
	local sx = ix0 + rw + sw / 2
	local sz0 = iz1 - 4 -- foot of the stair, with an approach area in front of it
	local sz1 = iz0 + rw
	-- flight() rises towards +Z, so build it in a frame rotated 180 degrees around Y
	local fb = b:sub("Staircase", CFrame.new(sx, 0, (sz0 + sz1) / 2) * CFrame.Angles(0, math.pi, 0))
	local len = sz0 - sz1
	flight(ctx, fb, 0, sw, -len / 2, len / 2, y)
	-- railings: ring inner edges (gap where the stair arrives), outer side of the stair
	local yr = y
	railing(ctx, b, Vector3.new(sx + sw / 2, yr, iz0 + rw), Vector3.new(ix1 - rw, yr, iz0 + rw))
	railing(ctx, b, Vector3.new(ix0 + rw, yr, iz1 - rw), Vector3.new(ix1 - rw, yr, iz1 - rw))
	railing(ctx, b, Vector3.new(ix1 - rw, yr, iz0 + rw), Vector3.new(ix1 - rw, yr, iz1 - rw))
	railing(ctx, b, Vector3.new(ix0 + rw, yr, iz1 - rw), Vector3.new(ix0 + rw, yr, iz0 + rw + 8))
	-- stair outer handrail (sloped)
	local a = Vector3.new(sx + sw / 2 + 0.2, 3.2, sz0)
	local c = Vector3.new(sx + sw / 2 + 0.2, y + 3.2, sz1)
	b:box(Vector3.new(0.3, 0.3, (c - a).Magnitude), CFrame.lookAt((a + c) / 2, c), th.metal, { collide = false, name = "StairRail" })
	b:box(Vector3.new(0.4, 3.4, (c - a).Magnitude), CFrame.lookAt((a + c) / 2 - Vector3.new(0, 1.6, 0), c - Vector3.new(0, 1.6, 0)),
		nil, { transparency = 1, name = "RailBarrier" })
	room.catwalkY = y
	room.ring = { ix0 = ix0, ix1 = ix1, iz0 = iz0, iz1 = iz1, rw = rw }
	return {
		{ x0 = sx - sw / 2 - 1, x1 = sx + sw / 2 + 1, z0 = sz1 - 1, z1 = sz0 + 1 },
		{ x0 = sx - sw / 2 - 1, x1 = sx + sw / 2 + 3, z0 = sz0, z1 = iz1 }, -- approach area
	}
end

-- Curved corridor piece: path between N socket (x index 1) and W socket (z index 1)
function Structures.arc(ctx, room)
	local b = room.lb
	local th = ctx.theme
	local W, D = room.info.W, room.info.D
	local cx, cz = -W / 2, -D / 2 -- arc centre (north-west corner)
	local rIn, rOut = 25, 35
	local h = room.info.ceilRel + 0.6
	local segs = 7
	for _, r in ipairs({ rIn - 0.5, rOut + 0.5 }) do
		for i = 0, segs - 1 do
			local a0 = (i / segs) * (math.pi / 2)
			local a1 = ((i + 1) / segs) * (math.pi / 2)
			local am = (a0 + a1) / 2
			local len = 2 * r * math.sin((a1 - a0) / 2) + 0.6
			local px, pz = cx + math.cos(am) * r, cz + math.sin(am) * r
			local cf = CFrame.new(px, h / 2, pz) * CFrame.Angles(0, -am, 0)
			b:box(Vector3.new(1, h, len), cf, th.wallUpper, { name = "ArcWall" })
			b:box(Vector3.new(1.3, 0.9, len), cf * CFrame.new(0, -h / 2 + 0.45, 0), th.baseboard,
				{ collide = false, shadow = false, name = "Baseboard" })
		end
	end
	return {
		{ x0 = -W / 2, x1 = W / 2, z0 = -D / 2, z1 = D / 2 },
	}
end

return Structures
