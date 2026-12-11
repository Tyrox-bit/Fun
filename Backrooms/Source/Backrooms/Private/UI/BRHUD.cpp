#include "UI/BRHUD.h"

#include "Camera/PlayerCameraManager.h"
#include "Core/BRGameState.h"
#include "Core/BRLog.h"
#include "Engine/GameInstance.h"
#include "Engine/GameViewportClient.h"
#include "Engine/LocalPlayer.h"
#include "Engine/World.h"
#include "Framework/Application/SlateApplication.h"
#include "GameFramework/PlayerController.h"
#include "GameFramework/PlayerState.h"
#include "Kismet/GameplayStatics.h"
#include "Kismet/KismetSystemLibrary.h"
#include "Lore/BRLoreSubsystem.h"
#include "Misc/ConfigCacheIni.h"
#include "SocketSubsystem.h"
#include "UI/BRMenuCamera.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/BRUserPrefs.h"
#include "UI/SBRExpeditionSetup.h"
#include "UI/SBRHud.h"
#include "UI/SBRJoinScreen.h"
#include "UI/SBRMainMenu.h"
#include "UI/SBRPauseMenu.h"
#include "World/BRLevel0WorldManager.h"

#define LOCTEXT_NAMESPACE "BRHUD"

namespace
{
	constexpr int32 HudZ = 10;
	constexpr int32 ScreenZ = 50;
	const TCHAR* PrefsSection = TEXT("Backrooms.Preferences");
}

ABRHUD::ABRHUD()
{
	PrimaryActorTick.bCanEverTick = true;
	PrimaryActorTick.bTickEvenWhenPaused = true;
}

void ABRHUD::BeginPlay()
{
	Super::BeginPlay();
	APlayerController* PC = GetOwningPlayerController();
	if (!PC || !PC->IsLocalController())
	{
		return;
	}
	FBRUIStyle::Initialize();
	FBRUserPrefs::Get().ApplyGlobal();
	BeginTime = GetWorld()->GetTimeSeconds();

	HudWidget = SNew(SBRHud);
	AddWidget(HudWidget.ToSharedRef(), HudZ);
}

void ABRHUD::EndPlay(const EEndPlayReason::Type EndPlayReason)
{
	if (ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr)
	{
		GS->OnPartyChanged.Remove(PartyHandle);
	}
	RemoveWidget(ScreenWidget);
	TSharedPtr<SWidget> Hud = HudWidget;
	RemoveWidget(Hud);
	HudWidget.Reset();
	if (MenuCamera.IsValid())
	{
		MenuCamera->Destroy();
	}
	Super::EndPlay(EndPlayReason);
}

bool ABRHUD::IsFrontEnd() const
{
	const ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr;
	return GS && GS->IsFrontEnd();
}

void ABRHUD::Tick(float DeltaSeconds)
{
	Super::Tick(DeltaSeconds);
	if (!HudWidget)
	{
		return;
	}
	ABRGameState* GS = GetWorld()->GetGameState<ABRGameState>();
	if (!GS)
	{
		return; // clients: the game state replicates a moment after the HUD exists
	}
	if (!PartyHandle.IsValid())
	{
		PartyHandle = GS->OnPartyChanged.AddUObject(this, &ABRHUD::HandlePartyChanged);
	}

	if (GS->IsFrontEnd())
	{
		if (!bFrontEndSetUp && GS->HasWorldSeed())
		{
			bFrontEndSetUp = true;
			FActorSpawnParameters Params;
			Params.SpawnCollisionHandlingOverride = ESpawnActorCollisionHandlingMethod::AlwaysSpawn;
			MenuCamera = GetWorld()->SpawnActor<ABRMenuCamera>(ABRMenuCamera::StaticClass(), FTransform::Identity, Params);
			if (APlayerController* PC = GetOwningPlayerController(); PC && MenuCamera.IsValid())
			{
				PC->SetViewTarget(MenuCamera.Get());
			}
			ShowMainMenu();
		}
		return;
	}
	TryShowLocationCard();
}

// ------------------------------------------------------------------------------------------- screens

void ABRHUD::AddWidget(const TSharedRef<SWidget>& Widget, int32 ZOrder)
{
	APlayerController* PC = GetOwningPlayerController();
	UGameViewportClient* VC = GetWorld() ? GetWorld()->GetGameViewport() : nullptr;
	if (PC && VC && PC->GetLocalPlayer())
	{
		VC->AddViewportWidgetForPlayer(PC->GetLocalPlayer(), Widget, ZOrder);
	}
}

