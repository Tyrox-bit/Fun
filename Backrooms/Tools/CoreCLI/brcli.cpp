// brcli - command line front end for BackroomsCore.
//
//   brcli lore-validate <lore-dir>                         validate every *.json in the directory
//   brcli lore-graph <lore-dir> <canon> [min-tier]         print a Graphviz DOT graph for one canon
//   brcli level0-map <seed> <cx0> <cy0> <w> <h> <out.ppm> [px-per-cell] [--grid]
//   brcli level0-export <seed> <cx0> <cy0> <w> <h> <out.json>
//
// Exit code is non-zero when validation finds errors, so the tool can gate CI.
#include "BackroomsCore/Level0Layout.h"
#include "BackroomsCore/LevelGraph.h"
#include "BackroomsCore/Lore.h"

#include <algorithm>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <filesystem>
#include <fstream>
#include <sstream>
#include <string>

using namespace br;

namespace
{
    bool ReadFile(const std::filesystem::path& Path, std::string& Out)
    {
        std::ifstream In(Path, std::ios::binary);
        if (!In) return false;
        std::ostringstream Ss;
        Ss << In.rdbuf();
        Out = Ss.str();
        return true;
    }

    bool LoadDir(const char* Dir, FLoreDatabase& Db, std::vector<FLoreIssue>& Issues)
    {
        std::vector<std::filesystem::path> Files;
        std::error_code Ec;
        for (const auto& Entry : std::filesystem::directory_iterator(Dir, Ec))
        {
            if (Entry.path().extension() == ".json") Files.push_back(Entry.path());
        }
        if (Ec)
        {
            std::fprintf(stderr, "cannot read directory %s\n", Dir);
            return false;
        }
        std::sort(Files.begin(), Files.end()); // stable load order
        bool bOk = true;
        for (const auto& F : Files)
        {
            std::string Text;
            if (!ReadFile(F, Text))
            {
                std::fprintf(stderr, "cannot read %s\n", F.string().c_str());
                bOk = false;
                continue;
            }
            std::vector<FLoreIssue> FileIssues;
            if (!LoadLoreJson(Text, Db, FileIssues)) bOk = false;
            for (FLoreIssue& I : FileIssues)
            {
                I.Message = F.filename().string() + ": " + I.Message;
                Issues.push_back(I);
            }
        }
        return bOk;
    }

    int CmdLoreValidate(const char* Dir)
    {
        FLoreDatabase Db;
        std::vector<FLoreIssue> Issues;
        LoadDir(Dir, Db, Issues);
        ValidateLore(Db, Issues);
        int Errors = 0, Warnings = 0;
        for (const FLoreIssue& I : Issues)
        {
            const bool bErr = I.Severity == FLoreIssue::ESeverity::Error;
            (bErr ? Errors : Warnings)++;
            std::printf("%s: %s\n", bErr ? "ERROR" : "warning", I.Message.c_str());
        }

        std::printf("\n%zu canons, %zu level records, %zu transitions, %zu entity profiles\n",
                    Db.Canons.size(), Db.Levels.size(), Db.Transitions.size(), Db.Entities.size());
        for (const FCanon& C : Db.Canons)
        {
            int ByTier[3] = {};
            for (const FLevelRecord& L : Db.Levels)
                if (L.CanonId == C.Id) ++ByTier[static_cast<int>(L.Verification)];
            const FLevelGraph G = FLevelGraph::Build(Db, {{C.Id}, EVerification::Unverified});
            std::printf("  canon %-22s levels primary/secondary/unverified = %d/%d/%d, graph %d nodes %d edges\n",
                        C.Id.c_str(), ByTier[2], ByTier[1], ByTier[0], G.NumLevels(), G.NumTransitions());
            for (const auto& Issue : G.BuildIssues())
            {
                std::printf("    graph ERROR: %s\n", Issue.Message.c_str());
                ++Errors;
            }
            // Structural report from every reality node. These are research gaps, not data errors:
            // the lore is allowed to have dead ends, but undocumented ones must stay visible.
            for (int32 N = 0; N < G.NumLevels(); ++N)
            {
                if (!G.Level(N).bIsReality) continue;
                for (const auto& Issue : G.Validate(G.Level(N).Id))
                {
                    if (Issue.Kind == FLevelGraph::FIssue::EKind::DuplicateLevel || Issue.Kind == FLevelGraph::FIssue::EKind::DanglingEdge) continue;
                    std::printf("    graph info: %s\n", Issue.Message.c_str());
                }
            }
        }
        std::printf("%d errors, %d warnings\n", Errors, Warnings);
        return Errors == 0 ? 0 : 1;
    }

