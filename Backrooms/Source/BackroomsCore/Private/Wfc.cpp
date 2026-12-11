#include "BackroomsCore/Wfc.h"
#include "BackroomsCore/WeightedSampling.h"

#include <unordered_map>

namespace br
{
    namespace
    {
        int32 PopCount64(uint64 V)
        {
            int32 N = 0;
            while (V) { V &= V - 1; ++N; }
            return N;
        }

        int32 HighestBit(uint64 V)
        {
            int32 N = -1;
            while (V) { V >>= 1; ++N; }
            return N;
        }

        constexpr int32 Dx[4] = {1, 0, -1, 0};
        constexpr int32 Dy[4] = {0, 1, 0, -1};
    }

    int64 FixedLog2Q16(uint64 X)
    {
        if (X == 0)
        {
            return 0; // undefined; callers never pass 0
        }
        const int32 N = HighestBit(X);
        // Normalise to Q31 in [2^31, 2^32)
        uint64 Y = (N <= 31) ? (X << (31 - N)) : (X >> (N - 31));
        int64 Result = static_cast<int64>(N) << 16;
        for (int32 I = 15; I >= 0; --I)
        {
            Y = (Y * Y) >> 31;
            if (Y >= (1ull << 32))
            {
                Y >>= 1;
                Result |= (1ll << I);
            }
        }
        return Result;
    }

    int32 FWfcTileSet::AddTile(const std::string& Name, uint32 Weight)
    {
        if (NumTiles() >= MaxTiles)
        {
            return -1;
        }
        Names.push_back(Name);
        Weights.push_back(Weight);
        for (auto& Dir : Allowed)
        {
            Dir.push_back(0);
        }
        return NumTiles() - 1;
    }

    uint64 FWfcTileSet::AllTilesMask() const
    {
        const int32 N = NumTiles();
        return (N >= 64) ? ~0ull : ((1ull << N) - 1ull);
    }

    void FWfcTileSet::Allow(int32 A, int32 Dir, int32 B)
    {
        Allowed[Dir][A] |= (1ull << B);
        Allowed[OppositeDir(Dir)][B] |= (1ull << A);
    }

    void FWfcTileSet::Forbid(int32 A, int32 Dir, int32 B)
    {
        Allowed[Dir][A] &= ~(1ull << B);
        Allowed[OppositeDir(Dir)][B] &= ~(1ull << A);
    }

    void FWfcTileSet::AllowAll()
    {
        const uint64 All = AllTilesMask();
        for (auto& Dir : Allowed)
        {
            for (uint64& Mask : Dir)
            {
                Mask = All;
            }
        }
    }

    void FWfcTileSet::ForbidAdjacent(int32 A, int32 B)
    {
        for (int32 Dir = 0; Dir < 4; ++Dir)
        {
            Forbid(A, Dir, B);
            Forbid(B, Dir, A);
        }
    }

    int64 WeightedEntropyQ16(const FWfcTileSet& Tiles, uint64 Domain)
    {
        uint64 SumW = 0;
        int64 SumWLogW = 0;
        for (int32 T = 0; T < Tiles.NumTiles(); ++T)
        {
            if ((Domain >> T) & 1ull)
            {
                const uint64 W = Tiles.Weights[T] == 0 ? 1 : Tiles.Weights[T];
                SumW += W;
                SumWLogW += static_cast<int64>(W) * FixedLog2Q16(W);
            }
        }
        if (SumW == 0)
        {
            return 0;
        }
        return FixedLog2Q16(SumW) - SumWLogW / static_cast<int64>(SumW);
    }

    namespace
    {
        struct FSolver
        {
            const FWfcTileSet& Tiles;
            int32 W;
            int32 H;
            std::vector<uint64> Domains;
            std::vector<int32> Queue;

            /** Returns false on contradiction. */
            bool Propagate()
            {
                while (!Queue.empty())
                {
                    const int32 Cell = Queue.back();
                    Queue.pop_back();
                    const int32 X = Cell % W;
                    const int32 Y = Cell / W;
                    const uint64 Dom = Domains[Cell];
                    for (int32 Dir = 0; Dir < 4; ++Dir)
                    {
                        const int32 NX = X + Dx[Dir];
                        const int32 NY = Y + Dy[Dir];
                        if (NX < 0 || NY < 0 || NX >= W || NY >= H)
                        {
                            continue;
                        }
                        uint64 Support = 0;
                        for (uint64 Rest = Dom; Rest; Rest &= Rest - 1)
                        {
                            const int32 T = HighestBit(Rest & (~Rest + 1));
                            Support |= Tiles.Allowed[Dir][T];
                        }
                        const int32 N = NY * W + NX;
                        const uint64 NewDom = Domains[N] & Support;
                        if (NewDom != Domains[N])
                        {
                            if (NewDom == 0)
                            {
                                Domains[N] = 0;
                                Queue.clear();
                                return false;
                            }
                            Domains[N] = NewDom;
                            Queue.push_back(N);
                        }
                    }
                }
                return true;
            }
        };

        struct FDecision
        {
            std::vector<uint64> Snapshot; // domains before the decision
            int32 Cell;
            int32 Tile;
        };
    }

