#include "BackroomsCore/Level0Layout.h"

#include <algorithm>
#include <numeric>
#include <tuple>

namespace br
{
    namespace
    {
        constexpr uint64 SaltRoom = 0x524F4F4Dull;   // "ROOM"
        constexpr uint64 SaltEdgeV = 0x45444756ull;  // "EDGV"
        constexpr uint64 SaltEdgeH = 0x45444748ull;  // "EDGH"
        constexpr uint64 SaltMerge = 0x4D524745ull;  // "MRGE"
        constexpr uint64 SaltPillar = 0x50494C4Cull; // "PILL"

        int64 Abs64(int64 V) { return V < 0 ? -V : V; }

        struct FUnionFind
        {
            std::vector<int32> Parent;
            explicit FUnionFind(int32 N) : Parent(N) { std::iota(Parent.begin(), Parent.end(), 0); }
            int32 Find(int32 X)
            {
                while (Parent[X] != X)
                {
                    Parent[X] = Parent[Parent[X]];
                    X = Parent[X];
                }
                return X;
            }
            bool Union(int32 A, int32 B)
            {
                A = Find(A);
                B = Find(B);
                if (A == B) return false;
                // Deterministic: smaller index becomes the root.
                if (B < A) std::swap(A, B);
                Parent[B] = A;
                return true;
            }
        };
    }

    uint64 FLevel0Chunk::Fingerprint() const
    {
        uint64 H = HashValues(0xF1A9ull, ChunkX, ChunkY, N);
        for (uint8_t V : WallV) H = HashCombine(H, V);
        for (uint8_t V : WallH) H = HashCombine(H, V);
        for (ECeilingTile T : Ceiling) H = HashCombine(H, static_cast<uint64>(T));
        for (ECeilingPanel T : Panels) H = HashCombine(H, static_cast<uint64>(T));
        for (const auto& [X, Y] : Pillars) H = HashValues(H, X, Y);
        for (const auto& [X, Y] : CornerPosts) H = HashValues(H, X, Y);
        return H;
    }

    namespace
    {
        // Per-cell hash for ceiling panel decisions. Bits: [0,2) missing panel, [3,5) stained panel,
        // [6,8) displaced panel, [9,11) pivot edge, [12,..) lift. Kept identical to the first engine version.
        uint64 PanelCellHash(uint64 ChunkSeed, int32 Lx, int32 Ly) { return HashValues(ChunkSeed, Lx, Ly); }
        constexpr uint64 SaltDisplaced = 0xD15B1ACEull;
    }

    FCeilingPanelPose FLevel0Chunk::DisplacedPanelPose(int32 Lx, int32 Ly) const
    {
        const uint64 H = PanelCellHash(Seed, Lx, Ly);
        FCeilingPanelPose Pose;
        Pose.PivotEdge = static_cast<uint8_t>((H >> 9) % 4);
        Pose.RaiseMm = PanelRaiseMinMm + static_cast<int32>((H >> 12) % static_cast<uint64>(PanelRaiseMaxMm - PanelRaiseMinMm + 1));
        return Pose;
    }

    FLevel0Generator::FLevel0Generator(uint64 InWorldSeed, const FLevel0Params& InParams)
        : Seed(InWorldSeed)
        , LevelSeed(HashValues(InWorldSeed, HashString(Level0Id), GenerationVersion))
        , P(InParams)
    {
        P.ChunkCells = std::max(P.ChunkCells, 4);
        P.RoomSpacing = std::max(P.RoomSpacing, 2);
        P.ExtentMinQ8 = std::clamp(P.ExtentMinQ8, 256, 512);
        P.ExtentMaxQ8 = std::clamp(P.ExtentMaxQ8, P.ExtentMinQ8, 512); // <= 2*S keeps the +-2 lattice search exact
    }

