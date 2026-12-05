--[[
	LOCKDOWN :: Facility props – the static environment objects of the facility.
	Every object that later systems will interact with has `interact` set (tag Interactable,
	attributes InteractableType + InteractableId) and, where useful, a marker for the system
	that will own it (FoodSource, TaskSocket, DistractionPoint, ...). Nothing here has logic.

	Wall mounted props (`mount` = height of the origin above the floor) have their back at +Z.
]]

local F = {}

local function v(x, y, z)
	return Vector3.new(x, y, z)
end
local function at(x, y, z)
	return CFrame.new(x, y, z)
end
local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end
local NC = { collide = false, shadow = false }
local ROT_X = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis X -> Y

local Builder = require(script.Parent.Parent.Geometry.Builder)

local function label(part: BasePart, text: string, color: Color3?, font: Enum.Font?)
	Builder.text(part, Enum.NormalId.Front, text, { color = color or rgb(240, 240, 230), font = font or Enum.Font.GothamBold })
end

F.wallPhone = {
	size = v(1.2, 2, 0.7), wall = true, mount = 4.6, interact = "Phone",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.1, 1.9, 0.5), at(0, 0, 0.1), th.plastic, NC)
		pb:box(v(0.35, 1.5, 0.35), at(-0.3, 0.05, -0.3), Color3.fromRGB(40, 40, 40), NC)
		for i = 0, 2 do
			for j = 0, 1 do
				pb:box(v(0.18, 0.18, 0.05), at(0.15 + j * 0.25, 0.4 - i * 0.28, -0.17), th.metal, NC)
			end
		end
		pb:box(v(0.05, 1.8, 0.05), at(-0.3, -1.2, -0.3), Color3.fromRGB(30, 30, 30), NC)
	end,
}

F.deskPhone = {
	size = v(1.2, 0.6, 1), interact = "Phone",
	build = function(pb, env)
		pb:box(v(1.1, 0.4, 0.9), at(0, 0.2, 0), Color3.fromRGB(46, 44, 42), NC)
		pb:box(v(1.2, 0.25, 0.35), at(0, 0.5, 0.15), Color3.fromRGB(36, 34, 32), NC)
	end,
}

F.wallClock = {
	size = v(2, 2, 0.4), wall = true, mount = 8.2, interact = "Clock", tag = "WallClock",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:cyl(0.3, 2, at(0, 0, 0.05) * CFrame.Angles(0, math.pi / 2, 0), th.woodDark, NC)
		pb:cyl(0.32, 1.7, at(0, 0, 0) * CFrame.Angles(0, math.pi / 2, 0), rgb(236, 230, 214), NC)
		-- hands show a random (stopped) time; a later system may animate them
		local hour = rng:int(0, 11)
		local minute = rng:int(0, 59)
		local ha = -(hour + minute / 60) / 12 * math.pi * 2
		local ma = -minute / 60 * math.pi * 2
		pb:box(v(0.1, 0.5, 0.06), at(0, 0, -0.2) * CFrame.Angles(0, 0, ha) * CFrame.new(0, 0.25, 0), rgb(20, 20, 20), { collide = false, shadow = false, name = "HourHand" })
		pb:box(v(0.07, 0.75, 0.06), at(0, 0, -0.22) * CFrame.Angles(0, 0, ma) * CFrame.new(0, 0.37, 0), rgb(20, 20, 20), { collide = false, shadow = false, name = "MinuteHand" })
		env.pb.model:SetAttribute("StoppedTime", string.format("%02d:%02d", hour == 0 and 12 or hour, minute))
		env.marker("ClockMount", at(0, 0, -0.25))
	end,
}

F.radio = {
	size = v(1.8, 1.1, 0.9), interact = "Radio",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.8, 1, 0.8), at(0, 0.5, 0), th.woodDark, NC)
		pb:box(v(0.9, 0.7, 0.05), at(-0.35, 0.5, -0.41), rgb(40, 36, 30), NC)
		pb:cyl(0.1, 0.25, at(0.55, 0.65, -0.42) * CFrame.Angles(0, math.pi / 2, 0), th.metal, NC)
		pb:cyl(0.1, 0.25, at(0.55, 0.3, -0.42) * CFrame.Angles(0, math.pi / 2, 0), th.metal, NC)
		pb:box(v(0.05, 1.4, 0.05), at(0.7, 1.7, 0.2) * CFrame.Angles(0, 0, math.rad(-20)), th.metal, NC)
		env.marker("DistractionPoint", at(0, 0.5, -0.6), { DistractionType = "Radio" })
	end,
}

