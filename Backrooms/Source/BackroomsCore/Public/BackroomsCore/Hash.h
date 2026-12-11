// Deterministic, platform-independent hashing.
// std::hash is NOT used anywhere: its output is implementation-defined and differs
// between MSVC (Windows client) and libstdc++/libc++ (Linux server / CI).
#pragma once

#include "BackroomsCore/CoreDefines.h"

#include <string_view>

namespace br
{
    /** SplitMix64 finaliser: a bijective, well-mixed 64-bit permutation. */
    constexpr uint64 Mix64(uint64 X)
    {
        X += 0x9E3779B97F4A7C15ull;
        X = (X ^ (X >> 30)) * 0xBF58476D1CE4E5B9ull;
        X = (X ^ (X >> 27)) * 0x94D049BB133111EBull;
        return X ^ (X >> 31);
    }

    /** Order-dependent combination of two hashes. */
    constexpr uint64 HashCombine(uint64 Seed, uint64 Value)
    {
        return Mix64(Seed ^ (Mix64(Value) + 0x9E3779B97F4A7C15ull + (Seed << 6) + (Seed >> 2)));
    }

    /** FNV-1a over raw bytes. Used for string identifiers such as level IDs ("0", "9223372036854775807", "The Hub"). */
    constexpr uint64 HashString(std::string_view Text)
    {
        uint64 H = 0xCBF29CE484222325ull;
        for (const char C : Text)
        {
            H ^= static_cast<uint64>(static_cast<unsigned char>(C));
            H *= 0x100000001B3ull;
        }
        return Mix64(H);
    }

    template <typename... TArgs>
    constexpr uint64 HashValues(uint64 Seed, TArgs... Args)
    {
        uint64 H = Seed;
        ((H = HashCombine(H, static_cast<uint64>(Args))), ...);
        return H;
    }

    /**
     * ChunkSeed = Hash(WorldSeed, LevelID, ChunkX, ChunkY, ChunkZ, GenerationVersion)
     * Level IDs are strings: level numbers such as 9223372036854775807 (2^63-1) or names
     * such as "The Hub" must not be forced into an integer type.
     */
    constexpr uint64 ChunkSeed(uint64 WorldSeed, std::string_view LevelId, int64 ChunkX, int64 ChunkY, int64 ChunkZ,
                               uint32 Version = GenerationVersion)
    {
        return HashValues(WorldSeed, HashString(LevelId), ChunkX, ChunkY, ChunkZ, Version);
    }

    /** Map a hash to a probability test with integer arithmetic: true with probability PerMille/1000. */
    constexpr bool HashChance(uint64 Hash, uint32 PerMille)
    {
        return (Hash % 1000u) < PerMille;
    }
}
