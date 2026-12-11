// Deterministic, chunked, effectively endless layout generator for Level 0.
//
// World model
//   * The floor is a grid of square cells (default 1219 mm = 4 ft, i.e. two 2 ft ceiling tiles).
//   * Walls sit on cell edges. V(gx,gy) is the edge on the west side of cell (gx,gy),
//     H(gx,gy) the edge on its south side.
//   * A chunk is ChunkCells x ChunkCells cells. Chunk (cx,cy) owns the V edges and H edges of its own
//     cells, i.e. its west and south boundary but not its east and north boundary.
//
// Pipeline (all integer arithmetic, see CoreDefines.h)
//   1. Rooms: overlapping axis-aligned rectangles with priorities. A jittered lattice of room seeds
//      (spacing S) each owns a rectangle whose half extents are >= S, which mathematically guarantees
//      that every cell is covered. A cell belongs to the highest-priority rectangle covering it.
//      Result: straight walls, L-shaped rooms, T-junctions and rooms of very different sizes.
//      (An earlier Voronoi version produced diagonal staircase walls, which Level 0 does not have.)
//      This is a pure function of global cell coordinates, so neighbouring chunks agree without
//      knowing each other -> no visible seams, and room boundaries do not follow the chunk grid.
//   2. Base walls on edges between different rooms; some room pairs merge into open plan areas that
//      keep a few free-standing wall stubs; some wall edges get doorway gaps.
//   3. Boundary guarantee: every chunk side keeps at least one opening (min-hash edge is forced open).
//      Both chunks evaluate the same function, so they always agree.
//   4. Interior repair: union-find over the chunk's cells; walls between disconnected components are
//      opened in deterministic hash order (Kruskal). Every chunk is internally connected and every
//      chunk side has an opening, therefore the whole infinite grid is connected.
//   5. Pillars at fully open corners inside "pillar rooms"; corner posts at wall junctions.
//   6. Ceiling layer: Wave Function Collapse with adjacency rules (fixtures never touch each other).
#pragma once

#include "BackroomsCore/Wfc.h"

#include <string_view>
#include <vector>

namespace br
{
    inline constexpr std::string_view Level0Id = "0";

    struct FLevel0Params
    {
        int32 ChunkCells = 16;
        int32 RoomSpacing = 5;             // lattice spacing of room seeds, in cells
        int32 ExtentMinQ8 = 256;           // rectangle half extent relative to RoomSpacing, Q8 (256 = 1.0).
        int32 ExtentMaxQ8 = 448;           // Min is clamped to >= 256: required for the coverage guarantee.
        uint32 MergePerMille = 160;        // neighbouring rooms open into each other
        uint32 OpenPlanPerMille = 140;     // room seed prefers open plan
        uint32 OpenPlanMergePerMille = 700;
        uint32 StubPerMille = 200;         // wall stubs left inside merged boundaries
        uint32 DoorPerMille = 75;          // random doorway gaps in real walls
        uint32 PillarRoomPerMille = 90;
        uint32 PillarPerMille = 450;
        bool bCeilingSetDressing = true;   // stained/missing tiles, flickering/dead tubes (presentation, not lore)
        uint32 DisplacedPanelPerMille = 30; // plain cells with one ceiling panel pushed up off the grid (set dressing)

        // Physical dimensions used by the engine layer (millimetres).
        int32 CellSizeMm = 1219;
        int32 CeilingHeightMm = 2740;
        int32 WallThicknessMm = 120;
    };

    enum class ECeilingTile : uint8_t { Plain = 0, Stained, Missing, Light, LightFlicker, LightDead, Count };

    inline bool IsLightTile(ECeilingTile T)
    {
        return T == ECeilingTile::Light || T == ECeilingTile::LightFlicker || T == ECeilingTile::LightDead;
    }

    /**
     * What sits in one 2 x 2 ft opening of the suspended ceiling grid. Every cell has 2 x 2 panels; a troffer fills
     * the west column (Tx = 0) of its cell. Decided by the core so that every renderer builds the same ceiling.
     */
    enum class ECeilingPanel : uint8_t { Tile = 0, Stained, Missing, Displaced, Troffer, Count };

    /** A displaced panel rests on one edge of the grid; the opposite edge is lifted by RaiseMm. */
    struct FCeilingPanelPose
    {
        enum EEdge : uint8_t { West = 0, East, South, North };
        uint8_t PivotEdge = West;
        int32 RaiseMm = 0;
    };

    inline constexpr int32 PanelRaiseMinMm = 12;
    inline constexpr int32 PanelRaiseMaxMm = 71;

