#pragma once

#include "CoreMinimal.h"
#include "Lore/BRRulesetDefinition.h"
#include "Widgets/SCompoundWidget.h"

#include <initializer_list>

/** One "[Key] Label" footer hint. */
struct FBRKeyHint
{
	FText Key;
	FText Label;
};

/** Small building blocks shared by all screens. Visual reference: docs/design/mockups/ui_mockups.html. */
namespace BRUI
{
	/** Mono uppercase label (".mono" in the mockup). */
	BACKROOMS_API TSharedRef<SWidget> Mono(const TAttribute<FText>& Text, const TAttribute<FSlateColor>& Color, float SizePx = 13.f, bool bShadow = false);

	/** "[Key] Label" hint as used in footers. */
	BACKROOMS_API TSharedRef<SWidget> KeyHint(const FText& Key, const FText& Label);

	/** Row of key hints with 34 px gaps. */
	BACKROOMS_API TSharedRef<SWidget> KeyHints(std::initializer_list<FBRKeyHint> Hints);

	/** 1 px horizontal rule. */
	BACKROOMS_API TSharedRef<SWidget> HRule(const FLinearColor& Color);

	/** Verification tier badge: filled square (primary), half (secondary), outline (unverified). */
	BACKROOMS_API TSharedRef<SWidget> TierBadge(const TAttribute<EBRVerification>& Tier, const FText& Prefix = FText::GetEmpty());

	BACKROOMS_API FText TierName(EBRVerification Tier);

	/** Short display name of a canon id ("original-2019" -> "Original 2019"); falls back to the id. */
	BACKROOMS_API FText CanonName(const FString& CanonId);
	BACKROOMS_API FLinearColor TierColor(EBRVerification Tier);
}

enum class EBRButtonStyle : uint8
{
	Primary, // accent fill, dark text: one per screen at most
	Ghost    // hairline outline
};

/** Flat button. Hover brightens; disabled buttons ignore input and dim. */
class BACKROOMS_API SBRButton : public SCompoundWidget
{
public:
	SLATE_BEGIN_ARGS(SBRButton)
		: _Style(EBRButtonStyle::Ghost)
		, _CanClick(true)
	{}
		SLATE_ARGUMENT(FText, Text)
		SLATE_ARGUMENT(FText, KeyText)
		SLATE_ARGUMENT(EBRButtonStyle, Style)
		SLATE_ATTRIBUTE(bool, CanClick)
		SLATE_EVENT(FSimpleDelegate, OnClicked)
	SLATE_END_ARGS()

	void Construct(const FArguments& InArgs);

	virtual FReply OnMouseButtonDown(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent) override;
	virtual FCursorReply OnCursorQuery(const FGeometry& MyGeometry, const FPointerEvent& CursorEvent) const override;

private:
	FSlateColor Fill() const;
	FSlateColor TextColor() const;

	EBRButtonStyle Style = EBRButtonStyle::Ghost;
	TAttribute<bool> Enabled;
	FSimpleDelegate OnClicked;
};
