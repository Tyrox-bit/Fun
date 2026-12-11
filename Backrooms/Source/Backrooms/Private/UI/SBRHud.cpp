#include "UI/SBRHud.h"

#include "Framework/Application/SlateApplication.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "UI/BRUserPrefs.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/Layout/SDPIScaler.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
	constexpr double LocFadeIn = 0.6, LocHold = 4.0, LocFadeOut = 1.2;
	constexpr double NoticeFadeIn = 0.25, NoticeHold = 4.5, NoticeFadeOut = 0.8;
	constexpr int32 MaxNotices = 3;

	float Smooth(float T)
	{
		T = FMath::Clamp(T, 0.f, 1.f);
		return T * T * (3.f - 2.f * T);
	}

	/** In, hold, out envelope. */
	float Envelope(double Age, double In, double Hold, double Out)
	{
		if (Age < 0.0) return 0.f;
		if (Age < In) return Smooth(static_cast<float>(Age / In));
		if (Age < In + Hold) return 1.f;
		return 1.f - Smooth(static_cast<float>((Age - In - Hold) / Out));
	}
}

double SBRHud::Now()
{
	return FSlateApplication::Get().GetCurrentTime();
}

void SBRHud::Construct(const FArguments& InArgs)
{
	auto Shadowed = [](const TAttribute<FText>& Text, EBRFont Face, float Size, float Tracking, const FLinearColor& Color, bool bUpper)
	{
		return SNew(STextBlock)
			.Text(Text)
			.Font(FBRUIStyle::Font(Face, Size, Tracking))
			.ColorAndOpacity(Color)
			.TransformPolicy(bUpper ? ETextTransformPolicy::ToUpper : ETextTransformPolicy::None)
			.ShadowOffset(FVector2D(0.0, 1.0))
			.ShadowColorAndOpacity(FLinearColor(0.f, 0.f, 0.f, 0.55f));
	};

	ChildSlot
	[
		SNew(SDPIScaler)
		.DPIScale_Lambda([]() { return FBRUIStyle::IsInitialized() ? FBRUserPrefs::Get().HudScale : 1.f; })
		[
			SNew(SOverlay)
			.Visibility(EVisibility::HitTestInvisible)

			// Legibility plate behind the location card.
			+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top)
			[
				SNew(SBox).WidthOverride(980.f).HeightOverride(420.f)
				.RenderOpacity(1.f)
				[
					SNew(SImage).Image(FBRUIStyle::Plate())
					.ColorAndOpacity_Lambda([this]() -> FSlateColor { return FLinearColor(1.f, 1.f, 1.f, 0.66f * LocationAlpha()); })
				]
			]
			// Location card
			+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Top).Padding(FBRUIStyle::MarginX, 112.f, 0.f, 0.f)
			[
				SNew(SBorder)
				.BorderImage(FBRUIStyle::None())
				.Padding(0.f)
				.ColorAndOpacity_Lambda([this]() { return FLinearColor(1.f, 1.f, 1.f, LocationAlpha()); })
				.RenderTransform_Lambda([this]() { return TOptional<FSlateRenderTransform>(FSlateRenderTransform(FVector2f(0.f, 8.f * (1.f - LocationAlpha())))); })
				[
					SNew(SVerticalBox)
					+ SVerticalBox::Slot().AutoHeight()
					[
						Shadowed(TAttribute<FText>::CreateLambda([this]() { return LocKicker; }), EBRFont::Mono, 13.f, 0.14f, FBRUIStyle::Accent(), true)
					]
					+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 10.f, 0.f, 10.f)
					[
						Shadowed(TAttribute<FText>::CreateLambda([this]() { return LocTitle; }), EBRFont::CondSemiBold, 54.f, 0.26f, FBRUIStyle::Paper(), true)
					]
					+ SVerticalBox::Slot().AutoHeight()
					[
						Shadowed(TAttribute<FText>::CreateLambda([this]() { return LocSubtitle; }), EBRFont::Sans, 18.f, 0.f, FBRUIStyle::Paper(0.78f), false)
					]
					+ SVerticalBox::Slot().AutoHeight().Padding(0.f, 22.f, 0.f, 0.f)
					[
						SNew(SBox).WidthOverride(340.f).HeightOverride(1.f)
						[
							SNew(SImage).Image(FBRUIStyle::FadeRight()).ColorAndOpacity(FBRUIStyle::Paper3())
						]
					]
				]
			]

			// Centre dot
			+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(4.f).HeightOverride(4.f)
				.Visibility_Lambda([]() { return FBRUserPrefs::Get().bShowReticle ? EVisibility::HitTestInvisible : EVisibility::Hidden; })
				[
					SNew(SImage).Image(FBRUIStyle::Dot()).ColorAndOpacity(FBRUIStyle::Paper(0.75f))
				]
			]

			// Interaction prompt, 46 px below the centre
			+ SOverlay::Slot().HAlign(HAlign_Center).VAlign(VAlign_Center).Padding(0.f, 92.f, 0.f, 0.f)
			[
				SNew(SHorizontalBox)
				.Visibility_Lambda([this]() { return bPrompt ? EVisibility::HitTestInvisible : EVisibility::Collapsed; })
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 10.f, 0.f)
				[
					SNew(SBox).MinDesiredWidth(26.f).HeightOverride(24.f)
					[
						SNew(SBorder)
						.BorderImage(FBRUIStyle::KeyCap())
						.BorderBackgroundColor(FBRUIStyle::Paper3())
						.Padding(FMargin(7.f, 0.f))
						.HAlign(HAlign_Center)
						.VAlign(VAlign_Center)
						[
							Shadowed(TAttribute<FText>::CreateLambda([this]() { return PromptKey; }), EBRFont::Mono, 12.f, 0.06f, FBRUIStyle::Paper(), true)
						]
					]
				]
				+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
				[
					Shadowed(TAttribute<FText>::CreateLambda([this]() { return PromptAction; }), EBRFont::CondMedium, 17.f, 0.22f, FBRUIStyle::Paper(), true)
				]
			]

			// Notices, bottom right, newest at the bottom
			+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Bottom)
			[
				SNew(SBox).WidthOverride(640.f).HeightOverride(260.f)
				[
					SNew(SImage).Image(FBRUIStyle::Plate())
					.ColorAndOpacity_Lambda([this]() -> FSlateColor
					{
						float A = 0.f;
						for (const FNotice& N : Notices) { A = FMath::Max(A, NoticeAlpha(N.Start)); }
						return FLinearColor(1.f, 1.f, 1.f, 0.42f * A);
					})
				]
			]
			+ SOverlay::Slot().HAlign(HAlign_Right).VAlign(VAlign_Bottom).Padding(0.f, 0.f, FBRUIStyle::MarginX, 76.f)
			[
				SAssignNew(NoticeBox, SVerticalBox)
			]
		]
	];
}

