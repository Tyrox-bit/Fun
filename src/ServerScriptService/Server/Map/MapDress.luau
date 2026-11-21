-- MapDress: a visual finishing pass for script-built maps. Runs after a builder, adds no
-- gameplay. Only built-in materials/textures - no uploaded assets needed.
--   * two-tone walls with dado rail + skirting (institutional paint)
--   * fake volumetric light cones under outdoor lamps and flood lights (Beams)
--   * ground mist and steam (ParticleEmitters, built-in smoke texture)
--   * puddles (reflective, wet look in the storm)
--   * a few flickering fluorescent tubes (client side, see AtmosphereController)
--   * terrain look: grass blades, muted material colours
-- Clients scale or switch the effects off per graphics profile (tags FZ_LightCone, FZ_Mist).

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local MapDress = {}

local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

local function part(parent: Instance, name: string, size: Vector3, cframe: CFrame, color: Color3, material: Enum.Material): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.CastShadow = false
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = material
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = parent
	return p
end

local function folderIn(model: Instance, name: string): Folder
	local f = model:FindFirstChild(name)
	if not f then
		f = Instance.new("Folder")
		f.Name = name
		f.Parent = model
	end
	return f :: Folder
end

---------------------------------------------------------------------------
-- Walls: lower paint band, dado rail and skirting on both faces of every wall segment
---------------------------------------------------------------------------
export type WallStyle = { lower: Color3, rail: Color3, skirting: Color3, height: number?, minLength: number?, material: Enum.Material?, skip: { Enum.Material }? }

function MapDress.Walls(model: Instance, style: WallStyle, folderName: string?)
	local walls = model:FindFirstChild(folderName or "Walls")
	if not walls then
		return
	end
	local out = folderIn(model, "WallTrim")
	local band = style.height or 4.2
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") and wall.Name == "Wall" and not table.find(style.skip or {}, wall.Material) then
			local size = wall.Size
			local alongX = size.X >= size.Z
			local length = if alongX then size.X else size.Z
			local thickness = if alongX then size.Z else size.X
			if length >= (style.minLength or 2) and size.Y >= 6 then
				local bottom = wall.CFrame.Position.Y - size.Y / 2
				for _, side in { -1, 1 } do
					local offset = side * (thickness / 2 + 0.06)
					local function strip(name: string, height: number, y: number, depth: number, color: Color3, material: Enum.Material)
						local s = if alongX then Vector3.new(length, height, depth) else Vector3.new(depth, height, length)
						local center = wall.CFrame.Position
						local pos = if alongX then Vector3.new(center.X, bottom + y, center.Z + offset) else Vector3.new(center.X + offset, bottom + y, center.Z)
						part(out, name, s, CFrame.new(pos), color, material)
					end
					strip("PaintBand", band, band / 2, 0.08, style.lower, style.material or Enum.Material.Plaster)
					strip("DadoRail", 0.22, band + 0.05, 0.18, style.rail, Enum.Material.Wood)
					strip("Skirting", 0.5, 0.25, 0.2, style.skirting, Enum.Material.SmoothPlastic)
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- Light cones: a soft, additive beam from a lamp along its light direction
---------------------------------------------------------------------------
local function cone(lamp: BasePart, direction: Vector3, length: number, spread: number, color: Color3, strength: number?)
	local a0 = Instance.new("Attachment")
	a0.Name = "ConeStart"
	a0.Parent = lamp
	local a1 = Instance.new("Attachment")
	a1.Name = "ConeEnd"
	a1.Parent = lamp
	-- attachments live in the lamp's space
	a1.Position = lamp.CFrame:PointToObjectSpace(lamp.CFrame.Position + direction.Unit * length)
	local beam = Instance.new("Beam")
	beam.Name = "LightCone"
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Width0 = 1.2
	beam.Width1 = math.clamp(spread, 4, 26)
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Texture = ""
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Color = ColorSequence.new(color)
	local s = strength or 0.82
	beam.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, s),
		NumberSequenceKeypoint.new(0.6, math.min(1, s + 0.1)),
		NumberSequenceKeypoint.new(1, 1),
	})
	beam.Parent = lamp
	CollectionService:AddTag(beam, "FZ_LightCone")
	return beam
