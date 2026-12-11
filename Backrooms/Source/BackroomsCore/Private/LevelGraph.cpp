#include "BackroomsCore/LevelGraph.h"

#include <algorithm>
#include <deque>

namespace br
{
    namespace
    {
        bool CanonSelected(const FGraphFilter& Filter, const std::string& CanonId)
        {
            return std::find(Filter.CanonIds.begin(), Filter.CanonIds.end(), CanonId) != Filter.CanonIds.end();
        }
    }

    FLevelGraph FLevelGraph::Build(const FLoreDatabase& Db, const FGraphFilter& Filter)
    {
        FLevelGraph Graph;
        for (const FLevelRecord& Level : Db.Levels)
        {
            if (CanonSelected(Filter, Level.CanonId) && Level.Verification >= Filter.MinVerification)
            {
                Graph.AddLevel(Level);
            }
        }
        for (const FTransition& Edge : Db.Transitions)
        {
            if (CanonSelected(Filter, Edge.CanonId) && Edge.Verification >= Filter.MinVerification)
            {
                Graph.AddTransition(Edge);
            }
        }
        return Graph;
    }

    int32 FLevelGraph::AddLevel(const FLevelRecord& Level)
    {
        if (const auto It = IndexById.find(Level.Id); It != IndexById.end())
        {
            // Two selected canons document the same level id. We never merge their content silently.
            BuildProblems.push_back({FIssue::EKind::DuplicateLevel, Level.Id,
                "level '" + Level.Id + "' is defined by canon '" + Nodes[It->second].CanonId + "' and '" + Level.CanonId +
                "'; keeping the first definition. Select a single canon or split the ids."});
            return It->second;
        }
        const int32 Index = static_cast<int32>(Nodes.size());
        Nodes.push_back(Level);
        IndexById.emplace(Level.Id, Index);
        return Index;
    }

    bool FLevelGraph::AddTransition(const FTransition& Edge)
    {
        const int32 From = IndexOf(Edge.From);
        const int32 To = IndexOf(Edge.To);
        if (From < 0 || To < 0)
        {
            BuildProblems.push_back({FIssue::EKind::DanglingEdge, From < 0 ? Edge.From : Edge.To,
                "transition " + Edge.From + " -> " + Edge.To + " references a level that is not in the graph"});
            return false;
        }
        Edges.push_back(Edge);
        EdgeFrom.push_back(From);
        EdgeTo.push_back(To);
        return true;
    }

    int32 FLevelGraph::IndexOf(std::string_view LevelId) const
    {
        const auto It = IndexById.find(std::string(LevelId));
        return It == IndexById.end() ? -1 : It->second;
    }

    std::vector<int32> FLevelGraph::OutgoingEdges(int32 Node) const
    {
        std::vector<int32> Out;
        for (int32 E = 0; E < NumTransitions(); ++E)
        {
            if (EdgeFrom[E] == Node) Out.push_back(E);
        }
        return Out;
    }

    std::vector<std::string> FLevelGraph::Bfs(std::string_view Start, const FEdgePredicate& Pred) const
    {
        std::vector<std::string> Order;
        const int32 S = IndexOf(Start);
        if (S < 0) return Order;
        std::vector<bool> Seen(Nodes.size(), false);
        std::deque<int32> Queue{S};
        Seen[S] = true;
        while (!Queue.empty())
        {
            const int32 N = Queue.front();
            Queue.pop_front();
            Order.push_back(Nodes[N].Id);
            for (int32 E = 0; E < NumTransitions(); ++E)
            {
                if (EdgeFrom[E] != N || (Pred && !Pred(Edges[E]))) continue;
                if (!Seen[EdgeTo[E]])
                {
                    Seen[EdgeTo[E]] = true;
                    Queue.push_back(EdgeTo[E]);
                }
            }
        }
        return Order;
    }