void ABRHUD::RemoveWidget(TSharedPtr<SWidget>& Widget)
{
	APlayerController* PC = GetOwningPlayerController();
	UGameViewportClient* VC = GetWorld() ? GetWorld()->GetGameViewport() : nullptr;
	if (Widget.IsValid() && PC && VC && PC->GetLocalPlayer())
	{
		VC->RemoveViewportWidgetForPlayer(PC->GetLocalPlayer(), Widget.ToSharedRef());
	}
	Widget.Reset();
}

void ABRHUD::OpenScreen(const TSharedRef<SWidget>& Screen, const TSharedRef<SWidget>& Focus)
{
	CloseScreen();
	ScreenWidget = Screen;
	AddWidget(Screen, ScreenZ);
	if (APlayerController* PC = GetOwningPlayerController())
	{
		FInputModeUIOnly Mode;
		Mode.SetWidgetToFocus(Focus);
		Mode.SetLockMouseToViewportBehavior(EMouseLockMode::DoNotLock);
		PC->SetInputMode(Mode);
		PC->SetShowMouseCursor(true);
	}
	FSlateApplication::Get().SetKeyboardFocus(Focus, EFocusCause::SetDirectly);
}

void ABRHUD::CloseScreen()
{
	RemoveWidget(ScreenWidget);
}

void ABRHUD::ApplyGameInput()
{
	if (APlayerController* PC = GetOwningPlayerController())
	{
		PC->SetInputMode(FInputModeGameOnly());
		PC->SetShowMouseCursor(false);
	}
	FSlateApplication::Get().SetAllUserFocusToGameViewport();
}

void ABRHUD::ShowMainMenu()
{
	TSharedRef<SBRMainMenu> Menu = SNew(SBRMainMenu)
		.LiveText_UObject(this, &ABRHUD::LiveText)
		.PartySize_UObject(this, &ABRHUD::PartySize)
		.OnNewExpedition_UObject(this, &ABRHUD::ShowExpeditionSetup)
		.OnJoin_UObject(this, &ABRHUD::ShowJoin)
		.OnSettings_UObject(this, &ABRHUD::ShowSettings)
		.OnQuit_UObject(this, &ABRHUD::QuitGame);
	OpenScreen(Menu, Menu->GetInitialFocus());
}

void ABRHUD::ShowExpeditionSetup()
{
	UBRLoreSubsystem* Lore = GetGameInstance() ? GetGameInstance()->GetSubsystem<UBRLoreSubsystem>() : nullptr;
	const APlayerController* PC = GetOwningPlayerController();
	const FString Name = PC && PC->PlayerState ? PC->PlayerState->GetPlayerName() : FString();

	TSharedRef<SBRExpeditionSetup> Setup = SNew(SBRExpeditionSetup)
		.Canons(Lore ? Lore->GetCanonSummaries() : TArray<FBRCanonSummary>())
		.Lore(Lore)
		.PlayerName(Name)
		.LocalAddress(LocalAddress())
		.OnBegin_UObject(this, &ABRHUD::BeginExpedition)
		.OnBack_UObject(this, &ABRHUD::ShowMainMenu);
	OpenScreen(Setup, Setup->GetInitialFocus());
}

void ABRHUD::ShowJoin()
{
	FString Last;
	if (GConfig)
	{
		GConfig->GetString(PrefsSection, TEXT("LastJoinAddress"), Last, GGameUserSettingsIni);
	}
	TSharedRef<SBRJoinScreen> Join = SNew(SBRJoinScreen)
		.LastAddress(Last)
		.OnJoin_UObject(this, &ABRHUD::JoinAddress)
		.OnBack_UObject(this, &ABRHUD::ShowMainMenu);
	OpenScreen(Join, Join->GetInitialFocus());
}

void ABRHUD::ShowSettings()
{
	TSharedRef<SBRPauseMenu> Settings = SNew(SBRPauseMenu)
		.bFrontEnd(true)
		.OnLeave_UObject(this, &ABRHUD::ShowMainMenu)
		.OnQuit_UObject(this, &ABRHUD::QuitGame);
	OpenScreen(Settings, Settings->GetInitialFocus());
}

