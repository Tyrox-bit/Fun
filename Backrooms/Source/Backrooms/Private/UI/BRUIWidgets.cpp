#include "UI/BRUIWidgets.h"

#include "UI/BRUIStyle.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SSpacer.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

#define LOCTEXT_NAMESPACE "BRUI"

TSharedRef<SWidget> BRUI::Mono(const TAttribute<FText>& Text, const TAttribute<FSlateColor>& Color, float SizePx, bool bShadow)
{
	return SNew(STextBlock)
		.Text(Text)
		.Font(FBRUIStyle::Font(EBRFont::Mono, SizePx, 0.14f))
		.ColorAndOpacity(Color)
		.TransformPolicy(ETextTransformPolicy::ToUpper)
		.ShadowOffset(bShadow ? FBRUIStyle::TextShadowOffset() : FVector2D::ZeroVector)
		.ShadowColorAndOpacity(bShadow ? FBRUIStyle::TextShadowColor() : FLinearColor::Transparent);
}

TSharedRef<SWidget> BRUI::KeyHint(const FText& Key, const FText& Label)
{
	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 10.f, 0.f)
		[
			SNew(SBox).MinDesiredWidth(26.f).HeightOverride(24.f)
			[
				SNew(SBorder)
				.BorderImage(FBRUIStyle::KeyCap())
				.Padding(FMargin(7.f, 0.f))
				.HAlign(HAlign_Center)
				.VAlign(VAlign_Center)
				[
					SNew(STextBlock)
					.Text(Key)
					.Font(FBRUIStyle::Font(EBRFont::Mono, 12.f, 0.06f))
					.ColorAndOpacity(FBRUIStyle::Paper2())
					.TransformPolicy(ETextTransformPolicy::ToUpper)
				]
			]
		]
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
		[
			Mono(Label, FBRUIStyle::Paper3())
		];
}

TSharedRef<SWidget> BRUI::KeyHints(std::initializer_list<FBRKeyHint> Hints)
{
	TSharedRef<SHorizontalBox> Box = SNew(SHorizontalBox);
	bool bFirst = true;
	for (const FBRKeyHint& Hint : Hints)
	{
		Box->AddSlot().AutoWidth().VAlign(VAlign_Center).Padding(bFirst ? 0.f : 34.f, 0.f, 0.f, 0.f)
		[
			KeyHint(Hint.Key, Hint.Label)
		];
		bFirst = false;
	}
	return Box;
}

TSharedRef<SWidget> BRUI::HRule(const FLinearColor& Color)
{
	return SNew(SBox).HeightOverride(1.f)
		[
			SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(Color)
		];
}

FText BRUI::TierName(EBRVerification Tier)
{
	switch (Tier)
	{
	case EBRVerification::Primary:   return LOCTEXT("TierPrimary", "Primary");
	case EBRVerification::Secondary: return LOCTEXT("TierSecondary", "Secondary");
	default:                         return LOCTEXT("TierUnverified", "Unverified");
	}
}

FText BRUI::CanonName(const FString& CanonId)
{
	if (CanonId == TEXT("original-2019"))     return LOCTEXT("CanonOriginal", "Original 2019");
	if (CanonId == TEXT("wikidot"))           return LOCTEXT("CanonWikidot", "Wikidot");
	if (CanonId == TEXT("fandom-historical")) return LOCTEXT("CanonFandom", "Fandom archive");
	if (CanonId == TEXT("kane-pixels"))       return LOCTEXT("CanonKane", "Kane Pixels");
	return FText::FromString(CanonId);
}

FLinearColor BRUI::TierColor(EBRVerification Tier)
{
	switch (Tier)
	{
	case EBRVerification::Primary:   return FBRUIStyle::Ok();
	case EBRVerification::Secondary: return FBRUIStyle::Accent();
	default:                         return FBRUIStyle::Paper3();
	}
}

