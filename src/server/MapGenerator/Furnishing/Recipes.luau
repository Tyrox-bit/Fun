--[[
	LOCKDOWN :: Recipes
	One furnishing recipe per `furnish` id of the module catalog. Recipes place the defining
	objects of a room; RoomFurnisher afterwards guarantees the catalog's loot / hide / craft
	counts, required markers, lighting and level-specific decay, so recipes stay short.

	Signature: recipe(cv, rng, th, room, ctx). cv = RoomCanvas (local, unrotated frame).
]]

local R = {}

local PI = math.pi
local HALF = PI / 2

local function sectorText(room)
	return room.sectorId or "?"
end

local function chairAt(cv, x, z, yaw, opts)
	return cv:put(if (opts and opts.office) then "officeChair" else "chair", x, z, yaw, opts)
end

-- desk with chair in front of it, against a wall
local function deskWithChair(cv, rng, variant)
	local mdl, side, along = cv:againstWall("desk", { variant = variant })
	if mdl then
		local x, z = cv:wallPos({ size = Vector3.new(6, 3, 3) }, side, along)
		local off = 3
		if side == "N" then
			z += off
		elseif side == "S" then
			z -= off
		elseif side == "W" then
			x += off
		else
			x -= off
		end
		cv:put("officeChair", x, z, cv.YAW[side] + PI, { jitter = 25 })
	end
	return mdl
end

-- grid of objects in the interior (cubicles, tables, beds)
local function grid(cv, name, stepX, stepZ, opts)
	local placed = 0
	local x = -cv.hx + stepX / 2 + (opts and opts.pad or 1)
	while x <= cv.hx - stepX / 2 do
		local z = -cv.hz + stepZ / 2 + (opts and opts.pad or 1)
		while z <= cv.hz - stepZ / 2 do
			if cv:put(name, x, z, opts and opts.yaw or 0, opts) then
				placed += 1
			end
			z += stepZ
		end
		x += stepX
	end
	return placed
end

local function tableWithChairs(cv, rng, name, x, z, n)
	local t = cv:put(name or "tableRect", x, z, 0)
	if not t then
		return nil
	end
	local def = { -2, 2 }
	for _, sx in ipairs(def) do
		if rng:chance(0.85) then
			chairAt(cv, x + sx * 1.1, z - 3.1, 0, { jitter = 20, margin = 0.05 })
		end
		if (n or 4) > 2 and rng:chance(0.85) then
			chairAt(cv, x + sx * 1.1, z + 3.1, PI, { jitter = 20, margin = 0.05 })
		end
	end
	return t
end

local function pillars(cv, spacing, height)
	local placed = 0
	local x = -cv.hx + spacing
	while x < cv.hx - spacing / 2 do
		local z = -cv.hz + spacing
		while z < cv.hz - spacing / 2 do
			if cv:put("pillar", x, z, 0, { height = height }) then
				placed += 1
			end
			z += spacing
		end
		x += spacing
	end
	return placed
end

local function shelves(cv, name, n)
	local c = 0
	for _ = 1, n do
		if cv:againstWall(name) then
			c += 1
		end
	end
	return c
end

--------------------------------------------------------------------------------- entries / exit

R.entry_lobby = function(cv, rng, th, room, ctx)
	cv:put("counter", -4, -cv.hz + 9, 0)
	cv:put("counter", 4, -cv.hz + 9, 0)
	cv:put("desk", 0, -cv.hz + 4, PI, { variant = "pc" })
	pillars(cv, 19, cv.ceil)
	for _ = 1, 3 do
		cv:againstWall("waitingChairs")
	end
	for _ = 1, 3 do
		cv:againstWall("plant")
	end
	cv:againstWall("floorLamp")
	cv:mount("paintedSign", { text = "ARRIVAL ZONE " .. sectorText(room), width = 16 })
	cv:mount("painting")
	cv:mount("painting")
	cv:mount("wallClock")
	cv:mount("bulletinBoard")
end