void ABRHUD::TogglePause()
{
	if (IsFrontEnd() || !HudWidget)
	{
		return;
	}
	if (bPauseOpen)
	{
		bPauseOpen = false;
		CloseScreen();
		ApplyGameInput();
		return;
	}
	bPauseOpen = true;
	TSharedRef<SBRPauseMenu> Pause = SNew(SBRPauseMenu)
		.bFrontEnd(false)
		.LevelText_UObject(this, &ABRHUD::LevelText)
		.CanonText_UObject(this, &ABRHUD::CanonText)
		.SeedText_UObject(this, &ABRHUD::SeedText)
		.TimeText_UObject(this, &ABRHUD::TimeText)
		.OnResume_UObject(this, &ABRHUD::TogglePause)
		.OnLeave_UObject(this, &ABRHUD::LeaveExpedition)
		.OnQuit_UObject(this, &ABRHUD::QuitGame);
	OpenScreen(Pause, Pause->GetInitialFocus());
}

// ------------------------------------------------------------------------------------------- actions

void ABRHUD::BeginExpedition(const FBRExpeditionConfig& Config)
{
	const FString Map = UGameplayStatics::GetCurrentLevelName(this, true);
	FString Options = FString::Printf(TEXT("Seed=%lld?Canon=%s?MinTier=%d"), Config.Seed, *Config.CanonId, static_cast<int32>(Config.MinTier));
	if (Config.bListen)
	{
		Options = TEXT("listen?") + Options;
	}
	UE_LOG(LogBackrooms, Log, TEXT("Begin expedition: %s?%s (entry level '%s')"), *Map, *Options, *Config.EntryLevelId);
	UGameplayStatics::OpenLevel(this, FName(*Map), true, Options);
}

void ABRHUD::JoinAddress(const FString& Address)
{
	if (GConfig)
	{
		GConfig->SetString(PrefsSection, TEXT("LastJoinAddress"), *Address, GGameUserSettingsIni);
		GConfig->Flush(false, GGameUserSettingsIni);
	}
	if (APlayerController* PC = GetOwningPlayerController())
	{
		UE_LOG(LogBackrooms, Log, TEXT("Joining %s"), *Address);
		PC->ClientTravel(Address, TRAVEL_Absolute);
	}
}

void ABRHUD::LeaveExpedition()
{
	const FString Map = UGameplayStatics::GetCurrentLevelName(this, true);
	UGameplayStatics::OpenLevel(this, FName(*Map), true, TEXT("Menu=1"));
}

void ABRHUD::QuitGame()
{
	UKismetSystemLibrary::QuitGame(this, GetOwningPlayerController(), EQuitPreference::Quit, false);
}

void ABRHUD::Notice(const FText& Kicker, const FText& Text)
{
	if (HudWidget)
	{
		HudWidget->PushNotice(Kicker, Text);
	}
}

void ABRHUD::SetPrompt(const FText& Key, const FText& Action)
{
	if (!HudWidget)
	{
		return;
	}
	if (Action.IsEmpty())
	{
		HudWidget->ClearPrompt();
	}
	else
	{
		HudWidget->SetPrompt(Key, Action);
	}
}

void ABRHUD::HandlePartyChanged(APlayerState* Player, bool bJoined)
{
	// The initial roster replicates in right after joining: no notices for that, nor for ourselves.
	const APlayerController* PC = GetOwningPlayerController();
	if (IsFrontEnd() || !Player || (PC && PC->PlayerState == Player) || GetWorld()->GetTimeSeconds() - BeginTime < 3.0)
	{
		return;
	}
	const FString Name = Player->GetPlayerName();
	const FText Who = Name.IsEmpty() ? LOCTEXT("Someone", "Someone") : FText::FromString(Name);
	Notice(LOCTEXT("PartyKicker", "Party"), FText::Format(bJoined ? LOCTEXT("Joined", "{0} joined") : LOCTEXT("Left", "{0} left"), Who));
}

