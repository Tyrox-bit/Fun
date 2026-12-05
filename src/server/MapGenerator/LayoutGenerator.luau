--[[
	LOCKDOWN :: LayoutGenerator
	Pure (instance-free) procedural layout on a 3D cell grid. Produces placements (room
	modules and single corridor cells) plus connections (doorways). Geometry is built
	later by RoomPlacement from this abstract layout.

	Pipeline per attempt (all deterministic from cfg.seed + attempt):
	  1. required item schedule (containment A/B/C, safe rooms, workshops, ...)
	  2. start module (level entry) at the grid centre
	  3. growth: frontier sockets -> corridor runs / room modules, required items when due
	  4. stairs ends connected, exit placed as far as possible from the start
	  5. repair: missing required rooms are forced in (with relaxed spacing, corridor stubs)
	  6. vertical repair (>= 2 walkable stair links per storey pair)
	  7. loops: adjacency doors, bridge corridors, ladder shortcuts, escape bridges
	  8. dead-end trimming (kept dead ends always get a purpose: closet or decorated cap)
	  9. annotate: sectors, room numbers, circuits

	THIS FILE IS MIRRORED BY tools/sim/layout_sim.py (class Layout). Any change to the
	algorithm or to the order of RNG calls must be applied to both.
]]

local Shared = game:GetService("ReplicatedStorage"):WaitForChild("LockdownShared")
local RNG = require(Shared.RNG)
local Constants = require(Shared.Constants)
local ModuleRegistry = require(Shared.ModuleRegistry)
local LayoutGraph = require(script.Parent.LayoutGraph)

local DIRS = Constants.DIRS
local cellKey = Constants.cellKey
local opposite = Constants.opposite
local SPECIAL = Constants.SPECIAL_KINDS
local PRIORITY = Constants.KIND_PRIORITY
local byId = ModuleRegistry.byId

local LABELS = { "A", "B", "C", "D", "E", "F", "G", "H" }
local REQUIRED_ORDER = { "VerticalLink", "Containment", "SafeRoom", "Workshop", "Storage", "Security", "Technical", "SupplyLift", "Secret" }

local Layout = {}
Layout.__index = Layout

local function isCorridorLikeCat(cat: string): boolean
	return cat == "corridorPiece" or cat == "stairs" or cat == "ladder"
end

function Layout.new(cfg, attempt: number)
	local self = setmetatable({}, Layout)
	self.cfg = cfg
	self.lv = cfg.level
	self.attempt = attempt
	self.rng = RNG.new(RNG.deriveSeed(cfg.seed, "layout", attempt))
	self.placements = {}
	self.connections = {}
	self.occ = {}
	self.frontier = {}
	self.cellsTotal = 0
	self.roomCells = 0
	self.storeyCells = {}
	for y = 0, self.lv.storeys - 1 do
		self.storeyCells[y] = 0
	end
	self.nextRun = 0
	self.tagCounts = {}
	self.moduleCounts = {}
	self.log = {}
	self.modules = ModuleRegistry.forLevel(self.lv.id)
	self.classById = {}
	for _, c in ipairs(self.lv.corridorClasses) do
		self.classById[c.id] = c
	end
	return self
end

-- helpers ---------------------------------------------------------------------------

function Layout:weightOf(m): number
	local o = self.cfg.moduleWeights and self.cfg.moduleWeights[m.id]
	if type(o) == "number" then
		return o
	end
	return m.weight
end

function Layout:inBounds(x: number, y: number, z: number): boolean
	local h = self.cfg.gridHalf
	return x >= -h and x < h and z >= -h and z < h and y >= 0 and y < self.lv.storeys
end

function Layout:free(x: number, y: number, z: number): boolean
	return self:inBounds(x, y, z) and self.occ[cellKey(x, y, z)] == nil
end

function Layout:newPlacement(kind: string, cells, fields)
	local p = fields or {}
	p.id = #self.placements + 1
	p.kind = kind
	p.cells = cells
	p.conns = {}
	p.removed = false
	table.insert(self.placements, p)
	for _, c in ipairs(cells) do
		self.occ[cellKey(c.x, c.y, c.z)] = p.id
		self.storeyCells[c.y] += 1
	end
	self.cellsTotal += #cells
	if kind == "module" then
		local m = byId[p.moduleId]
		if not isCorridorLikeCat(m.cat) then
			self.roomCells += #cells
		end
		for t in pairs(m.tags) do
			self.tagCounts[t] = (self.tagCounts[t] or 0) + 1
		end
		self.moduleCounts[m.id] = (self.moduleCounts[m.id] or 0) + 1
	end
	return p
end

function Layout:removePlacement(p)
	p.removed = true
	for _, c in ipairs(p.cells) do
		self.occ[cellKey(c.x, c.y, c.z)] = nil
		self.storeyCells[c.y] -= 1
	end
	self.cellsTotal -= #p.cells
	if p.kind == "module" then
		local m = byId[p.moduleId]
		if not isCorridorLikeCat(m.cat) then
			self.roomCells -= #p.cells
		end
		for t in pairs(m.tags) do
			self.tagCounts[t] = (self.tagCounts[t] or 0) - 1
		end
		self.moduleCounts[m.id] = (self.moduleCounts[m.id] or 0) - 1
	end
	local conns = table.clone(p.conns)
	for _, cid in ipairs(conns) do
		local c = self.connections[cid]
		c.removed = true
		local otherId = if c.a == p.id then c.b else c.a
		local other = self.placements[otherId]
		local idx = table.find(other.conns, cid)
		if idx then
			table.remove(other.conns, idx)
		end
		if other.kind == "module" then
			local sidx = if c.a == p.id then c.sb else c.sa
			other.sockUsed[sidx] = false
		end
	end
	p.conns = {}
