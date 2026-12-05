--[[
	LOCKDOWN :: Themes
	Material + colour palettes and architectural style flags per level. This is where the
	six levels get their own identity beyond layout parameters (see the level design boards).

	Materials are referenced by Enum.Material name and resolved defensively: if an engine
	version lacks a material (e.g. "Plaster", "Carpet", "CeramicTiles", "Leather" were added
	in 2023) the fallback is used, so the generator never errors on a material lookup.

	No external texture asset ids are referenced on purpose (none were provided/verified).
	`textureIds` can be filled in later with uploaded, owned assets (see docs/LIMITATIONS.md).
]]

local Themes = {}

local FALLBACK = {
	Plaster = "SmoothPlastic",
	Carpet = "Fabric",
	CeramicTiles = "Marble",
	Leather = "Fabric",
	Rubber = "SmoothPlastic",
	Cardboard = "Wood",
}

local cache = {}
function Themes.material(name: string): Enum.Material
	local hit = cache[name]
	if hit then
		return hit
	end
	local ok, mat = pcall(function()
		return (Enum.Material :: any)[name]
	end)
	if not ok or mat == nil then
		local fb = FALLBACK[name] or "SmoothPlastic"
		mat = Enum.Material[fb]
	end
	cache[name] = mat
	return mat
end

local function rgb(r, g, b)
	return Color3.fromRGB(r, g, b)
end

-- A surface = { mat, color, refl? }
local function S(mat: string, color: Color3, refl: number?)
	return { mat = mat, color = color, refl = refl or 0 }
end

Themes.levels = {}

----------------------------------------------------------------------------------------- Arrival
Themes.levels.Arrival = {
	id = "Arrival",
	floor = S("Carpet", rgb(122, 104, 72)),
	floorAlt = S("Carpet", rgb(104, 88, 60)),
	floorHard = S("CeramicTiles", rgb(178, 168, 140), 0.03),
	wallUpper = S("Plaster", rgb(205, 186, 126)),
	wallLower = S("Plaster", rgb(170, 150, 100)),
	wallAlt = S("Plaster", rgb(196, 182, 140)),
	baseboard = S("Wood", rgb(92, 68, 44)),
	trim = S("Wood", rgb(120, 92, 60)),
	ceiling = S("Plaster", rgb(214, 208, 186)),
	ceilingGrid = S("SmoothPlastic", rgb(186, 180, 160)),
	door = S("Wood", rgb(118, 86, 54)),
	doorFrame = S("Wood", rgb(96, 70, 44)),
	metal = S("Metal", rgb(150, 146, 136)),
	metalDark = S("Metal", rgb(80, 78, 74)),
	wood = S("Wood", rgb(126, 92, 58)),
	woodDark = S("Wood", rgb(84, 60, 38)),
	fabric = S("Fabric", rgb(132, 92, 60)),
	leather = S("Leather", rgb(110, 70, 44)),
	plastic = S("SmoothPlastic", rgb(190, 184, 168)),
	paper = S("SmoothPlastic", rgb(226, 220, 196)),
	accent = S("SmoothPlastic", rgb(150, 40, 36)),
	glass = S("Glass", rgb(190, 205, 210), 0.1),
	signPaint = rgb(70, 58, 40),
	signText = rgb(60, 48, 30),
	plaqueColor = S("Metal", rgb(176, 146, 80)),
	pipe = S("Metal", rgb(160, 156, 146)),
	hazard = rgb(200, 170, 60),
	style = {
		wainscot = true, wainscotHeight = 3.6, chairRail = true, crown = true, dropCeiling = true,
		pipes = false, cableTray = false, arches = false, runner = false, grate = false,
		damage = 0, wet = 0, brokenLights = 0.02, flicker = 0.03, overturned = 0, debris = 0,
		peeling = 0, pillars = true, hazardStripes = false, mirrors = true, rust = 0,
	},
	fixture = "panel",
	fixtureEvery = 1,
	plants = true,
}

