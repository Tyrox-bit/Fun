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

	const br::FLoreDatabase* GetDatabase() const { return Database.Get(); }
	const br::FLevelGraph* GetActiveGraph() const { return ActiveGraph.Get(); }

private:
	void LoadDatabase();

	TUniquePtr<br::FLoreDatabase> Database;
	TUniquePtr<br::FLevelGraph> ActiveGraph;
	int32 LoadErrors = 0;
};