end

function Layout:placementCeil(p): number
	if p.kind == "corridor" then
		return self.classById[p.cls].ceil
	end
	local m = byId[p.moduleId]
	return m.ceil or self.lv.roomCeil
end

function Layout:connect(pa, sa: number, pb, sb: number, kindA: string, wA: number, kindB: string, wB: number, cellA, dA: number)
	local ka = PRIORITY[kindA] or 1
	local kb = PRIORITY[kindB] or 1
	local kind = if ka >= kb then kindA else kindB
	local width = math.min(wA, wB)
	local height
	if kind == "door" or kind == "security" or kind == "cell" or kind == "secret" then
		height = 8.5
	elseif kind == "double" or kind == "blast" then
		height = 9.5
	else
		height = math.min(self:placementCeil(pa), self:placementCeil(pb))
	end
	if kind == "stair" then
		height = math.min(self:placementCeil(pa), self:placementCeil(pb), 10)
	end
	local c = {
		id = #self.connections + 1,
		a = pa.id, b = pb.id, sa = sa, sb = sb,
		kind = kind, width = width, height = height,
		cell = { x = cellA.x, y = cellA.y, z = cellA.z }, d = dA,
		removed = false,
	}
	table.insert(self.connections, c)
	table.insert(pa.conns, c.id)
	table.insert(pb.conns, c.id)
	if pa.kind == "module" and sa > 0 then
		pa.sockUsed[sa] = true
	end
	if pb.kind == "module" and sb > 0 then
		pb.sockUsed[sb] = true
	end
	return c
end

function Layout:connectedTo(pa, pb): boolean
	for _, cid in ipairs(pa.conns) do
		local c = self.connections[cid]
		if c.a == pb.id or c.b == pb.id then
			return true
		end
	end
	return false
end

function Layout:addFrontier(owner, x, y, z, d, kind, w, fwd, sock)
	table.insert(self.frontier, {
		owner = owner.id, x = x, y = y, z = z, d = d, kind = kind, w = w, fwd = fwd, sock = sock, tries = 0,
	})
end

function Layout:frontierValid(f): boolean
	local p = self.placements[f.owner]
	if p.removed then
		return false
	end
	if p.kind == "module" and p.sockUsed[f.sock] then
		return false
	end
	local dv = DIRS[f.d]
	return self:free(f.x + dv.x, f.y, f.z + dv.z)
end

function Layout:removeFrontierAt(i: number)
	local n = #self.frontier
	self.frontier[i] = self.frontier[n]
	self.frontier[n] = nil
end

function Layout:frontierWeight(f): number
	local p = self.placements[f.owner]
	local w
	if p.kind == "corridor" then
		w = if f.fwd then self.lv.forwardWeight else self.lv.sideWeight
	else
		w = self.lv.roomSocketWeight
	end
	local share = self.cellsTotal / self.lv.storeys
	if self.storeyCells[f.y] < share * 0.7 then
		w *= 1.6
	end
	return w
end

function Layout:pickFrontier(): number
	local n = #self.frontier
	if n == 0 then
		return 0
	end
	local lo = 1
	if self.rng:chance(self.lv.recentBias) then
		lo = math.max(1, n - 11)
	end
	local weights = {}
	for i = lo, n do
		table.insert(weights, self:frontierWeight(self.frontier[i]))
	end
	local k = self.rng:weightedIndex(weights)
	return lo + k - 1
end

-- module fitting ---------------------------------------------------------------------

function Layout:kindsCompatible(owner, fKind: string, sKind: string): boolean
	if owner.kind == "corridor" then
		return true
	end
	if SPECIAL[fKind] or SPECIAL[sKind] then
		return false
	end
	return true
end

function Layout:findFit(m, owner, cx, cy, cz, d, fKind, extra, wantY)
	local dv = DIRS[d]
	local tx, ty, tz = cx + dv.x, cy, cz + dv.z
	local need = opposite(d)
	local rots = self.rng:shuffle({ 0, 1, 2, 3 })
	for _, r in ipairs(rots) do
		local rd = m.rots[r]
		for _, s in ipairs(rd.sockets) do
			if s.d == need and self:kindsCompatible(owner, fKind, s.kind) then
				local ox, oy, oz = tx - s.x, ty - s.y, tz - s.z
				local ok = wantY == nil or oy == wantY
				if ok then
					for _, c in ipairs(rd.cells) do
						local wx, wy, wz = ox + c.x, oy + c.y, oz + c.z
						if (not self:free(wx, wy, wz)) or (extra ~= nil and extra[cellKey(wx, wy, wz)]) then
							ok = false
							break
						end
					end
				end
				if ok then
					return { rot = r, origin = { x = ox, y = oy, z = oz }, sock = s.index, sockKind = s.kind, sockW = s.w }
				end
			end
		end
	end
	return nil
end

function Layout:commitModule(m, fit, owner, f, label)
	local rd = m.rots[fit.rot]
	local o = fit.origin
	local cells = {}
	for _, c in ipairs(rd.cells) do
		table.insert(cells, { x = o.x + c.x, y = o.y + c.y, z = o.z + c.z })
	end
	local sockUsed = {}
	for _, s in ipairs(rd.sockets) do
		sockUsed[s.index] = false
	end
	local p = self:newPlacement("module", cells, {
		moduleId = m.id, rot = fit.rot, origin = { x = o.x, y = o.y, z = o.z }, sockUsed = sockUsed, label = label,
	})
	local ownerSock = if owner.kind == "module" then f.sock else 0
	self:connect(owner, ownerSock, p, fit.sock, f.kind, f.w, fit.sockKind, fit.sockW, { x = f.x, y = f.y, z = f.z }, f.d)
	for _, s in ipairs(rd.sockets) do
		if s.index ~= fit.sock then
			self:addFrontier(p, o.x + s.x, o.y + s.y, o.z + s.z, s.d, s.kind, s.w, false, s.index)
		end
	end
	return p
