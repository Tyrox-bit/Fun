--[[
	LOCKDOWN :: MapGenerator (orchestrator)

	MapGenerator.generate(options) -> report
	  options = { levelId, seed?, size?, difficulty?, players?, overrides?, pathfinding?, devSpawn? }

	Pipeline (all steps deterministic for the same seed + options + generator version):
	  1. MapConfiguration.resolve            -> frozen config
	  2. LayoutGenerator attempt k           -> abstract layout (cells, modules, connections)
	  3. LayoutValidator (V01..V13)          -> reject + next attempt on any error
	  4. build: Shell, Doors, Structures, RoomFurnisher, CorridorDressing, global marker pass
	  5. MapValidator structure (B01..B06)   -> reject + next layout attempt on any error
	  6. parent to Workspace, MapValidator physical (B07..B13) -> reject + next attempt
	Attempts are bounded (retry.maxLayoutAttempts layouts, retry.maxBuildAttempts builds).
	If nothing passes the report says so (ok = false) and the previous map stays in place.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Constants = require(Shared.Constants)
local Tags = require(Shared.Tags)
local RNG = require(Shared.RNG)
local SeedUtilities = require(Shared.SeedUtilities)
local MapConfiguration = require(Shared.MapConfiguration)

local LayoutGenerator = require(script.LayoutGenerator)
local LayoutValidator = require(script.LayoutValidator)
local LayoutGraph = require(script.LayoutGraph)
local Builder = require(script.Geometry.Builder)
local Themes = require(script.Geometry.Themes)
local Shell = require(script.Geometry.Shell)
local Doors = require(script.Geometry.Doors)
local Markers = require(script.Markers)
local RoomFurnisher = require(script.Furnishing.RoomFurnisher)
local CorridorDressing = require(script.Furnishing.CorridorDressing)
local LightingConfiguration = require(script.LightingConfiguration)
local MapValidator = require(script.MapValidator)

local MapGenerator = {}

local A = Tags.Attr
local MAP_NAME = "LockdownMap"

local state = {
	busy = false,
	current = nil, -- { map, report, ctx }
	lastReport = nil,
}

--------------------------------------------------------------------------------- helpers

local function nextLevel(levelId: string)
	local order = Constants.LEVEL_ORDER
	local idx = table.find(order, levelId)
	if idx and idx < #order then
		local id = order[idx + 1]
		return id, MapConfiguration.getLevel(id).displayName
	end
	return "FacilityExit", "SURFACE"
end

function MapGenerator.layoutSignature(layout): string
	local parts = {}
	for _, p in ipairs(LayoutGraph.alive(layout)) do
		local c = p.cells[1]
		if p.kind == "module" then
			table.insert(parts, string.format("%s@%d,%d,%d r%d", p.moduleId, p.origin.x, p.origin.y, p.origin.z, p.rot))
		else
			table.insert(parts, string.format("c%s@%d,%d,%d", p.cls, c.x, c.y, c.z))
		end
	end
	for _, cn in ipairs(LayoutGraph.edges(layout, true)) do
		table.insert(parts, string.format("%d-%d:%s", cn.a, cn.b, cn.kind))
	end
	return string.format("%08X", RNG.hashString(table.concat(parts, ";")))
end

local function newYield(budgetMs: number)
	local t0 = os.clock()
	return function()
		if (os.clock() - t0) * 1000 > budgetMs then
			task.wait()
			t0 = os.clock()
		end
	end
end

--------------------------------------------------------------------------------- build

local function makeRoomModel(ctx, info, parent: Instance)
	local p = info.p
	local m = info.m
	local model = Instance.new("Model")
	if m then
		model.Name = string.format("R%03d_%s", p.id, m.type)
	else
		model.Name = string.format("C%03d", p.id)
	end
	model:SetAttribute(A.RoomId, p.id)
	model:SetAttribute(A.RoomType, if m then m.type else "Corridor")
	model:SetAttribute(A.ModuleId, if m then m.id else ("corridor_" .. info.cls.id))
	model:SetAttribute(A.LevelId, ctx.levelId)
	model:SetAttribute(A.SectorId, p.sectorId)
	model:SetAttribute(A.Storey, p.storey)
	model:SetAttribute(A.PowerCircuitGroup, p.circuit)
	model:SetAttribute("GraphDistance", p.graphDistance or -1)
	if p.roomNumber then
		model:SetAttribute(A.RoomNumber, p.roomNumber)
	end
	if m then
		model:SetAttribute("Tags", table.concat(m.tagList, ","))
		model:SetAttribute("Cells", #p.cells)
	else
		model:SetAttribute("CorridorClass", info.cls.id)
		model:SetAttribute("CorridorStyle", info.cls.style)
		model:SetAttribute("Width", info.cls.w)
		model:SetAttribute("Run", p.run or 0)
	end
	model.Parent = parent
	CollectionService:AddTag(model, Tags.Room)
	if not m then
		CollectionService:AddTag(model, Tags.Corridor)
	end
	local room = {
		roomId = p.id,
		info = info,
		model = model,
		frame = info.frame,
		lb = Builder.new(model, if m then info.frame else CFrame.identity),
		wb = Builder.new(model, CFrame.identity),
		rng = RNG.new(RNG.deriveSeed(ctx.seed, "room", p.id)),
		sectorId = p.sectorId,
		storey = p.storey,
		circuit = p.circuit,
		surfaces = {},
	}
	return room
end

local function buildMap(ctx)
	local t = {}
	local clock = os.clock()
	local function lap(name)
		t[name] = math.floor((os.clock() - clock) * 1000)
		clock = os.clock()
	end
	Builder.resetStats()
	local root = Instance.new("Model")
	root.Name = MAP_NAME
	ctx.root = root
	local roomsFolder = Instance.new("Folder")
	roomsFolder.Name = "Rooms"
	roomsFolder.Parent = root
	local corrFolder = Instance.new("Folder")
	corrFolder.Name = "Corridors"
	corrFolder.Parent = root
	local doorFolder = Instance.new("Folder")
	doorFolder.Name = "Doors"
	doorFolder.Parent = root

	Shell.prepare(ctx)
	-- deterministic order: by placement id
	local infos = {}
	for _, info in pairs(ctx.info) do
		table.insert(infos, info)
	end
	table.sort(infos, function(a, b)
		return a.id < b.id
	end)
	ctx.roomList = {}
	ctx.rooms = {}
	for _, info in ipairs(infos) do
		local room = makeRoomModel(ctx, info, if info.isCorridor then corrFolder else roomsFolder)
		ctx.rooms[info.id] = room
		table.insert(ctx.roomList, room)
	end
	local layout = ctx.layout
	function ctx.roomAtCell(c)
		local id = layout.occ[Constants.cellKey(c.x, c.y, c.z)]
		return id and ctx.rooms[id]
	end
	lap("prepare")

	-- shells
	for _, room in ipairs(ctx.roomList) do
		if room.info.isCorridor then
			Shell.buildCorridor(ctx, room.info, room.wb)
		else
			Shell.buildModule(ctx, room.info, room.wb)
		end
		ctx.yield()
	end
	lap("shell")
	for _, o in ipairs(ctx.openings) do
		Doors.build(ctx, o, doorFolder)
		ctx.yield()
	end
	lap("doors")

	-- furnishing (modules), then corridors, then the global pass
	for _, room in ipairs(ctx.roomList) do
		if not room.info.isCorridor then
			RoomFurnisher.furnish(ctx, room)
			ctx.yield()
		end
	end
	lap("furnish")
	CorridorDressing.prepare(ctx)
	for _, room in ipairs(ctx.roomList) do
		if room.info.isCorridor then
			for _, op in ipairs(room.info.openings) do
				if op.other.p.sectorId ~= room.sectorId then
					room.sectorBoundary = true
				end
			end
			local ok, e = pcall(CorridorDressing.dress, ctx, room)
			if not ok then
				table.insert(ctx.buildErrors, { code = "B11_FURNISH_ERROR", message = string.format("corridor %d: %s", room.roomId, tostring(e)) })
			end
			ctx.yield()
		end
	end
	local ok, e = pcall(CorridorDressing.globalPass, ctx)
	if not ok then
		table.insert(ctx.buildErrors, { code = "B11_FURNISH_ERROR", message = "global marker pass: " .. tostring(e) })
	end
	lap("dressing")

	-- light budget
	local lb = LightingConfiguration.enforceBudget(ctx, ctx.cfg.performance.maxDynamicLights)
	local shadow = 0
	for _, rec in ipairs(ctx.lightRecords) do
		if rec.light and rec.light.Shadows and rec.light.Enabled then
			shadow += 1
		end
	end
	ctx.buildStats = {
		parts = Builder.stats.parts,
		guis = Builder.stats.guis,
		lightsTotal = lb.total,
		lightsActive = lb.active,
		lightsCulled = lb.culled,
		shadowLights = shadow,
		props = ctx.stats.props,
		interactables = ctx.stats.interactables,
	}
	lap("budget")

	-- map level attributes
	root:SetAttribute(A.Seed, ctx.seed)
	root:SetAttribute("SeedText", SeedUtilities.format(ctx.seed))
	root:SetAttribute(A.GeneratorVersion, ctx.cfg.generatorVersion)
	root:SetAttribute(A.LevelId, ctx.levelId)
	root:SetAttribute(A.Difficulty, ctx.cfg.difficulty)
	root:SetAttribute(A.PlayerCount, ctx.cfg.players)
	root:SetAttribute(A.MapSize, ctx.cfg.size)
	root:SetAttribute("LayoutAttempt", ctx.layout.attempt)
	root:SetAttribute("LayoutSignature", ctx.signature)
	root:SetAttribute("NextLevel", ctx.nextLevelId)
	CollectionService:AddTag(root, Tags.GeneratedMap)
	return t
end

local function createDevSpawn(ctx)
	local e = (ctx.markerIndex.DevSpawn or {})[1]
	if e == nil then
		return nil
	end
	local sp = Instance.new("SpawnLocation")
	sp.Name = "DevSpawn"
	sp.Size = Vector3.new(6, 0.4, 6)
	sp.Anchored = true
	sp.CanCollide = false
	sp.CanQuery = false
	sp.CanTouch = false
	sp.Transparency = 1
	sp.Neutral = true
	sp.Duration = 0
	sp.Enabled = true
	sp.CFrame = CFrame.new(e.cf.Position + Vector3.new(0, 0.2, 0))
	sp:SetAttribute("DevOnly", true)
	sp.Parent = ctx.root
	local decal = sp:FindFirstChildOfClass("Decal")
	if decal then
		decal:Destroy()
	end
	return sp
end

--------------------------------------------------------------------------------- public API

local function newContext(cfg, layout)
	local nid, nname = nextLevel(cfg.levelId)
	return {
		cfg = cfg,
		lv = cfg.level,
		levelId = cfg.levelId,
		seed = cfg.seed,
		layout = layout,
		theme = Themes.get(cfg.levelId),
		lightTheme = Themes.lights[cfg.levelId],
		markerIndex = {},
		markerCounter = 0,
		interactableCounter = 0,
		lightRecords = {},
		shadowBudget = cfg.performance.maxShadowLights,
		buildErrors = {},
		stats = { props = 0, interactables = {} },
		nextLevelId = nid,
		nextLevelName = nname,
		globalRng = RNG.new(RNG.deriveSeed(cfg.seed, "global", layout.attempt)),
		yield = newYield(cfg.performance.yieldBudgetMs),
	}
end

local function markerSummary(ctx)
	local out = {}
	for t, list in pairs(ctx.markerIndex) do
		out[t] = #list
	end
	return out
end

local function mergeInto(dst, src)
	for _, e in ipairs(src) do
		table.insert(dst, e)
	end
end

--[[
	Generates and installs a map. Never throws for generation problems: the returned report
	has ok = false and lists every error of every attempt instead.
]]
function MapGenerator.generate(options)
	if state.busy then
		return { ok = false, busy = true, errors = { { code = "BUSY", message = "a map is already being generated" } } }
	end
	state.busy = true
	local started = os.clock()
	local report = {
		ok = false, attempts = {}, errors = {}, warnings = {}, options = options,
	}
	local okAll, fatal = pcall(function()
		local seed = options.seed
		if type(seed) == "string" then
			seed = SeedUtilities.fromText(seed)
		end
		if seed == nil then
			seed = SeedUtilities.generate()
		end
		local cfg = MapConfiguration.resolve({
			levelId = options.levelId or "Arrival", seed = seed, size = options.size,
			difficulty = options.difficulty, players = options.players, overrides = options.overrides,
		})
		report.levelId = cfg.levelId
		report.seed = cfg.seed
		report.seedText = SeedUtilities.format(cfg.seed)
		report.generatorVersion = cfg.generatorVersion
		report.config = {
			size = cfg.size, difficulty = cfg.difficulty, players = cfg.players, targetCells = cfg.targetCells,
			loopTarget = cfg.loopTarget, counts = cfg.counts, lootSlots = cfg.lootSlots, craftingSlots = cfg.craftingSlots,
			foodSources = cfg.foodSources, hideSlots = cfg.hideSlots,
		}
		local builds = 0
		for attempt = 1, cfg.retry.maxLayoutAttempts do
			local t0 = os.clock()
			local layout = LayoutGenerator.generateAttempt(cfg, attempt)
			local lres = LayoutValidator.validate(layout)
			local rec = {
				attempt = attempt, layoutOk = lres.ok, layoutErrors = lres.errors, layoutWarnings = lres.warnings,
				layoutStats = lres.stats, layoutMs = math.floor((os.clock() - t0) * 1000),
			}
			table.insert(report.attempts, rec)
			task.wait()
			if lres.ok then
				if builds >= cfg.retry.maxBuildAttempts then
					rec.skipped = "build attempt budget exhausted"
					break
				end
				builds += 1
				local ctx = newContext(cfg, layout)
				ctx.signature = MapGenerator.layoutSignature(layout)
				rec.signature = ctx.signature
				local okBuild, buildErr = pcall(function()
					rec.timings = buildMap(ctx)
				end)
				if not okBuild then
					table.insert(ctx.buildErrors, { code = "B00_BUILD_CRASH", message = tostring(buildErr) })
				end
				local sres = if okBuild then MapValidator.validateStructure(ctx) else { errors = ctx.buildErrors, warnings = {} }
				rec.buildErrors = sres.errors
				rec.buildWarnings = sres.warnings
				if #sres.errors == 0 then
					-- swap maps: park the previous generated map(s) outside the DataModel; they are
					-- destroyed only after the new map also passed the physical validation,
					-- otherwise they are restored ("previous map kept").
					local parked = {}
					for _, old in ipairs(CollectionService:GetTagged(Tags.GeneratedMap)) do
						if old ~= ctx.root then
							table.insert(parked, { inst = old, parent = old.Parent })
							old.Parent = nil
						end
					end
					LightingConfiguration.apply(cfg.levelId)
					if options.devSpawn ~= false then
						createDevSpawn(ctx)
					end
					ctx.root.Parent = workspace
					task.wait()
					local pres = MapValidator.validatePhysical(ctx, { pathfinding = options.pathfinding })
					mergeInto(rec.buildErrors, pres.errors)
					mergeInto(rec.buildWarnings, pres.warnings)
					rec.pathTargets, rec.pathFailed = pres.pathTargets, pres.pathFailed
					if #pres.errors == 0 then
						report.ok = true
						report.attempt = attempt
						report.signature = ctx.signature
						report.stats = {
							layout = lres.stats,
							build = ctx.buildStats,
							markers = markerSummary(ctx),
							rooms = #ctx.roomList,
							openings = #ctx.openings,
							loops = LayoutGraph.cyclomatic(layout),
							layoutStats = layout.stats,
						}
						report.timings = rec.timings
						mergeInto(report.warnings, lres.warnings)
						mergeInto(report.warnings, rec.buildWarnings)
						state.current = { map = ctx.root, report = report, ctx = ctx }
						for _, pk in ipairs(parked) do
							pk.inst:Destroy()
						end
						break
					else
						ctx.root:Destroy()
						for _, pk in ipairs(parked) do
							pk.inst.Parent = pk.parent
						end
						if state.current and state.current.ctx then
							LightingConfiguration.apply(state.current.ctx.cfg.levelId)
						end
					end
				else
					ctx.root:Destroy()
				end
			end
		end
		if not report.ok then
			for _, rec in ipairs(report.attempts) do
				for _, e in ipairs(rec.layoutErrors or {}) do
					table.insert(report.errors, { code = e.code, message = string.format("[attempt %d] %s", rec.attempt, e.message) })
				end
				for _, e in ipairs(rec.buildErrors or {}) do
					table.insert(report.errors, { code = e.code, message = string.format("[attempt %d] %s", rec.attempt, e.message) })
				end
			end
			table.insert(report.errors, 1, { code = "GENERATION_FAILED", message = string.format(
				"no attempt passed validation (%d layout attempts, %d builds) - previous map kept", #report.attempts, builds) })
		end
	end)
	if not okAll then
		report.ok = false
		table.insert(report.errors, 1, { code = "FATAL", message = tostring(fatal) })
	end
	report.totalMs = math.floor((os.clock() - started) * 1000)
	state.lastReport = report
	state.busy = false
	if report.ok then
		print(string.format("[LOCKDOWN] %s seed %s generated in %d ms (attempt %d, signature %s, %d parts, %d warnings)",
			report.levelId, report.seedText, report.totalMs, report.attempt, report.signature, report.stats.build.parts, #report.warnings))
	else
		warn(string.format("[LOCKDOWN] generation FAILED for %s seed %s: %s", tostring(report.levelId), tostring(report.seedText),
			report.errors[1] and report.errors[1].message or "?"))
	end
	return report
end

function MapGenerator.isBusy(): boolean
	return state.busy
end

function MapGenerator.getCurrent()
	return state.current
end

function MapGenerator.getLastReport()
	return state.lastReport
end

-- Layout only (no geometry): used by tests and the debug "dry run"
function MapGenerator.generateLayout(options)
	local cfg = MapConfiguration.resolve(options)
	for attempt = 1, cfg.retry.maxLayoutAttempts do
		local layout = LayoutGenerator.generateAttempt(cfg, attempt)
		local res = LayoutValidator.validate(layout)
		if res.ok then
			return layout, res, attempt
		end
	end
	return nil
end

function MapGenerator.clear()
	for _, old in ipairs(CollectionService:GetTagged(Tags.GeneratedMap)) do
		old:Destroy()
	end
	state.current = nil
end

MapGenerator.Markers = Markers
MapGenerator.LightingConfiguration = LightingConfiguration

return MapGenerator
