-- ObjectiveMarkerController: a diamond on screen that shows where the current goal is
-- (concept sheet legend: "Ziel / Auftrag"), with the distance in metres. Off screen or
-- behind you it sits at the screen edge and points the way.
--
-- Targets per goal: interactables with the given ObjectKey (only ones whose prompt is
-- enabled, the nearest wins) or a fixed spot. Search tasks (fuses, keys) deliberately get
-- no marker - finding them is the game. Setting "objectiveMarker" turns it off.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local SessionState = require(ReplicatedStorage:WaitForChild("Shared"):WaitForChild("SessionState"))

local Components = require(script.Parent.Parent.UI.Components)
local Theme = require(script.Parent.Parent.UI.Theme)

local ObjectiveMarkerController = {}

local STUDS_PER_METRE = 3.57 -- a 5 stud character is about 1.8 m
local HIDE_CLOSER_THAN = 7 -- the interaction prompt takes over

-- goal -> { ids = { InteractId, ... }, objects = { ObjectKey, ... }, spot = Vector3 }
local TARGETS: { [string]: { ids: { string }?, objects: { string }?, spot: Vector3? } } = {
	-- chapter 1, Relay Station 07
	OBJECTIVE_CHECK_GATEHOUSE = { objects = { "OBJECT_FAX" } },
	OBJECTIVE_REACH_CONTROL = { ids = { "c1_terminal" } },
	OBJECTIVE_POWER = { objects = { "OBJECT_BREAKER", "OBJECT_GENERATOR" } },
	OBJECTIVE_RELAY_B = { ids = { "c1_relay_b" } },
	OBJECTIVE_CORE = { ids = { "c1_core" } },
	OBJECTIVE_ANTENNA = { objects = { "OBJECT_ANTENNA" } },
	-- chapter 2, Dam 03
	OBJ_C2_CREW = { spot = Vector3.new(-65, 0, 70) },
	OBJ_C2_TURBINES = { objects = { "OBJECT_GENERATOR" } },
	OBJ_C2_CREST = { spot = Vector3.new(132, 44, -10) },
	OBJ_C2_CREST_RAMP = { spot = Vector3.new(132, 44, -10) },
	OBJ_C2_SPILLWAY = { objects = { "OBJECT_SPILLWAY" } },
	OBJ_C2_UPLINK = { objects = { "OBJECT_UPLINK" } },
	OBJ_C2_UPLINK_HOLD = { objects = { "OBJECT_UPLINK" } },
	-- chapter 3, chapel
	OBJ_C3_CHAPEL = { spot = Vector3.new(0, 0, 10) },
	OBJ_C3_ALTAR = { objects = { "OBJECT_ALTAR" } },
	OBJ_C3_ARCHIVE = { spot = Vector3.new(48, 0, -20) },
	OBJ_C3_TAPES = { objects = { "OBJECT_DECK" } },
	OBJ_C3_OPERATOR = { spot = Vector3.new(85, 0, -75) },
	OBJ_C3_RECORDER = { objects = { "OBJECT_RELAY_RECORDER" } },
	OBJ_C3_BELL = { objects = { "OBJECT_BELL" } },
	-- chapter 4, mine
	OBJ_C4_GATE = { objects = { "OBJECT_GATE_LEVER" } },
	OBJ_C4_TRANSFORMER = { spot = Vector3.new(0, 0, -240) },
	OBJ_C4_BLAST = { objects = { "OBJECT_BLAST_OVERRIDE" } },
	OBJ_C4_GATHER = { objects = { "OBJECT_ARRAY_CORE" } },
	-- survival
	SV_TASK_GENERATORS = { objects = { "OBJECT_GENERATOR" } },
	SV_TASK_STATIONS = { objects = { "OBJECT_STATION" } },
	SV_TASK_UPLINK = { objects = { "OBJECT_UPLINK" } },
	SV_OBJ_DAM_RELAY = { ids = { "dam_relay" } },
	SV_OBJ_CHURCH_RELAY = { ids = { "church_relay" } },
	SV_OBJ_MINE_RELAY = { ids = { "mine_relay" } },
	SV_EVAC = { ids = { "c1_antenna" } },
	SV_EVAC_DAM = { ids = { "dam_extract" } },
	SV_EVAC_CHURCH = { ids = { "church_extract" } },
	SV_EVAC_MINE = { ids = { "mine_extract" } },
}
ObjectiveMarkerController.Targets = TARGETS

local player = Players.LocalPlayer
local settings = nil
local marker: Frame
local distanceLabel: TextLabel
local arrow: TextLabel
local current: Vector3? = nil

local function positionOf(instance: Instance): Vector3?
	if instance:IsA("BasePart") then
		return instance.Position
	elseif instance:IsA("Model") then
		return instance:GetPivot().Position
	elseif instance:IsA("Attachment") then
		return instance.WorldPosition
	end
	return nil
end

local function promptEnabled(instance: Instance): boolean
	local prompt = instance:FindFirstChildWhichIsA("ProximityPrompt", true)
	return prompt == nil or prompt.Enabled
