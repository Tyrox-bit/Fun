#include "UI/SBRFormList.h"

#include "UI/BRUIInput.h"
#include "UI/BRUIStyle.h"
#include "UI/BRUIWidgets.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/SOverlay.h"
#include "Widgets/Text/STextBlock.h"

namespace
{
	constexpr float SettingsRowHeight = 54.f;
	constexpr float SetupRowHeight = 74.f;
	constexpr float SettingsValueWidth = 300.f;
	constexpr float SetupLabelWidth = 230.f;
	constexpr float SliderWidth = 220.f;
}

void SBRFormList::Construct(const FArguments& InArgs)
{
	Style = InArgs._Style;
	bAcceptToggles = InArgs._AcceptToggles;
	OnSelectionChanged = InArgs._OnSelectionChanged;
	OnBack = InArgs._OnBack;
	OnLeaveTop = InArgs._OnLeaveTop;
	ChildSlot
	[
		SAssignNew(Box, SVerticalBox)
	];
	SetRows(InArgs._Rows);
}

void SBRFormList::SetRows(TArray<FBRFormRow> InRows)
{
	Rows = MoveTemp(InRows);
	Highlight.Init(0.f, Rows.Num());
	Selected = FMath::Clamp(Selected, 0, FMath::Max(0, Rows.Num() - 1));
	Rebuild();
	OnSelectionChanged.ExecuteIfBound(Selected);
}

void SBRFormList::SetSelected(int32 Index)
{
	if (!Rows.IsValidIndex(Index) || Index == Selected)
	{
		return;
	}
	Selected = Index;
	OnSelectionChanged.ExecuteIfBound(Selected);
}

float SBRFormList::SelectionAlpha(int32 Index) const
{
	return Highlight.IsValidIndex(Index) ? Highlight[Index] : 0.f;
}

void SBRFormList::Rebuild()
{
	Box->ClearChildren();
	for (int32 I = 0; I < Rows.Num(); ++I)
	{
		if (Style == EBRFormStyle::Settings && !Rows[I].Group.IsEmpty())
		{
			Box->AddSlot().AutoHeight().Padding(0.f, I == 0 ? 6.f : 30.f, 0.f, 6.f)
			[
				BRUI::Mono(Rows[I].Group, FBRUIStyle::Paper3())
			];
		}
		Box->AddSlot().AutoHeight()
		[
			MakeRow(I)
		];
		if (Rows[I].Extra.IsValid())
		{
			Box->AddSlot().AutoHeight()
			[
				Rows[I].Extra.ToSharedRef()
			];
		}
	}
}

TSharedRef<SWidget> SBRFormList::MakeRow(int32 I)
{
	const bool bSetup = Style == EBRFormStyle::Setup;
	const float Height = bSetup ? SetupRowHeight : SettingsRowHeight;

	TSharedRef<SWidget> Label = bSetup
		? StaticCastSharedRef<SWidget>(SNew(SBox).WidthOverride(SetupLabelWidth).VAlign(VAlign_Center)
			[
				SNew(STextBlock)
				.Text(Rows[I].Label)
				.Font(FBRUIStyle::Font(EBRFont::Mono, 13.f, 0.14f))
				.TransformPolicy(ETextTransformPolicy::ToUpper)
				.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return FMath::Lerp(FBRUIStyle::Paper3(), FBRUIStyle::Accent(), SelectionAlpha(I)); })
			])
		: StaticCastSharedRef<SWidget>(SNew(STextBlock)
			.Text(Rows[I].Label)
			.Font(FBRUIStyle::Font(EBRFont::Sans, 18.f))
			.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return FMath::Lerp(FBRUIStyle::Paper2(), FBRUIStyle::Paper(), SelectionAlpha(I)); }));

	TSharedRef<SHorizontalBox> Content = SNew(SHorizontalBox);
	if (bSetup)
	{
		Content->AddSlot().AutoWidth().VAlign(VAlign_Center)[Label];
		Content->AddSlot().FillWidth(1.f).VAlign(VAlign_Center)[MakeValue(I)];
	}
	else
	{
		Content->AddSlot().FillWidth(1.f).VAlign(VAlign_Center)[Label];
		Content->AddSlot().AutoWidth().VAlign(VAlign_Center)
		[
			SNew(SBox).WidthOverride(SettingsValueWidth)[MakeValue(I)]
		];
	}

	TSharedRef<SBorder> Hit = SNew(SBorder)
		.BorderImage(FBRUIStyle::None())
		.Padding(0.f)
		.OnMouseButtonDown(this, &SBRFormList::HandleRowClicked, I)
		[
			SNew(SVerticalBox)
			+ SVerticalBox::Slot().AutoHeight()
			[
				SNew(SBox).HeightOverride(Height)
				[
					SNew(SOverlay)
					// Selection wash: accent at 8 % fading out to the right.
					+ SOverlay::Slot()
					[
						SNew(SImage)
						.Image(FBRUIStyle::FadeRight())
						.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return FBRUIStyle::Accent(0.08f * SelectionAlpha(I) * (bShowSelection ? 1.f : 0.f)); })
					]
					+ SOverlay::Slot()
					[
						Content
					]
				]
			]
			+ SVerticalBox::Slot().AutoHeight()
			[
				BRUI::HRule(FBRUIStyle::Rule())
			]
		];
	Hit->SetOnMouseEnter(FNoReplyPointerEventHandler::CreateSP(this, &SBRFormList::HandleRowHovered, I));
	return Hit;
}

