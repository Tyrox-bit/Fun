#pragma once

#include "CoreMinimal.h"
#include "Widgets/SCompoundWidget.h"

struct FBRMenuItem
{
	FText Label;
	TAttribute<FText> Meta;
	bool bGapBefore = false;
	bool bDanger = false;
	TAttribute<bool> Enabled = true;
};

DECLARE_DELEGATE_OneParam(FOnBRMenuIndex, int32);

/**
 * Vertical text menu: "01  Continue expedition        META". The selected row gets the accent bar,
 * full-opacity text and the accent index; changes are eased over ~120 ms. Works with mouse (hover
 * selects, click activates), keyboard (arrows/WASD, Enter, Esc) and gamepad (d-pad/stick, A, B).
 * The widget's left edge is the accent bar: place it 32 px left of the text margin.
 */
class BACKROOMS_API SBRMenuList : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRMenuList)
		: _ShowIndex(true)
		, _FontSizePx(32.f)
		, _RowHeight(62.f)
		, _InitialSelection(0)
	{}
		SLATE_ARGUMENT(TArray<FBRMenuItem>, Items)
		SLATE_ARGUMENT(bool, ShowIndex)
		SLATE_ARGUMENT(float, FontSizePx)
		SLATE_ARGUMENT(float, RowHeight)
		SLATE_ARGUMENT(int32, InitialSelection)
		SLATE_EVENT(FOnBRMenuIndex, OnActivated)
		SLATE_EVENT(FOnBRMenuIndex, OnSelectionChanged)
		SLATE_EVENT(FSimpleDelegate, OnBack)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	int32 GetSelected() const { return Selected; }
	void SetSelected(int32 Index);

	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;
	virtual FNavigationReply OnNavigation(const FGeometry& MyGeometry, const FNavigationEvent& InNavigationEvent) override;
	virtual void Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime) override;

private:
	bool IsItemEnabled(int32 Index) const;
	void Move(int32 Delta);
	void Activate(int32 Index);
	FReply HandleRowClicked(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index);
	void HandleRowHovered(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index);

	FSlateColor LabelColor(int32 Index) const;
	FSlateColor IndexColor(int32 Index) const;
	FSlateColor BarColor(int32 Index) const;

	TArray<FBRMenuItem> Items;
	TArray<float> Highlight; // eased 0..1 per row
	int32 Selected = 0;
	float FontSizePx = 32.f;
	FOnBRMenuIndex OnActivated;
	FOnBRMenuIndex OnSelectionChanged;
	FSimpleDelegate OnBack;
};
