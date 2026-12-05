--[[
	LOCKDOWN :: ModuleRegistry
	Loads Data/ModuleCatalog.json and precomputes the four rotations of every module
	(cells + sockets in world-aligned, normalised offsets). Mirrors prepare_module() in
	tools/sim/layout_sim.py.

	Module fields (see docs/ROOM_TYPES.md):
	  id, type, cat ("start"|"exit"|"room"|"hall"|"stairs"|"ladder"|"corridorPiece"|"cap"),
	  tags (set), levels, size {x, storeys, z}, ceil, weight, max, requiredOnly,
	  loot / hide / craft slot counts, furnish (recipe id),
	  sockets (local, unrotated) and rots[0..3] = { cells = {...}, sockets = {...} }.
]]

local Catalog = require(script.Parent.Data.ModuleCatalog)
local Constants = require(script.Parent.Constants)

local ModuleRegistry = {}

local function rotXZ(x: number, z: number, r: number): (number, number)
	for _ = 1, r do
		x, z = -z, x
	end
	return x, z
end
ModuleRegistry.rotXZ = rotXZ

local function prepare(m)
	local sx, sy, sz = m.size[1], m.size[2], m.size[3]
	local cells = {}
	for y = 0, sy - 1 do
		for z = 0, sz - 1 do
			for x = 0, sx - 1 do
				table.insert(cells, { x = x, y = y, z = z })
			end
		end
	end
	local sockets = {}
	for i, s in ipairs(m.s) do
		local side = Constants.SIDE_INDEX[s[1]]
		assert(side ~= nil, "bad socket side in module " .. m.id)
		local idx = s[2]
		local kind = s[3]
		local storey = s[4] or 0
		local width = s[5] or Catalog.socketDefaults[kind]
		assert(width ~= nil, "unknown socket kind " .. tostring(kind) .. " in " .. m.id)
		local c
		if side == 0 then
			c = { sx - 1, storey, idx }
		elseif side == 1 then
			c = { idx, storey, sz - 1 }
		elseif side == 2 then
			c = { 0, storey, idx }
		else
			c = { idx, storey, 0 }
		end
		table.insert(sockets, { x = c[1], y = c[2], z = c[3], d = side, kind = kind, w = width, index = i })
	end
	local rots = {}
	for r = 0, 3 do
		local rc = {}
		local minx, minz = math.huge, math.huge
		for _, c in ipairs(cells) do
			local rx, rz = rotXZ(c.x, c.z, r)
			table.insert(rc, { x = rx, y = c.y, z = rz })
			minx = math.min(minx, rx)
			minz = math.min(minz, rz)
		end
		for _, c in ipairs(rc) do
			c.x -= minx
			c.z -= minz
		end
		local rs = {}
		for _, s in ipairs(sockets) do
			local rx, rz = rotXZ(s.x, s.z, r)
			table.insert(rs, {
				x = rx - minx, y = s.y, z = rz - minz, d = (s.d + r) % 4,
				kind = s.kind, w = s.w, index = s.index,
			})
		end
		rots[r] = { cells = rc, sockets = rs }
	end
	local tags = {}
	for _, t in ipairs(m.tags or {}) do
		tags[t] = true
	end
	local levels = {}
	for _, l in ipairs(m.levels) do
		levels[l] = true
	end
	return {
		id = m.id,
		type = m.type,
		cat = m.cat,
		tags = tags,
		tagList = m.tags or {},
		levels = levels,
		levelList = m.levels,
		size = { x = sx, y = sy, z = sz },
		sizeArray = m.size,
		ceil = m.ceil,
		weight = m.weight or 1.0,
		max = m.max or 999,
		requiredOnly = m.req == "only",
		loot = m.loot or 0,
		hide = m.hide or 0,
		craft = m.craft or 0,
		furnish = m.furnish or "none",
		sockets = sockets,
		rots = rots,
		cellCount = #cells,
	}
end

local modules = {}
local byId = {}
for _, raw in ipairs(Catalog.modules) do
	local m = prepare(raw)
	assert(byId[m.id] == nil, "duplicate module id " .. m.id)
	table.insert(modules, m)
	byId[m.id] = m
end

ModuleRegistry.modules = modules
ModuleRegistry.byId = byId
ModuleRegistry.socketDefaults = Catalog.socketDefaults

function ModuleRegistry.get(id: string)
	return byId[id]
end

-- Modules usable in a level, in catalog order (order matters for determinism)
function ModuleRegistry.forLevel(levelId: string)
	local res = {}
	for _, m in ipairs(modules) do
		if m.levels[levelId] then
			table.insert(res, m)
		end
	end
	return res
end

-- Footprint size in cells after rotation (x, z)
function ModuleRegistry.rotatedSize(m, rot: number): (number, number)
	if rot % 2 == 0 then
		return m.size.x, m.size.z
	end
	return m.size.z, m.size.x
end

return ModuleRegistry