TSharedRef<SWidget> SBRFormList::MakeValue(int32 I)
{
	const bool bSetup = Style == EBRFormStyle::Setup;

	auto Arrow = [this, I, bSetup](int32 Delta) -> TSharedRef<SWidget>
	{
		return SNew(SBorder)
			.BorderImage(FBRUIStyle::None())
			.Padding(FMargin(bSetup ? 0.f : 8.f, 0.f))
			.VAlign(VAlign_Center)
			.OnMouseButtonDown_Lambda([this, I, Delta](const FGeometry&, const FPointerEvent& E)
			{
				if (E.GetEffectingButton() != EKeys::LeftMouseButton)
				{
					return FReply::Unhandled();
				}
				SetSelected(I);
				Change(I, Delta);
				return FReply::Handled();
			})
			[
				SNew(STextBlock)
				.Text(FText::FromString(Delta < 0 ? TEXT("\u2039") : TEXT("\u203A")))
				.Font(FBRUIStyle::Font(EBRFont::Mono, 18.f))
				.ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return FMath::Lerp(FBRUIStyle::Paper4(), FBRUIStyle::Accent(), SelectionAlpha(I)); })
			];
	};

	auto ValueText = [this, I](float SizePx, bool bMono) -> TSharedRef<SWidget>
	{
		return SNew(STextBlock)
			.Text_Lambda([this, I]() { return Rows.IsValidIndex(I) ? Rows[I].CurrentText() : FText::GetEmpty(); })
			.Font(FBRUIStyle::Font(bMono ? EBRFont::Mono : EBRFont::Sans, SizePx, bMono ? 0.12f : 0.f))
			.ColorAndOpacity(FBRUIStyle::Paper());
	};

	if (bSetup)
	{
		return SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(0.f, 0.f, 22.f, 0.f)[Arrow(-1)]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[ValueText(21.f, Rows[I].Id == TEXT("Seed"))]
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center).Padding(22.f, 0.f, 0.f, 0.f)[Arrow(+1)]
			+ SHorizontalBox::Slot().FillWidth(1.f).VAlign(VAlign_Center).Padding(30.f, 0.f, 0.f, 0.f)
			[
				SNew(STextBlock)
				.Text(Rows[I].Hint)
				.Font(FBRUIStyle::Font(EBRFont::Sans, 15.f))
				.ColorAndOpacity(FBRUIStyle::Paper3())
			];
	}

	if (Rows[I].bSlider)
	{
		// Track 220 x 2 with a fill and a 2 x 12 handle; clicking the track jumps to that value.
		auto Frac = [this, I]()
		{
			const int32 N = Rows.IsValidIndex(I) ? Rows[I].Num() : 0;
			return N > 1 ? static_cast<float>(Rows[I].Current()) / static_cast<float>(N - 1) : 0.f;
		};
		return SNew(SHorizontalBox)
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBorder)
				.BorderImage(FBRUIStyle::None())
				.Padding(FMargin(0.f, 10.f))
				.OnMouseButtonDown_Lambda([this, I](const FGeometry& G, const FPointerEvent& E)
				{
					if (E.GetEffectingButton() != EKeys::LeftMouseButton || !Rows.IsValidIndex(I))
					{
						return FReply::Unhandled();
					}
					const float X = static_cast<float>(G.AbsoluteToLocal(E.GetScreenSpacePosition()).X);
					const float T = FMath::Clamp(X / FMath::Max(1.f, static_cast<float>(G.GetLocalSize().X)), 0.f, 1.f);
					SetSelected(I);
					Rows[I].Set(FMath::RoundToInt(T * (Rows[I].Num() - 1)));
					return FReply::Handled();
				})
				[
					SNew(SBox).WidthOverride(SliderWidth).HeightOverride(12.f)
					[
						SNew(SOverlay)
						+ SOverlay::Slot().VAlign(VAlign_Center)
						[
							SNew(SBox).HeightOverride(2.f)[SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FBRUIStyle::Paper4())]
						]
						+ SOverlay::Slot().HAlign(HAlign_Left).VAlign(VAlign_Center)
						[
							SNew(SBox).HeightOverride(2.f).WidthOverride_Lambda([Frac]() { return FOptionalSize(SliderWidth * Frac()); })
							[
								SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(FBRUIStyle::Paper())
							]
						]
						+ SOverlay::Slot().HAlign(HAlign_Left).Padding(TAttribute<FMargin>::CreateLambda([Frac]() { return FMargin(FMath::Max(0.f, SliderWidth * Frac() - 1.f), 0.f, 0.f, 0.f); }))
						[
							SNew(SBox).WidthOverride(2.f).HeightOverride(12.f)
							[
								SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity_Lambda([this, I]() -> FSlateColor { return FMath::Lerp(FBRUIStyle::Paper(), FBRUIStyle::Accent(), SelectionAlpha(I)); })
							]
						]
					]
				]
			]
			+ SHorizontalBox::Slot().FillWidth(1.f).HAlign(HAlign_Right).VAlign(VAlign_Center)
			[
				SNew(STextBlock)
				.Text_Lambda([this, I]() { return Rows.IsValidIndex(I) ? Rows[I].CurrentText() : FText::GetEmpty(); })
				.Font(FBRUIStyle::Font(EBRFont::Mono, 13.f, 0.1f))
				.ColorAndOpacity(FBRUIStyle::Paper2())
			];
	}

	return SNew(SHorizontalBox)
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Arrow(-1)]
		+ SHorizontalBox::Slot().FillWidth(1.f).HAlign(HAlign_Center).VAlign(VAlign_Center)[ValueText(18.f, false)]
		+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)[Arrow(+1)];
}