    FRoomSeed FLevel0Generator::RoomOf(int64 Gx, int64 Gy) const
    {
        // Doubled coordinates keep everything integral: cell centre = 2g+1, seed centre = 2p+1.
        const int64 S = P.RoomSpacing;
        const int64 Li = FloorDiv(Gx, S);
        const int64 Lj = FloorDiv(Gy, S);
        const int64 Cx2 = 2 * Gx + 1;
        const int64 Cy2 = 2 * Gy + 1;
        const uint32 ExtentRange = static_cast<uint32>(P.ExtentMaxQ8 - P.ExtentMinQ8 + 1);

        FRoomSeed Best;
        bool bFound = false;
        // Half extents are at most 2*S, so seeds more than two lattice cells away can never cover this cell.
        for (int64 Dj = -2; Dj <= 2; ++Dj)
        {
            for (int64 Di = -2; Di <= 2; ++Di)
            {
                const int64 I = Li + Di;
                const int64 J = Lj + Dj;
                const uint64 H = HashValues(LevelSeed, SaltRoom, I, J);
                if (bFound && H <= Best.Hash)
                {
                    continue; // cannot beat the current owner's priority
                }
                const int64 Px2 = 2 * (I * S + static_cast<int64>(H % static_cast<uint64>(S))) + 1;
                const int64 Py2 = 2 * (J * S + static_cast<int64>((H >> 8) % static_cast<uint64>(S))) + 1;
                // Half extents in doubled units: 2 * S * Extent / 256.
                const int64 Hx2 = 2 * S * (P.ExtentMinQ8 + static_cast<int64>((H >> 16) % ExtentRange)) / 256;
                const int64 Hy2 = 2 * S * (P.ExtentMinQ8 + static_cast<int64>((H >> 28) % ExtentRange)) / 256;
                if (Abs64(Cx2 - Px2) <= Hx2 && Abs64(Cy2 - Py2) <= Hy2)
                {
                    bFound = true;
                    Best.LatticeX = I;
                    Best.LatticeY = J;
                    Best.Hash = H;
                }
            }
        }
        // bFound is always true when ExtentMinQ8 >= 256 (own lattice seed covers its lattice cell).
        Best.bOpenPlan = HashChance(Best.Hash >> 40, P.OpenPlanPerMille);
        Best.bPillars = HashChance(Mix64(Best.Hash ^ SaltPillar), P.PillarRoomPerMille);
        return Best;
    }

    uint64 FLevel0Generator::EdgeHashV(int64 Gx, int64 Gy) const { return HashValues(LevelSeed, SaltEdgeV, Gx, Gy); }
    uint64 FLevel0Generator::EdgeHashH(int64 Gx, int64 Gy) const { return HashValues(LevelSeed, SaltEdgeH, Gx, Gy); }

    bool FLevel0Generator::BaseWall(int64 Ax, int64 Ay, int64 Bx, int64 By, uint64 EdgeHash) const
    {
        const FRoomSeed A = RoomOf(Ax, Ay);
        const FRoomSeed B = RoomOf(Bx, By);
        if (A == B)
        {
            return false;
        }
        const uint64 PairHash = HashCombine(HashValues(LevelSeed, SaltMerge), std::min(A.Hash, B.Hash) ^ Mix64(std::max(A.Hash, B.Hash)));
        const uint32 MergeChance = (A.bOpenPlan || B.bOpenPlan) ? P.OpenPlanMergePerMille : P.MergePerMille;
        if (HashChance(PairHash, MergeChance))
        {
            // Merged rooms: the boundary mostly disappears, a few stubs of wall remain.
            return HashChance(EdgeHash, P.StubPerMille);
        }
        return !HashChance(EdgeHash >> 20, P.DoorPerMille);
    }

    bool FLevel0Generator::BaseWallV(int64 Gx, int64 Gy) const { return BaseWall(Gx - 1, Gy, Gx, Gy, EdgeHashV(Gx, Gy)); }
    bool FLevel0Generator::BaseWallH(int64 Gx, int64 Gy) const { return BaseWall(Gx, Gy - 1, Gx, Gy, EdgeHashH(Gx, Gy)); }

