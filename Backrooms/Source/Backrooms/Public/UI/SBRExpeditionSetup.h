#pragma once

#include "CoreMinimal.h"
#include "Lore/BRLoreSubsystem.h"
#include "Widgets/SCompoundWidget.h"

class SBRFormList;

/** What "Begin expedition" starts. Turned into travel URL options by ABRHUD. */
struct FBRExpeditionConfig
{
	bool bListen = true;
	FString CanonId;
	EBRVerification MinTier = EBRVerification::Secondary;
	FString EntryLevelId;
	int64 Seed = 0;
};

DECLARE_DELEGATE_OneParam(FOnBRBeginExpedition, const FBRExpeditionConfig&);

/**
 * "New expedition": mode, canon ruleset (with cards built from the lore database), evidence filter
 * and world seed. Refuses to start when no implemented level of the canon meets the evidence filter,
 * and says why, instead of silently starting something that is not lore-valid.
 */
class BACKROOMS_API SBRExpeditionSetup : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRExpeditionSetup) {}
		SLATE_ARGUMENT(TArray<FBRCanonSummary>, Canons)
		SLATE_ARGUMENT(TWeakObjectPtr<UBRLoreSubsystem>, Lore)
		SLATE_ARGUMENT(FString, PlayerName)
		SLATE_ARGUMENT(FString, LocalAddress)
		SLATE_EVENT(FOnBRBeginExpedition, OnBegin)
		SLATE_EVENT(FSimpleDelegate, OnBack)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	TSharedRef<SWidget> GetInitialFocus() const;

	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;

private:
	FBRExpeditionConfig MakeConfig() const;
	bool CanBegin() const;
	void Begin();
	void NewRandomSeed();
	TSharedRef<SWidget> MakeCanonCards();
	TSharedRef<SWidget> MakeSeedEntry();
	TSharedRef<SWidget> MakeParty();
	FText SeedText() const;

	TArray<FBRCanonSummary> Canons;
	TWeakObjectPtr<UBRLoreSubsystem> Lore;
	FString PlayerName;
	FString LocalAddress;
	TSharedPtr<SBRFormList> Form;

	int32 Mode = 0;      // 0 co-op host, 1 solo
	int32 Canon = 0;     // index into Canons
	int32 Evidence = 1;  // 0 primary only, 1 primary + secondary, 2 everything
	int64 Seed = 0;

	FOnBRBeginExpedition OnBegin;
	FSimpleDelegate OnBack;
};
