#include "Core/BRPlayerController.h"

#include "Core/BRGameState.h"
#include "Core/BRLog.h"
#include "Engine/Engine.h"
#include "Engine/GameInstance.h"
#include "Lore/BRLoreSubsystem.h"
#include "World/BRLevel0WorldManager.h"

#include "BackroomsCore/CoreDefines.h"

ABRPlayerController::ABRPlayerController()
{
	bShowMouseCursor = false;
}

void ABRPlayerController::BeginPlay()
{
	Super::BeginPlay();
	if (IsLocalController())
	{
		SetInputMode(FInputModeGameOnly());
	}
}

void ABRPlayerController::BRInfo()
{
	const ABRGameState* GS = GetWorld()->GetGameState<ABRGameState>();
	FString Text = FString::Printf(TEXT("BACKROOMS  generation v%u"), br::GenerationVersion);
	if (GS)
	{
		Text += FString::Printf(TEXT("\nseed %s  ruleset %s  level '%s'"), *GS->GetWorldSeedString(), *GS->GetRulesetId().ToString(), *GS->GetCurrentLevelId());
	}
	if (const APawn* P = GetPawn())
	{
		if (const ABRLevel0WorldManager* M = ABRLevel0WorldManager::FindOrSpawn(GetWorld()))
		{
			const FIntPoint C = M->WorldToChunk(P->GetActorLocation());
			Text += FString::Printf(TEXT("\nchunk (%d, %d)  location %s"), C.X, C.Y, *P->GetActorLocation().ToString());
		}
	}
	if (const UBRLoreSubsystem* Lore = GetGameInstance() ? GetGameInstance()->GetSubsystem<UBRLoreSubsystem>() : nullptr)
	{
		FBRLevelInfo Info;
		if (GS && Lore->GetLevelInfo(GS->GetCurrentLevelId(), Info))
		{
			Text += FString::Printf(TEXT("\nlore: '%s' canon %s, verification %s"), *Info.Title, *Info.CanonId,
				*StaticEnum<EBRVerification>()->GetNameStringByValue(static_cast<int64>(Info.Verification)));
		}
		Text += FString::Printf(TEXT("\nlore load errors: %d"), Lore->GetLoadErrorCount());
	}
	UE_LOG(LogBackrooms, Display, TEXT("%s"), *Text);
	if (GEngine)
	{
		GEngine->AddOnScreenDebugMessage(-1, 10.f, FColor::Yellow, Text);
	}
}
