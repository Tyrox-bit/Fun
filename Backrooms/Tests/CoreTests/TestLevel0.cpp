#include "TestFramework.h"

#include "BackroomsCore/Level0Layout.h"

#include <chrono>
#include <deque>
#include <map>
#include <set>

using namespace br;

namespace
{
    /** Assembles a rectangular block of chunks into one global cell grid for whole-region checks. */
    struct FRegion
    {
        int64 Cx0, Cy0;
        int32 ChunksX, ChunksY, N, W, H;
        std::vector<uint8_t> WallV, WallH; // (H) x (W+1) / (H+1) x (W)
        std::vector<ECeilingTile> Ceiling;
        std::vector<FLevel0Chunk> Chunks;

        FRegion(const FLevel0Generator& Gen, int64 InCx0, int64 InCy0, int32 InChunksX, int32 InChunksY)
            : Cx0(InCx0), Cy0(InCy0), ChunksX(InChunksX), ChunksY(InChunksY), N(Gen.Params().ChunkCells)
        {
            W = ChunksX * N;
            H = ChunksY * N;
            WallV.assign(H * (W + 1), 1); // outer east boundary stays closed
            WallH.assign((H + 1) * W, 1); // outer north boundary stays closed
            Ceiling.assign(W * H, ECeilingTile::Plain);
            for (int32 Cy = 0; Cy < ChunksY; ++Cy)
            {
                for (int32 Cx = 0; Cx < ChunksX; ++Cx)
                {
                    Chunks.push_back(Gen.GenerateChunk(Cx0 + Cx, Cy0 + Cy));
                    const FLevel0Chunk& C = Chunks.back();
                    for (int32 Ly = 0; Ly < N; ++Ly)
                    {
                        for (int32 Lx = 0; Lx < N; ++Lx)
                        {
                            const int32 X = Cx * N + Lx;
                            const int32 Y = Cy * N + Ly;
                            WallV[Y * (W + 1) + X] = C.WallV[Ly * N + Lx];
                            WallH[Y * W + X] = C.WallH[Ly * N + Lx];
                            Ceiling[Y * W + X] = C.Ceiling[Ly * N + Lx];
                        }
                    }
                }
            }
            // Region's own west/south border: close it so the BFS stays inside.
            for (int32 Y = 0; Y < H; ++Y) WallV[Y * (W + 1)] = 1;
            for (int32 X = 0; X < W; ++X) WallH[X] = 1;
        }

        int32 ReachableFrom(int32 X, int32 Y) const
        {
            std::vector<uint8_t> Seen(W * H, 0);
            std::deque<std::pair<int32, int32>> Q{{X, Y}};
            Seen[Y * W + X] = 1;
            int32 Count = 0;
            while (!Q.empty())
            {
                const auto [Cx, Cy] = Q.front();
                Q.pop_front();
                ++Count;
                auto Visit = [&](int32 Nx, int32 Ny)
                {
                    if (!Seen[Ny * W + Nx]) { Seen[Ny * W + Nx] = 1; Q.push_back({Nx, Ny}); }
                };
                if (Cx + 1 < W && !WallV[Cy * (W + 1) + Cx + 1]) Visit(Cx + 1, Cy);
                if (Cx > 0 && !WallV[Cy * (W + 1) + Cx]) Visit(Cx - 1, Cy);
                if (Cy + 1 < H && !WallH[(Cy + 1) * W + Cx]) Visit(Cx, Cy + 1);
                if (Cy > 0 && !WallH[Cy * W + Cx]) Visit(Cx, Cy - 1);
            }
            return Count;
        }
    };

    uint64 LayoutOnlyHash(const FLevel0Chunk& C)
    {
        uint64 H = 1;
        for (uint8_t V : C.WallV) H = HashCombine(H, V);
        for (uint8_t V : C.WallH) H = HashCombine(H, V);
        return H;
    }
}