    struct FWallSegment
    {
        int64 X = 0;          // global start corner (cell-corner coordinates)
        int64 Y = 0;
        int32 Length = 1;     // in cells
        bool bAlongX = false; // true: runs along +X (H edges); false: runs along +Y (V edges)
    };

    struct FLevel0Chunk
    {
        int64 ChunkX = 0;
        int64 ChunkY = 0;
        int32 N = 16;
        uint64 Seed = 0;
        /** Owned edges, index = LocalY * N + LocalX. 1 = wall. */
        std::vector<uint8_t> WallV;
        std::vector<uint8_t> WallH;
        std::vector<FWallSegment> Walls;          // merged runs of owned wall edges
        std::vector<ECeilingTile> Ceiling;        // per cell
        /** Per panel, index = PanelIndex(LocalX, LocalY, Tx, Ty). Tx/Ty: 0 = west/south half of the cell. */
        std::vector<ECeilingPanel> Panels;
        std::vector<std::pair<int64, int64>> Pillars; // global corner coordinates
        /**
         * Small square posts that close the notch where walls meet at an L, T or X junction.
         * A corner belongs to the chunk that contains the cell north-east of it, so posts are never
         * duplicated between chunks. Straight-through junctions and free wall ends get no post.
         */
        std::vector<std::pair<int64, int64>> CornerPosts;
        int32 ComponentsBeforeRepair = 0;
        int32 RepairOpenings = 0;
        bool bCeilingSolved = false;
        uint32 CeilingBacktracks = 0;

        static int32 PanelIndex(int32 N, int32 Lx, int32 Ly, int32 Tx, int32 Ty) { return (Ly * N + Lx) * 4 + Tx * 2 + Ty; }
        ECeilingPanel Panel(int32 Lx, int32 Ly, int32 Tx, int32 Ty) const { return Panels[PanelIndex(N, Lx, Ly, Tx, Ty)]; }
        /** Pose of a Displaced panel in cell (Lx, Ly). Only meaningful where Panel(...) == Displaced. */
        BACKROOMSCORE_API FCeilingPanelPose DisplacedPanelPose(int32 Lx, int32 Ly) const;

        int64 OriginCellX() const { return ChunkX * N; }
        int64 OriginCellY() const { return ChunkY * N; }
        /** Stable fingerprint of the generated content (used by determinism tests and network checks). */
        BACKROOMSCORE_API uint64 Fingerprint() const;
    };

    struct FRoomSeed
    {
        int64 LatticeX = 0;
        int64 LatticeY = 0;
        uint64 Hash = 0;
        bool bOpenPlan = false;
        bool bPillars = false;
        bool operator==(const FRoomSeed& O) const { return LatticeX == O.LatticeX && LatticeY == O.LatticeY; }
        bool operator!=(const FRoomSeed& O) const { return !(*this == O); }
    };

    class BACKROOMSCORE_API FLevel0Generator
    {
    public:
        FLevel0Generator(uint64 InWorldSeed, const FLevel0Params& InParams = FLevel0Params());

        const FLevel0Params& Params() const { return P; }
        uint64 WorldSeed() const { return Seed; }

        FRoomSeed RoomOf(int64 Gx, int64 Gy) const;

        /** Step 2: wall state before guarantees/repair. */
        bool BaseWallV(int64 Gx, int64 Gy) const;
        bool BaseWallH(int64 Gx, int64 Gy) const;

        /** Step 3: final state of an edge on a chunk boundary (Gx resp. Gy must be a multiple of N). */
        bool BoundaryWallV(int64 Gx, int64 Gy) const;
        bool BoundaryWallH(int64 Gx, int64 Gy) const;

        /**
         * Final wall states of one whole chunk side, N entries.
         * bVertical: V edges at x = Fixed, y in [Start, Start+N). Otherwise H edges at y = Fixed, x in [Start, Start+N).
         */
        std::vector<uint8_t> BoundarySide(bool bVertical, int64 Fixed, int64 Start) const;

        FLevel0Chunk GenerateChunk(int64 ChunkX, int64 ChunkY) const;

        static FWfcTileSet MakeCeilingTileSet(bool bSetDressing);

    private:
        bool BaseWall(int64 Ax, int64 Ay, int64 Bx, int64 By, uint64 EdgeHash) const;
        uint64 EdgeHashV(int64 Gx, int64 Gy) const;
        uint64 EdgeHashH(int64 Gx, int64 Gy) const;

        uint64 Seed;
        uint64 LevelSeed;
        FLevel0Params P;
    };
}
