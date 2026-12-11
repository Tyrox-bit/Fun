#include "BackroomsCore/Lore.h"
#include "BackroomsCore/MiniJson.h"

#include <set>
#include <utility>

namespace br
{
    const char* ToString(EVerification V)
    {
        switch (V)
        {
        case EVerification::Primary: return "primary";
        case EVerification::Secondary: return "secondary";
        default: return "unverified";
        }
    }

    bool ParseVerification(std::string_view Text, EVerification& Out)
    {
        if (Text == "primary") { Out = EVerification::Primary; return true; }
        if (Text == "secondary") { Out = EVerification::Secondary; return true; }
        if (Text == "unverified") { Out = EVerification::Unverified; return true; }
        return false;
    }

    bool ParseAvailability(std::string_view Text, EAvailability& Out)
    {
        if (Text == "common") { Out = EAvailability::Common; return true; }
        if (Text == "conditional") { Out = EAvailability::Conditional; return true; }
        if (Text == "rare") { Out = EAvailability::Rare; return true; }
        if (Text == "hidden") { Out = EAvailability::Hidden; return true; }
        return false;
    }

    const FCanon* FLoreDatabase::FindCanon(std::string_view Id) const
    {
        for (const FCanon& C : Canons)
        {
            if (C.Id == Id) return &C;
        }
        return nullptr;
    }

    const FLevelRecord* FLoreDatabase::FindLevel(std::string_view CanonId, std::string_view LevelId) const
    {
        for (const FLevelRecord& L : Levels)
        {
            if (L.CanonId == CanonId && L.Id == LevelId) return &L;
        }
        return nullptr;
    }

    const FEntityProfile* FLoreDatabase::FindEntity(std::string_view CanonId, std::string_view EntityId) const
    {
        for (const FEntityProfile& E : Entities)
        {
            if (E.CanonId == CanonId && E.Id == EntityId) return &E;
        }
        return nullptr;
    }

    namespace
    {
        void Error(std::vector<FLoreIssue>& Issues, std::string Message)
        {
            Issues.push_back({FLoreIssue::ESeverity::Error, std::move(Message)});
        }

        void Warn(std::vector<FLoreIssue>& Issues, std::string Message)
        {
            Issues.push_back({FLoreIssue::ESeverity::Warning, std::move(Message)});
        }

        std::vector<FSourceRef> ReadSources(const json::FValue& Obj)
        {
            std::vector<FSourceRef> Out;
            if (const json::FValue* Arr = Obj.Find("sources"); Arr && Arr->IsArray())
            {
                for (const json::FValue& S : Arr->Items)
                {
                    Out.push_back({S.GetString("url"), S.GetString("revision"), S.GetString("accessed"), S.GetString("note")});
                }
            }
            return Out;
        }

        bool ReadVerification(const json::FValue& Obj, EVerification& Out, const std::string& Where, std::vector<FLoreIssue>& Issues)
        {
            const std::string Text = Obj.GetString("verification");
            if (!ParseVerification(Text, Out))
            {
                Error(Issues, Where + ": missing or invalid \"verification\" (primary|secondary|unverified), got '" + Text + "'");
                return false;
            }
            return true;
        }

        bool RequireString(const json::FValue& Obj, const char* Key, std::string& Out, const std::string& Where, std::vector<FLoreIssue>& Issues)
        {
            const json::FValue* V = Obj.Find(Key);
            if (!V || !V->IsString() || V->Text.empty())
            {
                Error(Issues, Where + ": required string field \"" + Key + "\" missing");
                return false;
            }
            Out = V->Text;
            return true;
        }
    }

