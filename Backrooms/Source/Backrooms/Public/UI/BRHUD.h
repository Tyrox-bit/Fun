#pragma once

#include "CoreMinimal.h"
#include "GameFramework/HUD.h"
#include "BRHUD.generated.h"

class ABRMenuCamera;
class APlayerState;
class SBRHud;
class SWidget;
struct FBRExpeditionConfig;

/**
 * Owns every Slate screen of a local player and the transitions between them:
 *   title screen:  main menu  <->  new expedition / join a party / settings
 *   in game:       HUD (always)  +  pause menu (Esc / Start)
 * Screens are code-defined Slate widgets (Source/Backrooms/.../UI), styled by FBRUIStyle.
 */
UCLASS()
class BACKROOMS_API ABRHUD : public AHUD
{
	GENERATED_BODY()

public:
	ABRHUD();

	virtual void BeginPlay() override;
	virtual void EndPlay(const EEndPlayReason::Type EndPlayReason) override;
	virtual void Tick(float DeltaSeconds) override;

	bool IsFrontEnd() const;

	/** In game: opens or closes the pause menu. */
	void TogglePause();
	bool IsPauseOpen() const { return bPauseOpen; }

	/** Bottom-right notice (party joins, archive entries, errors). */
	void Notice(const FText& Kicker, const FText& Text);

	/** Interaction prompt under the centre dot; empty action hides it. */
	void SetPrompt(const FText& Key, const FText& Action);

private:
	void ShowMainMenu();
	void ShowExpeditionSetup();
	void ShowJoin();
	void ShowSettings();
	void OpenScreen(const TSharedRef<SWidget>& Screen, const TSharedRef<SWidget>& Focus);
	void CloseScreen();
	void ApplyGameInput();

	void BeginExpedition(const FBRExpeditionConfig& Config);
	void JoinAddress(const FString& Address);
	void LeaveExpedition();
	void QuitGame();

	void HandlePartyChanged(APlayerState* Player, bool bJoined);
	void TryShowLocationCard();

	FText LiveText() const;
	FText LevelText() const;
	FText CanonText() const;
	FText SeedText() const;
	FText TimeText() const;
	int32 PartySize() const;
	FString LocalAddress() const;

	void AddWidget(const TSharedRef<SWidget>& Widget, int32 ZOrder);
	void RemoveWidget(TSharedPtr<SWidget>& Widget);

	TSharedPtr<SBRHud> HudWidget;
	TSharedPtr<SWidget> ScreenWidget;
	TWeakObjectPtr<ABRMenuCamera> MenuCamera;
	FDelegateHandle PartyHandle;
	double BeginTime = 0.0;
	bool bPauseOpen = false;
	bool bLocationShown = false;
	bool bFrontEndSetUp = false;
};
