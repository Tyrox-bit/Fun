#pragma once

#include "CoreMinimal.h"
#include "UI/BRFormRow.h"
#include "Widgets/SCompoundWidget.h"

class SVerticalBox;

DECLARE_DELEGATE_OneParam(FOnBRFormIndex, int32);

enum class EBRFormStyle : uint8
{
	/** Settings: sans label left, centred value with arrows in a fixed column, group headings. */
	Settings,
	/** Expedition setup: mono label column, value + arrows + inline hint, taller rows. */
	Setup
};

/**
 * List of option rows. Up/down selects, left/right (or clicking the arrows) changes the value.
 * Values are read through FBRFormRow::Get every frame, so external changes show up immediately.
 */
class BACKROOMS_API SBRFormList : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRFormList)
		: _Style(EBRFormStyle::Settings)
		, _AcceptToggles(true)
	{}
		SLATE_ARGUMENT(TArray<FBRFormRow>, Rows)
		SLATE_ARGUMENT(EBRFormStyle, Style)
		/** Enter/A flips two-option rows. Off where Enter means "confirm the whole screen". */
		SLATE_ARGUMENT(bool, AcceptToggles)
		SLATE_EVENT(FOnBRFormIndex, OnSelectionChanged)
		SLATE_EVENT(FSimpleDelegate, OnBack)
		/** Up from the first row (e.g. to move focus to tabs). */
		SLATE_EVENT(FSimpleDelegate, OnLeaveTop)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	void SetRows(TArray<FBRFormRow> InRows);
	int32 GetSelected() const { return Selected; }
	const FBRFormRow* GetSelectedRow() const { return Rows.IsValidIndex(Selected) ? &Rows[Selected] : nullptr; }
	void SetSelected(int32 Index);
	void SetShowSelection(bool bShow) { bShowSelection = bShow; }

	virtual bool SupportsKeyboardFocus() const override { return true; }
	virtual FReply OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent) override;
	virtual FNavigationReply OnNavigation(const FGeometry& MyGeometry, const FNavigationEvent& InNavigationEvent) override;
	virtual void Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime) override;

private:
	void Rebuild();
	TSharedRef<SWidget> MakeRow(int32 Index);
	TSharedRef<SWidget> MakeValue(int32 Index);
	void Change(int32 Index, int32 Delta);
	FReply HandleRowClicked(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index);
	void HandleRowHovered(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index);
	float SelectionAlpha(int32 Index) const;

	TArray<FBRFormRow> Rows;
	TArray<float> Highlight;
	TSharedPtr<SVerticalBox> Box;
	EBRFormStyle Style = EBRFormStyle::Settings;
	int32 Selected = 0;
	bool bShowSelection = true;
	bool bAcceptToggles = true;
	FOnBRFormIndex OnSelectionChanged;
	FSimpleDelegate OnBack;
	FSimpleDelegate OnLeaveTop;
};
