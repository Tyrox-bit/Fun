--[[
	LOCKDOWN :: Tags
	Central list of CollectionService tags and attribute names written by the map generator.
	Later systems (AI, loot, sleep, cameras, events ...) must only read these names from here.
	Full documentation: docs/MARKERS.md

	Markers are Attachments (cheap, no physics) parented to an invisible "MarkerAnchor" part
	inside the room model they belong to. Their WorldCFrame is the exact position/orientation.
	Interactable props are Models tagged with "Interactable" plus a specific tag.
]]

local Tags = {}

-- Structure ---------------------------------------------------------------
Tags.GeneratedMap = "LockdownGeneratedMap"
Tags.Room = "LockdownRoom" -- every placement model (rooms + corridor cells)
Tags.Corridor = "LockdownCorridor"
Tags.Door = "LockdownDoor" -- every door / opening model
Tags.Marker = "LockdownMarker" -- every marker attachment (in addition to its type tag)

-- Marker types (attachments) ---------------------------------------------------
Tags.Markers = {
	ConnectionPoint = "ConnectionPoint", -- every doorway centre (both sides share one)
	SafeRoomCandidate = "SafeRoomCandidate", -- one per safe room (room centre)
	SleepSlot = "SleepSlot", -- each bunk mattress (4 per safe room)
	ContainmentCell = "ContainmentCell", -- one per containment cell, attribute ContainmentLabel A/B/C
	ContainmentHoldPoint = "ContainmentHoldPoint", -- where a captured player will be placed
	CraftingStation = "CraftingStation",
	LootSpawn = "LootSpawn",
	FoodSource = "FoodSource", -- vending machines, dumbwaiters, food shelves, supply lifts
	PlayerSpawnCandidate = "PlayerSpawnCandidate",
	EntitySpawnCandidate = "EntitySpawnCandidate",
	PatrolNode = "PatrolNode",
	SecurityCameraMount = "SecurityCameraMount",
	SecurityMonitor = "SecurityMonitor",
	InteractableSocket = "InteractableSocket",
	EventSocket = "EventSocket", -- attribute EventType (GasValve, PowerNode, SupplyDrop, Breach, Signal ...)
	HideSpot = "HideSpot", -- attribute HideType (Locker, UnderBed, Cabinet, Alcove ...)
	ExitPoint = "ExitPoint",
	LevelTransition = "LevelTransition",
	LevelEntry = "LevelEntry",
	DevSpawn = "DevSpawn", -- temporary technical spawn (NOT the final spawn system)
	MirrorEncounterPoint = "MirrorEncounterPoint", -- mirror surface + the reflected sightline
	ApparitionPoint = "ApparitionPoint", -- far end of long sightlines (Watcher / Remnants)
	SightlineAnchor = "SightlineAnchor", -- start/end of long straight views
	VentEncounterPoint = "VentEncounterPoint",
	VentShortcutCandidate = "VentShortcutCandidate", -- paired via attribute VentLinkId
	CeilingMovementPath = "CeilingMovementPath", -- attribute PathId + PathIndex (Crawler)
	WallNiche = "WallNiche", -- deep wall recesses (Buried)
	DarkNiche = "DarkNiche", -- unlit corners / alcoves (Lurker / Forgotten)
	DecorFigureSocket = "DecorFigureSocket", -- mannequin / display figure positions (Impostor)
	SeatedFigureSocket = "SeatedFigureSocket", -- armchairs suitable for The Guest / Empty Chair
	NoiseSource = "NoiseSource", -- machinery that masks / emits sound (Listener)
	DistractionPoint = "DistractionPoint", -- alarm buttons, jukeboxes, radios
	LightIsland = "LightIsland", -- reliably lit refuge zones (Blackout / Hollow)
	SupplyLift = "SupplyLift",
	Dumbwaiter = "Dumbwaiter",
	SecretRoom = "SecretRoom",
	NavigationLandmark = "NavigationLandmark",
	ClockMount = "ClockMount",
	SpeakerMount = "SpeakerMount",
	TaskSocket = "TaskSocket", -- technical repair / minigame spots (fuse boxes, generators, valves)
}

-- Interactable prop tags (on Models) ------------------------------------------
Tags.Interactable = "Interactable"
Tags.CarryableObject = "CarryableObject"
Tags.LightNormal = "LightNormal"
Tags.LightEmergency = "LightEmergency"
Tags.LightFixture = "LightFixture"
Tags.SecretDoor = "SecretDoor"
Tags.Peephole = "DoorPeephole"
Tags.Mirror = "Mirror"
Tags.Clock = "WallClock"

-- Attribute names ---------------------------------------------------------------
Tags.Attr = {
	RoomId = "RoomId",
	RoomType = "RoomType",
	ModuleId = "ModuleId",
	LevelId = "LevelId",
	SectorId = "SectorId",
	RoomNumber = "RoomNumber",
	Storey = "Storey",
	PowerCircuitGroup = "PowerCircuitGroup",
	LightGroup = "LightGroup", -- "Normal" | "Emergency"
	BaseBrightness = "BaseBrightness",
	BaseEnabled = "BaseEnabled",
	Broken = "Broken",
	FlickerCandidate = "FlickerCandidate",
	InteractableType = "InteractableType",
	InteractableId = "InteractableId",
	DoorType = "DoorType",
	DoorState = "DoorState",
	Lockable = "Lockable",
	ConnectsRooms = "ConnectsRooms",
	ContainmentLabel = "ContainmentLabel",
	Weight = "Weight",
	CarryClass = "CarryClass", -- "Light" | "Medium" | "Heavy" | "TwoPerson"
	HideType = "HideType",
	EventType = "EventType",
	LootTier = "LootTier",
	Seed = "Seed",
	GeneratorVersion = "GeneratorVersion",
	Difficulty = "Difficulty",
	PlayerCount = "PlayerCount",
	MapSize = "MapSize",
}

-- Marker folder names inside a room model
Tags.MarkerAnchorName = "MarkerAnchor"

return Tags