    std::vector<uint8_t> FLevel0Generator::BoundarySide(bool bVertical, int64 Fixed, int64 Start) const
    {
        const int32 N = P.ChunkCells;
        std::vector<uint8_t> Side(N);
        int32 MinIndex = 0;
        uint64 MinHash = ~0ull;
        bool bAnyOpen = false;
        for (int32 I = 0; I < N; ++I)
        {
            const bool bWall = bVertical ? BaseWallV(Fixed, Start + I) : BaseWallH(Start + I, Fixed);
            Side[I] = bWall ? 1 : 0;
            bAnyOpen |= !bWall;
            const uint64 H = bVertical ? EdgeHashV(Fixed, Start + I) : EdgeHashH(Start + I, Fixed);
            if (H < MinHash) { MinHash = H; MinIndex = I; }
        }
        if (!bAnyOpen)
        {
            Side[MinIndex] = 0; // fully walled side: force the min-hash edge open
        }
        return Side;
    }

    bool FLevel0Generator::BoundaryWallV(int64 Gx, int64 Gy) const
    {
        const int64 N = P.ChunkCells;
        const int64 Y0 = FloorDiv(Gy, N) * N;
        return BoundarySide(true, Gx, Y0)[static_cast<std::size_t>(Gy - Y0)] != 0;
    }

    bool FLevel0Generator::BoundaryWallH(int64 Gx, int64 Gy) const
    {
        const int64 N = P.ChunkCells;
        const int64 X0 = FloorDiv(Gx, N) * N;
        return BoundarySide(false, Gy, X0)[static_cast<std::size_t>(Gx - X0)] != 0;
    }

    FWfcTileSet FLevel0Generator::MakeCeilingTileSet(bool bSetDressing)
    {
        FWfcTileSet Tiles;
        Tiles.AddTile("Plain", 50);
        Tiles.AddTile("Stained", bSetDressing ? 5 : 0);
        Tiles.AddTile("Missing", bSetDressing ? 1 : 0);
        Tiles.AddTile("Light", 45);
        Tiles.AddTile("LightFlicker", bSetDressing ? 1 : 0);
        Tiles.AddTile("LightDead", bSetDressing ? 1 : 0);
        Tiles.AllowAll();
        const int32 Missing = static_cast<int32>(ECeilingTile::Missing);
        const int32 Lights[] = {static_cast<int32>(ECeilingTile::Light), static_cast<int32>(ECeilingTile::LightFlicker),
                                static_cast<int32>(ECeilingTile::LightDead)};
        for (int32 A : Lights)
        {
            for (int32 B : Lights)
            {
                Tiles.ForbidAdjacent(A, B); // fixtures never touch: realistic office spacing
            }
            Tiles.ForbidAdjacent(A, Missing); // a fixture needs an intact grid around it
        }
        Tiles.ForbidAdjacent(Missing, Missing);
        return Tiles;
    }

