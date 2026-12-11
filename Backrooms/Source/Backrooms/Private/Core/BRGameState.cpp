#include "Core/BRGameState.h"

#include "Core/BRLog.h"
#include "Net/UnrealNetwork.h"
#include "World/BRLevel0WorldManager.h"

#include "BackroomsCore/CoreDefines.h"

ABRGameState::ABRGameState()
{
	bReplicates = true;
}

void ABRGameState::GetLifetimeReplicatedProps(TArray<FLifetimeProperty>& OutLifetimeProps) const
{
	Super::GetLifetimeReplicatedProps(OutLifetimeProps);
	DOREPLIFETIME(ABRGameState, WorldSeed);
	DOREPLIFETIME(ABRGameState, bHasWorldSeed);
	DOREPLIFETIME(ABRGameState, GenerationVersion);
	DOREPLIFETIME(ABRGameState, RulesetId);
	DOREPLIFETIME(ABRGameState, CurrentLevelId);
	DOREPLIFETIME(ABRGameState, bCeilingSetDressing);
}

void ABRGameState::BeginPlay()
{
	Super::BeginPlay();

	// Every machine (listen server, clients) runs its own local, non-replicated world manager.
	ABRLevel0WorldManager::FindOrSpawn(GetWorld());
}

void ABRGameState::InitWorld(int64 InSeed, FName InRulesetId, const FString& InLevelId, bool bInCeilingSetDressing)
{
	check(HasAuthority());
	WorldSeed = InSeed;
	RulesetId = InRulesetId;
	CurrentLevelId = InLevelId;
	bCeilingSetDressing = bInCeilingSetDressing;
	GenerationVersion = static_cast<int32>(br::GenerationVersion);
	bHasWorldSeed = true;
	UE_LOG(LogBackrooms, Log, TEXT("World initialised: seed=%lld ruleset=%s level=%s"), WorldSeed, *RulesetId.ToString(), *CurrentLevelId);
}

void ABRGameState::OnRep_WorldSeed()
{
	if (GenerationVersion != 0 && GenerationVersion != static_cast<int32>(br::GenerationVersion))
	{
		UE_LOG(LogBackrooms, Error, TEXT("Generation version mismatch: server %d, client %u. The client would build a different world."),
			GenerationVersion, br::GenerationVersion);
	}
	UE_LOG(LogBackrooms, Log, TEXT("Received world seed %lld"), WorldSeed);
}
