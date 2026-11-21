-- MirrorController: real mirror reflections (parts tagged FZ_Mirror, see MapDress.Mirror).
--
-- How: Roblox has no planar reflections, so the room in front of the mirror is cloned into
-- a ViewportFrame on the mirror's surface, REFLECTED across the mirror plane. The viewport
-- camera sits at the player's eye and looks straight into the mirror; the camera's image
-- plane is then parallel to the glass, which makes the mapping from image to mirror exact
-- (the ViewportFrame is sized/offset so that exactly the glass rectangle shows).
--   * static room: cloned once when the mirror becomes active, colours/positions re-synced
--     twice a second (doors, flickering tubes)
--   * characters + the creature: re-reflected every frame
--   * lighting: the SurfaceGui uses LightInfluence, so a dark room gives a dark reflection
--     and your flashlight on the glass brightens it
-- Only the nearest visible mirror renders, never on the "low" graphics profile.
-- Scare (attribute Scare on the mirror): once per mirror and session, sometimes, a figure
-- stands behind you - only in the reflection. Off when scare intensity is "reduced".

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local GraphicsController = require(script.Parent.GraphicsController)

local MirrorController = {}

local player = Players.LocalPlayer
local settings = nil
local audio = nil

local RANGE = 42 -- studs: mirrors further away are not rendered
local CLONE_RADIUS = 46
local MAX_STATIC = 700
local PIXELS_PER_STUD = 90

type Active = {
	mirror: BasePart,
	gui: SurfaceGui,
	viewport: ViewportFrame,
	camera: Camera,
	world: WorldModel,
	static: { { source: BasePart, clone: BasePart } },
	dynamic: { [Model]: { { source: BasePart, clone: BasePart } } },
	figure: Model?,
	lookTime: number,
}

local active: Active? = nil
local scared: { [Instance]: boolean } = {}

---------------------------------------------------------------------------
-- reflection math
---------------------------------------------------------------------------
local function reflectPoint(p: Vector3, origin: Vector3, n: Vector3): Vector3
	return p - 2 * (p - origin):Dot(n) * n
end

local function reflectVector(v: Vector3, n: Vector3): Vector3
	return v - 2 * v:Dot(n) * n
end

-- A reflection flips handedness; negating the reflected X axis turns it back into a
-- rotation. Blocks, wedges and cylinders are symmetric in X, so they look exactly right.
local function reflectCFrame(cf: CFrame, origin: Vector3, n: Vector3): CFrame
	local x = reflectVector(cf.XVector, n)
	local y = reflectVector(cf.YVector, n)
	local z = reflectVector(cf.ZVector, n)
	return CFrame.fromMatrix(reflectPoint(cf.Position, origin, n), -x, y, z)
end

local KEEP = { Decal = true, Texture = true, SpecialMesh = true, SurfaceAppearance = true, Shirt = true, Pants = true, ShirtGraphic = true, BodyColors = true, CharacterMesh = true, Humanoid = true, Accessory = true, Attachment = true, WrapLayer = true }

local function strip(clone: Instance)
	for _, d in clone:GetDescendants() do
		if not KEEP[d.ClassName] and not d:IsA("BasePart") and not d:IsA("Model") and not d:IsA("Folder") then
			d:Destroy()
		end
	end
end

-- Decals on the left/right faces swap when X is negated.
local SWAP = { [Enum.NormalId.Left] = Enum.NormalId.Right, [Enum.NormalId.Right] = Enum.NormalId.Left }
local function fixFaces(clone: Instance)
	for _, d in clone:GetDescendants() do
		if d:IsA("Decal") and SWAP[d.Face] then
			d.Face = SWAP[d.Face]
		end
	end
end

