#include "TestFramework.h"

#include "BackroomsCore/Wfc.h"

#include <cmath>

using namespace br;

TEST_CASE("FixedLog2Q16 is accurate")
{
    CHECK(FixedLog2Q16(1) == 0);
    CHECK(FixedLog2Q16(2) == 65536);
    CHECK(FixedLog2Q16(1024) == 10 * 65536);
    CHECK(FixedLog2Q16(1ull << 40) == 40ll * 65536);
    for (uint64 X : {3ull, 5ull, 7ull, 100ull, 12345ull, 999999937ull, 0xFFFFFFFFFFull})
    {
        const double Exact = std::log2(static_cast<double>(X)) * 65536.0;
        const double Got = static_cast<double>(FixedLog2Q16(X));
        CHECK_MSG(std::fabs(Exact - Got) <= 2.0, "x=%llu exact=%f got=%f", static_cast<unsigned long long>(X), Exact, Got);
    }
}

TEST_CASE("Weighted entropy matches H = ln(Sum w) - Sum(w ln w)/Sum w (rescaled to base 2)")
{
    FWfcTileSet T;
    T.AddTile("a", 1);
    T.AddTile("b", 1);
    T.AddTile("c", 2);
    T.AddTile("d", 50);
    CHECK(WeightedEntropyQ16(T, 0b0001) == 0);
    CHECK(std::llabs(WeightedEntropyQ16(T, 0b0011) - 65536) <= 2); // two equal options -> 1 bit

    const double W[] = {1, 1, 2, 50};
    double SumW = 0, SumWLnW = 0;
    for (double w : W) { SumW += w; SumWLnW += w * std::log(w); }
    const double HLn = std::log(SumW) - SumWLnW / SumW;
    const double Expected = HLn / std::log(2.0) * 65536.0;
    const double Got = static_cast<double>(WeightedEntropyQ16(T, 0b1111));
    CHECK_MSG(std::fabs(Expected - Got) < 8.0, "expected %f got %f", Expected, Got);
    // A dominant weight lowers entropy compared with balanced options.
    CHECK(WeightedEntropyQ16(T, 0b1100) < WeightedEntropyQ16(T, 0b0011));
}

namespace
{
    FWfcTileSet ThreeColouring()
    {
        FWfcTileSet T;
        T.AddTile("r", 3);
        T.AddTile("g", 2);
        T.AddTile("b", 1);
        T.AllowAll();
        for (int32 I = 0; I < 3; ++I) T.ForbidAdjacent(I, I);
        return T;
    }
}

TEST_CASE("WFC solves, respects adjacency and is deterministic")
{
    const FWfcTileSet T = ThreeColouring();
    int Solved = 0;
    uint32 TotalBacktracks = 0;
    for (uint64 Seed = 0; Seed < 50; ++Seed)
    {
        FWfcOptions O;
        O.Width = 24;
        O.Height = 24;
        O.Seed = Seed;
        const FWfcResult R = SolveWfc(T, O);
        if (!R.bSuccess) continue;
        ++Solved;
        TotalBacktracks += R.Backtracks;
        CHECK(ValidateWfcGrid(T, O.Width, O.Height, R.Tiles));
        const FWfcResult R2 = SolveWfc(T, O);
        CHECK(R2.Tiles == R.Tiles);
    }
    CHECK_MSG(Solved == 50, "solved %d/50", Solved);
    std::printf("    (3-colouring 24x24: total backtracks over 50 seeds = %u)\n", TotalBacktracks);
}

TEST_CASE("WFC propagation removes options that have no support")
{
    // 1x3 strip. The heavily weighted tile A would be picked by a greedy collapse, but arc consistency
    // must remove it from the middle cell because nothing may follow A except A/B and the right cell is C.
    FWfcTileSet T;
    const int32 A = T.AddTile("A", 1000); // heavily preferred -> chosen first
    const int32 B = T.AddTile("B", 1);
    const int32 C = T.AddTile("C", 1);
    T.Allow(A, 0, A);
    T.Allow(B, 0, C);
    T.Allow(C, 0, B);
    T.Allow(A, 0, B);
    // Constrain: left cell {A,C}, middle {A,B}, right {C}
    FWfcOptions O;
    O.Width = 3;
    O.Height = 1;
    O.InitialDomains = {(1ull << A) | (1ull << C), (1ull << A) | (1ull << B), (1ull << C)};
    const FWfcResult R = SolveWfc(T, O);
    REQUIRE(R.bSuccess);
    CHECK(ValidateWfcGrid(T, 3, 1, R.Tiles));
    CHECK(R.Tiles[1] == B);
    CHECK(R.Tiles[0] == A); // left may be A or C; A carries 1000x the weight
}

TEST_CASE("WFC backtracking recovers where greedy collapse alone fails")
{
    // Random sparse rule sets on a small grid: arc consistency alone cannot see far enough ahead,
    // so some runs hit contradictions. With backtracking they must still produce valid grids,
    // and some of those must be runs that fail when backtracking is disabled.
    int Recovered = 0, Solved = 0;
    for (uint64 RuleSeed = 0; RuleSeed < 200; ++RuleSeed)
    {
        FWfcTileSet T;
        for (int32 I = 0; I < 5; ++I) T.AddTile("t", 1 + static_cast<uint32>(HashValues(RuleSeed, I) % 5));
        for (int32 A = 0; A < 5; ++A)
            for (int32 Dir = 0; Dir < 2; ++Dir)
                for (int32 B = 0; B < 5; ++B)
                    if (HashChance(HashValues(RuleSeed, A, Dir, B, 7), 420)) T.Allow(A, Dir, B);
        FWfcOptions O;
        O.Width = 8;
        O.Height = 8;
        O.Seed = RuleSeed;
        O.MaxBacktracks = 5000;
        const FWfcResult R = SolveWfc(T, O);
        if (!R.bSuccess) continue;
        ++Solved;
        CHECK(ValidateWfcGrid(T, 8, 8, R.Tiles));
        if (R.Backtracks > 0)
        {
            FWfcOptions NoBt = O;
            NoBt.MaxBacktracks = 0;
            if (!SolveWfc(T, NoBt).bSuccess) ++Recovered;
        }
    }
    std::printf("    (random rule sets: %d solved, %d only solvable thanks to backtracking)\n", Solved, Recovered);
    CHECK(Solved > 0);
    CHECK(Recovered > 0);
}

TEST_CASE("WFC reports failure for unsatisfiable rules instead of producing broken output")
{
    FWfcTileSet T;
    const int32 A = T.AddTile("A", 1);
    // A may not neighbour anything, including itself, in +X.
    T.Allow(A, 1, A);
    FWfcOptions O;
    O.Width = 2;
    O.Height = 2;
    const FWfcResult R = SolveWfc(T, O);
    CHECK(!R.bSuccess);
}