R.entry_service = function(cv, rng, th, room, ctx)
	cv:put("supplyLiftCage", 0, cv.hz - 5, 0, { noMarkers = true, attrs = { Role = "ArrivalLift" } })
	cv:mount("paintedSign", { text = "MAINTENANCE SECTOR " .. sectorText(room), width = 16 })
	shelves(cv, "metalShelf", 2)
	cv:againstWall("toolCabinet")
	cv:mount("fuseBox")
	cv:mount("emergencyBox")
	cv:put("barrel", cv.hx - 3, -cv.hz + 3, 0)
end

R.entry_foyer = function(cv, rng, th, room, ctx)
	cv:put("rug", 0, 0, 0, { noReserve = true, force = true })
	cv:put("counter", 0, -cv.hz + 8, 0)
	cv:put("luggageCart", cv.hx - 6, cv.hz - 8, 0)
	for _, x in ipairs({ -cv.hx + 6, cv.hx - 6 }) do
		cv:put("armchair", x, 4, if x < 0 then HALF else -HALF)
		cv:put("coffeeTable", x + (if x < 0 then 4 else -4), 4, HALF)
	end
	cv:put("mannequin", -cv.hx + 3, cv.hz - 3, PI)
	cv:againstWall("plant")
	cv:againstWall("plant")
	cv:mount("paintedSign", { text = "GRAND FOYER " .. sectorText(room), width = 14 })
	cv:mount("painting")
	cv:mount("mirror")
	cv:mount("wallClock")
end

R.entry_shaft = function(cv, rng, th, room, ctx)
	cv:put("supplyLiftCage", 0, cv.hz - 5, 0, { noMarkers = true, attrs = { Role = "ArrivalShaft" } })
	cv:mount("paintedSign", { text = "SECTOR " .. sectorText(room) .. " >", width = 12 })
	cv:againstWall("workLight")
	cv:mount("valveWheel")
	cv:put("floorGrate", -cv.hx + 4, 0, 0, { noReserve = true, force = true })
end

R.exit_area = function(cv, rng, th, room, ctx)
	local nextName = ctx.nextLevelName or "FACILITY EXIT"
	cv:mount("paintedSign", { text = "TRANSIT -> " .. nextName, width = 18 })
	-- transit platform with a big lift gate
	cv:put("supplyLiftCage", 0, cv.hz - 6, 0, { noMarkers = true, attrs = { Role = "LevelTransition" } })
	cv:mount("emergencyLever", { side = "S" })
	cv:mount("alarmButton")
	cv:mount("speaker")
	cv:againstWall("crate")
	cv:againstWall("barrel")
end

--------------------------------------------------------------------------------- functional rooms

R.containment = function(cv, rng, th, room, ctx)
	cv:againstWall("cellBench", { side = "S" })
	cv:mount("observationWindow", { side = "E" })
	cv:mount("speaker")
	cv:put("floorGrate", 0, 4, 0, { noReserve = true, force = true })
	cv:put("trashBin", cv.hx - 2, cv.hz - 2, 0)
end

R.saferoom = function(cv, rng, th, room, ctx)
	-- exactly two bunk beds = four sleep slots
	local beds = 0
	for _, side in ipairs(rng:shuffle({ "S", "W", "E", "N" })) do
		if beds >= 2 then
			break
		end
		for _ = 1, 6 do
			if beds >= 2 then
				break
			end
			-- beds stand with their long side against the wall
			local half = cv:wallLength(side) / 2 - 4.5
			if half > 0 then
				local along = rng:range(-half, half)
				local x, z
				if side == "N" or side == "S" then
					x = along
					z = if side == "N" then -cv.hz + 2.05 else cv.hz - 2.05
					if cv:put("bunkBed", x, z, HALF, { margin = 0.2 }) then
						beds += 1
					end
				else
					z = along
					x = if side == "W" then -cv.hx + 2.05 else cv.hx - 2.05
					if cv:put("bunkBed", x, z, 0, { margin = 0.2 }) then
						beds += 1
					end
				end
			end
		end
	end
	while beds < 2 do
		if not cv:scatter("bunkBed", { tries = 40 }) then
			break
		end
		beds += 1
	end
	room.bunkBeds = beds
	cv:row("locker", 3, {})
	cv:againstWall("metalShelf")
	cv:againstWall("drawerCabinet")
	cv:put("tableRect", 0, 0, 0, { force = false })
	cv:mount("emergencyBox")
	cv:mount("wallClock")
	cv:mount("lightSwitch")
	cv:mount("thermometer")