end

function Layout:chooseClass(owner, allowDuct: boolean?): string
	if owner.kind == "corridor" and self.rng:chance(self.lv.keepClassChance) then
		if allowDuct or self.classById[owner.cls].style ~= "duct" then
			return owner.cls
		end
	end
	local classes = self.lv.corridorClasses
	local weights = {}
	for _, c in ipairs(classes) do
		if c.style == "duct" and not allowDuct then
			table.insert(weights, 0)
		else
			table.insert(weights, c.weight)
		end
	end
	local idx = self.rng:weightedIndex(weights)
	return classes[idx].id
end

function Layout:layCorridor(owner, f, cells, cls: string)
	self.nextRun += 1
	local run = self.nextRun
	local cw = self.classById[cls].w
	local prev = nil
	local made = {}
	for i, c in ipairs(cells) do
		local p = self:newPlacement("corridor", { { x = c.x, y = c.y, z = c.z } }, { cls = cls, run = run, runIndex = i })
		if prev == nil then
			local ownerSock = if owner.kind == "module" then f.sock else 0
			self:connect(owner, ownerSock, p, 0, f.kind, f.w, "open", cw, { x = f.x, y = f.y, z = f.z }, f.d)
		else
			local pw = self.classById[prev.cls].w
			self:connect(prev, 0, p, 0, "open", pw, "open", cw, prev.cells[1], f.d)
		end
		table.insert(made, p)
		prev = p
	end
	local d = f.d
	for _, p in ipairs(made) do
		local c = p.cells[1]
		self:addFrontier(p, c.x, c.y, c.z, (d + 1) % 4, "open", cw, false, 0)
		self:addFrontier(p, c.x, c.y, c.z, (d + 3) % 4, "open", cw, false, 0)
	end
	local last = made[#made].cells[1]
	self:addFrontier(made[#made], last.x, last.y, last.z, d, "open", cw, true, 0)
	return made
end

function Layout:extendCorridor(owner, f, length: number?)
	if length == nil then
		length = self.rng:int(self.lv.runLength[1], self.lv.runLength[2])
	end
	local dv = DIRS[f.d]
	local cells = {}
	for i = 1, length :: number do
		local x, y, z = f.x + dv.x * i, f.y, f.z + dv.z * i
		if not self:free(x, y, z) then
			break
		end
		table.insert(cells, { x = x, y = y, z = z })
	end
	if #cells == 0 then
		return nil
	end
	local cls = self:chooseClass(owner)
	return self:layCorridor(owner, f, cells, cls)
end

function Layout:generalCandidates()
	local res = {}
	for _, m in ipairs(self.modules) do
		if (not m.requiredOnly) and (self.moduleCounts[m.id] or 0) < m.max then
			table.insert(res, m)
		end
	end
	return res
end

function Layout:placeGeneral(owner, f)
	local cands = self:generalCandidates()
	for _ = 1, 4 do
		if #cands == 0 then
			return nil
		end
		local weights = {}
		for _, m in ipairs(cands) do
			table.insert(weights, self:weightOf(m))
		end
		local m = cands[self.rng:weightedIndex(weights)]
		local fit = self:findFit(m, owner, f.x, f.y, f.z, f.d, f.kind, nil, nil)
		if fit ~= nil then
			return self:commitModule(m, fit, owner, f, nil)
		end
	end
	return nil
end

-- required scheduling -----------------------------------------------------------------

function Layout:requiredModules(tag: string)
	local res = {}
	for _, m in ipairs(self.modules) do
		if m.tags[tag] and (m.cat == "room" or m.cat == "stairs" or m.cat == "hall" or m.cat == "ladder") then
			if not (tag == "VerticalLink" and m.cat ~= "stairs") then
				table.insert(res, m)
			end
		end
	end
	return res
end

local function placementCenterXZ(origin, m, rot): (number, number)
	local sx, sz = ModuleRegistry.rotatedSize(m, rot)
	return origin.x + sx / 2, origin.z + sz / 2
end

function Layout:spacingOk(tag: string, fit, m, factor: number): boolean
	local sp = (self.cfg.spacing[tag] or 0) * factor
	if sp <= 0 then
		return true
	end
	local cx, cz = placementCenterXZ(fit.origin, m, fit.rot)
	for _, p in ipairs(self.placements) do
		if not p.removed and p.kind == "module" then
			local pm = byId[p.moduleId]
			if pm.tags[tag] then
				local px, pz = placementCenterXZ(p.origin, pm, p.rot)
				local dist = math.abs(px - cx) + math.abs(pz - cz) + math.abs(p.origin.y - fit.origin.y) * 4
				if dist < sp then
					return false
				end
			end
		end
	end
	return true
end

function Layout:nextLabel(tag: string?)
	if tag == "Containment" then
		return LABELS[(self.tagCounts.Containment or 0) + 1]
	end
	return nil
end

function Layout:tryRequiredAt(item, fidx: number, spacingFactor: number, allowStub: boolean)
	local f = self.frontier[fidx]
	if not self:frontierValid(f) then
		return nil
	end
	local owner = self.placements[f.owner]
	if item.tag == "Secret" and owner.kind ~= "corridor" then
		return nil
	end
	local weights = {}
	for _, m in ipairs(item.modules) do
		table.insert(weights, self:weightOf(m))
	end
	local m = item.modules[self.rng:weightedIndex(weights)]
	local fit = self:findFit(m, owner, f.x, f.y, f.z, f.d, f.kind, nil, nil)
	if fit ~= nil and self:spacingOk(item.tag, fit, m, spacingFactor) then
		return self:commitModule(m, fit, owner, f, self:nextLabel(item.tag))
	end
	if allowStub and owner.kind == "corridor" and item.tag ~= "Secret" then
		return self:tryWithStub(m, owner, f, item, spacingFactor)
	end
	return nil
end

function Layout:tryWithStub(m, owner, f, item, spacingFactor: number)
	local dv = DIRS[f.d]
	local stub = {}
	local extra = {}
	for i = 1, 4 do
		local x, y, z = f.x + dv.x * i, f.y, f.z + dv.z * i
		if not self:free(x, y, z) then
			return nil
		end
		table.insert(stub, { x = x, y = y, z = z })
		extra[cellKey(x, y, z)] = true
		if i >= 2 then
			local fit = self:findFit(m, owner, x, y, z, f.d, "open", extra, nil)
			if fit ~= nil and (item == nil or self:spacingOk(item.tag, fit, m, spacingFactor)) then
				local made = self:layCorridor(owner, f, stub, self:chooseClass(owner))
				local last = made[#made]
				local nf = { x = x, y = y, z = z, d = f.d, kind = "open", w = self.classById[last.cls].w, sock = 0 }
				return self:commitModule(m, fit, last, nf, if item then self:nextLabel(item.tag) else nil)
			end
		end
	end
	return nil
end

function Layout:buildRequiredItems()
	local items = {}
	local counts = self.cfg.counts
	for _, tag in ipairs(REQUIRED_ORDER) do
		local mods = self:requiredModules(tag)
		local n = counts[tag] or 0
		if n > 0 and #mods == 0 then
			table.insert(self.log, "no modules for required tag " .. tag)
		end
		if #mods > 0 then
			for k = 1, n do
				table.insert(items, { tag = tag, k = k, modules = mods, fails = 0, threshold = 0 })
			end
		end
	end
	local vertical, rest = {}, {}
	for _, it in ipairs(items) do
		if it.tag == "VerticalLink" then
			table.insert(vertical, it)
		else
			table.insert(rest, it)
		end
	end
	self.rng:shuffle(rest)
	local target = self.cfg.targetCells
	for i, it in ipairs(vertical) do
		it.threshold = math.floor(target * (0.05 + 0.4 * (i - 0.5) / math.max(1, #vertical)))
	end
	for i, it in ipairs(rest) do
		it.threshold = math.floor(target * (0.04 + 0.86 * (i - 0.5) / math.max(1, #rest)))
	end
	local res = {}
	for _, it in ipairs(vertical) do
		table.insert(res, it)
	end
	for _, it in ipairs(rest) do
		table.insert(res, it)
	end
	return res
end

function Layout:itemSatisfied(item): boolean
	return (self.tagCounts[item.tag] or 0) >= item.k
end

-- phases ----------------------------------------------------------------------------------

function Layout:placeStart()
	local starts = {}
	for _, m in ipairs(self.modules) do
		if m.cat == "start" then
			table.insert(starts, m)
		end
	end
	assert(#starts > 0, "level has no start module: " .. self.lv.id)
	local m = starts[self.rng:int(1, #starts)]
	local r = self.rng:int(0, 3)
	local rd = m.rots[r]
	local sy = self.lv.startStorey
	local w, d = 0, 0
	for _, c in ipairs(rd.cells) do
		w = math.max(w, c.x + 1)
		d = math.max(d, c.z + 1)
	end
	local ox, oz = -(w // 2), -(d // 2)
	local cells = {}
	for _, c in ipairs(rd.cells) do
		table.insert(cells, { x = ox + c.x, y = sy + c.y, z = oz + c.z })
	end
	local sockUsed = {}
	for _, s in ipairs(rd.sockets) do
		sockUsed[s.index] = false
	end
	local p = self:newPlacement("module", cells, {
		moduleId = m.id, rot = r, origin = { x = ox, y = sy, z = oz }, sockUsed = sockUsed,
	})
	for _, s in ipairs(rd.sockets) do
		self:addFrontier(p, ox + s.x, sy + s.y, oz + s.z, s.d, s.kind, s.w, false, s.index)
	end
	self.start = p
	return p
end

function Layout:grow(items)
	local target = self.cfg.targetCells
	local maxIter = target * self.cfg.retry.growthIterationsPerCell
	local it = 0
	while self.cellsTotal < target and it < maxIter and #self.frontier > 0 do
		it += 1
		local fidx = self:pickFrontier()
		local f = self.frontier[fidx]
		if not self:frontierValid(f) then
			self:removeFrontierAt(fidx)
			continue
		end
		local placed = false
		for _, item in ipairs(items) do
			if (not self:itemSatisfied(item)) and item.threshold <= self.cellsTotal then
				local factor = 0.85 ^ math.floor(item.fails / 15)
				local tries = { fidx }
				for _ = 1, 3 do
					table.insert(tries, self.rng:int(1, #self.frontier))
				end
				for _, ti in ipairs(tries) do
					local p = self:tryRequiredAt(item, ti, factor, false)
					if p ~= nil then
						placed = true
						break
					end
				end
				if not placed then
					item.fails += 1
				end
				break
			end
		end
		if placed then
			continue
		end
		f = if fidx <= #self.frontier then self.frontier[fidx] else nil
		if f == nil or not self:frontierValid(f) then
			continue
		end
		local owner = self.placements[f.owner]
		local result = nil
		if owner.kind == "corridor" then
			local pExtend
			if f.fwd then
				pExtend = 0.82
			else
				local ratio = self.roomCells / math.max(1, self.cellsTotal)
				local pRoom = math.min(0.85, math.max(0.15, 0.45 + (self.lv.roomCellRatio - ratio) * 2.5))
				pExtend = 1 - pRoom
			end
			if self.rng:chance(pExtend) then
				result = self:extendCorridor(owner, f, nil)
			else
				result = self:placeGeneral(owner, f)
			end
		else
			local m = byId[owner.moduleId]
			local pCorr = if isCorridorLikeCat(m.cat) then 0.92 else self.lv.corridorFromRoomChance
			if self.rng:chance(pCorr) then
				result = self:extendCorridor(owner, f, nil)
			else
				result = self:placeGeneral(owner, f)
			end
		end
		if result == nil then
			f.tries += 1
			if f.tries >= 3 then
				for j = 1, #self.frontier do
					if self.frontier[j] == f then
						self:removeFrontierAt(j)
						break
					end
				end
			end
		end
	end
	return it
end

function Layout:purgeFrontier()
	local i = 1
	while i <= #self.frontier do
		if not self:frontierValid(self.frontier[i]) then
			self:removeFrontierAt(i)
		else
			i += 1
		end
	end
end

function Layout:graphDistances(srcId: number)
	local dist = { [srcId] = 0 }
	local queue = { srcId }
	local qi = 1
	while qi <= #queue do
		local pid = queue[qi]
		qi += 1
		local p = self.placements[pid]
		for _, cid in ipairs(p.conns) do
			local c = self.connections[cid]
			if c.kind ~= "secret" then
				local o = if c.a == pid then c.b else c.a
				if dist[o] == nil then
					dist[o] = dist[pid] + 1
					table.insert(queue, o)
				end
			end
		end
	end
	return dist
end

function Layout:placeExit(): boolean
	local m = nil
	for _, mm in ipairs(self.modules) do
		if mm.cat == "exit" then
			m = mm
			break
		end
	end
	if m == nil then
		return false
	end
	self:purgeFrontier()
	local dist = self:graphDistances(self.start.id)
	local cands = {}
	for i, f in ipairs(self.frontier) do
		local owner = self.placements[f.owner]
		if owner.kind == "corridor" then
			table.insert(cands, { d = dist[owner.id] or 0, i = i })
		end
	end
	table.sort(cands, function(a, b)
		if a.d ~= b.d then
			return a.d > b.d
		end
		return a.i < b.i
	end)
	local limit = math.min(80, #cands)
	for ci = 1, limit do
		local f = self.frontier[cands[ci].i]
		local owner = self.placements[f.owner]
		local fit = self:findFit(m, owner, f.x, f.y, f.z, f.d, f.kind, nil, nil)
		if fit ~= nil then
			self.exit = self:commitModule(m, fit, owner, f, nil)
			return true
		end
	end
	for ci = 1, limit do
		local i = cands[ci].i
		if i <= #self.frontier then
			local f = self.frontier[i]
			if self:frontierValid(f) then
				local owner = self.placements[f.owner]
				local p = self:tryWithStub(m, owner, f, nil, 0)
				if p ~= nil then
					self.exit = p
					return true
				end
			end
		end
	end
	return false
end

function Layout:repairRequired(items)
	local missing = {}
	local passes = { { 0.7, false }, { 0.4, true }, { 0.0, true } }
	for _, item in ipairs(items) do
		if not self:itemSatisfied(item) then
			local ok = false
			for _, pass in ipairs(passes) do
				self:purgeFrontier()
				local order = {}
				for i = 1, #self.frontier do
					table.insert(order, i)
				end
				self.rng:shuffle(order)
				local tries = 0
				for _, fi in ipairs(order) do
					if fi <= #self.frontier then
						tries += 1
						if tries > self.cfg.retry.repairTriesPerItem then
							break
						end
						local p = self:tryRequiredAt(item, fi, pass[1], pass[2])
						if p ~= nil then
							ok = true
							break
						end
					end
				end
				if ok then
					break
				end
			end
			if not ok then
				table.insert(missing, item.tag)
			end
		end
	end
	return missing
end

function Layout:socketFrontier(p, s)
	return {
		owner = p.id, x = p.origin.x + s.x, y = p.origin.y + s.y, z = p.origin.z + s.z,
		d = s.d, kind = s.kind, w = s.w, sock = s.index, fwd = false, tries = 0,
	}
end

function Layout:connectVerticalEnds()
	local list = table.clone(self.placements)
	for _, p in ipairs(list) do
		if not p.removed and p.kind == "module" then
			local m = byId[p.moduleId]
			if m.tags.VerticalLink or m.tags.VerticalLinkLadder then
				for _, s in ipairs(m.rots[p.rot].sockets) do
					if not p.sockUsed[s.index] then
						local f = self:socketFrontier(p, s)
						if self:frontierValid(f) then
							self:extendCorridor(p, f, self.rng:int(2, 5))
						end
					end
				end
			end
		end
	end
end

-- Can placement p open a connection at its cell (x,y,z) towards d? -> sockIndex, kind, width
function Layout:potentialSocket(p, x, y, z, d)
	if p.kind == "corridor" then
		return { 0, "open", self.classById[p.cls].w }
	end
	local m = byId[p.moduleId]
	for _, s in ipairs(m.rots[p.rot].sockets) do
		if not p.sockUsed[s.index] then
			if s.d == d and p.origin.x + s.x == x and p.origin.y + s.y == y and p.origin.z + s.z == z then
				return { s.index, s.kind, s.w }
			end
		end
	end
	return nil
end

function Layout:adjacencyLoops(): number
	local made = 0
	local cands = {}
	for _, p in ipairs(self.placements) do
		if not p.removed then
			for _, c in ipairs(p.cells) do
				for d = 0, 3 do
					local dv = DIRS[d]
					local qid = self.occ[cellKey(c.x + dv.x, c.y, c.z + dv.z)]
					if qid ~= nil and qid ~= p.id and qid > p.id then
						table.insert(cands, { p.id, c.x, c.y, c.z, d, qid })
					end
				end
			end
		end
	end
	self.rng:shuffle(cands)
	local adjCfg = self.lv.adjacencyLoop
	for _, cand in ipairs(cands) do
		local pid, x, y, z, d, qid = cand[1], cand[2], cand[3], cand[4], cand[5], cand[6]
		local p = self.placements[pid]
		local q = self.placements[qid]
		if p.removed or q.removed or self:connectedTo(p, q) then
			continue
		end
		local sp = self:potentialSocket(p, x, y, z, d)
		local dv = DIRS[d]
		local sq = self:potentialSocket(q, x + dv.x, y, z + dv.z, opposite(d))
		if sp == nil or sq == nil then
			continue
		end
		local prob
		if p.kind ~= "corridor" and q.kind ~= "corridor" then
			if SPECIAL[sp[2]] or SPECIAL[sq[2]] then
				continue
			end
			prob = adjCfg.rr
		elseif p.kind == "corridor" and q.kind == "corridor" then
			if #p.conns <= 1 or #q.conns <= 1 then
				prob = 0.9
			else
				prob = adjCfg.cc
			end
		else
			local cor = if p.kind == "corridor" then p else q
			if #cor.conns <= 1 then
				prob = 0.9
			else
				prob = adjCfg.cr
			end
			local modSock = if p.kind == "corridor" then sq else sp
			if modSock[2] == "secret" then
				continue
			end
		end
		if self.rng:chance(prob) then
			self:connect(p, sp[1], q, sq[1], sp[2], sp[3], sq[2], sq[3], { x = x, y = y, z = z }, d)
			made += 1
		end
	end
	return made
end

function Layout:bridgeFrom(f, minDist: number, maxLen: number)
	local owner = self.placements[f.owner]
	local dist = self:graphDistances(owner.id)
	local dv0 = DIRS[f.d]
	local sx, sy, sz = f.x + dv0.x, f.y, f.z + dv0.z
	if not self:free(sx, sy, sz) then
		return nil
	end
	local startK = cellKey(sx, sy, sz)
	local prev = { [startK] = false }
	local pos = { [startK] = { x = sx, y = sy, z = sz } }
	local depth = { [startK] = 1 }
	local queue = { startK }
	local qi = 1
	local back = opposite(f.d)
	while qi <= #queue do
		local k = queue[qi]
		qi += 1
		local cp = pos[k]
		local dirs = self.rng:shuffle({ 0, 1, 2, 3 })
		for _, d in ipairs(dirs) do
			local dv = DIRS[d]
			local nx, nz = cp.x + dv.x, cp.z + dv.z
			local nk = cellKey(nx, cp.y, nz)
			local qid = self.occ[nk]
			if qid ~= nil then
				if qid == owner.id or (k == startK and d == back) then
					continue
				end
				local q = self.placements[qid]
				if (dist[qid] or 1000000) < minDist then
					continue
				end
				local sq = self:potentialSocket(q, nx, cp.y, nz, opposite(d))
				if sq == nil or SPECIAL[sq[2]] then
					continue
				end
				local path = {}
				local kk = k
				while kk do
					table.insert(path, 1, pos[kk])
					kk = prev[kk]
				end
				return { path = path, q = q, sq = sq, dLast = d }
			end
			if depth[k] >= maxLen then
				continue
			end
			if (not self:free(nx, cp.y, nz)) or prev[nk] ~= nil then
				continue
			end
			prev[nk] = k
			pos[nk] = { x = nx, y = cp.y, z = nz }
			depth[nk] = depth[k] + 1
			table.insert(queue, nk)
		end
	end
	return nil
end

function Layout:layPath(owner, f, res)
	local cls = self:chooseClass(owner, true)
	self.nextRun += 1
	local run = self.nextRun
	local cw = self.classById[cls].w
	local prev = nil
	local made = {}
	for i, c in ipairs(res.path) do
		local p = self:newPlacement("corridor", { { x = c.x, y = c.y, z = c.z } }, { cls = cls, run = run, runIndex = i })
		if prev == nil then
			local ownerSock = if owner.kind == "module" then f.sock else 0
			self:connect(owner, ownerSock, p, 0, f.kind, f.w, "open", cw, { x = f.x, y = f.y, z = f.z }, f.d)
		else
			local pc = prev.cells[1]
			local dd = 0
			for k = 0, 3 do
				if pc.x + DIRS[k].x == c.x and pc.z + DIRS[k].z == c.z then
					dd = k
				end
			end
			self:connect(prev, 0, p, 0, "open", cw, "open", cw, pc, dd)
		end
		table.insert(made, p)
		prev = p
	end
	local lastCell = res.path[#res.path]
	self:connect(prev, 0, res.q, res.sq[1], "open", cw, res.sq[2], res.sq[3], lastCell, res.dLast)
	return made
end

function Layout:bridgeLoops(needed: number): number
	local made = 0
	local tries = 0
	local maxTries = math.max(needed, 1) * self.cfg.retry.bridgeTriesPerLoop
	while made < needed and tries < maxTries do
		tries += 1
		self:purgeFrontier()
		if #self.frontier == 0 then
			break
		end
		local f = self.frontier[self.rng:int(1, #self.frontier)]
		local res = self:bridgeFrom(f, self.lv.minLoopGraphDist, self.lv.bridgeMaxLen)
		if res ~= nil then
			self:layPath(self.placements[f.owner], f, res)
			made += 1
		end
	end
	return made
end

function Layout:fixDeepBranches(): number
	local made = 0
	for _ = 1, 30 do
		local depth = LayoutGraph.leafDepths(self)
		local limit = self.lv.maxDeadEndDepth
		local deepSet = {}
		local any = false
		for pid, dd in pairs(depth) do
			if dd > limit then
				deepSet[pid] = true
				any = true
			end
		end
		if not any then
			break
		end
		self:purgeFrontier()
		local fis = {}
		for i, f in ipairs(self.frontier) do
			if deepSet[f.owner] then
				table.insert(fis, i)
			end
		end
		if #fis == 0 then
			break
		end
		self.rng:shuffle(fis)
		local ok = false
		for n = 1, math.min(12, #fis) do
			local fi = fis[n]
			if fi <= #self.frontier then
				local f = self.frontier[fi]
				if self:frontierValid(f) then
					local res = self:bridgeFrom(f, 4, self.lv.bridgeMaxLen + 3)
					if res ~= nil then
						self:layPath(self.placements[f.owner], f, res)
						made += 1
						ok = true
						break
					end
				end
			end
		end
		if not ok then
			break
		end
	end
	return made
end

function Layout:verticalLinks(y: number): number
	local links = 0
	for _, p in ipairs(self.placements) do
		if not p.removed and p.kind == "module" then
			local m = byId[p.moduleId]
			if m.tags.VerticalLink then
				local lo, hi = false, false
				for _, cid in ipairs(p.conns) do
					local c = self.connections[cid]
					if c.cell.y == y then
						lo = true
					end
					if c.cell.y == y + 1 then
						hi = true
					end
				end
				if lo and hi then
					links += 1
				end
			end
		end
	end
	return links
end

function Layout:finishVertical(p): boolean
	local m = byId[p.moduleId]
	for _, s in ipairs(m.rots[p.rot].sockets) do
		if not p.sockUsed[s.index] then
			local f = self:socketFrontier(p, s)
			if self:frontierValid(f) then
				self:extendCorridor(p, f, self.rng:int(2, 5))
			end
		end
	end
	for _, s in ipairs(m.rots[p.rot].sockets) do
		if not p.sockUsed[s.index] then
			return false
		end
	end
	return true
end

function Layout:repairVertical(): number
	local stairs = {}
	for _, m in ipairs(self.modules) do
		if m.cat == "stairs" then
			table.insert(stairs, m)
		end
	end
	if #stairs == 0 then
		return 0
	end
	local added = 0
	local need = self.cfg.validation.minVerticalLinksPerStorey
	for y = 0, self.lv.storeys - 2 do
		local tries = 0
		while self:verticalLinks(y) < need and tries < 300 do
			tries += 1
			self:purgeFrontier()
			local cands = {}
			for i, f in ipairs(self.frontier) do
				if (f.y == y or f.y == y + 1) and self.placements[f.owner].kind == "corridor" then
					table.insert(cands, i)
				end
			end
			if #cands == 0 then
				break
			end
			local f = self.frontier[cands[self.rng:int(1, #cands)]]
			local owner = self.placements[f.owner]
			local m = stairs[1]
			local fit = self:findFit(m, owner, f.x, f.y, f.z, f.d, f.kind, nil, y)
			if fit ~= nil then
				local p = self:commitModule(m, fit, owner, f, nil)
				if self:finishVertical(p) then
					added += 1
				else
					self:removePlacement(p)
				end
			end
		end
	end
	return added
end

-- Ladder shafts are only placed where both ends join the existing network (pure shortcuts)
function Layout:ladderLinks(count: number): number
	local ladder = nil
	for _, m in ipairs(self.modules) do
		if m.cat == "ladder" then
			ladder = m
			break
		end
	end
	if ladder == nil or count <= 0 then
		return 0
	end
	local made = 0
	local tries = 0
	while made < count and tries < 200 do
		tries += 1
		self:purgeFrontier()
		if #self.frontier == 0 then
			break
		end
		local f = self.frontier[self.rng:int(1, #self.frontier)]
		local owner = self.placements[f.owner]
		if owner.kind ~= "corridor" then
			continue
		end
		local fit = self:findFit(ladder, owner, f.x, f.y, f.z, f.d, f.kind, nil, nil)
		if fit == nil then
			continue
		end
		local other = nil
		for _, s in ipairs(ladder.rots[fit.rot].sockets) do
			if s.index ~= fit.sock then
				other = s
			end
		end
		local o = fit.origin
		local wx, wy, wz = o.x + other.x, o.y + other.y, o.z + other.z
		local dv = DIRS[other.d]
		local qid = self.occ[cellKey(wx + dv.x, wy, wz + dv.z)]
		if qid == nil then
			continue
		end
		local q = self.placements[qid]
		if q.kind ~= "corridor" or q.id == owner.id then
			continue
		end
		local p = self:commitModule(ladder, fit, owner, f, nil)
		self:connect(p, other.index, q, 0, other.kind, other.w, "open", self.classById[q.cls].w, { x = wx, y = wy, z = wz }, other.d)
		made += 1
	end
	return made
end

function Layout:trimDeadEnds()
	local kept, capped, removed = 0, 0, 0
	local first = true
	local closet = byId.closet_cap
	for _ = 1, 10000 do
		local dead = {}
		for _, p in ipairs(self.placements) do
			if not p.removed and p.kind == "corridor" and #p.conns <= 1 and not p.keep then
				table.insert(dead, p)
			end
		end
		if #dead == 0 then
			break
		end
		if first then
			self.rng:shuffle(dead)
			first = false
			for _, p in ipairs(dead) do
				if kept >= self.lv.maxDeadEnds then
					break
				end
				local c = p.cells[1]
				local dirs = self.rng:shuffle({ 0, 1, 2, 3 })
				local done = false
				for _, d in ipairs(dirs) do
					local f = { owner = p.id, x = c.x, y = c.y, z = c.z, d = d, kind = "open", w = self.classById[p.cls].w, sock = 0 }
					local dv = DIRS[d]
					if self:free(c.x + dv.x, c.y, c.z + dv.z) then
						local fit = self:findFit(closet, p, c.x, c.y, c.z, d, "open", nil, nil)
						if fit ~= nil then
							self:commitModule(closet, fit, p, f, nil)
							capped += 1
							done = true
							break
						end
					end
				end
				if not done then
					p.keep = true
					p.deadEndCap = true
				end
				kept += 1
			end
			continue
		end
		for _, p in ipairs(dead) do
			if not p.removed and #p.conns <= 1 then
				self:removePlacement(p)
				removed += 1
			end
		end
	end
	return kept, capped, removed
end

function Layout:run()
	local items = self:buildRequiredItems()
	self:placeStart()
	local iters = self:grow(items)
	self:connectVerticalEnds()
	local exitOk = self:placeExit()
	local missing = self:repairRequired(items)
	self:connectVerticalEnds()
	local vfix = self:repairVertical()
	local adj = self:adjacencyLoops()
	local loopsNow = LayoutGraph.cyclomatic(self)
	local need = math.max(0, self.cfg.loopTarget - loopsNow)
	local bridged = self:bridgeLoops(need)
	local ladders = self:ladderLinks(self.lv.storeys - 1 + self.rng:int(0, 2))
	local deepFixed = self:fixDeepBranches()
	local kept, capped, removed = self:trimDeadEnds()
	self.frontier = {}
	self.stats = {
		iterations = iters, exitPlaced = exitOk, missing = missing, adjacencyLoops = adj,
		bridges = bridged, deepFixes = deepFixed, deadEndsKept = kept, deadEndsCapped = capped,
		trimmed = removed, verticalFixes = vfix, ladders = ladders,
	}
	self:annotate()
	return self
end

-- annotation (no RNG on the layout stream; uses its own stream) ---------------------------

--[[
	Sectors: the grid is split into 3 x 3 blocks; letters are assigned in BFS discovery order
	from the start so the arrival area always gets the first letter of the level's list.
	Sector code format follows the design boards: "<Letter>-<levelSectorNumber>" (e.g. B-1, M-3).
	Room numbers: <Letter><storey><2-digit running number>, e.g. "B1-07".
]]
function Layout:annotate()
	local h = self.cfg.gridHalf
	local blockSize = math.ceil((2 * h) / 3)
	local function blockOf(c)
		local bx = math.clamp(math.floor((c.x + h) / blockSize), 0, 2)
		local bz = math.clamp(math.floor((c.z + h) / blockSize), 0, 2)
		return bz * 3 + bx
	end
	local dist = LayoutGraph.reach(self, self.start.id, true, nil, nil)
	local ordered = {}
	for _, p in ipairs(LayoutGraph.alive(self)) do
		table.insert(ordered, p)
	end
	table.sort(ordered, function(a, b)
		local da, db = dist[a.id] or 1e9, dist[b.id] or 1e9
		if da ~= db then
			return da < db
		end
		return a.id < b.id
	end)
	local letters = self.lv.sectorLetters
	local fallback = "ABCDEFGHJKLMNPRSTUVWXYZ"
	local blockLetter = {}
	local used = 0
	for _, p in ipairs(ordered) do
		local b = blockOf(p.cells[1])
		if blockLetter[b] == nil then
			used += 1
			blockLetter[b] = letters[used] or string.sub(fallback, used, used)
		end
	end
	local counters = {}
	local circuitCounters = {}
	for _, p in ipairs(ordered) do
		local letter = blockLetter[blockOf(p.cells[1])]
		p.sectorLetter = letter
		p.sectorId = letter .. "-" .. tostring(self.lv.sectorNumber)
		p.storey = p.cells[1].y
		for _, c in ipairs(p.cells) do
			p.storey = math.min(p.storey, c.y)
		end
		p.graphDistance = dist[p.id]
		if p.kind == "module" then
			local key = letter .. p.storey
			counters[key] = (counters[key] or 0) + 1
			p.roomNumber = string.format("%s%d-%02d", letter, p.storey + 1, counters[key])
			-- power circuits: each room is its own sub circuit of the sector feed
			circuitCounters[letter] = (circuitCounters[letter] or 0) + 1
			p.circuit = string.format("%s/R%02d", p.sectorId, circuitCounters[letter])
		else
			p.circuit = string.format("%s/MAIN", p.sectorId)
		end
	end
end

-- public API ---------------------------------------------------------------------------------

local LayoutGenerator = {}

-- Generates one layout attempt (no validation). Returns the Layout object.
function LayoutGenerator.generateAttempt(cfg, attempt: number)
	return Layout.new(cfg, attempt):run()
end

LayoutGenerator.Layout = Layout

return LayoutGenerator
