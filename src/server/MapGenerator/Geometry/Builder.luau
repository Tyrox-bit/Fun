--[[
	LOCKDOWN :: Builder
	Small geometry toolkit. A Builder wraps a target Model and a local frame; every primitive
	is positioned in that local frame, so room code never deals with world rotation.

	All parts are Anchored, CanTouch = false, smooth surfaces. Global counters (parts, lights,
	gui) feed the performance budget check in MapValidator.
]]

local Themes = require(script.Parent.Themes)

local Builder = {}
Builder.__index = Builder

Builder.stats = { parts = 0, lights = 0, shadowLights = 0, guis = 0 }

function Builder.resetStats()
	Builder.stats = { parts = 0, lights = 0, shadowLights = 0, guis = 0 }
end

function Builder.new(parent: Instance, frame: CFrame, name: string?)
	local model
	if parent:IsA("Model") and name == nil then
		model = parent
	else
		model = Instance.new("Model")
		model.Name = name or "Model"
		model.Parent = parent
	end
	return setmetatable({ model = model, frame = frame }, Builder)
end

-- Builder for a child model; `cf` is relative to this builder's frame
function Builder:sub(name: string, cf: CFrame?)
	local m = Instance.new("Model")
	m.Name = name
	m.Parent = self.model
	return setmetatable({ model = m, frame = self.frame * (cf or CFrame.identity) }, Builder)
end

function Builder:world(cf: CFrame): CFrame
	return self.frame * cf
end

local function applySurface(p: BasePart, surf)
	if surf == nil then
		return
	end
	if typeof(surf) == "Color3" then
		p.Color = surf
		p.Material = Enum.Material.SmoothPlastic
		return
	end
	p.Material = Themes.material(surf.mat or "SmoothPlastic")
	p.Color = surf.color or Color3.new(0.6, 0.6, 0.6)
	if surf.refl and surf.refl > 0 then
		p.Reflectance = surf.refl
	end
end

local function finish(self, p: BasePart, cf: CFrame, opts)
	opts = opts or {}
	p.Anchored = true
	p.CanTouch = false
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	if opts.collide == false then
		p.CanCollide = false
		if opts.query ~= true then
			p.CanQuery = false
		end
	end
	if opts.transparency then
		p.Transparency = opts.transparency
	end
	if opts.reflectance then
		p.Reflectance = opts.reflectance
	end
	if opts.shadow ~= nil then
		p.CastShadow = opts.shadow
	else
		-- small detail parts do not need shadows (cheaper)
		p.CastShadow = p.Size.Magnitude > 7
	end
	if opts.name then
		p.Name = opts.name
	end
	p.CFrame = self.frame * cf
	p.Parent = opts.parent or self.model
	Builder.stats.parts += 1
	return p
end

function Builder:box(size: Vector3, cf: CFrame, surf, opts)
	if size.X <= 0.01 or size.Y <= 0.01 or size.Z <= 0.01 then
		return nil
	end
	local p = Instance.new("Part")
	p.Size = size
	applySurface(p, surf)
	return finish(self, p, cf, opts)
end

-- Box spanning two local points (axis aligned in builder space)
function Builder:span(a: Vector3, b: Vector3, surf, opts)
	local mn = Vector3.new(math.min(a.X, b.X), math.min(a.Y, b.Y), math.min(a.Z, b.Z))
	local mx = Vector3.new(math.max(a.X, b.X), math.max(a.Y, b.Y), math.max(a.Z, b.Z))
	return self:box(mx - mn, CFrame.new((mn + mx) / 2), surf, opts)
end

-- Cylinder whose axis runs along the local X axis of `cf`
function Builder:cyl(length: number, diameter: number, cf: CFrame, surf, opts)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Cylinder
	p.Size = Vector3.new(length, diameter, diameter)
	applySurface(p, surf)
	return finish(self, p, cf, opts)
end

-- Vertical cylinder standing on its centre position
function Builder:column(height: number, diameter: number, pos: Vector3, surf, opts)
	return self:cyl(height, diameter, CFrame.new(pos) * CFrame.Angles(0, 0, math.pi / 2), surf, opts)
end

function Builder:ball(diameter: number, cf: CFrame, surf, opts)
	local p = Instance.new("Part")
	p.Shape = Enum.PartType.Ball
	p.Size = Vector3.new(diameter, diameter, diameter)
	applySurface(p, surf)
	return finish(self, p, cf, opts)
end