------------------------------------------------------------------------------------ Maintenance
Themes.levels.Maintenance = {
	id = "Maintenance",
	floor = S("Concrete", rgb(112, 114, 110), 0.02),
	floorAlt = S("DiamondPlate", rgb(96, 98, 96)),
	floorHard = S("Concrete", rgb(98, 100, 96), 0.04),
	wallUpper = S("Concrete", rgb(150, 152, 146)),
	wallLower = S("Concrete", rgb(96, 110, 100)),
	wallAlt = S("Concrete", rgb(134, 138, 132)),
	baseboard = S("Concrete", rgb(70, 74, 70)),
	trim = S("Metal", rgb(120, 122, 118)),
	ceiling = S("Concrete", rgb(120, 122, 118)),
	ceilingGrid = S("Metal", rgb(100, 102, 98)),
	door = S("Metal", rgb(92, 104, 96)),
	doorFrame = S("Metal", rgb(70, 76, 72)),
	metal = S("Metal", rgb(132, 136, 132)),
	metalDark = S("Metal", rgb(70, 74, 72)),
	wood = S("WoodPlanks", rgb(140, 110, 72)),
	woodDark = S("Wood", rgb(96, 76, 52)),
	fabric = S("Fabric", rgb(70, 80, 74)),
	leather = S("Leather", rgb(60, 50, 40)),
	plastic = S("SmoothPlastic", rgb(160, 164, 156)),
	paper = S("SmoothPlastic", rgb(220, 214, 192)),
	accent = S("SmoothPlastic", rgb(212, 172, 40)),
	glass = S("Glass", rgb(170, 190, 186), 0.12),
	signPaint = rgb(40, 42, 40),
	signText = rgb(30, 32, 30),
	plaqueColor = S("Metal", rgb(200, 170, 50)),
	pipe = S("Metal", rgb(120, 104, 86)),
	hazard = rgb(214, 176, 32),
	style = {
		wainscot = false, lowerBand = true, lowerBandHeight = 4, chairRail = false, crown = false,
		dropCeiling = false, pipes = true, cableTray = true, arches = false, runner = false, grate = true,
		damage = 0.1, wet = 0.15, brokenLights = 0.05, flicker = 0.08, overturned = 0, debris = 0.05,
		peeling = 0, pillars = true, hazardStripes = true, mirrors = false, rust = 0.25, railings = true,
	},
	fixture = "tube",
	fixtureEvery = 1,
	plants = false,
}

--------------------------------------------------------------------------------------- Blackout
Themes.levels.Blackout = {
	id = "Blackout",
	floor = S("Concrete", rgb(70, 70, 68), 0.06),
	floorAlt = S("DiamondPlate", rgb(64, 64, 62)),
	floorHard = S("Concrete", rgb(60, 60, 58), 0.1),
	wallUpper = S("Concrete", rgb(104, 102, 98)),
	wallLower = S("Concrete", rgb(70, 64, 60)),
	wallAlt = S("Concrete", rgb(92, 88, 84)),
	baseboard = S("Concrete", rgb(48, 46, 44)),
	trim = S("Metal", rgb(84, 82, 80)),
	ceiling = S("Concrete", rgb(70, 70, 68)),
	ceilingGrid = S("Metal", rgb(60, 60, 58)),
	door = S("Metal", rgb(80, 70, 64)),
	doorFrame = S("Metal", rgb(54, 50, 48)),
	metal = S("Metal", rgb(104, 102, 98)),
	metalDark = S("Metal", rgb(54, 52, 50)),
	wood = S("WoodPlanks", rgb(104, 82, 56)),
	woodDark = S("Wood", rgb(70, 54, 38)),
	fabric = S("Fabric", rgb(58, 54, 52)),
	leather = S("Leather", rgb(50, 40, 34)),
	plastic = S("SmoothPlastic", rgb(120, 118, 112)),
	paper = S("SmoothPlastic", rgb(190, 184, 164)),
	accent = S("SmoothPlastic", rgb(180, 40, 30)),
	glass = S("Glass", rgb(140, 150, 150), 0.15),
	signPaint = rgb(150, 34, 28),
	signText = rgb(110, 30, 24),
	plaqueColor = S("Metal", rgb(170, 140, 50)),
	pipe = S("CorrodedMetal", rgb(104, 84, 66)),
	hazard = rgb(190, 150, 30),
	style = {
		wainscot = false, lowerBand = true, lowerBandHeight = 4, chairRail = false, crown = false,
		dropCeiling = false, pipes = true, cableTray = true, arches = false, runner = false, grate = true,
		damage = 0.35, wet = 0.35, brokenLights = 0.6, flicker = 0.25, overturned = 0.05, debris = 0.2,
		peeling = 0, pillars = true, hazardStripes = true, mirrors = true, rust = 0.45, railings = true,
		hangingCables = true,
	},
	fixture = "tube",
	fixtureEvery = 2,
	plants = false,
}