end

R.workshop = function(cv, rng, th, room, ctx)
	local craft = room.info.m.craft or 2
	for _ = 1, craft do
		cv:againstWall("workbench")
	end
	cv:againstWall("toolCabinet")
	cv:againstWall("metalShelf")
	cv:scatter("crate")
	cv:scatter("workLight")
	cv:mount("fuseBox")
	cv:mount("lightSwitch")
end

R.storage = function(cv, rng, th, room, ctx)
	shelves(cv, "metalShelf", 4)
	cv:scatter("crateStack")
	cv:scatter("crate")
	cv:scatter("boxes")
	cv:scatter("barrel")
	cv:mount("lightSwitch")
end

R.material_storage = function(cv, rng, th, room, ctx)
	shelves(cv, "metalShelf", 5)
	cv:scatter("crateStack")
	cv:scatter("crateStack")
	cv:scatter("barrel")
	cv:scatter("barrel")
	cv:scatter("boxes")
	cv:mount("paintedSign", { text = "MATERIAL " .. sectorText(room), width = 10 })
end

R.security = function(cv, rng, th, room, ctx)
	cv:againstWall("securityConsole")
	cv:put("officeChair", 0, 0, 0, { force = true, noReserve = true })
	cv:againstWall("fileCabinet")
	cv:mount("keyCabinet")
	cv:mount("alarmButton")
	cv:mount("wallPhone")
	cv:mount("wallClock")
	cv:mount("bulletinBoard")
end

R.supply_lift = function(cv, rng, th, room, ctx)
	cv:put("supplyLiftCage", 0, cv.hz - 4.5, 0, { margin = 0 })
	cv:mount("emergencyLever")
	cv:mount("paintedSign", { text = "SUPPLY LIFT " .. sectorText(room), width = 10 })
end

R.secret_storage = function(cv, rng, th, room, ctx)
	cv:againstWall("metalShelf")
	cv:scatter("safe")
	cv:scatter("crate")
	cv:marker("SecretRoom", 0, 2, 0, { SecretType = "Storage" })
end

R.secret_study = function(cv, rng, th, room, ctx)
	shelves(cv, "bookshelf", 3)
	deskWithChair(cv, rng, "papers")
	cv:scatter("armchair")
	cv:scatter("safe")
	cv:mount("chalkboard")
	cv:onSurface("tapeRecorder")
	cv:marker("SecretRoom", 0, 2, 0, { SecretType = "Study" })
end

R.closet = function(cv, rng, th, room, ctx)
	cv:againstWall("metalShelf", { side = "S" })
	cv:scatter("boxes")
	cv:scatter("trashBin")
end

R.stairs = function() end
R.ladder = function() end
R.none = function() end

R.junction = function(cv, rng, th, room, ctx)
	pillars(cv, 19, cv.ceil)
	cv:mount("paintedSign", { text = "SECTOR " .. sectorText(room), width = 12 })
	cv:mount("wallClock")
	if th.plants then
		cv:againstWall("plant")
	end
	cv:againstWall("trashBin")
end

R.service_junction = function(cv, rng, th, room, ctx)
	cv:mount("paintedSign", { text = sectorText(room), width = 6 })
	cv:put("floorGrate", 0, 0, 0, { noReserve = true, force = true })
	cv:againstWall("pipeCluster", { height = cv.ceil })
	cv:mount("valveWheel")
end

--------------------------------------------------------------------------------- Arrival / Return

R.office = function(cv, rng, th, room, ctx)
	deskWithChair(cv, rng, "pc")
	deskWithChair(cv, rng, "papers")
	cv:againstWall("fileCabinet")
	cv:againstWall("fileCabinet")
	cv:againstWall("plant")
	cv:mount("bulletinBoard")
	cv:mount("lightSwitch")
	cv:onSurface("deskPhone")
	cv:onSurface("personalItems")