F.vendingMachine = {
	size = v(4, 7.6, 3.2), wall = true, interact = "VendingMachine", carry = { class = "TwoPerson", weight = 200 },
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local body = ({ rgb(150, 30, 30), rgb(40, 60, 110), rgb(60, 60, 64) })[rng:int(1, 3)]
		pb:box(v(4, 7.6, 3), at(0, 3.8, 0.1), { mat = "Metal", color = body })
		pb:box(v(2.6, 5, 0.1), at(-0.5, 4.4, -1.42), th.glass, { collide = false, shadow = false, transparency = 0.25 })
		for row = 0, 4 do
			pb:box(v(2.5, 0.08, 1.6), at(-0.5, 2.2 + row * 1, -0.6), th.metalDark, NC)
			for col = 0, 3 do
				if rng:chance(0.7) then
					local c = ({ rgb(200, 60, 40), rgb(230, 200, 60), rgb(60, 140, 200), rgb(80, 170, 80) })[rng:int(1, 4)]
					pb:box(v(0.45, 0.6, 0.45), at(-1.4 + col * 0.6, 2.55 + row * 1, -0.9), c, NC)
				end
			end
		end
		local panel = pb:glow(v(0.9, 2, 0.1), at(1.35, 4.8, -1.42), rgb(220, 240, 255), { name = "Panel" })
		pb:box(v(2.6, 0.8, 0.2), at(-0.5, 1.1, -1.4), rgb(20, 20, 20), NC)
		env.light(panel, 0.5, 9, rgb(210, 230, 255))
		env.marker("FoodSource", at(-0.5, 1.2, -1.8), { FoodType = "Vending" })
	end,
}

F.mirror = {
	size = v(3, 4.2, 0.3), wall = true, mount = 5, interact = "Mirror", tag = "Mirror",
	build = function(pb, env)
		local th = env.th
		pb:box(v(3, 4.2, 0.2), at(0, 0, 0.05), th.plaqueColor or th.trim, NC)
		local glass = pb:box(v(2.6, 3.8, 0.08), at(0, 0, -0.08), rgb(190, 200, 205), { collide = false, shadow = false, name = "MirrorSurface" })
		glass.Material = Enum.Material.Glass
		glass.Reflectance = 0.6
		env.marker("MirrorEncounterPoint", at(0, 0, -0.3))
	end,
}

F.wallVent = {
	size = v(3, 2, 0.4), wall = true, mount = 1.4, interact = "Vent",
	build = function(pb, env)
		local th = env.th
		pb:box(v(3, 2, 0.2), at(0, 0, 0.1), rgb(14, 14, 14), NC)
		pb:box(v(3.2, 0.2, 0.25), at(0, 1, -0.05), th.metal, NC)
		pb:box(v(3.2, 0.2, 0.25), at(0, -1, -0.05), th.metal, NC)
		for i = -3, 3 do
			pb:box(v(0.12, 1.9, 0.12), at(i * 0.42, 0, -0.08), th.metal, NC)
		end
		env.marker("VentEncounterPoint", at(0, 0, -0.6))
		env.marker("VentShortcutCandidate", at(0, 0, -0.6))
	end,
}

F.ceilingVent = {
	size = v(3, 0.3, 3), interact = "Vent",
	build = function(pb, env)
		local th = env.th
		pb:box(v(3, 0.1, 3), at(0, 0, 0), rgb(14, 14, 14), NC)
		for i = -3, 3 do
			pb:box(v(0.12, 0.15, 3), at(i * 0.42, -0.08, 0), th.metal, NC)
		end
		env.marker("VentEncounterPoint", at(0, -0.3, 0), { Ceiling = true })
	end,
}

F.lightSwitch = {
	size = v(0.6, 0.9, 0.3), wall = true, mount = 4.2, interact = "LightSwitch",
	build = function(pb, env)
		pb:box(v(0.55, 0.85, 0.1), at(0, 0, 0.05), rgb(226, 222, 206), NC)
		pb:box(v(0.15, 0.3, 0.15), at(0, 0.05, -0.05), rgb(200, 196, 182), NC)
		env.pb.model:SetAttribute("PowerCircuitGroup", env.room.circuit)
	end,
}

