--[[
	LOCKDOWN :: Constants
	Grid + orientation conventions shared by every generator module.

	Grid:      one cell = CELL_SIZE x CELL_SIZE studs, one storey = STOREY_HEIGHT studs.
	Directions (index 0..3):  0 = East (+X), 1 = South (+Z), 2 = West (-X), 3 = North (-Z)
	Rotation r (0..3) turns a module by r * 90 degrees so that local East becomes world dir r.
	World CFrame for a module in its own local frame: CFrame.Angles(0, -r * pi/2, 0).
]]

local Defaults = require(script.Parent.Data.GenerationDefaults)

local Constants = {}

Constants.GENERATOR_VERSION = Defaults.generatorVersion
Constants.CELL_SIZE = Defaults.grid.cellSize
Constants.STOREY_HEIGHT = Defaults.grid.storeyHeight
Constants.WALL_THICKNESS = Defaults.grid.wallThickness
Constants.FLOOR_THICKNESS = Defaults.grid.floorThickness

Constants.DIRS = {
	[0] = { x = 1, z = 0 },
	[1] = { x = 0, z = 1 },
	[2] = { x = -1, z = 0 },
	[3] = { x = 0, z = -1 },
}
Constants.SIDE_INDEX = { E = 0, S = 1, W = 2, N = 3 }
Constants.SIDE_NAME = { [0] = "E", [1] = "S", [2] = "W", [3] = "N" }

function Constants.opposite(d: number): number
	return (d + 2) % 4
end

-- Unit vector of a direction in world space
function Constants.dirVector(d: number): Vector3
	local v = Constants.DIRS[d]
	return Vector3.new(v.x, 0, v.z)
end

-- Same numeric key as tools/sim/layout_sim.py cell_key
function Constants.cellKey(x: number, y: number, z: number): number
	return ((y + 8) * 2048 + (z + 1024)) * 2048 + (x + 1024)
end

-- World position of the floor centre of a cell
function Constants.cellCenter(x: number, y: number, z: number): Vector3
	local c = Constants.CELL_SIZE
	return Vector3.new((x + 0.5) * c, y * Constants.STOREY_HEIGHT, (z + 0.5) * c)
end

-- Connection kinds -> resolution priority (higher wins when two sockets meet)
Constants.KIND_PRIORITY = {
	security = 9, cell = 8, blast = 7, secret = 6, door = 5, double = 4, arch = 3, stair = 2, open = 1,
}
-- Sockets of these kinds may only open onto a corridor cell
Constants.SPECIAL_KINDS = { secret = true, security = true, cell = true, blast = true }

Constants.LEVEL_ORDER = { "Arrival", "Maintenance", "Blackout", "Illusion", "Depths", "Return" }

return Constants
