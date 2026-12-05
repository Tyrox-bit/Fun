--[[
	LOCKDOWN :: Furniture props (seating, tables, storage, beds, decoration).
	Prop space: origin = floor centre, front = -Z, back = +Z. See PropLibrary.
]]

local F = {}

local function v(x, y, z)
	return Vector3.new(x, y, z)
end
local function at(x, y, z)
	return CFrame.new(x, y, z)
end
local NC = { collide = false, shadow = false }
local NCS = { collide = false }

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

local BOOK_COLORS = { rgb(110, 36, 30), rgb(40, 60, 90), rgb(48, 80, 52), rgb(130, 104, 60), rgb(70, 50, 40), rgb(150, 140, 120) }

local function legs4(pb, w: number, d: number, h: number, surf, t: number?)
	local s = t or 0.3
	for _, x in ipairs({ -w / 2 + s, w / 2 - s }) do
		for _, z in ipairs({ -d / 2 + s, d / 2 - s }) do
			pb:box(v(s, h, s), at(x, h / 2, z), surf, NCS)
		end
	end
end

local function books(pb, env, x0: number, x1: number, y: number, z: number, depth: number)
	local rng = env.rng
	local x = x0
	while x < x1 - 0.4 do
		local w = rng:range(0.25, 0.5)
		local h = rng:range(0.9, 1.5)
		if rng:chance(0.85) then
			local col = BOOK_COLORS[rng:int(1, #BOOK_COLORS)]
			local tilt = if rng:chance(0.1) then CFrame.Angles(0, 0, math.rad(rng:range(-20, 20))) else CFrame.identity
			pb:box(v(w, h, depth * 0.8), at(x + w / 2, y + h / 2, z) * tilt, col, NC)
		end
		x += w + 0.04
	end
end

---------------------------------------------------------------------------------- seating

F.chair = {
	size = v(2, 3.6, 2), carry = { class = "Light", weight = 6 },
	build = function(pb, env)
		local th = env.th
		local surf = if th.style.wainscot or th.style.arches then th.wood else th.metal
		pb:box(v(1.9, 0.25, 1.9), at(0, 1.8, 0), surf)
		legs4(pb, 1.9, 1.9, 1.8, surf, 0.2)
		pb:box(v(1.9, 1.8, 0.2), at(0, 2.9, 0.85), surf)
		if th.style.arches then
			pb:box(v(1.6, 0.2, 1.6), at(0, 1.98, 0), th.fabric, NC)
		end
	end,
}

F.officeChair = {
	size = v(2.4, 3.8, 2.4), carry = { class = "Light", weight = 12 },
	build = function(pb, env)
		local th = env.th
		pb:cyl(1.6, 0.3, at(0, 0.9, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, NCS)
		pb:box(v(2.2, 0.2, 0.3), at(0, 0.15, 0), th.metalDark, NC)
		pb:box(v(0.3, 0.2, 2.2), at(0, 0.15, 0), th.metalDark, NC)
		pb:box(v(2.1, 0.5, 2.1), at(0, 1.9, 0), th.fabric)
		pb:box(v(2, 2.2, 0.4), at(0, 3.2, 0.9), th.fabric)
	end,
}

F.armchair = {
	size = v(3.6, 3.8, 3.4), carry = { class = "Heavy", weight = 40 },
	build = function(pb, env)
		local th = env.th
		local surf = if env.levelId == "Illusion" then th.fabric else th.leather
		pb:box(v(3.6, 1.6, 3.2), at(0, 0.8, 0), surf)
		pb:box(v(2.6, 0.5, 2.6), at(0, 1.85, -0.2), surf, NCS)
		pb:box(v(3.6, 2.4, 0.7), at(0, 2.6, 1.25), surf)
		pb:box(v(0.6, 1, 3.2), at(-1.5, 2.1, 0), surf)
		pb:box(v(0.6, 1, 3.2), at(1.5, 2.1, 0), surf)
		env.marker("SeatedFigureSocket", at(0, 2.1, -0.2))
	end,
}

F.sofa = {
	size = v(8, 3.4, 3.4), carry = { class = "TwoPerson", weight = 70 },
	build = function(pb, env)
		local th = env.th
		local surf = if env.levelId == "Illusion" then th.fabric else th.leather
		pb:box(v(8, 1.5, 3.2), at(0, 0.75, 0), surf)
		pb:box(v(3.4, 0.5, 2.6), at(-1.8, 1.75, -0.2), surf, NCS)
		pb:box(v(3.4, 0.5, 2.6), at(1.8, 1.75, -0.2), surf, NCS)
		pb:box(v(8, 2.2, 0.7), at(0, 2.4, 1.25), surf)
		pb:box(v(0.7, 1, 3.2), at(-3.65, 2, 0), surf)
		pb:box(v(0.7, 1, 3.2), at(3.65, 2, 0), surf)
		env.marker("SeatedFigureSocket", at(-1.8, 2, -0.2))
		env.marker("SeatedFigureSocket", at(1.8, 2, -0.2))
	end,
}

F.bench = {
	size = v(6, 2, 2), carry = { class = "Heavy", weight = 30 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(6, 0.35, 1.8), at(0, 1.8, 0), th.wood)
		legs4(pb, 5.6, 1.6, 1.65, th.metalDark, 0.25)
	end,
}

-- row of connected waiting chairs (Arrival waiting areas)
F.waitingChairs = {
	size = v(8.4, 3.6, 2.4), carry = { class = "TwoPerson", weight = 45 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(8.2, 0.25, 0.4), at(0, 1.2, 0), th.metalDark, NC)
		for i = 0, 3 do
			local x = -3.15 + i * 2.1
			pb:box(v(1.9, 0.35, 1.9), at(x, 1.7, 0), th.fabric)
			pb:box(v(1.9, 1.8, 0.3), at(x, 2.8, 0.85), th.fabric)
			pb:box(v(0.25, 1.4, 0.25), at(x, 0.7, 0), th.metalDark, NC)
		end
	end,
}

---------------------------------------------------------------------------------- tables

F.desk = {
	size = v(6, 3, 3), wall = true,
	build = function(pb, env)
		local th = env.th
		local surf = if th.style.wainscot or th.style.arches then th.woodDark else th.metal
		pb:box(v(6, 0.3, 3), at(0, 2.85, 0), surf)
		pb:box(v(0.3, 2.7, 2.8), at(-2.8, 1.35, 0), surf)
		pb:box(v(1.8, 2.7, 2.8), at(2.0, 1.35, 0), surf)
		pb:box(v(3.6, 1.6, 0.15), at(-0.7, 1.9, 1.3), surf, NCS)
		for i = 0, 2 do
			pb:box(v(1.5, 0.6, 0.1), at(2.0, 0.6 + i * 0.85, -1.42), th.trim, NC)
			pb:box(v(0.6, 0.12, 0.12), at(2.0, 0.6 + i * 0.85, -1.52), th.metal, NC)
		end
		env.surface(v(-1.2, 3, 0))
		if env.opts.variant == "pc" then
			pb:box(v(2.2, 1.8, 1.8), at(-0.8, 3.9, 0.3), th.plastic)
			local scr = pb:box(v(1.7, 1.3, 0.1), at(-0.8, 3.95, -0.62), Color3.fromRGB(30, 46, 40), { collide = false, name = "Screen" })
			scr.Material = if env.rng:chance(0.3) then Enum.Material.Neon else Enum.Material.Glass
			pb:box(v(2.2, 0.15, 0.8), at(-0.8, 3.08, -0.9), th.plastic, NC)
			pb:box(v(0.4, 0.4, 1.6), at(1.2, 3.2, 0.3), th.plastic, NC)
		elseif env.opts.variant == "papers" then
			for _ = 1, 3 do
				pb:box(v(0.9, 0.04, 1.2), at(env.rng:range(-2, 1), 3.02, env.rng:range(-0.8, 0.8))
					* CFrame.Angles(0, math.rad(env.rng:range(0, 90)), 0), th.paper, NC)
			end
		end
		env.marker("HideSpot", at(-0.9, 0.8, 0), { HideType = "UnderDesk" })
	end,
}

F.tableRect = {
	size = v(6, 3, 4),
	build = function(pb, env)
		local th = env.th
		local surf = if th.style.wainscot or th.style.arches then th.wood else th.metal
		pb:box(v(6, 0.3, 4), at(0, 2.85, 0), surf)
		legs4(pb, 5.6, 3.6, 2.7, surf)
		env.surface(v(0, 3, 0))
	end,
}

F.tableRound = {
	size = v(4.4, 3, 4.4),
	build = function(pb, env)
		local th = env.th
		pb:cyl(0.3, 4.4, at(0, 2.85, 0) * CFrame.Angles(0, 0, math.pi / 2), th.wood)
		pb:cyl(2.7, 0.5, at(0, 1.35, 0) * CFrame.Angles(0, 0, math.pi / 2), th.woodDark)
		pb:cyl(0.2, 2, at(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), th.woodDark, NC)
		env.surface(v(0, 3, 0))
	end,
}

F.diningTable = {
	size = v(12, 3, 4.6),
	build = function(pb, env)
		local th = env.th
		pb:box(v(12, 0.35, 4.4), at(0, 2.85, 0), th.woodDark)
		pb:box(v(11.6, 0.05, 1.6), at(0, 3.05, 0), th.paper, NC)
		legs4(pb, 11.4, 3.8, 2.7, th.woodDark, 0.45)
		for i = -1, 1 do
			pb:cyl(0.6, 0.3, at(i * 3.5, 3.35, 0) * CFrame.Angles(0, 0, math.pi / 2), th.plaqueColor, NC)
		end
		env.surface(v(-3, 3.05, 1))
		env.surface(v(3, 3.05, -1))
	end,
}

F.coffeeTable = {
	size = v(4.4, 1.6, 2.6),
	build = function(pb, env)
		local th = env.th
		pb:box(v(4.4, 0.3, 2.6), at(0, 1.45, 0), th.woodDark)
		legs4(pb, 4, 2.2, 1.3, th.woodDark, 0.25)
		env.surface(v(0, 1.6, 0))
	end,
}

F.counter = {
	size = v(8, 3.8, 2.6),
	build = function(pb, env)
		local th = env.th
		pb:box(v(8, 3.4, 2.2), at(0, 1.7, 0.2), th.wood)
		pb:box(v(8.4, 0.3, 2.6), at(0, 3.55, 0), th.woodDark)
		pb:box(v(8, 0.5, 0.2), at(0, 0.25, -0.95), th.baseboard, NC)
		env.surface(v(-2, 3.7, 0))
		env.surface(v(2, 3.7, 0))
		env.marker("HideSpot", at(0, 1, 1.4), { HideType = "BehindCounter" })
	end,
}

---------------------------------------------------------------------------------- storage

F.bookshelf = {
	size = v(6, 8, 1.6), wall = true, carry = { class = "TwoPerson", weight = 80 },
	build = function(pb, env)
		local th = env.th
		local surf = th.woodDark
		pb:box(v(6, 8, 0.2), at(0, 4, 0.7), surf)
		pb:box(v(0.25, 8, 1.6), at(-2.9, 4, 0), surf)
		pb:box(v(0.25, 8, 1.6), at(2.9, 4, 0), surf)
		for i = 0, 4 do
			local y = 0.15 + i * 1.9
			pb:box(v(5.6, 0.2, 1.5), at(0, y, 0), surf)
			if i < 4 then
				books(pb, env, -2.7, 2.7, y + 0.1, 0, 1.4)
			end
		end
		env.surface(v(0, 2.1, 0))
	end,
}

F.metalShelf = {
	size = v(6, 7, 2), wall = true, carry = { class = "TwoPerson", weight = 60 },
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		for _, x in ipairs({ -2.9, 2.9 }) do
			for _, z in ipairs({ -0.85, 0.85 }) do
				pb:box(v(0.2, 7, 0.2), at(x, 3.5, z), th.metalDark, NCS)
			end
		end
		for i = 0, 3 do
			local y = 0.4 + i * 2.1
			pb:box(v(6, 0.15, 2), at(0, y, 0), th.metal)
			if i < 3 then
				local x = -2.4
				while x < 2.4 do
					local w = rng:range(0.9, 1.7)
					if rng:chance(0.7) then
						local h = rng:range(0.7, 1.6)
						pb:box(v(w, h, rng:range(1, 1.7)), at(x + w / 2, y + 0.07 + h / 2, 0),
							if rng:chance(0.5) then { mat = "Cardboard", color = Color3.fromRGB(150, 118, 78) } else th.plastic, NC)
					end
					x += w + 0.15
				end
			end
			env.surface(v(rng:range(-1.5, 1.5), y + 0.1, 0))
		end
	end,
}

F.fileCabinet = {
	size = v(2.2, 4.6, 2.4), wall = true, interact = "FileCabinet", carry = { class = "Heavy", weight = 45 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(2.2, 4.6, 2.4), at(0, 2.3, 0), th.metal)
		for i = 0, 3 do
			local y = 0.6 + i * 1.1
			pb:box(v(1.9, 0.95, 0.1), at(0, y, -1.22), th.metalDark, NC)
			pb:box(v(0.7, 0.15, 0.15), at(0, y + 0.2, -1.3), th.metal, NC)
		end
		env.surface(v(0, 4.6, 0))
	end,
}

F.drawerCabinet = {
	size = v(3.2, 3.2, 2), wall = true, interact = "Drawer", carry = { class = "Heavy", weight = 35 },
	build = function(pb, env)
		local th = env.th
		local surf = if th.style.wainscot or th.style.arches then th.wood else th.metal
		pb:box(v(3.2, 3.2, 2), at(0, 1.6, 0), surf)
		for i = 0, 2 do
			pb:box(v(2.9, 0.85, 0.1), at(0, 0.55 + i * 1, -1.02), th.trim, NC)
			pb:box(v(0.8, 0.12, 0.12), at(0, 0.6 + i * 1, -1.1), th.metal, NC)
		end
		env.surface(v(0, 3.2, 0))
	end,
}

F.locker = {
	size = v(2.4, 7, 2.2), wall = true, interact = "Locker", carry = { class = "TwoPerson", weight = 60 },
	build = function(pb, env)
		local th = env.th
		local surf = if env.levelId == "Illusion" then th.woodDark else { mat = "Metal", color = th.door.color }
		pb:box(v(2.4, 7, 0.2), at(0, 3.5, 1), surf)
		pb:box(v(0.15, 7, 2.2), at(-1.12, 3.5, 0), surf)
		pb:box(v(0.15, 7, 2.2), at(1.12, 3.5, 0), surf)
		pb:box(v(2.4, 0.15, 2.2), at(0, 6.93, 0), surf)
		pb:box(v(2.4, 0.3, 2.2), at(0, 0.15, 0), surf)
		local door = pb:box(v(2.2, 6.6, 0.12), at(0, 3.55, -1.05), surf, { name = "LockerDoor" })
		door:SetAttribute("ClosedState", true)
		for i = 0, 3 do
			pb:box(v(1.2, 0.12, 0.08), at(0, 5.8 + i * 0.25, -1.13), th.metalDark, NC)
		end
		pb:box(v(0.2, 0.7, 0.2), at(0.8, 3.6, -1.18), th.metal, NC)
		env.marker("HideSpot", at(0, 3, 0), { HideType = "Locker" })
	end,
}

F.crate = {
	size = v(3, 3, 3), carry = { class = "Medium", weight = 25 },
	build = function(pb, env)
		local th = env.th
		local surf = th.wood
		pb:box(v(3, 3, 3), at(0, 1.5, 0), surf)
		for _, z in ipairs({ -1.52, 1.52 }) do
			pb:box(v(3.05, 0.3, 0.1), at(0, 2.7, z), th.woodDark, NC)
			pb:box(v(3.05, 0.3, 0.1), at(0, 0.3, z), th.woodDark, NC)
			pb:box(v(3.6, 0.3, 0.1), at(0, 1.5, z) * CFrame.Angles(0, 0, math.rad(40)), th.woodDark, NC)
		end
		env.surface(v(0, 3, 0))
	end,
}

F.crateStack = {
	size = v(4.2, 6, 4.2),
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(4, 3, 4), at(0, 1.5, 0), th.wood)
		pb:box(v(3, 2.6, 3), at(rng:range(-0.4, 0.4), 4.3, rng:range(-0.4, 0.4)) * CFrame.Angles(0, math.rad(rng:range(-12, 12)), 0), th.woodDark)
		env.surface(v(0, 5.6, 0))
	end,
}

F.barrel = {
	size = v(2.6, 3.8, 2.6), carry = { class = "Heavy", weight = 50 },
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local col = ({ Color3.fromRGB(120, 40, 30), Color3.fromRGB(50, 70, 110), Color3.fromRGB(190, 150, 40), Color3.fromRGB(70, 80, 60) })[rng:int(1, 4)]
		pb:cyl(3.7, 2.5, at(0, 1.85, 0) * CFrame.Angles(0, 0, math.pi / 2), { mat = "Metal", color = col })
		pb:cyl(0.15, 2.6, at(0, 1.2, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, NC)
		pb:cyl(0.15, 2.6, at(0, 2.6, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, NC)
		env.surface(v(0, 3.7, 0))
	end,
}

F.boxes = {
	size = v(3.4, 2.6, 3), carry = { class = "Light", weight = 8 },
	build = function(pb, env)
		local rng = env.rng
		local card = { mat = "Cardboard", color = Color3.fromRGB(156, 122, 80) }
		pb:box(v(2.2, 1.4, 1.8), at(-0.5, 0.7, 0.2), card)
		pb:box(v(1.6, 1.1, 1.4), at(0.6, 0.55, -0.4) * CFrame.Angles(0, math.rad(rng:range(-20, 20)), 0), card)
		pb:box(v(1.5, 1, 1.3), at(-0.4, 1.9, 0.1) * CFrame.Angles(0, math.rad(rng:range(-30, 30)), 0), card)
	end,
}

---------------------------------------------------------------------------------- beds

F.bunkBed = {
	size = v(3.8, 6.6, 7.6), interact = "BunkBed", carry = { class = "TwoPerson", weight = 90 },
	build = function(pb, env)
		local th = env.th
		local frame = th.metalDark
		for _, x in ipairs({ -1.75, 1.75 }) do
			for _, z in ipairs({ -3.65, 3.65 }) do
				pb:box(v(0.3, 6.6, 0.3), at(x, 3.3, z), frame)
			end
		end
		for _, y in ipairs({ 1.4, 4.6 }) do
			pb:box(v(3.8, 0.3, 7.6), at(0, y, 0), frame)
			pb:box(v(3.4, 0.6, 7.2), at(0, y + 0.45, 0), { mat = "Fabric", color = Color3.fromRGB(150, 150, 140) }, { name = "Mattress" })
			pb:box(v(2.4, 0.4, 1.2), at(0, y + 0.95, 3), { mat = "Fabric", color = Color3.fromRGB(200, 196, 186) }, NC)
			pb:box(v(3.4, 0.2, 4.4), at(0, y + 0.82, -1.2), th.fabric, NC)
		end
		-- ladder at the foot end
		pb:box(v(0.2, 4.6, 0.2), at(-1, 2.3, -3.85), frame, NC)
		pb:box(v(0.2, 4.6, 0.2), at(0.2, 2.3, -3.85), frame, NC)
		for i = 1, 3 do
			pb:box(v(1.4, 0.15, 0.15), at(-0.4, i * 1.2, -3.85), frame, NC)
		end
		pb:box(v(3.8, 1, 0.2), at(0, 5.7, 0), frame, NC)
		env.marker("SleepSlot", at(0, 2.2, 0), { Bunk = "Lower" })
		env.marker("SleepSlot", at(0, 5.4, 0), { Bunk = "Upper" })
		env.marker("HideSpot", at(0, 0.6, 0), { HideType = "UnderBed" })
	end,
}

F.bed = {
	size = v(4.2, 3.6, 7.6), carry = { class = "TwoPerson", weight = 70 },
	build = function(pb, env)
		local th = env.th
		local wood = th.woodDark
		pb:box(v(4.2, 1, 7.4), at(0, 1.1, 0), wood)
		legs4(pb, 4, 7.2, 0.7, wood, 0.4)
		pb:box(v(3.9, 0.7, 7), at(0, 1.95, 0), { mat = "Fabric", color = Color3.fromRGB(214, 206, 190) })
		pb:box(v(4, 0.25, 4.6), at(0, 2.35, -1.1), th.fabric, NC)
		pb:box(v(2.6, 0.5, 1.2), at(0, 2.5, 2.8), { mat = "Fabric", color = Color3.fromRGB(230, 226, 214) }, NC)
		pb:box(v(4.2, 3.6, 0.4), at(0, 1.8, 3.7), wood)
		env.marker("HideSpot", at(0, 0.4, 0), { HideType = "UnderBed" })
	end,
}

---------------------------------------------------------------------------------- decoration

F.plant = {
	size = v(2.2, 5, 2.2), carry = { class = "Light", weight = 10 },
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		local dead = (th.style.damage or 0) > 0.3 and rng:chance(0.6)
		pb:cyl(1.8, 1.8, at(0, 0.9, 0) * CFrame.Angles(0, 0, math.pi / 2), { mat = "Slate", color = Color3.fromRGB(120, 90, 70) })
		local leaf = if dead then Color3.fromRGB(96, 84, 52) else Color3.fromRGB(58, 92, 48)
		for i = 1, 5 do
			pb:ball(rng:range(1.1, 1.8), at(rng:range(-0.5, 0.5), 2.2 + i * 0.5, rng:range(-0.5, 0.5)),
				{ mat = "Grass", color = leaf }, NC)
		end
	end,
}

F.floorLamp = {
	size = v(1.8, 6, 1.8), carry = { class = "Light", weight = 6 },
	build = function(pb, env)
		local th = env.th
		pb:cyl(0.2, 1.6, at(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, NC)
		pb:box(v(0.2, 5, 0.2), at(0, 2.6, 0), th.metalDark, NC)
		pb:cyl(1.4, 1.8, at(0, 5.4, 0) * CFrame.Angles(0, 0, math.pi / 2), { mat = "Fabric", color = Color3.fromRGB(220, 196, 150) },
			{ collide = false, shadow = false, transparency = 0.15 })
		local bulb = pb:ball(0.6, at(0, 5.1, 0), env.lightTheme.color, NC)
		bulb.Material = Enum.Material.Neon
		env.light(bulb, 0.6, 12)
	end,
}

F.painting = {
	size = v(5, 4, 0.3), wall = true, mount = 5,
	build = function(pb, env)
		local th = env.th
		local rng = env.rng
		pb:box(v(5, 4, 0.2), at(0, 0, 0.05), th.plaqueColor or th.woodDark, NC)
		local tones = { Color3.fromRGB(60, 70, 50), Color3.fromRGB(80, 60, 40), Color3.fromRGB(40, 48, 66), Color3.fromRGB(90, 80, 70) }
		pb:box(v(4.4, 3.4, 0.1), at(0, 0, -0.07), tones[rng:int(1, #tones)], NC)
		-- abstract landscape: horizon + blob
		pb:box(v(4.4, 1.2, 0.05), at(0, -1.1, -0.14), tones[rng:int(1, #tones)]:Lerp(Color3.new(0, 0, 0), 0.3), NC)
		pb:ball(1.2, at(rng:range(-1.4, 1.4), rng:range(-0.2, 0.8), -0.12), tones[rng:int(1, #tones)]:Lerp(Color3.new(1, 1, 1), 0.3), NC)
	end,
}

F.mannequin = {
	size = v(2, 6.6, 2), carry = { class = "Medium", weight = 15 },
	build = function(pb, env)
		local skin = { mat = "SmoothPlastic", color = Color3.fromRGB(210, 200, 186) }
		pb:cyl(0.2, 1.6, at(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), env.th.metalDark, NC)
		pb:box(v(0.2, 2.6, 0.2), at(0, 1.4, 0), env.th.metalDark, NC)
		pb:box(v(1.8, 2.4, 0.9), at(0, 3.9, 0), skin)
		pb:box(v(1.2, 0.8, 0.8), at(0, 2.9, 0), skin)
		pb:ball(1.1, at(0, 5.8, 0), skin)
		pb:box(v(0.5, 2.2, 0.5), at(-1.15, 3.7, 0) * CFrame.Angles(0, 0, math.rad(8)), skin, NC)
		pb:box(v(0.5, 2.2, 0.5), at(1.15, 3.7, 0) * CFrame.Angles(0, 0, math.rad(-8)), skin, NC)
		env.marker("DecorFigureSocket", at(0, 3.3, 0), { FigureType = "Mannequin" })
	end,
}

F.fireplace = {
	size = v(8, 8, 2.6), wall = true,
	build = function(pb, env)
		local th = env.th
		local stone = { mat = "Brick", color = Color3.fromRGB(120, 90, 70) }
		pb:box(v(8, 5, 2.4), at(0, 2.5, 0.1), stone)
		pb:box(v(8.6, 0.4, 2.8), at(0, 5.2, 0), th.woodDark)
		pb:box(v(5, 3.4, 1.6), at(0, 1.7, -0.5), Color3.fromRGB(16, 12, 10), { name = "Hearth" })
		pb:box(v(5, 3, 1), at(0, 6.9, 0.8), stone)
		local embers = pb:glow(v(3, 0.4, 1), at(0, 0.4, -0.6), Color3.fromRGB(255, 110, 40), { name = "Embers" })
		for i = -1, 1 do
			pb:cyl(3, 0.5, at(i * 0.4, 0.75, -0.5) * CFrame.Angles(0, math.rad(80 + i * 15), 0), th.woodDark, NC)
		end
		env.light(embers, 0.9, 14, Color3.fromRGB(255, 140, 70))
		env.surface(v(-2.5, 5.4, 0))
	end,
}

F.rug = {
	size = v(8, 0.1, 6),
	build = function(pb, env)
		local th = env.th
		pb:box(v(8, 0.06, 6), at(0, 0.03, 0), th.fabric, NC)
		pb:box(v(7, 0.07, 5), at(0, 0.035, 0), th.accent, NC)
		pb:box(v(6.2, 0.08, 4.2), at(0, 0.04, 0), th.fabric, NC)
	end,
}

F.coatRack = {
	size = v(1.6, 6, 1.6), carry = { class = "Light", weight = 5 },
	build = function(pb, env)
		local th = env.th
		pb:cyl(0.2, 1.4, at(0, 0.1, 0) * CFrame.Angles(0, 0, math.pi / 2), th.woodDark, NC)
		pb:box(v(0.25, 5.8, 0.25), at(0, 2.9, 0), th.woodDark, NC)
		for i = 0, 3 do
			pb:box(v(0.9, 0.12, 0.12), at(0, 5.6, 0) * CFrame.Angles(0, i * math.pi / 2, math.rad(-25)) * CFrame.new(0.4, 0, 0), th.woodDark, NC)
		end
		if env.rng:chance(0.6) then
			pb:box(v(1.3, 2.6, 0.5), at(0.4, 4.4, 0), th.fabric, NC)
		end
	end,
}

F.suitcase = {
	size = v(2.6, 1.9, 1), carry = { class = "Light", weight = 9 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(2.6, 1.8, 0.9), at(0, 0.9, 0), th.leather)
		pb:box(v(0.9, 0.2, 0.3), at(0, 1.9, 0), th.metalDark, NC)
		pb:box(v(2.7, 0.15, 0.95), at(0, 1.2, 0), th.plaqueColor, NC)
	end,
}

F.luggageCart = {
	size = v(3.8, 7, 6), interact = "Cart", carry = { class = "Heavy", weight = 35 },
	build = function(pb, env)
		local th = env.th
		local brass = th.plaqueColor
		pb:box(v(3.6, 0.3, 5.6), at(0, 0.9, 0), { mat = "Fabric", color = Color3.fromRGB(110, 30, 30) })
		for _, z in ipairs({ -2.7, 2.7 }) do
			pb:box(v(0.25, 6.4, 0.25), at(-1.6, 4, z), brass, NC)
			pb:box(v(0.25, 6.4, 0.25), at(1.6, 4, z), brass, NC)
		end
		pb:box(v(3.6, 0.25, 0.25), at(0, 7, -2.7), brass, NC)
		pb:box(v(3.6, 0.25, 0.25), at(0, 7, 2.7), brass, NC)
		pb:box(v(0.25, 0.25, 5.6), at(0, 7, 0), brass, NC)
		for _, x in ipairs({ -1.4, 1.4 }) do
			for _, z in ipairs({ -2.4, 2.4 }) do
				pb:cyl(0.4, 0.9, at(x, 0.45, z), th.metalDark, NC)
			end
		end
		pb:box(v(2.6, 1.8, 0.9), at(0, 1.95, -1.4), th.leather, NC)
		pb:box(v(2.2, 1.5, 0.9), at(0.2, 1.8, 0.6), th.fabric, NC)
	end,
}

F.toilet = {
	size = v(2.4, 3.4, 3),
	build = function(pb, env)
		local white = { mat = "Marble", color = Color3.fromRGB(226, 226, 220) }
		pb:box(v(1.6, 1.6, 2), at(0, 0.8, -0.2), white)
		pb:box(v(2.2, 0.2, 2.4), at(0, 1.7, -0.3), white, NC)
		pb:box(v(2.2, 2, 0.9), at(0, 2.2, 1), white)
	end,
}

F.sink = {
	size = v(3, 3.4, 2), wall = true,
	build = function(pb, env)
		local th = env.th
		local white = { mat = "Marble", color = Color3.fromRGB(226, 226, 220) }
		pb:box(v(3, 0.8, 2), at(0, 2.8, 0), white)
		pb:box(v(2.2, 0.3, 1.3), at(0, 3.1, -0.1), Color3.fromRGB(150, 150, 146), NC)
		pb:box(v(0.6, 2.4, 0.6), at(0, 1.2, 0.5), white, NC)
		pb:box(v(0.2, 0.8, 0.2), at(0, 3.5, 0.6), th.metal, NC)
	end,
}

F.stallWall = {
	size = v(0.3, 6.5, 5),
	build = function(pb, env)
		pb:box(v(0.3, 6, 5), at(0, 3.5, 0), env.th.plastic)
	end,
}

F.trashBin = {
	size = v(1.6, 2.4, 1.6), carry = { class = "Light", weight = 4 },
	build = function(pb, env)
		pb:cyl(2.4, 1.6, at(0, 1.2, 0) * CFrame.Angles(0, 0, math.pi / 2), env.th.metal)
		if env.rng:chance(0.5) then
			pb:box(v(0.8, 0.5, 0.8), at(0.1, 2.5, 0.1) * CFrame.Angles(0.4, 0.3, 0.2), env.th.paper, NC)
		end
	end,
}

F.waterCooler = {
	size = v(1.8, 5.2, 1.8), wall = true, carry = { class = "Medium", weight = 18 },
	build = function(pb, env)
		local th = env.th
		pb:box(v(1.6, 3.4, 1.6), at(0, 1.7, 0), th.plastic)
		pb:cyl(1.6, 1.4, at(0, 4.2, 0) * CFrame.Angles(0, 0, math.pi / 2), { mat = "Glass", color = Color3.fromRGB(150, 190, 220) },
			{ collide = false, transparency = 0.35 })
		pb:box(v(0.4, 0.3, 0.3), at(0, 2.6, -0.9), Color3.fromRGB(50, 90, 180), NC)
		env.marker("FoodSource", at(0, 2.6, -1.2), { FoodType = "Water" })
	end,
}

F.cubicle = {
	size = v(8, 5, 8),
	build = function(pb, env)
		local th = env.th
		local panel = { mat = "Fabric", color = th.wallAlt.color:Lerp(Color3.fromRGB(110, 110, 110), 0.4) }
		pb:box(v(8, 5, 0.4), at(0, 2.5, 3.8), panel)
		pb:box(v(0.4, 5, 7.6), at(-3.8, 2.5, 0), panel)
		pb:box(v(0.4, 5, 4), at(3.8, 2.5, 1.8), panel)
		for _, x in ipairs({ -3.8, 3.8 }) do
			pb:box(v(0.5, 0.2, 0.5), at(x, 5.05, 3.8), th.metal, NC)
		end
		-- L-desk
		pb:box(v(7, 0.25, 2.6), at(0, 2.85, 2.3), th.wood)
		pb:box(v(2.6, 0.25, 3.6), at(-2.2, 2.85, -0.8), th.wood)
		pb:box(v(0.25, 2.7, 2.4), at(3.3, 1.35, 2.3), th.metalDark, NCS)
		pb:box(v(2.4, 2.7, 0.25), at(-2.2, 1.35, -2.5), th.metalDark, NCS)
		-- retro PC
		pb:box(v(2, 1.7, 1.7), at(0.5, 3.8, 2.6), th.plastic)
		local scr = pb:box(v(1.6, 1.2, 0.1), at(0.5, 3.85, 1.72), Color3.fromRGB(28, 44, 38), { collide = false, name = "Screen" })
		scr.Material = if env.rng:chance(0.25) then Enum.Material.Neon else Enum.Material.Glass
		pb:box(v(2, 0.12, 0.7), at(0.5, 3.03, 0.9), th.plastic, NC)
		for _ = 1, 2 do
			pb:box(v(0.9, 0.04, 1.2), at(env.rng:range(-3, -1.6), 3.0, env.rng:range(-1.5, 0.5)) * CFrame.Angles(0, env.rng:range(0, 1.5), 0), th.paper, NC)
		end
		env.surface(v(-2.2, 3.0, -0.6))
		env.marker("HideSpot", at(1.5, 0.8, 2.2), { HideType = "UnderDesk" })
	end,
}

F.pillar = {
	size = v(2.6, 12, 2.6),
	build = function(pb, env)
		local th = env.th
		local h = env.opts.height or 12
		if th.style.arches then
			pb:box(v(2.6, h, 2.6), at(0, h / 2, 0), th.wallAlt)
			pb:box(v(3.2, 1, 3.2), at(0, 0.5, 0), th.woodDark)
			pb:box(v(3.2, 0.8, 3.2), at(0, h - 0.4, 0), th.trim)
		else
			pb:box(v(2.6, h, 2.6), at(0, h / 2, 0), th.wallUpper)
			pb:box(v(2.8, (th.style.wainscotHeight or 3), 2.8), at(0, (th.style.wainscotHeight or 3) / 2, 0), th.wallLower)
		end
		env.marker("NavigationLandmark", at(0, 6, 0), { LandmarkType = "Pillar" })
	end,
}

F.piano = {
	size = v(6, 4.4, 2.6), wall = true, interact = "Piano",
	build = function(pb, env)
		local th = env.th
		local black = Color3.fromRGB(20, 18, 18)
		pb:box(v(6, 4.4, 2), at(0, 2.2, 0.3), black)
		pb:box(v(5.6, 0.2, 0.9), at(0, 2.7, -1.1), Color3.fromRGB(230, 226, 214), NC)
		pb:box(v(6, 0.3, 1), at(0, 2.4, -1.1), black, NC)
		env.marker("DistractionPoint", at(0, 3, -1.4), { DistractionType = "Piano" })
	end,
}

return F
