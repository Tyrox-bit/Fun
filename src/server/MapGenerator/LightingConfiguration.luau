--[[
	LOCKDOWN :: LightingConfiguration
	Global Lighting profile per level + the light budget pass.

	Lighting.Technology cannot be changed by game scripts; the place file is configured for
	"Future" in default.project.json / tools/build_place.py. Everything else is set here.
	Horror atmosphere rises per level through darker ambient, denser atmosphere and colour
	grading – NOT through gameplay difficulty.
]]

local Lighting = game:GetService("Lighting")

local LightingConfiguration = {}

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

LightingConfiguration.profiles = {
	Arrival = {
		ambient = rgb(34, 31, 26), outdoor = rgb(18, 18, 18), exposure = 0, diffuse = 0.25, specular = 0.3,
		atmosphere = { density = 0.3, offset = 0.1, color = rgb(120, 108, 86), decay = rgb(60, 50, 36), glare = 0, haze = 0.6 },
		cc = { brightness = 0, contrast = 0.06, saturation = -0.05, tint = rgb(255, 246, 228) },
		bloom = { intensity = 0.35, size = 18, threshold = 1.6 },
	},
	Maintenance = {
		ambient = rgb(24, 28, 28), outdoor = rgb(14, 15, 15), exposure = -0.1, diffuse = 0.2, specular = 0.35,
		atmosphere = { density = 0.36, offset = 0.05, color = rgb(92, 104, 100), decay = rgb(40, 48, 46), glare = 0, haze = 1 },
		cc = { brightness = -0.01, contrast = 0.1, saturation = -0.12, tint = rgb(236, 250, 244) },
		bloom = { intensity = 0.4, size = 20, threshold = 1.5 },
	},
	Blackout = {
		ambient = rgb(12, 9, 9), outdoor = rgb(6, 5, 5), exposure = -0.25, diffuse = 0.15, specular = 0.4,
		atmosphere = { density = 0.45, offset = 0, color = rgb(70, 40, 32), decay = rgb(30, 14, 10), glare = 0, haze = 1.6 },
		cc = { brightness = -0.02, contrast = 0.16, saturation = -0.1, tint = rgb(255, 226, 210) },
		bloom = { intensity = 0.55, size = 24, threshold = 1.3 },
	},
	Illusion = {
		ambient = rgb(26, 19, 14), outdoor = rgb(12, 10, 8), exposure = -0.1, diffuse = 0.3, specular = 0.45,
		atmosphere = { density = 0.38, offset = 0.05, color = rgb(110, 80, 56), decay = rgb(50, 30, 18), glare = 0.1, haze = 1.2 },
		cc = { brightness = 0, contrast = 0.12, saturation = 0.04, tint = rgb(255, 236, 210) },
		bloom = { intensity = 0.5, size = 22, threshold = 1.35 },
	},
	Depths = {
		ambient = rgb(9, 10, 11), outdoor = rgb(5, 5, 6), exposure = -0.3, diffuse = 0.15, specular = 0.5,
		atmosphere = { density = 0.5, offset = 0, color = rgb(50, 58, 60), decay = rgb(18, 22, 24), glare = 0, haze = 2 },
		cc = { brightness = -0.02, contrast = 0.18, saturation = -0.25, tint = rgb(226, 240, 240) },
		bloom = { intensity = 0.55, size = 24, threshold = 1.25 },
	},
	Return = {
		ambient = rgb(14, 10, 10), outdoor = rgb(6, 5, 5), exposure = -0.3, diffuse = 0.15, specular = 0.4,
		atmosphere = { density = 0.47, offset = 0, color = rgb(76, 50, 44), decay = rgb(30, 14, 12), glare = 0, haze = 1.8 },
		cc = { brightness = -0.03, contrast = 0.2, saturation = -0.22, tint = rgb(255, 222, 214) },
		bloom = { intensity = 0.55, size = 24, threshold = 1.25 },
	},
}

local function ensure(className: string, name: string)
	local inst = Lighting:FindFirstChild(name)
	if inst == nil or not inst:IsA(className) then
		if inst then
			inst:Destroy()
		end
		inst = Instance.new(className)
		inst.Name = name
		inst.Parent = Lighting
	end
	return inst
end

function LightingConfiguration.apply(levelId: string)
	local pf = LightingConfiguration.profiles[levelId]
	assert(pf, "no lighting profile for " .. tostring(levelId))
	Lighting.Ambient = pf.ambient
	Lighting.OutdoorAmbient = pf.outdoor
	Lighting.Brightness = 0
	Lighting.ClockTime = 0
	Lighting.GlobalShadows = true
	Lighting.ExposureCompensation = pf.exposure
	Lighting.EnvironmentDiffuseScale = pf.diffuse
	Lighting.EnvironmentSpecularScale = pf.specular
	Lighting.FogEnd = 100000
	local atm = ensure("Atmosphere", "LockdownAtmosphere")
	atm.Density = pf.atmosphere.density
	atm.Offset = pf.atmosphere.offset
	atm.Color = pf.atmosphere.color
	atm.Decay = pf.atmosphere.decay
	atm.Glare = pf.atmosphere.glare
	atm.Haze = pf.atmosphere.haze
	local cc = ensure("ColorCorrectionEffect", "LockdownColor")
	cc.Brightness = pf.cc.brightness
	cc.Contrast = pf.cc.contrast
	cc.Saturation = pf.cc.saturation
	cc.TintColor = pf.cc.tint
	local bloom = ensure("BloomEffect", "LockdownBloom")
	bloom.Intensity = pf.bloom.intensity
	bloom.Size = pf.bloom.size
	bloom.Threshold = pf.bloom.threshold
	local ok, tech = pcall(function()
		return Lighting.Technology
	end)
	return { technology = if ok then tostring(tech) else "unknown" }
end

--[[
	Keeps the number of enabled dynamic lights within the budget. Lowest priority lights are
	disabled first (corridor fillers before room lights before landmarks). Disabled lights keep
	their fixture and get BudgetCulled = true, BaseEnabled = false.
]]
function LightingConfiguration.enforceBudget(ctx, maxLights: number)
	local enabled = {}
	for _, rec in ipairs(ctx.lightRecords) do
		if rec.light and rec.light.Enabled then
			table.insert(enabled, rec)
		end
	end
	local culled = 0
	if #enabled > maxLights then
		table.sort(enabled, function(a, b)
			if a.priority ~= b.priority then
				return a.priority < b.priority
			end
			return a.order < b.order
		end)
		local over = #enabled - maxLights
		-- `order` is a scrambled creation index, so culling is spread over the map instead of
		-- darkening one contiguous region
		local i = 1
		while culled < over and i <= #enabled do
			local rec = enabled[i]
			rec.light.Enabled = false
			rec.light:SetAttribute("BudgetCulled", true)
			rec.light:SetAttribute("BaseEnabled", false)
			rec.model:SetAttribute("BudgetCulled", true)
			rec.model:SetAttribute("BaseEnabled", false)
			culled += 1
			i += 1
		end
	end
	local active = 0
	for _, rec in ipairs(ctx.lightRecords) do
		if rec.light and rec.light.Enabled then
			active += 1
		end
	end
	return { total = #ctx.lightRecords, active = active, culled = culled }
end

return LightingConfiguration
