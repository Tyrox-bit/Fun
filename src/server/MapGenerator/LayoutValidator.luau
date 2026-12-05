--[[
	LOCKDOWN :: LayoutValidator
	Structural validation of an abstract layout BEFORE any geometry is built.
	Mirrors validate() in tools/sim/layout_sim.py. Rule reference: docs/VALIDATION_RULES.md

	Result = { ok, errors = {{code, message}}, warnings = {...}, stats = {...} }
	A layout with any error is never accepted; the generator retries with the next attempt.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("LockdownShared")
local Constants = require(Shared.Constants)
local ModuleRegistry = require(Shared.ModuleRegistry)
local LayoutGraph = require(script.Parent.LayoutGraph)

local DIRS = Constants.DIRS
local cellKey = Constants.cellKey
local byId = ModuleRegistry.byId

local LayoutValidator = {}

local REQUIRED_TAGS = { "SafeRoom", "Workshop", "Storage", "Security", "Technical", "SupplyLift", "Secret" }
local TRANSPORT_TAGS = { "SafeRoom", "Workshop", "Storage", "Containment", "Exit", "SupplyLift", "Security" }

-- Straight corridor runs (cells) along X and Z; Sightline rooms count with twice their length
function LayoutValidator.straightRuns(layout)
	local res = {}
	local corr = {}
	local corrList = {}
	for _, p in ipairs(LayoutGraph.alive(layout)) do
		if p.kind == "corridor" then
			local c = p.cells[1]
			corr[cellKey(c.x, c.y, c.z)] = p
			table.insert(corrList, p)
		end
	end
	local linked = {}
	local function lkey(a, b, axis)
		return tostring(a) .. ":" .. tostring(b) .. ":" .. tostring(axis)
	end
	for _, c in ipairs(LayoutGraph.edges(layout, false)) do
		local pa = layout.placements[c.a]
		local pb = layout.placements[c.b]
		if pa.kind == "corridor" and pb.kind == "corridor" then
			local dv = DIRS[c.d]
			local a = cellKey(c.cell.x, c.cell.y, c.cell.z)
			local b = cellKey(c.cell.x + dv.x, c.cell.y, c.cell.z + dv.z)
			local axis = c.d % 2
			linked[lkey(a, b, axis)] = true
			linked[lkey(b, a, axis)] = true
		end
	end
	local runs = {}
	for axis = 0, 1 do
		local dv = DIRS[axis]
		for _, p in ipairs(corrList) do
			local c = p.cells[1]
			local k = cellKey(c.x, c.y, c.z)
			local pk = cellKey(c.x - dv.x, c.y, c.z - dv.z)
			if not linked[lkey(pk, k, axis)] then
				local n = 1
				local cx, cz = c.x, c.z
				while linked[lkey(cellKey(cx, c.y, cz), cellKey(cx + dv.x, c.y, cz + dv.z), axis)] do
					n += 1
					cx += dv.x
					cz += dv.z
				end
				if n >= 2 then
					table.insert(res, n)
					table.insert(runs, { start = { x = c.x, y = c.y, z = c.z }, axis = axis, length = n })
				end
			end
		end
	end
	for _, p in ipairs(LayoutGraph.alive(layout)) do
		if p.kind == "module" then
			local m = byId[p.moduleId]
			if m.tags.Sightline then
				table.insert(res, math.max(m.size.x, m.size.z) * 2)
			end
		end
	end
	return res, runs
end

function LayoutValidator.validate(layout)
	local cfg = layout.cfg
	local lv = layout.lv
	local errors, warnings, stats = {}, {}, {}
	local nodes = LayoutGraph.alive(layout)

	local function fail(code: string, msg: string)
		table.insert(errors, { code = code, message = msg })
	end
	local function warn(code: string, msg: string)
		table.insert(warnings, { code = code, message = msg })
	end

	-- V01 overlap / bounds
	local occ = {}
	for _, p in ipairs(nodes) do
		for _, c in ipairs(p.cells) do
			local k = cellKey(c.x, c.y, c.z)
			if occ[k] ~= nil then
				fail("V01_OVERLAP", string.format("cell %d,%d,%d used by %d and %d", c.x, c.y, c.z, occ[k], p.id))
			end
			occ[k] = p.id
			if not layout:inBounds(c.x, c.y, c.z) then
				fail("V01_BOUNDS", string.format("cell out of bounds %d,%d,%d", c.x, c.y, c.z))
			end
		end
	end

	-- V02 connection integrity: both placements alive, the two cells adjacent and owned by them
	for _, c in ipairs(LayoutGraph.edges(layout, true)) do
		local pa = layout.placements[c.a]
		local pb = layout.placements[c.b]
		if pa.removed or pb.removed then
			fail("V02_DANGLING", string.format("connection %d references removed placement", c.id))
			continue
		end
		local dv = DIRS[c.d]
		local o1 = occ[cellKey(c.cell.x, c.cell.y, c.cell.z)]
		local o2 = occ[cellKey(c.cell.x + dv.x, c.cell.y, c.cell.z + dv.z)]
		if (o1 ~= pa.id and o1 ~= pb.id) or (o2 ~= pa.id and o2 ~= pb.id) or o1 == o2 then
			fail("V02_MISALIGNED", string.format("connection %d cells do not belong to its placements", c.id))
		end
		if c.width < 4.5 then
			fail("V02_NARROW", string.format("connection %d too narrow (%.1f)", c.id, c.width))
		end
	end

	-- V03 required room counts
	local tags = {}
	local labels = {}
	local loot, hide, craft = 0, 0, 0
	for _, p in ipairs(nodes) do
		if p.kind == "module" then
			local m = byId[p.moduleId]
			for t in pairs(m.tags) do
				tags[t] = (tags[t] or 0) + 1
			end
			if m.tags.Containment then
				labels[p.label or "?"] = (labels[p.label or "?"] or 0) + 1
			end
			loot += m.loot
			hide += m.hide
			craft += m.craft
		end
	end
	stats.tags = tags
	if (tags.Containment or 0) ~= 3 or labels.A ~= 1 or labels.B ~= 1 or labels.C ~= 1 then
		fail("V03_CONTAINMENT", string.format("need exactly containment A,B,C (have %d)", tags.Containment or 0))
	end
	for _, tag in ipairs(REQUIRED_TAGS) do
		local need = cfg.counts[tag] or 0
		if (tags[tag] or 0) < need then
			fail("V03_MISSING_" .. string.upper(tag), string.format("%s %d/%d", tag, tags[tag] or 0, need))
		end
	end
	if craft < cfg.craftingSlots - 2 then
		fail("V03_CRAFTING", string.format("crafting slots %d/%d (module slots)", craft, cfg.craftingSlots - 2))
	end
	if (tags.Entry or 0) ~= 1 then
		fail("V03_ENTRY", string.format("entry count %d", tags.Entry or 0))
	end
	if (tags.Exit or 0) ~= 1 then
		fail("V03_EXIT", string.format("exit count %d", tags.Exit or 0))
	end
	stats.lootSlots = loot
	stats.hideSlots = hide
	stats.craftSlots = craft

	-- V04 connectivity (secret rooms only via their mechanism)
	local start = layout.start.id
	local r = LayoutGraph.reach(layout, start, false, nil, nil)
	local unreachable = 0
	for _, p in ipairs(nodes) do
		if r[p.id] == nil then
			local isSecret = p.kind == "module" and byId[p.moduleId].tags.Secret
			if not isSecret then
				unreachable += 1
			end
		end
	end
	if unreachable > 0 then
		fail("V04_UNREACHABLE", string.format("%d placements unreachable", unreachable))
	end
	local r2 = LayoutGraph.reach(layout, start, true, nil, nil)
	for _, p in ipairs(nodes) do
		if r2[p.id] == nil then
			fail("V04_SECRET_UNREACHABLE", string.format("placement %d unreachable even with secrets open", p.id))
			break
		end
	end
	for _, p in ipairs(nodes) do
		if p.kind == "module" and byId[p.moduleId].tags.Secret and r[p.id] ~= nil then
			warn("V04_SECRET_EXPOSED", string.format("secret room %d reachable without its mechanism", p.id))
		end
	end

	-- V05 loops / alternative routes
	local loops = LayoutGraph.cyclomatic(layout)
	stats.loops = loops
	local minLoops = math.floor(cfg.loopTarget * 0.7)
	if loops < minLoops then
		fail("V05_LOOPS", string.format("independent loops %d < %d", loops, minLoops))
	end

	-- V06 escape routes: no long branches without a way around
	local depth = LayoutGraph.leafDepths(layout)
	local maxd = 0
	for _, dd in pairs(depth) do
		maxd = math.max(maxd, dd)
	end
	stats.maxBranchDepth = maxd
	if maxd > lv.maxDeadEndDepth + 1 then
		fail("V06_DEEP_BRANCH", string.format("branch depth %d > %d", maxd, lv.maxDeadEndDepth + 1))
	elseif maxd > lv.maxDeadEndDepth then
		warn("V06_DEEP_BRANCH", string.format("branch depth %d", maxd))
	end

	-- V07 dead ends must have a purpose
	local dead = 0
	for _, p in ipairs(nodes) do
		if p.kind == "corridor" and #p.conns <= 1 then
			dead += 1
			if not p.deadEndCap then
				fail("V07_PURPOSELESS_DEAD_END", string.format("corridor %d is a dead end without purpose", p.id))
			end
		end
	end
	stats.deadEnds = dead

	-- V08 exit distance
	if layout.stats.exitPlaced and layout.exit then
		local maxdist = 0
		for _, dd in pairs(r) do
			maxdist = math.max(maxdist, dd)
		end
		local ed = r[layout.exit.id] or 0
		stats.exitDistance = ed
		stats.maxDistance = maxdist
		if ed < maxdist * cfg.validation.exitDistanceRatio then
			fail("V08_EXIT_TOO_CLOSE", string.format("exit graph distance %d < %.0f%% of %d", ed, cfg.validation.exitDistanceRatio * 100, maxdist))
		end
	end

	-- V09 transport: required rooms reachable through openings wide enough to carry furniture
	local minW = cfg.transportMinWidth
	local tr = LayoutGraph.reach(layout, start, false, function(c)
		return c.width >= minW
	end, function(pid)
		local p = layout.placements[pid]
		return not (p.kind == "module" and byId[p.moduleId].cat == "ladder")
	end)
	local bad = 0
	for _, p in ipairs(nodes) do
		if p.kind == "module" then
			local m = byId[p.moduleId]
			if not m.tags.Secret then
				for _, t in ipairs(TRANSPORT_TAGS) do
					if m.tags[t] and tr[p.id] == nil then
						bad += 1
					end
				end
			end
		end
	end
	if bad > 0 then
		fail("V09_TRANSPORT", string.format("%d required rooms not reachable with width >= %.1f", bad, minW))
	end

	-- V10 vertical links: storeys joined by walkable stairs (alternative routes between floors)
	for y = 0, lv.storeys - 2 do
		local upper = layout.storeyCells[y + 1]
		local lower = layout.storeyCells[y]
		if upper > 0 and lower > 0 then
			local links = layout:verticalLinks(y)
			local need = if math.min(upper, lower) >= cfg.validation.verticalLinkMinCells
				then cfg.validation.minVerticalLinksPerStorey
				else 1
			if links < need then
				fail("V10_VERTICAL", string.format("storeys %d-%d linked by %d walkable links (< %d)", y, y + 1, links, need))
			end
		end
	end

	-- V11 size
	stats.cells = layout.cellsTotal
	if layout.cellsTotal < cfg.targetCells * cfg.validation.minCellRatio then
		fail("V11_TOO_SMALL", string.format("cells %d < %d", layout.cellsTotal, math.floor(cfg.targetCells * cfg.validation.minCellRatio)))
	end

	-- V12 sightlines (Wanderer / Watcher / Echo / Remnants need long views)
	local runs = LayoutValidator.straightRuns(layout)
	local longRuns, longest = 0, 0
	for _, n in ipairs(runs) do
		longest = math.max(longest, n)
		if n >= lv.sightlineMin then
			longRuns += 1
		end
	end
	stats.longestRun = longest
	stats.sightlines = longRuns
	if longRuns < lv.sightlineCount then
		fail("V12_SIGHTLINES", string.format("%d sightlines >= %d cells (need %d)", longRuns, lv.sightlineMin, lv.sightlineCount))
	end

	-- V13 hide / loot capacity (corridor props add more at build time, so only warnings here)
	if hide < cfg.hideSlots * 0.6 then
		warn("V13_HIDE", string.format("module hide slots %d < %d", hide, cfg.hideSlots))
	end
	if loot < cfg.lootSlots then
		warn("V13_LOOT", string.format("module loot slots %d < %d", loot, cfg.lootSlots))
	end

	stats.placements = #nodes
	stats.connections = #LayoutGraph.edges(layout, true)
	return { ok = #errors == 0, errors = errors, warnings = warnings, stats = stats }
end

return LayoutValidator
