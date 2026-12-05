--[[
	LOCKDOWN :: SeedUtilities
	Seeds are unsigned 32-bit integers. Text input is accepted: pure digits are used as the
	number itself (mod 2^32), any other text is hashed (FNV-1a), so "lockdown" is a valid seed.
]]

local RNG = require(script.Parent.RNG)

local SeedUtilities = {}

local U32 = 4294967296

function SeedUtilities.normalize(seed: number): number
	seed = math.floor(seed) % U32
	return seed
end

function SeedUtilities.fromText(text: string?): number?
	if text == nil then
		return nil
	end
	local trimmed = string.gsub(text, "^%s*(.-)%s*$", "%1")
	if trimmed == "" then
		return nil
	end
	if string.match(trimmed, "^%d+$") then
		local n = tonumber(trimmed)
		if n then
			return SeedUtilities.normalize(n)
		end
	end
	return RNG.hashString(string.lower(trimmed))
end

-- Fresh random seed for a new round (not reproducible by design)
function SeedUtilities.generate(): number
	local r = Random.new()
	local a = r:NextInteger(0, 65535)
	local b = r:NextInteger(0, 65535)
	local t = math.floor((os.clock() * 1000000) % 65536)
	return RNG.fmix32((a * 65536 + bit32.bxor(b, t)) % U32)
end

-- Display form, e.g. "0042-1337-07" style is not used: we keep the plain decimal so it can be typed back.
function SeedUtilities.format(seed: number): string
	return string.format("%d", SeedUtilities.normalize(seed))
end

-- Sub seeds used by the generator. Keeping streams separate means changing decoration code
-- does not change the architecture produced by the same seed.
SeedUtilities.Streams = {
	Layout = "layout",
	Decor = "decor",
	Lighting = "lighting",
	Environment = "environment",
	Sectors = "sectors",
}

function SeedUtilities.derive(seed: number, stream: string, index: number?): number
	return RNG.deriveSeed(seed, stream, index)
end

return SeedUtilities
