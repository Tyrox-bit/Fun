// The Backrooms as a directed multigraph G = (V, E).
//   V: documented levels of the canons selected by a ruleset.
//   E: documented transitions. Parallel edges (several exits to the same destination),
//      self-loops, one-way edges, cycles and disconnected regions are all legal.
#pragma once

#include "BackroomsCore/Lore.h"

#include <functional>
#include <string>
#include <string_view>
#include <unordered_map>
#include <vector>

namespace br
{
    struct FGraphFilter
    {
        std::vector<std::string> CanonIds;                       // canons merged into this graph (explicitly chosen)
        EVerification MinVerification = EVerification::Primary; // records below this tier are excluded
    };

    class BACKROOMSCORE_API FLevelGraph
    {
    public:
        using FEdgePredicate = std::function<bool(const FTransition&)>;

        /** Builds the graph for a ruleset. Levels and edges keep database order (stable iteration). */
        static FLevelGraph Build(const FLoreDatabase& Db, const FGraphFilter& Filter);

        int32 AddLevel(const FLevelRecord& Level);   // returns node index, or existing index for a duplicate id
        bool AddTransition(const FTransition& Edge); // false if an endpoint is unknown

        int32 NumLevels() const { return static_cast<int32>(Nodes.size()); }
        int32 NumTransitions() const { return static_cast<int32>(Edges.size()); }
        int32 IndexOf(std::string_view LevelId) const;
        const FLevelRecord& Level(int32 Index) const { return Nodes[Index]; }
        const std::vector<FTransition>& Transitions() const { return Edges; }
        std::vector<int32> OutgoingEdges(int32 Node) const;

        /** Breadth-first traversal; returns levels in visit order. Pred filters which edges may be used. */
        std::vector<std::string> Bfs(std::string_view Start, const FEdgePredicate& Pred = nullptr) const;
        /** Iterative depth-first traversal (deterministic: edges explored in database order). */
        std::vector<std::string> Dfs(std::string_view Start, const FEdgePredicate& Pred = nullptr) const;
        /** Fewest-transitions route as a list of edge indices; empty if unreachable or Start == Goal. */
        std::vector<int32> ShortestRoute(std::string_view Start, std::string_view Goal, const FEdgePredicate& Pred = nullptr) const;

        struct FIssue
        {
            enum class EKind { DanglingEdge, DuplicateLevel, UnreachableLevel, DeadEnd, NoRouteToReality } Kind;
            std::string LevelId;
            std::string Message;
        };

        /**
         * Validation from an entry level. Levels documented as bNoKnownExit / bIsolated are not reported:
         * the validator must never demand an escape route that the lore explicitly denies.
         */
        std::vector<FIssue> Validate(std::string_view EntryLevel) const;

        const std::vector<FIssue>& BuildIssues() const { return BuildProblems; }

    private:
        std::vector<FLevelRecord> Nodes;
        std::vector<FTransition> Edges;
        std::vector<int32> EdgeFrom;
        std::vector<int32> EdgeTo;
        std::unordered_map<std::string, int32> IndexById;
        std::vector<FIssue> BuildProblems;
    };
}