    std::vector<std::string> FLevelGraph::Dfs(std::string_view Start, const FEdgePredicate& Pred) const
    {
        std::vector<std::string> Order;
        const int32 S = IndexOf(Start);
        if (S < 0) return Order;
        std::vector<bool> Seen(Nodes.size(), false);
        std::vector<int32> Stack{S};
        while (!Stack.empty())
        {
            const int32 N = Stack.back();
            Stack.pop_back();
            if (Seen[N]) continue;
            Seen[N] = true;
            Order.push_back(Nodes[N].Id);
            // Push in reverse so that the first edge in database order is explored first.
            for (int32 E = NumTransitions() - 1; E >= 0; --E)
            {
                if (EdgeFrom[E] == N && !Seen[EdgeTo[E]] && (!Pred || Pred(Edges[E])))
                {
                    Stack.push_back(EdgeTo[E]);
                }
            }
        }
        return Order;
    }

    std::vector<int32> FLevelGraph::ShortestRoute(std::string_view Start, std::string_view Goal, const FEdgePredicate& Pred) const
    {
        const int32 S = IndexOf(Start);
        const int32 G = IndexOf(Goal);
        if (S < 0 || G < 0 || S == G) return {};
        std::vector<int32> ViaEdge(Nodes.size(), -1);
        std::vector<bool> Seen(Nodes.size(), false);
        std::deque<int32> Queue{S};
        Seen[S] = true;
        while (!Queue.empty())
        {
            const int32 N = Queue.front();
            Queue.pop_front();
            if (N == G) break;
            for (int32 E = 0; E < NumTransitions(); ++E)
            {
                if (EdgeFrom[E] != N || Seen[EdgeTo[E]] || (Pred && !Pred(Edges[E]))) continue;
                Seen[EdgeTo[E]] = true;
                ViaEdge[EdgeTo[E]] = E;
                Queue.push_back(EdgeTo[E]);
            }
        }
        if (!Seen[G]) return {};
        std::vector<int32> Route;
        for (int32 N = G; N != S; N = EdgeFrom[ViaEdge[N]])
        {
            Route.push_back(ViaEdge[N]);
        }
        std::reverse(Route.begin(), Route.end());
        return Route;
    }

    std::vector<FLevelGraph::FIssue> FLevelGraph::Validate(std::string_view EntryLevel) const
    {
        std::vector<FIssue> Issues = BuildProblems;
        const int32 Entry = IndexOf(EntryLevel);
        if (Entry < 0)
        {
            Issues.push_back({FIssue::EKind::UnreachableLevel, std::string(EntryLevel), "entry level is not in the graph"});
            return Issues;
        }

        const std::vector<std::string> Reachable = Bfs(EntryLevel);
        std::vector<bool> IsReachable(Nodes.size(), false);
        for (const std::string& Id : Reachable) IsReachable[IndexOf(Id)] = true;

        bool bAnyReality = false;
        for (const FLevelRecord& L : Nodes) bAnyReality |= L.bIsReality;

        for (int32 N = 0; N < NumLevels(); ++N)
        {
            const FLevelRecord& L = Nodes[N];
            if (!IsReachable[N] && !L.bIsolated)
            {
                Issues.push_back({FIssue::EKind::UnreachableLevel, L.Id, "level '" + L.Id + "' cannot be reached from '" + std::string(EntryLevel) + "'"});
            }
            if (!L.bIsReality && !L.bNoKnownExit && OutgoingEdges(N).empty())
            {
                Issues.push_back({FIssue::EKind::DeadEnd, L.Id, "level '" + L.Id + "' has no outgoing transition and is not documented as exitless"});
            }
            if (bAnyReality && IsReachable[N] && !L.bIsReality && !L.bNoKnownExit)
            {
                bool bReachesReality = false;
                for (const std::string& Id : Bfs(L.Id))
                {
                    if (Nodes[IndexOf(Id)].bIsReality) { bReachesReality = true; break; }
                }
                if (!bReachesReality)
                {
                    // Informational: many canons simply do not document a way home. Reported, never auto-fixed.
                    Issues.push_back({FIssue::EKind::NoRouteToReality, L.Id, "no documented route from '" + L.Id + "' back to reality"});
                }
            }
        }
        return Issues;
    }
}
