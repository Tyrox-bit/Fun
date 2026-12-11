#include "UI/SBRMenuList.h"

#include "Framework/Application/SlateApplication.h"
#include "UI/BRUIInput.h"
#include "UI/BRUIStyle.h"
#include "Widgets/Images/SImage.h"
#include "Widgets/Layout/SBorder.h"
#include "Widgets/Layout/SBox.h"
#include "Widgets/SBoxPanel.h"
#include "Widgets/Text/STextBlock.h"

void SBRMenuList::Construct(const FArguments& InArgs)
{
	Items = InArgs._Items;
	FontSizePx = InArgs._FontSizePx;
	OnActivated = InArgs._OnActivated;
	OnSelectionChanged = InArgs._OnSelectionChanged;
	OnBack = InArgs._OnBack;
	Highlight.Init(0.f, Items.Num());
	Selected = FMath::Clamp(InArgs._InitialSelection, 0, FMath::Max(0, Items.Num() - 1));
	if (Highlight.IsValidIndex(Selected))
	{
		Highlight[Selected] = 1.f;
	}

	const float RowHeight = InArgs._RowHeight;
	TSharedRef<SVerticalBox> Box = SNew(SVerticalBox);
	for (int32 I = 0; I < Items.Num(); ++I)
	{
		TSharedRef<SHorizontalBox> Row = SNew(SHorizontalBox)
			// Accent bar: 2 px wide, grows with the eased highlight.
			+ SHorizontalBox::Slot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(2.f).HeightOverride_Lambda([this, I, RowHeight]() { return FOptionalSize(RowHeight * 0.48f * Highlight[I]); })
				[
					SNew(SImage).Image(FBRUIStyle::Solid()).ColorAndOpacity(this, &SBRMenuList::BarColor, I)
				]
			]
			+ SHorizontalBox::Slot().AutoWidth()
			[
				SNew(SBox).WidthOverride(30.f)
			];
		if (InArgs._ShowIndex)
		{
			Row->AddSlot().AutoWidth().VAlign(VAlign_Center)
			[
				SNew(SBox).WidthOverride(64.f)
				[
					SNew(STextBlock)
					.Text(FText::FromString(FString::Printf(TEXT("%02d"), I + 1)))
					.Font(FBRUIStyle::Font(EBRFont::Mono, 13.f, 0.1f))
					.ColorAndOpacity(this, &SBRMenuList::IndexColor, I)
				]
			];
		}
		Row->AddSlot().AutoWidth().VAlign(VAlign_Center)
		[
			SNew(STextBlock)
			.Text(Items[I].Label)
			.Font_Lambda([this, I]() { return FBRUIStyle::Font(Highlight[I] > 0.5f ? EBRFont::Sans : EBRFont::SansLight, FontSizePx, 0.005f); })
			.ColorAndOpacity(this, &SBRMenuList::LabelColor, I)
		];
		Row->AddSlot().FillWidth(1.f).HAlign(HAlign_Right).VAlign(VAlign_Center).Padding(40.f, 0.f, 0.f, 0.f)
		[
			SNew(STextBlock)
			.Text(Items[I].Meta)
			.Font(FBRUIStyle::Font(EBRFont::Mono, 13.f, 0.14f))
			.ColorAndOpacity(FBRUIStyle::Paper3())
			.TransformPolicy(ETextTransformPolicy::ToUpper)
		];

		TSharedRef<SBorder> Hit = SNew(SBorder)
			.BorderImage(FBRUIStyle::None())
			.Padding(0.f)
			.OnMouseButtonDown(this, &SBRMenuList::HandleRowClicked, I)
			[
				SNew(SBox).HeightOverride(RowHeight)
				[
					Row
				]
			];
		Hit->SetOnMouseEnter(FNoReplyPointerEventHandler::CreateSP(this, &SBRMenuList::HandleRowHovered, I));

		Box->AddSlot().AutoHeight().Padding(0.f, Items[I].bGapBefore ? 18.f : 0.f, 0.f, 0.f)
		[
			Hit
		];
	}
	ChildSlot[Box];
}