F.fuseBox = {
	size = v(2.4, 3, 0.9), wall = true, mount = 5.2, interact = "FuseBox",
	build = function(pb, env)
		local th = env.th
		pb:box(v(2.4, 3, 0.8), at(0, 0, 0), th.metal, NC)
		pb:box(v(2.2, 2.8, 0.06), at(0, 0, -0.43), th.metalDark, NC)
		pb:box(v(0.5, 0.5, 0.06), at(0, 0.9, -0.48), th.hazard, NC)
		env.pb.model:SetAttribute("PowerCircuitGroup", env.room.circuit)
		env.marker("TaskSocket", at(0, -0.6, -0.9), { TaskType = "FuseBox" })
		env.marker("EventSocket", at(0, 0, -0.9), { EventType = "PowerNode" })
	end,
}

F.bulletinBoard = {
	size = v(5, 3.6, 0.3), wall = true, mount = 5.5, interact = "BulletinBoard",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(5, 3.6, 0.15), at(0, 0, 0.05), th.woodDark, NC)
		pb:box(v(4.6, 3.2, 0.06), at(0, 0, -0.05), { mat = "Fabric", color = rgb(150, 118, 78) }, NC)
		for _ = 1, rng:int(3, 6) do
			pb:box(v(rng:range(0.8, 1.3), rng:range(1, 1.5), 0.03), at(rng:range(-1.6, 1.6), rng:range(-0.8, 0.8), -0.1)
				* CFrame.Angles(0, 0, math.rad(rng:range(-8, 8))), th.paper, NC)
		end
	end,
}

F.dumbwaiter = {
	size = v(3, 3.6, 1.2), wall = true, mount = 3.4, interact = "Dumbwaiter",
	build = function(pb, env)
		local th = env.th
		pb:box(v(3, 3.6, 0.4), at(0, 0, 0.3), th.metal, NC)
		pb:box(v(2.4, 2.6, 1), at(0, 0, 0), rgb(16, 16, 16), NC)
		pb:box(v(2.4, 1.2, 0.12), at(0, 0.7, -0.5), th.metalDark, { collide = false, shadow = false, name = "Shutter" })
		pb:box(v(0.4, 0.4, 0.2), at(1.8, 0, -0.1), th.hazard, NC)
		env.marker("Dumbwaiter", at(0, -0.5, -0.8))
		env.marker("FoodSource", at(0, -0.5, -0.8), { FoodType = "Dumbwaiter" })
	end,
}

F.emergencyBox = {
	size = v(2, 2.6, 0.9), wall = true, mount = 4.6, interact = "EmergencyBox",
	build = function(pb, env)
		local red = { mat = "Metal", color = rgb(170, 30, 26) }
		pb:box(v(2, 2.6, 0.8), at(0, 0, 0), red, NC)
		local front = pb:box(v(1.7, 1.2, 0.06), at(0, 0.4, -0.43), rgb(240, 240, 230), NC)
		label(front, "EMERGENCY", rgb(170, 30, 26))
		pb:box(v(1.7, 0.8, 0.06), at(0, -0.7, -0.43), env.th.glass, { collide = false, shadow = false, transparency = 0.3 })
		env.marker("LootSpawn", at(0, -0.6, -0.2), { LootTier = "Emergency" })
	end,
}

F.safe = {
	size = v(2.8, 3.2, 2.8), interact = "Safe", carry = { class = "TwoPerson", weight = 250 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(2.8, 3.2, 2.8), at(0, 1.6, 0), { mat = "Metal", color = rgb(56, 60, 58) })
		pb:box(v(2.3, 2.7, 0.1), at(0, 1.6, -1.42), th.metalDark, NC)
		pb:cyl(0.2, 0.9, at(0.2, 1.8, -1.52) * CFrame.Angles(0, math.pi / 2, 0), th.metal, NC)
		pb:box(v(0.2, 0.8, 0.2), at(-0.8, 1.6, -1.55), th.metal, NC)
		env.marker("LootSpawn", at(0, 1.4, 0), { LootTier = "Rare", Container = "Safe" })
	end,
}

