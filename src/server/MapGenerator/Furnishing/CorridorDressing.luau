--[[
	LOCKDOWN :: CorridorDressing
	Lights, signage and environment objects for corridor cells, plus the global marker pass
	that guarantees map-wide minimums (cameras, gas valves, event sockets, hide spots, loot,
	food, entity spawns, level specific markers).

	Corridor props are wall mounted or shallow so the free corridor width never drops below
	the transport minimum (GenerationDefaults.requirements.transportMinWidth).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Constants = require(Shared.Constants)

local PropLibrary = require(script.Parent.Parent.Props.PropLibrary)
local LightFixtures = require(script.Parent.Parent.Geometry.LightFixtures)
local Shell = require(script.Parent.Parent.Geometry.Shell)
local Markers = require(script.Parent.Parent.Markers)
local LayoutValidator = require(script.Parent.Parent.LayoutValidator)

local CorridorDressing = {}

local DIRS = Constants.DIRS
local CELL = Constants.CELL_SIZE

------------------------------------------------------------------------------ wall helpers

local function inwardVec(seg): Vector3
	if seg.axis == "x" then
		return Vector3.new(0, 0, seg.inward)
	end
	return Vector3.new(seg.inward, 0, 0)
end

-- CFrame on the interior wall face, LookVector into the corridor (prop front)
local function wallFrame(seg, along: number, y: number, depth: number?): CFrame
	local n = inwardVec(seg)
	local face = seg.fixed + seg.inward * (0.5 + (depth or 0))
	local pos = if seg.axis == "x" then Vector3.new(along, y, face) else Vector3.new(face, y, along)
	return CFrame.lookAt(pos, pos + n)
end

-- reserves an interval on a wall segment; returns along position or nil
local function claim(room, seg, width: number, y0: number, y1: number)
	room.claims = room.claims or {}
	local list = room.claims[seg]
	if list == nil then
		list = {}
		room.claims[seg] = list
	end
	local len = seg.to - seg.from
	if len < width + 1 then
		return nil
	end
	for _ = 1, 6 do
		local along = room.rng:range(seg.from + width / 2 + 0.5, seg.to - width / 2 - 0.5)
		local ok = true
		for _, c in ipairs(list) do
			if along - width / 2 < c.b and along + width / 2 > c.a and y0 < c.y1 and y1 > c.y0 then
				ok = false
				break
			end
		end
		if ok then
			table.insert(list, { a = along - width / 2 - 0.3, b = along + width / 2 + 0.3, y0 = y0, y1 = y1 })
			return along
		end
	end
	return nil
end

local function pickSeg(room, minLen: number, filter)
	local segs = room.info.wallSegs or {}
	local cand = {}
	for _, s in ipairs(segs) do
		if s.to - s.from >= minLen and (filter == nil or filter(s)) then
			table.insert(cand, s)
		end
	end
	if #cand == 0 then
		return nil
	end
	return cand[room.rng:int(1, #cand)]
end

-- mounts prop `name` on a corridor wall. Returns model or nil.
local function mountOnWall(ctx, room, name: string, opts)
	opts = opts or {}
	local def = PropLibrary.get(name)
	local seg = opts.seg or pickSeg(room, def.size.X + 1, opts.filter)
	if seg == nil then
		return nil
	end
	local h = opts.height or def.mount or (def.size.Y / 2)
	if def.mount or opts.height then
		-- never poke through low ceilings (Depths tunnels)
		h = math.min(h, room.info.ceilRel - 0.3 - def.size.Y / 2)
	end
	local y0 = room.info.floorY
	local floorProp = def.mount == nil and opts.height == nil
	if floorProp then
		-- floor props eat corridor width: keep transportMinWidth + 1 stud free in every cell
		local used = (room.intrusion or 0) + def.size.Z + 0.2
		if room.info.cls.w - used < ctx.cfg.transportMinWidth + 1 then
			return nil
		end
	end
	local along = claim(room, seg, def.size.X, if floorProp then 0 else h - def.size.Y / 2, if floorProp then def.size.Y else h + def.size.Y / 2)
	if along == nil then
		return nil
	end
	local y = if floorProp then y0 else y0 + h
	if floorProp then
		room.intrusion = (room.intrusion or 0) + def.size.Z + 0.2
	end
	local cf = wallFrame(seg, along, y, def.size.Z / 2)
	return PropLibrary.place(ctx, room, name, cf, opts)
end
CorridorDressing.mountOnWall = mountOnWall

------------------------------------------------------------------------------ navigation

-- multi source BFS: for every placement the opening that leads towards the nearest target
local function navField(ctx, isTarget)
	local q, head = {}, 1
	local dist, nextDir = {}, {}
	for id, info in pairs(ctx.info) do
		if isTarget(info) then
			dist[id] = 0
			table.insert(q, info)
		end
	end
	table.sort(q, function(a, b)
		return a.id < b.id
	end)
	while head <= #q do
		local v = q[head]
		head += 1
		for _, op in ipairs(v.openings) do
			local u = op.other
			if op.o.kind ~= "secret" and dist[u.id] == nil then
				dist[u.id] = dist[v.id] + 1
				for _, uop in ipairs(u.openings) do
					if uop.other == v then
						nextDir[u.id] = uop.d
						break
					end
				end
				table.insert(q, u)
			end
		end
	end
	return dist, nextDir
end

function CorridorDressing.prepare(ctx)
	ctx.nav = {}
	local function tagged(tag)
		return function(info)
			return info.m ~= nil and info.m.tags[tag] == true
		end
	end
	ctx.nav.SafeRoom = { navField(ctx, tagged("SafeRoom")) }
	ctx.nav.Exit = { navField(ctx, tagged("Exit")) }
	ctx.nav.Workshop = { navField(ctx, tagged("Workshop")) }
	ctx.nav.Start = { navField(ctx, tagged("Entry")) }
end

local SIGN_TEXT = {
	SafeRoom = "SAFE ROOM", Exit = "TRANSIT", Workshop = "WORKSHOP",
}

local function directionSign(ctx, room, target: string)
	local nav = ctx.nav[target]
	local d = nav[2][room.roomId]
	if d == nil then
		return
	end
	local dv = Constants.dirVector(d)
	local seg = pickSeg(room, 6, function(s)
		return (s.axis == "x") == (d % 2 == 0)
	end)
	if seg == nil then
		return
	end
	local n = inwardVec(seg)
	local right = n:Cross(Vector3.yAxis)
	local arrowRight = dv:Dot(-right) > 0
	local text = if arrowRight then SIGN_TEXT[target] .. "  ->" else "<-  " .. SIGN_TEXT[target]
	mountOnWall(ctx, room, "directionSign", { seg = seg, text = text, height = math.min(room.info.ceilRel - 1.4, 7.8) })
end

------------------------------------------------------------------------------ per cell

function CorridorDressing.dress(ctx, room)
	local info = room.info
	local p = info.p
	local th = ctx.theme
	local st = th.style
	local rng = room.rng
	local cls = info.cls
	local style = cls.style
	local geo = info.corridor
	local armCount = 0
	for _ in pairs(geo.arms) do
		armCount += 1
	end
	local straightAxis = nil
	if armCount == 2 then
		if geo.arms[0] and geo.arms[2] then
			straightAxis = "x"
		elseif geo.arms[1] and geo.arms[3] then
			straightAxis = "z"
		end
	end
	local cx, cz, y0, ceilY = geo.cx, geo.cz, info.floorY, info.ceilY
	local wb = room.wb
	local ri = p.runIndex or 1

	-- lights --------------------------------------------------------------
	local every = th.fixtureEvery or 1
	local lit = (ri % every == 0) or armCount >= 3
	if style == "duct" then
		if ri % 3 == 1 then
			LightFixtures.ceiling(ctx, room, wb, CFrame.new(cx, ceilY, cz), { kind = "caged", priority = 1, rangeMul = 0.6, brightnessMul = 0.6 })
		end
	elseif th.fixture == "sconce" then
		local n = 0
		for _ = 1, 2 do
			local seg = pickSeg(room, 3)
			if seg then
				local along = claim(room, seg, 1.5, 6, 8.5)
				if along then
					LightFixtures.sconce(ctx, room, wb, wallFrame(seg, along, y0 + 7), { priority = 1 })
					n += 1
				end
			end
		end
		if armCount >= 3 then
			LightFixtures.ceiling(ctx, room, wb, CFrame.new(cx, ceilY, cz), { kind = "pendant", priority = 1 })
		end
		room.litByFixture = n > 0
	elseif lit then
		LightFixtures.ceiling(ctx, room, wb, CFrame.new(cx, ceilY, cz), { priority = 1 })
		room.litByFixture = true
	end
	if ri % 4 == 2 and style ~= "duct" then
		local seg = pickSeg(room, 3)
		if seg then
			local h = math.min(cls.ceil - 1.2, 9)
			local along = claim(room, seg, 1.6, h - 0.8, h + 0.8)
			if along then
				LightFixtures.emergency(ctx, room, wb, wallFrame(seg, along, y0 + h))
				if ctx.lightTheme.emergencyOn then
					Markers.add(ctx, room, "LightIsland", CFrame.new(cx, y0 + 0.1, cz), { Reason = "EmergencyLight" })
				end
			end
		end
	end

	-- navigation markers -------------------------------------------------------
	Markers.add(ctx, room, "PatrolNode", CFrame.new(cx, y0 + 0.1, cz), { GraphDistance = p.graphDistance or -1 })
	if style == "duct" then
		Markers.add(ctx, room, "VentShortcutCandidate", CFrame.new(cx, y0 + 0.5, cz), { VentLinkId = "RUN" .. tostring(p.run) })
		if ctx.levelId == "Maintenance" or ctx.levelId == "Depths" then
			Markers.add(ctx, room, "VentEncounterPoint", CFrame.new(cx, ceilY - 0.5, cz), { InDuct = true })
		end
		return
	end

	-- signage -------------------------------------------------------------------
	if ri % 10 == 3 then
		directionSign(ctx, room, "SafeRoom")
	elseif ri % 10 == 8 then
		directionSign(ctx, room, if rng:chance(0.5) then "Exit" else "Workshop")
	end
	if room.sectorBoundary then
		mountOnWall(ctx, room, "paintedSign", { text = "SECTOR " .. (p.sectorId or "?"), width = 10, height = math.min(cls.ceil - 2, 7.5) })
	end

	-- level dressing --------------------------------------------------------------
	local wide = cls.w >= 10
	local lv = ctx.levelId
	if st.pipes and straightAxis then
		local len = CELL
		local off = cls.w / 2 - 1
		for i, sgn in ipairs({ -1, 1 }) do
			if i == 1 or st.pipeBundle then
				local pos = if straightAxis == "x" then Vector3.new(cx, ceilY - 1.2, cz + sgn * off) else Vector3.new(cx + sgn * off, ceilY - 1.2, cz)
				local cf = CFrame.new(pos) * (if straightAxis == "x" then CFrame.identity else CFrame.Angles(0, math.pi / 2, 0))
				wb:cyl(len, 0.9, cf, th.pipe, { collide = false, shadow = false, name = "Pipe" })
				wb:cyl(len, 0.5, cf * CFrame.new(0, -0.9, 0), th.pipe, { collide = false, shadow = false, name = "Pipe" })
			end
		end
	end
	if st.cableTray and straightAxis and rng:chance(0.7) then
		local seg = pickSeg(room, 18, function(s)
			return s.axis == straightAxis
		end)
		if seg then
			local along = (seg.from + seg.to) / 2
			PropLibrary.place(ctx, room, "cableTray", wallFrame(seg, along, y0 + math.min(cls.ceil - 1.5, 9), 0.7), { length = seg.to - seg.from - 0.5 })
		end
	end
	if st.grate and style == "main" and ri % 2 == 0 then
		PropLibrary.place(ctx, room, "floorGrate", CFrame.new(cx, y0, cz))
	end
	if (st.wet or 0) > 0 and rng:chance(st.wet * 0.5) then
		PropLibrary.place(ctx, room, "puddle", CFrame.new(cx + rng:range(-2, 2), y0, cz + rng:range(-2, 2)))
	end
	if (st.damage or 0) > 0 and rng:chance(st.damage * 0.35) then
		PropLibrary.place(ctx, room, "debris", CFrame.new(cx + rng:range(-1.5, 1.5), y0, cz + rng:range(-1.5, 1.5)))
	end
	if (st.missingTiles or 0) > 0 and st.dropCeiling and rng:chance(st.missingTiles * 0.5) then
		Shell.missingTile(ctx, wb, Vector3.new(cx + rng:range(-2, 2), 0, cz + rng:range(-2, 2)), ceilY, y0, rng)
	end
	if (st.overturned or 0) > 0 and wide and rng:chance(st.overturned * 0.2) then
		-- knocked over chair against a wall (inside the corridor width budget)
		local mdl = mountOnWall(ctx, room, "chair")
		if mdl then
			local pivot = mdl:GetPivot()
			local base = CFrame.new(pivot.Position.X, y0, pivot.Position.Z) * pivot.Rotation
			local t = base * CFrame.new(0, 1, 0) * CFrame.Angles(math.rad(-84), 0, 0) * base:Inverse()
			for _, d in ipairs(mdl:GetDescendants()) do
				if d:IsA("BasePart") then
					d.CFrame = t * d.CFrame
					d.CanCollide = false -- decor only: never narrows the walkway
				end
			end
			mdl:SetAttribute("Overturned", true)
		end
	end
	if (st.peeling or 0) > 0 and rng:chance(st.peeling * 0.3) then
		mountOnWall(ctx, room, "wallStain")
	end
	if st.hangingCables and rng:chance(0.2) then
		PropLibrary.place(ctx, room, "hangingCables", CFrame.new(cx, y0, cz), { height = cls.ceil })
	end

	if lv == "Arrival" or lv == "Return" then
		if rng:chance(0.18) then
			mountOnWall(ctx, room, "painting", { height = math.min(5, cls.ceil - 3) })
		end
		if wide and rng:chance(0.08) then
			mountOnWall(ctx, room, if rng:chance(0.5) then "waitingChairs" else "plant")
		end
		if rng:chance(0.04) then
			mountOnWall(ctx, room, "mirror")
		end
	elseif lv == "Maintenance" or lv == "Blackout" then
		if rng:chance(0.1) then
			mountOnWall(ctx, room, "valveWheel")
		end
		if rng:chance(0.05) then
			mountOnWall(ctx, room, "fuseBox")
		end
		if rng:chance(0.04) then
			mountOnWall(ctx, room, "emergencyBox")
		end
		if wide and rng:chance(0.08) then
			mountOnWall(ctx, room, "barrel")
		end
		if lv == "Blackout" and rng:chance(0.05) then
			mountOnWall(ctx, room, "mirror")
		end
	elseif lv == "Illusion" then
		if rng:chance(0.3) then
			mountOnWall(ctx, room, "painting", { height = math.min(5.5, cls.ceil - 3) })
		end
		if wide and rng:chance(0.12) then
			mountOnWall(ctx, room, "mannequin")
		elseif wide and rng:chance(0.08) then
			mountOnWall(ctx, room, "armchair")
		end
		if rng:chance(0.03) then
			mountOnWall(ctx, room, "mirror")
		end
		if cls.w >= 14 then
			PropLibrary.place(ctx, room, "rug", CFrame.new(cx, y0, cz) * (if straightAxis == "z" then CFrame.Angles(0, math.pi / 2, 0) else CFrame.identity))
		end
	elseif lv == "Depths" then
		if rng:chance(0.08) then
			mountOnWall(ctx, room, "valveWheel")
		end
		if style ~= "main" and rng:chance(0.22) then
			-- wall niche: dark recess usable as hiding spot (Buried / players)
			local seg = pickSeg(room, 5)
			if seg then
				local along = claim(room, seg, 3, 0, 6)
				if along then
					local cf = wallFrame(seg, along, y0 + 3)
					wb:box(Vector3.new(3, 6, 0.1), cf * CFrame.new(0, 0, -0.06), Color3.fromRGB(8, 8, 8),
						{ collide = false, shadow = false, name = "NicheShadow" })
					Markers.add(ctx, room, "WallNiche", cf * CFrame.new(0, 0, -0.6), {})
					Markers.add(ctx, room, "HideSpot", cf * CFrame.new(0, -1.5, -0.8), { HideType = "WallNiche" })
				end
			end
		end
	end
	if ctx.levelId ~= "Illusion" and rng:chance(if lv == "Maintenance" or lv == "Depths" then 0.14 else 0.05) then
		local seg = pickSeg(room, 4)
		if seg then
			local along = claim(room, seg, 3, 0.4, 2.4)
			if along then
				PropLibrary.place(ctx, room, "wallVent", wallFrame(seg, along, y0 + 1.4, 0.2))
			end
		end
	end
	if rng:chance(0.06) then
		mountOnWall(ctx, room, "speaker", { height = math.min(cls.ceil - 1.2, 9) })
	end
	if armCount >= 3 and rng:chance(0.45) then
		CorridorDressing.camera(ctx, room)
	end
	-- dark corridor cells (no working light) become DarkNiche candidates
	if not room.litByFixture and rng:chance(0.35) then
		Markers.add(ctx, room, "DarkNiche", CFrame.new(cx, y0 + 1.5, cz), {})
	end
	-- Crawler ceiling paths in Depths
	if lv == "Depths" and style ~= "duct" then
		Markers.add(ctx, room, "CeilingMovementPath", CFrame.new(cx, ceilY - 0.4, cz), { PathId = "C" .. tostring(p.run), PathIndex = ri })
	end
end

-- ceiling camera in a corridor corner
function CorridorDressing.camera(ctx, room)
	local geo = room.info.corridor
	local hw = geo.w / 2 - 0.8
	local sx = if room.rng:chance(0.5) then 1 else -1
	local sz = if room.rng:chance(0.5) then 1 else -1
	local x, z = geo.cx + sx * hw, geo.cz + sz * hw
	local cf = CFrame.new(x, room.info.ceilY - 0.3, z) * CFrame.Angles(0, math.atan2(sx, sz), 0)
	return PropLibrary.place(ctx, room, "securityCamera", cf)
end

------------------------------------------------------------------------------ global pass

local function corridorRooms(ctx)
	local list = {}
	for _, room in ipairs(ctx.roomList) do
		if room.info.isCorridor and room.info.cls.style ~= "duct" then
			table.insert(list, room)
		end
	end
	return list
end

local function moduleRooms(ctx, filter)
	local list = {}
	for _, room in ipairs(ctx.roomList) do
		if not room.info.isCorridor and (filter == nil or filter(room)) then
			table.insert(list, room)
		end
	end
	return list
end

function CorridorDressing.globalPass(ctx)
	local req = ctx.cfg.requirements
	local rng = ctx.globalRng
	local corr = corridorRooms(ctx)
	rng:shuffle(corr)
	local function count(t)
		return Markers.count(ctx, t)
	end
	-- security camera mounts
	local i = 1
	while count("SecurityCameraMount") < req.securityCameraMounts and i <= #corr do
		CorridorDressing.camera(ctx, corr[i])
		i += 1
	end
	-- gas valves (EventSocket GasValve)
	local function gasValves()
		local n = 0
		for _, e in ipairs(ctx.markerIndex.EventSocket or {}) do
			if e.attrs and e.attrs.EventType == "GasValve" then
				n += 1
			end
		end
		return n
	end
	i = 1
	while gasValves() < req.gasValvesMin and i <= #corr do
		mountOnWall(ctx, corr[i], "valveWheel")
		i += 1
	end
	-- generic event sockets at junctions
	i = 1
	while count("EventSocket") < req.eventSockets and i <= #corr do
		local g = corr[i].info.corridor
		Markers.add(ctx, corr[i], "EventSocket", CFrame.new(g.cx, corr[i].info.floorY + 0.1, g.cz), { EventType = "Breach" })
		i += 1
	end
	-- hide spots
	local hideTarget = math.max(ctx.cfg.hideSlots, (ctx.lv.markerMinimums or {}).HideSpot or 0)
	i = 1
	while count("HideSpot") < hideTarget and i <= #corr do
		local room = corr[i]
		if room.info.cls.w >= 10 then
			mountOnWall(ctx, room, "locker")
		end
		i += 1
	end
	-- loot slots (map-wide), food sources, crafting slots
	local rooms = moduleRooms(ctx, function(r)
		return r.info.m.cat == "room" and not r.info.m.tags.Containment
	end)
	rng:shuffle(rooms)
	i = 1
	while count("LootSpawn") < ctx.cfg.lootSlots and #rooms > 0 do
		local room = rooms[(i - 1) % #rooms + 1]
		local cv = room.canvas
		if cv then
			local wcf = table.remove(room.surfaces)
			if wcf then
				Markers.add(ctx, room, "LootSpawn", wcf * CFrame.new(0, 0.3, 0), { LootTier = "Common" })
			else
				cv:marker("LootSpawn", cv.rng:range(-cv.hx + 2, cv.hx - 2), 0.3, cv.rng:range(-cv.hz + 2, cv.hz - 2), { LootTier = "Common", OnFloor = true })
			end
		end
		i += 1
		if i > 400 then
			break
		end
	end
	i = 1
	while count("FoodSource") < ctx.cfg.foodSources and i <= #rooms do
		local cv = rooms[i].canvas
		if cv and not cv:againstWall("vendingMachine", { tries = 10 }) then
			cv:mount("dumbwaiter", { tries = 10 })
		end
		i += 1
	end
	i = 1
	while count("CraftingStation") < ctx.cfg.craftingSlots and i <= #rooms do
		local cv = rooms[i].canvas
		if cv then
			cv:againstWall("workbench", { tries = 10 })
		end
		i += 1
	end
	-- entity spawn candidates: rooms far away from the start, never safe rooms
	local cands = moduleRooms(ctx, function(r)
		return r.entityCandidate == true
	end)
	table.sort(cands, function(a, b)
		local da, db = a.info.p.graphDistance or 0, b.info.p.graphDistance or 0
		if da ~= db then
			return da > db
		end
		return a.roomId < b.roomId
	end)
	local need = req.entitySpawnCandidates
	for k = 1, math.min(#cands, need * 2) do
		local room = cands[k]
		Markers.add(ctx, room, "EntitySpawnCandidate", room.lb.frame * CFrame.new(0, 0.1, 0), { Rank = k })
	end
	-- sightlines along long straight corridor runs
	local _, runs = LayoutValidator.straightRuns(ctx.layout)
	table.sort(runs, function(a, b)
		if a.length ~= b.length then
			return a.length > b.length
		end
		if a.start.x ~= b.start.x then
			return a.start.x < b.start.x
		end
		return a.start.z < b.start.z
	end)
	local made = 0
	local maxRuns = math.max(ctx.lv.sightlineCount or 2, ((ctx.lv.markerMinimums or {}).SightlineAnchor or 0) // 2 + 1)
	for _, run in ipairs(runs) do
		if made >= maxRuns then
			break
		end
		if run.length >= (ctx.lv.sightlineMin or 5) then
			local dv = DIRS[run.axis]
			local s = run.start
			local e = { x = s.x + dv.x * (run.length - 1), y = s.y, z = s.z + dv.z * (run.length - 1) }
			local ra = ctx.roomAtCell(s)
			local rb = ctx.roomAtCell(e)
			if ra and rb then
				local pa = Constants.cellCenter(s.x, s.y, s.z) + Vector3.new(0, 5, 0)
				local pb = Constants.cellCenter(e.x, e.y, e.z) + Vector3.new(0, 5, 0)
				Markers.add(ctx, ra, "SightlineAnchor", CFrame.lookAt(pa, pb), { End = "A", Length = run.length * CELL })
				Markers.add(ctx, rb, "SightlineAnchor", CFrame.lookAt(pb, pa), { End = "B", Length = run.length * CELL })
				Markers.add(ctx, rb, "ApparitionPoint", CFrame.lookAt(pb - Vector3.new(0, 4.9, 0), pa - Vector3.new(0, 4.9, 0)), { Length = run.length * CELL })
				Markers.add(ctx, ra, "ApparitionPoint", CFrame.lookAt(pa - Vector3.new(0, 4.9, 0), pb - Vector3.new(0, 4.9, 0)), { Length = run.length * CELL })
				made += 1
			end
		end
	end
	-- level specific minimums that still fall short get generic placements in corridors
	local mins = ctx.lv.markerMinimums or {}
	local fillers = {
		MirrorEncounterPoint = "mirror", VentEncounterPoint = "wallVent", NoiseSource = nil,
		DistractionPoint = "alarmButton", DecorFigureSocket = "mannequin", SeatedFigureSocket = "armchair",
	}
	local minKeys = {}
	for markerType in pairs(mins) do
		table.insert(minKeys, markerType)
	end
	table.sort(minKeys) -- deterministic order (RNG use depends on it)
	for _, markerType in ipairs(minKeys) do
		local minimum = mins[markerType]
		local prop = fillers[markerType]
		local k = 1
		while count(markerType) < minimum and k <= #corr do
			local room = corr[k]
			if prop then
				mountOnWall(ctx, room, prop)
			else
				local g = room.info.corridor
				local y = if markerType == "CeilingMovementPath" then room.info.ceilY - 0.4 else room.info.floorY + 1.5
				Markers.add(ctx, room, markerType, CFrame.new(g.cx, y, g.cz), { Filler = true })
			end
			k += 1
		end
	end
end

return CorridorDressing
