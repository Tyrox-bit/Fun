#include "Core/BRGameMode.h"

#include "Core/BRGameState.h"
#include "Core/BRLog.h"
#include "Core/BRPlayerController.h"
#include "Engine/GameInstance.h"
#include "GameFramework/Character.h"
#include "Kismet/GameplayStatics.h"
#include "Lore/BRLoreSubsystem.h"
#include "Lore/BRRulesetDefinition.h"
#include "Misc/DateTime.h"
#include "Player/BRCharacter.h"
#include "UI/BRHUD.h"
#include "World/BRLevel0WorldManager.h"

#include "BackroomsCore/Hash.h"

ABRGameMode::ABRGameMode()
{
	DefaultPawnClass = ABRCharacter::StaticClass();
	PlayerControllerClass = ABRPlayerController::StaticClass();
	GameStateClass = ABRGameState::StaticClass();
	HUDClass = ABRHUD::StaticClass();
}

void ABRGameMode::InitGame(const FString& MapName, const FString& Options, FString& ErrorMessage)
{
	Super::InitGame(MapName, Options, ErrorMessage);

	const FString SeedOption = UGameplayStatics::ParseOption(Options, TEXT("Seed"));
	if (!SeedOption.IsEmpty() && SeedOption.IsNumeric())
	{
		ChosenSeed = FCString::Atoi64(*SeedOption);
	}
	else
	{
		// Mixed wall clock + cycle counter; logged so that any session can be reproduced with ?Seed=.
		ChosenSeed = static_cast<int64>(br::HashValues(static_cast<uint64>(FDateTime::UtcNow().GetTicks()),
			static_cast<uint64>(FPlatformTime::Cycles64())) & 0x7FFFFFFFFFFFFFFFull);
	}

	bFrontEnd = UGameplayStatics::ParseOption(Options, TEXT("Menu")) == TEXT("1");
	OptionCanon = UGameplayStatics::ParseOption(Options, TEXT("Canon"));
	const FString TierOption = UGameplayStatics::ParseOption(Options, TEXT("MinTier"));
	OptionMinTier = TierOption.IsNumeric() ? FMath::Clamp(FCString::Atoi(*TierOption), 0, 2) : -1;
}

void ABRGameMode::InitGameState()
{
	Super::InitGameState();

	FName RulesetId = TEXT("dev-classic-original-2019");
	FString EntryLevel = TEXT("backrooms");
	TArray<FString> Canons = { TEXT("original-2019") };
	EBRVerification MinTier = EBRVerification::Secondary;
	bool bSetDressing = true;
	if (Ruleset)
	{
		RulesetId = Ruleset->RulesetId;
		EntryLevel = Ruleset->EntryLevelId;
		Canons = Ruleset->CanonIds;
		MinTier = Ruleset->MinVerification;
		bSetDressing = Ruleset->bAllowCeilingSetDressing;
	}

	UBRLoreSubsystem* Lore = GetGameInstance() ? GetGameInstance()->GetSubsystem<UBRLoreSubsystem>() : nullptr;
	if (!OptionCanon.IsEmpty())
	{
		// Chosen on the expedition screen. The entry level is derived from the lore, never typed in.
		Canons = { OptionCanon };
		if (OptionMinTier >= 0)
		{
			MinTier = static_cast<EBRVerification>(OptionMinTier);
		}
		RulesetId = FName(*FString::Printf(TEXT("custom-%s-tier%d"), *OptionCanon, static_cast<int32>(MinTier)));
		const FString Entry = Lore ? Lore->FindEntryLevel(OptionCanon, MinTier) : FString();
		if (!Entry.IsEmpty())
		{
			EntryLevel = Entry;
		}
	}

	if (Lore)
	{
		if (!Lore->ApplyRuleset(Canons, MinTier, EntryLevel))
		{
			UE_LOG(LogBackrooms, Error, TEXT("Ruleset '%s' does not admit its entry level '%s'. Continuing so the environment can be tested, but this ruleset is not lore-valid."),
				*RulesetId.ToString(), *EntryLevel);
		}
	}

	if (ABRGameState* GS = GetGameState<ABRGameState>())
	{
		GS->InitWorld(ChosenSeed, RulesetId, Canons.Num() > 0 ? Canons[0] : FString(), MinTier, EntryLevel, bSetDressing);
		GS->SetFrontEnd(bFrontEnd);
	}
}

void ABRGameMode::PreLogin(const FString& Options, const FString& Address, const FUniqueNetIdRepl& UniqueId, FString& ErrorMessage)
{
	Super::PreLogin(Options, Address, UniqueId, ErrorMessage);
	if (ErrorMessage.IsEmpty() && GameState && GameState->PlayerArray.Num() >= MaxCoopPlayers)
	{
		ErrorMessage = TEXT("Session is full");
	}
}

void ABRGameMode::RestartPlayer(AController* NewPlayer)
{
	if (!NewPlayer || NewPlayer->IsPendingKillPending())
	{
		return;
	}
	if (bFrontEnd)
	{
		return; // title screen: the HUD drives a menu camera, nobody gets a pawn
	}

	ABRLevel0WorldManager* Manager = ABRLevel0WorldManager::FindOrSpawn(GetWorld());
	if (!Manager || !Manager->EnsureInitialized())
	{
		Super::RestartPlayer(NewPlayer);
		return;
	}

	// Players start side by side on cell centres of chunk (0,0). Cell centres are always free:
	// walls lie on cell edges, pillars and posts on cell corners.
	const int32 PlayerIndex = SpawnedPlayers++;
	const int64 CellX = 6 + (PlayerIndex % 4);
	const int64 CellY = 6 + (PlayerIndex / 4);

	const FVector Floor = Manager->CellCenterToWorld(CellX, CellY);
	Manager->EnsureChunksAround(Floor, 1); // floor and walls exist before the pawn is placed

	float HalfHeight = 88.f;
	if (const ACharacter* DefaultChar = Cast<ACharacter>(GetDefaultPawnClassForController(NewPlayer)->GetDefaultObject()))
	{
		HalfHeight = DefaultChar->GetDefaultHalfHeight();
	}
	const FRotator Facing(0.0, 90.0 * (PlayerIndex % 4), 0.0);
	RestartPlayerAtTransform(NewPlayer, FTransform(Facing, Floor + FVector(0, 0, HalfHeight + 2.0)));
}