end

R.office_landscape = function(cv, rng, th, room, ctx)
	grid(cv, "cubicle", 12.5, 12.5, { pad = 2 })
	cv:againstWall("waterCooler")
	cv:againstWall("fileCabinet")
	cv:againstWall("plant")
	cv:mount("paintedSign", { text = sectorText(room) .. " OFFICES", width = 12 })
	cv:mount("wallClock")
	for _ = 1, 3 do
		cv:onSurface("personalItems")
	end
	cv:onSurface("deskPhone")
end

R.break_room = function(cv, rng, th, room, ctx)
	cv:againstWall("vendingMachine")
	cv:againstWall("vendingMachine")
	cv:againstWall("waterCooler")
	tableWithChairs(cv, rng, "tableRound", -5, 3, 2)
	tableWithChairs(cv, rng, "tableRect", 6, -3, 4)
	cv:againstWall("sofa")
	cv:mount("dumbwaiter")
	cv:mount("bulletinBoard")
	cv:onSurface("radio")
end

R.dormitory = function(cv, rng, th, room, ctx)
	for _ = 1, 4 do
		cv:againstWall("bed")
	end
	cv:row("locker", 3, {})
	cv:againstWall("drawerCabinet")
	cv:mount("photoFrame")
	cv:mount("wallClock")
	cv:scatter("personalItems")
end

R.reception = function(cv, rng, th, room, ctx)
	cv:put("counter", 0, -cv.hz + 8, 0)
	cv:put("desk", 0, -cv.hz + 3.6, PI, { variant = "pc" })
	cv:againstWall("waitingChairs")
	cv:againstWall("plant")
	cv:mount("wallClock")
	cv:mount("bulletinBoard")
	cv:onSurface("deskPhone")
end

R.pillar_hall = function(cv, rng, th, room, ctx)
	pillars(cv, 14.5, cv.ceil)
	cv:mount("paintedSign", { text = "SECTOR " .. sectorText(room), width = 18 })
	cv:mount("paintedSign", { text = "SLEEPING ROOMS ->", width = 12 })
	for _ = 1, 2 do
		cv:againstWall("waitingChairs")
	end
	cv:againstWall("plant")
	cv:mount("painting")
	cv:mount("wallClock")
	cv:mount("speaker")
end

R.restroom = function(cv, rng, th, room, ctx)
	cv:againstWall("sink", { side = "W" })
	cv:againstWall("sink", { side = "W" })
	cv:put("toilet", cv.hx - 2, cv.hz - 3, PI)
	cv:put("stallWall", cv.hx - 4.5, cv.hz - 3, 0, { margin = 0 })
	cv:mount("mirror", { side = "W" })
	cv:mount("mirror", { side = "W" })
	cv:put("trashBin", -cv.hx + 2, cv.hz - 2, 0)
end

R.tech_niche = function(cv, rng, th, room, ctx)
	cv:againstWall("electricalCabinet")
	cv:mount("fuseBox")
	cv:mount("breakerPanel")
end

R.records = function(cv, rng, th, room, ctx)
	cv:row("fileCabinet", 6, {})
	cv:againstWall("metalShelf")
	tableWithChairs(cv, rng, "tableRect", 0, 4, 2)
	cv:scatter("boxes")
	cv:onSurface("tapeRecorder")
end

R.conference = function(cv, rng, th, room, ctx)
	local t = cv:put("diningTable", 0, 1, 0)
	if t then
		for i = -2, 2, 2 do
			cv:put("officeChair", i * 1.7, -2.6, 0, { margin = 0.05, jitter = 15 })
			cv:put("officeChair", i * 1.7, 4.6, PI, { margin = 0.05, jitter = 15 })
		end
	end
	cv:mount("projectionScreen", { side = "S" })
	cv:mount("chalkboard")
	cv:onSurface("projector")
	cv:mount("wallClock")
end

