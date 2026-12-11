#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class SBRMenuList;
class SBRSettingsPanel;

/**
 * In-game pause (the session keeps running: this is co-op, nothing actually pauses) and, with
 * bFrontEnd, the settings screen of the main menu. Layout: navigation + session facts on the left,
 * settings panel on the right while "Settings" is selected.
 */
class BACKROOMS_API SBRPauseMenu : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRPauseMenu)
		: _bFrontEnd(false)
	{}
		SLATE_ARGUMENT(bool, bFrontEnd)
		SLATE_ATTRIBUTE(FText, LevelText)
		SLATE_ATTRIBUTE(FText, CanonText)
		SLATE_ATTRIBUTE(FText, SeedText)
		SLATE_ATTRIBUTE(FText, TimeText)
		SLATE_EVENT(FSimpleDelegate, OnResume)
		SLATE_EVENT(FSimpleDelegate, OnLeave)
		SLATE_EVENT(FSimpleDelegate, OnQuit)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	/** Where keyboard focus goes when the screen opens. */
	TSharedRef<SWidget> GetInitialFocus() const;

	/** The keys that open the pause menu (P, gamepad Menu) also close it; children leave them unhandled. */
	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;

private:
	void FocusNav();
	void FocusSettings();
	void HandleActivated(int32 Index);
	TSharedRef<SWidget> MakeStatus(const FArguments& InArgs);

	TSharedPtr<SBRMenuList> Nav;
	TSharedPtr<SBRSettingsPanel> Settings;
	bool bFrontEnd = false;
	FSimpleDelegate OnResume;
	FSimpleDelegate OnLeave;
	FSimpleDelegate OnQuit;
};