end

-- Nearest valid target for the current goal (nil = no marker).
function ObjectiveMarkerController.Resolve(goal: string?, from: Vector3): Vector3?
	local entry = goal and TARGETS[goal]
	if not entry then
		return nil
	end
	if entry.spot then
		return entry.spot
	end
	local best, bestDistance = nil, math.huge
	for _, instance in CollectionService:GetTagged("FZ_Interactable") do
		local wanted = table.find(entry.objects or {}, instance:GetAttribute("ObjectKey")) ~= nil or table.find(entry.ids or {}, instance:GetAttribute("InteractId")) ~= nil
		if wanted and instance:IsDescendantOf(workspace) and promptEnabled(instance) then
			local position = positionOf(instance)
			if position then
				local distance = (position - from).Magnitude
				if distance < bestDistance then
					best, bestDistance = position, distance
				end
			end
		end
	end
	return best
end

local function build(hudGui: ScreenGui)
	marker = Instance.new("Frame")
	marker.Name = "GoalMarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Size = UDim2.fromOffset(60, 52)
	marker.BackgroundTransparency = 1
	marker.Visible = false
	marker.Parent = hudGui
	local diamond = Instance.new("Frame")
	diamond.Name = "Diamond"
	diamond.AnchorPoint = Vector2.new(0.5, 0.5)
	diamond.Position = UDim2.new(0.5, 0, 0, 12)
	diamond.Size = UDim2.fromOffset(16, 16)
	diamond.Rotation = 45
	diamond.BackgroundColor3 = Theme.Colors.Radio
	diamond.BorderSizePixel = 0
	diamond.Parent = marker
	local stroke = Instance.new("UIStroke")
	stroke.Color = Color3.new(0, 0, 0)
	stroke.Transparency = 0.3
	stroke.Thickness = 2
	stroke.Parent = diamond
	distanceLabel = Components.Text({ Text = "", Font = Theme.Fonts.Bold, TextSize = 15, Color = Theme.Colors.TextBright, XAlign = Enum.TextXAlignment.Center, Wrapped = false, Size = UDim2.new(1, 0, 0, 18), Position = UDim2.fromOffset(0, 26), Parent = marker })
	distanceLabel.TextStrokeTransparency = 0.4
	arrow = Components.Text({ Text = "▲", Font = Theme.Fonts.Bold, TextSize = 14, Color = Theme.Colors.Radio, XAlign = Enum.TextXAlignment.Center, Size = UDim2.fromOffset(20, 16), AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.new(0.5, 0, 0, 12), Parent = marker })
	arrow.Visible = false
end

local function update()
	local camera = workspace.CurrentCamera
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local enabled = settings == nil or settings.Get("objectiveMarker") ~= false
	if not camera or not root or not enabled or player:GetAttribute("FZ_InGame") ~= true or player:GetAttribute("FZ_MonsterMode") then
		marker.Visible = false
		return
	end
	local target = current
	if not target then
		marker.Visible = false
		return
	end
	local distance = (target - root.Position).Magnitude
	if distance < HIDE_CLOSER_THAN then
		marker.Visible = false
		return
	end
	local aim = target + Vector3.new(0, 2.5, 0)
	local screen, onScreen = camera:WorldToViewportPoint(aim)
	local size = camera.ViewportSize
	local inset = 48
	local x, y = screen.X, screen.Y
	local edge = false
	if not onScreen or x < inset or x > size.X - inset or y < inset or y > size.Y - inset then
		edge = true
		-- direction in camera space -> clamp onto the screen border
		local relative = camera.CFrame:PointToObjectSpace(aim)
		local dx, dy = relative.X, -relative.Y
		if relative.Z > 0 then
			-- behind you: point down/sideways towards it
			dy = math.abs(dy) + 1
		end
		local cx, cy = size.X / 2, size.Y / 2
		local scale = math.min((cx - inset) / math.max(math.abs(dx), 1e-3), (cy - inset) / math.max(math.abs(dy), 1e-3))
		x, y = cx + dx * scale, cy + dy * scale
		arrow.Rotation = math.deg(math.atan2(dy, dx)) + 90
	end
	marker.Position = UDim2.fromOffset(x, y)
	arrow.Visible = edge
	distanceLabel.Text = string.format("%d m", math.floor(distance / STUDS_PER_METRE + 0.5))
	marker.Visible = true
end

function ObjectiveMarkerController.Init(hudGui: ScreenGui, settingsController)
	settings = settingsController
	build(hudGui)
	-- targets are looked up twice a second (prompts switch on and off), drawn every frame
	task.spawn(function()
		while true do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if root then
				local ok, result = pcall(ObjectiveMarkerController.Resolve, SessionState.Get("Objective"), root.Position)
				current = if ok then result else nil
			else
				current = nil
			end
			task.wait(0.5)
		end
	end)
	RunService.RenderStepped:Connect(function()
		pcall(update)
	end)
end

return ObjectiveMarkerController