F.keyCabinet = {
	size = v(2, 2.6, 0.7), wall = true, mount = 5.2, interact = "KeyCabinet",
	build = function(pb, env)
		local th = env.th
		pb:box(v(2, 2.6, 0.6), at(0, 0, 0), th.metal, NC)
		pb:box(v(1.8, 2.4, 0.05), at(0, 0, -0.32), th.glass, { collide = false, shadow = false, transparency = 0.4 })
		for i = 0, 2 do
			for j = 0, 2 do
				if env.rng:chance(0.6) then
					pb:box(v(0.15, 0.4, 0.05), at(-0.5 + j * 0.5, 0.7 - i * 0.7, -0.15), th.plaqueColor, NC)
				end
			end
		end
	end,
}

F.thermometer = {
	size = v(0.7, 2.2, 0.3), wall = true, mount = 5.4, interact = "Thermometer",
	build = function(pb, env)
		pb:box(v(0.7, 2.2, 0.12), at(0, 0, 0.05), rgb(226, 222, 206), NC)
		pb:box(v(0.12, 1.8, 0.1), at(0, 0, -0.05), rgb(200, 200, 200), NC)
		pb:box(v(0.1, env.rng:range(0.4, 1.4), 0.12), at(0, -0.4, -0.08), rgb(190, 30, 30), NC)
	end,
}

F.tapeRecorder = {
	size = v(1.8, 0.8, 1.2), interact = "TapeRecorder",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.8, 0.6, 1.2), at(0, 0.3, 0), rgb(50, 46, 42), NC)
		pb:cyl(0.1, 0.5, at(-0.4, 0.62, 0) * ROT_X, rgb(150, 140, 120), NC)
		pb:cyl(0.1, 0.5, at(0.4, 0.62, 0) * ROT_X, rgb(150, 140, 120), NC)
		pb:box(v(1.2, 0.1, 0.25), at(0, 0.6, -0.45), th.metal, NC)
	end,
}

F.alarmButton = {
	size = v(1, 1.3, 0.5), wall = true, mount = 4.6, interact = "AlarmButton",
	build = function(pb, env)
		pb:box(v(1, 1.3, 0.3), at(0, 0, 0.05), rgb(230, 190, 40), NC)
		pb:cyl(0.3, 0.6, at(0, 0, -0.2) * CFrame.Angles(0, math.pi / 2, 0), rgb(200, 20, 20), NC)
		env.marker("DistractionPoint", at(0, 0, -0.5), { DistractionType = "Alarm" })
	end,
}

F.chalkboard = {
	size = v(8, 4, 0.4), wall = true, mount = 4.4, interact = "Chalkboard",
	build = function(pb, env)
		local th = env.th
		pb:box(v(8, 4, 0.2), at(0, 0, 0.05), th.woodDark, NC)
		local board = pb:box(v(7.6, 3.6, 0.06), at(0, 0, -0.06), rgb(36, 52, 44), NC)
		local notes = { "SECTOR CHECK 06:00", "DO NOT OPEN B", "COUNT: 3 / 3", "SHIFT ROTA", "LIGHTS OUT 22:00" }
		Builder.text(board, Enum.NormalId.Front, notes[env.rng:int(1, #notes)],
			{ color = rgb(220, 220, 210), font = Enum.Font.PermanentMarker, textTransparency = 0.25 })
		pb:box(v(7.6, 0.2, 0.4), at(0, -2.05, -0.2), th.woodDark, NC)
	end,
}

F.observationWindow = {
	size = v(6, 3.6, 1.1), wall = true, mount = 5, interact = "ObservationWindow",
	build = function(pb, env)
		local th = env.th
		pb:box(v(6, 0.4, 1.1), at(0, -1.8, 0), th.metalDark, NC)
		pb:box(v(6, 0.4, 1.1), at(0, 1.8, 0), th.metalDark, NC)
		pb:box(v(0.4, 3.6, 1.1), at(-2.8, 0, 0), th.metalDark, NC)
		pb:box(v(0.4, 3.6, 1.1), at(2.8, 0, 0), th.metalDark, NC)
		local g = pb:box(v(5.2, 3.2, 0.15), at(0, 0, -0.45), rgb(20, 26, 28), { collide = false, shadow = false, name = "DarkGlass" })
		g.Material = Enum.Material.Glass
		g.Reflectance = 0.35
		env.marker("SightlineAnchor", at(0, 0, -0.8), { SightType = "ObservationWindow" })
	end,
}

F.projector = {
	size = v(1.8, 1, 1.8), interact = "Projector",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.6, 0.8, 1.6), at(0, 0.4, 0), th.plastic, NC)
		pb:cyl(0.5, 0.6, at(0, 0.45, -0.9) * CFrame.Angles(0, math.pi / 2, 0), rgb(30, 30, 30), NC)
	end,
}