    FWfcResult SolveWfc(const FWfcTileSet& Tiles, const FWfcOptions& Options)
    {
        FWfcResult Result;
        const int32 W = Options.Width;
        const int32 H = Options.Height;
        const int32 NumCells = W * H;
        if (W <= 0 || H <= 0 || Tiles.NumTiles() == 0)
        {
            return Result;
        }

        FSolver Solver{Tiles, W, H, {}, {}};
        Solver.Domains.assign(NumCells, Tiles.AllTilesMask());
        if (static_cast<int32>(Options.InitialDomains.size()) == NumCells)
        {
            for (int32 I = 0; I < NumCells; ++I)
            {
                Solver.Domains[I] &= Options.InitialDomains[I];
            }
        }
        for (int32 I = 0; I < NumCells; ++I)
        {
            if (Solver.Domains[I] == 0)
            {
                return Result; // over-constrained input
            }
            Solver.Queue.push_back(I);
        }
        if (!Solver.Propagate())
        {
            return Result;
        }

        FPcg32 Rng(Options.Seed, 0x57FCull);
        std::vector<FDecision> Stack;

        // Per-cell tie-break noise: deterministic, avoids scan-line artefacts from always picking the first minimum.
        std::vector<uint32> Noise(NumCells);
        for (int32 I = 0; I < NumCells; ++I)
        {
            Noise[I] = static_cast<uint32>(HashValues(Options.Seed, 0xE47u, I) & 0xFFFFFu);
        }

        // Entropy depends only on the set of remaining options, so memoise it per domain bitmask.
        std::unordered_map<uint64, int64> EntropyCache;
        auto CachedEntropy = [&](uint64 Dom)
        {
            const auto It = EntropyCache.find(Dom);
            if (It != EntropyCache.end()) return It->second;
            const int64 E = WeightedEntropyQ16(Tiles, Dom);
            EntropyCache.emplace(Dom, E);
            return E;
        };

        for (;;)
        {
            // 1. Observe: pick the undecided cell with the lowest entropy.
            int32 BestCell = -1;
            int64 BestKey = 0;
            for (int32 I = 0; I < NumCells; ++I)
            {
                const uint64 Dom = Solver.Domains[I];
                if (PopCount64(Dom) <= 1)
                {
                    continue;
                }
                const int64 Entropy = CachedEntropy(Dom);
                const int64 Key = ((Entropy < 0 ? 0 : Entropy) << 20) | Noise[I];
                if (BestCell < 0 || Key < BestKey)
                {
                    BestCell = I;
                    BestKey = Key;
                }
            }

            if (BestCell < 0)
            {
                break; // fully collapsed
            }

            // 2. Collapse: weighted choice among the remaining options.
            const uint64 Dom = Solver.Domains[BestCell];
            const int32 Tile = SelectWeighted(Tiles.Weights, Rng,
                [Dom](std::size_t T) { return ((Dom >> T) & 1ull) != 0; });
            const int32 ChosenTile = Tile >= 0 ? Tile : HighestBit(Dom & (~Dom + 1)); // all-zero weights fallback

            Stack.push_back({Solver.Domains, BestCell, ChosenTile});
            ++Result.Decisions;
            Solver.Domains[BestCell] = 1ull << ChosenTile;
            Solver.Queue.push_back(BestCell);

            // 3. Propagate; on contradiction backtrack chronologically.
            bool bOk = Solver.Propagate();
            while (!bOk)
            {
                if (Stack.empty() || Result.Backtracks >= Options.MaxBacktracks)
                {
                    return Result; // failure
                }
                FDecision Last = std::move(Stack.back());
                Stack.pop_back();
                ++Result.Backtracks;
                Solver.Domains = std::move(Last.Snapshot);
                Solver.Domains[Last.Cell] &= ~(1ull << Last.Tile);
                if (Solver.Domains[Last.Cell] == 0)
                {
                    bOk = false;
                    continue;
                }
                Solver.Queue.push_back(Last.Cell);
                bOk = Solver.Propagate();
            }
        }

        Result.Tiles.resize(NumCells);
        for (int32 I = 0; I < NumCells; ++I)
        {
            Result.Tiles[I] = HighestBit(Solver.Domains[I]);
        }
        Result.bSuccess = true;
        return Result;
    }

    bool ValidateWfcGrid(const FWfcTileSet& Tiles, int32 Width, int32 Height, const std::vector<int32>& Grid)
    {
        if (static_cast<int32>(Grid.size()) != Width * Height)
        {
            return false;
        }
        for (int32 Y = 0; Y < Height; ++Y)
        {
            for (int32 X = 0; X < Width; ++X)
            {
                const int32 A = Grid[Y * Width + X];
                if (A < 0 || A >= Tiles.NumTiles())
                {
                    return false;
                }
                if (X + 1 < Width && !((Tiles.Allowed[0][A] >> Grid[Y * Width + X + 1]) & 1ull))
                {
                    return false;
                }
                if (Y + 1 < Height && !((Tiles.Allowed[1][A] >> Grid[(Y + 1) * Width + X]) & 1ull))
                {
                    return false;
                }
            }
        }
        return true;
    }
}