end

-- Every SpotLight on a lamp whose name is in `names` gets a cone in its light direction.
function MapDress.LightCones(model: Instance, names: { string }, maxLength: number?)
	for _, lamp in model:GetDescendants() do
		if lamp:IsA("BasePart") and table.find(names, lamp.Name) then
			local light = lamp:FindFirstChildWhichIsA("SpotLight")
			if light then
				local cf = lamp.CFrame
				local direction = if light.Face == Enum.NormalId.Bottom then -cf.UpVector
					elseif light.Face == Enum.NormalId.Front then cf.LookVector
					elseif light.Face == Enum.NormalId.Top then cf.UpVector
					else -cf.UpVector
				local length = math.min(maxLength or 34, light.Range * 0.8)
				if direction.Y < -0.5 then
					length = math.min(length, cf.Position.Y + 0.5) -- down to the ground
				end
				local spread = length * math.tan(math.rad(math.min(light.Angle, 100) / 2)) * 1.4
				cone(lamp, direction, length, spread, light.Color, if direction.Y < -0.5 then 0.8 else 0.86)
			end
		end
	end
end

-- Moonlight through a window: a long pale shaft from outside down into the room.
function MapDress.Shaft(lamp: BasePart, to: Vector3, width: number, color: Color3)
	local direction = to - lamp.CFrame.Position
	cone(lamp, direction, direction.Magnitude, width, color, 0.9)
end

---------------------------------------------------------------------------
-- Mist, steam, puddles
---------------------------------------------------------------------------
-- Low drifting ground mist over an area (one emitter part per call).
function MapDress.Mist(model: Instance, center: Vector3, size: Vector3, color: Color3?, density: number?)
	local holder = part(folderIn(model, "Atmosphere"), "MistArea", Vector3.new(size.X, 1, size.Z), CFrame.new(center + Vector3.new(0, 0.6, 0)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Mist"
	emitter.Texture = SMOKE
	emitter.Color = ColorSequence.new(color or Color3.fromRGB(170, 180, 195))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 10), NumberSequenceKeypoint.new(1, 18) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.88),
		NumberSequenceKeypoint.new(0.7, 0.9),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(14, 22)
	emitter.Rate = (density or 1) * math.clamp(size.X * size.Z / 900, 0.5, 6)
	emitter.Speed = NumberRange.new(0.4, 1.2)
	emitter.SpreadAngle = Vector2.new(180, 10)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-6, 6)
	emitter.LightInfluence = 0.8
	emitter.LightEmission = 0
	emitter.Acceleration = Vector3.new(0.3, 0, 0.15)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
	emitter:SetAttribute("BaseRate", emitter.Rate)
	emitter.Parent = holder
	CollectionService:AddTag(emitter, "FZ_Mist")
	return holder
end

-- A thin column of steam (pipes, shafts, the Array).
function MapDress.Steam(model: Instance, position: Vector3, direction: Vector3?, color: Color3?)
	local holder = part(folderIn(model, "Atmosphere"), "SteamSource", Vector3.new(0.6, 0.6, 0.6), CFrame.lookAt(position, position + (direction or Vector3.yAxis)), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
	holder.Transparency = 1
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "Steam"
	emitter.Texture = SMOKE
	emitter.Color = ColorSequence.new(color or Color3.fromRGB(210, 214, 220))
	emitter.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.8), NumberSequenceKeypoint.new(1, 5) })
	emitter.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.7), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(2.5, 4)
	emitter.Rate = 6
	emitter.Speed = NumberRange.new(2, 4)
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.EmissionDirection = Enum.NormalId.Front
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-20, 20)
	emitter.LightInfluence = 0.9
	emitter:SetAttribute("BaseRate", emitter.Rate)
	emitter.Parent = holder
	CollectionService:AddTag(emitter, "FZ_Mist")
	return holder