--------------------------------------------------------------------------------------- Illusion
Themes.levels.Illusion = {
	id = "Illusion",
	floor = S("Carpet", rgb(96, 30, 30)),
	floorAlt = S("WoodPlanks", rgb(92, 58, 34)),
	floorHard = S("Marble", rgb(196, 186, 170), 0.05),
	wallUpper = S("Fabric", rgb(110, 62, 46)),
	wallLower = S("Wood", rgb(72, 44, 28)),
	wallAlt = S("Fabric", rgb(96, 70, 52)),
	baseboard = S("Wood", rgb(52, 32, 20)),
	trim = S("Wood", rgb(86, 54, 32)),
	ceiling = S("Plaster", rgb(170, 146, 112)),
	ceilingGrid = S("Wood", rgb(84, 54, 32)),
	door = S("Wood", rgb(76, 46, 28)),
	doorFrame = S("Wood", rgb(60, 36, 22)),
	metal = S("Metal", rgb(180, 150, 84)), -- brass
	metalDark = S("Metal", rgb(80, 64, 40)),
	wood = S("Wood", rgb(90, 56, 32)),
	woodDark = S("Wood", rgb(58, 34, 20)),
	fabric = S("Fabric", rgb(120, 40, 36)),
	leather = S("Leather", rgb(96, 46, 30)),
	plastic = S("SmoothPlastic", rgb(200, 190, 170)),
	paper = S("SmoothPlastic", rgb(230, 222, 200)),
	accent = S("SmoothPlastic", rgb(180, 140, 60)),
	glass = S("Glass", rgb(210, 200, 180), 0.12),
	signPaint = rgb(170, 140, 70),
	signText = rgb(176, 146, 80),
	plaqueColor = S("Metal", rgb(190, 160, 90)),
	pipe = S("Metal", rgb(150, 126, 80)),
	hazard = rgb(170, 140, 60),
	style = {
		wainscot = true, wainscotHeight = 4.6, chairRail = true, crown = true, dropCeiling = false,
		coffered = true, pipes = false, cableTray = false, arches = true, runner = true, grate = false,
		damage = 0, wet = 0, brokenLights = 0.03, flicker = 0.05, overturned = 0, debris = 0,
		peeling = 0, pillars = true, hazardStripes = false, mirrors = true, rust = 0, sconces = true,
	},
	fixture = "sconce",
	fixtureEvery = 1,
	plants = true,
}

----------------------------------------------------------------------------------------- Depths
Themes.levels.Depths = {
	id = "Depths",
	floor = S("Concrete", rgb(74, 66, 56), 0.05),
	floorAlt = S("DiamondPlate", rgb(70, 62, 54)),
	floorHard = S("Slate", rgb(62, 58, 52), 0.06),
	wallUpper = S("Concrete", rgb(106, 94, 78)),
	wallLower = S("Concrete", rgb(84, 74, 62)),
	wallAlt = S("Slate", rgb(92, 84, 72)),
	baseboard = S("Concrete", rgb(56, 50, 42)),
	trim = S("CorrodedMetal", rgb(96, 74, 56)),
	ceiling = S("Concrete", rgb(70, 64, 56)),
	ceilingGrid = S("CorrodedMetal", rgb(80, 64, 50)),
	door = S("CorrodedMetal", rgb(96, 78, 60)),
	doorFrame = S("CorrodedMetal", rgb(70, 58, 46)),
	metal = S("CorrodedMetal", rgb(110, 92, 74)),
	metalDark = S("CorrodedMetal", rgb(66, 54, 44)),
	wood = S("WoodPlanks", rgb(100, 80, 56)),
	woodDark = S("Wood", rgb(64, 50, 36)),
	fabric = S("Fabric", rgb(70, 64, 54)),
	leather = S("Leather", rgb(56, 44, 34)),
	plastic = S("SmoothPlastic", rgb(120, 112, 98)),
	paper = S("SmoothPlastic", rgb(190, 178, 150)),
	accent = S("SmoothPlastic", rgb(170, 40, 30)),
	glass = S("Glass", rgb(130, 130, 116), 0.1),
	signPaint = rgb(36, 32, 28),
	signText = rgb(40, 34, 28),
	plaqueColor = S("Metal", rgb(150, 120, 60)),
	pipe = S("CorrodedMetal", rgb(116, 84, 60)),
	hazard = rgb(180, 140, 40),
	style = {
		wainscot = false, lowerBand = true, lowerBandHeight = 3, chairRail = false, crown = false,
		dropCeiling = false, pipes = true, pipeBundle = true, cableTray = true, arches = false, runner = false,
		grate = true, damage = 0.45, wet = 0.3, brokenLights = 0.25, flicker = 0.2, overturned = 0.05,
		debris = 0.25, peeling = 0, pillars = false, hazardStripes = true, mirrors = false, rust = 0.6,
		railings = true, niches = true, ribs = true,
	},
	fixture = "caged",
	fixtureEvery = 2,
	plants = false,
}

