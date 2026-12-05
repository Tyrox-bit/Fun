--[[
	LOCKDOWN :: MapValidator
	Validation of the BUILT map (after geometry, furnishing and markers). Complements the
	layout validation (LayoutValidator, codes V01..V13). Codes B01..B13, see
	docs/VALIDATION_RULES.md.

	Structural checks run while the map is not yet parented (counts, markers, budgets).
	Physical checks (raycasts) need the map inside Workspace: validatePhysical().
]]

local PathfindingService = game:GetService("PathfindingService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Constants = require(Shared.Constants)

local Markers = require(script.Parent.Markers)

local MapValidator = {}

local CELL = Constants.CELL_SIZE
local STOREY = Constants.STOREY_HEIGHT

local function err(res, code: string, message: string)
	table.insert(res.errors, { code = code, message = message })
end
local function warnf(res, code: string, message: string)
	table.insert(res.warnings, { code = code, message = message })
end

local function attrCount(ctx, markerType: string, attr: string, value: any): number
	local n = 0
	for _, e in ipairs(ctx.markerIndex[markerType] or {}) do
		if e.attrs and e.attrs[attr] == value then
			n += 1
		end
	end
	return n
end

--------------------------------------------------------------------------- structural

function MapValidator.validateStructure(ctx)
	local res = { errors = {}, warnings = {} }
	local cfg = ctx.cfg
	local req = cfg.requirements
	local perf = cfg.performance
	local c = function(t)
		return Markers.count(ctx, t)
	end

	-- B10/B11: recipe or furnishing errors are hard failures (no silent failures)
	for _, e in ipairs(ctx.buildErrors) do
		err(res, e.code, e.message)
	end

	-- B01/B02 budgets
	local stats = ctx.buildStats
	if stats.parts > perf.maxParts then
		err(res, "B01_PART_BUDGET", string.format("%d parts > budget %d", stats.parts, perf.maxParts))
	elseif stats.parts > perf.maxParts * 0.85 then
		warnf(res, "B01_PART_BUDGET", string.format("%d parts (> 85%% of budget %d)", stats.parts, perf.maxParts))
	end
	if stats.lightsActive > perf.maxDynamicLights then
		err(res, "B02_LIGHT_BUDGET", string.format("%d active lights > budget %d", stats.lightsActive, perf.maxDynamicLights))
	end
	if stats.shadowLights > perf.maxShadowLights then
		err(res, "B02_LIGHT_BUDGET", string.format("%d shadow casting lights > budget %d", stats.shadowLights, perf.maxShadowLights))
	end
	if stats.lightsCulled > 0 then
		warnf(res, "B02_LIGHT_BUDGET", string.format("%d low priority lights disabled by the light budget", stats.lightsCulled))
	end

	-- B03 required markers
	local function need(markerType: string, minimum: number, code: string?)
		local have = c(markerType)
		if have < minimum then
			err(res, code or "B03_MARKERS", string.format("%s: %d < required %d", markerType, have, minimum))
		end
	end
	if c("LevelEntry") ~= 1 then
		err(res, "B03_MARKERS", string.format("LevelEntry: %d (exactly 1 required)", c("LevelEntry")))
	end
	need("DevSpawn", 1)
	need("ExitPoint", 1)
	need("LevelTransition", 1)
	need("PlayerSpawnCandidate", req.playerSpawnCandidates)
	need("EntitySpawnCandidate", req.entitySpawnCandidates)
	need("SecurityCameraMount", req.securityCameraMounts)
	need("SecurityMonitor", 1)
	need("EventSocket", req.eventSockets)
	need("CraftingStation", cfg.craftingSlots)
	need("LootSpawn", cfg.lootSlots)
	need("FoodSource", cfg.foodSources)
	need("HideSpot", cfg.hideSlots)
	need("SupplyLift", cfg.counts.SupplyLift)
	need("SecretRoom", cfg.counts.Secret)
	need("PatrolNode", 20)
	need("ConnectionPoint", 1)
	if attrCount(ctx, "EventSocket", "EventType", "GasValve") < req.gasValvesMin then
		err(res, "B03_MARKERS", string.format("GasValve event sockets: %d < required %d",
			attrCount(ctx, "EventSocket", "EventType", "GasValve"), req.gasValvesMin))
	end
	for markerType, minimum in pairs(ctx.lv.markerMinimums or {}) do
		need(markerType, minimum, "B03_LEVEL_MARKERS")
	end

	-- containment: exactly three cells A, B, C
	local labels = {}
	for _, e in ipairs(ctx.markerIndex.ContainmentCell or {}) do
		local l = e.attrs and e.attrs.ContainmentLabel
		labels[l] = (labels[l] or 0) + 1
	end
	if c("ContainmentCell") ~= 3 or labels.A ~= 1 or labels.B ~= 1 or labels.C ~= 1 then
		err(res, "B04_CONTAINMENT", string.format("containment cells %d, labels A=%s B=%s C=%s (need exactly one each)",
			c("ContainmentCell"), tostring(labels.A), tostring(labels.B), tostring(labels.C)))
	end
	need("ContainmentHoldPoint", 3, "B04_CONTAINMENT")

	-- B05 safe rooms: 4 sleep slots, a hide spot (locker), a lockable security door each
	local safeRooms = 0
	for _, room in ipairs(ctx.roomList) do
		local m = room.info.m
		if m and m.tags.SafeRoom then
			safeRooms += 1
			local slots = Markers.count(ctx, "SleepSlot", room.roomId)
			if slots ~= 4 then
				err(res, "B05_SAFEROOM", string.format("safe room %d has %d sleep slots (exactly 4 required)", room.roomId, slots))
			end
			if Markers.count(ctx, "HideSpot", room.roomId) < 1 then
				err(res, "B05_SAFEROOM", string.format("safe room %d has no locker / hide spot", room.roomId))
			end
			local secure = false
			for _, op in ipairs(room.info.openings) do
				if op.o.kind == "security" then
					secure = true
				end
			end
			if not secure then
				err(res, "B05_SAFEROOM", string.format("safe room %d has no lockable security door", room.roomId))
			end
		end
	end
	if safeRooms < cfg.counts.SafeRoom then
		err(res, "B05_SAFEROOM", string.format("%d safe rooms < required %d", safeRooms, cfg.counts.SafeRoom))
	end
	if safeRooms < 8 then
		err(res, "B05_SAFEROOM", "fewer than 8 safe rooms cannot cover 7 sleep cycles with one spare")
	end
	if c("SafeRoomCandidate") ~= safeRooms then
		err(res, "B05_SAFEROOM", "SafeRoomCandidate markers do not match the number of safe rooms")
	end

	-- B06 door integrity: every opening is cut in both placements
	for _, o in ipairs(ctx.openings) do
		for _, side in ipairs({ o.a, o.b }) do
			local ok = false
			if side.isCorridor then
				ok = side.corridor ~= nil and side.corridor.arms[if side == o.a then o.d else Constants.opposite(o.d)] ~= nil
			else
				for _, cut in ipairs(side.cuts or {}) do
					if cut.opening.op.o == o then
						ok = true
						break
					end
				end
			end
			if not ok then
				err(res, "B06_DOOR_INTEGRITY", string.format("opening %d not cut into placement %d", o.id, side.id))
			end
		end
		if o.height < 6.5 then
			err(res, "B06_DOOR_INTEGRITY", string.format("opening %d is only %.1f studs high", o.id, o.height))
		end
		if o.width < 4.9 then
			err(res, "B06_DOOR_INTEGRITY", string.format("opening %d is only %.1f studs wide", o.id, o.width))
		end
	end
	return res
end

--------------------------------------------------------------------------- physical

local function castParams(map: Instance)
	local p = RaycastParams.new()
	p.FilterType = Enum.RaycastFilterType.Include
	p.FilterDescendantsInstances = { map }
	p.RespectCanCollide = true
	p.IgnoreWater = true
	return p
end

function MapValidator.validatePhysical(ctx, opts)
	opts = opts or {}
	local res = { errors = {}, warnings = {} }
	local map = ctx.root
	local params = castParams(map)
	local floorFails, ceilFails, openFails, widthFails = 0, 0, 0, 0
	local function report(code, fails, label, list)
		if fails > 0 then
			err(res, code, string.format("%d %s; first: %s", fails, label, table.concat(list, ", ")))
		end
	end
	local floorList, ceilList, openList, widthList = {}, {}, {}, {}

	for _, room in ipairs(ctx.roomList) do
		local info = room.info
		local m = info.m
		local skipUpper = m and (m.cat == "hall" or m.cat == "stairs" or m.cat == "ladder")
		for _, cell in ipairs(info.p.cells) do
			if not (skipUpper and cell.y > info.minY) then
				local base = Constants.cellCenter(cell.x, cell.y, cell.z)
				-- sample slightly off centre so pillars / props in the exact centre do not matter
				local probe = base + Vector3.new(1.3, 0, 1.7)
				if info.isCorridor then
					probe = base
				end
				local down = workspace:Raycast(probe + Vector3.new(0, 3, 0), Vector3.new(0, -6, 0), params)
				if down == nil then
					floorFails += 1
					if #floorList < 5 then
						table.insert(floorList, string.format("(%d,%d,%d)", cell.x, cell.y, cell.z))
					end
				end
				local up = workspace:Raycast(probe + Vector3.new(0, 2, 0), Vector3.new(0, info.ceilY - base.Y + 2, 0), params)
				if up == nil then
					ceilFails += 1
					if #ceilList < 5 then
						table.insert(ceilList, string.format("(%d,%d,%d)", cell.x, cell.y, cell.z))
					end
				end
			end
		end
		-- walkway width in corridors (both axes through the centre, at hip height)
		if info.isCorridor and info.cls.style ~= "duct" then
			local g = info.corridor
			local centre = Vector3.new(g.cx, info.floorY + 3, g.cz)
			local function reach(dir: Vector3): number
				local hit = workspace:Raycast(centre, dir * CELL, params)
				return if hit then hit.Distance else CELL
			end
			local wx = reach(Vector3.xAxis) + reach(-Vector3.xAxis)
			local wz = reach(Vector3.zAxis) + reach(-Vector3.zAxis)
			local narrow = math.min(wx, wz)
			if narrow < ctx.cfg.transportMinWidth - 0.05 then
				widthFails += 1
				if #widthList < 5 then
					table.insert(widthList, string.format("cell %d: %.1f studs", info.id, narrow))
				end
			end
		end
	end
	-- openings must be passable at walking height
	for _, o in ipairs(ctx.openings) do
		local dir = Constants.dirVector(o.d)
		local start = o.centre + Vector3.new(0, 3, 0) - dir * 3
		local hit = workspace:Raycast(start, dir * 6, params)
		if hit then
			openFails += 1
			if #openList < 5 then
				table.insert(openList, string.format("door %d blocked by %s", o.id, hit.Instance:GetFullName()))
			end
		end
	end
	report("B07_FLOOR", floorFails, "cells without floor", floorList)
	report("B08_CEILING", ceilFails, "cells without ceiling", ceilList)
	report("B09_OPENING_BLOCKED", openFails, "blocked openings", openList)
	report("B10_WALKWAY_WIDTH", widthFails, "corridor cells narrower than the transport minimum", widthList)

	-- B12 geometry must stay inside the grid bounds (no stray parts)
	local h = (ctx.cfg.gridHalf + 1) * CELL
	local cf, size = map:GetBoundingBox()
	local mn, mx = cf.Position - size / 2, cf.Position + size / 2
	if mn.X < -h - 4 or mx.X > h + 4 or mn.Z < -h - 4 or mx.Z > h + 4 or mn.Y < -STOREY or mx.Y > (ctx.lv.storeys + 1) * STOREY + 4 then
		err(res, "B12_BOUNDS", string.format("map geometry exceeds the grid bounds (%s .. %s)", tostring(mn), tostring(mx)))
	end

	-- B13 optional path test with the engine's pathfinding (warnings only, see docs)
	if opts.pathfinding then
		local entry = (ctx.markerIndex.DevSpawn or {})[1]
		if entry then
			local targets = {}
			for _, t in ipairs({ "SafeRoomCandidate", "ContainmentCell", "ExitPoint" }) do
				for _, e in ipairs(ctx.markerIndex[t] or {}) do
					table.insert(targets, { name = t, cf = e.att.WorldCFrame })
				end
			end
			local failed = {}
			for _, t in ipairs(targets) do
				local path = PathfindingService:CreatePath({ AgentRadius = 1.6, AgentHeight = 5.5, AgentCanJump = true, WaypointSpacing = 8 })
				local ok = pcall(function()
					path:ComputeAsync(entry.att.WorldPosition, t.cf.Position + Vector3.new(0, 0.5, 0))
				end)
				if not ok or path.Status ~= Enum.PathStatus.Success then
					table.insert(failed, t.name)
				end
			end
			if #failed > 0 then
				warnf(res, "B13_PATHFINDING", string.format("%d/%d targets not reached by PathfindingService: %s (navmesh limits on ramps/ladders possible, check manually)",
					#failed, #targets, table.concat(failed, ", ")))
			end
			res.pathTargets = #targets
			res.pathFailed = #failed
		end
	end
	return res
end

return MapValidator