end

-- Flat reflective puddles at the given rectangles { { x, z, sizeX, sizeZ, y? } }.
function MapDress.Puddles(model: Instance, list: { { number } })
	local out = folderIn(model, "Puddles")
	for i, p in list do
		local puddle = part(out, "Puddle", Vector3.new(p[3], 0.04, p[4]), CFrame.new(p[1], (p[5] or 0) + 0.06, p[2]) * CFrame.Angles(0, (i * 1.7) % 3, 0), Color3.fromRGB(26, 30, 34), Enum.Material.Glass)
		puddle.Transparency = 0.25
		puddle.Reflectance = 0.35
	end
end

-- A share of decorative fluorescent fixtures flickers now and then (client side).
function MapDress.Flicker(model: Instance, share: number, seed: number)
	local rng = Random.new(seed)
	for _, fixture in model:GetDescendants() do
		if fixture:IsA("BasePart") and string.sub(fixture.Name, 1, 8) == "Fixture_" and rng:NextNumber() < share then
			CollectionService:AddTag(fixture, "FZ_Flicker")
		end
	end
end

---------------------------------------------------------------------------
-- Surfaces: photo-scanned texture variants for specific parts (part.MaterialVariant).
-- A variant only applies when its base material matches the part (else it is skipped), and
-- falls back to the base material while its images are not uploaded yet.
---------------------------------------------------------------------------
local BY_NAME = {
	Trunk = "Bark", Branch = "Bark",
	Timber = "Timber", TimberCap = "Timber", PortalBeam = "Timber", PortalPost = "Timber", Sleeper = "Timber", ShedPost = "Timber", Rafter = "Timber",
	Container = "Container", ContainerRib = "Container",
	ShedRoof = "Corrugated",
	Generator = "Machine", Drum = "Machine", TurbineHousing = "Machine", Pump = "Machine", Transformer = "Machine", WindingDrum = "Machine", Fin = "Machine",
	NaveFloor = "ChapelFloor", ApseFloor = "ChapelFloor", TowerFloor = "ChapelFloor", AltarStep = "ChapelFloor",
	Bench = "DarkWood", BenchLeg = "DarkWood", PewBack = "DarkWood", Cross = "DarkWood", CrossBar = "DarkWood", BellYoke = "DarkWood",
	Rubble = "Rubble", CollapseRubble = "Rubble", SpoilHeap = "Rubble",
	DamFront = "DamConcrete", DamBack = "DamConcrete", DamCapW = "DamConcrete", DamCapE = "DamConcrete", DamFrontPortalTop = "DamConcrete",
	Buttress = "DamConcrete", RampSupport = "DamConcrete", YardPillar = "DamConcrete", LandingPost = "DamConcrete",
	Ceiling = "Ceiling", InclineWall = "CrackedWall", GalleryCeiling = "RoofConcrete", PortalCeiling = "RoofConcrete", InclineCeiling = "RoofConcrete",
	DoorFrame = "DoorMetal", DoorHeader = "DoorMetal",
}
-- per base material: which variant a floor / roof / door of that material gets
local FLOOR = { Concrete = "ConcreteFloor", WoodPlanks = "OldFloor", Ground = "MineFloor" }
local ROOF = { Concrete = "RoofConcrete" }
local DOOR = { Metal = "DoorMetal", Wood = "DarkWood" }

local function wallVariant(wall: BasePart, mapId: string): string?
	if wall.Material ~= Enum.Material.Concrete then
		return nil
	end
	local p = wall.CFrame.Position
	if mapId == "church" then
		return "CrackedWall" -- the bunker under the hill
	elseif mapId == "dam03" and p.Z < 0 then
		return "CrackedWall" -- the gallery inside the dam
	elseif mapId == "relay07" and math.abs(p.X) < 50 then
		return "CrackedWall" -- halls and corridors around the core
	end
	return nil
end

