// Seeded pseudorandom number generation with a fully specified algorithm.
// std::mt19937 is portable, but std::uniform_int_distribution etc. are implementation-defined,
// so all bounded sampling is implemented here explicitly.
#pragma once

#include "BackroomsCore/Hash.h"

namespace br
{
    /** PCG32 (XSH-RR). 64-bit state, 32-bit output. Small, fast and statistically solid. */
    class FPcg32
    {
    public:
        explicit FPcg32(uint64 Seed = 0x853C49E6748FEA9Bull, uint64 Stream = 0xDA3E39CB94B95BDBull)
        {
            Reseed(Seed, Stream);
        }

        void Reseed(uint64 Seed, uint64 Stream = 0xDA3E39CB94B95BDBull)
        {
            State = 0;
            Inc = (Stream << 1u) | 1u;
            NextU32();
            State += Seed;
            NextU32();
        }

        uint32 NextU32()
        {
            const uint64 Old = State;
            State = Old * 6364136223846793005ull + Inc;
            const uint32 XorShifted = static_cast<uint32>(((Old >> 18u) ^ Old) >> 27u);
            const uint32 Rot = static_cast<uint32>(Old >> 59u);
            return (XorShifted >> Rot) | (XorShifted << ((~Rot + 1u) & 31u));
        }

        uint64 NextU64()
        {
            const uint64 Hi = NextU32();
            return (Hi << 32) | NextU32();
        }

        /** Unbiased integer in [0, Bound). Lemire's multiply-shift with rejection. Bound must be > 0. */
        uint32 NextBounded(uint32 Bound)
        {
            uint64 M = static_cast<uint64>(NextU32()) * Bound;
            uint32 Low = static_cast<uint32>(M);
            if (Low < Bound)
            {
                const uint32 Threshold = (~Bound + 1u) % Bound;
                while (Low < Threshold)
                {
                    M = static_cast<uint64>(NextU32()) * Bound;
                    Low = static_cast<uint32>(M);
                }
            }
            return static_cast<uint32>(M >> 32);
        }

        /** Unbiased integer in [Min, Max] (inclusive). */
        int32 NextRange(int32 Min, int32 Max)
        {
            return Min + static_cast<int32>(NextBounded(static_cast<uint32>(Max - Min) + 1u));
        }

        /**
         * Float in [0,1) for presentation-only use (audio jitter, flicker timing...).
         * Never feed this into layout decisions.
         */
        float NextFloat01()
        {
            return static_cast<float>(NextU32() >> 8) * (1.0f / 16777216.0f);
        }

    private:
        uint64 State = 0;
        uint64 Inc = 1;
    };
}
