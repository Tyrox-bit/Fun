--[[
	LOCKDOWN :: LightFixtures
	Physical light fixtures with a real light source. Two separate groups:

	  * Normal lights    tag LightNormal,    attribute LightGroup = "Normal"
	  * Emergency lights tag LightEmergency, attribute LightGroup = "Emergency"

	Every Light instance AND its fixture model carry: PowerCircuitGroup, LightGroup,
	BaseBrightness, BaseEnabled, Broken, FlickerCandidate, RoomId, SectorId, Priority.
	The neon emitter part of a fixture is named "Emitter" so a later power system can switch
	material + light together. Nothing here animates lights (no lockdown timer in phase 1).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Tags = require(Shared.Tags)

local Builder = require(script.Parent.Builder)
local Markers = require(script.Parent.Parent.Markers)

local LightFixtures = {}

local A = Tags.Attr

local function tagLight(ctx, room, model: Model, light: Light?, group: string, opts)
	local attrs = {
		[A.PowerCircuitGroup] = opts.circuit or room.circuit or "UNASSIGNED",
		[A.LightGroup] = group,
		[A.BaseBrightness] = opts.brightness,
		[A.BaseEnabled] = opts.enabled,
		[A.Broken] = opts.broken == true,
		[A.FlickerCandidate] = opts.flicker == true,
		[A.RoomId] = room.roomId,
		[A.SectorId] = room.sectorId,
		Priority = opts.priority or 2,
	}
	for k, v in pairs(attrs) do
		model:SetAttribute(k, v)
		if light then
			light:SetAttribute(k, v)
		end
	end
	Markers.tag(model, Tags.LightFixture)
	if light then
		Markers.tag(light, if group == "Emergency" then Tags.LightEmergency else Tags.LightNormal)
	end
	local n = #ctx.lightRecords + 1
	ctx.lightRecords[n] = {
		model = model, light = light, group = group, priority = opts.priority or 2, room = room,
		order = (n * 7919) % 10007,
	}
end

--[[
	Ceiling fixture. `b` is a Builder, `cf` the position of the ceiling surface (fixture hangs
	below it) in b's frame. opts: kind, priority, rangeMul, brightnessMul, shadows, forceOn
]]
function LightFixtures.ceiling(ctx, room, b, cf: CFrame, opts)
	opts = opts or {}
	local th = ctx.theme
	local lt = ctx.lightTheme
	local rng = room.rng
	local kind = opts.kind or th.fixture
	local st = th.style
	local broken = (not opts.forceOn) and rng:chance(st.brokenLights or 0)
	local flicker = (not broken) and rng:chance(st.flicker or 0)
	local fb = b:sub("LightFixture", cf)
	local emitter
	local color = opts.color or lt.color
	if kind == "panel" then
		fb:box(Vector3.new(4.4, 0.3, 2.4), CFrame.new(0, -0.1, 0), th.ceilingGrid, { collide = false, shadow = false })
		emitter = fb:glow(Vector3.new(4, 0.1, 2), CFrame.new(0, -0.3, 0), color, { off = broken, name = "Emitter" })
	elseif kind == "tube" then
		fb:box(Vector3.new(0.1, 1.2, 0.1), CFrame.new(-2, -0.6, 0), th.metalDark, { collide = false, shadow = false })
		fb:box(Vector3.new(0.1, 1.2, 0.1), CFrame.new(2, -0.6, 0), th.metalDark, { collide = false, shadow = false })
		fb:box(Vector3.new(5.2, 0.35, 1.1), CFrame.new(0, -1.3, 0), th.metal, { collide = false, shadow = false })
		emitter = fb:cyl(4.8, 0.3, CFrame.new(0, -1.6, 0), color, { collide = false, shadow = false })
		emitter.Material = if broken then Enum.Material.SmoothPlastic else Enum.Material.Neon
		emitter.Name = "Emitter"
	elseif kind == "caged" then
		fb:cyl(0.4, 1.2, CFrame.new(0, -0.2, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, { collide = false, shadow = false })
		emitter = fb:ball(0.9, CFrame.new(0, -0.9, 0), color, { collide = false, shadow = false, name = "Emitter" })
		emitter.Material = if broken then Enum.Material.Glass else Enum.Material.Neon
		for i = 0, 3 do
			local ang = i * math.pi / 2
			fb:box(Vector3.new(0.08, 1.1, 0.08), CFrame.new(math.cos(ang) * 0.6, -0.9, math.sin(ang) * 0.6), th.metalDark,
				{ collide = false, shadow = false })
		end
		fb:cyl(0.08, 1.3, CFrame.new(0, -1.45, 0) * CFrame.Angles(0, 0, math.pi / 2), th.metalDark, { collide = false, shadow = false })
	elseif kind == "chandelier" then
		fb:box(Vector3.new(0.15, 2.2, 0.15), CFrame.new(0, -1.1, 0), th.plaqueColor, { collide = false, shadow = false })
		fb:ball(1.1, CFrame.new(0, -2.4, 0), th.plaqueColor, { collide = false, shadow = false })
		for i = 0, 5 do
			local ang = i * math.pi / 3
			local px, pz = math.cos(ang) * 1.8, math.sin(ang) * 1.8
			fb:box(Vector3.new(1.8, 0.12, 0.12), CFrame.new(px / 2, -2.4, pz / 2) * CFrame.Angles(0, -ang, 0), th.plaqueColor,
				{ collide = false, shadow = false })
			fb:glow(Vector3.new(0.25, 0.6, 0.25), CFrame.new(px, -2.05, pz), color, { off = broken })
		end
		emitter = fb:ball(0.6, CFrame.new(0, -2.95, 0), color, { collide = false, shadow = false, name = "Emitter" })
		emitter.Material = if broken then Enum.Material.Glass else Enum.Material.Neon
	else -- "pendant" (sconce-style levels use pendants on ceilings)
		fb:box(Vector3.new(0.1, 1.6, 0.1), CFrame.new(0, -0.8, 0), th.metalDark, { collide = false, shadow = false })
		fb:cyl(1, 1.8, CFrame.new(0, -1.9, 0) * CFrame.Angles(0, 0, math.pi / 2), th.fabric, { collide = false, shadow = false })
		emitter = fb:ball(0.7, CFrame.new(0, -2.3, 0), color, { collide = false, shadow = false, name = "Emitter" })
		emitter.Material = if broken then Enum.Material.Glass else Enum.Material.Neon
	end
	local brightness = lt.brightness * (opts.brightnessMul or 1)
	local light = Builder.light(emitter, "point", {
		color = color, brightness = brightness, range = lt.range * (opts.rangeMul or 1),
		shadows = opts.shadows == true and ctx.shadowBudget > 0, enabled = not broken,
	})
	if light.Shadows then
		ctx.shadowBudget -= 1
	end
	tagLight(ctx, room, fb.model, light, "Normal", {
		brightness = brightness, enabled = not broken, broken = broken, flicker = flicker, priority = opts.priority,
	})
	return fb.model
end

--[[
	Wall sconce (Illusion corridors/rooms, Arrival lamps). cf = point on the wall surface,
	LookVector pointing away from the wall into the room.
]]
function LightFixtures.sconce(ctx, room, b, cf: CFrame, opts)
	opts = opts or {}
	local th = ctx.theme
	local lt = ctx.lightTheme
	local rng = room.rng
	local broken = rng:chance(th.style.brokenLights or 0)
	local flicker = (not broken) and rng:chance(th.style.flicker or 0)
	local fb = b:sub("LightFixture", cf)
	fb:box(Vector3.new(0.9, 1.4, 0.2), CFrame.new(0, 0, -0.1), th.plaqueColor, { collide = false, shadow = false })
	fb:box(Vector3.new(0.15, 0.15, 0.9), CFrame.new(0, -0.2, -0.55), th.plaqueColor, { collide = false, shadow = false })
	local emitter = fb:cyl(0.9, 0.8, CFrame.new(0, 0.35, -0.95) * CFrame.Angles(0, 0, math.pi / 2), opts.color or lt.color,
		{ collide = false, shadow = false, name = "Emitter" })
	emitter.Material = if broken then Enum.Material.Glass else Enum.Material.Neon
	emitter.Transparency = 0.15
	local brightness = lt.brightness * 0.7 * (opts.brightnessMul or 1)
	local light = Builder.light(emitter, "point", {
		color = opts.color or lt.color, brightness = brightness, range = lt.range * 0.65, enabled = not broken,
	})
	tagLight(ctx, room, fb.model, light, "Normal", {
		brightness = brightness, enabled = not broken, broken = broken, flicker = flicker, priority = opts.priority or 1,
	})
	return fb.model
end

--[[
	Emergency lamp (red, caged, wall mounted). Separate group, own circuit "<sector>/EMERGENCY".
	Enabled by default only on levels whose theme says emergencyOn (Blackout, Depths, Return).
]]
function LightFixtures.emergency(ctx, room, b, cf: CFrame, opts)
	opts = opts or {}
	local th = ctx.theme
	local lt = ctx.lightTheme
	local on = lt.emergencyOn
	local fb = b:sub("EmergencyLight", cf)
	fb:box(Vector3.new(1.4, 1, 0.4), CFrame.new(0, 0, -0.2), th.metalDark, { collide = false, shadow = false })
	local emitter = fb:box(Vector3.new(1, 0.6, 0.6), CFrame.new(0, 0, -0.7), lt.emergency,
		{ collide = false, shadow = false, name = "Emitter" })
	emitter.Material = if on then Enum.Material.Neon else Enum.Material.Glass
	for i = -1, 1 do
		fb:box(Vector3.new(0.08, 0.8, 0.08), CFrame.new(i * 0.4, 0, -1.05), th.metalDark, { collide = false, shadow = false })
	end
	local brightness = 1.4
	local light = Builder.light(emitter, "point", {
		color = lt.emergency, brightness = brightness, range = 14, enabled = on,
	})
	tagLight(ctx, room, fb.model, light, "Emergency", {
		brightness = brightness, enabled = on, broken = false, flicker = false, priority = 2,
		circuit = (room.sectorId or "X") .. "/EMERGENCY",
	})
	return fb.model
end

-- Non-light emissive sign (exit signs etc.) – no light source, no budget cost
function LightFixtures.glowSign(ctx, b, cf: CFrame, size: Vector3, color: Color3, text: string)
	local p = b:glow(size, cf, color, { name = "GlowSign" })
	Builder.text(p, Enum.NormalId.Front, text, {
		color = Color3.new(1, 1, 1), font = Enum.Font.GothamBlack, lightInfluence = 0, brightness = 2,
	})
	return p
end

return LightFixtures