R.waiting_area = function(cv, rng, th, room, ctx)
	cv:againstWall("waitingChairs", { side = "S" })
	cv:againstWall("waitingChairs", { side = "S" })
	cv:againstWall("plant")
	cv:mount("wallClock")
	cv:mount("painting")
end

R.collapsed_office = function(cv, rng, th, room, ctx)
	deskWithChair(cv, rng, "papers")
	cv:againstWall("fileCabinet")
	for _ = 1, 3 do
		cv:scatter("debris")
	end
	cv:scatter("chair", { overturned = true })
	cv:mount("photoFrame")
	room.forceDamage = 1
end

R.looping_hall = function(cv, rng, th, room, ctx)
	pillars(cv, 14.5, cv.ceil)
	cv:mount("paintedSign", { text = "SECTOR B ?", width = 14 })
	cv:mount("paintedSign", { text = "SLEEPING ROOMS ->", width = 12 })
	cv:againstWall("waitingChairs")
	cv:mount("wallClock")
	cv:mount("mirror")
end

--------------------------------------------------------------------------------- Maintenance / Blackout

R.machine_hall = function(cv, rng, th, room, ctx)
	cv:put("tank", 6, -14, 0, { height = 16 })
	cv:put("tank", 6, -2, 0, { height = 16 })
	cv:put("generator", 4, 14, HALF)
	cv:put("pump", 14, 6, 0)
	cv:againstWall("electricalCabinet")
	cv:againstWall("pipeCluster", { height = 20 })
	cv:mount("paintedSign", { text = "MACHINE HALL " .. sectorText(room), width = 16 })
	cv:mount("valveWheel")
	cv:mount("valveWheel")
	cv:mount("speaker")
end

R.pump_room = function(cv, rng, th, room, ctx)
	cv:put("pump", -4, 2, 0)
	cv:put("pump", 6, 4, 0)
	cv:againstWall("pipeCluster", { height = cv.ceil })
	cv:mount("valveWheel")
	cv:mount("thermometer")
	cv:put("puddle", 0, -2, 0, { noReserve = true, force = true })
end

R.generator_room = function(cv, rng, th, room, ctx)
	cv:put("generator", 0, 4, 0)
	cv:againstWall("electricalCabinet")
	cv:againstWall("barrel")
	cv:mount("breakerPanel")
	cv:mount("emergencyLever")
end

R.pipe_distribution = function(cv, rng, th, room, ctx)
	cv:againstWall("pipeCluster", { height = cv.ceil })
	cv:againstWall("pipeCluster", { height = cv.ceil })
	cv:mount("valveWheel")
	cv:mount("valveWheel")
	cv:mount("thermometer")
	cv:put("floorGrate", 0, 4, 0, { noReserve = true, force = true })
end

R.control_room = function(cv, rng, th, room, ctx)
	cv:againstWall("controlDesk")
	cv:put("officeChair", 0, 0, 0, { force = true, noReserve = true })
	cv:againstWall("crtMonitor")
	cv:mount("wallPhone")
	cv:mount("chalkboard")
	cv:mount("wallClock")
end

R.ventilation_room = function(cv, rng, th, room, ctx)
	cv:againstWall("fanUnit")
	cv:againstWall("fanUnit")
	cv:mount("wallVent")
	cv:mount("thermometer")
	cv:put("ceilingVent", 0, 0, 0, { noReserve = true, force = true, y = cv.ceil - 0.05 })
end

R.maintenance_office = function(cv, rng, th, room, ctx)
	deskWithChair(cv, rng, "papers")
	cv:againstWall("fileCabinet")
	cv:mount("bulletinBoard")
	cv:mount("wallPhone")
	cv:onSurface("radio")
end

R.breaker_room = function(cv, rng, th, room, ctx)
	cv:againstWall("electricalCabinet")
	cv:againstWall("electricalCabinet")
	cv:mount("breakerPanel")
	cv:mount("breakerPanel")
	cv:mount("fuseBox")
	cv:mount("paintedSign", { text = "POWER ROOM " .. sectorText(room), width = 10 })
end