    int CmdLoreGraph(const char* Dir, const char* Canon, const char* Tier)
    {
        FLoreDatabase Db;
        std::vector<FLoreIssue> Issues;
        LoadDir(Dir, Db, Issues);
        EVerification Min = EVerification::Unverified;
        if (Tier && !ParseVerification(Tier, Min))
        {
            std::fprintf(stderr, "invalid tier %s\n", Tier);
            return 2;
        }
        const FLevelGraph G = FLevelGraph::Build(Db, {{Canon}, Min});
        std::printf("digraph \"%s\" {\n  rankdir=LR;\n  node [shape=box, fontname=\"Helvetica\"];\n", Canon);
        for (int32 I = 0; I < G.NumLevels(); ++I)
        {
            const FLevelRecord& L = G.Level(I);
            const char* Style = L.Verification == EVerification::Primary ? "solid" : (L.Verification == EVerification::Secondary ? "dashed" : "dotted");
            std::printf("  \"%s\" [label=\"%s\\n%s\\n[%s]\", style=%s];\n", L.Id.c_str(), L.Id.c_str(), L.Title.c_str(), ToString(L.Verification), Style);
        }
        for (const FTransition& E : G.Transitions())
        {
            std::printf("  \"%s\" -> \"%s\" [label=\"%s\"];\n", E.From.c_str(), E.To.c_str(), E.Mechanism.c_str());
        }
        std::printf("}\n");
        return 0;
    }

    struct FImage
    {
        int W, H;
        std::vector<unsigned char> Px;
        FImage(int InW, int InH) : W(InW), H(InH), Px(static_cast<std::size_t>(InW) * InH * 3, 0) {}
        void Rect(int X0, int Y0, int X1, int Y1, unsigned char R, unsigned char G, unsigned char B)
        {
            for (int Y = std::max(0, Y0); Y < std::min(H, Y1); ++Y)
                for (int X = std::max(0, X0); X < std::min(W, X1); ++X)
                {
                    // Flip Y so that +Y points up in the image.
                    unsigned char* P = &Px[(static_cast<std::size_t>(H - 1 - Y) * W + X) * 3];
                    P[0] = R; P[1] = G; P[2] = B;
                }
        }
        bool SavePpm(const char* Path) const
        {
            std::ofstream Out(Path, std::ios::binary);
            if (!Out) return false;
            Out << "P6\n" << W << " " << H << "\n255\n";
            Out.write(reinterpret_cast<const char*>(Px.data()), static_cast<std::streamsize>(Px.size()));
            return static_cast<bool>(Out);
        }
    };

