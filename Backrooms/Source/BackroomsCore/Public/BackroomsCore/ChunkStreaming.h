// Decides which chunks must exist around a set of observers (players, spectators, AI that needs
// navigation) and in which order they are created/destroyed. Pure logic; the engine layer spawns
// and destroys actors. Uses a load radius and a larger unload radius (hysteresis) so that walking
// back and forth over a chunk border does not thrash.
#pragma once

#include "BackroomsCore/CoreDefines.h"

#include <set>
#include <utility>
#include <vector>

namespace br
{
    using FChunkCoord = std::pair<int64, int64>;

    struct FStreamingParams
    {
        int32 LoadRadius = 3;       // chunks (Chebyshev distance)
        int32 UnloadRadius = 4;     // must be >= LoadRadius
        int32 MaxLoadsPerUpdate = 2;
        int32 MaxUnloadsPerUpdate = 4;
    };

    struct FStreamingPlan
    {
        std::vector<FChunkCoord> ToLoad;   // nearest first, deterministic tie-break
        std::vector<FChunkCoord> ToUnload; // farthest first
        int32 PendingLoads = 0;            // wanted but deferred by the per-update budget
    };

    class BACKROOMSCORE_API FChunkStreamer
    {
    public:
        explicit FChunkStreamer(const FStreamingParams& InParams = FStreamingParams()) : Params(InParams) {}

        /** Observers are given in chunk coordinates. The plan is applied to the internal loaded set. */
        FStreamingPlan Update(const std::vector<FChunkCoord>& Observers);

        const std::set<FChunkCoord>& Loaded() const { return LoadedSet; }

        /** Records a chunk that the caller built outside of Update() (e.g. synchronously at spawn). */
        void MarkLoaded(const FChunkCoord& Coord) { LoadedSet.insert(Coord); }
        bool IsLoaded(const FChunkCoord& Coord) const { return LoadedSet.count(Coord) != 0; }

    private:
        FStreamingParams Params;
        std::set<FChunkCoord> LoadedSet;
    };
}