TEST_CASE("Level 0: identical seed reproduces identical chunks; different seeds differ")
{
    const FLevel0Generator A(1234), B(1234), C(1235);
    int Differences = 0;
    for (int64 Cy = -2; Cy <= 2; ++Cy)
    {
        for (int64 Cx = -2; Cx <= 2; ++Cx)
        {
            CHECK(A.GenerateChunk(Cx, Cy).Fingerprint() == B.GenerateChunk(Cx, Cy).Fingerprint());
            Differences += A.GenerateChunk(Cx, Cy).Fingerprint() != C.GenerateChunk(Cx, Cy).Fingerprint();
        }
    }
    CHECK(Differences == 25);
    // Generation order / history must not matter (stateless generator).
    const uint64 Before = A.GenerateChunk(3, -7).Fingerprint();
    for (int I = 0; I < 5; ++I) A.GenerateChunk(I, I);
    CHECK(A.GenerateChunk(3, -7).Fingerprint() == Before);
}

TEST_CASE("Level 0: a 7x7 chunk region (incl. negative coords) is fully connected")
{
    for (uint64 Seed : {1ull, 77ull, 0xDEADBEEFull})
    {
        const FLevel0Generator Gen(Seed);
        const FRegion R(Gen, -3, -3, 7, 7);
        const int32 Reached = R.ReachableFrom(R.W / 2, R.H / 2);
        CHECK_MSG(Reached == R.W * R.H, "seed %llu: reached %d of %d cells", static_cast<unsigned long long>(Seed), Reached, R.W * R.H);
    }
}

TEST_CASE("Level 0: every chunk side has an opening and boundary edges are owner-independent")
{
    const FLevel0Generator Gen(42);
    const int32 N = Gen.Params().ChunkCells;
    for (int64 Cy = -4; Cy <= 4; ++Cy)
    {
        for (int64 Cx = -4; Cx <= 4; ++Cx)
        {
            const FLevel0Chunk C = Gen.GenerateChunk(Cx, Cy);
            bool bWestOpen = false, bSouthOpen = false;
            for (int32 I = 0; I < N; ++I)
            {
                bWestOpen |= C.WallV[I * N] == 0;
                bSouthOpen |= C.WallH[I] == 0;
                // The owner's stored state equals the public boundary function the neighbour evaluates.
                CHECK(C.WallV[I * N] == (Gen.BoundaryWallV(Cx * N, Cy * N + I) ? 1 : 0));
                CHECK(C.WallH[I] == (Gen.BoundaryWallH(Cx * N + I, Cy * N) ? 1 : 0));
            }
            CHECK(bWestOpen);
            CHECK(bSouthOpen);
        }
    }
}

TEST_CASE("Level 0: ceiling fixtures never touch, also across chunk seams; coverage is dense")
{
    const FLevel0Generator Gen(9001);
    const FRegion R(Gen, -2, -2, 5, 5);
    int32 Adjacent = 0, Lights = 0, Covered = 0, Unsolved = 0;
    uint32 Backtracks = 0;
    for (const FLevel0Chunk& C : R.Chunks)
    {
        Unsolved += C.bCeilingSolved ? 0 : 1;
        Backtracks += C.CeilingBacktracks;
    }
    for (int32 Y = 0; Y < R.H; ++Y)
    {
        for (int32 X = 0; X < R.W; ++X)
        {
            const bool bLight = IsLightTile(R.Ceiling[Y * R.W + X]);
            Lights += bLight;
            if (bLight && X + 1 < R.W && IsLightTile(R.Ceiling[Y * R.W + X + 1])) ++Adjacent;
            if (bLight && Y + 1 < R.H && IsLightTile(R.Ceiling[(Y + 1) * R.W + X])) ++Adjacent;
            bool bNear = false;
            for (int32 Dy = -1; Dy <= 1 && !bNear; ++Dy)
                for (int32 Dx = -1; Dx <= 1 && !bNear; ++Dx)
                {
                    const int32 Nx = X + Dx, Ny = Y + Dy;
                    bNear = Nx >= 0 && Ny >= 0 && Nx < R.W && Ny < R.H && IsLightTile(R.Ceiling[Ny * R.W + Nx]);
                }
            Covered += bNear;
        }
    }
    const double Coverage = double(Covered) / (R.W * R.H);
    std::printf("    (lights: %d of %d cells, coverage(3x3)=%.3f, unsolved chunks=%d, backtracks=%u)\n",
                Lights, R.W * R.H, Coverage, Unsolved, Backtracks);
    CHECK(Adjacent == 0);
    CHECK(Unsolved == 0);
    CHECK_MSG(Coverage >= 0.95, "coverage %.3f", Coverage);
}