F.projectionScreen = {
	size = v(8, 5, 0.3), wall = true, mount = 6,
	build = function(pb, env)
		pb:box(v(8.4, 0.5, 0.5), at(0, 2.7, 0), env.th.metalDark, NC)
		pb:box(v(8, 5, 0.05), at(0, 0.2, -0.1), rgb(226, 226, 220), NC)
	end,
}

F.jukebox = {
	size = v(3.4, 5.6, 2.2), wall = true, interact = "Jukebox", carry = { class = "TwoPerson", weight = 120 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(3.4, 4, 2), at(0, 2, 0.1), th.woodDark)
		pb:cyl(2, 3.4, at(0, 4, 0.1) * CFrame.Angles(0, math.pi / 2, 0), th.woodDark)
		local arch = pb:glow(v(3, 0.3, 0.1), at(0, 4.6, -0.95), rgb(255, 160, 60))
		pb:glow(v(0.3, 3, 0.1), at(-1.45, 3, -0.95), rgb(255, 80, 60))
		pb:glow(v(0.3, 3, 0.1), at(1.45, 3, -0.95), rgb(255, 80, 60))
		pb:box(v(2.2, 1.4, 0.1), at(0, 3, -0.95), th.glass, { collide = false, shadow = false, transparency = 0.3 })
		pb:box(v(2.4, 1.2, 0.1), at(0, 1.2, -0.95), rgb(40, 30, 24), NC)
		env.light(arch, 0.6, 10, rgb(255, 150, 80))
		env.marker("DistractionPoint", at(0, 2, -1.4), { DistractionType = "Jukebox" })
	end,
}

F.emergencyLever = {
	size = v(1.4, 2.8, 1), wall = true, mount = 4.4, interact = "EmergencyLever",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.4, 2.8, 0.4), at(0, 0, 0.2), th.hazard and { mat = "Metal", color = th.hazard } or th.metal, NC)
		for i = -2, 2 do
			pb:box(v(1.5, 0.25, 0.05), at(0, i * 0.5, -0.02) * CFrame.Angles(0, 0, math.rad(35)), rgb(20, 20, 20), NC)
		end
		pb:box(v(0.3, 1.6, 0.3), at(0, 0.5, -0.3) * CFrame.Angles(math.rad(-25), 0, 0), th.metal, { collide = false, shadow = false, name = "Handle" })
		pb:ball(0.5, at(0, 1.3, -0.65), rgb(200, 20, 20), NC)
		env.marker("TaskSocket", at(0, -0.5, -0.9), { TaskType = "EmergencyLever" })
	end,
}

F.personalItems = {
	size = v(2, 1, 1.6), interact = "PersonalItem", carry = { class = "Light", weight = 2 },
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local kind = rng:int(1, 4)
		if kind == 1 then -- bag
			pb:box(v(1.6, 1, 1), at(0, 0.5, 0), th.leather or th.fabric, NC)
			pb:box(v(1, 0.1, 0.1), at(0, 1.1, 0), rgb(30, 30, 30), NC)
			env.pb.model:SetAttribute("ItemKind", "Bag")
		elseif kind == 2 then -- mug + papers
			pb:cyl(0.5, 0.45, at(0.5, 0.25, 0) * ROT_X, rgb(230, 226, 214), NC)
			pb:box(v(1, 0.05, 1.3), at(-0.4, 0.03, 0) * CFrame.Angles(0, 0.3, 0), th.paper, NC)
			env.pb.model:SetAttribute("ItemKind", "Mug")
		elseif kind == 3 then -- photo frame
			pb:box(v(0.8, 1, 0.1), at(0, 0.5, 0) * CFrame.Angles(math.rad(-12), 0, 0), th.woodDark, NC)
			pb:box(v(0.6, 0.8, 0.05), at(0, 0.5, -0.06) * CFrame.Angles(math.rad(-12), 0, 0), rgb(120, 110, 96), NC)
			env.pb.model:SetAttribute("ItemKind", "Photo")
		else -- notebook + pen
			pb:box(v(1, 0.15, 1.3), at(0, 0.08, 0), th.accent, NC)
			pb:box(v(0.08, 0.08, 1), at(0.6, 0.08, 0), rgb(30, 30, 80), NC)
			env.pb.model:SetAttribute("ItemKind", "Notebook")
		end
	end,
}

