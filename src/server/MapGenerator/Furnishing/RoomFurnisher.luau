--[[
	LOCKDOWN :: RoomFurnisher
	Furnishes one module placement:
	  1. walkable structures (stairs, ladders, hall catwalks, curved walls)
	  2. the recipe for the module's `furnish` id
	  3. guarantees: loot / hide / craft counts from the catalog, role markers per tag
	     (entry, exit, containment, safe room, security, secret, technical ...)
	  4. lights (normal + emergency), level decay (debris, puddles, stains, missing tiles)
	Recipe errors are caught and reported (ctx.buildErrors) – never silently swallowed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Tags = require(Shared.Tags)

local RoomCanvas = require(script.Parent.RoomCanvas)
local Recipes = require(script.Parent.Recipes)
local Structures = require(script.Parent.Parent.Geometry.Structures)
local Shell = require(script.Parent.Parent.Geometry.Shell)
local LightFixtures = require(script.Parent.Parent.Geometry.LightFixtures)
local Markers = require(script.Parent.Parent.Markers)

local RoomFurnisher = {}

-- ordered: the first matching tag wins
local LOOT_TIER = {
	{ "Secret", "Rare" }, { "SafeRoom", "Supplies" }, { "Workshop", "Tools" }, { "Security", "Uncommon" }, { "Storage", "Common" },
}

local function lootTier(m)
	for _, e in ipairs(LOOT_TIER) do
		if m.tags[e[1]] then
			return e[2]
		end
	end
	return "Common"
end

-- free interior floor spot (x, z) or nil
local function freeSpot(cv, size: number)
	for _ = 1, 30 do
		local x = cv.rng:range(-cv.hx + size, cv.hx - size)
		local z = cv.rng:range(-cv.hz + size, cv.hz - size)
		if cv:free(x - size / 2, x + size / 2, z - size / 2, z + size / 2) then
			return x, z
		end
	end
	return nil
end

local function ensureLoot(cv, m)
	local need = (m.loot or 0) - cv:markerCount("LootSpawn")
	local tier = lootTier(m)
	while need > 0 do
		local surfaces = cv.room.surfaces
		local wcf = nil
		if #surfaces > 0 then
			wcf = table.remove(surfaces, cv.rng:int(1, #surfaces))
		end
		if wcf then
			Markers.add(cv.ctx, cv.room, "LootSpawn", wcf * CFrame.new(0, 0.3, 0), { LootTier = tier })
			need -= 1
		elseif cv:scatter("crate", { tries = 10 }) then
			-- crate adds a surface, loop continues
		else
			local x, z = freeSpot(cv, 1.5)
			if x == nil then
				x, z = 0, 0
			end
			cv:marker("LootSpawn", x, 0.3, z, { LootTier = tier, OnFloor = true })
			need -= 1
		end
	end
end

local function ensureHide(cv, m, extra: number?)
	local need = (m.hide or 0) + (extra or 0) - cv:markerCount("HideSpot")
	local guard = 0
	while need > 0 and guard < 12 do
		guard += 1
		if cv:againstWall("locker", { tries = 8 }) then
			need -= 1
		else
			local corners = cv:corners()
			local c = corners[1]
			if c then
				cv:reserve(c.X - 1.2, c.X + 1.2, c.Z - 1.2, c.Z + 1.2, "hide")
				cv:marker("HideSpot", c.X, 1.5, c.Z, { HideType = "Corner" })
			else
				local x, z = freeSpot(cv, 2)
				cv:marker("HideSpot", x or 0, 1.5, z or 0, { HideType = "Crouch" })
			end
			need -= 1
		end
	end
end

local function ensureCraft(cv, m)
	local need = (m.craft or 0) - cv:markerCount("CraftingStation")
	local guard = 0
	while need > 0 and guard < 8 do
		guard += 1
		if cv:againstWall("workbench", { tries = 12 }) then
			need -= 1
		elseif cv:scatter("tableRect", { tries = 12 }) then
			local wcf = table.remove(cv.room.surfaces)
			if wcf then
				Markers.add(cv.ctx, cv.room, "CraftingStation", wcf, { StationType = "Table" })
				need -= 1
			end
		end
	end
	if need > 0 then
		local x, z = freeSpot(cv, 3)
		while need > 0 do
			cv:marker("CraftingStation", x or 0, 3, z or 0, { StationType = "Improvised" })
			need -= 1
		end
	end
end

local function ensureMarker(cv, markerType: string, minCount: number, y: number, attrs)
	local n = cv:markerCount(markerType)
	while n < minCount do
		local x, z = freeSpot(cv, 1)
		cv:marker(markerType, x or 0, y, z or 0, attrs)
		n += 1
	end
end

local function lights(ctx, cv, room, m)
	local th = ctx.theme
	local cells = m.size.x * m.size.z
	local darkRoom = m.tags.DarkNiche
	if m.cat == "hall" then
		cv:ceilingLights({ y = cv.ceil, rangeMul = 1.9, brightnessMul = 1.2, priority = 3, shadows = true,
			kind = if th.fixture == "sconce" then "chandelier" else (if th.fixture == "panel" then "tube" else th.fixture) })
		-- light under the catwalk on the ground floor
		LightFixtures.ceiling(ctx, room, room.lb, CFrame.new(0, 23, -cv.hz + 3), { priority = 1, rangeMul = 0.9 })
	elseif m.cat == "stairs" or m.cat == "ladder" then
		LightFixtures.ceiling(ctx, room, room.lb, CFrame.new(0, cv.ceil, 0), { priority = 2, kind = "caged", rangeMul = 1.4 })
		LightFixtures.ceiling(ctx, room, room.lb, CFrame.new(0, 14, -cv.hz + 6), { priority = 1, kind = "caged" })
	elseif th.fixture == "sconce" then
		if cells >= 6 or m.tags.Landmark then
			cv:ceilingLights({ kind = "chandelier", every = 2, priority = 3, shadows = cells >= 9, rangeMul = 1.3 })
		else
			cv:ceilingLights({ kind = "pendant", every = if darkRoom then 3 else 2, priority = 2 })
		end
		cv:sconces(math.max(2, math.floor(cells / 2)))
	else
		local every = if darkRoom then 3 elseif (th.fixtureEvery or 1) > 1 and cells >= 4 then 2 else nil
		cv:ceilingLights({ every = every, priority = if m.tags.Landmark then 3 else 2, shadows = m.tags.Landmark and cells >= 9 })
	end
	-- functional rooms always have at least one working light (fairness: no pitch-black safe rooms)
	if m.tags.SafeRoom or m.tags.Workshop or m.tags.Entry or m.tags.Containment then
		LightFixtures.ceiling(ctx, room, room.lb, CFrame.new(0, cv.groundCeil, cv.hz * 0.5), { priority = 3, forceOn = true, rangeMul = 0.9 })
	end
	cv:emergencyLight()
end

local function decay(ctx, cv, room, m)
	local th = ctx.theme
	local st = th.style
	local rng = cv.rng
	local dmg = math.max(st.damage or 0, room.forceDamage or 0)
	local cells = m.size.x * m.size.z
	if dmg > 0 and m.cat ~= "stairs" and m.cat ~= "ladder" then
		for _ = 1, math.floor(dmg * 2 * math.sqrt(cells) + rng:float()) do
			cv:scatter("debris", { tries = 6 })
		end
	end
	if (st.wet or 0) > 0 and rng:chance(st.wet) then
		cv:put("puddle", rng:range(-cv.hx + 3, cv.hx - 3), rng:range(-cv.hz + 3, cv.hz - 3), 0, { noReserve = true, force = true })
	end
	if (st.overturned or 0) > 0 and rng:chance(st.overturned) then
		cv:scatter("chair", { overturned = true, tries = 6 })
	end
	if (st.peeling or 0) > 0 and rng:chance(st.peeling) then
		cv:mount("wallStain", { tries = 6 })
	end
	if (st.missingTiles or 0) > 0 and st.dropCeiling and m.cat ~= "hall" then
		for _ = 1, cells do
			if rng:chance(st.missingTiles) then
				local x = rng:range(-cv.hx + 3, cv.hx - 3)
				local z = rng:range(-cv.hz + 3, cv.hz - 3)
				local wp = room.lb.frame * CFrame.new(x, 0, z)
				Shell.missingTile(ctx, room.wb, wp.Position, room.info.ceilY, room.info.floorY, rng)
			end
		end
	end
	if st.hangingCables and rng:chance(0.4) and m.cat ~= "hall" then
		cv:put("hangingCables", rng:range(-cv.hx + 2, cv.hx - 2), rng:range(-cv.hz + 2, cv.hz - 2), 0,
			{ noReserve = true, force = true, height = cv.groundCeil })
	end
	if th.plants and cells >= 4 and not m.tags.SafeRoom and dmg < 0.5 then
		cv:againstWall("plant", { tries = 6 })
	end
end

local function roleMarkers(ctx, cv, room, m)
	local p = room.info.p
	local rng = cv.rng
	if m.tags.Entry then
		cv:marker("LevelEntry", 0, 0.1, 0, { LevelId = ctx.levelId })
		cv:marker("DevSpawn", 0, 0.5, 4, {})
		local need = ctx.cfg.requirements.playerSpawnCandidates
		local made = 0
		for _ = 1, 60 do
			if made >= need then
				break
			end
			local x, z = freeSpot(cv, 2.5)
			if x then
				cv:reserve(x - 1.2, x + 1.2, z - 1.2, z + 1.2, "spawn")
				cv:marker("PlayerSpawnCandidate", x, 0.1, z, { Index = made + 1 })
				made += 1
			end
		end
		while made < need do
			made += 1
			cv:marker("PlayerSpawnCandidate", (made % 4 - 1.5) * 3, 0.1, (math.floor(made / 4) - 1) * 3, { Index = made, Fallback = true })
		end
		room.devSpawnLocal = CFrame.new(0, 0.5, 4)
	end
	if m.tags.Exit then
		cv:marker("ExitPoint", 0, 0.1, cv.hz - 6, {})
		cv:marker("LevelTransition", 0, 0.5, cv.hz - 6, {
			FromLevel = ctx.levelId, NextLevel = ctx.nextLevelId or "FacilityExit",
		})
	end
	if m.tags.Containment then
		local label = p.label or "?"
		cv:marker("ContainmentCell", 0, 0.1, 0, { ContainmentLabel = label })
		cv:marker("ContainmentHoldPoint", -cv.hx * 0.5, 0.1, cv.hz * 0.4, { ContainmentLabel = label, Slot = 1 })
		cv:marker("ContainmentHoldPoint", cv.hx * 0.5, 0.1, cv.hz * 0.4, { ContainmentLabel = label, Slot = 2 })
		room.model:SetAttribute(Tags.Attr.ContainmentLabel, label)
		-- painted letter on the inside wall
		cv:mount("paintedSign", { text = "CELL " .. label, width = 8, side = "S" })
	end
	if m.tags.SafeRoom then
		cv:marker("SafeRoomCandidate", 0, 0.1, 0, { SleepSlots = cv:markerCount("SleepSlot"), Lockable = true })
		cv:marker("LightIsland", 0, 0.1, 0, { Reason = "SafeRoom" })
	end
	if m.tags.Security then
		local corners = { { -1, -1 }, { 1, 1 } }
		for _, c in ipairs(corners) do
			local x, z = c[1] * (cv.hx - 1.2), c[2] * (cv.hz - 1.2)
			-- camera looks diagonally across the room towards its centre
			cv:put("securityCamera", x, z, math.atan2(x, z), { noReserve = true, force = true, y = cv.groundCeil - 0.3 })
		end
		ensureMarker(cv, "SecurityMonitor", 1, 4, {})
	end
	if m.tags.Secret then
		ensureMarker(cv, "SecretRoom", 1, 2, {})
		room.model:SetAttribute("Secret", true)
	end
	if m.tags.SupplyLift then
		ensureMarker(cv, "SupplyLift", 1, 0.5, {})
	end
	if m.tags.Technical then
		ensureMarker(cv, "TaskSocket", 1, 1, { TaskType = "Maintenance" })
	end
	if m.tags.NoiseSource then
		ensureMarker(cv, "NoiseSource", 1, 3, { NoiseType = "Machinery" })
	end
	if m.tags.Vent then
		ensureMarker(cv, "VentEncounterPoint", 2, 1.5, {})
	end
	if m.tags.Mirror then
		if cv:markerCount("MirrorEncounterPoint") == 0 then
			cv:mount("mirror", { tries = 30 })
		end
	end
	if m.tags.FoodSource then
		if cv:markerCount("FoodSource") == 0 then
			if not cv:againstWall("vendingMachine", { tries = 12 }) then
				ensureMarker(cv, "FoodSource", 1, 3, { FoodType = "Pantry" })
			end
		end
	end
	if m.tags.Seating then
		ensureMarker(cv, "SeatedFigureSocket", 1, 2, {})
	end
	if m.tags.Figures then
		ensureMarker(cv, "DecorFigureSocket", 2, 3, {})
	end
	if m.tags.DarkNiche then
		local corners = cv:corners()
		for i = 1, math.min(2, #corners) do
			cv:marker("DarkNiche", corners[i].X, 1.5, corners[i].Z, {})
		end
		ensureMarker(cv, "DarkNiche", 1, 1.5, {})
	end
	if m.tags.WallNiche then
		for _, side in ipairs({ "W", "E" }) do
			local x = if side == "W" then -cv.hx + 0.6 else cv.hx - 0.6
			cv:marker("WallNiche", x, 3, rng:range(-cv.hz + 2, cv.hz - 2), { Side = side })
		end
	end
	if m.tags.CeilingPath then
		local n = math.max(3, math.round(cv.D / 8))
		local pathId = string.format("R%d", room.roomId)
		for i = 1, n do
			local z = -cv.hz + 2 + (i - 1) * ((cv.hz * 2 - 4) / (n - 1))
			cv:marker("CeilingMovementPath", 0, cv.ceil - 0.5, z, { PathId = pathId, PathIndex = i })
		end
	end
	if m.tags.Landmark then
		cv:marker("NavigationLandmark", 0, 6, 0, { LandmarkType = m.type })
	end
	if m.tags.Sightline then
		local alongZ = cv.D >= cv.W
		local a = if alongZ then Vector3.new(0, 5, -cv.hz + 1) else Vector3.new(-cv.hx + 1, 5, 0)
		cv:marker("SightlineAnchor", a.X, a.Y, a.Z, { End = "A", Length = math.max(cv.W, cv.D) })
		cv:marker("SightlineAnchor", -a.X, a.Y, -a.Z, { End = "B", Length = math.max(cv.W, cv.D) })
		cv:marker("ApparitionPoint", -a.X * 0.9, 0.1, -a.Z * 0.9, {})
	end
	-- every walkable room gets a patrol node at its centre (ground floor)
	if m.cat ~= "ladder" then
		cv:marker("PatrolNode", 0, 0.1, if m.cat == "stairs" then -cv.hz + 4 else 0, { RoomType = m.type })
	end
	-- non-safe, non-entry rooms are entity spawn / event candidates (selection happens later)
	if not (m.tags.SafeRoom or m.tags.Entry or m.tags.Containment or m.tags.Secret) and m.cat == "room" then
		room.entityCandidate = true
	end
end

function RoomFurnisher.furnish(ctx, room)
	local info = room.info
	local m = info.m
	local cv = RoomCanvas.new(ctx, room)
	room.canvas = cv
	local reserved = nil
	if m.cat == "stairs" then
		reserved = Structures.stairs(ctx, room)
	elseif m.cat == "ladder" then
		reserved = Structures.ladder(ctx, room)
	elseif m.cat == "hall" then
		reserved = Structures.hallRing(ctx, room, if m.size.x <= 2 then 5 else 6)
	elseif m.cat == "corridorPiece" then
		reserved = Structures.arc(ctx, room)
	end
	if reserved then
		for _, r in ipairs(reserved) do
			cv:reserve(r.x0, r.x1, r.z0, r.z1, "structure")
		end
	end
	local recipe = Recipes[m.furnish]
	if recipe then
		local ok, err = pcall(recipe, cv, cv.rng, ctx.theme, room, ctx)
		if not ok then
			table.insert(ctx.buildErrors, { code = "B10_RECIPE_ERROR", message = string.format("%s (room %d): %s", m.furnish, room.roomId, tostring(err)) })
		end
	else
		table.insert(ctx.buildErrors, { code = "B10_RECIPE_MISSING", message = "no recipe for furnish id " .. tostring(m.furnish) })
	end
	local ok, err = pcall(function()
		roleMarkers(ctx, cv, room, m)
		ensureLoot(cv, m)
		local extraHide = if ctx.levelId == "Depths" and m.cat == "room" and not m.tags.SafeRoom then 1 else 0
		ensureHide(cv, m, extraHide)
		ensureCraft(cv, m)
		lights(ctx, cv, room, m)
		decay(ctx, cv, room, m)
	end)
	if not ok then
		table.insert(ctx.buildErrors, { code = "B11_FURNISH_ERROR", message = string.format("%s (room %d): %s", m.id, room.roomId, tostring(err)) })
	end
end

return RoomFurnisher