R.emergency_chamber = function(cv, rng, th, room, ctx)
	cv:againstWall("metalShelf")
	cv:againstWall("bed")
	cv:mount("emergencyBox")
	cv:mount("emergencyLever")
	cv:scatter("barrel")
	cv:scatter("debris")
end

R.power_hall = function(cv, rng, th, room, ctx)
	for _ = 1, 3 do
		cv:againstWall("electricalCabinet")
	end
	cv:put("generator", 0, -8, 0)
	cv:put("generator", 0, 10, 0)
	cv:mount("paintedSign", { text = "SECTOR " .. sectorText(room) .. "  POWER", width = 16 })
	cv:mount("breakerPanel")
	cv:mount("emergencyLever")
	cv:scatter("barrel")
end

--------------------------------------------------------------------------------- Illusion

local function lounge(cv, rng, n)
	for _ = 1, n do
		local x = rng:range(-cv.hx + 6, cv.hx - 6)
		local z = rng:range(-cv.hz + 6, cv.hz - 6)
		if cv:put("coffeeTable", x, z, 0) then
			cv:put("armchair", x - 4, z, HALF, { margin = 0.1 })
			cv:put("armchair", x + 4, z, -HALF, { margin = 0.1 })
		end
	end
end

R.grand_lounge = function(cv, rng, th, room, ctx)
	cv:put("rug", 0, 0, 0, { noReserve = true, force = true })
	lounge(cv, rng, 3)
	cv:againstWall("fireplace")
	cv:againstWall("sofa")
	cv:againstWall("piano")
	cv:againstWall("jukebox")
	cv:againstWall("bookshelf")
	cv:scatter("mannequin")
	cv:mount("painting")
	cv:mount("painting")
	cv:mount("mirror")
	cv:mount("wallClock")
end

R.sitting_room = function(cv, rng, th, room, ctx)
	lounge(cv, rng, 1)
	cv:againstWall("sofa")
	cv:againstWall("bookshelf")
	cv:againstWall("floorLamp")
	cv:mount("painting")
	cv:mount("mirror")
	cv:onSurface("radio")
end

R.guest_chamber = function(cv, rng, th, room, ctx)
	cv:againstWall("bed")
	cv:againstWall("drawerCabinet")
	cv:againstWall("armchair")
	cv:againstWall("coatRack")
	cv:mount("mirror")
	cv:mount("painting")
	cv:scatter("suitcase")
end

R.dining_room = function(cv, rng, th, room, ctx)
	local t = cv:put("diningTable", 0, 0, HALF)
	if t then
		for i = -1, 1 do
			cv:put("chair", -3.2, i * 3.4, HALF, { margin = 0.05 })
			cv:put("chair", 3.2, i * 3.4, -HALF, { margin = 0.05 })
		end
	end
	cv:againstWall("drawerCabinet")
	cv:mount("dumbwaiter")
	cv:mount("painting")
	cv:mount("painting")
	cv:mount("mirror")
end

R.library = function(cv, rng, th, room, ctx)
	shelves(cv, "bookshelf", 5)
	cv:put("tableRect", 0, 2, 0)
	cv:scatter("armchair")
	cv:againstWall("floorLamp")
	cv:onSurface("tapeRecorder")
end

R.gallery = function(cv, rng, th, room, ctx)
	for i = 1, 5 do
		local z = -cv.hz + 6 + (i - 1) * ((cv.hz * 2 - 12) / 4)
		cv:put("mannequin", -cv.hx + 4, z, -HALF, { margin = 0.2 })
		if i % 2 == 0 then
			cv:put("mannequin", cv.hx - 4, z, HALF, { margin = 0.2 })
		end
	end
	for _ = 1, 4 do
		cv:mount("painting")
	end
	cv:put("bench", 0, 0, HALF)
	cv:put("rug", 0, 0, HALF, { noReserve = true, force = true })
end

R.hotel_reception = function(cv, rng, th, room, ctx)
	cv:put("counter", 0, -cv.hz + 7, 0)
	cv:put("counter", 9, -cv.hz + 7, 0)
	cv:mount("keyCabinet", { side = "N" })
	cv:againstWall("luggageCart")
	cv:againstWall("armchair")
	cv:againstWall("armchair")
	cv:mount("wallClock")
	cv:mount("painting")
	cv:onSurface("deskPhone")