TEST_CASE("Level 0: no repeated chunk layouts, sane room statistics, consistent segments and pillars")
{
    const FLevel0Generator Gen(31337);
    const int32 N = Gen.Params().ChunkCells;
    std::set<uint64> Layouts;
    int64 WallEdges = 0, SegmentCells = 0, Repairs = 0, Pillars = 0, Cells = 0;
    std::map<std::pair<int64, int64>, int32> RoomCells;
    const auto T0 = std::chrono::steady_clock::now();
    int32 Count = 0;
    for (int64 Cy = -10; Cy < 10; ++Cy)
    {
        for (int64 Cx = -10; Cx < 10; ++Cx)
        {
            const FLevel0Chunk C = Gen.GenerateChunk(Cx, Cy);
            ++Count;
            Layouts.insert(LayoutOnlyHash(C));
            for (uint8_t V : C.WallV) WallEdges += V;
            for (uint8_t V : C.WallH) WallEdges += V;
            for (const FWallSegment& S : C.Walls) SegmentCells += S.Length;
            Repairs += C.RepairOpenings;
            Pillars += static_cast<int64>(C.Pillars.size());
            for (const auto& [Px, Py] : C.Pillars)
            {
                const int32 Lx = static_cast<int32>(Px - C.OriginCellX());
                const int32 Ly = static_cast<int32>(Py - C.OriginCellY());
                CHECK(Lx >= 1 && Ly >= 1 && Lx < N && Ly < N);
                CHECK(!C.WallV[Ly * N + Lx] && !C.WallV[(Ly - 1) * N + Lx] && !C.WallH[Ly * N + Lx] && !C.WallH[Ly * N + Lx - 1]);
            }
            if (Cx >= -2 && Cx < 2 && Cy >= -2 && Cy < 2)
            {
                for (int32 Ly = 0; Ly < N; ++Ly)
                    for (int32 Lx = 0; Lx < N; ++Lx)
                    {
                        const FRoomSeed Room = Gen.RoomOf(C.OriginCellX() + Lx, C.OriginCellY() + Ly);
                        ++RoomCells[{Room.LatticeX, Room.LatticeY}];
                        ++Cells;
                    }
            }
        }
    }
    const double MsPerChunk = std::chrono::duration<double, std::milli>(std::chrono::steady_clock::now() - T0).count() / Count;
    CHECK(Layouts.size() == static_cast<std::size_t>(Count));
    CHECK(WallEdges == SegmentCells);
    const double AvgRoom = double(Cells) / static_cast<double>(RoomCells.size());
    std::printf("    (%d chunks, %.2f ms/chunk, wall edges/chunk %.1f, repairs/chunk %.2f, pillars %lld, avg room cells %.1f)\n",
                Count, MsPerChunk, double(WallEdges) / Count, double(Repairs) / Count, static_cast<long long>(Pillars), AvgRoom);
    CHECK(AvgRoom > 20.0 && AvgRoom < 120.0); // roughly 30..180 m2 with 1.22 m cells
    CHECK(MsPerChunk < 20.0);
}

TEST_CASE("Level 0: every L/T/X wall junction has exactly one corner post across chunk seams")
{
    const FLevel0Generator Gen(2024);
    const FRegion R(Gen, -2, -2, 5, 5);
    std::map<std::pair<int64, int64>, int32> Posts;
    for (const FLevel0Chunk& C : R.Chunks)
        for (const auto& P : C.CornerPosts) ++Posts[P];
    int32 Missing = 0, Stale = 0, Duplicates = 0;
    // Check interior corners of the region (x, y in [1, W-1]) so that all four incident edges are known.
    for (int32 Y = 1; Y < R.H; ++Y)
    {
        for (int32 X = 1; X < R.W; ++X)
        {
            const bool N = R.WallV[Y * (R.W + 1) + X] != 0;
            const bool S = R.WallV[(Y - 1) * (R.W + 1) + X] != 0;
            const bool E = R.WallH[Y * R.W + X] != 0;
            const bool W = R.WallH[Y * R.W + X - 1] != 0;
            const int32 Count = int32(N) + int32(S) + int32(E) + int32(W);
            const bool bNeeds = Count >= 3 || (Count == 2 && !((N && S) || (E && W)));
            const auto It = Posts.find({R.Cx0 * R.N + X, R.Cy0 * R.N + Y});
            const int32 Have = It == Posts.end() ? 0 : It->second;
            Duplicates += Have > 1;
            Missing += bNeeds && Have == 0;
            Stale += !bNeeds && Have > 0;
        }
    }
    std::printf("    (posts: %zu, stale (junction removed by a neighbour's repair) = %d)\n", Posts.size(), Stale);
    CHECK(Duplicates == 0);
    CHECK(Missing == 0);
    CHECK(Stale * 100 <= static_cast<int32>(Posts.size())); // < 1 % harmless leftovers
}

