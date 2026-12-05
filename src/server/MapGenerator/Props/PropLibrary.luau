--[[
	LOCKDOWN :: PropLibrary
	Registry + placement of static props (furniture, technical equipment, environment objects).

	A prop definition:
	  defs[name] = {
	    size     = Vector3 (footprint X, height, depth Z) used for collision-free placement,
	    wall     = true if it stands with its back (+Z) against a wall,
	    interact = InteractableType (adds tag "Interactable" + InteractableId),
	    carry    = { class = "Light"|"Medium"|"Heavy"|"TwoPerson", weight = kg } (tag CarryableObject),
	    build    = function(pb, env) ... end,
	  }
	Prop space: origin = floor centre of the footprint, front faces -Z, back at +Z.
	`env` gives build functions access to theme (env.th), rng, and helpers to register markers
	(env.marker), loot surfaces (env.surface) and light sources (env.light).

	Only primitive parts are used – no external meshes, textures or scripts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Tags = require(Shared.Tags)

local Builder = require(script.Parent.Parent.Geometry.Builder)
local Markers = require(script.Parent.Parent.Markers)

local PropLibrary = {}
PropLibrary.defs = {}

local A = Tags.Attr

function PropLibrary.register(defs)
	for name, def in pairs(defs) do
		assert(PropLibrary.defs[name] == nil, "duplicate prop " .. name)
		def.name = name
		PropLibrary.defs[name] = def
	end
end

function PropLibrary.get(name: string)
	return PropLibrary.defs[name]
end

--[[
	Places prop `name` at `cf` (in room.lb space). Returns the Model (or nil if unknown).
	opts: variant, label, attrs (extra attributes), noMarkers
]]
function PropLibrary.place(ctx, room, name: string, cf: CFrame, opts)
	local def = PropLibrary.defs[name]
	if def == nil then
		warn("[LOCKDOWN] unknown prop " .. tostring(name))
		return nil
	end
	opts = opts or {}
	local pb = room.lb:sub(name, cf)
	local model = pb.model
	local env = {
		ctx = ctx, room = room, th = ctx.theme, rng = room.rng, opts = opts, pb = pb,
		lightTheme = ctx.lightTheme, levelId = ctx.levelId,
	}
	function env.marker(markerType: string, localCf: CFrame, attrs)
		if opts.noMarkers then
			return nil
		end
		local a = attrs or {}
		a.PropType = name
		return Markers.add(ctx, room, markerType, pb.frame * localCf, a)
	end
	function env.surface(localPos: Vector3)
		table.insert(room.surfaces, pb.frame * CFrame.new(localPos))
	end
	-- dim practical light (lamps, screens). Counts as a Normal light, priority 1.
	function env.light(part: BasePart, brightness: number, range: number, color: Color3?)
		local lt = ctx.lightTheme
		local broken = room.rng:chance((ctx.theme.style.brokenLights or 0) * 0.6)
		local l = Builder.light(part, "point", {
			color = color or lt.color, brightness = brightness, range = range, enabled = not broken,
		})
		if broken then
			part.Material = Enum.Material.SmoothPlastic
		end
		local attrs = {
			[A.PowerCircuitGroup] = room.circuit or "UNASSIGNED", [A.LightGroup] = "Normal",
			[A.BaseBrightness] = brightness, [A.BaseEnabled] = not broken, [A.Broken] = broken,
			[A.FlickerCandidate] = false, [A.RoomId] = room.roomId, [A.SectorId] = room.sectorId, Priority = 1,
		}
		for k, v in pairs(attrs) do
			l:SetAttribute(k, v)
		end
		Markers.tag(l, Tags.LightNormal)
		local n = #ctx.lightRecords + 1
		ctx.lightRecords[n] = { model = model, light = l, group = "Normal", priority = 1, room = room, order = (n * 7919) % 10007 }
		return l
	end
	def.build(pb, env)
	model:SetAttribute("PropType", name)
	model:SetAttribute(A.RoomId, room.roomId)
	if opts.variant then
		model:SetAttribute("Variant", opts.variant)
	end
	if def.interact then
		ctx.interactableCounter += 1
		model:SetAttribute(A.InteractableType, def.interact)
		model:SetAttribute(A.InteractableId, ctx.interactableCounter)
		Markers.tag(model, Tags.Interactable)
		ctx.stats.interactables[def.interact] = (ctx.stats.interactables[def.interact] or 0) + 1
	end
	if def.carry then
		model:SetAttribute(A.CarryClass, def.carry.class)
		model:SetAttribute(A.Weight, def.carry.weight)
		Markers.tag(model, Tags.CarryableObject)
	end
	if def.tag then
		Markers.tag(model, def.tag)
	end
	if opts.attrs then
		for k, v in pairs(opts.attrs) do
			model:SetAttribute(k, v)
		end
	end
	ctx.stats.props += 1
	return model
end

-- load definition sets
PropLibrary.register(require(script.Parent.Furniture))
PropLibrary.register(require(script.Parent.Facility))
PropLibrary.register(require(script.Parent.Technical))

return PropLibrary
