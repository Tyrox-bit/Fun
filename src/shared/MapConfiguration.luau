--[[
	LOCKDOWN :: MapConfiguration
	Turns (level, seed, size, difficulty, players, overrides) into one resolved, immutable
	generation config. Mirrors resolve_config() in tools/sim/layout_sim.py.

	Parameter reference: docs/GENERATOR_PARAMETERS.md
]]

local Data = script.Parent.Data
local LevelData = require(Data.LevelDefinitions)
local Defaults = require(Data.GenerationDefaults)

local MapConfiguration = {}

MapConfiguration.Defaults = Defaults
MapConfiguration.Sizes = { "Small", "Medium", "Large", "Huge" }
MapConfiguration.Difficulties = { "Easy", "Normal", "Hard", "Nightmare" }

local function roundHalf(v: number): number
	return math.floor(v + 0.5)
end

local function deepCopy(t: any): any
	if type(t) ~= "table" then
		return t
	end
	local c = {}
	for k, v in pairs(t) do
		c[k] = deepCopy(v)
	end
	return c
end

function MapConfiguration.getLevel(levelId: string)
	for _, lv in ipairs(LevelData.levels) do
		if lv.id == levelId then
			return lv
		end
	end
	return nil
end

function MapConfiguration.listLevels(): { string }
	local res = {}
	for _, lv in ipairs(LevelData.levels) do
		table.insert(res, lv.id)
	end
	return res
end

export type Options = {
	levelId: string,
	seed: number,
	size: string?,
	difficulty: string?,
	players: number?,
	-- optional advanced overrides (see docs): targetCells, loopTarget, counts = {Tag = n}, weights = {moduleId = w}
	overrides: { [string]: any }?,
}

function MapConfiguration.resolve(options: Options)
	local lv = MapConfiguration.getLevel(options.levelId)
	assert(lv, "Unknown level: " .. tostring(options.levelId))
	local sizeName = options.size or Defaults.defaultSize
	local diffName = options.difficulty or Defaults.defaultDifficulty
	local sf = Defaults.sizes[sizeName]
	assert(sf, "Unknown map size: " .. tostring(sizeName))
	local diff = Defaults.difficulties[diffName]
	assert(diff, "Unknown difficulty: " .. tostring(diffName))
	local req = Defaults.requirements
	local root = math.sqrt(sf)
	local players = math.clamp(math.floor(options.players or Defaults.defaultPlayers), 1, 4)

	local counts = {}
	counts.Containment = req.containmentCells
	counts.SafeRoom = math.max(req.minSafeRooms, roundHalf(diff.safeRooms * root) + lv.safeRoomMod)
	counts.Workshop = math.max(req.minWorkshops, roundHalf(diff.workshops * root) + lv.workshopMod)
	counts.Storage = math.max(req.minStorage, roundHalf((diff.storageBase + req.storagePerPlayer * players) * diff.supplyMult * root))
	counts.Security = req.securityRooms + (if sf >= req.securityRoomsLargeBonusAt then 1 else 0)
	counts.Technical = math.max(3, roundHalf(req.technicalRooms * root))
	counts.SupplyLift = req.supplyLifts
	counts.Secret = diff.secretRooms
	counts.VerticalLink = req.stairsPerStoreyLink * (lv.storeys - 1)

	local target = roundHalf(lv.baseTargetCells * sf)
	local cfg = {
		level = lv,
		levelId = lv.id,
		seed = math.floor(options.seed) % 4294967296,
		size = sizeName,
		sizeFactor = sf,
		difficulty = diffName,
		players = players,
		targetCells = target,
		gridHalf = roundHalf(lv.gridHalf * math.sqrt(math.max(1, sf))),
		counts = counts,
		craftingSlots = counts.Workshop * 2 + req.craftingStationsExtra,
		lootSlots = roundHalf((req.lootBase + req.lootPerPlayer * players) * diff.supplyMult * sf),
		foodSources = roundHalf((req.foodBase + req.foodPerPlayer * players) * diff.supplyMult * root),
		loopTarget = math.max(4, roundHalf(lv.loopsPer100 * target / 100 * diff.loopMult)),
		spacing = Defaults.spacing,
		retry = Defaults.retry,
		validation = Defaults.validation,
		performance = Defaults.performance,
		requirements = req,
		transportMinWidth = req.transportMinWidth,
		hideSlots = roundHalf(req.hideSpotsPer100Cells * target / 100),
		moduleWeights = {},
		generatorVersion = Defaults.generatorVersion,
	}

	-- advanced overrides (debug / tuning). Unknown keys are ignored on purpose.
	local o = options.overrides
	if o then
		if type(o.targetCells) == "number" then
			cfg.targetCells = math.clamp(math.floor(o.targetCells), 80, 4000)
			cfg.gridHalf = math.max(cfg.gridHalf, roundHalf(math.sqrt(cfg.targetCells) * 1.0))
		end
		if type(o.loopTarget) == "number" then
			cfg.loopTarget = math.max(0, math.floor(o.loopTarget))
		end
		if type(o.counts) == "table" then
			for k, v in pairs(o.counts) do
				if counts[k] ~= nil and type(v) == "number" then
					counts[k] = math.max(if k == "Containment" then 3 else 0, math.floor(v))
				end
			end
			counts.Containment = 3 -- always exactly three (A, B, C)
		end
		if type(o.weights) == "table" then
			cfg.moduleWeights = deepCopy(o.weights)
		end
	end
	return table.freeze(cfg)
end

return MapConfiguration