F.photoFrame = {
	size = v(1.6, 2, 0.2), wall = true, mount = 5.4, interact = "Photo",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.6, 2, 0.12), at(0, 0, 0.04), th.woodDark, NC)
		local tones = { rgb(120, 110, 96), rgb(90, 86, 80), rgb(140, 128, 108) }
		pb:box(v(1.3, 1.7, 0.05), at(0, 0, -0.04), tones[env.rng:int(1, 3)], NC)
		pb:ball(0.5, at(0, 0.2, -0.05), rgb(70, 60, 54), NC)
	end,
}

F.securityConsole = {
	size = v(8, 6, 3), wall = true, interact = "Monitor",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(8, 3, 2.8), at(0, 1.5, 0.1), th.metalDark)
		pb:box(v(8.2, 0.25, 3), at(0, 3.1, 0), th.metal)
		for i = 0, 2 do
			for row = 0, 1 do
				local x = -2.6 + i * 2.6
				local y = 4.1 + row * 1.7
				pb:box(v(2.4, 1.6, 1.4), at(x, y, 0.6), th.plastic)
				local s = pb:box(v(2, 1.2, 0.1), at(x, y, -0.15), rgb(30, 50, 44), { collide = false, shadow = false, name = "Screen" })
				if rng:chance(0.55) then
					s.Material = Enum.Material.Neon
					s.Color = rgb(70, 120, 100)
				end
			end
		end
		for i = 0, 8 do
			pb:box(v(0.25, 0.1, 0.25), at(-3.2 + i * 0.8, 3.25, -0.9), if i % 3 == 0 then rgb(200, 40, 40) else rgb(60, 160, 60), NC)
		end
		env.marker("SecurityMonitor", at(0, 4, -1.6))
	end,
}

F.crtMonitor = {
	size = v(2, 1.8, 1.8), interact = "Monitor",
	build = function(pb, env)
		local th = env.th
		pb:box(v(2, 1.7, 1.7), at(0, 0.85, 0.1), th.plastic, NC)
		local s = pb:box(v(1.6, 1.2, 0.1), at(0, 0.9, -0.78), rgb(30, 46, 40), { collide = false, shadow = false, name = "Screen" })
		s.Material = if env.rng:chance(0.4) then Enum.Material.Neon else Enum.Material.Glass
	end,
}

F.securityCamera = {
	size = v(1, 1, 2), interact = "Camera",
	build = function(pb, env)
		local th = env.th
		pb:box(v(0.8, 0.3, 0.8), at(0, 0, 0.6), th.metalDark, NC)
		pb:box(v(0.2, 0.8, 0.2), at(0, -0.4, 0.6), th.metalDark, NC)
		pb:box(v(0.9, 0.8, 1.8), at(0, -0.9, 0) * CFrame.Angles(math.rad(-20), 0, 0), rgb(220, 220, 214), NC)
		pb:cyl(0.2, 0.5, at(0, -1.1, -0.95) * CFrame.Angles(math.rad(-20), math.pi / 2, 0), rgb(10, 10, 10), NC)
		pb:glow(v(0.12, 0.12, 0.05), at(0.3, -0.7, -0.9), rgb(255, 30, 30))
		env.marker("SecurityCameraMount", at(0, -0.9, -0.5) * CFrame.Angles(math.rad(-20), 0, 0))
	end,
}

F.speaker = {
	size = v(1.8, 1.3, 0.9), wall = true, mount = 9, interact = "Speaker",
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.8, 1.3, 0.8), at(0, 0, 0) * CFrame.Angles(math.rad(15), 0, 0), th.plastic, NC)
		pb:box(v(1.5, 1, 0.05), at(0, 0, -0.42) * CFrame.Angles(math.rad(15), 0, 0), rgb(30, 30, 30), NC)
		env.marker("SpeakerMount", at(0, 0, -0.6))
	end,
}

