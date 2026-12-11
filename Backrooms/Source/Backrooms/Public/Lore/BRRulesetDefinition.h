#pragma once

#include "CoreMinimal.h"
#include "Engine/DataAsset.h"
#include "BRRulesetDefinition.generated.h"

/** Mirrors br::EVerification. A ruleset only admits lore records at or above its minimum tier. */
UENUM(BlueprintType)
enum class EBRVerification : uint8
{
	Unverified = 0,
	Secondary = 1,
	Primary = 2
};

/**
 * Lore selection for a game mode ("Classic Lore", "Strict Canon", ...). Deliberately contains NO
 * difficulty settings: lore interpretation and difficulty are independent axes (see UBRDifficultyDefinition).
 */
UCLASS(BlueprintType)
class BACKROOMS_API UBRRulesetDefinition : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	/** Stable identifier used in save games and network handshakes. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Ruleset")
	FName RulesetId = TEXT("classic-original-2019");

	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Ruleset")
	FText DisplayName;

	/** Canon ids from Content/Lore/00_canons.json. Several canons may be combined only if their level ids do not collide. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Lore")
	TArray<FString> CanonIds = { TEXT("original-2019") };

	/** Strict modes should use Primary. Development builds may go lower, and say so on screen. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Lore")
	EBRVerification MinVerification = EBRVerification::Secondary;

	/** Level the players start in after noclipping out of reality. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Lore")
	FString EntryLevelId = TEXT("backrooms");

	/** Stained/missing ceiling tiles and flickering/dead tubes. Presentation only, never lore-relevant. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Presentation")
	bool bAllowCeilingSetDressing = true;

	virtual FPrimaryAssetId GetPrimaryAssetId() const override
	{
		return FPrimaryAssetId(TEXT("BRRuleset"), GetFName());
	}
};

/** Difficulty is separate from lore (Hardcore can be combined with any canon). Filled in during Phase 6. */
UCLASS(BlueprintType)
class BACKROOMS_API UBRDifficultyDefinition : public UPrimaryDataAsset
{
	GENERATED_BODY()

public:
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Difficulty")
	FName DifficultyId = TEXT("normal");

	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Difficulty")
	bool bPermadeath = false;
};
