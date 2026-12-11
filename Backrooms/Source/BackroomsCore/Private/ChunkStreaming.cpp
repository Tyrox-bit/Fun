#include "BackroomsCore/ChunkStreaming.h"

#include <algorithm>
#include <tuple>

namespace br
{
    namespace
    {
        int64 ChebyshevToNearest(const FChunkCoord& C, const std::vector<FChunkCoord>& Observers)
        {
            int64 Best = -1;
            for (const FChunkCoord& O : Observers)
            {
                const int64 Dx = C.first > O.first ? C.first - O.first : O.first - C.first;
                const int64 Dy = C.second > O.second ? C.second - O.second : O.second - C.second;
                const int64 D = std::max(Dx, Dy);
                if (Best < 0 || D < Best) Best = D;
            }
            return Best;
        }
    }

    FStreamingPlan FChunkStreamer::Update(const std::vector<FChunkCoord>& Observers)
    {
        FStreamingPlan Plan;
        const int32 LoadR = std::max(0, Params.LoadRadius);
        const int32 UnloadR = std::max(LoadR, Params.UnloadRadius);

        // Wanted set (std::set gives sorted, duplicate-free iteration).
        std::set<FChunkCoord> Wanted;
        for (const FChunkCoord& O : Observers)
        {
            for (int64 Dy = -LoadR; Dy <= LoadR; ++Dy)
                for (int64 Dx = -LoadR; Dx <= LoadR; ++Dx)
                    Wanted.insert({O.first + Dx, O.second + Dy});
        }

        std::vector<std::pair<int64, FChunkCoord>> Loads;
        for (const FChunkCoord& C : Wanted)
        {
            if (!LoadedSet.count(C)) Loads.push_back({ChebyshevToNearest(C, Observers), C});
        }
        std::sort(Loads.begin(), Loads.end());
        for (std::size_t I = 0; I < Loads.size(); ++I)
        {
            if (static_cast<int32>(I) < Params.MaxLoadsPerUpdate)
            {
                Plan.ToLoad.push_back(Loads[I].second);
                LoadedSet.insert(Loads[I].second);
            }
            else
            {
                ++Plan.PendingLoads;
            }
        }

        std::vector<std::pair<int64, FChunkCoord>> Unloads;
        for (const FChunkCoord& C : LoadedSet)
        {
            const int64 D = Observers.empty() ? UnloadR + 1 : ChebyshevToNearest(C, Observers);
            if (D > UnloadR) Unloads.push_back({-D, C});
        }
        std::sort(Unloads.begin(), Unloads.end());
        for (std::size_t I = 0; I < Unloads.size() && static_cast<int32>(I) < Params.MaxUnloadsPerUpdate; ++I)
        {
            Plan.ToUnload.push_back(Unloads[I].second);
            LoadedSet.erase(Unloads[I].second);
        }
        return Plan;
    }
}