F.supplyLiftCage = {
	size = v(8, 9, 7), interact = "SupplyLift",
	build = function(pb, env)
		local th = env.th
		local cage = th.metalDark
		pb:box(v(8, 0.4, 7), at(0, 0.2, 0), th.floorAlt or th.metal)
		for _, x in ipairs({ -3.9, 3.9 }) do
			for _, z in ipairs({ -3.4, 3.4 }) do
				pb:box(v(0.4, 9, 0.4), at(x, 4.5, z), cage)
			end
		end
		pb:box(v(8, 0.4, 7), at(0, 9, 0), cage)
		for i = -3, 3 do
			pb:box(v(0.15, 8.4, 0.15), at(i * 1.1, 4.5, 3.4), cage, NC)
			pb:box(v(0.15, 8.4, 0.15), at(-3.9, 4.5, i * 0.95), cage, NC)
			pb:box(v(0.15, 8.4, 0.15), at(3.9, 4.5, i * 0.95), cage, NC)
		end
		-- open front gate (folded) + call panel
		pb:box(v(0.4, 8.4, 1.2), at(-3.6, 4.5, -3.9), cage, NC)
		pb:box(v(0.8, 1.4, 0.3), at(4.5, 4.2, -3.2), th.metal, NC)
		pb:glow(v(0.4, 0.4, 0.05), at(4.5, 4.5, -3.37), rgb(255, 180, 40))
		pb:box(v(2.4, 2, 2.4), at(1.5, 1.4, 1), { mat = "Wood", color = rgb(130, 100, 64) })
		env.marker("SupplyLift", at(0, 0.5, 0))
		env.marker("FoodSource", at(-1.5, 0.6, 0.5), { FoodType = "SupplyDrop" })
		env.marker("LootSpawn", at(1.5, 2.5, 1), { LootTier = "Supply" })
		env.marker("EventSocket", at(0, 0.5, 0), { EventType = "SupplyDrop" })
	end,
}

F.cellBench = {
	size = v(7, 2, 2.2), wall = true,
	build = function(pb, env)
		local th = env.th
		pb:box(v(7, 0.4, 2.2), at(0, 1.8, 0), th.metal)
		pb:box(v(0.3, 1.6, 2), at(-3.2, 0.8, 0), th.metalDark, NC)
		pb:box(v(0.3, 1.6, 2), at(3.2, 0.8, 0), th.metalDark, NC)
		for _, x in ipairs({ -2, 2 }) do
			pb:box(v(0.3, 0.3, 0.3), at(x, 2.2, 0.9), th.metalDark, NC)
		end
	end,
}

-- Large painted wall lettering ("ARRIVAL ZONE B-1", "SECTOR M-3"). opts.text, opts.width
F.paintedSign = {
	size = v(12, 2.6, 0.2), wall = true, mount = 7.5,
	build = function(pb, env)
		local th = env.th
		local w = env.opts.width or 12
		local p = pb:box(v(w, 2.4, 0.05), at(0, 0, 0.05), th.wallUpper, { collide = false, shadow = false, name = "SignSurface" })
		p.Transparency = 1
		Builder.text(p, Enum.NormalId.Front, env.opts.text or "SECTOR", {
			color = th.signPaint, font = Enum.Font.Oswald, ppu = 30, textTransparency = 0.08,
		})
		if th.style.hazardStripes then
			for i = 0, math.floor(w / 1.5) - 1 do
				pb:box(v(0.7, 0.4, 0.04), at(-w / 2 + 0.6 + i * 1.5, -1.5, 0.02) * CFrame.Angles(0, 0, math.rad(40)), th.hazard, NC)
			end
		end
		env.marker("NavigationLandmark", at(0, -2, -0.5), { LandmarkType = "PaintedSign", Text = env.opts.text or "" })
	end,
}

-- Small direction plate ("SAFE ROOM ->"). opts.text
F.directionSign = {
	size = v(5, 1.1, 0.2), wall = true, mount = 7.8,
	build = function(pb, env)
		local th = env.th
		local p = pb:box(v(5, 1.1, 0.1), at(0, 0, 0.03), th.plaqueColor, { collide = false, shadow = false, name = "Sign" })
		Builder.text(p, Enum.NormalId.Front, env.opts.text or "", { color = th.signText, font = Enum.Font.GothamBold })
	end,
}

-- Damp / peeling stain on a wall (Return, Blackout)
F.wallStain = {
	size = v(4, 4, 0.1), wall = true, mount = 6,
	build = function(pb, env)
		local rng = env.rng
		for _ = 1, 3 do
			pb:box(v(rng:range(1.2, 3.6), rng:range(1, 3.6), 0.04), at(rng:range(-1, 1), rng:range(-1, 1), 0)
				* CFrame.Angles(0, 0, rng:range(-0.4, 0.4)), Color3.fromRGB(60, 50, 36), { collide = false, shadow = false, transparency = 0.45 })
		end
	end,
}

return F
