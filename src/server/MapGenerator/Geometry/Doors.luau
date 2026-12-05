--[[
	LOCKDOWN :: Doors
	Frames and static door leaves for every opening. All doors are generated OPEN
	(DoorState = "Open") so the map is fully walkable in phase 1; the future door system
	closes / locks them using the prepared hinge data:

	  Door model (tag LockdownDoor) attributes:
	    DoorType ("Door"|"Double"|"Security"|"Cell"|"Blast"|"Secret"|"Arch"|"Stair"),
	    DoorState ("Open"), Lockable, ConnectsRooms ("<idA>-<idB>"), DoorId, RoomId (owner)
	  Leaf models ("Leaf", "LeafL", "LeafR"): PrimaryPart "Hinge" (invisible) + attribute
	    ClosedYaw (degrees around the hinge's Y axis that closes the leaf)
	  Blast doors: "Leaf" raised into the header, attribute ClosedOffsetY (studs to lower)

	Local door frame: origin = opening centre on the boundary plane at floor height,
	-Z (LookVector) points into the owner room, +X runs along the wall.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Tags = require(Shared.Tags)
local Constants = require(Shared.Constants)

local Builder = require(script.Parent.Builder)
local Markers = require(script.Parent.Parent.Markers)

local Doors = {}

local A = Tags.Attr

local OWNER_TAGS = { "SafeRoom", "Containment", "Secret", "Exit", "Security", "Entry", "SupplyLift", "Storage", "Workshop" }

local function ownerOf(o)
	if o.a.isCorridor and not o.b.isCorridor then
		return o.b
	elseif o.b.isCorridor and not o.a.isCorridor then
		return o.a
	elseif o.a.isCorridor and o.b.isCorridor then
		return o.a
	end
	for _, t in ipairs(OWNER_TAGS) do
		if o.a.m.tags[t] then
			return o.a
		elseif o.b.m.tags[t] then
			return o.b
		end
	end
	return o.a
end

local function leafModel(db, name: string, hingePos: Vector3, closedYaw: number)
	local lb = db:sub(name, CFrame.new(hingePos))
	local hinge = lb:box(Vector3.new(0.3, 0.3, 0.3), CFrame.identity, nil,
		{ collide = false, transparency = 1, name = "Hinge", shadow = false })
	lb.model.PrimaryPart = hinge
	lb.model:SetAttribute("ClosedYaw", closedYaw)
	return lb
end

-- Panel door leaf, built in leaf builder space: hinge at origin, leaf extends along -Z
local function buildLeaf(ctx, lb, width: number, height: number, style: string)
	local th = ctx.theme
	local t = 0.35
	if style == "wood" then
		lb:box(Vector3.new(t, height, width), CFrame.new(0.25, height / 2, -width / 2), th.door, { name = "Panel" })
		-- raised panels both sides
		for _, side in ipairs({ -1, 1 }) do
			lb:box(Vector3.new(0.08, height * 0.36, width * 0.7), CFrame.new(0.25 + side * 0.2, height * 0.72, -width / 2),
				th.doorFrame, { collide = false, shadow = false })
			lb:box(Vector3.new(0.08, height * 0.36, width * 0.7), CFrame.new(0.25 + side * 0.2, height * 0.3, -width / 2),
				th.doorFrame, { collide = false, shadow = false })
		end
	else
		lb:box(Vector3.new(t, height, width), CFrame.new(0.25, height / 2, -width / 2), th.door, { name = "Panel" })
		lb:box(Vector3.new(t + 0.1, height * 0.25, width * 0.4), CFrame.new(0.25, height * 0.72, -width / 2), th.glass,
			{ collide = false, shadow = false, transparency = 0.4, name = "Window" })
		lb:box(Vector3.new(t + 0.12, 0.25, width), CFrame.new(0.25, height * 0.35, -width / 2), th.metalDark,
			{ collide = false, shadow = false })
	end
	-- handle
	for _, side in ipairs({ -1, 1 }) do
		lb:box(Vector3.new(0.3, 0.15, 0.7), CFrame.new(0.25 + side * 0.35, height * 0.45, -width + 0.7), th.metal,
			{ collide = false, shadow = false, name = "Handle" })
	end
end

local function frameParts(ctx, db, w: number, h: number, zMin: number, zMax: number, surf, thick: number?)
	local depth = zMax - zMin + 0.3
	local zc = (zMin + zMax) / 2
	local tk = thick or 0.6
	db:box(Vector3.new(tk, h + tk, depth), CFrame.new(-w / 2 - tk / 2, (h + tk) / 2, zc), surf, { name = "Jamb" })
	db:box(Vector3.new(tk, h + tk, depth), CFrame.new(w / 2 + tk / 2, (h + tk) / 2, zc), surf, { name = "Jamb" })
	db:box(Vector3.new(w + tk * 2, tk, depth), CFrame.new(0, h + tk / 2, zc), surf, { name = "Header" })
end

local function plate(ctx, db, text: string, pos: Vector3, facingOwner: boolean, size: Vector3?)
	local th = ctx.theme
	local cf = CFrame.new(pos)
	if not facingOwner then
		cf = cf * CFrame.Angles(0, math.pi, 0)
	end
	return db:plate(size or Vector3.new(2.6, 0.9, 0.1), cf, th.plaqueColor, text, {
		color = th.signText, font = Enum.Font.SpecialElite, name = "RoomNumber",
	})
end

function Doors.build(ctx, o, parent: Instance)
	local th = ctx.theme
	local owner = ownerOf(o)
	local other = if owner == o.a then o.b else o.a
	local look = if owner == o.a then -Constants.dirVector(o.d) else Constants.dirVector(o.d)
	local pos = o.centre
	local cf = CFrame.lookAt(pos, pos + look)
	local w, h = o.width, o.height
	local kind = o.kind
	local zMin = if owner.isCorridor then 0 else -1
	local zMax = if other.isCorridor then 0 else 1
	local db = Builder.new(parent, cf, "Door_" .. o.id)
	local model = db.model
	local typeName = ({
		door = "Door", double = "Double", security = "Security", cell = "Cell", blast = "Blast",
		secret = "Secret", arch = "Arch", stair = "Stair", open = "Open",
	})[kind] or "Open"
	model:SetAttribute(A.DoorType, typeName)
	model:SetAttribute(A.DoorState, "Open")
	model:SetAttribute(A.Lockable, kind == "security" or kind == "cell" or kind == "blast" or kind == "door" or kind == "double")
	model:SetAttribute(A.ConnectsRooms, string.format("%d-%d", o.a.id, o.b.id))
	model:SetAttribute("DoorId", o.id)
	model:SetAttribute(A.RoomId, owner.id)
	model:SetAttribute("Width", w)
	model:SetAttribute("Height", h)
	Markers.tag(model, Tags.Door)
	local room = ctx.rooms[owner.id]
	local woodLevel = th.style.wainscot or th.style.arches
	local style = if woodLevel then "wood" else "metal"

	if kind == "door" or kind == "secret" then
		frameParts(ctx, db, w, h, zMin, zMax, th.doorFrame)
		local lb = leafModel(db, "Leaf", Vector3.new(-w / 2, 0, zMin - 0.05), -90)
		if kind == "secret" then
			-- disguised leaf: looks like the surrounding wall / a bookshelf from outside
			lb:box(Vector3.new(0.6, h - 0.1, w), CFrame.new(0.3, (h - 0.1) / 2, -w / 2), th.wallUpper, { name = "Panel" })
			if th.style.arches or th.style.wainscot then
				for i = 1, 4 do
					lb:box(Vector3.new(0.4, 0.2, w - 0.4), CFrame.new(0.75, i * (h / 5), -w / 2), th.woodDark,
						{ collide = false, shadow = false, name = "Shelf" })
				end
			end
			model:SetAttribute("Disguise", if th.style.arches then "Bookshelf" else "WallPanel")
			Markers.tag(model, Tags.SecretDoor)
		else
			buildLeaf(ctx, lb, w - 0.2, h - 0.15, style)
		end
	elseif kind == "double" then
		frameParts(ctx, db, w, h, zMin, zMax, th.doorFrame)
		local half = w / 2 - 0.1
		local l = leafModel(db, "LeafL", Vector3.new(-w / 2, 0, zMin - 0.05), -90)
		buildLeaf(ctx, l, half, h - 0.15, style)
		local r = leafModel(db, "LeafR", Vector3.new(w / 2, 0, zMin - 0.05), 90)
		-- mirrored leaf: rotate the leaf space by 180 degrees around the hinge
		r.frame = r.frame * CFrame.Angles(0, math.pi, 0)
		r:box(Vector3.new(0.35, h - 0.15, half), CFrame.new(0.25, (h - 0.15) / 2, half / 2), th.door, { name = "Panel" })
		r:box(Vector3.new(0.45, (h - 0.15) * 0.25, half * 0.4), CFrame.new(0.25, (h - 0.15) * 0.72, half / 2), th.glass,
			{ collide = false, shadow = false, transparency = 0.4 })
	elseif kind == "security" then
		-- heavy steel door with peephole: the safe room entrance (lockable later)
		frameParts(ctx, db, w, h, zMin, zMax, th.metalDark, 0.9)
		local lb = leafModel(db, "Leaf", Vector3.new(-w / 2, 0, zMin - 0.05), -90)
		local lw, lh = w - 0.2, h - 0.15
		lb:box(Vector3.new(0.7, lh, lw), CFrame.new(0.4, lh / 2, -lw / 2), th.metalDark, { name = "Panel" })
		for i = 1, 3 do
			lb:box(Vector3.new(0.85, 0.3, lw - 0.6), CFrame.new(0.4, lh * i / 4, -lw / 2), th.metal,
				{ collide = false, shadow = false })
		end
		local hole = lb:cyl(0.9, 0.35, CFrame.new(0.4, 5.3, -lw / 2), th.glass, { collide = false, shadow = false, name = "Peephole" })
		Markers.tag(hole, Tags.Peephole)
		lb:box(Vector3.new(0.3, 0.6, 0.9), CFrame.new(0.95, 4, -lw + 0.8), th.metal, { collide = false, shadow = false, name = "Lever" })
		model:SetAttribute("HasPeephole", true)
		Markers.tag(model, Tags.Peephole)
		-- keypad / lock box on the owner side wall
		db:box(Vector3.new(0.9, 1.3, 0.3), CFrame.new(w / 2 + 1.4, 4.2, zMin - 0.15), th.metal, { name = "LockPanel" })
		db:glow(Vector3.new(0.5, 0.2, 0.1), CFrame.new(w / 2 + 1.4, 4.6, zMin - 0.32), Color3.fromRGB(80, 220, 90))
		-- hazard sign outside
		db:plate(Vector3.new(4, 1.1, 0.1), CFrame.new(0, h + 1.5, zMax + 0.08) * CFrame.Angles(0, math.pi, 0), th.metalDark,
			"SAFE ROOM", { color = Color3.fromRGB(235, 230, 210), font = Enum.Font.GothamBlack })
	elseif kind == "cell" then
		frameParts(ctx, db, w, h, zMin, zMax, th.metalDark, 0.8)
		local lb = leafModel(db, "Leaf", Vector3.new(-w / 2, 0, zMin - 0.05), -90)
		local lw, lh = w - 0.2, h - 0.15
		lb:box(Vector3.new(0.4, 0.5, lw), CFrame.new(0.25, 0.4, -lw / 2), th.metalDark)
		lb:box(Vector3.new(0.4, 0.5, lw), CFrame.new(0.25, lh - 0.3, -lw / 2), th.metalDark)
		lb:box(Vector3.new(0.4, 0.4, lw), CFrame.new(0.25, lh * 0.5, -lw / 2), th.metalDark)
		local bars = math.floor(lw / 0.75)
		for i = 0, bars do
			lb:box(Vector3.new(0.25, lh - 0.2, 0.25), CFrame.new(0.25, lh / 2, -0.3 - i * (lw - 0.6) / bars), th.metal,
				{ name = "Bar", shadow = true })
		end
		local label = owner.p.label or other.p.label or "?"
		db:plate(Vector3.new(2.4, 2.4, 0.15), CFrame.new(0, h + 2, zMax + 0.1) * CFrame.Angles(0, math.pi, 0), th.hazard,
			label, { color = Color3.fromRGB(20, 20, 20), font = Enum.Font.GothamBlack, name = "CellLabel" })
		model:SetAttribute(A.ContainmentLabel, label)
	elseif kind == "blast" then
		frameParts(ctx, db, w, h, zMin, zMax, th.metalDark, 1.2)
		-- open blast door: slab raised into a housing above the opening
		local lb = db:sub("Leaf", CFrame.new(0, h, (zMin + zMax) / 2))
		lb:box(Vector3.new(w + 1, 2.2, 1.4), CFrame.new(0, 1.1, 0), th.metalDark, { name = "Housing" })
		local stripes = math.floor(w / 2)
		for i = 0, stripes - 1 do
			lb:box(Vector3.new(1, 0.5, 0.1), CFrame.new(-w / 2 + 1 + i * 2, 0.3, (zMax - zMin) / 2 + 0.75) * CFrame.Angles(0, 0, math.rad(35)),
				th.hazard, { collide = false, shadow = false })
		end
		lb.model:SetAttribute("ClosedOffsetY", -h)
		db:box(Vector3.new(w + 2.4, 0.3, 1.6), CFrame.new(0, 0.15, (zMin + zMax) / 2), th.metal, { name = "Rail" })
	elseif kind == "arch" then
		local surf = if th.style.arches then th.trim else th.doorFrame
		if th.style.arches then
			-- moulded arch: jambs + two corner wedges for the curved look
			frameParts(ctx, db, w, h, zMin, zMax, surf, 0.8)
			local wd = math.min(3, w / 3)
			db:wedge(Vector3.new(zMax - zMin + 0.3, wd, wd), CFrame.new(-w / 2 + wd / 2, h - wd / 2, (zMin + zMax) / 2)
				* CFrame.Angles(0, math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0), surf, { name = "ArchCorner" })
			db:wedge(Vector3.new(zMax - zMin + 0.3, wd, wd), CFrame.new(w / 2 - wd / 2, h - wd / 2, (zMin + zMax) / 2)
				* CFrame.Angles(0, -math.pi / 2, 0) * CFrame.Angles(math.pi, 0, 0), surf, { name = "ArchCorner" })
		elseif not (owner.isCorridor and other.isCorridor) then
			frameParts(ctx, db, w, h, zMin, zMax, surf, 0.4)
		end
	elseif kind == "stair" then
		if not (owner.isCorridor and other.isCorridor) then
			frameParts(ctx, db, w, h, zMin, zMax, th.metalDark, 0.3)
		end
	end

	-- room number plate on the outside, above the door (corridor side)
	if not owner.isCorridor and owner.p.roomNumber and kind ~= "open" and kind ~= "stair" and kind ~= "secret" then
		if kind ~= "security" and kind ~= "cell" then
			plate(ctx, db, owner.p.roomNumber, Vector3.new(0, h + 1.4, zMax + 0.08), false)
		end
	end
	-- ConnectionPoint marker shared by both rooms (registered in the owner room)
	if room then
		Markers.add(ctx, room, "ConnectionPoint", cf * CFrame.new(0, 0.1, 0), {
			DoorId = o.id, DoorType = typeName, ConnectsRooms = string.format("%d-%d", o.a.id, o.b.id),
			Width = w, Height = h,
		})
	end
	return model
end

return Doors