-- rain-soaked outdoor ground and damp mine galleries (Wet* variants: glossy, water film)
local WET = {
	relay07 = { Asphalt = "WetAsphalt", Pavement = "WetPavement" },
	dam03 = { Asphalt = "WetAsphalt", Pavement = "WetPavement" },
	mine = { Asphalt = "WetAsphalt" },
}

function MapDress.Surfaces(model: Instance, mapId: string, textures: any)
	local variants = textures.Variants
	local function base(name: string?): string?
		local spec = name and variants[name]
		return spec and spec.base
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local name = part.Name
			local material = part.Material.Name
			-- the mine: tunnel ceilings are raw rock, not concrete
			if mapId == "mine" and name == "Roof" and part.CFrame.Position.Z < 0 and part.Material == Enum.Material.Concrete then
				part.Material = Enum.Material.Rock
				material = "Rock"
			end
			local variant: string? = BY_NAME[name]
			if not variant then
				if name == "Wall" then
					variant = wallVariant(part, mapId)
				elseif name == "Floor" or string.sub(name, 1, 6) == "Floor_" or string.sub(name, -5) == "Floor" or name == "Ceiling" then
					variant = FLOOR[material]
				elseif name == "Roof" or string.sub(name, 1, 5) == "Roof_" or string.sub(name, -4) == "Roof" then
					variant = ROOF[material]
				elseif string.match(name, "^Door%d+$") then
					variant = DOOR[material]
				end
			elseif name == "Ceiling" and material ~= "Concrete" then
				variant = FLOOR[material]
			end
			local wet = WET[mapId]
			if wet and wet[material] then
				variant = wet[material]
			elseif mapId == "mine" and material == "Ground" and variant == "MineFloor" and part.CFrame.Position.Z < 0 then
				variant = "WetMineFloor" -- the galleries drip
			end
			if variant and base(variant) == material then
				part.MaterialVariant = "SR_" .. variant
			end
		end
	end
end

---------------------------------------------------------------------------
-- Grime: water stains, rust streaks, mould, soot, cracks, tally marks on walls.
-- Decals (tag FZ_Grime, attribute Kind) get their image from TextureService / the bake.
---------------------------------------------------------------------------
local GRIME = {
	-- kind, weight, width, height, vertical anchor (0 = bottom, 1 = top of the wall)
	{ "water_stain", 5, 8, 7, 1 },
	{ "rust_streak", 3, 3, 6, 0.85 },
	{ "mould", 3, 6, 5, 0 },
	{ "soot", 2, 5, 6, 0.7 },
	{ "cracks", 3, 6, 6, 0.5 },
	{ "tally", 1, 3.2, 2.6, 0.38 },
}