    bool LoadLoreJson(std::string_view JsonText, FLoreDatabase& Db, std::vector<FLoreIssue>& Issues)
    {
        const json::FParseResult Parsed = json::Parse(JsonText);
        if (!Parsed.bOk)
        {
            Error(Issues, "JSON syntax error at " + Parsed.Error);
            return false;
        }
        const json::FValue& Root = Parsed.Root;
        if (!Root.IsObject())
        {
            Error(Issues, "lore document root must be an object");
            return false;
        }

        bool bOk = true;

        if (const json::FValue* Arr = Root.Find("canons"); Arr && Arr->IsArray())
        {
            for (const json::FValue& C : Arr->Items)
            {
                FCanon Canon;
                bOk &= RequireString(C, "id", Canon.Id, "canon", Issues);
                Canon.Title = C.GetString("title");
                Canon.Summary = C.GetString("summary");
                Canon.Description = C.GetString("description");
                Canon.Sources = ReadSources(C);
                Db.Canons.push_back(std::move(Canon));
            }
        }

        if (const json::FValue* Arr = Root.Find("levels"); Arr && Arr->IsArray())
        {
            for (const json::FValue& L : Arr->Items)
            {
                FLevelRecord Level;
                const std::string Where = "level '" + L.GetString("id") + "' (" + L.GetString("canon") + ")";
                bOk &= RequireString(L, "id", Level.Id, Where, Issues);
                bOk &= RequireString(L, "canon", Level.CanonId, Where, Issues);
                bOk &= ReadVerification(L, Level.Verification, Where, Issues);
                Level.Number = L.GetString("number");
                Level.Title = L.GetString("title");
                Level.SourceRevision = L.GetString("sourceRevision");
                Level.Sources = ReadSources(L);
                Level.Appearance = L.GetString("appearance");
                Level.EnvironmentalProperties = L.GetString("environment");
                Level.SurvivalDifficulty = L.GetString("survivalDifficulty");
                Level.Entities = L.GetStringArray("entities");
                Level.Resources = L.GetStringArray("resources");
                Level.Anomalies = L.GetStringArray("anomalies");
                Level.EntranceNotes = L.GetStringArray("entrances");
                Level.ExitNotes = L.GetStringArray("exits");
                Level.bIsReality = L.GetBool("isReality");
                Level.bNoKnownExit = L.GetBool("noKnownExit");
                Level.bIsolated = L.GetBool("isolated");
                Level.bImplemented = L.GetBool("implemented");
                Db.Levels.push_back(std::move(Level));
            }
        }

        if (const json::FValue* Arr = Root.Find("transitions"); Arr && Arr->IsArray())
        {
            for (const json::FValue& T : Arr->Items)
            {
                FTransition Edge;
                const std::string Where = "transition " + T.GetString("from") + " -> " + T.GetString("to");
                bOk &= RequireString(T, "from", Edge.From, Where, Issues);
                bOk &= RequireString(T, "to", Edge.To, Where, Issues);
                bOk &= RequireString(T, "canon", Edge.CanonId, Where, Issues);
                bOk &= RequireString(T, "mechanism", Edge.Mechanism, Where, Issues);
                bOk &= ReadVerification(T, Edge.Verification, Where, Issues);
                Edge.Conditions = T.GetStringArray("conditions");
                const std::string Avail = T.GetString("availability", "common");
                if (!ParseAvailability(Avail, Edge.Availability))
                {
                    Error(Issues, Where + ": invalid availability '" + Avail + "'");
                    bOk = false;
                }
                const int64 Weight = T.GetInt("weight", 1);
                if (Weight < 0 || Weight > 1000000)
                {
                    Error(Issues, Where + ": weight out of range");
                    bOk = false;
                }
                Edge.Weight = static_cast<uint32>(Weight);
                Edge.Sources = ReadSources(T);
                Db.Transitions.push_back(std::move(Edge));
            }
        }

        if (const json::FValue* Arr = Root.Find("entities"); Arr && Arr->IsArray())
        {
            for (const json::FValue& E : Arr->Items)
            {
                FEntityProfile Entity;
                const std::string Where = "entity '" + E.GetString("id") + "' (" + E.GetString("canon") + ")";
                bOk &= RequireString(E, "id", Entity.Id, Where, Issues);
                bOk &= RequireString(E, "canon", Entity.CanonId, Where, Issues);
                bOk &= ReadVerification(E, Entity.Verification, Where, Issues);
                Entity.Name = E.GetString("name");
                Entity.Sources = ReadSources(E);
                Entity.Appearance = E.GetString("appearance");
                Entity.Habitat = E.GetStringArray("habitat");
                Entity.Movement = E.GetString("movement");
                Entity.Detection = E.GetString("detection");
                Entity.Hostility = E.GetString("hostility");
                Entity.Behaviour = E.GetString("behaviour");
                Entity.PlayerInteraction = E.GetString("playerInteraction");
                Entity.Audio = E.GetString("audio");
                Db.Entities.push_back(std::move(Entity));
            }
        }

        return bOk;
    }

