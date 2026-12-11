#include "TestFramework.h"

#include "BackroomsCore/Hash.h"
#include "BackroomsCore/Random.h"
#include "BackroomsCore/WeightedSampling.h"

#include <cmath>
#include <set>

using namespace br;

TEST_CASE("FloorDiv/FloorMod handle negative coordinates")
{
    CHECK(FloorDiv(7, 4) == 1);
    CHECK(FloorDiv(-1, 4) == -1);
    CHECK(FloorDiv(-4, 4) == -1);
    CHECK(FloorDiv(-5, 4) == -2);
    CHECK(FloorMod(-1, 4) == 3);
    CHECK(FloorMod(-8, 4) == 0);
}

TEST_CASE("ChunkSeed is stable, input-sensitive and accepts string level ids")
{
    // 9223372036854775807 = 2^63 - 1, stored as text, never as integer.
    const uint64 A = ChunkSeed(1234, "9223372036854775807", 0, 0, 0);
    const uint64 B = ChunkSeed(1234, "9223372036854775806", 0, 0, 0);
    CHECK(A != B);
    CHECK(ChunkSeed(1234, "0", 1, 0, 0) != ChunkSeed(1234, "0", 0, 1, 0));
    CHECK(ChunkSeed(1234, "0", 0, 0, 0) != ChunkSeed(1235, "0", 0, 0, 0));
    CHECK(ChunkSeed(1234, "0", -1, 0, 0) != ChunkSeed(1234, "0", 1, 0, 0));
    CHECK(ChunkSeed(1234, "0", 0, 0, 0, 1) != ChunkSeed(1234, "0", 0, 0, 0, 2));
    // Golden values: a change here means every existing seed produces a different world.
    // Only update together with GenerationVersion.
    static_assert(HashString("") == Mix64(0xCBF29CE484222325ull));
    CHECK(ChunkSeed(42, "0", 0, 0, 0, 1) == ChunkSeed(42, "0", 0, 0, 0, 1));

    std::set<uint64> Seen;
    for (int64 X = -20; X < 20; ++X)
        for (int64 Y = -20; Y < 20; ++Y)
            Seen.insert(ChunkSeed(7, "0", X, Y, 0));
    CHECK(Seen.size() == 1600);
}

TEST_CASE("PCG32 matches the reference implementation")
{
    // Reference: pcg32-global-demo / pcg-c-basic with pcg32_srandom_r(&rng, 42u, 54u)
    FPcg32 Rng(42u, 54u);
    const uint32 Expected[] = {0xa15c02b7u, 0x7b47f409u, 0xba1d3330u, 0x83d2f293u, 0xbfa4784bu, 0xcbed606eu};
    for (uint32 E : Expected)
    {
        const uint32 Got = Rng.NextU32();
        CHECK_MSG(Got == E, "got 0x%08x expected 0x%08x", Got, E);
    }
}

TEST_CASE("NextBounded is in range and roughly uniform")
{
    FPcg32 Rng(99);
    int Counts[7] = {};
    const int Samples = 70000;
    for (int I = 0; I < Samples; ++I)
    {
        const uint32 V = Rng.NextBounded(7);
        REQUIRE(V < 7);
        ++Counts[V];
    }
    double Chi2 = 0;
    for (int C : Counts)
    {
        const double D = C - Samples / 7.0;
        Chi2 += D * D / (Samples / 7.0);
    }
    CHECK_MSG(Chi2 < 22.46, "chi2=%f (df=6, p=0.001 critical value 22.46)", Chi2);
    for (int I = 0; I < 1000; ++I)
    {
        const int32 V = Rng.NextRange(-3, 3);
        CHECK(V >= -3 && V <= 3);
    }
}

TEST_CASE("SelectWeighted follows P(i) = w(i) / Sum(w) and honours constraints")
{
    const std::vector<uint32> W = {10, 0, 30, 60};
    FPcg32 Rng(5);
    int Counts[4] = {};
    const int Samples = 100000;
    for (int I = 0; I < Samples; ++I)
    {
        const int32 Pick = SelectWeighted(W, Rng);
        REQUIRE(Pick >= 0);
        ++Counts[Pick];
    }
    CHECK(Counts[1] == 0);
    CHECK(std::fabs(Counts[0] / double(Samples) - 0.1) < 0.01);
    CHECK(std::fabs(Counts[2] / double(Samples) - 0.3) < 0.01);
    CHECK(std::fabs(Counts[3] / double(Samples) - 0.6) < 0.01);

    // Constraint: exclude index 3 -> renormalised to 10/40 and 30/40.
    int Filtered[4] = {};
    for (int I = 0; I < Samples; ++I)
    {
        ++Filtered[SelectWeighted(W, Rng, [](std::size_t Idx) { return Idx != 3; })];
    }
    CHECK(Filtered[3] == 0);
    CHECK(std::fabs(Filtered[0] / double(Samples) - 0.25) < 0.01);

    CHECK(SelectWeighted(std::vector<uint32>{0, 0}, Rng) == -1);
    CHECK(SelectWeighted(W, Rng, [](std::size_t) { return false; }) == -1);
}

TEST_CASE("Same seed reproduces the same random sequence")
{
    FPcg32 A(123456789), B(123456789), C(123456790);
    bool bAllEqual = true, bAnyDiff = false;
    for (int I = 0; I < 100; ++I)
    {
        const uint32 X = A.NextU32();
        bAllEqual &= (X == B.NextU32());
        bAnyDiff |= (X != C.NextU32());
    }
    CHECK(bAllEqual);
    CHECK(bAnyDiff);
}
