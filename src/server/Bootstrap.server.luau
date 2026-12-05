--[[
	LOCKDOWN :: Bootstrap (phase 1 test harness)

	Generates a level map on server start and offers the dev / test mode. This is NOT the
	final game flow (no menus, groups, teleports, spawn system). Players are placed on a
	temporary DevSpawn so the generated map can be walked and inspected.

	Configuration = attributes on this script's parent folder (ServerScriptService.LockdownServer):
	  AutoGenerate (bool, default true)   generate a map when the server starts
	  StartLevel   (string, "Arrival")    Arrival | Maintenance | Blackout | Illusion | Depths | Return
	  StartSeed    (string, "")           empty = random seed, digits = numeric seed, text = hashed
	  StartSize    (string, "Medium")     Small | Medium | Large | Huge
	  StartDifficulty (string, "Normal")  Easy | Normal | Hard | Nightmare
	  StartPlayers (number, 1)            1..4
	  Pathfinding  (bool, false)          run the optional PathfindingService check (warnings)
	  DebugEnabled (bool, false)          allow the dev panel in LIVE servers (Studio: always on)
	  DebugUserIds (string, "")           extra user ids for the dev panel in live servers
]]

local Players = game:GetService("Players")

local root = script.Parent
local MapGenerator = require(root:WaitForChild("MapGenerator"))
local DebugService = require(root:WaitForChild("DebugTools"):WaitForChild("DebugService"))

local function attr(name: string, default: any)
	local v = root:GetAttribute(name)
	if v == nil then
		return default
	end
	return v
end

-- temporary dev spawning: characters only load once a map exists
Players.CharacterAutoLoads = false

local function spawnPlayer(player: Player)
	if MapGenerator.getCurrent() == nil or player.Parent == nil then
		return
	end
	local ok, e = pcall(function()
		player:LoadCharacter()
	end)
	if not ok then
		warn("[LOCKDOWN] LoadCharacter failed: " .. tostring(e))
	end
end

local function hookPlayer(player: Player)
	player.CharacterAdded:Connect(function(char)
		local hum = char:WaitForChild("Humanoid", 10)
		if hum then
			hum.Died:Connect(function()
				task.delay(3, spawnPlayer, player)
			end)
		end
	end)
	spawnPlayer(player)
end

Players.PlayerAdded:Connect(hookPlayer)
for _, p in ipairs(Players:GetPlayers()) do
	task.spawn(hookPlayer, p)
end

local function onGenerated(report)
	if report.ok then
		for _, p in ipairs(Players:GetPlayers()) do
			task.spawn(spawnPlayer, p)
		end
	end
end

DebugService.init(root, MapGenerator, onGenerated)

if attr("AutoGenerate", true) then
	task.spawn(function()
		local seedText = tostring(attr("StartSeed", ""))
		local report = MapGenerator.generate({
			levelId = attr("StartLevel", "Arrival"),
			seed = if seedText ~= "" then seedText else nil,
			size = attr("StartSize", "Medium"),
			difficulty = attr("StartDifficulty", "Normal"),
			players = attr("StartPlayers", 1),
			pathfinding = attr("Pathfinding", false),
		})
		onGenerated(report)
		DebugService.broadcast(report)
	end)
end
