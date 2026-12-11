// Lore database: canons, level records, documented transitions and entity profiles.
// Every record carries its canon, its sources and a verification tier. The game never
// treats a record as authoritative just because it exists in the data files:
// a ruleset decides which canons and which minimum verification tier are playable.
#pragma once

#include "BackroomsCore/CoreDefines.h"

#include <string>
#include <string_view>
#include <vector>

namespace br
{
    /**
     * Primary    - checked against the original page/post/video (URL + revision/date recorded).
     * Secondary  - taken from a secondary source (news article, search summary, mirror). Needs review.
     * Unverified - placeholder or memory-based; must not drive gameplay in strict modes.
     */
    enum class EVerification : int32 { Unverified = 0, Secondary = 1, Primary = 2 };

    BACKROOMSCORE_API const char* ToString(EVerification V);
    BACKROOMSCORE_API bool ParseVerification(std::string_view Text, EVerification& Out);

    struct FSourceRef
    {
        std::string Url;
        std::string Revision;   // wiki revision id / upload date / archive snapshot
        std::string AccessedOn; // ISO date the source was read
        std::string Note;
    };

    struct FCanon
    {
        std::string Id;          // e.g. "original-2019", "wikidot", "fandom-historical", "kane-pixels"
        std::string Title;
        std::string Summary;     // one line for UI cards (<= 90 characters)
        std::string Description;
        std::vector<FSourceRef> Sources;
    };

    struct FLevelRecord
    {
        std::string Id;            // string on purpose: "0", "974", "9223372036854775807", "the-hub"
        std::string CanonId;
        std::string Number;        // the level number as written by the source, if any
        std::string Title;
        std::string SourceRevision;
        EVerification Verification = EVerification::Unverified;
        std::vector<FSourceRef> Sources;

        std::string Appearance;
        std::string EnvironmentalProperties;
        std::string SurvivalDifficulty;
        std::vector<std::string> Entities;  // entity ids
        std::vector<std::string> Resources;
        std::vector<std::string> Anomalies;
        std::vector<std::string> EntranceNotes;
        std::vector<std::string> ExitNotes;

        bool bIsReality = false;     // the Frontrooms / baseline reality
        bool bNoKnownExit = false;   // documented as having no exit: validation must not "fix" this
        bool bIsolated = false;      // documented as not reachable from the normal network
        bool bImplemented = false;   // playable content exists in the game
    };

    enum class EAvailability : int32 { Common = 0, Conditional = 1, Rare = 2, Hidden = 3 };

    BACKROOMSCORE_API bool ParseAvailability(std::string_view Text, EAvailability& Out);

    struct FTransition
    {
        std::string From;
        std::string To;
        std::string CanonId;
        std::string Mechanism;               // "noclip", "door", "stairwell", ...
        std::vector<std::string> Conditions; // condition tags the game must satisfy
        EAvailability Availability = EAvailability::Common;
        uint32 Weight = 1;                   // optional generation weight for exit placement
        bool bOneWay = true;                 // all edges are directed; a return trip is its own edge
        EVerification Verification = EVerification::Unverified;
        std::vector<FSourceRef> Sources;
    };

    struct FEntityProfile
    {
        std::string Id;
        std::string CanonId;
        std::string Name;
        EVerification Verification = EVerification::Unverified;
        std::vector<FSourceRef> Sources;
        std::string Appearance;
        std::vector<std::string> Habitat; // level ids
        std::string Movement;
        std::string Detection;
        std::string Hostility;
        std::string Behaviour;
        std::string PlayerInteraction;
        std::string Audio;
    };

    struct FLoreDatabase
    {
        std::vector<FCanon> Canons;
        std::vector<FLevelRecord> Levels;
        std::vector<FTransition> Transitions;
        std::vector<FEntityProfile> Entities;

        BACKROOMSCORE_API const FCanon* FindCanon(std::string_view Id) const;
        BACKROOMSCORE_API const FLevelRecord* FindLevel(std::string_view CanonId, std::string_view LevelId) const;
        BACKROOMSCORE_API const FEntityProfile* FindEntity(std::string_view CanonId, std::string_view EntityId) const;
    };

    struct FLoreIssue
    {
        enum class ESeverity { Warning, Error } Severity = ESeverity::Error;
        std::string Message;
    };

    /**
     * Appends the records of one JSON document to Db. The document is an object with any of the
     * arrays "canons", "levels", "transitions", "entities". Returns false on syntax/schema errors.
     */
    BACKROOMSCORE_API bool LoadLoreJson(std::string_view JsonText, FLoreDatabase& Db, std::vector<FLoreIssue>& Issues);

    /** Cross-reference checks: unknown canons, duplicate ids, unknown entity references, missing sources. */
    BACKROOMSCORE_API void ValidateLore(const FLoreDatabase& Db, std::vector<FLoreIssue>& Issues);
}
