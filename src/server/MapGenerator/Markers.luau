--[[
	LOCKDOWN :: Markers
	Markers are Attachments inside an invisible, non-colliding "MarkerAnchor" part of the room
	model they belong to. Every marker gets:
	  * CollectionService tags: Tags.Marker + its type tag (e.g. "LootSpawn")
	  * attributes: MarkerType, RoomId, SectorId, LevelId, Storey + type specific attributes
	Later systems query them with CollectionService:GetTagged(type) and read WorldCFrame.
]]

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Shared = ReplicatedStorage:WaitForChild("LockdownShared")
local Tags = require(Shared.Tags)

local Markers = {}

local function anchorFor(room)
	if room.anchor then
		return room.anchor
	end
	local a = Instance.new("Part")
	a.Name = Tags.MarkerAnchorName
	a.Size = Vector3.new(0.2, 0.2, 0.2)
	a.Transparency = 1
	a.Anchored = true
	a.CanCollide = false
	a.CanQuery = false
	a.CanTouch = false
	a.CastShadow = false
	a.CFrame = CFrame.new(room.frame.Position)
	a.Parent = room.model
	room.anchor = a
	return a
end

--[[
	room: { model, frame, info?, roomId, sectorId, storey } (a "room context")
	markerType: one of Tags.Markers
	worldCf: CFrame in world space
]]
function Markers.add(ctx, room, markerType: string, worldCf: CFrame, attrs: { [string]: any }?)
	assert(Tags.Markers[markerType], "unknown marker type " .. tostring(markerType))
	local anchor = anchorFor(room)
	local att = Instance.new("Attachment")
	ctx.markerCounter += 1
	att.Name = markerType .. "_" .. ctx.markerCounter
	att.CFrame = anchor.CFrame:ToObjectSpace(worldCf)
	att:SetAttribute("MarkerType", markerType)
	att:SetAttribute("MarkerId", ctx.markerCounter)
	att:SetAttribute(Tags.Attr.RoomId, room.roomId)
	att:SetAttribute(Tags.Attr.SectorId, room.sectorId)
	att:SetAttribute(Tags.Attr.LevelId, ctx.levelId)
	att:SetAttribute(Tags.Attr.Storey, room.storey)
	if attrs then
		for k, v in pairs(attrs) do
			att:SetAttribute(k, v)
		end
	end
	att.Parent = anchor
	CollectionService:AddTag(att, Tags.Marker)
	CollectionService:AddTag(att, markerType)
	local list = ctx.markerIndex[markerType]
	if list == nil then
		list = {}
		ctx.markerIndex[markerType] = list
	end
	table.insert(list, { att = att, room = room, cf = worldCf, attrs = attrs })
	return att
end

-- Count of a marker type, optionally restricted to a room id
function Markers.count(ctx, markerType: string, roomId: number?): number
	local list = ctx.markerIndex[markerType]
	if list == nil then
		return 0
	end
	if roomId == nil then
		return #list
	end
	local n = 0
	for _, e in ipairs(list) do
		if e.room.roomId == roomId then
			n += 1
		end
	end
	return n
end

function Markers.tag(inst: Instance, tag: string)
	CollectionService:AddTag(inst, tag)
end

return Markers
