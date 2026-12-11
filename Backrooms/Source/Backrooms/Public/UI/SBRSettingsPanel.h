#pragma once

#include "CoreMinimal.h"
#include "UI/BRSettingsModel.h"
#include "Widgets/SCompoundWidget.h"

class SBRFormList;

/**
 * Tabs + option list + explanation column. Every change applies and saves immediately.
 * Keys: up/down/left/right in the list, Q/E or shoulder buttons switch tabs, R resets the tab, Esc leaves.
 */
class BACKROOMS_API SBRSettingsPanel : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRSettingsPanel) {}
		SLATE_EVENT(FSimpleDelegate, OnBack)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	/** The widget that should receive keyboard focus. */
	TSharedRef<SWidget> GetFocusTarget() const;
	void SetActive(bool bActive);

	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;

private:
	void SelectTab(int32 Index);
	TSharedRef<SWidget> MakeTabs();
	TSharedRef<SWidget> MakeDescription();
	TSharedRef<SWidget> MakePips(TFunction<int32()> Cost);

	TSharedPtr<SBRFormList> List;
	int32 Tab = 0;
	int32 Row = 0;
	bool bActive = true;
	FSimpleDelegate OnBack;
};