void ABRHUD::TryShowLocationCard()
{
	if (bLocationShown || !HudWidget)
	{
		return;
	}
	const ABRGameState* GS = GetWorld()->GetGameState<ABRGameState>();
	const APlayerController* PC = GetOwningPlayerController();
	if (!GS || !GS->HasWorldSeed() || GS->GetCurrentLevelId().IsEmpty() || !PC || !PC->GetPawn())
	{
		return; // wait until we actually stand in the place
	}
	bLocationShown = true;

	FText Title = FText::FromString(GS->GetCurrentLevelId());
	FText Subtitle = BRUI::CanonName(GS->GetCanonId());
	if (const UBRLoreSubsystem* Lore = GetGameInstance() ? GetGameInstance()->GetSubsystem<UBRLoreSubsystem>() : nullptr)
	{
		FBRLevelInfo Info;
		if (Lore->GetRecordInfo(GS->GetCanonId(), GS->GetCurrentLevelId(), Info))
		{
			if (!Info.Title.IsEmpty())
			{
				Title = FText::FromString(Info.Title);
			}
			// Say how well documented this place is: the lore tier is part of the experience.
			Subtitle = FText::Format(LOCTEXT("LocSubtitle", "{0} \u00B7 {1} record"), BRUI::CanonName(GS->GetCanonId()), BRUI::TierName(Info.Verification));
		}
	}
	HudWidget->ShowLocation(LOCTEXT("Entering", "Entering"), Title, Subtitle);
}

// ------------------------------------------------------------------------------------------- texts

FText ABRHUD::SeedText() const
{
	const ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr;
	if (!GS || !GS->HasWorldSeed())
	{
		return FText::FromString(TEXT("\u2014"));
	}
	const uint64 Seed = static_cast<uint64>(GS->GetWorldSeed());
	return FText::FromString(Seed <= 0xFFFFFFFFull ? FString::Printf(TEXT("0x%08llX"), static_cast<unsigned long long>(Seed))
		: FString::Printf(TEXT("0x%016llX"), static_cast<unsigned long long>(Seed)));
}

FText ABRHUD::LiveText() const
{
	FString Chunk = TEXT("\u2014");
	const APlayerController* PC = GetOwningPlayerController();
	if (const ABRLevel0WorldManager* M = PC && PC->PlayerCameraManager ? ABRLevel0WorldManager::FindOrSpawn(GetWorld()) : nullptr)
	{
		const FIntPoint C = M->WorldToChunk(PC->PlayerCameraManager->GetCameraLocation());
		Chunk = FString::Printf(TEXT("%d \u00B7 %d"), C.X, C.Y);
	}
	return FText::Format(LOCTEXT("Live", "Live world    Seed {0}    Chunk {1}"), SeedText(), FText::FromString(Chunk));
}

FText ABRHUD::LevelText() const
{
	const ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr;
	if (!GS)
	{
		return FText::GetEmpty();
	}
	if (const UBRLoreSubsystem* Lore = GetGameInstance() ? GetGameInstance()->GetSubsystem<UBRLoreSubsystem>() : nullptr)
	{
		FBRLevelInfo Info;
		if (Lore->GetRecordInfo(GS->GetCanonId(), GS->GetCurrentLevelId(), Info) && !Info.Title.IsEmpty())
		{
			return FText::FromString(Info.Title);
		}
	}
	return FText::FromString(GS->GetCurrentLevelId());
}

FText ABRHUD::CanonText() const
{
	const ABRGameState* GS = GetWorld() ? GetWorld()->GetGameState<ABRGameState>() : nullptr;
	return GS ? BRUI::CanonName(GS->GetCanonId()) : FText::GetEmpty();
}

FText ABRHUD::TimeText() const
{
	const AGameStateBase* GS = GetWorld() ? GetWorld()->GetGameState() : nullptr;
	const int32 Total = GS ? FMath::FloorToInt32(FMath::Max(0.0, GS->GetServerWorldTimeSeconds())) : 0;
	return FText::FromString(FString::Printf(TEXT("%02d:%02d:%02d"), Total / 3600, (Total / 60) % 60, Total % 60));
}

int32 ABRHUD::PartySize() const
{
	const AGameStateBase* GS = GetWorld() ? GetWorld()->GetGameState() : nullptr;
	return GS ? FMath::Max(1, GS->PlayerArray.Num()) : 1;
}

FString ABRHUD::LocalAddress() const
{
	ISocketSubsystem* Sockets = ISocketSubsystem::Get(PLATFORM_SOCKETSUBSYSTEM);
	if (!Sockets)
	{
		return FString();
	}
	bool bCanBindAll = false;
	const TSharedRef<FInternetAddr> Addr = Sockets->GetLocalHostAddr(*GLog, bCanBindAll);
	return Addr->IsValid() ? Addr->ToString(false) + TEXT(":7777") : FString();
}

#undef LOCTEXT_NAMESPACE
