#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class SBRMenuList;

/**
 * Title screen. Drawn over the live, seeded world (ABRMenuCamera pans slowly through it), with a
 * left-side shade so the text always sits on a dark, calm area. Fades in on open.
 */
class BACKROOMS_API SBRMainMenu : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRMainMenu) {}
		SLATE_ATTRIBUTE(FText, LiveText)
		SLATE_ATTRIBUTE(int32, PartySize)
		SLATE_EVENT(FSimpleDelegate, OnNewExpedition)
		SLATE_EVENT(FSimpleDelegate, OnJoin)
		SLATE_EVENT(FSimpleDelegate, OnSettings)
		SLATE_EVENT(FSimpleDelegate, OnQuit)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);
	TSharedRef<SWidget> GetInitialFocus() const;

private:
	float Opacity() const;
	TSharedPtr<SBRMenuList> Nav;
	double OpenTime = 0.0;
};
