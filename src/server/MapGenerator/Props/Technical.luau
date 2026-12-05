--[[
	LOCKDOWN :: Technical props – machinery, pipes, valves, power and workshop equipment.
	Machines that make noise get a NoiseSource marker (for the Listener), repairable things a
	TaskSocket, gas valves an EventSocket with EventType "GasValve".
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
local UP = CFrame.Angles(0, 0, math.pi / 2) -- cylinder axis X -> Y

F.workbench = {
	size = v(8, 3.6, 3.2), wall = true, interact = "Workbench",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local top = { mat = "WoodPlanks", color = rgb(140, 110, 72) }
		pb:box(v(8, 0.4, 3.2), at(0, 3.2, 0), top)
		for _, x in ipairs({ -3.7, 3.7 }) do
			for _, z in ipairs({ -1.4, 1.4 }) do
				pb:box(v(0.35, 3, 0.35), at(x, 1.5, z), th.metalDark)
			end
		end
		pb:box(v(7.6, 0.2, 2.8), at(0, 0.8, 0), th.metalDark, NC)
		-- pegboard with tools
		pb:box(v(8, 3.6, 0.2), at(0, 5.4, 1.5), { mat = "Wood", color = rgb(170, 140, 100) })
		for _ = 1, 6 do
			local x = rng:range(-3.4, 3.4)
			local y = rng:range(4.2, 6.6)
			pb:box(v(0.2, rng:range(0.8, 1.6), 0.15), at(x, y, 1.3) * CFrame.Angles(0, 0, math.rad(rng:range(-30, 30))), th.metal, NC)
		end
		-- vise + toolbox
		pb:box(v(1, 0.8, 1.2), at(3, 3.8, -0.6), th.metalDark, NC)
		pb:box(v(2, 0.9, 1), at(-2.4, 3.85, 0.6), { mat = "Metal", color = rgb(170, 40, 30) }, NC)
		-- clamp light
		local lamp = pb:cyl(0.8, 0.9, at(0, 6.8, 0.6) * CFrame.Angles(0, 0, math.rad(60)), th.metal, NC)
		lamp.Name = "Lamp"
		env.marker("CraftingStation", at(0, 3.5, -0.8), { StationType = "Workbench" })
		env.surface(v(1, 3.4, -0.4))
	end,
}

F.toolCabinet = {
	size = v(4, 5, 2), wall = true, interact = "Drawer", carry = { class = "Heavy", weight = 60 },
	build = function(pb, env)
		local red = { mat = "Metal", color = rgb(160, 36, 30) }
		pb:box(v(4, 5, 2), at(0, 2.5, 0), red)
		for i = 0, 5 do
			pb:box(v(3.6, 0.6, 0.08), at(0, 0.6 + i * 0.75, -1.02), red.color:Lerp(Color3.new(0, 0, 0), 0.25), NC)
			pb:box(v(1.6, 0.1, 0.1), at(0, 0.7 + i * 0.75, -1.1), env.th.metal, NC)
		end
		env.surface(v(0, 5, 0))
	end,
}

F.generator = {
	size = v(8, 5.2, 4.4), interact = "Generator",
	build = function(pb, env)
		local th = env.th
		local body = { mat = "Metal", color = rgb(70, 96, 76) }
		pb:box(v(8, 0.6, 4.4), at(0, 0.3, 0), th.metalDark)
		pb:box(v(5, 3.6, 3.6), at(-1.2, 2.4, 0), body)
		pb:cyl(3.2, 3, at(2.6, 2.2, 0), body)
		pb:box(v(1.6, 1.4, 0.2), at(-1.2, 3, -1.9), th.metalDark, NC)
		pb:glow(v(0.3, 0.3, 0.05), at(-1.6, 3.2, -2.02), rgb(255, 60, 40))
		pb:glow(v(0.3, 0.3, 0.05), at(-0.8, 3.2, -2.02), rgb(60, 255, 90), { off = true })
		pb:cyl(3, 0.6, at(-2, 5.4, 0.8) * UP, th.metalDark, NC)
		for i = 0, 4 do
			pb:box(v(0.15, 3, 3.7), at(-3.4 + i * 0.25, 2.4, 0), th.metalDark, NC)
		end
		env.marker("TaskSocket", at(-1.2, 1, -2.6), { TaskType = "Generator" })
		env.marker("NoiseSource", at(0, 2.5, 0), { NoiseType = "Generator" })
		env.marker("EventSocket", at(0, 1, -2.6), { EventType = "PowerNode" })
	end,
}

F.valveWheel = {
	size = v(1.8, 1.8, 1.4), wall = true, mount = 4.2, interact = "Valve",
	build = function(pb, env)
		local th = env.th
		local red = { mat = "Metal", color = rgb(170, 34, 28) }
		pb:cyl(1.4, 0.6, at(0, 0, 0.2) * CFrame.Angles(0, math.pi / 2, 0), th.pipe, NC)
		pb:cyl(0.2, 1.7, at(0, 0, -0.5) * CFrame.Angles(0, math.pi / 2, 0), red, { collide = false, shadow = false, name = "Wheel" })
		pb:cyl(0.25, 0.4, at(0, 0, -0.55) * CFrame.Angles(0, math.pi / 2, 0), th.metalDark, NC)
		pb:box(v(1.6, 0.15, 0.15), at(0, 0, -0.62), red, NC)
		pb:box(v(0.15, 1.6, 0.15), at(0, 0, -0.62), red, NC)
		env.marker("TaskSocket", at(0, -0.5, -1.2), { TaskType = "Valve" })
		env.marker("EventSocket", at(0, 0, -1.2), { EventType = "GasValve" })
	end,
}

F.electricalCabinet = {
	size = v(4.2, 7, 1.8), wall = true, interact = "ElectricalCabinet",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local body = { mat = "Metal", color = rgb(110, 116, 112) }
		pb:box(v(4.2, 7, 1.6), at(0, 3.5, 0.1), body)
		pb:box(v(1.95, 6.6, 0.08), at(-1.05, 3.5, -0.73), body.color:Lerp(Color3.new(0, 0, 0), 0.15), NC)
		pb:box(v(1.95, 6.6, 0.08), at(1.05, 3.5, -0.73), body.color:Lerp(Color3.new(0, 0, 0), 0.15), NC)
		pb:box(v(1, 1, 0.05), at(-1.05, 5.4, -0.79), env.th.hazard, NC)
		for i = 0, 3 do
			pb:glow(v(0.2, 0.2, 0.05), at(0.5 + i * 0.4, 6.4, -0.8), if rng:chance(0.3) then rgb(255, 50, 40) else rgb(60, 220, 80),
				{ off = rng:chance(0.3) })
		end
		pb:box(v(3.6, 0.5, 0.5), at(0, 7.3, 0.4), th.metalDark, NC)
		env.marker("TaskSocket", at(0, 2, -1.2), { TaskType = "ElectricalCabinet" })
		env.pb.model:SetAttribute("PowerCircuitGroup", env.room.circuit)
	end,
}

F.breakerPanel = {
	size = v(3.4, 4.4, 0.9), wall = true, mount = 4.6, interact = "FuseBox",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(3.4, 4.4, 0.8), at(0, 0, 0), th.metal, NC)
		for row = 0, 5 do
			for col = 0, 1 do
				local up = rng:chance(0.75)
				pb:box(v(0.5, 0.25, 0.3), at(-0.7 + col * 1.4, 1.6 - row * 0.6, -0.45) * CFrame.Angles(math.rad(if up then -25 else 25), 0, 0),
					rgb(30, 30, 30), NC)
			end
		end
		pb:box(v(2.4, 0.5, 0.05), at(0, 2.0, -0.42), env.th.hazard, NC)
		env.pb.model:SetAttribute("PowerCircuitGroup", env.room.sectorId .. "/MAIN")
		env.marker("TaskSocket", at(0, -1.5, -1), { TaskType = "Breaker" })
		env.marker("EventSocket", at(0, 0, -1), { EventType = "PowerNode" })
	end,
}

F.tank = {
	size = v(5.2, 10, 5.2),
	build = function(pb, env)
		local th = env.th
		local h = env.opts.height or 10
		pb:cyl(h - 1, 5, at(0, (h - 1) / 2 + 0.5, 0) * UP, { mat = "Metal", color = rgb(150, 150, 140) })
		pb:ball(5, at(0, h - 1, 0), { mat = "Metal", color = rgb(150, 150, 140) }, NC)
		for _, x in ipairs({ -1.8, 1.8 }) do
			pb:box(v(0.5, 1, 0.5), at(x, 0.5, 0), th.metalDark, NC)
		end
		pb:cyl(0.3, 5.15, at(0, h * 0.3, 0) * UP, th.metalDark, NC)
		pb:cyl(0.3, 5.15, at(0, h * 0.7, 0) * UP, th.metalDark, NC)
		pb:box(v(1.4, 0.8, 0.1), at(0, h * 0.5, -2.6), env.th.hazard, NC)
	end,
}

F.pump = {
	size = v(5, 4, 3.4), interact = "Pump",
	build = function(pb, env)
		local th = env.th
		local body = { mat = "Metal", color = rgb(46, 84, 130) }
		pb:box(v(5, 0.5, 3.2), at(0, 0.25, 0), th.metalDark)
		pb:cyl(3, 2.4, at(-0.6, 1.8, 0), body)
		pb:box(v(1.6, 2, 2), at(1.8, 1.5, 0), body)
		pb:cyl(3, 0.8, at(-0.6, 3.6, 0) * UP, th.pipe, NC)
		pb:cyl(0.5, 1.3, at(-0.6, 1.8, -1.3) * CFrame.Angles(0, math.pi / 2, 0), th.metalDark, NC)
		env.marker("NoiseSource", at(0, 2, 0), { NoiseType = "Pump" })
		env.marker("TaskSocket", at(1.8, 1, -1.8), { TaskType = "Pump" })
	end,
}

F.boiler = {
	size = v(6, 8, 5), interact = "Boiler",
	build = function(pb, env)
		local th = env.th
		local body = { mat = "Metal", color = rgb(96, 60, 46) }
		pb:cyl(7, 5, at(0, 3.5, 0.2) * UP, body)
		pb:box(v(3, 2.4, 0.5), at(0, 2, -2.3), th.metalDark)
		local fire = pb:glow(v(1.6, 0.8, 0.1), at(0, 1.8, -2.6), rgb(255, 110, 40))
		pb:cyl(2, 1, at(1.6, 7.8, 0.6) * UP, th.pipe, NC)
		pb:cyl(0.3, 1.2, at(-1.4, 4.4, -2.4) * CFrame.Angles(0, math.pi / 2, 0), rgb(230, 226, 210), NC)
		env.light(fire, 0.7, 12, rgb(255, 130, 60))
		env.marker("NoiseSource", at(0, 3, 0), { NoiseType = "Boiler" })
		env.marker("TaskSocket", at(0, 1, -3.2), { TaskType = "Boiler" })
	end,
}

F.controlDesk = {
	size = v(8, 4.4, 3.2), wall = true, interact = "ControlPanel",
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(8, 3, 2.8), at(0, 1.5, 0.2), th.metal)
		pb:wedge(v(8, 1.2, 2.4), at(0, 3.6, 0.2) * CFrame.Angles(0, math.pi, 0), th.metalDark)
		for i = 0, 9 do
			local c = ({ rgb(200, 40, 30), rgb(60, 200, 80), rgb(240, 190, 50) })[rng:int(1, 3)]
			pb:glow(v(0.3, 0.3, 0.3), at(-3.4 + i * 0.75, 3.55, -0.3), c, { off = rng:chance(0.4) })
		end
		pb:cyl(0.2, 1, at(-2.5, 3.2, -0.95) * CFrame.Angles(0, math.pi / 2, 0), rgb(220, 216, 200), NC)
		pb:cyl(0.2, 1, at(-1.2, 3.2, -0.95) * CFrame.Angles(0, math.pi / 2, 0), rgb(220, 216, 200), NC)
		env.marker("TaskSocket", at(0, 2, -1.8), { TaskType = "ControlPanel" })
	end,
}