end

R.staff_office = function(cv, rng, th, room, ctx)
	deskWithChair(cv, rng, "papers")
	cv:againstWall("fileCabinet")
	cv:againstWall("coatRack")
	cv:mount("bulletinBoard")
	cv:mount("wallPhone")
end

R.side_room = function(cv, rng, th, room, ctx)
	cv:scatter("armchair")
	cv:scatter("suitcase")
	cv:mount("painting")
end

R.ballroom = function(cv, rng, th, room, ctx)
	cv:put("rug", 4, 0, 0, { noReserve = true, force = true })
	for _ = 1, 4 do
		cv:againstWall("armchair")
	end
	for _ = 1, 4 do
		cv:scatter("mannequin")
	end
	cv:againstWall("piano")
	cv:againstWall("jukebox")
	lounge(cv, rng, 2)
	cv:mount("painting")
	cv:mount("mirror")
end

--------------------------------------------------------------------------------- Depths

R.pipe_hall = function(cv, rng, th, room, ctx)
	cv:againstWall("pipeCluster", { height = cv.ceil, side = "W" })
	cv:againstWall("pipeCluster", { height = cv.ceil, side = "W" })
	cv:againstWall("pipeCluster", { height = cv.ceil, side = "E" })
	cv:mount("valveWheel")
	cv:mount("valveWheel")
	for _ = 1, 2 do
		cv:put("floorGrate", 0, rng:range(-cv.hz + 6, cv.hz - 6), 0, { noReserve = true, force = true })
	end
	cv:mount("paintedSign", { text = "SECTOR " .. sectorText(room) .. " >", width = 10 })
end

R.grate_room = function(cv, rng, th, room, ctx)
	for x = -1, 1, 2 do
		for z = -1, 1, 2 do
			cv:put("floorGrate", x * 6, z * 6, 0, { noReserve = true, force = true })
		end
	end
	cv:put("ceilingVent", 0, 0, 0, { noReserve = true, force = true, y = cv.ceil - 0.05 })
	cv:mount("wallVent")
	cv:scatter("barrel")
end

R.storage_pocket = function(cv, rng, th, room, ctx)
	cv:againstWall("metalShelf", { side = "S" })
	cv:scatter("crate")
end

R.boiler_room = function(cv, rng, th, room, ctx)
	cv:put("boiler", 0, 4, 0)
	cv:againstWall("pipeCluster", { height = cv.ceil })
	cv:mount("valveWheel")
	cv:mount("thermometer")
	cv:put("puddle", -6, -4, 0, { noReserve = true, force = true })
end

R.emergency_access = function(cv, rng, th, room, ctx)
	cv:mount("paintedSign", { text = "EMERGENCY ACCESS " .. sectorText(room), width = 14 })
	cv:mount("emergencyBox")
	cv:mount("emergencyLever")
	cv:scatter("barrel")
end

R.damaged_chamber = function(cv, rng, th, room, ctx)
	cv:scatter("debris")
	cv:scatter("debris")
	cv:scatter("crate")
	room.forceDamage = 1
end

R.bunker_office = function(cv, rng, th, room, ctx)
	deskWithChair(cv, rng, "papers")
	cv:againstWall("fileCabinet")
	cv:mount("wallPhone")
	cv:onSurface("radio")
end

R.cistern_hall = function(cv, rng, th, room, ctx)
	cv:put("tank", 0, -6, 0, { height = 18 })
	cv:put("tank", 10, 8, 0, { height = 18 })
	cv:againstWall("pipeCluster", { height = 20 })
	cv:put("puddle", -6, 6, 0, { noReserve = true, force = true })
	cv:put("puddle", 6, -10, 0, { noReserve = true, force = true })
	cv:mount("valveWheel")
	cv:mount("paintedSign", { text = "CISTERN " .. sectorText(room), width = 12 })
end

return R