    FLevel0Chunk FLevel0Generator::GenerateChunk(int64 ChunkX, int64 ChunkY) const
    {
        const int32 N = P.ChunkCells;
        FLevel0Chunk C;
        C.ChunkX = ChunkX;
        C.ChunkY = ChunkY;
        C.N = N;
        C.Seed = ChunkSeed(Seed, Level0Id, ChunkX, ChunkY, 0);
        C.WallV.assign(N * N, 0);
        C.WallH.assign(N * N, 0);
        const int64 X0 = C.OriginCellX();
        const int64 Y0 = C.OriginCellY();

        // Steps 2+3: base walls, boundary guarantees.
        const std::vector<uint8_t> West = BoundarySide(true, X0, Y0);
        const std::vector<uint8_t> South = BoundarySide(false, Y0, X0);
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N; ++Lx)
            {
                const int64 Gx = X0 + Lx;
                const int64 Gy = Y0 + Ly;
                C.WallV[Ly * N + Lx] = Lx == 0 ? West[Ly] : (BaseWallV(Gx, Gy) ? 1 : 0);
                C.WallH[Ly * N + Lx] = Ly == 0 ? South[Lx] : (BaseWallH(Gx, Gy) ? 1 : 0);
            }
        }

        // Step 4: interior connectivity repair (Kruskal over wall edges in hash order).
        FUnionFind Uf(N * N);
        struct FCandidate { uint64 Hash; int32 IsH; int32 Index; };
        std::vector<FCandidate> Candidates;
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N; ++Lx)
            {
                const int32 I = Ly * N + Lx;
                if (Lx > 0)
                {
                    if (!C.WallV[I]) Uf.Union(I, I - 1);
                    else Candidates.push_back({EdgeHashV(X0 + Lx, Y0 + Ly), 0, I});
                }
                if (Ly > 0)
                {
                    if (!C.WallH[I]) Uf.Union(I, I - N);
                    else Candidates.push_back({EdgeHashH(X0 + Lx, Y0 + Ly), 1, I});
                }
            }
        }
        for (int32 I = 0; I < N * N; ++I)
        {
            C.ComponentsBeforeRepair += (Uf.Find(I) == I) ? 1 : 0;
        }
        std::sort(Candidates.begin(), Candidates.end(), [](const FCandidate& A, const FCandidate& B)
        {
            return std::tie(A.Hash, A.IsH, A.Index) < std::tie(B.Hash, B.IsH, B.Index);
        });
        int32 Components = C.ComponentsBeforeRepair;
        for (const FCandidate& Cand : Candidates)
        {
            if (Components <= 1) break;
            const int32 Other = Cand.IsH ? Cand.Index - N : Cand.Index - 1;
            if (Uf.Union(Cand.Index, Other))
            {
                (Cand.IsH ? C.WallH : C.WallV)[Cand.Index] = 0;
                ++C.RepairOpenings;
                --Components;
            }
        }

        // Merge owned wall edges into runs.
        for (int32 Lx = 0; Lx < N; ++Lx)
        {
            for (int32 Ly = 0; Ly < N;)
            {
                if (!C.WallV[Ly * N + Lx]) { ++Ly; continue; }
                const int32 Start = Ly;
                while (Ly < N && C.WallV[Ly * N + Lx]) ++Ly;
                C.Walls.push_back({X0 + Lx, Y0 + Start, Ly - Start, false});
            }
        }
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N;)
            {
                if (!C.WallH[Ly * N + Lx]) { ++Lx; continue; }
                const int32 Start = Lx;
                while (Lx < N && C.WallH[Ly * N + Lx]) ++Lx;
                C.Walls.push_back({X0 + Start, Y0 + Ly, Lx - Start, true});
            }
        }

        // Corner posts. Incident edges owned by this chunk use their final state. Edges owned by the south/west
        // neighbour use the boundary function (exact) or the base state (an upper bound: repair only removes walls).
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N; ++Lx)
            {
                const int64 Gx = X0 + Lx;
                const int64 Gy = Y0 + Ly;
                const bool bNorth = C.WallV[Ly * N + Lx] != 0;
                const bool bEast = C.WallH[Ly * N + Lx] != 0;
                const bool bSouth = Ly > 0 ? C.WallV[(Ly - 1) * N + Lx] != 0
                                           : (Lx == 0 ? BoundaryWallV(Gx, Gy - 1) : BaseWallV(Gx, Gy - 1));
                const bool bWest = Lx > 0 ? C.WallH[Ly * N + Lx - 1] != 0
                                          : (Ly == 0 ? BoundaryWallH(Gx - 1, Gy) : BaseWallH(Gx - 1, Gy));
                const int32 Count = int32(bNorth) + int32(bEast) + int32(bSouth) + int32(bWest);
                const bool bStraight = Count == 2 && ((bNorth && bSouth) || (bEast && bWest));
                if (Count >= 3 || (Count == 2 && !bStraight))
                {
                    C.CornerPosts.emplace_back(Gx, Gy);
                }
            }
        }

        // Step 5: pillars on a regular per-room sub-grid, only where all four incident edges are open.
        for (int32 Ly = 1; Ly < N; ++Ly)
        {
            for (int32 Lx = 1; Lx < N; ++Lx)
            {
                const int32 I = Ly * N + Lx;
                if (C.WallV[I] || C.WallV[I - N] || C.WallH[I] || C.WallH[I - 1]) continue;
                const int64 Gx = X0 + Lx;
                const int64 Gy = Y0 + Ly;
                const FRoomSeed Room = RoomOf(Gx, Gy);
                if (!Room.bPillars) continue;
                // All four touching cells must be inside the same room, or pillars would block doorways.
                if (RoomOf(Gx - 1, Gy) != Room || RoomOf(Gx, Gy - 1) != Room || RoomOf(Gx - 1, Gy - 1) != Room) continue;
                const int64 Spacing = 2 + static_cast<int64>((Room.Hash >> 50) % 2);
                const int64 Phase = static_cast<int64>((Room.Hash >> 54) % static_cast<uint64>(Spacing));
                if (FloorMod(Gx + Phase, Spacing) != 0 || FloorMod(Gy + Phase, Spacing) != 0) continue;
                if (!HashChance(HashValues(LevelSeed, SaltPillar, Gx, Gy), P.PillarPerMille)) continue;
                C.Pillars.emplace_back(Gx, Gy);
            }
        }

        // Step 6: ceiling via WFC. Lights are kept off the chunk's west/south cell row so that fixtures of
        // neighbouring chunks can never touch across the seam, without either chunk knowing the other.
        const FWfcTileSet Tiles = MakeCeilingTileSet(P.bCeilingSetDressing);
        FWfcOptions Opt;
        Opt.Width = N;
        Opt.Height = N;
        Opt.Seed = C.Seed;
        Opt.InitialDomains.assign(N * N, Tiles.AllTilesMask());
        uint64 NoLights = Tiles.AllTilesMask();
        for (int32 T = 0; T < Tiles.NumTiles(); ++T)
        {
            if (IsLightTile(static_cast<ECeilingTile>(T))) NoLights &= ~(1ull << T);
        }
        uint64 Enabled = 0;
        for (int32 T = 0; T < Tiles.NumTiles(); ++T)
        {
            if (Tiles.Weights[T] > 0) Enabled |= 1ull << T;
        }
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N; ++Lx)
            {
                uint64& D = Opt.InitialDomains[Ly * N + Lx];
                D &= Enabled;
                if (Lx == 0 || Ly == 0) D &= NoLights;
            }
        }
        const FWfcResult Wfc = SolveWfc(Tiles, Opt);
        C.Ceiling.assign(N * N, ECeilingTile::Plain);
        C.bCeilingSolved = Wfc.bSuccess;
        C.CeilingBacktracks = Wfc.Backtracks;
        if (Wfc.bSuccess)
        {
            for (int32 I = 0; I < N * N; ++I) C.Ceiling[I] = static_cast<ECeilingTile>(Wfc.Tiles[I]);
        }
        else
        {
            // Deterministic fallback that satisfies every rule: lights on odd/odd cells.
            for (int32 Ly = 1; Ly < N; Ly += 2)
                for (int32 Lx = 1; Lx < N; Lx += 2)
                    C.Ceiling[Ly * N + Lx] = ECeilingTile::Light;
        }

        // Step 7: panels. One decision per cell from a cell hash, so the result never depends on iteration order.
        C.Panels.assign(static_cast<size_t>(N) * N * 4, ECeilingPanel::Tile);
        for (int32 Ly = 0; Ly < N; ++Ly)
        {
            for (int32 Lx = 0; Lx < N; ++Lx)
            {
                const ECeilingTile Type = C.Ceiling[Ly * N + Lx];
                const uint64 H = PanelCellHash(C.Seed, Lx, Ly);
                auto At = [&](int32 Sub) -> ECeilingPanel& { return C.Panels[(Ly * N + Lx) * 4 + Sub]; };
                if (IsLightTile(Type))
                {
                    At(0) = ECeilingPanel::Troffer; // Tx = 0, Ty = 0
                    At(1) = ECeilingPanel::Troffer; // Tx = 0, Ty = 1
                }
                else if (Type == ECeilingTile::Missing)
                {
                    At(static_cast<int32>(H % 4)) = ECeilingPanel::Missing;
                }
                else if (Type == ECeilingTile::Stained)
                {
                    At(static_cast<int32>((H >> 3) % 4)) = ECeilingPanel::Stained;
                }
                else if (P.bCeilingSetDressing && HashChance(HashValues(H, SaltDisplaced), P.DisplacedPanelPerMille))
                {
                    At(static_cast<int32>((H >> 6) % 4)) = ECeilingPanel::Displaced;
                }
            }
        }
        return C;
    }
}