---------------------------------------------------------------------------
-- building the reflected world
---------------------------------------------------------------------------
local function cloneStatic(state: Active)
	local mirror = state.mirror
	local n = mirror.CFrame.LookVector
	local origin = mirror.CFrame.Position + n * (mirror.Size.Z / 2)
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = { mirror }
	for _, p in Players:GetPlayers() do
		if p.Character then
			table.insert(exclude, p.Character)
		end
	end
	for _, rig in CollectionService:GetTagged("FZ_CreatureRig") do
		table.insert(exclude, rig)
	end
	table.insert(exclude, workspace.CurrentCamera)
	params.FilterDescendantsInstances = exclude
	-- the half space in front of the glass
	local box = CFrame.lookAt(origin + n * (CLONE_RADIUS / 2), origin + n * CLONE_RADIUS, mirror.CFrame.UpVector)
	local parts = workspace:GetPartBoundsInBox(box, Vector3.new(CLONE_RADIUS * 2, CLONE_RADIUS * 2, CLONE_RADIUS), params)
	local list = {}
	for _, part in parts do
		if part.Transparency < 0.98 or part:FindFirstChildWhichIsA("Decal") then
			-- only what is really in front of the glass (else the wall itself would block it)
			if (part.Position - origin):Dot(n) > 0.02 and not part:IsA("Terrain") then
				table.insert(list, part)
			end
		end
	end
	table.sort(list, function(a, b)
		return (a.Position - origin).Magnitude < (b.Position - origin).Magnitude
	end)
	for i = 1, math.min(#list, MAX_STATIC) do
		local source = list[i]
		local archivable = source.Archivable
		source.Archivable = true
		local ok, clone = pcall(function()
			return source:Clone()
		end)
		source.Archivable = archivable
		if ok and clone then
			for _, child in clone:GetChildren() do
				if not (child:IsA("Decal") or child:IsA("SpecialMesh") or child:IsA("SurfaceAppearance")) then
					child:Destroy()
				end
			end
			clone.Anchored = true
			clone.CFrame = reflectCFrame(source.CFrame, origin, n)
			fixFaces(clone)
			clone.Parent = state.world
			table.insert(state.static, { source = source, clone = clone })
		end
	end
end

local function trackModel(state: Active, model: Model)
	if state.dynamic[model] then
		return
	end
	local archivable = model.Archivable
	model.Archivable = true
	local ok, clone = pcall(function()
		return model:Clone()
	end)
	model.Archivable = archivable
	if not ok or not clone then
		return
	end
	-- Clone keeps the order, so source and clone descendants line up
	local sources = model:GetDescendants()
	local clones = clone:GetDescendants()
	local pairs_ = {}
	for i, source in sources do
		local c = clones[i]
		if source:IsA("BasePart") and c and c:IsA("BasePart") and c.Name == source.Name then
			c.Anchored = true
			c.CanCollide = false
			table.insert(pairs_, { source = source, clone = c })
		end
	end
	strip(clone)
	fixFaces(clone)
	local humanoid = clone:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.PlatformStand = true
	end
	clone.Parent = state.world
	state.dynamic[model] = pairs_
	model.Destroying:Connect(function()
		if state.dynamic[model] then
			state.dynamic[model] = nil
			clone:Destroy()
		end
	end)
end

-- A tall, thin, dark figure (only ever exists inside the reflection).
local function buildFigure(): Model
	local model = Instance.new("Model")
	model.Name = "Figure"
	local function limb(name: string, size: Vector3, offset: CFrame)
		local p = Instance.new("Part")
		p.Name = name
		p.Anchored = true
		p.Size = size
		p.Color = Color3.fromRGB(10, 10, 12)
		p.Material = Enum.Material.SmoothPlastic
		p.CFrame = offset
		p.Parent = model
		return p
	end
	local root = limb("Root", Vector3.new(1.4, 3.4, 0.7), CFrame.new(0, 4.6, 0))
	limb("Head", Vector3.new(0.9, 1.25, 0.9), CFrame.new(0, 7.0, 0.15) * CFrame.Angles(math.rad(12), 0, math.rad(8)))
	limb("ArmL", Vector3.new(0.38, 4.6, 0.38), CFrame.new(-0.95, 3.9, 0.05) * CFrame.Angles(0, 0, math.rad(4)))
	limb("ArmR", Vector3.new(0.38, 4.6, 0.38), CFrame.new(0.95, 3.9, 0.05) * CFrame.Angles(0, 0, math.rad(-4)))
	limb("LegL", Vector3.new(0.5, 3.0, 0.5), CFrame.new(-0.4, 1.5, 0))
	limb("LegR", Vector3.new(0.5, 3.0, 0.5), CFrame.new(0.4, 1.5, 0))
	model.PrimaryPart = root
	return model
end

---------------------------------------------------------------------------
-- activation
---------------------------------------------------------------------------
local function deactivate()
	local state = active
	if state then
		state.gui:Destroy()
		active = nil
	end
end

local function activate(mirror: BasePart)
	deactivate()
	local gui = Instance.new("SurfaceGui")
	gui.Name = "FZ_MirrorView"
	gui.Face = Enum.NormalId.Front
	gui.Adornee = mirror
	gui.SizingMode = Enum.SurfaceGuiSizingMode.FixedSize
	gui.CanvasSize = Vector2.new(math.floor(mirror.Size.X * PIXELS_PER_STUD), math.floor(mirror.Size.Y * PIXELS_PER_STUD))
	gui.LightInfluence = 1
	gui.Brightness = 1.15
	gui.ClipsDescendants = true
	gui.ResetOnSpawn = false
	local holder = Instance.new("Frame")
	holder.Size = UDim2.fromScale(1, 1)
	holder.BackgroundColor3 = Color3.fromRGB(8, 9, 10)
	holder.BorderSizePixel = 0
	holder.ClipsDescendants = true
	holder.Parent = gui
	local viewport = Instance.new("ViewportFrame")
	viewport.BackgroundTransparency = 1
	viewport.BorderSizePixel = 0
	viewport.Ambient = Color3.fromRGB(170, 170, 176)
	viewport.LightColor = Color3.fromRGB(150, 148, 140)
	viewport.LightDirection = Vector3.new(-0.3, -1, -0.2)
	viewport.Parent = holder
	-- silvering: a faint tint, darker towards the edges of old glass
	local tint = Instance.new("Frame")
	tint.Size = UDim2.fromScale(1, 1)
	tint.BackgroundColor3 = Color3.fromRGB(30, 34, 32)
	tint.BackgroundTransparency = 0.82
	tint.BorderSizePixel = 0
	tint.ZIndex = 2
	tint.Parent = holder
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.fromRGB(12, 12, 10)
	stroke.Thickness = 10
	stroke.Transparency = 0.45
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = tint
	local camera = Instance.new("Camera")
	camera.Parent = viewport
	viewport.CurrentCamera = camera
	local world = Instance.new("WorldModel")
	world.Parent = viewport
	gui.Parent = player:WaitForChild("PlayerGui")
	local state: Active = { mirror = mirror, gui = gui, viewport = viewport, camera = camera, world = world, static = {}, dynamic = {}, figure = nil, lookTime = 0 }
	active = state
	cloneStatic(state)
end

local function trackAll(state: Active)
	local origin = state.mirror.Position
	for _, p in Players:GetPlayers() do
		local character = p.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if character and root and (root :: BasePart).Position.Y > -500 and ((root :: BasePart).Position - origin).Magnitude < CLONE_RADIUS then
			trackModel(state, character)
		end
	end
	for _, rig in CollectionService:GetTagged("FZ_CreatureRig") do
		if rig:IsA("Model") then
			local pivot = rig:GetPivot().Position
			if (pivot - origin).Magnitude < CLONE_RADIUS then
				trackModel(state, rig)
			end
		end
	end
end

local function syncStatic(state: Active)
	local mirror = state.mirror
	local n = mirror.CFrame.LookVector
	local origin = mirror.CFrame.Position + n * (mirror.Size.Z / 2)
	for _, entry in state.static do
		local source, clone = entry.source, entry.clone
		if source.Parent then
			clone.CFrame = reflectCFrame(source.CFrame, origin, n)
			clone.Color = source.Color
			clone.Transparency = source.Transparency
		else
			clone.Transparency = 1
		end
	end
end

local function scareAllowed(): boolean
	return settings ~= nil and settings.Get("scareIntensity") ~= "reduced"
end

-- per frame: reflected characters, the camera and the viewport placement
local function render(state: Active, dt: number)
	local mirror = state.mirror
	local cam = workspace.CurrentCamera
	local n = mirror.CFrame.LookVector
	local up = mirror.CFrame.UpVector
	local origin = mirror.CFrame.Position + n * (mirror.Size.Z / 2)
	local eye = cam.CFrame.Position
	local d = (eye - origin):Dot(n)
	if d < 0.25 then
		state.viewport.Visible = false
		return
	end
	state.viewport.Visible = true
	for model, list in state.dynamic do
		for _, entry in list do
			local source = entry.source
			if source.Parent then
				entry.clone.CFrame = reflectCFrame(source.CFrame, origin, n)
				-- first person hides your own body locally; the mirror still shows it
				entry.clone.Transparency = source.Transparency
			end
		end
		if not model.Parent then
			state.dynamic[model] = nil
		end
	end
	-- camera at the eye, image plane parallel to the glass
	local look = CFrame.lookAt(eye, eye - n, up)
	local right = look.RightVector
	local dx = (origin - eye):Dot(right)
	local dy = (origin - eye):Dot(up)
	local sw, sh = mirror.Size.X, mirror.Size.Y
	local halfW = math.abs(dx) + sw / 2
	local halfH = math.min(math.abs(dy) + sh / 2, d * math.tan(math.rad(59)))
	local fov = math.deg(2 * math.atan(halfH / d))
	state.camera.FieldOfView = math.clamp(fov, 1, 118)
	state.camera.CFrame = look
	local gw, gh = state.gui.CanvasSize.X, state.gui.CanvasSize.Y
	local vw = gw * 2 * halfW / sw
	local vh = gh * 2 * halfH / sh
	state.viewport.Size = UDim2.fromOffset(vw, vh)
	state.viewport.Position = UDim2.fromOffset(-(dx - sw / 2 + halfW) * gw / sw, -(halfH - dy - sh / 2) * gh / sh)

	-- the scare: you look at yourself for a moment ... and someone stands behind you
	if mirror:GetAttribute("Scare") and not scared[mirror] and scareAllowed() and d < 12 then
		local facing = cam.CFrame.LookVector:Dot(-n)
		state.lookTime = if facing > 0.8 then state.lookTime + dt else 0
		if state.lookTime > 1.6 then
			scared[mirror] = true
			if math.random() < 0.4 then
				local behind = eye - Vector3.new(cam.CFrame.LookVector.X, 0, cam.CFrame.LookVector.Z).Unit * 3.2
				local character = player.Character
				local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
				local floorY = if root then root.Position.Y - 3 else eye.Y - 4.6
				local figure = buildFigure()
				local stand = CFrame.lookAt(Vector3.new(behind.X, floorY, behind.Z), Vector3.new(eye.X, floorY, eye.Z))
				for _, p in figure:GetChildren() do
					if p:IsA("BasePart") then
						p.CFrame = reflectCFrame(stand * p.CFrame, origin, n)
					end
				end
				figure.Parent = state.world
				state.figure = figure
				if audio then
					pcall(audio.Play, "creature_breath_deep_1", nil, 0.5)
				end
				task.delay(0.55, function()
					figure:Destroy()
				end)
			end
		end
	end
end

local function pick(): BasePart?
	if GraphicsController.GetProfileName() == "low" then
		return nil
	end
	local cam = workspace.CurrentCamera
	if not cam then
		return nil
	end
	local eye = cam.CFrame.Position
	local best, bestDistance = nil, RANGE
	for _, mirror in CollectionService:GetTagged("FZ_Mirror") do
		if mirror:IsA("BasePart") and mirror:IsDescendantOf(workspace) then
			local offset = eye - mirror.Position
			local distance = offset.Magnitude
			if distance < bestDistance and offset:Dot(mirror.CFrame.LookVector) > 0.25 then
				local _, onScreen = cam:WorldToViewportPoint(mirror.Position)
				if onScreen or distance < 6 then
					best, bestDistance = mirror, distance
				end
			end
		end
	end
	return best
end

function MirrorController.Init(settingsController, audioController)
	settings = settingsController
	audio = audioController
	task.spawn(function()
		local step = 0
		while true do
			task.wait(0.25)
			step += 1
			local ok, target = pcall(pick)
			if ok then
				if target == nil then
					deactivate()
				elseif not active or active.mirror ~= target then
					pcall(activate, target)
				end
			end
			local state = active
			if state then
				pcall(trackAll, state)
				if step % 2 == 0 then
					pcall(syncStatic, state)
				end
			end
		end
	end)
	RunService.RenderStepped:Connect(function(dt)
		local state = active
		if state then
			if not state.mirror:IsDescendantOf(workspace) then
				deactivate()
				return
			end
			local ok = pcall(render, state, dt)
			if not ok then
				deactivate()
			end
		end
	end)
end

return MirrorController
