#include "Lore/BRLoreSubsystem.h"

#include "Core/BRLog.h"
#include "HAL/FileManager.h"
#include "Misc/FileHelper.h"
#include "Misc/Paths.h"

#include "BackroomsCore/LevelGraph.h"
#include "BackroomsCore/Lore.h"

#include <string>

namespace
{
	std::string ToUtf8(const FString& Text)
	{
		const FTCHARToUTF8 Converter(*Text);
		return std::string(Converter.Get(), Converter.Length());
	}

	FString FromUtf8(const std::string& Text)
	{
		return FString(UTF8_TO_TCHAR(Text.c_str()));
	}

	br::EVerification ToCore(EBRVerification V)
	{
		return static_cast<br::EVerification>(static_cast<int32>(V));
	}
}

UBRLoreSubsystem::UBRLoreSubsystem() = default;
UBRLoreSubsystem::~UBRLoreSubsystem() = default;

void UBRLoreSubsystem::Initialize(FSubsystemCollectionBase& Collection)
{
	Super::Initialize(Collection);
	LoadDatabase();
}

void UBRLoreSubsystem::Deinitialize()
{
	ActiveGraph.Reset();
	Database.Reset();
	Super::Deinitialize();
}

void UBRLoreSubsystem::LoadDatabase()
{
	Database = MakeUnique<br::FLoreDatabase>();
	LoadErrors = 0;

	const FString Dir = FPaths::Combine(FPaths::ProjectContentDir(), TEXT("Lore"));
	TArray<FString> Files;
	IFileManager::Get().FindFiles(Files, *FPaths::Combine(Dir, TEXT("*.json")), true, false);
	Files.Sort(); // deterministic load order, identical to brcli

	std::vector<br::FLoreIssue> Issues;
	for (const FString& File : Files)
	{
		FString Text;
		if (!FFileHelper::LoadFileToString(Text, *FPaths::Combine(Dir, File)))
		{
			UE_LOG(LogBackrooms, Error, TEXT("Lore: cannot read %s"), *File);
			++LoadErrors;
			continue;
		}
		std::vector<br::FLoreIssue> FileIssues;
		br::LoadLoreJson(ToUtf8(Text), *Database, FileIssues);
		for (br::FLoreIssue& Issue : FileIssues)
		{
			Issue.Message = ToUtf8(File) + ": " + Issue.Message;
			Issues.push_back(Issue);
		}
	}
	br::ValidateLore(*Database, Issues);

	for (const br::FLoreIssue& Issue : Issues)
	{
		if (Issue.Severity == br::FLoreIssue::ESeverity::Error)
		{
			++LoadErrors;
			UE_LOG(LogBackrooms, Error, TEXT("Lore: %s"), *FromUtf8(Issue.Message));
		}
		else
		{
			UE_LOG(LogBackrooms, Warning, TEXT("Lore: %s"), *FromUtf8(Issue.Message));
		}
	}
	UE_LOG(LogBackrooms, Log, TEXT("Lore: %d files, %d canons, %d levels, %d transitions, %d entities, %d errors"),
		Files.Num(), static_cast<int32>(Database->Canons.size()), static_cast<int32>(Database->Levels.size()),
		static_cast<int32>(Database->Transitions.size()), static_cast<int32>(Database->Entities.size()), LoadErrors);
}

bool UBRLoreSubsystem::ApplyRuleset(const TArray<FString>& CanonIds, EBRVerification MinVerification, const FString& EntryLevelId)
{
	if (!Database)
	{
		return false;
	}
	br::FGraphFilter Filter;
	for (const FString& Id : CanonIds)
	{
		Filter.CanonIds.push_back(ToUtf8(Id));
	}
	Filter.MinVerification = ToCore(MinVerification);
	ActiveGraph = MakeUnique<br::FLevelGraph>(br::FLevelGraph::Build(*Database, Filter));

	for (const br::FLevelGraph::FIssue& Issue : ActiveGraph->Validate(ToUtf8(EntryLevelId)))
	{
		UE_LOG(LogBackrooms, Log, TEXT("Lore graph: %s"), *FromUtf8(Issue.Message));
	}

	const bool bEntryAdmitted = ActiveGraph->IndexOf(ToUtf8(EntryLevelId)) >= 0;
	if (!bEntryAdmitted)
	{
		UE_LOG(LogBackrooms, Error, TEXT("Lore: entry level '%s' is not admitted by the ruleset (canons/verification tier)"), *EntryLevelId);
	}
	return bEntryAdmitted;
}