void SBRMenuList::SetSelected(int32 Index)
{
	if (!Items.IsValidIndex(Index) || Index == Selected)
	{
		return;
	}
	Selected = Index;
	OnSelectionChanged.ExecuteIfBound(Selected);
}

bool SBRMenuList::IsItemEnabled(int32 Index) const
{
	return Items.IsValidIndex(Index) && Items[Index].Enabled.Get(true);
}

void SBRMenuList::Move(int32 Delta)
{
	if (Items.Num() == 0)
	{
		return;
	}
	int32 Next = Selected;
	for (int32 Step = 0; Step < Items.Num(); ++Step)
	{
		Next = (Next + Delta + Items.Num()) % Items.Num();
		if (IsItemEnabled(Next))
		{
			SetSelected(Next);
			return;
		}
	}
}

void SBRMenuList::Activate(int32 Index)
{
	if (IsItemEnabled(Index))
	{
		SetSelected(Index);
		OnActivated.ExecuteIfBound(Index);
	}
}

FReply SBRMenuList::OnKeyDown(const FGeometry& MyGeometry, const FKeyEvent& InKeyEvent)
{
	switch (BRUIInput::Classify(InKeyEvent.GetKey()))
	{
	case EBRUIKey::Up:     Move(-1); return FReply::Handled();
	case EBRUIKey::Down:   Move(+1); return FReply::Handled();
	case EBRUIKey::Accept: Activate(Selected); return FReply::Handled();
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

FNavigationReply SBRMenuList::OnNavigation(const FGeometry& MyGeometry, const FNavigationEvent& InNavigationEvent)
{
	switch (InNavigationEvent.GetNavigationType())
	{
	case EUINavigation::Up:   Move(-1); return FNavigationReply::Stop();
	case EUINavigation::Down: Move(+1); return FNavigationReply::Stop();
	default:                  return SCompoundWidget::OnNavigation(MyGeometry, InNavigationEvent);
	}
}

void SBRMenuList::Tick(const FGeometry& AllottedGeometry, const double InCurrentTime, const float InDeltaTime)
{
	SCompoundWidget::Tick(AllottedGeometry, InCurrentTime, InDeltaTime);
	for (int32 I = 0; I < Highlight.Num(); ++I)
	{
		// Exponential ease, ~120 ms to settle.
		Highlight[I] = FMath::FInterpTo(Highlight[I], I == Selected ? 1.f : 0.f, InDeltaTime, 18.f);
	}
}

FReply SBRMenuList::HandleRowClicked(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index)
{
	if (Event.GetEffectingButton() != EKeys::LeftMouseButton)
	{
		return FReply::Unhandled();
	}
	Activate(Index);
	return FReply::Handled().SetUserFocus(SharedThis(this), EFocusCause::Mouse);
}

void SBRMenuList::HandleRowHovered(const FGeometry& Geometry, const FPointerEvent& Event, int32 Index)
{
	if (IsItemEnabled(Index))
	{
		SetSelected(Index);
	}
}

FSlateColor SBRMenuList::LabelColor(int32 Index) const
{
	if (!IsItemEnabled(Index))
	{
		return FBRUIStyle::Paper4();
	}
	const float H = Highlight[Index];
	if (Items[Index].bDanger)
	{
		return FBRUIStyle::Warn(FMath::Lerp(0.70f, 1.f, H));
	}
	return FBRUIStyle::Paper(FMath::Lerp(0.38f, 1.f, H));
}

FSlateColor SBRMenuList::IndexColor(int32 Index) const
{
	const float H = Highlight[Index];
	return FMath::Lerp(FBRUIStyle::Paper4(), FBRUIStyle::Accent(), H);
}

FSlateColor SBRMenuList::BarColor(int32 Index) const
{
	return FBRUIStyle::Accent(Highlight[Index]);
}