function Builder:wedge(size: Vector3, cf: CFrame, surf, opts)
	local p = Instance.new("WedgePart")
	p.Size = size
	applySurface(p, surf)
	return finish(self, p, cf, opts)
end

function Builder:truss(height: number, cf: CFrame, surf, opts)
	local p = Instance.new("TrussPart")
	p.Size = Vector3.new(2, math.max(2, math.floor(height / 2) * 2), 2)
	p.Style = Enum.Style.AlternatingSupports
	applySurface(p, surf)
	return finish(self, p, cf, opts)
end

-- Emissive surface (light panel, indicator lamp). Not a light source by itself.
function Builder:glow(size: Vector3, cf: CFrame, color: Color3, opts)
	opts = opts or {}
	if opts.collide == nil then
		opts.collide = false
	end
	opts.shadow = false
	local p = Instance.new("Part")
	p.Size = size
	p.Material = if opts.off then Enum.Material.SmoothPlastic else Enum.Material.Neon
	p.Color = if opts.off then color:Lerp(Color3.new(0.12, 0.12, 0.12), 0.75) else color
	return finish(self, p, cf, opts)
end

-- Invisible collision helper (ramps under visual stairs etc.)
function Builder:collider(size: Vector3, cf: CFrame, kind: string?)
	local p = if kind == "wedge" then Instance.new("WedgePart") else Instance.new("Part")
	p.Size = size
	p.Transparency = 1
	p.Name = "Collision"
	return finish(self, p, cf, { shadow = false })
end

--[[
	Text on a part face. opts: font (Enum.Font), color, size (TextSize px), ppu (pixels per stud),
	align ("left"|"center"|"right"), bg (Color3) , bgTransparency, stroke, wrap
]]
function Builder.text(part: BasePart, face: Enum.NormalId, text: string, opts)
	opts = opts or {}
	local gui = Instance.new("SurfaceGui")
	gui.Face = face
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = opts.ppu or 40
	gui.LightInfluence = opts.lightInfluence or 1
	gui.Brightness = opts.brightness or 1
	gui.MaxDistance = opts.maxDistance or 120
	gui.ClipsDescendants = true
	local label = Instance.new("TextLabel")
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = if opts.bg then (opts.bgTransparency or 0) else 1
	label.BackgroundColor3 = opts.bg or Color3.new(0, 0, 0)
	label.BorderSizePixel = 0
	label.Text = text
	label.Font = opts.font or Enum.Font.Oswald
	label.TextColor3 = opts.color or Color3.new(0.1, 0.1, 0.1)
	label.TextScaled = opts.size == nil
	if opts.size then
		label.TextSize = opts.size
	end
	label.TextWrapped = opts.wrap ~= false
	label.TextTransparency = opts.textTransparency or 0
	if opts.align == "left" then
		label.TextXAlignment = Enum.TextXAlignment.Left
	elseif opts.align == "right" then
		label.TextXAlignment = Enum.TextXAlignment.Right
	end
	if opts.stroke then
		label.TextStrokeTransparency = 0.6
		label.TextStrokeColor3 = opts.stroke
	end
	label.Parent = gui
	gui.Parent = part
	Builder.stats.guis += 1
	return gui, label
end

-- Thin plate carrying text on its front face (front = -Z of cf, i.e. cf.LookVector)
function Builder:plate(size: Vector3, cf: CFrame, surf, text: string, opts)
	local p = self:box(size, cf, surf, { collide = false, shadow = false, name = opts and opts.name or "Plate" })
	if p then
		Builder.text(p, Enum.NormalId.Front, text, opts)
	end
	return p
end

-- Point / surface / spot light helpers (counted for the light budget)
function Builder.light(part: BasePart, kind: string, props)
	local l
	if kind == "surface" then
		l = Instance.new("SurfaceLight")
		l.Face = props.face or Enum.NormalId.Bottom
		l.Angle = props.angle or 120
	elseif kind == "spot" then
		l = Instance.new("SpotLight")
		l.Face = props.face or Enum.NormalId.Bottom
		l.Angle = props.angle or 90
	else
		l = Instance.new("PointLight")
	end
	l.Color = props.color
	l.Brightness = props.brightness
	l.Range = props.range
	l.Shadows = props.shadows == true
	l.Enabled = props.enabled ~= false
	l.Parent = part
	Builder.stats.lights += 1
	if l.Shadows then
		Builder.stats.shadowLights += 1
	end
	return l
end

return Builder
