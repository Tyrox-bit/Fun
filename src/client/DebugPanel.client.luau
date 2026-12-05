--[[
	LOCKDOWN :: DebugPanel (client) – phase 1 dev / test mode, NOT the final UI.
	Toggle with F2 or the small "DEV" button. Only appears if the SERVER confirms permission.

	Features: level + size + difficulty + player count, seed input, generate / random seed /
	same seed again, validation output and debug stats, dev teleports, marker overlay
	(local only) and X-ray (local only: hides ceilings for overview).
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local CollectionService = game:GetService("CollectionService")

local player = Players.LocalPlayer
local remotes = ReplicatedStorage:WaitForChild("LockdownRemotes", 30)
if remotes == nil then
	return
end
local request: RemoteFunction = remotes:WaitForChild("DebugRequest")
local reportEvent: RemoteEvent = remotes:WaitForChild("DebugReport")

local okState, state = pcall(function()
	return request:InvokeServer("state")
end)
if not okState or type(state) ~= "table" or state.allowed ~= true then
	return -- no permission: no panel at all
end

------------------------------------------------------------------------------- UI helpers

local COLORS = {
	bg = Color3.fromRGB(18, 18, 20), panel = Color3.fromRGB(30, 30, 34), accent = Color3.fromRGB(200, 60, 40),
	text = Color3.fromRGB(230, 226, 214), dim = Color3.fromRGB(150, 146, 136), ok = Color3.fromRGB(90, 200, 110),
	bad = Color3.fromRGB(230, 80, 60),
}

local gui = Instance.new("ScreenGui")
gui.Name = "LockdownDebugPanel"
gui.ResetOnSpawn = false
gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
gui.Parent = player:WaitForChild("PlayerGui")

local function make(class: string, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props) do
		(inst :: any)[k] = v
	end
	inst.Parent = parent
	return inst
end

local toggleBtn = make("TextButton", {
	Size = UDim2.fromOffset(54, 26), Position = UDim2.new(0, 8, 1, -34), Text = "DEV", Font = Enum.Font.GothamBold,
	TextSize = 14, BackgroundColor3 = COLORS.accent, TextColor3 = Color3.new(1, 1, 1), AutoButtonColor = true,
}, gui)

local panel = make("Frame", {
	Size = UDim2.fromOffset(420, 560), Position = UDim2.new(0, 8, 1, -600), BackgroundColor3 = COLORS.bg,
	BackgroundTransparency = 0.08, BorderSizePixel = 0, Visible = false,
}, gui)
make("UICorner", { CornerRadius = UDim.new(0, 6) }, panel)
make("UIPadding", { PaddingLeft = UDim.new(0, 10), PaddingRight = UDim.new(0, 10), PaddingTop = UDim.new(0, 8), PaddingBottom = UDim.new(0, 8) }, panel)
make("UIListLayout", { Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, panel)

local order = 0
local function row(height: number?)
	order += 1
	local f = make("Frame", { Size = UDim2.new(1, 0, 0, height or 26), BackgroundTransparency = 1, LayoutOrder = order }, panel)
	make("UIListLayout", { FillDirection = Enum.FillDirection.Horizontal, Padding = UDim.new(0, 5), SortOrder = Enum.SortOrder.LayoutOrder }, f)
	return f
end

local function label(parent, text: string, width: number, color: Color3?)
	return make("TextLabel", {
		Size = UDim2.new(0, width, 1, 0), BackgroundTransparency = 1, Text = text, Font = Enum.Font.Gotham,
		TextSize = 13, TextColor3 = color or COLORS.text, TextXAlignment = Enum.TextXAlignment.Left,
	}, parent)
end

local function button(parent, text: string, width: number, onClick)
	local b = make("TextButton", {
		Size = UDim2.new(0, width, 1, 0), BackgroundColor3 = COLORS.panel, Text = text, Font = Enum.Font.GothamMedium,
		TextSize = 13, TextColor3 = COLORS.text, AutoButtonColor = true, BorderSizePixel = 0,
	}, parent)
	make("UICorner", { CornerRadius = UDim.new(0, 4) }, b)
	b.MouseButton1Click:Connect(onClick)
	return b
end

-- cycling selector "<  value  >"
local function selector(title: string, values, displayFn, initial: number)
	local r = row()
	label(r, title, 80, COLORS.dim)
	local idx = initial
	local valueLabel
	button(r, "<", 26, function()
		idx = (idx - 2) % #values + 1
		valueLabel.Text = displayFn(values[idx])
	end)
	valueLabel = label(r, displayFn(values[idx]), 220)
	valueLabel.TextXAlignment = Enum.TextXAlignment.Center
	button(r, ">", 26, function()
		idx = idx % #values + 1
		valueLabel.Text = displayFn(values[idx])
	end)
	return function()
		return values[idx]
	end
end

------------------------------------------------------------------------------- controls

local title = row(22)
local t = label(title, "LOCKDOWN  //  MAP DEV MODE (phase 1)", 400, COLORS.accent)
t.Font = Enum.Font.GothamBlack

local getLevel = selector("Level", state.levels, function(l)
	return l.name .. "  (" .. l.id .. ")"
end, 1)
local getSize = selector("Size", state.sizes, tostring, math.max(1, table.find(state.sizes, "Medium") or 1))
local getDiff = selector("Difficulty", state.difficulties, tostring, math.max(1, table.find(state.difficulties, "Normal") or 1))
local getPlayers = selector("Players", { 1, 2, 3, 4 }, tostring, 1)

local seedRow = row()
label(seedRow, "Seed", 80, COLORS.dim)
local seedBox = make("TextBox", {
	Size = UDim2.new(0, 280, 1, 0), BackgroundColor3 = COLORS.panel, Text = "", PlaceholderText = "empty = random, digits or text",
	Font = Enum.Font.Code, TextSize = 14, TextColor3 = COLORS.text, ClearTextOnFocus = false, BorderSizePixel = 0,
}, seedRow)
make("UICorner", { CornerRadius = UDim.new(0, 4) }, seedBox)

local pathfinding = false
local status
local function generate(seed)
	status.Text = "generating ..."
	status.TextColor3 = COLORS.dim
	local res = request:InvokeServer("generate", {
		levelId = getLevel().id, size = getSize(), difficulty = getDiff(), players = getPlayers(), seed = seed,
		pathfinding = pathfinding,
	})
	if not res.ok then
		status.Text = "refused: " .. tostring(res.error)
		status.TextColor3 = COLORS.bad
	end
end

local genRow = row(30)
button(genRow, "GENERATE", 110, function()
	generate(seedBox.Text)
end)
button(genRow, "Random seed", 110, function()
	seedBox.Text = ""
	generate(nil)
end)
local pfBtn
pfBtn = button(genRow, "Path test: off", 150, function()
	pathfinding = not pathfinding
	pfBtn.Text = "Path test: " .. (if pathfinding then "on" else "off")
end)

local tpRow = row()
label(tpRow, "Teleport", 80, COLORS.dim)
local safeIdx = 0
for _, entry in ipairs({ { "Entry", "entry" }, { "Exit", "exit" }, { "A", "cell:A" }, { "B", "cell:B" }, { "C", "cell:C" } }) do
	button(tpRow, entry[1], if #entry[1] > 1 then 52 else 30, function()
		request:InvokeServer("teleport", { target = entry[2] })
	end)
end
button(tpRow, "Safe+", 50, function()
	safeIdx += 1
	request:InvokeServer("teleport", { target = "safe:" .. safeIdx })
end)
button(tpRow, "Rnd", 40, function()
	request:InvokeServer("teleport", { target = "random" })
end)

------------------------------------------------------------------------------- overlays (local)

local overlayFolder = Instance.new("Folder")
overlayFolder.Name = "LockdownMarkerOverlay"
local MARKER_COLORS = {
	SleepSlot = Color3.fromRGB(80, 160, 255), SafeRoomCandidate = Color3.fromRGB(80, 255, 140),
	ContainmentCell = Color3.fromRGB(255, 60, 60), LootSpawn = Color3.fromRGB(255, 210, 60),
	HideSpot = Color3.fromRGB(170, 90, 255), CraftingStation = Color3.fromRGB(255, 140, 40),
	PatrolNode = Color3.fromRGB(120, 120, 120), EntitySpawnCandidate = Color3.fromRGB(255, 0, 120),
}
local markersOn = false
local function refreshMarkers()
	overlayFolder:ClearAllChildren()
	if not markersOn then
		overlayFolder.Parent = nil
		return
	end
	overlayFolder.Parent = workspace
	for _, att in ipairs(CollectionService:GetTagged("LockdownMarker")) do
		if att:IsA("Attachment") then
			local mt = att:GetAttribute("MarkerType") or "?"
			local p = Instance.new("Part")
			p.Shape = Enum.PartType.Ball
			p.Size = Vector3.new(0.8, 0.8, 0.8)
			p.Anchored = true
			p.CanCollide = false
			p.CanQuery = false
			p.CanTouch = false
			p.Material = Enum.Material.Neon
			p.Color = MARKER_COLORS[mt] or Color3.fromRGB(240, 240, 240)
			p.CFrame = att.WorldCFrame
			p.Parent = overlayFolder
			if mt ~= "PatrolNode" then
				local bb = Instance.new("BillboardGui")
				bb.Size = UDim2.fromOffset(160, 18)
				bb.StudsOffset = Vector3.new(0, 1, 0)
				bb.AlwaysOnTop = true
				bb.MaxDistance = 60
				local tl = Instance.new("TextLabel")
				tl.Size = UDim2.fromScale(1, 1)
				tl.BackgroundTransparency = 1
				tl.Text = mt
				tl.TextColor3 = p.Color
				tl.TextStrokeTransparency = 0.3
				tl.Font = Enum.Font.GothamBold
				tl.TextSize = 12
				tl.Parent = bb
				bb.Parent = p
			end
		end
	end
end

local xray = false
local hidden = {}
local function setXray(on: boolean)
	xray = on
	if on then
		for _, map in ipairs(CollectionService:GetTagged("LockdownGeneratedMap")) do
			for _, d in ipairs(map:GetDescendants()) do
				if d:IsA("BasePart") and (d.Name == "Ceiling" or d.Name == "CeilingCap" or d.Name == "CeilingGrid" or d.Name == "Beam" or d.Name == "Rib") then
					hidden[d] = d.LocalTransparencyModifier
					d.LocalTransparencyModifier = 1
				end
			end
		end
	else
		for d, v in pairs(hidden) do
			if d.Parent then
				d.LocalTransparencyModifier = v
			end
		end
		hidden = {}
	end
end

local ovRow = row()
label(ovRow, "View", 80, COLORS.dim)
local mBtn, xBtn
mBtn = button(ovRow, "Markers: off", 120, function()
	markersOn = not markersOn
	mBtn.Text = "Markers: " .. (if markersOn then "on" else "off")
	refreshMarkers()
end)
xBtn = button(ovRow, "X-Ray: off", 110, function()
	setXray(not xray)
	xBtn.Text = "X-Ray: " .. (if xray then "on" else "off")
end)

------------------------------------------------------------------------------- output

local statusRow = row(20)
status = label(statusRow, "ready", 400, COLORS.dim)

order += 1
local scroll = make("ScrollingFrame", {
	Size = UDim2.new(1, 0, 0, 270), BackgroundColor3 = COLORS.panel, BorderSizePixel = 0, LayoutOrder = order,
	CanvasSize = UDim2.new(), AutomaticCanvasSize = Enum.AutomaticSize.Y, ScrollBarThickness = 6,
}, panel)
local output = make("TextLabel", {
	Size = UDim2.new(1, -10, 0, 0), AutomaticSize = Enum.AutomaticSize.Y, BackgroundTransparency = 1, Text = "",
	Font = Enum.Font.Code, TextSize = 12, TextColor3 = COLORS.text, TextXAlignment = Enum.TextXAlignment.Left,
	TextYAlignment = Enum.TextYAlignment.Top, TextWrapped = true, RichText = false, Position = UDim2.fromOffset(5, 4),
}, scroll)

local function fmtReport(rep): string
	if type(rep) ~= "table" then
		return "no report yet"
	end
	local lines = {}
	local function add(s)
		table.insert(lines, s)
	end
	add(string.format("%s  %s  seed %s  (%s)", rep.ok and "OK" or "FAILED", tostring(rep.levelId), tostring(rep.seedText), tostring(rep.generatorVersion)))
	if rep.config then
		add(string.format("size %s  difficulty %s  players %s  target cells %s  loops >= %s",
			tostring(rep.config.size), tostring(rep.config.difficulty), tostring(rep.config.players),
			tostring(rep.config.targetCells), tostring(rep.config.loopTarget)))
	end
	add(string.format("attempt %s of %d  signature %s  total %s ms", tostring(rep.attempt), #(rep.attempts or {}), tostring(rep.signature), tostring(rep.totalMs)))
	for _, a in ipairs(rep.attempts or {}) do
		local errs = {}
		for _, e in ipairs(a.layoutErrors or {}) do
			table.insert(errs, e.code)
		end
		for _, e in ipairs(a.buildErrors or {}) do
			table.insert(errs, e.code)
		end
		add(string.format("  #%d layout %s%s", a.attempt, a.layoutOk and "ok" or "rejected", if #errs > 0 then " -> " .. table.concat(errs, ", ") else ""))
	end
	if rep.stats then
		local b = rep.stats.build or {}
		local l = rep.stats.layout or {}
		add("")
		add(string.format("parts %s  lights %s/%s (culled %s, shadows %s)  props %s",
			tostring(b.parts), tostring(b.lightsActive), tostring(b.lightsTotal), tostring(b.lightsCulled), tostring(b.shadowLights), tostring(b.props)))
		add(string.format("rooms+cells %s  openings %s  loops %s", tostring(rep.stats.rooms), tostring(rep.stats.openings), tostring(rep.stats.loops)))
		for k, v in pairs(l) do
			if type(v) ~= "table" then
				add(string.format("  layout.%s = %s", k, tostring(v)))
			end
		end
		add("markers:")
		local keys = {}
		for k in pairs(rep.stats.markers or {}) do
			table.insert(keys, k)
		end
		table.sort(keys)
		for _, k in ipairs(keys) do
			add(string.format("  %-22s %s", k, tostring(rep.stats.markers[k])))
		end
	end
	if rep.errors and #rep.errors > 0 then
		add("")
		add("ERRORS:")
		for i, e in ipairs(rep.errors) do
			if i > 40 then
				add("  ...")
				break
			end
			add(string.format("  [%s] %s", tostring(e.code), tostring(e.message)))
		end
	end
	if rep.warnings and #rep.warnings > 0 then
		add("")
		add("WARNINGS:")
		for i, e in ipairs(rep.warnings) do
			if i > 30 then
				add("  ...")
				break
			end
			add(string.format("  [%s] %s", tostring(e.code), tostring(e.message)))
		end
	end
	return table.concat(lines, "\n")
end

local function showReport(rep)
	output.Text = fmtReport(rep)
	if type(rep) == "table" then
		status.Text = if rep.ok then ("map ready: " .. tostring(rep.levelId) .. " / " .. tostring(rep.seedText)) else "generation failed - see errors"
		status.TextColor3 = if rep.ok then COLORS.ok else COLORS.bad
		if rep.ok and rep.seedText then
			seedBox.Text = tostring(rep.seedText)
		end
	end
	if markersOn then
		task.delay(1, refreshMarkers)
	end
	if xray then
		setXray(false)
		setXray(true)
	end
end

reportEvent.OnClientEvent:Connect(showReport)
if state.state and state.state.report then
	showReport(state.state.report)
end

local function toggle()
	panel.Visible = not panel.Visible
end
toggleBtn.MouseButton1Click:Connect(toggle)
UserInputService.InputBegan:Connect(function(input, processed)
	if not processed and input.KeyCode == Enum.KeyCode.F2 then
		toggle()
	end
end)
