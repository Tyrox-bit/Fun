#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameStateBase.h"
#include "BRGameState.generated.h"

/**
 * Replicated session state. The world seed is the ONLY world data that crosses the network:
 * every machine regenerates identical geometry from (seed, generation version, ruleset).
 */
UCLASS()
class BACKROOMS_API ABRGameState : public AGameStateBase
{
	GENERATED_BODY()

public:
	ABRGameState();

	virtual void GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const override;
	virtual void BeginPlay() override;

	/** Server only. */
	void InitWorld(int64 InSeed, FName InRulesetId, const FString& InLevelId, bool bInCeilingSetDressing);

	bool HasWorldSeed() const { return bHasWorldSeed; }
	int64 GetWorldSeed() const { return WorldSeed; }
	bool AllowsCeilingSetDressing() const { return bCeilingSetDressing; }

	UFUNCTION(BlueprintPure, Category = "Backrooms")
	FString GetWorldSeedString() const { return FString::Printf(TEXT("%lld"), WorldSeed); }

	UFUNCTION(BlueprintPure, Category = "Backrooms")
	FName GetRulesetId() const { return RulesetId; }

	UFUNCTION(BlueprintPure, Category = "Backrooms")
	const FString& GetCurrentLevelId() const { return CurrentLevelId; }

protected:
	UFUNCTION()
	void OnRep_WorldSeed();

	UPROPERTY(ReplicatedUsing = OnRep_WorldSeed)
	int64 WorldSeed = 0;

	UPROPERTY(Replicated)
	bool bHasWorldSeed = false;

	/** Clients compare this with their own build; a mismatch means they would generate a different world. */
	UPROPERTY(Replicated)
	int32 GenerationVersion = 0;

	UPROPERTY(Replicated)
	FName RulesetId;

	UPROPERTY(Replicated)
	FString CurrentLevelId;

	UPROPERTY(Replicated)
	bool bCeilingSetDressing = true;
};