    int CmdLevel0Map(int Argc, char** Argv)
    {
        const uint64 Seed = std::strtoull(Argv[2], nullptr, 0);
        const int64 Cx0 = std::atoll(Argv[3]), Cy0 = std::atoll(Argv[4]);
        const int32 Cw = std::atoi(Argv[5]), Ch = std::atoi(Argv[6]);
        const char* Out = Argv[7];
        const int S = Argc > 8 ? std::atoi(Argv[8]) : 8;
        const bool bGrid = Argc > 9 && std::strcmp(Argv[9], "--grid") == 0;
        const FLevel0Generator Gen(Seed);
        const int32 N = Gen.Params().ChunkCells;
        FImage Img(Cw * N * S + 1, Ch * N * S + 1);
        Img.Rect(0, 0, Img.W, Img.H, 168, 146, 92); // carpet

        for (int32 Cy = 0; Cy < Ch; ++Cy)
        {
            for (int32 Cx = 0; Cx < Cw; ++Cx)
            {
                const FLevel0Chunk C = Gen.GenerateChunk(Cx0 + Cx, Cy0 + Cy);
                const int Ox = Cx * N * S, Oy = Cy * N * S;
                for (int32 Ly = 0; Ly < N; ++Ly)
                    for (int32 Lx = 0; Lx < N; ++Lx)
                    {
                        const ECeilingTile T = C.Ceiling[Ly * N + Lx];
                        const int X = Ox + Lx * S, Y = Oy + Ly * S;
                        if (T == ECeilingTile::Light) Img.Rect(X + S / 4, Y + 1, X + S - S / 4, Y + S - 1, 255, 247, 200);
                        else if (T == ECeilingTile::LightFlicker) Img.Rect(X + S / 4, Y + 1, X + S - S / 4, Y + S - 1, 200, 220, 255);
                        else if (T == ECeilingTile::LightDead) Img.Rect(X + S / 4, Y + 1, X + S - S / 4, Y + S - 1, 110, 100, 80);
                        else if (T == ECeilingTile::Missing) Img.Rect(X + 1, Y + 1, X + S - 1, Y + S - 1, 60, 50, 35);
                    }
                if (bGrid)
                {
                    Img.Rect(Ox, Oy, Ox + N * S, Oy + 1, 255, 0, 0);
                    Img.Rect(Ox, Oy, Ox + 1, Oy + N * S, 255, 0, 0);
                }
                for (const FWallSegment& W : C.Walls)
                {
                    const int X = static_cast<int>(W.X - Cx0 * N) * S, Y = static_cast<int>(W.Y - Cy0 * N) * S;
                    if (W.bAlongX) Img.Rect(X - 1, Y - 1, X + W.Length * S + 2, Y + 2, 70, 52, 20);
                    else Img.Rect(X - 1, Y - 1, X + 2, Y + W.Length * S + 2, 70, 52, 20);
                }
                for (const auto& [Px, Py] : C.Pillars)
                {
                    const int X = static_cast<int>(Px - Cx0 * N) * S, Y = static_cast<int>(Py - Cy0 * N) * S;
                    Img.Rect(X - 2, Y - 2, X + 3, Y + 3, 40, 30, 10);
                }
            }
        }
        if (!Img.SavePpm(Out))
        {
            std::fprintf(stderr, "cannot write %s\n", Out);
            return 1;
        }
        std::printf("wrote %s (%dx%d)\n", Out, Img.W, Img.H);
        return 0;
    }

