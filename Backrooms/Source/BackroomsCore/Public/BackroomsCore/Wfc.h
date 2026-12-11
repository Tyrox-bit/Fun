// Wave Function Collapse on a 2D grid with weighted Shannon entropy, constraint propagation
// and chronological backtracking.
//
// Entropy of a cell whose remaining options have weights w:
//     H = ln(Sum(w)) - Sum(w * ln(w)) / Sum(w)
// It is evaluated in base 2 with deterministic integer fixed-point arithmetic.
// H_log2 = H_ln / ln(2) is a strictly monotonic rescaling, so the cell ordering is identical,
// but the result no longer depends on the compiler's floating point behaviour.
#pragma once

#include "BackroomsCore/Random.h"

#include <array>
#include <string>
#include <vector>

namespace br
{
    enum class EWfcDir : int32 { PosX = 0, PosY = 1, NegX = 2, NegY = 3 };

    constexpr int32 OppositeDir(int32 Dir) { return (Dir + 2) & 3; }

    /** log2(X) in Q16 fixed point (X > 0). Pure integer arithmetic. */
    BACKROOMSCORE_API int64 FixedLog2Q16(uint64 X);

    /** Tile set with up to 64 tiles. Adjacency rules are symmetric by construction. */
    struct BACKROOMSCORE_API FWfcTileSet
    {
        static constexpr int32 MaxTiles = 64;

        std::vector<std::string> Names;
        std::vector<uint32> Weights;
        /** Allowed[Dir][Tile] = bitmask of tiles that may sit next to Tile in direction Dir. */
        std::array<std::vector<uint64>, 4> Allowed;

        int32 AddTile(const std::string& Name, uint32 Weight);
        int32 NumTiles() const { return static_cast<int32>(Weights.size()); }
        uint64 AllTilesMask() const;

        /** Allows B to be the neighbour of A in direction Dir (and A next to B in the opposite direction). */
        void Allow(int32 A, int32 Dir, int32 B);
        void Forbid(int32 A, int32 Dir, int32 B);
        void AllowAll();
        /** Forbid A and B being orthogonal neighbours in any direction. */
        void ForbidAdjacent(int32 A, int32 B);
    };

    /** Weighted Shannon entropy (base 2, Q16) of the options in Domain. 0 for a single option. */
    BACKROOMSCORE_API int64 WeightedEntropyQ16(const FWfcTileSet& Tiles, uint64 Domain);

    struct FWfcOptions
    {
        int32 Width = 16;
        int32 Height = 16;
        uint64 Seed = 0;
        uint32 MaxBacktracks = 512;
        /** Optional per-cell starting domains (Width*Height). Empty = every tile allowed everywhere. */
        std::vector<uint64> InitialDomains;
    };

    struct FWfcResult
    {
        bool bSuccess = false;
        std::vector<int32> Tiles; // Width*Height, row-major (index = Y*Width + X)
        uint32 Decisions = 0;
        uint32 Backtracks = 0;
    };

    BACKROOMSCORE_API FWfcResult SolveWfc(const FWfcTileSet& Tiles, const FWfcOptions& Options);

    /** Checks every adjacency of a solved grid against the rules. Used by tests and debug validation. */
    BACKROOMSCORE_API bool ValidateWfcGrid(const FWfcTileSet& Tiles, int32 Width, int32 Height, const std::vector<int32>& Grid);
}