void SBRFormList::Change(int32 Index, int32 Delta)
{
	if (!Rows.IsValidIndex(Index) || !Rows[Index].Set || Rows[Index].Num() == 0)
	{
		return;
	}
	const FBRFormRow& R = Rows[Index];
	const int32 N = R.Num();
	const int32 Cur = R.Current();
	int32 Next = Cur + Delta;
	// Two-option rows (toggles) always wrap; so do rows that ask for it.
	if (R.bWrap || N == 2)
	{
		Next = (Next % N + N) % N;
	}
	else
	{
		Next = FMath::Clamp(Next, 0, N - 1);
	}
	if (Next != Cur)
	{
		R.Set(Next);
	}
}

FReply SBRFormList::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	switch (BRUIInput::Classify(InKeyEvent.GetKey()))
	{
	case EBRUIKey::Up:
		if (Selected == 0 && OnLeaveTop.IsBound())
		{
			OnLeaveTop.Execute();
		}
		else
		{
			SetSelected(FMath::Max(0, Selected - 1));
		}
		return FReply::Handled();
	case EBRUIKey::Down:
		SetSelected(FMath::Min(Rows.Num() - 1, Selected + 1));
		return FReply::Handled();
	case EBRUIKey::Left:
		Change(Selected, -1);
		return FReply::Handled();
	case EBRUIKey::Right:
		Change(Selected, +1);
		return FReply::Handled();
	case EBRUIKey::Accept:
		if (bAcceptToggles && Rows.IsValidIndex(Selected) && Rows[Selected].Num() == 2)
		{
			Change(Selected, +1);
			return FReply::Handled();
		}
		break;
	case EBRUIKey::Back:
		if (OnBack.IsBound())
		{
			OnBack.Execute();
			return FReply::Handled();
		}
		break;
	default:
		break;
	}
	return SCompoundWidget::OnKeyDown(MyGeometry, InKeyEvent);
}

FNavigationReply SBRFormList::OnNavigation(const FGeometry& MyGeometry, const FNavigationEvent& InNavigationEvent)
{
	switch (InNavigationEvent.GetNavigationType())
	{
	case EUINavigation::Up:
		if (Selected == 0 && OnLeaveTop.IsBound())
		{
			OnLeaveTop.Execute();
		}
		else
		{
			SetSelected(FMath::Max(0, Selected - 1));
		}
		return FNavigationReply::Stop();
	case EUINavigation::Down:  SetSelected(FMath::Min(Rows.Num() - 1, Selected + 1)); return FNavigationReply::Stop();
	case EUINavigation::Left:  Change(Selected, -1); return FNavigationReply::Stop();
	case EUINavigation::Right: Change(Selected, +1); return FNavigationReply::Stop();
	default:                   return SCompoundWidget::OnNavigation(MyGeometry, InNavigationEvent);
	}
}

void SBRFormList::Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime)
{
	SCompoundWidget::Tick(AllottedGeometry, InCurrentTime, InDeltaTime);
	for (int32 I = 0; I < Highlight.Num(); ++I)
	{
		const float Target = (I == Selected && bShowSelection) ? 1.f : 0.f;
		Highlight[I] = FMath::FInterpTo(Highlight[I], Target, InDeltaTime, 18.f);
	}
}

FReply SBRFormList::HandleRowClicked(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index)
{
	if (Event.GetEffectingButton() != EKeys::LeftMouseButton)
	{
		return FReply::Unhandled();
	}
	SetSelected(Index);
	return FReply::Handled().SetUserFocus(SharedThis(this), EFocusCause::Mouse);
}

void SBRFormList::HandleRowHovered(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index)
{
	SetSelected(Index);
}