TEST_CASE("Level 0: strict mode disables ceiling set dressing")
{
    FLevel0Params P;
    P.bCeilingSetDressing = false;
    const FLevel0Generator Gen(5, P);
    for (int64 I = 0; I < 10; ++I)
    {
        const FLevel0Chunk C = Gen.GenerateChunk(I, -I);
        for (ECeilingTile T : C.Ceiling)
        {
            CHECK(T == ECeilingTile::Plain || T == ECeilingTile::Light);
        }
        for (ECeilingPanel T : C.Panels)
        {
            CHECK(T == ECeilingPanel::Tile || T == ECeilingPanel::Troffer);
        }
    }
}

TEST_CASE("Level 0: ceiling panels follow their cell type; displaced panels are rare and physically sane")
{
    const FLevel0Generator Gen(0xCE111ull);
    int32 PlainCells = 0, Displaced = 0;
    for (int64 Cy = -3; Cy <= 3; ++Cy)
    {
        for (int64 Cx = -3; Cx <= 3; ++Cx)
        {
            const FLevel0Chunk C = Gen.GenerateChunk(Cx, Cy);
            CHECK(C.Panels.size() == static_cast<size_t>(C.N) * C.N * 4);
            for (int32 Ly = 0; Ly < C.N; ++Ly)
            {
                for (int32 Lx = 0; Lx < C.N; ++Lx)
                {
                    const ECeilingTile Type = C.Ceiling[Ly * C.N + Lx];
                    int32 Count[static_cast<int32>(ECeilingPanel::Count)] = {};
                    for (int32 Sub = 0; Sub < 4; ++Sub) ++Count[static_cast<int32>(C.Panels[(Ly * C.N + Lx) * 4 + Sub])];
                    const int32 Troffers = Count[static_cast<int32>(ECeilingPanel::Troffer)];
                    if (IsLightTile(Type))
                    {
                        // The 2 x 4 ft fixture fills exactly the west column.
                        CHECK(C.Panel(Lx, Ly, 0, 0) == ECeilingPanel::Troffer);
                        CHECK(C.Panel(Lx, Ly, 0, 1) == ECeilingPanel::Troffer);
                        CHECK(Troffers == 2);
                        CHECK(Count[static_cast<int32>(ECeilingPanel::Tile)] == 2);
                        continue;
                    }
                    CHECK(Troffers == 0);
                    CHECK(Count[static_cast<int32>(ECeilingPanel::Missing)] == (Type == ECeilingTile::Missing ? 1 : 0));
                    CHECK(Count[static_cast<int32>(ECeilingPanel::Stained)] == (Type == ECeilingTile::Stained ? 1 : 0));
                    const int32 D = Count[static_cast<int32>(ECeilingPanel::Displaced)];
                    CHECK(D <= 1);
                    CHECK(D == 0 || Type == ECeilingTile::Plain);
                    if (Type == ECeilingTile::Plain) ++PlainCells;
                    if (D == 1)
                    {
                        ++Displaced;
                        const FCeilingPanelPose Pose = C.DisplacedPanelPose(Lx, Ly);
                        CHECK(Pose.PivotEdge < 4);
                        CHECK(Pose.RaiseMm >= PanelRaiseMinMm && Pose.RaiseMm <= PanelRaiseMaxMm);
                    }
                }
            }
        }
    }
    const double Rate = PlainCells > 0 ? static_cast<double>(Displaced) / PlainCells : 0.0;
    std::printf("    (displaced panels: %d of %d plain cells = %.2f %%)\n", Displaced, PlainCells, Rate * 100.0);
    CHECK(Displaced > 0);
    CHECK(Rate > 0.015 && Rate < 0.045); // DisplacedPanelPerMille = 30
}