bool UBRLoreSubsystem::GetLevelInfo(const FString& LevelId, FBRLevelInfo& OutInfo) const
{
	if (!ActiveGraph)
	{
		return false;
	}
	const int32 Index = ActiveGraph->IndexOf(ToUtf8(LevelId));
	if (Index < 0)
	{
		return false;
	}
	const br::FLevelRecord& L = ActiveGraph->Level(Index);
	OutInfo.LevelId = FromUtf8(L.Id);
	OutInfo.CanonId = FromUtf8(L.CanonId);
	OutInfo.Title = FromUtf8(L.Title);
	OutInfo.Verification = static_cast<EBRVerification>(static_cast<int32>(L.Verification));
	OutInfo.bNoKnownExit = L.bNoKnownExit;
	OutInfo.Entities.Reset();
	for (const std::string& E : L.Entities)
	{
		OutInfo.Entities.Add(FromUtf8(E));
	}
	return true;
}

TArray<FString> UBRLoreSubsystem::GetReachableLevels(const FString& Start) const
{
	TArray<FString> Out;
	if (ActiveGraph)
	{
		for (const std::string& Id : ActiveGraph->Bfs(ToUtf8(Start)))
		{
			Out.Add(FromUtf8(Id));
		}
	}
	return Out;
}

TArray<FBRCanonSummary> UBRLoreSubsystem::GetCanonSummaries() const
{
	TArray<FBRCanonSummary> Out;
	if (!Database)
	{
		return Out;
	}
	for (const br::FCanon& Canon : Database->Canons)
	{
		FBRCanonSummary& S = Out.AddDefaulted_GetRef();
		S.CanonId = FromUtf8(Canon.Id);
		S.Title = FromUtf8(Canon.Title);
		S.Summary = FromUtf8(Canon.Summary.empty() ? Canon.Description : Canon.Summary);
		for (const br::FLevelRecord& L : Database->Levels)
		{
			if (L.CanonId != Canon.Id || L.bIsReality)
			{
				continue;
			}
			++S.NumPlaces;
			const EBRVerification Tier = static_cast<EBRVerification>(static_cast<int32>(L.Verification));
			if (static_cast<int32>(Tier) > static_cast<int32>(S.BestTier))
			{
				S.BestTier = Tier;
			}
		}
		for (const br::FEntityProfile& E : Database->Entities)
		{
			S.NumEntities += E.CanonId == Canon.Id ? 1 : 0;
		}
	}
	return Out;
}

FString UBRLoreSubsystem::FindEntryLevel(const FString& CanonId, EBRVerification MinVerification) const
{
	if (!Database)
	{
		return FString();
	}
	const std::string Canon = ToUtf8(CanonId);
	for (const br::FLevelRecord& L : Database->Levels)
	{
		if (L.CanonId == Canon && L.bImplemented && !L.bIsReality
			&& static_cast<int32>(L.Verification) >= static_cast<int32>(MinVerification))
		{
			return FromUtf8(L.Id);
		}
	}
	return FString();
}

EBRVerification UBRLoreSubsystem::GetLevelTier(const FString& CanonId, const FString& LevelId) const
{
	if (const br::FLevelRecord* L = Database ? Database->FindLevel(ToUtf8(CanonId), ToUtf8(LevelId)) : nullptr)
	{
		return static_cast<EBRVerification>(static_cast<int32>(L->Verification));
	}
	return EBRVerification::Unverified;
}

bool UBRLoreSubsystem::GetRecordInfo(const FString& CanonId, const FString& LevelId, FBRLevelInfo& OutInfo) const
{
	const br::FLevelRecord* L = Database ? Database->FindLevel(ToUtf8(CanonId), ToUtf8(LevelId)) : nullptr;
	if (!L)
	{
		return false;
	}
	OutInfo.LevelId = FromUtf8(L->Id);
	OutInfo.CanonId = FromUtf8(L->CanonId);
	OutInfo.Title = FromUtf8(L->Title);
	OutInfo.Verification = static_cast<EBRVerification>(static_cast<int32>(L->Verification));
	OutInfo.bNoKnownExit = L->bNoKnownExit;
	OutInfo.Entities.Reset();
	for (const std::string& E : L->Entities)
	{
		OutInfo.Entities.Add(FromUtf8(E));
	}
	return true;
}
