#include "TestFramework.h"

#include "BackroomsCore/LevelGraph.h"

#include <algorithm>

using namespace br;

// NOTE: the graphs in this file are synthetic test fixtures with neutral ids (A, B, ...).
// They are deliberately NOT lore. Real lore lives in Content/Lore/*.json with sources.

namespace
{
    FLevelRecord L(const char* Id, const char* Canon = "c", EVerification V = EVerification::Primary)
    {
        FLevelRecord R;
        R.Id = Id;
        R.CanonId = Canon;
        R.Verification = V;
        return R;
    }

    FTransition T(const char* From, const char* To, const char* Mech = "noclip", const char* Canon = "c",
                  EVerification V = EVerification::Primary)
    {
        FTransition E;
        E.From = From;
        E.To = To;
        E.Mechanism = Mech;
        E.CanonId = Canon;
        E.Verification = V;
        return E;
    }

    bool HasIssue(const std::vector<FLevelGraph::FIssue>& Issues, FLevelGraph::FIssue::EKind Kind, const char* Level)
    {
        return std::any_of(Issues.begin(), Issues.end(), [&](const auto& I) { return I.Kind == Kind && I.LevelId == Level; });
    }
}

TEST_CASE("Graph supports parallel edges, loops, one-way edges and huge string ids")
{
    FLevelGraph G;
    G.AddLevel(L("A"));
    G.AddLevel(L("9223372036854775807"));
    G.AddLevel(L("C"));
    CHECK(G.AddTransition(T("A", "9223372036854775807", "door")));
    CHECK(G.AddTransition(T("A", "9223372036854775807", "stairs"))); // parallel edge
    CHECK(G.AddTransition(T("A", "A", "loop")));                     // self loop
    CHECK(G.AddTransition(T("9223372036854775807", "C")));
    CHECK(!G.AddTransition(T("C", "nowhere")));                      // dangling edge rejected
    CHECK(G.NumTransitions() == 4);
    CHECK(G.OutgoingEdges(G.IndexOf("A")).size() == 3);

    const auto Bfs = G.Bfs("A");
    CHECK((Bfs == std::vector<std::string>{"A", "9223372036854775807", "C"}));
    // One-way: nothing leads back to A.
    CHECK(G.Bfs("C") == std::vector<std::string>{"C"});
    CHECK(G.ShortestRoute("C", "A").empty());
    CHECK(G.ShortestRoute("A", "C").size() == 2);
}

TEST_CASE("BFS and DFS honour edge predicates (conditional transitions)")
{
    FLevelGraph G;
    for (const char* Id : {"A", "B", "C", "D"}) G.AddLevel(L(Id));
    FTransition Locked = T("A", "D", "door");
    Locked.Conditions = {"has_key"};
    G.AddTransition(T("A", "B"));
    G.AddTransition(T("B", "C"));
    G.AddTransition(Locked);

    const auto NoKey = [](const FTransition& E) { return E.Conditions.empty(); };
    CHECK(G.Bfs("A", NoKey).size() == 3);
    CHECK(G.Bfs("A").size() == 4);
    CHECK((G.Dfs("A") == std::vector<std::string>{"A", "B", "C", "D"}));
    CHECK(G.ShortestRoute("A", "D").size() == 1);
    CHECK(G.ShortestRoute("A", "D", NoKey).empty());
}

TEST_CASE("Validation respects documented dead ends and isolated regions")
{
    FLevelGraph G;
    FLevelRecord Reality = L("R");
    Reality.bIsReality = true;
    FLevelRecord Trap = L("Trap");
    Trap.bNoKnownExit = true; // lore says: no way out
    FLevelRecord Island = L("Island");
    Island.bIsolated = true;
    Island.bNoKnownExit = true;
    G.AddLevel(Reality);
    G.AddLevel(L("A"));
    G.AddLevel(Trap);
    G.AddLevel(L("Undocumented"));
    G.AddLevel(Island);
    G.AddLevel(L("Orphan"));
    G.AddTransition(T("R", "A"));
    G.AddTransition(T("A", "Trap"));
    G.AddTransition(T("A", "Undocumented"));
    G.AddTransition(T("Orphan", "A"));

    const auto Issues = G.Validate("R");
    using K = FLevelGraph::FIssue::EKind;
    CHECK(!HasIssue(Issues, K::DeadEnd, "Trap"));
    CHECK(!HasIssue(Issues, K::NoRouteToReality, "Trap"));
    CHECK(HasIssue(Issues, K::DeadEnd, "Undocumented"));
    CHECK(!HasIssue(Issues, K::UnreachableLevel, "Island"));
    CHECK(HasIssue(Issues, K::UnreachableLevel, "Orphan"));
    CHECK(HasIssue(Issues, K::NoRouteToReality, "A"));
}

TEST_CASE("Canon and verification filters never mix canons silently")
{
    FLoreDatabase Db;
    Db.Levels = {L("0", "canonA"), L("0", "canonB"), L("1", "canonA", EVerification::Secondary)};
    Db.Transitions = {T("0", "1", "noclip", "canonA", EVerification::Secondary)};

    const FLevelGraph Strict = FLevelGraph::Build(Db, {{"canonA"}, EVerification::Primary});
    CHECK(Strict.NumLevels() == 1);
    CHECK(Strict.NumTransitions() == 0);

    const FLevelGraph Loose = FLevelGraph::Build(Db, {{"canonA"}, EVerification::Secondary});
    CHECK(Loose.NumLevels() == 2);
    CHECK(Loose.NumTransitions() == 1);

    const FLevelGraph Mixed = FLevelGraph::Build(Db, {{"canonA", "canonB"}, EVerification::Primary});
    CHECK(Mixed.NumLevels() == 1);
    CHECK(HasIssue(Mixed.BuildIssues(), FLevelGraph::FIssue::EKind::DuplicateLevel, "0"));
}