    void ValidateLore(const FLoreDatabase& Db, std::vector<FLoreIssue>& Issues)
    {
        std::set<std::string> CanonIds;
        for (const FCanon& C : Db.Canons)
        {
            if (!CanonIds.insert(C.Id).second)
            {
                Error(Issues, "duplicate canon id '" + C.Id + "'");
            }
        }

        std::set<std::pair<std::string, std::string>> LevelKeys;
        for (const FLevelRecord& L : Db.Levels)
        {
            const std::string Where = "level '" + L.Id + "' (" + L.CanonId + ")";
            if (!CanonIds.count(L.CanonId))
            {
                Error(Issues, Where + ": unknown canon");
            }
            if (!LevelKeys.insert({L.CanonId, L.Id}).second)
            {
                Error(Issues, Where + ": duplicate level in the same canon");
            }
            if (L.Verification != EVerification::Unverified && L.Sources.empty())
            {
                Error(Issues, Where + ": marked " + ToString(L.Verification) + " but lists no sources");
            }
            if (L.Verification == EVerification::Primary)
            {
                for (const FSourceRef& S : L.Sources)
                {
                    if (S.Url.empty() || (S.Revision.empty() && S.AccessedOn.empty()))
                    {
                        Error(Issues, Where + ": primary records need a source URL plus revision or access date");
                    }
                }
            }
            if (L.Verification != EVerification::Primary && L.bImplemented)
            {
                Warn(Issues, Where + ": implemented in game but not verified against a primary source");
            }
            for (const std::string& EntityId : L.Entities)
            {
                if (!Db.FindEntity(L.CanonId, EntityId))
                {
                    Error(Issues, Where + ": references entity '" + EntityId + "' that has no profile in the same canon");
                }
            }
        }

        for (const FTransition& T : Db.Transitions)
        {
            const std::string Where = "transition " + T.From + " -> " + T.To + " (" + T.CanonId + ")";
            if (!CanonIds.count(T.CanonId))
            {
                Error(Issues, Where + ": unknown canon");
            }
            if (!LevelKeys.count({T.CanonId, T.From}))
            {
                Error(Issues, Where + ": source level not documented in this canon");
            }
            if (!LevelKeys.count({T.CanonId, T.To}))
            {
                Error(Issues, Where + ": destination level not documented in this canon");
            }
            if (T.Verification != EVerification::Unverified && T.Sources.empty())
            {
                Error(Issues, Where + ": marked " + ToString(T.Verification) + " but lists no sources");
            }
        }

        std::set<std::pair<std::string, std::string>> EntityKeys;
        for (const FEntityProfile& E : Db.Entities)
        {
            const std::string Where = "entity '" + E.Id + "' (" + E.CanonId + ")";
            if (!CanonIds.count(E.CanonId))
            {
                Error(Issues, Where + ": unknown canon");
            }
            if (!EntityKeys.insert({E.CanonId, E.Id}).second)
            {
                Error(Issues, Where + ": duplicate entity in the same canon");
            }
            for (const std::string& Habitat : E.Habitat)
            {
                if (!LevelKeys.count({E.CanonId, Habitat}))
                {
                    Warn(Issues, Where + ": habitat level '" + Habitat + "' is not documented in this canon");
                }
            }
        }
    }
}
