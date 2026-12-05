--[[
	LOCKDOWN :: LayoutGraph
	Pure graph analysis on an abstract layout (no Roblox instances).
	Nodes = placements (rooms + corridor cells), edges = connections (doorways / openings).
	Mirrors the graph section of tools/sim/layout_sim.py.
]]

local LayoutGraph = {}

function LayoutGraph.alive(layout)
	local res = {}
	for _, p in ipairs(layout.placements) do
		if not p.removed then
			table.insert(res, p)
		end
	end
	return res
end

function LayoutGraph.edges(layout, includeSecret: boolean)
	local res = {}
	for _, c in ipairs(layout.connections) do
		if not c.removed and (includeSecret or c.kind ~= "secret") then
			table.insert(res, c)
		end
	end
	return res
end

-- adjacency lists keyed by placement id; order follows connection order (deterministic)
function LayoutGraph.adjacency(layout, includeSecret: boolean, edgeFilter: ((any) -> boolean)?)
	local adj = {}
	for _, c in ipairs(LayoutGraph.edges(layout, includeSecret)) do
		if edgeFilter == nil or edgeFilter(c) then
			adj[c.a] = adj[c.a] or {}
			adj[c.b] = adj[c.b] or {}
			table.insert(adj[c.a], c.b)
			table.insert(adj[c.b], c.a)
		end
	end
	return adj
end

-- BFS distances from src. nodeFilter(id) == false means the node can be reached but not passed through.
function LayoutGraph.reach(layout, src: number, includeSecret: boolean, edgeFilter: ((any) -> boolean)?, nodeFilter: ((number) -> boolean)?)
	local adj = LayoutGraph.adjacency(layout, includeSecret, edgeFilter)
	local seen = { [src] = 0 }
	local q = { src }
	local qi = 1
	while qi <= #q do
		local u = q[qi]
		qi += 1
		if nodeFilter ~= nil and u ~= src and not nodeFilter(u) then
			continue
		end
		for _, v in ipairs(adj[u] or {}) do
			if seen[v] == nil then
				seen[v] = seen[u] + 1
				table.insert(q, v)
			end
		end
	end
	return seen
end

function LayoutGraph.components(layout, includeSecret: boolean)
	local adj = LayoutGraph.adjacency(layout, includeSecret, nil)
	local seen = {}
	local comps = {}
	for _, p in ipairs(LayoutGraph.alive(layout)) do
		if not seen[p.id] then
			local comp = { p.id }
			seen[p.id] = true
			local qi = 1
			while qi <= #comp do
				local u = comp[qi]
				qi += 1
				for _, v in ipairs(adj[u] or {}) do
					if not seen[v] then
						seen[v] = true
						table.insert(comp, v)
					end
				end
			end
			table.insert(comps, comp)
		end
	end
	return comps
end

-- Number of independent loops (cyclomatic number E - V + C), secret doors excluded
function LayoutGraph.cyclomatic(layout): number
	local v = #LayoutGraph.alive(layout)
	local e = #LayoutGraph.edges(layout, false)
	local c = #LayoutGraph.components(layout, false)
	return e - v + c
end

--[[
	Distance of every node from the "cyclic core" (nodes that survive iterative removal of
	leaves). A room hanging off a corridor that is part of a loop has depth 1. Large depths
	mean long branches without an alternative way out (bad for future chases).
]]
function LayoutGraph.leafDepths(layout)
	local adj = LayoutGraph.adjacency(layout, false, nil)
	local alive = LayoutGraph.alive(layout)
	local deg = {}
	for _, p in ipairs(alive) do
		deg[p.id] = #(adj[p.id] or {})
	end
	local removed = {}
	local order = {}
	local queue = {}
	for _, p in ipairs(alive) do
		if deg[p.id] <= 1 then
			table.insert(queue, p.id)
		end
	end
	local qi = 1
	while qi <= #queue do
		local u = queue[qi]
		qi += 1
		if not removed[u] then
			removed[u] = true
			table.insert(order, u)
			for _, v in ipairs(adj[u] or {}) do
				if not removed[v] then
					deg[v] -= 1
					if deg[v] == 1 then
						table.insert(queue, v)
					end
				end
			end
		end
	end
	local depth = {}
	local q = {}
	for _, p in ipairs(alive) do
		if not removed[p.id] then
			depth[p.id] = 0
			table.insert(q, p.id)
		end
	end
	if #q == 0 and #order > 0 then
		depth[order[#order]] = 0
		q = { order[#order] }
	end
	qi = 1
	while qi <= #q do
		local u = q[qi]
		qi += 1
		for _, v in ipairs(adj[u] or {}) do
			if depth[v] == nil then
				depth[v] = depth[u] + 1
				table.insert(q, v)
			end
		end
	end
	return depth
end

return LayoutGraph
