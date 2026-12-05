--[[
	LOCKDOWN :: RNG
	Deterministic, platform-independent pseudo random generator (xorshift32 seeded through
	a murmur3 finaliser). We intentionally do NOT use Roblox' Random here: the generator must
	stay reproducible for a given (seed, generator version) even if engine internals change,
	and it is mirrored 1:1 by tools/sim/layout_sim.py so the algorithm can be tested offline.

	All arithmetic stays inside exact double precision (values < 2^53).
]]

local RNG = {}
RNG.__index = RNG

local U32 = 4294967296

local function mul32(a: number, b: number): number
	local ah, al = a // 65536, a % 65536
	local bh, bl = b // 65536, b % 65536
	local hi = (ah * bl + al * bh) % 65536
	return (hi * 65536 + al * bl) % U32
end
RNG.mul32 = mul32

local function fmix32(h: number): number
	h = h % U32
	h = bit32.bxor(h, bit32.rshift(h, 16))
	h = mul32(h, 0x85EBCA6B)
	h = bit32.bxor(h, bit32.rshift(h, 13))
	h = mul32(h, 0xC2B2AE35)
	h = bit32.bxor(h, bit32.rshift(h, 16))
	return h
end
RNG.fmix32 = fmix32

-- FNV-1a over the UTF-8 bytes of a string
function RNG.hashString(s: string): number
	local h = 2166136261
	for i = 1, #s do
		h = bit32.bxor(h, string.byte(s, i))
		h = mul32(h, 16777619)
	end
	return h
end

-- Derives an independent sub seed (e.g. "layout", attempt 2 / "decor", room 17)
function RNG.deriveSeed(seed: number, stream: string, index: number?): number
	local h = fmix32(bit32.bxor(seed % U32, RNG.hashString(stream)))
	h = fmix32((h + mul32(((index or 0) + 1) % U32, 0x9E3779B9)) % U32)
	return h
end

function RNG.new(seed: number)
	local s = fmix32(seed % U32)
	if s == 0 then
		s = 0x9E3779B9
	end
	return setmetatable({ state = s }, RNG)
end

-- Convenience: RNG.forStream(seed, "decor", 12)
function RNG.forStream(seed: number, stream: string, index: number?)
	return RNG.new(RNG.deriveSeed(seed, stream, index))
end

function RNG:nextU32(): number
	local x = self.state
	x = bit32.bxor(x, bit32.lshift(x, 13))
	x = bit32.bxor(x, bit32.rshift(x, 17))
	x = bit32.bxor(x, bit32.lshift(x, 5))
	self.state = x
	return x
end

function RNG:float(): number
	return self:nextU32() / U32
end

function RNG:int(a: number, b: number): number
	if b <= a then
		return a
	end
	return a + math.floor(self:float() * (b - a + 1))
end

function RNG:range(a: number, b: number): number
	return a + self:float() * (b - a)
end

function RNG:chance(p: number): boolean
	return self:float() < p
end

function RNG:shuffle<T>(t: { T }): { T }
	for i = #t, 2, -1 do
		local j = self:int(1, i)
		t[i], t[j] = t[j], t[i]
	end
	return t
end

-- Returns a 1-based index chosen proportionally to weights
function RNG:weightedIndex(weights: { number }): number
	local total = 0
	for _, w in ipairs(weights) do
		total += w
	end
	if total <= 0 then
		return 1
	end
	local r = self:float() * total
	local acc = 0
	for i, w in ipairs(weights) do
		acc += w
		if r < acc then
			return i
		end
	end
	return #weights
end

function RNG:pick<T>(list: { T }): T?
	if #list == 0 then
		return nil
	end
	return list[self:int(1, #list)]
end

return RNG
