#pragma once

#include "CoreMinimal.h"
#include "Lore/BRRulesetDefinition.h"
#include "Subsystems/GameInstanceSubsystem.h"

// Full definitions (pure STL, no Unreal types): TUniquePtr members of a UCLASS must not hold incomplete
// types, because UHT-generated constructors in the .gen.cpp instantiate their destructors.
#include "BackroomsCore/LevelGraph.h"
#include "BackroomsCore/Lore.h"

#include "BRLoreSubsystem.generated.h"

/** One row of the in-game lore report (debug overlay, data validation UI). */
USTRUCT(BlueprintType)
struct FBRLevelInfo
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString LevelId;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString CanonId;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString Title;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") EBRVerification Verification = EBRVerification::Unverified;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") bool bNoKnownExit = false;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") TArray<FString> Entities;
};

/** One canon as shown on the expedition setup screen. Counts come straight from the lore database. */
USTRUCT(BlueprintType)
struct FBRCanonSummary
{
	GENERATED_BODY()

	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString CanonId;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString Title;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") FString Summary;
	/** Non-reality places (levels) recorded for this canon, at any verification tier. */
	UPROPERTY(BlueprintReadOnly, Category = "Lore") int32 NumPlaces = 0;
	UPROPERTY(BlueprintReadOnly, Category = "Lore") int32 NumEntities = 0;
	/** Best tier of any level record in this canon. */
	UPROPERTY(BlueprintReadOnly, Category = "Lore") EBRVerification BestTier = EBRVerification::Unverified;
};

/**
 * Loads Content/Lore/*.json with the engine-independent BackroomsCore parser (identical code path to the
 * CI validator), validates it and builds the level graph for the active ruleset.
 * The JSON directory is staged as a non-UFS directory (see DefaultGame.ini) so packaged builds can read it.
 */
UCLASS()
class BACKROOMS_API UBRLoreSubsystem : public UGameInstanceSubsystem
{
	GENERATED_BODY()

public:
	UBRLoreSubsystem();
	virtual ~UBRLoreSubsystem() override;

	virtual void Initialize(FSubsystemCollectionBase& Collection) override;
	virtual void Deinitialize() override;

	/** Rebuilds the level graph for the given canons and minimum verification tier. Returns false if the entry level is not admitted. */
	bool ApplyRuleset(const TArray<FString>& CanonIds, EBRVerification MinVerification, const FString& EntryLevelId);

	UFUNCTION(BlueprintCallable, Category = "Backrooms|Lore")
	bool GetLevelInfo(const FString& LevelId, FBRLevelInfo& OutInfo) const;

	/** Levels reachable from Start in the active graph (BFS order). */
	UFUNCTION(BlueprintCallable, Category = "Backrooms|Lore")
	TArray<FString> GetReachableLevels(const FString& Start) const;

	UFUNCTION(BlueprintCallable, Category = "Backrooms|Lore")
	int32 GetLoadErrorCount() const { return LoadErrors; }

	/** All canons in registry order (00_canons.json). */
	UFUNCTION(BlueprintCallable, Category = "Backrooms|Lore")
	TArray<FBRCanonSummary> GetCanonSummaries() const;

	/**
	 * The level an expedition of this canon starts in: the first implemented, non-reality level whose
	 * verification tier is at least MinVerification. Empty if there is none (the UI then refuses to start).
	 */
	UFUNCTION(BlueprintCallable, Category = "Backrooms|Lore")
	FString FindEntryLevel(const FString& CanonId, EBRVerification MinVerification) const;

	/** Looks a record up in the database directly (works on clients, which never build the active graph). */
	bool GetRecordInfo(const FString& CanonId, const FString& LevelId, FBRLevelInfo& OutInfo) const;

	/** Verification tier of a level record, Unverified if unknown. */
	EBRVerification GetLevelTier(const FString& CanonId, const FString& LevelId) const;

	const br::FLoreDatabase* GetDatabase() const { return Database.Get(); }
	const br::FLevelGraph* GetActiveGraph() const { return ActiveGraph.Get(); }

private:
	void LoadDatabase();

	TUniquePtr<br::FLoreDatabase> Database;
	TUniquePtr<br::FLevelGraph> ActiveGraph;
	int32 LoadErrors = 0;
};