F.fanUnit = {
	size = v(6, 6, 2.4), wall = true, interact = "Vent",
	build = function(pb, env)
		local th = env.th
		pb:box(v(6, 6, 1.6), at(0, 3, 0.4), th.metal)
		pb:cyl(0.6, 5, at(0, 3, -0.5) * CFrame.Angles(0, math.pi / 2, 0), rgb(18, 18, 18), NC)
		for i = 0, 2 do
			pb:box(v(4.4, 0.7, 0.15), at(0, 3, -0.6) * CFrame.Angles(0, 0, i * math.pi / 3), th.metalDark, { collide = false, shadow = false, name = "Blade" })
		end
		pb:cyl(0.3, 5.2, at(0, 3, -0.85) * CFrame.Angles(0, math.pi / 2, 0), th.metalDark, NC)
		env.marker("NoiseSource", at(0, 3, -1), { NoiseType = "Fan" })
		env.marker("VentEncounterPoint", at(0, 3, -1.4))
		env.marker("VentShortcutCandidate", at(0, 1, -1.4))
	end,
}

F.pipeCluster = {
	size = v(6, 12, 1.6), wall = true,
	build = function(pb, env)
		local th = env.th
		local h = env.opts.height or 12
		for i = 0, 3 do
			local d = 0.6 + (i % 2) * 0.5
			pb:cyl(h, d, at(-2.2 + i * 1.45, h / 2, 0.2) * UP, th.pipe, NC)
			for y = 2, h - 1, 4 do
				pb:cyl(0.3, d + 0.25, at(-2.2 + i * 1.45, y, 0.2) * UP, th.metalDark, NC)
			end
		end
	end,
}