----------------------------------------------------------------------------------------- Return
Themes.levels.Return = {
	id = "Return",
	floor = S("Carpet", rgb(84, 70, 50)),
	floorAlt = S("Carpet", rgb(70, 58, 42)),
	floorHard = S("CeramicTiles", rgb(120, 110, 90), 0.12),
	wallUpper = S("Plaster", rgb(160, 138, 86)),
	wallLower = S("Plaster", rgb(118, 98, 62)),
	wallAlt = S("Plaster", rgb(146, 128, 88)),
	baseboard = S("Wood", rgb(62, 46, 30)),
	trim = S("Wood", rgb(84, 64, 42)),
	ceiling = S("Plaster", rgb(140, 132, 110)),
	ceilingGrid = S("SmoothPlastic", rgb(110, 104, 88)),
	door = S("Wood", rgb(84, 60, 40)),
	doorFrame = S("Wood", rgb(66, 48, 32)),
	metal = S("Metal", rgb(110, 104, 96)),
	metalDark = S("Metal", rgb(60, 56, 52)),
	wood = S("Wood", rgb(96, 70, 44)),
	woodDark = S("Wood", rgb(62, 44, 28)),
	fabric = S("Fabric", rgb(92, 64, 44)),
	leather = S("Leather", rgb(76, 48, 32)),
	plastic = S("SmoothPlastic", rgb(140, 134, 120)),
	paper = S("SmoothPlastic", rgb(196, 186, 160)),
	accent = S("SmoothPlastic", rgb(160, 30, 28)),
	glass = S("Glass", rgb(150, 150, 140), 0.25),
	signPaint = rgb(64, 50, 34),
	signText = rgb(60, 46, 30),
	plaqueColor = S("Metal", rgb(140, 116, 66)),
	pipe = S("Metal", rgb(120, 112, 100)),
	hazard = rgb(160, 40, 30),
	style = {
		wainscot = true, wainscotHeight = 3.6, chairRail = true, crown = true, dropCeiling = true,
		pipes = false, cableTray = false, arches = false, runner = false, grate = false,
		damage = 0.55, wet = 0.4, brokenLights = 0.45, flicker = 0.3, overturned = 0.3, debris = 0.35,
		peeling = 0.5, pillars = true, hazardStripes = false, mirrors = true, rust = 0.1, missingTiles = 0.25,
	},
	fixture = "panel",
	fixtureEvery = 1,
	plants = true,
}

-- Light colours per level (normal + emergency). Brightness/range tuned for Future lighting.
Themes.lights = {
	Arrival = { color = rgb(255, 236, 196), brightness = 1.1, range = 22, emergency = rgb(255, 60, 40), emergencyOn = false },
	Maintenance = { color = rgb(222, 240, 230), brightness = 1.2, range = 24, emergency = rgb(255, 70, 40), emergencyOn = false },
	Blackout = { color = rgb(255, 214, 160), brightness = 1.0, range = 20, emergency = rgb(255, 50, 30), emergencyOn = true },
	Illusion = { color = rgb(255, 196, 130), brightness = 0.9, range = 18, emergency = rgb(255, 70, 40), emergencyOn = false },
	Depths = { color = rgb(255, 210, 150), brightness = 0.85, range = 16, emergency = rgb(255, 40, 24), emergencyOn = true },
	Return = { color = rgb(255, 226, 180), brightness = 0.9, range = 20, emergency = rgb(255, 34, 24), emergencyOn = true },
}

function Themes.get(levelId: string)
	local t = Themes.levels[levelId]
	assert(t, "no theme for level " .. tostring(levelId))
	return t
end

return Themes
