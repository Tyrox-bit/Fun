--[[
	LOCKDOWN :: DebugService (server)
	Simple dev / test mode for phase 1. NOT a final admin panel.

	Permission is decided ONLY on the server:
	  * always in Roblox Studio (RunService:IsStudio())
	  * in live servers only if LockdownServer has attribute DebugEnabled = true AND the player is
	    the place owner (user place), rank >= 254 in the owning group, or listed in the
	    attribute DebugUserIds ("123,456").
	The client can only ask; every request is re-checked here.

	Remotes (ReplicatedStorage.LockdownRemotes):
	  DebugRequest (RemoteFunction)  action, payload -> result
	  DebugReport  (RemoteEvent)     server -> allowed clients after each generation
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local MapConfiguration = require(Shared.MapConfiguration)
local Tags = require(Shared.Tags)
local Defaults = require(Shared.Data.GenerationDefaults)
local Constants = require(Shared.Constants)

local DebugService = {}

local config: Instance = nil
local generator = nil
local onGenerated = nil
local lastRequest = {}

local function allowed(player: Player): boolean
	if RunService:IsStudio() then
		return true
	end
	if config == nil or config:GetAttribute("DebugEnabled") ~= true then
		return false
	end
	local ids = tostring(config:GetAttribute("DebugUserIds") or "")
	for id in string.gmatch(ids, "%d+") do
		if tonumber(id) == player.UserId then
			return true
		end
	end
	if game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId then
		return true
	end
	if game.CreatorType == Enum.CreatorType.Group then
		local ok, rank = pcall(function()
			return player:GetRankInGroup(game.CreatorId)
		end)
		if ok and rank >= 254 then
			return true
		end
	end
	return false
end
DebugService.allowed = allowed

-- RemoteFunction-safe copy: no Instances, string keys for non-array tables, bounded depth
local function sanitize(v, depth: number?)
	local d = depth or 0
	local t = typeof(v)
	if t == "table" then
		if d > 6 then
			return "<depth>"
		end
		local n = #v
		local isArray = true
		local count = 0
		for k in pairs(v) do
			count += 1
			if type(k) ~= "number" or k < 1 or k > n or k % 1 ~= 0 then
				isArray = false
			end
		end
		local out = {}
		if isArray and count == n then
			for i = 1, n do
				out[i] = sanitize(v[i], d + 1)
			end
		else
			for k, val in pairs(v) do
				out[tostring(k)] = sanitize(val, d + 1)
			end
		end
		return out
	elseif t == "number" or t == "string" or t == "boolean" or t == "nil" then
		return v
	end
	return tostring(v)
end

local function summary()
	local cur = generator.getCurrent()
	return sanitize({
		busy = generator.isBusy(),
		report = generator.getLastReport(),
		hasMap = cur ~= nil,
	})
end

local function markerCF(markerType: string, filter)
	for _, att in ipairs(CollectionService:GetTagged(markerType)) do
		if att:IsA("Attachment") and (filter == nil or filter(att)) then
			return att.WorldCFrame
		end
	end
	return nil
end

local function teleport(player: Player, target: string)
	local char = player.Character
	local root = char and char:FindFirstChild("HumanoidRootPart")
	if root == nil then
		return false, "no character"
	end
	local cf
	if target == "entry" then
		cf = markerCF("DevSpawn") or markerCF("LevelEntry")
	elseif target == "exit" then
		cf = markerCF("ExitPoint")
	elseif string.sub(target, 1, 5) == "cell:" then
		local label = string.sub(target, 6, 6)
		cf = markerCF("ContainmentCell", function(a)
			return a:GetAttribute(Tags.Attr.ContainmentLabel) == label
		end)
	elseif string.sub(target, 1, 5) == "safe:" then
		local list = CollectionService:GetTagged("SafeRoomCandidate")
		table.sort(list, function(a, b)
			return (a:GetAttribute("RoomId") or 0) < (b:GetAttribute("RoomId") or 0)
		end)
		local idx = tonumber(string.sub(target, 6)) or 1
		if #list > 0 then
			cf = list[(idx - 1) % #list + 1].WorldCFrame
		end
	elseif target == "random" then
		local list = CollectionService:GetTagged("PatrolNode")
		if #list > 0 then
			cf = list[math.random(1, #list)].WorldCFrame
		end
	end
	if cf == nil then
		return false, "target not found: " .. target
	end
	-- StreamingEnabled: make sure the destination is streamed in before moving the character
	pcall(function()
		player:RequestStreamAroundAsync(cf.Position, 5)
	end)
	char:PivotTo(CFrame.new(cf.Position + Vector3.new(0, 4, 0)))
	return true
end

local function validLevel(id)
	return table.find(Constants.LEVEL_ORDER, id) ~= nil
end

local function handle(player: Player, action: string, payload)
	if not allowed(player) then
		return { ok = false, error = "not allowed" }
	end
	payload = if type(payload) == "table" then payload else {}
	if action == "state" then
		local levels = {}
		for _, id in ipairs(Constants.LEVEL_ORDER) do
			table.insert(levels, { id = id, name = MapConfiguration.getLevel(id).displayName })
		end
		local sizes, diffs = {}, {}
		for k in pairs(Defaults.sizes) do
			table.insert(sizes, k)
		end
		for k in pairs(Defaults.difficulties) do
			table.insert(diffs, k)
		end
		table.sort(sizes, function(a, b)
			return Defaults.sizes[a] < Defaults.sizes[b]
		end)
		table.sort(diffs, function(a, b)
			return Defaults.difficulties[a].safeRooms > Defaults.difficulties[b].safeRooms
		end)
		return { ok = true, allowed = true, levels = levels, sizes = sizes, difficulties = diffs, state = summary() }
	elseif action == "generate" then
		local now = os.clock()
		if generator.isBusy() then
			return { ok = false, error = "generation already running" }
		end
		if lastRequest[player] and now - lastRequest[player] < 2 then
			return { ok = false, error = "too many requests" }
		end
		lastRequest[player] = now
		local levelId = if validLevel(payload.levelId) then payload.levelId else "Arrival"
		local size = if Defaults.sizes[payload.size] then payload.size else Defaults.defaultSize
		local diff = if Defaults.difficulties[payload.difficulty] then payload.difficulty else Defaults.defaultDifficulty
		local players = math.clamp(math.floor(tonumber(payload.players) or 1), 1, 4)
		local seed = payload.seed
		if type(seed) == "string" then
			seed = string.sub(seed, 1, 24)
			if seed == "" then
				seed = nil
			end
		elseif type(seed) ~= "number" then
			seed = nil
		end
		task.spawn(function()
			local report = generator.generate({
				levelId = levelId, seed = seed, size = size, difficulty = diff, players = players,
				pathfinding = payload.pathfinding == true,
			})
			if onGenerated then
				onGenerated(report)
			end
			DebugService.broadcast(report)
		end)
		return { ok = true, started = true }
	elseif action == "teleport" then
		local ok, e = teleport(player, tostring(payload.target or "entry"))
		return { ok = ok, error = e }
	end
	return { ok = false, error = "unknown action" }
end

function DebugService.broadcast(report)
	local remotes = ReplicatedStorage:FindFirstChild("LockdownRemotes")
	if remotes == nil then
		return
	end
	local clean = sanitize(report)
	for _, plr in ipairs(Players:GetPlayers()) do
		if allowed(plr) then
			remotes.DebugReport:FireClient(plr, clean)
		end
	end
end

function DebugService.init(configInstance: Instance, mapGenerator, generatedCallback)
	config = configInstance
	generator = mapGenerator
	onGenerated = generatedCallback
	local remotes = ReplicatedStorage:FindFirstChild("LockdownRemotes")
	if remotes == nil then
		remotes = Instance.new("Folder")
		remotes.Name = "LockdownRemotes"
		remotes.Parent = ReplicatedStorage
	end
	local rf = remotes:FindFirstChild("DebugRequest") or Instance.new("RemoteFunction")
	rf.Name = "DebugRequest"
	rf.Parent = remotes
	local re = remotes:FindFirstChild("DebugReport") or Instance.new("RemoteEvent")
	re.Name = "DebugReport"
	re.Parent = remotes
	rf.OnServerInvoke = function(player, action, payload)
		local ok, res = pcall(handle, player, tostring(action), payload)
		if not ok then
			return { ok = false, error = tostring(res) }
		end
		return res
	end
	Players.PlayerRemoving:Connect(function(p)
		lastRequest[p] = nil
	end)
end

return DebugService