function MapDress.Grime(model: Instance, seed: number, chance: number?, folderName: string?)
	local walls = model:FindFirstChild(folderName or "Walls")
	if not walls then
		return
	end
	local rng = Random.new(seed)
	local out = folderIn(model, "Grime")
	local total = 0
	for _, entry in GRIME do
		total += entry[2]
	end
	local tallies = 0
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") and wall.Name == "Wall" and wall.Size.Y >= 6 and rng:NextNumber() < (chance or 0.4) then
			local size = wall.Size
			local alongX = size.X >= size.Z
			local length = if alongX then size.X else size.Z
			local thickness = if alongX then size.Z else size.X
			if length >= 7 then
				local pickAt = rng:NextNumber() * total
				local kind = GRIME[1]
				for _, entry in GRIME do
					pickAt -= entry[2]
					if pickAt <= 0 then
						kind = entry
						break
					end
				end
				if kind[1] == "tally" then
					tallies += 1
				end
				if kind[1] ~= "tally" or tallies <= 3 then
					local w = math.min(kind[3], length - 1)
					local h = math.min(kind[4], size.Y - 0.5)
					local center = wall.CFrame.Position
					local bottom = center.Y - size.Y / 2
					local y = bottom + h / 2 + (size.Y - h) * kind[5]
					local along = rng:NextNumber(-(length - w) / 2, (length - w) / 2)
					local side = if rng:NextNumber() < 0.5 then -1 else 1
					local normal = if alongX then Vector3.new(0, 0, side) else Vector3.new(side, 0, 0)
					local tangent = if alongX then Vector3.new(along, 0, 0) else Vector3.new(0, 0, along)
					local pos = Vector3.new(center.X, y, center.Z) + tangent + normal * (thickness / 2 + 0.14)
					local holder = part(out, "Grime_" .. kind[1], Vector3.new(w, h, 0.05), CFrame.lookAt(pos, pos + normal), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
					holder.Transparency = 1
					local decal = Instance.new("Decal")
					decal.Face = Enum.NormalId.Front
					decal.Texture = ""
					decal.Transparency = 0.1
					decal:SetAttribute("Kind", kind[1])
					decal.Parent = holder
					CollectionService:AddTag(decal, "FZ_Grime")
				end
			end
		end
	end
end

---------------------------------------------------------------------------
-- EdgeDirt: contact shadow + dirt line along the foot of every wall, and a darker band
-- under the ceiling (fake ambient occlusion - Roblox has none). A tiling Texture (tag
-- FZ_Grime, Kind "edge_dirt") on a thin strip just in front of the skirting.
---------------------------------------------------------------------------
function MapDress.EdgeDirt(model: Instance, seed: number, folderName: string?)
	local walls = model:FindFirstChild(folderName or "Walls")
	if not walls then
		return 0
	end
	local rng = Random.new(seed)
	local out = folderIn(model, "EdgeDirt")
	local count = 0
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") and wall.Name == "Wall" and wall.Size.Y >= 6 then
			local size = wall.Size
			local alongX = size.X >= size.Z
			local length = if alongX then size.X else size.Z
			local thickness = if alongX then size.Z else size.X
			if length >= 3 then
				local center = wall.CFrame.Position
				local bottom = center.Y - size.Y / 2
				local top = center.Y + size.Y / 2
				for _, side in { -1, 1 } do
					local normal = if alongX then Vector3.new(0, 0, side) else Vector3.new(side, 0, 0)
					local function band(height: number, y: number, flip: boolean, transparency: number)
						local pos = Vector3.new(center.X, y, center.Z) + normal * (thickness / 2 + 0.18)
						local cf = CFrame.lookAt(pos, pos + normal)
						if flip then
							cf *= CFrame.Angles(0, 0, math.pi)
						end
						local holder = part(out, "EdgeDirt", Vector3.new(length, height, 0.05), cf, Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
						holder.Transparency = 1
						local texture = Instance.new("Texture")
						texture.Face = Enum.NormalId.Front
						texture.Texture = ""
						texture.StudsPerTileU = 9
						texture.StudsPerTileV = height
						texture.OffsetStudsU = rng:NextNumber(0, 9)
						texture.Transparency = transparency
						texture:SetAttribute("Kind", "edge_dirt")
						texture.Parent = holder
						CollectionService:AddTag(texture, "FZ_Grime")
						count += 1
					end
					band(2.6, bottom + 1.3, false, 0.05)
					if size.Y <= 16 then
						band(2.2, top - 1.1, true, 0.4)
					end
				end
			end
		end
	end
	return count
end

---------------------------------------------------------------------------
-- Pipes: painted pipe runs with wall brackets high up along concrete walls, ending in
-- elbows into the wall. Placed only where nothing else is (lamps, signs, beams, doors).
---------------------------------------------------------------------------
local function aabb(p: BasePart): (Vector3, Vector3)
	local cf, s = p.CFrame, p.Size
	local r = cf - cf.Position
	local ex = Vector3.new(
		math.abs(r.XVector.X) * s.X + math.abs(r.YVector.X) * s.Y + math.abs(r.ZVector.X) * s.Z,
		math.abs(r.XVector.Y) * s.X + math.abs(r.YVector.Y) * s.Y + math.abs(r.ZVector.Y) * s.Z,
		math.abs(r.XVector.Z) * s.X + math.abs(r.YVector.Z) * s.Y + math.abs(r.ZVector.Z) * s.Z
	) / 2
	return cf.Position - ex, cf.Position + ex
end

local function overlaps(aMin: Vector3, aMax: Vector3, bMin: Vector3, bMax: Vector3): boolean
	return aMin.X < bMax.X and aMax.X > bMin.X and aMin.Y < bMax.Y and aMax.Y > bMin.Y and aMin.Z < bMax.Z and aMax.Z > bMin.Z
end

export type PipeStyle = { colors: { Color3 }, chance: number?, materials: { Enum.Material }?, variant: string? }

function MapDress.Pipes(model: Instance, seed: number, style: PipeStyle, folderName: string?)
	local walls = model:FindFirstChild(folderName or "Walls")
	if not walls then
		return 0
	end
	local rng = Random.new(seed)
	local out = folderIn(model, "Pipes")
	-- obstacles: everything visible except trim/dirt/the walls the pipes hang on
	local skip = { [walls] = true }
	for _, name in { "WallTrim", "EdgeDirt", "Grime", "Pipes", "Atmosphere", "Puddles" } do
		local f = model:FindFirstChild(name)
		if f then
			skip[f] = true
		end
	end
	local boxes = {}
	local function collect(parent: Instance)
		for _, child in parent:GetChildren() do
			if not skip[child] then
				if child:IsA("BasePart") and child.Transparency < 0.95 then
					local lo, hi = aabb(child)
					table.insert(boxes, { lo, hi })
				end
				collect(child)
			end
		end
	end
	collect(model)
	-- other walls block too (corners, crossing walls)
	local wallBoxes = {}
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") then
			local lo, hi = aabb(wall)
			table.insert(wallBoxes, { lo, hi, wall })
		end
	end
	local materials = style.materials or { Enum.Material.Concrete }
	local count = 0
	for _, wall in walls:GetChildren() do
		if wall:IsA("BasePart") and wall.Name == "Wall" and table.find(materials, wall.Material) and wall.Size.Y >= 10 and wall.Size.Y <= 18 and rng:NextNumber() < (style.chance or 0.3) then
			local size = wall.Size
			local alongX = size.X >= size.Z
			local length = if alongX then size.X else size.Z
			local thickness = if alongX then size.Z else size.X
			if length >= 10 then
				local center = wall.CFrame.Position
				local side = if rng:NextNumber() < 0.5 then -1 else 1
				local normal = if alongX then Vector3.new(0, 0, side) else Vector3.new(side, 0, 0)
				local axis = if alongX then Vector3.xAxis else Vector3.zAxis
				local runs = if rng:NextNumber() < 0.45 then 2 else 1
				local color = style.colors[rng:NextInteger(1, #style.colors)]
				for run = 1, runs do
					local radius = if run == 1 then 0.36 else 0.22
					local y = center.Y + size.Y / 2 - 1.5 - (run - 1) * 1.1
					local off = thickness / 2 + 0.45 + radius
					local base = Vector3.new(center.X, y, center.Z) + normal * off
					-- free 1-stud slots along the wall
					local free = {}
					local n = math.floor(length)
					for i = 0, n - 1 do
						local t = -length / 2 + i + 0.5
						local p = base + axis * t
						local lo = p - Vector3.new(0.5, radius + 0.15, 0.5)
						local hi = p + Vector3.new(0.5, radius + 0.15, 0.5)
						-- the whole depth from the wall face to the pipe must be clear (brackets)
						local wallSide = p - normal * (off - thickness / 2 - 0.02)
						lo = Vector3.new(math.min(lo.X, wallSide.X), lo.Y, math.min(lo.Z, wallSide.Z))
						hi = Vector3.new(math.max(hi.X, wallSide.X), hi.Y, math.max(hi.Z, wallSide.Z))
						local ok = true
						for _, b in boxes do
							if overlaps(lo, hi, b[1], b[2]) then
								ok = false
								break
							end
						end
						if ok then
							for _, b in wallBoxes do
								if b[3] ~= wall and overlaps(lo, hi, b[1], b[2]) then
									ok = false
									break
								end
							end
						end
						free[i] = ok
					end
					local i = 0
					while i < n do
						if free[i] then
							local j = i
							while j + 1 < n and free[j + 1] do
								j += 1
							end
							local spanLength = j - i + 1 - 0.6
							if spanLength >= 6 then
								local mid = base + axis * (-length / 2 + (i + j + 1) / 2)
								local pipe = part(out, "Pipe", Vector3.new(spanLength, radius * 2, radius * 2), CFrame.lookAt(mid, mid + axis) * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.Metal)
								pipe.Shape = Enum.PartType.Cylinder
								pipe.CastShadow = true
								if style.variant then
									pipe.MaterialVariant = style.variant
								end
								-- elbows into the wall at both ends + flanges
								for _, sign in { -1, 1 } do
									local endPoint = mid + axis * sign * (spanLength / 2 - radius)
									local depth = off - thickness / 2 + 0.1
									local into = endPoint - normal * (depth / 2)
									local elbow = part(out, "PipeElbow", Vector3.new(depth, radius * 2, radius * 2), CFrame.lookAt(into, into + normal) * CFrame.Angles(0, math.rad(90), 0), color, Enum.Material.Metal)
									elbow.Shape = Enum.PartType.Cylinder
									elbow.CastShadow = true
									local flangeAt = endPoint - normal * (depth - 0.12)
									local flange = part(out, "PipeFlange", Vector3.new(0.14, radius * 2 + 0.3, radius * 2 + 0.3), CFrame.lookAt(flangeAt, flangeAt + normal) * CFrame.Angles(0, math.rad(90), 0), color:Lerp(Color3.new(0, 0, 0), 0.35), Enum.Material.Metal)
									flange.Shape = Enum.PartType.Cylinder
								end
								-- brackets every ~5 studs
								local brackets = math.max(2, math.floor(spanLength / 5))
								for k = 1, brackets - 1 do
									local at = mid + axis * (-spanLength / 2 + spanLength * k / brackets)
									local depth = off - thickness / 2
									local bracketAt = at - normal * (depth / 2)
									local bracketSize = if alongX then Vector3.new(0.22, radius * 2 + 0.25, depth) else Vector3.new(depth, radius * 2 + 0.25, 0.22)
									local bracket = part(out, "PipeBracket", bracketSize, CFrame.new(bracketAt), Color3.fromRGB(48, 48, 46), Enum.Material.Metal)
									bracket.CastShadow = true
								end
								count += 1
							end
							i = j + 1
						else
							i += 1
						end
					end
				end
			end
		end
	end
	return count
end

---------------------------------------------------------------------------
-- Mirror: framed glass tagged FZ_Mirror; MirrorController (client) renders the real
-- reflection. Fallback without it: dark glass with a faint reflectance.
---------------------------------------------------------------------------
export type MirrorStyle = { frame: Color3?, frameMaterial: Enum.Material?, scare: boolean?, basin: boolean?, depth: number? }

-- `face`: the point on the wall surface behind the mirror's centre; `normal`: into the room.
-- The frame is a shallow cabinet (default 0.4 deep, clears dado rails and skirting).
function MapDress.Mirror(model: Instance, face: Vector3, normal: Vector3, width: number, height: number, style: MirrorStyle?)
	local s = style or {}
	local out = folderIn(model, "Mirrors")
	local depth = s.depth or 0.4
	local frameAt = face + normal * (depth / 2)
	local frame = part(out, "MirrorFrame", Vector3.new(width + 0.36, height + 0.36, depth), CFrame.lookAt(frameAt, frameAt + normal), s.frame or Color3.fromRGB(60, 58, 54), s.frameMaterial or Enum.Material.Metal)
	frame.CastShadow = true
	local glassAt = face + normal * (depth + 0.02)
	local glass = part(out, "Mirror", Vector3.new(width, height, 0.04), CFrame.lookAt(glassAt, glassAt + normal), Color3.fromRGB(46, 50, 52), Enum.Material.Glass)
	glass.Reflectance = 0.12
	glass:SetAttribute("Scare", s.scare == true)
	CollectionService:AddTag(glass, "FZ_Mirror")
	local center = face
	if s.basin then
		local basinAt = Vector3.new(face.X, face.Y - height / 2 - 0.9, face.Z) + normal * 0.8
		local basin = part(out, "Washbasin", Vector3.new(2.6, 0.7, 1.6), CFrame.lookAt(basinAt, basinAt + normal), Color3.fromRGB(214, 212, 204), Enum.Material.SmoothPlastic)
		basin.CanCollide = true
		basin.CastShadow = true
		local bowlAt = basinAt + Vector3.new(0, 0.33, 0)
		local bowl = part(out, "BasinBowl", Vector3.new(2.0, 0.06, 1.1), CFrame.lookAt(bowlAt, bowlAt + normal), Color3.fromRGB(140, 140, 134), Enum.Material.SmoothPlastic)
		bowl.Reflectance = 0.05
		local tapAt = basinAt + Vector3.new(0, 0.6, 0) - normal * 0.55
		local tap = part(out, "Tap", Vector3.new(0.18, 0.5, 0.18), CFrame.new(tapAt), Color3.fromRGB(150, 150, 148), Enum.Material.Metal)
		tap.CastShadow = true
		local spoutAt = tapAt + Vector3.new(0, 0.2, 0) + normal * 0.2
		part(out, "Spout", Vector3.new(0.12, 0.12, 0.45), CFrame.lookAt(spoutAt, spoutAt + normal), Color3.fromRGB(150, 150, 148), Enum.Material.Metal)
		-- the pipe under it, into the wall
		local drainAt = Vector3.new(face.X, basinAt.Y - 0.9, face.Z) + normal * 0.5
		local drain = part(out, "Drain", Vector3.new(1.2, 0.25, 0.25), CFrame.new(drainAt), Color3.fromRGB(120, 120, 116), Enum.Material.Metal)
		drain.Shape = Enum.PartType.Cylinder
		drain.CFrame = CFrame.new(drainAt) * CFrame.Angles(0, 0, math.rad(90))
	end
	-- no grime decal on (or in front of) the glass
	local grime = model:FindFirstChild("Grime")
	if grime then
		for _, holder in grime:GetChildren() do
			if holder:IsA("BasePart") then
				local offset = holder.CFrame.Position - center
				local inPlane = offset - normal * offset:Dot(normal)
				if math.abs(offset:Dot(normal)) < 0.6 and math.abs(inPlane.Y) < (height + holder.Size.Y) / 2 and (inPlane - Vector3.new(0, inPlane.Y, 0)).Magnitude < (width + holder.Size.X) / 2 then
					holder:Destroy()
				end
			end
		end
	end
	return glass
end

---------------------------------------------------------------------------
-- Terrain + lighting quality (runtime only: terrain cannot be baked)
---------------------------------------------------------------------------
function MapDress.TerrainLook(colors: { [string]: Color3 }?)
	local terrain = workspace.Terrain
	pcall(function()
		(terrain :: any).Decoration = true -- animated grass blades on Grass
	end)
	local palette = colors or {
		Grass = Color3.fromRGB(64, 78, 52),
		LeafyGrass = Color3.fromRGB(58, 70, 46),
		Ground = Color3.fromRGB(78, 68, 56),
		Mud = Color3.fromRGB(58, 50, 42),
		Rock = Color3.fromRGB(96, 94, 90),
	}
	for name, color in palette do
		pcall(function()
			terrain:SetMaterialColor((Enum.Material :: any)[name], color)
		end)
	end
end

function MapDress.LightingQuality()
	pcall(function()
		(Lighting :: any).LightingStyle = Enum.LightingStyle.Realistic
	end)
	pcall(function()
		(Lighting :: any).PrioritizeLightingQuality = true
	end)
end

return MapDress
