#pragma once

#include "CoreMinimal.h"
#include "GameFramework/GameModeBase.h"
#include "BRGameMode.generated.h"

class UBRRulesetDefinition;

/**
 * Server-only rules. Chooses the world seed and ruleset, validates the lore for that ruleset and
 * spawns players at safe cell centres (never inside walls or pillars: those sit on cell edges/corners).
 *
 * URL options:  ?Seed=<int64>  fixed seed (reproducible sessions, bug reports)
 */
UCLASS()
class BACKROOMS_API ABRGameMode : public AGameModeBase
{
	GENERATED_BODY()

public:
	ABRGameMode();

	virtual void InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage) override;
	virtual void InitGameState() override;
	virtual void RestartPlayer(AController* NewPlayer) override;

	/** Optional ruleset asset. Without one, the built-in development ruleset below is used. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Backrooms")
	TObjectPtr<UBRRulesetDefinition> Ruleset;

	/** Phase 1 target: four co-operative players. The architecture does not hard-code this. */
	UPROPERTY(EditDefaultsOnly, BlueprintReadOnly, Category = "Backrooms", meta = (ClampMin = "1", ClampMax = "16"))
	int32 MaxCoopPlayers = 4;

	virtual void PreLogin(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId, FString& ErrorMessage) override;

private:
	int64 ChosenSeed = 0;
	int32 SpawnedPlayers = 0;
};