    int CmdLevel0Export(char** Argv)
    {
        const uint64 Seed = std::strtoull(Argv[2], nullptr, 0);
        const int64 Cx0 = std::atoll(Argv[3]), Cy0 = std::atoll(Argv[4]);
        const int32 Cw = std::atoi(Argv[5]), Ch = std::atoi(Argv[6]);
        const FLevel0Generator Gen(Seed);
        const FLevel0Params& P = Gen.Params();
        std::ofstream Out(Argv[7], std::ios::binary); // binary: identical bytes (LF) on every OS, for hash comparison
        if (!Out) return 1;
        Out << "{\n  \"generationVersion\": " << GenerationVersion << ",\n  \"worldSeed\": \"" << Seed << "\",\n"
            << "  \"cellSizeMm\": " << P.CellSizeMm << ", \"ceilingHeightMm\": " << P.CeilingHeightMm
            << ", \"wallThicknessMm\": " << P.WallThicknessMm << ", \"chunkCells\": " << P.ChunkCells << ",\n  \"chunks\": [\n";
        bool bFirstChunk = true;
        for (int32 Cy = 0; Cy < Ch; ++Cy)
        {
            for (int32 Cx = 0; Cx < Cw; ++Cx)
            {
                const FLevel0Chunk C = Gen.GenerateChunk(Cx0 + Cx, Cy0 + Cy);
                Out << (bFirstChunk ? "" : ",\n") << "    {\"cx\": " << C.ChunkX << ", \"cy\": " << C.ChunkY
                    << ", \"fingerprint\": \"" << C.Fingerprint() << "\",\n     \"walls\": [";
                bFirstChunk = false;
                for (std::size_t I = 0; I < C.Walls.size(); ++I)
                {
                    const FWallSegment& W = C.Walls[I];
                    Out << (I ? "," : "") << "[" << W.X << "," << W.Y << "," << W.Length << "," << (W.bAlongX ? 1 : 0) << "]";
                }
                Out << "],\n     \"pillars\": [";
                for (std::size_t I = 0; I < C.Pillars.size(); ++I)
                {
                    Out << (I ? "," : "") << "[" << C.Pillars[I].first << "," << C.Pillars[I].second << "]";
                }
                Out << "],\n     \"posts\": [";
                for (std::size_t I = 0; I < C.CornerPosts.size(); ++I)
                {
                    Out << (I ? "," : "") << "[" << C.CornerPosts[I].first << "," << C.CornerPosts[I].second << "]";
                }
                Out << "],\n     \"ceiling\": [";
                for (std::size_t I = 0; I < C.Ceiling.size(); ++I)
                {
                    Out << (I ? "," : "") << static_cast<int>(C.Ceiling[I]);
                }
                // Panels: one digit per 2 x 2 ft opening (ECeilingPanel), index ((ly * N + lx) * 4 + tx * 2 + ty).
                Out << "],\n     \"panels\": \"";
                for (ECeilingPanel T : C.Panels) Out << static_cast<int>(T);
                Out << "\",\n     \"displaced\": [";
                bool bFirstPanel = true;
                for (int32 Ly = 0; Ly < C.N; ++Ly)
                {
                    for (int32 Lx = 0; Lx < C.N; ++Lx)
                    {
                        for (int32 Sub = 0; Sub < 4; ++Sub)
                        {
                            if (C.Panel(Lx, Ly, Sub / 2, Sub % 2) != ECeilingPanel::Displaced) continue;
                            const FCeilingPanelPose Pose = C.DisplacedPanelPose(Lx, Ly);
                            // [lx, ly, sub, pivotEdge (0 W, 1 E, 2 S, 3 N), raiseMm]
                            Out << (bFirstPanel ? "" : ",") << "[" << Lx << "," << Ly << "," << Sub << ","
                                << static_cast<int>(Pose.PivotEdge) << "," << Pose.RaiseMm << "]";
                            bFirstPanel = false;
                        }
                    }
                }
                Out << "]}";
            }
        }
        Out << "\n  ]\n}\n";
        std::printf("wrote %s\n", Argv[7]);
        return 0;
    }

    void Usage()
    {
        std::fprintf(stderr,
            "usage:\n"
            "  brcli lore-validate <lore-dir>\n"
            "  brcli lore-graph <lore-dir> <canon> [primary|secondary|unverified]\n"
            "  brcli level0-map <seed> <cx0> <cy0> <w> <h> <out.ppm> [px-per-cell] [--grid]\n"
            "  brcli level0-export <seed> <cx0> <cy0> <w> <h> <out.json>\n");
    }
}

int main(int Argc, char** Argv)
{
    if (Argc < 2) { Usage(); return 2; }
    const std::string Cmd = Argv[1];
    if (Cmd == "lore-validate" && Argc == 3) return CmdLoreValidate(Argv[2]);
    if (Cmd == "lore-graph" && (Argc == 4 || Argc == 5)) return CmdLoreGraph(Argv[2], Argv[3], Argc == 5 ? Argv[4] : nullptr);
    if (Cmd == "level0-map" && Argc >= 8) return CmdLevel0Map(Argc, Argv);
    if (Cmd == "level0-export" && Argc == 8) return CmdLevel0Export(Argv);
    Usage();
    return 2;
}
