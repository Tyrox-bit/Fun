#include "TestFramework.h"

#include "BackroomsCore/ChunkStreaming.h"

using namespace br;

TEST_CASE("Streaming loads nearest first, respects budget and hysteresis")
{
    FStreamingParams P;
    P.LoadRadius = 1;
    P.UnloadRadius = 2;
    P.MaxLoadsPerUpdate = 4;
    P.MaxUnloadsPerUpdate = 100;
    FChunkStreamer S(P);

    FStreamingPlan Plan = S.Update({{0, 0}});
    REQUIRE(Plan.ToLoad.size() == 4);
    CHECK((Plan.ToLoad[0] == FChunkCoord{0, 0}));
    CHECK(Plan.PendingLoads == 5);
    Plan = S.Update({{0, 0}});
    CHECK(Plan.ToLoad.size() == 4);
    Plan = S.Update({{0, 0}});
    CHECK(Plan.ToLoad.size() == 1);
    CHECK(S.Loaded().size() == 9);

    // Step one chunk east: nothing within UnloadRadius 2 is dropped.
    P.MaxLoadsPerUpdate = 100;
    FChunkStreamer S2(P);
    S2.Update({{0, 0}});
    Plan = S2.Update({{1, 0}});
    CHECK(Plan.ToUnload.empty());
    CHECK(Plan.ToLoad.size() == 3);
    // Walk far away: old chunks unload.
    Plan = S2.Update({{10, 0}});
    CHECK(Plan.ToUnload.size() == 12);
    CHECK(S2.Loaded().size() == 9);
}

TEST_CASE("Streaming merges observers and is deterministic")
{
    FStreamingParams P;
    P.LoadRadius = 2;
    P.MaxLoadsPerUpdate = 1000;
    FChunkStreamer A(P), B(P);
    const auto PA = A.Update({{0, 0}, {3, 0}, {0, 0}});
    const auto PB = B.Update({{0, 0}, {3, 0}, {0, 0}});
    CHECK(PA.ToLoad == PB.ToLoad);
    CHECK(A.Loaded().size() == 5 * 8); // x in [-2,5], y in [-2,2]
}

TEST_CASE("Streaming: chunks built synchronously are not loaded twice")
{
    FStreamingParams P;
    P.LoadRadius = 1;
    P.MaxLoadsPerUpdate = 100;
    FChunkStreamer S(P);
    S.MarkLoaded({0, 0});
    CHECK(S.IsLoaded({0, 0}));
    const auto Plan = S.Update({{0, 0}});
    CHECK(Plan.ToLoad.size() == 8);
    for (const auto& C : Plan.ToLoad) CHECK(!(C == FChunkCoord{0, 0}));
}