void SBRHud::ShowLocation(const FText& Kicker, const FText& Title, const FText& Subtitle)
{
	LocKicker = Kicker;
	LocTitle = Title;
	LocSubtitle = Subtitle;
	LocStart = Now();
}

void SBRHud::PushNotice(const FText& Kicker, const FText& Text)
{
	Notices.Add({ Kicker, Text, Now() });
	while (Notices.Num() > MaxNotices)
	{
		Notices.RemoveAt(0);
	}
	RebuildNotices();
}

void SBRHud::SetPrompt(const FText& Key, const FText& Action)
{
	PromptKey = Key;
	PromptAction = Action;
	bPrompt = true;
}

void SBRHud::ClearPrompt()
{
	bPrompt = false;
}

float SBRHud::LocationAlpha() const
{
	return Envelope(Now() - LocStart, LocFadeIn, LocHold, LocFadeOut);
}

float SBRHud::NoticeAlpha(double Start) const
{
	return Envelope(Now() - Start, NoticeFadeIn, NoticeHold, NoticeFadeOut);
}

void SBRHud::Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime)
{
	SCompoundWidget::Tick(AllottedGeometry, InCurrentTime, InDeltaTime);
	const double Expire = NoticeFadeIn + NoticeHold + NoticeFadeOut;
	const int32 Before = Notices.Num();
	Notices.RemoveAll([Expire](const FNotice& N) { return Now() - N.Start > Expire; });
	if (Notices.Num() != Before)
	{
		RebuildNotices();
	}
}

void SBRHud::RebuildNotices()
{
	if (!NoticeBox)
	{
		return;
	}
	NoticeBox->ClearChildren();
	for (const FNotice& N : Notices)
	{
		const double Start = N.Start;
		NoticeBox->AddSlot().AutoHeight().HAlign(HAlign_Right).Padding(0.f, 14.f, 0.f, 0.f)
		[
			SNew(SBorder)
			.BorderImage(FBRUIStyle::None())
			.Padding(0.f)
			.ColorAndOpacity_Lambda([this, Start]() { return FLinearColor(1.f, 1.f, 1.f, NoticeAlpha(Start)); })
			[
				SNew(SVerticalBox)
				+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Right)
				[
					BRUI::Mono(N.Kicker, FBRUIStyle::Paper3(), 13.f, true)
				]
				+ SVerticalBox::Slot().AutoHeight().HAlign(HAlign_Right).Padding(0.f, 6.f, 0.f, 0.f)
				[
					SNew(STextBlock)
					.Text(N.Text)
					.Font(FBRUIStyle::Font(EBRFont::Sans, 17.f))
					.ColorAndOpacity(FBRUIStyle::Paper2())
					.ShadowOffset(FVector2D(0.0, 1.0))
					.ShadowColorAndOpacity(FLinearColor(0.f, 0.f, 0.f, 0.6f))
				]
			]
		];
	}
}