F.cableTray = {
	size = v(10, 1, 1.6), wall = true, mount = 9,
	build = function(pb, env)
		local th = env.th
		local len = env.opts.length or 10
		pb:box(v(len, 0.2, 1.4), at(0, 0, 0), th.metalDark, NC)
		for i = 0, 2 do
			pb:cyl(len, 0.3, at(0, 0.25, -0.4 + i * 0.4), ({ rgb(30, 30, 30), rgb(120, 30, 30), rgb(40, 40, 90) })[i + 1], NC)
		end
	end,
}

F.floorGrate = {
	size = v(4, 0.2, 4),
	build = function(pb, env)
		local th = env.th
		pb:box(v(4, 0.05, 4), at(0, 0.03, 0), rgb(10, 10, 10), NC)
		for i = -4, 4 do
			pb:box(v(0.15, 0.08, 4), at(i * 0.45, 0.05, 0), th.metalDark, NC)
		end
		pb:box(v(4.2, 0.09, 0.2), at(0, 0.05, -2), th.metalDark, NC)
		pb:box(v(4.2, 0.09, 0.2), at(0, 0.05, 2), th.metalDark, NC)
	end,
}

F.puddle = {
	size = v(5, 0.05, 4),
	build = function(pb, env)
		local rng = env.rng
		for _ = 1, 3 do
			local p = pb:cyl(0.04, rng:range(1.6, 3.4), at(rng:range(-1.2, 1.2), 0.02, rng:range(-1, 1)) * UP,
				rgb(30, 34, 36), { collide = false, shadow = false, name = "Puddle" })
			p.Material = Enum.Material.Glass
			p.Reflectance = 0.25
			p.Transparency = 0.2
		end
	end,
}

