#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

class SVerticalBox;

/**
 * In-game HUD. Almost nothing is permanent: a location card when you enter a place (fades after a
 * few seconds), an optional centre dot, an interaction prompt when there is something to do, and
 * short notices bottom right. Text over the 3D view sits on soft radial plates so it stays legible
 * on bright yellow walls. Scales with the "Interface scale" preference.
 */
class BACKROOMS_API SBRHud : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRHud) {}
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	void ShowLocation(const FText& Kicker, const FText& Title, const FText& Subtitle);
	void PushNotice(const FText& Kicker, const FText& Text);
	void SetPrompt(const FText& Key, const FText& Action);
	void ClearPrompt();

	virtual void Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime) override;

private:
	struct FNotice
	{
		FText Kicker;
		FText Text;
		double Start = 0.0;
	};

	static double Now();
	float LocationAlpha() const;
	float NoticeAlpha(double Start) const;
	void RebuildNotices();

	FText LocKicker, LocTitle, LocSubtitle;
	double LocStart = -1000.0;
	FText PromptKey, PromptAction;
	bool bPrompt = false;
	TArray<FNotice> Notices;
	TSharedPtr<SVerticalBox> NoticeBox;
};