TSharedRef<SWidget> BRUI::TierBadge(const TAttribute<EBRVerification>& Tier, const FText& Prefix)
{
	auto Color = [Tier]() -> FSlateColor { return TierColor(Tier.Get()); };
	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 8.f, 0.f)
		[
			SNew(SBox).WidthOverride(7.f).HeightOverride(7.f)
			[
				SNew(SOverlay)
				+ SOverlay::Slot()
				[
					SNew(SBorder).BorderImage(FBRUIStyle::Outline()).BorderBackgroundColor_Lambda(Color)
				]
				// Fill: full for primary, left half for secondary, none for unverified.
				+ SOverlay::Slot().HAlign(HAlign_Left)
				[
					SNew(SBox)
					.WidthOverride_Lambda([Tier]() { return FOptionalSize(Tier.Get() == EBRVerification::Primary ? 7.f : (Tier.Get() == EBRVerification::Secondary ? 3.5f : 0.f)); })
					[
						SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity_Lambda(Color)
					]
				]
			]
		]
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
		[
			SNew(STextBlock)
			.Text_Lambda([Tier, Prefix]() { return Prefix.IsEmpty() ? TierName(Tier.Get()) : FText::Format(LOCTEXT("TierWithPrefix", "{0} {1}"), Prefix, TierName(Tier.Get())); })
			.Font(FBRUIStyle::Font(EBRFont::Mono, 11.f, 0.14f))
			.ColorAndOpacity_Lambda(Color)
			.TransformPolicy(ETextTransformPolicy::ToUpper)
		];
}

// --------------------------------------------------------------------------------------------- SBRButton

void SBRButton::Construct(const FArguments& InArgs)
{
	Style = InArgs._Style;
	Enabled = InArgs._CanClick;
	OnClicked = InArgs._OnClicked;
	const bool bPrimary = Style == EBRButtonStyle::Primary;

	TSharedRef<SHorizontalBox> Content = SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
		[
			SNew(STextBlock)
			.Text(InArgs._Text)
			.Font(FBRUIStyle::Font(bPrimary ? EBRFont::CondSemiBold : EBRFont::CondMedium, bPrimary ? 19.f : 17.f, bPrimary ? 0.22f : 0.2f))
			.ColorAndOpacity(this, &SBRButton::TextColor)
			.TransformPolicy(ETextTransformPolicy::ToUpper)
		];
	if (!InArgs._KeyText.IsEmpty())
	{
		Content->AddSlot().AutoWidth().VAlign(VAlign_Center).Padding(18.f, 0.f, 0.f, 0.f)
		[
			SNew(STextBlock)
			.Text(InArgs._KeyText)
			.Font(FBRUIStyle::Font(EBRFont::Mono, 12.f, 0.08f))
			.ColorAndOpacity_Lambda([this]() -> FSlateColor { return TextColor().GetSpecifiedColor().CopyWithNewOpacity(0.55f); })
			.TransformPolicy(ETextTransformPolicy::ToUpper)
		];
	}

	ChildSlot
	[
		SNew(SBox).HeightOverride(60.f)
		[
			SNew(SOverlay)
			+ SOverlay::Slot()
			[
				SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(this, &SBRButton::Fill)
			]
			+ SOverlay::Slot()
			[
				SNew(SBorder)
				.BorderImage(bPrimary ? FBRUIStyle::None() : FBRUIStyle::Outline())
				.Padding(FMargin(bPrimary ? 34.f : 30.f, 0.f))
				.VAlign(VAlign_Center)
				[
					Content
				]
			]
		]
	];
}

FSlateColor SBRButton::Fill() const
{
	const bool bOn = Enabled.Get(true);
	if (Style == EBRButtonStyle::Primary)
	{
		if (!bOn)
		{
			return FBRUIStyle::Paper(0.10f);
		}
		return IsHovered() ? FLinearColor(FColor(0xee, 0xd8, 0x90)) : FBRUIStyle::Accent();
	}
	return IsHovered() && bOn ? FBRUIStyle::Paper(0.06f) : FLinearColor::Transparent;
}

FSlateColor SBRButton::TextColor() const
{
	if (!Enabled.Get(true))
	{
		return FBRUIStyle::Paper4();
	}
	if (Style == EBRButtonStyle::Primary)
	{
		return FLinearColor(FColor(0x14, 0x13, 0x0f));
	}
	return IsHovered() ? FBRUIStyle::Paper() : FBRUIStyle::Paper2();
}

FReply SBRButton::OnMouseButtonDown(const FGeometry& MyGeometry, const FPointerEvent& MouseEvent)
{
	if (MouseEvent.GetEffectingButton() == EKeys::LeftMouseButton && Enabled.Get(true))
	{
		OnClicked.ExecuteIfBound();
		return FReply::Handled();
	}
	return FReply::Unhandled();
}

FCursorReply SBRButton::OnCursorQuery(const FGeometry& MyGeometry, const FPointerEvent& CursorEvent) const
{
	return Enabled.Get(true) ? FCursorReply::Cursor(EMouseCursor::Hand) : FCursorReply::Unhandled();
}

#undef LOCTEXT_NAMESPACE