F.debris = {
	size = v(4, 1.2, 4),
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		for _ = 1, rng:int(3, 6) do
			local s = v(rng:range(0.4, 1.6), rng:range(0.2, 0.7), rng:range(0.4, 1.4))
			pb:box(s, at(rng:range(-1.6, 1.6), s.Y / 2, rng:range(-1.6, 1.6)) * CFrame.Angles(rng:range(-0.4, 0.4), rng:range(0, 3), rng:range(-0.4, 0.4)),
				if rng:chance(0.5) then th.ceiling else th.wallUpper, NC)
		end
	end,
}

F.workLight = {
	size = v(2, 6, 2), carry = { class = "Medium", weight = 12 },
	build = function(pb, env)
		local th = env.th
		for i = 0, 2 do
			local a = i * math.pi * 2 / 3
			pb:box(v(0.15, 5.2, 0.15), at(math.cos(a) * 0.6, 2.5, math.sin(a) * 0.6) * CFrame.Angles(math.sin(a) * 0.2, 0, -math.cos(a) * 0.2), th.metalDark, NC)
		end
		pb:box(v(1.4, 1, 0.6), at(0, 5.3, 0), { mat = "Metal", color = rgb(220, 180, 40) }, NC)
		local lamp = pb:glow(v(1.1, 0.7, 0.1), at(0, 5.3, -0.32), env.lightTheme.color)
		env.light(lamp, 0.8, 14)
	end,
}

F.hangingCables = {
	size = v(3, 4, 3),
	build = function(pb, env)
		local rng = env.rng
		local top = env.opts.height or 10
		for _ = 1, rng:int(2, 4) do
			local len = rng:range(2, 5)
			pb:box(v(0.15, len, 0.15), at(rng:range(-1.2, 1.2), top - len / 2, rng:range(-1.2, 1.2)) * CFrame.Angles(rng:range(-0.2, 0.2), 0, rng:range(-0.2, 0.2)),
				rgb(24, 24, 24), NC)
		end
	end,
}

return F
