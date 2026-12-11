// Weighted random selection:  P(i) = w(i) / Sum(w(j))  over candidates that satisfy all constraints.
// Weights are integers so that the result is bit-identical on every platform.
#pragma once

#include "BackroomsCore/Random.h"

#include <cstddef>
#include <vector>

namespace br
{
    /**
     * Returns the selected index or -1 if no candidate has positive weight / passes the filter.
     * Filter: callable (std::size_t Index) -> bool. Candidates failing it get probability 0.
     */
    template <typename TFilter>
    int32 SelectWeighted(const std::vector<uint32>& Weights, FPcg32& Rng, TFilter&& Filter)
    {
        uint64 Total = 0;
        for (std::size_t I = 0; I < Weights.size(); ++I)
        {
            if (Weights[I] > 0 && Filter(I))
            {
                Total += Weights[I];
            }
        }
        if (Total == 0)
        {
            return -1;
        }

        // Total fits into 32 bits for all realistic tables; use 64-bit rejection otherwise.
        uint64 Pick;
        if (Total <= 0xFFFFFFFFull)
        {
            Pick = Rng.NextBounded(static_cast<uint32>(Total));
        }
        else
        {
            const uint64 Limit = ~0ull - (~0ull % Total);
            uint64 R;
            do { R = Rng.NextU64(); } while (R >= Limit);
            Pick = R % Total;
        }

        for (std::size_t I = 0; I < Weights.size(); ++I)
        {
            if (Weights[I] > 0 && Filter(I))
            {
                if (Pick < Weights[I])
                {
                    return static_cast<int32>(I);
                }
                Pick -= Weights[I];
            }
        }
        return -1; // unreachable
    }

    inline int32 SelectWeighted(const std::vector<uint32>& Weights, FPcg32& Rng)
    {
        return SelectWeighted(Weights, Rng, [](std::size_t) { return true; });
    }
}
