// BackroomsCore - engine-independent deterministic gameplay core.
// This library must compile both inside Unreal Build Tool (as module "BackroomsCore")
// and standalone with CMake (for unit tests / CI / command line tools).
//
// Rules for code in this module:
//  * No Unreal headers. Only the C++ standard library.
//  * No exceptions, no RTTI (UE builds with both disabled).
//  * No floating point in anything that decides world layout. Floating point results can
//    differ between compilers / optimisation flags (/fp:fast, FMA contraction), which would
//    break the "same seed -> same world" guarantee between client and server builds.
#pragma once

#include <cstdint>

#if !defined(BACKROOMSCORE_API)
#define BACKROOMSCORE_API
#endif

namespace br
{
    using int32 = std::int32_t;
    using int64 = std::int64_t;
    using uint32 = std::uint32_t;
    using uint64 = std::uint64_t;

    /** Bumped whenever any generation rule changes in a way that alters output for an existing seed. */
    inline constexpr uint32 GenerationVersion = 1;

    /** Floor division that is correct for negative numerators (C++ '/' truncates toward zero). */
    constexpr int64 FloorDiv(int64 A, int64 B)
    {
        const int64 Q = A / B;
        const int64 R = A % B;
        return (R != 0 && ((R < 0) != (B < 0))) ? Q - 1 : Q;
    }

    constexpr int64 FloorMod(int64 A, int64 B)
    {
        return A - FloorDiv(A, B) * B;
    }
}
